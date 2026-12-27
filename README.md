# PaintFE-LF — 实用图片编辑服务的 LingoFuse + Pascal 接入层

> 给 Pascal / Delphi / Lazarus 应用与 Linux 桌面程序使用的一套**轻量、实用**图片编辑服务：一条 `paintfe.edit` 请求即可完成裁剪、缩放、旋转、翻转、调色与常用滤镜，底层由开源桌面图片编辑器 **PaintFE**（MIT，Rust）的无头 CLI + Rhai 脚本引擎执行。

- 服务入口：`paintfe_lf_service.py`（App `PaintFE`，LingoFuse 地址 `ipc:paintfe`，协议 v1）
- 上游引擎：`kylejckson/PaintFE` v1.5.11（MIT），仓库 https://github.com/kylejckson/PaintFE
- 本项目仓库：GitHub https://github.com/PassByYou888/PaintFE-LF ｜ Gitee https://gitee.com/passbyyou888/PaintFE-LF
- 版本发布：GitHub https://github.com/PassByYou888/PaintFE-LF/releases/tag/v0.1.0 ｜ Gitee https://gitee.com/passbyyou888/PaintFE-LF/releases/tag/v0.1.0
- 根许可：Apache-2.0（本项目原创的 Python 服务、Pascal 客户端、脚本与文档）；上游 PaintFE 为 MIT，详见 `THIRD_PARTY_NOTICES.md`
- 英文说明：`README_en.md`；给模型的速览：`llms.txt`

## 1. 定位：不造 Photoshop，只做“够用且好接”的图片编辑

- **不想用 Photoshop 级重型工具**：引擎是独立小体积可执行文件，无头 CLI 按需调用。
- **Linux 上集成进自己的 APP**：Linux x86_64 原生运行，服务 + 引擎均为普通进程。
- **语言无关、易集成**：走 LingoFuse JSON 服务；自带 Pascal 6 单元客户端，其他语言可直接发 JSON。
- **UI 友好**：上游是完整桌面图像编辑器（24 工具、图层、滤镜、26 语言）；本项目只取其引擎，不限制你自己的 UI。
- **可开源复用**：包装层 Apache-2.0，上游 MIT，均可商用与二次分发。

上游选型对照（GitHub 星数为 2026-12-27 调研值，详见 `docs/UPSTREAM_SELECTION.md`）：

| 候选 | 星数 | 语言/许可 | 未选原因 |
| --- | --- | --- | --- |
| photocraft | 86k | Rust / Apache-2.0 | 自称重写 Photoshop，体量与定位过重 |
| Graphite | 28k | Rust / Apache-2.0 | 综合 2D 创作套件，过重 |
| lightcraft | 17k | Rust / 开源 | RAW 显影导向，非通用实用编辑 |
| ImageToolbox | 16k | Kotlin / 开源 | Android 专用，无法在 Linux 服务端集成 |
| RapidRAW | 11.7k | TypeScript / AGPL | RAW 导向，AGPL 传染性高 |
| vue-fabric-editor | 8.0k | JS / MIT | Web 海报编辑器，缺原生批量与 CLI |
| tui.image-editor | 7.6k | JS / MIT | Web Canvas 库，2023 已归档 |
| jspaint | 7.9k | JS / MIT | Web 版画图，无自动化接口 |
| Pinta | 4.2k | C# / MIT | GTK 桌面应用，无无头接口 |
| miniPaint | 3.5k | JS / MIT | Web 应用，无 CLI |
| **PaintFE** | **434** | **Rust / MIT** | **已选**：活跃、轻量、原生跨平台、自带无头 CLI + Rhai 批处理 |

> 说明：星数最高的几个不是过重就是 Web/移动端；PaintFE 星数虽不高，但在“实用、UI 友好、易于集成、Linux 可用、可脚本化”的组合上是唯一同时满足的活跃项目。

## 2. 能力一览

- 28 个可组合操作：裁剪、缩放、画布扩展、90/180/270 旋转、水平/垂直翻转、亮度对比度、曝光、色阶、HSL、反相、去色、怀旧、高斯/方框/动感模糊、锐化、降噪、中值、噪点、像素化、结晶、鼓胀、扭曲、辉光、暗角、半调、水墨、油画。
- 输出格式：`png / jpeg / webp / bmp / tga / ico / tiff / gif / pfe`；质量 1–100；默认拒绝覆盖已有输出，输入永不被修改。
- 高级入口：`paintfe.script` 直接提交 Rhai 脚本；`paintfe.batch` 最多 64 个任务一次提交；`paintfe.probe` 读取图像宽高/格式/通道（需 Pillow，可选）。
- 传输层：LingoFuse 本机/局域网 IPC，JSON 信封带 `ok / api / data / meta / error`；客户端有全进程引用计数的连接管理、预热重试与超时。

## 3. 架构

```mermaid
flowchart LR
  APP["你的 APP / Demo<br/>Pascal·Delphi·Lazarus 或任意语言"] -->|"JSON over LingoFuse<br/>ipc:paintfe"| SVC["paintfe_lf_service.py<br/>App PaintFE · 协议 v1"]
  SVC -->|"Rhai 脚本 + 参数"| ENG["PaintFE 无头 CLI<br/>（上游 v1.5.11 · CPU）"]
  ENG --> OUT["输出图片 / 结果 JSON"]
  SVC --> LOG["logs/paintfe_service.log"]
```

- Pascal 侧 6 个单元：`PaintFE.Types / PaintFE.Json / PaintFE.Protocol / PaintFE.Client / PaintFE.Service.Manager / PaintFE.Facade`，另有 `lf/lingofuse_import.pas` 与 `lf/lingofuse_helper.pas` 作为 LingoFuse 绑定。
- Python 侧：`src/paintfelf/{config,proto,ops,engine,lfbridge}.py`，入口 `paintfe_lf_service.py`，配置 `config/service.json`，内置 `vendor/lingofuse/` Python 绑定。

## 4. 快速开始（Linux）

```bash
# 1) 依赖：Python 3.10+；如需 probe 另装 Pillow
python3 -m pip install -r requirements.txt

# 2) 放置引擎与 LingoFuse 动态库（两种方式任选）
python3 scripts/fetch_engine.py --platform linux-x64     # 下载官方 v1.5.11 可执行文件到 deploy_linux/engine/
# 或使用本机编译：bash scripts/build_linux.sh --from <PaintFE 源码目录>

# 3) 无服务自检（不需要 LingoFuse）
python3 paintfe_lf_service.py --health
python3 paintfe_lf_service.py --selftest --input tests/assets/sample.png \
  --output Temp/sample_out.jpg --format jpeg --quality 90 --overwrite \
  --ops '[{"op":"crop","x":60,"y":40,"width":760,"height":520},{"op":"resize","width":480,"height":360},{"op":"brightness_contrast","brightness":12,"contrast":8}]'

# 4) 启动 LingoFuse 服务（常驻，Ctrl+C 或 paintfe.shutdown 退出）
LD_LIBRARY_PATH="$PWD/deploy_linux/lib" python3 paintfe_lf_service.py

# 5) 用 Pascal 客户端跑端到端（FPC 3.2.2）
bash scripts/build_pascal_linux.sh
LD_LIBRARY_PATH="$PWD/deploy_linux/lib" ./build/linux/paintfe_linux_smoke "$PWD" \
  tests/assets/sample.png source-data/linux/pascal_smoke_out.jpg source-data/linux/linux_smoke_result.txt
```

## 5. 快速开始（Windows）

```powershell
# 1) 引擎与运行时：把 PaintFE.exe 放到 deploy\engine\，四个 LingoFuse DLL 放到 deploy\
python scripts\fetch_engine.py --platform windows-x64

# 2) 直接自检
python paintfe_lf_service.py --health

# 3) 启动服务
python paintfe_lf_service.py

# 4) Lazarus/FPC Demo（Windows 工程；先复制 LingoFuse 运行时 DLL）
powershell -ExecutionPolicy Bypass -File scripts\fetch_runtime.ps1 -Source "<LingoFuse binary directory>"
powershell -ExecutionPolicy Bypass -File scripts\build_pascal_demo.ps1
```

## 6. Python 调用示例

```python
from paintfelf import config
from paintfelf.engine import Engine

cfg = config.load_config()
eng = Engine(cfg)
res = eng.edit({
    "input":  "tests/assets/sample.png",
    "output": "Temp/out.jpg",
    "format": "jpeg", "quality": 90, "overwrite": True,
    "ops": [
        {"op": "resize", "width": 640, "height": 480, "method": "lanczos"},
        {"op": "brightness_contrast", "brightness": 10, "contrast": 5},
        {"op": "sepia"},
        {"op": "rotate", "degrees": 90},
    ],
})
print(res["width"], res["height"], res["output_bytes"], res["engine_ms"])
```

经 LingoFuse 时，请求信封为 `{"v":1,"seq":1,"data":{...}}`，方法与字段见 `docs/API.md`。

## 7. Pascal 调用示例

```pascal
uses PaintFE.Types, PaintFE.Protocol, PaintFE.Facade;

var Facade: TPAINTFEFacade; Ops: TPAINTFEOpsBuilder; R: TPAINTFEEditResult; Msg: TPascalString;
begin
  Facade := TPAINTFEFacade.Create('', PAINTFE_DEFAULT_ENDPOINT, True); // 自动拉起 Python 服务
  Ops := TPAINTFEOpsBuilder.Create;
  try
    Ops.AddCrop(60, 40, 760, 520).AddResize(480, 360).AddBrightnessContrast(12, 8)
        .AddSharpen(1.5).AddVignette(0.35, 0.5).AddRotate(PAINTFE_ROTATE_CW90);
    if Facade.StartService(Msg) then
      R := Facade.Edit('tests/assets/sample.png', 'Temp/pascal_out.jpg', Ops, 'jpeg', 90);
  finally
    Ops.Free;
    Facade.Free;
  end;
end;
```

## 8. 仓库结构

- `paintfe_lf_service.py`：服务入口与自检 CLI（`--info/--health/--capabilities/--probe/--selftest`）
- `src/paintfelf/`：Python 服务包：配置、协议、操作注册表、引擎执行、LingoFuse 桥接
- `clients/pascal/`：Pascal 6 单元客户端与 `lf/` LingoFuse 绑定
- `config/service.json`：服务配置（App 名、端点、超时、体积上限）
- `demos/`：`_1510_PaintFE_CLI`、`_1511_PaintFE_Studio`、公共单元、`zcore`、素材与截图
- `scripts/`：Linux 源码构建、Pascal 编译、引擎下载与 Windows Demo 构建脚本
- `docs/`：API、构建运行、Linux 集成、Demo 指南、平台兼容性、上游选型、依赖说明
- `tests/`：`test_ops.py`、`test_engine.py`、`paintfe_linux_smoke.pas`、素材 `assets/sample.png`
- `vendor/lingofuse/`：LingoFuse Python 绑定（与 zCaption-LF 同源）
- `source-data/`：选型调研与实测证据（Linux 与 Windows）

## 9. 实测结果（CPU 环境）

Linux x86_64：

- 上游 Rust 源码 `cargo build --release`：`Finished release profile [optimized] target(s) in 16m 30s`，产物 `PaintFE`（45 MB，版本 1.5.11）。
- 无头 CLI 自测（裁剪→缩放→亮度对比度→锐化→暗角→旋转→JPEG q90）：960x640 → 360x480，engine 约 374 ms，输出约 27 KB。
- 单元测试：`python3 -m unittest discover -s tests`，14 项全部 OK，见 `source-data/linux/unittest_linux.txt`。
- 端到端：FPC 3.2.2 编译 `paintfe_linux_smoke` → 自动拉起 Python 服务 → `paintfe.info / health / probe / edit / bye / shutdown` 全通，输出 `source-data/linux/linux_smoke_result.txt` 与 `pascal_smoke_out.jpg`（360x480，6 个操作，engine 约 233 ms）。

Windows x86_64（Lazarus 4.x / FPC 3.2.2 / Python 3.14，引擎为上游官方 `PaintFE.exe` 1.5.11）：

- 从仓库根运行 `scripts\build_pascal_demo.ps1`：`_1510_PaintFE_CLI.exe`（8,750,230 B）与 `_1511_PaintFE_Studio.exe`（13,852,672 B）均编译链接通过。
- CLI Demo：`park_dog.jpg` 1280x853 → 1280x853 JPEG 510,131 B，2 个操作，engine 559 ms；证据 `source-data/win/1510_PaintFE_CLI_result.json` 与 `_run.log`。
- Studio Demo：`--auto --preset=vintage` 无人值守跑完并截屏，5 个操作，engine 679 ms，输出 740,958 B；证据 `source-data/win/1511_PaintFE_Studio_result.json`、`_run.log`、`_screen.png` 与 `demos/screenshots/1511_pascal_studio.jpg`。
- Demo 说明见 `docs/DEMOS.md`，平台矩阵与未验证项见 `docs/PLATFORM_COMPATIBILITY.md`。

## 10. 许可与致谢

- 本项目原创部分：Apache-2.0，见 `LICENSE`、`LICENSE_OVERVIEW.md`。
- 上游引擎 PaintFE：MIT，版权归 Kyle Jackson（kylejckson）；仓库不打包其二进制，由使用者在构建或部署时获取。
- LingoFuse 运行时：见 `THIRD_PARTY_NOTICES.md`。

## 11. Demo 截图

![PaintFE Studio 实跑截图](demos/screenshots/1511_pascal_studio.jpg)

`_1511_PaintFE_Studio --auto --preset=vintage` 在 Windows 上的真实窗口截图：左侧为源图与预设/亮度/对比度/锐化/暗角/旋转/缩放/格式控件，右侧为 Original 与 Edited 预览，底部为状态与日志。素材 `demos/assets/park_dog.jpg` 为真实照片（Pexels 7210524，Blue Bird，Pexels License），非 AI 生成图。