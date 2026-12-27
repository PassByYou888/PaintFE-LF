# 依赖说明

## 1. 运行时依赖

- **Python 3.10+**：运行 LingoFuse 服务与引擎封装；系统包管理器获取。
- **Pillow ≥ 9.0（可选）**：仅 `paintfe.probe` 读取宽高/格式；编辑链路不需要；`pip install -r requirements.txt`。
- **LingoFuse 原生库 v5.x 预编译包**：本机 IPC 传输；Linux 为 `libLingoFuse.so`，Windows 为 `LingoFuse64.dll` + `z_ipc_64.dll` + `mimalloc64.dll` + `mimalloc-redirect.dll`；随宿主项目/部署目录提供，不随本仓库 Git 分发。
- **LingoFuse Python 绑定**：与 zCaption-LF 同源；服务侧注册 App 与 API；已内置于 `vendor/lingofuse/`。
- **PaintFE 引擎 1.5.11（锁定）**：实际执行图像操作；上游 Release 或 `scripts/build_linux.sh` 源码构建。

## 2. 构建期依赖

- Rust 1.96.1（上游 `rust-toolchain.toml`），`cargo build --release`；系统库见 `docs/BUILD_AND_RUN.md` 第 2 节（GTK3/XCB/Wayland/Vulkan 头文件、clang、nasm、OpenSSL、fontconfig 等）。
- Pascal 客户端：FPC 3.2.2 / Lazarus 4.x；依赖 Z 系核心单元（`Z.Core`、`Z.PascalStrings`、`Z.UPascalStrings`、`Z.Json`、`Z.UnicodeMixedLib`、`Z.ListEngine`、`Z.ShellRunner`）。
- 测试：Python 标准库 `unittest`。

## 3. 仓库内第三方/Git 忽略策略

- `vendor/lingofuse/`：随仓库提交（纯 Python 绑定源码，不含二进制）。
- `deploy/`、`deploy_linux/`、`*.dll`、`*.so`、`engine/`、`PaintFE` 可执行文件：由 `.gitignore` 排除，使用者在部署时放入。
- 无模型权重下载（本项目不涉及模型）。

## 4. 平台支持矩阵

| 平台 | 引擎 | Python 服务 | Pascal 客户端 | 备注 |
| --- | --- | --- | --- | --- |
| Linux x86_64 | 源码自建/Prefab 均验证 | 已实测（Python 3.10） | FPC 3.2.2 已实测 | 主推集成平台 |
| Windows x86_64 | 官方 Release `PaintFE.exe` | 已实测（Python 3.13） | Lazarus 4.x 已实测 | 桌面 Demo 平台 |
| macOS | 上游有官方包 | 未实测 | 未实测 | 理论可用 |