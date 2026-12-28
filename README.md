# PaintFE-LF — 独立 PaintFE 图片编辑器 + 可被 API/宿主调用的内置图片编辑器

> 一个**双形态独立工具项目**：既可以直接作为独立图片编辑器打开、编辑、保存（无需宿主），也可以被 API/宿主应用调用作为内置图片编辑器。宿主打开图片时拉起改版 **PaintFE GUI**，用户在原生编辑器里改图，点击顶栏橙色 **“完成并返回”** 按钮（或 `Ctrl+Enter`）后导出结果、写回状态 JSON 并退出；宿主读取状态后自动刷新图片。

- 上游编辑器：**kylejckson/PaintFE** v1.5.11（Rust，MIT），固定提交 `fcd8fe75f75e9eb69aeee9f97fa3a3710b5315b8`
- 改造方式：源码级补丁 `patches/paintfe-gui-host-return.patch`，新增 `src/host_return.rs`、`src/app/host_return.rs` 等，**不是**对原 CLI/API 的包装
- Pascal 宿主单元：`clients/pascal/PaintFE.Editor.Host.pas`（FPC 3.2.2 实测，不依赖 LCL / LingoFuse）
- Lazarus 宿主 Demo：`demos/_1512_PaintFE_HostEditor/`（`.lfm` + `.pas` 成对，正文 ≥12pt）
- 本项目仓库：GitHub https://github.com/PassByYou888/PaintFE-LF ｜ Gitee https://gitee.com/passbyyou888/PaintFE-LF
- 版本发布：GitHub https://github.com/PassByYou888/PaintFE-LF/releases/tag/v0.2.1 ｜ Gitee https://gitee.com/passbyyou888/PaintFE-LF/releases/tag/v0.2.1
- 独立工具便携包：`PaintFE-LF-0.2.1-linux-x86_64.tar.gz`（解压后运行 `./PaintFE-LF/paintfe-lf 图片路径`）
- 原有 LingoFuse 无头服务（`paintfe_lf_service.py`、6 个 Pascal 客户端单元、CLI/Studio Demo）继续保留，适合批处理与服务端自动化
- 根许可：Apache-2.0（本项目原创部分）；上游 PaintFE 为 MIT，详见 `THIRD_PARTY_NOTICES.md`
- 完整接入文档：`docs/HOST_EDITOR_INTEGRATION.md`；英文说明：`README_en.md`；模型速览：`llms.txt`

## 两种使用形态（独立工具 + API/宿主调用）

- **独立工具形态**：解压便携包或构建后直接运行 `./paintfe-lf 图片.png`；在原生 PaintFE 界面编辑，用 `Ctrl+S` 保存或 `File → Save As`（`Ctrl+Shift+S`）另存；不需要宿主、脚本或集成代码。
- **API/宿主调用形态**：宿主 APP 通过标准 `--return-output/--return-meta` 协议拉起编辑器，或使用 Pascal 单元 `PaintFE.Editor.Host.pas`；用户点「完成并返回」后回传图片与状态 JSON，取消则保留原图。
- 两种形态共用同一改版 PaintFE 原生 GUI；独立工具在 zpascal.net「工具与应用」分类下独立展示，用户可在本工具与 Z-PicEditor 之间按喜好选择。

## 1. 定位：做 APP 里的内置图片编辑器，而不是再造 Photoshop

- **不要太重，实用就好**：上游 PaintFE 是轻量原生桌面编辑器（画笔、选区、图层、调色、滤镜、文字等），不是 Photoshop 级套件。
- **界面友好，原生编辑**：直接改 PaintFE GUI，顶栏、工具栏、图层面板、画布与快捷键全部原生可用。
- **主程序打开图片就能编辑**：宿主启动 `PaintFE <原图> --return-output <输出>`，编辑完点自定义 **“完成并返回”** 按钮即可。
- **Linux 上集成进自己的 APP**：Linux x86_64 原生构建；独立编辑器窗口，宿主用进程 + 状态 JSON 通信，零服务依赖。
- **容易接入 Pascal**：`PaintFE.Editor.Host.pas` 提供 `Launch / CheckCompleted / WaitForCompletion / RunAndWait`。
- **其他语言也能接**：协议只是命令行参数 + JSON 状态文件，任何能启动进程的语言都能用。
- **取消不破坏原图**：直接关闭窗口返回 `cancelled`，不生成输出图、不改原图；成功时输出到独立路径。

## 2. 宿主模式工作流

```mermaid
sequenceDiagram
  participant Host as 宿主应用（Lazarus/FPC 等）
  participant Editor as 改版 PaintFE GUI
  participant FS as 文件系统
  Host->>Editor: 启动 PaintFE 原图.png --return-output 输出.png --return-meta 状态.json
  Editor->>FS: 用户在原生界面编辑（画笔/裁剪/调色/图层/滤镜…）
  Editor->>FS: 点击“完成并返回”/Ctrl+Enter：导出合并后的输出图 + 原子写 meta.json
  Editor-->>Host: 进程退出
  Host->>FS: 读取 meta.json（status/format/width/height/bytes）
  Host->>Host: 加载输出图刷新预览/业务数据
```

- 正常启动（不传 `--return-output`）不显示自定义按钮，行为与上游 PaintFE 一致。
- 宿主模式跳过单实例文件转发，可同时打开多个独立编辑器进程。
- 可选 `--return-format` 与 `--return-quality 1..100`（默认沿用输出扩展名、质量 90）；拒绝 `.pfe/.psd` 平铺输出。
- 直接关窗：不弹保存提示，写 `status: "cancelled"`，原图不变。

## 3. 快速开始（Linux）

### A. 独立工具形态（直接运行编辑保存）

下载 Release 便携包 `PaintFE-LF-0.2.1-linux-x86_64.tar.gz` 解压后运行：

```bash
tar -xzf PaintFE-LF-0.2.1-linux-x86_64.tar.gz
./PaintFE-LF/paintfe-lf /path/to/photo.png
```

从源码构建后运行 `./paintfe-lf /path/to/photo.png`（脚本自动寻找 `build/paintfe_gui/PaintFE`，也可用 `PAINTFE_EDITOR` 指定二进制）。在编辑器里直接改图，按 `Ctrl+S` 保存或 `Ctrl+Shift+S` 另存；不传 `--return-output` 时不会出现宿主按钮，行为与上游 PaintFE 一致。

### B. 宿主/API 调用形态

```bash
# 依赖：Rust 工具链、GTK3 等上游系统库（见 scripts/build_linux.sh）、Lazarus 2.2+ / FPC 3.2.2

# 1) 克隆上游固定提交 -> 应用补丁 -> 编译改版 PaintFE
bash scripts/build_paintfe_gui_linux.sh
# 产物：build/paintfe_gui/PaintFE

# 2) 编译 Lazarus 宿主 Demo
bash scripts/build_host_demo_linux.sh
# 产物：build/host_demo/PaintFEHost（含 assets/sample.png）

# 3) 运行宿主 Demo
./build/host_demo/PaintFEHost \
  --editor="$PWD/build/paintfe_gui/PaintFE" \
  --image="$PWD/build/host_demo/assets/sample.png"
```

点击路径：宿主窗口点 **“打开 PaintFE 编辑图片”** → 在 PaintFE 中编辑 → 点顶栏 **“完成并返回”**（或 `Ctrl+Enter`）→ 宿主自动刷新预览并显示分辨率/格式/字节数；也可按 `Alt+F4` 取消，宿主保留当前图片并提示已取消。

构建产物不随仓库提交；补丁与构建脚本足以复现全部二进制。

## 4. Pascal 接入

```pascal
uses PaintFE.Editor.Host;

var
  Host: TPaintFEEditorHost;
  Res: TPaintFEReturnResult;
begin
  Host := TPaintFEEditorHost.Create('/opt/app/editor/PaintFE');
  try
    if Host.Launch('/data/photo.png', '/data/photo.edited.png') then
    begin
      Res := Host.WaitForCompletion;   // GUI 中可改用 Timer + Host.CheckCompleted(Res)
      if Res.Success then
        ShowMessage(Format('已返回 %dx%d %s (%d 字节)',
          [Res.Width, Res.Height, Res.Format, Res.Bytes]));
    end;
  finally
    Host.Free;
  end;
end;
```

状态枚举：`phsOk / phsCancelled / phsLaunchFailed / phsMetaMissing / phsMetaInvalid / phsOutputMissing / phsError`。完整字段、meta JSON 与注意事项见 `docs/HOST_EDITOR_INTEGRATION.md`。

## 5. 界面截图（Linux 实跑）

宿主初始界面（左侧用途/操作路径/状态/日志，右侧原图预览）：

![宿主初始界面](demos/screenshots/_1512_PaintFE_HostEditor_host.png)

在 PaintFE 内编辑（顶栏橙色“完成并返回”按钮）：

![PaintFE 编辑中](demos/screenshots/_1512_PaintFE_HostEditor_editor.png)

点击“完成并返回”后宿主自动刷新（状态显示 960×640 PNG，108199 字节）：

![宿主刷新结果](demos/screenshots/_1512_PaintFE_HostEditor_after.png)

## 6. Linux 实跑验证结果

- 改版 PaintFE 编译：通过（Rust release，46,957,056 字节）。
- 宿主 GUI 端到端（画笔涂抹 → “完成并返回”）：通过；meta `status=ok`，960×640 PNG，108,199 字节，3359 个像素变化；宿主预览刷新。
- 快捷键与质量参数（`Ctrl+Enter`，`--return-quality 88`）：通过；输出 JPEG 26,698 字节，meta `status=ok`。
- 取消路径（`Alt+F4` 直接关窗）：通过；无输出图，meta `status=cancelled`，原图 SHA-256 不变。
- Pascal 单元单测（fake editor：ok/cancel/no-meta）：3 场景全部 PASS。
- 原有 LingoFuse 服务与 Windows CLI/Studio Demo 的实测证据保留在 `source-data/` 与第 8 节。

## 7. 原有 LingoFuse 无头服务（可选）

批处理或服务端场景仍可使用原来的 `paintfe_lf_service.py`：

```bash
python3 paintfe_lf_service.py --health
python3 paintfe_lf_service.py --selftest --input tests/assets/sample.png \
  --output Temp/sample_out.jpg --format jpeg --quality 90 --overwrite \
  --ops '[{"op":"crop","x":60,"y":40,"width":760,"height":520},{"op":"resize","width":480,"height":360}]'
```

- 服务入口：`paintfe_lf_service.py`（App `PaintFE`，LingoFuse 地址 `ipc:paintfe`，协议 v1）。
- 28 个无头操作、`paintfe.script`、`paintfe.batch`、`paintfe.probe`，详见 `docs/API.md`。
- Pascal 服务客户端 6 单元与 Windows CLI/Studio Demo 仍在 `clients/pascal/`、`demos/_1510_PaintFE_CLI`、`demos/_1511_PaintFE_Studio`。

## 8. 实测结果（原有服务模式，CPU 环境）

Linux x86_64：

- 上游 Rust 源码 `cargo build --release`：产物 v1.5.11，45 MB。
- 无头 CLI 自测（裁剪→缩放→亮度对比度→锐化→暗角→旋转→JPEG q90）：960x640 → 360x480，engine 约 374 ms。
- 单元测试：`python3 -m unittest discover -s tests`，14 项全部 OK，见 `source-data/linux/unittest_linux.txt`。
- 端到端：FPC 3.2.2 编译 `paintfe_linux_smoke` → 自动拉起 Python 服务 → `info / health / probe / edit / bye / shutdown` 全通，输出 `source-data/linux/linux_smoke_result.txt` 与 `pascal_smoke_out.jpg`（360x480，6 操作，engine 约 233 ms）。

Windows x86_64（Lazarus 4.x / FPC 3.2.2 / Python 3.14，上游官方 `PaintFE.exe` 1.5.11）：

- `scripts\build_pascal_demo.ps1`：`_1510_PaintFE_CLI.exe`（8,750,230 B）与 `_1511_PaintFE_Studio.exe`（13,852,672 B）均编译链接通过。
- CLI Demo：`park_dog.jpg` 1280x853 → 1280x853 JPEG 510,131 B，2 操作，engine 559 ms；证据 `source-data/win/1510_PaintFE_CLI_result.json` 与 `_run.log`。
- Studio Demo：`--auto --preset=vintage` 无人值守跑完并截屏，5 操作，engine 394 ms，输出 740,958 B；证据 `source-data/win/` 与 `demos/screenshots/1511_pascal_studio.jpg`。
- 原有 Demo 说明见 `docs/DEMOS.md`，平台矩阵与未验证项见 `docs/PLATFORM_COMPATIBILITY.md`。

## 9. 仓库结构

- `patches/paintfe-gui-host-return.patch`：改版 PaintFE GUI 的源码补丁（相对上游固定提交）。
- `scripts/build_paintfe_gui_linux.sh`：克隆上游固定提交、打补丁并编译 `build/paintfe_gui/PaintFE`。
- `paintfe-lf`：独立工具启动脚本；`scripts/package_linux_portable.sh`：组装独立便携包。
- `scripts/build_host_demo_linux.sh`：用 lazbuild 构建 `build/host_demo/PaintFEHost`。
- `clients/pascal/PaintFE.Editor.Host.pas`：Pascal 宿主拉起/轮询/解析单元。
- `demos/_1512_PaintFE_HostEditor/`：Lazarus LCL 宿主 Demo（`.lfm/.pas/.lpr/.lpi`）与截图。
- `tests/fake_paintfe_editor.sh`、`tests/paintfe_host_unit_smoke.pas`：Pascal 宿主单元三场景单测。
- `docs/HOST_EDITOR_INTEGRATION.md`：GUI 宿主模式完整协议、Pascal API、验证与注意事项。
- `paintfe_lf_service.py`、`src/paintfelf/`：原有 Python 无头服务与 LingoFuse 桥接。
- `clients/pascal/`（其余单元）：原有服务模式 6 单元客户端与 `lf/` LingoFuse 绑定。
- `demos/_1510_PaintFE_CLI/`、`demos/_1511_PaintFE_Studio/`：原有命令行/图形演示与公共单元、素材。
- `docs/`：API、构建运行、Linux 集成、Demo 指南、平台兼容性、上游选型、依赖说明。
- `tests/`：Python 单元测试、Linux 冒烟、示例素材 `assets/sample.png`。

## 10. 上游选择说明与许可

- 选型调研见 `docs/UPSTREAM_SELECTION.md`：对比 photocraft、Graphite、Pinta、miniPaint 等候选后，选择 PaintFE 作为可直接改造为内置编辑器的原生桌面编辑器（轻量、MIT、跨平台、UI 完整）。本轮在其 GUI 上补充宿主回传协议，保留原生编辑体验。
- 本项目原创部分：Apache-2.0，见 `LICENSE`、`LICENSE_OVERVIEW.md`。
- 上游 PaintFE：MIT，版权归 Kyle Jackson（kylejckson）；仓库不打包其二进制，由构建脚本获取源码并打补丁，或由使用者自行准备。
- LingoFuse 运行时：见 `THIRD_PARTY_NOTICES.md`。

## 11. 原有 Studio Demo 截图（Windows）

![PaintFE Studio 实跑截图](demos/screenshots/1511_pascal_studio.jpg)

`_1511_PaintFE_Studio --auto --preset=vintage` 真实窗口截图；素材为真实照片（Pexels 许可），非 AI 生成图。