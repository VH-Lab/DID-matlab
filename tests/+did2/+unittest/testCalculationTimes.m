function tests = testCalculationTimes
%TESTCALCULATIONTIMES did2.convert.resolveCalculationTimes: a calculation's
%   time is the epoch its inputs' data come from.
%
%   Decided by Jess Haley, 2026-12-27 [a calculation's time is its data's
%   extent] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#741): "a calculation's time is the stretch of data it
%   was computed from, framed by the epoch(s) its inputs come from". #741:
%   "Where the inputs' extent cannot be found, the migration report lists the
%   calculation."
%
%   Each test builds a small batch of v2 documents the way the writers make
%   them (did2.build.statement, did2.convert.sessionTime,
%   did2.convert.epochDuringTime, an epoch entity as epochMint mints it) and
%   runs the pass on it. Every report check starts with the denominators
%   (documents_inspected, calculations_seen, on_session_time).
%
%   Run with:  results = runtests('did2.unittest.testCalculationTimes');
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function setup(testCase)
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
end

% ===================== re-framed ===========================================

function testACalculationTakesItsInputsEpoch(testCase)
% one input, framed during epoch E1: the calculation takes that same time
docs = [base(), {epochEntity(EP1(), 't00001'), duringEpoch(EP1()), ...
    calc('in_1', {}, idOf(duringEpoch(EP1()))), ...
    calc('calc_1', {'in_1'}, idOf(sessionTimeDoc()))}];
[out, rep] = runPass(testCase, docs);
verifyEqual(testCase, rep.documents_inspected, numel(docs));
verifyEqual(testCase, rep.calculations_seen, 2);
verifyEqual(testCase, rep.already_framed, 1);
verifyEqual(testCase, rep.on_session_time, 1);
verifyEqual(testCase, rep.reframed, 1);
verifyEqual(testCase, rep.reframed_input_time, 1);
verifyEqual(testCase, rep.not_found, 0);
verifyEqual(testCase, rep.times_added, 0, 'the input''s own time was reused');
verifyEqual(testCase, timesOf(find1(testCase, out, 'calc_1')), {idOf(duringEpoch(EP1()))});
verifyEqual(testCase, timesOf(find1(testCase, out, 'in_1')), {idOf(duringEpoch(EP1()))}, ...
    'an input already framed by its epoch is not touched');
verifyEmpty(testCase, did2.convert.migrationReport('inputsNotFound', 'calc_1'));
end

function testAChainIsFramedThroughItsMiddle(testCase)
% calc_2 <- calc_1 <- in_1 (epoch E1): both calculations on the session's
% time are framed by E1
docs = [base(), {epochEntity(EP1(), 't00001'), duringEpoch(EP1()), ...
    calc('in_1', {}, idOf(duringEpoch(EP1()))), ...
    calc('calc_1', {'in_1'}, idOf(sessionTimeDoc())), ...
    calc('calc_2', {'calc_1'}, idOf(sessionTimeDoc()))}];
[out, rep] = runPass(testCase, docs);
verifyEqual(testCase, rep.documents_inspected, numel(docs));
verifyEqual(testCase, rep.calculations_seen, 3);
verifyEqual(testCase, rep.on_session_time, 2);
verifyEqual(testCase, rep.reframed, 2);
verifyEqual(testCase, rep.not_found, 0);
verifyEqual(testCase, timesOf(find1(testCase, out, 'calc_2')), {idOf(duringEpoch(EP1()))});
% a re-run changes nothing: both are framed now
[~, rep2] = did2.convert.resolveCalculationTimes(out, 'Validate', false, ...
    'TargetVersion', 'did_v2');
verifyEqual(testCase, rep2.calculations_seen, 3);
verifyEqual(testCase, rep2.on_session_time, 0);
verifyEqual(testCase, rep2.already_framed, 3);
verifyEqual(testCase, rep2.reframed, 0);
end

function testTwoInputsWithDifferentTimesOnOneEpochAreDuringTheEpoch(testCase)
% two inputs on epoch E1, one during it and one on its device clock with a
% reading: the calculation is framed during E1 (the batch's one time during
% E1, not added again), and the readings are counted as not combined
clockTime = did2.convert.epochTime(EP1(), 'dev_local_time', 0, 12, ...
    'SessionId', SID(), 'CreationTimestamp', TS());
assert(~isempty(clockTime), 'the epoch clock time fixture did not build');
docs = [base(), {epochEntity(EP1(), 't00001'), clockTime, ...
    calc('in_1', {}, idOf(clockTime)), ...
    calc('in_2', {}, idOf(sessionTimeDoc())), ...
    calc('calc_1', {'in_1', 'in_2'}, idOf(sessionTimeDoc()))}];
% in_2 is itself on the session's time with no input: not found, so calc_1
% is not found either (its input's extent was not found)
[out, rep] = runPass(testCase, docs);
verifyEqual(testCase, rep.on_session_time, 2);
verifyEqual(testCase, rep.reframed, 0);
verifyEqual(testCase, rep.not_found, 2);
verifyEqual(testCase, rep.not_found_no_input, 1);
verifyEqual(testCase, rep.not_found_input_unresolved, 1);
verifyEqual(testCase, timesOf(find1(testCase, out, 'calc_1')), {idOf(sessionTimeDoc())});
% now with in_2 during E1 (its time in the batch, as a migrated input's time
% is; an input whose time is not in the batch is not found): calc_1 is
% framed during E1
docs{end - 1} = calc('in_2', {}, idOf(duringEpoch(EP1())));
docs{end + 1} = duringEpoch(EP1());
did2.convert.migrationReport('begin');
[out, rep] = runPass(testCase, docs);
verifyEqual(testCase, rep.on_session_time, 1);
verifyEqual(testCase, rep.reframed, 1);
verifyEqual(testCase, rep.reframed_epoch_during, 1);
verifyEqual(testCase, rep.epoch_readings_not_combined, 1);
verifyEqual(testCase, rep.times_added, 0, 'the time during E1 is already in the batch');
verifyEqual(testCase, timesOf(find1(testCase, out, 'calc_1')), {idOf(duringEpoch(EP1()))});
verifyEqual(testCase, countId(out, idOf(duringEpoch(EP1()))), 1, ...
    'the epoch''s time is in the batch once');
end

function testAV1InputNamesItsEpochByItsEpochString(testCase)
% a v1 document handed on (no time of its own) names its epoch by its
% (session, epoch string) pair
pres = v1Presentation('pres_1', 't00003');
docs = [base(), {epochEntity(EP1(), 't00003'), ...
    calc('calc_1', {'pres_1'}, idOf(sessionTimeDoc()))}];
[out, rep] = runPass(testCase, docs, {pres});
verifyEqual(testCase, rep.documents_inspected, numel(docs) + 1);
verifyEqual(testCase, rep.on_session_time, 1);
verifyEqual(testCase, rep.reframed, 1);
verifyEqual(testCase, rep.reframed_epoch_during, 1);
verifyEqual(testCase, rep.times_added, 1);
verifyEqual(testCase, timesOf(find1(testCase, out, 'calc_1')), {idOf(duringEpoch(EP1()))});
end

% ===================== not found, listed ===================================

function testAnInputDuringTheSessionIsListed(testCase)
docs = [base(), {calc('obs_1', {}, idOf(sessionTimeDoc()), 'observation'), ...
    calc('calc_1', {'obs_1'}, idOf(sessionTimeDoc()))}];
[out, rep] = runPass(testCase, docs);
verifyEqual(testCase, rep.on_session_time, 1, 'an observation is not a calculation');
verifyEqual(testCase, rep.not_found, 1);
verifyEqual(testCase, rep.not_found_input_session, 1);
verifyEqual(testCase, rep.not_found_ids, {'calc_1'});
verifyEqual(testCase, timesOf(find1(testCase, out, 'calc_1')), {idOf(sessionTimeDoc())});
listed = did2.convert.migrationReport('inputsNotFound', 'calc_1');
verifyNumElements(testCase, listed, 1);
verifyEqual(testCase, listed.input, 'the extent of its inputs'' data');
verifySubstring(testCase, listed.reason, 'framed during the session');
end

function testInputsFromTwoEpochsAreFramedByBoth(testCase)
% [a calculation's time is its data's extent]: "framed by the epoch(s) its
% inputs come from": one time whose frame lists both epochs, sorted, with no
% reading (rule reading_one_epoch_frame), shared by the calculations over them
docs = [base(), {epochEntity(EP1(), 't00001'), epochEntity(EP2(), 't00002'), ...
    duringEpoch(EP1()), duringEpoch(EP2()), ...
    calc('in_1', {}, idOf(duringEpoch(EP1()))), ...
    calc('in_2', {}, idOf(duringEpoch(EP2()))), ...
    calc('calc_1', {'in_2', 'in_1'}, idOf(sessionTimeDoc())), ...
    calc('calc_2', {'in_1', 'in_2'}, idOf(sessionTimeDoc())), ...
    calc('calc_3', {'calc_1'}, idOf(sessionTimeDoc()))}];
[out, rep] = runPass(testCase, docs);
verifyEqual(testCase, rep.on_session_time, 3);
verifyEqual(testCase, rep.reframed, 3);
verifyEqual(testCase, rep.reframed_several_epochs, 2);
verifyEqual(testCase, rep.reframed_input_time, 1, 'calc_3 takes its input''s time');
verifyEqual(testCase, rep.not_found, 0);
verifyEqual(testCase, rep.times_added, 1, 'one time for the two epochs, shared');
verifyFalse(testCase, isfield(rep, 'not_found_several_epochs'));
t1 = timesOf(find1(testCase, out, 'calc_1'));
verifyNumElements(testCase, t1, 1);
verifyEqual(testCase, timesOf(find1(testCase, out, 'calc_2')), t1);
verifyEqual(testCase, timesOf(find1(testCase, out, 'calc_3')), t1);
tm = find1(testCase, out, t1{1});
verifyEqual(testCase, depsOf(tm, 'frame_id'), sort({EP1(), EP2()}), 'the frame lists both, sorted');
blk = did2.document.blockOf(tm, 'time_reference');
verifyFalse(testCase, isfield(blk, 'value') && isstruct(blk.value) && ...
    ((isfield(blk.value, 'start') && isstruct(blk.value.start) && ~isempty(fieldnames(blk.value.start))) || ...
     (isfield(blk.value, 'end') && isstruct(blk.value.end) && ~isempty(fieldnames(blk.value.end)))), ...
    'a time framed by several epochs carries no reading');
verifyEmpty(testCase, did2.convert.migrationReport('inputsNotFound', 'calc_1'));
% run again: nothing on the session's time, nothing added
[~, rep2] = did2.convert.resolveCalculationTimes(out, 'Validate', false, ...
    'TargetVersion', 'did_v2');
verifyEqual(testCase, rep2.on_session_time, 0);
verifyEqual(testCase, rep2.already_framed, 5);
verifyEqual(testCase, rep2.times_added, 0);
end

function testNoInputAndAnAbsentInputAreListed(testCase)
docs = [base(), {calc('calc_1', {}, idOf(sessionTimeDoc())), ...
    calc('calc_2', {'not_here'}, idOf(sessionTimeDoc()))}];
[~, rep] = runPass(testCase, docs);
verifyEqual(testCase, rep.on_session_time, 2);
verifyEqual(testCase, rep.not_found, 2);
verifyEqual(testCase, rep.not_found_no_input, 1);
verifyEqual(testCase, rep.not_found_input_absent, 1);
verifyNumElements(testCase, did2.convert.migrationReport('inputsNotFound', 'calc_1'), 1);
verifyNumElements(testCase, did2.convert.migrationReport('inputsNotFound', 'calc_2'), 1);
end

function testAnEmptyBatchRanWithEveryCounterAtZero(testCase)
[out, rep] = did2.convert.resolveCalculationTimes(struct('migrated', {{}}), ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyTrue(testCase, rep.ran);
verifyEqual(testCase, rep.documents_inspected, 0);
verifyEqual(testCase, rep.calculations_seen, 0);
verifyEqual(testCase, out.calculation_time_fold, rep);
end

% ===================== fixtures ============================================

function [out, rep] = runPass(testCase, docs, extra)
%RUNPASS The documents through v1_to_v2 (validation off: these tests assert
%   the transform), then any EXTRA document appended as it is (a v1 body
%   handed on), then the pass.
out = did2.convert.v1_to_v2(docs, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, 'v1_to_v2 quarantined a fixture');
verifyEqual(testCase, numel(out.migrated), numel(docs), 'a fixture document was not kept');
if nargin > 2
    for k = 1:numel(extra)
        out.migrated{end+1} = did2.document(extra{k});
    end
end
[out, rep] = did2.convert.resolveCalculationTimes(out, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyTrue(testCase, rep.ran);
verifyTrue(testCase, rep.time_model, 'the loaded schema declares the time model');
end

function c = base()
c = {sessionEntity(), sessionTimeDoc()};
end

function id = SID()
id = 'sess_0001';
end

function t = TS()
t = '2024-06-01T12:00:00.000Z';
end

function id = EP1()
id = 'epochdoc_000001';
end

function id = EP2()
id = 'epochdoc_000002';
end

function e = sessionEntity()
e = did2.build.document('entity', struct('type', struct('node', ...
    did2.build.vocabulary('entity_type', 'session'), 'name', 'session'), ...
    'local_identifier', 'session one'), ...
    'Id', SID(), 'SessionId', SID(), 'CreationTimestamp', TS(), 'Validate', false);
end

function e = epochEntity(id, lid)
% as did2.convert.epochMint mints it: type EMPTY:0000383 by node
t = did2.convert.registeredTerm(did2.build.vocabulary('entity_type', 'epoch'), ...
    'recording epoch');
e = did2.build.document('entity', struct('type', t, 'local_identifier', lid), ...
    'Id', id, 'SessionId', SID(), 'CreationTimestamp', TS(), 'Validate', false);
end

function t = sessionTimeDoc()
t = did2.convert.sessionTime(SID());
end

function t = duringEpoch(epochId)
t = did2.convert.epochDuringTime(epochId, SID());
end

function d = calc(id, inputs, timeId, direction)
%CALC A statement about element elem_1 (value kind `time`, in a body), timed
%   by TIMEID; a calculation (with its INPUTS) unless DIRECTION says otherwise.
if nargin < 4; direction = 'calculation'; end
args = {'ValueKind', 'time', 'DataBody', true, 'TimeReferenceIds', {timeId}, ...
    'SessionId', SID(), 'CreationTimestamp', TS(), 'Id', id, 'Validate', false};
if strcmp(direction, 'calculation') && ~isempty(inputs)
    args = [args, {'InputIds', inputs}];
end
d = did2.build.statement(direction, 'elem_1', ...
    did2.convert.registeredTerm('GO:0001508', 'action potential'), [], args{:});
end

function v1 = v1Presentation(id, epochString)
% a did_v1 stimulus_presentation as NDI writes it, handed on by pass 1: its
% epoch is its `epochid` mixin
v1 = struct();
v1.document_class = struct('class_name', 'stimulus_presentation', ...
    'class_version', '1.0.0', ...
    'superclasses', [struct('class_name', 'base', 'class_version', '1.0.0'), ...
                     struct('class_name', 'epochid', 'class_version', '1.0.0')]);
v1.depends_on = struct('name', {'stimulus_element_id'}, 'value', {'stim_1'});
v1.base = struct('id', id, 'session_id', SID(), 'name', '', 'datestamp', TS());
v1.epochid = struct('epochid', epochString);
v1.stimulus_presentation = struct('presentation_order', 1, 'presentations', struct());
end

function id = idOf(d)
id = char(did2.document.idOf(d));
end

function d = find1(testCase, out, id)
d = [];
for k = 1:numel(out.migrated)
    if strcmp(idOf(out.migrated{k}), id)
        d = out.migrated{k};
        if isa(d, 'did2.document'); d = d.toStruct(); end
        return;
    end
end
verifyFail(testCase, sprintf('no document %s in the batch', id));
end

function n = countId(out, id)
n = 0;
for k = 1:numel(out.migrated)
    if strcmp(idOf(out.migrated{k}), id); n = n + 1; end
end
end

function t = timesOf(b)
t = depsOf(b, 'time_reference_id');
end

function t = depsOf(b, name)
t = {};
if ~isstruct(b) || ~isfield(b, 'depends_on'); return; end
d = b.depends_on;
if isstruct(d); d = num2cell(d(:)'); end
for k = 1:numel(d)
    e = d{k};
    if ~isstruct(e) || ~strcmp(char(e.name), name); continue; end
    for f = {'document_id', 'value'}
        if isfield(e, f{1}) && ~isempty(e.(f{1}))
            t{end+1} = char(e.(f{1})); %#ok<AGROW>
            break;
        end
    end
end
end
