# 宿主内置图片编辑器集成（GUI 模式，推荐）

本文说明 PaintFE-LF 的 **GUI 编辑器宿主模式**：宿主应用（Linux 上的 Lazarus/FPC 程序，或任何能拉起进程的程序）打开图片时拉起改版 PaintFE，用户在原生界面中编辑，点击顶栏橙色 **“完成并返回”** 按钮（或按 `Ctrl+Enter`）后，编辑器导出图片、写回状态 JSON 并关闭；宿主读取状态后刷新图片。

> 这是对上游 PaintFE v1.5.11（commit `fcd8fe75f75e9eb69aeee9f97fa3a3710b5315b8`，MIT）的源码级改造，而不是调用它原有 CLI/API 的包装层。原有 LingoFuse 无头服务仍保留，供批处理或纯服务端场景选用。

## 0. 两种使用形态

- **独立工具模式**：直接运行 `./paintfe-lf <图片>`（或便携包 `./PaintFE-LF/paintfe-lf <图片>`）；不传 `--return-output` 时不进入宿主模式，界面与上游 PaintFE 一致，使用 `Ctrl+S` 保存、`Ctrl+Shift+S` 另存。适合用户单独打开工具编辑图片并保存。
- **API/宿主调用模式**：宿主按本文协议传入 `--return-output/--return-meta`，顶栏出现「完成并返回」按钮，用户编辑后回传结果或取消保留原图。两种模式共用同一编辑器内核与构建产物。

## 1. 一键构建

```bash
# 1) 改版 PaintFE（克隆上游固定提交 -> 应用 patches/paintfe-gui-host-return.patch -> cargo build --release）
bash scripts/build_paintfe_gui_linux.sh
# 产物：build/paintfe_gui/PaintFE

# 2) Lazarus 宿主 Demo（LCL GTK2）
bash scripts/build_host_demo_linux.sh
# 产物：build/host_demo/PaintFEHost

# 3) 运行 Demo
./build/host_demo/PaintFEHost \
  --editor="$PWD/build/paintfe_gui/PaintFE" \
  --image="$PWD/build/host_demo/assets/sample.png"
```

也可以复用已有 PaintFE 源码目录：

```bash
bash scripts/build_paintfe_gui_linux.sh --src /path/to/PaintFE
```

编译依赖：Rust 工具链、GTK3/xcb 等上游系统依赖（见 `scripts/build_linux.sh` 的 `APT_PACKAGES`），Lazarus 2.2+ / FPC 3.2.2（LCL GTK2）。若系统只有 `libgtk-3.so.0` 等运行库而没有 `-dev` 符号链接，脚本会自动在 `build/paintfe-devlib` 生成指向 `.so.0` 的链接并设置 `LIBRARY_PATH`。

## 2. 改版 PaintFE 的宿主协议

### 2.1 命令行

```bash
PaintFE <原图路径> \
  --return-output <输出图路径> \
  [--return-meta <状态.json 路径>] \
  [--return-format png|jpg|jpeg|webp|bmp|tga|tiff|gif|ico] \
  [--return-quality 1..100]
```

- `--return-output`：**启用宿主模式**并指定导出目标；不传时编辑器行为与上游一致，不显示“完成并返回”按钮。
- `--return-meta`：状态文件默认是 `<输出图>.meta.json`。
- `--return-format`：默认沿用输出扩展名（`.png` 等）；拒绝 `.pfe`（PaintFE 工程格式）与 `.psd` 作为平铺导出。
- `--return-quality`：默认 `90`，范围 `1..100`。
- 宿主模式下跳过单实例文件转发：宿主每次拉起都是独立编辑器进程，可同时编辑多张图。

### 2.2 编辑器行为

- 顶栏左侧出现橙色 **“完成并返回”** 按钮，`File` 菜单增加同名菜单项，并支持 `Ctrl+Enter`。
- 点击按钮/菜单/快捷键：合并图层、按目标格式导出到 `--return-output` 路径，原子写出 meta JSON（`status: "ok"`），然后关闭窗口。
- 直接关闭窗口（标题栏关闭 / `Alt+F4`）：不弹保存提示，写出 `status: "cancelled"`、不生成输出图，原图不变。
- 导出失败（写入错误、格式不支持等）：写 `status: "error"` 与 `message`，保留编辑器窗口或按实现返回错误（Pascal 单元会返回失败状态与消息）。

### 2.3 状态 JSON

```json
{
  "version": 1,
  "status": "ok",
  "output": "/path/to/edited.png",
  "source": "/path/to/source.png",
  "format": "png",
  "width": 960,
  "height": 640,
  "bytes": 108199,
  "message": "",
  "unix_ms": 1798390791928
}
```

取消时：`status` 为 `"cancelled"`，`output/format/width/height/bytes` 为 `null`，`message` 为 `"window closed before return"`。

## 3. Pascal 宿主单元 `PaintFE.Editor.Host`

位置：`clients/pascal/PaintFE.Editor.Host.pas`。纯 FPC 单元（不依赖 LCL 或 LingoFuse），依赖标准库 `Process`、`fpjson`、`jsonparser`，Linux/Windows 均可编译。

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
      // 方式 A：阻塞等待（适合控制台/后台任务）
      Res := Host.WaitForCompletion;
      // 方式 B：GUI 里用 Timer 定时调用 Host.CheckCompleted(Res)，结束后再处理
      if Res.Success then
        ShowMessage(Format('已返回 %dx%d %s (%d 字节)', [Res.Width, Res.Height, Res.Format, Res.Bytes]))
      else if Res.Status = phsCancelled then
        ShowMessage('已取消编辑');
    end
    else
      ShowMessage('启动失败：' + Host.LastError);
  finally
    Host.Free;
  end;
end;
```

- `Create(AEditorExe)`：绑定改版 PaintFE 可执行文件路径；支持 `Launch`/`CheckCompleted`/`WaitForCompletion`/`RunAndWait`。
- `Launch(AInputImage, AOutputImage, AMetaFile := '')`：校验路径、转绝对路径、清理旧输出与旧 meta、异步启动编辑器并返回是否成功。
- `CheckCompleted(out Res)`：GUI 定时轮询；编辑器仍在运行时返回 `False`，退出后解析 meta 并返回 `True`。
- `WaitForCompletion`：阻塞等待进程结束并解析 meta。
- `RunAndWait(Input, Output, Meta := '')`：`Launch` + `WaitForCompletion` 组合。
- `LastError`：最近一次启动或参数错误文本。

`TPaintFEReturnResult.Status` 取值：`phsOk`（成功返回输出图）、`phsCancelled`（用户关闭窗口）、`phsLaunchFailed`、`phsMetaMissing`、`phsMetaInvalid`、`phsOutputMissing`、`phsError`。`Success` 仅在 `phsOk` 且输出文件存在时为 `True`。

## 4. Lazarus 宿主 Demo（_1512）

位置：`demos/_1512_PaintFE_HostEditor/`（`PaintFEHost.lfm` + `PaintFEHost.Form.pas` + `PaintFEHost.lpr` + `PaintFEHost.lpi`）。窗体正文 ≥12pt，成对使用 `.lfm/.pas`。

- **用途**：左侧显示用途、操作路径、当前图片、状态与运行日志；右侧预览当前图片；点击“打开 PaintFE 编辑图片”拉起改版 PaintFE，返回后自动刷新预览并显示分辨率/格式/字节数。
- **点击路径**：`打开 PaintFE 编辑图片` → 在 PaintFE 中编辑（如画笔涂抹）→ 点击编辑器顶栏 `完成并返回`（或 `Ctrl+Enter`）→ 回到宿主窗口看到刷新后的图片 → 可点 `重置为原图` 或 `继续在 PaintFE 中编辑`。
- **命令行**：`PaintFEHost --editor=<PaintFE 路径> --image=<原图>`；也可用环境变量 `PAINTFE_EDITOR`、`PAINTFE_DEMO_IMAGE`。
- **取消路径**：在编辑器窗口按 `Alt+F4` 或点标题栏关闭，宿主显示“已取消编辑，继续显示原图（原文件未修改）”，原文件与当前预览保持不变。

## 5. 实跑验证（Linux x86_64，Xvfb 软件渲染）

- 改版 PaintFE 编译：通过（Rust release，46,957,056 字节，SHA-256 `8fc50ae691d55b977f7d660e...`）。
- 宿主 GUI 端到端（画笔涂抹 → 点击“完成并返回”）：通过；meta `status=ok`，960×640 PNG，108,199 字节，3359 个像素相对原图变化；宿主预览刷新并显示返回信息。
- 快捷键与质量参数（`Ctrl+Enter` + `--return-quality 88`）：通过；输出 JPEG 26,698 字节，meta `status=ok`。
- 取消路径（`Alt+F4` 直接关闭）：通过；无输出图，meta `status=cancelled`，原图 SHA-256 不变；宿主保留当前预览。
- Pascal 单元单测（fake editor：ok/cancel/no-meta）：3 场景全部 PASS。
- 截图：`demos/screenshots/_1512_PaintFE_HostEditor_host.png`（宿主初始）、`_1512_PaintFE_HostEditor_editor.png`（编辑器内编辑后，含“完成并返回”按钮）、`_1512_PaintFE_HostEditor_after.png`（返回后宿主刷新）。

说明：

- Xvfb 软件渲染下，启动日志可能出现上游 wgpu `gradient_bgl` 校验警告（`max_storage_buffers_per_shader_stage limit 0`），不影响编辑、导出与回传。
- 自动化测试关闭编辑器窗口请用 `xdotool windowactivate --sync <id>; xdotool key --clearmodifiers alt+F4`；不要用 `xdotool windowclose`（直接 destroy 窗口会触发 winit 错误）。

## 6. 补丁与上游

- 补丁：`patches/paintfe-gui-host-return.patch`
- 上游：<https://github.com/kylejckson/PaintFE>，固定提交 `fcd8fe75f75e9eb69aeee9f97fa3a3710b5315b8`（v1.5.11），MIT。
- 修改文件：新增 `src/host_return.rs`、`src/app/host_return.rs`；修改 `src/app.rs`、`src/app/bootstrap.rs`、`src/app/types.rs`、`src/app/runtime/update/{dialogs_menu,input_shortcuts,lifecycle_async}.rs`、`src/ipc.rs`、`src/lib.rs`、`src/main.rs`。
- 本项目原创部分（Pascal 单元、Lazarus Demo、脚本、补丁与文档）为 Apache-2.0；上游 PaintFE 为 MIT，详见 `LICENSE_OVERVIEW.md`、`THIRD_PARTY_NOTICES.md`。