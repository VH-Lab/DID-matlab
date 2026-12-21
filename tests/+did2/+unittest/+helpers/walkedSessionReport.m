function [walked, orphans] = walkedSessionReport(corpusName, result, bodies, contextSessionIds)
%WALKEDSESSIONREPORT The walked-session census and the session orphan check of a corpus run.
%
%   [WALKED, ORPHANS] = did2.unittest.helpers.walkedSessionReport(NAME,
%   RESULT, BODIES, CONTEXTSESSIONIDS) runs did2.database.walkedSessionCensus
%   over RESULT.migrated (after every batch pass) and prints, denominator
%   first:
%
%   1. WALKED SESSIONS, the acceptance census of [session index walks
%      relations] (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%      2026-12-11), with the entities still in no session split into
%      session-less kinds and the rest, by entity type and reason, and the
%      ids of the rest (up to 20).
%   2. SESSION ORPHANS, the integrity check of [dataset-level documents have
%      no session membership] (Jess Haley, 2026-12-10): "any other v2
%      document with no session membership is reported as an orphan by the
%      integrity check" (did2.database.sessionOrphans): the documents
%      inspected, then the orphans by class or entity type, and up to 20 ids;
%      then, of the orphans, those [orphan report unchanged] (2026-12-11)
%      keeps listing (times used only by relations, dataset-framed
%      documents) and those that FAIL the run ([session orphans fail the
%      corpus run], Jess Haley, 2026-12-19; made fatal by the caller after
%      writeCorpusReport through did2.unittest.helpers.sessionOrphanFailure).
%
%   CONTEXTSESSIONIDS are the sessions another shard holds (a sharded run's
%   session context; {} otherwise): a document placed through one is in that
%   session, not an orphan (as VH-Lab/DID-matlab#699 and did2.validate.references
%   count an edge to one as resolved in another shard).
%
%   WALKED is the census's report (or a struct with `audit_failed`), ORPHANS
%   its `session_orphans` block (or a struct with `audit_failed`). Never
%   throws.

if nargin < 4 || isempty(contextSessionIds)
    contextSessionIds = {};
end
maxIds = 20;
try
    bpo = [];
    if isfield(result, 'batch_pass_outputs'); bpo = result.batch_pass_outputs; end
    so = [];
    if isfield(result, 'source_outputs'); so = result.source_outputs; end
    walked = did2.database.walkedSessionCensus(result.migrated, bodies, so, bpo, ...
        'ContextSessionIds', contextSessionIds);
    ws = walked;
    orphans = ws.session_orphans;
    if ~ws.measured
        fprintf(['\nwalked sessions (REPORT-ONLY, %s): NOT MEASURED (%d document(s); ' ...
            'membership is not stated on this schema)\n'], corpusName, ws.documents);
        fprintf(['session orphans (%s): NOT MEASURED (%d document(s); ' ...
            'membership is not stated on this schema)\n'], corpusName, ws.documents);
        return;
    end
    fprintf(['\nwalked sessions (REPORT-ONLY, %s): %d document(s), %d v2 entit(ies); ' ...
        '%d walked: %d compared with v1 (%d agree, %d agree and more, %d MISMATCH), ' ...
        '%d no v1 source (not compared), %d v1 source without a session; ' ...
        '%d entit(ies) still in no session\n'], corpusName, ws.documents, ws.entities, ...
        ws.walked, ws.compared, ws.agree, ws.agree_and_more, ws.mismatch, ...
        ws.no_v1_source, ws.v1_no_session, ws.not_walked_entities);
    np = ws.not_placed;
    fprintf(['    still in no session: %d of a session-less kind, %d of any other kind ' ...
        '(by entity type and reason below)\n'], np.session_less, np.other);
    for i = 1:size(np.by_type_and_reason, 1)
        fprintf('    no session   %-32s %-34s %d\n', np.by_type_and_reason{i, 1}, ...
            np.by_type_and_reason{i, 2}, np.by_type_and_reason{i, 3});
    end
    printIds('    not session-less, in no session', np.other_ids, maxIds);
    fprintf(['    by containment: %d part(s) placed in the sessions of their whole; ' ...
        '%d of the compared in a session v1 did not record\n'], ws.containment_walked, ...
        ws.containment_beyond_v1);
    for i = 1:numel(ws.containment_beyond_v1_ids)
        fprintf('    part beyond v1: %s\n', ws.containment_beyond_v1_ids{i});
    end
    for i = 1:numel(ws.mismatches)
        m = ws.mismatches(i);
        fprintf('    %-14s %s: derived {%s}, v1 %s (v1 %s)\n', m.kind, m.id, ...
            strjoin(m.derived, ', '), m.v1_session, m.v1_id);
    end
    if isfield(ws, 'unit_cache') && isfield(ws.unit_cache, 'rows_total')
        % the size of the membership cache (VH-Lab/DID-matlab#726)
        uc = ws.unit_cache;
        fprintf(['membership cache (REPORT-ONLY, %s): %d document(s); %d row(s) stored: ' ...
            '%d session row(s) (%d session(s), %d member pair(s)), %d unit row(s) ' ...
            '(%d epoch(s), %d epoch member pair(s); %d stud(ies), %d study member ' ...
            'pair(s) stored, %d with the upward closure computed)\n'], corpusName, ...
            uc.documents, uc.rows_total, uc.session_rows, uc.sessions, uc.session_members, ...
            uc.unit_rows, uc.epochs, uc.epoch_members, uc.studies, uc.study_members, ...
            uc.study_members_closed);
        fprintf(['    members per unit [min median max]: session [%s], epoch [%s], ' ...
            'study [%s], study closed [%s]\n'], num2str(uc.per_session), ...
            num2str(uc.per_epoch), num2str(uc.per_study), num2str(uc.per_study_closed));
    end
    if ~orphans.measured
        fprintf(['session orphans (%s): %d document(s) inspected; NOT MEASURED ' ...
            '(the binding registry lists no session_less_kinds)\n'], corpusName, orphans.documents);
        return;
    end
    fprintf(['session orphans (%s): %d document(s) inspected, %d carried v1 ' ...
        '(not checked), %d v2 checked: %d with a session (%d only in a session another ' ...
        'shard holds; %d context session(s)), %d dataset-level (%d of them relations ' ...
        'between dataset-level documents, %d assertions about dataset-level entities), ' ...
        '%d ORPHAN(S)\n'], ...
        corpusName, orphans.documents, orphans.v1_not_checked, orphans.checked, ...
        orphans.with_membership, orphans.with_membership_only_in_another_shard, ...
        orphans.context_sessions, orphans.session_less, orphans.session_less_relations, ...
        orphans.session_less_assertions, orphans.orphans);
    if isfield(orphans, 'in_unit_only')
        fprintf('    in no session, placed in an epoch or a study: %d\n', orphans.in_unit_only);
    end
    for i = 1:size(orphans.orphans_by_kind, 1)
        fprintf('    orphan       %-40s %d\n', orphans.orphans_by_kind{i, 1}, ...
            orphans.orphans_by_kind{i, 2});
    end
    printIds('    orphan ids', orphans.orphan_ids, maxIds);
    fprintf(['    of the orphans: %d listed and not failing ([orphan report unchanged]), ' ...
        '%d FAIL the run\n'], orphans.listed, orphans.failing);
    for i = 1:size(orphans.listed_by_reason, 1)
        fprintf('    listed       %-40s %d\n', orphans.listed_by_reason{i, 1}, ...
            orphans.listed_by_reason{i, 2});
    end
    printIds('    FAILING orphan ids', orphans.failing_ids, maxIds);
catch err
    walked = struct('audit_failed', err.message);
    orphans = struct('audit', 'did2.database.sessionOrphans', 'audit_failed', err.message);
    fprintf('walked sessions census skipped: %s\n', err.message);
    fprintf('session orphans (%s): NOT MEASURED (%s)\n', corpusName, err.message);
end
end

function printIds(label, ids, maxIds)
if isempty(ids)
    return;
end
shown = ids(1:min(numel(ids), maxIds));
more = '';
if numel(ids) > maxIds
    more = sprintf(' (first %d of %d)', maxIds, numel(ids));
end
fprintf('%s%s: %s\n', label, more, strjoin(shown, ', '));
end
