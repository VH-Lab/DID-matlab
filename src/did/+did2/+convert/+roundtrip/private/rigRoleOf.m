function node = rigRoleOf(b)
%RIGROLEOF The epoch file role an "epoch file format" assertion states.
%
%   NODE = rigRoleOf(B) is the node of the term held by B's "epoch file
%   role" condition (EMPTY:0000600), or '' when B states no role (a rig
%   written before the roles). did-schema did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-27 [rig file kinds state their role]; the
%   migration writes the role from the v1 document whose id the assertion
%   keeps (did2.convert.rigPlan): the reader's kind is recorded signals
%   (EMPTY:0000601), the navigator's probe map (EMPTY:0000602), a metadata
%   reader's stimulus parameters (EMPTY:0000603).
%
%   See also private/rigReaderOf, private/rigNavigatorOf,
%   private/statedRigInverse, did2.convert.rigFileRoles.
node = '';
R = did2.convert.rigFileRoles();
conds = asCell(getIn(did2.document.blockOf(b, 'statement'), 'conditions'));
for k = 1:numel(conds)
    c = conds{k};
    v = getIn(c, 'variable');
    if ~(isstruct(v) && isfield(v, 'node') && strcmp(char(v.node), R.variable.node))
        continue;
    end
    t = getIn(c, 'term');
    if isstruct(t) && isfield(t, 'node')
        node = char(t.node);
    elseif isstruct(t) && isfield(t, 'term') && isstruct(t.term) && isfield(t.term, 'node')
        node = char(t.term.node);
    end
    return;
end
end
