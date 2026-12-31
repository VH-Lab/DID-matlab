function [same, why] = checkSoftwareMatch(statement, method, docs)
%CHECKSOFTWAREMATCH Warn when a statement's software and its method's differ.
%
%   [SAME, WHY] = did2.build.checkSoftwareMatch(STATEMENT, METHOD, DOCS)
%   compares the program STATEMENT's `software_id` names (what actually ran)
%   with the program its shared METHOD's `software_id` names (the program the
%   method's settings are for). They name the same program and may differ in
%   version, so the two `software` entities are compared by program name,
%   not by id: an entity's `name` (the program, no version: NDI-matlab
%   ndi.migrate.internal.appSoftware, DID-matlab jSoftware), else its
%   `local_identifier` before the last '@' (NAME@VERSION), spacing and case
%   ignored (did2.schema.termNameKey).
%
%   When the two name different programs it WARNS
%   (did2:build:softwareDiffers) and returns SAME false; it never refuses.
%   SAME is true when the two edges name the same entity or two entities of
%   the same program, and [] when there is nothing to compare, WHY then
%   saying why (no `software_id` on one of them, METHOD not named by
%   STATEMENT's `method_id`, or a software entity not among DOCS). WHY is ''
%   when SAME is true, and the warning's text when it is false.
%
%   STATEMENT and METHOD are built document structs (did2.build.*) or
%   did2.document objects; DOCS is a cell (or struct array) of documents
%   holding the software entities (other documents are ignored). An inline
%   method has no software edge (did-schema interaction.json `method`:
%   {term, parameters}), so only a shared method (`method_id`) is compared.
%   did2.build.document (and did2.build.statement) runs it on every
%   interaction it builds when given 'Documents' (the documents the caller
%   holds) or 'Database' (one to read them from), looking the method and both
%   software entities up there; a caller that holds the documents some other
%   way can run it directly.
%
%   [two software links] (Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): "`method.software_id` names
%   the program the method's settings are for; `interaction.software_id`
%   names what actually ran; they name the same program and may differ in
%   version; the builder warns when the programs differ".
%   VH-Lab/DID-matlab#749; the descriptions are Waltham-Data-Science/did-schema#669.
%
%   See also did2.build.checkMethodSharedAndOwn, did2.build.method,
%            did2.build.statement.

arguments
    statement
    method
    docs = {}
end

same = [];
statement = asStruct(statement);
method = asStruct(method);
ran = edgeIds(statement, 'software_id');
cfg = edgeIds(method, 'software_id');
mid = did2.document.idOf(method);
if ~any(strcmp(edgeIds(statement, 'method_id'), mid))
    why = sprintf('the statement''s method_id does not name the method given (%s)', mid);
    return;
end
if isempty(ran) || isempty(cfg)
    why = 'the statement or its method names no software_id';
    return;
end
if strcmp(ran{1}, cfg{1})
    same = true;
    why = '';
    return;
end
byId = documentsById(docs);
ranName = programName(byId, ran{1});
cfgName = programName(byId, cfg{1});
if isempty(ranName) || isempty(cfgName)
    why = sprintf(['software %s or %s is not among the documents given, or names no ' ...
        'program, so the programs are not compared'], ran{1}, cfg{1});
    return;
end
if strcmp(did2.schema.termNameKey(ranName), did2.schema.termNameKey(cfgName))
    same = true;
    why = '';
    return;
end
same = false;
why = sprintf(['statement %s ran software "%s" (%s), but its method %s is for "%s" (%s): ' ...
    'they name the same program, versions free to differ ([two software links])'], ...
    did2.document.idOf(statement), ranName, ran{1}, mid, cfgName, cfg{1});
warning('did2:build:softwareDiffers', '%s', why);
end

% ===================== helpers =============================================

function name = programName(byId, id)
% the program software entity ID names, '' when it is not in BYID
name = '';
if ~isKey(byId, id)
    return;
end
b = byId(id);
e = did2.document.blockOf(b, 'entity');
if ~isstruct(e)
    e = b;
end
if isfield(e, 'name') && ~isempty(e.name) && (ischar(e.name) || isstring(e.name))
    name = strtrim(char(e.name));
end
if isempty(name) && isfield(e, 'local_identifier') && ~isempty(e.local_identifier) ...
        && (ischar(e.local_identifier) || isstring(e.local_identifier))
    lid = strtrim(char(e.local_identifier));
    at = find(lid == '@', 1, 'last');
    if ~isempty(at)
        lid = lid(1:at-1);
    end
    name = strtrim(lid);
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
        m(char(id)) = b;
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
