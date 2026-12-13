function [base, entity] = rebuildBase(body)
%REBUILDBASE The v1 `base` block (id, session_id, datestamp) of an emitted
%   v2 document BODY, and its `entity` block (struct() when it has none;
%   on a flat entity document, the top-level fields `entity` declares itself,
%   ownBlockOf).
%
%   id          the top-level `id`
%   session_id  the session the body is placed in (did2.convert.sessionOf)
%   datestamp   the top-level creation_timestamp (v1_to_v2 renames
%               datestamp on the way out), or document_creation_timestamp
%
%   BODY is a flat v2 document; a nested one's `base` block is not read
%   ([no nested v2; layout switch is temporary]: "no nested-v2 reader is
%   kept"; did-schema#556).
%
%   `name` is NOT rebuilt here: v2 never writes base.name (#73 item 54), so
%   each inverse states what it can only have been (spec.equivalents).

base = struct('id', '', 'session_id', '', 'datestamp', '');
entity = struct();
% A FLAT document (did-schema #414, [flat document layout is the target],
% Jess Haley, 2026-11-30) keeps id and creation_timestamp at its top level.
base.id = did2.document.idOf(body);
b = struct();
if ~isfield(body, 'base') && isfield(body, 'id')
    b = body;
end
if isfield(b, 'creation_timestamp')
    base.datestamp = char(b.creation_timestamp);
elseif isfield(b, 'document_creation_timestamp')
    % the new name ([document_creation_timestamp])
    base.datestamp = char(b.document_creation_timestamp);
end
base.session_id = char(did2.convert.sessionOf(body));
% the entity's own fields: its block (nested), or on a flat document only
% the top-level fields `entity` declares (ownBlockOf), so a caller that hands
% it to others() is not shown the document's id, class and edges
e = ownBlockOf(body, 'entity');
if isstruct(e) && isscalar(e)
    entity = e;
end
end
