function [v, condText] = rigStatementValue(st)
%RIGSTATEMENTVALUE The value of a rig statement, and its file-name-pattern condition.
%
%   [V, CONDTEXT] = did2.convert.rigStatementValue(ST) reads the assertion
%   ST (a struct, either layout): V is a {node, name} struct for a term
%   statement, a cellstr for a text statement ({} when none is found);
%   CONDTEXT is the text of its `file name pattern` condition ('' when none),
%   as +migrators_j/daqmetadatareader.m writes it ([DAQ setup is statements
%   about the rig], Jess Haley, 2026-12-10).
v = {};
condText = '';
if isa(st, 'did2.document'); st = st.toStruct(); end
if ~isstruct(st) || ~isscalar(st); return; end
raw = [];
if isfield(st, 'value')
    raw = st.value;   % flat
else
    fns = fieldnames(st);
    for k = 1:numel(fns)
        b = st.(fns{k});
        if any(strcmp(fns{k}, {'document_class', 'base', 'depends_on', 'files'})); continue; end
        if isstruct(b) && isscalar(b) && isfield(b, 'value')
            raw = b.value;
            break;
        end
    end
end
v = asValue(raw);
conds = [];
if isfield(st, 'conditions')
    conds = st.conditions;
else
    blk = did2.document.blockOf(st, 'statement');
    if isstruct(blk) && isfield(blk, 'conditions'); conds = blk.conditions; end
end
if iscell(conds) && ~isempty(conds); conds = [conds{:}]; end
T = did2.convert.rigStatementTerms();
for k = 1:numel(conds)
    c = conds(k);
    if ~isstruct(c) || ~isfield(c, 'variable'); continue; end
    if isfield(c.variable, 'name') && strcmpi(strtrim(char(c.variable.name)), T.variables.file_name_pattern.name)
        t = [];
        if isfield(c, 'text'); t = c.text; elseif isfield(c, 'value'); t = c.value; end
        t = asValue(t);
        if iscell(t) && ~isempty(t); condText = t{1}; elseif ischar(t); condText = t; end
    end
end
end

function v = asValue(raw)
v = {};
if iscell(raw)
    if ~isempty(raw) && all(cellfun(@ischar, raw)); v = raw; return; end
    raw = [raw{:}];
end
if ischar(raw) || (isstring(raw) && isscalar(raw))
    v = {char(raw)};
elseif isstruct(raw) && ~isempty(raw)
    if isfield(raw, 'node') || (isfield(raw, 'name') && ~isfield(raw, 'text'))
        v = raw(1);
    elseif isfield(raw, 'term') && isstruct(raw(1).term)
        v = raw(1).term;
    elseif isfield(raw, 'text')
        v = arrayfun(@(c) char(c.text), raw, 'UniformOutput', false);
    end
end
end
