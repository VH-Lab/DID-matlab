function [c, found] = kindCellOf(b, kind)
%KINDCELLOF The value cell of value kind KIND ('term', 'voltage', ...) in the
%   document B, in either layout; [] (FOUND false) when B holds none.
%
%   NESTED (every did_v1 document, and every v2 document while did-schema has
%   no "layout": "flat"): getIn(B, KIND, 'value'), exactly as before.
%
%   FLAT (top-level `id` and no `base` block, the shape did2.document.idOf
%   reads as flat; did-schema #414, [flat document layout is the target],
%   Jess Haley, 2026-11-30): the cell did2.schema.cache/valueCellIn reads,
%   at the field the schema names for the kind ([a quantity cell is named for
%   its kind], 2026-12-02) or at `value`, when KIND is in B's class chain.
%   [no kind value alias] (2026-12-03): a nested path such as 'term.value' is
%   not read on a flat document, so readers come here instead.
%
%   So getIn(B, KIND, 'value', REST...) reads getIn(kindCellOf(B, KIND),
%   REST...) the same way in either layout. The +roundtrip form of the
%   file-local kindCellOf of did2.convert.resolveEpochProbemap.
c = [];
found = false;
if ~isstruct(b) || ~isscalar(b)
    return;
end
if ~isfield(b, 'base') && isfield(b, 'id')
    if isempty(kind) || isempty(did2.document.blockOf(b, kind))
        return;
    end
    [c, ~, name] = did2.schema.cache.shared().valueCellIn(b);
    found = ~isempty(name) && isfield(b, name);
    return;
end
[c, found] = getIn(b, kind, 'value');
end
