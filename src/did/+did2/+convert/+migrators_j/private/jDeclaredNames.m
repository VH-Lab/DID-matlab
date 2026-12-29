function names = jDeclaredNames(def)
%JDECLAREDNAMES The sub-field names a schema field declaration DEF declares
%   (a cellstr; {} for [] or a field with no sub-fields). DEF is what
%   jSchemaField / jFitField return. A writer passes NAMES to
%   did2.schema.slotName to write a renamed sub-field under the name the
%   schema in use declares ([abbreviations spelled out], Decided by Jess
%   Haley, 2026-12-28, did-schema docs/plans/did_v2_go_forward_class_audit.md).
names = {};
if ~isstruct(def) || ~isfield(def, 'fields') || isempty(def.fields)
    return;
end
f = def.fields;
if isstruct(f)
    f = num2cell(reshape(f, 1, []));
end
for k = 1:numel(f)
    if isstruct(f{k}) && isfield(f{k}, 'name')
        names{end+1} = char(f{k}.name); %#ok<AGROW>
    end
end
end
