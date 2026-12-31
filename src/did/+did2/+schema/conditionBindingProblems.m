function [formProblems, listProblems, governed] = conditionBindingProblems(conditions, chain, registry, document)
%CONDITIONBINDINGPROBLEMS What a document's `conditions` break of their
%   variables' condition bindings.
%
%   [FORMPROBLEMS, LISTPROBLEMS, GOVERNED] = did2.schema.conditionBindingProblems( ...
%       CONDITIONS, CHAIN, REGISTRY, DOCUMENT)
%
%   DID-schema's binding_registry_meta.json may carry `condition_bindings`:
%   one row per condition variable a class's `conditions` entries are checked
%   against. Built for did-schema#628, the pyramid reduction terms (Decided
%   by Jess Haley, 2026-12-22, did-schema did_v2_go_forward_class_audit.md
%   [the pyramid reduction terms]: "Checking the value kind and closed list
%   of a data body's conditions (filter order, filter type) waits for a
%   registry place for condition bindings and a DID-matlab check"; and
%   [anti-aliased decimation is a reduction], [pyramid levels are coarser
%   versions of the signal they sit on]). A row is
%
%     variable            {node, name}: the condition's variable
%     class               a class name, or a list of them: the row governs a
%                         condition of a document whose class chain (CHAIN)
%                         holds one of them (e.g. `data_body`, so both body
%                         classes)
%     value_form          the entry's one value form: `term`, `numeric`,
%                         `count`, `text` or `logical`. `numeric` also admits
%                         the old shape's `quantity` (one number); `count`
%                         holds one whole number >= 0
%     values              (optional, `term` only) the CLOSED list of {node,
%                         name} terms the condition admits; an empty list
%                         admits nothing yet
%     values_when         (optional, only with `values`) {field, equals}:
%                         the closed list governs only a document whose
%                         field FIELD equals EQUALS (e.g. `redundant` true,
%                         a reduced pyramid level); on any other document
%                         only the value form is checked. A field the
%                         document does not give does not equal anything.
%                         did-schema#643 (Decided by Jess Haley, 2026-12-26,
%                         did_v2_go_forward_class_audit.md [the statistics a
%                         pyramid level names]: "the closed list of
%                         statistics governs only a `redundant` body")
%     requires_condition  (optional) {variable, values}: the same
%                         `conditions` list holds a condition of that
%                         variable, and, when `values` is given, its term is
%                         one of them (a level's filter is named only beside
%                         the reduction that uses it)
%     required            (optional, logical; true only with
%                         requires_condition or required_when) true: a
%                         document the row governs that meets the row's
%                         requires_condition and its required_when (each
%                         when given) must give a condition of this
%                         variable. did-schema#643 (Decided by Jess Haley,
%                         2026-12-26 [a decimated level names its filter]:
%                         a level whose statistic is anti-aliased
%                         decimation must record its filter type, filter
%                         order and cutoff)
%     required_when       (optional, only with `required` true) {field,
%                         node}: the row is required only on a document
%                         whose field FIELD is a term whose node is NODE
%                         (matched as a variable is, by did2.schema.
%                         curieKey), e.g. {field: "variable", node:
%                         "EMPTY:0000548"}: a rig's epoch file format
%                         assertion gives its epoch file role. A document
%                         that does not give FIELD, or gives another term,
%                         is not required to. A row without the key is
%                         checked as before. For did-schema#653 ([rig file
%                         kinds state their role], Jess Haley,
%                         2026-12-27); the key's name and shape are the
%                         builder's
%
%   CONDITIONS is the document's `conditions` (a struct array, or a cell of
%   structs as jsondecode gives rows of unlike shape). CHAIN is its class
%   chain (cellstr). REGISTRY is the parsed binding_registry_meta.json ([] =
%   the shared schema cache's). DOCUMENT (optional) is the flat document the
%   conditions belong to, read only for a row's `values_when` and
%   `required_when`; omitted, it gives no field, so a `values_when` list
%   governs nothing and a `required_when` row requires nothing.
%
%   FORMPROBLEMS (cellstr) are value-form, requires_condition and required
%   breaks,
%   LISTPROBLEMS (cellstr) closed-list breaks; did2.build raises the first
%   under strictMode('BindingConformance') (rule condition_binding) and the
%   second under strictMode('TermRegistry') (did2:build:valueOutsideSet), as
%   it does a statement's own closed list (did2.schema.valueInSet).
%   GOVERNED is the number of conditions a row governed (the denominator);
%   a required condition that is missing is a problem, not a governed
%   condition.
%
%   A variable is matched by node (did2.schema.curieKey: prefix by key,
%   spelling or synonym, ignoring case), else, when the condition's variable
%   has no node, by name ignoring case. A row naming an unknown value_form,
%   a `values` list on a form other than `term`, a `values_when` that is not
%   {field, equals} or has no `values` beside it, a `required` that is not
%   one logical or is true with neither requires_condition nor
%   required_when beside it, or a `required_when` that is not {field, node}
%   or stands on a row that is not `required` true, is an error
%   (did2:schema:badConditionBinding): a row the checker cannot read is not
%   skipped.
%
%   See also did2.schema.valueInSet, did2.schema.unitBindingProblems.

formProblems = {};
listProblems = {};
governed = 0;
if nargin < 4 || ~isstruct(document) || ~isscalar(document)
    document = struct();
end
if nargin < 3 || isempty(registry)
    try
        registry = did2.schema.cache.shared().bindingRegistry;
    catch
        return;
    end
end
if ~isstruct(registry) || ~isfield(registry, 'condition_bindings') ...
        || isempty(registry.condition_bindings)
    return;
end
rows = asCells(registry.condition_bindings);
chain = cellstr(chain);
entries = asCells(conditions);
for k = 1:numel(entries)
    c = entries{k};
    if ~isstruct(c) || ~isfield(c, 'variable')
        continue;
    end
    row = findRow(rows, c.variable, chain);
    if isempty(row)
        continue;
    end
    governed = governed + 1;
    varName = textOf(row.variable, 'name');
    where = sprintf('condition %d ("%s")', k, varName);
    form = textOf(row, 'value_form');
    hasValues = isfield(row, 'values');
    if ~any(strcmp(form, {'term', 'numeric', 'count', 'text', 'logical'}))
        error('did2:schema:badConditionBinding', ...
            ['condition_bindings row "%s" names value_form "%s"; one of term, ' ...
             'numeric, count, text, logical.'], varName, form);
    end
    if isfield(row, 'values_when') && ~hasValues
        error('did2:schema:badConditionBinding', ...
            'condition_bindings row "%s" has a `values_when` but no `values`.', varName);
    end
    if hasValues && ~strcmp(form, 'term')
        error('did2:schema:badConditionBinding', ...
            'condition_bindings row "%s" lists `values` but its value_form is "%s", not term.', ...
            varName, form);
    end
    given = valueForms(c);
    admitted = {form};
    if strcmp(form, 'numeric')
        admitted = {'numeric', 'quantity'};
    end
    if numel(given) ~= 1 || ~any(strcmp(given{1}, admitted))
        formProblems{end+1} = sprintf('%s is given as %s; its binding takes a %s', ...
            where, describe(given), form); %#ok<AGROW>
    elseif strcmp(form, 'count') && ~isCount(c.count)
        formProblems{end+1} = sprintf( ...
            '%s is a count: one whole number >= 0 (got %s)', where, shown(c.count)); %#ok<AGROW>
    elseif hasValues && valuesApply(row, document, varName)
        [tf, reason] = did2.schema.valueInSet(row.variable, c.term, ...
            struct('subject_statement_bindings', {{struct('variable', row.variable, ...
                'values', {row.values})}}));
        if ~tf
            listProblems{end+1} = sprintf('%s: %s', where, reason); %#ok<AGROW>
        end
    end
    if isfield(row, 'requires_condition') && isstruct(row.requires_condition) ...
            && ~isempty(row.requires_condition)
        need = row.requires_condition;
        if ~beside(entries, need)
            formProblems{end+1} = sprintf('%s may be given only beside %s', ...
                where, describeNeed(need)); %#ok<AGROW>
        end
    end
end
% a required condition: a row whose requires_condition the conditions hold
% and whose required_when the document meets (each when given)
for r = 1:numel(rows)
    row = rows{r};
    if ~isstruct(row) || ~isfield(row, 'variable') || ~isfield(row, 'class') ...
            || ~any(ismember(cellstr(row.class), chain)) || ~isRequired(row)
        continue;
    end
    why = {};
    if hasNeed(row)
        need = row.requires_condition;
        if ~beside(entries, need)
            continue;
        end
        why{end+1} = sprintf('the conditions hold %s', describeNeed(need)); %#ok<AGROW>
    end
    if isfield(row, 'required_when')
        w = requiredWhen(row);
        if ~fieldIsNode(document, w.field, w.node)
            continue;
        end
        why{end+1} = sprintf('the document''s `%s` is %s', w.field, w.node); %#ok<AGROW>
    end
    if hasCondition(entries, row.variable)
        continue;
    end
    formProblems{end+1} = sprintf('%s, so they must also give a "%s" condition', ...
        strjoin(why, ' and '), textOf(row.variable, 'name')); %#ok<AGROW>
end
end

% ===================== helpers =============================================

function tf = valuesApply(row, document, varName)
% does ROW's closed list govern DOCUMENT? Always, unless the row's
% `values_when` names a field the document does not give with that value
tf = true;
if ~isfield(row, 'values_when')
    return;
end
w = row.values_when;
field = textOf(w, 'field');
if ~isstruct(w) || ~isscalar(w) || isempty(field) || ~isfield(w, 'equals')
    error('did2:schema:badConditionBinding', ...
        'condition_bindings row "%s" has a `values_when` that is not {field, equals}.', varName);
end
tf = isfield(document, field) && isequal(document.(field), w.equals);
end

function tf = isRequired(row)
% ROW's `required`, checked: one logical, and only beside requires_condition
tf = false;
varName = textOf(row.variable, 'name');
if isfield(row, 'required_when')
    requiredWhen(row);
    if ~isfield(row, 'required') || ~isequal(row.required, true)
        error('did2:schema:badConditionBinding', ...
            'condition_bindings row "%s" has a `required_when` but is not `required` true.', varName);
    end
end
if ~isfield(row, 'required')
    return;
end
if ~islogical(row.required) || ~isscalar(row.required)
    error('did2:schema:badConditionBinding', ...
        'condition_bindings row "%s" has a `required` that is not true or false.', varName);
end
tf = row.required;
if tf && ~hasNeed(row) && ~isfield(row, 'required_when')
    error('did2:schema:badConditionBinding', ...
        ['condition_bindings row "%s" is `required` with neither a requires_condition ' ...
         'nor a required_when beside it.'], varName);
end
end

function tf = hasNeed(row)
% does ROW name a requires_condition?
tf = isfield(row, 'requires_condition') && isstruct(row.requires_condition) ...
    && ~isempty(row.requires_condition);
end

function w = requiredWhen(row)
% ROW's `required_when`, checked: exactly {field, node}, each non-empty
% text; returned with both as char
varName = textOf(row.variable, 'name');
w = row.required_when;
if ~isstruct(w) || ~isscalar(w) || ~isempty(setdiff(fieldnames(w), {'field', 'node'})) ...
        || isempty(textOf(w, 'field')) || isempty(textOf(w, 'node'))
    error('did2:schema:badConditionBinding', ...
        ['condition_bindings row "%s" has a `required_when` that is not {field, node} ' ...
         '(a field name and a term node).'], varName);
end
w = struct('field', textOf(w, 'field'), 'node', textOf(w, 'node'));
end

function tf = fieldIsNode(document, field, node)
% does DOCUMENT give FIELD as a term (or a bare node) whose node is NODE?
tf = false;
if ~isfield(document, field)
    return;
end
v = document.(field);
if iscell(v) && isscalar(v)
    v = v{1};
end
if ischar(v) || isstring(v)
    given = strtrim(char(v));
else
    given = textOf(v, 'node');
end
tf = ~isempty(given) && strcmp(did2.schema.curieKey(given), did2.schema.curieKey(node));
end

function tf = hasCondition(entries, variable)
% does ENTRIES hold a condition of VARIABLE (whatever its value)?
tf = false;
for k = 1:numel(entries)
    e = entries{k};
    if isstruct(e) && isfield(e, 'variable') && sameTerm(variable, e.variable)
        tf = true;
        return;
    end
end
end

function row = findRow(rows, variable, chain)
% the first row for VARIABLE whose class is in CHAIN
row = [];
for k = 1:numel(rows)
    r = rows{k};
    if ~isstruct(r) || ~isfield(r, 'variable') || ~isfield(r, 'class')
        continue;
    end
    if ~any(ismember(cellstr(r.class), chain))
        continue;
    end
    if sameTerm(r.variable, variable)
        row = r;
        return;
    end
end
end

function tf = beside(entries, need)
% does ENTRIES hold a condition of NEED.variable whose term is one of
% NEED.values (any term when NEED names none)?
tf = false;
values = {};
if isfield(need, 'values')
    values = asCells(need.values);
end
for k = 1:numel(entries)
    e = entries{k};
    if ~isstruct(e) || ~isfield(e, 'variable') || ~sameTerm(need.variable, e.variable)
        continue;
    end
    if isempty(values)
        tf = true;
        return;
    end
    if isfield(e, 'term') && isstruct(e.term) && isscalar(e.term) ...
            && any(cellfun(@(v) sameTerm(v, e.term), values))
        tf = true;
        return;
    end
end
end

function tf = sameTerm(a, b)
% two terms are one when their nodes match by key; a term with no node
% matches by name, ignoring case
if ischar(b) || isstring(b)
    b = struct('node', '', 'name', char(b));
end
na = textOf(a, 'node');
nb = textOf(b, 'node');
if ~isempty(na) && ~isempty(nb)
    tf = strcmp(did2.schema.curieKey(na), did2.schema.curieKey(nb));
elseif isempty(nb)
    tf = ~isempty(textOf(b, 'name')) && strcmpi(textOf(a, 'name'), textOf(b, 'name'));
else
    tf = false;
end
end

function given = valueForms(entry)
% the value forms ENTRY carries (as did2.build's checkRules reads them)
given = {};
forms = {'term', 'quantity', 'numeric', 'count', 'text', 'matrix', 'logical'};
for f = 1:numel(forms)
    if isfield(entry, forms{f}) && ~absent(entry.(forms{f}))
        given{end+1} = forms{f}; %#ok<AGROW>
    end
end
if ~any(strcmp(given, 'numeric')) && isfield(entry, 'source_numeric') ...
        && ~absent(entry.source_numeric)
    given{end+1} = 'numeric';
end
end

function tf = absent(v)
% [] , '' , "" , {} and a 0x0 struct (as did2.build's isAbsent)
if isstring(v)
    tf = isempty(v) || (isscalar(v) && strlength(v) == 0);
else
    tf = isempty(v);
end
end

function tf = isCount(v)
tf = isnumeric(v) && isscalar(v) && isreal(v) && isfinite(v) ...
    && v >= 0 && double(v) == round(double(v));
end

function s = describe(given)
if isempty(given)
    s = 'no value';
else
    s = strjoin(given, ' and ');
end
end

function s = describeNeed(need)
s = sprintf('a "%s" condition', textOf(need.variable, 'name'));
if isfield(need, 'values') && ~isempty(need.values)
    vals = asCells(need.values);
    names = cellfun(@(v) textOf(v, 'name'), vals, 'UniformOutput', false);
    s = sprintf('%s of %s', s, strjoin(names, ' or '));
end
end

function s = shown(v)
if isnumeric(v) || islogical(v)
    s = mat2str(v);
else
    s = class(v);
end
end

function c = asCells(x)
if isempty(x)
    c = {};
elseif iscell(x)
    c = reshape(x, 1, []);
elseif isstruct(x)
    c = reshape(num2cell(x), 1, []);
else
    c = {};
end
end

function v = textOf(s, f)
v = '';
if isstruct(s) && isfield(s, f) && ~isempty(s.(f)) && (ischar(s.(f)) || isstring(s.(f)))
    v = strtrim(char(s.(f)));
end
end
