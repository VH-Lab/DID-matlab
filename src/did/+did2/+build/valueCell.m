function cells = valueCell(typeName, canonical, options)
%VALUECELL The `value` of a data_type: one typed cell per reading.
%
%   CELLS = did2.build.valueCell(TYPENAME, CANONICAL, ...) builds the value
%   array of the data_type TYPENAME ('voltage', 'time', 'mass', 'count',
%   'score', 'date', 'concentration', ...), one cell per element of CANONICAL
%   (series-as-cardinality, Brainstorm I: a single reading is the length-1
%   case). The cell's fields are read from TYPENAME's schema, e.g.
%
%       voltage        {volts, source_unit, source_numeric, approximate, tolerance}
%       count          {count, approximate, tolerance}
%       score          {score, scale, scale_min, scale_max, source_unit, source_numeric, approximate}
%       date           {instant, precision, source_value, approximate}
%       concentration  {molar, grams_per_liter, ..., source_unit, source_numeric, approximate}
%       logical        {logical}
%
%   CANONICAL fills the canonical field -- by default the FIRST field the type
%   declares (volts, seconds, grams, count, score, instant, molar, ...). It is a
%   numeric array, or a cellstr for a text canonical such as date.instant.
%   Pass the value already converted to the canonical unit: the builder does
%   not convert units.
%
%   Options:
%     'Canonical'    which field CANONICAL fills, when the type has several
%                    (concentration: 'molar', 'grams_per_liter', ...).
%     'SourceValue'  what the source wrote, one per reading (numeric array, or a
%                    cellstr when the type's source_value is text, as a
%                    date's). In a numeric cell's new shape it fills
%                    `source_numeric`.
%     'SourceUnit'   the source's unit: one for all cells, or one per cell.
%                    Where the schema declares `source_unit` an ontology_term
%                    (did-schema V_eta_source_unit_plan.md) it is the unit's
%                    registered term, did2.build.term(NODE, NAME) or a
%                    {node, name} struct (a 1xN struct array or a cell of
%                    terms for one per cell); text is then an error,
%                    did2:build:sourceUnitNotATerm. Where it is char
%                    (did-schema main) it is text, and a term given there
%                    writes its name. did2.schema.cache/sourceUnitIsTerm
%                    says which shape the schema in use has.
%     'Approximate'  logical, scalar (all cells) or one per cell.
%     'Tolerance'    [minus plus] in the canonical unit: the cell's bound (the
%                    true value lies in [value - minus, value + plus]); one
%                    row for all cells or one row per cell (CHANGE 7). Sets
%                    'Approximate' true for a cell with a non-zero bound
%                    unless 'Approximate' is given.
%     'Fields'       any other declared fields: a scalar struct applied to
%                    every cell, or a struct array with one element per cell
%                    (e.g. struct('precision','day') for a date,
%                    struct('scale', did2.build.term(...), 'scale_min', 0, ...)
%                    for a score).
%     'Shape'        'old' or 'new' (default did2.build.numericShape(), 'new'
%                    since step 2 of did-schema did_v2_numeric_shape_plan.md
%                    [one shape for measured numbers], Jess Haley,
%                    2026-11-17). For a numeric value class (one declaring a
%                    numeric source_value and a source_unit: voltage, mass,
%                    concentration, ...) 'new' writes ONE cell whose
%                    canonical field is an array of all the readings, with
%                    'SourceValue' as `source_numeric` (plan sections 2 and 8,
%                    answer 4); 'SourceUnit', 'Approximate', 'Tolerance' and
%                    'Fields' are then one for the series (did2:build:sizeMismatch
%                    when they differ per reading). For `count`, 'new' writes
%                    ONE block whose `count` is an array of all the readings,
%                    with one 'Approximate' and one 'Tolerance' for the
%                    series ([a series of counts is one block], Jess Haley,
%                    2026-12-16, did-schema did_v2_go_forward_class_audit.md;
%                    Waltham-Data-Science/did-schema#593); 'old' writes one
%                    block per reading. Other types (date, ...) are written
%                    as before in either shape. For `logical`
%                    'new' writes the block {logical: CANONICAL} (plan section
%                    3), one block for the series; the old shape has no cell
%                    for it (notACell). Once did-schema removes the old shape
%                    from the value cells (section 9 step 4, did-schema#346: no
%                    `source_value` in a numeric cell, `logical.value`
%                    declared as the block {logical}), 'old' is refused for
%                    them (did2:build:unknownField): the builder writes only
%                    what the schema declares. A numeric cell is recognised
%                    by did2.schema.numericShapeFields, from its
%                    `source_value` or `source_numeric` or its class's
%                    `canonical` list (did2.schema.classCanonical).
%     'Aggregate'    a term saying what the value is when it summarises
%                    several measurements: Arithmetic Mean (NCIT:C53319),
%                    Median (NCIT:C28007), maximum / minimum observed value
%                    (STATO:0000151 / STATO:0000150), ... Absent (the
%                    default) means a single measurement. One for the whole
%                    value, a series included.
%     'Statistics'   what is reported alongside the value: one entry, or a
%                    cell of them, from did2.build.statistic (a standard
%                    deviation, a standard error, a range, a sample size,
%                    ...). Each holds one number per reading (one for a
%                    single value).
%                    Both follow [a value carries its statistics] (Decided
%                    by Jess Haley, 2026-12-27, did-schema
%                    did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#745)
%                    and are written only where the LOADED schema declares
%                    `aggregate` / `statistics` on the kind's cell
%                    (did2.build.cellSlotNames); elsewhere they are refused
%                    (did2:build:unknownField), never dropped. The entries
%                    are checked by did2.schema.statisticsProblems
%                    (did2:build:ruleViolated) and their terms against the
%                    term registry, as any term the builder writes. The
%                    same two fields given through 'Fields' are checked the
%                    same way. They go in the one cell of a series (the new
%                    shape), or in the one cell of a single reading; with
%                    several cells (the old shape) they are refused
%                    (did2:build:badOption).
%                    An entry's 'Conditions' (did2.build.statistic: a
%                    confidence limit's level, [a confidence interval is two
%                    entries], Jess Haley, 2026-12-29; VH-Lab/DID-matlab#770)
%                    are written only where the loaded schema declares
%                    `conditions` on the statistics entry, and refused
%                    elsewhere (did2:build:unknownField).
%     'SchemaCache'  a did2.schema.cache; default the shared one.
%   An option the type does not declare (e.g. 'SourceUnit' for count) is an
%   error, as is any required cell field left unfilled (date.precision).
%
%   Example:
%     v = did2.build.valueCell('voltage', [0.012 0.013], ...
%         'SourceValue', [12 13], 'SourceUnit', did2.build.term('om:millivolt', 'millivolt'));
%
%   See also did2.build.composite, did2.build.term.

arguments
    typeName (1,:) char
    canonical
    options.Canonical (1,:) char = ''
    options.SourceValue = []
    options.SourceUnit = ''
    options.Approximate = []
    options.Tolerance = []
    options.Fields = struct([])
    options.Shape (1,:) char = ''
    options.Aggregate = []
    options.Statistics = []
    options.SchemaCache = []
end
shape = options.Shape;
if isempty(shape)
    shape = did2.build.numericShape();
end
if ~any(strcmp(shape, {'old', 'new'}))
    error('did2:build:badOption', '''Shape'' is ''old'' or ''new''; got ''%s''.', shape);
end
isNew = strcmp(shape, 'new');

cache = schemaCache(options.SchemaCache);
% the cell is the kind's own field: `value` today, or named for the kind
% ([a quantity cell is named for its kind], Jess Haley, 2026-12-02)
[cellName, ~, cellOwner] = cache.valueCellField(typeName);
if isempty(cellName) || ~strcmp(cellOwner, typeName)
    cellName = 'value';
end
def = fieldDef(cache, typeName, cellName);
subDefs = asDefs(getSub(def));
logicalBlock = did2.schema.cache.declaresLogicalBlock(def);
if logicalBlock && ~isNew
    % did-schema declares logical's value as the block (#346): its old
    % shape, a bare true/false, is no longer declared, and the builder
    % writes only what the schema declares
    error('did2:build:unknownField', ...
        ['valueCell: "%s.value" is declared as the block {logical}; the old ' ...
         'shape (a bare true/false) is not declared by the loaded schema.'], typeName);
end
if isNew && (logicalBlock || (isempty(subDefs) && strcmp(char(def.type), 'boolean')))
    % logical.value.logical ([one shape for measured numbers], section 3):
    % ONE block whose `logical` holds every reading
    v = canonical;
    if ~(islogical(v) || (isnumeric(v) && all(v(:) == 0 | v(:) == 1)))
        error('did2:build:typeMismatch', 'valueCell: a logical value is true/false.');
    end
    cells = fillField(def, struct('logical', logical(reshape(v, 1, []))), [typeName '.value']);
    return;
end
if isempty(subDefs)
    error('did2:build:notACell', ...
        '"%s.value" declares no cell fields; build it with did2.build.composite.', typeName);
end
if strcmp(char(def.type), 'ontology_term')
    error('did2:build:notACell', ...
        '"%s.value" is an ontology term; build it with did2.build.term.', typeName);
end
names = cellfun(@(d) char(d.name), subDefs, 'UniformOutput', false);

canonName = options.Canonical;
if isempty(canonName)
    canonName = names{1};
elseif ~any(strcmp(canonName, names))
    error('did2:build:unknownField', ...
        '"%s.value" has no field "%s". Declared: %s.', typeName, canonName, strjoin(names, ', '));
end

canon = asList(canonical);
n = numel(canon);
if n == 0
    error('did2:build:missingField', 'valueCell: no canonical value given.');
end
[shapedDefs, cellKind] = did2.schema.numericShapeFields(subDefs, 'value', ...
    did2.schema.classCanonical(typeName, cache));
isCell = strcmp(cellKind, 'cell');
% a count's series is one block too ([a series of counts is one block])
isCount = strcmp(cellKind, 'count');
shapedNames = cellfun(@(d) char(d.name), shapedDefs, 'UniformOutput', false);
if isCell && ~isNew && ~any(strcmp('source_value', names))
    % did-schema has removed the old value-cell shape (section 9 step 4,
    % did-schema#346): one cell per reading with `source_value` is no longer
    % declared, and the builder writes only what the schema declares
    error('did2:build:unknownField', ...
        ['valueCell: the old shape of "%s.value" (one cell per reading, ' ...
         '`source_value`) is not declared by the loaded schema; it declares ' ...
         'the new shape (one cell, `source_numeric`).'], typeName);
end
source = asList(options.SourceValue);
unit = asList(options.SourceUnit);
approx = asList(options.Approximate);
extra = options.Fields;
checkLength('SourceValue', source, n);
checkLength('SourceUnit', unit, n);
checkLength('Approximate', approx, n);
if ~isempty(extra) && ~(isscalar(extra) || numel(extra) == n)
    error('did2:build:sizeMismatch', ...
        'valueCell: ''Fields'' has %d elements for %d cells.', numel(extra), n);
end
if isCell && isNew
    % in the new shape 'SourceValue' fills `source_numeric`
    requireDeclared('SourceValue', 'source_numeric', source, shapedNames, typeName);
else
    % [three renames finished] (Decided by Jess Haley, 2026-12-28, did-schema
    % did_v2_go_forward_class_audit.md): a datetime's source text is
    % `source_value` before the rename and `source_text` after; the name the
    % loaded schema declares is written (did2.schema.slotName)
    sourceName = did2.schema.slotName(typeName, 'source_value', names);
    requireDeclared('SourceValue', sourceName, source, names, typeName);
end
requireDeclared('SourceUnit', 'source_unit', unit, names, typeName);
requireDeclared('Approximate', 'approximate', approx, names, typeName);
tol = options.Tolerance;
if ~isempty(tol)
    if isvector(tol) && numel(tol) == 2; tol = reshape(tol, 1, 2); end
    if size(tol, 2) ~= 2 || ~(size(tol, 1) == 1 || size(tol, 1) == n)
        error('did2:build:sizeMismatch', ...
            'valueCell: ''Tolerance'' must be [minus plus], one row for all %d cells or one per cell.', n);
    end
    if ~any(strcmp('tolerance', names))
        error('did2:build:unknownField', '"%s.value" declares no tolerance.', typeName);
    end
end

oneCell = isNew && (isCell || isCount);
extra = withStatistics(extra, options.Aggregate, options.Statistics, names, ...
    typeName, n, oneCell || n == 1, subDefs);

if oneCell
    cells = fillField(def, seriesCell(canonName, canon, source, unit, approx, tol, extra), ...
        [typeName '.value']);
    aggregateRegistered(cells, typeName);
    return;
end

elems = cell(1, n);
for k = 1:n
    s = struct();
    if ~isempty(extra)
        e = extra(min(k, numel(extra)));
        fn = fieldnames(e);
        for f = 1:numel(fn)
            s.(fn{f}) = e.(fn{f});
        end
    end
    s.(canonName) = canon{k};
    if ~isempty(source); s.(sourceName) = pick(source, k); end
    if ~isempty(unit);   s.source_unit  = pick(unit, k);   end
    a = [];
    if ~isempty(approx); a = pick(approx, k); end
    if ~isempty(tol)
        [s, a] = toleranceCell(s, tol(min(k, size(tol, 1)), :), a, 'Tolerance');
    end
    if ~isempty(a); s.approximate = a; end
    elems{k} = s;
end
cells = fillField(def, elems, [typeName '.value']);
aggregateRegistered(cells, typeName);
end

% -------------------------------------------------------------------------

function aggregateRegistered(cells, typeName)
% The aggregate is a registered term (T19), checked where every term the
% builder writes is (private/checkTerm: strictMode('TermRegistry') refuses,
% did2.build.unregisteredTerms collects). fillField's own check skips it:
% checkTerm exempts a field whose binding lists values, because a closed
% list governs such a field; `aggregate`'s list is `preferred` (an open
% list of the usual statistics: Decided by Jess Haley, 2026-12-27 [a value
% carries its statistics], "a term ... drawing on the same statistic
% terms"), so nothing else would refuse an unregistered aggregate. Checked
% here against a definition without the list; the other fields that
% checkTerm exempts are unchanged (VH-Lab/DID-matlab#745).
if ~isstruct(cells) || ~isfield(cells, 'aggregate')
    return;
end
plain = struct('name', 'aggregate', 'type', 'ontology_term');
for k = 1:numel(cells)
    a = cells(k).aggregate;
    if isstruct(a) && isscalar(a) && ~isempty(fieldnames(a))
        where = [typeName '.value.aggregate'];
        if numel(cells) > 1
            where = sprintf('%s.value(%d).aggregate', typeName, k);
        end
        checkTerm(plain, a, where);
    end
end
end

% -------------------------------------------------------------------------

function s = seriesCell(canonName, canon, source, unit, approx, tol, extra)
% ONE cell of arrays: the new shape's series (did-schema
% did_v2_numeric_shape_plan.md, section 8, answer 4: "one value block whose
% canonical field is an array, one source_unit and one approximate for the
% series").
s = struct();
if ~isempty(extra)
    if ~isscalar(extra)
        error('did2:build:sizeMismatch', ...
            'valueCell: in the new shape a series is one cell, so ''Fields'' is one struct.');
    end
    fn = fieldnames(extra);
    for f = 1:numel(fn)
        s.(fn{f}) = extra.(fn{f});
    end
end
if ~all(cellfun(@(x) (isnumeric(x) || islogical(x)) && isscalar(x), canon))
    error('did2:build:typeMismatch', 'valueCell: a numeric series is numbers.');
end
s.(canonName) = double([canon{:}]);
if ~isempty(source)
    if ~all(cellfun(@(x) isnumeric(x) && isscalar(x), source))
        error('did2:build:typeMismatch', 'valueCell: ''SourceValue'' of a numeric series is numbers.');
    end
    src = double([source{:}]);
    if numel(src) == 1 && numel(canon) > 1
        src = repmat(src, 1, numel(canon));
    end
    s.source_numeric = src;
end
if ~isempty(unit)
    s.source_unit = one(unit, 'SourceUnit');
end
a = [];
if ~isempty(approx)
    a = one(approx, 'Approximate');
end
if ~isempty(tol)
    if size(tol, 1) > 1 && any(any(tol ~= tol(1, :)))
        error('did2:build:sizeMismatch', ...
            'valueCell: in the new shape a series has one ''Tolerance''.');
    end
    [s, a] = toleranceCell(s, tol(1, :), a, 'Tolerance');
end
if ~isempty(a); s.approximate = a; end
end

function extra = withStatistics(extra, agg, stats, names, typeName, n, oneCell, subDefs)
% 'Aggregate' and 'Statistics' into the cell's other fields, checked
% ([a value carries its statistics], Jess Haley, 2026-12-27). SUBDEFS, the
% cell's declaration, tells did2.schema.statisticsProblems whether a
% statistics entry declares `conditions` ([a confidence interval is two
% entries], Jess Haley, 2026-12-29; VH-Lab/DID-matlab#770): where it does,
% each entry's conditions are checked; where it does not, an entry with
% `conditions` is refused by fillField as any undeclared field
% (did2:build:unknownField)
given = {};
if ~isempty(agg); given{end+1} = 'aggregate'; end
if ~isempty(stats); given{end+1} = 'statistics'; end
if isempty(given)
    if isempty(extra) || ~any(isfield(extra, {'aggregate', 'statistics'}))
        return;   % nothing to check
    end
else
    for f = given
        if ~any(strcmp(names, f{1}))
            % the builder writes only what the loaded schema declares
            error('did2:build:unknownField', ...
                ['valueCell: the loaded schema declares no "%s" on the "%s" cell ' ...
                 '(declared: %s), so ''%s'' does not apply. did-schema declares it on ' ...
                 'the quantity cells ([a value carries its statistics]).'], ...
                f{1}, typeName, strjoin(names, ', '), [upper(f{1}(1)) f{1}(2:end)]);
        end
    end
    if isempty(extra)
        extra = struct();
    elseif ~isscalar(extra)
        error('did2:build:sizeMismatch', ...
            'valueCell: with ''Aggregate'' or ''Statistics'', ''Fields'' is one struct.');
    end
    if ~isempty(agg)
        if ischar(agg) || isstring(agg)
            agg = struct('node', '', 'name', char(agg));   % a name, as fillField reads one
        end
        extra.aggregate = agg;
    end
    if ~isempty(stats)
        if isstruct(stats)
            stats = num2cell(reshape(stats, 1, []));
        elseif ~iscell(stats)
            error('did2:build:typeMismatch', ...
                'valueCell: ''Statistics'' is an entry (did2.build.statistic) or a cell of them.');
        end
        extra.statistics = reshape(stats, 1, []);
    end
end
if ~oneCell
    error('did2:build:badOption', ...
        ['valueCell: `aggregate` and `statistics` are one for the whole value; a value ' ...
         'of %d cells (the old shape) has no one cell to hold them.'], n);
end
for k = 1:numel(extra)
    st = [];
    if isfield(extra(k), 'statistics'); st = extra(k).statistics; end
    ag = [];
    if isfield(extra(k), 'aggregate'); ag = extra(k).aggregate; end
    problems = did2.schema.statisticsProblems(struct('aggregate', {ag}, ...
        'statistics', {st}), n, [typeName '.value'], {}, subDefs);
    if ~isempty(problems)
        error('did2:build:ruleViolated', 'valueCell: %s', strjoin(problems, ' '));
    end
end
end

function v = one(c, optName)
v = c{1};
for k = 2:numel(c)
    if ~isequal(c{k}, v)
        error('did2:build:sizeMismatch', ...
            'valueCell: in the new shape a series has one ''%s''; got %d that differ.', ...
            optName, numel(c));
    end
end
end

function c = asList(v)
if isempty(v)
    c = {};
elseif ischar(v)
    c = {v};
elseif isstring(v)
    c = cellstr(v);
    c = reshape(c, 1, []);
elseif iscell(v)
    c = reshape(v, 1, []);
else
    c = num2cell(reshape(v, 1, []));
end
end

function checkLength(optName, c, n)
if ~isempty(c) && numel(c) ~= 1 && numel(c) ~= n
    error('did2:build:sizeMismatch', ...
        'valueCell: ''%s'' has %d elements for %d cells.', optName, numel(c), n);
end
end

function requireDeclared(optName, fieldName, c, names, typeName)
if ~isempty(c) && ~any(strcmp(fieldName, names))
    error('did2:build:unknownField', ...
        'valueCell: "%s" cells have no "%s", so ''%s'' does not apply.', ...
        typeName, fieldName, optName);
end
end

function v = pick(c, k)
v = c{min(k, numel(c))};
end

function raw = getSub(def)
raw = [];
if isfield(def, 'fields')
    raw = def.fields;
end
end
