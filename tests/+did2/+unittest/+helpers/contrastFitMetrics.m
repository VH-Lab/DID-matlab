function [m, hm] = contrastFitMetrics(fit)
%CONTRASTFITMETRICS A contrast sensitivity fit's metrics, in either place.
%
%   [M, HM] = did2.unittest.helpers.contrastFitMetrics(FIT)
%
%   [the shared fit entry] (Decided by Jess Haley, 2026-12-29, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#741 D4):
%   contrast sensitivity's fit metrics (sensitivity, relative_max_gain, the
%   half-maximum point, saturation_index) are written under
%   `model_fit.metrics` once the loaded schema declares them there, and flat
%   on the fit entry until then (+migrators_j/private/jContrastSensitivityValue.m).
%   M is the place the loaded schema declares: FIT.metrics when it declares
%   `value.model_fit.metrics.sensitivity` (an absent `metrics` is an empty
%   struct, so a test asking for a metric fails), else FIT itself. HM is the
%   half-maximum point's name there, as the schema spells it
%   ([one spelling for the half-maximum point]). It does not guess from the
%   document: a fit in the place the schema does not declare reads as
%   holding no metrics.
cls = 'contrast_sensitivity_calculation';
if did2.unittest.helpers.schemaDeclares(cls, {'value', 'model_fit', 'metrics', 'sensitivity'})
    m = struct();
    if isfield(fit, 'metrics') && isstruct(fit.metrics)
        m = fit.metrics;
    end
    path = {'value', 'model_fit', 'metrics', 'half_maximum_below'};
else
    m = fit;
    path = {'value', 'model_fit', 'half_maximum_below'};
end
hm = 'c50';
if did2.unittest.helpers.schemaDeclares(cls, path)
    hm = 'half_maximum_below';
end
end
