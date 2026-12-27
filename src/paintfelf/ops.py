# -*- coding: utf-8 -*-
"""Operation registry: request JSON -> PaintFE Rhai script.

Each operation is described once here (name, group, label, parameter schema)
and rendered to the Rhai calls understood by PaintFE's headless batch mode.
The same registry feeds ``paintfe.capabilities`` so callers and the Pascal
client see a single source of truth.
"""

from __future__ import annotations

import json
from typing import Any, Dict, List, Optional, Tuple

from . import proto

MAX_OPS_PER_JOB = 128


def _schema() -> Dict[str, Dict[str, Any]]:
    def p(name: str, kind: str, required: bool = False, **extra: Any) -> Dict[str, Any]:
        item: Dict[str, Any] = {"name": name, "type": kind, "required": required}
        item.update(extra)
        return item

    def op(name: str, group: str, label: str, description: str, params: List[Dict[str, Any]], render):
        return {"name": name, "group": group, "label": label, "description": description, "params": params, "render": render}

    return {
        # ------------------------------------------------------------ geometry
        "crop": op(
            "crop", "geometry", "Crop",
            "Crop the canvas to a pixel rectangle measured from the top-left corner.",
            [p("x", "int", True, min=0), p("y", "int", True, min=0), p("width", "int", True, min=1), p("height", "int", True, min=1)],
            lambda v: "crop_canvas(%d, %d, %d, %d);" % (v["x"], v["y"], v["width"], v["height"]),
        ),
        "resize": op(
            "resize", "geometry", "Resize image",
            "Scale every layer to a new pixel width and height.",
            [p("width", "int", True, min=1), p("height", "int", True, min=1),
             p("method", "str", enum=["nearest", "bilinear", "bicubic", "lanczos"], default="lanczos")],
            lambda v: 'resize_image(%d, %d, "%s");' % (v["width"], v["height"], v["method"]),
        ),
        "resize_canvas": op(
            "resize_canvas", "geometry", "Resize canvas",
            "Extend or crop the canvas around the existing content using an anchor position.",
            [p("width", "int", True, min=1), p("height", "int", True, min=1),
             p("anchor", "str", enum=["top-left", "top-center", "top-right", "center-left", "center", "center-right",
                                       "bottom-left", "bottom-center", "bottom-right", "tl", "tc", "tr", "cl", "c", "cr", "bl", "bc", "br"],
               default="center")],
            lambda v: 'resize_canvas(%d, %d, "%s");' % (v["width"], v["height"], v["anchor"]),
        ),
        "rotate": op(
            "rotate", "geometry", "Rotate 90 degrees",
            "Rotate the whole canvas clockwise by 90, 180 or 270 degrees (or -90 for counter-clockwise 90).",
            [p("degrees", "int", True, enum=[90, 180, 270, -90])],
            lambda v: {90: "rotate_canvas_90cw();", 180: "rotate_canvas_180();", 270: "rotate_canvas_90ccw();", -90: "rotate_canvas_90ccw();"}[v["degrees"]],
        ),
        "flip": op(
            "flip", "geometry", "Flip",
            "Mirror the whole canvas horizontally, vertically, or on both axes.",
            [p("axis", "str", True, enum=["horizontal", "vertical", "both"])],
            lambda v: {"horizontal": "flip_canvas_horizontal();", "vertical": "flip_canvas_vertical();",
                       "both": "flip_canvas_horizontal();\nflip_canvas_vertical();"}[v["axis"]],
        ),
        # ------------------------------------------------------------ colour
        "brightness_contrast": op(
            "brightness_contrast", "adjust", "Brightness / contrast",
            "Adjust brightness (-255..255) and contrast (-255..255); 0 leaves the channel unchanged.",
            [p("brightness", "float", default=0.0, min=-255.0, max=255.0),
             p("contrast", "float", default=0.0, min=-255.0, max=255.0)],
            lambda v: "apply_brightness_contrast(%s, %s);" % (_f(v["brightness"]), _f(v["contrast"])),
        ),
        "exposure": op(
            "exposure", "adjust", "Exposure",
            "Exposure compensation in EV stops (-5..5).",
            [p("ev", "float", True, min=-5.0, max=5.0)],
            lambda v: "apply_exposure(%s);" % _f(v["ev"]),
        ),
        "levels": op(
            "levels", "adjust", "Levels",
            "Remap tonal levels with black point, white point (0..255) and gamma.",
            [p("black", "float", default=0.0, min=0.0, max=255.0),
             p("white", "float", default=255.0, min=0.0, max=255.0),
             p("gamma", "float", default=1.0, min=0.1, max=5.0)],
            lambda v: "apply_levels(%s, %s, %s);" % (_f(v["black"]), _f(v["white"]), _f(v["gamma"])),
        ),
        "hsl": op(
            "hsl", "adjust", "Hue / saturation / lightness",
            "Shift hue in degrees (-180..180), saturation (-100..100) and lightness (-100..100).",
            [p("hue", "float", default=0.0, min=-180.0, max=180.0),
             p("saturation", "float", default=0.0, min=-100.0, max=100.0),
             p("lightness", "float", default=0.0, min=-100.0, max=100.0)],
            lambda v: "apply_hsl(%s, %s, %s);" % (_f(v["hue"]), _f(v["saturation"]), _f(v["lightness"])),
        ),
        "invert": op("invert", "adjust", "Invert", "Invert RGB colours.", [], lambda v: "apply_invert();"),
        "desaturate": op("desaturate", "adjust", "Desaturate", "Convert to greyscale luminance.", [], lambda v: "apply_desaturate();"),
        "sepia": op(
            "sepia", "adjust", "Sepia",
            "Apply a sepia tone; strength is 0..1 (default 1).",
            [p("strength", "float", default=1.0, min=0.0, max=1.0)],
            lambda v: "apply_sepia(%s);" % _f(v["strength"]) if float(v["strength"]) < 1.0 else "apply_sepia();",
        ),
        # ------------------------------------------------------------ filters
        "blur": op(
            "blur", "filter", "Gaussian blur",
            "Gaussian blur with sigma in pixels (0.1..100).",
            [p("sigma", "float", True, min=0.1, max=100.0)],
            lambda v: "apply_blur(%s);" % _f(v["sigma"]),
        ),
        "box_blur": op(
            "box_blur", "filter", "Box blur",
            "Box blur with an integer radius (1..100).",
            [p("radius", "int", True, min=1, max=100)],
            lambda v: "apply_box_blur(%d);" % v["radius"],
        ),
        "motion_blur": op(
            "motion_blur", "filter", "Motion blur",
            "Directional motion blur with angle in degrees and distance in pixels.",
            [p("angle", "float", True, min=-360.0, max=360.0), p("distance", "float", True, min=1.0, max=200.0)],
            lambda v: "apply_motion_blur(%s, %s);" % (_f(v["angle"]), _f(v["distance"])),
        ),
        "sharpen": op(
            "sharpen", "filter", "Sharpen",
            "Unsharp-style sharpening with amount 0..10.",
            [p("amount", "float", True, min=0.0, max=10.0)],
            lambda v: "apply_sharpen(%s);" % _f(v["amount"]),
        ),
        "reduce_noise": op(
            "reduce_noise", "filter", "Reduce noise",
            "Noise reduction with strength 0..10.",
            [p("strength", "float", True, min=0.0, max=10.0)],
            lambda v: "apply_reduce_noise(%s);" % _f(v["strength"]),
        ),
        "median": op(
            "median", "filter", "Median filter",
            "Median filter with an integer radius (1..20).",
            [p("radius", "int", True, min=1, max=20)],
            lambda v: "apply_median(%d);" % v["radius"],
        ),
        "noise": op(
            "noise", "filter", "Add noise",
            "Add random noise; amount 0..100, optional monochrome flag.",
            [p("amount", "float", True, min=0.0, max=100.0), p("monochrome", "bool", default=False)],
            lambda v: "apply_noise(%s, %s);" % (_f(v["amount"]), "true" if v["monochrome"] else "false"),
        ),
        "pixelate": op(
            "pixelate", "filter", "Pixelate",
            "Pixelate with a block size of 1..100 pixels.",
            [p("size", "int", True, min=1, max=100)],
            lambda v: "apply_pixelate(%d);" % v["size"],
        ),
        "crystallize": op(
            "crystallize", "filter", "Crystallize",
            "Crystallize with a cell size of 2..100 pixels.",
            [p("size", "int", True, min=2, max=100)],
            lambda v: "apply_crystallize(%d);" % v["size"],
        ),
        "bulge": op(
            "bulge", "filter", "Bulge",
            "Bulge distortion; amount -1..2.",
            [p("amount", "float", True, min=-1.0, max=2.0)],
            lambda v: "apply_bulge(%s);" % _f(v["amount"]),
        ),
        "twist": op(
            "twist", "filter", "Twist",
            "Twist distortion; angle -360..360 degrees.",
            [p("angle", "float", True, min=-360.0, max=360.0)],
            lambda v: "apply_twist(%s);" % _f(v["angle"]),
        ),
        "glow": op(
            "glow", "filter", "Glow",
            "Bloom/glow with radius 1..100 and intensity 0..2.",
            [p("radius", "float", True, min=1.0, max=100.0), p("intensity", "float", True, min=0.0, max=2.0)],
            lambda v: "apply_glow(%s, %s);" % (_f(v["radius"]), _f(v["intensity"])),
        ),
        "vignette": op(
            "vignette", "filter", "Vignette",
            "Darken the corners; strength 0..1 and softness 0..1.",
            [p("strength", "float", True, min=0.0, max=1.0), p("softness", "float", True, min=0.0, max=1.0)],
            lambda v: "apply_vignette(%s, %s);" % (_f(v["strength"]), _f(v["softness"])),
        ),
        "halftone": op(
            "halftone", "filter", "Halftone",
            "Halftone dots with dot size 2..50.",
            [p("dot_size", "float", True, min=2.0, max=50.0)],
            lambda v: "apply_halftone(%s);" % _f(v["dot_size"]),
        ),
        "ink": op(
            "ink", "filter", "Ink",
            "Ink drawing effect; strength and threshold are 0..1.",
            [p("strength", "float", True, min=0.0, max=1.0), p("threshold", "float", True, min=0.0, max=1.0)],
            lambda v: "apply_ink(%s, %s);" % (_f(v["strength"]), _f(v["threshold"])),
        ),
        "oil_painting": op(
            "oil_painting", "filter", "Oil painting",
            "Oil-painting stylisation with radius 1..10.",
            [p("radius", "int", True, min=1, max=10)],
            lambda v: "apply_oil_painting(%d);" % v["radius"],
        ),
    }


_REGISTRY = _schema()


def _f(value: Any) -> str:
    """Format a float for Rhai without NaN/Inf or locale surprises."""
    return repr(float(value))


def list_operations() -> List[str]:
    return list(_REGISTRY.keys())


def capabilities() -> Dict[str, Any]:
    out = []
    for name, spec in _REGISTRY.items():
        out.append({
            "name": name,
            "group": spec["group"],
            "label": spec["label"],
            "description": spec["description"],
            "params": [dict(p) for p in spec["params"]],
        })
    return {
        "count": len(out),
        "operations": out,
        "formats": ["png", "jpeg", "webp", "bmp", "tga", "ico", "tiff", "gif", "pfe"],
        "notes": [
            "Operations run in the order listed.",
            "An empty ops list re-saves the input (format conversion).",
            "Use paintfe.script for raw Rhai scripts beyond this registry.",
        ],
    }


def _check_value(op_name: str, spec: Dict[str, Any], value: Any) -> Any:
    pname = spec["name"]
    kind = spec["type"]
    where = "%s.%s" % (op_name, pname)
    if kind == "int":
        if isinstance(value, bool) or not isinstance(value, int):
            raise proto.ProtocolError(proto.E_BAD_OP_PARAM, "%s must be an integer" % where)
    elif kind == "float":
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            raise proto.ProtocolError(proto.E_BAD_OP_PARAM, "%s must be a number" % where)
        value = float(value)
        if value != value or value in (float("inf"), float("-inf")):
            raise proto.ProtocolError(proto.E_BAD_OP_PARAM, "%s must be a finite number" % where)
    elif kind == "bool":
        if not isinstance(value, bool):
            raise proto.ProtocolError(proto.E_BAD_OP_PARAM, "%s must be true or false" % where)
    elif kind == "str":
        if not isinstance(value, str):
            raise proto.ProtocolError(proto.E_BAD_OP_PARAM, "%s must be a string" % where)
    if "enum" in spec and value not in spec["enum"]:
        raise proto.ProtocolError(proto.E_BAD_OP_PARAM, "%s must be one of %s" % (where, ", ".join(str(x) for x in spec["enum"])))
    if "min" in spec and isinstance(value, (int, float)) and value < spec["min"]:
        raise proto.ProtocolError(proto.E_BAD_OP_PARAM, "%s must be >= %s" % (where, spec["min"]))
    if "max" in spec and isinstance(value, (int, float)) and value > spec["max"]:
        raise proto.ProtocolError(proto.E_BAD_OP_PARAM, "%s must be <= %s" % (where, spec["max"]))
    return value


def normalize_ops(raw_ops: Any) -> List[Tuple[str, Dict[str, Any]]]:
    """Validate a request ops array and fill defaults. Returns [(op, params)]."""
    if raw_ops is None:
        return []
    if not isinstance(raw_ops, list):
        raise proto.ProtocolError(proto.E_BAD_REQUEST, "'ops' must be an array")
    if len(raw_ops) > MAX_OPS_PER_JOB:
        raise proto.ProtocolError(proto.E_BAD_REQUEST, "too many operations (max %d)" % MAX_OPS_PER_JOB)
    normalized: List[Tuple[str, Dict[str, Any]]] = []
    for idx, item in enumerate(raw_ops):
        if not isinstance(item, dict):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "ops[%d] must be an object" % idx)
        name = item.get("op")
        if not isinstance(name, str) or not name:
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "ops[%d].op is required" % idx)
        spec = _REGISTRY.get(name)
        if spec is None:
            raise proto.ProtocolError(proto.E_UNKNOWN_OP, "unknown operation: %s" % name)
        params: Dict[str, Any] = {}
        known = {p["name"] for p in spec["params"]}
        extra = set(item.keys()) - known - {"op"}
        if extra:
            raise proto.ProtocolError(proto.E_BAD_OP_PARAM, "unknown parameter(s) for %s: %s" % (name, ", ".join(sorted(extra))))
        for pspec in spec["params"]:
            key = pspec["name"]
            if key in item:
                params[key] = _check_value(name, pspec, item[key])
            elif pspec.get("required"):
                raise proto.ProtocolError(proto.E_BAD_OP_PARAM, "%s.%s is required" % (name, key))
            elif "default" in pspec:
                params[key] = pspec["default"]
        normalized.append((name, params))
    return normalized


def build_script(raw_ops: Any) -> Tuple[str, List[Dict[str, Any]]]:
    """Return ``(rhai_script, applied_list)`` for a validated ops array."""
    normalized = normalize_ops(raw_ops)
    lines = []
    applied = []
    for name, params in normalized:
        spec = _REGISTRY[name]
        lines.append(spec["render"](params))
        applied.append({"op": name, "params": params})
    script = "\n".join(lines)
    if script and not script.endswith("\n"):
        script += "\n"
    return script, applied


def describe_op(name: str) -> Optional[Dict[str, Any]]:
    spec = _REGISTRY.get(name)
    if spec is None:
        return None
    return {k: v for k, v in capabilities()["operations"][list(_REGISTRY.keys()).index(name)].items()}
