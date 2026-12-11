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
%   The group is named by PREBODY's base.name, or, when that is empty, by a
%   readable form of its v1 class ([an unnamed pipeline is named from its v1
%   class], Jess Haley, 2026-12-02: "vmspike filtering"). UNPLACED is
%   therefore always empty today; a caller that passes BODIES {} gets only
%   that check, before building (or deferring) anything.
%
%   [multi-step methods are pipelines] (Decided by Jess Haley, 2026-12-01,
%   did-schema did_v2_go_forward_class_audit.md). [the pipeline carries the
%   v1 id] (Decided by Jess Haley, 2026-12-02): the pipeline group keeps the
%   v1 id, so the v1 documents that name the settings (spikewaves and
%   spike_clusters by extraction_parameters_id, which become `method_id`;
%   spike_extraction_parameters_modification's lineage) name the pipeline;
%   the settings method and the other steps are minted. A one-step method
%   keeps the v1 id itself. The settings method keeps v1's name in
%   `method.name` (NDI's spikeextractor looks the settings up by name).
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
    % [an unnamed pipeline is named from its v1 class] (Decided by Jess
    % Haley, 2026-12-02): a readable form of the v1 class name
    name = classLabel(preBody);
end
if isempty(bodies) || ~isstruct(bodies{1}) || isempty(did2.document.blockOf(bodies{1}, 'method'))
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
v1Id = char(did2.document.idOf(main));
settingsId = did2.convert.mintId('pipeline settings method');
main = did2.document.setIdOf(main, settingsId);
% Where membership is stated (did2.schema.cache/sessionIsStated; [session
% membership is stated, not stored], Jess Haley, 2026-11-30) the settings
% method stores no session, and the builder noted its session under the v1
% id the group now keeps; note it under the method's new id too, as the
% builder does for every document it writes during a migration
% (did2.convert.sessionLedger), so the batch passes and the round trip read it
if statedSchema() && did2.convert.migrationReport('inProgress')
    did2.convert.sessionLedger('record', settingsId, jSid(preBody));
end
bodies{1} = main;
steps = [pre, {main}, post];
bodies = [bodies, pre, post, jMethodPipeline(preBody, steps, name, v1Id)];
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
% a step with no settings has no parameter list
l = [];
if ~isempty(p)
    l = did2.build.list(p{:});
end
end

function n = classLabel(preBody)
%CLASSLABEL A readable form of the v1 class name: snake_case words, without
%   'parameters' ([an unnamed pipeline is named from its v1 class]).
cn = '';
if isfield(preBody, 'document_class') && isfield(preBody.document_class, 'class_name')
    cn = char(preBody.document_class.class_name);
end
switch cn
    case 'vmspikefilteringparameters'
        n = 'vmspike filtering';   % the decision's own example
    otherwise
        w = strsplit(cn, '_');
        w = w(~strcmp(w, 'parameters') & ~cellfun(@isempty, w));
        n = strjoin(w, ' ');
end
end

function tf = statedSchema()
% the schema the migration writes (did2.schema.migrationCache, else the
% shared one) states membership
tf = false;
try
    c = did2.schema.migrationCache();
    if isempty(c)
        c = did2.schema.cache.shared();
    end
    tf = c.sessionIsStated();
catch
end
end
