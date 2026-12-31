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
%   did-schema#643 (Decided by Jess Haley, 2026-12-26 [the statistics a
%   pyramid level names]: the closed list of statistics governs only a
%   `redundant` body; [a decimated level names its filter]: a level whose
%   statistic is anti-aliased decimation must record its filter type, filter
%   order and cutoff).
%   did-schema#653 ([rig file kinds state their role], Jess Haley,
%   2026-12-27): a row's `required_when` {field, node} makes it required
%   only on a document whose field is that term, e.g. a rig's epoch file
%   format assertion (`variable` EMPTY:0000548) gives its epoch file role
%   (EMPTY:0000600). The key's name and shape are the builder's.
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
c = [cond(statistic(), 'term', decimation()), cond(filterType(), 'term', lowPass()), ...
    otherFilters('filter type')];
[f, l] = did2.schema.conditionBindingProblems(c, bodyChain(), registry());
verifyEmpty(testCase, f);
verifyNumElements(testCase, l, 1);
verifySubstring(testCase, l{1}, 'not one of the 2 admitted value(s) of "filter type"');
end

function testAFilterTypeIsMatchedByNodeIgnoringPrefixCase(testCase)
c = [cond(statistic(), 'term', decimation()), ...
    cond(term('empty:0000596', 'filter type'), 'term', term('Wikidata:Q1018162', 'Butterworth filter')), ...
    otherFilters('filter type')];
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
base = [cond(statistic(), 'term', decimation()), otherFilters('filter order')];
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
base = [cond(statistic(), 'term', decimation()), otherFilters('Filter Cutoff Frequency')];
old = struct('variable', cutoff(), 'quantity', struct('value', 250, 'source_value', '250'));
[f, ~] = did2.schema.conditionBindingProblems([num2cell(base), {old}], bodyChain(), registry());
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
c = [cond(term('', 'Statistic'), 'term', decimation()), cond(term('', 'filter order'), 'numeric', 8), ...
    otherFilters('filter order')];
[f, ~, n] = did2.schema.conditionBindingProblems(c, bodyChain(), registry());
verifyEqual(testCase, n, 4);
verifyNumElements(testCase, f, 1);
verifySubstring(testCase, f{1}, 'its binding takes a count');
end

% ----- did-schema#643: a closed list on reduced levels; a required filter ---

function testAStatisticOutsideTheListIsAListProblemOnALevel(testCase)
% [the statistics a pyramid level names] (c): the list governs a redundant body
c = cond(statistic(), 'term', regressionCoefficient());
[f, l, n] = did2.schema.conditionBindingProblems(c, bodyChain(), registry(), ...
    struct('redundant', true));
verifyEqual(testCase, n, 1);
verifyEmpty(testCase, f);
verifyNumElements(testCase, l, 1);
verifySubstring(testCase, l{1}, 'not one of the 3 admitted value(s) of "statistic"');
end

function testMedianIsALevelStatistic(testCase)
% [the statistics a pyramid level names] (a)
[f, l] = did2.schema.conditionBindingProblems(cond(statistic(), 'term', median_()), ...
    bodyChain(), registry(), struct('redundant', true));
verifyEmpty(testCase, f);
verifyEmpty(testCase, l);
end

function testTheStatisticListDoesNotGovernAFullBody(testCase)
% a body that is not redundant, or a call that gives no document: the
% statistic's value form is still checked, its list is not
c = cond(statistic(), 'term', regressionCoefficient());
for doc = {struct('redundant', false), struct('format', 'x'), []}
    if isempty(doc{1})
        [f, l, n] = did2.schema.conditionBindingProblems(c, bodyChain(), registry());
    else
        [f, l, n] = did2.schema.conditionBindingProblems(c, bodyChain(), registry(), doc{1});
    end
    verifyEqual(testCase, n, 1);
    verifyEmpty(testCase, f);
    verifyEmpty(testCase, l);
end
[f, ~] = did2.schema.conditionBindingProblems(cond(statistic(), 'text', 'mean'), ...
    bodyChain(), registry(), struct('redundant', false));
verifyNumElements(testCase, f, 1);
verifySubstring(testCase, f{1}, 'its binding takes a term');
end

function testADecimatedLevelMustNameItsFilter(testCase)
% [a decimated level names its filter]: each missing filter condition is a
% form problem
[f, l, n] = did2.schema.conditionBindingProblems(cond(statistic(), 'term', decimation()), ...
    bodyChain(), registry(), struct('redundant', true));
verifyEqual(testCase, n, 1);
verifyEmpty(testCase, l);
verifyNumElements(testCase, f, 3);
for name = {'filter type', 'filter order', 'Filter Cutoff Frequency'}
    verifyTrue(testCase, any(contains(f, sprintf('so they must also give a "%s" condition', name{1}))), ...
        name{1});
end
verifySubstring(testCase, f{1}, 'the conditions hold a "statistic" condition of anti-aliased decimation');
c = [cond(statistic(), 'term', decimation()), otherFilters('filter order')];
[f, ~] = did2.schema.conditionBindingProblems(c, bodyChain(), registry());
verifyNumElements(testCase, f, 1);
verifySubstring(testCase, f{1}, 'must also give a "filter order" condition');
end

function testAnotherReductionNeedsNoFilter(testCase)
[f, l] = did2.schema.conditionBindingProblems(cond(statistic(), 'term', mean_()), ...
    bodyChain(), registry(), struct('redundant', true));
verifyEmpty(testCase, f);
verifyEmpty(testCase, l);
[f, ~, n] = did2.schema.conditionBindingProblems(cond(statistic(), 'term', decimation()), ...
    {'statement', 'interaction', 'calculation'}, registry());
verifyEmpty(testCase, f, 'a required row governs only its classes');
verifyEqual(testCase, n, 0);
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
% did-schema#643's keys: a values_when with no values or not {field,
% equals}; a required that is not one logical or has no requires_condition
full = [cond(statistic(), 'term', decimation()), cond(filterType(), 'term', butterworth()), ...
    cond(filterOrder(), 'count', 8), cond(cutoff(), 'numeric', 250)];
bad = {};
reg = registry();
reg.condition_bindings{3}.values_when = struct('field', 'redundant', 'equals', true);
bad{end+1} = reg;
reg = registry();
reg.condition_bindings{1}.values_when = struct('equals', true);
bad{end+1} = reg;
reg = registry();
reg.condition_bindings{3}.required = 'yes';
bad{end+1} = reg;
reg = registry();
reg.condition_bindings{3} = rmfield(reg.condition_bindings{3}, 'requires_condition');
bad{end+1} = reg;
for k = 1:numel(bad)
    verifyError(testCase, @() did2.schema.conditionBindingProblems(full, bodyChain(), bad{k}, ...
        struct('redundant', true)), 'did2:schema:badConditionBinding', sprintf('bad row %d', k));
end
end

% ----- did-schema#653: required only where the document's variable is X ----

function testAFormatAssertionWithoutItsRoleIsAProblem(testCase)
for c = {{pattern()}, {}}
    [f, l, n] = did2.schema.conditionBindingProblems(c{1}, assertionChain(), registry(), ...
        struct('variable', fileFormat()));
    verifyEqual(testCase, n, 0, 'the pattern has no row; a missing condition is not governed');
    verifyEmpty(testCase, l);
    verifyNumElements(testCase, f, 1);
    verifySubstring(testCase, f{1}, 'the document''s `variable` is EMPTY:0000548');
    verifySubstring(testCase, f{1}, 'so they must also give a "epoch file role" condition');
end
end

function testAFormatAssertionWithItsRolePasses(testCase)
c = {pattern(), cond(role(), 'term', recordedSignals())};
[f, l, n] = did2.schema.conditionBindingProblems(c, assertionChain(), registry(), ...
    struct('variable', fileFormat()));
verifyEmpty(testCase, f);
verifyEmpty(testCase, l);
verifyEqual(testCase, n, 1);
end

function testTheFormatIsMatchedByNode(testCase)
% by did2.schema.curieKey, as a variable is; a bare node is a term too
for v = {term('empty:0000548', 'Epoch File Format'), 'EMPTY:0000548', {fileFormat()}}
    [f, ~] = did2.schema.conditionBindingProblems({pattern()}, assertionChain(), registry(), ...
        struct('variable', v{1}));
    verifyNumElements(testCase, f, 1, 'the role is required');
end
end

function testAnotherVariableNeedsNoRole(testCase)
for doc = {struct('variable', term('EMPTY:0000354', 'material type')), ...
        struct('variable', term('', 'epoch file format')), struct('format', 'x'), []}
    if isempty(doc{1})
        [f, l] = did2.schema.conditionBindingProblems({pattern()}, assertionChain(), registry());
    else
        [f, l] = did2.schema.conditionBindingProblems({pattern()}, assertionChain(), registry(), doc{1});
    end
    verifyEmpty(testCase, f);
    verifyEmpty(testCase, l);
end
% a role given on another assertion is still checked against its list
[~, l] = did2.schema.conditionBindingProblems({cond(role(), 'term', butterworth())}, ...
    assertionChain(), registry(), struct('variable', term('EMPTY:0000354', 'material type')));
verifyNumElements(testCase, l, 1);
end

function testRequiredWhenAndRequiresConditionMustBothHold(testCase)
% a row with both keys is required only where both hold
reg = registry();
reg.condition_bindings{5}.requires_condition = struct('variable', ...
    term('EDAM:data_1352', 'Regular expression'));
doc = struct('variable', fileFormat());
[f, ~] = did2.schema.conditionBindingProblems({pattern()}, assertionChain(), reg, doc);
verifyNumElements(testCase, f, 1);
verifySubstring(testCase, f{1}, 'the conditions hold a "Regular expression" condition and the document''s `variable` is EMPTY:0000548');
[f, ~] = did2.schema.conditionBindingProblems({}, assertionChain(), reg, doc);
verifyEmpty(testCase, f, 'no pattern: the requires_condition does not hold');
[f, ~] = did2.schema.conditionBindingProblems({pattern()}, assertionChain(), reg, ...
    struct('variable', term('EMPTY:0000354', 'material type')));
verifyEmpty(testCase, f, 'another variable: the required_when does not hold');
end

function testARowWithoutTheKeyIsUnchanged(testCase)
% the row did-schema holds today: optional, no required_when
reg = registry();
reg.condition_bindings{5} = rmfield(reg.condition_bindings{5}, 'required_when');
reg.condition_bindings{5}.required = false;
[f, l] = did2.schema.conditionBindingProblems({pattern()}, assertionChain(), reg, ...
    struct('variable', fileFormat()));
verifyEmpty(testCase, f);
verifyEmpty(testCase, l);
reg.condition_bindings{5} = rmfield(reg.condition_bindings{5}, 'required');
[f, ~] = did2.schema.conditionBindingProblems({pattern()}, assertionChain(), reg, ...
    struct('variable', fileFormat()));
verifyEmpty(testCase, f);
end

function testARequiredWhenTheCheckerCannotReadIsAnError(testCase)
bad = {'EMPTY:0000548', struct('field', 'variable'), struct('node', 'EMPTY:0000548'), ...
    struct('field', '', 'node', 'EMPTY:0000548'), struct('field', 'variable', 'node', ''), ...
    struct('field', 'variable', 'node', 'EMPTY:0000548', 'equals', true), ...
    struct('field', {'variable', 'variable'}, 'node', 'EMPTY:0000548')};
for k = 1:numel(bad)
    reg = registry();
    reg.condition_bindings{5}.required_when = bad{k};
    verifyBadRow(testCase, reg, 'is not {field, node}', sprintf('required_when %d', k));
end
reg = registry();
reg.condition_bindings{5}.required = false;
verifyBadRow(testCase, reg, 'but is not `required` true', 'required false');
reg = registry();
reg.condition_bindings{5} = rmfield(reg.condition_bindings{5}, 'required');
verifyBadRow(testCase, reg, 'but is not `required` true', 'no required');
reg = registry();
reg.condition_bindings{5} = rmfield(reg.condition_bindings{5}, 'required_when');
verifyBadRow(testCase, reg, 'neither a requires_condition nor a required_when', 'required alone');
end

% ===================== the builder ==========================================

function testTheBuilderBuildsAFormatAssertionWithItsRole(testCase)
doc = formatAssertion(testCase, did2.build.list(builtPattern(), ...
    did2.build.condition(role(), 'Term', recordedSignals())));
verifyNotEmpty(testCase, doc);
end

function testTheBuilderRefusesAFormatAssertionWithoutItsRole(testCase)
verifyRule(testCase, @() formatAssertion(testCase, did2.build.list(builtPattern())), ...
    'condition_binding');
verifyRule(testCase, @() formatAssertion(testCase, []), 'condition_binding');
end

function testTheBuilderTakesAnotherAssertionWithoutARole(testCase)
doc = did2.build.statement('assertion', did.ido.unique_id(), ...
    did2.build.term('EMPTY:0000354', 'material type'), ...
    did2.build.term('EMPTY:0000321', 'assay plate'), 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'term');
verifyNotEmpty(testCase, doc);
end

function testDisarmedTheBuilderTakesAFormatAssertionWithoutItsRole(testCase)
did2.schema.cache.strictMode('BindingConformance', false);
doc = formatAssertion(testCase, did2.build.list(builtPattern()));
verifyNotEmpty(testCase, doc);
end


function testTheBuilderBuildsADecimatedLevel(testCase)
body = level(testCase, did2.build.list( ...
    did2.build.condition(statistic(), 'Term', decimation()), ...
    did2.build.condition(filterType(), 'Term', butterworth()), ...
    did2.build.condition(filterOrder(), 'Count', 8), builtCutoff()));
verifyNotEmpty(testCase, body);
end

function testTheBuilderRefusesAFilterTypeOutsideTheList(testCase)
verifyError(testCase, @() level(testCase, did2.build.list( ...
    did2.build.condition(statistic(), 'Term', decimation()), ...
    did2.build.condition(filterType(), 'Term', lowPass()), ...
    did2.build.condition(filterOrder(), 'Count', 8), builtCutoff())), 'did2:build:valueOutsideSet');
end

function testTheBuilderRefusesADecimatedLevelWithoutItsCutoff(testCase)
verifyRule(testCase, @() level(testCase, did2.build.list( ...
    did2.build.condition(statistic(), 'Term', decimation()), ...
    did2.build.condition(filterType(), 'Term', butterworth()), ...
    did2.build.condition(filterOrder(), 'Count', 8))), 'condition_binding');
end

function testTheBuilderRefusesAStatisticOutsideTheListOnALevel(testCase)
verifyError(testCase, @() level(testCase, ...
    did2.build.list(did2.build.condition(statistic(), 'Term', regressionCoefficient()))), 'did2:build:valueOutsideSet');
end

function testTheBuilderTakesAnyStatisticOnAFullBody(testCase)
body = level(testCase, did2.build.list(did2.build.condition(statistic(), 'Term', regressionCoefficient())), false);
verifyNotEmpty(testCase, body);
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
    did2.build.condition(filterType(), 'Term', lowPass()), ...
    did2.build.condition(filterOrder(), 'Count', 8), builtCutoff()));
verifyNotEmpty(testCase, body);
did2.schema.cache.strictMode('TermRegistry', true);
did2.schema.cache.strictMode('BindingConformance', false);
body = level(testCase, did2.build.list( ...
    did2.build.condition(statistic(), 'Term', mean_()), ...
    did2.build.condition(filterOrder(), 'Count', 8)));
verifyNotEmpty(testCase, body);
% BindingConformance disarmed: a decimated level without its filter builds
body = level(testCase, did2.build.list(did2.build.condition(statistic(), 'Term', decimation())));
verifyNotEmpty(testCase, body);
end

% ===================== helpers ==============================================

function body = level(testCase, conditions, redundant)
% a reduced pyramid level: a redundant sampled body with these conditions
% (REDUNDANT false: a full body)
if nargin < 3
    redundant = true;
end
reg = @did2.unittest.helpers.registeredTerm;
dims = did2.build.dimension(reg('time'), 3);
% the unit with its node: these tests arm the term registry, which refuses
% a name-only unit
cov = did2.build.covariate(reg('time'), 0, 'Unit', did2.build.term('om:second-Time', 'second'), ...
    'Value', [0 1 2]);
body = did2.build.sampledBody(did.ido.unique_id(), dims, 'Covariates', cov, ...
    'Conditions', conditions, 'Fields', struct('redundant', redundant), ...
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

function c = assertionChain()
c = {'base', 'statement', 'assertion', 'term'};
end

function verifyBadRow(testCase, reg, wanted, label)
try
    did2.schema.conditionBindingProblems({pattern()}, assertionChain(), reg, ...
        struct('variable', fileFormat()));
    verifyFail(testCase, sprintf('%s: no error; wanted did2:schema:badConditionBinding', label));
catch err
    verifyEqual(testCase, err.identifier, 'did2:schema:badConditionBinding', label);
    verifySubstring(testCase, err.message, wanted, label);
    verifySubstring(testCase, err.message, '"epoch file role"', label);
end
end

function doc = formatAssertion(testCase, conditions)
% a rig's epoch file format assertion (did2.convert's jRigFormatAssertion
% shape) with these conditions ([] = none)
args = {'SessionId', testCase.TestData.sid, 'ValueKind', 'term'};
if ~isempty(conditions)
    args = [args, {'Conditions', conditions}];
end
doc = did2.build.statement('assertion', did.ido.unique_id(), fileFormat(), ...
    term('EDAM:format_3997', 'MPEG-4'), args{:});
end

function c = pattern()
c = cond(term('EDAM:data_1352', 'Regular expression'), 'text', '[^/]+\.mp4');
end

function c = builtPattern()
c = did2.build.condition(term('EDAM:data_1352', 'Regular expression'), 'Text', '[^/]+\.mp4');
end

function t = fileFormat()
t = term('EMPTY:0000548', 'epoch file format');
end

function t = role()
t = term('EMPTY:0000600', 'epoch file role');
end

function t = recordedSignals()
t = term('EMPTY:0000601', 'recorded signals');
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

function t = median_()
t = term('NCIT:C28007', 'Median');
end

function t = regressionCoefficient()
% a registered term that is not a level statistic
t = term('STATO:0000565', 'regression coefficient');
end

function c = otherFilters(except)
% the decimated level's filter conditions other than EXCEPT
c = [cond(filterType(), 'term', butterworth()), cond(filterOrder(), 'count', 8), ...
    cond(cutoff(), 'numeric', 250)];
c = c(~arrayfun(@(x) strcmp(x.variable.name, except), c));
end

function c = builtCutoff()
% the unit with its node: these tests arm the term registry
c = did2.build.condition(cutoff(), 'Value', 250, 'Unit', did2.build.term('om:hertz', 'hertz'));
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
    '{"variable": {"node": "STATO:0000039", "name": "statistic"}, "class": "data_body", "value_form": "term",' ...
    ' "values": [{"node": "NCIT:C53319", "name": "Arithmetic Mean"},' ...
    '  {"node": "EMPTY:0000595", "name": "anti-aliased decimation"}, {"node": "NCIT:C28007", "name": "Median"}],' ...
    ' "values_when": {"field": "redundant", "equals": true}},' ...
    '{"variable": {"node": "EMPTY:0000596", "name": "filter type"}, "class": "data_body", "value_form": "term",' ...
    ' "values": [{"node": "wikidata:Q1018162", "name": "Butterworth filter"},' ...
    '  {"node": "EMPTY:0000387", "name": "Chebyshev type I filter"}], ' need ', "required": true},' ...
    '{"variable": {"node": "EMPTY:0000394", "name": "filter order"}, "class": ["data_body"], "value_form": "count", ' need ', "required": true},' ...
    '{"variable": {"node": "NCIT:C94895", "name": "Filter Cutoff Frequency"}, "class": "data_body", "value_form": "numeric", ' need ', "required": true},' ...
    '{"variable": {"node": "EMPTY:0000600", "name": "epoch file role"}, "class": "assertion", "value_form": "term",' ...
    ' "values": [{"node": "EMPTY:0000601", "name": "recorded signals"}, {"node": "EMPTY:0000602", "name": "probe map"}],' ...
    ' "required": true, "required_when": {"field": "variable", "node": "EMPTY:0000548"}}' ...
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
assert(isfield(check, 'condition_bindings') && numel(check.condition_bindings) == 5, ...
    'testBuildConditionBindings: the patched registry does not read back.');
end
