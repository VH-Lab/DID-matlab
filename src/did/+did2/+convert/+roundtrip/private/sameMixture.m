function tf = sameMixture(a, b, unitsViaTable)
%SAMEMIXTURE True when two `mixture_table` texts state the same rows: the
%   same number of rows, in order, each with the same substance node (prefix
%   case aside, sameCurie) and name, the same number (compared as numbers,
%   so 1e-05 and 0.00001 agree) and the same unit node and name. The text's
%   layout -- header, quoting, number format, line ends -- is notation
%   ([spelling is notation], Jess Haley, 2026-10-26).
%
%   TF = sameMixture(A, B, true) compares each row's unit through the bath
%   unit table (did2.convert.bathTermCorrections 'unitKey'), so v1's
%   OM:MolarVolumeUnit "Molar" and the om:molar "molar" it is written as are
%   one unit ([treatment units corrected like baths], Decided by Jess Haley,
%   2026-11-30, did-schema did_v2_go_forward_class_audit.md); a unit the table
%   does not name is compared as before. The default, false, compares units
%   as written.
if nargin < 3
    unitsViaTable = false;
end
ra = mixtureRows(a);
rb = mixtureRows(b);
if unitsViaTable
    ra = unitKeys(ra);
    rb = unitKeys(rb);
end
tf = numel(ra) == numel(rb);
for k = 1:numel(ra)
    if ~tf; return; end
    tf = sameNode(ra(k).node, rb(k).node) && strcmp(ra(k).name, rb(k).name) ...
        && sameNumber(ra(k).value, rb(k).value) ...
        && sameNode(ra(k).unode, rb(k).unode) && strcmp(ra(k).uname, rb(k).uname);
end
end

function rows = unitKeys(rows)
for k = 1:numel(rows)
    if ~isempty(rows(k).unode)
        u = did2.convert.bathTermCorrections('unitKey', rows(k).unode, rows(k).uname);
        rows(k).unode = u.node;
        rows(k).uname = u.name;
    end
end
end

function tf = sameNode(a, b)
tf = (isempty(a) && isempty(b)) || sameCurie(a, b);
end

function tf = sameNumber(a, b)
if isempty(a) || isempty(b)
    tf = isempty(a) && isempty(b);
    return;
end
if isnan(a) || isnan(b)
    tf = isnan(a) && isnan(b);
    return;
end
tf = abs(a - b) <= 1e-12 * max(1, abs(a));
end
