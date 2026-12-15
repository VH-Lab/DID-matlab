function [v1, spec] = daqreader(bodies, ctx)
%DAQREADER Rebuild a v1 `daqreader` from what the migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.daqreader(BODIES). V1 is the reader in
%   NDI's v1 shape (daqreader.json + base.json at the locked NDI-matlab
%   `main`, 3cb19a8, as +ndi/+daq/reader.m newdocument writes it). BODIES holds
%   the `acquisition_reader` and its `software` entity:
%
%     base.id, session_id, datestamp  the acquisition_reader's
%     base.name                       '' (the writer sets none)
%     daqreader.ndi_daqreader_class   the software entity's name
%     daqreader.reader_string         acquisition_reader.reader_string, when
%                                     it has one (not a template field; only a
%                                     de-encoded daqreader_ndr states one);
%                                     else the reader string of a `format`
%                                     term (a fallback)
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
%   See also did2.convert.roundtrip.check, did2.convert.migrators_j.daqreader,
%            did2.convert.roundtrip.daqreader_ndr.

arguments
    bodies cell
    ctx = []
end

CLASS = 'daqreader';
spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), CLASS)
    v1 = undoOutbound(bodies{1});
    return;
end
% the daqreader became
% the epoch file format assertion that keeps its id ([DAQ setup is statements about the rig], [rig v1 ids by own
% file; syncgraph rebuilt], Jess Haley, 2026-12-10/11; private/statedRigInverse)
[v1, spec] = statedRigInverse('daqreader', bodies, ctx);
end
