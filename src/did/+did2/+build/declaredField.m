function d = declaredField(className, fieldPath, options)
%DECLAREDFIELD What the loaded schema declares at one (possibly nested) field.
%
%   D = did2.build.declaredField(CLASSNAME, FIELDPATH) reads the field
%   FIELDPATH (dot-separated, as did2.build.composite takes it: 'value',
%   'value.goodness', 'tuning_curve.value.control') of CLASSNAME from the
%   schema, as the builder reads it, and returns:
%     D.declared   true when the schema declares the field
%     D.type       its declared type ('char', 'ontology_term', 'structure',
%                  ...), '' when not declared or untyped
%     D.names      the names of the sub-fields it declares (a cellstr; {}
%                  when it declares none or is not declared)
%   A field the schema does not declare is D.declared false, never an error.
%
%   A writer of a renamed sub-field passes D.names to did2.schema.slotName
%   ([three renames finished], [abbreviations spelled out]), and a writer of
%   a closed-list value passes D.type to did2.schema.enumValue ([enum values
%   are terms]) (Decided by Jess Haley, 2026-12-28, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): so it writes what the
%   schema in use declares.
%
%   Options:
%     'SchemaCache'  a did2.schema.cache (default: the migration's registered
%                    cache, else the shared cache)
%
%   See also did2.build.cellSlotNames, did2.schema.slotName, did2.schema.enumValue.
arguments
    className (1,:) char
    fieldPath (1,:) char
    options.SchemaCache = []
end
d = struct('declared', false, 'type', '', 'names', {{}});
try
    cache = schemaCache(options.SchemaCache);
    def = fieldDef(cache, className, fieldPath);
catch
    return;
end
if ~isstruct(def)
    return;
end
d.declared = true;
if isfield(def, 'type') && ~isempty(def.type)
    d.type = char(def.type);
end
if isfield(def, 'fields') && ~isempty(def.fields)
    defs = asDefs(def.fields);
    d.names = cellfun(@(x) char(x.name), defs, 'UniformOutput', false);
end
end
