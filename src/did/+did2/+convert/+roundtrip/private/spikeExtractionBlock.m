function [blk, v1, bad] = spikeExtractionBlock(entries, v1)
%SPIKEEXTRACTIONBLOCK The v1 spike-extraction settings block rebuilt from the
%   method parameters +migrators_j/private/jSpikeExtractionSettings wrote.
%
%   [BLK, V1, BAD] = spikeExtractionBlock(ENTRIES, V1). ENTRIES is the cell of
%   the method's parameter entries. The four bound variables come back as the
%   fields they were read from; every other entry is the bag
%   (private/methodParameters), whose `filter.*` group goes back to the top
%   level (jSpikeExtractionSettings grouped do_filter and filter_* there), and
%   whose parked `app` / `epochid` go back to V1 (private/parkedMethodBlocks).
%   BAD lists entries that cannot be placed.
%
%   See also did2.convert.roundtrip.spike_extraction_parameters.

% Each decided parameter and the v1 field it is ([spike extractor settings
% terms], [fixture terms F2 and F13-F16], [spike waveform window is start and
% end], Jess Haley, 2026-12-01; jSpikeExtractionSettings). The names written
% before those decisions are read too.
BOUND = { ...
    'detection refractory period',   'refractory_time'; ...
    'refractory period',             'refractory_time'; ...
    'analysis window start',         'spike_start_time'; ...
    'waveform window start',         'spike_start_time'; ...
    'analysis window end',           'spike_end_time'; ...
    'threshold crossing direction',  'threshold_sign'; ...
    'peak search window duration',   'center_range_time'; ...
    'processing segment duration',   'read_time'; ...
    'waveform window duration',      '*duration'; ...
    'standard-deviation threshold',  '*sd'; ...
    'Threshold',                     '*absolute'; ...
    'absolute voltage threshold',    '*absolute'; ...
    'do filter',                     'do_filter'};   % [the pipeline records what v1 NDI ran]
blk = struct();
bad = {};
rest = {};
vals = struct();   % the number of each v1 field (or *duration, *sd, *absolute)
for k = 1:numel(entries)
    e = entries{k};
    [~, name] = termParts(getIn(e, 'variable'));
    hit = find(strcmpi(BOUND(:, 1), name), 1);
    if isempty(hit)
        rest{end+1} = e; %#ok<AGROW>
        continue;
    end
    x = numberOf(itemNumbers(e));
    if isempty(x)
        bad{end+1} = sprintf('parameter "%s" states no number', name); %#ok<AGROW>
        continue;
    end
    f = matlab.lang.makeValidName(BOUND{hit, 2});
    if isfield(vals, f)
        bad{end+1} = sprintf('parameter "%s" is stated twice', name); %#ok<AGROW>
    end
    vals.(f) = x;
end
[bag, more] = methodParameters(rest);
bad = [bad, more];
[bag, v1] = parkedMethodBlocks(bag, v1);
if isfield(bag, 'filter') && isstruct(bag.filter)
    f = bag.filter;
    bag = rmfield(bag, 'filter');
    fns = fieldnames(f);
    for k = 1:numel(fns)
        bag.(fns{k}) = f.(fns{k});
    end
end
for f = {'refractory_time', 'spike_start_time', 'spike_end_time', ...
        'threshold_sign', 'center_range_time', 'read_time', 'do_filter'}
    if isfield(vals, f{1})
        blk.(f{1}) = vals.(f{1});
    end
end
dur = matlab.lang.makeValidName('*duration');
if isfield(vals, dur)
    % a document written before [spike waveform window is start and end]
    if ~isfield(blk, 'spike_start_time')
        bad{end+1} = 'a waveform window duration with no start';
    elseif isfield(blk, 'spike_end_time')
        bad{end+1} = 'a waveform window end and a duration';
    else
        blk.spike_end_time = blk.spike_start_time + vals.(dur);
    end
end
sd = matlab.lang.makeValidName('*sd');
ab = matlab.lang.makeValidName('*absolute');
if isfield(vals, sd)
    blk.threshold_method = 'standard_deviation';
    blk.threshold_parameter = vals.(sd);
end
if isfield(vals, ab)
    if isfield(vals, sd)
        bad{end+1} = 'two threshold parameters';
    end
    blk.threshold_method = 'absolute';
    blk.threshold_parameter = vals.(ab);
end
bag = templateSpelling(bag, {'center_range_time', 'overlap', 'read_time', 'refractory_time', ...
    'spike_start_time', 'spike_end_time', 'do_filter', 'filter_type', 'filter_low', ...
    'filter_high', 'filter_order', 'filter_ripple', 'threshold_method', ...
    'threshold_parameter', 'threshold_sign'});
fns = fieldnames(bag);
for k = 1:numel(fns)
    if isfield(blk, fns{k})
        bad{end+1} = sprintf('the bag restates %s', fns{k}); %#ok<AGROW>
    else
        blk.(fns{k}) = bag.(fns{k});
    end
end
end
