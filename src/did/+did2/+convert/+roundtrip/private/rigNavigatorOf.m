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
%   probe-map file"). '' when there is no single such assertion. A role
%   does not single it out: since [a file's role is what it holds] (Jess
%   Haley, 2026-12-28) a kind states what its file holds, so a rig may hold
%   several probe-map kinds (reference.txt and a channel grouping file) and
%   the VH-Lab visual stimulus rig's navigator id is on stimtimes.txt, whose
%   role is stimulus events. So the formats are read, with or without roles:
%   a channel grouping, NDI epoch probe map or stimulus trigger times format
%   first, and only when the device has none of those, the VH-Lab reference
%   list format. Proposed (not decided): this order.
%
%   See also private/rigRoleOf, private/rigReaderOf.

id = '';
if isempty(deviceIds) || isempty(ctx)
    return;
end
dev = char(deviceIds{1});
hits = {};
refs = {};
for k = ctxReferrers(ctx, dev)
    b = ctx.docs{k};
    if ~strcmp(classNameOf(b), 'assertion') || ~any(strcmp(edgeIds(b, 'entity_id'), dev))
        continue;
    end
    txt = jsonencode(b);
    if ~contains(txt, 'EMPTY:0000548')
        continue;
    end
    if contains(txt, 'EMPTY:0000551') || contains(txt, 'EMPTY:0000552') || contains(txt, 'EMPTY:0000553')
        hits{end+1} = char(did2.document.idOf(b)); %#ok<AGROW>
    elseif contains(txt, 'EMPTY:0000550')
        refs{end+1} = char(did2.document.idOf(b)); %#ok<AGROW>
    end
end
if isempty(hits)
    hits = refs;
end
if isscalar(hits)
    id = hits{1};
end
end
