function report = assertTestFilesLoaded(suite, roots, label)
%ASSERTTESTFILESLOADED Fail when a test file under ROOTS was not loaded into SUITE.
%   REPORT = ASSERTTESTFILESLOADED(SUITE, ROOTS, LABEL) lists every test file
%   under ROOTS, compares that list with the test files SUITE holds, and
%   throws `did2:unittest:testFilesNotLoaded`, naming each missing file and
%   the error MATLAB gives when it is loaded alone, if any test file is
%   missing. It prints its denominator first and unconditionally.
%
%   SUITE is the suite as LOADED, before any name filter (a
%   `matlab.unittest.Test` array, or a `matlab.unittest.TestResult` array
%   from `runtests`; anything with a `Name` property).
%   ROOTS is a string array of folders and/or `.m` files. A folder is walked
%   with its `+package` subfolders, as `TestSuite.fromPackage(...,
%   "IncludingSubpackages", true)` walks it; a file is taken as given.
%
%   ---------------------------------------------------------------------
%   WHY THIS EXISTS (VH-Lab/DID-matlab#573)
%   ---------------------------------------------------------------------
%   `TestSuite.fromPackage` (and `runtests`) EXCLUDE a test file that does
%   not parse, with only a warning, and the run passes without running it.
%   PR #572's first head (fdfe0a9, Test code run 46647993412) logged
%   `TestNestedQueryExpansion.m was excluded ... Line: 281 Column: 59 Invalid
%   use of operator` and reported success. A file that cannot be loaded is a
%   failure, not an absence.
%
%   ---------------------------------------------------------------------
%   WHAT COUNTS AS A TEST FILE
%   ---------------------------------------------------------------------
%   * a function-based test: a function file whose code calls `functiontests(`;
%   * a class-based test: a `classdef` file, not declared `(Abstract)`, whose
%     header names a superclass `matlab.unittest.TestCase` (or
%     `matlab.perftest.TestCase` / `matlab.mock.TestCase`), a superclass that
%     resolves to a TestCase subclass, or a superclass that does not resolve
%     at all (the class cannot load either way). This is read from the TEXT:
%     MATLAB can build a metaclass for a class whose method bodies do not
%     parse, so the file's own metaclass is not evidence it loads.
%   A helper function or a non-test class is not a test file.
%
%   A test file missing from SUITE is then loaded alone. If that errors, or
%   it yields tests the suite does not hold, it is a load failure. If it
%   loads and yields NO tests (an abstract base, a class with no Test
%   methods, an empty parameterization), that is listed as "loaded, 0 tests"
%   and is not a failure: nothing was excluded. A class abstract through its
%   members, which fromFile refuses as abstract, is listed the same way.

arguments
    suite
    roots string
    label (1,1) string = "suite"
end
roots = reshape(roots, 1, []);

files = strings(0, 1);
for r = roots
    if isfolder(r)
        files = [files; walkPackage(char(r))]; %#ok<AGROW>
    elseif isfile(r)
        files = [files; string(absPath(char(r)))]; %#ok<AGROW>
    else
        error('did2:unittest:testFilesNotLoaded', ...
            'test file gate (%s): root "%s" is neither a folder nor a file', label, r);
    end
end
files = unique(files);

% Fully qualified names of the test files the suite holds. A Name is
% `pkg.file/procedure`, `pkg.file[param]/procedure` or similar.
loaded = strings(0, 1);
if ~isempty(suite)
    loaded = unique(string(regexprep(string({suite.Name}), '[/\[].*$', '')))';
end

report = struct('label', label, 'n_files_scanned', numel(files), ...
    'n_test_files', 0, 'n_loaded', 0, ...
    'missing', {strings(0, 1)}, 'missing_reason', {strings(0, 1)}, ...
    'zero_tests', {strings(0, 1)});

testFiles = strings(0, 1);
for k = 1:numel(files)
    [isTest, fq] = classify(files(k));
    if ~isTest
        continue
    end
    testFiles(end+1, 1) = files(k); %#ok<AGROW>
    if any(loaded == fq)
        report.n_loaded = report.n_loaded + 1;
        continue
    end
    [failed, reason] = probe(files(k), fq);
    if failed
        report.missing(end+1, 1) = files(k);
        report.missing_reason(end+1, 1) = reason;
    else
        report.zero_tests(end+1, 1) = files(k);
    end
end
report.n_test_files = numel(testFiles);

% DENOMINATOR FIRST AND UNCONDITIONALLY.
fprintf('\n================ TEST FILE GATE: %s ================\n', label);
fprintf('  .m files scanned: %d under %s\n', numel(files), strjoin(roots, ', '));
fprintf('  test files found: %d; in the suite: %d; loaded with 0 tests: %d; NOT LOADED: %d\n', ...
    report.n_test_files, report.n_loaded, numel(report.zero_tests), numel(report.missing));
for k = 1:numel(report.zero_tests)
    fprintf('  loaded, 0 tests: %s\n', report.zero_tests(k));
end
if isempty(report.missing)
    fprintf('================ END TEST FILE GATE ================\n');
    return
end
lines = strings(0, 1);
for k = 1:numel(report.missing)
    lines(end+1, 1) = sprintf('  NOT LOADED: %s\n      %s', report.missing(k), ...
        strrep(report.missing_reason(k), newline, [newline '      '])); %#ok<AGROW>
end
msg = sprintf(['test file gate (%s): %d of %d test file(s) could not be loaded ' ...
    'as tests, so the suite would have run without them:\n%s'], ...
    label, numel(report.missing), report.n_test_files, strjoin(lines, newline));
fprintf(2, '%s\n================ END TEST FILE GATE ================\n', msg);
error('did2:unittest:testFilesNotLoaded', '%s', msg);
end

% ------------------------------------------------------------------------

function out = walkPackage(folder)
% Every .m file in FOLDER and its +package subfolders, as absolute paths.
folder = absPath(folder);
out = strings(0, 1);
d = dir(fullfile(folder, '*.m'));
for k = 1:numel(d)
    out(end+1, 1) = string(fullfile(d(k).folder, d(k).name)); %#ok<AGROW>
end
sub = dir(fullfile(folder, '+*'));
for k = 1:numel(sub)
    if sub(k).isdir
        out = [out; walkPackage(fullfile(sub(k).folder, sub(k).name))]; %#ok<AGROW>
    end
end
end

function p = absPath(p)
if ~startsWith(p, filesep) && ~(numel(p) > 1 && p(2) == ':')
    p = fullfile(pwd, p);
end
d = dir(p);
if isfolder(p)
    p = char(d(1).folder);
elseif ~isempty(d)
    p = fullfile(d(1).folder, d(1).name);
end
end

function fq = qualifiedName(file)
% `+a/+b/name.m` -> `a.b.name`.
[folder, name] = fileparts(char(file));
parts = strsplit(folder, filesep);
pkg = {};
for k = numel(parts):-1:1
    if startsWith(parts{k}, '+')
        pkg = [{parts{k}(2:end)}, pkg]; %#ok<AGROW>
    else
        break
    end
end
fq = string(strjoin([pkg, {name}], '.'));
end

function code = codeOf(file)
% The file's text with comments removed and continuations joined.
txt = fileread(char(file));
txt = regexprep(txt, '(?m)^\s*%\{.*?^\s*%\}', '');  % block comments
txt = regexprep(txt, '\.\.\.[^\n]*\n', ' ');        % continuations
txt = regexprep(txt, '%[^\n]*', '');                 % line comments
code = txt;
end

function [isTest, fq] = classify(file)
fq = qualifiedName(file);
isTest = false;
code = codeOf(file);
hdr = regexp(code, ['(?m)^\s*classdef\s*(?<attrs>\([^)]*\))?\s*(?<name>[\w.]+)' ...
    '\s*(?<supers><[^\n;]*)?'], 'names', 'once');
if isempty(hdr)
    % function file: a function-based test calls functiontests(...)
    isTest = ~isempty(regexp(code, '(?m)^\s*function\>', 'once')) && ...
        ~isempty(regexp(code, '\<functiontests\s*\(', 'once'));
    return
end
% classdef file. Decided from the TEXT of its header, never from the class's
% own metaclass: MATLAB can build a metaclass for a class whose method bodies
% do not parse (CI run 46655439438 on this gate's first head), so "it
% resolves" is not "it loads". A class declared (Abstract) is not a test; a
% class that is abstract only through abstract members is, and lands in
% "loaded, 0 tests" (fromPackage loads nothing from it, and that is not an
% exclusion).
if ~isempty(regexpi(hdr.attrs, '\<Abstract\>(?!\s*=\s*false)', 'once'))
    return
end
superText = regexprep(hdr.supers, '^<', '');
supers = strtrim(strsplit(superText, '&'));
supers = supers(~cellfun(@isempty, supers));
for s = supers
    name = s{1};
    if any(strcmp(name, {'matlab.unittest.TestCase', 'matlab.perftest.TestCase', ...
            'matlab.mock.TestCase'}))
        isTest = true;
        return
    end
    % A superclass that resolves to a TestCase subclass makes this a test; one
    % that does not resolve at all means this class cannot load either.
    smc = [];
    try
        smc = meta.class.fromName(name);
    catch
        smc = [];
    end
    if isempty(smc) || (smc <= ?matlab.unittest.TestCase)
        isTest = true;
        return
    end
end
end

function [failed, reason] = probe(file, fq)
% Load one test file alone. FAILED is true when it errors, or when it yields
% tests (which the suite then dropped). REASON is MATLAB's own message.
failed = true;
reason = "";
[~, shortName] = fileparts(char(file));
lastwarn('');
try
    t = matlab.unittest.TestSuite.fromFile(char(file));
catch err
    % A base class abstract through its members (no (Abstract) on the
    % classdef line) loads nothing from a package, and fromFile refuses it
    % ("... must not be abstract"). That is not an exclusion, when the TEXT
    % declares abstract members: a concrete class that does not parse is not
    % excused (did.unittest.abstract.TestModification, CI run 46662496789).
    if contains(err.message, 'abstract') && ~isempty(regexp(codeOf(file), ...
            '(?m)^\s*(methods|properties|events)\s*\([^)]*\<Abstract\>(?!\s*=\s*false)', 'once'))
        failed = false;
        return
    end
    reason = string(err.message);
    reason = appendParseDiagnosis(reason, file, fq);
    return
end
[warnMsg, warnId] = lastwarn;
if ~isempty(t)
    isFunctionFile = isempty(regexp(codeOf(file), '(?m)^\s*classdef\>', 'once'));
    if isFunctionFile && ~startsWith(lower(shortName), 'test') && ~endsWith(lower(shortName), 'test')
        reason = sprintf(['loads alone with %d test(s), but it is a function-based test ' ...
            'whose name does not start or end with "test", so fromPackage and runtests ' ...
            'on a folder do not load it; rename it'], numel(t));
    else
        reason = sprintf(['loads alone with %d test(s), but the suite does not hold it ' ...
            '(a name clash on the path, or the loader dropped it)'], numel(t));
    end
    return
end
% Loaded with no tests. A file that does not parse also comes back empty,
% with only a warning: the loader's own "excluded" warning is the parse error.
if ~isempty(warnMsg) && (contains(warnMsg, 'excluded') || ...
        contains(lower(warnId), 'exclu') || contains(warnMsg, [shortName '.m']))
    reason = string(warnMsg);
    return
end
reason = appendParseDiagnosis("", file, fq);
failed = strlength(reason) > 0;
end

function reason = appendParseDiagnosis(reason, file, fq)
% The parse error, from resolving the class or calling the test function.
code = codeOf(file);
msg = "";
if ~isempty(regexp(code, '(?m)^\s*classdef\>', 'once'))
    try
        mc = meta.class.fromName(char(fq));
        if isempty(mc)
            msg = "the class does not resolve (meta.class.fromName returned empty)";
        end
    catch err
        msg = string(err.message);
    end
else
    try
        feval(char(fq));
    catch err
        msg = string(err.message);
    end
end
if strlength(msg) == 0
    return
end
if strlength(reason) == 0
    reason = msg;
elseif ~contains(reason, msg)
    reason = reason + newline + msg;
end
end
