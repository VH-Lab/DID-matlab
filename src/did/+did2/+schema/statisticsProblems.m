function [problems, inspected] = statisticsProblems(el, nReadings, path, excused)
%STATISTICSPROBLEMS What a quantity value cell's `aggregate` and `statistics` break.
%
%   [PROBLEMS, INSPECTED] = did2.schema.statisticsProblems(EL, NREADINGS, PATH, EXCUSED)
%   reads one quantity value cell EL (a scalar struct: voltage's cell, a
%   count's block, ...) and returns, as a cellstr, one line per break of the
%   rules below. INSPECTED is the number of `statistics` entries read (the
%   denominator; 0 when the cell has none). NREADINGS is how many readings the
%   value holds (the canonical field's numbers, or the source's when the
%   canonical is absent; 0 = not known, then the per-position rule is not
%   checked). PATH names EL in the lines. EXCUSED is the paths the run's
%   migration report lists as gaps (did2.schema.reportedGaps), {} if none.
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
%         it]), as a value cell's canonical.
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
end
problems = {};
inspected = 0;
if ~isstruct(el) || ~isscalar(el)
    return;
end
excused = cellstr(excused);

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
