function b = blockView(s, block)
%BLOCKVIEW The fields of class BLOCK in the flat v2 document struct S, or [].
%
%   B = blockView(S, BLOCK) is S itself for a flat document (isFlatDoc)
%   whose class chain (document_class.class_name and its superclasses) holds
%   BLOCK, since a flat document's fields are its top level (did-schema #414,
%   [flat document layout is the target], Jess Haley, 2026-11-30), and []
%   otherwise. The builder's checks read v2 documents only, and a v2
%   document is flat ([no nested v2 governs stored documents], Jess Haley,
%   2026-12-15; did-schema#569), so a document with class blocks is not read
%   here. did2.document.blockOf, the public form, also reads a carried
%   did_v1 document's blocks.
%
%   See also isFlatDoc, did2.document.blockOf.
b = [];
if ~isFlatDoc(s)
    return;
end
b = did2.document.blockOf(s, block);
end
