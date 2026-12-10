function name = renamedField(className, oldName, cache)
%RENAMEDFIELD The name a writer gives a field the flat layout renames.
%
%   NAME = did2.schema.renamedField(CLASSNAME, OLDNAME) is the field name a
%   document of class CLASSNAME is written with, for a field whose nested-
%   layout name is OLDNAME (one of did2.schema.fieldRenames):
%
%     - a NESTED schema (no `"layout": "flat"` in did_schema_meta.json,
%       did2.schema.cache/isFlat; did-schema `main` before the switch):
%       OLDNAME, exactly as before;
%     - a FLAT schema: the new name, unless the class chain still declares
%       OLDNAME and not the new name. ASKED OF THE SCHEMA, as the kind cell's
%       name is (did2.schema.cache/valueCellField): a flat copy of a nested
%       class set (the tests' did2.unittest.helpers.flatLayoutSchema adds the
%       layout key and nothing else) keeps the names it declares, and the
%       switched schema (did-schema #414) declares the new ones.
%
%   An OLDNAME that is not in did2.schema.fieldRenames is returned unchanged.
%
%   NAME = did2.schema.renamedField(CLASSNAME, OLDNAME, CACHE) asks CACHE.
%   With no CACHE it asks the cache the migration in progress registered
%   (did2.schema.migrationCache: v1_to_v2's `SchemaCache`), else
%   did2.schema.cache.shared().
%
%   See also did2.schema.fieldRenames, did2.schema.renamedFieldOf.
arguments
    className (1,:) char
    oldName (1,:) char
    cache = []
end
name = oldName;
map = did2.schema.fieldRenames();
if ~isfield(map, oldName)
    return;
end
if isempty(cache)
    cache = did2.schema.migrationCache();   % the migration's SchemaCache, if any
end
if isempty(cache)
    cache = did2.schema.cache.shared();
end
if ~cache.isFlat()
    return;
end
newName = map.(oldName);
name = newName;
if ~cache.hasClass(className)
    return;
end
tagged = cache.fieldsFor(className);
declared = cell(1, numel(tagged));
for k = 1:numel(tagged)
    d = tagged(k).fieldDef;
    if isstruct(d) && isfield(d, 'name')
        declared{k} = char(d.name);
    else
        declared{k} = '';
    end
end
if any(strcmp(declared, oldName)) && ~any(strcmp(declared, newName))
    name = oldName;
end
end
