function idx = epochClockOrder(names)
%EPOCHCLOCKORDER The order a v1 epoch's clock list is rebuilt in.
%
%   IDX = did2.convert.epochClockOrder(NAMES) returns the permutation that
%   puts the cellstr NAMES (v1 clock names: dev_local_time, exp_global_time,
%   ...) in the order a reader rebuilds a v1 epoch_clock list from the time
%   model's epoch times, which record no position.
%
%   Decided by Jess Haley, 2026-12-03 (T6, [an epoch's main clock is its
%   seconds clock]; did-schema #306): no clock position is written; readers
%   rebuild v1's epoch_clock with dev_local_time first and the others in a
%   fixed order. The fixed order is from the device outward: the device's
%   own clocks (dev_local_time, then dev_global_time), then the experiment's
%   (exp_global_time), then wall time (utc); an approx_ clock follows its
%   exact clock; any other name comes last, alphabetically. Measured
%   2026-12-03 over the six test corpora (20211116, B, Dab, JH, PRED, Soph):
%   every v1 clock list (element_epoch, daqreader epochtable, syncrule
%   epochnode) starts with dev_local_time, and the only list of two clocks is
%   "dev_local_time,exp_global_time" (Dab 1605, JH 4156), which this order
%   rebuilds as written.
ranks = {'dev_local_time', 'approx_dev_local_time', 'dev_global_time', ...
    'approx_dev_global_time', 'exp_global_time', 'approx_exp_global_time', ...
    'utc', 'approx_utc'};
names = cellstr(names);
key = zeros(1, numel(names));
for k = 1:numel(names)
    r = find(strcmp(ranks, names{k}), 1);
    if isempty(r); r = numel(ranks) + 1; end
    key(k) = r;
end
[~, alpha] = sort(names);
pos = zeros(1, numel(names));
pos(alpha) = 1:numel(names);
[~, idx] = sortrows([key(:), pos(:)]);
idx = reshape(idx, 1, []);
end
