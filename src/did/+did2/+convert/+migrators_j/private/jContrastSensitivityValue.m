function [value, valueAxes, dropped, meanPlusF1] = jContrastSensitivityValue(block)
%JCONTRASTSENSITIVITYVALUE Reshape the v1 contrast_sensitivity_calc result bag into the
%   `contrast_sensitivity` value cell. Sibling of jTuningCurveValue; same principle,
%   different independent axis.
%
%   The v1 block is FLAT: 21 fields, five metric families each suffixed _rb / _rbn /
%   _rbns, plus `parameters_<variant>`. Those suffixes are not decoration -- per the
%   conversion doc, RB / RBN / RBNS are three **Naka-Rushton fit variants**. So they are
%   FITS, and each becomes one `model_fit` ARRAY entry carrying its own coefficients AND
%   the per-spatial-frequency metrics derived from that fit. The fit-less and
%   significance scalars move to the same TYPED sub-blocks tuning_curve uses
%   (`interpolated_values` / `significance`), which keeps them queryable rather than
%   flattening them into a bag (T13).
%
%   Every v1 field is preserved. Reads defensively (isfield-guarded) so an absent
%   variant yields no entry rather than a validation failure.
%
%   did-schema #88 (contrast_sensitivity.value, the #73 audit-2 amendment):
%   VALUE {model_fit[] {model, coefficients[] {variable, value}, goodness,
%   sensitivity, relative_max_gain, c50 (v1 empirical_c50; empirical_c50 until
%   2026-10-22), saturation_index},
%   interpolated_values {c50}, significance {visual_response_p_bonferroni,
%   response_varies_p_bonferroni, modulated_response}, response_type (a bound
%   term)}; AXES {dimensions, covariates}: one `spatial frequency` dimension
%   the per-SF arrays are indexed by, the frequencies a quantity covariate
%   along it (data_body AMENDMENT 6; one key before). v1 `is_modulated_response`
%   (0/1) -> significance.modulated_response (boolean; Jess Haley 2026-10-23
%   [contrast sensitivity lossless]); absent or empty writes nothing. DROPPED:
%   nothing, unless is_modulated_response is present but not a scalar 0/1.
%
%   ONE FIT PER SPATIAL FREQUENCY, NAMED BY SYMBOL (Decided by Jess Haley,
%   2026-11-11, did-schema docs/plans/did_v2_go_forward_class_audit.md [tuning
%   fit coefficients named by symbol], proposal 3): a Naka-Rushton variant's
%   v1 parameters are a parameters x SF matrix, column j the fit at spatial
%   frequency j. Each column is ONE model_fit entry: the model EMPTY:0000416
%   "Naka-Rushton function", `equation` its formula, the coefficients named by
%   symbol [Rm c50 n s] in stored order, and the variant's fixed values as
%   constraints (RB n = 1 and s = 1, RBN s = 1, RBNS none), as contrast_tuning
%   writes them (did2.convert.tuningFitModels). The variant's per-SF values
%   go on the fit of their spatial frequency: sensitivity column j (one value
%   per noise threshold: row i is 1/Cthreshold for a threshold of i standard
%   deviations of the control response, i = 1..10, NDIcalc-vis-matlab
%   contrast_sensitivity.docs.output.txt), relative_max_gain, the half-maximum point and
%   saturation_index element j. The value model has no per-fit spatial
%   frequency field, so a fit's spatial frequency is its POSITION: the j-th
%   fit of a variant is the one at the j-th position of the value's one
%   spatial frequency dimension (whose covariate holds the frequencies).
%   AMENDED 2026-12-11 ([contrast fits name their frequency], Decided by Jess
%   Haley, did-schema docs/plans/did_v2_go_forward_class_audit.md): once the
%   schema in use declares contrast_sensitivity.value.model_fit.conditions,
%   each fit also names its frequency, one `conditions` entry {variable
%   Spatial Frequency NCIT:C75389, numeric, unit cycles per degree (staged)};
%   the order is kept, so a reader of either shape pairs them the same. The
%   entries are written variant by variant (RB, RBN, RBNS), each in
%   spatial-frequency order. A variant array that cannot be split that way (a
%   parameters matrix whose columns are not one per spatial frequency, or more
%   than four rows; a per-SF value of another length) stays unplaced and
%   carries the document (carry-056). Until 2026-11-11 one entry per variant
%   held the whole matrix, its coefficients named '<model> parameter k,
%   spatial frequency j'.
%
%   NAMED BY TERM (Decided by Jess Haley, 2026-12-03, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [fit symbols need term nodes],
%   [a fit with an equation names every symbol], [fit terms name their
%   meaning], [fit symbol terms batch 1] U5; Waltham-Data-Science/did-schema
%   #474): once the schema in use declares `symbol` on the fit's lists
%   (jFitSymbolsDeclared), each coefficient's and constraint's `variable` is
%   the symbol's registered term (Rm "response scale", c50 "semisaturation
%   contrast", n "contrast exponent", s "saturation exponent") with the
%   symbol in `symbol`, and each fit names its independent variable Contrast
%   NCIT:C70754 (`c`) and its dependent variable, the response the fit
%   models (EMPTY:0000398 "neural response", `R`): the source does not say
%   what was measured. It is not the calculation's variable, which is
%   EMPTY:0000599 "contrast sensitivity" ([contrast sensitivity is its own
%   variable], Jess Haley, 2026-12-26; jCalculation). Until then a fit is
%   written as before.
%
%   THE HALF-MAXIMUM POINT: Decided by Jess Haley, 2026-11-10 [one spelling
%   for the half-maximum point] (did-schema did_v2_go_forward_class_audit.md):
%   `value.interpolated_values.c50` and `value.model_fit.c50` become
%   `half_maximum_below`, the spelling every other tuning class uses. DID-matlab
%   follows first, so the name written is the one the LOADED schema declares
%   (jSchemaHasPath): `half_maximum_below` once did-schema
%   renames the two fields, `c50` until then. halfMaximumName below.
%
%   THE SHARED FIT ENTRY: Decided by Jess Haley, 2026-12-29 [the shared fit
%   entry] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#741 D4): the six fitted calculators share one fit
%   entry, `model_fit.json`'s fields with `power` kept, plus optional
%   `response_transform` and `conditions`; each calculator keeps its own
%   `metrics` with its own types, and contrast sensitivity's metrics
%   (sensitivity, relative_max_gain, the half-maximum point,
%   saturation_index) move under `metrics`, still `matrix`. DID-matlab
%   follows first: the four are written under `model_fit.metrics` once the
%   loaded schema declares contrast_sensitivity's
%   `value.model_fit.metrics.sensitivity` (metricsNested below), and flat on
%   the fit entry, as before, until then.

arguments
    block struct
end

meanPlusF1 = false;
value = struct();
valueAxes = [];
dropped = {};
if ~isstruct(block) || ~isscalar(block); return; end
sf = getf(block, {'spatial_frequencies'});
if isnumeric(sf) && ~isempty(sf)
    valueAxes = struct( ...
        'dimensions', did2.build.dimension(jLabel('spatial frequency'), numel(sf)), ...
        'covariates', did2.build.covariate(jLabel('spatial frequency'), 0, 'Value', double(sf(:))'));
end
rt = getf(block, {'response_type'});
if isstring(rt) && isscalar(rt); rt = char(rt); end
% [response type harmonics are integers] (Decided by Jess Haley, 2026-11-12):
% `mean` is NCIT:C53319 Arithmetic Mean, `peak` STATO:0000151 (jResponseType)
if ischar(rt) && ~isempty(rt)
    % [harmonic is a field beside the response type] (Jess Haley, 2026-11-17):
    % F1 / F2 are Fourier Analysis with `harmonic` 1 / 2, once the schema in
    % use declares contrast_sensitivity.value.harmonic (siblings first)
    % [contrast sensitivity from mean+F1 names its calculation] (Decided by
    % Jess Haley, 2026-12-03, did-schema did_v2_go_forward_class_audit.md):
    % as a tuning curve, a 'mean+F1' one writes no response type; MEANPLUSF1
    % tells jCalculation to name the mean+F1 calculation instead
    [t, h, fromSource] = jResponseType(rt, ...
        jSchemaHasPath(CELL_CLASS(), {'value', 'harmonic'}), true);
    if fromSource
        meanPlusF1 = true;
    else
        value.response_type = t;
    end
    if ~isempty(h); value.harmonic = h; end
end
c50 = getf(block, {'fitless_interpolated_c50'});
if isnumeric(c50) && ~isempty(c50)
    value.interpolated_values = struct(halfMaximumName('interpolated_values'), double(c50));
end
sig = struct();
for nm = {'visual_response_p_bonferroni', 'response_varies_p_bonferroni'}
    v = getf(block, nm);
    if isnumeric(v) && ~isempty(v); sig.(nm{1}) = double(v); end
end
% v1 is_modulated_response (scalar 0/1) -> significance.modulated_response
% (boolean). Jess Haley 2026-10-23 [contrast sensitivity lossless]. Absent or
% empty writes NOTHING (the schema's blank is null, so missing never reads as
% false). A present value that is not a scalar 0/1 has no faithful boolean
% spelling, so it is still reported as dropped rather than coerced.
imr = getf(block, {'is_modulated_response'});
if ~isempty(imr)
    if (isnumeric(imr) || islogical(imr)) && isscalar(imr) && any(double(imr) == [0 1])
        sig.modulated_response = logical(imr);
    else
        dropped{end+1} = 'is_modulated_response';
    end
end
if ~isempty(fieldnames(sig)); value.significance = sig; end
[fits, dropFits] = collectVariantFits(block, sf);
dropped = [dropped, dropFits];
if ~isempty(fits); value.model_fit = did2.build.list(fits{:}); end
end

function v = getf(s, names)
v = [];
if ~isstruct(s); return; end
fn = fieldnames(s);
for i = 1:numel(names)
    hit = find(strcmpi(fn, names{i}), 1);
    if ~isempty(hit); v = s.(fn{hit}); return; end
end
end

function name = halfMaximumName(block)
% the name the loaded schema declares for contrast_sensitivity.value.<BLOCK>'s
% half-maximum point ([one spelling for the half-maximum point]):
% `half_maximum_below` once did-schema renames it, else `c50`. BLOCK is a
% name, or a cell path under `value` ({'model_fit', 'metrics'}).
if ischar(block); block = {block}; end
name = 'c50';
if jSchemaHasPath(CELL_CLASS(), [{'value'}, block, {'half_maximum_below'}])
    name = 'half_maximum_below';
end
end

function tf = metricsNested()
% [the shared fit entry] (Decided by Jess Haley, 2026-12-29): does the loaded
% schema declare contrast sensitivity's fit metrics under model_fit.metrics?
tf = jSchemaHasPath(CELL_CLASS(), {'value', 'model_fit', 'metrics', 'sensitivity'});
end

function [fits, dropped] = collectVariantFits(block, sf)
% one model_fit entry per variant and spatial frequency ([tuning fit
% coefficients named by symbol]); DROPPED names a variant field that cannot be
% split one value (or column) per spatial frequency
fits = {};
dropped = {};
% [the shared fit entry] (Decided by Jess Haley, 2026-12-29): the metrics
% go under `metrics` once the loaded schema declares them there
nested = metricsNested();
if nested
    fitC50 = halfMaximumName({'model_fit', 'metrics'});
else
    fitC50 = halfMaximumName('model_fit');
end
% [fit symbols need term nodes] (Decided by Jess Haley, 2026-12-03): see
% NAMED BY TERM in the header
named = jFitSymbolsDeclared(CELL_CLASS());
% [contrast fits name their frequency] (Decided by Jess Haley, 2026-12-11,
% did-schema docs/plans/did_v2_go_forward_class_audit.md): each fit names the
% spatial frequency it was made at as a `conditions` entry, once the schema in
% use declares it (siblings first); before, a fit is paired with its frequency
% by its position in the list only
nameFrequency = jSchemaHasPath(CELL_CLASS(), {'value', 'model_fit', 'conditions'});
[~, contrast] = did2.convert.tuningFitModels('contrast');
response = jResponseVariable([]);   % R: neural response (not the calculation's variable)
variants = {'RB', 'RBN', 'RBNS'};
metrics  = {'sensitivity', 'relative_max_gain', 'empirical_c50', 'saturation_index'};
nSF = [];
if isnumeric(sf) && ~isempty(sf)
    nSF = numel(sf);
end
for i = 1:numel(variants)
    V = variants{i};
    row = did2.convert.tuningFitModels('contrast', ['naka_rushton_' V]);
    [coeff, coeffName] = getfn(block, {['parameters_' V]});
    if ~(isnumeric(coeff) && ~isempty(coeff))
        coeff = [];
        coeffName = '';
    end
    vals = cell(1, numel(metrics));
    valNames = cell(1, numel(metrics));
    for m = 1:numel(metrics)
        [mv, nm] = getfn(block, {[metrics{m} '_' V]});
        if isnumeric(mv) && ~isempty(mv)
            vals{m} = double(mv);
            valNames{m} = nm;
        end
    end
    if isempty(coeff) && all(cellfun(@isempty, vals))
        continue;
    end
    n = nSF;
    if isempty(n)
        if ~isempty(coeff)
            n = size(coeff, 2);
        else
            first = vals{find(~cellfun(@isempty, vals), 1)};
            n = numel(first);
            if ~isvector(first); n = size(first, 2); end
        end
    end
    [coeffCols, ok] = perFrequency(double(coeff), n);
    if ~isempty(coeff) && (~ok || any(cellfun(@numel, coeffCols) > numel(row.symbols)))
        dropped{end+1} = coeffName; %#ok<AGROW>
        continue;
    end
    pieces = cell(1, numel(metrics));
    bad = false;
    for m = 1:numel(metrics)
        if isempty(vals{m}); continue; end
        [pieces{m}, ok] = perFrequency(vals{m}, n);
        if ~ok
            dropped{end+1} = valNames{m}; %#ok<AGROW>
            bad = true;
        end
    end
    if bad
        continue;
    end
    for j = 1:n
        entry = struct('model', did2.convert.registeredTerm(row.node, row.name), ...
            'equation', row.equation);
        if ~isempty(coeff)
            p = coeffCols{j};
            c = cell(1, numel(p));
            for k = 1:numel(p)
                [v, sym] = jFitNamed(row, row.symbols{k}, named);
                c{k} = coefficient(v, double(p(k)), sym);
            end
            entry.coefficients = did2.build.list(c{:});
        end
        if ~isempty(row.constraints)
            c = cell(1, size(row.constraints, 1));
            for k = 1:size(row.constraints, 1)
                [v, sym] = jFitNamed(row, row.constraints{k, 1}, named);
                c{k} = coefficient(v, row.constraints{k, 2}, sym);
            end
            entry.constraints = did2.build.list(c{:});
        end
        if named
            % the fit's variables: contrast (`c`) and the response (`R`)
            entry = jFitVariables(entry, row, contrast, response, []);
        end
        if nameFrequency && isnumeric(sf) && numel(sf) == n
            entry.conditions = did2.build.list(struct( ...
                'variable', did2.convert.registeredTerm('NCIT:C75389', 'Spatial Frequency'), ...
                'numeric', double(sf(j)), ...
                'unit', did2.convert.registeredTerm('', 'cycles per degree')));
        end
        met = struct();
        for m = 1:numel(metrics)
            if isempty(pieces{m}); continue; end
            % v1 empirical_c50_<variant> -> c50 (Jess Haley 2026-10-22
            % [significance with results]), half_maximum_below once the schema
            % declares it ([one spelling for the half-maximum point])
            met.(strrep(metrics{m}, 'empirical_c50', fitC50)) = pieces{m}{j};
        end
        if nested
            % [the shared fit entry]: under `metrics`, still matrices
            if ~isempty(fieldnames(met))
                entry.metrics = met;
            end
        else
            for f = reshape(fieldnames(met), 1, [])
                entry.(f{1}) = met.(f{1});
            end
        end
        fits{end+1} = entry; %#ok<AGROW>
    end
end
end

function [pieces, ok] = perFrequency(x, n)
% X split one piece per spatial frequency: column j when X has N columns (a
% row vector, or a matrix such as sensitivity's contrasts x SF or the
% parameters x SF), element j when X is a column of N values. OK is false
% when X is neither (an empty X is OK with no pieces).
pieces = {};
ok = true;
if isempty(x)
    return;
end
if size(x, 2) == n && ismatrix(x)
    pieces = arrayfun(@(j) x(:, j), 1:n, 'UniformOutput', false);
elseif isvector(x) && numel(x) == n
    pieces = num2cell(x(:)');
else
    ok = false;
end
end

function [v, nm] = getfn(s, names)
% the first of NAMES S carries (any case), and its name as spelled
v = [];
nm = '';
if ~isstruct(s); return; end
fn = fieldnames(s);
for i = 1:numel(names)
    hit = find(strcmpi(fn, names{i}), 1);
    if ~isempty(hit); nm = fn{hit}; v = s.(nm); return; end
end
end

function c = coefficient(variable, x, symbol)
% a fit's coefficient or constraint: in the new numeric shape the list item
% {variable, numeric} ([one shape for measured numbers], plan section 8,
% answer 5), as did2.build.fitEntry writes it; in the old shape {variable, value}.
% SYMBOL, when not empty, is the writer's symbol (jFitNamed).
c = struct('variable', variable);
if ~isempty(symbol)
    c.symbol = symbol;
end
if strcmp(did2.build.numericShape(), 'new')
    c.numeric = x;
else
    c.value = x;
end
end

function c = CELL_CLASS()
% the class whose value cell the schema questions above ask about: the
% calculation, whose chain holds the cell wherever the schema declares it (on
% the `contrast_sensitivity` kind the calculation took until Decided by Jess
% Haley, 2026-12-16 [contrast sensitivity is its calculator's shape], on the
% calculation itself once the kind retires into it, did-schema#591);
% jSchemaHasPath reads the cell in the class that declares it, so both
% schemas answer the same
c = 'contrast_sensitivity_calculation';
end
