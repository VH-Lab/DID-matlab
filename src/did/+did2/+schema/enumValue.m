function v = enumValue(field, value, declaredType)
%ENUMVALUE What a writer writes for a closed-list value: the char or its term.
%
%   V = did2.schema.enumValue(FIELD, VALUE, DECLAREDTYPE) is the value a
%   writer puts in FIELD for the closed-list value VALUE (a char, as v1 and
%   the schema's enum spell it: 'absolute value', 'compass', 'cartesian').
%   DECLAREDTYPE is the type the loaded schema declares for FIELD where it is
%   written (did2.build.declaredField, or the field's `type`):
%     'ontology_term'  V is the term {node, name} of did2.schema.enumTerms,
%                      as the term registry writes it (did2.convert.
%                      registeredTerm: by its node when the node is known,
%                      else by its label, so a term the registry holds is
%                      written with the node the registry gives it);
%     anything else    V is VALUE, the char (the schema's enum as it is
%                      today).
%   So a writer writes what the schema in use declares: the char until the
%   schema changes the field to a term, the term after, with no switch.
%
%   VALUE is matched to the table ignoring case and outer spaces. For an
%   `ontology_term` field, a VALUE the table does not hold is the error
%   'did2:schema:enumValueHasNoTerm': no term is invented for it.
%
%   [enum values are terms] (Decided by Jess Haley, 2026-12-28, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md).
%
%   See also did2.schema.enumTerms, did2.schema.enumText.
arguments
    field (1,:) char
    value {mustBeText}
    declaredType = ''
end
value = strtrim(char(value));
v = value;
if ~strcmp(char(declaredType), 'ontology_term')
    return;
end
t = did2.schema.enumTerms();
hit = find(strcmp({t.field}, field) & strcmpi({t.value}, value), 1);
if isempty(hit)
    error('did2:schema:enumValueHasNoTerm', ...
        ['%s is an ontology_term in the schema in use, and "%s" is not one of ' ...
         'its values with a term (did2.schema.enumTerms, [enum values are terms]).'], ...
        field, value);
end
v = did2.convert.registeredTerm(t(hit).node, t(hit).name);
end
