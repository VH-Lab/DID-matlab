function tests = testStatedRigs
%TESTSTATEDRIGS A v1 rig and its sync rules, stated.
%
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10/11:
%   [DAQ setup is statements about the rig], [clock alignment setup is
%   statements about the rigs], [rig v1 ids go to their assertions], [rig v1
%   ids by own file; syncgraph rebuilt], [rig clock alignment shape], [clock
%   alignment terms], [every device pair aligned], [clock alignment edge
%   names], [a coefficient entry names its power], [field meanings batch 2]
%   (3), [PRED rigs settled] (1).
%
%   Until 2026-12-15 these were filtered on a schema that kept the
%   configuration classes, which was tested in the configuration shape; that
%   shape is gone (2026-12-15 [configuration shape removed]), and these run
%   on every schema.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== the rig =============================================

function testTheRigBecomesItsDeviceKeepingTheDaqsystemId(testCase)
out = runJ(intanRig());
verifyEqual(testCase, countClass(out, 'acquisition_configuration'), 0);
verifyEqual(testCase, countClass(out, 'acquisition_reader'), 0);
verifyEqual(testCase, countClass(out, 'epoch_file_pattern'), 0);
dev = byId(out, 'sys_intan');
assertNotEmpty(testCase, dev, 'the daqsystem''s id is the device''s');
verifyTrue(testCase, did2.build.isVocabulary(did2.document.entityTypeOf(dev.toStruct()), 'entity_type', 'device'));
verifyEqual(testCase, char(blockField(dev, 'entity', 'name')), 'vhintan');
% no software entity names a class (T22)
for k = 1:numel(out.migrated)
    verifyFalse(testCase, contains(jsonencode(out.migrated{k}.toStruct()), 'ndi.daq.system.mfdaq'));
end
end

function testTheV1SystemClassIsHeldForTheMigrationAndNeverWritten(testCase)
% a sync mapping endpoint's v1 objectclass is checked against its rig's v1
% daqsystem class (did2.convert.epochMint syncEndpointReference); a stated
% rig keeps no software entity, so the migration holds that class on its
% rig plan (statedRigRows system_class) and writes it nowhere ([tenets T21
% and T22]: a document never stores a code class name). Without it every B
% mapping was withheld ("objectclass is not the system's class") and carried
% with a syncgraph_id naming the syncgraph that is not kept (DID-matlab corpus
% run 48918330221: 2,484 orphans).
out = runJ(intanRig());
rows = did2.convert.statedRigRows(out, {});
assertTrue(testCase, isfield(rows, 'system_class'));
r = rows(strcmp({rows.device_id}, 'sys_intan'));
assertNumElements(testCase, r, 1);
verifyEqual(testCase, r.system_class, 'ndi.daq.system.mfdaq');
for k = 1:numel(out.migrated)
    verifyFalse(testCase, contains(jsonencode(out.migrated{k}.toStruct()), 'ndi.daq.system.mfdaq'), ...
        'the v1 class is held, never written');
end
end

function testEachV1IdGoesToItsFormatAssertion(testCase)
out = runJ(intanRig());
nav = byId(out, 'nav_intan');
rdr = byId(out, 'rdr_intan');
assertNotEmpty(testCase, nav, 'the navigator''s id is kept');
assertNotEmpty(testCase, rdr, 'the reader''s id is kept');
verifyTrue(testCase, startsWith(did2.unittest.helpers.classKey(nav), 'assertion'), ...
    'an assertion (its class key names its value kind, e.g. assertion+term)');
verifyEqual(testCase, depVal(nav, 'entity_id'), 'sys_intan');
verifyTrue(testCase, contains(jsonencode(nav.toStruct()), 'VH-Lab channel grouping format'), ...
    'the navigator''s id is its probe-map file''s format assertion');
verifyTrue(testCase, contains(jsonencode(rdr.toStruct()), 'Intan RHD format'), ...
    'the reader''s id is the recorded-data format assertion');
% the other kinds take new ids, about the same device
n = 0;
for k = 1:numel(out.migrated)
    b = out.migrated{k};
    if startsWith(did2.unittest.helpers.classKey(b), 'assertion') && strcmp(depVal(b, 'entity_id'), 'sys_intan')
        n = n + 1;
    end
end
verifyEqual(testCase, n, 4, 'one assertion per kind of epoch file');
end

function testAMetadataReaderIdGoesToTheFileItReads(testCase)
out = runJ(visRig());
verifyTrue(testCase, contains(jsonencode(byId(out, 'md_vis').toStruct()), 'NewStim stimulus record MAT layout'));
verifyTrue(testCase, contains(jsonencode(byId(out, 'rdr_vis').toStruct()), 'sonpy'), ...
    'the reader''s id is the Spike2 file''s');
verifyTrue(testCase, contains(jsonencode(byId(out, 'nav_vis').toStruct()), 'VH-Lab stimulus trigger times format'), ...
    'the navigator''s probe map file is stimtimes.txt');
end

% ===================== the sync rules ======================================

function testFilefindBecomesOneDeviceRelation(testCase)
out = runJ([intanRig(), visRig(), {filefindRule()}]);
rel = byId(out, 'rule_filefind');
assertNotEmpty(testCase, rel, 'the rule''s id is its relation''s');
verifyEqual(testCase, did2.unittest.helpers.classKey(rel), 'directed_relation');
verifyEqual(testCase, depVal(rel, 'child_id'), 'sys_intan');
verifyEqual(testCase, depVal(rel, 'parent_id'), 'sys_vis');
txt = jsonencode(rel.toStruct());
verifyTrue(testCase, contains(txt, 'EMPTY:0000440'));
verifyTrue(testCase, contains(txt, 'EMPTY:0000558'));
verifyTrue(testCase, contains(txt, 'EMPTY:0000431'));
verifyFalse(testCase, contains(txt, 'vhintan_intan2spike2time'), 'the file name is not stored');
verifyEqual(testCase, countClass(out, 'clock_alignment_configuration'), 0);
end

function testAFilefindRulesFileNameIsRebuiltBesideItsFileRole(testCase)
% [rig clock alignment shape] (2) (Jess Haley, 2026-12-11): "the file name is
% not stored, since NDI finds the file among the child rig's epoch files by
% its format term", so the round trip rebuilds syncfilename from the pattern
% of the Intan rig's "linear clock mapping text format" file kind. Since [rig
% file kinds state their role] (Jess Haley, 2026-12-27) that format
% assertion holds a second condition, its "epoch file role"; on V2 901937b7
% the inverse read only an assertion with one condition, and every filefind
% rule lost its syncfilename (test-corpus run 52714245582: B 13, 20211116 1).
bodies = [intanRig(), visRig(), {filefindRule()}];
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
out = runJ(bodies);
clock = {};
for k = 1:numel(out.migrated)
    txt = jsonencode(out.migrated{k}.toStruct());
    if contains(txt, 'EMPTY:0000548') && contains(txt, 'EMPTY:0000555')
        clock{end+1} = txt; %#ok<AGROW>
    end
end
assertNumElements(testCase, clock, 1, 'premise: one clock file kind, on the Intan rig');
assertTrue(testCase, contains(clock{1}, 'EDAM:data_1352') && contains(clock{1}, 'EMPTY:0000600'), ...
    'premise: the kind states its pattern and its role');
r = did2.convert.roundtrip.wholeBatch(bodies, out);
% premise: the rule is compared (no reason not to compare it names its class)
for f = {'changed_by_class', 'no_inverse_by_class', 'became_nothing_by_class', ...
        'without_row_by_class', 'still_quarantined_by_class'}
    assertFalse(testCase, isfield(r, f{1}) && isstruct(r.(f{1})) && isfield(r.(f{1}), 'syncrule'), ...
        ['premise: the syncrule is compared, not counted in ' f{1}]);
end
rows = r.lost_by_class_path;
verifyFalse(testCase, ~isempty(rows) && any(strcmp({rows.class_name}, 'syncrule') ...
    & strcmp({rows.path}, 'syncrule.parameters.syncfilename')), ...
    'the filefind rule''s syncfilename is rebuilt');
lostHere = {};
for k = 1:numel(r.failures)
    if strcmp(r.failures(k).source_id, 'rule_filefind')
        lostHere = [lostHere, reshape(cellstr(r.failures(k).lost), 1, [])]; %#ok<AGROW>
    end
end
verifyFalse(testCase, any(strcmp(lostHere, 'syncrule.parameters.syncfilename')), ...
    strjoin(lostHere, ', '));
end

function testFilematchRelatesEveryPairOfDevices(testCase)
out = runJ([intanRig(), visRig(), spike2Rig(), {filematchRule()}]);
rels = {};
for k = 1:numel(out.migrated)
    b = out.migrated{k};
    if strcmp(did2.unittest.helpers.classKey(b), 'directed_relation') ...
            && contains(jsonencode(b.toStruct()), 'EMPTY:0000557')
        rels{end+1} = b; %#ok<AGROW>
    end
end
verifyNumElements(testCase, rels, 3, 'three devices, three pairs');
first = byId(out, 'rule_filematch');
assertNotEmpty(testCase, first, 'the rule''s id goes to its first pair');
% the child is the device whose name sorts first: vhintan < vhspike2 < vhvis_spike2
verifyEqual(testCase, depVal(first, 'child_id'), 'sys_intan');
verifyEqual(testCase, depVal(first, 'parent_id'), 'sys_spike2');
end

function testTheSyncgraphIsLeftForTheClockPass(testCase)
g = struct('document_class', struct('class_name', 'syncgraph'), ...
    'depends_on', struct('name', 'syncrule_id_1', 'value', 'rule_filematch'), ...
    'base', struct('id', 'graph_1', 'session_id', 'sess_1', 'name', '', ...
        'datestamp', '2024-06-01T12:00:00.000Z'), ...
    'syncgraph', struct('ndi_syncgraph_class', 'ndi.time.syncgraph'));
out = runJ({g});
verifyEqual(testCase, countClass(out, 'clock_alignment_policy'), 0);
verifyEqual(testCase, countClass(out, 'syncgraph'), 1, 'passed through, for the clock pass');
r = did2.convert.resolveClockAlignment(out, 'Validate', false);
verifyEqual(testCase, countClass(r, 'syncgraph'), 0, 'the clock pass lists it as not migrated');
verifyTrue(testCase, any(strcmp({r.not_migrated.id}, 'graph_1')));
end

function testAClockMappingNamesItsDeviceRelationAndPowers(testCase)
out = runJ([intanRig(), visRig(), spike2Rig(), {filematchRule(), mapping()}]);
ca = byId(out, 'map_1');
assertNotEmpty(testCase, ca);
verifyEqual(testCase, did2.unittest.helpers.classKey(ca), 'clock_alignment');
% the pair vhspike2 / vhvis_spike2: not the rule's first pair, so a derived id
rel = byId(out, depVal(ca, 'device_alignment_id'));
assertNotEmpty(testCase, rel, 'device_alignment_id names a relation of the batch');
verifyEqual(testCase, depVal(rel, 'child_id'), 'sys_spike2');
verifyEqual(testCase, depVal(rel, 'parent_id'), 'sys_vis');
verifyEmpty(testCase, depVal(ca, 'clock_alignment_configuration_id'));
verifyEmpty(testCase, depVal(ca, 'clock_alignment_policy_id'));
c = did2.unittest.helpers.valueCell(ca).coefficients;
verifyNumElements(testCase, c, 2);
p = arrayfun(@(e) double(e.power), c);
v = arrayfun(@(e) double(e.numeric), c);
verifyEqual(testCase, v(p == 1), 1, 'slope');
verifyEqual(testCase, v(p == 0), 0, 'intercept');
% [clock shift is in om:second-Time] (did_v2_go_forward_class_audit.md): the intercept
% is in om:second-Time; the slope has no unit
icpt = c(p == 0);
verifyEqual(testCase, char(icpt.unit.node), 'om:second-Time', 'the intercept''s unit');
txt = jsonencode(ca.toStruct());
verifyTrue(testCase, contains(txt, 'STATO:0000656') && contains(txt, 'STATO:0000657'));
verifyFalse(testCase, contains(txt, '"cost"'), '[field meanings batch 2] (3): no cost');
end

% ===================== the round trip of a stated rig ======================

function testARigsClassNamesAndPatternSpellingsAreAcceptedLosses(testCase)
% [tenets T21 and T22] (T22, "A document never stores a code class name") and
% [DAQ setup is statements about the rig] ("stores no class name as data"):
% the navigator's probe-map class and the metadata reader's class are not
% stored. [one defined file pattern syntax] ("v2 stores a rig's file name
% patterns in one defined syntax, not v1's MATLAB-dialect strings") and
% [epochs are equal stems]: the v1 pattern spellings are not stored either,
% their proof being the corpus file and epoch set check. The whole-batch
% round trip lists all of them as accepted losses, and the per-path counter
% counts none of them as lost.
bodies = [intanRig(), visRig(), spike2Rig()];
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
r = did2.convert.roundtrip.wholeBatch(bodies, runJ(bodies));
acc = r.accepted_losses;
checks = {'filenavigator.epochprobemap_class', '[tenets T21 and T22]', 3; ...
    'daqmetadatareader.ndi_daqmetadatareader_class', '[tenets T21 and T22]', 1; ...
    'filenavigator.fileparameters', '[one defined file pattern syntax]', 3; ...
    'filenavigator.epochprobemap_fileparameters', '[epochs are equal stems]', 3; ...
    'daqmetadatareader.tab_separated_file_parameter', '[one defined file pattern syntax]', 1};
for c = 1:size(checks, 1)
    hit = strcmp({acc.path}, checks{c, 1});
    verifyEqual(testCase, nnz(hit), checks{c, 3}, [checks{c, 1} ' is an accepted loss for each source']);
    verifyTrue(testCase, all(contains({acc(hit).decision}, checks{c, 2})), checks{c, 1});
end
rows = r.lost_by_class_path;
for c = 1:size(checks, 1)
    verifyFalse(testCase, ~isempty(rows) && any(strcmp({rows.path}, checks{c, 1})), ...
        [checks{c, 1} ': an accepted loss is not counted as lost']);
end
if ~isempty(rows)
    verifyEqual(testCase, sum([rows.count]), sum(cellfun(@numel, {r.failures.lost})), ...
        'the counter and the (uncapped here) failure sample agree');
end
end

function testAClockMappingNamingAnotherPairsRuleIsAnAcceptedLoss(testCase)
% [a clock mapping points at its own device pair] (Jess Haley, 2026-12-12): B's
% mappings name the filefind rule (vhintan, vhvis_spike2) while relating
% vhspike2 and vhvis_spike2; the alignment names its own pair's relation, so
% the rebuilt syncrule_id is that relation's id, an accepted loss.
m = mapping();
m.depends_on(2).value = 'rule_filefind';
bodies = [intanRig(), visRig(), spike2Rig(), {filefindRule(), filematchRule(), m}];
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
r = did2.convert.roundtrip.wholeBatch(bodies, runJ(bodies));
acc = r.accepted_losses;
hit = strcmp({acc.source_id}, 'map_1') & strcmp({acc.path}, 'depends_on(2).value');
verifyEqual(testCase, nnz(hit), 1, 'the rebuilt rule id is accepted once');
verifyTrue(testCase, all(contains({acc(hit).decision}, '[a clock mapping points at its own device pair]')));
% a rule the batch does not hold cannot be shown to relate another pair: lost
m.depends_on(2).value = 'rule_not_in_batch';
bodies{end} = jsondecode(jsonencode(m));
out = runJ(bodies);
assertEqual(testCase, did2.unittest.helpers.classKey(byId(out, 'map_1')), 'clock_alignment', ...
    'premise: the mapping still folds into its pair''s clock alignment');
r = did2.convert.roundtrip.wholeBatch(bodies, out);
acc = r.accepted_losses;
verifyFalse(testCase, any(strcmp({acc.source_id}, 'map_1') & strcmp({acc.path}, 'depends_on(2).value')), ...
    'not accepted when the v1 rule''s relation is not in the batch');
rows = r.lost_by_class_path;
verifyTrue(testCase, any(strcmp({rows.class_name}, 'syncrule_mapping') ...
    & strcmp({rows.path}, 'depends_on(2).value')), 'it is counted as lost');
end

% ===================== a clock fact has one home ===========================
% VH-Lab/DID-matlab#707; did-schema did_v2_go_forward_class_audit.md, Jess
% Haley, 2026-12-19 [a clock fact has one home]: "A shared-recording-file
% alignment between two devices is stated once, by the "temporally aligned
% with" relation and its method term (identical clocks follow from the
% method's meaning); migration writes no `clock_alignment` for it. A
% synchronization-file alignment keeps its measured shift and scale in one
% `clock_alignment` document". In the corpora: B's 2,484 mappings are all
% identity mappings between vhspike2 and vhvis_spike2 (shared file); Soph's
% 348 are all measured mappings between vhintan and vhvis_spike2 (sync file).

function testASharedFileAlignmentIsStatedByItsRelationAlone(testCase)
out = runJ([intanRig(), visRig(), spike2Rig(), {filematchRule(), mapping()}]);
assertEqual(testCase, did2.unittest.helpers.classKey(byId(out, 'map_1')), 'clock_alignment', ...
    'premise: the mapping (its epoch edges stamped, as epochMint stamps them) folds into a clock alignment');
relId = depVal(byId(out, 'map_1'), 'device_alignment_id');
r = did2.convert.resolveClockAlignment(out, 'Validate', false);
% the counters first, so a failure below says which step did not happen
rep = r.clock_alignment_fold;
verifyEqual(testCase, rep.clock_alignments_seen, 1);
verifyEqual(testCase, rep.clock_alignments_relation_not_found, 0);
verifyEqual(testCase, rep.clock_alignments_shared_file_kept_not_identity, 0);
verifyEqual(testCase, rep.clock_alignments_shared_file_not_migrated, 1);
verifyEmpty(testCase, byId(r, 'map_1'), 'no clock_alignment for a shared recording file alignment');
verifyEqual(testCase, countClass(r, 'clock_alignment'), 0);
verifyNotEmpty(testCase, byId(r, relId), 'the device relation that states it stays');
verifyTrue(testCase, contains(jsonencode(byId(r, relId).toStruct()), 'EMPTY:0000557'));
assertTrue(testCase, isfield(r, 'not_migrated') && ~isempty(r.not_migrated), ...
    'the clock pass listed nothing as not migrated');
hit = strcmp({r.not_migrated.id}, 'map_1');
assertEqual(testCase, nnz(hit), 1, 'the v1 mapping is listed as not migrated');
verifyEqual(testCase, r.not_migrated(hit).class_name, 'syncrule_mapping');
verifyTrue(testCase, contains(r.not_migrated(hit).decision, '[a clock fact has one home]'));
end

function testASynchronizationFileAlignmentKeepsItsMeasuredShift(testCase)
% as Soph's: vhintan to vhvis_spike2 from the synchronization file, the v1
% mapping naming the filefind rule; the pair also has a filematch relation
% (a v1 filematch rule relates every pair), which does not make it shared
m = mappingBetween('vhintan', 'vhvis_spike2', [1.00000241750492 -4.33176506573082], 'rule_filefind');
out = runJ([intanRig(), visRig(), spike2Rig(), {filefindRule(), filematchRule(), m}]);
r = did2.convert.resolveClockAlignment(out, 'Validate', false);
ca = byId(r, 'map_1');
assertNotEmpty(testCase, ca, 'the measured alignment stays');
verifyEqual(testCase, did2.unittest.helpers.classKey(ca), 'clock_alignment');
verifyEqual(testCase, depVal(ca, 'device_alignment_id'), 'rule_filefind', ...
    'it names the synchronization file relation');
c = did2.unittest.helpers.valueCell(ca).coefficients;
p = arrayfun(@(e) double(e.power), c);
v = arrayfun(@(e) double(e.numeric), c);
verifyEqual(testCase, v(p == 1), 1.00000241750492, 'the measured scale');
verifyEqual(testCase, v(p == 0), -4.33176506573082, 'the measured shift');
verifyFalse(testCase, isfield(r, 'not_migrated') && ~isempty(r.not_migrated) ...
    && any(strcmp({r.not_migrated.id}, 'map_1')));
rep = r.clock_alignment_fold;
verifyEqual(testCase, rep.clock_alignments_seen, 1);
verifyEqual(testCase, rep.clock_alignments_shared_file_not_migrated, 0);
end

function testAMeasuredShiftOnASharedFilePairIsNeverDropped(testCase)
% a v1 filematch rule writes only the identity; a mapping on a shared file
% pair that is not the identity was measured some other way, and is kept
m = mappingBetween('vhspike2', 'vhvis_spike2', [1 0.25], 'rule_filematch');
out = runJ([intanRig(), visRig(), spike2Rig(), {filematchRule(), m}]);
r = did2.convert.resolveClockAlignment(out, 'Validate', false);
verifyNotEmpty(testCase, byId(r, 'map_1'), 'a measured shift is kept');
verifyEqual(testCase, r.clock_alignment_fold.clock_alignments_shared_file_kept_not_identity, 1);
verifyEqual(testCase, r.clock_alignment_fold.clock_alignments_shared_file_not_migrated, 0);
end

function testASharedFileMappingsIdIsAnAcceptedLoss(testCase)
% the whole-batch round trip lists the mapping as NOT MIGRATED BY A
% DECISION and its id as an accepted loss ([a rebuilt document may lose its
% id]), not as lost
bodies = [intanRig(), visRig(), spike2Rig(), {filematchRule(), mapping()}];
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
r = did2.convert.roundtrip.wholeBatch(bodies, ...
    did2.convert.resolveClockAlignment(runJ(bodies), 'Validate', false));
acc = r.accepted_losses;
hit = strcmp({acc.source_id}, 'map_1');
verifyGreaterThanOrEqual(testCase, nnz(hit), 1, 'the mapping''s id is an accepted loss');
verifyTrue(testCase, all(contains({acc(hit).decision}, '[a clock fact has one home]')));
verifyFalse(testCase, any(strcmp(r.ids_lost_ids, 'map_1')), 'its id is not counted as lost');
verifyEqual(testCase, r.sources_not_migrated_by_decision, 1);
end

% [a measured alignment is stored in one direction] (VH-Lab/DID-matlab#707;
% Jess Haley, 2026-12-19): "a measured alignment is stored once, in the
% direction its synchronization file states (daqsystem1 -> daqsystem2); the
% reverse is not migrated and its v1 id is an accepted loss under [a rebuilt
% document may lose its id]; NDI inverts when it needs the other direction".

function testTheReverseOfAMeasuredAlignmentIsNotMigrated(testCase)
[bodies, times] = measuredPair([1.00000241750492 -4.33176506573082], []);
r = resolveWithTimes(bodies, times);
rep = r.clock_alignment_fold;
verifyEqual(testCase, rep.clock_alignments_sync_file_seen, 2, 'the denominator');
verifyEqual(testCase, rep.clock_alignments_reverse_not_migrated, 1);
verifyEqual(testCase, rep.clock_alignments_reverse_kept, 0);
fwd = byId(r, 'map_f');
assertNotEmpty(testCase, fwd, 'the direction the file states (vhintan -> vhvis_spike2) stays');
verifyEqual(testCase, did2.unittest.helpers.classKey(fwd), 'clock_alignment');
verifyEmpty(testCase, byId(r, 'map_r'), 'the reverse is not migrated');
assertTrue(testCase, isfield(r, 'not_migrated') && ~isempty(r.not_migrated));
hit = strcmp({r.not_migrated.id}, 'map_r');
assertEqual(testCase, nnz(hit), 1);
verifyTrue(testCase, contains(r.not_migrated(hit).decision, ...
    '[a measured alignment is stored in one direction]'));
% the round trip credits the id to this decision, not to the shared file one
w = did2.convert.roundtrip.wholeBatch(cellfun(@(b) jsondecode(jsonencode(b)), bodies, ...
    'UniformOutput', false), r);
acc = w.accepted_losses;
h = strcmp({acc.source_id}, 'map_r');
verifyGreaterThanOrEqual(testCase, nnz(h), 1, 'the reverse''s id is an accepted loss');
verifyTrue(testCase, all(contains({acc(h).decision}, '[a measured alignment is stored in one direction]')));
verifyFalse(testCase, any(strcmp(w.ids_lost_ids, 'map_r')));
end

function testAReverseThatIsNotTheExactInverseIsKept(testCase)
% a measured value is never dropped: a reverse that does not map back what
% its forward maps is kept, and counted
[bodies, times] = measuredPair([1.00000241750492 -4.33176506573082], [0.99999758, 4.3317 + 1e-3]);
r = resolveWithTimes(bodies, times);
rep = r.clock_alignment_fold;
verifyEqual(testCase, rep.clock_alignments_sync_file_seen, 2);
verifyEqual(testCase, rep.clock_alignments_reverse_not_migrated, 0);
verifyEqual(testCase, rep.clock_alignments_reverse_kept, 1);
verifyNotEmpty(testCase, byId(r, 'map_f'));
verifyNotEmpty(testCase, byId(r, 'map_r'), 'the reverse is kept');
end

function testAReverseWithNoForwardIsKept(testCase)
[bodies, times] = measuredPair([1.00000241750492 -4.33176506573082], []);
bodies = bodies(~cellfun(@(b) strcmp(b.base.id, 'map_f'), bodies));
r = resolveWithTimes(bodies, times);
verifyEqual(testCase, r.clock_alignment_fold.clock_alignments_reverse_kept, 1);
verifyNotEmpty(testCase, byId(r, 'map_r'), 'a lone reverse is the only statement of the fact');
end

function testTheClockPassOverNothingReportsZero(testCase)
% A pass over nothing reports that it ran with a zero denominator, not a
% silent skip (did2.convert.resolveClockAlignment). Moved from
% testClockAlignmentFold, whose other tests were of the configuration and
% policy folds ([configuration shape removed], Jess Haley, 2026-12-15).
result = struct('migrated', {{}}, 'summary', struct('total', 0));
out = did2.convert.resolveClockAlignment(result, 'Validate', false);
verifyTrue(testCase, out.clock_alignment_fold.ran);
verifyEqual(testCase, out.clock_alignment_fold.syncgraphs_seen, 0);
end

function testTheClockPassRefusesAnotherTarget(testCase)
% V_eta (did_v2) is the only migration target; another is an argument error
% (moved from testClockAlignmentFold, as above)
result = struct('migrated', {{}}, 'summary', struct('total', 0));
verifyError(testCase, @() did2.convert.resolveClockAlignment(result, ...
    'TargetVersion', 'V_none'), 'MATLAB:validators:mustBeMember');
end

% ===================== fixtures (the corpora's rigs, B/Dab/Soph) ============

function testNDIsExampleSessionPatternsHaveTheirFormats(testCase)
% NDI's own Intan example session (no corpus holds it) names its files
% `#.rhd` and `#.epochprobemap.ndi`: the Intan RHD format ([Intan RHD format
% term]) and the NDI epoch probe map format ([PRED rigs settled] (1)).
% Proposed (not decided): did2.convert.rigFileFormat says so.
[t, found] = did2.convert.rigFileFormat('#.rhd', '');
verifyTrue(testCase, found);
verifyEqual(testCase, t.node, 'EMPTY:0000549');
[t, found] = did2.convert.rigFileFormat('#.epochprobemap.ndi', '');
verifyTrue(testCase, found);
verifyEqual(testCase, t.node, 'EMPTY:0000552');
[~, ok] = did2.convert.rigfiles.translate('#.rhd', 'ndi.file.navigator');
verifyTrue(testCase, ok, 'the pattern has no rig file pattern');
[~, found] = did2.convert.rigFileFormat('#.abc', '');
verifyFalse(testCase, found, 'an unknown kind has no term');
end

function c = intanRig()
c = {navigator('nav_intan', 'ndi.file.navigator.epochdir', ...
        '{ ''reference.txt'', ''.*\.rhd\>'', ''vhintan_channelgrouping.txt'', ''vhintan_intan2spike2time.txt'' }', ...
        '{ ''vhintan_channelgrouping.txt'' }'), ...
    reader('rdr_intan', 'ndi.daq.reader.mfdaq.intan'), ...
    daqsystem('sys_intan', 'vhintan', 'nav_intan', 'rdr_intan', {})};
end

function c = visRig()
md = struct('document_class', struct('class_name', 'daqmetadatareader'), ...
    'base', base('md_vis'), ...
    'daqmetadatareader', struct('ndi_daqmetadatareader_class', 'ndi.daq.metadatareader.NewStimStims', ...
        'tab_separated_file_parameter', 'stims.mat'));
c = {navigator('nav_vis', 'ndi.file.navigator.epochdir', ...
        '{ ''reference.txt'', ''stimtimes.txt'', ''verticalblanking.txt'', ''stims.mat'', ''spike2data.smr'' }', ...
        '{ ''stimtimes.txt'' }'), ...
    reader('rdr_vis', 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2'), md, ...
    daqsystem('sys_vis', 'vhvis_spike2', 'nav_vis', 'rdr_vis', {'md_vis'})};
end

function c = spike2Rig()
c = {navigator('nav_spike2', 'ndi.file.navigator.epochdir', ...
        '{ ''reference.txt'', ''.*\.smr\>'', ''vhspike2_channelgrouping.txt'' }', ...
        '{ ''vhspike2_channelgrouping.txt'' }'), ...
    reader('rdr_spike2', 'ndi.daq.reader.mfdaq.cedspike2'), ...
    daqsystem('sys_spike2', 'vhspike2', 'nav_spike2', 'rdr_spike2', {})};
end

function b = base(id)
b = struct('id', id, 'session_id', 'sess_1', 'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
end

function v1 = navigator(id, cls, patterns, probemap)
v1 = struct('document_class', struct('class_name', 'filenavigator'), 'base', base(id), ...
    'filenavigator', struct('ndi_filenavigator_class', cls, 'fileparameters', patterns, ...
        'epochprobemap_class', 'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', ...
        'epochprobemap_fileparameters', probemap));
end

function v1 = reader(id, cls)
v1 = struct('document_class', struct('class_name', 'daqreader'), 'base', base(id), ...
    'daqreader', struct('ndi_daqreader_class', cls));
end

function v1 = daqsystem(id, name, navId, readerId, mdIds)
names = {'filenavigator_id', 'daqreader_id', 'daqmetadatareader_id'};
values = {navId, readerId, ''};
for k = 1:numel(mdIds)
    names{end+1} = sprintf('daqmetadatareader_id_%d', k); %#ok<AGROW>
    values{end+1} = mdIds{k}; %#ok<AGROW>
end
b = base(id);
b.name = name;
v1 = struct('document_class', struct('class_name', 'daqsystem'), ...
    'depends_on', struct('name', names, 'value', values), 'base', b, ...
    'daqsystem', struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq'));
end

function v1 = filefindRule()
v1 = rule('rule_filefind', 'ndi.time.syncrule.filefind', struct('number_fullpath_matches', 1, ...
    'syncfilename', 'vhintan_intan2spike2time.txt', 'daqsystem1', 'vhintan', ...
    'daqsystem2', 'vhvis_spike2'));
end

function v1 = filematchRule()
v1 = rule('rule_filematch', 'ndi.time.syncrule.filematch', struct('number_fullpath_matches', 2));
end

function v1 = rule(id, cls, params)
v1 = struct('document_class', struct('class_name', 'syncrule'), ...
    'depends_on', struct('name', {}, 'value', {}), 'base', base(id), ...
    'syncrule', struct('ndi_syncrule_class', cls, 'parameters', params));
end

function v1 = mapping()
% as the corpora's: an identity mapping between the two Spike2 rigs (B, Dab);
% the epoch and time edges are what epochMint stamps before it folds one
names = {'syncgraph_id', 'syncrule_id', 'epoch_id_1', 'epoch_id_2', ...
    'time_reference_id_1', 'time_reference_id_2'};
values = {'graph_1', 'rule_filematch', 'epochdoc_a', 'epochdoc_b', 'tref_a', 'tref_b'};
node = @(name) struct('epoch_id', 't00001', 'epoch_session_id', 'sess_1', ...
    'epochprobemap', '', 'epoch_clock', 'dev_local_time', 't0_t1', [0 100], ...
    'objectname', name, 'objectclass', 'ndi.daq.system.mfdaq');
v1 = struct('document_class', struct('class_name', 'syncrule_mapping'), ...
    'depends_on', struct('name', names, 'value', values), 'base', base('map_1'), ...
    'syncrule_mapping', struct('cost', 1, 'mapping', [1 0], ...
        'epochnode_a', node('vhspike2'), 'epochnode_b', node('vhvis_spike2')));
end

function v1 = mappingBetween(nameA, nameB, coeffs, ruleId)
% a mapping() between the systems NAMEA and NAMEB, with mapping COEFFS
% ([scale shift]) and the v1 syncrule_id RULEID
v1 = mapping();
v1.syncrule_mapping.mapping = coeffs;
v1.syncrule_mapping.epochnode_a.objectname = nameA;
v1.syncrule_mapping.epochnode_b.objectname = nameB;
v1.depends_on(2).value = ruleId;
end

function [bodies, times] = measuredPair(fwd, rev)
% Soph's shape: the two rigs' times on one epoch (owned by their devices,
% sys_intan and sys_vis, as did2.convert.epochTime writes them), a forward
% v1 mapping vhintan -> vhvis_spike2 with FWD ([scale shift]) and its
% reverse with REV ([] for the exact inverse), both naming the filefind rule
% (v1 recorded the last rule for every mapping)
tA = did2.convert.epochTime('epochdoc_a', 'dev_local_time', 0, 100, ...
    'Owner', 'sys_intan', 'SessionId', 'sess_1');
tB = did2.convert.epochTime('epochdoc_a', 'dev_local_time', 0, 100, ...
    'Owner', 'sys_vis', 'SessionId', 'sess_1');
if isa(tA, 'did2.document'); tA = tA.toStruct(); end
if isa(tB, 'did2.document'); tB = tB.toStruct(); end
times = {tA, tB};
if isempty(rev)
    rev = [1 / fwd(1), -fwd(2) / fwd(1)];
end
f = mappingBetween('vhintan', 'vhvis_spike2', fwd, 'rule_filefind');
f.base.id = 'map_f';
f.depends_on(5).value = did2.document.idOf(tA);
f.depends_on(6).value = did2.document.idOf(tB);
b = mappingBetween('vhvis_spike2', 'vhintan', rev, 'rule_filefind');
b.base.id = 'map_r';
b.depends_on(5).value = did2.document.idOf(tB);
b.depends_on(6).value = did2.document.idOf(tA);
bodies = [intanRig(), visRig(), spike2Rig(), {filefindRule(), filematchRule(), f, b}];
end

function r = resolveWithTimes(bodies, times)
% pass 1, the two epoch times added (epochMint writes them on a corpus run),
% then the clock pass
out = runJ(bodies);
for k = 1:numel(times)
    out.migrated{end+1} = did2.document.fromStruct(times{k});
end
r = did2.convert.resolveClockAlignment(out, 'Validate', false);
end

% ===================== helpers =============================================

function out = runJ(v1)
if ~iscell(v1); v1 = {v1}; end
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function d = byId(out, id)
d = [];
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), char(id))
        d = out.migrated{k};
        return;
    end
end
end

function n = countClass(out, className)
n = 0;
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), className)
        n = n + 1;
    end
end
end

function v = blockField(doc, block, name)
v = '';
b = did2.document.blockOf(doc.toStruct(), block);
if isstruct(b) && isfield(b, name)
    v = b.(name);
end
end

function v = depVal(doc, name)
v = '';
s = doc.toStruct();
if ~isfield(s, 'depends_on') || isempty(s.depends_on)
    return;
end
deps = s.depends_on;
if iscell(deps); deps = [deps{:}]; end
for k = 1:numel(deps)
    if isfield(deps(k), 'name') && strcmp(char(deps(k).name), name)
        for f = {'value', 'document_id', 'id'}
            if isfield(deps(k), f{1}) && ~isempty(deps(k).(f{1}))
                v = char(deps(k).(f{1}));
                return;
            end
        end
    end
end
end
