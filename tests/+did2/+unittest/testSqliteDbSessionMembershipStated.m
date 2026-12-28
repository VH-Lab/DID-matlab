function tests = testSqliteDbSessionMembershipStated
% testSqliteDbSessionMembershipStated - the session index of
%   did2.database.sqlitedb on a schema with NO `session_id` (the step-8
%   switch of the flat-layout plan, did-schema #414), where each document's
%   sessions are derived from its stated links.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley: 2026-11-30 [session membership is stated, not stored] ("membership
%   is always stated, never inferred ... a session's delete or export acts
%   only on documents whose stated memberships are all in it"); 2026-12-01 [a
%   relation's sessions] ("A relation with a time belongs to the sessions of
%   its ends whose time overlaps the relation's time; a relation with no time,
%   to every session of its ends; a relation scoped to one epoch
%   (`epoch_id`), to that epoch's session. When the times are not on a shared
%   clock, it falls back to every session of its ends, and the index's `via`
%   records the fallback. An entity's sessions come from the interactions that
%   name it, not from its relations"); [session membership is its own table];
%   2026-12-02 [the session index is updated incrementally] (an add or remove
%   recomputes only the memberships it changes; the full rebuild stays as a
%   check and repair tool; incremental equals a full rebuild after a random
%   sequence of adds and removes on the 25-document graph), [a timed relation
%   falls back to all its ends' sessions], [a supporting document belongs to
%   the sessions that use it]; 2026-12-03 [the session index rebuilds past 1%
%   of an add], [the session index has a batch remove], [a batch remove
%   rebuilds past 1% or 200 documents].
%
%   setupOnce copies the minimal fixture schema and, in the COPY only, makes
%   it flat (`"layout": "flat"`, base's `datestamp` renamed
%   `creation_timestamp`, as testSqliteDbFlatLayout does), removes base's
%   `session_id` field, and writes a binding_registry_meta.json with four
%   relation_bindings rows (their `passes`). The documents are flat bodies of
%   the V_eta classes (entity, observation, assertion, directed_relation,
%   time_reference, sampled_body), stored with Validate=false: the fixture
%   schema does not declare those classes, and what is tested is the index,
%   not validation. One did_v1 document is carried as stored.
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
fixtureDir = fullfile(fileparts(thisDir), 'fixtures', 'schema_minimal');
tmp = tempname;
mkdir(tmp);
copyfile(fullfile(fixtureDir, '*.json'), tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
renameDatestamp(fullfile(tmp, 'base.json'));
removeSessionId(fullfile(tmp, 'base.json'));
writeText(fullfile(tmp, 'did_schema_meta.json'), sprintf('{\n    "layout": "flat"\n}\n'));
writeText(fullfile(tmp, 'binding_registry_meta.json'), bindingRegistry());
did2.schema.cache.setSchemaPath(tmp);
testCase.TestData.schemaDir = tmp;
testCase.TestData.fixtureDir = fixtureDir;
end

function teardownOnce(~)
did2.schema.cache.resetSingleton();
end

function setup(testCase)
did2.schema.cache.setSchemaPath(testCase.TestData.schemaDir);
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

% ---- the mode ----

function testTheCopyHasNoSessionId(testCase)
c = did2.schema.cache.shared();
verifyFalse(testCase, c.sessionIdIsEdge());
verifyTrue(testCase, c.sessionIsStated(), ...
    'flat with no session_id: the builder and the migration write none');
verifyEqual(testCase, testCase.TestData.db.sessionMembershipMode(), 'stated');
end

% ---- the derivation, end to end ----

function testEveryDocumentGetsItsStatedSessions(testCase)
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
got = rowKeys(db.sessionMembership());
expect = rowKeys(expectedRows());
fprintf('testEveryDocumentGetsItsStatedSessions: %d rows for %d documents (expected %d rows)\n', ...
    numel(got), db.count(), numel(expect));
verifyEqual(testCase, got, expect);
end

function testWhatHasNoStatedSessionHasNoRow(testCase)
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
% P: an entity no interaction names ([an entity no interaction names is
% carried for mapping]); O4: an interaction framed on the dataset; DS: the
% dataset; T_d, T_r, T_x: times on the dataset or on no frame
for id = {'P', 'O4', 'DS', 'T_d', 'T_r', 'T_x'}
    verifyEqual(testCase, db.sessionsOf(id{1}), {}, id{1});
end
end

function testAnEntityIsNotGivenSessionsByItsRelations(testCase)
% C is named only in S2; R_part (C part_of M) and R_timed relate it to M,
% which is named in S1 too, and C stays in S2 only
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
verifyEqual(testCase, db.sessionsOf('C'), {'S2'});
verifyEqual(testCase, db.sessionsOf('M'), {'S1', 'S2'});
end

function testTheRebuildReportHasADenominator(testCase)
db = testCase.TestData.db;
g = graph();
db.add(g, 'Validate', false);
report = db.rebuildSessionMembership();
d = report.derivation;
fprintf(['testTheRebuildReportHasADenominator: %d documents, %d with membership, ' ...
    '%d rows, %d relation fallback(s), %d dataset frame(s), %d passes rows read\n'], ...
    d.documents, d.with_membership, d.rows, d.relation_fallbacks, d.dataset_frames, d.passes_rows);
verifyEqual(testCase, report.mode, 'stated');
verifyEqual(testCase, report.documents, numel(g));
verifyEqual(testCase, d.documents, numel(g));
verifyEqual(testCase, d.rows, numel(expectedRows()));
verifyEqual(testCase, report.rows, d.rows);
verifyGreaterThan(testCase, report.deps, 0, 'what each derivation read is recorded');
verifyEqual(testCase, d.relation_fallbacks, 1);
verifyEqual(testCase, d.dataset_frames, 1);
verifyEqual(testCase, d.unresolved_frames, 0);
verifyEqual(testCase, d.passes_rows, 8, 'four rows, each by node and by name');
kinds = fieldnames(d.by_kind);
total = 0;
for k = 1:numel(kinds)
    total = total + d.by_kind.(kinds{k});
end
verifyEqual(testCase, total, d.documents, 'every document has one kind');
end

% ---- upkeep on add and remove ----

function testAnAddRecomputesOnlyWhatItChanges(testCase)
% [the session index is updated incrementally]: an interaction O5 naming C
% in S1 recomputes O5, C (named by it), A1 (it reaches C through part_of),
% and the relations with C as an end that are not scoped to an epoch; nothing
% else, and the index is what a full rebuild gives. On 25 documents one add
% is over 1% of the database, which rebuilds the index ([the session index
% rebuilds past 1% of an add]), so the threshold is lifted here to see the
% incremental path (testTheDecidedThresholds tests the threshold)
db = testCase.TestData.db;
db.testHookSetRebuildThreshold(Inf, Inf);
db.add(graph(), 'Validate', false);
before = db.testHookMembershipUpkeep();
db.add(flat('O5', 'observation', {'interaction', 'statement', 'base'}, ...
    {'entity_id', 'C', 'frame_id', 'S1'}), 'Validate', false);
after = db.testHookMembershipUpkeep();
fprintf('testAnAddRecomputesOnlyWhatItChanges: derived again %d of %d documents: %s\n', ...
    numel(after.last), db.count(), strjoin(after.last, ' '));
verifyEqual(testCase, after.full, before.full, 'no full rebuild');
verifyEqual(testCase, after.incremental, before.incremental + 1);
verifyEqual(testCase, sort(after.last), sort({'O5', 'C', 'A1', 'R_part', 'R_timed', 'R_fb'}));
verifyTrue(testCase, db.verifySessionMembership().same);
end

function testARemoveRecomputesOnlyWhatItChanges(testCase)
db = testCase.TestData.db;
db.testHookSetRebuildThreshold(Inf, Inf);   % as in testAnAddRecomputesOnlyWhatItChanges
db.add(graph(), 'Validate', false);
db.remove('O3');   % the only interaction naming C
after = db.testHookMembershipUpkeep();
verifyEqual(testCase, sort(after.last), sort({'C', 'A1', 'R_part', 'R_timed', 'R_fb'}));
verifyTrue(testCase, db.verifySessionMembership().same);
end

function testIncrementalEqualsAFullRebuildAfterRandomAddsAndRemoves(testCase)
% [the session index is updated incrementally]: after every step of a random
% sequence of adds (one document, or several in one add) and removes on the
% 25-document graph, the index add and remove kept equals a full rebuild,
% rows and recorded reads both (verifySessionMembership, which writes
% nothing, so a difference would carry on to the next step). Each document
% may be added before the documents it points at.
% The rebuild threshold is lifted ('incremental'), so every step is kept
% incrementally; testIncrementalOrRebuildEqualsAFullRebuild crosses it.
runRandomSequence(testCase, graph(), 1:4, 60, 'incremental');
end

function testIncrementalEqualsAFullRebuildWithSupportingDocuments(testCase)
% the same, on the graph with the supporting documents of
% testASupportingDocumentBelongsToTheSessionsThatUseIt
runRandomSequence(testCase, [graph(), supportingDocs()], 5:6, 80, 'incremental');
end

function testIncrementalOrRebuildEqualsAFullRebuild(testCase)
% [the session index rebuilds past 1% of an add], [a batch remove rebuilds
% past 1% or 200 documents]: each step, an add of 1 to 4 documents or a
% batch remove of 1 to 4, is put at random on one side of the threshold or
% the other (testHookSetRebuildThreshold: 0, every batch rebuilds; Inf, every
% batch is updated incrementally; on these small graphs 1% is under one
% document, so the decided threshold would rebuild every step), and after
% every step the index equals a full rebuild, whichever way the step kept it
% and whichever way the step before it did. testTheDecidedThresholds tests
% the 1% and 200 comparisons themselves.
runRandomSequence(testCase, graph(), 7:8, 60, 'either');
runRandomSequence(testCase, [graph(), supportingDocs()], 9:10, 80, 'either');
end

function testTheDecidedThresholds(testCase)
% the decided thresholds, on 160 documents (four copies of the graph and its
% supporting documents, ids suffixed): 1% is 1.60 documents
db = testCase.TestData.db;
docs = blocks(4);
ids = cellfun(@(d) did2.document.idOf(d), docs, 'UniformOutput', false);
byId = @(names) docs(ismember(ids, names));
db.add(docs, 'Validate', false);
verifyEqual(testCase, db.count(), 160);
u0 = db.testHookMembershipUpkeep();
db.remove('O3_b1');                          % 1 <= min(1.60, 200): incremental
u1 = db.testHookMembershipUpkeep();
verifyEqual(testCase, [u1.full, u1.incremental], [u0.full, u0.incremental + 1], 'remove of 1');
verifyTrue(testCase, db.verifySessionMembership().same);
db.remove({'O2_b2', 'O4_b2'});               % 2 > min(1.59, 200): one rebuild
u2 = db.testHookMembershipUpkeep();
verifyEqual(testCase, [u2.full, u2.incremental], [u1.full + 1, u1.incremental], 'batch remove of 2');
verifyEqual(testCase, db.count(), 157);
verifyTrue(testCase, db.verifySessionMembership().same);
db.add(byId({'O3_b1'}), 'Validate', false);  % 1 <= 1% of 158: incremental
u3 = db.testHookMembershipUpkeep();
verifyEqual(testCase, [u3.full, u3.incremental], [u2.full, u2.incremental + 1], 'add of 1');
verifyTrue(testCase, db.verifySessionMembership().same);
db.add(byId({'O2_b2', 'O4_b2'}), 'Validate', false);   % 2 > 1% of 160: rebuild
u4 = db.testHookMembershipUpkeep();
verifyEqual(testCase, [u4.full, u4.incremental], [u3.full + 1, u3.incremental], 'add of 2');
verifyTrue(testCase, db.verifySessionMembership().same);
% the 200-document cap of a batch remove, scaled down: with the cap at 2
% (and no share limit) a batch of 2 is updated, a batch of 3 rebuilt
db.testHookSetRebuildThreshold(Inf, 2);
db.remove({'O1_b3', 'O6_b3'});
u5 = db.testHookMembershipUpkeep();
verifyEqual(testCase, [u5.full, u5.incremental], [u4.full, u4.incremental + 1], 'batch remove of 2, cap 2');
db.remove({'O7_b3', 'O8_b3', 'A2_b3'});
u6 = db.testHookMembershipUpkeep();
verifyEqual(testCase, [u6.full, u6.incremental], [u5.full + 1, u5.incremental], 'batch remove of 3, cap 2');
verifyEqual(testCase, db.count(), 155);
verifyTrue(testCase, db.verifySessionMembership().same);
end

function testABatchRemoveTakesEveryDocumentNamed(testCase)
% a batch remove takes every document named and ignores an id not stored
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
db.remove({'O3', 'R_part', 'not_stored'});
verifyFalse(testCase, db.has('O3'));
verifyFalse(testCase, db.has('R_part'));
verifyEqual(testCase, db.count(), 23);
% with no interaction naming it, C is walked ([session index walks
% relations], [relations place by link and by containment], Jess Haley,
% 2026-12-11): M is located_in C, so C, its parent, is in M's sessions, and C
% is part_of M, a containment row, so C is in M's sessions (before the
% decision: none)
verifyEqual(testCase, db.sessionsOf('C'), db.sessionsOf('M'));
verifyEqual(testCase, db.sessionsOf('C'), {'S1', 'S2'});
verifyTrue(testCase, db.verifySessionMembership().same);
end

function testAMembershipChangeDropsTheDerivedRowsThatReadIt(testCase)
% A derived row records the documents its answer was read from, read through
% a session's search (member_of_session). Adding O5, an interaction naming C
% in S1, writes no C, but changes C's sessions ({S2} -> {S1, S2}): the rows
% recording C are dropped, as a write of C would drop them; a row recording
% only M, whose sessions do not change, is kept. Both upkeeps: incremental
% (threshold lifted) and the full rebuild one add of 1 in 25 documents makes
% ([the session index rebuilds past 1% of an add]). NDI-matlab Dab run
% 48964267403 (epochIndexEquivalence): a reader row read while a stated
% rig's device was removed outlived the device's re-adding.
for how = {'incremental', 'rebuild'}
    f = [tempname() '.sqlite'];   % a database of its own for each upkeep
    db = did2.database.sqlitedb(f);
    testCase.addTeardown(@() closeAndDelete(db, f));
    if strcmp(how{1}, 'incremental')
        db.testHookSetRebuildThreshold(Inf, Inf);
    else
        db.testHookSetRebuildThreshold(0.01, 200);
    end
    db.add(graph(), 'Validate', false);
    verifyEqual(testCase, db.sessionsOf('C'), {'S2'});
    db.derivedPut('ns', 'scope', 'readsC', '{"x":1}', 'v1', {'C'});
    db.derivedPut('ns', 'scope', 'readsM', '{"x":2}', 'v1', {'M'});
    before = db.testHookMembershipUpkeep();
    db.add(flat('O5', 'observation', {'interaction', 'statement', 'base'}, ...
        {'entity_id', 'C', 'frame_id', 'S1'}), 'Validate', false);
    after = db.testHookMembershipUpkeep();
    if strcmp(how{1}, 'incremental')
        verifyEqual(testCase, after.incremental, before.incremental + 1, how{1});
    else
        verifyEqual(testCase, after.full, before.full + 1, how{1});
    end
    verifyEqual(testCase, db.sessionsOf('C'), {'S1', 'S2'}, how{1});
    verifyEmpty(testCase, db.derivedGet('ns', 'scope', 'readsC', 'v1'), ...
        [how{1} ': the row that read C, whose sessions changed, is dropped']);
    verifyEqual(testCase, db.derivedGet('ns', 'scope', 'readsM', 'v1'), '{"x":2}', ...
        [how{1} ': the row that read only M, whose sessions did not change, is kept']);
end
end

function testAnAddReachesOtherDocuments(testCase)
% an interaction naming C in S1 gives C (and the assertion-free relation
% R_part, whose end C now has S1) a session in S1
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
verifyEqual(testCase, db.sessionsOf('C'), {'S2'});
db.add(flat('O5', 'observation', {'interaction', 'statement', 'base'}, ...
    {'entity_id', 'C', 'frame_id', 'S1'}), 'Validate', false);
verifyEqual(testCase, db.sessionsOf('C'), {'S1', 'S2'});
verifyEqual(testCase, db.sessionsOf('O5'), {'S1'});
verifyTrue(testCase, any(strcmp(db.sessionMembers('S1'), 'C')));
end

function testARemoveReachesOtherDocuments(testCase)
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
db.remove('O3');   % the only interaction naming C
verifyEqual(testCase, db.sessionsOf('O3'), {});
% C is then walked to M's sessions: the parent of located_in from M, and the
% child of part_of to M ([session index walks relations], [relations place by
% link and by containment], Jess Haley, 2026-12-11; before them, none)
verifyEqual(testCase, db.sessionsOf('C'), db.sessionsOf('M'));
verifyEqual(testCase, db.sessionsOf('C'), {'S1', 'S2'});
verifyFalse(testCase, any(strcmp(db.sessionMembers('S2'), 'O3')));
end

function testReopeningKeepsTheIndex(testCase)
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
before = db.sessionMembership();
db.close();
db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
verifyEqual(testCase, db.sessionMembership(), before);
end

function testAStaleIndexIsRebuiltOnOpen(testCase)
% an index written before the incremental upkeep (marked stale in meta by
% an add, with no record of what each derivation read) is rebuilt on open,
% and the upkeep then carries on from it
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
db.close();
id = mksqlite(0, 'open', testCase.TestData.tmpFile);
mksqlite(id, 'DELETE FROM session_membership');
mksqlite(id, 'DELETE FROM session_membership_deps');
mksqlite(id, 'DELETE FROM meta WHERE key IN (''session_membership_upkeep'', ''session_membership_at'')');
mksqlite(id, 'INSERT OR REPLACE INTO meta(key, value) VALUES(''session_membership_stale'', ''1'')');
mksqlite(id, 'close');
db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
verifyEqual(testCase, db.testHookMembershipUpkeep().full, 1, 'rebuilt once, on open');
verifyEqual(testCase, rowKeys(db.sessionMembership()), rowKeys(expectedRows()));
db.add(flat('O5', 'observation', {'interaction', 'statement', 'base'}, ...
    {'entity_id', 'C', 'frame_id', 'S1'}), 'Validate', false);
verifyEqual(testCase, db.sessionsOf('C'), {'S1', 'S2'});
verifyTrue(testCase, db.verifySessionMembership().same);
end

function testReopeningAfterAnAddDoesNotRebuild(testCase)
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
db.remove('O3');
db.close();
db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
verifyEqual(testCase, db.testHookMembershipUpkeep().full, 0, 'the index kept by add and remove is current');
verifyTrue(testCase, db.verifySessionMembership().same);
end

% ---- supporting documents ----

function testASupportingDocumentBelongsToTheSessionsThatUseIt(testCase)
% [a supporting document belongs to the sessions that use it]: a method (MT)
% or pipeline entity (PL) the sessions of the interactions naming it by
% method_id; a coordinate_system (CS) those of the statements naming it by
% coordinate_system_id; a standalone value document (VAL) those of the
% statements and relations naming it by value_id (and its data body B2
% follows it, [a body owned by a value follows the value]); a migration (MG)
% no session. (No purpose: the class retired, [purpose retires], Jess Haley,
% 2026-12-11.) [a body or value
% passes its sessions to what it names]: a data body naming a method is a
% user of it (MT2, named by B2, owned by VAL: S1; MT3, named by B3, owned by
% O8: S2), and so is a position value naming a coordinate_system (CS2, named
% by POS, which O8 names: S2)
db = testCase.TestData.db;
db.add([graph(), supportingDocs()], 'Validate', false);
rows = db.sessionMembership();
got = rowKeys(rows(ismember({rows.document_id}, {'MT', 'PL', 'CS', 'VAL', 'B2', 'MG', ...
    'MT2', 'POS', 'CS2', 'B3', 'MT3'})));
expect = sort({'MT|S1|method', 'PL|S2|method', 'CS|S1|coordinate_system', ...
    'CS|S2|coordinate_system', 'VAL|S1|value', 'B2|S1|owner', ...
    'MT2|S1|method', 'POS|S2|value', 'CS2|S2|coordinate_system', 'B3|S2|owner', 'MT3|S2|method'});
fprintf('testASupportingDocumentBelongsToTheSessionsThatUseIt: %s\n', strjoin(got, ', '));
verifyEqual(testCase, got, expect);
verifyEqual(testCase, db.sessionsOf('MG'), {});
verifyTrue(testCase, db.verifySessionMembership().same);
end

function testABodyOrValuePassesItsSessionsToWhatItNames(testCase)
% [a body or value passes its sessions to what it names]: as the users come
% and go, so do the sessions. Removing O8 takes POS, B3 and so CS2 and MT3
% out of S2; removing VAL's users (O6, R_v) takes VAL, B2 and MT2 out of S1
db = testCase.TestData.db;
docs = supportingDocs();
db.add([graph(), docs], 'Validate', false);
ids = cellfun(@(d) did2.document.idOf(d), docs, 'UniformOutput', false);
db.remove('O8');
for id = {'POS', 'B3', 'CS2', 'MT3'}
    verifyEqual(testCase, db.sessionsOf(id{1}), {}, id{1});
end
db.add(docs{strcmp(ids, 'O8')}, 'Validate', false);
verifyEqual(testCase, db.sessionsOf('CS2'), {'S2'});
verifyEqual(testCase, db.sessionsOf('MT3'), {'S2'});
db.remove('O6');
db.remove('R_v');
for id = {'VAL', 'B2', 'MT2'}
    verifyEqual(testCase, db.sessionsOf(id{1}), {}, id{1});
end
db.add(docs{strcmp(ids, 'R_v')}, 'Validate', false);
verifyEqual(testCase, db.sessionsOf('MT2'), {'S1'});
verifyTrue(testCase, db.verifySessionMembership().same);
end

function testASupportingDocumentFollowsItsUsers(testCase)
% removing the only interaction naming MT takes MT out of S1; adding it back
% puts it in again
db = testCase.TestData.db;
db.add([graph(), supportingDocs()], 'Validate', false);
verifyEqual(testCase, db.sessionsOf('MT'), {'S1'});
docs = supportingDocs();
o6 = docs{strcmp(cellfun(@(d) did2.document.idOf(d), docs, 'UniformOutput', false), 'O6')};
db.remove('O6');
verifyEqual(testCase, db.sessionsOf('MT'), {});
verifyEqual(testCase, db.sessionsOf('VAL'), {'S1'}, 'still named by R_v, scoped to EP1 (S1)');
db.add(o6, 'Validate', false);
verifyEqual(testCase, db.sessionsOf('MT'), {'S1'});
verifyTrue(testCase, db.verifySessionMembership().same);
end

function testOpeningUnderASessionIdSchemaKeepsTheStatedIndex(testCase)
% the index is always built from stated membership: opened under a schema
% whose root declares `session_id` (the fixture as it is), it is the same
% index. The 'session_id' mode (rebuilt from documents.session_id) is removed
% with that column ([session membership is its own table], Jess Haley,
% 2026-12-01: "documents.session_id is dropped with the switch").
db = testCase.TestData.db;
g = graph();
db.add(g, 'Validate', false);
before = db.sessionMembership();
db.close();
did2.schema.cache.setSchemaPath(testCase.TestData.fixtureDir);
db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
verifyEqual(testCase, db.sessionMembershipMode(), 'stated');
verifyEqual(testCase, db.sessionMembership(), before);
end

% ---- the membership query (Proposed (not decided); did-schema #414, step 6) ----

function testTheMembershipQueryReturnsExactlyTheStatedMembers(testCase)
% `member_of_session` returns, for each session, exactly the documents the
% graph states to belong to it (expectedRows: through an interaction, a
% time, an epoch, a relation, an owner, an assertion) and the carried did_v1
% document by its base.session_id, and nothing else
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
rows = expectedRows();
for sid = {'S1', 'S2'}
    expect = rowSorted(unique({rows(strcmp({rows.session_id}, sid{1})).document_id}));
    got = rowSorted(db.searchIds(did2.query('', 'member_of_session', sid{1})));
    fprintf('testTheMembershipQueryReturnsExactlyTheStatedMembers: %s: %d of %d documents (expected %d)\n', ...
        sid{1}, numel(got), db.count(), numel(expect));
    verifyEqual(testCase, got, expect, sid{1});
end
verifyTrue(testCase, any(strcmp(db.searchIds(did2.query('', 'member_of_session', 'S1')), ...
    'aaaa1111bbbb2222_sessionstated_v1')), 'the carried v1 document, by its base.session_id');
verifyEmpty(testCase, db.searchIds(did2.query('', 'member_of_session', 'no_such_session')));
end

function testTheMembershipQueryFollowsLinksToSupportingDocuments(testCase)
% a method named by an interaction's method_id, a relation, an interaction:
% each is returned in the sessions it is stated to belong to, and the query
% agrees with the index (sessionMembers) in every session
db = testCase.TestData.db;
db.add([graph(), supportingDocs()], 'Validate', false);
s1 = db.searchIds(did2.query('', 'member_of_session', 'S1'));
s2 = db.searchIds(did2.query('', 'member_of_session', 'S2'));
fprintf('testTheMembershipQueryFollowsLinksToSupportingDocuments: S1 %d, S2 %d of %d documents\n', ...
    numel(s1), numel(s2), db.count());
verifyEqual(testCase, rowSorted(s1), rowSorted(db.sessionMembers('S1')));
verifyEqual(testCase, rowSorted(s2), rowSorted(db.sessionMembers('S2')));
% stated through a link: MT (method_id of O6, framed on S1), R_v (scoped to
% EP1, S1's epoch), O6 (its frame), MT3 (method_id of B3, owned by O8 in S2)
for id = {'MT', 'R_v', 'O6', 'aaaa1111bbbb2222_sessionstated_v1'}
    verifyTrue(testCase, any(strcmp(s1, id{1})), ['S1 ' id{1}]);
end
for id = {'MT3', 'PL', 'O8', 'CS2'}
    verifyTrue(testCase, any(strcmp(s2, id{1})), ['S2 ' id{1}]);
end
% stated in no session: never returned
for id = {'P', 'DS', 'MG', 'O4'}
    verifyFalse(testCase, any(strcmp([s1, s2], id{1})), id{1});
end
end

function testTheMembershipQueryKeepsItsAnswerInEveryForm(testCase)
% the same answer rechecked in memory (the bound evaluator) as from SQL
% alone, AND-ed with a term that leads (the correlated form), negated, and
% over a list of sessions
db = testCase.TestData.db;
db.add([graph(), supportingDocs()], 'Validate', false);
m1 = did2.query('', 'member_of_session', 'S1');
verifyTrue(testCase, db.testHookIsExact(m1));
fast = rowSorted(db.searchIds(m1));
verifyEqual(testCase, fast, rowSorted(db.sessionMembers('S1')));
db.testHookAlwaysRecheck(true);
verifyEqual(testCase, rowSorted(db.searchIds(m1)), fast, 'rechecked in memory');
db.testHookAlwaysRecheck(false);
everyId = db.allIds();
verifyEqual(testCase, rowSorted(db.searchIds(did2.query('', '~member_of_session', 'S1'))), ...
    rowSorted(setdiff(everyId, fast)), 'negated');
both = rowSorted(db.searchIds(did2.query('', 'member_of_session', {'S1', 'S2'})));
verifyEqual(testCase, both, rowSorted(union(db.sessionMembers('S1'), db.sessionMembers('S2'))), 'a list');
% AND-ed with an edge SQLite starts from: the statements naming C by
% entity_id are O3, O6, O8 and A2; O6 is framed on S1, O3 and O8 on S2, and
% A2 (an assertion about C) takes C's sessions, S1 and S2
q = and(m1, did2.query('', 'depends_on', 'entity_id', 'C'));
verifySubstring(testCase, db.testHookExplain(q).sql, 'WHERE sm.document_id = documents.id');
verifyEqual(testCase, rowSorted(db.searchIds(q)), {'A2', 'O6'});
verifyEqual(testCase, rowSorted(db.searchIds(and(did2.query('', 'member_of_session', 'S2'), ...
    did2.query('', 'depends_on', 'entity_id', 'C')))), {'A2', 'O3', 'O8'});
end

function testTheMembershipQueryFollowsAddAndRemove(testCase)
% the query reads the index add and remove keep
db = testCase.TestData.db;
db.add([graph(), supportingDocs()], 'Validate', false);
q = did2.query('', 'member_of_session', 'S1');
verifyTrue(testCase, any(strcmp(db.searchIds(q), 'MT')));
db.remove('O6');   % the only interaction naming MT
verifyFalse(testCase, any(strcmp(db.searchIds(q), 'MT')));
end

function testBaseSessionIdStillReadsTheColumn(testCase)
% today's `base.session_id` query is unchanged: on this schema only the
% carried v1 document has a session id field, so only it is returned
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
verifyEqual(testCase, db.searchIds(did2.query('base.session_id', 'exact_string', 'S1')), ...
    {'aaaa1111bbbb2222_sessionstated_v1'});
end

% ---- an inline time's frame ----

function testAnInlineFramedInteractionIsFoundByItsFrame(testCase)
% [an interaction's time is shared or inline, and names its frame] (Jess
% Haley, 2026-12-10): an interaction with an inline time names its frame by
% its own `frame_id`; it belongs to the frame's session (O2, O3 in S2; O5
% on the epoch EP1, so in EP1's session S1) and a frame query finds it
% beside the shared times framed there
db = testCase.TestData.db;
db.add([graph(), {flat('O5', 'observation', {'interaction', 'statement', 'base'}, ...
    {'entity_id', 'M', 'frame_id', 'EP1'}, 'time_reference', ...
    struct('value', reading(1, 2)))}], 'Validate', false);
verifyEqual(testCase, db.sessionsOf('O5'), {'S1'}, 'an epoch frame: the epoch''s session');
verifyEqual(testCase, db.sessionsOf('O2'), {'S2'}, 'a session frame: that session');
onS2 = sort(db.searchIds(did2.query('', 'depends_on', 'frame_id', 'S2')));
verifyEqual(testCase, rowSorted(onS2), {'O2', 'O3', 'T_S2'}, ...
    'the inline-framed interactions and the shared time framed by S2');
onEp = sort(db.searchIds(did2.query('', 'depends_on', 'frame_id', 'EP1')));
verifyEqual(testCase, rowSorted(onEp), {'O5', 'T_e'});
inS1 = db.searchIds(did2.query('', 'member_of_session', 'S1'));
verifyTrue(testCase, any(strcmp(inS1, 'O5')), 'the session query finds it too');
end

function testARelationsInlineTimeIsReadFromTheStore(testCase)
% [a relation carries its own time], [the epoch of a relation is its
% time's frame] (Jess Haley, 2026-12-27; did-schema#677,
% VH-Lab/DID-matlab#740): the store reads a directed relation's inline time
% (membershipFacts) as it reads an interaction's. M and C are each in S1
% and S2. R_f, M located in C with its own time framed by the epoch EP1, is
% in EP1's session S1 only, as R_e (the retiring `epoch_id` EP1) is; R_i,
% its own time 50-60 s from DS on no frame, is compared with the sessions'
% times (on the same clock) as R_timed's shared time is: S1 only. Without
% the relation's own time each would be in S1 and S2, as R_part is
db = testCase.TestData.db;
rel = {'relation', 'base'};
db.add([graph(), { ...
    flat('R_f', 'directed_relation', rel, {'child_id', 'M', 'parent_id', 'C', 'frame_id', 'EP1'}, ...
        'relation', term('RO:0001025', 'located in'), 'time_reference', struct('value', reading(1, 2))), ...
    flat('R_i', 'directed_relation', rel, {'child_id', 'M', 'parent_id', 'C', 'origin_id', 'DS'}, ...
        'relation', term('RO:0001025', 'located in'), 'time_reference', struct('value', reading(50, 60)))}], ...
    'Validate', false);
verifyEqual(testCase, db.sessionsOf('R_part'), {'S1', 'S2'}, 'premise: the ends are in S1 and S2');
verifyEqual(testCase, db.sessionsOf('R_e'), {'S1'}, 'the retiring epoch_id shape');
verifyEqual(testCase, db.sessionsOf('R_f'), {'S1'}, 'an epoch frame: the epoch''s session');
verifyEqual(testCase, db.sessionsOf('R_timed'), {'S1'}, 'premise: a shared time 50-60 s is in S1');
verifyEqual(testCase, db.sessionsOf('R_i'), {'S1'}, 'its own time, read from the store, is compared');
onEp = sort(db.searchIds(did2.query('', 'depends_on', 'frame_id', 'EP1')));
verifyEqual(testCase, rowSorted(onEp), {'R_f', 'T_e'}, 'a frame query finds the relation');
end

% ---- report only ----

function testTheCheckComparesWithSessionId(testCase)
db = testCase.TestData.db;
g = graph();
db.add(g, 'Validate', false);
report = db.checkSessionMembership();
verifyEqual(testCase, report.documents, numel(g));
verifyEqual(testCase, report.with_session_id, 1, 'only the carried v1 document');
verifyEqual(testCase, report.agree, 1);
verifyEqual(testCase, report.derived_only, numel(unique(rowKeysDocs(expectedRows()))) - 1);
verifyEqual(testCase, report.agree + report.agree_and_more + report.differ + ...
    report.derived_none + report.derived_only + report.neither, report.documents);
% [dataset-level documents have no session membership] (Jess Haley,
% 2026-12-10): a v2 document with no session is an orphan unless its kind
% is on the registry's closed list. Of the graph's documents with none, DS
% (the dataset) is listed; P (a device no interaction names), O4 (an
% interaction framed on the dataset) and the times on the dataset or on no
% frame (T_d, T_r, T_x) are not
o = report.orphans;
verifyTrue(testCase, o.measured, 'the fixture registry lists the kinds');
verifyEqual(testCase, o.documents, numel(g), 'the denominator');
verifyEqual(testCase, o.v1_not_checked, 1);
verifyEqual(testCase, o.session_less, 1);
verifyEqual(testCase, rowSorted(o.orphan_ids), {'O4', 'P', 'T_d', 'T_r', 'T_x'});
verifyEqual(testCase, o.orphans, 5);
verifyEqual(testCase, o.with_membership + o.session_less + o.orphans, o.checked);
end

function testDatasetLevelKindsAreNotOrphans(testCase)
% a person, software and a method no session uses are dataset-level, not
% orphans; an organism no interaction names is an orphan
db = testCase.TestData.db;
ent = {'base'};
docs = [graph(), {flat('PER', 'entity', ent, {}, 'type', term('NCIT:C25190', 'Person')), ...
    flat('SWX', 'entity', ent, {}, 'type', term('IAO:0000010', 'software')), ...
    flat('MTX', 'method', ent, {}), ...
    flat('ORG', 'entity', ent, {}, 'type', term('COB:0000022', 'organism'))}];
db.add(docs, 'Validate', false);
o = db.checkSessionMembership('Quiet', true).orphans;
verifyEqual(testCase, o.session_less, 4, 'DS, PER, SWX, MTX');
verifyTrue(testCase, any(strcmp(o.orphan_ids, 'ORG')));
verifyFalse(testCase, any(ismember({'DS', 'PER', 'SWX', 'MTX'}, o.orphan_ids)));
end

% ---- the random sequence ----

% ---- the membership cache: epochs and studies (VH-Lab/DID-matlab#726) ----

function testTheUnitIndexHoldsEpochsAndStudies(testCase)
% [the four experimental units], [time places statements, participation
% places entities], [NDI reads by dataset, with units as filters] (Jess
% Haley, 2026-12-22): unit_membership holds each document's direct epochs
% and studies; unitsOf and unitMembers compute the upward closure (epoch to
% session to study), which is not stored. The session index of graph() is
% exactly as before.
db = testCase.TestData.db;
db.add([graph(), unitDocs()], 'Validate', false);
got = rowKeys(db.sessionMembership());
expect = rowKeys(expectedRows());
verifyTrue(testCase, all(ismember(expect, got)), 'every session row of graph() is kept');
verifyFalse(testCase, any(startsWith(got, {'SU|', 'A_SU|', 'T_st|', 'O_st|'})), ...
    'in a study, in no session');
u = unitKeys(db.unitMembership());
verifyTrue(testCase, all(ismember({'EP1|EP1|epoch', 'T_e|EP1|frame', 'O1|EP1|time_reference', ...
    'ST|ST|study', 'S1|ST|is_part_of', 'SU|ST|has_participant', 'A_SU|ST|entity', ...
    'O_st|ST|time_reference', 'PE|EP1|participates_in'}, u)), strjoin(u, ' '));
verifyFalse(testCase, any(startsWith(u, 'O1|ST|')), 'the closure is not stored');
% the upward closure, computed
verifyEqual(testCase, db.unitsOf('O1'), sort({'EP1', 'S1', 'ST'}));
verifyEqual(testCase, db.unitsOf('O2'), {'S2'}, 'S2 is part of no study');
verifyEqual(testCase, db.unitsOf('SU'), {'ST'});
verifyEqual(testCase, db.unitsOf('PE'), sort({'EP1', 'S1', 'ST'}), ...
    'an entity in an epoch is in its session and its study');
% membership passes upward only: a document of S1 is not in its epoch
verifyFalse(testCase, any(strcmp(db.unitMembers('EP1'), 'O_s1')), ...
    'being in a session puts a document in none of its epochs');
verifyTrue(testCase, any(strcmp(db.unitMembers('EP1'), 'O1')));
verifyEqual(testCase, db.unitMembers('S1'), db.sessionMembers('S1'), ...
    'a session filter reads the session index');
inSt = db.unitMembers('ST');
verifyTrue(testCase, all(ismember([db.sessionMembers('S1'), {'SU', 'A_SU', 'O_st', 'T_st'}], inSt)), ...
    'a study holds its sessions'' documents and its own');
verifyFalse(testCase, any(ismember(setdiff(db.sessionMembers('S2'), db.sessionMembers('S1')), inSt)), ...
    'and not those of a session that is not part of it');
v = db.verifySessionMembership('Quiet', true);
verifyTrue(testCase, v.same);
verifyGreaterThan(testCase, v.units_stored, 0);
verifyEqual(testCase, v.units_stored, v.units_rebuilt);
r = db.rebuildSessionMembership();
verifyEqual(testCase, r.unit_rows, v.units_stored, 'the rebuild writes the same unit rows');
end

function testTheUnitIndexFollowsEveryWrite(testCase)
% the writer keeps the cache in the same transaction as the documents
% ([NDI reads by dataset, with units as filters]): an add, a commitBatch
% add, a new version, a retraction and a remove each leave both tables equal
% to a rebuild; removing the isPartOf of S1 takes S1's documents out of the
% study, and adding it back puts them in again
db = testCase.TestData.db;
db.testHookSetRebuildThreshold(Inf, Inf);   % the incremental path
db.add(graph(), 'Validate', false);
db.add(unitDocs(), 'Validate', false);
verifyTrue(testCase, db.verifySessionMembership('Quiet', true).same, 'add');
verifyTrue(testCase, any(strcmp(db.unitsOf('O1'), 'ST')));
db.remove('R_st');
verifyTrue(testCase, db.verifySessionMembership('Quiet', true).same, 'remove');
verifyFalse(testCase, any(strcmp(db.unitsOf('O1'), 'ST')), 'S1 is no longer part of ST');
verifyEqual(testCase, db.unitsOf('SU'), {'ST'}, 'its subject still is');
rst = unitDocs();
rst = rst(cellfun(@(d) strcmp(did2.document.idOf(d), 'R_st'), rst));
db.commitBatch(rst, [], [], 'Validate', false);
verifyTrue(testCase, db.verifySessionMembership('Quiet', true).same, 'commitBatch');
verifyTrue(testCase, any(strcmp(db.unitsOf('O1'), 'ST')), 'S1 is part of ST again');
db.remove('SU_hp');
verifyTrue(testCase, db.verifySessionMembership('Quiet', true).same, 'remove the has participant');
u = unitKeys(db.unitMembership());
verifyFalse(testCase, any(strcmp(u, 'SU|ST|has_participant')), 'the has participant row went with it');
verifyEqual(testCase, db.unitsOf('SU'), {'ST'}, 'O_st, framed by ST, still names it');
db.remove({'O_st', 'T_st'});
verifyTrue(testCase, db.verifySessionMembership('Quiet', true).same, 'remove the study-framed statement');
verifyEqual(testCase, db.unitsOf('SU'), {}, 'nothing places the subject now');
verifyEqual(testCase, db.unitsOf('A_SU'), {}, 'nor its assertion');
end

function testAnIndexWithoutTheUnitTableIsRebuiltOnOpen(testCase)
% a database written before the unit table existed (here: the table
% dropped) gains it on open, filled by the rebuild
db = testCase.TestData.db;
db.add([graph(), unitDocs()], 'Validate', false);
n = numel(db.unitMembership());
mksqlite(db.testHookDbId(), 'DROP TABLE unit_membership');
db.close();
db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
verifyEqual(testCase, numel(db.unitMembership()), n);
verifyTrue(testCase, db.verifySessionMembership('Quiet', true).same);
end

function testSingleAddsAndRemovesWriteOnlyWhatChanged(testCase)
% VH-Lab/DID-matlab #729: the upkeep of one add or remove writes only the
% index rows that changed, and the index it keeps equals a full rebuild row
% for row. On graph(), unitDocs() and a rig placed in eight epochs (its
% assertions in every one: [time places statements, participation places
% entities], Jess Haley, 2026-12-22), a scripted sequence of single adds and
% removes (the issue's case first: removing and re-adding a manipulation
% that names the rig), then random single steps. After each step: (1) the
% rows the update deleted and inserted are exactly the rows that left and
% entered the three tables (the removed document's own rows go by the
% cascade, not by the upkeep); (2) the stored index equals a full
% derivation (verifySessionMembership, all three tables); (3) the unit and
% session rows equal those rebuildSessionMembership writes, row for row.
db = testCase.TestData.db;
db.testHookSetRebuildThreshold(Inf, Inf);   % every step is the incremental path
docs = [graph(), unitDocs(), rigDocs(8)];
ids = cellfun(@(d) did2.document.idOf(d), docs, 'UniformOutput', false);
db.add(docs, 'Validate', false);
verifyTrue(testCase, db.verifySessionMembership('Quiet', true).same, 'the starting index');
script = {'-MAN', '+MAN', '-RIG_pin_3', '-A_LEAF', '+A_LEAF', '-RIG', '+RIG', ...
    '+RIG_pin_3', '-EP_r2', '+EP_r2', '-R_st', '+R_st', '-O1', '+O1'};
rng(729, 'twister');
stored = true(1, numel(docs));
for k = 1:20
    i = randi(numel(docs));
    if stored(i)
        script{end+1} = ['-' ids{i}]; %#ok<AGROW>
    else
        script{end+1} = ['+' ids{i}]; %#ok<AGROW>
    end
    stored(i) = ~stored(i);
end
byId = containers.Map(ids, num2cell(1:numel(docs)));
totals = struct('examined', 0, 'deleted', 0, 'inserted', 0, 'unitRows', 0);
for k = 1:numel(script)
    step = script{k};
    id = step(2:end);
    before = indexRowKeys(db);
    if step(1) == '-'
        db.remove(id);
        own = startsWith(before, strcat({'u|', 's|', 'd|'}, id, '|'));
        before = before(~own);   % the cascade's, not the upkeep's
    else
        db.add(docs(byId(id)), 'Validate', false);
    end
    rep = db.testHookMembershipUpkeep().report;
    after = indexRowKeys(db);
    what = sprintf('step %d (%s)', k, step);
    verifyEqual(testCase, rep.rows_deleted, numel(setdiff(before, after)), ...
        [what ': the update deleted exactly the rows that left']);
    verifyEqual(testCase, rep.rows_inserted, numel(setdiff(after, before)), ...
        [what ': the update inserted exactly the rows that entered']);
    verifyEqual(testCase, rep.rows_examined, ...
        rep.session_membership.stored + rep.session_membership.derived ...
        + rep.session_membership_deps.stored + rep.session_membership_deps.derived ...
        + rep.unit_membership.stored + rep.unit_membership.derived, [what ': the denominator']);
    verifyGreaterThanOrEqual(testCase, rep.seconds, 0, what);
    verifyLessThanOrEqual(testCase, rep.documents_changed, rep.documents, what);
    v = db.verifySessionMembership('Quiet', true);
    verifyTrue(testCase, v.same, sprintf(['%s: rows missing {%s} extra {%s}; deps missing {%s} ' ...
        'extra {%s}; units missing {%s} extra {%s}'], what, strjoin(v.rows_missing, ' '), ...
        strjoin(v.rows_extra, ' '), strjoin(v.deps_missing, ' '), strjoin(v.deps_extra, ' '), ...
        strjoin(v.units_missing, ' '), strjoin(v.units_extra, ' ')));
    kept = {db.unitMembership(), db.sessionMembership()};
    db.rebuildSessionMembership();
    verifyEqual(testCase, db.unitMembership(), kept{1}, [what ': unit rows equal a rebuild, row for row']);
    verifyEqual(testCase, db.sessionMembership(), kept{2}, [what ': session rows equal a rebuild, row for row']);
    totals.examined = totals.examined + rep.rows_examined;
    totals.deleted = totals.deleted + rep.rows_deleted;
    totals.inserted = totals.inserted + rep.rows_inserted;
    totals.unitRows = totals.unitRows + numel(kept{1});
    fprintf(['testSingleAddsAndRemovesWriteOnlyWhatChanged %s: derived again %d documents ' ...
        '(%d changed), %d rows examined, %d deleted, %d inserted, %.3f s; %d unit rows stored\n'], ...
        what, rep.documents, rep.documents_changed, rep.rows_examined, rep.rows_deleted, ...
        rep.rows_inserted, rep.seconds, numel(kept{1}));
    if ~v.same
        return;
    end
end
fprintf(['testSingleAddsAndRemovesWriteOnlyWhatChanged: %d steps; %d rows examined, %d deleted, ' ...
    '%d inserted in all (the unit index held %d rows summed over the steps)\n'], numel(script), ...
    totals.examined, totals.deleted, totals.inserted, totals.unitRows);
end

function testASingleRemoveOfAnUnnamedDocumentTouchesOnlyItsOwnRows(testCase)
% VH-Lab/DID-matlab #729: removing A_LEAF, an assertion about the rig that
% nothing names, takes its own rows (by the cascade) and writes no other:
% every other row of the three tables is still stored under the same rowid,
% and the update reports nothing deleted or inserted. A_LEAF is in each of
% the rig's eight epochs (VIA entity), so its own rows are many.
db = testCase.TestData.db;
db.testHookSetRebuildThreshold(Inf, Inf);
db.add([graph(), unitDocs(), rigDocs(8)], 'Validate', false);
before = indexRowKeys(db, true);
own = startsWith(before, strcat({'u|', 's|', 'd|'}, 'A_LEAF', '|'));
nOwnUnits = sum(startsWith(before, 'u|A_LEAF|'));
verifyGreaterThanOrEqual(testCase, nOwnUnits, 8, 'A_LEAF is in every epoch of the rig');
db.remove('A_LEAF');
rep = db.testHookMembershipUpkeep().report;
after = indexRowKeys(db, true);
fprintf(['testASingleRemoveOfAnUnnamedDocumentTouchesOnlyItsOwnRows: %d rows stored before ' ...
    '(%d of A_LEAF, %d of them unit rows), %d after; the update derived again %d documents, ' ...
    'examined %d rows, deleted %d, inserted %d, %.3f s\n'], numel(before), sum(own), nOwnUnits, ...
    numel(after), rep.documents, rep.rows_examined, rep.rows_deleted, rep.rows_inserted, rep.seconds);
verifyEqual(testCase, after, before(~own), ...
    'every other row is kept, under the same rowid: nothing was rewritten');
verifyEqual(testCase, rep.rows_deleted, 0, 'the upkeep deleted nothing (the cascade took A_LEAF''s rows)');
verifyEqual(testCase, rep.rows_inserted, 0, 'the upkeep inserted nothing');
verifyEqual(testCase, rep.documents_changed, 0);
verifyTrue(testCase, db.verifySessionMembership('Quiet', true).same);
end

function docs = rigDocs(n)
% a rig RIG that participates in (RO:0000056) N epochs EP_r<i> of S1 (each
% isPartOf S1), three assertions about it (A_RIG1, A_RIG2, and A_LEAF, which
% nothing names), and a manipulation MAN naming it, timed on EP1 (T_e)
ent = {'base'};
rel = {'relation', 'base'};
docs = {
    flat('RIG', 'entity', ent, {}, 'type', term('COB:0001300', 'device'))
    flat('A_RIG1', 'assertion', {'statement', 'base'}, {'entity_id', 'RIG'})
    flat('A_RIG2', 'assertion', {'statement', 'base'}, {'entity_id', 'RIG'})
    flat('A_LEAF', 'assertion', {'statement', 'base'}, {'entity_id', 'RIG'})
    flat('MAN', 'manipulation', {'interaction', 'statement', 'base'}, ...
        {'entity_id', 'RIG', 'time_reference_id', 'T_e'})
    };
docs = reshape(docs, 1, []);
for i = 1:n
    ep = sprintf('EP_r%d', i);
    docs = [docs, { ...
        flat(ep, 'entity', ent, {}, 'type', term('EMPTY:0000383', 'recording epoch')), ...
        flat(sprintf('R_ep_r%d', i), 'directed_relation', rel, {'child_id', ep, 'parent_id', 'S1'}, ...
            'relation', term('schema:isPartOf', 'isPartOf')), ...
        flat(sprintf('RIG_pin_%d', i), 'directed_relation', rel, {'child_id', 'RIG', 'parent_id', ep}, ...
            'relation', term('RO:0000056', 'participates in'))}]; %#ok<AGROW>
end
end

function k = indexRowKeys(db, withRowid)
% every row of the three index tables, sorted: 'u|doc|unit|via',
% 's|doc|session|via', 'd|doc|dep', each ending '|<rowid>' when WITHROWID
if nargin < 2
    withRowid = false;
end
rid = '';
if withRowid
    rid = ' || ''|'' || rowid';
end
r = mksqlite(db.testHookDbId(), [ ...
    'SELECT ''u|'' || document_id || ''|'' || unit_id || ''|'' || via' rid ' AS k FROM unit_membership ' ...
    'UNION ALL SELECT ''s|'' || document_id || ''|'' || session_id || ''|'' || via' rid ' AS k ' ...
    'FROM session_membership ' ...
    'UNION ALL SELECT ''d|'' || document_id || ''|'' || dep' rid ' AS k FROM session_membership_deps']);
if isempty(r)
    k = {};
    return;
end
k = sort(reshape(arrayfun(@(x) char(x.k), r, 'UniformOutput', false), 1, []));
end

function docs = unitDocs()
% the units beside graph(): the study ST that S1 is part of (R_st), the
% subject SU ST names by has participant (SU_hp) and an assertion about it
% (A_SU), a statement O_st framed by ST (through T_st) naming SU, an entity
% PE participating in the epoch EP1 (PE_pin), and O_s1, framed by S1, naming M
ent = {'base'};
obs = {'interaction', 'statement', 'base'};
rel = {'relation', 'base'};
docs = {
    flat('ST', 'entity', ent, {}, 'type', term('NCIT:C63536', 'Study'))
    flat('R_st', 'directed_relation', rel, {'child_id', 'S1', 'parent_id', 'ST'}, ...
        'relation', term('schema:isPartOf', 'isPartOf'))
    flat('SU', 'entity', ent, {}, 'type', term('COB:0000022', 'organism'))
    flat('SU_hp', 'directed_relation', rel, {'child_id', 'ST', 'parent_id', 'SU'}, ...
        'relation', term('RO:0000057', 'has participant'))
    flat('A_SU', 'assertion', {'statement', 'base'}, {'entity_id', 'SU'})
    flat('T_st', 'time_reference', {'base'}, {'frame_id', 'ST'})
    flat('O_st', 'observation', obs, {'entity_id', 'SU', 'time_reference_id', 'T_st'})
    flat('PE', 'entity', ent, {}, 'type', term('COB:0001300', 'device'))
    flat('PE_pin', 'directed_relation', rel, {'child_id', 'PE', 'parent_id', 'EP1'}, ...
        'relation', term('RO:0000056', 'participates in'))
    flat('O_s1', 'observation', obs, {'entity_id', 'M', 'frame_id', 'S1'})
    };
docs = reshape(docs, 1, []);
end

function k = unitKeys(rows)
k = sort(arrayfun(@(r) sprintf('%s|%s|%s', r.document_id, r.unit_id, r.via), ...
    reshape(rows, 1, []), 'UniformOutput', false));
end

function runRandomSequence(testCase, docs, seeds, nSteps, how)
% HOW: 'incremental' (the rebuild threshold lifted: every step is updated
% incrementally) or 'either' (each step on a random side of the threshold:
% rebuilt, or updated incrementally)
ids = cellfun(@(d) did2.document.idOf(d), docs, 'UniformOutput', false);
for seed = seeds
    rng(seed, 'twister');
    file = [tempname() '.sqlite'];
    db = did2.database.sqlitedb(file);
    cleanup = onCleanup(@() closeAndDelete(db, file));
    if strcmp(how, 'incremental')
        db.testHookSetRebuildThreshold(Inf, Inf);
    end
    stored = false(1, numel(docs));
    nAdds = 0;
    nRemoves = 0;
    for step = 1:nSteps
        if strcmp(how, 'either')
            if rand() < 0.5
                db.testHookSetRebuildThreshold(0, 0);       % this step rebuilds
            else
                db.testHookSetRebuildThreshold(Inf, Inf);   % this step updates
            end
        end
        r = rand();
        if r < 0.25 && any(~stored)
            free = find(~stored);
            free = free(randperm(numel(free), min(numel(free), randi(4))));
            db.add(docs(free), 'Validate', false);
            stored(free) = true;
            nAdds = nAdds + numel(free);
            what = sprintf('add %s', strjoin(ids(free), ','));
        elseif r < 0.55 && any(stored)
            % a batch remove of 1 to 4 documents
            on = find(stored);
            k = on(randperm(numel(on), min(numel(on), randi(4))));
            db.remove(ids(k));
            stored(k) = false;
            nRemoves = nRemoves + numel(k);
            what = sprintf('remove %s', strjoin(ids(k), ','));
        else
            k = randi(numel(docs));
            if stored(k)
                db.remove(ids{k});
                nRemoves = nRemoves + 1;
                what = sprintf('remove %s', ids{k});
            else
                db.add(docs(k), 'Validate', false);
                nAdds = nAdds + 1;
                what = sprintf('add %s', ids{k});
            end
            stored(k) = ~stored(k);
        end
        v = db.verifySessionMembership('Quiet', true);
        verifyEqual(testCase, v.documents, sum(stored), sprintf('seed %d step %d (%s)', seed, step, what));
        verifyTrue(testCase, v.same, sprintf(['seed %d step %d (%s): rows missing {%s} extra {%s}; ' ...
            'deps missing {%s} extra {%s}'], seed, step, what, strjoin(v.rows_missing, ' '), ...
            strjoin(v.rows_extra, ' '), strjoin(v.deps_missing, ' '), strjoin(v.deps_extra, ' ')));
        if ~v.same
            return;
        end
    end
    db.add(docs(~stored), 'Validate', false);
    v = db.verifySessionMembership('Quiet', true);
    verifyTrue(testCase, v.same, sprintf('seed %d: after adding the rest', seed));
    u = db.testHookMembershipUpkeep();
    fprintf(['runRandomSequence (%s) seed %d: %d steps (%d documents added, %d removed) on %d documents; ' ...
        'every step equal to a full rebuild (%d rows, %d deps at the end); %d incremental updates ' ...
        'derived %d documents again, region widened %d times, %d full rebuild(s)\n'], how, seed, nSteps, ...
        nAdds, nRemoves, numel(docs), v.rows_stored, v.deps_stored, u.incremental, u.derived, ...
        u.widened, u.full);
    verifyGreaterThan(testCase, u.incremental, 0);
    if strcmp(how, 'incremental')
        verifyEqual(testCase, u.full, 1, 'the only full rebuild is the one that created the index');
    else
        verifyGreaterThan(testCase, u.full, 1, 'some steps crossed the threshold');
    end
    clear cleanup
end
end

function closeAndDelete(db, file)
try
    db.close();
catch
end
if isfile(file)
    delete(file);
end
end

% ---- the graph ----

function docs = blocks(n)
% N copies of the graph and its supporting documents (the v1 document left
% out), every id and edge target suffixed _b<i>
base = [graph(), supportingDocs()];
base = base(~cellfun(@(d) strcmp(did2.document.idOf(d), 'aaaa1111bbbb2222_sessionstated_v1'), base));
docs = {};
for i = 1:n
    sfx = sprintf('_b%d', i);
    for k = 1:numel(base)
        s = base{k}.toStruct();
        s.id = [s.id sfx];
        for e = 1:numel(s.depends_on)
            s.depends_on(e).document_id = [s.depends_on(e).document_id sfx];
        end
        docs{end+1} = did2.document(s); %#ok<AGROW>
    end
end
end

function docs = graph()
% S1, S2: sessions, each with a time on one clock (seconds from the
%   dataset DS): S1 0-100, S2 200-300
% EP1: an epoch, included_in S1 (R_ep)
% M: an organism named by O1 (time T_e, framed on EP1) and O2 (framed on S2)
% C: a culture named by O3 (framed on S2), part_of M (R_part)
% P: a device no interaction names
% A1: an assertion about M (part_of passes assertions to C)
% R_timed: M located_in C, 50-60 on the sessions' clock -> S1 only
% R_fb: M located_in C, on EP1's clock -> every session of its ends
% R_e: M located_in C during EP1 -> EP1's session
% B: a sampled_body owned by O2
% O4: an interaction framed on the dataset (T_d)
% V: a did_v1 document, base.session_id S1
ent = {'base'};
obs = {'interaction', 'statement', 'base'};
rel = {'relation', 'base'};
tim = {'base'};
docs = {
    flat('S1', 'entity', ent, {'time_reference_id', 'T_S1'}, 'type', term('NCIT:C67447', 'session'))
    flat('S2', 'entity', ent, {'time_reference_id', 'T_S2'}, 'type', term('NCIT:C67447', 'session'))
    flat('DS', 'entity', ent, {}, 'type', term('NCIT:C47824', 'Data Set'))
    flat('EP1', 'entity', ent, {}, 'type', term('EMPTY:0000383', 'recording epoch'))
    flat('R_ep', 'directed_relation', rel, {'child_id', 'EP1', 'parent_id', 'S1'}, ...
        'relation', term('schema:isPartOf', 'isPartOf'))
    flat('T_S1', 'time_reference', tim, {'origin_id', 'DS', 'frame_id', 'S1'}, ...
        'value', reading(0, 100))
    flat('T_S2', 'time_reference', tim, {'origin_id', 'DS', 'frame_id', 'S2'}, ...
        'value', reading(200, 300))
    flat('T_e', 'time_reference', tim, {'frame_id', 'EP1'})
    flat('T_d', 'time_reference', tim, {'frame_id', 'DS'})
    flat('M', 'entity', ent, {}, 'type', term('COB:0000022', 'organism'))
    flat('O1', 'observation', obs, {'entity_id', 'M', 'time_reference_id', 'T_e'})
    flat('O2', 'observation', obs, {'entity_id', 'M', 'frame_id', 'S2'})
    flat('P', 'entity', ent, {}, 'type', term('COB:0001300', 'device'))
    flat('C', 'entity', ent, {}, 'type', term('OBI:0001876', 'cell culture'))
    flat('O3', 'observation', obs, {'entity_id', 'C', 'frame_id', 'S2'})
    flat('R_part', 'directed_relation', rel, {'child_id', 'C', 'parent_id', 'M'}, ...
        'relation', term('BFO:0000050', 'part of'))
    flat('A1', 'assertion', {'statement', 'base'}, {'entity_id', 'M'})
    flat('T_r', 'time_reference', tim, {'origin_id', 'DS'}, 'value', reading(50, 60))
    flat('R_timed', 'directed_relation', rel, {'child_id', 'M', 'parent_id', 'C', ...
        'time_reference_id', 'T_r'}, 'relation', term('RO:0001025', 'located in'))
    flat('T_x', 'time_reference', tim, {'origin_id', 'EP1'}, 'value', struct('start', struct('seconds', 1)))
    flat('R_fb', 'directed_relation', rel, {'child_id', 'M', 'parent_id', 'C', ...
        'time_reference_id', 'T_x'}, 'relation', term('RO:0001025', 'located in'))
    flat('R_e', 'directed_relation', rel, {'child_id', 'M', 'parent_id', 'C', 'epoch_id', 'EP1'}, ...
        'relation', term('RO:0001025', 'located in'))
    flat('B', 'sampled_body', {'data_body', 'data', 'base'}, {'owner_id', 'O2'})
    flat('O4', 'observation', obs, {'entity_id', 'M', 'time_reference_id', 'T_d'})
    did2.document(makeV1Body('aaaa1111bbbb2222_sessionstated_v1', 'S1'))
    };
docs = reshape(docs, 1, []);
end

function docs = supportingDocs()
% MT: a method named by O6 (S1) by method_id; PL: a pipeline (a software
%   entity) named by O7 (S2) by method_id
% CS: a coordinate_system named by O7 (S2) and A2 (an assertion about C, so
%   S1 and S2 once O6 names C in S1)
% VAL: a standalone value (mass) named by O6 (S1) and R_v (scoped to EP1,
%   so S1); B2 a sampled_body owned by VAL, naming MT2 by method_id
% O8: an interaction naming C in S2 and the position value POS by value_id;
%   POS names the coordinate_system CS2; B3, a sampled_body owned by O8,
%   names the method MT3
% MG: a migration
obs = {'interaction', 'statement', 'base'};
docs = {
    flat('MT', 'method', {'base'}, {})
    flat('O6', 'observation', obs, {'entity_id', 'C', 'frame_id', 'S1', 'method_id', 'MT', ...
        'value_id', 'VAL'})
    flat('PL', 'entity', {'base'}, {}, 'type', term('IAO:0000010', 'software'))
    flat('O7', 'observation', obs, {'entity_id', 'M', 'frame_id', 'S2', 'method_id', 'PL', ...
        'coordinate_system_id', 'CS'})
    flat('CS', 'coordinate_system', {'base'}, {})
    flat('A2', 'assertion', {'statement', 'base'}, {'entity_id', 'C', 'coordinate_system_id', 'CS'})
    flat('VAL', 'mass', {'value', 'data', 'base'}, {})
    flat('R_v', 'directed_relation', {'relation', 'base'}, {'child_id', 'C', 'parent_id', 'M', ...
        'epoch_id', 'EP1', 'value_id', 'VAL'}, 'relation', term('RO:0001025', 'located in'))
    flat('B2', 'sampled_body', {'data_body', 'data', 'base'}, {'owner_id', 'VAL', 'method_id', 'MT2'})
    flat('MG', 'migration', {'base'}, {})
    flat('MT2', 'method', {'base'}, {})
    flat('O8', 'observation', obs, {'entity_id', 'C', 'frame_id', 'S2', 'value_id', 'POS'})
    flat('POS', 'position', {'value', 'data', 'base'}, {'coordinate_system_id', 'CS2'})
    flat('CS2', 'coordinate_system', {'base'}, {})
    flat('B3', 'sampled_body', {'data_body', 'data', 'base'}, {'owner_id', 'O8', 'method_id', 'MT3'})
    flat('MT3', 'method', {'base'}, {})
    };
docs = reshape(docs, 1, []);
end

function rows = expectedRows()
% {document, session, via}: what [session membership is stated, not stored]
% and [a relation's sessions] give the graph
r = {
    'S1',      'S1', 'session'
    'S2',      'S2', 'session'
    'EP1',     'S1', 'included_in'
    'R_ep',    'S1', 'relation_untimed'
    'T_S1',    'S1', 'frame'
    'T_S2',    'S2', 'frame'
    'T_e',     'S1', 'frame'
    'M',       'S1', 'interaction'
    'M',       'S2', 'interaction'
    'O1',      'S1', 'time_reference'
    'O2',      'S2', 'frame'
    'C',       'S2', 'interaction'
    'O3',      'S2', 'frame'
    'R_part',  'S1', 'relation_untimed'
    'R_part',  'S2', 'relation_untimed'
    'A1',      'S1', 'entity'
    'A1',      'S2', 'entity'
    'A1',      'S2', 'passes'
    'R_timed', 'S1', 'relation_time'
    'R_fb',    'S1', 'relation_time_fallback'
    'R_fb',    'S2', 'relation_time_fallback'
    'R_e',     'S1', 'relation_epoch'
    'B',       'S2', 'owner'
    'aaaa1111bbbb2222_sessionstated_v1', 'S1', 'base.session_id'
    };
rows = struct('session_id', r(:, 2), 'document_id', r(:, 1), 'via', r(:, 3));
end

function x = rowSorted(x)
% a cellstr as a sorted row, whatever its orientation
x = reshape(sort(x), 1, []);
end

function k = rowKeys(rows)
k = sort(arrayfun(@(r) sprintf('%s|%s|%s', r.document_id, r.session_id, r.via), ...
    reshape(rows, 1, []), 'UniformOutput', false));
end

function d = rowKeysDocs(rows)
d = arrayfun(@(r) r.document_id, reshape(rows, 1, []), 'UniformOutput', false);
end

function doc = flat(id, className, superclasses, edges, varargin)
% a flat V_eta body: the envelope, `id`, the creation time, and the fields
% given as name-value pairs
b = struct();
b.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', superclasses));
if isempty(edges)
    b.depends_on = struct('name', {}, 'document_id', {});
else
    b.depends_on = struct('name', edges(1:2:end), 'document_id', edges(2:2:end));
end
b.id = id;
b.creation_timestamp = '2024-06-01T12:00:00.000Z';
for k = 1:2:numel(varargin)
    b.(varargin{k}) = varargin{k + 1};
end
doc = did2.document(b);
end

function t = term(node, name)
t = struct('node', node, 'name', name);
end

function v = reading(s, e)
v = struct('start', struct('seconds', s), 'end', struct('seconds', e));
end

function txt = bindingRegistry()
% each row's `passes` and its `places_child_in_parent_sessions` ([session
% placement is its own column], [relations place by link and by
% containment], Jess Haley, 2026-12-11)
rows = {
    'BFO:0000050', 'part of', 'assertions', true
    'RO:0001025', 'located in', 'context', true
    'RO:0002350', 'member of', 'distributive', false
    'schema:isPartOf', 'isPartOf', 'nothing', false
    };
rb = struct('relation', cellfun(@(n, m) struct('node', n, 'name', m), rows(:, 1), rows(:, 2), ...
    'UniformOutput', false), 'class', 'directed_relation', 'passes', rows(:, 3), ...
    'places_child_in_parent_sessions', rows(:, 4));
% did-schema's closed list of session-less kinds ([dataset-level documents
% have no session membership], Jess Haley, 2026-12-10)
t = @(node, name) struct('entity_type', struct('node', node, 'name', name));
sl = {t('NCIT:C47824', 'Data Set'), t('NCIT:C25190', 'Person'), ...
    t('OBI:0000245', 'organization'), t('NCIT:C16644', 'Grant'), ...
    t('IAO:0000311', 'publication'), t('IAO:0000010', 'software'), ...
    struct('class_name', 'method')};
txt = jsonencode(struct('relation_bindings', {reshape(rb, 1, [])}, ...
    'session_less_kinds', {sl}), 'PrettyPrint', true);
end

function b = makeV1Body(id, sid)
% a did_v1 body as testSqliteDb's makeV1Body writes it (nested, base.id)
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

function renameDatestamp(file)
txt = fileread(file);
if contains(txt, '"name": "creation_timestamp"') && ~contains(txt, '"name": "datestamp"')
    return;   % the fixture already names it creation_timestamp
end
if numel(strfind(txt, '"name": "datestamp"')) ~= 1
    error('testSqliteDbSessionMembershipStated:anchor', '%s: expected one "name": "datestamp".', file);
end
writeText(file, strrep(txt, '"name": "datestamp"', '"name": "creation_timestamp"'));
end

function removeSessionId(file)
% drop base's `session_id` field object (the fixture writes it between two
% other field objects)
txt = fileread(file);
out = regexprep(txt, '\{\s*"name": "session_id".*?\},\s*(?=\{)', '', 'once');
if contains(out, '"session_id"') || strcmp(out, txt)
    error('testSqliteDbSessionMembershipStated:anchor', '%s: could not remove the session_id field.', file);
end
s = jsondecode(out);
if any(strcmp(arrayfun(@(f) char(f.name), s.fields, 'UniformOutput', false), 'session_id'))
    error('testSqliteDbSessionMembershipStated:anchor', '%s: session_id is still declared.', file);
end
writeText(file, out);
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('testSqliteDbSessionMembershipStated:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
