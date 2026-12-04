function tests = testTimeModelWriters
%TESTTIMEMODELWRITERS Each time writer writes the time model's shape only on a
%   schema that declares it (step 3 of the time-model pass; did-schema #306).
%
%   Decided by Jess Haley (did-schema docs/plans/did_v2_go_forward_class_audit.md):
%   2026-11-30 [one time reference class], [frame lives on the time], [what a
%   time is measured from], [time readings have no clock term]; 2026-12-01
%   [epoch device-clock reading], [time fields are value start and end], [a
%   date reading is an ISO date-time, zone only when known], [epoch date
%   clocks fixed in the time-model pass]; 2026-12-02 [an epoch keeps a time
%   per clock], [an interaction has one time], [times are linked from the
%   time, not the epoch], [migration reports folded ids], [dev_global_time
%   unit is measured], [Babu treatment times wait for the Babu import].
%   Relayed to this build (2026-12-02): [each time writer writes the new
%   shape], [old time classes retire as the new value lands].
%
%   Two schemas:
%     TODAY'S (the loaded one, did-schema `main`): no time model; the writers
%       write today's shape; the source census measures dev_global_time.
%     THE TIME MODEL'S (did2.unittest.helpers.timeModelSchema): the loaded
%       schema with did-schema #449's class JSON and the old time classes
%       removed. The writers' shared pieces (did2.convert.epochTime,
%       sessionTime, epochDuringTime, keepTimesOnce, the v1_to_v2 dedupe,
%       epochClockReferences) write the new shape, and the round-trip view
%       (did2.convert.roundtrip.timeReferenceView) reads it as today's.
%   The per-migrator round trips on the time model's schema are in
%   testRawV1RoundTripTreatment and testRawV1RoundTripImage
%   (...OnTheTimeModel).
%
%   Run with:  results = runtests('did2.unittest.testTimeModelWriters');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping the time-model writer tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== today's schema: nothing changes ======================

function testTodaysSchemaDoesNotDeclareTheTimeModel(testCase)
% TODAY'S SCHEMA ONLY: on a did-schema that declares the time model (#449) the
% premise does not hold, and the run reports the test filtered; the same
% writers on that schema are checked by testEpochClockReferencesWriteTheEpochsTimes,
% testAnEpochTimeOnEachClock and testTheSessionTimeIsOneDocumentAndFoldsTheAnchors.
assumeFalse(testCase, did2.convert.timeModel(), ['the loaded did-schema declares ' ...
    'the time model; its writers are checked by testEpochClockReferencesWriteTheEpochsTimes']);
verifyError(testCase, @() did2.build.timeReference('Frame', did.ido.unique_id(), ...
    'StartSeconds', 0, 'SessionId', did.ido.unique_id()), 'did2:build:noTimeModel');
[refs, stats] = did2.convert.epochClockReferences(epochTable(), did.ido.unique_id(), ...
    did.ido.unique_id(), '2024-03-01T12:00:00.000Z');
verifyNumElements(testCase, refs, 3);
verifyTrue(testCase, all(cellfun(@(r) strcmp(r.document_class.class_name, ...
    'relative_time_reference'), refs)));
verifyFalse(testCase, isfield(stats, 'dev_global_time'), 'today''s stats are unchanged');
verifyEmpty(testCase, did2.convert.originRelation(), 'no origin_relation on today''s schema');
end

function testTheSourceCensusMeasuresDevGlobalTime(testCase)
% [dev_global_time unit is measured]: count and value range, on either schema
v1 = struct('document_class', struct('class_name', 'element_epoch'), ...
    'base', struct('id', 'ee_dg', 'session_id', 's1'), ...
    'element_epoch', struct('epoch_clock', 'dev_local_time,dev_global_time', ...
        't0_t1', [0 738000.25; 10 738000.5]));
g = did2.validate.sourceCensus({v1}).dev_global_time;
verifyEqual(testCase, g.documents_read, 1);
verifyEqual(testCase, g.documents_stating, 1);
verifyEqual(testCase, g.readings, 1);
verifyEqual(testCase, g.t0_min, 738000.25);
verifyEqual(testCase, g.t1_max, 738000.5);
verifyEqual(testCase, g.datenum_sized, 1);
verifyEqual(testCase, g.seconds_sized, 0);
end

% ===================== the time model's schema ==============================

function testAnEpochTimeOnEachClock(testCase)
did2.unittest.helpers.timeModelSchema(testCase);
sid = did.ido.unique_id();
ep = entity(sid, 'epoch');
dev = entity(sid, 'device');
% [epoch device-clock reading]
t = did2.convert.epochTime(did2.document.idOf(ep), 'dev_local_time', 0, 930.34795, 'Owner', did2.document.idOf(dev), ...
    'SessionId', sid);
verifyEqual(testCase, t.document_class.class_name, 'time_reference');
verifyEqual(testCase, edge(t, 'frame_id'), {did2.document.idOf(ep)});
verifyEqual(testCase, edge(t, 'origin_id'), {did2.document.idOf(ep)});
verifyEqual(testCase, edge(t, 'clock_owner_id'), {did2.document.idOf(dev)});
verifyEqual(testCase, did2.document.blockOf(t, 'time_reference').value.('end').seconds, 930.34795);
% [origin relation on a time] (relayed, 2026-12-02): migration writes "within",
% RO:0002092 "happens during"
verifyEqual(testCase, did2.document.blockOf(t, 'time_reference').origin_relation.node, 'RO:0002092');
verifyEqual(testCase, did2.document.blockOf(t, 'time_reference').origin_relation.name, 'happens during');
did2.build.checkTimeOrigins(t, {ep, dev});   % relative_reading_owner, origin_acyclic
out = did2.convert.v1_to_v2({t}, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, 'the epoch time does not validate');
% the same (epoch, clock, owner) is the same document
t2 = did2.convert.epochTime(did2.document.idOf(ep), 'dev_local_time', 0, 930.34795, 'Owner', did2.document.idOf(dev), ...
    'SessionId', sid);
verifyEqual(testCase, did2.document.idOf(t2), did2.document.idOf(t));
t3 = did2.convert.epochTime(did2.document.idOf(ep), 'dev_local_time', 0, 930.34795, 'SessionId', sid);
verifyNotEqual(testCase, did2.document.idOf(t3), did2.document.idOf(t));
% [a date reading is an ISO date-time, zone only when known]: v1's datenum
d0 = 739312.668060123;
d1 = 739312.669297891;
y = did2.convert.epochTime(did2.document.idOf(ep), 'approx_exp_global_time', d0, d1, 'SessionId', sid);
verifyEqual(testCase, did2.document.blockOf(y, 'time_reference').value.start.datetime, '2024-03-01T16:02:00.394626');
verifyEmpty(testCase, edge(y, 'origin_id'));
verifyEqual(testCase, did2.document.blockOf(y, 'time_reference').clock_tolerance.seconds, 5);
r = did2.build.datetimeReading(did2.document.blockOf(y, 'time_reference').value.('end'));
verifyEqual(testCase, r.datenum, d1, 'the datenum does not read back exactly');
% [a date reading keeps its clock owner] (Jess Haley, 2026-12-02)
yo = did2.convert.epochTime(did2.document.idOf(ep), 'exp_global_time', d0, d1, 'Owner', did2.document.idOf(dev), ...
    'SessionId', sid);
verifyEqual(testCase, edge(yo, 'clock_owner_id'), {did2.document.idOf(dev)});
u = did2.convert.epochTime(did2.document.idOf(ep), 'utc', d0, d1, 'SessionId', sid);
verifyTrue(testCase, endsWith(did2.document.blockOf(u, 'time_reference').value.start.datetime, 'Z'));
% [dev_global_time unit is measured]: not migrated
[g, why] = did2.convert.epochTime(did2.document.idOf(ep), 'dev_global_time', 738000.25, 738000.5, ...
    'SessionId', sid);
verifyEmpty(testCase, g);
verifyEqual(testCase, why, 'dev_global_time');
end

function testEpochClockReferencesWriteTheEpochsTimes(testCase)
did2.unittest.helpers.timeModelSchema(testCase);
sid = did.ido.unique_id();
ep = did.ido.unique_id();
[refs, stats] = did2.convert.epochClockReferences(epochTable(), ep, sid, '2024-03-01T12:00:00.000Z');
verifyNumElements(testCase, refs, 2);
verifyTrue(testCase, all(cellfun(@(r) strcmp(r.document_class.class_name, 'time_reference'), refs)));
verifyEqual(testCase, stats.dev_global_time, 1);
verifyEqual(testCase, stats.refused, 1, 'dev_global_time is refused: its source is kept');
verifyEqual(testCase, edge(refs{1}, 'frame_id'), {ep});
verifyEqual(testCase, did2.document.blockOf(refs{1}, 'time_reference').value.start.seconds, 0);
verifyTrue(testCase, isfield(did2.document.blockOf(refs{2}, 'time_reference').value.start, 'datetime'));
end

function testTheSessionTimeIsOneDocumentAndFoldsTheAnchors(testCase)
did2.unittest.helpers.timeModelSchema(testCase);
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
sid = did.ido.unique_id();
a = did2.convert.sessionTime(sid, 'FoldedId', 'old_anchor_1');
b = did2.convert.sessionTime(sid, 'FoldedId', 'old_anchor_2');
verifyEqual(testCase, did2.document.idOf(a), did2.document.idOf(b), 'two writers wrote two session times');
% [shared times have content-derived ids]: session + clock
c = did2.convert.sessionTime(sid, 'Clock', 'dev_local_time');
verifyNotEqual(testCase, did2.document.idOf(c), did2.document.idOf(a));
verifyEqual(testCase, did2.document.idOf(did2.convert.sessionTime(sid, 'Clock', 'dev_local_time')), did2.document.idOf(c));
verifyEqual(testCase, edge(a, 'frame_id'), {sid});
verifyFalse(testCase, hasReading(a));
% "a frame alone is not a time": the session time is "within" the session
verifyEqual(testCase, did2.document.blockOf(a, 'time_reference').origin_relation.node, 'RO:0002092');
verifyEqual(testCase, did2.convert.originRelation('after').node, 'BFO:0000062');
verifyEqual(testCase, did2.convert.originRelation('before').node, 'BFO:0000063');
r = did2.convert.migrationReport('collect', {});
verifyTrue(testCase, isfield(r, 'folded_ids'), 'the folded ids are not in the migration report');
verifyEqual(testCase, sort({r.folded_ids.document_id}), {'old_anchor_1', 'old_anchor_2'});
verifyEqual(testCase, unique({r.folded_ids.replaced_by}), {did2.document.idOf(a)});
verifyEqual(testCase, r.counts.folded_ids, 2);
% v1_to_v2 keeps one copy and names it among both sources' outputs
out = did2.convert.v1_to_v2({a, b}, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
verifyNumElements(testCase, out.migrated, 1);
verifyEqual(testCase, out.source_outputs(1).output_ids, {did2.document.idOf(a)});
verifyEqual(testCase, out.source_outputs(2).output_ids, {did2.document.idOf(a)});
% and so does a batch pass's append (did2.convert.keepTimesOnce)
kept = did2.convert.keepTimesOnce([out.migrated, {did2.document(b)}]);
verifyNumElements(testCase, kept, 1);
e = did2.convert.epochDuringTime(sid, sid);
verifyFalse(testCase, hasReading(e));
end

function testTheViewReadsTheTimeModelAsTodaysShape(testCase)
% step 1's view, extended for step 3: an epoch names its devices' times
% again, a device's time on an epoch is that device's extent, a date framed
% by the session is an absolute_time_reference, and an inline time is an
% anchor of its own
did2.unittest.helpers.timeModelSchema(testCase);
sid = did.ido.unique_id();
ses = entity(sid, 'session');
ep = entity(sid, 'epoch');
dev = entity(sid, 'device');
x = did2.convert.epochTime(did2.document.idOf(ep), 'dev_local_time', 0, 12.5, 'Owner', did2.document.idOf(dev), ...
    'SessionId', sid);
within = did2.convert.originRelation();   % required on every time (#449)
onset = did2.build.timeReference('StartDatetime', '2024-05-30T09:00:00Z', ...
    'EndDatetime', '2024-05-30T10:00:00Z', 'Frame', did2.document.idOf(ses), 'SessionId', sid, ...
    'OriginRelation', within, 'Validate', false);
[v, n] = did2.convert.roundtrip.timeReferenceView({ep, x, onset}, {ses, dev});
verifyEqual(testCase, n, 2);
verifyEqual(testCase, edge(v{1}, 'time_reference_id'), {did2.document.idOf(x)}, ...
    'the epoch does not name its device''s time again');
verifyEqual(testCase, v{2}.document_class.class_name, 'relative_time_reference');
verifyEqual(testCase, edge(v{2}, 'referent_id'), {did2.document.idOf(dev)});
did2.unittest.helpers.verifyClock(testCase, v{2}.relative_time_reference.value.clock, 'dev_local_time');
verifyEqual(testCase, v{2}.relative_time_reference.value.duration.seconds, 12.5);
verifyEqual(testCase, v{3}.document_class.class_name, 'absolute_time_reference');
verifyEqual(testCase, v{3}.absolute_time_reference.value.start.source_value, '2024-05-30T09:00:00Z');
verifyEqual(testCase, v{3}.absolute_time_reference.value.start.utc, '2024-05-30T09:00:00Z');
verifyEqual(testCase, v{3}.absolute_time_reference.value.('end').source_value, '2024-05-30T10:00:00Z');
% "within" with no reading reads as v1's intervalDuring; "after" has no v1
% shape and is not placed
during = did2.convert.sessionTime(did2.document.idOf(ses));
after = did2.build.timeReference('Frame', did2.document.idOf(ses), 'SessionId', sid, ...
    'OriginRelation', did2.convert.originRelation('after'), 'Validate', false);
[q, nq] = did2.convert.roundtrip.timeReferenceView({during, after}, {ses});
verifyEqual(testCase, nq, 1);
verifyEqual(testCase, q{1}.relative_time_reference.value.relation.name, 'intervalDuring');
verifyEqual(testCase, edge(q{1}, 'referent_id'), {did2.document.idOf(ses)});
verifyEqual(testCase, q{2}.document_class.class_name, 'time_reference');
% a local date framed by the session keeps no utc
local = did2.build.timeReference('StartDatetime', '2024-05-30T09:00:00', 'Frame', did2.document.idOf(ses), ...
    'SessionId', sid, 'OriginRelation', within, 'Validate', false);
w = did2.convert.roundtrip.timeReferenceView({local}, {ses});
verifyEqual(testCase, w{1}.absolute_time_reference.value.start.source_value, '2024-05-30T09:00:00');
verifyFalse(testCase, isfield(w{1}.absolute_time_reference.value.start, 'utc'));
% an inline UTC time (image_stack's acquisition time)
ts = 739312.668060123;
iso = did2.convert.isoOfDatenum(ts, 'Z');
obs = did2.build.statement('observation', did2.document.idOf(dev), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'SessionId', sid, 'ValueKind', 'voltage', ...
    ... % R2 [a bare date-time has no frame and no origin relation]: no origin_relation
    'Fields', struct('time_reference', struct('value', struct('start', struct('datetime', iso)))), ...
    'Validate', false);
[z, m] = did2.convert.roundtrip.timeReferenceView({obs});
verifyEqual(testCase, m, 1);
verifyNumElements(testCase, z, 2);
verifyEqual(testCase, z{2}.document_class.class_name, 'absolute_time_reference');
verifyEqual(testCase, edge(z{1}, 'time_reference_id'), {z{2}.base.id});
verifyEqual(testCase, str2double(z{2}.absolute_time_reference.value.start.source_value), ts);
end

% ===================== helpers ==============================================

function et = epochTable()
d0 = 739312.668060123;
d1 = 739312.669297891;
et = struct('epochclock', {{'dev_local_time', 'exp_global_time', 'dev_global_time'}}, ...
    't0_t1', [0 d0 738000.25; 10 d1 738000.5]);
end

function tf = hasReading(t)
tr = did2.document.blockOf(t, 'time_reference');
tf = isfield(tr, 'value') ...
    && isstruct(tr.value) && isfield(tr.value, 'start') ...
    && isstruct(tr.value.start) && ~isempty(fieldnames(tr.value.start));
end

function e = entity(sid, type)
node = did2.build.vocabulary('entity_type', type);
name = sprintf('%s %s', type, did.ido.unique_id());
f = struct('type', did2.build.term(node, type), 'name', name, 'local_identifier', name);
e = did2.build.document('entity', f, 'SessionId', sid, 'Validate', false);
end

function ids = edge(doc, name)
ids = {};
if ~isfield(doc, 'depends_on'); return; end
for k = 1:numel(doc.depends_on)
    if strcmp(doc.depends_on(k).name, name)
        ids{end+1} = doc.depends_on(k).document_id; %#ok<AGROW>
    end
end
end
