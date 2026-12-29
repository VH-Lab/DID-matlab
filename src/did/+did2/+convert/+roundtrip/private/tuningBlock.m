function [blk, bad, absFitless, absFits] = tuningBlock(leaf, family)
%TUNINGBLOCK A v1 tuning result block rebuilt from the converted calculation
%   (the inverse of +migrators_j/private/jTuningCurve for one stimulus
%   variable).
%
%   [BLK, BAD] = tuningBlock(LEAF, FAMILY). FAMILY is 'oridir' (block
%   orientation_direction_tuning), 'contrast' (contrast_tuning), 'sf'
%   (spatial_frequency_tuning) or 'tf' (temporal_frequency_tuning). Field
%   names are the WRITERS' spellings (NDIcalc-vis-matlab ndi.calc.vis.*; the
%   writer wins over the template): `Hotelling2Test`, `L50` / `Pref` / `H50` /
%   `R2`. BAD lists what is emitted but has no place in the block.
%
%     properties.response_units   responseUnitsBack: the registered term's
%                                 name for a spelling jTuningCurve recognised
%                                 (compared through its registry `synonyms`,
%                                 [spelling is notation]), else the unit's label
%     properties.response_type    value.response_type (its label; `mean` and
%                                 `peak` by node, responseTypeBack)
%     properties.coordinates      value.angle_convention ([one type per value
%                                 slot path] V1), or value.coordinates before
%     tuning_curve.<variable>     the covariate along the one dimension: its
%                                 term's label, lower case, ' ' as '_'
%                                 ('Direction' -> direction, 'Spatial
%                                 Frequency' -> spatial_frequency)
%     tuning_curve.mean, stddev, stderr, individual, raw_individual
%                                 value.*; the per-trial arrays back to trials
%                                 x stimuli (v1's order)
%     tuning_curve.control_mean, control_stddev, control_stderr,
%       control_individual        value.control.*
%     tuning_curve.control_mean_stddev, control_mean_stderr
%                                 value.control.pooled.*
%     significance.*              value.significance
%     vector.* (oridir)           the calculation's circular_statistics, and
%                                 its interpolated_values ([oridir half-height
%                                 values], Jess Haley, 2026-11-09): half_low,
%                                 half_high, fwhh, bandwidth; a NaN fwhh or
%                                 bandwidth is the Inf the writer wrote.
%                                 Since [bandwidth accepted, not stored]
%                                 (Jess Haley, 2026-12-01) bandwidth is
%                                 not written; one an earlier migration
%                                 wrote is still read; tuningInverse
%                                 restates it from the half points
%     fitless.* (contrast, sf, tf) the calculation's interpolated_values: the
%                                 structure, or in a list the entry with no
%                                 response_transform ([interpolated values
%                                 are a list], Jess Haley, 2026-10-30;
%                                 interpolatedEntry reads both shapes)
%   The two tuning summaries, `circular_statistics` and
%   `interpolated_values`, are read from `tuning_curve.value` ([tuning
%   summaries in the value], Decided by Jess Haley, 2026-11-10) or from the
%   calculation's own block, where did-schema declared them before and where
%   documents migrated before hold them; one stated in both places is
%   reported, and the value's is read.
%   [one real class per calculator] (Decided by Jess Haley, 2026-12-11):
%   `significance`, `model_fit` and the two summaries are read from the
%   calculator's own block (withCalculatorResults) when the calculation holds
%   them there, as it does once did-schema declares the block.
%   ABSFITLESS is the list's 'absolute value' entry in v1's `fitless`
%   spelling (v1 `abs.fitless`, SF / TF), struct() when there is none.
%     fit / fit_<model>           value.model_fit (fitBlocks): the entries
%                                 with no response_transform
%   ABSFITS is v1 `abs.fit_<model>` (SF / TF), struct() when there is none:
%   the model_fit entries whose response_transform is 'absolute value'
%   ([absolute-value fits are fit entries], Decided by Jess Haley,
%   2026-10-28), rebuilt by fitBlocks.

bad = {};
blk = struct();
absFitless = struct();
absFits = struct();
value = kindCellOf(leaf, 'tuning_curve');
% the statistics under either name ([abbreviations spelled out], Decided by
% Jess Haley, 2026-12-28): read as stddev / stderr below
value = tuningStatsAsOld(value);
if ~isstruct(value)
    bad{end+1} = 'the calculation has no tuning_curve.value';
    return;
end
% [one real class per calculator] (Decided by Jess Haley, 2026-12-11): the
% calculator's own results, from its class's block when it holds them
[value, b] = withCalculatorResults(leaf, value, resultBlockName(family));
bad = [bad, b];
seen = {};

props = struct();
if isfield(value, 'response_unit')
    props.response_units = responseUnitsBack(leaf, value);
end
if isfield(value, 'response_type')
    props.response_type = responseTypeBack(value.response_type, harmonicOf(value));   % [harmonic is a field beside the response type]
end
if isfield(value, 'angle_convention')   % [one type per value slot path] V1
    % the char or its term ([enum values are terms], Decided by Jess Haley,
    % 2026-12-28): a term is read by its node, else its label
    props.coordinates = did2.schema.enumText(value.angle_convention, 'angle_convention');
elseif isfield(value, 'coordinates')
    props.coordinates = char(value.coordinates);
end
seen = [seen, {'response_unit', 'response_type', 'harmonic', 'coordinates', 'angle_convention'}];
if ~isempty(fieldnames(props))
    blk.properties = props;
end

tc = struct();
[axisName, axisValues, axisBad] = oneAxis(leaf);
bad = [bad, axisBad];
if ~isempty(axisName)
    tc.(axisName) = axisValues;
end
tc = put(tc, 'mean', value, {'mean'}, false);
tc = put(tc, 'stddev', value, {'stddev'}, false);
tc = put(tc, 'stderr', value, {'stderr'}, false);
tc = put(tc, 'individual', value, {'individual'}, true);
tc = put(tc, 'raw_individual', value, {'raw_individual'}, true);
seen = [seen, {'mean', 'stddev', 'stderr', 'individual', 'raw_individual'}];
if isfield(value, 'control')
    ctl = value.control;
    tc = put(tc, 'control_mean', ctl, {'mean'}, false);
    tc = put(tc, 'control_stddev', ctl, {'stddev'}, false);
    tc = put(tc, 'control_stderr', ctl, {'stderr'}, false);
    tc = put(tc, 'control_individual', ctl, {'individual'}, true);
    tc = put(tc, 'control_mean_stddev', ctl, {'pooled', 'stddev'}, false);
    tc = put(tc, 'control_mean_stderr', ctl, {'pooled', 'stderr'}, false);
    bad = [bad, others(ctl, {'mean', 'stddev', 'stderr', 'individual', 'pooled'}, 'value.control')];
    seen{end+1} = 'control';
end
if ~isempty(fieldnames(tc))
    blk.tuning_curve = tc;
end

if isfield(value, 'significance') && isstruct(value.significance)
    blk.significance = value.significance;
    seen{end+1} = 'significance';
end

own = calcBlock(leaf);
[cstat, b] = summary(value, own, 'circular_statistics');
bad = [bad, b];
[iv, b] = summary(value, own, 'interpolated_values');
bad = [bad, b];
seen = [seen, {'circular_statistics', 'interpolated_values'}];
if strcmp(family, 'oridir')
    map = {'circular_variance', 'circular_variance'; ...
        'direction_circular_variance', 'direction_circular_variance'; ...
        'hotelling_t2_p', 'Hotelling2Test'; ...
        'direction_hotelling_t2_p', 'direction_hotelling2test'; ...
        'direction_dot_product_p', 'dot_direction_significance'; ...
        'orientation_preference', 'orientation_preference'; ...
        'direction_preference', 'direction_preference'};
    [vec, b] = renamed(cstat, map, 'circular_statistics');
    bad = [bad, b];
    hhMap = {'half_maximum_below', 'half_low'; 'half_maximum_above', 'half_high'; ...
        'full_width_half_height', 'fwhh'; 'bandwidth', 'bandwidth'};
    % one structure, or in a list the entry with no response_transform (the
    % one list tuning_curve.value declares for every calculator, [tuning
    % summaries in the value])
    [hhEntry, b] = interpolatedEntry(iv, '', 'interpolated_values');
    bad = [bad, b];
    [absEntry, b] = interpolatedEntry(iv, 'absolute value', 'interpolated_values');
    bad = [bad, b];
    if ~isempty(fieldnames(absEntry))
        bad{end+1} = ['an absolute-value interpolated_values entry has no place ' ...
            'in a oridir block'];
    end
    [hh, b] = renamed(hhEntry, hhMap, 'interpolated_values');
    bad = [bad, b];
    for f = {'fwhh', 'bandwidth'}
        if isfield(hh, f{1}) && isnumeric(hh.(f{1})) && isscalar(hh.(f{1})) ...
                && isnan(hh.(f{1}))
            hh.(f{1}) = Inf;   % NaN in v2 where the writer wrote Inf (T14)
        end
    end
    hhNames = fieldnames(hh);
    for k = 1:numel(hhNames)
        vec.(hhNames{k}) = hh.(hhNames{k});
    end
    if ~isempty(fieldnames(vec)); blk.vector = vec; end
else
    if strcmp(family, 'contrast')
        map = {'half_maximum_below', 'interpolated_c50'};
    else
        map = {'preferred_value', 'Pref'; 'half_maximum_below', 'L50'; ...
            'half_maximum_above', 'H50'; 'bandwidth', 'bandwidth'; ...
            'low_pass_index', 'low_pass_index'; 'high_pass_index', 'high_pass_index'};
    end
    if ~isempty(cstat)
        bad{end+1} = sprintf('circular_statistics has no place in a %s block', family);
    end
    [main, b] = interpolatedEntry(iv, '', 'interpolated_values');
    bad = [bad, b];
    [fl, b] = renamed(main, map, 'interpolated_values');
    bad = [bad, b];
    if ~isempty(fieldnames(fl)); blk.fitless = fl; end
    [absEntry, b] = interpolatedEntry(iv, 'absolute value', 'interpolated_values');
    bad = [bad, b];
    if ~isempty(fieldnames(absEntry))
        if any(strcmp(family, {'sf', 'tf'}))
            [absFitless, b] = renamed(absEntry, map, 'interpolated_values(absolute value)');
            bad = [bad, b];
        else
            bad{end+1} = sprintf(['an absolute-value interpolated_values entry ' ...
                'has no place in a %s block'], family);
        end
    end
end

if isfield(value, 'model_fit')
    [asStated, absEntries, b] = fitsByTransform(value.model_fit, family);
    bad = [bad, b];
    [fits, b] = fitBlocks(asStated, family);
    bad = [bad, b];
    names = fieldnames(fits);
    for k = 1:numel(names)
        blk.(names{k}) = fits.(names{k});
    end
    if ~isempty(absEntries)
        % [absolute-value fits are fit entries] (Decided by Jess Haley,
        % 2026-10-28): v1 `abs.fit_<model>`
        [absFits, b] = fitBlocks(absEntries, family);
        bad = [bad, cellfun(@(x) ['abs: ' x], b, 'UniformOutput', false)];
    end
    seen{end+1} = 'model_fit';
end
bad = [bad, others(value, seen, 'tuning_curve.value')];
end

% =============================================================================

function [asStated, absEntries, bad] = fitsByTransform(modelFit, family)
%FITSBYTRANSFORM The model_fit entries fit to the responses as stated
%   (ASSTATED: no, or an empty, response_transform) and to |response|
%   (ABSENTRIES: response_transform 'absolute value'; SF / TF only, v1 `abs`),
%   each as a cell of structs without the `response_transform` field, so
%   fitBlocks sees the fields it knows. BAD names an entry with any other
%   transform, or an absolute-value entry in a family whose v1 block has no
%   `abs`.
asStated = {};
absEntries = {};
bad = {};
c = asCell(modelFit);
for k = 1:numel(c)
    e = c{k};
    t = '';
    if isstruct(e) && isscalar(e) && isfield(e, 'response_transform')
        % the char or its term ([enum values are terms], Decided by Jess
        % Haley, 2026-12-28): STATO:0000668 reads as 'absolute value'
        t = did2.schema.enumText(e.response_transform, 'response_transform');
        e = rmfield(e, 'response_transform');
    end
    switch t
        case ''
            asStated{end+1} = e; %#ok<AGROW>
        case 'absolute value'
            if any(strcmp(family, {'sf', 'tf'}))
                absEntries{end+1} = e; %#ok<AGROW>
            else
                bad{end+1} = sprintf(['model_fit %d: an absolute-value fit has no ' ...
                    'place in a %s block'], k, family); %#ok<AGROW>
            end
        otherwise
            bad{end+1} = sprintf('model_fit %d: response_transform "%s" has no place in v1', ...
                k, t); %#ok<AGROW>
    end
end
end

function [x, bad] = summary(value, own, name)
%SUMMARY The tuning summary NAME from tuning_curve.value VALUE ([tuning
%   summaries in the value], Decided by Jess Haley, 2026-11-10) or, as
%   written before did-schema moved it, the calculation's own block OWN. []
%   when neither states it; one stated in both is reported, the value's read.
x = [];
bad = {};
inValue = isfield(value, name) && ~isempty(value.(name));
inOwn = isstruct(own) && isfield(own, name) && ~isempty(own.(name));
if inValue
    x = value.(name);
    if inOwn
        bad{end+1} = sprintf(['%s is stated both in tuning_curve.value and on ' ...
            'the calculation''s own block'], name);
    end
elseif inOwn
    x = own.(name);
end
end

function own = calcBlock(leaf)
% the named calculation's own block (circular_statistics / interpolated_values)
own = struct();
if ~isfield(leaf, 'base') && isfield(leaf, 'id')
    % a FLAT document (did-schema #414): no blocks; the calculator's own
    % fields are at its top level beside every other class's
    for n = {'circular_statistics', 'interpolated_values'}
        if isfield(leaf, n{1}); own.(n{1}) = leaf.(n{1}); end
    end
end
% a nested leaf's blocks are not scanned: the leaf is a V_eta calculation,
% and no nested-v2 reader is kept ([no nested v2; layout switch is
% temporary], did-schema#556)
end

function [name, values, bad] = oneAxis(leaf)
% the one stimulus dimension: its covariate's label and values
name = '';
values = [];
bad = {};
covs = getIn(did2.document.blockOf(leaf, 'data'), 'covariates');
dims = getIn(did2.document.blockOf(leaf, 'data'), 'dimensions');
if isempty(covs)
    return;
end
if iscell(covs); covs = [covs{:}]; end
if iscell(dims); dims = [dims{:}]; end
if numel(covs) ~= 1 || numel(dims) > 1
    bad{end+1} = sprintf('%d dimensions and %d covariates: only one stimulus variable is rebuilt', ...
        numel(dims), numel(covs));
    return;
end
[~, label] = termParts(covs.variable);
name = lower(strrep(strtrim(label), ' ', '_'));
values = column(itemNumbers(covs));
if isempty(name) || ~isvarname(name)
    bad{end+1} = sprintf('the stimulus variable "%s" is not a v1 field name', label);
    name = '';
end
end

function s = put(s, name, src, steps, trialsFirst)
% S.(NAME) = SRC.(STEPS...) in v1's orientation, when SRC holds it
x = src;
for k = 1:numel(steps)
    if ~(isstruct(x) && isscalar(x) && isfield(x, steps{k}))
        return;
    end
    x = x.(steps{k});
end
if trialsFirst
    s.(name) = trialsFirstOrient(x);
else
    s.(name) = column(x);
end
end

function [out, bad] = renamed(s, map, where)
% OUT.(v1 name) = S.(v2 name) for each row of MAP; the rest of S is BAD
out = struct();
bad = {};
if ~isstruct(s) || isempty(fieldnames(s))
    return;
end
for k = 1:size(map, 1)
    if isfield(s, map{k, 1})
        out.(map{k, 2}) = s.(map{k, 1});
    end
end
bad = others(s, map(:, 1)', where);
end

function name = resultBlockName(family)
% the block [one real class per calculator] names for FAMILY's calculator
switch family
    case 'oridir'
        name = 'orientation_direction_tuning';
    case 'contrast'
        name = 'contrast_tuning';
    case 'sf'
        name = 'spatial_frequency_tuning';
    case 'tf'
        name = 'temporal_frequency_tuning';
    otherwise
        name = '';
end
end
