function tests = testBuildTermRegistry
%TESTBUILDTERMREGISTRY did2.build refuses a term the term registry does not hold.
%
%   Tenet T19 and DID-schema V_eta_term_registry_plan.md (Jess Haley,
%   2026-10-20: "error until the term is registered"). The index and the
%   match rule are tested on a registry written here; the builder itself on
%   the schema in DID_SCHEMA_PATH, when that schema has a registry.
%
%   Example:
%       results = runtests('did2.unittest.testBuildTermRegistry');

tests = functiontests(localfunctions);
end

% ===================== the index and the match rule =========================

function testANodeIsMatchedByKeyAndTheNameMustBeTheRegisteredOne(testCase)
ix = did2.schema.termIndex(registry());
verifyTrue(testCase, ix.present);
verifyEqual(testCase, ix.count, 3);
verifyTrue(testCase, did2.schema.termRegistered(term('NCIT:C28007', 'Median'), ix));
% the prefix is read by key, spelling or synonym, ignoring case
verifyTrue(testCase, did2.schema.termRegistered(term('ncit:C28007', 'Median'), ix));
% a node given without its name is the registered term
verifyTrue(testCase, did2.schema.termRegistered(term('NCIT:C28007', ''), ix));
[tf, why] = did2.schema.termRegistered(term('NCIT:C28007', 'median'), ix);
verifyFalse(testCase, tf);
verifyTrue(testCase, contains(why, 'registered as "Median"'));
[tf, why] = did2.schema.termRegistered(term('STATO:0000574', 'center value'), ix);
verifyFalse(testCase, tf, 'another ontology''s median is not the registered one');
verifyTrue(testCase, contains(why, 'not in the term registry'));
end

function testAStagedTermIsMatchedByNameAlone(testCase)
ix = did2.schema.termIndex(registry());
verifyTrue(testCase, did2.schema.termRegistered(term('', 'body midpoint'), ix));
[tf, why] = did2.schema.termRegistered(term('', 'Median'), ix);
verifyFalse(testCase, tf, 'a term registered with a node must be given with it');
verifyTrue(testCase, contains(why, 'give the node'));
verifyFalse(testCase, did2.schema.termRegistered(term('', 'midpoint'), ix));
end

function testANameIsFoundIgnoringCaseSpacesUnderscoresAndHyphens(testCase)
% [term names match ignoring spacing] (Jess Haley, 2026-10-29): "path name"
% finds Pathname. The stored name must still be the registered one exactly.
ix = did2.schema.termIndex(registry());
verifyEqual(testCase, did2.schema.termNameKey('Body_Mid-point'), 'bodymidpoint');
verifyTrue(testCase, isKey(ix.byName, did2.schema.termNameKey('body-midpoint')));
verifyEqual(testCase, ix.byName(did2.schema.termNameKey('Body Midpoint')).name, 'body midpoint');
[tf, why] = did2.schema.termRegistered(term('', 'body_midpoint'), ix);
verifyFalse(testCase, tf, 'found, but not stored under the registered name');
verifyTrue(testCase, contains(why, 'registered as "body midpoint"'));
[tf, why] = did2.schema.termRegistered(term('', 'Me-dian'), ix);
verifyFalse(testCase, tf);
verifyTrue(testCase, contains(why, 'give the node'), 'found by its spelling, so the reason names the node');
verifyFalse(testCase, did2.schema.termRegistered(term('', 'mid point'), ix));
end

function testEquivalentsAndSynonymsAreIndexedForAReader(testCase)
% [entity search resolves a term through the registry] (Jess Haley,
% 2026-11-30; VH-Lab/NDI-matlab#1332): an `equivalent` node and a `synonyms`
% entry find their registered row, for a reader. A writer's rule is unchanged:
% an equivalent node or a synonym is not the registered term.
ix = did2.schema.termIndex(resolveRegistry());
verifyEqual(testCase, ix.count, 3);
c = ix.byNode(did2.schema.curieKey('CHEBI:757169'));
verifyEqual(testCase, c.equivalent, {'NCIm:CL1445492'});
verifyEqual(testCase, c.synonyms, {'95% O2 / 5% CO2'});
% by its equivalent, prefix by key and case as for a node
verifyTrue(testCase, isKey(ix.byEquivalent, did2.schema.curieKey('ncim:CL1445492')));
verifyEqual(testCase, ix.byEquivalent(did2.schema.curieKey('NCIm:CL1445492')).node, 'CHEBI:757169');
% by its synonym, spacing ignored as for a name
verifyEqual(testCase, ix.bySynonym(did2.schema.termNameKey('95%  O2 / 5% co2')).name, 'carbogen');
% control: the equivalent and the synonym are not in byNode or byName
verifyFalse(testCase, isKey(ix.byNode, did2.schema.curieKey('NCIm:CL1445492')));
verifyFalse(testCase, isKey(ix.byName, did2.schema.termNameKey('95% O2 / 5% CO2')));
% control: a row's own node or name wins over another row's equivalent or synonym
verifyEqual(testCase, ix.byNode(did2.schema.curieKey('CHEBI:15379')).name, 'dioxygen');
verifyFalse(testCase, isKey(ix.byEquivalent, did2.schema.curieKey('CHEBI:15379')));
verifyFalse(testCase, isKey(ix.bySynonym, did2.schema.termNameKey('dioxygen')));
% a row whose lists are empty has empty ones (dioxygen; body midpoint's are not)
verifyEqual(testCase, ix.byNode(did2.schema.curieKey('CHEBI:15379')).equivalent, {});
verifyEqual(testCase, ix.byNode(did2.schema.curieKey('CHEBI:15379')).synonyms, {});
verifyEqual(testCase, ix.byName(did2.schema.termNameKey('body midpoint')).equivalent, {'CHEBI:15379'});
% the writer's rule: an equivalent node is not the registered term
verifyFalse(testCase, did2.schema.termRegistered(term('NCIm:CL1445492', 'carbogen'), ix));
verifyTrue(testCase, did2.schema.termRegistered(term('CHEBI:757169', 'carbogen'), ix));
end

function testATypedAddgeneIdFindsItsRRIDRow(testCase)
% [fixture terms F21-F26] (Decided by Jess Haley, 2026-12-01, did-schema
% did_v2_go_forward_class_audit.md), F26: an Addgene plasmid is registered as
% `RRID:Addgene_<n>`, and "a typed `addgene:<n>` resolves to the same row
% (checked and tested when built)". The CURIE table's `addgene` row is
% written as rrid/Addgene_, so did2.schema.curieKey gives both spellings one
% key, and did2.schema.termIndex finds the row by either.
pix = did2.schema.curiePrefixIndex();
assumeTrue(testCase, isKey(pix.writtenAs, 'addgene'), ...
    'the loaded CURIE registry has no `addgene` row written as rrid/Addgene_');
verifyEqual(testCase, did2.schema.curieKey('addgene:26973'), 'rrid:Addgene_26973');
verifyEqual(testCase, did2.schema.curieKey('AddGene:26973'), 'rrid:Addgene_26973');
verifyEqual(testCase, did2.schema.curieKey('RRID:Addgene_26973'), 'rrid:Addgene_26973');
verifyEqual(testCase, did2.schema.curieSpelling('addgene:26973'), 'RRID:Addgene_26973');
r = jsondecode(['{"terms": [' ...
    '{"node": "RRID:Addgene_26973", "name": "pAAV-hSyn-hChR2(H134R)-EYFP", ' ...
    '"status": "decided"}]}']);
ix = did2.schema.termIndex(r);
for typed = {'addgene:26973', 'AddGene:26973', 'RRID:Addgene_26973'}
    key = did2.schema.curieKey(typed{1});
    verifyTrue(testCase, isKey(ix.byNode, key), typed{1});
    verifyEqual(testCase, ix.byNode(key).node, 'RRID:Addgene_26973', typed{1});
    verifyTrue(testCase, did2.schema.termRegistered(term(typed{1}, ''), ix), typed{1});
end
% control: another plasmid number is another row
verifyFalse(testCase, did2.schema.termRegistered(term('addgene:50474', ''), ix));
% and on the loaded registry, where it holds the row (did-schema #430)
live = did2.schema.termIndex();
if live.present && isKey(live.byNode, did2.schema.curieKey('RRID:Addgene_26973'))
    t = did2.convert.registeredTerm('addgene:26973', '');
    verifyEqual(testCase, t.node, 'RRID:Addgene_26973');
    verifyEqual(testCase, t.name, 'pAAV-hSyn-hChR2(H134R)-EYFP');
end
end

function testNoRegistryRegistersNothing(testCase)
ix = did2.schema.termIndex(struct('title', 'not a term registry'));
verifyFalse(testCase, ix.present);
verifyEqual(testCase, ix.count, 0);
end

function testCollectionListsEachDistinctTermOnceWithACount(testCase)
prev = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prev));
did2.build.unregisteredTerms('-reset');
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
t = term('', 'made up');
did2.build.unregisteredTerms('-add', t, 'statement.conditions(1).variable', 'why');
did2.build.unregisteredTerms('-add', t, 'statement.conditions(2).variable', 'why');
L = did2.build.unregisteredTerms();
verifyNumElements(testCase, L, 1);
verifyEqual(testCase, L.field, 'statement.conditions[].variable');
verifyEqual(testCase, L.count, 2);
end

% ===================== the builder, on the schema in use ====================

function testTheBuilderRefusesAnUnregisteredVariable(testCase)
ix = needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
verifyError(testCase, @() did2.build.condition( ...
    did2.build.term('', 'a variable nobody registered'), 'Value', 1), ...
    'did2:build:unregisteredTerm');
% a registered term passes
e = firstWithNode(ix);
verifyWarningFree(testCase, @() did2.build.condition(did2.build.term(e.node, e.name), 'Value', 1));
end

function testDisarmedAndCollectingItRecordsInsteadOfRefusing(testCase)
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
prevC = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevC));
did2.build.unregisteredTerms('-reset');
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
did2.build.condition(did2.build.term('', 'a variable nobody registered'), 'Value', 1);
L = did2.build.unregisteredTerms();
verifyTrue(testCase, any(strcmp({L.name}, 'a variable nobody registered')));
end

function testTheBuilderRefusesAnUnregisteredValueTerm(testCase)
% A statement's own value term is registered too (Jess Haley, 2026-10-20;
% DID-schema V_eta_term_registry_plan.md, open item 1): term.value and a
% chemical's substance are checked like a variable.
ix = needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
verifyError(testCase, @() did2.build.composite('term', 'value', ...
    did2.build.term('', 'a value nobody registered')), 'did2:build:unregisteredTerm');
verifyError(testCase, @() did2.build.composite('term', 'value', ...
    did2.build.term('EMPTY:9999999', 'a value nobody registered')), ...
    'did2:build:unregisteredTerm');
verifyError(testCase, @() did2.build.composite('chemical', 'value', ...
    struct('substance', did2.build.term('', 'a substance nobody registered'))), ...
    'did2:build:unregisteredTerm');
% a registered term passes in either slot
e = firstWithNode(ix);
verifyWarningFree(testCase, @() did2.build.composite('term', 'value', ...
    did2.build.term(e.node, e.name)));
verifyWarningFree(testCase, @() did2.build.composite('chemical', 'value', ...
    struct('substance', did2.build.term(e.node, e.name))));
end

function testDisarmedAndCollectingItRecordsAnUnregisteredValueTerm(testCase)
ix = needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
prevC = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevC));
did2.build.unregisteredTerms('-reset');
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
e = firstWithNode(ix);
did2.build.composite('term', 'value', did2.build.term('', 'a value nobody registered'));
did2.build.composite('chemical', 'value', ...
    struct('substance', did2.build.term('', 'a substance nobody registered')));
did2.build.composite('term', 'value', did2.build.term(e.node, e.name));
did2.build.composite('chemical', 'value', struct('substance', did2.build.term(e.node, e.name)));
L = did2.build.unregisteredTerms();
verifyNumElements(testCase, L, 2, 'only the two unregistered terms are recorded');
v = L(strcmp({L.name}, 'a value nobody registered'));
verifyNumElements(testCase, v, 1);
verifyTrue(testCase, startsWith(v.field, 'term.value'));
c = L(strcmp({L.name}, 'a substance nobody registered'));
verifyNumElements(testCase, c, 1);
verifyEqual(testCase, c.field, 'chemical.value.substance');
end

function testTheBuilderTestTermsAreRegistered(testCase)
% [nested check lands before arming] (did-schema
% did_v2_go_forward_class_audit.md, Waltham-Data-Science/did-schema#89), step
% 3: the did2.build tests write the terms of
% did2.unittest.helpers.registeredTerm_table, so each must be one the loaded
% registry holds, node and name. Denominator first.
ix = needRegistry(testCase);
rows = did2.unittest.helpers.registeredTerm_table();
fprintf('testTheBuilderTestTermsAreRegistered: %d term(s) checked against a registry of %d\n', ...
    size(rows, 1), ix.count);
verifyNotEmpty(testCase, rows, 'the table holds no term: nothing was checked');
for k = 1:size(rows, 1)
    t = did2.unittest.helpers.registeredTerm(rows{k, 2});
    verifyEqual(testCase, t.node, rows{k, 1});
    [tf, why] = did2.schema.termRegistered(t, ix);
    verifyTrue(testCase, tf, sprintf('%s "%s": %s', rows{k, 1}, rows{k, 2}, why));
end
verifyError(testCase, @() did2.unittest.helpers.registeredTerm('a term nobody registered'), ...
    'did2:unittest:unregisteredTestTerm');
end

% ============ a fit's coefficient, constraint and variable names ============
% INVERTED 2026-12-08: these tests pinned an exemption. Until then a fit's
% `coefficients.variable`, `constraints.variable`,
% `independent_variables.variable` and `dependent_variable.variable` were
% open ([unbound term fields sorted] (2), 2026-11-10; [tuning fit
% coefficients named by symbol], 2026-11-11), so a symbol such as 's' or 'C'
% was not looked up there. [fit symbols need term nodes] (Jess Haley,
% 2026-12-03, did-schema #474) changes that: each holds a registered term for
% what it means, the writer's symbol goes in `symbol`, and did-schema binds
% the four fields `required` (#516). So a bare symbol in those slots is now
% refused like any unregistered term, and the census lists it.

function testAFitsConstraintSymbolIsRefusedArmed(testCase)
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nr = did2.convert.tuningFitModels('contrast', 'naka_rushton_RB');
verifyError(testCase, @() did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', ...
    'Fields', struct('constraints', did2.build.list(item('s', 1)))), ...
    'did2:build:unregisteredTerm');
end

function testAFitsCoefficientSymbolIsRefusedArmed(testCase)
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nr = did2.convert.tuningFitModels('contrast', 'naka_rushton_RBNS');
verifyError(testCase, @() did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', ...
    'Coefficients', {symbol('Rm'), 12.1}), ...
    'did2:build:unregisteredTerm');
end

function testAFitsRegisteredCoefficientTermPassesArmed(testCase)
% the decided form: the coefficient's registered term ([fit symbol terms
% list 1]: EMPTY:0000469 "response scale" for Naka-Rushton Rm)
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nr = did2.convert.tuningFitModels('contrast', 'naka_rushton_RBNS');
f = did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', ...
    'Coefficients', {did2.build.term('EMPTY:0000469', 'response scale'), 12.1});
verifyEqual(testCase, f.coefficients(1).variable.node, 'EMPTY:0000469');
end

function testTheSameSymbolInAnotherSlotIsRefused(testCase)
% 's' as a fit's model or as a condition's variable is refused as before
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
verifyError(testCase, @() did2.build.fitEntry(symbol('s'), ...
    'Target', 'model_fit.value'), ...
    'did2:build:unregisteredTerm');
verifyError(testCase, @() did2.build.condition(symbol('s'), 'Value', 1), ...
    'did2:build:unregisteredTerm');
end

function testTheCensusListsAFitsSymbols(testCase)
% the unregistered-terms census is filled by the same check, so it lists a
% fit's bare symbols too, with the model
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
prevC = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevC));
did2.build.unregisteredTerms('-reset');
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
did2.build.fitEntry(symbol('a model nobody registered'), ...
    'Target', 'model_fit.value', ...
    'Coefficients', {symbol('Rm'), 12.1; symbol('c50'), 0.3}, ...
    'Fields', struct('constraints', did2.build.list(item('n', 1), item('s', 1))));
L = did2.build.unregisteredTerms();
verifyEqual(testCase, sort(unique({L.name})), ...
    sort({'a model nobody registered', 'Rm', 'c50', 'n', 's'}));
verifyTrue(testCase, any(contains({L.field}, 'constraints')));
verifyTrue(testCase, any(contains({L.field}, 'coefficients')));
end

function testAFitsVariableSymbolsAreRefusedArmed(testCase)
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nr = did2.convert.tuningFitModels('contrast', 'naka_rushton_RBNS');
verifyError(testCase, @() did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', 'Fields', struct('independent_variables', ...
        struct('variable', symbol('c')))), ...
    'did2:build:unregisteredTerm');
verifyError(testCase, @() did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', 'Fields', struct('dependent_variable', ...
        struct('variable', symbol('R')))), ...
    'did2:build:unregisteredTerm');
end

function testAFitsVariableUnitIsStillRefused(testCase)
% an unregistered unit beside a registered variable is refused
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nr = did2.convert.tuningFitModels('contrast', 'naka_rushton_RBNS');
verifyError(testCase, @() did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', 'Fields', struct('independent_variables', ...
        struct('variable', did2.build.term('NCIT:C70754', 'Contrast'), ...
            'unit', symbol('a unit nobody registered')))), ...
    'did2:build:unregisteredTerm');
end

% ===================== helpers ==============================================

function ix = needRegistry(testCase)
arguments
    testCase
end
ix = did2.schema.termIndex();
assumeTrue(testCase, ix.present, ...
    'the schema in DID_SCHEMA_PATH has no term registry (did-schema main)');
end

function e = firstWithNode(ix)
arguments
    ix (1,1) struct
end
v = values(ix.byNode);
e = v{1};
end

function t = term(node, name)
arguments
    node {mustBeText}
    name {mustBeText}
end
t = struct('node', char(node), 'name', char(name));
end

function r = registry()
r = jsondecode(['{"terms": [' ...
    '{"node": "NCIT:C28007", "name": "Median", "status": "decided"},' ...
    '{"node": "UBERON:0000033", "name": "head", "status": "decided"},' ...
    '{"node": "", "name": "body midpoint", "status": "staged"}]}']);
end

function r = resolveRegistry()
% carbogen with an equivalent and a synonym; dioxygen, whose node another row
% lists as an equivalent and whose name another row lists as a synonym
r = jsondecode(['{"terms": [' ...
    '{"node": "CHEBI:757169", "name": "carbogen", "status": "decided", ' ...
    '"equivalent": ["NCIm:CL1445492"], "synonyms": ["95% O2 / 5% CO2"]},' ...
    '{"node": "CHEBI:15379", "name": "dioxygen", "status": "decided", ' ...
    '"equivalent": [], "synonyms": []},' ...
    '{"node": "", "name": "body midpoint", "status": "staged", ' ...
    '"equivalent": ["CHEBI:15379"], "synonyms": ["dioxygen"]}]}']);
end

function t = symbol(name)
% a coefficient's symbol as a label ({node '', name}), as the migrators write it
arguments
    name {mustBeText}
end
t = struct('node', '', 'name', char(name));
end

function c = item(name, x)
% a constraint {variable, numeric} (new numeric shape) or {variable, value} (old)
arguments
    name {mustBeText}
    x (1,1) double
end
if strcmp(did2.build.numericShape(), 'new')
    c = struct('variable', symbol(name), 'numeric', x);
else
    c = struct('variable', symbol(name), 'value', x);
end
end
