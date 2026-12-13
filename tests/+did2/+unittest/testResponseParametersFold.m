function tests = testResponseParametersFold
%TESTRESPONSEPARAMETERSFOLD The resolver half of the stimulus-response fold (#61).
%
%   Exercises `did2.convert.resolveResponseParameters`, which performs the line
%   of the signed model that a single-document migrator cannot
%   (V_eta_stimulus_response_model_plan.md, TEAM-SIGN-OFF [stimulus response],
%   jess@walthamdatascience.com / 2026-08-08):
%
%       stimulus_response_scalar_parameters_basic  FOLD -> method_parameters
%                                                  (inline); id dropped
%
%   and that plan's BUILD section: *"One migrator plus one resolver pass."* The
%   migrator half is +migrators_j/stimulus_response_scalar.m and is covered by
%   testMigratorsJStimulusResponse.m / ...GroundTruth.m / testStimulusResponseEpochGuard.m.
%
%   ***** UNVERIFIED: THESE TESTS HAVE NEVER BEEN EXECUTED. *****
%   Written 2026-08-11 in a container with NO MATLAB. Nothing here has been run;
%   test-migrators-quick.yml is the first thing with an opinion. This project's
%   own record says a test written from the same premise as the code cannot
%   catch the code, so treat the first CI run as the first real evidence.
%
%   ---------------------------------------------------------------------
%   EVERY FIXTURE IS BUILT FROM THE WRITER
%   ---------------------------------------------------------------------
%   The two v1 shapes below are the ones NDI-matlab
%   `+ndi/+app/+stimulus/tuning_response.m` constructs on origin/main -- the five
%   depends_on set unconditionally at :323-328, the `responses` sub-struct at
%   :309-313, `response_type` derived from `freq_response` at :262-266, the
%   `stimulus_response` block at :317-318, and the six parameter fields at
%   :172-177 / :276-281. They are deliberately the SAME shapes
%   testMigratorsJStimulusResponse.m uses, restated here rather than shared,
%   because that file is a sibling with its own owner and a shared fixture is a
%   shared premise.
%
%   THE `epoch_id` STAMP IS THE ONE FABRICATION, and it is loud at every call
%   site. No did_v1 document carries that edge; `did2.convert.epochMint` writes
%   it (epochMint.m:409) and `+migrators_j/private/jEpochDocId.m` reads it.
%   Without it, +migrators_j/stimulus_response_scalar.m's guard 4 SUPPRESSES the
%   fold and pass 1 emits no leaf at all -- which is the live branch on every
%   real document today, and is pinned by its own test below rather than left as
%   an assumption.
%
%   Run with:  results = runtests('did2.unittest.testResponseParametersFold');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% RE-ARMED 2026-10-21. These tests were filtered while did-schema #88's
% `calculation` required operating_system_id, which no v1 document records.
% Decided by Jess Haley, 2026-10-21 [calculation-os-optional]: "A calculation's
% `operating_system_id` is optional: required when the operating system is
% known, absent when the source never recorded it." So that reason is gone and
% the tests run unconditionally; a failure here is a migrator gap to report,
% not a reason to filter.
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== fixtures (from the WRITER) ==========================

function v1 = responseFixture(responseType)
%RESPONSEFIXTURE writerResponseFixture with its `stimulus_control_id` edge
%   PRESENT BUT EMPTY (the template blank). Its `stimulator_epochid` is the
%   writer's, equal to its `element_epochid`: rebuilt from it, so not carried
%   (Decided by Jess Haley, 2026-10-27 [response links: epoch rebuilt, control
%   as input]; until then a stated stimulator epoch carried the response and
%   this fixture emptied it). The control edge, an input since that decision,
%   is emptied so the tests of the fold see the presentation as the one input.
v1 = writerResponseFixture(responseType);
v1.depends_on(strcmp({v1.depends_on.name}, 'stimulus_control_id')).value = '';
end

function v1 = writerResponseFixture(responseType)
%RESPONSEFIXTURE A did_v1 stimulus_response_scalar as tuning_response.m builds it.
v1 = struct();
v1.document_class = struct('class_name', 'stimulus_response_scalar', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'stimulus_response', 'class_version', '1.0.0')]);
v1.depends_on = struct( ...
    'name',  {'stimulus_response_scalar_parameters_id', 'element_id', ...
              'stimulus_presentation_id', 'stimulus_control_id', 'stimulator_id'}, ...
    'value', {'param_77c19b', 'elem_9c027e', 'pres_b671ff', 'ctrl_20e84c', 'stim_5daa03'});
v1.base = struct('id', 'resp_412fa1', 'session_id', 'sess_0001', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.stimulus_response = struct('stimulator_epochid', 't00003', ...
    'element_epochid', 't00003');
v1.stimulus_response_scalar = struct('response_type', responseType, ...
    'responses', struct( ...
        'stimid',                     [1 2 3 1 2 3], ...
        'response_real',              [2.10 5.44 1.02 2.31 5.61 0.94], ...
        'response_imaginary',         [0.31 -1.20 0.08 0.29 -1.11 0.05], ...
        'control_response_real',      [0.42 0.42 0.42 0.39 0.39 0.39], ...
        'control_response_imaginary', [0.01 0.01 0.01 0.02 0.02 0.02]));
end

function v1 = withEpochEdge(v1)
%WITHEPOCHEDGE Stamp the `epoch_id` edge that opens the migrator's guard 4.
%   The only fabrication in this file. See the header.
v1.depends_on(end+1) = struct('name', 'epoch_id', 'value', 'epochdoc_5f21b0');
end

function v1 = parametersFixture(freqResponse)
%PARAMETERSFIXTURE A did_v1 stimulus_response_scalar_parameters_basic (:276-281)
%   with the in-function defaults at :172-177. Its id is the one the response
%   fixture's parameters edge points at, so a batch of the two is self-consistent.
%
%   FREQRESPONSE is a parameter rather than a constant so the harmonic-agreement
%   test can make the two documents DISAGREE without editing anything else -- the
%   disagreement is the whole subject of that test, and hiding it inside a
%   hand-edited copy of this function would make it invisible.
if nargin < 1; freqResponse = 1; end
v1 = struct();
v1.document_class = struct('class_name', 'stimulus_response_scalar_parameters_basic', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'stimulus_response_scalar_parameters', ...
                             'class_version', '1.0.0')]);
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', 'param_77c19b', 'session_id', 'sess_0001', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.stimulus_response_scalar_parameters_basic = struct( ...
    'temporalfreqfunc', 'ndi.fun.stimulustemporalfrequency', ...
    'freq_response', freqResponse, ...
    'prestimulus_time', [], ...
    'prestimulus_normalization', [], ...
    'isspike', 1, ...
    'spiketrain_dt', 0.001);
end

% ===================== the fold ============================================

function testTheFiveRunKnobsLandInlineOnTheLeaf(testCase)
% INVERTED 2026-10-21 (Decided by Jess Haley, 2026-10-21, "b"): the knobs no
% longer land INLINE on the response. The parameters document becomes ONE
% standalone `method` document, its id PRESERVED, holding the term (the app)
% and the knobs as #88 entries ({variable, <one value form>}); the response is
% untouched. INVERTED AGAIN 2026-10-21 (Decided by Jess Haley, [empty response
% settings] "c"): the two writer-empty knobs take the meaning NDI defines for
% `[]` -- `prestimulus_normalization` [] is "no normalization", written 0;
% `prestimulus_time` [] is no baseline period, left out -- counted in
% `knobs_empty_ndi_defined`, never NaN.
[out, leaf, rep] = foldPair(testCase, 'F1');
verifyFalse(testCase, isfield(did2.document.blockOf(leaf, 'interaction'), 'method'));
m = bodyOfClass(testCase, out, 'method');
verifyEqual(testCase, did2.document.idOf(m), 'param_77c19b');
% INVERTED 2026-10-30: [data analysis is the general method] (Jess Haley, did-schema
% V_eta_go_forward_class_audit.md, G29): the method term of a calculation that
% is not a fit is EDAM:operation_2945 "Data analysis"; the calculator is the software.
verifyEqual(testCase, char(did2.document.blockOf(m, 'method').term.node), 'EDAM:operation_2945');
p = did2.document.blockOf(m, 'method').parameters;
% INVERTED 2026-11-03 ([fixed writer values not written], Decided by Jess
% Haley): `temporalfreqfunc` 'ndi.fun.stimulustemporalfrequency' and an empty
% `prestimulus_normalization` are the writer's fixed defaults and are not
% written (the round trip writes them back); `spiketrain_dt` is EMPTY:0000308
% "bin width" (2026-11-03, Jess Haley: "Ok on those other 2 from the first batch").
verifyEmpty(testCase, knob(p, 'temporalfreqfunc'));
% INVERTED 2026-11-12 ([response computed from the spike times] (2), Jess
% Haley): `isspike` is not written; the round trip rebuilds it from the
% response's spike-times input (runFold puts the unit's spike train in the
% batch, as resolveEpochProbemap makes it)
verifyEmpty(testCase, knob(p, 'isspike'));
verifyEqual(testCase, rep.isspike_rebuilt_from_inputs, 1);
verifyEqual(testCase, knob(p, 'bin width').numeric, 0.001, 'AbsTol', 1e-12);
% the source's number, as a number ([numeric shape details] (1), Jess Haley,
% 2026-11-17; the old shape spelled it '0.001')
verifyEqual(testCase, knob(p, 'bin width').source_numeric, 0.001);
verifyEmpty(testCase, knob(p, 'prestimulus time'));
verifyEmpty(testCase, knob(p, 'prestimulus normalization'));
verifyEqual(testCase, numel(p), 1);
verifyEqual(testCase, rep.fields_copied, 1);
verifyEqual(testCase, rep.knobs_empty_ndi_defined, 3);
verifyEqual(testCase, rep.knobs_empty_not_stated, 0);
verifyEqual(testCase, rep.methods_minted, 1);
end

function testAnEmptyNormalizationIsNotWritten(testCase)
% INVERTED 2026-11-03 (was testAnEmptyNormalizationIsWrittenAsNoNormalization,
% "c" case 1: [] -> 0). [fixed writer values not written] (Decided by Jess
% Haley, 2026-11-03): the writer's empty `prestimulus_normalization` is not
% written; the round trip writes [] back. Counted as given its defined meaning.
[out, ~, rep] = foldPair(testCase, 'F1');
verifyEmpty(testCase, knob(did2.document.blockOf(bodyOfClass(testCase, out, 'method'), 'method').parameters, ...
    'prestimulus normalization'));
verifyGreaterThanOrEqual(testCase, rep.knobs_empty_ndi_defined, 1);
end

function testATemporalFrequencyFunctionThatDiffersIsKept(testCase)
% [fixed writer values not written]: only the writer's fixed default is left
% out; any other value is the source's own and is written.
p = parametersFixture();
p.stimulus_response_scalar_parameters_basic.temporalfreqfunc = 'my.own.function';
[out, ~] = runFold(testCase, {withEpochEdge(responseFixture('F1')), p});
params = did2.document.blockOf(bodyOfClass(testCase, out, 'method'), 'method').parameters;
verifyEqual(testCase, knob(params, 'temporalfreqfunc').text, 'my.own.function');
end

function testAnEmptyPrestimulusTimeIsLeftOut(testCase)
% "c", case 2: prestimulus_time [] means no baseline period, so no entry is
% written -- and it is COUNTED as given its defined meaning, not as lost.
[out, ~, rep] = foldPair(testCase, 'F1');
verifyEmpty(testCase, knob(did2.document.blockOf(bodyOfClass(testCase, out, 'method'), 'method').parameters, ...
    'prestimulus time'));
verifyEqual(testCase, rep.knobs_empty_ndi_defined, 3);
verifyEqual(testCase, rep.knobs_empty_not_stated, 0);
end

function testSetPrestimulusValuesAreCarriedAsGiven(testCase)
% The other side of "c": a non-empty value is the source's own, carried as is.
p = parametersFixture();
p.stimulus_response_scalar_parameters_basic.prestimulus_time = 0.5;
p.stimulus_response_scalar_parameters_basic.prestimulus_normalization = 2;
[out, rep] = runFold(testCase, {withEpochEdge(responseFixture('F1')), p});
params = did2.document.blockOf(bodyOfClass(testCase, out, 'method'), 'method').parameters;
verifyEqual(testCase, knob(params, 'prestimulus time').numeric, 0.5);
verifyEqual(testCase, knob(params, 'prestimulus normalization').numeric, 2);
verifyEqual(testCase, rep.knobs_empty_ndi_defined, 1, 'the default temporalfreqfunc');
end

function testAnyOtherEmptyKnobIsCountedNotStated(testCase)
% An empty knob NDI gives no meaning for (here spiketrain_dt []) has no value
% to write: it is left out and COUNTED in knobs_empty_not_stated. Since
% [response computed from the spike times] (Jess Haley, 2026-11-12) isspike is
% not written either, so this method states no parameter at all (allowed:
% method.parameters may be empty) and is still minted.
p = parametersFixture();
p.stimulus_response_scalar_parameters_basic.spiketrain_dt = [];
[out, rep] = runFold(testCase, {withEpochEdge(responseFixture('F1')), p});
verifyEqual(testCase, rep.methods_minted, 1);
m = bodyOfClass(testCase, out, 'method');
% no parameter stated: the builder writes no `parameters` (its blank is [])
verifyTrue(testCase, ~isfield(did2.document.blockOf(m, 'method'), 'parameters') || isempty(did2.document.blockOf(m, 'method').parameters));
verifyEqual(testCase, rep.knobs_empty_not_stated, 1);
verifyEqual(testCase, rep.knobs_empty_ndi_defined, 3);
end

function testTheEdgeIsDroppedBecauseTheSchemaSaysNeverBoth(testCase)
% INVERTED 2026-10-21 (Jess Haley, "b"): the edge is KEPT -- the response points
% at the shared `method` document by `method_id` and carries no inline method
% (never both). Both halves asserted, and the edge must RESOLVE to a `method`
% in the batch, or keeping it would be keeping a dangling pointer.
[out, leaf] = foldPair(testCase, 'F1');
verifyEqual(testCase, depValue(leaf, 'method_id'), 'param_77c19b');
verifyFalse(testCase, isfield(did2.document.blockOf(leaf, 'interaction'), 'method'));
verifyEqual(testCase, did2.document.idOf(bodyOfClass(testCase, out, 'method')), ...
    depValue(leaf, 'method_id'));
end

function testFreqResponseIsNotCopiedBecauseTheHarmonicAlreadyHasIt(testCase)
% One fact, one place. `freq_response` IS the harmonic number and the migrator
% has already put it on `harmonic_component.value.harmonic` (via `response_type`,
% which the writer derives from it two lines earlier). Copying it here as well is
% the drift surface the plan's own OPEN 3 records.
[out, leaf] = foldPair(testCase, 'F1');
verifyEmpty(testCase, knob(did2.document.blockOf(bodyOfClass(testCase, out, 'method'), 'method').parameters, ...
    'freq response'));
% ...and the fact itself is NOT lost -- it is on the composite.
verifyEqual(testCase, did2.unittest.helpers.valueCell(leaf).harmonic, 1);
end

function testTheOtherFourEdgesAreUntouched(testCase)
% This pass removes exactly ONE edge. The four the migrator RECOVERED --
% instrument_id (the stimulator, T7) and the input (the presentation; this
% fixture's control edge is empty), plus subject_id -- must survive it, or the
% resolver has undone the repair the migrator exists for. UPDATED 2026-11-12
% ([response computed from the spike times], Jess Haley): the pass ADDS one
% input, the unit's spike times for the response's epoch.
[~, leaf] = foldPair(testCase, 'F1');
verifyEqual(testCase, depValue(leaf, 'entity_id'),      'elem_9c027e');
% the stimulator: the response's own instrument_id where the schema declares
% one on a calculation; else none, the presentation keeps it ([a response
% reaches its stimulator through its presentation], [no rig edges on
% calculations], Jess Haley, 2026-12-11)
if did2.convert.declaresEdge('calculation', 'instrument_id')
    verifyEqual(testCase, depValue(leaf, 'instrument_id'), 'stim_5daa03');
else
    verifyEmpty(testCase, depValue(leaf, 'instrument_id'));
end
verifyEqual(testCase, inputSet(leaf), sort({'pres_b671ff', SPIKES_ID()}));
verifyNotEmpty(testCase, depValue(leaf, 'time_reference_id'));
end

function testTheUnreferencedParametersDocumentIsDeleted(testCase)
% INVERTED 2026-10-21 (Jess Haley, "b"): the parameters document is CONVERTED IN
% PLACE -- one `method` document with the same id -- never deleted, so every
% edge naming it still resolves. The edge-walk is still measured: the response
% still points at it.
[out, ~, rep] = foldPair(testCase, 'F1');
verifyFalse(testCase, anyClass(out, 'stimulus_response_scalar_parameters_basic'));
verifyTrue(testCase, anyClass(out, 'method'));
verifyEqual(testCase, rep.parameters_documents_seen, 1);
verifyEqual(testCase, rep.parameters_documents_referenced_after, 1);
verifyEqual(testCase, rep.parameters_documents_unreferenced_after, 0);
verifyEqual(testCase, rep.parameters_documents_deleted, 0);
end

function testTheUnreferencedCountIsMeasuredNotInferred(testCase)
% A SECOND referrer -- an unfolded v1 response naming the same parameters
% document. Under "b" (Jess Haley, 2026-10-21) the document is SHARED: it
% becomes one `method` document, the same id, and BOTH referrers still resolve
% to it. Measured by walking the graph, not inferred.
extra = otherReferrerFixture('param_77c19b');
[out, rep] = runFold(testCase, ...
    {withEpochEdge(responseFixture('F1')), parametersFixture(), extra});
verifyEqual(testCase, rep.methods_minted, 1);
verifyEqual(testCase, rep.parameters_documents_referenced_after, 1);
verifyEqual(testCase, rep.parameters_documents_unreferenced_after, 0);
verifyEqual(testCase, rep.parameters_documents_deleted, 0);
m = bodyOfClass(testCase, out, 'method');
src = bodyOfClass(testCase, out, 'stimulus_response_scalar');
verifyEqual(testCase, depValue(src, 'stimulus_response_scalar_parameters_id'), did2.document.idOf(m));
end

% ===================== [response computed from the spike times] ============
% Jess Haley, 2026-11-12: (1) a migrated response also lists, as an input, the
% spike-times observation of its unit for the matching epoch; one with no
% matching observation is listed in the migration report, not guessed. (2)
% v1 `isspike` is not written as a method parameter: the round trip rebuilds
% it from the input (1 for spike times, 0 for a continuous input); a source
% whose isspike disagrees with its input carries as v1.

function testTheResponseListsItsUnitsSpikeTimesForItsEpoch(testCase)
% the match: same unit, same epoch. Two that do not match are in the batch
% too: the same unit on another epoch, another unit on the same epoch.
[out, rep] = runFold(testCase, ...
    {withEpochEdge(responseFixture('F1')), parametersFixture()}, ...
    {{'elem_9c027e', 'epochdoc_5f21b0', SPIKES_ID()}, ...
     {'elem_9c027e', 'epochdoc_other1', 'spikes_other_epoch'}, ...
     {'elem_other99', 'epochdoc_5f21b0', 'spikes_other_unit'}});
leaf = findHarmonicCalc(testCase, out).toStruct();
verifyEqual(testCase, inputSet(leaf), sort({'pres_b671ff', SPIKES_ID()}));
verifyEqual(testCase, rep.spike_observations_seen, 3);
verifyEqual(testCase, rep.spike_input_linked, 1);
verifyEqual(testCase, rep.spike_input_not_found, 0);
verifyEqual(testCase, rep.spike_input_ambiguous, 0);
% a second run finds the input already there and adds nothing
[out2, rep2] = did2.convert.resolveResponseParameters(out, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep2.spike_input_already_linked, 1);
verifyEqual(testCase, rep2.spike_input_linked, 0);
verifyEqual(testCase, inputSet(findHarmonicCalc(testCase, out2).toStruct()), ...
    sort({'pres_b671ff', SPIKES_ID()}));
end

function testAResponseWithNoSpikeTimesIsListedInTheMigrationReport(testCase)
% no spike train of the unit on its epoch (here: only the same unit on another
% epoch): no input is guessed; the response is a named, counted entry of the
% run's migration report (`inputs_not_found`); its parameters (isspike 1)
% disagree with its inputs, so they stay v1
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
[out, rep] = runFold(testCase, ...
    {withEpochEdge(responseFixture('F1')), parametersFixture()}, ...
    {{'elem_9c027e', 'epochdoc_other1', 'spikes_other_epoch'}});
leaf = findHarmonicCalc(testCase, out).toStruct();
verifyEqual(testCase, inputSet(leaf), {'pres_b671ff'});
verifyEqual(testCase, rep.spike_input_not_found, 1);
verifyEqual(testCase, rep.spike_input_linked, 0);
r = did2.convert.migrationReport('collect', out.migrated);
verifyEqual(testCase, r.counts.inputs_not_found, 1);
assertEqual(testCase, numel(r.inputs_not_found), 1);
verifyEqual(testCase, r.inputs_not_found(1).document_id, 'resp_412fa1');
verifyEqual(testCase, r.inputs_not_found(1).class, 'calculation');
verifyEqual(testCase, r.inputs_not_found(1).input, 'spike times');
verifyTrue(testCase, contains(r.inputs_not_found(1).reason, 'epochdoc_5f21b0'), ...
    r.inputs_not_found(1).reason);
% isspike 1 beside no spike-times input: the parameters document stays v1
verifyEqual(testCase, rep.refused_isspike_disagrees, 1);
verifyEqual(testCase, rep.methods_minted, 0);
verifyTrue(testCase, anyClass(out, 'stimulus_response_scalar_parameters_basic'));
verifyEqual(testCase, depValue(leaf, 'method_id'), 'param_77c19b');
end

function testASpikeTimeRecordingAboutAnAnimalIsNotTheResponsesInput(testCase)
% [spike times share one variable, the subject decides] (Jess Haley,
% 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md): the
% same observation as the matching unit's train -- variable GO:0001508,
% value kind time, on the response's epoch, about the response's entity --
% but that entity is an organism, so it is a probe's spike-time recording,
% not a unit's train: not counted, not linked, the response listed. The
% control is testTheResponseListsItsUnitsSpikeTimesForItsEpoch (about a
% cell); testAMultiUnitsSpikeTimesAreTheResponsesInput (about a Group).
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
out = did2.convert.v1_to_v2({withEpochEdge(responseFixture('F1')), parametersFixture()}, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, 'pass 1 quarantined a fixture');
out = withSpikeTrain(out, 'elem_9c027e', 'epochdoc_5f21b0', SPIKES_ID(), 'organism');
[out, rep] = did2.convert.resolveResponseParameters(out, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep.spike_observations_seen, 0);
verifyEqual(testCase, rep.spike_input_linked, 0);
verifyEqual(testCase, rep.spike_input_not_found, 1);
verifyEqual(testCase, inputSet(findHarmonicCalc(testCase, out).toStruct()), {'pres_b671ff'});
end

function testAMultiUnitsSpikeTimesAreTheResponsesInput(testCase)
% a sorted multi-unit is a Group ([sorter labels map]): its train is a
% unit's, linked as a cell's is
out = did2.convert.v1_to_v2({withEpochEdge(responseFixture('F1')), parametersFixture()}, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, 'pass 1 quarantined a fixture');
out = withSpikeTrain(out, 'elem_9c027e', 'epochdoc_5f21b0', SPIKES_ID(), 'Group');
[out, rep] = did2.convert.resolveResponseParameters(out, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep.spike_observations_seen, 1);
verifyEqual(testCase, rep.spike_input_linked, 1);
verifyEqual(testCase, inputSet(findHarmonicCalc(testCase, out).toStruct()), ...
    sort({'pres_b671ff', SPIKES_ID()}));
end

function testTwoMatchingSpikeTrainsAreNotGuessed(testCase)
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
[out, rep] = runFold(testCase, ...
    {withEpochEdge(responseFixture('F1')), parametersFixture()}, ...
    {{'elem_9c027e', 'epochdoc_5f21b0', 'spikes_a'}, ...
     {'elem_9c027e', 'epochdoc_5f21b0', 'spikes_b'}});
verifyEqual(testCase, inputSet(findHarmonicCalc(testCase, out).toStruct()), {'pres_b671ff'});
verifyEqual(testCase, rep.spike_input_ambiguous, 1);
r = did2.convert.migrationReport('collect', out.migrated);
assertEqual(testCase, numel(r.inputs_not_found), 1);
verifyTrue(testCase, contains(r.inputs_not_found(1).reason, 'not guessed'), ...
    r.inputs_not_found(1).reason);
end

function testAResponseOnTheSessionAnchorHasNoSpikeInput(testCase)
% no epoch string: the anchor is the session, so no epoch's spike times match;
% listed, and a parameters document with isspike 0 (a continuous input)
% agrees: it becomes the method, with no isspike written
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
v1 = responseFixture('F1');
v1.stimulus_response.element_epochid = '';
v1.stimulus_response.stimulator_epochid = '';
p = parametersFixture();
p.stimulus_response_scalar_parameters_basic.isspike = 0;
[out, rep] = runFold(testCase, {v1, p});
verifyEqual(testCase, rep.spike_input_not_found, 1);
verifyEqual(testCase, rep.methods_minted, 1);
verifyEqual(testCase, rep.isspike_rebuilt_from_inputs, 1);
verifyEmpty(testCase, knob(did2.document.blockOf(bodyOfClass(testCase, out, 'method'), 'method').parameters, 'isspike'));
r = did2.convert.migrationReport('collect', out.migrated);
verifyEqual(testCase, r.counts.inputs_not_found, 1);
end

function testIsspikeZeroBesideASpikeTimesInputStaysV1(testCase)
% a source whose isspike disagrees with its input carries as v1: isspike 0,
% but the response is computed from its unit's spike times
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
p = parametersFixture();
p.stimulus_response_scalar_parameters_basic.isspike = 0;
[out, rep] = runFold(testCase, {withEpochEdge(responseFixture('F1')), p});
verifyEqual(testCase, rep.spike_input_linked, 1);
verifyEqual(testCase, rep.refused_isspike_disagrees, 1);
verifyEqual(testCase, rep.methods_minted, 0);
src = bodyOfClass(testCase, out, 'stimulus_response_scalar_parameters_basic');
verifyEqual(testCase, src.stimulus_response_scalar_parameters_basic.isspike, 0);
r = did2.convert.migrationReport('collect', out.migrated);
hit = strcmp({r.carried_as_v1.document_id}, 'param_77c19b');
assertEqual(testCase, nnz(hit), 1);
verifyTrue(testCase, contains(r.carried_as_v1(hit).reason, 'isspike 0'), ...
    r.carried_as_v1(hit).reason);
end

function testASharedMethodKeepsItsIdAndIsspikeSplitsNothing(testCase)
% two responses share one parameters document (the writer's dedup): one method,
% the parameters document's id, named by both. Two parameters documents that
% differ only in isspike stay two methods, each its own id, although their
% written parameters are now the same: the id is preserved, never derived from
% the content, so no response's method_id changes.
r1 = withEpochEdge(responseFixture('F1'));
r2 = withEpochEdge(responseFixture('F1'));
r2.base.id = 'resp_second42';
r3 = responseFixture('F1');
r3.base.id = 'resp_third77';
r3.stimulus_response.element_epochid = '';
r3.stimulus_response.stimulator_epochid = '';
r3.depends_on(1).value = 'param_cont01';
p0 = parametersFixture();
p0.base.id = 'param_cont01';
p0.stimulus_response_scalar_parameters_basic.isspike = 0;
[out, rep] = runFold(testCase, {r1, r2, parametersFixture(), r3, p0});
verifyEqual(testCase, rep.methods_minted, 2);
verifyEqual(testCase, rep.isspike_rebuilt_from_inputs, 2);
verifyEqual(testCase, rep.spike_input_linked, 2);
methods = {};
for k = 1:numel(out.migrated)
    b = out.migrated{k}.toStruct();
    if strcmp(b.document_class.class_name, 'method')
        methods{end+1} = b; %#ok<AGROW>
    end
end
assertEqual(testCase, numel(methods), 2);
verifyEqual(testCase, sort(cellfun(@(m) did2.document.idOf(m), methods, 'UniformOutput', false)), ...
    sort({'param_77c19b', 'param_cont01'}));
verifyEqual(testCase, did2.document.blockOf(methods{1}, 'method').parameters, did2.document.blockOf(methods{2}, 'method').parameters, ...
    'the same written parameters');
uses = {};
for k = 1:numel(out.migrated)
    b = out.migrated{k}.toStruct();
    if isHarmonicCalc(out.migrated{k})
        uses(end+1, :) = {did2.document.idOf(b), depValue(b, 'method_id')}; %#ok<AGROW>
    end
end
uses = sortrows(uses, 1);
verifyEqual(testCase, uses, {'resp_412fa1', 'param_77c19b'; ...
    'resp_second42', 'param_77c19b'; 'resp_third77', 'param_cont01'});
% the same batch twice gives the same documents (ids deterministic)
[again, ~] = runFold(testCase, {r1, r2, parametersFixture(), r3, p0});
ids1 = sort(cellfun(@(d) char(did2.document.idOf(d)), out.migrated, 'UniformOutput', false));
ids2 = sort(cellfun(@(d) char(did2.document.idOf(d)), again.migrated, 'UniformOutput', false));
verifyEqual(testCase, ids2, ids1);
end

% ===================== what it refuses =====================================

function testAParametersDocumentOutsideTheBatchIsRefusedNotGuessed(testCase)
% The leaf alone: its `method_parameters_id` names a document not in the batch.
% Refusing keeps the edge -- which still resolves in a full migration -- rather
% than dropping it and losing the reference to values this pass never read.
[out, rep] = runFold(testCase, {withEpochEdge(responseFixture('F1'))});
verifyEqual(testCase, rep.leaves_seen, 1);
verifyEqual(testCase, rep.leaves_with_edge, 1);
verifyEqual(testCase, rep.refused_not_in_batch, 1);
verifyEqual(testCase, rep.refused_total, 1);
verifyEqual(testCase, rep.methods_minted, 0);
leaf = findHarmonicCalc(testCase, out).toStruct();
verifyEqual(testCase, depValue(leaf, 'method_id'), 'param_77c19b');
verifyFalse(testCase, isfield(did2.document.blockOf(leaf, 'interaction'), 'method'));
end

function testADisagreeingHarmonicIsRefusedRatherThanReconciled(testCase)
% `response_type` is a TOTAL FUNCTION of `freq_response` at the writer
% (tuning_response.m:262-266), so 'F1' beside freq_response == 2 cannot happen in
% data the writer produced. If it does, the identity this whole fold rests on has
% broken and neither value is trustworthy -- so the pass stops instead of picking
% one. The leaf keeps its edge and its empty inline field.
[out, rep] = runFold(testCase, ...
    {withEpochEdge(responseFixture('F1')), parametersFixture(2)});
verifyEqual(testCase, rep.harmonic_checked, 1);
verifyEqual(testCase, rep.refused_harmonic_mismatch, 1);
verifyEqual(testCase, rep.refused_total, 1);
verifyEqual(testCase, rep.methods_minted, 0);
leaf = findHarmonicCalc(testCase, out).toStruct();
verifyEqual(testCase, depValue(leaf, 'method_id'), 'param_77c19b');
verifyFalse(testCase, isfield(did2.document.blockOf(leaf, 'interaction'), 'method'));
end

function testAnAgreeingHarmonicIsCountedAsCheckedNotMerelyNotRefused(testCase)
% "0 mismatches" is only evidence once something says the comparison HAPPENED.
% This is Operating Rule 5 applied to a predicate: `harmonic_checked` and
% `harmonic_uncheckable` are separate counters precisely so a fold that never
% looked cannot read as a fold that looked and agreed.
[~, ~, rep] = foldPair(testCase, 'F1');
verifyEqual(testCase, rep.harmonic_checked, 1);
verifyEqual(testCase, rep.harmonic_uncheckable, 0);
verifyEqual(testCase, rep.refused_harmonic_mismatch, 0);
end

function testAParametersDocumentWithNoKnobsIsRefused(testCase)
% Inlining an empty struct records nothing WHILE removing the edge that still
% points at wherever the values are. Strictly worse than leaving it alone.
p = parametersFixture();
p.stimulus_response_scalar_parameters_basic = struct('freq_response', 1);
[out, rep] = runFold(testCase, {withEpochEdge(responseFixture('F1')), p});
verifyEqual(testCase, rep.refused_no_fields, 1);
verifyEqual(testCase, rep.methods_minted, 0);
leaf = findHarmonicCalc(testCase, out).toStruct();
verifyEqual(testCase, depValue(leaf, 'method_id'), 'param_77c19b');
end

function testAnEdgePointingAtTheWrongClassIsRefused(testCase)
% `must_refer_to_document_class` is DECLARATIVE and existence-only, so nothing
% else in the pipeline would notice. This pass reads the referenced document's
% fields, so it checks the class itself rather than trusting the edge name.
% The referent here is a v1 `subject` (pass 1 converts it to an entity and
% keeps its id). It was a standalone `stimulus_response_scalar_parameters`
% until [last rename-pass classes] (Jess Haley, 2026-11-01) made one standing
% alone malformed: pass 1 now carries it, and carries the response pointing at
% it with it (carry-064), so the fold would never see the edge.
p = parametersFixture();
wrong = did2.unittest.helpers.ndiDocument('subject', 'Id', p.base.id, ...
    'SessionId', p.base.session_id, 'Datestamp', '2024-06-01T12:00:00.000Z');
wrong.subject.local_identifier = 'mouse_wrong_class';
wrong.subject.description = '';
wrong = jsondecode(jsonencode(wrong));
[~, rep] = runFold(testCase, {withEpochEdge(responseFixture('F1')), wrong});
verifyEqual(testCase, rep.refused_wrong_class, 1);
verifyEqual(testCase, rep.methods_minted, 0);
end

% ===================== the denominator =====================================

function testZeroLeavesBesideSuppressedResponsesReadsAsBlockedNotIdle(testCase)
% THE REASON THIS PASS HAS TWO COUNTERS INSTEAD OF ONE. On every real corpus
% today the migrator's epoch gate suppresses every fold (jEpochDocId answers ''
% by construction and the writer sets `element_epochid` unconditionally), so
% `leaves_seen` is 0. Without `suppressed_responses_seen` beside it, that report
% is indistinguishable from a corpus with no stimulus responses in it -- the
% all-zeros-reads-as-clean failure this project keeps paying for.
%
% NOTE the fixture is UNSTAMPED: this is the live branch, not a contrived one.
[~, rep] = runFold(testCase, {responseFixture('F1'), parametersFixture()});
verifyEqual(testCase, rep.leaves_seen, 0);
verifyEqual(testCase, rep.suppressed_responses_seen, 1);
verifyEqual(testCase, rep.parameters_documents_seen, 1);
% UPDATED 2026-10-21 (Jess Haley, "b"): ONE `method` per source parameters
% document, whether or not a FOLDED response uses it -- the unfolded response
% still names it, and the converted document keeps its id, so it still resolves.
% INVERTED 2026-11-30 for a document that states isspike (this fixture's is
% 1): [isspike no longer built] (Decided by Jess Haley, 2026-11-30, did-schema
% did_v2_go_forward_class_audit.md; Waltham-Data-Science/did-schema#378 item
% (i) D4) builds no isspike parameter for a method no converted response
% uses, so it stays v1 (refused, counted) and the unfolded response still
% names it by its own id
verifyEqual(testCase, rep.methods_minted, 0);
verifyEqual(testCase, rep.refused_isspike_no_converted_user, 1);
verifyEqual(testCase, rep.refused_total, 1);
verifyTrue(testCase, rep.ran);
% CONTROL: the same document stating no isspike value still becomes the method
p = parametersFixture();
p.stimulus_response_scalar_parameters_basic.isspike = [];
[~, rep] = runFold(testCase, {responseFixture('F1'), p});
verifyEqual(testCase, rep.leaves_seen, 0);
verifyEqual(testCase, rep.methods_minted, 1);
verifyEqual(testCase, rep.refused_isspike_no_converted_user, 0);
verifyEqual(testCase, rep.refused_total, 0);
end

function testTheSuppressedResponseIsLeftWhollyAloneByThisPass(testCase)
% The companion to the test above, and the one that says the suppression stays
% LOSSLESS. This pass reads `stimulus_response_scalar` documents only to count
% them; it must not touch one. Both epoch strings and the parameters edge have to
% still be there afterwards -- a dropped source field is seen by NO counter we
% have (silentLoss counts empty edges, vacuous fields and fragments; a field that
% is simply gone is none of those).
[out, ~] = runFold(testCase, {writerResponseFixture('F1'), parametersFixture()});
src = bodyOfClass(testCase, out, 'stimulus_response_scalar');
verifyEqual(testCase, src.stimulus_response.element_epochid, 't00003');
verifyEqual(testCase, src.stimulus_response.stimulator_epochid, 't00003');
verifyEqual(testCase, depValue(src, 'stimulus_response_scalar_parameters_id'), ...
    'param_77c19b');
end

function testAnEmptyBatchRansWithEveryCounterAtZero(testCase)
% "ran and found nothing" must be readable as such, and must NOT print the same
% as "did not run" (`ran` false).
r = struct('migrated', {{}}, 'quarantine', [], ...
    'summary', struct('total', 0, 'migrated_count', 0, 'quarantine_count', 0));
[out, rep] = did2.convert.resolveResponseParameters(r, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyTrue(testCase, rep.ran);
verifyEqual(testCase, rep.documents_inspected, 0);
verifyEqual(testCase, rep.leaves_seen, 0);
verifyEqual(testCase, rep.refused_total, 0);
verifyEqual(testCase, out.migrated, {});
% The report rides on the result too, so a caller that ignores the second output
% still carries the measurement.
verifyTrue(testCase, out.response_parameters_fold.ran);
end

function testItRefusesANonVEtaTarget(testCase)
% V_eta is the only migration target; another one is an argument
% error rather than a no-op.
r = struct('migrated', {{}}, 'quarantine', [], ...
    'summary', struct('total', 0, 'migrated_count', 0, 'quarantine_count', 0));
verifyError(testCase, @() did2.convert.resolveResponseParameters(r, ...
    'Validate', false, 'TargetVersion', 'V_none'), 'MATLAB:validators:mustBeMember');
end

% ===================== validation ==========================================

function testTheInlinedLeafValidatesAgainstTheRealVEtaSchema(testCase)
% The only test here that proves the pass and the schema agree; every other test
% would pass just as happily against a method_parameters field that does not
% exist. Needs the assembled V_eta set on DID_SCHEMA_PATH (stable + draft +
% deprecated) -- the quick gate builds exactly that, and
% harmonic_component/_calculation are in the DRAFT tier, so a stable-only schema
% path fails here rather than skipping. Deliberate: a skip reads as success.
if isempty(getenv('DID_SCHEMA_PATH'))
    assumeFail(testCase, ...
        'DID_SCHEMA_PATH not set; run under the quick gate (assembled V_eta schema).');
end
out = did2.convert.v1_to_v2( ...
    {withEpochEdge(responseFixture('F2')), parametersFixture(2)}, ...
    'Validate', true, 'TargetVersion', 'did_v2');
if ~isempty(out.quarantine)
    verifyFail(testCase, sprintf('pass 1 quarantined %s: %s', ...
        out.quarantine(1).class_name, out.quarantine(1).reason));
end
out = withSpikeTrain(out, 'elem_9c027e', 'epochdoc_5f21b0', SPIKES_ID());
[out, rep] = did2.convert.resolveResponseParameters(out, ...
    'Validate', true, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep.spike_input_linked, 1, 'the response took its spike-times input');
verifyEqual(testCase, rep.methods_minted, 1);
verifyEqual(testCase, rep.fold_quarantined, 0);
verifyEmpty(testCase, out.quarantine);
leaf = findHarmonicCalc(testCase, out).toStruct();
verifyFalse(testCase, isfield(did2.document.blockOf(leaf, 'interaction'), 'method'));   % "b": never inline
verifyEqual(testCase, depValue(leaf, 'method_id'), 'param_77c19b');
verifyEqual(testCase, knob(did2.document.blockOf(bodyOfClass(testCase, out, 'method'), 'method').parameters, ...
    'bin width').numeric, ...
    0.001, 'AbsTol', 1e-12);
verifyEqual(testCase, did2.unittest.helpers.valueCell(leaf).harmonic, 2);
% The id is untouched, so every inbound `stimulus_response_scalar_id` reference
% still resolves -- the property the whole calculator family rests on.
verifyEqual(testCase, did2.document.idOf(leaf), 'resp_412fa1');
end

% ===================== helpers =============================================

function [out, rep] = runFold(testCase, bodies, spikeTrains)
%RUNFOLD Pass 1 (validation OFF -- these tests assert the TRANSFORM) then the
%   resolver. Pass-1 quarantine is asserted empty here rather than left to the
%   individual tests: a resolver test that silently ran on an empty batch would
%   pass every assertion about counts being 0.
%   SPIKETRAINS (default: the fixture unit's one spike train on the fixture
%   epoch) is a cell of {entity id, epoch id, observation id}: the spike-times
%   observations resolveEpochProbemap would have made, put in the batch before
%   the resolver ([response computed from the spike times], Jess Haley,
%   2026-11-12). {} puts none.
if nargin < 3
    spikeTrains = {{'elem_9c027e', 'epochdoc_5f21b0', SPIKES_ID()}};
end
out = did2.convert.v1_to_v2(bodies, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, 'pass 1 quarantined a fixture');
for k = 1:numel(spikeTrains)
    out = withSpikeTrain(out, spikeTrains{k}{:});
end
[out, rep] = did2.convert.resolveResponseParameters(out, ...
    'Validate', false, 'TargetVersion', 'did_v2');
end

function id = SPIKES_ID()
id = 'spikes_obs_7e10aa';
end

function out = withSpikeTrain(out, entityId, epochId, obsId, subjectType)
%WITHSPIKETRAIN Append a unit's spike-times observation on one epoch, as
%   did2.convert.resolveEpochProbemap makes it from the unit's element_epoch:
%   an `observation`, value kind `time`, variable GO:0001508 "action
%   potential", `data_body` true, about the unit, with its own anchor onto the
%   epoch entity. The unit's entity (SUBJECTTYPE, default cell) is added once
%   too: [spike times share one variable, the subject decides] (Jess Haley,
%   2026-11-30) makes the subject what tells a unit's train from a recording,
%   and a migrated batch holds the unit (+migrators_j/element.m).
if nargin < 5; subjectType = 'cell'; end
sid = 'sess_0001';
ts = '2024-06-01T12:00:00.000Z';
% the time model's schema (did-schema #449): the epoch's time on its
% device clock as the writers make it ([epoch device-clock reading],
% [old time classes retire as the new value lands])
anchor = did2.convert.epochTime(epochId, 'dev_local_time', 0, 12, ...
    'SessionId', sid, 'CreationTimestamp', ts);
assert(~isempty(anchor), 'the spike train fixture''s epoch time did not build');
obs = did2.build.statement('observation', entityId, ...
    did2.convert.registeredTerm('GO:0001508', 'action potential'), [], ...
    'ValueKind', 'time', 'DataBody', true, 'TimeReferenceIds', {did2.document.idOf(anchor)}, ...
    'SessionId', sid, 'CreationTimestamp', ts, 'Id', obsId, 'Validate', false);
add = {obs, anchor};
have = cellfun(@(d) char(did2.document.idOf(d)), out.migrated, 'UniformOutput', false);
if ~any(strcmp(have, entityId))
    add{end+1} = subjectEntity(entityId, subjectType, sid, ts);
end
extra = did2.convert.v1_to_v2(add, 'Validate', false, 'TargetVersion', 'did_v2');
assert(isempty(extra.quarantine) && numel(extra.migrated) == numel(add), ...
    'the spike train fixture did not build');
out.migrated = [out.migrated, extra.migrated];
end

function e = subjectEntity(id, subjectType, sid, ts)
% the entity a spike-time observation is about: a sorted unit (cell, a
% single unit; Group, a multi-unit) or an animal (organism)
switch subjectType
    case 'cell'
        t = did2.convert.registeredTerm('CL:0000000', 'cell');
    case 'Group'
        t = did2.convert.registeredTerm('NCIT:C43359', 'Group');
    case 'organism'
        t = did2.convert.registeredTerm('COB:0000022', 'organism');
end
e = did2.build.document('entity', struct('type', t, 'local_identifier', [id ' | 1']), ...
    'Id', id, 'SessionId', sid, 'CreationTimestamp', ts, 'Validate', false);
end

function [out, leaf, rep] = foldPair(testCase, responseType)
%FOLDPAIR The ordinary case: one stamped response + its parameters document.
[out, rep] = runFold(testCase, ...
    {withEpochEdge(responseFixture(responseType)), parametersFixture()});
leaf = findHarmonicCalc(testCase, out).toStruct();
end

function v1 = otherReferrerFixture(targetId)
%OTHERREFERRERFIXTURE A second document pointing at the parameters document, so
%   the unreferenced-after count has something to be wrong about. A v1
%   `stimulus_response_scalar` passes through whole (the epoch gate, unstamped),
%   edge intact -- which is exactly the shape a real corpus produces today.
v1 = responseFixture('F1');
v1.base.id = 'resp_second99';
v1.depends_on(1).value = targetId;
end

function b = bodyOfClass(testCase, out, className)
%BODYOFCLASS One migrated document of CLASSNAME, as a raw body struct.
%   assertFail, not verifyFail: verifyFail records and CONTINUES, and the caller
%   would then dereference an empty struct and report a MATLAB error instead of
%   the real one.
b = struct();
names = cell(1, numel(out.migrated));
for k = 1:numel(out.migrated)
    names{k} = out.migrated{k}.get('document_class.class_name');
    if strcmp(names{k}, className)
        b = out.migrated{k}.toStruct();
        return;
    end
end
assertFail(testCase, sprintf('no "%s" among {%s}', className, ...
    strjoin(names, ', ')));
end

function tf = anyClass(out, className)
tf = false;
for k = 1:numel(out.migrated)
    if strcmp(out.migrated{k}.get('document_class.class_name'), className)
        tf = true;
        return;
    end
end
end

function v = depValue(b, name)
%DEPVALUE Read an edge off a RAW BODY STRUCT, tolerant of both live spellings.
%   A depends_on entry is `value` on a body a migrator built and `document_id`
%   once universalRenames has normalised it, and both shapes occur in one batch
%   here. Precedence copied from +did2/+validate/references.m.
v = '';
if ~isfield(b, 'depends_on') || isempty(b.depends_on) || ~isstruct(b.depends_on)
    return;
end
for k = 1:numel(b.depends_on)
    if ~isfield(b.depends_on(k), 'name') || ~strcmp(b.depends_on(k).name, name)
        continue;
    end
    if isfield(b.depends_on(k), 'document_id') && ~isempty(b.depends_on(k).document_id)
        v = char(b.depends_on(k).document_id);
    elseif isfield(b.depends_on(k), 'value') && ~isempty(b.depends_on(k).value)
        v = char(b.depends_on(k).value);
    end
    return;
end
end

% ===================== did-schema #88 readers (added 2026-10-21) ==========
% The fold emits the DIRECTION class `calculation` with ONE value-kind mixin,
% `harmonic_component`, in its superclasses. There is no leaf class name, so
% these readers ask for that pair rather than for a composed name.

function tf = isHarmonicCalc(doc)
%ISHARMONICCALC A `calculation` with the `harmonic_component` value kind,
%   read through did2.unittest.helpers.classKey (direction + value kind).
tf = strcmp(did2.unittest.helpers.classKey(doc), 'calculation+harmonic_component');
end

function tf = anyHarmonicCalc(out)
tf = false;
for k = 1:numel(out.migrated)
    if isHarmonicCalc(out.migrated{k}); tf = true; return; end
end
end

function doc = findHarmonicCalc(testCase, out)
%FINDHARMONICCALC The one harmonic_component calculation in OUT (a
%   did2.document); assertFail when there is none.
doc = [];
names = cell(1, numel(out.migrated));
for k = 1:numel(out.migrated)
    names{k} = char(out.migrated{k}.get('document_class.class_name'));
    if isHarmonicCalc(out.migrated{k})
        doc = out.migrated{k};
        return;
    end
end
assertFail(testCase, sprintf(['no calculation with the harmonic_component ' ...
    'value kind among {%s}'], strjoin(names, ', ')));
end

function ids = inputSet(b)
%INPUTSET Every `input_id` target of a raw body struct, SORTED. `input_id` is
%   UNORDERED (did-schema #88, `ordered: false`; Jess Haley 2026-10-21, "a":
%   the presentation and the control record share it, told apart by the
%   referenced document's kind), so a test compares the SET and never a
%   position.
ids = {};
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
for k = 1:numel(b.depends_on)
    if ~strcmp(b.depends_on(k).name, 'input_id'); continue; end
    d = b.depends_on(k);
    if isfield(d, 'document_id') && ~isempty(d.document_id)
        ids{end+1} = char(d.document_id); %#ok<AGROW>
    elseif isfield(d, 'value') && ~isempty(d.value)
        ids{end+1} = char(d.value); %#ok<AGROW>
    end
end
ids = sort(ids);
end

function e = knob(params, name)
%KNOB The `method.parameters` entry whose variable is the label NAME, [] when
%   there is none. Reads a struct array or a cell (JSON round trip).
e = [];
if isstruct(params); params = num2cell(params); end
for k = 1:numel(params)
    v = params{k}.variable;
    if strcmp(char(v.name), name); e = params{k}; return; end
end
end
