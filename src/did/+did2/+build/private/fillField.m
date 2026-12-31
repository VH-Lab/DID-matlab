function out = fillField(def, value, path)
%FILLFIELD Check VALUE against one schema field declaration and normalise it.
%
%   OUT = fillField(DEF, VALUE, PATH) is the engine every builder shares. DEF is
%   one entry of a schema `fields` list; PATH is the dotted name used in error
%   messages.
%
%   A field that declares sub-`fields` is a COMPOSITE and is rebuilt from them:
%     * every name VALUE carries must be declared   (did2:build:unknownField)
%     * a sub-field declared mustBeNonEmpty must be given  (did2:build:missingField)
%     * sub-fields that are not given are LEFT OUT, never filled with their
%       blank_value. Several schema rules turn on whether a field is PRESENT
%       (a key "carries origin and spacing if and only if regular is true"),
%       and a blank that is present would break them.
%     * output order is the schema's declared order.
%     * mustBeScalar false means an array: VALUE may be a struct array or a
%       cell of structs, and elements that differ in which fields they carry
%       are merged with [] for the absent ones (see mergeRagged).
%   An `ontology_term` may be given as a char/string (the term's name, no
%   node), or a cellstr/string array of names when it is an array.
%
%   A field with no sub-fields is a LEAF and is checked for its declared type,
%   scalarity, enum and numeric bounds. The type `number_or_text` admits a
%   real number (one, unless mustBeScalar is false) or one row of text, and
%   nothing else; it is for a field that keeps the source's value in the
%   source's own type (a condition's `source_numeric`). An unknown leaf type is an error: a
%   builder that cannot check a type must not pretend it did.
%
%   A `structure` with no declared sub-fields cannot be checked and is passed
%   through as given (it must still be a struct).
%
%   A CHOICE OF LEAVES ([a field may be typed as one of two value leaves],
%   Jess Haley, 2026-12-03): a field the schema cache expanded from a list
%   `type` (["time", "datetime"]) carries `leaf_choice`. Each element must
%   carry exactly one leaf's tag slot (did2:build:leafChoice) and is filled
%   against that leaf's fields only, so one leaf's required slot is never
%   demanded of the other.
%
%   A value's `source_unit` is read by the shape the schema declares
%   (DID-schema V_eta_source_unit_plan.md, 2026-10-21): where it is an
%   ontology_term it must be given as a term ({node, name}, e.g.
%   did2.build.term('om:millimetre', 'millimetre')) -- text is refused
%   (did2:build:sourceUnitNotATerm), because a spelling such as 'mm' is not
%   the unit's registered term and the builder does not guess one; where it
%   is char (did-schema main), text is written as given and a term writes its
%   name. So one caller can pass terms on either schema.
%
%   The binding constraint (T8) is NOT checked here; it is the schema cache's
%   (strictMode 'BindingConformance'). An ontology_term IS checked against the
%   term registry (checkTerm; strictMode 'TermRegistry', tenet T19).

% [one shape for measured numbers] (Jess Haley, 2026-11-17, did-schema
% did_v2_numeric_shape_plan.md), step 1: both shapes are read. A field the new
% shape writes as a flat number where the old one has a block (a covariate's
% `origin`, `spacing`), or as a number where the old one has text (a
% condition's `source_numeric`), carries its new form as `alt_leaf`
% (did2.schema.numericShapeFields); a number given there is checked as that.
if isfield(def, 'alt_leaf') && (isnumeric(value) || islogical(value))
    def = def.alt_leaf;
end
subDefs = asDefs(getOr(def, 'fields', []));
fieldType = char(getOr(def, 'type', ''));
isArray = ~logical(getOr(def, 'mustBeScalar', true));
if strcmp(char(getOr(def, 'name', '')), 'source_unit')
    value = sourceUnitValue(value, fieldType, path);
end
if isempty(subDefs) && strcmp(fieldType, 'boolean') ...
        && strcmp(char(getOr(def, 'name', '')), 'value') && isstruct(value)
    % logical's `value`: the old bare true/false, or the new block
    % {logical: true/false} (plan section 3, logical.value.logical)
    if ~isscalar(value) || ~isequal(fieldnames(value), {'logical'})
        error('did2:build:typeMismatch', ...
            '"%s" is true/false, or the block {logical: true/false}.', path);
    end
    out = struct('logical', fillLeaf(def, value.logical, fieldType, isArray, [path '.logical']));
    return;
end

if isempty(subDefs)
    if strcmp(fieldType, 'structure')
        if ~isstruct(value)
            error('did2:build:typeMismatch', '"%s" must be a struct.', path);
        end
        out = value;
        return;
    end
    out = fillLeaf(def, value, fieldType, isArray, path);
    return;
end

elems = toElements(value, fieldType, path);
if ~isArray && numel(elems) ~= 1
    error('did2:build:notScalar', ...
        '"%s" is a single %s, but %d were given.', path, fieldType, numel(elems));
end
[subDefs, shapeKind] = did2.schema.numericShapeFields(subDefs, char(getOr(def, 'name', '')));
names = cell(1, numel(subDefs));
for j = 1:numel(subDefs)
    names{j} = char(subDefs{j}.name);
end
choice = [];
if isfield(def, 'leaf_choice') && ~isempty(def.leaf_choice)
    choice = def.leaf_choice;
end
for k = 1:numel(elems)
    if isArray
        elemPath = sprintf('%s(%d)', path, k);
    else
        elemPath = path;
    end
    if isempty(choice)
        elems{k} = fillStruct(subDefs, names, elems{k}, fieldType, elemPath);
    else
        keep = ismember(names, chosenLeaf(choice, elems{k}, elemPath).fields);
        elems{k} = fillStruct(subDefs(keep), names(keep), elems{k}, fieldType, elemPath);
    end
    if strcmp(fieldType, 'ontology_term')
        elems{k} = completeFromValueSet(def, elems{k});
        checkTerm(def, elems{k}, elemPath);
    end
end
if any(strcmp(shapeKind, {'cell', 'count'}))
    % a count's series too ([a series of counts is one block], Jess Haley,
    % 2026-12-16): one block of arrays or blocks of one count each, not both
    seriesShape(subDefs, elems, path);
end
if isArray
    out = mergeRagged(elems, names);
else
    out = elems{1};
end
end

% -------------------------------------------------------------------------

function c = chosenLeaf(choice, el, path)
% the one leaf of CHOICE whose tag slot EL carries ([a field may be typed as
% one of two value leaves], Jess Haley, 2026-12-03)
if ~isstruct(el) || ~isscalar(el)
    error('did2:build:typeMismatch', '"%s" must be a struct.', path);
end
has = arrayfun(@(x) isfield(el, x.tag) && ~isempty(el.(x.tag)), choice);
if nnz(has) ~= 1
    error('did2:build:leafChoice', ...
        ['"%s" is one of [%s] and must carry exactly one of the slots [%s]; ' ...
         'it carries %d.'], path, strjoin({choice.leaf}, ', '), ...
        strjoin({choice.tag}, ', '), nnz(has));
end
c = choice(has);
end

function seriesShape(subDefs, elems, path)
%SERIESSHAPE A value cell's series in one shape, not a mix of the two
%   ([one shape for measured numbers], plan section 8, answer 4): the old
%   shape is an array of cells of one number each; the new one is ONE cell
%   whose canonical field (and source_numeric) is an array. And a cell states
%   what the source wrote once: source_value (old) or source_numeric (new).
series = {};
for j = 1:numel(subDefs)
    if isfield(subDefs{j}, 'series') && subDefs{j}.series
        series{end+1} = char(subDefs{j}.name); %#ok<AGROW>
    end
end
for k = 1:numel(elems)
    e = elems{k};
    if isfield(e, 'source_value') && isfield(e, 'source_numeric')
        error('did2:build:ruleViolated', ...
            ['"%s" gives both source_value (old shape) and source_numeric (new ' ...
             'shape); the source''s number has one place.'], path);
    end
    for j = 1:numel(series)
        if ~isfield(e, series{j}) || isscalar(e.(series{j}))
            continue;
        end
        if numel(elems) > 1
            error('did2:build:notScalar', ...
                ['"%s(%d).%s" holds %d numbers in a series of %d cells: a series is ' ...
                 'one cell of arrays (new shape) or cells of one number each (old ' ...
                 'shape), not both.'], path, k, series{j}, numel(e.(series{j})), numel(elems));
        end
        if isfield(e, 'source_value')
            error('did2:build:ruleViolated', ...
                ['"%s.%s" is a series (new shape), so what the source wrote is ' ...
                 'source_numeric, not source_value.'], path, series{j});
        end
    end
end
end

% -------------------------------------------------------------------------

function value = sourceUnitValue(value, fieldType, path)
%SOURCEUNITVALUE A `source_unit` in the shape the schema declares for it.
%   On the term shape text is an error; on the char shape a term is its name
%   (its node when it has no name).
arguments
    value
    fieldType (1,:) char
    path (1,:) char
end
isText = ischar(value) || (isstring(value) && isscalar(value));
if strcmp(fieldType, 'ontology_term')
    if isText || iscellstr(value) || isstring(value)
        error('did2:build:sourceUnitNotATerm', ...
            ['"%s" is a term on the schema in use (DID-schema ' ...
             'V_eta_source_unit_plan.md): give the unit''s registered term, ' ...
             'did2.build.term(NODE, NAME), not the text "%s". The builder does ' ...
             'not guess a term from a spelling.'], path, strjoin(cellstr(value), '", "'));
    end
    if iscell(value) && any(cellfun(@(x) ischar(x) || isstring(x), value))
        error('did2:build:sourceUnitNotATerm', ...
            ['"%s" is a term on the schema in use (DID-schema ' ...
             'V_eta_source_unit_plan.md): give each unit as a term, ' ...
             'did2.build.term(NODE, NAME), not as text.'], path);
    end
elseif isstruct(value) && isscalar(value) && (isfield(value, 'name') || isfield(value, 'node'))
    name = '';
    if isfield(value, 'name'); name = strtrim(char(value.name)); end
    if isempty(name) && isfield(value, 'node'); name = strtrim(char(value.node)); end
    value = name;
end
end

function s = fillStruct(subDefs, names, given, fieldType, path)
given = given(1);
extra = reshape(setdiff(fieldnames(given), names, 'stable'), 1, []);
if ~isempty(extra)
    error('did2:build:unknownField', ...
        '"%s" has no field(s) %s. Declared: %s.', path, ...
        strjoin(strcat('"', extra, '"'), ', '), strjoin(names, ', '));
end
s = struct();
for j = 1:numel(subDefs)
    name = names{j};
    subPath = [path '.' name];
    if isfield(given, name) && ~isAbsent(given.(name))
        s.(name) = fillField(subDefs{j}, given.(name), subPath);
    elseif logical(getOr(subDefs{j}, 'mustBeNonEmpty', false)) ...
            && ~gapScope('-has', subPath)
        % [gap accepted when the report lists it]: excused only when the
        % run's migration report lists this path (did2.build.document 'Gaps')
        error('did2:build:missingField', '"%s" is required.', subPath);
    end
end
if strcmp(fieldType, 'ontology_term') && ~hasText(s, 'node') && ~hasText(s, 'name')
    error('did2:build:emptyTerm', ...
        '"%s" is an ontology term with neither a node nor a name.', path);
end
end

function elems = toElements(value, fieldType, path)
isTerm = strcmp(fieldType, 'ontology_term');
if isTerm && (ischar(value) || isstring(value))
    value = cellstr(value);
end
if isstruct(value)
    elems = num2cell(reshape(value, 1, []));
elseif iscell(value)
    elems = reshape(value, 1, []);
    for k = 1:numel(elems)
        if isTerm && (ischar(elems{k}) || (isstring(elems{k}) && isscalar(elems{k})))
            elems{k} = struct('name', char(elems{k}));
        elseif ~(isstruct(elems{k}) && isscalar(elems{k}))
            error('did2:build:typeMismatch', ...
                'Element %d of "%s" must be a scalar struct, got %s.', ...
                k, path, class(elems{k}));
        end
    end
else
    error('did2:build:typeMismatch', ...
        '"%s" must be a struct (declared type %s), got %s.', ...
        path, fieldType, class(value));
end
end

function out = fillLeaf(def, value, fieldType, isArray, path)
if isArray && strcmp(fieldType, 'char')
    % A LIST OF TEXT is `char` with mustBeScalar false, as every other list is
    % its primitive with mustBeScalar false (Decided by Jess Haley, 2026-12-27
    % [one consistency batch], did-schema did_v2_go_forward_class_audit.md;
    % the 2026-12-27 v2 schema review's D7; VH-Lab/DID-matlab#750). The three
    % fields did-schema types `string` today (entity.global_identifiers,
    % ingestion_manifest.file_paths, a covariate's `text`) become that. Both
    % spellings are filled the same way, so the schema's switch changes no
    % document this builder writes.
    fieldType = 'string';
end
switch fieldType
    case {'char', 'did_uid', 'timestamp', 'date'}
        if isstring(value) && isscalar(value)
            value = char(value);
        end
        if ~(ischar(value) && (isempty(value) || isrow(value)))
            error('did2:build:typeMismatch', ...
                '"%s" must be text (declared type %s), got %s.', path, fieldType, class(value));
        end
    case 'string'
        if isstring(value)
            if isscalar(value)
                value = char(value);
            else
                value = cellstr(value);
            end
        end
        if ~(ischar(value) || iscellstr(value))
            error('did2:build:typeMismatch', ...
                '"%s" must be text or a list of text, got %s.', path, class(value));
        end
    case 'boolean'
        if isnumeric(value) && all(value(:) == 0 | value(:) == 1)
            value = logical(value);
        end
        if ~islogical(value)
            error('did2:build:typeMismatch', '"%s" must be true/false, got %s.', path, class(value));
        end
    case 'integer'
        % a whole number or NaN for a missing position (Jess Haley 2026-10-22
        % [missing integers], O4a)
        if ~(isnumeric(value) && isreal(value) && all(mod(value(~isnan(value)), 1) == 0))
            error('did2:build:typeMismatch', '"%s" must be an integer (or NaN for a missing one).', path);
        end
        value = double(value);
    case 'double'
        if ~isnumeric(value)
            error('did2:build:typeMismatch', '"%s" must be numeric, got %s.', path, class(value));
        end
        value = double(value);
    case 'matrix'
        if ~(isnumeric(value) || islogical(value))
            error('did2:build:typeMismatch', '"%s" must be a numeric array, got %s.', path, class(value));
        end
    case 'number_or_text'
        % [source numeric is number or text] (Jess Haley, 2026-11-19, did-schema
        % did_v2_numeric_shape_plan.md [numeric step 3 leftovers] (1)): a field
        % that keeps what the source wrote in the source's own type -- a number
        % (0.03) where v1 stored a number, text ("0.030") where v1 stored text.
        % A real number, or one row of text; nothing else (not true/false, not
        % a struct or a cell). A text value is kept verbatim.
        if isstring(value) && isscalar(value)
            value = char(value);
        end
        if ischar(value) && (isempty(value) || isrow(value))
            % text, as given
        elseif isnumeric(value) && isreal(value)
            value = double(value);
            if ~isArray && ~isscalar(value)
                error('did2:build:notScalar', '"%s" must be a single number, or text.', path);
            end
        else
            error('did2:build:typeMismatch', ...
                '"%s" must be a number or text (declared type %s), got %s.', path, fieldType, class(value));
        end
    otherwise
        error('did2:build:unknownType', ...
            ['"%s" has declared type "%s", which this builder does not know ' ...
             'how to check. Teach private/fillField.m the type rather than ' ...
             'passing the value through unchecked.'], path, fieldType);
end
if ~isArray && any(strcmp(fieldType, {'boolean', 'integer', 'double'})) && ~isscalar(value)
    error('did2:build:notScalar', '"%s" must be a single value.', path);
end
constraints = getOr(def, 'constraints', struct());
if isstruct(constraints) && isfield(constraints, 'enum') && ~isempty(constraints.enum)
    allowed = reshape(cellstr(string(constraints.enum)), 1, []);
    if ~all(ismember(cellstr(string(value)), allowed))
        error('did2:build:notInEnum', '"%s" is "%s"; allowed: %s.', ...
            path, strjoin(reshape(cellstr(string(value)), 1, []), ', '), strjoin(allowed, ', '));
    end
end
if isstruct(constraints) && isnumeric(value)
    if isfield(constraints, 'minimum') && any(value(:) < constraints.minimum)
        error('did2:build:belowMinimum', '"%s" is below its minimum %g.', path, constraints.minimum);
    end
    if isfield(constraints, 'maximum') && any(value(:) > constraints.maximum)
        error('did2:build:aboveMaximum', '"%s" is above its maximum %g.', path, constraints.maximum);
    end
end
if isstruct(constraints) && isfield(constraints, 'maxLength') && ischar(value) ...
        && numel(value) > constraints.maxLength
    error('did2:build:tooLong', '"%s" is longer than %d characters.', path, constraints.maxLength);
end
out = value;
end

function t = completeFromValueSet(def, t)
%COMPLETEFROMVALUESET A term completed from the field's own value set when the
%   schema lists one (binding.values): the writer's term takes the member's
%   node AND name, so a document carries the schema's label (did-schema #88,
%   Jess Haley 2026-10-22 [vocabulary nodes] L1, L2: the stored name is the
%   ontology label; code matches by node). A member is found
%     1. by NODE, when the term gives one;
%     2. by exact NAME;
%     3. for a relation or entity-type value set, by the node
%        did2.build.vocabulary gives the name as a handle ('member_of' ->
%        RO:0002350), so a writer's handle still finds its member when the
%        schema's name is the label ("member of").
%   Nothing is guessed beyond that: an unmatched term is left as given, and
%   whether it is admissible is the binding check's question (strictMode
%   'BindingConformance'), not the builder's.
%
%   CLOCKS (binding root did_clocktype). Decided by Jess Haley, 2026-10-26
%   [clock terms get nodes] (did-schema V_eta_go_forward_class_audit.md): the
%   four clock values have nodes (did2.build.vocabulary 'clock'), and the
%   schema's binding still lists them with EMPTY nodes until DID-matlab and
%   NDI-matlab compare by node. So a clock is written WITH its decided node
%   now: a name matched to a member that has no node yet takes the node from
%   did2.build.vocabulary('clock', name), keeping the schema's name. That
%   cannot be refused while the schema's nodes are empty: the binding check
%   (did2.schema.cache, 'bindingValueNotInSet') admits a value whose node is
%   in no member when its NAME is, and checkTerm skips a field with its own
%   closed (`required`) value list; a `preferred` list's term is checked
%   against the term registry (VH-Lab/DID-matlab#788). Once did-schema fills the nodes, step 1 matches by node and
%   the document takes the schema's name (the label) with no change here.
constraints = getOr(def, 'constraints', struct());
if ~isstruct(constraints) || ~isfield(constraints, 'binding') ...
        || ~isstruct(constraints.binding) || ~isfield(constraints.binding, 'values')
    return;
end
members = asDefs(constraints.binding.values);
hit = 0;
if hasText(t, 'node')
    for k = 1:numel(members)
        if isfield(members{k}, 'node') && strcmpi(char(members{k}.node), strtrim(char(t.node)))
            hit = k;
            break;
        end
    end
elseif hasText(t, 'name')
    for k = 1:numel(members)
        if isfield(members{k}, 'name') && strcmp(char(members{k}.name), char(t.name))
            hit = k;
            break;
        end
    end
    kind = vocabularyKind(constraints.binding);
    if hit == 0 && ~isempty(kind)
        want = did2.build.vocabulary(kind, char(t.name));
        for k = 1:numel(members)
            if ~isempty(want) && isfield(members{k}, 'node') ...
                    && strcmpi(char(members{k}.node), want)
                hit = k;
                break;
            end
        end
    end
end
if hit == 0
    return;
end
node = '';
if isfield(members{hit}, 'node'); node = char(members{hit}.node); end
if isempty(node) && strcmp(vocabularyKind(constraints.binding), 'clock') ...
        && ~hasText(t, 'node')
    % [clock terms get nodes]: the decided node, while the schema's is empty
    node = did2.build.vocabulary('clock', char(members{hit}.name));
end
if ~isempty(node)
    t.node = node;
end
if isfield(members{hit}, 'name') && ~isempty(char(members{hit}.name))
    t.name = char(members{hit}.name);
end
t = orderfields(t, intersect({'node', 'name'}, fieldnames(t), 'stable'));
end

function kind = vocabularyKind(binding)
kind = '';
root = '';
if isfield(binding, 'root'); root = char(binding.root); end
if startsWith(root, 'did_relation')
    kind = 'relation';
elseif strcmp(root, 'did_entity_type')
    kind = 'entity_type';
elseif strcmp(root, 'did_clocktype')
    kind = 'clock';   % [clock terms get nodes]
end
end

function tf = hasText(s, name)
tf = isfield(s, name) && ~isempty(strtrim(char(s.(name))));
end

function v = getOr(s, name, default)
if isstruct(s) && isfield(s, name) && ~isempty(s.(name))
    v = s.(name);
else
    v = default;
end
end
