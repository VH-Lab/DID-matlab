function [sys, devId, k, kDev] = rigSystem(id, bodies, ctx)
%RIGSYSTEM The rig a wiring, a time reference or a clock alignment names.
%
%   [SYS, DEVID, K, KDEV] = rigSystem(ID, BODIES, CTX). ID is what a wiring
%   relation's `parent_id`, a rig's time reference's `referent_id` or a clock
%   alignment's endpoints name: the rig's DEVICE entity, whose id is the v1
%   daqsystem's (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-10 [DAQ setup is statements about the rig], 2026-12-11 [rig v1
%   ids go to their assertions]). The device is the system: SYS is that
%   document and DEVID = ID. No configuration names the device: the
%   configuration shape is gone (2026-12-15 [configuration shape removed]).
%
%   It is looked for in BODIES first, then in CTX (the batch index
%   did2.convert.roundtrip.wholeBatch passes). K and KDEV are the device's
%   position in BODIES (0 when not in BODIES). SYS is [] when ID names no
%   entity of type device.
%
%   See also did2.convert.roundtrip.daqsystem, did2.convert.migrators_j.daqsystem.
sys = [];
devId = '';
k = 0;
kDev = 0;
if isempty(id)
    return;
end
id = char(id);
d = [];
for j = 1:numel(bodies)
    if strcmp(char(getIn(did2.document.blockOf(bodies{j}, 'base'), 'id')), id)
        d = bodies{j};
        k = j;
        break;
    end
end
if isempty(d)
    d = ctxDoc(ctx, id);
    k = 0;
end
if isempty(d)
    return;
end
if ~isEntityOfType(d, 'device')
    k = 0;
    return;
end
sys = d;
devId = id;
kDev = k;
end
