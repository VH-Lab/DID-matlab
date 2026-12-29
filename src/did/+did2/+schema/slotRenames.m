function t = slotRenames()
%SLOTRENAMES The renames of a field OF ONE CLASS, while the schema switches names.
%
%   T = did2.schema.slotRenames() is a struct array, one row per rename:
%     T(k).class    the class (or value kind) whose field is renamed
%     T(k).old      its name before
%     T(k).new      its name after
%
%   Decided by Jess Haley, 2026-12-28 [three renames finished] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; the 2026-12-27 v2 schema
%   review's D8, Waltham-Data-Science/did-schema#670, VH-Lab/DID-matlab#750):
%     datetime.source_value -> source_text
%     formulation.type      -> formulation_type
%     label.name            -> label.label
%
%   Decided by Jess Haley, 2026-12-28 [abbreviations spelled out] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; Waltham-Data-Science/did-schema#670,
%   VH-Lab/DID-matlab#750):
%     goodness.r2       -> r_squared          (a fit entry's `goodness`: the
%     goodness.sse      -> sum_squared_error   model_fit value's, and every
%                                               tuning calculator's model_fit)
%     tuning_curve.stddev -> standard_deviation (the curve's, its control's
%     tuning_curve.stderr -> standard_error      and the pooled control's)
%     pressure.mmhg     -> millimeters_of_mercury (pressure's canonical field)
%   `goodness` is the fit entry's goodness block, not a class: the key only
%   scopes the rename, as a class does for the others.
%
%   WHY A TABLE OF ITS OWN. did2.schema.fieldRenames maps a field name to its
%   new name for EVERY class (the flat layout's renames, did-schema #414).
%   These names are generic: `source_value` stays the source number of
%   a quantity, `type` the type of an entity, `name` the name of many
%   things. Each is renamed only on its class, so the table is keyed by the
%   class too.
%
%   HOW DID READS AND WRITES THEM (siblings first, did-schema CLAUDE.md §3,
%   "a removed or renamed field": DID reads both shapes before the schema
%   removes the old one):
%     a WRITER writes the name the LOADED SCHEMA DECLARES on that class
%       (did2.schema.slotName), the pattern of did2.build.timeSlots,
%       did2.schema.cache/datumOrderBlock and did2.convert.dateLeaf: the old
%       name until the schema renames, the new one after, with no switch to
%       flip;
%     a READER reads the new name and else the old (did2.schema.slotOf), so
%       a document written before or after the rename reads the same.
%
%   See also did2.schema.slotName, did2.schema.slotOf, did2.schema.fieldRenames.
t = struct( ...
    'class', {'datetime', 'formulation', 'label', ...
        'goodness', 'goodness', 'tuning_curve', 'tuning_curve', 'pressure'}, ...
    'old', {'source_value', 'type', 'name', ...
        'r2', 'sse', 'stddev', 'stderr', 'mmhg'}, ...
    'new', {'source_text', 'formulation_type', 'label', ...
        'r_squared', 'sum_squared_error', 'standard_deviation', 'standard_error', ...
        'millimeters_of_mercury'});
end
