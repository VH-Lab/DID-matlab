function tests = testValidateFinalDocuments
%TESTVALIDATEFINALDOCUMENTS The corpus runs' final-document gate fails on an invalid document.
%
%   Decided by Jess Haley, 2026-12-04 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md) [corpus runs fail on an
%   invalid document]; VH-Lab/DID-matlab#600. The corpus drivers
%   (runCorpusDiscovery, testCorpusPRED) validate every final document with
%   did2.unittest.helpers.validateFinalDocuments and fail the run on any that
%   fails. These tests pin the gate itself: a valid batch passes with its
%   denominators counted, an invalid final document raises
%   'did2:unittest:finalDocumentsInvalid' with its class, field and message,
%   a v1-stamped document is counted as skipped and never as validated, an
%   unreadable one is a failure, and a gap is excused only while the run's
%   report that lists it is held (the #600 hazard). And that both drivers
%   call the gate.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping the final-document gate tests');
% made-up ids and terms: the gate is tested here, not the term registry
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
cache = did2.schema.cache.shared();
% the root class is `base`, or `document` after the flat switch (did-schema
% #414); did2.schema.cache/rootClassName reads either
if ~cache.hasClass('coordinate_system') || isempty(cache.rootClassName())
    assumeFail(testCase, sprintf('the loaded schema (%s) has no coordinate_system or root class', ...
        char(cache.schemaPath)));
end
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function setup(testCase) %#ok<INUSD>
did2.convert.migrationReport('begin');
end

function teardown(testCase) %#ok<INUSD>
did2.convert.migrationReport('end');
end

function testAValidBatchPassesWithItsDenominators(testCase)
docs = {buildCS(testCase, csFields(), []), buildCS(testCase, csFields(), []), v1Doc('v1a')};
r = did2.unittest.helpers.validateFinalDocuments('unit', docs);
verifyEqual(testCase, r.documents_given, 3);
verifyEqual(testCase, r.validated, 2);
verifyEqual(testCase, r.passed, 2);
verifyEqual(testCase, r.failed, 0);
verifyEqual(testCase, r.v1_stamped_skipped, 1, ...
    'a v1-stamped document is counted as skipped, never as validated');
verifyEqual(testCase, r.unreadable, 0);
verifyEmpty(testCase, r.failure_groups);
end

function testAnInvalidFinalDocumentFailsTheGate(testCase)
good = buildCS(testCase, csFields(), []);
bad = did2.document.setIdOf(good, did.ido.unique_id());   % either layout
bad = withoutReferencePoint(bad);
docs = {good, bad, v1Doc('v1b')};
% the drivers' call: it raises
verifyError(testCase, @() did2.unittest.helpers.validateFinalDocuments('unit', docs), ...
    'did2:unittest:finalDocumentsInvalid');
% and what it counted, the same report without raising
r = did2.unittest.helpers.validateFinalDocuments('unit', docs, 'Throw', false);
verifyEqual(testCase, r.documents_given, 3);
verifyEqual(testCase, r.validated, 2);
verifyEqual(testCase, r.passed, 1);
verifyEqual(testCase, r.failed, 1);
verifyEqual(testCase, r.v1_stamped_skipped, 1);
verifyNumElements(testCase, r.failure_groups, 1);
verifyEqual(testCase, r.failure_groups(1).class_name, 'coordinate_system');
verifyEqual(testCase, r.failure_groups(1).identifier, 'did2:validation:missingField');
verifyEqual(testCase, r.failure_groups(1).count, 1);
verifyNumElements(testCase, r.examples, 1);
verifyEqual(testCase, r.examples(1).id, did2.document.idOf(bad));
% the message the run fails with names the count, the denominators and the class
try
    did2.unittest.helpers.validateFinalDocuments('unit', docs);
catch e
    verifySubstring(testCase, e.message, '1 of 2 validated final document(s) FAILED');
    verifySubstring(testCase, e.message, '1 v1-stamped skipped');
    verifySubstring(testCase, e.message, 'coordinate_system');
    verifySubstring(testCase, e.message, did2.document.idOf(bad));
end
end

function testExamplesAreCappedAndFailuresGrouped(testCase)
docs = cell(1, 5);
for k = 1:5
    d = withoutReferencePoint(buildCS(testCase, csFields(), []));
    docs{k} = d;
end
r = did2.unittest.helpers.validateFinalDocuments('unit', docs, 'Throw', false, 'Examples', 2);
verifyEqual(testCase, r.failed, 5);
verifyNumElements(testCase, r.failure_groups, 1, 'one class / field / message: one group');
verifyEqual(testCase, r.failure_groups(1).count, 5);
verifyNumElements(testCase, r.examples, 2);
end

function testAnUnreadableDocumentIsAFailureNotASkip(testCase)
docs = {buildCS(testCase, csFields(), []), 'not a document'};
verifyError(testCase, @() did2.unittest.helpers.validateFinalDocuments('unit', docs), ...
    'did2:unittest:finalDocumentsInvalid');
r = did2.unittest.helpers.validateFinalDocuments('unit', docs, 'Throw', false);
verifyEqual(testCase, r.documents_given, 2);
verifyEqual(testCase, r.unreadable, 1);
verifyEqual(testCase, r.failed, 1);
verifyEqual(testCase, r.passed, 1);
end

function testAGapIsExcusedOnlyWhileTheRunsReportIsHeld(testCase)
% the #600 hazard: a document whose gap the run's report lists is valid while
% that report is held, and fails the gate once it is not
% the gap named as did2.build names it on the schema in use (did2.build.gapPath)
g = struct('field', did2.build.gapPath('coordinate_system.reference_point', ...
    'coordinate_system'), 'reason', 'unstated');
doc = buildCS(testCase, rmfield(csFields(), 'reference_point'), g);
r = did2.unittest.helpers.validateFinalDocuments('unit', {doc});
verifyEqual(testCase, r.passed, 1);
did2.convert.migrationReport('end');
verifyError(testCase, @() did2.unittest.helpers.validateFinalDocuments('unit', {doc}), ...
    'did2:unittest:finalDocumentsInvalid');
end

function testBothCorpusDriversCallTheGate(testCase)
here = fileparts(mfilename('fullpath'));
files = { fullfile(here, '+helpers', 'runCorpusDiscovery.m'), ...
          fullfile(here, 'testCorpusPRED.m') };
for k = 1:numel(files)
    txt = fileread(files{k});
    call = strfind(txt, 'did2.unittest.helpers.validateFinalDocuments(');
    verifyNotEmpty(testCase, call, sprintf('%s does not call the final-document gate', files{k}));
    verifyNotEmpty(testCase, strfind(txt, 'verifyEmpty(testCase, finalValidationFailure'), ...
        sprintf('%s does not fail the run on the gate''s failure', files{k}));
    % the gate reads the gaps of the run the driver holds, so it runs before
    % the run ends: inside the function that began it, after the report write
    w = strfind(txt, 'writeCorpusReport(');
    if ~isempty(call) && ~isempty(w)
        verifyGreaterThan(testCase, call(1), w(end), sprintf( ...
            '%s: the gate runs after writeCorpusReport, so the report reaches the artifact', files{k}));
    end
end
end

% ===================== helpers =============================================

function f = csFields()
f = struct();
f.reference_point = did2.build.term('EMPTY:0000310', 'image upper-left corner');
f.axes = struct('axis', did2.build.term('STATO:0000006', 'x-axis'), ...
    'positive_direction', did2.build.term('EMPTY:0000311', 'image right'));
end

function d = withoutReferencePoint(d)
% D without coordinate_system's reference_point, where its layout keeps it: in
% the block (nested), or at the top level (flat; did-schema #414)
if isfield(d, 'coordinate_system') && isstruct(d.coordinate_system)
    d.coordinate_system = rmfield(d.coordinate_system, 'reference_point');
else
    d = rmfield(d, 'reference_point');
end
end

function doc = buildCS(testCase, fields, gaps)
args = {'SessionId', testCase.TestData.sid, ...
    'Edges', struct('referent_id', did.ido.unique_id())};
if ~isempty(gaps)
    args = [args, {'Gaps', gaps}];
end
doc = did2.build.document('coordinate_system', fields, args{:});
end

function d = v1Doc(id)
d = struct('document_class', struct('class_name', 'probe_geometry', ...
    'schema_version', 'did_v1'), 'base', struct('id', id));
end
