#!/usr/bin/env python3
"""Tests for tools/nested_query_census.py (report only; [queries rewritten to
flat paths by hand], Jess Haley, 2026-12-02).

The census must not read clean while measuring nothing: an empty repository
is an error, a missing schema is NOT MEASURED (never "0 nested"), and a
non-literal or commented call is counted apart, never as a path.

Run: python3 tools/test_nested_query_census.py     (or: python3 -m pytest)
"""

import io
import json
import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import nested_query_census as nqc  # noqa: E402

CODE = """function t
q1 = did2.query('entity.name', 'exact_string', 'x');
q2 = did2.query('base.id', 'exact_string', id);
q3 = did2.query('method.term', 'exact_string', 'x');
q4 = did2.query('', 'isa', 'entity');
q5 = did2.query('name', 'exact_string', 'x');
q6 = did2.query(path, 'exact_string', 'x');
q7 = ndi.query('stimulus_tuningcurve.x', 'hasfield');
q8 = did2.query( ...
    'entity.local_identifier', 'exact_string', 'y');
% q9 = did2.query('entity.notes', 'hasfield');
s = 'a % b'; q10 = did.query('base.name', 'exact_string', 'z');
q11 = did2.query(['entity.' f], 'hasfield');
end
"""


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)


class CensusTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.repo = os.path.join(self.tmp, "repo")
        write(os.path.join(self.repo, "src", "a.m"), CODE)
        self.schemas = os.path.join(self.tmp, "schemas")
        for name, fields in [("base", ["id"]), ("entity", ["name", "local_identifier", "notes"]),
                             ("method", ["term"]), ("interaction", ["method"])]:
            write(os.path.join(self.schemas, "did_v2", name + ".json"), json.dumps(
                {"document_class": {"class_name": name}, "fields": [{"name": f} for f in fields]}))
        write(os.path.join(self.schemas, "registry", "did_schema_meta.json"), "{}")

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def calls(self, schemas=True):
        classes, fields = nqc.class_and_field_names(self.schemas if schemas else None)
        files, calls = nqc.scan(self.repo, classes, fields)
        return files, calls

    def test_denominator_and_kinds(self):
        files, calls = self.calls()
        self.assertEqual(len(files), 1)
        self.assertEqual(len(calls), 11)
        code = [c for c in calls if c["where"] == "code"]
        self.assertEqual(len(code), 10)
        got = {c["path"]: c["class"] for c in code if c["argument"] == "literal"}
        self.assertEqual(got["entity.name"], "nested")
        self.assertEqual(got["base.id"], "nested")
        self.assertEqual(got["method.term"], "nested (AMBIGUOUS: also a field name)")
        self.assertEqual(got[""], "empty")
        self.assertEqual(got["name"], "undotted")
        self.assertEqual(got["stimulus_tuningcurve.x"], "other dotted")
        self.assertEqual(got["entity.local_identifier"], "nested", "a continued line is read")
        self.assertEqual(got["base.name"], "nested", "a % inside a string is not a comment")
        non = [c for c in code if c["argument"] != "literal"]
        self.assertEqual(len(non), 2, "a variable and a concatenation are not measured")
        self.assertTrue(all(c["class"] == "not measured" for c in non))

    def test_no_schema_is_not_measured(self):
        _, calls = self.calls(schemas=False)
        dotted = [c for c in calls if c["argument"] == "literal" and "." in c["path"]]
        self.assertTrue(dotted)
        self.assertTrue(all(c["class"] == "dotted (not classified)" for c in dotted))
        buf = io.StringIO()
        nqc.report(self.repo, "nowhere", None, ["x"], calls, out=buf)
        self.assertIn("NOT MEASURED", buf.getvalue())

    def test_report_states_the_denominator_first(self):
        files, calls = self.calls()
        classes, _ = nqc.class_and_field_names(self.schemas)
        buf = io.StringIO()
        nqc.report(self.repo, self.schemas, classes, files, calls, out=buf)
        self.assertTrue(buf.getvalue().startswith("DENOMINATOR: 1 .m file(s)"))

    def test_an_empty_repository_is_an_error(self):
        empty = os.path.join(self.tmp, "empty")
        os.makedirs(empty)
        self.assertEqual(nqc.main(["--repo", empty, "--schemas", self.schemas]), 2)


if __name__ == "__main__":
    unittest.main()
