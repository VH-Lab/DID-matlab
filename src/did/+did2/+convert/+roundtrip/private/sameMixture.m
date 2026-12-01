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
    % a treatment's rows (UNITSVIATABLE) compare a node with its registry
    % row's `equivalent`, and a unit's name by its node; a bath's exactly
    % a chemical written under its registered row's node and name (an
    % `equivalent` node corrected, [clozapine N-oxide is CHEBI 169893], Jess
    % Haley, 2026-12-01) names the same term as v1's node and name: names
    % compare by node ([term names compare by node], 2026-10-29)
    tf = sameNode(ra(k).node, rb(k).node, unitsViaTable) ...
        && (strcmp(ra(k).name, rb(k).name) ...
            || (unitsViaTable && sameName(ra(k), rb(k), 'node', 'name'))) ...
        && sameNumber(ra(k).value, rb(k).value) ...
        && sameNode(ra(k).unode, rb(k).unode, unitsViaTable) ...
        && (strcmp(ra(k).uname, rb(k).uname) ...
            || (unitsViaTable && sameName(ra(k), rb(k), 'unode', 'uname')));
end
end

function tf = sameName(a, b, nodeField, nameField)
% the same name, or, for two units naming one registered term by node, any
% names: [term names compare by node] (Decided by Jess Haley, 2026-10-29,
% did-schema did_v2_go_forward_class_audit.md). The migrator writes a
% registered unit under the registry's name (SNOMEDCT:396163008 "Milligram/
% kilogram (qualifier value)" for v1's "mg/kg", [fixture terms F21-F26] F25,
% Jess Haley, 2026-12-01). A treatment chemical is written under its row's
% node where v1 gave an `equivalent` of it (alprazolam: v1's NCIT:C227 is
% CHEBI:2611), which sameNode compares as one row.
tf = strcmp(a.(nameField), b.(nameField));
if ~tf && ~isempty(a.(nodeField)) && ~isempty(b.(nodeField))
    ra = registeredKey(a.(nodeField));
    tf = ~isempty(ra) && strcmp(ra, registeredKey(b.(nodeField)));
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

function tf = sameNode(a, b, byRow)
tf = (isempty(a) && isempty(b)) || sameCurie(a, b);
if ~tf && byRow && ~isempty(a) && ~isempty(b)
    % two nodes of one registry row (a node and its `equivalent`)
    ka = registeredKey(a);
    tf = ~isempty(ka) && strcmp(ka, registeredKey(b));
end
end

function k = registeredKey(node)
% the key of the registry row NODE names (by its node or an `equivalent`),
% '' when the registry holds no row for it
k = '';
try
    ix = did2.schema.termIndex();
    key = char(did2.schema.curieKey(char(node)));
catch
    return;
end
if ~isstruct(ix) || ~isfield(ix, 'present') || ~ix.present
    return;
end
if isKey(ix.byNode, key)
    e = ix.byNode(key);
elseif isfield(ix, 'byEquivalent') && isKey(ix.byEquivalent, key)
    e = ix.byEquivalent(key);
else
    return;
end
k = char(did2.schema.curieKey(e.node));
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
