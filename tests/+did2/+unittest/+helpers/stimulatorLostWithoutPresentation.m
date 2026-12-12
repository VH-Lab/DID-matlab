function paths = stimulatorLostWithoutPresentation(r, stimulatorId)
%STIMULATORLOSTWITHOUTPRESENTATION The round trip's lost stimulator, where the decisions make it a loss.
%
%   PATHS = did2.unittest.helpers.stimulatorLostWithoutPresentation(R, STIMULATORID)
%   is the lost paths of did2.convert.roundtrip.check's report R whose v1
%   value is STIMULATORID and whose rebuilt value is empty, when the loaded
%   schema declares no `instrument_id` on a calculation; {} otherwise.
%
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11
%   [a response reaches its stimulator through its presentation] (under [no
%   rig edges on calculations]): "the response calculation writes no
%   `instrument_id`; the v1 rebuild takes `stimulator_id` from the
%   `instrument_id` of its input presentation". A fixture response whose
%   presentation the batch does not hold therefore cannot rebuild its v1
%   stimulator_id: a known finding on such a schema. On a schema that keeps
%   the edge the response names its stimulator and nothing is lost.
paths = {};
if did2.convert.declaresEdge('calculation', 'instrument_id') || isempty(r.lost)
    return;
end
for k = 1:numel(r.lost)
    v1 = r.lost(k).v1;
    rebuilt = r.lost(k).rebuilt;
    if (ischar(v1) || isstring(v1)) && strcmp(char(v1), stimulatorId) ...
            && (isempty(rebuilt) || ((ischar(rebuilt) || isstring(rebuilt)) && strlength(string(rebuilt)) == 0))
        paths{end+1} = r.lost(k).path; %#ok<AGROW>
    end
end
end
