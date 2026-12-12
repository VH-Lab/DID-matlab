function tests = testWriteCorpusReportLayout
%TESTWRITECORPUSREPORTLAYOUT did2.unittest.helpers.writeCorpusReport states
%   the loaded schema's layout as a top-level `layout` field.
%
%   did-schema tools/bar2_gap.py (flat_layout_for) reads the report's
%   top-level `layout`: exactly "flat" passes FLAT LAYOUT, which GENERIC
%   MIGRATION DONE requires ([flat layout is part of generic migration],
%   Jess Haley, 2026-12-01); absent or any other value reads as nested. The
%   field is did2.schema.cache/layout of the loaded schema: 'nested' on a
%   nested set (did2.unittest.helpers.useNestedSchema), 'flat' on a flat one
%   (did2.unittest.helpers.flatLayoutSchema).
%
%   Run with:  results = runtests('did2.unittest.testWriteCorpusReportLayout');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping writeCorpusReport layout tests');
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function testNestedSchemaWritesNested(testCase)
nested = did2.unittest.helpers.useNestedSchema(testCase);
verifyFalse(testCase, nested.isFlat());
report = writeAndRead(testCase);
verifyTrue(testCase, isfield(report, 'layout'), 'the report states its layout');
verifyEqual(testCase, report.layout, 'nested');
verifyEqual(testCase, report.layout, char(did2.schema.cache.shared().layout));
end

function testFlatSchemaWritesFlat(testCase)
[~, flat] = did2.unittest.helpers.flatLayoutSchema(testCase);
verifyTrue(testCase, flat.isFlat());
report = writeAndRead(testCase);
verifyTrue(testCase, isfield(report, 'layout'), 'the report states its layout');
% bar2_gap.py compares with the string "flat" exactly
verifyEqual(testCase, report.layout, 'flat');
end

% ---- helpers ----

function report = writeAndRead(testCase)
d = tempname();
mkdir(d);
testCase.addTeardown(@() rmdir(d, 's'));
here = pwd;
testCase.addTeardown(@() cd(here));
cd(d);
result = struct('migrated', {{}}, 'summary', struct( ...
    'total', 0, 'migrated_count', 0, 'quarantine_count', 0, ...
    'by_class', struct()));
p = did2.unittest.helpers.writeCorpusReport('layoutprobe', result, struct([]));
cd(here);
report = jsondecode(fileread(p));
end
