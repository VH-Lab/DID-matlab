function t = creationTimestampOf(doc)
%CREATIONTIMESTAMPOF The creation timestamp of a v2 document, in either layout.
%
%   T = did2.unittest.helpers.creationTimestampOf(DOC) is DOC's
%   base.creation_timestamp (a nested document), or its top-level
%   document_creation_timestamp (a flat document: did-schema #414, Decided by
%   Jess Haley, 2026-11-30 [flat document layout is the target], root class
%   `document`), or its top-level creation_timestamp (a flat document before
%   the root's field was renamed). '' when it has none. DOC is a did2.document
%   or a document struct.
if isa(doc, 'did2.document')
    doc = doc.documentProperties;
end
t = '';
if isfield(doc, 'base') && isstruct(doc.base) && isscalar(doc.base)
    b = doc.base;
else
    b = doc;
end
for name = {'document_creation_timestamp', 'creation_timestamp'}
    if isfield(b, name{1})
        t = char(b.(name{1}));
        return;
    end
end
end
