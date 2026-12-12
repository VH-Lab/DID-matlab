function sid = sessionRead(doc, stored)
%SESSIONREAD The session a migrated document belongs to, as a test reads it.
%
%   SID = did2.unittest.helpers.sessionRead(DOC, STORED) is STORED (what the
%   test read from DOC's stored session: its `session_id` edge or
%   base.session_id) on a schema that stores the session, and, on a schema
%   that states membership (did2.schema.cache/sessionIsStated; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [session membership is stated, not stored]), the session the
%   migration noted for DOC (did2.convert.sessionOf), since DOC stores none.
%   On the stated schema STORED must be empty: a stored session there is the
%   defect, and it is returned (with a marker) so the comparison fails.
%   DOC is a did2.document or a document struct.
if ~did2.schema.cache.shared().sessionIsStated()
    sid = stored;
    return;
end
if ~isempty(stored)
    sid = ['<stored on a stated schema: ' char(stored) '>'];
    return;
end
sid = char(did2.convert.sessionOf(doc));
end
