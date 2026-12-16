function tests = testQueryMemberOfSession
% testQueryMemberOfSession - the `member_of_session` query term, in memory
%   and as compiled SQL (no database: these tests do not need mksqlite).
%
%   Proposed (not decided); did-schema #414, flat-layout plan step 6. The
%   term matches the documents a database's session index records as stated
%   members of a session (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Jess Haley: [session membership is stated, not stored], [a relation's
%   sessions], [session membership is its own table]). The database tests
%   are in testSqliteDbSessionMembership (today's schema) and
%   testSqliteDbSessionMembershipStated (the stated index).

tests = functiontests(localfunctions);
end

% ---- the query value ----

function testTheTermTakesASessionIdOrAList(testCase)
q1 = did2.query('', 'member_of_session', 'S1');
verifyEqual(testCase, q1.searchstructure.operation, 'member_of_session');
q2 = did2.query('', 'member_of_session', {'S1', 'S2'});
verifyEqual(testCase, did2.query.sessionIdList(q2.searchstructure.param1), {'S1', 'S2'});
q3 = did2.query('', '~member_of_session', ["S1", "S2"]);
verifyEqual(testCase, did2.query.sessionIdList(q3.searchstructure.param1), {'S1', 'S2'});
verifyError(testCase, @() did2.query('', 'member_of_session', 5), 'did2:query:badMembership');
verifyError(testCase, @() did2.query('', 'member_of_session', {'S1', 5}), 'did2:query:badMembership');
end

function testHasMembershipSeesTheTermInsideOr(testCase)
plain = did2.query('base.name', 'exact_string', 'a');
verifyFalse(testCase, plain.hasMembership());
m = did2.query('', 'member_of_session', 'S1');
verifyTrue(testCase, m.hasMembership());
verifyTrue(testCase, or(plain, m).hasMembership());
verifyTrue(testCase, and(plain, did2.query('', '~member_of_session', 'S1')).hasMembership());
end

function testOneDocumentAloneCannotAnswerIt(testCase)
% what a document belongs to is known only to a database's session index
q = did2.query('', 'member_of_session', 'S1');
verifyError(testCase, @() q.matches(flatDoc('X')), 'did2:query:membershipNeedsDatabase');
end

function testABoundTermAsksTheDatabaseByTheDocumentsId(testCase)
% bindMembership hands the evaluator the database's answer: here a stand-in
% index where F (flat, `id`) is in S1 and V (did_v1, `base.id`) in S2
index = containers.Map({'F', 'V'}, {{'S1'}, {'S2'}});
isMember = @(id, sids) isKey(index, id) && any(ismember(index(id), sids));
f = flatDoc('F');
v = v1Doc('V', 'S2');
x = flatDoc('X');
q = did2.query('', 'member_of_session', 'S1').bindMembership(isMember);
verifyTrue(testCase, q.matches(f));
verifyFalse(testCase, q.matches(v));
verifyFalse(testCase, q.matches(x));
both = did2.query('', 'member_of_session', {'S1', 'S2'}).bindMembership(isMember);
verifyTrue(testCase, both.matches(f));
verifyTrue(testCase, both.matches(v));
neg = did2.query('', '~member_of_session', 'S1').bindMembership(isMember);
verifyFalse(testCase, neg.matches(f));
verifyTrue(testCase, neg.matches(x));
inOr = or(did2.query('id', 'exact_string', 'X'), ...   % a flat document's id
    did2.query('', 'member_of_session', 'S2')).bindMembership(isMember);
verifyTrue(testCase, inOr.matches(x));
verifyTrue(testCase, inOr.matches(v));
verifyFalse(testCase, inOr.matches(f));
end

% ---- the compiled SQL ----

function testItCompilesToTheSessionIndex(testCase)
[sql, params, exact] = did2.database.compileQuery(did2.query('', 'member_of_session', 'S1'));
verifyEqual(testCase, sql, ['documents.id IN (SELECT sm.document_id FROM session_membership sm ' ...
    'WHERE sm.session_id IN (SELECT value FROM json_each(?)))']);
verifyEqual(testCase, params, {'["S1"]'});
verifyTrue(testCase, exact);
verifyFalse(testCase, contains(sql, 'documents.session_id'), ...
    'membership is never read from documents.session_id');
[~, params] = did2.database.compileQuery(did2.query('', 'member_of_session', {'S1', 'S2'}));
verifyEqual(testCase, params, {'["S1","S2"]'});
end

function testNegatedIsNotExists(testCase)
[sql, params, exact] = did2.database.compileQuery(did2.query('', '~member_of_session', 'S1'));
verifyEqual(testCase, sql, ['(NOT EXISTS (SELECT 1 FROM session_membership sm ' ...
    'WHERE sm.document_id = documents.id AND sm.session_id IN (SELECT value FROM json_each(?))))']);
verifyEqual(testCase, params, {'["S1"]'});
verifyTrue(testCase, exact);
end

function testItIsTestedNotWalkedWhenAnotherTermLeads(testCase)
% as base.session_id loses its index to a term SQLite can start from
% (sessionScopeFollows), the membership term becomes the correlated EXISTS
% with the same parameters
m = did2.query('', 'member_of_session', 'S1');
edge = did2.query('', 'depends_on', 'subject_id', 'abc');
[sql, params, exact] = did2.database.compileQuery(and(m, edge));
verifySubstring(testCase, sql, ['EXISTS (SELECT 1 FROM session_membership sm ' ...
    'WHERE sm.document_id = documents.id AND sm.session_id IN (SELECT value FROM json_each(?)))']);
verifyFalse(testCase, contains(sql, 'documents.id IN (SELECT sm.document_id'));
verifyEqual(testCase, params(1), {'["S1"]'});
verifyTrue(testCase, exact);
% with nothing that leads, it is the term SQLite starts from
[sql2, ~, exact2] = did2.database.compileQuery(and(m, did2.query('', 'isa', 'demoA')));
verifySubstring(testCase, sql2, 'documents.id IN (SELECT sm.document_id FROM session_membership sm');
verifyTrue(testCase, exact2);
end

function testBaseSessionIdReadsTheSessionIndex(testCase)
% the existing scoping query reads the session index's base.session_id rows
% (the documents.session_id column, which held the field or the edge, is
% dropped, [session membership is its own table]); the `session_id` edges,
% which only the configuration set (did-schema 8f79be1d) declared, are not
% read (UPDATED 2026-12-15, [configuration shape removed])
[sql, params] = did2.database.compileQuery(did2.query('base.session_id', 'exact_string', 'S1'));
verifyEqual(testCase, sql, 'documents.id IN (SELECT sm.document_id FROM session_membership sm WHERE sm.via = ''base.session_id'' AND (sm.session_id = ?))');
verifyEqual(testCase, params, {'S1'});
end

function testInsideASubQueryItIsLeftToTheRecheck(testCase)
sub = did2.query('', 'member_of_session', 'S1');
[sql, ~, exact] = did2.database.compileQuery(did2.query('items', 'hasanyelement', sub));
verifyFalse(testCase, contains(sql, 'session_membership'));
verifyFalse(testCase, exact);
% bound, the recheck reads an element as a member of nothing
q = did2.query('items', 'hasanyelement', sub);
verifyTrue(testCase, q.hasMembership());
d = flatDoc('F');
d.items = struct('name', {'x'});
verifyFalse(testCase, q.bindMembership(@(id, sids) true).matches(d));
end

% ---- helpers ----

function doc = flatDoc(id)
b = struct();
b.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}));
b.depends_on = struct('name', {}, 'document_id', {});
b.id = id;
doc = b;
end

function doc = v1Doc(id, sid)
b = struct();
b.document_class = struct('class_name', 'demoArray', 'class_version', 1, ...
    'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'), ...
    'schema_version', 'did_v1');
b.depends_on = struct('name', {}, 'value', {});
b.base = struct('id', id, 'session_id', sid, 'name', 'v1');
doc = b;
end
