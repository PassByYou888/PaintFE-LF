# Platform Compatibility

Verified in release 0.1.0 (legacy service), 0.2.0 (GUI host mode) and 0.2.1 (standalone tool + host mode):

- **Operating system**: Windows x86_64 and Linux x86_64.
- **Control process**: Python 3.10+ standard-library runtime (Python 3.10 on Linux and Python 3.14 on Windows used in verification).
- **Engine**: upstream PaintFE v1.5.11, MIT (kylejckson/PaintFE). Linux: built from source with Rust 1.96.1 (`cargo build --release`, 45 MB binary); Windows: official release `PaintFE.exe` (48,402,432 B). The engine is a CPU tool; no GPU path exists or is required.
- **Protocol**: LingoFuse protocol v1 JSON envelope; `paintfe.*` methods listed in `docs/API.md`; 28 operations and 9 output formats reported by `paintfe.info`.
- **LingoFuse runtime**: Linux prebuilt `libLingoFuse.so` + `libz_ipc.so` + `libmimalloc.so*`; Windows matched four-DLL set (`LingoFuse64.dll`, `z_ipc_64.dll`, `mimalloc64.dll`, `mimalloc-redirect.dll`). Binaries are not tracked in Git.
- **Pascal**: FPC 3.2.2 x86-64 client units compile on both platforms. Windows builds and links both Lazarus/FPC demos with `scripts/build_pascal_demo.ps1`; Linux compiles the console smoke client with `scripts/build_pascal_linux.sh`.
- **Demos**: Linux `demos/_1512_PaintFE_HostEditor` (Lazarus 2.2.0 / FPC 3.2.2, LCL GTK2 build and real GUI run); Windows legacy demos `demos/_1510_PaintFE_CLI` and `demos/_1511_PaintFE_Studio` with evidence in `source-data/win/` and `demos/screenshots/`.

Test matrix:

- Linux: standalone mode (`./paintfe-lf sample.png` → edit → Ctrl+S save, output pixel-diff verified) and GUI host mode end-to-end (`_1512_PaintFE_HostEditor` → modified PaintFE → Finish & Return), plus the legacy service, Python client and FPC 3.2.2 console smoke client.
- Windows: repository `scripts/build_pascal_demo.ps1` build; CLI auto run (`park_dog.jpg`, 2 ops, engine 559 ms); Studio auto run (`--preset=vintage`, 5 ops, engine 394 ms) with `PrintWindow` screenshot.
- Error paths: `INPUT_NOT_FOUND`, `OUTPUT_EXISTS`, `UNKNOWN_OP`, `BAD_OP_PARAM`, `PROBE_UNAVAILABLE` covered by unit tests or documented handler branches in `docs/API.md`.

Not verified in 0.1.0 (honest gaps):

- Delphi compilation of the client units (FPC 3.2.2 only was checked).
- macOS (`PaintFE` ships an official build upstream, but neither the service nor the Pascal units were run there).
- Windows GUI host mode (the modified PaintFE GUI was built and verified on Linux only; the legacy Windows LCL demos are verified).
- Very large batch workloads beyond the configured limits (`max_batch_jobs=64`, `max_input_bytes=256 MiB`); the limits are enforced and reported in `config/service.json`.