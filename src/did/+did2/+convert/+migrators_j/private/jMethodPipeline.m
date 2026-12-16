function bodies = jMethodPipeline(preBody, steps, name, groupId)
%JMETHODPIPELINE A multi-step method: the pipeline group and its ordered members.
%
%   BODIES = jMethodPipeline(PREBODY, STEPS, NAME) returns the `entity` of
%   type Group that is the pipeline, named NAME, followed by one `member of`
%   (RO:0002350) directed_relation per step, STEPS{k} `member of` the
%   pipeline with `order` k-1 (the shape did2.build.pipelineMembership
%   builds, with PREBODY's session and timestamp). STEPS is a
%   cell of built `method` documents in the order they run (at least two).
%   The ids are minted (did2.convert.mintId, in PREBODY's context), except
%   the group's when GROUPID is given: the v1 id ([the pipeline carries the
%   v1 id], Jess Haley, 2026-12-02).
%
%   [multi-step methods are pipelines] (Decided by Jess Haley, 2026-12-01,
%   did-schema did_v2_go_forward_class_audit.md): "a method with more than
%   one step is a pipeline group entity whose member methods carry their
%   order on `member_of`, as a software pipeline does; an interaction's
%   `method_id` may name the pipeline". The order counts from 0 and the
%   relation is the existing `member of`, as for a software pipeline
%   ([pipeline order counts from 0], [pipeline steps use member of], Jess
%   Haley, 2026-11-12). did2.build.checkPipelineMembers checks the set.
%
%   The group's `name` is NAME, the v1 document's own name (a Group requires
%   a name, did-schema entity_type_bindings); the caller carries a document
%   that states none (carry-186) rather than invent one.
%
%   See also did2.build.pipelineMembership, did2.build.checkPipelineMembers.

arguments
    preBody (1,1) struct
    steps cell
    name char
    groupId char = ''
end
if numel(steps) < 2
    error('did2:convert:badPipeline', 'jMethodPipeline: a pipeline has at least two steps.');
end
idOpt = {};
if ~isempty(groupId)
    % [the pipeline carries the v1 id] (Jess Haley, 2026-12-02)
    idOpt = {'Id', groupId};
end
group = jEntity(preBody, 'Group', struct('name', name), idOpt{:});
relation = did2.build.term(did2.build.vocabulary('relation', 'member_of'), 'member of');
bodies = {group};
for k = 1:numel(steps)
    o = jOpts(preBody, 'Order', k - 1);
    % [relation endpoints checked on build]: both ends are at hand
    bodies{end+1} = did2.build.directedRelation(char(did2.document.idOf(steps{k})), ...
        char(did2.document.idOf(group)), relation, o{:}, ...
        'Endpoints', {steps{k}, group}); %#ok<AGROW>
end
end
