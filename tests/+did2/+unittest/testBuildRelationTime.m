function tests = testBuildRelationTime
%TESTBUILDRELATIONTIME A directed relation carries one time: shared or inline.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%     Decided by Jess Haley, 2026-12-27 [a relation carries its own time]: "a
%       `directed_relation` can carry an inline time as an interaction does
%       ... a relation still has one time".
%     Decided by Jess Haley, 2026-12-27 [the epoch of a relation is its
%       time's frame]: "an epoch scope is a time framed by the epoch;
%       `directed_relation.epoch_id` retires".
%     Decided by Jess Haley, 2026-12-02 [a directed relation has one time].
%   did-schema#677 (merge 095a4241) declares `directed_relation`'s optional
%   inline `time_reference`, identical to `interaction`'s, with its
%   `frame_id`, `origin_id` and `clock_owner_id` edges. VH-Lab/DID-matlab#740
%   is the builder's half: did2.build.directedRelation takes the inline time
%   ('TimeReference', 'FrameIds', 'OriginId', 'ClockOwnerId', or 'Fields' /
%   'Edges' as a statement's inline time), refuses two shared times and an
%   inline time beside a shared one, and warns on the deprecated 'EpochId'
%   (refused once did-schema retires `epoch_id`, did-schema#652 step 4).
%
%   Built and validated against the loaded schema (did-schema `main`): no
%   test here is filtered on what the schema declares. A schema without the
%   relation's inline time fails these tests, which is right: did-schema
%   `main` declares it.
%
%   Run with:  results = runtests('did2.unittest.testBuildRelationTime');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build relation-time tests');
% made-up ids, registered terms; the term registry check is not what is
% tested here (as testBuildTimeCells)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== an inline time framed by an epoch =====================

function testARelationCarriesAnInlineTimeFramedByAnEpoch(testCase)
% a cell member_of an ensemble while the epoch EP was recorded: the epoch
% is the frame of the relation's own time (no `epoch_id`), 1.5 s to 3 s on
% the clock of the device DEV
sid = testCase.TestData.sid;
child = did.ido.unique_id(); parent = did.ido.unique_id();
ep = did.ido.unique_id(); dev = did.ido.unique_id();
time = inlineTime(1.5, 3);
rel = did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReference', time, 'FrameIds', {ep}, 'ClockOwnerId', dev, 'SessionId', sid);
b = did2.document.blockOf(rel, 'directed_relation');
verifyTrue(testCase, isfield(b, 'time_reference'), 'the relation carries its own time');
verifyEqual(testCase, b.time_reference.value.start.seconds, 1.5);
verifyEqual(testCase, b.time_reference.value.end.seconds, 3);
verifyEqual(testCase, edgeIds(rel, 'frame_id'), {ep}, 'the epoch is the time''s frame');
verifyEqual(testCase, edgeIds(rel, 'clock_owner_id'), {dev});
verifyEmpty(testCase, edgeIds(rel, 'time_reference_id'), 'one time: no shared time beside it');
verifyEmpty(testCase, edgeIds(rel, 'epoch_id'), 'the epoch is not written as `epoch_id`');
verifyEqual(testCase, edgeIds(rel, 'child_id'), {child});
verifyEqual(testCase, edgeIds(rel, 'parent_id'), {parent});
end

function testTheInlineTimeTakesAStatementsInputs(testCase)
% the same time given as a statement's inline time is given ('Fields' and
% 'Edges', did2.build.timeValue's own doc example) builds the same relation
sid = testCase.TestData.sid;
child = did.ido.unique_id(); parent = did.ido.unique_id(); ep = did.ido.unique_id();
id = did.ido.unique_id();
time = inlineTime(0, 2);
a = did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReference', time, 'FrameIds', ep, 'SessionId', sid, 'Id', id, ...
    'CreationTimestamp', '2026-12-28T00:00:00.000Z');
b = did2.build.directedRelation(child, parent, memberOf(), ...
    'Fields', struct('time_reference', time), 'Edges', {'frame_id', ep}, ...
    'SessionId', sid, 'Id', id, 'CreationTimestamp', '2026-12-28T00:00:00.000Z');
verifyEqual(testCase, fieldsOf(b), fieldsOf(a), ...
    'the named options and the statement-style Fields/Edges write the same fields');
verifyEqual(testCase, edgeKeys(b), edgeKeys(a), 'and the same edges');
verifyEqual(testCase, edgeIds(a, 'frame_id'), {ep}, 'a char frame id is one frame');
% given both ways, it is an error, never a silent overwrite (private/forward)
verifyError(testCase, @() did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReference', time, 'Fields', struct('time_reference', time), 'SessionId', sid), ...
    'did2:build:ambiguousField');
verifyError(testCase, @() did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReference', time, 'FrameIds', {ep}, 'Edges', {'frame_id', ep}, 'SessionId', sid), ...
    'did2:build:repeatedEdge');
end

function testTheRelationsTimeSlotsAreAnInteractions(testCase)
% did-schema#677: the relation's inline time is declared as the
% interaction's is, so did2.build.timeSlots and timeValue read the same
% slots for 'directed_relation' as for 'interaction'
for kind = {'seconds', 'datetime'}
    for e = {'start', 'end'}
        r = did2.build.timeSlots(kind{1}, 'For', 'directed_relation', 'End', e{1});
        i = did2.build.timeSlots(kind{1}, 'For', 'interaction', 'End', e{1});
        verifyNotEmpty(testCase, r, sprintf('the loaded schema declares the relation''s %s cell', e{1}));
        verifyEqual(testCase, sort(r), sort(i), sprintf('%s %s', kind{1}, e{1}));
    end
end
verifyEqual(testCase, did2.build.timeValue('StartSeconds', 4, 'For', 'directed_relation'), ...
    did2.build.timeValue('StartSeconds', 4, 'For', 'interaction'));
end

% ===================== one time ==============================================

function testTwoSharedTimesAreRefused(testCase)
% [a directed relation has one time]: a list of at most one is accepted
sid = testCase.TestData.sid;
child = did.ido.unique_id(); parent = did.ido.unique_id();
t1 = did.ido.unique_id(); t2 = did.ido.unique_id();
verifyError(testCase, @() did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReferenceIds', {t1, t2}, 'SessionId', sid), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReferenceIds', {t1}, 'Edges', {'time_reference_id', t2}, 'SessionId', sid), ...
    'did2:build:ruleViolated', 'one by its option and one in Edges is two');
verifyError(testCase, @() did2.build.directedRelation(child, parent, memberOf(), ...
    'Edges', {'time_reference_id', {t1, t2}}, 'SessionId', sid), 'did2:build:ruleViolated');
% CONTROL: one shared time, as a cell of one or as a char id, is built
one = did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReferenceIds', {t1}, 'SessionId', sid);
verifyEqual(testCase, edgeIds(one, 'time_reference_id'), {t1});
asChar = did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReferenceIds', t1, 'SessionId', sid);
verifyEqual(testCase, edgeIds(asChar, 'time_reference_id'), {t1});
none = did2.build.directedRelation(child, parent, memberOf(), 'SessionId', sid);
verifyEmpty(testCase, edgeIds(none, 'time_reference_id'), 'a timeless relation has none');
end

function testAnInlineTimeBesideASharedTimeIsRefused(testCase)
% [a directed relation has one time], [a relation carries its own time]:
% "this, or a shared `time_reference_id`, never both" (did-schema#677)
sid = testCase.TestData.sid;
child = did.ido.unique_id(); parent = did.ido.unique_id();
t1 = did.ido.unique_id(); ep = did.ido.unique_id();
time = inlineTime(0, 1);
verifyError(testCase, @() did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReference', time, 'FrameIds', {ep}, 'TimeReferenceIds', {t1}, 'SessionId', sid), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.directedRelation(child, parent, memberOf(), ...
    'Fields', struct('time_reference', time), 'TimeReferenceIds', {t1}, 'SessionId', sid), ...
    'did2:build:ruleViolated', 'the statement-style inline time is the same time');
verifyError(testCase, @() did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReference', time, 'Edges', {'time_reference_id', t1}, 'SessionId', sid), ...
    'did2:build:ruleViolated', 'the shared time given in Edges is the same edge');
verifyError(testCase, @() did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReference', 'not a time', 'SessionId', sid), 'did2:build:badOption');
end

% ===================== the deprecated EpochId ================================

function testEpochIdWarnsWhileDeclaredAndIsRefusedOnceRetired(testCase)
% [the epoch of a relation is its time's frame]: 'EpochId' is deprecated.
% While the loaded schema declares `directed_relation.epoch_id` it warns
% and is still written, so a caller is not broken; once did-schema retires
% the edge (did-schema#652 step 4) it is refused with the replacement
% named (did2:build:retiredOption). Which arm runs is read from the loaded
% class file itself, not from the builder, so both arms test the builder.
sid = testCase.TestData.sid;
child = did.ido.unique_id(); parent = did.ido.unique_id(); ep = did.ido.unique_id();
build = @() did2.build.directedRelation(child, parent, memberOf(), ...
    'EpochId', ep, 'SessionId', sid);
if schemaDeclaresEpochId()
    verifyWarning(testCase, build, 'did2:build:deprecatedOption');
    prev = warning('off', 'did2:build:deprecatedOption');
    restore = onCleanup(@() warning(prev));
    rel = build();
    verifyEqual(testCase, edgeIds(rel, 'epoch_id'), {ep}, 'still written while the schema declares it');
    clear restore
else
    verifyError(testCase, build, 'did2:build:retiredOption');
    try
        build();
    catch err
        verifySubstring(testCase, err.message, 'FrameIds', 'the refusal names the replacement');
    end
end
% CONTROL: the epoch as the time's frame does not warn and builds either way
lastwarn('', '');
rel = did2.build.directedRelation(child, parent, memberOf(), ...
    'TimeReference', inlineTime(0, 1), 'FrameIds', {ep}, 'SessionId', sid);
[~, lastId] = lastwarn();
verifyNotEqual(testCase, lastId, 'did2:build:deprecatedOption');
verifyEqual(testCase, edgeIds(rel, 'frame_id'), {ep});
end

% ---- helpers ----

function tf = schemaDeclaresEpochId()
% does the loaded directed_relation class file declare an `epoch_id` edge
% (read from the file's own `depends_on`, not through did2.build)
s = did2.schema.cache.shared().getClass('directed_relation');
tf = false;
deps = s.depends_on;
if isstruct(deps); deps = num2cell(deps); end
for k = 1:numel(deps)
    if strcmp(char(deps{k}.name), 'epoch_id')
        tf = true;
    end
end
end

function t = memberOf()
t = did2.build.term('RO:0002350', 'member of');
end

function time = inlineTime(s, e)
% an inline time counted on its frame ("happens during", where the schema
% declares `origin_relation`, as did2.convert writes a framed time)
time = struct('value', did2.build.timeValue('StartSeconds', s, 'EndSeconds', e, ...
    'For', 'directed_relation'));
rel = did2.convert.originRelation();
if ~isempty(rel)
    time.origin_relation = rel;
end
end

function ids = edgeIds(doc, name)
% the filled ids of DOC's edges named NAME, as a row cellstr
ids = {};
dep = doc.depends_on;
if isstruct(dep); dep = num2cell(dep); end
for k = 1:numel(dep)
    d = dep{k};
    if ~strcmp(char(d.name), name)
        continue;
    end
    v = '';
    if isfield(d, 'document_id'); v = d.document_id; elseif isfield(d, 'value'); v = d.value; end
    v = cellstr(v);
    v = v(~cellfun(@isempty, v));
    ids = [ids, reshape(v, 1, [])]; %#ok<AGROW>
end
end

function k = edgeKeys(doc)
% every edge of DOC as 'name|id', sorted (the builder keeps the order given)
dep = doc.depends_on;
if isstruct(dep); dep = num2cell(dep); end
k = cellfun(@(d) sprintf('%s|%s', char(d.name), char(d.document_id)), dep, ...
    'UniformOutput', false);
k = sort(reshape(k, 1, []));
end

function f = fieldsOf(doc)
% DOC's fields (a flat document's top level) without its edges, whose order
% is the order they were given in
f = did2.document.blockOf(doc, 'directed_relation');
f = rmfield(f, 'depends_on');
end
% Test-only branch for did-schema #687: runs these tests against the same-named did-schema branch.
