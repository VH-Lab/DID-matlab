function doc = jRigFormatAssertion(preBody, deviceId, kind, id)
%JRIGFORMATASSERTION One "epoch file format" assertion about a rig's device.
%
%   DOC = jRigFormatAssertion(PREBODY, DEVICEID, KIND, ID) is the assertion,
%   about the device entity DEVICEID, that one kind of the rig's epoch files
%   is in KIND.format: `variable` "epoch file format" (EMPTY:0000548), `term`
%   the format, and its conditions: variable "Regular expression"
%   (EDAM:data_1352), holding KIND.pattern, and variable "epoch file role"
%   (EMPTY:0000600), holding KIND.role, what the kind's file holds
%   (did2.convert.rigFileFormat; Decided by Jess Haley, 2026-12-27 [rig file
%   kinds state their role], 2026-12-28 [a file's role is what it holds]). Its id is
%   ID, a v1 id the assertion keeps (did2.convert.rigPlan places it), or a
%   new one derived from PREBODY's context when ID is ''. Session and
%   creation timestamp are PREBODY's (jOpts).
%
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11:
%   [rig output file format assertions], [epoch file format variable],
%   [terms owed by today's decisions] (1), [file patterns are I-Regexp],
%   [epochs are equal stems]; the ids: [rig v1 ids go to their assertions],
%   [rig v1 ids by own file; syncgraph rebuilt] (1).
%
%   See also did2.convert.rigPlan, migrators_j.daqsystem.

if isempty(id)
    id = did2.convert.mintId('rig file format');
end
conds = {did2.build.condition( ...
    did2.convert.registeredTerm('EDAM:data_1352', 'Regular expression'), 'Text', kind.pattern)};
if isfield(kind, 'role') && isstruct(kind.role) && ~isempty(kind.role)
    R = did2.convert.rigFileRoles();
    conds{end+1} = did2.build.condition( ...
        did2.convert.registeredTerm(R.variable.node, R.variable.name), ...
        'Term', did2.convert.registeredTerm(kind.role.node, kind.role.name));
end
o = jOpts(preBody, 'ValueKind', 'term', ...
    'Conditions', did2.build.list(conds{:}), ...
    'Id', char(id));
doc = did2.build.statement('assertion', char(deviceId), ...
    did2.convert.registeredTerm('EMPTY:0000548', 'epoch file format'), ...
    did2.convert.registeredTerm(kind.format.node, kind.format.name), o{:});
end
