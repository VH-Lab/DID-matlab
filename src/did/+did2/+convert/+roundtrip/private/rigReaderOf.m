function id = rigReaderOf(deviceId, ctx)
%RIGREADEROF The v1 data reader id a stated rig's device keeps on one of its assertions.
%
%   ID = rigReaderOf(DEVICEID, CTX) is the id of the first "epoch file
%   format" assertion about the device DEVICEID, in batch order in CTX, whose
%   format is a recorded-data format (Intan RHD format, EMPTY:0000549; the
%   Spike2 SON content type; the Dabrowska lab MAT layout, EMPTY:0000556):
%   the kind did2.convert.rigPlan gives the v1 `daqreader` id to ([rig v1 ids
%   by own file; syncgraph rebuilt] (1), did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11: "a v1
%   `daqreader`'s id goes to the rig's recorded-data epoch file format
%   assertion"; rigPlan: "the reader: the first recorded-data kind"). '' when
%   the device has none.
%
%   An assertion that states its role ([rig file kinds state their role],
%   Jess Haley, 2026-12-27; private/rigRoleOf) is the reader's when its role
%   is recorded signals (EMPTY:0000601), which is how rigPlan places the id.
%   A device none of whose assertions states a role (a rig migrated before
%   the roles) is read by the recorded-data formats rigPlan used then
%   (Proposed, not decided, as in private/statedRigInverse).
%
%   See also did2.convert.rigPlan, private/rigNavigatorOf.
id = '';
if isempty(deviceId) || isempty(ctx)
    return;
end
dev = char(deviceId);
RECORDED = {'EMPTY:0000549', 'openminds:contentTypes/application_vnd.spike2.sonpy.son', ...
    'EMPTY:0000556'};
ids = {};
nodes = {};
roles = {};
for k = ctxReferrers(ctx, dev)
    b = ctx.docs{k};
    if ~strcmp(classNameOf(b), 'assertion') || ~any(strcmp(edgeIds(b, 'entity_id'), dev))
        continue;
    end
    txt = jsonencode(b);
    if ~contains(txt, 'EMPTY:0000548') && ~contains(txt, '"epoch file format"')
        continue;
    end
    t = kindCellOf(b, 'term');
    node = '';
    if isstruct(t) && isfield(t, 'node')
        node = char(t.node);
    elseif isstruct(t) && isfield(t, 'term') && isstruct(t.term) && isfield(t.term, 'node')
        node = char(t.term.node);
    end
    ids{end+1} = char(did2.document.idOf(b)); %#ok<AGROW>
    nodes{end+1} = node; %#ok<AGROW>
    roles{end+1} = rigRoleOf(b); %#ok<AGROW>
end
if any(~cellfun(@isempty, roles))
    hit = find(strcmp(roles, 'EMPTY:0000601'), 1);   % recorded signals
else
    hit = find(ismember(nodes, RECORDED), 1);
end
if ~isempty(hit)
    id = ids{hit};
end
end
