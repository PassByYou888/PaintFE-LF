# -*- coding: utf-8 -*-
"""PaintFE engine adapter: validate requests and drive the headless CLI.

The service never edits pixels in Python.  Every edit is a generated Rhai
script executed by the real PaintFE engine in ``--input ... --script ...
--output ...`` mode, which keeps behaviour identical to the desktop editor.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
from typing import Any, Dict, List, Optional

from . import config, ops, proto

SUPPORTED_FORMATS = ("png", "jpeg", "webp", "bmp", "tga", "ico", "tiff", "gif", "pfe", "psd")

try:  # optional metadata probe; the engine itself has no Python dependency
    from PIL import Image as _PILImage

    _PIL_AVAILABLE = True
except Exception:  # noqa: BLE001
    _PILImage = None  # type: ignore[assignment]
    _PIL_AVAILABLE = False


class Engine:
    """Process adapter around the PaintFE executable."""

    def __init__(self, cfg: Dict[str, Any]) -> None:
        self.cfg = cfg
        self._exe_cache: Optional[str] = None
        self._version_cache: Optional[str] = None
        self.started_at = time.time()

    # ------------------------------------------------------------ discovery
    def _candidate_names(self) -> List[str]:
        if sys.platform == "win32":
            return ["PaintFE.exe", "paintfe.exe"]
        return ["PaintFE", "paintfe"]

    def find_exe(self) -> str:
        if self._exe_cache is not None:
            return self._exe_cache
        root = config.repo_root()
        candidates: List[str] = []
        for env_name in ("PAINTFE_ENGINE", "PAINTFE_EXE"):
            env = os.environ.get(env_name)
            if env:
                candidates.append(env)
        if self.cfg.get("engine_exe"):
            candidates.append(str(self.cfg["engine_exe"]))
        dirs = [
            os.path.join(root, "deploy", "engine"),
            os.path.join(root, "deploy_linux", "engine"),
            os.path.join(root, "engine"),
            os.path.join(os.path.dirname(root), "PaintFE", "bin"),
            os.path.join(os.path.dirname(root), "PaintFE", "src", "target", "release"),
            os.path.join(os.path.dirname(root), "PaintFE", "src", "target", "debug"),
        ]
        for d in dirs:
            for n in self._candidate_names():
                candidates.append(os.path.join(d, n))
        for n in ("paintfe", "PaintFE"):
            w = shutil.which(n)
            if w:
                candidates.append(w)
        for c in candidates:
            c = os.path.abspath(os.path.expanduser(c))
            if os.path.isfile(c):
                self._exe_cache = c
                return c
        self._exe_cache = ""
        return ""

    def available(self) -> bool:
        return bool(self.find_exe())

    def version(self) -> str:
        if self._version_cache is not None:
            return self._version_cache
        exe = self.find_exe()
        ver = ""
        if exe:
            ver_file = os.path.join(os.path.dirname(exe), "VERSION")
            if os.path.isfile(ver_file):
                try:
                    with open(ver_file, "r", encoding="utf-8") as fh:
                        ver = fh.read().strip().splitlines()[0].strip()
                except Exception:  # noqa: BLE001
                    ver = ""
            if not ver:
                try:
                    p = subprocess.run([exe, "--version"], capture_output=True, text=True, timeout=10,
                                       creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
                    m = re.search(r"(\d+\.\d+(?:\.\d+)?)", (p.stdout or "") + " " + (p.stderr or ""))
                    if p.returncode == 0 and m:
                        ver = m.group(1)
                except Exception:  # noqa: BLE001
                    ver = ""
        self._version_cache = ver
        return ver

    # ---------------------------------------------------------------- helpers
    def _abspath(self, path: str) -> str:
        return os.path.abspath(os.path.expanduser(path))

    def _resolve_input(self, path: Any) -> str:
        if not isinstance(path, str) or not path.strip():
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "'input' is required")
        p = self._abspath(path.strip())
        if not os.path.exists(p):
            raise proto.ProtocolError(proto.E_INPUT_NOT_FOUND, "input image not found: %s" % path)
        if not os.path.isfile(p):
            raise proto.ProtocolError(proto.E_INPUT_UNREADABLE, "input path is not a file: %s" % path)
        size = os.path.getsize(p)
        limit = int(self.cfg.get("max_input_bytes") or 0)
        if limit > 0 and size > limit:
            raise proto.ProtocolError(proto.E_INPUT_TOO_LARGE, "input is %d bytes; limit is %d" % (size, limit))
        return p

    def _resolve_output(self, path: Any, overwrite: bool) -> str:
        if not isinstance(path, str) or not path.strip():
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "'output' is required")
        p = self._abspath(path.strip())
        parent = os.path.dirname(p)
        if not parent:
            raise proto.ProtocolError(proto.E_OUTPUT_INVALID, "output has no parent directory")
        if os.path.isdir(p):
            raise proto.ProtocolError(proto.E_OUTPUT_INVALID, "output is a directory: %s" % path)
        if os.path.exists(p) and not overwrite:
            raise proto.ProtocolError(proto.E_OUTPUT_EXISTS, "output already exists (pass overwrite=true): %s" % path)
        try:
            os.makedirs(parent, exist_ok=True)
        except Exception as exc:  # noqa: BLE001
            raise proto.ProtocolError(proto.E_OUTPUT_FAILED, "cannot create output directory: %s" % exc)
        return p

    def _normalise_format(self, fmt: Any, output: str) -> str:
        if fmt is None or (isinstance(fmt, str) and not fmt.strip()):
            ext = os.path.splitext(output)[1].lower().lstrip(".")
            return "jpeg" if ext == "jpg" else (ext or "png")
        if not isinstance(fmt, str):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "'format' must be a string")
        f = fmt.strip().lower().lstrip(".")
        if f == "jpg":
            f = "jpeg"
        if f not in SUPPORTED_FORMATS:
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "unsupported output format: %s" % fmt)
        return f

    def _normalise_quality(self, quality: Any) -> Optional[int]:
        if quality is None:
            return None
        if isinstance(quality, bool) or not isinstance(quality, int) or not (1 <= quality <= 100):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "'quality' must be an integer 1..100")
        return quality

    def _check_timeout(self, timeout_s: Any) -> float:
        if timeout_s is None:
            return float(self.cfg.get("engine_timeout_s") or 120)
        if isinstance(timeout_s, bool) or not isinstance(timeout_s, (int, float)) or timeout_s <= 0 or timeout_s > 3600:
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "'timeout_s' must be a positive number <= 3600")
        return float(timeout_s)

    def probe(self, path: Any) -> Dict[str, Any]:
        p = self._resolve_input(path)
        size = os.path.getsize(p)
        result: Dict[str, Any] = {"input": p, "bytes": size, "probe_engine": "pillow" if _PIL_AVAILABLE else "none"}
        if _PIL_AVAILABLE:
            try:
                with _PILImage.open(p) as im:  # type: ignore[union-attr]
                    result.update({
                        "width": int(im.width),
                        "height": int(im.height),
                        "format": (im.format or os.path.splitext(p)[1].lstrip(".")).lower(),
                        "mode": im.mode,
                        "frames": int(getattr(im, "n_frames", 1) or 1),
                    })
                return result
            except Exception as exc:  # noqa: BLE001
                raise proto.ProtocolError(proto.E_PROBE_UNAVAILABLE, "cannot read image metadata: %s" % exc)
        raise proto.ProtocolError(proto.E_PROBE_UNAVAILABLE,
                                  "image metadata probe needs Pillow (pip install pillow)")

    # ------------------------------------------------------------------- run
    def _run_process(self, args: List[str], timeout_s: float) -> Dict[str, Any]:
        exe = self.find_exe()
        if not exe:
            raise proto.ProtocolError(proto.E_ENGINE_NOT_FOUND,
                                      "PaintFE executable not found; set engine_exe in config/service.json or PAINTFE_ENGINE")
        cmd = [exe] + args
        started = time.perf_counter()
        try:
            proc = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=timeout_s,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
            )
        except FileNotFoundError as exc:
            raise proto.ProtocolError(proto.E_ENGINE_NOT_FOUND, "cannot start PaintFE: %s" % exc)
        except subprocess.TimeoutExpired as exc:
            raise proto.ProtocolError(proto.E_ENGINE_TIMEOUT, "PaintFE timed out after %.0f s" % timeout_s,
                                      (exc.stderr or "")[-1500:] if isinstance(exc.stderr, str) else "")
        elapsed_ms = round((time.perf_counter() - started) * 1000.0, 2)
        return {"returncode": proc.returncode, "stdout": proc.stdout or "", "stderr": proc.stderr or "", "elapsed_ms": elapsed_ms}

    def _execute(self, input_path: str, output_path: str, script_text: str, fmt: str,
                 quality: Optional[int], overwrite: bool, timeout_s: float) -> Dict[str, Any]:
        temp_dir = self.cfg.get("temp_dir") or os.path.join(config.repo_root(), "Temp")
        os.makedirs(temp_dir, exist_ok=True)
        script_path = ""
        args: List[str] = ["--input", input_path, "--output", output_path]
        try:
            if script_text.strip():
                script_path = os.path.join(temp_dir, "paintfe_%s.rhai" % uuid.uuid4().hex[:12])
                with open(script_path, "w", encoding="utf-8", newline="\n") as fh:
                    fh.write(script_text)
                args.extend(["--script", script_path])
            if fmt:
                args.extend(["--format", fmt])
            if quality is not None:
                args.extend(["--quality", str(quality)])
            if overwrite:
                args.append("--overwrite")
            proc = self._run_process(args, timeout_s)
        finally:
            if script_path:
                try:
                    os.remove(script_path)
                except OSError:
                    pass
        if proc["returncode"] != 0:
            detail = (proc["stderr"] or proc["stdout"] or "").strip()
            raise proto.ProtocolError(proto.E_ENGINE_FAILED,
                                      "PaintFE failed (exit %d)" % proc["returncode"], detail)
        if not os.path.isfile(output_path) or os.path.getsize(output_path) <= 0:
            raise proto.ProtocolError(proto.E_OUTPUT_FAILED, "PaintFE finished without a usable output file",
                                      (proc["stderr"] or proc["stdout"] or "")[-1000:])
        return proc

    def run_script(self, params: Dict[str, Any]) -> Dict[str, Any]:
        if not isinstance(params, dict):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "request data must be an object")
        input_path = self._resolve_input(params.get("input"))
        overwrite = bool(params.get("overwrite", False))
        output_path = self._resolve_output(params.get("output"), overwrite)
        if os.path.normcase(input_path) == os.path.normcase(output_path):
            raise proto.ProtocolError(proto.E_OUTPUT_INVALID, "output must differ from input")
        script = params.get("script")
        if not isinstance(script, str):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "'script' must be a string")
        if len(script.encode("utf-8")) > int(self.cfg.get("max_script_bytes") or 262144):
            raise proto.ProtocolError(proto.E_SCRIPT_TOO_LARGE, "script exceeds max_script_bytes")
        fmt = self._normalise_format(params.get("format"), output_path)
        quality = self._normalise_quality(params.get("quality"))
        timeout_s = self._check_timeout(params.get("timeout_s"))
        result: Dict[str, Any] = {
            "input": input_path,
            "output": output_path,
            "format": fmt,
            "quality": quality if quality is not None else 90,
            "script": script,
            "dry_run": bool(params.get("dry_run", False)),
        }
        if not result["dry_run"]:
            try:
                in_meta = self.probe(input_path)
                result["input_width"] = in_meta.get("width")
                result["input_height"] = in_meta.get("height")
            except proto.ProtocolError:
                pass
            proc = self._execute(input_path, output_path, script, fmt, quality, overwrite, timeout_s)
            result["engine_ms"] = proc["elapsed_ms"]
            if proc["stdout"].strip():
                result["engine_stdout"] = proc["stdout"].strip()[-2000:]
            result["output_bytes"] = os.path.getsize(output_path)
            try:
                meta = self.probe(output_path)
                result["width"] = meta.get("width")
                result["height"] = meta.get("height")
            except proto.ProtocolError:
                pass
        return result

    def edit(self, params: Dict[str, Any]) -> Dict[str, Any]:
        if not isinstance(params, dict):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "request data must be an object")
        raw_ops = params.get("ops")
        script, applied = ops.build_script(raw_ops)
        request = dict(params)
        request["script"] = script
        result = self.run_script(request)
        result["ops"] = applied
        return result

    def batch(self, params: Dict[str, Any]) -> Dict[str, Any]:
        if not isinstance(params, dict):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "request data must be an object")
        jobs = params.get("jobs")
        if not isinstance(jobs, list):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "'jobs' must be an array")
        if len(jobs) > int(self.cfg.get("max_batch_jobs") or 64):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "too many jobs (max %d)" % int(self.cfg.get("max_batch_jobs") or 64))
        results: List[Dict[str, Any]] = []
        succeeded = 0
        failed = 0
        started = time.perf_counter()
        for idx, job in enumerate(jobs):
            item_started = time.perf_counter()
            try:
                if not isinstance(job, dict):
                    raise proto.ProtocolError(proto.E_BAD_REQUEST, "jobs[%d] must be an object" % idx)
                data = self.edit(job)
                item = {"index": idx, "ok": True, "data": data}
                succeeded += 1
            except proto.ProtocolError as exc:
                item = {"index": idx, "ok": False, "error": {"code": exc.code, "message": exc.message, "detail": exc.detail}}
                failed += 1
            except Exception as exc:  # noqa: BLE001
                code, msg, detail = proto.classify(exc)
                item = {"index": idx, "ok": False, "error": {"code": code, "message": msg, "detail": detail}}
                failed += 1
            item["elapsed_ms"] = round((time.perf_counter() - item_started) * 1000.0, 2)
            results.append(item)
        return {
            "total": len(jobs),
            "succeeded": succeeded,
            "failed": failed,
            "elapsed_ms": round((time.perf_counter() - started) * 1000.0, 2),
            "results": results,
        }
