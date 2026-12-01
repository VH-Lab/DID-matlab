function tests = testTestFileGate
%TESTTESTFILEGATE The gate that fails a run when a test file was not loaded.
%   `did2.unittest.helpers.assertTestFilesLoaded` (VH-Lab/DID-matlab#573).
%   `TestSuite.fromPackage` and `runtests` EXCLUDE a test file that does not
%   parse, with only a warning, and a run that loaded nothing from it passes.
%
%   These tests build a throwaway package in a TEMPORARY folder, with good
%   and deliberately broken test files written at run time, and check the
%   gate against a suite MATLAB really loaded from it. No broken file is ever
%   in the tree. The last test checks that every MATLAB test-runner block in
%   .github/workflows/ calls the gate, so a new runner cannot skip it
%   quietly.
%
%   STATUS: written without MATLAB; CI is the first run.

tests = functiontests(localfunctions);
end

% ------------------------------------------------------------------------

function testBrokenFilesAreNamedAndFail(testCase)
[folder, pkg] = makePackage(testCase, true);
suite = matlab.unittest.TestSuite.fromPackage(pkg, 'IncludingSubpackages', true);
names = string({suite.Name});
% The premise: MATLAB really dropped the broken files and kept the good ones.
testCase.assertTrue(any(startsWith(names, pkg + ".goodClass/")), ...
    "premise: goodClass should load");
testCase.assertFalse(any(startsWith(names, pkg + ".brokenClass")), ...
    "premise: brokenClass should NOT load (it does not parse)");
testCase.assertTrue(any(startsWith(names, pkg + ".testGoodFcn/")), ...
    "premise: testGoodFcn should load; loaded: " + strjoin(names, ", "));
testCase.assertFalse(any(startsWith(names, pkg + ".testBrokenFcn")), ...
    "premise: testBrokenFcn should NOT load (it does not parse)");

testCase.verifyError(@() did2.unittest.helpers.assertTestFilesLoaded(suite, folder, "self-test"), ...
    'did2:unittest:testFilesNotLoaded');
msg = gateMessage(suite, folder);
for f = ["brokenClass.m", "testBrokenFcn.m", "brokenChild.m", "testBrokenSub.m"]
    testCase.verifyTrue(contains(msg, "NOT LOADED: ") && contains(msg, f), ...
        "the gate must name " + f + "; message was:" + newline + msg);
end
for f = ["goodClass.m", "testGoodFcn.m", "childGood.m", "testGoodSub.m", "helperFcn.m", ...
        "zeroTests.m", "baseCase.m", "notATest.m", "memberAbstract.m"]
    testCase.verifyFalse(contains(msg, f), ...
        "the gate must not name " + f + "; message was:" + newline + msg);
end
testCase.verifyTrue(contains(msg, "4 of 10 test file(s)"), ...
    "denominator: 10 test files (6 good, 4 broken); message was:" + newline + msg);
end

function testCleanPackagePasses(testCase)
[folder, pkg] = makePackage(testCase, false);
suite = matlab.unittest.TestSuite.fromPackage(pkg, 'IncludingSubpackages', true);
report = did2.unittest.helpers.assertTestFilesLoaded(suite, folder, "self-test clean");
testCase.verifyEmpty(report.missing);
% goodClass, testGoodFcn, childGood, testGoodSub, zeroTests, memberAbstract;
% baseCase is declared (Abstract), helperFcn and notATest are not tests.
% memberAbstract is abstract only through its members, as
% did.unittest.abstract.TestModification is: fromFile refuses it, and that is
% not an exclusion.
testCase.verifyEqual(report.n_test_files, 6);
testCase.verifyEqual(report.n_loaded, 4);
testCase.verifyEqual(sort(regexprep(report.zero_tests, '^.*[\\/]', '')), ...
    sort(["memberAbstract.m"; "zeroTests.m"]));
end

function testResultsFromRuntestsAreAccepted(testCase)
% test-fixtures.yml and test-soph-corpus.yml gate a TestResult array.
[folder, pkg] = makePackage(testCase, false);
results = run(matlab.unittest.TestSuite.fromFile(char(fullfile(folder, "testGoodFcn.m"))));
report = did2.unittest.helpers.assertTestFilesLoaded(results, ...
    fullfile(folder, "testGoodFcn.m"), "self-test results");
testCase.verifyEqual(report.n_test_files, 1);
testCase.verifyEqual(report.n_loaded, 1);
testCase.verifyTrue(contains(pkg, "gate"));
end

function testSuiteFilteredBeforeTheGateFails(testCase)
% The gate is given the suite AS LOADED. A suite filtered first holds fewer
% files than the folder, and those files load alone, so the gate fails: the
% contract is "gate, then filter", and this pins it.
[folder, pkg] = makePackage(testCase, false);
suite = matlab.unittest.TestSuite.fromPackage(pkg, 'IncludingSubpackages', true);
names = string({suite.Name});
suite = suite(~startsWith(names, pkg + ".testGoodFcn"));
testCase.verifyError(@() did2.unittest.helpers.assertTestFilesLoaded(suite, folder, "filtered"), ...
    'did2:unittest:testFilesNotLoaded');
end

function testMisnamedFunctionTestIsNamed(testCase)
% A function-based test whose name neither starts nor ends with "test" loads
% from its file but not from its package: the loader drops it without a
% word. The gate fails on it and says why.
[folder, pkg] = makePackage(testCase, false);
put(folder, "checksSomething", ["function tests = checksSomething", ...
    "tests = functiontests(localfunctions);", "end", ...
    "function testRuns(testCase)", "testCase.verifyTrue(true);", "end"]);
rehash path;
suite = matlab.unittest.TestSuite.fromPackage(pkg, 'IncludingSubpackages', true);
testCase.assertFalse(any(startsWith(string({suite.Name}), pkg + ".checksSomething")), ...
    "premise: fromPackage should not load a function test named checksSomething");
msg = gateMessage(suite, folder);
testCase.verifyTrue(contains(msg, "checksSomething.m") && contains(msg, 'start or end with "test"'), ...
    "the gate must name checksSomething.m and the naming rule; message was:" + newline + msg);
end

function testMissingRootIsAnError(testCase)
testCase.verifyError(@() did2.unittest.helpers.assertTestFilesLoaded( ...
    matlab.unittest.Test.empty, fullfile(tempdir, "no-such-folder-" + randomTag()), "x"), ...
    'did2:unittest:testFilesNotLoaded');
end

function testEveryWorkflowRunnerCallsTheGate(testCase)
root = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
wf = fullfile(root, '.github', 'workflows');
testCase.assumeTrue(isfolder(wf), "no .github/workflows next to the tests: " + wf);
d = dir(fullfile(wf, '*.yml'));
testCase.assertNotEmpty(d, "no workflow files in " + wf);
nRunners = 0;
for k = 1:numel(d)
    txt = fileread(fullfile(d(k).folder, d(k).name));
    chunks = strsplit(txt, 'uses: matlab-actions/run-command');
    for c = 2:numel(chunks)
        step = regexp(chunks{c}, '^.*?(?=\n      - |\n  [A-Za-z_-]+:|$)', 'match', 'once');
        if ~contains(step, 'TestSuite.') && ~contains(step, 'runtests(')
            continue
        end
        nRunners = nRunners + 1;
        testCase.verifyTrue(contains(step, 'did2.unittest.helpers.assertTestFilesLoaded('), ...
            sprintf('%s: a MATLAB test-runner step does not call assertTestFilesLoaded:\n%s', ...
                d(k).name, step));
    end
end
fprintf('workflow runner steps checked: %d\n', nRunners);
testCase.verifyGreaterThan(nRunners, 0, "found no MATLAB test-runner step at all");
end

% ------------------------------------------------------------------------

function msg = gateMessage(suite, folder)
msg = "";
try
    did2.unittest.helpers.assertTestFilesLoaded(suite, folder, "self-test");
catch err
    msg = string(err.message);
end
end

function t = randomTag()
% From tempname, not the RNG: a test that seeds the RNG must not make two
% packages share a name (MATLAB caches class definitions by name).
[~, t] = fileparts(tempname);
t = string(regexprep(t, '\W', '_'));
end

function [folder, pkg] = makePackage(testCase, withBroken)
tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
pkg = "gate" + randomTag();
folder = fullfile(tmp.Folder, "+" + pkg);
mkdir(folder);
mkdir(fullfile(folder, "+sub"));

okMethod = ["    methods (Test)", "        function itRuns(testCase)", ...
    "            testCase.verifyTrue(true);", "        end", "    end"];
badMethod = ["    methods (Test)", "        function itRuns(testCase)", ...
    "            x = (1 + );", "            testCase.verifyTrue(true);", "        end", "    end"];
okFcn = @(name) ["function tests = " + name, "tests = functiontests(localfunctions);", "end", ...
    "function testRuns(testCase)", "testCase.verifyTrue(true);", "end"];
badFcn = @(name) ["function tests = " + name, "tests = functiontests(localfunctions);", "end", ...
    "function testRuns(testCase)", "x = (1 + );", "testCase.verifyTrue(true);", "end"];

put(folder, "goodClass", ["classdef goodClass < matlab.unittest.TestCase", okMethod, "end"]);
put(folder, "testGoodFcn", okFcn("testGoodFcn"));
put(fullfile(folder, "+sub"), "testGoodSub", okFcn("testGoodSub"));
put(folder, "baseCase", ["classdef (Abstract) baseCase < matlab.unittest.TestCase", ...
    "    methods (Abstract)", "        v = value(testCase)", "    end", ...
    "    methods (Test)", "        function checks(testCase)", ...
    "            testCase.verifyEqual(testCase.value(), 1);", "        end", "    end", "end"]);
put(folder, "memberAbstract", ["classdef memberAbstract < matlab.unittest.TestCase", ...
    "    properties (Abstract, TestParameter)", "        p", "    end", ...
    "    methods (Abstract)", "        v = value(testCase)", "    end", ...
    "    methods (Test)", "        function checks(testCase, p)", ...
    "            testCase.verifyEqual(testCase.value(), p);", "        end", "    end", "end"]);
put(folder, "childGood", ["classdef childGood < " + pkg + ".baseCase", ...
    "    methods", "        function v = value(~)", "            v = 1;", "        end", ...
    "    end", "end"]);
put(folder, "zeroTests", ["classdef zeroTests < matlab.unittest.TestCase", "end"]);
put(folder, "helperFcn", ["function y = helperFcn(x)", ...
    "% not a test, though this comment says functiontests(localfunctions)", "y = x;", "end"]);
put(folder, "notATest", ["classdef notATest < handle", "    properties", "        a = 1", ...
    "    end", "end"]);
if withBroken
    put(folder, "brokenClass", ["classdef brokenClass < matlab.unittest.TestCase", badMethod, "end"]);
    put(folder, "testBrokenFcn", badFcn("testBrokenFcn"));
    put(fullfile(folder, "+sub"), "testBrokenSub", badFcn("testBrokenSub"));
    put(folder, "brokenChild", ["classdef brokenChild < " + pkg + ".baseCase", ...
        "    methods", "        function v = value(~)", "            v = (1 + );", "        end", ...
        "    end", "end"]);
end
% Function-based test files are named test*: fromPackage (like runtests on a
% folder) loads a function-based test only when its name starts or ends with
% "test" (CI runs 46655439438 and 46658199655 loaded none of the first heads'
% goodFcn/goodSub). testMisnamedFunctionTestIsNamed pins that case.
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(tmp.Folder));
rehash path;
end

function put(folder, name, lines)
fid = fopen(fullfile(folder, name + ".m"), 'w');
assert(fid > 0, "cannot write " + name);
fprintf(fid, '%s\n', strjoin(lines, newline));
fclose(fid);
end
