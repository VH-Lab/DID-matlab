function tests = testCorpusDab
%TESTCORPUSDAB Discovery-mode end-to-end run against the Dab corpus.
%
%   Pulls Dab.zip from the public S3 prefix (~35 MB compressed,
%   27,561 v1 documents), KEEPS ONLY THE DABROWSKA DOCUMENTS (14,644),
%   runs those through did2.convert.v1_to_v2 with Validate=true, and writes
%   a per-run summary JSON to corpus-reports/Dab-summary.json. The
%   workflow's upload-artifact step picks up the file as a CI artifact.
%
%   DAB.ZIP IS TWO DATASETS, AND THIS TEST READS ONE OF THEM. The zip also
%   holds the whole of corpus B (12,917 documents, 13 subjects, 14
%   sessions), so every DID "Dab" figure used to count B as well. Decided by
%   Jess Haley, 2026-12-10 (did-schema did_v2_go_forward_class_audit.md
%   [DID Dab test reads only Dabrowska]; tracked in VH-Lab/DID-matlab#637):
%   keep only the `dabrowska_2025` dataset session and the sessions its
%   `session_in_a_dataset` documents list -- the same positive selection as
%   NDI-matlab's TestMigrateLocalEtaDab `keepDabrowskaBodies`
%   (did2.unittest.helpers.keepDabrowskaBodies). A document's sessions are
%   its STATED membership, asked of the session index
%   (did2.database.deriveSessionMembership; tenet T21), which for a v1
%   document is its base.session_id. The filter runs before migration, so
%   every count of the run is over the kept documents. The run prints a
%   DENOMINATOR line first: documents read, kept, excluded. B stays tested
%   in its own job (testCorpusB). Figures above measured 2026-12-10 on the
%   S3 zip.
%
%   Discovery mode: the test does not assert zero quarantine.
%
%   Run with:
%       results = runtests('did2.unittest.testCorpusDab');

tests = functiontests(localfunctions);
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function testDabCorpusDiscoveryReport(testCase)
did2.unittest.helpers.runCorpusDiscovery(testCase, 'Dab', ...
    'https://ndi-programming-development.s3.us-east-1.amazonaws.com/Dab.zip', ...
    'Dab', 'BodyFilter', @did2.unittest.helpers.keepDabrowskaBodies);
end
