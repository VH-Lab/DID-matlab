function tests = testRawV1RoundTrip
%TESTRAWV1ROUNDTRIP The classes switched to raw v1, and their round trip.
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md):
%     [migrators read raw v1]            a migrator reads v1 exactly as v1
%                                        defines it; migrators switch one at a
%                                        time (did2.convert.rawV1Classes)
%     [migration reliability practices]  (a) a round-trip check per class:
%                                        each converted document is migrated
%                                        back to v1 and compared with its
%                                        source (did2.convert.roundtrip.check)
%
%   The v1 documents here are built from NDI's templates at the locked
%   NDI-matlab `main` (3cb19a8; tests/+did2/fixtures/ndi_templates) in the
%   shapes NDI's writers give them, and pass through jsonencode/jsondecode, the
%   shape a corpus delivers:
%     subject        ndi.subject.newdocument (base.name = local_identifier)
%                    +NDIMaker/subjectMaker  (base.name left '')
%     subject_group  +babu/import (empty block, base.name '', members by
%                    add_dependency_value_n -> subject_id_1..N)
%   plus the DID-side shape with `group_name` the subject_group migrator reads.
%
%   Decided by Jess Haley, 2026-10-27 (same document):
%     [v1 name is the entity name]       a non-empty v1 base.name becomes
%                                        entity.name, equal to the local
%                                        identifier or not; '' writes nothing
%     [member edge number is notation]   a member edge `subject_id` is the
%                                        same edge as `subject_id_1`
%
%   Each round trip must report ok: every v1 leaf matched, restated (a value
%   that can only have been one of a stated few), not set (empty), or exempt
%   (the v1 document_class beyond its class name), and nothing lost, invented
%   or unplaced. Two tests break a document ON PURPOSE and require the round
%   trip to say so: a check that cannot fail proves nothing.
tests = functiontests(localfunctions);
end

% ===================== the switch ======================================

function testEverySwitchedClassHasAMigratorAndAnInverse(testCase)
% the migrator by rawV1Classes' table (the v1 name, or its temporary mapping:
% contrasttuning_calc -> contrast_tuning_calc); the inverse by the v1 name
[names, migrators] = did2.convert.rawV1Classes();
verifyNotEmpty(testCase, names);
verifyEqual(testCase, numel(migrators), numel(names));
for k = 1:numel(names)
    verifyEqual(testCase, did2.convert.rawV1Classes(names{k}), migrators{k});
    verifyNotEmpty(testCase, which(['did2.convert.migrators_j.' migrators{k}]), ...
        sprintf('%s is switched to raw v1 but has no +migrators_j migrator', names{k}));
    verifyNotEmpty(testCase, which(['did2.convert.roundtrip.' names{k}]), ...
        sprintf('%s is switched to raw v1 but has no round-trip inverse', names{k}));
end
end

function testAReadRawClassIsCountedOnItsRoute(testCase)
% the denominator: a raw body is counted as read raw and not as unreached; a
% class no route names (no migrator, no recorded decision) is quarantined and
% counted on that route ([early migration pieces fixed] (1))
other = struct();
other.document_class = struct('class_name', 'unknown_class', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
other.depends_on = struct('name', {}, 'value', {});
other.base = struct('id', 'uc_1', 'session_id', 'sess_1', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
other.unknown_class = struct('foo', 'bar');
r = runRaw({ndiSubject('mouse_42', '', 'mouse_42'), other});
L = r.summary.legacy_ndi_document;
verifyEqual(testCase, L.bodies_total, 2);
verifyEqual(testCase, L.bodies_read_raw_v1, 1);
verifyEqual(testCase, L.bodies_no_migrator_quarantined, 1);
verifyEqual(testCase, L.bodies_unreached, 0);
end

% ===================== subject =========================================

function testNdiSubjectWriterShapeRoundTrips(testCase)
v1 = ndiSubject('mouse_42@lab', 'a C57 mouse', 'mouse_42@lab');
out = runRaw(v1);
verifyEqual(testCase, numel(out.migrated), subjectDocCount());
verifyEqual(testCase, out.summary.quarantine_count, 0);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyRoundTrip(testCase, r);
verifyFalse(testCase, r.carried);
% every field NDI's templates declare is accounted for, by name
accounted = [r.matched, r.restated, r.not_set];
for p = {'base.id', 'base.session_id', 'base.name', 'base.datestamp', ...
        'subject.local_identifier', 'subject.description', 'document_class.class_name'}
    verifyTrue(testCase, any(strcmp(p{1}, accounted)), ...
        sprintf('template field %s is not accounted for', p{1}));
end
% [v1 name is the entity name]: base.name equal to the local identifier is
% written to entity.name, and base.name is rebuilt from it (matched, not
% restated)
verifyEqual(testCase, char(out.migrated{1}.get('entity.name')), 'mouse_42@lab');
verifyTrue(testCase, any(strcmp('base.name', r.matched)));
verifyEmpty(testCase, r.restated);
end

function testASubjectParticipatesInItsSession(testCase)
% [every subject states its session] (Decided by Jess Haley, 2026-12-11,
% did-schema docs/plans/did_v2_go_forward_class_audit.md): where membership
% is stated, every migrated v1 subject gets one "participates in"
% (RO:0000056) relation from the organism to the session its base.session_id
% names, with an id derived from the two; the run's notes count the relations
% written (`session_participation_stated`) and the subjects that name no
% session (`session_participation_missing`), which get none; the round trip
% accounts for the relation. On a schema that stores the session nothing is
% written.
v1 = ndiSubject('mouse_50', '', 'mouse_50');
out = runRaw(v1);
rels = out.migrated(cellfun(@(d) strcmp(d.className(), 'directed_relation'), out.migrated));
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyRoundTrip(testCase, r);
if ~did2.schema.cache.shared().sessionIsStated()
    verifyEmpty(testCase, rels, 'no participates_in relation where the session is stored');
    return;
end
assertNumElements(testCase, rels, 1, 'one relation per subject');
rb = rels{1}.toStruct();
verifyEqual(testCase, did2.document.blockOf(rb, 'directed_relation').relation.node, 'RO:0000056');
child = did2.convert.v1read.readDependsOn(rb, 'Name', '^child_id$');
parent = did2.convert.v1read.readDependsOn(rb, 'Name', '^parent_id$');
verifyEqual(testCase, char(child(1).document_id), v1.base.id);
verifyEqual(testCase, char(parent(1).document_id), v1.base.session_id);
notes = out.summary.migration_notes;
verifyEqual(testCase, notes.session_participation_stated.count, 1);
verifyEqual(testCase, notes.session_participation_stated.by_class.subject, 1);
again = runRaw(v1);
againRel = again.migrated(cellfun(@(d) strcmp(d.className(), 'directed_relation'), again.migrated));
verifyEqual(testCase, did2.document.idOf(againRel{1}.toStruct()), did2.document.idOf(rb), ...
    'the relation''s id is derived from the subject and the session, not random');
% a subject whose v1 document names no session: no relation, and it is counted
v0 = ndiSubject('mouse_51', '', 'mouse_51');
v0.base.id = '41268b6f5c6a3d4e_c0d1a9e2b3f4a5b7';
v0.base.session_id = '';
both = runRaw({v1, v0});
nRel = sum(cellfun(@(d) strcmp(d.className(), 'directed_relation'), both.migrated));
verifyEqual(testCase, nRel, 1);
verifyEqual(testCase, both.summary.migration_notes.session_participation_stated.count, 1);
verifyEqual(testCase, both.summary.migration_notes.session_participation_missing.count, 1);
end

function testSubjectMakerShapeRoundTrips(testCase)
% +NDIMaker/subjectMaker leaves base.name at the template's '': nothing is
% written for it, and nothing is carried
v1 = ndiSubject('mouse_43', '', '');
out = runRaw(v1);
verifyEmpty(testCase, out.passthrough);
ent = out.migrated{1}.toStruct();
verifyFalse(testCase, isfield(did2.document.blockOf(ent, 'entity'), 'name'), 'an empty base.name wrote entity.name');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyRoundTrip(testCase, r);
verifyTrue(testCase, any(strcmp('base.name', [r.matched, r.not_set])));
end

function testADifferingBaseNameIsTheEntityName(testCase)
% INVERTED 2026-10-27 (was testADifferingBaseNameIsReportedLost, which
% asserted the loss this decision removes): [v1 name is the entity name] (Jess
% Haley) -- a base.name that is neither '' nor the local identifier is written
% to entity.name, and the round trip rebuilds it exactly
v1 = ndiSubject('mouse_44', '', 'Mouse forty-four');
out = runRaw(v1);
verifyEqual(testCase, numel(out.migrated), subjectDocCount());
verifyEmpty(testCase, out.passthrough);
verifyEqual(testCase, char(out.migrated{1}.get('entity.name')), 'Mouse forty-four');
verifyEqual(testCase, char(out.migrated{1}.get('entity.local_identifier')), 'mouse_44');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyRoundTrip(testCase, r);
verifyTrue(testCase, any(strcmp('base.name', r.matched)));
end

function testASubjectAndAGroupWithANameValidate(testCase)
% did2.build and validation accept `name` on an organism and a group entity
% (entity.json declares `name`, "A display name, for people")
g = namedGroup({'41268b6f5c6a3d4e_c0d1a9e2b3f4a5b6'});
g.base.name = 'the treated cohort, B';
batch = {ndiSubject('mouse_47', 'a mouse', 'Mouse forty-seven'), g};
out = did2.convert.v1_to_v2(batch, 'Validate', true, 'TargetVersion', 'did_v2');
reasons = '';
for k = 1:numel(out.quarantine)
    reasons = [reasons sprintf('%s: %s; ', out.quarantine(k).class_name, ...
        out.quarantine(k).reason)]; %#ok<AGROW>
end
verifyEmpty(testCase, out.quarantine, reasons);
names = {};
for k = 1:numel(out.migrated)
    if strcmp(out.migrated{k}.className(), 'entity')
        names{end+1} = char(out.migrated{k}.get('entity.name')); %#ok<AGROW>
    end
end
verifyEqual(testCase, sort(names), sort({'Mouse forty-seven', 'the treated cohort, B'}));
end

function testAChangedEntityNameIsReportedLost(testCase)
% the round trip can fail on the name: an entity.name changed after migration
% no longer rebuilds the v1 base.name
v1 = ndiSubject('mouse_48', '', 'Mouse forty-eight');
out = runRaw(v1);
s = out.migrated{1}.toStruct();
s = did2.unittest.helpers.withField(s, 'entity', 'name', 'someone else');   % either layout
r = did2.convert.roundtrip.check(v1, {s});
verifyFalse(testCase, r.ok);
verifyEqual(testCase, {r.lost.path}, {'base.name'});
end

function testAFieldOutsideTheTemplateIsReportedLost(testCase)
% the round trip fails on ANY dropped field: a subject field NDI's template
% does not declare is read by nothing, and the check names it
v1 = ndiSubject('mouse_45', '', 'mouse_45');
v1.subject.strain = 'C57BL/6J';
r = did2.convert.roundtrip.check(v1, runRaw(v1).migrated);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(strcmp('subject.strain', {r.lost.path})));
end

function testASubjectWithNoLocalIdIsCarriedUntouched(testCase)
% carry-033: the carry is the RAW v1 source, stamped did_v1, nothing renamed
v1 = ndiSubject('', '', '');
out = runRaw(v1);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, numel(out.passthrough), 1);
emitted = out.migrated{1}.toStruct();
verifyEqual(testCase, emitted.document_class.schema_version, 'did_v1');
emitted.document_class = rmfield(emitted.document_class, 'schema_version');
verifyTrue(testCase, isequaln(emitted, v1), 'the carried body is not the untouched v1 source');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried);
verifyRoundTrip(testCase, r);
end

% ===================== subject_group ===================================

function testBabuShapedGroupIsCarriedAndRoundTrips(testCase)
% NDI's template block is empty: the group states no name, carry-034
v1 = babuGroup({'m_1', 'm_2', 'm_3'});
out = runRaw(v1);
verifyEqual(testCase, numel(out.migrated), 1);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried);
verifyRoundTrip(testCase, r);
% the members are read from the v1 spelling, untouched
emitted = out.migrated{1}.toStruct();
verifyEqual(testCase, {emitted.depends_on.value}, {'m_1', 'm_2', 'm_3'});
end

function testNamedGroupRoundTripsWithItsMembers(testCase)
v1 = namedGroup({'m_1', 'm_2', 'm_3'});
out = runRaw(v1);
verifyEqual(testCase, numel(out.migrated), 4, 'the group and three member_of edges');
% [migrator writes the registry spelling] (Jess Haley, 2026-10-26): the type
% as the registry names it, `Group` (NCIT:C43359)
grp = out.migrated{1}.toStruct();
verifyEqual(testCase, char(did2.document.entityTypeOf(grp).name), 'Group');
verifyEqual(testCase, char(did2.document.entityTypeOf(grp).node), 'NCIT:C43359');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyRoundTrip(testCase, r);
verifyFalse(testCase, r.carried);
end

function testAGroupBaseNameIsTheEntityName(testCase)
% [v1 name is the entity name]: the group's base.name, here unlike its
% group_name, is entity.name
v1 = namedGroup({'m_1'});
v1.base.name = 'the treated cohort, B';
out = runRaw(v1);
grp = out.migrated{1};
verifyEqual(testCase, char(grp.get('entity.name')), 'the treated cohort, B');
verifyEqual(testCase, char(grp.get('entity.local_identifier')), 'cohortB');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyRoundTrip(testCase, r);
end

function testAMemberEdgeWithNoNumberRoundTrips(testCase)
% [member edge number is notation] (Jess Haley, 2026-10-27): a group whose one
% member edge is spelled `subject_id` comes back as `subject_id_1`; the same
% edge, so the round trip is clean and nothing is carried
v1 = namedGroup({'m_1'});
v1.depends_on(1).name = 'subject_id';
out = runRaw(v1);
verifyEmpty(testCase, out.passthrough);
verifyEqual(testCase, numel(out.migrated), 2, 'the group and one member_of edge');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyRoundTrip(testCase, r);
verifyTrue(testCase, any(strcmp('depends_on(1).name', r.equivalent)));
% and the numbered spelling still matches exactly
v1n = namedGroup({'m_1'});
rn = did2.convert.roundtrip.check(v1n, runRaw(v1n).migrated);
verifyRoundTrip(testCase, rn);
verifyTrue(testCase, any(strcmp('depends_on(1).name', rn.matched)));
end

function testAnotherMemberEdgeNumberIsReportedLost(testCase)
% the equivalence is `subject_id` = `subject_id_1` only: a first member edge
% spelled `subject_id_2` is rebuilt as `subject_id_1`, and the round trip
% says so
v1 = namedGroup({'m_1'});
v1.depends_on(1).name = 'subject_id_2';
r = did2.convert.roundtrip.check(v1, runRaw(v1).migrated);
verifyFalse(testCase, r.ok);
verifyEqual(testCase, {r.lost.path}, {'depends_on(1).name'});
end

function testADroppedMemberEdgeIsReportedLost(testCase)
v1 = namedGroup({'m_1', 'm_2', 'm_3'});
out = runRaw(v1);
kept = out.migrated;
for k = numel(kept):-1:1
    if strcmp(kept{k}.className(), 'directed_relation')
        kept(k) = [];
        break;
    end
end
r = did2.convert.roundtrip.check(v1, kept);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(startsWith({r.lost.path}, 'depends_on(3)')));
end

function testAnUnplacedDocumentFailsTheRoundTrip(testCase)
v1 = ndiSubject('mouse_46', '', 'mouse_46');
out = runRaw(v1);
extra = runRaw(namedGroup({'m_9'})).migrated;
r = did2.convert.roundtrip.check(v1, [out.migrated, extra(1)]);
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
end

% ===================== helpers =========================================

function out = runRaw(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function verifyRoundTrip(testCase, r)
verifyGreaterThan(testCase, r.fields_inspected, 0, 'the round trip inspected nothing');
lost = '';
if ~isempty(r.lost)
    lost = strjoin({r.lost.path}, ', ');
end
verifyEmpty(testCase, r.lost, ['lost: ' lost]);
verifyEmpty(testCase, r.invented, ['invented: ' strjoin(r.invented, ', ')]);
verifyEmpty(testCase, r.unplaced, ['unplaced: ' strjoin(r.unplaced, '; ')]);
verifyTrue(testCase, r.ok);
end

function n = subjectDocCount()
%SUBJECTDOCCOUNT The documents a converted v1 subject becomes: the organism,
%   and, where membership is stated (did2.schema.cache/sessionIsStated), its
%   "participates in" relation to its session ([every subject states its
%   session], Jess Haley, 2026-12-11), which the round trip accounts for
%   (did2.convert.roundtrip.subject).
n = 1 + double(did2.schema.cache.shared().sessionIsStated());
end

function v1 = ndiSubject(localId, description, baseName)
% ndi.subject.newdocument / subjectMaker: subject.json over base.json
tpl = loadTemplate('subject');
baseTpl = loadTemplate('base');
v1 = struct();
v1.document_class = tpl.document_class;
v1.base = baseTpl.base;
v1.base.id = '41268b6f5c6a3d4e_c0d1a9e2b3f4a5b6';
v1.base.session_id = '41268b6f5c6a3d4e_00000000000000a1';
v1.base.name = baseName;
v1.base.datestamp = '2024-06-01T12:00:00.000Z';
v1.subject = tpl.subject;
v1.subject.local_identifier = localId;
v1.subject.description = description;
v1 = jsondecode(jsonencode(v1));
end

function v1 = babuGroup(memberIds)
% +babu/import: ndi.document('subject_group') + session.newdocument(), then
% add_dependency_value_n('subject_id', ...) per member
tpl = loadTemplate('subject_group');
baseTpl = loadTemplate('base');
v1 = struct();
v1.document_class = tpl.document_class;
v1.depends_on = struct('name', {}, 'value', {});
for k = 1:numel(memberIds)
    v1.depends_on(k) = struct('name', sprintf('subject_id_%d', k), 'value', memberIds{k});
end
v1.base = baseTpl.base;
v1.base.id = '41268b6f5c6a3d4e_aa00000000000001';
v1.base.session_id = '41268b6f5c6a3d4e_00000000000000a1';
v1.base.datestamp = '2024-06-01T12:00:00.000Z';
v1.subject_group = tpl.subject_group;
v1 = jsondecode(jsonencode(v1));
end

function v1 = namedGroup(memberIds)
% the DID-side shape the subject_group migrator converts: a group_name
v1 = babuGroup(memberIds);
v1.base.name = 'cohortB';
v1.subject_group = struct('group_name', 'cohortB', 'description', 'the treated cohort');
v1 = jsondecode(jsonencode(v1));
end

function tpl = loadTemplate(name)
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', [name '.json']);
tpl = jsondecode(fileread(f));
end
