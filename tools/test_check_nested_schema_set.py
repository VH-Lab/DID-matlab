#!/usr/bin/env python3
"""Tests for tools/check_nested_schema_set.sh, the guard on the nested schema
set (DID_NESTED_SCHEMA_PATH) that test-code, test-builder and
test-migrators-quick assemble for did2.unittest.helpers.useNestedSchema.

Run: python3 tools/test_check_nested_schema_set.py   (well under a second)

Cases: a nested set with the configuration classes passes; a flat set fails
(did-schema main after the switch, did-schema #539); a nested set missing a
configuration class fails; a folder with no did_schema_meta.json fails.

Workflow coverage: every workflow that runs a did2.unittest test file calling
useNestedSchema or useConfigurationSchema must assemble the nested set, check
it, and export DID_NESTED_SCHEMA_PATH. test-fixtures.yml runs testMigratorsJ
and lacked the step, so two configuration tests errored
'useNestedSchema:noNestedSchema' (run 49036576784).
"""
import glob
import re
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


REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UNITTEST = os.path.join(REPO, "tests", "+did2", "+unittest")
NESTED_CALL = re.compile(r"did2\.unittest\.helpers\.use(Nested|Configuration)Schema\(")


def unit_test_files():
    """{name: path} of every did2.unittest test file (not the helpers)."""
    out = {}
    for path in glob.glob(os.path.join(UNITTEST, "**", "test*.m"), recursive=True):
        out[os.path.splitext(os.path.basename(path))[0]] = path
    return out


def selected_tests(workflow_text, tests):
    """The test files a workflow can run: all of them for a whole-package
    suite, else every did2.unittest.<test> it names and every testCorpus*
    file for a matrix-built testCorpus${{ ... }} name."""
    if re.search(r'fromPackage\(\s*"did2\.unittest"', workflow_text):
        return set(tests)
    names = set(re.findall(r"did2\.unittest\.(test\w+)", workflow_text))
    if "testCorpus${{" in workflow_text:
        names |= {n for n in tests if n.startswith("testCorpus")}
    return names & set(tests)


class TestWorkflowsAssembleNestedSet(unittest.TestCase):
    def test_every_workflow_running_a_nested_test_assembles_the_nested_set(self):
        tests = unit_test_files()
        nested_users = set()
        for name, path in tests.items():
            with open(path, encoding="utf-8", errors="replace") as f:
                if NESTED_CALL.search(f.read()):
                    nested_users.add(name)
        workflows = sorted(glob.glob(os.path.join(REPO, ".github", "workflows", "*.yml")))
        print(f"DENOMINATOR: {len(workflows)} workflow(s), {len(tests)} test file(s), "
              f"{len(nested_users)} calling useNestedSchema/useConfigurationSchema")
        self.assertGreater(len(workflows), 0)
        self.assertIn("testMigratorsJ", nested_users)
        checked = 0
        for wf in workflows:
            with open(wf, encoding="utf-8") as f:
                text = f.read()
            needs = sorted(selected_tests(text, tests) & nested_users)
            if not needs:
                continue
            checked += 1
            with self.subTest(workflow=os.path.basename(wf)):
                self.assertTrue("tools/check_nested_schema_set.sh" in text,
                                f"runs {needs[:3]} but never checks a nested schema set")
                self.assertTrue('DID_NESTED_SCHEMA_PATH=${GITHUB_WORKSPACE}/eta-schemas-nested' in text,
                                f"runs {needs[:3]} but never exports DID_NESTED_SCHEMA_PATH")
        self.assertGreater(checked, 0, "no workflow runs a nested-schema test: the selection is broken")


if __name__ == "__main__":
    unittest.main()
