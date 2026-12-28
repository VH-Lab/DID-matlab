function t = enumTerms()
%ENUMTERMS The closed char lists whose values become ontology terms.
%
%   T = did2.schema.enumTerms() is a struct array, one row per value:
%     T(k).field   the field whose closed list it is
%     T(k).value   the value as a char, as the schema's enum lists it today
%     T(k).node    the term's node ('' while the term is not yet minted)
%     T(k).name    the term's label
%
%   Decided by Jess Haley, 2026-12-28 [enum values are terms] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; Waltham-Data-Science/did-schema#670,
%   VH-Lab/DID-matlab#750):
%     response_transform  'absolute value' -> STATO:0000668 "absolute value"
%       (a tuning calculator's interpolated_values entry and model_fit entry)
%     angle_convention    'compass'   -> EMPTY "compass angle convention"
%                         'cartesian' -> EMPTY "cartesian angle convention"
%       (tuning_curve's value)
%   The two EMPTY terms are being minted in empty-ontology: their nodes are
%   '' here until they are known, and a term is matched by its label as well
%   as by its node (did2.schema.enumText), so nothing waits on the IDs.
%
%   The two field names are each declared in one place in the schema (their
%   classes' copies of one shape), so the table is keyed by the field.
%
%   HOW DID READS AND WRITES THEM (siblings first, did-schema CLAUDE.md §3):
%     a WRITER writes what the LOADED SCHEMA DECLARES (did2.schema.enumValue):
%       the char while the field is `char`, the term once the schema makes
%       it an `ontology_term`, with no switch to flip;
%     a READER reads either (did2.schema.enumText): the char, or the term by
%       its node, else its label.
%
%   See also did2.schema.enumValue, did2.schema.enumText, did2.schema.slotRenames.
t = struct( ...
    'field', {'response_transform', 'angle_convention', 'angle_convention'}, ...
    'value', {'absolute value', 'compass', 'cartesian'}, ...
    'node', {'STATO:0000668', '', ''}, ...
    'name', {'absolute value', 'compass angle convention', 'cartesian angle convention'});
end
