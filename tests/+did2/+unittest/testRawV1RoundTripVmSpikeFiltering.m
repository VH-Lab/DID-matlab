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
%   [vmspike keeps its input sample interval] (Decided by Jess Haley,
%   2026-12-03): `new_sampling_rate` is the parameter wikidata:Q137925352
%   "sampling period", and round trips exactly
%   (testTheInputSampleIntervalRoundTripsExactly).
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

function testTheTemplateShapeFoldsAndRoundTrips(testCase)
% UPDATED 2026-12-02 ([multi-step methods are pipelines], [vmspike 60 Hz
% removal is a Savitzky-Golay step], [an unnamed pipeline is named from its
% v1 class], Jess Haley, did-schema did_v2_go_forward_class_audit.md): rm60Hz
% 1 makes the settings a pipeline (the settings, then the Savitzky-Golay
% step). The writer
% (E.newdocument) leaves base.name empty, so the group is named from the v1
% class ("vmspike filtering"); the document folds and round trips, named or
% not.
for v1 = {writerFilter('vfp_1', ''), namedFilter('vfp_n', '')}
    out = runRaw(v1{1});
    verifyEmpty(testCase, out.quarantine);
    verifyEmpty(testCase, out.passthrough, 'folded, not carried');
    r = did2.convert.roundtrip.check(v1{1}, out.migrated);
    verifyFalse(testCase, r.carried);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, ...
        sprintf('vmspikefilteringparameters (name "%s")', v1{1}.base.name), {});
end
end

function testTheInputSampleIntervalRoundTripsExactly(testCase)
% [vmspike keeps its input sample interval] (Decided by Jess Haley,
% 2026-12-03, did-schema did_v2_go_forward_class_audit.md): v1
% `new_sampling_rate` is the parameter wikidata:Q137925352 "sampling period",
% not a resampling target, and the round trip restates it exactly: the
% writer's interval (newsi = t_raw(2)-t_raw(1), here a 10 kHz recording's,
% and one with no short decimal form) and the template's 0. None is carried.
for value = {1e-4, 0, 1/30000}
    v1 = namedFilter('vfp_si', '');
    v1.vmspikefilteringparameters.new_sampling_rate = value{1};
    v1 = jsondecode(jsonencode(v1));
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine);
    verifyEmpty(testCase, out.passthrough, 'folded, not carried');
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyFalse(testCase, r.carried);
    label = sprintf('vmspikefilteringparameters (new_sampling_rate %s)', jsonencode(value{1}));
    did2.unittest.helpers.verifyRoundTrip(testCase, r, label, {});
    verifyTrue(testCase, any(strcmp(r.matched, 'vmspikefilteringparameters.new_sampling_rate')), label);
end
end

function testTheWritersMedianFilterRoundTrips(testCase)
% the only writer's settings (VH-Lab/vhlab-publishedstudies
% roy_et_al_2020/intracell_strf_binnedspikeratevm.m): the median filter with
% its MedFilterWidth in samples, then the Savitzky-Golay step
v1 = namedFilter('vfp_m', '');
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

function testTheWritersOwnSpellingsAreRead(testCase)
% Decided by Jess Haley, 2026-12-11 [writer spellings are read] (did-schema
% docs/plans/did_v2_go_forward_class_audit.md): the one writer,
% VH-Lab/vhlab-v2fr-matlab Intracell/intracell_strf_binnedspikeratevm.m,
% writes `filter_algoritm` and `rm60hz` and no `sampling_rate`:
%   struct('new_sampling_rate',..,'threshold',..,'filter_algoritm','medfilt1',
%          'filter_algorithm_parameters',..,'refract',..,'rm60hz',..)
% Such a document is no longer malformed: it converts as the template
% spellings would, and the round trip writes back the spelling v1 used.
v1 = namedFilter('vfp_w', '');
blk = v1.vmspikefilteringparameters;
blk = rmfield(blk, intersect(fieldnames(blk), {'sampling_rate', 'filter_algorithm', 'rm60Hz'}));
blk.filter_algoritm = 'medfilt1';
blk.filter_algorithm_parameters = struct('filter_algorithm_parameter_name', 'MedFilterWidth', ...
    'filter_algorithm_parameter_value', 80);
blk.rm60hz = 1;
v1.vmspikefilteringparameters = blk;
v1 = jsondecode(jsonencode(v1));
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried, 'the writer''s spellings no longer carry the document');
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'vmspikefilteringparameters (writer spellings)', {});
% the same settings under the template's spellings convert to the same steps
t = namedFilter('vfp_t', '');
t.vmspikefilteringparameters = rmfield(t.vmspikefilteringparameters, ...
    intersect(fieldnames(t.vmspikefilteringparameters), {'sampling_rate'}));
t.vmspikefilteringparameters.filter_algorithm = 'medfilt1';
t.vmspikefilteringparameters.filter_algorithm_parameters = blk.filter_algorithm_parameters;
t.vmspikefilteringparameters.rm60Hz = 1;
t = jsondecode(jsonencode(t));
outT = runRaw(t);
verifyEqual(testCase, numel(out.migrated), numel(outT.migrated), ...
    'the writer''s spellings and the template''s emit the same documents');
% a writer spelling that disagrees with its template twin is malformed
v1 = writerFilter('vfp_c', '');
v1.vmspikefilteringparameters.rm60hz = 0;
v1.vmspikefilteringparameters.rm60Hz = 1;
verifyCarried(testCase, v1, 'vmspikefilteringparameters.rm60hz');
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
v1 = namedFilter('vfp_1', '');
out = runRaw(v1);
v1.vmspikefilteringparameters.refract = 0.003;
v1.vmspikefilteringparameters.threshold = '0.031';
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyEqual(testCase, sort({r.lost.path}), {'vmspikefilteringparameters.refract', ...
    'vmspikefilteringparameters.threshold'});
end

function testAnUnplacedDocumentFailsTheRoundTrip(testCase)
v1 = namedFilter('vfp_1', '');
out = runRaw(v1);
extra = runRaw(namedFilter('vfp_2', '')).migrated;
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
