function s = oldSlotNames(s, className)
%OLDSLOTNAMES A built block with the fields CLASSNAME renames read under their old names.
%
%   S = did2.unittest.helpers.oldSlotNames(S, CLASSNAME). For each field
%   CLASSNAME renames (did2.schema.slotRenames), the value S holds under the
%   new name (did2.schema.slotOf: the new name, else the old) is put under
%   the old name and the new name removed, so a test written for the old
%   names checks the same values on a schema before or after did-schema
%   renames ([abbreviations spelled out], Decided by Jess Haley, 2026-12-28,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md; the pattern of
%   VH-Lab/DID-matlab#761, "either name"). For 'tuning_curve' the value's
%   `control` and the control's `pooled` are read the same way.
%
%   A struct holding BOTH names is an error here (a writer wrote both), so
%   the helper cannot hide one: 'oldSlotNames:both'. That the name written is
%   the one the schema declares is tested in testSpelledOutNames.
if ~(isstruct(s) && isscalar(s))
    return;
end
t = did2.schema.slotRenames();
t = t(strcmp({t.class}, className));
for k = 1:numel(t)
    if isfield(s, t(k).new) && isfield(s, t(k).old)
        error('oldSlotNames:both', 'both %s and %s are written', t(k).old, t(k).new);
    end
    if isfield(s, t(k).new)
        s.(t(k).old) = did2.schema.slotOf(s, className, t(k).old);
        s = rmfield(s, t(k).new);
    end
end
if strcmp(className, 'tuning_curve') && isfield(s, 'control') ...
        && isstruct(s.control) && isscalar(s.control)
    s.control = did2.unittest.helpers.oldSlotNames(s.control, className);
    if isfield(s.control, 'pooled')
        s.control.pooled = did2.unittest.helpers.oldSlotNames(s.control.pooled, className);
    end
end
end
