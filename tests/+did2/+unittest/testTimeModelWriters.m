function tests = testTimeModelWriters
%TESTTIMEMODELWRITERS DID-matlab writes the time model's shape only on a
%   schema that declares it (step 3 of the time-model pass; did-schema #306).
%
%   Decided by Jess Haley (did-schema docs/plans/did_v2_go_forward_class_audit.md):
%   2026-11-30 [one time reference class], [frame lives on the time], [what a
%   time is measured from], [time readings have no clock term], [interval
%   ends are inclusive]; 2026-12-01 [epoch device-clock reading], [time fields
%   are value start and end], [a date reading is an ISO date-time, zone only
%   when known], [epoch date clocks fixed in the time-model pass]; 2026-12-02
%   [an epoch keeps a time per clock], [migration reports folded ids],
%   [dev_global_time unit is measured].
%
%   Two schemas:
%     TODAY'S (the loaded one, did-schema `main`): did2.schema.cache/
%       hasTimeModel is false, did2.convert.resolveTimeModel changes no
%       document (it only measures dev_global_time), did2.build.timeReference
%       refuses, today's builders build today's shape.
%     THE TIME MODEL'S (did2.unittest.helpers.timeModelSchema): the loaded
%       schema with did-schema #449's class JSON and the old time classes
%       removed, the shape recommended to the team. Today's writers still
%       build today's shape there (held, unvalidated, by did2.convert.v1_to_v2),
%       and did2.convert.resolveTimeModel writes each as a `time_reference`;
%       the round-trip view (did2.convert.roundtrip.timeReferenceView, step 1)
%       reads each back as the document it replaced.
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
c = did2.schema.cache.shared();
verifyFalse(testCase, c.hasTimeModel(), ...
    'did-schema main declares the time model: this test''s premise is out of date');
verifyError(testCase, @() did2.build.timeReference('Frame', did.ido.unique_id(), ...
    'StartSeconds', 0, 'SessionId', did.ido.unique_id()), 'did2:build:noTimeModel');
ref = did2.build.relativeTimeReference(did.ido.unique_id(), 'Clock', 'dev_local_time', ...
    'Start', 0, 'Duration', 10, 'SessionId', did.ido.unique_id(), 'Validate', false);
verifyEqual(testCase, ref.document_class.class_name, 'relative_time_reference');
end

function testThePassChangesNothingOnTodaysSchema(testCase)
b = batch(testCase);
[out, rep] = did2.convert.resolveTimeModel(b.result, 'Validate', false);
verifyFalse(testCase, rep.time_model_declared);
verifyEqual(testCase, rep.documents_inspected, numel(b.result.migrated));
verifyEqual(testCase, rep.converted, 0);
verifyEqual(testCase, numel(out.migrated), numel(b.result.migrated));
for k = 1:numel(out.migrated)
    verifyEqual(testCase, out.migrated{k}.toStruct(), b.result.migrated{k}.toStruct(), ...
        sprintf('document %d changed on today''s schema', k));
end
verifyEqual(testCase, out.source_outputs, b.result.source_outputs);
verifyEqual(testCase, out.time_model_fold, rep);
end

function testDevGlobalTimeIsMeasuredOnTodaysSchema(testCase)
% [dev_global_time unit is measured]: count and value range, on either schema
b = batch(testCase);
[~, rep] = did2.convert.resolveTimeModel(b.result, 'Validate', false);
verifyEqual(testCase, rep.dev_global_time_references, 1);
verifyEqual(testCase, rep.dev_global_time_start_min, 738000.25);
verifyEqual(testCase, rep.dev_global_time_start_max, 738000.25);
verifyEqual(testCase, rep.dev_global_time_end_max, 738000.5);
verifyEqual(testCase, rep.dev_global_time_datenum_sized, 1);
verifyEqual(testCase, rep.dev_global_time_seconds_sized, 0);
end

% ===================== the time model's schema ==============================

function testTodaysWritersAreHeldNotQuarantined(testCase)
did2.unittest.helpers.timeModelSchema(testCase);
sid = did.ido.unique_id();
ref = did2.build.relativeTimeReference(did.ido.unique_id(), 'Clock', 'dev_local_time', ...
    'Start', 0, 'Duration', 10, 'SessionId', sid, 'Validate', false);
verifyEqual(testCase, ref.document_class.class_name, 'relative_time_reference');
verifyEqual(testCase, ref.relative_time_reference.value.duration.seconds, 10);
verifyEqual(testCase, ref.relative_time_reference.value.clock.name, 'dev_local_time');
verifyNotEmpty(testCase, edge(ref, 'referent_id'));
out = did2.convert.v1_to_v2({ref}, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, 'today''s shape quarantined on the time model''s schema');
verifyEqual(testCase, numel(out.migrated), 1);
end

function testANewTimeValidates(testCase)
did2.unittest.helpers.timeModelSchema(testCase);
sid = did.ido.unique_id();
ep = entity(sid, 'epoch');
dev = entity(sid, 'device');
t = did2.build.timeReference('Frame', ep.base.id, 'Origin', ep.base.id, ...
    'ClockOwner', dev.base.id, 'StartSeconds', 0, 'EndSeconds', 930.34795, ...
    'SessionId', sid, 'Validate', false);
out = did2.convert.v1_to_v2({t}, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 1);
did2.build.checkTimeOrigins(t, {ep, dev});   % relative_reading_owner, origin_acyclic
end

function testEachReferenceIsWrittenAsTheDecidedTime(testCase)
did2.unittest.helpers.timeModelSchema(testCase);
b = batch(testCase);
[out, rep] = did2.convert.resolveTimeModel(b.result, 'Validate', true);
fprintf('\n--- time model: %d inspected, %d converted, %d left, %d folded ---\n', ...
    rep.documents_inspected, rep.converted, rep.left_in_todays_shape, ...
    rep.session_anchors_folded);
verifyTrue(testCase, rep.time_model_declared);
verifyEqual(testCase, rep.refused_invalid, 0);
docs = byId(out.migrated);

% [an epoch keeps a time per clock], [epoch device-clock reading]: the
% device's extent on the epoch, id kept
x = docs(b.ids.extent);
verifyEqual(testCase, x.document_class.class_name, 'time_reference');
verifyEqual(testCase, edge(x, 'frame_id'), {b.ids.epoch});
verifyEqual(testCase, edge(x, 'origin_id'), {b.ids.epoch});
verifyEqual(testCase, edge(x, 'clock_owner_id'), {b.ids.device});
verifyEqual(testCase, x.time_reference.value.start.seconds, 0);
verifyEqual(testCase, x.time_reference.value.('end').seconds, 930.34795);
verifyEmpty(testCase, edge(x, 'referent_id'));

% the epoch reading on the same clock gets the extent's device as its owner
a = docs(b.ids.reading);
verifyEqual(testCase, a.document_class.class_name, 'time_reference');
verifyEqual(testCase, edge(a, 'origin_id'), {b.ids.epoch});
verifyEqual(testCase, edge(a, 'clock_owner_id'), {b.ids.device});
verifyEqual(testCase, rep.owner_from_extent, 1);

% [a date reading is an ISO date-time, zone only when known]: Dab's
% exp_global_time, v1's datenum written to the microsecond, no zone, no origin
y = docs(b.ids.date);
verifyEqual(testCase, y.document_class.class_name, 'time_reference');
verifyEmpty(testCase, edge(y, 'origin_id'));
verifyEqual(testCase, edge(y, 'frame_id'), {b.ids.epoch});
verifyEqual(testCase, y.time_reference.value.start.datetime, '2024-03-01T16:02:00.394626');
verifyFalse(testCase, isfield(y.time_reference.value.start, 'zone') ...
    && ~isempty(y.time_reference.value.start.zone));
r0 = did2.build.datetimeReading(y.time_reference.value.start);
verifyEqual(testCase, r0.datenum, b.d0, 'the datenum does not read back exactly');
verifyFalse(testCase, r0.instant);
verifyEqual(testCase, y.time_reference.clock_tolerance.seconds, 5, 'approx_: the 5 s is kept');

% the session anchors fold into one session time; their ids are listed
verifyFalse(testCase, isKey(docs, b.ids.anchor1));
verifyFalse(testCase, isKey(docs, b.ids.anchor2));
verifyEqual(testCase, rep.session_anchors_folded, 2);
verifyEqual(testCase, rep.session_times_written, 1);
verifyNumElements(testCase, rep.folded_ids, 2);
st = rep.folded_ids(1).replaced_by;
verifyEqual(testCase, rep.folded_ids(2).replaced_by, st);
verifyEqual(testCase, sort({rep.folded_ids.document_id}), sort({b.ids.anchor1, b.ids.anchor2}));
s = docs(st);
verifyEqual(testCase, s.document_class.class_name, 'time_reference');
verifyEqual(testCase, edge(s, 'frame_id'), {b.ids.session});
verifyFalse(testCase, isfield(s.time_reference, 'value') && ~isempty(fieldnames(s.time_reference.value)) ...
    && isfield(s.time_reference.value, 'start') && ~isempty(fieldnames(s.time_reference.value.start)), ...
    'the session time has a reading');
verifyEqual(testCase, edge(docs(b.ids.obs1), 'time_reference_id'), {st});
verifyEqual(testCase, edge(docs(b.ids.obs2), 'time_reference_id'), {st});
verifyEqual(testCase, rep.referrers_retargeted, 2);
row = out.source_outputs(strcmp({out.source_outputs.id}, 'v1_obs1'));
verifyEqual(testCase, row.output_ids, {b.ids.obs1, st}, ...
    'the round-trip bookkeeping does not name the session time');
mr = did2.convert.migrationReport('collect', out.migrated);
verifyTrue(testCase, isfield(mr, 'folded_ids'), 'the migration report does not list the folded ids');
verifyTrue(testCase, all(ismember({b.ids.anchor1, b.ids.anchor2}, {mr.folded_ids.document_id})));

% [dev_global_time unit is measured]: not migrated
g = docs(b.ids.devGlobal);
verifyEqual(testCase, g.document_class.class_name, 'relative_time_reference');
verifyEqual(testCase, rep.left_by_reason.dev_global_time, 1);
verifyEqual(testCase, rep.left_in_todays_shape, 1);
verifyEqual(testCase, rep.converted, 4);   % extent, reading, date, session time

% the epoch keeps its edge (NOT DONE HERE: the inverses read it)
verifyEqual(testCase, edge(docs(b.ids.epoch), 'time_reference_id'), {b.ids.extent});
end

function testEveryConvertedTimeReadsBackAsTheDocumentItReplaced(testCase)
% step 1's view (did2.convert.roundtrip.timeReferenceView), which every
% round-trip inverse reads through (roundtrip.check, batchContext)
did2.unittest.helpers.timeModelSchema(testCase);
b = batch(testCase);
before = byId(b.result.migrated);
out = did2.convert.resolveTimeModel(b.result, 'Validate', true);
bodies = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
[viewed, n] = did2.convert.roundtrip.timeReferenceView(bodies);
verifyEqual(testCase, n, 4);
after = byId(viewed);
for id = {b.ids.extent, b.ids.reading, b.ids.date}
    o = before(id{1});
    v = after(id{1});
    verifyEqual(testCase, v.document_class.class_name, 'relative_time_reference', id{1});
    verifyEqual(testCase, edge(v, 'referent_id'), edge(o, 'referent_id'), ...
        sprintf('%s: the referent does not read back', id{1}));
    ov = o.relative_time_reference.value;
    vv = v.relative_time_reference.value;
    verifyEqual(testCase, did2.build.vocabularyHandle('clock', vv.clock), ...
        did2.build.vocabularyHandle('clock', ov.clock), id{1});
    verifyEqual(testCase, vv.start.seconds, ov.start.seconds, id{1});
    if isfield(ov, 'duration')
        verifyEqual(testCase, vv.duration.seconds, ov.duration.seconds, id{1});
    end
    if isfield(ov, 'end')
        verifyEqual(testCase, vv.('end').seconds, ov.('end').seconds, id{1});
    end
end
% a session time reads as the session anchor each statement named
st = edge(after(b.ids.obs1), 'time_reference_id');
s = after(st{1});
verifyEqual(testCase, s.relative_time_reference.value.relation.name, 'intervalDuring');
verifyEqual(testCase, edge(s, 'referent_id'), {b.ids.session});
end

% ===================== helpers ==============================================

function b = batch(testCase) %#ok<INUSD>
% one session S, one epoch E of S, one device D. E holds D's extent on the
% device clock (epochMint's shape: referent D); a reading on the same clock
% names E (resolveEpochProbemap's element_epoch anchor); a date clock on E
% (epochClockReferences' shape, v1's datenum kept in seconds, approx_); two
% session anchors (jSessionAnchor), each named by one observation; and a
% dev_global_time reference.
sec = struct('node', 'om:second-Time', 'name', 'second');
S = entity('', 'session');
sid = S.base.id;
D = entity(sid, 'device');
X = did2.build.relativeTimeReference(D.base.id, 'Clock', 'dev_local_time', ...
    'Start', 0, 'StartSourceValue', 0, 'StartSourceUnit', sec, 'StartApproximate', false, ...
    'Duration', 930.34795, 'DurationSourceValue', 930.34795, 'DurationSourceUnit', sec, ...
    'DurationApproximate', false, 'SessionId', sid, 'Validate', false);
E = entity(sid, 'epoch', {'time_reference_id', X.base.id});
A = did2.build.relativeTimeReference(E.base.id, 'Clock', 'dev_local_time', ...
    'Start', 0, 'StartSourceValue', 0, 'StartSourceUnit', sec, 'StartApproximate', false, ...
    'End', 930.34795, 'EndSourceValue', 930.34795, 'EndSourceUnit', sec, ...
    'EndApproximate', false, 'SessionId', sid, 'Validate', false);
d0 = 739312.668060123;
d1 = 739312.669297891;
Y = did2.build.relativeTimeReference(E.base.id, 'Clock', 'exp_global_time', ...
    'Start', d0, 'StartSourceValue', d0, 'StartSourceUnit', sec, 'StartApproximate', false, ...
    'Duration', d1 - d0, 'DurationSourceValue', d1 - d0, 'DurationSourceUnit', sec, ...
    'DurationApproximate', false, 'ClockTolerance', 5, 'SessionId', sid, 'Validate', false);
G = did2.build.relativeTimeReference(D.base.id, 'Clock', 'dev_global_time', ...
    'Start', 738000.25, 'Duration', 0.25, 'SessionId', sid, 'Validate', false);
A1 = did2.build.relativeTimeReference(sid, 'Relation', 'intervalDuring', 'SessionId', sid, 'Validate', false);
A2 = did2.build.relativeTimeReference(sid, 'Relation', 'intervalDuring', 'SessionId', sid, 'Validate', false);
O1 = did2.build.statement('observation', D.base.id, 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'SessionId', sid, 'ValueKind', 'voltage', ...
    'TimeReferenceIds', {A1.base.id});
O2 = did2.build.statement('observation', D.base.id, 'voltage', ...
    did2.build.valueCell('voltage', 0.02), 'SessionId', sid, 'ValueKind', 'voltage', ...
    'TimeReferenceIds', {A2.base.id});
docsIn = {S, D, X, E, A, Y, G, A1, A2, O1, O2};
b.result = struct();
b.result.migrated = cellfun(@(s) did2.document(s), docsIn, 'UniformOutput', false);
b.result.source_outputs = struct('input_index', {1, 2}, 'id', {'v1_obs1', 'v1_obs2'}, ...
    'class_name', {'subjectmeasurement', 'subjectmeasurement'}, 'done', {true, true}, ...
    'carried', {false, false}, 'output_ids', {{O1.base.id, A1.base.id}, {O2.base.id, A2.base.id}});
b.result.summary = struct('migrated_count', numel(docsIn));
b.d0 = d0;
b.ids = struct('session', sid, 'device', D.base.id, 'epoch', E.base.id, ...
    'extent', X.base.id, 'reading', A.base.id, 'date', Y.base.id, ...
    'devGlobal', G.base.id, 'anchor1', A1.base.id, 'anchor2', A2.base.id, ...
    'obs1', O1.base.id, 'obs2', O2.base.id);
end

function e = entity(sid, type, edges)
node = did2.build.vocabulary('entity_type', type);
name = sprintf('%s %s', type, did.ido.unique_id());
f = struct('type', did2.build.term(node, type), 'name', name, 'local_identifier', name);
id = did.ido.unique_id();
if isempty(sid); sid = id; end
args = {'SessionId', sid, 'Id', id, 'Validate', false};
if nargin > 2; args = [args, {'Edges', edges}]; end
e = did2.build.document('entity', f, args{:});
end

function m = byId(docs)
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(docs)
    d = docs{k};
    if isa(d, 'did2.document'); d = d.toStruct(); end
    m(char(d.base.id)) = d;
end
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
