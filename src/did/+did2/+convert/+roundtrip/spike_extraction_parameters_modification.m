function [v1, spec] = spike_extraction_parameters_modification(bodies, ctx)
%SPIKE_EXTRACTION_PARAMETERS_MODIFICATION Rebuild a v1
%   `spike_extraction_parameters_modification` from what the migration made of
%   it.
%
%   [V1, SPEC] = did2.convert.roundtrip.spike_extraction_parameters_modification(BODIES).
%   V1 is the document in NDI's v1 shape (apps/spikeextractor/
%   spike_extraction_parameters_modification.json + app.json + base.json at
%   the locked NDI-matlab `main`, 3cb19a8, as ndi.app.spikeextractor
%   struct2doc writes it: the settings, the epoch string in `epochid.epochid`,
%   edges extraction_parameters_id and element_id). BODIES holds the `method`
%   (id preserved) and its software entity. The fields are rebuilt as for
%   did2.convert.roundtrip.spike_extraction_parameters, and:
%
%     depends_on extraction_parameters_id   the method's parent_id
%     depends_on element_id                 the method's entity_id
%     epochid.epochid                       the parameter "epochid" (pass 1
%                                           has no epoch document to name)
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.spike_extraction_parameters_modification.

arguments
    bodies cell
    ctx = []
end

CLASS = 'spike_extraction_parameters_modification';
[v1, entries, spec, steps] = methodDocParts(bodies, CLASS, ...
    struct('parent_id', 'extraction_parameters_id', 'entity_id', 'element_id'), ctx);
if isempty(fieldnames(v1))
    return;
end
[blk, v1, bad] = spikeExtractionBlock(entries, v1);
spec.unplaced = [spec.unplaced, bad];
% the filter step of the pipeline ([spike extractor filter is a method],
% [multi-step methods are pipelines], Jess Haley, 2026-12-01)
[f, eq, bad] = spikeFilterFields(steps, CLASS);
spec.unplaced = [spec.unplaced, bad];
spec.equivalents = [spec.equivalents, eq];
for fn = fieldnames(f)'
    if isfield(blk, fn{1})
        spec.unplaced{end+1} = sprintf('the parameters restate %s', fn{1});
    else
        blk.(fn{1}) = f.(fn{1});
    end
end
v1.(CLASS) = blk;
end
