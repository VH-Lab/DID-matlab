function [v1, spec] = statedRigInverse(className, bodies, ctx)
%STATEDRIGINVERSE Rebuild a v1 rig document from the rig's stated facts.
%
%   [V1, SPEC] = statedRigInverse(CLASSNAME, BODIES, CTX) rebuilds the v1
%   `daqsystem`, `filenavigator`, `daqreader` or `daqmetadatareader`
%   (CLASSNAME) whose documents, a rig being stated, are BODIES: for a daqsystem its device
%   entity (which keeps the v1 id), its "participates in" relation and the
%   "epoch file format" assertions no other v1 document's id went to; for the
%   others, the one format assertion that keeps their id
%   (did2.convert.rigPlan). CTX is the whole batch (did2.convert.roundtrip.
%   wholeBatch), read for the device's other assertions.
%
%   WHAT IS REBUILT. did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-10 [DAQ setup is statements about the rig] and 2026-12-11 [tenets
%   T21 and T22] (T22: "A document never stores a code class name"): the
%   rig's facts are its name, its session, its epoch file formats and their
%   patterns; NDI chooses its classes in code from them. So the base (id,
%   session, name, creation time) and the daqsystem's edges are rebuilt; a
%   v1 class name, and a v1 file pattern in v1's own spelling, are not stored
%   and are left empty, so the comparison lists them. The class names are an
%   accepted loss under T22 (did2.convert.roundtrip.wholeBatch, 'class name
%   not stored (T22)'), and so are the pattern spellings ('v1 file pattern
%   spelling': [one defined file pattern syntax], [epochs are equal stems],
%   whose corpus check proves the translated patterns' file and epoch sets).
%   The daqsystem's edges are read from its device's format assertions in
%   CTX. Its reader's is the first recorded-signals kind and its metadata
%   readers' the stimulus-parameters kinds, by the role each states (Decided
%   by Jess Haley, 2026-12-27 [rig file kinds state their role];
%   private/rigRoleOf), as did2.convert.rigPlan places them. Its navigator's
%   is read by format whether or not roles are stated, the one in a probe
%   list or stimulus trigger times format (the first), else the first in the VH-Lab
%   reference list format: since [a file's role is what it holds] (Jess
%   Haley, 2026-12-28) a role names what the file holds, so no role singles
%   out the kind v1's own probe-map pattern names (private/rigNavigatorOf).
%   A device none of whose assertions states a role (migrated before the
%   roles) is read by format throughout: its reader's is the first in a
%   recorded-data format, its metadata readers' those in the NewStim
%   stimulus record MAT layout (Proposed, not decided).
%
%   See also did2.convert.roundtrip.daqsystem, did2.convert.rigPlan.

spec = emptySpec();
v1 = struct();
used = false(1, numel(bodies));
if strcmp(className, 'daqsystem')
    k = find(cellfun(@(b) isEntityOfType(b, 'device'), bodies), 1);
    if isempty(k)
        spec.unplaced{end+1} = 'no device entity was emitted';
        return;
    end
    dev = bodies{k};
    used(k) = true;
    devId = char(did2.document.idOf(dev));
    for j = 1:numel(bodies)
        if used(j); continue; end
        b = bodies{j};
        if any(strcmp(edgeIds(b, 'entity_id'), devId)) || any(strcmp(edgeIds(b, 'child_id'), devId))
            used(j) = true;   % its format assertions, its participation, its marker
        end
    end
    base = rebuildBase(dev);
    A = deviceAssertions(devId, bodies, ctx);
    if any(~cellfun(@isempty, {A.role}))
        % the roles the assertions state ([rig file kinds state their role]):
        % rigPlan gives the reader's id to the first recorded-signals kind, a
        % metadata reader's to a stimulus-parameters kind
        rdr = pickRole(A, 'EMPTY:0000601');
        md = A(strcmp({A.role}, 'EMPTY:0000603'));
    else
        rdr = pick(A, {'EMPTY:0000549', 'openminds:contentTypes/application_vnd.spike2.sonpy.son', ...
            'EMPTY:0000556'});
        md = A(strcmp({A.node}, 'EMPTY:0000585'));
    end
    % the navigator's: by format, with or without roles ([a file's role is
    % what it holds])
    nav = pick(A, {'EMPTY:0000551', 'EMPTY:0000552', 'EMPTY:0000553'});
    if isempty(nav)
        nav = pick(A, {'EMPTY:0000550'});
    end
    names = {'filenavigator_id', 'daqreader_id', 'daqmetadatareader_id'};
    values = {nav, rdr, ''};
    for j = 1:numel(md)
        names{end+1} = sprintf('daqmetadatareader_id_%d', j); %#ok<AGROW>
        values{end+1} = md(j).id; %#ok<AGROW>
    end
    v1.document_class = struct('class_name', 'daqsystem');
    v1.depends_on = struct('name', names, 'value', values);
    v1.base = struct('id', base.id, 'session_id', base.session_id, ...
        'name', fieldText(did2.document.blockOf(dev, 'entity'), 'name'), ...
        'datestamp', base.datestamp);
    v1.daqsystem = struct('ndi_daqsystem_class', '');
else
    k = find(cellfun(@(b) strcmp(classNameOf(b), 'assertion'), bodies), 1);
    if isempty(k)
        spec.unplaced{end+1} = 'no epoch file format assertion was emitted';
        return;
    end
    used(k) = true;
    base = rebuildBase(bodies{k});
    v1.document_class = struct('class_name', className);
    v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
        'datestamp', base.datestamp);
    switch className
        case 'filenavigator'
            v1.filenavigator = struct('ndi_filenavigator_class', '', 'fileparameters', '', ...
                'epochprobemap_class', '', 'epochprobemap_fileparameters', '');
        case 'daqreader'
            v1.daqreader = struct('ndi_daqreader_class', '');
        case 'daqmetadatareader'
            v1.daqmetadatareader = struct('ndi_daqmetadatareader_class', '', ...
                'tab_separated_file_parameter', '');
    end
end
for j = find(~used)
    spec.unplaced{end+1} = sprintf('emitted document %d (%s) has no role in a v1 %s', ...
        j, classNameOf(bodies{j}), className); %#ok<AGROW>
end
end

function A = deviceAssertions(devId, bodies, ctx)
% the device's "epoch file format" assertions, from BODIES and CTX: {id, node}
A = struct('id', {}, 'node', {}, 'role', {});
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
cands = bodies;
if ~isempty(ctx)
    for j = ctxReferrers(ctx, devId)
        cands{end+1} = ctx.docs{j}; %#ok<AGROW>
    end
end
for j = 1:numel(cands)
    b = cands{j};
    if ~strcmp(classNameOf(b), 'assertion') || ~any(strcmp(edgeIds(b, 'entity_id'), devId))
        continue;
    end
    txt = jsonencode(b);
    if ~contains(txt, 'EMPTY:0000548') && ~contains(txt, '"epoch file format"')
        continue;
    end
    id = char(did2.document.idOf(b));
    if isKey(seen, id); continue; end
    seen(id) = true;
    [~, value] = statementTerm(b);
    A(end+1) = struct('id', id, 'node', value, 'role', rigRoleOf(b)); %#ok<AGROW>
end
end

function id = pickRole(A, roleNode)
id = '';
hit = find(strcmp({A.role}, roleNode), 1);
if ~isempty(hit); id = A(hit).id; end
end

function id = pick(A, nodes)
id = '';
hit = find(ismember({A.node}, nodes), 1);
if ~isempty(hit); id = A(hit).id; end
end

function [variable, node] = statementTerm(b)
% the assertion's term value's node (its `term` kind cell, either layout)
variable = '';
node = '';
t = kindCellOf(b, 'term');
if isstruct(t) && isfield(t, 'node')
    node = char(t.node);
elseif isstruct(t) && isfield(t, 'term') && isstruct(t.term) && isfield(t.term, 'node')
    node = char(t.term.node);
end
end
