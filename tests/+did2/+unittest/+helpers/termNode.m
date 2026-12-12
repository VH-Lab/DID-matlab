function node = termNode(t)
%TERMNODE The node of the term T as text: '' when T has none (a staged term
%   is written by name, with no `node` field or an empty one).
node = '';
if isstruct(t) && isscalar(t) && isfield(t, 'node') && ~isempty(t.node)
    node = char(t.node);
end
end
