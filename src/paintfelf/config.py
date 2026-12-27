# -*- coding: utf-8 -*-
"""Configuration for the PaintFE-LF service.

Machine-specific settings live in ``config/service.json`` (override with the
``PAINTFE_LF_CONFIG`` environment variable or ``--config``).  The repository
root is derived from this file's location so the tree can be copied to another
machine and only that one JSON file needs editing.
"""

from __future__ import annotations

import json
import os
import sys
from typing import Any, Dict, Optional

# ---------------------------------------------------------------------------
# Fixed identity of the service on the LingoFuse mesh.
# ---------------------------------------------------------------------------
SERVICE_APP_NAME = "PaintFE"
DEFAULT_ENDPOINT = "ipc:paintfe"
SERVICE_VERSION = "0.1.0"

ENGINE_NAME = "PaintFE"
ENGINE_UPSTREAM_REPO = "https://github.com/kylejckson/PaintFE"
ENGINE_EXPECTED_VERSION = "1.5.11"

# API names exposed by the service.  The Pascal client mirrors this list in
# clients/pascal/PaintFE.Protocol.pas; keep both in step.
API_INFO = "paintfe.info"
API_HEALTH = "paintfe.health"
API_CAPABILITIES = "paintfe.capabilities"
API_PROBE = "paintfe.probe"
API_EDIT = "paintfe.edit"
API_SCRIPT = "paintfe.script"
API_BATCH = "paintfe.batch"
API_PING = "paintfe.ping"
API_BYE = "paintfe.bye"
API_SHUTDOWN = "paintfe.shutdown"

ALL_APIS = (
    API_INFO,
    API_HEALTH,
    API_CAPABILITIES,
    API_PROBE,
    API_EDIT,
    API_SCRIPT,
    API_BATCH,
    API_PING,
    API_BYE,
    API_SHUTDOWN,
)


def repo_root() -> str:
    """Root of the PaintFE-LF tree (this file is <root>/src/paintfelf/config.py)."""
    return os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def _read_json(path: str) -> Dict[str, Any]:
    try:
        with open(path, "r", encoding="utf-8-sig") as fh:
            data = json.load(fh)
        return data if isinstance(data, dict) else {}
    except Exception:  # noqa: BLE001 - a missing or broken file is reported by caller
        return {}


def config_path(explicit: Optional[str] = None) -> str:
    if explicit:
        return os.path.abspath(explicit)
    env = os.environ.get("PAINTFE_LF_CONFIG")
    if env:
        return os.path.abspath(env)
    return os.path.join(repo_root(), "config", "service.json")


def _expand(value: Any) -> Any:
    if isinstance(value, str):
        return os.path.expandvars(value.replace("${REPO_ROOT}", repo_root()))
    if isinstance(value, list):
        return [_expand(v) for v in value]
    if isinstance(value, dict):
        return {k: _expand(v) for k, v in value.items()}
    return value


def _resolve(path: Optional[str]) -> Optional[str]:
    if not path:
        return path
    if os.path.isabs(path):
        return os.path.normpath(path)
    return os.path.abspath(os.path.join(repo_root(), path))


def load_config(explicit: Optional[str] = None) -> Dict[str, Any]:
    """Load service.json and normalise defaults; relative paths are resolved."""
    path = config_path(explicit)
    cfg = _expand(_read_json(path))
    cfg.setdefault("app", SERVICE_APP_NAME)
    cfg.setdefault("endpoint", DEFAULT_ENDPOINT)
    cfg.setdefault("engine_timeout_s", 120)
    cfg.setdefault("max_input_bytes", 256 * 1024 * 1024)
    cfg.setdefault("max_script_bytes", 256 * 1024)
    cfg.setdefault("max_batch_jobs", 64)
    cfg.setdefault("log_dir", "logs")
    cfg.setdefault("temp_dir", "Temp")
    cfg["log_dir"] = _resolve(str(cfg["log_dir"]))
    cfg["temp_dir"] = _resolve(str(cfg["temp_dir"]))
    if cfg.get("engine_exe"):
        cfg["engine_exe"] = _resolve(str(cfg["engine_exe"]))
    cfg["config_path"] = path
    return cfg


def lingofuse_source() -> Optional[str]:
    """Directory that holds the ``lingofuse`` package (vendor copy wins)."""
    env = os.environ.get("LF_SRC")
    if env and os.path.isdir(env):
        return os.path.abspath(env)
    vendored = os.path.join(repo_root(), "vendor")
    if os.path.isfile(os.path.join(vendored, "lingofuse", "__init__.py")):
        return vendored
    return None


def ensure_lingofuse_importable() -> str:
    """Put the vendored lingofuse checkout ahead of site-packages."""
    src = lingofuse_source()
    if src:
        while src in sys.path:
            sys.path.remove(src)
        sys.path.insert(0, src)
    import lingofuse  # noqa: WPS433 - imported late: pulls the native library

    return os.path.dirname(os.path.abspath(lingofuse.__file__))
