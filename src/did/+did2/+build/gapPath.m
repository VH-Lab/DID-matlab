function path = gapPath(path, className, options)
%GAPPATH A field path for the 'Gaps' option, in the layout of the schema.
%
%   P = did2.build.gapPath(PATH, CLASSNAME) returns PATH, a field path written
%   as on today's nested schema (<block>.<field>..., with (k) after a
%   struct-array field: 'coordinate_system.reference_point',
%   'dose.value.ingredients(1).amount_per_body_mass'), as did2.build.document
%   names that field for a document of CLASSNAME on the loaded schema, where
%   every v2 document is flat (did-schema #414, [flat document layout is the
%   target], Jess Haley, 2026-11-30): the leading block is
%       dropped when it is a class of the document's chain and the next
%       segment is one of that class's own fields (or `value`, the role field
%       of a value kind); then a leading `value` is the document's value cell
%       under the name the schema gives it ([a quantity cell is named for its
%       kind], Jess Haley, 2026-12-02: `dose.value.x` is `dose.x`,
%       `voltage.value.volts` is `voltage.volts`), and a leading `data_body`
%       is `external` where the chain declares it ([data_body flag is
%       external], 2026-12-01). A path already flat is returned as it is.
%
%   G = did2.build.gapPath(G, CLASSNAME, ...) with G a 'Gaps' struct array
%   ({field, reason}) returns G with each `field` so named.
%
%   Callers that pass 'Gaps' write one path and read the flat one;
%   did2.build.document names gap paths flat (DID-matlab #589). The name gapPath is Proposed (not decided).
%
%   Options:
%     'ValueKind'    the document's value kind, as given to did2.build ('')
%     'SchemaCache'  a did2.schema.cache (default: the migration's registered
%                    cache, did2.schema.migrationCache, else the shared cache)
%
%   See also did2.build.document, did2.schema.cache/valueCellField.
arguments
    path
    className (1,:) char
    options.ValueKind (1,:) char = ''
    options.SchemaCache = []
end
if isstruct(path)
    for k = 1:numel(path)
        path(k).field = did2.build.gapPath(path(k).field, className, ...
            'ValueKind', options.ValueKind, 'SchemaCache', options.SchemaCache);
    end
    return;
end
path = char(path);
cache = options.SchemaCache;
if isempty(cache)
    cache = did2.schema.migrationCache();   % the migration's SchemaCache, if any
end
if isempty(cache)
    cache = did2.schema.cache.shared();
end
if isempty(path)
    return;
end
try
    chain = cache.documentChain(className, options.ValueKind);
    [cellName, ~, cellOwner] = cache.valueCellField(className, options.ValueKind);
catch
    % no loaded schema can read CLASSNAME (a struct-only caller with no
    % DID_SCHEMA_PATH): PATH as given. Until the nested-v2 code was removed
    % (did-schema #414) such a cache read as nested, which also left PATH
    % unchanged; the flat name needs the class's declarations.
    return;
end
seg = strsplit(path, '.');
if numel(seg) >= 2
    block = stripIndex(seg{1});
    next = stripIndex(seg{2});
    if ~strcmp(seg{1}, block)
        % an indexed first segment is a field, never a block
    elseif any(strcmp(chain, block)) && (declares(cache, block, next) ...
            || (strcmp(next, 'value') && strcmp(block, cellOwner)))
        seg = seg(2:end);
    end
end
head = stripIndex(seg{1});
rest = seg{1}(numel(head)+1:end);   % a (k) after the field, kept
if strcmp(head, 'value') && ~isempty(cellName) && ~strcmp(cellName, 'value') ...
        && ~chainDeclares(cache, chain, 'value')
    seg{1} = [cellName rest];
elseif strcmp(head, 'data_body') && chainDeclares(cache, chain, 'external') ...
        && ~chainDeclares(cache, chain, 'data_body')
    seg{1} = ['external' rest];
end
path = strjoin(seg, '.');
end

function s = stripIndex(seg)
s = seg;
p = strfind(seg, '(');
if ~isempty(p)
    s = seg(1:p(1) - 1);
end
end

function tf = declares(cache, className, fieldName)
% does CLASSNAME itself declare a field FIELDNAME
tf = false;
own = cache.ownFields(className);
for j = 1:numel(own)
    if isstruct(own{j}) && isfield(own{j}, 'name') && strcmp(char(own{j}.name), fieldName)
        tf = true;
        return;
    end
end
end

function tf = chainDeclares(cache, chain, fieldName)
tf = false;
for k = 1:numel(chain)
    if declares(cache, chain{k}, fieldName)
        tf = true;
        return;
    end
end
end
