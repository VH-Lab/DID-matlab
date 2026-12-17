function r = layoutRewriteIntegrity(migrated, cache, contextIds)
%LAYOUTREWRITEINTEGRITY Integrity of the nested-to-flat rewrite over a
%   migrated document set. REPORT-ONLY: it never throws on what it finds and
%   fails nothing.
%
%   R = did2.unittest.helpers.layoutRewriteIntegrity(MIGRATED) reads the
%   documents MIGRATED (a cell of did2.document or structs, a corpus run's
%   result.migrated) on the loaded schema (did2.schema.cache.shared, or
%   CACHE when given) and measures the acceptance item "Integrity check of
%   the rewrite" of did-schema #414 (under Decided by Jess Haley, 2026-11-30
%   [flat document layout is the target], did-schema docs/plans/
%   did_v2_go_forward_class_audit.md: "an integrity check of the rewrite"):
%   `id`s and edges unchanged; the same count of documents per class before
%   and after; every edge resolves; a round trip back to the old layout.
%
%   NO REWRITE. Every v2 document is flat ([no nested v2; layout switch is
%   temporary], Jess Haley, 2026-12-01: "documents will either be v1 nested
%   or v2 flat"; Q13, flattening migrated databases, is moot): the migration
%   writes the documents flat and there is no nested twin to compare, so the
%   rewrite and the round trip are NOT MEASURED (said, never zero), and the
%   per-class counts and edge resolution are measured on the flat set. A
%   document stamped did_v1 is carried nested; it is counted, and its id
%   still resolves edges. Until 2026-12-12 a nested loaded schema had its
%   documents rewritten and compared here; that layout's code is removed.
%
%   EDGES. Every depends_on entry with a non-empty target (its `value`, or
%   `document_id`) resolves when the target is the id of a document in
%   MIGRATED (v2 or carried v1). R = ...(MIGRATED, CACHE, CONTEXTIDS) also
%   names ids held by ANOTHER SHARD of a sharded corpus run (the session
%   context; did2.convert.v1_to_v2 result.session_context.session_ids): an
%   edge to one is counted `context_resolved`, neither resolved nor
%   unresolved. 0 when none is given.
%
%   R's fields, denominators first: documents_inspected, unreadable,
%   carried_v1, v2_documents, layout, then rewrite (struct, or a
%   not_measured reason), class_counts, edges, round_trip. Each `sample`
%   lists at most 10 cases.
%
%   UNVERIFIED when written: no MATLAB where it was written; the corpus
%   workflow's run is its first.
%
%   See also did2.unittest.helpers.flatDocument, did2.validate.references.
if nargin < 2 || isempty(cache)
    cache = did2.schema.cache.shared();
end
if nargin < 3
    contextIds = {};
end
if ~iscell(migrated)
    migrated = num2cell(migrated);
end
n = numel(migrated);
docs = cell(1, n);
unreadable = 0;
for k = 1:n
    d = migrated{k};
    if isa(d, 'did2.document')
        d = d.toStruct();
    end
    if ~isstruct(d) || ~isscalar(d) || ~isfield(d, 'document_class')
        unreadable = unreadable + 1;
        d = [];
    end
    docs{k} = d;
end
docs = docs(~cellfun(@isempty, docs));
isV1 = cellfun(@(d) did2.schema.isV1Stamp(d, 'Explicit', true), docs);
v2 = docs(~isV1);

r = struct();
r.documents_inspected = n;
r.unreadable = unreadable;
r.carried_v1 = sum(isV1);
r.v2_documents = numel(v2);
r.layout = 'flat';

% ---- the ids every edge may resolve to -------------------------------------
ids = cellfun(@(d) char(did2.document.idOf(d)), docs, 'UniformOutput', false);
idSet = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(ids)
    if ~isempty(ids{k}); idSet(ids{k}) = true; end
end

flatV2 = v2;
r.rewrite = struct('not_measured', ['every v2 document is flat: the migration ' ...
    'wrote the documents flat and there is no nested twin to compare']);
r.round_trip = struct('not_measured', ['every v2 document is flat: there is ' ...
    'no nested schema to put the documents back into ([no nested v2; ' ...
    'layout switch is temporary])']);

% ---- documents per class ----------------------------------------------------
cc = struct();
cc.before = struct('not_measured', 'no nested twin: every v2 document is flat');
cc.after = classCounts(flatV2);
cc.match_not_measured = 'no nested twin: every v2 document is flat';
r.class_counts = cc;

% ---- every edge resolves ----------------------------------------------------
e = struct();
ctxSet = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(contextIds)
    if ~isempty(contextIds{k}); ctxSet(char(contextIds{k})) = true; end
end
e.after = edgeCensus(flatV2, idSet, ctxSet);
r.edges = e;
end

% =============================================================================

function s = dropEmptyBlocks(s)
names = fieldnames(s);
for k = 1:numel(names)
    v = s.(names{k});
    if isstruct(v) && isscalar(v) && isempty(fieldnames(v))
        s = rmfield(s, names{k});
    end
end
end

function c = classCounts(docs)
% class name -> count, as a struct array {class_name, count}
c = struct('class_name', {}, 'count', {});
if isempty(docs)
    return;
end
names = cellfun(@(d) char(d.document_class.class_name), docs, 'UniformOutput', false);
[u, ~, j] = unique(names);
counts = accumarray(j(:), 1, [numel(u) 1]);
c = struct('class_name', reshape(u, 1, []), 'count', reshape(num2cell(counts), 1, []));
end

function e = edgeCensus(docs, idSet, ctxSet)
e = struct('documents', numel(docs), 'edges', 0, 'empty_targets', 0, ...
    'resolved', 0, 'context_resolved', 0, 'unresolved', 0, 'unreadable', 0, ...
    'sample', {{}});
for k = 1:numel(docs)
    d = docs{k};
    deps = fieldOr(d, 'depends_on');
    if isempty(deps); continue; end
    if isstruct(deps); deps = num2cell(deps); end
    for j = 1:numel(deps)
        x = deps{j};
        e.edges = e.edges + 1;
        t = '';
        if isstruct(x) && isfield(x, 'document_id') && ~isempty(x.document_id)
            t = x.document_id;
        elseif isstruct(x) && isfield(x, 'value')
            t = x.value;
        end
        if isstring(t) && isscalar(t); t = char(t); end
        if ~ischar(t)
            e.unreadable = e.unreadable + 1;
            continue;
        end
        if isempty(t)
            e.empty_targets = e.empty_targets + 1;
        elseif isKey(idSet, t)
            e.resolved = e.resolved + 1;
        elseif isKey(ctxSet, t)
            e.context_resolved = e.context_resolved + 1;   % another shard holds it
        else
            e.unresolved = e.unresolved + 1;
            e.sample = addSample(e.sample, d, sprintf('%s -> %s', char(fieldOr(x, 'name')), t));
        end
    end
end
end

function v = fieldOr(s, name)
v = [];
if isstruct(s) && isfield(s, name)
    v = s.(name);
end
end

function sample = addSample(sample, d, why)
if numel(sample) >= 10
    return;
end
sample{end+1} = struct('id', char(did2.document.idOf(d)), ...
    'class_name', char(d.document_class.class_name), 'why', why);
end
