function p = renamedPath(className, oldName)
%RENAMEDPATH '<class>.<field>' for a field the flat layout renames, named as the
%   loaded schema names it.
%
%   P = did2.unittest.helpers.renamedPath(CLASSNAME, OLDNAME) is
%   [CLASSNAME '.' NAME], NAME = did2.schema.renamedField(CLASSNAME, OLDNAME):
%   OLDNAME on did-schema `main` (nested) and on a flat copy of it, the new
%   name on the switched schema (did-schema #414, [field renames for
%   consistency], [timestamps, entity_type and text_kind]). For a test's
%   document.get read, so the test reads the field its schema declares.
%
%   See also did2.schema.renamedField, did2.schema.fieldRenames.
p = [char(className) '.' did2.schema.renamedField(char(className), char(oldName))];
end
