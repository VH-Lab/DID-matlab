function node = rigRoleOf(b)
%RIGROLEOF The epoch file role an "epoch file format" assertion states.
%
%   NODE = rigRoleOf(B) is the node of the term held by B's "epoch file
%   role" condition (EMPTY:0000600), or '' when B states no role (a rig
%   written before the roles). did-schema did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-27 [rig file kinds state their role] and
%   2026-12-28 [a file's role is what it holds]: the role is what the kind's
%   file holds (did2.convert.rigFileFormat), whichever v1 id the assertion
%   keeps; the reader's id is on the first recorded-signals (EMPTY:0000601)
%   kind and a metadata reader's on a stimulus-parameters (EMPTY:0000603)
%   kind, but the navigator's kind is not singled out by its role (a rig may
%   hold several probe-map kinds, and the VH-Lab visual stimulus rig's
%   navigator id is on its stimulus-events kind).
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
