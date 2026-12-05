function doc = timeReference(options)
%TIMEREFERENCE A time of the time model: one reading, framed, on one clock.
%
%   DOC = did2.build.timeReference('Frame', F, 'StartSeconds', S, ...) builds
%   a `time_reference` of the time model (did-schema #306; Decided by Jess
%   Haley, 2026-11-30 [one time reference class], [frame lives on the time],
%   [what a time is measured from], [time readings have no clock term];
%   2026-12-01 [time fields are value start and end], [a date reading is an
%   ISO date-time, zone only when known]; 2026-12-02 [date-time written at
%   source precision]):
%     value.start, value.end   each ONE reading: `seconds` (a relative
%                              reading) or `datetime` (+ optional `zone`), the
%                              two ends of one kind ([one reading per time]);
%                              both absent is a time with no numbers, during
%                              its frame
%     frame_id                 what the time belongs to (an epoch, the session
%                              or dataset)
%     origin_id                what a seconds reading counts from (none for a
%                              date reading)
%     clock_owner_id           whose clock counted it (a device)
%     clock_tolerance          the timeline's stated precision, unchanged
%
%   ONLY ON A SCHEMA THAT DECLARES THE TIME MODEL
%   (did2.schema.cache/hasTimeModel; did-schema `main` declares it, #449): on
%   a schema where the class is abstract and declares no `value` this refuses with
%   did2:build:noTimeModel rather than build a document no schema holds.
%   The old shape's builders (relativeTimeReference, absoluteTimeReference)
%   are deleted (DID-matlab #608).
%
%   Options:
%     'StartSeconds', 'EndSeconds'     seconds from the origin (else the one
%                                      frame)
%     'StartDatetime', 'EndDatetime'   ISO 8601 text as the source had it
%                                      (never padded); 'Zone' a named zone
%                                      for both
%     'StartApproximate', 'EndApproximate', 'StartTolerance', 'EndTolerance'
%     ([minus plus] seconds), 'StartSourceValue', 'EndSourceValue' (a
%     datetime end's source text, ISO or not), 'StartSourceUnit',
%     'EndSourceUnit', 'StartSourceNumeric', 'EndSourceNumeric' (a seconds
%     end's source record)
%                       each end's own slots ([a time's start and end are
%                       time or datetime cells], Jess Haley, 2026-12-03),
%                       written only where the loaded schema declares them
%                       (did2.build.timeSlots) and refused where it does not
%                       (did2:build:undeclaredTimeSlot); see
%                       did2.build.timeValue, which builds the value
%     'Frame'           an id or a cell of ids (frame_id)
%     'Origin'          an id (origin_id)
%     'ClockOwner'      an id (clock_owner_id)
%     'ClockTolerance'  seconds (the timeline's stated precision)
%     'OriginRelation'  a term: how the time stands to its origin or frame
%                       (did2.convert.originRelation: within, after, before)
%     'Repeat'          a struct {count, period, gap}: a regular repeat of the
%                       time ([repeat is a schema field and a build option],
%                       Jess Haley, 2026-12-02; [repeat on a time]). `period`
%                       (start to start) and `gap` (end to next start) are
%                       seconds or `time` value cells; at least one is given;
%                       `count` (occurrences, the first included) is optional,
%                       at least 1. It needs a start; with both and a seconds
%                       reading, period = (end - start) + gap. No migrator
%                       writes it (v1 holds no repeat); a new import does.
%     'Fields', 'Edges', 'SessionId' (required), 'Id', 'CreationTimestamp',
%     'Validate', 'SchemaCache' -- as did2.build.document.
%   The five per-time rules of the class are checked by did2.build.document
%   as declared; relative_reading_owner and origin_acyclic need the origin
%   document and are did2.build.checkTimeOrigins.
%
%   Example (20211116's dev_local_time [0, 930.35], [epoch device-clock
%   reading]):
%     t = did2.build.timeReference('Frame', epochId, 'Origin', epochId, ...
%         'ClockOwner', deviceId, 'StartSeconds', 0, 'EndSeconds', 930.34795, ...
%         'SessionId', sessionId);
%
%   See also did2.build.timeValue, did2.convert.resolveTimeModel,
%            did2.schema.cache.

arguments
    options.StartSeconds = []
    options.EndSeconds = []
    options.StartDatetime = ''
    options.EndDatetime = ''
    options.Zone = ''
    options.StartApproximate = []
    options.EndApproximate = []
    options.StartTolerance = []
    options.EndTolerance = []
    options.StartSourceValue = ''
    options.EndSourceValue = ''
    options.StartSourceUnit = []
    options.EndSourceUnit = []
    options.StartSourceNumeric = []
    options.EndSourceNumeric = []
    options.Frame = {}
    options.Origin = ''
    options.ClockOwner = ''
    options.ClockTolerance = []
    options.OriginRelation = []
    options.Repeat (1,1) struct = struct()
    options.Fields (1,1) struct = struct()
    options.Edges = struct()
    options.SessionId (1,:) char = ''
    options.Id (1,:) char = ''
    options.CreationTimestamp (1,:) char = ''
    options.Validate (1,1) logical = true
    options.SchemaCache = []
end

cache = options.SchemaCache;
if isempty(cache)
    cache = did2.schema.cache.shared();
end
if ~cache.hasTimeModel()
    error('did2:build:noTimeModel', ...
        ['The loaded schema does not declare the time model (`time_reference` ' ...
         'is abstract or declares no `value`); load a did-schema that declares ' ...
         'it (did-schema main, #449 and later).']);
end
% the reading and each end's own slots ([a time's start and end are time or
% datetime cells]); one reading per time, an end needs a start
reading = {'StartSeconds', 'EndSeconds', 'StartDatetime', 'EndDatetime', 'Zone', ...
    'StartApproximate', 'EndApproximate', 'StartTolerance', 'EndTolerance', ...
    'StartSourceValue', 'EndSourceValue', 'StartSourceUnit', 'EndSourceUnit', ...
    'StartSourceNumeric', 'EndSourceNumeric'};
args = cell(1, 2 * numel(reading));
for r = 1:numel(reading)
    args(2 * r - 1:2 * r) = {reading{r}, options.(reading{r})};
end
value = did2.build.timeValue(args{:}, 'For', 'time_reference', 'SchemaCache', cache);
fields = struct();
if ~isempty(fieldnames(value))
    fields.value = value;
end
if ~isempty(options.ClockTolerance)
    fields.clock_tolerance = struct('seconds', double(options.ClockTolerance));
end
if ~isempty(options.OriginRelation)
    % how the time stands to its origin or frame (within, after, before);
    % did2.convert.originRelation
    fields.origin_relation = options.OriginRelation;
end
if ~isempty(fieldnames(options.Repeat))
    fields.repeat = repeatBlock(options.Repeat, value);
end
frame = options.Frame;
if ischar(frame) || isstring(frame)
    frame = cellstr(frame);
end
frame = frame(~cellfun(@isempty, frame));
named = struct('frame_id', [], 'origin_id', [], 'clock_owner_id', []);
if ~isempty(frame)
    named.frame_id = reshape(frame, 1, []);
end
if ~isempty(options.Origin); named.origin_id = char(options.Origin); end
if ~isempty(options.ClockOwner); named.clock_owner_id = char(options.ClockOwner); end
options.Files = {};
doc = forward('time_reference', fields, named, options);
end

function r = repeatBlock(given, value)
% the `repeat` block of [repeat is a schema field and a build option] (Jess
% Haley, 2026-12-02) from the 'Repeat' option GIVEN, checked against the
% time's VALUE
extra = setdiff(fieldnames(given), {'count', 'period', 'gap'});
if ~isempty(extra)
    error('did2:build:badOption', '''Repeat'' holds count, period and gap; got %s.', ...
        strjoin(extra, ', '));
end
if ~isfield(value, 'start')
    error('did2:build:ruleViolated', 'A repeat needs a start (the first occurrence''s).');
end
hasPeriod = isfield(given, 'period') && ~isempty(given.period);
hasGap = isfield(given, 'gap') && ~isempty(given.gap);
if ~hasPeriod && ~hasGap
    error('did2:build:ruleViolated', 'A repeat gives its period, its gap, or both.');
end
r = struct();
if isfield(given, 'count') && ~isempty(given.count)
    n = given.count;
    if ~(isnumeric(n) && isscalar(n) && n >= 1 && n == round(n))
        error('did2:build:badOption', 'A repeat''s count is a whole number, at least 1.');
    end
    r.count = double(n);
end
if hasPeriod; r.period = timeCell(given.period, 'period'); end
if hasGap; r.gap = timeCell(given.gap, 'gap'); end
if hasPeriod && hasGap && isfield(value, 'end') && isfield(value.start, 'seconds') ...
        && isfield(value.('end'), 'seconds') && isfield(r.period, 'seconds') ...
        && isfield(r.gap, 'seconds')
    want = (value.('end').seconds - value.start.seconds) + r.gap.seconds;
    if abs(r.period.seconds - want) > 1e-9 * max(1, abs(want))
        error('did2:build:ruleViolated', ...
            'A repeat with both: period = (end - start) + gap, so %g, not %g.', ...
            want, r.period.seconds);
    end
end
end

function c = timeCell(v, what)
% a repeat's period or gap: seconds, or a `time` value cell as given
if isnumeric(v) && isscalar(v) && isfinite(v) && v >= 0
    c = struct('seconds', double(v));
elseif isstruct(v) && isscalar(v) && isfield(v, 'seconds')
    c = v;
else
    error('did2:build:badOption', ...
        'A repeat''s %s is non-negative seconds or a time cell {seconds, ...}.', what);
end
end

