function [v1, spec] = daqmetadatareader(bodies, ctx)
%DAQMETADATAREADER Rebuild a v1 `daqmetadatareader` from what the migration
%   made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.daqmetadatareader(BODIES). V1 is the
%   metadata reader in NDI's v1 shape (daqmetadatareader.json + base.json at
%   the locked NDI-matlab `main`, 3cb19a8, as +ndi/+daq/metadatareader.m
%   newdocument writes it). BODIES holds the `epoch_parameter_reader` and its
%   `software` entity:
%
%     base.id, session_id, datestamp  the epoch_parameter_reader's
%     base.name                       '' (the writer sets none)
%     ndi_daqmetadatareader_class     the software entity's name
%     tab_separated_file_parameter    file_regex, or the one entry of
%                                     file_patterns (a flat schema)
%
%   Or the pass-1 passthrough (a reader with nothing to declare), its outbound
%   renames undone.
%
%   The configuration shape this file also inverted (the class the
%   description above names) is gone, and its inverse with it (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]); what is inverted is the stated rig
%   (private/statedRigInverse).
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.daqmetadatareader.

arguments
    bodies cell
    ctx = []
end

CLASS = 'daqmetadatareader';
spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), CLASS)
    v1 = undoOutbound(bodies{1});
    return;
end
% the daqmetadatareader became
% the epoch file format assertion that keeps its id ([DAQ setup is statements about the rig], [rig v1 ids by own
% file; syncgraph rebuilt], Jess Haley, 2026-12-10/11; private/statedRigInverse)
[v1, spec] = statedRigInverse('daqmetadatareader', bodies, ctx);
end
