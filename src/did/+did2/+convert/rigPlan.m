function P = rigPlan(systemId)
%RIGPLAN How a v1 rig's documents become its device's epoch file format assertions.
%
%   P = did2.convert.rigPlan(SYSTEMID) reads the batch's v1 `daqsystem` of id
%   SYSTEMID, its `filenavigator`, `daqreader` (or `daqreader_ndr`) and
%   `daqmetadatareader`s (did2.convert.rigFileKinds, loaded by v1_to_v2) and
%   returns, as a struct:
%     device_id    the rig's device entity id: the daqsystem's own id
%     name, session_id, navigator_id, reader_id, metadata_reader_ids
%                  as the v1 daqsystem names them
%     navigator_class  v1's ndi_filenavigator_class, for the migration's
%                  placing of epoch files under their kinds only (an epochdir
%                  navigator's files are matched by their last two path parts,
%                  did2.convert.rigfiles.corpusCheck); never written (T22)
%     found        false when the daqsystem or its navigator is not in the
%                  batch (every other field is then empty)
%     kinds        one entry per v1 navigator pattern (fileparameters), in
%                  v1's order: v1_pattern, pattern (the rig file pattern,
%                  did2.convert.rigfiles.translate), format (the {node, name}
%                  format term, did2.convert.rigFileFormat), stated (both
%                  found), why (when not stated), owner ('', 'navigator',
%                  'reader' or 'metadata'), id (the v1 id the assertion
%                  takes; '' for a kind whose assertion takes a new id) and
%                  role (the {node, name} epoch file role the assertion
%                  states; [] when not stated)
%     unplaced     struct array {id, role, why}: a v1 id no stated kind takes
%     released     struct array {id, role, why}: a v1 id a decision lets go
%
%   WHERE EACH v1 ID GOES. did-schema did_v2_go_forward_class_audit.md, Jess
%   Haley, 2026-12-11:
%     [rig v1 ids go to their assertions]: "the `daqsystem` id goes to the rig
%       `device` entity ...; the `daqmetadatareader` id goes to the format
%       assertion of the file it reads";
%     [rig v1 ids by own file; syncgraph rebuilt] (1): "a v1 `daqreader`'s id
%       goes to the rig's recorded-data epoch file format assertion; a v1
%       `filenavigator`'s id goes to the format assertion of its probe-map
%       file";
%     [PRED rigs settled] (1): the v1 `RayoLabStims` metadata reader "keeps no
%       id under [a rebuilt document may lose its id]".
%   Proposed (not decided), where a line does not say how the kind is found:
%     - the RECORDED-DATA kind is the first kind, in v1's order, whose role
%       (did2.convert.rigFileFormat) is recorded signals;
%     - the navigator's kind is the kind whose v1 pattern is one of the
%       navigator's epochprobemap_fileparameters (whatever its role); when
%       none is, the one kind whose role is probe map (none, or several:
%       unplaced);
%     - a metadata reader's kind is the kind whose v1 pattern is its
%       tab_separated_file_parameter;
%     - a kind two ids would take goes to the first of them (reader, then
%       navigator, then the metadata readers); the other is unplaced.
%   An unplaced id has no successor: the migrators that own it carry their
%   document whole as v1 and report it (rig_v1_id_not_placed).
%
%   THE ROLE EACH KIND STATES. Decided by Jess Haley, 2026-12-27 [rig file
%   kinds state their role]: each epoch file format assertion carries an
%   "epoch file role" condition, and "the format lists in DID-matlab
%   `rigPlan.m` (`isRecordedData`, `isProbeList`) ... go". Decided by Jess
%   Haley, 2026-12-28 [a file's role is what it holds]: the role names what
%   the file holds, so every kind states its own role from
%   did2.convert.rigFileFormat, whichever v1 id its assertion keeps; placing
%   an id never changes a role. The reader is found by role (the first
%   recorded-signals kind). A rig whose kinds hold no probe map (no
%   probe-map kind) has no probe-map kind for the navigator's id to fall
%   back to; v1's own probe-map pattern still names the kind that keeps it
%   ([rig v1 ids by own file; syncgraph rebuilt] (1)), whatever that kind's
%   role: on the VH-Lab visual stimulus rig the navigator's id stays on
%   stimtimes.txt, whose role is stimulus events. No format list is kept
%   here.
%
%   See also did2.convert.rigFileKinds,
%   did2.convert.rigFileFormat, did2.convert.rigfiles.translate.

arguments
    systemId {mustBeTextScalar}
end

P = struct('device_id', '', 'name', '', 'session_id', '', 'navigator_id', '', ...
    'reader_id', '', 'metadata_reader_ids', {{}}, 'system_class', '', 'navigator_class', '', ...
    'found', false, ...
    'kinds', emptyKinds(), ...
    'unplaced', struct('id', {}, 'role', {}, 'why', {}), ...
    'released', struct('id', {}, 'role', {}, 'why', {}));
S = did2.convert.rigFileKinds('system', char(systemId));
if isempty(S)
    return;
end
P.device_id = S.id;
P.name = S.name;
P.session_id = S.session_id;
P.navigator_id = S.navigator_id;
P.reader_id = S.reader_id;
P.metadata_reader_ids = S.metadata_reader_ids;
if isfield(S, 'system_class')
    P.system_class = S.system_class;   % transient: never written (T22)
end
K = did2.convert.rigFileKinds('get', {S.navigator_id, S.reader_id});
if isempty(K)
    return;
end
P.found = true;
P.navigator_class = char(K.navigator_class);   % transient: never written (T22)
kinds = emptyKinds();
for k = 1:numel(K.patterns)
    [pattern, ok, why] = did2.convert.rigfiles.translate(K.patterns{k}, K.navigator_class);
    [format, found, role] = did2.convert.rigFileFormat(K.patterns{k}, K.ndr_reader);
    if ok && ~found
        why = 'no decided format term';
    end
    if ~ok || ~found
        pattern = '';
        format = [];
        role = [];
    end
    kinds(end+1) = struct('v1_pattern', char(K.patterns{k}), 'pattern', char(pattern), ...
        'format', format, 'stated', ok && found, 'why', char(why), ...
        'owner', '', 'id', '', 'role', role); %#ok<AGROW>
end
R = did2.convert.rigFileRoles();

% the reader: the first recorded-signals kind
if ~isempty(S.reader_id)
    k = find(arrayfun(@(x) x.stated && isRole(x.role, R.recorded), kinds), 1);
    [kinds, P] = place(kinds, P, k, S.reader_id, 'reader', ...
        'no stated kind is in a recorded-data format');
end
% the navigator: its probe-map kind
if ~isempty(S.navigator_id)
    k = [];
    for j = 1:numel(K.probe_map_patterns)
        k = find(arrayfun(@(x) x.stated && strcmp(x.v1_pattern, K.probe_map_patterns{j}), kinds), 1);
        if ~isempty(k); break; end
    end
    if isempty(k)
        hits = find(arrayfun(@(x) x.stated && isRole(x.role, R.probeMap), kinds));
        if isscalar(hits); k = hits; end
    end
    [kinds, P] = place(kinds, P, k, S.navigator_id, 'navigator', ...
        'no stated kind is its probe-map file');
end
% the metadata readers: the kind of the file each reads
for j = 1:numel(S.metadata_reader_ids)
    mid = S.metadata_reader_ids{j};
    M = did2.convert.rigFileKinds('metadata', mid);
    if ~isempty(M) && strcmp(M.reader_class, 'ndi.daq.metadatareader.RayoLabStims')
        P.released(end+1) = struct('id', mid, 'role', 'metadata', 'why', ...
            ['the RayoLabStims metadata reader reads nothing from disk and keeps no id ' ...
            '([PRED rigs settled] (1), Jess Haley, 2026-12-11)']);
        continue;
    end
    k = [];
    if ~isempty(M) && ~isempty(M.pattern)
        k = find(arrayfun(@(x) x.stated && strcmp(x.v1_pattern, M.pattern), kinds), 1);
    end
    [kinds, P] = place(kinds, P, k, mid, 'metadata', 'no stated kind is the file it reads');
end
P.kinds = kinds;
end

function [kinds, P] = place(kinds, P, k, id, role, whyNone)
if isempty(k)
    P.unplaced(end+1) = struct('id', id, 'role', role, 'why', whyNone);
    return;
end
if ~isempty(kinds(k).id)
    P.unplaced(end+1) = struct('id', id, 'role', role, 'why', sprintf( ...
        'its kind (%s) already takes the %s''s id', kinds(k).v1_pattern, kinds(k).owner));
    return;
end
kinds(k).id = char(id);
kinds(k).owner = role;
% the kind keeps its own role, what the file holds ([a file's role is what it
% holds], Jess Haley, 2026-12-28): placing an id does not change it
end

function k = emptyKinds()
k = struct('v1_pattern', {}, 'pattern', {}, 'format', {}, 'stated', {}, 'why', {}, ...
    'owner', {}, 'id', {}, 'role', {});
end

function tf = isRole(role, want)
tf = isstruct(role) && isfield(role, 'node') && strcmp(char(role.node), want.node);
end
