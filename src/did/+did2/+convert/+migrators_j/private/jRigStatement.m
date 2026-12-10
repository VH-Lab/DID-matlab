function doc = jRigStatement(rig, role, value, id, varargin)
%JRIGSTATEMENT One assertion about a rig's device ([DAQ setup is statements about the rig]).
%
%   DOC = jRigStatement(RIG, ROLE, VALUE, ID) builds the `assertion` whose
%   entity is RIG.device_id, whose variable is the ROLE row of
%   did2.convert.rigStatementTerms().variables, and whose value is VALUE: a
%   cellstr for a text role (one entry per pattern), a {node, name} struct for
%   a term role. ID is the document id (a v1 id the statement succeeds, or one
%   derived by did2.convert.rigStatementId). RIG carries session_id and
%   datestamp (the rig's session: the statements are about the device, which
%   lives in the daqsystem's session). Further arguments go to
%   did2.build.statement (e.g. 'Conditions').
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the rig]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md).
T = did2.convert.rigStatementTerms();
row = T.variables.(role);
variable = did2.build.term(row.node, row.name);
pre = struct('base', struct('session_id', char(rig.session_id), ...
    'datestamp', char(rig.datestamp)));
if strcmp(row.kind, 'text')
    doc = jStatement(pre, 'assertion', rig.device_id, variable, ...
        did2.build.valueCell('text', cellstr(value)), 'ValueKind', 'text', 'Id', char(id), varargin{:});
else
    doc = jStatement(pre, 'assertion', rig.device_id, variable, ...
        did2.build.term(value.node, value.name), 'ValueKind', 'term', 'Id', char(id), varargin{:});
end
end
