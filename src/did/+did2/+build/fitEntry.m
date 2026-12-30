function f = fitEntry(model, options)
%FITENTRY One model fit: {model, coefficients, goodness, ...}.
%
%   F = did2.build.fitEntry(MODEL, 'Coefficients', C, ...) builds one entry of
%   a fit list -- by default `tuning_curve.value.model_fit` on a
%   tuning_curve_calculation (one fit entry, Jess Haley 2026-10-22 [one fit
%   entry]; `tuning_curve_calculation.model_fit` until then), an ARRAY of
%   these because one curve can carry several co-existing fits (tuning model
%   plan: a fit is an entry, not a class). MODEL is a term (or a name) naming
%   the fitted model; a bare bound term, not `model_name`.
%
%   The entry's fields are read from the target's schema, so 'Metrics' and
%   friends are accepted exactly where the target declares them.
%
%   Options:
%     'Coefficients'   an N x 2 cell {variable, value; ...} (variable a term or
%                      a name), or a struct array {variable, value}
%     'Goodness'       struct, e.g. struct('r2', 0.93, 'sse', 1.2). A name
%                      the fit entry renames ([abbreviations spelled out],
%                      Decided by Jess Haley, 2026-12-28: r2 -> r_squared,
%                      sse -> sum_squared_error; did2.schema.slotRenames)
%                      is written under the name the target's `goodness`
%                      declares (did2.schema.slotName): either name may be
%                      given, and the schema in use decides.
%     'Metrics'        struct of the fit's derived metrics (tuning curves)
%     'SampledFit'     struct {independent_values, response}
%     'Fields'         any other field the target declares (a struct)
%     'Target'         'class.field' of the fit list; default
%                      'tuning_curve_calculation.tuning_curve.value.model_fit'
%                      while tuning_curve declares it, else 'model_fit.value'
%                      ([one real class per calculator], 2026-12-11: a named
%                      calculator's fits are its own block, e.g.
%                      'orientation_direction_tuning_calculation.orientation_direction_tuning.model_fit')
%                      (class, then the declaring class, then the path). Use
%                      'model_fit.value' for a standalone model_fit document,
%                      'contrast_sensitivity.<field>' etc. as declared.
%     'SchemaCache'    a did2.schema.cache; default the shared one.
%
%   Example:
%     f = did2.build.fitEntry('von Mises', ...
%         'Coefficients', {'amplitude', 12.1; 'preferred direction', 90}, ...
%         'Goodness', struct('r2', 0.91));
%
%   A coefficient may carry `statistics` where the loaded schema declares
%   them (did-schema value/model_fit.json `coefficients.statistics`: a
%   standard error, a sample size, a confidence limit with its level as a
%   condition, each built with did2.build.statistic): give 'Coefficients' as
%   a struct array with a `statistics` field. Each coefficient's statistics
%   are checked by did2.schema.entryStatisticsProblems, the rules a value
%   cell's statistics are checked by (did2.schema.statisticsProblems;
%   did2:build:ruleViolated): one value form, numeric or count, one number
%   per number of the coefficient, and the conditions' shape where declared.
%
%   'Shape' 'old' or 'new' (default did2.build.numericShape(), 'new' since
%   step 2 of did-schema did_v2_numeric_shape_plan.md [one shape for measured
%   numbers]): 'new' writes each coefficient {variable, value} as the list
%   item {variable, numeric}; a coefficient given in either shape is accepted.
%
%   See also did2.build.list, did2.build.composite.

arguments
    model
    options.Coefficients = []
    options.Goodness = []
    options.Metrics = []
    options.SampledFit = []
    options.Fields (1,1) struct = struct()
    options.Target (1,:) char = ''
    options.Shape (1,:) char = ''
    options.SchemaCache = []
end
cache = schemaCache(options.SchemaCache);
shape = options.Shape;
if isempty(shape)
    shape = did2.build.numericShape();
end
if ~any(strcmp(shape, {'old', 'new'}))
    error('did2:build:badOption', '''Shape'' is ''old'' or ''new''; got ''%s''.', shape);
end

if isempty(options.Target)
    options.Target = defaultTarget(options.SchemaCache);
end
dot = find(options.Target == '.', 1);
if isempty(dot)
    error('did2:build:badTarget', '''Target'' is ''class.field'', got "%s".', options.Target);
end
className = options.Target(1:dot-1);
fieldPath = options.Target(dot+1:end);

s = options.Fields;
s.model = model;
coef = options.Coefficients;
if iscell(coef) && ~isempty(coef)
    if size(coef, 2) ~= 2
        error('did2:build:typeMismatch', '''Coefficients'' as a cell is N x 2: {variable, value}.');
    end
    coef = struct('variable', coef(:, 1)', 'value', coef(:, 2)');
end
if strcmp(shape, 'new') && isstruct(coef) && isfield(coef, 'value') && ~isfield(coef, 'numeric')
    % [one shape for measured numbers], plan section 8, answer 5: a
    % coefficient is a list item, its number `numeric` (unit optional; a
    % migrated fit states none)
    [coef.numeric] = coef.value;
    coef = rmfield(coef, 'value');
end
if ~isempty(coef);               s.coefficients = coef;               end
if ~isempty(options.Goodness)
    s.goodness = declaredGoodness(options.Goodness, cache, className, fieldPath);
end
if ~isempty(options.Metrics);    s.metrics = options.Metrics;         end
if ~isempty(options.SampledFit); s.sampled_fit = options.SampledFit;  end
f = did2.build.composite(className, fieldPath, s, 'SchemaCache', options.SchemaCache);
checkCoefficientStatistics(f, cache, className, fieldPath);
end

function checkCoefficientStatistics(f, cache, className, fieldPath)
% Each written coefficient's `statistics`, checked by the rules a value
% cell's statistics are ([a value carries its statistics], Decided by Jess
% Haley, 2026-12-27, did-schema did_v2_go_forward_class_audit.md: "Fit
% coefficients take the same `statistics`"; Waltham-Data-Science/did-schema#663),
% with the coefficient's declaration, so a confidence limit's `conditions`
% are checked where the schema declares them ([a confidence interval is two
% entries], 2026-12-29). Only where the loaded schema declares
% `coefficients.statistics`; elsewhere a coefficient's `statistics` is an
% undeclared field and did2.build.composite has already refused it
% (did2:build:unknownField). A fit with no coefficient statistics is
% unchanged.
if ~isstruct(f) || isempty(f) || ~isfield(f, 'coefficients')
    return;
end
d = did2.build.declaredField(className, [fieldPath '.coefficients'], 'SchemaCache', cache);
if ~d.declared || ~any(strcmp(d.names, 'statistics'))
    return;
end
problems = {};
for j = 1:numel(f)
    c = f(j).coefficients;
    if isstruct(c)
        c = num2cell(reshape(c, 1, []));
    elseif ~iscell(c)
        continue;
    end
    for k = 1:numel(c)
        where = sprintf('%s.%s.coefficients(%d)', className, fieldPath, k);
        if numel(f) > 1
            where = sprintf('%s.%s(%d).coefficients(%d)', className, fieldPath, j, k);
        end
        problems = [problems, did2.schema.entryStatisticsProblems(c{k}, d.fields, ...
            where, {})]; %#ok<AGROW>
    end
end
if ~isempty(problems)
    error('did2:build:ruleViolated', 'fitEntry: %s', strjoin(problems, ' '));
end
end

function t = defaultTarget(c)
% The fit list a fit entry is built against when 'Target' is not given:
% tuning_curve_calculation.tuning_curve.value.model_fit while tuning_curve
% declares one, else model_fit.value, THE fit entry itself ([one real class
% per calculator], Decided by Jess Haley, 2026-12-11, did-schema
% did_v2_go_forward_class_audit.md: a tuning curve keeps only the curve; each
% named calculator declares its own fits, built with an explicit Target such
% as 'orientation_direction_tuning_calculation.orientation_direction_tuning.model_fit').
t = 'model_fit.value';
try
    if isempty(c)
        c = did2.schema.cache.shared();
    end
    [~, def] = c.valueCellField('tuning_curve');
catch
    return;
end
if isstruct(def) && isfield(def, 'fields') && ~isempty(def.fields)
    fs = def.fields;
    if isstruct(fs); fs = num2cell(reshape(fs, 1, [])); end
    names = cellfun(@(x) char(x.name), fs, 'UniformOutput', false);
    if any(strcmp(names, 'model_fit'))
        t = 'tuning_curve_calculation.tuning_curve.value.model_fit';
    end
end
end

function g = declaredGoodness(g, cache, className, fieldPath)
% Each field of the goodness struct G under the name the target's `goodness`
% declares ([abbreviations spelled out]): an old name (r2, sse) becomes the
% new one once the schema declares only the new, and a new name given to a
% schema that still declares only the old is written under the old. Any
% other name is left for did2.build.composite to check.
if ~isstruct(g) || ~isscalar(g)
    return;
end
% did2.build.declaredField, not fieldDef: a FIELDPATH 'value' followed by
% '.goodness' is read there from the value cell ('value' is also a class)
d = did2.build.declaredField(className, [fieldPath '.goodness'], 'SchemaCache', cache);
if ~d.declared
    return;
end
declared = d.names;
t = did2.schema.slotRenames();
t = t(strcmp({t.class}, 'goodness'));
fn = fieldnames(g);
for k = 1:numel(fn)
    name = fn{k};
    hit = find(strcmp({t.old}, name) | strcmp({t.new}, name), 1);
    if isempty(hit)
        continue;
    end
    want = did2.schema.slotName('goodness', t(hit).old, declared);
    if ~strcmp(want, name) && any(strcmp(declared, want)) && ~isfield(g, want)
        g.(want) = g.(name);
        g = rmfield(g, name);
    end
end
end
