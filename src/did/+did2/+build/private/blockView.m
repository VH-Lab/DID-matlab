function b = blockView(s, block)
%BLOCKVIEW The fields of class BLOCK in the document struct S, or [].
%
%   B = blockView(S, BLOCK) is S itself for a flat document (isFlatDoc)
%   whose class chain (document_class.class_name and its superclasses)
%   holds BLOCK, since a flat document's fields are its top level
%   (did-schema #414, [flat document layout is the target], Jess Haley,
%   2026-11-30). [] otherwise, a nested document included (no nested-v2
%   reader is kept, did-schema#556).
%   The DID twin of NDI-matlab's ndi.v2.blockStruct. It is
%   did2.document.blockOf, the public form +convert and +validate read.
%
%   See also isFlatDoc, did2.document.blockOf.
b = [];
if ~isFlatDoc(s)
    % a v2 document is flat; the nested-v2 read was removed ([no nested
    % v2; layout switch is temporary]: "no nested-v2 reader is kept";
    % did-schema#556). +build reads only v2 documents.
    return;
end
b = did2.document.blockOf(s, block);
end
