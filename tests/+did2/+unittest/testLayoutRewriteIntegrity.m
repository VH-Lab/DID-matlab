function tests = testLayoutRewriteIntegrity
%TESTLAYOUTREWRITEINTEGRITY did2.unittest.helpers.layoutRewriteIntegrity, the
%   corpus report of did-schema #414's acceptance item "Integrity check of
%   the rewrite" (under Decided by Jess Haley, 2026-11-30 [flat document
%   layout is the target], did-schema docs/plans/
%   did_v2_go_forward_class_audit.md), on documents built here.
%
%   Five documents: a session entity, a subject entity, a time framed by the
%   subject, a time framed by an id that is in no document (the one edge
%   that must not resolve), and a carried did_v1 document. On a nested
%   loaded schema (did-schema main) the rewrite is measured: ids, classes and
%   edges unchanged, the same count per class, each document back from the
%   flat layout unchanged. On a flat loaded schema (the switch) the rewrite
%   and the round trip read NOT MEASURED, never zero. Either way the
%   denominators come first and the dangling edge is the one unresolved.
%
%   UNVERIFIED when written: no MATLAB where it was written; CI is its first
%   run.
%
%   Run with:  results = runtests('did2.unittest.testLayoutRewriteIntegrity');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping the layout rewrite integrity tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function testDenominatorsComeFirst(testCase)
r = did2.unittest.helpers.layoutRewriteIntegrity(docs());
f = fieldnames(r);
verifyEqual(testCase, f(1:5)', {'documents_inspected', 'unreadable', 'carried_v1', ...
    'v2_documents', 'layout'});
verifyEqual(testCase, r.documents_inspected, 5);
verifyEqual(testCase, r.unreadable, 0);
verifyEqual(testCase, r.carried_v1, 1);
verifyEqual(testCase, r.v2_documents, 4);
end

function testTheDanglingEdgeIsTheOneUnresolved(testCase)
r = did2.unittest.helpers.layoutRewriteIntegrity(docs());
verifyEqual(testCase, r.edges.after.documents, 4);
verifyEqual(testCase, r.edges.after.unresolved, 1, 'the time framed by nothing');
verifyGreaterThan(testCase, r.edges.after.resolved, 0, 'no edge was read: nothing measured');
verifyEqual(testCase, r.edges.after.sample{1}.id, 'tr_dangling');
if strcmp(r.layout, 'nested')
    verifyEqual(testCase, r.edges.before.unresolved, 1);
    verifyEqual(testCase, r.edges.before.edges, r.edges.after.edges, ...
        'the rewrite changed the number of edges');
end
end

function testOnANestedSchemaTheRewriteKeepsIdsEdgesAndClasses(testCase)
c = did2.schema.cache.shared();
assumeFalse(testCase, c.isFlat(), ...
    'the loaded schema is flat: there is no nested layout to rewrite (the next test)');
r = did2.unittest.helpers.layoutRewriteIntegrity(docs());
verifyEqual(testCase, r.layout, 'nested');
verifyEqual(testCase, r.rewrite.rewritten, 4);
verifyEqual(testCase, r.rewrite.flatten_failed, 0);
verifyEqual(testCase, r.rewrite.id_changed, 0);
verifyEqual(testCase, r.rewrite.class_changed, 0);
verifyEqual(testCase, r.rewrite.edges_changed, 0);
verifyTrue(testCase, r.class_counts.match);
verifyEqual(testCase, r.round_trip.compared, 4);
verifyEqual(testCase, r.round_trip.equal, 4, sampleText(r.round_trip));
end

function testOnANestedSchemaAChangedRoundTripIsReported(testCase)
% CONTROL: a field no class of the chain declares cannot go back, and the
% round trip says so (report-only: it does not throw)
c = did2.schema.cache.shared();
assumeFalse(testCase, c.isFlat(), 'the loaded schema is flat');
d = docs();
s = d{2};
s.entity.not_declared_anywhere = 'x';
d{2} = s;
r = did2.unittest.helpers.layoutRewriteIntegrity(d);
verifyEqual(testCase, r.round_trip.differ, 1);
verifyEqual(testCase, r.round_trip.sample{1}.id, 'ent_subject');
end

function testOnAFlatSchemaTheRewriteIsNotMeasured(testCase)
c = did2.schema.cache.shared();
assumeTrue(testCase, c.isFlat(), 'the loaded schema is nested (the test before)');
r = did2.unittest.helpers.layoutRewriteIntegrity(docs());
verifyEqual(testCase, r.layout, 'flat');
verifyTrue(testCase, isfield(r.rewrite, 'not_measured'));
verifyTrue(testCase, isfield(r.round_trip, 'not_measured'));
verifyTrue(testCase, isfield(r.class_counts, 'match_not_measured'));
verifyFalse(testCase, isfield(r.edges, 'before'));
end

% ---- the documents ----

function d = docs()
c = did2.schema.cache.shared();
ts = '2024-06-01T12:00:00.000Z';
common = {'SessionId', 'ent_session', 'CreationTimestamp', ts, 'Validate', false};
sess = did2.build.document('entity', struct('type', did2.build.term('', 'session'), ...
    'local_identifier', 'session 1'), 'Id', 'ent_session', common{:});
subj = did2.build.document('entity', struct('type', did2.build.term('', 'organism'), ...
    'local_identifier', 'mouse 7'), 'Id', 'ent_subject', common{:});
t1 = did2.build.timeReference('Frame', 'ent_subject', 'StartSeconds', 1, 'EndSeconds', 2, ...
    'OriginRelation', did2.convert.originRelation('within', c), 'Id', 'tr_subject', common{:});
t2 = did2.build.timeReference('Frame', 'nothing_has_this_id', 'StartSeconds', 1, ...
    'EndSeconds', 2, 'OriginRelation', did2.convert.originRelation('within', c), ...
    'Id', 'tr_dangling', common{:});
v1 = struct();
v1.document_class = struct('class_name', 'demo_v1', 'schema_version', 'did_v1');
v1.depends_on = struct('name', 'subject_id', 'value', 'ent_subject');
v1.base = struct('id', 'v1_doc', 'session_id', 'ent_session', 'datestamp', ts);
d = {asStruct(sess), asStruct(subj), asStruct(t1), asStruct(t2), v1};
end

function s = asStruct(x)
if isa(x, 'did2.document')
    s = x.toStruct();
else
    s = x;
end
end

function t = sampleText(block)
t = '';
for k = 1:numel(block.sample)
    t = [t sprintf('%s (%s): %s; ', block.sample{k}.id, block.sample{k}.class_name, ...
        block.sample{k}.why)]; %#ok<AGROW>
end
end
