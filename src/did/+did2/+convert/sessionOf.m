function sid = sessionOf(body)
%SESSIONOF The session a document belongs to during a migration.
%
%   SID = did2.convert.sessionOf(BODY) is did2.schema.cache.sessionIdOf(BODY)
%   -- the session id BODY carries, as `base.session_id` or as its
%   `session_id` edge -- and, when BODY carries none, the session
%   did2.convert.sessionLedger noted for BODY's id. BODY is a body struct or
%   a did2.document.
%
%   WHY. On a schema where a document's session is stated, not stored
%   (did2.schema.cache/sessionIsStated; Decided by Jess Haley, 2026-11-30
%   [session membership is stated, not stored]) a v2 body carries no session
%   id, but the batch passes group their work by the v1 session each
%   document came from. The ledger holds that session outside the documents.
%   It is filled only on such a schema, so on every other schema (did-schema
%   `main`) this returns exactly what sessionIdOf returns.
%
%   The batch passes in did2.convert (and the round-trip and validate
%   instruments run on their output) read a body's session through this,
%   never through sessionIdOf directly.
%
%   See also: did2.convert.sessionLedger, did2.schema.cache.sessionIdOf.

arguments
    body   % a struct or a did2.document
end

sid = did2.schema.cache.sessionIdOf(body);
if isempty(sid)
    sid = did2.convert.sessionLedger('lookup', body);
end
end
