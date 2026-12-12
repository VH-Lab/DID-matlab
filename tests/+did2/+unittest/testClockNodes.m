function tests = testClockNodes
%TESTCLOCKNODES The four clock values are written with their node and compared
%   by node first, then by name.
%
%   Decided by Jess Haley, 2026-10-26 [clock terms get nodes] (did-schema
%   V_eta_go_forward_class_audit.md): the `value.clock` values of
%   relative_time_reference (and clock_alignment_configuration.clock) -- utc,
%   dev_local_time, dev_global_time, exp_global_time -- get nodes:
%   wikidata:Q1536 "UTC", EMPTY:0000403 "device local time", EMPTY:0000404
%   "device global time", EMPTY:0000405 "experiment global time" (did-schema
%   V_eta_term_registry.json). "Build pending: DID-matlab and NDI-matlab
%   (compare clock nodes first), then did-schema (the binding's value names)."
%
%   On the time model's schema (did-schema #449) a time names no clock
%   ([time readings have no clock term]), so the tests of the
%   relative_time_reference clock writer and of a family of several clocked
%   times are gone with that class (DID-matlab #608); the handles, the
%   clock_alignment_configuration writer and the census remain.
%
%   NEVER EXECUTED: written without MATLAB. Run with
%       results = runtests('did2.unittest.testClockNodes');
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping clock node tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
% the configuration shape: on a schema that keeps the configuration classes
% (did2.unittest.helpers.useConfigurationSchema; [DAQ setup is statements about
% the rig], [clock alignment setup is statements about the rigs], Jess Haley,
% 2026-12-10, retire them on the flat-switch schema, where testStatedRigs
% tests the stated shape)
did2.unittest.helpers.useConfigurationSchema(testCase);
testCase.TestData.schemaPath = did2.schema.cache.shared().schemaPath;
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the table ===========================================

function testTheHandlesHaveTheDecidedNodes(testCase)
want = {'utc', 'wikidata:Q1536'; 'dev_local_time', 'EMPTY:0000403'; ...
    'dev_global_time', 'EMPTY:0000404'; 'exp_global_time', 'EMPTY:0000405'};
for k = 1:size(want, 1)
    verifyEqual(testCase, did2.build.vocabulary('clock', want{k, 1}), want{k, 2}, want{k, 1});
end
% the registry's labels find the same nodes
verifyEqual(testCase, did2.build.vocabulary('clock', 'UTC'), 'wikidata:Q1536');
verifyEqual(testCase, did2.build.vocabulary('clock', 'device local time'), 'EMPTY:0000403');
verifyEqual(testCase, did2.build.vocabulary('clock', 'device global time'), 'EMPTY:0000404');
verifyEqual(testCase, did2.build.vocabulary('clock', 'experiment global time'), 'EMPTY:0000405');
% the clocks the four do not include have no node
for c = {'no_time', 'inherited', 'approx_utc'}
    verifyEqual(testCase, did2.build.vocabulary('clock', c{1}), '', c{1});
end
end

function testTheHandleIsReadByNodeFirst(testCase)
h = @(t) did2.build.vocabularyHandle('clock', t);
% by node, whatever name is beside it
verifyEqual(testCase, h(struct('node', 'EMPTY:0000403', 'name', 'dev_local_time')), 'dev_local_time');
verifyEqual(testCase, h(struct('node', 'EMPTY:0000403', 'name', 'device local time')), 'dev_local_time');
verifyEqual(testCase, h(struct('node', 'empty:0000404', 'name', '')), 'dev_global_time');
verifyEqual(testCase, h(struct('node', 'wikidata:Q1536', 'name', 'UTC')), 'utc');
% a node-less term: by its name, either spelling
verifyEqual(testCase, h(struct('node', '', 'name', 'exp_global_time')), 'exp_global_time');
verifyEqual(testCase, h(struct('node', '', 'name', 'experiment global time')), 'exp_global_time');
verifyEqual(testCase, h('dev_local_time'), 'dev_local_time');
% a clock outside the four answers its name unchanged
verifyEqual(testCase, h(struct('node', '', 'name', 'inherited')), 'inherited');
verifyEqual(testCase, h([]), '');
end

function testIsVocabularyComparesClocksByNode(testCase)
verifyTrue(testCase, did2.build.isVocabulary( ...
    struct('node', 'EMPTY:0000403', 'name', 'device local time'), 'clock', 'dev_local_time'));
verifyTrue(testCase, did2.build.isVocabulary( ...
    struct('node', '', 'name', 'dev_local_time'), 'clock', 'dev_local_time'));
% the node decides even when the name says something else
verifyFalse(testCase, did2.build.isVocabulary( ...
    struct('node', 'EMPTY:0000405', 'name', 'dev_local_time'), 'clock', 'dev_local_time'));
end

% ===================== writers, on today's schema ==========================

function testAClockAlignmentConfigurationWritesTheNode(testCase)
c = did2.schema.cache.shared();
if ~c.hasClass('clock_alignment_configuration')
    assumeFail(testCase, 'the loaded schema has no clock_alignment_configuration');
end
cfg = did2.build.document('clock_alignment_configuration', ...
    struct('clock', 'exp_global_time'), 'SessionId', testCase.TestData.sid, 'Validate', false);
verifyEqual(testCase, did2.document.blockOf(cfg, 'clock_alignment_configuration').clock.node, 'EMPTY:0000405');
verifyEqual(testCase, did2.build.vocabularyHandle('clock', did2.document.blockOf(cfg, 'clock_alignment_configuration').clock), ...
    'exp_global_time');
end

% ===================== the census: one clock, two shapes ===================

function testTwoClocksStayTwoInEitherShape(testCase)
docs = epochWithClocks({struct('node', 'EMPTY:0000403', 'name', 'dev_local_time'), ...
    struct('node', '', 'name', 'utc')});
rep = did2.validate.silentLoss(docs);
verifyEqual(testCase, rep.family_uniqueness_violation_count, 0);
end

% ===================== helpers =============================================

function docs = epochWithClocks(clocks)
% an epoch entity and one relative_time_reference per clock term, wired as
% repeated `time_reference_id` edges (the shape testFamilyUniqueness uses)
refs = {};
epochBody = bodyOf('entity', 'ep_1');
epochBody.entity = struct('type', struct('node', '', 'name', 'epoch'), 'local_identifier', 'ep_1');
deps = struct('name', {}, 'value', {});
for k = 1:numel(clocks)
    refId = sprintf('ref_%d', k);
    r = bodyOf('relative_time_reference', refId);
    r.document_class.superclasses = struct('class_name', {'time_reference'}, ...
        'class_version', {'4.0.0'});
    r.depends_on = struct('name', {'referent_id'}, 'value', {'ep_1'});
    r.relative_time_reference = struct('value', struct( ...
        'clock', clocks{k}, ...
        'start', struct('seconds', 0), ...
        'duration', struct('seconds', 10)));
    refs{end+1} = r; %#ok<AGROW>
    deps(end+1) = struct('name', 'time_reference_id', 'value', refId); %#ok<AGROW>
end
epochBody.depends_on = deps;
docs = {did2.document(epochBody)};
for k = 1:numel(refs)
    docs{end+1} = did2.document(refs{k}); %#ok<AGROW>
end
end

function b = bodyOf(className, id)
b = struct();
b.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}), ...
    'schema_version', 'did_v2');
b.depends_on = struct('name', {}, 'value', {});
b.base = struct('id', id, 'session_id', 'sess_1', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
end
