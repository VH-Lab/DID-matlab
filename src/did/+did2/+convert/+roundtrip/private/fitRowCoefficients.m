function [p, bad] = fitRowCoefficients(e, row, where)
%FITROWCOEFFICIENTS The v1 parameter vector of an entry with a model row: its coefficients'
% values, named by the row's symbols in stored order, with the TF difference
% of Gaussians' leading constant 0 put back (row.leadingZero). A coefficient's
% symbol is its `symbol`, or its variable's name in a fit migrated before
% (fitSymbolOf); one with a `symbol` must hold that symbol's registered term
% (row.terms; [fit symbols need term nodes], Decided by Jess Haley,
% 2026-12-03), else it is listed in BAD.
% ROW.heldInVector (the speed fits): the writer's vector also stores each
% held coefficient, which the entry states only as its constraint, so the
% coefficients are the row's symbols without the held ones, and each held
% value is put back at its place.
bad = {};
p = [];
symbols = row.symbols;
held = zeros(1, 0);
heldValues = zeros(1, 0);
if row.heldInVector
    for k = 1:size(row.constraints, 1)
        held(end+1) = find(strcmp(row.symbols, row.constraints{k, 1}), 1); %#ok<AGROW>
        heldValues(end+1) = double(row.constraints{k, 2}); %#ok<AGROW>
    end
    symbols(held) = [];
end
c = asCell(getIn(e, 'coefficients'));
for k = 1:numel(c)
    [name, fromSymbol] = fitSymbolOf(c{k});
    if k > numel(symbols) || ~strcmp(name, symbols{k})
        bad{end+1} = sprintf('%s: coefficient %d is "%s", not the symbol %s of %s', ...
            where, k, name, symbolAt(symbols, k), row.name); %#ok<AGROW>
        p = [];
        return;
    end
    if fromSymbol
        b = fitTermBad(c{k}, row, find(strcmp(row.symbols, name), 1), ...
            sprintf('%s: coefficient %d (%s)', where, k, name));
        if ~isempty(b)
            bad = [bad, b]; %#ok<AGROW>
            p = [];
            return;
        end
    end
    v = coefValue(c{k});   % `numeric` (an old `value` is refused)
    if isempty(v)
        v = NaN;   % a NaN coefficient read back from JSON null
    end
    p(end+1, 1) = double(v(1)); %#ok<AGROW>
end
if ~isempty(held) && ~isempty(p)
    if numel(p) ~= numel(symbols)
        bad{end+1} = sprintf('%s: %d coefficients, not the %d of %s besides the held %s', ...
            where, numel(p), numel(symbols), row.name, strjoin(row.symbols(held), ', '));
        p = [];
        return;
    end
    full = zeros(numel(row.symbols), 1);
    full(setdiff(1:numel(row.symbols), held)) = p;
    full(held) = heldValues;
    p = full;
end
if row.leadingZero
    p = [0; p];
end
end

function s = symbolAt(symbols, k)
s = '(none)';
if k <= numel(symbols)
    s = symbols{k};
end
end
