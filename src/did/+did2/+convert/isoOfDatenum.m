function [txt, ok] = isoOfDatenum(x, zone)
%ISOOFDATENUM A v1 datenum (days) as an ISO 8601 date-time to the microsecond.
%
%   [TXT, OK] = did2.convert.isoOfDatenum(X, ZONE) writes the MATLAB datenum
%   X as 'yyyy-mm-ddTHH:MM:SS.ffffff', followed by ZONE ('' for local
%   wall-clock time, 'Z' for UTC). Decided by Jess Haley, 2026-12-01 [a date
%   reading is an ISO date-time, zone only when known] ("written to
%   microseconds (a datenum resolves about 10 us)"), [epoch date clocks fixed
%   in the time-model pass]. The day and the time of day are written
%   separately (floor(X), then round((X - floor(X)) * 86400e6) microseconds),
%   never as a full datestr with milliseconds (the time-model plan, section
%   2). OK is true only when the text reads back (did2.build.datetimeReading)
%   as the same double, so the conversion is lossless; TXT is '' and OK
%   false for a value that is not a datenum of a four-digit year.
if nargin < 2; zone = ''; end
txt = '';
ok = false;
if ~isnumeric(x) || ~isscalar(x) || ~isfinite(x) || x < 1 || x >= 3652060
    return;
end
x = double(x);
day = floor(x);
us = round((x - day) * 86400e6);
if us >= 86400e6
    day = day + 1;
    us = us - 86400e6;
end
dv = datevec(day);
txt = sprintf('%04d-%02d-%02dT%02d:%02d:%09.6f%s', dv(1), dv(2), dv(3), ...
    floor(us / 3.6e9), floor(mod(us, 3.6e9) / 6e7), mod(us, 6e7) / 1e6, char(zone));
r = did2.build.datetimeReading(struct('datetime', txt));
ok = r.ok && r.datenum == x;
if ~ok
    txt = '';
end
end
