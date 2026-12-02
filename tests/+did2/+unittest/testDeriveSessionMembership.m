function tests = testDeriveSessionMembership
% testDeriveSessionMembership - did2.database.deriveSessionMembership on its
%   own (no database): the cases the sqlitedb tests
%   (testSqliteDbSessionMembershipStated) do not reach. Readings that are
%   instants (dates with `Z`), a distributive assertion through `member_of`,
%   a non-distributive one that is not passed, and an empty input, which must
%   still report its denominator.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-11-30 [session membership is stated, not stored]; 2026-12-01
%   [a relation's sessions]; did-schema #414.

tests = functiontests(localfunctions);
end

function testAnEmptyInputReportsItsDenominator(testCase)
none = fact('x', {}, {});
none = none([]);
[rows, report] = did2.database.deriveSessionMembership(none, []);
verifyEqual(testCase, report.documents, 0);
verifyEqual(testCase, report.rows, 0);
verifyEmpty(testCase, rows.via);
end

function testATimedRelationOnInstantsTakesTheOverlappingSession(testCase)
[rows, report] = did2.database.deriveSessionMembership(instantGraph(), passes());
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'R|S2|relation_time')));
verifyFalse(testCase, any(strcmp(got, 'R|S1|relation_time')), ...
    'the relation''s time is on day 2, inside S2 only');
verifyEqual(testCase, report.relation_fallbacks, 0);
end

function testADistributiveAssertionReachesTheMembers(testCase)
rows = did2.database.deriveSessionMembership(instantGraph(), passes());
got = keysOf(rows);
verifyTrue(testCase, any(strcmp(got, 'A|S1|passes')));
verifyTrue(testCase, any(strcmp(got, 'A|S2|passes')));
verifyFalse(testCase, any(startsWith(got, 'A0|')), ...
    'an assertion not marked distributive is not passed along member_of');
end

function testTheReportCountsEveryDocumentOnce(testCase)
docs = instantGraph();
[~, report] = did2.database.deriveSessionMembership(docs, passes());
k = fieldnames(report.by_kind);
total = 0;
for i = 1:numel(k)
    total = total + report.by_kind.(k{i});
end
verifyEqual(testCase, report.documents, numel(docs));
verifyEqual(testCase, total, numel(docs));
w = fieldnames(report.without_membership);
without = 0;
for i = 1:numel(w)
    without = without + report.without_membership.(w{i});
end
verifyEqual(testCase, report.with_membership + without, numel(docs));
verifyEqual(testCase, report.passes_rows, 1);
end

% ---- helpers ----

function docs = instantGraph()
% S1 (day 1, 10-11 UTC) and S2 (day 2, 10-11 UTC); M named in both; R a
% timed relation on day 2; G a group with member M; A a distributive
% assertion about G, A0 a non-distributive one
s1 = fact('S1', {'entity', 'base'}, {'time_reference_id', 'T1'}, 'type', term('NCIT:C67447'));
s2 = fact('S2', {'entity', 'base'}, {'time_reference_id', 'T2'}, 'type', term('NCIT:C67447'));
t1 = fact('T1', {'time_reference', 'base'}, {'frame_id', 'S1'}, ...
    'timeValue', dates('2024-01-01T10:00:00Z', '2024-01-01T11:00:00Z'));
t2 = fact('T2', {'time_reference', 'base'}, {'frame_id', 'S2'}, ...
    'timeValue', dates('2024-01-02T10:00:00Z', '2024-01-02T11:00:00Z'));
m = fact('M', {'entity', 'base'}, {}, 'type', term('COB:0000022'));
o1 = fact('O1', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'M', 'time_reference_id', 'T1'});
o2 = fact('O2', {'observation', 'interaction', 'statement', 'base'}, {'entity_id', 'M', 'time_reference_id', 'T2'});
tr = fact('TR', {'time_reference', 'base'}, {}, ...
    'timeValue', dates('2024-01-02T10:30:00Z', '2024-01-02T10:40:00Z'));
r = fact('R', {'directed_relation', 'relation', 'base'}, ...
    {'child_id', 'M', 'parent_id', 'M', 'time_reference_id', 'TR'}, 'relation', term('RO:0001025'));
g = fact('G', {'entity', 'base'}, {}, 'type', term('NCIT:C43359'));
rm = fact('Rm', {'directed_relation', 'relation', 'base'}, {'child_id', 'M', 'parent_id', 'G'}, ...
    'relation', term('RO:0002350'));
a = fact('A', {'assertion', 'statement', 'base'}, {'entity_id', 'G'}, 'distributive', true);
a0 = fact('A0', {'assertion', 'statement', 'base'}, {'entity_id', 'G'});
docs = [s1, s2, t1, t2, m, o1, o2, tr, r, g, rm, a, a0];
end

function p = passes()
p = containers.Map({'RO:0002350'}, {'distributive'});
end

function f = fact(id, chain, edges, varargin)
f = struct('id', id, 'chain', {chain}, 'edges', struct('name', {}, 'target', {}), ...
    'v1', false, 'v1Session', '', 'type', [], 'relation', [], 'distributive', false, ...
    'timeValue', []);
if ~isempty(edges)
    f.edges = struct('name', edges(1:2:end), 'target', edges(2:2:end));
end
for k = 1:2:numel(varargin)
    f.(varargin{k}) = varargin{k + 1};
end
end

function t = term(node)
t = struct('node', node, 'name', '');
end

function v = dates(a, b)
v = struct('start', struct('datetime', a), 'end', struct('datetime', b));
end

function k = keysOf(rows)
k = cellfun(@(d, s, v) sprintf('%s|%s|%s', d, s, v), rows.document_id, rows.session_id, ...
    rows.via, 'UniformOutput', false);
end
