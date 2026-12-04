function v = valueCell(doc, cache)
%VALUECELL The value cell of a built v2 document, read in either layout.
%   V = did2.unittest.helpers.valueCell(DOC) is the cell
%   did2.schema.cache/valueCellIn reads from DOC (a did2.document or a
%   document struct) on the shared schema: the kind block's `value` on a
%   nested schema (`term.value`, `dose.value`), the top-level cell named for
%   the kind on the flat kind-cell schema (`term`, `dose`). [] when DOC has
%   none. V = valueCell(DOC, CACHE) reads with CACHE instead.
%
%   For tests that read a value cell they built: did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-03
%   [no kind value alias] (callers reading a value cell by a nested path move
%   to valueCellIn), #414. Only a wrapper, so a test can index the result
%   (valueCell(d).node).
arguments
    doc
    cache = []
end
if isa(doc, 'did2.document')
    doc = doc.documentProperties;
end
if isempty(cache)
    cache = did2.schema.cache.shared();
end
v = cache.valueCellIn(doc);
end
