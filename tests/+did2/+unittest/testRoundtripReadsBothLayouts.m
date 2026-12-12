function tests = testRoundtripReadsBothLayouts
%TESTROUNDTRIPREADSBOTHLAYOUTS The round-trip inverses read a migration's
%   documents the same way in the nested layout and in the flat one.
%
%   Flat-layout step 1, siblings first (Waltham-Data-Science/did-schema#414;
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-11-30 [flat document layout is the target]; 2026-12-01 [no
%   nested v2; layout switch is temporary]; 2026-12-02 [a quantity cell is
%   named for its kind]; 2026-12-03 [no kind value alias]). Each fixture is a
%   v1 document in the shape NDI's writer gives it (copied from
%   testRawV1RoundTripDaq, testRawV1RoundTripTreatment and
%   testRawV1RoundTripTuning, which say where each shape comes from). It is
%   migrated on the loaded schema (nested; did-schema `main` has no "layout"
%   key), and its round trip (did2.convert.roundtrip.check) is taken twice:
%     - NESTED: on the documents as emitted;
%     - FLAT: on the same documents in the flat layout
%       (did2.unittest.helpers.flatDocument), with the shared schema switched
%       to a flat copy with kind cells (did2.unittest.helpers.flatLayoutSchema).
%   The tests check that
%     - every fixture migrates and its nested round trip inspects something;
%     - no flat document keeps a `base` block (a document stamped did_v1
%       excepted: it stays nested), and each validates on the flat schema
%       exactly when its nested form validates on the loaded one, refused by
%       the same rule when both are, a document whose run report lists gaps
%       excepted (those rows name nested paths; counted and printed) (the
%       migration here runs with
%       'Validate', false, as testRawV1RoundTrip* do, so a nested document
%       may be one its writer's shape leaves invalid);
%     - the two round trips report the same thing: carried or not, the
%       number of fields inspected, and the same paths matched, not set,
%       restated, equivalent, exempt, lost, invented and unplaced;
%     - did2.convert.entities.freshBase reads a source's session in either
%       layout.
%   The inverses this exercises read through +roundtrip/private kindCellOf,
%   ownBlockOf and baseBlockOf, rebuildBase and did2.document.blockOf, and
%   the time view (did2.convert.roundtrip.timeReferenceView) reads a flat
%   time. The denominator (fixtures, and documents per layout) is printed
%   first.
%
%   Run with:  results = runtests('did2.unittest.testRoundtripReadsBothLayouts');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 roundtrip read-both tests');
% the configuration shape: this file's v1 rigs are fixtures whose file kinds
% have no decided format term, so on a schema that retires the
% configuration classes ([DAQ setup is statements about the rig], [clock
% alignment setup is statements about the rigs], Jess Haley, 2026-12-10)
% they are not stated; it is tested on a schema that keeps them
% (did2.unittest.helpers.useConfigurationSchema), as testStatedRigs tests
% the stated shape
did2.unittest.helpers.useConfigurationSchema(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nested = did2.schema.cache.shared();
% the fixtures' migrations and both round trips are one run for the session
% ledger (did2.convert.sessionLedger 'pass'): where membership is stated a
% document's session is the one its migration noted, and a later fixture's
% v1_to_v2 call must not forget it before the flat round trip reads it
asPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
fx = fixtures();
n = size(fx, 1);
C = struct();
C.label = reshape(fx(:, 1), 1, []);
C.converted = reshape(fx(:, 3), 1, []);
C.out = cell(1, n);
C.docs = cell(1, n);
C.nested = cell(1, n);
C.flatDocs = cell(1, n);
C.flat = cell(1, n);
C.nestedValid = cell(1, n);
C.nestedGaps = cell(1, n);
nDocs = 0;
for k = 1:n
    try
        out = did2.convert.v1_to_v2({fx{k, 2}}, 'Validate', false, 'TargetVersion', 'did_v2');
        C.out{k} = out;
        C.docs{k} = cellfun(@structOf, out.migrated, 'UniformOutput', false);
        nDocs = nDocs + numel(C.docs{k});
        C.nestedValid{k} = cellfun(@(d) validationOf(nested, d), C.docs{k}, ...
            'UniformOutput', false);
        C.nestedGaps{k} = cellfun(@(d) did2.schema.reportedGaps(d), C.docs{k}, ...
            'UniformOutput', false);
        C.nested{k} = did2.convert.roundtrip.check(fx{k, 2}, C.docs{k});
    catch err
        C.nested{k} = err;
    end
end
[~, flat] = did2.unittest.helpers.flatLayoutSchema(testCase, 'KindCells', true);
testCase.TestData.flatCache = flat;
testCase.TestData.nestedCache = nested;
for k = 1:n
    if isempty(C.docs{k})
        continue;
    end
    try
        C.flatDocs{k} = cellfun(@(d) did2.unittest.helpers.flatDocument(d, flat), ...
            C.docs{k}, 'UniformOutput', false);
        C.flat{k} = did2.convert.roundtrip.check(fx{k, 2}, C.flatDocs{k});
    catch err
        C.flat{k} = err;
    end
end
testCase.TestData.C = C;
fprintf(['testRoundtripReadsBothLayouts: %d fixture(s) (%d expected converted), ' ...
    '%d migrated document(s) in each layout\n'], n, sum([fx{:, 3}]), nDocs);
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the fixtures migrate ===================================

function testEveryFixtureMigratesAndRoundTripsNested(testCase)
C = testCase.TestData.C;
verifyNotEmpty(testCase, C.label, 'no fixture: nothing was measured');
for k = 1:numel(C.label)
    label = C.label{k};
    r = C.nested{k};
    if isa(r, 'MException') || isempty(r)
        verifyFail(testCase, sprintf('%s nested: %s', label, messageOf(r)));
        continue;
    end
    verifyEmpty(testCase, C.out{k}.quarantine, [label ': quarantined']);
    verifyGreaterThan(testCase, r.fields_inspected, 0, [label ': inspected nothing']);
    verifyEqual(testCase, r.carried, ~C.converted{k}, [label ': carried?']);
end
end

% ===================== the flat documents ====================================

function testEachFlatDocumentValidatesAsItsNestedFormDoes(testCase)
C = testCase.TestData.C;
flat = testCase.TestData.flatCache;
verifyTrue(testCase, flat.isFlat());
nFlat = 0;
nValid = 0;
nRefusedBoth = 0;
nGapped = 0;
for k = 1:numel(C.label)
    docs = C.flatDocs{k};
    if isempty(docs)
        verifyFail(testCase, sprintf('%s: no flat document was made: %s', C.label{k}, ...
            messageOf(C.flat{k})));
        continue;
    end
    for j = 1:numel(docs)
        d = docs{j};
        label = sprintf('%s, document %d (%s)', C.label{k}, j, classOf(d));
        if did2.schema.isV1Stamp(d, 'Explicit', true)
            verifyTrue(testCase, isfield(d, 'base'), [label ': a carried v1 document stays nested']);
            continue;
        end
        nFlat = nFlat + 1;
        verifyFalse(testCase, isfield(d, 'base'), [label ': flat has no `base`']);
        verifyEqual(testCase, did2.document.idOf(d), did2.document.idOf(C.docs{k}{j}), ...
            [label ': the same id']);
        vn = C.nestedValid{k}{j};
        if ~isempty(C.nestedGaps{k}{j})
            % the run's report lists gaps of this document under nested paths
            % ('formulation.value...'), which excuse a blank on the nested
            % schema; did2.build names them flat on a flat schema, and this
            % test moves fields, not report rows, so the two validations are
            % not comparable for it (counted, printed)
            nGapped = nGapped + 1;
            continue;
        end
        vf = validationOf(flat, d);
        verifyEqual(testCase, vf.ok, vn.ok, sprintf( ...
            '%s: validates nested %d, flat %d; nested: %s; flat: %s', ...
            label, vn.ok, vf.ok, vn.message, vf.message));
        if vn.ok && vf.ok
            nValid = nValid + 1;
        elseif ~vn.ok && ~vf.ok
            nRefusedBoth = nRefusedBoth + 1;
            verifyEqual(testCase, vf.identifier, vn.identifier, sprintf( ...
                '%s: refused by another rule; nested: %s; flat: %s', label, vn.message, vf.message));
        end
    end
end
fprintf(['testEachFlatDocumentValidatesAsItsNestedFormDoes: %d flat document(s); ' ...
    '%d validate in both layouts, %d are refused in both, %d not compared ' ...
    '(gaps the report lists under nested paths)\n'], nFlat, nValid, nRefusedBoth, nGapped);
verifyGreaterThan(testCase, nFlat, 0, 'no flat document was made: nothing was measured');
verifyGreaterThan(testCase, nValid, 0, 'no document validates in either layout: nothing was measured');
end

% ===================== the round trips agree =================================

function testTheRoundTripIsTheSameInBothLayouts(testCase)
C = testCase.TestData.C;
lists = {'matched', 'not_set', 'restated', 'equivalent', 'exempt', 'invented', 'unplaced'};
for k = 1:numel(C.label)
    label = C.label{k};
    rn = C.nested{k};
    rf = C.flat{k};
    if isa(rn, 'MException') || isempty(rn)
        continue;   % reported by testEveryFixtureMigratesAndRoundTripsNested
    end
    if isa(rf, 'MException') || isempty(rf)
        verifyFail(testCase, sprintf('%s flat: %s', label, messageOf(rf)));
        continue;
    end
    verifyEqual(testCase, rf.carried, rn.carried, [label ': carried']);
    verifyEqual(testCase, rf.fields_inspected, rn.fields_inspected, [label ': fields inspected']);
    for l = lists
        verifyEqual(testCase, sorted(rf.(l{1})), sorted(rn.(l{1})), ...
            sprintf('%s: %s differs; flat: %s; nested: %s', label, l{1}, ...
            strjoin(sorted(rf.(l{1})), ', '), strjoin(sorted(rn.(l{1})), ', ')));
    end
    verifyEqual(testCase, sorted(lostPaths(rf)), sorted(lostPaths(rn)), ...
        sprintf('%s: lost differs; flat: %s; nested: %s', label, ...
        strjoin(lostPaths(rf), ', '), strjoin(lostPaths(rn), ', ')));
    verifyEqual(testCase, rf.ok, rn.ok, [label ': ok']);
end
end

% ===================== did2.convert.entities.freshBase ========================

function testFreshBaseReadsTheSessionInEitherLayout(testCase)
% did2.convert.entities.freshBase reads a source's session from its `base`
% block or its `session_id` edge (nested), and from the edge on a flat
% source; on a flat source it reads the creation time at the top level
% (either name, [document_creation_timestamp]). The source is a converted
% fixture's first document that names a session.
C = testCase.TestData.C;
seen = 0;
for k = 1:numel(C.label)
    if ~C.converted{k} || isempty(C.docs{k}); continue; end
    for j = 1:numel(C.docs{k})
        n = C.docs{k}{j};
        f = C.flatDocs{k}{j};
        % the session the source belongs to: stored (field or edge), or,
        % where membership is stated, the one its migration noted
        % (did2.convert.sessionOf, which freshBase reads too)
        sid = did2.convert.sessionOf(n);
        if isempty(sid) || did2.schema.isV1Stamp(n, 'Explicit', true); continue; end
        label = sprintf('%s, document %d', C.label{k}, j);
        bn = did2.convert.entities.freshBase(n, '');
        bf = did2.convert.entities.freshBase(f, '');
        verifyEqual(testCase, bn.session_id, sid, [label ': nested session']);
        verifyEqual(testCase, bf.session_id, sid, [label ': flat session']);
        [ts, tsName] = creationTimeOf(f);
        verifyNotEmpty(testCase, ts, [label ': the flat document states no creation time']);
        verifyEqual(testCase, bf.datestamp, ts, [label ': flat creation time']);
        % the other of the two names ([document_creation_timestamp], siblings first)
        other = setdiff({'creation_timestamp', 'document_creation_timestamp'}, {tsName});
        renamed = rmfield(f, tsName);
        renamed.(other{1}) = ts;
        br = did2.convert.entities.freshBase(renamed, '');
        verifyEqual(testCase, br.datestamp, ts, ...
            sprintf('%s: flat creation time under %s', label, other{1}));
        seen = seen + 1;
        break;
    end
end
verifyGreaterThan(testCase, seen, 0, 'no source names a session: nothing was measured');
end

% ===================== the validator refuses the same in both layouts ===========

function testALogicalCellIsRefusedAlikeInBothLayouts(testCase)
% logical's cell is the block {logical: boolean}, one block, nothing else
% (did-schema did_v2_numeric_shape_plan.md section 3). The validator refused
% a wrong cell on a nested document and accepted it on a flat one, where the
% cell is the field `logical`, not `value` (did2.build tests run
% 48394453933 on did-schema #469: testBuildNumericShape/
% testLogicalValueInBothShapes). Each wrong cell is now refused in both.
caches = {testCase.TestData.nestedCache, testCase.TestData.flatCache};
names = {'nested', 'flat'};
sid = did.ido.unique_id();
wrong = {struct('logical', {true, false}), 'two blocks'; ...
    struct('logical', true, 'extra', 1), 'an extra field'; ...
    struct('logical', 'yes'), 'text for the boolean'};
% The variable is a registered term (BindingConformance is armed by default:
% a name-only variable is refused with bindingNodeMalformed); the same one
% testBuildKindCells gives a logical statement.
for c = 1:2
    doc = did2.build.statement('observation', did.ido.unique_id(), ...
        did2.unittest.helpers.registeredTerm('control condition'), ...
        did2.build.valueCell('logical', true), ...
        'TimeReferenceIds', {did.ido.unique_id()}, 'SessionId', sid, ...
        'ValueKind', 'logical', 'SchemaCache', caches{c});
    caches{c}.validateDocument(doc);   % the built cell is valid
    for w = 1:size(wrong, 1)
        bad = doc;
        if isfield(bad, 'base')
            bad.logical.value = wrong{w, 1};
        else
            bad.logical = wrong{w, 1};
        end
        verifyError(testCase, @() caches{c}.validateDocument(bad), ...
            'did2:validation:typeMismatch', sprintf('%s: %s', names{c}, wrong{w, 2}));
    end
end
end

% ===================== helpers ================================================

function s = structOf(d)
if isa(d, 'did2.document'); s = d.toStruct(); else; s = d; end
end

function c = classOf(d)
c = '';
if isstruct(d) && isfield(d, 'document_class') && isfield(d.document_class, 'class_name')
    c = char(d.document_class.class_name);
end
end

function c = sorted(c)
if isempty(c); c = {}; return; end
c = reshape(sort(cellstr(c)), 1, []);
end

function p = lostPaths(r)
p = {};
if ~isempty(r.lost); p = {r.lost.path}; end
end

function [ts, name] = creationTimeOf(d)
ts = '';
name = 'creation_timestamp';
for f = {'creation_timestamp', 'document_creation_timestamp'}
    if isfield(d, f{1}) && ~isempty(d.(f{1}))
        ts = d.(f{1});
        name = f{1};
        return;
    end
end
end

function v = validationOf(cache, d)
% did CACHE validate D, and if not, the error's identifier and message
v = struct('ok', true, 'identifier', '', 'message', '');
try
    cache.validateDocument(d);
catch err
    v = struct('ok', false, 'identifier', err.identifier, 'message', err.message);
end
end

function m = messageOf(x)
m = '';
if isa(x, 'MException'); m = x.message; end
end

% ===================== fixtures, from the writers =============================

function fx = fixtures()
% {label, v1, converted}: converted true when the migration converts it (its
% round trip runs an inverse), false when it is carried whole as v1
fx = { ...
    'daqsystem, one metadata reader', writerDaqsystem('vhvis_spike2', {'mdr_1'}), true; ...
    'daqsystem, no metadata reader', writerDaqsystem('vhintan', {}), true; ...
    'filenavigator, epochdir', writerFilenavigator('ndi.file.navigator.epochdir', ...
        '{ ''reference.txt'', ''.*\.rhd\>'', ''vhintan_channelgrouping.txt'', ''vhintan_intan2spike2time.txt'' }', ...
        'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', '{ ''vhintan_channelgrouping.txt'' }'), true; ...
    'daqreader, corpus session', writerDaqreader('ndi.daq.reader.mfdaq.cedspike2', 'sess_0001'), true; ...
    'daqreader_ndr', writerDaqreaderNdr(), true; ...
    'daqmetadatareader', writerDaqmetadatareader(), true; ...
    'syncrule, filematch', writerSyncrule('rule_fm', 'ndi.time.syncrule.filematch', ...
        struct('number_fullpath_matches', 2)), true; ...
    'syncrule, filefind', writerSyncrule('rule_ff', 'ndi.time.syncrule.filefind', ...
        filefindParameters()), false; ...
    'syncgraph, two rules', writerSyncgraph({'rule_ff', 'rule_fm'}), true; ...
    'probe_location, Dabrowska', writerProbeLocation('pl_1', 'UBERON:0001880', ...
        'bed nucleus of stria terminalis (BNST)'), true; ...
    'treatment, vhlab grating hours', vhlabHours(), true; ...
    'virus_injection, by its Addgene number', birrenVirusById(), true; ...
    'virus_injection, at V1', virusAtV1(), true; ...
    'oridir writer output', writerOutput('oridirtuning_calc'), true; ...
    'contrast sensitivity writer output', writerOutput('contrastsensitivity_calc'), true; ...
    'SF tuning writer output', writerOutput('spatial_frequency_tuning_calc'), true; ...
    'TF tuning writer output', writerOutput('temporal_frequency_tuning_calc'), true};
end

function tpl = loadTemplate(name)
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', [name '.json']);
tpl = jsondecode(fileread(f));
end

function id = emptySessionId()
% ndi.session.empty_id()
id = '0000000000000000_0000000000000000';
end

function v1 = withBase(tplName, id, sessionId, name)
% (testRawV1RoundTripDaq)
tpl = loadTemplate(tplName);
baseTpl = loadTemplate('base');
v1 = struct();
v1.document_class = tpl.document_class;
if isfield(tpl, 'depends_on')
    v1.depends_on = tpl.depends_on;
end
v1.base = baseTpl.base;
v1.base.id = id;
v1.base.session_id = sessionId;
v1.base.name = name;
v1.base.datestamp = '2025-05-27T15:47:23.738Z';
end

function v1 = writerDaqsystem(name, metadataIds)
% +daq/system.m newdocument (testRawV1RoundTripDaq)
v1 = withBase('daqsystem', ['daq_' name], 'sess_0001', name);
v1.depends_on(1).value = ['nav_' name];
v1.depends_on(2).value = ['rdr_' name];
for k = 1:numel(metadataIds)
    v1.depends_on(end+1) = struct('name', sprintf('daqmetadatareader_id_%d', k), ...
        'value', metadataIds{k});
end
tpl = loadTemplate('daqsystem');
v1.daqsystem = tpl.daqsystem;
v1.daqsystem.ndi_daqsystem_class = 'ndi.daq.system.mfdaq';
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerFilenavigator(cls, fileParams, mapClass, mapParams)
% +file/navigator.m newdocument (testRawV1RoundTripDaq)
v1 = withBase('filenavigator', 'nav_1', 'sess_0001', '');
v1.filenavigator = struct('ndi_filenavigator_class', cls, 'fileparameters', fileParams, ...
    'epochprobemap_class', mapClass, 'epochprobemap_fileparameters', mapParams);
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerDaqreader(cls, sessionId)
% +daq/reader.m newdocument (testRawV1RoundTripDaq)
v1 = withBase('daqreader', 'rdr_1', sessionId, '');
v1.daqreader = struct('ndi_daqreader_class', cls);
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerDaqreaderNdr()
% +daq/+reader/+mfdaq/ndr.m newdocument (testRawV1RoundTripDaq)
v1 = withBase('daqreader_ndr', 'rdr_ndr', emptySessionId(), '');
v1.daqreader = struct('ndi_daqreader_class', 'ndi.daq.reader.mfdaq.ndr');
v1.daqreader_ndr = struct('ndr_reader_string', 'dabrowska', ...
    'ndi_daqreader_ndr_class', 'ndi.daq.reader.mfdaq.ndr');
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerDaqmetadatareader()
% +daq/metadatareader.m newdocument (testRawV1RoundTripDaq)
v1 = withBase('daqmetadatareader', 'mdr_1', emptySessionId(), '');
v1.daqmetadatareader = struct('ndi_daqmetadatareader_class', ...
    'ndi.daq.metadatareader.NewStimStims', 'tab_separated_file_parameter', 'stims.mat');
v1 = jsondecode(jsonencode(v1));
end

function p = filefindParameters()
p = struct('number_fullpath_matches', 1, 'syncfilename', 'vhintan_intan2spike2time.txt', ...
    'daqsystem1', 'vhintan', 'daqsystem2', 'vhvis_spike2');
end

function v1 = writerSyncrule(id, cls, params)
% +time/syncrule.m newdocument (testRawV1RoundTripDaq)
v1 = withBase('syncrule', id, 'sess_0001', '');
v1.syncrule = struct('ndi_syncrule_class', cls, 'parameters', params);
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerSyncgraph(ruleIds)
% +time/syncgraph.m newdocument (testRawV1RoundTripDaq)
v1 = withBase('syncgraph', 'graph_1', 'sess_0001', '');
v1.depends_on = struct('name', arrayfun(@(k) sprintf('syncrule_id_%d', k), ...
    1:numel(ruleIds), 'UniformOutput', false), 'value', ruleIds);
v1.syncgraph = struct('ndi_syncgraph_class', 'ndi.time.syncgraph');
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerProbeLocation(id, node, name)
% +setup/+conv/+dabrowska/doImport.m (testRawV1RoundTripDaq)
v1 = withBase('probe_location', id, 'sess_0001', '');
v1.depends_on.value = 'probe_1';
v1.probe_location = struct('ontology_name', node, 'name', name);
v1 = jsondecode(jsonencode(v1));
end

function v1 = vhlabHours()
% treatmentMaker.create_treatment_doc, +vhlab/treatmentTable.m row 1
% (testRawV1RoundTripTreatment)
v1 = ndiDoc('treatment', '41268b6f5c6a3d4e_7a00000000000001', ...
    struct('ontologyName', 'EMPTY:0000199', ...
    'name', 'treatment: grating direction-of-motion visual stimulation', ...
    'string_value', '', 'numeric_value', 6.5), {'subject_id', 'subj_1'});
end

function v1 = birrenVirus()
% treatmentMaker.create_virus_injection_doc, +birren/TreatmentCreator.m
% (testRawV1RoundTripTreatment)
v1 = ndiDoc('virus_injection', '41268b6f5c6a3d4e_7c00000000000001', ...
    struct('virus_OntologyName', 'AddGene:AAV9-hSyn-hM3D(Gq)-mCherry', ...
    'virus_name', 'AAV9-hSyn-hM3D(Gq)-mCherry', ...
    'virusLocation_OntologyName', 'NCIm:C0179246', 'virusLocation_name', 'bath', ...
    'virus_AdministrationDate', '', 'virus_AdministrationPND', 3, 'dilution', 0, ...
    'diluent_OntologyName', 'NCIm:C0043047', 'diluent_name', 'Water'), ...
    {'subject_id', 'culture_1'});
end

function v1 = birrenVirusById()
% birrenVirus with its Addgene number and the registered water
% (testRawV1RoundTripTreatment)
v1 = birrenVirus();
v1.virus_injection.virus_OntologyName = 'addgene:50474';
v1.virus_injection.diluent_OntologyName = 'CHEBI:15377';
end

function v1 = virusAtV1()
% treatmentMaker.create_virus_injection_doc at a brain site
% (testRawV1RoundTripTreatment)
v1 = ndiDoc('virus_injection', '41268b6f5c6a3d4e_7c00000000000002', ...
    struct('virus_OntologyName', 'addgene:26973', ...
    'virus_name', 'pAAV-hSyn-hChR2(H134R)-EYFP', ...
    'virusLocation_OntologyName', 'UBERON:0002436', 'virusLocation_name', 'V1', ...
    'virus_AdministrationDate', '2024-05-02', 'virus_AdministrationPND', 21, ...
    'dilution', 1000, 'diluent_OntologyName', '', 'diluent_name', ''), ...
    {'subject_id', 'mouse_1'});
end

function v1 = ndiDoc(className, id, block, deps)
% ndi.document(className) from its template, as S.newdocument writes it
% (testRawV1RoundTripTreatment)
tpl = loadTemplate(className);
baseTpl = loadTemplate('base');
v1 = struct();
v1.document_class = tpl.document_class;
v1.depends_on = tpl.depends_on;
for k = 1:2:numel(deps)
    hit = find(strcmp({v1.depends_on.name}, deps{k}), 1);
    v1.depends_on(hit).value = deps{k + 1};
end
if isfield(tpl, 'files')
    v1.files = tpl.files;
end
v1.base = baseTpl.base;
v1.base.id = id;
v1.base.session_id = '41268b6f5c6a3d4e_00000000000000a1';
v1.base.datestamp = '2024-06-01T12:00:00.000Z';
v1.(className) = block;
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerOutput(cls)
% the calculator's own stored output (testRawV1RoundTripTuning)
files = struct('oridirtuning_calc', 'oridirtuning_calc.mock.1.json', ...
    'spatial_frequency_tuning_calc', 'spatial_frequency_tuning_calc.mock.6.json', ...
    'temporal_frequency_tuning_calc', 'temporal_frequency_tuning_calc.mock.4.json', ...
    'contrastsensitivity_calc', 'contrastsensitivity_calc.mock.1.json');
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_writer_outputs', files.(cls));
v1 = jsondecode(fileread(f));
end
