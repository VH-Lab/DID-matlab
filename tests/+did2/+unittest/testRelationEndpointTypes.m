function tests = testRelationEndpointTypes
%TESTRELATIONENDPOINTTYPES A relation's endpoints have entity types its
%   did-schema relation_bindings row allows (VH-Lab/DID-matlab#642):
%   did2.build.checkRelationEndpoints (behind strictMode
%   'RelationEndpointTypes', ARMED by default since did-schema
%   did_v2_go_forward_class_audit.md [relation endpoints checked on build],
%   Jess Haley, 2026-12-15), run by did2.build.directedRelation /
%   undirectedRelation when handed 'Endpoints', the shared check
%   did2.validate.relationEndpointTypes, and the REPORT-ONLY corpus census
%   did2.validate.relationEndpoints. Built from constructed bodies against a
%   stub registry, so it runs on any schema checkout.
%
%   Run with:
%       results = runtests('did2.unittest.testRelationEndpointTypes');
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.prior = did2.schema.cache.strictMode('RelationEndpointTypes');
end

function teardown(testCase)
did2.schema.cache.strictMode('RelationEndpointTypes', testCase.TestData.prior);
end

% ===================== the default ==========================================

function testTheSwitchIsARMEDByDefault(testCase)
% [relation endpoints checked on build] (Jess Haley, 2026-12-15) arms it by
% default, as RequiredDependencies, NonVacuousFields and TermRegistry
% (envFlagIsOff): unset and a typo leave it armed, only 0/false/no/off
% disarms it. This replaces the test that it was DISARMED by default.
prev = getenv('DID_ENFORCE_RELATION_ENDPOINT_TYPES');
testCase.addTeardown(@() setenv('DID_ENFORCE_RELATION_ENDPOINT_TYPES', prev));
testCase.addTeardown(@() did2.schema.cache.strictMode('-reset'));
setenv('DID_ENFORCE_RELATION_ENDPOINT_TYPES', '');
did2.schema.cache.strictMode('-reset');
verifyTrue(testCase, did2.schema.cache.strictMode('RelationEndpointTypes'), ...
    'RelationEndpointTypes must be ARMED after a reset');
setenv('DID_ENFORCE_RELATION_ENDPOINT_TYPES', 'onn');
did2.schema.cache.strictMode('-reset');
verifyTrue(testCase, did2.schema.cache.strictMode('RelationEndpointTypes'), ...
    'a typo must leave it armed');
setenv('DID_ENFORCE_RELATION_ENDPOINT_TYPES', '0');
did2.schema.cache.strictMode('-reset');
verifyFalse(testCase, did2.schema.cache.strictMode('RelationEndpointTypes'), ...
    'DID_ENFORCE_RELATION_ENDPOINT_TYPES=0 must disarm it');
end

function testDisarmedARelationThatViolatesPasses(testCase)
did2.schema.cache.strictMode('RelationEndpointTypes', false);
[rel, ends] = epochIsPartOfSession();
did2.build.checkRelationEndpoints(rel, ends, 'SchemaCache', stubCache());
verifyTrue(testCase, true, 'disarmed, nothing is refused');
end

% ===================== did2.build runs it when handed the endpoints ========

function testBuilderRefusesAViolatingRelationWhenArmed(testCase)
% [relation endpoints checked on build]: did2.build.directedRelation, handed
% the endpoint documents, refuses a relation whose child type its row does
% not allow. Read against the schema checked out (its `member of` row:
% RO:0002350, parent types Group and software; a Data Set is not a child
% type).
did2.schema.cache.strictMode('RelationEndpointTypes', true);
[child, grp, rel] = memberOfFixture('NCIT:C47824', 'Data Set');
verifyError(testCase, @() did2.build.directedRelation('c1', 'g1', rel, ...
    'SessionId', 's', 'Validate', false, 'Endpoints', {child, grp}), ...
    'did2:validation:relationEndpointType');
end

function testBuilderAcceptsAConformingRelationWhenArmed(testCase)
% a recording epoch `member of` a Group ([an epoch can be a group member])
did2.schema.cache.strictMode('RelationEndpointTypes', true);
[child, grp, rel] = memberOfFixture('EMPTY:0000383', 'recording epoch');
doc = did2.build.directedRelation('c1', 'g1', rel, ...
    'SessionId', 's', 'Validate', false, 'Endpoints', {child, grp});
verifyNotEmpty(testCase, doc);
end

function testBuilderWithNoEndpointsChecksNothing(testCase)
% ids only: nothing is at hand, so nothing is refused, armed or not
did2.schema.cache.strictMode('RelationEndpointTypes', true);
[~, ~, rel] = memberOfFixture('NCIT:C47824', 'Data Set');
doc = did2.build.directedRelation('c1', 'g1', rel, 'SessionId', 's', 'Validate', false);
verifyNotEmpty(testCase, doc);
end

function testBuilderDisarmedRefusesNothing(testCase)
did2.schema.cache.strictMode('RelationEndpointTypes', false);
[child, grp, rel] = memberOfFixture('NCIT:C47824', 'Data Set');
doc = did2.build.directedRelation('c1', 'g1', rel, ...
    'SessionId', 's', 'Validate', false, 'Endpoints', {child, grp});
verifyNotEmpty(testCase, doc);
end

function testUndirectedBuilderRefusesAViolatingRelationWhenArmed(testCase)
% owl:sameAs relates entities (the checked-out schema's row: relatum_types
% ['entity'], or relatum_classes ['entity'] once the columns are split,
% did-schema#685); a chemical is not one
did2.schema.cache.strictMode('RelationEndpointTypes', true);
x = ent('x', 'COB:0000022', 'organism');
z = nonEntity('z', 'chemical');
verifyError(testCase, @() did2.build.undirectedRelation({'x', 'z'}, ...
    did2.build.term('owl:sameAs', 'sameAs'), 'SessionId', 's', 'Validate', false, ...
    'Endpoints', {x, z}), 'did2:validation:relationEndpointType');
end

% ===================== refused, accepted, unconstrained =====================

function testRefusedWithTheRelationAndBothTypes(testCase)
% The issue's example: epoch -> schema:isPartOf -> session, where the row
% allows child types Session and Study only, and parent types Study and Data
% Set only, so both ends are refused.
did2.schema.cache.strictMode('RelationEndpointTypes', true);
[rel, ends] = epochIsPartOfSession();
verifyError(testCase, ...
    @() did2.build.checkRelationEndpoints(rel, ends, 'SchemaCache', stubCache()), ...
    'did2:validation:relationEndpointType');
try
    did2.build.checkRelationEndpoints(rel, ends, 'SchemaCache', stubCache());
catch err
    verifySubstring(testCase, err.message, 'schema:isPartOf');
    verifySubstring(testCase, err.message, '"recording epoch"');
    verifySubstring(testCase, err.message, '"Session"');
end
r = did2.validate.relationEndpointTypes(rel, ends, 'SchemaCache', stubCache());
verifyEqual(testCase, r.status, 'violating');
verifyEqual(testCase, r.type_pair, 'recording epoch -> Session');
verifyEqual(testCase, {r.violations.role}, {'child', 'parent'});
end

function testAcceptedWhenBothEndsAreAllowed(testCase)
% matched BY NODE: the session's stored name differs from the registry's
did2.schema.cache.strictMode('RelationEndpointTypes', true);
sess = ent('s1', 'NCIT:C67447', 'experimental session');
ds = ent('d1', 'NCIT:C47824', 'Data Set');
rel = directed('r1', 's1', 'd1', 'schema:isPartOf', 'isPartOf');
did2.build.checkRelationEndpoints(rel, {sess, ds}, 'SchemaCache', stubCache());
r = did2.validate.relationEndpointTypes(rel, {sess, ds}, 'SchemaCache', stubCache());
verifyEqual(testCase, r.status, 'conforming');
verifyEqual(testCase, r.type_pair, 'Session -> Data Set');
end

function testUnconstrainedRowRefusesNothing(testCase)
% prov:wasDerivedFrom has child_types [] and parent_types []
did2.schema.cache.strictMode('RelationEndpointTypes', true);
a = ent('a', 'NCIT:C47824', 'Data Set');
b = nonEntity('b', 'chemical');
rel = directed('r2', 'a', 'b', 'prov:wasDerivedFrom', 'wasDerivedFrom');
did2.build.checkRelationEndpoints(rel, {a, b}, 'SchemaCache', stubCache());
r = did2.validate.relationEndpointTypes(rel, {a, b}, 'SchemaCache', stubCache());
verifyEqual(testCase, r.status, 'unconstrained');
end

% ===================== what a listed type matches ===========================

function testEntityMeansAnyEntityAndAClassNameMatchesTheClass(testCase)
did2.schema.cache.strictMode('RelationEndpointTypes', true);
% undirected sameAs: relatum_types ['entity']
x = ent('x', 'COB:0000022', 'organism');
y = ent('y', 'NCIT:C25190', 'Person');
u = undirected('u1', {'x', 'y'}, 'owl:sameAs', 'sameAs');
r = did2.validate.relationEndpointTypes(u, {x, y}, 'SchemaCache', stubCache());
verifyEqual(testCase, r.status, 'conforming');
z = nonEntity('z', 'chemical');
u2 = undirected('u2', {'x', 'z'}, 'owl:sameAs', 'sameAs');
verifyError(testCase, ...
    @() did2.build.checkRelationEndpoints(u2, {x, z}, 'SchemaCache', stubCache()), ...
    'did2:validation:relationEndpointType');
% subjectOf: child ['entity', 'formulation'] -- a class name matches the class
f = nonEntity('f', 'formulation');
p = ent('p', 'OBI:0000272', 'protocol');
rel = directed('r3', 'f', 'p', 'schema:subjectOf', 'subjectOf');
r = did2.validate.relationEndpointTypes(rel, {f, p}, 'SchemaCache', stubCache());
verifyEqual(testCase, r.status, 'conforming');
end

function testAnEndpointNotGivenIsNotChecked(testCase)
% the child is not among the endpoints; the parent (a Data Set) is allowed
did2.schema.cache.strictMode('RelationEndpointTypes', true);
ds = ent('d1', 'NCIT:C47824', 'Data Set');
rel = directed('r4', 'e1', 'd1', 'schema:isPartOf', 'isPartOf');
did2.build.checkRelationEndpoints(rel, {ds}, 'SchemaCache', stubCache());
r = did2.validate.relationEndpointTypes(rel, {ds}, 'SchemaCache', stubCache());
verifyEqual(testCase, r.status, 'endpoint_missing');
verifyEqual(testCase, r.type_pair, '(not in batch) -> Data Set');
end

function testFlatLayoutIsReadToo(testCase)
% did-schema #414: a flat document keeps its fields at the top level
did2.schema.cache.strictMode('RelationEndpointTypes', true);
[rel, ends] = epochIsPartOfSession();
rel = flatten(rel, 'directed_relation');
ends = cellfun(@(e) flatten(e, 'entity'), ends, 'UniformOutput', false);
verifyError(testCase, ...
    @() did2.build.checkRelationEndpoints(rel, ends, 'SchemaCache', stubCache()), ...
    'did2:validation:relationEndpointType');
end

% ===================== a handle column (D1) =================================
% Decided by Jess Haley, 2026-12-27 [one consistency batch] (did-schema
% did_v2_go_forward_class_audit.md; the 2026-12-27 v2 schema review's D1;
% VH-Lab/DID-matlab#750): did-schema gives entity_type_bindings and
% relation_bindings a `handle` column. DID-matlab reads it first (siblings
% first), so the tables can then change.

function testARowWithNoHandleReadsAsBefore(testCase)
% the stub has no handle column: every row's handle is ''
rules = did2.validate.relationEndpointRules(stubCache());
verifyNotEmpty(testCase, rules.rows);
verifyTrue(testCase, all(cellfun(@isempty, {rules.rows.handle})));
verifyEqual(testCase, sort(rules.type_node.keys()), ...
    sort({'session', 'data set', 'study', 'protocol', 'organism', 'person'}));
end

function testATypeListNamingAHandleMatchesByNode(testCase)
% a parent list naming the type by its handle ('dataset'), on a registry
% whose entity row has that handle, matches the Data Set by node
did2.schema.cache.strictMode('RelationEndpointTypes', true);
c = handleCache({'session'}, {'dataset'});
sess = ent('s1', 'NCIT:C67447', 'Session');
ds = ent('d1', 'NCIT:C47824', 'Data Set');
rel = directed('r1', 's1', 'd1', 'schema:isPartOf', 'isPartOf');
did2.build.checkRelationEndpoints(rel, {sess, ds}, 'SchemaCache', c);
r = did2.validate.relationEndpointTypes(rel, {sess, ds}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'conforming');
% the type is still reported in the registry's own spelling
verifyEqual(testCase, r.type_pair, 'Session -> Data Set');
end

function testAHandleStillRefusesAnotherType(testCase)
did2.schema.cache.strictMode('RelationEndpointTypes', true);
c = handleCache({'session'}, {'dataset'});
e1 = ent('e1', 'EMPTY:0000999', 'recording epoch');
ds = ent('d1', 'NCIT:C47824', 'Data Set');
rel = directed('r1', 'e1', 'd1', 'schema:isPartOf', 'isPartOf');
verifyError(testCase, ...
    @() did2.build.checkRelationEndpoints(rel, {e1, ds}, 'SchemaCache', c), ...
    'did2:validation:relationEndpointType');
end

function testANodelessRelationNamedByItsHandleFindsItsRow(testCase)
% a relation stored with no node and its handle as name ('included_in')
% finds the row whose `handle` is that
c = handleCache({'Session'}, {'Data Set'});
sess = ent('s1', 'NCIT:C67447', 'Session');
ds = ent('d1', 'NCIT:C47824', 'Data Set');
rel = directed('r1', 's1', 'd1', '', 'included_in');
r = did2.validate.relationEndpointTypes(rel, {sess, ds}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'conforming');
% without the handle column it has no row, as before
r = did2.validate.relationEndpointTypes(rel, {sess, ds}, 'SchemaCache', stubCache());
verifyEqual(testCase, r.status, 'no_row');
end

% ===================== the census ===========================================

% ===================== the split columns (D1) ==============================
% Decided by Jess Haley, 2026-12-27 [one consistency batch] (the 2026-12-27 v2
% schema review's D1; VH-Lab/DID-matlab#750); the column names
% `<side>_entity_types` / `<side>_classes`, with entity types listed by
% handle, are the builder's choice of 2026-12-28. Both the old `<side>_types`
% and the split columns are read while the schema switches.
% UNVERIFIED: written without MATLAB.

function testTheSplitEntityTypeColumnsAreRead(testCase)
did2.schema.cache.strictMode('RelationEndpointTypes', true);
c = splitCache({'session'}, {}, {'dataset'}, {});
sess = ent('s1', 'NCIT:C67447', 'Session');
ds = ent('d1', 'NCIT:C47824', 'Data Set');
rel = directed('r1', 's1', 'd1', 'schema:isPartOf', 'isPartOf');
r = did2.validate.relationEndpointTypes(rel, {sess, ds}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'conforming');
did2.build.checkRelationEndpoints(rel, {sess, ds}, 'SchemaCache', c);
% another entity type is refused, and the message lists the split column
org = ent('o1', 'COB:0000022', 'organism');
bad = directed('r2', 'o1', 'd1', 'schema:isPartOf', 'isPartOf');
r = did2.validate.relationEndpointTypes(bad, {org, ds}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'violating');
verifySubstring(testCase, r.message, 'session');
verifyEqual(testCase, r.violations(1).allowed, {'session'});
verifyError(testCase, @() did2.build.checkRelationEndpoints(bad, {org, ds}, 'SchemaCache', c), ...
    'did2:validation:relationEndpointType');
end

function testAnEntityTypeEntryMatchesOnlyAnEntity(testCase)
% `protocol` in the entity-type column is an entity's type, never a class:
% a document of class `protocol` that is not an entity is refused; in the
% class column it is the class, and is allowed
p = nonEntity('p', 'protocol');
pr = ent('pr', 'OBI:0000272', 'protocol');
rel = directed('r1', 'p', 'pr', 'schema:subjectOf', 'subjectOf');
asType = splitCache3({'protocol'}, {}, {}, {});
r = did2.validate.relationEndpointTypes(rel, {p, pr}, 'SchemaCache', asType);
verifyEqual(testCase, r.status, 'violating');
asClass = splitCache3({}, {'protocol'}, {}, {});
r = did2.validate.relationEndpointTypes(rel, {p, pr}, 'SchemaCache', asClass);
verifyEqual(testCase, r.status, 'conforming');
end

function testAClassEntryMatchesOnlyTheChain(testCase)
% `protocol` in the class column is not an entity of type protocol
pr = ent('pr', 'OBI:0000272', 'protocol');
pub = ent('pub', 'NCIT:C25190', 'Person');
rel = directed('r1', 'pr', 'pub', 'schema:subjectOf', 'subjectOf');
r = did2.validate.relationEndpointTypes(rel, {pr, pub}, ...
    'SchemaCache', splitCache3({}, {'protocol'}, {}, {}));
verifyEqual(testCase, r.status, 'violating');
% `entity` in the class column is any entity
r = did2.validate.relationEndpointTypes(rel, {pr, pub}, ...
    'SchemaCache', splitCache3({}, {'entity'}, {}, {}));
verifyEqual(testCase, r.status, 'conforming');
end

function testAHandleTheRegistryRowsLackIsReadFromTheVocabulary(testCase)
% the stub's entity rows carry labels only ('Data Set'): `dataset` is read
% through did2.build.vocabulary('entity_type', 'dataset'), by node
ds = ent('d1', 'NCIT:C47824', 'Data Set');
sess = ent('s1', 'NCIT:C67447', 'Session');
rel = directed('r1', 's1', 'd1', 'schema:isPartOf', 'isPartOf');
c = stubCache();
rb = c.bindingRegistry.relation_bindings;
rb{1}.child_types = [];
rb{1}.parent_types = [];
rb{1}.parent_entity_types = {'dataset'};
c.bindingRegistry.relation_bindings = rb;
r = did2.validate.relationEndpointTypes(rel, {sess, ds}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'conforming');
other = ent('d2', 'NCIT:C63536', 'Study');
rel2 = directed('r2', 's1', 'd2', 'schema:isPartOf', 'isPartOf');
r = did2.validate.relationEndpointTypes(rel2, {sess, other}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'violating');
end

function testTheOldAndTheSplitColumnsAreReadTogether(testCase)
% a row mid-switch: the old list allows Study, the split column session
c = stubCache();
rb = c.bindingRegistry.relation_bindings;
rb{1}.child_types = {'Study'};
rb{1}.parent_types = [];
rb{1}.child_entity_types = {'session'};
c.bindingRegistry.relation_bindings = rb;
ds = ent('d1', 'NCIT:C47824', 'Data Set');
for e = {ent('s1', 'NCIT:C67447', 'Session'), ent('s1', 'NCIT:C63536', 'Study')}
    rel = directed('r1', 's1', 'd1', 'schema:isPartOf', 'isPartOf');
    r = did2.validate.relationEndpointTypes(rel, {e{1}, ds}, 'SchemaCache', c);
    verifyEqual(testCase, r.status, 'conforming', r.type_pair);
end
org = ent('s1', 'COB:0000022', 'organism');
r = did2.validate.relationEndpointTypes(directed('r1', 's1', 'd1', 'schema:isPartOf', ...
    'isPartOf'), {org, ds}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'violating');
verifyEqual(testCase, r.violations(1).allowed, {'Study', 'session'});
end

function testASideIsUnconstrainedOnlyWhenEveryListIsEmpty(testCase)
c = splitCache({}, {}, {}, {});
sess = ent('s1', 'NCIT:C67447', 'Session');
org = ent('o1', 'COB:0000022', 'organism');
rel = directed('r1', 'o1', 's1', 'schema:isPartOf', 'isPartOf');
r = did2.validate.relationEndpointTypes(rel, {org, sess}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'unconstrained');
c = splitCache({}, {'entity'}, {}, {});
r = did2.validate.relationEndpointTypes(rel, {org, sess}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'conforming');
end

function testTheUndirectedSplitColumnsAreRead(testCase)
c = stubCache();
rb = c.bindingRegistry.relation_bindings;
rb{4}.relatum_types = [];
rb{4}.relatum_entity_types = {'organism'};
c.bindingRegistry.relation_bindings = rb;
x = ent('x', 'COB:0000022', 'organism');
y = ent('y', 'COB:0000022', 'organism');
z = ent('z', 'NCIT:C25190', 'Person');
r = did2.validate.relationEndpointTypes(undirected('u1', {'x', 'y'}, 'owl:sameAs', 'sameAs'), ...
    {x, y}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'conforming');
r = did2.validate.relationEndpointTypes(undirected('u2', {'x', 'z'}, 'owl:sameAs', 'sameAs'), ...
    {x, z}, 'SchemaCache', c);
verifyEqual(testCase, r.status, 'violating');
verifySubstring(testCase, r.message, 'organism');
end

function testCensusCountsByRelationAndTypePairDenominatorFirst(testCase)
% REPORT ONLY: it counts with the switch armed or not and raises nothing.
did2.schema.cache.strictMode('RelationEndpointTypes', true);
[bad1, eps1] = epochIsPartOfSession();
e2 = ent('e2', 'EMPTY:0000999', 'recording epoch');
bad2 = directed('rb2', 'e2', 's1', 'schema:isPartOf', 'isPartOf');
ds = ent('d1', 'NCIT:C47824', 'Data Set');
good = directed('rg', 's1', 'd1', 'schema:isPartOf', 'isPartOf');
free = directed('rf', 'e1', 'd1', 'prov:wasDerivedFrom', 'wasDerivedFrom');
dangling = directed('rd', 'nope', 'd1', 'schema:isPartOf', 'isPartOf');
norow = directed('rn', 'e1', 's1', 'EMPTY:0000001', 'made up');
docs = [{bad1, bad2, good, free, dangling, norow, e2, ds}, eps1];
rep = did2.validate.relationEndpoints(docs, 'SchemaCache', stubCache());
verifyEqual(testCase, rep.docs_inspected, 10);
verifyEqual(testCase, rep.relations_inspected, 6);
verifyEqual(testCase, [rep.relations_without_row, rep.relations_unconstrained, ...
    rep.relations_endpoint_missing, rep.relations_conforming, ...
    rep.relations_violating], [1 1 1 1 2]);
verifyEqual(testCase, numel(rep.by_relation_type_pair), 1);
row = rep.by_relation_type_pair(1);
verifyEqual(testCase, row.relation_node, 'schema:isPartOf');
verifyEqual(testCase, row.type_pair, 'recording epoch -> Session');
verifyEqual(testCase, row.count, 2);
verifyEqual(testCase, sort(row.example_ids), {'r1', 'rb2'});
verifyEqual(testCase, rep.without_row_terms(1).relation_node, 'EMPTY:0000001');
verifyFalse(testCase, rep.registry_unavailable);
end

function testCensusWithNoRegistryMeasuresNothing(testCase)
[rel, ends] = epochIsPartOfSession();
rep = did2.validate.relationEndpoints([{rel}, ends], ...
    'SchemaCache', struct('bindingRegistry', struct()));
verifyTrue(testCase, rep.registry_unavailable);
verifyEqual(testCase, rep.relations_inspected, 1);
verifyEqual(testCase, rep.relations_violating, 0);
verifyEqual(testCase, rep.relations_without_row, 1);
end

% ---- fixtures -------------------------------------------------------------

function [child, grp, rel] = memberOfFixture(childNode, childName)
child = ent('c1', childNode, childName);
grp = ent('g1', 'NCIT:C43359', 'Group');
rel = did2.build.term('RO:0002350', 'member of');
end

function c = stubCache()
% rows copied from did-schema binding_registry_meta.json (relation_bindings
% and entity_type_bindings); a cell, as jsondecode returns rows of unlike shape
rb = { ...
    struct('relation', struct('node', 'schema:isPartOf', 'name', 'isPartOf'), ...
        'class', 'directed_relation', 'child_types', {{'Session'; 'Study'}}, ...
        'parent_types', {{'Study'; 'Data Set'}}), ...
    struct('relation', struct('node', 'prov:wasDerivedFrom', 'name', 'wasDerivedFrom'), ...
        'class', 'directed_relation', 'child_types', {[]}, 'parent_types', {[]}), ...
    struct('relation', struct('node', 'schema:subjectOf', 'name', 'subjectOf'), ...
        'class', 'directed_relation', 'child_types', {{'entity'; 'formulation'}}, ...
        'parent_types', {{'protocol'; 'publication'; 'software'}}), ...
    struct('relation', struct('node', 'owl:sameAs', 'name', 'sameAs'), ...
        'class', 'undirected_relation', 'relatum_types', {{'entity'}})};
et = struct('type', {'Session', 'Data Set', 'Study', 'protocol', 'organism', 'Person'}, ...
    'node', {'NCIT:C67447', 'NCIT:C47824', 'NCIT:C63536', 'OBI:0000272', ...
             'COB:0000022', 'NCIT:C25190'});
c = struct('bindingRegistry', struct('relation_bindings', {rb}, ...
    'entity_type_bindings', et));
end

function c = splitCache(childEnt, childCls, parentEnt, parentCls)
% the stub registry with the handle column (handleCache), its isPartOf row
% giving only the split columns ([] in the old ones)
c = handleCache({}, {});
rb = c.bindingRegistry.relation_bindings;
rb{1}.child_types = [];
rb{1}.parent_types = [];
rb{1}.child_entity_types = childEnt;
rb{1}.child_classes = childCls;
rb{1}.parent_entity_types = parentEnt;
rb{1}.parent_classes = parentCls;
c.bindingRegistry.relation_bindings = rb;
end

function c = splitCache3(childEnt, childCls, parentEnt, parentCls)
% as splitCache, on the subjectOf row (the stub's third)
c = handleCache({}, {});
rb = c.bindingRegistry.relation_bindings;
rb{3}.child_types = [];
rb{3}.parent_types = [];
rb{3}.child_entity_types = childEnt;
rb{3}.child_classes = childCls;
rb{3}.parent_entity_types = parentEnt;
rb{3}.parent_classes = parentCls;
c.bindingRegistry.relation_bindings = rb;
end

function c = handleCache(childTypes, parentTypes)
% the stub registry with a `handle` column on the isPartOf row and on every
% entity type row (the did2.build.vocabulary handles), its isPartOf row
% allowing CHILDTYPES -> PARENTTYPES
c = stubCache();
rb = c.bindingRegistry.relation_bindings;
rb{1}.handle = 'included_in';
rb{1}.child_types = childTypes(:);
rb{1}.parent_types = parentTypes(:);
c.bindingRegistry.relation_bindings = rb;
et = c.bindingRegistry.entity_type_bindings;
handles = {'session', 'dataset', 'study', 'protocol', 'organism', 'person'};
for k = 1:numel(et)
    et(k).handle = handles{k};
end
c.bindingRegistry.entity_type_bindings = et;
end

function [rel, ends] = epochIsPartOfSession()
e1 = ent('e1', 'EMPTY:0000999', 'recording epoch');
s1 = ent('s1', 'NCIT:C67447', 'Session');
rel = directed('r1', 'e1', 's1', 'schema:isPartOf', 'isPartOf');
ends = {e1, s1};
end

function b = ent(id, node, name)
% a FLAT entity, as every v2 document is (UPDATED 2026-12-16: this fixture
% was a nested v2 body, `base` and `entity` blocks, a shape [no nested v2
% governs stored documents] (Jess Haley, 2026-12-15, did-schema
% did_v2_go_forward_class_audit.md) replaced; did-schema#569)
b = struct();
b.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'document', 'class_version', '1.0.0'));
b.depends_on = struct('name', {}, 'value', {});
b.id = id;
b.entity_type = struct('node', node, 'name', name);
b.name = '';
b.local_identifier = '';
end

function b = nonEntity(id, cls)
% a FLAT document of class CLS (UPDATED 2026-12-16, as ent above)
b = struct();
b.document_class = struct('class_name', cls, 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'document', 'class_version', '1.0.0'));
b.depends_on = struct('name', {}, 'value', {});
b.id = id;
end

function b = directed(id, child, parent, node, name)
b = struct();
b.document_class = struct('class_name', 'directed_relation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'relation', 'base'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
b.depends_on = struct('name', {'session_id', 'child_id', 'parent_id'}, ...
    'value', {'s', child, parent});
b.base = struct('id', id, 'session_id', 's');
b.directed_relation = struct('relation', struct('node', node, 'name', name), ...
    'order', -1);
end

function b = undirected(id, relata, node, name)
b = struct();
b.document_class = struct('class_name', 'undirected_relation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'relation', 'base'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
b.depends_on = struct('name', [{'session_id'}, repmat({'relatum_id'}, 1, numel(relata))], ...
    'value', [{'s'}, relata]);
b.base = struct('id', id, 'session_id', 's');
b.undirected_relation = struct('relation', struct('node', node, 'name', name));
end

function f = flatten(b, block)
% the flat shape: id at the top, the class block's fields at the top, no base
% (a body already flat, as ent's, is returned as it is)
if ~isfield(b, 'base')
    f = b;
    return;
end
f = struct('id', b.base.id, 'session_id', b.base.session_id, ...
    'document_class', b.document_class, 'depends_on', b.depends_on);
blk = b.(block);
for n = fieldnames(blk)'
    f.(n{1}) = blk.(n{1});
end
end
