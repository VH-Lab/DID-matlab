function s = slotsAsOld(s, className)
%SLOTSASOLD A v2 block read under the old names of the fields CLASSNAME renames.
%
%   S = slotsAsOld(S, CLASSNAME). For each field CLASSNAME renames
%   (did2.schema.slotRenames: 'goodness' r2 / sse, 'tuning_curve' stddev /
%   stderr), the value S holds under the new name is read
%   (did2.schema.slotOf: the new name, else the old) and put under the OLD
%   name, so an inverse written for the old names reads a document written
%   before or after did-schema renames ([abbreviations spelled out], Decided
%   by Jess Haley, 2026-12-28, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md). A struct holding BOTH
%   names is left as it is: the inverse places the old one and lists the new
%   one as content it has no place for, so neither is dropped unseen.
%   Anything that is not a scalar struct is returned unchanged.
if ~(isstruct(s) && isscalar(s))
    return;
end
t = did2.schema.slotRenames();
t = t(strcmp({t.class}, className));
for k = 1:numel(t)
    if isfield(s, t(k).new) && ~isfield(s, t(k).old)
        [v, name] = did2.schema.slotOf(s, className, t(k).old);
        if strcmp(name, t(k).new)
            s.(t(k).old) = v;
            s = rmfield(s, t(k).new);
        end
    end
end
end
