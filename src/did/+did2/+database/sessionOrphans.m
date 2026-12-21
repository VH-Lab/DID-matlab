function report = sessionOrphans(docs, rows, kinds, units)
%SESSIONORPHANS The v2 documents that belong to no session and should.
%
%   REPORT = did2.database.sessionOrphans(DOCS, ROWS, KINDS) is the
%   integrity check of stated session membership (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-10 [dataset-level documents have no session membership]): a v2
%   document with no session membership is an ORPHAN unless its kind is one
%   of the dataset-level kinds the binding registry lists
%   (did2.database.sessionLessKinds): the dataset entity, a person, an
%   organization, funding, a publication, software, a method. Those belong
%   to the dataset, not to a session, and have no membership by design.
%
%   DOCS is the struct array deriveSessionMembership reads (id, chain, v1,
%   type, ...; sqlitedb's membershipFacts), ROWS its output (cell columns
%   session_id, document_id, via), KINDS the struct sessionLessKinds returns.
%   A document carried whole as v1 is not checked: it keeps base.session_id
%   and is checked against NDI's v1 templates.
%
%   REPORT = did2.database.sessionOrphans(DOCS, ROWS, KINDS, UNITS) also
%   reads the experimental units (deriveSessionMembership's fourth output,
%   cell columns unit_id, document_id and via; Jess Haley, 2026-12-22 [the
%   four experimental units], [time places statements, participation places
%   entities]): a document with no session that is in an epoch or a study
%   (a subject only a study names, a statement framed by a study, and the
%   study itself, which is dataset-level and in itself) is placed, not an
%   orphan, and is counted in `in_unit_only`. An epoch's own row does not
%   place it: an epoch is part of exactly one session. Without UNITS, or
%   with it empty, the report is as before.
%
%   REPORT, denominator first:
%     documents        the documents in DOCS
%     v1_not_checked   of them, carried whole as v1
%     checked          the v2 documents checked (documents - v1_not_checked)
%     with_membership  of those, with at least one session
%     in_unit_only     of those without one, in an epoch or a study (UNITS)
%     session_less     of those without one, a listed dataset-level kind, or
%                      a relation whose every end is dataset-level (the
%                      dataset entity or another listed kind: [a relation
%                      between dataset-level documents is dataset-level],
%                      Jess Haley, 2026-12-19), e.g. dataset hosted_by
%                      organization
%     session_less_relations  of session_less, those relations
%     session_less_assertions of session_less, the assertions whose every
%                      `entity_id` names a dataset-level document (the
%                      dataset entity or another listed kind: [an assertion
%                      about a dataset-level entity is dataset-level], Jess
%                      Haley, 2026-12-21), e.g. a dataset's license; an
%                      assertion about any other entity with no session is
%                      still an orphan
%     orphans          of those without one, any other kind; NaN (not
%                      measured) when KINDS.found is false
%     measured         KINDS.found: false means the registry list was not
%                      read, so no orphan count is given (never 0)
%     orphan_ids       cellstr: the orphans' ids (empty when not measured)
%     orphans_by_kind  N x 2 cell {kind, count}: the entity type's name (or
%                      node) for an entity, else the document's class
%     listed           of the orphans, the two kinds [orphan report
%                      unchanged] (Jess Haley, 2026-12-11) keeps listing:
%                      a time used only by relations (every document naming
%                      it is a relation), and a dataset-framed document (its
%                      `frame_id` names the dataset entity, or its
%                      `time_reference_id` names such a time); NaN when not
%                      measured
%     listed_by_reason N x 2 cell {reason, count}
%     failing          the orphans that fail a corpus run ([session orphans
%                      fail the corpus run], Jess Haley, 2026-12-19): orphans
%                      minus listed; NaN when not measured
%     failing_ids      cellstr: their ids
%
%   See also did2.database.sessionLessKinds,
%   did2.database.deriveSessionMembership, did2.database.sqlitedb.

docs = reshape(docs, 1, []);
n = numel(docs);
report = struct('documents', n, 'v1_not_checked', 0, 'checked', 0, 'with_membership', 0, ...
    'in_unit_only', 0, ...
    'session_less', 0, 'session_less_relations', 0, 'session_less_assertions', 0, ...
    'orphans', NaN, ...
    'measured', logical(kinds.found), ...
    'orphan_ids', {{}}, 'orphans_by_kind', {cell(0, 2)}, 'listed', NaN, ...
    'listed_by_reason', {cell(0, 2)}, 'failing', NaN, 'failing_ids', {{}});
member = {};
if isstruct(rows) && isfield(rows, 'document_id')
    member = unique(cellfun(@char, reshape(rows.document_id, 1, []), 'UniformOutput', false));
end
% the documents a unit places (an epoch's own row excepted)
inUnit = {};
if nargin >= 4 && isstruct(units) && isfield(units, 'document_id') && ~isempty(units.document_id)
    keepU = ~strcmp(reshape(units.via, 1, []), 'epoch');
    inUnit = unique(cellfun(@char, reshape(units.document_id(keepU), 1, []), 'UniformOutput', false));
end
% one set lookup for every document (a corpus shard holds ~10^5 of each)
isMember = false(1, n);
isInUnit = false(1, n);
if n > 0
    allIds = arrayfun(@(d) char(d.id), docs, 'UniformOutput', false);
    isMember = ismember(allIds, member);
    isInUnit = ismember(allIds, inUnit);
end
byId = [];   % id -> index, built when a relation first needs its ends
by = containers.Map('KeyType', 'char', 'ValueType', 'double');
orphans = 0;
for k = 1:n
    d = docs(k);
    if isfield(d, 'v1') && logical(d.v1)
        report.v1_not_checked = report.v1_not_checked + 1;
        continue;
    end
    report.checked = report.checked + 1;
    id = char(d.id);
    if isMember(k)
        report.with_membership = report.with_membership + 1;
        continue;
    end
    if isInUnit(k)
        report.in_unit_only = report.in_unit_only + 1;
        continue;
    end
    if isSessionLess(d, kinds)
        report.session_less = report.session_less + 1;
        continue;
    end
    if report.measured && isRelation(d)
        if isempty(byId)
            byId = idIndex(docs);
        end
        if endsAreDatasetLevel(d, docs, byId, kinds)
            report.session_less = report.session_less + 1;
            report.session_less_relations = report.session_less_relations + 1;
            continue;
        end
    end
    if report.measured && isAssertion(d)
        if isempty(byId)
            byId = idIndex(docs);
        end
        if allDatasetLevel(edgeTargetsOf(d, 'entity_id'), docs, byId, kinds)
            report.session_less = report.session_less + 1;
            report.session_less_assertions = report.session_less_assertions + 1;
            continue;
        end
    end
    if ~report.measured
        continue;
    end
    orphans = orphans + 1;
    report.orphan_ids{end+1} = id;
    kind = kindLabel(d);
    if isKey(by, kind)
        by(kind) = by(kind) + 1;
    else
        by(kind) = 1;
    end
end
if report.measured
    report.orphans = orphans;
    report.orphans_by_kind = [reshape(by.keys(), [], 1), reshape(by.values(), [], 1)];
    reasons = listedReasons(docs, report.orphan_ids);
    isListed = ~cellfun(@isempty, reasons);
    report.listed = nnz(isListed);
    report.failing = orphans - report.listed;
    report.failing_ids = report.orphan_ids(~isListed);
    [u, ~, j] = unique(reasons(isListed));
    report.listed_by_reason = [reshape(u, [], 1), reshape(num2cell(accumarray(j(:), 1)), [], 1)];
    if isempty(u)
        report.listed_by_reason = cell(0, 2);
    end
end
end

function reasons = listedReasons(docs, orphanIds)
% for each orphan, '' or the reason [orphan report unchanged] keeps listing
% it: 'time used only by relations' or 'dataset-framed'
reasons = repmat({''}, 1, numel(orphanIds));
if isempty(orphanIds)
    return;
end
n = numel(docs);
ids = arrayfun(@(d) char(d.id), docs, 'UniformOutput', false);
byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:n
    byId(ids{k}) = k;
end
isRel = false(1, n);
isTime = false(1, n);
isDataset = false(1, n);
for k = 1:n
    chain = {};
    if isfield(docs(k), 'chain'); chain = cellstr(docs(k).chain); end
    isRel(k) = any(ismember(chain, {'relation', 'directed_relation', 'undirected_relation'}));
    isTime(k) = any(strcmp(chain, 'time_reference'));
    if any(strcmp(chain, 'entity')) && isfield(docs(k), 'type') && ~isempty(docs(k).type)
        t = docs(k).type;
        if iscell(t); t = t{1}; end
        if isstruct(t)
            isDataset(k) = did2.build.isVocabulary(t(1), 'entity_type', 'dataset');
        end
    end
end
% who names each orphan, and whether every one of them is a relation
pos = containers.Map('KeyType', 'char', 'ValueType', 'double');
for q = 1:numel(orphanIds)
    pos(orphanIds{q}) = q;
end
named = false(1, numel(orphanIds));
namedByOther = false(1, numel(orphanIds));
for k = 1:n
    targets = edgeTargetsOf(docs(k), '');
    for j = 1:numel(targets)
        if isKey(pos, targets{j}) && ~strcmp(targets{j}, ids{k})
            q = pos(targets{j});
            named(q) = true;
            namedByOther(q) = namedByOther(q) || ~isRel(k);
        end
    end
end
% dataset-framed times first, then what names them
framedTime = false(1, n);
for k = find(isTime)
    framedTime(k) = framesDataset(docs(k));
end
for q = 1:numel(orphanIds)
    k = byId(orphanIds{q});
    if framedTime(k) || framesDataset(docs(k)) || namesFramedTime(docs(k))
        reasons{q} = 'dataset-framed';
    elseif isTime(k) && named(q) && ~namedByOther(q)
        reasons{q} = 'time used only by relations';
    end
end

    function tf = framesDataset(d)
        tf = false;
        f = edgeTargetsOf(d, 'frame_id');
        for i = 1:numel(f)
            if isKey(byId, f{i}) && isDataset(byId(f{i}))
                tf = true;
                return;
            end
        end
    end

    function tf = namesFramedTime(d)
        tf = false;
        f = edgeTargetsOf(d, 'time_reference_id');
        for i = 1:numel(f)
            if isKey(byId, f{i}) && framedTime(byId(f{i}))
                tf = true;
                return;
            end
        end
    end
end

function t = edgeTargetsOf(d, name)
% the targets of D's edges named NAME ('' for every edge)
t = {};
if ~isfield(d, 'edges') || isempty(d.edges)
    return;
end
ed = d.edges;
for k = 1:numel(ed)
    if (isempty(name) || strcmp(char(ed(k).name), name)) && ~isempty(ed(k).target)
        t{end+1} = char(ed(k).target); %#ok<AGROW>
    end
end
end

function tf = isRelation(d)
chain = {};
if isfield(d, 'chain')
    chain = cellstr(d.chain);
end
tf = any(ismember(chain, {'relation', 'directed_relation', 'undirected_relation'}));
end

function tf = endsAreDatasetLevel(d, docs, byId, kinds)
% [a relation between dataset-level documents is dataset-level]: every end
% (child, parent, relatum) is in DOCS, carried as v2, and the dataset entity
% or a listed session-less kind; a relation with no end is not
tf = false;
ends = {};
if isfield(d, 'edges') && ~isempty(d.edges)
    ed = d.edges;
    for k = 1:numel(ed)
        if any(strcmp(char(ed(k).name), {'child_id', 'parent_id', 'relatum_id'})) ...
                && ~isempty(ed(k).target)
            ends{end+1} = char(ed(k).target); %#ok<AGROW>
        end
    end
end
tf = allDatasetLevel(ends, docs, byId, kinds);
end

function tf = allDatasetLevel(ids, docs, byId, kinds)
% every id in IDS names a document in DOCS, carried as v2, that is the
% dataset entity or a listed session-less kind; no id is not
tf = false;
if isempty(ids)
    return;
end
for k = 1:numel(ids)
    if ~isKey(byId, ids{k})
        return;
    end
    e = docs(byId(ids{k}));
    if (isfield(e, 'v1') && logical(e.v1)) || ~(isSessionLess(e, kinds) || isDatasetEntity(e))
        return;
    end
end
tf = true;
end

function byId = idIndex(docs)
% id -> index into DOCS
byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
for j = 1:numel(docs)
    byId(char(docs(j).id)) = j;
end
end

function tf = isAssertion(d)
chain = {};
if isfield(d, 'chain')
    chain = cellstr(d.chain);
end
tf = any(strcmp(chain, 'assertion'));
end

function tf = isDatasetEntity(d)
tf = false;
chain = {};
if isfield(d, 'chain')
    chain = cellstr(d.chain);
end
if ~any(strcmp(chain, 'entity')) || ~isfield(d, 'type') || isempty(d.type)
    return;
end
t = d.type;
if iscell(t); t = t{1}; end
if isstruct(t) && ~isempty(t)
    tf = did2.build.isVocabulary(t(1), 'entity_type', 'dataset');
end
end

function tf = isSessionLess(d, kinds)
tf = false;
chain = {};
if isfield(d, 'chain')
    chain = cellstr(d.chain);
end
if any(ismember(chain, kinds.classes))
    tf = true;
    return;
end
if ~any(strcmp(chain, 'entity'))
    return;
end
[node, name] = typeOf(d);
% terms compared by node first; a type with no node by its name
if ~isempty(node)
    tf = any(strcmp(kinds.type_nodes, node));
elseif ~isempty(name)
    tf = any(strcmpi(kinds.type_names, name));
end
end

function [node, name] = typeOf(d)
node = '';
name = '';
if ~isfield(d, 'type') || isempty(d.type)
    return;
end
t = d.type;
if iscell(t)
    t = t{1};
end
if isstruct(t) && ~isempty(t)
    t = t(1);
    if isfield(t, 'node') && ~isempty(t.node)
        node = char(t.node);
    end
    if isfield(t, 'name') && ~isempty(t.name)
        name = char(t.name);
    end
end
end

function k = kindLabel(d)
chain = {};
if isfield(d, 'chain')
    chain = cellstr(d.chain);
end
if any(strcmp(chain, 'entity'))
    [node, name] = typeOf(d);
    if ~isempty(name)
        k = ['entity: ' name];
    elseif ~isempty(node)
        k = ['entity: ' node];
    else
        k = 'entity: (no type)';
    end
elseif ~isempty(chain)
    k = chain{1};
else
    k = '(no class)';
end
end
