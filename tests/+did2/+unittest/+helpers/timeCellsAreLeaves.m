function tf = timeCellsAreLeaves()
%TIMECELLSARELEAVES True when the loaded schema types time_reference's
%   value.start as a choice of value leaves (time | datetime).
%
%   [a time's start and end are time or datetime cells] and [a field may be
%   typed as one of two value leaves] (Decided by Jess Haley, 2026-12-03;
%   did-schema #306): a time's start and end are a `time` cell or a
%   `datetime` cell, so a reading may state `approximate`, `tolerance`,
%   `source_unit`/`source_numeric` (time) or `source_value` (datetime).
%   Before it, the cell held `seconds`, `datetime` and `zone` only. Tests of
%   what a reading may state ask this.
tf = false;
c = did2.schema.cache.shared();
if ~c.hasClass('time_reference')
    return;
end
v = [];
for f = asCells(c.getClass('time_reference').fields)
    if strcmp(char(f{1}.name), 'value'); v = f{1}; break; end
end
if isempty(v) || ~isfield(v, 'fields') || isempty(v.fields)
    return;
end
for f = asCells(v.fields)
    if strcmp(char(f{1}.name), 'start')
        tf = isfield(f{1}, 'leaf_choice') && ~isempty(f{1}.leaf_choice);
        return;
    end
end
end

function c = asCells(raw)
% a schema `fields` list (struct array or cell) as a row cell
if iscell(raw)
    c = reshape(raw, 1, []);
else
    c = num2cell(reshape(raw, 1, []));
end
end
