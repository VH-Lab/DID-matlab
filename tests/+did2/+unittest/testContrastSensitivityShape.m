function tests = testContrastSensitivityShape
%TESTCONTRASTSENSITIVITYSHAPE A calculator shape Jess Haley decided on
%   2026-12-16 (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#591).
%
%   [contrast sensitivity is its calculator's shape]: the `contrast_sensitivity`
%   value kind's fields move into `contrast_sensitivity_calculation`, and the
%   kind retires. The calculation then takes `value` directly and declares
%   the cell itself, still named `contrast_sensitivity`
%   (did2.schema.cache/valueCellField: a named calculator taking `value`
%   directly names its cell for the calculator). DID-matlab follows first, so
%   each test here runs on the schema in use AND on a copy in the new shape
%   (did2.unittest.helpers.contrastSensitivityRetiredSchema), and the two
%   documents must agree on everything but the superclass list.
%
%   The other, [receptive field result declared], is tested in
%   testMigratorsJHartleyCalc.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% a migrator called directly runs as inside did2.convert.v1_to_v2, with the
% TermRegistry strict mode disarmed (as testMigratorsJHartleyCalc does)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== contrast sensitivity ================================

function testTheCellIsTheSameOnBothSchemas(testCase)
before = fold(testCase);
did2.unittest.helpers.contrastSensitivityRetiredSchema(testCase);
after = fold(testCase);
verifyTrue(testCase, isfield(before, 'contrast_sensitivity'), 'the current schema: no `contrast_sensitivity` cell');
verifyTrue(testCase, isfield(after, 'contrast_sensitivity'), 'the retired-kind schema: no `contrast_sensitivity` cell');
verifyEqual(testCase, after.contrast_sensitivity, before.contrast_sensitivity, ...
    'the cell must not change when the kind retires into the calculation');
% every other field but the class list is the same too
others = setdiff(fieldnames(before), {'document_class', 'contrast_sensitivity'});
verifyEqual(testCase, sort(setdiff(fieldnames(after), {'document_class', 'contrast_sensitivity'})), sort(others));
end

function testTheRetiredKindIsNotListed(testCase)
did2.unittest.helpers.contrastSensitivityRetiredSchema(testCase);
leaf = fold(testCase);
names = superclassNames(leaf);
verifyFalse(testCase, any(strcmp(names, 'contrast_sensitivity')), ...
    ['a document of the new shape does not list the retired kind: ' strjoin(names, ', ')]);
verifyTrue(testCase, any(strcmp(names, 'value')));
verifyTrue(testCase, any(strcmp(names, 'calculation')));
end

function testTheCellIsReadByTheCalculatorName(testCase)
did2.unittest.helpers.contrastSensitivityRetiredSchema(testCase);
leaf = fold(testCase);
[v, external, name] = did2.schema.cache.shared().valueCellIn(leaf);
verifyEqual(testCase, name, 'contrast_sensitivity');
verifyFalse(testCase, external);
verifyTrue(testCase, isstruct(v) && isfield(v, 'model_fit'), 'the cell holds the fits');
verifyEqual(testCase, did2.unittest.helpers.contrastSensitivityCellClass(), ...
    'contrast_sensitivity_calculation');
end

function testTheRoundTripReadsBothShapes(testCase)
% the inverse finds the cell on either schema, so the v1 document comes back
% the same
out1 = foldAll(testCase);
v1a = did2.convert.roundtrip.contrastsensitivity_calc(out1);
did2.unittest.helpers.contrastSensitivityRetiredSchema(testCase);
out2 = foldAll(testCase);
v1b = did2.convert.roundtrip.contrastsensitivity_calc(out2);
verifyNotEmpty(testCase, v1a);
verifyEqual(testCase, v1b, v1a, 'the v1 document rebuilt from each shape');
end

function testAnOldShapeDocumentStillReadsOnTheNewSchema(testCase)
% a document written while the calculation took the kind lists it among its
% superclasses; on the new schema its cell is read all the same
old = fold(testCase);
did2.unittest.helpers.contrastSensitivityRetiredSchema(testCase);
[v, ~, name] = did2.schema.cache.shared().valueCellIn(old);
verifyEqual(testCase, name, 'contrast_sensitivity');
verifyEqual(testCase, v, old.contrast_sensitivity);
end

function testANamedCalculatorWithoutItsCellHasNone(testCase)
% receptive_field_calculation takes `value` directly and declares no
% `receptive_field` field: its value is always in bodies, and it has no cell
[name, def] = did2.schema.cache.shared().valueCellField('receptive_field_calculation');
verifyEmpty(testCase, name);
verifyEmpty(testCase, def);
end

% ===================== helpers =============================================

function leaf = fold(testCase)
out = foldAll(testCase);
leaf = [];
for k = 1:numel(out)
    s = asStruct(out{k});
    if strcmp(char(s.document_class.class_name), 'contrast_sensitivity_calculation')
        leaf = s;
    end
end
assertNotEmpty(testCase, leaf, 'the fold wrote no contrast_sensitivity_calculation');
end

function out = foldAll(testCase)
out = did2.convert.migrators_j.contrast_sensitivity_calc(csfV1());
assertGreaterThan(testCase, numel(out), 1, 'the contrast sensitivity document was carried, not folded');
end

function body = csfV1()
% as testMigratorsJ testContrastSensitivityCalcUndefersToLeaf
body = struct();
body.document_class = struct('class_name', 'contrast_sensitivity_calc', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'calculator'}, 'class_version', {'1.0.0'; '1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'neuron_cs'), ...
                    struct('name', 'stimulus_response_scalar_id', 'value', 'resp_cs'), ...
                    struct('name', 'stimulus_presentation_id', 'value', 'pres_cs')];
body.base = struct('id', 'cs_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = struct('name', 'ndi.calc.vis.contrast_sensitivity', 'version', '1.0', ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', 'os', 'Linux', ...
    'os_version', '22.04', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
body.contrast_sensitivity_calc = struct('spatial_frequencies', [0.5 1 2 4], ...
    'sensitivity_rb', [10 20 15 5], 'empirical_c50_rb', [0.2 0.3 0.4 0.5], ...
    'parameters_rb', [12 13 14 15; 0.25 0.26 0.27 0.28], ...
    'sensitivity_rbns', [9 18 14 4], ...
    'parameters_rbns', [11 12 13 14; 0.27 0.28 0.29 0.3; 2.1 2.2 2.3 2.4; 1 1.1 1.2 1.3], ...
    'fitless_interpolated_c50', [0.21 0.31 0.41 0.51], ...
    'visual_response_p_bonferroni', [0.01 0.02 0.03 0.04], ...
    'is_modulated_response', 1, 'response_type', 'mean', ...
    'input_parameters', struct('threshold', 1));
end

function names = superclassNames(s)
sc = s.document_class.superclasses;
if iscell(sc); sc = [sc{:}]; end
names = arrayfun(@(x) char(x.class_name), sc, 'UniformOutput', false);
end

function s = asStruct(d)
if isa(d, 'did2.document')
    s = d.documentProperties;
else
    s = d;
end
end
