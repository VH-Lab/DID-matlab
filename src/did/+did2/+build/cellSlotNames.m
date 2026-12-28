function names = cellSlotNames(typeName, options)
%CELLSLOTNAMES The sub-fields the loaded schema declares on a value kind's cell.
%
%   NAMES = did2.build.cellSlotNames(TYPENAME) is a cellstr of the sub-field
%   names of TYPENAME's value cell ('label' -> {'name'} before [three renames
%   finished], {'label'} after), read from the schema as did2.build.valueCell
%   reads them: the kind's own field named for it, else its `value`. {} when
%   the kind declares no cell, or the cell declares no sub-fields.
%
%   A writer of a hand-made cell passes NAMES to did2.schema.slotName to
%   write the name the schema in use declares (Decided by Jess Haley,
%   2026-12-28 [three renames finished], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md).
%
%   Options:
%     'SchemaCache'  a did2.schema.cache (default: the migration's registered
%                    cache, else the shared cache)
%
%   See also did2.build.valueCell, did2.schema.slotName.
arguments
    typeName (1,:) char
    options.SchemaCache = []
end
names = {};
try
    cache = schemaCache(options.SchemaCache);
    [cellName, ~, cellOwner] = cache.valueCellField(typeName);
    if isempty(cellName) || ~strcmp(cellOwner, typeName)
        cellName = 'value';
    end
    def = fieldDef(cache, typeName, cellName);
catch
    return;
end
if ~isstruct(def) || ~isfield(def, 'fields')
    return;
end
defs = asDefs(def.fields);
names = cellfun(@(d) char(d.name), defs, 'UniformOutput', false);
end
