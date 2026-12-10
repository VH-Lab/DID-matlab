function [v1, spec, isRig] = rigInverse(CLASS, bodies, ctx)
%RIGINVERSE The v1 daq document rebuilt from the rig statements ([DAQ setup is statements about the rig]).
%
%   [V1, SPEC, ISRIG] = rigInverse(CLASS, BODIES, CTX): CLASS is 'daqsystem',
%   'filenavigator', 'daqreader', 'daqreader_ndr' or 'daqmetadatareader';
%   BODIES are the documents the source became; CTX the batch context
%   (batchContext), needed by 'daqsystem' to find the statements its device
%   holds. ISRIG is false (and V1 empty) when BODIES are not the rig shape,
%   so the caller reads the configuration-class shape as before.
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the rig]
%   (did-schema did_v2_go_forward_class_audit.md; #414). The v1 class strings
%   come back from the term table (did2.convert.rigStatementTerms): the
%   reader class and NDR string from (recording file format, reading
%   program), the FIRST row of a pair, so an NDR reader nickname comes back
%   as its canonical string (the accepted loss of the decision). A reader or
%   metadata reader written by v1 with the "any session" sentinel comes back
%   in its rig's session (daq_B_spec OPEN-7, not decided): recorded in
%   spec.unplaced as a difference, not hidden.
v1 = struct();
spec = emptySpec();
isRig = false;
T = did2.convert.rigStatementTerms();
ix = did2.convert.rigStatementIndex(bodies);
if ix.roleOf.Count == 0
    return;
end
isRig = true;
switch CLASS
    case 'daqsystem'
        dev = [];
        for k = 1:numel(bodies)
            if isEntityOfType(bodies{k}, 'device'); dev = bodies{k}; end
        end
        if isempty(dev)
            spec.unplaced{end+1} = 'no rig device was emitted';
            return;
        end
        devId = char(did2.document.idOf(dev));
        allIx = ix;
        if isstruct(ctx) && isfield(ctx, 'docs')
            allIx = did2.convert.rigStatementIndex(ctx.docs);
        end
        e = struct();
        if isKey(allIx.byDevice, devId); e = allIx.byDevice(devId); end
        cls = '';
        if isfield(e, 'equipment_type')
            val = did2.convert.rigStatementValue(allIx.statements(e.equipment_type{1}));
            cls = classFor(T.systems, val);
        end
        if isempty(cls)
            spec.unplaced{end+1} = 'the rig''s Equipment Type names no v1 daqsystem class';
        end
        names = {'filenavigator_id', 'daqreader_id', 'daqmetadatareader_id'};
        values = {firstOf(e, 'recording_file_pattern'), firstOf(e, 'recording_file_format'), ''};
        if isfield(e, 'stimulus_parameter_file_format')
            md = e.stimulus_parameter_file_format;
            for k = 1:numel(md)
                names{end+1} = sprintf('daqmetadatareader_id_%d', k); %#ok<AGROW>
                values{end+1} = md{k}; %#ok<AGROW>
            end
        end
        base = rebuildBase(dev);
        v1.document_class = struct('class_name', CLASS);
        v1.depends_on = struct('name', names, 'value', values);
        v1.base = struct('id', base.id, 'session_id', base.session_id, ...
            'name', fieldText(did2.document.blockOf(dev, 'entity'), 'name'), ...
            'datestamp', base.datestamp);
        v1.daqsystem = struct('ndi_daqsystem_class', cls);
    case 'filenavigator'
        st = primary(ix, 'recording_file_pattern', spec);
        if isempty(st); spec.unplaced{end+1} = 'no recording file pattern was emitted'; return; end
        e = ix.byDevice(ix.deviceOf(char(did2.document.idOf(st))));
        pats = did2.convert.rigStatementValue(st);
        grouping = '';
        if isfield(e, 'epoch_file_grouping')
            grouping = classFor(T.navigators, did2.convert.rigStatementValue(ix.statements(e.epoch_file_grouping{1})));
        end
        mapPats = {};
        if isfield(e, 'probe_map_file_pattern')
            mapPats = did2.convert.rigStatementValue(ix.statements(e.probe_map_file_pattern{1}));
        end
        mapClass = '';
        if isfield(e, 'probe_map_file_format')
            mapClass = classFor(T.probe_maps, did2.convert.rigStatementValue(ix.statements(e.probe_map_file_format{1})));
        end
        base = rebuildBase(st);
        v1.document_class = struct('class_name', CLASS);
        v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
            'datestamp', base.datestamp);
        v1.filenavigator = struct('ndi_filenavigator_class', grouping, ...
            'fileparameters', cell2strOf(pats), 'epochprobemap_class', mapClass, ...
            'epochprobemap_fileparameters', cell2strOf(mapPats));
    case {'daqreader', 'daqreader_ndr'}
        st = primary(ix, 'recording_file_format', spec);
        if isempty(st); spec.unplaced{end+1} = 'no recording file format was emitted'; return; end
        fmt = did2.convert.rigStatementValue(st);
        dev = ix.deviceOf(char(did2.document.idOf(st)));
        swName = '';
        if isKey(ix.readBy, dev)
            for k = 1:numel(bodies)
                if strcmp(char(did2.document.idOf(bodies{k})), ix.readBy(dev))
                    swName = fieldText(did2.document.blockOf(bodies{k}, 'entity'), 'name');
                end
            end
            if isempty(swName) && isstruct(ctx)
                b = ctxDoc(ctx, ix.readBy(dev));
                if ~isempty(b); swName = fieldText(did2.document.blockOf(b, 'entity'), 'name'); end
            end
        end
        row = [];
        for k = 1:numel(T.readers)
            r = T.readers(k);
            key = T.software(strcmp({T.software.key}, r.software)).name;
            if isstruct(fmt) && sameName(fmt, r) && strcmp(key, swName)
                row = r;
                break;
            end
        end
        if isempty(row)
            spec.unplaced{end+1} = 'no v1 reader class for this recording file format and reading program';
            return;
        end
        base = rebuildBase(st);
        v1.document_class = struct('class_name', CLASS);
        v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
            'datestamp', base.datestamp);
        v1.daqreader = struct('ndi_daqreader_class', row.v1_class);
        if strcmp(CLASS, 'daqreader_ndr')
            v1.daqreader_ndr = struct('ndr_reader_string', row.reader_string, ...
                'ndi_daqreader_ndr_class', row.v1_class);
        elseif ~isempty(row.reader_string)
            v1.daqreader.reader_string = row.reader_string;
        end
    case 'daqmetadatareader'
        st = primary(ix, 'stimulus_parameter_file_format', spec);
        if isempty(st); spec.unplaced{end+1} = 'no stimulus parameter file format was emitted'; return; end
        [fmt, pattern] = did2.convert.rigStatementValue(st);
        cls = classFor(T.metadata, fmt);
        if isempty(cls)
            spec.unplaced{end+1} = 'the stimulus parameter file format names no v1 metadata reader class';
        end
        base = rebuildBase(st);
        v1.document_class = struct('class_name', CLASS);
        v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
            'datestamp', base.datestamp);
        v1.daqmetadatareader = struct('ndi_daqmetadatareader_class', cls, ...
            'tab_separated_file_parameter', pattern);
end
end

function st = primary(ix, role, ~)
st = [];
ids = ix.roleOf.keys();
for k = 1:numel(ids)
    if strcmp(ix.roleOf(ids{k}), role)
        st = ix.statements(ids{k});
        return;
    end
end
end

function v = firstOf(e, role)
v = '';
if isfield(e, role) && ~isempty(e.(role)); v = e.(role){1}; end
end

function cls = classFor(rows, val)
cls = '';
if ~isstruct(val); return; end
for k = 1:numel(rows)
    if sameName(val, rows(k))
        cls = rows(k).v1_class;
        return;
    end
end
end

function tf = sameName(val, row)
vn = ''; vm = '';
if isfield(val, 'node'); vn = strtrim(char(val.node)); end
if isfield(val, 'name'); vm = strtrim(char(val.name)); end
if ~isempty(vn) && ~isempty(row.node)
    tf = strcmpi(vn, row.node);
else
    tf = strcmpi(vm, row.name);
end
end
