function tests = testClassPrefixedFlatReads
%TESTCLASSPREFIXEDFLATREADS did2.document/get('<class>.<field>') and did2.query
%   read a FLAT document's top-level <field> when <class> is in its class
%   chain, read-only, through the flat-layout switch window.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-03 [class-prefixed reads through the switch window]
%   (did-schema#414): "during the flat-layout switch window,
%   did2.document/get('<class>.<field>') and DID-matlab queries also read a
%   flat document's top-level <field> when <class> is in the document's class
%   chain (its class or a superclass), read-only, exactly as the already-built
%   [base.id read through the switch window] does for base.id -> id; it is
%   removed with the switch (step 10). On a nested document nothing changes."
%   REMOVE THIS FILE WITH THE SWITCH (step 10).
%
%   The documents are plain structs in the two shapes (no schema is loaded:
%   the read uses only the document's own header). The tests check that
%     - a nested document reads exactly as before (its block, or the
%       missing-field error when it has none);
%     - a flat document reads '<class>.<field>' (and deeper paths) from the
%       top level for its class and every superclass, in get and in query;
%     - a class not in the chain is not read, nor is a hasanyelement element,
%       and a top-level field named like a class (a kind cell) is read
%       literally;
%     - set() still writes the literal path;
%     - did2.database.compileQuery ('Flat') compiles the same read as an
%       inexact `or`, and nothing changes without 'Flat'.
%
%   Run with:  results = runtests('did2.unittest.testClassPrefixedFlatReads');

tests = functiontests(localfunctions);
end

% ===================== nested: unchanged =====================================

function testNestedDocumentReadsItsBlock(testCase)
d = did2.document(nestedEntity());
verifyEqual(testCase, d.get('entity.local_identifier'), 'mouse 7');
verifyEqual(testCase, d.get('entity.type.node'), 'NCBITaxon:10090');
verifyEqual(testCase, d.get('base.id'), 'nested_id_0001');
verifyTrue(testCase, did2.query('entity.local_identifier', 'exact_string', 'mouse 7').matches(d));
end

function testNestedDocumentWithoutTheBlockStillErrors(testCase)
% `entity` is in the chain, the block is absent, and there is a top-level
% field of that name: a nested document (it has `base`) is never aliased
s = nestedEntity();
s = rmfield(s, 'entity');
s.local_identifier = 'top level';
d = did2.document(s);
verifyError(testCase, @() d.get('entity.local_identifier'), 'did2:document:missingField');
verifyFalse(testCase, did2.query('entity.local_identifier', 'hasfield').matches(d));
verifyEqual(testCase, did2.document.classPrefixedRest(s, 'entity.local_identifier'), '');
end

% ===================== flat: read through a chain class =======================

function testFlatGetReadsTheTopLevelFieldOfAChainClass(testCase)
d = did2.document(flatEntity());
verifyEqual(testCase, d.get('entity.local_identifier'), 'mouse 7');   % its class
verifyEqual(testCase, d.get('entity.type.node'), 'NCBITaxon:10090');  % a deeper path
verifyEqual(testCase, d.get('entity.type'), struct('node', 'NCBITaxon:10090', 'name', 'Mus musculus'));
verifyEqual(testCase, d.get('base.name'), 'm7');                      % a superclass
verifyEqual(testCase, d.get('base.id'), 'flat_id_0001');              % the base.id alias, unchanged
verifyEqual(testCase, d.get('local_identifier'), 'mouse 7');          % the flat path, unchanged
end

function testFlatQueryReadsTheTopLevelFieldOfAChainClass(testCase)
d = did2.document(flatEntity());
verifyTrue(testCase, did2.query('entity.local_identifier', 'exact_string', 'mouse 7').matches(d));
verifyFalse(testCase, did2.query('entity.local_identifier', 'exact_string', 'mouse 8').matches(d));
verifyTrue(testCase, did2.query('entity.local_identifier', '~exact_string', 'mouse 8').matches(d));
verifyTrue(testCase, did2.query('entity.type.node', 'exact_string', 'NCBITaxon:10090').matches(d));
verifyTrue(testCase, did2.query('entity.local_identifier', 'hasfield').matches(d));
verifyTrue(testCase, did2.query('base.name', 'contains_string', 'm').matches(d));
verifyTrue(testCase, did2.query('entity.tags[*]', 'exact_string', 'b').matches(d));
verifyEqual(testCase, did2.query.resolvePath(d.toStruct(), 'entity.local_identifier'), {'mouse 7'});
end

function testAStatementReadsItsDirectionAndKindChain(testCase)
% statement.variable (abstract superclass) and value.external (the kind's
% superclass) on a flat term assertion
d = did2.document(flatTermAssertion());
verifyEqual(testCase, d.get('statement.variable.name'), 'species');
verifyEqual(testCase, d.get('assertion.variable.node'), 'EMPTY:0000001');
verifyEqual(testCase, d.get('value.external'), false);
verifyTrue(testCase, did2.query('statement.variable.name', 'exact_string', 'species').matches(d));
end

% ===================== not read ===============================================

function testAClassNotInTheChainIsNotRead(testCase)
d = did2.document(flatEntity());
verifyError(testCase, @() d.get('statement.local_identifier'), 'did2:document:missingField');
verifyError(testCase, @() d.get('observation.local_identifier'), 'did2:document:missingField');
verifyFalse(testCase, did2.query('statement.local_identifier', 'exact_string', 'mouse 7').matches(d));
verifyFalse(testCase, did2.query('statement.local_identifier', 'hasfield').matches(d));
verifyEqual(testCase, did2.document.classPrefixedRest(d, 'statement.local_identifier'), '');
end

function testAFieldNamedLikeAClassIsReadLiterally(testCase)
% the kind cell `term` of a term statement is a top-level field named for the
% `term` class: 'term.<x>' reads inside the cell, as before, and is never
% re-read as a top-level <x>. 'term.value' (the nested kind block's `value`)
% is therefore NOT mapped to the cell: the decision does not cover it.
d = did2.document(flatTermAssertion());
verifyEqual(testCase, d.get('term.node'), 'NCBITaxon:10090');
verifyEqual(testCase, did2.document.classPrefixedRest(d, 'term.node'), '');
verifyError(testCase, @() d.get('term.value'), 'did2:document:missingField');
verifyFalse(testCase, did2.query('term.value', 'hasfield').matches(d));
end

function testAHasAnyElementElementIsNotAliased(testCase)
% an element has no document_class: its paths are its own
s = flatEntity();
s.items = struct('id', {'e1', 'e2'}, 'local_identifier', {'x', 'y'});
q = did2.query('items', 'hasanyelement', did2.query('entity.local_identifier', 'exact_string', 'x'));
verifyFalse(testCase, q.matches(did2.document(s)));
q = did2.query('items', 'hasanyelement', did2.query('local_identifier', 'exact_string', 'x'));
verifyTrue(testCase, q.matches(did2.document(s)));
end

function testOtherPathsAreNotAliased(testCase)
s = flatEntity();
verifyEqual(testCase, did2.document.classPrefixedRest(s, 'local_identifier'), '');   % no class segment
verifyEqual(testCase, did2.document.classPrefixedRest(s, 'entity.'), '');
verifyEqual(testCase, did2.document.classPrefixedRest(s, '.local_identifier'), '');
verifyEqual(testCase, did2.document.classPrefixedRest(s, 'entity[*].local_identifier'), '');
verifyEqual(testCase, did2.document.classPrefixedRest(s, 'entity.local_identifier'), 'local_identifier');
verifyEqual(testCase, did2.document.classPrefixedRest(rmfield(s, 'id'), 'entity.local_identifier'), '');
end

% ===================== write path: unaffected =================================

function testSetWritesTheLiteralPath(testCase)
d = did2.document(flatEntity());
d = d.set('entity.local_identifier', 'written');
p = d.toStruct();
verifyEqual(testCase, p.local_identifier, 'mouse 7');       % the top-level field is untouched
verifyEqual(testCase, p.entity.local_identifier, 'written');% set wrote what it was told
% the document now has a field named `entity`, so the block path reads it
verifyEqual(testCase, d.get('entity.local_identifier'), 'written');
end

% ===================== compileQuery ===========================================

function testCompileQueryReadsTheRestOnAFlatDatabase(testCase)
q = did2.query('entity.local_identifier', 'exact_string', 'mouse 7');
[sqlFlat, pFlat, exactFlat] = did2.database.compileQuery(q, 'Flat', true);
verifySubstring(testCase, sqlFlat, '$.entity.local_identifier');
verifySubstring(testCase, sqlFlat, '$.local_identifier');
verifySubstring(testCase, sqlFlat, ' OR ');
verifySubstring(testCase, sqlFlat, 'sc.classname = ?');
verifyTrue(testCase, any(cellfun(@(x) ischar(x) && strcmp(x, 'entity'), pFlat)));
verifyEqual(testCase, numel(pFlat), sum(sqlFlat == '?'));
verifyFalse(testCase, exactFlat);
% negated: left to the recheck
[sqlNeg, ~, exactNeg] = did2.database.compileQuery(did2.query('entity.local_identifier', ...
    '~exact_string', 'mouse 7'), 'Flat', true);
verifyEqual(testCase, sqlNeg, '1=1');
verifyFalse(testCase, exactNeg);
end

function testCompileQueryIsUnchangedWhenNestedOrNotAClass(testCase)
q = did2.query('entity.local_identifier', 'exact_string', 'mouse 7');
sqlNested = did2.database.compileQuery(q);
verifyFalse(testCase, contains(sqlNested, '$.local_identifier'));
verifyFalse(testCase, contains(sqlNested, 'sc.classname'));
% a first segment no stored chain holds is compiled as written
present = containers.Map({'base', 'demoA'}, {true, true});
[sqlFlat, ~] = did2.database.compileQuery(q, 'Flat', true, 'PresentClasses', present);
verifyFalse(testCase, contains(sqlFlat, '$.local_identifier'));
% base.id keeps its own compile (documents.id)
sqlId = did2.database.compileQuery(did2.query('base.id', 'exact_string', 'x'), 'Flat', true);
verifySubstring(testCase, sqlId, 'documents.id');
verifyFalse(testCase, contains(sqlId, 'sc.classname'));
end

% ===================== helpers ================================================

function s = nestedEntity()
s = struct();
s.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
s.depends_on = struct('name', {}, 'value', {});
s.base = struct('id', 'nested_id_0001', 'name', 'm7');
s.entity = struct('type', struct('node', 'NCBITaxon:10090', 'name', 'Mus musculus'), ...
    'local_identifier', 'mouse 7', 'tags', {{'a'; 'b'}});
end

function s = flatEntity()
n = nestedEntity();
s = struct();
s.document_class = n.document_class;
s.depends_on = n.depends_on;
s.id = 'flat_id_0001';
s.name = 'm7';
s.type = n.entity.type;
s.local_identifier = n.entity.local_identifier;
s.tags = n.entity.tags;
end

function s = flatTermAssertion()
s = struct();
s.document_class = struct('class_name', 'assertion', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'statement', 'value', 'term'}, ...
        'class_version', {'1.0.0', '1.0.0', '1.0.0', '1.0.0'}));
s.depends_on = struct('name', {'entity_id'}, 'value', {'flat_id_0001'});
s.id = 'flat_id_0002';
s.variable = struct('node', 'EMPTY:0000001', 'name', 'species');
s.external = false;
s.term = struct('node', 'NCBITaxon:10090', 'name', 'Mus musculus');
end
