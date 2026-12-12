function kinds = sessionLessKinds(schemaPath)
%SESSIONLESSKINDS The kinds of v2 document that belong to no session.
%
%   KINDS = did2.database.sessionLessKinds(SCHEMAPATH) reads the
%   `session_less_kinds` rows of the binding registry
%   (binding_registry_meta.json, found under SCHEMAPATH by
%   did2.schema.cache.registryFileIn): the dataset-level documents, which
%   have no session membership (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-10 [dataset-level documents have no session membership]). A
%   row names an entity type (`entity_type`, a {node, name} term) or a class
%   (`class_name`).
%
%   KINDS is a struct:
%     found        true when the registry was read and holds the rows
%     file         the registry file read ('' when none)
%     type_nodes   cellstr: the listed entity types' nodes
%     type_names   cellstr: their names (read only for a document whose
%                  type has no node: terms are compared by node first)
%     classes      cellstr: the listed class names
%
%   With no registry, or a registry without the rows (did-schema `main`
%   before the decision), FOUND is false and the lists are empty: a caller
%   then reports its orphan count as not measured, never as zero.
%
%   See also did2.database.sessionOrphans, did2.database.sqlitedb.

kinds = struct('found', false, 'file', '', 'type_nodes', {{}}, 'type_names', {{}}, ...
    'classes', {{}});
if nargin < 1 || isempty(schemaPath)
    return;
end
try
    f = did2.schema.cache.registryFileIn(schemaPath, 'binding_registry_meta.json');
catch
    f = '';
end
if isempty(f) || ~isfile(f)
    return;
end
kinds.file = f;
try
    reg = jsondecode(fileread(f));
catch
    return;
end
if ~isstruct(reg) || ~isfield(reg, 'session_less_kinds')
    return;
end
rows = reg.session_less_kinds;
if isstruct(rows)
    rows = num2cell(rows);
end
if ~iscell(rows)
    return;
end
for k = 1:numel(rows)
    r = rows{k};
    if ~isstruct(r)
        continue;
    end
    if isfield(r, 'entity_type') && isstruct(r.entity_type)
        t = r.entity_type;
        if isfield(t, 'node') && ~isempty(t.node)
            kinds.type_nodes{end+1} = char(t.node);
        end
        if isfield(t, 'name') && ~isempty(t.name)
            kinds.type_names{end+1} = char(t.name);
        end
    end
    if isfield(r, 'class_name') && ~isempty(r.class_name)
        kinds.classes{end+1} = char(r.class_name);
    end
end
kinds.found = ~isempty(kinds.type_nodes) || ~isempty(kinds.type_names) || ~isempty(kinds.classes);
end
