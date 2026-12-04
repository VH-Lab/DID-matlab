function [sym, fromSymbol] = fitSymbolOf(c)
%FITSYMBOLOF The symbol a tuning fit's coefficient or constraint C stands for.
%
%   [SYM, FROMSYMBOL] = fitSymbolOf(C): C's `symbol` when it states one
%   (FROMSYMBOL true; Decided by Jess Haley, 2026-12-03, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [fit symbols need term nodes]
%   G2, [a fit with an equation names every symbol] S1: the `variable` is
%   then the symbol's registered term), else the name of its `variable` (a
%   fit migrated before, named by its symbol as a label: [tuning fit
%   coefficients named by symbol]). Trimmed; '' when C states neither.
fromSymbol = false;
s = getIn(c, 'symbol');
if (ischar(s) || (isstring(s) && isscalar(s))) && ~isempty(strtrim(char(s)))
    sym = strtrim(char(s));
    fromSymbol = true;
    return;
end
[~, sym] = termParts(getIn(c, 'variable'));
sym = strtrim(sym);
end
