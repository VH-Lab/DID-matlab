function [value, name] = slotOf(s, className, oldName, default)
%SLOTOF Read a field one class renames, under either name.
%
%   [VALUE, NAME] = did2.schema.slotOf(S, CLASSNAME, OLDNAME) reads, from the
%   struct S (a cell or block of a CLASSNAME), the field CLASSNAME renames
%   from OLDNAME (did2.schema.slotRenames): S.<new> when S has it, else
%   S.OLDNAME. NAME is the name read. With neither field, VALUE is DEFAULT
%   ([] when not given) and NAME is ''. The schema is not asked: the document
%   says which name it was written with, so a document written before or
%   after the rename reads the same.
%
%   An OLDNAME that CLASSNAME does not rename is read as OLDNAME.
%
%   [three renames finished] and [abbreviations spelled out] (Decided by Jess
%   Haley, 2026-12-28, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md).
%
%   See also did2.schema.slotRenames, did2.schema.slotName.
arguments
    s
    className (1,:) char
    oldName (1,:) char
    default = []
end
value = default;
name = '';
% a one-element list (a cell, or a struct array, as jsondecode or did2.build
% give it) is read at its first element
if iscell(s) && ~isempty(s); s = s{1}; end
if isstruct(s) && ~isempty(s); s = s(1); end
if ~(isstruct(s) && isscalar(s))
    return;
end
t = did2.schema.slotRenames();
hit = find(strcmp({t.class}, className) & strcmp({t.old}, oldName), 1);
names = {oldName};
if ~isempty(hit)
    names = {t(hit).new, oldName};
end
for k = 1:numel(names)
    if isfield(s, names{k})
        value = s.(names{k});
        name = names{k};
        return;
    end
end
end
