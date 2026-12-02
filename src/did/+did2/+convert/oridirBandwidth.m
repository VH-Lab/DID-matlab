function bw = oridirBandwidth(halfLow, halfHigh)
%ORIDIRBANDWIDTH The oridir octave bandwidth computed from the half points.
%
%   BW = did2.convert.oridirBandwidth(HALFLOW, HALFHIGH) is what
%   NDIcalc-vis-matlab's oridir calculator writes in v1
%   `orientation_direction_tuning.vector.bandwidth` for the half-height
%   points it writes beside it (+vis/+oridir/+index/compute_bandwidth.m at
%   the locked 8d954137): Inf when either point is NaN (not found), else
%   log2(HALFHIGH / HALFLOW), on the points as stored (reported modulo 360).
%
%   [bandwidth accepted, not stored] (Decided by Jess Haley, 2026-12-01,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#435): the bandwidth is accepted from v1
%   and not stored in v2, because it is computed from the stored half
%   points. The migrator (+migrators_j/private/jTuningCurve.m) accepts a v1
%   bandwidth only when it equals this exactly, and the round trip
%   (+roundtrip/private/tuningInverse.m) rebuilds it with this.
%
%   See also did2.convert.migrators_j.orientation_direction_tuning.

lo = double(halfLow);
hi = double(halfHigh);
if ~(isscalar(lo) && isscalar(hi))
    bw = [];
    return;
end
if isnan(lo) || isnan(hi)
    bw = Inf;
else
    bw = log2(hi / lo);
end
end
