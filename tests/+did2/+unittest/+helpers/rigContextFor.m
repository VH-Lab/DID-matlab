function ctx = rigContextFor(v1)
%RIGCONTEXTFOR The v1 rig a lone rig-family test fixture is migrated beside.
%
%   CTX = did2.unittest.helpers.rigContextFor(V1) is a cell of v1 document
%   structs to migrate beside the one v1 document V1 so that, a rig being
%   stated, V1 has the rig it belongs to (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10 [DAQ setup is
%   statements about the rig], 2026-12-11 [rig v1 ids go to their
%   assertions], [rig clock alignment shape], [every device pair aligned]):
%
%     filenavigator      a daqsystem naming it, and a reader whose class
%                        reads the navigator's recorded files
%     daqreader,         a navigator whose files that reader reads, and a
%     daqreader_ndr      daqsystem naming both
%     daqmetadatareader  the NewStim stimulus rig (navigator over its
%                        stims.mat, stimtimes.txt and Spike2 files, its
%                        reader) and a daqsystem naming all three
%     syncrule           two rigs of its session (a filefind rule's own
%                        daqsystem1 and daqsystem2 names, else two others)
%     daqsystem          when it names metadata readers: the NewStim
%                        stimulus rig's navigator and reader under the ids
%                        it names, and a NewStim metadata reader for each;
%                        otherwise {} (withStatedRigParts adds an Intan
%                        rig's navigator and reader)
%     anything else      {}
%
%   The shapes are the corpora's rigs, as testStatedRigs builds them (B's
%   vhintan, vhvis_spike2 and vhspike2, Dab's NDR `dabrowska` rig). Until
%   2026-12-15 [configuration shape removed] each of these documents was
%   converted alone, its rig named by edges whatever the batch held; stated,
%   a lone one is carried (carry-213, carry-214).
%
%   Every context id starts 'ctx_', and every context rig is in session
%   sess_0001.
%
%   See also: did2.unittest.helpers.withStatedRigParts.

ctx = {};
if ~isstruct(v1) || ~isfield(v1, 'document_class')
    return;
end
cls = char(v1.document_class.class_name);
id = '';
if isfield(v1, 'base') && isfield(v1.base, 'id'); id = char(v1.base.id); end
switch cls
    case 'daqsystem'
        md = {};
        navId = '';
        rdrId = '';
        if isfield(v1, 'depends_on')
            d = v1.depends_on;
            if iscell(d); d = [d{:}]; end
            for k = 1:numel(d)
                nm = char(d(k).name);
                val = '';
                if isfield(d(k), 'value') && ~isempty(d(k).value); val = char(d(k).value); end
                if strcmp(nm, 'filenavigator_id'); navId = val; end
                if strcmp(nm, 'daqreader_id'); rdrId = val; end
                if startsWith(nm, 'daqmetadatareader_id') && ~isempty(val)
                    md{end+1} = val; %#ok<AGROW>
                end
            end
        end
        if ~isempty(md) && ~isempty(navId) && ~isempty(rdrId)
            ctx = {visNavigator(navId), ...
                reader(rdrId, 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2')};
            for k = 1:numel(md)
                ctx{end+1} = newStimReader(md{k}); %#ok<AGROW>
            end
        end
    case 'filenavigator'
        cls1 = '';
        if isfield(v1, 'filenavigator') && isfield(v1.filenavigator, 'fileparameters')
            cls1 = char(v1.filenavigator.fileparameters);
        end
        if contains(cls1, '#\.mat\>')
            rdr = ndrReader(['ctx_rdr_' id], 'dabrowska');
        elseif contains(cls1, '.smr')
            rdr = reader(['ctx_rdr_' id], 'ndi.daq.reader.mfdaq.cedspike2');
        else
            rdr = reader(['ctx_rdr_' id], 'ndi.daq.reader.mfdaq.intan');
        end
        ctx = {rdr, daqsystem(['ctx_daq_' id], ['ctxrig_' id], id, ['ctx_rdr_' id], {})};
    case {'daqreader', 'daqreader_ndr'}
        rc = '';
        if isfield(v1, 'daqreader') && isfield(v1.daqreader, 'ndi_daqreader_class')
            rc = char(v1.daqreader.ndi_daqreader_class);
        end
        if strcmp(cls, 'daqreader_ndr')
            nav = navigator(['ctx_nav_' id], 'ndi.file.navigator', ...
                '{ ''#\.mat\>'', ''#\.epochprobemap.txt\>'' }', ...
                'ndi.epoch.epochprobemap_daqsystem', '{ ''(.*)epochprobemap.txt'' }');
        elseif contains(rc, 'cedspike2')
            nav = spike2Navigator(['ctx_nav_' id]);
        elseif contains(rc, 'vhlabvisspike2')
            nav = visNavigator(['ctx_nav_' id]);
        else
            nav = intanNavigator(['ctx_nav_' id]);
        end
        ctx = {nav, daqsystem(['ctx_daq_' id], ['ctxrig_' id], ['ctx_nav_' id], id, {})};
    case 'daqmetadatareader'
        ctx = {visNavigator(['ctx_nav_' id]), ...
            reader(['ctx_rdr_' id], 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2'), ...
            daqsystem(['ctx_daq_' id], ['ctxrig_' id], ['ctx_nav_' id], ['ctx_rdr_' id], {id})};
    case 'syncrule'
        names = {['ctxrig_a_' id], ['ctxrig_b_' id]};
        p = struct();
        if isfield(v1, 'syncrule') && isfield(v1.syncrule, 'parameters') && isstruct(v1.syncrule.parameters)
            p = v1.syncrule.parameters;
        end
        if isfield(p, 'daqsystem1') && isfield(p, 'daqsystem2')
            names = {char(p.daqsystem1), char(p.daqsystem2)};
        end
        sid = 'sess_0001';
        if isfield(v1, 'base') && isfield(v1.base, 'session_id') && ~isempty(v1.base.session_id)
            sid = char(v1.base.session_id);
        end
        ctx = {intanNavigator(['ctx_nav_a_' id]), reader(['ctx_rdr_a_' id], 'ndi.daq.reader.mfdaq.intan'), ...
            daqsystem(['ctx_daq_a_' id], names{1}, ['ctx_nav_a_' id], ['ctx_rdr_a_' id], {}, sid), ...
            spike2Navigator(['ctx_nav_b_' id]), reader(['ctx_rdr_b_' id], 'ndi.daq.reader.mfdaq.cedspike2'), ...
            daqsystem(['ctx_daq_b_' id], names{2}, ['ctx_nav_b_' id], ['ctx_rdr_b_' id], {}, sid)};
end
ctx = cellfun(@(b) jsondecode(jsonencode(b)), ctx, 'UniformOutput', false);
end

function b = base(id, sid)
if nargin < 2; sid = 'sess_0001'; end
b = struct('id', id, 'session_id', sid, 'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
end

function v1 = navigator(id, cls, patterns, mapClass, mapPatterns)
v1 = struct('document_class', struct('class_name', 'filenavigator'), 'base', base(id), ...
    'filenavigator', struct('ndi_filenavigator_class', cls, 'fileparameters', patterns, ...
        'epochprobemap_class', mapClass, 'epochprobemap_fileparameters', mapPatterns));
end

function v1 = intanNavigator(id)
v1 = navigator(id, 'ndi.file.navigator.epochdir', ...
    '{ ''reference.txt'', ''.*\.rhd\>'', ''vhintan_channelgrouping.txt'' }', ...
    'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', '{ ''vhintan_channelgrouping.txt'' }');
end

function v1 = spike2Navigator(id)
v1 = navigator(id, 'ndi.file.navigator.epochdir', ...
    '{ ''reference.txt'', ''.*\.smr\>'', ''vhspike2_channelgrouping.txt'' }', ...
    'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', '{ ''vhspike2_channelgrouping.txt'' }');
end

function v1 = visNavigator(id)
v1 = navigator(id, 'ndi.file.navigator.epochdir', ...
    '{ ''reference.txt'', ''stimtimes.txt'', ''verticalblanking.txt'', ''stims.mat'', ''spike2data.smr'' }', ...
    'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', '{ ''stimtimes.txt'' }');
end

function v1 = reader(id, cls)
v1 = struct('document_class', struct('class_name', 'daqreader'), 'base', base(id), ...
    'daqreader', struct('ndi_daqreader_class', cls));
end

function v1 = newStimReader(id)
v1 = struct('document_class', struct('class_name', 'daqmetadatareader'), 'base', base(id), ...
    'daqmetadatareader', struct('ndi_daqmetadatareader_class', 'ndi.daq.metadatareader.NewStimStims', ...
        'tab_separated_file_parameter', 'stims.mat'));
end

function v1 = ndrReader(id, readerString)
v1 = struct('document_class', struct('class_name', 'daqreader_ndr'), 'base', base(id), ...
    'daqreader', struct('ndi_daqreader_class', 'ndi.daq.reader.mfdaq.ndr'), ...
    'daqreader_ndr', struct('ndr_reader_string', readerString, ...
        'ndi_daqreader_ndr_class', 'ndi.daq.reader.mfdaq.ndr'));
end

function v1 = daqsystem(id, name, navId, readerId, mdIds, sid)
if nargin < 6; sid = 'sess_0001'; end
names = {'filenavigator_id', 'daqreader_id', 'daqmetadatareader_id'};
values = {navId, readerId, ''};
for k = 1:numel(mdIds)
    names{end+1} = sprintf('daqmetadatareader_id_%d', k); %#ok<AGROW>
    values{end+1} = mdIds{k}; %#ok<AGROW>
end
b = base(id, sid);
b.name = name;
v1 = struct('document_class', struct('class_name', 'daqsystem'), ...
    'depends_on', struct('name', names, 'value', values), 'base', b, ...
    'daqsystem', struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq'));
end
