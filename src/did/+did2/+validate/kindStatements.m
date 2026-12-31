function report = kindStatements(docs, opts)
%KINDSTATEMENTS REPORT-ONLY census of entities of a kind-defined type with no kind statement.
%
%   REPORT = did2.validate.kindStatements(DOCS) finds, among DOCS, every
%   entity whose type a kind-defining binding row names (an organism, a
%   device, a cell, a cell culture, a material entity) and that no
%   assertion in DOCS states the kind of: a current `assertion` whose
%   `entity_id` is the entity and whose variable is that row's (Species,
%   Equipment Type, cell type, culture type, material type). It QUARANTINES
%   NOTHING and raises nothing.
%
%   THE DECISION. Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [kind-defining statements]:
%   "the `subject_defining` flag becomes `kind_defining`; each flagged row
%   names the entity type whose kind it states (organism: Species; device:
%   Equipment Type; cell: cell type; cell culture: culture type; material
%   entity: material type); the writer and the corpus checks warn, never
%   refuse, on an entity of such a type with no kind statement;
%   Developmental Stage is unflagged". VH-Lab/DID-matlab#747.
%
%   BOTH SPELLINGS. A binding_registry_meta.json subject_statement_bindings
%   row is kind-defining when its `kind_defining` is true, or, on a row with
%   no `kind_defining` (a registry before Waltham-Data-Science/did-schema
%   #710), when its `subject_defining` is true. The entity type is the
%   row's `kind_of`, an entity_type_bindings `handle`; a row with no
%   `kind_of` takes the type the decision names for its variable, by node
%   (NCIT:C45293 Species: organism; NCIT:C178920 Equipment Type: device;
%   EFO:0000324 cell type: cell; EMPTY:0000357 culture type: culture;
%   EMPTY:0000354 material type: material). A flagged row with no `kind_of`
%   and none of these variables (the old registry's Developmental Stage) is
%   listed in `skipped` and not read; a handle no entity_type_bindings row
%   has is listed in `unresolved`. An entity's type is matched by node.
%
%   DOCS: did2.document objects or body structs (cell or array).
%   Options:
%     'SchemaCache'  a did2.schema.cache ([] = did2.schema.cache.shared()),
%                    or any struct with a `bindingRegistry`
%
%   REPORT, denominator first:
%     docs_inspected, docs_unreadable   every document handed in
%     entities_inspected                of those, `entity` documents
%     assertions_inspected              of those, `assertion` documents
%     registry_rows                     subject_statement_bindings rows read
%     kind_rows                         the kind rows read (by_type's rows)
%     flag                              the spelling: 'kind_defining',
%                                       'subject_defining', 'both', 'none'
%     kind_defined                      entities of a type a kind row names
%     missing_total                     of those, with no kind statement
%     by_type                           struct array, one per kind row:
%                                       {entity_type (handle), node,
%                                       variable ({node, name}), inspected,
%                                       missing, missing_ids (every one)}
%     skipped, unresolved               see BOTH SPELLINGS
%     registry_unavailable              true when no registry, or no kind
%                                       row, could be read: every count past
%                                       docs_inspected is then NOT MEASURED
%
%   See also did2.validate.entityRequires.

arguments
    docs
    opts.SchemaCache = []
end

report = struct( ...
    'docs_inspected',       0, ...
    'docs_unreadable',      0, ...
    'entities_inspected',   0, ...
    'assertions_inspected', 0, ...
    'registry_rows',        0, ...
    'kind_rows',            0, ...
    'flag',                 'none', ...
    'kind_defined',         0, ...
    'missing_total',        0, ...
    'by_type',              struct('entity_type', {}, 'node', {}, 'variable', {}, ...
                                   'inspected', {}, 'missing', {}, 'missing_ids', {}), ...
    'skipped',              {{}}, ...
    'unresolved',           {{}}, ...
    'registry_unavailable', false);

[bodies, unreadable] = vBodies(docs);   % shared: +did2/+validate/private
report.docs_inspected = numel(bodies) + unreadable;
report.docs_unreadable = unreadable;

[kinds, report] = kindRows(opts.SchemaCache, report);
if isempty(kinds)
    report.registry_unavailable = true;
    return;
end
report.by_type = kinds;
report.kind_rows = numel(kinds);
nodeIdx = containers.Map('KeyType', 'char', 'ValueType', 'any');   % type node -> kind rows
for k = 1:numel(kinds)
    n = lower(kinds(k).node);
    if isKey(nodeIdx, n)
        nodeIdx(n) = [nodeIdx(n), k];
    else
        nodeIdx(n) = k;
    end
end

% the kind statements: entity id + variable node, from every current assertion
stated = containers.Map('KeyType', 'char', 'ValueType', 'logical');
entities = {};
for k = 1:numel(bodies)
    b = bodies{k};
    if ~isstruct(b) || ~isscalar(b) || ~isfield(b, 'document_class')
        continue;
    end
    chain = chainOf(b);
    if any(strcmp(chain, 'entity'))
        report.entities_inspected = report.entities_inspected + 1;
        entities{end+1} = b; %#ok<AGROW>
    elseif any(strcmp(chain, 'assertion'))
        report.assertions_inspected = report.assertions_inspected + 1;
        if isRetracted(b) || ~isfield(b, 'variable') || ~isstruct(b.variable) ...
                || ~isfield(b.variable, 'node')
            continue;
        end
        v = lower(strtrim(char(b.variable.node)));
        for t = edgeTargets(b, 'entity_id')
            stated([t{1} '|' v]) = true;
        end
    end
end

for k = 1:numel(entities)
    b = entities{k};
    et = did2.document.entityTypeOf(b);
    if ~isstruct(et) || ~isfield(et, 'node') || isRetracted(b)
        continue;
    end
    n = lower(strtrim(char(et.node)));
    if isempty(n) || ~isKey(nodeIdx, n)
        continue;
    end
    report.kind_defined = report.kind_defined + 1;
    id = did2.document.idOf(b);
    for r = nodeIdx(n)
        report.by_type(r).inspected = report.by_type(r).inspected + 1;
        if isKey(stated, [id '|' lower(report.by_type(r).variable.node)])
            continue;
        end
        report.by_type(r).missing = report.by_type(r).missing + 1;
        report.by_type(r).missing_ids{end+1} = id;
        report.missing_total = report.missing_total + 1;
    end
end
end

% ---------------------------------------------------------------------------

function [kinds, report] = kindRows(cache, report)
kinds = struct('entity_type', {}, 'node', {}, 'variable', {}, ...
    'inspected', {}, 'missing', {}, 'missing_ids', {});
try
    if isempty(cache); cache = did2.schema.cache.shared(); end
    reg = cache.bindingRegistry;
catch
    return;
end
rows = listRows(reg, 'subject_statement_bindings');
types = listRows(reg, 'entity_type_bindings');
report.registry_rows = numel(rows);
spellings = {};
for k = 1:numel(rows)
    r = rows{k};
    if ~isstruct(r) || ~isfield(r, 'variable') || ~isstruct(r.variable)
        continue;
    end
    if isfield(r, 'kind_defining') && ~isempty(r.kind_defining)
        flag = 'kind_defining';
        on = isTrue(r.kind_defining);
    elseif isfield(r, 'subject_defining') && ~isempty(r.subject_defining)
        flag = 'subject_defining';
        on = isTrue(r.subject_defining);
    else
        on = false;
    end
    if ~on
        continue;
    end
    spellings{end+1} = flag; %#ok<AGROW>
    v = struct('node', strtrim(textOf(r.variable, 'node')), 'name', strtrim(textOf(r.variable, 'name')));
    handle = strtrim(textOf(r, 'kind_of'));
    if isempty(handle)
        handle = defaultHandle(v.node);
    end
    if isempty(handle)
        report.skipped{end+1} = v.name;
        continue;
    end
    node = typeNode(types, handle);
    if isempty(node)
        report.unresolved{end+1} = [v.name ' -> ' handle];
        continue;
    end
    kinds(end+1) = struct('entity_type', handle, 'node', node, 'variable', v, ...
        'inspected', 0, 'missing', 0, 'missing_ids', {{}}); %#ok<AGROW>
end
spellings = unique(spellings);
if isscalar(spellings)
    report.flag = spellings{1};
elseif numel(spellings) > 1
    report.flag = 'both';
end
end

function h = defaultHandle(node)
% the entity type the decision names for a kind variable, by its node, for a
% row that gives no `kind_of` (a registry before did-schema#710)
table = {'NCIT:C45293', 'organism'; 'NCIT:C178920', 'device'; 'EFO:0000324', 'cell'; ...
    'EMPTY:0000357', 'culture'; 'EMPTY:0000354', 'material'};
h = '';
at = find(strcmpi(table(:, 1), node), 1);
if ~isempty(at)
    h = table{at, 2};
end
end

function n = typeNode(types, handle)
n = '';
for k = 1:numel(types)
    t = types{k};
    if isstruct(t) && strcmp(strtrim(textOf(t, 'handle')), handle)
        n = strtrim(textOf(t, 'node'));
        return;
    end
end
end

function rows = listRows(reg, list)
rows = {};
if ~isstruct(reg) || ~isfield(reg, list) || isempty(reg.(list))
    return;
end
rows = reg.(list);
if isstruct(rows)
    rows = num2cell(rows);
end
rows = reshape(rows, 1, []);
end

function c = chainOf(b)
c = {};
dc = b.document_class;
if ~isstruct(dc) || ~isscalar(dc) || ~isfield(dc, 'class_name')
    return;
end
c = {char(dc.class_name)};
if isfield(dc, 'superclasses') && ~isempty(dc.superclasses)
    sc = dc.superclasses;
    if iscell(sc)
        sc = [sc{:}];
    end
    for k = 1:numel(sc)
        if isfield(sc(k), 'class_name')
            c{end+1} = char(sc(k).class_name); %#ok<AGROW>
        end
    end
end
end

function t = edgeTargets(b, name)
% the targets of B's depends_on entries named NAME (`value`, or
% `document_id` as the v2 writer spells it)
t = {};
if ~isfield(b, 'depends_on') || isempty(b.depends_on)
    return;
end
d = b.depends_on;
if iscell(d)
    d = [d{:}];
end
for k = 1:numel(d)
    if ~isfield(d(k), 'name') || ~strcmp(char(d(k).name), name)
        continue;
    end
    if isfield(d(k), 'value') && ~isempty(d(k).value)
        t{end+1} = char(d(k).value); %#ok<AGROW>
    elseif isfield(d(k), 'document_id') && ~isempty(d(k).document_id)
        t{end+1} = char(d(k).document_id); %#ok<AGROW>
    end
end
end

function tf = isRetracted(b)
tf = isfield(b, 'retracted') && ~isempty(b.retracted) && isTrue(b.retracted);
end

function t = textOf(s, f)
t = '';
if isstruct(s) && isfield(s, f) && (ischar(s.(f)) || (isstring(s.(f)) && isscalar(s.(f))))
    t = char(s.(f));
end
end

function tf = isTrue(x)
tf = (islogical(x) || isnumeric(x)) && isscalar(x) && logical(x);
end
