function tf = jFitPath(leafClass, steps)
%JFITPATH Does the schema in use declare STEPS below a tuning fit entry
%   where LEAFCLASS's fits go?
%
%   TF = jFitPath(LEAFCLASS, STEPS). STEPS is a cell of field names below
%   one fit entry ({'metrics', 'relative_max_gain'}, {'response_transform'},
%   {'coefficients', 'symbol'}). Where the fits go: the calculator's own
%   block (jResultBlock, [one real class per calculator], Decided by Jess
%   Haley, 2026-12-11) when the schema declares it on LEAFCLASS, else
%   tuning_curve.value.model_fit, as before. LEAFCLASS '' asks the second.

arguments
    leafClass (1,:) char
    steps cell
end
b = '';
if ~isempty(leafClass)
    b = jResultBlock(leafClass);
end
if isempty(b)
    tf = jSchemaHasPath('tuning_curve', [{'value', 'model_fit'}, reshape(steps, 1, [])]);
else
    tf = jSchemaHasPath(leafClass, [{b, 'model_fit'}, reshape(steps, 1, [])]);
end
end
