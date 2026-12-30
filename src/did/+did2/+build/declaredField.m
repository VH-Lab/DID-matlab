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
%     D.fields     the sub-fields' definitions, as the schema cache gives
%                  them (a cell, in D.names' order; {} as for D.names): what
%                  a check that reads a sub-field's own declaration needs
%                  (did2.build.fitEntry passes a coefficient's to
%                  did2.schema.entryStatisticsProblems)
%   A field the schema does not declare is D.declared false, never an error.
%   A FIELDPATH that starts 'value' starts at the class's value cell, under
%   whatever name the schema gives it (did2.schema.cache/valueCellField).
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
d = struct('declared', false, 'type', '', 'names', {{}}, 'fields', {{}});
try
    cache = schemaCache(options.SchemaCache);
catch
    return;
end
parts = strsplit(fieldPath, '.');
if strcmp(parts{1}, 'value')
    % the value cell, under the name the schema gives it, then the path
    % below it. Not fieldDef(CACHE, CLASSNAME, 'value.<sub>'): `value` is
    % also a class in every value kind's chain, so fieldDef reads a first
    % segment `value` followed by more as the class qualifier
    % ('interaction.method') and looks for <sub> on class `value`
    def = [];
    try
        [~, def] = cache.valueCellField(className);
    catch
        def = [];
    end
    if ~isstruct(def)
        try
            def = fieldDef(cache, className, 'value');
        catch
            return;
        end
    end
    rest = parts(2:end);
else
    try
        def = fieldDef(cache, className, fieldPath);
    catch
        return;
    end
    rest = {};
end
for k = 1:numel(rest)
    if ~isstruct(def) || ~isfield(def, 'fields') || isempty(def.fields)
        return;
    end
    subs = asDefs(def.fields);
    hit = find(cellfun(@(x) strcmp(char(x.name), rest{k}), subs), 1);
    if isempty(hit)
        return;
    end
    def = subs{hit};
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
    d.fields = defs;
end
end
