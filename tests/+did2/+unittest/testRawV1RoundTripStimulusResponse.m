function tests = testRawV1RoundTripStimulusResponse
%TESTRAWV1ROUNDTRIPSTIMULUSRESPONSE The stimulus-response family read as raw
%   v1, and its round trip: stimulus_response_scalar and
%   stimulus_response_scalar_parameters_basic.
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md): [migrators read raw v1] (switched one
%   family at a time, did2.convert.rawV1Classes), [migration reliability
%   practices] (a) (a round trip per class, did2.convert.roundtrip.check), and
%   [rename clashes are malformed] (what the deleted universalRenames would
%   have discarded is carried, carry-100). The test of the round trip is [lossless means round
%   trip].
%
%   THE v1 DOCUMENTS are built from NDI's templates at the locked NDI-matlab
%   `main` (3cb19a8; tests/+did2/fixtures/ndi_templates, copied verbatim:
%   stimulus_response_scalar.json, stimulus_response.json,
%   stimulus_response_scalar_parameters_basic.json,
%   stimulus_response_scalar_parameters.json, base.json) in the shapes the ONE
%   writer at that commit gives them, and pass through jsonencode/jsondecode as
%   a corpus delivers them. The writer is
%   +ndi/+app/+stimulus/tuning_response.m (compute_stimulus_response_scalar;
%   +ndi/+mock/+fun/stimulus_response.m calls it):
%     response    ndi.document('stimulus_response_scalar', ...) + newdocument:
%                 the template merge (ndi.document.readblankdefinition) gives
%                 depends_on the five names SORTED (element_id, stimulator_id,
%                 stimulus_control_id, stimulus_presentation_id,
%                 stimulus_response_scalar_parameters_id), all five then set;
%                 base.name ''; stimulus_response.{stimulator_epochid,
%                 element_epochid} both set; response_type 'mean' | 'F<n>';
%                 responses five parallel lists (a scalar for one reading)
%     parameters  var2struct of the six knobs (temporalfreqfunc
%                 'ndi.fun.stimulustemporalfrequency', freq_response 0/1/2,
%                 prestimulus_time [], prestimulus_normalization [], isspike
%                 1 for a spike train, spiketrain_dt 0.001); no depends_on; the
%                 empty `stimulus_response_scalar_parameters` block
%   These are the shapes of all 10,124 responses and 11,440 parameters
%   documents of the corpora (20211116 and Soph; census of the corpus zips,
%   2026-10-27).
%
%   Since [response links: epoch rebuilt, control as input] (Jess Haley,
%   2026-10-27) a writer-shaped response (its stimulator epoch the element's,
%   its control an input) is NOT carried: in pass 1 it waits for its epoch
%   (handed on, the epoch gate), and once epochMint stamps the epoch it
%   converts and round trips with nothing lost. Until then every one was
%   carried (carry-050).
%
%   WHAT V2 DOES NOT KEEP is listed per fixture as KNOWN FINDINGS: open
%   questions for the team, not rules made here. Each fixture's lost paths
%   must be EXACTLY its listed findings.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== the known findings ===============================

function f = knownFindings()
% {fixture, path, why}. Open questions, reported to the team; nothing here is
% decided.
P = 'stimulus_response_scalar_parameters_basic.';
f = { ...
    'parameters as a method, no converted user', [P 'freq_response'], ...
        ['freq_response is not a method parameter: the batch pass only checks ' ...
        'it against the harmonic of the converted responses using the method. ' ...
        'Every writer-shaped response is carried (carry-050), so on real data ' ...
        'no response is converted and the value is kept nowhere']; ...
    'converted response, its epoch not given', 'stimulus_response.element_epochid', ...
        ['the anchor names the epoch entity epochMint mints; the string is ' ...
        'on that entity, not on the documents the migrator emits']; ...
    'converted response, its epoch not given', 'stimulus_response.stimulator_epochid', ...
        'rebuilt from the element epoch string ([response links: epoch rebuilt, control as input]): as above'};
% (prestimulus_normalization [] is no longer a finding: the round trip counts
% it equal to the 0 the method states, Decided by Jess Haley, 2026-10-27
% [empty prestimulus normalization is zero])
end

function paths = findingsFor(fixture)
f = knownFindings();
paths = reshape(sort(f(strcmp(f(:, 1), fixture), 2)), 1, []);
end

function testEveryKnownFindingNamesAFixtureThatIsRun(testCase)
f = knownFindings();
names = {'parameters as a method, no converted user', ...
    'converted response, its epoch not given'};
for k = 1:size(f, 1)
    verifyTrue(testCase, any(strcmp(f{k, 1}, names)), f{k, 1});
end
end

% ===================== the switch ======================================

function testBothClassesAreSwitched(testCase)
names = did2.convert.rawV1Classes();
verifyTrue(testCase, any(strcmp(names, 'stimulus_response_scalar')));
verifyTrue(testCase, any(strcmp(names, 'stimulus_response_scalar_parameters_basic')));
r = runRaw({writerResponse('resp_1', 'mean', 3), writerParameters('par_0', 0)});
verifyEqual(testCase, r.summary.legacy_ndi_document.bodies_read_raw_v1, 2);
end

% ===================== writer-shaped responses: wait for their epoch ======

function testWriterShapedResponsesWaitForTheirEpochAndRoundTrip(testCase)
% pass 1 hands the writer's response on unconverted (the epoch gate: no epoch
% document yet), not carried; its round trip is the passthrough
cases = { ...
    'mean, six readings', writerResponse('resp_m', 'mean', 6); ...
    'F1, six readings', writerResponse('resp_f1', 'F1', 6); ...
    'F2, six readings', writerResponse('resp_f2', 'F2', 6); ...
    'mean, one reading (scalars)', writerResponse('resp_one', 'mean', 1)};
for k = 1:size(cases, 1)
    [label, v1] = cases{k, :};
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    verifyEqual(testCase, numel(out.migrated), 1, label);
    verifyEqual(testCase, numel(out.passthrough), 1, [label ': handed on']);
    verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
        [label ': not carried']);
    % handed on exactly as v1 wrote it, stamped did_v1 ([handed-on are v1 as written], Jess Haley, 2026-11-03): it
    % round trips as the v1 document it is (INVERTED: a did_v2 passthrough)
    verifyEqual(testCase, out.migrated{1}.get('document_class.schema_version'), 'did_v1', label);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, r.carried, label);
    verifyRoundTrip(testCase, r, label, {});
end
end

function testAWriterShapedResponseOnItsEpochConvertsAndRoundTrips(testCase)
% the epoch stamped as epochMint stamps it: the writer's response converts,
% its control an input after the presentation, its stimulator epoch rebuilt
v1 = writerResponse('resp_w2', 'F1', 6);
stamped = v1;
stamped.depends_on(end+1) = struct('name', 'epoch_id', 'value', 'epochdoc_w2');
out = runRaw(stamped);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough);
epoch = did2.build.document('entity', ...
    struct('type', did2.convert.registeredTerm( ...
        did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch'), ...
        'local_identifier', 't00003'), ...
    'Id', 'epochdoc_w2', 'SessionId', v1.base.session_id, ...
    'CreationTimestamp', v1.base.datestamp, 'Validate', false);
r = did2.convert.roundtrip.check(v1, [out.migrated, {epoch}]);
verifyRoundTrip(testCase, r, 'writer-shaped response, on its epoch', {});
for p = {'stimulus_response.stimulator_epochid', 'depends_on(3).value'}
    verifyTrue(testCase, any(strcmp(p{1}, r.matched)), p{1});
end
end

% ===================== the fold: a response that states neither ===========

function testAConvertedResponseRoundTrips(testCase)
% no epoch string: the fold runs on the session anchor
v1 = convertibleResponse('resp_c1', 'F1', '');
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'converted, not carried');
verifyEqual(testCase, numel(out.migrated), 2, ...
    'calculation, anchor; no app, no software ([stimulus response with no app writes no software])');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried);
verifyRoundTrip(testCase, r, 'converted response, session anchor', {});
% [a response reaches its stimulator through its presentation]: with no
% presentation in this batch, the v1 stimulator_id (depends_on(2)) is the
% known finding verifyRoundTrip lists, on a schema with no calculation
% instrument_id; everywhere else it must be matched
accounted = [r.matched, r.not_set, ...
    did2.unittest.helpers.stimulatorLostWithoutPresentation(r, 'el_stim_1')];
for p = {'base.id', 'base.session_id', 'base.datestamp', 'document_class.class_name', ...
        'depends_on(1).value', 'depends_on(2).value', 'depends_on(4).value', ...
        'depends_on(5).value', 'stimulus_response_scalar.response_type', ...
        'stimulus_response_scalar.responses.stimid', ...
        'stimulus_response_scalar.responses.response_real', ...
        'stimulus_response_scalar.responses.response_imaginary', ...
        'stimulus_response_scalar.responses.control_response_real', ...
        'stimulus_response_scalar.responses.control_response_imaginary'}
    verifyTrue(testCase, any(strcmp(p{1}, accounted)), sprintf('%s is not accounted for', p{1}));
end
end

function testAConvertedResponseOnItsEpochRoundTripsWithTheEpoch(testCase)
% the epoch gate opened as epochMint opens it (the `epoch_id` edge it stamps);
% the epoch entity is the one epochMint mints (an entity of type epoch whose
% local_identifier is the string). The v1 document compared is the source
% WITHOUT the stamped edge.
v1 = convertibleResponse('resp_c2', 'mean', 't00003');
stamped = v1;
stamped.depends_on(end+1) = struct('name', 'epoch_id', 'value', 'epochdoc_5f21b0');
out = runRaw(stamped);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough);
epoch = did2.build.document('entity', ...
    struct('type', did2.convert.registeredTerm( ...
        did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch'), ...
        'local_identifier', 't00003'), ...
    'Id', 'epochdoc_5f21b0', 'SessionId', v1.base.session_id, ...
    'CreationTimestamp', v1.base.datestamp, 'Validate', false);
r = did2.convert.roundtrip.check(v1, [out.migrated, {epoch}]);
verifyRoundTrip(testCase, r, 'converted response, with its epoch', {});
verifyTrue(testCase, any(strcmp('stimulus_response.element_epochid', r.matched)));
% without the epoch entity the string is not on the emitted documents
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyRoundTrip(testCase, r, 'converted response, its epoch not given', ...
    findingsFor('converted response, its epoch not given'));
end

% ===================== the parameters document ===========================

function testWriterShapedParametersPassThroughAndRoundTrip(testCase)
for h = 0:2
    v1 = writerParameters(sprintf('par_%d', h), h);
    out = runRaw(v1);
    label = sprintf('parameters, freq_response %d', h);
    verifyEmpty(testCase, out.quarantine, label);
    verifyEqual(testCase, numel(out.migrated), 1, label);
    verifyEqual(testCase, numel(out.passthrough), 1, [label ': a pass-1 passthrough']);
    % handed on exactly as v1 wrote it, stamped did_v1 ([handed-on are v1 as written], Jess Haley, 2026-11-03);
    % INVERTED: it was a did_v2 passthrough
    verifyEqual(testCase, out.migrated{1}.get('document_class.schema_version'), 'did_v1', label);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, r.carried, label);
    verifyRoundTrip(testCase, r, label, {});
end
end

function testParametersBecomeAMethodAndRoundTrip(testCase)
% the batch pass turns each parameters document into a `method` (id kept).
% INVERTED 2026-11-30 for a document that states isspike and that no
% converted response uses: [isspike no longer built] (Decided by Jess Haley,
% 2026-11-30, did-schema did_v2_go_forward_class_audit.md;
% Waltham-Data-Science/did-schema#378 item (i) D4) stops building its isspike
% method parameter, and nothing could rebuild it, so it stays v1 (carried)
% and round trips as the v1 document it is. One that states no isspike value
% still becomes a method, with the known finding.
v1 = writerParameters('par_1', 1);
out = runFold(testCase, {writerResponse('resp_w', 'F1', 6, 'par_1'), v1});
p = bodyWithId(out, 'par_1');
verifyEqual(testCase, classNameOfBody(p), 'stimulus_response_scalar_parameters_basic', ...
    'stated isspike, no converted user: carried');
verifyEqual(testCase, out.response_parameters_fold.refused_isspike_no_converted_user, 1);
r = did2.convert.roundtrip.check(v1, migratedWithId(out, 'par_1'));
verifyTrue(testCase, r.carried);
verifyRoundTrip(testCase, r, 'parameters carried, no converted user', {});

v1e = writerParameters('par_1e', 1, []);
out = runFold(testCase, {writerResponse('resp_we', 'F1', 6, 'par_1e'), v1e});
m = bodyWithId(out, 'par_1e');
verifyEqual(testCase, classNameOfBody(m), 'method');
verifyEqual(testCase, out.response_parameters_fold.refused_isspike_no_converted_user, 0);
r = did2.convert.roundtrip.check(v1e, {m});
verifyRoundTrip(testCase, r, 'parameters as a method, no converted user', ...
    findingsFor('parameters as a method, no converted user'));

% with a converted response using it, freq_response is its harmonic. UPDATED
% 2026-11-12 ([response computed from the spike times], Jess Haley): the
% response is on its epoch and computed from its unit's spike times there, so
% isspike 1 is not written and is rebuilt from that input
[stamped, epoch] = onEpoch(convertibleResponse('resp_c3', 'F1', 't00003', 'par_1'));
out = runFold(testCase, {stamped, v1}, {spikeTrain('el_unit_1', did2.document.idOf(epoch), 'spk_c3')});
m = bodyWithId(out, 'par_1');
assertEqual(testCase, classNameOfBody(m), 'method');
verifyFalse(testCase, any(cellfun(@(e) strcmp(char(e.variable.name), 'isspike'), ...
    asCellOf(did2.document.blockOf(m, 'method').parameters))), 'isspike is not written');
calc = bodyWithId(out, 'resp_c3');
obs = bodyWithId(out, 'spk_c3');
% the spike input's subject (the unit) is read from the batch: [spike times
% share one variable, the subject decides] (Jess Haley, 2026-11-30)
r = did2.convert.roundtrip.check(v1, {m, calc, obs}, context(out));
verifyRoundTrip(testCase, r, 'parameters as a method, with its response', {});
verifyTrue(testCase, any(strcmp([ ...
    'stimulus_response_scalar_parameters_basic.freq_response'], r.matched)));
verifyTrue(testCase, any(strcmp([ ...
    'stimulus_response_scalar_parameters_basic.isspike'], r.matched)), 'isspike 1 rebuilt');
end

% ===================== [response computed from the spike times] ===========
% Jess Haley, 2026-11-12: the response lists its unit's spike-times
% observation for its epoch as an input; isspike is not written and the round
% trip rebuilds it from the input (1 for spike times, 0 for a continuous one);
% a source whose isspike disagrees with its input carries as v1.

function testTheResponseWithItsSpikeInputRoundTrips(testCase)
% the v1 response has no edge for the spike-times input: rebuilt as none, and
% its five edges as v1 wrote them
v1 = convertibleResponse('resp_s1', 'F1', 't00003', 'par_s1');
[stamped, epoch] = onEpoch(v1);
out = runFold(testCase, {stamped, writerParameters('par_s1', 1)}, ...
    {spikeTrain('el_unit_1', did2.document.idOf(epoch), 'spk_s1')});
calc = bodyWithId(out, 'resp_s1');
verifyTrue(testCase, any(strcmp(edgeIds(calc, 'input_id'), 'spk_s1')), 'the spike input');
emitted = {};
for k = 1:numel(out.migrated)
    b = out.migrated{k}.toStruct();
    % the response's own documents, and the spike train it reads (its anchor
    % is the spike train's source's, the method is the parameters', and the
    % unit is the train's subject, read from the batch)
    if ~any(strcmp(char(did2.document.idOf(b)), {'par_s1', 'spk_s1_anchor', 'el_unit_1'}))
        emitted{end+1} = b; %#ok<AGROW>
    end
end
r = did2.convert.roundtrip.check(v1, [emitted, {epoch}], context(out));
verifyRoundTrip(testCase, r, 'response with its spike-times input', {});
end

function testASpikeTimeRecordingAboutAnAnimalDoesNotRebuildIsspikeOne(testCase)
% [spike times share one variable, the subject decides] (Jess Haley,
% 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md): a
% response input with the spike-time variable whose subject is an animal is
% a probe's spike-time recording, not a unit's train, so the round trip
% does not rebuild isspike 1 from it (the v1 value 1 is then not matched).
% The control is
% testParametersBecomeAMethodAndRoundTrip (the same input about a cell
% rebuilds isspike 1).
[stamped, epoch] = onEpoch(convertibleResponse('resp_a1', 'F1', 't00003', 'par_a1'));
out = runFold(testCase, {stamped, writerParameters('par_a1', 1)}, ...
    {spikeTrain('el_unit_1', did2.document.idOf(epoch), 'spk_a1')});
calc = bodyWithId(out, 'resp_a1');
obs = bodyWithId(out, 'spk_a1');
assertTrue(testCase, any(strcmp(edgeIds(calc, 'input_id'), 'spk_a1')), 'linked about the cell');
% the same batch with the train's subject an organism
docs = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
for k = 1:numel(docs)
    if strcmp(char(did2.document.idOf(docs{k})), 'el_unit_1')
        docs{k} = did2.unittest.helpers.withField(docs{k}, 'entity', 'type', ...
            did2.convert.registeredTerm('COB:0000022', 'organism'));   % either layout
    end
end
ctxAnimal = contextOf(docs);
v1 = writerParameters('par_a1', 1);
m = bodyWithId(out, 'par_a1');
rCell = did2.convert.roundtrip.check(v1, {m, calc, obs}, context(out));
rAnimal = did2.convert.roundtrip.check(v1, {m, calc, obs}, ctxAnimal);
verifyTrue(testCase, any(strcmp('stimulus_response_scalar_parameters_basic.isspike', ...
    rCell.matched)), 'about the cell: isspike 1 rebuilt');
verifyFalse(testCase, any(strcmp('stimulus_response_scalar_parameters_basic.isspike', ...
    rAnimal.matched)), 'about the animal: isspike is not rebuilt as 1');
end

function testAContinuousInputRebuildsIsspikeZero(testCase)
% no spike-times input (the session anchor here): isspike 0 agrees, is not
% written, and is rebuilt 0
v1 = writerParameters('par_z', 1, 0);
out = runFold(testCase, {convertibleResponse('resp_z', 'F1', '', 'par_z'), v1}, {});
m = bodyWithId(out, 'par_z');
assertEqual(testCase, classNameOfBody(m), 'method');
r = did2.convert.roundtrip.check(v1, {m, bodyWithId(out, 'resp_z')});
verifyRoundTrip(testCase, r, 'parameters, continuous input', {});
verifyTrue(testCase, any(strcmp('stimulus_response_scalar_parameters_basic.isspike', ...
    r.matched)), 'isspike 0 rebuilt');
end

function testIsspikeDisagreeingWithItsInputIsCarriedAndRoundTrips(testCase)
% isspike 0 beside a spike-times input, and isspike 1 beside none: the
% parameters document stays v1, and round trips as the v1 document it is
cases = {'isspike 0, spike input', 0, true; 'isspike 1, no spike input', 1, false};
for c = 1:size(cases, 1)
    [label, isspike, withSpikes] = cases{c, :};
    pid = sprintf('par_d%d', c);
    v1 = writerParameters(pid, 1, isspike);
    [stamped, epoch] = onEpoch(convertibleResponse(sprintf('resp_d%d', c), 'F1', 't00003', pid));
    trains = {};
    if withSpikes
        trains = {spikeTrain('el_unit_1', did2.document.idOf(epoch), sprintf('spk_d%d', c))};
    end
    out = runFold(testCase, {stamped, v1}, trains);
    verifyEqual(testCase, out.response_parameters_fold.refused_isspike_disagrees, 1, label);
    p = bodyWithId(out, pid);
    verifyEqual(testCase, classNameOfBody(p), 'stimulus_response_scalar_parameters_basic', label);
    m = {};
    for k = 1:numel(out.migrated)
        if strcmp(char(did2.document.idOf(out.migrated{k})), pid)
            m = {out.migrated{k}};
        end
    end
    r = did2.convert.roundtrip.check(v1, m);
    verifyTrue(testCase, r.carried, label);
    verifyRoundTrip(testCase, r, label, {});
end
end

function testAMethodWithNoConvertedUserIsCarriedAndBuildsNoIsspike(testCase)
% INVERTED 2026-11-30 (was testAMethodWithNoConvertedUserStillStatesIsspike,
% which asserted isspike written as a method parameter): [isspike no longer
% built] (Decided by Jess Haley, 2026-11-30; did-schema#378 item (i) D4):
% "pass 1 stops building the isspike method parameter for a method no
% converted response uses". No converted response uses it (the writer's
% response waits for its epoch), so nothing could rebuild isspike: the
% parameters document stays v1, carried and counted, and no "isspike" term is
% built (the collector, controlled below, records none)
did2.build.unregisteredTerms('-reset');
prevCollect = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevCollect));
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
v1 = writerParameters('par_u', 1);
out = runFold(testCase, {writerResponse('resp_u', 'F1', 6, 'par_u'), v1}, {});
rows = did2.build.unregisteredTerms();
rep = out.response_parameters_fold;
p = bodyWithId(out, 'par_u');
verifyEqual(testCase, classNameOfBody(p), 'stimulus_response_scalar_parameters_basic');
verifyEqual(testCase, rep.refused_isspike_no_converted_user, 1);
verifyEqual(testCase, rep.methods_minted, 0);
verifyFalse(testCase, isfield(rep, 'isspike_written_no_converted_user'), ...
    'the counter of isspike written for an unused method is gone');
names = {};
if ~isempty(rows); names = {rows.name}; end
verifyFalse(testCase, any(strcmp(names, 'isspike')), 'no isspike term is built');
did2.build.parameter(did2.convert.registeredTerm('', 'isspike'), 'Value', 1);
control = did2.build.unregisteredTerms();
verifyTrue(testCase, any(strcmp({control.name}, 'isspike')), ...
    'CONTROL: the collector records an isspike parameter built in this window');
r = did2.convert.roundtrip.check(v1, migratedWithId(out, 'par_u'));
verifyTrue(testCase, r.carried);
verifyRoundTrip(testCase, r, 'parameters with no converted user, carried', {});
end

function testAUsedMethodBuildsNoIsspikeTerm(testCase)
% [isspike no longer built] (Jess Haley, 2026-11-30; did-schema#378 item (i)
% D4): a method a converted response uses never builds the isspike parameter
% (it was built and then dropped: Test code run 45938412942, 20211116 273
% built, 0 kept). CONTROL: its other settings are still built
% (spiketrain_dt, "bin width" EMPTY:0000308)
did2.build.unregisteredTerms('-reset');
prevCollect = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevCollect));
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
[stamped, epoch] = onEpoch(convertibleResponse('resp_b1', 'F1', 't00003', 'par_b1'));
out = runFold(testCase, {stamped, writerParameters('par_b1', 1)}, ...
    {spikeTrain('el_unit_1', did2.document.idOf(epoch), 'spk_b1')});
rows = did2.build.unregisteredTerms();
rep = out.response_parameters_fold;
m = bodyWithId(out, 'par_b1');
assertEqual(testCase, classNameOfBody(m), 'method');
verifyEqual(testCase, rep.isspike_rebuilt_from_inputs, 1);
names = {};
if ~isempty(rows); names = {rows.name}; end
verifyFalse(testCase, any(strcmp(names, 'isspike')), 'no isspike term is built');
params = asCellOf(did2.document.blockOf(m, 'method').parameters);
verifyFalse(testCase, any(cellfun(@(e) strcmp(char(e.variable.name), 'isspike'), params)));
verifyTrue(testCase, any(cellfun(@(e) isfield(e.variable, 'node') ...
    && strcmp(char(e.variable.node), 'EMPTY:0000308'), params)), ...
    'CONTROL: spiketrain_dt is still built');
end

% ===================== [orphaned response settings are an accepted loss] ===
% Jess Haley, 2026-11-12: a parameters document referred to by no document,
% with a USED parameters document of the same session identical in all six
% fields, is not migrated: listed in the run report's known_v1_defects and
% counted an accepted loss by the whole-batch round trip. One with no such
% twin keeps today's behaviour and is counted apart.

function testAnOrphanWithAnIdenticalUsedTwinIsNotMigrated(testCase)
did2.convert.migrationReport('begin');   % the run writer's run
endRun = onCleanup(@() did2.convert.migrationReport('end')); %#ok<NASGU>
bodies = {convertibleResponse('resp_t', 'F1', '', 'par_t'), ...
    writerParameters('par_t', 1, 0), writerParameters('par_o', 1, 0)};
out = runFold(testCase, bodies);
rep = out.response_parameters_fold;
verifyEqual(testCase, rep.orphans_seen, 1);
verifyEqual(testCase, rep.orphans_dropped_identical_twin, 1);
verifyEqual(testCase, rep.orphans_kept_no_identical_twin, 0);
verifyEqual(testCase, rep.parameters_documents_seen, 2);
verifyEqual(testCase, rep.parameters_documents_deleted, 0, 'not a converted document');
ids = cellfun(@(d) char(did2.document.idOf(d)), out.migrated, 'UniformOutput', false);
verifyFalse(testCase, any(strcmp(ids, 'par_o')), 'the orphan is not migrated');
verifyEqual(testCase, out.summary.migrated_count, numel(out.migrated));
% the used document is unaffected: its method, isspike rebuilt, not written
m = bodyWithId(out, 'par_t');
verifyEqual(testCase, classNameOfBody(m), 'method');
verifyEqual(testCase, rep.methods_minted, 1);
verifyFalse(testCase, any(cellfun(@(e) strcmp(char(e.variable.name), 'isspike'), ...
    asCellOf(did2.document.blockOf(m, 'method').parameters))), 'isspike is not written');
verifyEqual(testCase, rep.refused_isspike_no_converted_user, 0);
% recorded on the result ...
verifyEqual(testCase, numel(out.not_migrated), 1);
verifyEqual(testCase, out.not_migrated(1).id, 'par_o');
verifyEqual(testCase, out.not_migrated(1).twin_id, 'par_t');
% ... and listed in the run report's known_v1_defects
R = did2.convert.migrationReport('collect', out.migrated);
hit = R.known_v1_defects(strcmp({R.known_v1_defects.document_id}, 'par_o'));
verifyNumElements(testCase, hit, 1);
verifyEqual(testCase, hit.class, 'stimulus_response_scalar_parameters_basic');
verifyEqual(testCase, hit.reason, ...
    'orphaned settings, identical to a used one, nothing refers to it');
verifyEqual(testCase, R.counts.known_v1_defects, numel(R.known_v1_defects));
% the whole-batch round trip counts it an accepted loss, never silently
wb = did2.convert.roundtrip.wholeBatch(bodies, out);
verifyEqual(testCase, wb.ids_accepted_lost, 1, describeBatch(wb));
verifyEqual(testCase, wb.ids_accepted_lost_by_class.stimulus_response_scalar_parameters_basic, 1);
verifyEqual(testCase, wb.ids_lost, 0, describeBatch(wb));
verifyEqual(testCase, wb.accepted_losses_by_name.(matlab.lang.makeValidName( ...
    'orphaned response settings')), 1);
verifyEqual(testCase, wb.accepted_losses(end).source_id, 'par_o');
verifyEqual(testCase, wb.sources_changed_by_batch_pass, 0, describeBatch(wb));
verifyEqual(testCase, wb.sources_compared, 2, 'the response and the used method');
% ... and NOT COMPARED for that reason, counted (DID-matlab #536: Soph run
% 45870909504 shard 2 compared 15868 of 17184 with the 1,316 named nowhere
% on the line)
verifyEqual(testCase, wb.sources_inspected, 3);
verifyEqual(testCase, wb.sources_not_migrated_by_decision, 1, describeBatch(wb));
verifyEqual(testCase, wb.not_migrated_by_decision_by_class ...
    .stimulus_response_scalar_parameters_basic, 1);
verifyEqual(testCase, wb.sources_unaccounted, 0, describeBatch(wb));
if did2.convert.declaresEdge('calculation', 'instrument_id')
    verifyTrue(testCase, wb.ok, describeBatch(wb));
else
    % [a response reaches its stimulator through its presentation] (Jess
    % Haley, 2026-12-11): this batch holds no presentation, so the
    % response's v1 stimulator_id is the one failure, and nothing else is
    verifyEqual(testCase, wb.failures_total, 1, describeBatch(wb));
    verifyEqual(testCase, wb.failures(1).source_id, 'resp_t', describeBatch(wb));
    verifyEqual(testCase, cellstr(wb.failures(1).lost), {'depends_on(2).value'}, describeBatch(wb));
    verifyTrue(testCase, contains(strjoin(cellstr(wb.failures(1).lost_values), ' '), 'el_stim_1'), ...
        describeBatch(wb));
end
end

function testAnUnaccountedSourceFailsTheRun(testCase)
% Decided by Jess Haley, 2026-11-30 [unaccounted source fails the run]
% (did-schema did_v2_go_forward_class_audit.md; DID-matlab #536): "a
% whole-batch migration whose `sources_unaccounted` count is above 0 fails
% the run: every v1 document it does not carry must be counted as not
% migrated by a recorded decision". The orphan below is not carried, and is
% counted by [orphaned response settings are an accepted loss].
did2.convert.migrationReport('begin');
endRun = onCleanup(@() did2.convert.migrationReport('end')); %#ok<NASGU>
bodies = {convertibleResponse('resp_t', 'F1', '', 'par_t'), ...
    writerParameters('par_t', 1, 0), writerParameters('par_o', 1, 0)};
out = runFold(testCase, bodies);
% CONTROL: counted by a decision, so the run does not fail
wb = did2.convert.roundtrip.wholeBatch(bodies, out);
verifyEqual(testCase, wb.sources_inspected, 3);
verifyEqual(testCase, wb.sources_not_migrated_by_decision, 1, describeBatch(wb));
verifyEqual(testCase, wb.sources_unaccounted, 0, describeBatch(wb));
verifyEmpty(testCase, wb.sources_unaccounted_ids);
verifyEqual(testCase, did2.convert.roundtrip.closeSourceSum(wb).sources_unaccounted, 0, ...
    'closing the sum again reads what wholeBatch read');
% and, [uncarried sources fail the run] (Jess Haley, 2026-11-30): the
% orphan is not migrated by a decision, not "not carried", so nothing is
% still quarantined, became nothing or lacks a row, and the run does not fail
verifyEqual(testCase, [wb.sources_still_quarantined, wb.sources_became_nothing, ...
    wb.sources_without_row], [0 0 0], describeBatch(wb));
ncMsg = '';
try
    did2.convert.roundtrip.requireSourcesCarried(wb);
catch err
    ncMsg = err.message;
end
verifyEmpty(testCase, ncMsg);
% THE SAME DOCUMENT, NOT COUNTED. The loop counts every source it reaches
% under one reason, so no input can leave one uncounted; what can is a
% defect of the instrument, and the defect the decision answers is the one
% DID-matlab #537 fixed: wholeBatch skipped this orphan without counting it
% (Soph run 45870909504, shard 2: 1,316 such sources named nowhere). That
% report, rebuilt from the control's: the decision's count gone, and the
% orphan listed as counted under no reason.
skipped = wb;
skipped.sources_not_migrated_by_decision = 0;
skipped.not_migrated_by_decision_by_class = struct();
skipped.sources_unaccounted_ids = {'par_o'};
verifyError(testCase, @() did2.convert.roundtrip.closeSourceSum(skipped), ...
    'did2:convert:sourcesUnaccounted');
msg = '';
try
    did2.convert.roundtrip.closeSourceSum(skipped);
catch err
    msg = err.message;
end
verifySubstring(testCase, msg, '1 of 3 v1 source(s) are not accounted for');
verifySubstring(testCase, msg, 'not migrated by a decision 0');
verifySubstring(testCase, msg, 'e.g. par_o');
% with no id listed, the message says so rather than naming none silently
skipped.sources_unaccounted_ids = {};
try
    did2.convert.roundtrip.closeSourceSum(skipped);
    msg = '';
catch err
    msg = err.message;
end
verifySubstring(testCase, msg, 'no source id was identified');
end

function testAnOrphanWithNoIdenticalUsedTwinIsCarriedAndCounted(testCase)
% not covered by [orphaned response settings are an accepted loss]: counted
% apart, not listed, and its id kept. Two cases: another value (freq_response
% 2), and identical values in another session. INVERTED 2026-11-30 (was
% ...IsConvertedAndCounted: a method stating isspike): [isspike no longer
% built] (Jess Haley, 2026-11-30; did-schema#378 item (i) D4) builds no
% isspike for a method no converted response uses, so an orphan that states
% one stays v1, carried, and round trips as itself.
other = writerParameters('par_s', 1, 0);
other.base.session_id = '41268b6f5c6a3d4e_00000000000000b2';
cases = {'another value', writerParameters('par_n', 2, 0), 'par_n'; ...
    'another session', other, 'par_s'};
for c = 1:size(cases, 1)
    [label, orphan, oid] = cases{c, :};
    did2.convert.migrationReport('begin');
    bodies = {convertibleResponse('resp_t', 'F1', '', 'par_t'), ...
        writerParameters('par_t', 1, 0), orphan};
    out = runFold(testCase, bodies);
    rep = out.response_parameters_fold;
    verifyEqual(testCase, rep.orphans_seen, 1, label);
    verifyEqual(testCase, rep.orphans_dropped_identical_twin, 0, label);
    verifyEqual(testCase, rep.orphans_kept_no_identical_twin, 1, label);
    verifyFalse(testCase, isfield(out, 'not_migrated'), label);
    m = bodyWithId(out, oid);
    verifyEqual(testCase, classNameOfBody(m), ...
        'stimulus_response_scalar_parameters_basic', [label ': carried as v1']);
    verifyEqual(testCase, rep.refused_isspike_no_converted_user, 1, label);
    verifyEqual(testCase, classNameOfBody(bodyWithId(out, 'par_t')), 'method', label);
    R = did2.convert.migrationReport('collect', out.migrated);
    verifyFalse(testCase, any(strcmp({R.known_v1_defects.document_id}, oid)), label);
    wb = did2.convert.roundtrip.wholeBatch(bodies, out);
    verifyEqual(testCase, wb.ids_accepted_lost, 0, label);
    verifyEqual(testCase, wb.ids_lost, 0, label);
    % CONTROL for the count above: carried, so compared, not set aside
    verifyEqual(testCase, wb.sources_not_migrated_by_decision, 0, label);
    verifyEqual(testCase, wb.sources_compared, 3, label);
    verifyEqual(testCase, wb.sources_unaccounted, 0, label);
    did2.convert.migrationReport('end');
end
end

function s = describeBatch(wb)
s = sprintf(['kept %d lost %d accepted %d; compared %d ok %d; changed %d; ' ...
    'no inverse %d; failures %d'], wb.ids_kept, wb.ids_lost, wb.ids_accepted_lost, ...
    wb.sources_compared, wb.sources_ok, wb.sources_changed_by_batch_pass, ...
    wb.sources_no_inverse, wb.failures_total);
for k = 1:numel(wb.failures)
    try
        s = [s '; ' char(jsonencode(wb.failures(k)))]; %#ok<AGROW>
    catch
        s = [s '; ' char(wb.failures(k).source_id)]; %#ok<AGROW>
    end
end
end

function testANamedParametersDocumentKeepsItsNameOnTheMethod(testCase)
% [v1 name goes to the class's own name field] (Decided by Jess Haley,
% 2026-10-27, did-schema V_eta_go_forward_class_audit.md): a non-empty v1
% base.name is written to `method.name`, and the round trip rebuilds base.name
% from it (the writer sets none; this is a hand-named document)
v1 = writerParameters('par_n', 1, 0);   % a continuous input: isspike 0
v1.base.name = 'my response settings';
out = runFold(testCase, {convertibleResponse('resp_cn', 'F1', '', 'par_n'), v1});
m = bodyWithId(out, 'par_n');
assertEqual(testCase, classNameOfBody(m), 'method');
verifyEqual(testCase, char(did2.document.blockOf(m, 'method').name), 'my response settings');
calc = bodyWithId(out, 'resp_cn');
r = did2.convert.roundtrip.check(v1, {m, calc});
verifyRoundTrip(testCase, r, 'named parameters as a method', {});
verifyTrue(testCase, any(strcmp('base.name', r.matched)), 'base.name is rebuilt');
end

% ===================== the round trip can fail ===========================

function testAChangedResponseValueIsReportedLost(testCase)
v1 = convertibleResponse('resp_c4', 'F2', '');
out = runRaw(v1);
v1b = v1;
v1b.stimulus_response_scalar.responses.response_real(2) = 99;
r = did2.convert.roundtrip.check(v1b, out.migrated);
verifyFalse(testCase, r.ok);
verifyEqual(testCase, sort({r.lost.path}), sort([{'stimulus_response_scalar.responses.response_real'}, ...
    did2.unittest.helpers.stimulatorLostWithoutPresentation(r, 'el_stim_1')]));   % [a response reaches its stimulator through its presentation]
end

function testAFieldOutsideTheTemplateIsReportedLost(testCase)
% the fold reads the template's fields only; one more is dropped, and the
% round trip names it (behaviour unchanged: the renamed path dropped it too)
v1 = convertibleResponse('resp_c5', 'mean', '');
v1.stimulus_response_scalar.peak_latency = 0.12;
out = runRaw(v1);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(strcmp('stimulus_response_scalar.peak_latency', {r.lost.path})));
end

function testADroppedCalculationIsUnplaced(testCase)
v1 = convertibleResponse('resp_c6', 'mean', '');
out = runRaw(v1);
kept = {};
for k = 1:numel(out.migrated)
    if ~strcmp(out.migrated{k}.className(), 'calculation')
        kept{end+1} = out.migrated{k}; %#ok<AGROW>
    end
end
r = did2.convert.roundtrip.check(v1, kept);
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
end

function testAnExtraDocumentIsUnplaced(testCase)
v1 = convertibleResponse('resp_c7', 'mean', '');
out = runRaw(v1);
other = runRaw(convertibleResponse('resp_c8', 'F1', '')).migrated;
r = did2.convert.roundtrip.check(v1, [out.migrated, other(1)]);
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
end

function testAChangedKnobIsReportedLost(testCase)
v1 = writerParameters('par_2', 2);
out = runFold(testCase, {v1});
m = bodyWithId(out, 'par_2');
v1b = v1;
v1b.stimulus_response_scalar_parameters_basic.spiketrain_dt = 0.002;
r = did2.convert.roundtrip.check(v1b, {m});
verifyTrue(testCase, any(strcmp( ...
    'stimulus_response_scalar_parameters_basic.spiketrain_dt', {r.lost.path})));
end

% ===================== what universalRenames would discard ===============

function testADependencyVersionIsCarriedOnBothPaths(testCase)
% the older {name, value, version} entry: the renamed path discarded
% `version` and carried the document (the rename-pass row, retired); the raw path
% carries it under carry-100
v1 = convertibleResponse('resp_v', 'F1', '');
deps = num2cell(v1.depends_on);
for k = 1:numel(deps)
    deps{k}.version = '';
end
deps{1}.version = 2;
v1.depends_on = [deps{:}];
v1 = jsondecode(jsonencode(v1));
raw = runRaw(v1);
verifyEqual(testCase, numel(raw.passthrough), 1, 'raw: carried');
d = raw.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-100] '), d);
emitted = raw.migrated{1}.toStruct();
emitted.document_class = rmfield(emitted.document_class, 'schema_version');
verifyTrue(testCase, isequaln(emitted, v1), 'the carry is not the v1 source');
end

function testAConflictingKnobSpellingIsCarriedOnBothPaths(testCase)
v1 = writerParameters('par_c', 1);
v1.stimulus_response_scalar_parameters_basic.freqResponse = 2;
raw = runRaw(v1);
verifyEqual(testCase, numel(raw.passthrough), 1);
verifyEqual(testCase, raw.migrated{1}.get('document_class.schema_version'), 'did_v1');
end

% ===================== the switch changes no outcome ======================

function testAnUnreadableResponseIsCarriedOnBothPaths(testCase)
% a response the fold cannot read (an unknown response_type) is carried whole
% as v1, kind malformed, on both paths (Decided by Jess Haley, 2026-10-27
% [unreadable responses are malformed]; it was handed back unconverted with
% no note before)
v1 = convertibleResponse('resp_p', 'peak', '');
raw = runRaw(v1);
verifyEqual(testCase, numel(raw.passthrough), 1);
verifyEqual(testCase, raw.migrated{1}.get('document_class.schema_version'), 'did_v1');
d = raw.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-100] malformed: '), d);
r = did2.convert.roundtrip.check(v1, raw.migrated);
verifyTrue(testCase, r.carried);
verifyRoundTrip(testCase, r, 'unreadable response', {});
end

% ===================== helpers =========================================

function out = runRaw(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function out = runFold(testCase, bodies, extra)
% pass 1, then EXTRA (documents a batch pass before this one would have made:
% spike trains, as resolveEpochProbemap makes them), then the response pass
if nargin < 3; extra = {}; end
out = runRaw(bodies);
verifyEmpty(testCase, out.quarantine, 'pass 1 quarantined a fixture');
% the EXTRA documents stand for a batch pass's output, so they are built as
% one (did2.convert.sessionLedger 'pass'): where membership is stated their
% sessions are noted and pass 1's notes are kept, as in a migration
if ~isempty(extra)
    asPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
end
for k = 1:numel(extra)
    more = did2.convert.v1_to_v2(extra{k}, 'Validate', false, 'TargetVersion', 'did_v2');
    assert(isempty(more.quarantine), 'a batch-pass fixture did not build');
    out.migrated = [out.migrated, more.migrated];
end
out = did2.convert.resolveResponseParameters(out, 'Validate', false, 'TargetVersion', 'did_v2');
end

function [stamped, epoch] = onEpoch(v1)
% the response with the `epoch_id` edge epochMint stamps, and that epoch
% entity (an entity of type epoch whose local_identifier is the string)
stamped = v1;
eid = ['epochdoc_' char(v1.base.id)];
stamped.depends_on(end+1) = struct('name', 'epoch_id', 'value', eid);
% built as a migration builds it (did2.convert.sessionLedger 'pass'): where
% membership is stated its session is noted
asPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
epoch = did2.build.document('entity', ...
    struct('type', did2.convert.registeredTerm( ...
        did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch'), ...
        'local_identifier', char(v1.stimulus_response.element_epochid)), ...
    'Id', eid, 'SessionId', v1.base.session_id, ...
    'CreationTimestamp', v1.base.datestamp, 'Validate', false);
end

function docs = spikeTrain(unitId, epochId, obsId)
% the unit's spike-times observation on one epoch, with its own anchor onto
% the epoch entity, as did2.convert.resolveEpochProbemap makes it (inside a
% pass: where membership is stated, their sessions are noted as that pass
% notes them)
asPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
sid = '41268b6f5c6a3d4e_00000000000000a1';
ts = '2024-06-01T12:00:00.000Z';
% the time model's schema (did-schema #449): the epoch's time on its
% device clock as the writers make it ([epoch device-clock reading],
% [old time classes retire as the new value lands])
anchor = did2.convert.epochTime(epochId, 'dev_local_time', 0, 12, ...
    'SessionId', sid, 'CreationTimestamp', ts);
assert(~isempty(anchor), 'the spike train fixture''s epoch time did not build');
obs = did2.build.statement('observation', unitId, ...
    did2.convert.registeredTerm('GO:0001508', 'action potential'), [], ...
    'ValueKind', 'time', 'DataBody', true, 'TimeReferenceIds', {did2.document.idOf(anchor)}, ...
    'SessionId', sid, 'CreationTimestamp', ts, 'Id', obsId, 'Validate', false);
% the unit it is about, as +migrators_j/element.m writes a single unit
unit = did2.build.document('entity', struct('type', ...
    did2.convert.registeredTerm('CL:0000000', 'cell'), 'local_identifier', [unitId ' | 1']), ...
    'Id', unitId, 'SessionId', sid, 'CreationTimestamp', ts, 'Validate', false);
docs = {obs, anchor, unit};
end

function ctx = context(out)
% the whole batch as did2.convert.roundtrip's private batchContext holds it
ctx = contextOf(cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false));
end

function ctx = contextOf(docs)
% the shape of did2.convert.roundtrip's private batchContext
ctx = struct('docs', {docs}, ...
    'byId', containers.Map('KeyType', 'char', 'ValueType', 'double'), ...
    'referrers', containers.Map('KeyType', 'char', 'ValueType', 'any'));
for k = 1:numel(docs)
    id = char(did2.document.idOf(docs{k}));
    if ~isKey(ctx.byId, id); ctx.byId(id) = k; end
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

function c = asCellOf(x)
if isstruct(x); c = num2cell(x); elseif iscell(x); c = x; else; c = {}; end
end

function c = migratedWithId(out, id)
% the migrated documents (a cell of did2.document) whose base.id is ID
c = {};
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), id)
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

function m = edgeMap(b)
% name -> id, whichever key holds it
m = struct();
if ~isfield(b, 'depends_on'); return; end
d = b.depends_on;
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    e = d{k};
    v = '';
    for key = {'document_id', 'value', 'id'}
        if isfield(e, key{1}) && ~isempty(e.(key{1}))
            v = char(e.(key{1}));
            break;
        end
    end
    m.(matlab.lang.makeValidName(char(e.name))) = v;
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
    sprintf('%s: lost paths are not the listed findings; lost: %s', label, describeLost(r)));
verifyEmpty(testCase, r.invented, sprintf('%s: invented: %s', label, strjoin(r.invented, ', ')));
verifyEmpty(testCase, r.unplaced, sprintf('%s: unplaced: %s', label, strjoin(r.unplaced, '; ')));
end

function s = describeLost(r)
parts = cell(1, numel(r.lost));
for k = 1:numel(r.lost)
    parts{k} = sprintf('%s (v1 %s, rebuilt %s)', r.lost(k).path, ...
        show(r.lost(k).v1), show(r.lost(k).rebuilt));
end
s = strjoin(parts, '; ');
if isempty(s); s = '(none)'; end
end

function s = show(v)
try
    s = jsonencode(v);
catch
    s = class(v);
end
end

function v1 = writerResponse(id, responseType, nReadings, paramId)
% tuning_response.m compute_stimulus_response_scalar: the template merge,
% then set_dependency_value for all five edges, both epoch strings
if nargin < 4; paramId = 'par_x'; end
tpl = loadTemplate('stimulus_response_scalar');
srTpl = loadTemplate('stimulus_response');
baseTpl = loadTemplate('base');
v1 = struct();
v1.document_class = tpl.document_class;
deps = [reshape(tpl.depends_on, [], 1); reshape(srTpl.depends_on, [], 1)];
[~, ix] = unique({deps.name});   % ndi.document.readblankdefinition
deps = reshape(deps(ix), 1, []);
values = struct('element_id', 'el_unit_1', 'stimulator_id', 'el_stim_1', ...
    'stimulus_control_id', 'ctl_1', 'stimulus_presentation_id', 'pres_1', ...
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
v1.stimulus_response.stimulator_epochid = 't00003';
v1.stimulus_response.element_epochid = 't00003';
v1.stimulus_response_scalar = tpl.stimulus_response_scalar;
v1.stimulus_response_scalar.response_type = responseType;
stimid = repmat(1:3, 1, ceil(nReadings / 3));
stimid = stimid(1:nReadings);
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

function v1 = convertibleResponse(id, responseType, elementEpoch, paramId)
% the writer shape on another epoch string (the stimulator's the same: it is
% rebuilt from the element's, [response links: epoch rebuilt, control as
% input], Jess Haley, 2026-10-27) and no control (the template blank)
if nargin < 4; paramId = 'par_x'; end
v1 = writerResponse(id, responseType, 6, paramId);
v1.stimulus_response.stimulator_epochid = elementEpoch;
v1.stimulus_response.element_epochid = elementEpoch;
v1.depends_on(strcmp({v1.depends_on.name}, 'stimulus_control_id')).value = '';
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerParameters(id, freqResponse, isspike)
% tuning_response.m: var2struct of the six knobs, a spike train's isspike 1
% (0 for a continuous element)
if nargin < 3; isspike = 1; end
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

function tpl = loadTemplate(name)
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', [name '.json']);
tpl = jsondecode(fileread(f));
end
