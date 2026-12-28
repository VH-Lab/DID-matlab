function rules = relationEndpointRules(cache)
%RELATIONENDPOINTRULES The endpoint types did-schema's relation_bindings allow.
%
%   RULES = did2.validate.relationEndpointRules(CACHE) reads, from CACHE's
%   binding registry (binding_registry_meta.json; CACHE is a did2.schema.cache,
%   a struct with a `bindingRegistry` field, or [] for the shared cache), what
%   did2.validate.relationEndpointTypes checks (VH-Lab/DID-matlab#642):
%
%     relation_bindings     one row per relation term and carrier class: a
%                           directed_relation row's `child_types` and
%                           `parent_types`, an undirected_relation row's
%                           `relatum_types`. A row whose carrier is another
%                           class (clock_alignment, whose ends are input_id
%                           and output_id) is kept but matches no
%                           directed_relation or undirected_relation document.
%     entity_type_bindings  the node of each entity type, so an endpoint
%                           entity's `type` is matched BY NODE (Jess Haley
%                           2026-10-22 [vocabulary nodes]: "code matches a
%                           relation or an entity type by its node").
%
%   A HANDLE COLUMN (Decided by Jess Haley, 2026-12-27 [one consistency
%   batch], did-schema did_v2_go_forward_class_audit.md; the 2026-12-27 v2
%   schema review's D1; VH-Lab/DID-matlab#750): did-schema will give both
%   tables a `handle` column, the code handle of the row ('group',
%   'member_of'; did2.build.vocabulary), beside its node and label. Read
%   when a row has one, so a list that names an entity type by its handle
%   ('group', 'culture') matches as one naming it by its label ('Group',
%   'cell culture') does, by node; a relation row's handle is a name a
%   document's node-less relation may carry. A row without one reads as
%   before.
%
%   SPLIT COLUMNS (Decided by Jess Haley, 2026-12-27 [one consistency
%   batch], the review's D1; the column names and their reading are the
%   builder's choice of 2026-12-28, with VH-Lab/DID-matlab#750): each side's
%   one list, which mixes entity types and classes, is split in two:
%     <side>_entity_types   entity types, by handle ('session', 'group'),
%                           matched only against an entity's `type`, by node
%     <side>_classes        classes ('entity' = any entity, 'term',
%                           'method', ...), matched only against the
%                           endpoint's class chain
%   for <side> child, parent and relatum. Both shapes are read while the
%   schema switches (siblings first): an endpoint is allowed when the old
%   `<side>_types` list, the entity-type list or the class list allows it;
%   a side is unconstrained only when all three are empty.
%
%   RULES fields:
%     registry_unavailable  true when no registry could be read (a check then
%                           measures nothing; it never reads as a pass)
%     rows                  struct array {node, name, handle, class,
%                           child_types, parent_types, relatum_types,
%                           child_entity_types, child_classes,
%                           parent_entity_types, parent_classes,
%                           relatum_entity_types, relatum_classes} (node,
%                           name and handle lower-cased and trimmed, for
%                           matching; handle '' where the row has none; a
%                           list {} where the row has no such column)
%     type_node             containers.Map: lower-cased entity type name,
%                           and the row's handle when it has one ->
%                           lower-cased node ('' where the row has none)
%     type_by_node          containers.Map: lower-cased node -> the registry's
%                           spelling of the type name
%
%   See also did2.validate.relationEndpointTypes, did2.validate.relationEndpoints,
%   did2.build.checkRelationEndpoints.

if nargin < 1
    cache = [];
end
rules = struct('registry_unavailable', false, ...
    'rows', struct('node', {}, 'name', {}, 'handle', {}, 'class', {}, 'child_types', {}, ...
                   'parent_types', {}, 'relatum_types', {}, ...
                   'child_entity_types', {}, 'child_classes', {}, ...
                   'parent_entity_types', {}, 'parent_classes', {}, ...
                   'relatum_entity_types', {}, 'relatum_classes', {}), ...
    'type_node', containers.Map('KeyType', 'char', 'ValueType', 'char'), ...
    'type_by_node', containers.Map('KeyType', 'char', 'ValueType', 'char'));

reg = [];
try
    if isempty(cache); cache = did2.schema.cache.shared(); end
    reg = cache.bindingRegistry;
catch
end
if ~isstruct(reg) || ~isfield(reg, 'relation_bindings') || isempty(reg.relation_bindings)
    rules.registry_unavailable = true;
    return;
end

rb = asCells(reg.relation_bindings);
for k = 1:numel(rb)
    r = rb{k};
    if ~isstruct(r) || ~isfield(r, 'relation') || ~isstruct(r.relation)
        continue;
    end
    row = struct('node', key(fieldText(r.relation, 'node')), ...
        'name', key(fieldText(r.relation, 'name')), ...
        'handle', key(fieldText(r, 'handle')), ...
        'class', fieldText(r, 'class'), ...
        'child_types', {typeList(r, 'child_types')}, ...
        'parent_types', {typeList(r, 'parent_types')}, ...
        'relatum_types', {typeList(r, 'relatum_types')}, ...
        'child_entity_types', {typeList(r, 'child_entity_types')}, ...
        'child_classes', {typeList(r, 'child_classes')}, ...
        'parent_entity_types', {typeList(r, 'parent_entity_types')}, ...
        'parent_classes', {typeList(r, 'parent_classes')}, ...
        'relatum_entity_types', {typeList(r, 'relatum_entity_types')}, ...
        'relatum_classes', {typeList(r, 'relatum_classes')});
    rules.rows(end+1) = row;
end

if isfield(reg, 'entity_type_bindings')
    et = asCells(reg.entity_type_bindings);
    for k = 1:numel(et)
        e = et{k};
        if ~isstruct(e) || ~isfield(e, 'type')
            continue;
        end
        t = fieldText(e, 'type');
        n = key(fieldText(e, 'node'));
        rules.type_node(lower(t)) = n;
        h = key(fieldText(e, 'handle'));
        if ~isempty(h) && ~isKey(rules.type_node, h)
            rules.type_node(h) = n;   % a row's handle names it too (D1)
        end
        if ~isempty(n)
            rules.type_by_node(n) = t;
        end
    end
end
end

function c = asCells(x)
if isstruct(x)
    c = num2cell(x(:)');
elseif iscell(x)
    c = x(:)';
else
    c = {};
end
end

function t = fieldText(s, f)
t = '';
if isstruct(s) && isfield(s, f) && (ischar(s.(f)) || isstring(s.(f))) && ~isempty(s.(f))
    t = strtrim(char(s.(f)));
end
end

function k = key(t)
k = lower(strtrim(char(t)));
end

function list = typeList(r, f)
% A row's endpoint list as a row cellstr; {} for [] or an absent column (both
% unconstrained, did-schema: "[] = unconstrained").
list = {};
if ~isfield(r, f) || isempty(r.(f))
    return;
end
v = r.(f);
if ischar(v) || isstring(v)
    list = cellstr(v);
elseif iscell(v)
    list = cellfun(@(x) strtrim(char(x)), v, 'UniformOutput', false);
end
list = reshape(list, 1, []);
end
