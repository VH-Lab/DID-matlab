function out = rigFileKinds(action, arg)
%RIGFILEKINDS The batch's v1 navigators and readers, for the rig migrator.
%
%   did2.convert.rigFileKinds('reset') empties the index.
%   did2.convert.rigFileKinds('load', BODIES) indexes the v1 `filenavigator`,
%   `daqreader` and `daqreader_ndr` documents of the cell BODIES (structs, or
%   JSON text) by base.id.
%   K = did2.convert.rigFileKinds('get', {NAVIGATORID, READERID}) is a struct
%   with fields navigator_class, patterns (cellstr, v1's fileparameters),
%   reader_class and ndr_reader ('' when unknown); K is [] when the
%   navigator is not in the batch.
%
%   migrators_j.daqsystem reads it to state the rig's epoch file format
%   assertions (did-schema did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-11 [rig output file format assertions], [epoch file format
%   variable], [terms owed by today's decisions]): a v1 daqsystem names its
%   navigator and reader by id only.
%
%   See also did2.convert.rigFileFormat, did2.convert.rigfiles.translate.

arguments
    action (1,:) char {mustBeMember(action, {'reset', 'load', 'get'})}
    arg = []
end

persistent navs readers
if isempty(navs) || ~isa(navs, 'containers.Map')
    navs = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if isempty(readers) || ~isa(readers, 'containers.Map')
    readers = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
out = [];
switch action
    case 'reset'
        navs = containers.Map('KeyType', 'char', 'ValueType', 'any');
        readers = containers.Map('KeyType', 'char', 'ValueType', 'any');
    case 'load'
        bodies = arg;
        if isstruct(bodies); bodies = num2cell(bodies); end
        for k = 1:numel(bodies)
            b = bodies{k};
            if ischar(b) || (isstring(b) && isscalar(b))
                if ~contains(b, '"filenavigator"') && ~contains(b, '"daqreader')
                    continue;
                end
                try
                    b = jsondecode(char(b));
                catch
                    continue;
                end
            end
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
                        'patterns', {did2.convert.rigfiles.v1Patterns(valueOf(fn, 'fileparameters'))});
                case {'daqreader', 'daqreader_ndr'}
                    r = struct('reader_class', '', 'ndr_reader', '');
                    if isfield(b, 'daqreader')
                        r.reader_class = textOf(b.daqreader, 'ndi_daqreader_class');
                    end
                    if isfield(b, 'daqreader_ndr')
                        r.ndr_reader = textOf(b.daqreader_ndr, 'ndr_reader_string');
                    end
                    readers(id) = r;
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
end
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
