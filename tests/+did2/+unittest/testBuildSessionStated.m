function tests = testBuildSessionStated
%TESTBUILDSESSIONSTATED did2.build on a schema where a document's session is
%   STATED, not stored (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-11-30 [session membership is stated, not
%   stored]: "the required `session_id` edge on every document is removed";
%   did-schema #414).
%
%   did2.schema.cache/sessionIsStated is true only on a flat schema whose root
%   declares no `session_id` (field or edge). There, 'SessionId' is accepted
%   and nothing is written for it, and it may be left out. On the loaded
%   nested schema (did-schema `main`) and on a flat schema that still declares
%   the edge, nothing changes: 'SessionId' is required and written.
%
%   setupOnce takes the nested set (did2.unittest.helpers.useNestedSchema), a
%   flat copy of it (did2.unittest.helpers.flatLayoutSchema), and then, in the
%   COPY only, removes base's `session_id` edge (when the copy declares it;
%   the switch schema already declares none).
%
%   Run with:  results = runtests('did2.unittest.testBuildSessionStated');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 stated-session build tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nested = did2.unittest.helpers.useNestedSchema(testCase);
testCase.TestData.nested = nested;
testCase.TestData.nestedStated = nested.sessionIsStated();
[~, flat] = did2.unittest.helpers.flatLayoutSchema(testCase);
testCase.TestData.flatHasEdge = flat.sessionIdIsEdge();
testCase.TestData.flatStated = flat.sessionIsStated();
% the root's file in the copy (`base`, or `document` once the root is renamed;
% did2.schema.cache/rootClassName), found as the cache finds it
copyFiles = did2.schema.cache.classFilesIn(flat.schemaPath);
removeSessionEdge(copyFiles(flat.rootClassName()));
did2.schema.cache.setSchemaPath(flat.schemaPath);
testCase.TestData.stated = did2.schema.cache.shared();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ---- the predicate ----

function testANestedSchemaIsNotStated(testCase)
verifyFalse(testCase, testCase.TestData.nested.isFlat());
verifyFalse(testCase, testCase.TestData.nestedStated, ...
    'a nested schema stores the session: sessionIsStated is false');
end

function testAFlatSchemaThatDeclaresTheEdgeIsNotStated(testCase)
% the flat copy as it was made: stated exactly when it declares no edge
verifyEqual(testCase, testCase.TestData.flatStated, ~testCase.TestData.flatHasEdge);
end

function testAFlatSchemaWithNoSessionIdIsStated(testCase)
c = testCase.TestData.stated;
verifyTrue(testCase, c.isFlat());
verifyFalse(testCase, c.sessionIdIsEdge());
verifyTrue(testCase, c.sessionIsStated());
end

% ---- the builder ----

function testOnAStatedSchemaSessionIdWritesNothing(testCase)
c = testCase.TestData.stated;
doc = entity(c, {'SessionId', did.ido.unique_id()});
verifyFalse(testCase, hasEdge(doc, 'session_id'), 'no session_id edge is written');
verifyFalse(testCase, isfield(doc, 'session_id'), 'no session_id field is written');
end

function testOnAStatedSchemaTheGivenSessionIsNotedOutsideTheDocument(testCase)
% the session given is kept for a migration's batch passes
% (did2.convert.sessionLedger), never in the document: while a migration
% is in progress (here a run writer's 'begin')
c = testCase.TestData.stated;
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
sid = did.ido.unique_id();
doc = entity(c, {'SessionId', sid});
verifyEqual(testCase, did2.schema.cache.sessionIdOf(doc), '');
verifyEqual(testCase, did2.convert.sessionOf(doc), sid);
end

function testOutsideAMigrationTheGivenSessionIsNotNoted(testCase)
% the ledger is for a migration's batch passes: a document built when no
% migration is in progress is not noted (the ledger is process-wide)
c = testCase.TestData.stated;
did2.convert.migrationReport('end');
n0 = did2.convert.sessionLedger('count');
doc = entity(c, {'SessionId', did.ido.unique_id()});
verifyEqual(testCase, did2.schema.cache.sessionIdOf(doc), '');
verifyEqual(testCase, did2.convert.sessionOf(doc), '');
verifyEqual(testCase, did2.convert.sessionLedger('count'), n0, 'nothing is noted');
end

function testAfterAMigrationCallReturnsTheGivenSessionIsNotNoted(testCase)
% a standalone v1_to_v2 ('call') leaves its run held after it returns, and
% 'gap' begins a run of its own: neither is a migration in progress, so the
% builder notes nothing afterwards (migrationReport 'inProgress')
c = testCase.TestData.stated;
did2.convert.migrationReport('end');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
call = did2.convert.migrationReport('call');
verifyTrue(testCase, did2.convert.migrationReport('inProgress'), 'while the call is open');
clear call
verifyTrue(testCase, did2.convert.migrationReport('active'), 'the run is still held');
verifyFalse(testCase, did2.convert.migrationReport('inProgress'), 'but the call has returned');
n0 = did2.convert.sessionLedger('count');
doc = entity(c, {'SessionId', did.ido.unique_id()});
verifyEqual(testCase, did2.convert.sessionOf(doc), '');
verifyEqual(testCase, did2.convert.sessionLedger('count'), n0, 'nothing is noted');
did2.convert.migrationReport('end');
did2.convert.migrationReport('gap', 'x_1', 'entity', 'name', 'unit test');
verifyFalse(testCase, did2.convert.migrationReport('inProgress'), 'a run a gap began');
did2.convert.migrationReport('begin');
verifyTrue(testCase, did2.convert.migrationReport('inProgress'), 'a run writer''s run');
end

function testInsideABatchPassTheGivenSessionIsNoted(testCase)
% a batch pass (epochMint, resolveEpochProbemap, ...) is part of the
% migration whose output it is given, even when it is called after
% v1_to_v2 returned: while it holds did2.convert.sessionLedger('pass') the
% session of a document it builds is noted, so the next pass reads it; once
% the pass returns nothing more is noted
c = testCase.TestData.stated;
did2.convert.migrationReport('end');
verifyFalse(testCase, did2.convert.migrationReport('inProgress'), 'premise: no migration in progress');
verifyFalse(testCase, did2.convert.sessionLedger('inPass'));
pass = did2.convert.sessionLedger('pass');
verifyTrue(testCase, did2.convert.sessionLedger('inPass'), 'while the pass runs');
sid = did.ido.unique_id();
doc = entity(c, {'SessionId', sid});
verifyEqual(testCase, did2.schema.cache.sessionIdOf(doc), '');
verifyEqual(testCase, did2.convert.sessionOf(doc), sid);
clear pass
verifyFalse(testCase, did2.convert.sessionLedger('inPass'), 'the pass has returned');
n0 = did2.convert.sessionLedger('count');
doc = entity(c, {'SessionId', did.ido.unique_id()});
verifyEqual(testCase, did2.convert.sessionOf(doc), '');
verifyEqual(testCase, did2.convert.sessionLedger('count'), n0, 'nothing is noted after the pass');
end

function testOnAStatedSchemaSessionIdMayBeLeftOut(testCase)
c = testCase.TestData.stated;
doc = entity(c, {});
verifyFalse(testCase, hasEdge(doc, 'session_id'));
verifyTrue(testCase, isfield(doc, 'id') && ~isempty(doc.id), 'the flat document has its id');
end

function testOnTheNestedSchemaSessionIdIsStillRequired(testCase)
c = testCase.TestData.nested;
verifyError(testCase, @() entity(c, {}), 'did2:build:missingField');
sid = did.ido.unique_id();
doc = entity(c, {'SessionId', sid});
written = hasEdge(doc, 'session_id') || (isfield(doc, 'base') && isfield(doc.base, 'session_id') ...
    && strcmp(char(doc.base.session_id), sid));
verifyTrue(testCase, written, 'the nested schema writes the session id as it declares it');
end

% ---- helpers ----

function doc = entity(c, extra)
doc = did2.build.document('entity', struct('type', did2.build.term('', 'organism'), ...
    'local_identifier', 'mouse 7', 'name', 'mouse seven'), 'Id', did.ido.unique_id(), ...
    'CreationTimestamp', '2026-12-10T00:00:00.000Z', 'SchemaCache', c, 'Validate', false, extra{:});
if isa(doc, 'did2.document')
    doc = doc.toStruct();
end
end

function tf = hasEdge(doc, name)
tf = false;
if ~isfield(doc, 'depends_on') || isempty(doc.depends_on)
    return;
end
d = doc.depends_on;
if isstruct(d)
    d = num2cell(d);
end
for k = 1:numel(d)
    if isstruct(d{k}) && isfield(d{k}, 'name') && strcmp(char(d{k}.name), name)
        tf = true;
        return;
    end
end
end

function removeSessionEdge(file)
% drop base's `session_id` depends_on entry from the copied base.json, a
% text edit (a jsondecode/jsonencode round trip would rewrite the file); the
% switch schema declares none, and nothing is written then. base declares one
% edge, so the list becomes empty; any other shape is an error, never a skip.
txt = fileread(file);
if isempty(regexp(txt, '"name"\s*:\s*"session_id"', 'once'))
    return;
end
out = regexprep(txt, '("depends_on"\s*:\s*\[)\s*\{[^{}]*"name"\s*:\s*"session_id"[^{}]*\}\s*(\])', ...
    '$1$2', 'once');
if strcmp(out, txt) || ~isempty(regexp(out, '"name"\s*:\s*"session_id"', 'once'))
    error('testBuildSessionStated:anchor', '%s: could not remove the session_id edge.', file);
end
jsondecode(out);   % still JSON
fid = fopen(file, 'w');
if fid < 0
    error('testBuildSessionStated:write', 'cannot write %s', file);
end
fwrite(fid, out);
fclose(fid);
end
