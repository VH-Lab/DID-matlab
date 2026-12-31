function tests = testBuildFixedUnit
%TESTBUILDFIXEDUNIT did2.build checks a calculator field's fixed unit.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md [fixed units are
%   machine-readable] (Jess Haley, 2026-12-27): "each fixed-unit field of
%   the named calculators (today only "Unit: ..." in its description) gets a
%   machine-readable unit the builder checks ... The builder check lands in
%   DID-matlab first if it is a new rule." VH-Lab/DID-matlab#744; the schema
%   half is Waltham-Data-Science/did-schema#660.
%
%   +did2/+build/private/checkRules.m checks it as rule `fixed_unit` (the
%   builder's name): a field declaration's `fixed_unit` {node, name} is the
%   unit its number is always in. A filled fixed-unit field inside a fit
%   entry is checked against that fit's independent variables, any other
%   against the curve's covariates: a stated unit of the same kind (the same
%   canonical unit through did2.convert.toCanonical) must be the fixed unit.
%
%   setupOnce copies the loaded schema set and, in the COPY only, declares
%   rule fixed_unit on temporal_frequency_tuning_calculation and gives every
%   `preferred_value` declaration of that class `fixed_unit` hertz
%   (om:hertz), unless the class file already holds a `fixed_unit` (siblings
%   first: did-schema#660 declares both after this lands; once it has, these
%   tests read did-schema's own declarations). Inserted as text: a
%   jsondecode / jsonencode round trip would change what is tested. A
%   missing anchor is an error, never a skip.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).
%
%   Run with:  results = runtests('did2.unittest.testBuildFixedUnit');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build fixed-unit rule tests');
% made-up terms, as testBuildAuditRules
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
[blk, inBlock] = did2.unittest.helpers.resultBlockName(calcClass());
assumeTrue(testCase, inBlock, sprintf(['the loaded schema does not declare %s''s own ' ...
    'result block ([one real class per calculator])'], calcClass()));
testCase.TestData.blk = blk;
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
declareFixedUnit(tmp, calcClass(), 'preferred_value', 'om:hertz', 'hertz');
declareRule(tmp, calcClass(), 'fixed_unit');
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== a fit's metric ========================================

function testAFitMetricInItsFixedUnitBuilds(testCase)
% CONTROL: the curve and the fit in hertz, the metric's fixed unit
doc = fitCurve(testCase, 'hertz', 'hertz');
verifyEqual(testCase, did2.unittest.helpers.tuningSummary(doc, 'model_fit').metrics.preferred_value, 4);
end

function testAFitReadInAnotherUnitOfTheSameKindIsRefused(testCase)
% the curve and the fit agree (kilohertz), so fit_metric_unit passes; the
% preferred value is fixed in hertz, so a number read along a kilohertz
% axis is in the wrong unit
verifyRule(testCase, @() fitCurve(testCase, 'kilohertz', 'kilohertz'));
end

% ===================== a value read off the curve, no fit =====================

function testAnInterpolatedValueInItsFixedUnitBuilds(testCase)
% CONTROL: the curve in hertz
doc = interpolatedCurve(testCase, 'hertz', 4);
verifyTrue(testCase, isstruct(doc) || isa(doc, 'did2.document'));
end

function testAnInterpolatedValueBesideAnotherUnitOfTheSameKindIsRefused(testCase)
verifyRule(testCase, @() interpolatedCurve(testCase, 'kilohertz', 4));
end

function testABlankFixedUnitFieldIsNotChecked(testCase)
% CONTROL: nothing given (NaN, a missing value), nothing to compare
doc = interpolatedCurve(testCase, 'kilohertz', NaN);
verifyTrue(testCase, isstruct(doc) || isa(doc, 'did2.document'));
end

% ===================== helpers ===============================================

function cls = calcClass()
cls = 'temporal_frequency_tuning_calculation';
end

function verifyRule(testCase, fn)
try
    fn();
    verifyFail(testCase, 'no error; wanted did2:build:ruleViolated for fixed_unit');
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', err.message);
    verifySubstring(testCase, err.message, 'fixed_unit');
end
end

function doc = fitCurve(testCase, curveUnit, fitUnit)
% a temporal frequency curve whose covariate is in CURVEUNIT, fitted with the
% fit's independent variable in FITUNIT, its preferred value 4
blk = testCase.TestData.blk;
var = reg('Temporal Frequency');
f = did2.build.fitEntry(did2.build.term('EMPTY:0000442', 'difference of Gaussians function'), ...
    'Coefficients', {reg('added Gaussian amplitude'), 12.1}, ...
    'Metrics', struct('preferred_value', 4), ...
    'Fields', struct('independent_variables', struct( ...
        'variable', var, 'unit', did2.build.term('', fitUnit))), ...
    'Target', [calcClass() '.' blk '.model_fit']);
fields = struct();
fields.(blk) = struct('model_fit', f);
doc = curve(testCase, curveUnit, fields);
end

function doc = interpolatedCurve(testCase, curveUnit, preferred)
% the same curve with no fit: one interpolated_values entry, its preferred
% value PREFERRED
blk = testCase.TestData.blk;
fields = struct();
fields.(blk) = struct('interpolated_values', struct('preferred_value', preferred));
doc = curve(testCase, curveUnit, fields);
end

function doc = curve(testCase, curveUnit, fields)
var = reg('Temporal Frequency');
doc = did2.build.statement(calcClass(), did.ido.unique_id(), reg('neural response'), ...
    struct('mean', [1 2 3 4]), ...
    'Dimensions', did2.build.dimension(var, 4), ...
    'Covariates', did2.build.covariate(var, 0, 'Unit', curveUnit, 'Value', [1 2 4 8]), ...
    'Fields', fields, 'TimeReferenceIds', {did.ido.unique_id()}, ...
    'SessionId', testCase.TestData.sid);
end

function t = reg(name)
t = did2.unittest.helpers.registeredTerm(name);
end

function declareFixedUnit(root, className, fieldName, node, name)
% give every declaration named FIELDNAME in CLASSNAME's file (in the copy at
% ROOT) `fixed_unit` {NODE, NAME}, unless the file holds a `fixed_unit`
% already (did-schema's own declarations are then tested)
file = classFile(root, className);
txt = fileread(file);
if contains(txt, '"fixed_unit"')
    return;
end
anchor = sprintf('"name": "%s",', fieldName);
if ~contains(txt, anchor)
    error('testBuildFixedUnit:anchor', '%s has no declaration %s.', file, anchor);
end
txt = strrep(txt, anchor, sprintf('%s "fixed_unit": {"node": "%s", "name": "%s"},', ...
    anchor, node, name));
writeText(file, txt);
end

function declareRule(root, className, name)
% add NAME to the `rules` of CLASSNAME's file in the schema copy at ROOT,
% unless the class declares it already (as testBuildTimeNamesFrame)
file = classFile(root, className);
txt = fileread(file);
s = jsondecode(txt);
if isfield(s, 'rules') && ~isempty(s.rules)
    items = s.rules;
    if isstruct(items); items = num2cell(items); end
    if any(cellfun(@(r) isstruct(r) && isfield(r, 'name') && strcmp(r.name, name), items))
        return;
    end
end
item = sprintf(['{"name": "%s", "fields": [], ' ...
    '"statement": "declared for testBuildFixedUnit"}'], name);
[~, e] = regexp(txt, '\n    "rules":\s*\[', 'once');
if isempty(e)
    [~, e] = regexp(txt, '^\s*\{', 'once');
    if isempty(e)
        error('testBuildFixedUnit:anchor', '%s does not start with "{".', file);
    end
    txt = [txt(1:e) newline '    "rules": [' item '],' txt(e+1:end)];
else
    rest = txt(e+1:end);
    if isempty(regexp(rest, '^\s*\]', 'once'))
        item = [item ', '];
    end
    txt = [txt(1:e) item rest];
end
writeText(file, txt);
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('testBuildFixedUnit:write', 'cannot write %s', file);
end
fwrite(fid, unicode2native(txt, 'UTF-8'));
fclose(fid);
end

function file = classFile(root, className)
% the class file anywhere in the copied set (flat, or in folders by family)
hits = dir(fullfile(root, '**', [className '.json']));
if numel(hits) ~= 1
    error('testBuildFixedUnit:anchor', ...
        'expected one %s.json under %s; found %d.', className, root, numel(hits));
end
file = fullfile(hits(1).folder, hits(1).name);
end
