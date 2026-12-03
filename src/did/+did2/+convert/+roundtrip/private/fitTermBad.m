function bad = fitTermBad(c, row, k, where)
%FITTERMBAD A named coefficient or constraint C whose `variable` is not the
%   registered term of ROW's K-th symbol (ROW.terms(K), by node): {WHERE ...},
%   else {}. [fit symbols need term nodes] (Decided by Jess Haley,
%   2026-12-03, did-schema docs/plans/did_v2_go_forward_class_audit.md): a
%   tuning fit's symbol and its term are written together, so a pair that
%   does not match the table was not written by the migrator and is not
%   restored silently.
bad = {};
[node, name] = termParts(getIn(c, 'variable'));
want = '';
if k >= 1 && k <= numel(row.terms)
    want = row.terms(k).node;
end
if isempty(want) || ~strcmpi(strtrim(node), want)
    bad = {sprintf('%s: variable "%s" (%s) is not the term %s of the symbol', ...
        where, name, node, want)};
end
end
