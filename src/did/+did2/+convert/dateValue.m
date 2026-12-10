function [cells, kind] = dateValue(texts, precision, cache)
%DATEVALUE A date assertion's value cells, on whichever date leaf the schema declares.
%
%   [CELLS, KIND] = did2.convert.dateValue(TEXTS, PRECISION) builds the value
%   cells for the date texts TEXTS (a cellstr, each written at the precision
%   the source had: '2021', '2024-01', '2024-01-15', ...) and returns the
%   statement's value kind KIND, for did2.build.statement(..., 'ValueKind',
%   KIND). did2.convert.dateValue(..., CACHE) asks CACHE.
%
%   Each cell is {datetime: <text>} ([the date leaf becomes datetime],
%   Decided by Jess Haley, 2026-12-03); PRECISION is not written, because the
%   text carries it, and is accepted only so callers are unchanged. The
%   fallback that wrote the old `date` leaf ({instant, precision}) is removed
%   now that every did-schema branch DID-matlab reads declares `datetime`
%   (did-schema #449; see did2.convert.dateLeaf).
%
%   See also did2.convert.dateLeaf, did2.convert.dateText.
if nargin < 2; precision = ''; end %#ok<NASGU>
if nargin < 3; cache = []; end
texts = cellstr(string(texts));
kind = did2.convert.dateLeaf(cache);
cells = did2.build.valueCell('datetime', texts);
end
