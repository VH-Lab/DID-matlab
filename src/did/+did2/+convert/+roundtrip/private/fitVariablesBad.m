function bad = fitVariablesBad(e, row, family, where)
%FITVARIABLESBAD What a tuning fit entry E (of the did2.convert.tuningFitModels
%   row ROW, in FAMILY) names that the migrator would not have written: {}
%   when nothing.
%
%   [fit symbols need term nodes], [a fit with an equation names every
%   symbol] (S2), [fit symbol terms batch 1] (U5) (Decided by Jess Haley,
%   2026-12-03, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#474): a migrated tuning fit's constraints
%   hold their symbol's registered term; its `independent_variables` is one
%   entry per family variable (tuningFitModels' second output; two for the
%   speed rows) with the row's `independentSymbol`; its
%   `dependent_variable` has the row's `responseSymbol` ('R'; none for the
%   spline). These are restated from the
%   row and the curve, not stored in v1, so the round trip reads nothing back
%   from them; anything else is listed, never dropped silently.
bad = {};
c = asCell(getIn(e, 'constraints'));
for k = 1:numel(c)
    [sym, fromSymbol] = fitSymbolOf(c{k});
    if ~fromSymbol
        continue;
    end
    j = find(strcmp(row.symbols, sym), 1);
    if isempty(j)
        continue;   % fitModelRow matched no such constraint: not this row
    end
    bad = [bad, fitTermBad(c{k}, row, j, sprintf('%s: constraint %d (%s)', where, k, sym))]; %#ok<AGROW>
end
[~, independent] = did2.convert.tuningFitModels(family);
% one entry per family variable (two for 'speed': Spatial and Temporal
% Frequency, symbols SF and TF; [Priebe speed fit terms], Decided by Jess
% Haley, 2026-12-04; did-schema #477), in the row's order
symbols = row.independentSymbol;
if ~iscell(symbols)
    symbols = {symbols};
end
iv = asCell(getIn(e, 'independent_variables'));
if isfield(e, 'independent_variables') && ~isempty(e.independent_variables)
    if numel(iv) ~= numel(independent)
        bad{end+1} = sprintf('%s.independent_variables: %d entries, not %d', ...
            where, numel(iv), numel(independent));
    else
        for k = 1:numel(iv)
            w = [where '.independent_variables'];
            if numel(iv) > 1
                w = sprintf('%s %d', w, k);
            end
            [node, name] = termParts(getIn(iv{k}, 'variable'));
            if ~strcmpi(strtrim(node), independent(k).node)
                bad{end+1} = sprintf('%s: "%s" (%s), not %s', ...
                    w, name, node, independent(k).node); %#ok<AGROW>
            end
            want = '';
            if k <= numel(symbols)
                want = symbols{k};
            end
            bad = [bad, symbolBad(iv{k}, want, w)]; %#ok<AGROW>
            bad = [bad, others(firstOf(iv{k}), {'variable', 'symbol', 'unit'}, w)]; %#ok<AGROW>
        end
    end
end
if isfield(e, 'dependent_variable') && ~isempty(e.dependent_variable)
    dv = firstOf(e.dependent_variable);
    [node, name] = termParts(getIn(dv, 'variable'));
    if isempty(node)
        bad{end+1} = sprintf('%s.dependent_variable: "%s" is not a term', where, name);
    end
    bad = [bad, symbolBad(dv, row.responseSymbol, [where '.dependent_variable'])];
    bad = [bad, others(dv, {'variable', 'symbol'}, [where '.dependent_variable'])];
end
end

function bad = symbolBad(s, want, where)
bad = {};
got = getIn(s, 'symbol');
if isempty(got)
    got = '';
end
if ~strcmp(strtrim(char(got)), want)
    bad = {sprintf('%s: symbol "%s", not "%s"', where, char(got), want)};
end
end
