# PaintFE-LF — a practical image-editing service for Pascal and Linux apps

> A lightweight, practical image-editing service for Pascal (Delphi / Lazarus) and Linux applications. One `paintfe.edit` request crops, resizes, rotates, flips, grades and filters an image; execution is done by the headless CLI and Rhai script engine of the open-source desktop editor **PaintFE** (MIT, Rust).

- Service entry: `paintfe_lf_service.py` (App `PaintFE`, LingoFuse endpoint `ipc:paintfe`, protocol v1)
- Upstream engine: `kylejckson/PaintFE` v1.5.11 (MIT) — https://github.com/kylejckson/PaintFE
- Project repository: GitHub https://github.com/PassByYou888/PaintFE-LF | Gitee https://gitee.com/passbyyou888/PaintFE-LF
- Release v0.1.0: https://github.com/PassByYou888/PaintFE-LF/releases/tag/v0.1.0 | https://gitee.com/passbyyou888/PaintFE-LF/releases/tag/v0.1.0
- License: Apache-2.0 for this wrapper (Python service, Pascal client, scripts, docs); upstream PaintFE stays MIT (see `THIRD_PARTY_NOTICES.md`)

## Why PaintFE-LF

- **Not another Photoshop.** A small native engine invoked headlessly; no heavy runtime, no cloud, no model download.
- **Linux first, Windows too.** The engine ships official builds for both; the service is pure Python 3.10+ stdlib (Pillow optional for `probe`).
- **Easy to embed.** JSON envelopes over LingoFuse IPC; a 6-unit Pascal client with auto-start process manager is included; any other language can speak the same JSON.
- **Friendly editing UI exists upstream.** PaintFE itself is a full desktop editor (24 tools, layers, filters, 26 UI languages); this project exposes its engine to your own UI.
- **28 composable operations and 9 output formats.** Crop, resize, canvas, rotate, flip, brightness/contrast, exposure, levels, HSL, invert, desaturate, sepia, blurs, sharpen, denoise, median, noise, pixelate, crystallize, bulge, twist, glow, vignette, halftone, ink, oil painting. Formats: png, jpeg, webp, bmp, tga, ico, tiff, gif, pfe.

Selection notes (GitHub stars as of 2026-12-27; full matrix in `docs/UPSTREAM_SELECTION.md`):

| Candidate | Stars | Verdict |
| --- | --- | --- |
| photocraft | 86k | Photoshop-scale rewrite, too heavy |
| Graphite | 28k | Full 2D creative suite, too heavy |
| lightcraft / RapidRAW | 17k / 11.7k | RAW developers (AGPL for RapidRAW) |
| ImageToolbox | 16k | Android only |
| JS web editors (4 projects) | 3.5k-8k | Web apps, no headless CLI |
| Pinta | 4.2k | GTK app without automation API |
| **PaintFE** | **434** | **Selected**: active, native, headless CLI |

## Architecture

```mermaid
flowchart LR
  APP["Your app / demo<br/>Pascal or any language"] -->|"JSON over LingoFuse ipc:paintfe"| SVC["paintfe_lf_service.py<br/>App PaintFE, protocol v1"]
  SVC -->|"Rhai script + flags"| ENG["PaintFE headless CLI<br/>upstream v1.5.11, CPU"]
  ENG --> OUT["Output image / result JSON"]
```

## Quick start (Linux)

```bash
python3 -m pip install -r requirements.txt
python3 scripts/fetch_engine.py --platform linux-x64
# or build from source: bash scripts/build_linux.sh --from <PaintFE-src-dir>
python3 paintfe_lf_service.py --health
python3 paintfe_lf_service.py --selftest --input tests/assets/sample.png \
  --output Temp/out.jpg --format jpeg --quality 90 --overwrite \
  --ops '[{"op":"resize","width":480,"height":360},{"op":"sepia"}]'
LD_LIBRARY_PATH="$PWD/deploy_linux/lib" python3 paintfe_lf_service.py   # serve on ipc:paintfe
```

## Quick start (Windows)

```powershell
python scripts\fetch_engine.py --platform windows-x64
python paintfe_lf_service.py --health
python paintfe_lf_service.py
.\scripts\fetch_runtime.ps1 -Source "<LingoFuse binary directory>"
.\scripts\build_pascal_demo.ps1
```

Two Lazarus/FPC demos live in `demos/`: `_1510_PaintFE_CLI` and `_1511_PaintFE_Studio`; see `docs/DEMOS.md`.

## Pascal API in one glance

```pascal
uses PaintFE.Types, PaintFE.Protocol, PaintFE.Facade;
Facade := TPAINTFEFacade.Create('', PAINTFE_DEFAULT_ENDPOINT, True);
Ops := TPAINTFEOpsBuilder.Create;
Ops.AddCrop(60, 40, 760, 520).AddResize(480, 360).AddBrightnessContrast(12, 8).AddSharpen(1.5);
R := Facade.Edit('in.png', 'out.jpg', Ops, 'jpeg', 90);
```

Units: `PaintFE.Types`, `PaintFE.Json`, `PaintFE.Protocol`, `PaintFE.Client`, `PaintFE.Service.Manager`, `PaintFE.Facade` plus `lf/lingofuse_import.pas` and `lf/lingofuse_helper.pas`.

## Measured on a CPU-only x86_64 Linux machine

- Upstream `cargo build --release`: finished in 16m30s, binary 45 MB (v1.5.11).
- Headless CLI chain (crop → resize → brightness/contrast → sharpen → vignette → rotate → JPEG q90): 960x640 → 360x480 in ~374 ms.
- `python3 -m unittest discover -s tests`: 14 tests OK (`source-data/linux/unittest_linux.txt`).
- End-to-end: FPC 3.2.2 client → auto-started Python service → `info / health / probe / edit / bye / shutdown` OK, ~233 ms engine time (`source-data/linux/linux_smoke_result.txt`).

## Measured on Windows x86_64

- `scripts\build_pascal_demo.ps1` (Lazarus 4.x / FPC 3.2.2): `_1510_PaintFE_CLI.exe` 8,750,230 B and `_1511_PaintFE_Studio.exe` 13,852,672 B built and linked.
- CLI demo: `park_dog.jpg` 1280x853 → 1280x853 JPEG 510,131 B, 2 ops, engine 559 ms (`source-data/win/`).
- Studio demo: `--auto --preset=vintage`, 5 ops, engine 394 ms, output 740,958 B; screenshot `demos/screenshots/1511_pascal_studio.jpg`, evidence in `source-data/win/`.
- Demo guide: `docs/DEMOS.md`; compatibility matrix and gaps: `docs/PLATFORM_COMPATIBILITY.md`.

## Layout

`paintfe_lf_service.py` entry, `src/paintfelf/` Python package, `clients/pascal/` Pascal client, `config/service.json`, `demos/` Lazarus demos, `docs/` API and integration notes, `scripts/` build helpers, `tests/`, `vendor/lingofuse/` Python binding, `source-data/` evidence.

## License

Apache-2.0 for original work (`LICENSE`, `LICENSE_OVERVIEW.md`). Upstream PaintFE is MIT by Kyle Jackson and is not bundled in this repository. See `THIRD_PARTY_NOTICES.md`.