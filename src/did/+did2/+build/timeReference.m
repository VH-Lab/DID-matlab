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
%   (did2.schema.cache/hasTimeModel): on did-schema `main` today the class is
%   abstract and declares no `value`, and this refuses with
%   did2:build:noTimeModel rather than build a document no schema holds.
%   Today's shape is did2.build.relativeTimeReference /
%   did2.build.absoluteTimeReference.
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
%   See also did2.build.relativeTimeReference, did2.convert.resolveTimeModel,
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
         'is abstract or declares no `value`); build today''s shape with ' ...
         'did2.build.relativeTimeReference or did2.build.absoluteTimeReference.']);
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
