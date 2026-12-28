function def = jFitField(leafClass, steps)
%JFITFIELD The declaration the schema in use gives STEPS below a tuning fit
%   entry where LEAFCLASS's fits go, [] when it declares none.
%
%   DEF = jFitField(LEAFCLASS, STEPS). Where the fits go, as jFitPath: the
%   calculator's own block (jResultBlock, [one real class per calculator],
%   Decided by Jess Haley, 2026-12-11) when the schema declares it on
%   LEAFCLASS, else tuning_curve.value.model_fit. STEPS {} is the fit entry
%   itself. A writer reads a field's `type` (did2.schema.enumValue, [enum
%   values are terms]) or its sub-field names (jDeclaredNames, [abbreviations
%   spelled out]) from DEF (Decided by Jess Haley, 2026-12-28).

arguments
    leafClass (1,:) char
    steps cell
end
b = '';
if ~isempty(leafClass)
    b = jResultBlock(leafClass);
end
if isempty(b)
    def = jSchemaField('tuning_curve', [{'value', 'model_fit'}, reshape(steps, 1, [])]);
else
    def = jSchemaField(leafClass, [{b, 'model_fit'}, reshape(steps, 1, [])]);
end
end
