function [bodies, unplaced] = jMethodSteps(preBody, bodies, before, after)
%JMETHODSTEPS Make a settings document's method one step of a pipeline.
%
%   [BODIES, UNPLACED] = jMethodSteps(PREBODY, BODIES, BEFORE, AFTER) takes
%   BODIES, what jMethodParameters built for PREBODY (its `method`, which
%   keeps the v1 id, first), and BEFORE / AFTER, the other steps of the run
%   in order (cells of structs {term, parameters}, as jSpikeFilterStep
%   returns them). With no other step BODIES is returned as it is: a
%   one-step method is a method. Otherwise each other step is a `method`
%   with the same scope and software edges as the settings method
%   (software_id, entity_id, epoch_id; the lineage edge parent_id stays on
%   the settings method), and the run is a pipeline (jMethodPipeline): the
%   group, named by PREBODY's base.name, and the ordered `member of`
%   relations, BEFORE, then the settings method, then AFTER.
%
%   UNPLACED is non-empty when the pipeline cannot be built without
%   inventing a value: PREBODY states no base.name, which the group needs
%   (carry-186). The caller then carries the document whole as v1. Called
%   with BODIES {} it only makes that check, so a caller can carry the
%   untouched source before building (or deferring) anything.
%
%   [multi-step methods are pipelines] (Decided by Jess Haley, 2026-12-01,
%   did-schema did_v2_go_forward_class_audit.md). The settings method keeps
%   the v1 id, which v1 documents point at (spikewaves, spike_clusters and
%   spike_extraction_parameters_modification name the extraction settings
%   by it; NDI's spikeextractor looks the settings up by name), so those
%   edges still resolve; the other steps and the group are minted.
%
%   See also jMethodPipeline, jSpikeFilterStep.

unplaced = {};
if isempty(before) && isempty(after)
    return;
end
name = '';
if isfield(preBody, 'base') && isstruct(preBody.base) && isfield(preBody.base, 'name')
    name = strtrim(jGetChar(preBody.base, 'name'));
end
if isempty(name)
    unplaced{end+1} = ['[carry-186] base.name (empty: the pipeline group of a ' ...
        'multi-step method needs a name, which is not invented)'];
    return;
end
if isempty(bodies) || ~isstruct(bodies{1}) || ~isfield(bodies{1}, 'method')
    return;   % a carry (or the check before the build, BODIES {}): nothing to add
end
main = bodies{1};
edges = struct('software_id', '', 'entity_id', '', 'epoch_id', '');
for f = fieldnames(edges)'
    edges.(f{1}) = depValue(main, f{1});
end
make = @(st) did2.build.method(st.term, paramList(st.parameters), ...
    'SoftwareId', edges.software_id, 'EntityId', edges.entity_id, ...
    'EpochId', edges.epoch_id, 'SessionId', jSid(preBody), ...
    'CreationTimestamp', jStamp(preBody), 'Validate', false);
pre = cellfun(make, reshape(before, 1, []), 'UniformOutput', false);
post = cellfun(make, reshape(after, 1, []), 'UniformOutput', false);
steps = [pre, {main}, post];
bodies = [bodies, pre, post, jMethodPipeline(preBody, steps, name)];
end

function v = depValue(b, name)
v = '';
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
d = b.depends_on;
if iscell(d); d = [d{:}]; end
for k = 1:numel(d)
    if ~strcmp(char(d(k).name), name); continue; end
    for key = {'value', 'document_id', 'id'}
        if isfield(d(k), key{1}) && ~isempty(d(k).(key{1}))
            v = char(d(k).(key{1}));
            return;
        end
    end
end
end

function l = paramList(p)
% a step with no settings (the 60 Hz band-stop) has no parameter list
l = [];
if ~isempty(p)
    l = did2.build.list(p{:});
end
end
