function report = sessionOrphans(docs, rows, kinds)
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
%   REPORT, denominator first:
%     documents        the documents in DOCS
%     v1_not_checked   of them, carried whole as v1
%     checked          the v2 documents checked (documents - v1_not_checked)
%     with_membership  of those, with at least one session
%     session_less     of those without one, a listed dataset-level kind
%     orphans          of those without one, any other kind; NaN (not
%                      measured) when KINDS.found is false
%     measured         KINDS.found: false means the registry list was not
%                      read, so no orphan count is given (never 0)
%     orphan_ids       cellstr: the orphans' ids (empty when not measured)
%     orphans_by_kind  N x 2 cell {kind, count}: the entity type's name (or
%                      node) for an entity, else the document's class
%
%   See also did2.database.sessionLessKinds,
%   did2.database.deriveSessionMembership, did2.database.sqlitedb.

docs = reshape(docs, 1, []);
n = numel(docs);
report = struct('documents', n, 'v1_not_checked', 0, 'checked', 0, 'with_membership', 0, ...
    'session_less', 0, 'orphans', NaN, 'measured', logical(kinds.found), ...
    'orphan_ids', {{}}, 'orphans_by_kind', {cell(0, 2)});
member = {};
if isstruct(rows) && isfield(rows, 'document_id')
    member = unique(cellfun(@char, reshape(rows.document_id, 1, []), 'UniformOutput', false));
end
% one set lookup for every document (a corpus shard holds ~10^5 of each)
isMember = false(1, n);
if n > 0
    isMember = ismember(arrayfun(@(d) char(d.id), docs, 'UniformOutput', false), member);
end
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
    if isSessionLess(d, kinds)
        report.session_less = report.session_less + 1;
        continue;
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
