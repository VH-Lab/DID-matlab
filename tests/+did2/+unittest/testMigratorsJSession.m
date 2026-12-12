function tests = testMigratorsJSession
%TESTMIGRATORSJSESSION `session.reference` -> `local_identifier`, TargetVersion 'V_eta'.
%
%   TEAM-SIGN-OFF [session]: jess@walthamdatascience.com / 2026-08-13
%   (did-schema schemas/V_eta_go_forward_class_audit.md)
%     "session.type/.date/.purpose are DELETED (V_zeta inventions, no writer);
%      session.reference becomes local_identifier, required, matching subject
%      and epoch."
%
%   ---------------------------------------------------------------------
%   WHY THIS FILE EXISTS AT ALL, AND WHY THE ROSTER GATE DID NOT ASK FOR IT
%   ---------------------------------------------------------------------
%   `tools/check_migrator_roster.py` counts a migrator as covered when a test
%   file contains a QUOTED CLASS-NAME LITERAL matching it. For almost every
%   migrator that is a sound proxy. For `session` it is not: the string
%   'session' appears as a quoted literal in dozens of tests that have nothing
%   to do with this migrator, so the gate reported `WITH NO TEST: 0` the moment
%   `+migrators_j/session.m` was added, without a single line exercising it.
%
%   That is the vacuous-instrument defect this repository has paid for
%   repeatedly -- `silentLoss` printing "0 empty edges" while reading nothing --
%   arriving inside the gate built to prevent it. The gate is not changed here
%   (its rule is right for the other 83); the hole it left for this one class is
%   filled with a real test.
%
%   ---------------------------------------------------------------------
%   THE FIXTURES ARE THE WRITER'S, NOT A SCHEMA'S
%   ---------------------------------------------------------------------
%     git show origin/main:src/ndi/ndi_common/database_documents/session.json
%        "session": { "reference": "" }
%
%   ONE field. `ndi.session.dir` writes it and nothing else:
%     +ndi/+session/dir.m:138
%        g = ndi.document('session','session.reference',...)
%
%   So `type`, `date` and `purpose` have no did_v1 source at all -- they came
%   from DID-schema's own V_zeta snapshot. The third test below feeds them in
%   ANYWAY, because "no writer emits this" is a statement about NDI today and
%   not about every body that can reach this pipeline: a V_zeta-vintage document
%   re-run would carry them, and after the schema change they are undeclared,
%   which quarantines. Removing them is cheap; assuming they cannot appear is
%   the reassuring direction this project's operating rules name by name.
%
%   UNVERIFIED: there is no MATLAB in the authoring environment, so none of
%   these tests has been executed. They are written from the code as it stands
%   and from the writer evidence quoted above.
%
%   Run with:  results = runtests('did2.unittest.testMigratorsJSession');

tests = functiontests(localfunctions);
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== harness =============================================

function out = runJ(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function out = runJValidated(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
end

function blk = bodyBlock(doc)
%BODYBLOCK The emitted `session` block, as a plain struct.
%   THROUGH doc.toStruct(), AND THAT IS NOT INCIDENTAL. The first draft of
%   this file reached for `doc.document_properties.session`, which threw and
%   took both absence tests down with it -- did2.document names the property
%   `documentProperties`, not `document_properties`. That exact confusion is
%   already on the record here: it is the bug that made
%   `did2.validate.silentLoss` report `total_docs = 0` on all five corpora
%   for two days while reading nothing (testSilentLoss.m:25-26).
%
%   `get` is no use for these two tests: they assert a field is GONE, and
%   `get` on an absent path errors rather than returning empty, so a failure
%   and the condition under test look identical. toStruct + isfield is what
%   the demo fold uses for the same job (testMigratorsJDemoFold.m:147-149).
s = doc.toStruct();
% #88: the session is an `entity` of type session; its block is `entity`.
% `entity.type` is #88's own KIND field (always 'session' here), not the V_zeta
% `session.type` invention the test hunts, so it is set aside before the check.
ent = did2.document.blockOf(s, 'entity');   % its block (nested), the document (flat)
if ~isempty(ent)
    s.session = ent;
    if isfield(s.session, 'type') && isstruct(s.session.type) ...
            && did2.build.isVocabulary(s.session.type, 'entity_type', 'session')   % by node
        s.session = rmfield(s.session, 'type');
    end
end
if ~isfield(s, 'session')
    blk = struct();
    return;
end
blk = s.session;
end

function msg = reasonsOf(out)
%REASONSOF The quarantine reasons, as a NON-EMPTY diagnostic.
if isempty(out.quarantine)
    msg = 'no quarantined documents';
    return;
end
msg = '';
for k = 1:numel(out.quarantine)
    msg = [msg sprintf('[%s] %s\n', out.quarantine(k).class_name, ...
        out.quarantine(k).reason)]; %#ok<AGROW>
end
end

function assumeVEtaSchemas(testCase)
%ASSUMEVETASCHEMAS Skip unless the cache resolves the POST-RENAME `session`.
%   installSchemaPath only checks that some folder of *.json exists, so a
%   pre-rename checkout would satisfy it and then fail for the wrong reason.
%   Probing the FIELD rather than the class is what makes the skip honest here:
%   `session` exists in every vintage, and only the renamed one declares
%   `local_identifier`.
did2.unittest.helpers.installSchemaPath(testCase, ...
    'skipping the V_eta session rename validation test');
% did-schema #88: there is no `session` class. A session is an `entity` of
% type session, and `local_identifier` is declared on `entity`.
try
    cache = did2.schema.cache.shared();
    cls = cache.getClass('entity');
catch err
    assumeFail(testCase, ...
        ['DID_SCHEMA_PATH does not resolve the `entity` class (' ...
         err.message ').']);
    return;
end
names = {};
if isprop(cls, 'fields') || isfield(cls, 'fields')
    fs = cls.fields;
    if isstruct(fs); fs = num2cell(fs); end   % jsondecode gives a cell for mixed keys
    for k = 1:numel(fs)
        names{end+1} = char(fs{k}.name); %#ok<AGROW>
    end
end
if ~any(strcmp(names, 'local_identifier'))
    assumeFail(testCase, ...
        ['the resolved `entity` class declares no `local_identifier`; ' ...
         'DID_SCHEMA_PATH points at a pre-rename V_eta build.']);
end
end

% ===================== fixtures, built from the writer ======================

function v1 = sessionV1(reference)
%SESSIONV1 A did_v1 `session` exactly as ndi.session.dir writes one: one
%   property block carrying one field, no dependencies, no files.
v1 = struct();
v1.document_class = struct('class_name', 'session', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
v1.base = struct('id', 'sess_doc_1', 'session_id', 'sess_09', ...
    'name', 'ts_2024', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.session = struct('reference', reference);
end

function v1 = sessionVZetaVintage(reference)
%SESSIONVZETAVINTAGE The same document as a V_zeta-era body carried it: the
%   three invented fields alongside the real one. No NDI writer produces this;
%   a re-run of an already-once-migrated corpus can.
v1 = sessionV1(reference);
v1.session.type = 'experiment';
v1.session.date = '2024-06-01';
v1.session.purpose = 'characterisation';
end

% ===================== the rename ==========================================

function testReferenceBecomesLocalIdentifierWithIdPreserved(testCase)
% 1 -> 1, id PRESERVED. Every fold in this project that changed a document id
% created dangling references, so base.id is asserted before anything else.
out = runJ(sessionV1('ts_2024'));
verifyEmpty(testCase, out.quarantine, reasonsOf(out));
% ASSERT, not verify: everything below reads out.migrated{1}, and a verify on
% the count would let an empty result set pass the rest vacuously.
assertEqual(testCase, numel(out.migrated), 1, ...
    'the session migrator emitted no document; every assertion below would be vacuous');
doc = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(doc), 'session');
if did2.schema.cache.shared().sessionIdIsEdge() || did2.schema.cache.shared().sessionIsStated()
    % the session entity's id IS its session id (see the next test)
    verifyEqual(testCase, doc.get('base.id'), 'sess_09');
else
    verifyEqual(testCase, doc.get('base.id'), 'sess_doc_1');
end
% the session it belongs to: stored (base.session_id, or the edge), or, on a
% schema that states membership, the one the migration noted
% (did2.convert.sessionOf)
verifyEqual(testCase, did2.convert.sessionOf(doc), 'sess_09');
verifyEqual(testCase, doc.get('entity.local_identifier'), 'ts_2024');
end

function testOnTheEdgeShapeTheSessionIsReIdToItsSessionId(testCase)
% did-schema V_eta_relation_inheritance_plan.md (2026-10-20): `session_id` is
% an edge to the session entity, whose base.id IS the session id -- so the
% migrated session takes the v1 base.session_id as its id and its own edge
% points at itself. On the field shape base.id is preserved, as before.
out = runJ(sessionV1('ts_2024'));
assertEqual(testCase, numel(out.migrated), 1, 'nothing emitted');
s = out.migrated{1}.toStruct();
if did2.schema.cache.shared().sessionIsStated()
    % [session membership is stated, not stored] (Jess Haley, 2026-11-30):
    % the entity keeps the session id as its id, and stores no session
    verifyEqual(testCase, did2.document.idOf(s), 'sess_09');
    verifyFalse(testCase, isfield(s, 'session_id'), 'no session_id field is stored');
    verifyFalse(testCase, ~isempty(s.depends_on) && any(strcmp({s.depends_on.name}, 'session_id')), ...
        'no session_id edge is stored');
elseif did2.schema.cache.shared().sessionIdIsEdge()
    verifyEqual(testCase, did2.document.idOf(s), 'sess_09');
    verifyFalse(testCase, isfield(did2.document.blockOf(s, 'base'), 'session_id'), ...
        'base.session_id survived beside the session_id edge');
    edges = s.depends_on(strcmp({s.depends_on.name}, 'session_id'));
    assertEqual(testCase, numel(edges), 1, 'expected exactly one session_id edge');
    verifyEqual(testCase, did2.schema.cache.sessionIdOf(s), did2.document.idOf(s), ...
        'the session entity must point at itself');
else
    verifyEqual(testCase, did2.document.idOf(s), 'sess_doc_1');
    verifyEqual(testCase, did2.document.blockOf(s, 'base').session_id, 'sess_09');
end
end

function testTheOldSpellingIsGoneNotMerelyShadowed(testCase)
% The rename COPIES then REMOVES. A body carrying both spellings would validate
% against a schema that declares neither twice, and the stale one would then be
% read by anything still looking for it -- one slot spelled two ways is the
% drift the rename exists to end.
out = runJ(sessionV1('ts_2024'));
assertEqual(testCase, numel(out.migrated), 1, 'nothing emitted');
blk = bodyBlock(out.migrated{1});
verifyFalse(testCase, isfield(blk, 'reference'), ...
    'session.reference survived the rename alongside session.local_identifier');
end

function testTheThreeVZetaInventionsAreRemoved(testCase)
% Not "are absent" -- REMOVED. Fed in deliberately, because they are undeclared
% on the post-rename schema and would quarantine the document if carried.
out = runJ(sessionVZetaVintage('ts_2024'));
assertEqual(testCase, numel(out.migrated), 1, 'nothing emitted');
blk = bodyBlock(out.migrated{1});
for f = {'type', 'date', 'purpose'}
    verifyFalse(testCase, isfield(blk, f{1}), ...
        sprintf('session.%s survived; it is undeclared and will quarantine', f{1}));
end
verifyEqual(testCase, out.migrated{1}.get('entity.local_identifier'), 'ts_2024');
end

function testTheRenamedDocumentValidates(testCase)
% The one test that can catch a schema/migrator disagreement: everything above
% runs with Validate false.
assumeVEtaSchemas(testCase);
out = runJValidated(sessionVZetaVintage('ts_2024'));
verifyEmpty(testCase, out.quarantine, reasonsOf(out));
assertEqual(testCase, numel(out.migrated), 1, 'nothing emitted');
verifyEqual(testCase, out.migrated{1}.get('entity.local_identifier'), 'ts_2024');
end

function testAnEmptyReferenceIsCountedRatherThanInvented(testCase)
% RENAMED 2026-10-21 from testAnEmptyReferenceQuarantinesRatherThanBeingInvented.
% A session with no reference is a FACT ABOUT THE SOURCE; manufacturing a
% handle for it would be the hollow-document defect. The registry says a
% session `requires` local_identifier (entity_type_bindings), and that check is
% REPORT-ONLY for now (Jess Haley, 2026-10-21, "b"): the session migrates with
% the field blank -- nothing invented -- and did2.validate.entityRequires
% COUNTS it missing. WHEN THE CHECK IS ARMED as a quarantining check (a later
% decision, taken from a corpus count), this becomes a quarantine assertion again.
assumeVEtaSchemas(testCase);
out = runJValidated(sessionV1(''));
verifyEmpty(testCase, out.quarantine, ...
    'report-only: an empty session reference is counted, not quarantined');
assertNotEmpty(testCase, out.migrated, 'the session was not migrated');
s = out.migrated{1}.toStruct();
lid = '';
if isfield(did2.document.blockOf(s, 'entity'), 'local_identifier'); lid = char(did2.document.blockOf(s, 'entity').local_identifier); end
verifyEmpty(testCase, strtrim(lid), 'nothing may invent a handle');
rep = did2.validate.entityRequires(out.migrated);
verifyEqual(testCase, rep.entities_inspected, 1);
row = rep.by_type_field(strcmp({rep.by_type_field.entity_type}, 'session') ...
    & strcmp({rep.by_type_field.field}, 'local_identifier'));
assertNumElements(testCase, row, 1, 'no session/local_identifier row in the census');
verifyEqual(testCase, row.inspected, 1);
verifyEqual(testCase, row.missing, 1, 'the empty reference is COUNTED missing');
end

function testABodyWithNoSessionBlockPassesThroughUnchanged(testCase)
% The migrator guards on the block's presence. A body reaching it without one
% is not something to error on -- it is nothing to rewrite.
v1 = sessionV1('ts_2024');
v1 = rmfield(v1, 'session');
out = runJ(v1);
assertEqual(testCase, numel(out.migrated), 1, 'nothing emitted');
verifyEqual(testCase, out.migrated{1}.get('base.id'), did2.unittest.helpers.sessionDocumentId('sess_doc_1', 'sess_09'), ...
    'the block is not rewritten; on the edge shape the session is still re-id');
end
