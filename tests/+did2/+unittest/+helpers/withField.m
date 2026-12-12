function s = withField(s, block, field, value)
%WITHFIELD The document struct S with field FIELD of class BLOCK set to VALUE,
%   in either layout: S.(BLOCK).(FIELD) on a NESTED document, S.(FIELD) on a
%   FLAT one (top-level `id` and no `base` block, the shape
%   did2.document.idOf reads as flat; did-schema #414, [flat document layout
%   is the target], Jess Haley, 2026-11-30), whose fields are its top level.
%   For a test that changes one field of an emitted document, so the change
%   reaches the field the reader reads in either layout.
%
%   See also did2.unittest.helpers.withValueCell, did2.document.blockOf.
arguments
    s (1,1) struct
    block (1,:) char
    field (1,:) char
    value
end
if ~isfield(s, 'base') && isfield(s, 'id')
    if strcmp(block, 'entity') && strcmp(field, 'type') && isfield(s, 'entity_type')
        % the entity's type under the name the document carries
        % (`entity_type` on the switch schema, [timestamps, entity_type and
        % text_kind], Jess Haley, 2026-12-01; did2.document.entityTypeOf)
        field = 'entity_type';
    end
    s.(field) = value;
else
    s.(block).(field) = value;
end
end
