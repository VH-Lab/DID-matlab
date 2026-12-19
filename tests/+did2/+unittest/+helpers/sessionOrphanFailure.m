function msg = sessionOrphanFailure(orphans)
%SESSIONORPHANFAILURE The message a corpus run fails with on a session orphan, or ''.
%
%   MSG = did2.unittest.helpers.sessionOrphanFailure(ORPHANS) reads the
%   `session_orphans` block did2.unittest.helpers.walkedSessionReport returns
%   (did2.database.sessionOrphans' report). [session orphans fail the corpus
%   run] (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-19): a corpus run fails on any v2 document in no session other
%   than the session-less kinds and the two kinds [orphan report unchanged]
%   keeps listing (times used only by relations; dataset-framed documents).
%   MSG names the count, the kinds and up to 20 ids; '' when nothing fails.
%
%   A check that did not run (no stated membership, no session-less list, or
%   the census threw) is NOT MEASURED: it is printed as such by
%   walkedSessionReport and gives '' here, never a count of 0, as the whole
%   batch round trip's NOT MEASURED branch does for requireIdsKept.

msg = '';
if ~isstruct(orphans) || ~isfield(orphans, 'measured') || ~orphans.measured ...
        || ~isfield(orphans, 'failing') || ~isnumeric(orphans.failing) ...
        || isnan(orphans.failing) || orphans.failing == 0
    return;
end
ids = orphans.failing_ids;
shown = ids(1:min(20, numel(ids)));
msg = sprintf(['did2:convert:sessionOrphans: %d v2 document(s) in no session that are ' ...
    'neither a session-less kind nor a kind [orphan report unchanged] lists ' ...
    '(of %d checked; %d orphan(s), %d listed); e.g. %s'], orphans.failing, ...
    orphans.checked, orphans.orphans, orphans.listed, strjoin(shown, ', '));
end
