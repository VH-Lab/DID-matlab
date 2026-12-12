function x = tuningSummary(leaf, name)
%TUNINGSUMMARY A tuning calculation's summary NAME ('circular_statistics',
%   'interpolated_values'), wherever the document holds it.
%
%   X = did2.unittest.helpers.tuningSummary(LEAF, NAME). LEAF is a converted
%   tuning calculation (a struct). [tuning summaries in the value] (Decided by
%   Jess Haley, 2026-11-10, did-schema did_v2_go_forward_class_audit.md):
%   the two summaries move from the calculator class's own block into
%   `tuning_curve.value`; DID-matlab writes them where the loaded schema
%   declares them, so a test reads them from the value when it holds NAME,
%   else from the calculator's own block. [] when neither does.
%   [one real class per calculator] (Decided by Jess Haley, 2026-12-11,
%   did-schema did_v2_go_forward_class_audit.md): the calculator's results
%   (also `significance` and `model_fit`) are a field of its class named for
%   the calculator (orientation_direction_tuning, contrast_tuning,
%   spatial_frequency_tuning, temporal_frequency_tuning, speed_tuning) once
%   the schema declares it; read from there first, at the top level of a flat
%   leaf or in a nested leaf's class block.
x = [];
v = [];
if isa(leaf, 'did2.document')
    leaf = leaf.documentProperties;
end
blocks = {'orientation_direction_tuning', 'contrast_tuning', ...
    'spatial_frequency_tuning', 'temporal_frequency_tuning', 'speed_tuning'};
holders = {leaf};
fns0 = fieldnames(leaf);
for k = 1:numel(fns0)
    if isstruct(leaf.(fns0{k})) && isscalar(leaf.(fns0{k}))
        holders{end+1} = leaf.(fns0{k}); %#ok<AGROW>
    end
end
for h = 1:numel(holders)
    for k = 1:numel(blocks)
        r = holders{h};
        if isfield(r, blocks{k}) && isstruct(r.(blocks{k})) && isscalar(r.(blocks{k})) ...
                && isfield(r.(blocks{k}), name)
            x = r.(blocks{k}).(name);
            return;
        end
    end
end
% its value cell, in either layout ([no kind value alias]), whatever the
% value kind: tuning_curve, or contrast_sensitivity, whose significance
% stays in its value (jContrastSensitivityValue); [] when it has none
v = did2.unittest.helpers.valueCell(leaf);
if isstruct(v) && isscalar(v) && isfield(v, name)
    x = v.(name);
    return;
end
if ~isfield(leaf, 'base') && isfield(leaf, 'id') && isfield(leaf, name)
    % a FLAT leaf (did-schema #414): the calculator's own fields are its top level
    x = leaf.(name);
    return;
end
fns = fieldnames(leaf);
for k = 1:numel(fns)
    b = leaf.(fns{k});
    if isstruct(b) && isscalar(b) && isfield(b, name)
        x = b.(name);
        return;
    end
end
end
