function checkByteOrderMultibyte(owner, bodies)
%CHECKBYTEORDERMULTIBYTE A sampled body of multi-byte data states its byte order.
%
%   did2.build.checkByteOrderMultibyte(OWNER, BODIES) raises
%   did2:build:ruleViolated when OWNER's `data_type` is a multi-byte type and
%   a `sampled_body` of BODIES whose `owner_id` names OWNER leaves
%   `byte_order` empty. OWNER is the document whose value the bodies hold
%   (a statement, or a standalone value document); BODIES is a cell of
%   documents, of which only the `sampled_body` documents owned by OWNER are
%   read. Each is a built document struct (did2.build.*) or a did2.document.
%
%   MULTI-BYTE are the did-schema value.json `data_type` values whose datum is
%   more than one byte: uint16, uint32, uint64, int16, int32, int64, float16,
%   float32, float64, complex64, complex128. uint8, int8 and bool are one
%   byte; utf8 is a byte stream. For those, and for an OWNER that names no
%   `data_type` (rule `data_type_when_bytes`'s question, not this one's),
%   nothing is checked.
%
%   This is the rule `byte_order_multibyte` (Decided by Jess Haley,
%   2026-12-27 [one consistency batch], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, item D10 of the 2026-12-27
%   v2 schema review: did-schema sampled_body.json says `byte_order` is
%   "REQUIRED in practice whenever `data_type` is multi-byte" in prose only;
%   VH-Lab/DID-matlab#750, Waltham-Data-Science/did-schema#670). The element
%   type is on the OWNER, never on the body ("a sampled_body never repeats
%   it", value.json `data_type`), so a check of one body cannot see it:
%   checkRules knows the rule by name and leaves it to a caller holding the
%   owner and its bodies, which calls this (as did2.build.checkTimeOrigins
%   and did2.build.checkReceptiveFieldPlanes).
%
%   NOT CHECKED HERE (Proposed (not decided), listed in VH-Lab/DID-matlab#750's
%   PR): that a ONE-byte body leaves `byte_order` empty (the field text says
%   it is "meaningless, and left empty"), and whether a body whose source
%   never states its byte order (hartley_calc's ngrid planes, which leave it
%   out on purpose) is excused by the run's migration report.
%
%   See also did2.build.sampledBody, did2.build.checkReceptiveFieldPlanes.

arguments
    owner
    bodies = {}
end

owner = asStruct(owner);
oid = char(did2.document.idOf(owner));
dataType = ownerDataType(owner);
if ~any(strcmp(dataType, MULTIBYTE()))
    return;
end
if ~iscell(bodies)
    if isstruct(bodies); bodies = num2cell(bodies(:)'); else; bodies = {bodies}; end
end
for k = 1:numel(bodies)
    b = asStruct(bodies{k});
    if ~isSampledBody(b) || ~any(strcmp(edgeIds(b, 'owner_id'), oid))
        continue;
    end
    blk = did2.document.blockOf(b, 'sampled_body');
    if isempty(blk); blk = b; end
    order = '';
    if isstruct(blk) && isfield(blk, 'byte_order') ...
            && (ischar(blk.byte_order) || isstring(blk.byte_order))
        order = strtrim(char(blk.byte_order));
    end
    if isempty(order)
        error('did2:build:ruleViolated', ...
            ['byte_order_multibyte (sampled_body %s of %s): the owner''s ' ...
             '`data_type` is %s, a multi-byte type, so `byte_order` ' ...
             '(''little'' or ''big'') must be given.'], ...
            char(did2.document.idOf(b)), oid, dataType);
    end
end
end

function t = MULTIBYTE()
t = {'uint16', 'uint32', 'uint64', 'int16', 'int32', 'int64', ...
    'float16', 'float32', 'float64', 'complex64', 'complex128'};
end

function t = ownerDataType(owner)
% the owner's `data_type`: on the `value` block (nested layout) or the flat
% document itself
t = '';
blk = did2.document.blockOf(owner, 'value');
for s = {blk, owner}
    v = s{1};
    if isstruct(v) && isscalar(v) && isfield(v, 'data_type') ...
            && (ischar(v.data_type) || isstring(v.data_type)) && ~isempty(v.data_type)
        t = strtrim(char(v.data_type));
        return;
    end
end
end

function tf = isSampledBody(b)
tf = false;
if ~isstruct(b) || ~isscalar(b) || ~isfield(b, 'document_class') ...
        || ~isstruct(b.document_class)
    return;
end
dc = b.document_class;
tf = isfield(dc, 'class_name') && strcmp(char(dc.class_name), 'sampled_body');
if tf || ~isfield(dc, 'superclasses') || isempty(dc.superclasses)
    return;
end
sc = dc.superclasses;
if iscell(sc); items = sc(:)'; else; items = num2cell(sc(:)'); end
for k = 1:numel(items)
    if isstruct(items{k}) && isfield(items{k}, 'class_name') ...
            && strcmp(char(items{k}.class_name), 'sampled_body')
        tf = true;
        return;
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
deps = doc.depends_on;
if ~iscell(deps)
    deps = num2cell(deps);
end
for k = 1:numel(deps)
    d = deps{k};
    if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(char(d.name), name)
        continue;
    end
    if isfield(d, 'document_id') && ~isempty(d.document_id)
        ids{end+1} = char(d.document_id); %#ok<AGROW>
    elseif isfield(d, 'value') && ~isempty(d.value)
        ids{end+1} = char(d.value); %#ok<AGROW>
    end
end
end
