# PaintFE-LF 服务 API（协议 v1）

- App 名：`PaintFE`（`config/service.json` 的 `app`）
- LingoFuse 端点：`ipc:paintfe`
- 协议版本：`v = 1`
- 传输：LingoFuse 请求/响应字节流，UTF-8 JSON 文本

## 1. 信封格式

请求：

```json
{"v": 1, "seq": 1, "data": { ... }}
```

成功响应：

```json
{"ok": true, "v": 1, "api": "paintfe.edit", "data": { ... },
 "meta": {"elapsed_ms": 374.5, "uid": "…32 hex…", "ts": 1798371527, "api": "paintfe.edit"}}
```

失败响应：

```json
{"ok": false, "v": 1, "api": "paintfe.edit",
 "error": {"code": "INPUT_NOT_FOUND", "message": "input file not found: a.png", "detail": ""}}
```

Pascal 客户端可用 `PAWrapRequest(ParamsJson, Seq)` 与 `PaintFE.Json` 中的封装构造/解析；失败不会抛异常，解析结果以 `Ok=False` + `ErrorCode/ErrorMessage` 返回。

## 2. API 列表

| API | 作用 | 超时建议 |
| --- | --- | --- |
| `paintfe.info` | 服务名/版本/端点/引擎版本/操作数/格式/在线客户端数 | 15 s |
| `paintfe.health` | 引擎是否找到、引擎路径与版本、平台、Pillow 可用性、运行时长、调用方 | 15 s |
| `paintfe.capabilities` | 28 个操作的名称、分组、参数模式与输出格式列表 | 15 s |
| `paintfe.probe` | 读取图像宽高/格式/通道/帧数/字节数（需要 Pillow） | 30 s |
| `paintfe.edit` | 按操作列表编辑一张图片 | 180 s |
| `paintfe.script` | 提交原始 Rhai 脚本编辑一张图片 | 180 s |
| `paintfe.batch` | 一次提交最多 64 个编辑任务 | 600 s |
| `paintfe.ping` | 存活探测 | 15 s |
| `paintfe.bye` | 客户端下线登记 | 5 s |
| `paintfe.shutdown` | 请求服务退出 | 5 s |

## 3. paintfe.edit

请求 `data` 字段：

| 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `input` | string | 是 | 输入文件路径（服务进程可读） |
| `output` | string | 是 | 输出文件路径；父目录自动创建 |
| `ops` | array | 否 | 操作列表，按顺序执行；空数组表示重新保存（格式转换） |
| `format` | string | 否 | 9 种格式；省略时按扩展名推断 |
| `quality` | int | 否 | 1–100，默认 90（JPEG / 有损 WebP 生效） |
| `overwrite` | bool | 否 | 默认 `false`；输出已存在时报 `OUTPUT_EXISTS` |
| `dry_run` | bool | 否 | 只生成脚本不执行引擎 |
| `timeout_s` | int | 否 | 引擎超时（1–3600 秒），默认取配置 120 |

成功响应 `data` 主要字段：`input / output / format / quality / script / dry_run / input_width / input_height / width / height / engine_ms / output_bytes / ops`。

示例：

```json
{"v":1,"seq":1,"data":{
  "input":"tests/assets/sample.png","output":"Temp/out.jpg","format":"jpeg","quality":90,"overwrite":true,
  "ops":[
    {"op":"crop","x":60,"y":40,"width":760,"height":520},
    {"op":"resize","width":480,"height":360,"method":"lanczos"},
    {"op":"brightness_contrast","brightness":12,"contrast":8},
    {"op":"sharpen","amount":1.5},
    {"op":"vignette","strength":0.35,"softness":0.5},
    {"op":"rotate","degrees":90}
  ]}}
```

对应生成的 Rhai 脚本：

```text
crop_canvas(60, 40, 760, 520);
resize_image(480, 360, "lanczos");
apply_brightness_contrast(12.0, 8.0);
apply_sharpen(1.5);
apply_vignette(0.35, 0.5);
rotate_canvas_90cw();
```

## 4. 操作注册表（28 个）

- **geometry**
  - `crop`：x,y ≥ 0；width,height ≥ 1
  - `resize`：width,height ≥ 1；method=`nearest/bilinear/bicubic/lanczos`（默认 lanczos）
  - `resize_canvas`：width,height ≥ 1；anchor=`top-left` 到 `bottom-right` 或 `tl/tc/tr/cl/c/cr/bl/bc/br`（默认 center）
  - `rotate`：degrees=`90/180/270/-90`
  - `flip`：axis=`horizontal/vertical/both`
- **adjust**
  - `brightness_contrast`：brightness,contrast −255..255（默认 0）
  - `exposure`：ev −5..5
  - `levels`：black,white 0..255；gamma 0.1..5
  - `hsl`：hue −180..180；saturation,lightness −100..100
  - `invert` / `desaturate`：无参数
  - `sepia`：strength 0..1（默认 1）
- **filter**
  - `blur`：sigma 0.1..100
  - `box_blur`：radius 1..100
  - `motion_blur`：angle −360..360；distance 1..200
  - `sharpen`：amount 0..10
  - `reduce_noise`：strength 0..10
  - `median`：radius 1..20
  - `noise`：amount 0..100；monochrome bool（默认 false）
  - `pixelate`：size 1..100
  - `crystallize`：size 2..100
  - `bulge`：amount −1..2
  - `twist`：angle −360..360
  - `glow`：radius 1..100；intensity 0..2
  - `vignette`：strength,softness 0..1
  - `halftone`：dot_size 2..50
  - `ink`：strength,threshold 0..1
  - `oil_painting`：radius 1..10

规则：单任务最多 128 个操作；未知操作报 `UNKNOWN_OP`；未知参数/越界/类型不符报 `BAD_OP_PARAM`；整数不接受浮点，浮点接受整数写法。

## 5. paintfe.script

`data` 字段：`input / output / script（Rhai 源码字符串，最大 256 KiB）/ format / quality / overwrite / dry_run / timeout_s`。脚本在 PaintFE 沙箱内执行（无文件与网络权限），可调用 `crop_canvas / resize_image / resize_canvas / rotate_canvas_* / flip_canvas_* / apply_* / width() / height() / print_line()` 等，详见上游 `docs/scripting-batch.md`。

## 6. paintfe.batch

`data` 为 `{"jobs": [ {与 paintfe.edit 相同的字段}, ... ]}`，最多 64 个。响应 `data` 为 `{total, succeeded, failed, elapsed_ms, results:[{index, ok, data|error, elapsed_ms}]}`；单个任务失败不影响其他任务。

## 7. paintfe.probe

请求 `{"input": "..."}`，响应 `{input, bytes, probe_engine:"pillow", width, height, format, mode, frames}`；未安装 Pillow 时返回 `PROBE_UNAVAILABLE`。

## 8. 错误码

- `BAD_REQUEST`：请求不是对象、缺少 `data` 或字段类型错误
- `UNKNOWN_API`：未知 API 名
- `UNKNOWN_OP`：未知操作名
- `BAD_OP_PARAM`：操作参数缺失/多余/越界/类型不符
- `INPUT_NOT_FOUND` / `INPUT_TOO_LARGE` / `INPUT_UNREADABLE`：输入不存在、超过 256 MiB、不可读
- `OUTPUT_EXISTS` / `OUTPUT_INVALID` / `OUTPUT_FAILED`：输出已存在且未允许覆盖、路径非法、写入失败
- `ENGINE_NOT_FOUND` / `ENGINE_FAILED` / `ENGINE_TIMEOUT`：找不到引擎、引擎非零退出或报错、超时
- `SCRIPT_TOO_LARGE` / `SCRIPT_FAILED`：脚本超长、引擎判定脚本失败
- `PROBE_UNAVAILABLE`：未安装 Pillow
- `INTERNAL`：服务内部异常

## 9. Pascal 客户端对应方法

- `Facade.Info` / `Facade.Health` / `Facade.CapabilitiesJson` → `paintfe.info / health / capabilities`
- `Facade.Probe(path)` → `paintfe.probe`
- `Facade.Edit(in, out, Ops, format, quality, overwrite, dryRun)` → `paintfe.edit`
- `Facade.EditParams(ParamsJson)` → `paintfe.edit`（原始 data 体）
- `Facade.RunScript(in, out, script, …)` → `paintfe.script`
- `Facade.BatchRaw(JobsJson)` → `paintfe.batch`
- `Facade.Client.Ping / Bye / Shutdown` → `paintfe.ping / bye / shutdown`