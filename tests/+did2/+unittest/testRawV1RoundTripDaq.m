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
% the configuration shape: on a schema that keeps the configuration classes
% (did2.unittest.helpers.useConfigurationSchema; [DAQ setup is statements about
% the rig], [clock alignment setup is statements about the rigs], Jess Haley,
% 2026-12-10, retire them on the flat-switch schema, where testStatedRigs
% tests the stated shape)
did2.unittest.helpers.useConfigurationSchema(testCase);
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
f = writerFixtures();
for k = 1:size(f, 1)
    [label, v1, outcome] = f{k, :};
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    switch outcome
        case 'converted'
            verifyEmpty(testCase, out.passthrough, [label ': converted, not passed through']);
            verifyGreaterThan(testCase, numel(out.migrated), 1, [label ': the document and its parts']);
        case 'passthrough'
            verifyEqual(testCase, numel(out.passthrough), 1, [label ': a pass-1 passthrough']);
            verifyEqual(testCase, numel(out.migrated), 1, label);
            % handed on to its batch pass exactly as v1 wrote it, stamped
            % did_v1 ([handed-on are v1 as written], Jess Haley, 2026-11-03); INVERTED: it was a did_v2 passthrough
            verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), ...
                'did_v1', [label ': handed on as v1']);
    end
    r = did2.convert.roundtrip.check(v1, out.migrated);
    % a handed-on document round trips as the v1 document it is
    verifyEqual(testCase, r.carried, strcmp(outcome, 'passthrough'), label);
    verifyRoundTrip(testCase, r, label, findingsFor(label));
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

function testTheFilefindFoldRoundTrips(testCase)
% pass 1 passes a filefind rule through; did2.convert.resolveClockAlignment
% resolves its two system NAMES to the migrated acquisition systems and re-runs
% the migrator: a configuration linking the two systems (from, to) and its
% software. The rule is rebuilt from those and the two systems.
for path = {'raw'}
    [batch, rule] = filefindBatch();
    out = runRaw(batch);
    out = did2.convert.resolveClockAlignment(out, 'Validate', false, 'TargetVersion', 'did_v2');
    verifyEqual(testCase, out.clock_alignment_fold.syncrule_configurations_folded, 1, path{1});
    docs = foldDocs(out, rule.base.id);
    verifyNotEmpty(testCase, docs, path{1});
    r = did2.convert.roundtrip.check(rule, docs);
    verifyFalse(testCase, r.carried, path{1});
    verifyRoundTrip(testCase, r, ['the filefind fold, ' path{1}], {});
    for p = {'syncrule.parameters.daqsystem1', 'syncrule.parameters.daqsystem2', ...
            'syncrule.parameters.syncfilename', 'syncrule.parameters.number_fullpath_matches'}
        verifyTrue(testCase, any(strcmp(p{1}, r.matched)), sprintf('%s: %s not matched', path{1}, p{1}));
    end
end
end

function testTheChannelRuleFoldRoundTrips(testCase)
% a commonTriggersOverlappingEpochs rule: its systems are the from / to edges
% (daqsystem1_name, daqsystem2_name), its trigger channels and errorOnFailure
% method parameters; the v1 rule rebuilds exactly
for path = {'raw'}
    rule = channelRule();
    batch = {writerDaqsystem('vhtaste_sync', {}), writerDaqsystem('vhtaste_bpod', {'mdr_1'}), rule};
    out = runRaw(batch);
    out = did2.convert.resolveClockAlignment(out, 'Validate', false, 'TargetVersion', 'did_v2');
    verifyEqual(testCase, out.clock_alignment_fold.syncrule_configurations_folded, 1, path{1});
    docs = foldDocs(out, rule.base.id);
    verifyNotEmpty(testCase, docs, path{1});
    r = did2.convert.roundtrip.check(rule, docs);
    verifyFalse(testCase, r.carried, path{1});
    verifyRoundTrip(testCase, r, ['the channel rule fold, ' path{1}], {});
    for p = {'syncrule.parameters.daqsystem1_name', 'syncrule.parameters.daqsystem2_name', ...
            'syncrule.parameters.daqsystem_ch1', 'syncrule.parameters.daqsystem_ch2', ...
            'syncrule.parameters.epochclocktype', 'syncrule.parameters.minEmbeddedFileOverlap', ...
            'syncrule.parameters.errorOnFailure'}
        verifyTrue(testCase, any(strcmp(p{1}, r.matched)), sprintf('%s: %s not matched', path{1}, p{1}));
    end
end
end

function testTheTriggerChannelsRoundTripUnderEitherLabel(testCase)
% Decided by Jess Haley, 2026-10-30, did-schema V_eta_go_forward_class_audit.md
% [trigger channels named by their link]: the migrator labels the channels
% 'from trigger channel' (v1 daqsystem_ch1) and 'to trigger channel'
% (daqsystem_ch2); a configuration migrated before holds them as 'daqsystem
% ch1' / 'daqsystem ch2'. The round trip rebuilds the v1 rule from either; a
% configuration holding one channel under both labels is reported.
rule = channelRule();
batch = {writerDaqsystem('vhtaste_sync', {}), writerDaqsystem('vhtaste_bpod', {'mdr_1'}), rule};
out = did2.convert.resolveClockAlignment(runRaw(batch), 'Validate', false, 'TargetVersion', 'did_v2');
docs = foldDocs(out, did2.document.idOf(rule));
assertNotEmpty(testCase, docs);
bodies = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
names = parameterNames(bodies{1});
% the registry's labels of EMPTY:0000433 / EMPTY:0000434 ([sync configuration
% edges are input and output] renames them 'input trigger channel' / 'output
% trigger channel')
[~, ~, inLabel, outLabel] = did2.unittest.helpers.syncEdgeNames();
verifyTrue(testCase, all(ismember({inLabel, outLabel}, names)), ...
    strjoin(names, ', '));
verifyFalse(testCase, any(ismember({'daqsystem ch1', 'daqsystem ch2'}, names)), ...
    strjoin(names, ', '));
% every label a configuration may hold: the v1 names (before [trigger channels
% named by their link]), from / to (before [sync configuration edges are input
% and output]) and input / output
for lab = {{'daqsystem ch1', 'daqsystem ch2'}, {'from trigger channel', 'to trigger channel'}, ...
        {'input trigger channel', 'output trigger channel'}}
    old = bodies;
    old{1} = relabelParameter(old{1}, inLabel, lab{1}{1});
    old{1} = relabelParameter(old{1}, outLabel, lab{1}{2});
    label = sprintf('the channel rule under "%s" / "%s"', lab{1}{:});
    r = did2.convert.roundtrip.check(rule, old);
    verifyFalse(testCase, r.carried, label);
    verifyRoundTrip(testCase, r, label, {});
    for p = {'syncrule.parameters.daqsystem_ch1', 'syncrule.parameters.daqsystem_ch2'}
        verifyTrue(testCase, any(strcmp(p{1}, r.matched)), sprintf('%s: %s not matched', label, p{1}));
    end
end
% one channel under both labels
both = bodies;
both{1} = duplicateParameter(both{1}, inLabel, 'daqsystem ch1');
r = did2.convert.roundtrip.check(rule, both);
verifyTrue(testCase, any(contains(r.unplaced, 'daqsystem_ch1 is stated twice')), ...
    strjoin(r.unplaced, '; '));
end

function testTheRigsRoundTripUnderEitherEdgeName(testCase)
% [sync configuration edges are input and output] (Decided by Jess Haley,
% 2026-11-10): the migrator writes the edges the loaded schema declares --
% from / to on did-schema main, input_id / output_id on a copy that renames
% them (did2.unittest.helpers.syncEdgeSchema) -- and the round trip rebuilds
% the v1 rule's two system names, in order, from either
for renamed = [false true]
    if renamed
        did2.unittest.helpers.syncEdgeSchema(testCase);
    end
    [inEdge, outEdge] = did2.unittest.helpers.syncEdgeNames();
    label = sprintf('the channel rule, edges %s / %s', inEdge, outEdge);
    rule = channelRule();
    batch = {writerDaqsystem('vhtaste_sync', {}), writerDaqsystem('vhtaste_bpod', {'mdr_1'}), rule};
    out = did2.convert.resolveClockAlignment(runRaw(batch), 'Validate', false, 'TargetVersion', 'did_v2');
    cfg = docWithId(out, rule.base.id);
    assertNotEmpty(testCase, cfg, label);
    verifyNumElements(testCase, edgesOf(cfg, inEdge), 1, label);
    verifyNumElements(testCase, edgesOf(cfg, outEdge), 1, label);
    other = setdiff({'input_id', 'output_id', 'from_acquisition_system_id', ...
        'to_acquisition_system_id'}, {inEdge, outEdge});
    for o = other
        verifyEmpty(testCase, edgesOf(cfg, o{1}), sprintf('%s: also wrote %s', label, o{1}));
    end
    docs = foldDocs(out, rule.base.id);
    r = did2.convert.roundtrip.check(rule, docs);
    verifyFalse(testCase, r.carried, label);
    verifyRoundTrip(testCase, r, label, {});
    for p = {'syncrule.parameters.daqsystem1_name', 'syncrule.parameters.daqsystem2_name'}
        verifyTrue(testCase, any(strcmp(p{1}, r.matched)), sprintf('%s: %s not matched', label, p{1}));
    end
end
end

function testErrorOnFailureRoundTripsUnderEitherLabel(testCase)
% [sync rule terms] (Jess Haley, 2026-11-06): the migrator writes v1
% errorOnFailure as EMPTY:0000435 'error on failure', its logical value kept;
% a configuration migrated before holds it as 'errorOnFailure'. The round trip
% rebuilds the v1 rule from either.
rule = channelRule();
batch = {writerDaqsystem('vhtaste_sync', {}), writerDaqsystem('vhtaste_bpod', {'mdr_1'}), rule};
out = did2.convert.resolveClockAlignment(runRaw(batch), 'Validate', false, 'TargetVersion', 'did_v2');
docs = foldDocs(out, did2.document.idOf(rule));
assertNotEmpty(testCase, docs);
bodies = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
c = methodParameters(bodies{1});
names = cellfun(@(e) char(e.variable.name), c, 'UniformOutput', false);
ix = find(strcmp(names, 'error on failure'));
assertNumElements(testCase, ix, 1, strjoin(names, ', '));
verifyEqual(testCase, char(c{ix}.variable.node), 'EMPTY:0000435');
verifyEqual(testCase, c{ix}.logical, true);
verifyFalse(testCase, any(strcmp(names, 'errorOnFailure')), strjoin(names, ', '));
old = bodies;
old{1} = relabelParameter(old{1}, 'error on failure', 'errorOnFailure');
r = did2.convert.roundtrip.check(rule, old);
verifyFalse(testCase, r.carried);
verifyRoundTrip(testCase, r, 'the channel rule under the v1 errorOnFailure label', {});
verifyTrue(testCase, any(strcmp('syncrule.parameters.errorOnFailure', r.matched)), ...
    'errorOnFailure not matched');
end

function testANumericErrorOnFailureRoundTrips(testCase)
% [sync rule terms] (Jess Haley, 2026-11-06): a numeric v1 errorOnFailure is
% written as EMPTY:0000435 'error on failure' with its number as a quantity;
% the round trip rebuilds the number, not a logical.
rule = channelRule();
rule.syncrule.parameters.errorOnFailure = 1;
batch = {writerDaqsystem('vhtaste_sync', {}), writerDaqsystem('vhtaste_bpod', {'mdr_1'}), rule};
out = did2.convert.resolveClockAlignment(runRaw(batch), 'Validate', false, 'TargetVersion', 'did_v2');
docs = foldDocs(out, did2.document.idOf(rule));
assertNotEmpty(testCase, docs);
bodies = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
c = methodParameters(bodies{1});
names = cellfun(@(e) char(e.variable.name), c, 'UniformOutput', false);
ix = find(strcmp(names, 'error on failure'));
assertNumElements(testCase, ix, 1, strjoin(names, ', '));
verifyEqual(testCase, char(c{ix}.variable.node), 'EMPTY:0000435');
verifyEqual(testCase, c{ix}.numeric, 1);   % the new numeric shape
r = did2.convert.roundtrip.check(rule, docs);
verifyFalse(testCase, r.carried);
verifyRoundTrip(testCase, r, 'the channel rule with a numeric errorOnFailure', {});
verifyTrue(testCase, any(strcmp('syncrule.parameters.errorOnFailure', r.matched)), ...
    'errorOnFailure not matched');
end

function c = methodParameters(body)
c = did2.document.blockOf(body, 'clock_alignment_configuration').method.parameters;
if isstruct(c); c = num2cell(reshape(c, 1, [])); end
end

function body = setMethodParameters(body, c)
% either layout: the block (nested), or the top-level `method` (flat, did-schema #414)
m = did2.document.blockOf(body, 'clock_alignment_configuration').method;
m.parameters = c;
body = did2.unittest.helpers.withField(body, 'clock_alignment_configuration', 'method', m);
end

function names = parameterNames(body)
c = methodParameters(body);
names = cellfun(@(e) char(e.variable.name), c, 'UniformOutput', false);
end

function body = relabelParameter(body, from, to)
c = methodParameters(body);
for k = 1:numel(c)
    if strcmp(char(c{k}.variable.name), from)
        c{k}.variable.name = to;
    end
end
body = setMethodParameters(body, c);
end

function body = duplicateParameter(body, name, asName)
c = methodParameters(body);
for k = 1:numel(c)
    if strcmp(char(c{k}.variable.name), name)
        e = c{k};
        e.variable.name = asName;
        c{end+1} = e; %#ok<AGROW>
        break;
    end
end
body = setMethodParameters(body, c);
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
out = runRaw(v1);
verifyEmpty(testCase, out.passthrough);
verifyGreaterThan(testCase, numel(out.migrated), 1);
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

function testADroppedEdgeIsReportedLost(testCase)
% a v1 metadata reader the acquisition_system no longer names
v1 = writerDaqsystem('vhvis_spike2', {'mdr_1', 'mdr_2'});
out = runRaw(v1);
docs = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
for k = 1:numel(docs)
    if did2.convert.isAcquisitionConfiguration(docs{k}.document_class.class_name)
        keep = ~strcmp({docs{k}.depends_on.document_id}, 'mdr_2');
        docs{k}.depends_on = docs{k}.depends_on(keep);
    end
end
r = did2.convert.roundtrip.check(v1, docs);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(startsWith({r.lost.path}, 'depends_on(5)')), describeLost(r));
end

function testTheRigsDeviceRoundTripsAndIsChecked(testCase)
% Jess Haley 2026-11-19 [acquisition system is a device entity], [migration
% mints the device by name] (did-schema docs/plans/did_v2_standing_wiring_plan.md):
% the daqsystem becomes the acquisition_system, its software and the rig's
% device entity, named by the v1 rig name in `name` only, with no
% local_identifier ([local identifier required only where looked up], Jess
% Haley, 2026-11-19, did-schema did_v2_go_forward_class_audit.md). The
% device holds nothing v1 does not, so the round trip rebuilds the daqsystem
% exactly; a device renamed, holding more (a local_identifier included), or
% missing is reported.
v1 = writerDaqsystem('vhvis_spike2', {'mdr_1'});
docs = cellfun(@(d) d.toStruct(), runRaw(v1).migrated, 'UniformOutput', false);
classes = cellfun(@(d) char(did2.unittest.helpers.classKey(d)), docs, 'UniformOutput', false);
verifyEqual(testCase, classes, rigClasses({did2.convert.acquisitionConfigurationClass(), 'software', 'device'}));
dev = docs{strcmp(classes, 'device')};
verifyEqual(testCase, char(did2.document.blockOf(dev, 'entity').name), 'vhvis_spike2');
verifyTrue(testCase, ~isfield(did2.document.blockOf(dev, 'entity'), 'local_identifier') || isempty(did2.document.blockOf(dev, 'entity').local_identifier), ...
    'the rig''s device writes name only');
r = did2.convert.roundtrip.check(v1, docs);
verifyRoundTrip(testCase, r, 'daqsystem with its device', {});
verifyEmpty(testCase, r.unplaced);
renamed = docs;
ix = find(strcmp(classes, 'device'));   % either layout below (did2.unittest.helpers.withField)
renamed{ix} = did2.unittest.helpers.withField(renamed{ix}, 'entity', 'name', 'another rig');
r = did2.convert.roundtrip.check(v1, renamed);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(contains(r.unplaced, 'not named by the rig name')), strjoin(r.unplaced, ' | '));
more = docs;
more{ix} = did2.unittest.helpers.withField(more{ix}, 'entity', 'notes', 'a note v1 never wrote');
r = did2.convert.roundtrip.check(v1, more);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(contains(r.unplaced, 'entity.notes')), strjoin(r.unplaced, ' | '));
% the device's shape before [local identifier required only where looked up]:
% a local_identifier, even the rig name, is more than the migration writes
lid = docs;
lid{ix} = did2.unittest.helpers.withField(lid{ix}, 'entity', 'local_identifier', 'vhvis_spike2');
r = did2.convert.roundtrip.check(v1, lid);
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(contains(r.unplaced, 'entity.local_identifier')), strjoin(r.unplaced, ' | '));
r = did2.convert.roundtrip.check(v1, docs(~strcmp(classes, 'device')));
verifyFalse(testCase, r.ok);
verifyTrue(testCase, any(contains(r.unplaced, 'was not emitted')), strjoin(r.unplaced, ' | '));
end

function testTheConfigurationRoundTripsUnderEitherClassName(testCase)
% Decided by Jess Haley, 2026-11-19 [acquisition configuration renamed]
% (did-schema docs/plans/did_v2_standing_wiring_plan.md): `acquisition_system`
% is renamed `acquisition_configuration`. DID-matlab reads both names before
% did-schema renames the class, so the daqsystem round trip, and the sync
% rule's (which finds its rigs through rigSystem), rebuild v1 exactly from a
% configuration under either name.
% the two migrations below and the round trips are one run for the session
% ledger (did2.convert.sessionLedger 'pass'): where membership is stated the
% second v1_to_v2 call must not forget the sessions the first one noted
asPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
names = did2.convert.acquisitionConfigurationNames();
verifyEqual(testCase, names, {'acquisition_configuration', 'acquisition_system'});
verifyTrue(testCase, all(cellfun(@did2.convert.isAcquisitionConfiguration, names)));
verifyFalse(testCase, did2.convert.isAcquisitionConfiguration('acquisition_reader'));
v1 = writerDaqsystem('vhvis_spike2', {'mdr_1'});
docs = cellfun(@(d) d.toStruct(), runRaw(v1).migrated, 'UniformOutput', false);
rule = channelRule();
batch = {writerDaqsystem('vhtaste_sync', {}), writerDaqsystem('vhtaste_bpod', {'mdr_1'}), rule};
out = did2.convert.resolveClockAlignment(runRaw(batch), 'Validate', false, 'TargetVersion', 'did_v2');
ruleDocs = cellfun(@toStructIf, foldDocs(out, rule.base.id), 'UniformOutput', false);
assertNotEmpty(testCase, ruleDocs);
for n = names
    label = ['daqsystem as ' n{1}];
    relabelled = cellfun(@(d) relabelConfiguration(d, n{1}), docs, 'UniformOutput', false);
    verifyTrue(testCase, any(cellfun(@(d) strcmp(char(d.document_class.class_name), n{1}), ...
        relabelled)), [label ': no configuration under that name']);
    r = did2.convert.roundtrip.check(v1, relabelled);
    verifyRoundTrip(testCase, r, label, {});
    label = ['the channel rule, rigs as ' n{1}];
    relabelled = cellfun(@(d) relabelConfiguration(d, n{1}), ruleDocs, 'UniformOutput', false);
    r = did2.convert.roundtrip.check(rule, relabelled);
    verifyRoundTrip(testCase, r, label, {});
end
end

function testARenamedSchemaWritesAcquisitionConfiguration(testCase)
% [acquisition configuration renamed] (Jess Haley, 2026-11-19): the migrator
% writes the class the loaded schema holds. On a copy of the loaded schema
% that renames the class (did2.unittest.helpers.acquisitionConfigurationSchema)
% a daqsystem becomes an `acquisition_configuration` that validates, its
% round trip rebuilds v1 exactly, and the clock fold finds the two rigs a
% channel rule names under the new name.
did2.unittest.helpers.acquisitionConfigurationSchema(testCase);
v1 = writerDaqsystem('vhvis_spike2', {'mdr_1'});
docs = cellfun(@(d) d.toStruct(), runRaw(v1).migrated, 'UniformOutput', false);
classes = cellfun(@(d) char(did2.unittest.helpers.classKey(d)), docs, 'UniformOutput', false);
verifyEqual(testCase, classes, rigClasses({'acquisition_configuration', 'software', 'device'}));
cfg = docs{1};
verifyEqual(testCase, char(did2.document.blockOf(cfg, 'acquisition_configuration').name), 'vhvis_spike2');
verifyFalse(testCase, isfield(cfg, 'acquisition_system'));
validated = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEqual(testCase, validated.summary.quarantine_count, 0, 'quarantined under the renamed schema');
r = did2.convert.roundtrip.check(v1, docs);
verifyRoundTrip(testCase, r, 'daqsystem as acquisition_configuration', {});
rule = channelRule();
batch = {writerDaqsystem('vhtaste_sync', {}), writerDaqsystem('vhtaste_bpod', {'mdr_1'}), rule};
out = did2.convert.resolveClockAlignment(runRaw(batch), 'Validate', false, 'TargetVersion', 'did_v2');
[inEdge, outEdge] = did2.unittest.helpers.syncEdgeNames();
c = docWithId(out, rule.base.id);
assertNotEmpty(testCase, c, 'the rule did not fold');
verifyNumElements(testCase, edgesOf(c, inEdge), 1, inEdge);
verifyNumElements(testCase, edgesOf(c, outEdge), 1, outEdge);
r = did2.convert.roundtrip.check(rule, foldDocs(out, rule.base.id));
verifyRoundTrip(testCase, r, 'the channel rule, rigs as acquisition_configuration', {});
end

function d = toStructIf(d)
if isa(d, 'did2.document')
    d = d.toStruct();
end
end

function d = relabelConfiguration(d, name)
% D with its configuration class (either name) and its block under NAME
if ~isstruct(d) || ~isfield(d, 'document_class')
    return;
end
cls = char(d.document_class.class_name);
if ~did2.convert.isAcquisitionConfiguration(cls) || strcmp(cls, name)
    return;
end
d.document_class.class_name = name;
if isfield(d, cls)
    d.(name) = d.(cls);
    d = rmfield(d, cls);
end
end

function testAMissingOrExtraDocumentIsUnplaced(testCase)
f = writerFixtures();
for label = {'daqsystem, one metadata reader', 'syncgraph, two rules', 'probe_location, Dabrowska'}
    v1 = f{strcmp(f(:, 1), label{1}), 2};
    docs = runRaw(v1).migrated;
    % one document short (the software entity, or the session anchor)
    r = did2.convert.roundtrip.check(v1, docs(1));
    verifyFalse(testCase, r.ok, label{1});
    verifyNotEmpty(testCase, r.unplaced, label{1});
    % a stray document
    stray = runRaw(writerDaqmetadatareader()).migrated;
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
    'daqreader with a base.name', 'base.name', ...
        'V2 writes no base.name (#73 item 54); the writer leaves it '''' (as subject 4a)'; ...
    'filenavigator, unbraced pattern', 'filenavigator.fileparameters', ...
        'a pattern not written by cell2str is read as one pattern and written back braced'};
end

function testKnownFindingsAreReported(testCase)
cases = {'daqreader with a base.name', setIn(writerDaqreader('ndi.daq.reader.mfdaq.intan', emptySessionId()), ...
        {'base', 'name'}, 'intan reader'); ...
    'filenavigator, unbraced pattern', setIn(writerFilenavigator('ndi.file.navigator', ...
        '#\.mat\>', 'ndi.epoch.epochprobemap_daqsystem', ''), {'base', 'name'}, '')};
% (the case 'probe_location, a label not the registry''s' moved to
% testATermNameComparesByNode, INVERTED 2026-10-29: [term names compare by
% node])
for k = 1:size(cases, 1)
    [label, v1] = cases{k, :};
    v1 = jsondecode(jsonencode(v1));
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    verifyEmpty(testCase, out.passthrough, [label ': converted, as today']);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyRoundTrip(testCase, r, label, findingsFor(label));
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

function m = edgeMap(b)
% name -> id, whichever key holds it
m = struct();
if ~isfield(b, 'depends_on'); return; end
d = b.depends_on;
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    e = d{k};
    v = '';
    for key = {'document_id', 'value', 'id'}
        if isfield(e, key{1}) && ~isempty(e.(key{1}))
            v = char(e.(key{1}));
            break;
        end
    end
    m.(matlab.lang.makeValidName(char(e.name))) = v;
end
end

function s = rmfieldIf(s, f)
if isfield(s, f); s = rmfield(s, f); end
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

function docs = foldDocs(out, ruleId)
%FOLDDOCS The configuration the rule folded into, its software and the
%   acquisition systems its from / to edges name.
docs = {};
cfg = docWithId(out, ruleId);
if isempty(cfg) || ~strcmp(char(did2.unittest.helpers.classKey(cfg)), ...
        'clock_alignment_configuration')
    return;
end
docs = {cfg};
for sw = edgesOf(cfg, 'software_id')
    docs{end+1} = docWithId(out, sw{1}); %#ok<AGROW>
end
for role = {'input_id', 'output_id', 'from_acquisition_system_id', 'to_acquisition_system_id'}
    for s = edgesOf(cfg, role{1})
        d = docWithId(out, s{1});
        docs{end+1} = d; %#ok<AGROW>
        if isempty(d) || did2.convert.isAcquisitionConfiguration(char(did2.unittest.helpers.classKey(d)))
            continue;
        end
        % the end names the rig's device entity ([a rig's clock belongs to its
        % device], Jess Haley 2026-11-19): the system is the acquisition_system
        % naming it by `device_id`
        for k = 1:numel(out.migrated)
            c = out.migrated{k};
            if did2.convert.isAcquisitionConfiguration(char(did2.unittest.helpers.classKey(c))) ...
                    && any(strcmp(edgesOf(c, 'device_id'), s{1}))
                docs{end+1} = c; %#ok<AGROW>
            end
        end
    end
end
end

% ===================== fixtures, from the WRITERS =========================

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
% {label, v1, 'converted' | 'passthrough'}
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
        'ndi.epoch.epochprobemap_daqsystem', ''), 'converted'; ...
    'daqreader, empty session', writerDaqreader('ndi.daq.reader.mfdaq.intan', emptySessionId()), 'converted'; ...
    'daqreader, corpus session', writerDaqreader('ndi.daq.reader.mfdaq.cedspike2', 'sess_0001'), 'converted'; ...
    'daqreader_ndr', writerDaqreaderNdr(), 'converted'; ...
    'daqmetadatareader', writerDaqmetadatareader(), 'converted'; ...
    'syncrule, filematch', writerSyncrule('rule_fm', 'ndi.time.syncrule.filematch', ...
        struct('number_fullpath_matches', 2)), 'converted'; ...
    'syncrule, filefind', writerSyncrule('rule_ff', 'ndi.time.syncrule.filefind', ...
        filefindParameters()), 'passthrough'; ...
    'syncrule, commonTriggersOverlappingEpochs', channelRule(), 'passthrough'; ...
    'syncgraph, two rules', writerSyncgraph({'rule_ff', 'rule_fm'}), 'converted'; ...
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

function [batch, rule] = filefindBatch()
%FILEFINDBATCH The two acquisition systems a filefind rule names (each with
%   its navigator and reader), and the rule, in one session.
rule = writerSyncrule('rule_ff', 'ndi.time.syncrule.filefind', filefindParameters());
batch = {writerDaqsystem('vhintan', {}), writerDaqsystem('vhvis_spike2', {'mdr_1'}), rule};
end

function c = rigClasses(c)
% the classes a converted daqsystem emits: C, and, where the migration writes
% it (did2.convert.writesParticipation), the rig device's "participates in"
% relation to its session ([every rig states its session], Jess Haley,
% 2026-12-11), which the round trip accounts for
if did2.convert.writesParticipation()
    c{end+1} = 'directed_relation';
end
end
