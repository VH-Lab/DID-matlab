function p = renamedPath(className, oldName)
%RENAMEDPATH The flat path of a field the flat layout renames, named as the
%   loaded schema names it.
%
%   P = did2.unittest.helpers.renamedPath(CLASSNAME, OLDNAME) is NAME =
%   did2.schema.renamedField(CLASSNAME, OLDNAME): the new name on the
%   switched schema (did-schema #414, [field renames for consistency],
%   [timestamps, entity_type and text_kind]), else OLDNAME. For a test's
%   document.get read, so the test reads the field its schema declares.
%   It returned '<class>.<field>' until the class-prefixed read alias was
%   removed with the switch ([class-prefixed reads through the switch
%   window], did-schema#556): a flat document is read by its flat path.
%
%   See also did2.schema.renamedField, did2.schema.fieldRenames.
p = did2.schema.renamedField(char(className), char(oldName));
end
