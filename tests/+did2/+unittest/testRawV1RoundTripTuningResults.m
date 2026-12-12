function tests = testRawV1RoundTripTuningResults
%TESTRAWV1ROUNDTRIPTUNINGRESULTS The NDI apps' own tuning results read as raw
%   v1, and their round trip: stimulus_tuningcurve, orientation_direction_tuning.
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md): [migrators read raw v1], [migration
%   reliability practices] (a), [renames carry is temporary].
%
%   THE v1 DOCUMENTS. ndi.app.stimulus.tuning_response (stimulus_tuningcurve)
%   and ndi.app.oridirtuning (orientation_direction_tuning) build the same
%   result block the calculators do (tuning_response.m tuning_curve, the code
%   ndi.calc.stimulus.tuningcurve calls; oridirtuning.m
%   calculate_oridir_indexes, the same struct ndi.calc.vis.oridir writes). So
%   each fixture is the calculator's stored self-test output's result block
%   (tests/+did2/fixtures/ndi_writer_outputs: tuningcurve_calc.mock.1.json,
%   oridirtuning_calc.mock.1.json) over its NDI template at the locked
%   NDI-matlab `main` (3cb19a8: stimulus_tuningcurve.json,
%   orientation_direction_tuning.json, base.json, copied verbatim), with the
%   app writer's own blocks: E.newdocument() (no app block) for the tuning
%   curve; the app's newdocument() app block for the orientation document;
%   their edges.
%
%   WHAT THE WRITERS' DOCUMENTS DO TODAY. stimulus_tuningcurve is carried
%   (carry-056: stimid and stimulus_presentation_number have no v2 home, as for
%   tuningcurve_calc); the same document with those removed converts and loses
%   nothing. A field outside the template carries the document under carry-100
%   instead (Decided by Jess Haley, 2026-10-27 [tuning stray fields are
%   malformed]). orientation_direction_tuning converts and loses nothing. No known
%   findings.
%
%   contrast_tuning, spatial_frequency_tuning, temporal_frequency_tuning and
%   speed_tuning (the NDIcalc-vis result blocks, templates from
%   NDIcalc-vis-matlab 00e3e0f) are switched too; their round trips are
%   testRawV1RoundTripTuningBlocks.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function testTheSwitchListsTheFamily(testCase)
names = did2.convert.rawV1Classes();
verifyTrue(testCase, any(strcmp(names, 'stimulus_tuningcurve')));
verifyTrue(testCase, any(strcmp(names, 'orientation_direction_tuning')));
end

function testWriterShapesRoundTrip(testCase)
f = fixtures();
for k = 1:size(f, 1)
    [label, v1, carried] = f{k, :};
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyEqual(testCase, r.carried, carried, [label ': carried?']);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, label, {});
end
end

function testTheConvertedDocumentsValidate(testCase)
for v1 = {curveConverted(), oridir()}
    out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
    verifyEmpty(testCase, out.quarantine, v1{1}.document_class.class_name);
end
end

function testAFieldTheFoldDoesNotReadCarriesTheDocument(testCase)
% Decided by Jess Haley, 2026-10-27 [tuning stray fields are malformed]: a
% field, block or edge outside the class's NDI template cites carry-100
% ([fields outside the template are malformed]), not carry-056
v1 = oridir();
v1.orientation_direction_tuning.extra_index = 3;
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: orientation_direction_tuning.extra_index');
v1 = did2.unittest.helpers.setDependency(curveConverted(), 'probe_id', 'p_1');
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: depends_on probe_id');
v1 = oridir();
v1.app.license = 'MIT';
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: app.license');
end

function testATemplateFieldWithNoHomeCitesCarry056(testCase)
% [tuning stray fields are malformed]: carry-056 keeps only fields the writer
% does write that v2 has no home for yet. The writer's own tuning curve states
% stimid and stimulus_presentation_number (stimulus_tuningcurve.json declares
% both); with a stray field beside them, the one note cites each by its row.
[~, notes] = did2.unittest.helpers.carryNote({curve()});
for f = {'stimid', 'stimulus_presentation_number'}
    verifyEqual(testCase, did2.unittest.helpers.carryRowFor(notes, ...
        ['stimulus_tuningcurve.' f{1}]), 'carry-056', f{1});
end
v1 = curve();
v1.stimulus_tuningcurve.stray_index = 3;
[carried, notes] = did2.unittest.helpers.carryNote({v1});
verifyTrue(testCase, carried, 'not carried as the untouched v1 source');
verifyEqual(testCase, did2.unittest.helpers.carryRowFor(notes, ...
    'stimulus_tuningcurve.stray_index'), 'carry-100', notes);
verifyEqual(testCase, did2.unittest.helpers.carryRowFor(notes, ...
    'stimulus_tuningcurve.stimid'), 'carry-056', notes);
verifyTrue(testCase, startsWith(notes, ['[carry-100] malformed: outside the NDI template, unplaced: ' ...
    'stimulus_tuningcurve.stray_index; unplaced: [carry-056] ']), notes);
end

function testADifferentSourceIsReportedLost(testCase)
v1 = oridir();
out = runRaw(v1);
v1.orientation_direction_tuning.properties.response_type = 'max';
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(strcmp({r.lost.path}, ...
    'orientation_direction_tuning.properties.response_type')));
end

% ===================== [oridir half-height values] =====================
% Decided by Jess Haley, 2026-11-09 (did-schema did_v2_tuning_model_plan.md;
% DID-matlab #423): the four values NDIcalc-vis-matlab's oridir calculator now
% writes in `vector` go in `interpolated_values` on the calculation; a point
% the calculator did not find is NaN with the reason in `notes` (T14), and
% where the writer wrote Inf (fwhh, bandwidth) the value is NaN and the round
% trip writes Inf back. Written only once the schema in use declares the
% block (siblings first): both states are asserted, so the test says which
% one this run measured.

function testOridirHalfHeightValuesFromTheNewWriter(testCase)
v1 = oridirHalfHeight();
if ~schemaDeclaresHalfHeight()
    verifyCarried(testCase, v1, 'orientation_direction_tuning.vector.half_low');
    return;
end
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
iv = halfHeightOf(out, v1.base.id);
vec = v1.orientation_direction_tuning.vector;
verifyEqual(testCase, iv.half_maximum_below, vec.half_low);
verifyEqual(testCase, iv.half_maximum_above, vec.half_high);
verifyEqual(testCase, iv.full_width_half_height, vec.fwhh);
% UPDATED 2026-12-01: [bandwidth accepted, not stored] (Decided by Jess
% Haley, did-schema did_v2_go_forward_class_audit.md; did-schema#435): the
% writer's bandwidth is accepted and not written; the round trip restates it
% from the half points
verifyFalse(testCase, isfield(iv, 'bandwidth'), 'bandwidth is not stored');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'oridir with half-height values', {});
for f = {'half_low', 'half_high', 'fwhh'}
    verifyTrue(testCase, any(strcmp(r.matched, ['orientation_direction_tuning.vector.' f{1}])), f{1});
end
verifyTrue(testCase, any(strcmp(r.restated, 'orientation_direction_tuning.vector.bandwidth')), ...
    'bandwidth is restated from the half points');
out = did2.convert.v1_to_v2({v1}, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, 'the converted document validates');
end

function testOridirHalfHeightValuesInTheValue(testCase)
% [tuning summaries in the value] (Decided by Jess Haley, 2026-11-10): on a
% schema copy that declares interpolated_values in tuning_curve.value, the
% half-height values are written there, validate and round trip, as above
did2.unittest.helpers.tuningSummariesSchema(testCase);
testOridirHalfHeightValuesFromTheNewWriter(testCase);
v1 = oridirHalfHeight();
out = runRaw(v1);
[~, leaf] = halfHeightOf(out, v1.base.id);
assertNotEmpty(testCase, fieldnames(leaf));
[blockName, inBlock] = did2.unittest.helpers.resultBlockName('orientation_direction_tuning_calculation');
if inBlock
    % [one real class per calculator] (Decided by Jess Haley, 2026-12-11):
    % the calculator's own block holds them, the value does not
    verifyNotEmpty(testCase, did2.unittest.helpers.tuningSummary(leaf, 'interpolated_values'), ...
        ['the half-height values are in the ' blockName ' block']);
    verifyFalse(testCase, isfield(did2.unittest.helpers.valueCell(leaf), 'interpolated_values'), ...
        'and not in tuning_curve.value');
    return;
end
verifyTrue(testCase, isfield(did2.unittest.helpers.valueCell(leaf), 'interpolated_values'), ...
    'the half-height values are in tuning_curve.value');
verifyFalse(testCase, isfield(leaf, 'orientation_direction_tuning_calculation') ...
    && isstruct(did2.document.blockOf(leaf, 'orientation_direction_tuning_calculation')) ...
    && isfield(did2.document.blockOf(leaf, 'orientation_direction_tuning_calculation'), 'interpolated_values'), ...
    'and not on the calculator');
end

function testOridirHalfHeightPointsNotFound(testCase)
% the writer's not-found output (compute_fwhh / compute_bandwidth): half_low
% and half_high NaN, fwhh and bandwidth Inf
v1 = oridirHalfHeight();
v1.orientation_direction_tuning.vector.half_low = NaN;
v1.orientation_direction_tuning.vector.half_high = NaN;
v1.orientation_direction_tuning.vector.fwhh = Inf;
v1.orientation_direction_tuning.vector.bandwidth = Inf;
if ~schemaDeclaresHalfHeight()
    verifyCarried(testCase, v1, 'orientation_direction_tuning.vector.half_low');
    return;
end
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
[iv, leaf] = halfHeightOf(out, v1.base.id);
for f = {'half_maximum_below', 'half_maximum_above', 'full_width_half_height'}
    verifyTrue(testCase, isnan(iv.(f{1})), [f{1} ' is NaN']);
    verifyTrue(testCase, contains(did2.document.blockOf(leaf, 'statement').notes, [f{1} ' is NaN']), ...
        sprintf('T14: the reason is in notes: %s', did2.document.blockOf(leaf, 'statement').notes));
end
% [bandwidth accepted, not stored]: the writer's Inf is what the NaN half
% points give, so it is accepted, not written, and restated
verifyFalse(testCase, isfield(iv, 'bandwidth'), 'bandwidth is not stored');
verifyFalse(testCase, contains(did2.document.blockOf(leaf, 'statement').notes, 'bandwidth'), did2.document.blockOf(leaf, 'statement').notes);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'oridir half-height points not found', {});
out = did2.convert.v1_to_v2({v1}, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, 'the converted document validates');
end

function testAnOridirHalfHeightValueWithNoReadingIsCarried(testCase)
% -Inf, or NaN where the writer writes Inf, has no reading: carried (carry-056)
if ~schemaDeclaresHalfHeight()
    return;
end
v1 = oridirHalfHeight();
v1.orientation_direction_tuning.vector.bandwidth = -Inf;
verifyCarried(testCase, v1, 'orientation_direction_tuning.vector.bandwidth');
v1 = oridirHalfHeight();
v1.orientation_direction_tuning.vector.fwhh = NaN;
verifyCarried(testCase, v1, 'orientation_direction_tuning.vector.fwhh');
end

% ============ [bandwidth accepted, not stored], [old octave fwhh carried] ====
% Decided by Jess Haley, 2026-12-01 (did-schema
% docs/plans/did_v2_go_forward_class_audit.md; Waltham-Data-Science/
% did-schema#435 and #436).

function testABandwidthTheHalfPointsDoNotGiveIsCarried(testCase)
% accepted only when it IS log2(half_high/half_low) of the stored points:
% one that is not is not recoverable, so the document carries (carry-056)
if ~schemaDeclaresHalfHeight()
    return;
end
v1 = oridirHalfHeight();
v1.orientation_direction_tuning.vector.bandwidth = ...
    v1.orientation_direction_tuning.vector.bandwidth + 0.5;
verifyCarried(testCase, v1, '[carry-056] orientation_direction_tuning.vector.bandwidth');
end

function testABandwidthOneUlpOffIsAccepted(testCase)
% [bandwidth accepted within 1e-12] (Decided by Jess Haley, 2026-12-02,
% did-schema docs/plans/did_v2_go_forward_class_audit.md): a v1 bandwidth
% one ulp from log2(half_high/half_low) is within a relative 1e-12, so it
% is accepted and not written, as an exact one is, and the round trip
% restates it
if ~schemaDeclaresHalfHeight()
    return;
end
v1 = oridirHalfHeight();
bw = v1.orientation_direction_tuning.vector.bandwidth;
v1.orientation_direction_tuning.vector.bandwidth = bw + eps(bw);
verifyNotEqual(testCase, v1.orientation_direction_tuning.vector.bandwidth, bw, ...
    'the test value is one ulp off, not equal');
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
iv = halfHeightOf(out, v1.base.id);
verifyFalse(testCase, isfield(iv, 'bandwidth'), 'bandwidth is not stored');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried, 'one ulp off is accepted, not carried');
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'oridir bandwidth one ulp off', {});
verifyTrue(testCase, any(strcmp(r.restated, 'orientation_direction_tuning.vector.bandwidth')), ...
    'bandwidth is restated from the half points');
end

function testABandwidth1e9OffIsCarried(testCase)
% [bandwidth accepted within 1e-12]: 1e-9 from the computation is outside a
% relative 1e-12, so the document is still carried (carry-056)
if ~schemaDeclaresHalfHeight()
    return;
end
v1 = oridirHalfHeight();
v1.orientation_direction_tuning.vector.bandwidth = ...
    v1.orientation_direction_tuning.vector.bandwidth + 1e-9;
verifyCarried(testCase, v1, '[carry-056] orientation_direction_tuning.vector.bandwidth');
end

function testOridirBandwidthTolerance(testCase)
% [bandwidth accepted within 1e-12]: did2.convert.oridirBandwidth's ACCEPTED,
% on its own: relative 1e-12 for finite values, exact for Inf and NaN
lo = 6.263486348745959;
hi = 83.7192539642957;
[bw, ok] = did2.convert.oridirBandwidth(lo, hi, log2(hi / lo));
verifyEqual(testCase, bw, log2(hi / lo));
verifyTrue(testCase, ok, 'the exact value');
[~, ok] = did2.convert.oridirBandwidth(lo, hi, bw + eps(bw));
verifyTrue(testCase, ok, 'one ulp off');
[~, ok] = did2.convert.oridirBandwidth(lo, hi, bw - eps(bw));
verifyTrue(testCase, ok, 'one ulp below');
[~, ok] = did2.convert.oridirBandwidth(lo, hi, bw + 1e-9);
verifyFalse(testCase, ok, '1e-9 off');
[~, ok] = did2.convert.oridirBandwidth(lo, hi, Inf);
verifyFalse(testCase, ok, 'Inf for finite points');
[~, ok] = did2.convert.oridirBandwidth(lo, hi, NaN);
verifyFalse(testCase, ok, 'NaN for finite points');
[bw, ok] = did2.convert.oridirBandwidth(NaN, hi, Inf);
verifyEqual(testCase, bw, Inf);
verifyTrue(testCase, ok, 'Inf when a point is not found');
[~, ok] = did2.convert.oridirBandwidth(NaN, hi, 1e300);
verifyFalse(testCase, ok, 'a finite value is not Inf, however large');
[~, ok] = did2.convert.oridirBandwidth(NaN, hi, NaN);
verifyFalse(testCase, ok, 'NaN is not Inf');
[~, ok] = did2.convert.oridirBandwidth(lo, lo, eps);
verifyFalse(testCase, ok, 'relative to 0 only 0 is accepted');
[~, ok] = did2.convert.oridirBandwidth(lo, lo, 0);
verifyTrue(testCase, ok, '0 for equal points');
[~, ok] = did2.convert.oridirBandwidth(lo, hi, 'x');
verifyFalse(testCase, ok, 'text is not a bandwidth');
[bw, ok] = did2.convert.oridirBandwidth(lo, hi);
verifyEqual(testCase, bw, log2(hi / lo));
verifyFalse(testCase, ok, 'no v1 value, nothing accepted');
end

function testTheWriterWithoutBandwidthConvertsAndInventsNone(testCase)
% NDI-matlab 13c349ab6 (in the locked NDI-matlab main template) and
% NDIcalc-vis-matlab after 3c9b1fd write half_low, half_high and fwhh, no
% bandwidth: the round trip writes none back
if ~schemaDeclaresHalfHeight()
    return;
end
v1 = oridirHalfHeight();
v1.orientation_direction_tuning.vector = rmfield(v1.orientation_direction_tuning.vector, 'bandwidth');
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
iv = halfHeightOf(out, v1.base.id);
verifyFalse(testCase, isfield(iv, 'bandwidth'));
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'oridir without bandwidth', {});
end

function testTheOldOctaveFwhhIsCarried(testCase)
% NDIcalc-vis-matlab d015cbc wrote vector.fwhh = compute_bandwidth(angles,
% mean) (log2(high/low), octaves) and no half points. Its value on this
% mock curve is 5.3219280948873617 (d015cbc +vis/+oridir/+index/
% compute_bandwidth.m and compute_halfwidth.m on the stored direction and
% mean, in MATLAB: tools/scratch.m probe 13, DID-matlab run job
% 143276169181). It cannot become degrees, so the
% document is carried whole as v1 (carry-187), not labelled degrees.
v1 = oridir();
vec = v1.orientation_direction_tuning.vector;
for f = {'half_low', 'half_high', 'fwhh', 'bandwidth'}
    if isfield(vec, f{1}); vec = rmfield(vec, f{1}); end
end
vec.fwhh = 5.3219280948873617;
v1.orientation_direction_tuning.vector = vec;
if ~schemaDeclaresHalfHeight()
    verifyCarried(testCase, v1, 'orientation_direction_tuning.vector.fwhh');
    return;
end
verifyCarried(testCase, v1, '[carry-187] orientation_direction_tuning.vector.fwhh');
out = runRaw(v1);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'old octave fwhh, carried', {});
% the writer's not-found output is Inf: still the octave value, still carried
v1.orientation_direction_tuning.vector.fwhh = Inf;
verifyCarried(testCase, v1, '[carry-187] orientation_direction_tuning.vector.fwhh');
end

% ===================== fixtures =========================================

function f = fixtures()
f = { ...
    'stimulus_tuningcurve, tuning_response', curve(), true; ...
    'stimulus_tuningcurve, converted shape', curveConverted(), false; ...
    'orientation_direction_tuning, oridirtuning', oridir(), false};
end

function m = mock(file)
thisDir = fileparts(mfilename('fullpath'));
m = jsondecode(fileread(fullfile(fileparts(thisDir), 'fixtures', 'ndi_writer_outputs', file)));
end

function d = curve()
% tuning_response.tuning_curve: ndi.document('stimulus_tuningcurve',
% 'stimulus_tuningcurve', tuning_curve) + E.newdocument(), then
% stimulus_response_scalar_id and element_id
m = mock('tuningcurve_calc.mock.1.json');
d = did2.unittest.helpers.ndiDocument('stimulus_tuningcurve', 'Id', m.base.id, ...
    'SessionId', m.base.session_id, 'Datestamp', m.base.datestamp);
d.stimulus_tuningcurve = m.stimulus_tuningcurve;
d = did2.unittest.helpers.setDependency(d, 'stimulus_response_scalar_id', depOf(m, 'stimulus_response_scalar_id'));
d = did2.unittest.helpers.setDependency(d, 'element_id', depOf(m, 'element_id'));
d = jsondecode(jsonencode(d));
end

function d = curveConverted()
% the writer's document without the two fields that carry it (DID-side)
d = curve();
d.stimulus_tuningcurve.stimid = [];
d.stimulus_tuningcurve.stimulus_presentation_number = [];
end

function d = oridir()
% oridirtuning.calculate_oridir_indexes: ndi.document('orientation_direction_tuning',
% 'orientation_direction_tuning', var2struct(...)) + the app's newdocument(),
% then element_id and stimulus_tuningcurve_id
m = mock('oridirtuning_calc.mock.1.json');
d = did2.unittest.helpers.ndiDocument('orientation_direction_tuning', 'Id', m.base.id, ...
    'SessionId', m.base.session_id, 'Datestamp', m.base.datestamp);
d.orientation_direction_tuning = m.orientation_direction_tuning;
d.app = struct('name', 'ndi_app_oridirtuning', 'version', m.app.version, ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', 'os', m.app.os, ...
    'os_version', m.app.os_version, 'interpreter', 'MATLAB', ...
    'interpreter_version', m.app.interpreter_version);
d = did2.unittest.helpers.setDependency(d, 'element_id', depOf(m, 'element_id'));
d = did2.unittest.helpers.setDependency(d, 'stimulus_tuningcurve_id', depOf(m, 'stimulus_tuningcurve_id'));
d = jsondecode(jsonencode(d));
end

function d = oridirHalfHeight()
% the same writer's document with the four `vector` fields NDIcalc-vis-matlab
% 8d95413 writes (+vis/+oridir/+index/oridir_vectorindexes.m: compute_fwhh and
% compute_bandwidth, 'Period' 360, on the stored direction and mean); the
% values are the ones that writer gives this curve
% (oridirtuning_calc.mock.1.halfheight.json, made by tools/scratch.m probe 12)
d = oridir();
m = mock('oridirtuning_calc.mock.1.halfheight.json');
vec = m.orientation_direction_tuning.vector;
for f = {'half_low', 'half_high', 'fwhh', 'bandwidth'}
    d.orientation_direction_tuning.vector.(f{1}) = vec.(f{1});
end
end

function tf = schemaDeclaresHalfHeight()
% [tuning summaries in the value] (Jess Haley, 2026-11-10): in
% tuning_curve.value once did-schema moves it there. schemaDeclares reads the
% cell under the name the schema gives it (`value`, or `tuning_curve` on a
% flat schema)
cls = 'orientation_direction_tuning_calculation';
path = {'interpolated_values', 'full_width_half_height'};
[blockName, inBlock] = did2.unittest.helpers.resultBlockName(cls);
if inBlock
    % [one real class per calculator] (Jess Haley, 2026-12-11)
    path = [{blockName}, path];
elseif did2.unittest.helpers.schemaDeclares('tuning_curve', {'value', 'interpolated_values'})
    cls = 'tuning_curve';
    path = [{'value'}, path];
end
tf = did2.unittest.helpers.schemaDeclares(cls, path);
end

function [iv, leaf] = halfHeightOf(out, id)
% the converted calculation's interpolated_values
iv = struct();
leaf = struct();
for k = 1:numel(out.migrated)
    s = out.migrated{k}.toStruct();
    if strcmp(char(did2.document.idOf(s)), char(id)) && strcmp(char(s.document_class.class_name), ...
            'orientation_direction_tuning_calculation')
        leaf = s;
    end
end
if isempty(fieldnames(leaf))
    return;
end
% on the calculation or in tuning_curve.value ([tuning summaries in the
% value]), one structure or a list's entry as stated
[iv, ~, ~] = did2.unittest.helpers.interpolatedEntries( ...
    did2.unittest.helpers.tuningSummary(leaf, 'interpolated_values'));
end

function v = depOf(m, name)
v = '';
for k = 1:numel(m.depends_on)
    if strcmp(m.depends_on(k).name, name); v = m.depends_on(k).value; end
end
end

% ===================== helpers =========================================

function out = runRaw(v1)
if ~iscell(v1); v1 = {v1}; end
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function verifyCarried(testCase, v1, part)
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
label = sprintf('%s (%s)', v1.document_class.class_name, part);
verifyEmpty(testCase, out.quarantine, label);
verifyTrue(testCase, carried, [label ': not carried as the untouched v1 source']);
verifyTrue(testCase, contains(notes, part), sprintf('%s: the note does not name it: %s', label, notes));
end
