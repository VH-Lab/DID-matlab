function s = ambiguousTermNameText(name, rows)
%AMBIGUOUSTERMNAMETEXT The words for a name several registered terms share.
%
%   S = did2.schema.ambiguousTermNameText(NAME, ROWS) is
%   'the name "NAME" names several terms (nodes A, B); give the node', with
%   every row of ROWS (a struct array of registered terms, as
%   did2.schema.termByName returns them) named by its node, a row with no
%   node (a staged term) as '(staged, no node)'. It is the one wording of the
%   refusal (did2:schema:ambiguousTermName), of did2.schema.termRegistered's
%   reason and of did2.database.sqlitedb's staged-term note, so each names
%   every match ([one name per term, per value list], Jess Haley,
%   2026-12-31; VH-Lab/DID-matlab#785).
%
%   See also did2.schema.termByName.

arguments
    name {mustBeText}
    rows struct
end

s = sprintf('the name "%s" names several terms (nodes %s); give the node', ...
    strtrim(char(name)), nodeList(rows));
end

function t = nodeList(rows)
% every row's node, in registry order, joined by ', '
parts = cell(1, numel(rows));
for k = 1:numel(rows)
    n = strtrim(char(rows(k).node));
    if isempty(n)
        n = '(staged, no node)';
    end
    parts{k} = n;
end
t = strjoin(parts, ', ');
end
