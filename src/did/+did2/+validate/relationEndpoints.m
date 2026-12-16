function report = relationEndpoints(docs, opts)
%RELATIONENDPOINTS REPORT-ONLY census of relation endpoint types.
%
%   REPORT = did2.validate.relationEndpoints(DOCS) runs
%   did2.validate.relationEndpointTypes on every directed_relation and
%   undirected_relation in DOCS, with DOCS as the endpoints, and counts the
%   relations whose child, parent or relata have an entity type their
%   did-schema relation_bindings row does not allow (VH-Lab/DID-matlab#642).
%   It QUARANTINES NOTHING and raises nothing, whatever strictMode
%   'RelationEndpointTypes' says. That switch is armed by default ([relation
%   endpoints checked on build], Jess Haley, 2026-12-15, taken from this
%   count) and refuses at build time, where did2.build is handed the
%   endpoints; this census still counts the whole final set.
%
%   DOCS: did2.document objects or body structs (cell or array).
%   Options:
%     'SchemaCache'  a did2.schema.cache, or a struct with `bindingRegistry`
%                    ([] = the shared cache)
%
%   REPORT, denominator first (the five relation buckets sum to
%   relations_inspected):
%     docs_inspected, docs_unreadable   every document handed in
%     relations_inspected               directed and undirected relations
%     relations_without_row             their term has no row for their class
%     relations_unconstrained           their row's lists are all []
%     relations_endpoint_missing        a constrained end names nothing in DOCS
%                                       (NOT CHECKED: not a pass, not a fail)
%     relations_conforming              every constrained end checked, allowed
%     relations_violating               an end has a type the row does not allow
%     by_relation_type_pair             the violating relations, one row per
%                                       relation term and type pair:
%                                       {relation_node, relation_name,
%                                       type_pair, allowed, count,
%                                       example_ids (first 5)}, most first
%     without_row_terms                 the relations_without_row, one row per
%                                       {relation_node, relation_name, class,
%                                       count}
%     registry_unavailable              true when no registry could be read
%                                       (every relation count is then NOT
%                                       MEASURED: all are in
%                                       relations_without_row)
%
%   See also did2.validate.relationEndpointTypes,
%   did2.build.checkRelationEndpoints.

arguments
    docs
    opts.SchemaCache = []
end

report = struct( ...
    'docs_inspected',             0, ...
    'docs_unreadable',            0, ...
    'relations_inspected',        0, ...
    'relations_without_row',      0, ...
    'relations_unconstrained',    0, ...
    'relations_endpoint_missing', 0, ...
    'relations_conforming',       0, ...
    'relations_violating',        0, ...
    'by_relation_type_pair',      struct('relation_node', {}, 'relation_name', {}, ...
                                         'type_pair', {}, 'allowed', {}, ...
                                         'count', {}, 'example_ids', {}), ...
    'without_row_terms',          struct('relation_node', {}, 'relation_name', {}, ...
                                         'class', {}, 'count', {}), ...
    'registry_unavailable',       false);

[bodies, unreadable] = vBodies(docs);
report.docs_inspected = numel(bodies) + unreadable;
report.docs_unreadable = unreadable;

rules = did2.validate.relationEndpointRules(opts.SchemaCache);
report.registry_unavailable = rules.registry_unavailable;

byId = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(bodies)
    id = did2.document.idOf(bodies{k});
    if ~isempty(id)
        byId(id) = bodies{k};
    end
end

pairIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
rowIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(bodies)
    b = bodies{k};
    cls = relationClass(b);
    if isempty(cls)
        continue;
    end
    report.relations_inspected = report.relations_inspected + 1;
    r = did2.validate.relationEndpointTypes(b, byId, 'Rules', rules);
    switch r.status
        case 'no_row'
            report.relations_without_row = report.relations_without_row + 1;
            key = [cls '|' r.relation.node '|' r.relation.name];
            if ~isKey(rowIdx, key)
                report.without_row_terms(end+1) = struct('relation_node', r.relation.node, ...
                    'relation_name', r.relation.name, 'class', cls, 'count', 0);
                rowIdx(key) = numel(report.without_row_terms);
            end
            i = rowIdx(key);
            report.without_row_terms(i).count = report.without_row_terms(i).count + 1;
        case 'unconstrained'
            report.relations_unconstrained = report.relations_unconstrained + 1;
        case 'endpoint_missing'
            report.relations_endpoint_missing = report.relations_endpoint_missing + 1;
        case 'conforming'
            report.relations_conforming = report.relations_conforming + 1;
        case 'violating'
            report.relations_violating = report.relations_violating + 1;
            key = [cls '|' r.relation.node '|' r.relation.name '|' r.type_pair];
            if ~isKey(pairIdx, key)
                report.by_relation_type_pair(end+1) = struct( ...
                    'relation_node', r.relation.node, 'relation_name', r.relation.name, ...
                    'type_pair', r.type_pair, 'allowed', allowedText(r), ...
                    'count', 0, 'example_ids', {{}});
                pairIdx(key) = numel(report.by_relation_type_pair);
            end
            i = pairIdx(key);
            report.by_relation_type_pair(i).count = report.by_relation_type_pair(i).count + 1;
            if numel(report.by_relation_type_pair(i).example_ids) < 5
                report.by_relation_type_pair(i).example_ids{end+1} = did2.document.idOf(b);
            end
    end
end
if ~isempty(report.by_relation_type_pair)
    [~, order] = sort([report.by_relation_type_pair.count], 'descend');
    report.by_relation_type_pair = report.by_relation_type_pair(order);
end
end

function cls = relationClass(b)
cls = '';
if ~isstruct(b) || ~isfield(b, 'document_class') || ~isstruct(b.document_class)
    return;
end
dc = b.document_class;
names = {};
if isfield(dc, 'class_name'); names{end+1} = char(dc.class_name); end
if isfield(dc, 'superclasses') && ~isempty(dc.superclasses)
    sc = dc.superclasses;
    if iscell(sc); items = sc(:)'; else; items = num2cell(sc(:)'); end
    for k = 1:numel(items)
        if isstruct(items{k}) && isfield(items{k}, 'class_name')
            names{end+1} = char(items{k}.class_name); %#ok<AGROW>
        end
    end
end
if any(strcmp(names, 'directed_relation'))
    cls = 'directed_relation';
elseif any(strcmp(names, 'undirected_relation'))
    cls = 'undirected_relation';
end
end

function t = allowedText(r)
% what the row allows on each end that was refused
parts = {};
for v = 1:numel(r.violations)
    p = sprintf('%s: [%s]', r.violations(v).role, strjoin(r.violations(v).allowed, ', '));
    if ~any(strcmp(parts, p))
        parts{end+1} = p; %#ok<AGROW>
    end
end
t = strjoin(parts, '; ');
end
