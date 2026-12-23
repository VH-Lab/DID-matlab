function tests = testRawV1RoundTripSession
%TESTRAWV1ROUNDTRIPSESSION The session / dataset / presentation family read as
%   raw v1, and its round trip: session, session_in_a_dataset, dataset_remote,
%   metadata_editor and stimulus_presentation.
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md): [migrators read raw v1] (switched one
%   family at a time, did2.convert.rawV1Classes), [migration reliability
%   practices] (a) (a round trip per class, did2.convert.roundtrip.check), and
%   [rename clashes are malformed] (what the deleted universalRenames would
%   have discarded is carried, carry-100). The test of the round trip is [lossless means round
%   trip].
%
%   THE v1 DOCUMENTS are built from NDI's templates at the locked NDI-matlab
%   `main` (3cb19a8; tests/+did2/fixtures/ndi_templates, copied verbatim:
%   session.json, session_in_a_dataset.json, dataset_remote.json,
%   metadata_editor.json, stimulus_presentation.json, epochid.json, app.json,
%   base.json) in the shapes their writers give them, and pass through
%   jsonencode/jsondecode as a corpus delivers them:
%     session          +session/dir.m: ndi.document('session',
%                      'session.reference', ref) + newdocument(): base.id the
%                      document's own, base.session_id the session's, name ''
%     membership       +ndi/dataset.m: session_id, session_reference,
%                      is_linked (0 ingested / 1 linked), session_creator
%                      'ndi.session.dir', session_creator_input1..6 from
%                      creator_args() {reference, path, id} (input2 '' for an
%                      ingested session); base.session_id the dataset's id
%     dataset_remote   +cloud/+internal/createRemoteDatasetDoc.m: dataset_id
%                      and organization_id (both cloud ids), no depends_on
%     metadata_editor  +metadata_ds_core/saveEditor2Doc.m: the editor's form
%                      in metadata_structure (convertDatasetInfoToDocument)
%     presentation     +app/+stimulus/decoder.m: presentation_order, stimuli
%                      parameters, epochid, presentation_time.bin, the
%                      stimulus_element_id edge and newdocument()'s `app`
%   The session, membership, remote and presentation shapes are those of all
%   53 / 48 / 4 / 1,428 corpus documents (census of the corpus zips,
%   2026-10-27); the one corpus metadata_editor (Soph) states three form
%   fields.
%
%   Pass 1 converts the session, the membership (or carries it), the remote
%   record and the form, and carries the presentation for NDI's second pass
%   (carry-045). control_stimulus_ids reads raw v1 too since 2026-10-30 and is
%   always carried (carry-152); its round trip is in testMigratorsJStimulusModel.
%
%   WHAT V2 DOES NOT KEEP is listed per fixture as KNOWN FINDINGS (questions
%   for the team; today's behaviour is kept): each document's own v1 id where
%   the migration re-ids or mints (session, membership, remote record, form),
%   and a V_zeta-vintage session's three dropped inventions.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== the switch ======================================

function testTheFiveClassesAreSwitched(testCase)
names = did2.convert.rawV1Classes();
for c = {'session', 'session_in_a_dataset', 'dataset_remote', 'metadata_editor', ...
        'stimulus_presentation'}
    verifyTrue(testCase, any(strcmp(names, c{1})), c{1});
end
% INVERTED 2026-10-30 (it asserted control_stimulus_ids stays on the renamed
% path): [migrators read raw v1] (Decided by Jess Haley, 2026-10-26, did-schema
% V_eta_go_forward_class_audit.md) switches every class; the record is carried
% (carry-152) and NDI's second pass reads it from v1 (NDI-matlab #1082), the
% two reasons it stayed renamed
verifyTrue(testCase, any(strcmp(names, 'control_stimulus_ids')), ...
    'control_stimulus_ids reads raw v1');
r = runRaw({writerSession('sd_1', 'sess_1', 'exp1'), ...
    writerMembership('sid_1', 'ds_1', 'sess_1', 'exp1', 0, ''), ...
    writerRemote('dr_1', 'ds_1'), writerEditor('me_1', 'ds_1', sophForm()), ...
    writerPresentation('sp_1')});
verifyEqual(testCase, r.summary.legacy_ndi_document.bodies_read_raw_v1, 5);
end

% ===================== session ==========================================

function testWriterSessionsConvertAndRoundTrip(testCase)
cases = {'session', writerSession('sd_A', 'sess_A', '2021-04-01'); ...
    'dataset session', writerSession('sd_D', 'ds_D', 'my_dataset')};
for k = 1:size(cases, 1)
    [label, v1] = cases{k, :};
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    verifyEqual(testCase, numel(out.migrated), 1, label);
    verifyEmpty(testCase, out.passthrough, [label ': converted']);
    verifyEqual(testCase, char(out.migrated{1}.get('local_identifier')), ...
        v1.session.reference, label);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyFalse(testCase, r.carried, label);
    verifyRoundTrip(testCase, r, label, findingsFor('session'));
    accounted = [r.matched, r.not_set];
    for p = {'base.session_id', 'base.datestamp', 'base.name', ...
            'document_class.class_name', 'session.reference'}
        verifyTrue(testCase, any(strcmp(p{1}, accounted)), ...
            sprintf('%s: %s is not accounted for', label, p{1}));
    end
end
end

function testAVZetaSessionLosesOnlyItsInventions(testCase)
% the three V_zeta fields (TEAM-SIGN-OFF [session]: DELETED) are still read and
% dropped, as before the switch; the round trip names them
v1 = writerSession('sd_Z', 'sess_Z', 'exp9');
v1.session.type = 'experiment';
v1.session.date = '2024-06-01';
v1.session.purpose = 'characterisation';
v1 = jsondecode(jsonencode(v1));
out = runRaw(v1);
verifyEmpty(testCase, out.passthrough, 'converted, as before');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyRoundTrip(testCase, r, 'session with the three deleted fields', [findingsFor('session'), ...
    {'session.date', 'session.purpose', 'session.type'}]);
end

function testAnUnreadSessionFieldOrEdgeIsCarried(testCase)
% before the switch a field outside the template, or an edge, was dropped
% without a word; now the document is carried whole, carry-100 ([fields
% outside the template are malformed])
v1 = writerSession('sd_X', 'sess_X', 'exp2');
v1.session.notes = 'a stray field';
w = writerSession('sd_Y', 'sess_Y', 'exp3');
w.depends_on = struct('name', 'subject_id', 'value', 'subj_1');
cases = {'session.notes', jsondecode(jsonencode(v1)); ...
    'depends_on(subject_id)', jsondecode(jsonencode(w))};
for k = 1:size(cases, 1)
    [what, body] = cases{k, :};
    out = runRaw(body);
    verifyCarriedUntouched(testCase, out, body, what);
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, contains(d, what), d);
    verifyTrue(testCase, startsWith(d, '[carry-100] '), d);
end
end

function testALegacyBlockBesideBaseIsCarriedOnBothPaths(testCase)
v1 = writerSession('sd_L', 'sess_L', 'exp4');
v1.ndi_document = struct('id', 'sd_L', 'type', 'session');
v1 = jsondecode(jsonencode(v1));
raw = runRaw(v1);
verifyCarriedUntouched(testCase, raw, v1, 'legacy beside base');
d = raw.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-100] '), d);
end

% ===================== session_in_a_dataset ==============================

function testAnIngestedMembershipConvertsAndRoundTrips(testCase)
% the session is in the batch, so its reference is compared and dropped
% ([ingested session membership]); its entity is handed to the round trip
s = writerSession('sd_A', 'sess_A', '2021-04-01');
m = writerMembership('sid_A', 'ds_1', 'sess_A', '2021-04-01', 0, '');
out = runRaw({s, m});
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'both converted');
docs = membershipDocs(out, 'sess_A');
verifyEqual(testCase, numel(docs), 3, 'dataset entity, relation, session entity');
r = did2.convert.roundtrip.check(m, docs);
verifyFalse(testCase, r.carried);
verifyRoundTrip(testCase, r, 'ingested membership', findingsFor('membership'));
rel = docWithId(out, 'sid_A');
assertNotEmpty(testCase, rel, 'the relation takes the v1 id ([every v1 id survives])');
verifyEqual(testCase, char(rel.get('document_class.class_name')), 'directed_relation');
verifyTrue(testCase, any(strcmp('session_in_a_dataset.session_creator_input1', r.restated)), ...
    'the reference copy in input1 is restated');
verifyTrue(testCase, any(strcmp('session_in_a_dataset.session_creator_input3', r.restated)), ...
    'the id copy in input3 is restated');
end

function testASessionOutsideTheBatchIsComparedThroughTheSessionContext(testCase)
% a sharded run holds the membership without its session (tools/shard_corpus.py
% SESSION CONTEXT): with the session passed as 'SessionContext' the reference
% is compared and dropped as in a run that holds the session; without it the
% membership is carried under carry-069. The context session is not migrated.
s = writerSession('sd_A', 'sess_A', '2021-04-01');
m = writerMembership('sid_C', 'ds_1', 'sess_A', '2021-04-01', 0, '');
out = did2.convert.v1_to_v2({m}, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'SessionContext', {jsonencode(s)});
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'the membership converted');
rel = docWithId(out, 'sid_C');
assertNotEmpty(testCase, rel, 'the relation takes the v1 id');
verifyEqual(testCase, char(rel.get('document_class.class_name')), 'directed_relation');
verifyEmpty(testCase, docWithId(out, 'sd_A'), 'the context session was migrated');
out = runRaw({m});
emitted = docWithId(out, 'sid_C');
assertNotEmpty(testCase, emitted);
verifyEqual(testCase, char(emitted.get('document_class.schema_version')), 'did_v1');
notes = strjoin(out.summary.migration_notes.carried_as_v1.distinct_details, ' | ');
verifyTrue(testCase, contains(notes, '[carry-069]'), notes);
end

function testTwoShardsSplitAMembershipFromItsSessionAndIntegrityHolds(testCase)
% a two-shard cut (tools/shard_corpus.py): shard A holds the membership (in
% the dataset's session), shard B its member session. Shard A, given B's
% session as SessionContext, migrates the membership; its edge to the
% session entity B holds is counted as resolved in another shard, never as an
% orphan, and the union of the two shards resolves every edge in-batch.
s = writerSession('sd_A', 'sess_A', '2021-04-01');
m = writerMembership('sid_A', 'ds_1', 'sess_A', '2021-04-01', 0, '');
outA = did2.convert.v1_to_v2({m}, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'SessionContext', {jsonencode(s)}, 'CheckReferences', true);
verifyEmpty(testCase, outA.quarantine);
verifyEmpty(testCase, outA.passthrough, 'the membership migrated');
verifyEqual(testCase, outA.session_context.documents, 1);
verifyEqual(testCase, outA.session_context.session_ids, {'sess_A'});
rA = outA.references;
verifyEqual(testCase, rA.orphan_count, 0, sprintf('orphans: %s', jsonencode(rA.orphans)));
verifyEqual(testCase, rA.context_ids, 1);
verifyGreaterThan(testCase, rA.context_resolved_count, 0, ...
    'the edge to the other shard''s session is not reported');
verifyEqual(testCase, unique({rA.context_resolved.edge_document_id}), {'sess_A'});
outB = did2.convert.v1_to_v2({s}, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'CheckReferences', true);
verifyNotEmpty(testCase, docWithId(outB, 'sess_A'), 'shard B holds the session entity');
verifyEqual(testCase, outB.references.context_resolved_count, 0, 'no context, none counted');
union = did2.validate.references([outA.migrated(:); outB.migrated(:)]);
verifyEqual(testCase, union.orphan_count, 0, 'the union of the shards resolves every edge');
verifyEqual(testCase, union.context_resolved_count, 0);
verifyEqual(testCase, union.edges_examined, rA.edges_examined + outB.references.edges_examined);
end

function testDatasetEntityPassKeepsAMembershipWhoseSessionIsInAnotherShard(testCase)
% the two-shard cut above, through the batch pass: shard A holds the dataset
% entity and the membership, shard B the member session. With the session
% context (result.session_context.session_ids, as v1_to_v2 reports it, or
% 'ContextIds') resolveDatasetEntities keeps the edge and counts it as kept in
% another shard; the reference sweep counts it context_resolved, 0 orphans.
% With no context it is dropped as before (Soph run 50312020111 shard 0:
% 29 of 32 dropped, child absent from batch).
s = writerSession('sd_A', 'sess_A', '2021-04-01');
m = writerMembership('sid_A', 'ds_1', 'sess_A', '2021-04-01', 0, '');
outA = did2.convert.v1_to_v2({m}, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'SessionContext', {jsonencode(s)});
verifyEqual(testCase, outA.session_context.session_ids, {'sess_A'});
[res, rep] = did2.convert.resolveDatasetEntities(outA, 'TargetVersion', 'did_v2');
verifyGreaterThan(testCase, rep.dataset_entities_seen, 0, 'shard A holds the dataset entity');
verifyEqual(testCase, rep.membership_relations_seen, 1);
verifyEqual(testCase, rep.context_ids, 1);
verifyEqual(testCase, rep.membership_kept_child_in_another_shard, 1);
verifyEqual(testCase, rep.membership_kept_child_present, 0);
verifyEqual(testCase, rep.membership_dropped_child_absent, 0);
verifyEqual(testCase, rep.documents_removed_unattributed, 0);
verifyNotEmpty(testCase, docWithId(res, 'sid_A'), 'the membership edge was dropped');
refs = did2.validate.references(res.migrated, 'ContextIds', res.session_context.session_ids);
verifyEqual(testCase, refs.orphan_count, 0, sprintf('orphans: %s', jsonencode(refs.orphans)));
verifyGreaterThan(testCase, refs.context_resolved_count, 0);
verifyTrue(testCase, any(strcmp({refs.context_resolved.edge_document_id}, 'sess_A')), ...
    'the edge to the other shard''s session is not counted context_resolved');
% given explicitly, the same
[~, rep] = did2.convert.resolveDatasetEntities(rmfield(outA, 'session_context'), ...
    'TargetVersion', 'did_v2', 'ContextIds', {'sess_A'});
verifyEqual(testCase, rep.membership_kept_child_in_another_shard, 1);
% no context (a whole-dataset run, NDI's ndi.migrate.local): dropped as before
noCtx = outA;
noCtx.session_context.session_ids = {};
[res, rep] = did2.convert.resolveDatasetEntities(noCtx, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep.context_ids, 0);
verifyEqual(testCase, rep.membership_kept_child_in_another_shard, 0);
verifyEqual(testCase, rep.membership_dropped_child_absent, 1);
verifyEmpty(testCase, docWithId(res, 'sid_A'), 'the edge was kept with no context');
[~, rep] = did2.convert.resolveDatasetEntities(rmfield(outA, 'session_context'), ...
    'TargetVersion', 'did_v2');
verifyEqual(testCase, rep.membership_dropped_child_absent, 1, 'no session_context field');
% a context naming another session does not save the edge
[~, rep] = did2.convert.resolveDatasetEntities(outA, 'TargetVersion', 'did_v2', ...
    'ContextIds', {'sess_B'});
verifyEqual(testCase, rep.membership_dropped_child_absent, 1);
end

function testAMembershipWhoseSessionIsInAnotherShardRoundTrips(testCase)
% Soph run 50941402390 (DID-matlab V2 at 2d490796), shard 0: the 29
% session_in_a_dataset documents resolveDatasetEntities kept with their
% member session in another shard (membership_kept_child_in_another_shard
% 29) each read session_reference and session_creator_input1 lost in the
% whole-batch round trip, e.g. 4126962b3efefbf1_c0d064cbe2c1e59a: v1
% "2021-04-01" rebuilt "". This fixture is the writer's membership of that
% shape (an ingested session, reference "2021-04-01" restated in input1, the
% session id in input3). The migrator compared the reference through the
% SessionContext and dropped it as the session entity's local_identifier
% ([ingested session membership]); that entity is the other shard's, so the
% inverse had nothing to read it from. Given the same context, wholeBatch
% rebuilds both. CONTROL: without it, the same two paths are lost, so the
% check is not weakened.
s = writerSession('sd_A', 'sess_A', '2021-04-01');
m = writerMembership('sid_A', 'ds_1', 'sess_A', '2021-04-01', 0, '');
sessionContext = {jsonencode(s)};
out = did2.convert.v1_to_v2({m}, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'SessionContext', sessionContext);
assertEmpty(testCase, out.passthrough, 'premise: the membership converted');
[out, rep] = did2.convert.resolveDatasetEntities(out, 'TargetVersion', 'did_v2');
assertEqual(testCase, rep.membership_kept_child_in_another_shard, 1, ...
    'premise: the membership is kept with its session in another shard');
r = did2.convert.roundtrip.wholeBatch({m}, out, 'SessionContext', sessionContext);
verifyEqual(testCase, r.session_context.documents, 1);
verifyEqual(testCase, r.session_context.sessions, 1);
verifyEqual(testCase, r.sources_compared, 1);
verifyFalse(testCase, any(strcmp({r.failures.source_id}, 'sid_A')), describeFailure(r, 'sid_A'));
verifyEqual(testCase, r.failures_total, 0);
% CONTROL: no context, the reference and its copy are lost, as on the corpus
r0 = did2.convert.roundtrip.wholeBatch({m}, out);
verifyEqual(testCase, r0.session_context.documents, 0);
verifyEqual(testCase, r0.session_context.sessions, 0);
k = find(strcmp({r0.failures.source_id}, 'sid_A'), 1);
assertNotEmpty(testCase, k, 'without the context the reference was rebuilt');
lost = r0.failures(k).lost;
verifyTrue(testCase, any(strcmp(lost, 'session_in_a_dataset.session_reference')), strjoin(lost, ', '));
verifyTrue(testCase, any(strcmp(lost, 'session_in_a_dataset.session_creator_input1')), strjoin(lost, ', '));
% a context naming another session rebuilds nothing for this one
other = writerSession('sd_B', 'sess_B', '2021-05-06');
r1 = did2.convert.roundtrip.wholeBatch({m}, out, 'SessionContext', {jsonencode(other)});
verifyTrue(testCase, any(strcmp({r1.failures.source_id}, 'sid_A')), ...
    'a context session of another id rebuilt the reference');
end

function testAContextWithoutTheSessionStillCarries(testCase)
% the context holds another session, not the membership's: it cannot be
% compared, so it is carried under carry-069 as before; nothing is counted
% as resolved in another shard
other = writerSession('sd_B', 'sess_B', '2021-05-01');
m = writerMembership('sid_A', 'ds_1', 'sess_A', '2021-04-01', 0, '');
out = did2.convert.v1_to_v2({m}, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'SessionContext', {jsonencode(other)}, 'CheckReferences', true);
emitted = docWithId(out, 'sid_A');
assertNotEmpty(testCase, emitted);
verifyEqual(testCase, char(emitted.get('document_class.schema_version')), 'did_v1');
notes = strjoin(out.summary.migration_notes.carried_as_v1.distinct_details, ' | ');
verifyTrue(testCase, contains(notes, '[carry-069]'), notes);
verifyEqual(testCase, out.session_context.session_ids, {'sess_B'});
verifyEqual(testCase, out.references.context_resolved_count, 0);
verifyEqual(testCase, out.references.orphan_count, 0);
end

function testAContextSessionInTheBatchIsNotContext(testCase)
% a whole-dataset run (NDI's ndi.migrate.local passes no context) and a
% context that repeats a batch session: no id is context, nothing is counted
s = writerSession('sd_A', 'sess_A', '2021-04-01');
m = writerMembership('sid_A', 'ds_1', 'sess_A', '2021-04-01', 0, '');
out = did2.convert.v1_to_v2({s, m}, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'CheckReferences', true);
verifyEqual(testCase, out.session_context.documents, 0);
verifyEmpty(testCase, out.session_context.session_ids);
verifyEqual(testCase, out.references.context_resolved_count, 0);
out = did2.convert.v1_to_v2({s, m}, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'SessionContext', {jsonencode(s)}, 'CheckReferences', true);
verifyEmpty(testCase, out.session_context.session_ids);
verifyEqual(testCase, out.references.context_resolved_count, 0);
verifyEqual(testCase, out.references.orphan_count, 0);
end

function testALinkedMembershipConvertsAndRoundTrips(testCase)
% INVERTED 2026-10-29 from the 'linked (its reference has no home)' case of
% testMembershipsTheMigratorCannotPlaceAreCarried. [linked session reference
% follows the ingested rule] (Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): a linked session's reference is dropped
% when it equals the session entity's local_identifier, as an ingested one's;
% its opener and path are the method's parameters ([session opener inputs])
s = writerSession('sd_A', 'sess_A', '2021-04-01');
m = writerMembership('sid_L', 'ds_1', 'sess_A', '2021-04-01', 1, '/data/2021-04-01');
out = runRaw({s, m});
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'both converted');
docs = membershipDocs(out, 'sess_A');
verifyEqual(testCase, numel(docs), 3, 'dataset entity, relation, session entity');
r = did2.convert.roundtrip.check(m, docs);
verifyFalse(testCase, r.carried);
verifyRoundTrip(testCase, r, 'linked membership', findingsFor('membership'));
verifyTrue(testCase, any(strcmp('session_in_a_dataset.session_creator_input1', r.restated)), ...
    'the reference copy in input1 is restated');
verifyTrue(testCase, any(strcmp('session_in_a_dataset.session_creator_input3', r.restated)), ...
    'the id copy in input3 is restated');
end

function testAMembershipWithOrWithoutASoftwareClassRebuildsItsOpener(testCase)
% [session membership stores no software class] (Jess Haley, 2026-12-16,
% did-schema did_v2_go_forward_class_audit.md): the migrator writes no
% "software class" (EMPTY:0000401) on the membership, and the round trip
% rebuilds `session_creator` as ndi.session.dir, the one opener that converts
% (carry-119 carries any other). A relation written before the line holds the
% parameter; the round trip still reads it. Linked and ingested.
cases = {1, '/data/2021-04-01'; 0, ''};
for c = 1:size(cases, 1)
    linked = cases{c, 1};
    s = writerSession('sd_A', 'sess_A', '2021-04-01');
    m = writerMembership('sid_M', 'ds_1', 'sess_A', '2021-04-01', linked, cases{c, 2});
    out = runRaw({s, m});
    docs = membershipDocs(out, 'sess_A');
    bodies = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
    isRel = cellfun(@(b) strcmp(char(b.document_class.class_name), 'directed_relation'), bodies);
    assertEqual(testCase, nnz(isRel), 1);
    rel = bodies{isRel};
    [nested, mth] = relationMethod(rel);
    names = cellfun(@(p) char(p.variable.node), asCellOf(mth.parameters), 'UniformOutput', false);
    verifyFalse(testCase, any(strcmp(names, 'EMPTY:0000401')), ...
        sprintf('is_linked %d: the migrator wrote a "software class"', linked));
    v1 = did2.convert.roundtrip.session_in_a_dataset(bodies);
    verifyEqual(testCase, v1.session_in_a_dataset.session_creator, 'ndi.session.dir', ...
        sprintf('is_linked %d: written today', linked));
    % the same relation as the migrator wrote it before the line
    sc = did2.build.parameter(did2.convert.registeredTerm('EMPTY:0000401', 'software class'), ...
        'Text', 'ndi.session.dir');
    mth.parameters = [{sc}, asCellOf(mth.parameters)];
    if nested
        rel.relation.method = mth;
    else
        rel.method = mth;
    end
    bodies{isRel} = rel;
    [v1old, spec] = did2.convert.roundtrip.session_in_a_dataset(bodies);
    verifyEqual(testCase, v1old.session_in_a_dataset.session_creator, 'ndi.session.dir', ...
        sprintf('is_linked %d: written before the line', linked));
    verifyEqual(testCase, v1old.session_in_a_dataset.session_creator_input2, cases{c, 2});
    verifyEmpty(testCase, spec.unplaced, strjoin(spec.unplaced, '; '));
end
end

function [nested, mth] = relationMethod(rel)
% the relation's method {term, parameters}, nested (`relation` block) or flat
nested = isfield(rel, 'relation') && isstruct(rel.relation) && isfield(rel.relation, 'method');
if nested
    mth = rel.relation.method;
else
    mth = rel.method;
end
if ~isfield(mth, 'parameters')
    mth.parameters = {};
end
end

function c = asCellOf(v)
if iscell(v)
    c = reshape(v, 1, []);
elseif isstruct(v)
    c = num2cell(reshape(v, 1, []));
else
    c = {};
end
end

function testMembershipsTheMigratorCannotPlaceAreCarried(testCase)
% The 'linked (its reference has no home)' case is INVERTED 2026-10-29 into
% testALinkedMembershipConvertsAndRoundTrips. A linked reference that differs
% is carry-074 ([linked session reference follows the ingested rule]); an
% opener other than ndi.session.dir is carry-119 and a non-empty input 4..6 is
% carry-075 ([session opener inputs]; Jess Haley, 2026-10-27); an unstated
% opener is carry-119 and a linked session not in the batch carry-069 (Jess
% Haley, 2026-10-29)
s = writerSession('sd_A', 'sess_A', '2021-04-01');
other = writerMembership('sid_O', 'ds_1', 'sess_A', '2021-04-01', 0, '');
other.session_in_a_dataset.session_creator = 'ndi.session.other';
otherL = writerMembership('sid_OL', 'ds_1', 'sess_A', '2021-04-01', 1, '/data/x');
otherL.session_in_a_dataset.session_creator = 'ndi.session.other';
later = writerMembership('sid_I', 'ds_1', 'sess_A', '2021-04-01', 0, '');
later.session_in_a_dataset.session_creator_input4 = 'an extra argument';
laterL = writerMembership('sid_IL', 'ds_1', 'sess_A', '2021-04-01', 1, '/data/x');
laterL.session_in_a_dataset.session_creator_input6 = '2021-04-01';
% [unstated session creator carried] (Jess Haley, 2026-10-29): no opener is
% carried under carry-119; a linked session not in the batch is carry-069
% ([linked session not in the batch], Jess Haley, 2026-10-29)
noneI = writerMembership('sid_NI', 'ds_1', 'sess_A', '2021-04-01', 0, '');
noneI.session_in_a_dataset.session_creator = '';
noneL = writerMembership('sid_NL', 'ds_1', 'sess_A', '2021-04-01', 1, '/data/x');
noneL.session_in_a_dataset.session_creator = '';
cases = { ...
    'linked reference differs', {s, writerMembership('sid_L', 'ds_1', 'sess_A', ...
        'other', 1, '/data/2021-04-01')}, '[carry-074]'; ...
    'linked session not in the batch', {writerMembership('sid_LN', 'ds_1', 'sess_A', ...
        '2021-04-01', 1, '/data/2021-04-01')}, '[carry-069] session_reference of a linked session'; ...
    'reference differs', {s, writerMembership('sid_D', 'ds_1', 'sess_A', 'other', 0, '')}, ...
        '[carry-060]'; ...
    'session not in the batch', {writerMembership('sid_N', 'ds_1', 'sess_A', '2021-04-01', 0, '')}, ...
        '[carry-069]'; ...
    'is_linked empty', {s, writerMembership('sid_E', 'ds_1', 'sess_A', '2021-04-01', [], '')}, ...
        '[carry-066]'; ...
    'another opener (ingested)', {s, other}, '[carry-119]'; ...
    'another opener (linked)', {s, otherL}, '[carry-119]'; ...
    'no opener (ingested)', {s, noneI}, '[carry-119] session_creator not stated'; ...
    'no opener (linked)', {s, noneL}, '[carry-119] session_creator not stated'; ...
    'input 4 not empty (ingested)', {s, later}, '[carry-075]'; ...
    'input 6 not empty (linked)', {s, laterL}, '[carry-075]'};
for k = 1:size(cases, 1)
    [label, batch, cite] = cases{k, :};
    m = batch{end};
    out = runRaw(batch);
    verifyEmpty(testCase, out.quarantine, label);
    emitted = docWithId(out, m.base.id);
    assertNotEmpty(testCase, emitted, [label ': the membership was not carried under its id']);
    verifyEqual(testCase, char(emitted.get('document_class.schema_version')), 'did_v1', label);
    r = did2.convert.roundtrip.check(m, {emitted});
    verifyTrue(testCase, r.carried, label);
    verifyRoundTrip(testCase, r, label, {});
    notes = strjoin(out.summary.migration_notes.carried_as_v1.distinct_details, ' | ');
    verifyTrue(testCase, contains(notes, cite), sprintf('%s: %s', label, notes));
end
end

function testAnUnreadMembershipFieldIsCarried(testCase)
s = writerSession('sd_A', 'sess_A', '2021-04-01');
m = writerMembership('sid_X', 'ds_1', 'sess_A', '2021-04-01', 0, '');
m.session_in_a_dataset.session_path = '/somewhere';
m = jsondecode(jsonencode(m));
out = runRaw({s, m});
emitted = docWithId(out, 'sid_X');
assertNotEmpty(testCase, emitted);
verifyEqual(testCase, char(emitted.get('document_class.schema_version')), 'did_v1');
notes = strjoin(out.summary.migration_notes.carried_as_v1.distinct_details, ' | ');
verifyTrue(testCase, contains(notes, 'session_in_a_dataset.session_path'), notes);
verifyTrue(testCase, contains(notes, '[carry-100] '), notes);
end

% ===================== dataset_remote ===================================

function testWriterRemoteRecordsConvertAndRoundTrip(testCase)
v1 = writerRemote('dr_1', 'ds_1');
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'converted');
verifyEqual(testCase, numel(out.migrated), 3, 'dataset, organization, hosted_by');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried);
verifyRoundTrip(testCase, r, 'remote record', findingsFor('remote'));
accounted = [r.matched, r.not_set];
for p = {'base.session_id', 'base.datestamp', 'dataset_remote.dataset_id', ...
        'dataset_remote.organization_id'}
    verifyTrue(testCase, any(strcmp(p{1}, accounted)), sprintf('%s is not accounted for', p{1}));
end
end

% ===================== metadata_editor ==================================

function testWriterFormsConvertAndRoundTrip(testCase)
% 'two affiliations': AuthorData.addAffiliation grows `affiliation` into a
% struct array; each gets its own affiliated_with relation and the round trip
% rebuilds both, in order (Decided by Jess Haley, 2026-10-27 [one affiliation
% relation each], did-schema V_eta_go_forward_class_audit.md).
two = fullForm();
two.Author.affiliation = struct('memberOf', {struct('fullName', 'Brandeis University'), ...
    struct('fullName', 'Waltham Data Science')});
cases = {'Soph form', writerEditor('me_S', 'ds_S', sophForm()); ...
    'full form', writerEditor('me_F', 'ds_F', fullForm()); ...
    'two affiliations', writerEditor('me_A', 'ds_A', two)};
for k = 1:size(cases, 1)
    [label, v1] = cases{k, :};
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    verifyEmpty(testCase, out.passthrough, [label ': converted']);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyFalse(testCase, r.carried, label);
    verifyRoundTrip(testCase, r, label, findingsFor('form'));
end
end

function testAnUnreadFormFieldIsCarried(testCase)
% the editor writes `Comments` and each author's `authorRole`; the migrator
% reads neither, so before the switch they were dropped without a word
f = fullForm();
f.Comments = 'collected in 2021';
g = fullForm();
g.Author.authorRole = 'first author';
cases = {'metadata_structure.Comments', f; 'Author(1).authorRole', g};
for k = 1:size(cases, 1)
    [what, form] = cases{k, :};
    v1 = writerEditor('me_U', 'ds_U', form);
    out = runRaw(v1);
    verifyCarriedUntouched(testCase, out, v1, what);
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, contains(d, strrep(what, 'metadata_structure.', '')), d);
    verifyTrue(testCase, startsWith(d, '[carry-100] '), d);
end
end

function testAnEditorsIdAndDatestampAreAnAcceptedLoss(testCase)
% Decided by Jess Haley, 2026-11-19 [metadata editor id and datestamp not
% kept] (did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#505):
% Soph's one form (412693752585535d_c0c777d75cd29e4c, Soph run 44511300128:
% 100,110 of 100,111 clean) in its batch: the dataset's own session (its
% reference becomes the dataset entity's local_identifier) and the dataset's
% remote record (its ndicloud: global_identifier, and the richer entity, so
% the entity's datestamp is the record's). The form's own id and datestamp are
% listed as the accepted loss, and the shared entity's identifiers are the
% rest of the batch's, so the form round trips clean.
[bodies, out] = editorBatch('me_W', 'ds_W', 'haley_ref');
r = did2.convert.roundtrip.wholeBatch(bodies, out);
verifyFalse(testCase, any(strcmp({r.failures.source_id}, 'me_W')), describeFailure(r, 'me_W'));
verifyEqual(testCase, r.ids_accepted_lost_by_class.metadata_editor, 1);
mine = r.accepted_losses(strcmp({r.accepted_losses.source_id}, 'me_W'));
verifyNotEmpty(testCase, mine);
verifyTrue(testCase, all(strcmp({mine.name}, 'metadata editor id and datestamp')));
verifyTrue(testCase, any(strcmp({mine.path}, '(the v1 id)')), 'the id, after the id check');
verifyTrue(testCase, any(strcmp({mine.path}, 'base.datestamp')), ...
    'the datestamp, rebuilt as the remote record''s');
verifyEqual(testCase, r.accepted_losses_by_name.metadataEditorIdAndDatestamp, numel(mine));
end

function testAnEditorIdADocumentNamesIsLost(testCase)
% CONTROL: the id check first ([v1 session document id not kept]'s rule): a
% v1 document that names the form's id (here the session's reference) is
% reported, and the id is lost, not accepted
[bodies, out] = editorBatch('me_R', 'ds_R', 'me_R');
r = did2.convert.roundtrip.wholeBatch(bodies, out);
verifyGreaterThanOrEqual(testCase, double(r.accepted_id_check.ids_referenced), 1);
verifyTrue(testCase, any(strcmp({r.accepted_id_check.referenced.id}, 'me_R')));
verifyFalse(testCase, isfield(r.ids_accepted_lost_by_class, 'metadata_editor'));
verifyTrue(testCase, any(strcmp(r.ids_lost_ids, 'me_R')));
end

function testTheSharedDatasetIdentifiersAreReadFromTheBatch(testCase)
% [metadata editor id and datestamp not kept]: the inverse reads the dataset
% entity's global_identifier and local_identifier from the rest of the batch
% (with the whole-batch index), as the dataset_remote inverse does. CONTROL:
% compared alone (no index), they are still unplaced.
[~, out] = editorBatch('me_C', 'ds_C', 'haley_ref');
docs = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
v1 = writerEditor('me_C', 'ds_C', sophForm());
mine = {};
for k = 1:numel(docs)
    if ~isempty(did2.document.blockOf(docs{k}, 'entity')) && strcmp(char(did2.document.idOf(docs{k})), 'ds_C')
        mine{end+1} = docs{k}; %#ok<AGROW>
    elseif isempty(did2.document.blockOf(docs{k}, 'entity')) && ~isempty(did2.document.blockOf(docs{k}, 'statement')) ...
            && any(strcmp(entityIds(docs{k}), 'ds_C'))
        mine{end+1} = docs{k}; %#ok<AGROW>
    end
end
alone = did2.convert.roundtrip.check(v1, mine);
verifyTrue(testCase, any(contains(alone.unplaced, 'global_identifier')), ...
    strjoin(alone.unplaced, '; '));
verifyTrue(testCase, any(contains(alone.unplaced, 'local_identifier')), ...
    strjoin(alone.unplaced, '; '));
withCtx = did2.convert.roundtrip.check(v1, mine, struct('docs', {docs}));
verifyEmpty(testCase, withCtx.unplaced, strjoin(withCtx.unplaced, '; '));
end

function [bodies, out] = editorBatch(editorId, datasetId, sessionReference)
% Soph's shape: a form, the dataset's own session, the dataset's remote
% record; the form's datestamp differs from the record's
e = writerEditor(editorId, datasetId, sophForm());
e.base.datestamp = '2025-09-25T17:57:03.018Z';
% the other two ids do not contain the form's (the id check matches text)
s = writerSession(['ss' editorId(3:end)], datasetId, sessionReference);
dr = writerRemote(['dr' editorId(3:end)], datasetId);
bodies = {e, s, dr};
out = did2.convert.v1_to_v2(bodies, 'Validate', false, 'TargetVersion', 'did_v2');
out = did2.convert.resolveDatasetEntities(out, 'Validate', false, 'TargetVersion', 'did_v2');
end

function ids = entityIds(b)
% the ids b's entity_id edge names (either edge spelling, as the inverse reads it)
deps = did2.convert.v1read.readDependsOn(b, 'Name', '^entity_id$');
ids = arrayfun(@(d) char(d.document_id), deps, 'UniformOutput', false);
end

function s = describeFailure(r, id)
k = find(strcmp({r.failures.source_id}, id), 1);
s = '';
if isempty(k); return; end
f = r.failures(k);
s = sprintf('lost: %s; invented: %s; unplaced: %s', strjoin(f.lost, ', '), ...
    strjoin(f.invented, ', '), strjoin(f.unplaced, '; '));
end

% ===================== stimulus_presentation =============================

function testWriterPresentationsAreCarriedUntouched(testCase)
cases = {'parameters', writerPresentation('sp_1'); ...
    'no stimulus parameters', writerPresentation('sp_2', false)};
for k = 1:size(cases, 1)
    [label, v1] = cases{k, :};
    for path = {'raw'}
        out = runRaw(v1);
        verifyEmpty(testCase, out.quarantine, [label ', ' path{1}]);
        verifyEqual(testCase, numel(out.passthrough), 1, [label ', ' path{1} ': carried']);
        verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), ...
            'did_v1', [label ', ' path{1}]);
        d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
        verifyTrue(testCase, startsWith(d, '[carry-045] '), d);
    end
    out = runRaw(v1);
    verifyCarriedUntouched(testCase, out, v1, label);
end
end

function testTheInventedPresentationEdgeStillQuarantines(testCase)
v1 = writerPresentation('sp_3');
v1.depends_on = [v1.depends_on; struct('name', 'element_id', 'value', '')];
v1 = jsondecode(jsonencode(v1));
out = runRaw(v1);
verifyEqual(testCase, numel(out.quarantine), 1);
verifyEqual(testCase, out.quarantine(1).identifier, 'did2:convert:stimulusPresentationInventedEdge');
end

% ===================== the switch changes no outcome ======================

function testWriterShapesValidate(testCase)
% everything converted above is a valid v2 document (the tests above run with
% Validate false)
s = writerSession('sd_A', 'sess_A', '2021-04-01');
batch = {s, writerMembership('sid_A', 'ds_1', 'sess_A', '2021-04-01', 0, ''), ...
    writerSession('sd_B', 'sess_B', '2021-04-02'), ...
    writerMembership('sid_B', 'ds_1', 'sess_B', '2021-04-02', 1, '/data/2021-04-02'), ...
    writerRemote('dr_1', 'ds_1'), writerEditor('me_S', 'ds_S', sophForm()), ...
    writerEditor('me_F', 'ds_F', fullForm()), writerPresentation('sp_1')};
out = did2.convert.v1_to_v2(batch, 'Validate', true, 'TargetVersion', 'did_v2');
reasons = '';
for k = 1:numel(out.quarantine)
    reasons = [reasons sprintf('%s: %s; ', out.quarantine(k).class_name, ...
        out.quarantine(k).reason)]; %#ok<AGROW>
end
verifyEmpty(testCase, out.quarantine, reasons);
end

function testABaseNameIsTheEntityName(testCase)
% [v1 name is the entity name] (Jess Haley, 2026-10-27): a non-empty base.name
% on a session or a remote dataset record is the entity's name, rebuilt from
% it; every writer leaves it '' (the tests above), which writes nothing
s = writerSession('sd_N', 'sess_N', '2021-04-02');
s.base.name = 'day two';
d = writerRemote('dr_N', 'ds_N');
d.base.name = 'the cloud copy';
cases = {'session', s, 'sess_N', findingsFor('session'); ...
    'dataset_remote', d, 'ds_N', findingsFor('remote')};
for k = 1:size(cases, 1)
    [label, v1, entId, expectedLost] = cases{k, :};
    out = runRaw(v1);
    verifyEmpty(testCase, out.passthrough, [label ': carried']);
    ent = docWithId(out, entId);
    verifyNotEmpty(testCase, ent, label);
    verifyEqual(testCase, char(ent.get('name')), v1.base.name, label);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyRoundTrip(testCase, r, label, expectedLost);
    verifyTrue(testCase, any(strcmp('base.name', r.matched)), label);
end
end

% ===================== the round trip can fail ===========================

function testAChangedValueIsReportedLost(testCase)
v1 = writerRemote('dr_2', 'ds_2');
out = runRaw(v1);
v1b = v1;
v1b.dataset_remote.dataset_id = 'another';
r = did2.convert.roundtrip.check(v1b, out.migrated);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(strcmp('dataset_remote.dataset_id', {r.lost.path})));
s = writerSession('sd_C', 'sess_C', 'exp5');
outS = runRaw(s);
s.session.reference = 'exp6';
r = did2.convert.roundtrip.check(s, outS.migrated);
verifyTrue(testCase, any(strcmp('session.reference', {r.lost.path})));
end

function testAMissingOrExtraDocumentIsUnplaced(testCase)
v1 = writerRemote('dr_3', 'ds_3');
docs = runRaw(v1).migrated;
r = did2.convert.roundtrip.check(v1, docs(1:2));
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
s = writerSession('sd_E', 'sess_E', 'exp7');
r = did2.convert.roundtrip.check(s, [runRaw(s).migrated, docs(1)]);
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
p = writerPresentation('sp_5');
r = did2.convert.roundtrip.check(p, runRaw(s).migrated);
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
end

function testADatasetsOwnSessionRoundTripsThroughTheDatasetEntity(testCase)
% [dataset session reference] (Jess Haley, 2026-10-22): a session stored under
% the dataset's own id is dropped by resolveDatasetEntities and its reference
% becomes the dataset entity's local_identifier; the session inverse reads it
% there (Test code run 41350082866: JH's such session lost everything)
s = writerSession('sd_DS', 'ds_X', 'haley_2025');
dr = writerRemote('dr_X', 'ds_X');
out = did2.convert.v1_to_v2({s, dr}, 'Validate', false, 'TargetVersion', 'did_v2');
[out, rep] = did2.convert.resolveDatasetEntities(out, 'Validate', false, 'TargetVersion', 'did_v2');
assertEqual(testCase, rep.session_entities_dropped_dataset_id, 1, ...
    'premise: the session entity under the dataset id is dropped');
assertEqual(testCase, rep.dataset_local_identifier_from_session, 1, ...
    'premise: its reference moves to the dataset entity');
r = did2.convert.roundtrip.wholeBatch({s, dr}, out);
k = find(strcmp({r.failures.source_id}, 'sd_DS'));
lost = {};
if ~isempty(k); lost = r.failures(k).lost; end
verifyFalse(testCase, any(strcmp(lost, 'session.reference')), strjoin(lost, ', '));
verifyEmpty(testCase, setdiff(lost, findingsFor('session')), ...
    ['lost beyond the known findings: ' strjoin(lost, ', ')]);
end

function testADatasetsOwnSessionDateIsAnAcceptedLoss(testCase)
% [dataset storage session date dropped] (Jess Haley, 2026-11-03): the
% datestamp of a dataset's own session (when NDI first opened the dataset's
% storage) is not kept; the round trip lists it as an accepted loss, named and
% counted (JH: 2025-09-05 session vs 2025-09-09 dataset)
s = writerSession('sd_DT', 'ds_T', 'haley_2025');
s.base.datestamp = '2025-09-05T02:46:05.544Z';
dr = writerRemote('dr_T', 'ds_T');
out = did2.convert.v1_to_v2({s, dr}, 'Validate', false, 'TargetVersion', 'did_v2');
out = did2.convert.resolveDatasetEntities(out, 'Validate', false, 'TargetVersion', 'did_v2');
r = did2.convert.roundtrip.wholeBatch({s, dr}, out);
verifyTrue(testCase, isfield(r.accepted_losses_by_name, 'datasetStorageSessionDate'));
if isfield(r.accepted_losses_by_name, 'datasetStorageSessionDate')
    verifyEqual(testCase, r.accepted_losses_by_name.datasetStorageSessionDate, 1);
end
k = find(strcmp({r.failures.source_id}, 'sd_DT'));
lost = {};
if ~isempty(k); lost = r.failures(k).lost; end
verifyFalse(testCase, any(strcmp(lost, 'base.datestamp')), strjoin(lost, ', '));
end

% ===================== known findings ===================================

function f = knownFindings()
% {fixture, path, why}. On the session_id EDGE shape (did-schema main) the
% session entity takes the session id as its base.id; the field shape keeps
% the document's own id.
% 'membership' base.id is no longer a finding: the relation takes the v1
% record's id ([every v1 id survives], Jess Haley, 2026-10-27)
f = { ...
    'remote', 'base.id', 'the v1 record''s own id is kept nowhere (a question)'; ...
    'form', 'base.id', 'the v1 form''s own id is kept nowhere (a question)'};
if did2.schema.cache.shared().sessionIdIsEdge() || did2.schema.cache.shared().sessionIsStated()
    % (the session entity is re-id'd on a schema that states membership too:
    % did2.convert.migrators_j.session)
    f(end+1, :) = {'session', 'base.id', ['the session entity takes the session id ' ...
        '(V_eta_relation_inheritance_plan item 4); the document''s own id is kept ' ...
        'nowhere (a question)']};
end
end

function paths = findingsFor(fixture)
f = knownFindings();
paths = reshape(sort(f(strcmp(f(:, 1), fixture), 2)), 1, []);
end

% ===================== helpers =========================================

function out = runRaw(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function verifyRoundTrip(testCase, r, label, expectedLost)
verifyGreaterThan(testCase, r.fields_inspected, 0, [label ': inspected nothing']);
lost = reshape(sort({r.lost.path}), 1, []);
verifyEqual(testCase, lost, reshape(sort(expectedLost), 1, []), ...
    sprintf('%s: lost paths are not the listed findings; lost: %s', label, describeLost(r)));
verifyEmpty(testCase, r.invented, sprintf('%s: invented: %s', label, strjoin(r.invented, ', ')));
verifyEmpty(testCase, r.unplaced, sprintf('%s: unplaced: %s', label, strjoin(r.unplaced, '; ')));
end

function verifyCarriedUntouched(testCase, out, v1, label)
verifyEmpty(testCase, out.quarantine, label);
assertEqual(testCase, numel(out.migrated), 1, [label ': one document']);
verifyEqual(testCase, numel(out.passthrough), 1, [label ': carried']);
emitted = out.migrated{1}.toStruct();
verifyEqual(testCase, char(emitted.document_class.schema_version), 'did_v1', label);
emitted.document_class = rmfield(emitted.document_class, 'schema_version');
verifyTrue(testCase, isequaln(emitted, v1), [label ': the carry is not the v1 source']);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried, label);
verifyRoundTrip(testCase, r, label, {});
end

function s = describeLost(r)
parts = cell(1, numel(r.lost));
for k = 1:numel(r.lost)
    parts{k} = sprintf('%s (v1 %s, rebuilt %s)', r.lost(k).path, ...
        show(r.lost(k).v1), show(r.lost(k).rebuilt));
end
s = strjoin(parts, '; ');
if isempty(s); s = '(none)'; end
end

function s = show(v)
try
    s = jsonencode(v);
catch
    s = class(v);
end
end

function doc = docWithId(out, id)
doc = [];
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), id)
        doc = out.migrated{k};
        return;
    end
end
end

function docs = membershipDocs(out, sessionId)
% the dataset entity, the membership relation and the member session's entity
docs = {};
for k = 1:numel(out.migrated)
    d = out.migrated{k};
    s = d.toStruct();
    if strcmp(d.className(), 'directed_relation') || ...
            (strcmp(d.className(), 'entity') && ...
            (strcmp(char(did2.document.idOf(s)), sessionId) || ...
            strcmp(did2.build.vocabularyHandle('entity_type', did2.document.entityTypeOf(s)), 'dataset')))
        docs{end+1} = d; %#ok<AGROW>
    end
end
end

% ===================== fixtures, from the WRITERS =========================

function tpl = loadTemplate(name)
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', [name '.json']);
tpl = jsondecode(fileread(f));
end

function b = writerBase(id, sessionId)
tpl = loadTemplate('base');
b = tpl.base;
b.id = id;
b.session_id = sessionId;
b.datestamp = '2026-05-15T18:57:10.582Z';
end

function v1 = writerSession(docId, sessionId, reference)
% +session/dir.m: ndi.document('session','session.reference',ref) +
% newdocument() (base.id new, base.session_id the session's own id)
tpl = loadTemplate('session');
v1 = struct();
v1.base = writerBase(docId, sessionId);
v1.depends_on = [];
v1.document_class = tpl.document_class;
v1.session = struct('reference', reference);
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerMembership(docId, datasetId, sessionId, reference, isLinked, path)
% +ndi/dataset.m add_linked_session / add_ingested_session +
% addSessionInfoToDataset: the session_info struct, creator_args() of an
% ndi.session.dir ({reference, path, id}); input2 '' for an ingested session
tpl = loadTemplate('session_in_a_dataset');
v1 = struct();
v1.base = writerBase(docId, datasetId);
v1.depends_on = [];
v1.document_class = tpl.document_class;
v1.session_in_a_dataset = struct('session_id', sessionId, ...
    'session_reference', reference, 'is_linked', isLinked, ...
    'session_creator', 'ndi.session.dir', 'session_creator_input1', reference, ...
    'session_creator_input2', path, 'session_creator_input3', sessionId, ...
    'session_creator_input4', '', 'session_creator_input5', '', ...
    'session_creator_input6', '');
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerRemote(docId, datasetId)
% +cloud/+internal/createRemoteDatasetDoc.m: the cloud dataset's id and its
% organization's id (as on all 4 corpus records); no depends_on
tpl = loadTemplate('dataset_remote');
v1 = struct();
v1.base = writerBase(docId, datasetId);
v1.dataset_remote = struct('dataset_id', '67f723d574f5f79c6062389d', ...
    'organization_id', '649b1b1bea20f31db68d4f9f');
v1.document_class = tpl.document_class;
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerEditor(docId, datasetId, form)
% +metadata_ds_core/saveEditor2Doc.m: ndi.document('metadata_editor',
% 'base.id', new, 'base.session_id', D.id(), 'metadata_editor.metadata_structure',
% convertDatasetInfoToDocument(datasetInfo))
tpl = loadTemplate('metadata_editor');
v1 = struct();
v1.base = writerBase(docId, datasetId);
v1.document_class = tpl.document_class;
v1.metadata_editor = struct('metadata_structure', form);
v1 = jsondecode(jsonencode(v1));
end

function f = sophForm()
% the one corpus form (Soph)
f = struct('VersionIdentifier', 'This is the first version of the dataset', ...
    'License', 'CC-BY-4.0', 'DataType', 'derivedData');
end

function f = fullForm()
% the editor's fields as convertDatasetInfoToDocument writes them (char
% values; one author as AuthorData.getDefaultAuthorItem shapes it)
f = struct();
f.DatasetFullName = 'Recordings of visual cortex';
f.DatasetShortName = 'V1 recordings';
f.Description = 'Single units recorded in V1.';
f.ReleaseDate = '2025-06-02';
f.License = 'CC-BY-4.0';
f.VersionIdentifier = '1.0';
f.ExperimentalApproach = 'electrophysiology';
f.DataType = 'derivedData';
f.Author = struct('affiliation', struct('memberOf', struct('fullName', 'Brandeis University')), ...
    'contactInformation', struct('email', 'author at example.org'), ...
    'digitalIdentifier', struct('identifier', 'https://orcid.org/0000-0002-1825-0097'), ...
    'familyName', 'Carberry', 'givenName', 'Josiah', 'authorRole', '');
f.Funding = struct('funder', 'National Eye Institute', 'awardTitle', 'Visual cortex', ...
    'awardNumber', 'EY022122');
end

function v1 = writerPresentation(id, withParameters)
% +app/+stimulus/decoder.m: the presentation block (presentation_time now in
% presentation_time.bin), epochid, the stimulus_element_id edge, and the
% `app` block newdocument() adds
if nargin < 2; withParameters = true; end
tpl = loadTemplate('stimulus_presentation');
app = loadTemplate('app');
v1 = struct();
v1.app = app.app;
v1.app.name = 'ndi_app_stimulus_decoder';
v1.app.version = '9a7b6c5';
v1.app.url = 'https://github.com/VH-Lab/NDI-matlab';
v1.app.os = 'MACI64';
v1.app.os_version = '14.6.1';
v1.app.interpreter = 'MATLAB';
v1.app.interpreter_version = '24.2';
v1.base = writerBase(id, 'sess_1');
v1.depends_on = struct('name', 'stimulus_element_id', 'value', 'stim_el_1');
v1.document_class = tpl.document_class;
v1.epochid = struct('epochid', 't00001');
v1.files = struct('file_list', {{'presentation_time.bin'}}, 'file_info', struct( ...
    'name', 'presentation_time.bin', 'locations', struct('delete_original', 0, ...
    'uid', '4126936f64faca84_c0d3f57ec1fd3843', ...
    'location', 'ndic://68839b1fbf243809c0800a01/4126936f64faca84_c0d3f57ec1fd3843', ...
    'parameters', '', 'location_type', 'ndicloud', 'ingest', 0)));
if withParameters
    stimuli = struct('parameters', {struct('angle', 0, 'sFrequency', 0.05, 'isblank', 0), ...
        struct('angle', 90, 'sFrequency', 0.05, 'isblank', 0), struct('isblank', 1)});
else
    stimuli = struct('parameters', {struct(), struct()});
end
v1.stimulus_presentation = struct('presentation_order', [1; 2; 3; 1; 2; 3], ...
    'stimuli', stimuli);
v1 = jsondecode(jsonencode(v1));
end
