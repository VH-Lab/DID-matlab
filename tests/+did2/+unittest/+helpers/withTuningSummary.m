function leaf = withTuningSummary(leaf, name, x)
%WITHTUNINGSUMMARY LEAF with its tuning result NAME set to X, where
%   did2.unittest.helpers.tuningSummary reads it from.
%
%   LEAF = did2.unittest.helpers.withTuningSummary(LEAF, NAME, X). NAME is
%   'model_fit', 'significance', 'circular_statistics' or
%   'interpolated_values'. [one real class per calculator] (Decided by Jess
%   Haley, 2026-12-11, did-schema did_v2_go_forward_class_audit.md): in the
%   calculator's own block when the leaf holds one (flat: top level; nested:
%   in its class block); else in the `tuning_curve` value cell, either layout.
blocks = {'orientation_direction_tuning', 'contrast_tuning', ...
    'spatial_frequency_tuning', 'temporal_frequency_tuning', 'speed_tuning'};
for k = 1:numel(blocks)
    if isfield(leaf, blocks{k}) && isstruct(leaf.(blocks{k}))
        leaf.(blocks{k}).(name) = x;   % flat
        return;
    end
end
fns = fieldnames(leaf);
for j = 1:numel(fns)
    b = leaf.(fns{j});
    if ~isstruct(b) || ~isscalar(b)
        continue;
    end
    for k = 1:numel(blocks)
        if isfield(b, blocks{k}) && isstruct(b.(blocks{k}))
            leaf.(fns{j}).(blocks{k}).(name) = x;   % nested
            return;
        end
    end
end
c = did2.unittest.helpers.valueCell(leaf);
c.(name) = x;
leaf = did2.unittest.helpers.withValueCell(leaf, c, 'tuning_curve');   % either layout
end
