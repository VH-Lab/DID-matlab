function tf = jSchemaHasPath(className, steps)
%JSCHEMAHASPATH Does the v2 schema in use declare the field STEPS of class
%   CLASSNAME? (e.g. jSchemaHasPath('tuning_curve', {'value', 'model_fit',
%   'metrics', 'relative_max_gain'})).
%
%   For a migrator whose output needs a field that a did-schema change adds:
%   the field is written only once the schema declares it, so a run against a
%   schema without it carries the document as before instead of writing a
%   document the validator refuses. FALSE when the class or any step is not
%   declared, or the schema cannot be read. A first step 'value' names the
%   class's value cell, under whatever name the schema gives it ('value' on
%   did-schema main; the kind's own name, e.g. 'tuning_curve', once the cell
%   is named for its kind), wherever in CLASSNAME's chain it is declared.
%
%   "The schema in use" is the one the migration registered
%   (did2.schema.migrationCache: v1_to_v2's `SchemaCache`), else
%   did2.schema.cache.shared() -- the cache did2.build validates against
%   (+build/private/schemaCache), so the name asked about here is the name
%   the builder accepts.

tf = ~isempty(jSchemaField(className, steps));
end
