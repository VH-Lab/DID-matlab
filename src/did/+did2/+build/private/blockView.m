function b = blockView(s, block)
%BLOCKVIEW The fields of class BLOCK in the document struct S, or [].
%
%   B = blockView(S, BLOCK) is S.(BLOCK) for a nested document that has the
%   block, and S itself for a flat document (isFlatDoc) whose class chain
%   (document_class.class_name and its superclasses) holds BLOCK, since a
%   flat document's fields are its top level (did-schema #414, [flat
%   document layout is the target], Jess Haley, 2026-11-30). [] otherwise,
%   so a reader that took S.(BLOCK) reads B the same way in either layout.
%   The DID twin of NDI-matlab's ndi.v2.blockStruct.
%
%   See also isFlatDoc.
b = [];
if ~isstruct(s) || ~isscalar(s)
    return;
end
if isFlatDoc(s)
    if any(strcmp(block, chainOf(s)))
        b = s;
    end
elseif isfield(s, block) && isstruct(s.(block)) && isscalar(s.(block))
    b = s.(block);
end
end

function names = chainOf(s)
% the class and superclass names a document declares
names = {};
dc = s.document_class;
if ~isstruct(dc) || ~isscalar(dc)
    return;
end
if isfield(dc, 'class_name')
    names{end+1} = char(dc.class_name);
end
if ~isfield(dc, 'superclasses') || isempty(dc.superclasses)
    return;
end
sc = dc.superclasses;
if iscell(sc)
    items = sc(:)';
else
    items = num2cell(sc(:)');
end
for k = 1:numel(items)
    e = items{k};
    if isstruct(e) && isfield(e, 'class_name')
        names{end+1} = char(e.class_name); %#ok<AGROW>
    end
end
end
