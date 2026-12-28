function tests = testWalkedSessionCensus
% testWalkedSessionCensus - did2.database.walkedSessionCensus's orphan check
%   and its split of the entities in no session (no database, no schema).
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-10 [dataset-level documents have no session membership]:
%   "any other v2 document with no session membership is reported as an
%   orphan by the integrity check"; 2026-12-11 [relations place by link and
%   by containment]. A session another shard holds (the session context of a
%   sharded run) places what it would place in the full run, as
%   VH-Lab/DID-matlab#699 counts an edge to one as resolved in another shard.
%   2026-12-19 [session orphans fail the corpus run]: every orphan fails the
%   run except the two kinds [orphan report unchanged] keeps listing; [an
%   unlabelled unit is in its probe's sessions] (VH-Lab/DID-matlab#706).

tests = functiontests(localfunctions);
end

function testTheOrphanCheckRunsOverTheBatch(testCase)
r = census({});
verifyTrue(testCase, r.measured);
so = r.session_orphans;
verifyTrue(testCase, so.measured);
verifyEqual(testCase, so.documents, 16, 'the denominator: every migrated document');
verifyEqual(testCase, so.checked, 16);
verifyEqual(testCase, so.with_membership, 6, 'S1, P, Pp, PL, Pl, Yn');
verifyEqual(testCase, so.session_less, 2, 'the dataset and the software');
verifyEqual(testCase, so.orphans, 8);
verifyEqual(testCase, sort(so.orphan_ids), sort({'N', 'U1', 'U2', 'Ul', 'Y', 'X', 'Xp', 'RM'}));
verifyEqual(testCase, so.checked, so.with_membership + so.session_less + so.orphans, ...
    'every checked document is counted once');
by = containers.Map(so.orphans_by_kind(:, 1), so.orphans_by_kind(:, 2));
verifyEqual(testCase, by('directed_relation'), 3);
verifyEqual(testCase, by('entity: material'), 3, 'U1, U2, Y');
verifyEqual(testCase, so.context_sessions, 0);
verifyEqual(testCase, so.with_membership_only_in_another_shard, 0);
end

function testTheEntitiesInNoSessionAreSplitByKindAndReason(testCase)
r = census({});
verifyEqual(testCase, r.entities, 10);
verifyEqual(testCase, r.not_walked_entities, 7);
np = r.not_placed;
verifyEqual(testCase, np.session_less, 2);
verifyEqual(testCase, np.other, 5);
verifyEqual(testCase, np.session_less + np.other, r.not_walked_entities, ...
    'the split adds up to the census line');
verifyEqual(testCase, sort(np.other_ids), sort({'N', 'U1', 'U2', 'Y', 'X'}));
got = cellfun(@(t, w, c) sprintf('%s|%s|%d', t, w, c), np.by_type_and_reason(:, 1), ...
    np.by_type_and_reason(:, 2), np.by_type_and_reason(:, 3), 'UniformOutput', false);
want = { ...
    'Data Set|dataset kind|1', ...
    'software|session-less kind|1', ...
    'device|no relation|1', ...
    'material|relations only to unplaced ends|2', ...
    'organism|relations only to unplaced ends|1', ...
    'material|relations that do not place it|1'};
verifyEqual(testCase, sort(got(:)), sort(want(:)));
end

function testASessionInAnotherShardPlacesWhatItWouldPlace(testCase)
% X participates in SB, and RM says SB is part of the dataset; SB is in
% another shard. Given as context, X, Xp and RM are in SB, not orphans
r = census({'SB'});
so = r.session_orphans;
verifyEqual(testCase, so.documents, 16, 'a context session is not a document of the batch');
verifyEqual(testCase, so.context_sessions, 1);
verifyEqual(testCase, so.with_membership, 9);
verifyEqual(testCase, so.with_membership_only_in_another_shard, 3, 'X, Xp, RM');
verifyEqual(testCase, so.orphans, 5);
verifyFalse(testCase, any(ismember(so.orphan_ids, {'X', 'Xp', 'RM', 'SB'})));
verifyEqual(testCase, r.entities, 10, 'the context session is not counted as an entity');
verifyEqual(testCase, r.not_walked_entities, 6);
verifyEqual(testCase, r.not_placed.other, 4);
end

function testNotStatedIsNotMeasured(testCase)
r = did2.database.walkedSessionCensus(docs(), {}, [], [], 'Stated', false, ...
    'Passes', containers.Map({'RO:0002350'}, {'distributive'}), 'Placement', placement());
verifyFalse(testCase, r.measured);
verifyFalse(testCase, r.session_orphans.measured);
verifyEqual(testCase, r.session_orphans.documents, 16, 'the denominator, measured or not');
verifyTrue(testCase, isnan(r.session_orphans.orphans), 'not measured is never 0');
verifyTrue(testCase, isnan(r.not_placed.other));
end

function testNoSessionLessListIsNotMeasured(testCase)
k = did2.database.sessionLessKinds('');
r = did2.database.walkedSessionCensus(docs(), {}, [], [], 'Stated', true, ...
    'Passes', containers.Map({'RO:0002350'}, {'distributive'}), 'Placement', placement(), 'Kinds', k);
verifyFalse(testCase, r.session_orphans.measured);
verifyTrue(testCase, isnan(r.session_orphans.orphans));
verifyEqual(testCase, r.session_orphans.checked, 16);
end

function testAnOrphanFailsTheRunUnlessItIsAListedKind(testCase)
% fixture: 8 orphans, none of a listed kind, so all 8 fail
r = census({});
so = r.session_orphans;
verifyEqual(testCase, so.listed, 0);
verifyEqual(testCase, so.failing, 8);
verifyEqual(testCase, sort(so.failing_ids), sort(so.orphan_ids));
msg = did2.unittest.helpers.sessionOrphanFailure(so);
verifyNotEmpty(testCase, msg);
verifyTrue(testCase, contains(msg, '8 v2 document(s) in no session'));
% given the other shard's session, the 5 left still fail
verifyNotEmpty(testCase, did2.unittest.helpers.sessionOrphanFailure(census({'SB'}).session_orphans));
end

function testTheListedKindsAreListedNotFailing(testCase)
% [orphan report unchanged]: TD is framed by the dataset DS and OD names it
% (dataset-framed); TR is named only by the relation PLt (a time used only
% by relations); TU is named by nothing and fails
d = [docs(), {timeRef('TD', 'DS'), ...
    struct('id', 'OD', 'document_class', docClass('observation', {'interaction', 'statement'}), ...
        'depends_on', struct('name', {'time_reference_id'}, 'value', {'TD'})), ...
    timeRef('TR', ''), ...
    struct('id', 'PLt', 'document_class', docClass('directed_relation', {'relation'}), ...
        'relation', term('RO:0001025', 'located in'), 'depends_on', ...
        struct('name', {'child_id', 'parent_id', 'time_reference_id'}, 'value', {'U1', 'U2', 'TR'})), ...
    timeRef('TU', '')}];
r = did2.database.walkedSessionCensus(d, {}, [], [], 'Stated', true, ...
    'Passes', containers.Map({'RO:0002350'}, {'distributive'}), 'Placement', placement());
so = r.session_orphans;
verifyEqual(testCase, so.documents, 21);
for id = {'TD', 'OD', 'TR', 'TU', 'PLt'}
    verifyTrue(testCase, any(strcmp(so.orphan_ids, id{1})), [id{1} ' is an orphan']);
end
by = containers.Map(so.listed_by_reason(:, 1), so.listed_by_reason(:, 2));
verifyEqual(testCase, by('dataset-framed'), 2, 'TD and OD');
verifyEqual(testCase, by('time used only by relations'), 1, 'TR');
verifyEqual(testCase, so.listed, 3);
verifyEqual(testCase, so.failing, so.orphans - 3);
verifyFalse(testCase, any(ismember(so.failing_ids, {'TD', 'OD', 'TR'})));
verifyTrue(testCase, any(strcmp(so.failing_ids, 'TU')), 'a time nothing names fails');
end

function testNotMeasuredDoesNotFailAndIsNotZero(testCase)
r = did2.database.walkedSessionCensus(docs(), {}, [], [], 'Stated', false, ...
    'Passes', containers.Map({'RO:0002350'}, {'distributive'}), 'Placement', placement());
verifyTrue(testCase, isnan(r.session_orphans.failing));
verifyEmpty(testCase, did2.unittest.helpers.sessionOrphanFailure(r.session_orphans));
end

function testAnUnlabelledUnitIsInItsProbesSessions(testCase)
% [an unlabelled unit is in its probe's sessions] (Jess Haley, 2026-12-19):
% the probe D is in S1 (participates in); the group unit UG and the cell unit
% UC are derived from D and are placed in S1 (VIA unit_probe); a material MD
% derived from D, and a group GX derived from the cell UC, are not (only a
% sorted unit on its probe is placed this way)
pin = struct('node', 'RO:0000056', 'name', 'participates in');
df = term(did2.build.vocabulary('relation', 'derived_from'), 'derived from');
d = {entity('S1', 'NCIT:C67447', 'session'), ...
    entity('D', did2.build.vocabulary('entity_type', 'device'), 'device'), ...
    relation('Dp', 'D', 'S1', pin), ...
    entity('UG', did2.build.vocabulary('entity_type', 'group'), 'Group'), ...
    relation('UGd', 'UG', 'D', df), ...
    entity('UC', did2.build.vocabulary('entity_type', 'cell'), 'cell'), ...
    relation('UCd', 'UC', 'D', df), ...
    entity('MD', 'BFO:0000040', 'material'), ...
    relation('MDd', 'MD', 'D', df), ...
    entity('GX', did2.build.vocabulary('entity_type', 'group'), 'Group'), ...
    relation('GXd', 'GX', 'UC', df)};
r = did2.database.walkedSessionCensus(d, {}, [], [], 'Stated', true, ...
    'Passes', containers.Map({'RO:0002350'}, {'distributive'}), 'Placement', placement());
verifyEqual(testCase, r.unit_probe_walked, 2, 'UG and UC');
verifyEqual(testCase, r.walked, 2);
verifyEqual(testCase, sort(r.not_placed.other_ids), {'GX', 'MD'});
so = r.session_orphans;
verifyFalse(testCase, any(ismember(so.orphan_ids, {'UG', 'UC', 'UGd', 'UCd'})));
end

function testARelationBetweenDatasetLevelDocumentsIsDatasetLevel(testCase)
% [a relation between dataset-level documents is dataset-level] (Jess Haley,
% 2026-12-19): DSh, the dataset hosted_by the organization ORG, is
% session-less, not an orphan, and so is SWm (the software SW hosted by
% ORG). Pso, from the subject P (in S1) to ORG, takes S1 as before; Nor, from
% the unplaced device N to ORG, is still an orphan
d = [docs(), {entity('ORG', 'OBI:0000245', 'organization'), ...
    relation('DSh', 'DS', 'ORG', term('schema:provider', 'hosted by')), ...
    relation('SWm', 'SW', 'ORG', term('schema:provider', 'hosted by')), ...
    relation('Pso', 'P', 'ORG', term('schema:memberOf', 'member of org')), ...
    relation('Nor', 'N', 'ORG', term('schema:memberOf', 'member of org'))}];
place = placement();
place.sessionLess.type_nodes{end+1} = 'OBI:0000245';
r = did2.database.walkedSessionCensus(d, {}, [], [], 'Stated', true, ...
    'Passes', containers.Map({'RO:0002350'}, {'distributive'}), 'Placement', place);
so = r.session_orphans;
verifyEqual(testCase, so.documents, 21);
verifyEqual(testCase, so.session_less_relations, 2, 'DSh and SWm');
verifyEqual(testCase, so.session_less, 5, 'DS, SW, ORG, DSh, SWm');
verifyFalse(testCase, any(ismember(so.orphan_ids, {'DSh', 'SWm', 'Pso'})));
verifyTrue(testCase, any(strcmp(so.orphan_ids, 'Nor')), 'an end that should have a session');
verifyTrue(testCase, any(strcmp(so.failing_ids, 'Nor')));
verifyEqual(testCase, so.with_membership, 7, 'the fixture''s 6 and Pso');
verifyEqual(testCase, so.orphans, 9, 'the fixture''s 8 and Nor');
verifyEqual(testCase, so.checked, so.with_membership + so.session_less + so.orphans);
% RM names SB, which is not in the batch: not known to be dataset-level
verifyTrue(testCase, any(strcmp(so.orphan_ids, 'RM')));
end

function testTheCensusCountsARelationsFrame(testCase)
% [a relation carries its own time], [the epoch of a relation is its
% time's frame] (Jess Haley, 2026-12-27; did-schema#677, VH-Lab/DID-matlab#740):
% the epoch E1 is part of S1. Uf relates U1 and U2, which have no session,
% and its own inline time is framed by E1: it is in S1, not an orphan, as
% Ue, the same relation in the retiring shape (`epoch_id` E1), is. Ul, the
% fixture's U1 located in U2 with no time, is still an orphan. Pt, P
% located in PL with its own inline time on no frame, open-ended, is read
% as a timed relation: it cannot be compared, so it falls back to its ends'
% sessions (S1), and the derivation counts the fallback
memberOf = term('RO:0002350', 'member of');
inc = term(did2.build.vocabulary('relation', 'included_in'), 'isPartOf');
uf = struct('id', 'Uf', 'document_class', docClass('directed_relation', {'relation'}), ...
    'relation', memberOf, 'time_reference', struct('value', ...
        struct('start', struct('seconds', 1), 'end', struct('seconds', 2))), ...
    'depends_on', struct('name', {'child_id', 'parent_id', 'frame_id'}, ...
        'value', {'U1', 'U2', 'E1'}));
ue = struct('id', 'Ue', 'document_class', docClass('directed_relation', {'relation'}), ...
    'relation', memberOf, 'depends_on', struct('name', {'child_id', 'parent_id', 'epoch_id'}, ...
        'value', {'U1', 'U2', 'E1'}));
pt = struct('id', 'Pt', 'document_class', docClass('directed_relation', {'relation'}), ...
    'relation', term('RO:0001025', 'located in'), 'time_reference', struct('value', ...
        struct('start', struct('datetime', '2024-01-02T10:30:00Z'))), ...
    'depends_on', struct('name', {'child_id', 'parent_id'}, 'value', {'P', 'PL'}));
base = census({});
verifyEqual(testCase, base.derivation.relation_fallbacks, 0, 'premise: the fixture has no timed relation');
d = [docs(), {entity('E1', did2.build.vocabulary('entity_type', 'epoch'), 'epoch'), ...
    relation('E1i', 'E1', 'S1', inc), uf, ue, pt}];
r = did2.database.walkedSessionCensus(d, {}, [], [], 'Stated', true, ...
    'Passes', containers.Map({'RO:0002350'}, {'distributive'}), 'Placement', placement());
so = r.session_orphans;
verifyEqual(testCase, so.documents, 21, 'the denominator: the fixture''s 16 and E1, E1i, Uf, Ue, Pt');
verifyFalse(testCase, any(strcmp(so.orphan_ids, 'Uf')), 'a relation framed by an epoch is in its session');
verifyFalse(testCase, any(strcmp(so.orphan_ids, 'Ue')), 'the retiring epoch_id shape, read as well');
verifyFalse(testCase, any(strcmp(so.orphan_ids, 'Pt')));
verifyTrue(testCase, any(strcmp(so.orphan_ids, 'Ul')), 'CONTROL: the untimed relation of unplaced ends');
verifyEqual(testCase, so.with_membership, 11, 'the fixture''s 6 and E1, E1i, Uf, Ue, Pt');
verifyEqual(testCase, so.orphans, 8, 'the fixture''s 8');
verifyEqual(testCase, so.checked, so.with_membership + so.session_less + so.orphans);
verifyEqual(testCase, r.derivation.relation_fallbacks, 1, ...
    'Pt''s own time was read (an untimed relation is no fallback)');
end

% ---- fixtures ----

function r = census(ctx)
r = did2.database.walkedSessionCensus(docs(), {}, [], [], 'Stated', true, ...
    'Passes', containers.Map({'RO:0002350'}, {'distributive'}), 'Placement', placement(), 'ContextSessionIds', ctx);
end

function place = placement()
% `located in` places both ways; the session-less kinds of the registry
place = did2.database.relationPlacement('');
place.both('RO:0001025') = true;
place.found = true;
place.sessionLess.type_nodes = {'NCIT:C47824', 'IAO:0000010'};
place.sessionLess.type_names = {'Data Set', 'software'};
place.sessionLess.classes = {'method'};
place.sessionLess.found = true;
end

function d = docs()
% S1 a session; P an organism in S1 (participates in), located in the plate
% PL (placed by link); DS the dataset; SW a software; N a device nothing
% relates; U1 located in U2, neither placed; Y connected to PL by a row that
% does not place its child; X an organism in SB, a session of another shard,
% and RM says SB is part of the dataset
pin = struct('node', 'RO:0000056', 'name', 'participates in');
loc = term('RO:0001025', 'located in');
d = {entity('S1', 'NCIT:C67447', 'session'), ...
    entity('P', 'COB:0000022', 'organism'), ...
    relation('Pp', 'P', 'S1', pin), ...
    entity('PL', 'BFO:0000040', 'material'), ...
    relation('Pl', 'P', 'PL', loc), ...
    entity('DS', 'NCIT:C47824', 'Data Set'), ...
    entity('SW', 'IAO:0000010', 'software'), ...
    entity('N', 'COB:0001300', 'device'), ...
    entity('U1', 'BFO:0000040', 'material'), ...
    entity('U2', 'BFO:0000040', 'material'), ...
    relation('Ul', 'U1', 'U2', loc), ...
    entity('Y', 'BFO:0000040', 'material'), ...
    relation('Yn', 'Y', 'PL', term('RO:0002170', 'connected to')), ...
    entity('X', 'COB:0000022', 'organism'), ...
    relation('Xp', 'X', 'SB', pin), ...
    relation('RM', 'SB', 'DS', term('schema:isPartOf', 'is part of'))};
end

function e = entity(id, node, name)
e = struct('id', id, 'document_class', docClass('entity', {}), ...
    'type', term(node, name), 'depends_on', struct('name', {}, 'value', {}));
end

function r = relation(id, child, parent, rel)
r = struct('id', id, 'document_class', docClass('directed_relation', {'relation'}), ...
    'relation', rel, 'depends_on', struct('name', {'child_id', 'parent_id'}, ...
    'value', {child, parent}));
end

function dc = docClass(name, supers)
dc = struct('class_name', name, 'schema_version', did2.schema.v2Stamp(), ...
    'superclasses', struct('class_name', supers));
end

function t = term(node, name)
t = struct('node', node, 'name', name);
end

function t = timeRef(id, frame)
dep = struct('name', {}, 'value', {});
if ~isempty(frame)
    dep = struct('name', {'frame_id'}, 'value', {frame});
end
t = struct('id', id, 'document_class', docClass('time_reference', {}), 'depends_on', dep);
end
