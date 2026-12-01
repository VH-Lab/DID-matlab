function ids = edgeIdsOf(doc, name)
%EDGEIDSOF The document ids a document's edges of one name hold, in stored order.
%
%   IDS = edgeIdsOf(DOC, NAME) is a row cellstr: one id per `depends_on`
%   entry named NAME whose id is filled. did2.build writes an edge as
%   {name, document_id}; a v1-shaped one carries `value`. DOC is a document
%   body struct (as did2.build returns) or a did2.document.

if isa(doc, 'did2.document')
    doc = doc.documentProperties;
end
ids = {};
if ~isstruct(doc) || ~isfield(doc, 'depends_on') || isempty(doc.depends_on)
    return;
end
dep = doc.depends_on;
if isstruct(dep)
    dep = num2cell(dep(:)');
end
for k = 1:numel(dep)
    e = dep{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), name)
        continue;
    end
    v = '';
    if isfield(e, 'document_id') && ~isempty(e.document_id)
        v = char(e.document_id);
    elseif isfield(e, 'value') && ~isempty(e.value)
        v = char(e.value);
    end
    if ~isempty(v)
        ids{end+1} = v; %#ok<AGROW>
    end
end
end
