function res = relationEndpointTypes(relation, endpoints, opts)
%RELATIONENDPOINTTYPES Do a relation's endpoints have types its binding allows?
%
%   RES = did2.validate.relationEndpointTypes(RELATION, ENDPOINTS) checks one
%   relation document against its did-schema relation_bindings row
%   (VH-Lab/DID-matlab#642): a directed_relation's `child_id` document must
%   have a type in the row's `child_types` and its `parent_id` document one in
%   `parent_types`; every `relatum_id` document of an undirected_relation one
%   in `relatum_types`. It RAISES NOTHING and is not gated by any switch: the
%   census (did2.validate.relationEndpoints) and the enforcing check
%   (did2.build.checkRelationEndpoints, behind strictMode
%   'RelationEndpointTypes') both read this one implementation.
%
%   RELATION   a relation document (body struct or did2.document), either
%              layout (did2.document.blockOf).
%   ENDPOINTS  the documents its edges may name: a cell of bodies or
%              did2.document objects, or a containers.Map id -> body struct.
%              An endpoint not among them is NOT CHECKED (not a pass, not a
%              fail).
%   Options:
%     'SchemaCache'  a did2.schema.cache, or a struct with `bindingRegistry`
%                    ([] = the shared cache)
%     'Rules'        did2.validate.relationEndpointRules output, to read the
%                    registry once for many relations (overrides SchemaCache)
%
%   WHAT AN ALLOWED TYPE MATCHES. A row's types name entity types, or entity,
%   statement or value classes (did-schema binding_registry_meta.json notes:
%   "Endpoint types may be entity, statement or value classes ... The
%   abstract type `entity` means 'any entity'; [] = unconstrained."):
%     `entity`                 any entity document
%     an entity_type_bindings  an entity whose `type` node is that row's node
%     type (by name)           (an entity type with no node is compared by
%                              name, ignoring case)
%     anything else            a document whose class or superclass has that
%                              name (`term`, `method`, `formulation`, ...)
%   An empty list leaves that end unconstrained.
%
%   RES fields:
%     status          'no_row'         not a directed or undirected relation
%                                      the registry has a row for (also when
%                                      the registry is unavailable)
%                     'unconstrained'  every list on its row is []
%                     'violating'      an endpoint present has a type the row
%                                      does not allow
%                     'endpoint_missing' no violation, but a constrained end
%                                      names a document not in ENDPOINTS (or
%                                      names none)
%                     'conforming'     every constrained end checked and allowed
%     relation        {node, name} as the document carries it
%     directed        true for a directed_relation
%     child_type, parent_type   the endpoint types (directed; '' otherwise)
%     relatum_types   cellstr, the relata's types (undirected)
%     type_pair       'child -> parent', or the relata's types joined ' ~ '
%     violations      struct array {role, id, type, allowed}; `role` is
%                     'child', 'parent' or 'relatum'
%     message         one line naming the relation, both types and what the
%                     row allows ('' unless violating)
%
%   An endpoint's TYPE as reported: an entity's `type` name (the registry's
%   spelling when its node matches a row, else the stored name, else the
%   node, else '(untyped entity)'); any other document's class name.
%
%   See also did2.validate.relationEndpointRules, did2.validate.relationEndpoints,
%   did2.build.checkRelationEndpoints.

arguments
    relation
    endpoints = {}
    opts.SchemaCache = []
    opts.Rules = []
end

if isempty(opts.Rules)
    rules = did2.validate.relationEndpointRules(opts.SchemaCache);
else
    rules = opts.Rules;
end
rel = asBody(relation);
res = struct('status', 'no_row', 'relation', struct('node', '', 'name', ''), ...
    'directed', false, 'child_type', '', 'parent_type', '', ...
    'relatum_types', {{}}, 'type_pair', '', ...
    'violations', struct('role', {}, 'id', {}, 'type', {}, 'allowed', {}), ...
    'message', '');
if ~isstruct(rel)
    return;
end
chain = chainOf(rel);
if any(strcmp(chain, 'directed_relation'))
    cls = 'directed_relation';
    res.directed = true;
elseif any(strcmp(chain, 'undirected_relation'))
    cls = 'undirected_relation';
else
    return;
end
blk = did2.document.blockOf(rel, cls);
if isstruct(blk) && isfield(blk, 'relation') && isstruct(blk.relation)
    t = blk.relation;
    res.relation = struct('node', textOf(t, 'node'), 'name', textOf(t, 'name'));
end
row = matchRow(rules, res.relation, cls);
if isempty(row)
    return;
end

lookup = endpointLookup(endpoints);
missing = false;
if res.directed
    sides = {'child', 'child_id', row.child_types; 'parent', 'parent_id', row.parent_types};
    if isempty(row.child_types) && isempty(row.parent_types)
        res.status = 'unconstrained';
    end
else
    sides = {'relatum', 'relatum_id', row.relatum_types};
    if isempty(row.relatum_types)
        res.status = 'unconstrained';
    end
end
types = cell(1, size(sides, 1));   % per side, the endpoint types
for s = 1:size(sides, 1)
    ids = edgeIds(rel, sides{s, 2});
    allowed = sides{s, 3};
    types{s} = {};
    if isempty(ids)
        types{s} = {'(none)'};
        if ~isempty(allowed); missing = true; end
        continue;
    end
    for i = 1:numel(ids)
        if ~isKey(lookup, ids{i})
            types{s}{end+1} = '(not in batch)';
            if ~isempty(allowed); missing = true; end
            continue;
        end
        ep = lookup(ids{i});
        ty = typeLabel(ep, rules);
        types{s}{end+1} = ty;
        if ~isempty(allowed) && ~isAllowed(ep, allowed, rules)
            res.violations(end+1) = struct('role', sides{s, 1}, 'id', ids{i}, ...
                'type', ty, 'allowed', {allowed});
        end
    end
end
if res.directed
    res.child_type = strjoin(types{1}, ', ');
    res.parent_type = strjoin(types{2}, ', ');
    res.type_pair = [res.child_type ' -> ' res.parent_type];
else
    res.relatum_types = types{1};
    res.type_pair = strjoin(sort(types{1}), ' ~ ');
end

if strcmp(res.status, 'unconstrained')
    return;
end
if ~isempty(res.violations)
    res.status = 'violating';
    if res.directed
        res.message = sprintf(['relation %s (%s) %s: child %s of type "%s" -> ' ...
            'parent %s of type "%s"; the binding allows child types [%s] and ' ...
            'parent types [%s]'], termText(res.relation), cls, did2.document.idOf(rel), ...
            strjoin(edgeIds(rel, 'child_id'), ', '), res.child_type, ...
            strjoin(edgeIds(rel, 'parent_id'), ', '), res.parent_type, ...
            listText(row.child_types), listText(row.parent_types));
    else
        res.message = sprintf(['relation %s (%s) %s: relata [%s] of types [%s]; ' ...
            'the binding allows relatum types [%s]'], termText(res.relation), cls, ...
            did2.document.idOf(rel), strjoin(edgeIds(rel, 'relatum_id'), ', '), ...
            strjoin(res.relatum_types, ', '), listText(row.relatum_types));
    end
elseif missing
    res.status = 'endpoint_missing';
else
    res.status = 'conforming';
end
end

% ---------------------------------------------------------------------------

function b = asBody(d)
b = d;
if isa(d, 'did2.document')
    b = d.documentProperties;
end
end

function names = chainOf(s)
% the class and superclass names a document declares, either layout
names = {};
if ~isstruct(s) || ~isscalar(s) || ~isfield(s, 'document_class') ...
        || ~isstruct(s.document_class) || ~isscalar(s.document_class)
    return;
end
dc = s.document_class;
if isfield(dc, 'class_name')
    names{end+1} = char(dc.class_name);
end
if isfield(dc, 'superclasses') && ~isempty(dc.superclasses)
    sc = dc.superclasses;
    if iscell(sc); items = sc(:)'; else; items = num2cell(sc(:)'); end
    for k = 1:numel(items)
        if isstruct(items{k}) && isfield(items{k}, 'class_name')
            names{end+1} = char(items{k}.class_name); %#ok<AGROW>
        end
    end
end
end

function t = textOf(s, f)
t = '';
if isstruct(s) && isfield(s, f) && (ischar(s.(f)) || isstring(s.(f))) && ~isempty(s.(f))
    t = strtrim(char(s.(f)));
end
end

function row = matchRow(rules, term, cls)
% By node first ([vocabulary nodes]); by name only when the document's
% relation has no node. The carrier class decides between two rows of one
% term (the gene mappings are both directed and undirected).
row = [];
n = lower(term.node);
m = lower(term.name);
for k = 1:numel(rules.rows)
    r = rules.rows(k);
    if ~strcmp(r.class, cls)
        continue;
    end
    % a node-less relation's name may be the row's label or, once the row
    % has one, its handle ([one consistency batch] D1)
    if (~isempty(n) && strcmp(r.node, n)) || (isempty(n) && ~isempty(m) ...
            && (strcmp(r.name, m) || (isfield(r, 'handle') && strcmp(r.handle, m))))
        row = r;
        return;
    end
end
end

function m = endpointLookup(endpoints)
if isa(endpoints, 'containers.Map')
    m = endpoints;
    return;
end
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
if isempty(endpoints); return; end
if ~iscell(endpoints)
    if isstruct(endpoints); endpoints = num2cell(endpoints(:)'); else; endpoints = {endpoints}; end
end
for k = 1:numel(endpoints)
    b = asBody(endpoints{k});
    id = did2.document.idOf(b);
    if ~isempty(id)
        m(id) = b;
    end
end
end

function ids = edgeIds(doc, name)
ids = {};
if ~isfield(doc, 'depends_on') || isempty(doc.depends_on); return; end
deps = doc.depends_on;
if iscell(deps); items = deps(:)'; else; items = num2cell(deps(:)'); end
for k = 1:numel(items)
    d = items{k};
    if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(char(d.name), name); continue; end
    v = '';
    for f = {'value', 'document_id', 'id'}
        if isfield(d, f{1}) && ~isempty(d.(f{1}))
            v = char(d.(f{1}));
            break;
        end
    end
    if ~isempty(v); ids{end+1} = v; end %#ok<AGROW>
end
end

function [isEnt, tnode, tname] = entityType(ep)
isEnt = any(strcmp(chainOf(ep), 'entity'));
tnode = '';
tname = '';
if ~isEnt; return; end
t = did2.document.entityTypeOf(ep);   % either layout, `entity_type` or `type`
if isstruct(t) && isscalar(t)
    tnode = lower(textOf(t, 'node'));
    tname = textOf(t, 'name');
end
end

function ty = typeLabel(ep, rules)
[isEnt, tnode, tname] = entityType(ep);
if ~isEnt
    c = chainOf(ep);
    if isempty(c); ty = '(no class)'; else; ty = c{1}; end
    return;
end
if ~isempty(tnode) && isKey(rules.type_by_node, tnode)
    ty = rules.type_by_node(tnode);
elseif ~isempty(tname)
    ty = tname;
elseif ~isempty(tnode)
    ty = tnode;
else
    ty = '(untyped entity)';
end
end

function tf = isAllowed(ep, allowed, rules)
[isEnt, tnode, tname] = entityType(ep);
chain = chainOf(ep);
tf = true;
for k = 1:numel(allowed)
    a = lower(strtrim(allowed{k}));
    if strcmp(a, 'entity')
        if isEnt; return; end
    elseif isKey(rules.type_node, a)
        if ~isEnt; continue; end
        want = rules.type_node(a);
        if ~isempty(tnode) && ~isempty(want)
            if strcmp(tnode, want); return; end
        elseif strcmpi(tname, a)
            return;
        end
    elseif any(strcmpi(chain, a))
        return;
    end
end
tf = false;
end

function t = termText(term)
if ~isempty(term.node) && ~isempty(term.name)
    t = sprintf('%s "%s"', term.node, term.name);
elseif ~isempty(term.node)
    t = term.node;
else
    t = sprintf('"%s"', term.name);
end
end

function t = listText(list)
if isempty(list)
    t = 'any';
else
    t = strjoin(list, ', ');
end
end
