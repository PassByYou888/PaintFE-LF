# PaintFE-LF Pascal Demos

The primary Linux demo is `_1512_PaintFE_HostEditor/` (LCL host app that launches the modified PaintFE GUI and refreshes the image after **Finish & Return**). The legacy Windows demos `_1510_PaintFE_CLI` and `_1511_PaintFE_Studio` call the Python service through LingoFuse (`ipc:paintfe`) using the client units and LingoFuse bindings in `common/` and the Z-series units in `zcore/`.

- `_1512_PaintFE_HostEditor/` — Linux Lazarus host editor demo (project `PaintFEHost.lpi`, output `build/host_demo/PaintFEHost`), paired `PaintFEHost.Form.lfm` + `PaintFEHost.Form.pas`; see `../docs/HOST_EDITOR_INTEGRATION.md`.
- `_1510_PaintFE_CLI/` — legacy console demo (project `PaintFE_CLI.lpi`, output `Binary/_1510_PaintFE_CLI.exe`).
- `_1511_PaintFE_Studio/` — legacy one-window LCL image editor demo (project `PaintFE_Studio.lpi`, output `Binary/_1511_PaintFE_Studio.exe`), UI defined in `PaintFEStudio.Form.lfm` with standard LCL controls; supports `--auto` with window capture.
- `common/` — `PaintFE.Types.pas`, `PaintFE.Json.pas`, `PaintFE.Protocol.pas`, `PaintFE.Client.pas`, `PaintFE.Service.Manager.pas`, `PaintFE.Facade.pas`, `PaintFEDemo.Kit.pas`, and `lf/` LingoFuse bindings.
- `zcore/` — Z-series core units needed by the demos and the shared kit.
- `assets/` — two real Pexels photos used by the demos and the documentation.
- `screenshots/` — real demo screenshots (`1511_pascal_studio.jpg` and `_1512_PaintFE_HostEditor_*.png`).

Quick build and run (from the repository root):

```powershell
.\scripts\fetch_runtime.ps1 -Source "<LingoFuse binary directory>"
.\scripts\build_pascal_demo.ps1
.\Binary\_1510_PaintFE_CLI.exe --image=.\demos\assets\park_dog.jpg --preset=natural --base=. --out=Temp\cli_out.jpg --json=Temp\cli_result.json --log=Temp\cli_run.log
.\Binary\_1511_PaintFE_Studio.exe --auto --image=.\demos\assets\park_dog.jpg --preset=vintage --base=. --shot=Temp\studio.png --json=Temp\studio_result.json --log=Temp\studio_run.log
```

Place `PaintFE.exe` (v1.5.11) at `Binary\engine\PaintFE.exe` or `deploy\engine\PaintFE.exe`; the four LingoFuse runtime DLLs go next to the exe in `Binary\`. Set `PAINTFE_LF_PYTHON` when `python` is not on `PATH`.

Detailed usage, `--auto` switches and observed output: `../docs/DEMOS.md`. Demo numbering ledger: `LEDGER.md`. Platform matrix: `../docs/PLATFORM_COMPATIBILITY.md`.

Photo credits: `park_dog.jpg` by Blue Bird (Pexels 7210524), `small_dog.jpg` by Anastasiya Badun (Pexels 18423161), both under the Pexels License; real photographs, not AI-generated.