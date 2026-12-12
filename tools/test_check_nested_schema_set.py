#!/usr/bin/env python3
"""Tests for tools/check_nested_schema_set.sh, the guard on the nested schema
set (DID_NESTED_SCHEMA_PATH) that test-code, test-builder and
test-migrators-quick assemble for did2.unittest.helpers.useNestedSchema.

Run: python3 tools/test_check_nested_schema_set.py   (well under a second)

Cases: a nested set with the configuration classes passes; a flat set fails
(did-schema main after the switch, did-schema #539); a nested set missing a
configuration class fails; a folder with no did_schema_meta.json fails.
"""
import json
import os
import subprocess
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                      "check_nested_schema_set.sh")
CONFIG = ["acquisition_configuration", "acquisition_reader",
          "epoch_file_pattern", "epoch_parameter_reader",
          "clock_alignment_policy"]


def make_set(root, layout=None, classes=CONFIG, meta=True):
    if meta:
        m = {"version": "x"}
        if layout is not None:
            m["layout"] = layout
        with open(os.path.join(root, "did_schema_meta.json"), "w") as f:
            json.dump(m, f, indent=4)
    for c in classes:
        with open(os.path.join(root, c + ".json"), "w") as f:
            json.dump({"classname": c}, f)


def run(root):
    return subprocess.run(["bash", SCRIPT, root], capture_output=True, text=True)


class TestCheckNestedSchemaSet(unittest.TestCase):
    def test_nested_set_with_configuration_classes_passes(self):
        with tempfile.TemporaryDirectory() as d:
            make_set(d)
            r = run(d)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("nested schema set OK", r.stdout)

    def test_flat_set_fails(self):
        with tempfile.TemporaryDirectory() as d:
            make_set(d, layout="flat")
            r = run(d)
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("FLAT", r.stdout)

    def test_missing_configuration_class_fails(self):
        for missing in CONFIG:
            with self.subTest(missing=missing), tempfile.TemporaryDirectory() as d:
                make_set(d, classes=[c for c in CONFIG if c != missing])
                r = run(d)
                self.assertNotEqual(r.returncode, 0)
                self.assertIn(missing, r.stdout)

    def test_no_meta_fails(self):
        with tempfile.TemporaryDirectory() as d:
            make_set(d, meta=False)
            r = run(d)
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("did_schema_meta.json", r.stdout)


if __name__ == "__main__":
    unittest.main()
