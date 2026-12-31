function tests = testRecordingModality
%TESTRECORDINGMODALITY did2.convert.recordingModality and recordingVariable, the one table.
%
%   The modality table and the variable terms moved out of
%   did2.convert.resolveEpochProbemap (localModality, recordingVariable) so
%   NDI-matlab's v2 epoch writer reads the same rows (VH-Lab/NDI-matlab#1270,
%   [ingest writes v2 directly]). These tests pin the public function to
%   the rows the pass wrote, and check the pass still calls it
%   (testResolveEpochProbemap.m testModalityRowsResolveToTheRightObservationLeaf
%   pins the pass's output on the same types).

tests = functiontests(localfunctions);
end

function testRecordingTypesGiveOneObservationEntry(testCase)
rows = {
    'n-trode',                    'voltage'
    'extracellular_electrode-4',  'voltage'
    'patch-Vm',                   'voltage'
    'patch-attached',             'voltage'
    'sharp-Vm',                   'voltage'
    'patch-I',                    'current'
    'sharp-Im',                   'current'
    'two-photon-imaging',         'intensity'
    'brightfield-imaging',        'intensity'
    'spikes',                     'time'
    'ecg',                        'voltage'
    'accelerometer',              'acceleration'
    'thermometer',                'temperature'
    };
for k = 1:size(rows, 1)
    [e, d] = did2.convert.recordingModality(rows{k, 1});
    verifyEqual(testCase, d, 'recording', rows{k, 1});
    assertNumElements(testCase, e, 1, rows{k, 1});
    verifyEqual(testCase, e.class, 'observation', rows{k, 1});
    verifyEqual(testCase, e.mixin, rows{k, 2}, rows{k, 1});
end
end

function testStimulatorAndUnresolvedTypesGiveNoEntry(testCase)
for t = {'stimulator', 'display', 'optogenetic-fiber', 'n-LED'}
    [e, d] = did2.convert.recordingModality(t{1});
    verifyEqual(testCase, d, 'stimulator', t{1});
    verifyEmpty(testCase, e, t{1});
end
for t = {'patch', 'sharp', 'event', 'lick-spout', '', 'something new'}
    [e, d] = did2.convert.recordingModality(t{1});
    verifyEqual(testCase, d, 'unresolved', t{1});
    verifyEmpty(testCase, e, t{1});
end
end

function testTypesAreComparedWithoutCaseOrEdgeBlanks(testCase)
[e, d] = did2.convert.recordingModality('  Patch-VM ');
verifyEqual(testCase, d, 'recording');
verifyEqual(testCase, e.mixin, 'voltage');
end

function testTheVariableTermsAreTheDecidedOnes(testCase)
pairs = {
    'voltage',                   'AFO:AFR_0001916'
    'current',                   'NCIT:C48434'
    'spike',                     'GO:0001508'
    'Imaging Signal Intensity',  'NCIT:C221750'
    };
for k = 1:size(pairs, 1)
    t = did2.convert.recordingVariable(pairs{k, 1});
    verifyEqual(testCase, char(t.node), pairs{k, 2}, pairs{k, 1});
end
% every entry the table gives has a variable this function names
for ty = {'n-trode', 'patch-I', 'two-photon-imaging', 'spikes'}
    e = did2.convert.recordingModality(ty{1});
    t = did2.convert.recordingVariable(e.variable);
    verifyNotEmpty(testCase, char(t.node), ty{1});
end
end

function testThePassCallsTheTable(testCase)
% resolveEpochProbemap's local helpers delegate, so the two cannot drift
src = fileread(which('did2.convert.resolveEpochProbemap'));
verifyNotEmpty(testCase, strfind(src, 'did2.convert.recordingModality(elementType)'));
verifyNotEmpty(testCase, strfind(src, 'did2.convert.recordingVariable(name)'));
verifyEmpty(testCase, regexp(src, 'function e = mkEntry\(', 'once'), ...
    'the table lives in did2.convert.recordingModality only');
end
