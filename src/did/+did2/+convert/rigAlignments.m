function A = rigAlignments(sessionId)
%RIGALIGNMENTS The "temporally aligned with" relations a session's v1 sync rules become.
%
%   A = did2.convert.rigAlignments(SESSIONID) reads the batch's v1 `syncrule`
%   and `daqsystem` documents of session SESSIONID (did2.convert.rigFileKinds)
%   and returns one row per relation between two rig devices, a struct array
%   with fields:
%     id          the relation's id: the rule's own v1 id, or (for every
%                 filematch pair but the first) one derived from the rule's id
%                 and the pair (did2.convert.contentId), so a clock mapping
%                 finds it again
%     rule_id, rule_class
%                 the v1 syncrule it comes from
%     child_id, parent_id
%                 the rig devices (each the v1 daqsystem's id)
%     technique   the {node, name} of the relation's `method.term`
%     min_paths   the rule's number_fullpath_matches ([] when it has none)
%   A rule whose rigs cannot be named (a filefind naming a system the session
%   does not hold once) becomes no row.
%
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11:
%   [rig clock alignment shape] (2): "a `filefind` rule becomes a
%     `directed_relation` from `daqsystem1`'s rig (child) to `daqsystem2`'s rig
%     (parent), its `method` the synchronization file technique with the
%     `number_fullpath_matches` value as a parameter; the file name is not
%     stored";
%   [every device pair aligned]: "a `filematch` sync rule becomes one
%     "temporally aligned with" (EMPTY:0000440) relation, with the shared
%     recording file clock alignment technique and its minimum matching file
%     paths parameter, between every pair of acquisition devices in the
%     session";
%   [rig v1 ids by own file; syncgraph rebuilt] (2): "a `filematch` rule's
%     relation ... has as child the rig whose name sorts first";
%   [clock alignment terms] (2): EMPTY:0000557 "shared recording file clock
%     alignment", EMPTY:0000558 "synchronization file clock alignment", the
%     setting EMPTY:0000431 "minimum matching file paths".
%   Proposed (not decided): a filematch rule's own v1 id goes to the relation
%   of its first pair (the two names that sort first); the session's
%   acquisition devices are its v1 daqsystems that have a name and a
%   navigator in the batch (the ones migrators_j.daqsystem turns into a
%   device); a rule of another class becomes no relation (no corpus has one,
%   [corpora first]).
%
%   See also did2.convert.rigFileKinds, migrators_j.syncrule,
%   migrators_j.syncrule_mapping.

arguments
    sessionId {mustBeTextScalar}
end

A = struct('id', {}, 'rule_id', {}, 'rule_class', {}, 'child_id', {}, 'parent_id', {}, ...
    'technique', {}, 'min_paths', {});
sid = char(sessionId);
S = did2.convert.rigFileKinds('systems');
keep = false(1, numel(S));
for k = 1:numel(S)
    keep(k) = strcmp(S(k).session_id, sid) && ~isempty(S(k).name) ...
        && ~isempty(did2.convert.rigFileKinds('get', {S(k).navigator_id, S(k).reader_id}));
end
S = S(keep);
[~, order] = sort({S.name});
S = S(order);
R = did2.convert.rigFileKinds('rules', sid);
for r = 1:numel(R)
    p = R(r).parameters;
    minPaths = [];
    if isfield(p, 'number_fullpath_matches') && isnumeric(p.number_fullpath_matches) ...
            && isscalar(p.number_fullpath_matches)
        minPaths = double(p.number_fullpath_matches);
    end
    switch R(r).rule_class
        case 'ndi.time.syncrule.filefind'
            a = systemNamed(S, textParam(p, 'daqsystem1'));
            b = systemNamed(S, textParam(p, 'daqsystem2'));
            if isempty(a) || isempty(b)
                continue;
            end
            A(end+1) = struct('id', R(r).id, 'rule_id', R(r).id, ...
                'rule_class', R(r).rule_class, 'child_id', a, 'parent_id', b, ...
                'technique', struct('node', 'EMPTY:0000558', ...
                    'name', 'synchronization file clock alignment'), ...
                'min_paths', minPaths); %#ok<AGROW>
        case 'ndi.time.syncrule.filematch'
            first = true;
            for i = 1:numel(S)
                for j = i+1:numel(S)
                    if first
                        id = R(r).id;
                        first = false;
                    else
                        id = did2.convert.contentId('rig clock alignment', struct( ...
                            'rule_id', R(r).id, 'child_id', S(i).id, 'parent_id', S(j).id));
                    end
                    A(end+1) = struct('id', id, 'rule_id', R(r).id, ...
                        'rule_class', R(r).rule_class, 'child_id', S(i).id, ...
                        'parent_id', S(j).id, ...
                        'technique', struct('node', 'EMPTY:0000557', ...
                            'name', 'shared recording file clock alignment'), ...
                        'min_paths', minPaths); %#ok<AGROW>
                end
            end
    end
end
end

function id = systemNamed(S, name)
id = '';
if isempty(name)
    return;
end
hit = strcmp({S.name}, name);
if nnz(hit) == 1
    id = S(hit).id;
end
end

function t = textParam(p, f)
t = '';
if isstruct(p) && isfield(p, f) && (ischar(p.(f)) || (isstring(p.(f)) && isscalar(p.(f))))
    t = strtrim(char(p.(f)));
end
end
