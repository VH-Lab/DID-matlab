function progressLine(label, varargin)
%PROGRESSLINE Print a timestamped progress line for a long corpus run.
%
%   did2.unittest.helpers.progressLine('-reset') starts the run clock.
%   did2.unittest.helpers.progressLine(FMT, ARGS...) prints
%
%       [progress 2026-12-16T08:28:15Z +00:38:51] <FMT with ARGS>
%
%   (UTC wall clock, then the time since the last '-reset'), and flushes, so
%   a job that runs out of time still shows which step it was in and how long
%   each finished step took (VH-Lab/DID-matlab: Soph shards 1 and 4 printed
%   nothing for 5h18m after the probe-map census, run 49746838708).
%
%   It prints only; it changes nothing the run reports.

persistent t0
if strcmp(label, '-reset')
    t0 = tic;
    return;
end
if isempty(t0)
    t0 = tic;
end
s = toc(t0);
h = floor(s / 3600);
m = floor(mod(s, 3600) / 60);
sec = floor(mod(s, 60));
stamp = char(datetime('now', 'TimeZone', 'UTC', ...
    'Format', 'yyyy-MM-dd''T''HH:mm:ss''Z'''));
fprintf('[progress %s +%02d:%02d:%02d] %s\n', stamp, h, m, sec, ...
    sprintf(label, varargin{:}));
end
