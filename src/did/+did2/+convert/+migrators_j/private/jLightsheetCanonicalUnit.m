function [factor, canonical] = jLightsheetCanonicalUnit(unit, kind)
%JLIGHTSHEETCANONICALUNIT UDUNITS-2 name (as OME-NGFF spells it) -> V_eta canonical.
%   CANONICAL is '' when the spelling is not in the table, or KIND is not
%   'space' or 'time'. Used by jLightsheetAxes and jLightsheetUnreadUnits.
%
%   The table maps a SPELLING to its registered unit node; FACTOR is the
%   term registry's (did2.convert.toCanonical; did-schema #602, [units
%   convert through the registry], Jess Haley, 2026-12-21). Until then the
%   factors were a column here; each equalled its registry row's factor
%   (did-schema 771a5b8b). A spelling whose registry row cannot convert it
%   into metres or seconds reads as not in the table (CANONICAL ''), so the
%   caller carries it (carry-155) rather than guess.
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
        nodes = {'om:angstrom', 'om:nanometre', 'om:micrometre', 'om:millimetre', ...
                 'om:centimetre', 'om:metre'};
        valueKind = 'length';
        canonicalName = 'meter';
    case 'time'
        names = {'nanosecond', 'microsecond', 'millisecond', 'second', ...
                 'minute', 'hour'};
        nodes = {'om:nanosecond-Time', 'om:microsecond-Time', 'om:millisecond-Time', ...
                 'om:second-Time', 'om:minute-Time', 'om:hour'};
        valueKind = 'time';
        canonicalName = 'second';
    otherwise
        return;
end
idx = find(strcmp(unit, names), 1);
if isempty(idx); return; end
[~, ~, c] = did2.convert.toCanonical([], struct('node', nodes{idx}, 'name', ''), ...
    valueKind, 'OnRefusal', 'empty');
if isempty(c.factor)
    return;
end
factor = c.factor;
canonical = canonicalName;
end
