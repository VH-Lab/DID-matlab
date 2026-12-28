function ids = epochGroupTimes(ctx, epochId)
%EPOCHGROUPTIMES The times framed by a standing group the epoch is a member of.
%
%   IDS = epochGroupTimes(CTX, EPOCHID) is the cellstr of ids of every time in
%   the batch context CTX framed by a group entity that EPOCHID is `member_of`
%   (RO:0002350). [a wiring names its epoch group through its time] and [one
%   epoch group per distinct epoch set] (Decided by Jess Haley, 2026-12-02;
%   DID-matlab #484 W1, W2; since 2026-12-27 [one epoch group per rig setup],
%   one group per rig setup): a wiring recorded once for several epochs is timed
%   by such a time, so a reader looking for an epoch's wirings looks through
%   these times as well as the epoch's own anchor. {} when there are none
%   (today's schema, or a wiring held for one epoch).
ids = cell(1, 0);
if isempty(ctx) || isempty(epochId)
    return;
end
groups = {};
for k = ctxReferrers(ctx, epochId)
    r = ctx.docs{k};
    if ~strcmp(classNameOf(r), 'directed_relation') ...
            || ~any(strcmp(edgeIds(r, 'child_id'), epochId))
        continue;
    end
    node = getIn(did2.document.blockOf(r, 'directed_relation'), 'relation', 'node');
    if ~(ischar(node) || isstring(node)) || ~strcmpi(char(node), 'RO:0002350')
        continue;
    end
    groups = [groups, edgeIds(r, 'parent_id')]; %#ok<AGROW>
end
groups = reshape(unique(groups, 'stable'), 1, []);
for g = groups
    for k = ctxReferrers(ctx, g{1})
        t = ctx.docs{k};
        if ~any(strcmp(classNameOf(t), {'time_reference', 'relative_time_reference'}))
            continue;
        end
        if any(strcmp(edgeIds(t, 'frame_id'), g{1})) || any(strcmp(edgeIds(t, 'referent_id'), g{1}))
            ids{end+1} = char(getIn(did2.document.blockOf(t, 'base'), 'id')); %#ok<AGROW>
        end
    end
end
ids = reshape(unique(ids, 'stable'), 1, []);
end
