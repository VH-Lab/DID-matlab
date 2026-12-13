function tests = testMeanPlusF1Response
%TESTMEANPLUSF1RESPONSE A v1 'mean+F1' stimulus response is migrated as
%   derived from the mean and F1 responses it is computed from.
%
%   Decided by Jess Haley, 2026-12-01 [mean+F1 is derived from mean and F1]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#437): "a stimulus_response_scalar with
%   response_type 'mean+F1' (NDI-matlab e3fe3025c) is recorded as derived
%   from the mean and F1 responses it is computed from (each trial
%   mean_i*exp(i*theta) + F1_i), not as an independent measured response; no
%   new term."
%
%   THE BUILD (its shape is Proposed (not decided); the decision states the
%   derivation): the same harmonic_component `calculation` as every response,
%   its value with no `harmonic`, and the mean and then the F1 response as
%   `input_id` edges after the presentation and control; no spike-times
%   input; not a user of its parameters document in the freq_response /
%   isspike checks; carried whole as v1 (carry-188) when its mean or F1
%   source is not exactly one response of the batch. The round trip rebuilds
%   response_type 'mean+F1' from the two response inputs.
%
%   THE v1 DOCUMENTS are the writer's: NDI-matlab locked `main` (dd47196)
%   +ndi/+app/+stimulus/tuning_response.m compute_stimulus_response_scalar
%   writes, in one call, the 'mean' response (on a freq_response 0
%   parameters document), the 'F1' response (freq_response 1) and the
%   'mean+F1' response, the last on the F1 response's parameters document,
%   all three with the same element_id, stimulator_id,
%   stimulus_presentation_id, stimulus_control_id and epochs; over NDI's
%   templates (tests/+did2/fixtures/ndi_templates), as
%   testRawV1RoundTripStimulusResponse builds them. The mean and F1 values
%   are that file's writerResponse values; the 'mean+F1' values are what the
%   writer's ndi.app.stimulus.tuning_response.meanPlusF1 (same file, run with
%   its arguments block removed) gives for them, printed with %.17g.
%
%   A TUNING CURVE BUILT FROM IT. Decided by Jess Haley, 2026-12-02 [a tuning
%   curve from mean+F1 names its calculation] (the same document): "a tuning
%   curve built from a mean+F1 response names the mean+F1 calculation as its
%   source (the [mean+F1 is derived from mean and F1] rule), with no bare
%   'mean+F1' label and no new term". THE BUILD: an orientation_direction_tuning
%   of response_type 'mean+F1' writes no response type; after its standard
%   input (the stimulus_tuningcurve) it names the mean+F1 calculation the
%   curve is built from as an input_id; the round trip restates
%   response_type 'mean+F1' from that input and writes no v1 edge for it.
%   One whose curve or mean+F1 response the batch does not show is carried
%   whole as v1 under carry-195 ([a mean+F1 curve with no source in the batch
%   needs mapping], Decided by Jess Haley, 2026-12-03); the edge is direct
%   ([a mean+F1 curve names its calculation directly], 2026-12-03). The
%   same holds for a contrast sensitivity ([contrast sensitivity from mean+F1
%   names its calculation], 2026-12-03), whose writer already names the
%   mean+F1 response as its stimulus_response_scalar_id: that edge is the
%   source, and no response type is written. The curve and the
%   orientation document are testRawV1RoundTripTuningResults' writer fixtures
%   (ndi.app.stimulus.tuning_response and ndi.app.oridirtuning), their edges
%   set to the mean+F1 response and that curve.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== pass 1 =============================================

function testMeanPlusF1ConvertsAsDerivedFromItsSources(testCase)
batch = writerTriple('', false);
out = runRaw(batch);
verifyEmpty(testCase, out.quarantine);
calc = bodyWithId(out, 'resp_mf1');
assertEqual(testCase, classNameOfBody(calc), 'calculation', 'mean+F1 converts');
value = did2.unittest.helpers.valueCell(calc);
verifyFalse(testCase, isfield(value, 'harmonic'), 'mean+F1 is not one harmonic');
verifyEqual(testCase, reshape(double(value.real), 1, []), MEAN_F1_REAL(), 'AbsTol', 0);
verifyEqual(testCase, reshape(double(value.imaginary), 1, []), MEAN_F1_IMAG(), 'AbsTol', 0);
verifyEqual(testCase, edgeIds(calc, 'input_id'), {'pres_1', 'resp_m', 'resp_f1'}, ...
    'the presentation, then the mean and the F1 responses it is computed from');
verifyEqual(testCase, edgeIds(calc, 'method_id'), {'par_1'}, ...
    'the F1 response''s parameters document, as v1 names it');
verifyTrue(testCase, did2.convert.isDerivedResponse(calc));
verifyFalse(testCase, did2.convert.isDerivedResponse(bodyWithId(out, 'resp_f1')));
verifyFalse(testCase, did2.convert.isDerivedResponse(bodyWithId(out, 'resp_m')));
% the round trip rebuilds the v1 response, its type from the two inputs
r = did2.convert.roundtrip.check(batch{3}, migratedWithId(out, 'resp_mf1'));
verifyFalse(testCase, r.carried);
verifyRoundTrip(testCase, r, 'mean+F1, converted', {});
verifyTrue(testCase, any(strcmp(r.matched, 'stimulus_response_scalar.response_type')));
end

function testMeanPlusF1WithoutItsF1IsCarried(testCase)
batch = writerTriple('', false);
batch = batch([1 3]);   % the mean and the mean+F1, no F1
out = runRaw(batch);
verifyEmpty(testCase, out.quarantine);
calc = bodyWithId(out, 'resp_mf1');
verifyEqual(testCase, classNameOfBody(calc), 'stimulus_response_scalar', 'carried whole as v1');
notes = out.summary.migration_notes;
assertTrue(testCase, isfield(notes, 'carried_as_v1'));
txt = jsonencode(notes.carried_as_v1);
verifyTrue(testCase, contains(txt, '[carry-188]'), txt);
r = did2.convert.roundtrip.check(batch{2}, migratedWithId(out, 'resp_mf1'));
verifyTrue(testCase, r.carried);
verifyRoundTrip(testCase, r, 'mean+F1, carried', {});
end

function testTwoMeanSourcesAreNotGuessed(testCase)
batch = writerTriple('', false);
other = batch{1};
other.base.id = 'resp_m2';
batch{end+1} = other;
out = runRaw(batch);
verifyEqual(testCase, classNameOfBody(bodyWithId(out, 'resp_mf1')), ...
    'stimulus_response_scalar', 'two mean sources: carried, not guessed');
end

function testAnotherSpellingIsStillUnreadable(testCase)
% only the writer's exact 'mean+F1' is the derived response
batch = writerTriple('', false);
batch{3}.stimulus_response_scalar.response_type = 'mean+f2';
out = runRaw(batch);
verifyEqual(testCase, classNameOfBody(bodyWithId(out, 'resp_mf1')), ...
    'stimulus_response_scalar');
txt = jsonencode(out.summary.migration_notes.carried_as_v1);
verifyTrue(testCase, contains(txt, '[carry-100] malformed'), txt);
end

% ===================== the response pass ====================================

function testTheParametersPassLeavesTheDerivedResponseOut(testCase)
% isspike 0 (a continuous input: the session anchor gives no spike input).
% The F1 parameters document's users are the F1 response only: its
% freq_response 1 agrees and isspike 0 is rebuilt from it; the mean+F1
% response gets no spike-times input and is counted apart.
batch = writerTriple('', false);
out = runRaw([batch, {writerParameters('par_0', 0, 0), writerParameters('par_1', 1, 0)}]);
verifyEmpty(testCase, out.quarantine);
out = did2.convert.resolveResponseParameters(out, 'Validate', false, 'TargetVersion', 'did_v2');
rep = out.response_parameters_fold;
verifyEqual(testCase, rep.derived_responses_seen, 1);
verifyEqual(testCase, rep.leaves_seen, 2, 'the mean and the F1 response');
verifyEqual(testCase, rep.refused_harmonic_mismatch, 0);
m = bodyWithId(out, 'par_1');
assertEqual(testCase, classNameOfBody(m), 'method');
calc = bodyWithId(out, 'resp_mf1');
verifyEqual(testCase, edgeIds(calc, 'input_id'), {'pres_1', 'resp_m', 'resp_f1'}, ...
    'no spike-times input');
v1 = writerParameters('par_1', 1, 0);
r = did2.convert.roundtrip.check(v1, {m, bodyWithId(out, 'resp_f1'), calc});
verifyRoundTrip(testCase, r, 'F1 parameters with the F1 and mean+F1 responses', {});
for p = {'stimulus_response_scalar_parameters_basic.freq_response', ...
        'stimulus_response_scalar_parameters_basic.isspike'}
    verifyTrue(testCase, any(strcmp(r.matched, p{1})), p{1});
end
end

% ===================== on its epoch ===========================================

function testOnItsEpochTheSourcesAreFoundAfterTheIndexWasReset(testCase)
% The three responses wait for their epoch in pass 1 and are re-run by
% epochMint. The batch passes before it call v1_to_v2 on their own
% sub-batches, which resets did2.convert.tuningBatchIndex; epochMint indexes
% the batch's responses again before the re-run.
sid = '41268b6f5c6a3d4e_00000000000000a1';
batch = [writerTriple('t00003', true), ...
    {sessionBody('sess_doc_1', sid), elementEpochBody('ee_1', sid, 't00003', 'el_unit_1')}];
out = runRaw(batch);
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, classNameOfBody(bodyWithId(out, 'resp_mf1')), ...
    'stimulus_response_scalar', 'premise: handed on, waiting for its epoch');
did2.convert.tuningBatchIndex('reset');   % as an earlier batch pass leaves it
[out, rep] = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
assertGreaterThan(testCase, rep.response_scalar_edges_stamped, 0, 'premise: the epoch is stamped');
calc = bodyWithId(out, 'resp_mf1');
assertEqual(testCase, classNameOfBody(calc), 'calculation', 'mean+F1 converts on its epoch');
verifyEqual(testCase, edgeIds(calc, 'input_id'), ...
    {'pres_1', 'ctl_1', 'resp_m', 'resp_f1'});
end

% ===================== a tuning curve built from it ==========================

function testATuningCurveFromMeanPlusF1NamesItsCalculation(testCase)
batch = [writerTriple('', false), {meanPlusF1Curve('tc_mf1', 'resp_mf1'), ...
    meanPlusF1Oridir('od_mf1', 'tc_mf1')}];
out = runRaw(batch);
verifyEmpty(testCase, out.quarantine);
assertEqual(testCase, classNameOfBody(bodyWithId(out, 'tc_mf1')), 'tuning_curve_calculation', ...
    'premise: the curve converts');
calc = bodyWithId(out, 'od_mf1');
assertEqual(testCase, classNameOfBody(calc), 'orientation_direction_tuning_calculation', ...
    'the orientation document converts');
value = did2.unittest.helpers.valueCell(calc);
verifyFalse(testCase, isfield(value, 'response_type'), 'no response type is written');
verifyFalse(testCase, contains(jsonencode(calc), 'mean+F1'), 'no bare ''mean+F1'' label');
verifyEqual(testCase, edgeIds(calc, 'input_id'), {'tc_mf1', 'resp_mf1'}, ...
    'its tuning curve, then the mean+F1 calculation it names as its source');
r = did2.convert.roundtrip.check(batch{5}, sourceDocs(out, 'od_mf1'));
verifyFalse(testCase, r.carried);
verifyRoundTrip(testCase, r, 'orientation tuning from mean+F1', {});
verifyTrue(testCase, any(strcmp(r.matched, 'orientation_direction_tuning.properties.response_type')), ...
    'the response type is rebuilt');
end

function testATuningCurveFromMeanStillStatesItsResponseType(testCase)
% the same curve built from the mean response: Arithmetic Mean, as before,
% and no extra input
batch = [writerTriple('', false), {meanPlusF1Curve('tc_m', 'resp_m'), ...
    meanPlusF1Oridir('od_m', 'tc_m')}];
batch{5}.orientation_direction_tuning.properties.response_type = 'mean';
out = runRaw(batch);
calc = bodyWithId(out, 'od_m');
assertEqual(testCase, classNameOfBody(calc), 'orientation_direction_tuning_calculation');
verifyEqual(testCase, char(did2.unittest.helpers.valueCell(calc).response_type.node), 'NCIT:C53319');
verifyEqual(testCase, edgeIds(calc, 'input_id'), {'tc_m'});
r = did2.convert.roundtrip.check(batch{5}, sourceDocs(out, 'od_m'));
verifyRoundTrip(testCase, r, 'orientation tuning from mean', {});
end

function testATuningCurveFromMeanPlusF1WithoutItsSourceIsCarried(testCase)
% the curve it names is not in the batch, so the mean+F1 calculation is not
% known: carried whole as v1, not given a bare label
v1 = meanPlusF1Oridir('od_mf1', 'tc_absent');
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
verifyTrue(testCase, carried, 'carried as the untouched v1 source');
verifyTrue(testCase, contains(notes, '[carry-195] orientation_direction_tuning.properties.response_type'), notes);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried);
verifyRoundTrip(testCase, r, 'orientation tuning from mean+F1, carried', {});
% and a curve built from the mean response is not a mean+F1 source
batch = [writerTriple('', false), {meanPlusF1Curve('tc_m', 'resp_m'), ...
    meanPlusF1Oridir('od_mf1', 'tc_m')}];
out = runRaw(batch);
verifyEqual(testCase, classNameOfBody(bodyWithId(out, 'od_mf1')), ...
    'orientation_direction_tuning', 'a mean curve is not a mean+F1 source: carried');
end

function testAContrastSensitivityFromMeanPlusF1NamesItsCalculation(testCase)
batch = [writerTriple('', false), {meanPlusF1Csf('csf_mf1', 'resp_mf1')}];
out = runRaw(batch);
verifyEmpty(testCase, out.quarantine);
calc = bodyWithId(out, 'csf_mf1');
assertEqual(testCase, classNameOfBody(calc), 'contrast_sensitivity_calculation', ...
    'the contrast sensitivity converts');
verifyFalse(testCase, isfield(did2.unittest.helpers.valueCell(calc), 'response_type'), ...
    'no response type is written');
verifyFalse(testCase, contains(jsonencode(calc), 'mean+F1'), 'no bare ''mean+F1'' label');
ins = edgeIds(calc, 'input_id');
verifyEqual(testCase, ins{1}, 'resp_mf1', 'the mean+F1 calculation is its response input');
verifyEqual(testCase, nnz(strcmp(ins, 'resp_mf1')), 1, 'named once, directly');
r = did2.convert.roundtrip.check(batch{4}, sourceDocs(out, 'csf_mf1'));
verifyFalse(testCase, r.carried);
verifyRoundTrip(testCase, r, 'contrast sensitivity from mean+F1', {});
verifyTrue(testCase, any(strcmp(r.matched, 'contrastsensitivity_calc.response_type')), ...
    'the response type is rebuilt');
end

function testAContrastSensitivityFromMeanPlusF1WithoutItsSourceIsCarried(testCase)
% its response is the mean one, or not in the batch: carry-195
for responseId = {'resp_m', 'resp_absent'}
    batch = [writerTriple('', false), {meanPlusF1Csf('csf_mf1', responseId{1})}];
    out = runRaw(batch);
    verifyEmpty(testCase, out.quarantine);
    verifyEqual(testCase, classNameOfBody(bodyWithId(out, 'csf_mf1')), ...
        'contrastsensitivity_calc', [responseId{1} ': carried whole as v1']);
    txt = jsonencode(out.summary.migration_notes.carried_as_v1);
    verifyTrue(testCase, contains(txt, '[carry-195] contrastsensitivity_calc.response_type'), txt);
    r = did2.convert.roundtrip.check(batch{4}, sourceDocs(out, 'csf_mf1'));
    verifyTrue(testCase, r.carried);
    verifyRoundTrip(testCase, r, ['contrast sensitivity from mean+F1, carried, ' responseId{1}], {});
end
end

% ===================== fixtures =============================================

function d = meanPlusF1Csf(id, responseId)
% ndi.calc.vis.contrast_sensitivity's own output (NDIcalc-vis-matlab
% contrastsensitivity_calc.mock.1.json, testRawV1RoundTripTuning), of
% response_type 'mean+F1', its stimulus_response_scalar_id RESPONSEID: the
% writer names the response of the type it states there
d = writerMock('contrastsensitivity_calc.mock.1.json');
d.base.id = id;
d.contrastsensitivity_calc.response_type = 'mean+F1';
for k = 1:numel(d.depends_on)
    if strcmp(d.depends_on(k).name, 'stimulus_response_scalar_id')
        d.depends_on(k).value = responseId;
    end
end
d = jsondecode(jsonencode(d));
end

function d = meanPlusF1Curve(id, responseId)
% tuning_response.tuning_curve (testRawV1RoundTripTuningResults
% curveConverted(): without the stimid and stimulus_presentation_number that
% carry the writer's curve, carry-056, so that the curve converts and the
% orientation document built on it is not carried with it, carry-064), its
% stimulus_response_scalar_id the response it is built from
m = writerMock('tuningcurve_calc.mock.1.json');
d = did2.unittest.helpers.ndiDocument('stimulus_tuningcurve', 'Id', id, ...
    'SessionId', m.base.session_id, 'Datestamp', m.base.datestamp);
d.stimulus_tuningcurve = m.stimulus_tuningcurve;
d.stimulus_tuningcurve.stimid = [];
d.stimulus_tuningcurve.stimulus_presentation_number = [];
d = did2.unittest.helpers.setDependency(d, 'stimulus_response_scalar_id', responseId);
d = did2.unittest.helpers.setDependency(d, 'element_id', 'el_unit_1');
d = jsondecode(jsonencode(d));
end

function d = meanPlusF1Oridir(id, curveId)
% oridirtuning.calculate_oridir_indexes (testRawV1RoundTripTuningResults
% oridir()) on the curve CURVEID, of response_type 'mean+F1'
m = writerMock('oridirtuning_calc.mock.1.json');
d = did2.unittest.helpers.ndiDocument('orientation_direction_tuning', 'Id', id, ...
    'SessionId', m.base.session_id, 'Datestamp', m.base.datestamp);
d.orientation_direction_tuning = m.orientation_direction_tuning;
d.orientation_direction_tuning.properties.response_type = 'mean+F1';
d.app = struct('name', 'ndi_app_oridirtuning', 'version', m.app.version, ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', 'os', m.app.os, ...
    'os_version', m.app.os_version, 'interpreter', 'MATLAB', ...
    'interpreter_version', m.app.interpreter_version);
d = did2.unittest.helpers.setDependency(d, 'element_id', 'el_unit_1');
d = did2.unittest.helpers.setDependency(d, 'stimulus_tuningcurve_id', curveId);
d = jsondecode(jsonencode(d));
end

function m = writerMock(file)
thisDir = fileparts(mfilename('fullpath'));
m = jsondecode(fileread(fullfile(fileparts(thisDir), 'fixtures', 'ndi_writer_outputs', file)));
end

function v = MEAN_F1_REAL()
v = [7.4990744168685373 9.9925785396547298 12.481590534384885 ...
    14.998148833737075 17.487012444395781 19.970544855015817];
end

function v = MEAN_F1_IMAG()
v = [-0.16668723518069917 0.27232246579934893 0.72935311802960656 ...
    0.66662552963860167 1.2265643151488606 1.7669649888473704];
end

function batch = writerTriple(epochString, withControl)
% the three responses one compute_stimulus_response_scalar call writes
m = writerResponse('resp_m', 'mean', 'par_0', epochString, withControl);
f1 = writerResponse('resp_f1', 'F1', 'par_1', epochString, withControl);
mf1 = writerResponse('resp_mf1', 'mean+F1', 'par_1', epochString, withControl);
mf1.stimulus_response_scalar.responses.response_real = MEAN_F1_REAL()';
mf1.stimulus_response_scalar.responses.response_imaginary = MEAN_F1_IMAG()';
mf1.stimulus_response_scalar.responses.control_response_real = repmat(1.5, 6, 1);
mf1.stimulus_response_scalar.responses.control_response_imaginary = zeros(6, 1);
mf1 = jsondecode(jsonencode(mf1));
batch = {m, f1, mf1};
end

function v1 = writerResponse(id, responseType, paramId, epochString, withControl)
% tuning_response.m compute_stimulus_response_scalar: the template merge,
% then set_dependency_value for all five edges, both epoch strings (as
% testRawV1RoundTripStimulusResponse writerResponse, six readings)
nReadings = 6;
tpl = loadTemplate('stimulus_response_scalar');
srTpl = loadTemplate('stimulus_response');
baseTpl = loadTemplate('base');
v1 = struct();
v1.document_class = tpl.document_class;
deps = [reshape(tpl.depends_on, [], 1); reshape(srTpl.depends_on, [], 1)];
[~, ix] = unique({deps.name});   % ndi.document.readblankdefinition
deps = reshape(deps(ix), 1, []);
control = '';
if withControl; control = 'ctl_1'; end
values = struct('element_id', 'el_unit_1', 'stimulator_id', 'el_stim_1', ...
    'stimulus_control_id', control, 'stimulus_presentation_id', 'pres_1', ...
    'stimulus_response_scalar_parameters_id', paramId);
for k = 1:numel(deps)
    deps(k).value = values.(deps(k).name);
end
v1.depends_on = deps;
v1.base = baseTpl.base;
v1.base.id = id;
v1.base.session_id = '41268b6f5c6a3d4e_00000000000000a1';
v1.base.datestamp = '2024-06-01T12:00:00.000Z';
v1.stimulus_response = srTpl.stimulus_response;
v1.stimulus_response.stimulator_epochid = epochString;
v1.stimulus_response.element_epochid = epochString;
v1.stimulus_response_scalar = tpl.stimulus_response_scalar;
v1.stimulus_response_scalar.response_type = responseType;
stimid = repmat(1:3, 1, 2);
r = struct();
r.stimid = stimid;
r.response_real = 2.5 + (1:nReadings) * 1.25;
r.response_imaginary = zeros(1, nReadings);
if ~strcmp(responseType, 'mean')
    r.response_imaginary = -0.5 + (1:nReadings) * 0.25;
end
r.control_response_real = repmat(0.75, 1, nReadings);
r.control_response_imaginary = zeros(1, nReadings);
v1.stimulus_response_scalar.responses = r;
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerParameters(id, freqResponse, isspike)
% tuning_response.m: var2struct of the six knobs
tpl = loadTemplate('stimulus_response_scalar_parameters_basic');
parentTpl = loadTemplate('stimulus_response_scalar_parameters');
baseTpl = loadTemplate('base');
v1 = struct();
v1.document_class = tpl.document_class;
v1.base = baseTpl.base;
v1.base.id = id;
v1.base.session_id = '41268b6f5c6a3d4e_00000000000000a1';
v1.base.datestamp = '2024-06-01T12:00:00.000Z';
v1.stimulus_response_scalar_parameters = parentTpl.stimulus_response_scalar_parameters;
v1.stimulus_response_scalar_parameters_basic = struct( ...
    'temporalfreqfunc', 'ndi.fun.stimulustemporalfrequency', ...
    'freq_response', freqResponse, 'prestimulus_time', [], ...
    'prestimulus_normalization', [], 'isspike', isspike, 'spiketrain_dt', 0.001);
v1 = jsondecode(jsonencode(v1));
end

function v1 = sessionBody(docId, sessionId)
% a did_v1 `session` (+ndi/+session/dir.m), as testEpochMint builds it
v1 = struct();
v1.document_class = struct( ...
    'definition',         '$NDIDOCUMENTPATH/session.json', ...
    'validation',         '$NDISCHEMAPATH/session.json', ...
    'class_name',         'session', ...
    'property_list_name', 'session', ...
    'class_version',      1, ...
    'superclasses',       struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
v1.session = struct('reference', 'ref');
end

function v1 = elementEpochBody(docId, sessionId, epochId, elementId)
% a did_v1 `element_epoch` (+ndi/element.m), as testEpochMint builds it
v1 = struct();
v1.document_class = struct( ...
    'definition',         '$NDIDOCUMENTPATH/element_epoch.json', ...
    'validation',         '$NDISCHEMAPATH/element_epoch_schema.json', ...
    'class_name',         'element_epoch', ...
    'property_list_name', 'element_epoch', ...
    'class_version',      1, ...
    'superclasses',       [ struct('definition', '$NDIDOCUMENTPATH/base.json'), ...
                            struct('definition', '$NDIDOCUMENTPATH/epochid.json')]);
v1.depends_on = struct('name', 'element_id', 'value', elementId);
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
v1.epochid = struct('epochid', epochId);
v1.element_epoch = struct('epoch_clock', 'dev_local_time', 't0_t1', [0, 452.709856]);
end

function tpl = loadTemplate(name)
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', [name '.json']);
tpl = jsondecode(fileread(f));
end

% ===================== helpers ==============================================

function out = runRaw(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function c = migratedWithId(out, id)
c = {};
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), id)
        c{end+1} = out.migrated{k}; %#ok<AGROW>
    end
end
end

function c = sourceDocs(out, sourceId)
% every document the source SOURCEID became (v1_to_v2 source_outputs)
rows = out.source_outputs(strcmp({out.source_outputs.id}, sourceId));
c = {};
for k = 1:numel(out.migrated)
    if ~isempty(rows) && any(strcmp(char(did2.document.idOf(out.migrated{k})), rows(1).output_ids))
        c{end+1} = out.migrated{k}; %#ok<AGROW>
    end
end
end

function b = bodyWithId(out, id)
b = struct();
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), id)
        b = out.migrated{k}.toStruct();
        return;
    end
end
end

function name = classNameOfBody(b)
name = '';
if isfield(b, 'document_class') && isfield(b.document_class, 'class_name')
    name = char(b.document_class.class_name);
end
end

function ids = edgeIds(b, name)
ids = {};
if ~isfield(b, 'depends_on'); return; end
d = b.depends_on;
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    if ~strcmp(char(d{k}.name), name); continue; end
    for key = {'document_id', 'value', 'id'}
        if isfield(d{k}, key{1}) && ~isempty(d{k}.(key{1}))
            ids{end+1} = char(d{k}.(key{1})); %#ok<AGROW>
            break;
        end
    end
end
end

function verifyRoundTrip(testCase, r, label, expectedLost)
verifyGreaterThan(testCase, r.fields_inspected, 0, [label ': inspected nothing']);
% [a response reaches its stimulator through its presentation]: a fixture
% response whose presentation the batch does not hold loses its v1
% stimulator_id on a schema with no calculation instrument_id
expectedLost = [reshape(expectedLost, 1, []), ...
    did2.unittest.helpers.stimulatorLostWithoutPresentation(r, 'el_stim_1')];
lost = reshape(sort({r.lost.path}), 1, []);
verifyEqual(testCase, lost, reshape(sort(expectedLost), 1, []), ...
    sprintf('%s: lost paths are not the listed findings', label));
verifyEmpty(testCase, r.invented, sprintf('%s: invented: %s', label, strjoin(r.invented, ', ')));
verifyEmpty(testCase, r.unplaced, sprintf('%s: unplaced: %s', label, strjoin(r.unplaced, '; ')));
end
