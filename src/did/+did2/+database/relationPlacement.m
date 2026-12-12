function place = relationPlacement(schemaPath)
%RELATIONPLACEMENT How the session index walks relations, from the binding registry.
%
%   PLACE = did2.database.relationPlacement(SCHEMAPATH) reads what
%   did2.database.deriveSessionMembership needs to walk relations (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-11 [session index walks relations], [session placement is its own
%   column], [relations place by link and by containment]) from the binding
%   registry (binding_registry_meta.json, found under SCHEMAPATH by
%   did2.schema.cache.registryFileIn):
%
%     - each `relation_bindings` row's yes/no column
%       `places_child_in_parent_sessions`: on a row that says yes (the
%       physical containment rows and `sameAs`) the walk also places the
%       child in its parent's sessions; every relation places its parent in
%       its child's sessions whatever the column says;
%     - the `session_less_kinds` rows (did2.database.sessionLessKinds): a
%       parent of one of these kinds is not placed.
%
%   PLACE is a struct:
%     found         true when the registry was read and some row carries the
%                   column (did-schema main before the decision has none:
%                   then no row places its child)
%     file          the registry file read ('' when none)
%     both          containers.Map: relation node, and name, -> true for
%                   every row whose column says yes
%     rows          the relation_bindings rows read
%     sessionLess   the struct did2.database.sessionLessKinds returns
%
%   With no SCHEMAPATH, or no registry, every list is empty.
%
%   See also did2.database.deriveSessionMembership,
%   did2.database.sessionLessKinds, did2.database.sqlitedb.

place = struct('found', false, 'file', '', ...
    'both', containers.Map('KeyType', 'char', 'ValueType', 'logical'), ...
    'rows', 0, 'sessionLess', did2.database.sessionLessKinds(''));
if nargin < 1 || isempty(schemaPath)
    return;
end
place.sessionLess = did2.database.sessionLessKinds(schemaPath);
try
    f = did2.schema.cache.registryFileIn(schemaPath, 'binding_registry_meta.json');
catch
    f = '';
end
if isempty(f) || ~isfile(f)
    return;
end
place.file = f;
try
    reg = jsondecode(fileread(f));
catch
    return;
end
if ~isstruct(reg) || ~isfield(reg, 'relation_bindings')
    return;
end
rb = reg.relation_bindings;
if isstruct(rb)
    rb = num2cell(rb);
end
if ~iscell(rb)
    return;
end
col = 'places_child_in_parent_sessions';
for k = 1:numel(rb)
    b = rb{k};
    if ~isstruct(b) || ~isfield(b, 'relation')
        continue;
    end
    place.rows = place.rows + 1;
    if ~isfield(b, col)
        continue;
    end
    place.found = true;
    v = b.(col);
    if ~((islogical(v) || isnumeric(v)) && isscalar(v) && v)
        continue;
    end
    t = b.relation;
    if isstruct(t) && isfield(t, 'node') && ~isempty(t.node)
        place.both(char(t.node)) = true;
    end
    if isstruct(t) && isfield(t, 'name') && ~isempty(t.name)
        place.both(char(t.name)) = true;
    end
end
end
