function tf = isEntityOfType(body, handle)
%ISENTITYOFTYPE True when BODY is an `entity` whose type is HANDLE ('organism',
%   'group'), compared by node through did2.build.vocabularyHandle.
tf = false;
if ~strcmp(classNameOf(body), 'entity')
    return;
end
t = did2.document.entityTypeOf(body);   % either layout, `entity_type` or `type` (did-schema #414)
if isempty(t)
    return;
end
tf = strcmp(did2.build.vocabularyHandle('entity_type', t), handle);
end
