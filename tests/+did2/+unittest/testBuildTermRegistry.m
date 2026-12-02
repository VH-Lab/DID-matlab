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

% ============ a fit's coefficient and constraint symbols ====================
% did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
% Haley: [unbound term fields sorted] (2026-11-10) item (2), a model fit's
% `coefficients.variable` and `constraints.variable` are open by design (a
% model's own symbols, a term or a label); [tuning fit coefficients named by
% symbol] (2026-11-11), a fit names "each coefficient (and each constraint)
% by its symbol in the writer's equation". So a symbol such as 's' or 'C' is
% not looked up in the term registry in those two slots, and only there.

function testAFitsConstraintSymbolPassesArmed(testCase)
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nr = did2.convert.tuningFitModels('contrast', 'naka_rushton_RB');
% a standalone model_fit: Naka-Rushton RB, constraints n = 1 and s = 1
f = did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', ...
    'Coefficients', {symbol('Rm'), 12.1; symbol('c50'), 0.3}, ...
    'Fields', struct('constraints', did2.build.list(item('n', 1), item('s', 1))));
verifyEqual(testCase, f.constraints(2).variable.name, 's');
verifyEqual(testCase, f.coefficients(1).variable.name, 'Rm');
% one constraint, on a tuning curve's fit (movshon: C = 0)
mv = did2.convert.tuningFitModels('sf', 'movshon');
g = did2.build.fitEntry(did2.build.term(mv.node, mv.name), ...
    'Coefficients', {symbol('k'), 1; symbol('fc'), 2}, ...
    'Fields', struct('constraints', did2.build.list(item('C', 0))));
verifyEqual(testCase, g.constraints(1).variable.name, 'C');
end

function testAFitsCoefficientSymbolStillPassesArmed(testCase)
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nr = did2.convert.tuningFitModels('contrast', 'naka_rushton_RBNS');
f = did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', ...
    'Coefficients', {symbol('Rm'), 12.1; symbol('c50'), 0.3; symbol('n'), 2; symbol('s'), 1});
verifyEqual(testCase, f.coefficients(4).variable.name, 's');
end

function testTheSameSymbolInANonExemptSlotIsStillRefused(testCase)
% control: the exemption is the two fit paths, not the name. 's' as a fit's
% model or as a condition's variable is still looked up, and refused.
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
verifyError(testCase, @() did2.build.fitEntry(symbol('s'), ...
    'Target', 'model_fit.value', ...
    'Fields', struct('constraints', did2.build.list(item('s', 1)))), ...
    'did2:build:unregisteredTerm');
verifyError(testCase, @() did2.build.condition(symbol('s'), 'Value', 1), ...
    'did2:build:unregisteredTerm');
end

function testTheCensusDoesNotListAFitsSymbols(testCase)
% the unregistered-terms census is filled by the same check, so it lists
% the control and not the exempt symbols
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
did2.build.fitEntry(symbol('a model nobody registered'), ...
    'Fields', struct('constraints', did2.build.list(item('C', 0))));
L = did2.build.unregisteredTerms();
verifyEqual(testCase, unique({L.name}), {'a model nobody registered'}, ...
    'only the model is recorded, not Rm, c50, n, s or C');
verifyFalse(testCase, any(contains({L.field}, 'constraints')));
verifyFalse(testCase, any(contains({L.field}, 'coefficients')));
end

% ============ a fit's independent and dependent variables ===================
% [unbound term fields sorted] (2026-11-10) item (2) opens a fit's
% `independent_variables.variable` and `dependent_variable.variable` too (on
% model_fit and its copies in tuning_curve and contrast_sensitivity): they
% name the model's own symbols, a term or a label. Their `unit` is not opened.

function testAFitsVariableSymbolsPassArmed(testCase)
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nr = did2.convert.tuningFitModels('contrast', 'naka_rushton_RBNS');
vars = struct('independent_variables', did2.build.list( ...
        struct('variable', symbol('c')), struct('variable', symbol('x2'))), ...
    'dependent_variable', struct('variable', symbol('R')));
% a standalone model_fit
f = did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', 'Fields', vars);
verifyEqual(testCase, f.independent_variables(2).variable.name, 'x2');
verifyEqual(testCase, f.dependent_variable.variable.name, 'R');
% a tuning curve's fit (an array of fits)
g = did2.build.fitEntry(did2.build.term(nr.node, nr.name), 'Fields', vars);
verifyEqual(testCase, g.independent_variables(1).variable.name, 'c');
verifyEqual(testCase, g.dependent_variable.variable.name, 'R');
end

function testAFitsVariableUnitIsStillRefused(testCase)
% control: the exemption is the variable's name, not its block. An
% unregistered unit beside it, or 'R' as a condition's variable, is refused.
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nr = did2.convert.tuningFitModels('contrast', 'naka_rushton_RBNS');
verifyError(testCase, @() did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', 'Fields', struct('independent_variables', ...
        struct('variable', symbol('c'), 'unit', symbol('a unit nobody registered')))), ...
    'did2:build:unregisteredTerm');
verifyError(testCase, @() did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', 'Fields', struct('dependent_variable', ...
        struct('variable', symbol('R'), 'unit', symbol('a unit nobody registered')))), ...
    'did2:build:unregisteredTerm');
verifyError(testCase, @() did2.build.condition(symbol('R'), 'Value', 1), ...
    'did2:build:unregisteredTerm');
end

function testTheCensusDoesNotListAFitsVariableSymbols(testCase)
needRegistry(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
prevC = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevC));
did2.build.unregisteredTerms('-reset');
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
nr = did2.convert.tuningFitModels('contrast', 'naka_rushton_RBNS');
did2.build.fitEntry(did2.build.term(nr.node, nr.name), ...
    'Target', 'model_fit.value', 'Fields', struct( ...
        'independent_variables', struct('variable', symbol('c'), ...
            'unit', symbol('a unit nobody registered')), ...
        'dependent_variable', struct('variable', symbol('R'))));
L = did2.build.unregisteredTerms();
verifyEqual(testCase, unique({L.name}), {'a unit nobody registered'}, ...
    'only the unit is recorded, not c or R');
verifyFalse(testCase, any(endsWith({L.field}, '.variable')));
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
