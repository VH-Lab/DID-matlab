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
hasSec = ~isempty(options.StartSeconds) || ~isempty(options.EndSeconds);
hasDate = ~isempty(options.StartDatetime) || ~isempty(options.EndDatetime);
if hasSec && hasDate
    error('did2:build:ruleViolated', ...
        'One reading per time: give seconds or a datetime, not both ([one reading per time]).');
end
if (~isempty(options.EndSeconds) && isempty(options.StartSeconds)) ...
        || (~isempty(options.EndDatetime) && isempty(options.StartDatetime))
    error('did2:build:ruleViolated', 'An end needs a start; give it too.');
end
if ~isempty(options.Zone) && ~hasDate
    error('did2:build:ruleViolated', '''Zone'' belongs to a datetime reading.');
end

value = struct();
if hasSec
    value.start = struct('seconds', double(options.StartSeconds));
    if ~isempty(options.EndSeconds)
        value.('end') = struct('seconds', double(options.EndSeconds));
    end
elseif hasDate
    value.start = dateCell(options.StartDatetime, options.Zone);
    if ~isempty(options.EndDatetime)
        value.('end') = dateCell(options.EndDatetime, options.Zone);
    end
end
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

function c = dateCell(txt, zone)
c = struct('datetime', char(txt));
if ~isempty(zone)
    c.zone = char(zone);
end
end
