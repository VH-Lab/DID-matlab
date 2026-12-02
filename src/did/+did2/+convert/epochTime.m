function [t, why] = epochTime(epochId, clockName, t0, t1, options)
%EPOCHTIME An epoch's time on one v1 clock, in the time model's shape.
%
%   [T, WHY] = did2.convert.epochTime(EPOCHID, CLOCK, T0, T1, ...) is the
%   `time_reference` the time model writes for v1's clock CLOCK of the epoch
%   entity EPOCHID with t0_t1 [T0, T1] (did-schema #306, the plan's section
%   2; Decided by Jess Haley):
%     dev_local_time    seconds T0..T1, origin_id and frame_id the epoch,
%                       clock_owner_id the device ('Owner') when known
%                       ([epoch device-clock reading], [an epoch keeps a time
%                       per clock])
%     exp_global_time   `datetime` T0..T1 from v1's datenum, to the
%                       microsecond, no zone; frame the epoch, no origin
%                       ([a date reading is an ISO date-time, zone only when
%                       known], [epoch date clocks fixed in the time-model
%                       pass])
%     utc               the same with `Z`
%     approx_<clock>    the clock, with clock_tolerance 5 s (NDI
%                       +ndi/+time/clocktype.m: "within 5 seconds")
%   A date-clock time keeps 'Owner' as clock_owner_id when given (Proposed,
%   not decided: the decision names the owner for the device-clock time).
%   T is [] and WHY says why for:
%     'dev_global_time'   [dev_global_time unit is measured]: not migrated
%                         until its unit is measured (the caller carries the
%                         epoch's source as v1)
%     'no_time'           the no_time sentinel, an empty clock, a non-finite
%                         T0 or T1, or T1 before T0
%     'clock_not_placed'  any other clock
%     'datenum_not_exact' a date clock whose datenum does not read back
%                         exactly from its text
%
%   THE ID is a pure function of (epoch, clock, owner)
%   (did2.convert.contentId), so every writer of one epoch's time on one
%   clock (did2.convert.epochMint's extents, its sync endpoints,
%   did2.convert.epochClockReferences, resolveEpochProbemap's element_epoch
%   readings) writes the same document, and the batch holds it once. A per-
%   clock reference today's writer would have minted under another id is
%   'FoldedId': listed in the migration report with this id
%   ([migration reports folded ids]).
%
%   Options: 'Owner', 'ClockTolerance', 'SessionId' (required),
%   'CreationTimestamp' (default the run's time), 'FoldedId', 'SchemaCache'.
%
%   See also did2.convert.sessionTime, did2.convert.timeModel,
%            did2.convert.isoOfDatenum, did2.build.timeReference.
arguments
    epochId (1,:) char
    clockName
    t0
    t1
    options.Owner = ''
    options.ClockTolerance = []
    options.SessionId (1,:) char = ''
    options.CreationTimestamp (1,:) char = ''
    options.FoldedId (1,:) char = ''
    options.SchemaCache = []
end
t = [];
clockName = char(clockName);
tol = options.ClockTolerance;
if startsWith(clockName, 'approx_')
    clockName = clockName(8:end);
    if isempty(tol); tol = 5; end
end
if isempty(clockName) || strcmp(clockName, 'no_time') || ~isnumeric(t0) || ~isnumeric(t1) ...
        || ~isscalar(t0) || ~isscalar(t1) || ~isfinite(t0) || ~isfinite(t1) || t1 < t0
    why = 'no_time';
    return;
end
owner = char(options.Owner);
created = options.CreationTimestamp;
if isempty(created); created = did2.convert.migrationTime(); end
id = did2.convert.contentId(sprintf('epoch time %s on %s', clockName, owner), ...
    struct('base', struct('id', epochId)));
args = {'Frame', epochId, 'Id', id, 'SessionId', options.SessionId, ...
    'CreationTimestamp', created, 'Validate', false, 'SchemaCache', options.SchemaCache};
rel = did2.convert.originRelation('within', options.SchemaCache);   % [origin relation on a time]
if ~isempty(rel); args = [args, {'OriginRelation', rel}]; end
if ~isempty(owner); args = [args, {'ClockOwner', owner}]; end
if ~isempty(tol); args = [args, {'ClockTolerance', tol}]; end
switch clockName
    case 'dev_local_time'
        args = [args, {'Origin', epochId, 'StartSeconds', double(t0), 'EndSeconds', double(t1)}];
    case {'exp_global_time', 'utc'}
        zone = '';
        if strcmp(clockName, 'utc'); zone = 'Z'; end
        [a, okA] = did2.convert.isoOfDatenum(t0, zone);
        [b, okB] = did2.convert.isoOfDatenum(t1, zone);
        if ~okA || ~okB
            why = 'datenum_not_exact';
            return;
        end
        args = [args, {'StartDatetime', a, 'EndDatetime', b}];
    case 'dev_global_time'
        why = 'dev_global_time';
        return;
    otherwise
        why = 'clock_not_placed';
        return;
end
t = did2.build.timeReference(args{:});
why = '';
if ~isempty(options.FoldedId) && ~strcmp(options.FoldedId, id)
    did2.convert.migrationReport('folded', options.FoldedId, 'relative_time_reference', id, ...
        sprintf('a per-clock reference (%s): the epoch''s time on that clock replaces it', clockName));
end
end
