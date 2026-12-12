function tf = writesParticipation()
%WRITESPARTICIPATION Does the migration write subjects' and rigs' "participates in" relations?
%
%   TF = did2.convert.writesParticipation() is true when the loaded schema
%   (did2.schema.cache.shared) states membership (sessionIsStated: the flat
%   root declares no `session_id`) AND its binding registry has a relation
%   row "participates in" (RO:0000056). Then every migrated v1 subject's
%   organism and every v1 daqsystem's rig device gets one such relation to
%   its v1 session (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-11 [every subject states its session],
%   [every rig states its session]; migrators_j private jParticipatesIn).
%
%   SIBLINGS FIRST: while the schema does not bind the relation, nothing is
%   written, so this code lands before did-schema registers the row; tests
%   branch on this, not on sessionIsStated alone.
%
%   The registry is read once per schema path.
%
%   See also did2.schema.cache, did2.database.deriveSessionMembership.

cache = did2.schema.cache.shared();
tf = cache.sessionIsStated() && bindsParticipation(cache.schemaPath);
end

function tf = bindsParticipation(schemaPath)
%BINDSPARTICIPATION Does the schema at SCHEMAPATH bind the relation RO:0000056?
%   Read once per schema path.
persistent memoPath memoValue
if ~isempty(memoPath) && strcmp(memoPath, schemaPath)
    tf = memoValue;
    return;
end
tf = false;
try
    f = did2.schema.cache.registryFileIn(schemaPath, 'binding_registry_meta.json');
    if ~isempty(f) && isfile(f)
        reg = jsondecode(fileread(f));
        rb = reg.relation_bindings;
        if isstruct(rb); rb = num2cell(rb); end
        for k = 1:numel(rb)
            if isstruct(rb{k}) && isfield(rb{k}, 'relation') && isstruct(rb{k}.relation) ...
                    && isfield(rb{k}.relation, 'node') && strcmpi(char(rb{k}.relation.node), 'RO:0000056')
                tf = true;
                break;
            end
        end
    end
catch
    tf = false;
end
memoPath = char(schemaPath);
memoValue = tf;
end
