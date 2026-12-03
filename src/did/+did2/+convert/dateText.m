function [text, ok] = dateText(value)
%DATETEXT The date text a date value cell holds, on either date leaf.
%
%   [TEXT, OK] = did2.convert.dateText(VALUE) reads one date value cell (a
%   struct, or a one-element cell or struct array of them): its `datetime`
%   ([the date leaf becomes datetime], Decided by Jess Haley, 2026-12-03),
%   else its `instant` (today's `date` leaf). TEXT is char; OK is false, and
%   TEXT '', when VALUE holds neither. Readers read both shapes until every
%   schema they read has the `datetime` leaf (siblings first).
%
%   See also did2.convert.dateLeaf, did2.convert.dateValue.
text = '';
ok = false;
if iscell(value)
    if isempty(value); return; end
    value = value{1};
end
if ~isstruct(value) || isempty(value); return; end
value = value(1);
for f = {'datetime', 'instant'}
    if isfield(value, f{1}) && ~isempty(value.(f{1}))
        v = value.(f{1});
        if iscell(v); v = v{1}; end
        text = char(string(v));
        ok = true;
        return;
    end
end
end
