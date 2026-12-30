function tests = testFitCoefficientStatistics
%TESTFITCOEFFICIENTSTATISTICS A fit coefficient's `statistics`, checked as a value cell's are.
%
%   [a value carries its statistics] (Decided by Jess Haley, 2026-12-27,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md): "Fit
%   coefficients take the same `statistics`". did-schema declares
%   `coefficients.statistics` on model_fit, polynomial and the six named
%   tuning calculators' fit entries, in the shared statistics-entry shape
%   with `conditions` ([a confidence interval is two entries], Jess Haley,
%   2026-12-29: a confidence limit's level is a condition on the limit).
%   Waltham-Data-Science/did-schema#663, "DID-matlab checking fit
%   coefficients' statistics": the builder (did2.build.fitEntry) and the
%   validator (did2.schema.cache, under QuantityShape) check each
%   coefficient's statistics with did2.schema.entryStatisticsProblems, the
%   rules of did2.schema.statisticsProblems.
%
%   One coefficient (12.1 Hz) carries a standard error of the mean
%   (STATO:0000037, 0.8 Hz), a sample size (STATO:0000088, count 12) and a
%   95% confidence interval as two entries, lower and upper confidence limit
%   (STATO:0000315 / STATO:0000314), each with the condition confidence
%   level (STATO:0000561) = 0.95. Refused, in both the build and the
%   validate path: an entry with both `numeric` and `count`, one with
%   neither, one with two numbers for a one-number coefficient, and a limit
%   whose level carries two value forms.
%
%   Every test is filtered (assumeTrue) when the loaded schema's model_fit
%   does not declare `coefficients.statistics.conditions`. The term registry
%   check is off here, as in testStatisticConditions and
%   testBuildAuditRules (the registry is not what is tested); the terms are
%   written by node.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   test-builder.yml and test-code.yml are the first places this runs.
%
%   Run with:  results = runtests('did2.unittest.testFitCoefficientStatistics');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping fit coefficient statistics tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the checker ==========================================

function testTheCheckerReadsACoefficientsStatistics(testCase)
requireDeclared(testCase);
defs = coefficientDefs(testCase);
c = coefficient(validStatistics());
[p, n] = did2.schema.entryStatisticsProblems(c, defs, 'model_fit.coefficients(1)');
verifyEqual(testCase, n, 4, 'the SE, n and the two limits read');
verifyEmpty(testCase, p, strjoin(p, ' | '));
% no statistics: nothing read, nothing refused
[p, n] = did2.schema.entryStatisticsProblems(rmfield(c, 'statistics'), defs, 'c');
verifyEqual(testCase, n, 0);
verifyEmpty(testCase, p);
% a declaration with no `statistics`: not read
[p, n] = did2.schema.entryStatisticsProblems(c, {}, 'c');
verifyEqual(testCase, n, 0);
verifyEmpty(testCase, p);
bad = badCases();
fprintf('refusal cases checked: %d\n', size(bad, 1));
for k = 1:size(bad, 1)
    p = did2.schema.entryStatisticsProblems(coefficient(bad{k, 2}), defs, 'c');
    verifyNotEmpty(testCase, p, bad{k, 1});
    verifySubstring(testCase, strjoin(p, ' '), bad{k, 3}, bad{k, 1});
end
end

% ===================== the builder ==========================================

function testFitEntryWritesACoefficientsStatistics(testCase)
requireDeclared(testCase);
f = did2.build.fitEntry(model(), 'Coefficients', coefficient(validStatistics()), ...
    'Target', 'model_fit.value');
st = asCell(f.coefficients(1).statistics);
verifyEqual(testCase, numel(st), 4);
nodes = {'STATO:0000037', 'STATO:0000088', 'STATO:0000315', 'STATO:0000314'};
for k = 1:4
    verifyEqual(testCase, did2.schema.curieKey(st{k}.variable.node), ...
        did2.schema.curieKey(nodes{k}), sprintf('entry %d', k));
end
verifyEqual(testCase, st{1}.numeric, 0.8);
verifyEqual(testCase, st{1}.unit.node, 'om:hertz', 'the SE in the coefficient''s unit');
verifyEqual(testCase, double(st{2}.count), 12);
for k = 3:4
    c = asCell(st{k}.conditions);
    verifyEqual(testCase, numel(c), 1, sprintf('limit %d: one level', k));
    verifyEqual(testCase, did2.schema.curieKey(c{1}.variable.node), ...
        did2.schema.curieKey('STATO:0000561'), sprintf('limit %d: its level', k));
    verifyEqual(testCase, c{1}.numeric, 0.95, sprintf('limit %d: 95%%', k));
end
% a coefficient with no statistics builds as before
g = did2.build.fitEntry(model(), 'Coefficients', rmfield(coefficient({}), 'statistics'), ...
    'Target', 'model_fit.value');
verifyFalse(testCase, isfield(g.coefficients, 'statistics') && ~isempty(g.coefficients(1).statistics));
end

function testFitEntryRefusesBadCoefficientStatistics(testCase)
requireDeclared(testCase);
bad = badCases();
fprintf('refusal cases checked: %d\n', size(bad, 1));
for k = 1:size(bad, 1)
    err = [];
    try
        did2.build.fitEntry(model(), 'Coefficients', coefficient(bad{k, 2}), ...
            'Target', 'model_fit.value');
    catch err
    end
    verifyNotEmpty(testCase, err, [bad{k, 1} ': not refused']);
    if isempty(err)
        continue;
    end
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', [bad{k, 1} ': ' err.message]);
    verifySubstring(testCase, err.message, bad{k, 3}, bad{k, 1});
    verifySubstring(testCase, err.message, 'coefficients(1)', [bad{k, 1} ': names the coefficient']);
end
end

% ===================== the validator ========================================

function testTheValidatorChecksACalculatorsCoefficientStatistics(testCase)
requireDeclared(testCase);
[blk, inBlock] = did2.unittest.helpers.resultBlockName('temporal_frequency_tuning_calculation');
assumeTrue(testCase, inBlock, ...
    'the loaded schema declares no temporal_frequency_tuning block ([one real class per calculator])');
cache = did2.schema.cache.shared();
% with no coefficient statistics: builds and validates, as before
plain = curve(testCase, blk, {});
cache.validateDocument(plain);
% with them: builds (the statement builder validates) and validates
doc = curve(testCase, blk, validStatistics());
cache.validateDocument(doc);
st = asCell(doc.(blk).model_fit(1).coefficients(1).statistics);
verifyEqual(testCase, numel(st), 4);
% each bad entry, put in place of the SE, is refused by the validator
bad = badCases();
fprintf('refusal cases checked: %d\n', size(bad, 1));
for k = 1:size(bad, 1)
    d = withFirstStatistic(doc, blk, bad{k, 2}{1});
    err = [];
    try
        cache.validateDocument(d);
    catch err
    end
    verifyNotEmpty(testCase, err, [bad{k, 1} ': not refused']);
    if isempty(err)
        continue;
    end
    verifyEqual(testCase, err.identifier, 'did2:validation:quantityShape', ...
        [bad{k, 1} ': ' err.message]);
    verifySubstring(testCase, err.message, bad{k, 3}, bad{k, 1});
    verifySubstring(testCase, err.message, 'coefficients', [bad{k, 1} ': names the coefficient']);
end
% QuantityShape disarmed: not checked, as a value cell's statistics are not
prev = did2.schema.cache.strictMode('QuantityShape', false);
restore = onCleanup(@() did2.schema.cache.strictMode('QuantityShape', prev));
cache.validateDocument(withFirstStatistic(doc, blk, bad{1, 2}{1}));
clear restore
end

% ===================== helpers ==============================================

function requireDeclared(testCase)
assumeTrue(testCase, did2.unittest.helpers.schemaDeclares('model_fit', ...
    {'value', 'coefficients', 'statistics', 'conditions', 'variable'}), ...
    'the loaded model_fit declares no coefficients.statistics.conditions (did-schema #701, #703)');
end

function defs = coefficientDefs(testCase)
d = did2.build.declaredField('model_fit', 'value.coefficients');
assertTrue(testCase, d.declared && any(strcmp(d.names, 'statistics')), ...
    'model_fit.value.coefficients declares no statistics');
defs = d.fields;
end

function bad = badCases()
% {label, statistics (a cell of entries), a substring of the refusal}
both = se();
both.count = 3;
neither = struct('variable', {term('STATO:0000037', 'standard error of the mean')});
twoNumbers = did2.build.statistic(term('STATO:0000037', 'standard error of the mean'), ...
    'Numeric', [0.8 0.9], 'Unit', hz());
twoForms = level(0.95);
twoForms.text = '95%';
badLimit = limit('STATO:0000315', 'lower confidence limit', 10.5);
badLimit.conditions = twoForms;
bad = { ...
    'both numeric and count', {both}, 'exactly one value form'; ...
    'neither numeric nor count', {neither}, 'no value'; ...
    'two numbers for one coefficient', {twoNumbers}, 'one number per position'; ...
    'a level with two value forms', {badLimit}, 'value forms'};
end

function s = validStatistics()
s = {se(), ...
    did2.build.statistic(term('STATO:0000088', 'sample size'), 'Count', 12), ...
    limit('STATO:0000315', 'lower confidence limit', 10.5), ...
    limit('STATO:0000314', 'upper confidence limit', 13.7)};
end

function e = se()
e = did2.build.statistic(term('STATO:0000037', 'standard error of the mean'), ...
    'Numeric', 0.8, 'Unit', hz());
end

function e = limit(node, name, x)
e = did2.build.statistic(term(node, name), 'Numeric', x, 'Unit', hz(), ...
    'Conditions', level(0.95));
end

function c = level(x)
% the interval's level, a unitless number (0.95 for 95%)
c = did2.build.condition(term('STATO:0000561', 'confidence level'), 'Value', x);
end

function c = coefficient(stats)
% one coefficient, 12.1 Hz, carrying STATS (a cell of statistics entries)
c = struct('variable', {did2.unittest.helpers.registeredTerm('added Gaussian amplitude')}, ...
    'numeric', 12.1, 'unit', {hz()}, 'statistics', {stats});
end

function m = model()
m = did2.build.term('EMPTY:0000442', 'difference of Gaussians function');
end

function doc = curve(testCase, blk, stats)
% a temporal frequency tuning calculation whose one fit's one coefficient
% carries STATS ({} for none), built (and validated) by did2.build.statement
cls = 'temporal_frequency_tuning_calculation';
c = coefficient(stats);
if isempty(stats)
    c = rmfield(c, 'statistics');
end
var = did2.unittest.helpers.registeredTerm('Temporal Frequency');
f = did2.build.fitEntry(model(), 'Coefficients', c, ...
    'Fields', struct('independent_variables', struct( ...
        'variable', var, 'unit', did2.build.term('', 'hertz'))), ...
    'Target', [cls '.' blk '.model_fit']);
fields = struct();
fields.(blk) = struct('model_fit', f);
doc = did2.build.statement(cls, did.ido.unique_id(), ...
    did2.unittest.helpers.registeredTerm('neural response'), struct('mean', [1 2 3 4]), ...
    'Dimensions', did2.build.dimension(var, 4), ...
    'Covariates', did2.build.covariate(var, 0, 'Unit', 'hertz', 'Value', [1 2 4 8]), ...
    'Fields', fields, 'TimeReferenceIds', {did.ido.unique_id()}, ...
    'SessionId', testCase.TestData.sid);
if isa(doc, 'did2.document')
    doc = doc.documentProperties;
end
assertTrue(testCase, isfield(doc, blk), ...
    sprintf('the built document has no top-level "%s" (a flat document)', blk));
end

function d = withFirstStatistic(d, blk, e)
% D with its fit's first coefficient's first statistics entry replaced by E
st = asCell(d.(blk).model_fit(1).coefficients(1).statistics);
st{1} = e;
d.(blk).model_fit(1).coefficients(1).statistics = st;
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

function t = hz()
t = term('om:hertz', 'hertz');
end

function c = asCell(x)
if iscell(x)
    c = reshape(x, 1, []);
else
    c = num2cell(reshape(x, 1, []));
end
end
