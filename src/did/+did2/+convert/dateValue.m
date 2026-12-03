function [cells, kind] = dateValue(texts, precision, cache)
%DATEVALUE A date assertion's value cells, on whichever date leaf the schema declares.
%
%   [CELLS, KIND] = did2.convert.dateValue(TEXTS, PRECISION) builds the value
%   cells for the date texts TEXTS (a cellstr, each written at the precision
%   the source had: '2021', '2024-01', '2024-01-15', ...) and returns the
%   statement's value kind KIND, for did2.build.statement(..., 'ValueKind',
%   KIND). did2.convert.dateValue(..., CACHE) asks CACHE.
%
%   On a schema with the `datetime` leaf ([the date leaf becomes datetime],
%   Decided by Jess Haley, 2026-12-03) each cell is {datetime: <text>} and
%   PRECISION is not written: the text carries it. On today's schema (the
%   `date` leaf) each cell is {instant: <text>, precision: PRECISION}, as
%   before. PRECISION is 'year', 'month' or 'day'; '' derives it from the
%   first text's number of numeric parts (one: year, two: month, else day).
%
%   See also did2.convert.dateLeaf, did2.convert.dateText.
if nargin < 2; precision = ''; end
if nargin < 3; cache = []; end
texts = cellstr(string(texts));
kind = did2.convert.dateLeaf(cache);
if strcmp(kind, 'datetime')
    cells = did2.build.valueCell('datetime', texts);
    return;
end
if isempty(precision)
    switch numel(regexp(texts{1}, '\d+', 'match'))
        case 1, precision = 'year';
        case 2, precision = 'month';
        otherwise, precision = 'day';
    end
end
cells = did2.build.valueCell('date', texts, 'Fields', struct('precision', precision));
end
