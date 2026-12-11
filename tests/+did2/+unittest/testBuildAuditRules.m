function tests = testBuildAuditRules
%TESTBUILDAUDITRULES did2.build checks the four rules did-schema #88 named in
%   the 2026-10-22 tenet audit (Jess Haley):
%     method_shared_and_own        interaction.json  [method shared plus own]
%     assertion_no_time_dimension  assertion.json    [rules and clock_alignment tenet]
%     datum_order_multidimensional sampled_body.json [covariate rules named] 6.3a
%     fit_metric_unit              tuning_curve.json [calculator units]
%   Each has a document that builds (positive) and one refused with
%   did2:build:ruleViolated naming the rule (negative). A schema that does not
%   declare a rule FILTERS its test (assumeFail) with a message saying so; it
%   is never silently passed.
%
%   Run with:  results = runtests('did2.unittest.testBuildAuditRules');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build audit-rule tests');
% made-up terms ('voltage', 'direction', 'gain'): the registry check is tested
% elsewhere (testBuildTermRegistry), as in testBuild
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function id = newId()
id = did.ido.unique_id();
end

function requireRule(testCase, className, ruleName)
c = did2.schema.cache.shared();
tf = false;
if c.hasClass(className)
    s = c.getClass(className);
    if isfield(s, 'rules') && ~isempty(s.rules)
        r = s.rules;
        if isstruct(r); r = num2cell(r); end
        tf = any(cellfun(@(x) strcmp(char(x.name), ruleName), r));
    end
end
if ~tf
    assumeFail(testCase, sprintf(['the loaded schema (%s) does not declare rule "%s" ' ...
        'on "%s" (did-schema #88 at 34a15e2 and later does)'], c.schemaPath, ruleName, className));
end
end

function verifyRule(testCase, fn, ruleName)
try
    fn();
    verifyFail(testCase, sprintf('no error; wanted did2:build:ruleViolated for %s', ruleName));
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated');
    verifySubstring(testCase, err.message, ruleName);
end
end

% ===================== method_shared_and_own ================================

function testInlineSettingsBesideASharedMethodBuild(testCase)
requireRule(testCase, 'interaction', 'method_shared_and_own');
sid = testCase.TestData.sid;
m = did2.build.method('whole-cell patch clamp', did2.build.parameter(reg('Threshold'), 'Value', 100), ...
    'SessionId', sid);
doc = did2.build.statement('observation', newId(), reg('voltage'), ...
    did2.build.valueCell('voltage', 0.01), 'MethodId', did2.document.idOf(m), ...
    'MethodParameters', did2.build.parameter(reg('voltage'), 'Value', -70, 'Unit', 'millivolt'), ...
    'TimeReferenceIds', {newId()}, 'SessionId', sid, 'ValueKind', 'voltage');
verifyEqual(testCase, did2.document.blockOf(doc, 'interaction').method.parameters.variable.name, 'voltage');   % the holding potential
verifyFalse(testCase, isfield(did2.document.blockOf(doc, 'interaction').method, 'term'));
% the across-document half: the shared method's variables are not repeated
did2.build.checkMethodSharedAndOwn(doc, m);
end

function testAnInlineTermBesideASharedMethodIsRefused(testCase)
requireRule(testCase, 'interaction', 'method_shared_and_own');
verifyRule(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'MethodId', newId(), ...
    'Method', 'refrigeration', 'TimeReferenceIds', {newId()}, ...
    'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage'), 'method_shared_and_own');
end

function testASharedVariableRepeatedInlineIsRefused(testCase)
requireRule(testCase, 'interaction', 'method_shared_and_own');
sid = testCase.TestData.sid;
m = did2.build.method('whole-cell patch clamp', did2.build.parameter(reg('Threshold'), 'Value', 100), ...
    'SessionId', sid);
doc = did2.build.statement('observation', newId(), reg('voltage'), ...
    did2.build.valueCell('voltage', 0.01), 'MethodId', did2.document.idOf(m), ...
    'MethodParameters', did2.build.parameter(reg('Threshold'), 'Value', 200), ...
    'TimeReferenceIds', {newId()}, 'SessionId', sid, 'ValueKind', 'voltage');
% a changed shared setting is a variant method document with parent_id
verifyRule(testCase, @() did2.build.checkMethodSharedAndOwn(doc, m), 'method_shared_and_own');
% and the statement must name that method
other = did2.build.method('blank screen', [], 'SessionId', sid);
verifyRule(testCase, @() did2.build.checkMethodSharedAndOwn(doc, other), 'method_shared_and_own');
end

% ===================== assertion_no_time_dimension ==========================

function testAnAssertionWithoutTimeBuilds(testCase)
requireRule(testCase, 'assertion', 'assertion_no_time_dimension');
doc = did2.build.statement('assertion', newId(), reg('voltage'), ...
    did2.build.valueCell('voltage', zeros(1, 3)), ...
    'Dimensions', did2.build.dimension(reg('Channel'), 3), ...
    'Covariates', did2.build.covariate(reg('Z-Coordinate'), 0, 'Unit', 'micrometer', 'Value', [10 20 30]), ...
    'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage');
verifyEqual(testCase, did2.document.blockOf(doc, 'data').dimensions.term.name, 'Channel');
end

function testAnAssertionWithATimeDimensionIsRefused(testCase)
requireRule(testCase, 'assertion', 'assertion_no_time_dimension');
sid = testCase.TestData.sid;
% by label (writers name the time axis {name: 'time'}) ...
verifyRule(testCase, @() did2.build.statement('assertion', newId(), 'voltage', ...
    did2.build.valueCell('voltage', zeros(1, 3)), ...
    'Dimensions', did2.build.dimension('time', 3), ...
    'SessionId', sid, 'ValueKind', 'voltage'), 'assertion_no_time_dimension');
% ... and by node
verifyRule(testCase, @() did2.build.statement('assertion', newId(), 'voltage', ...
    did2.build.valueCell('voltage', zeros(1, 3)), ...
    'Dimensions', did2.build.dimension(did2.build.term('om:Time', 'time'), 3), ...
    'SessionId', sid, 'ValueKind', 'voltage'), 'assertion_no_time_dimension');
end

function testAnAssertionWithATimeCovariateIsRefused(testCase)
requireRule(testCase, 'assertion', 'assertion_no_time_dimension');
verifyRule(testCase, @() did2.build.statement('assertion', newId(), 'voltage', ...
    did2.build.valueCell('voltage', zeros(1, 3)), ...
    'Dimensions', did2.build.dimension('presentation', 3), ...
    'Covariates', did2.build.covariate(did2.build.term('EMPTY:0000368', 'onset time'), 0, ...
        'Unit', 'second', 'Value', [0 1 2]), ...
    'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage'), 'assertion_no_time_dimension');
end

function testAnObservationMayHaveATimeDimension(testCase)
% the rule is the assertion's: an interaction carries its time
requireRule(testCase, 'assertion', 'assertion_no_time_dimension');
doc = did2.build.statement('observation', newId(), reg('voltage'), ...
    did2.build.valueCell('voltage', zeros(1, 3)), ...
    'Dimensions', did2.build.dimension(reg('time'), 3), 'TimeReferenceIds', {newId()}, ...
    'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage');
verifyEqual(testCase, did2.document.blockOf(doc, 'data').dimensions.term.name, 'time');
end

% ===================== datum_order_multidimensional =========================

function testDatumOrderOnAMultiDimensionalBody(testCase)
requireRule(testCase, 'sampled_body', 'datum_order_multidimensional');
sid = testCase.TestData.sid;
two = did2.build.list(did2.build.dimension(reg('time'), 2), did2.build.dimension(reg('Channel'), 2));
body = did2.build.sampledBody(newId(), two, 'DatumOrder', 'F', 'SessionId', sid);
verifyEqual(testCase, did2.document.blockOf(body, 'data').datum_order, 'F');
verifyRule(testCase, @() did2.build.sampledBody(newId(), two, 'SessionId', sid), ...
    'datum_order_multidimensional');
end

function testNoDatumOrderOnAOneDimensionalBody(testCase)
requireRule(testCase, 'sampled_body', 'datum_order_multidimensional');
sid = testCase.TestData.sid;
one = did2.build.dimension(reg('time'), 4);
body = did2.build.sampledBody(newId(), one, 'SessionId', sid);
verifyFalse(testCase, isfield(did2.document.blockOf(body, 'data'), 'datum_order') && ~isempty(did2.document.blockOf(body, 'data').datum_order));
verifyRule(testCase, @() did2.build.sampledBody(newId(), one, 'DatumOrder', 'C', 'SessionId', sid), ...
    'datum_order_multidimensional');
end

% ===================== fit_metric_unit ======================================

function testAFitMetricInTheCovariatesUnitBuilds(testCase)
requireRule(testCase, fitMetricClass(), 'fit_metric_unit');
doc = buildCurve(testCase, '');
verifyEqual(testCase, did2.unittest.helpers.tuningSummary(doc, 'model_fit').metrics.preferred_value, 90);
end

function testAFitMetricInAnotherUnitIsRefused(testCase)
requireRule(testCase, fitMetricClass(), 'fit_metric_unit');
verifyRule(testCase, @() buildCurve(testCase, 'other'), 'fit_metric_unit');
end

function cls = fitMetricClass()
% where the rule is declared: tuning_curve, or, [one real class per
% calculator] (Decided by Jess Haley, 2026-12-11), the temporal frequency
% calculator once the schema declares its own result block
cls = 'tuning_curve';
[~, inBlock] = did2.unittest.helpers.resultBlockName('temporal_frequency_tuning_calculation');
if inBlock
    cls = 'temporal_frequency_tuning_calculation';
end
end

function doc = buildCurve(testCase, which)
% a curve whose covariate is in the tuned variable's unit, fitted with the
% fit's independent variable in that unit (WHICH '') or another ('other'):
% a direction curve in degrees (radian the other) on a schema whose
% tuning_curve holds the fits; a temporal frequency curve in hertz (kilohertz
% the other) in the temporal frequency calculator's own block after
% [one real class per calculator]
[blk, inBlock] = did2.unittest.helpers.resultBlockName('temporal_frequency_tuning_calculation');
if inBlock
    cls = 'temporal_frequency_tuning_calculation';
    var = reg('Temporal Frequency'); unit = 'hertz'; other = 'kilohertz';
    target = [cls '.' blk '.model_fit'];
    model = did2.build.term('EMPTY:0000442', 'difference of Gaussians function');
    coef = {reg('added Gaussian amplitude'), 12.1};
    xs = [1 2 4 8];
else
    cls = 'tuning_curve_calculation';
    var = reg('Direction'); unit = 'degree'; other = 'radian';
    target = 'tuning_curve_calculation.tuning_curve.value.model_fit';
    model = 'von Mises';
    coef = {reg('preferred-direction response amplitude'), 12.1};
    xs = [0 90 180 270];
end
fitUnit = unit;
if strcmp(which, 'other'); fitUnit = other; end
f = did2.build.fitEntry(model, 'Coefficients', coef, ...
    'Metrics', struct('preferred_value', 90), ...
    'Fields', struct('independent_variables', struct( ...
        'variable', var, 'unit', did2.build.term('', fitUnit))), ...
    'Target', target);
v = struct('mean', [1 2 3 4]);
fields = struct();
if inBlock
    fields.(blk) = struct('model_fit', f);
else
    v.model_fit = f;
end
doc = did2.build.statement(cls, newId(), reg('neural response'), v, ...
    'Dimensions', did2.build.dimension(var, 4), ...
    'Covariates', did2.build.covariate(var, 0, 'Unit', unit, 'Value', xs), ...
    'Fields', fields, 'TimeReferenceIds', {newId()}, 'SessionId', testCase.TestData.sid);
end

% ===================== [missing integers] (O4a) =============================

function testAnIntegerSlotTakesNaNForAMissingValue(testCase)
% Jess Haley 2026-10-22 [missing integers]: an integer slot accepts NaN for a
% missing position, stored as a literal NaN; the validator accepts a whole
% number or NaN, and still refuses a fraction.
doc = did2.build.statement('observation', newId(), reg('voltage'), ...
    did2.build.valueCell('voltage', 0.01), ...
    'MethodParameters', did2.build.parameter(reg('filter order'), 'Count', NaN), ...
    'TimeReferenceIds', {newId()}, 'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage');
verifyTrue(testCase, isnan(did2.document.blockOf(doc, 'interaction').method.parameters.count));
did2.schema.cache.shared().validateDocument(doc);
verifyError(testCase, @() did2.build.statement('observation', newId(), reg('voltage'), ...
    did2.build.valueCell('voltage', 0.01), ...
    'MethodParameters', did2.build.parameter(reg('filter order'), 'Count', 1.5), ...
    'TimeReferenceIds', {newId()}, 'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage'), ...
    'did2:build:typeMismatch');
end

% ===================== [logical entries] (F2a) ==============================

function testConditionsAndParametersTakeALogical(testCase)
% Jess Haley 2026-10-22 [logical entries]: the `logical` form on conditions
% and method parameters
c = did2.build.condition(reg('control condition'), 'Logical', true);
verifyEqual(testCase, c.logical, true);
p = did2.build.parameter(reg('band-stop filter'), 'Logical', false);
verifyEqual(testCase, p.logical, false);
doc = did2.build.statement('observation', newId(), reg('voltage'), ...
    did2.build.valueCell('voltage', 0.01), 'Conditions', c, ...
    'MethodParameters', p, 'TimeReferenceIds', {newId()}, ...
    'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage');
verifyEqual(testCase, did2.document.blockOf(doc, 'statement').conditions.logical, true);
verifyEqual(testCase, did2.document.blockOf(doc, 'interaction').method.parameters.logical, false);
% one value, and only one form
verifyError(testCase, @() did2.build.condition('x', 'Logical', [true false]), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.condition('x', 'Logical', true, 'Count', 1), ...
    'did2:build:ruleViolated');
end

% ===================== variable_once on a body ([audit mechanical fixes 2]) ==

function testABodysConditionsAndCovariatesShareNoVariable(testCase)
% Jess Haley 2026-10-22 [audit mechanical fixes 2]: rule variable_once covers
% a body's conditions -- a variable appears once across one body's conditions
% and its covariates
sid = testCase.TestData.sid;
dims = did2.build.dimension(reg('time'), 3);
cov = did2.build.covariate(reg('time'), 0, 'Unit', 'second', 'Value', [0 1 2]);
did2.build.sampledBody(newId(), dims, 'Covariates', cov, ...
    'Conditions', did2.build.condition(reg('Temperature'), 'Value', 20), 'SessionId', sid);
verifyRule(testCase, @() did2.build.sampledBody(newId(), dims, 'Covariates', cov, ...
    'Conditions', did2.build.condition(reg('time'), 'Value', 1), 'SessionId', sid), 'variable_once');
end

function t = reg(name)
% a registered term ({node, name}, did2.unittest.helpers.registeredTerm): a
% bound variable or a dimension's term is one, so these documents build with
% BindingConformance armed ([nested check lands before arming], did-schema
% did_v2_go_forward_class_audit.md)
t = did2.unittest.helpers.registeredTerm(name);
end
