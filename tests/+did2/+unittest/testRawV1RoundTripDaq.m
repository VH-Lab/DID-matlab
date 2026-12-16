function tests = testRawV1RoundTripDaq
%TESTRAWV1ROUNDTRIPDAQ The acquisition-system family read as raw v1, and its
%   round trip: daqsystem, filenavigator, daqreader, daqreader_ndr,
%   daqmetadatareader, syncrule, syncgraph and probe_location.
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md): [migrators read raw v1] (switched one
%   family at a time, did2.convert.rawV1Classes), [migration reliability
%   practices] (a) (a round trip per class, did2.convert.roundtrip.check), and
%   [rename clashes are malformed] (what the deleted universalRenames would
%   have discarded is carried, carry-100). The test of the round trip is [lossless means round
%   trip].
%
%   THE v1 DOCUMENTS are built from NDI's templates at the locked NDI-matlab
%   `main` (3cb19a8; tests/+did2/fixtures/ndi_templates, copied verbatim:
%   daqsystem.json, filenavigator.json, daqreader.json, daqreader_ndr.json,
%   daqmetadatareader.json, syncrule.json, syncgraph.json, probe_location.json,
%   base.json) in the shapes their WRITERS give them (the writer wins over the
%   template), and pass through jsonencode/jsondecode as a corpus delivers
%   them:
%     daqsystem          +daq/system.m newdocument: base.name the system's
%                        name; filenavigator_id, daqreader_id, the template's
%                        own empty daqmetadatareader_id, then
%                        add_dependency_value_n's daqmetadatareader_id_1..N
%     filenavigator      +file/navigator.m newdocument: the class, the two
%                        cell2str pattern lists, the probe-map class
%     daqreader          +daq/reader.m newdocument: the class; the session is
%                        ndi.session.empty_id() (the corpora hold a real one)
%     daqreader_ndr      +daq/+reader/+mfdaq/ndr.m newdocument: the daqreader
%                        class, the NDR reader string, the NDR class (equal)
%     daqmetadatareader  +daq/metadatareader.m newdocument: the class and the
%                        tab-separated file parameter
%     syncrule           +time/syncrule.m newdocument, for filematch.m,
%                        filefind.m and commonTriggersOverlappingEpochs.m
%     syncgraph          +time/syncgraph.m newdocument: the class, and
%                        add_dependency_value_n's syncrule_id_1..N
%     probe_location     +setup/+conv/+dabrowska/doImport.m and
%                        +fun/+doc/+probe/probeLocations4probes.m: the term,
%                        probe_id, the session's newdocument (base.name '')
%   These are the shapes of all 139 / 139 / 138 / 1 / 46 / 92 / 46 / 528
%   documents of the four corpus zips (20211116, Dab, JH, Soph; survey of the
%   zips, 2026-10-27), with their values.
%
%   A RIG IS STATED (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-10 [DAQ setup is statements about the rig], [clock alignment
%   setup is statements about the rigs]): a daqsystem, navigator, reader or
%   metadata reader is converted only beside its rig, and a sync rule only
%   beside its session's rigs, so each writer shape is migrated with its rig
%   (did2.unittest.helpers.rigContextFor and withStatedRigParts; runRig) and
%   round trips through did2.convert.roundtrip.wholeBatch, which lists a
%   class name and a v1 pattern spelling as accepted losses ([tenets T21 and
%   T22], [one defined file pattern syntax]). A v1 syncgraph keeps no id and
%   is handed on as v1 ([rig v1 ids by own file; syncgraph rebuilt] (2)).
%   Until 2026-12-15 ([configuration shape removed]) each converted alone,
%   to the configuration shape; the four tests of that shape's sync rule
%   labels and edges (trigger channels, the two rig edges, the
%   errorOnFailure label twice) are gone with it: a channel rule
%   (commonTriggersOverlappingEpochs) has no stated home and is carried.
%
%   WHAT V2 DOES NOT KEEP is listed per fixture as KNOWN FINDINGS (knownFindings
%   below): every writer-shaped fixture round trips with none (the Dabrowska
%   probe location's label was one until [term names compare by node], Jess
%   Haley, 2026-10-29: testATermNameComparesByNode); the findings are shapes
%   no NDI writer at the locked `main` makes, kept here so that the round trip
%   is seen to report them.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== the switch ======================================

function testAllEightClassesAreSwitched(testCase)
names = did2.convert.rawV1Classes();
for c = familyClasses()
    verifyTrue(testCase, any(strcmp(names, c{1})), c{1});
    verifyEqual(testCase, did2.convert.rawV1Classes(c{1}), c{1}, ...
        [c{1} ': the migrator is the v1 name']);
end
f = writerFixtures();
r = runRaw(f(:, 2)');
verifyEqual(testCase, r.summary.legacy_ndi_document.bodies_read_raw_v1, size(f, 1));
end

% ===================== every writer shape round trips =====================

function testWriterShapesRoundTrip(testCase)
% UPDATED 2026-12-15 ([configuration shape removed]): each shape is migrated
% with its rig (runRig) and round trips through the whole batch
f = writerFixtures();
for k = 1:size(f, 1)
    [label, v1, outcome] = f{k, :};
    [out, batch] = runRig(v1);
    verifyEmpty(testCase, out.quarantine, label);
    id = char(v1.base.id);
    passed = ~isempty(out.passthrough) && any(strcmp({out.passthrough.id}, id));
    mine = sourceDocs(out, id);
    switch outcome
        case 'converted'
            verifyFalse(testCase, passed, [label ': converted, not passed through']);
            verifyNotEmpty(testCase, mine, [label ': its documents']);
        case 'passthrough'
            verifyTrue(testCase, passed, [label ': a pass-1 passthrough']);
            assertNumElements(testCase, mine, 1, label);
            % handed on (or carried) exactly as v1 wrote it, stamped did_v1
            % ([handed-on are v1 as written], Jess Haley, 2026-11-03)
            verifyEqual(testCase, char(mine{1}.get('document_class.schema_version')), ...
                'did_v1', [label ': handed on as v1']);
    end
    r = did2.convert.roundtrip.wholeBatch(batch, out);
    verifyBatchRoundTrip(testCase, r, id, label, findingsFor(label));
end
end

function testEveryTemplateFieldIsAccountedFor(testCase)
% by name, on the converted writer shapes: each field NDI's template declares
cases = {'daqsystem, one metadata reader', {'base.id', 'base.session_id', 'base.name', ...
        'base.datestamp', 'document_class.class_name', 'daqsystem.ndi_daqsystem_class', ...
        'depends_on(1).name', 'depends_on(1).value', 'depends_on(2).value', ...
        'depends_on(3).name', 'depends_on(4).name', 'depends_on(4).value'}; ...
    'filenavigator, epochdir', {'filenavigator.ndi_filenavigator_class', ...
        'filenavigator.fileparameters', 'filenavigator.epochprobemap_class', ...
        'filenavigator.epochprobemap_fileparameters', 'base.name'}; ...
    'daqreader, empty session', {'daqreader.ndi_daqreader_class', 'base.session_id'}; ...
    'daqreader_ndr', {'daqreader.ndi_daqreader_class', 'daqreader_ndr.ndr_reader_string', ...
        'daqreader_ndr.ndi_daqreader_ndr_class'}; ...
    'daqmetadatareader', {'daqmetadatareader.ndi_daqmetadatareader_class', ...
        'daqmetadatareader.tab_separated_file_parameter'}; ...
    'syncrule, filematch', {'syncrule.ndi_syncrule_class', ...
        'syncrule.parameters.number_fullpath_matches'}; ...
    'syncgraph, two rules', {'syncgraph.ndi_syncgraph_class', 'depends_on(1).name', ...
        'depends_on(1).value', 'depends_on(2).name', 'depends_on(2).value'}; ...
    'probe_location, Dabrowska', {'probe_location.ontology_name', 'probe_location.name', ...
        'depends_on(1).name', 'depends_on(1).value', 'base.session_id'}};
f = writerFixtures();
for k = 1:size(cases, 1)
    v1 = f{strcmp(f(:, 1), cases{k, 1}), 2};
    r = did2.convert.roundtrip.check(v1, runRaw(v1).migrated);
    % a listed known finding is accounted for: the round trip reports it
    accounted = [r.matched, r.not_set, r.restated, r.equivalent, findingsFor(cases{k, 1})];
    for p = cases{k, 2}
        verifyTrue(testCase, any(strcmp(p{1}, accounted)), ...
            sprintf('%s: %s is not accounted for', cases{k, 1}, p{1}));
    end
end
end

% ===================== the switch changes no outcome ======================

% ===================== what the migrator does not read is carried =========

function testAnUnreadFieldIsCarried(testCase)
% before the switch a field or edge the migrator does not read was dropped
% without a word on the renamed path; now the document is carried whole, as
% the untouched v1 source, with an `unplaced:` note naming it (no register row
% yet: a question for the team)
breaks = { ...
    'daqsystem, one metadata reader', 'daqsystem.ndi_daqsystem_version', ...
        @(v) setIn(v, {'daqsystem', 'ndi_daqsystem_version'}, '2'); ...
    'daqsystem, one metadata reader', 'depends_on(device_id)', ...
        @(v) addEdge(v, 'device_id', 'dev_1'); ...
    'filenavigator, epochdir', 'filenavigator.directory', ...
        @(v) setIn(v, {'filenavigator', 'directory'}, '/data'); ...
    'daqreader, empty session', 'daqreader_ndr', ...
        @(v) setIn(v, {'daqreader_ndr', 'ndr_reader_string'}, 'intan'); ...
    'daqreader_ndr', 'base.type', ...
        @(v) setIn(v, {'base', 'type'}, 'daqreader'); ...
    'daqmetadatareader', 'daqmetadatareader.metadata_names', ...
        @(v) setIn(v, {'daqmetadatareader', 'metadata_names'}, 'stims'); ...
    'syncrule, filematch', 'files', ...
        @(v) setIn(v, {'files'}, struct('file_list', {{'rule.bin'}})); ...
    'syncgraph, two rules', 'depends_on(session_reference_id)', ...
        @(v) addEdge(v, 'session_reference_id', 'sref_1'); ...
    'probe_location, Dabrowska', 'probe_location.hemisphere', ...
        @(v) setIn(v, {'probe_location', 'hemisphere'}, 'left')};
f = writerFixtures();
for k = 1:size(breaks, 1)
    [label, path, fn] = breaks{k, :};
    v1 = jsondecode(jsonencode(fn(f{strcmp(f(:, 1), label), 2})));
    raw = runRaw(v1);
    verifyEmpty(testCase, raw.quarantine, [label ' + ' path]);
    verifyEqual(testCase, numel(raw.passthrough), 1, [label ' + ' path ': carried']);
    emitted = raw.migrated{1}.toStruct();
    verifyEqual(testCase, emitted.document_class.schema_version, 'did_v1', [label ' + ' path]);
    emitted.document_class = rmfield(emitted.document_class, 'schema_version');
    verifyTrue(testCase, isequaln(emitted, v1), [label ' + ' path ': the carry is not the v1 source']);
    d = raw.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, '[carry-100] malformed: outside the NDI template, unplaced: ') && contains(d, path), d);
    verifyTrue(testCase, did2.convert.roundtrip.check(v1, raw.migrated).ok, [label ' + ' path]);
end
end

function testAnEmptyUnreadFieldIsNotACarry(testCase)
% an empty value states nothing: the document converts as before
v1 = writerDaqmetadatareader();
v1.daqmetadatareader.metadata_names = '';
v1 = jsondecode(jsonencode(v1));
out = runRig(v1);   % beside its rig (UPDATED 2026-12-15, [configuration shape removed])
verifyFalse(testCase, ~isempty(out.passthrough) && any(strcmp({out.passthrough.id}, 'mdr_1')));
verifyNotEmpty(testCase, sourceDocs(out, 'mdr_1'));
end

function testWhatTheRenamedPathDiscardedIsCarriedOnBothPaths(testCase)
% carry-100 ([rename clashes are malformed]): a depends_on `version`, an
% `ndi_document` beside `base`, a camelCase twin with a different value
breaks = { ...
    'daqsystem, one metadata reader', @(v) setDep(v, 1, 'version', 2); ...
    'syncgraph, two rules', @(v) setIn(v, {'ndi_document'}, struct('id', 'old_1', 'type', 'syncgraph')); ...
    'filenavigator, epochdir', @(v) setIn(v, {'filenavigator', 'epochprobemapClass'}, 'other.class')};
f = writerFixtures();
for k = 1:size(breaks, 1)
    label = breaks{k, 1};
    v1 = jsondecode(jsonencode(breaks{k, 2}(f{strcmp(f(:, 1), label), 2})));
    raw = runRaw(v1);
    verifyEqual(testCase, numel(raw.passthrough), 1, [label ': raw carries']);
    verifyEqual(testCase, char(raw.migrated{1}.get('document_class.schema_version')), 'did_v1', label);
    d = raw.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, '[carry-100] '), d);
end
end

function testTheExistingCarriesStayCarried(testCase)
% carry-017 / carry-039 (daqreader_ndr) and the passthroughs keep their notes
v1 = writerDaqreaderNdr();
v1.daqreader_ndr.file_extension = '.rhd';
v1 = jsondecode(jsonencode(v1));
out = runRaw(v1);
verifyEqual(testCase, numel(out.passthrough), 1);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, contains(d, '[carry-039]'), d);
emitted = out.migrated{1}.toStruct();
emitted.document_class = rmfield(emitted.document_class, 'schema_version');
verifyTrue(testCase, isequaln(emitted, v1), 'the carry is not the v1 source');
end

% ===================== the round trip can fail ===========================

function testAChangedValueIsReportedLost(testCase)
cases = {'daqsystem, one metadata reader', {'daqsystem', 'ndi_daqsystem_class'}, ...
        'ndi.daq.system.other', 'daqsystem.ndi_daqsystem_class'; ...
    'filenavigator, epochdir', {'filenavigator', 'fileparameters'}, ...
        '{ ''other.txt'' }', 'filenavigator.fileparameters'; ...
    'syncgraph, two rules', {'base', 'session_id'}, 'sess_other', 'base.session_id'; ...
    'probe_location, Dabrowska', {'probe_location', 'ontology_name'}, 'UBERON:0001876', ...
        'probe_location.ontology_name'};
% INVERTED 2026-10-29: the probe_location row changed the NAME ('amygdala')
% and expected probe_location.name lost. [term names compare by node] (Decided
% by Jess Haley, 2026-10-29, did-schema V_eta_go_forward_class_audit.md): the
% round trip compares terms by node, so the changed value is now the NODE
% (UBERON:0001876, amygdala), lost on the node path
f = writerFixtures();
for k = 1:size(cases, 1)
    v1 = f{strcmp(f(:, 1), cases{k, 1}), 2};
    out = runRaw(v1);
    changed = setIn(v1, cases{k, 2}, cases{k, 3});
    r = did2.convert.roundtrip.check(changed, out.migrated);
    verifyFalse(testCase, r.ok, cases{k, 1});
    verifyEqual(testCase, {r.lost.path}, cases(k, 4), cases{k, 1});
end
end

function testAMissingOrExtraDocumentIsUnplaced(testCase)
% UPDATED 2026-12-15 ([configuration shape removed]): the daqsystem is
% migrated beside its rig, and its own documents (its device entity first)
% are compared; the syncgraph, handed on as the one v1 document it is
% ([rig v1 ids by own file; syncgraph rebuilt] (2)), has no part to be short
% of, so it is not a case here
f = writerFixtures();
for label = {'daqsystem, one metadata reader', 'probe_location, Dabrowska'}
    v1 = f{strcmp(f(:, 1), label{1}), 2};
    out = runRig(v1);
    docs = sourceDocs(out, char(v1.base.id));
    assertGreaterThan(testCase, numel(docs), 1, [label{1} ': premise: the document and its parts']);
    % one document short (the device entity, or the session anchor)
    r = did2.convert.roundtrip.check(v1, docs(2:end));
    verifyFalse(testCase, r.ok, label{1});
    verifyNotEmpty(testCase, r.unplaced, label{1});
    % a stray document
    md = writerDaqmetadatareader();
    stray = sourceDocs(runRig(md), 'mdr_1');
    r = did2.convert.roundtrip.check(v1, [docs, stray(1)]);
    verifyFalse(testCase, r.ok, label{1});
    verifyNotEmpty(testCase, r.unplaced, label{1});
end
end

% ===================== known findings ===================================

function f = knownFindings()
% {fixture, path, why}. Shapes no NDI writer at the locked `main` makes, and
% today's behaviour is kept for them (a question for the team each).
%
% INVERTED 2026-10-29: the two probe_location.name rows ('probe_location,
% Dabrowska': the writer's "bed nucleus of stria terminalis (BNST)" written as
% the registry's label of UBERON:0001880; 'probe_location, a label not the
% registry''s': "V1" for UBERON:0002436) are gone. [term names compare by
% node] (Decided by Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md): "a v1 term name that differs from the
% registry label of the same node ... is notation: no change, and the round
% trip compares terms by node" (testATermNameComparesByNode).
f = { ...
    'syncrule, filefind', 'syncrule.parameters.syncfilename', ...
        ['[rig clock alignment shape] (2) (Jess Haley, 2026-12-11): "the file name is not ' ...
        'stored, since NDI finds the file among the child rig''s epoch files by its ' ...
        'format term"; the whole-batch round trip does not list it as an accepted loss']};
% (UPDATED 2026-12-15: the rows 'daqreader with a base.name' (base.name) and
% 'filenavigator, unbraced pattern' (fileparameters) were findings of the
% configuration shape's fold; stated, both shapes are carried in their rig,
% testKnownFindingsAreReported)
end

function testKnownFindingsAreReported(testCase)
cases = {'daqreader with a base.name', setIn(writerDaqreader('ndi.daq.reader.mfdaq.intan', emptySessionId()), ...
        {'base', 'name'}, 'intan reader'); ...
    'filenavigator, unbraced pattern', setIn(writerFilenavigator('ndi.file.navigator', ...
        '#\.mat\>', 'ndi.epoch.epochprobemap_daqsystem', ''), {'base', 'name'}, '')};
% (the case 'probe_location, a label not the registry''s' moved to
% testATermNameComparesByNode, INVERTED 2026-10-29: [term names compare by
% node])
% UPDATED 2026-12-15 ([configuration shape removed]): migrated beside the
% rig (runRig) and compared in the whole batch. Both findings were of the
% configuration shape's fold. Stated, neither shape converts: the unbraced
% pattern names no probe-map file, so the navigator's id has no place among
% its rig's format assertions (carry-214, [rig v1 ids by own file; syncgraph
% rebuilt] (1)); the reader with a base.name is carried in its rig (DID-matlab
% quick run 49674152312), and it round trips as the v1 document it is
for k = 1:size(cases, 1)
    [label, v1] = cases{k, :};
    v1 = jsondecode(jsonencode(v1));
    [out, batch] = runRig(v1);
    verifyEmpty(testCase, out.quarantine, label);
    id = char(v1.base.id);
    verifyTrue(testCase, ~isempty(out.passthrough) && any(strcmp({out.passthrough.id}, id)), ...
        [label ': carried']);
    r = did2.convert.roundtrip.wholeBatch(batch, out);
    verifyBatchRoundTrip(testCase, r, id, label, {});
end
end

function testATermNameComparesByNode(testCase)
% INVERTED 2026-10-29 from the known findings 'probe_location, Dabrowska' and
% 'probe_location, a label not the registry''s' (probe_location.name lost).
% Decided by Jess Haley, 2026-10-29 [term names compare by node] (did-schema
% V_eta_go_forward_class_audit.md): a v1 term name that differs from the
% registry label of the same node is notation; the round trip compares terms
% by node (did2.convert.roundtrip private nameByNode)
cases = { ...
    'probe_location, Dabrowska', writerProbeLocation('pl_1', 'UBERON:0001880', ...
        'bed nucleus of stria terminalis (BNST)'); ...
    'probe_location, a label not the registry''s', writerProbeLocation('pl_9', ...
        'UBERON:0002436', 'V1')};
for k = 1:size(cases, 1)
    [label, v1] = cases{k, :};
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    verifyEmpty(testCase, out.passthrough, [label ': converted']);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyRoundTrip(testCase, r, label, {});
    verifyTrue(testCase, r.ok, label);
    verifyTrue(testCase, any(strcmp('probe_location.name', r.equivalent)), ...
        [label ': the name is compared by its node']);
end
% the node is still compared: a location of another node is lost on the node
% path, whatever the name
v1 = writerProbeLocation('pl_1', 'UBERON:0001880', 'bed nucleus of stria terminalis (BNST)');
other = runRaw(writerProbeLocation('pl_1', 'UBERON:0002436', 'primary visual cortex')).migrated;
r = did2.convert.roundtrip.check(v1, other);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(strcmp('probe_location.ontology_name', {r.lost.path})), describeLost(r));
end

function paths = findingsFor(fixture)
f = knownFindings();
paths = reshape(sort(f(strcmp(f(:, 1), fixture), 2)), 1, []);
end

% ===================== helpers =========================================

function c = familyClasses()
c = {'daqsystem', 'filenavigator', 'daqreader', 'daqreader_ndr', ...
    'daqmetadatareader', 'syncrule', 'syncgraph', 'probe_location'};
end

function out = runRaw(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function [out, batch] = runRig(v1)
% V1 migrated beside its rig: did2.unittest.helpers.rigContextFor, and the
% navigator and reader a daqsystem names (withStatedRigParts); V1 first
batch = did2.unittest.helpers.withStatedRigParts([{v1}, did2.unittest.helpers.rigContextFor(v1)]);
out = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
end

function docs = sourceDocs(out, id)
% the documents pass 1 made of the source ID, in output order
docs = {};
rows = out.source_outputs(strcmp({out.source_outputs.id}, id));
if isempty(rows); return; end
want = rows(1).output_ids;
for k = 1:numel(out.migrated)
    if any(strcmp(char(did2.document.idOf(out.migrated{k})), want))
        docs{end+1} = out.migrated{k}; %#ok<AGROW>
    end
end
end

function verifyBatchRoundTrip(testCase, r, id, label, expectedLost)
% the whole-batch round trip of the source ID: compared, and what it loses
% (accepted losses aside) is exactly EXPECTEDLOST, nothing invented or unplaced
verifyGreaterThan(testCase, r.sources_compared, 0, [label ': compared nothing']);
verifyFalse(testCase, any(strcmp(r.ids_lost_ids, id)), [label ': its id is lost']);
lost = {};
invented = {};
unplaced = {};
if ~isempty(r.failures)
    row = r.failures(strcmp({r.failures.source_id}, id));
    if ~isempty(row)
        lost = row(1).lost;
        invented = row(1).invented;
        unplaced = row(1).unplaced;
    end
end
verifyEqual(testCase, reshape(sort(lost), 1, []), reshape(sort(expectedLost), 1, []), ...
    sprintf('%s: lost paths are not the listed findings; lost: %s', label, strjoin(lost, ', ')));
verifyEmpty(testCase, invented, sprintf('%s: invented: %s', label, strjoin(invented, ', ')));
verifyEmpty(testCase, unplaced, sprintf('%s: unplaced: %s', label, strjoin(unplaced, '; ')));
end

function verifyRoundTrip(testCase, r, label, expectedLost)
verifyGreaterThan(testCase, r.fields_inspected, 0, [label ': inspected nothing']);
lost = reshape(sort({r.lost.path}), 1, []);
verifyEqual(testCase, lost, reshape(sort(expectedLost), 1, []), ...
    sprintf('%s: lost paths are not the listed findings; lost: %s', label, describeLost(r)));
verifyEmpty(testCase, r.invented, sprintf('%s: invented: %s', label, strjoin(r.invented, ', ')));
verifyEmpty(testCase, r.unplaced, sprintf('%s: unplaced: %s', label, strjoin(r.unplaced, '; ')));
end

function s = describeLost(r)
parts = cell(1, numel(r.lost));
for k = 1:numel(r.lost)
    parts{k} = sprintf('%s (v1 %s, rebuilt %s)', r.lost(k).path, ...
        show(r.lost(k).v1), show(r.lost(k).rebuilt));
end
s = strjoin(parts, '; ');
if isempty(s); s = '(none)'; end
end

function s = show(v)
try
    s = jsonencode(v);
catch
    s = class(v);
end
end

function s = setIn(s, path, value)
s = setfield(s, path{:}, value); %#ok<SFLD>
end

function v1 = addEdge(v1, name, id)
d = v1.depends_on;
if isempty(d)
    d = struct('name', {}, 'value', {});
end
d = reshape(d, 1, []);
d(end+1) = struct('name', name, 'value', id);
v1.depends_on = d;
end

function v1 = setDep(v1, k, field, value)
% one entry gains FIELD; the others hold it empty (one struct array, as
% jsondecode gives entries that share their keys)
d = reshape(v1.depends_on, 1, []);
[d.(field)] = deal([]);
d(k).(field) = value;
v1.depends_on = d;
end

function doc = docWithId(out, id)
doc = [];
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), id)
        doc = out.migrated{k};
        return;
    end
end
end

function ids = edgesOf(doc, name)
ids = {};
deps = doc.get('depends_on');
if isstruct(deps); deps = num2cell(deps); end
for k = 1:numel(deps)
    e = deps{k};
    if ~strcmp(char(e.name), name); continue; end
    for key = {'document_id', 'value', 'id'}
        if isfield(e, key{1}) && ~isempty(e.(key{1}))
            ids{end+1} = char(e.(key{1})); %#ok<AGROW>
            break;
        end
    end
end
end

function tpl = loadTemplate(name)
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', [name '.json']);
tpl = jsondecode(fileread(f));
end

function id = emptySessionId()
% ndi.session.empty_id(): every character of a fresh id '0' but the '_'
id = '0000000000000000_0000000000000000';
end

function v1 = withBase(tplName, id, sessionId, name)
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

function f = writerFixtures()
% {label, v1, 'converted' | 'passthrough'}. UPDATED 2026-12-15 ([configuration
% shape removed]), beside its rig (runRig): a filefind rule converts in pass 1
% to its rig relation ([rig clock alignment shape] (2)); a syncgraph is handed
% on as v1 ([rig v1 ids by own file; syncgraph rebuilt] (2)); a navigator with
% no file patterns states no kind its id can go to, so it is carried
% (carry-214)
f = { ...
    'daqsystem, one metadata reader', writerDaqsystem('vhvis_spike2', {'mdr_1'}), 'converted'; ...
    'daqsystem, no metadata reader', writerDaqsystem('vhintan', {}), 'converted'; ...
    'filenavigator, epochdir', writerFilenavigator('ndi.file.navigator.epochdir', ...
        '{ ''reference.txt'', ''.*\.rhd\>'', ''vhintan_channelgrouping.txt'', ''vhintan_intan2spike2time.txt'' }', ...
        'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', '{ ''vhintan_channelgrouping.txt'' }'), 'converted'; ...
    'filenavigator, navigator', writerFilenavigator('ndi.file.navigator', ...
        '{ ''#\.mat\>'', ''#\.epochprobemap.txt\>'' }', 'ndi.epoch.epochprobemap_daqsystem', ...
        '{ ''(.*)epochprobemap.txt'' }'), 'converted'; ...
    'filenavigator, no parameters', writerFilenavigator('ndi.file.navigator', '', ...
        'ndi.epoch.epochprobemap_daqsystem', ''), 'passthrough'; ...
    'daqreader, empty session', writerDaqreader('ndi.daq.reader.mfdaq.intan', emptySessionId()), 'converted'; ...
    'daqreader, corpus session', writerDaqreader('ndi.daq.reader.mfdaq.cedspike2', 'sess_0001'), 'converted'; ...
    'daqreader_ndr', writerDaqreaderNdr(), 'converted'; ...
    'daqmetadatareader', writerDaqmetadatareader(), 'converted'; ...
    'syncrule, filematch', writerSyncrule('rule_fm', 'ndi.time.syncrule.filematch', ...
        struct('number_fullpath_matches', 2)), 'converted'; ...
    'syncrule, filefind', writerSyncrule('rule_ff', 'ndi.time.syncrule.filefind', ...
        filefindParameters()), 'converted'; ...
    'syncrule, commonTriggersOverlappingEpochs', channelRule(), 'passthrough'; ...
    'syncgraph, two rules', writerSyncgraph({'rule_ff', 'rule_fm'}), 'passthrough'; ...
    'probe_location, Dabrowska', writerProbeLocation('pl_1', 'UBERON:0001880', ...
        'bed nucleus of stria terminalis (BNST)'), 'converted'; ...
    'probe_location, probeLocations4probes', writerProbeLocation('pl_2', 'UBERON:0002436', ...
        'primary visual cortex'), 'converted'};
end

function v1 = writerDaqsystem(name, metadataIds)
% +daq/system.m newdocument: base.name the system's name, the real session;
% set_dependency_value fills the template's filenavigator_id and daqreader_id;
% add_dependency_value_n appends daqmetadatareader_id_1..N beside the
% template's own empty daqmetadatareader_id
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
% +file/navigator.m newdocument: the four fields, cell2str'd lists ('' for
% none); the session is the navigator's; base.name the template's ''
v1 = withBase('filenavigator', 'nav_1', 'sess_0001', '');
v1.filenavigator = struct('ndi_filenavigator_class', cls, 'fileparameters', fileParams, ...
    'epochprobemap_class', mapClass, 'epochprobemap_fileparameters', mapParams);
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerDaqreader(cls, sessionId)
% +daq/reader.m newdocument: the class; base.session_id ndi.session.empty_id()
% (a corpus document holds the session it was added to)
v1 = withBase('daqreader', 'rdr_1', sessionId, '');
v1.daqreader = struct('ndi_daqreader_class', cls);
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerDaqreaderNdr()
% +daq/+reader/+mfdaq/ndr.m newdocument: the daqreader class, the reader
% string, the NDR class (the same class); superclasses base, daqreader
v1 = withBase('daqreader_ndr', 'rdr_ndr', emptySessionId(), '');
v1.daqreader = struct('ndi_daqreader_class', 'ndi.daq.reader.mfdaq.ndr');
v1.daqreader_ndr = struct('ndr_reader_string', 'dabrowska', ...
    'ndi_daqreader_ndr_class', 'ndi.daq.reader.mfdaq.ndr');
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerDaqmetadatareader()
% +daq/metadatareader.m newdocument
v1 = withBase('daqmetadatareader', 'mdr_1', emptySessionId(), '');
v1.daqmetadatareader = struct('ndi_daqmetadatareader_class', ...
    'ndi.daq.metadatareader.NewStimStims', 'tab_separated_file_parameter', 'stims.mat');
v1 = jsondecode(jsonencode(v1));
end

function v1 = channelRule()
% +time/syncrule.m newdocument for commonTriggersOverlappingEpochs.m:36
v1 = writerSyncrule('rule_ct', ...
    'ndi.time.syncrule.commonTriggersOverlappingEpochs', struct( ...
    'daqsystem1_name', 'vhtaste_sync', 'daqsystem2_name', 'vhtaste_bpod', ...
    'daqsystem_ch1', 'dep1', 'daqsystem_ch2', 'mk1', 'epochclocktype', 'dev_local_time', ...
    'minEmbeddedFileOverlap', 1, 'errorOnFailure', true));
end

function p = filefindParameters()
p = struct('number_fullpath_matches', 1, 'syncfilename', 'vhintan_intan2spike2time.txt', ...
    'daqsystem1', 'vhintan', 'daqsystem2', 'vhvis_spike2');
end

function v1 = writerSyncrule(id, cls, params)
% +time/syncrule.m newdocument: the class and the rule's parameters; the
% corpora hold the session the rule was added to
v1 = withBase('syncrule', id, 'sess_0001', '');
v1.syncrule = struct('ndi_syncrule_class', cls, 'parameters', params);
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerSyncgraph(ruleIds)
% +time/syncgraph.m newdocument: the class, the real session, and
% add_dependency_value_n('syncrule_id', ...) per rule (the template declares
% no edge)
v1 = withBase('syncgraph', 'graph_1', 'sess_0001', '');
v1.depends_on = struct('name', arrayfun(@(k) sprintf('syncrule_id_%d', k), ...
    1:numel(ruleIds), 'UniformOutput', false), 'value', ruleIds);
v1.syncgraph = struct('ndi_syncgraph_class', 'ndi.time.syncgraph');
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerProbeLocation(id, node, name)
% +setup/+conv/+dabrowska/doImport.m: ndi.document('probe_location',
% 'probe_location', struct(ontology_name, name)) + session.newdocument(), then
% set_dependency_value('probe_id', ...)
v1 = withBase('probe_location', id, 'sess_0001', '');
v1.depends_on.value = 'probe_1';
v1.probe_location = struct('ontology_name', node, 'name', name);
v1 = jsondecode(jsonencode(v1));
end
