# PaintFE-LF — standalone PaintFE image editor + API/host-callable embedded editor

> A dual-mode independent tool project: use it directly as a standalone image editor (open, edit, save — no host required), or call it as an embedded image editor through the host API. The host launches the modified **PaintFE GUI** with an image, the user edits in the familiar native editor, clicks the orange **“Finish & Return”** button (or presses `Ctrl+Enter`), and the editor exports the result, writes a status JSON and exits. The host reads the status and refreshes its image.

- Upstream editor: **kylejckson/PaintFE** v1.5.11 (Rust, MIT), pinned commit `fcd8fe75f75e9eb69aeee9f97fa3a3710b5315b8`
- Modification: source patch `patches/paintfe-gui-host-return.patch` (adds `src/host_return.rs`, `src/app/host_return.rs`, etc.) — a real GUI change, not a wrapper around the old CLI/API
- Pascal host unit: `clients/pascal/PaintFE.Editor.Host.pas` (FPC 3.2.2, no LCL/LingoFuse dependency)
- Lazarus host demo: `demos/_1512_PaintFE_HostEditor/` (paired `.lfm` + `.pas`, body text ≥12pt)
- Repository: GitHub https://github.com/PassByYou888/PaintFE-LF | Gitee https://gitee.com/passbyyou888/PaintFE-LF
- Release v0.2.1: GitHub https://github.com/PassByYou888/PaintFE-LF/releases/tag/v0.2.1 | Gitee https://gitee.com/passbyyou888/PaintFE-LF/releases/tag/v0.2.1
- Standalone Linux package: `PaintFE-LF-0.2.1-linux-x86_64.tar.gz` (extract and run `./PaintFE-LF/paintfe-lf photo.png`)
- Legacy headless LingoFuse service (`paintfe_lf_service.py`, 6 Pascal client units, CLI/Studio demos) is retained for batch/server automation
- License: Apache-2.0 for original project code; upstream PaintFE is MIT (`THIRD_PARTY_NOTICES.md`)
- Full integration guide: `docs/HOST_EDITOR_INTEGRATION.md`

## Two usage modes (standalone tool + API/host-callable editor)

- **Standalone tool**: extract the release package (or build) and run `./paintfe-lf photo.png`; edit in the native PaintFE window and press `Ctrl+S` to save or `Ctrl+Shift+S` for Save As. No host process or integration code is needed.
- **API/host-callable editor**: a host app launches the editor with the standard `--return-output/--return-meta` protocol or the Pascal `PaintFE.Editor.Host.pas` unit; the user clicks **Finish & Return** to send the image and status JSON back, while closing the window cancels without touching the source.
- Both modes share the same modified native GUI. PaintFE-LF is listed as an independent tool under zpascal.net's Tools & Applications category, selectable alongside Z-PicEditor.

## Host workflow

```mermaid
sequenceDiagram
  participant Host as Host app (Lazarus/FPC etc.)
  participant Editor as Modified PaintFE GUI
  participant FS as Filesystem
  Host->>Editor: PaintFE input.png --return-output out.png --return-meta out.meta.json
  Editor->>FS: user edits natively (brush/crop/color/layers/filters...)
  Editor->>FS: Finish & Return / Ctrl+Enter: export output + atomic meta JSON
  Editor-->>Host: process exits
  Host->>FS: read meta (status/format/width/height/bytes)
  Host->>Host: reload output image and refresh UI
```

- Without `--return-output`, the editor behaves like upstream PaintFE and hides the custom button.
- Host mode bypasses single-instance forwarding, so every launch is an independent editor process.
- Optional `--return-format` and `--return-quality 1..100` (default: output extension, quality 90); `.pfe/.psd` are rejected as flattened output.
- Closing the window directly returns `status: "cancelled"`, writes no output, and leaves the source untouched.

## Quick start (Linux)

### A. Standalone tool (run, edit, save directly)

Download `PaintFE-LF-0.2.1-linux-x86_64.tar.gz` from Releases, extract and run:

```bash
tar -xzf PaintFE-LF-0.2.1-linux-x86_64.tar.gz
./PaintFE-LF/paintfe-lf /path/to/photo.png
```

From a source build, run `./paintfe-lf /path/to/photo.png` (it finds `build/paintfe_gui/PaintFE` automatically, or set `PAINTFE_EDITOR`). Edit and press `Ctrl+S` to save or `Ctrl+Shift+S` for Save As. Without `--return-output`, no host button is shown and behavior matches upstream PaintFE.

### B. Host/API callable mode

```bash
# Requires Rust toolchain, upstream GTK3 system deps, Lazarus 2.2+ / FPC 3.2.2

# 1) clone pinned upstream -> apply patch -> cargo build --release
bash scripts/build_paintfe_gui_linux.sh
# output: build/paintfe_gui/PaintFE

# 2) build the Lazarus host demo
bash scripts/build_host_demo_linux.sh
# output: build/host_demo/PaintFEHost + assets/sample.png

# 3) run
./build/host_demo/PaintFEHost \
  --editor="$PWD/build/paintfe_gui/PaintFE" \
  --image="$PWD/build/host_demo/assets/sample.png"
```

Click path: **Open PaintFE editor** → edit → **Finish & Return** (top bar) / `Ctrl+Enter` → host refreshes preview and shows dimensions/format/bytes. Press `Alt+F4` in the editor to cancel; the host keeps the current image.

## Pascal host API

```pascal
Host := TPaintFEEditorHost.Create('/opt/app/editor/PaintFE');
if Host.Launch('/data/photo.png', '/data/photo.edited.png') then
begin
  Res := Host.WaitForCompletion;   // or Timer + Host.CheckCompleted(Res) in a GUI
  if Res.Success then
    ShowMessage(Format('%dx%d %s (%d bytes)', [Res.Width, Res.Height, Res.Format, Res.Bytes]));
end;
```

Status values: `phsOk / phsCancelled / phsLaunchFailed / phsMetaMissing / phsMetaInvalid / phsOutputMissing / phsError`.

## Verified on Linux x86_64 (Xvfb)

- Modified PaintFE build: OK (`cargo build --release`, 46,957,056 bytes).
- Host GUI end-to-end (brush stroke → Finish & Return): OK; meta `status=ok`, 960×640 PNG, 108,199 bytes, 3359 pixels changed; host preview refreshed.
- Shortcut + quality (`Ctrl+Enter`, `--return-quality 88`): OK; JPEG 26,698 bytes, meta `status=ok`.
- Cancel (`Alt+F4` in editor): OK; no output, meta `status=cancelled`, source SHA-256 unchanged.
- Pascal unit tests (fake editor: ok/cancel/no-meta): 3/3 PASS.

Screenshots: `demos/screenshots/_1512_PaintFE_HostEditor_{host,editor,after}.png`.

## Legacy headless service (optional)

`paintfe_lf_service.py` still exposes 28 composable operations over LingoFuse (`ipc:paintfe`), plus `paintfe.script`, `paintfe.batch`, `paintfe.probe`. Earlier Linux/Windows service and CLI/Studio demo evidence remains under `source-data/`; see `docs/API.md`, `docs/BUILD_AND_RUN.md`, `docs/LINUX_INTEGRATION.md`, `docs/DEMOS.md`.

## Layout

- `patches/paintfe-gui-host-return.patch` — GUI host-return source patch.
- `scripts/build_paintfe_gui_linux.sh` — clone pinned upstream, apply patch and build.
- `paintfe-lf` — standalone launcher; `scripts/package_linux_portable.sh` — build the standalone portable package.
- `scripts/build_host_demo_linux.sh` — build the Lazarus host demo.
- `clients/pascal/PaintFE.Editor.Host.pas` — Pascal host launch/poll/meta unit.
- `demos/_1512_PaintFE_HostEditor/` — Lazarus host demo (`.lfm/.pas/.lpr/.lpi`).
- `demos/_1510_PaintFE_CLI/`, `demos/_1511_PaintFE_Studio/` — legacy demos.
- `paintfe_lf_service.py`, `src/paintfelf/`, `clients/pascal/` — legacy LingoFuse service and client.

## License

Apache-2.0 for original work (`LICENSE`, `LICENSE_OVERVIEW.md`). Upstream PaintFE is MIT by Kyle Jackson; the repository does not bundle its binaries and fetches/patches source via the build script. See `THIRD_PARTY_NOTICES.md`.