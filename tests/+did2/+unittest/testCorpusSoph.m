function tests = testCorpusSoph
%TESTCORPUSSOPH Discovery-mode end-to-end run against the Soph corpus.
%
%   The largest single-corpus discovery fixture (~446 MB compressed,
%   ~101,427 v1 documents). Too big to download on every PR, so the
%   test is **opt-in** via the DID_RUN_SOPH_TEST environment
%   variable:
%
%       export DID_RUN_SOPH_TEST=1   # also accepts 'true', case-insensitive
%
%   When the variable is unset, empty, '0', or 'false', the test
%   skips cleanly via assumeFail (no error). When set to '1' or
%   'true', it downloads Soph.zip, runs the full corpus through
%   did2.convert.v1_to_v2 with Validate=true, and writes
%   corpus-reports/Soph-summary.json.
%
%   Discovery mode: the test does not assert zero quarantine.
%
%   Run with:
%       results = runtests('did2.unittest.testCorpusSoph');

tests = functiontests(localfunctions);
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function testSophCorpusDiscoveryReport(testCase)
if ~sophTestEnabled()
    assumeFail(testCase, ...
        ['DID_RUN_SOPH_TEST not set to a truthy value; ', ...
         'skipping the ~446 MB Soph corpus discovery test. ', ...
         'Set DID_RUN_SOPH_TEST=1 (or true) to enable.']);
end
[~, result] = did2.unittest.helpers.runCorpusDiscovery(testCase, 'Soph', ...
    'https://ndi-programming-development.s3.us-east-1.amazonaws.com/Soph.zip', ...
    'Soph');
% [a measured alignment is stored in one direction] (Jess Haley, 2026-12-19;
% VH-Lab/DID-matlab#707). MEASURED on Soph.zip (v1 JSON, 2026-12-19): 348
% syncrule_mappings, 174 epoch pairs between vhintan and vhvis_spike2, each
% stated both ways, every reverse the exact inverse of its forward (174 of
% 174). A shard holds whole sessions (tools/shard_corpus.py), so in every
% shard each synchronization file alignment's reverse leaves and its
% forward stays: half of them, none kept as a reverse.
rep = result.clock_alignment_fold;
nAlign = 0;
for k = 1:numel(result.migrated)
    if strcmp(result.migrated{k}.className(), 'clock_alignment')
        nAlign = nAlign + 1;
    end
end
fprintf(['  Soph measured alignments: %d synchronization file seen, %d reverse(s) ' ...
    'not migrated, %d reverse(s) kept; %d clock_alignment(s) at the end\n'], ...
    rep.clock_alignments_sync_file_seen, rep.clock_alignments_reverse_not_migrated, ...
    rep.clock_alignments_reverse_kept, nAlign);
verifyEqual(testCase, rep.clock_alignments_reverse_kept, 0, ...
    'a Soph reverse alignment was kept (no forward, or not its exact inverse)');
verifyEqual(testCase, 2 * rep.clock_alignments_reverse_not_migrated, ...
    rep.clock_alignments_sync_file_seen, 'not every Soph pair kept exactly one direction');
verifyEqual(testCase, nAlign, rep.clock_alignments_sync_file_seen ...
    - rep.clock_alignments_reverse_not_migrated, 'the forward alignments are what is left');
end

function tf = sophTestEnabled()
raw = lower(strtrim(getenv('DID_RUN_SOPH_TEST')));
tf = ismember(raw, {'1', 'true', 'yes', 'y', 'on'});
end
