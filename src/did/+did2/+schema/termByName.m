function [e, rows] = termByName(ix, name, within, options)
%TERMBYNAME The registered term a NAME names, refusing a name several terms share.
%
%   [E, ROWS] = did2.schema.termByName(IX, NAME) looks NAME up in the term
%   index IX (did2.schema.termIndex; [] = the shared cache's) by
%   did2.schema.termNameKey (case, spaces, underscores and hyphens ignored).
%   ROWS is every registered term of that name, a 1xN struct array in
%   registry order ([] when none). E is the one row when N is 1, [] when N
%   is 0. When N is more than 1 the name alone does not say which term is
%   meant, and nothing is picked: the call raises
%   did2:schema:ambiguousTermName, "the name X names several terms (nodes
%   A, B); give the node".
%
%   [E, ROWS] = did2.schema.termByName(IX, NAME, WITHIN) resolves NAME
%   within a value list: WITHIN is the nodes a field or value list allows
%   (a cellstr, or a struct array of terms with a `node`), compared by
%   did2.schema.curieKey. ROWS keeps only the rows whose node WITHIN holds,
%   so two terms of one name in different lists resolve, each in its own.
%   WITHIN empty ({}, the default) is no context.
%
%   'OnAmbiguous', 'empty' returns E = [] with every match in ROWS instead of
%   raising, for a caller that reports the matches itself (a reason text).
%
%   Two registered terms may share a name when no one value list holds both
%   (Jess Haley, 2026-12-31, did-schema did_v2_go_forward_class_audit.md
%   [one name per term, per value list]; VH-Lab/DID-matlab#785): e.g.
%   IAO:0000010 'software' (an entity type) and credit:software (a CRediT
%   role). A lookup by name with no context shows every match with its node
%   and never picks one.
%
%   See also did2.schema.termIndex, did2.schema.termNameKey,
%   did2.convert.registeredTerm.

arguments
    ix = []          % a did2.schema.termIndex, or [] for the shared cache's
    name {mustBeText} = ''
    within = {}      % the nodes a field or value list allows; {} = no context
    options.OnAmbiguous {mustBeMember(options.OnAmbiguous, {'error', 'empty'})} = 'error'
end

e = [];
rows = [];
name = strtrim(char(name));
if isempty(name)
    return;
end
if isempty(ix)
    ix = did2.schema.termIndex();
end
if ~isstruct(ix) || ~isfield(ix, 'present') || ~ix.present
    return;
end
key = did2.schema.termNameKey(name);
if isempty(key) || ~isKey(ix.byName, key)
    return;
end
rows = ix.byName(key);
keys = withinKeys(within);
if ~isempty(keys)
    keep = arrayfun(@(r) ~isempty(r.node) && any(strcmp(did2.schema.curieKey(r.node), keys)), rows);
    rows = rows(keep);
    if isempty(rows)
        rows = [];
        return;
    end
end
if isscalar(rows)
    e = rows;
    return;
end
if strcmp(options.OnAmbiguous, 'error')
    error('did2:schema:ambiguousTermName', '%s.', did2.schema.ambiguousTermNameText(name, rows));
end
end

function keys = withinKeys(within)
% the curieKeys of the nodes WITHIN names ({} when none)
keys = {};
if isempty(within)
    return;
end
if isstruct(within)
    if ~isfield(within, 'node')
        return;
    end
    nodes = arrayfun(@(t) char(t.node), within, 'UniformOutput', false);
elseif ischar(within) || isstring(within)
    nodes = cellstr(within);
elseif iscell(within)
    nodes = cellfun(@char, within, 'UniformOutput', false);
else
    return;
end
nodes = nodes(~cellfun(@isempty, strtrim(nodes)));
keys = cellfun(@did2.schema.curieKey, nodes, 'UniformOutput', false);
end
