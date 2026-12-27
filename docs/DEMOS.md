# Demo Guide

There are three Lazarus/FPC demos: `_1512_PaintFE_HostEditor` is the Linux host-app demo that launches the modified PaintFE GUI and refreshes the image after **Finish & Return**; the legacy demos `_1510_PaintFE_CLI` and `_1511_PaintFE_Studio` exercise the PaintFE-LF service over LingoFuse `ipc:paintfe` on a real photo. Both legacy demos share the six `PaintFE.*.pas` client units, `demos/common/PaintFEDemo.Kit.pas`, the LingoFuse Pascal bindings in `demos/common/lf/`, and the Z-series `zcore/` units.

## 1512 — PaintFE Host Editor (Linux)

- Project: `demos/_1512_PaintFE_HostEditor/PaintFEHost.lpi` → `build/host_demo/PaintFEHost`
- Purpose: minimal host application that displays an image, launches the modified PaintFE GUI, waits for the user to click **“完成并返回”** (`Ctrl+Enter`), reads the returned meta JSON and refreshes the preview. Cancel via `Alt+F4` keeps the previous image.
- Build/run: `bash scripts/build_paintfe_gui_linux.sh` then `bash scripts/build_host_demo_linux.sh`, then run `build/host_demo/PaintFEHost --editor=... --image=...`; full protocol and Pascal API are in `docs/HOST_EDITOR_INTEGRATION.md`.
- Verified: Linux x86_64, Lazarus 2.2.0 / FPC 3.2.2; 960×640 PNG 108,199 B returned, 3359 pixels changed; screenshots `demos/screenshots/_1512_PaintFE_HostEditor_{host,editor,after}.png`.

Legacy demos:

Build both from the repository root:

```powershell
.\scripts\fetch_runtime.ps1 -Source "<LingoFuse binary directory>"
.\scripts\build_pascal_demo.ps1
```

Runtime assumptions: the four LingoFuse runtime DLLs sit next to the executables in `Binary\`; the PaintFE engine is at `deploy\engine\PaintFE.exe` (or env `PAINTFE_ENGINE` / `PAINTFE_EXE`); the Python service is started automatically by the demo through `PaintFE.Service.Manager` using `config/service.json`. Set `PAINTFE_LF_PYTHON` if `python` is not on `PATH`, and pass `--base=<repository root>` (or set `PAINTFE_LF_ROOT`) so the manager finds `paintfe_lf_service.py`. Absolute image paths are recommended.

## 1510 — PaintFE CLI

- Project: `demos/_1510_PaintFE_CLI/PaintFE_CLI.lpi` → `Binary/_1510_PaintFE_CLI.exe`
- Purpose: console call; one image, one preset (or custom adjustments), prints timings and writes a result JSON and run log.
- Options: `--image=<file>` (required), `--preset=natural|clean|vintage|mono|custom`, `--brightness=`, `--contrast=`, `--sharpen=`, `--vignette=`, `--rotate=0|90|180|270`, `--resize=<percent>`, `--format=jpeg|png|webp`, `--quality=<1-100>`, `--out=<file>`, `--base=<repo root>`, `--endpoint=ipc:paintfe`, `--no-start`, `--info`, `--json=<path>`, `--log=<path>`.
- Typical invocation:

```powershell
.\Binary\_1510_PaintFE_CLI.exe --image=.\demos\assets\park_dog.jpg --preset=natural --base=. --out=Temp\cli_out.jpg --json=Temp\cli_result.json --log=Temp\cli_run.log
```

- Observed on Windows (Lazarus 4.x / FPC 3.2.2, Python 3.14, official `PaintFE.exe` 1.5.11): `park_dog.jpg` 1280x853 → JPEG 1280x853, 510,131 B, 2 ops (`brightness_contrast 10/8`, `sharpen 1.2`), engine 559 ms, service 0.1.0 with 28 ops and 9 formats. Evidence: `source-data/win/1510_PaintFE_CLI_result.json`, `source-data/win/1510_PaintFE_CLI_run.log`, output image `source-data/win/1510_paintfe_out.jpg`.

## 1511 — PaintFE Studio

- Project: `demos/_1511_PaintFE_Studio/PaintFE_Studio.lpi` → `Binary/_1511_PaintFE_Studio.exe`
- Purpose: one-window LCL image editor demo. Left column: source photo card with **Open image...** and two sample buttons, **Preset adjustments** combo (Natural, Clean, Vintage warm, Mono art, Custom) plus brightness / contrast / sharpen / vignette / rotate / resize / output format controls, **Apply edits** and **Save As...** buttons. Right side: **Original** and **Edited result (PaintFE engine)** previews. Bottom: status line and run log. All controls are defined in `PaintFEStudio.Form.lfm` with LCL standard controls; body text is at least 12 pt; window is 1416 x 939.
- Manual click path: double-click `Binary\_1511_PaintFE_Studio.exe` → click a sample button (or **Open image...**) → choose a preset in the combo or set the adjustment edits → click **Apply edits** → inspect the right-hand preview and status line → click **Save As...** to write the edited image. At exit the demo detaches from the service (it stops only a service it started itself).
- Automation switches: `--auto` (load image, apply edits on a worker thread, capture the window to PNG, save JSON, exit), `--image=<file>`, `--preset=natural|clean|vintage|mono|custom`, `--shot=<png path>`, `--json=<path>`, `--log=<path>`, `--base=<repo root>`, `--endpoint=...`.
- Observed on Windows: `--auto --preset=vintage` on `park_dog.jpg`, 5 ops (`brightness_contrast 6/10`, `sepia 0.45`, `sharpen 0.6`, `noise 6`, `vignette 0.35/0.6`), 1280x853 → 1280x853 JPEG 740,958 B, engine 394 ms; screenshot captured by `PACaptureForm` (Win32 `PrintWindow`) at 1416x939. Evidence: `source-data/win/1511_PaintFE_Studio_result.json`, `_run.log`, `_screen.png`, and `demos/screenshots/1511_pascal_studio.jpg`.

## Shared implementation notes

- `PaintFEDemo.Kit.pas` supplies argument parsing, text measuring/wrapping helpers, FCL-Image loading, logging helpers and `PACaptureForm` (Win32 `PrintWindow` into a `TBitmap`-compatible raster, saved as PNG).
- The Studio runs `Facade.Edit` on a worker thread (`TStudioJob`) and polls completion from a `TTimer`, keeping the window responsive; the preview image is written to `Binary\Temp\paintfe_studio_preview.jpg`.
- Pascal units sync rule: repository `clients\pascal\` is the source of truth; `demos\common\` carries the same six `PaintFE.*.pas` units plus `PaintFEDemo.Kit.pas` and the `lf\` bindings.
- Demo numbering follows the Z-series numbering convention; `_1510` and `_1511` follow the earlier caption demo series. See `demos/LEDGER.md`.

## Photo credits

- `demos/assets/park_dog.jpg` — "A Young Woman Walking a Group of Dogs in a Park" by Blue Bird, Pexels photo 7210524 (https://www.pexels.com/photo/a-young-woman-walking-a-group-of-dogs-in-a-park-7210524/), 1280 x 853, Pexels License (free to use, attribution not required; credited here as a courtesy).
- `demos/assets/small_dog.jpg` — "A Person Walking a Small Dog on a Leash" by Anastasiya Badun, Pexels photo 18423161 (https://www.pexels.com/photo/a-person-walking-a-small-dog-on-a-leash-18423161/), Pexels License.

Both are real photographs, not AI-generated images.