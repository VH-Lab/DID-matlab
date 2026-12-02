function [bw, accepted] = oridirBandwidth(halfLow, halfHigh, v1Bandwidth)
%ORIDIRBANDWIDTH The oridir octave bandwidth computed from the half points.
%
%   BW = did2.convert.oridirBandwidth(HALFLOW, HALFHIGH) is what
%   NDIcalc-vis-matlab's oridir calculator writes in v1
%   `orientation_direction_tuning.vector.bandwidth` for the half-height
%   points it writes beside it (+vis/+oridir/+index/compute_bandwidth.m at
%   the locked 8d954137): Inf when either point is NaN (not found), else
%   log2(HALFHIGH / HALFLOW), on the points as stored (reported modulo 360).
%   BW is [] when either point is not a scalar.
%
%   [BW, ACCEPTED] = did2.convert.oridirBandwidth(HALFLOW, HALFHIGH,
%   V1BANDWIDTH) also says whether a v1 `vector.bandwidth` is accepted as
%   that computation: V1BANDWIDTH is a numeric scalar and
%     - when BW and V1BANDWIDTH are both finite, abs(V1BANDWIDTH - BW) <=
%       1e-12 * abs(BW) (a relative tolerance of 1e-12, so a value that
%       differs from this computation in the last bits of its floating-point
%       representation is accepted);
%     - otherwise (Inf or NaN on either side) they are exactly equal
%       (isequaln): Inf is accepted only for Inf, NaN only for NaN.
%
%   [bandwidth accepted, not stored] (Decided by Jess Haley, 2026-12-01,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#435): the bandwidth is accepted from v1
%   and not stored in v2, because it is computed from the stored half
%   points. The migrator (+migrators_j/private/jTuningCurve.m) accepts a v1
%   bandwidth only when this says ACCEPTED, and the round trip
%   (+roundtrip/private/tuningInverse.m) restates it with this.
%   AMENDED 2026-12-02 by [bandwidth accepted within 1e-12] (Decided by Jess
%   Haley, 2026-12-02, the same document): ACCEPTED was an exact match
%   (isequaln); it is now the relative tolerance above for finite values,
%   and still exact for Inf and NaN.
%
%   See also did2.convert.migrators_j.orientation_direction_tuning.

RELTOL = 1e-12;
accepted = false;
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
if nargin < 3 || ~(isnumeric(v1Bandwidth) && isscalar(v1Bandwidth))
    return;
end
v = double(v1Bandwidth);
if isfinite(v) && isfinite(bw)
    accepted = abs(v - bw) <= RELTOL * abs(bw);
else
    accepted = isequaln(v, bw);
end
end
