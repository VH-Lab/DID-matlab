function [v1, spec] = daqsystem(bodies, ctx)
%DAQSYSTEM Rebuild a v1 `daqsystem` from what the migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.daqsystem(BODIES). V1 is the
%   acquisition system in NDI's v1 shape (daqsystem.json + base.json at the
%   locked NDI-matlab `main`, 3cb19a8, as +ndi/+daq/system.m newdocument writes
%   it). BODIES holds the `acquisition_system`, its `software` entity and
%   the rig's `device` entity (Jess Haley 2026-11-19 [acquisition system is
%   a device entity], [migration mints the device by name]; did-schema
%   docs/plans/did_v2_standing_wiring_plan.md), which the configuration names
%   by `device_id`. The device holds nothing v1 does not: its name is the
%   rig name and it writes no local_identifier ([local identifier required
%   only where looked up], Jess Haley, 2026-11-19), so the round trip checks
%   the name against acquisition_system.name, reports any other field the
%   device states (local_identifier included), and reads nothing else from
%   it. A batch migrated
%   before the device was minted has neither, and reads as before.
%
%     base.id, session_id, datestamp   the acquisition_system's (rebuildBase)
%     base.name                        acquisition_system.name
%     daqsystem.ndi_daqsystem_class    the software entity's name
%     depends_on, in the writer's order:
%       filenavigator_id               epoch_file_pattern_id
%       daqreader_id                   reader_id
%       daqmetadatareader_id           '' (the template's own entry, which
%                                      add_dependency_value_n never fills)
%       daqmetadatareader_id_1.._N     epoch_parameter_reader_id, in order
%
%   Or the pass-1 passthrough (a daqsystem with nothing to declare), its
%   outbound renames undone.
%
%   The configuration shape this file also inverted (the class the
%   description above names) is gone, and its inverse with it (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]); what is inverted is the stated rig
%   (private/statedRigInverse).
%
%   See also did2.convert.roundtrip.check, did2.convert.migrators_j.daqsystem.

arguments
    bodies cell
    ctx = []
end

CLASS = 'daqsystem';
spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), CLASS)
    v1 = undoOutbound(bodies{1});
    return;
end
% the daqsystem became
% its device entity and the facts stated about it ([DAQ setup is statements about the rig], [rig v1 ids by own
% file; syncgraph rebuilt], Jess Haley, 2026-12-10/11; private/statedRigInverse)
[v1, spec] = statedRigInverse('daqsystem', bodies, ctx);
end
