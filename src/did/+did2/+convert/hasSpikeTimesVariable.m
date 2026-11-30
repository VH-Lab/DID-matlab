function tf = hasSpikeTimesVariable(body)
%HASSPIKETIMESVARIABLE Is BODY an observation of the spike-time variable?
%
%   TF = did2.convert.hasSpikeTimesVariable(BODY). BODY is a document struct.
%   TF is true when it is an `observation` whose value kind is `time` and
%   whose variable is GO:0001508 "action potential" (by node). That is a
%   sorted unit's spike train OR a probe's own spike-time recording (the v1
%   probe-map `spikes` row): [spike times share one variable, the subject
%   decides] (Jess Haley, 2026-11-30, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md). Which one is read from the
%   subject: did2.convert.isSpikeTimesObservation.
%
%   See also did2.convert.isSpikeTimesObservation, did2.convert.statementKind.

tf = false;
if ~isstruct(body) || ~isscalar(body)
    return;
end
[direction, kind] = did2.convert.statementKind(body);
if ~strcmp(direction, 'observation') || ~strcmp(kind, 'time')
    return;
end
if ~isfield(body, 'statement') || ~isstruct(body.statement) ...
        || ~isscalar(body.statement) || ~isfield(body.statement, 'variable')
    return;
end
v = body.statement.variable;
tf = isstruct(v) && isscalar(v) && isfield(v, 'node') ...
    && strcmpi(char(v.node), 'GO:0001508');
end
