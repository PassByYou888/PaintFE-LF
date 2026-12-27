# -*- coding: utf-8 -*-
"""Command line entry point for the PaintFE-LF service (App "PaintFE", endpoint ipc:paintfe).

    python paintfe_lf_service.py                  # bind ipc:paintfe and serve until paintfe.shutdown
    python paintfe_lf_service.py --endpoint ipc:paintfe_dev
    python paintfe_lf_service.py --info           # print service info JSON and exit
    python paintfe_lf_service.py --capabilities   # print operation registry JSON and exit
    python paintfe_lf_service.py --probe IMAGE
    python paintfe_lf_service.py --selftest --input in.png --output out.png --ops '[{"op":"resize","width":320,"height":240}]'
"""

from __future__ import annotations

import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")
if SRC not in sys.path:
    sys.path.insert(0, SRC)

DEPLOY = os.path.join(HERE, "deploy")
if os.name == "nt":
    # LingoFuse64.dll / z_ipc_64.dll live in deploy\; add it to the DLL search path.
    try:
        os.add_dll_directory(DEPLOY)
    except Exception:  # noqa: BLE001
        pass
    os.environ["PATH"] = DEPLOY + os.pathsep + os.environ.get("PATH", "")
elif sys.platform.startswith("linux"):
    lb = os.path.join(DEPLOY + "_linux", "lib")
    if os.path.isdir(lb):
        cur = os.environ.get("LD_LIBRARY_PATH", "")
        parts = cur.split(":") if cur else []
        if lb not in parts:
            os.environ["LD_LIBRARY_PATH"] = ":".join([lb] + parts)


class _Tee:
    def __init__(self, path):
        os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
        self._fh = open(path, "a", encoding="utf-8", buffering=1)
        self._lock = __import__("threading").Lock()

    def log(self, msg):
        import time

        line = "%s %s" % (time.strftime("%Y-%m-%d %H:%M:%S"), msg)
        with self._lock:
            try:
                print(msg, flush=True)
            except Exception:  # noqa: BLE001
                pass
            try:
                self._fh.write(line + "\n")
                self._fh.flush()
            except Exception:  # noqa: BLE001
                pass


def _print_health(cfg):
    from paintfelf.engine import Engine

    eng = Engine(cfg)
    print(json.dumps({
        "engine_found": eng.available(),
        "engine_path": eng.find_exe(),
        "engine_version": eng.version(),
        "platform": sys.platform,
    }, ensure_ascii=False, indent=2))


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(prog="paintfe_lf_service", description="PaintFE-LF image editing service over LingoFuse")
    ap.add_argument("--config", default=None, help="service.json path (default: config/service.json)")
    ap.add_argument("--endpoint", default=None, help="LingoFuse endpoint (default from config: ipc:paintfe)")
    ap.add_argument("--info", action="store_true", help="print paintfe.info JSON and exit")
    ap.add_argument("--health", action="store_true", help="print engine health JSON and exit")
    ap.add_argument("--capabilities", action="store_true", help="print the operation registry JSON and exit")
    ap.add_argument("--probe", default=None, help="probe one image and print metadata JSON")
    ap.add_argument("--selftest", action="store_true", help="run one edit request in-process and exit")
    ap.add_argument("--input", default=None, help="input image for --selftest")
    ap.add_argument("--output", default=None, help="output image for --selftest")
    ap.add_argument("--ops", default=None, help="JSON ops array for --selftest")
    ap.add_argument("--script", default=None, help="Rhai script text for --selftest")
    ap.add_argument("--format", default=None)
    ap.add_argument("--quality", type=int, default=None)
    ap.add_argument("--overwrite", action="store_true")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args(argv)

    from paintfelf import config, ops, proto
    from paintfelf.engine import Engine

    cfg = config.load_config(args.config)

    if args.info:
        eng = Engine(cfg)
        exe = eng.find_exe()
        print(json.dumps({
            "name": "PaintFE-LF",
            "service": cfg.get("app") or config.SERVICE_APP_NAME,
            "version": config.SERVICE_VERSION,
            "api_version": proto.PROTOCOL_VERSION,
            "endpoint": args.endpoint or cfg.get("endpoint") or config.DEFAULT_ENDPOINT,
            "engine": {"name": config.ENGINE_NAME, "version": eng.version(),
                       "expected_version": config.ENGINE_EXPECTED_VERSION,
                       "available": bool(exe), "platform": sys.platform},
            "operations": len(ops.list_operations()),
            "formats": list(ops.capabilities()["formats"]),
        }, ensure_ascii=False, indent=2))
        return 0
    if args.health:
        _print_health(cfg)
        return 0
    if args.capabilities:
        print(json.dumps(ops.capabilities(), ensure_ascii=False, indent=2))
        return 0

    eng = Engine(cfg)
    if args.probe:
        try:
            print(json.dumps(proto.ok(config.API_PROBE, eng.probe(args.probe)), ensure_ascii=False, indent=2))
            return 0
        except proto.ProtocolError as exc:
            print(json.dumps(proto.error(config.API_PROBE, exc.code, exc.message, exc.detail), ensure_ascii=False, indent=2))
            return 1
    if args.selftest:
        req = {
            "input": args.input,
            "output": args.output,
            "format": args.format,
            "quality": args.quality,
            "overwrite": bool(args.overwrite),
        }
        try:
            if args.script:
                req["script"] = args.script
                result = eng.run_script(req)
            else:
                req["ops"] = json.loads(args.ops) if args.ops else []
                result = eng.edit(req)
            print(json.dumps(proto.ok(config.API_EDIT, result), ensure_ascii=False, indent=2))
            return 0
        except proto.ProtocolError as exc:
            print(json.dumps(proto.error(config.API_EDIT, exc.code, exc.message, exc.detail), ensure_ascii=False, indent=2))
            return 1

    from paintfelf.lfbridge import PaintFEService

    log_path = os.path.join(cfg.get("log_dir") or os.path.join(HERE, "logs"), "paintfe_service.log")
    tee = _Tee(log_path)
    svc = PaintFEService(cfg, endpoint=args.endpoint, logger=tee.log, verbose=args.verbose, engine=eng)
    try:
        svc.start()
    except Exception as exc:  # noqa: BLE001
        tee.log("[paintfe.service] failed to start: %s: %s" % (type(exc).__name__, exc))
        return 2
    try:
        while True:
            import time

            time.sleep(0.5)
    except KeyboardInterrupt:
        svc.stop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
