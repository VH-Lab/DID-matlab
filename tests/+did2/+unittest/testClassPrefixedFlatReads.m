function tests = testClassPrefixedFlatReads
%TESTCLASSPREFIXEDFLATREADS The switch-window read aliases are gone: a FLAT
%   document is read by its own paths only.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-03 [class-prefixed reads through the switch window]:
%   "during the switch window, did2.document/get('<class>.<field>') and
%   DID-matlab queries also read a flat document's top-level <field> when
%   <class> is in the document's class chain, read-only, as [base.id read
%   through the switch window] does for the id; it is removed with the
%   switch (step 10), after which only the flat path (`variable`,
%   `local_identifier`) is read." The switch closed (did-schema #555,
%   DID-matlab #648/#650/#651, NDI-matlab #1407); did-schema#556 lists the
%   reads this file used to assert. It now asserts their absence (inverted
%   2026-12-13, as the line says, not weakened): until then it asserted
%   that get, did2.query and compileQuery read '<class>.<field>' from a flat
%   document's top-level <field>, and `base.id` from its `id`.
%
%   The documents are plain structs in the two shapes (no schema is loaded).
%   The tests check that
%     - a did_v1-shaped (nested) document reads its block as stored;
%     - a flat document's '<class>.<field>' is NOT read from the top level,
%       in get, in did2.query or in compileQuery, and `base.id` is NOT read
%       from `id`; the flat path reads it;
%     - a top-level field named like a class (a kind cell) is read
%       literally, as always;
%     - set() writes the literal path.
%
%   Run with:  results = runtests('did2.unittest.testClassPrefixedFlatReads');

tests = functiontests(localfunctions);
end

% ===================== nested: read as stored =================================

function testNestedDocumentReadsItsBlock(testCase)
d = did2.document(nestedEntity());
verifyEqual(testCase, d.get('entity.local_identifier'), 'mouse 7');
verifyEqual(testCase, d.get('entity.type.node'), 'NCBITaxon:10090');
verifyEqual(testCase, d.get('base.id'), 'nested_id_0001');
verifyTrue(testCase, did2.query('entity.local_identifier', 'exact_string', 'mouse 7').matches(d));
end

function testNestedDocumentWithoutTheBlockStillErrors(testCase)
s = nestedEntity();
s = rmfield(s, 'entity');
s.local_identifier = 'top level';
d = did2.document(s);
verifyError(testCase, @() d.get('entity.local_identifier'), 'did2:document:missingField');
verifyFalse(testCase, did2.query('entity.local_identifier', 'hasfield').matches(d));
end

% ===================== flat: only its own paths ===============================

function testFlatGetDoesNotReadThroughAChainClass(testCase)
d = did2.document(flatEntity());
verifyError(testCase, @() d.get('entity.local_identifier'), 'did2:document:missingField');
verifyError(testCase, @() d.get('entity.type.node'), 'did2:document:missingField');
verifyError(testCase, @() d.get('base.name'), 'did2:document:missingField');
verifyError(testCase, @() d.get('base.id'), 'did2:document:missingField');
verifyEqual(testCase, d.get('local_identifier'), 'mouse 7');          % the flat path
verifyEqual(testCase, d.get('type.node'), 'NCBITaxon:10090');
verifyEqual(testCase, d.get('name'), 'm7');
verifyEqual(testCase, d.get('id'), 'flat_id_0001');
verifyEqual(testCase, did2.document.idOf(d), 'flat_id_0001');         % either shape
end

function testFlatQueryDoesNotReadThroughAChainClass(testCase)
d = did2.document(flatEntity());
verifyFalse(testCase, did2.query('entity.local_identifier', 'exact_string', 'mouse 7').matches(d));
verifyTrue(testCase, did2.query('entity.local_identifier', '~exact_string', 'mouse 7').matches(d));
verifyFalse(testCase, did2.query('entity.local_identifier', 'hasfield').matches(d));
verifyFalse(testCase, did2.query('base.name', 'contains_string', 'm').matches(d));
verifyFalse(testCase, did2.query('base.id', 'exact_string', 'flat_id_0001').matches(d));
verifyEmpty(testCase, did2.query.resolvePath(d.toStruct(), 'entity.local_identifier'));
verifyTrue(testCase, did2.query('local_identifier', 'exact_string', 'mouse 7').matches(d));
verifyTrue(testCase, did2.query('tags[*]', 'exact_string', 'b').matches(d));
verifyTrue(testCase, did2.query('id', 'exact_string', 'flat_id_0001').matches(d));
end

function testAStatementIsReadByItsFlatPaths(testCase)
d = did2.document(flatTermAssertion());
verifyError(testCase, @() d.get('statement.variable.name'), 'did2:document:missingField');
verifyError(testCase, @() d.get('value.external'), 'did2:document:missingField');
verifyFalse(testCase, did2.query('statement.variable.name', 'exact_string', 'species').matches(d));
verifyEqual(testCase, d.get('variable.name'), 'species');
verifyEqual(testCase, d.get('external'), false);
verifyTrue(testCase, did2.query('variable.name', 'exact_string', 'species').matches(d));
end

function testAFieldNamedLikeAClassIsReadLiterally(testCase)
% the kind cell `term` of a term statement is a top-level field named for the
% `term` class: 'term.<x>' reads inside the cell
d = did2.document(flatTermAssertion());
verifyEqual(testCase, d.get('term.node'), 'NCBITaxon:10090');
verifyError(testCase, @() d.get('term.value'), 'did2:document:missingField');
verifyFalse(testCase, did2.query('term.value', 'hasfield').matches(d));
end

function testAHasAnyElementElementReadsItsOwnPaths(testCase)
s = flatEntity();
s.items = struct('id', {'e1', 'e2'}, 'local_identifier', {'x', 'y'});
q = did2.query('items', 'hasanyelement', did2.query('entity.local_identifier', 'exact_string', 'x'));
verifyFalse(testCase, q.matches(did2.document(s)));
q = did2.query('items', 'hasanyelement', did2.query('local_identifier', 'exact_string', 'x'));
verifyTrue(testCase, q.matches(did2.document(s)));
end

% ===================== write path =============================================

function testSetWritesTheLiteralPath(testCase)
d = did2.document(flatEntity());
d = d.set('entity.local_identifier', 'written');
p = d.toStruct();
verifyEqual(testCase, p.local_identifier, 'mouse 7');       % the top-level field is untouched
verifyEqual(testCase, p.entity.local_identifier, 'written');% set wrote what it was told
verifyEqual(testCase, d.get('entity.local_identifier'), 'written');
end

% ===================== compileQuery ===========================================

function testCompileQueryCompilesAClassPrefixedPathAsWritten(testCase)
q = did2.query('entity.local_identifier', 'exact_string', 'mouse 7');
[sqlFlat, pFlat] = did2.database.compileQuery(q);
verifySubstring(testCase, sqlFlat, '$.entity.local_identifier');
verifyFalse(testCase, contains(sqlFlat, '$.local_identifier'));
verifyFalse(testCase, contains(sqlFlat, 'sc.classname'));
verifyFalse(testCase, any(cellfun(@(x) ischar(x) && strcmp(x, 'entity'), pFlat)));
verifyEqual(testCase, numel(pFlat), sum(sqlFlat == '?'));
% negated: compiled as any other path (not the 1=1 of the window)
sqlNeg = did2.database.compileQuery(did2.query('entity.local_identifier', ...
    '~exact_string', 'mouse 7'));
verifyFalse(testCase, contains(sqlNeg, 'sc.classname'));
% base.id and id: documents.id, each on its own shape
sqlId = did2.database.compileQuery(did2.query('base.id', 'exact_string', 'x'));
verifySubstring(testCase, sqlId, 'documents.id');
verifySubstring(testCase, sqlId, '$.base.id');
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
