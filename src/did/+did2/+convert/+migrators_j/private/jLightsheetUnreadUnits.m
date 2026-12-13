function why = jLightsheetUnreadUnits(axesOrder, scale, units)
%JLIGHTSHEETUNREADUNITS The axis units a lightsheet document states that the
%   lightsheet unit table does not read, as text for a carry note.
%
%   WHY = jLightsheetUnreadUnits(AXESORDER, SCALE, UNITS) is '' when every
%   space (z, y, x) or time (t) axis that would get a covariate (SCALE not
%   empty, as in jLightsheetAxes) has no unit or one jLightsheetCanonicalUnit
%   reads; else one 'axis "<a>" unit "<u>"' per other axis, joined by '; '.
%
%   [canonical absent only as needs info] (Decided by Jess Haley, 2026-10-30,
%   did-schema did_v2_go_forward_class_audit.md): "A unit spelling the
%   migrator does not recognise is carried for mapping, not written without a
%   canonical" -- carry register row carry-155 (v1_class *). The pyramid and
%   level migrators carry the document whole as v1 when this is not ''
%   (VH-Lab/DID-matlab#653: the name-only unit they wrote was refused by the
%   armed term check, so the pyramid was quarantined).
arguments
    axesOrder {mustBeText}
    scale
    units {mustBeA(units, 'cell')}
end

why = '';
if isempty(scale)
    return;
end
axesOrder = char(axesOrder);
parts = {};
for k = 1:min(numel(axesOrder), numel(units))
    switch axesOrder(k)
        case 't'
            kind = 'time';
        case {'z', 'y', 'x'}
            kind = 'space';
        otherwise
            continue;
    end
    u = strtrim(char(units{k}));
    if isempty(u)
        continue;
    end
    [~, canonical] = jLightsheetCanonicalUnit(u, kind);
    if isempty(canonical)
        parts{end+1} = sprintf('axis "%s" unit "%s"', axesOrder(k), u); %#ok<AGROW>
    end
end
why = strjoin(parts, '; ');
end
