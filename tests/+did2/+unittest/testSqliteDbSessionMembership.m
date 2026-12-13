function tests = testSqliteDbSessionMembership
% testSqliteDbSessionMembership - the session index of did2.database.sqlitedb
%   on the minimal fixture schema, the dropped documents.session_id, and the
%   two table fixes.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-01 [session membership is its own table]: "SQLite keeps
%   membership in its own link table `session_membership (session_id,
%   document_id, via)`, primary key over all three, a foreign key to
%   `documents` with cascade, an index on `document_id`, maintained on add and
%   remove and rebuildable by one function from the stated links;
%   `documents.session_id` is dropped with the switch; `queryable_array_elem`
%   gets a primary key and `derived_deps` a foreign key to its row"
%   (did-schema #414).
%
%   The index is built from stated membership ('stated'). The fixture's
%   classes state no session (no interaction, no frame), so its flat
%   documents have no row; a carried did_v1 document's row is its own
%   base.session_id (via 'base.session_id'), which the `base.session_id`
%   query, sessionOfId and jsonById read. The documents table has no
%   session_id column, and a database written with one is converted on
%   open. Databases written before the index and before the two fixes are
%   opened and converted. Until 2026-12-12 this file tested the 'session_id'
%   mode (each document's row its documents.session_id); that mode is removed
%   with the column. The stated derivation is testSqliteDbSessionMembershipStated.
%
%   The whole file is filtered out if mksqlite is not on the MATLAB path.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
if isempty(which('mksqlite'))
    assumeFail(testCase, ...
        'mksqlite is not on the MATLAB path; skipping the v2 SQLite session-index tests.');
end
thisDir = fileparts(mfilename('fullpath'));
did2.schema.cache.setSchemaPath(fullfile(fileparts(thisDir), 'fixtures', 'schema_minimal'));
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

% ---- the index ----

function testTheModeIsStated(testCase)
verifyEqual(testCase, testCase.TestData.db.sessionMembershipMode(), 'stated');
end

function testTheTableHasItsKeysAndIndex(testCase)
id = testCase.TestData.db.testHookDbId();
t = mksqlite(id, 'SELECT sql FROM sqlite_master WHERE type = ''table'' AND name = ''session_membership''');
verifyNumElements(testCase, t, 1);
verifySubstring(testCase, t(1).sql, 'PRIMARY KEY (session_id, document_id, via)');
verifySubstring(testCase, t(1).sql, 'REFERENCES documents(id) ON DELETE CASCADE');
i = mksqlite(id, ['SELECT sql FROM sqlite_master WHERE type = ''index'' ' ...
    'AND name = ''session_membership_document_id''']);
verifyNumElements(testCase, i, 1);
verifySubstring(testCase, i(1).sql, 'session_membership(document_id)');
end

function testTheDocumentsTableHasNoSessionId(testCase)
% [session membership is its own table]: "documents.session_id is dropped"
id = testCase.TestData.db.testHookDbId();
c = mksqlite(id, 'SELECT COUNT(*) AS n FROM pragma_table_xinfo(''documents'') WHERE name = ''session_id''');
verifyEqual(testCase, double(c.n), 0);
ix = mksqlite(id, ['SELECT 1 AS hit FROM sqlite_master WHERE type = ''index'' ' ...
    'AND name = ''documents_session_id''']);
verifyEmpty(testCase, ix);
end

function testEachV1DocumentIsInItsBaseSessionId(testCase)
db = testCase.TestData.db;
a = makeV1Body('aaaa1111bbbb2222_sessrows_000001', 'sess-1');
b = makeV1Body('aaaa1111bbbb2222_sessrows_000002', 'sess-2');
c = makeV1Body('aaaa1111bbbb2222_sessrows_000003', 'sess-1');
db.add({did2.document(a), did2.document(b)});
db.add(did2.document(c));
db.add(demoA('alice', 'sess-1'));   % a flat document states no session
rows = db.sessionMembership();
fprintf('testEachV1DocumentIsInItsBaseSessionId: %d rows for %d documents\n', numel(rows), db.count());
verifyNumElements(testCase, rows, 3);
verifyEqual(testCase, unique({rows.via}), {'base.session_id'});
verifyEqual(testCase, db.sessionsOf(a.base.id), {'sess-1'});
verifyEqual(testCase, db.sessionsOf(b.base.id), {'sess-2'});
verifyEqual(testCase, db.sessionMembers('sess-1'), sort({a.base.id, c.base.id}));
verifyEqual(testCase, db.sessionMembers('no-such-session'), {});
end

function testTheSessionReadsReadTheIndex(testCase)
% the `base.session_id` query, sessionOfId and jsonById read a document's
% base.session_id from the index: a did_v1 document's, and none for a flat
% document (its top-level `session_id` is a field like any other)
db = testCase.TestData.db;
a = makeV1Body('aaaa1111bbbb2222_sessreads_00001', 'sess-1');
b = makeV1Body('aaaa1111bbbb2222_sessreads_00002', 'sess-2');
f = demoA('alice', 'sess-1');
db.add({did2.document(a), did2.document(b), f});
hits = db.searchIds(did2.query('base.session_id', 'exact_string', 'sess-1'));
verifyEqual(testCase, hits, {a.base.id});
hits = db.searchIds(did2.query('session_id', 'exact_string', 'sess-1'));
verifyEqual(testCase, hits, {did2.document.idOf(f)}, 'the flat field is read as a field');
[found, sid] = db.sessionOfId(b.base.id);
verifyTrue(testCase, found);
verifyEqual(testCase, sid, 'sess-2');
[found, sid] = db.sessionOfId(did2.document.idOf(f));
verifyTrue(testCase, found);
verifyEqual(testCase, sid, '');
rows = db.jsonById({a.base.id, did2.document.idOf(f)}, {'name'});
verifyEqual(testCase, rows(1).session_id, 'sess-1');
verifyEqual(testCase, rows(2).session_id, '');
% negated: a document with no base.session_id matches
neg = rowSorted(db.searchIds(did2.query('base.session_id', '~exact_string', 'sess-1')));
verifyEqual(testCase, neg, rowSorted({b.base.id, did2.document.idOf(f)}));
end

function testTheMembershipQueryAgreesWithBaseSessionId(testCase)
% `member_of_session` (did-schema [session query is member_of_session]) and
% `base.session_id` find the same carried did_v1 documents, alone and AND-ed
% with isa
db = testCase.TestData.db;
s1 = 'aaaa1111bbbb2222_session00000001';
v = {makeV1Body('aaaa1111bbbb2222_sessionquery_v1', s1), ...
    makeV1Body('aaaa1111bbbb2222_sessionquery_v2', 'sess-2'), ...
    makeV1Body('aaaa1111bbbb2222_sessionquery_v3', s1)};
db.add(cellfun(@(x) did2.document(x), v, 'UniformOutput', false));
db.add({demoA('alice', s1), demoA('bob', 'sess-2')});
bySid = rowSorted(db.searchIds(did2.query('base.session_id', 'exact_string', s1)));
verifyEqual(testCase, bySid, rowSorted({v{1}.base.id, v{3}.base.id}));
byMembership = rowSorted(db.searchIds(did2.query('', 'member_of_session', s1)));
fprintf('testTheMembershipQueryAgreesWithBaseSessionId: %d of %d documents in %s by each\n', ...
    numel(byMembership), db.count(), s1);
verifyEqual(testCase, byMembership, bySid);
for sid = {s1, 'sess-2', 'no-such-session'}
    verifyEqual(testCase, ...
        rowSorted(db.searchIds(did2.query('', 'member_of_session', sid{1}))), ...
        rowSorted(db.searchIds(did2.query('base.session_id', 'exact_string', sid{1}))), sid{1});
    verifyEqual(testCase, ...
        rowSorted(db.searchIds(and(did2.query('', 'member_of_session', sid{1}), did2.query('', 'isa', 'demoArray')))), ...
        rowSorted(db.searchIds(and(did2.query('base.session_id', 'exact_string', sid{1}), did2.query('', 'isa', 'demoArray')))), ...
        ['isa demoArray in ' sid{1}]);
end
end

function testAV1DocumentIsInItsBaseSessionId(testCase)
db = testCase.TestData.db;
v1 = makeV1Body('aaaa1111bbbb2222_sessionindex_v1', 'aaaa1111bbbb2222_session00000001');
db.add(did2.document(v1));
verifyEqual(testCase, db.sessionsOf(v1.base.id), {v1.base.session_id});
end

function testADocumentWithNoSessionHasNoRow(testCase)
db = testCase.TestData.db;
a = demoA('nobody', '');
db.add(a, 'Validate', false);
verifyEqual(testCase, db.sessionsOf(did2.document.idOf(a)), {});
verifyEmpty(testCase, db.sessionMembership());
end

function testRemoveTakesTheRowsWithIt(testCase)
db = testCase.TestData.db;
a = makeV1Body('aaaa1111bbbb2222_sessremove_0001', 'sess-1');
b = makeV1Body('aaaa1111bbbb2222_sessremove_0002', 'sess-1');
db.add({did2.document(a), did2.document(b)});
db.remove(a.base.id);
rows = db.sessionMembership();
verifyNumElements(testCase, rows, 1);
verifyEqual(testCase, rows(1).document_id, b.base.id);
end

function testRebuildGivesTheSameRows(testCase)
db = testCase.TestData.db;
db.add({did2.document(makeV1Body('aaaa1111bbbb2222_sessrebuild_001', 'sess-1')), ...
    did2.document(makeV1Body('aaaa1111bbbb2222_sessrebuild_002', 'sess-2')), ...
    demoA('carol', 'sess-2')});
before = db.sessionMembership();
report = db.rebuildSessionMembership();
fprintf('testRebuildGivesTheSameRows: %d documents, %d rows, mode %s\n', ...
    report.documents, report.rows, report.mode);
verifyEqual(testCase, report.documents, 3);
verifyEqual(testCase, report.rows, 2);
verifyEqual(testCase, report.mode, 'stated');
verifyNotEmpty(testCase, report.derivation);
verifyEqual(testCase, db.sessionMembership(), before);
end

function testTheVerifyMatchesARebuild(testCase)
% verifySessionMembership (report only) compares the stored index with a
% full rebuild
db = testCase.TestData.db;
db.add({did2.document(makeV1Body('aaaa1111bbbb2222_sessverify_0001', 'sess-1')), ...
    did2.document(makeV1Body('aaaa1111bbbb2222_sessverify_0002', 'sess-2'))});
before = db.sessionMembership();
v = db.verifySessionMembership();
verifyEqual(testCase, v.documents, 2);
verifyEqual(testCase, v.mode, 'stated');
verifyEqual(testCase, v.rows_stored, 2);
verifyEqual(testCase, v.rows_rebuilt, 2);
verifyTrue(testCase, v.same);
verifyEqual(testCase, db.sessionMembership(), before, 'the check writes nothing');
end

function testAFailedAddWritesNoRow(testCase)
db = testCase.TestData.db;
a = did2.document(makeV1Body('aaaa1111bbbb2222_sessfailed_0001', 'sess-1'));
db.add(a);
verifyError(testCase, @() db.add({did2.document(makeV1Body( ...
    'aaaa1111bbbb2222_sessfailed_0002', 'sess-2')), a}), ?MException);
verifyEqual(testCase, db.sessionMembers('sess-2'), {});
verifyNumElements(testCase, db.sessionMembership(), 1);
end

function testADatabaseWithoutTheIndexGainsItOnOpen(testCase)
db = testCase.TestData.db;
a = makeV1Body('aaaa1111bbbb2222_sessgain_00001', 'sess-1');
b = makeV1Body('aaaa1111bbbb2222_sessgain_00002', 'sess-2');
db.add({did2.document(a), did2.document(b)});
db.close();
id = mksqlite(0, 'open', testCase.TestData.tmpFile);
mksqlite(id, 'DROP TABLE session_membership');
mksqlite(id, 'DELETE FROM meta WHERE key IN (''session_membership_mode'', ''session_membership_stale'')');
mksqlite(id, 'close');

db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
verifyEqual(testCase, db.sessionsOf(a.base.id), {'sess-1'});
verifyEqual(testCase, db.sessionsOf(b.base.id), {'sess-2'});
verifyNumElements(testCase, db.sessionMembership(), 2);
end

function testADatabaseWithASessionIdColumnIsConvertedOnOpen(testCase)
% a database written in the switch window: documents.session_id (indexed),
% and its index built in 'session_id' mode. Opened, the column and its index
% are gone, every document is kept in its order (rowid), and the index is
% rebuilt from the documents' stated links.
db = testCase.TestData.db;
a = makeV1Body('aaaa1111bbbb2222_sesscolumn_0001', 'sess-1');
f = demoA('alice', 'sess-1');
b = makeV1Body('aaaa1111bbbb2222_sesscolumn_0002', 'sess-2');
db.add(did2.document(a));
db.add(f);
db.add(did2.document(b));
order = db.allIds();
db.close();
id = mksqlite(0, 'open', testCase.TestData.tmpFile);
mksqlite(id, 'ALTER TABLE documents ADD COLUMN session_id TEXT');
mksqlite(id, 'UPDATE documents SET session_id = ''old-column''');
mksqlite(id, 'CREATE INDEX documents_session_id ON documents(session_id)');
mksqlite(id, 'DELETE FROM session_membership');
mksqlite(id, ['INSERT INTO session_membership(session_id, document_id, via) ' ...
    'SELECT session_id, id, ''session_id'' FROM documents']);
mksqlite(id, 'INSERT OR REPLACE INTO meta(key, value) VALUES(''session_membership_mode'', ''session_id'')');
mksqlite(id, 'close');

db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
id = db.testHookDbId();
c = mksqlite(id, 'SELECT COUNT(*) AS n FROM pragma_table_xinfo(''documents'') WHERE name = ''session_id''');
verifyEqual(testCase, double(c.n), 0, 'the column is dropped');
ix = mksqlite(id, ['SELECT 1 AS hit FROM sqlite_master WHERE type = ''index'' ' ...
    'AND name = ''documents_session_id''']);
verifyEmpty(testCase, ix, 'its index is dropped');
verifyEqual(testCase, db.allIds(), order, 'every document is kept, in its order');
verifyEqual(testCase, db.get(did2.document.idOf(f)).toStruct().name, 'alice');
rows = db.sessionMembership();
verifyEqual(testCase, unique({rows.via}), {'base.session_id'}, 'the index is rebuilt');
verifyEqual(testCase, db.sessionsOf(a.base.id), {'sess-1'});
verifyEqual(testCase, db.sessionsOf(did2.document.idOf(f)), {});
verifyEqual(testCase, db.sessionMembershipMode(), 'stated');
verifyTrue(testCase, db.verifySessionMembership('Quiet', true).same);
end

% ---- report only ----

function testTheCheckReportsItsDenominator(testCase)
% the fixture classes state no session (no interaction, no frame), and a
% flat document stores none, so each is `neither`; the carried v1 document
% agrees with its base.session_id; the check says so and changes nothing
db = testCase.TestData.db;
db.add({demoA('alice', 'sess-1'), demoA('bob', 'sess-2')});
v1 = makeV1Body('aaaa1111bbbb2222_sessionindex_v2', 'aaaa1111bbbb2222_session00000001');
db.add(did2.document(v1));
before = db.sessionMembership();
report = db.checkSessionMembership();
verifyEqual(testCase, report.documents, 3);
verifyEqual(testCase, report.with_session_id, 1);
verifyEqual(testCase, report.agree + report.agree_and_more + report.differ + ...
    report.derived_none + report.derived_only + report.neither, report.documents);
verifyEqual(testCase, report.agree, 1, 'the carried v1 document: its base.session_id');
verifyEqual(testCase, report.neither, 2);
verifyEqual(testCase, report.derivation.documents, 3);
verifyEqual(testCase, db.sessionMembership(), before, 'the check writes nothing');
end

% ---- queryable_array_elem gets a primary key ----

function testQueryableArrayElemHasAPrimaryKey(testCase)
db = testCase.TestData.db;
d = demoArray('axes', struct('name', {'x', 'y'}, 'unit', {'um', 'ms'}, 'size', {1, 2}));
db.add(d);
id = db.testHookDbId();
t = mksqlite(id, 'SELECT sql FROM sqlite_master WHERE type = ''table'' AND name = ''queryable_array_elem''');
verifySubstring(testCase, t(1).sql, 'PRIMARY KEY (doc_id, path, elem_index)');
r = mksqlite(id, 'SELECT doc_id, path, elem_index FROM queryable_array_elem ORDER BY rowid LIMIT 1');
verifyError(testCase, @() mksqlite(id, ['INSERT INTO queryable_array_elem' ...
    '(doc_id, path, elem_index) VALUES(?, ?, ?)'], r.doc_id, r.path, r.elem_index), ?MException);
end

function testAnOldQueryableArrayElemIsRekeyedOnOpen(testCase)
db = testCase.TestData.db;
d = demoArray('axes', struct('name', {'x', 'y'}, 'unit', {'um', 'ms'}, 'size', {1, 2}));
db.add(d);
n0 = mksqlite(db.testHookDbId(), 'SELECT COUNT(*) AS n FROM queryable_array_elem');
db.close();
id = mksqlite(0, 'open', testCase.TestData.tmpFile);
mksqlite(id, 'ALTER TABLE queryable_array_elem RENAME TO t');
mksqlite(id, 'DROP INDEX IF EXISTS qae_path_text');
mksqlite(id, 'DROP INDEX IF EXISTS qae_path_num');
mksqlite(id, 'DROP INDEX IF EXISTS qae_doc_id');
mksqlite(id, ['CREATE TABLE queryable_array_elem (' ...
    'doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,' ...
    'path TEXT NOT NULL, elem_index INTEGER NOT NULL, value_text TEXT, value_num REAL)']);
mksqlite(id, 'INSERT INTO queryable_array_elem SELECT doc_id, path, elem_index, value_text, value_num FROM t');
mksqlite(id, 'DROP TABLE t');
mksqlite(id, 'CREATE INDEX qae_doc_id ON queryable_array_elem(doc_id)');
mksqlite(id, 'close');

db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
id = db.testHookDbId();
t = mksqlite(id, 'SELECT sql FROM sqlite_master WHERE type = ''table'' AND name = ''queryable_array_elem''');
verifySubstring(testCase, t(1).sql, 'PRIMARY KEY (doc_id, path, elem_index)');
n1 = mksqlite(id, 'SELECT COUNT(*) AS n FROM queryable_array_elem');
verifyEqual(testCase, double(n1.n), double(n0.n), 'every row is kept');
for name = {'qae_path_text', 'qae_path_num', 'qae_doc_id'}
    ix = mksqlite(id, 'SELECT 1 AS hit FROM sqlite_master WHERE type = ''index'' AND name = ?', name{1});
    verifyNumElements(testCase, ix, 1, name{1});
end
hits = db.searchIds(did2.query('axes[*].unit', 'exact_string', 'ms'));
verifyEqual(testCase, hits, {did2.document.idOf(d)});
end

% ---- derived_deps gets a foreign key to its row ----

function testADroppedDerivedRowTakesItsIds(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'sess-1');
db.add(a);
db.derivedPut('ns', 'sc', 'k', '{}', 'v1', {did2.document.idOf(a)});
id = db.testHookDbId();
t = mksqlite(id, 'SELECT sql FROM sqlite_master WHERE type = ''table'' AND name = ''derived_deps''');
verifySubstring(testCase, t(1).sql, 'REFERENCES derived_rows(rid) ON DELETE CASCADE');
mksqlite(id, 'DELETE FROM derived_rows');
n = mksqlite(id, 'SELECT COUNT(*) AS n FROM derived_deps');
verifyEqual(testCase, double(n.n), 0);
verifyError(testCase, @() mksqlite(id, 'INSERT INTO derived_deps(rid, doc_id) VALUES(999, ''x'')'), ...
    ?MException, 'an id of no row is refused');
end

function testAnOldDerivedDepsGainsItsForeignKeyOnOpen(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'sess-1');
b = demoA('bob', 'sess-1');
db.add({a, b});
db.derivedPut('ns', 'sc', 'k', '{}', 'v1', {did2.document.idOf(a), did2.document.idOf(b)});
db.close();
id = mksqlite(0, 'open', testCase.TestData.tmpFile);
mksqlite(id, 'ALTER TABLE derived_deps RENAME TO t');
mksqlite(id, 'DROP INDEX IF EXISTS derived_deps_doc');
mksqlite(id, 'DROP INDEX IF EXISTS derived_deps_rid');
mksqlite(id, 'CREATE TABLE derived_deps (rid INTEGER NOT NULL, doc_id TEXT NOT NULL)');
mksqlite(id, 'INSERT INTO derived_deps SELECT rid, doc_id FROM t');
mksqlite(id, 'INSERT INTO derived_deps(rid, doc_id) VALUES(999, ''id-of-no-row'')');
mksqlite(id, 'DROP TABLE t');
mksqlite(id, 'close');

db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
id = db.testHookDbId();
t = mksqlite(id, 'SELECT sql FROM sqlite_master WHERE type = ''table'' AND name = ''derived_deps''');
verifySubstring(testCase, t(1).sql, 'REFERENCES derived_rows(rid) ON DELETE CASCADE');
verifyEqual(testCase, db.derivedDeps('ns', 'sc', 'k'), sort({did2.document.idOf(a), did2.document.idOf(b)}));
n = mksqlite(id, 'SELECT COUNT(*) AS n FROM derived_deps');
verifyEqual(testCase, double(n.n), 2, 'the id of no row is not copied');
verifyEqual(testCase, db.derivedGet('ns', 'sc', 'k', 'v1'), '{}');
% invalidation still works through the rebuilt table
db.remove(did2.document.idOf(a));
verifyEmpty(testCase, db.derivedGet('ns', 'sc', 'k', 'v1'));
n = mksqlite(id, 'SELECT COUNT(*) AS n FROM derived_deps');
verifyEqual(testCase, double(n.n), 0);
end

% ---- helpers ----

function x = rowSorted(x)
% a cellstr as a sorted row, whatever its orientation
x = reshape(sort(x), 1, []);
end

function doc = demoA(name, sid)
% a flat fixture document: the fixture's root declares `session_id`, a field
% at the top level like any other
doc = did2.document.blank('demoA');
doc = doc.set('session_id', sid);
doc = doc.set('name', name);
doc = doc.set('value', [name '-value']);
end

function doc = demoArray(name, axes)
doc = did2.document.blank('demoArray');
doc = doc.set('session_id', sprintf('session-%s', name));
doc = doc.set('name', name);
doc = doc.set('axes', axes);
end

function b = makeV1Body(id, sid)
% a did_v1 body as testSqliteDb's makeV1Body writes it (nested, base.id)
if nargin < 2
    sid = 'aaaa1111bbbb2222_session00000001';
end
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
b.base = struct('id', id, 'session_id', sid, ...
    'name', 'v1 passthrough', 'datestamp', '2024-06-01T12:00:00.000Z');
b.demoArray = struct('axes', [], 'legacy_v1_field', 'only v1 has this');
end
