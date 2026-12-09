function [v1, spec] = fitcurve(bodies)
%FITCURVE The v1 `fitcurve` the migration emitted: always the v1 document
%   itself.
%
%   [V1, SPEC] = did2.convert.roundtrip.fitcurve(BODIES). Pass 1 carries every
%   v1 `fitcurve` whole as v1 (private/jModelFit: carry-199, or carry-136
%   with no subject) until a table of [free-text fits by a table per fit] maps
%   its fit type (Decided by Jess Haley, 2026-12-05 [fitcurve carried until its
%   table], did-schema did_v2_go_forward_class_audit.md), and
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
%   See also did2.convert.roundtrip.check, did2.convert.migrators_j.fitcurve.

arguments
    bodies cell
end

[v1, spec] = passthroughInverse(bodies, 'fitcurve');
end
