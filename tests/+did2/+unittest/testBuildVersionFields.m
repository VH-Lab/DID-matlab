function tests = testBuildVersionFields
% testBuildVersionFields - did2.build writes the root's `version` (1) and
%   lets a provenance edge pin its target's version (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-18
%   [documents are versioned] (i), (iv); did-schema #420).
%
%   Filtered (never passed) on a schema whose root class declares no
%   `version`: did2.build writes the field only where the root declares it,
%   as it does `id` and the creation timestamp.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build version tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
cache = did2.schema.cache.shared();
root = cache.getClass(cache.rootClassName());
fields = root.fields;
if isstruct(fields)
    names = {fields.name};
else
    names = cellfun(@(f) char(f.name), fields, 'UniformOutput', false);
end
if ~any(strcmp(names, 'version'))
    assumeFail(testCase, sprintf(['the loaded schema''s root (%s) declares no `version` ' ...
        '(did-schema [documents are versioned])'], cache.schemaPath));
end
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function testABuiltDocumentIsVersionOne(testCase)
d = did2.build.document('entity', ...
    struct('type', did2.build.term('', 'organism'), 'local_identifier', 'mouse 7'), ...
    'SessionId', testCase.TestData.sid);
verifyEqual(testCase, d.version, 1);
verifyFalse(testCase, isfield(d, 'version_reason'), 'a first version gives no reason');
verifyFalse(testCase, isfield(d, 'retracted'));
end

function testAProvenanceEdgePinsTheVersionItUsed(testCase)
sw = did.ido.unique_id();
m = did2.build.document('method', struct('name', 'spike sorter run'), ...
    'SessionId', testCase.TestData.sid, 'Edges', {'software_id', sw, 3});
e = edgeNamed(m, 'software_id');
verifyEqual(testCase, e.document_id, sw);
verifyEqual(testCase, e.version, 3);
end

function testWithoutAVersionTheEdgesAreAsBefore(testCase)
m = did2.build.document('method', struct('name', 'spike sorter run'), ...
    'SessionId', testCase.TestData.sid, 'Edges', {'software_id', did.ido.unique_id()});
verifyFalse(testCase, isfield(m.depends_on, 'version'));
end

function testAnEdgeThatFollowsTheCurrentVersionTakesNoVersion(testCase)
verifyError(testCase, @() did2.build.document('method', struct('name', 'run'), ...
    'SessionId', testCase.TestData.sid, 'Edges', {'entity_id', did.ido.unique_id(), 2}), ...
    'did2:build:unpinnedEdge');
end

function e = edgeNamed(doc, name)
deps = doc.depends_on;
if iscell(deps)
    deps = [deps{:}];
end
e = deps(strcmp({deps.name}, name));
end
