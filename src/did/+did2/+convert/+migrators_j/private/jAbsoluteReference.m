function [ref, why] = jAbsoluteReference(preBody, instant, stopText, duration)
%JABSOLUTEREFERENCE An absolute_time_reference for a wall-clock instant, or an
%   interval that starts at one.
%
%   REF = jAbsoluteReference(PREBODY, INSTANT) is an `absolute_time_reference`
%   (did-schema #88; `absolute_reference` before #73) whose `value.start` is the
%   instant INSTANT, or [] when INSTANT says nothing -- NO TIMES => NO
%   REFERENCE. The caller falls back to jSessionAnchor on [].
%
%   REF = jAbsoluteReference(PREBODY, INSTANT, STOPTEXT, DURATION) also writes
%   the interval's END and EXTENT, each a fact of its own (CHANGE 6, CHANGE 1):
%     STOPTEXT  the end as the source wrote it ('' for none) -> `value.end`,
%               read like the start (`source_value` always, `utc` only for a
%               UTC ISO-8601 string)
%     DURATION  [] for none, or a struct {seconds, source_value, source_unit}
%               -> `value.duration` (the caller converts its source unit)
%   [drug end and duration on the anchor] (Jess Haley, 2026-10-27, did-schema
%   V_eta_go_forward_class_audit.md): a v1 treatment_drug's
%   `administration_offset_time` and `administration_duration` are the `end`
%   and `duration` of its anchor (jTreatmentAnchor). The caller checks that
%   they agree with the start (jTreatmentAnchor); this function writes what it
%   is given. With no INSTANT nothing is written: an end or duration needs a
%   start (rule end_consistent).
%
%   `start.source_value` is always the string as written. `start.utc` is set
%   only when the string is ISO-8601 in UTC (a trailing Z); anything else (a
%   local time, a bare date) is not normalised -- converting an unlabelled
%   local time is a guess -- and `utc` is optional, so it validates. With a
%   UTC instant it is built by did2.build.absoluteTimeReference; without one
%   by did2.build.document, because that builder requires the UTC instant.
%
%   The pre-#73 header that stood here (the signed value shape, CHANGE 1) is
%   unchanged in substance: an instant has no `duration`.

if nargin < 3; stopText = ''; end
if nargin < 4; duration = []; end
ref = [];
why = '';
if isstring(instant) && isscalar(instant)
    instant = char(instant);
end
if ~ischar(instant) || isempty(strtrim(instant))
    return;
end
instant = strtrim(instant);
if isstring(stopText) && isscalar(stopText)
    stopText = char(stopText);
end
if ~ischar(stopText)
    stopText = '';
end
stopText = strtrim(stopText);
opts = jOpts(preBody);
if did2.convert.timeModel()
    [ref, why] = timeModelReference(preBody, instant, stopText, duration);
    return;
end
utc = canonicalUTC(instant);
stopUtc = '';
if ~isempty(stopText)
    stopUtc = canonicalUTC(stopText);
end
if ~isempty(utc)
    extra = {};
    if ~isempty(stopText)
        if ~isempty(stopUtc)
            extra = [extra, {'End', stopUtc}];
        end
        extra = [extra, {'EndSourceValue', stopText, 'EndApproximate', false}];
    end
    if ~isempty(duration)
        extra = [extra, {'Duration', duration.seconds, ...
            'DurationSourceValue', duration.source_value, ...
            'DurationSourceUnit', duration.source_unit}];
    end
    ref = did2.build.absoluteTimeReference(utc, 'SourceValue', instant, ...
        'Approximate', false, extra{:}, opts{:});
else
    value = struct('start', struct('source_value', instant, 'approximate', false));
    if ~isempty(duration)
        % a `time` value, not a timestamp: source_numeric in the new numeric
        % shape ([numeric shape details] (2)); start and end keep their text
        value.duration = struct('seconds', duration.seconds, ...
            'source_unit', duration.source_unit, ...
            did2.build.sourceNumericField(), duration.source_value);
    end
    if ~isempty(stopText)
        stop = struct();
        if ~isempty(stopUtc)
            stop.utc = stopUtc;
        end
        stop.source_value = stopText;
        stop.approximate = false;
        value.end = stop;
    end
    % `value` named by its block: `time_reference` declares one too in the
    % time model (did-schema #306), see did2.build.absoluteTimeReference
    ref = did2.build.document('absolute_time_reference', ...
        struct('absolute_time_reference', struct('value', value)), opts{:});
end
end

function utc = canonicalUTC(s)
utc = '';
tok = regexp(s, ...
    '^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2}:\d{2}(?:\.\d+)?)Z$', 'tokens', 'once');
if isempty(tok)
    return;
end
utc = [tok{1} 'T' tok{2} 'Z'];
end

function [ref, why] = timeModelReference(preBody, instant, stopText, duration)
% THE TIME MODEL (did-schema #306, step 3): a `time_reference` whose reading
% is the onset (and offset) as v1 wrote it, an ISO 8601 date or date-time at
% the source's precision, never padded ([date-time written at source
% precision], Jess Haley, 2026-12-02), `Z` kept as written ([a date reading is
% an ISO date-time, zone only when known]); no frame and no origin.
% It is a shared document: the treatment's statements (and a virus
% injection's age observation) all name it. WHY (the caller carries the
% document whole as v1): Decided by Jess Haley, 2026-12-02 (T3, "A"; and
% [Babu treatment times wait for the Babu import]): a v1 document whose time
% is a duration or a text that is not an ISO 8601 date or date-time (Babu's
% date-less clock time), or an offset of another kind than the onset, is
% carried whole as v1, for every dataset, until that dataset's import states
% its origin; generic migration never guesses an origin.
ref = [];
why = '';
iso = '^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2}(\.\d+)?)?)?Z?$';
if isempty(regexp(instant, iso, 'once'))
    why = sprintf(['[time model] needs_mapping: the onset "%s" is not an ISO 8601 ' ...
        'date or date-time; carried until the dataset''s import states its origin ' ...
        '(generic migration never guesses one)'], instant);
    return;
end
if ~isempty(duration)
    why = sprintf(['[time model] needs_mapping: a duration of %g days (the time ' ...
        'model stores no duration); carried until the dataset''s import states ' ...
        'its origin (generic migration never guesses one)'], duration.source_value);
    return;
end
args = {'StartDatetime', instant};
if ~isempty(stopText)
    if isempty(regexp(stopText, iso, 'once')) || endsWith(stopText, 'Z') ~= endsWith(instant, 'Z')
        why = sprintf(['[time model] needs_mapping: the offset "%s" is not an ISO 8601 ' ...
            'date or date-time of the onset''s kind; carried until the dataset''s ' ...
            'import states its origin (generic migration never guesses one)'], stopText);
        return;
    end
    args = [args, {'EndDatetime', stopText}];
end
% NO FRAME (Proposed, not decided): today's absolute_time_reference names no
% referent, and a date reading needs no origin; the round trip reads a date
% framed by nothing (or by a session) as today's absolute_time_reference
% (did2.convert.roundtrip.timeReferenceView), which a frame it cannot resolve
% in the batch would prevent
sid = jSid(preBody);
% every time states its relation to its origin ([a time states its relation
% to its origin]; required on did-schema #449): "happens during"
ref = did2.build.timeReference(args{:}, 'SessionId', sid, ...
    'OriginRelation', did2.convert.originRelation('within'), ...
    'CreationTimestamp', jStamp(preBody), 'Validate', false);
end
