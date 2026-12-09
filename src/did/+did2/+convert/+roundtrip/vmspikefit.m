function [v1, spec] = vmspikefit(bodies)
%VMSPIKEFIT The v1 `vmspikefit` the migration emitted: always the v1 document
%   itself.
%
%   [V1, SPEC] = did2.convert.roundtrip.vmspikefit(BODIES). Pass 1 carries every
%   v1 `vmspikefit` whole as v1 (private/jModelFit: carry-200, or carry-137
%   with no subject) until a table of [free-text fits by a table per fit] maps
%   its fit type (Decided by Jess Haley, 2026-12-04 [free-text fits by a table
%   per fit], did-schema did_v2_go_forward_class_audit.md), and
%   did2.convert.roundtrip.check reads a carried document as the v1
%   document itself, so this inverse is reached only for a body that was NOT
%   carried: it rebuilds a single passed-through document (passthroughInverse)
%   and calls anything else unplaced.
%
%   The inverse of the `model_fit` calculation (private/modelFitInverse) is
%   deleted with the conversion it inverted (Decided by Jess Haley, 2026-12-07
%   [unused fit conversion deleted], did-schema
%   did_v2_go_forward_class_audit.md); git keeps both.
%
%   See also did2.convert.roundtrip.check, did2.convert.migrators_j.vmspikefit.

arguments
    bodies cell
end

[v1, spec] = passthroughInverse(bodies, 'vmspikefit');
end
