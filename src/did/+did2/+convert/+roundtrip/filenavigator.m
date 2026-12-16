function [v1, spec] = filenavigator(bodies, ctx)
%FILENAVIGATOR Rebuild a v1 `filenavigator` from what the migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.filenavigator(BODIES). V1 is the file
%   navigator in NDI's v1 shape (filenavigator.json + base.json at the locked
%   NDI-matlab `main`, 3cb19a8, as +ndi/+file/navigator.m newdocument writes
%   it). BODIES holds the `epoch_file_pattern` and its `software` entity:
%
%     base.id, session_id, datestamp     the epoch_file_pattern's
%     base.name                          '' (the writer sets none; v2 writes
%                                        none)
%     ndi_filenavigator_class            the software entity's name
%     fileparameters                     file_pattern, written back as the
%                                        writer's cell2str ('' for none)
%     epochprobemap_fileparameters       epoch_map_pattern, the same
%     epochprobemap_class                epoch_map_format
%   (file_patterns, probe_map_patterns, probe_map_class on a flat schema that
%   renames them, [field renames for consistency]; either name is read)
%
%   Or the pass-1 passthrough (a navigator with nothing to declare), its
%   outbound renames undone.
%
%   The configuration shape this file also inverted (the class the
%   description above names) is gone, and its inverse with it (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]); what is inverted is the stated rig
%   (private/statedRigInverse).
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.filenavigator.

arguments
    bodies cell
    ctx = []
end

CLASS = 'filenavigator';
spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), CLASS)
    v1 = undoOutbound(bodies{1});
    return;
end
% the filenavigator became
% the epoch file format assertion that keeps its id ([DAQ setup is statements about the rig], [rig v1 ids by own
% file; syncgraph rebuilt], Jess Haley, 2026-12-10/11; private/statedRigInverse)
[v1, spec] = statedRigInverse('filenavigator', bodies, ctx);
end
