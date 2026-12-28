function t = jDeclaredType(def)
%JDECLAREDTYPE The `type` a schema field declaration DEF declares ('' for []
%   or an untyped field). DEF is what jSchemaField / jFitField return. A
%   writer of a closed-list value passes T to did2.schema.enumValue: the char
%   while the field is `char`, its term once the schema makes it an
%   `ontology_term` ([enum values are terms], Decided by Jess Haley,
%   2026-12-28, did-schema docs/plans/did_v2_go_forward_class_audit.md).
t = '';
if isstruct(def) && isfield(def, 'type') && ~isempty(def.type)
    t = char(def.type);
end
end
