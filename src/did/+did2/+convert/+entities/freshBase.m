function base = freshBase(preBody, name)
%FRESHBASE A newly-minted `base` block carrying PREBODY's session context.
%
%   BASE = did2.convert.entities.freshBase(PREBODY, NAME) mints a fresh
%   `base.id`, inherits `session_id` and `datestamp` from PREBODY when they are
%   present: from its `base` block (nested), or, for a flat PREBODY (top-level
%   `id`, no `base`), from its `session_id` edge and its top-level
%   creation_timestamp or document_creation_timestamp. BASE is a value
%   struct the callers pass to did2.build ('SessionId', 'CreationTimestamp'),
%   which writes the document in the schema's layout; it is never written
%   into a document as a block. NAME seeds the minted id only: V2 `base` has no `name`, so the
%   block carries none ([v1 name goes to the class's own name field],
%   [base.name kept until retire classes leave], Jess Haley, did-schema
%   did_v2_go_forward_class_audit.md).
%
%   A source body that carries no datestamp gets the time the migration ran
%   (did2.convert.migrationTime; [no invented values], Jess Haley, 2026-10-25).
%
%   STATUS 2026-08-11: WRITTEN WITHOUT MATLAB -- see entityDoc's header. Moved
%   verbatim out of did2.convert.migrators_j.metadata_editor.
%
%   See also: did2.convert.entities.entityDoc, did2.convert.entities.relationDoc.

arguments
    preBody (1,1) struct
    name char
end

sessionId = ''; ds = did2.convert.migrationTime();
if isfield(preBody, 'base') && isstruct(preBody.base)
    sessionId = did2.schema.cache.sessionIdOf(preBody);
    if isfield(preBody.base, 'datestamp') && ~isempty(preBody.base.datestamp)
        ds = preBody.base.datestamp;
    end
elseif isfield(preBody, 'id')
    % a FLAT v2 source (top-level `id`, no `base` block; did-schema #414,
    % [flat document layout is the target], Jess Haley, 2026-11-30): its
    % session is its `session_id` edge, and its creation time is at the top
    % level under either name ([document_creation_timestamp], 2026-12-01,
    % siblings first). A nested source's base.creation_timestamp is still not
    % read here (resolveOpenmindsCitations reads it itself).
    sessionId = did2.schema.cache.sessionIdOf(preBody);
    for f = {'creation_timestamp', 'document_creation_timestamp'}
        if isfield(preBody, f{1}) && ~isempty(preBody.(f{1}))
            ds = preBody.(f{1});
            break;
        end
    end
end
srcId = '';
if ~isempty(did2.document.idOf(preBody))
    srcId = char(did2.document.idOf(preBody));
end
% derived from the source id and NAME (practice (b) of [migration reliability
% practices], Jess Haley, 2026-10-26); random when the source has no id
base = struct('id', did2.convert.mintId(name, srcId), 'session_id', sessionId, ...
    'datestamp', ds);
end
