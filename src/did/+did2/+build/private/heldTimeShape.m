function doc = heldTimeShape(className, value, clockTolerance, namedEdges, options)
%HELDTIMESHAPE Today's time reference, built on a schema that retired its class.
%
%   DOC = heldTimeShape(CLASSNAME, VALUE, CLOCKTOLERANCE, NAMEDEDGES, OPTIONS)
%   is what did2.build.relativeTimeReference and
%   did2.build.absoluteTimeReference build when the loaded schema declares
%   the time model (did2.schema.cache/hasTimeModel) and no longer declares
%   CLASSNAME: the document today's writers build, of today's shape (the
%   CLASSNAME block holding VALUE, `time_reference.clock_tolerance`, the
%   NAMEDEDGES and OPTIONS.Edges), on a `time_reference` base built and
%   stamped by did2.build.document. It is an intermediate document:
%   did2.convert.v1_to_v2 holds it unvalidated, and
%   did2.convert.resolveTimeModel writes it as the time model's
%   `time_reference` (did-schema #306, step 3), or counts it in today's shape.
%   No schema declares it, so it is never validated as it stands.

cache = schemaCache(options.SchemaCache);
if ~isempty(fieldnames(options.Fields))
    error('did2:build:ambiguousField', ...
        ['''Fields'' cannot be given for a %s on a schema that no longer ' ...
         'declares it (the time model; did2.convert.resolveTimeModel).'], className);
end
fields = struct();
if ~isempty(clockTolerance)
    fields.clock_tolerance = clockTolerance;
end
doc = did2.build.document('time_reference', fields, 'SessionId', options.SessionId, ...
    'Id', options.Id, 'CreationTimestamp', options.CreationTimestamp, ...
    'Validate', false, 'SchemaCache', cache);
sc = doc.document_class.superclasses;
if isstruct(sc) && ~isempty(sc)
    row = sc(1);
    row.class_name = 'time_reference';
    if isfield(row, 'class_version')
        row.class_version = doc.document_class.class_version;
    end
    doc.document_class.superclasses = [row, reshape(sc, 1, [])];
end
doc.document_class.class_name = className;
if isfield(doc, 'time_reference') && isstruct(doc.time_reference) ...
        && isfield(doc.time_reference, 'value')
    doc.time_reference = rmfield(doc.time_reference, 'value');
end
doc.(className) = struct('value', value);
pairs = cell(0, 2);
names = fieldnames(namedEdges);
for k = 1:numel(names)
    if ~isempty(namedEdges.(names{k}))
        pairs(end+1, :) = {names{k}, namedEdges.(names{k})}; %#ok<AGROW>
    end
end
e = options.Edges;
if iscell(e)
    pairs = [pairs; e];
elseif isstruct(e)
    for f = reshape(fieldnames(e), 1, [])
        pairs(end+1, :) = {f{1}, e.(f{1})}; %#ok<AGROW>
    end
end
for k = 1:size(pairs, 1)
    ids = pairs{k, 2};
    if ischar(ids) || isstring(ids); ids = cellstr(ids); end
    for j = 1:numel(ids)
        doc = appendEdge(doc, char(pairs{k, 1}), char(ids{j}));
    end
end
end

function doc = appendEdge(doc, name, id)
if ~isfield(doc, 'depends_on') || isempty(doc.depends_on)
    doc.depends_on = struct('name', name, 'document_id', id);
    return;
end
d = reshape(doc.depends_on, 1, []);
row = d(1);
for f = reshape(fieldnames(row), 1, [])
    row.(f{1}) = '';
end
row.name = name;
row.document_id = id;
doc.depends_on = [d, row];
end
