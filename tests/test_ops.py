# -*- coding: utf-8 -*-
"""Unit tests for the operation registry (request JSON -> Rhai script)."""

import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

from paintfelf import ops, proto  # noqa: E402


class OpsTests(unittest.TestCase):
    def test_registry_count_and_formats(self):
        caps = ops.capabilities()
        self.assertEqual(caps["count"], 28)
        self.assertIn("png", caps["formats"])
        self.assertIn("jpeg", caps["formats"])
        self.assertIn("webp", caps["formats"])

    def test_geometry_script(self):
        script, applied = ops.build_script([
            {"op": "crop", "x": 10, "y": 20, "width": 300, "height": 200},
            {"op": "resize", "width": 640, "height": 480},
            {"op": "resize_canvas", "width": 800, "height": 600, "anchor": "center"},
            {"op": "rotate", "degrees": 90},
            {"op": "flip", "axis": "both"},
        ])
        self.assertEqual(
            script,
            'crop_canvas(10, 20, 300, 200);\n'
            'resize_image(640, 480, "lanczos");\n'
            'resize_canvas(800, 600, "center");\n'
            'rotate_canvas_90cw();\n'
            'flip_canvas_horizontal();\nflip_canvas_vertical();\n',
        )
        self.assertEqual(len(applied), 5)

    def test_adjust_and_filter_script(self):
        script, _ = ops.build_script([
            {"op": "brightness_contrast", "brightness": 10, "contrast": 5},
            {"op": "exposure", "ev": 0.5},
            {"op": "levels", "black": 4, "white": 250, "gamma": 1.1},
            {"op": "hsl", "hue": 12, "saturation": 10, "lightness": -5},
            {"op": "invert"},
            {"op": "desaturate"},
            {"op": "sepia"},
            {"op": "blur", "sigma": 2.5},
            {"op": "box_blur", "radius": 3},
            {"op": "motion_blur", "angle": 45, "distance": 12},
            {"op": "sharpen", "amount": 1.5},
            {"op": "reduce_noise", "strength": 2},
            {"op": "median", "radius": 2},
            {"op": "noise", "amount": 8, "monochrome": True},
            {"op": "pixelate", "size": 12},
            {"op": "crystallize", "size": 8},
            {"op": "bulge", "amount": 0.4},
            {"op": "twist", "angle": 30},
            {"op": "glow", "radius": 12, "intensity": 0.5},
            {"op": "vignette", "strength": 0.4, "softness": 0.6},
            {"op": "halftone", "dot_size": 6},
            {"op": "ink", "strength": 0.7, "threshold": 0.5},
            {"op": "oil_painting", "radius": 3},
        ])
        for expected in (
            "apply_brightness_contrast(10.0, 5.0);",
            "apply_exposure(0.5);",
            "apply_levels(4.0, 250.0, 1.1);",
            "apply_hsl(12.0, 10.0, -5.0);",
            "apply_invert();",
            "apply_desaturate();",
            "apply_sepia();",
            "apply_blur(2.5);",
            "apply_box_blur(3);",
            "apply_motion_blur(45.0, 12.0);",
            "apply_sharpen(1.5);",
            "apply_reduce_noise(2.0);",
            "apply_median(2);",
            "apply_noise(8.0, true);",
            "apply_pixelate(12);",
            "apply_crystallize(8);",
            "apply_bulge(0.4);",
            "apply_twist(30.0);",
            "apply_glow(12.0, 0.5);",
            "apply_vignette(0.4, 0.6);",
            "apply_halftone(6.0);",
            "apply_ink(0.7, 0.5);",
            "apply_oil_painting(3);",
        ):
            self.assertIn(expected, script)

    def test_empty_ops_resave(self):
        script, applied = ops.build_script([])
        self.assertEqual(script, "")
        self.assertEqual(applied, [])

    def test_unknown_op_rejected(self):
        with self.assertRaises(proto.ProtocolError) as ctx:
            ops.build_script([{"op": "magic_wand"}])
        self.assertEqual(ctx.exception.code, proto.E_UNKNOWN_OP)

    def test_extra_param_rejected(self):
        with self.assertRaises(proto.ProtocolError) as ctx:
            ops.build_script([{"op": "blur", "sigma": 2, "radius": 2}])
        self.assertEqual(ctx.exception.code, proto.E_BAD_OP_PARAM)

    def test_range_and_enum_checks(self):
        with self.assertRaises(proto.ProtocolError):
            ops.build_script([{"op": "rotate", "degrees": 45}])
        with self.assertRaises(proto.ProtocolError):
            ops.build_script([{"op": "sepia", "strength": 2.0}])
        with self.assertRaises(proto.ProtocolError):
            ops.build_script([{"op": "resize", "width": 0, "height": 10}])

    def test_too_many_ops(self):
        with self.assertRaises(proto.ProtocolError):
            ops.build_script([{"op": "invert"}] * (ops.MAX_OPS_PER_JOB + 1))


if __name__ == "__main__":
    unittest.main(verbosity=2)