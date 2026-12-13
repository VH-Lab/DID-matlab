function [factor, canonical] = jLightsheetCanonicalUnit(unit, kind)
%JLIGHTSHEETCANONICALUNIT UDUNITS-2 name (as OME-NGFF spells it) -> V_eta canonical.
%   CANONICAL is '' when the spelling is not in the table, or KIND is not
%   'space' or 'time'. Used by jLightsheetAxes and jLightsheetUnreadUnits.
arguments
    unit {mustBeText}
    kind {mustBeText}
end

factor = 1;
canonical = '';
unit = lower(strtrim(char(unit)));
if isempty(unit); return; end
switch kind
    case 'space'
        names = {'angstrom', 'nanometer', 'micrometer', 'millimeter', ...
                 'centimeter', 'meter'};
        factors = [1e-10, 1e-9, 1e-6, 1e-3, 1e-2, 1];
        canonicalName = 'meter';
    case 'time'
        names = {'nanosecond', 'microsecond', 'millisecond', 'second', ...
                 'minute', 'hour'};
        factors = [1e-9, 1e-6, 1e-3, 1, 60, 3600];
        canonicalName = 'second';
    otherwise
        return;
end
idx = find(strcmp(unit, names), 1);
if isempty(idx); return; end
factor = factors(idx);
canonical = canonicalName;
end
