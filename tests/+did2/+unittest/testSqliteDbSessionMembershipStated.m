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
%   name it, not from its relations"); [session membership is its own table].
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
verifyTrue(testCase, c.isFlat());
verifyFalse(testCase, c.sessionIdIsEdge());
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
verifyEqual(testCase, db.sessionsOf('C'), {});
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

function testAStaleIndexIsRebuiltAfterReopen(testCase)
% an add marks the index stale in meta, in its own transaction; a database
% closed before anything read the index rebuilds it at the first read
db = testCase.TestData.db;
db.add(graph(), 'Validate', false);
db.close();
db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
verifyEqual(testCase, rowKeys(db.sessionMembership()), rowKeys(expectedRows()));
end

function testOpeningUnderASessionIdSchemaRebuildsFromSessionId(testCase)
% the mode the index was built in is kept; opened under a schema whose base
% declares `session_id`, the index is rebuilt from documents.session_id
% (here only the carried v1 document has one)
db = testCase.TestData.db;
g = graph();
db.add(g, 'Validate', false);
db.sessionMembership();
db.close();
did2.schema.cache.setSchemaPath(testCase.TestData.fixtureDir);
db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
verifyEqual(testCase, db.sessionMembershipMode(), 'session_id');
rows = db.sessionMembership();
verifyNumElements(testCase, rows, 1);
verifyEqual(testCase, rows(1).document_id, 'aaaa1111bbbb2222_sessionstated_v1');
verifyEqual(testCase, rows(1).via, 'session_id');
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
end

% ---- the graph ----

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
rows = {
    'BFO:0000050', 'part of', 'assertions'
    'RO:0001025', 'located in', 'context'
    'RO:0002350', 'member of', 'distributive'
    'schema:isPartOf', 'isPartOf', 'nothing'
    };
rb = struct('relation', cellfun(@(n, m) struct('node', n, 'name', m), rows(:, 1), rows(:, 2), ...
    'UniformOutput', false), 'class', 'directed_relation', 'passes', rows(:, 3));
txt = jsonencode(struct('relation_bindings', {reshape(rb, 1, [])}), 'PrettyPrint', true);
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
