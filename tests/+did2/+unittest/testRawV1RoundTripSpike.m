function tests = testRawV1RoundTripSpike
%TESTRAWV1ROUNDTRIPSPIKE The spike-sorting / calculation family read as raw
%   v1, and its round trip: neuron_extracellular, jrclust_clusters,
%   hartley_calc, speedtuning_calc (migrator speed_tuning_calc).
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md): [migrators read raw v1] (switched one
%   family at a time, did2.convert.rawV1Classes), [early migration pieces
%   fixed] (1) (one migrator per class: the old +migrators wrappers for
%   hartley_calc, speed_tuning_calc, simple_calc and jrclust_clusters, and
%   their helper calcCommon, are deleted) and [migration reliability practices]
%   (a) (a round trip per class, did2.convert.roundtrip.check).
%
%   THE v1 DOCUMENTS ARE THE WRITERS'.
%     hartley_calc.mock.1.json     NDIcalc-vis-matlab 00e3e0f,
%     speedtuning_calc.mock.1.json +ndi/+calc/+vis/mock/<calc>: each
%                                  calculator's stored self-test output, copied
%                                  verbatim to tests/+did2/fixtures/ndi_writer_outputs
%     jrclust_clusters             built here as NDI-matlab (locked `main`
%     neuron_extracellular         3cb19a8) +ndi/+fun/+probe/+import/+jrclust/
%                                  probe.m writes them (no stored output
%                                  exists), and passed through
%                                  jsonencode/jsondecode, the shape a corpus
%                                  delivers; the kilosort no-template shape
%                                  (+kilosort/probe.m: meanWf = [], wst = [],
%                                  counts max(size,1) = 1) too
%   The templates they are written over are copied verbatim to
%   tests/+did2/fixtures/ndi_templates (NDI-matlab 3cb19a8: jrclust_clusters,
%   ngrid, neuron_extracellular, app, calculator, base; NDIcalc-vis-matlab
%   00e3e0f: hartley_calc, hartley_reverse_correlation, reverse_correlation,
%   speedtuning_calc, speed_tuning). The writer wins over the template: the
%   Hartley writer stores frameTimes, hartley_numbers and spiketimes inline
%   where its current template lists .bin files.
%
%   WHAT THE WRITERS' DOCUMENTS DO TODAY.
%     hartley_calc   converts (with its presentation in the batch); alone it is
%                    carried (carry-040: the stimulus properties could not be
%                    compared). Nothing lost.
%     speedtuning_calc  converts: its three fit blocks `fit`, `fit_no_speed`,
%                    `fit_fullspeed` are model_fit entries of the one model
%                    'Priebe fit' told apart by their constraints (Decided by
%                    Jess Haley, 2026-10-27 [Priebe fits are one function]; it
%                    was carried, carry-056, until then). The same document
%                    with one fit block (the "converted shape") converts too,
%                    and both lose nothing. On the renamed path it passed through
%                    unconverted: universalRenames never mapped the writer's
%                    spelling to the migrator.
%     jrclust_clusters  converts and loses only its settings-file name:
%                    base.name, which the writer sets from `prmName`
%                    ('jrclust.prm'), and the Soph vintage's
%                    ndi_document.name, compared as base.name ([ndi_document
%                    read as base], Jess Haley, 2026-10-31), are not carried,
%                    whatever their value (Decided by Jess Haley, 2026-11-11
%                    [jrclust settings-file name dropped], replacing
%                    [jrclust default name is notation] and [one-reading
%                    quick answers] Q5). The per-class check lists base.name
%                    as lost; the whole-batch round trip lists it as that
%                    decision's accepted loss
%                    (testTheJrclustSettingsFileNameIsAnAcceptedLoss).
%     neuron_extracellular  converts and loses nothing (Decided by Jess Haley,
%                    2026-10-27): base.id is the waveform calculation's id
%                    ([every v1 id survives]; it was a known finding), and
%                    waveform_sample_times, stored as origin + spacing, equal
%                    the writer's (a:b)'/rate within one rounding step
%                    ([sample times equal within one rounding step]; it was a
%                    known finding). Its calculations are about the element's
%                    own entity ([neuron uses the sorted unit's cell]).
%   Every lost path is listed here exactly; nothing is invented or unplaced.
tests = functiontests(localfunctions);
end

function setup(testCase)
did2.convert.stimulusPresentationSpecs('reset');
testCase.addTeardown(@() did2.convert.stimulusPresentationSpecs('reset'));
end

% ===================== the writers' documents round trip =================

function testWriterOutputsRoundTrip(testCase)
% {label, batch (first: the document), carried?, known lost paths}
cases = { ...
    'hartley writer output', {hartley(), presentationOf(hartley())}, false, {}; ...
    'hartley corpus vintage', {hartleyVintage(), presentationOf(hartleyVintage())}, false, {}; ...
    'hartley without its presentation', {hartley()}, true, {}; ...
    'speed writer output', {speed()}, false, {}; ...
    'speed, converted shape', {speedOneFit()}, false, {}; ...
    'jrclust writer output', {jrclust()}, false, {'base.name'}; ...
    'jrclust with no name', {jrclustNoName()}, false, {}; ...
    'jrclust Soph vintage (ndi_document.name)', {jrclustNdiDocument()}, false, {'base.name'}; ...
    'neuron writer output', {neuron()}, false, {}; ...
    'neuron corpus vintage (no sorting output)', {neuronCorpusVintage()}, false, {}; ...
    'neuron with no waveform (kilosort)', {neuronNoWaveform()}, false, {}; ...
    'neuron with times but no waveform (jrclust)', {neuronTimesOnly()}, true, {}};
for k = 1:size(cases, 1)
    [label, batch, carried, known] = cases{k, :};
    out = runRaw(batch);
    verifyEmpty(testCase, out.quarantine, [label ': quarantined']);
    mine = own(out.migrated);
    r = did2.convert.roundtrip.check(batch{1}, mine);
    verifyGreaterThan(testCase, r.fields_inspected, 0, [label ': inspected nothing']);
    verifyEqual(testCase, r.carried, carried, [label ': carried?']);
    verifyEqual(testCase, sort(lostPaths(r)), sort(known), ...
        sprintf('%s: lost %s', label, describeLost(r)));
    verifyEmpty(testCase, r.invented, sprintf('%s: invented: %s', label, strjoin(r.invented, ', ')));
    verifyEmpty(testCase, r.unplaced, sprintf('%s: unplaced: %s', label, strjoin(r.unplaced, '; ')));
end
end

function testEveryWriterFieldOfAConvertedHartleyIsAccountedFor(testCase)
% the denominator is the writer's document: each leaf matched, restated,
% equivalent, not set or exempt, and the ones the fold turns on by name
v1 = hartley();
r = did2.convert.roundtrip.check(v1, own(runRaw({v1, presentationOf(v1)}).migrated));
accounted = [r.matched, r.restated, r.equivalent, r.not_set, r.exempt];
verifyEqual(testCase, numel(accounted), r.fields_inspected);
for p = {'ngrid.coordinates', 'ngrid.data_dim', 'ngrid.data_type', 'ngrid.data_size', ...
        'hartley_reverse_correlation.frameTimes', 'hartley_reverse_correlation.spiketimes', ...
        'hartley_reverse_correlation.hartley_numbers.KXV', ...
        'hartley_reverse_correlation.reconstruction_properties.T_coords', ...
        'hartley_reverse_correlation.stimulus_properties.rect', ...
        'hartley_calc.input_parameters.T', 'hartley_calc.depends_on(1).value', ...
        'reverse_correlation.method', 'files.file_info.locations.location', ...
        'app.version', 'depends_on(2).value', 'document_class.class_name'}
    verifyTrue(testCase, any(strcmp(p{1}, [r.matched, r.restated, r.equivalent])), ...
        sprintf('%s is not accounted for', p{1}));
end
end

function testCarriesCiteTheirRows(testCase)
verifyCarriedFor(testCase, {hartley()}, '[carry-040]');
% [Priebe fits are one function] (Jess Haley, 2026-10-27): the writer's three
% fit blocks are told apart by their constraints, so it converts; a fourth
% block no constraint tells apart still carries it
fourFits = speed();
fourFits.speed_tuning.fit_other = fourFits.speed_tuning.fit;
verifyCarriedFor(testCase, {fourFits}, '[carry-056] speed_tuning.fit');
% [ndi_document read as base] (Decided by Jess Haley, 2026-10-31): the Soph
% vintage converts (its block is read as `base`, and its name is not carried,
% [jrclust settings-file name dropped]); a block stating any other field
% `base` cannot hold still carries the document under carry-100
typed = jrclustNdiDocument();
typed.ndi_document.type = 'jrclust_clusters';
verifyCarriedFor(testCase, {typed}, ...
    '[carry-100] malformed: outside the NDI template, unplaced: ndi_document.type');
verifyCarriedFor(testCase, {neuronTimesOnly()}, ...
    'neuron_extracellular.waveform_sample_times (no mean_waveform');
end

function testAHartleyWithNoSubjectIsCarriedWithANote(testCase)
% [one folder, final classes only] (Decided by Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md): a hartley_calc naming no subject used to
% pass through silently (jCalculation hands it back unchanged); it is now
% carried whole as v1 with a `carried_as_v1` note ([passthrough stays v1])
v1 = hartley();
v1.depends_on(1).value = '';
verifyCarriedFor(testCase, {v1, presentationOf(hartley())}, ...
    'no element_id or subject_id, so no calculation subject');
end

function testAnyJrclustSettingsFileNameConverts(testCase)
% [jrclust settings-file name dropped] (Decided by Jess Haley, 2026-11-11,
% replacing [jrclust default name is notation] and [one-reading quick answers]
% Q5): the settings-file name is not carried, whatever its value. A name other
% than the writer's default no longer carries the document (it did, carry-106),
% nor does a Soph-vintage ndi_document.name that differs from base.name (it
% did, carry-100); each converts, and its only loss is base.name.
other = jrclust();
other.base.name = 'my_sort.prm';
conflicting = jrclustNdiDocument();
conflicting.base.name = 'other.prm';
cases = {'another name', other; 'ndi_document.name differs from base.name', conflicting};
for k = 1:size(cases, 1)
    [label, v1] = cases{k, :};
    out = runRaw({v1});
    verifyEmpty(testCase, out.quarantine, [label ': quarantined']);
    verifyFalse(testCase, isCarried(out, []), [label ': carried']);
    notes = out.summary.migration_notes;
    verifyFalse(testCase, isfield(notes, 'carried_as_v1'), [label ': a carried_as_v1 note']);
    verifyFalse(testCase, isfield(notes, 'v1_name_statement_carried'), ...
        [label ': counted as a named statement carried']);
    r = did2.convert.roundtrip.check(v1, own(out.migrated));
    verifyFalse(testCase, r.carried, [label ': carried?']);
    verifyEqual(testCase, lostPaths(r), {'base.name'}, sprintf('%s: lost %s', label, describeLost(r)));
    verifyEmpty(testCase, r.invented, [label ': invented']);
    verifyEmpty(testCase, r.unplaced, [label ': unplaced']);
end
% the migrator, called alone on the raw Soph vintage, converts it too
out = did2.convert.migrators_j.jrclust_clusters(conflicting);
verifyGreaterThan(testCase, numel(out), 1, 'the migrator carried the Soph vintage');
end

function testTheJrclustSettingsFileNameIsAnAcceptedLoss(testCase)
% [jrclust settings-file name dropped] (Jess Haley, 2026-11-11): the whole-batch
% round trip lists the name as an accepted loss, named and counted, not a
% failure: base.name, and the Soph vintage's ndi_document.name (compared as
% base.name). A document with no name lists nothing.
named = jrclust();
soph = jrclustNdiDocument();
soph.base.id = 'jc_2';
unnamed = jrclustNoName();
unnamed.base.id = 'jc_3';
bodies = {named, soph, unnamed};
out = runRaw(bodies);
verifyEmpty(testCase, out.quarantine, quarantineText(out));
r = did2.convert.roundtrip.wholeBatch(bodies, out);
verifyTrue(testCase, isfield(r.accepted_losses_by_name, 'jrclustSettingsFileName'), ...
    'the name is not listed as an accepted loss');
if isfield(r.accepted_losses_by_name, 'jrclustSettingsFileName')
    verifyEqual(testCase, r.accepted_losses_by_name.jrclustSettingsFileName, 2);
end
hits = r.accepted_losses(strcmp({r.accepted_losses.name}, 'jrclust settings file name'));
verifyEqual(testCase, sort({hits.source_id}), {'jc_1', 'jc_2'});
for k = 1:numel(hits)
    verifyEqual(testCase, hits(k).path, 'base.name');
    verifyEqual(testCase, hits(k).class_name, 'jrclust_clusters');
    verifyTrue(testCase, contains(hits(k).decision, '[jrclust settings-file name dropped]'));
end
for k = 1:numel(r.failures)
    if any(strcmp(r.failures(k).source_id, {'jc_1', 'jc_2', 'jc_3'}))
        verifyFalse(testCase, any(strcmp(r.failures(k).lost, 'base.name')), ...
            sprintf('%s lost base.name as a failure', r.failures(k).source_id));
    end
end
end

% ===================== the switch ======================================

function testTheSwitchListsTheFamily(testCase)
names = did2.convert.rawV1Classes();
for cls = {'neuron_extracellular', 'jrclust_clusters', 'hartley_calc', 'speedtuning_calc'}
    verifyTrue(testCase, any(strcmp(names, cls{1})), cls{1});
end
verifyEqual(testCase, did2.convert.rawV1Classes('speedtuning_calc'), 'speed_tuning_calc');
verifyFalse(testCase, any(strcmp(names, 'speed_tuning_calc')), ...
    'the migrator''s spelling is not the v1 name');
% INVERTED 2026-10-27 ([simple_calc carries as needs home], Jess Haley): it is
% read raw so that its carry is the untouched v1 source
verifyTrue(testCase, any(strcmp(names, 'simple_calc')), ...
    'simple_calc is read raw and carried (rawV1Classes)');
end

function testTheSpeedWriterSpellingReachesItsMigrator(testCase)
% the writer's `speedtuning_calc` reaches speed_tuning_calc through
% rawV1Classes' table (the rename pass found no migrator by that name, so the
% document passed through unconverted). The migrator's own spelling is no v1
% class: nothing routes it, so it is quarantined ([early migration pieces
% fixed] (1)); it reached the migrator only through the deleted rename pass.
v1 = speedOneFit();
raw = runRaw({v1});
names = cellfun(@(d) char(d.get('document_class.class_name')), raw.migrated, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(names, 'speed_tuning_calculation')), strjoin(names, ', '));
b = runRaw({respelled(v1, 'speed_tuning_calc')});
verifyEqual(testCase, b.summary.legacy_ndi_document.bodies_read_raw_v1, 0);
assertNumElements(testCase, b.quarantine, 1);
verifyEqual(testCase, b.quarantine(1).identifier, 'did2:convert:noMigrator');
end

function testTheOldSpikeWrappersAreGone(testCase)
% [early migration pieces fixed] (1): one migrator per class. The +migrators
% wrappers were never reached (each class has a +migrators_j migrator, and no
% v1 class names them as a superclass); calcCommon served only them.
for cls = {'hartley_calc', 'speed_tuning_calc', 'simple_calc', 'jrclust_clusters'}
    verifyEmpty(testCase, which(['did2.convert.migrators.' cls{1}]), ...
        sprintf('+migrators/%s.m is back', cls{1}));
    verifyNotEmpty(testCase, which(['did2.convert.migrators_j.' cls{1}]), ...
        sprintf('+migrators_j/%s.m is missing', cls{1}));
end
verifyEmpty(testCase, which('did2.convert.calcCommon'), 'calcCommon is back');
% the one superclass migrator hartley_calc met stays, for ontology_image
verifyNotEmpty(testCase, which('did2.convert.v1read.ngridBlock'));
end

function testTheConvertedDocumentsValidate(testCase)
% the converted documents pass the v2 schema (the corpus run validates too)
batches = {{hartley(), presentationOf(hartley())}, {speedOneFit()}, {jrclustNoName()}, {neuron()}, ...
    {neuronNoWaveform()}};
for k = 1:numel(batches)
    out = did2.convert.v1_to_v2(batches{k}, 'Validate', true, 'TargetVersion', 'did_v2');
    label = batches{k}{1}.document_class.class_name;
    verifyEmpty(testCase, out.quarantine, sprintf('%s: %s', label, quarantineText(out)));
    verifyGreaterThan(testCase, numel(out.migrated), 2, label);
end
end

% ===================== every field accounted for =========================

function testAFieldTheFoldDoesNotReadCarriesTheDocument(testCase)
v1 = neuron();
v1.neuron_extracellular.isolation_distance = 12.5;
verifyCarriedFor(testCase, {v1}, 'neuron_extracellular.isolation_distance');
v1 = neuron();
v1.app.license = 'MIT';
verifyCarriedFor(testCase, {v1}, 'app.license');
v1 = neuron();
v1.neuron_extracellular.cluster_index = 7.5;
verifyCarriedFor(testCase, {v1}, 'cluster_index (not one whole number)');
v1 = neuron();
v1.neuron_extracellular.quality_label = ' single';
verifyCarriedFor(testCase, {v1}, 'quality_label (surrounding spaces)');
v1 = jrclustNoName();
v1.jrclust_clusters.num_clusters = 12;
verifyCarriedFor(testCase, {v1}, 'jrclust_clusters.num_clusters');
v1 = jrclustNoName();
v1.depends_on(end + 1) = struct('name', 'sorting_parameters_id', 'value', 'sp_1');
verifyCarriedFor(testCase, {v1}, 'depends_on sorting_parameters_id');
% Decided by Jess Haley, 2026-10-27 [tuning stray fields are malformed]: a
% field outside the class's NDI template cites carry-100 ([fields outside the
% template are malformed]); a template field the writer writes with no v2 home
% (or whose value the fold cannot place) cites carry-056
v1 = hartley();
v1.hartley_reverse_correlation.window = [0 1];   % not in the template
verifyCarriedFor(testCase, {v1, presentationOf(v1)}, ...
    '[carry-100] malformed: outside the NDI template, unplaced: hartley_reverse_correlation.window');
v1 = hartley();
v1.ngrid.data_size = 4;   % a template field that does not restate the type
verifyCarriedFor(testCase, {v1, presentationOf(v1)}, '[carry-056] ngrid.data_size');
v1 = hartley();
v1.hartley_calc.log = 'a log';   % hartley_calc's template declares no log
verifyCarriedFor(testCase, {v1, presentationOf(v1)}, '[carry-100] malformed: outside the NDI template, unplaced: hartley_calc.log');
v1 = speedOneFit();
v1.speed_tuning.fit.Priebe_fit_note = 'x';   % not in speed_tuning.json
verifyCarriedFor(testCase, {v1}, '[carry-100] malformed: outside the NDI template, unplaced: speed_tuning.fit.Priebe_fit_note');
end

% ===================== a check that cannot fail proves nothing ===========

function testABrokenEmissionIsReportedLost(testCase)
% jrclust: the checksum in the body's notes changed
v1 = jrclustNoName();
docs = structs(runRaw({v1}).migrated);
for k = 1:numel(docs)
    if strcmp(docs{k}.document_class.class_name, 'opaque_body')
        % the free text ([one free-text field: notes])
        docs{k} = did2.unittest.helpers.withField(docs{k}, 'data_body', 'notes', ...
            'JRCLUST results (res_mat_MD5_checksum: 0)');   % either layout
    end
end
r = did2.convert.roundtrip.check(v1, docs);
verifyFalse(testCase, r.ok);
verifyEqual(testCase, lostPaths(r), {'jrclust_clusters.res_mat_MD5_checksum'});

% neuron: one waveform sample changed
v1 = neuron();
docs = structs(runRaw({v1}).migrated);
for k = 1:numel(docs)
    if isfield(docs{k}, 'voltage')
        v = did2.unittest.helpers.valueCell(docs{k});
        % the new numeric shape: the waveform is ONE cell whose source_numeric
        % is the array (plan section 8, answer 4); sample 3 changed
        if iscell(v)
            v{1}.source_numeric(3) = v{1}.source_numeric(3) + 1;
        else
            v(1).source_numeric(3) = v(1).source_numeric(3) + 1;
        end
        docs{k} = did2.unittest.helpers.withValueCell(docs{k}, v, 'voltage');   % either layout
    end
end
r = did2.convert.roundtrip.check(v1, docs);
verifyTrue(testCase, any(strcmp(lostPaths(r), 'neuron_extracellular.mean_waveform')));

% hartley: the spike-time body dropped
v1 = hartley();
docs = structs(own(runRaw({v1, presentationOf(v1)}).migrated));
keep = true(1, numel(docs));
for k = 1:numel(docs)
    % the spike-time body: one dimension, time (the planes have three, the
    % hartley numbers one, "frame")
    if strcmp(docs{k}.document_class.class_name, 'sampled_body')
        ax = did2.unittest.helpers.axesOf(docs{k});
        keep(k) = ~(isscalar(ax) && strcmp(char(ax.term.name), 'time'));
    end
end
r = did2.convert.roundtrip.check(v1, docs(keep));
verifyEqual(testCase, lostPaths(r), {'hartley_reverse_correlation.spiketimes'});
end

function testADifferentSourceIsReportedLost(testCase)
v1 = hartley();
out = runRaw({v1, presentationOf(v1)});
v1.ngrid.coordinates(1) = 99;
v1.hartley_reverse_correlation.stimulus_properties.fps = 60;
r = did2.convert.roundtrip.check(v1, own(out.migrated));
verifyFalse(testCase, r.ok);
verifyEqual(testCase, sort(lostPaths(r)), ...
    {'hartley_reverse_correlation.stimulus_properties.fps', 'ngrid.coordinates'});
end

function testAnUnplacedDocumentFailsTheRoundTrip(testCase)
v1 = neuron();
out = runRaw({v1});
extra = runRaw({jrclustNoName()}).migrated;
r = did2.convert.roundtrip.check(v1, [out.migrated, extra(2)]);
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
end

% ===================== a calculation re-framed by its inputs' epoch =========

function testACalculationReframedByItsInputsEpochLeavesItsSessionTimePlaced(testCase)
% Decided by Jess Haley, 2026-12-27 [a calculation's time is its data's
% extent] (did-schema did_v2_go_forward_class_audit.md): the batch pass
% did2.convert.resolveCalculationTimes re-points a calculation that pass 1
% framed "during the session" (jCalculation, jSessionAnchor) at its inputs'
% epoch; the session's time stays in the batch, and it is one of the
% documents pass 1 recorded for the source. The inverse places it: it holds
% nothing of the v1 calculator but its session. On V2 901937b7 every
% re-framed calculator read "emitted document N (relative_time_reference)
% has no role" (test-corpus run 52714245582, test-soph-corpus run
% 52714248946). A time that is not the session's still needs a role.
v1 = jrclustNoName();
out = runRaw({v1});
verifyEmpty(testCase, out.quarantine, quarantineText(out));
docs = structs(out.migrated);
ids = cellfun(@(d) char(did2.document.idOf(d)), docs, 'UniformOutput', false);
iCalc = find(strcmp(ids, v1.base.id));
assertNumElements(testCase, iCalc, 1, 'premise: the calculation keeps the v1 id');
sessionTimeId = edgeValue(docs{iCalc}, 'time_reference_id');
assertNumElements(testCase, find(strcmp(ids, sessionTimeId)), 1, ...
    'premise: the calculation names the session time emitted with it');
r = did2.convert.roundtrip.check(v1, docs);
assertEmpty(testCase, r.unplaced, ['premise: clean before the pass: ' strjoin(r.unplaced, '; ')]);
% the pass's re-pointing: the calculation now names its inputs' epoch's time
epochTime = asStruct(did2.convert.epochDuringTime('epoch_1', v1.base.session_id));
docs{iCalc} = withEdge(docs{iCalc}, 'time_reference_id', ...
    char(did2.document.idOf(epochTime)));
assertEqual(testCase, edgeValue(docs{iCalc}, 'time_reference_id'), ...
    char(did2.document.idOf(epochTime)), 'premise: the calculation was re-pointed');
r = did2.convert.roundtrip.check(v1, docs);
verifyEmpty(testCase, r.unplaced, strjoin(r.unplaced, '; '));
verifyEmpty(testCase, lostPaths(r), describeLost(r));
verifyTrue(testCase, r.ok, 'the re-framed calculator round trips');
% control: a time that is not the session's (another epoch's) has no role
other = asStruct(did2.convert.epochDuringTime('epoch_2', v1.base.session_id));
r = did2.convert.roundtrip.check(v1, [reshape(docs, 1, []), {other}]);
verifyFalse(testCase, r.ok, 'a time that is not the session''s is unplaced');
verifyNotEmpty(testCase, r.unplaced);
end

% ===================== helpers =========================================

function out = runRaw(batch)
out = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
end

function s = asStruct(d)
s = d;
if isa(d, 'did2.document')
    s = d.toStruct();
end
end

function v = edgeValue(doc, name)
% the id DOC's one depends_on edge NAME names ('' when none), read as the
% inverses read it (private/edgeIds: did2.convert.v1read.readDependsOn, which
% takes every key spelling of the target: value, id, document_id)
v = '';
deps = did2.convert.v1read.readDependsOn(doc, 'Name', ['^' name '$']);
if isscalar(deps)
    v = char(deps.document_id);
end
end

function doc = withEdge(doc, name, value)
% DOC with its depends_on edge NAME set to VALUE, in whichever key spelling
% the edge already has (as did2.convert.resolveCalculationTimes repointTime)
deps = doc.depends_on;
wasCell = iscell(deps);
if ~wasCell; deps = num2cell(reshape(deps, 1, [])); end
for k = 1:numel(deps)
    e = deps{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), name)
        continue;
    end
    for f = {'document_id', 'value', 'id'}
        if isfield(e, f{1}) && (ischar(e.(f{1})) || isstring(e.(f{1}))) && ~isempty(e.(f{1}))
            e.(f{1}) = value;
        end
    end
    deps{k} = e;
end
if wasCell
    doc.depends_on = deps;
else
    doc.depends_on = [deps{:}];
end
end

function docs = own(migrated)
% the documents emitted for the first source: every one but a passed-through
% stimulus_presentation (the batch's other member)
keep = cellfun(@(d) ~strcmp(char(d.get('document_class.class_name')), 'stimulus_presentation'), migrated);
docs = migrated(keep);
end

function tf = isCarried(out, v1)
docs = own(out.migrated);
tf = isscalar(docs) && strcmp(char(docs{1}.get('document_class.schema_version')), 'did_v1');
if tf && ~isempty(v1)
    s = docs{1}.toStruct();
    s.document_class = rmfield(s.document_class, 'schema_version');
    tf = isequaln(s, v1);
end
end

function verifyCarriedFor(testCase, batch, part)
out = runRaw(batch);
v1 = batch{1};
label = sprintf('%s (%s)', v1.document_class.class_name, part);
verifyEmpty(testCase, out.quarantine, label);
verifyTrue(testCase, isCarried(out, v1), [label ': not carried as the untouched v1 source']);
notes = out.summary.migration_notes;
assertTrue(testCase, isfield(notes, 'carried_as_v1'), [label ': no carried_as_v1 note']);
d = strjoin(cellstr(notes.carried_as_v1.distinct_details), ' || ');
verifyTrue(testCase, contains(d, part), sprintf('%s: the note does not name it: %s', label, d));
end

function p = lostPaths(r)
p = {};
if ~isempty(r.lost)
    p = {r.lost.path};
end
end

function s = describeLost(r)
s = strjoin(lostPaths(r), '; ');
end

function c = structs(docs)
c = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
end

function s = quarantineText(out)
s = strjoin(arrayfun(@(q) sprintf('%s|%s|%s', q.class_name, q.identifier, q.reason), ...
    out.quarantine, 'UniformOutput', false), '; ');
end

function d = writerOutput(file)
thisDir = fileparts(mfilename('fullpath'));
d = jsondecode(fileread(fullfile(fileparts(thisDir), 'fixtures', 'ndi_writer_outputs', file)));
end

function v1 = hartley()
% ndi.calc.vis.hartley's own stored output, verbatim
v1 = writerOutput('hartley_calc.mock.1.json');
end

function v1 = hartleyVintage()
% the shape corpus 20211116 holds: class version 1, the app named
% 'ndi.calc.vis.hartley_calc' (an earlier writer)
v1 = hartley();
v1.document_class.class_version = 1;
v1.app.name = 'ndi.calc.vis.hartley_calc';
end

function p = presentationOf(v1)
% the stimulus_presentation the calculation names, with the generator settings
% its stimulus_properties copy (the measured key pairs, hartley_calc.m), and
% settings the copy does not carry beside them
sp = v1.hartley_reverse_correlation.stimulus_properties;
p = struct();
p.document_class = struct('class_name', 'stimulus_presentation', 'class_version', 1, ...
    'superclasses', struct('definition', {'$NDIDOCUMENTPATH/base.json'}));
p.depends_on = struct('name', 'stimulus_element_id', 'value', 'stim_1');
p.base = struct('id', v1.depends_on(2).value, 'session_id', v1.base.session_id, ...
    'name', '', 'datestamp', v1.base.datestamp);
p.stimulus_presentation = struct('presentation_order', 1, 'stimuli', struct('parameters', struct( ...
    'rect', sp.rect, 'windowShape', 0, 'distance', 30, 'M', sp.M, 'K_absmax', sp.K_max, ...
    'L_absmax', sp.L_max, 'sfmax', sp.sf_max, 'contrast', 1, 'chromhigh', sp.color_high, ...
    'chromlow', sp.color_low, 'background', 0.5, 'fps', sp.fps)));
end

function v1 = speed()
% ndi.calc.vis.speed_tuning's own stored output, verbatim
v1 = writerOutput('speedtuning_calc.mock.1.json');
end

function v1 = speedOneFit()
% the writer's document with one fit block (the "converted shape")
v1 = speed();
v1.speed_tuning = rmfield(v1.speed_tuning, {'fit_no_speed', 'fit_fullspeed'});
end

function s = respelled(v1, name)
s = v1;
old = s.document_class.class_name;
s.document_class.class_name = name;
s.document_class.property_list_name = name;
s.(name) = s.(old);
s = rmfield(s, old);
end

function app = jrclustApp()
% jrclust/probe.m appStruct
app = struct('name', 'JRCLUST to ndi.fun.probe.import.jrclust', 'version', '4.1.0', ...
    'url', 'https://github.com/VH-Lab/JRCLUST', 'os', 'GLNXA64', 'os_version', '', ...
    'interpreter', 'MATLAB', 'interpreter_version', '24.2');
end

function dc = stampOf(path, cls)
dc = struct('definition', ['$NDIDOCUMENTPATH/' path cls '.json'], ...
    'validation', ['$NDISCHEMAPATH/' path cls '_schema.json'], ...
    'class_name', cls, 'property_list_name', cls, 'class_version', 1, ...
    'superclasses', struct('definition', {'$NDIDOCUMENTPATH/base.json', '$NDIDOCUMENTPATH/app.json'}));
end

function d = jrclust()
% jrclust/probe.m: ndi.document('jrclust_clusters', 'app', appStruct,
% 'base.session_id', S.id(), 'base.name', options.prmName,
% 'jrclust_clusters.res_mat_MD5_checksum', md5Value), then element_id
d = struct();
d.document_class = stampOf('apps/jrclust/', 'jrclust_clusters');
d.depends_on = struct('name', 'element_id', 'value', 'probe_1');
d.base = struct('id', 'jc_1', 'session_id', 'sess_1', 'name', 'jrclust.prm', ...
    'datestamp', '2026-08-27T00:22:18.600Z');
d.app = jrclustApp();
d.jrclust_clusters = struct('res_mat_MD5_checksum', '0cc175b9c0f1b6a831c399e269772661');
d = jsondecode(jsonencode(d));
end

function d = jrclustNoName()
% the writer's document with base.name empty (the writer names it from its
% `prmName` option, 'jrclust.prm' by default)
d = jrclust();
d.base.name = '';
end

function d = jrclustNdiDocument()
% the Soph vintage: an ndi_document block naming the parameter file beside
% `base`, whose name is empty, and an empty app block
d = jrclust();
d.base.name = '';
d.ndi_document = struct('name', 'jrclust.prm');
f = fieldnames(d.app);
for k = 1:numel(f); d.app.(f{k}) = ''; end
end

function d = neuron()
% jrclust/probe.m: the neuron_extracellular of one unit (addMultiple sets
% element_id; spike_clusters_id is the jrclust_clusters document)
d = struct();
d.document_class = stampOf('neuron/', 'neuron_extracellular');
d.depends_on = struct('name', {'element_id', 'spike_clusters_id'}, 'value', {'neuron_el_1', 'jc_1'});
d.base = struct('id', 'ne_1', 'session_id', 'sess_1', 'name', '', ...
    'datestamp', '2026-08-27T00:22:18.600Z');
d.app = jrclustApp();
meanWf = reshape(sin(1:(21 * 4)) * 100, 21, 4);
ne = struct();
ne.number_of_samples_per_channel = max(size(meanWf, 1), 1);
ne.number_of_channels = max(size(meanWf, 2), 1);
ne.mean_waveform = meanWf;
ne.waveform_sample_times = (-5:15)' / 20000;   % (evtWindowSamp(1):evtWindowSamp(2))'/sampleRate
ne.cluster_index = 7;
ne.quality_number = 1;
ne.quality_label = 'single';
d.neuron_extracellular = ne;
d = jsondecode(jsonencode(d));
end

function d = neuronCorpusVintage()
% the 20211116 / Soph vintage: spike_clusters_id declared and empty, a
% multi-unit, quality 4
d = neuron();
d.depends_on(2).value = '';
d.neuron_extracellular.quality_number = 4;
d.neuron_extracellular.quality_label = 'multi';
end

function d = neuronNoWaveform()
% +kilosort/probe.m when waveform_source is not 'templates': meanWf = [],
% wst = [], counts max(size([],k),1) = 1
d = neuron();
d.neuron_extracellular.mean_waveform = [];
d.neuron_extracellular.waveform_sample_times = [];
d.neuron_extracellular.number_of_samples_per_channel = 1;
d.neuron_extracellular.number_of_channels = 1;
end

function d = neuronTimesOnly()
% jrclust/probe.m when the results hold no mean waveform: meanWf = [] but the
% times are the parameter file's window
d = neuronNoWaveform();
d.neuron_extracellular.waveform_sample_times = (-5:15)' / 20000;
end
