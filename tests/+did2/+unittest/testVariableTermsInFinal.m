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

function r = registry()
r = jsondecode(['{"terms": [' ...
    '{"node": "NCIT:C28007", "name": "Median", "status": "decided"},' ...
    '{"node": "", "name": "body midpoint", "status": "staged"}]}']);
end
