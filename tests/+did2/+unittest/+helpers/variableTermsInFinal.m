function rep = variableTermsInFinal(docs, ix)
%VARIABLETERMSINFINAL Every variable term in a run's final documents, against the term registry.
%
%   REP = did2.unittest.helpers.variableTermsInFinal(DOCS, IX) walks DOCS, a
%   run's FINAL documents (did2.document, struct or cell of either), and reads
%   every variable term at every BOUND `variable` slot of V_eta. The eleven
%   slots are the `variable` fields of did-schema `schemas/did_v2/` that carry
%   a `binding` (read from the class files, 2026-11-30):
%     statement.variable
%     statement.conditions[].variable
%     directed_relation.conditions[].variable
%     data_body.conditions[].variable
%     data_body.compression.parameters[].variable
%     data.covariates[].variable
%     method.parameters[].variable                       (a `method` document)
%     interaction.method.parameters[].variable
%     migration.method.parameters[].variable
%     relation.method.parameters[].variable
%     clock_alignment_configuration.method.parameters[].variable
%   A `<...>method.parameters[].variable` at any other path is read too (it is
%   the same entry shape) and gets a row of its own. The fit-model variables
%   (`model_fit` independent_variables / dependent_variable / coefficients /
%   constraints) are UNBOUND by design and are not read.
%
%   It is the instrument for did-schema #89 / [variable terms registered before
%   required]; [every variable slot measured before required] (Jess Haley,
%   2026-11-30, did-schema did_v2_go_forward_class_audit.md) is why every bound
%   slot is read, not only statement.variable and the method parameters: a
%   corpus's variable bindings switch to required once every slot is measured
%   and it reads 0 unregistered.
%
%   IX is a did2.schema.termIndex ([] = the shared schema cache's).
%
%   EITHER LAYOUT. A flat v2 document (did-schema #414: a class's fields at
%   the top level, `id` there too, no `base` block) is read at the nested
%   paths above: each top-level field is put back under the block that holds
%   it on a nested body (did2.schema.cache/resolvePlacement of the document's
%   class, on the shared schema), so one corpus reads the same slots on
%   either schema. A did_v1 document and a class the schema does not hold are
%   read as they are.
%
%   A variable is UNREGISTERED when its node is not empty and the registry holds
%   no term with that node (did2.schema.termIndex byNode, compared by
%   did2.schema.curieKey). A variable with an EMPTY node (no `node` field, an
%   empty one, or a variable that is not a {node, name} struct) is counted as
%   `empty_node` and NOT as unregistered: it has no node to look up. The two
%   counts are disjoint.
%
%   REP fields:
%     registry_present  false when the schema in use has no term registry;
%                       then `unregistered` was not measured
%     docs_walked       the final documents read (THE DENOMINATOR)
%     docs_unread       documents that could not be read as a struct
%     variables_read    variable terms read, all slots (the second denominator)
%     empty_node        of those, how many have an empty node
%     unregistered      of those, how many have a node the registry lacks
%     offenders         struct array {name, node, kind, count}, one per
%                       distinct (name, node) that is empty-node or
%                       unregistered; kind is 'empty node' or 'unregistered'
%     slots             struct array, one row per slot, the eleven declared
%                       slots first and always present (a slot nothing carries
%                       reads 0 entries: NOT MEASURED, not "0 unregistered"):
%                         slot          the slot, as listed above
%                         block_docs    documents carrying the slot's class
%                                       block (`statement`, `data_body`, ...)
%                         docs          documents with >= 1 entry at the slot
%                         entries       variable terms read at the slot
%                         empty_node    of those, empty node
%                         unregistered  of those, a node the registry lacks
%                       The slots' entries sum to variables_read.
%
%   REPORT ONLY; it asserts nothing.

arguments
    docs
    ix = []   % a did2.schema.termIndex, or [] for the shared cache's
end

if isempty(ix)
    ix = did2.schema.termIndex();
end
rep = struct('registry_present', logical(ix.present), 'docs_walked', 0, ...
    'docs_unread', 0, 'variables_read', 0, 'empty_node', 0, 'unregistered', 0, ...
    'offenders', struct('name', {}, 'node', {}, 'kind', {}, 'count', {}), ...
    'slots', struct('slot', {}, 'block_docs', {}, 'docs', {}, 'entries', {}, ...
    'empty_node', {}, 'unregistered', {}));
decl = declaredSlots();
for k = 1:size(decl, 1)
    rep.slots(k) = newSlot(decl{k, 2});
end
if isa(docs, 'did2.document') || isstruct(docs)
    docs = num2cell(docs(:));
end
off = containers.Map('KeyType', 'char', 'ValueType', 'any');
placed = containers.Map('KeyType', 'char', 'ValueType', 'any');   % class -> field -> block
cache = [];
try
    c = did2.schema.cache.shared();
    if c.isFlat()
        cache = c;
    end
catch
end
for d = 1:numel(docs)
    s = docs{d};
    try
        if isa(s, 'did2.document')
            s = s.toStruct();
        end
    catch
        rep.docs_unread = rep.docs_unread + 1;
        continue;
    end
    if ~isstruct(s)
        rep.docs_unread = rep.docs_unread + 1;
        continue;
    end
    rep.docs_walked = rep.docs_walked + 1;
    [s, placed] = nestedView(s, cache, placed);
    top = fieldnames(s);
    for k = 1:size(decl, 1)
        if any(strcmp(top, decl{k, 3}))
            rep.slots(k).block_docs = rep.slots(k).block_docs + 1;
        end
    end
    vars = {};
    paths = {};
    [vars, paths] = collect(s, '', vars, paths);
    seen = false(1, numel(rep.slots));
    for v = 1:numel(vars)
        [name, node] = termOf(vars{v});
        si = slotIndex(paths{v}, decl);
        if si == 0
            % a method.parameters path outside the declared list: its own row
            lbl = labelOf(paths{v});
            si = find(strcmp({rep.slots.slot}, lbl), 1);
            if isempty(si)
                rep.slots(end+1) = newSlot(lbl);
                seen(end+1) = false; %#ok<AGROW>
                si = numel(rep.slots);
            end
        end
        if ~seen(si)
            rep.slots(si).docs = rep.slots(si).docs + 1;
            seen(si) = true;
        end
        rep.variables_read = rep.variables_read + 1;
        rep.slots(si).entries = rep.slots(si).entries + 1;
        if isempty(node)
            rep.empty_node = rep.empty_node + 1;
            rep.slots(si).empty_node = rep.slots(si).empty_node + 1;
            kind = 'empty node';
        elseif rep.registry_present && ~isKey(ix.byNode, did2.schema.curieKey(node))
            rep.unregistered = rep.unregistered + 1;
            rep.slots(si).unregistered = rep.slots(si).unregistered + 1;
            kind = 'unregistered';
        else
            continue;
        end
        k = sprintf('%s|%s|%s', kind, name, node);
        if isKey(off, k)
            e = off(k);
            e.count = e.count + 1;
        else
            e = struct('name', name, 'node', node, 'kind', kind, 'count', 1);
        end
        off(k) = e;
    end
end
if off.Count > 0
    vals = values(off);
    rep.offenders = [vals{:}];
end
end

function [s, placed] = nestedView(s, cache, placed)
% a flat v2 document read at its nested paths: each top-level field under the
% block that holds it on a nested body, for the document's class and every
% class it lists in document_class.superclasses (the value-kind mixins and
% `data` are listed there, not reached from the class itself); every block
% those classes contribute is present, as on a nested body, so the per-slot
% `block docs` denominators match. Anything else is returned as it is.
if isempty(cache) || ~isstruct(s) || ~isscalar(s) || isfield(s, 'base') ...
        || ~isfield(s, 'id') || ~isfield(s, 'document_class') ...
        || did2.schema.isV1Stamp(s, 'Explicit', true)
    return;
end
classes = {char(s.document_class.class_name)};
if isfield(s.document_class, 'superclasses')
    sc = s.document_class.superclasses;
    if isstruct(sc); sc = num2cell(sc); end
    for k = 1:numel(sc)
        if isstruct(sc{k}) && isfield(sc{k}, 'class_name')
            classes{end+1} = char(sc{k}.class_name); %#ok<AGROW>
        end
    end
end
blockOfField = containers.Map('KeyType', 'char', 'ValueType', 'char');
blocks = {};
for c = 1:numel(classes)
    if ~isKey(placed, classes{c})
        placed(classes{c}) = placementOf(cache, classes{c});
    end
    pl = placed(classes{c});
    blocks = [blocks, pl.blocks]; %#ok<AGROW>
    f = pl.fields.keys();
    for k = 1:numel(f)
        if ~isKey(blockOfField, f{k})
            blockOfField(f{k}) = pl.fields(f{k});
        end
    end
end
if blockOfField.Count == 0
    return;
end
envelope = {'document_class', 'depends_on', 'files', 'file'};
out = struct();
f = fieldnames(s);
for k = 1:numel(f)
    if ~any(strcmp(f{k}, envelope)) && isKey(blockOfField, f{k})
        blk = blockOfField(f{k});
        if ~isfield(out, blk) || isstruct(out.(blk))
            out.(blk).(f{k}) = s.(f{k});
            continue;
        end
    end
    if ~isfield(out, f{k})
        out.(f{k}) = s.(f{k});
    end
end
blocks = unique(blocks, 'stable');
for b = 1:numel(blocks)
    if ~isfield(out, blocks{b})
        out.(blocks{b}) = struct();
    end
end
s = out;
end

function pl = placementOf(cache, cls)
% field -> nested block, and the blocks CLS contributes ({} for a class the
% schema does not hold)
pl = struct('fields', containers.Map('KeyType', 'char', 'ValueType', 'char'), ...
    'blocks', {{}});
try
    info = cache.resolvePlacement(cls);
    names = info.fieldsByBlock.keys();
    for b = 1:numel(names)
        e = info.fieldsByBlock(names{b});
        for k = 1:numel(e)
            pl.fields(char(e(k).fieldDef.name)) = names{b};
        end
    end
    pl.blocks = reshape(cellstr(info.blocksContributed), 1, []);
catch
end
end

function [vars, paths] = collect(x, path, vars, paths)
% Every value at a variable path, one cell per element, with the path it was
% read at (field names joined by '.', array indices dropped).
if iscell(x)
    for c = 1:numel(x)
        [vars, paths] = collect(x{c}, path, vars, paths);
    end
    return;
end
if ~isstruct(x)
    return;
end
f = fieldnames(x);
for e = 1:numel(x)
    for j = 1:numel(f)
        if isempty(path)
            p = f{j};
        else
            p = [path '.' f{j}];
        end
        v = x(e).(f{j});
        if strcmp(f{j}, 'variable') && isVariablePath(p)
            if iscell(v)
                got = reshape(v, 1, []);
            elseif isstruct(v) && ~isempty(v)
                got = reshape(num2cell(v), 1, []);
            else
                got = {v};
            end
            vars = [vars, got]; %#ok<AGROW>
            paths = [paths, repmat({p}, 1, numel(got))]; %#ok<AGROW>
            continue;
        end
        if isstruct(v) || iscell(v)
            [vars, paths] = collect(v, p, vars, paths);
        end
    end
end
end

function d = declaredSlots()
% {path as collect joins it, slot label, class block} for the eleven bound
% `variable` fields of did-schema schemas/did_v2/ ([every variable slot
% measured before required]).
d = { ...
    'statement.variable',                      'statement.variable',                        'statement'; ...
    'statement.conditions.variable',           'statement.conditions[].variable',           'statement'; ...
    'directed_relation.conditions.variable',   'directed_relation.conditions[].variable',   'directed_relation'; ...
    'data_body.conditions.variable',           'data_body.conditions[].variable',           'data_body'; ...
    'data_body.compression.parameters.variable', 'data_body.compression.parameters[].variable', 'data_body'; ...
    'data.covariates.variable',                'data.covariates[].variable',                'data'; ...
    'method.parameters.variable',              'method.parameters[].variable',              'method'; ...
    'interaction.method.parameters.variable',  'interaction.method.parameters[].variable',  'interaction'; ...
    'migration.method.parameters.variable',    'migration.method.parameters[].variable',    'migration'; ...
    'relation.method.parameters.variable',     'relation.method.parameters[].variable',     'relation'; ...
    'clock_alignment_configuration.method.parameters.variable', ...
        'clock_alignment_configuration.method.parameters[].variable', 'clock_alignment_configuration'};
end

function r = newSlot(label)
r = struct('slot', label, 'block_docs', 0, 'docs', 0, 'entries', 0, ...
    'empty_node', 0, 'unregistered', 0);
end

function i = slotIndex(p, decl)
i = find(strcmp(decl(:, 1), p), 1);
if isempty(i)
    i = 0;
end
end

function lbl = labelOf(p)
lbl = regexprep(p, '\.parameters\.variable$', '.parameters[].variable');
end

function tf = isVariablePath(p)
d = declaredSlots();
tf = any(strcmp(p, d(:, 1))) ...
    || ~isempty(regexp(p, '(^|\.)method\.parameters\.variable$', 'once'));
end

function [name, node] = termOf(v)
name = '';
node = '';
if isstruct(v) && isscalar(v)
    if isfield(v, 'name') && (ischar(v.name) || isstring(v.name)) && ~isempty(v.name)
        name = strtrim(char(v.name));
    end
    if isfield(v, 'node') && (ischar(v.node) || isstring(v.node)) && ~isempty(v.node)
        node = strtrim(char(v.node));
    end
elseif (ischar(v) || isstring(v)) && ~isempty(v)
    name = strtrim(char(v));
end
end
