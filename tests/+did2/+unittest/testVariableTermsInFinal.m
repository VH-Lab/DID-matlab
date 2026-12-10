function tests = testVariableTermsInFinal
%TESTVARIABLETERMSINFINAL did2.unittest.helpers.variableTermsInFinal reads
%   every bound `variable` slot in a run's final documents (statement.variable,
%   the conditions of statement / directed_relation / data_body,
%   data_body.compression.parameters, data.covariates and every
%   method.parameters: [every variable slot measured before required], Jess
%   Haley, 2026-11-30), states its denominators (documents walked, variables
%   read, and per slot) first, and counts empty nodes and nodes the term
%   registry lacks apart. The fit-model variables are unbound and not read.
tests = functiontests(localfunctions);
end

function testVariablesAreCountedAtBothPathsAndSortedIntoKinds(testCase)
ix = did2.schema.termIndex(registry());
a = struct('statement', struct('variable', struct('node', 'NCIT:C28007', 'name', 'Median')));
b = struct('statement', struct('variable', struct('node', '', 'name', 'element type')));
% a standalone method document, parameters as a struct array
c = struct('method', struct('parameters', struct('variable', { ...
    struct('node', 'EMPTY:9999999', 'name', 'not registered'), ...
    struct('name', 'isspike')})));
% an interaction's inline method, parameters as a cell (ragged round trip)
d = struct('interaction', struct('method', struct('parameters', {{ ...
    struct('variable', struct('node', 'EMPTY:9999999', 'name', 'not registered'))}})));
% an unbound `variable` (a fit model's) is not read
e = struct('model_fit', struct('independent_variables', ...
    struct('variable', struct('node', 'X:1', 'name', 'x'))));
rep = did2.unittest.helpers.variableTermsInFinal({a, b, c, d, e}, ix);
verifyTrue(testCase, rep.registry_present);
verifyEqual(testCase, rep.docs_walked, 5, 'the denominator');
verifyEqual(testCase, rep.docs_unread, 0);
verifyEqual(testCase, rep.variables_read, 5);
verifyEqual(testCase, rep.empty_node, 2);
verifyEqual(testCase, rep.unregistered, 2);
kinds = {rep.offenders.kind};
verifyEqual(testCase, numel(rep.offenders), 3);
u = rep.offenders(strcmp(kinds, 'unregistered'));
verifyEqual(testCase, u.node, 'EMPTY:9999999');
verifyEqual(testCase, u.count, 2);
end

function testNothingReadIsZeroDocumentsNotZeroOffenders(testCase)
ix = did2.schema.termIndex(registry());
rep = did2.unittest.helpers.variableTermsInFinal({}, ix);
verifyEqual(testCase, rep.docs_walked, 0);
verifyEqual(testCase, rep.variables_read, 0);
rep = did2.unittest.helpers.variableTermsInFinal({struct('base', struct('id', 'x'))}, ix);
verifyEqual(testCase, rep.docs_walked, 1);
verifyEqual(testCase, rep.variables_read, 0);
verifyEqual(testCase, numel(rep.slots), 11, 'every slot reported, read or not');
verifyEqual(testCase, [rep.slots.entries], zeros(1, 11));
end

function testNoRegistryLeavesUnregisteredUnmeasured(testCase)
ix = did2.schema.termIndex(struct('title', 'not a term registry'));
a = struct('statement', struct('variable', struct('node', 'NCIT:C28007', 'name', 'Median')));
rep = did2.unittest.helpers.variableTermsInFinal({a}, ix);
verifyFalse(testCase, rep.registry_present);
verifyEqual(testCase, rep.variables_read, 1);
verifyEqual(testCase, rep.unregistered, 0);
end

function testEveryBoundSlotIsReadWithItsOwnDenominator(testCase)
ix = did2.schema.termIndex(registry());
reg = struct('node', 'NCIT:C28007', 'name', 'Median');
bad = struct('node', 'EMPTY:9999999', 'name', 'not registered');
p = @(v) struct('variable', v);
docs = { ...
    struct('statement', struct('variable', reg, 'conditions', p(bad))), ...
    struct('directed_relation', struct('conditions', p(bad))), ...
    struct('data_body', struct('conditions', p(reg), ...
        'compression', struct('parameters', p(reg)))), ...
    struct('data', struct('covariates', [p(bad), p(reg)])), ...
    struct('method', struct('parameters', p(reg))), ...
    struct('interaction', struct('method', struct('parameters', p(reg)))), ...
    struct('migration', struct('method', struct('parameters', p(reg)))), ...
    struct('relation', struct('method', struct('parameters', p(reg)))), ...
    struct('clock_alignment_configuration', struct('method', struct('parameters', p(reg)))), ...
    struct('statement', struct('variable', reg, 'conditions', {{}}))};
rep = did2.unittest.helpers.variableTermsInFinal(docs, ix);
verifyEqual(testCase, rep.docs_walked, 10);
verifyEqual(testCase, numel(rep.slots), 11, 'the eleven bound slots, no more');
verifyEqual(testCase, rep.variables_read, 13);
verifyEqual(testCase, sum([rep.slots.entries]), rep.variables_read, ...
    'the slots partition the total');
verifyEqual(testCase, rep.empty_node, 0);
% the control: an unregistered variable in a conditions or covariate slot counts
verifyEqual(testCase, rep.unregistered, 3);
want = { ...  slot, block docs, docs, entries, unregistered
    'statement.variable',                          2, 2, 2, 0; ...
    'statement.conditions[].variable',             2, 1, 1, 1; ...
    'directed_relation.conditions[].variable',     1, 1, 1, 1; ...
    'data_body.conditions[].variable',             1, 1, 1, 0; ...
    'data_body.compression.parameters[].variable', 1, 1, 1, 0; ...
    'data.covariates[].variable',                  1, 1, 2, 1; ...
    'method.parameters[].variable',                1, 1, 1, 0; ...
    'interaction.method.parameters[].variable',    1, 1, 1, 0; ...
    'migration.method.parameters[].variable',      1, 1, 1, 0; ...
    'relation.method.parameters[].variable',       1, 1, 1, 0; ...
    'clock_alignment_configuration.method.parameters[].variable', 1, 1, 1, 0};
for k = 1:size(want, 1)
    r = rep.slots(strcmp({rep.slots.slot}, want{k, 1}));
    verifyNumElements(testCase, r, 1, want{k, 1});
    verifyEqual(testCase, [r.block_docs, r.docs, r.entries, r.unregistered], ...
        [want{k, 2:5}], want{k, 1});
end
u = rep.offenders(strcmp({rep.offenders.kind}, 'unregistered'));
verifyEqual(testCase, u.count, 3);
end

function testAnUnlistedMethodParametersPathGetsItsOwnRow(testCase)
ix = did2.schema.termIndex(registry());
a = struct('other_block', struct('method', struct('parameters', ...
    struct('variable', struct('node', 'EMPTY:9999999', 'name', 'not registered')))));
rep = did2.unittest.helpers.variableTermsInFinal({a}, ix);
verifyEqual(testCase, numel(rep.slots), 12);
verifyEqual(testCase, rep.slots(end).slot, 'other_block.method.parameters[].variable');
verifyEqual(testCase, rep.slots(end).entries, 1);
verifyEqual(testCase, rep.slots(end).unregistered, 1);
verifyEqual(testCase, rep.unregistered, 1);
end

function testASlotWithNothingReadPrintsNotMeasured(testCase)
ix = did2.schema.termIndex(registry());
a = struct('statement', struct('variable', struct('node', 'EMPTY:9999999', 'name', 'x')));
out = evalc('did2.unittest.helpers.printVariableTerms(''FIX'', {a}, ix);');
% the totals line keeps its format (digests parse it)
verifySubstring(testCase, out, ['--- VARIABLE TERMS IN FINAL DOCUMENTS (FIX): ' ...
    '1 document(s), 1 variable(s); empty node 0; unregistered 1 ---']);
lines = strsplit(out, newline);
st = lines(startsWith(strtrim(lines), 'statement.variable '));
verifyNumElements(testCase, st, 1);
verifySubstring(testCase, st{1}, ' 1');
verifyFalse(testCase, contains(st{1}, 'NOT MEASURED'));
cv = lines(startsWith(strtrim(lines), 'data.covariates[].variable '));
verifyNumElements(testCase, cv, 1);
verifySubstring(testCase, cv{1}, 'NOT MEASURED (0 entries read)');
end

function testAFlatDocumentIsReadAtItsNestedSlots(testCase)
% did-schema #414: on a flat schema a v2 document holds its classes' fields
% at the top level. The census reads them at the same slots as the nested
% document that states the same (did2.unittest.helpers.flatDocument), so a
% corpus measured on either schema gives the same rows. Before, a flat
% corpus read only the slots whose path happens to be the same in both
% layouts (NDI-matlab e2e on did-schema claude/flat-kind-cells, run
% 48536685380: "1637 document(s), 5 variable(s)" where did-schema main's run
% 48536782232 read "1637 document(s), 642 variable(s)").
did2.unittest.helpers.installSchemaPath(testCase, 'skipping the flat-layout census test');
testCase.addTeardown(@() did2.unittest.helpers.restoreSchemaPath(testCase));
[~, flat] = did2.unittest.helpers.flatLayoutSchema(testCase, 'KindCells', true);
ix = did2.schema.termIndex(registry());
reg = struct('node', 'NCIT:C28007', 'name', 'Median');
bad = struct('node', 'EMPTY:9999999', 'name', 'not registered');
p = @(v) struct('variable', v);
base = @(id) struct('id', id, 'session_id', 'sess_1', ...
    'creation_timestamp', '2024-01-01T00:00:00.000Z');
dc = @(c) struct('class_name', c, 'class_version', '1.0.0', 'schema_version', 'did_v2');
nested = { ...
    struct('document_class', dc('observation'), 'base', base('obs_1'), ...
        'statement', struct('variable', reg, 'conditions', p(bad)), ...
        'interaction', struct('method', struct('term', reg, 'parameters', p(reg)))), ...
    struct('document_class', dc('directed_relation'), 'base', base('rel_1'), ...
        'directed_relation', struct('conditions', p(bad))), ...
    struct('document_class', dc('method'), 'base', base('met_1'), ...
        'method', struct('term', reg, 'parameters', p(reg)))};
flatDocs = cellfun(@(d) did2.unittest.helpers.flatDocument(d, flat), nested, ...
    'UniformOutput', false);
testCase.assertFalse(isfield(flatDocs{1}, 'statement'), 'the fixture is flat');
testCase.assertTrue(isfield(flatDocs{1}, 'variable'), 'the fixture is flat');
want = { ...  slot, block docs, docs, entries, unregistered
    'statement.variable',                       1, 1, 1, 0; ...
    'statement.conditions[].variable',          1, 1, 1, 1; ...
    'directed_relation.conditions[].variable',  1, 1, 1, 1; ...
    'method.parameters[].variable',             1, 1, 1, 0; ...
    'interaction.method.parameters[].variable', 1, 1, 1, 0};
reps = {did2.unittest.helpers.variableTermsInFinal(nested, ix), ...
    did2.unittest.helpers.variableTermsInFinal(flatDocs, ix)};
names = {'nested', 'flat'};
for r = 1:2
    rep = reps{r};
    verifyEqual(testCase, rep.docs_walked, 3, [names{r} ': the denominator']);
    verifyEqual(testCase, rep.variables_read, 5, names{r});
    verifyEqual(testCase, rep.unregistered, 2, names{r});
    verifyEqual(testCase, numel(rep.slots), 11, [names{r} ': no slot of its own']);
    for k = 1:size(want, 1)
        row = rep.slots(strcmp({rep.slots.slot}, want{k, 1}));
        verifyNumElements(testCase, row, 1, want{k, 1});
        verifyEqual(testCase, [row.block_docs, row.docs, row.entries, row.unregistered], ...
            [want{k, 2:5}], [names{r} ': ' want{k, 1}]);
    end
end
end

function r = registry()
r = jsondecode(['{"terms": [' ...
    '{"node": "NCIT:C28007", "name": "Median", "status": "decided"},' ...
    '{"node": "", "name": "body midpoint", "status": "staged"}]}']);
end
