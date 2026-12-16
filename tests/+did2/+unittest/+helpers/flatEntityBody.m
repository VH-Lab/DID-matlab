function b = flatEntityBody(id, typeTerm, localId, sessionId, stamp)
%FLATENTITYBODY A hand-built FLAT `entity` fixture body, as every v2 document is.
%
%   B = did2.unittest.helpers.flatEntityBody(ID, TYPETERM, LOCALID, SESSIONID, STAMP)
%   is an `entity` with top-level `id`, `document_creation_timestamp` STAMP,
%   `entity_type` TYPETERM ({node, name}) and, when LOCALID is not empty,
%   `local_identifier`. SESSIONID, when not empty, is a `session_id` edge
%   ({name, value}, the shape the fixtures' depends_on use), which
%   did2.schema.cache.sessionIdOf reads; a stored v2 document states its
%   session instead, but the in-memory fixtures name it so the readers under
%   test find it.
%
%   The fixtures this replaces were nested v2 bodies (`base` and `entity`
%   blocks), a shape did-schema docs/plans/did_v2_go_forward_class_audit.md
%   [no nested v2 governs stored documents] (Jess Haley, 2026-12-15)
%   replaced: did2.document.entityTypeOf reads a flat entity only
%   (Waltham-Data-Science/did-schema#569).
if nargin < 5 || isempty(stamp)
    stamp = '2024-06-01T12:00:00.000Z';
end
b = struct();
b.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'document'}, 'class_version', {'1.0.0'}), ...
    'schema_version', 'did_v2');
b.depends_on = struct('name', {}, 'value', {});
if nargin >= 4 && ~isempty(sessionId)
    b.depends_on = struct('name', 'session_id', 'value', sessionId);
end
b.id = id;
b.document_creation_timestamp = stamp;
b.entity_type = typeTerm;
if ~isempty(localId)
    b.local_identifier = localId;
end
end
