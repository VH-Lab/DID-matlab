function tests = testStatedSessionBatchPasses
%TESTSTATEDSESSIONBATCHPASSES The batch passes group by session on a schema
%   where a document's session is STATED, not stored, as they do on one that
%   stores it.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-11-30 [session membership is stated, not stored]: on a flat
%   schema whose root declares no `session_id`
%   (did2.schema.cache/sessionIsStated) did2.convert.v1_to_v2 strips the
%   session id from every v2 body it emits, and did2.build.document writes
%   none. The batch passes still group their work by the v1 session each
%   document came from; they read it through did2.convert.sessionOf, which
%   falls back to did2.convert.sessionLedger, the session noted OUTSIDE the
%   document when it was dropped. Generic migration must behave identically
%   on either schema.
%
%   Each test runs the same input twice, on two throwaway schemas holding one
%   `base.json` (the mechanism of testSessionIdEdge): STORED, whose base
%   declares the `session_id` edge (did-schema `main`'s shape), and STATED, a
%   flat schema (`"layout": "flat"` in did_schema_meta.json) whose base
%   declares no `session_id`. Documents run with Validate=false, so the tests
%   pin the session bookkeeping, not the schema.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).
%
%   Run with:  results = runtests('did2.unittest.testStatedSessionBatchPasses');

tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.dirs = {};
did2.convert.sessionLedger('clear');
end

function teardown(testCase)
did2.convert.sessionLedger('clear');
did2.schema.cache.resetSingleton();
for k = 1:numel(testCase.TestData.dirs)
    if isfolder(testCase.TestData.dirs{k})
        rmdir(testCase.TestData.dirs{k}, 's');
    end
end
end

% ---- the two schemas ---------------------------------------------------------

function testTheTwoSchemas(testCase)
useSchema(testCase, 'stored');
c = did2.schema.cache.shared();
verifyFalse(testCase, c.sessionIsStated());
verifyTrue(testCase, c.sessionIdIsEdge());
useSchema(testCase, 'stated');
c = did2.schema.cache.shared();
verifyTrue(testCase, c.sessionIsStated());
end

% ---- the session survives the strip, outside the document ---------------------

function testOnAStatedSchemaTheSessionIsKnownButNotStored(testCase)
useSchema(testCase, 'stated');
out = migrate(probe('probe_1', 'sess_A'));
assertEqual(testCase, numel(out.migrated), 1, 'nothing emitted');
d = out.migrated{1};
verifyEqual(testCase, did2.schema.cache.sessionIdOf(d), '', ...
    'a stated schema stores no session id on the document');
verifyEmpty(testCase, edgeTargets(d.toStruct(), 'session_id'));
verifyEqual(testCase, did2.convert.sessionOf(d), 'sess_A', ...
    'the batch passes still know the session it came from');
end

function testOnAStoredSchemaSessionOfIsSessionIdOf(testCase)
useSchema(testCase, 'stored');
n0 = did2.convert.sessionLedger('count');
out = migrate(probe('probe_1', 'sess_A'));
d = out.migrated{1};
verifyEqual(testCase, did2.schema.cache.sessionIdOf(d), 'sess_A');
verifyEqual(testCase, did2.convert.sessionOf(d), 'sess_A');
verifyEqual(testCase, did2.convert.sessionLedger('count'), n0, ...
    'nothing is noted on a schema that stores the session');
end

function testABodyWithNoSessionAndNoNoteReadsEmpty(testCase)
verifyEqual(testCase, did2.convert.sessionOf(struct('id', 'never_seen')), '');
verifyEqual(testCase, did2.convert.sessionLedger('lookup', ''), '');
did2.convert.sessionLedger('record', 'x', '');
verifyEqual(testCase, did2.convert.sessionLedger('lookup', 'x'), '', ...
    'an empty session is never noted');
end

% ---- the ledger holds one migration's notes ------------------------------------

function testANewMigrationStartsWithAnEmptyLedger(testCase)
% did2.convert.v1_to_v2 beginning a run of its own clears the process-wide
% ledger, so it does not grow with every migration the process runs
useSchema(testCase, 'stated');
did2.convert.migrationReport('end');   % no run writer: the call begins its own run
did2.convert.sessionLedger('record', 'stale_doc', 'sess_Z');
out = migrate(probe('probe_1', 'sess_A'));
verifyEqual(testCase, did2.convert.sessionOf(out.migrated{1}), 'sess_A');
verifyEqual(testCase, did2.convert.sessionLedger('lookup', 'stale_doc'), '', ...
    'a note of an earlier migration is gone');
verifyEqual(testCase, did2.convert.sessionLedger('count'), 1);
end

function testACallInsideABatchPassKeepsTheLedger(testCase)
% a batch pass calls v1_to_v2 inside its own did2.convert.mintId context; that
% call must not forget the sessions noted for the documents the pass was given
useSchema(testCase, 'stated');
did2.convert.migrationReport('end');
out1 = migrate(probe('a_1', 'sess_A'));
depth = did2.convert.mintId('-depth');
did2.convert.mintId('-push', '');
popMint = onCleanup(@() did2.convert.mintId('-popto', depth));
out2 = migrate(probe('b_1', 'sess_B'));
clear popMint
verifyEqual(testCase, did2.convert.sessionOf(out1.migrated{1}), 'sess_A');
verifyEqual(testCase, did2.convert.sessionOf(out2.migrated{1}), 'sess_B');
end

function testARunWritersMigrationIsNotClearedByItsCalls(testCase)
% under a run writer's 'begin' (NDI's ndi.migrate.local, fromV1Database) the
% calls do not clear: the writer clears when it begins
useSchema(testCase, 'stated');
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
out1 = migrate(probe('a_1', 'sess_A'));
out2 = migrate(probe('b_1', 'sess_B'));
verifyEqual(testCase, did2.convert.sessionOf(out1.migrated{1}), 'sess_A');
verifyEqual(testCase, did2.convert.sessionOf(out2.migrated{1}), 'sess_B');
end

% ---- a batch pass groups the same on both -------------------------------------

function testMintSessionDuringGroupsTheSameOnBothSchemas(testCase)
% did2.convert.mintSessionDuring indexes the batch's session documents by
% their session and looks each marked document's session up in that index.
% sess_A is claimed by two session documents (refused as ambiguous, before
% anything is minted), sess_B by none (no session document). On a stated
% schema, read without the ledger, every document would read '' and land in
% observations_without_session instead.
reports = struct();
for shape = {'stored', 'stated'}
    useSchema(testCase, shape{1});
    did2.convert.sessionLedger('clear');
    out = migrate({probe('sessdoc_1', 'sess_A'), probe('sessdoc_2', 'sess_A'), ...
        probe('obs_A', 'sess_A'), probe('obs_B', 'sess_B')});
    assertEqual(testCase, numel(out.migrated), 4, 'nothing emitted');
    bodies = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
    ids = cellfun(@(b) did2.document.idOf(b), bodies, 'UniformOutput', false);
    classes = repmat({'observation'}, 1, numel(bodies));
    classes(ismember(ids, {'sessdoc_1', 'sessdoc_2'})) = {'session'};
    marked = find(ismember(ids, {'obs_A', 'obs_B'}));
    [~, refs, rep] = did2.convert.mintSessionDuring(bodies, classes, marked);
    verifyEmpty(testCase, refs, shape{1});
    reports.(shape{1}) = rep;
end
verifyEqual(testCase, reports.stated, reports.stored, ...
    'the pass groups by session the same way on both schemas');
verifyEqual(testCase, reports.stored.session_references_ambiguous, 1);
verifyEqual(testCase, reports.stored.observations_without_session, 1);
end

function testEachDocumentKeepsItsOwnSession(testCase)
% two documents of two sessions: each is read back with its own session
for shape = {'stored', 'stated'}
    useSchema(testCase, shape{1});
    did2.convert.sessionLedger('clear');
    out = migrate({probe('a_1', 'sess_A'), probe('b_1', 'sess_B')});
    sids = cellfun(@(d) did2.convert.sessionOf(d), out.migrated, 'UniformOutput', false);
    verifyEqual(testCase, sort(sids), {'sess_A', 'sess_B'}, shape{1});
end
end

% ===================== helpers =================================================

function useSchema(testCase, shape)
% Point the shared schema cache at a throwaway directory whose only class is a
% `base`: STORED declares the `session_id` edge, STATED declares none.
arguments
    testCase
    shape {mustBeMember(shape, {'stored', 'stated'})}
end
dirPath = tempname();
mkdir(dirPath);
testCase.TestData.dirs{end+1} = dirPath;
base = struct();
base.document_class = struct('class_name', 'base', 'class_version', '1.0.0', ...
    'superclasses', {{}}, 'maturity_level', 'stable');
base.fields = {struct('name', 'id', 'type', 'did_uid', 'mustBeNonEmpty', true)};
if strcmp(shape, 'stored')
    base.depends_on = {struct('name', 'session_id', 'mustBeNonEmpty', true, ...
        'must_refer_to_document_class', 'entity')};
else
    base.depends_on = {};
end
base.file = {};
fid = fopen(fullfile(dirPath, 'base.json'), 'w');
fwrite(fid, jsonencode(base));
fclose(fid);
did2.schema.cache.setSchemaPath(dirPath);
end

function out = migrate(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function b = probe(id, sessionId)
% a FLAT body already stamped did_v2 with a `session_id` edge (what a batch
% pass sends back through v1_to_v2): it takes the short-circuit, so what comes
% out is the pipeline's outbound handling alone. CHANGED 2026-12-16: it was a
% nested body holding `base.session_id`; pass 1's outbound step reads no
% nested `base` any more, since the v1 documents that reached it with one are
% handed on as v1 wrote them (Decided by Jess Haley, 2026-12-16 [unchanged
% passthroughs are v1 as written]; did-schema#569, [no nested v2 governs
% stored documents]).
b = struct();
b.id = id;
b.creation_timestamp = '2024-06-01T12:00:00.000Z';
b.document_class = struct('class_name', 'session_id_probe', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'), ...
    'schema_version', did2.schema.v2Stamp());
b.depends_on = struct('name', {'thing_id', 'session_id'}, 'value', {'t1', sessionId});
b.value = 1;
end

function ids = edgeTargets(s, name)
ids = {};
if ~isfield(s, 'depends_on') || isempty(s.depends_on)
    return;
end
deps = s.depends_on;
for k = 1:numel(deps)
    if iscell(deps); d = deps{k}; else; d = deps(k); end
    if ~strcmp(char(d.name), name); continue; end
    for key = {'document_id', 'value', 'id'}
        if isfield(d, key{1}) && ~isempty(d.(key{1}))
            ids{end+1} = char(d.(key{1})); %#ok<AGROW>
            break;
        end
    end
end
end
