function [value, valueAxes, leafFields, dropped, response, extra] = jTuningCurve(srcBlk, family, opts)
%JTUNINGCURVE A v1 tuning-curve result block as did-schema #88's
%   `tuning_curve` value, its dimensions and covariates, and the named
%   calculation's own blocks.
%
%   [VALUE, AXES, LEAFFIELDS, DROPPED, RESPONSE] = jTuningCurve(SRCBLK, FAMILY)
%
%   SRCBLK is the v1 result block (`orientation_direction_tuning`,
%   `contrast_tuning`, `spatial_frequency_tuning`, `temporal_frequency_tuning`,
%   `speed_tuning`) or `stimulus_tuningcurve` (FAMILY 'stimulus'). The mapping
%   is the signed tuning model (did-schema V_eta_tuning_model_plan.md:
%   2026-09-21 restructure, the #73 amendment of 2026-09-23 and the audit-2
%   amendment signed 2026-09-29):
%
%     VALUE (`tuning_curve.value`)   mean, stddev, stderr, individual,
%       raw_individual, control {mean, stddev, stderr, individual},
%       response_unit (a term), response_type (a bound term), coordinates.
%       response_unit is the PLAIN unit read from v1 `response_units`
%       (jResponseVariable): om:hertz for a spike rate, om:one for dF/F; any
%       other non-empty spelling is kept as its label, as before; an empty
%       one leaves the field out.
%       Per-trial arrays take the stimulus dimension FIRST and the trial
%       dimension last (audit 2, D3: "individual / raw_individual add one
%       trailing trial dimension"); v1 stored them trials x stimuli.
%     AXES   struct {dimensions, covariates, datum_order} of the stimulus
%       dimensions, or [] (audit 2, D3: `independent_variables[]` is dropped,
%       the dimensions are the value's; did-schema data_body AMENDMENT 6, Jess
%       Haley 2026-10-22 [covariates], `keys` before). One independent
%       variable: one dimension, its term the variable, and one `quantity`
%       covariate along it holding the values. SEVERAL (a tuningcurve over
%       spatial x temporal frequency, a speed tuning), per Jess Haley
%       2026-10-22 [tuning grid] (answer "4c"):
%         - the conditions form a FULL GRID (every combination of the
%           variables' distinct values present exactly once): one dimension
%           PER VARIABLE, in the order v1 lists the variables, its term the
%           variable and its n the number of distinct values, with one
%           `quantity` covariate along its own dimension holding those values
%           (ascending). Every per-condition array (mean, stddev, stderr,
%           individual, raw_individual, the control's) is reshaped from one
%           condition axis to the grid; the grid is laid out column-major
%           (`datum_order` 'F', the first variable fastest), which AXES states.
%         - otherwise: ONE dimension of n conditions, its term XCO:0000000
%           "experimental condition" (Jess Haley 2026-10-22 [stimulus
%           condition term]), with one `quantity` covariate
%           PER VARIABLE along it (the long format AMENDMENT 6 gives sparse
%           data); the arrays keep their one condition axis.
%       The joined 'a x b' label the dimension carried until 2026-10-22 is
%       gone. No corpus holds such a curve (34,690 tuning curves in the six
%       corpora, all over one variable; [tuning grid]), so both paths are
%       proven on synthetic fixtures only (testTuningCurveLevels).
%     VALUE also carries `significance` and `model_fit[]` on a fitted curve
%       (Jess Haley 2026-10-22 [significance with results], [one fit entry];
%       on tuning_curve_calculation until then).
%     LEAFFIELDS   the tuning summaries: `circular_statistics`
%       (orientation/direction, v1 `vector`); `interpolated_values`
%       (contrast, SF, TF, v1 `fitless`). Field names per the #73 naming pass.
%       jCalculation places each where the loaded schema declares it: in
%       `tuning_curve.value` once did-schema moves it there ([tuning summaries
%       in the value], Decided by Jess Haley, 2026-11-10), else on the named
%       calculation's own block.
%     DROPPED   cellstr naming every v1 field this mapping has no home for
%       (reported by the port, never silently): e.g. stimulus_tuningcurve's
%       stimid / presentation numbers. A contrast fit's relative_max_gain /
%       saturation_index / sensitivity go in the fit entry's `metrics` and
%       SF/TF's `abs` block is folded as 'absolute value' fit entries (both
%       below), once the schema in use declares them.
%   The raw curve's per-trial responses keep BOTH halves NDI stores:
%   `individual` / `control.individual` are keys x trials x 2 ([real, imag]
%   last) when v1 carries the *_imaginary half, keys x trials otherwise (Jess
%   Haley, 2026-10-21, "a1").
%
%   RESPONSE   struct {variable, outcome}: what the response measured, from
%     the same `response_units` (Jess Haley 2026-10-22 [response variable],
%     [dF/F as variable], [response variable nodes]; jResponseVariable).
%     VARIABLE is the registered term for the statement's `variable`: the
%     measured quantity, or EMPTY:0000398 "neural response" when the source
%     does not say ([unstated response variable], 2026-10-23); OUTCOME names
%     the case for the report.
%
%   NAMED BY SYMBOL (Decided by Jess Haley, 2026-11-11, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [tuning fit coefficients
%   named by symbol]): v1 stores a fit's coefficients as an unnamed vector.
%   Each becomes a `{variable, value}` entry whose variable is the label of
%   its SYMBOL in the writer's equation, in stored order; the model is one
%   registered term and `equation` the writer's formula in those symbols. The
%   table is did2.convert.tuningFitModels (read by the round trip too):
%   Naka-Rushton (EMPTY:0000416) [Rm c50 n s]; double Gaussian direction
%   tuning (EMPTY:0000441) [Rsp Rp Op sig Rn]; difference of Gaussians
%   (EMPTY:0000442) [a1 b1 a2 b2]; Movshon 2005 (EMPTY:0000443) [k fc fh B C];
%   log-Gaussian (EMPTY:0000444) [a b c d]; cubic spline interpolation
%   (EMPTY:0000445), no coefficients. The TF difference of Gaussians' leading
%   constant 0 (temporal_frequency_analysis.m `dog_par = [0 dog_par]`) is not
%   written; a TF DoG vector that does not start with 0, or any vector with
%   more values than its model has symbols, stays unplaced and carries the
%   document (carry-056). `movshon` and `movshon c` are one model, the first
%   with the constraint C = 0.
%   AMENDED 2026-12-03 (Decided by Jess Haley, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [fit symbols need term nodes],
%   [a fit with an equation names every symbol], [fit terms name their
%   meaning], [fit symbol terms batch 1] U5; Waltham-Data-Science/did-schema
%   #474): once the schema in use declares `symbol` on the fit's lists
%   (jFitSymbolsDeclared), each coefficient's and constraint's `variable` is
%   the symbol's registered term (did2.convert.tuningFitModels `terms`) and
%   its `symbol` the writer's symbol, and the fit names its independent
%   variable (the family's: Direction, Contrast, Spatial or Temporal
%   Frequency, with its symbol in `equation`) and its dependent variable (the
%   curve's response variable, symbol `R`); the cubic spline writes the
%   variables with no symbol. Until then a fit is written as before.
%
%   ONE FUNCTION, TOLD APART BY ITS CONSTRAINTS (Jess Haley, 2026-10-27, did-schema
%   V_eta_go_forward_class_audit.md):
%     contrast  [Naka-Rushton is one function] (2026-10-26), built by [tuning
%               fits use curve fitting now]: the writer's naka_rushton_RB_,
%               _RBN_ and _RBNS_ fits are ONE model, EMPTY:0000416
%               "Naka-Rushton function" ([Naka-Rushton function minted],
%               2026-10-30; NDIcalc-vis-matlab 00e3e0f
%               ndi.calc.vis.contrast_tuning writes the parameters as [Rm c50],
%               [Rm c50 n], [Rm c50 n s]), RB written as the constraints n = 1
%               and s = 1, RBN as s = 1, in the fit entry's `constraints`:
%               {variable 'n', value 1} and {'s', 1} ([tuning fit coefficients
%               named by symbol]; 'Naka-Rushton parameter 3' and '... 4'
%               before).
%     speed     [Priebe fits are one function]: the writer's `fit`,
%               `fit_no_speed` and `fit_fullspeed` are one equation
%               (NDIcalc-vis-matlab 00e3e0f: vis.speed.fit, fit_nospeed and
%               fit_fullspeed all fit vis.speed.tuningfunc, with the speed
%               index xi, parameter 3, bounded to [min_xi, max_xi], held at 0,
%               and held at 1): model 'Priebe fit' each, `fit_no_speed`
%               constrained {'Priebe fit parameter 3', 0} and `fit_fullspeed`
%               {'Priebe fit parameter 3', 1}.
%               AMENDED 2026-12-04 by [Priebe speed fit terms] and [Priebe
%               speed fit definitions] (Decided by Jess Haley, did-schema
%               docs/plans/did_v2_go_forward_class_audit.md; tracked in
%               Waltham-Data-Science/did-schema#477): the speed fits have
%               did2.convert.tuningFitModels rows (Priebe_fit,
%               Priebe_fit_no_speed, Priebe_fit_fullspeed; the row is the
%               prefix followed by the block name without 'fit'), so they are
%               written by NAMED BY SYMBOL above: model EMPTY:0000462, the
%               writer's equation, each of A zeta xi sigma_sf sigma_tf sf0
%               tf0 its registered term with its `symbol`, xi held as the
%               constraint {xi, 0} / {xi, 1}, and the two independent
%               variables Spatial Frequency `SF` and Temporal Frequency `TF`.
%               A fit block of any other name has no row and is written by
%               position, as before (and carried, carry-056, by
%               jSpeedTuning when it cannot be told apart).
%
%   CONTRAST METRICS ([contrast metrics added], 2026-10-27): a contrast fit's
%   relative_max_gain, saturation_index and sensitivity (10 entries) go in the
%   fit entry's `metrics`, named as on `contrast_sensitivity`. did-schema
%   declares them (Built: did-schema 3a1b316, `tuning_curve.json`
%   `value.model_fit.metrics`), so they are placed and carry nothing: Decided
%   by Jess Haley, 2026-12-11 [calculator gaps closed] (did-schema
%   did_v2_go_forward_class_audit.md) found every v1 result field placed and
%   asked that this text stop calling them carry-056. Each is still written
%   only when the schema in use declares it (jSchemaHasPath); only a schema
%   that does not (one older than 3a1b316) leaves it unplaced, carrying the
%   document (carry-056).
%
%   THE `abs` BLOCK ([absolute-value fits are fit entries], Decided by Jess
%   Haley, 2026-10-28, with [interpolated values are a list], 2026-10-30): an
%   SF or TF result's `abs` block (its fitless values and fits of the absolute
%   response) is folded the same way, ALONE, and returned in EXTRA.abs
%   {present, value, leafFields}; jCalculation places its fits as model_fit
%   entries and its fitless as an interpolated_values entry of the SAME
%   calculation, each with response_transform 'absolute value'. Its unplaced
%   fields are listed in DROPPED under 'abs.'.
%
%   OPTS.LeafClass: the named calculation the result folds into. [one real
%   class per calculator] (Decided by Jess Haley, 2026-12-11, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): once the schema in use
%   declares the calculator's own block on that class (jResultBlock), the
%   fit entries are checked against that block's `model_fit` (jFitPath): a
%   metric the class does not declare stays unplaced and carries the
%   document (carry-056), and the symbol and contrast-metric checks read the
%   class. jCalculation places `significance` and `model_fit` (returned in
%   VALUE, as before) and LEAFFIELDS in that block. '' (or a schema without
%   the block): tuning_curve.value, as before.
%
%   OPTS.Rebuilt (family 'stimulus'): raw-curve fields the caller rebuilds
%   from other documents, so they are placed ([tuning stimids rebuild]:
%   stimid, stimulus_presentation_number).
%
%   OPTS.VariedParameters (family 'stimulus'): the curve's varied stimulus
%   parameters, tuningcurve_calc's v1 input_parameters.independent_parameter
%   split at ',' (jCalculation). [tuning axes named from the varied property]
%   (Decided by Jess Haley, 2026-11-12, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): the axis (dimension term and
%   covariate variable) is named from them through the registered terms
%   (did2.convert.tuningNames: angle -> Direction NCIT:C42677, sFrequency ->
%   Spatial Frequency NCIT:C75389, tFrequency -> Temporal Frequency
%   NCIT:C25515, ...), not from `independent_variable_label`; an `angle` axis
%   whose values span less than 180 degrees is an orientation, Orientation
%   NCIT:C165680. The label text is carried in the migration report
%   ([notes are not storage]), not in notes: EXTRA.labelNote is the v1
%   label when the axis terms do not already restate it (letter case and '_'
%   versus space aside, [display label compared loosely]), else [];
%   jCalculation carries it with did2.convert.tuningLabelNote('carry', ...). With no varied
%   parameters (the tuning_response app's bare curve has no settings), one
%   per column that the name table does not hold, or a count that is not the
%   number of columns, the axis is named from the label, as before.
%   EXTRA.axisNaming says which: 'varied parameter', or 'label: <why>'
%   ('' outside family 'stimulus'); jCalculation leaves it as one
%   'tuning_axis_naming' note per folded raw curve, the count [tuning label
%   choices confirmed] (Decided by Jess Haley, 2026-11-17) asks for.
%
%   RESPONSE TYPE ([response type harmonics are integers], Decided by Jess
%   Haley, 2026-11-12): `properties.response_type` `mean` is NCIT:C53319
%   Arithmetic Mean and `peak` STATO:0000151 maximum observed value
%   (jResponseType). [harmonic is a field beside the response type] (Jess
%   Haley, 2026-11-17): F1 and F2 are NCIT:C94900 Fourier Analysis with
%   `value.harmonic` 1 and 2, once the loaded schema declares
%   tuning_curve.value.harmonic; until then they stay labels, as before.
%   [a tuning curve from mean+F1 names its calculation] (Decided by Jess
%   Haley, 2026-12-02): `mean+F1` writes no response type and sets
%   EXTRA.meanPlusF1; jCalculation names the mean+F1 calculation as the
%   curve's last input instead (no bare 'mean+F1' label, no new term).
%
%   OPTS.HalfHeight (family 'oridir'; [oridir half-height values], Jess
%   Haley, 2026-11-09, did-schema did_v2_tuning_model_plan.md): the four
%   values NDIcalc-vis-matlab's oridir calculator writes in v1 `vector`
%   (+vis/+oridir/+index/oridir_vectorindexes.m) go in LEAFFIELDS
%   .interpolated_values: half_low -> half_maximum_below, half_high ->
%   half_maximum_above, fwhh -> full_width_half_height, bandwidth ->
%   bandwidth. A point the calculator did not find (NaN) stays NaN; where
%   the writer wrote Inf (fwhh and bandwidth) the value is NaN. Each such
%   value's reason is a sentence in EXTRA.notes (T14: attempted, not
%   obtained), and the round trip writes Inf back for fwhh and bandwidth.
%   Any other non-finite value (-Inf, a NaN fwhh or bandwidth) has no
%   reading and stays unplaced. The caller sets it only when the schema in
%   use declares the block (siblings first); otherwise the four stay
%   unplaced and carry the document (carry-056), as before.
%   AMENDED 2026-12-01 by two decisions (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; Waltham-Data-Science/
%   did-schema#435 and #436):
%     [bandwidth accepted, not stored] (Jess Haley): v1 `vector.bandwidth`
%       (log2(half_high/half_low), octaves; NDIcalc-vis-matlab
%       +vis/+oridir/+index/compute_bandwidth.m, Inf when a point is not
%       found) is accepted from v1 and NOT written: it is computed from the
%       stored half points. It is accepted only when it IS that computation
%       of the stored half_low and half_high; one that is not stays
%       unplaced and carries the document (carry-056), so nothing is lost.
%       The round trip lists it as restated from the half points.
%       AMENDED 2026-12-02 by [bandwidth accepted within 1e-12] (Decided by
%       Jess Haley, 2026-12-02, the same document): "is that computation"
%       was an exact match (isequaln); it is now within a relative 1e-12
%       when both values are finite, and still exact for Inf and NaN
%       (did2.convert.oridirBandwidth).
%     [old octave fwhh carried] (Jess Haley): a `vector.fwhh` with neither
%       `half_low` nor `half_high` is the octave value the NDIcalc-vis-matlab
%       d015cbc writer wrote (compute_bandwidth, log2(high/low)), which cannot
%       become degrees; the document is carried whole as v1 (carry-187),
%       EXTRA.carryReasons holding the tagged reason.

arguments
    srcBlk
    family (1,:) char
    opts.LeafClass (1,:) char = ''   % the named calculation (jResultBlock, jFitPath)
    opts.Rebuilt = {}
    opts.HalfHeight (1,1) logical = false
    opts.VariedParameters = {}
end

value = struct();
valueAxes = [];
leafFields = struct();
dropped = {};
extra = struct('abs', struct('present', false, 'value', struct(), 'leafFields', struct()), ...
    'notes', '', 'labelNote', [], 'axisNaming', '', 'carryReasons', {{}}, ...
    'meanPlusF1', false);
[v0, ~, o0] = jResponseVariable([]);   % no block: the source does not say
response = struct('variable', v0, 'outcome', o0);
if ~isstruct(srcBlk) || ~isscalar(srcBlk)
    return;
end

if strcmp(family, 'stimulus')
    [value, valueAxes, dropped, response, extra.labelNote, extra.axisNaming] = ...
        rawCurve(srcBlk, opts.Rebuilt, opts.VariedParameters);
    return;
end

% ---- properties -----------------------------------------------------------
props = sub(srcBlk, 'properties');
% a recognised spelling converts to its registered term: equivalent spellings
% of one term are the same thing (Decided by Jess Haley, 2026-10-26 [spelling
% is notation]); the spellings are that term's registry `synonyms`
[value, response] = putUnit(value, getf(props, {'response_units', 'responseUnits'}));
rt = getf(props, {'response_type', 'responseType'});
if isstring(rt) && isscalar(rt); rt = char(rt); end
if ischar(rt) && ~isempty(rt)
    % [harmonic is a field beside the response type] (Jess Haley, 2026-11-17):
    % F1 / F2 are Fourier Analysis with `harmonic` 1 / 2, once the schema in
    % use declares tuning_curve.value.harmonic (siblings first)
    % [a tuning curve from mean+F1 names its calculation] (Decided by Jess
    % Haley, 2026-12-02): a 'mean+F1' curve writes no response type; the
    % caller (jCalculation) names the mean+F1 calculation as an input
    [t, h, fromSource] = jResponseType(rt, ...
        jSchemaHasPath('tuning_curve', {'value', 'harmonic'}), true);
    if fromSource
        extra.meanPlusF1 = true;
    else
        value.response_type = t;
    end
    if ~isempty(h); value.harmonic = h; end
end
co = getf(props, {'coordinates'});
if ischar(co) && ~isempty(co)
    % [one type per value slot path] V1 (Decided by Jess Haley, 2026-12-02,
    % did-schema did_v2_go_forward_class_audit.md): the closed list
    % compass | cartesian is `angle_convention` once the schema in use
    % declares it (did-schema #414); `coordinates` before. [enum values are
    % terms] (Decided by Jess Haley, 2026-12-28): the value is written as
    % the schema in use declares the field, the char while it is `char`,
    % the term (EMPTY "compass angle convention", ...) once it is an
    % `ontology_term` (did2.schema.enumValue)
    acDef = jSchemaField('tuning_curve', {'value', 'angle_convention'});
    if ~isempty(acDef)
        value.angle_convention = did2.schema.enumValue('angle_convention', co, ...
            jDeclaredType(acDef));
    else
        value.coordinates = co;
    end
end
% every other `properties` field was read by nothing and listed nowhere: it is
% unplaced too ([generic stage is lossless], Jess Haley, 2026-10-25)
readProps = {'response_units', 'responseUnits', 'response_type', 'responseType', 'coordinates'};
otherProps = setdiff(fieldnames(props), readProps);
for k = 1:numel(otherProps)
    if ~isempty(props.(otherProps{k}))
        dropped{end+1} = ['properties.' otherProps{k}]; %#ok<AGROW>
    end
end

% ---- the curve ------------------------------------------------------------
tc = sub(srcBlk, 'tuning_curve');
axesNames = {'direction', 'angle', 'contrast', 'spatial_frequency', ...
    'temporal_frequency', 'speed'};
present = {};
cols = {};
used = {};   % the field names AS SPELLED in the document (snake or camelCase)
for k = 1:numel(axesNames)
    [v, nm] = getfn(tc, axesNames(k));
    if isnumeric(v) && ~isempty(v)
        present{end+1} = axesNames{k}; %#ok<AGROW>
        cols{end+1} = double(v(:)); %#ok<AGROW>
        used{end+1} = nm; %#ok<AGROW>
    end
end
valueAxes = makeAxes(labelTerms(present), cols);
% [abbreviations spelled out] (Decided by Jess Haley, 2026-12-28): each
% statistic is written under the name the schema in use declares where it is
% written (statNames: stddev / stderr, then standard_deviation /
% standard_error)
[sdV, seV] = statNames({'value'});
[sdC, seC] = statNames({'value', 'control'});
[sdP, seP] = statNames({'value', 'control', 'pooled'});
[value, used] = takeArr(value, used, 'mean', tc, {'mean'}, false);
[value, used] = takeArr(value, used, sdV, tc, {'stddev'}, false);
[value, used] = takeArr(value, used, seV, tc, {'stderr'}, false);
[value, used] = takeArr(value, used, 'individual', tc, {'individual'}, true);
[value, used] = takeArr(value, used, 'raw_individual', tc, {'raw_individual'}, true);
ctl = struct();
[ctl, used] = takeArr(ctl, used, 'mean', tc, {'control_mean'}, false);
[ctl, used] = takeArr(ctl, used, sdC, tc, {'control_stddev'}, false);
[ctl, used] = takeArr(ctl, used, seC, tc, {'control_stderr'}, false);
[ctl, used] = takeArr(ctl, used, 'individual', tc, {'control_individual'}, true);
% the pooled control statistics (SF / TF writers): control_mean_stddev /
% control_mean_stderr -> control.pooled.stddev / .stderr (Jess Haley,
% 2026-10-21, "b"); camelCase read through getfn
pooled = struct();
[pooled, used] = takeArr(pooled, used, sdP, tc, {'control_mean_stddev'}, false);
[pooled, used] = takeArr(pooled, used, seP, tc, {'control_mean_stderr'}, false);
if ~isempty(fieldnames(pooled)); ctl.pooled = pooled; end
if ~isempty(fieldnames(ctl)); value.control = ctl; end
value = toGrid(value, valueAxes);
dropped = [dropped, prefixed('tuning_curve.', stated(tc, setdiff(fieldnames(tc), used)))];

% ---- significance (tuning_curve_calculation) -----------------------------
sig = sub(srcBlk, 'significance');
s = struct();
usedS = {};
for f = {'visual_response_anova_p', 'across_stimuli_anova_p'}
    [x, nm] = getfn(sig, f);
    if isnumeric(x) && isscalar(x)
        s.(f{1}) = double(x);
        usedS{end+1} = nm; %#ok<AGROW>
    end
end
% any other `significance` field (or one of the two that is not one number)
% was read by nothing and listed nowhere: it is unplaced too ([generic stage
% is lossless], Jess Haley, 2026-10-25; found by the round trip,
% testRawV1RoundTripTuning)
dropped = [dropped, prefixed('significance.', stated(sig, setdiff(fieldnames(sig), usedS)))];
if ~isempty(fieldnames(s))
    % in the value, beside the fits (Jess Haley 2026-10-22 [significance
    % with results]; tuning_curve_calculation.significance until then)
    value.significance = s;
end

% ---- circular statistics (orientation / direction: v1 `vector`) -----------
vec = sub(srcBlk, 'vector');
if ~isempty(fieldnames(vec))
    map = {'circular_variance', {'circular_variance'}; ...
        'direction_circular_variance', {'direction_circular_variance'}; ...
        'hotelling_t2_p', {'hotelling2test', 'Hotelling2Test'}; ...
        'direction_hotelling_t2_p', {'direction_hotelling2test', 'direction_Hotelling2Test'}; ...
        'direction_dot_product_p', {'dot_direction_significance'}; ...
        'orientation_preference', {'orientation_preference'}; ...
        'direction_preference', {'direction_preference'}};
    [cs, usedV] = scalarMap(vec, map);
    if ~isempty(fieldnames(cs)); leafFields.circular_statistics = cs; end
    if strcmp(family, 'oridir') && opts.HalfHeight
        [hh, usedH, extra.notes, extra.carryReasons] = halfHeightValues(vec);
        if ~isempty(fieldnames(hh)); leafFields.interpolated_values = hh; end
        usedV = [usedV, usedH];
    end
    dropped = [dropped, prefixed('vector.', stated(vec, setdiff(fieldnames(vec), usedV)))];
end

% ---- interpolated values (contrast / SF / TF: v1 `fitless`) ---------------
fl = sub(srcBlk, 'fitless');
if ~isempty(fieldnames(fl))
    map = {'half_maximum_below', {'L50', 'l50', 'interpolated_c50'}; ...
        'preferred_value', {'Pref', 'pref'}; ...
        'half_maximum_above', {'H50', 'h50'}; ...
        'bandwidth', {'bandwidth'}; ...
        'low_pass_index', {'low_pass_index'}; ...
        'high_pass_index', {'high_pass_index'}};
    if strcmp(family, 'contrast')
        map = map(1, :);   % contrast declares only the lower half-max point
    end
    [iv, usedF] = scalarMap(fl, map);
    if ~isempty(fieldnames(iv)); leafFields.interpolated_values = iv; end
    dropped = [dropped, prefixed('fitless.', stated(fl, setdiff(fieldnames(fl), usedF)))];
end

% ---- model fits -------------------------------------------------------------
% [fit symbols need term nodes] (Decided by Jess Haley, 2026-12-03; see NAMED
% BY SYMBOL): what a fit of a model row needs to name its variables
fitContext = struct('named', fitSymbolsDeclared(opts.LeafClass), ...
    'response', response.variable, 'axes', valueAxes, 'leafClass', opts.LeafClass);
fits = {};
names = fieldnames(srcBlk);
for k = 1:numel(names)
    nm = names{k};
    if ~(strcmp(nm, 'fit') || startsWith(nm, 'fit_')) || ~isstruct(srcBlk.(nm))
        continue;
    end
    [entries, d] = fitEntries(srcBlk.(nm), nm, family, fitContext);
    fits = [fits, entries]; %#ok<AGROW>
    dropped = [dropped, d]; %#ok<AGROW>
end
if ~isempty(fits)
    % one fit entry, in the curve's value (Jess Haley 2026-10-22 [one fit
    % entry]; tuning_curve_calculation.model_fit until then)
    value.model_fit = did2.build.list(fits{:});
end

% ---- the absolute-value fits (SF / TF: v1 `abs`) ---------------------------
% [absolute-value fits are fit entries] (Decided by Jess Haley, 2026-10-28):
% folded alone, returned in EXTRA.abs; jCalculation marks its entries
% 'absolute value' on the one calculation
absHandled = false;
if any(strcmp(family, {'sf', 'tf'}))
    [ab, abName] = getfn(srcBlk, {'abs'});
    if ~isempty(abName) && isstruct(ab) && isscalar(ab)
        absHandled = true;
        [av, ~, alf, ad, aresp, aextra] = jTuningCurve(ab, family, 'LeafClass', opts.LeafClass);
        dropped = [dropped, prefixed('abs.', ad)];
        % [a tuning curve from mean+F1 names its calculation]: an abs block's
        % response type has no home beside the absolute-value fits
        % (jCalculation absPlacement carries any other abs value, carry-056);
        % a mean+F1 one writes none, so it is listed here and still carries
        if aextra.meanPlusF1
            dropped{end+1} = 'abs.properties.response_type';
        end
        % the second calculation states the main block's variable: an abs
        % block whose recognised spelling names ANOTHER response (dF/F beside
        % spikes/s) would not come back, so it stays unplaced ([spelling is
        % notation] covers spellings of one term, not two terms)
        if isRecognised(aresp) && ~strcmp(aresp.outcome, response.outcome)
            dropped{end+1} = 'abs.properties.response_units';
        end
        extra.abs = struct('present', true, 'value', av, 'leafFields', alf);
    end
end

known = [{'properties', 'tuning_curve', 'significance', 'vector', 'fitless'}, ...
    names(strcmp(names, 'fit') | startsWith(names, 'fit_'))'];
if absHandled
    known{end+1} = 'abs';
end
fold = @(c) lower(strrep(c, '_', ''));
rest = names(~ismember(fold(names), fold(known)));
dropped = [dropped, reshape(stated(srcBlk, rest), 1, [])];
end

% =============================================================================

function [value, valueAxes, dropped, response, labelNote, naming] = rawCurve(st, rebuilt, varied)
% v1 `stimulus_tuningcurve` (tuningcurve_calc, and the raw pre-calculator curve).
% REBUILT: fields the caller rebuilds from other documents (placed here).
% VARIED: the varied stimulus parameters (OPTS.VariedParameters); LABELNOTE
% the v1 label for the notes, or [] (see the header); NAMING what the axis
% was named from (axisTerms).
value = struct();
rawLabel = getf(st, {'independent_variable_label'});
labels = rawLabel;
if ischar(labels); labels = {labels}; end
if isstring(labels); labels = cellstr(labels); end
if ~iscell(labels); labels = {}; end
iv = double(getf(st, {'independent_variable_value'}));
if isvector(iv); iv = iv(:); end
cols = {};
for d = 1:size(iv, 2)
    cols{end+1} = iv(:, d); %#ok<AGROW>
end
names = labels;
if numel(names) < numel(cols)
    % one label naming several columns ('spatial_frequency, temporal_frequency')
    if isscalar(names) && contains(names{1}, ',')
        names = strtrim(strsplit(names{1}, ','));
    end
    for d = numel(names) + 1:numel(cols)
        names{d} = sprintf('independent variable %d', d);
    end
end
[terms, labelNote, naming] = axisTerms(names(1:numel(cols)), cols, varied, rawLabel);
valueAxes = makeAxes(terms, cols);
used = {};   % the field names AS SPELLED in the document (snake or camelCase)
[~, nm] = getfn(st, {'independent_variable_label'}); used{end+1} = nm;
[~, nm] = getfn(st, {'independent_variable_value'}); used{end+1} = nm;
[sdV, seV] = statNames({'value'});   % [abbreviations spelled out]
[sdC, seC] = statNames({'value', 'control'});
[value, used] = takeArr(value, used, 'mean', st, {'response_mean'}, false);
[value, used] = takeArr(value, used, sdV, st, {'response_stddev'}, false);
[value, used] = takeArr(value, used, seV, st, {'response_stderr'}, false);
[value, used] = takeTrials(value, used, 'individual', st, ...
    {'individual_responses_real', 'individual_responses'}, {'individual_responses_imaginary'});
ctl = struct();
[ctl, used] = takeArr(ctl, used, 'mean', st, {'control_response_mean'}, false);
[ctl, used] = takeArr(ctl, used, sdC, st, {'control_response_stddev'}, false);
[ctl, used] = takeArr(ctl, used, seC, st, {'control_response_stderr'}, false);
[ctl, used] = takeTrials(ctl, used, 'individual', st, ...
    {'control_individual_responses_real'}, {'control_individual_responses_imaginary'});
if ~isempty(fieldnames(ctl)); value.control = ctl; end
value = toGrid(value, valueAxes);
[u, nm] = getfn(st, {'response_units'}); used{end+1} = nm;
[value, response] = putUnit(value, u);   % [spelling is notation]: placed
for k = 1:numel(rebuilt)
    [~, nm] = getfn(st, rebuilt(k));
    used{end+1} = nm; %#ok<AGROW>
end
used = used(~cellfun(@isempty, used));
rest = setdiff(fieldnames(st), used);
dropped = prefixed('stimulus_tuningcurve.', reshape(stated(st, rest), 1, []));
end

function names = stated(s, names)
%STATED Of NAMES (fields of S), the ones that hold a value. An empty field (the
%   writers' template blank, e.g. control_stimid = []) states nothing, so leaving
%   it out loses nothing ([generic stage is lossless], Jess Haley, 2026-10-25).
if isempty(names); return; end
keep = true(size(names));
for k = 1:numel(names)
    keep(k) = isfield(s, names{k}) && ~isempty(s.(names{k}));
end
names = names(keep);
end

function tf = isRecognised(response)
%ISRECOGNISED A recognised `response_units` spelling: written as the
%   registered unit (om:hertz, om:one) and variable (putUnit). Until
%   2026-10-26 such a document was carried whole as v1 ([generic stage is
%   lossless] counted the rewrite as unplaced); Decided by Jess Haley,
%   2026-10-26 [spelling is notation]: equivalent spellings of one registered
%   term are the same thing, so it converts, and the spellings are recorded as
%   the term's `synonyms` in the did-schema term registry (the round trip,
%   did2.convert.roundtrip, compares through them).
tf = isstruct(response) && isfield(response, 'outcome') ...
    && any(strcmp(response.outcome, {'neural firing rate', 'dF/F'}));
end

function terms = labelTerms(names)
% each axis named from its label (snake_case '_' as ' '), the registered term
% when the registry holds the name (jLabel)
terms = cellfun(@(nm) jLabel(strrep(nm, '_', ' ')), reshape(names, 1, []), ...
    'UniformOutput', false);
end

function [terms, labelNote, naming] = axisTerms(names, cols, varied, rawLabel)
%AXISTERMS The axis terms of a raw curve, and the label for its notes
%   ([tuning axes named from the varied property], Jess Haley, 2026-11-12;
%   see OPTS.VariedParameters in the header). NAMES are the label's parts,
%   one per column; RAWLABEL is v1 independent_variable_label as read.
%   NAMING says what the axis was named from, for the count [tuning label
%   choices confirmed] (Decided by Jess Haley, 2026-11-17, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md) asks for: 'varied
%   parameter', or 'label: ' and why (no independent_parameter; one the name
%   table does not hold; a count that is not the number of columns).
terms = labelTerms(names);
labelNote = [];
naming = 'varied parameter';
if ischar(varied) || isstring(varied); varied = cellstr(varied); end
if ~iscell(varied) || isempty(varied)
    naming = 'label: no independent_parameter';
    return;
end
if numel(varied) ~= numel(cols)
    naming = sprintf('label: %d independent_parameter(s) for %d column(s)', ...
        numel(varied), numel(cols));
    return;
end
byParameter = cell(1, numel(cols));
for d = 1:numel(cols)
    [v2, found] = did2.convert.tuningNames('v2', char(varied{d}));
    if ~found
        % a parameter the table does not hold: named from the label
        naming = sprintf('label: independent_parameter not in the name table: %s', ...
            char(varied{d}));
        return;
    end
    c = double(cols{d}(:));
    c = c(isfinite(c));
    if strcmp(varied{d}, 'angle') && ~isempty(c) && max(c) - min(c) < 180
        % an orientation, not a 0-360 direction
        byParameter{d} = did2.convert.registeredTerm('NCIT:C165680', 'Orientation');
    else
        byParameter{d} = jLabel(v2);
    end
end
terms = byParameter;
if ~isempty(rawLabel) && ~labelRestated(rawLabel, terms)
    labelNote = rawLabel;
end
end

function tf = labelRestated(rawLabel, terms)
%LABELRESTATED True when the v1 label is what the round trip rebuilds from
%   the axis terms (+roundtrip/private/rawCurveBlock.m: each term's name,
%   lower case, ' ' as '_', joined by ','), compared as [display label
%   compared loosely] (Jess Haley, 2026-11-10) compares: part by part at ',',
%   each trimmed, letter case and '_' versus space aside.
names = cellfun(@(t) lower(strrep(strtrim(char(t.name)), ' ', '_')), terms, ...
    'UniformOutput', false);
a = looseParts(rawLabel);
b = looseParts(strjoin(names, ','));
tf = ~isempty(a) && isequal(a, b);
end

function p = looseParts(x)
p = {};
if isstring(x); x = cellstr(x); end
if iscell(x)
    if ~all(cellfun(@ischar, x(:))); return; end
    x = strjoin(reshape(x, 1, []), ',');
end
if ~ischar(x) || isempty(strtrim(x)); return; end
p = strtrim(strsplit(x, ','));
p = cellfun(@(c) lower(regexprep(c, '[_\s]+', ' ')), p, 'UniformOutput', false);
end

function valueAxes = makeAxes(terms, cols)
%MAKEAXES The value's stimulus dimension(s) and the covariates along them,
%   TERMS{d} naming column d (labelTerms, axisTerms).
%   One column: dimension term = the variable, one quantity covariate.
%   Several columns of one length n (Jess Haley 2026-10-22 [tuning grid]):
%     a FULL GRID -> one dimension per variable (n_d = its distinct values),
%       one quantity covariate along each, `datum_order` 'F', and the field
%       `grid` (the column-major position of each condition) for toGrid;
%     otherwise -> ONE 'experimental condition' (XCO:0000000) dimension of n, one quantity
%       covariate per variable along it.
%   Ragged columns: no honest dimension; the values stay, without one.
valueAxes = [];
if isempty(cols)
    return;
end
n = numel(cols{1});
if any(cellfun(@numel, cols) ~= n)
    return;   % ragged: no honest dimension; the values stay, without one
end
if isscalar(cols)
    valueAxes = struct('dimensions', did2.build.dimension(terms{1}, n), ...
        'covariates', did2.build.covariate(terms{1}, 0, ...
            'Value', reshape(cols{1}, 1, [])));
    return;
end
[isGrid, levels, position] = fullGrid(cols);
k = numel(cols);
if isGrid
    dims = cell(1, k);
    covs = cell(1, k);
    for d = 1:k
        dims{d} = did2.build.dimension(terms{d}, numel(levels{d}));
        covs{d} = did2.build.covariate(terms{d}, d - 1, ...
            'Value', reshape(levels{d}, 1, []));
    end
    valueAxes = struct('dimensions', did2.build.list(dims{:}), ...
        'covariates', did2.build.list(covs{:}), 'datum_order', 'F', ...
        'grid', struct('extents', cellfun(@numel, levels), 'position', position));
    return;
end
% The `stimulus condition` dimension of [tuning grid] is XCO:0000000
% "experimental condition" (Jess Haley 2026-10-22 [stimulus condition term],
% did-schema V_eta_data_body_model_plan.md, answer "A").
covs = cell(1, k);
for d = 1:k
    covs{d} = did2.build.covariate(terms{d}, 0, 'Value', reshape(cols{d}, 1, []));
end
valueAxes = struct('dimensions', did2.build.dimension( ...
    struct('node', 'XCO:0000000', 'name', 'experimental condition'), n), ...
    'covariates', did2.build.list(covs{:}));
end

function [tf, levels, position] = fullGrid(cols)
%FULLGRID Do the n conditions (one row per condition across COLS) form a full
%   grid: every combination of the columns' distinct values present exactly
%   once? LEVELS{d} are column d's distinct values, ascending; POSITION(i) is
%   condition i's column-major (first variable fastest) linear index in the
%   grid of extents numel(LEVELS{d}).
k = numel(cols);
n = numel(cols{1});
levels = cell(1, k);
subs = zeros(n, k);
for d = 1:k
    c = double(cols{d}(:));
    if any(isnan(c))
        tf = false; position = []; return;
    end
    [levels{d}, ~, subs(:, d)] = unique(c);
    levels{d} = levels{d}(:);
end
ext = cellfun(@numel, levels);
position = zeros(n, 1);
stride = 1;
for d = 1:k
    position = position + (subs(:, d) - 1) * stride;
    stride = stride * ext(d);
end
position = position + 1;
tf = prod(ext) == n && numel(unique(position)) == n;
if ~tf
    position = [];
end
end

function value = toGrid(value, valueAxes)
%TOGRID Reshape every per-condition array of VALUE from one condition axis to
%   the grid makeAxes found ([tuning grid]); a no-op without one. An array is
%   per-condition when it is a vector of n (mean, stddev, stderr, the
%   control's) or has n rows (individual, raw_individual: n x trials, then
%   [real, imaginary]); anything else (a pooled scalar) is left as it is.
%   The statistics under either name ([abbreviations spelled out]: the one
%   the schema in use declares was written, statNames).
if ~isstruct(valueAxes) || ~isfield(valueAxes, 'grid')
    return;
end
g = valueAxes.grid;
stats = {'stddev', 'standard_deviation', 'stderr', 'standard_error'};
for f = [{'mean'}, stats, {'individual', 'raw_individual'}]
    if isfield(value, f{1}); value.(f{1}) = gridArray(value.(f{1}), g); end
end
if isfield(value, 'control') && isstruct(value.control)
    for f = [{'mean'}, stats, {'individual'}]
        if isfield(value.control, f{1})
            value.control.(f{1}) = gridArray(value.control.(f{1}), g);
        end
    end
end
end

function y = gridArray(x, g)
n = numel(g.position);
if ~isnumeric(x) || isempty(x)
    y = x;
    return;
end
if isvector(x) && numel(x) == n
    y = zeros(g.extents);
    y(g.position) = x(:);
elseif size(x, 1) == n
    sz = size(x);
    flat = reshape(x, n, []);
    out = zeros(prod(g.extents), size(flat, 2));
    out(g.position, :) = flat;
    y = reshape(out, [g.extents, sz(2:end)]);
else
    y = x;
end
end

function [entries, dropped] = fitEntries(blk, blockName, family, ctx)
% one v1 fit block -> one or more model_fit entries
entries = {};
dropped = {};
fn = fieldnames(blk);
% groups: prefixes P such that P_parameters (any case) is a field
prefixes = {};
for k = 1:numel(fn)
    t = regexp(fn{k}, '^(.*_)?parameters$', 'tokens', 'once', 'ignorecase');
    if ~isempty(t)
        prefixes{end+1} = t{1}; %#ok<AGROW>
    end
end
if isempty(prefixes)
    prefixes = {''};
end
claimed = false(size(fn));
for g = 1:numel(prefixes)
    P = prefixes{g};
    mine = false(size(fn));
    for k = 1:numel(fn)
        if ~isempty(P)
            mine(k) = startsWith(fn{k}, P);
        end
    end
    if isscalar(prefixes)
        mine = true(size(fn));   % the only group owns the unprefixed fields too
    end
    claimed = claimed | mine;
    grp = struct();
    for k = find(mine)'
        nm = fn{k};
        if ~isempty(P) && startsWith(nm, P)
            nm = nm(numel(P) + 1:end);
        end
        grp.(lower(nm)) = blk.(fn{k});
    end
    model = strtrim(regexprep(P, '_+$', ''));
    if isempty(model)
        model = blockName;
        if startsWith(model, 'fit_'); model = model(5:end); end
    end
    [model, constraints, spec] = oneFunction(model, blockName, family);
    [e, d] = oneFit(grp, model, constraints, family, spec, ctx);
    entries{end+1} = e; %#ok<AGROW>
    dropped = [dropped, prefixed([blockName '.' P], d)]; %#ok<AGROW>
end
dropped = [dropped, prefixed([blockName '.'], stated(blk, fn(~claimed)))];
end

function [model, constraints, spec] = oneFunction(model, blockName, family)
%ONEFUNCTION The one model a fit is, and the constraints that tell it apart:
%   see ONE FUNCTION and NAMED BY SYMBOL in the header. SPEC is the fit's row
%   of did2.convert.tuningFitModels (its term, symbols, equation and
%   constraints) when it has one, else [] and CONSTRAINTS are {coefficient
%   number, value} rows (a speed fit block with no row); MODEL stays the
%   label of a fit with no row.
constraints = zeros(0, 2);
spec = [];
stem = model;
if strcmp(family, 'speed') && strcmpi(model, 'Priebe_fit') && startsWith(blockName, 'fit')
    % [Priebe speed fit terms] (Jess Haley, 2026-12-04; did-schema #477): the
    % row of a speed block is the prefix followed by the block name without
    % 'fit' (fit -> Priebe_fit, fit_no_speed -> Priebe_fit_no_speed)
    stem = [model blockName(4:end)];
end
if any(strcmp(family, {'oridir', 'contrast', 'sf', 'tf', 'speed'}))
    row = did2.convert.tuningFitModels(family, stem);
    if isscalar(row)
        spec = row;
        return;
    end
end
if strcmp(family, 'speed') && strcmpi(model, 'Priebe_fit')
    % [Priebe fits are one function]: a block with no row is named by
    % position, as before
    switch blockName
        case 'fit_no_speed'
            constraints = [3 0];        % xi = 0
        case 'fit_fullspeed'
            constraints = [3 1];        % xi = 1
    end
end
end

function c = coefficient(variable, x, symbol)
% a fit's coefficient or constraint: in the new numeric shape the list item
% {variable, numeric} ([one shape for measured numbers], plan section 8,
% answer 5: "unit optional, empty for migrated fits since v1 states none"),
% as did2.build.fitEntry writes it; in the old shape {variable, value}.
% SYMBOL, when given and not empty, is the writer's symbol ([fit symbols need
% term nodes] G2; jFitNamed).
c = struct('variable', variable);
if nargin >= 3 && ~isempty(symbol)
    c.symbol = symbol;
end
if strcmp(did2.build.numericShape(), 'new')
    c.numeric = x;
else
    c.value = x;
end
end

function [e, dropped] = oneFit(s, model, constraints, family, spec, ctx)
label = strrep(model, '_', ' ');
used = {};
dropped = {};
p = getf(s, {'parameters'});
if nargin >= 5 && isstruct(spec) && isscalar(spec)
    % [tuning fit coefficients named by symbol] (Decided by Jess Haley,
    % 2026-11-11): the model term, the writer's formula, and each coefficient
    % and constraint named by its symbol, in stored order
    e = struct('model', did2.convert.registeredTerm(spec.node, spec.name));
    if ~isempty(spec.equation)
        e.equation = spec.equation;
    end
    [p, ok, syms] = storedCoefficients(s, p, spec);
    if ok
        used{end+1} = 'parameters';
        if ~isempty(p)
            c = cell(1, numel(p));
            for k = 1:numel(p)
                [v, sym] = jFitNamed(spec, syms{k}, ctx.named);
                c{k} = coefficient(v, double(p(k)), sym);
            end
            e.coefficients = did2.build.list(c{:});
        end
    else
        % more values than the model has symbols, or a TF difference of
        % Gaussians whose leading value is not the writer's constant 0: the
        % vector has no faithful naming, so it stays unplaced and the document
        % is carried (carry-056)
        dropped{end+1} = 'parameters';
    end
    if ~isempty(spec.constraints)
        c = cell(1, size(spec.constraints, 1));
        for k = 1:size(spec.constraints, 1)
            [v, sym] = jFitNamed(spec, spec.constraints{k, 1}, ctx.named);
            c{k} = coefficient(v, spec.constraints{k, 2}, sym);
        end
        e.constraints = did2.build.list(c{:});
    end
    if ctx.named
        % [fit symbols need term nodes] G3, [a fit with an equation names
        % every symbol] S2, [fit symbol terms batch 1] U5: the family's
        % independent variable and the curve's response, each with its
        % symbol in `equation` (none for the spline)
        % (the speed rows have two: Spatial and Temporal Frequency)
        [~, independent] = did2.convert.tuningFitModels(family);
        units = cell(1, numel(independent));
        for j = 1:numel(independent)
            units{j} = covariateUnit(ctx.axes, independent(j));
        end
        e = jFitVariables(e, spec, independent, ctx.response, units);
    end
else
    % [fixture terms F2 and F13-F16] (Decided by Jess Haley, 2026-12-01,
    % did-schema did_v2_go_forward_class_audit.md), F14: the speed fits'
    % model is the EMPTY term "Priebe speed tuning function" ([Priebe fits
    % are one function]). A speed fit block with no did2.convert.
    % tuningFitModels row (not fit, fit_no_speed or fit_fullspeed) keeps
    % positional names ('Priebe fit parameter <n>'), which no binding checks.
    modelLabel = label;
    if strcmp(family, 'speed') && strcmpi(model, 'Priebe_fit')
        modelLabel = 'Priebe speed tuning function';
    end
    e = struct('model', jLabel(modelLabel));
    if isnumeric(p) && ~isempty(p)
        c = cell(1, numel(p));
        for k = 1:numel(p)
            c{k} = coefficient(jLabel(sprintf('%s parameter %d', ...
                label, k)), double(p(k)));
        end
        e.coefficients = did2.build.list(c{:});
        used{end+1} = 'parameters';
    end
    if ~isempty(constraints)
        c = cell(1, size(constraints, 1));
        for k = 1:size(constraints, 1)
            c{k} = coefficient(jLabel(sprintf('%s parameter %d', label, ...
                constraints(k, 1))), constraints(k, 2));
        end
        e.constraints = did2.build.list(c{:});
    end
end
gd = struct();
% [abbreviations spelled out] (Decided by Jess Haley, 2026-12-28): r2 and sse
% are written under the names the schema in use declares on the fit entry's
% `goodness` (r_squared, sum_squared_error once it renames)
leaf = '';
if nargin >= 6 && isstruct(ctx) && isfield(ctx, 'leafClass')
    leaf = ctx.leafClass;
end
gdNames = jDeclaredNames(jFitField(leaf, {'goodness'}));
for f = {{'r2', {'r2', 'r_squared'}}, {'sse', {'sse'}}, {'sse_per_point', {'sse_per_point', 'sse_perpoint'}}}
    [x, nm] = getfn(s, f{1}{2});
    if isnumeric(x) && isscalar(x)
        gd.(did2.schema.slotName('goodness', f{1}{1}, gdNames)) = double(x);
        used{end+1} = nm; %#ok<AGROW>
    end
end
if ~isempty(fieldnames(gd)); e.goodness = gd; end
mmap = {'preferred_value', {'pref'}; 'half_maximum_below', {'l50', 'empirical_c50'}; ...
    'half_maximum_above', {'h50'}; 'bandwidth', {'bandwidth'}; ...
    'half_width_at_half_maximum', {'hwhh'}; ...
    'orientation_preference', {'orientation_angle_preference'}; ...
    'direction_preference', {'direction_angle_preference'}; ...
    'orientation_preferred_orthogonal_ratio', {'orientation_preferred_orthogonal_ratio'}; ...
    'orientation_preferred_orthogonal_ratio_rectified', {'orientation_preferred_orthogonal_ratio_rectified'}; ...
    'direction_preferred_null_ratio', {'direction_preferred_null_ratio'}; ...
    'direction_preferred_null_ratio_rectified', {'direction_preferred_null_ratio_rectified'}; ...
    'speed_tuning_index', {'speed_tuning_index'}; ...
    'spatial_frequency_preference', {'spatial_frequency_preference'}; ...
    'temporal_frequency_preference', {'temporal_frequency_preference'}; ...
    'partial_r2', {'partial_r2'}; 'nested_f_test_p', {'nested_f_test_p_value'}};
[m, um] = scalarMap(s, mmap);
used = [used, um];
if strcmp(family, 'contrast')
    % [contrast metrics added] (Jess Haley, 2026-10-27): named as on
    % contrast_sensitivity; written only once the schema declares them
    for f = {'relative_max_gain', 'saturation_index', 'sensitivity'}
        [x, nm] = getfn(s, f);
        if isempty(nm) || ~isnumeric(x) || isempty(x) ...
                || ~jFitPath(ctx.leafClass, {'metrics', f{1}})
            continue;
        end
        if strcmp(f{1}, 'sensitivity')
            m.(f{1}) = double(x(:));
        elseif isscalar(x)
            m.(f{1}) = double(x);
        else
            continue;
        end
        used{end+1} = nm; %#ok<AGROW>
    end
end
if ~isempty(jResultBlock(ctx.leafClass))
    % [one real class per calculator] (Decided by Jess Haley, 2026-12-11):
    % the class declares its own metrics; one it does not declare has no home
    % and carries the document (carry-056), named by its v2 name
    for f = reshape(fieldnames(m), 1, [])
        if ~jFitPath(ctx.leafClass, {'metrics', f{1}})
            m = rmfield(m, f{1});
            dropped{end+1} = ['metrics.' f{1}]; %#ok<AGROW>
        end
    end
end
if ~isempty(fieldnames(m)); e.metrics = m; end
% the sampled fit: x then y, as v1 stored them
xNames = {{'values', 'fit_angles', 'contrast'}, {'spatial_frequencies'}, {'temporal_frequencies'}};
yNames = {'fit', 'fit_values', 'values'};
[y, yn] = getfn(s, yNames);
xs = {};
for k = 1:numel(xNames)
    [x, xn] = getfn(s, setdiff(xNames{k}, {yn}));
    if isnumeric(x) && ~isempty(x) && ~strcmp(xn, yn)
        xs{end+1} = double(x(:)); %#ok<AGROW>
        used{end+1} = xn; %#ok<AGROW>
    end
end
if isnumeric(y) && ~isempty(y) && ~isempty(xs) && all(cellfun(@numel, xs) == numel(y))
    e.sampled_fit = struct('independent_values', [xs{:}], 'response', double(y(:)));
    used{end+1} = yn;
end
dropped = [dropped, reshape(stated(s, setdiff(fieldnames(s), [used, dropped])), 1, [])];
end

function tf = fitSymbolsDeclared(leafClass)
% jFitSymbolsDeclared, asked where LEAFCLASS's fits go (jFitPath)
tf = true;
for list = {'coefficients', 'constraints', 'independent_variables', 'dependent_variable'}
    tf = tf && jFitPath(leafClass, {list{1}, 'symbol'});
end
end

function [p, ok, syms] = storedCoefficients(s, p, spec)
%STOREDCOEFFICIENTS The coefficient values of a fit with a model row, in stored
%   order, and SYMS their symbols. OK is false when the v1 vector cannot be
%   named by the row's symbols: more values than symbols, or (SPEC.leadingZero,
%   the TF difference of Gaussians) a vector that is absent, empty or does not
%   start with the writer's constant 0, which the round trip would restore. A
%   fit with no `parameters` (the spline) is OK with no values.
%   SPEC.heldInVector (the speed fits): the vector also stores each held
%   coefficient at its place. It must hold all the row's symbols and each held
%   value must be exactly the constraint's (else OK is false and the vector
%   stays unplaced); the held values are then left out of P and SYMS, since
%   the constraint states them ([a fit with an equation names every symbol]
%   S1: a symbol is unique across coefficients and constraints).
ok = true;
syms = spec.symbols;
[~, nm] = getfn(s, {'parameters'});
if spec.leadingZero
    if ~(isnumeric(p) && ~isempty(p) && double(p(1)) == 0)
        ok = false;
        p = [];
        return;
    end
    p = p(2:end);
elseif isempty(nm) || ~isnumeric(p)
    p = [];
    ok = isempty(nm) || isempty(s.(nm));
    return;
end
p = double(p(:));
if numel(p) > numel(spec.symbols)
    ok = false;
    p = [];
    return;
end
syms = spec.symbols(1:numel(p));
if spec.heldInVector && ~isempty(spec.constraints)
    if numel(p) ~= numel(spec.symbols)
        ok = false;
        p = [];
        return;
    end
    keep = true(size(p));
    for k = 1:size(spec.constraints, 1)
        j = find(strcmp(spec.symbols, spec.constraints{k, 1}), 1);
        if isempty(j) || ~isequal(p(j), double(spec.constraints{k, 2}))
            ok = false;
            p = [];
            return;
        end
        keep(j) = false;
    end
    p = p(keep);
    syms = syms(keep);
end
end

function u = covariateUnit(valueAxes, term)
% the `unit` of the curve's covariate whose variable is TERM (by node), or []
% when there is none or it states no unit: a fit's independent variable takes
% it so that the rule fit_metric_unit (the fit's metrics are in the
% covariate's unit) holds
u = [];
if ~isstruct(valueAxes) || ~isfield(valueAxes, 'covariates') || isempty(term.node)
    return;
end
covs = valueAxes.covariates;
if iscell(covs); covs = [covs{:}]; end
if ~isstruct(covs) || ~isfield(covs, 'variable') || ~isfield(covs, 'unit')
    return;
end
for k = 1:numel(covs)
    v = covs(k).variable;
    if isstruct(v) && isfield(v, 'node') && strcmpi(strtrim(char(v.node)), term.node) ...
            && isstruct(covs(k).unit) && ~isempty(covs(k).unit)
        u = covs(k).unit;
        return;
    end
end
end

function [out, used, notes, carryReasons] = halfHeightValues(vec)
%HALFHEIGHTVALUES The oridir calculator's half-height values ([oridir
%   half-height values], Jess Haley, 2026-11-09): OUT the interpolated_values
%   fields, USED the v1 `vector` names placed (or accepted), NOTES one
%   sentence per value that is NaN in v2 (T14), CARRYREASONS the tagged
%   reasons the document is carried whole. A value with no reading is left
%   out of USED, so it stays unplaced.
%
%   [bandwidth accepted, not stored] (Decided by Jess Haley, 2026-12-01,
%   did-schema did_v2_go_forward_class_audit.md; did-schema#435): `bandwidth`
%   is not written; it is accepted (in USED) when it is what
%   NDIcalc-vis-matlab compute_bandwidth gives for the stored half points:
%   Inf when either is NaN, else log2(half_high/half_low).
%   [bandwidth accepted within 1e-12] (Decided by Jess Haley, 2026-12-02,
%   the same document): a finite one is accepted within a relative 1e-12 of
%   that; Inf and NaN only exactly (did2.convert.oridirBandwidth).
%   [old octave fwhh carried] (Decided by Jess Haley, 2026-12-01; did-schema
%   #436): a `fwhh` with neither half point is the d015cbc writer's octave
%   value; the document is carried (carry-187).
out = struct();
used = {};
sentences = {};
carryReasons = {};
[lo, loName] = getfn(vec, {'half_low'});
[hi, hiName] = getfn(vec, {'half_high'});
[fw, fwName] = getfn(vec, {'fwhh'});
if ~isempty(fwName) && isempty(loName) && isempty(hiName)
    % [old octave fwhh carried]: not labelled degrees; the whole document is
    % carried, so nothing else here is placed
    carryReasons{end+1} = ['[carry-187] orientation_direction_tuning.vector.fwhh ' ...
        '(no half_low or half_high: the octave value of the NDIcalc-vis-matlab ' ...
        'd015cbc writer, log2(high/low), which cannot be read as degrees: ' ...
        '[old octave fwhh carried])'];
    used{end+1} = fwName;
    notes = '';
    return;
end
rows = { ...
    'half_maximum_below', 'half_low', false, ...
        ['half_maximum_below is NaN: the calculator found no direction below ' ...
        'the peak where the mean response falls to half its maximum ' ...
        '(v1 vector.half_low NaN).']; ...
    'half_maximum_above', 'half_high', false, ...
        ['half_maximum_above is NaN: the calculator found no direction above ' ...
        'the peak where the mean response falls to half its maximum ' ...
        '(v1 vector.half_high NaN).']; ...
    'full_width_half_height', 'fwhh', true, ...
        ['full_width_half_height is NaN: the calculator wrote Inf, as it does ' ...
        'when a half-height point is not found (v1 vector.fwhh Inf).']};
for k = 1:size(rows, 1)
    [x, nm] = getfn(vec, rows(k, 2));
    if ~(isnumeric(x) && isscalar(x))
        continue;
    end
    x = double(x);
    infIsNotFound = rows{k, 3};
    if isfinite(x)
        out.(rows{k, 1}) = x;
    elseif (infIsNotFound && isequal(x, Inf)) || (~infIsNotFound && isnan(x))
        out.(rows{k, 1}) = NaN;
        sentences{end+1} = rows{k, 4}; %#ok<AGROW>
    else
        continue;   % -Inf, or NaN where the writer writes Inf: no reading
    end
    used{end+1} = nm; %#ok<AGROW>
end
% [bandwidth accepted, not stored]
[bw, bwName] = getfn(vec, {'bandwidth'});
if ~isempty(bwName) && isnumeric(bw) && isscalar(bw) ...
        && isnumeric(lo) && isscalar(lo) && isnumeric(hi) && isscalar(hi)
    % [bandwidth accepted within 1e-12] (Jess Haley, 2026-12-02): within a
    % relative 1e-12 of the computation when both are finite; Inf and NaN
    % exactly (did2.convert.oridirBandwidth)
    [~, accepted] = did2.convert.oridirBandwidth(lo, hi, bw);
    if accepted
        used{end+1} = bwName;
    end
end
notes = strjoin(sentences, ' ');
end

function [out, used] = scalarMap(s, map)
out = struct();
used = {};
for k = 1:size(map, 1)
    [x, nm] = getfn(s, map{k, 2});
    if isnumeric(x) && isscalar(x)
        out.(map{k, 1}) = double(x);
        used{end+1} = nm; %#ok<AGROW>
    end
end
end

function [v, response] = putUnit(v, u)
% The plain unit and the response variable, both from v1 `response_units`
% (jResponseVariable). A recognised spelling writes the registered unit
% (om:hertz, om:one); any other non-empty spelling keeps its label, as before;
% an empty one writes nothing.
if isstring(u) && isscalar(u); u = char(u); end
[variable, unit, outcome] = jResponseVariable(u);
response = struct('variable', variable, 'outcome', outcome);
if ~isempty(unit)
    v.response_unit = unit;
elseif ischar(u) && ~isempty(strtrim(u))
    v.response_unit = jLabel(strtrim(u));
end
end

function s = putArr(s, name, x, trialsLast)
if isnumeric(x) && ~isempty(x)
    x = double(x);
    if trialsLast && ismatrix(x) && ~isvector(x)
        x = x.';   % v1: trials x stimuli; #88: stimuli x trials (D3)
    end
    s.(name) = x;
end
end

function [s, used] = takeTrials(s, used, name, src, realNames, imagNames)
% A per-trial response that NDI stores as two halves (tuning_response.m
% :465-472, individual_responses_real / _imaginary, trials x points in v1):
% keys x trials x 2, [real, imaginary] in the LAST dimension, whenever the
% imaginary half is carried; keys x trials when it is absent (Jess Haley,
% 2026-10-21, "a1"). Both names as spelled are recorded as read.
[re, nmR] = getfn(src, realNames);
[im, nmI] = getfn(src, imagNames);
if ~isempty(nmR); used{end+1} = nmR; end
if ~isempty(nmI); used{end+1} = nmI; end
if ~(isnumeric(re) && ~isempty(re))
    return;
end
x = trialsLastOrient(double(re));
if isnumeric(im) && ~isempty(im) && isequal(size(im), size(re))
    x = cat(3, x, trialsLastOrient(double(im)));
end
s.(name) = x;
end

function x = trialsLastOrient(x)
% v1: trials x stimuli; #88: stimuli x trials (D3), as putArr does
if ismatrix(x) && ~isvector(x)
    x = x.';
end
end

function [s, used] = takeArr(s, used, name, src, names, trialsLast)
% putArr from the first of NAMES SRC carries, recording the name as spelled
[x, nm] = getfn(src, names);
s = putArr(s, name, x, trialsLast);
if ~isempty(nm)
    used{end+1} = nm;
end
end

function b = sub(s, name)
b = struct();
[v, nm] = getfn(s, {name});
if ~isempty(nm) && isstruct(v) && isscalar(v)
    b = v;
end
end

function v = getf(s, names)
v = getfn(s, names);
end

function [v, nm] = getfn(s, names)
% The first of NAMES that S carries. A NESTED field is not renamed by
% universalRenames (it snake_cases only a block's immediate field names), so
% each name is matched in any case AND in its camelCase spelling (controlMean
% for control_mean): case and underscores are ignored, an exact match first.
% NM is the field name as spelled in S.
v = [];
nm = '';
if ~isstruct(s); return; end
fn = fieldnames(s);
folded = lower(strrep(fn, '_', ''));
for i = 1:numel(names)
    hit = find(strcmpi(fn, names{i}), 1);
    if isempty(hit)
        hit = find(strcmp(folded, lower(strrep(names{i}, '_', ''))), 1);
    end
    if ~isempty(hit)
        nm = fn{hit};
        v = s.(nm);
        return;
    end
end
end

function c = prefixed(p, names)
c = cellfun(@(n) [p n], reshape(names, 1, []), 'UniformOutput', false);
end

function t = shortestText(x)
% The shortest decimal text that reads back as exactly X (0.04, not
% 0.040000000000000001), so a label stays lossless and readable.
for p = 1:17
    t = sprintf('%.*g', p, x);
    if str2double(t) == x
        return;
    end
end
end

function [sd, se] = statNames(steps)
%STATNAMES The names the schema in use declares for a tuning curve's
%   standard deviation and standard error at STEPS ({'value'}, {'value',
%   'control'}, {'value', 'control', 'pooled'}): stddev / stderr until
%   did-schema renames them, standard_deviation / standard_error after
%   ([abbreviations spelled out], Decided by Jess Haley, 2026-12-28, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; did2.schema.slotName).
declared = jDeclaredNames(jSchemaField('tuning_curve', steps));
sd = did2.schema.slotName('tuning_curve', 'stddev', declared);
se = did2.schema.slotName('tuning_curve', 'stderr', declared);
end
