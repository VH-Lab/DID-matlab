function [variable, symbol] = jFitNamed(row, sym, named)
%JFITNAMED A tuning fit's coefficient or constraint: its `variable` and `symbol`.
%
%   [VARIABLE, SYMBOL] = jFitNamed(ROW, SYM, NAMED). ROW is the fit's row of
%   did2.convert.tuningFitModels and SYM one of its symbols. With NAMED (the
%   schema in use declares `symbol` on the fit's coefficients:
%   jFitSymbolsDeclared), VARIABLE is the symbol's registered term (ROW.terms)
%   and SYMBOL is SYM: Decided by Jess Haley, 2026-12-03, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [fit symbols need term nodes]
%   (G2: the writer's symbol goes in `symbol`), [a fit with an equation names
%   every symbol] (S1), [fit terms name their meaning]; tracked in
%   Waltham-Data-Science/did-schema#474. Without NAMED (a schema before the
%   field, siblings first) VARIABLE is the symbol as a label ({node '', name
%   SYM}, as [tuning fit coefficients named by symbol] wrote it) and SYMBOL is
%   '': the symbol is then never looked up in the term registry, where a
%   one-letter symbol could match a registered name.

symbol = '';
variable = struct('node', '', 'name', sym);
if ~named
    return;
end
k = find(strcmp(row.symbols, sym), 1);
if isempty(k) || k > numel(row.terms)
    error('did2:convert:fitSymbolUnknown', ...
        'Symbol "%s" is not a symbol of the %s row "%s".', sym, row.name, row.stem);
end
variable = did2.convert.registeredTerm(row.terms(k).node, row.terms(k).name);
symbol = sym;
end
