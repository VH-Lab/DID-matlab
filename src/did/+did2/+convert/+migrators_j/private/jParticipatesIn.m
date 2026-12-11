function rels = jParticipatesIn(preBody, entityId, className)
%JPARTICIPATESIN The "participates in" relation from a migrated entity to its v1 session.
%
%   RELS = jParticipatesIn(PREBODY, ENTITYID, CLASSNAME) returns {} on a
%   schema that stores a document's session (did-schema `main`: the entity's
%   `session_id` edge says it), and, where membership is stated
%   (did2.schema.cache/sessionIsStated: the flat root declares no
%   `session_id`), one `directed_relation` "participates in" (RO:0000056)
%   from the entity ENTITYID (the child) to the Session entity whose id is
%   the v1 `base.session_id` of PREBODY (the parent; migrators_j.session
%   gives the session entity that id).
%
%   THE DECISIONS (did-schema docs/plans/did_v2_go_forward_class_audit.md):
%     [every subject states its session] (Decided by Jess Haley, 2026-12-11):
%       every subject entity (an organism or a culture) has one relation
%       document per session it belongs to, "participates in" (RO:0000056),
%       from the subject to the Session entity; migration writes it for every
%       v1 subject from its base.session_id (migrators_j.subject).
%     [every rig states its session] (Decided by Jess Haley, 2026-12-11):
%       every rig (the acquisition-system `device` entity) has the same
%       relation per session it was used in; migration writes it from each v1
%       daqsystem's base.session_id (migrators_j.daqsystem). Probes and
%       elements are not covered.
%   The session index reads it (did2.database.deriveSessionMembership, VIA
%   `participates_in`).
%
%   SIBLINGS FIRST: nothing is written while the loaded schema's binding
%   registry has no relation row "participates in" (RO:0000056), so this
%   code can land before did-schema registers it.
%
%   ITS ID is derived from the entity's id and the session's id
%   (did2.convert.mintId with the entity as source and the session in the
%   role), so two runs mint the same relation.
%
%   THE REPORT. Each relation written is noted `session_participation_stated`
%   (did2.convert.reportNote, by CLASSNAME); an entity whose v1 document names
%   no session is noted `session_participation_missing` and gets none (no
%   session is invented). The denominator is the CLASSNAME documents migrated
%   to an entity on a stated schema: the two counts add up to it.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).

rels = {};
if ~did2.convert.writesParticipation()
    return;
end
entityId = char(entityId);
sid = char(jSid(preBody));
if isempty(sid)
    did2.convert.reportNote('session_participation_missing', className, entityId, ...
        ['its v1 document names no session (base.session_id is empty), so no ' ...
        '"participates in" relation is written ([every subject states its ' ...
        'session], [every rig states its session])']);
    return;
end
opts = jOpts(preBody, 'Id', did2.convert.mintId(['participates in|' sid], entityId));
rels = {did2.build.directedRelation(entityId, sid, ...
    did2.build.term('RO:0000056', 'participates in'), opts{:})};
did2.convert.reportNote('session_participation_stated', className, entityId);
end
