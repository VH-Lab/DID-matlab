function [value, bad] = withCalculatorResults(leaf, value, blockName)
%WITHCALCULATORRESULTS The tuning value VALUE with the named calculator's own
%   results read back into it, wherever the calculation holds them.
%
%   [VALUE, BAD] = withCalculatorResults(LEAF, VALUE, BLOCKNAME).
%   [one real class per calculator] (Decided by Jess Haley, 2026-12-11,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md): the calculator's
%   results (`significance`, `model_fit`, `circular_statistics`,
%   `interpolated_values`) are a field of its class named for the calculator,
%   BLOCKNAME ('orientation_direction_tuning', 'contrast_tuning',
%   'spatial_frequency_tuning', 'temporal_frequency_tuning', 'speed_tuning'):
%   at the top level of a flat document, inside the class's block of a nested
%   one. A document migrated before holds them in the `tuning_curve` value
%   (and the two summaries on the class's own block); both are read. The
%   results are copied into VALUE, so the inverse reads one place; one stated
%   in both places is listed in BAD and the value's is kept.

bad = {};
res = [];
if isfield(leaf, blockName) && isstruct(leaf.(blockName)) && isscalar(leaf.(blockName))
    res = leaf.(blockName);   % a flat document
else
    fns = fieldnames(leaf);
    for k = 1:numel(fns)
        b = leaf.(fns{k});
        if isstruct(b) && isscalar(b) && isfield(b, blockName) ...
                && isstruct(b.(blockName)) && isscalar(b.(blockName))
            res = b.(blockName);   % a nested document's class block
            break;
        end
    end
end
if ~isstruct(res) || ~isstruct(value) || ~isscalar(value)
    return;
end
names = fieldnames(res);
for k = 1:numel(names)
    if isfield(value, names{k}) && ~isempty(value.(names{k}))
        bad{end+1} = sprintf('%s is stated both in tuning_curve.value and in %s', ...
            names{k}, blockName); %#ok<AGROW>
        continue;
    end
    value.(names{k}) = res.(names{k});
end
end
