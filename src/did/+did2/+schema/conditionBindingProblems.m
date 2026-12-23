function [formProblems, listProblems, governed] = conditionBindingProblems(conditions, chain, registry)
%CONDITIONBINDINGPROBLEMS What a document's `conditions` break of their
%   variables' condition bindings.
%
%   [FORMPROBLEMS, LISTPROBLEMS, GOVERNED] = did2.schema.conditionBindingProblems( ...
%       CONDITIONS, CHAIN, REGISTRY)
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
%     requires_condition  (optional) {variable, values}: the same
%                         `conditions` list holds a condition of that
%                         variable, and, when `values` is given, its term is
%                         one of them (a level's filter is named only beside
%                         the reduction that uses it)
%
%   CONDITIONS is the document's `conditions` (a struct array, or a cell of
%   structs as jsondecode gives rows of unlike shape). CHAIN is its class
%   chain (cellstr). REGISTRY is the parsed binding_registry_meta.json ([] =
%   the shared schema cache's).
%
%   FORMPROBLEMS (cellstr) are value-form and requires_condition breaks,
%   LISTPROBLEMS (cellstr) closed-list breaks; did2.build raises the first
%   under strictMode('BindingConformance') (rule condition_binding) and the
%   second under strictMode('TermRegistry') (did2:build:valueOutsideSet), as
%   it does a statement's own closed list (did2.schema.valueInSet).
%   GOVERNED is the number of conditions a row governed (the denominator).
%
%   A variable is matched by node (did2.schema.curieKey: prefix by key,
%   spelling or synonym, ignoring case), else, when the condition's variable
%   has no node, by name ignoring case. A row naming an unknown value_form,
%   or a `values` list on a form other than `term`, is an error
%   (did2:schema:badConditionBinding): a row the checker cannot read is not
%   skipped.
%
%   See also did2.schema.valueInSet, did2.schema.unitBindingProblems.

formProblems = {};
listProblems = {};
governed = 0;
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
    elseif hasValues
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
end

% ===================== helpers =============================================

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
