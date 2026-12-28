function [blk, bad] = speedBlock(leaf)
%SPEEDBLOCK The v1 `speed_tuning` block rebuilt from a converted
%   speed_tuning_calculation (the inverse of +migrators_j/private/jTuningCurve
%   for the two-variable speed curve).
%
%   [BLK, BAD] = speedBlock(LEAF). Field names are the WRITER's spellings
%   (NDIcalc-vis-matlab ndi.calc.vis.speed_tuning, mock/speed_tuning/mock.N.json):
%
%     properties.response_units, response_type   value.response_unit / response_type
%                                (response_units by responseUnitsBack: a
%                                recognised spelling comes back as its
%                                registered term's name, [spelling is notation])
%     tuning_curve.spatial_frequency,
%       temporal_frequency       one condition per grid cell, in the WRITER's
%                                order: spatial frequency outer, temporal
%                                frequency inner (speed_tuning.m loops sf, then
%                                tf). jTuningCurve's grid ([tuning grid]) keeps
%                                each condition's values, not the order the
%                                conditions were listed in, so a document listed
%                                in another order is reported lost.
%     tuning_curve.mean, stddev, stderr   the grid arrays in that order
%     tuning_curve.individual    trials x conditions, in that order
%     tuning_curve.control_*     value.control.*
%     significance.*             value.significance
%     fit, fit_no_speed, fit_fullspeed   the model_fit entries of model
%                                'Priebe fit', each block named by its
%                                constraints ([Priebe fits are one function],
%                                Jess Haley, 2026-10-27): none -> fit;
%                                parameter 3 (xi) held at 0 -> fit_no_speed;
%                                at 1 -> fit_fullspeed. Priebe_fit_*, sse,
%                                r_squared, partial_r2,
%                                Priebe_fit_nested_F_test_p_value.
%                                AMENDED 2026-12-04 ([Priebe speed fit
%                                terms], [Priebe speed fit definitions],
%                                Decided by Jess Haley; did-schema #477): an
%                                entry of model EMPTY:0000462 whose
%                                constraints match a speed row of
%                                did2.convert.tuningFitModels (none, xi = 0,
%                                xi = 1; fitModelRow) is that row's block,
%                                its coefficients read by symbol in stored
%                                order (fitRowCoefficients, each symbol's
%                                term checked), its equation and variables
%                                restated, not stored (fitVariablesBad). An
%                                entry migrated before, named by position
%                                ('Priebe fit parameter <n>'), is read as
%                                before.
%
%   BAD lists what is emitted but has no place in the block.

bad = {};
blk = struct();
value = kindCellOf(leaf, 'tuning_curve');
% the statistics under either name ([abbreviations spelled out], Decided by
% Jess Haley, 2026-12-28): read as stddev / stderr below
value = tuningStatsAsOld(value);
if ~isstruct(value)
    bad{end+1} = 'the calculation has no tuning_curve.value';
    return;
end
% [one real class per calculator] (Decided by Jess Haley, 2026-12-11): the
% speed calculator's significance and fits, from its class's block when the
% calculation holds them there
[value, b] = withCalculatorResults(leaf, value, 'speed_tuning');
bad = [bad, b];
props = struct();
if isfield(value, 'response_unit')
    props.response_units = responseUnitsBack(leaf, value);
end
if isfield(value, 'response_type')
    props.response_type = responseTypeBack(value.response_type, harmonicOf(value));   % [harmonic is a field beside the response type]
end
if ~isempty(fieldnames(props))
    blk.properties = props;
end

% ---- the grid ------------------------------------------------------------------
dims = asCell(getIn(did2.document.blockOf(leaf, 'data'), 'dimensions'));
covs = asCell(getIn(did2.document.blockOf(leaf, 'data'), 'covariates'));
labels = cell(1, numel(dims));
levels = cell(1, numel(dims));
for k = 1:numel(dims)
    [~, labels{k}] = termParts(getIn(dims{k}, 'term'));
end
for k = 1:numel(covs)
    a = numberOf(getIn(covs{k}, 'along'));
    if ~isempty(a) && a >= 0 && a < numel(dims)
        levels{a + 1} = column(itemNumbers(covs{k}));
    end
end
if ~isequal(lower(labels), {'spatial frequency', 'temporal frequency'}) ...
        || any(cellfun(@isempty, levels))
    bad{end+1} = sprintf('the dimensions are {%s}, not spatial x temporal frequency', ...
        strjoin(labels, ', '));
    return;
end
n1 = numel(levels{1});
n2 = numel(levels{2});
% writer order: sf outer, tf inner -> condition (i, j) is at (i - 1) * n2 + j
[J, I] = meshgrid(1:n2, 1:n1);   % I(i,j) = i, J(i,j) = j
order = sub2ind([n1, n2], reshape(I.', [], 1), reshape(J.', [], 1));
tc = struct();
tc.spatial_frequency = levels{1}(reshape(I.', [], 1));
tc.temporal_frequency = levels{2}(reshape(J.', [], 1));
for f = {'mean', 'stddev', 'stderr'}
    if isfield(value, f{1})
        tc.(f{1}) = flat(value.(f{1}), order, n1 * n2);
    end
end
if isfield(value, 'individual')
    x = value.individual;
    nT = numel(x) / (n1 * n2);
    x = reshape(x, n1 * n2, nT);   % grid cells (column-major) x trials
    tc.individual = x(order, :).';  % v1: trials x conditions
end
if isfield(value, 'raw_individual')
    bad{end+1} = 'value.raw_individual has no place in the speed writer''s block';
end
if isfield(value, 'control') && isstruct(value.control)
    ctl = value.control;
    map = {'mean', 'control_mean'; 'stddev', 'control_stddev'; 'stderr', 'control_stderr'};
    for k = 1:size(map, 1)
        if isfield(ctl, map{k, 1})
            tc.(map{k, 2}) = flat(ctl.(map{k, 1}), order, n1 * n2);
        end
    end
    bad = [bad, others(ctl, map(:, 1)', 'value.control')];
end
blk.tuning_curve = tc;
if isfield(value, 'significance') && isstruct(value.significance)
    blk.significance = value.significance;
end

% ---- the fit -------------------------------------------------------------------
if isfield(value, 'model_fit')
    mf = asCell(value.model_fit);
    for k = 1:numel(mf)
        [b, why, block] = oneFit(mf{k});
        bad = [bad, why]; %#ok<AGROW>
        if isempty(block)
            continue;
        end
        if isfield(blk, block)
            bad{end+1} = sprintf('model_fit %d: a second %s', k, block); %#ok<AGROW>
        else
            blk.(block) = b;
        end
    end
end
bad = [bad, others(value, {'response_unit', 'response_type', 'harmonic', 'mean', 'stddev', ...
    'stderr', 'individual', 'raw_individual', 'control', 'significance', 'model_fit'}, ...
    'tuning_curve.value')];
end

function y = flat(x, order, n)
% a grid array (or a pooled scalar) in the writer's condition order
if isnumeric(x) && numel(x) == n
    y = x(:);
    y = y(order);
else
    y = x;
end
end

function [b, bad, block] = oneFit(e)
bad = {};
b = struct();
block = '';
[node, model] = termParts(getIn(e, 'model'));
% [Priebe speed fit terms] (Jess Haley, 2026-12-04; did-schema #477): an
% entry with a speed row is read by symbol; one migrated before names its
% coefficients and constraints by position and is read as before
row = [];
if ~namedByPosition(e)
    row = fitModelRow(node, 'speed', e);
end
if isstruct(row) && isscalar(row)
    [b, bad, block] = rowFit(e, row);
    return;
end
% [fixture terms F2 and F13-F16] F14 (Jess Haley, 2026-12-01): the model is
% "Priebe speed tuning function"; 'Priebe fit' is the name written before
if ~any(strcmp(model, {'Priebe speed tuning function', 'Priebe fit'}))
    bad{end+1} = sprintf('model_fit "%s" is not the Priebe fit', model);
    return;
end
held = zeros(0, 2);
c = asCell(getIn(e, 'constraints'));
for k = 1:numel(c)
    [~, name] = termParts(getIn(c{k}, 'variable'));
    t = regexp(name, '^Priebe fit parameter (\d+)$', 'tokens', 'once');
    v = coefValue(c{k});
    if isempty(t) || ~isnumeric(v) || ~isscalar(v)
        bad{end+1} = sprintf('Priebe fit constraint "%s" is not a parameter held at a value', name); %#ok<AGROW>
        return;
    end
    held(end+1, :) = [str2double(t{1}), double(v)]; %#ok<AGROW>
end
if isempty(held)
    block = 'fit';
elseif isequal(held, [3 0])
    block = 'fit_no_speed';
elseif isequal(held, [3 1])
    block = 'fit_fullspeed';
else
    bad{end+1} = 'Priebe fit constraints name none of fit, fit_no_speed, fit_fullspeed';
    return;
end
P = 'Priebe_fit_';
if isfield(e, 'coefficients') && ~isempty(e.coefficients)
    c = asCell(e.coefficients);
    b.([P 'parameters']) = cellfun(@(x) numberOf(coefValue(x)), c(:));
end
[b, bad] = restOfFit(e, b, bad, {});
end

function [b, bad, block] = rowFit(e, row)
% an entry with a speed row of did2.convert.tuningFitModels: the block is the
% row's stem without the prefix 'Priebe_fit' after 'fit' (Priebe_fit -> fit,
% Priebe_fit_no_speed -> fit_no_speed)
bad = {};
b = struct();
block = ['fit' row.stem(numel('Priebe_fit') + 1:end)];
where = sprintf('model_fit (%s, %s)', row.name, block);
[p, b2] = fitRowCoefficients(e, row, where);
bad = [bad, b2];
if ~isempty(p)
    b.Priebe_fit_parameters = p;
end
% constraints are read by fitModelRow; equation and variables are restated
bad = [bad, fitVariablesBad(e, row, 'speed', where)];
[b, bad] = restOfFit(e, b, bad, {'equation', 'independent_variables', 'dependent_variable'});
end

function [b, bad] = restOfFit(e, b, bad, alsoKnown)
% the sampled fit, metrics and goodness of a speed entry, and what else it
% holds (listed in BAD)
P = 'Priebe_fit_';
if isfield(e, 'sampled_fit') && isstruct(e.sampled_fit)
    x = e.sampled_fit.independent_values;
    if size(x, 2) == 2
        b.([P 'spatial_frequencies']) = column(x(:, 1));
        b.([P 'temporal_frequencies']) = column(x(:, 2));
    else
        bad{end+1} = 'the Priebe fit is not sampled over (spatial, temporal) frequency';
    end
    b.([P 'values']) = column(e.sampled_fit.response);
end
mmap = {'speed_tuning_index', [P 'speed_tuning_index']; ...
    'spatial_frequency_preference', [P 'spatial_frequency_preference']; ...
    'temporal_frequency_preference', [P 'temporal_frequency_preference']; ...
    'partial_r2', 'partial_r2'; 'nested_f_test_p', [P 'nested_F_test_p_value']};
if isfield(e, 'metrics') && isstruct(e.metrics)
    for k = 1:size(mmap, 1)
        if isfield(e.metrics, mmap{k, 1})
            b.(mmap{k, 2}) = e.metrics.(mmap{k, 1});
        end
    end
    bad = [bad, others(e.metrics, mmap(:, 1)', 'model_fit.metrics')];
end
if isfield(e, 'goodness') && isstruct(e.goodness)
    % r_squared / sum_squared_error read as r2 / sse ([abbreviations spelled
    % out], Decided by Jess Haley, 2026-12-28)
    g = slotsAsOld(e.goodness, 'goodness');
    if isfield(g, 'sse'); b.sse = g.sse; end
    if isfield(g, 'r2'); b.r_squared = g.r2; end
    bad = [bad, others(g, {'sse', 'r2'}, 'model_fit.goodness')];
end
bad = [bad, others(e, [{'model', 'coefficients', 'sampled_fit', 'metrics', 'goodness', ...
    'constraints'}, alsoKnown], 'model_fit')];
end

function tf = namedByPosition(e)
% does E name a coefficient or constraint 'Priebe fit parameter <n>' (the
% names written before [Priebe speed fit terms])
tf = false;
c = [asCell(getIn(e, 'coefficients')), asCell(getIn(e, 'constraints'))];
for k = 1:numel(c)
    if ~isempty(regexp(fitSymbolOf(c{k}), '^Priebe fit parameter \d+$', 'once'))
        tf = true;
        return;
    end
end
end
