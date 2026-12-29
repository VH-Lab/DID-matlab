function name = slotName(className, oldName, declared)
%SLOTNAME The name a writer gives a field one class renames: the one the schema declares.
%
%   NAME = did2.schema.slotName(CLASSNAME, OLDNAME, DECLARED) is the new name
%   of CLASSNAME's field OLDNAME (did2.schema.slotRenames) when DECLARED (the
%   field names the loaded schema declares where the field is written: the
%   cell's sub-fields, as did2.build.timeSlots or a value class's declared
%   fields give them) holds the new name and not the old, and OLDNAME
%   otherwise. A writer writes S.(NAME), so it writes what the schema in use
%   declares: the old name until the schema renames, the new one after.
%
%   An OLDNAME that CLASSNAME does not rename is returned unchanged.
%
%   [three renames finished] and [abbreviations spelled out] (Decided by Jess
%   Haley, 2026-12-28, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md).
%
%   See also did2.schema.slotRenames, did2.schema.slotOf.
arguments
    className (1,:) char
    oldName (1,:) char
    declared = {}
end
name = oldName;
t = did2.schema.slotRenames();
hit = find(strcmp({t.class}, className) & strcmp({t.old}, oldName), 1);
if isempty(hit)
    return;
end
declared = cellstr(declared);
if any(strcmp(declared, t(hit).new)) && ~any(strcmp(declared, oldName))
    name = t(hit).new;
end
end
