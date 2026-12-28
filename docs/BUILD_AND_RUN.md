# 构建与运行

适用：`PaintFE-LF` v0.2.1（独立工具 + GUI 宿主内置编辑器）与原有 v0.1.0 无头服务，引擎上游 `kylejckson/PaintFE` v1.5.11（MIT）。

## 0. 独立工具与 GUI 宿主模式（v0.2.1，Linux）

```bash
bash scripts/build_paintfe_gui_linux.sh   # 克隆上游固定提交 + 打补丁 + cargo build --release -> build/paintfe_gui/PaintFE
./paintfe-lf tests/assets/sample.png      # 独立工具形态：直接打开、编辑、Ctrl+S 保存
bash scripts/build_host_demo_linux.sh     # lazbuild -> build/host_demo/PaintFEHost
./build/host_demo/PaintFEHost --editor="$PWD/build/paintfe_gui/PaintFE" --image="$PWD/build/host_demo/assets/sample.png"
bash scripts/package_linux_portable.sh    # 可选：组装独立工具便携包
```

完整协议、Pascal 单元与实跑记录见 `docs/HOST_EDITOR_INTEGRATION.md`；以下为原有 LingoFuse 服务模式。

## 1. 运行时组成

- **Python 服务**：`paintfe_lf_service.py` + `src/paintfelf/`；Python 3.10+，仅标准库；`Pillow` 仅 `paintfe.probe` 需要。
- **LingoFuse Python 绑定**：`vendor/lingofuse/`；只要 `LF_SRC` 未设置就优先加载。
- **LingoFuse 原生库**：Linux 放 `deploy_linux/lib/`，Windows 放 `deploy/`（或 exe 同目录）。Linux 需要 `liblingofuse.so`（小写）→ `libLingoFuse.so` 软链，以及 `libmimalloc.so*`、`libz_ipc.so`。
- **PaintFE 引擎**：Linux `deploy_linux/engine/PaintFE`，Windows `deploy/engine/PaintFE.exe`；旁放 `VERSION` 文件（内容 `1.5.11`），或设置环境变量 `PAINTFE_ENGINE` / `PAINTFE_EXE`。
- **服务配置**：`config/service.json`；字段 `app / endpoint / engine_exe / engine_timeout_s / max_input_bytes / max_script_bytes / max_batch_jobs / log_dir / temp_dir`。

引擎查找顺序：`PAINTFE_ENGINE` → `PAINTFE_EXE` → 配置 `engine_exe` → `deploy/engine` → `deploy_linux/engine` → `engine` → `../PaintFE/bin` → `../PaintFE/src/target/release` → `../PaintFE/src/target/debug` → `PATH` 中的 `paintfe` / `PaintFE`。

## 2. Linux：从源码构建上游引擎

`scripts/build_linux.sh` 封装了依赖安装与 `cargo build --release`：

```bash
bash scripts/build_linux.sh --deps                       # 仅安装系统依赖（Debian/Ubuntu）
bash scripts/build_linux.sh --from ../PaintFE-src        # 在已有源码目录构建并部署到 deploy_linux/engine/
bash scripts/build_linux.sh --clone                       # 浅克隆上游 main 再构建（需 git + 网络）
bash scripts/build_linux.sh --copy-lingofuse /path/to/LingoFuse_Prebuild_Linux_x86_64
```

- 工具链：Rust 1.96.1（上游 `rust-toolchain.toml` 要求 ≥1.96.1），edition 2024；release 配置 `lto=true, codegen-units=1, strip=true`。
- 系统依赖（Ubuntu 22.04 验证）：`build-essential pkg-config cmake nasm libclang-dev libssl-dev libfontconfig1-dev libgtk-3-dev libxcb-render0-dev libxcb-shape0-dev libxcb-xfixes0-dev libxkbcommon-dev libvulkan-dev libwayland-dev libegl1-mesa-dev libheif1 mesa-vulkan-drivers vulkan-tools libx11-dev libxrandr-dev libxi-dev libxcursor-dev libxinerama-dev`。
- 产物：`deploy_linux/engine/PaintFE`（约 45 MB）与 `VERSION`。

## 3. Linux/Windows：直接下载上游官方构建

```bash
python3 scripts/fetch_engine.py --platform linux-x64     # 或 windows-x64
```

脚本下载上游 Release `v1.5.11` 的 `PaintFE` / `PaintFE.exe`（Windows 压缩包内的 `PaintFE.exe` 也会自动解出），写入 `VERSION`。国内网络较慢时可先手动下载再 `--file <本地文件>`。

## 4. 启动服务与自检

```bash
# 不需要 LingoFuse 的自检子命令
python3 paintfe_lf_service.py --info
python3 paintfe_lf_service.py --health
python3 paintfe_lf_service.py --capabilities
python3 paintfe_lf_service.py --probe tests/assets/sample.png
python3 paintfe_lf_service.py --selftest --input tests/assets/sample.png --output Temp/out.jpg \
  --format jpeg --quality 90 --overwrite --ops '[{"op":"resize","width":480,"height":360}]'

# 常驻服务
LD_LIBRARY_PATH="$PWD/deploy_linux/lib" python3 paintfe_lf_service.py            # Linux
python paintfe_lf_service.py                                                     # Windows（自动加载 deploy\ 下的 DLL）
python3 paintfe_lf_service.py --endpoint ipc:paintfe_dev --verbose               # 自定义端点
```

日志写入 `<log_dir>/paintfe_service.log`；临时脚本写入 `<temp_dir>/paintfe_<id>.rhai` 并在执行后删除。

## 5. 测试

```bash
python3 -m unittest discover -s tests -p 'test_*.py' -v     # 14 项：操作注册表 + 真实引擎调用
```

`test_engine.py` 需要可执行引擎；`paintfe_linux_smoke.pas` 是完整链路冒烟（见下）。

## 6. Pascal 客户端

Linux（FPC 3.2.2，无 LCL，控制台）：

```bash
bash scripts/build_pascal_linux.sh
LD_LIBRARY_PATH="$PWD/deploy_linux/lib" ./build/linux/paintfe_linux_smoke "$PWD" \
  tests/assets/sample.png source-data/linux/pascal_smoke_out.jpg source-data/linux/linux_smoke_result.txt
```

脚本会依次尝试 `zcore` 目录来源：环境变量 `ZCORE_DIR` → `../zcore` → `demos/zcore` → `$HOME/.doubao/agent_mode/workspace/_mk_inspect/dep`（最后一项仅供本机快速验证）。`Z.ShellRunner.pas` 缺失时再通过 `ZNET_SRC` 指定 `zNetV2/source`。

Windows（Lazarus 4.x / FPC 3.2.2）：

```powershell
.\scripts\fetch_runtime.ps1 -Source "<LingoFuse binary directory>"   # 复制 4 个 DLL 到 deploy\ 与 Binary\
.\scripts\build_pascal_demo.ps1                                      # 批量 lazbuild --build-all
```

两个 Demo 工程 `demos\_1510_PaintFE_CLI` 与 `demos\_1511_PaintFE_Studio` 输出到仓库根 `Binary\`；引擎放 `Binary\engine\PaintFE.exe`。运行时需要把 `LingoFuse64.dll`、`z_ipc_64.dll`、`mimalloc64.dll`、`mimalloc-redirect.dll` 放在 exe 同目录（`Binary\`）。

## 7. 常见问题

- `ENGINE_NOT_FOUND`：引擎未放到 `deploy_linux/engine/PaintFE` 或 `deploy/engine/PaintFE.exe`，或没有执行权限。
- `PROBE_UNAVAILABLE`：未安装 Pillow；`edit` 不需要 Pillow。
- Pascal 链接报 `cannot find -llingofuse`：编译时加 `-Fl<dir>` 指向含 `liblingofuse.so`（小写软链）的目录。
- 服务进程启动后立刻退出：查看 `logs/paintfe_service.log`；多为 `libLingoFuse.so` 未在 `LD_LIBRARY_PATH` 或端点被占用。
- 输出已存在报 `OUTPUT_EXISTS`：传 `overwrite=true` 或换输出路径（默认保护已有文件）。
- 中文/UTF-8 路径在 Windows 控制台乱码：使用 `python -X utf8` 运行服务；Pascal 侧用 `TPascalString`（UTF-8）传路径。