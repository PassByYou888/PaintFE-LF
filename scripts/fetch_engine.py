#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Download the official PaintFE engine build for this repository.

    python3 scripts/fetch_engine.py --platform linux-x64
    python3 scripts/fetch_engine.py --platform windows-x64
    python3 scripts/fetch_engine.py --platform linux-x64 --file /path/to/PaintFE

The script writes deploy_linux/engine/PaintFE (Linux) or deploy/engine/PaintFE.exe
(Windows) plus a VERSION file next to it. GitHub may be slow from some networks:
download the asset manually and pass --file to skip the network.
"""

from __future__ import annotations

import argparse
import io
import os
import shutil
import sys
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERSION = "1.5.11"
TAG = "v" + VERSION
BASE = "https://github.com/kylejckson/PaintFE/releases/download/" + TAG

ASSETS = {
    "linux-x64": ("PaintFE", "deploy_linux/engine", "PaintFE"),
    "windows-x64": ("PaintFE-windows-x64-%s.zip" % TAG, "deploy/engine", "PaintFE.exe"),
}


def _download(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "PaintFE-LF-fetch-engine"})
    print("downloading", url, flush=True)
    with urllib.request.urlopen(req, timeout=600) as resp:  # noqa: S310 - fixed HTTPS host
        return resp.read()


def _write_version(dest_dir: str) -> None:
    with open(os.path.join(dest_dir, "VERSION"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(VERSION + "\n")


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Fetch the official PaintFE engine binary")
    ap.add_argument("--platform", choices=sorted(ASSETS), default="linux-x64" if sys.platform.startswith("linux") else "windows-x64")
    ap.add_argument("--file", default="", help="use a locally downloaded asset instead of the network")
    ap.add_argument("--version", default=VERSION, help="expected PaintFE release version (default %s)" % VERSION)
    args = ap.parse_args(argv)

    asset, dest_rel, exe_name = ASSETS[args.platform]
    dest_dir = os.path.join(ROOT, dest_rel.replace("/", os.sep))
    os.makedirs(dest_dir, exist_ok=True)
    exe_path = os.path.join(dest_dir, exe_name)

    if args.file:
        src = args.file
        if not os.path.isfile(src):
            print("file not found:", src, file=sys.stderr)
            return 2
        if exe_name.lower() in os.path.basename(src).lower() and not src.lower().endswith(".zip"):
            shutil.copyfile(src, exe_path)
        else:
            with zipfile.ZipFile(src) as zf:
                _extract_exe(zf, exe_name, exe_path)
    else:
        try:
            if asset.lower().endswith(".zip"):
                data = _download("%s/%s" % (BASE, asset))
                with zipfile.ZipFile(io.BytesIO(data)) as zf:
                    _extract_exe(zf, exe_name, exe_path)
            else:
                data = _download("%s/%s" % (BASE, asset))
                with open(exe_path, "wb") as fh:
                    fh.write(data)
        except Exception as exc:  # noqa: BLE001
            print("download failed: %s" % exc, file=sys.stderr)
            print("hint: download %s/%s manually and pass --file <path>" % (BASE, asset), file=sys.stderr)
            return 1

    if not sys.platform.startswith("win"):
        try:
            os.chmod(exe_path, 0o755)
        except OSError:
            pass
    _write_version(dest_dir)
    print("engine ready:", exe_path, "size=%d" % os.path.getsize(exe_path))
    return 0


def _extract_exe(zf: zipfile.ZipFile, exe_name: str, exe_path: str) -> None:
    target = None
    for name in zf.namelist():
        if name.replace("\\", "/").rsplit("/", 1)[-1].lower() == exe_name.lower():
            target = name
            break
    if target is None:
        raise RuntimeError("%s not found inside archive (entries: %s)" % (exe_name, ", ".join(zf.namelist()[:10])))
    with zf.open(target) as src, open(exe_path, "wb") as dst:
        shutil.copyfileobj(src, dst)


if __name__ == "__main__":
    raise SystemExit(main())