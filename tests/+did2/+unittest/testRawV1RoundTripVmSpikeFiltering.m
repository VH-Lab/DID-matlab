function tests = testRawV1RoundTripVmSpikeFiltering
%TESTRAWV1ROUNDTRIPVMSPIKEFILTERING vmspikefilteringparameters read as raw
%   v1, and its round trip.
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md): [migrators read raw v1], [migration
%   reliability practices] (a), [renames carry is temporary]; 2026-10-27
%   [fields outside the template are malformed] (carry-100).
%
%   THE v1 DOCUMENTS are built from NDI's template at the locked NDI-matlab
%   `main` (441530d; tests/+did2/fixtures/ndi_templates, copied verbatim):
%   apps/vhlab_voltage2firingrate/vmspikefilteringparameters.json + base.json
%   + epochid.json + app.json, the template's own values (`threshold` the
%   STRING "0.030", `rm60Hz` camelCase, `spiketimes` empty) with the sampling
%   rates, the epoch, the element edge and the app's name and version set. The
%   writer, vhlab_voltage2firingrate, is in no repository we hold, and no
%   corpus of the four zips holds one.
%
%   The fold to a `method` is unchanged: the raw block's `rm60Hz` lands in the
%   bag as `filter.rm60_hz`, the spelling the renamed path gave it. A non-empty
%   `spiketimes` is carried (carry-143), as before. No known findings.
%
%   [vmspike never resamples] (Decided by Jess Haley, 2026-12-02, did-schema
%   did_v2_go_forward_class_audit.md): no resampling parameter is written.
%   `new_sampling_rate` would be restated from the recording's own sample
%   interval, which no document states, so a document stating it (every
%   template-shaped one) is carried whole as v1; the fold and its round trip
%   are tested on the same documents without it (withoutNewSamplingRate).
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function testTheClassIsSwitched(testCase)
verifyTrue(testCase, any(strcmp(did2.convert.rawV1Classes(), 'vmspikefilteringparameters')));
out = runRaw(writerFilter('vfp_1', ''));
verifyEqual(testCase, out.summary.legacy_ndi_document.bodies_read_raw_v1, 1);
end

function testTheTemplateShapeIsCarriedForItsNewSamplingRate(testCase)
% [vmspike never resamples] (Decided by Jess Haley, 2026-12-02): the
% template's `new_sampling_rate`, as the writer sets it (the recording's own
% interval, newsi = t_raw(2)-t_raw(1)) or as the fixture states it, cannot be
% restated from a recording interval no document states: carried whole as
% v1, and the carry round trips
for v1 = {writerFilter('vfp_1', ''), namedFilter('vfp_n', ''), writerInterval('vfp_i')}
    [carried, notes, out] = did2.unittest.helpers.carryNote(v1);
    verifyEmpty(testCase, out.quarantine);
    verifyTrue(testCase, carried, 'carried as the untouched v1 source');
    verifyTrue(testCase, contains(notes, 'vmspikefilteringparameters.new_sampling_rate') ...
        && contains(notes, '[vmspike never resamples]'), notes);
    r = did2.convert.roundtrip.check(v1{1}, out.migrated);
    verifyTrue(testCase, r.carried);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, ...
        sprintf('vmspikefilteringparameters %s (new_sampling_rate)', v1{1}.base.id), {});
end
end

function testTheTemplateShapeFoldsAndRoundTrips(testCase)
% UPDATED 2026-12-02 ([vmspike never resamples]): without new_sampling_rate,
% which a document stating it carries (above).
% UPDATED 2026-12-02 ([multi-step methods are pipelines], [vmspike 60 Hz
% removal is a Savitzky-Golay step], [an unnamed pipeline is named from its
% v1 class], Jess Haley, did-schema did_v2_go_forward_class_audit.md): rm60Hz
% 1 makes the settings a pipeline (the settings, then the Savitzky-Golay
% step). The writer
% (E.newdocument) leaves base.name empty, so the group is named from the v1
% class ("vmspike filtering"); the document folds and round trips, named or
% not.
for v1 = {withoutNewSamplingRate(writerFilter('vfp_1', '')), ...
        withoutNewSamplingRate(namedFilter('vfp_n', ''))}
    out = runRaw(v1{1});
    verifyEmpty(testCase, out.quarantine);
    verifyEmpty(testCase, out.passthrough, 'folded, not carried');
    r = did2.convert.roundtrip.check(v1{1}, out.migrated);
    verifyFalse(testCase, r.carried);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, ...
        sprintf('vmspikefilteringparameters (name "%s")', v1{1}.base.name), {});
end
end

function testTheWritersMedianFilterRoundTrips(testCase)
% the only writer's settings (VH-Lab/vhlab-publishedstudies
% roy_et_al_2020/intracell_strf_binnedspikeratevm.m): the median filter with
% its MedFilterWidth in samples, then the Savitzky-Golay step (without
% new_sampling_rate: [vmspike never resamples])
v1 = withoutNewSamplingRate(namedFilter('vfp_m', ''));
v1.vmspikefilteringparameters.filter_algorithm = 'medfilt1';
v1.vmspikefilteringparameters.filter_algorithm_parameters = struct( ...
    'filter_algorithm_parameter_name', 'MedFilterWidth', ...
    'filter_algorithm_parameter_value', 80);
v1 = jsondecode(jsonencode(v1));
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'vmspikefilteringparameters (median filter)', {});
end

function testSpiketimesStillCarry(testCase)
v1 = writerFilter('vfp_s', [0.11 0.22 0.35]);
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
verifyTrue(testCase, carried, 'carried as the untouched v1 source');
verifyTrue(testCase, contains(notes, '[carry-143] '), notes);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'vmspikefilteringparameters (spiketimes)', {});
end

function testARunEnvironmentStillCarries(testCase)
v1 = writerFilter('vfp_o', '');
v1.app.os = 'GLNXA64';
[carried, notes] = did2.unittest.helpers.carryNote({v1});
verifyTrue(testCase, carried);
verifyTrue(testCase, contains(notes, '[carry-005] '), notes);
end

function testAFieldOutsideTheTemplateCarriesIt(testCase)
v1 = writerFilter('vfp_x', '');
v1.app.license = 'MIT';
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: app.license');
v1 = did2.unittest.helpers.setDependency(writerFilter('vfp_x', ''), 'stimulus_presentation_id', 'sp_1');
verifyCarried(testCase, v1, 'depends_on(stimulus_presentation_id)');
v1 = writerFilter('vfp_x', '');
v1.notes = struct('text', 'kept');
verifyCarried(testCase, v1, 'unplaced: notes');
% two spellings of rm60Hz that disagree: what universalRenames would discard
v1 = writerFilter('vfp_x', '');
v1.vmspikefilteringparameters.rm60_hz = 0;
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: vmspikefilteringparameters.rm60Hz');
end

function testAChangedValueIsReportedLost(testCase)
v1 = withoutNewSamplingRate(namedFilter('vfp_1', ''));
out = runRaw(v1);
v1.vmspikefilteringparameters.refract = 0.003;
v1.vmspikefilteringparameters.threshold = '0.031';
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyEqual(testCase, sort({r.lost.path}), {'vmspikefilteringparameters.refract', ...
    'vmspikefilteringparameters.threshold'});
end

function testAnUnplacedDocumentFailsTheRoundTrip(testCase)
v1 = withoutNewSamplingRate(namedFilter('vfp_1', ''));
out = runRaw(v1);
extra = runRaw(withoutNewSamplingRate(namedFilter('vfp_2', ''))).migrated;
r = did2.convert.roundtrip.check(v1, [out.migrated, extra(1)]);
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
end

% ===================== fixtures, from the TEMPLATE ======================

function v1 = writerFilter(id, spiketimes)
v1 = did2.unittest.helpers.ndiDocument('vmspikefilteringparameters', 'Id', id);
v1.vmspikefilteringparameters.sampling_rate = 30000;
v1.vmspikefilteringparameters.new_sampling_rate = 10000;
v1.vmspikefilteringparameters.spiketimes = spiketimes;
v1.epochid.epochid = 't00001';
v1.app.name = 'vhlab_voltage2firingrate';
v1.app.version = '0.9';
v1 = did2.unittest.helpers.setDependency(v1, 'element_id', '41268b6f5c6a3d4e_bf000000000000e1');
v1 = jsondecode(jsonencode(v1));
end

% ===================== helpers =========================================

function v1 = namedFilter(id, spiketimes)
% writerFilter with a name, which a pipeline group needs
v1 = writerFilter(id, spiketimes);
v1.base.name = 'vmfilter';
end

function v1 = writerInterval(id)
% the writer's value: newsi = t_raw(2)-t_raw(1), a 10 kHz recording's interval
v1 = namedFilter(id, '');
v1.vmspikefilteringparameters.new_sampling_rate = 1e-4;
v1 = jsondecode(jsonencode(v1));
end

function v1 = withoutNewSamplingRate(v1)
% the document with no new_sampling_rate, which the fold reaches ([vmspike
% never resamples]: a document stating it is carried)
v1.vmspikefilteringparameters = rmfield(v1.vmspikefilteringparameters, 'new_sampling_rate');
end

function out = runRaw(v1)
% pass 1, then the epoch pass for a settings document naming an epoch
% ([parked epochid is a link, not a term], Jess Haley, 2026-12-01)
if ~iscell(v1); v1 = {v1}; end
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
out = did2.unittest.helpers.withEpochPass(out, false);
end

function verifyCarried(testCase, v1, part)
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
label = sprintf('vmspikefilteringparameters (%s)', part);
verifyEmpty(testCase, out.quarantine, label);
verifyTrue(testCase, carried, [label ': not carried as the untouched v1 source']);
verifyTrue(testCase, contains(notes, part), sprintf('%s: the note does not name it: %s', label, notes));
end
