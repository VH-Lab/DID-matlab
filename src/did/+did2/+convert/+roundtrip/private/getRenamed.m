function [v, found] = getRenamed(s, oldName)
%GETRENAMED The value of a field the flat layout renames, read in either layout.
%
%   [V, FOUND] = getRenamed(S, OLDNAME) is getIn(S, NAME), NAME the field's
%   new name when S carries it and OLDNAME otherwise
%   (did2.schema.renamedFieldOf; did2.schema.fieldRenames lists the names,
%   did-schema #414 [field renames for consistency], [timestamps,
%   entity_type and text_kind]).
[v, found] = getIn(s, did2.schema.renamedFieldOf(firstOf(s), oldName));
end
