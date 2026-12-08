function [base, entity] = rebuildBase(body)
%REBUILDBASE The v1 `base` block (id, session_id, datestamp) of an emitted
%   v2 document BODY, and its `entity` block (struct() when it has none;
%   did2.document.blockOf, so a flat entity document is its own block).
%
%   id          base.id (nested), or top-level `id` (flat)
%   session_id  base.session_id, or the `session_id` edge when `base` has no
%               such field (did2.schema.cache.sessionIdOf: the edge v1_to_v2
%               writes on the way out)
%   datestamp   base.creation_timestamp (v1_to_v2 renames datestamp on the
%               way out), else base.datestamp; on a flat document the
%               top-level creation_timestamp
%
%   `name` is NOT rebuilt here: v2 never writes base.name (#73 item 54), so
%   each inverse states what it can only have been (spec.equivalents).

base = struct('id', '', 'session_id', '', 'datestamp', '');
entity = struct();
% Either layout (did-schema #414, [flat document layout is the target], Jess
% Haley, 2026-11-30): a NESTED document keeps id and creation_timestamp in its
% `base` block; a FLAT one (top-level `id`, no `base` block, the shape
% did2.document.idOf reads as flat) keeps them at its top level.
base.id = did2.document.idOf(body);
if isfield(body, 'base') && isstruct(body.base) && isscalar(body.base)
    b = body.base;
elseif isfield(body, 'id')
    b = body;
else
    b = struct();
end
if isfield(b, 'creation_timestamp')
    base.datestamp = char(b.creation_timestamp);
elseif ~isfield(body, 'base') && isfield(b, 'document_creation_timestamp')
    % a flat document under the new name ([document_creation_timestamp],
    % siblings first: read both before did-schema renames it)
    base.datestamp = char(b.document_creation_timestamp);
elseif isfield(b, 'datestamp')
    base.datestamp = char(b.datestamp);
end
base.session_id = char(did2.schema.cache.sessionIdOf(body));
e = did2.document.blockOf(body, 'entity');
if isstruct(e) && isscalar(e)
    entity = e;
end
end
