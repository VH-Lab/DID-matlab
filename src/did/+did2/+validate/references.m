function report = references(docs, opts)
%REFERENCES Validate did2 document `depends_on` referential integrity.
%
%   REPORT = did2.validate.references(DOCS) checks that every
%   non-empty `depends_on[i].document_id` on every document in
%   DOCS resolves to the id of another document in DOCS. Edges
%   whose document_id is empty (the schema's `mustBeNonEmpty=false`
%   case) are skipped — they represent intentionally unfilled
%   optional dependencies. The function also tolerates the earlier
%   draft key `value` and the raw v1 key `id` on input, so it
%   works on bodies at any stage of the migration pipeline.
%
%   REPORT = did2.validate.references(DOCS, 'Database', DB) also
%   accepts edges that resolve to documents already stored in DB
%   (a `did2.database.sqlitedb` instance). Use this when validating
%   an incremental import batch against a populated database.
%
%   REPORT = did2.validate.references(..., 'KnownIds', IDS) lets
%   the caller pass a cell array of additional `did_uid` strings
%   that should be treated as resolvable (e.g., IDs from a prior
%   batch that has not yet been committed).
%
%   REPORT = did2.validate.references(..., 'ContextIds', IDS) names ids
%   held OUTSIDE this batch that the batch was migrated against: the session
%   entities of a sharded corpus run's other shards (the v1 `session`
%   documents did2.convert.v1_to_v2 was given as 'SessionContext'; it reports
%   their ids as result.session_context.session_ids). An edge to one of them
%   resolves in another shard: it is NOT an orphan and NOT silently resolved
%   either; it is counted on its own (context_resolved_count) and listed.
%   An id that is also in the batch (or KnownIds, or the Database) resolves
%   there first and is not counted as context.
%
%   REPORT is a struct with fields:
%       total_docs       - number of documents inspected
%       edges_examined   - number of non-empty depends_on edges
%       orphans          - struct array (one entry per dangling
%                          edge) with fields:
%                              doc_id          - id of the source document
%                              doc_class       - className() of the source
%                              edge_name       - depends_on[i].name
%                              edge_document_id - the unresolved id string
%       orphan_count     - numel(orphans)
%       context_ids      - number of distinct ContextIds given (0 = none)
%       context_resolved - struct array, the same fields as `orphans`, one
%                          per edge that names a ContextIds id and nothing
%                          in the batch
%       context_resolved_count - numel(context_resolved). Every examined
%                          edge is exactly one of: resolved in the batch (or
%                          KnownIds / Database), context_resolved, orphan.
%
%   The function does not throw on orphan edges — it returns a
%   report so callers can decide how to react (quarantine the batch,
%   log + continue, etc).
%
%   Example
%   -------
%       result = did2.convert.v1_to_v2(v1Docs);
%       refReport = did2.validate.references(result.migrated);
%       if refReport.orphan_count > 0
%           error('Migration would create %d orphan depends_on edges.', ...
%               refReport.orphan_count);
%       end
%
%   See also: did2.document, did2.database.sqlitedb,
%             did2.convert.v1_to_v2.

arguments
    docs
    opts.Database = []
    opts.KnownIds (1,:) cell = {}
    opts.ContextIds cell = {}
end

list = normaliseDocList(docs);

knownIds = struct();
for k = 1:numel(list)
    id = docId(list{k});
    if ~isempty(id)
        knownIds.(idKey(id)) = true;
    end
end
for k = 1:numel(opts.KnownIds)
    extra = char(opts.KnownIds{k});
    if ~isempty(extra)
        knownIds.(idKey(extra)) = true;
    end
end

useDb = ~isempty(opts.Database);
if useDb
    dbIds = opts.Database.allIds();
    for k = 1:numel(dbIds)
        knownIds.(idKey(dbIds{k})) = true;
    end
end

contextIds = struct();
for k = 1:numel(opts.ContextIds)
    extra = char(opts.ContextIds{k});
    if ~isempty(extra)
        contextIds.(idKey(extra)) = true;
    end
end

orphans = struct('doc_id', {}, 'doc_class', {}, ...
    'edge_name', {}, 'edge_document_id', {});
contextResolved = orphans;
edgesExamined = 0;
for k = 1:numel(list)
    doc = list{k};
    deps = dependsOnEntries(doc);
    sourceId = docId(doc);
    sourceClass = docClass(doc);
    for j = 1:numel(deps)
        documentId = char(deps{j}.document_id);
        if isempty(documentId)
            % THE LINE #37 IS ABOUT -- AND IT STAYS. It was read for a
            % long time as the reason `mustBeNonEmpty` on a depends_on
            % was decorative. It is only half the reason, and it is the
            % half that is CORRECT: an edge with no id names no
            % document, so it cannot dangle, and this function is the
            % ORPHAN check. It is also handed no schema, so it cannot
            % know which edges were declared required -- skipping here
            % is not a policy, it is the limit of what is knowable from
            % this function's inputs.
            %
            % The actual hole was that did2.schema.cache/validateDocument
            % never looked at depends_on AT ALL. That is where the check
            % now lives, behind
            % did2.schema.cache.strictMode('RequiredDependencies'), and
            % where the schema is in scope to say which edges are
            % required. did2.validate.silentLoss counts the same
            % condition, report-only.
            continue;
        end
        edgesExamined = edgesExamined + 1;
        if isfield(knownIds, idKey(documentId))
            continue;
        end
        row = struct( ...
            'doc_id',           sourceId, ...
            'doc_class',        sourceClass, ...
            'edge_name',        char(deps{j}.name), ...
            'edge_document_id', documentId);
        if isfield(contextIds, idKey(documentId))
            % held by another shard (ContextIds): its own count, not an orphan
            contextResolved(end+1) = row; %#ok<AGROW>
        else
            orphans(end+1) = row; %#ok<AGROW>
        end
    end
end

report = struct( ...
    'total_docs',     numel(list), ...
    'edges_examined', edgesExamined, ...
    'orphans',        orphans, ...
    'orphan_count',   numel(orphans), ...
    'context_ids',    numel(fieldnames(contextIds)), ...
    'context_resolved', contextResolved, ...
    'context_resolved_count', numel(contextResolved));
end

function list = normaliseDocList(docOrList)
if isa(docOrList, 'did2.document')
    list = num2cell(docOrList(:));
    return;
end
if iscell(docOrList)
    list = docOrList(:);
    return;
end
if isstruct(docOrList)
    list = num2cell(docOrList(:));
    return;
end
error('did2:validate:invalidInput', ...
    'docs must be a did2.document array, cell array, or struct array.');
end

function id = docId(doc)
% the id in either layout (did2.document.idOf): base.id, or a flat id
id = did2.document.idOf(doc);
end

function cls = docClass(doc)
if isa(doc, 'did2.document')
    cls = doc.className();
elseif isstruct(doc) && isfield(doc, 'document_class') ...
        && isfield(doc.document_class, 'class_name')
    cls = char(doc.document_class.class_name);
else
    cls = '';
end
end

function entries = dependsOnEntries(doc)
entries = {};
if isa(doc, 'did2.document')
    s = doc.toStruct();
elseif isstruct(doc)
    s = doc;
else
    return;
end
if ~isfield(s, 'depends_on') || isempty(s.depends_on)
    return;
end
d = s.depends_on;
for k = 1:numel(d)
    if isstruct(d)
        e = d(k);
    elseif iscell(d)
        e = d{k};
    else
        continue;
    end
    if ~isstruct(e) || ~isfield(e, 'name')
        continue;
    end
    % Tolerate v2 canonical, the earlier `value` draft, and the
    % raw v1 `id` key so the validator can run mid-migration.
    if isfield(e, 'document_id')
        documentId = char(e.document_id);
    elseif isfield(e, 'value')
        documentId = char(e.value);
    elseif isfield(e, 'id')
        documentId = char(e.id);
    else
        continue;
    end
    entries{end+1} = struct( ...
        'name',        char(e.name), ...
        'document_id', documentId); %#ok<AGROW>
end
end

function key = idKey(id)
% Did uids are 16-hex_16-hex; struct fieldnames can't start with
% a digit. Prefix with 'k_' so any did_uid becomes a valid key.
key = ['k_', id];
end
