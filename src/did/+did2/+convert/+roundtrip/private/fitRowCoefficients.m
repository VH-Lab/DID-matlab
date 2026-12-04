function [p, bad] = fitRowCoefficients(e, row, where)
%FITROWCOEFFICIENTS The v1 parameter vector of an entry with a model row: its coefficients'
% values, named by the row's symbols in stored order, with the TF difference
% of Gaussians' leading constant 0 put back (row.leadingZero). A coefficient's
% symbol is its `symbol`, or its variable's name in a fit migrated before
% (fitSymbolOf); one with a `symbol` must hold that symbol's registered term
% (row.terms; [fit symbols need term nodes], Decided by Jess Haley,
% 2026-12-03), else it is listed in BAD.
bad = {};
p = [];
c = asCell(getIn(e, 'coefficients'));
for k = 1:numel(c)
    [name, fromSymbol] = fitSymbolOf(c{k});
    if k > numel(row.symbols) || ~strcmp(name, row.symbols{k})
        bad{end+1} = sprintf('%s: coefficient %d is "%s", not the symbol %s of %s', ...
            where, k, name, symbolAt(row, k), row.name); %#ok<AGROW>
        p = [];
        return;
    end
    if fromSymbol
        b = fitTermBad(c{k}, row, k, sprintf('%s: coefficient %d (%s)', where, k, name));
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
if row.leadingZero
    p = [0; p];
end
end

function s = symbolAt(row, k)
s = '(none)';
if k <= numel(row.symbols)
    s = row.symbols{k};
end
end
