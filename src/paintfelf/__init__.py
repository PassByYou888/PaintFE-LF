# -*- coding: utf-8 -*-
"""PaintFE-LF: practical image-editing service over LingoFuse.

The package wraps the PaintFE headless engine (Rhai scripting + CLI) and
exposes a small JSON API (`paintfe.*`) on the LingoFuse mesh.
"""

__all__ = ["config", "proto", "ops", "engine", "lfbridge"]
__version__ = "0.1.0"
