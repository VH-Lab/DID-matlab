function name = renamedField(className, oldName, cache)
%RENAMEDFIELD The name a writer gives a field the flat layout renames.
%
%   NAME = did2.schema.renamedField(CLASSNAME, OLDNAME) is the field name a
%   document of class CLASSNAME is written with, for a field whose nested-
%   layout name is OLDNAME (one of did2.schema.fieldRenames): the new name.
%   The switched schema (did-schema #414) declares the new ones.
%
%   An OLDNAME that is not in did2.schema.fieldRenames is returned unchanged.
%
%   NAME = did2.schema.renamedField(CLASSNAME, OLDNAME, CACHE) takes a CACHE
%   for the callers that pass one; neither it nor CLASSNAME changes the
%   answer. Until 2026-12-15 the old name was kept where the class chain
%   still declared it and not the new one; only the configuration set
%   (did-schema 8f79be1d: entity global_identifier, data_body filename,
%   file_created, file_modified, epoch_file_pattern and
%   epoch_parameter_reader) did, and that fallback is gone with it (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]).
%
%   See also did2.schema.fieldRenames, did2.schema.renamedFieldOf.
arguments
    className (1,:) char %#ok<INUSA>
    oldName (1,:) char
    cache = [] %#ok<INUSA>
end
name = oldName;
map = did2.schema.fieldRenames();
if ~isfield(map, oldName)
    return;
end
name = map.(oldName);
end
