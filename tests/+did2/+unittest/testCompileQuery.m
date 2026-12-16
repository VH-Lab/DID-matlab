function tests = testCompileQuery
% testCompileQuery - did2.database.compileQuery unit tests.
%
%   String-based smoke tests over the SQL output of the JSON1 query
%   compiler. These tests do not require mksqlite; the full integration
%   coverage (round-trip through a live SQLite database) lives in
%   did2.unittest.testSqliteDb.
%
%   Run with:
%       results = runtests('did2.unittest.testCompileQuery');

tests = functiontests(localfunctions);
end

% ---- scalar leaf operators ----

function testEmptyQueryCompilesToTrue(testCase)
[sql, params] = did2.database.compileQuery(did2.query());
verifyEqual(testCase, sql, '1=1');
verifyEqual(testCase, params, {});
end

function testExactStringUsesJsonExtract(testCase)
q = did2.query('name', 'exact_string', 'alice');
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'json_extract(body, ''$.name'')');
verifySubstring(testCase, sql, '= ?');
verifyEqual(testCase, params, {'alice'});
end

function testExactStringAnycaseLowers(testCase)
q = did2.query('name', 'exact_string_anycase', 'Alice');
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'LOWER(json_extract(body, ''$.name'')) = LOWER(?)');
verifyEqual(testCase, params, {'Alice'});
end

function testContainsStringEmitsLike(testCase)
q = did2.query('name', 'contains_string', 'lic');
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'json_extract(body, ''$.name'') LIKE ?');
verifyEqual(testCase, params, {'%lic%'});
end

function testRegexpEmitsPermissivePrefilter(testCase)
% SQLite REGEXP is a UDF that mksqlite does not register; the compiler
% emits 1=1 and relies on the in-memory post-filter for correctness.
q = did2.query('name', 'regexp', '^abc');
[sql, params] = did2.database.compileQuery(q);
verifyEqual(testCase, sql, '1=1');
verifyEqual(testCase, params, {});
end

function testNumericComparisonCastsToReal(testCase)
q = did2.query('value', 'lessthan', 10);
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'CAST(json_extract(body, ''$.value'') AS REAL) < ?');
verifyEqual(testCase, params, {10});
end

function testExactNumberScalar(testCase)
q = did2.query('value', 'exact_number', 42);
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'CAST(json_extract(body, ''$.value'') AS REAL) = ?');
verifyEqual(testCase, params, {42});
end

function testNegationOnScalarHandlesMissingPath(testCase)
% Missing path -> ~op should be true. With json_extract returning NULL on
% missing paths, the negation guard must allow NULL through.
q = did2.query('missing', '~exact_string', 'x');
[sql, ~] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'json_extract(body, ''$.missing'') IS NULL');
verifySubstring(testCase, sql, 'NOT (');
end

% ---- hasfield ----

function testSessionIdIsAnsweredFromTheSessionIndex(testCase)
% `base.session_id` compiles against the session index's rows for a carried
% did_v1 document's own base.session_id (via 'base.session_id'); the
% documents table has no session_id column, which held the field or the
% edge ([session membership is its own table], Jess Haley, 2026-12-01) --
% never against the body. UPDATED 2026-12-15: the `session_id` edges, which
% only the configuration set (did-schema 8f79be1d) declared, are no longer
% read (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
% [configuration shape removed]: "the edge half of the base.session_id
% query").
q = did2.query('base.session_id', 'exact_string', 'sid1');
[sql, params] = did2.database.compileQuery(q, 'QueryablePaths', {'base.session_id'});
verifyEqual(testCase, sql, 'documents.id IN (SELECT sm.document_id FROM session_membership sm WHERE sm.via = ''base.session_id'' AND (sm.session_id = ?))');
verifyEqual(testCase, params, {'sid1'});
verifyFalse(testCase, contains(sql, 'depends_on'), 'the session_id edge is not read');
verifyFalse(testCase, contains(sql, 'json_extract'));
verifyFalse(testCase, contains(sql, 'queryable_scalar_elem'), ...
    'a queryable base.session_id must still be answered from the session index');
end

function testSessionIdBesideAnEdgeDoesNotTakeTheIndex(testCase)
% beside a term the plan can start from, the session test is written as the
% correlated EXISTS on the session index, so the session is not walked (see
% sessionScopeFollows); alone, or beside an isa, it is the uncorrelated IN
sess = did2.query('base.session_id', 'exact_string', 'sid1');
sql = did2.database.compileQuery(did2.query('', 'depends_on', 'parent', 'id-1') & sess);
verifySubstring(testCase, sql, 'sm.document_id = documents.id AND (sm.session_id = ?)');
sql = did2.database.compileQuery(did2.query('base.id', 'exact_string', 'x') & sess, ...
    'QueryablePaths', {'base.id'});
verifySubstring(testCase, sql, 'sm.document_id = documents.id AND (sm.session_id = ?)');
sql = did2.database.compileQuery(did2.query('', 'isa', 'demoA') & sess);
verifySubstring(testCase, sql, 'documents.id IN (SELECT sm.document_id FROM session_membership sm WHERE sm.via = ''base.session_id'' AND (sm.session_id = ?))');
verifyFalse(testCase, contains(sql, 'sm.document_id = documents.id AND (sm.session_id'));
% (base.id is no such path any more: every document is flat, so it is
% always the documents.id key)
sql = did2.database.compileQuery(did2.query('name', 'exact_string', 'x') & sess);
verifyFalse(testCase, contains(sql, 'sm.document_id = documents.id AND (sm.session_id'), ...
    'a path that is not queryable is read from the body and cannot lead');
sql = did2.database.compileQuery(did2.query('', '~depends_on', 'parent', 'id-1') & sess);
verifyFalse(testCase, contains(sql, 'sm.document_id = documents.id AND (sm.session_id'), 'a negated edge cannot lead');
sql = did2.database.compileQuery(did2.query('', 'depends_on', '*', 'id-1') & sess);
verifyFalse(testCase, contains(sql, 'sm.document_id = documents.id AND (sm.session_id'), 'the wildcard edge is a correlated EXISTS');
end

function testSessionIdNegatedMatchesADocumentWithNone(testCase)
q = did2.query('base.session_id', '~exact_string', 'sid1');
[sql, params] = did2.database.compileQuery(q);
verifyEqual(testCase, sql, ...
    'NOT EXISTS (SELECT 1 FROM session_membership sm WHERE sm.via = ''base.session_id'' AND sm.document_id = documents.id AND (sm.session_id = ?))');
verifyEqual(testCase, params, {'sid1'});
end

function testSessionIdHasfieldIsTheField(testCase)
% UPDATED 2026-12-15: the field, a carried did_v1 document's own; the
% `session_id` edge half went with the configuration set ([configuration
% shape removed])
[sql, params] = did2.database.compileQuery(did2.query('base.session_id', 'hasfield'));
verifySubstring(testCase, sql, 'json_type(body, ''$.base.session_id'') IS NOT NULL');
verifyFalse(testCase, contains(sql, 'depends_on'), 'the session_id edge is not read');
verifyEmpty(testCase, params);
[sql, params] = did2.database.compileQuery(did2.query('base.session_id', '~hasfield'));
verifySubstring(testCase, sql, 'NOT (');
verifyFalse(testCase, contains(sql, 'depends_on'), 'the session_id edge is not read');
verifyEmpty(testCase, params);
end

function testSessionIdInMemoryReadsTheField(testCase)
% the recheck did2.database.sqlitedb runs over every SQL hit must agree:
% the field is read, and a `session_id` edge is not (UPDATED 2026-12-15,
% [configuration shape removed]: the alias that read the edge served only
% the configuration set, did-schema 8f79be1d)
withEdge = struct('base', struct('id', 'd1'), ...
    'depends_on', struct('name', 'session_id', 'document_id', 'sid1'));
withField = struct('base', struct('id', 'd2', 'session_id', 'sid1'), ...
    'depends_on', struct('name', {}, 'document_id', {}));
q = did2.query('base.session_id', 'exact_string', 'sid1');
verifyFalse(testCase, q.matches(withEdge));
verifyTrue(testCase, q.matches(withField));
verifyFalse(testCase, did2.query('base.session_id', 'exact_string', 'sid2').matches(withField));
verifyFalse(testCase, did2.query('base.session_id', 'hasfield').matches(withEdge));
verifyTrue(testCase, did2.query('base.session_id', 'hasfield').matches(withField));
verifyFalse(testCase, did2.query('base.session_id', '~exact_string', 'sid1').matches(withField));
% a document with neither has no session id
neither = struct('base', struct('id', 'd3'), ...
    'depends_on', struct('name', 'other_id', 'document_id', 'sid1'));
verifyFalse(testCase, q.matches(neither));
verifyFalse(testCase, did2.query('base.session_id', 'hasfield').matches(neither));
end

function testHasfieldUsesJsonType(testCase)
q = did2.query('name', 'hasfield', '');
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'json_type(body, ''$.name'') IS NOT NULL');
verifyEqual(testCase, params, {});
end

function testHasfieldNegated(testCase)
q = did2.query('missing', '~hasfield', '');
[sql, ~] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'json_type(body, ''$.missing'') IS NULL');
end

% ---- array-iteration paths ----

function testStarPathExpandsToJsonEach(testCase)
q = did2.query('axes[*].name', 'exact_string', 'x');
[sql, params] = did2.database.compileQuery(q);
% Each level is read through a CASE, so a one-entry array (which
% jsonencode writes as an OBJECT) is one element and a text value is none;
% json_each over the object itself stepped through its fields, and a text
% field then reached json_extract: "malformed JSON". The leaf is read from
% an object element only.
verifySubstring(testCase, sql, 'json_each(CASE json_type(body, ''$.axes'') WHEN ''array'' THEN json_extract(body, ''$.axes'') WHEN ''object'' THEN json_array(json(json_extract(body, ''$.axes''))) ELSE ''[]'' END) je1');
verifySubstring(testCase, sql, 'json_extract((CASE WHEN je1.type = ''object'' THEN je1.value END), ''$.name'') = ?');
verifySubstring(testCase, sql, 'EXISTS (');
verifyEqual(testCase, params, {'x'});
end

function testNestedStarPaths(testCase)
q = did2.query('multiscales[*].datasets[*].path', 'regexp', '^0/');
[sql, ~] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'json_each(CASE json_type(body, ''$.multiscales'') WHEN ''array''');
verifySubstring(testCase, sql, 'ELSE ''[]'' END) je1');
% the second level is read from an object element of the first
verifySubstring(testCase, sql, 'json_each(CASE json_type((CASE WHEN je1.type = ''object'' THEN je1.value END), ''$.datasets'') WHEN ''array''');
verifySubstring(testCase, sql, 'ELSE ''[]'' END) je2');
end

function testNegatedStarPath(testCase)
q = did2.query('axes[*].name', '~exact_string', 'x');
[sql, ~] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, '(NOT EXISTS (');
end

% ---- negation never drops a true match ----
%
% The SQL may over-approximate (the in-memory recheck makes it exact), so
% NOT of an over-approximate predicate would DROP true matches the recheck
% never sees. A negated term is compiled only from an EXACT predicate, and
% to the conservative 1=1 otherwise. Until 2026-10-21 a top-level ~regexp
% compiled to `(v IS NULL OR NOT (1=1))`, matching only documents without
% the field.

function testNegatedUnexpressibleTopLevelIsPermissive(testCase)
for q = {did2.query('value', '~regexp', '^a'), ...
         did2.query('value', '~exact_number', [1 2]), ...
         did2.query('value', '~lessthan', [1 2]), ...
         did2.query('value', '~wildcard', [char(233) '*'])}
    [sql, params] = did2.database.compileQuery(q{1});
    verifyEqual(testCase, sql, '1=1');
    verifyEqual(testCase, params, {});
end
end

function testNegatedExactStringStaysExact(testCase)
[sql, params] = did2.database.compileQuery(did2.query('name', '~exact_string', 'alice'));
verifyEqual(testCase, sql, ['(json_extract(body, ''$.name'') IS NULL OR NOT ' ...
    '(json_extract(body, ''$.name'') = ?))']);
verifyEqual(testCase, params, {'alice'});
end

function testNegatedContainsStringIsCaseSensitiveAndTyped(testCase)
% LIKE ignores ASCII case and reads % and _ as wildcards, so NOT LIKE
% dropped 'Alpha' from ~contains_string 'alp'; the negation is built from
% instr (literal, case-sensitive, as strfind) on a text value.
[sql, params] = did2.database.compileQuery(did2.query('value', '~contains_string', 'alp'));
verifySubstring(testCase, sql, 'json_type(body, ''$.value'') = ''text''');
verifySubstring(testCase, sql, 'instr(json_extract(body, ''$.value''), ?) > 0');
verifyFalse(testCase, contains(sql, 'LIKE'));
verifyEqual(testCase, params, {'alp'});
end

function testNegatedNumericComparisonIsTyped(testCase)
% CAST('45' AS REAL) is 45, a text value the evaluator never compares.
[sql, params] = did2.database.compileQuery(did2.query('value', '~lessthan', 10));
verifySubstring(testCase, sql, 'json_type(body, ''$.value'') IN (''integer'', ''real'')');
verifyEqual(testCase, params, {10});
end

function testNegatedUnexpressibleElsewhereIsPermissive(testCase)
% the json_each, sidecar, scalar-sidecar and session-column routes alike
verifyEqual(testCase, did2.database.compileQuery( ...
    did2.query('axes[*].name', '~regexp', '^a')), '1=1');
verifyEqual(testCase, did2.database.compileQuery( ...
    did2.query('axes[*].unit', '~regexp', '^u'), ...
    'QueryableArrayPaths', {'axes[*].unit'}), '1=1');
verifyEqual(testCase, did2.database.compileQuery( ...
    did2.query('name', '~regexp', '^a'), ...
    'QueryablePaths', struct('path', {'name'}, 'affinity', {'TEXT'})), '1=1');
verifyEqual(testCase, did2.database.compileQuery( ...
    did2.query('base.session_id', '~regexp', '^s')), '1=1');
verifyEqual(testCase, did2.database.compileQuery( ...
    did2.query('tags', '~hasmember', 5)), '1=1');
% a [*] with no leaf: a number may sit in a numeric array, which the
% evaluator's [*] does not iterate
verifyEqual(testCase, did2.database.compileQuery( ...
    did2.query('tags[*]', '~exact_number', 5)), '1=1');
end

function testNegatedExactElsewhereStaysExact(testCase)
[sql, ~] = did2.database.compileQuery(did2.query('axes[*].name', '~exact_string', 'x'));
verifySubstring(testCase, sql, '(NOT EXISTS (');
[sql, ~] = did2.database.compileQuery(did2.query('axes[*].unit', '~exact_string', 'um'), ...
    'QueryableArrayPaths', {'axes[*].unit'});
verifySubstring(testCase, sql, '(NOT EXISTS (SELECT 1 FROM queryable_array_elem qae');
[sql, ~] = did2.database.compileQuery(did2.query('tags', '~hasmember', 'green'));
verifySubstring(testCase, sql, '(NOT EXISTS (');
end

function testHasanysubfieldExactReadsAnObjectAsOneElement(testCase)
q = did2.query('axes', 'hasanysubfield_exact_string', {'name', 'unit'}, {'x', 'deg'});
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'json_each(CASE json_type(body, ''$.axes'')');
verifySubstring(testCase, sql, ['json_extract((CASE WHEN je.type = ''object'' THEN je.value END), ' ...
    '''$.name'') = ?']);
verifyEqual(testCase, params, {'x', 'deg'});
end

% ---- isa & depends_on ----

function testIsaUsesSuperclassesTable(testCase)
q = did2.query('', 'isa', 'demoA');
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'FROM superclasses sc');
verifySubstring(testCase, sql, 'sc.classname = ?');
verifyEqual(testCase, params, {'demoA'});
end

function testIsaLeadsOnlyWhenItsClassIsSmall(testCase)
% with the class and session counts (did2.database.sqlitedb gives them) an
% isa with nothing else to start from leads when its class holds at most 1/8
% of the session: the uncorrelated IN, and the session test written as the
% correlated EXISTS; otherwise, without the counts, negated, or beside a term that
% leads, the SQL is what it was
counts = containers.Map({'small', 'big'}, {10, 500});
opts = {'ClassCount', @(c) counts(c), 'SessionCount', @(s) 1000};
sess = did2.query('base.session_id', 'exact_string', 'sid1');
small = did2.query('', 'isa', 'small');
big = did2.query('', 'isa', 'big');
[sql, params] = did2.database.compileQuery(small & sess, opts{:});
verifySubstring(testCase, sql, 'documents.id IN (SELECT sc.doc_id FROM superclasses sc WHERE sc.classname = ?)');
verifySubstring(testCase, sql, 'sm.document_id = documents.id AND (sm.session_id = ?)');
verifyEqual(testCase, params, {'small', 'sid1'});   % the index's rows
sql = did2.database.compileQuery((small | small) & sess, opts{:});
verifyEqual(testCase, numel(strfind(sql, 'IN (SELECT sc.doc_id')), 2);
verifySubstring(testCase, sql, 'sm.document_id = documents.id AND (sm.session_id = ?)');
% only the cheaper of two leads
sql = did2.database.compileQuery(big & small & sess, opts{:});
verifyEqual(testCase, numel(strfind(sql, 'IN (SELECT sc.doc_id')), 1);
verifySubstring(testCase, sql, 'EXISTS (SELECT 1 FROM superclasses sc');
for q = {big & sess, (small | big) & sess, did2.query('', '~isa', 'small') & sess, ...
        small & did2.query('', 'depends_on', 'parent', 'id-1') & sess}
    sql = did2.database.compileQuery(q{1}, opts{:});
    verifyFalse(testCase, contains(sql, 'IN (SELECT sc.doc_id'), sql);
end
sql = did2.database.compileQuery(big & sess, opts{:});
verifyFalse(testCase, contains(sql, 'sm.document_id = documents.id AND (sm.session_id'), sql);
% without the counts: unchanged
sql = did2.database.compileQuery(small & sess);
verifyFalse(testCase, contains(sql, 'IN (SELECT sc.doc_id'), sql);
verifyFalse(testCase, contains(sql, 'sm.document_id = documents.id AND (sm.session_id'), sql);
end

function testAnOrBesideATermInABranchDoesNotLead(testCase)
% NDI's element class assertion search has the shape
% ((isa assertion | isa subject_assertion) & isa term) | isa term_assertion.
% Its first branch holds an `or` beside another term, which SQLite cannot
% start from: written to lead, the search was a SCAN of every document with
% the session index switched off (VH-Lab/NDI-matlab#1266, run 45938163468).
% Such an `or` neither leads nor counts toward its `or`'s cost; the other
% term of the branch may lead, and the SQL is otherwise what it was.
counts = containers.Map({'a', 'sa', 'term', 'ta', 'big1', 'big2', 'small'}, ...
    {10, 0, 500, 0, 400, 400, 10});
opts = {'ClassCount', @(c) counts(c), 'SessionCount', @(s) 1000};
sess = did2.query('base.session_id', 'exact_string', 'sid1');
isa_ = @(c) did2.query('', 'isa', c);
% the small `or` shares its branch with a big isa: nothing leads
q = (((isa_('a') | isa_('sa')) & isa_('term')) | isa_('ta')) & sess;
sql = did2.database.compileQuery(q, opts{:});
verifyFalse(testCase, contains(sql, 'IN (SELECT sc.doc_id'), sql);
verifyFalse(testCase, contains(sql, 'sm.document_id = documents.id AND (sm.session_id'), sql);
verifyEqual(testCase, sql, did2.database.compileQuery(q));
% the small isa beside a big `or` leads its branch; the `or` keeps EXISTS
q = (((isa_('big1') | isa_('big2')) & isa_('small')) | isa_('ta')) & sess;
[sql, params] = did2.database.compileQuery(q, opts{:});
verifyEqual(testCase, numel(strfind(sql, 'IN (SELECT sc.doc_id')), 2, sql);
verifyEqual(testCase, numel(strfind(sql, 'EXISTS (SELECT 1 FROM superclasses sc')), 2, sql);
verifySubstring(testCase, sql, 'sm.document_id = documents.id AND (sm.session_id = ?)');
verifyEqual(testCase, params, {'big1', 'big2', 'small', 'ta', 'sid1'});
% an `or` alone in its branch is flattened by SQLite, and still leads
q = ((isa_('a') | isa_('sa')) | isa_('ta')) & sess;
sql = did2.database.compileQuery(q, opts{:});
verifyEqual(testCase, numel(strfind(sql, 'IN (SELECT sc.doc_id')), 3, sql);
% at the top of the search an `or` beside other terms still leads
q = (isa_('a') | isa_('ta')) & isa_('term') & sess;
sql = did2.database.compileQuery(q, opts{:});
verifyEqual(testCase, numel(strfind(sql, 'IN (SELECT sc.doc_id')), 2, sql);
end

function testIsaNegated(testCase)
q = did2.query('', '~isa', 'demoA');
[sql, ~] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, '(NOT EXISTS');
end

function testDependsOnUsesSidecar(testCase)
q = did2.query('', 'depends_on', 'parent', 'id-1');
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'FROM depends_on d');
verifySubstring(testCase, sql, 'd.name = ?');
verifySubstring(testCase, sql, 'd.document_id = ?');
verifyEqual(testCase, params, {'parent', 'id-1'});
% a named edge is an uncorrelated IN, so SQLite can start from the
% depends_on(name, document_id) index instead of scanning documents
verifySubstring(testCase, sql, 'documents.id IN (SELECT d.doc_id FROM depends_on d');
verifyEmpty(testCase, strfind(sql, 'd.doc_id = documents.id'), 'not correlated');
end

function testDependsOnNegatedIsNotIn(testCase)
q = did2.query('', '~depends_on', 'parent', 'id-1');
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, '(documents.id NOT IN (SELECT d.doc_id FROM depends_on d');
verifyEqual(testCase, params, {'parent', 'id-1'});
end

function testDependsOnWildcard(testCase)
q = did2.query('', 'depends_on', '*', 'id-1');
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'd.document_id = ?');
% No `d.name = ?` clause when the wildcard is in effect.
verifyEmpty(testCase, regexp(sql, 'd\.name\s*=\s*\?', 'once'));
verifyEqual(testCase, params, {'id-1'});
end

function testDependsOnAListIsOneJsonParameter(testCase)
q = did2.query('', 'depends_on', 'parent', {'id-1', 'id-2', 'id-3'});
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'd.document_id IN (SELECT value FROM json_each(?))');
verifyEqual(testCase, params, {'parent', '["id-1","id-2","id-3"]'}, ...
    'one bound value whatever the length (SQLite allows 999)');
[sql, params] = did2.database.compileQuery(did2.query('', 'depends_on', 'parent', {'id-1'}));
verifySubstring(testCase, sql, 'd.document_id = ?');
verifyEqual(testCase, params, {'parent', 'id-1'});
end

function testDependsOnAQueryIsASubquery(testCase)
inner = did2.query('name', 'exact_string', 'peptone');
q = did2.query('', 'depends_on', 'ingredient', inner);
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'd.document_id IN (SELECT id FROM documents WHERE ');
verifySubstring(testCase, sql, 'json_extract(body, ''$.name'')');
verifyEqual(testCase, params, {'ingredient', 'peptone'});
% negated, an over-approximate target would drop true matches: 1=1
[sql, params] = did2.database.compileQuery(did2.query('', '~depends_on', 'ingredient', inner));
verifyEqual(testCase, sql, '1=1');
verifyEqual(testCase, params, {});
end

function testWildcardIsLikeWithEscapes(testCase)
q = did2.query('name', 'wildcard', 'CB*');
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'LIKE ? ESCAPE ''\''');
verifyEqual(testCase, params, {'CB%'});
% SQL's own wildcards are literal in a pattern; '\*' is a literal star
verifyEqual(testCase, did2.query.wildcardToLike('a_b%c*d\*e'), 'a\_b\%c%d*e');
verifyEqual(testCase, did2.query.wildcardToLike('*elegans*'), '%elegans%');
verifyEqual(testCase, did2.query.wildcardToRegexp('N2*'), '^N2.*$');
verifyEqual(testCase, did2.query.wildcardToRegexp('a.b\*'), '^a\.b\*$');
end

function testWildcardMatchesInMemory(testCase)
d = struct('name', 'Caenorhabditis elegans');
m = @(p) matches(did2.query('name', 'wildcard', p), d);
verifyTrue(testCase, m('*elegans'));
verifyTrue(testCase, m('caenorhabditis*'), 'case is ignored');
verifyTrue(testCase, m('*'));
verifyFalse(testCase, m('elegans'), 'the whole value must match');
verifyFalse(testCase, m('*elegans\*'), 'a literal star');
verifyTrue(testCase, matches(did2.query('name', '~wildcard', 'N*'), d));
end

% ---- hasmember & friends ----

function testHasmemberUsesJsonEach(testCase)
q = did2.query('tags', 'hasmember', 'green');
[sql, params] = did2.database.compileQuery(q);
% A text value is one candidate (json_each rejects bare text as malformed
% JSON), an array its entries, anything else none; only a text entry
% equals a text target, as in the evaluator.
verifySubstring(testCase, sql, 'json_each(CASE json_type(body, ''$.tags'') WHEN ''array'' THEN json_extract(body, ''$.tags'') WHEN ''text'' THEN json_array(json_extract(body, ''$.tags'')) ELSE ''[]'' END) jm');
verifySubstring(testCase, sql, 'jm.type = ''text'' AND jm.value = ?');
verifyEqual(testCase, params, {'green'});
end

function testHasanysubfieldContainsStringRewritesToStarPath(testCase)
q = did2.query('items', 'hasanysubfield_contains_string', 'note', 'tasty');
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, 'json_each(CASE json_type(body, ''$.items'')');
verifySubstring(testCase, sql, 'json_extract((CASE WHEN je1.type = ''object'' THEN je1.value END), ''$.note'') LIKE ?');
verifyEqual(testCase, params, {'%tasty%'});
end

% ---- composition ----

function testAndConcatenatesWithAND(testCase)
q = and( ...
    did2.query('name', 'exact_string', 'alice'), ...
    did2.query('', 'isa', 'demoA'));
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, ') AND (');
verifyEqual(testCase, params, {'alice', 'demoA'});
end

function testOrEmitsTwoBranches(testCase)
q = or( ...
    did2.query('name', 'exact_string', 'alice'), ...
    did2.query('name', 'exact_string', 'bob'));
[sql, params] = did2.database.compileQuery(q);
verifySubstring(testCase, sql, ') OR (');
verifyEqual(testCase, params, {'alice', 'bob'});
end

% ---- helpers ----

function verifySubstring(testCase, haystack, needle)
testCase.verifyTrue(contains(haystack, needle), ...
    sprintf('Expected "%s" to contain "%s".', haystack, needle));
end

% ---- step 4: routing queryable scalars to queryable_scalar_elem ----

function testScalarLeafRoutesToScalarSidecar(testCase)
% A queryable path is answered from queryable_scalar_elem, starting from
% its (path, value) index; with the affinity known, in that column.
q = did2.query('name', 'exact_string', 'alice');
[sql, params] = did2.database.compileQuery(q, ...
    'QueryablePaths', struct('path', {'name'}, 'affinity', {'TEXT'}));
verifySubstring(testCase, sql, ...
    'documents.id IN (SELECT qse.doc_id FROM queryable_scalar_elem qse WHERE qse.path = ? AND qse.value_text = ?)');
testCase.verifyFalse(contains(sql, 'json_extract'));
verifyEqual(testCase, params, {'name', 'alice'});
end

function testScalarSidecarColumnFollowsAffinity(testCase)
q = did2.query('size', 'greaterthan', 3);
[sql, ~] = did2.database.compileQuery(q, ...
    'QueryablePaths', struct('path', {'size'}, 'affinity', {'REAL'}));
verifySubstring(testCase, sql, 'CAST(qse.value_num AS REAL) > ?');
[sql, ~] = did2.database.compileQuery(q, 'QueryablePaths', {'size'});
verifySubstring(testCase, sql, 'COALESCE(qse.value_text, qse.value_num, qse.value_raw)');
end

function testScalarLeafFallsBackForUnqueryablePath(testCase)
% A path not in the set falls back to json_extract.
q = did2.query('value', 'exact_string', 'a1');
[sql, ~] = did2.database.compileQuery(q, ...
    'QueryablePaths', {'name'});
verifySubstring(testCase, sql, 'json_extract(body, ''$.value'')');
end

function testAnEmptyTextTargetOnAQueryablePathReadsTheBody(testCase)
% An empty value is not found in queryable_scalar_elem (DID-matlab #413), so
% a text operator an empty value satisfies reads the body; a non-empty
% target, and a wildcard (which matches no empty value), still use the index.
paths = struct('path', {'value'}, 'affinity', {'TEXT'});
targets = {{'exact_string', ''}, {'~exact_string', ''}, {'exact_string_anycase', ''}, ...
    {'~exact_string_anycase', ''}};
for k = 1:numel(targets)
    q = did2.query('value', targets{k}{1}, targets{k}{2});
    sql = did2.database.compileQuery(q, 'QueryablePaths', paths);
    verifySubstring(testCase, sql, 'json_extract(body, ''$.value'')');
    testCase.verifyFalse(contains(sql, 'queryable_scalar_elem'), ...
        sprintf('%s ''%s'' read the scalar sidecar', targets{k}{1}, targets{k}{2}));
end
sql = did2.database.compileQuery(did2.query('value', 'exact_string', 'a'), ...
    'QueryablePaths', paths);
verifySubstring(testCase, sql, 'queryable_scalar_elem');
sql = did2.database.compileQuery(did2.query('value', 'wildcard', '*'), ...
    'QueryablePaths', paths);
verifySubstring(testCase, sql, 'queryable_scalar_elem');
end

function testNegationOfAQueryableScalarIsNotIn(testCase)
% A document without the value must match the negation, as it did with
% `(column IS NULL OR NOT ...)`: NOT IN over the rows that do match.
q = did2.query('name', '~exact_string', 'alice');
[sql, ~] = did2.database.compileQuery(q, ...
    'QueryablePaths', struct('path', {'name'}, 'affinity', {'TEXT'}));
verifySubstring(testCase, sql, '(documents.id NOT IN (SELECT qse.doc_id FROM queryable_scalar_elem qse');
end

function testHasfieldNotAffectedByQueryablePaths(testCase)
% `hasfield` is a presence check: it must read json_type, not the
% generated column (which would also be NULL for a JSON null value).
q = did2.query('name', 'hasfield', '');
[sql, ~] = did2.database.compileQuery(q, ...
    'QueryablePaths', {'name'});
verifySubstring(testCase, sql, 'json_type(body, ''$.name'')');
end

function testStarPathIgnoresQueryablePaths(testCase)
% The scalar QueryablePaths set is for non-`[*]` paths only. With no
% QueryableArrayPaths supplied, `[*]`-bearing paths still expand to
% json_each, regardless of what's listed in QueryablePaths.
q = did2.query('axes[*].name', 'exact_string', 'x');
[sql, ~] = did2.database.compileQuery(q, ...
    'QueryablePaths', {'axes[*].name', 'name'});
verifySubstring(testCase, sql, 'json_each(CASE json_type(body, ''$.axes'')');
end

% ---- step 5: routing [*] paths to queryable_array_elem ----

function testIndexedStarPathRoutesToSidecar(testCase)
% With the path in QueryableArrayPaths, the compiler should emit an
% EXISTS over queryable_array_elem (qae) instead of a json_each
% expansion. The path string is bound first, then the predicate target.
q = did2.query('axes[*].unit', 'exact_string', 'um');
[sql, params] = did2.database.compileQuery(q, ...
    'QueryableArrayPaths', {'axes[*].unit'});
verifySubstring(testCase, sql, 'FROM queryable_array_elem qae');
verifySubstring(testCase, sql, 'qae.doc_id = documents.id');
verifySubstring(testCase, sql, 'qae.path = ?');
verifySubstring(testCase, sql, 'qae.value_text = ?');
testCase.verifyFalse(contains(sql, 'json_each'));
verifyEqual(testCase, params, {'axes[*].unit', 'um'});
end

function testIndexedStarPathFallsBackForUnknownPath(testCase)
% A `[*]` path not present in QueryableArrayPaths should still use the
% json_each fallback.
q = did2.query('axes[*].name', 'exact_string', 'x');
[sql, ~] = did2.database.compileQuery(q, ...
    'QueryableArrayPaths', {'axes[*].unit'});
verifySubstring(testCase, sql, 'json_each(CASE json_type(body, ''$.axes'')');
testCase.verifyFalse(contains(sql, 'queryable_array_elem'));
end

function testIndexedStarNegationFlipsToNotExists(testCase)
% Negated leaf becomes NOT EXISTS, which also matches docs with no
% sidecar rows at this path (preserving the in-memory rule that an
% unresolvable path under `~op` matches).
q = did2.query('axes[*].unit', '~exact_string', 'um');
[sql, ~] = did2.database.compileQuery(q, ...
    'QueryableArrayPaths', {'axes[*].unit'});
verifySubstring(testCase, sql, '(NOT EXISTS');
verifySubstring(testCase, sql, 'queryable_array_elem qae');
end

function testIndexedStarNumericAffinityUsesValueNum(testCase)
% A REAL/INTEGER-affinity path lands on qae.value_num rather than
% qae.value_text.
arrayDefs = struct( ...
    'path', 'axes[*].size', 'affinity', 'INTEGER', ...
    'declaringClass', 'demoArray', 'parentField', 'axes', ...
    'parentPath', 'axes', 'subField', 'size', 'type', 'integer');
q = did2.query('axes[*].size', 'lessthan', 100);
[sql, params] = did2.database.compileQuery(q, ...
    'QueryableArrayPaths', arrayDefs);
verifySubstring(testCase, sql, 'queryable_array_elem qae');
verifySubstring(testCase, sql, 'CAST(qae.value_num AS REAL) < ?');
verifyEqual(testCase, params, {'axes[*].size', 100});
end

function testIndexedStarRegexpReadsTheBody(testCase)
% A positive regexp used to go to the sidecar (`qae.path = ? AND 1=1`),
% but the sidecar keeps no row for an element whose leaf is empty, and a
% regexp may match an empty value: the document would be DROPPED. An
% operator no empty leaf satisfies still uses the sidecar; the others read
% the body through json_each (changed 2026-10-21).
q = did2.query('axes[*].unit', 'regexp', '^um');
[sql, params] = did2.database.compileQuery(q, ...
    'QueryableArrayPaths', {'axes[*].unit'});
testCase.verifyFalse(contains(sql, 'queryable_array_elem'));
verifySubstring(testCase, sql, 'json_each(CASE json_type(body, ''$.axes'')');
verifyEqual(testCase, params, {});
q = did2.query('axes[*].unit', 'exact_string', '');
sql = did2.database.compileQuery(q, 'QueryableArrayPaths', {'axes[*].unit'});
testCase.verifyFalse(contains(sql, 'queryable_array_elem'), ...
    'exact_string of an empty text matches an empty leaf, which has no sidecar row');
end

% ---- path maps built once (did2.database.queryablePathMaps) ----

function testPrebuiltPathMapsCompileTheSameSql(testCase)
% did2.database.sqlitedb builds the path -> affinity maps once and passes
% them; the SQL must be the one the struct / cellstr inputs give.
scalars = struct('path', {'name', 'size'}, 'affinity', {'TEXT', 'REAL'});
arrays = struct('path', {'depends_on[*].name'}, 'affinity', {'TEXT'});
q = did2.query('name', 'exact_string', 'alice') & ...
    did2.query('size', 'lessthan', 3);
[sql1, p1] = did2.database.compileQuery(q, 'QueryablePaths', scalars, ...
    'QueryableArrayPaths', arrays);
[sm, am] = did2.database.queryablePathMaps(scalars, arrays);
verifyClass(testCase, sm, 'containers.Map');
verifyClass(testCase, am, 'containers.Map');
[sql2, p2] = did2.database.compileQuery(q, 'QueryablePaths', sm, ...
    'QueryableArrayPaths', am);
verifyEqual(testCase, sql2, sql1);
verifyEqual(testCase, p2, p1);
[sm2, am2] = did2.database.queryablePathMaps(sm, am);
verifyTrue(testCase, sm2 == sm && am2 == am, 'a map is passed through, not rebuilt');
end
