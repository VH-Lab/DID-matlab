function [result, report] = resolveCalculationTimes(result, options)
%RESOLVECALCULATIONTIMES Frame each migrated calculation by the epoch its
%   inputs' data come from, in place of "during the session".
%
%   [RESULT, REPORT] = did2.convert.resolveCalculationTimes(RESULT) reads the
%   batch RESULT (did2.convert.v1_to_v2's, after the other batch passes) and
%   re-points the `time_reference_id` of every calculation that pass 1 timed
%   "during the session" (migrators_j/private/jCalculation, jSessionAnchor)
%   at the time of the data it was computed from. REPORT is also attached as
%   RESULT.calculation_time_fold.
%
%   Decided by Jess Haley, 2026-12-27 [a calculation's time is its data's
%   extent] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#741): "a calculation's time is the stretch of data it
%   was computed from, framed by the epoch(s) its inputs come from; the date
%   the computation ran is in the write's provenance, with no new field."
%   #741: "Migrated calculations take the extent of their inputs' data,
%   framed by the inputs' epochs, in place of the session anchor. Where the
%   inputs' extent cannot be found, the migration report lists the
%   calculation."
%
%   WHAT A CALCULATION'S INPUTS SAY. Each `input_id` of a calculation is
%   followed, in the final batch:
%     - a calculation still timed "during the session" is resolved first (its
%       own inputs, recursively; a loop is not resolved);
%     - any other document with a `time_reference_id` gives its times; each
%       time's `frame_id` must name epoch entities of the batch (type
%       EMPTY:0000383 "recording epoch", read by node);
%     - a document with no time (a v1 document handed on, such as a
%       stimulus_presentation the DID pass hands to NDI's second pass) gives
%       its epoch through its v1 `epochid` (did2.convert.epochIndex, the
%       (session, epoch string) pair; never the string alone).
%   When every input gives epochs and together they name ONE epoch, the
%   calculation is re-framed:
%     - by the inputs' own time, when every input has one and it is the same
%       time (the extent of the data is then that time, reading included);
%     - else by the epoch's one time with no reading, "during the epoch"
%       (did2.convert.epochDuringTime, shared by id). Inputs whose times
%       carry readings that differ are not combined into one reading here:
%       they are counted (`epoch_readings_not_combined`) and the calculation
%       is still framed by its epoch.
%
%   NOT FOUND, LISTED. A calculation is left on the session's time and listed
%   in the run's migration report (did2.convert.migrationReport
%   'inputNotFound', input "the extent of its inputs' data", with the reason)
%   and counted by reason, when:
%     - it names no input                               (not_found_no_input)
%     - an input is not in the batch                    (not_found_input_absent)
%     - an input's time is framed by the session        (not_found_input_session)
%     - an input's time is framed by something that is not an epoch
%                                                       (not_found_input_other_frame)
%     - an input has no time and names no epoch it can be resolved to
%                                                       (not_found_input_no_time)
%     - an input calculation's own extent was not found (not_found_input_unresolved)
%     - its inputs loop back to it                      (not_found_cycle)
%   SEVERAL EPOCHS. When the inputs name several epochs (and do not all share
%   one time), the calculation is framed by one time whose `frame_id` lists them all, sorted ("framed by
%   the epoch(s) its inputs come from"; time_reference.json `frame_id` is
%   `multiple`), with no reading: rule reading_one_epoch_frame refuses a
%   reading on a time framed by several epochs, so the inputs' readings are
%   not carried onto it (counted in `epoch_readings_not_combined`). Its id
%   is a pure function of the sorted epoch ids (`reframed_several_epochs`).
%
%   A calculation that is not on the session's time (a stimulus response
%   framed by its epoch, spike times) is not touched (`already_framed`).
%   A re-run changes nothing: every calculation it re-framed is already
%   framed.
%
%   ---------------------------------------------------------------------
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   BATCH-PASS-CONSUMES: NONE -- it migrates no did_v1 class: it re-points
%       the time edge of calculations pass 1 already built
%   BATCH-PASS-EMITS: NONE -- the "during the epoch" time it may add is the
%       epoch's shared time (did2.convert.epochDuringTime), credited to its
%       writers
%   ---------------------------------------------------------------------
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py).
%   BATCH-PASS-READS: calculation, observation(input of a calculation),
%       time_reference, entity(epoch), entity(session),
%       did_v1(input of a calculation)
%   BATCH-PASS-ADDS: time_reference(epoch during),
%       time_reference(during several epochs)
%   BATCH-PASS-CHANGES: calculation(time_reference_id edge re-pointed)
%   BATCH-PASS-REMOVES: NONE -- the session's shared time stays (other
%       documents name it)
%
%   REPORT (also RESULT.calculation_time_fold), denominators first:
%     documents_inspected, documents_unreadable, calculations_seen,
%     already_framed, on_session_time (the denominator of what follows),
%     reframed, reframed_input_time, reframed_epoch_during,
%     reframed_several_epochs,
%     epoch_readings_not_combined, not_found, not_found_no_input,
%     not_found_input_absent, not_found_input_session,
%     not_found_input_other_frame, not_found_input_no_time,
%     not_found_input_unresolved, not_found_cycle,
%     rebuild_quarantined, times_added, reframed_ids and not_found_ids (each
%     at most 50), migrated_before, migrated_after, time_model, ran.
%
%   Options (name-value): Validate (default true: the re-pointed
%   calculations and the times added go back through did2.convert.v1_to_v2;
%   one that does not validate is kept as it was, counted and listed),
%   SchemaCache ([]), TargetVersion ('did_v2').
%
%   See also did2.convert.epochDuringTime, did2.convert.sessionTime,
%            did2.convert.epochIndex, did2.convert.migrationReport.
arguments
    result (1,1) struct
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.TargetVersion (1,:) char {mustBeMember(options.TargetVersion, {'did_v2'})} = 'did_v2'
end
report = struct( ...
    'documents_inspected',         0, ...
    'documents_unreadable',        0, ...
    'calculations_seen',           0, ...
    'already_framed',              0, ...
    'on_session_time',             0, ...
    'reframed',                    0, ...
    'reframed_input_time',         0, ...
    'reframed_epoch_during',       0, ...
    'reframed_several_epochs',     0, ...
    'epoch_readings_not_combined', 0, ...
    'not_found',                   0, ...
    'not_found_no_input',          0, ...
    'not_found_input_absent',      0, ...
    'not_found_input_session',     0, ...
    'not_found_input_other_frame', 0, ...
    'not_found_input_no_time',     0, ...
    'not_found_input_unresolved',  0, ...
    'not_found_cycle',             0, ...
    'rebuild_quarantined',         0, ...
    'times_added',                 0, ...
    'reframed_ids',                {{}}, ...
    'not_found_ids',               {{}}, ...
    'migrated_before',             0, ...
    'migrated_after',              0, ...
    'time_model',                  false, ...
    'ran',                         false);
result.calculation_time_fold = report;
if ~isfield(result, 'migrated') || isempty(result.migrated)
    report.ran = true;
    result.calculation_time_fold = report;
    return;
end
docs = reshape(result.migrated, 1, []);
n = numel(docs);
report.ran = true;
report.documents_inspected = n;
report.migrated_before = n;
report.migrated_after = n;
report.time_model = did2.convert.timeModel(options.SchemaCache);
if ~report.time_model
    % no `time_reference` class: no session time and no epoch time to read
    result.calculation_time_fold = report;
    return;
end

% --- read every document once ----------------------------------------------
bodies = cell(1, n);
ids = repmat({''}, 1, n);
for k = 1:n
    try
        s = docs{k};
        if isa(s, 'did2.document'); s = s.toStruct(); end
        bodies{k} = s;
        ids{k} = char(did2.document.idOf(s));
    catch
        bodies{k} = [];
        report.documents_unreadable = report.documents_unreadable + 1;
    end
end
byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:n
    if ~isempty(ids{k}) && ~isKey(byId, ids{k})
        byId(ids{k}) = k;
    end
end

% --- the calculations, and which of them are on the session's time -----------
kindCache = options.SchemaCache;   % a named calculator is read by its superclasses
if isempty(kindCache)
    kindCache = did2.schema.cache.shared();
end
isCalc = false(1, n);
sessionOfCalc = repmat({''}, 1, n);   % the session the session time frames
for k = 1:n
    if ~isCalculation(bodies{k}, kindCache); continue; end
    isCalc(k) = true;
    report.calculations_seen = report.calculations_seen + 1;
    sid = sessionTimeFrame(bodies{k}, bodies, byId);
    if isempty(sid)
        report.already_framed = report.already_framed + 1;
    else
        sessionOfCalc{k} = sid;
        report.on_session_time = report.on_session_time + 1;
    end
end
onSession = find(~cellfun(@isempty, sessionOfCalc));
if isempty(onSession)
    result.calculation_time_fold = report;
    return;
end

% --- resolve each one's inputs ------------------------------------------------
st = struct();
st.bodies = bodies;
st.ids = ids;
st.byId = byId;
st.sessionOfCalc = sessionOfCalc;
st.memo = containers.Map('KeyType', 'char', 'ValueType', 'any');
st.visiting = containers.Map('KeyType', 'char', 'ValueType', 'logical');
st.epochIdx = [];   % built on first need (a v1 input with no time)
st.result = result;
st.cache = options.SchemaCache;
plans = cell(1, n);
for k = onSession
    [plans{k}, st] = resolveCalc(k, st);
end

% --- build the times and the re-pointed calculations ---------------------------
newTimes = containers.Map('KeyType', 'char', 'ValueType', 'any');
edited = {};
editedIdx = [];
for k = onSession
    p = plans{k};
    if ~p.ok
        report = countNotFound(report, p.cat);
        report.not_found_ids = capped(report.not_found_ids, ids{k});
        did2.convert.migrationReport('inputNotFound', ids{k}, classNameOf(bodies{k}), ...
            'the extent of its inputs'' data', [p.why ...
            '; it stays framed during the session ([a calculation''s time is its data''s extent])']);
        continue;
    end
    if p.readingsNotCombined
        report.epoch_readings_not_combined = report.epoch_readings_not_combined + 1;
    end
    if ~isempty(p.newTime) && ~isKey(byId, p.timeId) && ~isKey(newTimes, p.timeId)
        newTimes(p.timeId) = p.newTime;
    end
    edited{end+1} = repointTime(bodies{k}, sessionTimeIdOf(bodies{k}), p.timeId); %#ok<AGROW>
    editedIdx(end+1) = k; %#ok<AGROW>
end
if isempty(editedIdx)
    result.calculation_time_fold = report;
    return;
end

% the times first: a calculation whose time did not build keeps its old time
builtTimes = containers.Map('KeyType', 'char', 'ValueType', 'any');
timeKeys = keys(newTimes);
if ~isempty(timeKeys)
    tout = did2.convert.v1_to_v2(values(newTimes, timeKeys), ...
        'Validate', options.Validate, 'SchemaCache', options.SchemaCache, ...
        'TargetVersion', options.TargetVersion);
    for j = 1:numel(tout.migrated)
        try
            builtTimes(char(did2.document.idOf(tout.migrated{j}))) = tout.migrated{j};
        catch
        end
    end
end
keepEdit = true(1, numel(editedIdx));
for j = 1:numel(editedIdx)
    t = plans{editedIdx(j)}.timeId;
    if isKey(newTimes, t) && ~isKey(builtTimes, t)
        keepEdit(j) = false;
    end
end
cout = struct('migrated', {{}});
if any(keepEdit)
    cout = did2.convert.v1_to_v2(edited(keepEdit), ...
        'Validate', options.Validate, 'SchemaCache', options.SchemaCache, ...
        'TargetVersion', options.TargetVersion);
end
producedById = containers.Map('KeyType', 'char', 'ValueType', 'double');
for j = 1:numel(cout.migrated)
    try
        producedById(char(did2.document.idOf(cout.migrated{j}))) = j;
    catch
    end
end
usedTimes = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for j = 1:numel(editedIdx)
    k = editedIdx(j);
    if keepEdit(j) && isKey(producedById, ids{k})
        docs{k} = cout.migrated{producedById(ids{k})};
        p = plans{k};
        report.reframed = report.reframed + 1;
        if p.severalEpochs
            report.reframed_several_epochs = report.reframed_several_epochs + 1;
        elseif p.reusedInputTime
            report.reframed_input_time = report.reframed_input_time + 1;
        else
            report.reframed_epoch_during = report.reframed_epoch_during + 1;
        end
        report.reframed_ids = capped(report.reframed_ids, ids{k});
        usedTimes(p.timeId) = true;
    else
        report.rebuild_quarantined = report.rebuild_quarantined + 1;
        report.not_found_ids = capped(report.not_found_ids, ids{k});
        did2.convert.migrationReport('inputNotFound', ids{k}, classNameOf(bodies{k}), ...
            'the extent of its inputs'' data', ['its inputs'' epoch was found but the ' ...
            'calculation (or the epoch''s time) did not validate framed by it, so it ' ...
            'stays framed during the session ([a calculation''s time is its data''s extent])']);
    end
end
for t = keys(builtTimes)
    if isKey(usedTimes, t{1})
        docs{end+1} = builtTimes(t{1}); %#ok<AGROW>
        report.times_added = report.times_added + 1;
    end
end
docs = did2.convert.keepTimesOnce(docs);
result.migrated = docs;
result.summary = recountSummary(result);
report.migrated_after = numel(result.migrated);
result.calculation_time_fold = report;
end

% ===================== resolving ===========================================

function [p, st] = resolveCalc(k, st)
%RESOLVECALC The plan for the session-timed calculation at index K: ok, the
%   epochs, the time to frame it by (timeId; newTime when it must be built),
%   or the reason (why) and its counter (cat).
id = st.ids{k};
if isKey(st.memo, id)
    p = st.memo(id);
    return;
end
p = emptyPlan();
if isKey(st.visiting, id)
    p.cat = 'cycle';
    p.why = sprintf('its inputs lead back to itself (%s)', id);
    return;
end
st.visiting(id) = true;
b = st.bodies{k};
inputs = depValues(b, 'input_id');
if isempty(inputs)
    p.cat = 'no_input';
    p.why = 'it names no input (`input_id`)';
    remove(st.visiting, id);
    st.memo(id) = p;
    return;
end
epochs = {};
times = {};
allHaveTime = true;
anyReading = false;
for j = 1:numel(inputs)
    [q, st] = resolveInput(inputs{j}, st);
    if ~q.ok
        p.cat = q.cat;
        p.why = q.why;
        remove(st.visiting, id);
        st.memo(id) = p;
        return;
    end
    epochs = [epochs, q.epochs]; %#ok<AGROW>
    if isempty(q.times)
        allHaveTime = false;
    end
    times = [times, q.times]; %#ok<AGROW>
    anyReading = anyReading || q.hasReading;
end
remove(st.visiting, id);
epochs = unique(epochs);
times = unique(times);
p.ok = true;
p.epochs = epochs;
if allHaveTime && numel(times) == 1
    % every input has the same time: the extent of the data is that time
    p.timeId = times{1};
    p.reusedInputTime = true;
elseif numel(epochs) > 1
    % [a calculation's time is its data's extent]: "framed by the epoch(s)
    % its inputs come from": one time framed by every one of them, sorted,
    % with no reading (rule reading_one_epoch_frame: a reading belongs on
    % one epoch's time)
    t = duringEpochs(epochs, st.sessionOfCalc{k}, st.cache);
    p.timeId = char(did2.document.idOf(t));
    p.newTime = t;
    p.severalEpochs = true;
    p.readingsNotCombined = anyReading;
else
    t = did2.convert.epochDuringTime(epochs{1}, st.sessionOfCalc{k}, ...
        'SchemaCache', st.cache);
    p.timeId = char(did2.document.idOf(t));
    p.newTime = t;
    p.readingsNotCombined = anyReading;
end
st.memo(id) = p;
end

function [q, st] = resolveInput(inputId, st)
%RESOLVEINPUT What one input says about the epochs its data come from.
q = emptyPlan();
if ~isKey(st.byId, inputId)
    q.cat = 'input_absent';
    q.why = sprintf('its input %s is not in the batch', inputId);
    return;
end
k = st.byId(inputId);
b = st.bodies{k};
if ~isempty(st.sessionOfCalc{k})
    % a calculation on the session's time: its own inputs decide
    [r, st] = resolveCalc(k, st);
    if r.ok
        q.ok = true;
        q.epochs = r.epochs;
        q.times = {r.timeId};
        return;
    end
    if strcmp(r.cat, 'cycle')
        q.cat = 'cycle';
    else
        q.cat = 'input_unresolved';
    end
    q.why = sprintf('the extent of its input %s was not found (%s)', inputId, r.why);
    return;
end
timeIds = depValues(b, 'time_reference_id');
if isempty(timeIds)
    % a document with no time: a v1 document handed on names its epoch by
    % its `epochid` (the (session, string) pair, did2.convert.epochIndex)
    if isempty(st.epochIdx)
        st.epochIdx = did2.convert.epochIndex(st.result, 'SchemaCache', st.cache);
    end
    [e, why] = st.epochIdx.resolveBody(b, 'epochid');
    if isempty(e)
        q.cat = 'input_no_time';
        q.why = sprintf('its input %s (%s) has no time and names no epoch (%s)', ...
            inputId, classNameOf(b), why);
        return;
    end
    q.ok = true;
    q.epochs = {e};
    return;
end
for j = 1:numel(timeIds)
    if ~isKey(st.byId, timeIds{j})
        q.cat = 'input_absent';
        q.why = sprintf('the time %s of its input %s is not in the batch', timeIds{j}, inputId);
        return;
    end
    t = st.bodies{st.byId(timeIds{j})};
    frames = depValues(t, 'frame_id');
    if isempty(frames)
        q.cat = 'input_other_frame';
        q.why = sprintf('the time %s of its input %s names no frame', timeIds{j}, inputId);
        return;
    end
    for f = frames
        if ~isKey(st.byId, f{1})
            q.cat = 'input_absent';
            q.why = sprintf('the frame %s of its input %s''s time is not in the batch', ...
                f{1}, inputId);
            return;
        end
        h = entityHandle(st.bodies{st.byId(f{1})});
        if strcmp(h, 'session')
            q.cat = 'input_session';
            q.why = sprintf('its input %s is framed during the session (%s)', inputId, f{1});
            return;
        elseif ~strcmp(h, 'epoch')
            q.cat = 'input_other_frame';
            q.why = sprintf('its input %s''s time is framed by %s, which is not an epoch', ...
                inputId, f{1});
            return;
        end
        q.epochs{end+1} = f{1};
    end
    q.times{end+1} = timeIds{j};
    q.hasReading = q.hasReading || hasReading(t);
end
q.ok = true;
end

function p = emptyPlan()
p = struct('ok', false, 'cat', '', 'why', '', 'epochs', {{}}, 'times', {{}}, ...
    'hasReading', false, 'timeId', '', 'newTime', [], 'reusedInputTime', false, ...
    'readingsNotCombined', false, 'severalEpochs', false);
end

function t = duringEpochs(epochs, sessionId, cache)
%DURINGEPOCHS The one time of several epochs with no reading, "during these
%   epochs": frame_id lists them, sorted; shared by id (a pure function of
%   the sorted epoch ids, as did2.convert.epochDuringTime's is of its epoch).
epochs = sort(epochs);
id = did2.convert.contentId('epochs during', ...
    struct('base', struct('id', strjoin(epochs, '|'))));
t = did2.build.timeReference('Frame', epochs, 'Id', id, 'SessionId', sessionId, ...
    'CreationTimestamp', did2.convert.migrationTime(), 'Validate', false, ...
    'OriginRelation', did2.convert.originRelation('within', cache), ...
    'SchemaCache', cache);
end

function report = countNotFound(report, cat)
report.not_found = report.not_found + 1;
f = ['not_found_' cat];
if isfield(report, f)
    report.(f) = report.(f) + 1;
end
end

% ===================== reading documents ===================================

function tf = isCalculation(b, cache)
% a `calculation` (any value kind) or a named calculator
% (tuning_curve_calculation, ...): did2.convert.statementKind's class is
% `calculation` or has it among its superclasses in the schema in use (read
% by the schema, never by the class name's spelling)
tf = false;
if ~isstruct(b); return; end
try
    d = did2.convert.statementKind(b);
catch
    return;
end
if strcmp(d, 'calculation')
    tf = true;
    return;
end
if isempty(d); return; end
try
    tf = any(strcmp(cache.superclasses(d), 'calculation'));
catch
    tf = false;
end
end

function sid = sessionTimeFrame(b, bodies, byId)
%SESSIONTIMEFRAME The session whose one time ("during the session",
%   did2.convert.sessionTime) is B's only time, else ''.
sid = '';
t = sessionTimeIdOf(b);
if isempty(t) || ~isKey(byId, t); return; end
tb = bodies{byId(t)};
frames = depValues(tb, 'frame_id');
if numel(frames) ~= 1; return; end
% the session time's id is a pure function of its session
% (did2.convert.sessionTime: contentId('session time', ...))
expected = char(did2.convert.contentId('session time', ...
    struct('base', struct('id', frames{1}))));
if strcmp(t, expected)
    sid = frames{1};
end
end

function t = sessionTimeIdOf(b)
% B's time when it has exactly one ('' otherwise)
t = '';
ts = depValues(b, 'time_reference_id');
if numel(ts) == 1
    t = ts{1};
end
end

function h = entityHandle(b)
% 'epoch' or 'session' for an entity of that type, by node
% (did2.build.isVocabulary, as did2.convert.epochIndex reads an epoch);
% 'other' for any other entity; '' for anything else
h = '';
if ~strcmp(classNameOf(b), 'entity'); return; end
h = 'other';
try
    t = did2.document.entityTypeOf(b);
    if ~isstruct(t); return; end
    for handle = {'epoch', 'session'}
        if did2.build.isVocabulary(t, 'entity_type', handle{1})
            h = handle{1};
            return;
        end
    end
catch
end
end

function tf = hasReading(t)
% a time that states a start or an end (a reading), in either layout
tf = false;
try
    blk = did2.document.blockOf(t, 'time_reference');
catch
    return;
end
if ~isstruct(blk) || ~isfield(blk, 'value') || ~isstruct(blk.value) || isempty(blk.value)
    return;
end
for f = {'start', 'end'}
    if isfield(blk.value, f{1}) && isstruct(blk.value.(f{1})) ...
            && ~isempty(fieldnames(blk.value.(f{1})))
        tf = true;
        return;
    end
end
end

function cn = classNameOf(b)
cn = '';
if isstruct(b) && isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    cn = char(b.document_class.class_name);
end
end

function ids = depValues(b, name)
%DEPVALUES Every target of edge NAME, in order, under any key spelling.
ids = {};
if ~isstruct(b) || ~isfield(b, 'depends_on') || isempty(b.depends_on)
    return;
end
d = b.depends_on;
if isstruct(d); d = num2cell(d(:)'); end
for k = 1:numel(d)
    e = d{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), name); continue; end
    for f = {'document_id', 'value', 'id'}
        if isfield(e, f{1}) && (ischar(e.(f{1})) || isstring(e.(f{1}))) ...
                && strlength(string(e.(f{1}))) > 0
            ids{end+1} = char(e.(f{1})); %#ok<AGROW>
            break;
        end
    end
end
end

function b = repointTime(b, oldId, newId)
%REPOINTTIME B with its `time_reference_id` edge to OLDID now naming NEWID,
%   in whichever key spelling the edge already has.
deps = b.depends_on;
wasCell = iscell(deps);
if ~wasCell; deps = num2cell(deps(:)'); end
for k = 1:numel(deps)
    e = deps{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), 'time_reference_id')
        continue;
    end
    for f = {'document_id', 'value', 'id'}
        if isfield(e, f{1}) && (ischar(e.(f{1})) || isstring(e.(f{1}))) ...
                && strcmp(char(e.(f{1})), oldId)
            e.(f{1}) = newId;
        end
    end
    deps{k} = e;
end
if wasCell
    b.depends_on = deps;
else
    b.depends_on = [deps{:}];
end
end

function c = capped(c, id)
if numel(c) < 50
    c{end+1} = id;
end
end

function summary = recountSummary(result)
summary = struct();
if isfield(result, 'summary') && isstruct(result.summary); summary = result.summary; end
summary.migrated_count = numel(result.migrated);
if isfield(result, 'quarantine'); summary.quarantine_count = numel(result.quarantine); end
byClass = struct();
for k = 1:numel(result.migrated)
    d = result.migrated{k};
    if isa(d, 'did2.document')
        cn = d.className();
    else
        cn = classNameOf(d);
    end
    fieldName = matlab.lang.makeValidName(cn);
    if isfield(byClass, fieldName)
        byClass.(fieldName) = byClass.(fieldName) + 1;
    else
        byClass.(fieldName) = 1;
    end
end
summary.by_class = byClass;
end
