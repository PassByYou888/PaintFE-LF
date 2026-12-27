# -*- coding: utf-8 -*-
"""Engine-level tests: run the real PaintFE CLI on the bundled sample image."""

import os
import shutil
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "src"))

from paintfelf import config, proto  # noqa: E402
from paintfelf.engine import Engine  # noqa: E402

SAMPLE = os.path.join(ROOT, "tests", "assets", "sample.png")


class EngineTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cfg = config.load_config()
        cls.cfg["temp_dir"] = tempfile.mkdtemp(prefix="paintfe_test_")
        cls.cfg["log_dir"] = cls.cfg["temp_dir"]
        cls.engine = Engine(cls.cfg)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.cfg["temp_dir"], ignore_errors=True)

    def _out(self, name):
        p = os.path.join(self.cfg["temp_dir"], name)
        if os.path.exists(p):
            os.remove(p)
        return p

    def test_engine_available(self):
        exe = self.engine.find_exe()
        self.assertTrue(exe and os.path.isfile(exe), "PaintFE engine binary not found")
        self.assertEqual(self.engine.version(), config.ENGINE_EXPECTED_VERSION)

    def test_probe(self):
        r = self.engine.probe(SAMPLE)
        self.assertEqual((r["width"], r["height"]), (960, 640))
        self.assertEqual(r["format"], "png")

    def test_edit_chain_and_output(self):
        out = self._out("chain.jpg")
        r = self.engine.edit({
            "input": SAMPLE,
            "output": out,
            "format": "jpeg",
            "quality": 90,
            "overwrite": False,
            "ops": [
                {"op": "crop", "x": 60, "y": 40, "width": 760, "height": 520},
                {"op": "resize", "width": 480, "height": 360},
                {"op": "brightness_contrast", "brightness": 10, "contrast": 6},
                {"op": "sharpen", "amount": 1.2},
                {"op": "rotate", "degrees": 90},
            ],
        })
        self.assertTrue(os.path.isfile(out))
        self.assertEqual((r["width"], r["height"]), (360, 480))
        self.assertEqual(r["format"], "jpeg")
        self.assertEqual(len(r["ops"]), 5)

    def test_refuses_to_overwrite(self):
        out = self._out("exists.png")
        with open(out, "wb") as fh:
            fh.write(b"x")
        with self.assertRaises(proto.ProtocolError) as ctx:
            self.engine.edit({"input": SAMPLE, "output": out, "ops": []})
        self.assertEqual(ctx.exception.code, proto.E_OUTPUT_EXISTS)

    def test_missing_input(self):
        with self.assertRaises(proto.ProtocolError) as ctx:
            self.engine.edit({"input": os.path.join(self.cfg["temp_dir"], "nope.png"),
                              "output": self._out("nope_out.png"), "ops": []})
        self.assertEqual(ctx.exception.code, proto.E_INPUT_NOT_FOUND)

    def test_batch(self):
        out_a = self._out("batch_a.png")
        out_b = self._out("batch_b.jpg")
        r = self.engine.batch({"jobs": [
            {"input": SAMPLE, "output": out_a, "ops": [{"op": "flip", "axis": "horizontal"}]},
            {"input": SAMPLE, "output": out_b, "format": "jpeg", "quality": 85,
             "ops": [{"op": "desaturate"}]},
            {"input": os.path.join(self.cfg["temp_dir"], "missing.png"), "output": self._out("x.png")},
        ]})
        self.assertEqual(r["total"], 3)
        self.assertEqual(r["succeeded"], 2)
        self.assertEqual(r["failed"], 1)
        self.assertTrue(os.path.isfile(out_a) and os.path.isfile(out_b))


if __name__ == "__main__":
    unittest.main(verbosity=2)