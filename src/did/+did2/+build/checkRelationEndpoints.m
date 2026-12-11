function checkRelationEndpoints(relation, endpoints, opts)
%CHECKRELATIONENDPOINTS A relation's endpoints have types its binding allows.
%
%   did2.build.checkRelationEndpoints(RELATION, ENDPOINTS) raises
%   did2:validation:relationEndpointType when strictMode
%   'RelationEndpointTypes' is ARMED and RELATION (a directed_relation or
%   undirected_relation, body struct or did2.document) has a child, parent or
%   relatum among ENDPOINTS whose type its did-schema relation_bindings row
%   does not allow (child_types / parent_types, or relatum_types; `entity`
%   means any entity; [] is unconstrained). The message names the relation
%   term and both endpoint types (VH-Lab/DID-matlab#642).
%
%   DISARMED BY DEFAULT: with the switch off this returns at once. Arming it
%   is the team's call, after a corpus count of violations
%   (did2.validate.relationEndpoints, printed by the corpus discovery run),
%   and after the NDI-matlab and DID-matlab writers conform (siblings first).
%   DID_ENFORCE_RELATION_ENDPOINT_TYPES=1 arms it for a process.
%
%   The rule needs the endpoint documents, which did2.build.directedRelation
%   and undirectedRelation do not have (they take ids), so they do not run
%   it; a caller that holds both (a writer, an import, a batch pass) calls
%   this, as with did2.build.checkDoseIngredients. An endpoint not in
%   ENDPOINTS is not checked, and a relation whose term has no row refuses
%   nothing.
%
%   ENDPOINTS: a cell of documents, or a containers.Map id -> body struct.
%   Options: 'SchemaCache', 'Rules' (as did2.validate.relationEndpointTypes).
%
%   See also did2.validate.relationEndpointTypes, did2.validate.relationEndpoints.

arguments
    relation
    endpoints = {}
    opts.SchemaCache = []
    opts.Rules = []
end

if ~did2.schema.cache.strictMode('RelationEndpointTypes')
    return;
end
r = did2.validate.relationEndpointTypes(relation, endpoints, ...
    'SchemaCache', opts.SchemaCache, 'Rules', opts.Rules);
if strcmp(r.status, 'violating')
    error('did2:validation:relationEndpointType', '%s', r.message);
end
end
