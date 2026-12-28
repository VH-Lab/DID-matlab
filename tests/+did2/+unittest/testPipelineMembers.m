function tests = testPipelineMembers
%TESTPIPELINEMEMBERS A pipeline is a `software` entity whose programs are its
%   ordered `member of` members, counted from 0 (did-schema
%   did_v2_go_forward_class_audit.md: [pipeline is a software entity], Jess
%   Haley 2026-11-06; [pipeline order counts from 0] and [pipeline steps use
%   member of], Jess Haley 2026-11-12).
%
%   did2.build.pipelineMembership builds the relations, did2.build.
%   checkPipelineMembers checks a pipeline against its relations and
%   programs, and did2.validate.pipelineMembers counts the rule over a batch.
%   Every document here is built by did2.build and validated against the
%   loaded schema, so the builders accept a `member of` with a software
%   parent (did-schema main 3d1aae9+, the binding row's parent_types, or
%   parent_entity_types once the columns are split, did-schema#685).
%
%   Run with:  results = runtests('did2.unittest.testPipelineMembers');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping pipeline tests');
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ---------------------------------------------------------------- builds

function testKilosortPipelineBuildsAndPasses(testCase)
% The decision's example: Kilosort 0, Phy 1, the NDI importer 2.
[pipe, progs, rels] = kilosortPipeline(testCase);
verifyEqual(testCase, numel(rels), 3);
for k = 1:3
    r = rels{k};
    verifyEqual(testCase, did2.document.blockOf(r, 'directed_relation').order, k - 1);
    verifyEqual(testCase, lower(did2.document.blockOf(r, 'directed_relation').relation.node), 'ro:0002350');
    verifyEqual(testCase, edge(r, 'child_id'), did2.document.idOf(progs{k}));
    verifyEqual(testCase, edge(r, 'parent_id'), did2.document.idOf(pipe));
end
did2.build.checkPipelineMembers(pipe, [progs, rels]);   % no error
rep = did2.validate.pipelineMembers([{pipe}, progs, rels]);
verifyEqual(testCase, rep.docs_inspected, 7);
verifyEqual(testCase, rep.member_of_relations, 3);
verifyEqual(testCase, rep.software_parent_relations, 3);
verifyEqual(testCase, rep.pipelines_inspected, 1);
verifyEqual(testCase, rep.pipelines_checked, 1);
verifyEqual(testCase, rep.violations, 0);
end

function testOneProgramIsAnOrdinarySoftwareEntity(testCase)
% "A one-program statement points at the program directly": a software
% entity no `member of` points at has nothing to check.
prog = entity(testCase, 'software', 'Kilosort', 'Kilosort@2.5');
did2.build.checkPipelineMembers(prog, {prog});
rep = did2.validate.pipelineMembers({prog});
verifyEqual(testCase, rep.docs_inspected, 1);
verifyEqual(testCase, rep.member_of_relations, 0);
verifyEqual(testCase, rep.pipelines_inspected, 0);
verifyEqual(testCase, rep.violations, 0);
end

% --------------------------------------------------------------- refusals

function testOrderFromOneIsRefused(testCase)
% "step 1 = Kilosort" was read as "the first step": positions are 0-based
[pipe, progs] = pipelineAndPrograms(testCase, 3);
rels = manual(testCase, pipe, progs, [1 2 3]);
verifyError(testCase, @() did2.build.checkPipelineMembers(pipe, [progs, rels]), ...
    'did2:build:ruleViolated');
rep = did2.validate.pipelineMembers([{pipe}, progs, rels]);
verifyEqual(testCase, rep.pipelines_checked, 1);
verifyEqual(testCase, rep.violations, 1);
verifyEqual(testCase, rep.violation_examples(1).id, did2.document.idOf(pipe));
end

function testGapIsRefused(testCase)
[pipe, progs] = pipelineAndPrograms(testCase, 3);
rels = manual(testCase, pipe, progs, [0 1 3]);
verifyError(testCase, @() did2.build.checkPipelineMembers(pipe, [progs, rels]), ...
    'did2:build:ruleViolated');
end

function testRepeatedOrderIsRefused(testCase)
[pipe, progs] = pipelineAndPrograms(testCase, 2);
rels = manual(testCase, pipe, progs, [0 0]);
verifyError(testCase, @() did2.build.checkPipelineMembers(pipe, [progs, rels]), ...
    'did2:build:ruleViolated');
end

function testUnorderedMemberIsRefused(testCase)
% -1, the blank `order`, is "unordered"; a pipeline's programs have an order
[pipe, progs] = pipelineAndPrograms(testCase, 2);
rels = manual(testCase, pipe, progs, [0 NaN]);
verifyEqual(testCase, did2.document.blockOf(rels{2}, 'directed_relation').order, -1);
verifyError(testCase, @() did2.build.checkPipelineMembers(pipe, [progs, rels]), ...
    'did2:build:ruleViolated');
rep = did2.validate.pipelineMembers([{pipe}, progs, rels]);
verifyEqual(testCase, rep.violations, 1);
end

function testNonSoftwareMemberIsRefused(testCase)
pipe = entity(testCase, 'software', 'sort pipeline', 'sort pipeline');
worm = entity(testCase, 'organism', 'worm 1', 'worm 1');
rels = did2.build.pipelineMembership(did2.document.idOf(pipe), {did2.document.idOf(worm)}, ...
    'SessionId', testCase.TestData.sid);
verifyError(testCase, @() did2.build.checkPipelineMembers(pipe, [{worm}, rels]), ...
    'did2:build:ruleViolated');
rep = did2.validate.pipelineMembers([{pipe, worm}, rels]);
verifyEqual(testCase, rep.violations, 1);
end

function testMemberNotGivenIsNotChecked(testCase)
% the builder check refuses what it cannot see; the batch census says NOT
% CHECKED rather than pass or fail
[pipe, progs, rels] = kilosortPipeline(testCase);
verifyError(testCase, @() did2.build.checkPipelineMembers(pipe, [progs(1:2), rels]), ...
    'did2:build:ruleViolated');
rep = did2.validate.pipelineMembers([{pipe}, progs(1:2), rels]);
verifyEqual(testCase, rep.pipelines_inspected, 1);
verifyEqual(testCase, rep.pipelines_child_not_in_batch, 1);
verifyEqual(testCase, rep.pipelines_checked, 0);
verifyEqual(testCase, rep.violations, 0);
% the pipeline itself absent: its relations are counted, not checked
rep = did2.validate.pipelineMembers([progs, rels]);
verifyEqual(testCase, rep.member_of_relations, 3);
verifyEqual(testCase, rep.parent_not_in_batch, 3);
verifyEqual(testCase, rep.pipelines_inspected, 0);
end

function testGroupParentIsNotThisRule(testCase)
% a Group's members (T20) may be unordered: the rule is for software parents
% and for method pipelines. UPDATED 2026-12-01 ([multi-step methods are
% pipelines], Jess Haley, did-schema did_v2_go_forward_class_audit.md): a
% Group may now be a method pipeline, so checkPipelineMembers takes a Group;
% one with no method member is an ordinary group and passes (it errored
% badOption before).
grp = entity(testCase, 'Group', '', 'cohort A');
a = entity(testCase, 'organism', '', 'worm a');
b = entity(testCase, 'organism', '', 'worm b');
member = did2.build.term(did2.build.vocabulary('relation', 'member_of'), 'member of');
r1 = did2.build.directedRelation(did2.document.idOf(a), did2.document.idOf(grp), member, 'SessionId', testCase.TestData.sid);
r2 = did2.build.directedRelation(did2.document.idOf(b), did2.document.idOf(grp), member, 'SessionId', testCase.TestData.sid);
rep = did2.validate.pipelineMembers({grp, a, b, r1, r2});
verifyEqual(testCase, rep.member_of_relations, 2);
verifyEqual(testCase, rep.other_parent_relations, 2);
verifyEqual(testCase, rep.method_parent_relations, 0);
verifyEqual(testCase, rep.pipelines_inspected, 0);
verifyEqual(testCase, rep.violations, 0);
did2.build.checkPipelineMembers(grp, {a, b, r1, r2});   % no error: not a method pipeline
verifyError(testCase, @() did2.build.checkPipelineMembers(a, {a, b, r1, r2}), ...
    'did2:build:badOption');
end

function testAMethodPipelineIsOrderedMethods(testCase)
% [multi-step methods are pipelines] (Decided by Jess Haley, 2026-12-01,
% did-schema did_v2_go_forward_class_audit.md): "a method with more than one
% step is a pipeline group entity whose member methods carry their order on
% `member_of`, as a software pipeline does"
[grp, steps, rels] = methodPipeline(testCase, [0 1]);
did2.build.checkPipelineMembers(grp, [steps, rels]);   % no error
rep = did2.validate.pipelineMembers([{grp}, steps, rels]);
verifyEqual(testCase, rep.method_parent_relations, 2);
verifyEqual(testCase, rep.pipelines_checked, 1);
verifyEqual(testCase, rep.violations, 0);
% a gap, a missing order, one step, a member that is not a method
[grp, steps, rels] = methodPipeline(testCase, [0 2]);
verifyError(testCase, @() did2.build.checkPipelineMembers(grp, [steps, rels]), ...
    'did2:build:ruleViolated');
rep = did2.validate.pipelineMembers([{grp}, steps, rels]);
verifyEqual(testCase, rep.violations, 1);
[grp, steps, rels] = methodPipeline(testCase, [0 -1]);
verifyError(testCase, @() did2.build.checkPipelineMembers(grp, [steps, rels]), ...
    'did2:build:ruleViolated');
[grp, steps, rels] = methodPipeline(testCase, 0);
verifyError(testCase, @() did2.build.checkPipelineMembers(grp, [steps, rels]), ...
    'did2:build:ruleViolated');
[grp, steps, rels] = methodPipeline(testCase, [0 1]);
worm = entity(testCase, 'organism', '', 'worm');
member = did2.build.term(did2.build.vocabulary('relation', 'member_of'), 'member of');
rels{end+1} = did2.build.directedRelation(did2.document.idOf(worm), did2.document.idOf(grp), member, ...
    'Order', 2, 'SessionId', testCase.TestData.sid);
verifyError(testCase, @() did2.build.checkPipelineMembers(grp, [steps, {worm}, rels]), ...
    'did2:build:ruleViolated');
end

function testAMethodIdMayNameAMethodPipeline(testCase)
% [multi-step methods are pipelines]: "an interaction's `method_id` may name
% the pipeline"; the shared settings checked against an inline block are
% every step's (did2.build.checkMethodSharedAndOwn)
[grp, steps, rels] = methodPipeline(testCase, [0 1]);
sid = testCase.TestData.sid;
mine = did2.build.list(did2.build.parameter( ...
    did2.convert.registeredTerm('EMPTY:0000395', 'passband ripple'), 'Count', 1));
st = struct('id', 'obs_1', ...
    'depends_on', struct('name', 'method_id', 'value', did2.document.idOf(grp)), ...
    'method', struct('parameters', mine));
did2.build.checkMethodSharedAndOwn(st, grp, [steps, rels]);   % no error
again = did2.build.list(did2.build.parameter(stepTerm(1), 'Count', 2));
st.method.parameters = again;
verifyError(testCase, @() did2.build.checkMethodSharedAndOwn(st, grp, [steps, rels]), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.checkMethodSharedAndOwn(st, grp, {}), ...
    'did2:build:badOption');
verifyNotEmpty(testCase, sid);
end

function testPipelineMembershipRefusesBadPrograms(testCase)
sid = testCase.TestData.sid;
p = did.ido.unique_id(); x = did.ido.unique_id();
verifyError(testCase, @() did2.build.pipelineMembership(p, {}, 'SessionId', sid), ...
    'did2:build:badOption');
verifyError(testCase, @() did2.build.pipelineMembership(p, {x, x}, 'SessionId', sid), ...
    'did2:build:badOption');
verifyError(testCase, @() did2.build.pipelineMembership(p, {x, p}, 'SessionId', sid), ...
    'did2:build:badOption');
end

% ---------------------------------------------------------------- helpers

function t = stepTerm(k)
% registered terms, so the armed term check accepts the steps
terms = {{'EMPTY:0000394', 'filter order'}, {'NCIT:C54669', 'Overlap'}};
t = did2.convert.registeredTerm(terms{k}{1}, terms{k}{2});
end

function [grp, steps, rels] = methodPipeline(testCase, orders)
sid = testCase.TestData.sid;
grp = entity(testCase, 'Group', 'a two-step method', 'a two-step method');
member = did2.build.term(did2.build.vocabulary('relation', 'member_of'), 'member of');
steps = cell(1, numel(orders));
rels = cell(1, numel(orders));
for k = 1:numel(orders)
    p = did2.build.list(did2.build.parameter(stepTerm(k), 'Count', k));
    steps{k} = did2.build.method([], p, 'SessionId', sid, 'Validate', false);
    if orders(k) >= 0
        rels{k} = did2.build.directedRelation(did2.document.idOf(steps{k}), did2.document.idOf(grp), member, ...
            'Order', orders(k), 'SessionId', sid);
    else
        rels{k} = did2.build.directedRelation(did2.document.idOf(steps{k}), did2.document.idOf(grp), member, ...
            'SessionId', sid);
    end
end
end

function [pipe, progs, rels] = kilosortPipeline(testCase)
pipe = entity(testCase, 'software', 'Kilosort to Phy to NDI', '');
progs = {entity(testCase, 'software', 'Kilosort', 'Kilosort@2.5'), ...
         entity(testCase, 'software', 'Phy', 'Phy'), ...
         entity(testCase, 'software', 'ndi.fun.probe.import.kilosort', 'ndi.fun.probe.import.kilosort')};
rels = did2.build.pipelineMembership(did2.document.idOf(pipe), ...
    cellfun(@(e) did2.document.idOf(e), progs, 'UniformOutput', false), ...
    'SessionId', testCase.TestData.sid);
end

function [pipe, progs] = pipelineAndPrograms(testCase, n)
pipe = entity(testCase, 'software', 'a pipeline', '');
progs = cell(1, n);
for k = 1:n
    progs{k} = entity(testCase, 'software', sprintf('program %d', k), '');
end
end

function rels = manual(testCase, pipe, progs, orders)
% relations built one by one, so a wrong order can be written; NaN = unordered
member = did2.build.term(did2.build.vocabulary('relation', 'member_of'), 'member of');
rels = cell(1, numel(progs));
for k = 1:numel(progs)
    if isnan(orders(k))
        rels{k} = did2.build.directedRelation(did2.document.idOf(progs{k}), did2.document.idOf(pipe), member, ...
            'SessionId', testCase.TestData.sid);
    else
        rels{k} = did2.build.directedRelation(did2.document.idOf(progs{k}), did2.document.idOf(pipe), member, ...
            'Order', orders(k), 'SessionId', testCase.TestData.sid);
    end
end
end

function e = entity(testCase, type, name, localId)
node = did2.build.vocabulary('entity_type', type);
f = struct('type', did2.build.term(node, type));
if ~isempty(name); f.name = name; end
if isempty(localId); localId = name; end
f.local_identifier = localId;
e = did2.build.document('entity', f, 'SessionId', testCase.TestData.sid);
end

function v = edge(doc, name)
names = {doc.depends_on.name};
v = doc.depends_on(strcmp(names, name)).document_id;
end
