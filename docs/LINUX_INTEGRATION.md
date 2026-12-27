# Linux 集成指南

本文说明怎样把 PaintFE-LF 嵌进你在 Linux 上的应用（桌面程序、服务或脚本），三条路线可选：

1. **GUI 宿主编辑器模式（推荐，内置图片编辑器）**：宿主打开图片时拉起改版 PaintFE GUI，用户编辑后点击顶栏“完成并返回”，编辑器导出图片并写状态 JSON，宿主读取后刷新。详见 `docs/HOST_EDITOR_INTEGRATION.md`。
2. **LingoFuse 服务模式（可选，批处理/服务端）**：应用 → `paintfe.*` JSON → Python 服务 → PaintFE 引擎。适合多请求、需要并发与状态、语言不限。
3. **引擎直调模式**：应用直接以子进程运行 `PaintFE -i in -o out -s script.rhai`。零依赖（不需要 Python 与 LingoFuse），适合只做格式转换或固定脚本批处理。

## 1. 目录与库准备

```text
<app-root>/
  paintfe_lf_service.py      # 或把整个仓库放在只读目录
  src/paintfelf/
  vendor/lingofuse/
  config/service.json
  deploy_linux/
    engine/PaintFE           # 可执行位 +x
    engine/VERSION           # 1.5.11
    lib/libLingoFuse.so      # 随 LingoFuse 预编译包提供
    lib/liblingofuse.so -> libLingoFuse.so    # 小写名，Python/Pascal 绑定按此名加载
    lib/libmimalloc.so*      # 与 libLingoFuse.so 同目录
    lib/libz_ipc.so
```

- 运行时只需 `LD_LIBRARY_PATH=<app-root>/deploy_linux/lib`；入口脚本也会自动把该目录放进 `os.environ["LD_LIBRARY_PATH"]`（对继承的子进程有效）。
- 服务配置 `config/service.json`：可把 `temp_dir`、`log_dir` 指到应用用户可写目录（如 `~/.cache/paintfe-lf`）。
- 无显示服务器的环境也能运行：引擎走 `--input` 无头模式，不会创建窗口。

## 2. 以子进程方式托管服务

应用启动时先检查 `ipc:paintfe` 是否已在服务（LingoFuse `CheckApi` 或调用一次 `paintfe.info`）；不在则拉起：

```bash
LD_LIBRARY_PATH=<app-root>/deploy_linux/lib exec python3 -X utf8 <app-root>/paintfe_lf_service.py \
  --config <app-root>/config/service.json --endpoint ipc:paintfe
```

- 退出：发送 `paintfe.shutdown`（礼貌退出）或向子进程发 `SIGTERM`；服务不持有任何需要落盘的业务状态。
- 多客户端：LingoFuse 支持多个客户端同时调用同一 App；`paintfe.info` 的 `clients` 与 `paintfe.health` 的 `callers` 可用于诊断。
- Windows 宿主（Delphi/Lazarus）已内置等价逻辑：`TPAINTFEServiceManager` / `TPAINTFEFacade` 会自动找 `paintfe_lf_service.py`、找 Python、带日志启动并轮询 `paintfe.info` 就绪。

### systemd 用户服务示例

```ini
# ~/.config/systemd/user/paintfe-lf.service
[Unit]
Description=PaintFE-LF image editing service (ipc:paintfe)

[Service]
Environment=LD_LIBRARY_PATH=%h/apps/paintfe-lf/deploy_linux/lib
ExecStart=/usr/bin/python3 -X utf8 %h/apps/paintfe-lf/paintfe_lf_service.py
Restart=on-failure
RestartSec=2

[Install]
WantedBy=default.target
```

`systemctl --user enable --now paintfe-lf.service` 后，应用只需作为客户端连接 `ipc:paintfe`。

## 3. 从你的 Linux 应用调用

### 3.1 Python 宿主

```python
import os, sys
sys.path.insert(0, "/opt/paintfe-lf/vendor")          # 提供 lingofuse 包（C4 客户端）
from lingofuse import C4

cli = C4("PaintFE", "ipc:paintfe", timeout=180000)
res = cli.json_call("paintfe.edit", {                 # 直接传 data 参数体（裸参数也接受）
    "input": "/home/me/photo.jpg", "output": "/home/me/out.jpg",
    "format": "jpeg", "quality": 90, "overwrite": True,
    "ops": [{"op": "resize", "width": 1280, "height": 720}, {"op": "sharpen", "amount": 1.2}],
})
print(res["ok"], res["data"]["width"], res["data"]["output_bytes"])
cli.json_call("paintfe.shutdown", {"reason": "done"})   # 礼貌退出服务（如服务由本应用拉起）
```

> 服务端同时接受完整信封 `{"v":1,"seq":1,"data":{...}}`、裸参数对象，以及 JSON 文本；`C4("PaintFE", "ipc:paintfe")` 的第一个参数是目标 App 名。

### 3.2 任意语言（C/C++/Go/Rust 等）

两种选择：

- 链接 LingoFuse 动态库（`LF_PrepareClient` / `LF_CallApp`），API 名 `paintfe.edit`，请求体即 `docs/API.md` 的 JSON 信封；
- 或把 `PaintFE` 引擎当作普通子进程调用（见第 4 节），自己写临时 `.rhai` 脚本。

### 3.3 Pascal（Lazarus/FPC，Linux）

`clients/pascal/` 6 个单元按 `{$MODE DELPHI}` 编写，Linux FPC 3.2.2 实测可编译运行；最小程序见 `tests/paintfe_linux_smoke.pas`。要点：

- 编译：`fpc -Mdelphi -Fu<zcore> -Fu<zNetV2/source> -Fuclients/pascal -Fuclients/pascal/lf -Fl<deploy_linux/lib>`。
- 运行：`LD_LIBRARY_PATH=<deploy_linux/lib> ./yourapp`。
- `TPAINTFEFacade.Create(BaseDir, 'ipc:paintfe', True)` 会按 `BaseDir` 向上查找 `paintfe_lf_service.py`，在 Linux 依次尝试 `/usr/bin/python3`、`/usr/local/bin/python3`、`venv/bin/python3`，自动拉起服务并在 `Free` 时请求退出。

## 4. 引擎直调模式（不经过服务）

```bash
./deploy_linux/engine/PaintFE -i input.png -o output.webp -s /tmp/job.rhai --format webp --quality 85 --overwrite
cat > /tmp/job.rhai <<'EOF'
crop_canvas(60, 40, 760, 520);
resize_image(480, 360, "lanczos");
apply_brightness_contrast(12.0, 8.0);
apply_sharpen(1.5);
EOF
```

- 返回码 0 表示全部成功；无 `--script` 时即格式转换；批量用 `-i "*.jpg" --output-dir out/ --format png`。
- Rhai 脚本沙箱无文件与网络访问，只暴露图像操作函数与 `width()/height()/print_line()`。

## 5. 性能与并发建议

- 引擎为单进程同步 CPU 处理；一次编辑 960x640 六步链路约 0.2–0.4 s。需要并行时由客户端发多个 `paintfe.edit` 或在 `paintfe.batch` 里放多个任务（服务端顺序执行，单请求最长 64 个）。
- 大图注意内存：单输入上限默认 256 MiB（`max_input_bytes`），引擎超时默认 120 s（`engine_timeout_s` / 请求 `timeout_s`）。
- 服务空闲常驻内存很低；不使用时直接 `paintfe.shutdown`。

## 6. 打包建议

- 随应用分发：`paintfe_lf_service.py`、`src/paintfelf/`、`config/`、`vendor/lingofuse/`、`deploy_linux/lib/`、`deploy_linux/engine/PaintFE`（附 `VERSION`）。
- 归档/AppImage：保持相对目录结构；启动前设置 `LD_LIBRARY_PATH=$APPDIR/deploy_linux/lib`。
- 若目标发行版 glibc 较旧，优先使用上游 Release 的 `PaintFE-x86_64.AppImage` 或自行在目标基线发行版上执行 `scripts/build_linux.sh`。