function tf = isEntityOfType(body, handle)
%ISENTITYOFTYPE True when BODY is an `entity` whose type is HANDLE ('organism',
%   'group'), compared by node through did2.build.vocabularyHandle.
tf = false;
if ~strcmp(classNameOf(body), 'entity')
    return;
end
e = did2.document.blockOf(body, 'entity');   % either layout (did-schema #414)
if isempty(e) || ~isfield(e, 'type')
    return;
end
tf = strcmp(did2.build.vocabularyHandle('entity_type', e.type), handle);
end
