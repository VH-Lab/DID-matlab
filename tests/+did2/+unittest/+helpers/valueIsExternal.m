function tf = valueIsExternal(doc, cache)
%VALUEISEXTERNAL True when a built v2 document's value is in data bodies.
%   TF = did2.unittest.helpers.valueIsExternal(DOC) is the EXTERNAL output of
%   did2.schema.cache/valueCellIn on the shared schema: `value.data_body` true
%   on a nested schema, the top-level `external` true on the flat kind-cell
%   schema (did-schema [data_body flag is external], [external is declared on
%   value, not in the kind cell], Jess Haley; #414). DOC is a did2.document
%   or a document struct. TF = valueIsExternal(DOC, CACHE) reads with CACHE.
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
[~, tf] = cache.valueCellIn(doc);
end
