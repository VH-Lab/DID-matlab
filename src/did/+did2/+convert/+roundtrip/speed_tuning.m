function [v1, spec] = speed_tuning(bodies)
%SPEED_TUNING Rebuild a v1 `speed_tuning` from what the migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.speed_tuning(BODIES). V1 is the
%   document in its v1 shape (NDIcalc-vis-matlab 00e3e0f,
%   vision/speed_tuning.json over NDI's base.json, as ndi.calc.vis.speed_tuning
%   calculate_speed_indexes writes it: the result block, then element_id and
%   stimulus_tuningcurve_id; no `app` block). BODIES holds the
%   `speed_tuning_calculation` (id preserved), the session anchor and the
%   software entity jCalculation mints for ndi.calc.vis.speed:
%
%     identity                     calcParts (no `app`: the minted software
%                                  entity writes none)
%     depends_on                   element_id (entity_id),
%                                  stimulus_tuningcurve_id (input_id)
%     speed_tuning                 speedBlock
%
%   as for speedtuning_calc (did2.convert.roundtrip.speedtuning_calc), whose
%   result block is this class. Its three fit blocks are rebuilt from the
%   model_fit entries' constraints (speedBlock; [Priebe fits are one
%   function], Jess Haley, 2026-10-27).
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.speed_tuning.

arguments
    bodies cell
end

[v1, leaf, ins, spec] = calcParts(bodies, 'speed_tuning_calculation', 'speed_tuning', ...
    'ndi.calc.vis.speed', 'Tuning', true);
if isempty(leaf)
    return;
end
[blk, bad] = speedBlock(leaf);
spec.unplaced = [spec.unplaced, bad];
% [a tuning curve from mean+F1 names its calculation] (Decided by Jess Haley,
% 2026-12-02, did-schema did_v2_go_forward_class_audit.md): the last input,
% when it is the mean+F1 response, is the source the curve names, not a v1
% edge; it restates properties.response_type 'mean+F1'
[ins, meanPlusF1, bad] = meanPlusF1Input(ins, leaf);
spec.unplaced = [spec.unplaced, bad];
if ~isempty(meanPlusF1)
    blk.properties.response_type = meanPlusF1;
end
% [spelling is notation] (Jess Haley, 2026-10-26): a recognised response_units
% spelling comes back as its registered term's name (sameTermSpelling)
spec.same(end+1) = struct('path', 'speed_tuning.properties.response_units', ...
    'fn', @sameTermSpelling, 'why', ['equivalent spellings of one registered ' ...
    'term are the same thing ([spelling is notation], Jess Haley, 2026-10-26)']);
% calcParts put the method parameters (none for this class) in the block of the
% class's own name, which is also the result block: keep both
own = v1.speed_tuning;
fns = fieldnames(blk);
for k = 1:numel(fns)
    own.(fns{k}) = blk.(fns{k});
end
v1.speed_tuning = own;
entity = edgeIds(leaf, 'entity_id');
names = {'element_id'};
values = {''};
if isscalar(entity)
    values = entity;
else
    spec.unplaced{end+1} = sprintf('%d entity_id edges', numel(entity));
end
% [input names rebuild from the input class] (Jess Haley, 2026-10-27)
rebuiltNames = did2.convert.inputEdgeNames(ins, {'stimulus_tuningcurve_id'});
for k = 1:numel(ins)
    if isempty(rebuiltNames{k})
        spec.unplaced{end+1} = sprintf('input_id %s has no v1 edge name', ins{k});
        continue;
    end
    names{end+1} = rebuiltNames{k}; %#ok<AGROW>
    values{end+1} = ins{k}; %#ok<AGROW>
end
v1.depends_on = struct('name', names, 'value', values);
end
