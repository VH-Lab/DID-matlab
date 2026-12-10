function ix = rigStatementIndex(bodies)
%RIGSTATEMENTINDEX The rig statements of a set of v2 documents, by id and by device.
%
%   IX = did2.convert.rigStatementIndex(BODIES) reads BODIES (structs or
%   did2.document objects, either layout) and returns:
%     ix.count        the number of documents inspected (the denominator)
%     ix.roleOf       statement id -> role (a field name of
%                     did2.convert.rigStatementTerms().variables)
%     ix.deviceOf     statement id -> the device it is about (`entity_id`)
%     ix.byDevice     device id -> struct whose fields are roles, each a
%                     cellstr of statement ids in BODIES order
%     ix.statements   statement id -> the statement body (a struct)
%     ix.readBy       device id -> software entity id ('read by' relation)
%
%   A statement is a rig statement when its variable matches a role's term,
%   by node first and by name when either node is empty (placeholders carry
%   no node: did2.convert.rigStatementTerms). For the batch passes and the
%   round trip ([DAQ setup is statements about the rig], Jess Haley,
%   2026-12-10): the device id is the v1 daqsystem id, the recording file
%   pattern's id the v1 filenavigator id, the recording file format's the v1
%   daqreader id, each stimulus parameter file format's a v1
%   daqmetadatareader id.
T = did2.convert.rigStatementTerms();
roles = fieldnames(T.variables);
ix = struct('count', 0, ...
    'roleOf', containers.Map('KeyType', 'char', 'ValueType', 'char'), ...
    'deviceOf', containers.Map('KeyType', 'char', 'ValueType', 'char'), ...
    'byDevice', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'statements', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'readBy', containers.Map('KeyType', 'char', 'ValueType', 'char'));
if isstruct(bodies); bodies = num2cell(bodies); end
if ~iscell(bodies); return; end
ix.count = numel(bodies);
for k = 1:numel(bodies)
    b = bodies{k};
    if isa(b, 'did2.document')
        b = b.toStruct();
    end
    if ~isstruct(b) || ~isscalar(b)
        continue;
    end
    cn = classOf(b);
    id = char(did2.document.idOf(b));
    if isempty(id); continue; end
    if strcmp(cn, 'directed_relation')
        r = relationOf(b);
        if isstruct(r) && sameTerm(r, T.read_by)
            ix.readBy(depValueOf(b, 'child_id')) = depValueOf(b, 'parent_id');
        end
        continue;
    end
    if ~strcmp(cn, 'assertion'); continue; end
    v = variableOf(b);
    if ~isstruct(v); continue; end
    for r = 1:numel(roles)
        if ~sameTerm(v, T.variables.(roles{r})); continue; end
        dev = depValueOf(b, 'entity_id');
        ix.roleOf(id) = roles{r};
        ix.deviceOf(id) = dev;
        ix.statements(id) = b;
        if isKey(ix.byDevice, dev); e = ix.byDevice(dev); else; e = struct(); end
        if ~isfield(e, roles{r}); e.(roles{r}) = {}; end
        e.(roles{r}){end+1} = id;
        ix.byDevice(dev) = e;
        break;
    end
end
end

function tf = sameTerm(a, row)
tf = false;
an = ''; am = '';
if isfield(a, 'node'); an = strtrim(char(a(1).node)); end
if isfield(a, 'name'); am = strtrim(char(a(1).name)); end
if ~isempty(an) && ~isempty(row.node)
    tf = strcmpi(an, row.node);
else
    tf = strcmpi(am, row.name);
end
end

function v = variableOf(b)
v = [];
if isfield(b, 'variable') && isstruct(b.variable)
    v = b.variable;   % flat
    return;
end
blk = did2.document.blockOf(b, 'statement');
if isstruct(blk) && isfield(blk, 'variable')
    v = blk.variable;
end
end

function r = relationOf(b)
r = [];
if isfield(b, 'relation') && isstruct(b.relation)
    r = b.relation;
    return;
end
blk = did2.document.blockOf(b, 'directed_relation');
if isstruct(blk) && isfield(blk, 'relation')
    r = blk.relation;
end
end

function c = classOf(b)
c = '';
if isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    c = char(b.document_class.class_name);
end
end

function v = depValueOf(b, name)
v = '';
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
deps = b.depends_on;
if iscell(deps); items = deps(:)'; elseif isstruct(deps); items = num2cell(deps(:)'); else; return; end
for k = 1:numel(items)
    d = items{k};
    if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(char(d.name), name); continue; end
    for key = {'document_id', 'value', 'id'}
        if isfield(d, key{1}) && ~isempty(d.(key{1}))
            v = char(d.(key{1}));
            return;
        end
    end
end
end
