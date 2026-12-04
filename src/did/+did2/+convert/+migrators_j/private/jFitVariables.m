function e = jFitVariables(e, row, independent, response, unit)
%JFITVARIABLES A tuning fit's independent and dependent variables.
%
%   E = jFitVariables(E, ROW, INDEPENDENT, RESPONSE, UNIT) sets E's
%   `independent_variables` (one entry: the term INDEPENDENT, the family's
%   variable from did2.convert.tuningFitModels, its symbol in `equation`
%   ROW.independentSymbol, and UNIT when not empty: the unit of the curve's
%   covariate of that variable, so the rule fit_metric_unit holds) and
%   `dependent_variable` (the curve's response variable RESPONSE, its symbol
%   ROW.responseSymbol, 'R'). A row with no equation (the cubic spline) writes
%   the variables with no symbol. Decided by Jess Haley, 2026-12-03, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [fit symbols need term nodes]
%   (G3: all four fields hold a registered term), [a fit with an equation
%   names every symbol] (S2), [fit symbol terms batch 1] (U5); tracked in
%   Waltham-Data-Science/did-schema#474. Written only when the schema in use
%   declares `symbol` (jFitSymbolsDeclared; the caller checks).
%
%   INDEPENDENT may hold several terms (the speed rows: Spatial and Temporal
%   Frequency, [Priebe speed fit terms], Decided by Jess Haley, 2026-12-04;
%   did-schema #477): one entry each, in order, the symbol the matching
%   element of ROW.independentSymbol (then a cellstr) and the unit UNIT{k}
%   (UNIT is then a cell of units, one per term).

symbols = row.independentSymbol;
if ~iscell(symbols)
    symbols = {symbols};
end
if ~iscell(unit)
    unit = {unit};
end
ivs = {};
for k = 1:numel(independent)
    t = independent(k);
    if ~isstruct(t) || ~isfield(t, 'node') || isempty(t.node)
        continue;
    end
    iv = struct('variable', did2.convert.registeredTerm(t.node, t.name));
    if k <= numel(symbols) && ~isempty(symbols{k})
        iv.symbol = symbols{k};
    end
    u = [];
    if k <= numel(unit)
        u = unit{k};
    end
    if isstruct(u) && ~isempty(u) && ~all(cellfun(@isempty, struct2cell(u)))
        iv.unit = u;
    end
    ivs{end+1} = iv; %#ok<AGROW>
end
if ~isempty(ivs)
    e.independent_variables = did2.build.list(ivs{:});
end
if isstruct(response) && isfield(response, 'node')
    dv = struct('variable', response);
    if ~isempty(row.responseSymbol)
        dv.symbol = row.responseSymbol;
    end
    e.dependent_variable = dv;
end
end
