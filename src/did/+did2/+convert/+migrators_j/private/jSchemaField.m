function def = jSchemaField(className, steps)
%JSCHEMAFIELD The declaration the v2 schema in use gives the field STEPS of
%   class CLASSNAME (e.g. jSchemaField('tuning_curve', {'value', 'control'})),
%   [] when it declares none. jSchemaHasPath is ~isempty(jSchemaField(...)).
%   A writer reads its `type` (did2.schema.enumValue, [enum values are
%   terms]) and its sub-field names (jDeclaredNames, did2.schema.slotName,
%   [abbreviations spelled out]) from it (Decided by Jess Haley, 2026-12-28).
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

def = [];
try
    cache = did2.schema.migrationCache();
    if isempty(cache)
        cache = did2.schema.cache.shared();
    end
    s = cache.getClass(className);
catch
    return;
end
fields = fieldsOf(s);
hit = s;   % no STEPS: the class itself, as jSchemaHasPath answered true
if ~isempty(steps) && strcmp(steps{1}, 'value')
    % STEPS names a value kind's cell as `value` (today's role field). A
    % schema that names the cell for its kind ([a quantity cell is named for
    % its kind], Jess Haley, 2026-12-02; did-schema #414) declares it under
    % that name, so the first step is the name the schema gives the cell,
    % as did2.build.gapPath reads it, looked up in the class that declares
    % the cell (a value kind in CLASSNAME's chain, or CLASSNAME itself): so
    % jSchemaHasPath('contrast_sensitivity_calculation', {'value', ...}) asks
    % the `contrast_sensitivity` kind on a schema where the calculation
    % takes it, and the calculation once the kind retires into it (Decided
    % by Jess Haley, 2026-12-16 [contrast sensitivity is its calculator's
    % shape], did-schema#591)
    try
        [cellName, ~, owner] = cache.valueCellField(className);
    catch
        cellName = '';
        owner = '';
    end
    if ~isempty(cellName)
        steps{1} = cellName;
        if ~isempty(owner) && ~strcmp(owner, className)
            try
                fields = fieldsOf(cache.getClass(owner));
            catch
                return;
            end
        end
    end
end
for k = 1:numel(steps)
    hit = [];
    for j = 1:numel(fields)
        f = fields{j};
        if isstruct(f) && isfield(f, 'name') && strcmp(char(f.name), steps{k})
            hit = f;
            break;
        end
    end
    if isempty(hit)
        return;
    end
    if k < numel(steps)
        fields = fieldsOf(hit);
    end
end
def = hit;
end

function c = fieldsOf(s)
c = {};
if ~isstruct(s) || ~isfield(s, 'fields') || isempty(s.fields)
    return;
end
f = s.fields;
if isstruct(f)
    c = num2cell(reshape(f, 1, []));
elseif iscell(f)
    c = reshape(f, 1, []);
end
end
