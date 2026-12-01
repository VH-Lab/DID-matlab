%SCRATCH Ad-hoc MATLAB probe, run by .github/workflows/matlab-scratch.yml.
%
%   PROBE: the did2.unittest suite (testCorpus* excluded) with the TermRegistry
%   check ARMED (its default), against the did-schema branch of the same name
%   (DID-matlab #568 with did-schema #430's rows). Prints the failing tests and
%   the first lines of each failure.
import matlab.unittest.TestRunner;
import matlab.unittest.TestSuite;
fprintf('TermRegistry armed: %d\n', did2.schema.cache.strictMode('TermRegistry'));
suite = TestSuite.fromPackage("did2.unittest", "IncludingSubpackages", true);
names = string({suite.Name});
suite = suite(~startsWith(names, "did2.unittest.testCorpus"));
runner = TestRunner.withNoPlugins;
results = runner.run(suite);
fprintf('\n==== SCRATCH VERDICT: %d run, %d failed, %d incomplete ====\n', ...
    numel(results), nnz([results.Failed]), nnz([results.Incomplete]));
bad = results([results.Failed]);
for k = 1:numel(bad)
    fprintf('FAILED %s\n', bad(k).Name);
end
