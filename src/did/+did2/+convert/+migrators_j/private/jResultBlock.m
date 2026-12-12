function name = jResultBlock(leafClass)
%JRESULTBLOCK The block a named tuning calculator's own results go in, when
%   the schema in use declares it.
%
%   NAME = jResultBlock(LEAFCLASS). [one real class per calculator] (Decided
%   by Jess Haley, 2026-12-11, did-schema docs/plans/
%   did_v2_go_forward_class_audit.md; Waltham-Data-Science/did-schema#535):
%   each named tuning calculator's class declares that calculator's own
%   results (its `significance`, its fits `model_fit` with their `metrics`,
%   and, where it has them, `circular_statistics` and `interpolated_values`)
%   in one field named for the calculator, as v1 named the block
%   (orientation_direction_tuning, contrast_tuning, spatial_frequency_tuning,
%   temporal_frequency_tuning, speed_tuning); `tuning_curve` keeps only the
%   curve. NAME is that field when the schema in use declares it on
%   LEAFCLASS, '' otherwise: a schema that does not (did-schema `main`)
%   keeps the results in the `tuning_curve` value, as before (siblings
%   first, CLAUDE.md section 3).
%
%   See also jFitPath.

arguments
    leafClass (1,:) char
end
name = '';
switch leafClass
    case 'orientation_direction_tuning_calculation'
        b = 'orientation_direction_tuning';
    case 'contrast_tuning_calculation'
        b = 'contrast_tuning';
    case 'spatial_frequency_tuning_calculation'
        b = 'spatial_frequency_tuning';
    case 'temporal_frequency_tuning_calculation'
        b = 'temporal_frequency_tuning';
    case 'speed_tuning_calculation'
        b = 'speed_tuning';
    otherwise
        return;
end
if jSchemaHasPath(leafClass, {b})
    name = b;
end
end
