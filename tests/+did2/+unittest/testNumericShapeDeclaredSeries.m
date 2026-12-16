function tests = testNumericShapeDeclaredSeries
%TESTNUMERICSHAPEDECLAREDSERIES did2.schema.numericShapeFields reads a series
%   the schema declares ([one shape for measured numbers], Decided by Jess
%   Haley, 2026-11-17, did-schema did_v2_numeric_shape_plan.md section 8
%   answer 4; the keyword name `series` is Proposed (not decided)).
%
%   did-schema declares `series: true` on a numeric value cell's canonical
%   field(s) and `source_numeric`. It holds where the cell is a statement's
%   own value (PARENTNAME 'value', or slots marked `kind_cell_slot`), and is
%   set false where the cell is embedded elsewhere (a dose's `mass`). A cell
%   that declares no `series` is inferred as before. The definitions here
%   are written by hand, so no schema is loaded.
%
%   Run with:  results = runtests('did2.unittest.testNumericShapeDeclaredSeries');

tests = functiontests(localfunctions);
end

function testADeclaredSeriesHoldsInTheStatementsOwnValue(testCase)
[defs, kind] = did2.schema.numericShapeFields(massCell(true), 'value');
verifyEqual(testCase, kind, 'cell');
verifyTrue(testCase, field(defs, 'grams').series);
verifyFalse(testCase, field(defs, 'grams').mustBeScalar);
verifyTrue(testCase, field(defs, 'source_numeric').series);
verifyFalse(testCase, field(defs, 'source_numeric').mustBeScalar);
end

function testADeclaredSeriesIsOneNumberWhereTheCellIsEmbedded(testCase)
defs = did2.schema.numericShapeFields(massCell(true), 'mass');
verifyFalse(testCase, field(defs, 'grams').series);
verifyTrue(testCase, field(defs, 'grams').mustBeScalar);
verifyFalse(testCase, field(defs, 'source_numeric').series);
verifyTrue(testCase, field(defs, 'source_numeric').mustBeScalar);
end

function testAKindCellSlotMarkCountsAsTheOwnValue(testCase)
d = massCell(true);
for k = 1:numel(d); d{k}.kind_cell_slot = true; end
defs = did2.schema.numericShapeFields(d, 'mass');
verifyTrue(testCase, field(defs, 'grams').series);
end

function testTheDeclarationAndTheInferenceAgree(testCase)
% the same cell, without the schema's mark, is inferred as it was
declared = did2.schema.numericShapeFields(massCell(true), 'value');
inferred = did2.schema.numericShapeFields(massCell(false), 'value');
for n = {'grams', 'source_numeric', 'approximate'}
    verifyEqual(testCase, isfield(field(declared, n{1}), 'series') && field(declared, n{1}).series, ...
        isfield(field(inferred, n{1}), 'series') && field(inferred, n{1}).series, n{1});
end
end

function testAFieldTheSchemaDoesNotMarkIsNotASeries(testCase)
% a declared cell whose schema marks only source_numeric: grams stays scalar
d = massCell(false);
d{3}.series = true;   % source_numeric
defs = did2.schema.numericShapeFields(d, 'value');
verifyFalse(testCase, isfield(field(defs, 'grams'), 'series') && field(defs, 'grams').series);
verifyTrue(testCase, field(defs, 'grams').mustBeScalar);
verifyTrue(testCase, field(defs, 'source_numeric').series);
end

% ===================== count ================================================
% [a series of counts is one block] (Decided by Jess Haley, 2026-12-16,
% did-schema did_v2_go_forward_class_audit.md; Waltham-Data-Science/did-schema#593)

function testACountCellHoldsASeriesInTheStatementsOwnValue(testCase)
[defs, kind] = did2.schema.numericShapeFields(countCell(false), 'value');
verifyEqual(testCase, kind, 'count');
verifyTrue(testCase, field(defs, 'count').series);
verifyFalse(testCase, field(defs, 'count').mustBeScalar);
verifyTrue(testCase, field(defs, 'approximate').mustBeScalar, 'one approximate for the series');
end

function testACountKindCellSlotMarkCountsAsTheOwnValue(testCase)
d = countCell(false);
for k = 1:numel(d); d{k}.kind_cell_slot = true; end
defs = did2.schema.numericShapeFields(d, 'count');
verifyTrue(testCase, field(defs, 'count').series);
end

function testACountCellEmbeddedElsewhereIsOneCount(testCase)
defs = did2.schema.numericShapeFields(countCell(true), 'count');
verifyFalse(testCase, field(defs, 'count').series);
verifyTrue(testCase, field(defs, 'count').mustBeScalar);
end

function testTheCountDeclarationAndTheInferenceAgree(testCase)
declared = did2.schema.numericShapeFields(countCell(true), 'value');
inferred = did2.schema.numericShapeFields(countCell(false), 'value');
verifyEqual(testCase, field(declared, 'count').series, field(inferred, 'count').series);
verifyEqual(testCase, field(declared, 'count').mustBeScalar, field(inferred, 'count').mustBeScalar);
end

function testAListWithMoreThanACountIsNotACountCell(testCase)
% a time reference's repeat block {count, period, gap} is not a count cell
d = {leaf('count', 'integer'), leaf('period', 'double'), leaf('gap', 'double')};
[defs, kind] = did2.schema.numericShapeFields(d, 'value');
verifyEqual(testCase, kind, '');
verifyTrue(testCase, field(defs, 'count').mustBeScalar);
end

% ===================== helpers ==============================================

function defs = countCell(withSeries)
tol = leaf('tolerance', 'structure');
tol.fields = {leaf('minus', 'double'), leaf('plus', 'double')};
defs = {leaf('count', 'integer'), leaf('approximate', 'boolean'), tol};
if withSeries
    defs{1}.series = true;
end
end

function defs = massCell(withSeries)
defs = {leaf('grams', 'double'), termLeaf('source_unit'), leaf('source_numeric', 'double'), ...
    leaf('approximate', 'boolean')};
if withSeries
    defs{1}.series = true;
    defs{3}.series = true;
end
end

function d = leaf(name, type)
d = struct('name', name, 'type', type, 'blank_value', [], 'default_value', [], ...
    'mustBeNonEmpty', false, 'mustBeScalar', true, 'mustNotHaveNaN', false, ...
    'queryable', true, 'ontology', [], 'documentation', 'for the test', ...
    'constraints', struct());
end

function d = termLeaf(name)
d = leaf(name, 'ontology_term');
d.fields = {leaf('node', 'char'), leaf('name', 'char')};
end

function d = field(defs, name)
d = [];
for k = 1:numel(defs)
    if strcmp(char(defs{k}.name), name)
        d = defs{k};
        return;
    end
end
error('testNumericShapeDeclaredSeries:noField', 'no field %s', name);
end
