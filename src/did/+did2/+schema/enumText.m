function [text, known] = enumText(x, field)
%ENUMTEXT Read a closed-list value written as a char or as its term.
%
%   [TEXT, KNOWN] = did2.schema.enumText(X, FIELD) reads FIELD's value X as
%   the char the schema's enum spells today (did2.schema.enumTerms):
%     a char or string    TEXT is it, trimmed (KNOWN: it is one of FIELD's
%                         values, ignoring case; TEXT is then the table's
%                         spelling);
%     a term {node, name} TEXT is the value of the row whose node is the
%                         term's (when both are known), else whose label is
%                         the term's name (ignoring case): the EMPTY terms'
%                         nodes are not known yet, so a term is read by its
%                         label too. KNOWN is true. A term that matches no
%                         row gives TEXT its name and KNOWN false, so a
%                         reader can say what it cannot place;
%     empty               TEXT '' and KNOWN false.
%   A one-element list (a cell or struct array, as jsondecode gives it) is
%   read at its element. So a document written before or after the schema
%   changes the field to a term reads the same.
%
%   [enum values are terms] (Decided by Jess Haley, 2026-12-28, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md).
%
%   See also did2.schema.enumTerms, did2.schema.enumValue.
arguments
    x
    field (1,:) char
end
text = '';
known = false;
if iscell(x) && isscalar(x); x = x{1}; end
if isempty(x)
    return;
end
t = did2.schema.enumTerms();
rows = t(strcmp({t.field}, field));
if ischar(x) || (isstring(x) && isscalar(x))
    text = strtrim(char(x));
    hit = find(strcmpi({rows.value}, text), 1);
    if ~isempty(hit)
        text = rows(hit).value;
        known = true;
    end
    return;
end
if ~(isstruct(x) && isscalar(x))
    return;
end
node = '';
name = '';
if isfield(x, 'node') && ~isempty(x.node); node = strtrim(char(x.node)); end
if isfield(x, 'name') && ~isempty(x.name); name = strtrim(char(x.name)); end
hit = [];
if ~isempty(node)
    key = did2.schema.curieKey(node);
    for k = 1:numel(rows)
        if ~isempty(rows(k).node) && strcmp(did2.schema.curieKey(rows(k).node), key)
            hit = k;
            break;
        end
    end
end
if isempty(hit) && ~isempty(name)
    hit = find(strcmpi({rows.name}, name), 1);
end
if isempty(hit)
    text = name;
    return;
end
text = rows(hit).value;
known = true;
end
