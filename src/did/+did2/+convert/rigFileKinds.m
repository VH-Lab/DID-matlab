function out = rigFileKinds(action, arg)
%RIGFILEKINDS The batch's v1 navigators and readers, for the rig migrator.
%
%   did2.convert.rigFileKinds('reset') empties the index.
%   did2.convert.rigFileKinds('load', BODIES) indexes the v1 `filenavigator`,
%   `daqreader` and `daqreader_ndr` documents of the cell BODIES (structs, or
%   JSON text) by base.id.
%   K = did2.convert.rigFileKinds('get', {NAVIGATORID, READERID}) is a struct
%   with fields navigator_class, patterns (cellstr, v1's fileparameters),
%   probe_map_patterns (cellstr, v1's epochprobemap_fileparameters),
%   reader_class and ndr_reader ('' when unknown); K is [] when the
%   navigator is not in the batch.
%
%   The batch's v1 `daqsystem` and `daqmetadatareader` documents are indexed
%   too (did2.convert.rigPlan places each v1 id of a rig, [rig v1 ids go to
%   their assertions], [rig v1 ids by own file; syncgraph rebuilt], Jess
%   Haley, 2026-12-11):
%   S = did2.convert.rigFileKinds('system', ID) is the daqsystem of id ID: a
%   struct with fields id, name, session_id, navigator_id, reader_id,
%   metadata_reader_ids (cellstr, in v1's order) and system_class (v1's
%   ndi_daqsystem_class, for the migration's checks only and never written,
%   [tenets T21 and T22]); [] when it is not in the batch.
%   S = did2.convert.rigFileKinds('systems') is every indexed daqsystem, as a
%   struct array of that shape, in batch order.
%   ID = did2.convert.rigFileKinds('systemOf', V1ID) is the id of the
%   daqsystem whose navigator, reader or metadata reader V1ID is ('' when no
%   daqsystem of the batch names it; the first one when several do).
%   M = did2.convert.rigFileKinds('metadata', ID) is the daqmetadatareader of
%   id ID: a struct with fields reader_class and pattern; [] when absent.
%   R = did2.convert.rigFileKinds('rules', SESSIONID) is every v1 `syncrule`
%   of that session, sorted by id: a struct array with fields id,
%   rule_class (its ndi_syncrule_class) and parameters (a struct)
%   (did2.convert.rigAlignments).
%
%   migrators_j.daqsystem reads it to state the rig's epoch file format
%   assertions (did-schema did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-11 [rig output file format assertions], [epoch file format
%   variable], [terms owed by today's decisions]): a v1 daqsystem names its
%   navigator and reader by id only.
%
%   See also did2.convert.rigFileFormat, did2.convert.rigfiles.translate.

arguments
    action (1,:) char {mustBeMember(action, {'reset', 'load', 'get', 'system', ...
        'systems', 'systemOf', 'metadata', 'rules'})}
    arg = []
end

persistent navs readers systems systemOrder owners mdrs rules
if isempty(navs) || ~isa(navs, 'containers.Map')
    navs = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if isempty(readers) || ~isa(readers, 'containers.Map')
    readers = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if isempty(systems) || ~isa(systems, 'containers.Map')
    systems = containers.Map('KeyType', 'char', 'ValueType', 'any');
    systemOrder = {};
end
if isempty(owners) || ~isa(owners, 'containers.Map')
    owners = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
if isempty(mdrs) || ~isa(mdrs, 'containers.Map')
    mdrs = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if isempty(rules) || ~isa(rules, 'containers.Map')
    rules = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
out = [];
switch action
    case 'reset'
        navs = containers.Map('KeyType', 'char', 'ValueType', 'any');
        readers = containers.Map('KeyType', 'char', 'ValueType', 'any');
        systems = containers.Map('KeyType', 'char', 'ValueType', 'any');
        systemOrder = {};
        owners = containers.Map('KeyType', 'char', 'ValueType', 'char');
        mdrs = containers.Map('KeyType', 'char', 'ValueType', 'any');
        rules = containers.Map('KeyType', 'char', 'ValueType', 'any');
    case 'load'
        bodies = arg;
        if isstruct(bodies); bodies = num2cell(bodies); end
        for k = 1:numel(bodies)
            b = bodies{k};
            if ischar(b) || (isstring(b) && isscalar(b))
                if ~contains(b, '"filenavigator"') && ~contains(b, '"daqreader') ...
                        && ~contains(b, '"daqsystem"') && ~contains(b, '"daqmetadatareader"') ...
                        && ~contains(b, '"syncrule"')
                    continue;
                end
                try
                    b = jsondecode(char(b));
                catch
                    continue;
                end
            end
            % serves carried did_v1 documents (did-schema#556): reads the v1 filenavigator/daqreader documents, which keep base.id
            if ~isstruct(b) || ~isfield(b, 'document_class') || ~isfield(b, 'base') ...
                    || ~isfield(b.base, 'id')
                continue;
            end
            cls = char(b.document_class.class_name);
            id = char(b.base.id);
            switch cls
                case 'filenavigator'
                    fn = b.filenavigator;
                    navs(id) = struct('navigator_class', textOf(fn, 'ndi_filenavigator_class'), ...
                        'patterns', {did2.convert.rigfiles.v1Patterns(valueOf(fn, 'fileparameters'))}, ...
                        'probe_map_patterns', {did2.convert.rigfiles.v1Patterns( ...
                            valueOf(fn, 'epochprobemap_fileparameters'))});
                case {'daqreader', 'daqreader_ndr'}
                    r = struct('reader_class', '', 'ndr_reader', '');
                    if isfield(b, 'daqreader')
                        r.reader_class = textOf(b.daqreader, 'ndi_daqreader_class');
                    end
                    if isfield(b, 'daqreader_ndr')
                        r.ndr_reader = textOf(b.daqreader_ndr, 'ndr_reader_string');
                    end
                    readers(id) = r;
                case 'daqmetadatareader'
                    m = struct('reader_class', '', 'pattern', '');
                    if isfield(b, 'daqmetadatareader') && isstruct(b.daqmetadatareader)
                        m.reader_class = textOf(b.daqmetadatareader, 'ndi_daqmetadatareader_class');
                        m.pattern = textOf(b.daqmetadatareader, 'tab_separated_file_parameter');
                    end
                    mdrs(id) = m;
                case 'syncrule'
                    r = struct('id', id, 'rule_class', '', 'parameters', struct(), ...
                        'session_id', textOf(b.base, 'session_id'));
                    if isfield(b, 'syncrule') && isstruct(b.syncrule) && isscalar(b.syncrule)
                        r.rule_class = textOf(b.syncrule, 'ndi_syncrule_class');
                        p = valueOf(b.syncrule, 'parameters');
                        if isstruct(p) && isscalar(p)
                            r.parameters = p;
                        end
                    end
                    rules(id) = r;
                case 'daqsystem'
                    % system_class: v1's ndi_daqsystem_class, held for the
                    % migration's own checks only (a sync mapping endpoint's
                    % objectclass) and never written ([tenets T21 and T22]:
                    % a document never stores a code class name)
                    sysClass = '';
                    if isfield(b, 'daqsystem') && isstruct(b.daqsystem) && isscalar(b.daqsystem)
                        sysClass = textOf(b.daqsystem, 'ndi_daqsystem_class');
                    end
                    sys = struct('id', id, 'name', textOf(b.base, 'name'), ...
                        'session_id', textOf(b.base, 'session_id'), ...
                        'navigator_id', edgeOf(b, 'filenavigator_id'), ...
                        'reader_id', edgeOf(b, 'daqreader_id'), ...
                        'metadata_reader_ids', {edgeFamily(b, 'daqmetadatareader_id')}, ...
                        'system_class', sysClass);
                    if ~isKey(systems, id)
                        systemOrder{end+1} = id; %#ok<AGROW>
                    end
                    systems(id) = sys;
                    for o = [{sys.navigator_id, sys.reader_id}, sys.metadata_reader_ids]
                        if ~isempty(o{1}) && ~isKey(owners, o{1})
                            owners(o{1}) = id;
                        end
                    end
            end
        end
    case 'get'
        navId = char(arg{1});
        if isempty(navId) || ~isKey(navs, navId)
            return;
        end
        out = navs(navId);
        out.reader_class = '';
        out.ndr_reader = '';
        if numel(arg) >= 2 && ~isempty(arg{2}) && isKey(readers, char(arg{2}))
            r = readers(char(arg{2}));
            out.reader_class = r.reader_class;
            out.ndr_reader = r.ndr_reader;
        end
    case 'system'
        id = char(arg);
        if ~isempty(id) && isKey(systems, id)
            out = systems(id);
        end
    case 'systems'
        out = struct('id', {}, 'name', {}, 'session_id', {}, 'navigator_id', {}, ...
            'reader_id', {}, 'metadata_reader_ids', {}, 'system_class', {});
        for k = 1:numel(systemOrder)
            out(end+1) = systems(systemOrder{k}); %#ok<AGROW>
        end
    case 'systemOf'
        out = '';
        id = char(arg);
        if ~isempty(id) && isKey(owners, id)
            out = owners(id);
        end
    case 'metadata'
        id = char(arg);
        if ~isempty(id) && isKey(mdrs, id)
            out = mdrs(id);
        end
    case 'rules'
        out = struct('id', {}, 'rule_class', {}, 'parameters', {});
        sid = char(arg);
        ks = keys(rules);
        for k = 1:numel(ks)
            r = rules(ks{k});
            if strcmp(r.session_id, sid)
                out(end+1) = struct('id', r.id, 'rule_class', r.rule_class, ...
                    'parameters', r.parameters); %#ok<AGROW>
            end
        end
end
end

function v = edgeOf(b, name)
% the first non-empty value of the depends_on entry NAME ('' when none)
v = '';
ids = edgeFamily(b, name, true);
if ~isempty(ids)
    v = ids{1};
end
end

function ids = edgeFamily(b, name, exact)
% the non-empty values of the depends_on entries NAME and NAME_<n>, in order
% of n (the bare entry first); EXACT reads NAME only
if nargin < 3
    exact = false;
end
ids = {};
if ~isstruct(b) || ~isfield(b, 'depends_on') || isempty(b.depends_on)
    return;
end
deps = b.depends_on;
if isstruct(deps)
    deps = num2cell(reshape(deps, 1, []));
end
order = [];
for k = 1:numel(deps)
    d = deps{k};
    if ~isstruct(d) || ~isfield(d, 'name')
        continue;
    end
    nm = char(d.name);
    if strcmp(nm, name)
        n = 0;
    elseif ~exact && startsWith(nm, [name '_']) && ~isempty(nm(numel(name)+2:end)) ...
            && all(isstrprop(nm(numel(name)+2:end), 'digit'))
        n = str2double(nm(numel(name)+2:end));
    else
        continue;
    end
    v = '';
    for f = {'value', 'document_id', 'id'}
        if isfield(d, f{1}) && ~isempty(d.(f{1}))
            v = char(d.(f{1}));
            break;
        end
    end
    if isempty(v)
        continue;
    end
    ids{end+1} = v; %#ok<AGROW>
    order(end+1) = n; %#ok<AGROW>
end
[~, o] = sort(order);
ids = ids(o);
end

function v = valueOf(s, f)
v = [];
if isstruct(s) && isfield(s, f)
    v = s.(f);
end
end

function t = textOf(s, f)
t = '';
v = valueOf(s, f);
if ischar(v) || (isstring(v) && isscalar(v))
    t = char(v);
end
end
