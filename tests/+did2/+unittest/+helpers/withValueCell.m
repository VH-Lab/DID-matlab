function s = withValueCell(s, v, nestedBlock)
%WITHVALUECELL The document struct S with its value cell set to V, in either
%   layout: S.(NESTEDBLOCK).value on a NESTED document (as the tests wrote
%   it, e.g. 'voltage'), and on a FLAT one (did-schema #414) the top-level
%   field did2.schema.cache/valueCellIn names for the cell ([a quantity cell
%   is named for its kind], Jess Haley, 2026-12-02: `voltage`).
%
%   See also did2.unittest.helpers.valueCell, did2.unittest.helpers.withField.
arguments
    s (1,1) struct
    v
    nestedBlock (1,:) char
end
if ~isfield(s, 'base') && isfield(s, 'id')
    [~, ~, name] = did2.schema.cache.shared().valueCellIn(s);
    assert(~isempty(name), 'withValueCell: the flat document %s has no value cell', ...
        char(did2.document.idOf(s)));
    s.(name) = v;
else
    s.(nestedBlock).value = v;
end
end
