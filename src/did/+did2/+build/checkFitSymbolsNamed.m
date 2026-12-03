function checkFitSymbolsNamed(fits, where)
%CHECKFITSYMBOLSNAMED A fit with an equation names every coefficient and
%   constraint by a symbol, unique within the fit.
%
%   did2.build.checkFitSymbolsNamed(FITS, WHERE) raises did2:build:ruleViolated
%   (rule fit_symbols_named) when one of FITS has a non-empty `equation` and
%   one of its `coefficients` or `constraints` has no `symbol`, or two of them
%   (across both lists) have the same `symbol`. FITS is one fit entry (a
%   `model_fit.value`) or a list of them (a `tuning_curve.value.model_fit` or
%   `contrast_sensitivity.value.model_fit`), as a struct array or a cell;
%   WHERE names it in the message. A fit with no equation (a cubic spline) is
%   not checked.
%
%   Decided by Jess Haley, 2026-12-03, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [a fit with an equation names
%   every symbol] (S1: "when a fit's `equation` is filled in, every
%   coefficient and constraint carries a `symbol`, unique within the fit (a
%   rule)"); tracked in Waltham-Data-Science/did-schema#474. The rule NAME
%   `fit_symbols_named` is Proposed (not decided). +build/private/checkRules.m
%   checks it under that name when a class declares it; no class declares it
%   yet (siblings first: this check lands in DID-matlab before did-schema
%   declares the rule on model_fit, tuning_curve and contrast_sensitivity).

arguments
    fits
    where (1,:) char = 'model_fit'
end

items = asItems(fits);
for f = 1:numel(items)
    e = items{f};
    if ~isstruct(e) || ~isscalar(e) || ~isfield(e, 'equation') || isAbsentText(e.equation)
        continue;
    end
    at = where;
    if numel(items) > 1
        at = sprintf('%s %d', where, f - 1);
    end
    seen = {};
    for list = {'coefficients', 'constraints'}
        if ~isfield(e, list{1})
            continue;
        end
        entries = asItems(e.(list{1}));
        for k = 1:numel(entries)
            c = entries{k};
            sym = '';
            if isstruct(c) && isscalar(c) && isfield(c, 'symbol') && ~isAbsentText(c.symbol)
                sym = strtrim(char(c.symbol));
            end
            if isempty(sym)
                error('did2:build:ruleViolated', ...
                    ['fit_symbols_named (%s): the fit has an `equation`, so every ' ...
                     'coefficient and constraint carries a `symbol`; %s %d (%s) has none.'], ...
                    at, list{1}, k - 1, variableName(c));
            end
            if any(strcmp(seen, sym))
                error('did2:build:ruleViolated', ...
                    ['fit_symbols_named (%s): the symbol "%s" names two coefficients or ' ...
                     'constraints of one fit; a symbol is unique within the fit.'], at, sym);
            end
            seen{end+1} = sym; %#ok<AGROW>
        end
    end
end
end

function items = asItems(x)
% a list given as a struct array or a cell, as a 1 x N cell of its entries
if iscell(x)
    items = reshape(x, 1, []);
elseif isstruct(x)
    items = num2cell(reshape(x, 1, []));
else
    items = {};
end
end

function tf = isAbsentText(x)
tf = isempty(x) || ((ischar(x) || (isstring(x) && isscalar(x))) && isempty(strtrim(char(x))));
end

function s = variableName(c)
s = '';
if isstruct(c) && isscalar(c) && isfield(c, 'variable') && isstruct(c.variable) ...
        && isscalar(c.variable) && isfield(c.variable, 'name')
    s = char(c.variable.name);
end
end
