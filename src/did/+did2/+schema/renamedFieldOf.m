function name = renamedFieldOf(s, oldName)
%RENAMEDFIELDOF The name a document struct gives a field the flat layout renames.
%
%   NAME = did2.schema.renamedFieldOf(S, OLDNAME) is the new name of OLDNAME
%   (did2.schema.fieldRenames) when the struct S (a document, or the block
%   did2.document.blockOf returns) has a field of that name, and OLDNAME
%   otherwise. A reader takes S.(NAME), so it reads a document written in
%   either layout (did-schema #414: readers accept both names while the
%   switch is in flight). The schema is not asked: the document says which
%   name it was written with.
%
%   An OLDNAME that is not in did2.schema.fieldRenames is returned unchanged.
%
%   See also did2.schema.fieldRenames, did2.schema.renamedField.
arguments
    s
    oldName (1,:) char
end
name = oldName;
map = did2.schema.fieldRenames();
if ~isfield(map, oldName)
    return;
end
newName = map.(oldName);
if isstruct(s) && isscalar(s) && isfield(s, newName) && ~isfield(s, oldName)
    name = newName;
end
end
