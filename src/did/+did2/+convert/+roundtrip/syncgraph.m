function [v1, spec] = syncgraph(bodies)
%SYNCGRAPH Rebuild a v1 `syncgraph` from what the migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.syncgraph(BODIES). V1 is the sync graph
%   in NDI's v1 shape (syncgraph.json + base.json at the locked NDI-matlab
%   `main`, 3cb19a8, as +ndi/+time/syncgraph.m newdocument writes it), from
%   the pass-1 passthrough, its outbound renames undone. A v1 syncgraph keeps
%   no id ([rig v1 ids by own file; syncgraph rebuilt] (2), Jess Haley,
%   2026-12-11): the whole-batch round trip lists it as not migrated by a
%   decision. The `clock_alignment_policy` this file also inverted is gone
%   (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15
%   [configuration shape removed]).
%
%   See also did2.convert.roundtrip.check, did2.convert.migrators_j.syncgraph.

arguments
    bodies cell
end

CLASS = 'syncgraph';
spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), CLASS)
    v1 = undoOutbound(bodies{1});
end
end
