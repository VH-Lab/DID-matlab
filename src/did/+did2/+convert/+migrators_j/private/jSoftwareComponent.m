function [software, swId] = jSoftwareComponent(comp, version, url, sessionId, datestamp, opts)
%JSOFTWARECOMPONENT The `software` entity of a component that ran, "part of"
%   the `software` entity of its program at its version.
%
%   [SOFTWARE, SWID] = jSoftwareComponent(COMP, VERSION, URL, SESSIONID,
%   DATESTAMP), COMP from did2.convert.softwareComponent. [software
%   components are named as their repo calls them] (Decided by Jess Haley,
%   2026-12-11, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#535), amending [software is the program at
%   its version]: a document's `software_id` points at a `software` entity
%   (IAO:0000010) for the component that ran, named as its repository names
%   it; it has a "part of" (BFO:0000050) relation to a `software` entity for
%   its program, which carries the version as a `version number`
%   (IAO:0000129) assertion. SOFTWARE is a CELL: the component entity, the
%   program entity and its version assertion (jSoftware), then the relation;
%   SWID the component's id. {} and '' when jSoftware mints no program
%   (no program name; 'RequireSession' with no session).
%
%   The component's `local_identifier` is COMPONENT@VERSION (Proposed (not
%   decided)): the version is stated once, on the program, and the handle
%   keeps two versions of one component apart, so that a merge of duplicates
%   (ndi.migrate.internal.softwareDedup, keyed on name and version) never
%   joins components of two program versions. The url is the program's
%   global_identifier, not the component's (Proposed (not decided)).

arguments
    comp (1,1) struct
    version (1,:) char = ''
    url (1,:) char = ''
    sessionId = ''
    datestamp = ''
    opts.RequireSession (1,1) logical = false
end

software = {};
swId = '';
[program, programId] = jSoftware(comp.program, version, url, sessionId, datestamp, ...
    'RequireSession', opts.RequireSession);
if isempty(program)
    return;
end
pre = struct('base', struct('session_id', char(sessionId), 'datestamp', char(datestamp)));
localId = comp.component;
if ~isempty(version)
    localId = [comp.component '@' version];
end
ent = jEntity(pre, 'software', struct('name', comp.component, 'local_identifier', localId));
swId = did2.document.idOf(ent);
rel = jEntityRelation(pre, swId, programId, 'part of', '', 'BFO:0000050');
software = [{ent}, program, {rel}];
end
