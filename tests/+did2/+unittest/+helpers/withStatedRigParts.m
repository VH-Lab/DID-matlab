function bodies = withStatedRigParts(bodies)
%WITHSTATEDRIGPARTS A test batch whose v1 rigs carry the navigator and reader they name.
%
%   BODIES = did2.unittest.helpers.withStatedRigParts(BODIES) appends to the
%   cell array BODIES of v1 document structs, for each v1 `daqsystem` whose
%   `filenavigator_id` or `daqreader_id` names a document BODIES does not
%   hold, that document: a `filenavigator` (ndi.file.navigator.epochdir
%   over reference.txt, the Intan .rhd files and vhintan_channelgrouping.txt,
%   the last its probe map) and a `daqreader` (ndi.daq.reader.mfdaq.intan),
%   in the daqsystem's session, as NDI's writers make them (the shapes of
%   testStatedRigs' intanRig, B's vhintan rig).
%
%   A v1 daqsystem always names both (NDI's template requires them), and the
%   migration states a rig from them: its `device` entity keeps the
%   daqsystem's id, the reader's id goes to the recorded-data (Intan RHD
%   format) assertion and the navigator's to the probe-map (VH-Lab channel
%   grouping format) assertion (did-schema did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-10 [DAQ setup is statements about the rig],
%   2026-12-11 [rig v1 ids go to their assertions]). Without them the rig is
%   carried as v1 (carry-213). Until 2026-12-15 [configuration shape
%   removed] fixtures could name the two ids alone, because the
%   configuration shape kept them as edges whatever the batch held.
%
%   Documents BODIES already holds are left as they are; a daqsystem that
%   names no navigator or reader gets none. BODIES may be one v1 struct: it
%   is returned unchanged when nothing is added, else as a cell with the
%   parts after it.
%
%   See also: did2.convert.rigPlan, did2.unittest.testStatedRigs.

wasCell = iscell(bodies);
if ~wasCell
    bodies = {bodies};
end
have = cellfun(@idOf, bodies, 'UniformOutput', false);
added = {};
for k = 1:numel(bodies)
    b = bodies{k};
    if ~strcmp(classOf(b), 'daqsystem')
        continue;
    end
    sid = '';
    stamp = '2024-05-01T00:00:00.000Z';
    if isfield(b, 'base') && isstruct(b.base)
        if isfield(b.base, 'session_id'); sid = char(b.base.session_id); end
        if isfield(b.base, 'datestamp') && ~isempty(b.base.datestamp)
            stamp = char(b.base.datestamp);
        end
    end
    navId = edge(b, 'filenavigator_id');
    if ~isempty(navId) && ~any(strcmp(have, navId))
        added{end+1} = navigator(navId, sid, stamp); %#ok<AGROW>
        have{end+1} = navId; %#ok<AGROW>
    end
    rdrId = edge(b, 'daqreader_id');
    if ~isempty(rdrId) && ~any(strcmp(have, rdrId))
        added{end+1} = reader(rdrId, sid, stamp); %#ok<AGROW>
        have{end+1} = rdrId; %#ok<AGROW>
    end
end
if isempty(added)
    if ~wasCell
        bodies = bodies{1};
    end
    return;
end
bodies = [reshape(bodies, 1, []), added];
end

function v1 = navigator(id, sid, stamp)
v1 = struct('document_class', struct('class_name', 'filenavigator'), ...
    'base', struct('id', id, 'session_id', sid, 'name', '', 'datestamp', stamp), ...
    'filenavigator', struct('ndi_filenavigator_class', 'ndi.file.navigator.epochdir', ...
        'fileparameters', '{ ''reference.txt'', ''.*\.rhd\>'', ''vhintan_channelgrouping.txt'' }', ...
        'epochprobemap_class', 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', ...
        'epochprobemap_fileparameters', '{ ''vhintan_channelgrouping.txt'' }'));
end

function v1 = reader(id, sid, stamp)
v1 = struct('document_class', struct('class_name', 'daqreader'), ...
    'base', struct('id', id, 'session_id', sid, 'name', '', 'datestamp', stamp), ...
    'daqreader', struct('ndi_daqreader_class', 'ndi.daq.reader.mfdaq.intan'));
end

function c = classOf(b)
c = '';
if isstruct(b) && isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    c = char(b.document_class.class_name);
end
end

function id = idOf(b)
id = '';
if isstruct(b) && isfield(b, 'base') && isstruct(b.base) && isfield(b.base, 'id')
    id = char(b.base.id);
elseif isstruct(b) && isfield(b, 'id')
    id = char(b.id);
end
end

function v = edge(b, name)
% the value of B's depends_on entry NAME ('' when none); fixtures spell the
% value `value` (NDI's writers) or `id`
v = '';
if ~isfield(b, 'depends_on') || isempty(b.depends_on)
    return;
end
d = b.depends_on;
if iscell(d); d = [d{:}]; end
for k = 1:numel(d)
    if isfield(d(k), 'name') && strcmp(char(d(k).name), name)
        for f = {'value', 'id'}
            if isfield(d(k), f{1}) && ~isempty(d(k).(f{1}))
                v = char(d(k).(f{1}));
                return;
            end
        end
    end
end
end
