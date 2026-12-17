function on = corpusProfile(action, corpusName)
%CORPUSPROFILE Optional MATLAB profile of a corpus discovery run.
%
%   ON = did2.unittest.helpers.corpusProfile('start', CORPUSNAME) turns the
%   MATLAB profiler on when the environment variable DID_CORPUS_PROFILE is
%   truthy (1, true, yes, on) and returns true; otherwise it does nothing and
%   returns false.
%
%   did2.unittest.helpers.corpusProfile('stop', CORPUSNAME) prints, when the
%   profiler was started here, the functions that took the most time (total
%   and self), each with its call count, and turns the profiler off. The
%   function table is also written to corpus-reports/<CORPUSNAME>-profile.json
%   when that folder can be written.
%
%   Off by default: a profiled run is slower. The corpus workflows pass it
%   through a `profile` input, to find the step that makes a shard slow
%   (Soph run 49746838708).

persistent started
on = false;
switch action
    case 'start'
        raw = lower(strtrim(getenv('DID_CORPUS_PROFILE')));
        if ismember(raw, {'1', 'true', 'yes', 'y', 'on'})
            profile('off');
            profile('clear');
            profile('on');
            started = true;
            on = true;
        else
            started = false;
        end
    case 'stop'
        if isempty(started) || ~started
            return;
        end
        info = profile('info');
        profile('off');
        started = false;
        on = true;
        printTable(corpusName, info.FunctionTable);
    otherwise
        error('did2:test:corpusProfileAction', 'unknown action %s', action);
end
end

function printTable(corpusName, ft)
n = numel(ft);
names = cell(n, 1);
total = zeros(n, 1);
self = zeros(n, 1);
calls = zeros(n, 1);
for k = 1:n
    names{k} = ft(k).FunctionName;
    total(k) = ft(k).TotalTime;
    calls(k) = ft(k).NumCalls;
    childTime = 0;
    if ~isempty(ft(k).Children)
        childTime = sum([ft(k).Children.TotalTime]);
    end
    self(k) = total(k) - childTime;
end
fprintf('\n--- PROFILE (%s): %d function(s) profiled ---\n', corpusName, n);
fprintf('  by total time (s), top 60:\n');
[~, order] = sort(total, 'descend');
for k = order(1:min(60, n)).'
    fprintf('    %10.1f total %10.1f self %10d calls  %s\n', total(k), self(k), ...
        calls(k), names{k});
end
fprintf('  by self time (s), top 60:\n');
[~, order] = sort(self, 'descend');
for k = order(1:min(60, n)).'
    fprintf('    %10.1f self %10.1f total %10d calls  %s\n', self(k), total(k), ...
        calls(k), names{k});
end
try
    outDir = fullfile(pwd, 'corpus-reports');
    if ~isfolder(outDir)
        mkdir(outDir);
    end
    rows = struct('name', names, 'total_s', num2cell(total), ...
        'self_s', num2cell(self), 'calls', num2cell(calls));
    fid = fopen(fullfile(outDir, [corpusName '-profile.json']), 'w');
    fwrite(fid, jsonencode(rows));
    fclose(fid);
catch err
    fprintf('  profile table not written: %s\n', err.message);
end
end
