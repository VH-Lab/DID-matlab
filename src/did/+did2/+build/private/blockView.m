function b = blockView(s, block)
%BLOCKVIEW The fields of class BLOCK in the document struct S, or [].
%
%   B = blockView(S, BLOCK) is S.(BLOCK) for a nested document that has the
%   block, and S itself for a flat document (isFlatDoc) whose class chain
%   (document_class.class_name and its superclasses) holds BLOCK, since a
%   flat document's fields are its top level (did-schema #414, [flat
%   document layout is the target], Jess Haley, 2026-11-30). [] otherwise,
%   so a reader that took S.(BLOCK) reads B the same way in either layout.
%   The DID twin of NDI-matlab's ndi.v2.blockStruct. It is
%   did2.document.blockOf, the public form +convert and +validate read.
%
%   See also isFlatDoc, did2.document.blockOf.
b = [];
if ~isstruct(s) || ~isscalar(s)
    return;
end
% in-memory working shape (did-schema [no nested v2 governs stored documents], Jess Haley, 2026-12-15; flat rewrite: did-schema#569): the builder's rules read its in-memory blocks (did2.build ruleView) beside the flat document; no stored nested v2 document is read
b = did2.document.blockOf(s, block);
end
