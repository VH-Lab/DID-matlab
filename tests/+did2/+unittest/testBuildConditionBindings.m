function tests = testBuildConditionBindings
%TESTBUILDCONDITIONBINDINGS did2.build checks a body's conditions against
%   DID-schema's `condition_bindings`.
%
%   did-schema#628 (Decided by Jess Haley, 2026-12-22, did-schema
%   did_v2_go_forward_class_audit.md [the pyramid reduction terms]: checking
%   the value kind and closed list of a data body's conditions, filter order
%   and filter type, waits for a registry place for condition bindings and a
%   DID-matlab check; [anti-aliased decimation is a reduction]; [pyramid
%   levels are coarser versions of the signal they sit on]: a level's
%   reduction may name an anti-aliasing filter in the body's conditions, any
%   other filter makes a different signal on its own statement).
%
%   The match rule (did2.schema.conditionBindingProblems) is tested on a
%   registry written here. The builder is tested on a temporary copy of the
%   loaded schema whose binding registry carries the rows written here, so
%   the test does not depend on which rows did-schema holds.
%
%   Example:
%       results = runtests('did2.unittest.testBuildConditionBindings');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping condition binding tests');
testCase.TestData.sid = did.ido.unique_id();
cache = did2.schema.cache.shared();
testCase.TestData.loadedPath = cache.schemaPath;
testCase.TestData.patchedPath = patchedSchemaCopy(testCase, cache.schemaPath);
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function setup(testCase)
did2.schema.cache.setSchemaPath(testCase.TestData.patchedPath);
prevT = did2.schema.cache.strictMode('TermRegistry', true);
prevB = did2.schema.cache.strictMode('BindingConformance', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prevT));
testCase.addTeardown(@() did2.schema.cache.strictMode('BindingConformance', prevB));
end

function teardown(testCase)
did2.schema.cache.setSchemaPath(testCase.TestData.loadedPath);
end

% ===================== the match rule =======================================

function testNoConditionBindingsGovernNothing(testCase)
[f, l, n] = did2.schema.conditionBindingProblems( ...
    [cond(filterType(), 'term', lowPass())], {'data', 'data_body', 'sampled_body'}, struct());
verifyEmpty(testCase, f);
verifyEmpty(testCase, l);
verifyEqual(testCase, n, 0);
end

function testADecimatedLevelsFilterPasses(testCase)
c = [cond(statistic(), 'term', decimation()), cond(filterType(), 'term', butterworth()), ...
    cond(filterOrder(), 'count', 8), cond(cutoff(), 'numeric', 250)];
[f, l, n] = did2.schema.conditionBindingProblems(c, bodyChain(), registry());
verifyEmpty(testCase, f);
verifyEmpty(testCase, l);
verifyEqual(testCase, n, 4, 'every condition has a row: the denominator');
end

function testAFilterTypeOutsideTheListIsAListProblem(testCase)
c = [cond(statistic(), 'term', decimation()), cond(filterType(), 'term', lowPass())];
[f, l] = did2.schema.conditionBindingProblems(c, bodyChain(), registry());
verifyEmpty(testCase, f);
verifyNumElements(testCase, l, 1);
verifySubstring(testCase, l{1}, 'not one of the 2 admitted value(s) of "filter type"');
end

function testAFilterTypeIsMatchedByNodeIgnoringPrefixCase(testCase)
c = [cond(statistic(), 'term', decimation()), ...
    cond(term('empty:0000596', 'filter type'), 'term', term('Wikidata:Q1018162', 'Butterworth filter'))];
[f, l] = did2.schema.conditionBindingProblems(c, bodyChain(), registry());
verifyEmpty(testCase, f);
verifyEmpty(testCase, l);
end

function testAnEmptyListAdmitsNothing(testCase)
reg = registry();
reg.condition_bindings{2}.values = [];
c = [cond(statistic(), 'term', decimation()), cond(filterType(), 'term', butterworth())];
[~, l] = did2.schema.conditionBindingProblems(c, bodyChain(), reg);
verifyNumElements(testCase, l, 1);
verifySubstring(testCase, l{1}, 'closed list is empty');
end

function testAFilterOrderMustBeACount(testCase)
base = cond(statistic(), 'term', decimation());
[f, ~] = did2.schema.conditionBindingProblems([base, cond(filterOrder(), 'numeric', 8)], ...
    bodyChain(), registry());
verifyNumElements(testCase, f, 1);
verifySubstring(testCase, f{1}, 'is given as numeric; its binding takes a count');
for bad = {2.5, -1, NaN, [2 4]}
    [f, ~] = did2.schema.conditionBindingProblems([base, cond(filterOrder(), 'count', bad{1})], ...
        bodyChain(), registry());
    verifyNumElements(testCase, f, 1, sprintf('count %s', mat2str(bad{1})));
    verifySubstring(testCase, f{1}, 'one whole number >= 0');
end
end

function testACutoffIsANumberInEitherShape(testCase)
base = cond(statistic(), 'term', decimation());
old = struct('variable', cutoff(), 'quantity', struct('value', 250, 'source_value', '250'));
[f, ~] = did2.schema.conditionBindingProblems({base, old}, bodyChain(), registry());
verifyEmpty(testCase, f, 'the old shape''s quantity is a number');
[f, ~] = did2.schema.conditionBindingProblems([base, cond(cutoff(), 'text', '250 Hz')], ...
    bodyChain(), registry());
verifyNumElements(testCase, f, 1);
verifySubstring(testCase, f{1}, 'is given as text; its binding takes a numeric');
end

function testAFilterIsNamedOnlyBesideDecimation(testCase)
% [pyramid levels are coarser versions of the signal they sit on]: any filter
% other than a decimated level's anti-aliasing filter is its own statement
for c = {[cond(statistic(), 'term', mean_()), cond(filterOrder(), 'count', 8)], ...
         cond(filterOrder(), 'count', 8)}
    [f, ~] = did2.schema.conditionBindingProblems(c{1}, bodyChain(), registry());
    verifyNumElements(testCase, f, 1);
    verifySubstring(testCase, f{1}, 'may be given only beside a "statistic" condition of anti-aliased decimation');
end
end

function testAStatisticMustBeATerm(testCase)
[f, ~, n] = did2.schema.conditionBindingProblems(cond(statistic(), 'text', 'mean'), ...
    bodyChain(), registry());
verifyEqual(testCase, n, 1);
verifyNumElements(testCase, f, 1);
verifySubstring(testCase, f{1}, 'its binding takes a term');
end

function testARowGovernsOnlyItsClasses(testCase)
% a statement's conditions are not a data body's
c = cond(filterOrder(), 'numeric', 8);
[f, l, n] = did2.schema.conditionBindingProblems(c, {'statement', 'interaction', 'calculation'}, registry());
verifyEmpty(testCase, f);
verifyEmpty(testCase, l);
verifyEqual(testCase, n, 0);
end

function testANodelessVariableIsMatchedByName(testCase)
c = [cond(term('', 'Statistic'), 'term', decimation()), cond(term('', 'filter order'), 'numeric', 8)];
[f, ~, n] = did2.schema.conditionBindingProblems(c, bodyChain(), registry());
verifyEqual(testCase, n, 2);
verifyNumElements(testCase, f, 1);
end

function testARowTheCheckerCannotReadIsAnError(testCase)
reg = registry();
reg.condition_bindings{3}.value_form = 'integer';
verifyError(testCase, @() did2.schema.conditionBindingProblems( ...
    [cond(statistic(), 'term', decimation()), cond(filterOrder(), 'count', 8)], bodyChain(), reg), ...
    'did2:schema:badConditionBinding');
reg = registry();
reg.condition_bindings{3}.values = {butterworth()};
verifyError(testCase, @() did2.schema.conditionBindingProblems( ...
    [cond(statistic(), 'term', decimation()), cond(filterOrder(), 'count', 8)], bodyChain(), reg), ...
    'did2:schema:badConditionBinding');
end

% ===================== the builder ==========================================

function testTheBuilderBuildsADecimatedLevel(testCase)
body = level(testCase, did2.build.list( ...
    did2.build.condition(statistic(), 'Term', decimation()), ...
    did2.build.condition(filterType(), 'Term', butterworth()), ...
    did2.build.condition(filterOrder(), 'Count', 8)));
verifyNotEmpty(testCase, body);
end

function testTheBuilderRefusesAFilterTypeOutsideTheList(testCase)
verifyError(testCase, @() level(testCase, did2.build.list( ...
    did2.build.condition(statistic(), 'Term', decimation()), ...
    did2.build.condition(filterType(), 'Term', lowPass()))), 'did2:build:valueOutsideSet');
end

function testTheBuilderRefusesAFilterOrderThatIsNotACount(testCase)
verifyRule(testCase, @() level(testCase, did2.build.list( ...
    did2.build.condition(statistic(), 'Term', decimation()), ...
    did2.build.condition(filterOrder(), 'Value', 8))), 'condition_binding');
end

function testTheBuilderRefusesAFilterBesideAnotherReduction(testCase)
verifyRule(testCase, @() level(testCase, did2.build.list( ...
    did2.build.condition(statistic(), 'Term', mean_()), ...
    did2.build.condition(filterType(), 'Term', butterworth()))), 'condition_binding');
end

function testDisarmedTheBuilderDoesNotCheck(testCase)
% a migration disarms the term registry, and with it the closed list
did2.schema.cache.strictMode('TermRegistry', false);
body = level(testCase, did2.build.list( ...
    did2.build.condition(statistic(), 'Term', decimation()), ...
    did2.build.condition(filterType(), 'Term', lowPass())));
verifyNotEmpty(testCase, body);
did2.schema.cache.strictMode('TermRegistry', true);
did2.schema.cache.strictMode('BindingConformance', false);
body = level(testCase, did2.build.list( ...
    did2.build.condition(statistic(), 'Term', mean_()), ...
    did2.build.condition(filterOrder(), 'Count', 8)));
verifyNotEmpty(testCase, body);
end

% ===================== helpers ==============================================

function body = level(testCase, conditions)
% a reduced pyramid level: a redundant sampled body with these conditions
reg = @did2.unittest.helpers.registeredTerm;
dims = did2.build.dimension(reg('time'), 3);
% the unit with its node: these tests arm the term registry, which refuses
% a name-only unit
cov = did2.build.covariate(reg('time'), 0, 'Unit', did2.build.term('om:second-Time', 'second'), ...
    'Value', [0 1 2]);
body = did2.build.sampledBody(did.ido.unique_id(), dims, 'Covariates', cov, ...
    'Conditions', conditions, 'Fields', struct('redundant', true), ...
    'SessionId', testCase.TestData.sid);
end

function verifyRule(testCase, fn, ruleName)
try
    fn();
    verifyFail(testCase, sprintf('no error; wanted did2:build:ruleViolated for %s', ruleName));
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', err.message);
    verifySubstring(testCase, err.message, ruleName);
end
end

function c = bodyChain()
c = {'base', 'data', 'data_body', 'sampled_body'};
end

function c = cond(variable, form, value)
c = struct('variable', variable, 'term', [], 'numeric', [], 'count', [], 'text', '');
c.(form) = value;
end

function t = term(node, name)
t = struct('node', char(node), 'name', char(name));
end

function t = statistic()
t = term('STATO:0000039', 'statistic');
end

function t = decimation()
t = term('EMPTY:0000595', 'anti-aliased decimation');
end

function t = mean_()
t = term('NCIT:C53319', 'Arithmetic Mean');
end

function t = filterType()
t = term('EMPTY:0000596', 'filter type');
end

function t = filterOrder()
t = term('EMPTY:0000394', 'filter order');
end

function t = cutoff()
t = term('NCIT:C94895', 'Filter Cutoff Frequency');
end

function t = butterworth()
t = term('wikidata:Q1018162', 'Butterworth filter');
end

function t = lowPass()
t = term('wikidata:Q918242', 'low-pass filter');
end


function r = registry()
r = jsondecode(rowsJson());
end

function s = rowsJson()
% the rows the test schema copy carries, as JSON
need = ['"requires_condition": {"variable": {"node": "STATO:0000039", "name": "statistic"}, ' ...
    '"values": [{"node": "EMPTY:0000595", "name": "anti-aliased decimation"}]}'];
s = ['{"condition_bindings": [' ...
    '{"variable": {"node": "STATO:0000039", "name": "statistic"}, "class": "data_body", "value_form": "term"},' ...
    '{"variable": {"node": "EMPTY:0000596", "name": "filter type"}, "class": "data_body", "value_form": "term",' ...
    ' "values": [{"node": "wikidata:Q1018162", "name": "Butterworth filter"},' ...
    '  {"node": "EMPTY:0000387", "name": "Chebyshev type I filter"}], ' need '},' ...
    '{"variable": {"node": "EMPTY:0000394", "name": "filter order"}, "class": ["data_body"], "value_form": "count", ' need '},' ...
    '{"variable": {"node": "NCIT:C94895", "name": "Filter Cutoff Frequency"}, "class": "data_body", "value_form": "numeric", ' need '}' ...
    ']}'];
end

function p = patchedSchemaCopy(testCase, schemaPath)
% A temporary copy of the loaded schema set whose binding registry carries
% this test's `condition_bindings` rows (replacing any it had).
root = did2.schema.cache.registrySearchRoot(schemaPath);
here = dir(root);
rootAbs = here(1).folder;
here = dir(schemaPath);
schemaAbs = here(1).folder;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
dest = fullfile(tmp, 'schemas');
copyfile(rootAbs, dest);
p = [dest schemaAbs(numel(rootAbs)+1:end)];
f = did2.schema.cache.registryFileIn(p, 'binding_registry_meta.json');
assert(isfile(f), 'testBuildConditionBindings: the schema copy has no binding_registry_meta.json.');
reg = jsondecode(fileread(f));
txt = fileread(f);
if isfield(reg, 'condition_bindings')
    % drop the copy's own list: the test's rows stand in for it
    [a, b] = regexp(txt, '"condition_bindings"\s*:\s*\[', 'once');
    assert(~isempty(a), 'testBuildConditionBindings: cannot find condition_bindings.');
    depth = 1;
    k = b;
    while depth > 0
        k = k + 1;
        if txt(k) == '['; depth = depth + 1; elseif txt(k) == ']'; depth = depth - 1; end
    end
    rest = regexprep(txt(k+1:end), '^\s*,', '', 'once');
    txt = [txt(1:a-1) rest];
end
open = find(txt == '{', 1);
rows = rowsJson();
rows = rows(2:end-1);   % "condition_bindings": [...]
txt = [txt(1:open) rows ', ' txt(open+1:end)];
fid = fopen(f, 'w');
fwrite(fid, txt);
fclose(fid);
check = jsondecode(fileread(f));
assert(isfield(check, 'condition_bindings') && numel(check.condition_bindings) == 4, ...
    'testBuildConditionBindings: the patched registry does not read back.');
end
