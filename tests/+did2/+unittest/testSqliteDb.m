function tests = testSqliteDb
% testSqliteDb - did2.database.sqlitedb integration tests.
%
%   Round-trips v2 documents through a real SQLite file via
%   mksqlite, and verifies that the JSON1 query compiler + post-filter
%   returns the same hits as the in-memory reference evaluator
%   (did2.query.matches).
%
%   The whole file is filtered out if mksqlite is not on the MATLAB
%   path; nothing here exercises pure-MATLAB code paths.
%
%   Run with:
%       results = runtests('did2.unittest.testSqliteDb');

tests = functiontests(localfunctions);
end

% ---- fixture setup / teardown ----

function setupOnce(testCase)
if isempty(which('mksqlite'))
    assumeFail(testCase, ...
        'mksqlite is not on the MATLAB path; skipping the v2 SQLite tests.');
end
thisDir = fileparts(mfilename('fullpath'));
fixtureDir = fullfile(fileparts(thisDir), 'fixtures', 'schema_minimal');
did2.schema.cache.setSchemaPath(fixtureDir);
testCase.TestData.fixtureDir = fixtureDir;
end

function teardownOnce(~)
did2.schema.cache.resetSingleton();
end

function setup(testCase)
testCase.TestData.tmpFile = [tempname() '.sqlite'];
testCase.TestData.db = did2.database.sqlitedb(testCase.TestData.tmpFile);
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

% ---- bootstrap ----

function testCreateOpensConnection(testCase)
db = testCase.TestData.db;
verifyTrue(testCase, db.isOpen());
verifyEqual(testCase, db.count(), 0);
end

function testReopenExistingDatabase(testCase)
% Add a doc, close, reopen, verify it's still there.
db = testCase.TestData.db;
doc = makeDemoA('alice', 'a1');
db.add(doc);
db.close();
db2 = did2.database.sqlitedb(testCase.TestData.tmpFile);
cleanup = onCleanup(@() db2.close()); %#ok<NASGU>
verifyEqual(testCase, db2.count(), 1);
verifyTrue(testCase, db2.has(did2.document.idOf(doc)));
end

function testRejectsForeignSchemaFile(testCase)
% A file that exists but is not a v2 DB should fail validation.
db = testCase.TestData.db;
db.close();
delete(testCase.TestData.tmpFile);
% Write a sqlite file without the v2 meta table.
dbid = mksqlite(0, 'open', testCase.TestData.tmpFile);
mksqlite(dbid, 'CREATE TABLE other(x INTEGER)');
mksqlite(dbid, 'close');
verifyError(testCase, ...
    @() did2.database.sqlitedb(testCase.TestData.tmpFile), ...
    'did2:database:notV2Database');
end

% ---- the schema-generation stamp (DID-matlab #223) ----

function testANewDatabaseIsStampedV2(testCase)
% A database created now carries the generation stamp 'V2'.
verifyEqual(testCase, schemaGenerationOf(testCase.TestData.db), 'V2');
end

function testAnyOtherSchemaGenerationIsRefusedNamingTheFix(testCase)
% A stamp other than 'V2' is refused, naming the stamp it found and saying to
% re-create the database.
db = testCase.TestData.db;
setSchemaGeneration(db, 'V_none');
db.close();
verifyError(testCase, ...
    @() did2.database.sqlitedb(testCase.TestData.tmpFile), ...
    'did2:database:notV2Database');
try
    did2.database.sqlitedb(testCase.TestData.tmpFile);
catch err
    verifySubstring(testCase, err.message, 'V_none');
    verifySubstring(testCase, err.message, 'Re-create this database');
end
end

function g = schemaGenerationOf(db)
row = mksqlite(db.testHookDbId(), ...
    'SELECT value FROM meta WHERE key = ?', 'schema_generation');
g = char(row(1).value);
end

function setSchemaGeneration(db, value)
mksqlite(db.testHookDbId(), ...
    'UPDATE meta SET value = ? WHERE key = ?', value, 'schema_generation');
end

% ---- add / get / remove ----

function testAddSingleDocument(testCase)
db = testCase.TestData.db;
doc = makeDemoA('alice', 'a1');
db.add(doc);
verifyEqual(testCase, db.count(), 1);
fetched = db.get(did2.document.idOf(doc));
verifyEqual(testCase, fetched.className(), 'demoA');
verifyEqual(testCase, fetched.get('name'), 'alice');
verifyEqual(testCase, fetched.get('value'), 'a1');
end

function testAddListOfDocuments(testCase)
db = testCase.TestData.db;
docs = {makeDemoA('a', 'x'), makeDemoA('b', 'y'), makeDemoA('c', 'z')};
db.add(docs);
verifyEqual(testCase, db.count(), 3);
end

function testRemoveDeletesDocumentAndSidecars(testCase)
db = testCase.TestData.db;
doc = makeDemoB('alice', 'a1', 'b1');
db.add(doc);
db.remove(did2.document.idOf(doc));
verifyEqual(testCase, db.count(), 0);
verifyFalse(testCase, db.has(did2.document.idOf(doc)));
end

function testAllIdsRespectsInsertionOrder(testCase)
db = testCase.TestData.db;
d1 = makeDemoA('a', 'x'); db.add(d1);
d2 = makeDemoA('b', 'y'); db.add(d2);
d3 = makeDemoA('c', 'z'); db.add(d3);
ids = db.allIds();
verifyEqual(testCase, ids, ...
    {did2.document.idOf(d1), did2.document.idOf(d2), did2.document.idOf(d3)});
end

function testValidateFalseSkipsSchemaCheck(testCase)
% A document missing a required field should still be insertable when
% Validate=false (the bulk-load escape hatch).
db = testCase.TestData.db;
doc = makeDemoA('alice', 'a1');
% Wipe the session_id (mustBeNonEmpty in base.json) and prove that the
% default Validate=true path rejects it, then accept with Validate=false.
doc = doc.set('session_id', '');
verifyError(testCase, @() db.add(doc), 'did2:validation:emptyField');
db.add(doc, 'Validate', false);
verifyEqual(testCase, db.count(), 1);
end

% ---- search: body predicates ----

function testSearchExactString(testCase)
db = testCase.TestData.db;
d1 = makeDemoA('alice', 'a1'); db.add(d1);
d2 = makeDemoA('bob',   'a2'); db.add(d2);
hits = db.search(did2.query('name', 'exact_string', 'alice'));
verifyEqual(testCase, numel(hits), 1);
verifyEqual(testCase, did2.document.idOf(hits{1}), did2.document.idOf(d1));
end

function testSearchRegexpPostFilters(testCase)
% The compiler emits 1=1 for regexp; the post-filter must still reduce
% the result set correctly.
db = testCase.TestData.db;
d1 = makeDemoA('subject_001', 'x'); db.add(d1);
d2 = makeDemoA('control_001', 'y'); db.add(d2);
d3 = makeDemoA('subject_007', 'z'); db.add(d3);
hits = db.search(did2.query('name', 'regexp', '^subject_\d+$'));
ids = cellfun(@(d) did2.document.idOf(d), hits, 'UniformOutput', false);
verifyEqual(testCase, sort(ids), ...
    sort({did2.document.idOf(d1), did2.document.idOf(d3)}));
end

function testSearchNegation(testCase)
db = testCase.TestData.db;
d1 = makeDemoA('alice', 'a1'); db.add(d1);
d2 = makeDemoA('bob',   'a2'); db.add(d2);
hits = db.search(did2.query('name', '~exact_string', 'alice'));
verifyEqual(testCase, numel(hits), 1);
verifyEqual(testCase, hits{1}.get('name'), 'bob');
end

function testSearchNegationOnMissingField(testCase)
% A missing-field negation should match (per the in-memory spec, the
% empty resolved-paths list flips to true under ~).
db = testCase.TestData.db;
d1 = makeDemoA('alice', 'a1'); db.add(d1);
hits = db.search(did2.query('does_not_exist', '~exact_string', 'x'));
verifyEqual(testCase, numel(hits), 1);
end

function testSearchHasfield(testCase)
db = testCase.TestData.db;
d1 = makeDemoA('alice', 'a1'); db.add(d1);
verifyTrue(testCase, ~isempty(db.search(did2.query('value', 'hasfield', ''))));
verifyEmpty(testCase, db.search(did2.query('missing', 'hasfield', '')));
end

% ---- search: array iteration ----

function testSearchArrayStar(testCase)
db = testCase.TestData.db;
doc = makeDemoA('alice', 'a1');
axes = struct('name', {'x','y','z'}, 'unit', {'um','um','deg'});
doc = doc.set('axes', axes);
db.add(doc);
verifyEqual(testCase, ...
    numel(db.search(did2.query('axes[*].unit', 'exact_string', 'deg'))), 1);
verifyEmpty(testCase, ...
    db.search(did2.query('axes[*].unit', 'exact_string', 'parsec')));
end

function testSearchNestedArrayStar(testCase)
db = testCase.TestData.db;
doc = makeDemoA('alice', 'a1');
ms = struct('datasets', { ...
    struct('path', {'0/img','0/lbl'}), ...
    struct('path', {'1/img','1/lbl'})});
doc = doc.set('multiscales', ms);
db.add(doc);
hits = db.search(did2.query('multiscales[*].datasets[*].path', ...
    'regexp', '^1/'));
verifyEqual(testCase, numel(hits), 1);
end

function testSearchHasmember(testCase)
db = testCase.TestData.db;
doc = makeDemoA('alice', 'a1');
doc = doc.set('tags', {'red','green','blue'});
db.add(doc);
verifyEqual(testCase, ...
    numel(db.search(did2.query('tags', 'hasmember', 'green'))), 1);
verifyEmpty(testCase, ...
    db.search(did2.query('tags', 'hasmember', 'yellow')));
end

% ---- search: isa & depends_on (sidecar tables) ----

function testSearchIsa(testCase)
db = testCase.TestData.db;
da = makeDemoA('a', 'x'); db.add(da);
dbb = makeDemoB('b', 'y', 'q'); db.add(dbb);
% demoB documents are isa demoB, demoA, base.
verifyEqual(testCase, numel(db.search(did2.query('', 'isa', 'demoB'))), 1);
verifyEqual(testCase, numel(db.search(did2.query('', 'isa', 'demoA'))), 2);
verifyEqual(testCase, numel(db.search(did2.query('', 'isa', 'base'))),  2);
verifyEmpty(testCase, db.search(did2.query('', 'isa', 'demoC')));
end

function testSearchDependsOn(testCase)
db = testCase.TestData.db;
d1 = makeDemoA('a', 'x');
d1 = d1.set('depends_on', struct('name', {'parent','sibling'}, ...
    'document_id', {'id-1','id-2'}));
db.add(d1, 'Validate', false);
d2 = makeDemoA('b', 'y'); db.add(d2);
hits = db.search(did2.query('', 'depends_on', 'parent', 'id-1'));
verifyEqual(testCase, numel(hits), 1);
hits = db.search(did2.query('', 'depends_on', '*', 'id-2'));
verifyEqual(testCase, numel(hits), 1);
verifyEmpty(testCase, db.search(did2.query('', 'depends_on', 'parent', 'no-such-id')));
end

function testSearchDependsOnCombinations(testCase)
% A named depends_on compiles to `documents.id IN (...)` (so SQLite can
% start from the edge index); the answers must be the ones the correlated
% EXISTS gave, alone, negated, ANDed with isa and inside an or.
db = testCase.TestData.db;
withEdge = @(d, id) d.set('depends_on', struct('name', {'parent'}, 'document_id', {id}));
d1 = withEdge(makeDemoA('a1', 'x'), 'id-1');      db.add(d1, 'Validate', false);
d2 = withEdge(makeDemoB('b1', 'y', 'q'), 'id-1'); db.add(d2, 'Validate', false);
d3 = withEdge(makeDemoA('a2', 'z'), 'id-2');      db.add(d3, 'Validate', false);
d4 = makeDemoA('a3', 'w');                        db.add(d4);
names = @(q) sort(cellfun(@(h) char(h.get('name')), db.search(q), 'UniformOutput', false));
edge1 = did2.query('', 'depends_on', 'parent', 'id-1');
verifyEqual(testCase, names(edge1), {'a1', 'b1'});
verifyEqual(testCase, names(did2.query('', 'isa', 'demoB') & edge1), {'b1'});
verifyEqual(testCase, names(did2.query('', '~depends_on', 'parent', 'id-1')), {'a2', 'a3'});
verifyEqual(testCase, names(did2.query('', 'depends_on', 'parent', 'id-2') | ...
    did2.query('', 'isa', 'demoB')), {'a2', 'b1'});
verifyEqual(testCase, names(edge1 & did2.query('name', 'exact_string', 'a1')), {'a1'});
verifyEqual(testCase, names(did2.query('', 'depends_on', '*', 'id-2')), {'a2'});

% and the plan starts from the edge: documents is not scanned
r = db.testHookExplain(did2.query('', 'isa', 'demoA') & edge1);
details = {r.plan.detail};
verifyFalse(testCase, any(~cellfun(@isempty, regexp(details, '^SCAN (TABLE )?documents\>', 'once'))), ...
    sprintf('plan: %s', strjoin(details, ' | ')));
verifyTrue(testCase, any(contains(details, 'depends_on_name_document_id')), ...
    sprintf('plan: %s', strjoin(details, ' | ')));
end

function testSearchDependsOnAQueryOrAList(testCase)
% A depends_on whose target is a query: "formulations with peptone as an
% ingredient" without first looking peptone's id up by hand. The target
% may itself nest (plates poured from such a formulation), sit in an or,
% be negated, or be the wildcard edge; a list of ids means any of them.
db = testCase.TestData.db;
idOf = @(d) char(did2.document.idOf(d));
edges = @(d, name, ids) d.set('depends_on', struct('name', repmat({name}, 1, numel(ids)), ...
    'document_id', ids));
pep = makeDemoA('peptone', 'x'); db.add(pep);
agar = makeDemoA('agar', 'y');   db.add(agar);
salt = makeDemoA('salt', 'z');   db.add(salt);
ngm = edges(makeDemoB('ngm', 'f', 'q'), 'ingredient', {idOf(agar), idOf(pep), idOf(salt)});
db.add(ngm, 'Validate', false);
nop = edges(makeDemoB('ngm_np', 'f', 'q'), 'ingredient', {idOf(agar), idOf(salt)});
db.add(nop, 'Validate', false);
lb = edges(makeDemoB('lb', 'f', 'q'), 'ingredient', {idOf(salt)});
db.add(lb, 'Validate', false);
p1 = edges(makeDemoA('plate1', 'p'), 'formulation', {idOf(ngm)}); db.add(p1, 'Validate', false);
p2 = edges(makeDemoA('plate2', 'p'), 'formulation', {idOf(nop)}); db.add(p2, 'Validate', false);

names = @(q) sort(cellfun(@(h) char(h.get('name')), db.search(q), 'UniformOutput', false));
named = @(n) did2.query('name', 'exact_string', n);
withPep = did2.query('', 'depends_on', 'ingredient', named('peptone'));
isB = did2.query('', 'isa', 'demoB');

verifyTrue(testCase, withPep.hasNested());
verifyEqual(testCase, names(withPep), {'ngm'});
verifyEqual(testCase, names(isB & did2.query('', '~depends_on', 'ingredient', named('peptone'))), ...
    {'lb', 'ngm_np'});
verifyEqual(testCase, names(did2.query('', 'depends_on', 'formulation', withPep)), {'plate1'}, ...
    'two levels: plates poured from a formulation with peptone');
verifyEqual(testCase, names(did2.query('', 'depends_on', '*', named('peptone'))), {'ngm'});
verifyEqual(testCase, names(withPep | named('lb')), {'lb', 'ngm'});
verifyEqual(testCase, names(isB & did2.query('', 'depends_on', 'ingredient', ...
    named('agar') | named('peptone'))), {'ngm', 'ngm_np'}, 'an or inside the target');
verifyEmpty(testCase, db.search(did2.query('', 'depends_on', 'ingredient', named('nothing'))));
verifyEqual(testCase, names(isB & did2.query('', '~depends_on', 'ingredient', named('nothing'))), ...
    {'lb', 'ngm', 'ngm_np'});

% a list of ids: any of them
verifyEqual(testCase, names(did2.query('', 'depends_on', 'ingredient', {idOf(agar), idOf(pep)})), ...
    {'ngm', 'ngm_np'});
verifyEqual(testCase, names(did2.query('', 'depends_on', 'ingredient', {idOf(pep)})), {'ngm'});
verifyEmpty(testCase, db.search(did2.query('', 'depends_on', 'ingredient', {})));
verifyEqual(testCase, names(isB & did2.query('', '~depends_on', 'ingredient', {idOf(pep), 'x'})), ...
    {'lb', 'ngm_np'});

% one document alone cannot answer a nested target; a database can
verifyError(testCase, @() withPep.matches(ngm), 'did2:query:nestedNeedsDatabase');
% the SQL a search runs: the target resolved to its ids, one bound list
% when it matched several, a plain = ? when it matched one
r = db.testHookExplain(did2.query('', 'depends_on', 'ingredient', named('agar') | named('peptone')));
verifySubstring(testCase, r.sql, 'json_each');
r = db.testHookExplain(withPep);
verifySubstring(testCase, r.sql, 'd.document_id = ?');
end

function testSearchWildcard(testCase)
% '*' any run of characters, ignoring case, in SQL (LIKE) and in the recheck
db = testCase.TestData.db;
for n = {'N2', 'N2-GFP', 'CB4856', 'cb_1', '100%', 'a*b'}
    db.add(makeDemoA(n{1}, 'x'));
end
names = @(p) sort(cellfun(@(h) char(h.get('name')), ...
    db.search(did2.query('name', 'wildcard', p)), 'UniformOutput', false));
verifyEqual(testCase, names('N2'), {'N2'}, 'no star: the whole value');
verifyEqual(testCase, names('N2*'), {'N2', 'N2-GFP'});
verifyEqual(testCase, names('cb*'), {'CB4856', 'cb_1'}, 'case is ignored');
verifyEqual(testCase, names('*_*'), {'cb_1'}, '_ is literal, not SQL''s any-character');
verifyEqual(testCase, names('*%'), {'100%'}, '% is literal');
verifyEqual(testCase, names('a\*b'), {'a*b'}, '\* is a literal star');
verifyEqual(testCase, numel(db.search(did2.query('name', '~wildcard', 'N2*'))), 4);
end

function testARepeatedEdgeNameIsStored(testCase)
% A v2 edge declared `multiple` (e.g. time_reference_id) repeats ONE name;
% the depends_on key used to be (doc_id, name) and refused the second row.
db = testCase.TestData.db;
d = makeDemoA('a', 'x');
d = d.set('depends_on', struct('name', {'time_reference_id', 'time_reference_id'}, ...
    'document_id', {'ref-1', 'ref-2'}));
db.add(d, 'Validate', false);
verifyEqual(testCase, numel(db.search(did2.query('', 'depends_on', 'time_reference_id', 'ref-1'))), 1);
verifyEqual(testCase, numel(db.search(did2.query('', 'depends_on', 'time_reference_id', 'ref-2'))), 1);
end

function testAnOldDatabaseIsRekeyedOnOpen(testCase)
% A database written before the key was widened: rebuild depends_on with the
% old (doc_id, name) key, reopen, and the repeated edge now goes in.
db = testCase.TestData.db;
d1 = makeDemoA('a', 'x');
d1 = d1.set('depends_on', struct('name', 'parent', 'document_id', 'id-1'));
db.add(d1, 'Validate', false);
db.close();
id = mksqlite(0, 'open', testCase.TestData.tmpFile);
mksqlite(id, 'ALTER TABLE depends_on RENAME TO t');
mksqlite(id, 'DROP INDEX IF EXISTS depends_on_name_document_id');
mksqlite(id, ['CREATE TABLE depends_on (doc_id TEXT NOT NULL REFERENCES documents(id) ' ...
    'ON DELETE CASCADE, name TEXT NOT NULL, document_id TEXT NOT NULL, ' ...
    'PRIMARY KEY (doc_id, name))']);
mksqlite(id, 'INSERT INTO depends_on SELECT doc_id, name, document_id FROM t');
mksqlite(id, 'DROP TABLE t');
mksqlite(id, 'close');

db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
verifyEqual(testCase, numel(db.search(did2.query('', 'depends_on', 'parent', 'id-1'))), 1, ...
    'the old rows survive the rebuild');
d2 = makeDemoA('b', 'y');
d2 = d2.set('depends_on', struct('name', {'parent', 'parent'}, 'document_id', {'id-1', 'id-2'}));
db.add(d2, 'Validate', false);
verifyEqual(testCase, numel(db.search(did2.query('', 'depends_on', 'parent', 'id-2'))), 1);
end

% ---- composition ----

function testSearchAnd(testCase)
db = testCase.TestData.db;
d1 = makeDemoB('alice', 'a1', 'b1'); db.add(d1);
d2 = makeDemoB('alice', 'a1', 'b2'); db.add(d2);
d3 = makeDemoB('bob',   'a1', 'b1'); db.add(d3);
q = and( ...
    did2.query('name', 'exact_string', 'alice'), ...
    did2.query('value_b', 'exact_string', 'b1'));
hits = db.search(q);
verifyEqual(testCase, numel(hits), 1);
verifyEqual(testCase, did2.document.idOf(hits{1}), did2.document.idOf(d1));
end

function testSearchOr(testCase)
db = testCase.TestData.db;
d1 = makeDemoA('alice', 'a1'); db.add(d1);
d2 = makeDemoA('bob',   'a2'); db.add(d2);
d3 = makeDemoA('carol', 'a3'); db.add(d3);
q = or( ...
    did2.query('name', 'exact_string', 'alice'), ...
    did2.query('name', 'exact_string', 'carol'));
hits = db.search(q);
verifyEqual(testCase, numel(hits), 2);
end

function testSearchAllAndNone(testCase)
db = testCase.TestData.db;
db.add(makeDemoA('a', 'x'));
db.add(makeDemoA('b', 'y'));
verifyEqual(testCase, numel(db.search(did2.query.all())), 2);
verifyEmpty(testCase, db.search(did2.query.none()));
end

% ---- base.session_id: a carried did_v1 document's session ----
%
% The documents table has no session_id column ([session membership is its
% own table], Jess Haley, 2026-12-01: "documents.session_id is dropped with
% the switch"). A query on `base.session_id` -- NDI's
% `ndi.query('base.session_id', 'exact_string', sid)` -- reads the session
% index's rows for a carried did_v1 document's own base.session_id. The
% session-scoped plan tests below therefore store did_v1 documents of the
% fixture classes (asV1), each in its session; until 2026-12-12 they stored
% flat fixture documents and read the dropped column.

function testSessionIdQueryFindsTheFieldNotTheEdge(testCase)
% base.session_id is a carried did_v1 document's own field, read from the
% session index. The documents.session_id column that held it is gone
% ([session membership is its own table], Jess Haley, 2026-12-01). The
% `session_id` edge a v2 document had on a schema whose root declared it
% (did-schema 8f79be1d and before) is no longer read by the SQL: that set is
% gone (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
% [configuration shape removed]). Until then this test found both.
db = testCase.TestData.db;
db.add(asV1(makeDemoA('field', 'f'), 'session-field'), 'Validate', false);
db.add(withSessionEdge(makeDemoA('edge', 'e')), 'Validate', false);
nameOf = @(d) nameOfDoc(d);
hits = db.search(did2.query('base.session_id', 'exact_string', 'session-field'));
verifyEqual(testCase, numel(hits), 1, 'the field-shaped document was not found by base.session_id');
verifyEqual(testCase, nameOf(hits{1}), 'field');
hits = db.search(did2.query('base.session_id', 'exact_string', 'session-edge'));
verifyEmpty(testCase, hits, 'a session_id edge answered base.session_id');
hits = db.search(did2.query('base.session_id', '~exact_string', 'session-edge'));
verifyTrue(testCase, any(strcmp(cellfun(nameOf, hits, 'UniformOutput', false), 'field')), ...
    'the field-shaped document is not in the negation');
verifyEqual(testCase, numel(db.search(did2.query('base.session_id', 'hasfield'))), 1);
end

function n = nameOfDoc(d)
% a flat document's `name`, or a did_v1 document's base.name
s = d.toStruct();
if isfield(s, 'name')
    n = char(s.name);
else
    n = char(s.base.name);
end
end

function testSessionScopeLetsTheEdgeLead(testCase)
% NDI ANDs a session scope onto every search, and nearly every document is
% in that one session. With no statistics SQLite took the session index for
% selective and walked every document of the session, testing the edge on
% each (about 60 ms a search on the migrated Dab corpus, 16.4 s in mksqlite
% over 272 searches, VH-Lab/NDI-matlab#785 run 41876678241). When the
% conjunction also holds a term the plan can start from, the session test
% must not lead; alone it does. The answers do not change.
db = testCase.TestData.db;
withEdge = @(d, id) d.set('depends_on', struct('name', {'parent'}, 'document_id', {id}));
db.add(asV1(withEdge(makeDemoA('a1', 'x'), 'id-1'), 'S1'));
db.add(asV1(withEdge(makeDemoA('a2', 'y'), 'id-2'), 'S1'));
db.add(asV1(withEdge(makeDemoA('a3', 'z'), 'id-1'), 'S2'));   % another session
names = @(q) sort(cellfun(@(h) char(h.get('base.name')), db.search(q), 'UniformOutput', false));
sess = did2.query('base.session_id', 'exact_string', 'S1');
edge1 = did2.query('', 'depends_on', 'parent', 'id-1');
anyEdge = did2.query('', 'depends_on', 'parent', 'id-1') | did2.query('', 'depends_on', 'parent', 'id-2');
verifyEqual(testCase, names(did2.query('', 'isa', 'demoA') & edge1 & sess), {'a1'});
verifyEqual(testCase, names(anyEdge & sess), {'a1', 'a2'});
verifyEqual(testCase, names(did2.query('', 'depends_on', 'parent', {'id-1', 'id-2'}) & sess), {'a1', 'a2'});
verifyEqual(testCase, names(sess), {'a1', 'a2'});
verifyEqual(testCase, names(did2.query('', 'isa', 'demoA') & sess), {'a1', 'a2'});
for q = {did2.query('', 'isa', 'demoA') & edge1 & sess, anyEdge & sess, ...
        did2.query('', 'depends_on', 'parent', {'id-1', 'id-2'}) & sess}
    r = db.testHookExplain(q{1});
    details = {r.plan.detail};
    verifySubstring(testCase, r.sql, 'WHERE sm.via = ''base.session_id'' AND sm.document_id = documents.id');
    verifyTrue(testCase, any(contains(details, 'depends_on_name_document_id')), ...
        sprintf('plan: %s', strjoin(details, ' | ')));
end
% with nothing else to start from, the session is the uncorrelated IN
r = db.testHookExplain(did2.query('', 'isa', 'demoA') & sess);
verifySubstring(testCase, r.sql, 'documents.id IN (SELECT sm.document_id FROM session_membership sm');
end

function testASmallClassLeadsItsSearch(testCase)
% An `isa` with nothing else to start from walked every document of the
% session, testing the class of each (about 0.1 s for each of 13
% daqsystem_load searches in one Dab getprobes on migrated v2, NDI-matlab run
% 44598017953). When its class holds at most 1/8 of the session's documents
% it compiles to start from the class index instead (compileQuery, "AN `isa`
% CAN LEAD"). Jess Haley, 2026-11-06 ([read speed margin]): "Speed can't be
% slower than v1." The answers, and their order, are the in-memory
% evaluator's, whichever plan runs.
db = testCase.TestData.db;
for k = 1:40
    db.add(asV1(makeDemoA(sprintf('a%02d', k), 'x'), 'S1'));
end
db.add(asV1(makeDemoB('b1', 'x', 'p'), 'S1'));
db.add(asV1(makeDemoB('b2', 'x', 'q'), 'S2'));   % another session
db.add(asV1(makeDemoB('b3', 'y', 'r'), 'S1'));
db.add(asV1(makeDemoC('c1', 'S1', {'item1', 'id-1'; 'item2', 'id-2'}), 'S1'));
sess = did2.query('base.session_id', 'exact_string', 'S1');
isB = did2.query('', 'isa', 'demoB');
isC = did2.query('', 'isa', 'demoC');
names = @(q) reshape(cellfun(@(h) char(h.get('base.name')), db.search(q), 'UniformOutput', false), 1, []);
all_ = db.search(did2.query());
expect = @(q) reshape(cellfun(@(h) char(h.get('base.name')), all_(cellfun(@(h) q.matches(h), all_)), ...
    'UniformOutput', false), 1, []);
cases = {isB & sess, (isB | isC) & sess, isB, isB & did2.query('base.name', 'exact_string', 'b1') & sess, ...
    (isB & did2.query('demoB.value_b', 'exact_string', 'r')) | isC, ...
    did2.query('', 'isa', 'demoA') & sess, did2.query('', '~isa', 'demoA') & sess, ...
    isB & did2.query('', 'depends_on', 'item1', 'id-1')};
for k = 1:numel(cases)
    verifyEqual(testCase, names(cases{k}), expect(cases{k}), sprintf('case %d', k));
end
verifyEqual(testCase, names(isB & sess), {'b1', 'b3'});
verifyEqual(testCase, names((isB | isC) & sess), {'b1', 'b3', 'c1'});
% the small class leads: from superclasses_classname
for q = {isB & sess, (isB | isC) & sess, isB}
    r = db.testHookExplain(q{1});
    details = {r.plan.detail};
    verifySubstring(testCase, r.sql, 'documents.id IN (SELECT sc.doc_id FROM superclasses sc');
    verifyTrue(testCase, any(contains(details, 'superclasses_classname')), ...
        sprintf('plan: %s', strjoin(details, ' | ')));
end
% a class with most of the session, a negated isa, and an isa beside a term
% that leads keep the correlated EXISTS
for q = {did2.query('', 'isa', 'demoA') & sess, did2.query('', '~isa', 'demoA') & sess, ...
        isB & did2.query('', 'depends_on', 'item1', 'id-1') & sess}
    r = db.testHookExplain(q{1});
    verifyFalse(testCase, contains(r.sql, 'IN (SELECT sc.doc_id'), r.sql);
end
end

function testAnOrBesideATermInABranchDoesNotScan(testCase)
% NDI's element class assertion search has the shape
% ((isa assertion | isa subject_assertion) & isa term) | isa term_assertion.
% With its small `or` written to lead, SQLite could not start from it (the
% `or` shares its branch with another term) and scanned every document of
% the database (about 0.6 s a call on Soph shards 0 and 3,
% VH-Lab/NDI-matlab#1266, run 45938163468). The search now walks the
% session, or starts from the branch's other term when that is small. The
% answers, and their order, are the in-memory evaluator's and the same as
% with no lead at all.
db = testCase.TestData.db;
for k = 1:60
    db.add(asV1(makeDemoA(sprintf('a%02d', k), 'x'), 'S1'));
end
for k = 1:3
    db.add(asV1(makeDemoB(sprintf('b%d', k), 'x', 'p'), 'S1'));
end
db.add(asV1(makeDemoB('b9', 'x', 'q'), 'S2'));   % another session
for k = 1:2
    db.add(asV1(makeDemoC(sprintf('c%d', k), 'S1', {'item1', 'id-1'}), 'S1'));
end
db.add(asV1(makeDemoC('c9', 'S2', {'item1', 'id-1'}), 'S2'));
sess = did2.query('base.session_id', 'exact_string', 'S1');
isa_ = @(c) did2.query('', 'isa', c);
names = @(q) cellfun(@(h) char(h.get('base.name')), db.search(q), 'UniformOutput', false);
all_ = db.search(did2.query());
expect = @(q) cellfun(@(h) char(h.get('base.name')), all_(cellfun(@(h) q.matches(h), all_)), ...
    'UniformOutput', false);
valueIds = @(q) valueRowIds(db, q);
searchIds = @(q) cellfun(@(h) char(did2.document.idOf(h)), db.search(q), 'UniformOutput', false);
% the small `or` (demoB, demoArray) beside the big demoA: the session leads
walked = (((isa_('demoB') | isa_('demoArray')) & isa_('demoA')) | isa_('demoC')) & sess;
% the small demoB beside a big `or`: demoB leads its branch
started = (((isa_('demoA') | isa_('demoArray')) & isa_('demoB')) | isa_('demoC')) & sess;
for q = {walked, started}
    verifyEqual(testCase, names(q{1}), {'b1', 'b2', 'b3', 'c1', 'c2'});
    verifyEqual(testCase, names(q{1}), expect(q{1}));
    verifyEqual(testCase, valueIds(q{1}), searchIds(q{1}));
    details = planDetails(db, q{1});
    verifyFalse(testCase, any(contains(details, 'SCAN documents')), ...
        sprintf('every document was scanned: %s', strjoin(details, ' | ')));
end
r = db.testHookExplain(started);
verifyEqual(testCase, numel(strfind(r.sql, 'IN (SELECT sc.doc_id')), 2, r.sql);
end

function ids = valueRowIds(db, q)
% the doc_id of each row searchValues returns for Q, in its order
rows = db.searchValues(q, {'base.name'});
ids = {rows.doc_id};
end

function testTheClassCountsFollowTheWrites(testCase)
% the counts that pick the plan are read again once enough documents were
% added: a class that grew past 1/8 of its session stops leading
db = testCase.TestData.db;
for k = 1:16
    db.add(asV1(makeDemoA(sprintf('a%02d', k), 'x'), 'S1'));
end
db.add(asV1(makeDemoB('b0', 'x', 'p'), 'S1'));
q = did2.query('', 'isa', 'demoB') & did2.query('base.session_id', 'exact_string', 'S1');
r = db.testHookExplain(q);
verifySubstring(testCase, r.sql, 'IN (SELECT sc.doc_id');
list = cell(1, 120);
for k = 1:120
    list{k} = asV1(makeDemoB(sprintf('b%03d', k), 'x', 'p'), 'S1');
end
db.add(list);
r = db.testHookExplain(q);
verifyFalse(testCase, contains(r.sql, 'IN (SELECT sc.doc_id'), r.sql);
verifyEqual(testCase, numel(db.search(q)), 121);
end

function doc = makeDemoC(name, sess, edges)
doc = did2.document.blank('demoC');
doc = doc.set('session_id', sess);
doc = doc.set('name', name);
doc = doc.set('value', name);
doc = doc.set('depends_on', struct('name', edges(:, 1)', 'document_id', edges(:, 2)'));
end

function testGetReadsTheSessionIdFromTheEdge(testCase)
% did2.document/get's base.session_id alias reads a `session_id` edge of a
% document with no base.session_id field
doc = withSessionEdge(makeDemoA('edge', 'e'));
verifyFalse(testCase, isfield(doc.toStruct(), 'base'));
verifyEqual(testCase, doc.get('base.session_id'), 'session-edge');
end

function doc = withSessionEdge(doc)
%WITHSESSIONEDGE The same document with its session id on an edge, not the field.
arguments
    doc (1,1) did2.document
end
s = doc.toStruct();
sid = s.session_id;
s = rmfield(s, 'session_id');
s.depends_on = struct('name', 'session_id', 'document_id', sid);
doc = did2.document(s);
end

function doc = asV1(doc, sid)
%ASV1 The flat fixture document DOC carried as a did_v1 document in session
%   SID: its root fields in a `base` block (base.session_id SID), its own
%   fields in its class's block, its chain by class_name, stamped did_v1.
s = doc.toStruct();
cls = char(s.document_class.class_name);
own = setdiff(fieldnames(s), {'document_class', 'depends_on', 'files', 'file', ...
    'id', 'session_id', 'name', 'datestamp', 'creation_timestamp'}, 'stable');
v1 = struct();
sc = s.document_class.superclasses;
v1.document_class = struct('class_name', cls, 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {sc.class_name}), 'schema_version', 'did_v1');
deps = s.depends_on;
if isempty(deps)
    v1.depends_on = struct('name', {}, 'value', {});
else
    v1.depends_on = struct('name', {deps.name}, 'value', {deps.document_id});
end
v1.base = struct('id', s.id, 'session_id', sid, 'name', s.name, ...
    'datestamp', '2024-06-01T12:00:00.000Z');
blk = struct();
for k = 1:numel(own)
    blk.(own{k}) = s.(own{k});
end
v1.(cls) = blk;
doc = did2.document(v1);
end

% ---- helpers ----

function details = planDetails(db, q)
% the rows of SQLite's EXPLAIN QUERY PLAN for Q's search
r = db.testHookExplain(q);
details = {r.plan.detail};
end

function doc = makeDemoA(name, value)
doc = did2.document.blank('demoA');
doc = doc.set('session_id', sprintf('session-%s', name));
doc = doc.set('name', name);
doc = doc.set('value', value);
end

% ---- the creation timestamp, BOTH VINTAGES ------------------------------
%
% REGRESSION TEST, and the regression is the reason this block exists rather
% than a hypothetical. V_eta renamed `base.datestamp` ->
% `base.creation_timestamp` (signed 2026-08-13) and the outbound rename in
% v1_to_v2 strips the old key from every migrated body. `addOne` still
% required `base.datestamp`, so it threw did2:database:missingField on EVERY
% migrated document and ndi.migrate.local could not write one.
%
% IT WAS INVISIBLE FOR A DAY, AND THE REASON IS STRUCTURAL: every DID-side
% corpus test validates IN MEMORY and never opens a database. Only
% ndi.migrate.local writes. So testCorpusPRED stayed green across the whole
% window while the real migration path was broken end to end, and it was the
% FIRST RUN of the NDI-side PRED end-to-end test that surfaced it.
%
% Both directions are pinned. `blank()` fills whichever name the loaded
% schema declares, so each test SETS its key explicitly and REMOVES the other
% -- a document carrying both would pass under any implementation and prove
% nothing.

function testAddAcceptsTheVEtaCreationTimestamp(testCase)
db = testCase.TestData.db;
doc = withOnlyTimeKey(makeDemoA('eta', 'v'), 'creation_timestamp');
db.add(doc, 'Validate', false);
verifyEqual(testCase, db.count(), 1, ...
    'a V_eta document (base.creation_timestamp) was refused by the database');
end

function testAddStillAcceptsTheDidV1Datestamp(testCase)
% The old spelling must keep working: a database may hold pre-migration
% documents, and a one-way rename here would refuse them.
db = testCase.TestData.db;
doc = asV1(makeDemoA('v1', 'v'), 'S1');   % a did_v1 document: base.datestamp
verifyTrue(testCase, isfield(doc.toStruct().base, 'datestamp'));
verifyFalse(testCase, isfield(doc.toStruct().base, 'creation_timestamp'));
db.add(doc, 'Validate', false);
verifyEqual(testCase, db.count(), 1, ...
    'a did_v1 document (base.datestamp) was refused by the database');
end

function testADocumentWithNeitherTimeKeyIsRefusedNamingBoth(testCase)
% Carrying neither is a REAL fault and must still throw -- accepting it would
% put a NULL into a NOT NULL column. The message names both spellings so the
% next reader is not sent looking for the wrong field.
db = testCase.TestData.db;
doc = withOnlyTimeKey(makeDemoA('none', 'v'), '');
err = '';
try
    db.add(doc, 'Validate', false);
catch thrown
    err = thrown.identifier;
    msg = thrown.message;
end
verifyEqual(testCase, err, 'did2:database:missingField', ...
    'a document with no creation time was accepted');
verifySubstring(testCase, msg, 'creation_timestamp');
verifySubstring(testCase, msg, 'datestamp');
end

function verifySubstring(testCase, haystack, needle)
verifyTrue(testCase, contains(haystack, needle), sprintf( ...
    'the error message does not name %s: %s', needle, haystack));
end

function doc = withOnlyTimeKey(doc, keep)
%WITHONLYTIMEKEY Leave exactly one of the two creation-time keys populated.
%   `keep` is 'creation_timestamp', 'datestamp', or '' for neither.
s = doc.toStruct();
for name = {'creation_timestamp', 'datestamp'}
    f = name{1};
    if isfield(s, f)
        s = rmfield(s, f);
    end
end
if ~isempty(keep)
    s.(keep) = '2024-06-01T12:00:00.000Z';
end
doc = did2.document(s);
end

function doc = makeDemoB(name, valueA, valueB)
doc = did2.document.blank('demoB');
doc = doc.set('session_id', sprintf('session-%s', name));
doc = doc.set('name', name);
doc = doc.set('value', valueA);
doc = doc.set('value_b', valueB);
end

function doc = makeDemoArray(name, axes)
doc = did2.document.blank('demoArray');
doc = doc.set('session_id', sprintf('session-%s', name));
doc = doc.set('name', name);
doc = doc.set('axes', axes);
end

% ---- step 4: queryable scalar values in queryable_scalar_elem ----
%
% Until 2026-10-06 each queryable scalar path was a q_<flat> STORED
% generated column on `documents`, with its own index: 675 of them for the
% V_eta schema, which every insert had to maintain. The values now live in
% queryable_scalar_elem, one row per value a document has. These tests
% replace the generated-column ones.

function testScalarSidecarAtCreateAndNoGeneratedColumns(testCase)
db = testCase.TestData.db;
paths = db.testHookQueryableScalarPaths();
verifyTrue(testCase, all(ismember({'name', 'id', 'value'}, paths)));
n = mksqlite(db.testHookDbId(), ['SELECT COUNT(*) AS n FROM pragma_table_xinfo(''documents'') ' ...
    'WHERE name LIKE ''q\_%'' ESCAPE ''\''']);
verifyEqual(testCase, double(n.n), 0, 'no generated columns on documents');
mksqlite(db.testHookDbId(), 'SELECT doc_id, path, value_text, value_num, value_raw FROM queryable_scalar_elem LIMIT 0');
end

function testIndexedScalarMatchesFallback(testCase)
% Searching by base.name goes through the side table and returns the
% same documents as the in-memory evaluator.
db = testCase.TestData.db;
d1 = makeDemoA('alice', 'a1'); db.add(d1);
d2 = makeDemoA('bob',   'a2'); db.add(d2);
hits = db.search(did2.query('name', 'exact_string', 'alice'));
verifyEqual(testCase, numel(hits), 1);
verifyEqual(testCase, did2.document.idOf(hits{1}), did2.document.idOf(d1));
hits = db.search(did2.query('name', '~exact_string', 'alice'));
verifyEqual(testCase, numel(hits), 1);
verifyEqual(testCase, did2.document.idOf(hits{1}), did2.document.idOf(d2));
r = db.testHookExplain(did2.query('name', 'exact_string', 'alice'));
verifyTrue(testCase, any(contains({r.plan.detail}, 'qse_path_text')), ...
    sprintf('plan: %s', strjoin({r.plan.detail}, ' | ')));
end

function testScalarValuesStoredAtInsert(testCase)
db = testCase.TestData.db;
doc = makeDemoA('carol', 'cv');
db.add(doc);
rows = mksqlite(db.testHookDbId(), ...
    'SELECT path, value_text FROM queryable_scalar_elem WHERE doc_id = ? ORDER BY path', ...
    did2.document.idOf(doc));
got = containers.Map({rows.path}, cellfun(@char, {rows.value_text}, 'UniformOutput', false));
verifyEqual(testCase, got('name'), 'carol');
verifyEqual(testCase, got('value'), 'cv');
db.remove(did2.document.idOf(doc));
n = mksqlite(db.testHookDbId(), 'SELECT COUNT(*) AS n FROM queryable_scalar_elem WHERE doc_id = ?', ...
    did2.document.idOf(doc));
verifyEqual(testCase, double(n.n), 0, 'removed with the document');
end

function testAnOldLayoutDatabaseIsConvertedOnOpen(testCase)
% A database written before queryable_scalar_elem: a q_ generated column
% with its documents_q_ index, and no side-table rows. Opening it drops
% the column and the index, fills the side table from the bodies, and
% keeps every document.
db = testCase.TestData.db;
d1 = makeDemoA('alice', 'a1'); db.add(d1);
d2 = makeDemoB('bob', 'a2', 'b2'); db.add(d2);
id = db.testHookDbId();
mksqlite(id, ['ALTER TABLE documents ADD COLUMN q_base_name TEXT ' ...
    'GENERATED ALWAYS AS (json_extract(body, ''$.base.name'')) VIRTUAL']);
mksqlite(id, 'CREATE INDEX documents_q_base_name ON documents(q_base_name)');
mksqlite(id, 'DELETE FROM queryable_scalar_elem');
mksqlite(id, 'DELETE FROM meta WHERE key = ?', 'queryable_scalar_paths');
db.close();

db2 = did2.database.sqlitedb(testCase.TestData.tmpFile);
cleanup = onCleanup(@() db2.close()); %#ok<NASGU>
id2 = db2.testHookDbId();
n = mksqlite(id2, ['SELECT COUNT(*) AS n FROM pragma_table_xinfo(''documents'') ' ...
    'WHERE name LIKE ''q\_%'' ESCAPE ''\''']);
verifyEqual(testCase, double(n.n), 0, 'the generated column is gone');
n = mksqlite(id2, 'SELECT COUNT(*) AS n FROM sqlite_master WHERE name = ''documents_q_base_name''');
verifyEqual(testCase, double(n.n), 0, 'and its index');
verifyEqual(testCase, db2.count(), 2);
hits = db2.search(did2.query('name', 'exact_string', 'bob'));
verifyEqual(testCase, numel(hits), 1);
verifyEqual(testCase, did2.document.idOf(hits{1}), did2.document.idOf(d2));
n = mksqlite(id2, 'SELECT COUNT(*) AS n FROM queryable_scalar_elem WHERE path = ''name''');
verifyEqual(testCase, double(n.n), 2, 'the side table is filled from the bodies');
end

% ---- step 5: queryable_array_elem sidecar ----

function testSidecarPopulatedAtInsert(testCase)
% A demoArray document with three axes should yield three sidecar rows
% for each queryable sub-field path.
db = testCase.TestData.db;
axes = struct('name', {'x','y','z'}, 'unit', {'um','um','deg'}, ...
    'size', {10, 20, 5});
doc = makeDemoArray('layered', axes);
db.add(doc);
rows = mksqlite(db.testHookDbId(), ...
    'SELECT path, elem_index, value_text, value_num FROM queryable_array_elem ORDER BY path, elem_index');
verifyEqual(testCase, numel(rows), 6);
% mksqlite returns N x 1 struct arrays; flatten via comma-list packing so
% shape mismatches don't trip the equality checks below.
unitMask = strcmp({rows.path}, 'axes[*].unit');
unitRows = rows(unitMask);
unitValues = cellfun(@char, {unitRows.value_text}, 'UniformOutput', false);
verifyEqual(testCase, unitValues, {'um','um','deg'});
sizeMask = strcmp({rows.path}, 'axes[*].size');
sizeRows = rows(sizeMask);
sizeValues = [sizeRows.value_num];
verifyEqual(testCase, sizeValues(:)', [10 20 5]);
end

function testManyRowsCrossTheStatementChunks(testCase)
% Rows are written several to a statement, chunked under SQLite's
% bound-variable limit (999: 199 sidecar rows, 333 links per statement).
% A document with more than that must store every row, in order.
db = testCase.TestData.db;
n = 450;
axes = struct('name', repmat({'a'}, 1, n), 'unit', arrayfun(@(k) sprintf('u%d', k), 1:n, ...
    'UniformOutput', false), 'size', num2cell(1:n));
doc = makeDemoArray('many', axes);
db.add(doc);
id = did2.document.idOf(doc);
rows = mksqlite(db.testHookDbId(), ['SELECT elem_index, value_num FROM queryable_array_elem ' ...
    'WHERE doc_id = ? AND path = ? ORDER BY rowid'], id, 'axes[*].size');
verifyEqual(testCase, [rows.elem_index], 1:n, 'every element, in order');
verifyEqual(testCase, [rows.value_num], 1:n);
rows = mksqlite(db.testHookDbId(), ['SELECT value_text FROM queryable_array_elem ' ...
    'WHERE doc_id = ? AND path = ? ORDER BY rowid'], id, 'axes[*].unit');
verifyEqual(testCase, cellfun(@char, {rows.value_text}, 'UniformOutput', false), ...
    arrayfun(@(k) sprintf('u%d', k), 1:n, 'UniformOutput', false));

m = 700;
d = makeDemoA('links', 'x');
d = d.set('depends_on', struct('name', repmat({'parent'}, 1, m), ...
    'document_id', arrayfun(@(k) sprintf('id-%d', k), 1:m, 'UniformOutput', false)));
db.add(d, 'Validate', false);
links = mksqlite(db.testHookDbId(), ...
    'SELECT document_id FROM depends_on WHERE doc_id = ? ORDER BY rowid', did2.document.idOf(d));
verifyEqual(testCase, cellfun(@char, {links.document_id}, 'UniformOutput', false), ...
    arrayfun(@(k) sprintf('id-%d', k), 1:m, 'UniformOutput', false));
sc = mksqlite(db.testHookDbId(), ...
    'SELECT classname FROM superclasses WHERE doc_id = ? ORDER BY rowid', did2.document.idOf(d));
verifyEqual(testCase, sort(cellfun(@char, {sc.classname}, 'UniformOutput', false)), sort({'base', 'demoA'}));
end

function testADocumentWithoutArrayBlocksWritesNoSidecarRows(testCase)
db = testCase.TestData.db;
d = makeDemoA('plain', 'x');
db.add(d);
n = mksqlite(db.testHookDbId(), ...
    'SELECT COUNT(*) AS n FROM queryable_array_elem WHERE doc_id = ?', did2.document.idOf(d));
verifyEqual(testCase, double(n.n), 0);
end

function testSidecarRoutesIndexedStarSearch(testCase)
% A search on the indexed array path should hit the sidecar and return
% the same docs as the in-memory evaluator.
db = testCase.TestData.db;
ax1 = struct('name', {'x','y'}, 'unit', {'um','um'}, 'size', {1, 2});
ax2 = struct('name', {'x'},     'unit', {'deg'},     'size', {3});
d1 = makeDemoArray('d1', ax1); db.add(d1);
d2 = makeDemoArray('d2', ax2); db.add(d2);
hits = db.search(did2.query('axes[*].unit', 'exact_string', 'deg'));
verifyEqual(testCase, numel(hits), 1);
verifyEqual(testCase, did2.document.idOf(hits{1}), did2.document.idOf(d2));
end

function testSidecarNumericComparisonRoutes(testCase)
% lessthan against the INTEGER-affinity `size` sub-field should land
% on value_num via the sidecar and select the right doc.
db = testCase.TestData.db;
big = struct('name', {'x'}, 'unit', {'um'}, 'size', {1000});
small = struct('name', {'x'}, 'unit', {'um'}, 'size', {5});
d1 = makeDemoArray('big',   big);   db.add(d1);
d2 = makeDemoArray('small', small); db.add(d2);
hits = db.search(did2.query('axes[*].size', 'lessthan', 10));
verifyEqual(testCase, numel(hits), 1);
verifyEqual(testCase, hits{1}.get('name'), 'small');
end

function testSidecarRemovedOnDocDelete(testCase)
% Deleting the document should cascade to queryable_array_elem.
db = testCase.TestData.db;
axes = struct('name', {'x'}, 'unit', {'um'}, 'size', {7});
doc = makeDemoArray('delme', axes);
db.add(doc);
docId = did2.document.idOf(doc);
preRows = mksqlite(db.testHookDbId(), ...
    'SELECT COUNT(*) AS n FROM queryable_array_elem WHERE doc_id = ?', docId);
verifyEqual(testCase, double(preRows(1).n), 2);
db.remove(docId);
postRows = mksqlite(db.testHookDbId(), ...
    'SELECT COUNT(*) AS n FROM queryable_array_elem WHERE doc_id = ?', docId);
verifyEqual(testCase, double(postRows(1).n), 0);
end

function testSidecarMetaTracksPathSet(testCase)
% The configured array-paths set should be recorded in the meta table
% so the next open can detect a mismatch.
db = testCase.TestData.db;
row = mksqlite(db.testHookDbId(), ...
    'SELECT value FROM meta WHERE key = ?', 'queryable_array_paths');
verifyEqual(testCase, numel(row), 1);
parts = strsplit(char(row(1).value), char(10));
expected = {'axes[*].size', 'axes[*].unit'};
verifyEqual(testCase, sort(parts), expected);
end

function testSidecarReconcileRepopulates(testCase)
% Manually clobber the sidecar's path set in `meta` and wipe its rows
% to simulate a previous schema generation. Reopening should rebuild
% the sidecar from the stored bodies under the current path set.
db = testCase.TestData.db;
axes = struct('name', {'x','y'}, 'unit', {'um','deg'}, 'size', {1, 2});
doc = makeDemoArray('reb', axes);
db.add(doc);
docId = did2.document.idOf(doc);
mksqlite(db.testHookDbId(), 'DELETE FROM queryable_array_elem');
mksqlite(db.testHookDbId(), ...
    'INSERT OR REPLACE INTO meta(key, value) VALUES(?, ?)', ...
    'queryable_array_paths', 'stale.other[*].field');
db.close();

db2 = did2.database.sqlitedb(testCase.TestData.tmpFile);
cleanup = onCleanup(@() db2.close()); %#ok<NASGU>
rows = mksqlite(db2.testHookDbId(), ...
    'SELECT COUNT(*) AS n FROM queryable_array_elem WHERE doc_id = ?', docId);
verifyEqual(testCase, double(rows(1).n), 4);
% A search on the indexed path now goes through the rebuilt sidecar.
hits = db2.search(did2.query('axes[*].unit', 'exact_string', 'deg'));
verifyEqual(testCase, numel(hits), 1);
end

function ok = tryDropColumn(dbid, table, column)
% SQLite refuses ALTER TABLE DROP COLUMN if the column has a dependent
% index, so drop the matching `<table>_<column>` index first. Returns
% false on any SQL failure (older mksqlite without DROP COLUMN support).
try
    mksqlite(dbid, sprintf('DROP INDEX IF EXISTS %s_%s', table, column));
    mksqlite(dbid, sprintf('ALTER TABLE %s DROP COLUMN %s', table, column));
    ok = true;
catch
    ok = false;
end
end

% ---- v1 documents in the v2 database ([passthrough stays v1: how]) ----
%
% Decided by Jess Haley, 2026-10-24 [passthrough stays v1: how] (did-schema
% V_eta_go_forward_class_audit.md): "a v1 document is stored in the same V2
% database, with V_eta validation skipped for it and counted". A document
% stamped 'did_v1' is stored WITHOUT V_eta validation, add's report counts it,
% countV1 counts what is held, and reading it back gives the stored body.

function testAV1DocumentIsStoredWithoutValidationAndCounted(testCase)
db = testCase.TestData.db;
body = makeV1Body('aaaa1111bbbb2222_v1passthrough01');
% The counterpart first: the same body UNSTAMPED is validated, and V_eta
% validation refuses it (an undeclared v1 field), so a pass below is the skip.
unstamped = body;
unstamped.document_class = rmfield(unstamped.document_class, 'schema_version');
refused = false;
try
    db.add(did2.document(unstamped));
catch
    refused = true;
end
verifyTrue(testCase, refused, ...
    'the unstamped v1 body validated; this test would prove nothing');
verifyEqual(testCase, db.count(), 0);

report = db.add(did2.document(body));
verifyEqual(testCase, report.documents, 1, 'the denominator comes first');
verifyEqual(testCase, report.v1_not_validated, 1);
verifyEqual(testCase, report.validated, 0);
verifyEqual(testCase, report.not_validated_by_request, 0);
[nV1, nTotal] = db.countV1();
verifyEqual(testCase, nV1, 1);
verifyEqual(testCase, nTotal, 1);
end

function testAV1DocumentReadsBackAsStored(testCase)
db = testCase.TestData.db;
body = makeV1Body('aaaa1111bbbb2222_v1passthrough02');
db.add(did2.document(body));
got = db.get(body.base.id).toStruct();
verifyTrue(testCase, isequaln(got, body), ...
    'a did_v1 document must read back as the stored body');
hits = db.search(did2.query('base.id', 'exact_string', body.base.id));
verifyNumElements(testCase, hits, 1);
verifyTrue(testCase, isequaln(hits{1}.toStruct(), body));
end

function testAMixedBatchCountsEachKind(testCase)
db = testCase.TestData.db;
v1 = did2.document(makeV1Body('aaaa1111bbbb2222_v1passthrough03'));
v2 = makeDemoA('mixed', 'm3');
report = db.add({v2, v1});
verifyEqual(testCase, report.documents, 2);
verifyEqual(testCase, report.validated, 1);
verifyEqual(testCase, report.v1_not_validated, 1);
verifyEqual(testCase, report.validated + report.v1_not_validated ...
    + report.not_validated_by_request, report.documents);
[nV1, nTotal] = db.countV1();
verifyEqual(testCase, [nV1, nTotal], [1, 2]);
end

function testValidateFalseIsCountedSeparately(testCase)
db = testCase.TestData.db;
report = db.add(makeDemoA('noval', 'n4'), 'Validate', false);
verifyEqual(testCase, report.not_validated_by_request, 1);
verifyEqual(testCase, report.v1_not_validated, 0);
end

function b = makeV1Body(id)
% A did_v1 body as NDI v1 writes it: a numeric class_version, superclasses by
% `definition`, depends_on by `value`, base.datestamp, and a field the V_eta
% class of the same name does not declare. Its class name is one the fixture
% schema holds, so a read that rehydrated it against that class would change
% `axes` (a 0x0 double here) to a struct array.
b = struct();
b.document_class = struct( ...
    'definition', '$NDIDOCUMENTPATH/demoArray.json', ...
    'validation', '$NDISCHEMAPATH/demoArray_schema.json', ...
    'class_name', 'demoArray', ...
    'property_list_name', 'demoArray', ...
    'class_version', 1, ...
    'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'), ...
    'schema_version', 'did_v1');
b.depends_on = struct('name', 'underlying', 'value', 'aaaa1111bbbb2222_0000000000000001');
b.base = struct('id', id, 'session_id', 'aaaa1111bbbb2222_session00000001', ...
    'name', 'v1 passthrough', 'datestamp', '2024-06-01T12:00:00.000Z');
b.demoArray = struct('axes', [], 'legacy_v1_field', 'only v1 has this');
end
