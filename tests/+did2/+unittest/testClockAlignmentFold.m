function tests = testClockAlignmentFold
%TESTCLOCKALIGNMENTFOLD The #57 syncgraph batch pass: did2.convert.resolveClockAlignment.
%
%   The pass that un-gates `syncgraph` -> `clock_alignment_policy`. A single-
%   document migrator cannot fill `clock_alignment_policy.session_id` because it
%   names the session DOCUMENT's base.id -- a corpus-wide lookup -- so pass 1
%   passes the syncgraph through and THIS pass supplies the id and re-runs the
%   migrator. Structural sibling of resolveSessionAnchors; same session index,
%   same refuse-don't-invent discipline, same base.id-preserving swap.
%
%   Driven through did2.convert.v1_to_v2 to build the migrated set exactly as a
%   real run does (a syncgraph passes through, a session document persists), then
%   resolveClockAlignment over the result. NOT VERIFIED BY EXECUTION: no MATLAB
%   in the authoring container.
%
%   Run with:  results = runtests('did2.unittest.testClockAlignmentFold');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% the configuration shape: on a schema that keeps the configuration classes
% (did2.unittest.helpers.useConfigurationSchema; [DAQ setup is statements about
% the rig], [clock alignment setup is statements about the rigs], Jess Haley,
% 2026-12-10, retire them on the flat-switch schema, where testStatedRigs
% tests the stated shape)
did2.unittest.helpers.useConfigurationSchema(testCase);
end

% ===================== the fold ============================================

function testSyncgraphFoldsToPolicyWhenTheSessionResolves(testCase)
% UPDATED for did-schema #88. This batch pass existed to supply the session
% DOCUMENT id a single-document migrator could not resolve. On #88 the session
% entity's id IS the session id and `session_id` is base.session_id as an edge,
% so pass 1 already folds the graph; the pass then finds no syncgraph left and
% refuses nothing. The policy is asserted as pass 1 left it.
result = migrate({ ...
    syncgraphFixture('graph_1', {'rule_1'}, 'sess_A'), ...
    sessionDocFixture('sessdoc_A', 'sess_A')});
verifyEqual(testCase, countOf(result, 'syncgraph'), 0);
verifyEqual(testCase, countOf(result, 'clock_alignment_policy'), 1);
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncgraphs_seen, 0);
verifyEqual(testCase, rep.policies_folded, 0);
verifyEqual(testCase, rep.refused_total, 0);
policy = firstOf(out, 'clock_alignment_policy');
verifyEqual(testCase, policy.get('base.id'), 'graph_1');
verifyEqual(testCase, did2.unittest.helpers.sessionRead(policy, depValue(policy, 'session_id')), ...
    did2.unittest.helpers.sessionDocumentId('sessdoc_A', 'sess_A'));
verifyEqual(testCase, depValue(policy, 'clock_alignment_configuration_id'), 'rule_1');
end


function testTheStampDoesNotPersistOntoThePolicy(testCase)
% The seam is a transient `session_document_id` dep the migrator reads and
% discards -- the policy sets its session_id BY NAME. If the stamp leaked onto
% the emitted policy it would be an undeclared edge and quarantine.
result = migrate({ ...
    syncgraphFixture('graph_1', {'rule_1'}, 'sess_A'), ...
    sessionDocFixture('sessdoc_A', 'sess_A')});
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
policy = firstOf(out, 'clock_alignment_policy');
verifyEmpty(testCase, depValue(policy, 'session_document_id'));
end

% ===================== refusal, not invention ==============================

function testNoSessionDocumentIsRefusedNotFilledEmpty(testCase)
% UPDATED for #88: the session edge names the session ENTITY by the session id
% itself, so no session document has to be found -- pass 1 folds the graph and
% nothing is filled empty (the edge carries sess_MISSING, the id the source
% names; in a full migration the session entity of that id is in the batch).
result = migrate({syncgraphFixture('graph_1', {'rule_1'}, 'sess_MISSING')});
verifyEqual(testCase, countOf(result, 'clock_alignment_policy'), 1);
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncgraphs_seen, 0);
verifyEqual(testCase, rep.refused_no_session_document, 0);
policy = firstOf(out, 'clock_alignment_policy');
verifyEqual(testCase, did2.unittest.helpers.sessionRead(policy, depValue(policy, 'session_id')), 'sess_MISSING');
end


function testTwoSessionDocumentsClaimingOneIdAreRefusedAmbiguous(testCase)
% UPDATED for #88: there is no session-document lookup left to be ambiguous --
% the graph folds in pass 1 and the pass refuses nothing.
result = migrate({ ...
    syncgraphFixture('graph_1', {'rule_1'}, 'sess_A'), ...
    sessionDocFixture('sessdoc_A', 'sess_A'), ...
    sessionDocFixture('sessdoc_B', 'sess_A')});
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.refused_ambiguous_session, 0);
verifyEqual(testCase, countOf(out, 'syncgraph'), 0);
verifyEqual(testCase, countOf(out, 'clock_alignment_policy'), 1);
end


function testAnEmptySessionSentinelIsRefused(testCase)
% ndi.session.empty_id() ("applies in any session") is not a real session; a
% syncgraph carrying it must not resolve to a document.
result = migrate({syncgraphFixture('graph_1', {'rule_1'}, ...
    '0000000000000000_0000000000000000')});
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
% Either the migrator's own sentinel guard declines, or no session document
% claims the sentinel id -- both are refusals, neither is a fold.
verifyEqual(testCase, rep.policies_folded, 0);
verifyEqual(testCase, countOf(out, 'syncgraph'), 1);
end

% ===================== the denominator is reported =========================

function testAnEmptyBatchRunsAndReportsZero(testCase)
% A pass over nothing must report ran=true with a zero denominator, not skip
% silently -- the silentLoss discipline.
result = struct('migrated', {{}}, 'summary', struct('total', 0));
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
verifyTrue(testCase, out.clock_alignment_fold.ran);
verifyEqual(testCase, out.clock_alignment_fold.syncgraphs_seen, 0);
end

function testANonEtaTargetIsRefused(testCase)
% V_eta is the only migration target; another one is an argument
% error rather than a no-op.
result = struct('migrated', {{}}, 'summary', struct('total', 0));
verifyError(testCase, @() did2.convert.resolveClockAlignment(result, ...
    'TargetVersion', 'V_none'), 'MATLAB:validators:mustBeMember');
end

% ===================== the device-pair syncrule arm ========================
% A v1 `ndi.time.syncrule.filefind` names its two acquisition systems by NAME
% (filefind.m:32: number_fullpath_matches, syncfilename, daqsystem1,
% daqsystem2); commonTriggersOverlappingEpochs and randomPulses as
% daqsystem1_name / daqsystem2_name, with trigger channels. Pass 1 passes them
% through; this pass resolves both names within the rule's session and re-runs
% the migrator, which links the configuration to the two systems directly:
% from_acquisition_system_id = daqsystem1's, to_acquisition_system_id =
% daqsystem2's, the trigger channels as method parameters, and no
% acquisition_channels (Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md [sync configuration links its rigs], [sync
% rule direction is recorded]). Fixtures are the writer's shape
% (syncrule.m:183-187 + filefind.m:32), stored after session.database_add has
% replaced the empty session id with the real one (session.m:267-275).

function testFilefindRuleFoldsWhenBothSystemsResolve(testCase)
result = migrate({ ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_A', 'mydaq2'), ...
    filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2')});
verifyEqual(testCase, countOf(result, 'syncrule'), 1);   % pass 1: passthrough
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.acquisition_systems_indexed, 2);
verifyEqual(testCase, rep.syncrules_seen, 1);
verifyEqual(testCase, rep.syncrule_filefind_seen, 1);
verifyEqual(testCase, rep.syncrule_refused_total, 0);
verifyEqual(testCase, rep.syncrule_configurations_folded, 1);
verifyEqual(testCase, rep.syncrule_software_emitted, 1);
verifyEqual(testCase, countOf(out, 'syncrule'), 0);
verifyEqual(testCase, countOf(out, 'clock_alignment_configuration'), 1);
verifyEqual(testCase, countOf(out, 'acquisition_channels'), 0);

cfg = firstOf(out, 'clock_alignment_configuration');
verifyEqual(testCase, cfg.get('base.id'), 'rule_ff');      % base.id PRESERVED
verifyEmpty(testCase, depValues(cfg, 'acquisition_channels_id'));
verifyNotEmpty(testCase, depValue(cfg, 'software_id'));
verifyEmpty(testCase, depValue(cfg, 'resolved_acquisition_system_id'));
% The rigs are ROLE-NAMED: daqsystem1 is from, daqsystem2 is to.
[inEdge, outEdge] = did2.unittest.helpers.syncEdgeNames();   % [sync configuration edges are input and output]
% Each end is the rig's DEVICE entity, which the acquisition_system names by
% `device_id` (Jess Haley 2026-11-19 [a rig's clock belongs to its device],
% did-schema docs/plans/did_v2_standing_wiring_plan.md).
verifyEqual(testCase, depValue(cfg, inEdge), rigDevice(out, 'sys_1'));
verifyEqual(testCase, depValue(cfg, outEdge), rigDevice(out, 'sys_2'));
verifyNotEmpty(testCase, rigDevice(out, 'sys_1'));
verifyNotEqual(testCase, rigDevice(out, 'sys_1'), rigDevice(out, 'sys_2'));
verifyEqual(testCase, rep.syncrule_ends_named_device, 2);
verifyEqual(testCase, rep.syncrule_refused_no_device, 0);
verifyEqual(testCase, rep.syncrule_names_no_device, 0);
% number_fullpath_matches and syncfilename are DECLARED method.parameters.
m = cfg.get('clock_alignment_configuration.method');
entries = asEntries(m.parameters);
names = cellfun(@(e) char(e.variable.name), entries, 'UniformOutput', false);
% syncfilename is EDAM:data_1050 "File name" (Jess Haley, 2026-11-03, batch 2)
verifyEqual(testCase, sort(names), sort({'minimum matching file paths', 'File name'}));
for k = 1:numel(entries)
    e = entries{k};
    switch char(e.variable.name)
        case 'minimum matching file paths'
            verifyEqual(testCase, double(e.count), 1);
            verifyEqual(testCase, char(e.variable.node), 'EMPTY:0000431');   % [sync rule terms]
        case 'File name'
            verifyEqual(testCase, char(e.text), 'syncfile.txt');
            verifyEqual(testCase, char(e.variable.node), 'EDAM:data_1050');
    end
end
end


function testAFoldedFilefindRuleRoundTripsInTheWholeBatch(testCase)
% [whole-batch round trip] (Jess Haley, 2026-10-27): after the fold the rule's
% two systems are the daqsystems' own documents and its software entity is one
% the fold appended, none of them the rule's own; the inverse reads them from
% the whole batch (Test code run 41322059537: every sampled filefind rule lost
% ndi_syncrule_class, daqsystem1 and daqsystem2 when it did not)
bodies = { ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_A', 'mydaq2'), ...
    filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2')};
out = did2.convert.resolveClockAlignment(migrate(bodies), 'Validate', false);
r = did2.convert.roundtrip.wholeBatch(bodies, out);
verifyEqual(testCase, r.sources_inspected, 3);
isRule = arrayfun(@(f) strcmp(f.source_id, 'rule_ff'), r.failures);
detail = '';
if any(isRule)
    f = r.failures(find(isRule, 1));
    detail = strjoin([f.lost_values, f.unplaced], ' | ');
end
verifyFalse(testCase, isfield(r.failures_by_class, 'syncrule'), detail);
verifyFalse(testCase, isfield(r.changed_by_class, 'syncrule'));
verifyFalse(testCase, isfield(r.no_inverse_by_class, 'syncrule'));
% the rigs round-trip too: each daqsystem is rebuilt from its configuration and
% its device entity, which the rule's ends now name ([acquisition system is a
% device entity], [a rig's clock belongs to its device], Jess Haley 2026-11-19)
% (This fixture spells the v1 edges `id`, which the round trip rebuilds as
% `value`, so its rigs' depends_on values are reported lost whatever the
% shape; what is checked here is that nothing the migration emitted for a rig,
% its device included, is left without a role.)
isRig = arrayfun(@(f) any(strcmp(f.source_id, {'sys_1', 'sys_2'})), r.failures);
rigUnplaced = {};
for f = reshape(r.failures(isRig), 1, [])
    rigUnplaced = [rigUnplaced, f.unplaced]; %#ok<AGROW>
end
verifyEmpty(testCase, rigUnplaced, strjoin(rigUnplaced, ' | '));
verifyFalse(testCase, isfield(r.changed_by_class, 'daqsystem'));
end

function testFilefindFoldValidatesAgainstTheSchema(testCase)
% The transform test above cannot tell whether the fold and the schema agree;
% this one validates every body, in pass 1 and in the fold.
result = did2.convert.v1_to_v2({ ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_A', 'mydaq2'), ...
    filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2')}, ...
    'Validate', true, 'TargetVersion', 'did_v2');
out = did2.convert.resolveClockAlignment(result, 'Validate', true);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncrule_fold_quarantined, 0);
verifyEqual(testCase, rep.syncrule_configurations_folded, 1);
verifyEqual(testCase, countOf(out, 'clock_alignment_configuration'), 1);
verifyEqual(testCase, countOf(out, 'acquisition_channels'), 0);
verifyEqual(testCase, countOf(out, 'syncrule'), 0);
end


function testTheEdgesFollowTheSchemaThatNamesThemInputAndOutput(testCase)
% [sync configuration edges are input and output] (Decided by Jess Haley,
% 2026-11-10): on a schema copy declaring input_id / output_id, the folded
% configuration names daqsystem1's system input_id and daqsystem2's
% output_id, and writes no from / to edge
did2.unittest.helpers.syncEdgeSchema(testCase);
result = migrate({ ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_A', 'mydaq2'), ...
    filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2')});
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
cfg = firstOf(out, 'clock_alignment_configuration');
assertNotEmpty(testCase, cfg);
verifyEqual(testCase, depValue(cfg, 'input_id'), rigDevice(out, 'sys_1'));
verifyEqual(testCase, depValue(cfg, 'output_id'), rigDevice(out, 'sys_2'));
verifyEmpty(testCase, depValue(cfg, 'from_acquisition_system_id'));
verifyEmpty(testCase, depValue(cfg, 'to_acquisition_system_id'));
end


function testTheDirectionFollowsTheRuleNotTheBatchOrder(testCase)
% daqsystem1 names the SECOND system in the batch: from is still daqsystem1's.
result = migrate({ ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_A', 'mydaq2'), ...
    filefindFixture('rule_ff', 'sess_A', 'mydaq2', 'mydaq1')});
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
cfg = firstOf(out, 'clock_alignment_configuration');
verifyNotEmpty(testCase, cfg);
[inEdge, outEdge] = did2.unittest.helpers.syncEdgeNames();   % [sync configuration edges are input and output]
verifyEqual(testCase, depValue(cfg, inEdge), rigDevice(out, 'sys_2'));
verifyEqual(testCase, depValue(cfg, outEdge), rigDevice(out, 'sys_1'));
end


function testFilefindWithAMissingNameStaysPassthroughAndIsCounted(testCase)
% mydaq2 is not a system in sess_A: nothing is minted for it, and no half pair.
result = migrate({ ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2')});
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncrule_refused_name_missing, 1);
verifyEqual(testCase, rep.syncrule_names_missing, 1);
verifyEqual(testCase, rep.syncrule_refused_total, 1);
verifyEqual(testCase, rep.syncrule_configurations_folded, 0);
verifyEqual(testCase, countOf(out, 'syncrule'), 1);
verifyEqual(testCase, countOf(out, 'clock_alignment_configuration'), 0);
verifyEqual(testCase, countOf(out, 'acquisition_channels'), 0);
verifyEqual(testCase, firstOf(out, 'syncrule').get('base.id'), 'rule_ff');
end


function testARigWhoseSystemNamesNoDeviceIsRefusedNotNamedItself(testCase)
% Decided by Jess Haley, 2026-11-26 [unnamed rig is malformed] (did-schema
% docs/plans/did_v2_standing_wiring_plan.md), unblocking [a rig's clock
% belongs to its device] (2026-11-19): each end of a configuration is the
% rig's device, with no fallback to the acquisition_configuration. The batch
% of testFilefindRuleFoldsWhenBothSystemsResolve (the control: it folds
% there, both ends the devices), with sys_1's `device_id` removed before the
% pass, a configuration no migration writes (+migrators_j/daqsystem.m gives
% every rig its device, and carries a rig with no name as v1). The rule is
% refused, counted, and stays the v1 rule; no configuration names sys_1.
bodies = { ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_A', 'mydaq2'), ...
    filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2')};
control = did2.convert.resolveClockAlignment(migrate(bodies), 'Validate', false);
assertEqual(testCase, control.clock_alignment_fold.syncrule_configurations_folded, 1, ...
    'premise: the control folds');
assertEqual(testCase, control.clock_alignment_fold.syncrule_refused_no_device, 0);

result = migrate(bodies);
removed = false;
for k = 1:numel(result.migrated)
    d = result.migrated{k}.toStruct();
    if strcmp(char(did2.document.idOf(d)), 'sys_1')
        keep = ~strcmp({d.depends_on.name}, 'device_id');
        removed = any(~keep);
        d.depends_on = d.depends_on(keep);
        result.migrated{k} = did2.document(d);
    end
end
assertTrue(testCase, removed, 'premise: sys_1 names its device');
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncrules_seen, 1, 'denominator');
verifyEqual(testCase, rep.syncrule_refused_no_device, 1);
verifyEqual(testCase, rep.syncrule_names_no_device, 1);
verifyEqual(testCase, rep.syncrule_refused_name_missing, 0);
verifyEqual(testCase, rep.syncrule_refused_total, 1);
verifyEqual(testCase, rep.syncrule_ends_named_device, 0);
verifyEqual(testCase, rep.syncrule_configurations_folded, 0);
verifyEqual(testCase, countOf(out, 'clock_alignment_configuration'), 0);
verifyEqual(testCase, countOf(out, 'syncrule'), 1);
verifyEqual(testCase, firstOf(out, 'syncrule').get('base.id'), 'rule_ff');
end


function testPassOneHandsTheRuleOnExactlyAsV1WroteIt(testCase)
% [handed-on are v1 as written] (Decided by Jess Haley, 2026-11-03, did-schema
% did_v2_go_forward_class_audit.md): pass 1 hands a syncrule on to this pass
% exactly as v1 wrote it, stamped did_v1 (as ensemble and generic_file are),
% not as a did_v2 document of its retire class. Recorded as a passthrough and
% counted in summary.handed_on_as_v1.
src = filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2');
result = migrate({daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), src});
rule = firstOf(result, 'syncrule');
expected = src;
expected.document_class.schema_version = 'did_v1';
verifyEqual(testCase, rule.toStruct(), expected);
verifyEqual(testCase, result.summary.handed_on_as_v1.bodies_handed_on, 1);
verifyEqual(testCase, result.summary.handed_on_as_v1.by_class.syncrule, 1);
ids = {result.passthrough.id};
verifyTrue(testCase, any(strcmp(ids, 'rule_ff')));
end


function testARuleThePassLeavesIsStillTheV1Document(testCase)
% [handed-on classes carried at the end] (1) (Decided by Jess Haley,
% 2026-11-02): what the batch pass leaves unconverted is still the v1 document,
% stamped did_v1, so it is carried at the end of the batch and no v2 class
% file for `syncrule` is read on the way.
src = filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2');
result = migrate({daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), src});
out = did2.convert.resolveClockAlignment(result, 'Validate', true);
verifyEqual(testCase, out.clock_alignment_fold.syncrule_refused_name_missing, 1);
verifyEmpty(testCase, out.quarantine);
rule = firstOf(out, 'syncrule');
verifyEqual(testCase, rule.get('document_class.schema_version'), 'did_v1');
expected = src;
expected.document_class.schema_version = 'did_v1';
verifyEqual(testCase, rule.toStruct(), expected);
end


function testAHandedOnRuleStampedDidV2IsHandedOnAsV1(testCase)
% A syncrule stamped did_v2 the way DID-matlab #372 handed it on is a v1
% document a migrator handed on unchanged: v1_to_v2 hands it on again as a v1
% passthrough (stamped did_v1, not validated against v2), so a batch pass's
% re-check never validates it against a retire class file.
src = filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2');
src.document_class.schema_version = 'did_v2';
out = did2.convert.v1_to_v2({src}, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, out.migrated{1}.get('document_class.schema_version'), 'did_v1');
verifyEqual(testCase, out.summary.handed_on_as_v1.already_target_handed_on, 1);
end


function testFilefindNameInAnotherSessionDoesNotResolve(testCase)
% Resolution is WITHIN the rule's session: a same-named system elsewhere is a
% different device.
result = migrate({ ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_B', 'mydaq2'), ...
    filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2')});
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncrule_refused_name_missing, 1);
verifyEqual(testCase, countOf(out, 'syncrule'), 1);
verifyEqual(testCase, countOf(out, 'acquisition_channels'), 0);
end


function testFilefindWithAnAmbiguousNameStaysPassthroughAndIsCounted(testCase)
% Two systems in sess_A are both called mydaq2: no first match is taken.
result = migrate({ ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_A', 'mydaq2'), ...
    daqsystemFixture('sys_3', 'sess_A', 'mydaq2'), ...
    filefindFixture('rule_ff', 'sess_A', 'mydaq1', 'mydaq2')});
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncrule_refused_name_ambiguous, 1);
verifyEqual(testCase, rep.syncrule_names_ambiguous, 1);
verifyEqual(testCase, rep.syncrule_refused_name_missing, 0);
verifyEqual(testCase, rep.syncrule_refused_total, 1);
verifyEqual(testCase, countOf(out, 'syncrule'), 1);
verifyEqual(testCase, countOf(out, 'clock_alignment_configuration'), 0);
verifyEqual(testCase, countOf(out, 'acquisition_channels'), 0);
end


function testFilefindOnTheEmptySessionSentinelIsRefused(testCase)
sentinel = '0000000000000000_0000000000000000';
result = migrate({ ...
    daqsystemFixture('sys_1', sentinel, 'mydaq1'), ...
    daqsystemFixture('sys_2', sentinel, 'mydaq2'), ...
    filefindFixture('rule_ff', sentinel, 'mydaq1', 'mydaq2')});
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncrule_refused_no_session_id, 1);
verifyEqual(testCase, countOf(out, 'syncrule'), 1);
end


function testAChannelBasedRuleFoldsWithItsChannelsAsParameters(testCase)
% commonTriggersOverlappingEpochs names its systems as daqsystem1_name /
% daqsystem2_name and its trigger channels as daqsystem_ch1 / daqsystem_ch2:
% the systems are the from / to edges, the channels method parameters.
% INVERTED 2026-10-30 from pinning the v1 names 'daqsystem ch1' / 'daqsystem
% ch2'. Decided by Jess Haley, 2026-10-30, did-schema
% V_eta_go_forward_class_audit.md [trigger channels named by their link]: the
% channels are labelled by the link each belongs to, daqsystem_ch1 (the
% channel on daqsystem1, the from system) 'from trigger channel' and
% daqsystem_ch2 'to trigger channel'; the v1 names are not written.
result = migrate({ ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_A', 'mydaq2'), ...
    channelRuleFixture('rule_ct', 'sess_A', 'mydaq1', 'mydaq2')});
verifyEqual(testCase, countOf(result, 'syncrule'), 1);   % pass 1: passthrough
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncrules_seen, 1);
verifyEqual(testCase, rep.syncrule_channel_rule_seen, 1);
verifyEqual(testCase, rep.syncrule_filefind_seen, 0);
verifyEqual(testCase, rep.syncrule_not_device_pair, 0);
verifyEqual(testCase, rep.syncrule_configurations_folded, 1);
verifyEqual(testCase, countOf(out, 'syncrule'), 0);
verifyEqual(testCase, countOf(out, 'acquisition_channels'), 0);
cfg = firstOf(out, 'clock_alignment_configuration');
verifyEqual(testCase, cfg.get('base.id'), 'rule_ct');
[inEdge, outEdge] = did2.unittest.helpers.syncEdgeNames();   % [sync configuration edges are input and output]
verifyEqual(testCase, depValue(cfg, inEdge), rigDevice(out, 'sys_1'));
verifyEqual(testCase, depValue(cfg, outEdge), rigDevice(out, 'sys_2'));
verifyEmpty(testCase, depValues(cfg, 'acquisition_channels_id'));
entries = asEntries(cfg.get('clock_alignment_configuration.method').parameters);
% the registry's labels for EMPTY:0000433 / EMPTY:0000434 ('input trigger
% channel' / 'output trigger channel' once did-schema renames them, [sync
% configuration edges are input and output])
[~, ~, inLabel, outLabel] = did2.unittest.helpers.syncEdgeNames();
chFrom = entryNamed(entries, inLabel);
chTo = entryNamed(entries, outLabel);
assertNotEmpty(testCase, chFrom);
assertNotEmpty(testCase, chTo);
verifyEqual(testCase, char(chFrom.text), 'dep1');   % v1 daqsystem_ch1, on sys_1 (from)
verifyEqual(testCase, char(chTo.text), 'mk1');      % v1 daqsystem_ch2, on sys_2 (to)
verifyEqual(testCase, char(chFrom.variable.node), 'EMPTY:0000433');   % [sync rule terms]
verifyEqual(testCase, char(chTo.variable.node), 'EMPTY:0000434');
verifyEmpty(testCase, entryNamed(entries, 'daqsystem ch1'));
verifyEmpty(testCase, entryNamed(entries, 'daqsystem ch2'));
verifyEmpty(testCase, entryNamed(entries, 'daqsystem1 name'));   % a name is an edge
did2.unittest.helpers.verifyClock(testCase, cfg.get('clock_alignment_configuration.clock'), 'dev_local_time');   % by node [clock terms get nodes]
end


function testAChannelRuleFoldValidatesAgainstTheSchema(testCase)
result = did2.convert.v1_to_v2({ ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_A', 'mydaq2'), ...
    channelRuleFixture('rule_ct', 'sess_A', 'mydaq1', 'mydaq2')}, ...
    'Validate', true, 'TargetVersion', 'did_v2');
out = did2.convert.resolveClockAlignment(result, 'Validate', true);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncrule_fold_quarantined, 0);
verifyEqual(testCase, rep.syncrule_configurations_folded, 1);
verifyEqual(testCase, countOf(out, 'syncrule'), 0);
end


function testAnotherRuleClassIsNotConsumed(testCase)
% a class that names no system pair is counted, not folded
v1 = filefindFixture('rule_x', 'sess_A', 'mydaq1', 'mydaq2');
v1.syncrule.ndi_syncrule_class = 'my.lab.syncrule';
result = migrate({ ...
    daqsystemFixture('sys_1', 'sess_A', 'mydaq1'), ...
    daqsystemFixture('sys_2', 'sess_A', 'mydaq2'), v1});
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
rep = out.clock_alignment_fold;
verifyEqual(testCase, rep.syncrules_seen, 1);
verifyEqual(testCase, rep.syncrule_not_device_pair, 1);
verifyEqual(testCase, rep.syncrule_configurations_folded, 0);
verifyEqual(testCase, countOf(out, 'syncrule'), 1);
end

% ===================== fixtures & helpers ==================================

function result = migrate(fixtures)
result = did2.convert.v1_to_v2(fixtures, 'Validate', false, 'TargetVersion', 'did_v2');
end

function v1 = syncgraphFixture(id, ruleIds, sessionId)
%SYNCGRAPHFIXTURE A did_v1 syncgraph: base.session_id is the REAL session, each
%   rule attached as syncrule_id_1, syncrule_id_2, ... (add_dependency_value_n).
v1 = struct();
v1.document_class = struct('class_name', 'syncgraph', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
deps = struct('name', {}, 'value', {});
for k = 1:numel(ruleIds)
    deps(end+1) = struct('name', sprintf('syncrule_id_%d', k), ...
        'value', ruleIds{k}); %#ok<AGROW>
end
v1.depends_on = deps;
v1.base = struct('id', id, 'session_id', sessionId, ...
    'name', 'the_syncgraph', 'datestamp', '2024-01-01T00:00:00.000Z');
v1.syncgraph = struct('ndi_syncgraph_class', 'ndi.time.syncgraph');
end

function v1 = sessionDocFixture(id, sessionId)
%SESSIONDOCFIXTURE A did_v1 `session` document. Its base.id is a fresh ido and
%   its base.session_id is the session identity its siblings carry -- the two
%   are DIFFERENT strings, which is the whole reason the fold needs an index.
v1 = struct();
v1.document_class = struct('class_name', 'session', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', id, 'session_id', sessionId, ...
    'name', 'a_session', 'datestamp', '2024-01-01T00:00:00.000Z');
v1.session = struct('reference', 'exp1');
end

function n = countOf(result, className)
n = 0;
for k = 1:numel(result.migrated)
    if strcmp(result.migrated{k}.get('document_class.class_name'), className)
        n = n + 1;
    end
end
end

function doc = firstOf(result, className)
doc = [];
for k = 1:numel(result.migrated)
    if strcmp(result.migrated{k}.get('document_class.class_name'), className)
        doc = result.migrated{k};
        return;
    end
end
end

function v = depValue(doc, name)
v = '';
deps = doc.get('depends_on');
for k = 1:numel(deps)
    if ~strcmp(deps(k).name, name); continue; end
    if isfield(deps(k), 'document_id') && ~isempty(deps(k).document_id)
        v = char(deps(k).document_id);
    elseif isfield(deps(k), 'value') && ~isempty(deps(k).value)
        v = char(deps(k).value);
    end
    return;
end
end

function v1 = daqsystemFixture(id, sessionId, name)
%DAQSYSTEMFIXTURE A did_v1 daqsystem (+ndi/+daq/system.m:485-497); its base.name
%   is the name a filefind rule's daqsystem1 / daqsystem2 matches.
v1 = struct();
v1.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', id, 'session_id', sessionId, ...
    'name', name, 'datestamp', '2024-05-01T00:00:00.000Z');
v1.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
% reader_id and epoch_file_pattern_id are REQUIRED on acquisition_system (Jess
% Haley 2026-10-22 [required acquisition edges]); a real v1 daqsystem names both.
v1.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
    'id', {['nav_' id], ['rdr_' id]});
end

function v1 = filefindFixture(id, sessionId, name1, name2)
%FILEFINDFIXTURE A did_v1 syncrule as syncrule.m:183-187 writes a filefind
%   rule, with filefind.m:32's parameter set.
v1 = struct();
v1.document_class = struct('class_name', 'syncrule', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', id, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.syncrule = struct('ndi_syncrule_class', 'ndi.time.syncrule.filefind', ...
    'parameters', struct('number_fullpath_matches', 1, ...
        'syncfilename', 'syncfile.txt', 'daqsystem1', name1, 'daqsystem2', name2));
end

function v1 = channelRuleFixture(id, sessionId, name1, name2)
%CHANNELRULEFIXTURE A did_v1 syncrule as syncrule.m:183-187 writes a
%   commonTriggersOverlappingEpochs rule (commonTriggersOverlappingEpochs.m:36).
v1 = filefindFixture(id, sessionId, name1, name2);
v1.syncrule = struct('ndi_syncrule_class', ...
    'ndi.time.syncrule.commonTriggersOverlappingEpochs', ...
    'parameters', struct('daqsystem1_name', name1, 'daqsystem2_name', name2, ...
        'daqsystem_ch1', 'dep1', 'daqsystem_ch2', 'mk1', ...
        'epochclocktype', 'dev_local_time', ...
        'minEmbeddedFileOverlap', 1, 'errorOnFailure', true));
end

function c = asEntries(p)
% method.parameters as a cell of entries, a struct array or a cell either way
if iscell(p)
    c = reshape(p, 1, []);
elseif isempty(p)
    c = {};
else
    c = num2cell(reshape(p, 1, []));
end
end

function e = entryNamed(entries, name)
e = [];
for k = 1:numel(entries)
    if strcmp(char(entries{k}.variable.name), name)
        e = entries{k};
        return;
    end
end
end

function id = rigDevice(result, sysId)
% the device entity the acquisition_system SYSID names by `device_id` (the
% rig's device, +migrators_j/daqsystem.m); '' when none
id = '';
for k = 1:numel(result.migrated)
    d = result.migrated{k};
    if strcmp(char(d.get('base.id')), sysId)
        id = depValue(d, 'device_id');
        return;
    end
end
end

function v = depValues(doc, name)
v = {};
deps = doc.get('depends_on');
for k = 1:numel(deps)
    if ~strcmp(deps(k).name, name); continue; end
    if isfield(deps(k), 'document_id') && ~isempty(deps(k).document_id)
        v{end+1} = char(deps(k).document_id); %#ok<AGROW>
    elseif isfield(deps(k), 'value') && ~isempty(deps(k).value)
        v{end+1} = char(deps(k).value); %#ok<AGROW>
    end
end
end
