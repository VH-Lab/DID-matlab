function tests = testStatisticConditions
%TESTSTATISTICCONDITIONS A statistics entry's `conditions`: a confidence limit's level.
%
%   Decided by Jess Haley, 2026-12-29 [a confidence interval is two entries]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md): a confidence
%   interval is two statistics entries, lower confidence limit
%   (STATO:0000315) and upper confidence limit (STATO:0000314), and the
%   interval's level (95%, ...) is a condition on each limit.
%   VH-Lab/DID-matlab#770 builds the DID side first: did2.build.statistic
%   takes 'Conditions' (the shared condition-entry shape of T6, built with
%   did2.build.condition), and did2.schema.statisticsProblems checks them,
%   reading the declaration, so it works before and after did-schema
%   declares `conditions` on the shared statistics entry.
%
%   Both states run in every CI run, whatever did-schema `main` holds: each
%   test makes its copy of the loaded schema with
%   did2.unittest.helpers.statisticsConditionsSchema, declared (every shared
%   statistics entry declares `conditions`, a copy of the statement's own
%   declaration) or undeclared (none does).
%
%   The level's variable is confidence level (STATO:0000561, checked on OLS
%   2026-12-30), 0.95 as a unitless number. The term registry does not hold
%   it yet (did-schema registers it with its side), so, as
%   testValueStatistics does, the registry check is off here; the terms
%   are written by node.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   test-builder.yml and test-code.yml are the first places this runs.
%
%   Run with:  results = runtests('did2.unittest.testStatisticConditions');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping statistic conditions tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the entry ============================================

function testTheStatisticCarriesItsConditions(testCase)
% did2.build.statistic writes 'Conditions' as the entry's `conditions`, a
% 1xN list; it reads no schema (valueCell checks it)
lo = lowerLimit();
verifyTrue(testCase, isfield(lo, 'conditions'));
verifyEqual(testCase, numel(lo.conditions), 1);
verifyEqual(testCase, did2.schema.curieKey(lo.conditions(1).variable.node), ...
    did2.schema.curieKey('STATO:0000561'));
two = did2.build.statistic(term('STATO:0000315', 'lower confidence limit'), ...
    'Numeric', 0.010, 'Unit', volt_(), 'Conditions', {level(0.95), ...
    did2.build.condition(term('STATO:0000088', 'sample size'), 'Count', 12)});
verifyEqual(testCase, numel(two.conditions), 2);
none = did2.build.statistic(term('STATO:0000315', 'lower confidence limit'), ...
    'Numeric', 0.010, 'Unit', volt_());
verifyFalse(testCase, isfield(none, 'conditions'), 'no Conditions: no field');
verifyError(testCase, @() did2.build.statistic(term('STATO:0000315', ...
    'lower confidence limit'), 'Numeric', 0.010, 'Conditions', 0.95), ...
    'did2:build:typeMismatch');
end

% ===================== declared =============================================

function testADeclaredEntryTakesALevelOnEachLimit(testCase)
counts = did2.unittest.helpers.statisticsConditionsSchema(testCase, true);
verifyGreaterThan(testCase, counts.entries, 0);
cache = did2.schema.cache.shared();
lo = lowerLimit();
hi = upperLimit();
v = did2.build.valueCell('voltage', 0.012, 'SourceValue', 12, 'SourceUnit', mV_(), ...
    'Aggregate', mean_(), 'Statistics', {lo, hi}, 'Shape', 'new');
st = asCell(v.statistics);
verifyEqual(testCase, numel(st), 2);
nodes = {'STATO:0000315', 'STATO:0000314'};
numbers = [0.010 0.014];
for k = 1:2
    verifyEqual(testCase, did2.schema.curieKey(st{k}.variable.node), ...
        did2.schema.curieKey(nodes{k}), sprintf('limit %d', k));
    verifyEqual(testCase, st{k}.numeric, numbers(k), sprintf('limit %d', k));
    c = asCell(st{k}.conditions);
    verifyEqual(testCase, numel(c), 1, sprintf('limit %d: one level', k));
    verifyEqual(testCase, did2.schema.curieKey(c{1}.variable.node), ...
        did2.schema.curieKey('STATO:0000561'), sprintf('limit %d: its level', k));
    verifyEqual(testCase, c{1}.numeric, 0.95, sprintf('limit %d: 95%%', k));
end
doc = statementOf(testCase, v);   % builds and validates
verifyWarningFree(testCase, @() cache.validateDocument(doc));
% read back: each limit keeps its level
r = did2.read.canonical(v, 'Class', 'voltage');
verifyEqual(testCase, numel(r.statistics), 2);
verifyTrue(testCase, isfield(r.statistics{1}, 'conditions'));
verifyTrue(testCase, isfield(r.statistics{2}, 'conditions'));
% the check itself, with the declaration it reads
defs = cellDefs(cache);
[p, n] = did2.schema.statisticsProblems(v, 1, 'voltage', {}, defs);
verifyEqual(testCase, n, 2, 'both limits read');
verifyEmpty(testCase, p, strjoin(p, ' | '));
end

function testADeclaredEntrysConditionsAreChecked(testCase)
did2.unittest.helpers.statisticsConditionsSchema(testCase, true);
cache = did2.schema.cache.shared();
defs = cellDefs(cache);
lvl = level(0.95);
bad = { ...
    'two value forms', setfield(lvl, 'text', '95%'); ... %#ok<SFLD>
    'two values', setfield(lvl, 'count', [1 2]); ... %#ok<SFLD>
    'no variable', rmfield(lvl, 'variable')};
% two values: drop the numeric so `count` is the one form
bad{2, 2} = rmfield(bad{2, 2}, intersect(fieldnames(bad{2, 2}), {'numeric', 'unit'}));
for k = 1:size(bad, 1)
    e = withConditions(lowerLimit(), bad{k, 2});
    p = did2.schema.statisticsProblems(struct('statistics', {{e}}), 1, 'voltage', {}, defs);
    verifyNotEmpty(testCase, p, bad{k, 1});
end
% a variable at most once among one entry's conditions
twice = withConditions(lowerLimit(), did2.build.list(lvl, lvl));
verifyNotEmpty(testCase, did2.schema.statisticsProblems(struct('statistics', {{twice}}), ...
    1, 'voltage', {}, defs), 'the level twice');
% the builder refuses them
verifyError(testCase, @() did2.build.valueCell('voltage', 0.012, 'Shape', 'new', ...
    'Statistics', {withConditions(lowerLimit(), bad{1, 2})}), 'did2:build:ruleViolated', ...
    'two value forms');
verifyError(testCase, @() did2.build.valueCell('voltage', 0.012, 'Shape', 'new', ...
    'Statistics', {twice}), 'did2:build:ruleViolated', 'the level twice');
% and the validator
v = did2.build.valueCell('voltage', 0.012, 'SourceValue', 12, 'SourceUnit', mV_(), ...
    'Statistics', {lowerLimit(), upperLimit()}, 'Shape', 'new');
doc = statementOf(testCase, v);
st = asCell(v.statistics);
st{1}.conditions = bad{1, 2};
v.statistics = st;
[refused, msg] = refusedByValidator(cache, withCell(doc, v));
verifyTrue(testCase, refused, 'two value forms');
verifySubstring(testCase, msg, 'value forms', 'refused by the conditions rule');
end

% ===================== undeclared ===========================================

function testAnUndeclaredEntryRefusesConditions(testCase)
counts = did2.unittest.helpers.statisticsConditionsSchema(testCase, false);
verifyGreaterThan(testCase, counts.entries, 0);
cache = did2.schema.cache.shared();
% the builder writes only what the loaded schema declares: refused, not dropped
verifyError(testCase, @() did2.build.valueCell('voltage', 0.012, 'SourceValue', 12, ...
    'SourceUnit', mV_(), 'Statistics', {lowerLimit(), upperLimit()}, 'Shape', 'new'), ...
    'did2:build:unknownField');
% the two limits without their level build as before
plainLo = rmfield(lowerLimit(), 'conditions');
plainHi = rmfield(upperLimit(), 'conditions');
v = did2.build.valueCell('voltage', 0.012, 'SourceValue', 12, 'SourceUnit', mV_(), ...
    'Statistics', {plainLo, plainHi}, 'Shape', 'new');
st = asCell(v.statistics);
verifyEqual(testCase, numel(st), 2);
verifyFalse(testCase, isfield(st{1}, 'conditions') && ~isempty(st{1}.conditions));
doc = statementOf(testCase, v);   % builds and validates
% the validator refuses an entry's undeclared `conditions`
st{1}.conditions = level(0.95);
st{2}.conditions = level(0.95);
v.statistics = st;
verifyTrue(testCase, refusedByValidator(cache, withCell(doc, v)), ...
    'an undeclared conditions field');
% statisticsProblems does not read what the declaration does not declare:
% that is left to the undeclared-field refusals above, as before
defs = cellDefs(cache);
e = withConditions(plainLo, setfield(level(0.95), 'text', '95%')); %#ok<SFLD>
verifyEmpty(testCase, did2.schema.statisticsProblems(struct('statistics', {{e}}), 1, ...
    'voltage', {}, defs));
% nor without a declaration at all (a caller that passes none)
verifyEmpty(testCase, did2.schema.statisticsProblems(struct('statistics', {{e}}), 1, ...
    'voltage'));
end

% ===================== helpers ==============================================

function e = lowerLimit()
e = did2.build.statistic(term('STATO:0000315', 'lower confidence limit'), ...
    'Numeric', 0.010, 'Unit', volt_(), 'SourceNumeric', 10, 'SourceUnit', mV_(), ...
    'Conditions', level(0.95));
end

function e = upperLimit()
e = did2.build.statistic(term('STATO:0000314', 'upper confidence limit'), ...
    'Numeric', 0.014, 'Unit', volt_(), 'SourceNumeric', 14, 'SourceUnit', mV_(), ...
    'Conditions', level(0.95));
end

function c = level(x)
% the interval's level, a unitless number (0.95 for 95%)
c = did2.build.condition(term('STATO:0000561', 'confidence level'), 'Value', x);
end

function e = withConditions(e, c)
e.conditions = c;
end

function defs = cellDefs(cache)
% voltage's cell as the loaded schema declares it
[~, def] = cache.valueCellField('voltage');
defs = def.fields;
end

function doc = statementOf(testCase, v)
doc = did2.build.statement('observation', did.ido.unique_id(), ...
    did2.unittest.helpers.registeredTerm('voltage'), v, ...
    'TimeReferenceIds', {did.ido.unique_id()}, 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'voltage');
did2.schema.cache.shared().validateDocument(doc);
end

function [tf, msg] = refusedByValidator(cache, doc)
tf = false;
msg = '';
try
    cache.validateDocument(doc);
catch err
    tf = startsWith(err.identifier, 'did2:validation:');
    msg = err.message;
end
end

function d = withCell(d, v)
% D with voltage's cell set to V (a flat document: the field named for the
% kind; nested: `voltage.value`), as testValueStatistics sets it
if isfield(d, 'base')
    d.voltage.value = v;
else
    [~, ~, name] = did2.schema.cache.shared().valueCellIn(d);
    if isempty(name); name = 'voltage'; end
    d.(name) = v;
end
end

function t = term(node, name)
% the registered term for NODE as the loaded registry spells it; NAME when
% it holds none
t = did2.build.term(node, name);
try
    ix = did2.schema.termIndex();
    key = did2.schema.curieKey(node);
    if isstruct(ix) && isfield(ix, 'present') && ix.present && isKey(ix.byNode, key)
        row = ix.byNode(key);
        t = did2.build.term(char(row.node), char(row.name));
    end
catch
end
end

function t = volt_()
t = term('om:volt', 'volt');
end

function t = mV_()
t = term('om:millivolt', 'millivolt');
end

function t = mean_()
t = term('NCIT:C53319', 'Arithmetic Mean');
end

function c = asCell(x)
if iscell(x)
    c = reshape(x, 1, []);
else
    c = num2cell(reshape(x, 1, []));
end
end
