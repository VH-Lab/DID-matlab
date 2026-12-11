function tf = fitDeclares(steps)
%FITDECLARES Does the loaded schema declare STEPS below a tuning fit entry?
%
%   TF = did2.unittest.helpers.fitDeclares(STEPS). STEPS is a cell of field
%   names below one fit entry ({'metrics', 'relative_max_gain'},
%   {'response_transform'}, {'coefficients', 'symbol'}). True when
%   tuning_curve.value.model_fit declares them (the fits' one home before
%   2026-12-11), or, [one real class per calculator] (Decided by Jess Haley,
%   2026-12-11, did-schema did_v2_go_forward_class_audit.md), when a named
%   tuning calculator's own block declares them under its `model_fit`: the
%   union the tuning value held is now spread over the five classes (the
%   test mirror of DID-matlab's +migrators_j/private/jFitPath).
tf = did2.unittest.helpers.schemaDeclares('tuning_curve', [{'value', 'model_fit'}, reshape(steps, 1, [])]);
if tf
    return;
end
for cls = {'orientation_direction_tuning_calculation', 'contrast_tuning_calculation', ...
        'spatial_frequency_tuning_calculation', 'temporal_frequency_tuning_calculation', ...
        'speed_tuning_calculation'}
    [blk, inBlock] = did2.unittest.helpers.resultBlockName(cls{1});
    if inBlock && did2.unittest.helpers.schemaDeclares(cls{1}, [{blk, 'model_fit'}, reshape(steps, 1, [])])
        tf = true;
        return;
    end
end
end
