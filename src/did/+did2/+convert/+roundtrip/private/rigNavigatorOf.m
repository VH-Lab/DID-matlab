function id = rigNavigatorOf(deviceIds, ctx)
%RIGNAVIGATOROF The v1 navigator id a stated rig's device keeps on one of its assertions.
%
%   ID = rigNavigatorOf(DEVICEIDS, CTX) is the id of the "epoch file format"
%   assertion about the device DEVICEIDS{1}, in the batch CTX, whose format is
%   a probe list format (VH-Lab channel grouping format, EMPTY:0000551; NDI
%   epoch probe map format, EMPTY:0000552) or the VH-Lab stimulus trigger
%   times format (EMPTY:0000553): the kind did2.convert.rigPlan gives the v1
%   navigator's id to in the corpora ([rig v1 ids by own file; syncgraph
%   rebuilt] (1), did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-11: "a v1 `filenavigator`'s id goes to the format assertion of its
%   probe-map file"). '' when there is no single such assertion. An
%   assertion that states its role ([rig file kinds state their role], Jess
%   Haley, 2026-12-27; private/rigRoleOf) is the navigator's when its role is
%   probe map (EMPTY:0000602), which is how rigPlan places the id; the
%   formats are read only for a device none of whose assertions states a
%   role (a rig migrated before the roles). Proposed (not decided): that
%   fallback, reading the probe-map kind by format, as NDI-matlab's
%   ndi.daq.rigClasses does with no role.
id = '';
if isempty(deviceIds) || isempty(ctx)
    return;
end
dev = char(deviceIds{1});
hits = {};
byRole = {};
anyRole = false;
for k = ctxReferrers(ctx, dev)
    b = ctx.docs{k};
    if ~strcmp(classNameOf(b), 'assertion') || ~any(strcmp(edgeIds(b, 'entity_id'), dev))
        continue;
    end
    txt = jsonencode(b);
    if ~contains(txt, 'EMPTY:0000548')
        continue;
    end
    r = rigRoleOf(b);
    if ~isempty(r)
        anyRole = true;
        if strcmp(r, 'EMPTY:0000602')   % probe map
            byRole{end+1} = char(did2.document.idOf(b)); %#ok<AGROW>
        end
    end
    if contains(txt, 'EMPTY:0000551') || contains(txt, 'EMPTY:0000552') || contains(txt, 'EMPTY:0000553')
        hits{end+1} = char(did2.document.idOf(b)); %#ok<AGROW>
    end
end
if anyRole
    hits = byRole;
end
if isscalar(hits)
    id = hits{1};
end
end
