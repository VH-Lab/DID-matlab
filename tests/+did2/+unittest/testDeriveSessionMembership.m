function tests = testDeriveSessionMembership
% testDeriveSessionMembership - did2.database.deriveSessionMembership on its
%   own (no database): the cases the sqlitedb tests
%   (testSqliteDbSessionMembershipStated) do not reach. Readings that are
%   instants (dates with `Z`), a distributive assertion through `member_of`,
%   a non-distributive one that is not passed, and an empty input, which must
%   still report its denominator. Also (2026-12-02 [the session index is
%   updated incrementally], [a supporting document belongs to the sessions
%   that use it]): a preset document is read and not derived, what each
%   derivation read (DEPS), the order of the steps, and the supporting
%   documents.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-11-30 [session membership is stated, not stored]; 2026-12-01
%   [a relation's sessions]; did-schema #414.

tests = functiontests(localfunctions);
end

function testAnEmptyInputReportsItsDenominator(testCase)
none = fact('x', {}, {});
none = none([]);
[rows, report] = did2.database.deriveSessionMembership(none, []);
verifyEqual(testCase, report.documents, 0);
verifyEqual(testCase, report.rows, 0);
verifyEmpty(testCase, rows.via);
end

function testATimedRelationOnInstantsTakesTheOverlappingSession(testCase)
[rows, report] = did2.database.deriveSessionMembership(instantGraph(), passes());
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'R|S2|relation_time')));
verifyFalse(testCase, any(strcmp(got, 'R|S1|relation_time')), ...
    'the relation''s time is on day 2, inside S2 only');
verifyEqual(testCase, report.relation_fallbacks, 0);
end

function testARelationTimeWithAStartAndNoEndFallsBackToEverySessionOfItsEnds(testCase)
% A stay that never ended (NDI's Haley import: a patch on plate 13, which was
% never filmed, has a "contained in" stay with a start and no end) cannot be
% compared with a session's extent: whether it overlaps is undecidable (T17
% amendment), so it takes every session of its ends ([a timed relation falls
% back to all its ends' sessions]), not none. The same start read as an
% instant would overlap neither S1 nor S2.
docs = instantGraph();
k = find(strcmp({docs.id}, 'TR'));
docs(k).timeValue = struct('start', struct('datetime', '2024-01-03T10:30:00Z'));
[rows, report] = did2.database.deriveSessionMembership(docs, passes());
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'R|S1|relation_time_fallback')), strjoin(got, ', '));
verifyTrue(testCase, any(strcmp(got, 'R|S2|relation_time_fallback')), strjoin(got, ', '));
verifyFalse(testCase, any(startsWith(got, 'R|') & endsWith(got, '|relation_time')), ...
    'an open stay is not compared as an instant');
verifyEqual(testCase, report.relation_fallbacks, 1);
% CONTROL: the same relation with an end on day 2 is compared as before
docs(k).timeValue = dates('2024-01-02T10:30:00Z', '2024-01-02T10:40:00Z');
got = keysOf(did2.database.deriveSessionMembership(docs, passes()));
verifyTrue(testCase, any(strcmp(got, 'R|S2|relation_time')));
verifyFalse(testCase, any(strcmp(got, 'R|S1|relation_time')));
end

function testASessionsExtentIsFoundByItsFrame(testCase)
% [a session's extent is framed by the session] (Jess Haley, 2026-12-03): a
% session entity names no time (T1: entities hold identity); its extent is
% the time whose frame_id is the session, and a timed relation is compared
% with that
docs = instantGraph();
for k = 1:numel(docs)
    if any(strcmp(docs(k).id, {'S1', 'S2'}))
        docs(k).edges = struct('name', {}, 'target', {});
    end
end
rows = did2.database.deriveSessionMembership(docs, passes(), [], true);
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'R|S2|relation_time')));
verifyFalse(testCase, any(strcmp(got, 'R|S1|relation_time')), ...
    'the relation is on day 2 only; S1''s extent, found by its frame, is day 1');
verifyFalse(testCase, any(startsWith(got, 'R|') & endsWith(got, '|relation_time_fallback')), ...
    'both extents are on the relation''s clock, so there is no fallback');
end

function testADistributiveAssertionReachesTheMembers(testCase)
rows = did2.database.deriveSessionMembership(instantGraph(), passes());
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'A|S1|passes')));
verifyTrue(testCase, any(strcmp(got, 'A|S2|passes')));
verifyFalse(testCase, any(startsWith(got, 'A0|')), ...
    'an assertion not marked distributive is not passed along member_of');
end

function testTheReportCountsEveryDocumentOnce(testCase)
docs = instantGraph();
[~, report] = did2.database.deriveSessionMembership(docs, passes());
k = fieldnames(report.by_kind);
total = 0;
for i = 1:numel(k)
    total = total + report.by_kind.(k{i});
end
verifyEqual(testCase, report.documents, numel(docs));
verifyEqual(testCase, total, numel(docs));
w = fieldnames(report.without_membership);
without = 0;
for i = 1:numel(w)
    without = without + report.without_membership.(w{i});
end
verifyEqual(testCase, report.with_membership + without, numel(docs));
verifyEqual(testCase, report.passes_rows, 1);
end

function testAPresetDocumentIsReadNotDerived(testCase)
% [the session index is updated incrementally]: given every other
% document's sessions as stored (PRESET), deriving one document gives the
% rows a run over every document gives it, and only those
docs = instantGraph();
[full, ~] = did2.database.deriveSessionMembership(docs, passes());
preset = presetFrom(full, docs, {'A'});
[rows, report] = did2.database.deriveSessionMembership(docs, passes(), preset);
verifyEqual(testCase, report.documents, 1);
verifyEqual(testCase, report.preset, numel(docs) - 1);
got = keysOf(rows);
allKeys = keysOf(full);
verifyEqual(testCase, sort(got), sort(allKeys(strcmp(full.document_id, 'A'))));
end

function testDepsNameWhatWasRead(testCase)
% DEPS: an entity reads the interactions naming it and its incoming edges;
% a distributive assertion reads its entity, the relations from each entity
% it reaches, and what they reach
[~, ~, deps] = did2.database.deriveSessionMembership(instantGraph(), passes());
m = deps.dep(strcmp(deps.document_id, 'M'));
verifyEqual(testCase, sort(m), sort({'O1'; 'O2'; 'in:M'}));
a = deps.dep(strcmp(deps.document_id, 'A'));
verifyEqual(testCase, sort(a), sort({'G'; 'in:G'; 'Rm'; 'M'; 'in:M'}));
end

function testADocumentReadsOnlyWhatComesEarlier(testCase)
% THE ORDER OF THE STEPS: a relation is derived before assertions, so a
% relation whose only end is an assertion takes nothing from it, whether the
% assertion is derived in the same run or given as stored
docs = [instantGraph(), fact('R2', {'directed_relation', 'relation', 'base'}, ...
    {'child_id', 'A', 'parent_id', 'A'}, 'relation', term('RO:0001025'))];
[full, ~] = did2.database.deriveSessionMembership(docs, passes());
verifyFalse(testCase, any(strcmp(full.document_id, 'R2')));
verifyTrue(testCase, any(strcmp(full.document_id, 'A')), 'A has sessions');
rows = did2.database.deriveSessionMembership(docs, passes(), presetFrom(full, docs, {'R2'}));
verifyEmpty(testCase, rows.document_id);
end

function testASupportingDocumentBelongsToTheSessionsThatUseIt(testCase)
% [a supporting document belongs to the sessions that use it]
docs = [instantGraph(), ...
    fact('O3', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'M', ...
        'time_reference_id', 'T1', 'method_id', 'MT', 'value_id', 'V', 'coordinate_system_id', 'CS'}), ...
    fact('MT', {'method', 'base'}, {}), ...
    fact('V', {'length', 'value', 'data', 'base'}, {}), ...
    fact('CS', {'coordinate_system', 'base'}, {}), ...
    fact('MG', {'migration', 'base'}, {}), ...
    fact('AV', {'assertion', 'statement', 'base'}, {'entity_id', 'M', 'value_id', 'V2'}), ...
    fact('V2', {'text', 'value', 'data', 'base'}, {}), ...
    fact('BB', {'sampled_body', 'data_body', 'data', 'base'}, {'owner_id', 'O2', 'method_id', 'MB'}), ...
    fact('MB', {'method', 'base'}, {}), ...
    fact('PV', {'position', 'value', 'data', 'base'}, {'coordinate_system_id', 'CV'}), ...
    fact('AP', {'assertion', 'statement', 'base'}, {'entity_id', 'M', 'value_id', 'PV'}), ...
    fact('CV', {'coordinate_system', 'base'}, {})];
[rows, report] = did2.database.deriveSessionMembership(docs, passes());
got = keysOf(rows);
got = sort(got(ismember(rows.document_id, {'MT', 'V', 'CS', 'MG', 'V2', 'BB', 'MB', 'PV', 'CV'})));
% [a body or value passes its sessions to what it names]: BB (owned by O2,
% S2) names MB; PV (named by AP, about M: S1 and S2) names CV
verifyEqual(testCase, got, sort({'MT|S1|method'; 'V|S1|value'; 'CS|S1|coordinate_system'; ...
    'V2|S1|value'; 'V2|S2|value'; 'BB|S2|owner'; 'MB|S2|method'; ...
    'PV|S1|value'; 'PV|S2|value'; 'CV|S1|coordinate_system'; 'CV|S2|coordinate_system'}));
verifyEqual(testCase, report.without_membership.migration, 1, 'a migration has no session');
end

function testAMethodNamedByARelationTakesTheRelationsSessions(testCase)
% a relation's optional `method_id` (did-schema relation.json, did-schema
% #712) makes it a user of the method, as a statement, a data body or a
% standalone value is: R (timed on day 2: S2) names MR, so MR is in S2. A
% migration naming a method is not read (its meaning is an open team
% question), so no migration is in this graph.
docs = instantGraph();
k = find(strcmp({docs.id}, 'R'));
docs(k).edges(end+1) = struct('name', 'method_id', 'target', 'MR');
docs = [docs, fact('MR', {'method', 'base'}, {})];
[rows, report] = did2.database.deriveSessionMembership(docs, passes());
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'R|S2|relation_time')), strjoin(got, ', '));
verifyEqual(testCase, got(strcmp(rows.document_id, 'MR')), {'MR|S2|method'}, strjoin(got, ', '));
verifyEqual(testCase, report.documents, numel(docs));
% CONTROL: the same method named by nothing has no session
docs(k).edges(strcmp({docs(k).edges.name}, 'method_id')) = [];
rows = did2.database.deriveSessionMembership(docs, passes());
verifyFalse(testCase, any(strcmp(rows.document_id, 'MR')), 'a method named by nothing has no session');
end

function testAChemicalTakesItsFormulationsSessions(testCase)
% [a chemical takes its formulations' sessions] (Jess Haley, 2026-12-22;
% VH-Lab/DID-matlab#724): a chemical takes the sessions of every
% formulation that names it by ingredient_id. F1 is named (value_id) by an
% observation framed on S1, F2 by one framed on S2. C1 is in F1 only, C2 in
% both, C3 in none: C1 is in S1, C2 in S1 and S2, C3 in no session.
obs = {'observation', 'interaction', 'statement', 'base'};
form = {'formulation', 'value', 'data', 'base'};
chem = {'chemical', 'value', 'data', 'base'};
% in the order did2.convert.resolveDeferredBaths writes a bath: the
% chemicals, then the formulation naming them, then the manipulation naming
% that (makeBathVEta); a chemical comes before its formulation in the store
% (DID-matlab #717's Dab run: all 454 chemicals in no session while the
% chemicals were read as same-step values coming first)
docs = [instantGraph(), ...
    fact('C1', chem, {}), fact('C2', chem, {}), fact('C3', chem, {}), ...
    fact('F1', form, {'ingredient_id', 'C1', 'ingredient_id', 'C2'}), ...
    fact('F2', form, {'ingredient_id', 'C2'}), ...
    fact('OF1', obs, {'entity_id', 'M', 'frame_id', 'S1', 'value_id', 'F1'}), ...
    fact('OF2', obs, {'entity_id', 'M', 'frame_id', 'S2', 'value_id', 'F2'})];
[rows, report] = did2.database.deriveSessionMembership(docs, passes(), [], true);
got = keysOf(rows);
verifyEqual(testCase, got(strcmp(rows.document_id, 'F1')), {'F1|S1|value'}, strjoin(got, ', '));
verifyEqual(testCase, got(strcmp(rows.document_id, 'F2')), {'F2|S2|value'});
verifyEqual(testCase, got(strcmp(rows.document_id, 'C1')), {'C1|S1|ingredient'}, ...
    'one formulation: its session');
verifyEqual(testCase, sort(got(strcmp(rows.document_id, 'C2'))), ...
    sort({'C2|S1|ingredient'; 'C2|S2|ingredient'}), ...
    'two formulations in different sessions: both');
verifyFalse(testCase, any(strcmp(rows.document_id, 'C3')), ...
    'a chemical no formulation names has no session');
verifyGreaterThan(testCase, report.documents, 0);
% derived alone, given every other document as stored, C2 gives the same rows
alone = did2.database.deriveSessionMembership(docs, passes(), presetFrom(rows, docs, {'C2'}), true);
verifyEqual(testCase, sort(keysOf(alone)), sort(got(strcmp(rows.document_id, 'C2'))));
end

function testABareDateManipulationBelongsToEverySessionOfItsEntity(testCase)
% [a bare-date manipulation belongs to its entity's sessions] (Jess Haley,
% 2026-12-10, option b): a manipulation whose time is a calendar date on no
% frame belongs to every session of the entity it acts on (M: S1 and S2), as
% an assertion does; the entity's own sessions do not change, and a
% manipulation whose time is framed is read by its time as before
docs = [instantGraph(), ...
    fact('TD', {'time_reference', 'base'}, {}, 'timeValue', ...
        struct('start', struct('datetime', '2024-01-01'))), ...
    fact('MX', {'manipulation', 'interaction', 'statement', 'base'}, ...
        {'entity_id', 'M', 'time_reference_id', 'TD'}), ...
    fact('MF', {'manipulation', 'interaction', 'statement', 'base'}, ...
        {'entity_id', 'M', 'time_reference_id', 'T1'})];
[base, ~] = did2.database.deriveSessionMembership(instantGraph(), passes(), [], true);
[rows, report] = did2.database.deriveSessionMembership(docs, passes(), [], true);
got = keysOf(rows);
verifyEqual(testCase, sort(got(strcmp(rows.document_id, 'MX'))), ...
    sort({'MX|S1|bare_date_manipulation'; 'MX|S2|bare_date_manipulation'}));
verifyEqual(testCase, got(strcmp(rows.document_id, 'MF')), {'MF|S1|time_reference'});
baseKeys = keysOf(base);
verifyEqual(testCase, sort(got(strcmp(rows.document_id, 'M'))), ...
    sort(baseKeys(strcmp(base.document_id, 'M'))), 'the entity''s sessions do not change');
verifyEqual(testCase, report.by_kind.dated_manipulation, 1);
verifyFalse(testCase, any(strcmp(rows.document_id, 'TD')), 'the date stays unframed');
% derived alone, given every other document as stored, each gives the same rows
for one = {'MX', 'M'}
    alone = did2.database.deriveSessionMembership(docs, passes(), presetFrom(rows, docs, one), true);
    verifyEqual(testCase, sort(keysOf(alone)), sort(got(strcmp(rows.document_id, one{1}))), one{1});
end
end

function testAnObservationOnAnUnframedDateBelongsToItsEntitysSessions(testCase)
% [a calendar-dated unframed time belongs to its entity's sessions] (Jess
% Haley, 2026-12-11, as relayed to this build), case (a): an OBSERVATION
% counts, not only a manipulation. OX, about M, is timed by an inline UTC
% window on no frame (as the Haley observation of a plate filmed more than
% once is): it belongs to every session of M (S1 and S2). OY, the same
% window framed on S2, is read by its frame as before.
obs = {'observation', 'interaction', 'statement', 'base'};
win = dates('2024-01-03T09:00:00Z', '2024-01-03T09:30:00Z');
docs = [instantGraph(), ...
    fact('OX', obs, {'entity_id', 'M'}, 'timeValue', win), ...
    fact('OY', obs, {'entity_id', 'M', 'frame_id', 'S2'}, 'timeValue', win)];
[rows, report] = did2.database.deriveSessionMembership(docs, passes(), [], true);
got = keysOf(rows);
verifyEqual(testCase, sort(got(strcmp(rows.document_id, 'OX'))), ...
    sort({'OX|S1|bare_date_manipulation'; 'OX|S2|bare_date_manipulation'}));
verifyEqual(testCase, got(strcmp(rows.document_id, 'OY')), {'OY|S2|frame'});
verifyEqual(testCase, report.by_kind.dated_manipulation, 1);
alone = did2.database.deriveSessionMembership(docs, passes(), presetFrom(rows, docs, {'OX'}), true);
verifyEqual(testCase, sort(keysOf(alone)), sort(got(strcmp(rows.document_id, 'OX'))));
end

function testATimeCountedFromADateBelongsToItsEntitysSessions(testCase)
% [a calendar-dated unframed time belongs to its entity's sessions], case
% (b): a time with no frame and no date reading counts when its origin chain
% ends at a calendar-dated time. TP (as the Haley pour time beforeTime
% writes: seconds before its origin) has origin TS, a dated time on no frame
% (the seeding time); MP, a manipulation of M at TP, belongs to every
% session of M. MQ at TQ, whose origin is the framed T1, is not bare-dated:
% it takes no session from that rule, and TP, TS and TQ stay unframed.
docs = [instantGraph(), ...
    fact('TS', {'time_reference', 'base'}, {}, 'timeValue', ...
        struct('start', struct('datetime', '2024-01-01T08:00:00Z'))), ...
    fact('TP', {'time_reference', 'base'}, {'origin_id', 'TS'}, 'timeValue', ...
        struct('start', struct('seconds', -3600))), ...
    fact('MP', {'manipulation', 'interaction', 'statement', 'base'}, ...
        {'entity_id', 'M', 'time_reference_id', 'TP'}), ...
    fact('TQ', {'time_reference', 'base'}, {'origin_id', 'T1'}, 'timeValue', ...
        struct('start', struct('seconds', -60))), ...
    fact('MQ', {'manipulation', 'interaction', 'statement', 'base'}, ...
        {'entity_id', 'M', 'time_reference_id', 'TQ'})];
[rows, report] = did2.database.deriveSessionMembership(docs, passes(), [], true);
got = keysOf(rows);
verifyEqual(testCase, sort(got(strcmp(rows.document_id, 'MP'))), ...
    sort({'MP|S1|bare_date_manipulation'; 'MP|S2|bare_date_manipulation'}));
verifyFalse(testCase, any(strcmp(got, 'MQ|S1|bare_date_manipulation')) ...
    || any(strcmp(got, 'MQ|S2|bare_date_manipulation')), ...
    'a chain ending at a framed time is not calendar-dated on no frame');
verifyEqual(testCase, report.by_kind.dated_manipulation, 1);
verifyFalse(testCase, any(ismember(rows.document_id, {'TP', 'TS', 'TQ'})), ...
    'the times stay unframed');
alone = did2.database.deriveSessionMembership(docs, passes(), presetFrom(rows, docs, {'MP'}), true);
verifyEqual(testCase, sort(keysOf(alone)), sort(got(strcmp(rows.document_id, 'MP'))));
end

function testAnInlineTimeNamesItsFrame(testCase)
% [an interaction's time is shared or inline, and names its frame] (Jess
% Haley, 2026-12-10): an interaction with an inline time (no
% `time_reference_id`) names its frame by its own `frame_id`, and belongs to
% the frame's session -- an epoch's session (OE on EP, included_in S1), or
% the session itself (OS on S2) -- on either schema (STATED true or false);
% one framed on the dataset belongs to none
ep = fact('EP', {'entity', 'base'}, {}, 'type', term('EMPTY:0000383'));
inc = fact('RI', {'directed_relation', 'relation', 'base'}, {'child_id', 'EP', 'parent_id', 'S1'}, ...
    'relation', term('schema:isPartOf'));
ds = fact('DS', {'entity', 'base'}, {}, 'type', term('NCIT:C47824'));
obs = {'observation', 'interaction', 'statement', 'base'};
oe = fact('OE', obs, {'entity_id', 'M', 'frame_id', 'EP'}, 'timeValue', ...
    struct('start', struct('seconds', 1), 'end', struct('seconds', 2)));
os = fact('OS', obs, {'entity_id', 'M', 'frame_id', 'S2'});
od = fact('OD', obs, {'entity_id', 'M', 'frame_id', 'DS'});
docs = [instantGraph(), ep, inc, ds, oe, os, od];
for stated = [false, true]
    [rows, report] = did2.database.deriveSessionMembership(docs, passes(), [], stated);
    got = keysOf(rows);
    verifyEqual(testCase, got(strcmp(rows.document_id, 'OE')), {'OE|S1|frame'}, ...
        sprintf('an epoch frame gives the epoch''s session (stated %d)', stated));
    verifyEqual(testCase, got(strcmp(rows.document_id, 'OS')), {'OS|S2|frame'});
    verifyFalse(testCase, any(strcmp(rows.document_id, 'OD')), 'the dataset gives no session');
    verifyEqual(testCase, report.dataset_frames, 1);
    % derived alone, given the rest as stored, each gives the same rows
    for one = {'OE', 'OS'}
        alone = did2.database.deriveSessionMembership(docs, passes(), ...
            presetFrom(rows, docs, one), stated);
        verifyEqual(testCase, sort(keysOf(alone)), sort(got(strcmp(rows.document_id, one{1}))), ...
            one{1});
    end
end
end

function testARelationsOwnTimeNamesItsFrame(testCase)
% [a relation carries its own time], [the epoch of a relation is its
% time's frame] (Jess Haley, 2026-12-27; did-schema#652, #677,
% VH-Lab/DID-matlab#740): a relation's inline time names its frame by the
% relation's own `frame_id`, and the relation is in that frame alone, as one
% with the retiring `epoch_id` is in its epoch. M is in S1 and S2, M2 in
% S1 (through E1). RF (M2 located in M), framed by the epoch E1 of S1, is
% in S1 only (VIA frame) and, where membership is stated, in E1; RE, the
% same in the retiring shape, in S1 (VIA relation_epoch) and E1; RS, framed
% by the session S2, in S2 only. RI, M located in M with its own inline time
% on no frame on day 2, is compared with its ends' sessions as R (a shared
% time on day 2) is: S2 only. RN, untimed, is in every session of its ends.
loc = term('RO:0001025');
rel = {'directed_relation', 'relation', 'base'};
docs = [unitGraph(), ...
    fact('RF', rel, {'child_id', 'M2', 'parent_id', 'M', 'frame_id', 'E1'}, 'relation', loc, ...
        'timeValue', struct('start', struct('seconds', 1), 'end', struct('seconds', 2))), ...
    fact('RE', rel, {'child_id', 'M2', 'parent_id', 'M', 'epoch_id', 'E1'}, 'relation', loc), ...
    fact('RS', rel, {'child_id', 'M2', 'parent_id', 'M', 'frame_id', 'S2'}, 'relation', loc, ...
        'timeValue', struct('start', struct('seconds', 1))), ...
    fact('RI', rel, {'child_id', 'M', 'parent_id', 'M'}, 'relation', loc, ...
        'timeValue', dates('2024-01-02T10:30:00Z', '2024-01-02T10:40:00Z')), ...
    fact('RN', rel, {'child_id', 'M2', 'parent_id', 'M'}, 'relation', loc)];
for stated = [false, true]
    [rows, report, ~, units] = did2.database.deriveSessionMembership(docs, passes(), [], stated);
    got = keysOf(rows);
    msg = sprintf(' (stated %d)', stated);
    verifyEqual(testCase, got(strcmp(rows.document_id, 'RF')), {'RF|S1|frame'}, ['an epoch frame' msg]);
    verifyEqual(testCase, got(strcmp(rows.document_id, 'RE')), {'RE|S1|relation_epoch'}, ...
        ['the retiring epoch_id, read as well' msg]);
    verifyEqual(testCase, got(strcmp(rows.document_id, 'RS')), {'RS|S2|frame'}, ['a session frame' msg]);
    verifyEqual(testCase, got(strcmp(rows.document_id, 'RI')), {'RI|S2|relation_time'}, ...
        ['its own time on no frame is compared' msg]);
    verifyEqual(testCase, sort(got(strcmp(rows.document_id, 'RN'))), ...
        sort({'RN|S1|relation_untimed'; 'RN|S2|relation_untimed'}), ['CONTROL: untimed' msg]);
    verifyEqual(testCase, report.relation_fallbacks, 0);
    u = unitKeys(units);
    if stated
        verifyEqual(testCase, u(startsWith(u, 'RF|')), {'RF|E1|frame'});
        verifyEqual(testCase, u(startsWith(u, 'RE|')), {'RE|E1|relation_epoch'});
        verifyEmpty(testCase, u(startsWith(u, 'RS|')), 'a session frame puts it in no epoch');
    else
        verifyEmpty(testCase, u, 'no units unless membership is stated');
    end
    % derived alone, given the rest as stored, each gives the same rows
    for one = {'RF', 'RE', 'RS', 'RI'}
        alone = did2.database.deriveSessionMembership(docs, passes(), ...
            presetFrom(rows, docs, one), stated);
        verifyEqual(testCase, sort(keysOf(alone)), sort(got(strcmp(rows.document_id, one{1}))), ...
            [one{1} msg]);
    end
end
end

function testARelationReadsTheSessionsOfABareDateManipulationItNames(testCase)
% the order of the steps: a bare-date manipulation is derived before the
% relations, so an untimed relation whose end is one (RD: child MX) takes its
% sessions (S1 and S2), in a full run and derived alone
docs = [instantGraph(), bareDated(), ...
    fact('RD', {'directed_relation', 'relation', 'base'}, {'child_id', 'MX', 'parent_id', 'G'}, ...
        'relation', term('RO:0000057'))];
rows = did2.database.deriveSessionMembership(docs, passes(), [], true);
got = keysOf(rows);
verifyEqual(testCase, sort(got(strcmp(rows.document_id, 'RD'))), ...
    sort({'RD|S1|relation_untimed'; 'RD|S2|relation_untimed'}));
alone = did2.database.deriveSessionMembership(docs, passes(), presetFrom(rows, docs, {'RD'}), true);
verifyEqual(testCase, sort(keysOf(alone)), sort(got(strcmp(rows.document_id, 'RD'))));
end

function testWithoutStatedMembershipTheSwitchRulesDoNotApply(testCase)
% did-schema main (membership from session_id; STATED false, the default):
% a bare-date manipulation is an interaction with no session from its
% unframed time, and a session's extent is only the times it names, so the
% output is the one before the switch
docs = [instantGraph(), bareDated()];
[rows, report] = did2.database.deriveSessionMembership(docs, passes());
verifyFalse(testCase, any(strcmp(rows.document_id, 'MX')));
verifyFalse(testCase, isfield(report.by_kind, 'dated_manipulation'));
verifyEqual(testCase, report.by_kind.interaction, 3);
[same, ~] = did2.database.deriveSessionMembership(docs, passes(), [], false);
verifyEqual(testCase, keysOf(same), keysOf(rows));
docs = instantGraph();
for k = 1:numel(docs)
    if any(strcmp(docs(k).id, {'S1', 'S2'}))
        docs(k).edges = struct('name', {}, 'target', {});
    end
end
[rows, report] = did2.database.deriveSessionMembership(docs, passes());
got = keysOf(rows);
verifyFalse(testCase, any(strcmp(got, 'R|S2|relation_time')), ...
    'a session''s extent is not found by its frame unless membership is stated');
verifyEqual(testCase, report.relation_fallbacks, 1);
end

function testASubjectOrRigParticipatesInItsSession(testCase)
% [every subject states its session], [every rig states its session] (Jess
% Haley, 2026-12-11): a subject (organism or culture) or a rig (a device)
% that no interaction names is a member of each session it "participates
% in" (RO:0000056), VIA participates_in, on either schema; the relation
% itself is untimed and takes its ends' sessions; a participates_in whose
% parent is not a session gives the child nothing
docs = [instantGraph(), participation()];
for stated = [false, true]
    [rows, report, deps] = did2.database.deriveSessionMembership(docs, passes(), [], stated);
    got = keysOf(rows);
    verifyTrue(testCase, any(strcmp(got, 'P|S1|participates_in')), 'the subject');
    verifyTrue(testCase, any(strcmp(got, 'P|S2|participates_in')), ...
        'one relation per session: a subject in two sessions is in both');
    verifyTrue(testCase, any(strcmp(got, 'C|S2|participates_in')), 'the culture');
    verifyTrue(testCase, any(strcmp(got, 'D|S1|participates_in')), 'the rig');
    verifyFalse(testCase, any(startsWith(got, 'D|S2|')), 'the rig is used in S1 only');
    verifyFalse(testCase, any(startsWith(got, 'X|')), ...
        'a participates_in to a non-session (the group G) gives no session');
    verifyTrue(testCase, any(strcmp(got, 'Pp1|S1|relation_untimed')));
    verifyEqual(testCase, report.documents, numel(docs), 'the denominator');
    % what the subject's derivation read: the relation, so adding or
    % removing it re-derives the subject (sqlitedb's incremental upkeep)
    pd = deps.dep(strcmp(deps.document_id, 'P'));
    verifyTrue(testCase, any(strcmp(pd, 'Pp1')) && any(strcmp(pd, 'S1')));
    verifyTrue(testCase, any(strcmp(pd, 'in:P')));
end
% derived incrementally, with every other document preset, P is the same
rows = did2.database.deriveSessionMembership(docs, passes(), [], true);
again = did2.database.deriveSessionMembership(docs, passes(), ...
    presetFrom(rows, docs, {'P'}), true);
full = sort(keysOf(rows));
verifyEqual(testCase, sort(keysOf(again)), full(startsWith(full, 'P|')));
% without the relation the subject has no session (an organism no
% interaction names), as before the decision
bare = docs(~ismember({docs.id}, {'Pp1', 'Pp2'}));
rows = did2.database.deriveSessionMembership(bare, passes(), [], true);
verifyFalse(testCase, any(strcmp(rows.document_id, 'P')));
end

function testACarriedV1DocumentPlacesTheEntityItNames(testCase)
% T21 ([tenets T21 and T22], Jess Haley, 2026-12-11): a device is placed by
% the documents that name it, and [a carried v1 document naming a device is
% a link] (2026-11-30): a document carried whole as v1 that names a device
% keeps its element (20211116: vhvis_spike2, named only by its carried
% stimulus presentations). With membership stated, an entity a carried v1
% document names is in that document's base.session_id (VIA v1_link); the
% v1 document keeps its own; with STATED false nothing changes
docs = [instantGraph(), ...
    fact('DV', {'entity', 'base'}, {}, 'type', term('COB:0001300')), ...
    fact('V1', {'stimulus_presentation'}, {'stimulus_element_id', 'DV'}, ...
        'v1', true, 'v1Session', 'S2'), ...
    fact('V0', {'stimulus_presentation'}, {'stimulus_element_id', 'DV'}, ...
        'v1', true, 'v1Session', '')];
[rows, report, deps] = did2.database.deriveSessionMembership(docs, passes(), [], true);
got = keysOf(rows);
verifyEqual(testCase, report.documents, numel(docs), 'the denominator');
verifyTrue(testCase, any(strcmp(got, 'DV|S2|v1_link')), 'the device is in the v1 document''s session');
verifyEqual(testCase, numel(got(startsWith(got, 'DV|'))), 1, ...
    'a v1 document with no base.session_id places nothing');
verifyTrue(testCase, any(strcmp(got, 'V1|S2|base.session_id')), 'the v1 document keeps its own');
dd = deps.dep(strcmp(deps.document_id, 'DV'));
verifyTrue(testCase, any(strcmp(dd, 'V1')) && any(strcmp(dd, 'in:DV')), ...
    'the device read the v1 document, so adding or removing it re-derives the device');
% derived incrementally, with every other document preset, DV is the same
again = did2.database.deriveSessionMembership(docs, passes(), ...
    presetFrom(rows, docs, {'DV'}), true);
verifyEqual(testCase, sort(keysOf(again)), sort(got(startsWith(got, 'DV|'))));
% did-schema main (STATED false): the rule does not apply
rows = did2.database.deriveSessionMembership(docs, passes(), [], false);
verifyFalse(testCase, any(strcmp(rows.document_id, 'DV')));
end

function testABodyOwnedByACarriedV1DocumentIsInItsSession(testCase)
% a data body takes its owner's sessions (VIA owner); a document carried
% whole as v1 is in its own base.session_id. A stimulus log is a body of its
% presentation ([stimulus log owned by its presentation], Jess Haley,
% 2026-11-19), and a presentation may be carried as v1 (carry-109): with
% membership stated, the body is in the presentation's base.session_id,
% though v1 documents are derived after bodies (NDI-matlab B run
% 48957254682: the log was in no session)
docs = [instantGraph(), ...
    fact('PV1', {'stimulus_presentation'}, {}, 'v1', true, 'v1Session', 'S2'), ...
    fact('PV0', {'stimulus_presentation'}, {}, 'v1', true, 'v1Session', ''), ...
    fact('LB', {'opaque_body', 'data_body', 'data', 'base'}, {'owner_id', 'PV1'}), ...
    fact('LB0', {'opaque_body', 'data_body', 'data', 'base'}, {'owner_id', 'PV0'})];
[rows, report, deps] = did2.database.deriveSessionMembership(docs, passes(), [], true);
got = keysOf(rows);
verifyEqual(testCase, report.documents, numel(docs), 'the denominator');
verifyEqual(testCase, got(startsWith(got, 'LB|')), {'LB|S2|owner'}, ...
    'the body is in its v1 owner''s session');
verifyFalse(testCase, any(strcmp(rows.document_id, 'LB0')), ...
    'a v1 owner with no base.session_id gives nothing');
verifyTrue(testCase, any(strcmp(got, 'PV1|S2|base.session_id')), 'the v1 document keeps its own');
dd = deps.dep(strcmp(deps.document_id, 'LB'));
verifyTrue(testCase, any(strcmp(dd, 'PV1')), ...
    'the body read its v1 owner, so adding or removing it re-derives the body');
% derived incrementally, with every other document preset, LB is the same
again = did2.database.deriveSessionMembership(docs, passes(), ...
    presetFrom(rows, docs, {'LB'}), true);
verifyEqual(testCase, keysOf(again), {'LB|S2|owner'});
% did-schema main (STATED false): unchanged
rows = did2.database.deriveSessionMembership(docs, passes(), [], false);
verifyFalse(testCase, any(strcmp(rows.document_id, 'LB')));
end

function testTheIndexWalksRelationsByLinkAndContainment(testCase)
% [session index walks relations], [session placement is its own column],
% [relations place by link and by containment] (Jess Haley, 2026-12-11): an
% entity that no interaction names and that states no "participates in" is
% placed by its relations, whatever their `passes`: (1) on every relation the
% parent (each end of an undirected one) is in the sessions of the child
% (VIA relation_link); (2) on a row whose `places_child_in_parent_sessions`
% says yes, the child is also in the parent's sessions (VIA
% relation_containment); a parent of a session-less kind is not placed;
% transitively; only where membership is stated.
% Here the patch PA participates in S1 and is located in the plate PL, so PL
% is in S1 by link; the cohort GC is located in PL (a containment row), so
% GC is in S1 by containment. PA is an instance of the strain ST (no
% containment) and is paired with K (undirected), so ST and K are in S1 by
% link. PA is the subject of the protocol PR, a session-less kind: PR gets no
% session. M, named by interactions in S1 and S2, is located in Z (in S3 by
% participates_in): neither is walked. Y is connected to PL by a row that is
% not marked here: PL takes Y's sessions (none), Y takes none of PL's.
pin = struct('node', 'RO:0000056', 'name', 'participates in');
loc = term('RO:0001025');
docs = [instantGraph(), ...
    fact('S3', {'entity', 'base'}, {}, 'type', term('NCIT:C67447')), ...
    fact('PA', {'entity', 'base'}, {}, 'type', term('OBI:0001876')), ...
    fact('PL', {'entity', 'base'}, {}, 'type', term('BFO:0000040')), ...
    fact('GC', {'entity', 'base'}, {}, 'type', term('NCIT:C43359')), ...
    fact('Z', {'entity', 'base'}, {}, 'type', term('BFO:0000040')), ...
    fact('Y', {'entity', 'base'}, {}, 'type', term('BFO:0000040')), ...
    fact('ST', {'entity', 'base'}, {}, 'type', term('NCIT:C14419')), ...
    fact('K', {'entity', 'base'}, {}, 'type', term('OBI:0001876')), ...
    fact('PR', {'entity', 'base'}, {}, 'type', term('OBI:0000272')), ...
    fact('PAp', {'directed_relation', 'relation', 'base'}, {'child_id', 'PA', 'parent_id', 'S1'}, 'relation', pin), ...
    fact('Zp', {'directed_relation', 'relation', 'base'}, {'child_id', 'Z', 'parent_id', 'S3'}, 'relation', pin), ...
    fact('PAl', {'directed_relation', 'relation', 'base'}, {'child_id', 'PA', 'parent_id', 'PL'}, 'relation', loc), ...
    fact('GCl', {'directed_relation', 'relation', 'base'}, {'child_id', 'GC', 'parent_id', 'PL'}, 'relation', loc), ...
    fact('Ml', {'directed_relation', 'relation', 'base'}, {'child_id', 'M', 'parent_id', 'Z'}, 'relation', loc), ...
    fact('Yn', {'directed_relation', 'relation', 'base'}, {'child_id', 'Y', 'parent_id', 'PL'}, ...
        'relation', term('RO:0002170')), ...
    fact('PAi', {'directed_relation', 'relation', 'base'}, {'child_id', 'PA', 'parent_id', 'ST'}, ...
        'relation', term('EMPTY:0000382')), ...
    fact('PAk', {'undirected_relation', 'relation', 'base'}, {'relatum_id', 'PA', 'relatum_id', 'K'}, ...
        'relation', term('EMPTY:0000380')), ...
    fact('PAs', {'directed_relation', 'relation', 'base'}, {'child_id', 'PA', 'parent_id', 'PR'}, ...
        'relation', term('schema:subjectOf'))];
% every row passes nothing (but member of): the walk does not read `passes`
p = containers.Map({'RO:0002350', 'RO:0001025', 'RO:0002170'}, {'distributive', 'nothing', 'nothing'});
place = placement({'RO:0001025', 'BFO:0000050'}, {'OBI:0000272', 'IAO:0000010'});
[rows, report, deps] = did2.database.deriveSessionMembership(docs, p, [], true, place);
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'PL|S1|relation_link')), 'the plate, from its patch');
verifyTrue(testCase, any(strcmp(got, 'GC|S1|relation_containment')), 'the cohort, in its plate');
verifyFalse(testCase, any(strcmp(got, 'GC|S1|relation_link')), 'the cohort points at the plate');
verifyTrue(testCase, any(strcmp(got, 'ST|S1|relation_link')), 'the strain, from its instance');
verifyTrue(testCase, any(strcmp(got, 'K|S1|relation_link')), 'the other end of an undirected relation');
verifyFalse(testCase, any(startsWith(got, 'PR|')), 'a session-less parent is not placed');
verifyEqual(testCase, sort(got(startsWith(got, 'PA|'))), {'PA|S1|participates_in'}, ...
    'the patch keeps its own session');
verifyFalse(testCase, any(startsWith(got, 'M|S3|')), 'an entity an interaction names is not walked');
verifyTrue(testCase, any(strcmp(got, 'Z|S3|participates_in')));
verifyFalse(testCase, any(startsWith(got, 'Z|S1|')) || any(startsWith(got, 'Z|S2|')), ...
    'an entity that states participates_in is not walked');
verifyFalse(testCase, any(startsWith(got, 'Y|')), 'a child of an unmarked row takes nothing');
% the group G of instantGraph, parent of member_of from M, is placed by link
verifyTrue(testCase, any(strcmp(got, 'G|S1|relation_link')) && any(strcmp(got, 'G|S2|relation_link')));
verifyEqual(testCase, report.relation_walked, 5, 'PL, GC, ST, K and G walked');
verifyEqual(testCase, report.link_walked, 4);
verifyEqual(testCase, report.containment_walked, 1);
gd = deps.dep(strcmp(deps.document_id, 'GC'));
verifyTrue(testCase, any(strcmp(gd, 'GCl')) && any(strcmp(gd, 'PL')), ...
    'the cohort read the relation and the plate');
% derived incrementally, every other document preset, each is the same
full = sort(got);
for one = {'GC', 'PL', 'ST', 'K', 'G'}
    again = did2.database.deriveSessionMembership(docs, p, presetFrom(rows, docs, one), true, place);
    verifyEqual(testCase, sort(keysOf(again)), full(startsWith(full, [one{1} '|'])), one{1});
end
% with connected to marked, Y is in the plate's sessions
place2 = placement({'RO:0001025', 'BFO:0000050', 'RO:0002170'}, {'OBI:0000272'});
rows = did2.database.deriveSessionMembership(docs, p, [], true, place2);
verifyTrue(testCase, any(strcmp(keysOf(rows), 'Y|S1|relation_containment')));
% with no placement columns (a registry without them) only the link applies
rows = did2.database.deriveSessionMembership(docs, p, [], true);
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'PL|S1|relation_link')));
verifyFalse(testCase, any(startsWith(got, 'GC|')));
% without stated membership nothing is walked
rows = did2.database.deriveSessionMembership(docs, p, [], false, place);
verifyFalse(testCase, any(strcmp(keysOf(rows), 'PL|S1|relation_link')));
end

function testTheWalkFillsInOnly(testCase)
% [the walk fills in only; group-framed statements] (Jess Haley, 2026-12-11,
% item 1): an entity that states its own sessions keeps exactly those; the
% walk gives sessions only to what has none of its own. Here PL is in S2 by
% "participates in", and every relation below is a containment row (`located
% in`, `part of`), which would otherwise place its child in PL's sessions.
% The subject P (in S1 by participates in), the entity N (named by an
% observation framed by the epoch EP, in S1) and the epoch EP itself (part
% of S1) are each the child of such a row to PL, and none is placed in S2;
% the observation ON and its time are never walked. U, which states nothing,
% is placed in S2 by the same kind of row (the control).
pin = struct('node', 'RO:0000056', 'name', 'participates in');
loc = term('RO:0001025');
docs = [instantGraph(), ...
    fact('EP', {'entity', 'base'}, {}, 'type', term('EMPTY:0000383')), ...
    fact('EPi', {'directed_relation', 'relation', 'base'}, {'child_id', 'EP', 'parent_id', 'S1'}, ...
        'relation', term('schema:isPartOf')), ...
    fact('P', {'entity', 'base'}, {}, 'type', term('COB:0000022')), ...
    fact('N', {'entity', 'base'}, {}, 'type', term('COB:0001300')), ...
    fact('U', {'entity', 'base'}, {}, 'type', term('BFO:0000040')), ...
    fact('PL', {'entity', 'base'}, {}, 'type', term('BFO:0000040')), ...
    fact('TN', {'time_reference', 'base'}, {'frame_id', 'EP'}, 'timeValue', ...
        struct('start', struct('seconds', 1), 'end', struct('seconds', 2))), ...
    fact('ON', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'N', 'time_reference_id', 'TN'}), ...
    fact('Pp', {'directed_relation', 'relation', 'base'}, {'child_id', 'P', 'parent_id', 'S1'}, 'relation', pin), ...
    fact('PLp', {'directed_relation', 'relation', 'base'}, {'child_id', 'PL', 'parent_id', 'S2'}, 'relation', pin), ...
    fact('Pl', {'directed_relation', 'relation', 'base'}, {'child_id', 'P', 'parent_id', 'PL'}, 'relation', loc), ...
    fact('Nl', {'directed_relation', 'relation', 'base'}, {'child_id', 'N', 'parent_id', 'PL'}, 'relation', loc), ...
    fact('EPl', {'directed_relation', 'relation', 'base'}, {'child_id', 'EP', 'parent_id', 'PL'}, ...
        'relation', term('BFO:0000050')), ...
    fact('Ul', {'directed_relation', 'relation', 'base'}, {'child_id', 'U', 'parent_id', 'PL'}, 'relation', loc)];
place = placement({'RO:0001025', 'BFO:0000050'}, {});
[rows, report] = did2.database.deriveSessionMembership(docs, passes(), [], true, place);
got = keysOf(rows);
verifyEqual(testCase, sort(got(startsWith(got, 'P|'))), {'P|S1|participates_in'}, ...
    'a subject that participates in a session keeps exactly that session');
verifyEqual(testCase, sort(got(startsWith(got, 'N|'))), {'N|S1|interaction'}, ...
    'an entity an interaction names keeps the sessions of the interaction''s time frame');
verifyEqual(testCase, sort(got(startsWith(got, 'EP|'))), {'EP|S1|included_in'}, ...
    'an epoch keeps the session it is part of');
verifyEqual(testCase, sort(got(startsWith(got, 'ON|'))), {'ON|S1|time_reference'}, ...
    'an interaction keeps the sessions of its time frame');
verifyEqual(testCase, sort(got(startsWith(got, 'TN|'))), {'TN|S1|frame'});
verifyEqual(testCase, sort(got(startsWith(got, 'U|'))), {'U|S2|relation_containment'}, ...
    'the control: an entity that states nothing is placed by the same row');
verifyFalse(testCase, any(endsWith(got, '|relation_link') & ~startsWith(got, 'G|')), ...
    'only the group G is placed by link (the plate PL states its session)');
verifyEqual(testCase, report.containment_walked, 1, 'U only');
end

function testAStatementFramedByAGroupTakesTheGroupsSessions(testCase)
% [the walk fills in only; group-framed statements] (Jess Haley, 2026-12-11,
% item 2): a statement whose time frame is a group is in the group's
% sessions, as one framed by a session or an epoch is in its own. The epoch
% group GE has the epochs E1 (part of S1) and E2 (part of S2) as members, so
% the walk places it in S1 and S2. The wiring time TW is framed by GE ([one
% epoch group per distinct epoch set]): TW, the manipulation OI timed by it
% and the observation OJ framed inline by GE are in S1 and S2; the device PB
% that OI names takes OI's sessions and states them (it is not walked: its
% `located in` PL3, in S3, gives it nothing), and the strain Q that PB is an
% instance of is placed by the walk from PB. The wiring relation W (probe PR
% connected to rig RG, timed by TW) takes its ends' sessions as before.
pin = struct('node', 'RO:0000056', 'name', 'participates in');
isPart = term('schema:isPartOf');
mem = term('RO:0002350');
secs = struct('start', struct('seconds', 0), 'end', struct('seconds', 10));
docs = [instantGraph(), ...
    fact('S3', {'entity', 'base'}, {}, 'type', term('NCIT:C67447')), ...
    fact('E1', {'entity', 'base'}, {}, 'type', term('EMPTY:0000383')), ...
    fact('E2', {'entity', 'base'}, {}, 'type', term('EMPTY:0000383')), ...
    fact('E1i', {'directed_relation', 'relation', 'base'}, {'child_id', 'E1', 'parent_id', 'S1'}, 'relation', isPart), ...
    fact('E2i', {'directed_relation', 'relation', 'base'}, {'child_id', 'E2', 'parent_id', 'S2'}, 'relation', isPart), ...
    fact('GE', {'entity', 'base'}, {}, 'type', term('NCIT:C43359')), ...
    fact('E1m', {'directed_relation', 'relation', 'base'}, {'child_id', 'E1', 'parent_id', 'GE'}, 'relation', mem), ...
    fact('E2m', {'directed_relation', 'relation', 'base'}, {'child_id', 'E2', 'parent_id', 'GE'}, 'relation', mem), ...
    fact('TW', {'time_reference', 'base'}, {'frame_id', 'GE'}, 'timeValue', secs), ...
    fact('RG', {'entity', 'base'}, {}, 'type', term('COB:0001300')), ...
    fact('RGp', {'directed_relation', 'relation', 'base'}, {'child_id', 'RG', 'parent_id', 'S1'}, 'relation', pin), ...
    fact('PR', {'entity', 'base'}, {}, 'type', term('COB:0001300')), ...
    fact('W', {'directed_relation', 'relation', 'base'}, ...
        {'child_id', 'PR', 'parent_id', 'RG', 'time_reference_id', 'TW'}, 'relation', term('RO:0002170')), ...
    fact('PB', {'entity', 'base'}, {}, 'type', term('COB:0001300')), ...
    fact('OI', {'manipulation', 'interaction', 'statement', 'base'}, {'entity_id', 'PB', 'time_reference_id', 'TW'}), ...
    fact('OJ', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'M', 'frame_id', 'GE'}, ...
        'timeValue', secs), ...
    fact('PL3', {'entity', 'base'}, {}, 'type', term('BFO:0000040')), ...
    fact('PL3p', {'directed_relation', 'relation', 'base'}, {'child_id', 'PL3', 'parent_id', 'S3'}, 'relation', pin), ...
    fact('PBl', {'directed_relation', 'relation', 'base'}, {'child_id', 'PB', 'parent_id', 'PL3'}, ...
        'relation', term('RO:0001025')), ...
    fact('Q', {'entity', 'base'}, {}, 'type', term('NCIT:C14419')), ...
    fact('PBq', {'directed_relation', 'relation', 'base'}, {'child_id', 'PB', 'parent_id', 'Q'}, ...
        'relation', term('EMPTY:0000382'))];
place = placement({'RO:0001025', 'RO:0002170'}, {});
[rows, report, deps] = did2.database.deriveSessionMembership(docs, passes(), [], true, place);
got = keysOf(rows);
both = @(id, via) sort({sprintf('%s|S1|%s', id, via); sprintf('%s|S2|%s', id, via)});
verifyEqual(testCase, sort(got(startsWith(got, 'GE|'))), both('GE', 'relation_link'), ...
    'the group, placed by its members');
verifyEqual(testCase, sort(got(startsWith(got, 'TW|'))), both('TW', 'frame'), ...
    'a time framed by a group is in the group''s sessions');
verifyEqual(testCase, sort(got(startsWith(got, 'OI|'))), both('OI', 'time_reference'), ...
    'an interaction timed by it');
verifyEqual(testCase, sort(got(startsWith(got, 'OJ|'))), both('OJ', 'frame'), ...
    'an interaction whose inline time is framed by a group');
verifyEqual(testCase, sort(got(startsWith(got, 'PB|'))), both('PB', 'interaction'), ...
    'the entity the interaction names states its sessions and is not walked');
verifyEqual(testCase, sort(got(startsWith(got, 'Q|'))), both('Q', 'relation_link'), ...
    'a walked entity reads an entity placed by a group-framed interaction');
verifyEqual(testCase, sort(got(startsWith(got, 'PR|'))), {'PR|S1|relation_containment'}, ...
    'the wired probe, in its rig''s sessions ([wiring places a probe in its rig''s sessions])');
verifyEqual(testCase, report.group_frames, 2, 'TW and OJ');
verifyEqual(testCase, report.unresolved_frames, 0);
verifyTrue(testCase, any(strcmp(deps.dep(strcmp(deps.document_id, 'TW')), 'GE')), ...
    'the time read its group');
verifyTrue(testCase, any(strcmp(deps.dep(strcmp(deps.document_id, 'PB')), 'OI')), ...
    'the entity read the interaction');
% derived incrementally, every other document preset, each is the same
full = sort(got);
for one = {'GE', 'TW', 'OI', 'OJ', 'PB', 'Q', 'W'}
    again = did2.database.deriveSessionMembership(docs, passes(), presetFrom(rows, docs, one), true, place);
    verifyEqual(testCase, sort(keysOf(again)), full(startsWith(full, [one{1} '|'])), one{1});
end
% without stated membership a group frame is unresolved, as before
[rows, report] = did2.database.deriveSessionMembership(docs, passes(), [], false, place);
verifyFalse(testCase, any(ismember(rows.document_id, {'TW', 'OJ', 'GE'})));
verifyEqual(testCase, report.group_frames, 0);
verifyEqual(testCase, report.unresolved_frames, 2);
end

function testAnIngestionManifestIsInTheSessionsOfItsEpoch(testCase)
% [a document that names an epoch is in its sessions] (Jess Haley,
% 2026-12-20): an ingestion_manifest is in the sessions of the epoch its
% epoch_id names (VIA epoch). EP is part of S1; MF names EP and is in S1;
% MX names the epoch EQ, which is part of no session, and is in none; a
% document of another class naming EP (OT, class `other_doc`) is not placed
% this way. Read after the epochs: incrementally too.
inc = term('schema:isPartOf');
docs = [instantGraph(), ...
    fact('EP', {'entity', 'base'}, {}, 'type', term('EMPTY:0000383')), ...
    fact('EPi', {'directed_relation', 'relation', 'base'}, {'child_id', 'EP', 'parent_id', 'S1'}, ...
        'relation', inc), ...
    fact('EQ', {'entity', 'base'}, {}, 'type', term('EMPTY:0000383')), ...
    fact('MF', {'ingestion_manifest', 'document'}, {'epoch_id', 'EP', 'acquisition_system_id', 'M'}), ...
    fact('MX', {'ingestion_manifest', 'document'}, {'epoch_id', 'EQ'}), ...
    fact('OT', {'other_doc', 'document'}, {'epoch_id', 'EP'})];
[rows, report, deps] = did2.database.deriveSessionMembership(docs, passes(), [], true);
got = keysOf(rows);
verifyEqual(testCase, sort(got(startsWith(got, 'MF|'))), {'MF|S1|epoch'});
verifyFalse(testCase, any(startsWith(got, 'MX|')), 'an epoch in no session gives none');
verifyFalse(testCase, any(startsWith(got, 'OT|')), 'only an ingestion_manifest is placed by its epoch');
verifyEqual(testCase, report.by_kind.ingestion_manifest, 2);
md = deps.dep(strcmp(deps.document_id, 'MF'));
verifyTrue(testCase, any(strcmp(md, 'EP')), 'the manifest read its epoch');
again = did2.database.deriveSessionMembership(docs, passes(), presetFrom(rows, docs, {'MF'}), true);
verifyEqual(testCase, sort(keysOf(again)), {'MF|S1|epoch'});
end

function testAnEpochAndAStudyAreUnitsWithTheirStatements(testCase)
% [the four experimental units], [time places statements, participation
% places entities] (Jess Haley, 2026-12-22; VH-Lab/DID-matlab#726): a
% statement is in the unit its time is framed by. E1 is an epoch of S1, and
% S1 is part of the study ST. The time TE is framed by E1, the observation
% OE is timed by TE and names M2, A2 is an assertion about M2 and B2 a body
% owned by OE: each is in E1 (UNITS), and in S1 (ROWS, as before). The
% session S1 is in ST (VIA is_part_of), the study in itself, the epoch in
% itself. The upward closure is not stored: OE has no ST row.
docs = unitGraph();
[rows, report, ~, units] = did2.database.deriveSessionMembership(docs, passes(), [], true);
u = unitKeys(units);
verifyTrue(testCase, any(strcmp(u, 'E1|E1|epoch')), 'an epoch is in itself');
verifyTrue(testCase, any(strcmp(u, 'ST|ST|study')), 'a study is in itself');
verifyTrue(testCase, any(strcmp(u, 'S1|ST|is_part_of')), 'a session part of a study');
verifyTrue(testCase, any(strcmp(u, 'TE|E1|frame')), 'a time framed by an epoch');
verifyTrue(testCase, any(strcmp(u, 'OE|E1|time_reference')), 'a statement timed by it');
verifyTrue(testCase, any(strcmp(u, 'M2|E1|interaction')), 'the entity it names');
verifyTrue(testCase, any(strcmp(u, 'A2|E1|entity')), 'an assertion follows its entity');
verifyTrue(testCase, any(strcmp(u, 'B2|E1|owner')), 'a body follows its owner');
verifyFalse(testCase, any(startsWith(u, 'OE|ST|')), ...
    'the upward closure is computed when it is read, never stored');
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'OE|S1|time_reference')), 'the session, as before');
verifyTrue(testCase, any(strcmp(got, 'M2|S1|interaction')), 'the session, as before');
verifyEqual(testCase, report.unit_rows, numel(units.unit_id), 'the denominator of the units');
verifyEqual(testCase, report.study_frames, 0);
end

function testBeingInASessionPutsADocumentInNoEpochOfIt(testCase)
% [time places statements, participation places entities]: "membership
% passes upward only (epoch to session to study to dataset): being in a
% session does not put a document in each of its epochs". OS is framed by
% the session S1, which has the epoch E1; OS and the entity MS it names are
% in S1 and in no epoch
docs = unitGraph();
[rows, ~, ~, units] = did2.database.deriveSessionMembership(docs, passes(), [], true);
u = unitKeys(units);
verifyFalse(testCase, any(startsWith(u, 'OS|')), 'a session-framed statement is in no epoch');
verifyFalse(testCase, any(startsWith(u, 'MS|')), 'nor the entity it names');
verifyFalse(testCase, any(startsWith(u, 'TS|')), 'nor its time');
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'OS|S1|time_reference')));
verifyTrue(testCase, any(strcmp(got, 'MS|S1|interaction')));
end

function testAnEntityParticipatesInAnEpoch(testCase)
% [time places statements, participation places entities]: "`participates
% in` a session or an epoch, for any entity"; "an entity may participate
% directly in an epoch". PE participates in E1: it is in E1 (UNITS) and,
% upward, in E1's session S1 (ROWS), VIA participates_in. PX participates
% in nothing that is a unit (the group G) and is in nothing; PN has no
% relation and is in nothing
pin = struct('node', 'RO:0000056', 'name', 'participates in');
docs = [unitGraph(), ...
    fact('PE', {'entity', 'base'}, {}, 'type', term('COB:0001300')), ...
    fact('PEp', {'directed_relation', 'relation', 'base'}, {'child_id', 'PE', 'parent_id', 'E1'}, 'relation', pin), ...
    fact('GX', {'entity', 'base'}, {}, 'type', term('NCIT:C43359')), ...
    fact('PX', {'entity', 'base'}, {}, 'type', term('COB:0001300')), ...
    fact('PXp', {'directed_relation', 'relation', 'base'}, {'child_id', 'PX', 'parent_id', 'GX'}, 'relation', pin), ...
    fact('PN', {'entity', 'base'}, {}, 'type', term('COB:0001300'))];
[rows, ~, deps, units] = did2.database.deriveSessionMembership(docs, passes(), [], true);
u = unitKeys(units);
got = keysOf(rows);
verifyEqual(testCase, sort(u(startsWith(u, 'PE|'))), {'PE|E1|participates_in'});
verifyEqual(testCase, sort(got(startsWith(got, 'PE|'))), {'PE|S1|participates_in'}, ...
    'membership passes upward, to the epoch''s session');
verifyTrue(testCase, any(strcmp(u, 'PEp|E1|relation_untimed')), 'the relation follows its ends');
verifyFalse(testCase, any(startsWith([u; got], 'PX|')), 'a group is not a unit one participates in');
verifyFalse(testCase, any(startsWith([u; got], 'PN|')), 'nothing places it');
verifyTrue(testCase, any(strcmp(deps.dep(strcmp(deps.document_id, 'PE')), 'PEp')), ...
    'the entity read its relation');
% the same without stated membership: an epoch places nothing, as before
[rows, ~, ~, units] = did2.database.deriveSessionMembership(docs, passes(), [], false);
verifyEmpty(testCase, units.unit_id);
verifyFalse(testCase, any(strcmp(rows.document_id, 'PE')));
end

function testAStudysSubjectIsInTheStudyWithNoSession(testCase)
% [time places statements, participation places entities]: "a study's
% 'has participant'" places a subject in the study, and "a subject may be
% in a study with no session". The study ST (child) has participant SU (the
% parent); SU is in ST (VIA has_participant) and in no session: being in a
% study puts it in none of the study's sessions (S1 is part of ST). AU, an
% assertion about SU, follows it. SN, a subject a group's has participant
% names, is in nothing.
hp = term('RO:0000057');
docs = [unitGraph(), ...
    fact('SU', {'entity', 'base'}, {}, 'type', term('COB:0000022')), ...
    fact('SUh', {'directed_relation', 'relation', 'base'}, {'child_id', 'ST', 'parent_id', 'SU'}, 'relation', hp), ...
    fact('AU', {'assertion', 'statement', 'base'}, {'entity_id', 'SU'}), ...
    fact('GH', {'entity', 'base'}, {}, 'type', term('NCIT:C43359')), ...
    fact('SN', {'entity', 'base'}, {}, 'type', term('COB:0000022')), ...
    fact('SNh', {'directed_relation', 'relation', 'base'}, {'child_id', 'GH', 'parent_id', 'SN'}, 'relation', hp)];
[rows, report, ~, units] = did2.database.deriveSessionMembership(docs, passes(), [], true);
u = unitKeys(units);
got = keysOf(rows);
verifyEqual(testCase, sort(u(startsWith(u, 'SU|'))), {'SU|ST|has_participant'});
verifyFalse(testCase, any(startsWith(got, 'SU|')), 'in the study, in no session of it');
verifyEqual(testCase, sort(u(startsWith(u, 'AU|'))), {'AU|ST|entity'});
verifyFalse(testCase, any(startsWith([u; got], 'SN|')), 'only a study places by has participant');
verifyTrue(testCase, report.unit_only >= 2, 'SU and AU are in a unit and no session');
% derived incrementally, the others preset with their sessions and units
for one = {'SU', 'AU'}
    [again, ~, ~, au] = did2.database.deriveSessionMembership(docs, passes(), ...
        presetFrom(rows, docs, one), true, [], presetUnitsFrom(units, docs, one));
    verifyEmpty(testCase, again.document_id);
    verifyEqual(testCase, sort(unitKeys(au)), sort(u(startsWith(u, [one{1} '|']))), one{1});
end
end

function testAStatementFramedByAStudyIsInTheStudy(testCase)
% [time places statements, participation places entities]: "a statement's
% time may be framed by a study". TQ is framed by the study ST; MQ, timed by
% TQ, is in ST and no session, and so is the entity it names (MQE, which is
% then walked as before: it has no relation and stays in no session). Such
% a frame was `unresolved` before; it is a `study_frames` count now. Without
% stated membership it is unresolved, as before.
docs = [unitGraph(), ...
    fact('TQ', {'time_reference', 'base'}, {'frame_id', 'ST'}, 'timeValue', dates('2024-01-01T09:00:00Z', '2024-01-01T09:10:00Z')), ...
    fact('MQE', {'entity', 'base'}, {}, 'type', term('COB:0000022')), ...
    fact('MQ', {'manipulation', 'interaction', 'statement', 'base'}, {'entity_id', 'MQE', 'time_reference_id', 'TQ'})];
[rows, report, ~, units] = did2.database.deriveSessionMembership(docs, passes(), [], true);
u = unitKeys(units);
verifyTrue(testCase, any(strcmp(u, 'TQ|ST|frame')));
verifyTrue(testCase, any(strcmp(u, 'MQ|ST|time_reference')));
verifyTrue(testCase, any(strcmp(u, 'MQE|ST|interaction')));
verifyFalse(testCase, any(ismember(rows.document_id, {'TQ', 'MQ', 'MQE'})), 'in no session');
verifyEqual(testCase, report.study_frames, 1);
verifyEqual(testCase, report.unresolved_frames, 0);
[~, report] = did2.database.deriveSessionMembership(docs, passes(), [], false);
verifyEqual(testCase, report.study_frames, 0);
verifyEqual(testCase, report.unresolved_frames, 1, 'not stated: unresolved, as before');
end

function testContainmentAndGroupsCarryUnits(testCase)
% [time places statements, participation places entities]: "containment
% passes along where the relation's binding says so ... a group follows its
% members". The rig RG participates in the epoch E1; the probe PR is
% located in RG (a row that places its child), so PR is in E1 too (VIA
% relation_containment), and in S1. The group GE has the epochs E1 and E2
% as members, so it is in both (VIA relation_link), and the time TG framed
% by GE, with the statement OG timed by it, is in both epochs. The strain
% QR that PR is an instance of (a row that does not place its child) is
% placed by link in PR's units. PL, which is only located in nothing placed,
% is in nothing.
pin = struct('node', 'RO:0000056', 'name', 'participates in');
isPart = term('schema:isPartOf');
mem = term('RO:0002350');
secs = struct('start', struct('seconds', 0), 'end', struct('seconds', 10));
docs = [unitGraph(), ...
    fact('E2', {'entity', 'base'}, {}, 'type', term('EMPTY:0000383')), ...
    fact('E2i', {'directed_relation', 'relation', 'base'}, {'child_id', 'E2', 'parent_id', 'S2'}, 'relation', isPart), ...
    fact('RG', {'entity', 'base'}, {}, 'type', term('COB:0001300')), ...
    fact('RGp', {'directed_relation', 'relation', 'base'}, {'child_id', 'RG', 'parent_id', 'E1'}, 'relation', pin), ...
    fact('PR', {'entity', 'base'}, {}, 'type', term('COB:0001300')), ...
    fact('PRl', {'directed_relation', 'relation', 'base'}, {'child_id', 'PR', 'parent_id', 'RG'}, 'relation', term('RO:0001025')), ...
    fact('QR', {'entity', 'base'}, {}, 'type', term('NCIT:C14419')), ...
    fact('PRq', {'directed_relation', 'relation', 'base'}, {'child_id', 'PR', 'parent_id', 'QR'}, 'relation', term('EMPTY:0000382')), ...
    fact('GE', {'entity', 'base'}, {}, 'type', term('NCIT:C43359')), ...
    fact('E1m', {'directed_relation', 'relation', 'base'}, {'child_id', 'E1', 'parent_id', 'GE'}, 'relation', mem), ...
    fact('E2m', {'directed_relation', 'relation', 'base'}, {'child_id', 'E2', 'parent_id', 'GE'}, 'relation', mem), ...
    fact('TG', {'time_reference', 'base'}, {'frame_id', 'GE'}, 'timeValue', secs), ...
    fact('OG', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'M', 'time_reference_id', 'TG'}), ...
    fact('PL', {'entity', 'base'}, {}, 'type', term('BFO:0000040')), ...
    fact('PLx', {'directed_relation', 'relation', 'base'}, {'child_id', 'PL', 'parent_id', 'PN2'}, 'relation', term('RO:0001025')), ...
    fact('PN2', {'entity', 'base'}, {}, 'type', term('BFO:0000040'))];
place = placement({'RO:0001025', 'RO:0002170'}, {});
[rows, ~, ~, units] = did2.database.deriveSessionMembership(docs, passes(), [], true, place);
u = unitKeys(units);
got = keysOf(rows);
verifyEqual(testCase, sort(u(startsWith(u, 'PR|'))), {'PR|E1|relation_containment'}, ...
    'a part is in its whole''s epoch');
verifyEqual(testCase, sort(got(startsWith(got, 'PR|'))), {'PR|S1|relation_containment'});
verifyEqual(testCase, sort(u(startsWith(u, 'QR|'))), {'QR|E1|relation_link'});
verifyEqual(testCase, sort(u(startsWith(u, 'GE|'))), sort({'GE|E1|relation_link'; 'GE|E2|relation_link'}), ...
    'a group follows its members');
verifyEqual(testCase, sort(u(startsWith(u, 'TG|'))), sort({'TG|E1|frame'; 'TG|E2|frame'}), ...
    'a time framed by a group of epochs is in each');
verifyEqual(testCase, sort(u(startsWith(u, 'OG|'))), sort({'OG|E1|time_reference'; 'OG|E2|time_reference'}));
verifyFalse(testCase, any(startsWith([u; got], 'PL|')), 'nothing placed: nothing to pass');
% each, derived incrementally with the others preset, is the same
for one = {'PR', 'QR', 'GE', 'TG', 'OG'}
    [~, ~, ~, au] = did2.database.deriveSessionMembership(docs, passes(), ...
        presetFrom(rows, docs, one), true, place, presetUnitsFrom(units, docs, one));
    verifyEqual(testCase, sort(unitKeys(au)), sort(u(startsWith(u, [one{1} '|']))), one{1});
end
end

function testATimedRelationKeepsTheEpochsItOverlaps(testCase)
% a relation is in its ends' units, "overlapping in time when it has a
% time" ([time places statements, participation places entities]). M3 is
% observed in the epochs EA (10:00-10:30 UTC) and EB (10:30-11:00); the
% relation RT on M3, timed 10:05-10:10, is in EA only; RU, untimed, in both
eA = fact('EA', {'entity', 'base'}, {}, 'type', term('EMPTY:0000383'));
eB = fact('EB', {'entity', 'base'}, {}, 'type', term('EMPTY:0000383'));
isPart = term('schema:isPartOf');
docs = [unitGraph(), eA, eB, ...
    fact('EAi', {'directed_relation', 'relation', 'base'}, {'child_id', 'EA', 'parent_id', 'S1'}, 'relation', isPart), ...
    fact('EBi', {'directed_relation', 'relation', 'base'}, {'child_id', 'EB', 'parent_id', 'S1'}, 'relation', isPart), ...
    fact('TA', {'time_reference', 'base'}, {'frame_id', 'EA'}, 'timeValue', dates('2024-01-01T10:00:00Z', '2024-01-01T10:30:00Z')), ...
    fact('TB', {'time_reference', 'base'}, {'frame_id', 'EB'}, 'timeValue', dates('2024-01-01T10:30:01Z', '2024-01-01T11:00:00Z')), ...
    fact('M3', {'entity', 'base'}, {}, 'type', term('COB:0000022')), ...
    fact('OA', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'M3', 'time_reference_id', 'TA'}), ...
    fact('OB', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'M3', 'time_reference_id', 'TB'}), ...
    fact('TT', {'time_reference', 'base'}, {}, 'timeValue', dates('2024-01-01T10:05:00Z', '2024-01-01T10:10:00Z')), ...
    fact('RT', {'directed_relation', 'relation', 'base'}, {'child_id', 'M3', 'parent_id', 'M3', 'time_reference_id', 'TT'}, ...
        'relation', term('RO:0001025')), ...
    fact('RU', {'directed_relation', 'relation', 'base'}, {'child_id', 'M3', 'parent_id', 'M3'}, ...
        'relation', term('RO:0001025'))];
[~, ~, ~, units] = did2.database.deriveSessionMembership(docs, passes(), [], true);
u = unitKeys(units);
verifyEqual(testCase, sort(u(startsWith(u, 'M3|'))), sort({'M3|EA|interaction'; 'M3|EB|interaction'}));
verifyEqual(testCase, sort(u(startsWith(u, 'RT|'))), {'RT|EA|relation_time'}, 'the epoch it overlaps');
verifyEqual(testCase, sort(u(startsWith(u, 'RU|'))), sort({'RU|EA|relation_untimed'; 'RU|EB|relation_untimed'}));
end

function testATimedRelationRecordsTheEpochsItReads(testCase)
% the incremental upkeep widens its region to every id a derivation looked
% up (DEPS), so a timed relation records each epoch unit of its ends it
% compares, even when the epoch is not in DOCS: derived over a region that
% holds the relation RT2 and its end M2 (preset with its unit E1) but not
% E1, RT2 names E1 among what it read, as a run over every document does
% (CI on VH-Lab/DID-matlab#727: R_timed's reads of T_e and in:EP1 were
% missing after an incremental step)
docs = [unitGraph(), ...
    fact('TT2', {'time_reference', 'base'}, {}, 'timeValue', dates('2024-01-01T10:05:00Z', '2024-01-01T10:10:00Z')), ...
    fact('RT2', {'directed_relation', 'relation', 'base'}, {'child_id', 'M2', 'parent_id', 'M2', 'time_reference_id', 'TT2'}, ...
        'relation', term('RO:0001025'))];
[rows, ~, deps, units] = did2.database.deriveSessionMembership(docs, passes(), [], true);
full = deps.dep(strcmp(deps.document_id, 'RT2'));
verifyTrue(testCase, all(ismember({'E1', 'in:E1', 'TE'}, full)), strjoin(full', ' '));
region = docs(ismember({docs.id}, {'RT2', 'TT2', 'M2'}));
[~, ~, d2] = did2.database.deriveSessionMembership(region, passes(), ...
    presetFrom(rows, region, {'RT2'}), true, [], presetUnitsFrom(units, region, {'RT2'}));
verifyTrue(testCase, any(strcmp(d2.dep(strcmp(d2.document_id, 'RT2')), 'E1')), ...
    'the epoch it read is recorded, so the region is widened to it');
end

function testUnitsLeaveTheSessionIndexAsBefore(testCase)
% the session-only callers read the same: the session rows of a graph that
% holds only what T21 placed before the amendment (no participation in an
% epoch, no has participant, no study frame) do not change when studies and
% epochs are added as units. unitGraph's session rows are those of the
% same graph with the study (and its isPartOf) left out
docs = unitGraph();
rows = did2.database.deriveSessionMembership(docs, passes(), [], true);
bare = docs(~ismember({docs.id}, {'ST', 'S1st'}));
rows0 = did2.database.deriveSessionMembership(bare, passes(), [], true);
k = sort(keysOf(rows));
verifyEqual(testCase, k(~startsWith(k, {'ST|', 'S1st|'})), sort(keysOf(rows0)));
end

function testTheCacheSizeIsMeasured(testCase)
% VH-Lab/DID-matlab#726: the size of the membership cache, denominator
% first, with the study's members as stored and with the upward closure
% computed (the documents of S1, which is part of ST, are in ST). unitGraph
% plus the subject SU that ST has as a participant.
docs = [unitGraph(), ...
    fact('SU', {'entity', 'base'}, {}, 'type', term('COB:0000022')), ...
    fact('SUh', {'directed_relation', 'relation', 'base'}, {'child_id', 'ST', 'parent_id', 'SU'}, ...
        'relation', term('RO:0000057'))];
[rows, ~, ~, units] = did2.database.deriveSessionMembership(docs, passes(), [], true);
s = did2.database.unitCacheSize(rows, units, numel(docs));
fprintf(['testTheCacheSizeIsMeasured: %d documents; %d rows (%d session, %d unit); ' ...
    '%d sessions, %d epochs, %d studies; study members %d stored, %d closed\n'], s.documents, ...
    s.rows_total, s.session_rows, s.unit_rows, s.sessions, s.epochs, s.studies, ...
    s.study_members, s.study_members_closed);
verifyEqual(testCase, s.documents, numel(docs), 'the denominator');
verifyEqual(testCase, s.session_rows, numel(rows.session_id));
verifyEqual(testCase, s.unit_rows, numel(units.unit_id));
verifyEqual(testCase, s.rows_total, s.session_rows + s.unit_rows);
verifyEqual(testCase, s.epochs, 1);
verifyEqual(testCase, s.studies, 1);
inS1 = unique(rows.document_id(strcmp(rows.session_id, 'S1')));
direct = unique(units.document_id(strcmp(units.unit_id, 'ST')));
verifyEqual(testCase, s.study_members, numel(direct), 'as stored: ST, S1, SU and the relations S1st and SUh');
verifyEqual(testCase, s.study_members_closed, numel(union(direct, inS1)), ...
    'with the closure: every document of S1 too');
verifyTrue(testCase, s.study_members_closed > s.study_members);
end

function place = placement(both, sessionLessNodes)
% the struct did2.database.relationPlacement returns: the relation nodes
% whose row places its child in its parent's sessions, and the session-less
% entity types
place = did2.database.relationPlacement('');
for k = 1:numel(both)
    place.both(both{k}) = true;
end
place.found = true;
place.sessionLess.type_nodes = sessionLessNodes;
place.sessionLess.found = true;
end

% ---- helpers ----

function d = participation()
% P an organism in S1 and S2, C a cell culture in S2, D a rig's device in
% S1, each by "participates in" (RO:0000056); X an organism whose
% participates_in names the group G, not a session
% node and label: a schema that does not bind the relation yet (did-schema
% main) gives the handle no node, and it is matched by its name
pin = struct('node', 'RO:0000056', 'name', 'participates in');
d = [fact('P', {'entity', 'base'}, {}, 'type', term('COB:0000022')), ...
    fact('C', {'entity', 'base'}, {}, 'type', term('OBI:0001876')), ...
    fact('D', {'entity', 'base'}, {}, 'type', term('COB:0001300')), ...
    fact('X', {'entity', 'base'}, {}, 'type', term('COB:0000022')), ...
    fact('Pp1', {'directed_relation', 'relation', 'base'}, {'child_id', 'P', 'parent_id', 'S1'}, 'relation', pin), ...
    fact('Pp2', {'directed_relation', 'relation', 'base'}, {'child_id', 'P', 'parent_id', 'S2'}, 'relation', pin), ...
    fact('Cp', {'directed_relation', 'relation', 'base'}, {'child_id', 'C', 'parent_id', 'S2'}, 'relation', pin), ...
    fact('Dp', {'directed_relation', 'relation', 'base'}, {'child_id', 'D', 'parent_id', 'S1'}, 'relation', pin), ...
    fact('Xp', {'directed_relation', 'relation', 'base'}, {'child_id', 'X', 'parent_id', 'G'}, 'relation', pin)];
end

function preset = presetFrom(rows, docs, derive)
% every document's sessions in ROWS, as a PRESET, except the ids in DERIVE
preset = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(docs)
    id = docs(k).id;
    if ~any(strcmp(derive, id))
        preset(id) = unique(rows.session_id(strcmp(rows.document_id, id)))';
    end
end
end

function docs = instantGraph()
% S1 (day 1, 10-11 UTC) and S2 (day 2, 10-11 UTC); M named in both; R a
% timed relation on day 2; G a group with member M; A a distributive
% assertion about G, A0 a non-distributive one
s1 = fact('S1', {'entity', 'base'}, {'time_reference_id', 'T1'}, 'type', term('NCIT:C67447'));
s2 = fact('S2', {'entity', 'base'}, {'time_reference_id', 'T2'}, 'type', term('NCIT:C67447'));
t1 = fact('T1', {'time_reference', 'base'}, {'frame_id', 'S1'}, ...
    'timeValue', dates('2024-01-01T10:00:00Z', '2024-01-01T11:00:00Z'));
t2 = fact('T2', {'time_reference', 'base'}, {'frame_id', 'S2'}, ...
    'timeValue', dates('2024-01-02T10:00:00Z', '2024-01-02T11:00:00Z'));
m = fact('M', {'entity', 'base'}, {}, 'type', term('COB:0000022'));
o1 = fact('O1', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'M', 'time_reference_id', 'T1'});
o2 = fact('O2', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'M', 'time_reference_id', 'T2'});
tr = fact('TR', {'time_reference', 'base'}, {}, ...
    'timeValue', dates('2024-01-02T10:30:00Z', '2024-01-02T10:40:00Z'));
r = fact('R', {'directed_relation', 'relation', 'base'}, ...
    {'child_id', 'M', 'parent_id', 'M', 'time_reference_id', 'TR'}, 'relation', term('RO:0001025'));
g = fact('G', {'entity', 'base'}, {}, 'type', term('NCIT:C43359'));
rm = fact('Rm', {'directed_relation', 'relation', 'base'}, {'child_id', 'M', 'parent_id', 'G'}, ...
    'relation', term('RO:0002350'));
a = fact('A', {'assertion', 'statement', 'base'}, {'entity_id', 'G'}, 'distributive', true);
a0 = fact('A0', {'assertion', 'statement', 'base'}, {'entity_id', 'G'});
docs = [s1, s2, t1, t2, m, o1, o2, tr, r, g, rm, a, a0];
end

function d = bareDated()
% TD a calendar date on no frame; MX a manipulation of M at TD
d = [fact('TD', {'time_reference', 'base'}, {}, 'timeValue', ...
        struct('start', struct('datetime', '2024-01-01'))), ...
    fact('MX', {'manipulation', 'interaction', 'statement', 'base'}, ...
        {'entity_id', 'M', 'time_reference_id', 'TD'})];
end

function p = passes()
p = containers.Map({'RO:0002350'}, {'distributive'});
end

function f = fact(id, chain, edges, varargin)
f = struct('id', id, 'chain', {chain}, 'edges', struct('name', {}, 'target', {}), ...
    'v1', false, 'v1Session', '', 'type', [], 'relation', [], 'distributive', false, ...
    'timeValue', []);
if ~isempty(edges)
    f.edges = struct('name', edges(1:2:end), 'target', edges(2:2:end));
end
for k = 1:2:numel(varargin)
    f.(varargin{k}) = varargin{k + 1};
end
end

function t = term(node)
t = struct('node', node, 'name', '');
end

function v = dates(a, b)
v = struct('start', struct('datetime', a), 'end', struct('datetime', b));
end

function k = keysOf(rows)
k = cellfun(@(d, s, v) sprintf('%s|%s|%s', d, s, v), rows.document_id, rows.session_id, ...
    rows.via, 'UniformOutput', false);
end

function docs = unitGraph()
% instantGraph plus: the epoch E1 of S1 (isPartOf), the study ST that S1 is
% part of (isPartOf), the time TE framed by E1 with the observation OE timed
% by it naming M2, an assertion A2 about M2 and a body B2 owned by OE; the
% time TS framed by the session S1 with the observation OS naming MS
isPart = term('schema:isPartOf');
docs = [instantGraph(), ...
    fact('E1', {'entity', 'base'}, {}, 'type', term('EMPTY:0000383')), ...
    fact('E1i', {'directed_relation', 'relation', 'base'}, {'child_id', 'E1', 'parent_id', 'S1'}, 'relation', isPart), ...
    fact('ST', {'entity', 'base'}, {}, 'type', term('NCIT:C63536')), ...
    fact('S1st', {'directed_relation', 'relation', 'base'}, {'child_id', 'S1', 'parent_id', 'ST'}, 'relation', isPart), ...
    fact('TE', {'time_reference', 'base'}, {'frame_id', 'E1'}, 'timeValue', dates('2024-01-01T10:00:00Z', '2024-01-01T10:30:00Z')), ...
    fact('M2', {'entity', 'base'}, {}, 'type', term('COB:0000022')), ...
    fact('OE', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'M2', 'time_reference_id', 'TE'}), ...
    fact('A2', {'assertion', 'statement', 'base'}, {'entity_id', 'M2'}), ...
    fact('B2', {'sampled_body', 'data_body', 'base'}, {'owner_id', 'OE'}), ...
    fact('TS', {'time_reference', 'base'}, {'frame_id', 'S1'}, 'timeValue', dates('2024-01-01T10:40:00Z', '2024-01-01T10:50:00Z')), ...
    fact('MS', {'entity', 'base'}, {}, 'type', term('COB:0000022')), ...
    fact('OS', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'MS', 'time_reference_id', 'TS'})];
end

function preset = presetUnitsFrom(units, docs, derive)
% every document's units in UNITS, as a PRESETUNITS, except the ids in DERIVE
preset = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(docs)
    id = docs(k).id;
    if ~any(strcmp(derive, id))
        preset(id) = unique(units.unit_id(strcmp(units.document_id, id)))';
    end
end
end

function k = unitKeys(units)
k = cellfun(@(d, s, v) sprintf('%s|%s|%s', d, s, v), units.document_id, units.unit_id, ...
    units.via, 'UniformOutput', false);
k = reshape(k, [], 1);
end
