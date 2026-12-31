function same = softwareMatch(cache, className, doc, docs, db)
%SOFTWAREMATCH did2.build's [two software links] warning for an interaction.
%
%   SAME = softwareMatch(CACHE, CLASSNAME, DOC, DOCS, DB) runs
%   did2.build.checkSoftwareMatch on DOC, a built document of CLASSNAME, when
%   CLASSNAME is `interaction` or one of its subclasses (observation,
%   manipulation, calculation, the named calculators) and DOC names both a
%   `software_id` (what ran) and a `method_id` (the shared method). The
%   method and both software entities are read from DOCS (a cell or struct
%   array of documents the caller holds, e.g. the ones it is building in the
%   same batch), else from the database DB (an object with get(id), and
%   has(id) when it offers one: did2.database.sqlitedb).
%
%   It only ever warns (did2:build:softwareDiffers, raised by
%   checkSoftwareMatch); it never refuses. SAME is checkSoftwareMatch's
%   answer, or [] with no warning whenever there is nothing to compare: not
%   an interaction, no `software_id` or no `method_id`, or the method or a
%   software entity is neither among DOCS nor readable from DB (no DB given,
%   or the lookup fails).
%
%   An inline method (interaction `method`: {term, parameters}) has no
%   software edge, so only a shared method (`method_id`) is compared, as
%   checkSoftwareMatch says.
%
%   [two software links] (Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): "the builder warns when the
%   programs differ". VH-Lab/DID-matlab#749.
%
%   See also did2.build.checkSoftwareMatch, did2.build.document.

same = [];
if ~(strcmp(className, 'interaction') ...
        || any(strcmp(cache.superclasses(className), 'interaction')))
    return;
end
ran = edgeIds(doc, 'software_id');
mid = edgeIds(doc, 'method_id');
if isempty(ran) || isempty(mid)
    return;
end
byId = documentsById(docs);
method = lookup(byId, db, mid{1});
if isempty(method)
    return;
end
held = {};
ids = [ran(1), edgeIds(asStruct(method), 'software_id')];
for k = 1:numel(ids)
    s = lookup(byId, db, ids{k});
    if ~isempty(s)
        held{end+1} = s; %#ok<AGROW>
    end
end
same = did2.build.checkSoftwareMatch(doc, method, held);
end

% ===================== helpers =============================================

function d = lookup(byId, db, id)
% the document ID names, from the documents held, else the database; [] when
% neither has it (a lookup that fails is not a refusal)
d = [];
if isKey(byId, id)
    d = byId(id);
    return;
end
if isempty(db)
    return;
end
try
    if ismethod(db, 'has') && ~db.has(id)
        return;
    end
    d = db.get(id);
catch
    d = [];
end
end

function m = documentsById(docs)
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
if isempty(docs)
    return;
end
if ~iscell(docs)
    if isstruct(docs); docs = num2cell(docs(:)'); else; docs = {docs}; end
end
for k = 1:numel(docs)
    b = asStruct(docs{k});
    if ~isstruct(b)
        continue;
    end
    id = did2.document.idOf(b);
    if ~isempty(id)
        m(char(id)) = docs{k};
    end
end
end

function s = asStruct(d)
if isa(d, 'did2.document')
    s = d.documentProperties;
else
    s = d;
end
end

function ids = edgeIds(doc, name)
ids = {};
if ~isstruct(doc) || ~isfield(doc, 'depends_on') || isempty(doc.depends_on)
    return;
end
for k = 1:numel(doc.depends_on)
    if iscell(doc.depends_on)
        d = doc.depends_on{k};
    else
        d = doc.depends_on(k);
    end
    if ~strcmp(char(d.name), name)
        continue;
    end
    v = '';
    if isfield(d, 'document_id')
        v = char(d.document_id);
    elseif isfield(d, 'value')
        v = char(d.value);
    end
    if ~isempty(v)
        ids{end+1} = v; %#ok<AGROW>
    end
end
end
