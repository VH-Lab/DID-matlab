function [bodies, spec] = takeParticipation(bodies, spec, entityId, sessionId)
%TAKEPARTICIPATION Remove the entity's "participates in" relation from the emitted bodies.
%
%   [BODIES, SPEC] = takeParticipation(BODIES, SPEC, ENTITYID, SESSIONID)
%   removes from BODIES each `directed_relation` whose relation is
%   "participates in" (RO:0000056, by node), which a migrator writes, where
%   membership is stated, from the entity it migrated to the session of its
%   v1 base.session_id ([every subject states its session], [every rig
%   states its session], Jess Haley, 2026-12-11; migrators_j private
%   jParticipatesIn). It holds nothing the v1 document does not: the
%   session is the document's base.session_id. A relation whose child is
%   not ENTITYID, whose parent is not SESSIONID, or a second one, is
%   reported in SPEC.unplaced. On a schema that stores the session none is
%   emitted, and BODIES is returned unchanged.

keep = true(1, numel(bodies));
seen = 0;
for k = 1:numel(bodies)
    b = bodies{k};
    if ~strcmp(classNameOf(b), 'directed_relation')
        continue;
    end
    r = did2.document.blockOf(b, 'directed_relation');
    if ~isstruct(r) || ~isscalar(r) || ~isfield(r, 'relation') ...
            || ~did2.build.isVocabulary(r.relation, 'relation', 'participates_in')
        continue;
    end
    keep(k) = false;
    seen = seen + 1;
    child = edgeIds(b, 'child_id');
    parent = edgeIds(b, 'parent_id');
    if ~isequal(child, {char(entityId)})
        spec.unplaced{end+1} = 'the participates_in relation is not from the migrated entity';
    end
    if ~isequal(parent, {char(sessionId)})
        spec.unplaced{end+1} = 'the participates_in relation does not name the v1 session';
    end
end
if seen > 1
    spec.unplaced{end+1} = sprintf('%d participates_in relations were emitted', seen);
end
bodies = bodies(keep);
end
