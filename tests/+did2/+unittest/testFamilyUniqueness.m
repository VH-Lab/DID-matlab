function tests = testFamilyUniqueness
%TESTFAMILYUNIQUENESS #52 -- what makes two members of a numbered edge family
%   different, and the census that measures it.
%
%   STATUS: WRITTEN 2026-08-10, NEVER EXECUTED. This container has no MATLAB, so
%   nothing in this file has been run. The quick gate
%   (test-migrators-quick.yml) is the first thing that will have an opinion.
%
%   NEW FILE, deliberately. `testSilentLoss.m` and `testMigratorsJ.m` are owned
%   elsewhere and are not touched.
%
%   ------------------------------------------------------------------------
%   THE RULE
%   ------------------------------------------------------------------------
%   #52's TITLE ("role-name the `time_reference_#` statement edges") IS STALE.
%   The row in did-schema/schemas/V_eta_OPEN_WORK.md shrank it on 2026-08-08 to
%   ONE rule, and `V_eta_time_reference_model_plan.md` CHANGE 5 records why:
%
%       Within a `time_reference_#` family every member describes the SAME
%       instant or extent, and `value.clock` is UNIQUE across the family.
%
%   Role names were dropped because the cases that would have needed them do not
%   exist. Split-anchored intervals in particular have NO INSTANCE -- every
%   `markvalidinterval` call site passes ONE reference for both ends -- so there
%   are no `start_anchor`/`end_anchor` edges and this file does not test for
%   any. If an instance ever appears, that is a REPORT, not a licence to build
%   them.
%
%   ------------------------------------------------------------------------
%   WHY THE CHECK IS IN silentLoss AND NOWHERE ELSE
%   ------------------------------------------------------------------------
%   `value.clock` is a property of the REFERENCED document. Nothing on the
%   document carrying `time_reference_2` says how it differs from
%   `time_reference_1`. So:
%
%     did2.schema.cache      sees ONE document; cannot resolve a target. A
%                            per-document version would have to pass whenever it
%                            could not resolve -- an all-zero census that reads
%                            as a clean one, which this repository has already
%                            paid for twice.
%     did2.validate.references  walks edges but is handed IDS (its 'Database'
%                            mode has only ids). It can say an edge resolves,
%                            not what it resolves TO.
%     did2.validate.silentLoss  is handed the whole migrated batch.
%
%   It is therefore a BATCH property and is tested as one. THERE IS NO
%   PER-DOCUMENT FORM OF THIS RULE, and no strictMode switch: enforcing it would
%   mean quarantining from a validator that cannot see the evidence.
%
%   ------------------------------------------------------------------------
%   WHAT THE KEY IS COMPARED ON TODAY
%   ------------------------------------------------------------------------
%   `relative_reference.value.clock` is an `ontology_term` {node, name} and the
%   NDIC clocktype terms are UNMINTED (#67; NDIC.txt was removed from NDI-matlab
%   in 2c19bf24c). So every real key today falls back to the LABEL, and the
%   report counts label-keyed and CURIE-keyed members separately so the
%   transition is visible rather than assumed. testKeyPrefersTheCurieOverTheLabel
%   pins the behaviour that takes over when #67 lands.
%
%   Run with:  results = runtests('did2.unittest.testFamilyUniqueness');

%
%   DID-matlab #608: the tests that ran only on the old time shape (several
%   clocked times keyed by clock and referent) are removed; [an interaction
%   has one time], [a directed relation has one time] and [times are linked
%   from the time, not the epoch] leave no such family on the time model's
%   schema (did-schema tests/test_veta_time_reference_family_uniqueness.py;
%   did2.unittest.testSilentLoss). Test names above that no longer exist in
%   this file were among them.
tests = functiontests(localfunctions);
end

% ===================== the rule fires ==================================

function testTwoMembersOnDifferentClocksAreSilent(testCase)
% The LIVE case the rule exists to license: one epoch, several clocks, one
% extent each. NDI's epochtable is exactly this (a cell of clocks with a
% matching t0_t1 column each), so this must NOT be a violation.
[docs, ~] = epochWithClocks({'dev_local_time', 'utc'});
rep = did2.validate.silentLoss(docs);
verifyEqual(testCase, rep.family_uniqueness_violation_count, 0, ...
    'distinct clocks are what a multi-member family is FOR');
end

function testOneMemberCannotViolate(testCase)
% Every migrator in the tree writes only `time_reference_1` today. That must be
% silent, and the denominator must say the rule could not fire.
[docs, ~] = epochWithClocks({'dev_local_time'});
rep = did2.validate.silentLoss(docs);
verifyEqual(testCase, rep.family_uniqueness_violation_count, 0);
verifyEqual(testCase, rep.uniqueness_denominator.docs_multi_member, 0, ...
    'a one-member family is not a multi-member document');
end

% ===================== the denominators ================================

function testTheDenominatorsExistEvenOnAnEmptyBatch(testCase)
% Operating rule 5, at the boundary: an instrument reports its denominator
% first and UNCONDITIONALLY.
rep = did2.validate.silentLoss({});
verifyTrue(testCase, isfield(rep, 'uniqueness_denominator'));
verifyEqual(testCase, rep.uniqueness_denominator.members_examined, 0);
verifyEqual(testCase, rep.uniqueness_denominator.docs_multi_member, 0);
verifyEqual(testCase, rep.family_uniqueness_violation_count, 0);
end

% ===================== scope guards ====================================

function testAFamilyWithNoRuleIsNotChecked(testCase)
% `derived_from_#` members are N DIFFERENT inputs and no uniqueness rule has
% been decided for them. The check is driven by the SCHEMA key
% `referent_unique_by`, not by the word "time_reference", so a family that does
% not declare the rule must contribute nothing -- not even a denominator.
% #88: the inputs family is `calculation.input_id`, one name repeated.
b = bodyOf('calculation', 'calc_1');
b.depends_on = struct( ...
    'name',  {'input_id', 'input_id'}, ...
    'value', {'src_1', 'src_1'});          % the SAME target twice
src = bodyOf('observation', 'src_1');
rep = did2.validate.silentLoss({did2.document(b), did2.document(src)});
verifyEqual(testCase, rep.family_uniqueness_violation_count, 0, ...
    'a family that declares no uniqueness rule must not be checked');
% And not merely "no violation" -- the members must not have been EXAMINED at
% all. Asserting only the count would pass even if the rule had been applied
% and happened to find nothing, which is the vacuous half of the assertion.
verifyEqual(testCase, rep.uniqueness_denominator.members_examined, 0, ...
    'derived_from_# must not enter the uniqueness denominator');
end

function testTheAuditStillNeverRaises(testCase)
% The census must never be able to break a migration, and #52 added a whole new
% resolution path to it.
verifyWarningFree(testCase, @() did2.validate.silentLoss({[]}));
verifyWarningFree(testCase, @() did2.validate.silentLoss(struct([])));
b = epochEntity('ep_bad');
b.depends_on = struct('name', {'time_reference_id'}, 'value', {'nope'});
verifyWarningFree(testCase, @() did2.validate.silentLoss({did2.document(b)}));
end

% ===================== fixtures ========================================

function [docs, refs] = epochWithClocks(clockNames)
%EPOCHWITHCLOCKS An epoch entity plus one `relative_time_reference` per entry
%   of CLOCKNAMES, wired as repeated `time_reference_id` edges (#88, T15).
%
%   THE SHAPE IS COPIED FROM THE LIVE EMITTER on #88: an `entity` whose
%   `entity.type.name` is 'epoch', and `relative_time_reference` documents with
%   a `referent_id` edge to it and `relative_time_reference.value` carrying
%   {clock, start, duration}. An empty CLOCKNAMES entry produces the all-blank
%   ontology_term.
refs = {};
epochBody = epochEntity('ep_1');
deps = epochBody.depends_on;   % its session edge, then the times
for k = 1:numel(clockNames)
    refId = sprintf('ref_%d', k);
    r = bodyOf('relative_time_reference', refId);
    r.document_class.superclasses = struct('class_name', {'time_reference'}, ...
        'class_version', {'4.0.0'});
    r.depends_on = struct('name', {'referent_id'}, 'value', {'ep_1'});
    r.relative_time_reference = struct('value', struct( ...
        'clock',    struct('node', '', 'name', clockNames{k}), ...
        'start',    struct('seconds', 0), ...
        'duration', struct('seconds', 10)));
    refs{end+1} = r; %#ok<AGROW>
    deps(end+1) = struct('name', 'time_reference_id', 'value', refId); %#ok<AGROW>
end
epochBody.depends_on = deps;
docs = {did2.document(epochBody)};
for k = 1:numel(refs)
    docs{end+1} = did2.document(refs{k}); %#ok<AGROW>
end
end

function b = epochEntity(id)
%EPOCHENTITY An epoch on #88: the one `entity` class, kind 'epoch'.
% flat (UPDATED 2026-12-16: a nested v2 body until [no nested v2 governs
% stored documents], Jess Haley, 2026-12-15; did-schema#569)
b = did2.unittest.helpers.flatEntityBody(id, struct('node', '', 'name', 'epoch'), ...
    id, 'sess_1');
end

function b = bodyOf(className, id)
b = struct();
b.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}), ...
    'schema_version', 'did_v2');
b.depends_on = struct('name', {}, 'value', {});
b.base = struct('id', id, 'session_id', 'sess_1', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
end
