function tests = testSqliteDbVersions
% testSqliteDbVersions - did2.database.sqlitedb's versions, retractions,
%   releases and erasure (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-18 [documents are versioned]; did-schema #420); and
%   the two database pieces the writer needs ([v2 writer design], 2026-12-18;
%   did-schema docs/plans/did_v2_writer_spec.md sections 7.3 and 10):
%   commitBatch (adds, new versions and retractions in one transaction) and
%   createRelease refusing staged terms (stagedTermsInUse); and the commit
%   log of [every write records its provenance] (Jess Haley, 2026-12-21):
%   commits, commitOf, history's commit_id, releaseProvenance; and the
%   staged-term list of writer spec section 10 (commitBatch's StagedTerms
%   and ResolvedTerms, stagedTerms); and a release waiting for staged
%   bindings in use ([adding a value to a fixed list is a widening], Jess
%   Haley, 2026-12-21: StagedBindings `documents`, ResolvedBindings,
%   stagedBindingsInUse); and the input files of a commit ([files belong to
%   the data they hold], [mapping tables travel with the dataset], Jess
%   Haley, 2026-12-27; VH-Lab/DID-matlab#753): Provenance.inputs,
%   commit_inputs, the input store and inputPath.
%
%   setupOnce copies the minimal fixture schema (tests/+did2/fixtures/
%   schema_minimal) twice: as it is (a schema whose root declares no version,
%   the shape every database was written in before versions), and with the
%   root's version fields added (`version`, required, default 1;
%   `version_reason`, `version_by`, `retracted`), as did-schema's root class
%   `document` declares them.
%
%   THE READS ARE UNCHANGED. Two tests prove that no read that existed before
%   versions answers differently:
%     - a database written before the version tables existed answers every
%       read (allIds, count, has, get, search, searchIds, sessionsOf)
%       identically before and after it is reopened and gains them;
%     - a database that holds history, a release and a retraction answers
%       every read exactly as a fresh database holding only the same current
%       documents (the search tables index the current versions only).
%
%   The whole file is filtered out if mksqlite is not on the MATLAB path.
%
%   Run with:  results = runtests('did2.unittest.testSqliteDbVersions');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
if isempty(which('mksqlite'))
    assumeFail(testCase, ...
        'mksqlite is not on the MATLAB path; skipping the v2 SQLite version tests.');
end
thisDir = fileparts(mfilename('fullpath'));
fixtureDir = fullfile(fileparts(thisDir), 'fixtures', 'schema_minimal');
plain = tempname;
mkdir(plain);
copyfile(fullfile(fixtureDir, '*.json'), plain);
versioned = tempname;
mkdir(versioned);
copyfile(fullfile(fixtureDir, '*.json'), versioned);
testCase.addTeardown(@() rmdir(plain, 's'));
testCase.addTeardown(@() rmdir(versioned, 's'));
addVersionFields(fullfile(versioned, 'base.json'));
testCase.TestData.plainDir = plain;
testCase.TestData.versionedDir = versioned;
did2.schema.cache.setSchemaPath(versioned);
end

function teardownOnce(~)
did2.schema.cache.resetSingleton();
end

function setup(testCase)
did2.schema.cache.setSchemaPath(testCase.TestData.versionedDir);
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

% ---- the reads are unchanged ----

function testADatabaseWrittenBeforeVersionsReadsTheSame(testCase)
% On the schema as it was (no version fields), a database written and then
% stripped of the version tables (as one written before them) answers every
% read the same once reopened, and every body is the text that was added.
testCase.TestData.db.close();
did2.schema.cache.setSchemaPath(testCase.TestData.plainDir);
file = [tempname() '.sqlite'];
cleanFile = onCleanup(@() deleteIfThere(file));
db = did2.database.sqlitedb(file);
[docs, queries] = fixtureDocs();
db.add(docs);
db.add(did2.document(makeV1Body('aaaa1111bbbb2222_versionsv1_00001')));
before = readsOf(db, queries);
dbid = db.testHookDbId();
for t = {'release_members', 'releases', 'document_versions', 'version_files', 'erasures'}
    mksqlite(dbid, ['DROP TABLE ' t{1}]);
end
db.close();
db = did2.database.sqlitedb(file);
cleanDb = onCleanup(@() db.close());
after = readsOf(db, queries);
verifyEqual(testCase, after, before);
% the stored text is the text each document was added as
rows = mksqlite(db.testHookDbId(), 'SELECT id, body FROM documents ORDER BY rowid');
for k = 1:numel(docs)
    verifyEqual(testCase, char(rows(k).body), docs{k}.toJSON());
end
verifyEqual(testCase, db.currentVersion(did2.document.idOf(docs{1})), 1, ...
    'a body that states no version is version 1');
clear cleanDb cleanFile
end

function testHistoryAndReleasesDoNotChangeAnyRead(testCase)
% A database holding earlier versions, a release and a retraction answers
% every read exactly as a fresh database holding only the current documents.
db = testCase.TestData.db;
[docs, queries] = fixtureDocs();
db.add(docs);
ids = cellfun(@did2.document.idOf, docs, 'UniformOutput', false);
db.createRelease('r1');
db.update(docs{2}.set('value', 'b2-fixed'), 'BasedOn', 1, 'Reason', 'mis-entered');
cur = db.get(ids{2});
db.update(cur.set('value', 'b2-final'), 'BasedOn', 2, 'Reason', 'checked again', 'By', 'tester');
db.retract(ids{3}, 'BasedOn', 1, 'Reason', 'wrong animal');
db.createRelease('r2');
current = cellfun(@(i) db.get(i), ids, 'UniformOutput', false);
file = [tempname() '.sqlite'];
cleanFile = onCleanup(@() deleteIfThere(file));
fresh = did2.database.sqlitedb(file);
cleanDb = onCleanup(@() fresh.close());
fresh.add(current);
verifyEqual(testCase, readsOf(db, queries), readsOf(fresh, queries));
% one hit per id: the search tables hold the current versions only
hits = db.search(did2.query('value', 'exact_string', 'b2-final'));
verifyNumElements(testCase, hits, 1);
verifyEmpty(testCase, db.search(did2.query('value', 'exact_string', 'b2')));
verifyEmpty(testCase, db.search(did2.query('value', 'exact_string', 'b2-fixed')));
clear cleanDb cleanFile
end

% ---- versions ----

function testABuiltDocumentIsVersionOne(testCase)
db = testCase.TestData.db;
d = demoA('alice', 'a1');
verifyEqual(testCase, d.get('version'), 1, 'the root''s default: version 1');
db.add(d);
id = did2.document.idOf(d);
verifyEqual(testCase, db.currentVersion(id), 1);
h = db.history(id);
verifyNumElements(testCase, h, 1);
verifyEqual(testCase, h(1).operation, 'add');
verifyTrue(testCase, h(1).current);
end

function testAnUpdateWritesTheNextVersionAndKeepsTheOld(testCase)
db = testCase.TestData.db;
d = demoA('alice', 'a1');
db.add({demoA('first', 'x'), d, demoA('last', 'z')});
id = did2.document.idOf(d);
order = db.allIds();
got = db.update(d.set('value', 'a1-fixed'), 'BasedOn', 1, 'Reason', 'typo', 'By', 'J. Tester');
verifyEqual(testCase, got.get('version'), 2);
verifyEqual(testCase, got.get('version_reason'), 'typo');
verifyEqual(testCase, got.get('version_by'), 'J. Tester');
verifyEqual(testCase, db.get(id).get('value'), 'a1-fixed');
verifyEqual(testCase, db.getAt(id, 1).get('value'), 'a1');
verifyEqual(testCase, db.getAt(id, 2).get('value'), 'a1-fixed');
verifyEqual(testCase, db.count(), 3, 'a version is not another document');
verifyEqual(testCase, db.allIds(), order, 'an updated document keeps its place');
h = db.history(id);
verifyEqual(testCase, [h.version], [1 2]);
verifyEqual(testCase, {h.operation}, {'add', 'update'});
verifyEqual(testCase, [h.current], [false true]);
verifyEqual(testCase, h(2).reason, 'typo');
verifyEqual(testCase, h(2).by, 'J. Tester');
verifyError(testCase, @() db.getAt(id, 3), 'did2:database:noSuchVersion');
end

function testAnUpdateIsRefusedUnlessBasedOnTheCurrentVersion(testCase)
db = testCase.TestData.db;
d = demoA('alice', 'a1');
db.add(d);
id = did2.document.idOf(d);
db.update(d.set('value', 'v2'), 'BasedOn', 1, 'Reason', 'first edit');
% a second writer that read version 1
verifyError(testCase, @() db.update(d.set('value', 'v2b'), 'BasedOn', 1, 'Reason', 'late'), ...
    'did2:database:staleVersion');
verifyError(testCase, @() db.update(d.set('value', 'v3'), 'Reason', 'no base'), ...
    'did2:database:noBasedOn');
verifyError(testCase, @() db.update(d.set('value', 'v3'), 'BasedOn', 2), ...
    'did2:database:noReason');
verifyError(testCase, @() db.update(demoA('nobody', 'n'), 'BasedOn', 1, 'Reason', 'r'), ...
    'did2:database:missingDocument');
% nothing of the refused writes was stored
verifyEqual(testCase, db.currentVersion(id), 2);
verifyEqual(testCase, db.get(id).get('value'), 'v2');
verifyNumElements(testCase, db.history(id), 2);
end

function testAVersionKeepsItsClass(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'a1');
db.add(a);
b = did2.document.blank('demoB');
b = b.set('session_id', 'session-alice');
b = did2.document(did2.document.setIdOf(b.toStruct(), did2.document.idOf(a)));
verifyError(testCase, @() db.update(b, 'BasedOn', 1, 'Reason', 'r', 'Validate', false), ...
    'did2:database:classChanged');
end

function testARetractionIsANewVersionNotADelete(testCase)
db = testCase.TestData.db;
d = demoA('alice', 'a1');
db.add(d);
id = did2.document.idOf(d);
r = db.retract(id, 'BasedOn', 1, 'Reason', 'wrong animal', 'By', 'tester');
verifyTrue(testCase, r.get('retracted'));
verifyEqual(testCase, r.get('version'), 2);
verifyTrue(testCase, db.has(id), 'a retracted document is still stored');
verifyEqual(testCase, db.getAt(id, 1).get('value'), 'a1');
h = db.history(id);
verifyEqual(testCase, {h.operation}, {'add', 'retract'});
verifyEqual(testCase, [h.retracted], [false true]);
verifyError(testCase, @() db.retract(id, 'BasedOn', 2, 'Reason', 'twice'), ...
    'did2:database:retracted');
% a retracted document may be written again, as a new version with a reason
% ([alternatives are ranked relations], Jess Haley, 2026-12-18)
again = db.update(d.set('value', 'again'), 'BasedOn', 2, 'Reason', 'right animal after all');
verifyEqual(testCase, again.get('version'), 3);
verifyFalse(testCase, isfield(again.toStruct(), 'retracted'));
verifyEqual(testCase, {db.history(id).operation}, {'add', 'retract', 'update'});
end

function testARetractedDocumentIsHiddenFromSearches(testCase)
% [v2 writer design] (Jess Haley, 2026-12-18): hidden from searches by
% default, read with its reason when asked for by id
db = testCase.TestData.db;
a = demoA('alice', 'a1');
b = demoA('bob', 'a1');
db.add({a, b});
ida = did2.document.idOf(a);
q = did2.query('value', 'exact_string', 'a1');
verifyNumElements(testCase, db.search(q), 2);
db.retract(ida, 'BasedOn', 1, 'Reason', 'wrong animal');
verifyEqual(testCase, db.searchIds(q), {did2.document.idOf(b)});
verifyEqual(testCase, sort(db.searchIds(q, 'IncludeRetracted', true)), ...
    sort({ida, did2.document.idOf(b)}));
verifyEqual(testCase, db.get(ida).get('version_reason'), 'wrong animal');
verifyTrue(testCase, db.has(ida));
verifyEqual(testCase, db.count(), 2, 'a retracted document is still stored');
% written again, it is found again
db.update(a.set('value', 'a1'), 'BasedOn', 2, 'Reason', 'restored');
verifyNumElements(testCase, db.search(q), 2);
end

function testACarriedV1DocumentIsNotVersioned(testCase)
db = testCase.TestData.db;
v1 = makeV1Body('aaaa1111bbbb2222_versionsv1_00002');
db.add(did2.document(v1));
verifyError(testCase, @() db.retract(v1.base.id, 'BasedOn', 1, 'Reason', 'r'), ...
    'did2:database:v1NotVersioned');
end

% ---- releases ----

function testAReleaseIsFrozenAndReadAsOf(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'a1');
b = demoA('bob', 'b1');
c = demoA('carol', 'c1');
db.add({a, b, c});
ids = cellfun(@did2.document.idOf, {a, b, c}, 'UniformOutput', false);
rep = db.createRelease('v1.0', 'Note', 'first publication');
verifyEqual(testCase, rep.documents, 3);
verifyError(testCase, @() db.createRelease('v1.0'), 'did2:database:releaseExists');
db.update(a.set('value', 'a2'), 'BasedOn', 1, 'Reason', 'drift fit redone');
db.retract(ids{2}, 'BasedOn', 1, 'Reason', 'withdrawn');
db.remove(ids{3});
d = demoA('dave', 'd1');
db.add(d);
% as of the release
verifyEqual(testCase, db.getAsOf('v1.0', ids{1}).get('value'), 'a1');
verifyEqual(testCase, db.get(ids{1}).get('value'), 'a2');
verifyError(testCase, @() db.getAsOf('v1.0', did2.document.idOf(d)), 'did2:database:notInRelease');
hits = db.searchAsOf('v1.0', did2.query('value', 'exact_string', 'a1'));
verifyNumElements(testCase, hits, 1);
verifyEmpty(testCase, db.searchAsOf('v1.0', did2.query('value', 'exact_string', 'a2')));
[mids, mversions] = db.releaseMembers('v1.0');
verifyEqual(testCase, mids, ids);
verifyEqual(testCase, mversions, [1 1 1]);
rel = db.releases();
verifyEqual(testCase, {rel.name}, {'v1.0'});
verifyEqual(testCase, rel(1).note, 'first publication');
% the changes since it, denominators first
ch = db.changesSince('v1.0');
verifyEqual(testCase, ch.in_release, 3);
verifyEqual(testCase, ch.now, 3);
verifyEqual(testCase, ch.added, {did2.document.idOf(d)});
verifyEqual(testCase, {ch.changed.id}, ids(1:2));
verifyEqual(testCase, [ch.changed.from], [1 1]);
verifyEqual(testCase, [ch.changed.to], [2 2]);
verifyEqual(testCase, [ch.changed.retracted], [false true]);
verifyEqual(testCase, {ch.changed.reason}, {'drift fit redone', 'withdrawn'});
verifyEqual(testCase, ch.gone, ids(3));
% a removed document stays readable as of a release that lists it
verifyEqual(testCase, db.getAsOf('v1.0', ids{3}).get('value'), 'c1');
verifyFalse(testCase, db.has(ids{3}));
verifyError(testCase, @() db.changesSince('v9'), 'did2:database:noSuchRelease');
end

% ---- erasure ----

function testEraseRemovesEveryVersionAndIsLogged(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'a1');
keep = demoA('bob', 'b1');
db.add({a, keep});
id = did2.document.idOf(a);
db.update(a.set('value', 'a2'), 'BasedOn', 1, 'Reason', 'edit');
db.createRelease('r');
verifyError(testCase, @() db.erase(id), 'did2:database:noReason');
rep = db.erase(id, 'Reason', 'legal removal request', 'By', 'data steward');
verifyEqual(testCase, rep.versions, 2);
verifyEqual(testCase, rep.releases, 1);
verifyFalse(testCase, db.has(id));
verifyEmpty(testCase, db.history(id));
verifyError(testCase, @() db.getAt(id, 1), 'did2:database:noSuchVersion');
verifyError(testCase, @() db.getAsOf('r', id), 'did2:database:notInRelease');
logRows = db.erasures();
verifyNumElements(testCase, logRows, 1);
verifyEqual(testCase, logRows(1).id, id);
verifyEqual(testCase, logRows(1).reason, 'legal removal request');
verifyEqual(testCase, logRows(1).by, 'data steward');
verifyTrue(testCase, db.has(did2.document.idOf(keep)), 'erase touches only its id');
verifyError(testCase, @() db.erase(id, 'Reason', 'again'), 'did2:database:missingDocument');
end

function testRemoveIsUnchangedAndKeepsEarlierVersions(testCase)
% remove (the draft-stage delete) deletes the current row as before; the
% kept versions stay until erase
db = testCase.TestData.db;
a = demoA('alice', 'a1');
db.add(a);
id = did2.document.idOf(a);
db.update(a.set('value', 'a2'), 'BasedOn', 1, 'Reason', 'edit');
db.remove(id);
verifyFalse(testCase, db.has(id));
h = db.history(id);
verifyEqual(testCase, [h.version], 1);
verifyEqual(testCase, db.getAt(id, 1).get('value'), 'a1');
end

% ---- one transaction for a mixed batch (writer spec section 7.3) ----

function testABatchWritesAddsVersionsAndRetractionsTogether(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'a1');
b = demoA('bob', 'b1');
db.add({a, b});
ida = did2.document.idOf(a);
idb = did2.document.idOf(b);
c = demoA('carol', 'c1');
rep = db.commitBatch({c}, ...
    struct('doc', a.set('value', 'a2'), 'BasedOn', 1, 'Reason', 'typo', 'By', 'tester'), ...
    struct('id', idb, 'BasedOn', 1, 'Reason', 'wrong animal'));
verifyEqual(testCase, [rep.adds rep.updates rep.retracts], [1 1 1], 'denominators first');
verifyTrue(testCase, rep.committed);
verifyEmpty(testCase, rep.refusals);
verifyEqual(testCase, {rep.written.operation}, {'add', 'update', 'retract'});
verifyEqual(testCase, {rep.written.id}, {did2.document.idOf(c), ida, idb});
verifyEqual(testCase, [rep.written.version], [1 2 2]);
verifyEqual(testCase, rep.validated, 1);
verifyEqual(testCase, db.count(), 3);
verifyEqual(testCase, db.get(ida).get('value'), 'a2');
verifyEqual(testCase, db.get(ida).get('version_by'), 'tester');
verifyEqual(testCase, db.getAt(ida, 1).get('value'), 'a1');
verifyEqual(testCase, {db.history(ida).operation}, {'add', 'update'});
verifyEqual(testCase, {db.history(idb).operation}, {'add', 'retract'});
verifyTrue(testCase, db.get(idb).get('retracted'));
verifyEmpty(testCase, db.search(did2.query('value', 'exact_string', 'b1')), ...
    'a retraction written in a batch is hidden from searches as retract''s is');
% the methods that write one document are unchanged
db.update(db.get(ida).set('value', 'a3'), 'BasedOn', 2, 'Reason', 'again');
verifyEqual(testCase, db.currentVersion(ida), 3);
end

function testABatchWithAnyRefusalWritesNothing(testCase)
% every refusal is listed, checked before anything is written; nothing of
% the batch is stored
db = testCase.TestData.db;
a = demoA('alice', 'a1');
b = demoA('bob', 'b1');
db.add({a, b});
ida = did2.document.idOf(a);
idb = did2.document.idOf(b);
db.update(a.set('value', 'a2'), 'BasedOn', 1, 'Reason', 'first edit');
c = demoA('carol', 'c1');
ups = struct('doc', {a.set('value', 'late'), b.set('value', 'b2')}, ...
    'BasedOn', {1, 1}, 'Reason', {'read version 1', ''});
rets = struct('id', {idb}, 'BasedOn', {1}, 'Reason', {'withdrawn'});
rep = db.commitBatch({c, b}, ups, rets);
verifyFalse(testCase, rep.committed);
verifyEmpty(testCase, rep.written);
codes = {rep.refusals.code};
verifyTrue(testCase, ismember('did2:database:exists', codes), 'b is already stored');
verifyTrue(testCase, ismember('did2:database:staleVersion', codes), 'a is at version 2');
verifyTrue(testCase, ismember('did2:database:duplicateInBatch', codes), 'b is given three times');
verifyTrue(testCase, ismember('did2:database:noReason', codes), 'b''s update has no reason');
stale = rep.refusals(strcmp(codes, 'did2:database:staleVersion'));
verifyEqual(testCase, {stale.list, stale.index, stale.id}, {'update', 1, ida});
verifyFalse(testCase, db.has(did2.document.idOf(c)), 'the add was not written');
verifyEqual(testCase, db.currentVersion(ida), 2);
verifyEqual(testCase, db.get(ida).get('value'), 'a2');
verifyEqual(testCase, db.currentVersion(idb), 1);
verifyFalse(testCase, isfield(db.get(idb).toStruct(), 'retracted') && db.get(idb).get('retracted'));
verifyEqual(testCase, db.count(), 2);
end

function testABatchRefusedInsideTheTransactionIsRolledBack(testCase)
% a refusal only the write can raise (here: the second add fails
% validation, after the first add is written; the update and the retraction
% pass every check) rolls back the whole batch
db = testCase.TestData.db;
a = demoA('alice', 'a1');
b = demoA('bob', 'b1');
db.add({a, b});
ida = did2.document.idOf(a);
idb = did2.document.idOf(b);
good = demoA('carol', 'c1');
bad = demoA('dave', 'd1');
bad = bad.set('session_id', '');   % mustBeNonEmpty in base.json
rep = db.commitBatch({good, bad}, ...
    struct('doc', a.set('value', 'a2'), 'BasedOn', 1, 'Reason', 'edit'), ...
    struct('id', idb, 'BasedOn', 1, 'Reason', 'withdrawn'));
verifyFalse(testCase, rep.committed);
verifyNumElements(testCase, rep.refusals, 1);
verifyEqual(testCase, rep.refusals(1).list, 'add');
verifyEqual(testCase, rep.refusals(1).index, 2);
verifyEqual(testCase, rep.refusals(1).code, 'did2:validation:emptyField');
verifyFalse(testCase, db.has(did2.document.idOf(good)));
verifyFalse(testCase, db.has(did2.document.idOf(bad)));
verifyEqual(testCase, db.currentVersion(ida), 1);
verifyEqual(testCase, db.get(ida).get('value'), 'a1');
verifyNumElements(testCase, db.history(ida), 1, 'no version was kept');
verifyEqual(testCase, db.currentVersion(idb), 1);
verifyEqual(testCase, db.count(), 2);
% the same batch with the bad add left out commits
rep = db.commitBatch({good}, ...
    struct('doc', a.set('value', 'a2'), 'BasedOn', 1, 'Reason', 'edit'), ...
    struct('id', idb, 'BasedOn', 1, 'Reason', 'withdrawn'));
verifyTrue(testCase, rep.committed);
verifyEqual(testCase, db.count(), 3);
end

function testABatchRefusesWhatRetractAndUpdateRefuse(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'a1');
db.add(a);
id = did2.document.idOf(a);
db.retract(id, 'BasedOn', 1, 'Reason', 'withdrawn');
v1 = makeV1Body('aaaa1111bbbb2222_versionsv1_00003');
db.add(did2.document(v1));
rep = db.commitBatch({}, [], struct('id', {id, v1.base.id, 'nosuchid'}, ...
    'BasedOn', {2, 1, 1}, 'Reason', {'twice', 'v1', 'missing'}));
verifyFalse(testCase, rep.committed);
verifyEqual(testCase, {rep.refusals.code}, {'did2:database:retracted', ...
    'did2:database:v1NotVersioned', 'did2:database:missingDocument'});
rep = db.commitBatch({}, struct('doc', a.set('value', 'x'), 'Reason', 'no base'), []);
verifyEqual(testCase, {rep.refusals.code}, {'did2:database:noBasedOn'});
verifyError(testCase, @() db.commitBatch({}, struct('id', id), []), 'did2:database:badBatch');
rep = db.commitBatch();
verifyTrue(testCase, rep.committed, 'an empty batch writes nothing and refuses nothing');
verifyEqual(testCase, [rep.adds rep.updates rep.retracts], [0 0 0]);
end

% ---- a release refuses staged terms (writer spec section 10) ----

function testAReleaseRefusesStagedTerms(testCase)
db = testCase.TestData.db;
plain = demoA('alice', 'a1');
staged = demoA('bob', 'b1');
staged = staged.set('multiscales', struct('node', '', 'name', 'my new technique'));
withdrawn = demoA('carol', 'c1');
withdrawn = withdrawn.set('multiscales', struct('node', '', 'name', 'withdrawn label'));
db.add({plain, staged, withdrawn}, 'Validate', false);
ids = did2.document.idOf(staged);
idw = did2.document.idOf(withdrawn);
db.retract(idw, 'BasedOn', 1, 'Reason', 'withdrawn', 'Validate', false);
st = db.stagedTermsInUse();
verifyEqual(testCase, st.documents, 3, 'denominator first');
verifyEqual(testCase, st.scanned, 2);
verifyEqual(testCase, st.retracted, 1, 'a retracted document does not hold a term for a release');
verifyEqual(testCase, st.v1_not_scanned, 0);
verifyNumElements(testCase, st.uses, 1);
verifyEqual(testCase, st.uses(1).id, ids);
verifyEqual(testCase, st.uses(1).name, 'my new technique');
verifyTrue(testCase, contains(st.uses(1).path, 'multiscales'));
verifyEqual(testCase, st.uses(1).registry, 'no term registry', ...
    'the fixture schema has no term registry');
verifyEqual(testCase, st.terms(1).documents, 1);
verifyEqual(testCase, st.terms(1).ids, {ids});
verifyError(testCase, @() db.createRelease('v1.0'), 'did2:database:stagedTerms');
verifyEmpty(testCase, db.releases(), 'a refused release records nothing');
try
    db.createRelease('v1.0');
catch err
    verifyTrue(testCase, contains(err.message, 'my new technique'));
    verifyTrue(testCase, contains(err.message, ids));
    verifyFalse(testCase, contains(err.message, 'withdrawn label'));
end
% the term registered: the document written again with its node
cur = db.get(ids);
db.update(cur.set('multiscales', struct('node', 'EMPTY:0009999', 'name', 'my new technique')), ...
    'BasedOn', 1, 'Reason', 'staged term my new technique registered as EMPTY:0009999', ...
    'Validate', false);
verifyEmpty(testCase, db.stagedTermsInUse().uses);
rep = db.createRelease('v1.0');
verifyEqual(testCase, rep.documents, 3);
end

function testANodelessTermStoredWithoutANodeKeyIsStaged(testCase)
% VH-Lab/DID-matlab#723: did2.build drops empty leaves, so a staged term
% built as {node: "", name: <label>} is stored as {name: <label>}. Both
% stored shapes are staged terms; a registered term and an empty name are not.
db = testCase.TestData.db;
withNode = demoA('dave', 'd1');
withNode = withNode.set('multiscales', struct('node', '', 'name', 'label with empty node'));
nameOnly = demoA('erin', 'e1');
nameOnly = nameOnly.set('multiscales', struct('name', 'label stored without node'));
registered = demoA('fred', 'f1');
registered = registered.set('multiscales', struct('node', 'EMPTY:0009998', 'name', 'registered label'));
blank = demoA('gina', 'g1');
blank = blank.set('multiscales', struct('name', ''));
db.add({withNode, nameOnly, registered, blank}, 'Validate', false);
stored = jsondecode(db.get(did2.document.idOf(nameOnly)).toJSON());
verifyFalse(testCase, isfield(stored.multiscales, 'node'), ...
    'the fixture stores the nodeless term without a node key');
st = db.stagedTermsInUse();
verifyEqual(testCase, [st.documents st.scanned], [4 4], 'denominator first');
verifyEqual(testCase, sort({st.uses.name}), sort({'label with empty node', 'label stored without node'}));
hit = strcmp({st.uses.name}, 'label stored without node');
verifyEqual(testCase, st.uses(hit).id, did2.document.idOf(nameOnly));
verifyTrue(testCase, contains(st.uses(hit).path, 'multiscales'));
verifyError(testCase, @() db.createRelease('v1.0'), 'did2:database:stagedTerms');
try
    db.createRelease('v1.0');
catch err
    verifyTrue(testCase, contains(err.message, 'label stored without node'), ...
        'a release names the nodeless term stored without a node key');
end
end

function testAStagedTermInACarriedV1DocumentDoesNotBlockARelease(testCase)
db = testCase.TestData.db;
v1 = makeV1Body('aaaa1111bbbb2222_versionsv1_00004');
v1.demoArray.axes = struct('node', '', 'name', 'v1 label');
db.add(did2.document(v1));
st = db.stagedTermsInUse();
verifyEqual(testCase, [st.documents st.scanned st.v1_not_scanned], [1 0 1]);
verifyEmpty(testCase, st.uses);
rep = db.createRelease('r');
verifyEqual(testCase, rep.documents, 1);
end

% ---- the staged-term list (writer spec section 10) ----

function testABatchPutsItsStagedTermsOnTheList(testCase)
db = testCase.TestData.db;
verifyEqual(testCase, db.stagedTerms().listed, 0, 'denominator first, on an empty list');
t = struct('label', 'my new technique', 'definition', 'a technique not yet named', ...
    'ontology', 'EMPTY', 'node', '');
rep = db.commitBatch({demoA('alice', 'a1')}, [], [], 'Provenance', struct('by', 'tester'), ...
    'StagedTerms', t);
verifyTrue(testCase, rep.committed);
l = db.stagedTerms();
verifyEqual(testCase, [l.listed l.open l.resolved], [1 1 0]);
verifyEqual(testCase, {l.terms.label, l.terms.definition, l.terms.ontology, l.terms.node}, ...
    {t.label, t.definition, 'EMPTY', ''});
verifyEqual(testCase, l.terms.staged_by, 'tester', 'who staged it');
verifyNotEmpty(testCase, l.terms.staged_at, 'and when');
verifyEqual(testCase, l.terms.commit_id, rep.commit_id, 'the commit that staged it');
verifyEmpty(testCase, l.terms.resolved_node);
% staged again with the same definition: the first staging's row is kept
rep = db.commitBatch({demoA('bob', 'b1')}, [], [], 'Provenance', struct('by', 'someone else'), ...
    'StagedTerms', t);
verifyTrue(testCase, rep.committed);
l2 = db.stagedTerms();
verifyEqual(testCase, l2.listed, 1);
verifyEqual(testCase, l2.terms.staged_by, 'tester');
verifyEqual(testCase, l2.terms.commit_id, l.terms.commit_id);
end

function testOneLabelHoldsOneDefinition(testCase)
db = testCase.TestData.db;
t = struct('label', 'my new technique', 'definition', 'a technique not yet named');
db.commitBatch({demoA('alice', 'a1')}, [], [], 'StagedTerms', t);
t.definition = 'something else';
b = demoA('bob', 'b1');
rep = db.commitBatch({b}, [], [], 'StagedTerms', t);
verifyFalse(testCase, rep.committed);
verifyEqual(testCase, rep.refusals(1).list, 'staged');
verifyEqual(testCase, rep.refusals(1).code, 'did2:database:stagedTermDiffers');
verifyTrue(testCase, contains(rep.refusals(1).message, 'a technique not yet named'));
verifyFalse(testCase, db.has(did2.document.idOf(b)), 'any refusal writes nothing');
verifyEqual(testCase, db.stagedTerms().terms.definition, 'a technique not yet named');
end

function testAResolvedTermIsMarkedAndCanOpenAgain(testCase)
db = testCase.TestData.db;
t = struct('label', 'my new technique', 'definition', 'a technique not yet named');
db.commitBatch({demoA('alice', 'a1')}, [], [], 'StagedTerms', t);
rep = db.commitBatch({}, [], [], 'ResolvedTerms', struct('label', 'nobody staged this', 'node', 'EMPTY:1'));
verifyFalse(testCase, rep.committed);
verifyEqual(testCase, rep.refusals(1).code, 'did2:database:noSuchStagedTerm');
a = demoA('carol', 'c1');
rep = db.commitBatch({a}, [], [], 'Provenance', struct('by', 'tester'), ...
    'ResolvedTerms', struct('label', t.label, 'node', 'EMPTY:0009999'));
verifyTrue(testCase, rep.committed);
l = db.stagedTerms();
verifyEqual(testCase, [l.listed l.open l.resolved], [1 0 1]);
verifyEqual(testCase, l.terms.resolved_node, 'EMPTY:0009999');
verifyEqual(testCase, l.terms.resolved_commit_id, rep.commit_id);
verifyNotEmpty(testCase, l.terms.resolved_at);
% a batch that writes no version but stages a term still writes the list row
rep = db.commitBatch({}, [], [], 'StagedTerms', t);
verifyTrue(testCase, rep.committed);
verifyEmpty(testCase, rep.commit_id, 'no version written, no commit row');
l = db.stagedTerms();
verifyEqual(testCase, [l.listed l.open l.resolved], [1 1 0], 'staged again: open again');
end

function testStagedTermsAreCheckedAndRolledBackWithTheBatch(testCase)
db = testCase.TestData.db;
verifyError(testCase, @() db.commitBatch({demoA('a', 'a')}, [], [], ...
    'StagedTerms', struct('label', 'no definition')), 'did2:database:badBatch');
verifyError(testCase, @() db.commitBatch({demoA('a', 'a')}, [], [], ...
    'StagedTerms', struct('label', 'x', 'definition', 3)), 'did2:database:badBatch');
bad = demoA('bob', 'b1');
bad = bad.set('session_id', '');   % fails validation inside the transaction (base.json)
rep = db.commitBatch({bad}, [], [], 'StagedTerms', ...
    struct('label', 'my new technique', 'definition', 'a technique not yet named'));
verifyFalse(testCase, rep.committed);
verifyEqual(testCase, db.stagedTerms().listed, 0, 'a rolled-back batch stages nothing');
verifyEqual(testCase, db.count(), 0);
end

% ---- the staged-binding list ([a staged variable stages its binding],
%      [bindings can be staged], Jess Haley, 2026-12-21) ----

function testABatchPutsItsStagedBindingsOnTheList(testCase)
db = testCase.TestData.db;
verifyEqual(testCase, db.stagedBindings().listed, 0, 'denominator first');
gram = struct('node', 'om:gram', 'name', 'gram');
mg = struct('node', 'om:milligram', 'name', 'milligram');
v = struct('node', '', 'name', 'tail length');
b = struct('variable', v, 'kind', 'staged variable', 'value_kind', 'mass', ...
    'class', {{'observation'}}, 'units', {{gram}}, 'ontologies', {{}});
rep = db.commitBatch({demoA('alice', 'a1')}, [], [], 'Provenance', struct('by', 'tester'), ...
    'StagedTerms', struct('label', 'tail length', 'definition', 'the length of the tail'), ...
    'StagedBindings', b);
verifyTrue(testCase, rep.committed);
l = db.stagedBindings();
verifyEqual(testCase, [l.listed l.open l.resolved], [1 1 0]);
x = l.bindings(1);
verifyEqual(testCase, x.variable, v);
verifyEqual(testCase, {x.kind, x.value_kind, x.staged_by, x.commit_id}, ...
    {'staged variable', 'mass', 'tester', rep.commit_id});
verifyEqual(testCase, x.class, {'observation'});
verifyEqual(testCase, x.units, {gram});
verifyEmpty(testCase, did2.schema.stagedScope().labels, 'the scope is restored after the batch');
% staged again: a widening only adds
b.class = {'assertion'};
b.units = {mg};
rep = db.commitBatch({demoA('bob', 'b1')}, [], [], 'StagedBindings', b);
verifyTrue(testCase, rep.committed);
x = db.stagedBindings().bindings(1);
verifyEqual(testCase, x.class, {'observation', 'assertion'});
verifyEqual(testCase, x.units, {gram, mg});
verifyEqual(testCase, x.staged_by, 'tester', 'the first staging is kept');
% another value kind is refused
b.value_kind = 'length';
c = demoA('carol', 'c1');
rep = db.commitBatch({c}, [], [], 'StagedBindings', b);
verifyFalse(testCase, rep.committed);
verifyEqual(testCase, rep.refusals(1).list, 'binding');
verifyEqual(testCase, rep.refusals(1).code, 'did2:database:stagedBindingDiffers');
verifyFalse(testCase, db.has(did2.document.idOf(c)));
% the variable registered: its binding follows the label to the node
rep = db.commitBatch({}, [], [], 'ResolvedTerms', struct('label', 'tail length', 'node', 'EMPTY:0009998'));
verifyTrue(testCase, rep.committed);
x = db.stagedBindings().bindings(1);
verifyEqual(testCase, x.variable.node, 'EMPTY:0009998');
verifyEmpty(testCase, x.resolved_at, 'the binding stays staged until it is registered too');
end

function testAFixedListWideningIsListedByItsField(testCase)
% [adding a value to a fixed list is a widening] (Jess Haley, 2026-12-21)
db = testCase.TestData.db;
graft = struct('node', '', 'name', 'grafted onto');
b = struct('variable', [], 'field', 'relation', 'kind', 'widening', 'values', {{graft}});
rep = db.commitBatch({demoA('alice', 'a1')}, [], [], 'StagedBindings', b);
verifyTrue(testCase, rep.committed);
x = db.stagedBindings().bindings(1);
verifyEqual(testCase, {x.field, x.kind}, {'relation', 'widening'});
verifyEqual(testCase, x.values, {graft});
% staged again with another value: the values are merged
b.values = {struct('node', '', 'name', 'fused with')};
rep = db.commitBatch({demoA('bob', 'b1')}, [], [], 'StagedBindings', b);
verifyTrue(testCase, rep.committed);
l = db.stagedBindings();
verifyEqual(testCase, l.listed, 1, 'one row per field');
verifyEqual(testCase, cellfun(@(t) t.name, l.bindings(1).values, 'UniformOutput', false), ...
    {'grafted onto', 'fused with'});
verifyEmpty(testCase, did2.schema.stagedScope().values, 'the scope is restored after the batch');
end

function testAResolvedTermIsWrittenIntoTheBindingsThatListIt(testCase)
% a staged value (and a staged source unit) a binding lists by its label
% takes its node when ResolvedTerms resolves the label, so nothing reads
% the label afterwards
db = testCase.TestData.db;
graft = struct('node', '', 'name', 'grafted onto');
other = struct('node', 'BFO:0000050', 'name', 'part of');
u = struct('node', '', 'name', 'tail unit');
v = struct('node', 'EMPTY:0000100', 'name', 'body mass');
b = struct('variable', {[], v}, 'field', {'relation', ''}, 'kind', 'widening', ...
    'values', {{graft, other}, {}}, 'units', {{}, {u}});
rep = db.commitBatch({demoA('alice', 'a1')}, [], [], 'StagedBindings', b, ...
    'StagedTerms', struct('label', {'grafted onto', 'tail unit'}, ...
    'definition', {'a tissue grafted onto another', 'a unit not yet named'}));
verifyTrue(testCase, rep.committed);
rep = db.commitBatch({}, [], [], 'ResolvedTerms', struct('label', {'grafted onto', 'tail unit'}, ...
    'node', {'EMPTY:0000200', 'EMPTY:0000201'}));
verifyTrue(testCase, rep.committed);
l = db.stagedBindings();
verifyEqual(testCase, l.bindings(1).values, ...
    {struct('node', 'EMPTY:0000200', 'name', 'grafted onto'), other}, ...
    'the staged value takes its node; a registered one is unchanged');
verifyEqual(testCase, l.bindings(2).units, {struct('node', 'EMPTY:0000201', 'name', 'tail unit')});
verifyEqual(testCase, [l.open l.resolved], [2 0], 'resolving a term does not resolve its binding');
end

function testStagedBindingsAreChecked(testCase)
db = testCase.TestData.db;
verifyError(testCase, @() db.commitBatch({}, [], [], 'StagedBindings', ...
    struct('variable', struct('node', '', 'name', ''), 'kind', 'new')), 'did2:database:badBatch');
verifyError(testCase, @() db.commitBatch({}, [], [], 'StagedBindings', ...
    struct('variable', struct('node', 'X:1', 'name', 'x'), 'kind', 'sideways')), 'did2:database:badBatch');
verifyEqual(testCase, db.stagedBindings().listed, 0);
end

% ---- a release waits for staged bindings in use ([adding a value to a fixed
%      list is a widening], Jess Haley, 2026-12-21: "a release waits for it
%      like any staged term") ----

function testAReleaseWaitsForAStagedBindingInUse(testCase)
db = testCase.TestData.db;
mg = struct('node', 'om:milligram', 'name', 'milligram');
v = struct('node', 'EMPTY:0000100', 'name', 'body mass');
a = demoA('alice', 'a1');
ida = did2.document.idOf(a);
b = struct('variable', v, 'kind', 'widening', 'units', {{mg}}, 'documents', {{ida}});
rep = db.commitBatch({a, demoA('bob', 'b1')}, [], [], 'StagedBindings', b);
verifyTrue(testCase, rep.committed);
u = db.stagedBindingsInUse();
verifyEqual(testCase, [u.listed u.open u.users u.not_stored u.retracted], [1 1 1 0 0], ...
    'denominators first');
verifyNumElements(testCase, u.bindings, 1);
verifyEqual(testCase, {u.bindings.key, u.bindings.kind}, {'EMPTY:0000100', 'widening'});
verifyEqual(testCase, u.bindings.variable, v);
verifyEqual(testCase, [u.bindings.documents], 1);
verifyEqual(testCase, u.bindings.ids, {ida});
verifyError(testCase, @() db.createRelease('v1.0'), 'did2:database:stagedBindings');
verifyEmpty(testCase, db.releases(), 'a refused release records nothing');
try
    db.createRelease('v1.0');
catch err
    verifyTrue(testCase, contains(err.message, 'body mass'), 'the message names the binding');
    verifyTrue(testCase, contains(err.message, '1 document(s)'), 'and how many documents use it');
end
% the binding registered: resolved, and the release goes ahead
rep = db.commitBatch({}, [], [], 'ResolvedBindings', struct('variable', v));
verifyTrue(testCase, rep.committed);
l = db.stagedBindings();
verifyEqual(testCase, [l.listed l.open l.resolved], [1 0 1]);
verifyNotEmpty(testCase, l.bindings(1).resolved_at);
verifyEqual(testCase, l.bindings(1).resolved_commit_id, '', 'a batch writing no version has no commit');
u = db.stagedBindingsInUse();
verifyEqual(testCase, [u.listed u.open u.users], [1 0 0], 'a resolved binding''s users are not counted');
verifyEmpty(testCase, u.bindings);
rep = db.createRelease('v1.0');
verifyEqual(testCase, rep.documents, 2);
end

function testAnUnusedStagedBindingDoesNotHoldARelease(testCase)
% the analogue of [an unused staged term is not submitted]
db = testCase.TestData.db;
graft = struct('node', 'EMPTY:0000200', 'name', 'grafted onto');
b = struct('variable', [], 'field', 'relation', 'kind', 'widening', 'values', {{graft}});
rep = db.commitBatch({demoA('alice', 'a1')}, [], [], 'StagedBindings', b);
verifyTrue(testCase, rep.committed);
u = db.stagedBindingsInUse();
verifyEqual(testCase, [u.listed u.open u.users], [1 1 0]);
verifyEmpty(testCase, u.bindings);
rep = db.createRelease('v1.0');
verifyEqual(testCase, rep.documents, 1);
end

function testARetractedUserDoesNotHoldARelease(testCase)
db = testCase.TestData.db;
graft = struct('node', 'EMPTY:0000200', 'name', 'grafted onto');
a = demoA('alice', 'a1');
ida = did2.document.idOf(a);
b = struct('variable', [], 'field', 'relation', 'kind', 'widening', 'values', {{graft}}, ...
    'documents', {{ida}});
verifyTrue(testCase, db.commitBatch({a}, [], [], 'StagedBindings', b).committed);
verifyError(testCase, @() db.createRelease('v1.0'), 'did2:database:stagedBindings');
db.retract(ida, 'BasedOn', 1, 'Reason', 'withdrawn', 'Validate', false);
u = db.stagedBindingsInUse();
verifyEqual(testCase, [u.open u.users u.retracted], [1 1 1], 'a retracted user is counted, not held');
verifyEmpty(testCase, u.bindings);
rep = db.createRelease('v1.0');
verifyEqual(testCase, rep.documents, 1);
end

function testStagingAgainAddsUsersAndAnUnknownUserIsRefused(testCase)
db = testCase.TestData.db;
graft = struct('node', 'EMPTY:0000200', 'name', 'grafted onto');
a = demoA('alice', 'a1');
c = demoA('carol', 'c1');
ida = did2.document.idOf(a);
idc = did2.document.idOf(c);
b = struct('variable', [], 'field', 'relation', 'kind', 'widening', 'values', {{graft}}, ...
    'documents', {{ida}});
verifyTrue(testCase, db.commitBatch({a}, [], [], 'StagedBindings', b).committed);
% the same binding again, with another user (and the first again: kept once)
b.documents = {ida, idc};
verifyTrue(testCase, db.commitBatch({c}, [], [], 'StagedBindings', b).committed);
u = db.stagedBindingsInUse();
verifyEqual(testCase, u.users, 2);
verifyEqual(testCase, u.bindings(1).ids, {ida, idc});
verifyEqual(testCase, db.stagedBindings().listed, 1, 'still one row per field');
% a user that is neither in the batch nor stored
b.documents = {'no_such_document_id'};
rep = db.commitBatch({demoA('dave', 'd1')}, [], [], 'StagedBindings', b);
verifyFalse(testCase, rep.committed);
verifyEqual(testCase, rep.refusals(1).list, 'binding');
verifyEqual(testCase, rep.refusals(1).code, 'did2:database:noSuchBindingUser');
verifyEqual(testCase, db.stagedBindingsInUse().users, 2, 'a refused batch records no user');
verifyError(testCase, @() db.commitBatch({}, [], [], 'StagedBindings', ...
    struct('variable', [], 'field', 'relation', 'kind', 'widening', 'documents', {{3}})), ...
    'did2:database:badBatch');
end

function testResolvingABindingNotOnTheListIsRefused(testCase)
db = testCase.TestData.db;
rep = db.commitBatch({}, [], [], 'ResolvedBindings', ...
    struct('variable', struct('node', 'EMPTY:0000100', 'name', 'body mass')));
verifyFalse(testCase, rep.committed);
verifyEqual(testCase, rep.refusals(1).list, 'resolvedBinding');
verifyEqual(testCase, rep.refusals(1).code, 'did2:database:noSuchStagedBinding');
verifyError(testCase, @() db.commitBatch({}, [], [], 'ResolvedBindings', struct('kind', 'x')), ...
    'did2:database:badBatch');
end

function testAStagedVariablesUsersFollowItsLabel(testCase)
% a staged variable's binding (and its users) follow the label to the node
db = testCase.TestData.db;
gram = struct('node', 'om:gram', 'name', 'gram');
v = struct('node', '', 'name', 'tail length');
a = demoA('alice', 'a1');
ida = did2.document.idOf(a);
b = struct('variable', v, 'kind', 'staged variable', 'value_kind', 'mass', ...
    'class', {{'observation'}}, 'units', {{gram}}, 'ontologies', {{}}, 'documents', {{ida}});
rep = db.commitBatch({a}, [], [], ...
    'StagedTerms', struct('label', 'tail length', 'definition', 'the length of the tail'), ...
    'StagedBindings', b);
verifyTrue(testCase, rep.committed);
verifyEqual(testCase, db.stagedBindingsInUse().bindings(1).key, 'label:tail length');
% the term and its binding resolved in one batch: the binding by its new node
rep = db.commitBatch({}, [], [], ...
    'ResolvedTerms', struct('label', 'tail length', 'node', 'EMPTY:0009998'), ...
    'ResolvedBindings', struct('variable', struct('node', 'EMPTY:0009998', 'name', 'tail length')));
verifyTrue(testCase, rep.committed);
l = db.stagedBindings();
verifyEqual(testCase, l.bindings(1).variable.node, 'EMPTY:0009998');
verifyNotEmpty(testCase, l.bindings(1).resolved_at);
u = db.stagedBindingsInUse();
verifyEqual(testCase, [u.open u.users], [0 0]);
verifyEmpty(testCase, u.bindings);
end

% ---- the commit log ([every write records its provenance], Jess Haley, 2026-12-21) ----

function testABatchRecordsItsCommit(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'a1');
db.add({a});
ida = did2.document.idOf(a);
b = demoA('bob', 'b1');
idb = did2.document.idOf(b);
prov = struct('by', 'tester', 'software', 'NDI-matlab', 'software_version', 'abc123', ...
    'input_name', 'mice.xlsx', 'input_sha256', repmat('0f', 1, 32), 'call', 'ndi.entity.create');
rep = db.commitBatch({b}, ...
    struct('doc', a.set('value', 'a2'), 'BasedOn', 1, 'Reason', 'typo'), [], 'Provenance', prov);
verifyTrue(testCase, rep.committed);
verifyNotEmpty(testCase, rep.commit_id);
log = db.commits();
verifyNumElements(testCase, log, 1, 'one commit row per write');
verifyEqual(testCase, log(1).commit_id, rep.commit_id);
verifyEqual(testCase, {log(1).by, log(1).software, log(1).software_version, ...
    log(1).input_name, log(1).input_sha256, log(1).call}, ...
    {prov.by, prov.software, prov.software_version, prov.input_name, prov.input_sha256, prov.call});
verifyNotEmpty(testCase, log(1).committed_at);
verifyEqual(testCase, log(1).versions, 2);
verifyEqual(testCase, {log(1).written.id}, {idb, ida});
verifyEqual(testCase, [log(1).written.version], [1 2]);
verifyEqual(testCase, {log(1).written.operation}, {'add', 'update'});
% every version names the write that produced it
h = db.history(ida);
verifyEqual(testCase, {h.commit_id}, {'', rep.commit_id}, ...
    'version 1 was written by add (no logged commit); version 2 by the batch');
verifyEqual(testCase, db.commitOf(ida).commit_id, rep.commit_id);
verifyEqual(testCase, db.commitOf(idb, 1).commit_id, rep.commit_id);
verifyEmpty(testCase, db.commitOf(ida, 1), 'a version no logged commit wrote names none');
end

function testABatchThatWritesNothingRecordsNoCommit(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'a1');
db.add({a});
rep = db.commitBatch({a}, [], [], 'Provenance', struct('by', 'tester'));
verifyFalse(testCase, rep.committed, 'the add is refused (exists)');
verifyEmpty(testCase, rep.commit_id);
rep = db.commitBatch({}, [], [], 'Provenance', struct('by', 'tester'));
verifyTrue(testCase, rep.committed);
verifyEmpty(testCase, rep.commit_id, 'an empty batch writes no version, so no commit row');
verifyEmpty(testCase, db.commits());
end

function testABatchRolledBackLeavesNoCommit(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'a1');
db.add({a});
ida = did2.document.idOf(a);
bad = demoA('bob', 'b1');
bad = bad.set('session_id', '');   % fails validation inside the transaction (base.json)
rep = db.commitBatch({bad}, struct('doc', a.set('value', 'a2'), 'BasedOn', 1, 'Reason', 'x'), [], ...
    'Provenance', struct('by', 'tester'));
verifyFalse(testCase, rep.committed);
verifyEmpty(testCase, db.commits(), 'a rolled-back batch leaves no commit row');
verifyEqual(testCase, db.currentVersion(ida), 1);
end

function testProvenanceTakesOnlyTheLoggedFields(testCase)
db = testCase.TestData.db;
verifyError(testCase, @() db.commitBatch({demoA('a', 'a')}, [], [], ...
    'Provenance', struct('user', 'x')), 'did2:database:badBatch');
verifyError(testCase, @() db.commitBatch({demoA('a', 'a')}, [], [], ...
    'Provenance', struct('by', 3)), 'did2:database:badBatch');
verifyEqual(testCase, db.count(), 0);
end

function testAReleaseExportsTheLogEntriesOfItsVersions(testCase)
db = testCase.TestData.db;
a = demoA('alice', 'a1');
db.add({a});                                   % not logged (as a migration writes)
b = demoA('bob', 'b1');
c = demoA('carol', 'c1');
r1 = db.commitBatch({b, c}, [], [], 'Provenance', struct('by', 'tester', ...
    'software', 'NDI-matlab', 'software_version', 'v1', 'input_name', 'in.csv', ...
    'input_sha256', repmat('ab', 1, 32)));
idb = did2.document.idOf(b);
r2 = db.commitBatch({}, struct('doc', db.get(idb).set('value', 'b2'), 'BasedOn', 1, ...
    'Reason', 'fix'), [], 'Provenance', struct('by', 'other'));
db.createRelease('rel1');
rep = db.releaseProvenance('rel1');
verifyEqual(testCase, rep.versions, 3, 'denominator first');
verifyEqual(testCase, rep.logged, 2);
verifyEqual(testCase, rep.not_logged, 1);
verifyEqual(testCase, {rep.commits.commit_id}, {r1.commit_id, r2.commit_id});
verifyEqual(testCase, {rep.commits(1).written.id}, {did2.document.idOf(c)}, ...
    'only the versions the release holds: bob''s version 1 is superseded');
verifyEqual(testCase, rep.commits(2).written(1).version, 2);
ents = fieldnames(rep.prov.entity);
verifyEqual(testCase, numel(ents), 3, 'two document versions and one input file');
verifyNumElements(testCase, fieldnames(rep.prov.activity), 2);
verifyNumElements(testCase, fieldnames(rep.prov.wasGeneratedBy), 2);
verifyNotEmpty(testCase, jsonencode(rep.prov), 'the summary is plain data');
end

function testEraseRemovesAnIdFromTheCommitLog(testCase)
db = testCase.TestData.db;
b = demoA('bob', 'b1');
c = demoA('carol', 'c1');
db.commitBatch({b, c}, [], [], 'Provenance', struct('by', 'tester'));
db.erase(did2.document.idOf(b), 'Reason', 'legal');
log = db.commits();
verifyEqual(testCase, log(1).versions, 2, 'the commit row stays, with what it wrote');
verifyEqual(testCase, {log(1).written.id}, {did2.document.idOf(c)}, ...
    'the erased id is no longer listed');
end

% ---- the input files of a commit ([files belong to the data they hold],
% [mapping tables travel with the dataset], Jess Haley, 2026-12-27;
% VH-Lab/DID-matlab#753) ----
%
% The SHA-256 values below are fixed vectors, computed outside MATLAB (not
% by the code under test): 'abc', the empty file, and the 256 bytes 0..255.

function testACommitListsItsInputsInOrder(testCase)
[db, ~] = freshDb(testCase);
in = struct('name', {'mice.csv', 'probe_map.tsv', 'reshape.json'}, ...
    'sha256', {shaAbc(), upper(shaEmpty()), shaBytes()}, ...
    'path', {'/lab/mice.csv', '/lab/probe_map.tsv', ''}, 'copy', {false, false, false});
b = demoA('bob', 'b1');
rep = db.commitBatch({b}, [], [], 'Provenance', struct('by', 'tester', 'inputs', in));
verifyTrue(testCase, rep.committed);
log = db.commits();
verifyNumElements(testCase, log, 1);
L = log(1).inputs;
verifyEqual(testCase, {L.name}, {'mice.csv', 'probe_map.tsv', 'reshape.json'}, 'in the order given');
verifyEqual(testCase, {L.sha256}, {shaAbc(), shaEmpty(), shaBytes()}, 'the hash, lowercase');
verifyEqual(testCase, {L.path}, {'/lab/mice.csv', '/lab/probe_map.tsv', ''});
verifyEqual(testCase, [L.copy], [false false false], 'nothing asked to be kept');
verifyEqual(testCase, {log(1).input_name, log(1).input_sha256}, {'mice.csv', shaAbc()}, ...
    'the one-file columns hold the first input, for older readers');
verifyEqual(testCase, db.commitOf(did2.document.idOf(b)).inputs, L, 'commitOf reads the same list');
verifyFalse(testCase, isfolder(db.inputDir), 'no input store when nothing is kept');
% the release's PROV summary: one entity and one `used` per input
db.createRelease('rel1');
pr = db.releaseProvenance('rel1');
verifyNumElements(testCase, fieldnames(pr.prov.used), 3);
ents = struct2cell(pr.prov.entity);
shas = cellfun(@(e) fieldOrEmpty(e, 'sha256'), ents, 'UniformOutput', false);
verifyEqual(testCase, sort(shas(~cellfun('isempty', shas)))', sort({shaAbc(), shaEmpty(), shaBytes()}));
verifyNotEmpty(testCase, jsonencode(pr.prov), 'the summary is plain data');
end

function testAKeptInputIsStoredByItsHashAndShared(testCase)
[db, dir_] = freshDb(testCase);
f1 = writeBytes(fullfile(dir_, 'map_a.tsv'), uint8('abc'));
f2 = writeBytes(fullfile(dir_, 'map_b.tsv'), uint8('abc'));   % the same bytes, another file
f3 = writeBytes(fullfile(dir_, 'bytes.bin'), uint8(0:255));    % bytes above 127 hash right
in = struct('name', {'mice.csv', 'map_a.tsv', 'bytes.bin'}, ...
    'sha256', {shaEmpty(), shaAbc(), shaBytes()}, 'path', {'/lab/mice.csv', f1, f3}, ...
    'copy', {false, true, true});
r1 = db.commitBatch({demoA('bob', 'b1')}, [], [], 'Provenance', struct('inputs', in));
verifyTrue(testCase, r1.committed);
verifyEmpty(testCase, r1.refusals);
p = db.inputPath(shaAbc());
verifyEqual(testCase, p, fullfile(db.inputDir, shaAbc()), 'kept at <db folder>/inputs/<sha256>');
verifyEqual(testCase, readBytes(p), uint8('abc'), 'the copy is the file''s bytes');
verifyEqual(testCase, readBytes(db.inputPath(upper(shaBytes()))), uint8(0:255));
verifyEqual(testCase, [db.commits().inputs.copy], [false true true]);
verifyError(testCase, @() db.inputPath(shaEmpty()), 'did2:database:noSuchInput', ...
    'an input listed but not kept has no copy');
% a second commit keeping the same bytes shares the copy
in2 = struct('name', 'map_b.tsv', 'sha256', shaAbc(), 'path', f2, 'copy', true);
r2 = db.commitBatch({demoA('carol', 'c1')}, [], [], 'Provenance', struct('inputs', in2));
verifyTrue(testCase, r2.committed);
verifyEqual(testCase, db.inputPath(shaAbc()), p);
stored = dir(db.inputDir);
stored = sort({stored(~[stored.isdir]).name});
verifyEqual(testCase, stored, sort({shaAbc(), shaBytes()}), ...
    'one file per hash, and no partial copy left behind');
log = db.commits();
verifyTrue(testCase, log(2).inputs.copy);
% the release's PROV entities say which inputs were kept
db.createRelease('rel1');
ents = struct2cell(db.releaseProvenance('rel1').prov.entity);
kept = ents(cellfun(@(e) isfield(e, 'kept') && e.kept, ents));
verifyNumElements(testCase, kept, 3, 'two kept in the first commit, one in the second');
end

function testAReleaseExportCarriesItsKeptInputs(testCase)
% [every write records its provenance] (Jess Haley, 2026-12-21: "a release
% exports the log entries of the versions it holds") and [mapping tables
% travel with the dataset] (2026-12-27): the export writes the release's
% provenance and a copy of every input a listed version's commit kept
[db, dir_] = freshDb(testCase);
f1 = writeBytes(fullfile(dir_, 'map_a.tsv'), uint8('abc'));
f2 = writeBytes(fullfile(dir_, 'map_b.tsv'), uint8('abc'));
f3 = writeBytes(fullfile(dir_, 'bytes.bin'), uint8(0:255));
in = struct('name', {'mice.csv', 'map_a.tsv', 'bytes.bin'}, ...
    'sha256', {shaEmpty(), shaAbc(), shaBytes()}, 'path', {'/lab/mice.csv', f1, f3}, ...
    'copy', {false, true, true});
verifyTrue(testCase, db.commitBatch({demoA('bob', 'b1')}, [], [], ...
    'Provenance', struct('by', 'tester', 'inputs', in)).committed);
in2 = struct('name', 'map_b.tsv', 'sha256', shaAbc(), 'path', f2, 'copy', true);
verifyTrue(testCase, db.commitBatch({demoA('carol', 'c1')}, [], [], ...
    'Provenance', struct('inputs', in2)).committed);
db.createRelease('rel1');
out = fullfile(dir_, 'export1');
rep = db.exportReleaseProvenance('rel1', out);
% denominators first
verifyEqual(testCase, rep.versions, 2);
verifyEqual(testCase, rep.logged, 2);
verifyEqual(testCase, rep.commits, 2);
verifyEqual(testCase, rep.inputs_listed, 4);
verifyEqual(testCase, rep.inputs_distinct, 3);
verifyEqual(testCase, rep.inputs_kept, 2, 'the same bytes kept twice are one file');
verifyEqual(testCase, rep.inputs_not_kept, 1, 'mice.csv was recorded without a copy');
verifyEqual(testCase, rep.copies_written, 2);
verifyEqual(testCase, rep.copies_already_there, 0);
files = dir(fullfile(out, 'inputs'));
verifyEqual(testCase, sort({files(~[files.isdir]).name}), sort({shaAbc(), shaBytes()}));
verifyEqual(testCase, readBytes(fullfile(out, 'inputs', shaAbc())), uint8('abc'));
verifyEqual(testCase, readBytes(fullfile(out, 'inputs', shaBytes())), uint8(0:255));
j = jsondecode(fileread(rep.provenance_file));
verifyEqual(testCase, j.release, 'rel1');
verifyEqual(testCase, j.versions, 2);
verifyNumElements(testCase, j.commits, 2);
verifyNotEmpty(testCase, fieldnames(j.prov.used), 'the PROV summary is in the file');
% written once: a second export into the same folder is refused
verifyError(testCase, @() db.exportReleaseProvenance('rel1', out), ...
    'did2:database:exportExists');
% a copy already in the folder with the same bytes is left as it is
out2 = fullfile(dir_, 'export2');
mkdir(fullfile(out2, 'inputs'));
writeBytes(fullfile(out2, 'inputs', shaAbc()), uint8('abc'));
rep2 = db.exportReleaseProvenance('rel1', out2);
verifyEqual(testCase, rep2.copies_already_there, 1);
verifyEqual(testCase, rep2.copies_written, 1);
% one with other bytes under that name refuses, and nothing is written
out3 = fullfile(dir_, 'export3');
mkdir(fullfile(out3, 'inputs'));
writeBytes(fullfile(out3, 'inputs', shaAbc()), uint8('xyz'));
verifyError(testCase, @() db.exportReleaseProvenance('rel1', out3), ...
    'did2:database:exportDiffers');
verifyFalse(testCase, isfile(fullfile(out3, 'provenance.json')));
verifyFalse(testCase, isfile(fullfile(out3, 'inputs', shaBytes())));
% a kept copy missing from the input store refuses, and nothing is written
delete(db.inputPath(shaBytes()));
out4 = fullfile(dir_, 'export4');
verifyError(testCase, @() db.exportReleaseProvenance('rel1', out4), ...
    'did2:database:inputNotHere');
verifyFalse(testCase, isfolder(out4));
end

function testAnInputHashMismatchRefusesAndWritesNothing(testCase)
[db, dir_] = freshDb(testCase);
a = demoA('alice', 'a1');
db.add({a});
ida = did2.document.idOf(a);
good = writeBytes(fullfile(dir_, 'good.tsv'), uint8(0:255));
bad = writeBytes(fullfile(dir_, 'bad.tsv'), uint8('abc'));
in = struct('name', {'good.tsv', 'bad.tsv'}, 'sha256', {shaBytes(), shaEmpty()}, ...
    'path', {good, bad}, 'copy', {true, true});
rep = db.commitBatch({demoA('bob', 'b1')}, struct('doc', a.set('value', 'a2'), 'BasedOn', 1, ...
    'Reason', 'x'), [], 'Provenance', struct('by', 'tester', 'inputs', in));
verifyFalse(testCase, rep.committed);
verifyEqual(testCase, {rep.refusals.code}, {'did2:database:inputHashDiffers'});
verifyEqual(testCase, {rep.refusals.list}, {'input'});
verifyEqual(testCase, [rep.refusals.index], 2, 'the second input');
verifyEqual(testCase, db.count(), 1, 'the add was not written');
verifyEqual(testCase, db.currentVersion(ida), 1, 'the update was not written');
verifyEmpty(testCase, db.commits(), 'no commit row');
verifyEmpty(testCase, storedInputs(db), 'the good input''s copy is not kept either');
verifyError(testCase, @() db.inputPath(shaBytes()), 'did2:database:noSuchInput');
% a file asked to be kept that is not there
in = struct('name', 'gone.tsv', 'sha256', shaAbc(), 'path', fullfile(dir_, 'gone.tsv'), 'copy', true);
rep = db.commitBatch({demoA('bob', 'b1')}, [], [], 'Provenance', struct('inputs', in));
verifyFalse(testCase, rep.committed);
verifyEqual(testCase, {rep.refusals.code}, {'did2:database:inputSourceMissing'});
verifyEqual(testCase, db.count(), 1);
% a copy made, then the transaction rolled back: the copy is deleted again
in = struct('name', 'good.tsv', 'sha256', shaBytes(), 'path', good, 'copy', true);
badDoc = demoA('bob', 'b1');
badDoc = badDoc.set('session_id', '');   % fails validation inside the transaction (base.json)
rep = db.commitBatch({badDoc}, [], [], 'Provenance', struct('inputs', in));
verifyFalse(testCase, rep.committed);
verifyEmpty(testCase, db.commits());
verifyEmpty(testCase, storedInputs(db), 'a rolled-back commit keeps no copy');
end

function testAnOldDatabaseReadsItsOneFileRowsAsAListOfOne(testCase)
[db, ~, file] = freshDb(testCase);
b = demoA('bob', 'b1');
rep = db.commitBatch({b}, [], [], 'Provenance', struct('by', 'tester', ...
    'input_name', 'mice.xlsx', 'input_sha256', shaAbc()));
verifyTrue(testCase, rep.committed);
% as a database written before the input list: no commit_inputs table
mksqlite(db.testHookDbId(), 'DROP TABLE commit_inputs');
db.close();
db = did2.database.sqlitedb(file);
testCase.addTeardown(@() db.close());
L = db.commits().inputs;
verifyEqual(testCase, L, struct('name', 'mice.xlsx', 'sha256', shaAbc(), 'path', '', 'copy', false), ...
    'the one-file columns, as a list of one');
verifyEqual(testCase, db.commitOf(did2.document.idOf(b)).inputs, L);
t = mksqlite(db.testHookDbId(), ...
    'SELECT name FROM sqlite_master WHERE type = ''table'' AND name = ''commit_inputs''');
verifyNumElements(testCase, t, 1, 'the table is created on open');
% a commit that names no input lists none
db.commitBatch({demoA('carol', 'c1')}, [], [], 'Provenance', struct('by', 'tester'));
log = db.commits();
verifyEmpty(testCase, log(2).inputs);
% and the upgraded database records a list
in = struct('name', {'x.csv', 'y.csv'}, 'sha256', {shaEmpty(), shaBytes()});
db.commitBatch({demoA('dave', 'd1')}, [], [], 'Provenance', struct('inputs', in));
log = db.commits();
verifyEqual(testCase, {log(3).inputs.name}, {'x.csv', 'y.csv'});
end

function testInputPathOfAnUnknownHashErrors(testCase)
[db, ~] = freshDb(testCase);
verifyError(testCase, @() db.inputPath(repmat('c', 1, 64)), 'did2:database:noSuchInput');
verifyError(testCase, @() db.inputPath('abc'), 'did2:database:badInput');
verifyError(testCase, @() db.inputPath(''), 'did2:database:badInput');
end

function testProvenanceInputsAreChecked(testCase)
[db, ~] = freshDb(testCase);
d = demoA('a', 'a');
verifyError(testCase, @() db.commitBatch({d}, [], [], 'Provenance', ...
    struct('inputs', struct('name', 'x', 'sha256', 'abc'))), 'did2:database:badBatch', ...
    'a SHA-256 is 64 hexadecimal digits');
verifyError(testCase, @() db.commitBatch({d}, [], [], 'Provenance', ...
    struct('inputs', struct('name', 'x'))), 'did2:database:badBatch', 'an input needs its hash');
verifyError(testCase, @() db.commitBatch({d}, [], [], 'Provenance', ...
    struct('inputs', struct('name', 'x', 'sha256', shaAbc(), 'role', 'map'))), 'did2:database:badBatch');
verifyError(testCase, @() db.commitBatch({d}, [], [], 'Provenance', ...
    struct('inputs', struct('name', 'x', 'sha256', shaAbc(), 'copy', 'yes'))), 'did2:database:badBatch');
verifyError(testCase, @() db.commitBatch({d}, [], [], 'Provenance', ...
    struct('input_name', 'other.csv', 'inputs', struct('name', 'x', 'sha256', shaAbc()))), ...
    'did2:database:badBatch', 'the one-file columns are the first input''s');
verifyEqual(testCase, db.count(), 0);
end

% ---- helpers ----

function [db, folder, file] = freshDb(testCase)
% a database in a folder of its own, so its input store is its own
folder = tempname;
mkdir(folder);
file = fullfile(folder, 'db.sqlite');
db = did2.database.sqlitedb(file);
testCase.addTeardown(@() rmdir(folder, 's'));
testCase.addTeardown(@() db.close());
end

function f = writeBytes(f, bytes)
fid = fopen(f, 'w');
fwrite(fid, bytes, 'uint8');
fclose(fid);
end

function b = readBytes(f)
fid = fopen(f, 'r');
b = fread(fid, Inf, '*uint8')';
fclose(fid);
end

function names = storedInputs(db)
% every file in the input store, partial copies included
names = {};
if isfolder(db.inputDir)
    d = dir(db.inputDir);
    names = {d(~[d.isdir]).name};
end
end

function v = fieldOrEmpty(s, f)
v = '';
if isfield(s, f)
    v = s.(f);
end
end

function h = shaAbc()
h = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
end

function h = shaEmpty()
h = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
end

function h = shaBytes()
% uint8(0:255)
h = '40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880';
end

function [docs, queries] = fixtureDocs()
a = demoA('alice', 'a1');
b = demoA('bob', 'b2');
c = demoA('carol', 'c3');
e = did2.document.blank('demoC');
e = e.set('session_id', 'session-alice');
e = e.set('name', 'edges');
e = e.set('value', 'e');
e = e.set('depends_on', struct('name', {'item1', 'item2'}, ...
    'document_id', {did2.document.idOf(a), did2.document.idOf(b)}));
docs = {a, b, c, e};
queries = {did2.query(), did2.query('', 'isa', 'demoA'), did2.query('', 'isa', 'demoC'), ...
    did2.query('value', 'exact_string', 'b2'), did2.query('name', 'regexp', '^(a|c)'), ...
    did2.query('', 'depends_on', 'item1', did2.document.idOf(a)), ...
    did2.query('', 'depends_on', '*', did2.document.idOf(b)), ...
    did2.query('name', 'exact_string', 'nobody')};
end

function s = readsOf(db, queries)
% every read that existed before versions, over every stored document
s = struct();
s.ids = db.allIds();
s.count = db.count();
s.has = cellfun(@(i) db.has(i), s.ids);
s.bodies = cellfun(@(i) db.get(i).toJSON(), s.ids, 'UniformOutput', false);
s.sessions = cellfun(@(i) db.sessionsOf(i), s.ids, 'UniformOutput', false);
s.search = cell(1, numel(queries));
s.searchIds = cell(1, numel(queries));
for k = 1:numel(queries)
    s.search{k} = cellfun(@(d) d.toJSON(), db.search(queries{k}), 'UniformOutput', false);
    s.searchIds{k} = db.searchIds(queries{k});
end
end

function doc = demoA(name, value)
doc = did2.document.blank('demoA');
doc = doc.set('session_id', sprintf('session-%s', name));
doc = doc.set('name', name);
doc = doc.set('creation_timestamp', '2024-06-01T12:00:00.000Z');
doc = doc.set('value', value);
end

function b = makeV1Body(id)
% a did_v1 body as testSqliteDbFlatLayout's makeV1Body writes it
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

function addVersionFields(file)
% the root's version fields, as did-schema's `document` declares them
txt = fileread(file);
fields = [ ...
    '{"name": "version", "type": "integer", "blank_value": 1, "default_value": 1, ' ...
    '"mustBeNonEmpty": true, "mustBeScalar": true, "mustNotHaveNaN": false, ' ...
    '"queryable": true, "ontology": null, "documentation": "the version", "constraints": {}}, ' ...
    '{"name": "version_reason", "type": "char", "blank_value": "", "default_value": "", ' ...
    '"mustBeNonEmpty": false, "mustBeScalar": true, "mustNotHaveNaN": false, ' ...
    '"queryable": false, "ontology": null, "documentation": "why", "constraints": {}}, ' ...
    '{"name": "version_by", "type": "char", "blank_value": "", "default_value": "", ' ...
    '"mustBeNonEmpty": false, "mustBeScalar": true, "mustNotHaveNaN": false, ' ...
    '"queryable": false, "ontology": null, "documentation": "who", "constraints": {}}, ' ...
    '{"name": "retracted", "type": "boolean", "blank_value": false, "default_value": false, ' ...
    '"mustBeNonEmpty": false, "mustBeScalar": true, "mustNotHaveNaN": false, ' ...
    '"queryable": true, "ontology": null, "documentation": "retracted", "constraints": {}}'];
out = regexprep(txt, '\}(\s*)\](\s*)\}(\s*)$', ['}, ' fields '$1]$2}$3'], 'once');
if strcmp(out, txt)
    error('testSqliteDbVersions:anchor', '%s: the fields list end was not found.', file);
end
fid = fopen(file, 'w');
fwrite(fid, out);
fclose(fid);
end

function deleteIfThere(file)
if isfile(file)
    delete(file);
end
end
