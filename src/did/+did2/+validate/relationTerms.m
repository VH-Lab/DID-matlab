function report = relationTerms(docs, opts)
%RELATIONTERMS REPORT-ONLY census of relation terms outside the bound set.
%
%   REPORT = did2.validate.relationTerms(DOCS) reads the `relation` term of
%   every directed_relation, undirected_relation and clock_alignment in DOCS
%   and counts the
%   ones a `required` binding on that field would refuse: a term outside the
%   value set did-schema generates from the `relation_bindings` rows of
%   binding_registry_meta.json for that class, or no term at all. It is the
%   count did-schema did_v2_go_forward_class_audit.md [relation binding
%   required] (Jess Haley, 2026-12-11) waits on: "the `relation` field's
%   binding becomes required once a corpus count shows nothing would be
%   refused". It QUARANTINES NOTHING and raises nothing. clock_alignment is
%   counted too (its `relation` is bound to the `clock_alignment` rows, did-schema
%   time_reference/clock_alignment.json): the same decision covers it, and its
%   binding switches only on a count of its own.
%
%   MEMBERSHIP is the rule did2.schema.cache's checkBinding applies to a
%   required binding with `values`: a term is in the set when its node equals
%   a member's node, or has the same did2.schema.curieKey (a prefix matched
%   by key, spelling or synonym, ignoring case), or, failing that, when its
%   name equals a member's name. A value with neither node nor name is
%   MISSING (did2:validation:bindingValueMissing); one that is not a term
%   shape at all (no node and no name field) is tolerated by the validator
%   and counted apart, as unreadable.
%
%   DOCS: did2.document objects or body structs (cell or array), either
%   layout (did2.document.blockOf).
%   Options:
%     'SchemaCache'  a did2.schema.cache, or a struct with `bindingRegistry`
%                    (and optionally `curieRegistry`); [] = the shared cache
%
%   REPORT, denominator first (the five relation buckets sum to
%   relations_inspected):
%     docs_inspected, docs_unreadable   every document handed in
%     relations_inspected               directed and undirected relations
%                                       and clock alignments
%     inspected_by_class                the same, per carrier class
%                                       (directed_relation,
%                                       undirected_relation, clock_alignment)
%     relations_conforming              term in its class's set
%     relations_outside_set             term present, not in the set
%     relations_missing                 no term (absent, or node and name
%                                       both blank)
%     relations_value_unreadable        the value is not a term shape
%     relations_not_measured            the registry gives no set for the
%                                       relation's class (NOT MEASURED: not
%                                       a pass, not a fail)
%     set_size_directed, set_size_undirected, set_size_clock_alignment
%                                       members of each set
%     outside_by_term                   the relations_outside_set, one row
%                                       per {class, relation_node,
%                                       relation_name, count, example_ids
%                                       (first 5)}, most first
%     missing_example_ids               the first 5 relations_missing
%     registry_unavailable              true when no registry could be read
%                                       (every relation is then NOT MEASURED)
%
%   See also did2.validate.relationEndpoints, did2.validate.relationEndpointRules.

arguments
    docs
    opts.SchemaCache = []
end

report = struct( ...
    'docs_inspected',              0, ...
    'docs_unreadable',             0, ...
    'relations_inspected',         0, ...
    'relations_conforming',        0, ...
    'relations_outside_set',       0, ...
    'relations_missing',           0, ...
    'relations_value_unreadable',  0, ...
    'relations_not_measured',      0, ...
    'set_size_directed',           0, ...
    'set_size_undirected',         0, ...
    'set_size_clock_alignment',    0, ...
    'inspected_by_class',          struct('directed_relation', 0, ...
                                          'undirected_relation', 0, ...
                                          'clock_alignment', 0), ...
    'outside_by_term',             struct('class', {}, 'relation_node', {}, ...
                                          'relation_name', {}, 'count', {}, ...
                                          'example_ids', {}), ...
    'missing_example_ids',         {{}}, ...
    'registry_unavailable',        false);

[bodies, unreadable] = vBodies(docs);
report.docs_inspected = numel(bodies) + unreadable;
report.docs_unreadable = unreadable;

[sets, curieIndex, report.registry_unavailable] = valueSets(opts.SchemaCache);
report.set_size_directed = numel(sets.directed_relation.nodes);
report.set_size_undirected = numel(sets.undirected_relation.nodes);
report.set_size_clock_alignment = numel(sets.clock_alignment.nodes);

termIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(bodies)
    b = bodies{k};
    chain = chainOf(b);
    if any(strcmp(chain, 'directed_relation'))
        cls = 'directed_relation';
    elseif any(strcmp(chain, 'undirected_relation'))
        cls = 'undirected_relation';
    elseif any(strcmp(chain, 'clock_alignment'))
        cls = 'clock_alignment';
    else
        continue;
    end
    report.relations_inspected = report.relations_inspected + 1;
    report.inspected_by_class.(cls) = report.inspected_by_class.(cls) + 1;
    vs = sets.(cls);
    if report.registry_unavailable || isempty(vs.nodes)
        report.relations_not_measured = report.relations_not_measured + 1;
        continue;
    end
    blk = did2.document.blockOf(b, cls);
    value = [];
    if isstruct(blk) && isfield(blk, 'relation')
        value = blk.relation;
    end
    [status, node, name] = classify(value, vs, curieIndex);
    switch status
        case 'conforming'
            report.relations_conforming = report.relations_conforming + 1;
        case 'unreadable'
            report.relations_value_unreadable = report.relations_value_unreadable + 1;
        case 'missing'
            report.relations_missing = report.relations_missing + 1;
            if numel(report.missing_example_ids) < 5
                report.missing_example_ids{end+1} = did2.document.idOf(b);
            end
        case 'outside'
            report.relations_outside_set = report.relations_outside_set + 1;
            key = [cls '|' node '|' name];
            if ~isKey(termIdx, key)
                report.outside_by_term(end+1) = struct('class', cls, ...
                    'relation_node', node, 'relation_name', name, 'count', 0, ...
                    'example_ids', {{}});
                termIdx(key) = numel(report.outside_by_term);
            end
            i = termIdx(key);
            report.outside_by_term(i).count = report.outside_by_term(i).count + 1;
            if numel(report.outside_by_term(i).example_ids) < 5
                report.outside_by_term(i).example_ids{end+1} = did2.document.idOf(b);
            end
    end
end
if ~isempty(report.outside_by_term)
    [~, order] = sort([report.outside_by_term.count], 'descend');
    report.outside_by_term = report.outside_by_term(order);
end
end

% ---------------------------------------------------------------------------

function [status, node, name] = classify(value, vs, curieIndex)
% checkBinding's order: read the value as terms; none -> missing; a blank
% term -> missing; a term not in the set -> outside.
node = '';
name = '';
[terms, readable] = readTerms(value);
if ~readable
    status = 'unreadable';
    return;
end
if isempty(terms)
    status = 'missing';
    return;
end
for k = 1:numel(terms)
    node = terms(k).node;
    name = terms(k).name;
    if isempty(node) && isempty(name)
        status = 'missing';
        return;
    end
    inSet = false;
    if ~isempty(node)
        inSet = any(strcmp(node, vs.nodes));
        if ~inSet
            inSet = any(strcmp(did2.schema.curieKey(node, curieIndex), vs.keys));
        end
    end
    if ~inSet && ~isempty(name)
        inSet = any(strcmp(name, vs.names));
    end
    if ~inSet
        status = 'outside';
        return;
    end
end
status = 'conforming';
end

function [terms, readable] = readTerms(value)
% did2.schema.cache's bindingTerms, which is private to the cache: a struct
% with node/name (one term per element), char or a cellstr (names only),
% an empty double (JSON []: readable, no term). An absent field reads as [].
terms = struct('node', {}, 'name', {});
readable = false;
if isstruct(value)
    if ~isfield(value, 'node') && ~isfield(value, 'name')
        return;
    end
    readable = true;
    for k = 1:numel(value)
        terms(end+1) = struct('node', textOf(value(k), 'node'), ...
            'name', textOf(value(k), 'name')); %#ok<AGROW>
    end
elseif ischar(value) || isstring(value)
    readable = true;
    items = cellstr(string(value));
    for k = 1:numel(items)
        terms(end+1) = struct('node', '', 'name', strtrim(items{k})); %#ok<AGROW>
    end
elseif iscell(value)
    if ~all(cellfun(@(c) ischar(c) || isstring(c), value(:)))
        return;
    end
    readable = true;
    for k = 1:numel(value)
        terms(end+1) = struct('node', '', 'name', strtrim(char(string(value{k})))); %#ok<AGROW>
    end
elseif isnumeric(value) && isempty(value)
    readable = true;
end
end

function [sets, ix, unavailable] = valueSets(cache)
% One set per carrier class, from relation_bindings rows whose `class` is
% that class, as did-schema validate_v_eta generates the class file's
% `values` from them. Node and name kept as written (the validator compares
% them exactly, the node also by curieKey).
empty = struct('nodes', {{}}, 'names', {{}}, 'keys', {{}});
sets = struct('directed_relation', empty, 'undirected_relation', empty, ...
    'clock_alignment', empty);
ix = [];
unavailable = false;
reg = [];
curieReg = [];
try
    if isempty(cache); cache = did2.schema.cache.shared(); end
    reg = cache.bindingRegistry;
    if isstruct(cache) && isfield(cache, 'curieRegistry')
        curieReg = cache.curieRegistry;
    elseif isobject(cache)
        curieReg = cache.curieRegistry;
    end
catch
end
if ~isstruct(reg) || ~isfield(reg, 'relation_bindings') || isempty(reg.relation_bindings)
    unavailable = true;
    return;
end
if isempty(curieReg)
    curieReg = struct();   % an index that knows no prefix: compared ignoring case
end
ix = did2.schema.curiePrefixIndex(curieReg);
rb = reg.relation_bindings;
if isstruct(rb); rb = num2cell(rb(:)'); elseif ~iscell(rb); rb = {}; end
for k = 1:numel(rb)
    r = rb{k};
    if ~isstruct(r) || ~isfield(r, 'relation') || ~isstruct(r.relation) || ~isfield(r, 'class')
        continue;
    end
    cls = strtrim(char(r.class));
    if ~isfield(sets, cls)
        continue;   % a row for a class this census does not read
    end
    n = textOf(r.relation, 'node');
    sets.(cls).nodes{end+1} = n;
    sets.(cls).names{end+1} = textOf(r.relation, 'name');
    if isempty(n)
        sets.(cls).keys{end+1} = '';
    else
        sets.(cls).keys{end+1} = did2.schema.curieKey(n, ix);
    end
end
end

function t = textOf(s, f)
t = '';
if isstruct(s) && isfield(s, f) && (ischar(s.(f)) || isstring(s.(f))) && ~isempty(s.(f))
    t = strtrim(char(s.(f)));
end
end

function names = chainOf(s)
% the class and superclass names a document declares, either layout
% (did2.document.chainNames is private to did2.document)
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
