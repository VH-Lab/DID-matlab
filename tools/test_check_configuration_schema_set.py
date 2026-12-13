#!/usr/bin/env python3
"""Tests for tools/check_configuration_schema_set.sh, the guard on the
configuration schema set (DID_CONFIGURATION_SCHEMA_PATH) that test-code,
test-builder, test-fixtures and test-migrators-quick assemble for
did2.unittest.helpers.useConfigurationSchema.

Run: python3 tools/test_check_configuration_schema_set.py   (well under a second)

Until the nested-v2 code was removed (did-schema #414, [no nested v2; layout
switch is temporary]) this was tools/test_check_nested_schema_set.py, which
also refused a set saying "layout": "flat"; every v2 set is read flat now, so
the layout is not checked.

Cases: a set with the configuration classes passes; a set missing one fails;
a set that retires acquisition_configuration fails; a path that is no folder
fails.

Workflow coverage: every workflow that runs a did2.unittest test file calling
useConfigurationSchema must assemble the configuration set, check it, and
export DID_CONFIGURATION_SCHEMA_PATH. test-fixtures.yml runs testMigratorsJ
and once lacked the step (the nested set's 'useNestedSchema:noNestedSchema',
run 49036576784).
"""
import glob
import re
import json
import os
import subprocess
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                      "check_configuration_schema_set.sh")
CONFIG = ["acquisition_configuration", "acquisition_reader",
          "epoch_file_pattern", "epoch_parameter_reader",
          "clock_alignment_configuration", "clock_alignment_policy"]


def make_set(root, classes=CONFIG, retired=None):
    for c in classes:
        with open(os.path.join(root, c + ".json"), "w") as f:
            json.dump({"classname": c}, f)
    if retired is not None:
        with open(os.path.join(root, "class_disposition_meta.json"), "w") as f:
            json.dump({"retired": [{"class_name": r} for r in retired]}, f, indent=4)


def run(root):
    return subprocess.run(["bash", SCRIPT, root], capture_output=True, text=True)


class TestCheckConfigurationSchemaSet(unittest.TestCase):
    def test_set_with_configuration_classes_passes(self):
        with tempfile.TemporaryDirectory() as d:
            make_set(d, retired=[])
            r = run(d)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("configuration schema set OK", r.stdout)
            self.assertIn("keeps the 6 configuration classes", r.stdout)

    def test_missing_configuration_class_fails(self):
        for missing in CONFIG:
            with self.subTest(missing=missing), tempfile.TemporaryDirectory() as d:
                make_set(d, classes=[c for c in CONFIG if c != missing])
                r = run(d)
                self.assertNotEqual(r.returncode, 0)
                self.assertIn(missing, r.stdout)

    def test_a_set_that_retires_them_fails(self):
        with tempfile.TemporaryDirectory() as d:
            make_set(d, retired=["acquisition_configuration"])
            r = run(d)
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("retires acquisition_configuration", r.stdout)

    def test_no_folder_fails(self):
        with tempfile.TemporaryDirectory() as d:
            r = run(os.path.join(d, "absent"))
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("not a folder", r.stdout)


REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UNITTEST = os.path.join(REPO, "tests", "+did2", "+unittest")
CONFIG_CALL = re.compile(r"did2\.unittest\.helpers\.useConfigurationSchema\(")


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


class TestWorkflowsAssembleConfigurationSet(unittest.TestCase):
    def test_every_workflow_running_a_configuration_test_assembles_the_set(self):
        tests = unit_test_files()
        users = set()
        for name, path in tests.items():
            with open(path, encoding="utf-8", errors="replace") as f:
                if CONFIG_CALL.search(f.read()):
                    users.add(name)
        workflows = sorted(glob.glob(os.path.join(REPO, ".github", "workflows", "*.yml")))
        print(f"DENOMINATOR: {len(workflows)} workflow(s), {len(tests)} test file(s), "
              f"{len(users)} calling useConfigurationSchema")
        self.assertGreater(len(workflows), 0)
        self.assertIn("testMigratorsJ", users)
        checked = 0
        for wf in workflows:
            with open(wf, encoding="utf-8") as f:
                text = f.read()
            needs = sorted(selected_tests(text, tests) & users)
            if not needs:
                continue
            checked += 1
            with self.subTest(workflow=os.path.basename(wf)):
                self.assertTrue("tools/check_configuration_schema_set.sh" in text,
                                f"runs {needs[:3]} but never checks a configuration schema set")
                self.assertTrue('DID_CONFIGURATION_SCHEMA_PATH=${GITHUB_WORKSPACE}/eta-schemas-configuration' in text,
                                f"runs {needs[:3]} but never exports DID_CONFIGURATION_SCHEMA_PATH")
        self.assertGreater(checked, 0, "no workflow runs a configuration-schema test: the selection is broken")


if __name__ == "__main__":
    unittest.main()
