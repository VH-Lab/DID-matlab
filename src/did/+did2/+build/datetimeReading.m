function r = datetimeReading(c)
%DATETIMEREADING Read a time model date reading: ISO 8601 text, optional zone.
%
%   R = did2.build.datetimeReading(CELL) reads a `datetime` cell of the time
%   model (did-schema #306; Decided by Jess Haley, 2026-12-01 [a date reading
%   is an ISO date-time, zone only when known], [time fields are value start
%   and end]). CELL is a struct holding `datetime` (text) and, optionally,
%   `zone` (a named zone such as 'America/New_York') and `precision`; or the
%   text itself.
%
%   The decision: "a date reading is an ISO 8601 date-time written to
%   microseconds ...; with a named zone (`America/New_York`, not a bare
%   offset) or `Z` it is an instant, comparable across datasets; without one
%   it is local wall-clock time on its frame's clock, comparable only with
%   readings on that clock, and is never converted to UTC on a guess."
%
%   R is a struct:
%     ok        the text was read (a date, a date and a clock time, optional
%               fraction, optional trailing `Z`)
%     text      the text as given
%     zone      'Z' (UTC, written in the text), the named `zone`, or ''
%     instant   true with `Z` or a named zone; false for local wall-clock time
%     unit      the written precision: 'year', 'month', 'day', 'minute',
%               'second' or 'fraction' (or `precision` when the cell names one
%               of year/month/day/hour/minute/second)
%     first     the first second it covers, counted from 1970-01-01T00:00:00:
%               on the UTC timeline for an instant, on its own wall clock for
%               local time. NaN when it cannot be read (and for a named zone
%               this MATLAB cannot resolve)
%     after     the first second after the unit it is written to (ends are
%               inclusive, [interval ends are inclusive]: an end covers its
%               whole last unit)
%     firstDay, firstSecond, afterDay, afterSecond
%               FIRST and AFTER as a whole day (counted from 1970-01-01) and
%               a second of that day: compare these, not FIRST and AFTER,
%               when a microsecond matters (a second counted from 1970 keeps
%               only about 0.2 us at today's dates)
%     datenum   the MATLAB datenum (days) of FIRST, day plus fraction, so a
%               v1 datenum written to microseconds reads back as the same
%               double (a datenum resolves about 10 us); NaN when not read
%   A bare UTC offset (`+05:00`) is not read (ok false): the decision names a
%   zone, not an offset. A text with `Z` and a `zone` other than UTC is not
%   read either: the two disagree.

r = struct('ok', false, 'text', '', 'zone', '', 'instant', false, ...
    'unit', '', 'first', NaN, 'after', NaN, 'firstDay', NaN, 'firstSecond', NaN, ...
    'afterDay', NaN, 'afterSecond', NaN, 'datenum', NaN);
zoneField = '';
precision = '';
if isstruct(c) && isscalar(c)
    if ~isfield(c, 'datetime')
        return;
    end
    if isfield(c, 'zone') && ~isempty(c.zone); zoneField = strtrim(char(c.zone)); end
    if isfield(c, 'precision') && ~isempty(c.precision); precision = lower(strtrim(char(c.precision))); end
    c = c.datetime;
end
if ~(ischar(c) || (isstring(c) && isscalar(c)))
    return;
end
u = strtrim(char(c));
r.text = u;
if isempty(u)
    return;
end
% Read piece by piece with flat patterns (no optional groups nested in
% optional groups: MATLAB and Octave report those differently, DID-matlab
% run 46525290090).
core = u;
zText = '';
if u(end) == 'Z'
    zText = 'Z';
    core = u(1:end-1);
end
parts = regexp(core, '[T ]', 'split');
if numel(parts) > 2 || isempty(parts{1})
    return;
end
dateText = parts{1};
clockText = '';
if numel(parts) == 2; clockText = parts{2}; end
if isempty(regexp(dateText, '^\d{4}(-\d{2}){0,2}$', 'once')) ...
        || (~isempty(clockText) && isempty(regexp(clockText, '^\d{2}:\d{2}(:\d{2}(\.\d+)?)?$', 'once'))) ...
        || (isempty(clockText) && ~isempty(zText))
    return;
end
if ~isempty(zText) && ~isempty(zoneField) && ~any(strcmpi(zoneField, {'UTC', 'Z', 'Etc/UTC'}))
    return;   % `Z` and another zone disagree
end
num = @(x) str2double(x);
dp = regexp(dateText, '-', 'split');
Y = num(dp{1}); M = 1; D = 1; h = 0; m = 0; sec = 0; frac = 0;
fracText = '';
unit = 'year';
if numel(dp) >= 2; M = num(dp{2}); unit = 'month'; end
if numel(dp) >= 3; D = num(dp{3}); unit = 'day'; end
if ~isempty(clockText)
    if numel(dp) < 3
        return;   % a clock time needs a whole date
    end
    dot = find(clockText == '.', 1);
    if ~isempty(dot)
        fracText = clockText(dot:end);
        clockText = clockText(1:dot - 1);
    end
    cp = regexp(clockText, ':', 'split');
    h = num(cp{1}); m = num(cp{2}); unit = 'minute';
    if numel(cp) >= 3; sec = num(cp{3}); unit = 'second'; end
    if ~isempty(fracText); frac = num(fracText); unit = 'fraction'; end
end
if ~isempty(precision)
    known = {'year', 'month', 'day', 'hour', 'minute', 'second'};
    if ~any(strcmp(precision, known))
        return;   % a precision this reader cannot read
    end
    unit = precision;
end
% A precision coarser than the written form widens the cell to that whole
% unit: its first instant is the unit's start, as its last is the unit's end.
switch unit
    case 'year';   M = 1; D = 1; h = 0; m = 0; sec = 0; frac = 0;
    case 'month';  D = 1; h = 0; m = 0; sec = 0; frac = 0;
    case 'day';    h = 0; m = 0; sec = 0; frac = 0;
    case 'hour';   m = 0; sec = 0; frac = 0;
    case 'minute'; sec = 0; frac = 0;
    case 'second'; frac = 0;
end
r.ok = true;
r.unit = unit;
if ~isempty(zText)
    r.zone = 'Z';
elseif ~isempty(zoneField)
    r.zone = zoneField;
end
r.instant = ~isempty(r.zone);

offset = 0;
if r.instant && ~any(strcmpi(r.zone, {'Z', 'UTC', 'Etc/UTC'}))
    offset = zoneOffset(r.zone, Y, M, D, h, m, sec);
end
% whole days by datenum (exact integers; it normalises a month of 13 or a day
% past the month's end), and the second of that day kept apart from them
base = datenum(1970, 1, 1); %#ok<DATNM>
dayOf = @(y, mo, d) datenum(y, mo, d) - base; %#ok<DATNM>
r.firstDay = dayOf(Y, M, D);
r.firstSecond = h * 3600 + m * 60 + sec + frac - offset;
switch unit
    case 'year';     r.afterDay = dayOf(Y + 1, 1, 1); r.afterSecond = -offset;
    case 'month';    r.afterDay = dayOf(Y, M + 1, 1); r.afterSecond = -offset;
    case 'day';      r.afterDay = dayOf(Y, M, D + 1); r.afterSecond = -offset;
    case 'hour';     r.afterDay = r.firstDay; r.afterSecond = (h + 1) * 3600 - offset;
    case 'minute';   r.afterDay = r.firstDay; r.afterSecond = h * 3600 + (m + 1) * 60 - offset;
    case 'second';   r.afterDay = r.firstDay; r.afterSecond = h * 3600 + m * 60 + sec + 1 - offset;
    case 'fraction'
        r.afterDay = r.firstDay;
        r.afterSecond = r.firstSecond + 10 ^ (-(numel(fracText) - 1));
end
r.first = r.firstDay * 86400 + r.firstSecond;
r.after = r.afterDay * 86400 + r.afterSecond;
% the datenum of the first second: the day plus the fraction of it, so the
% sum is rounded once
r.datenum = (r.firstDay + base) + r.firstSecond / 86400;
end

function off = zoneOffset(zone, Y, M, D, h, m, sec)
% seconds east of UTC that ZONE keeps at that wall-clock time; NaN when this
% MATLAB has no time-zone database or does not know the zone
off = NaN;
try
    d = datetime(Y, M, D, h, m, floor(sec), 'TimeZone', zone);
    off = seconds(tzoffset(d));
catch
end
end
