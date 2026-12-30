function [problems, inspected] = statisticsProblems(el, nReadings, path, excused, cellDefs)
%STATISTICSPROBLEMS What a quantity value cell's `aggregate` and `statistics` break.
%
%   [PROBLEMS, INSPECTED] = did2.schema.statisticsProblems(EL, NREADINGS, PATH, EXCUSED)
%   [PROBLEMS, INSPECTED] = did2.schema.statisticsProblems(..., CELLDEFS)
%   reads one quantity value cell EL (a scalar struct: voltage's cell, a
%   count's block, ...) and returns, as a cellstr, one line per break of the
%   rules below. INSPECTED is the number of `statistics` entries read (the
%   denominator; 0 when the cell has none). NREADINGS is how many readings the
%   value holds (the canonical field's numbers, or the source's when the
%   canonical is absent; 0 = not known, then the per-position rule is not
%   checked). PATH names EL in the lines. EXCUSED is the paths the run's
%   migration report lists as gaps (did2.schema.reportedGaps), {} if none.
%   CELLDEFS is the declaration of EL's fields as the loaded schema gives it
%   (a cell of field definitions or a struct array: the value cell's
%   sub-fields), {} when the caller has none; it says whether a statistics
%   entry declares `conditions` (THE CONDITIONS, below).
%
%   THE DECISION. Decided by Jess Haley, 2026-12-27 [a value carries its
%   statistics], did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   "every quantity value kind gets two optional fields in its shared cell:
%   `aggregate`, a term saying what the value is (mean, median, maximum, ...;
%   absent = a single measurement) ... and `statistics`, an open list of what
%   is reported alongside the value (standard deviation, standard error,
%   range, confidence interval, sample size, ...), each entry in the shared
%   entry shape (variable = the statistic's term; numeric or count; its own
%   unit, checked like a condition's), a series value's entry having one
%   number per position." Built in VH-Lab/DID-matlab#745.
%
%   THE RULES (each line names the one it breaks):
%     aggregate   ONE term {node, name} with a node or a name. (Whether it is
%                 registered is the term registry's check, did2.build's
%                 private/checkTerm and did2.build.unregisteredTerms; which
%                 terms it admits is its binding's.)
%     statistics  a list of entries, each a struct, each with
%       - a `variable` (the statistic's term);
%       - exactly ONE value form, `numeric` or `count` (the shared entry's
%         one-value-form rule, as conditions_one_value);
%       - `count` whole numbers >= 0, with no `unit`, `source_unit`,
%         `source_numeric` or `tolerance` beside it ("a count has no unit",
%         did-schema did_v2_numeric_shape_plan.md section 4);
%       - `source_numeric` one number per number of `numeric`, and
%         `tolerance` {minus, plus} non-negative, only with `numeric` (the
%         new-shape entry rules, checkRules/newShapeFields);
%       - ONE NUMBER PER POSITION: as many numbers as the value has readings
%         (one for a single value);
%       - a canonical: an entry giving `source_numeric` but no `numeric` holds
%         one only when EXCUSED names a field under the entry ([canonical
%         absent only as needs info], [gap accepted when the report lists
%         it]), as a value cell's canonical;
%       - `conditions` (THE CONDITIONS, below), checked only where CELLDEFS
%         declares it on the entry.
%
%   THE CONDITIONS. Decided by Jess Haley, 2026-12-29 [a confidence interval
%   is two entries], did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   a confidence interval is two entries, lower confidence limit
%   (STATO:0000315) and upper confidence limit (STATO:0000314), and the
%   interval's level (95%, ...) is a condition on each limit. Built in
%   VH-Lab/DID-matlab#770, siblings first: did-schema then declares
%   `conditions` on the shared statistics entry. The declaration is READ, so
%   this works before and after that lands:
%     - CELLDEFS declares `conditions` with sub-fields on the `statistics`
%       entry: each entry's `conditions` is a list of entries in the shared
%       condition-entry shape of T6 (a statement's `conditions`), each with
%       a `variable`; exactly ONE value form (term, quantity or numeric,
%       count, text, matrix, logical; a `source_numeric` alone is the
%       numeric form), as conditions_one_value; the new numeric shape's
%       fields only with their form (source_numeric and tolerance with
%       numeric, unit and source_unit with numeric); ONE value ("a one-value
%       fact"; a `numeric` array is one value, as a condition's); a
%       canonical absent only when EXCUSED names it, as for the entry's own
%       `numeric`; and a variable at most once among one entry's conditions.
%     - CELLDEFS does not declare it (did-schema before its side lands, or a
%       caller with no declaration): not read here. An entry carrying
%       `conditions` is then what any undeclared field of an entry is, and
%       is refused where those are: by the builder's fill
%       (did2:build:unknownField, private/fillField) and by the validator's
%       value-cell walk (did2.schema.cache, did2:validation:quantityShape),
%       exactly as before.
%   Which variable states a limit's level (confidence level, STATO:0000561)
%   is the term registry's and the bindings' question, not checked here.
%
%   A field EL does not give, or gives as [] (an absent JSON key after
%   decoding), is not given. An entry's unit against its variable's
%   `unit_bindings` row is did2.schema.unitBindingProblems' (it reads every
%   {variable, source_unit} entry, a statistic's included), as a condition's.
%
%   Read the same way before and after did-schema declares the fields: a cell
%   that gives neither has nothing to check.
%
%   See also did2.build.statistic, did2.build.valueCell, did2.schema.cache.
arguments
    el
    nReadings (1,1) double = 0
    path (1,:) char = 'value'
    excused = {}
    cellDefs = {}
end
problems = {};
inspected = 0;
if ~isstruct(el) || ~isscalar(el)
    return;
end
excused = cellstr(excused);
conditionsDeclared = declaresConditions(cellDefs);

if isfield(el, 'aggregate') && ~absent(el.aggregate)
    a = el.aggregate;
    if ~(isstruct(a) && isscalar(a) && (hasText(a, 'node') || hasText(a, 'name')))
        problems{end+1} = sprintf(['%s.aggregate: one statistic term {node, name} ' ...
            '(a mean, a median, a maximum, ...); absent for a single measurement.'], path);
    end
end

if ~isfield(el, 'statistics') || absent(el.statistics)
    return;
end
st = el.statistics;
if isstruct(st)
    st = num2cell(reshape(st, 1, []));
elseif ~iscell(st)
    problems{end+1} = sprintf('%s.statistics: a list of entries, got %s.', path, class(st));
    return;
end
inspected = numel(st);
for k = 1:numel(st)
    e = st{k};
    where = sprintf('%s.statistics(%d)', path, k);
    if ~isstruct(e) || ~isscalar(e)
        problems{end+1} = sprintf('%s: an entry is one struct, got %s.', where, class(e)); %#ok<AGROW>
        continue;
    end
    if ~isfield(e, 'variable') || absent(e.variable)
        problems{end+1} = sprintf('%s: no `variable` (the statistic''s term).', where); %#ok<AGROW>
    end
    if conditionsDeclared && isfield(e, 'conditions') && ~absent(e.conditions)
        problems = [problems, conditionProblems(e.conditions, [where '.conditions'], ...
            excused)]; %#ok<AGROW>
    end
    hasNumeric = isfield(e, 'numeric') && ~absent(e.numeric);
    hasCount = isfield(e, 'count') && ~absent(e.count);
    hasSource = isfield(e, 'source_numeric') && ~absent(e.source_numeric);
    if hasNumeric && hasCount
        problems{end+1} = sprintf(['%s: gives both `numeric` and `count`; an entry ' ...
            'holds exactly one value form.'], where); %#ok<AGROW>
        continue;
    end
    if hasCount
        c = e.count;
        if ~(isnumeric(c) && isreal(c) && all(isfinite(c(:))) && all(c(:) >= 0) ...
                && all(c(:) == round(c(:))))
            problems{end+1} = sprintf('%s.count: whole numbers >= 0.', where); %#ok<AGROW>
        end
        for f = {'unit', 'source_unit', 'source_numeric', 'tolerance'}
            if isfield(e, f{1}) && ~absent(e.(f{1}))
                problems{end+1} = sprintf(['%s: `%s` beside `count`; a count has no ' ...
                    'unit and no source number.'], where, f{1}); %#ok<AGROW>
            end
        end
        problems = [problems, perPosition(numel(c), nReadings, [where '.count'])]; %#ok<AGROW>
        continue;
    end
    if ~hasNumeric
        if hasSource
            if ~isExcused(where, excused)
                problems{end+1} = sprintf(['%s: states a source_numeric but no ' ...
                    'canonical `numeric`; it may be absent only when the run''s ' ...
                    'migration report lists it ([canonical absent only as needs info]).'], ...
                    where); %#ok<AGROW>
            end
            if isnumeric(e.source_numeric)
                problems = [problems, perPosition(numel(e.source_numeric), nReadings, ...
                    [where '.source_numeric'])]; %#ok<AGROW>
            end
        else
            problems{end+1} = sprintf(['%s: no value: give `numeric` (with its `unit`) ' ...
                'or `count`.'], where); %#ok<AGROW>
        end
        continue;
    end
    x = e.numeric;
    if ~((isnumeric(x) || islogical(x)) && isreal(x))
        problems{end+1} = sprintf('%s.numeric: real numbers.', where); %#ok<AGROW>
        continue;
    end
    problems = [problems, perPosition(numel(x), nReadings, [where '.numeric'])]; %#ok<AGROW>
    if hasSource && isnumeric(e.source_numeric) && numel(e.source_numeric) ~= numel(x)
        problems{end+1} = sprintf(['%s.source_numeric: %d number(s) for %d in `numeric`; ' ...
            'one per number.'], where, numel(e.source_numeric), numel(x)); %#ok<AGROW>
    end
    if isfield(e, 'tolerance') && ~absent(e.tolerance)
        t = e.tolerance;
        ok = isstruct(t) && isscalar(t) && all(isfield(t, {'minus', 'plus'})) ...
            && isnumeric(t.minus) && isnumeric(t.plus) && isscalar(t.minus) ...
            && isscalar(t.plus) && t.minus >= 0 && t.plus >= 0;
        if ~ok
            problems{end+1} = sprintf(['%s.tolerance: {minus, plus}, two non-negative ' ...
                'numbers in `unit`.'], where); %#ok<AGROW>
        end
    end
end
end

% -------------------------------------------------------------------------

function tf = declaresConditions(cellDefs)
% does the declaration CELLDEFS (a value cell's sub-fields) declare
% `conditions`, with sub-fields, on its `statistics` entry?
tf = false;
stats = defNamed(cellDefs, 'statistics');
if isempty(stats) || ~isfield(stats, 'fields')
    return;
end
c = defNamed(stats.fields, 'conditions');
tf = ~isempty(c) && isfield(c, 'fields') && ~isempty(c.fields);
end

function d = defNamed(defs, name)
% the definition named NAME in DEFS (a cell of definitions or a struct
% array), [] when there is none
d = [];
if isstruct(defs)
    defs = num2cell(reshape(defs, 1, []));
elseif ~iscell(defs)
    return;
end
for k = 1:numel(defs)
    x = defs{k};
    if isstruct(x) && isscalar(x) && isfield(x, 'name') && strcmp(char(x.name), name)
        d = x;
        return;
    end
end
end

function p = conditionProblems(c, where, excused)
% one statistics entry's `conditions`: each in the shared condition-entry
% shape (THE CONDITIONS, header)
p = {};
if isstruct(c)
    c = num2cell(reshape(c, 1, []));
elseif ~iscell(c)
    p = {sprintf('%s: a list of condition entries, got %s.', where, class(c))};
    return;
end
seen = {};
for j = 1:numel(c)
    x = c{j};
    here = sprintf('%s(%d)', where, j);
    if ~isstruct(x) || ~isscalar(x)
        p{end+1} = sprintf('%s: a condition is one struct, got %s.', here, class(x)); %#ok<AGROW>
        continue;
    end
    if ~isfield(x, 'variable') || absent(x.variable)
        p{end+1} = sprintf('%s: no `variable` (the condition''s term).', here); %#ok<AGROW>
    else
        seen{end+1} = termKey(x.variable); %#ok<AGROW>
    end
    forms = valueForms(x);
    if numel(forms) ~= 1
        p{end+1} = sprintf(['%s: carries %d value forms (%s); a condition holds exactly ' ...
            'one of term, quantity or numeric, count, text, matrix, logical.'], ...
            here, numel(forms), strjoin(forms, ', ')); %#ok<AGROW>
        continue;
    end
    form = forms{1};
    if isNewShape(x)
        isNumeric = strcmp(form, 'numeric');
        for f = {'source_numeric', 'tolerance', 'unit', 'source_unit'}
            if isfield(x, f{1}) && ~absent(x.(f{1})) && ~isNumeric
                p{end+1} = sprintf(['%s: `%s` goes only with `numeric` in the new ' ...
                    'numeric shape; this condition is given by %s.'], here, f{1}, form); %#ok<AGROW>
            end
        end
    end
    n = valueCount(x, form);
    if n == 0 && strcmp(form, 'numeric') && isfield(x, 'source_numeric') ...
            && ~absent(x.source_numeric) && listedUnder(here, excused)
        n = 1;   % its canonical listed as a gap: the source number is its value
    end
    if n ~= 1
        p{end+1} = sprintf(['%s: carries %d values; a condition is ONE value true of ' ...
            'the whole statistic.'], here, n); %#ok<AGROW>
    end
end
seen = seen(~cellfun(@isempty, seen));
if numel(seen) < 2
    return;
end
[u, ~, idx] = unique(seen);
twice = u(accumarray(idx(:), 1) > 1);
if ~isempty(twice)
    p{end+1} = sprintf('%s: variable(s) %s appear more than once; a condition''s variable appears once.', ...
        where, strjoin(reshape(twice, 1, []), ', '));
end
end

function given = valueForms(x)
% the value forms a condition entry carries (as did2.build's
% conditions_one_value reads them)
given = {};
for f = {'term', 'quantity', 'numeric', 'count', 'text', 'matrix', 'logical'}
    if isfield(x, f{1}) && ~absent(x.(f{1}))
        given{end+1} = f{1}; %#ok<AGROW>
    end
end
if ~any(strcmp(given, 'numeric')) && isfield(x, 'source_numeric') && ~absent(x.source_numeric)
    given{end+1} = 'numeric';
end
end

function tf = isNewShape(x)
% a condition carrying a field only the new numeric shape has
tf = false;
for f = {'numeric', 'source_numeric', 'tolerance'}
    if isfield(x, f{1}) && ~absent(x.(f{1}))
        tf = true;
        return;
    end
end
end

function n = valueCount(x, form)
% how many values the condition's one value form holds (a `numeric` or
% `matrix` array is ONE value, as a condition's)
v = [];
if isfield(x, form); v = x.(form); end
switch form
    case 'quantity'
        n = 0;
        if isstruct(v) && isfield(v, 'value'); n = numel(v.value); end
    case {'numeric', 'matrix'}
        n = double(~absent(v));
    case 'text'
        n = double(~absent(v));
        if ischar(v) && size(v, 1) > 1; n = size(v, 1); end
        if isstring(v); n = numel(v); end
    otherwise   % term (a struct per value), count, logical
        n = numel(v);
end
end

function tf = listedUnder(here, excused)
% a gap the run's report lists at HERE or under it
norm = @(q) regexprep(char(q), '\(1\)', '');
h = norm(here);
tf = false;
for k = 1:numel(excused)
    g = norm(excused{k});
    if strcmp(g, h) || startsWith(g, [h '.'])
        tf = true;
        return;
    end
end
end

function s = termKey(t)
% a comparable identity for a term: its node, else its name
s = '';
if isstruct(t) && isscalar(t) && isfield(t, 'node') && ~isempty(t.node)
    s = char(did2.schema.curieKey(char(t.node)));
elseif isstruct(t) && isscalar(t) && isfield(t, 'name')
    s = char(t.name);
elseif ischar(t) || isstring(t)
    s = char(t);
end
end

function p = perPosition(nGiven, nReadings, where)
% one number per position of the value (one for a single value)
p = {};
if nReadings > 0 && nGiven ~= nReadings
    p = {sprintf(['%s: %d number(s) for a value of %d reading(s); a statistic ' ...
        'holds one number per position.'], where, nGiven, nReadings)};
end
end

function tf = isExcused(where, excused)
% a gap the run's report lists under the entry (its `numeric`), or under the
% whole list (one gap for every entry), as a value cell's (missingCanonical)
norm = @(p) regexprep(char(p), '\(1\)', '');
here = norm(where);
list = regexprep(here, '\(\d+\)$', '');
tf = false;
for k = 1:numel(excused)
    g = norm(excused{k});
    if strcmp(g, here) || startsWith(g, [here '.']) || strcmp(g, list) ...
            || startsWith(g, [list '.'])
        tf = true;
        return;
    end
end
end

function tf = absent(v)
if isstruct(v)
    tf = isempty(v) || (isscalar(v) && isempty(fieldnames(v)));
elseif isstring(v)
    tf = isempty(v) || (isscalar(v) && strlength(v) == 0);
else
    tf = isempty(v);
end
end

function tf = hasText(s, name)
tf = isfield(s, name) && (ischar(s.(name)) || isstring(s.(name))) ...
    && strlength(string(s.(name))) > 0;
end
