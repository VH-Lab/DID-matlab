function [anchor, why] = jTreatmentAnchor(preBody, block)
%JTREATMENTANCHOR The time reference a migrated treatment manipulation is
%   anchored at.
%
%   [ANCHOR, WHY] = jTreatmentAnchor(PREBODY, BLOCK). WHY is '' or, for a v1
%   treatment_drug whose times cannot be placed, the reason the caller
%   carries the document whole as v1 (see CARRIED WHOLE AS v1 below).
%
%   When the v1 property block
%   BLOCK records an `administration_onset_time` (treatment_drug's template
%   field; Babu writes it as a time of day, 'hh:mm:ss', NDIMaker documents it
%   as ISO 8601), the manipulation is anchored at THAT instant (onsetTime
%   below: a `time_reference` whose reading is the date or date-time as v1
%   wrote it). Only when none is recorded does it fall back to "during the
%   session" (jSessionAnchor).
%
%   A v1 treatment_transfer's onset is its `timestamp` on its `clocktype`
%   (Jess Haley, 2026-10-21 [transfer onset]): in the time model it is carried
%   whole as v1 ([Babu treatment times wait for the Babu import]).
%
%   A v1 virus_injection's onset is its `virus_AdministrationDate` (snake-cased
%   by universalRenames to `virus_administration_date`; both spellings read):
%   Jess Haley, 2026-10-21 ("a") [virus injection onset].
%
%   Decided by Jess Haley, 2026-10-21 ("a"): every treatment route --
%   immersion, exposure, dose, the Babu heat pulse -- is anchored at the
%   recorded onset, and at the session only when there is none.
%
%   A v1 treatment_drug's END and EXTENT: [drug end and duration on the
%   anchor] (Jess Haley, 2026-10-27, did-schema V_eta_go_forward_class_audit.md):
%   "`administration_offset_time` -> `absolute_time_reference.value.end`;
%   `administration_duration` -> `absolute_time_reference.value.duration`. No
%   new class or field" -- written on the anchor whose `start` is
%   `administration_onset_time` (onsetTime). The duration is in DAYS:
%   NDI-matlab main treatment_drug_schema.json documents it as "Duration of
%   drug administration duration in days", and the writers write days
%   (+setup/+conv/+birren/TreatmentCreator.m "newRow{12} = 2; % duration in
%   days"; +setup/+conv/+babu/TreatmentCreator.m days(...)). So
%   `duration.source_value` is the number as written, `duration.source_unit` the unit "day" (no term
%   in the registry holds it, so it is the name with an empty node, as
%   jSourceUnit writes a spelling no registered term matches:
%   V_eta_source_unit_plan.md item 4), and
%   `duration.seconds` is days * 86400.
%   That paragraph is the 2026-10-27 shape. `absolute_time_reference` is
%   retired ([old time classes retire as the new value lands], did-schema
%   #306): on the time model the anchor is a `time_reference` whose reading is
%   the onset, the offset is its end, and a v1 document with a duration is
%   carried whole as v1 `needs_mapping` (the time model stores no duration;
%   onsetTime below).
%
%   CARRIED WHOLE AS v1, `needs_mapping` (WHY is set; the caller carries):
%     - an offset or duration with NO onset: [drug end without start needs
%       mapping] (Jess Haley, 2026-10-29, did-schema
%       V_eta_go_forward_class_audit.md): "a v1 `treatment_drug` with an
%       offset or a duration but no onset is carried whole as v1
%       `needs_mapping`" (an `end` needs a `start`, rule end_consistent);
%     - onset, offset and duration that disagree: [drug times that disagree
%       need mapping] (Jess Haley, 2026-10-29): "a v1 `treatment_drug` whose
%       onset, offset and duration disagree is carried whole as v1
%       `needs_mapping`, nothing chosen silently". They disagree exactly when
%       the rule end_consistent would reject them (DID-matlab
%       src/did/+did2/+build/private/checkRules.m, function endConsistent):
%       onset and offset both UTC and the offset before the onset, or, with a
%       duration too, |(offset - onset) - duration| > 1e-3 s (1 ms). Times
%       that cannot be read on the UTC timeline (a local time, no Z) are not
%       compared, as the rule does not compare them.
%   Both are register row carry-127; the note starts with its [carry-127] tag.

anchor = [];
why = '';
if isstruct(block) && isscalar(block)
    onset = jGetCharAny(block, {'administration_onset_time', 'administrationOnsetTime', ...
        'virus_administration_date', 'virus_AdministrationDate', 'virusAdministrationDate'});
    [stopText, duration, why] = drugExtent(onset, block);
    if ~isempty(why)
        return;     % the caller carries the document whole as v1
    end
    [anchor, why] = onsetTime(preBody, onset, stopText, duration);
    if ~isempty(why)
        anchor = [];
        return;     % the time model: the caller carries the document whole as v1
    end
    if isempty(anchor) && isfield(block, 'timestamp') && ~isempty(block.timestamp)
        % the time model: a transfer time is Babu's, on a clock offset
        % from the session ([Babu treatment times wait for the Babu
        % import]); the caller carries the document whole as v1
        why = ['[time model] needs_mapping: a treatment_transfer timestamp on ' ...
            'its clocktype ([Babu treatment times wait for the Babu import])'];
        return;
    end
end
if isempty(anchor)
    anchor = jSessionAnchor(preBody, 'during');
end
end

function [stopText, duration, why] = drugExtent(onset, block)
% [drug end and duration on the anchor] (Jess Haley, 2026-10-27): the v1
% treatment_drug's offset text and duration (days) for the anchor whose start
% is ONSET; '' / [] when the block states none. WHY is set when there is an
% offset or duration but no onset, or when the three disagree on the UTC
% timeline (see the header: both are carried, Jess Haley, 2026-10-29).
duration = [];
why = '';
stopText = strtrim(jGetCharAny(block, {'administration_offset_time', 'administrationOffsetTime'}));
d = [];
for name = {'administration_duration', 'administrationDuration'}
    if isfield(block, name{1})
        d = block.(name{1});
        break;
    end
end
if isempty(strtrim(onset))
    % [drug end without start needs mapping] (Jess Haley, 2026-10-29): any
    % stated offset or duration (a NaN or empty duration states none, as
    % NDI's template default [] and a JSON null)
    if ~isempty(stopText) || statesValue(d)
        why = ['[carry-127] needs_mapping: administration_offset_time or administration_duration ' ...
            'with no administration_onset_time (an end needs a start; [drug end ' ...
            'without start needs mapping])'];
    end
    stopText = '';
    return;
end
if isnumeric(d) && isscalar(d) && isfinite(double(d))
    nDays = double(d);
    % days to seconds through the term registry (did2.convert.toCanonical;
    % [units convert through the registry], Jess Haley, 2026-12-21)
    dayUnit = jSourceUnit('day');
    [durationSeconds, ~, conv] = did2.convert.toCanonical(nDays, dayUnit, 'time');
    duration = struct(conv.field, durationSeconds, 'source_value', nDays, ...
        'source_unit', dayUnit);
end
t0 = utcSeconds(strtrim(onset));
t1 = utcSeconds(stopText);
if ~isnan(t0) && ~isnan(t1)
    % the tolerance of the rule end_consistent (checkRules.m endConsistent:
    % "end = start + duration, to 1 ms")
    agree = t1 >= t0;
    if agree && ~isempty(duration)
        agree = abs((t1 - t0) - duration.seconds) <= 1e-3;
    end
    if ~agree
        % [drug times that disagree need mapping] (Jess Haley, 2026-10-29)
        why = sprintf(['[carry-127] needs_mapping: administration_onset_time "%s", ' ...
            'administration_offset_time "%s" and administration_duration %s ' ...
            'disagree (rule end_consistent; [drug times that disagree need ' ...
            'mapping])'], strtrim(onset), stopText, ...
            durationText(duration));
        stopText = '';
        duration = [];
    end
end
end

function tf = statesValue(d)
% a duration is stated unless it is empty, blank text or all NaN
if ischar(d) || isstring(d)
    tf = ~isempty(strtrim(char(d)));
elseif isnumeric(d) || islogical(d)
    tf = ~isempty(d) && ~all(isnan(double(d(:))));
else
    tf = ~isempty(d);
end
end

function s = durationText(duration)
if isempty(duration)
    s = '(none)';
else
    s = sprintf('%g days', duration.source_value);
end
end

function t = utcSeconds(s)
% seconds on the UTC timeline of an ISO-8601 UTC string (a trailing Z);
% NaN for anything else
t = NaN;
tok = regexp(s, ['^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):' ...
    '(\d{2}(?:\.\d+)?)Z$'], 'tokens', 'once');
if isempty(tok)
    return;
end
n = str2double(tok);
t = posixtime(datetime(n(1), n(2), n(3), n(4), n(5), n(6), 'TimeZone', 'UTC'));
end

function [ref, why] = onsetTime(preBody, instant, stopText, duration)
% The time a treatment's onset INSTANT (and offset STOPTEXT) names; [] when
% INSTANT says nothing -- NO TIMES => NO REFERENCE, and the caller falls back
% to jSessionAnchor. (Moved here from the removed jAbsoluteReference, which
% also wrote the old absolute_time_reference shape; VH-Lab/DID-matlab#608.)
%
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
% [a bare date-time has no frame and no origin relation] (Decided by Jess
% Haley, 2026-12-02, R2): a treatment or virus date-time with no stated
% origin is written with no frame and no origin_relation (which is required
% only on a time with a frame or an origin); the round trip reads it as
% the v1-compatible absolute_time_reference (did2.convert.roundtrip.timeReferenceView)
sid = jSid(preBody);
ref = did2.build.timeReference(args{:}, 'SessionId', sid, ...
    'CreationTimestamp', jStamp(preBody), 'Validate', false);
end
