function tests = testMigrationReportOneRun
%TESTMIGRATIONREPORTONERUN A corpus run holds ONE migration report across all its calls.
%
%   VH-Lab/DID-matlab#600. Decided by Jess Haley, 2026-11-01 (did-schema
%   did_v2_go_forward_class_audit.md) [gap accepted when the report lists it]:
%   a migrated document may lack a required field only when its run's
%   migration report lists the gap, and the validator reads the gaps of the
%   report HELD (did2.schema.reportedGaps). A run writer
%   (did2.convert.fromV1Database, NDI's ndi.migrate.local) begins the run, so
%   every later did2.convert call adds to it. A standalone v1_to_v2 call
%   (migrationReport 'call') begins a run of its own, and the next standalone
%   call replaces it.
%
%   The corpus drivers (runCorpusDiscovery, testCorpusPRED) called v1_to_v2 and
%   then post-passes that call v1_to_v2 again, without beginning a run. The
%   main call's gaps were forgotten, and the 21 neuron_extracellular waveform
%   calculations of corpus 20211116 (gap 'voltage.value.volts') failed
%   validateDocument afterwards with did2:validation:quantityShape (1,490 such
%   documents in Soph). These tests pin the report's contract the drivers now
%   rely on, and that both drivers begin (and end) one run before migrating.

tests = functiontests(localfunctions);
end

function teardown(~)
did2.convert.migrationReport('end');
end

function testTwoStandaloneCallsAreTwoRuns(testCase)
% the hazard: with no run writer, the second call's run forgets the first's gaps
did2.convert.migrationReport('end');
standaloneCallListingAGap('doc_600');
standaloneCallListingAGap('');
verifyEmpty(testCase, did2.convert.migrationReport('gaps', 'doc_600'), ...
    'two standalone calls are two runs (migrationReport ''call'')');
end

function testABegunRunKeepsTheGapsOfEveryCall(testCase)
% the fix: a run begun before the calls holds the gaps of all of them
did2.convert.migrationReport('begin');
standaloneCallListingAGap('doc_600');
standaloneCallListingAGap('');
g = did2.convert.migrationReport('gaps', 'doc_600');
verifyNumElements(testCase, g, 1, ...
    'a later call inside a begun run must not drop the first call''s gap');
verifyEqual(testCase, g(1).field, 'voltage.value.volts');
end

function testTheCorpusDriversBeginOneRunBeforeMigrating(testCase)
here = fileparts(mfilename('fullpath'));
files = { fullfile(here, '+helpers', 'runCorpusDiscovery.m'), ...
          fullfile(here, 'testCorpusPRED.m') };
for k = 1:numel(files)
    txt = fileread(files{k});
    b = strfind(txt, 'did2.convert.migrationReport(''begin'')');
    e = strfind(txt, 'onCleanup(@() did2.convert.migrationReport(''end''))');
    v = regexp(txt, '(?m)^\s*result = did2\.convert\.v1_to_v2\(', 'once');
    verifyNotEmpty(testCase, v, sprintf('%s: no v1_to_v2 call found', files{k}));
    verifyNotEmpty(testCase, b, sprintf('%s begins no migration report run', files{k}));
    verifyNotEmpty(testCase, e, sprintf('%s does not end its run on exit', files{k}));
    if ~isempty(b) && ~isempty(v)
        verifyLessThan(testCase, b(1), v, sprintf( ...
            '%s must begin the run before its first v1_to_v2 call', files{k}));
    end
end
end

function standaloneCallListingAGap(docId)
% what did2.convert.v1_to_v2 does with the report: 'call' on entry, a
% migrator listing a gap, and the call closed on return
closeCall = did2.convert.migrationReport('call'); %#ok<NASGU>
if ~isempty(docId)
    did2.convert.migrationReport('gap', docId, 'calculation', ...
        'voltage.value.volts', 'unit not stated');
end
end
