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
x = [];
v = [];
if isfield(leaf, 'tuning_curve')   % its value cell, in either layout ([no kind value alias])
    v = did2.unittest.helpers.valueCell(leaf);
end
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
