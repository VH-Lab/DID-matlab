function tests = testResolveEpochProbemap
%TESTRESOLVEEPOCHPROBEMAP The #66 epochprobemap fold, ALL THREE increments.
%
%   STATUS: WRITTEN 2026-08-21, NEVER EXECUTED HERE. This container has no MATLAB
%   -- `command -v matlab octave octave-cli` prints nothing -- so not one line
%   below has been run; the quick gate (test-migrators-quick.yml) is the first
%   thing that will have an opinion about it.
%
%   WHAT IS UNDER TEST: did2.convert.resolveEpochProbemap decomposes an ingested
%   epoch's serialized `epochprobemap` into one epoch-scoped
%   `<modality>_observation` per probe row, anchored to the minted `epoch`
%   document via a shared 'during' relative_reference, and:
%     1  (observation) attributes each to its subject + instrument;
%     2  (device half) splits the row's devicestring into an acquisition_system_id
%        edge + a grouped `channels` field;
%     3  (retire) retires the source epochfiles_ingested, guarded on
%        filenavigator_id + a resolved epoch + every row with a home + every
%        original file on a surviving by-location body (no ingestion_manifest
%        is written since [ingested epochs keep their source files], Jess
%        Haley, 2026-12-29);
%   and RETIRES #30's coarse session observation for a probe, matched on the
%   (subject, instrument, class) TRIPLE so a spike-sorted probe's neuron trains
%   (same instrument, different subject) are left intact.
%
%   THE FIXTURES ARE BUILT FROM THE WRITER, never from a DID-side schema (the
%   ground-truth rule): the probemap string is the exact tab-delimited shape NDI
%   origin/main +ndi/+epoch/epochprobemap_daqsystem.serialize() emits, and the
%   element / subject / ingested / session bodies reproduce the NDI templates the
%   recording-observation and epoch-mint tests already drive. Shapes are copied
%   from testEpochProbemapMeasurement.m so the two cannot drift.
%
%   THE CHAIN IS THE REAL ONE: v1_to_v2 -> epochMint -> resolveEpochProbemap,
%   in the order the corpus harness composes it. epochMint mints the `epoch`
%   documents this pass anchors to, exactly as in production.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
end

% ===================== harness =========================================

function [out, rep] = decompose(v1)
%DECOMPOSE Pass 1, then the batch chain up to and including this pass. Validation
%   is ON for this pass so the minted observations and
%   anchors are checked against the real V_eta schema. Each v1 rig gets the
%   navigator and reader it names (did2.unittest.helpers.withStatedRigParts),
%   so it is stated: its `device` entity keeps the daqsystem's id.
v1 = did2.unittest.helpers.withStatedRigParts(v1);
% the sorted units below are labelled single units by their sorting run:
% [sorted units are cells or groups] (Jess Haley, 2026-10-26); an unlabelled
% one is a Group ([an unlabelled unit is a group])
labels = {'el_neuron', 'single', 'el_neuron_x', 'single', 'el_neuron_u', 'single', ...
    'el_neuron_u2', 'single', 'el_neuron_q', 'single', 'el_neuron2', 'single'};
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'UnitQualityLabels', labels);
out = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
[out, rep] = did2.convert.resolveEpochProbemap(out, 'Validate', true, ...
    'TargetVersion', 'did_v2');
end

% ===================== the headline decomposition =====================

function testTwoObservationsMintedOneRowRefusedAndObservesRetired(testCase)
% RENAMED 2026-10-21 from testTwoObservationsMintedOneRowRefusedAndTheHash30ObsRetired.
% Pass 1 no longer emits the session-wide "#30" observation (Jess Haley,
% 2026-10-21: one observation per element PER EPOCH, its epoch files as data
% bodies), so there is no #30 observation to retire: session30_observations_retired
% is now 0. What pass 1 leaves instead is the loose `observes` relation (el_1
% observes specimen_1), and THAT is what this pass retires once an observation
% carries el_1 as instrument_id. Each observation is `data_body` true. The
% fixture names no file (only `epochid://`), so the epoch is counted
% epochs_no_file_named and no body is minted.
% UPDATED for did-schema #88. Two of three rows decompose (the third names a
% subject not in the batch); the observations are of the specimen, anchored at
% the minted epoch, with the probe as instrument where it resolves (the
% fixture's rows name no devicestring, so nothing is wired). NEW ON #88: the
% ingestion_manifest has no epochprobemap slot (#73 item 39), so the source is
% renamed ONLY when every row decomposed; here one did not, so the
% epochfiles_ingested passes through intact (rename_skipped_rows_without_home).
subj = subjectBody('specimen_1', 'sess_1', 'L');
el   = elementBody('el_1', 'sess_1', 'tet', '1', 'n-trode', 1, 'specimen_1');
ing  = ingestedWithRows('ing_1', 'sess_1', 't00001', { ...
    {'tet', '1', 'n-trode', 'L'}, ...
    {'tet', '2', 'n-trode', 'L'}, ...
    {'tet', '3', 'n-trode', 'x@lab'}});
[out, rep] = decompose({sessionBody('sd_1', 'sess_1', 'ref'), subj, el, ing});

verifyTrue(testCase, rep.ran);
verifyEqual(testCase, rep.epochfiles_ingested_seen, 1);
verifyEqual(testCase, rep.refused_no_epoch, 0);
verifyEqual(testCase, rep.probe_rows_total, 3);
verifyEqual(testCase, rep.rows_no_subjectstring, 0);
verifyEqual(testCase, rep.refused_no_subject, 1);
verifyEqual(testCase, rep.rows_unresolved_modality, 0);
verifyEqual(testCase, rep.rows_stimulator, 0);
verifyEqual(testCase, rep.observations_emitted, 2);
verifyEqual(testCase, rep.instrument_resolved, 1);
verifyEqual(testCase, rep.instrument_omitted, 1);
verifyEqual(testCase, rep.epoch_anchors_minted, 1);
verifyEqual(testCase, rep.session30_observations_retired, 0);   % none emitted by pass 1 now
verifyEqual(testCase, rep.retire_skipped_ambiguous, 0);
verifyEqual(testCase, rep.fold_quarantined, 0);
% INVERTED 2026-11-27 for [no observes relation in v2] (Jess Haley,
% 2026-11-26): pass 1 writes no `observes`, so none is retired (it was 1);
% the specimen is on the observation (control below)
verifyEqual(testCase, rep.observes_retired, 0);
verifyEmpty(testCase, relationsNamed(out, 'observes'), 'an `observes` relation is in the batch');
obsRows = bodiesNamed(out, 'migrated_probemap_observation');
verifyTrue(testCase, any(cellfun(@(o) strcmp(depVal(o, 'instrument_id'), 'el_1') ...
    && strcmp(depVal(o, 'entity_id'), 'specimen_1'), obsRows)), ...
    'no observation names el_1 as instrument and specimen_1 as entity');
verifyEqual(testCase, rep.epochs_with_observations, 1);
verifyEqual(testCase, rep.epochs_no_file_named, 1);
verifyEqual(testCase, rep.bodies_by_location + rep.bodies_from_archive, 0);
verifyEqual(testCase, rep.device_strings_seen, 2);
verifyEqual(testCase, rep.device_acqsystem_unresolved, 2);
verifyEqual(testCase, rep.device_acqsystem_resolved, 0);
verifyEqual(testCase, rep.device_channels_parsed, 2);
verifyEqual(testCase, rep.manifests_renamed, 0);
verifyEqual(testCase, rep.rename_skipped_rows_without_home, 1);
verifyEqual(testCase, rep.rename_quarantined, 0);
verifyEqual(testCase, [rep.epochfiles_retire_candidates, rep.epochfiles_retired], [0 0]);
refused = rep.rows_no_subjectstring + rep.refused_no_subject;
deferred = rep.rows_unresolved_modality + rep.rows_image_deferred;
verifyEqual(testCase, rep.probe_rows_total, ...
    rep.observations_emitted + rep.manipulations_emitted + refused + deferred);

obs = bodiesNamed(out, 'migrated_probemap_observation');
verifyEqual(testCase, numel(obs), 2);
anchorIds = {};
withInstrument = 0;
for i = 1:numel(obs)
    b = obs{i};
    verifyEqual(testCase, char(did2.unittest.helpers.classKey(b)), 'observation+voltage');
    verifyTrue(testCase, did2.unittest.helpers.valueIsExternal(b));   % its value is the epoch's files
    verifyEqual(testCase, depVal(b, 'entity_id'), 'specimen_1');
    tr = depVal(b, 'time_reference_id');
    verifyNotEmpty(testCase, tr);
    anchorIds{end+1} = tr; %#ok<AGROW>
    inst = depVal(b, 'instrument_id');
    if ~isempty(inst)
        verifyEqual(testCase, inst, 'el_1');   % the RESOLVED probe-subject
        withInstrument = withInstrument + 1;
    end
    % the rows' rig has no daqsystem in this batch, so there is no system to
    % name and no parent to wire the channels (ai11-14) to ([probe wiring is a
    % relation], Jess Haley 2026-11-01): they stay on the carried v1 document
    verifyEmpty(testCase, depVal(b, 'acquisition_system_id'));
    verifyEmpty(testCase, channelsOf(out, b));
end
verifyEqual(testCase, rep.rows_unwirable, 2);
verifyEqual(testCase, rep.wiring_relations_minted, 0);
verifyEqual(testCase, withInstrument, 1);
verifyEqual(testCase, numel(unique(anchorIds)), 1);
anchors = bodiesNamed(out, 'migrated_probemap_epoch_anchor');
verifyEqual(testCase, numel(anchors), 1);
a = anchors{1};
verifyEqual(testCase, did2.document.idOf(a), anchorIds{1});
verifyEqual(testCase, char(a.relative_time_reference.value.relation.name), 'intervalDuring');
epochs = bodiesOfClass(out, 'epoch');
verifyEqual(testCase, numel(epochs), 1);
verifyEqual(testCase, depVal(a, 'referent_id'), did2.document.idOf(epochs{1}));
verifyEqual(testCase, numel(bodiesNamed(out, 'migrated_recording_observation')), 0);
% the source passes through intact: its third row has no home on #88
verifyEqual(testCase, numel(bodiesOfClass(out, 'ingestion_manifest')), 0);
src = bodiesOfClass(out, 'epochfiles_ingested');
verifyEqual(testCase, numel(src), 1);
verifyEqual(testCase, src{1}.epochfiles_ingested.epochprobemap, ...
    ing.epochfiles_ingested.epochprobemap);
end


% ===================== the triple key resolves patch/sharp ===============

function testABarePatchOrSharpRowIsCarriedNotGuessed(testCase)
% INVERTS testAPatchRowShareOneFileBodyAndRetireObserves (renamed 2026-10-21
% from testAPatchElementRetiresBOTHClassesViaTheTripleKey), which pinned TWO
% observations (voltage + current) for one bare `patch` row. Code audit batch
% 1 (C13) (Jess Haley, 2026-11-26, under [one correct reading]): a recording
% holds one quantity per channel and the type does not say which is which,
% so a bare `patch` or `sharp` row is unresolved: it writes nothing, and its
% epoch's v1 epochfiles_ingested is carried whole, untouched. (The element
% kept its `observes` until [no observes relation in v2], Jess Haley,
% 2026-11-26; pass 1 writes none, so none is retired either way.) Since
% [element type not rebuilt carries the element] (Jess Haley, 2026-11-30,
% VH-Lab/DID-matlab#486) the element is carried whole too (carry-181): with
% no recording, kind and mode cannot rebuild its word. Its control is
% testAProbeWhoseRowsDoNotRebuildTheWordIsCarried's patch-Vm element.
for ty = {'patch', 'sharp'}
    subj = subjectBody('specimen_2', 'sess_2', 'L');
    el   = elementBody('el_2', 'sess_2', 'pat', '1', ty{1}, 1, 'specimen_2');
    ing  = ingestedWithRows('ing_2', 'sess_2', 't00002', { ...
        {'pat', '1', ty{1}, 'L'}}, {'/data/t00002/cell.abf'});
    [out, rep] = decompose({sessionBody('sd_2', 'sess_2', 'ref'), subj, el, ing});
    verifyEqual(testCase, rep.probe_rows_total, 1, ty{1});
    verifyEqual(testCase, rep.rows_unresolved_modality, 1, ty{1});
    verifyEqual(testCase, rep.observations_emitted, 0, ty{1});
    verifyEqual(testCase, rep.observes_retired, 0, ty{1});
    verifyEqual(testCase, rep.rename_skipped_rows_without_home, 1, ty{1});
    verifyEqual(testCase, numel(bodiesNamed(out, 'migrated_probemap_observation')), 0, ty{1});
    verifyEqual(testCase, numel(bodiesOfClass(out, 'opaque_body')), 0, ty{1});
    src = bodiesOfClass(out, 'epochfiles_ingested');
    verifyEqual(testCase, numel(src), 1, ty{1});
    verifyEqual(testCase, src{1}.epochfiles_ingested.epochprobemap, ...
        ing.epochfiles_ingested.epochprobemap, ty{1});
    verifyTrue(testCase, any(strcmp(carriedIds(out), 'el_2')), [ty{1} ': element not carried']);
    verifyEqual(testCase, rep.elements_carried_type_not_rebuilt, 1, ty{1});
end
end

function testAnEventRowIsNotAStimulator(testCase)
% Code audit batch 1 (C13): an `event` row (a lick or TTL line) was read as a
% stimulator and wrote a Stimulator manipulation or a stimulator wiring; it is
% now unresolved, and its epoch's v1 document is carried whole.
subj = subjectBody('specimen_ev', 'sess_ev', 'L');
el   = elementBody('el_ev', 'sess_ev', 'lick', '1', 'event', 1, 'specimen_ev');
ing  = ingestedWithRows('ing_ev', 'sess_ev', 't000ev', {{'lick', '1', 'event', 'L'}});
[out, rep] = decompose({sessionBody('sd_ev', 'sess_ev', 'ref'), subj, el, ing});
verifyEqual(testCase, rep.rows_unresolved_modality, 1);
verifyEqual(testCase, rep.rows_stimulator, 0);
verifyEqual(testCase, rep.manipulations_emitted, 0);
verifyEqual(testCase, numel(bodiesNamed(out, 'migrated_probemap_manipulation')), 0);
verifyEqual(testCase, numel(bodiesOfClass(out, 'epochfiles_ingested')), 1);
end

function testAVoltageIsAFOAndACurrentIsNCIT(testCase)
% [voltage AFO, current NCIT] (Jess Haley, 2026-11-03): the recording
% observation's variable for a voltage is AFO:AFR_0001916 "voltage" and for a
% current NCIT:C48434 "Electrical Current", written by node. UPDATED
% 2026-11-26: driven by a patch-Vm and a patch-I row (a bare `patch` row is
% no longer recorded, C13).
subj = subjectBody('specimen_v', 'sess_v', 'L');
elV  = elementBody('el_vv', 'sess_v', 'patv', '1', 'patch-Vm', 1, 'specimen_v');
elI  = elementBody('el_vi', 'sess_v', 'pati', '1', 'patch-I', 1, 'specimen_v');
ing  = ingestedWithRows('ing_v', 'sess_v', 't0000v', { ...
    {'patv', '1', 'patch-Vm', 'L'}, {'pati', '1', 'patch-I', 'L'}});
[out, ~] = decompose({sessionBody('sd_v', 'sess_v', 'ref'), subj, elV, elI, ing});
obs = bodiesNamed(out, 'migrated_probemap_observation');
verifyEqual(testCase, numel(obs), 2);
got = sort(cellfun(@(b) [char(did2.document.blockOf(b, 'statement').variable.node) '|' char(did2.document.blockOf(b, 'statement').variable.name)], ...
    obs, 'UniformOutput', false));
verifyEqual(testCase, got, sort({'AFO:AFR_0001916|voltage', 'NCIT:C48434|Electrical Current'}));
end

function testASorterOutputIsAClusteredDataSet(testCase)
% [term picks batch 1] (2) (Jess Haley, 2026-11-03): a spike sorter output's
% variable is OBI:0000648 "clustered data set"; the pass still finds it as
% the sorter (sorter_calculations_seen)
subj = subjectBody('specimen_cd', 'sess_cd', 'L');
el   = elementBody('el_cd', 'sess_cd', 'tet', '1', 'n-trode', 1, 'specimen_cd');
ing  = ingestedWithRows('ing_cd', 'sess_cd', 't00cd', {{'tet', '1', 'n-trode', 'L'}});
jc   = jrclustV1('jc_cd', 'sess_cd', 'el_cd');
[out, rep] = decompose({sessionBody('sd_cd', 'sess_cd', 'ref'), subj, el, ing, jc});
verifyEqual(testCase, rep.sorter_calculations_seen, 1);
calc = docById(out, 'jc_cd');
assertNotEmpty(testCase, calc);
verifyEqual(testCase, char(did2.document.blockOf(calc, 'statement').variable.node), 'OBI:0000648');
verifyEqual(testCase, char(did2.document.blockOf(calc, 'statement').variable.name), 'clustered data set');
end

function testASpikeSortedProbeGetsOnlyItsOwnEpochObservation(testCase)
% RENAMED 2026-10-21 from testASpikeSortedProbeRetiresOnlyItsOwnDirectRecording.
% Pass 1 now emits no observation for EITHER element (the probe's is per
% epoch, minted here; the neuron's spike train waits on an open question about
% its element_epoch body), so the probe row yields one voltage observation and
% nothing about the neuron is touched.
subj = subjectBody('specimen_sp', 'sess_sp', 'L');
elP  = elementBody('el_probe', 'sess_sp', 'tet', '1', 'n-trode', 1, 'specimen_sp');
elN  = derivedElementBody('el_neuron', 'sess_sp', 'n1', 'spikes', 'el_probe', 'specimen_sp');
ing  = ingestedWithRows('ing_sp', 'sess_sp', 't00sp', { ...
    {'tet', '1', 'n-trode', 'L'}});
[out, rep] = decompose({sessionBody('sd_sp', 'sess_sp', 'ref'), subj, elP, elN, ing});
verifyEqual(testCase, rep.observations_emitted, 1);
verifyEqual(testCase, rep.session30_observations_retired, 0);
% 0, was 1: no `observes` since [no observes relation in v2] (INVERTED 2026-11-27)
verifyEqual(testCase, rep.observes_retired, 0);
verifyEqual(testCase, numel(bodiesNamed(out, 'migrated_recording_observation')), 0);
obs = bodiesNamed(out, 'migrated_probemap_observation');
verifyEqual(testCase, depVal(obs{1}, 'instrument_id'), 'el_probe');
end

% ===================== the epoch's files as bodies (2026-10-21) =========

function testAGzippedFileBodyStatesItsCompression(testCase)
% Jess Haley, 2026-10-21 ("a"): a data body's `compression` is 'gzip' when the
% file name ends in .tgz or .gz, and is left empty otherwise.
subj = subjectBody('specimen_z', 'sess_z', 'L');
el   = elementBody('el_z', 'sess_z', 'pat', '1', 'patch-Vm', 1, 'specimen_z');
ing  = ingestedWithRows('ing_z', 'sess_z', 't00009', { ...
    {'pat', '1', 'patch-Vm', 'L'}}, {'/data/t00009/seg.nbf.tgz', '/data/t00009/cell.abf'});
[out, rep] = decompose({sessionBody('sd_z', 'sess_z', 'ref'), subj, el, ing});
verifyEqual(testCase, rep.bodies_quarantined, 0);
bodies = bodiesOfClass(out, 'opaque_body');
verifyEqual(testCase, numel(bodies), 2);
seen = 0;
for i = 1:numel(bodies)
    db = did2.document.blockOf(bodies{i}, 'data_body');
    hasComp = isfield(db, 'compression') && ~isempty(db.compression);
    switch char(db.(did2.schema.renamedField('data_body', 'filename')))
        case 'seg.nbf.tgz'
            verifyTrue(testCase, hasComp, 'a .tgz file body states its compression');
            % either shape: the char, or the {term, parameters} block
            % ([compression block and empty levels] (1))
            if hasComp; verifyEqual(testCase, did2.build.compressionCodec(db.compression), 'gzip'); end
            seen = seen + 1;
        case 'cell.abf'
            verifyFalse(testCase, hasComp, 'an uncompressed file leaves compression empty');
            seen = seen + 1;
    end
end
verifyEqual(testCase, seen, 2, 'both file bodies inspected');
end

function testTwoProbesInOneFileShareItsBodyAndEachKeepsItsChannels(testCase)
% Jess Haley, 2026-10-21: an opaque_body per epoch file, SHARED by the
% electrodes recorded in it, with the channel map. Two n-trodes on different
% channels of one Intan file -> one body per named file (the .rhd and the
% channel-grouping .txt), each owned by BOTH observations; each probe keeps its
% own channels on its own wiring relation to the rig (Jess Haley 2026-11-01
% [probe wiring is a relation]). `epochid://` is not a
% file. Formats by extension: .rhd Binary format, .txt Textual format
% ([text epoch files take their own format], Jess Haley, 2026-11-30: a .txt
% file stays EDAM:format_2330; .csv and .tsv:
% testTextEpochFilesTakeTheirOwnFormat). The epoch's navigator (nav_1) is not
% its rig's (nav_acqsys_f), so no rig file kind places these files and each
% keeps the extension guess, reported ([a file takes its rig file kind's
% format], Jess Haley, 2026-12-27; the files of a stated rig:
% testAnEpochFileTakesItsRigFileKindsFormat).
subj = subjectBody('spec_f', 'sess_f', 'L');
elA  = elementBody('el_fa', 'sess_f', 'a', '1', 'n-trode', 1, 'spec_f');
elB  = elementBody('el_fb', 'sess_f', 'b', '1', 'n-trode', 1, 'spec_f');
daq  = daqsystemBody('acqsys_f', 'sess_f', 'intan1');
ing  = ingestedWithDeviceRows('ing_f', 'sess_f', 't0f', { ...
    {'a', '1', 'n-trode', 'intan1:ai1-4', 'L'}, ...
    {'b', '1', 'n-trode', 'intan1:ai5-8', 'L'}}, ...
    {'/data/t0f/t0f.rhd', '/data/t0f/vhintan_channelgrouping.txt'});
[out, rep] = decompose({sessionBody('sd_f', 'sess_f', 'ref'), subj, elA, elB, daq, ing});
verifyEqual(testCase, rep.wiring_relations_minted, 2);
verifyEqual(testCase, rep.observations_emitted, 2);
verifyEqual(testCase, rep.epochs_by_location, 1);
verifyEqual(testCase, rep.bodies_by_location, 2);
verifyEqual(testCase, rep.bodies_size_and_checksum_omitted, 2);
verifyEqual(testCase, rep.body_owner_links, 4);
verifyEqual(testCase, rep.bodies_quarantined, 0);
obs = bodiesNamed(out, 'migrated_probemap_observation');
ids = sort(cellfun(@(b) char(did2.document.idOf(b)), obs, 'UniformOutput', false));
bodies = bodiesOfClass(out, 'opaque_body');
verifyEqual(testCase, numel(bodies), 2);
fmts = {};
for i = 1:numel(bodies)
    verifyEqual(testCase, sort(depVals(bodies{i}, 'owner_id')), ids);
    verifyEqual(testCase, char(bodies{i}.files.file_info(1).locations.location_type), 'file');
    fmts{end+1} = char(did2.document.blockOf(bodies{i}, 'data_body').format.node); %#ok<AGROW>
end
verifyEqual(testCase, sort(fmts), sort({'EDAM:format_2333', 'EDAM:format_2330'}));
ch1 = channelsOf(out, obs{1}); ch2 = channelsOf(out, obs{2});
verifyNotEmpty(testCase, ch1); verifyNotEmpty(testCase, ch2);
verifyNotEqual(testCase, double(ch1(1).numeric(:))', double(ch2(1).numeric(:))');
end

function testAnEpochFileTakesItsRigFileKindsFormat(testCase)
% Decided by Jess Haley, 2026-12-27 [a file takes its rig file kind's format]
% (did-schema docs/plans/did_v2_go_forward_class_audit.md): "every file body
% of an epoch ... takes the format term of the rig file kind (epoch file
% format assertion) whose pattern matched it ... No extension guessing for
% epoch files ... in migration a file that cannot be placed under one kind is
% listed in the migration report with its extension guess shown." INVERTED:
% an Intan .rhd file was Binary format (EDAM:format_2333) and a probe-map
% .txt file Textual format. The rig is withStatedRigParts' vhintan rig on the
% epoch's own navigator (nav_1, ndi.file.navigator.epochdir: reference.txt,
% .rhd, vhintan_channelgrouping.txt), so a file is matched by its last two
% path parts. notes.dat matches no kind: it keeps the extension guess and is
% reported, with the denominator (files inspected) first.
subj = subjectBody('spec_k', 'sess_k', 'L');
el   = elementBody('el_k', 'sess_k', 'a', '1', 'n-trode', 1, 'spec_k');
daq  = daqsystemOnNavigator('acqsys_k', 'sess_k', 'intan1', 'nav_1');
ing  = ingestedWithDeviceRows('ing_k', 'sess_k', 't0k', { ...
    {'a', '1', 'n-trode', 'intan1:ai1-4', 'L'}}, ...
    {'/data/t0k/t0k.rhd', '/data/t0k/vhintan_channelgrouping.txt', ...
     '/data/t0k/reference.txt', '/data/t0k/notes.dat'});
[out, rep] = decompose({sessionBody('sd_k', 'sess_k', 'ref'), subj, el, daq, ing});
verifyEqual(testCase, rep.bodies_quarantined, 0);
verifyEqual(testCase, rep.epoch_files_inspected, 4, 'the denominator: every file by location');
verifyEqual(testCase, rep.epoch_files_format_of_kind, 3);
verifyEqual(testCase, rep.epoch_files_no_kind_matched, 1);
verifyEqual(testCase, rep.epoch_files_several_kinds, 0);
verifyEqual(testCase, rep.epoch_files_no_rig_kinds, 0);
want = containers.Map({'t0k.rhd', 'vhintan_channelgrouping.txt', 'reference.txt', 'notes.dat'}, ...
    {'EMPTY:0000549', 'EMPTY:0000551', 'EMPTY:0000550', 'EDAM:format_2333'});
bodies = bodiesOfClass(out, 'opaque_body');
seen = {};
for i = 1:numel(bodies)
    loc = char(bodies{i}.files.file_info(1).locations.location);
    [~, n, e] = fileparts(loc);
    key = [n e];
    if ~isKey(want, key); continue; end
    seen{end+1} = key; %#ok<AGROW>
    verifyEqual(testCase, char(did2.document.blockOf(bodies{i}, 'data_body').format.node), ...
        want(key), key);
end
verifyEqual(testCase, sort(seen), sort(want.keys), 'every file has its body');
assertTrue(testCase, isfield(out.summary.migration_notes, 'epoch_file_kind_not_placed'), ...
    'the file placed under no kind is in the migration report');
note = out.summary.migration_notes.epoch_file_kind_not_placed;
verifyEqual(testCase, note.count, 1);
verifyTrue(testCase, contains(note.details{1}, 'notes.dat'));
verifyTrue(testCase, contains(note.details{1}, 'extension guess Binary format'));
end

function testTextEpochFilesTakeTheirOwnFormat(testCase)
% Decided by Jess Haley, 2026-11-30 [text epoch files take their own format]
% (did-schema docs/plans/did_v2_go_forward_class_audit.md): a .csv epoch file
% is EDAM:format_3752 "CSV", a .tsv file EDAM:format_3475 "TSV" and a .txt file
% EDAM:format_2330 "Textual format". INVERTED: all three were format_2330.
% CONTROL: a .dat file keeps its existing path, Binary format
% (EDAM:format_2333). With did2.build.unregisteredTerms collecting, none of
% the four formats is recorded; the collector is live (a label built in the
% same window is recorded).
subj = subjectBody('spec_x', 'sess_x', 'L');
el   = elementBody('el_x', 'sess_x', 'a', '1', 'n-trode', 1, 'spec_x');
daq  = daqsystemBody('acqsys_x', 'sess_x', 'intan1');
ing  = ingestedWithDeviceRows('ing_x', 'sess_x', 't0x', { ...
    {'a', '1', 'n-trode', 'intan1:ai1-4', 'L'}}, ...
    {'/data/t0x/t0x.dat', '/data/t0x/table.csv', '/data/t0x/table.tsv', ...
     '/data/t0x/notes.txt'});
did2.build.unregisteredTerms('-reset');
prevCollect = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevCollect));
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
[out, rep] = decompose({sessionBody('sd_x', 'sess_x', 'ref'), subj, el, daq, ing});
rows = did2.build.unregisteredTerms();
% the control label is built with the check off, so it is collected, not refused
prevCheck = did2.schema.cache.strictMode('TermRegistry', false);
did2.build.parameter('zz control label not in the registry', 'Text', 'x');
did2.schema.cache.strictMode('TermRegistry', prevCheck);
control = did2.build.unregisteredTerms();
verifyTrue(testCase, any(strcmp({control.name}, 'zz control label not in the registry')), ...
    'CONTROL: the collector records an unregistered label built in this window');
verifyEqual(testCase, rep.bodies_by_location, 4);
verifyEqual(testCase, rep.bodies_quarantined, 0);
want = containers.Map({'t0x.dat', 'table.csv', 'table.tsv', 'notes.txt'}, ...
    {'EDAM:format_2333', 'EDAM:format_3752', 'EDAM:format_3475', 'EDAM:format_2330'});
names = containers.Map({'EDAM:format_2333', 'EDAM:format_3752', 'EDAM:format_3475', 'EDAM:format_2330'}, ...
    {'Binary format', 'CSV', 'TSV', 'Textual format'});
bodies = bodiesOfClass(out, 'opaque_body');
seen = {};
for i = 1:numel(bodies)
    loc = char(bodies{i}.files.file_info(1).locations.location);
    [~, n, e] = fileparts(loc);
    key = [n e];
    if ~isKey(want, key); continue; end
    seen{end+1} = key; %#ok<AGROW>
    f = did2.document.blockOf(bodies{i}, 'data_body').format;
    verifyEqual(testCase, char(f.node), want(key), key);
    verifyEqual(testCase, char(f.name), names(want(key)), key);
end
verifyEqual(testCase, sort(seen), sort(keys(want)), 'every file body inspected');
recorded = {};
if ~isempty(rows); recorded = [{rows.name}, {rows.node}]; end
for t = {'Textual format', 'CSV', 'TSV', 'Binary format', 'EDAM:format_2330', ...
        'EDAM:format_3752', 'EDAM:format_3475', 'EDAM:format_2333'}
    verifyFalse(testCase, any(strcmp(recorded, t{1})), [t{1} ': not registered']);
end
end

function testAnImagingRowsVariableIsTheRegisteredTerm(testCase)
% Decided by Jess Haley, 2026-11-30 [imaging intensity is the registered term]
% (did-schema docs/plans/did_v2_go_forward_class_audit.md): an imaging row's
% recording observation has the variable NCIT:C221750 "Imaging Signal
% Intensity", not the bare name "intensity"; its value kind stays
% `intensity`. With did2.build.unregisteredTerms collecting, "intensity" is
% never recorded. CONTROL: a voltage row in the same batch keeps its
% AFO:AFR_0001916 variable, and the collector is live.
subj = subjectBody('spec_i', 'sess_i', 'L');
ing  = ingestedWithRows('ing_i', 'sess_i', 't0i', { ...
    {'cam', '', 'two-photon-imaging', 'L'}, ...
    {'v',   '', 'n-trode',            'L'}});
did2.build.unregisteredTerms('-reset');
prevCollect = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevCollect));
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
[out, rep] = decompose({sessionBody('sd_i', 'sess_i', 'ref'), subj, ing});
rows = did2.build.unregisteredTerms();
% the control label is built with the check off, so it is collected, not refused
prevCheck = did2.schema.cache.strictMode('TermRegistry', false);
did2.build.parameter('zz control label not in the registry', 'Text', 'x');
did2.schema.cache.strictMode('TermRegistry', prevCheck);
control = did2.build.unregisteredTerms();
verifyTrue(testCase, any(strcmp({control.name}, 'zz control label not in the registry')), ...
    'CONTROL: the collector records an unregistered label built in this window');
verifyEqual(testCase, rep.observations_emitted, 2);
nImg = 0; nVolt = 0;
for b = bodiesNamed(out, 'migrated_probemap_observation')
    k = char(did2.unittest.helpers.classKey(b{1}));
    v = did2.document.blockOf(b{1}, 'statement').variable;
    switch k
        case 'observation+intensity'
            nImg = nImg + 1;
            verifyEqual(testCase, char(v.node), 'NCIT:C221750');
            verifyEqual(testCase, char(v.name), 'Imaging Signal Intensity');
        case 'observation+voltage'
            nVolt = nVolt + 1;
            verifyEqual(testCase, char(v.node), 'AFO:AFR_0001916', 'CONTROL: voltage');
    end
end
verifyEqual(testCase, [nImg nVolt], [1 1]);
names = {};
if ~isempty(rows); names = {rows.name}; end
verifyFalse(testCase, any(strcmp(names, 'intensity')), 'the bare name "intensity" is built');
verifyFalse(testCase, any(strcmp(names, 'Imaging Signal Intensity')), 'the term is registered');
end

function testAnIngestedEpochTakesItsArchiveAsAttached(testCase)
% INGESTED: the recording is the archive attached to the epoch's
% daqreader_*_epochdata_ingested document, found through the acquisition
% system (epoch_file_pattern_id = the epochfiles' filenavigator_id, reader_id =
% the archive's daqreader_id) at the same epoch. One opaque_body per attached
% series, members in segment order as body_data_0..N-1 with their locations
% VERBATIM; a declared series with no attached member is skipped.
% UPDATED 2026-12-29 for [ingested epochs keep their source files] (Jess
% Haley, 2026-12-29, did-schema docs/plans/did_v2_go_forward_class_audit.md):
% the raw file paths the cache names were NOT used; now each is ALSO a
% by-location body of the epoch, beside the archive's bodies (which are
% unchanged), and the epochfiles_ingested retires: no ingestion_manifest.
subj = subjectBody('spec_i', 'sess_i', 'L');
daq  = struct();
daq.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
daq.base = struct('id', 'acqsys_i', 'session_id', 'sess_i', ...
    'name', 'intan1', 'datestamp', '2024-05-01T00:00:00.000Z');
daq.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
daq.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
    'value', {'nav_1', 'rdr_i'});
arc = struct();
arc.document_class = struct('class_name', 'daqreader_mfdaq_epochdata_ingested', ...
    'class_version', 1, 'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
arc.base = struct('id', 'arc_i', 'session_id', 'sess_i', 'name', '', ...
    'datestamp', '2024-05-01T00:00:00.000Z');
arc.depends_on = struct('name', 'daqreader_id', 'value', 'rdr_i');
arc.epochid = struct('epochid', 't0i');
arc.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {{'dev_local_time'}}, 't0_t1', [0 10]));
loc = @(u) struct('delete_original', 0, 'uid', u, 'location', ['ndic://ds/' u], ...
    'parameters', '', 'location_type', 'ndicloud', 'ingest', 0);
arc.files = struct('file_list', {{'ai_group1_seg.nbf_#', 'channel_list.bin', 'di_group1_seg.nbf_#'}}, ...
    'file_info', struct('name', {'ai_group1_seg.nbf_2', 'channel_list.bin', 'ai_group1_seg.nbf_1'}, ...
        'locations', {loc('u2'), loc('uc'), loc('u1')}));
ing  = ingestedWithDeviceRows('ing_i', 'sess_i', 't0i', { ...
    {'p', '', 'n-trode', 'intan1:ai1-4', 'L'}}, {'/raw/t0i/t0i.rhd'});
[out, rep] = decompose({sessionBody('sd_i', 'sess_i', 'ref'), subj, daq, arc, ing});
verifyEqual(testCase, rep.observations_emitted, 1);
verifyEqual(testCase, rep.epochs_from_archive, 1);
verifyEqual(testCase, rep.bodies_from_archive, 2);
verifyEqual(testCase, rep.archive_members_carried, 3);
verifyEqual(testCase, rep.bodies_by_location, 0, ...
    'bodies_by_location counts the epochs NOT ingested');
verifyEqual(testCase, rep.bodies_quarantined, 0);
% the original file, by location ([ingested epochs keep their source files])
verifyEqual(testCase, rep.source_files_inspected, 1, 'denominator: the one path the cache lists');
verifyEqual(testCase, rep.ingested_epochs_source_files, 1);
verifyEqual(testCase, rep.ingested_source_file_bodies, 1);
allBodies = bodiesOfClass(out, 'opaque_body');
verifyEqual(testCase, numel(allBodies), 3, 'two archive bodies and one source file body');
byLoc = cellfun(@isByLocationBody, allBodies);
src = allBodies(byLoc);
assertNumElements(testCase, src, 1, 'one body records the original file by location');
sfi = src{1}.files.file_info;
verifyEqual(testCase, char(sfi(1).locations.location), '/raw/t0i/t0i.rhd', ...
    'the original path is the body''s location, verbatim');
verifyEqual(testCase, double(sfi(1).locations.ingest), 0, 'recorded by location, not ingested');
verifyEqual(testCase, sort(depVals(src{1}, 'owner_id')), sort(cellfun(@(o) char(did2.document.idOf(o)), ...
    bodiesNamed(out, 'migrated_probemap_observation'), 'UniformOutput', false)), ...
    'the source file is owned by the epoch''s recording observation');
verifyTrue(testCase, contains(char(did2.document.blockOf(src{1}, 'data_body').notes), 'ingested'), ...
    'the notes say the epoch was ingested');
% no manifest is written. This epoch file list is kept whole for a guard of
% its own, as before (it is no retire candidate: none was renamed before
% either); its file is a body all the same, as the files of a kept list are
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'), 'no ingestion_manifest is written');
verifyNotEmpty(testCase, docById(out, 'ing_i'), 'the epochfiles_ingested is kept whole');
verifyEqual(testCase, [rep.epochfiles_retire_candidates, rep.epochfiles_retired, ...
    rep.manifests_renamed], [0 0 0]);
bodies = allBodies(~byLoc);
verifyEqual(testCase, numel(bodies), 2, 'the archive''s bodies are unchanged');
for i = 1:numel(bodies)
    fi = bodies{i}.files.file_info;
    switch char(did2.document.blockOf(bodies{i}, 'data_body').(did2.schema.renamedField('data_body', 'filename')))
        case 'ai_group1_seg.nbf_#'
            verifyEqual(testCase, {fi.name}, {'body_data_0', 'body_data_1'});
            verifyEqual(testCase, {fi(1).locations.uid, fi(2).locations.uid}, {'u1', 'u2'});
            % [ingested segments are NDI binary format] (Jess Haley,
            % 2026-12-28): the NDI-compress .nbf.tgz segments
            verifyEqual(testCase, bodyFormatNode(bodies{i}), 'EMPTY:0000367', ...
                'an ingested segment series is NDI binary format');
        case 'channel_list.bin'
            verifyEqual(testCase, numel(fi), 1);
            verifyEqual(testCase, char(fi(1).locations.uid), 'uc');
            % CONTROL: the channel list is no NDI-compress segment
            % (ndi.file.type.mfdaq_epoch_channel writes it)
            verifyEqual(testCase, bodyFormatNode(bodies{i}), 'EDAM:format_2333', ...
                'channel_list.bin stays Binary format');
        otherwise
            verifyFail(testCase, 'an unexpected archive body');
    end
end
% Jess Haley, 2026-10-21 ("a"): every file the v1 archive holds (both
% ai_group1 members and channel_list.bin) is carried by a surviving body and
% nothing that survives names it, so the archive document is RETIRED.
verifyEqual(testCase, rep.archive_docs_inspected, 1);
verifyEqual(testCase, rep.archive_docs_retired, 1);
verifyEqual(testCase, rep.archive_docs_kept_unowned_files, 0);
verifyEqual(testCase, rep.archive_dangling_references, 0);
verifyEmpty(testCase, docById(out, 'arc_i'), 'the fully-owned archive is retired');
% CONTROL for [kept epoch-file documents cite carry rows] (Jess Haley,
% 2026-12-02): a retired archive is not carried, so it has no carry note
verifyEqual(testCase, rep.archives_kept_carry_noted, 0);
verifyEqual(testCase, carryNoteOf(out, 'arc_i'), '');
verifyEqual(testCase, rep.epochfiles_kept_carry_noted, ...
    rep.epochfiles_ingested_seen - rep.epochfiles_retired, ...
    'every epochfiles_ingested not retired has a carry note');
% [clock only on the time reference] (Jess Haley, 2026-11-01): the archive
% was the only record of the epoch's clock and t0_t1, so before it retires
% they go on the recording observation's time references: one
% relative_time_reference onto the epoch per clock, {clock, start, duration}.
verifyEqual(testCase, rep.epoch_clock_archives_read, 1);
verifyEqual(testCase, rep.epoch_clocks_stated, 1);
verifyEqual(testCase, rep.epoch_clocks_refused, 0);
verifyEqual(testCase, rep.epoch_clock_references_minted, 1);
verifyEqual(testCase, rep.epoch_clock_references_emitted, 1);
verifyEqual(testCase, rep.archive_kept_clock_not_carried, 0);
obs = bodiesNamed(out, 'migrated_probemap_observation');
assertNumElements(testCase, obs, 1);
trs = depVals(obs{1}, 'time_reference_id');
% [an interaction has one time] (Jess Haley, 2026-12-02; did-schema #449
% makes interaction.time_reference_id single): the epoch's one clock, no
% separate 'during' anchor beside it
verifyNumElements(testCase, trs, 1, 'the epoch''s one clock');
clocked = {};
for i = 1:numel(trs)
    r = docById(out, trs{i});
    assertNotEmpty(testCase, r, 'every time reference is in the batch');
    v = r.relative_time_reference.value;
    if isfield(v, 'clock') && ~isempty(v.clock); clocked{end+1} = r; end %#ok<AGROW>
end
if isscalar(trs) && isempty(clocked)
    % the time model: [an interaction has one time] (Jess Haley, 2026-12-02):
    % the observation names its epoch's one time with no reading ("during the
    % epoch", did2.convert.epochDuringTime); the archive's clock is the
    % epoch's time on that clock, found by its frame ([times are linked from
    % the time, not the epoch]), not named by the statement
    % (resolveEpochProbemap>oneTime). dev_local_time is seconds from the
    % epoch: start 0, end 10.
    r = docById(out, trs{1});
    assertNotEmpty(testCase, r, 'the time is in the batch');
    epochId = depVal(r, 'frame_id');
    if isempty(epochId); epochId = depVal(r, 'referent_id'); end
    ep = docById(out, epochId);
    assertNotEmpty(testCase, ep, 'the observation''s time is not on the epoch');
    verifyEqual(testCase, char(did2.document.blockOf(ep, 'entity').local_identifier), 't0i');
    read = {};
    for k = 1:numel(out.migrated)
        t = out.migrated{k}.toStruct();
        if strcmp(char(t.document_class.class_name), 'time_reference') ...
                && strcmp(depVal(t, 'frame_id'), epochId) && isfield(did2.document.blockOf(t, 'time_reference'), 'value') ...
                && isfield(did2.document.blockOf(t, 'time_reference').value, 'start') && isfield(did2.document.blockOf(t, 'time_reference').value.start, 'seconds')
            read{end+1} = t; %#ok<AGROW>
        end
    end
    assertNumElements(testCase, read, 1, 'the epoch''s one clock time');
    verifyEqual(testCase, did2.document.blockOf(read{1}, 'time_reference').value.start.seconds, 0, 'AbsTol', 1e-12);
    verifyEqual(testCase, did2.document.blockOf(read{1}, 'time_reference').value.end.seconds, 10, 'AbsTol', 1e-12);
    verifyEmpty(testCase, out.quarantine);
    return;
end
assertNumElements(testCase, clocked, 1);
ref = clocked{1};
% the time model: the epoch's time is framed by the epoch ([times are
% linked from the time, not the epoch], Jess Haley, 2026-12-02)
ep = docById(out, depVal(ref, 'frame_id'));
assertNotEmpty(testCase, ep, 'the clock reference is onto the epoch');
verifyEqual(testCase, char(did2.document.blockOf(ep, 'entity').local_identifier), 't0i');
did2.unittest.helpers.verifyClock(testCase, ref.relative_time_reference.value.clock, 'dev_local_time');
verifyEqual(testCase, ref.relative_time_reference.value.start.seconds, 0, 'AbsTol', 1e-12);
verifyEqual(testCase, ref.relative_time_reference.value.duration.seconds, 10, 'AbsTol', 1e-12);
verifyEmpty(testCase, out.quarantine);
end

function testAnArchiveWhoseClockCannotBeCarriedIsKept(testCase)
% [clock only on the time reference]: an archive stating a clock that does not
% become a time reference (here `utc`, with no t0_t1 column paired to it) is
% KEPT, counted, though every file it holds has a new owner; the clock it
% could carry (dev_local_time) is still written on the observation.
subj = subjectBody('spec_c', 'sess_c', 'L');
daq  = struct();
daq.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
daq.base = struct('id', 'acqsys_c', 'session_id', 'sess_c', ...
    'name', 'intan1', 'datestamp', '2024-05-01T00:00:00.000Z');
daq.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
daq.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
    'value', {'nav_1', 'rdr_c'});
arc = struct();
arc.document_class = struct('class_name', 'daqreader_mfdaq_epochdata_ingested', ...
    'class_version', 1, 'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
arc.base = struct('id', 'arc_c', 'session_id', 'sess_c', 'name', '', ...
    'datestamp', '2024-05-01T00:00:00.000Z');
arc.depends_on = struct('name', 'daqreader_id', 'value', 'rdr_c');
arc.epochid = struct('epochid', 't0c');
arc.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {{'dev_local_time', 'utc'}}, 't0_t1', [0 10]));
loc = @(u) struct('delete_original', 0, 'uid', u, 'location', ['ndic://ds/' u], ...
    'parameters', '', 'location_type', 'ndicloud', 'ingest', 0);
arc.files = struct('file_list', {{'ai_group1_seg.nbf_#'}}, ...
    'file_info', struct('name', {'ai_group1_seg.nbf_1'}, 'locations', {loc('u1')}));
ing  = ingestedWithDeviceRows('ing_c', 'sess_c', 't0c', { ...
    {'p', '', 'n-trode', 'intan1:ai1-4', 'L'}}, {'/raw/t0c/t0c.rhd'});
[out, rep] = decompose({sessionBody('sd_c', 'sess_c', 'ref'), subj, daq, arc, ing});
verifyEqual(testCase, rep.bodies_from_archive, 1);
verifyEqual(testCase, rep.archive_docs_kept_unowned_files, 0);
verifyEqual(testCase, rep.epoch_clocks_stated, 2);
verifyEqual(testCase, rep.epoch_clocks_refused, 1);
verifyEqual(testCase, rep.epoch_clock_references_emitted, 1);
verifyEqual(testCase, rep.archive_kept_clock_not_carried, 1);
verifyEqual(testCase, rep.archive_docs_retired, 0);
verifyNotEmpty(testCase, docById(out, 'arc_c'), 'an archive with a clock not carried is kept');
verifyEmpty(testCase, out.quarantine);
end

function testAnArchiveWithAFileNoBodyCarriesIsKept(testCase)
% The same ingested epoch, but the archive also holds a file no data body
% carries (`stray.bin`, attached but in no declared series): the document is
% KEPT, and the unowned file is counted. Verified per document.
subj = subjectBody('spec_k', 'sess_k', 'L');
daq  = struct();
daq.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
daq.base = struct('id', 'acqsys_k', 'session_id', 'sess_k', ...
    'name', 'intan1', 'datestamp', '2024-05-01T00:00:00.000Z');
daq.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
daq.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
    'value', {'nav_1', 'rdr_k'});
arc = struct();
arc.document_class = struct('class_name', 'daqreader_mfdaq_epochdata_ingested', ...
    'class_version', 1, 'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
arc.base = struct('id', 'arc_k', 'session_id', 'sess_k', 'name', '', ...
    'datestamp', '2024-05-01T00:00:00.000Z');
arc.depends_on = struct('name', 'daqreader_id', 'value', 'rdr_k');
arc.epochid = struct('epochid', 't0k');
arc.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {{'dev_local_time'}}, 't0_t1', [0 10]));
loc = @(u) struct('delete_original', 0, 'uid', u, 'location', ['ndic://ds/' u], ...
    'parameters', '', 'location_type', 'ndicloud', 'ingest', 0);
arc.files = struct('file_list', {{'ai_group1_seg.nbf_#'}}, ...
    'file_info', struct('name', {'ai_group1_seg.nbf_1', 'stray.bin'}, ...
        'locations', {loc('u1'), loc('us')}));
ing  = ingestedWithDeviceRows('ing_k', 'sess_k', 't0k', { ...
    {'p', '', 'n-trode', 'intan1:ai1-4', 'L'}}, {'/raw/t0k/t0k.rhd'});
[out, rep] = decompose({sessionBody('sd_k', 'sess_k', 'ref'), subj, daq, arc, ing});
verifyEqual(testCase, rep.bodies_from_archive, 1);
verifyEqual(testCase, rep.archive_docs_inspected, 1);
verifyEqual(testCase, rep.archive_docs_retired, 0);
verifyEqual(testCase, rep.archive_docs_kept_unowned_files, 1);
verifyEqual(testCase, rep.archive_files_unowned, 1);
verifyNotEmpty(testCase, docById(out, 'arc_k'), 'an archive with an unowned file is kept');
end

% ===================== spike trains (2026-10-21) ========================

function testIdsFromContentWhenV1StatesNone(testCase)
% [ids from content when v1 states none] (Jess Haley, 2026-11-12): a
% jrclust_clusters and a pyraview that state no v1 id get ids derived from
% their content (pass 1: jrclust_clusters.m, pyraview.m), and this pass mints
% from them, so two runs on the same input give the same ids, and a different
% id-less pyraview gets other ids. (did-schema #453's determinism covered
% every source with a v1 id.) NOT COVERED: an epochfiles_ingested stating no
% id. This pass finds what it renames, replaces and retires by source id, and
% skips a source with none, so such an epoch is kept unchanged as v1;
% mkIngestionManifest's content-derived id is not reached.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
[ids1, ~, rep1] = idlessRun('high');
[ids2, ~, ~] = idlessRun('high');
verifyEqual(testCase, rep1.epochfiles_ingested_seen, 1, 'DENOMINATOR: the ingested epoch');
verifyEqual(testCase, rep1.sorter_calculations_seen, 1, 'DENOMINATOR: the sorter');
verifyEqual(testCase, rep1.pyraview_observations_seen, 1, 'DENOMINATOR: the pyraview');
verifyFalse(testCase, any(cellfun(@isempty, ids1)), 'a document with no id');
verifyEqual(testCase, numel(unique(ids1)), numel(ids1), 'two documents share an id');
verifyEqual(testCase, sort(ids1), sort(ids2), 'two runs on the same input');
% another pyraview with no id (another label): other ids
ids3 = idlessRun('low');
verifyNotEmpty(testCase, setdiff(ids3, ids1), ...
    'two different id-less pyraviews mint the same ids');
end

function [ids, out, rep] = idlessRun(label)
subj = subjectBody('spec_n', 'sess_n', 'L');
el   = elementBody('el_n', 'sess_n', 'p', '1', 'n-trode', 1, 'spec_n');
daq  = daqsystemBody('acqsys_n', 'sess_n', 'intan1');
ing  = ingestedWithDeviceRows('ing_n', 'sess_n', 't0n1', { ...
    {'p', '1', 'n-trode', 'intan1:ai1-2', 'L'}});
jc = jrclustV1('jc_n', 'sess_n', 'el_n');
jc.base.id = '';
pv = pyraviewV1('pv_n', 'sess_n', 'el_n', 't0n1');
pv.base.id = '';
pv.pyraview.label = label;
[out, rep] = decompose({sessionBody('sd_n', 'sess_n', 'ref'), subj, el, daq, ing, jc, pv});
ids = cell(1, numel(out.migrated));
for k = 1:numel(out.migrated)
    s = out.migrated{k}.toStruct();
    ids{k} = '';
    if ~isempty(did2.document.idOf(s)); ids{k} = char(did2.document.idOf(s)); end
end
end

function v1 = elementEpochBody(docId, sessionId, elementId, epochId, withFile)
%ELEMENTEPOCHBODY A did_v1 element_epoch, as NDI's writer makes it
%   (+ndi/element.m:367-378: newdocument('element_epoch', 'element_epoch.
%   epoch_clock', ..., 'element_epoch.t0_t1', ..., 'epochid.epochid', ...),
%   set_dependency_value('element_id', ...)), with the epoch's samples attached
%   as `epoch_binary_data.vhsb` (ndi.element.timeseries.addepoch).
v1 = struct();
v1.document_class = struct('class_name', 'element_epoch', 'class_version', '1.0.0', ...
    'superclasses', [struct('class_name', 'base', 'class_version', '1.0.0'), ...
                     struct('class_name', 'epochid', 'class_version', '1.0.0')]);
v1.depends_on = struct('name', 'element_id', 'value', elementId);
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.element_epoch = struct('epoch_clock', 'dev_local_time', 't0_t1', [0 10]);
v1.epochid = struct('epochid', epochId);
if withFile
    v1.files = struct('file_list', {{'epoch_binary_data.vhsb'}}, ...
        'file_info', struct('name', 'epoch_binary_data.vhsb', 'locations', ...
            struct('delete_original', 0, 'uid', 'vhsb_1', ...
                'location', '/data/t00sp/neuron.vhsb', 'parameters', '', ...
                'location_type', 'file', 'ingest', 1)));
else
    v1.files = struct('file_list', {{'epoch_binary_data.vhsb'}});
end
end

function testASortedNeuronGetsOneSpikeTrainObservationPerEpoch(testCase)
% Jess Haley, 2026-10-21 ("a"): a spike-sorted neuron gets one observation per
% epoch -- entity the neuron (id preserved), instrument the probe it was
% sorted from, value kind time, `data_body` true, variable GO:0001508
% "action potential" -- with its element_epoch's .vhsb as the opaque_body.
subj = subjectBody('specimen_sp', 'sess_sp', 'L');
elP  = elementBody('el_probe', 'sess_sp', 'tet', '1', 'n-trode', 1, 'specimen_sp');
elN  = derivedElementBody('el_neuron', 'sess_sp', 'n1', 'spikes', 'el_probe', 'specimen_sp');
ee   = elementEpochBody('ee_1', 'sess_sp', 'el_neuron', 't00sp', true);
ing  = ingestedWithRows('ing_sp', 'sess_sp', 't00sp', {{'tet', '1', 'n-trode', 'L'}});
% the rig the probemap's device string names ([device clocks on one epoch]:
% an extent tied to no acquisition system is carried, not dissolved)
daq  = daqsystemBody('daq_sp', 'sess_sp', 'vhspike2');
[out, rep] = decompose({sessionBody('sd_sp', 'sess_sp', 'ref'), subj, elP, elN, ee, ing, daq});
verifyEqual(testCase, rep.spike_epochs_seen, 1);
verifyEqual(testCase, rep.spike_trains_emitted, 1);
verifyEqual(testCase, rep.spike_instrument_resolved, 1);
verifyEqual(testCase, rep.spike_bodies, 1);
verifyEqual(testCase, rep.spike_bodies_quarantined, 0);
verifyEqual(testCase, rep.observations_emitted, 1, 'the probe row is still its own observation');
spike = {};
obsAll = bodiesOfClass(out, 'observation+time');
for i = 1:numel(obsAll)
    if strcmp(depVal(obsAll{i}, 'entity_id'), 'el_neuron'); spike{end+1} = obsAll{i}; end %#ok<AGROW>
end
assertEqual(testCase, numel(spike), 1, 'one spike-train observation of the neuron');
o = spike{1};
verifyEqual(testCase, kindOf(o), 'time', 'the value kind is time');   % either layout
verifyEqual(testCase, depVal(o, 'instrument_id'), 'el_probe');
verifyEqual(testCase, char(did2.document.blockOf(o, 'statement').variable.node), 'GO:0001508');
verifyEqual(testCase, char(did2.document.blockOf(o, 'statement').variable.name), 'action potential');
% [spike times share one variable, the subject decides] (Jess Haley,
% 2026-11-30): it is a unit's train because its subject is a sorted unit
% (the neuron, a `cell`), not because of its variable
verifyTrue(testCase, did2.convert.isSpikeTimesObservation(o, entitiesOf(out)), ...
    'the neuron''s train is a unit''s spike train');
verifyEqual(testCase, rep.spike_trains_subject_unit, 1);
verifyEqual(testCase, rep.spike_trains_subject_other, 0);
verifyEqual(testCase, rep.spike_time_recordings_emitted, 0);
b = {};
ob = bodiesOfClass(out, 'opaque_body');
for i = 1:numel(ob)
    if any(strcmp(depVals(ob{i}, 'owner_id'), char(did2.document.idOf(o)))); b{end+1} = ob{i}; end %#ok<AGROW>
end
assertEqual(testCase, numel(b), 1, 'the spike train owns exactly one body');
verifyEqual(testCase, char(did2.document.blockOf(b{1}, 'data_body').(did2.schema.renamedField('data_body', 'filename'))), 'epoch_binary_data.vhsb');
verifyEqual(testCase, char(b{1}.files.file_info(1).locations.location), '/data/t00sp/neuron.vhsb');
% F1 (Jess Haley, 2026-10-22 [epoch dissolution before merge]): the observation
% IS the v1 element_epoch, id preserved, and the acquisition_epoch is gone
verifyEqual(testCase, char(did2.document.idOf(o)), 'ee_1', 'the element_epoch id is preserved on its observation');
verifyEmpty(testCase, sliceBodies(out), 'the acquisition_epoch dissolved');
verifyEqual(testCase, rep.acquisition_epoch_seen, 1);
verifyEqual(testCase, rep.acquisition_epoch_dissolved, 1);
end

function testTheTrainIsAnchoredToItsEpochWithItsOwnExtent(testCase)
% F1: the relative reference is built from the v1 t0_t1 + epoch_clock and
% points at the minted `epoch` entity -- not a shared 'during' anchor.
% (An epochfiles_ingested and its rig are given since 2026-10-26: an extent
% tied to no acquisition system is carried, [device clocks on one epoch];
% testAnExtentTiedToNoSystemKeepsItsAcquisitionEpoch.)
subj = subjectBody('specimen_sx', 'sess_sx', 'L');
elP  = elementBody('el_probe_x', 'sess_sx', 'tet', '1', 'n-trode', 1, 'specimen_sx');
elN  = derivedElementBody('el_neuron_x', 'sess_sx', 'n1', 'spikes', 'el_probe_x', 'specimen_sx');
ee   = elementEpochBody('ee_x', 'sess_sx', 'el_neuron_x', 't00sx', true);
ee.element_epoch.t0_t1 = [2 579.85];
ing  = ingestedWithRows('ing_sx', 'sess_sx', 't00sx', {{'tet', '1', 'n-trode', 'L'}});
daq  = daqsystemBody('daq_sx', 'sess_sx', 'vhspike2');
[out, rep] = decompose({sessionBody('sd_sx', 'sess_sx', 'ref'), subj, elP, elN, ee, ing, daq});
verifyEqual(testCase, rep.acquisition_epoch_dissolved, 1);
verifyEqual(testCase, rep.element_epoch_anchors_minted, 1);
o = docById(out, 'ee_x');
assertNotEmpty(testCase, o, 'the train observation carries the element_epoch id');
ref = docById(out, depVal(o, 'time_reference_id'));
assertNotEmpty(testCase, ref, 'its time reference is in the batch');
verifyEqual(testCase, char(did2.unittest.helpers.classKey(ref)), 'relative_time_reference');
% the time model: the train names the epoch's time on its device's clock
% ([times are linked from the time, not the epoch], [shared times have
% content-derived ids], Jess Haley, 2026-12-02), FRAMED by the epoch; read
% in today's shape its referent is that clock's owner, the device
ep = docById(out, depVal(ref, 'frame_id'));
assertNotEmpty(testCase, ep, 'the referent is in the batch');
verifyEqual(testCase, did2.build.vocabularyHandle('entity_type', did2.document.entityTypeOf(ep)), 'epoch');
verifyEqual(testCase, char(did2.document.blockOf(ep, 'entity').local_identifier), 't00sx');
did2.unittest.helpers.verifyClock(testCase, ref.relative_time_reference.value.clock, 'dev_local_time');   % by node [clock terms get nodes]
verifyEqual(testCase, ref.relative_time_reference.value.start.seconds, 2, 'AbsTol', 1e-12);
verifyEqual(testCase, ref.relative_time_reference.value.end.seconds, 579.85, 'AbsTol', 1e-9);
verifyEmpty(testCase, sliceBodies(out));
verifyEmpty(testCase, out.quarantine);
end

function testAnElementOfNoListedTypeCarriesWithItsEpoch(testCase)
% INVERTS testAnUndecidedElementTypeKeepsItsAcquisitionEpochCounted. [element
% types have no default] (Jess Haley, 2026-10-26): an element whose type is not
% on the element type list (`lfp`; `camera` is no registered probe type) is
% carried as v1 (carry-063), and [dependents of a carried document carry]: its
% element_epoch is carried too (carry-064), so no acquisition_epoch is made.
subj = subjectBody('specimen_sp2', 'sess_sp2', 'W');
elP  = elementBody('el_probe_p', 'sess_sp2', 'cam', '1', 'camera', 1, 'specimen_sp2');
elN  = derivedElementBody('el_lfp', 'sess_sp2', 'w1_lfp', 'lfp', 'el_probe_p');
ee   = elementEpochBody('ee_p', 'sess_sp2', 'el_lfp', 't00sp2', true);
ing  = ingestedWithRows('ing_sp2', 'sess_sp2', 't00sp2', {{'cam', '1', 'camera', 'W'}});
daq  = daqsystemBody('daq_sp2', 'sess_sp2', 'vhspike2');
[out, rep] = decompose({sessionBody('sd_sp2', 'sess_sp2', 'ref'), subj, elP, elN, ee, ing, daq});
verifyEqual(testCase, rep.acquisition_epoch_seen, 0);
% [retired classes leave V2]: the carried element_epoch stays in the batch as
% its v1 source; no slice that pass 1 did NOT carry is left
verifyEmpty(testCase, uncarriedSlices(out));
carried = carriedIds(out);
for id = {'el_probe_p', 'el_lfp', 'ee_p'}
    verifyTrue(testCase, any(strcmp(carried, id{1})), [id{1} ' is not carried']);
end
verifyEmpty(testCase, out.quarantine);
end

% ===================== JH position and distance (left 2026-10-26) =======

function [els, ees, dm] = jhWorm(sid, stem, wormId, withPatch)
%JHWORM A v1 JH worm body part as ndi.setup.conv.haley doImport writes it
%   (origin/main lines 589-640): a `position` and a `distance`
%   ndi.element.timeseries (direct 0, no underlying element, subject = the
%   worm), each with ONE epoch whose id is the element name, on two clocks
%   (dev_local_time, exp_global_time), plus the distance_metadata whose
%   endpoint B names the plate's patch rows.
els = {jhElement(['el_' stem '_pos'], sid, [stem '_position'], 'position', wormId), ...
       jhElement(['el_' stem '_dist'], sid, [stem '_distance'], 'distance', wormId)};
ees = {jhEpoch(['ee_' stem '_pos'], sid, ['el_' stem '_pos'], [stem '_position']), ...
       jhEpoch(['ee_' stem '_dist'], sid, ['el_' stem '_dist'], [stem '_distance'])};
dm = struct();
dm.document_class = struct('class_name', 'distance_metadata', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
dm.depends_on = struct('name', 'element_id', 'value', ['el_' stem '_dist']);
dm.base = struct('id', ['dm_' stem], 'session_id', sid, 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
dm.distance_metadata = struct('ontologyNode_A', 'EMPTY:0000096', 'integerIDs_A', 1, ...
    'ontologyNumericValues_A', [], 'ontologyStringValues_A', wormId, ...
    'ontologyNode_B', 'EMPTY:0000134', 'integerIDs_B', 1, ...
    'ontologyNumericValues_B', [], 'ontologyStringValues_B', withPatch, ...
    'units', 'NCIT:C48367');
end

function el = jhElement(docId, sid, name, typ, wormId)
el = struct();
el.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
el.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
    'value', {[], wormId});
el.base = struct('id', docId, 'session_id', sid, 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
el.element = struct('ndi_element_class', 'ndi.element.timeseries', ...
    'name', name, 'reference', 1, 'type', typ, 'direct', 0);
end

function v1 = jhEpoch(docId, sid, elementId, epochId)
v1 = elementEpochBody(docId, sid, elementId, epochId, true);
v1.element_epoch = struct('epoch_clock', 'dev_local_time,exp_global_time', ...
    't0_t1', [0 739081.594; 3599.8 739081.636]);
end

function testJHPositionAndDistanceCarryWithTheirEpochs(testCase)
% INVERTS testJHPositionAndDistanceEpochsStayAcquisitionEpochs. The JH worm
% track shapes left the generic migration ([dataset audit batch 1 and 2] (1));
% [element types have no default] (Jess Haley, 2026-10-26): `position` and
% `distance` are on no element type list, so the elements are carried as v1
% (carry-063), and [dependents of a carried document carry] carries their
% element_epochs (carry-064); the distance_metadata is carried by its own
% migrator (carry-147, [reshaped retire classes carried]). No acquisition_epoch,
% track calculation, coordinate system or nearest-patch item is written.
sid = 'sess_jh';
worm = subjectBody('worm_1', sid, 'N2_worm0001');
patch = subjectBody('patch_1', sid, 'patch 1');
[els, ees, dm] = jhWorm(sid, 'N2_x_midpoint', 'worm_1', 'patch_1');
[out, rep] = decompose([{sessionBody('sd_jh', sid, 'ref'), worm, patch}, els, ees, {dm}]);
verifyEqual(testCase, rep.acquisition_epoch_seen, 0);
% [retired classes leave V2]: the carried element_epoch stays in the batch as
% its v1 source; no slice that pass 1 did NOT carry is left
verifyEmpty(testCase, uncarriedSlices(out));
carried = carriedIds(out);
for b = [els, ees, {dm}]
    verifyTrue(testCase, any(strcmp(carried, did2.document.idOf(b{1}))), [did2.document.idOf(b{1}) ' is not carried']);
end
verifyEmpty(testCase, bodiesOfClass(out, 'calculation+position'));
verifyEmpty(testCase, bodiesOfClass(out, 'calculation+length'));
verifyEmpty(testCase, bodiesOfClass(out, 'calculation+item'));
verifyEmpty(testCase, bodiesOfClass(out, 'coordinate_system'));
verifyFalse(testCase, isfield(rep, 'position_calculations_emitted'));
verifyEmpty(testCase, out.quarantine);
end

function testAnUntiedEpochFromOneSourceIsNotKeptAsCarried(testCase)
% INVERTS testAnExtentTiedToNoSystemKeepsItsAcquisitionEpoch. [untied epochs
% keep the session anchor] (Jess Haley, 2026-10-26): an epoch extent that
% cannot be tied to an acquisition system is NOT carried when it is the
% epoch's one source and agrees; epochMint anchors it on the session, so the
% acquisition_epoch is not kept as a carried extent.
subj = subjectBody('specimen_su', 'sess_su', 'L');
elP  = elementBody('el_probe_u', 'sess_su', 'tet', '1', 'n-trode', 1, 'specimen_su');
elN  = derivedElementBody('el_neuron_u', 'sess_su', 'n1', 'spikes', 'el_probe_u', 'specimen_su');
ee   = elementEpochBody('ee_u', 'sess_su', 'el_neuron_u', 't00su', true);
[~, rep] = decompose({sessionBody('sd_su', 'sess_su', 'ref'), subj, elP, elN, ee});
verifyEqual(testCase, rep.acquisition_epoch_seen, 1);
verifyEqual(testCase, rep.acquisition_epoch_kept_extent_carried, 0);
end

function testTwoAgreeingUntiedSourcesDissolveAndEmitSpikeTrains(testCase)
% INVERTS testUntiedExtentsFromTwoSourcesKeepTheirAcquisitionEpochs. [agreeing
% untied sources count as one] (Jess Haley, 2026-11-12, amending [untied epochs
% keep the session anchor]): two untied acquisition_epochs of one epoch that
% state the same clocks in the same order with identical t0/t1 keep the
% session anchor, so neither is carried: both dissolve and each spike epoch
% gets its spike train (the spike-train step skips only carried epochs).
[out, rep] = decompose(twoUntiedSources([0 10]));
verifyEqual(testCase, out.epoch_mint.epoch_extent_untied_several_sources_anchored, 1);
verifyEmpty(testCase, out.epoch_mint.epoch_extent_carried_source_ids);
verifyEqual(testCase, rep.acquisition_epoch_seen, 2);
verifyEqual(testCase, rep.acquisition_epoch_kept_extent_carried, 0);
verifyEqual(testCase, rep.spike_trains_emitted, 2);
verifyEmpty(testCase, sliceBodies(out));
end

function testUntiedSourcesThatDisagreeKeepTheirAcquisitionEpochs(testCase)
% [agreeing untied sources count as one]: "any difference still carries all of
% them." The second source states a different t1: both acquisition_epochs are
% carried and kept whole; no spike train is built from either.
[out, rep] = decompose(twoUntiedSources([0 10.5]));
verifyEqual(testCase, out.epoch_mint.epoch_extent_untied_epochs_carried, 1);
verifyEqual(testCase, rep.acquisition_epoch_seen, 2);
verifyEqual(testCase, rep.acquisition_epoch_kept_extent_carried, 2);
verifyEqual(testCase, rep.spike_trains_emitted, 0);
verifyEqual(testCase, numel(sliceBodies(out)), 2);
end

function batch = twoUntiedSources(secondT0T1)
%TWOUNTIEDSOURCES Two untied spike acquisition_epochs of one epoch; the second
%   states SECONDT0T1 (the first states [0 10]).
subj = subjectBody('specimen_su', 'sess_su', 'L');
elP  = elementBody('el_probe_u', 'sess_su', 'tet', '1', 'n-trode', 1, 'specimen_su');
elN  = derivedElementBody('el_neuron_u', 'sess_su', 'n1', 'spikes', 'el_probe_u', 'specimen_su');
elN2 = derivedElementBody('el_neuron_u2', 'sess_su', 'n2', 'spikes', 'el_probe_u', 'specimen_su');
ee   = elementEpochBody('ee_u', 'sess_su', 'el_neuron_u', 't00su', true);
ee2  = elementEpochBody('ee_u2', 'sess_su', 'el_neuron_u2', 't00su', true);
ee2.element_epoch.t0_t1 = secondT0T1;
batch = {sessionBody('sd_su', 'sess_su', 'ref'), subj, elP, elN, elN2, ee, ee2};
end

% ===================== the dissolution round trips ======================
% [lossless means round trip] and [whole-batch round trip] (Jess Haley,
% 2026-10-26 and 2026-10-27, did-schema did_v2_go_forward_class_audit.md):
% lossless is measured on the FINAL batch, so a dissolved element_epoch is
% rebuilt from what replaced it -- its observation (which keeps its id), its
% time reference onto the epoch, the epoch entity and its data body
% (did2.convert.roundtrip.element_epoch, AFTER THE DISSOLUTION).

function testADissolvedTiedElementEpochRoundTrips(testCase)
% the epoch is tied to its acquisition system (an ingested epoch and its rig)
[bodies, out, rep] = dissolvedBatch('tied');
verifyDissolvedRoundTrip(testCase, bodies, out, rep, 'ee_rt');
end

function testADissolvedUntiedElementEpochRoundTrips(testCase)
% the epoch is untied: epochMint anchors it on the session ([untied epochs
% keep the session anchor])
[bodies, out, rep] = dissolvedBatch('untied');
verifyDissolvedRoundTrip(testCase, bodies, out, rep, 'ee_rt');
end

function testAChangedValueOfADissolvedElementEpochFails(testCase)
% every v1 value the dissolution moved is compared: a v1 document that states
% another value than the batch holds fails on that field, tied and untied
edits = { ...
    'element_epoch.t0_t1', @(v) setfield(v, 'element_epoch', ...
        struct('epoch_clock', 'dev_local_time', 't0_t1', [0 11])); ...
    'element_epoch.epoch_clock', @(v) setfield(v, 'element_epoch', ...
        struct('epoch_clock', 'utc', 't0_t1', [0 10])); ...
    'epochid.epochid', @(v) setfield(v, 'epochid', struct('epochid', 't00other')); ...
    'depends_on(1).value', @(v) setfield(v, 'depends_on', ...
        struct('name', 'element_id', 'value', 'el_other')); ...
    'files.file_info.locations.location', @changedLocation; ...
    'files.file_list', @(v) setfield(v, 'files', setfield(v.files, 'file_list', ...
        {'other.vhsb'}))};
for how = {'tied', 'untied'}
    [bodies, out] = dissolvedBatch(how{1});
    k = find(cellfun(@(b) strcmp(did2.document.idOf(b), 'ee_rt'), bodies));
    for e = 1:size(edits, 1)
        [path, edit] = edits{e, :};
        changed = bodies;
        changed{k} = edit(bodies{k});
        r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(changed), out);
        label = sprintf('%s, %s', how{1}, path);
        verifyTrue(testCase, isfield(r.failures_by_class, 'element_epoch'), label);
        f = r.failures(arrayfun(@(x) strcmp(x.source_id, 'ee_rt'), r.failures));
        if ~isempty(f)
            verifyTrue(testCase, any(strcmp(f(1).lost, path)), ...
                sprintf('%s: lost %s', label, strjoin(f(1).lost, ', ')));
        else
            verifyFail(testCase, [label ': the element_epoch is not among the failures']);
        end
    end
end
end

function testADissolvedElementEpochWithoutItsBodyLosesItsFiles(testCase)
% the batch holds no data body for the observation: its files are not
% rebuilt, and are named lost (the inverse says why), never matched
[bodies, out] = dissolvedBatch('untied');
keep = true(1, numel(out.migrated));
for k = 1:numel(out.migrated)
    b = out.migrated{k};
    if isa(b, 'did2.document'); b = b.toStruct(); end
    keep(k) = ~(strcmp(char(b.document_class.class_name), 'opaque_body') ...
        && any(strcmp(depVals(b, 'owner_id'), 'ee_rt')));
end
assertEqual(testCase, sum(~keep), 1, 'one spike-train body removed');
out.migrated = out.migrated(keep);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), out);
f = r.failures(arrayfun(@(x) strcmp(x.source_id, 'ee_rt'), r.failures));
assertNotEmpty(testCase, f, 'the element_epoch did not fail');
verifyTrue(testCase, any(strcmp(f(1).lost, 'files.file_list')), strjoin(f(1).lost, ', '));
verifyTrue(testCase, any(contains(f(1).unplaced, 'data bodies')), strjoin(f(1).unplaced, '; '));
end

% ---- several clocks: [device clocks on one epoch] (Jess Haley, 2026-10-26) --
% A JH-style element_epoch states two clocks (dev_local_time,exp_global_time).
% The observation's reference states dev_local_time; the other clock is the
% epoch's own extent (did2.convert.epochMint, #60 option A), so the inverse
% rebuilds epoch_clock and t0_t1 from both, in the source's order.

function testADissolvedTwoClockTiedElementEpochRoundTrips(testCase)
[bodies, out, rep] = dissolvedBatch('tied', TWO_CLOCKS(), TWO_CLOCK_T0T1());
verifyDissolvedRoundTrip(testCase, bodies, out, rep, 'ee_rt');
end

function testADissolvedTwoClockUntiedElementEpochRoundTrips(testCase)
[bodies, out, rep] = dissolvedBatch('untied', TWO_CLOCKS(), TWO_CLOCK_T0T1());
verifyDissolvedRoundTrip(testCase, bodies, out, rep, 'ee_rt');
end

function testADissolvedElementEpochKeepsItsClockOrder(testCase)
% the source lists exp_global_time first: rebuilt in that order, tied and untied
for how = {'tied', 'untied'}
    [bodies, out, rep] = dissolvedBatch(how{1}, 'exp_global_time,dev_local_time', ...
        fliplr(TWO_CLOCK_T0T1()));
    % THE TIME MODEL: [an epoch's main clock is its seconds clock] (Decided
    % by Jess Haley, 2026-12-03, T6): no clock position is written, and a
    % reader rebuilds v1's epoch_clock with dev_local_time first, then the
    % others in did2.convert.epochClockOrder. A v1 list that starts with
    % another clock is therefore rebuilt in that order: its epoch_clock
    % and t0_t1 are reported changed, and nothing else is. (Measured
    % 2026-12-03 over the six test corpora: no v1 epoch lists another
    % clock first, so no corpus epoch takes this path.)
    assertEqual(testCase, rep.acquisition_epoch_dissolved, 1, how{1});
    r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), out);
    assertTrue(testCase, failedSource(r, 'ee_rt'), [how{1} ': the reorder is not reported']);
    f = r.failures(arrayfun(@(x) strcmp(x.source_id, 'ee_rt'), r.failures));
    lost = f(1).lost;
    if isstruct(lost); lost = {lost.path}; end
    verifyEqual(testCase, sort(reshape(cellstr(lost), 1, [])), ...
        {'element_epoch.epoch_clock', 'element_epoch.t0_t1'}, failureText(r, 'ee_rt'));
    verifyEmpty(testCase, f(1).invented, failureText(r, 'ee_rt'));
    verifyEmpty(testCase, f(1).unplaced, failureText(r, 'ee_rt'));
end
end

function testTwoAgreeingUntiedTwoClockSourcesBothRoundTrip(testCase)
% [agreeing untied sources count as one] (Jess Haley, 2026-11-12): the
% session-anchored extents derive from the first source and are every agreeing
% source's, so the second rebuilds whole too
[bodies, out, rep] = dissolvedBatch('untied', TWO_CLOCKS(), TWO_CLOCK_T0T1(), 2);
assertEqual(testCase, rep.acquisition_epoch_dissolved, 2, 'both element_epochs dissolve');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), out);
for id = {'ee_rt', 'ee_rt2'}
    verifyFalse(testCase, failedSource(r, id{1}), [id{1} ': ' failureText(r, id{1})]);
end
verifyFalse(testCase, isfield(r.failures_by_class, 'element_epoch'));
end

function testASecondTiedSourceRestatingTheFirstIsNotMatched(testCase)
% Two tied sources on one system state the same two clocks: epochMint keeps
% one reference per (clock, system), derived from the first. The references
% do not record which clocks the second stated, so its epoch_clock and t0_t1
% are reported lost, never matched (the inverse's THE CLOCKS); the first
% rebuilds whole.
[bodies, out, rep] = dissolvedBatch('tied', TWO_CLOCKS(), TWO_CLOCK_T0T1(), 2);
assertEqual(testCase, rep.acquisition_epoch_dissolved, 2, 'both element_epochs dissolve');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), out);
verifyFalse(testCase, failedSource(r, 'ee_rt'), failureText(r, 'ee_rt'));
% THE TIME MODEL: an epoch's clock times are its device's, one per (epoch,
% clock, device) ([every epoch clock time names its system's device], T7,
% and [shared times have content-derived ids], Jess Haley, 2026-12-02/03),
% not one per source: a second source on the same device that states the
% same clocks and t0_t1 reads them back whole, as the first does
verifyFalse(testCase, failedSource(r, 'ee_rt2'), failureText(r, 'ee_rt2'));
end

function testAChangedSecondClockT1FailsOnT0T1(testCase)
% the v1 document states another t1 for exp_global_time than the epoch holds:
% it fails on element_epoch.t0_t1 and nothing else, tied and untied
for how = {'tied', 'untied'}
    [bodies, out] = dissolvedBatch(how{1}, TWO_CLOCKS(), TWO_CLOCK_T0T1());
    k = find(cellfun(@(b) strcmp(did2.document.idOf(b), 'ee_rt'), bodies));
    changed = bodies;
    changed{k}.element_epoch.t0_t1(2, 2) = changed{k}.element_epoch.t0_t1(2, 2) + 1;
    r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(changed), out);
    f = r.failures(arrayfun(@(x) strcmp(x.source_id, 'ee_rt'), r.failures));
    assertNotEmpty(testCase, f, [how{1} ': the element_epoch did not fail']);
    verifyEqual(testCase, f(1).lost(:)', {'element_epoch.t0_t1'}, how{1});
    verifyEmpty(testCase, f(1).unplaced, how{1});
end
end

function c = TWO_CLOCKS()
c = 'dev_local_time,exp_global_time';
end

function t = TWO_CLOCK_T0T1()
% [t0; t1] per clock, as JH's element_epochs state them
t = [2 739081.594; 579.85 739081.636];
end

function v = changedLocation(v)
v.files.file_info.locations.location = '/data/elsewhere.vhsb';
end

function [bodies, out, rep] = dissolvedBatch(how, clocks, t0t1, nSources)
%DISSOLVEDBATCH A spike-sorted neuron's one element_epoch, dissolved: HOW
%   'tied' (its epoch's ingested manifest and rig are in the batch) or
%   'untied' (only the element_epoch states the epoch). CLOCKS and T0T1 (the
%   v1 epoch_clock and t0_t1; default the one dev_local_time clock) and
%   NSOURCES (default 1: ee_rt; 2 adds a second neuron on the same probe whose
%   element_epoch ee_rt2 states the same clocks and times, for the same epoch).
if nargin < 2; clocks = 'dev_local_time'; end
if nargin < 3; t0t1 = [2; 579.85]; end
if nargin < 4; nSources = 1; end
subj = subjectBody('specimen_rt', 'sess_rt', 'L');
elP  = elementBody('el_probe_rt', 'sess_rt', 'tet', '1', 'n-trode', 1, 'specimen_rt');
bodies = {sessionBody('sd_rt', 'sess_rt', 'ref'), subj, elP};
ids = {'ee_rt', 'ee_rt2'};
for s = 1:nSources
    elName = sprintf('el_neuron%d', s);
    if s == 1; elName = 'el_neuron'; end
    elN = derivedElementBody(elName, 'sess_rt', sprintf('n%d', s), 'spikes', ...
        'el_probe_rt', 'specimen_rt');
    ee  = elementEpochBody(ids{s}, 'sess_rt', elName, 't00rt', true);
    ee.element_epoch = struct('epoch_clock', clocks, 't0_t1', t0t1);
    if s > 1   % its own file
        ee.files.file_info.locations.uid = sprintf('vhsb_%d', s);
        ee.files.file_info.locations.location = sprintf('/data/t00sp/neuron%d.vhsb', s);
    end
    ee = jsondecode(jsonencode(ee));   % through JSON, as a corpus holds it
    bodies = [bodies, {elN, ee}]; %#ok<AGROW>
end
if strcmp(how, 'tied')
    bodies = [bodies, {ingestedWithRows('ing_rt', 'sess_rt', 't00rt', {{'tet', '1', 'n-trode', 'L'}}), ...
        daqsystemBody('daq_rt', 'sess_rt', 'vhspike2')}];
end
[out, rep] = decompose(bodies);
end

function verifyDissolvedRoundTrip(testCase, bodies, out, rep, id)
assertEqual(testCase, rep.acquisition_epoch_dissolved, 1, 'the element_epoch did not dissolve');
assertEqual(testCase, rep.spike_trains_emitted, 1);
assertEmpty(testCase, sliceBodies(out));
o = docById(out, id);
assertNotEmpty(testCase, o, 'the observation keeps the element_epoch id');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), out);
verifyFalse(testCase, failedSource(r, id), failureText(r, id));
verifyFalse(testCase, isfield(r.failures_by_class, 'element_epoch'), failureText(r, id));
verifyFalse(testCase, isfield(r.changed_by_class, 'element_epoch'));
verifyFalse(testCase, isfield(r.no_inverse_by_class, 'element_epoch'));
verifyFalse(testCase, any(strcmp(r.ids_lost_ids, id)), 'the element_epoch id is lost');
end

function testASpikeEpochWithNoVhsbFileEmitsNoObservation(testCase)
% No epoch_binary_data.vhsb attached: no file to be the body, so no
% observation (never a bodiless one); counted.
subj = subjectBody('specimen_sq', 'sess_sq', 'L');
elP  = elementBody('el_probe_q', 'sess_sq', 'tet', '1', 'n-trode', 1, 'specimen_sq');
elN  = derivedElementBody('el_neuron_q', 'sess_sq', 'n1', 'spikes', 'el_probe_q', 'specimen_sq');
ee   = elementEpochBody('ee_q', 'sess_sq', 'el_neuron_q', 't00sq', false);
ing  = ingestedWithRows('ing_sq', 'sess_sq', 't00sq', {{'tet', '1', 'n-trode', 'L'}});
daq  = daqsystemBody('daq_sq', 'sess_sq', 'vhspike2');
[~, rep] = decompose({sessionBody('sd_sq', 'sess_sq', 'ref'), subj, elP, elN, ee, ing, daq});
verifyEqual(testCase, rep.spike_epochs_seen, 1);
verifyEqual(testCase, rep.spike_epochs_no_file, 1);
verifyEqual(testCase, rep.spike_trains_emitted, 0);
verifyEqual(testCase, rep.spike_bodies, 0);
verifyEqual(testCase, rep.acquisition_epoch_kept_no_file, 1, ...
    'no file: the acquisition_epoch is kept, counted');
end

% ===================== pyraview levels (2026-10-21) =====================

function v1 = pyraviewV1(docId, sessionId, elementId, epochId)
%PYRAVIEWV1 A did_v1 pyraview (the PRED shape; testMigratorsJMeasurementFilter's
%   fixture) naming element ELEMENTID at epoch EPOCHID, two levels.
v1 = struct();
v1.document_class = struct('class_name', 'pyraview', 'class_version', '1.0.0', ...
    'superclasses', [struct('class_name', 'base', 'class_version', '1.0.0'), ...
                     struct('class_name', 'epochid', 'class_version', '1.0.0')]);
v1.depends_on = struct('name', {'element_id'}, 'value', {elementId});
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.pyraview = struct('label', 'high', 'nativeRate', 20000, ...
    'nativeStartTime', 0, 'channels', 4, 'dataType', 'double', ...
    'decimationSamplingRates', [20000 200]);
v1.files = struct('file_list', {{'level1.bin', 'level2.bin'}});
v1.epochclocktimes = struct('clocktype', 'dev_local_time', 't0_t1', [0 10]);
v1.epochid = struct('epochid', epochId);
end

function testPyraviewLevelsMoveToTheEpochsRecordingObservation(testCase)
% Jess Haley, 2026-10-21 ("a"): each pyraview level is a data body owned by
% that epoch's recording observation (the one emitted here for the same
% element and epoch), and the separate pyraview observation is retired.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
subj = subjectBody('specimen_pv', 'sess_pv', 'L');
el   = elementBody('el_pv', 'sess_pv', 'tet', '1', 'n-trode', 1, 'specimen_pv');
ing  = ingestedWithRows('ing_pv', 'sess_pv', 't00pv', {{'tet', '1', 'n-trode', 'L'}});
pv   = pyraviewV1('pv_1', 'sess_pv', 'el_pv', 't00pv');
[out, rep] = decompose({sessionBody('sd_pv', 'sess_pv', 'ref'), subj, el, ing, pv});
verifyEqual(testCase, rep.pyraview_observations_seen, 1);
verifyEqual(testCase, rep.pyraview_observations_retired, 1);
verifyEqual(testCase, rep.pyraview_levels_repointed, 2);
verifyEqual(testCase, rep.pyraview_kept_no_recording_observation, 0);
verifyEmpty(testCase, docById(out, 'pv_1'), 'the separate pyraview observation is retired');
obs = bodiesNamed(out, 'migrated_probemap_observation');
assertEqual(testCase, numel(obs), 1);
recId = char(did2.document.idOf(obs{1}));
levels = bodiesOfClass(out, 'sampled_body');
verifyEqual(testCase, numel(levels), 2);
for i = 1:numel(levels)
    verifyEqual(testCase, depVals(levels{i}, 'owner_id'), {recId}, ...
        'a level body is owned by the recording observation');
end
end

% ---- [pyraview leftovers, schema form] (Jess Haley, 2026-10-21) ----------
% did-schema V_eta_recording_observation_plan.md: "the retired pyraview
% observation's data type goes on the recording observation's value
% (value.data_type, which covers its sampled_body levels; a sampled_body never
% repeats it), and a time anchor that does not equal the epoch becomes the
% level body's time key (start offset) and is counted. No new body fields."

function [out, rep] = pyraviewFold(pvT0T1, nativeStart, withEpochExtent)
%PYRAVIEWFOLD One probe, one epoch, one pyraview. WITHEPOCHEXTENT adds NDI's
%   element_epoch for the probe (t0_t1 [0 10] on dev_local_time), which is
%   where epochMint reads the epoch's own extent from.
subj = subjectBody('specimen_pf', 'sess_pf', 'L');
el   = elementBody('el_pf', 'sess_pf', 'tet', '1', 'n-trode', 1, 'specimen_pf');
ing  = ingestedWithRows('ing_pf', 'sess_pf', 't00pf', {{'tet', '1', 'n-trode', 'L'}});
pv   = pyraviewV1('pv_f', 'sess_pf', 'el_pf', 't00pf');
pv.epochclocktimes.t0_t1 = pvT0T1;
pv.pyraview.nativeStartTime = nativeStart;
v1 = {sessionBody('sd_pf', 'sess_pf', 'ref'), subj, el, ing, pv, ...
    daqsystemBody('daq_pf', 'sess_pf', 'vhspike2')};
if withEpochExtent
    v1{end+1} = elementEpochBody('ee_pf', 'sess_pf', 'el_pf', 't00pf', false);
end
[out, rep] = decompose(v1);
end

function testThePyraviewDataTypeLandsOnTheRecordingObservationsValue(testCase)
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
[out, rep] = pyraviewFold([0 10], 0, true);
verifyEqual(testCase, rep.pyraview_observations_retired, 1);
verifyEqual(testCase, rep.pyraview_data_type_moved, 1);
verifyEqual(testCase, rep.pyraview_kept_data_type_conflict, 0);
obs = bodiesNamed(out, 'migrated_probemap_observation');
assertEqual(testCase, numel(obs), 1);
% the v1 'double', normalised; the source spelling kept beside it
verifyEqual(testCase, char(did2.document.blockOf(obs{1}, 'value').data_type), 'float64');
verifyEqual(testCase, char(did2.document.blockOf(obs{1}, 'value').source_data_type), 'double');
% "a sampled_body never repeats it": no new body field
levels = bodiesOfClass(out, 'sampled_body');
verifyEqual(testCase, numel(levels), 2);
for i = 1:numel(levels)
    verifyFalse(testCase, isfield(did2.document.blockOf(levels{i}, 'sampled_body'), 'data_type'));
    verifyFalse(testCase, isfield(did2.document.blockOf(levels{i}, 'sampled_body'), 'source_data_type'));
end
end

function testAnAnchorEqualToTheEpochIsDroppedAndCounted(testCase)
% pyraview t0_t1 [0 10] on dev_local_time == the epoch's own extent (NDI's
% writer takes both from the epoch table, makePyraviewDoc.m).
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
[out, rep] = pyraviewFold([0 10], 0, true);
verifyEqual(testCase, rep.pyraview_anchor_equal_epoch_dropped, 1);
verifyEqual(testCase, rep.pyraview_anchor_to_time_key, 0);
verifyEqual(testCase, rep.pyraview_anchor_not_comparable_to_time_key, 0);
verifyEqual(testCase, rep.pyraview_kept_start_conflict, 0);
verifyEmpty(testCase, docById(out, 'pv_f'));
end

function testAnAnchorThatDiffersFromTheEpochBecomesTheTimeKeyStart(testCase)
% THE OTHER DIRECTION. The pyraview covers [2 10] of a [0 10] epoch: the anchor
% is not the epoch. Its start (2 s on the epoch's clock) is what the levels'
% time keys carry, so the move happens and is counted apart.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
[out, rep] = pyraviewFold([2 10], 2, true);
verifyEqual(testCase, rep.pyraview_anchor_equal_epoch_dropped, 0);
verifyEqual(testCase, rep.pyraview_anchor_to_time_key, 1);
verifyEqual(testCase, rep.pyraview_observations_retired, 1);
levels = bodiesOfClass(out, 'sampled_body');
verifyEqual(testCase, numel(levels), 2);
for i = 1:numel(levels)
    % data_body AMENDMENT 6: the time dimension, found by its term; the start
    % is the origin of the covariate along it
    k = did2.unittest.helpers.axesOf(levels{i});
    names = arrayfun(@(a) char(a.term.name), k, 'UniformOutput', false);
    t = k(strcmp(names, 'time'));
    verifyEqual(testCase, double(t.cov.origin), 2, 'the start offset is the time covariate''s origin');
end
end

function testAStartTheLevelsDoNotCarryKeepsThePyraview(testCase)
% A differing anchor whose start is NOT the levels' time origin: two facts
% disagree, neither is picked. Kept as it was, and counted.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
[out, rep] = pyraviewFold([2 10], 0, true);
verifyEqual(testCase, rep.pyraview_kept_start_conflict, 1);
verifyEqual(testCase, rep.pyraview_observations_retired, 0);
verifyEqual(testCase, rep.pyraview_data_type_moved, 0);
verifyNotEmpty(testCase, docById(out, 'pv_f'));
% the recording observation is the one with the probe as instrument (the kept
% pyraview observation names none)
obs = bodiesNamed(out, 'migrated_probemap_observation');
rec = obs(cellfun(@(b) strcmp(depVal(b, 'instrument_id'), 'el_pf'), obs));
assertEqual(testCase, numel(rec), 1);
verifyTrue(testCase, ~isfield(did2.document.blockOf(rec{1}, 'value'), 'data_type') || isempty(did2.document.blockOf(rec{1}, 'value').data_type), ...
    'nothing moved, so the recording observation gains no data type');
end

function testAnEpochWithNoExtentIsNotComparableNeverEqual(testCase)
% With no element_epoch the epoch states no extent: "not comparable" is its
% own count, never read as equal. The start still sits on the levels' time
% keys (0 == 0), so the move happens.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
[~, rep] = pyraviewFold([0 10], 0, false);
verifyEqual(testCase, rep.pyraview_anchor_not_comparable_to_time_key, 1);
verifyEqual(testCase, rep.pyraview_anchor_equal_epoch_dropped, 0);
verifyEqual(testCase, rep.pyraview_observations_retired, 1);
end

function testAPyraviewWithNoRecordingObservationIsKeptAndCounted(testCase)
% No probemap row for the pyraview's element at that epoch: nothing to move
% to, so the pyraview observation and its levels stay as they were; counted.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
subj = subjectBody('specimen_pw', 'sess_pw', 'L');
el   = elementBody('el_pw', 'sess_pw', 'tet', '1', 'n-trode', 1, 'specimen_pw');
elO  = elementBody('el_other', 'sess_pw', 'oth', '1', 'n-trode', 1, 'specimen_pw');
ing  = ingestedWithRows('ing_pw', 'sess_pw', 't00pw', {{'oth', '1', 'n-trode', 'L'}});
pv   = pyraviewV1('pv_2', 'sess_pw', 'el_pw', 't00pw');
[out, rep] = decompose({sessionBody('sd_pw', 'sess_pw', 'ref'), subj, el, elO, ing, pv});
verifyEqual(testCase, rep.pyraview_observations_seen, 1);
verifyEqual(testCase, rep.pyraview_observations_retired, 0);
verifyEqual(testCase, rep.pyraview_kept_no_recording_observation, 1);
verifyNotEmpty(testCase, docById(out, 'pv_2'), 'kept as it was');
levels = bodiesOfClass(out, 'sampled_body');
for i = 1:numel(levels)
    verifyEqual(testCase, depVals(levels{i}, 'owner_id'), {'pv_2'});
end
end

% ===================== [sorter input] (Jess Haley, 2026-10-21) ===========
% did-schema V_eta_go_forward_class_audit.md: spike-sorter output "takes as its
% input the per-epoch recording observations of the electrode it sorted, when
% they exist, falling back to the electrode entity when they do not".

function v1 = jrclustV1(docId, sessionId, elementId)
%JRCLUSTV1 A did_v1 jrclust_clusters as NDI's writer makes it
%   (+ndi/+fun/+probe/+import/+jrclust/probe.m: element_id = the probe, the
%   res.mat MD5, no attached file).
v1 = struct();
v1.document_class = struct('class_name', 'jrclust_clusters', 'class_version', '1.0.0', ...
    'superclasses', [struct('class_name', 'base', 'class_version', '1.0.0'), ...
                     struct('class_name', 'app', 'class_version', '1.0.0')]);
v1.depends_on = struct('name', {'element_id'}, 'value', {elementId});
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.jrclust_clusters = struct('res_mat_md5_checksum', 'd41d8cd98f00b204e9800998ecf8427e');
end

function testASorterTakesTheElectrodesRecordingObservationsAsInput(testCase)
subj = subjectBody('specimen_js', 'sess_js', 'L');
el   = elementBody('el_js', 'sess_js', 'tet', '1', 'n-trode', 1, 'specimen_js');
ingA = ingestedWithRows('ing_jsa', 'sess_js', 't00jsa', {{'tet', '1', 'n-trode', 'L'}});
ingB = ingestedWithRows('ing_jsb', 'sess_js', 't00jsb', {{'tet', '1', 'n-trode', 'L'}});
jc   = jrclustV1('jc_s', 'sess_js', 'el_js');
[out, rep] = decompose({sessionBody('sd_js', 'sess_js', 'ref'), subj, el, ingA, ingB, jc});
verifyEqual(testCase, rep.sorter_calculations_seen, 1, 'DENOMINATOR');
verifyEqual(testCase, rep.sorter_inputs_linked, 1);
verifyEqual(testCase, rep.sorter_input_edges, 2, 'one recording observation per epoch');
verifyEqual(testCase, rep.sorter_input_fallback_entity, 0);
calc = docById(out, 'jc_s');
assertNotEmpty(testCase, calc);
verifyEqual(testCase, char(did2.unittest.helpers.classKey(calc)), 'calculation+label');
obs = bodiesNamed(out, 'migrated_probemap_observation');
recIds = {};
for i = 1:numel(obs)
    if strcmp(depVal(obs{i}, 'instrument_id'), 'el_js'); recIds{end+1} = char(did2.document.idOf(obs{i})); end %#ok<AGROW>
end
verifyEqual(testCase, numel(recIds), 2);
verifyEqual(testCase, sort(depVals(calc, 'input_id')), sort(recIds));
verifyEqual(testCase, depVal(calc, 'entity_id'), 'el_js', 'still about the electrode');
end

function testASorterWithNoRecordingObservationFallsBackToTheElectrode(testCase)
% THE OTHER DIRECTION: no probemap row for the electrode, so no recording
% observation; the calculation keeps the electrode as its entity and gets NO
% input_id (input_id is typed to statements, never an entity). Counted.
subj = subjectBody('specimen_jf', 'sess_jf', 'L');
el   = elementBody('el_jf', 'sess_jf', 'tet', '1', 'n-trode', 1, 'specimen_jf');
elO  = elementBody('el_jo', 'sess_jf', 'oth', '1', 'n-trode', 1, 'specimen_jf');
ing  = ingestedWithRows('ing_jf', 'sess_jf', 't00jf', {{'oth', '1', 'n-trode', 'L'}});
jc   = jrclustV1('jc_f', 'sess_jf', 'el_jf');
[out, rep] = decompose({sessionBody('sd_jf', 'sess_jf', 'ref'), subj, el, elO, ing, jc});
verifyEqual(testCase, rep.sorter_calculations_seen, 1, 'DENOMINATOR');
verifyEqual(testCase, rep.sorter_inputs_linked, 0);
verifyEqual(testCase, rep.sorter_input_fallback_entity, 1);
calc = docById(out, 'jc_f');
assertNotEmpty(testCase, calc);
verifyEmpty(testCase, depVals(calc, 'input_id'));
verifyEqual(testCase, depVal(calc, 'entity_id'), 'el_jf');
end

% ===================== an unresolvable subject emits nothing ===========

function testAnUnresolvableSubjectstringEmitsNoObservation(testCase)
% subject_id is the ONE required edge; a row whose subjectstring matches no
% subject document emits NOTHING (never an empty required edge) and is counted.
el  = elementBody('el_3', 'sess_3', 'tet', '1', 'n-trode', 1, 'specimen_3');
ing = ingestedWithRows('ing_3', 'sess_3', 't00003', { ...
    {'tet', '1', 'n-trode', 'nobody@lab'}});
% NB: no subject document for specimen_3's local id, so the row cannot resolve.
[out, rep] = decompose({sessionBody('sd_3', 'sess_3', 'ref'), el, ing});
verifyEqual(testCase, rep.probe_rows_total, 1);
verifyEqual(testCase, rep.refused_no_subject, 1);
verifyEqual(testCase, rep.observations_emitted, 0);
verifyEmpty(testCase, bodiesNamed(out, 'migrated_probemap_observation'));
% nothing minted -> no epoch anchor either
verifyEqual(testCase, rep.epoch_anchors_minted, 0);
end

% ===================== an empty subjectstring column ===================

function testAnEmptySubjectstringIsCountedApart(testCase)
% An empty subjectstring column is a DIFFERENT refusal from a present-but-
% unresolvable one, and must not be summed with it.
subj = subjectBody('specimen_4', 'sess_4', 'L');
el   = elementBody('el_4', 'sess_4', 'tet', '1', 'n-trode', 1, 'specimen_4');
ing  = ingestedWithRows('ing_4', 'sess_4', 't00004', { ...
    {'tet', '1', 'n-trode', ''}, ...
    {'tet', '2', 'n-trode', 'L'}});
[~, rep] = decompose({sessionBody('sd_4', 'sess_4', 'ref'), subj, el, ing});
verifyEqual(testCase, rep.probe_rows_total, 2);
verifyEqual(testCase, rep.rows_no_subjectstring, 1);
verifyEqual(testCase, rep.refused_no_subject, 0);
verifyEqual(testCase, rep.observations_emitted, 1);
end

% ===================== modality rows resolve ==========================

function testModalityRowsResolveToTheRightObservationLeaf(testCase)
subj = subjectBody('spec_m', 'sess_m', 'L');
ing  = ingestedWithRows('ing_m', 'sess_m', 't0m', { ...
    {'a', '', 'n-trode',              'L'}, ...   % voltage
    {'b', '', 'patch-i',              'L'}, ...   % current
    {'c', '', 'two-photon-imaging',   'L'}, ...   % intensity (no longer deferred, 2026-10-21)
    {'d', '', 'spikes',               'L'}, ...   % time
    {'e', '', 'accelerometer',        'L'}, ...   % acceleration
    {'f', '', 'thermometer',          'L'}, ...   % temperature
    {'g', '', 'extracellular_electrode-4', 'L'}}); % voltage (electrode stem)
[out, rep] = decompose({sessionBody('sd_m', 'sess_m', 'ref'), subj, ing});
verifyEqual(testCase, rep.probe_rows_total, 7);
verifyEqual(testCase, rep.observations_emitted, 7);
verifyEqual(testCase, rep.rows_image_deferred, 0);   % #88 + data bodies: imaging is an intensity_observation
verifyEqual(testCase, rep.rows_unresolved_modality, 0);
% UPDATED for #88: the leaf is the observation direction + its value kind
got = sort(cellfun(@(b) char(did2.unittest.helpers.classKey(b)), ...
    bodiesNamed(out, 'migrated_probemap_observation'), 'UniformOutput', false));
want = sort({'observation+voltage', 'observation+current', ...
    'observation+time', 'observation+acceleration', 'observation+temperature', ...
    'observation+voltage', 'observation+intensity'});
verifyEqual(testCase, got, want);
end


function testASpikesRowIsARecordingOfTheAnimalWithTheSpikeVariable(testCase)
% [spike times share one variable, the subject decides] (Jess Haley,
% 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md): a
% probe-map `spikes` row (the acquisition system detected spikes on the
% probe, unsorted) is a recording observation of the row's subject (the
% animal) whose variable is GO:0001508 "action potential", the registered
% term a sorted unit's train takes too. It was the bare name "spike". About
% the animal it is NOT a unit's spike train
% (did2.convert.isSpikeTimesObservation), and it is counted as a recording.
% The controls: a voltage row in the same batch keeps AFO:AFR_0001916, and
% the same observation about a cell is a unit's train.
subj = subjectBody('spec_k', 'sess_k', 'L');
% (no `spikes` element: a v1 `spikes` element is a sorted unit, carried
% without a sorting label; the row alone is the recording, as in
% testModalityRowsResolveToTheRightObservationLeaf)
elV  = elementBody('el_vk', 'sess_k', 'tet', '1', 'n-trode', 1, 'spec_k');
ing  = ingestedWithRows('ing_k', 'sess_k', 't0k', { ...
    {'spk', '1', 'spikes', 'L'}, {'tet', '1', 'n-trode', 'L'}});
prevCollect = did2.build.unregisteredTerms('-collect', true);
did2.build.unregisteredTerms('-reset');
restore = onCleanup(@() did2.build.unregisteredTerms('-collect', prevCollect)); %#ok<NASGU>
[out, rep] = decompose({sessionBody('sd_k', 'sess_k', 'ref'), subj, elV, ing});
unregistered = did2.build.unregisteredTerms();
obs = bodiesNamed(out, 'migrated_probemap_observation');
verifyEqual(testCase, rep.observations_emitted, 2, 'both rows are recordings');
verifyEqual(testCase, rep.spike_time_recordings_emitted, 1);
verifyEqual(testCase, rep.spike_trains_emitted, 0);
% by value kind, in either layout: a flat observation whose value is in
% bodies has no kind cell to test for (did-schema #414)
spk = obs(cellfun(@(b) strcmp(kindOf(b), 'time'), obs));
volt = obs(cellfun(@(b) strcmp(kindOf(b), 'voltage'), obs));
assertEqual(testCase, numel(spk), 1, 'one time observation, the spikes row');
assertEqual(testCase, numel(volt), 1, 'one voltage observation, the n-trode row');
o = spk{1};
verifyEqual(testCase, char(did2.document.blockOf(o, 'statement').variable.node), 'GO:0001508');
verifyEqual(testCase, char(did2.document.blockOf(o, 'statement').variable.name), 'action potential');
verifyEqual(testCase, depVal(o, 'entity_id'), 'spec_k', 'about the animal');
entities = entitiesOf(out);
verifyTrue(testCase, did2.convert.hasSpikeTimesVariable(o));
verifyFalse(testCase, did2.convert.isSpikeTimesObservation(o, entities), ...
    'about the animal, the spike-time variable is a recording, not a unit''s train');
% the control: a voltage recording is unchanged
verifyEqual(testCase, char(did2.document.blockOf(volt{1}, 'statement').variable.node), 'AFO:AFR_0001916');
verifyFalse(testCase, did2.convert.isSpikeTimesObservation(volt{1}, entities));
% the control: the same observation about a sorted unit is a unit's train
% flat (UPDATED 2026-12-16: a nested v2 stub until [no nested v2 governs
% stored documents], Jess Haley, 2026-12-15; did-schema#569)
unit = struct('document_class', struct('class_name', 'entity'), 'id', 'spec_k', ...
    'entity_type', struct('node', 'CL:0000000', 'name', 'cell'));
verifyTrue(testCase, did2.convert.isSpikeTimesObservation(o, containers.Map({'spec_k'}, {unit})));
% the bare name "spike" is no longer written
if ~isempty(unregistered)
    verifyFalse(testCase, any(strcmpi({unregistered.name}, 'spike')), ...
        'the bare name "spike" was written');
end
end

% A stimulator type decomposes into a `term_manipulation` (#66 increment 3, the
% T3 direction) -- NOT an observation; an unmapped type (lick-spout) is Guard A
% and still emits nothing. Split into named micro-checks: the migrator test
% harness reports only the FAILING TEST NAME (no per-assertion diagnostic), so
% each fact gets its own name to localise a regression.
function [out, rep, manips] = stimDecompose()
subj = subjectBody('spec_s', 'sess_s', 'L');
stim = elementBody('stim_1', 'sess_s', 'stim', '1', 'stimulator', 1, 'spec_s');
ing  = ingestedWithRows('ing_s', 'sess_s', 't0s', { ...
    {'stim', '1', 'stimulator', 'L'}, ...
    {'lick', '',  'lick-spout', 'L'}});
[out, rep] = decompose({sessionBody('sd_s', 'sess_s', 'ref'), subj, stim, ing});
manips = bodiesNamed(out, 'migrated_probemap_manipulation');
end

function testStimProbeRowsTotal(testCase)
[~, rep, ~] = stimDecompose(); verifyEqual(testCase, rep.probe_rows_total, 2);
end
function testStimRowsStimulator(testCase)
[~, rep, ~] = stimDecompose(); verifyEqual(testCase, rep.rows_stimulator, 1);
end
function testStimRowsUnresolved(testCase)
[~, rep, ~] = stimDecompose(); verifyEqual(testCase, rep.rows_unresolved_modality, 1);
end
function testStimObservationsEmittedZero(testCase)
[~, rep, ~] = stimDecompose(); verifyEqual(testCase, rep.observations_emitted, 0);
end
function testStimManipulationsEmittedNoneOnACarriedEpoch(testCase)
% INVERTED 2026-11-30 (was testStimManipulationsEmittedOne) for [no
% stimulator manipulation on a carried row] (Jess Haley, 2026-11-30, did-schema
% docs/plans/did_v2_go_forward_class_audit.md): the lick-spout row and the
% stimulator's unwirable row have no home, so the v1 epochfiles_ingested is
% carried whole and already holds the stimulator row
[~, rep, ~] = stimDecompose(); verifyEqual(testCase, rep.manipulations_emitted, 0);
end
function testStimRowWithNoWiringOnACarriedEpochWritesNoManipulation(testCase)
% INVERTED 2026-11-30 (was testStimRowWithNoWiringKeepsItsManipulation):
% [stimulator manipulation dropped] (Jess Haley, 2026-11-09) kept a
% manipulation for a row with no wiring relation; [no stimulator manipulation
% on a carried row] (Jess Haley, 2026-11-30) writes none when the row's v1
% epochfiles_ingested is carried whole. The control, the same kind of row on
% a converted epoch, is testStimConvertedRowWithNoWiringKeepsItsManipulation.
[out, rep, manips] = stimDecompose();
verifyEqual(testCase, rep.rows_stimulator, 1, 'denominator');
verifyEqual(testCase, rep.stimulator_manipulations_not_written_row_carried, 1);
verifyEqual(testCase, rep.stimulator_manipulations_kept_no_wiring, 0);
verifyEqual(testCase, rep.stimulator_manipulations_not_written, 0);
verifyEmpty(testCase, manips);
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
src = bodiesOfClass(out, 'epochfiles_ingested');
assertEqual(testCase, numel(src), 1, 'premise: the v1 epochfiles_ingested is carried whole');
verifyNotEmpty(testCase, strfind(src{1}.epochfiles_ingested.epochprobemap, ...
    sprintf('stim\t1\tstimulator\t')), 'the carried document holds the stimulator row');
end

% THE CONTROL: the same stimulator row on an epoch that converts (every row
% has a home: the row names no devicestring, so it has no channels to wire,
% and the document names its filenavigator). No corpus has this case
% (VH-Lab/DID-matlab#486, 2026-11-30: a row with no channels occurs 0 times).
% TYP is the stimulator's v1 type, for its row and its element.
function [out, rep, manips] = stimConvertedDecompose(typ)
if nargin < 1; typ = 'stimulator'; end
subj = subjectBody('spec_v', 'sess_v', 'L');
stim = elementBody('stim_v', 'sess_v', 'stim', '1', typ, 1, 'spec_v');
ing  = ingestedWithDeviceRows('ing_v', 'sess_v', 't0v', {{'stim', '1', typ, '', 'L'}});
% the rig that ingested the epoch (its navigator nav_1): a stated rig's epoch
% file list points at its device ([rig v1 ids by own file; syncgraph rebuilt]
% (1)); until 2026-12-15 [configuration shape removed] the manifest kept the
% navigator's id whatever the batch held
daq  = daqsystemOnNavigator('acqsys_v', 'sess_v', 'intan1', 'nav_1');
[out, rep] = decompose({sessionBody('sd_v', 'sess_v', 'ref'), subj, stim, daq, ing});
manips = bodiesNamed(out, 'migrated_probemap_manipulation');
end

function testStimConvertedRowWithNoWiringKeepsItsManipulation(testCase)
% [stimulator manipulation dropped] (Jess Haley, 2026-11-09): a row with no
% wiring relation keeps its manipulation when its epoch converts; [no
% stimulator manipulation on a carried row] (Jess Haley, 2026-11-30): "For a
% row whose epoch is converted ..., keep writing the manipulation"
[out, rep, manips] = stimConvertedDecompose('stimulator');
verifyEqual(testCase, rep.rows_stimulator, 1, 'denominator');
% UPDATED 2026-12-29 ([ingested epochs keep their source files]): the epoch
% converts by RETIRING its epochfiles_ingested (it lists no file, and the
% manipulation made of its row survives); no ingestion_manifest is written
assertEqual(testCase, rep.epochfiles_retired, 1, 'premise: the epoch converts');
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
verifyEmpty(testCase, bodiesOfClass(out, 'epochfiles_ingested'));
verifyEqual(testCase, rep.stimulator_manipulations_kept_no_wiring, 1);
verifyEqual(testCase, rep.stimulator_manipulations_not_written_row_carried, 0);
verifyEqual(testCase, rep.stimulator_manipulations_withheld_manifest_kept, 0);
verifyEqual(testCase, rep.manipulations_emitted, 1);
verifyEqual(testCase, numel(manips), 1);
end

function testAnEpochsFileListIsItsByLocationBodiesAndTheSourceRetires(testCase)
% [manifest file list is file_paths] (Jess Haley, 2026-12-01, did-schema
% #414) wrote the list as ingestion_manifest.file_paths WITHOUT v1's leading
% 'epochid://<epoch_id>' entry. REPLACED 2026-12-29 by [ingested epochs keep
% their source files] (Jess Haley, 2026-12-29, did-schema
% docs/plans/did_v2_go_forward_class_audit.md) and [files belong to the data
% they hold]: no manifest is written; every path of the list is a
% by-location body of the epoch (the 'epochid://' entry names the epoch, not
% a file, and is none), the source retires, and the pass records, in the
% list's order, the bodies it became, with its epoch and rig device, for the
% round trip (result.batch_pass_outputs). Was: the stimulator row only; a
% recording row is added so a statement of the epoch owns its files (a
% stimulator-only epoch with no presentation keeps its document: see
% testAStimulatorOnlyEpochWithFilesAndNoPresentationIsKeptWhole).
subj = subjectBody('spec_fp', 'sess_fp', 'L');
stim = elementBody('stim_fp', 'sess_fp', 'stim', '1', 'stimulator', 1, 'spec_fp');
el   = elementBody('el_fp', 'sess_fp', 'p', '1', 'n-trode', 1, 'spec_fp');
ing  = ingestedWithDeviceRows('ing_fp', 'sess_fp', 't0fp', { ...
    {'stim', '1', 'stimulator', '', 'L'}, {'p', '1', 'n-trode', 'intan1:ai1-4', 'L'}});
ing.epochfiles_ingested.files = {'epochid://t0fp', '/data/t0fp/a.rhd', '/data/t0fp/a.dat'};
% the rig that ingested the epoch (its navigator nav_1), as in
% stimConvertedDecompose
daq  = daqsystemOnNavigator('acqsys_fp', 'sess_fp', 'intan1', 'nav_1');
[out, rep] = decompose({sessionBody('sd_fp', 'sess_fp', 'ref'), subj, stim, el, daq, ing});
verifyEqual(testCase, rep.rename_skipped_non_path_entry, 0);
verifyEqual(testCase, [rep.manifest_entries_epochid, rep.manifest_entries_path, ...
    rep.manifest_entries_not_a_path], [1 2 0], 'denominator: the list''s entries');
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'), 'no ingestion_manifest is written');
assertEqual(testCase, [rep.epochfiles_retire_candidates, rep.epochfiles_retired], [1 1], ...
    'premise: the epoch converts');
verifyEmpty(testCase, docById(out, 'ing_fp'), 'the source retires');
bodies = bodiesOfClass(out, 'opaque_body');
locs = cellfun(@(b) char(b.files.file_info(1).locations.location), bodies, 'UniformOutput', false);
verifyEqual(testCase, sort(locs), sort({'/data/t0fp/a.rhd', '/data/t0fp/a.dat'}), ...
    'every path of the list is a by-location body; the epoch entry is none');
% the record the round trip reads: the bodies in the list's order, then
% the epoch and the rig device
assertTrue(testCase, isfield(out, 'batch_pass_outputs'));
recs = out.batch_pass_outputs(strcmp({out.batch_pass_outputs.id}, 'ing_fp'));
assertNumElements(testCase, recs, 1, 'one record of what the retired source became');
verifyEqual(testCase, recs.pass, 'did2.convert.resolveEpochProbemap');
recLocs = cellfun(@(i) char(docById(out, i).files.file_info(1).locations.location), ...
    recs.output_ids, 'UniformOutput', false);
verifyEqual(testCase, recLocs, {'/data/t0fp/a.rhd', '/data/t0fp/a.dat'}, 'in the list''s order');
assertNumElements(testCase, recs.context_ids, 2);
ep = docById(out, recs.context_ids{1});
verifyEqual(testCase, char(did2.document.blockOf(ep, 'entity').local_identifier), 't0fp', ...
    'the first context document is the epoch');
verifyEqual(testCase, recs.context_ids{2}, rigDeviceOf(out, 'acqsys_fp'), ...
    'the second context document is the rig device');
end

function testAStimulatorOnlyEpochWithFilesAndNoPresentationIsKeptWhole(testCase)
% [ingested epochs keep their source files] (Jess Haley, 2026-12-29): an
% epoch's files are bodies of the statements whose data they hold. A
% stimulator-only epoch whose stimulus log matches no presentation has no
% statement to own its files (as [an unmatched stimulus log is carried as v1],
% Jess Haley, 2026-12-26, keeps such a log), so its v1 document is kept
% whole (carry-190, retire_kept_files_not_carried) rather than lose the
% paths; its manipulation is withheld, as the kept document holds the row
% ([no stimulator manipulation on a carried row]).
subj = subjectBody('spec_fq', 'sess_fq', 'L');
stim = elementBody('stim_fq', 'sess_fq', 'stim', '1', 'stimulator', 1, 'spec_fq');
ing  = ingestedWithDeviceRows('ing_fq', 'sess_fq', 't0fq', {{'stim', '1', 'stimulator', '', 'L'}});
ing.epochfiles_ingested.files = {'epochid://t0fq', '/data/t0fq/a.rhd'};
daq  = daqsystemOnNavigator('acqsys_fq', 'sess_fq', 'intan1', 'nav_1');
[out, rep] = decompose({sessionBody('sd_fq', 'sess_fq', 'ref'), subj, stim, daq, ing});
verifyEqual(testCase, rep.epochfiles_retire_candidates, 1, 'denominator: every row has a home');
verifyEqual(testCase, [rep.epochfiles_retired, rep.retire_kept_files_not_carried], [0 1]);
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
verifyNotEmpty(testCase, docById(out, 'ing_fq'), 'the v1 document is kept whole');
verifyEqual(testCase, rep.stimulator_manipulations_withheld_manifest_kept, 1);
verifyEqual(testCase, rep.manipulations_emitted, 0);
verifyEmpty(testCase, bodiesNamed(out, 'migrated_probemap_manipulation'));
d = carryNoteOf(out, 'ing_fq');
verifyTrue(testCase, startsWith(d, '[carry-190] needs_mapping: not retired, so kept whole: '), d);
verifyTrue(testCase, contains(d, '(retire_kept_files_not_carried)'), d);
end

function testANonPathFileEntryKeepsTheEpochFileAndCitesCarry190(testCase)
% [manifest file list is file_paths]: "the build refuses, rather than drops,
% a non-path entry": an entry after the leading 'epochid://' one that is not a
% path (another 'scheme://' entry, or an empty one) keeps the
% epochfiles_ingested whole, counted, citing carry-190
subj = subjectBody('spec_np', 'sess_np', 'L');
stim = elementBody('stim_np', 'sess_np', 'stim', '1', 'stimulator', 1, 'spec_np');
ing  = ingestedWithDeviceRows('ing_np', 'sess_np', 't0np', {{'stim', '1', 'stimulator', '', 'L'}});
ing.epochfiles_ingested.files = {'epochid://t0np', '/data/a.rhd', 'epochid://other'};
[out, rep] = decompose({sessionBody('sd_np', 'sess_np', 'ref'), subj, stim, ing});
verifyEqual(testCase, rep.rename_skipped_non_path_entry, 1);
% the per-run count of entry kinds ([manifest file list is file_paths]: "a
% scan reports every entry kind")
verifyEqual(testCase, [rep.manifest_entries_epochid, rep.manifest_entries_path, ...
    rep.manifest_entries_not_a_path], [1 1 1]);
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'), 'no manifest');
verifyEqual(testCase, numel(bodiesOfClass(out, 'epochfiles_ingested')), 1, 'kept whole');
d = carryNoteOf(out, 'ing_np');
verifyTrue(testCase, startsWith(d, '[carry-190] needs_mapping: '), d);
verifyTrue(testCase, contains(d, ['epoch "t0np" lists a file entry that is not a ' ...
    'path: "epochid://other" (rename_skipped_non_path_entry)']), d);
end

function testAConvertedRowsManipulationTakesTheDevicesRegisteredKind(testCase)
% [no stimulator manipulation on a carried row] (Jess Haley, 2026-11-30): the
% manipulation's term is "the device's registered kind from
% did2.convert.elementDeviceKind where one exists, and SNOMEDCT:36645008
% "Stimulator" otherwise". Cases: two kinds that are not Stimulator, the
% stimulator's own kind, and (the control) two types with no kind.
cases = {
    'intraoral-cannula', 'NCIT:C50343'
    'optogenetic-fiber', 'NCIT:C50358'
    'stimulator',        'SNOMEDCT:36645008'
    'display',           'SNOMEDCT:36645008'
    'n-LED',             'SNOMEDCT:36645008'};
for i = 1:size(cases, 1)
    typ = cases{i, 1};
    kind = did2.convert.elementDeviceKind(typ);
    if any(strcmp(typ, {'display', 'n-LED'}))
        assertEmpty(testCase, kind, ['premise: no device kind for ' typ]);
    else
        assertEqual(testCase, char(kind.node), cases{i, 2}, ['premise: the kind of ' typ]);
    end
    [~, rep, manips] = stimConvertedDecompose(typ);
    assertEqual(testCase, rep.manipulations_emitted, 1, ['one manipulation for ' typ]);
    assertEqual(testCase, numel(manips), 1, typ);
    m = manips{1};
    verifyEqual(testCase, char(did2.unittest.helpers.valueCell(m).node), cases{i, 2}, ['value of ' typ]);
    verifyEqual(testCase, char(did2.document.blockOf(m, 'statement').variable.node), cases{i, 2}, ['variable of ' typ]);
    if ~strcmp(typ, 'stimulator')
        % the registered kind's name, not the v1 word (for `stimulator` the
        % two coincide: SNOMEDCT:36645008 is named "Stimulator")
        verifyNotEqual(testCase, lower(char(did2.unittest.helpers.valueCell(m).name)), lower(typ), ...
            ['the term of ' typ ' is not its v1 word']);
    end
end
end
function testStimNoObservationBody(testCase)
[out, ~, ~] = stimDecompose();
verifyEmpty(testCase, bodiesNamed(out, 'migrated_probemap_observation'));
end

function testStimNotQuarantined(testCase)
[~, rep, ~] = stimDecompose();
verifyEqual(testCase, rep.fold_quarantined, 0);
end

function testStimOneManipulationValidatedAndEmitted(testCase)
% on a converted epoch (stimConvertedDecompose; 2026-11-30, [no stimulator
% manipulation on a carried row])
[~, ~, manips] = stimConvertedDecompose();
verifyEqual(testCase, numel(manips), 1);
end

function testStimManipulationClassSubjectAnchor(testCase)
[~, ~, manips] = stimConvertedDecompose();
assertNotEmpty(testCase, manips);
m = manips{1};
verifyEqual(testCase, char(did2.unittest.helpers.classKey(m)), 'manipulation+term');
verifyEqual(testCase, depVal(m, 'entity_id'), 'spec_v');
verifyNotEmpty(testCase, depVal(m, 'time_reference_id'));
end


function testStimManipulationCarriesTheStimulatorType(testCase)
% UPDATED for #88: no storage_mode; the stimulator's term is the variable and the
% term value. UPDATED 2026-11-30 ([no stimulator manipulation on a carried
% row]): on a converted epoch, the term is the stimulator's device kind,
% SNOMEDCT:36645008 "Stimulator", by node.
[~, ~, manips] = stimConvertedDecompose('stimulator');
assertNotEmpty(testCase, manips);
m = manips{1};
verifyEqual(testCase, char(did2.document.blockOf(m, 'statement').variable.node), 'SNOMEDCT:36645008');
verifyEqual(testCase, char(did2.unittest.helpers.valueCell(m).node), 'SNOMEDCT:36645008');
verifyEqual(testCase, lower(char(did2.document.blockOf(m, 'statement').variable.name)), 'stimulator');
verifyEqual(testCase, lower(char(did2.unittest.helpers.valueCell(m).name)), 'stimulator');
end


% ===================== the device half (increment 2) ==================

% ---- #73 review item 61: the epoch's metadata archive ---------------------
% "data.bin (a .nbf.tgz of the epoch's parsed stimulus parameters, written by
% NDI metadatareader.ingest_epochfiles) becomes an opaque_body owned by the
% stimulator's term_manipulation for that epoch." The archive is found through
% the acquisition system: its epoch_file_pattern_id is the epochfiles'
% filenavigator_id and its epoch_parameter_reader_id (the v1
% daqmetadatareader_id_#) is the archive's daqmetadatareader_id, at the same
% epoch string. Fixtures follow the writer (NDI origin/main
% +ndi/+daq/metadatareader.m ingest_epochfiles: epochid block,
% daqmetadatareader_id edge, one file `data.bin` added from
% [metadatafile '.nbf.tgz']).
function [out, rep] = metadataDecompose(archiveEpoch)
subj = subjectBody('spec_m', 'sess_m', 'L');
stim = elementBody('stim_m', 'sess_m', 'stim', '1', 'stimulator', 1, 'spec_m');
daq = daqsystemBody('acqsys_m', 'sess_m', 'stimdev');
daq.depends_on = struct('name', {'filenavigator_id', 'daqreader_id', ...
    'daqmetadatareader_id_1'}, 'value', {'nav_1', 'rdr_m', 'mdr_m'});
ing = ingestedWithRows('ing_m', 'sess_m', 't0m', {{'stim', '1', 'stimulator', 'L'}});
[out, rep] = decompose({sessionBody('sd_m', 'sess_m', 'ref'), subj, stim, daq, ...
    metadataArchiveBody('mda_m', 'sess_m', 'mdr_m', archiveEpoch), ing});
end

function v1 = metadataArchiveBody(docId, sessionId, readerId, epochId)
v1 = struct();
v1.document_class = struct( ...
    'definition',         '$NDIDOCUMENTPATH/ingestion/daqmetadatareader_epochdata_ingested.json', ...
    'validation',         '$NDISCHEMAPATH/ingestion/daqmetadatareader_epochdata_ingested_schema.json', ...
    'class_name',         'daqmetadatareader_epochdata_ingested', ...
    'property_list_name', 'daqmetadatareader_epochdata_ingested', ...
    'class_version',      1, ...
    'superclasses',       struct('definition', ...
        {'$NDIDOCUMENTPATH/base.json', '$NDIDOCUMENTPATH/epochid.json'}));
v1.depends_on = struct('name', 'daqmetadatareader_id', 'value', readerId);
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
v1.epochid = struct('epochid', epochId);
v1.daqmetadatareader_epochdata_ingested = struct();
v1.files = struct('file_list', {{'data.bin'}}, ...
    'file_info', struct('name', 'data.bin', 'locations', struct( ...
        'delete_original', 0, 'uid', 'umd', 'location', '/tmp/abc123.nbf.tgz', ...
        'parameters', '', 'location_type', 'file', 'ingest', 1)));
end

function testAMetadataArchiveIsLeftForNdisSecondPass(testCase)
% INVERTS testAMetadataArchiveBecomesTheStimulatorManipulationsBody (#73 review
% item 61). Decided by Jess Haley, 2026-10-26 [ingested stimulus file is a body
% of the presentation]: the archive becomes a body of the epoch's
% stimulus-presentation manipulation, made by NDI's second pass
% (ndi.migrate.internal.ingestedStimulusBodies); this pass no longer folds it,
% and the document stays the clean v1 carry, counted.
[out, rep] = metadataDecompose('t0m');
verifyEqual(testCase, rep.metadata_archives_inspected, 1);
verifyEqual(testCase, rep.metadata_archives_carried_for_ndi, 1);
d = docById(out, 'mda_m');
assertNotEmpty(testCase, d);
verifyEqual(testCase, char(did2.unittest.helpers.classKey(d)), ...
    'daqmetadatareader_epochdata_ingested');
verifyEqual(testCase, char(d.document_class.schema_version), 'did_v1');
verifyEmpty(testCase, bodiesOfClass(out, 'opaque_body'), ...
    'no body is made from the archive here');
end

function testADerivedReadModeIsNotAChannelTypeAndIsCounted(testCase)
% Jess Haley 2026-10-22 [channel types]: NDI's eight derived read modes (dep,
% den, dimp, dimn, aep, aen, aimp, aimn) are not channel types and get no term.
% A devicestring naming one mints no wiring relation (a condition's variable is
% a channel type) and is counted, as the unbindable row and as a read mode.
subj = subjectBody('spec_r', 'sess_r', 'L');
daq  = daqsystemBody('acqsys_r', 'sess_r', 'intan1');
ing  = ingestedWithDeviceRows('ing_r', 'sess_r', 't0r', { ...
    {'p', '', 'n-trode', 'intan1:dep1;ai3', 'L'}});
[~, rep] = decompose({sessionBody('sd_r', 'sess_r', 'ref'), subj, daq, ing});
verifyEqual(testCase, rep.device_strings_seen, 1, 'denominator');
verifyEqual(testCase, rep.wiring_relations_minted, 0);
verifyEqual(testCase, rep.channels_unbindable_type, 1);
verifyEqual(testCase, rep.channels_derived_read_mode, 1);
end

function testARigWithNoDaqsystemGetsNoSystemAndIsCounted(testCase)
% Jess Haley 2026-10-22 [rig minting with edges] (2a): a devicestring naming
% a rig with no daqsystem gets no system (never a name-only one) and is
% counted once per (session, rig). UPDATED 2026-12-15 ([configuration shape
% removed]): a rig is its stated `device` entity, so "no system" is no
% device entity, where it was no acquisition configuration.
subj = subjectBody('spec_n', 'sess_n', 'L');
ing  = ingestedWithDeviceRows('ing_n', 'sess_n', 't0n', { ...
    {'p', '', 'n-trode', 'ghostrig:ai1', 'L'}, {'q', '', 'n-trode', 'ghostrig:ai2', 'L'}});
[out, rep] = decompose({sessionBody('sd_n', 'sess_n', 'ref'), subj, ing});
verifyEqual(testCase, rep.device_strings_seen, 2, 'denominator');
verifyEqual(testCase, rep.device_acqsystem_resolved, 0);
verifyEqual(testCase, rep.device_acqsystem_unresolved, 2);
verifyEqual(testCase, rep.rigs_without_daqsystem, 1);
verifyEmpty(testCase, bodiesOfClass(out, 'device'), 'no name-only rig device');
% [probe wiring is a relation]: with no rig there is no parent to wire the
% channels to, so the rows have no v2 home for them and the v1 document is
% carried whole, its devicestring intact
verifyEqual(testCase, rep.rows_unwirable, 2);
verifyEqual(testCase, rep.wiring_relations_minted, 0);
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
verifyNotEmpty(testCase, bodiesOfClass(out, 'epochfiles_ingested'));
end

function testDeviceStringResolvesAcqSystemAndParsesGroupedChannels(testCase)
% Jess Haley 2026-11-01 [probe wiring is a relation], [wiring relation term]:
% the observation names its system (acquisition_system_id) and the probe is
% `connected to` (RO:0002170) that system by a directed_relation timed by the
% epoch's anchor, one condition per channel type: variable the channel-type
% term, value the matrix of that type's numbers.
subj = subjectBody('spec_d', 'sess_d', 'L');
el   = elementBody('el_d', 'sess_d', 'p', '1', 'n-trode', 1, 'spec_d');
daq  = daqsystemBody('acqsys_d', 'sess_d', 'intan1');
ing  = ingestedWithDeviceRows('ing_d', 'sess_d', 't0d', { ...
    {'p', '1', 'n-trode', 'intan1:ai27-28,45;di0-2', 'L'}});
% the epoch was ingested by the rig's navigator: a stated rig's epoch file list
% points at its device ([rig v1 ids by own file; syncgraph rebuilt] (1))
ing.depends_on.value = 'nav_acqsys_d';
[out, rep] = decompose({sessionBody('sd_d', 'sess_d', 'ref'), subj, el, daq, ing});
verifyEqual(testCase, rep.device_strings_seen, 1);
verifyEqual(testCase, rep.device_acqsystem_resolved, 1);
verifyEqual(testCase, rep.device_acqsystem_unresolved, 0);
verifyEqual(testCase, rep.device_channels_parsed, 1);
verifyEqual(testCase, rep.device_channels_unparsable, 0);
obs = bodiesNamed(out, 'migrated_probemap_observation');
verifyEqual(testCase, numel(obs), 1);
verifyEqual(testCase, depVal(obs{1}, 'acquisition_system_id'), 'acqsys_d');
verifyEmpty(testCase, depVal(obs{1}, 'acquisition_channels_id'));
verifyEmpty(testCase, bodiesOfClass(out, 'acquisition_channels'));
verifyEqual(testCase, rep.wiring_relations_minted, 1);
w = wiringOf(out, obs{1});
verifyNotEmpty(testCase, w, 'the probe has no wiring relation');
verifyEqual(testCase, char(did2.document.blockOf(w, 'directed_relation').relation.node), 'RO:0002170');
verifyEqual(testCase, char(did2.document.blockOf(w, 'directed_relation').relation.name), 'connected to');
verifyEqual(testCase, depVal(w, 'child_id'), depVal(obs{1}, 'instrument_id'));
% the parent is the rig's device entity, not the configuration (Jess Haley
% 2026-11-19 [acquisition system is a device entity])
verifyEqual(testCase, depVal(w, 'parent_id'), rigDeviceOf(out, 'acqsys_d'));
dev = docById(out, rigDeviceOf(out, 'acqsys_d'));
verifyEqual(testCase, did2.unittest.helpers.classKey(dev), 'device');
verifyEqual(testCase, char(did2.document.blockOf(dev, 'entity').name), 'intan1');
% [local identifier required only where looked up] (Jess Haley, 2026-11-19):
% the rig's device writes `name` only
verifyTrue(testCase, ~isfield(did2.document.blockOf(dev, 'entity'), 'local_identifier') || isempty(did2.document.blockOf(dev, 'entity').local_identifier));
verifyEqual(testCase, rep.wiring_parent_device, 1);
verifyEqual(testCase, rep.rows_unwirable_rig_no_device, 0);
verifyEqual(testCase, rep.rig_devices_indexed, 1, 'denominator: the rigs with a device');
verifyEqual(testCase, depVal(w, 'time_reference_id'), depVal(obs{1}, 'time_reference_id'));
ch = did2.document.blockOf(w, 'directed_relation').conditions;
verifyEqual(testCase, numel(ch), 2);
verifyEqual(testCase, char(ch(1).variable.node), 'EMPTY:0000370');   % ai ([channel types])
verifyEqual(testCase, double(ch(1).numeric(:))', [27 28 45]);
verifyEqual(testCase, char(ch(2).variable.node), 'EMPTY:0000372');   % di
verifyEqual(testCase, double(ch(2).numeric(:))', [0 1 2]);
% every row decomposed, so the source retires (UPDATED 2026-12-29: it was
% renamed to the manifest; [ingested epochs keep their source files]: no
% manifest is written, and it lists no file, so its observation holds it)
verifyEqual(testCase, [rep.epochfiles_retire_candidates, rep.epochfiles_retired], [1 1]);
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
verifyEmpty(testCase, bodiesOfClass(out, 'epochfiles_ingested'));
end

% ===================== the rename-thin guard (increment 3) =============

function testAProbeInSeveralRowsIsOneWiringInRowOrder(testCase)
% Decided by Jess Haley, 2026-11-03 [probe in several rows is one wiring]: a
% probe listed in several rows of one probe map is ONE `connected to` relation
% per acquisition system holding all its rows' channels, and the rows' alike
% statements merge into one. Guard (1): the channels are kept in row order,
% never sorted (ai2 before ai1 stays [2 1]).
subj = subjectBody('spec_m', 'sess_m', 'L');
el   = elementBody('el_m', 'sess_m', 'p', '1', 'n-trode', 1, 'spec_m');
daq  = daqsystemBody('acqsys_m', 'sess_m', 'intan1');
ing  = ingestedWithDeviceRows('ing_m', 'sess_m', 't0m', { ...
    {'p', '1', 'n-trode', 'intan1:ai2', 'L'}, ...
    {'p', '1', 'n-trode', 'intan1:ai1', 'L'}, ...
    {'p', '1', 'n-trode', 'intan1:di4', 'L'}});
% the epoch was ingested by the rig's navigator: a stated rig's epoch file list
% points at its device ([rig v1 ids by own file; syncgraph rebuilt] (1))
ing.depends_on.value = 'nav_acqsys_m';
[out, rep] = decompose({sessionBody('sd_m', 'sess_m', 'ref'), subj, el, daq, ing});
verifyEqual(testCase, rep.probe_rows_total, 3, 'denominator');
verifyEqual(testCase, rep.device_strings_seen, 3);
verifyEqual(testCase, rep.wiring_several_rows_merged, 1);
verifyEqual(testCase, rep.wiring_several_rows_folded, 2);
verifyEqual(testCase, rep.wiring_several_rows_disagree, 0);
verifyEqual(testCase, rep.wiring_relations_minted, 1);
obs = bodiesNamed(out, 'migrated_probemap_observation');
verifyEqual(testCase, numel(obs), 1, 'the rows'' alike statements are one');
w = wiringOf(out, obs{1});
verifyNotEmpty(testCase, w);
verifyEqual(testCase, depVal(w, 'parent_id'), rigDeviceOf(out, 'acqsys_m'));
ch = did2.document.blockOf(w, 'directed_relation').conditions;
verifyEqual(testCase, numel(ch), 2);
verifyEqual(testCase, char(ch(1).variable.node), 'EMPTY:0000370');   % ai
verifyEqual(testCase, double(ch(1).numeric(:))', [2 1], 'row order, never sorted');
verifyEqual(testCase, char(ch(2).variable.node), 'EMPTY:0000372');   % di
verifyEqual(testCase, double(ch(2).numeric(:))', 4);
% every row has its home, so the source retires (UPDATED 2026-12-29: it was
% renamed to the manifest; no manifest is written since [ingested epochs
% keep their source files])
verifyEqual(testCase, [rep.epochfiles_retire_candidates, rep.epochfiles_retired], [1 1]);
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
verifyEmpty(testCase, bodiesOfClass(out, 'epochfiles_ingested'));
end

function testAStimulatorOncePerMarkerChannelIsOneWiringAndNoManipulation(testCase)
% B and Dab: a stimulator listed once per channel (mk1, mk2, mk3, e1, md1).
% [stimulator manipulation dropped] (Jess Haley, 2026-11-09): its rows are one
% wiring relation and write no manipulation; the wiring and its epoch anchor
% are kept for them, and every row has its home. UPDATED 2026-12-29 ([ingested
% epochs keep their source files]): the source was renamed to the manifest;
% no manifest is written now, and as it lists no file and no statement is
% made of its rows (the wiring holds them, timed for the epoch), nothing
% holds its own record, so it is kept whole (retire_kept_nothing_made)
subj = subjectBody('spec_k', 'sess_k', 'L');
stim = elementBody('stim_k', 'sess_k', 'vis', '1', 'stimulator', 1, 'spec_k');
daq  = daqsystemBody('acqsys_k', 'sess_k', 'vis');
ing  = ingestedWithDeviceRows('ing_k', 'sess_k', 't0k', { ...
    {'vis', '1', 'stimulator', 'vis:mk1', 'L'}, ...
    {'vis', '1', 'stimulator', 'vis:mk2', 'L'}, ...
    {'vis', '1', 'stimulator', 'vis:mk3', 'L'}, ...
    {'vis', '1', 'stimulator', 'vis:e1', 'L'}, ...
    {'vis', '1', 'stimulator', 'vis:md1', 'L'}});
% the epoch was ingested by the rig's navigator: a stated rig's epoch file list
% points at its device ([rig v1 ids by own file; syncgraph rebuilt] (1))
ing.depends_on.value = 'nav_acqsys_k';
[out, rep] = decompose({sessionBody('sd_k', 'sess_k', 'ref'), subj, stim, daq, ing});
verifyEqual(testCase, rep.probe_rows_total, 5, 'denominator');
verifyEqual(testCase, rep.wiring_several_rows_merged, 1);
verifyEqual(testCase, rep.wiring_several_rows_folded, 4);
verifyEqual(testCase, rep.rows_stimulator, 1);
verifyEqual(testCase, rep.stimulator_manipulations_not_written, 1);
verifyEqual(testCase, rep.manipulations_emitted, 0);
verifyEmpty(testCase, bodiesNamed(out, 'migrated_probemap_manipulation'));
w = wiringsOfChild(out, 'stim_k');
assertEqual(testCase, numel(w), 1, 'the stimulator''s one wiring relation is kept');
verifyEqual(testCase, depVal(w{1}, 'parent_id'), rigDeviceOf(out, 'acqsys_k'));
anchor = docById(out, depVal(w{1}, 'time_reference_id'));
verifyNotEmpty(testCase, anchor, 'the wiring''s epoch anchor is kept');
ch = did2.document.blockOf(w{1}, 'directed_relation').conditions;
verifyEqual(testCase, arrayfun(@(c) char(c.variable.node), ch, 'UniformOutput', false), ...
    {'EMPTY:0000377', 'EMPTY:0000376', 'NCIT:C52095'});   % mk, e, md
verifyEqual(testCase, double(ch(1).numeric(:))', [1 2 3]);
verifyEqual(testCase, rep.epochfiles_retire_candidates, 1, 'every row has its home');
verifyEqual(testCase, [rep.epochfiles_retired, rep.retire_kept_nothing_made], [0 1]);
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
verifyNumElements(testCase, bodiesOfClass(out, 'epochfiles_ingested'), 1, 'kept whole');
end

function testAStimulatorRowOfAnotherTypeIsCarriedWithNoManipulation(testCase)
% [unreachable element branches removed] (Jess Haley, 2026-11-30, did-schema
% docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486): a
% stimulator row whose type is not its element's kept its manipulation
% (stimulator_manipulations_kept_other_type) until [probe map type mismatch
% is malformed] (Jess Haley, 2026-11-30) carried such an element whole in
% pass 1 (carry-170). The branch and its counter are removed: the element of
% this batch is carried, and no manipulation is written for its row.
% CONTROL: testStimConvertedRowWithNoWiringKeepsItsManipulation, a row of
% the element's own type, writes one.
subj = subjectBody('spec_t', 'sess_t', 'L');
stim = elementBody('stim_t', 'sess_t', 'vis', '1', 'stimulator', 1, 'spec_t');
daq  = daqsystemBody('acqsys_t', 'sess_t', 'vis');
ing  = ingestedWithDeviceRows('ing_t', 'sess_t', 't0t', { ...
    {'vis', '1', 'display', 'vis:mk1', 'L'}});
[out, rep] = decompose({sessionBody('sd_t', 'sess_t', 'ref'), subj, stim, daq, ing});
verifyTrue(testCase, any(strcmp(carriedIds(out), 'stim_t')), ...
    'the stimulator whose row names another type is carried whole');
verifyEqual(testCase, rep.manipulations_emitted, 0);
verifyEmpty(testCase, bodiesNamed(out, 'migrated_probemap_manipulation'));
verifyFalse(testCase, isfield(rep, 'stimulator_manipulations_kept_other_type'), ...
    'the kept-other-type branch and its counter are gone');
end

function testAStimulatorRowNamingAnotherSubjectIsCarriedWhole(testCase)
% Decided by Jess Haley, 2026-11-26 [element whose probe maps name another
% subject is malformed] (did-schema did_v2_go_forward_class_audit.md; built
% in migrators_j.element, carry-170): the stimulator's subject is spec_m1 and
% its row names spec_m2, so it is malformed v1 and carried whole. As for a
% probe recorded from two subjects (testAProbeRecordedFromTwoSubjectsIsCarriedWhole),
% its row then has no probe entity to wire: no wiring relation, and the v1
% epochfiles_ingested is carried whole beside the row's statement
% (rows_unwirable), which names the subject the row names and, with its
% element carried, no instrument. INVERTED 2026-11-26: until then the row
% kept a wired Stimulator manipulation under the [stimulator manipulation
% dropped] exception for "a row whose subject is not its element's" (the 12
% Dab epochs whose bath rows name another subject, which are this case).
% INVERTED AGAIN 2026-11-30 for [no stimulator manipulation on a carried row]
% (Jess Haley, 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md):
% the row's v1 epochfiles_ingested is carried whole and already holds the
% row, so no manipulation is written (Dab's 25 kept manipulations,
% bath_230616_BNSTIII_a and bath_230620_BNSTIII_a, were this case).
subjA = subjectBody('spec_m1', 'sess_m', 'L');
subjB = subjectBody('spec_m2', 'sess_m', 'R');
stim = elementBody('stim_m', 'sess_m', 'vis', '1', 'stimulator', 1, 'spec_m1');
daq  = daqsystemBody('acqsys_m', 'sess_m', 'vis');
ing  = ingestedWithDeviceRows('ing_m', 'sess_m', 't0m', { ...
    {'vis', '1', 'stimulator', 'vis:mk1', 'R'}});
[out, rep] = decompose({sessionBody('sd_m', 'sess_m', 'ref'), subjA, subjB, stim, daq, ing});
verifyTrue(testCase, any(strcmp(carriedIds(out), 'stim_m')), 'the stimulator is carried whole');
verifyEqual(testCase, rep.rows_stimulator, 1);
verifyEqual(testCase, rep.rows_unwirable, 1);
verifyEqual(testCase, rep.instrument_omitted, 1);
verifyEqual(testCase, rep.stimulator_manipulations_kept_other_subject, 0);
verifyEqual(testCase, rep.stimulator_manipulations_not_written, 0);
verifyEqual(testCase, rep.wiring_relations_minted, 0);
verifyEmpty(testCase, wiringsOfChild(out, 'stim_m'));
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
src = bodiesOfClass(out, 'epochfiles_ingested');
assertEqual(testCase, numel(src), 1, 'the v1 epochfiles_ingested is carried whole');
verifyEqual(testCase, src{1}.epochfiles_ingested.epochprobemap, ing.epochfiles_ingested.epochprobemap);
verifyEqual(testCase, rep.stimulator_manipulations_kept_no_wiring, 0);
verifyEqual(testCase, rep.stimulator_manipulations_not_written_row_carried, 1);
verifyEqual(testCase, rep.manipulations_emitted, 0);
verifyEmpty(testCase, bodiesNamed(out, 'migrated_probemap_manipulation'));
end

function testTheStimulatorRowRebuildsFromTheWiringAndTheElement(testCase)
% [stimulator manipulation dropped] and [probe map rows compared as a set]
% (Jess Haley, 2026-11-09, did-schema did_v2_standing_wiring_plan.md): the
% pass writes no manipulation for a stimulator row its wiring relation and
% element hold, and the round trip rebuilds the row from them (name,
% reference, type, the rig's channels, the element's subject), comparing the
% probe map's rows as an unordered set. The stimulator is the FIRST v1 row;
% rebuilt from the wiring it comes back last. Since [no observes relation in
% v2] (Jess Haley, 2026-11-26) the row's subject is compared with the
% element's v1 subject_id (result.element_subjects), and the rebuilt row's
% subjectstring is deferred to NDI's second pass (the batch holds no
% `observes`).
subj = subjectBody('spec_w', 'sess_w', 'L');
stim = elementBody('stim_w', 'sess_w', 'vis', '1', 'stimulator', 1, 'spec_w');
rec  = elementBody('rec_w', 'sess_w', 'cortex', '1', 'n-trode', 1, 'spec_w');
daq  = daqsystemBody('acqsys_w', 'sess_w', 'vis');
ing  = ingestedWithDeviceRows('ing_w', 'sess_w', 't0w', { ...
    {'vis', '1', 'stimulator', 'vis:mk1', 'L'}, ...
    {'cortex', '1', 'n-trode', 'vis:ai1-4', 'L'}});
% the manifest's files are read by the rig's navigator (the round trip keeps a
% row only when its rig reads the manifest's files)
ing.depends_on = struct('name', 'filenavigator_id', 'value', 'nav_acqsys_w');
bodies = {sessionBody('sd_w', 'sess_w', 'ref'), subj, stim, rec, daq, ing};
[out, rep] = decompose(bodies);
assertEqual(testCase, rep.stimulator_manipulations_not_written, 1);
assertEqual(testCase, rep.manipulations_emitted, 0);
% UPDATED 2026-12-29 ([ingested epochs keep their source files]): the source
% retires (it was renamed to the manifest); its recording observation holds it
assertEqual(testCase, rep.epochfiles_retired, 1);
assertEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
nManip = 0;
for k = 1:numel(out.migrated)
    b = out.migrated{k};
    if isa(b, 'did2.document'); b = b.toStruct(); end
    nManip = nManip + strcmp(char(b.document_class.class_name), 'manipulation');
end
assertEqual(testCase, nManip, 0, 'no manipulation is written');
assertEqual(testCase, numel(wiringsOfChild(out, 'stim_w')), 1, ...
    'the stimulator''s wiring relation is kept');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), out);
verifyFalse(testCase, failedSource(r, 'ing_w'), failureText(r, 'ing_w'));
verifyGreaterThan(testCase, r.sources_compared, 0);
end

function testAStimulatorSubjectCarriedInTheReportRoundTripsTheWholeBatch(testCase)
% [stimulator subject carried as needing information], [one-field carry in
% the migration report] (Decided by Jess Haley, 2026-11-19, did-schema
% docs/plans/did_v2_standing_wiring_plan.md): NDI-matlab's second pass
% removes the `observes` of a stimulator no presentation, bath manipulation
% or Stimulator manipulation names, and holds its v1 subject in the run's
% migration report as a carried field (carry-172,
% did2.convert.carryElementSubject). The whole-batch round trip reads it
% there: the stimulator's subject_id and direct, and the subjectstring of
% the probe-map row rebuilt from its wiring (manifestProbemap). The run is
% held by a run writer, as NDI-matlab's ndi.migrate.local holds it, so the
% batch passes' own v1_to_v2 calls do not replace it.
% INVERTED 2026-11-27 for [no observes relation in v2] (Jess Haley,
% 2026-11-26): pass 1 writes no `observes` (the premise removed the one it
% wrote), and "its round trip defers the element's v1 `subject_id` to the
% second pass". So without the entry the element and the manifest are not
% failures: their subject is DEFERRED (deferred_to_second_pass), where they
% were failures before. With the entry nothing of theirs is deferred. The
% control that a wrong value is still caught: a carried subject other than
% v1's fails the stimulator.
for withEntry = [true false]
    did2.convert.migrationReport('begin');
    cleanup = onCleanup(@() did2.convert.migrationReport('end'));
    subj = subjectBody('spec_c', 'sess_c', 'L');
    stim = elementBody('stim_c', 'sess_c', 'vis', '1', 'stimulator', 1, 'spec_c');
    % the stimulator is compared field by field here, so it has the shape
    % ndi.element/newdocument writes (element.json at the locked NDI-matlab
    % `main`): underlying_element_id then subject_id, a numeric reference
    stim.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
        'value', {'', 'spec_c'});
    stim.element.reference = 1;
    rec  = elementBody('rec_c', 'sess_c', 'cortex', '1', 'n-trode', 1, 'spec_c');
    daq  = daqsystemBody('acqsys_c', 'sess_c', 'vis');
    ing  = ingestedWithDeviceRows('ing_c', 'sess_c', 't0c', { ...
        {'vis', '1', 'stimulator', 'vis:mk1', 'L'}, ...
        {'cortex', '1', 'n-trode', 'vis:ai1-4', 'L'}});
    ing.depends_on = struct('name', 'filenavigator_id', 'value', 'nav_acqsys_c');
    bodies = {sessionBody('sd_c', 'sess_c', 'ref'), subj, stim, rec, daq, ing};
    [out, rep] = decompose(bodies);
    assertEqual(testCase, rep.stimulator_manipulations_not_written, 1, 'premise');
    % pass 1 wrote no `observes` for the stimulator; (with the entry) NDI's
    % second pass carries its v1 subject in the report
    [out, nRemoved] = withoutObserves(out, 'stim_c');
    assertEqual(testCase, nRemoved, 0, 'premise: pass 1 wrote no observes for the stimulator');
    label = 'without the entry (control)';
    if withEntry
        label = 'with the entry';
        did2.convert.carryElementSubject('stim_c', 'spec_c', ...
            'no stimulus presentation, bath manipulation or Stimulator manipulation names it');
    end
    r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), out);
    verifyGreaterThan(testCase, r.sources_compared, 0, label);
    verifyFalse(testCase, failedSource(r, 'stim_c'), ...
        sprintf('%s: the stimulator: %s', label, failureText(r, 'stim_c')));
    verifyFalse(testCase, failedSource(r, 'ing_c'), ...
        sprintf('%s: the manifest: %s', label, failureText(r, 'ing_c')));
    deferredFields = r.deferred_to_second_pass.fields;
    isElement = strcmp({deferredFields.class_name}, 'element');
    isManifest = strcmp({deferredFields.class_name}, 'epochfiles_ingested');
    verifyEqual(testCase, any(isElement), ~withEntry, ...
        sprintf('%s: the stimulator''s subject deferred', label));
    verifyEqual(testCase, any(isManifest), ~withEntry, ...
        sprintf('%s: the manifest''s subjectstring deferred', label));
    clear cleanup
end
% the control: a carried subject other than v1's is lost, not deferred
did2.convert.migrationReport('begin');
cleanup = onCleanup(@() did2.convert.migrationReport('end'));
[out, ~] = decompose(bodies);
did2.convert.carryElementSubject('stim_c', 'subj_other', 'a wrong entry');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), out);
verifyTrue(testCase, failedSource(r, 'stim_c'), ...
    'a carried subject other than v1''s did not fail the stimulator');
clear cleanup
end

function [result, n] = withoutObserves(result, childId)
% RESULT with every `observes` directed_relation whose child is CHILDID
% removed (what NDI-matlab's second pass does for a stimulator no statement
% names), and how many were removed
keep = true(1, numel(result.migrated));
for k = 1:numel(result.migrated)
    d = result.migrated{k};
    if isa(d, 'did2.document'); d = d.toStruct(); end
    if strcmp(char(d.document_class.class_name), 'directed_relation') ...
            && strcmp(depVal(d, 'child_id'), childId) ...
            && strcmp(did2.build.vocabularyHandle('relation', did2.document.blockOf(d, 'directed_relation').relation), 'observes')
        keep(k) = false;
    end
end
n = nnz(~keep);
result.migrated = result.migrated(keep);
end

function w = wiringsOfChild(result, childId)
% every `connected to` relation whose child is CHILDID
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
w = {};
for k = 1:numel(result.migrated)
    d = result.migrated{k}.toStruct();
    if ~strcmp(char(d.document_class.class_name), 'directed_relation'); continue; end
    rel = did2.document.blockOf(d, 'directed_relation').relation;
    if ~isstruct(rel) || ~isfield(rel, 'node') || ~strcmp(char(rel.node), 'RO:0002170'); continue; end
    if strcmp(depVal(d, 'child_id'), childId)
        w{end+1} = d; %#ok<AGROW>
    end
end
end

function tf = failedSource(r, id)
tf = ~isempty(r.failures) && any(arrayfun(@(f) strcmp(f.source_id, id), r.failures));
end

function t = failureText(r, id)
t = '';
if isempty(r.failures); return; end
f = r.failures(arrayfun(@(x) strcmp(x.source_id, id), r.failures));
if isempty(f); return; end
t = strjoin([f(1).lost_values, f(1).unplaced], ' | ');
end

function testSeveralRowsOnTwoSystemsAreOneWiringPerSystem(testCase)
% Guard (2): one relation per acquisition system the rows name, each holding
% that system's rows' channels in row order.
subj = subjectBody('spec_t', 'sess_t', 'L');
el   = elementBody('el_t', 'sess_t', 'p', '1', 'n-trode', 1, 'spec_t');
daqA = daqsystemBody('acqsys_ta', 'sess_t', 'intanA');
daqB = daqsystemBody('acqsys_tb', 'sess_t', 'intanB');
ing  = ingestedWithDeviceRows('ing_t', 'sess_t', 't0t', { ...
    {'p', '1', 'n-trode', 'intanA:ai3', 'L'}, ...
    {'p', '1', 'n-trode', 'intanB:ai1', 'L'}, ...
    {'p', '1', 'n-trode', 'intanA:ai2', 'L'}});
[out, rep] = decompose({sessionBody('sd_t', 'sess_t', 'ref'), subj, el, daqA, daqB, ing});
verifyEqual(testCase, rep.wiring_relations_minted, 2);
verifyEqual(testCase, rep.wiring_several_rows_merged, 1);
verifyEqual(testCase, rep.wiring_several_rows_folded, 1);
obs = bodiesNamed(out, 'migrated_probemap_observation');
verifyEqual(testCase, numel(obs), 2, 'one statement per system');
sys = cellfun(@(o) depVal(o, 'acquisition_system_id'), obs, 'UniformOutput', false);
verifyEqual(testCase, sort(sys), {'acqsys_ta', 'acqsys_tb'});
for i = 1:numel(obs)
    rels = {};
    for k = 1:numel(out.migrated)
        d = out.migrated{k}.toStruct();
        if strcmp(char(d.document_class.class_name), 'directed_relation') ...
                && strcmp(depVal(d, 'parent_id'), rigDeviceOf(out, sys{i})) ...
                && strcmp(depVal(d, 'child_id'), depVal(obs{i}, 'instrument_id'))
            rels{end+1} = d; %#ok<AGROW>
        end
    end
    verifyEqual(testCase, numel(rels), 1);
    if strcmp(sys{i}, 'acqsys_ta')
        verifyEqual(testCase, double(did2.document.blockOf(rels{1}, 'directed_relation').conditions(1).numeric(:))', [3 2]);
    else
        verifyEqual(testCase, double(did2.document.blockOf(rels{1}, 'directed_relation').conditions(1).numeric(:))', 1);
    end
end
end

function testSeveralRowsThatDisagreeKeepTheirV1Document(testCase)
% Guard (3): rows of one probe that disagree on anything but the devicestring
% (here the subject column of a stimulator's rows) do not merge. They keep
% their statements, no relation is minted for them, the v1 document is
% carried whole, and the rows are counted (wiring_several_rows_disagree).
% CHANGED 2026-11-26: the rows disagreed on the subject column; under
% [element whose probe maps name another subject is malformed] (Jess Haley,
% 2026-11-26) such a stimulator is carried whole before this guard is
% reached (testAStimulatorRowNamingAnotherSubjectIsCarriedWhole, and
% testMigratorsJ for two rows naming two subjects), so the guard is checked
% on rows that disagree on their type, both naming the stimulator's subject.
% CHANGED 2026-11-30: under [probe map type mismatch is malformed] (Jess
% Haley, 2026-11-30) a stimulator whose rows name another type is carried
% whole too (testMigratorsJ testAnElementWhoseRowsNameAnotherTypeIsCarried).
% The guard is checked on rows that disagree on their subject, of the
% stimulator's own type, for a stimulator whose own subject is not in the
% batch (so no row names "another" subject than its own: probemapSubjects
% 'others' has nothing to compare with, and a stimulator is not carried for
% rows naming two subjects).
subjL = subjectBody('spec_d1', 'sess_q', 'L');
subjR = subjectBody('spec_d2', 'sess_q', 'R');
stim = elementBody('stim_q', 'sess_q', 'vis', '1', 'stimulator', 1, 'spec_absent');
daq  = daqsystemBody('acqsys_q', 'sess_q', 'vis');
ing  = ingestedWithDeviceRows('ing_q', 'sess_q', 't0q', { ...
    {'vis', '1', 'stimulator', 'vis:mk1', 'L'}, ...
    {'vis', '1', 'stimulator', 'vis:mk2', 'R'}});
[out, rep] = decompose({sessionBody('sd_q', 'sess_q', 'ref'), subjL, subjR, stim, daq, ing});
verifyFalse(testCase, any(strcmp(carriedIds(out), 'stim_q')), ...
    'premise: the stimulator, its rows of its own type, converts');
verifyEqual(testCase, rep.wiring_several_rows_disagree, 2);
verifyEqual(testCase, rep.wiring_several_rows_merged, 0);
verifyEqual(testCase, rep.wiring_several_rows_folded, 0);
verifyEqual(testCase, rep.wiring_relations_minted, 0);
% 2026-11-30 ([no stimulator manipulation on a carried row]): the v1 document
% is carried whole and holds both rows, so neither writes a manipulation (it
% was 2)
verifyEqual(testCase, rep.manipulations_emitted, 0);
verifyEqual(testCase, rep.stimulator_manipulations_not_written_row_carried, 2);
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
src = bodiesOfClass(out, 'epochfiles_ingested');
verifyEqual(testCase, numel(src), 1);
verifyEqual(testCase, src{1}.epochfiles_ingested.epochprobemap, ing.epochfiles_ingested.epochprobemap);
end

function testAProbeRecordedFromTwoSubjectsIsCarriedWhole(testCase)
% A v1 element names one subject; a recording probe whose probe-map rows name
% two (4 Dab probes) is the dataset map's question ([dataset-specific logic
% leaves the generic migration], lossless): the generic stage carries the
% element whole as v1, and its rows, with no probe entity to wire, keep the
% v1 epochfiles_ingested document
subjL = subjectBody('spec_w1', 'sess_w', 'L');
subjR = subjectBody('spec_w2', 'sess_w', 'R');
el   = elementBody('el_w', 'sess_w', 'p', '1', 'n-trode', 1, 'spec_w1');
daq  = daqsystemBody('acqsys_w', 'sess_w', 'intan1');
ing1 = ingestedWithDeviceRows('ing_w1', 'sess_w', 't0w1', { ...
    {'p', '1', 'n-trode', 'intan1:ai1', 'L'}});
ing2 = ingestedWithDeviceRows('ing_w2', 'sess_w', 't0w2', { ...
    {'p', '1', 'n-trode', 'intan1:ai1', 'R'}});
[out, rep] = decompose({sessionBody('sd_w', 'sess_w', 'ref'), subjL, subjR, el, daq, ing1, ing2});
verifyTrue(testCase, any(strcmp(carriedIds(out), 'el_w')), 'the element is carried whole');
verifyEqual(testCase, rep.rows_unwirable, 2);
verifyEqual(testCase, numel(bodiesOfClass(out, 'epochfiles_ingested')), 2);
end

function testSeveralRowsWhoseJoinedTypesInterleaveKeepTheirV1Document(testCase)
% The joined channel list of a probe in several rows is refused like any row
% whose types interleave (mk1, e1, mk2: one condition per type would lose the
% order): one statement, no relation, the v1 document carried whole.
subj = subjectBody('spec_i', 'sess_i', 'L');
stim = elementBody('stim_i', 'sess_i', 'vis', '1', 'stimulator', 1, 'spec_i');
daq  = daqsystemBody('acqsys_i', 'sess_i', 'vis');
ing  = ingestedWithDeviceRows('ing_i', 'sess_i', 't0i', { ...
    {'vis', '1', 'stimulator', 'vis:mk1', 'L'}, ...
    {'vis', '1', 'stimulator', 'vis:e1', 'L'}, ...
    {'vis', '1', 'stimulator', 'vis:mk2', 'L'}});
[out, rep] = decompose({sessionBody('sd_i', 'sess_i', 'ref'), subj, stim, daq, ing});
verifyEqual(testCase, rep.wiring_types_interleaved, 1);
verifyEqual(testCase, rep.wiring_relations_minted, 0);
% 2026-11-30 ([no stimulator manipulation on a carried row]): the carried v1
% document holds the row (it was 1 manipulation)
verifyEqual(testCase, rep.manipulations_emitted, 0);
verifyEqual(testCase, rep.stimulator_manipulations_not_written_row_carried, 1);
verifyEmpty(testCase, bodiesOfClass(out, 'ingestion_manifest'));
src = bodiesOfClass(out, 'epochfiles_ingested');
verifyEqual(testCase, numel(src), 1);
verifyEqual(testCase, src{1}.epochfiles_ingested.epochprobemap, ing.epochfiles_ingested.epochprobemap);
end

% ===================== [clamp mode of unrecorded probe dropped] ==========

function testTheModeOfAProbeThatNeverRecordedIsDropped(testCase)
% Decided by Jess Haley, 2026-11-03 [clamp mode of unrecorded probe dropped]:
% a patch element of an ingested session that no probe-map row names keeps
% its device kind (EMPTY:0000411 patch electrode) and loses its `element
% type` statement. INVERTED 2026-11-10 for the patch element a row names,
% which kept it: [recording mode terms] (Jess Haley, 2026-11-01), its Build
% pending line, "the `element type` assertion stops for these types": its
% recording observation carries the mode (current clamp, OBI:0002185), and
% kind plus mode rebuild `patch-Vm`, so the statement is dropped too
% (mode_statements_dropped_recorded).
subj = subjectBody('spec_c', 'sess_c', 'L');
rec  = elementBody('el_crec', 'sess_c', 'pv', '1', 'patch-Vm', 1, 'spec_c');
idle = elementBody('el_cidle', 'sess_c', 'pi', '1', 'patch-I', 1, 'spec_c');
daq  = daqsystemBody('acqsys_c', 'sess_c', 'intan1');
ing  = ingestedWithDeviceRows('ing_c', 'sess_c', 't0c', { ...
    {'pv', '1', 'patch-Vm', 'intan1:ai1', 'L'}});
[out, rep] = decompose({sessionBody('sd_c', 'sess_c', 'ref'), subj, rec, idle, daq, ing});
verifyEqual(testCase, rep.mode_statements_seen, 2, 'denominator');
verifyEqual(testCase, rep.mode_statements_dropped_unrecorded, 1);
verifyEqual(testCase, rep.mode_statements_dropped_recorded, 1);
verifyFalse(testCase, isfield(rep, 'mode_statements_kept_named_in_probemap'), ...
    '[unreachable element branches removed]: the kept-named outcome and its counter are gone');
verifyEqual(testCase, rep.mode_statements_kept_session_not_ingested, 0);
verifyEqual(testCase, assertionsAbout(out, 'el_cidle', 'element type'), {});
verifyEqual(testCase, assertionsAbout(out, 'el_cidle', 'equipment type'), {'EMPTY:0000411'});
verifyEqual(testCase, assertionsAbout(out, 'el_crec', 'element type'), {});
verifyEqual(testCase, assertionsAbout(out, 'el_crec', 'equipment type'), {'EMPTY:0000411'});
end

function testAProbeWhoseRowsDoNotRebuildTheWordIsCarried(testCase)
% [element type not rebuilt carries the element] (Decided by Jess Haley,
% 2026-11-30, did-schema did_v2_go_forward_class_audit.md;
% VH-Lab/DID-matlab#486): "where the device kind and recording modes cannot
% rebuild the v1 word ... the element is carried whole as v1 instead of
% keeping the interim `element type` assertion". INVERTS
% testTheModeIsKeptWhereTheRecordingsDoNotRebuildTheWord, which kept the
% statement (mode_statements_kept_named_in_probemap) of a bare `patch`
% element whose row is a bare `patch`: that row records nothing (code audit
% batch 1 (C13): unresolved), so no recording carries a mode and the word is
% not rebuilt. Pass 1 now carries the element whole, citing carry-181, and
% this pass sees no statement of it. (Its other case, a patch-I element
% whose row says patch-Vm, is a row of another type: [probe map type
% mismatch is malformed], carry-170, VH-Lab/DID-matlab#559.) CONTROL: a
% patch-Vm element whose row says patch-Vm converts, and its word, rebuilt
% from kind and mode, is dropped as before.
subj = subjectBody('spec_k', 'sess_k', 'L');
bare = elementBody('el_kbare', 'sess_k', 'pb', '1', 'patch', 1, 'spec_k');
vm   = elementBody('el_kvm', 'sess_k', 'pv', '1', 'patch-Vm', 1, 'spec_k');
daq  = daqsystemBody('acqsys_k', 'sess_k', 'intan1');
ing  = ingestedWithDeviceRows('ing_k', 'sess_k', 't0k', { ...
    {'pb', '1', 'patch', 'intan1:ai2', 'L'}, ...
    {'pv', '1', 'patch-Vm', 'intan1:ai1', 'L'}});
batch = {sessionBody('sd_k', 'sess_k', 'ref'), subj, bare, vm, daq, ing};
p1 = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
d = carryNoteOf(p1, 'el_kbare');
verifyTrue(testCase, startsWith(d, '[carry-181] needs_mapping: element type "patch"'), d);
verifyTrue(testCase, contains(d, 'do not rebuild the word'), d);
verifyEqual(testCase, p1.element_type_carries.not_rebuilt, 1);
verifyEqual(testCase, p1.element_type_carries.not_ingested, 0);
verifyEqual(testCase, {p1.deferred_element_types.element_id}, {'el_kvm'}, ...
    'only the control is deferred');
[out, rep] = decompose(batch);
verifyTrue(testCase, any(strcmp(carriedIds(out), 'el_kbare')), 'the bare patch element is carried whole');
verifyFalse(testCase, any(strcmp(carriedIds(out), 'el_kvm')), 'CONTROL: the patch-Vm element converts');
verifyEqual(testCase, rep.elements_carried_type_not_rebuilt, 1);
verifyEqual(testCase, rep.elements_carried_type_not_ingested, 0);
verifyEqual(testCase, rep.mode_statements_seen, 1, 'denominator: the control');
verifyEqual(testCase, rep.mode_statements_dropped_recorded, 1, 'CONTROL');
verifyFalse(testCase, isfield(rep, 'mode_statements_kept_named_in_probemap'), ...
    '[unreachable element branches removed]: the kept-named outcome and its counter are gone');
verifyEqual(testCase, rep.mode_statements_quarantined_not_carried, 0);
verifyEqual(testCase, rep.rows_unresolved_modality, 1, 'the bare patch row');
verifyEqual(testCase, assertionsAbout(out, 'el_kbare', 'element type'), {});
verifyEqual(testCase, assertionsAbout(out, 'el_kvm', 'element type'), {});
verifyEqual(testCase, assertionsAbout(out, 'el_kvm', 'equipment type'), {'EMPTY:0000411'});
verifyEqual(testCase, did2.convert.elementTypeOfKindAndMode('EMPTY:0000411', {'OBI:0002185'}), 'patch-Vm');
verifyEqual(testCase, did2.convert.elementTypeOfKindAndMode('EMPTY:0000412', {'OBI:0002182'}), 'sharp-Im');
verifyEqual(testCase, did2.convert.elementTypeOfKindAndMode('EMPTY:0000411', {'OBI:0002185', 'OBI:0002182'}), '');
verifyEqual(testCase, did2.convert.elementTypeOfKindAndMode('OBI:0400169', {'', 'NCIT:C16856'}), 'one-photon-imaging');
verifyEqual(testCase, did2.convert.elementTypeOfKindAndMode('EMPTY:0000411', {}), '');
end

function testAProbeOfASessionWithNoIngestedEpochIsCarried(testCase)
% [element type not rebuilt carries the element] (Jess Haley, 2026-11-30):
% "... or the session has no ingested epoch, the element is carried whole as
% v1". INVERTS testTheModeIsKeptInASessionWithNoIngestedEpoch, which kept
% the statement (NDI's second pass read the mode from it). CONTROL: the same
% probe in a session with an ingested epoch (no row of which names it)
% converts, and its word is dropped as a probe that never recorded.
subj = subjectBody('spec_e', 'sess_e', 'L');
idle = elementBody('el_eidle', 'sess_e', 'pi', '1', 'patch-I', 1, 'spec_e');
batch = {sessionBody('sd_e', 'sess_e', 'ref'), subj, idle};
p1 = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
d = carryNoteOf(p1, 'el_eidle');
verifyTrue(testCase, startsWith(d, '[carry-181] needs_mapping: element type "patch-I"'), d);
verifyTrue(testCase, contains(d, 'no ingested epoch'), d);
verifyEqual(testCase, p1.element_type_carries.not_ingested, 1);
verifyEmpty(testCase, p1.deferred_element_types);
[out, rep] = decompose(batch);
verifyTrue(testCase, any(strcmp(carriedIds(out), 'el_eidle')), 'the element is carried whole');
verifyEqual(testCase, rep.elements_carried_type_not_ingested, 1);
verifyEqual(testCase, rep.mode_statements_kept_session_not_ingested, 0);
verifyEqual(testCase, rep.mode_statements_dropped_unrecorded, 0);
verifyEqual(testCase, assertionsAbout(out, 'el_eidle', 'element type'), {});
% CONTROL: an ingested session
subj2 = subjectBody('spec_e2', 'sess_e2', 'L');
idle2 = elementBody('el_eidle2', 'sess_e2', 'pi', '1', 'patch-I', 1, 'spec_e2');
ing2  = ingestedWithDeviceRows('ing_e2', 'sess_e2', 't0e2', {});
[out2, rep2] = decompose({sessionBody('sd_e2', 'sess_e2', 'ref'), subj2, idle2, ing2});
verifyFalse(testCase, any(strcmp(carriedIds(out2), 'el_eidle2')), 'CONTROL: carried');
verifyEqual(testCase, rep2.elements_carried_type_not_ingested, 0, 'CONTROL');
verifyEqual(testCase, rep2.mode_statements_dropped_unrecorded, 1, 'CONTROL');
verifyEqual(testCase, assertionsAbout(out2, 'el_eidle2', 'element type'), {});
verifyEqual(testCase, assertionsAbout(out2, 'el_eidle2', 'equipment type'), {'EMPTY:0000411'});
end

% ===================== [patch element type no longer built] ==============
% Decided by Jess Haley, 2026-11-30 (did-schema did_v2_go_forward_class_audit.md;
% Waltham-Data-Science/did-schema#378 item (i) D5): "pass 1 stops building the
% `element type` patch-I / patch-Vm terms it later drops". For a probe of a
% kind several types share in an ingested session pass 1 builds nothing and
% records the word (did2.convert.deferredElementTypes); this pass builds the
% statement, under the id pass 1 reserved, only where it keeps it.

function testPassOneBuildsNoModeStatementInAnIngestedSession(testCase)
% the batch of testTheModeOfAProbeThatNeverRecordedIsDropped, after pass 1
% alone: no `element type` statement and no "patch-Vm" / "patch-I" term is
% built; both words are recorded, each with a reserved id that is one of its
% element's outputs. CONTROL: the collector records "patch-I" when the
% statement is built (below; since 2026-11-30 pass 1 builds it nowhere, a
% session with no ingested epoch carrying the element whole)
did2.build.unregisteredTerms('-reset');
prevCollect = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevCollect));
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
subj = subjectBody('spec_c', 'sess_c', 'L');
rec  = elementBody('el_crec', 'sess_c', 'pv', '1', 'patch-Vm', 1, 'spec_c');
idle = elementBody('el_cidle', 'sess_c', 'pi', '1', 'patch-I', 1, 'spec_c');
daq  = daqsystemBody('acqsys_c', 'sess_c', 'intan1');
ing  = ingestedWithDeviceRows('ing_c', 'sess_c', 't0c', { ...
    {'pv', '1', 'patch-Vm', 'intan1:ai1', 'L'}});
batch = {sessionBody('sd_c', 'sess_c', 'ref'), subj, rec, idle, daq, ing};
p1 = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
rows = did2.build.unregisteredTerms();
names = {};
if ~isempty(rows); names = {rows.name}; end
verifyFalse(testCase, any(strcmp(names, 'patch-Vm')), 'no patch-Vm term is built in pass 1');
verifyFalse(testCase, any(strcmp(names, 'patch-I')), 'no patch-I term is built in pass 1');
verifyEqual(testCase, assertionsAbout(p1, 'el_crec', 'element type'), {});
verifyEqual(testCase, assertionsAbout(p1, 'el_cidle', 'element type'), {});
verifyEqual(testCase, assertionsAbout(p1, 'el_cidle', 'equipment type'), {'EMPTY:0000411'});
recs = p1.deferred_element_types;
verifyEqual(testCase, sort({recs.element_id}), {'el_cidle', 'el_crec'});
for k = 1:numel(recs)
    verifyEqual(testCase, recs(k).session_id, 'sess_c');
    verifyNotEmpty(testCase, recs(k).statement_id);
    so = p1.source_outputs(strcmp({p1.source_outputs.id}, recs(k).element_id));
    verifyNumElements(testCase, so, 1);
    verifyTrue(testCase, any(strcmp(so.output_ids, recs(k).statement_id)), ...
        'the reserved id is one of the element''s outputs');
end
verifyEqual(testCase, recs(strcmp({recs.element_id}, 'el_crec')).type, 'patch-Vm');
verifyEqual(testCase, recs(strcmp({recs.element_id}, 'el_cidle')).type, 'patch-I');
% and the pass decides both as before: dropped, never built
[out, rep] = decompose(batch);
verifyEqual(testCase, rep.mode_statements_deferred_read, 2, 'denominator');
verifyEqual(testCase, rep.mode_statements_built_kept, 0);
verifyEqual(testCase, rep.mode_statements_dropped_unrecorded, 1);
verifyEqual(testCase, rep.mode_statements_dropped_recorded, 1);
verifyEqual(testCase, assertionsAbout(out, 'el_crec', 'element type'), {});
verifyEqual(testCase, assertionsAbout(out, 'el_cidle', 'element type'), {});
% A session with no ingested epoch builds nothing either since [element type
% not rebuilt carries the element] (Jess Haley, 2026-11-30): its element is
% carried whole. INVERTED: it built "patch-I" and the statement here.
did2.build.unregisteredTerms('-reset');
idleE = elementBody('el_eidle', 'sess_e', 'pi', '1', 'patch-I', 1, 'spec_e');
p1e = did2.convert.v1_to_v2({sessionBody('sd_e', 'sess_e', 'ref'), ...
    subjectBody('spec_e', 'sess_e', 'L'), idleE}, 'Validate', false, 'TargetVersion', 'did_v2');
rows = did2.build.unregisteredTerms();
names = {};
if ~isempty(rows); names = {rows.name}; end
verifyFalse(testCase, any(strcmp(names, 'patch-I')), 'no patch-I term is built for a carried element');
verifyEqual(testCase, numel(assertionsAbout(p1e, 'el_eidle', 'element type')), 0);
verifyTrue(testCase, any(strcmp(carriedIds(p1e), 'el_eidle')), 'the element is carried whole');
verifyEmpty(testCase, p1e.deferred_element_types);
% CONTROL: the collector records the patch-I term when the statement pass 1
% built before 2026-11-30 is built (the registry check off, as in a pass)
prevStrict = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prevStrict));
did2.build.statement('assertion', 'el_eidle', ...
    did2.convert.registeredTerm('', 'element type'), did2.build.term('', 'patch-I'), ...
    'SessionId', 'sess_e', 'Validate', false, 'ValueKind', 'term');
rows = did2.build.unregisteredTerms();
names = {};
if ~isempty(rows); names = {rows.name}; end
verifyTrue(testCase, any(strcmp(names, 'patch-I')), ...
    'CONTROL: the collector records the patch-I term a built statement holds');
end

function testAnEpochFileKeptOnlyForAMalformedElementCitesCarry170(testCase)
% Decided by Jess Haley, 2026-12-11 [an epoch file kept for a malformed
% element is malformed] (did-schema did_v2_go_forward_class_audit.md): an
% epoch file kept as v1 only because the element its probe-map rows name was
% carried as malformed is reported malformed by dependency, its note naming
% that element's id and carry-170 (not carry-190 "needs mapping"). The Dab
% shape: one probe whose rows name its own animal (L) in one epoch and
% another (R) in a second, so pass 1 carries it (carry-170) and both rows are
% unwirable. Both files cite carry-170 (Jess Haley, 2026-12-12: "All 25 cite
% carry-170 with the element id", the 12 that name the other rat included).
% CONTROL: testAnEpochFileOfAnElementCarriedForAnotherReasonCitesCarry190.
subjA = subjectBody('spec_d1', 'sess_d', 'L');
subjB = subjectBody('spec_d2', 'sess_d', 'R');
el   = elementBody('el_d', 'sess_d', 'tet', '1', 'n-trode', 1, 'spec_d1');
daq  = daqsystemBody('acqsys_d', 'sess_d', 'intan1');
ing1 = ingestedWithDeviceRows('ing_d1', 'sess_d', 't0d1', { ...
    {'tet', '1', 'n-trode', 'intan1:ai1-4', 'L'}});
ing2 = ingestedWithDeviceRows('ing_d2', 'sess_d', 't0d2', { ...
    {'tet', '1', 'n-trode', 'intan1:ai1-4', 'R'}});
batch = {sessionBody('sd_d', 'sess_d', 'ref'), subjA, subjB, el, daq, ing1, ing2};
p1 = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
verifyTrue(testCase, startsWith(carryNoteOf(p1, 'el_d'), '[carry-170]'), 'premise: carry-170');
verifyEqual(testCase, cellstr(p1.elements_carried_malformed), {'el_d'}, ...
    'pass 1 hands the carried element on');
[out, rep] = decompose(batch);
verifyEqual(testCase, rep.rename_skipped_rows_without_home, 2, 'premise: both files kept');
for id = {'ing_d1', 'ing_d2'}
    d = carryNoteOf(out, id{1});
    verifyTrue(testCase, startsWith(d, '[carry-170] malformed: kept whole by dependency: '), ...
        [id{1} ': ' d]);
    verifyTrue(testCase, contains(d, 'el_d'), d);
    verifyTrue(testCase, contains(d, '[an epoch file kept for a malformed element is malformed]'), d);
    verifyFalse(testCase, contains(d, 'carry-190'), d);
end
verifyEqual(testCase, rep.epochfiles_kept_malformed_noted, 2);
verifyEqual(testCase, rep.epochfiles_kept_carry_noted, 0);
verifyEqual(testCase, rep.epochfiles_kept_carry_noted + rep.epochfiles_kept_malformed_noted, ...
    rep.epochfiles_ingested_seen - rep.epochfiles_retired, 'the counters partition');
end

function testAnEpochFileOfAnElementCarriedForAnotherReasonCitesCarry190(testCase)
% CONTROL for [an epoch file kept for a malformed element is malformed]: an
% element carried for a reason that is not malformed (an n-trode on a class
% that is not ndi.probe.*, carry-063, needs_mapping: [element types have no
% default]) leaves its row unwirable too, but the line covers only an element
% carried as malformed, so the file keeps carry-190.
subj = subjectBody('spec_e', 'sess_e', 'L');
el   = elementBody('el_e', 'sess_e', 'tet', '1', 'n-trode', 1, 'spec_e');
el.element.ndi_element_class = 'ndi.element.timeseries';
daq  = daqsystemBody('acqsys_e', 'sess_e', 'intan1');
ing  = ingestedWithDeviceRows('ing_e', 'sess_e', 't0e', { ...
    {'tet', '1', 'n-trode', 'intan1:ai1-4', 'L'}});
batch = {sessionBody('sd_e', 'sess_e', 'ref'), subj, el, daq, ing};
p1 = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
verifyTrue(testCase, startsWith(carryNoteOf(p1, 'el_e'), '[carry-063]'), 'premise: carry-063');
verifyEmpty(testCase, p1.elements_carried_malformed, 'premise: not carried as malformed');
[out, rep] = decompose(batch);
verifyEqual(testCase, rep.rows_unwirable, 1, 'premise');
d = carryNoteOf(out, 'ing_e');
verifyTrue(testCase, startsWith(d, '[carry-190] needs_mapping: '), d);
verifyEqual(testCase, rep.epochfiles_kept_malformed_noted, 0);
end

function testAProbeWhoseRowNamesAnotherTypeIsCarriedWithNoStatement(testCase)
% The el_kodd case of testTheModeIsKeptWhereTheRecordingsDoNotRebuildTheWord
% and testAKeptModeStatementIsBuiltWithItsReservedId, as #559 left them,
% kept here when #561 replaced those tests: [probe map type mismatch is
% malformed] (Jess Haley, 2026-11-30, did-schema
% did_v2_go_forward_class_audit.md): a patch-I element whose row says
% patch-Vm is carried whole as v1 (carry-170), pass 1 records no word for
% it, and this pass builds no statement of it. CONTROL: the bare `patch`
% element of the same batch, whose row states its own type, is the carry-181
% case ([element type not rebuilt carries the element]), not carry-170.
subj = subjectBody('spec_k', 'sess_k', 'L');
odd  = elementBody('el_kodd', 'sess_k', 'pk', '1', 'patch-I', 1, 'spec_k');
bare = elementBody('el_kbare', 'sess_k', 'pb', '1', 'patch', 1, 'spec_k');
daq  = daqsystemBody('acqsys_k', 'sess_k', 'intan1');
ing  = ingestedWithDeviceRows('ing_k', 'sess_k', 't0k', { ...
    {'pk', '1', 'patch-Vm', 'intan1:ai1', 'L'}, ...
    {'pb', '1', 'patch', 'intan1:ai2', 'L'}});
batch = {sessionBody('sd_k', 'sess_k', 'ref'), subj, odd, bare, daq, ing};
p1 = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
d = carryNoteOf(p1, 'el_kodd');
verifyTrue(testCase, startsWith(d, '[carry-170]'), d);
verifyTrue(testCase, startsWith(carryNoteOf(p1, 'el_kbare'), '[carry-181]'), ...
    'CONTROL: the bare patch element is the carry-181 case');
if isempty(p1.deferred_element_types)
    deferred = {};
else
    deferred = {p1.deferred_element_types.element_id};
end
verifyFalse(testCase, any(strcmp(deferred, 'el_kodd')), 'pass 1 records no word for el_kodd');
[out, ~] = decompose(batch);
verifyTrue(testCase, any(strcmp(carriedIds(out), 'el_kodd')), ...
    'the patch-I element whose row says patch-Vm is carried whole');
verifyEqual(testCase, numel(assertionsAbout(out, 'el_kodd', 'element type')), 0);
end

function testAStatementPassOneDidNotForeseeIsQuarantinedUnbuilt(testCase)
% [element type not rebuilt carries the element] (Jess Haley, 2026-11-30):
% no `element type` statement is built here any more. Pass 1 defers the
% statement of a probe whose rows will rebuild its word; when this pass
% makes no recording of it after all (here: no session document, so no epoch
% is minted and the ingested epoch is refused) the rule would keep it, and
% this pass, which cannot carry an element pass 1 converted, quarantines the
% statement unbuilt (mode_statements_quarantined_not_carried), the word in
% the quarantine entry. INVERTS testAKeptModeStatementIsBuiltWithItsReservedId,
% which built kept statements under their reserved ids
% (mode_statements_built_kept). CONTROL: a probe of the same session that no
% row names is dropped, as a probe that never recorded, and not quarantined.
subj = subjectBody('spec_q', 'sess_q', 'L');
rec  = elementBody('el_qrec', 'sess_q', 'pv', '1', 'patch-Vm', 1, 'spec_q');
idle = elementBody('el_qidle', 'sess_q', 'pi', '1', 'patch-I', 1, 'spec_q');
ing  = ingestedWithDeviceRows('ing_q', 'sess_q', 't0q', { ...
    {'pv', '1', 'patch-Vm', 'intan1:ai1', 'L'}});
batch = {subj, rec, idle, ing};   % no session document: no epoch is minted
p1 = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
recs = p1.deferred_element_types;
verifyEqual(testCase, sort({recs.element_id}), {'el_qidle', 'el_qrec'}, 'premise: both deferred');
[out, rep] = decompose(batch);
verifyEqual(testCase, rep.refused_no_epoch, 1, 'premise');
verifyEqual(testCase, rep.observations_emitted, 0, 'premise');
verifyEqual(testCase, rep.mode_statements_deferred_read, 2, 'denominator');
verifyEqual(testCase, rep.mode_statements_quarantined_not_carried, 1);
verifyEqual(testCase, rep.mode_statements_dropped_unrecorded, 1, 'CONTROL');
verifyEqual(testCase, rep.mode_statements_built_kept, 0);
verifyEqual(testCase, assertionsAbout(out, 'el_qrec', 'element type'), {});
verifyEqual(testCase, assertionsAbout(out, 'el_qidle', 'element type'), {});
q = out.quarantine(strcmp({out.quarantine.identifier}, 'did2:convert:elementTypeNotCarried'));
verifyNumElements(testCase, q, 1);
if isscalar(q)
    verifyTrue(testCase, contains(q.reason, 'el_qrec') && contains(q.reason, '"patch-Vm"'), q.reason);
    body = jsondecode(q.original_body);
    verifyEqual(testCase, char(did2.document.idOf(body)), ...
        recs(strcmp({recs.element_id}, 'el_qrec')).statement_id, 'the reserved id');
end
end

function d = carryNoteOf(result, id)
% the carried_as_v1 note pass 1 wrote for ID, '' when none
d = '';
if ~isfield(result, 'summary') || ~isfield(result.summary, 'migration_notes') ...
        || ~isfield(result.summary.migration_notes, 'carried_as_v1')
    return;
end
n = result.summary.migration_notes.carried_as_v1;
ix = find(strcmp(n.ids, id), 1);
if ~isempty(ix)
    d = n.details{ix};
end
end

function vals = assertionsAbout(result, entityId, variableName)
% the term value nodes of ENTITYID's assertions of VARIABLENAME
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
vals = {};
for k = 1:numel(result.migrated)
    d = result.migrated{k}.toStruct();
    if ~strcmp(char(d.document_class.class_name), 'assertion'); continue; end
    if ~strcmp(depVal(d, 'entity_id'), entityId); continue; end
    if ~strcmpi(char(did2.document.blockOf(d, 'statement').variable.name), variableName); continue; end
    node = '';
    if isstruct(did2.unittest.helpers.valueCell(d)) && isfield(did2.unittest.helpers.valueCell(d), 'node'); node = char(did2.unittest.helpers.valueCell(d).node); end
    vals{end+1} = node; %#ok<AGROW>
end
end

function testRenameIsGuardedWhenNoFilenavigatorId(testCase)
% ingestion_manifest REQUIRES filenavigator_id. A source epochfiles_ingested
% that carries none is LEFT as the tombstone (never quarantined) and counted --
% the guarded-passthrough idiom. Empty probemap here, so the rename decision is
% the only thing under test.
ing = ingestedRaw('ing_g', 'sess_g', 't0g', '');
ing.depends_on = struct('name', {}, 'value', {});   % NO filenavigator_id
[out, rep] = decompose({sessionBody('sd_g', 'sess_g', 'ref'), ing});

verifyEqual(testCase, rep.epochfiles_ingested_seen, 1);
verifyEqual(testCase, rep.refused_no_epoch, 0);              % epoch DOES resolve
verifyEqual(testCase, rep.rename_skipped_no_filenavigator, 1);
verifyEqual(testCase, rep.manifests_renamed, 0);
verifyEqual(testCase, rep.rename_quarantined, 0);
verifyEqual(testCase, rep.epochfiles_retired, 0);
% the source document is preserved unchanged as the tombstone class
verifyEqual(testCase, numel(bodiesOfClass(out, 'ingestion_manifest')), 0);
verifyEqual(testCase, numel(bodiesOfClass(out, 'epochfiles_ingested')), 1);
end

% ===================== no epoch document ==============================

function testAnIngestedDocWithNoMintedEpochIsRefused(testCase)
% If no `epoch` document exists for the ingested epoch (e.g. no session document,
% so epochMint refused to mint one), the whole ingested document is refused and
% nothing is emitted -- the anchor's required `relative_to` would have nowhere to
% point.
subj = subjectBody('spec_n', 'sess_n', 'L');
el   = elementBody('el_n', 'sess_n', 'tet', '1', 'n-trode', 1, 'spec_n');
ing  = ingestedWithRows('ing_n', 'sess_n', 't0n', {{'tet', '1', 'n-trode', 'L'}});
% NO session document -> epochMint mints no epoch for (sess_n, t0n).
[out, rep] = decompose({subj, el, ing});
verifyEqual(testCase, rep.epochfiles_ingested_seen, 1);
verifyEqual(testCase, rep.refused_no_epoch, 1);
verifyEqual(testCase, rep.observations_emitted, 0);
verifyEmpty(testCase, bodiesNamed(out, 'migrated_probemap_observation'));
end

% ============ kept epoch-file documents cite carry rows ===============
% Decided by Jess Haley, 2026-12-02 [kept epoch-file documents cite carry
% rows] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
% VH-Lab/NDI-matlab#1352): an epochfiles_ingested this pass keeps whole (not
% renamed to ingestion_manifest) carries a `carried_as_v1` note citing
% carry-190, and an ingested archive it keeps whole one citing carry-191, each
% saying which keep path held. Before, both were kept with no note, and the
% migration report counted them as citing no row (Dab: 25 + 1 of them). The
% counters partition: every epochfiles_ingested seen is renamed or noted.
% CONTROL: testAnIngestedEpochTakesItsArchiveAsAttached (a retired archive
% has no note).

function testAnEpochFileWithNoEpochCitesCarry190(testCase)
% no session document, so no epoch is minted: refused_no_epoch, and this
% pass emits nothing (its early return), yet the kept document is noted
subj = subjectBody('spec_cn', 'sess_cn', 'L');
el   = elementBody('el_cn', 'sess_cn', 'tet', '1', 'n-trode', 1, 'spec_cn');
ing  = ingestedWithRows('ing_cn', 'sess_cn', 't0cn', {{'tet', '1', 'n-trode', 'L'}});
[out, rep] = decompose({subj, el, ing});
verifyEqual(testCase, rep.refused_no_epoch, 1, 'premise');
verifyEqual(testCase, numel(bodiesOfClass(out, 'epochfiles_ingested')), 1, 'premise: kept whole');
d = carryNoteOf(out, 'ing_cn');
verifyTrue(testCase, startsWith(d, '[carry-190] needs_mapping: not retired, so kept whole: '), d);
verifyTrue(testCase, contains(d, ['its epoch string "t0cn" names no epoch of its ' ...
    'session (refused_no_epoch)']), d);
verifyTrue(testCase, contains(d, '[kept epoch-file documents cite carry rows]'), d);
verifyEqual(testCase, rep.epochfiles_kept_carry_noted, 1);
verifyEqual(testCase, rep.archives_kept_carry_noted, 0);
end

function testAnEpochFileWithNoFilenavigatorCitesCarry190(testCase)
ing = ingestedRaw('ing_cg', 'sess_cg', 't0cg', '');
ing.depends_on = struct('name', {}, 'value', {});   % NO filenavigator_id
[out, rep] = decompose({sessionBody('sd_cg', 'sess_cg', 'ref'), ing});
verifyEqual(testCase, rep.rename_skipped_no_filenavigator, 1, 'premise');
d = carryNoteOf(out, 'ing_cg');
verifyTrue(testCase, startsWith(d, '[carry-190] needs_mapping: '), d);
verifyTrue(testCase, contains(d, ['epoch "t0cg" has no filenavigator_id ' ...
    '(rename_skipped_no_filenavigator)']), d);
verifyEqual(testCase, rep.epochfiles_kept_carry_noted, 1);
end

function testAnEpochFileWithARowWithoutAHomeCitesCarry190(testCase)
% the headline fixture: two rows decompose, the third names a subject not in
% the batch, so the document is kept whole; this pass also emits
% observations, so the note is written on its last step, not the early return
subj = subjectBody('specimen_cr', 'sess_cr', 'L');
el   = elementBody('el_cr', 'sess_cr', 'tet', '1', 'n-trode', 1, 'specimen_cr');
ing  = ingestedWithRows('ing_cr', 'sess_cr', 't0cr', { ...
    {'tet', '1', 'n-trode', 'L'}, ...
    {'tet', '2', 'n-trode', 'L'}, ...
    {'tet', '3', 'n-trode', 'x@lab'}});
[out, rep] = decompose({sessionBody('sd_cr', 'sess_cr', 'ref'), subj, el, ing});
verifyEqual(testCase, rep.rename_skipped_rows_without_home, 1, 'premise');
verifyGreaterThan(testCase, rep.observations_emitted, 0, 'premise: not the early return');
d = carryNoteOf(out, 'ing_cr');
verifyTrue(testCase, startsWith(d, '[carry-190] needs_mapping: '), d);
% the two decomposed rows are unwirable too (their devicestring names no
% acquisition system of the batch: rows_unwirable 2, as in the headline
% test), and the third names no subject, so all 3 have no home
verifyEqual(testCase, rep.refused_no_subject + rep.rows_unwirable, 3, 'premise');
verifyTrue(testCase, contains(d, ['3 of the 3 probe-map row(s) of epoch "t0cr" have ' ...
    'no home (rename_skipped_rows_without_home)']), d);
verifyEqual(testCase, rep.epochfiles_kept_carry_noted, ...
    rep.epochfiles_ingested_seen - rep.epochfiles_retired);
verifyEqual(testCase, rep.epochfiles_kept_carry_noted, 1);
end

function testAnArchiveWithAnUnownedFileCitesCarry191(testCase)
% the fixture of testAnArchiveWithAFileNoBodyCarriesIsKept: `stray.bin` has
% no new owner, so the archive is kept whole and noted
subj = subjectBody('spec_ck', 'sess_ck', 'L');
daq  = struct();
daq.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
daq.base = struct('id', 'acqsys_ck', 'session_id', 'sess_ck', ...
    'name', 'intan1', 'datestamp', '2024-05-01T00:00:00.000Z');
daq.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
daq.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
    'value', {'nav_1', 'rdr_ck'});
arc = struct();
arc.document_class = struct('class_name', 'daqreader_mfdaq_epochdata_ingested', ...
    'class_version', 1, 'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
arc.base = struct('id', 'arc_ck', 'session_id', 'sess_ck', 'name', '', ...
    'datestamp', '2024-05-01T00:00:00.000Z');
arc.depends_on = struct('name', 'daqreader_id', 'value', 'rdr_ck');
arc.epochid = struct('epochid', 't0ck');
arc.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {{'dev_local_time'}}, 't0_t1', [0 10]));
loc = @(u) struct('delete_original', 0, 'uid', u, 'location', ['ndic://ds/' u], ...
    'parameters', '', 'location_type', 'ndicloud', 'ingest', 0);
arc.files = struct('file_list', {{'ai_group1_seg.nbf_#'}}, ...
    'file_info', struct('name', {'ai_group1_seg.nbf_1', 'stray.bin'}, ...
        'locations', {loc('u1'), loc('us')}));
ing  = ingestedWithDeviceRows('ing_ck', 'sess_ck', 't0ck', { ...
    {'p', '', 'n-trode', 'intan1:ai1-4', 'L'}}, {'/raw/t0ck/t0ck.rhd'});
[out, rep] = decompose({sessionBody('sd_ck', 'sess_ck', 'ref'), subj, daq, arc, ing});
verifyEqual(testCase, rep.archive_docs_kept_unowned_files, 1, 'premise');
verifyNotEmpty(testCase, docById(out, 'arc_ck'), 'premise: the archive is kept');
d = carryNoteOf(out, 'arc_ck');
verifyTrue(testCase, startsWith(d, ['[carry-191] needs_mapping: ingested archive not ' ...
    'retired, so kept whole: ']), d);
verifyTrue(testCase, contains(d, ['1 of the 2 file(s) it holds are carried by no ' ...
    'surviving data body (stray.bin) (archive_docs_kept_unowned_files)']), d);
verifyEqual(testCase, rep.archives_kept_carry_noted, 1);
verifyEqual(testCase, rep.epochfiles_kept_carry_noted, ...
    rep.epochfiles_ingested_seen - rep.epochfiles_retired);
end

function testAnArchiveWithAClockNotCarriedCitesCarry191(testCase)
% the fixture of testAnArchiveWhoseClockCannotBeCarriedIsKept: a `utc` clock
% with no t0_t1 column becomes no time reference, so the archive is kept
subj = subjectBody('spec_cc', 'sess_cc', 'L');
daq  = struct();
daq.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
daq.base = struct('id', 'acqsys_cc', 'session_id', 'sess_cc', ...
    'name', 'intan1', 'datestamp', '2024-05-01T00:00:00.000Z');
daq.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
daq.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
    'value', {'nav_1', 'rdr_cc'});
arc = struct();
arc.document_class = struct('class_name', 'daqreader_mfdaq_epochdata_ingested', ...
    'class_version', 1, 'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
arc.base = struct('id', 'arc_cc', 'session_id', 'sess_cc', 'name', '', ...
    'datestamp', '2024-05-01T00:00:00.000Z');
arc.depends_on = struct('name', 'daqreader_id', 'value', 'rdr_cc');
arc.epochid = struct('epochid', 't0cc');
arc.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {{'dev_local_time', 'utc'}}, 't0_t1', [0 10]));
loc = @(u) struct('delete_original', 0, 'uid', u, 'location', ['ndic://ds/' u], ...
    'parameters', '', 'location_type', 'ndicloud', 'ingest', 0);
arc.files = struct('file_list', {{'ai_group1_seg.nbf_#'}}, ...
    'file_info', struct('name', {'ai_group1_seg.nbf_1'}, 'locations', {loc('u1')}));
ing  = ingestedWithDeviceRows('ing_cc', 'sess_cc', 't0cc', { ...
    {'p', '', 'n-trode', 'intan1:ai1-4', 'L'}}, {'/raw/t0cc/t0cc.rhd'});
[out, rep] = decompose({sessionBody('sd_cc', 'sess_cc', 'ref'), subj, daq, arc, ing});
verifyEqual(testCase, rep.archive_kept_clock_not_carried, 1, 'premise');
d = carryNoteOf(out, 'arc_cc');
verifyTrue(testCase, startsWith(d, '[carry-191] needs_mapping: '), d);
verifyTrue(testCase, contains(d, ['a clock its epoch table states with times is on ' ...
    'no emitted time reference (archive_kept_clock_not_carried)']), d);
verifyEqual(testCase, rep.archives_kept_carry_noted, 1);
end

% ===================== fixtures, from the NDI writer ===================

function v1 = ingestedWithRows(docId, sessionId, epochId, rows, files)
if nargin < 5; files = {}; end
%INGESTEDWITHROWS A did_v1 epochfiles_ingested whose epochprobemap serialises the
%   given rows, each {name, reference, type, subjectstring}. devicestring is a
%   constant 'vhspike2:ai11-14' (parsed by the device half but resolving to no
%   acquisition_system in these fixtures). For a per-row devicestring, use
%   ingestedWithDeviceRows. Exact serialize() shape.
pm = sprintf('name\treference\ttype\tdevicestring\tsubjectstring\n');
for i = 1:numel(rows)
    r = rows{i};
    pm = [pm, sprintf('%s\t%s\t%s\tvhspike2:ai11-14\t%s\n', ...
        r{1}, r{2}, r{3}, r{4})]; %#ok<AGROW>
end
v1 = ingestedRaw(docId, sessionId, epochId, pm, files);
end

function v1 = ingestedRaw(docId, sessionId, epochId, probemapValue, files)
if nargin < 5; files = {}; end
%INGESTEDRAW A did_v1 epochfiles_ingested. Block key set {epoch_id, epochprobemap,
%   files}, dependency {filenavigator_id}, exactly as corpus B's documents carry.
v1 = struct();
v1.document_class = struct( ...
    'definition',         '$NDIDOCUMENTPATH/ingestion/epochfiles_ingested.json', ...
    'validation',         '$NDISCHEMAPATH/ingestion/epochfiles_ingested_schema.json', ...
    'class_name',         'epochfiles_ingested', ...
    'property_list_name', 'epochfiles_ingested', ...
    'class_version',      1, ...
    'superclasses',       struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.depends_on = struct('name', 'filenavigator_id', 'value', 'nav_1');
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
blk = struct();
blk.epoch_id = epochId;
blk.files = [{['epochid://' epochId]}, files];
blk.epochprobemap = probemapValue;
v1.epochfiles_ingested = blk;
end

function v1 = sessionBody(docId, sessionId, reference)
%SESSIONBODY A did_v1 session document. base.id and base.session_id are DIFFERENT
%   strings, as ndi.document / ndi.session mint them.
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
v1.session = struct('reference', reference);
end

function el = elementBody(docId, sessionId, name, reference, typ, direct, subjectId)
%ELEMENTBODY A did_v1 element. A DIRECT element drives jRecordingObservation to a
%   #30 recording observation of the SPECIMEN, with instrument_id = docId (the
%   element-subject, id preserved). Its subject local_identifier becomes
%   'name | reference', which is the join key a probemap row reconstructs.
el = struct();
el.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
el.depends_on = struct('name', {'subject_id'}, 'value', {subjectId});
el.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
% the class NDI writes for the type (probetype2object.json): [element class
% not rebuilt is carried] (Jess Haley, 2026-12-11) carries an element whose
% class does not rebuild, so a fixed ndi.probe.timeseries.mfdaq would carry
% every stimulator fixture
ndiClass = did2.convert.elementClassOfKind('probe', typ);
if isempty(ndiClass); ndiClass = 'ndi.probe.timeseries.mfdaq'; end
el.element = struct('ndi_element_class', ndiClass, ...
    'name', name, 'reference', reference, 'type', typ, 'direct', direct);
end

function el = derivedElementBody(docId, sessionId, name, typ, underlyingId, subjectId)
%DERIVEDELEMENTBODY A did_v1 DERIVED element (direct = 0) with an
%   underlying_element_id -- a sorted neuron on a probe. For type 'spikes' this
%   drives element.m's spike-train leaf: a #30 observation whose SUBJECT is this
%   element (the neuron, id preserved) and whose INSTRUMENT is the underlying
%   probe. That is what puts a SECOND #30 observation on the probe's instrument.
%   SUBJECTID is its subject_id edge: NDI's writer copies the underlying
%   element's subject, and [unit direct and subject rebuild from the probe]
%   (Jess Haley, 2026-10-27) carries a unit whose subject is not its probe's,
%   so a unit fixture passes its probe's subject.
el = struct();
el.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
if nargin < 6
    el.depends_on = struct('name', {'underlying_element_id'}, 'value', {underlyingId});
else
    el.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
        'value', {underlyingId, subjectId});
end
el.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
el.element = struct('ndi_element_class', 'ndi.neuron', ...
    'name', name, 'reference', '1', 'type', typ, 'direct', 0);
end

function v1 = daqsystemBody(docId, sessionId, deviceName)
%DAQSYSTEMBODY A did_v1 daqsystem; +migrators_j/daqsystem.m folds it to an
%   `acquisition_system` with base.id AND base.name PRESERVED. base.name is the
%   device half's join key (the name before the ':' in a devicestring).
v1 = struct();
v1.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', deviceName, 'datestamp', '2024-05-01T00:00:00.000Z');
% ndi_daqsystem_class MUST be non-empty: daqsystem.m returns the source as a
% (quarantining) passthrough when implClass AND all edges are empty, so a hollow
% fixture never becomes an acquisition_system. A real class name takes the
% software-fold path and PRESERVES base.id + base.name onto the acquisition_system.
v1.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
% acquisition_system.reader_id and epoch_file_pattern_id are REQUIRED (Jess
% Haley 2026-10-22 [required acquisition edges]); a real v1 daqsystem always
% names both (its template requires them), so the fixture does too.
v1.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
    'id', {['nav_' docId], ['rdr_' docId]});
end

function v1 = daqsystemOnNavigator(docId, sessionId, deviceName, navId)
% daqsystemBody whose navigator is NAVID
v1 = daqsystemBody(docId, sessionId, deviceName);
v1.depends_on(1).id = navId;
end

function testIdenticalWiringsInTwoEpochsAreOneWiringOfAnEpochGroup(testCase)
% DID-matlab #484 W1, W2 (Decided by Jess Haley, 2026-12-02, did-schema
% did_v2_go_forward_class_audit.md): [a wiring names its epoch group through
% its time], [one epoch group per distinct epoch set], revisited 2026-12-27 by
% [one epoch group per rig setup]. One probe wired alike in two epochs of one
% session. THE TIME MODEL: one `connected to` relation, its time framed by the
% standing group of the two epochs (origin_relation RO:0002092, no reading);
% the group is an entity of type Group (NCIT:C43359); each epoch is member_of
% it; the group's id is a content id (of the rig setup since 2026-12-27:
% testAGroupIsOneRigSetupAndARewiringStartsANewGroup), so a re-run gives the
% same id; both manifests round trip.
v1 = twoEpochWiring({'p'});
[out, rep] = decompose(v1);
verifyEqual(testCase, rep.wiring_relations_minted, 1, '[wiring recorded once]');
verifyEqual(testCase, rep.wiring_relations_grouped, 1);
verifyEqual(testCase, rep.wiring_epoch_groups_minted, 1);
verifyEqual(testCase, rep.wiring_group_memberships, 2);
g = groupEntities(out);
assertNumElements(testCase, g, 1);
verifyEqual(testCase, char(did2.document.entityTypeOf(g{1}).node), 'NCIT:C43359');
verifyEqual(testCase, char(did2.document.blockOf(g{1}, 'entity').name), 'epochs t0w1, t0w2');
members = membersOf(out, char(did2.document.idOf(g{1})));
verifyEqual(testCase, numel(members), 2, 'each epoch is member_of the group');
w = rawWirings(out);
assertNumElements(testCase, w, 1);
t = rawDoc(out, depVal(w{1}, 'time_reference_id'));
assertNotEmpty(testCase, t, 'the wiring names a time in the batch');
verifyEqual(testCase, depVal(t, 'frame_id'), char(did2.document.idOf(g{1})), 'the time is framed by the group');
tr = did2.document.blockOf(t, 'time_reference');   % either layout
verifyEqual(testCase, char(tr.origin_relation.node), 'RO:0002092');
verifyFalse(testCase, isfield(tr, 'value') && isstruct(tr.value) ...
    && isfield(tr.value, 'start'), 'no reading');
[out2, ~] = decompose(v1);
g2 = groupEntities(out2);
verifyEqual(testCase, char(did2.document.idOf(g2{1})), char(did2.document.idOf(g{1})), 'a re-run gives the same group id');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(v1), out);
for id = {'ing_w1', 'ing_w2'}
    verifyFalse(testCase, failedSource(r, id{1}), failureText(r, id{1}));
end
end

function testTwoProbesOnOneEpochSetShareOneGroup(testCase)
% #484 W2: one standing group per DISTINCT set of epochs, per session: two
% probes wired in the same two epochs are two wirings of one group
v1 = twoEpochWiring({'p', 'q'});
[out, rep] = decompose(v1);
verifyEqual(testCase, rep.wiring_relations_minted, 2);
verifyEqual(testCase, rep.wiring_relations_grouped, 2);
verifyEqual(testCase, rep.wiring_epoch_groups_minted, 1);
verifyEqual(testCase, rep.wiring_group_memberships, 2);
w = rawWirings(out);
assertNumElements(testCase, w, 2);
verifyEqual(testCase, depVal(w{1}, 'time_reference_id'), depVal(w{2}, 'time_reference_id'), ...
    'both wirings name the group''s one time');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(v1), out);
for id = {'ing_w1', 'ing_w2'}
    verifyFalse(testCase, failedSource(r, id{1}), failureText(r, id{1}));
end
end

function testAWiringOfOneEpochKeepsItsEpochAnchor(testCase)
% #484 W1 applies to a wiring recorded for a GROUP of epochs; a wiring held
% for one epoch keeps that epoch's anchor as its time and makes no group
v1 = twoEpochWiring({'p'});
v1 = v1(1:end-1);   % drop the second epoch's manifest
[out, rep] = decompose(v1);
verifyEqual(testCase, rep.wiring_relations_minted, 1);
verifyEqual(testCase, rep.wiring_relations_grouped, 0);
verifyEqual(testCase, rep.wiring_epoch_groups_minted, 0);
verifyEmpty(testCase, groupEntities(out));
end

function testAGroupIsOneRigSetupAndARewiringStartsANewGroup(testCase)
% Decided by Jess Haley, 2026-12-27 [one epoch group per rig setup] (did-schema
% docs/plans/did_v2_go_forward_class_audit.md), revisiting [one epoch group per
% distinct epoch set] ("a content id of the sorted epoch ids"): "the wirings a
% rig holds together share one standing epoch group per rig setup in a
% session; each new epoch adds one `member of` to its rig setup's group; a
% rewiring starts a new group." Probe p is wired in t0s1..t0s4; probe q is
% added in t0s3 (a rewiring). INVERTED: one group per distinct epoch set gave
% two groups ({t0s1..t0s4} for p, {t0s3, t0s4} for q) and six memberships.
% Now the rig has two setups, {p} in t0s1-t0s2 and {p, q} in t0s3-t0s4: two
% groups, four memberships, and p (held across the rewiring) is one relation
% per setup (Proposed, not decided: that split). A fifth epoch with the second
% setup adds one membership to the same group: its id is a content id of the
% setup, not of its epochs.
v1 = setupWiring({{'p'}, {'p'}, {'p', 'q'}, {'p', 'q'}});
[out, rep] = decompose(v1);
verifyEqual(testCase, rep.wiring_rig_setups, 2, 'the denominator: the rig''s setups');
% census counters (report only): before, the (session, rig, epoch) holdings
% and the setups held in 2+ epochs with their epochs; after, the groups above
verifyEqual(testCase, rep.wiring_setup_epochs, 4, 'four epochs of the rig');
verifyEqual(testCase, rep.wiring_setups_multi_epoch, 2, 'both setups held in 2+ epochs');
verifyEqual(testCase, rep.wiring_setup_epochs_shared, 4, 'the epochs those setups hold');
% the census counters on the REAL emitted epochs, groups and memberships
% (epochMint, then this pass): the epoch index is not empty, and the output's
% groups and epoch memberships match what was minted (run 52772209320 read 0)
cc = did2.unittest.helpers.censusCounters(out.migrated, out);
verifyGreaterThanOrEqual(testCase, cc.epoch_entities_indexed, 4, 'the four epochs are indexed');
verifyEqual(testCase, cc.epoch_groups.after.epoch_groups_in_output, 2);
verifyEqual(testCase, cc.epoch_groups.after.epoch_memberships_in_output, 4);
verifyEqual(testCase, rep.wiring_epoch_groups_minted, 2);
verifyEqual(testCase, rep.wiring_group_memberships, 4);
verifyEqual(testCase, rep.wiring_relations_per_setup, 1, 'p is held across the rewiring');
verifyEqual(testCase, rep.wiring_relations_minted, 3);
verifyEqual(testCase, rep.wiring_relations_grouped, 3);
verifyEqual(testCase, rep.fold_quarantined, 0);
g = groupEntities(out);
assertNumElements(testCase, g, 2);
names = sort(cellfun(@(x) char(did2.document.blockOf(x, 'entity').name), g, 'UniformOutput', false));
verifyEqual(testCase, names, {'epochs t0s1, t0s2', 'epochs t0s3, t0s4'});
w = rawWirings(out);
assertNumElements(testCase, w, 3);
frames = cell(1, numel(w));
for k = 1:numel(w)
    t = rawDoc(out, depVal(w{k}, 'time_reference_id'));
    assertNotEmpty(testCase, t, 'each wiring names a time in the batch');
    frames{k} = depVal(t, 'frame_id');
end
gids = cellfun(@(x) char(did2.document.idOf(x)), g, 'UniformOutput', false);
verifyTrue(testCase, all(ismember(frames, gids)), 'every wiring is timed by its setup''s group');
verifyEqual(testCase, sort(cellfun(@(x) numel(membersOf(out, x)), gids)), [2 2]);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(v1), out);
for e = 1:4
    id = sprintf('ing_s%d', e);
    verifyFalse(testCase, failedSource(r, id), failureText(r, id));
end
% a further epoch in the second setup joins its group
[out5, rep5] = decompose(setupWiring({{'p'}, {'p'}, {'p', 'q'}, {'p', 'q'}, {'p', 'q'}}));
verifyEqual(testCase, rep5.wiring_epoch_groups_minted, 2);
verifyEqual(testCase, rep5.wiring_group_memberships, 5, 'one more member_of');
g5 = groupEntities(out5);
gids5 = cellfun(@(x) char(did2.document.idOf(x)), g5, 'UniformOutput', false);
verifyEqual(testCase, sort(gids5), sort(gids), 'the setups'' groups keep their ids');
end

function testASetupHeldInOneEpochKeepsItsEpochAnchor(testCase)
% [one epoch group per rig setup] with [a one-epoch wiring keeps its epoch's
% time]: a rig setup held in one epoch makes no group, and its wirings keep
% that epoch's anchor (Proposed, not decided: the one-epoch rule read for a
% setup). p is wired in t0s1 and t0s2, q only in t0s2: two one-epoch setups,
% no group; p is one relation per setup, each timed by its epoch's anchor.
v1 = setupWiring({{'p'}, {'p', 'q'}});
[out, rep] = decompose(v1);
verifyEqual(testCase, rep.wiring_rig_setups, 2);
verifyEqual(testCase, rep.wiring_epoch_groups_minted, 0);
verifyEqual(testCase, rep.wiring_setup_epochs, 2, 'census counter: two epochs of the rig');
verifyEqual(testCase, rep.wiring_setups_multi_epoch, 0, 'census counter: no setup in 2+ epochs');
verifyEqual(testCase, rep.wiring_setup_epochs_shared, 0);
verifyEqual(testCase, rep.wiring_relations_grouped, 0);
verifyEqual(testCase, rep.wiring_relations_per_setup, 1);
verifyEmpty(testCase, groupEntities(out));
w = rawWirings(out);
verifyNumElements(testCase, w, 3);
times = cellfun(@(x) depVal(x, 'time_reference_id'), w, 'UniformOutput', false);
verifyNumElements(testCase, unique(times), 2, 'each wiring is timed by its own epoch''s anchor');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(v1), out);
for e = 1:2
    id = sprintf('ing_s%d', e);
    verifyFalse(testCase, failedSource(r, id), failureText(r, id));
end
end

function v1 = setupWiring(probesByEpoch)
% a session with one rig (intan1) and, in epoch t0s<e>, the probes
% PROBESBYEPOCH{e} (n-trodes of subject L), each on its own channels (p on
% ai1-4, q on ai5-8), as twoEpochWiring builds them
v1 = {sessionBody('sd_s', 'sess_s', 'ref'), subjectBody('spec_s', 'sess_s', 'L'), ...
    daqsystemBody('acqsys_s', 'sess_s', 'intan1')};
chans = containers.Map({'p', 'q'}, {'intan1:ai1-4', 'intan1:ai5-8'});
probes = unique([probesByEpoch{:}]);
for k = 1:numel(probes)
    v1{end+1} = elementBody(['el_s_' probes{k}], 'sess_s', probes{k}, '1', 'n-trode', 1, 'spec_s'); %#ok<AGROW>
end
for e = 1:numel(probesByEpoch)
    rows = cellfun(@(p) {p, '1', 'n-trode', chans(p), 'L'}, probesByEpoch{e}, 'UniformOutput', false);
    ing = ingestedWithDeviceRows(sprintf('ing_s%d', e), 'sess_s', sprintf('t0s%d', e), rows);
    ing.depends_on.value = 'nav_acqsys_s';
    v1{end+1} = ing; %#ok<AGROW>
end
end

function v1 = twoEpochWiring(probes)
% a session with one rig (intan1) and the probes PROBES (n-trodes of subject
% L), each wired alike ('intan1:ai1-4') in two epochs, t0w1 and t0w2
v1 = {sessionBody('sd_w', 'sess_w', 'ref'), subjectBody('spec_w', 'sess_w', 'L'), ...
    daqsystemBody('acqsys_w', 'sess_w', 'intan1')};
rows = {};
for k = 1:numel(probes)
    v1{end+1} = elementBody(['el_w_' probes{k}], 'sess_w', probes{k}, '1', 'n-trode', 1, 'spec_w'); %#ok<AGROW>
    rows{end+1} = {probes{k}, '1', 'n-trode', 'intan1:ai1-4', 'L'}; %#ok<AGROW>
end
v1{end+1} = ingestedWithDeviceRows('ing_w1', 'sess_w', 't0w1', rows);
v1{end+1} = ingestedWithDeviceRows('ing_w2', 'sess_w', 't0w2', rows);
% the rig reads the manifests' files (daqsystemBody's navigator), so the round
% trip finds the rows' statements through the rig
for k = numel(v1) - 1:numel(v1)
    v1{k}.depends_on.value = 'nav_acqsys_w';
end
end

function g = groupEntities(result)
% the entities of type Group (NCIT:C43359) in the batch, as written
g = {};
for k = 1:numel(result.migrated)
    d = result.migrated{k}.toStruct();
    if strcmp(char(d.document_class.class_name), 'entity') && ~isempty(did2.document.entityTypeOf(d)) ...
            && isstruct(did2.document.entityTypeOf(d)) && strcmp(char(did2.document.entityTypeOf(d).node), 'NCIT:C43359')
        g{end+1} = d; %#ok<AGROW>
    end
end
end

function m = membersOf(result, groupId)
% the member_of (RO:0002350) relations whose parent is GROUPID
m = {};
for k = 1:numel(result.migrated)
    d = result.migrated{k}.toStruct();
    if strcmp(char(d.document_class.class_name), 'directed_relation') ...
            && strcmp(char(did2.document.blockOf(d, 'directed_relation').relation.node), 'RO:0002350') ...
            && strcmp(depVal(d, 'parent_id'), groupId)
        m{end+1} = d; %#ok<AGROW>
    end
end
end

function w = rawWirings(result)
% the `connected to` (RO:0002170) relations, as written
w = {};
for k = 1:numel(result.migrated)
    d = result.migrated{k}.toStruct();
    if ~strcmp(char(d.document_class.class_name), 'directed_relation'); continue; end
    rel = did2.document.blockOf(d, 'directed_relation').relation;
    if isstruct(rel) && isfield(rel, 'node') && strcmp(char(rel.node), 'RO:0002170')
        w{end+1} = d; %#ok<AGROW>
    end
end
end

function d = rawDoc(result, id)
% the document with base.id ID, as written (no time view)
d = [];
for k = 1:numel(result.migrated)
    s = result.migrated{k}.toStruct();
    if strcmp(char(did2.document.idOf(s)), id); d = s; return; end
end
end

function v1 = ingestedWithDeviceRows(docId, sessionId, epochId, rows, files)
if nargin < 5; files = {}; end
%INGESTEDWITHDEVICEROWS Like ingestedWithRows, but each row is the FULL 5-tuple
%   {name, reference, type, devicestring, subjectstring} so a test can drive the
%   device half. Exact serialize() shape.
pm = sprintf('name\treference\ttype\tdevicestring\tsubjectstring\n');
for i = 1:numel(rows)
    r = rows{i};
    pm = [pm, sprintf('%s\t%s\t%s\t%s\t%s\n', ...
        r{1}, r{2}, r{3}, r{4}, r{5})]; %#ok<AGROW>
end
v1 = ingestedRaw(docId, sessionId, epochId, pm, files);
end

function v1 = subjectBody(docId, sessionId, localId)
%SUBJECTBODY A did_v1 subject carrying a local_identifier the subject migrator
%   preserves. The SPECIMEN a probemap subjectstring is joined against.
v1 = struct();
v1.document_class = struct('class_name', 'subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.subject = struct('local_identifier', localId, 'description', '');
end

% ===================== helpers ============================================

function tf = isDirection(key, direction)
% KEY (did2.unittest.helpers.classKey) is a statement of DIRECTION: the #88
% '<direction>+<kind>'. A joined old name does NOT count, so an emitter that
% regressed to one fails here.
tf = strcmp(key, direction) || strncmp(key, [direction '+'], numel(direction) + 1);
end

function out = relationsNamed(result, handle)
% the directed_relations of RESULT whose relation is HANDLE (by
% did2.build.vocabularyHandle)
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
out = {};
for k = 1:numel(result.migrated)
    d = result.migrated{k};
    if isa(d, 'did2.document'); d = d.toStruct(); end
    if strcmp(char(d.document_class.class_name), 'directed_relation') ...
            && strcmp(did2.build.vocabularyHandle('relation', did2.document.blockOf(d, 'directed_relation').relation), handle)
        out{end+1} = d; %#ok<AGROW>
    end
end
end

function out = bodiesNamed(result, baseName)
%BODIESNAMED The bodies a role marker used to tag on base.name.
%   UPDATED for did-schema #88: V_eta documents write no base.name (#73 item 54),
%   so the role is read off the structure instead:
%     migrated_probemap_observation / _manipulation
%         an observation / manipulation whose time reference anchors at an EPOCH
%         (the probemap pass anchors every row at its epoch);
%     migrated_probemap_epoch_anchor
%         a relative_time_reference whose referent is an epoch;
%     migrated_recording_observation
%         an observation with an instrument whose time reference anchors at the
%         SESSION (the element migrator's whole-session recording observation).
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
docs = cell(1, numel(result.migrated));
byId = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(result.migrated)
    docs{k} = result.migrated{k}.toStruct();
    byId(char(did2.document.idOf(docs{k}))) = docs{k};
end
out = {};
for k = 1:numel(docs)
    b = docs{k};
    leaf = char(did2.unittest.helpers.classKey(b));
    switch baseName
        case 'migrated_probemap_epoch_anchor'
            hit = strcmp(leaf, 'relative_time_reference') ...
                && strcmp(entityTypeOf(byId, depVal(b, 'referent_id')), 'epoch');
        case 'migrated_probemap_observation'
            hit = isDirection(leaf, 'observation') ...
                && strcmp(anchorKind(byId, b), 'epoch');
        case 'migrated_probemap_manipulation'
            hit = isDirection(leaf, 'manipulation') ...
                && strcmp(anchorKind(byId, b), 'epoch');
        case 'migrated_recording_observation'
            hit = isDirection(leaf, 'observation') && ~isempty(depVal(b, 'instrument_id')) ...
                && strcmp(anchorKind(byId, b), 'session');
        otherwise
            error('bodiesNamed: unknown role %s', baseName);
    end
    if hit; out{end+1} = b; end %#ok<AGROW>
end
end


function ids = carriedIds(result)
%CARRIEDIDS base.id of every migrated document stamped did_v1 (carried as v1).
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
ids = {};
for k = 1:numel(result.migrated)
    b = result.migrated{k}.toStruct();
    if isfield(b, 'document_class') && isfield(b.document_class, 'schema_version') ...
            && strcmp(char(b.document_class.schema_version), 'did_v1')
        ids{end+1} = char(did2.document.idOf(b)); %#ok<AGROW>
    end
end
end

function out = uncarriedSlices(result)
%UNCARRIEDSLICES The element-epoch slices left in the batch (sliceBodies) whose
%   source pass 1 did not carry as v1 (result.source_outputs `carried`).
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
carried = {};
if isfield(result, 'source_outputs') && isfield(result.source_outputs, 'carried')
    so = result.source_outputs([result.source_outputs.carried]);
    carried = {so.id};
end
out = {};
for b = sliceBodies(result)
    if ~any(strcmp(carried, char(did2.document.idOf(b{1}))))
        out{end+1} = b{1}; %#ok<AGROW>
    end
end
end

function out = sliceBodies(result)
%SLICEBODIES The element-epoch slices left in the batch: v1 element_epoch
%   documents pass 1 handed on ([retired classes leave V2], Decided by Jess
%   Haley, 2026-10-25, step (1)) and, from a batch written before,
%   acquisition_epoch documents. Both are counted, so a dissolution test cannot
%   pass because the class it looked for is no longer written.
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
out = [bodiesOfClass(result, 'element_epoch'), bodiesOfClass(result, 'acquisition_epoch')];
end

function out = bodiesOfClass(result, className)
%BODIESOFCLASS Migrated bodies (as structs) of document_class className.
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
out = {};
for k = 1:numel(result.migrated)
    b = result.migrated{k}.toStruct();
    if isfield(b, 'document_class') && isfield(b.document_class, 'class_name') ...
            && strcmp(char(did2.unittest.helpers.classKey(b)), className)
        out{end+1} = b; %#ok<AGROW>
    end
end
end

function m = entitiesOf(result)
% the batch's entities by id (the subjects did2.convert.isSpikeTimesObservation
% reads)
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(result.migrated)
    d = result.migrated{k}.toStruct();
    if strcmp(char(d.document_class.class_name), 'entity')
        m(char(did2.document.idOf(d))) = d;
    end
end
end

function v = depVal(b, name)
%DEPVAL Value of one depends_on entry on a body STRUCT, '' when absent/empty.
v = '';
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
deps = b.depends_on;
if iscell(deps); items = deps(:)';
elseif isstruct(deps); items = num2cell(deps(:)');
else; return; end
for k = 1:numel(items)
    d = items{k};
    if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(char(d.name), name)
        continue;
    end
    if isfield(d, 'value') && ~isempty(d.value); v = char(d.value);
    elseif isfield(d, 'document_id') && ~isempty(d.document_id); v = char(d.document_id); end
    return;
end
end

function t = anchorKind(byId, b)
% the entity type of the referent of B's (first) time reference
t = '';
tr = depVal(b, 'time_reference_id');
if isempty(tr) || ~isKey(byId, tr); return; end
t = entityTypeOf(byId, depVal(byId(tr), 'referent_id'));
end


function t = entityTypeOf(byId, id)
t = '';
if isempty(id) || ~isKey(byId, id); return; end
d = byId(id);
et = did2.document.entityTypeOf(d);   % either layout and name (entity_type on the switch schema)
if isstruct(et) && isfield(et, 'name')
    t = did2.build.vocabularyHandle('entity_type', et);
end
end


function ch = channelsOf(result, b)
% [probe wiring is a relation] (Jess Haley 2026-11-01): an observation's
% channels are the conditions of its probe's wiring relation
ch = [];
w = wiringOf(result, b);
if ~isempty(w); ch = did2.document.blockOf(w, 'directed_relation').conditions; end
end


function w = wiringOf(result, b)
% the `connected to` relation whose child is the observation's instrument and
% whose time is the observation's epoch anchor
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
w = [];
instr = depVal(b, 'instrument_id');
anchor = depVal(b, 'time_reference_id');
if isempty(instr); return; end
for k = 1:numel(result.migrated)
    d = result.migrated{k}.toStruct();
    if ~strcmp(char(d.document_class.class_name), 'directed_relation'); continue; end
    % a pass-1 `observes` handle has no node
    rel = did2.document.blockOf(d, 'directed_relation').relation;
    if ~isstruct(rel) || ~isfield(rel, 'node') || ~strcmp(char(rel.node), 'RO:0002170'); continue; end
    if strcmp(depVal(d, 'child_id'), instr) && strcmp(depVal(d, 'time_reference_id'), anchor)
        w = d;
        return;
    end
end
end


function id = rigDeviceOf(result, sysId)
% the rig's device entity for the v1 daqsystem SYSID: a stated rig keeps the
% daqsystem's id on its `device` entity (+migrators_j/daqsystem.m; [DAQ setup
% is statements about the rig], Jess Haley, 2026-12-10); '' when the result
% holds no entity of that id. Until 2026-12-15 [configuration shape removed]
% it was the `device_id` of the acquisition configuration SYSID.
id = '';
d = docById(result, sysId);
if ~isempty(d) && strcmp(did2.unittest.helpers.classKey(d), 'device')
    id = sysId;
end
end

function d = docById(result, id)
result = did2.unittest.helpers.viewResultTimes(result);   % both time shapes (did-schema #449)
d = [];
for k = 1:numel(result.migrated)
    s = result.migrated{k}.toStruct();
    if strcmp(char(did2.document.idOf(s)), id); d = s; return; end
end
end

function v = depVals(b, name)
%DEPVALS Every value of a REPEATED edge (owner_id, T15), in order.
v = {};
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
deps = b.depends_on;
if iscell(deps); items = deps(:)';
else; items = num2cell(deps(:)'); end
for k = 1:numel(items)
    d = items{k};
    if ~isstruct(d) || ~strcmp(char(d.name), name); continue; end
    if isfield(d, 'value') && ~isempty(d.value); v{end+1} = char(d.value); %#ok<AGROW>
    elseif isfield(d, 'document_id') && ~isempty(d.document_id); v{end+1} = char(d.document_id); end %#ok<AGROW>
end
end

function k = kindOf(b)
% the value kind of the statement B (did2.convert.statementKind), either layout
[~, k] = did2.convert.statementKind(b);
end

function tf = isByLocationBody(b)
% B records its first file by location (location_type 'file', ingest 0)
tf = false;
if ~isfield(b, 'files') || ~isstruct(b.files) || ~isfield(b.files, 'file_info')
    return;
end
fi = b.files.file_info;
if isempty(fi) || ~isfield(fi(1), 'locations') || isempty(fi(1).locations)
    return;
end
tf = strcmp(char(fi(1).locations(1).location_type), 'file');
end

function n = bodyFormatNode(b)
% the node of a data body's `format` ('' when it has none)
n = '';
f = did2.document.blockOf(b, 'data_body').format;
if isstruct(f) && isfield(f, 'node'); n = char(f.node); end
end
