function value = tuningStatsAsOld(value)
%TUNINGSTATSASOLD A tuning_curve value read with its statistics under the old names.
%
%   VALUE = tuningStatsAsOld(VALUE): slotsAsOld(..., 'tuning_curve') on the
%   value, its `control` and the control's `pooled`, so the inverses read
%   standard_deviation / standard_error as stddev / stderr ([abbreviations
%   spelled out], Decided by Jess Haley, 2026-12-28, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md). The fit entries' goodness
%   is read by the fit inverses (slotsAsOld(..., 'goodness')).
value = slotsAsOld(value, 'tuning_curve');
if isstruct(value) && isscalar(value) && isfield(value, 'control') ...
        && isstruct(value.control) && isscalar(value.control)
    ctl = slotsAsOld(value.control, 'tuning_curve');
    if isfield(ctl, 'pooled')
        ctl.pooled = slotsAsOld(ctl.pooled, 'tuning_curve');
    end
    value.control = ctl;
end
end
