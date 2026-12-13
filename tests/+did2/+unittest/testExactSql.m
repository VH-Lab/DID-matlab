function tests = testExactSql
% testExactSql - which queries skip the in-memory recheck, and that skipping it changes nothing.
%
%   did2.database.compileQuery reports a query EXACT when every term
%   compiles to SQL that matches a stored document exactly when the
%   in-memory evaluator (did2.query) does; did2.database.sqlitedb then skips
%   the recheck. For every operator counted exact, and for the ones that are
%   not, these tests check:
%     1. the exactness compileQuery reports (testHookIsExact);
%     2. the search WITHOUT the recheck returns exactly what the search
%        WITH it returns (testHookAlwaysRecheck), and what the evaluator
%        matches over the same documents.
%   The documents include the shapes an exact term must not be fooled by:
%   a missing field, an empty value, a value differing only in case, a
%   subclass, an edge by `document_id` and by the v1 `value` spelling, two
%   edges of one name, and a did_v1 document stored without validation that
%   holds a NUMBER in a text path (always rechecked).
%
%   Filtered out if mksqlite is not on the MATLAB path.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
if isempty(which('mksqlite'))
    assumeFail(testCase, 'mksqlite is not on the MATLAB path; skipping the v2 SQLite tests.');
end
thisDir = fileparts(mfilename('fullpath'));
did2.schema.cache.setSchemaPath(fullfile(fileparts(thisDir), 'fixtures', 'schema_minimal'));
end

function teardownOnce(~)
did2.schema.cache.resetSingleton();
end

function setup(testCase)
testCase.TestData.tmpFile = [tempname() '.sqlite'];
db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
a1 = demoA('a1', 'sessA', 'alpha');
a2 = demoA('a2', 'sessA', 'Alpha');
a3 = demoA('a3', 'sessB', '');
a4 = did2.document.blank('demoA');            % no value set
a4 = a4.set('session_id', 'sessB');
a4 = a4.set('name', 'a4');
b1 = did2.document.blank('demoB');
b1 = b1.set('session_id', 'sessA');
b1 = b1.set('name', 'b1');
b1 = b1.set('value', 'alpha');
b1 = b1.set('value_b', 'beta');
c1 = demoC('c1', 'sessA', {'item1', did2.document.idOf(a1); 'item2', did2.document.idOf(a2)});
c2 = demoC('c2', 'sessA', {'item1', did2.document.idOf(a2); 'item2', did2.document.idOf(a1); ...
    'item3', did2.document.idOf(a3)});
c3 = demoC('c3', 'sessB', {'item1', did2.document.idOf(a3); 'item2', did2.document.idOf(a3)});
docs = {a1, a2, a3, a4, b1, c1, c2, c3};
db.add(docs(1:5));
db.add(docs(6:8), 'Validate', false);   % edges set directly, as testSqliteDb does
% a did_v1 document, stored without validation, with a NUMBER where the
% schema declares text, and its edge in the v1 `value` spelling
v1 = struct('document_class', struct('class_name', 'demoC', 'class_version', '1.0.0', ...
    'schema_version', 'did_v1', 'superclasses', struct('class_name', 'base')), ...
    'base', struct('id', 'v1doc_0000000000000001', 'session_id', 'sessA', 'name', 'v1', ...
        'datestamp', '2026-11-06T00:00:00.000Z', 'creation_timestamp', '2026-11-06T00:00:00.000Z'), ...
    'demoC', struct('value', 5), ...
    'depends_on', struct('name', {'item1', 'item2'}, 'value', {did2.document.idOf(a1), did2.document.idOf(a3)}));
v1doc = did2.document(v1);
db.add({v1doc}, 'Validate', false);
testCase.TestData.docs = [docs, {v1doc}];
testCase.TestData.ids = struct('a1', did2.document.idOf(a1), 'a2', did2.document.idOf(a2), ...
    'a3', did2.document.idOf(a3));
end

function teardown(testCase)
try
    testCase.TestData.db.close();
catch
end
if isfile(testCase.TestData.tmpFile)
    delete(testCase.TestData.tmpFile);
end
end

% ---- helpers ----

function doc = demoA(name, sess, value)
doc = did2.document.blank('demoA');
doc = doc.set('session_id', sess);
doc = doc.set('name', name);
doc = doc.set('value', value);
end

function doc = demoC(name, sess, edges)
doc = did2.document.blank('demoC');
doc = doc.set('session_id', sess);
doc = doc.set('name', name);
doc = doc.set('value', name);
doc = doc.set('depends_on', struct('name', edges(:, 1)', 'document_id', edges(:, 2)'));
end

function names = check(testCase, q, expectExact)
% exactness as expected; the search with and without the recheck agree with
% each other and with the evaluator
db = testCase.TestData.db;
verifyEqual(testCase, db.testHookIsExact(q), expectExact, 'exactness');
db.testHookAlwaysRecheck(false);
fast = namesOf(db.search(q));
db.testHookAlwaysRecheck(true);
checked = namesOf(db.search(q));
db.testHookAlwaysRecheck(false);
expected = {};
for k = 1:numel(testCase.TestData.docs)
    d = testCase.TestData.docs{k};
    if q.matches(d)
        expected{end+1} = nameOf(d); %#ok<AGROW>
    end
end
verifyEqual(testCase, fast, checked, 'skipping the recheck changed the answer');
verifyEqual(testCase, checked, sort(expected), 'the database and the evaluator disagree');
names = fast;
end

function n = namesOf(docs)
n = sort(cellfun(@(d) nameOf(d), docs, 'UniformOutput', false));
if isempty(n); n = {}; end
end

function n = nameOf(d)
% a flat v2 document's `name`, or the carried did_v1 document's base.name
s = d.toStruct();
if isfield(s, 'name')
    n = char(s.name);
else
    n = char(s.base.name);
end
end

% ---- exact operators ----

function testIsaIsExact(testCase)
verifyEqual(testCase, check(testCase, did2.query('', 'isa', 'demoA'), true), ...
    sort({'a1', 'a2', 'a3', 'a4', 'b1'}));
verifyEqual(testCase, check(testCase, did2.query('', 'isa', 'demoB'), true), {'b1'});
check(testCase, did2.query('', '~isa', 'demoA'), true);
check(testCase, did2.query('', 'isa', 'nosuchclass'), true);
end

function testNamedDependsOnIsExact(testCase)
ids = testCase.TestData.ids;
verifyEqual(testCase, check(testCase, did2.query('', 'depends_on', 'item1', ids.a1), true), ...
    sort({'c1', 'v1'}));
check(testCase, did2.query('', 'depends_on', 'item2', {ids.a1, ids.a3}), true);
check(testCase, did2.query('', 'depends_on', 'item3', ids.a3), true);
check(testCase, did2.query('', '~depends_on', 'item1', ids.a1), true);
check(testCase, did2.query('', 'depends_on', '*', ids.a3), true);
end

function testExactStringOnAQueryableTextPathIsExact(testCase)
verifyEqual(testCase, check(testCase, did2.query('value', 'exact_string', 'alpha'), true), ...
    sort({'a1', 'b1'}));
check(testCase, did2.query('value', '~exact_string', 'alpha'), true);
check(testCase, did2.query('name', 'exact_string', 'c2'), true);
check(testCase, did2.query('value_b', 'exact_string', 'beta'), true);
end

function testTheV1NumberInATextPathIsStillRechecked(testCase)
% demoC.value is a queryable TEXT path; the v1 document holds the number 5
% there, which the sidecar keeps as the text '5'. The query is exact, and
% the v1 document is rechecked all the same, so it is not returned.
names = check(testCase, did2.query('value', 'exact_string', '5'), true);
verifyEmpty(testCase, names);
end

function testSessionScopeIsExact(testCase)
check(testCase, did2.query('base.session_id', 'exact_string', 'sessA'), true);
check(testCase, did2.query('base.session_id', 'exact_string', 'sessA') & ...
    did2.query('', 'isa', 'demoA'), true);
end

function testAndOrOfExactTermsIsExact(testCase)
ids = testCase.TestData.ids;
q = (did2.query('', 'isa', 'demoC') & did2.query('', 'depends_on', 'item1', ids.a2)) | ...
    did2.query('value', 'exact_string', 'Alpha');
verifyEqual(testCase, check(testCase, q, true), sort({'a2', 'c2'}));
end

% ---- inexact: the recheck stays ----

function testInexactOperatorsKeepTheRecheck(testCase)
check(testCase, did2.query('value', 'contains_string', 'lph'), false);
check(testCase, did2.query('value', 'exact_string_anycase', 'ALPHA'), false);
check(testCase, did2.query('value', 'regexp', '^a'), false);
% exact_string '' is not exact (it reads the body; what it finds is
% testExactStringEmptyFindsTheEmptyValues)
check(testCase, did2.query('value', 'exact_string', ''), false);
check(testCase, did2.query('value', 'hasfield'), false);
check(testCase, did2.query('tags', 'hasmember', 'x'), false);
check(testCase, did2.query('', 'depends_on', 'item1', ''), false);
end

function testOneInexactTermMakesTheWholeQueryInexact(testCase)
q = did2.query('', 'isa', 'demoA') & did2.query('value', 'contains_string', 'Al');
verifyEqual(testCase, check(testCase, q, false), {'a2'});
q = did2.query('', 'isa', 'demoA') | did2.query('value', 'regexp', 'x');
check(testCase, q, false);
end

% ---- searchEdges: the same edges search's documents carry ----

function testSearchEdgesMatchesTheDocumentsOfSearch(testCase)
ids = testCase.TestData.ids;
queries = {did2.query('', 'isa', 'demoC'), ...                              % exact
    did2.query('', 'depends_on', 'item2', {ids.a1, ids.a3}), ...              % exact, v1 doc among them
    did2.query('value', 'contains_string', 'c'), ...                    % inexact
    did2.query('value', 'exact_string', '5')};                          % exact; v1 doc rechecked out
for k = 1:numel(queries)
    edgesMatchSearch(testCase, queries{k}, {'item1', 'item3'});
    edgesMatchSearch(testCase, queries{k}, '*');   % every edge, whatever its name
end
verifyTrue(testCase, did2.database.sqlitedb.searchEdgesTakesAllNames());
end

function edgesMatchSearch(testCase, q, names)
db = testCase.TestData.db;
got = db.searchEdges(q, names);
want = struct('doc_id', {}, 'name', {}, 'document_id', {});
db.testHookAlwaysRecheck(true);
docs = db.search(q);
db.testHookAlwaysRecheck(false);
for k = 1:numel(docs)
    s = docs{k}.toStruct();
    if ~isfield(s, 'depends_on'); continue; end
    d = s.depends_on;
    for j = 1:numel(d)
        e = d(j);
        if isfield(e, 'document_id'); v = e.document_id; else; v = e.value; end
        if (isequal(names, '*') || any(strcmp(e.name, names))) && ~isempty(v)
            want(end+1) = struct('doc_id', char(did2.document.idOf(s)), 'name', char(e.name), ...
                'document_id', char(v)); %#ok<AGROW>
        end
    end
end
verifyEqual(testCase, {got.doc_id}, {want.doc_id}, 'searchEdges: documents or their order');
verifyEqual(testCase, {got.name}, {want.name}, 'searchEdges: edge names');
verifyEqual(testCase, {got.document_id}, {want.document_id}, 'searchEdges: targets');
end

% ---- searchValues: the same text search's documents hold ----

function testSearchValuesMatchesTheDocumentsOfSearch(testCase)
ids = testCase.TestData.ids;
paths = {'value', 'name'};
queries = {did2.query('', 'isa', 'demoA'), ...                          % exact, text paths
    did2.query('value', 'exact_string', 'alpha'), ...              % exact
    did2.query('value', 'contains_string', 'lph'), ...             % inexact
    did2.query('', 'depends_on', 'item1', ids.a1)};                      % exact; v1 doc among them
for k = 1:numel(queries)
    valuesMatchSearch(testCase, queries{k}, paths);
end
% a path that is not a queryable text path is read from the documents
valuesMatchSearch(testCase, did2.query('', 'isa', 'demoA'), {'tags'});
% an array text path gives its first element, from the array sidecar
db = testCase.TestData.db;
two = did2.document.blank('demoArray');
two = two.set('session_id', 'sessA');
two = two.set('name', 'arr2');
two = two.set('axes', struct('name', {'p', 'q'}, 'unit', {'deg', 'pct'}, 'size', {1, 2}));
blank1 = did2.document.blank('demoArray');
blank1 = blank1.set('session_id', 'sessA');
blank1 = blank1.set('name', 'arrBlank');
blank1 = blank1.set('axes', struct('name', {'r', 's'}, 'unit', {'', 'pct'}, 'size', {1, 2}));
db.add({two, blank1});
valuesMatchSearch(testCase, did2.query('', 'isa', 'demoArray'), {'axes[*].unit', 'name'});
end

function valuesMatchSearch(testCase, q, paths)
db = testCase.TestData.db;
got = db.searchValues(q, paths);
db.testHookAlwaysRecheck(true);
docs = db.search(q);
db.testHookAlwaysRecheck(false);
verifyEqual(testCase, {got.doc_id}, cellfun(@(d) char(did2.document.idOf(d)), docs, ...
    'UniformOutput', false), 'searchValues: documents or their order');
for k = 1:min(numel(got), numel(docs))
    s = docs{k}.toStruct();
    for j = 1:numel(paths)
        x = did2.query.resolvePath(s, paths{j});
        if contains(paths{j}, '[*]') && ~isempty(x); x = x(1); end
        want = '';
        if isscalar(x) && ischar(x{1}); want = x{1}; end
        verifyEqual(testCase, got(k).values{j}, want, sprintf('searchValues: %s of %s', ...
            paths{j}, got(k).doc_id));
    end
end
end

% ---- json_extract on a field no class declares ----

function testATextMatchReadFromTheBodyIsRechecked(testCase)
% a text match read with json_extract is never exact: a flat document has no
% block whose absence could make it so (did2.database.compileQuery; every v2
% document is flat, [no nested v2; layout switch is temporary], Jess Haley,
% 2026-12-01). Until 2026-12-12 a nested block no stored chain held was
% read exactly; that layout's code is removed.
db = testCase.TestData.db;
d = did2.document.blank('demoA');
d = d.set('session_id', 'sessC');
d = d.set('name', 'old');
s = d.toStruct();
s.oldblock = struct('variable', struct('name', 'class label'));
db.add({did2.document(s)}, 'Validate', false);
testCase.TestData.docs{end+1} = did2.document(s);
verifyEqual(testCase, check(testCase, did2.query('oldblock.variable.name', 'exact_string', 'class label'), false), ...
    {'old'});
check(testCase, did2.query('oldblock.variable.name', 'exact_string', 'other'), false);
check(testCase, did2.query('', 'isa', 'demoA') & ...
    (did2.query('value', 'exact_string', 'alpha') | ...
     did2.query('oldblock.variable.name', 'exact_string', 'class label')), false);
check(testCase, did2.query('tags', 'exact_string', 'green'), false);
end

% ---- searchValues: numbers and every element of an array ----

function testSearchValuesNumbersAndAllElements(testCase)
db = testCase.TestData.db;
a = did2.document.blank('demoArray');
a = a.set('session_id', 'sessN');
a = a.set('name', 'n3');
a = a.set('axes', struct('name', {'x', 'y', 'z'}, 'unit', {'deg', '', 'um'}, ...
    'size', {10, 20, 30}));
db.add({a});
q = did2.query('name', 'exact_string', 'n3');
verifyTrue(testCase, db.testHookIsExact(q));
paths = {'axes[*].unit', 'axes[*].size', 'name', 'document_class.class_name'};
for recheck = [false true]
    db.testHookAlwaysRecheck(recheck);   % true: the decoded route
    r = db.searchValues(q, paths);
    verifyEqual(testCase, r.values, {'deg', 10, 'n3', 'demoArray'}, sprintf('first element (decoded %d)', recheck));
    r = db.searchValues(q, paths, 'AllElements', true);
    verifyEqual(testCase, r.values{1}, {'deg', '', 'um'}, sprintf('every unit (decoded %d)', recheck));
    verifyEqual(testCase, r.values{2}, {10, 20, 30}, sprintf('every size (decoded %d)', recheck));
    verifyEqual(testCase, r.values{3}, 'n3');
end
db.testHookAlwaysRecheck(false);
end

function testSearchValuesManyDocumentsPadded(testCase)
% several documents in one read: each gets its own rows, in search order; a
% trailing element without a value is padded to the array's length; a
% document without the array reads as {} (searchValues places rows by
% position, NDI-matlab run 42325912635)
db = testCase.TestData.db;
a = did2.document.blank('demoArray');
a = a.set('session_id', 'sessP');
a = a.set('name', 'p1');
a = a.set('axes', struct('name', {'x', 'y'}, 'unit', {'deg', ''}, 'size', {1, 2}));
b = did2.document.blank('demoArray');
b = b.set('session_id', 'sessP');
b = b.set('name', 'p2');
c = did2.document.blank('demoArray');
c = c.set('session_id', 'sessP');
c = c.set('name', 'p3');
c = c.set('axes', struct('name', {'u'}, 'unit', {'mm'}, 'size', {7}));
db.add({a, b, c});
q = did2.query('session_id', 'exact_string', 'sessP');   % the fixture's own field
verifyTrue(testCase, db.testHookIsExact(q));
paths = {'axes[*].unit', 'name', 'axes[*].size'};
% b keeps the blank document's axes (whatever the template holds): only
% the two routes' agreement is checked for it
got = cell(1, 2);
gotAll = cell(1, 2);
for recheck = [false true]
    db.testHookAlwaysRecheck(recheck);
    r = db.searchValues(q, paths, 'AllElements', true);
    verifyEqual(testCase, {r.doc_id}, cellfun(@(x) did2.document.idOf(x), {a, b, c}, 'UniformOutput', false));
    verifyEqual(testCase, r(1).values, {{'deg', ''}, 'p1', {1, 2}}, sprintf('p1 (decoded %d)', recheck));
    verifyEqual(testCase, r(2).values{2}, 'p2');
    verifyEqual(testCase, r(3).values, {{'mm'}, 'p3', {7}}, sprintf('p3 (decoded %d)', recheck));
    gotAll{recheck + 1} = cellfun(@numel, r(2).values([1 3]));
    r = db.searchValues(q, paths);
    verifyEqual(testCase, r(1).values, {'deg', 'p1', 1});
    verifyEqual(testCase, r(3).values, {'mm', 'p3', 7});
    got{recheck + 1} = r;
end
verifyEqual(testCase, got{1}, got{2}, 'the sidecar and decoded routes agree');
verifyEqual(testCase, gotAll{1}, gotAll{2}, 'the routes agree on the blank document''s element count');
db.testHookAlwaysRecheck(false);
end

% ---- searchJson: parts of the stored body, decoded without rebuilding ----

function testSearchJsonReadsTheStoredParts(testCase)
db = testCase.TestData.db;
a = did2.document.blank('demoArray');
a = a.set('session_id', 'sessJ');
a = a.set('name', 'j1');
a = a.set('axes', struct('name', {'x', 'y'}, 'unit', {'deg', 'um'}, 'size', {10, 20}));
b = did2.document.blank('demoArray');
b = b.set('session_id', 'sessJ');
b = b.set('name', 'j2');
db.add({a, b});
q = did2.query('session_id', 'exact_string', 'sessJ');   % the fixture's own field
verifyTrue(testCase, db.testHookIsExact(q));
paths = {'axes', 'name', 'no_such_block.field'};
for recheck = [false true]
    db.testHookAlwaysRecheck(recheck);   % true: from the rebuilt documents
    r = db.searchJson(q, paths);
    verifyEqual(testCase, {r.doc_id}, {did2.document.idOf(a), did2.document.idOf(b)});
    ax = r(1).values{1};
    if isstruct(ax); ax = num2cell(ax); end
    ax = reshape(ax, 1, []);   % either orientation: the shapes are not rebuilt
    verifyEqual(testCase, cellfun(@(e) e.name, ax, 'UniformOutput', false), {'x', 'y'}, ...
        sprintf('axes names (rebuilt %d)', recheck));
    verifyEqual(testCase, cellfun(@(e) double(e.size), ax), [10 20], ...
        sprintf('axes sizes (rebuilt %d)', recheck));
    verifyEqual(testCase, r(1).values{2}, 'j1');
    verifyEmpty(testCase, r(1).values{3});
    verifyEqual(testCase, r(2).values{2}, 'j2');
end
db.testHookAlwaysRecheck(false);
verifyError(testCase, @() db.searchJson(q, {'axes[*].name'}), 'did2:sqlitedb:searchJsonPath');
end

% ---- sessionOfId: a document's existence and session, by key ----

function testSessionOfIdAgreesWithGet(testCase)
db = testCase.TestData.db;
a = did2.document.blank('demoArray');
a = a.set('session_id', 'sessK');
a = a.set('name', 'k1');
db.add({a});
[found, sid] = db.sessionOfId(did2.document.idOf(a));
verifyTrue(testCase, found);
verifyEqual(testCase, sid, char(did2.schema.cache.sessionIdOf(db.get(did2.document.idOf(a)).toStruct())));
verifyEqual(testCase, sid, '', 'a flat document stores no base.session_id');
r = db.jsonById({'no-such-id', did2.document.idOf(a), did2.document.idOf(a)}, {'name', 'session_id'});
verifyEqual(testCase, {r.doc_id}, {did2.document.idOf(a)}, 'one row per id held, each once');
verifyEqual(testCase, r.session_id, '');
verifyEqual(testCase, r.values{1}, 'k1');
verifyEqual(testCase, r.values{2}, 'sessK', 'its own `session_id` field is a field');
[found, sid] = db.sessionOfId('no-such-id');
verifyFalse(testCase, found);
verifyEqual(testCase, sid, '');
end

% ---- exact_string '' on a queryable scalar path (DID-matlab #413) ----

function testExactStringEmptyFindsTheEmptyValues(testCase)
% demoA.value is a queryable TEXT path. a3 holds '' and a4 the blank
% default ''; the evaluator matches both, and so must the search (the
% recheck cannot add back what the SQL drops). The controls: a1, a2 and b1
% hold a non-empty value, and c1..c3 and the v1 document have no demoA
% block at all -- an absent value is not an empty one, and none of them
% match.
verifyEqual(testCase, check(testCase, did2.query('value', 'exact_string', ''), false), ...
    sort({'a3', 'a4'}));
verifyEqual(testCase, check(testCase, did2.query('value', '~exact_string', ''), false), ...
    sort({'a1', 'a2', 'b1', 'c1', 'c2', 'c3', 'v1'}));
check(testCase, did2.query('value', 'exact_string_anycase', ''), false);
check(testCase, did2.query('value', '~exact_string_anycase', ''), false);
% the evaluator's wildcard matches no empty value, '' and '*' included
check(testCase, did2.query('value', 'wildcard', ''), false);
check(testCase, did2.query('value', 'wildcard', '*'), false);
check(testCase, did2.query('value', '~wildcard', '*'), false);
% the non-empty target is unchanged, still answered exactly from the index
verifyEqual(testCase, check(testCase, did2.query('value', 'exact_string', 'alpha'), true), ...
    sort({'a1', 'b1'}));
end

% ---- numeric comparisons on a value held as text (DID-matlab #493) ----

function testNumericComparisonsOnTextReadFromTheBody(testCase)
% A block no class declares is read with json_extract. It holds a number,
% a negative number and a non-numeric text; every other document has no
% such block. CAST('abc' AS REAL) is 0, while the evaluator never compares
% a text with a number, so under a negation the text must still match.
db = testCase.TestData.db;
vals = {5, -3, 'abc'};
names = {'num5', 'numNeg', 'numText'};
for k = 1:numel(vals)
    d = did2.document.blank('demoA');
    d = d.set('session_id', 'sessN');
    d = d.set('name', names{k});
    s = d.toStruct();
    s.oldnum = struct('n', vals{k});
    db.add({did2.document(s)}, 'Validate', false);
    testCase.TestData.docs{end+1} = did2.document(s);
end
checkNumericOperators(testCase, 'oldnum.n');
end

function testNumericComparisonsOnTextInTheArraySidecar(testCase)
% demoArray.axes[*].size is an INTEGER path of queryable_array_elem; one
% document, stored without validation, holds non-numeric text there.
db = testCase.TestData.db;
num = did2.document.blank('demoArray');
num = num.set('session_id', 'sessN');
num = num.set('name', 'sizeNum');
num = num.set('axes', struct('name', {'x', 'y'}, 'unit', {'deg', 'um'}, 'size', {10, -20}));
txt = did2.document.blank('demoArray');
txt = txt.set('session_id', 'sessN');
txt = txt.set('name', 'sizeText');
s = txt.toStruct();
s.axes = struct('name', {'x', 'y'}, 'unit', {'deg', 'um'}, 'size', {'abc', 'def'});
txt = did2.document(s);
db.add({num});
db.add({txt}, 'Validate', false);
testCase.TestData.docs(end+1:end+2) = {num, txt};
checkNumericOperators(testCase, 'axes[*].size');
end

function testNumericComparisonsOnTextInTheScalarSidecar(testCase)
% A queryable scalar path of REAL affinity, as did2.database.sqlitedb writes
% it into queryable_scalar_elem: a number as a number, and anything else as
% given (jsonExtractValue) -- so a non-numeric text, or the JSON of an
% array, lands in value_num as TEXT (a REAL column keeps a text that does
% not look like a number). No fixture class declares a numeric queryable
% scalar, so the table is built here, with the columns sqlitedb creates,
% and the compiled SQL is run against it. The SQL must find at least every
% document the evaluator matches: the recheck removes the rest, but cannot
% add back what the SQL drops.
f = [tempname() '.sqlite'];
dbid = mksqlite(0, 'open', f);
cleanup = onCleanup(@() closeAndDelete(dbid, f)); %#ok<NASGU>
mksqlite(dbid, 'CREATE TABLE documents (id TEXT PRIMARY KEY, body TEXT)');
mksqlite(dbid, ['CREATE TABLE queryable_scalar_elem (' ...
    'doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,' ...
    'path TEXT NOT NULL,' ...
    'value_text TEXT,' ...
    'value_num REAL,' ...
    'value_raw)']);
p = 'x';   % a flat document's top-level field
ids = {'n5', 'nNeg', 'nText', 'nArray', 'nNone'};
values = {5, -3, 'abc', [1 2], []};       % what the body holds
stored = {5, -3, 'abc', '[1,2]', []};     % what the sidecar holds ([] = no row)
bodies = cell(1, numel(ids));
for k = 1:numel(ids)
    if strcmp(ids{k}, 'nNone')
        bodies{k} = struct('y', 1);
    else
        bodies{k} = struct('x', values{k});
    end
    mksqlite(dbid, 'INSERT INTO documents (id, body) VALUES (?, ?)', ids{k}, jsonencode(bodies{k}));
    if ~isempty(stored{k})
        mksqlite(dbid, ['INSERT INTO queryable_scalar_elem (doc_id, path, value_num) ' ...
            'VALUES (?, ?, ?)'], ids{k}, p, stored{k});
    end
end
paths = struct('path', {p}, 'affinity', {'REAL'});
ops = {'lessthan', 'lessthaneq', 'greaterthan', 'greaterthaneq', 'exact_number'};
for o = 1:numel(ops)
    for neg = {'', '~'}
        for t = [-1 0 1]
            q = did2.query(p, [neg{1} ops{o}], t);
            [sql, params] = did2.database.compileQuery(q, 'QueryablePaths', paths);
            rows = mksqlite(dbid, ['SELECT id FROM documents WHERE ' sql], params{:});
            got = {};
            if ~isempty(rows)
                got = {rows.id};
            end
            expected = ids(cellfun(@(b) q.matches(b), bodies));
            verifyEmpty(testCase, setdiff(expected, got), ...
                sprintf('%s%s %g: the SQL dropped a document the evaluator matches (%s)', ...
                    neg{1}, ops{o}, t, sql));
        end
    end
end
end

function checkNumericOperators(testCase, p)
% every numeric operator, plain and negated, either side of 0 (what CAST
% makes of a text): the search agrees with the evaluator
ops = {'lessthan', 'lessthaneq', 'greaterthan', 'greaterthaneq', 'exact_number'};
for o = 1:numel(ops)
    for neg = {'', '~'}
        for t = [-1 0 1]
            check(testCase, did2.query(p, [neg{1} ops{o}], t), false);
        end
    end
end
end

function closeAndDelete(dbid, f)
try
    mksqlite(dbid, 'close');
catch
end
if isfile(f)
    delete(f);
end
end
