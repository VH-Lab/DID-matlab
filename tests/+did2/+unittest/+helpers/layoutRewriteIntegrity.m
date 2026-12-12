function r = layoutRewriteIntegrity(migrated, cache)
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
%   THE REWRITE MEASURED. On a NESTED loaded schema (did-schema main) every
%   v2 document is rewritten to the flat layout by
%   did2.unittest.helpers.flatDocument (every block's fields at the top
%   level, the envelope kept), and the flat document is put back into the
%   blocks the nested schema's class chain and value kind declare
%   (unflatten, below). Measured per document: the id, the class and the
%   depends_on list are the same after the rewrite; the round trip gives the
%   original back (isequaln, empty blocks ignored on both sides: a block
%   with no fields carries nothing). A document stamped did_v1 is carried
%   nested and not rewritten ([no nested v2; layout switch is temporary],
%   Jess Haley, 2026-12-01); it is counted, and its id still resolves edges.
%   On a FLAT loaded schema (the switch) the migration wrote the documents
%   flat and there is no nested twin to compare: the rewrite and the round
%   trip are NOT MEASURED (said, never zero), and the per-class counts and
%   edge resolution are measured on the flat set alone.
%
%   EDGES. Every depends_on entry with a non-empty target (its `value`, or
%   `document_id`) resolves when the target is the id of a document in
%   MIGRATED (v2 or carried v1). Counted on both sides of the rewrite; an
%   edge that does not resolve before the rewrite is the migration's, not
%   the rewrite's, and the two counts are reported side by side.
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
flatSchema = cache.isFlat();

r = struct();
r.documents_inspected = n;
r.unreadable = unreadable;
r.carried_v1 = sum(isV1);
r.v2_documents = numel(v2);
if flatSchema
    r.layout = 'flat';
else
    r.layout = 'nested';
end

% ---- the ids every edge may resolve to -------------------------------------
ids = cellfun(@(d) char(did2.document.idOf(d)), docs, 'UniformOutput', false);
idSet = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(ids)
    if ~isempty(ids{k}); idSet(ids{k}) = true; end
end

if flatSchema
    nestedV2 = {};
    flatV2 = v2;
    r.rewrite = struct('not_measured', ['the loaded schema is flat: the migration ' ...
        'wrote the documents flat and there is no nested twin to compare']);
    r.round_trip = struct('not_measured', ['the loaded schema is flat: there is ' ...
        'no nested schema to put the documents back into ([no nested v2; ' ...
        'layout switch is temporary])']);
else
    nestedV2 = v2;
    flatV2 = cell(1, numel(v2));
    rw = struct('rewritten', 0, 'flatten_failed', 0, 'id_changed', 0, ...
        'class_changed', 0, 'edges_changed', 0, 'sample', {{}});
    rt = struct('compared', 0, 'equal', 0, 'differ', 0, 'sample', {{}});
    for k = 1:numel(v2)
        d = v2{k};
        try
            f = did2.unittest.helpers.flatDocument(d, cache);
        catch err
            rw.flatten_failed = rw.flatten_failed + 1;
            rw.sample = addSample(rw.sample, d, ['flatten: ' err.message]);
            flatV2{k} = [];
            continue;
        end
        rw.rewritten = rw.rewritten + 1;
        flatV2{k} = f;
        if ~strcmp(char(did2.document.idOf(f)), char(did2.document.idOf(d)))
            rw.id_changed = rw.id_changed + 1;
            rw.sample = addSample(rw.sample, d, 'id changed');
        end
        if ~isequaln(f.document_class, d.document_class)
            rw.class_changed = rw.class_changed + 1;
            rw.sample = addSample(rw.sample, d, 'document_class changed');
        end
        if ~isequaln(fieldOr(f, 'depends_on'), fieldOr(d, 'depends_on'))
            rw.edges_changed = rw.edges_changed + 1;
            rw.sample = addSample(rw.sample, d, 'depends_on changed');
        end
        rt.compared = rt.compared + 1;
        try
            back = unflatten(f, cache);
            [same, why] = sameDocument(back, d);
        catch err
            same = false;
            why = ['unflatten: ' err.message];
        end
        if same
            rt.equal = rt.equal + 1;
        else
            rt.differ = rt.differ + 1;
            rt.sample = addSample(rt.sample, d, why);
        end
    end
    flatV2 = flatV2(~cellfun(@isempty, flatV2));
    r.rewrite = rw;
    r.round_trip = rt;
end

% ---- documents per class, before and after ----------------------------------
before = classCounts(nestedV2);
after = classCounts(flatV2);
cc = struct();
if flatSchema
    cc.before = struct('not_measured', 'no nested twin on a flat schema');
else
    cc.before = before;
end
cc.after = after;
cc.match = ~flatSchema && isequal(sortedPairs(before), sortedPairs(after));
if flatSchema
    cc = rmfield(cc, 'match');
    cc.match_not_measured = 'no nested twin on a flat schema';
end
r.class_counts = cc;

% ---- every edge resolves ----------------------------------------------------
e = struct();
if ~flatSchema
    e.before = edgeCensus(nestedV2, idSet);
end
e.after = edgeCensus(flatV2, idSet);
r.edges = e;
end

% =============================================================================

function n = unflatten(f, cache)
% the flat document F put back into the blocks its class chain and listed
% superclasses (the value kind) declare on CACHE's (nested) schema
n = struct();
for env = {'document_class', 'depends_on'}
    if isfield(f, env{1}); n.(env{1}) = f.(env{1}); end
end
className = char(f.document_class.class_name);
blocks = reshape(cache.classChain(className), 1, []);
if isfield(f.document_class, 'superclasses') && ~isempty(f.document_class.superclasses)
    sc = f.document_class.superclasses;
    if isstruct(sc); sc = num2cell(sc); end
    for k = 1:numel(sc)
        if isstruct(sc{k}) && isfield(sc{k}, 'class_name')
            name = char(sc{k}.class_name);
            if ~any(strcmp(blocks, name)) && cache.hasClass(name)
                blocks{end+1} = name; %#ok<AGROW>
            end
        end
    end
end
envelope = {'document_class', 'depends_on', 'files', 'file'};
placed = envelope;
for b = blocks
    own = cache.ownFields(b{1});
    blk = struct();
    for j = 1:numel(own)
        if ~isstruct(own{j}) || ~isfield(own{j}, 'name'); continue; end
        name = char(own{j}.name);
        if isfield(f, name)
            blk.(name) = f.(name);
            placed{end+1} = name; %#ok<AGROW>
        end
    end
    n.(b{1}) = blk;
end
for env = {'files', 'file'}
    if isfield(f, env{1}); n.(env{1}) = f.(env{1}); end
end
left = setdiff(fieldnames(f), placed);
if ~isempty(left)
    % a field no block of the chain declares cannot go back: the round trip
    % differs, and says which
    n.unplaced_fields__ = left;
end
end

function [same, why] = sameDocument(a, b)
a = dropEmptyBlocks(a);
b = dropEmptyBlocks(b);
same = isequaln(a, b);
why = '';
if same
    return;
end
fa = fieldnames(a);
fb = fieldnames(b);
onlyA = setdiff(fa, fb);
onlyB = setdiff(fb, fa);
if ~isempty(onlyA) || ~isempty(onlyB)
    why = sprintf('blocks only after the round trip: {%s}; only before: {%s}', ...
        strjoin(onlyA, ', '), strjoin(onlyB, ', '));
    return;
end
for k = 1:numel(fa)
    if ~isequaln(a.(fa{k}), b.(fa{k}))
        why = sprintf('block "%s" differs', fa{k});
        return;
    end
end
end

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

function p = sortedPairs(c)
if isempty(c)
    p = {};
    return;
end
[~, o] = sort({c.class_name});
c = c(o);
p = [{c.class_name}; {c.count}];
end

function e = edgeCensus(docs, idSet)
e = struct('documents', numel(docs), 'edges', 0, 'empty_targets', 0, ...
    'resolved', 0, 'unresolved', 0, 'unreadable', 0, 'sample', {{}});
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
