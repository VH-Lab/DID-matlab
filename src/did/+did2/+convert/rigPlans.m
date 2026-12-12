function plans = rigPlans(batchResult)
%RIGPLANS Every rig plan of a migrated batch (did2.convert.rigPlan, one per v1 daqsystem).
%
%   PLANS = did2.convert.rigPlans() is did2.convert.rigPlan of every v1
%   `daqsystem` did2.convert.rigFileKinds holds now, in batch order, when the
%   loaded schema states rigs (did2.convert.rigsAreStated); an empty struct
%   array otherwise. did2.convert.v1_to_v2 takes it once per call, after it
%   loads the batch's indexes, and hands it on as its result.rig_plans.
%
%   PLANS = did2.convert.rigPlans(BATCHRESULT) is BATCHRESULT.rig_plans: what a batch
%   pass reads, since a later v1_to_v2 call (a pass's own sub-batch) reloads
%   did2.convert.rigFileKinds with that sub-batch only. A BATCHRESULT with no such
%   field (one made before this field existed) reads the index as it is now.
%
%   A batch pass reads the plans for what the retired `acquisition_configuration`
%   gave it (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-10 [DAQ setup is statements about the rig]): a rig's device and
%   name by session, and which v1 navigator, reader and metadata readers it
%   had; the device id is the v1 daqsystem's ([rig v1 ids go to their
%   assertions]).
%
%   See also did2.convert.rigPlan, did2.convert.rigsAreStated.

if nargin >= 1 && isstruct(batchResult) && isfield(batchResult, 'rig_plans')
    plans = batchResult.rig_plans;
    return;
end
plans = [];
if ~did2.convert.rigsAreStated()
    plans = emptyPlans();
    return;
end
S = did2.convert.rigFileKinds('systems');
for k = 1:numel(S)
    p = did2.convert.rigPlan(S(k).id);
    if isempty(plans)
        plans = p;
    else
        plans(end+1) = p; %#ok<AGROW>
    end
end
if isempty(plans)
    plans = emptyPlans();
end
end

function p = emptyPlans()
p = struct('device_id', {}, 'name', {}, 'session_id', {}, 'navigator_id', {}, ...
    'reader_id', {}, 'metadata_reader_ids', {}, 'system_class', {}, 'found', {}, 'kinds', {}, ...
    'unplaced', {}, 'released', {});
end
