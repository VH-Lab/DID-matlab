function out = withEpochPass(out, validate)
%WITHEPOCHPASS Run the epoch pass on a pass-1 result, with each deferred
%   document's epoch in the batch.
%
%   OUT = did2.unittest.helpers.withEpochPass(OUT, VALIDATE). OUT is a
%   did2.convert.v1_to_v2 result. For each source pass 1 deferred for its
%   epoch (quarantine identifier did2:convert:needsEpochContext), the
%   epoch entity its `epochid.epochid` names in its session (id
%   'epoch_<session>_<epoch>') is added to OUT.migrated, once per (session,
%   epoch); then did2.convert.epochMint runs with 'Validate' VALIDATE. A
%   result with no such deferral is returned unchanged.
%
%   [parked epochid is a link, not a term] (Decided by Jess Haley,
%   2026-12-01, did-schema did_v2_go_forward_class_audit.md): a settings
%   document naming an epoch is deferred by pass 1 and linked to its epoch
%   by the epoch pass, so a test of its fold runs both.
if nargin < 2
    validate = false;
end
q = out.quarantine;
if isempty(q); return; end
q = q(strcmp({q.identifier}, 'did2:convert:needsEpochContext'));
if isempty(q); return; end
% the epochs below stand for ones the migration already holds, so they are
% built as a migration builds them (did2.convert.sessionLedger 'pass'):
% where membership is stated their sessions are noted, and epochMint finds
% each by its (session, epoch) pair
asPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
seen = {};
for k = 1:numel(q)
    v1 = jsondecode(q(k).original_body);
    if ~isfield(v1, 'epochid') || ~isfield(v1.epochid, 'epochid'); continue; end
    es = char(v1.epochid.epochid);
    sid = char(v1.base.session_id);
    if isempty(es) || isempty(sid) || any(strcmp(seen, [sid '|' es])); continue; end
    seen{end+1} = [sid '|' es]; %#ok<AGROW>
    epochType = did2.convert.registeredTerm( ...
        did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch');
    e = did2.build.document('entity', ...
        struct('type', epochType, 'local_identifier', es), ...
        'Id', ['epoch_' sid '_' es], 'SessionId', sid, ...
        'CreationTimestamp', '2024-06-01T12:00:00.000Z', 'Validate', false);
    out.migrated{end+1} = did2.document(e);
end
out = did2.convert.epochMint(out, 'Validate', validate, 'TargetVersion', 'did_v2');
end
