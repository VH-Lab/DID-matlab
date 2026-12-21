function tests = testCarryUnnamedEntities
%TESTCARRYUNNAMEDENTITIES did2.convert.carryUnnamedEntities: an entity no
%   interaction in its session names is carried whole as v1, with the
%   assertions about it (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-01 [an entity no interaction names is
%   carried for mapping]); it runs on the whole set after NDI's second pass.
%
%   The batch is hand-built: v2 documents with the class chains and edges the
%   pass reads, pass 1's source_outputs naming the v1 input each came from,
%   and the v1 inputs. Sessions come from a SessionOf handle, as NDI's session
%   index (or did2.convert.sessionOf on a stated schema) gives them.
%
%   CHANGED 2026-12-22 (VH-Lab/DID-matlab#726; [time places statements,
%   participation places entities], Jess Haley, 2026-12-22): by default an
%   unnamed entity is placed by a `participates in` relation to its v1
%   session instead of being carried. The carry these tests checked is kept
%   under 'Unplaced', 'carry', and the tests that check it pass that option
%   (the carry itself is checked unchanged); the default is checked by the
%   tests at the end.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).
%
%   Run with:  results = runtests('did2.unittest.testCarryUnnamedEntities');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping unnamed-entity carry tests');
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function testTheUnnamedEntityAndItsAssertionAreCarriedAsV1(testCase)
[result, v1, sessionOf] = fixture();
[out, rep] = did2.convert.carryUnnamedEntities(result, v1, 'SessionOf', sessionOf, ...
    'Unplaced', 'carry');
verifyEqual(testCase, rep.documents_seen, numel(result.migrated));
verifyEqual(testCase, rep.entities_seen, 5, 'the session entity is not counted');
verifyEqual(testCase, rep.entities_carried, 1);
verifyEqual(testCase, rep.carried_entity_ids, {'ent_1'});
verifyEqual(testCase, rep.assertions_carried, 1);
verifyEqual(testCase, rep.v1_sources_carried, 1);
verifyEqual(testCase, rep.v2_documents_removed, 2);
ids = idsOf(out);
verifyFalse(testCase, any(strcmp(ids, 'asrt_1')), 'the assertion about it left the v2 set');
carried = out.migrated{strcmp(ids, 'v1_subj_1')};
verifyEqual(testCase, carried.toStruct().document_class.schema_version, 'did_v1');
verifyFalse(testCase, any(strcmp(ids, 'ent_1')), 'the v2 entity left the set');
end

function testANamedEntityStays(testCase)
[result, v1, sessionOf] = fixture();
out = did2.convert.carryUnnamedEntities(result, v1, 'SessionOf', sessionOf);
ids = idsOf(out);
verifyTrue(testCase, all(ismember({'ent_2', 'obs_2', 'sess_A'}, ids)));
end

function testRefusedRatherThanLeavingAnEdgeOnV1(testCase)
% ent_3 is pointed at by a relation; ent_5 is named only by an interaction of
% ANOTHER session, which still points at it; ent_4 has no v1 source
[result, v1, sessionOf] = fixture();
[out, rep] = did2.convert.carryUnnamedEntities(result, v1, 'SessionOf', sessionOf);
verifyEqual(testCase, rep.entities_unnamed, 4);
verifyEqual(testCase, rep.refused_pointed_at, 2);
verifyEqual(testCase, rep.refused_no_v1_source, 1);
verifyEqual(testCase, rep.refused_source_shared, 0);
verifyTrue(testCase, all(ismember({'ent_3', 'ent_4', 'ent_5'}, idsOf(out))));
verifyFalse(testCase, any(ismember({'ent_3', 'ent_4', 'ent_5'}, rep.placed_entity_ids)), ...
    'a refused entity is neither carried nor placed');
end

function testASharedSourceIsRefused(testCase)
% the v1 source of ent_1 also became a document that stays v2
[result, v1, sessionOf] = fixture();
result.source_outputs(1).output_ids{end+1} = 'obs_2';
[~, rep] = did2.convert.carryUnnamedEntities(result, v1, 'SessionOf', sessionOf);
verifyEqual(testCase, rep.entities_carried, 0);
verifyEqual(testCase, rep.refused_source_shared, 1);
end

function testAnEmptyBatchReportsItsDenominator(testCase)
[out, rep] = did2.convert.carryUnnamedEntities(struct('migrated', {{}}), {});
verifyTrue(testCase, rep.ran);
verifyEqual(testCase, rep.documents_seen, 0);
verifyEmpty(testCase, out.migrated);
end

function testTheReportIsOnTheResultAndWhenStatedFollowsTheSchema(testCase)
% DID's batch chain calls it with 'WhenStated' true and reads the report from
% RESULT.unnamed_entity_carry ([an unnamed probe stays carried as v1], Jess
% Haley, 2026-12-20): it carries only where membership is stated, as
% ndi.migrate.local calls it
[out, rep] = did2.convert.carryUnnamedEntities(struct('migrated', {{}}), {}, ...
    'WhenStated', true);
verifyTrue(testCase, isfield(out, 'unnamed_entity_carry'));
verifyEqual(testCase, out.unnamed_entity_carry, rep);
stated = did2.schema.cache.shared().sessionIsStated();
verifyEqual(testCase, rep.ran, stated);
if ~stated
    verifyNotEmpty(testCase, rep.why);
end
verifyEqual(testCase, rep.entities_carried, 0);
end

function testFlatDocumentsWithSessionsFromTheLedger(testCase)
% The same batch in the FLAT shape the switch writes (did-schema #414, [flat
% document layout is the target]: top-level `id`, `document_creation_timestamp`
% and `entity_type`, no `base` block) with NO session_id stored ([session
% membership is stated, not stored]): each document's session comes from
% did2.convert.sessionLedger, through the default SessionOf
% (did2.convert.sessionOf), as it does in a migration on a stated schema.
% The answer is the nested batch's, document for document.
did2.convert.sessionLedger('clear');
testCase.addTeardown(@() did2.convert.sessionLedger('clear'));
[result, v1, ~, sessions] = fixture(true);
for k = keys(sessions)
    did2.convert.sessionLedger('record', k{1}, sessions(k{1}));
end
for k = 1:numel(result.migrated)   % the shape is really flat, with no session
    b = result.migrated{k}.toStruct();
    assertFalse(testCase, isfield(b, 'base'), 'a flat fixture document has no base block');
    assertTrue(testCase, isfield(b, 'id'));
    assertEmpty(testCase, did2.schema.cache.sessionIdOf(b), ...
        'a flat fixture document stores no session');
end
[out, rep] = did2.convert.carryUnnamedEntities(result, v1, 'Unplaced', 'carry');
verifyEqual(testCase, rep.documents_seen, numel(result.migrated));
verifyEqual(testCase, rep.entities_seen, 5, 'the session entity is not counted');
verifyEqual(testCase, rep.entities_unnamed, 4);
verifyEqual(testCase, rep.entities_carried, 1);
verifyEqual(testCase, rep.carried_entity_ids, {'ent_1'});
verifyEqual(testCase, rep.assertions_carried, 1);
verifyEqual(testCase, rep.refused_pointed_at, 2);
verifyEqual(testCase, rep.refused_no_v1_source, 1);
ids = idsOf(out);
verifyFalse(testCase, any(ismember({'ent_1', 'asrt_1'}, ids)));
verifyTrue(testCase, all(ismember({'ent_2', 'obs_2', 'sess_A', 'ent_3', 'ent_4', 'ent_5'}, ids)));
carried = out.migrated{strcmp(ids, 'v1_subj_1')};
verifyEqual(testCase, carried.toStruct().document_class.schema_version, 'did_v1');
end

function testASubjectOrRigThatStatesItsSessionIsNotCarried(testCase)
% [every subject states its session] (which replaces [an entity no
% interaction names is carried for mapping] for subjects) and [every rig
% states its session] (Jess Haley, 2026-12-11): an organism or a rig's device
% that is the child of a "participates in" (RO:0000056) relation has a
% stated session and is not carried, though no interaction names it; the
% rest of the batch is decided as before. The flat layout (UPDATED
% 2026-12-16: both layouts until [no nested v2 governs stored documents],
% Jess Haley, 2026-12-15, replaced the nested v2 one; did-schema#569).
for flat = true
    [result, v1, sessionOf, sessions] = fixture(flat);
    result.migrated = [result.migrated, { ...
        doc('ent_6', {'entity'}, {}, 'organism', flat), ...
        participation('pin_6', 'ent_6', 'sess_A', flat), ...
        doc('dev_7', {'entity'}, {}, 'device', flat), ...
        participation('pin_7', 'dev_7', 'sess_A', flat)}];
    result.source_outputs = [result.source_outputs, ...
        row(9, 'v1_subj_6', {'ent_6', 'pin_6'}), row(10, 'v1_daq_7', {'dev_7', 'pin_7'})];
    v1 = [v1, {v1doc('v1_subj_6'), v1doc('v1_daq_7')}];
    for k = {'ent_6', 'pin_6', 'dev_7', 'pin_7'}
        sessions(k{1}) = 'sess_A';
    end
    sessionOf = @(d) lookup(sessions, did2.document.idOf(d));
    [out, rep] = did2.convert.carryUnnamedEntities(result, v1, 'SessionOf', sessionOf, ...
        'Unplaced', 'carry');
    verifyEqual(testCase, rep.documents_seen, numel(result.migrated), 'the denominator');
    verifyEqual(testCase, rep.entities_seen, 7);
    verifyEqual(testCase, rep.entities_stated, 2, 'ent_6 and dev_7 state their session');
    verifyEqual(testCase, rep.entities_unnamed, 4, 'as without them');
    verifyEqual(testCase, rep.carried_entity_ids, {'ent_1'});
    ids = idsOf(out);
    verifyTrue(testCase, all(ismember({'ent_6', 'pin_6', 'dev_7', 'pin_7'}, ids)));
end
end

function testAnUnnamedEntityStatesItsV1SessionInsteadOfBeingCarried(testCase)
% the default ([time places statements, participation places entities]:
% "`participates in` a session or an epoch, for any entity";
% VH-Lab/DID-matlab#726): ent_1, which no interaction names, stays v2 with
% its assertion asrt_1, and one `participates in` relation (RO:0000056)
% from it to its v1 base.session_id (sess_A) is added; nothing is carried.
% The refusals are as before. Only where the relation can be written
% (did2.convert.writesParticipation); otherwise the carry stands.
assumeTrue(testCase, did2.convert.writesParticipation(), ...
    'the loaded schema does not state membership or bind "participates in"');
[result, v1, sessionOf] = fixture();
[out, rep] = did2.convert.carryUnnamedEntities(result, v1, 'SessionOf', sessionOf);
verifyEqual(testCase, rep.documents_seen, numel(result.migrated), 'the denominator');
verifyEqual(testCase, rep.entities_unnamed, 4);
verifyEqual(testCase, rep.entities_placed, 1);
verifyEqual(testCase, rep.placed_entity_ids, {'ent_1'});
verifyEqual(testCase, rep.participation_written, 1);
verifyEqual(testCase, rep.entities_carried, 0, 'nothing is carried');
verifyEqual(testCase, rep.v1_sources_carried, 0);
verifyEqual(testCase, rep.refused_pointed_at, 2);
verifyEqual(testCase, rep.refused_no_v1_source, 1);
ids = idsOf(out);
verifyTrue(testCase, all(ismember({'ent_1', 'asrt_1'}, ids)), 'the entity and its assertion stay v2');
verifyFalse(testCase, any(strcmp(ids, 'v1_subj_1')), 'its v1 source is not carried');
verifyEqual(testCase, numel(ids), numel(result.migrated) + 1, 'one relation is added');
rel = out.migrated{end}.toStruct();
verifyEqual(testCase, rel.document_class.class_name, 'directed_relation');
e = rel.depends_on;
verifyEqual(testCase, char(e(strcmp({e.name}, 'child_id')).document_id), 'ent_1');
verifyEqual(testCase, char(e(strcmp({e.name}, 'parent_id')).document_id), 'sess_A');
r = did2.document.blockOf(rel, 'directed_relation');
verifyTrue(testCase, did2.build.isVocabulary(r.relation, 'relation', 'participates_in'));
% the same run again mints the same relation (its id is derived)
out2 = did2.convert.carryUnnamedEntities(result, v1, 'SessionOf', sessionOf);
verifyEqual(testCase, did2.document.idOf(out2.migrated{end}), did2.document.idOf(out.migrated{end}));
end

function testAnUnnamedEntityWithNoV1SessionIsStillCarried(testCase)
% [a carry kept for missing placement is reported] (Jess Haley,
% 2026-12-22): an entity no interaction names whose v1 document names no
% session cannot be placed; it is carried whole as v1, as before, and the
% report lists it
assumeTrue(testCase, did2.convert.writesParticipation(), ...
    'the loaded schema does not state membership or bind "participates in"');
[result, v1, sessionOf] = fixture();
b = v1{1};
b.base.session_id = '';
v1{1} = b;
[out, rep] = did2.convert.carryUnnamedEntities(result, v1, 'SessionOf', sessionOf);
verifyEqual(testCase, rep.entities_placed, 0);
verifyEqual(testCase, rep.entities_carried, 1);
verifyEqual(testCase, rep.carried_entity_ids, {'ent_1'});
ids = idsOf(out);
verifyFalse(testCase, any(ismember({'ent_1', 'asrt_1'}, ids)));
verifyTrue(testCase, any(strcmp(ids, 'v1_subj_1')), 'carried whole as v1');
end

% ===================== the fixture =============================================

function [result, v1, sessionOf, sessions] = fixture(flat)
% FLAT true builds the v2 documents in the flat shape (see doc), the
% default (UPDATED 2026-12-16: the default was the nested v2 shape, which
% [no nested v2 governs stored documents] (Jess Haley, 2026-12-15, did-schema
% did_v2_go_forward_class_audit.md) replaced; did2.document.entityTypeOf reads
% a flat entity only, did-schema#569)
if nargin < 1
    flat = true;
end
ent = {'entity'};
obs = {'observation', 'interaction', 'statement'};
asr = {'assertion', 'statement'};
rel = {'directed_relation'};
docs = { ...
    doc('sess_A', ent, {}, 'session', flat), ...
    doc('ent_1', ent, {}, 'organism', flat), ...
    doc('asrt_1', asr, {'entity_id', 'ent_1'}, '', flat), ...
    doc('ent_2', ent, {}, 'organism', flat), ...
    doc('obs_2', obs, {'entity_id', 'ent_2'}, '', flat), ...
    doc('ent_3', ent, {}, 'organism', flat), ...
    doc('rel_3', rel, {'child_id', 'ent_3', 'parent_id', 'sess_A'}, '', flat), ...
    doc('ent_4', ent, {}, 'organism', flat), ...
    doc('ent_5', ent, {}, 'organism', flat), ...
    doc('obs_5', obs, {'entity_id', 'ent_5'}, '', flat)};
result = struct('migrated', {docs});
result.source_outputs = [ ...
    row(1, 'v1_subj_1', {'ent_1', 'asrt_1'}), ...
    row(2, 'v1_subj_2', {'ent_2'}), ...
    row(3, 'v1_probe_2', {'obs_2'}), ...
    row(4, 'v1_subj_3', {'ent_3'}), ...
    row(5, 'v1_rel_3', {'rel_3'}), ...
    row(6, 'v1_subj_5', {'ent_5'}), ...
    row(7, 'v1_obs_5', {'obs_5'}), ...
    row(8, 'v1_sess', {'sess_A'})];
v1 = arrayfun(@(r) v1doc(r.id), result.source_outputs, 'UniformOutput', false);
sessions = containers.Map( ...
    {'sess_A', 'ent_1', 'ent_2', 'obs_2', 'ent_3', 'ent_4', 'ent_5', 'obs_5'}, ...
    {'sess_A', 'sess_A', 'sess_A', 'sess_A', 'sess_A', 'sess_A', 'sess_A', 'sess_B'});
sessionOf = @(d) lookup(sessions, did2.document.idOf(d));
end

function d = doc(id, chain, edgePairs, typeName, flat)
% FLAT: the switch's shape (did-schema #414): top-level id and
% document_creation_timestamp, the entity's type as top-level entity_type, no
% base or entity block, no session stored, the default (UPDATED 2026-12-16,
% as fixture above). Otherwise the nested shape.
if nargin < 5
    flat = true;
end
b = struct();
supers = struct('class_name', chain(2:end), 'class_version', '1.0.0');
b.document_class = struct('class_name', chain{1}, 'class_version', '1.0.0', ...
    'superclasses', supers, 'schema_version', did2.schema.v2Stamp());
deps = struct('name', {}, 'document_id', {});
for k = 1:2:numel(edgePairs)
    deps(end+1) = struct('name', edgePairs{k}, 'document_id', edgePairs{k+1}); %#ok<AGROW>
end
b.depends_on = deps;
if flat
    b.id = id;
    b.document_creation_timestamp = '2024-06-01T12:00:00.000Z';
    if ~isempty(typeName)
        b.entity_type = struct('name', typeName);
        b.local_identifier = id;
    end
else
    b.base = struct('id', id, 'creation_timestamp', '2024-06-01T12:00:00.000Z');
    if ~isempty(typeName)
        b.entity = struct('type', struct('name', typeName), 'local_identifier', id);
    end
end
d = did2.document(b);
end

function d = participation(id, childId, sessionId, flat)
% a "participates in" (RO:0000056) directed_relation from CHILDID to the
% session SESSIONID, in either layout
d = doc(id, {'directed_relation', 'relation'}, {'child_id', childId, 'parent_id', sessionId}, '', flat);
b = d.toStruct();
t = struct('node', 'RO:0000056', 'name', 'participates in');
if flat
    b.relation = t;
else
    b.directed_relation = struct('relation', t);
end
d = did2.document(b);
end

function r = row(k, id, outs)
r = struct('input_index', k, 'id', id, 'class_name', 'subject', 'done', true, ...
    'carried', false, 'output_ids', {outs});
end

function b = v1doc(id)
b = struct();
b.document_class = struct('class_name', 'subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
b.base = struct('id', id, 'session_id', 'sess_A', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
b.subject = struct('local_identifier', id, 'description', '');
end

function v = lookup(m, k)
v = '';
if isKey(m, k); v = m(k); end
end

function ids = idsOf(result)
ids = cellfun(@(d) char(did2.document.idOf(d)), result.migrated, 'UniformOutput', false);
end
