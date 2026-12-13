function tf = isFlatDoc(s)
%ISFLATDOC True when S is a FLAT v2 document: a struct with a top-level
%   `id` and `document_class` and no `base` block, the shape
%   did2.document.idOf reads as flat (did-schema #414, [flat document layout
%   is the target], Jess Haley, 2026-11-30). A nested document (a did_v1
%   one) is false. Read from the document's own shape, never from the
%   database. Kept: it is the flat test blockView reads by, not a
%   nested-v2 reader (did-schema#556).
%
%   See also blockView, did2.document.idOf.
tf = isstruct(s) && isscalar(s) && isfield(s, 'id') ...
    && isfield(s, 'document_class') && ~isfield(s, 'base');
end
