function [name, declared] = resultBlockName(className)
%RESULTBLOCKNAME The field a named tuning calculator's own results go in, and
%   whether the schema in use declares it.
%
%   [NAME, DECLARED] = did2.unittest.helpers.resultBlockName(CLASSNAME).
%   [one real class per calculator] (Decided by Jess Haley, 2026-12-11,
%   did-schema did_v2_go_forward_class_audit.md): each named tuning
%   calculator's class declares its results (significance, model_fit and,
%   where it has them, circular_statistics and interpolated_values) in one
%   field named for the calculator. NAME is that field for CLASSNAME ('' for
%   any other class); DECLARED is true when the loaded schema declares it
%   (the mirror of DID-matlab's +migrators_j/private/jResultBlock).
switch className
    case 'orientation_direction_tuning_calculation'
        name = 'orientation_direction_tuning';
    case 'contrast_tuning_calculation'
        name = 'contrast_tuning';
    case 'spatial_frequency_tuning_calculation'
        name = 'spatial_frequency_tuning';
    case 'temporal_frequency_tuning_calculation'
        name = 'temporal_frequency_tuning';
    case 'speed_tuning_calculation'
        name = 'speed_tuning';
    otherwise
        name = '';
end
declared = ~isempty(name) && did2.unittest.helpers.schemaDeclares(className, {name});
end
