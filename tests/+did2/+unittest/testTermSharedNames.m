function tests = testTermSharedNames
%TESTTERMSHAREDNAMES Two registered terms may share a name; a name alone never picks one.
%
%   Jess Haley, 2026-12-31, did-schema docs/plans/did_v2_go_forward_class_audit.md
%   [one name per term, per value list]: two registry terms may share a name
%   when no one value list holds both. The motivating case is IAO:0000010
%   'software' (an entity type) and credit:software 'software' (a CRediT
%   contributor role). VH-Lab/DID-matlab#785.
%
%   What is tested:
%     - did2.schema.termIndex keeps every row of a name in `byName` (a 1xN
%       struct array, registry order); a name one term has is still the one
%       row, as before;
%     - did2.schema.termByName resolves a shared name within a value list,
%       and with no list refuses it (did2:schema:ambiguousTermName), naming
%       every node;
%     - did2.schema.termRegistered's reason names every node;
%     - on a schema copy whose registry has a second row named 'millivolt':
%       did2.convert.registeredTerm('', name) refuses, resolves within a
%       list, and is unchanged by node; did2.convert.toCanonical refuses the
%       name ('did2:convert:toCanonical:ambiguousUnit') and still converts by
%       node.
%   The registries are written here: the live registry shares no name (did-schema
%   main 3432fe1b: 1348 rows, 1348 name keys).
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).
%
%   Run with:  results = runtests('did2.unittest.testTermSharedNames');

tests = functiontests(localfunctions);
end

% ===================== the index (a registry written here) ==================

function testByNameKeepsEveryRowOfASharedName(testCase)
ix = did2.schema.termIndex(sharedRegistry());
verifyEqual(testCase, ix.count, 4);
rows = ix.byName(did2.schema.termNameKey('software'));
verifyEqual(testCase, numel(rows), 2, 'neither row hides the other');
verifyEqual(testCase, {rows.node}, {'IAO:0000010', 'credit:software'}, 'registry order');
verifyEqual(testCase, {rows.name}, {'software', 'software'});
% both rows are still found by their own node
verifyEqual(testCase, ix.byNode(did2.schema.curieKey('IAO:0000010')).name, 'software');
verifyEqual(testCase, ix.byNode(did2.schema.curieKey('credit:software')).name, 'software');
end

function testANameOneTermHasIsStillTheOneRow(testCase)
% CONTROL: the shape every live registry name has today
ix = did2.schema.termIndex(sharedRegistry());
e = ix.byName(did2.schema.termNameKey('Median'));
verifyTrue(testCase, isscalar(e));
verifyEqual(testCase, e.node, 'NCIT:C28007');
verifyEqual(testCase, did2.schema.termByName(ix, 'median').node, 'NCIT:C28007');
end

function testASharedNameWithNoContextIsRefusedNamingEveryNode(testCase)
ix = did2.schema.termIndex(sharedRegistry());
verifyError(testCase, @() did2.schema.termByName(ix, 'software'), ...
    'did2:schema:ambiguousTermName');
try
    did2.schema.termByName(ix, 'Software');
    verifyFail(testCase, 'a shared name was resolved to one term');
catch err
    verifyEqual(testCase, err.identifier, 'did2:schema:ambiguousTermName');
    verifySubstring(testCase, err.message, 'the name "Software" names several terms');
    verifySubstring(testCase, err.message, 'IAO:0000010');
    verifySubstring(testCase, err.message, 'credit:software');
    verifySubstring(testCase, err.message, 'give the node');
end
% asked not to raise: nothing picked, every match returned
[e, rows] = did2.schema.termByName(ix, 'software', {}, 'OnAmbiguous', 'empty');
verifyEmpty(testCase, e);
verifyEqual(testCase, numel(rows), 2);
end

function testASharedNameResolvesWithinAValueList(testCase)
ix = did2.schema.termIndex(sharedRegistry());
% the contributor-role list holds credit:software, not the entity type
roles = {'credit:conceptualization', 'credit:software'};
verifyEqual(testCase, did2.schema.termByName(ix, 'software', roles).node, 'credit:software');
% the entity-type list, given as terms, holds IAO:0000010
types = [struct('node', 'IAO:0000010', 'name', 'software'), ...
    struct('node', 'NCIT:C28007', 'name', 'Median')];
verifyEqual(testCase, did2.schema.termByName(ix, 'software', types).node, 'IAO:0000010');
% a list that holds neither resolves nothing
[e, rows] = did2.schema.termByName(ix, 'software', {'NCIT:C28007'});
verifyEmpty(testCase, e);
verifyEmpty(testCase, rows);
% a list holding both is still ambiguous: the decision says no list does
verifyError(testCase, @() did2.schema.termByName(ix, 'software', ...
    {'IAO:0000010', 'credit:software'}), 'did2:schema:ambiguousTermName');
end

function testTermRegisteredNamesEveryNodeOfASharedName(testCase)
ix = did2.schema.termIndex(sharedRegistry());
[tf, why] = did2.schema.termRegistered(struct('node', '', 'name', 'software'), ix);
verifyFalse(testCase, tf);
verifySubstring(testCase, why, 'IAO:0000010');
verifySubstring(testCase, why, 'credit:software');
verifySubstring(testCase, why, 'give the node');
% by node, each is its own registered term
verifyTrue(testCase, did2.schema.termRegistered(struct('node', 'credit:software', 'name', 'software'), ix));
verifyTrue(testCase, did2.schema.termRegistered(struct('node', 'IAO:0000010', 'name', 'software'), ix));
% CONTROL: a staged term of a name no other term has is unchanged
verifyTrue(testCase, did2.schema.termRegistered(struct('node', '', 'name', 'body midpoint'), ix));
end

% ===================== the shared cache's callers (a schema copy) ===========

function testRegisteredTermRefusesASharedNameAndResolvesInAList(testCase)
withSharedMillivolt(testCase);
verifyError(testCase, @() did2.convert.registeredTerm('', 'millivolt'), ...
    'did2:schema:ambiguousTermName');
t = did2.convert.registeredTerm('', 'millivolt', {'om:millivolt'});
verifyEqual(testCase, t.node, 'om:millivolt');
t = did2.convert.registeredTerm('', 'millivolt', {extraNode()});
verifyEqual(testCase, t.node, extraNode());
% by node it is unchanged
t = did2.convert.registeredTerm('om:millivolt', '');
verifyEqual(testCase, t.node, 'om:millivolt');
end

function testToCanonicalRefusesASharedUnitNameAndConvertsByNode(testCase)
withSharedMillivolt(testCase);
verifyError(testCase, @() did2.convert.toCanonical(5, 'millivolt', 'voltage'), ...
    'did2:convert:toCanonical:ambiguousUnit');
[v, ~, c] = did2.convert.toCanonical(5, 'millivolt', 'voltage', 'OnRefusal', 'empty');
verifyEmpty(testCase, v);
verifyEqual(testCase, c.identifier, 'did2:convert:toCanonical:ambiguousUnit');
verifySubstring(testCase, c.reason, 'om:millivolt');
verifySubstring(testCase, c.reason, extraNode());
% by node the conversion is unchanged
[v, u] = did2.convert.toCanonical(5, did2.build.term('om:millivolt', 'millivolt'), 'voltage');
verifyEqual(testCase, v, 0.005, 'AbsTol', 1e-15);
verifyEqual(testCase, u.node, 'om:volt');
end

% ===================== helpers ===============================================

function r = sharedRegistry()
% IAO:0000010 and credit:software share the name 'software' (in different
% value lists in did-schema: entity types and directed_relation.roles)
r = jsondecode(['{"terms": [' ...
    '{"node": "IAO:0000010", "name": "software", "status": "decided"},' ...
    '{"node": "NCIT:C28007", "name": "Median", "status": "decided"},' ...
    '{"node": "credit:software", "name": "software", "status": "decided"},' ...
    '{"node": "", "name": "body midpoint", "status": "staged"}]}']);
end

function n = extraNode()
n = 'EMPTY:9999785';
end

function withSharedMillivolt(testCase)
% the shared cache on a copy of the loaded schema set whose registry has a
% second row named 'millivolt' (EMPTY:9999785, no conversion); restored after
did2.unittest.helpers.installSchemaPath(testCase, 'skipping shared-name tests');
testCase.addTeardown(@() did2.unittest.helpers.restoreSchemaPath(testCase));
src = did2.schema.cache.shared().schemaPath;
ix = did2.schema.termIndex();
assumeTrue(testCase, isstruct(ix) && ix.present, 'the schema in use has no term registry');
assumeTrue(testCase, isKey(ix.byNode, did2.schema.curieKey('om:millivolt')), ...
    'the term registry in use has no millivolt row');
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
file = fullfile(tmp, 'term_registry_meta.json');
reg = jsondecode(fileread(file));
terms = reg.terms;
if isstruct(terms)
    terms = num2cell(reshape(terms, 1, []));
end
terms = reshape(terms, 1, []);
terms{end+1} = struct('name', 'millivolt', 'node', extraNode(), ...
    'definition', 'added for testTermSharedNames', 'status', 'decided', ...
    'obsolete', false, 'number_unit', false, 'canonical_unit', false, ...
    'factor', false, 'equivalent', {{}}, 'synonyms', {{}});
reg.terms = terms;
fid = fopen(file, 'w');
if fid < 0
    error('testTermSharedNames:write', 'cannot write %s', file);
end
fwrite(fid, unicode2native(jsonencode(reg), 'UTF-8'));
fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
end
