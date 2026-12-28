function tests = testMigratorsJRigs
%TESTMIGRATORSJRIGS A v1 daqsystem and its parts, migrated as a stated rig.
%
%   The tests of testMigratorsJDaqConfiguration whose subject is not the
%   configuration shape, moved to the stated shape when that shape was
%   removed (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-15 [configuration shape removed]: "tests that check something
%   else move to the stated shape"). A rig is its `device` entity, keeping the
%   v1 daqsystem's id, with its "participates in" relation and its "epoch
%   file format" assertions ([DAQ setup is statements about the rig],
%   2026-12-10; [every rig states its session], [rig v1 ids go to their
%   assertions], [rig output file format assertions], 2026-12-11). Each rig is
%   migrated with the navigator and reader it names
%   (did2.unittest.helpers.withStatedRigParts) unless the test says
%   otherwise. testStatedRigs holds the rest of the stated rig's tests.
%
%   Written without MATLAB; CI is the first run.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== the rig's device =====================================

function testTheRigsDeviceIsNamedByTheRigOnly(testCase)
% [acquisition system is a device entity], [migration mints the device by
% name] (Jess Haley, 2026-11-19, did-schema
% docs/plans/did_v2_standing_wiring_plan.md); [local identifier required only
% where looked up] (2026-11-19): the device writes `name` only. Stated, it
% keeps the daqsystem's id ([DAQ setup is statements about the rig]).
out = runJ(daqsystemV1('ndi.daq.system.mfdaq'));
dev = firstOfClass(out, 'device');
assertNotEmpty(testCase, dev, 'the daqsystem states no device entity');
verifyEqual(testCase, char(did2.document.idOf(dev)), 'system_id_1');
verifyEqual(testCase, dev.get('name'), 'intan1');
b = did2.document.blockOf(dev.toStruct(), 'entity');
verifyTrue(testCase, ~isfield(b, 'local_identifier') || isempty(b.local_identifier), ...
    'the rig''s device writes name only, no local_identifier');
end

function testTwoSessionsRigsOfOneNameAreTwoDevices(testCase)
% [one device per session] (Jess Haley, 2026-11-19): v1 records no serial
% number, so two sessions' rigs of one name are not known to be one board
% (T18); each session's daqsystem states its own device.
a = daqsystemV1('ndi.daq.system.mfdaq');
b = a;
b.base.id = 'system_id_2';
b.base.session_id = 'session_id_2';
b.depends_on(1).id = 'nav_id_2';
b.depends_on(2).id = 'reader_id_2';
out = runJ({a, b});
devs = out.migrated(cellfun(@(d) strcmp(did2.unittest.helpers.classKey(d), 'device'), out.migrated));
verifyNumElements(testCase, devs, 2);
verifyEqual(testCase, sort(cellfun(@(d) char(did2.document.idOf(d)), devs, 'UniformOutput', false)), ...
    {'system_id_1', 'system_id_2'});
end

function testTheRigsDeviceParticipatesInItsSession(testCase)
% [every rig states its session] (Decided by Jess Haley, 2026-12-11): where
% membership is stated, the rig's device has one "participates in"
% (RO:0000056) relation to the session of its v1 daqsystem's base.session_id;
% its id is derived from the device and the session, so two runs agree; the
% run's notes count it. On a schema that stores the session nothing is
% written.
out = runJ(daqsystemV1('ndi.daq.system.mfdaq'));
rels = participation(out);
if ~did2.convert.writesParticipation()
    verifyEmpty(testCase, rels, 'no participates_in relation where the session is stored');
    return;
end
assertNumElements(testCase, rels, 1, 'the rig device states its session once');
rb = rels{1}.toStruct();
verifyEqual(testCase, depValue(rels{1}, 'child_id'), 'system_id_1');
verifyEqual(testCase, depValue(rels{1}, 'parent_id'), 'session_id_1');
verifyGreaterThanOrEqual(testCase, out.summary.migration_notes.session_participation_stated.count, 1);
again = participation(runJ(daqsystemV1('ndi.daq.system.mfdaq')));
assertNumElements(testCase, again, 1);
verifyEqual(testCase, did2.document.idOf(again{1}.toStruct()), did2.document.idOf(rb), ...
    'the relation''s id is derived, not random');
end

% ===================== its epoch files =====================================

% [rig output file format assertions], [epoch file format variable], [terms
% owed by today's decisions] (1) (Jess Haley, 2026-12-11): one assertion per
% kind of file the rig's epochs hold, variable "epoch file format", term the
% format, a condition, variable "Regular expression" (EDAM:data_1352),
% holding the translated file pattern ([file patterns are I-Regexp], [epochs
% are equal stems]); its role condition is testEachRigFileKindStatesItsRole.
function testTheRigStatesItsEpochFileFormats(testCase)
nav = navigatorV1('nav_id_1', 'ndi.file.navigator.epochdir', ...
    '{ ''reference.txt'', ''.*\.rhd\>'', ''vhintan_channelgrouping.txt'', ''vhintan_intan2spike2time.txt'' }', ...
    'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', '{ ''vhintan_channelgrouping.txt'' }');
out = runJ({nav, readerV1('reader_id_1', 'ndi.daq.reader.mfdaq.intan'), daqsystemV1('ndi.daq.system.mfdaq')});
texts = assertionsAbout(out, 'system_id_1');
verifyNumElements(testCase, texts, 4, 'one assertion per file kind');
expect = {
    'VH-Lab reference list format',     '([^/]+)/reference\\.txt'
    'Intan RHD format',                 '([^/]+)/[^/]*\\.rhd'
    'VH-Lab channel grouping format',   '([^/]+)/vhintan_channelgrouping\\.txt'
    'linear clock mapping text format', '([^/]+)/vhintan_intan2spike2time\\.txt'};
for e = 1:size(expect, 1)
    hit = texts(contains(texts, ['"' expect{e, 1} '"']));
    verifyNumElements(testCase, hit, 1, expect{e, 1});
    if isscalar(hit)
        verifyTrue(testCase, contains(hit{1}, '"epoch file format"'), expect{e, 1});
        verifyTrue(testCase, contains(hit{1}, '"Regular expression"'), expect{e, 1});
        verifyTrue(testCase, contains(hit{1}, ['"' expect{e, 2} '"']), expect{e, 1});
    end
end
% without its navigator in the batch the rig is carried (carry-213) and
% states no file format
alone = did2.convert.v1_to_v2({daqsystemV1('ndi.daq.system.mfdaq')}, 'Validate', false, ...
    'TargetVersion', 'did_v2');
for k = 1:numel(alone.migrated)
    verifyFalse(testCase, contains(jsonencode(alone.migrated{k}.toStruct()), '"epoch file format"'));
end
verifyEqual(testCase, char(alone.migrated{1}.get('document_class.schema_version')), 'did_v1');
end

% [rig file kinds state their role] (Jess Haley, 2026-12-27): each epoch file
% format assertion carries a second condition, "epoch file role"
% (EMPTY:0000600), one term of did-schema's closed list (condition_bindings
% `epoch file role`). [a file's role is what it holds] (Jess Haley,
% 2026-12-28): the role names what the file holds, not which v1 document
% opens it, so a kind that keeps a v1 id keeps its own role:
% reference.txt probe map, vhintan_intan2spike2time.txt clock
% synchronization, verticalblanking.txt and stimtimes.txt stimulus events
% (did2.convert.rigFileFormat). The Intan rig holds two probe-map kinds.
% The navigator's id still goes to v1's own probe-map pattern's kind ([rig v1
% ids by own file; syncgraph rebuilt] (1)): on the visual stimulus rig,
% stimtimes.txt, whose role is stimulus events.
function testEachRigFileKindStatesItsRole(testCase)
nav = navigatorV1('nav_id_1', 'ndi.file.navigator.epochdir', ...
    '{ ''reference.txt'', ''.*\.rhd\>'', ''vhintan_channelgrouping.txt'', ''vhintan_intan2spike2time.txt'' }', ...
    'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', '{ ''vhintan_channelgrouping.txt'' }');
out = runJ({nav, readerV1('reader_id_1', 'ndi.daq.reader.mfdaq.intan'), daqsystemV1('ndi.daq.system.mfdaq')});
texts = assertionsAbout(out, 'system_id_1');
verifyRoles(testCase, texts, {
    'VH-Lab reference list format',     'EMPTY:0000602', 'probe map'
    'Intan RHD format',                 'EMPTY:0000601', 'recorded signals'
    'VH-Lab channel grouping format',   'EMPTY:0000602', 'probe map'
    'linear clock mapping text format', 'EMPTY:0000605', 'clock synchronization'});
verifyIdOn(testCase, texts, 'nav_id_1', 'VH-Lab channel grouping format');
verifyIdOn(testCase, texts, 'reader_id_1', 'Intan RHD format');

% the VH-Lab visual stimulus rig: v1's navigator names stimtimes.txt as its
% probe-map file only as a hook (given it, v1 returns seven stimulator
% channels without reading it), so that kind is stimulus events; its
% metadata reader reads stims.mat
nav = navigatorV1('nav_id_1', 'ndi.file.navigator.epochdir', ...
    '{ ''reference.txt'', ''stimtimes.txt'', ''verticalblanking.txt'', ''stims.mat'', ''spike2data.smr'' }', ...
    'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', '{ ''stimtimes.txt'' }');
out = runJ({nav, readerV1('reader_id_1', 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2'), ...
    metadataReaderV1('ndi.daq.metadatareader.NewStimStims', 'stims.mat'), ...
    daqsystemV1('ndi.daq.system.mfdaq', {'mdreader_id_1'})});
texts = assertionsAbout(out, 'system_id_1');
verifyRoles(testCase, texts, {
    'VH-Lab reference list format',          'EMPTY:0000602', 'probe map'
    'VH-Lab stimulus trigger times format',  'EMPTY:0000604', 'stimulus events'
    'VH-Lab vertical blanking times format', 'EMPTY:0000604', 'stimulus events'
    'NewStim stimulus record MAT layout',    'EMPTY:0000603', 'stimulus parameters'
    'sonpy',                                 'EMPTY:0000601', 'recorded signals'});
verifyIdOn(testCase, texts, 'nav_id_1', 'VH-Lab stimulus trigger times format');
verifyIdOn(testCase, texts, 'mdreader_id_1', 'NewStim stimulus record MAT layout');
end

function verifyIdOn(testCase, texts, id, formatText)
% the v1 id ID is kept by exactly one assertion, the one in FORMATTEXT
hit = texts(contains(texts, ['"' id '"']) & contains(texts, '"epoch file format"'));
verifyNumElements(testCase, hit, 1, id);
if isscalar(hit)
    verifyTrue(testCase, contains(hit{1}, ['"' formatText '"']), sprintf('%s is on %s', id, formatText));
end
end

function verifyRoles(testCase, texts, expect)
% each row: a text the kind's assertion holds (its format), its role's node
% and name; every epoch file format assertion states exactly one role
n = 0;
for k = 1:numel(texts)
    if contains(texts{k}, '"epoch file format"')
        n = n + 1;
        verifyEqual(testCase, numel(strfind(texts{k}, '"EMPTY:0000600"')), 1, ...
            'one "epoch file role" condition per format assertion');
    end
end
verifyEqual(testCase, n, size(expect, 1), 'one assertion per file kind');
for e = 1:size(expect, 1)
    hit = texts(contains(texts, expect{e, 1}) & contains(texts, '"epoch file format"'));
    verifyNumElements(testCase, hit, 1, expect{e, 1});
    if isscalar(hit)
        verifyTrue(testCase, contains(hit{1}, '"epoch file role"'), expect{e, 1});
        verifyTrue(testCase, contains(hit{1}, ['"' expect{e, 2} '"']), ...
            sprintf('%s: role %s', expect{e, 1}, expect{e, 3}));
        verifyTrue(testCase, contains(hit{1}, ['"' expect{e, 3} '"']), ...
            sprintf('%s: role %s', expect{e, 1}, expect{e, 3}));
    end
end
end

% [PRED rigs settled] (1)-(3) and [stimulus marker signal terms] (Jess Haley,
% 2026-12-11): PRED's stimulus rig (v1 reader rayolab_intanseries, through
% NDR 'intan') states its Intan RHD files and its NDI epoch probe map file,
% and one assertion, variable "stimulus marker signal" (EMPTY:0000586), value
% "active-low pulse" (EMPTY:0000587), with one condition, digital input
% channel (EMPTY:0000372), count 1. A rig read by any other reader states no
% marker.
function testPredStimulusRigStatesItsStimulusMarkerSignal(testCase)
nav = navigatorV1('nav_id_1', 'ndi.file.navigator.rhd_series', ...
    '{ ''#_\d{6}_\d{6}\.rhd\>'', ''#_\d{6}_\d{6}\._epochprobemap\.txt\>'' }', ...
    'ndi.epoch.epochprobemap_daqsystem', '{ ''#_\d{6}_\d{6}\._epochprobemap\.txt\>'' }');
rdr = struct('document_class', struct('class_name', 'daqreader_ndr'), ...
    'base', baseOf('reader_id_1', 'session_id_1'), ...
    'daqreader', struct('ndi_daqreader_class', 'ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries'), ...
    'daqreader_ndr', struct('ndr_reader_string', 'intan', ...
        'ndi_daqreader_ndr_class', 'ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries'));
out = runJ({nav, rdr, daqsystemV1('ndi.daq.system.mfdaq')});
texts = assertionsAbout(out, 'system_id_1');
verifyNumElements(testCase, texts, 3, 'two file kinds and the stimulus marker');
verifyNumElements(testCase, texts(contains(texts, '"Intan RHD format"')), 1);
verifyNumElements(testCase, texts(contains(texts, '"NDI epoch probe map format"')), 1);
marker = texts(contains(texts, '"stimulus marker signal"'));
verifyNumElements(testCase, marker, 1);
if isscalar(marker)
    verifyTrue(testCase, contains(marker{1}, '"EMPTY:0000586"'));
    verifyTrue(testCase, contains(marker{1}, '"active-low pulse"'));
    verifyTrue(testCase, contains(marker{1}, '"EMPTY:0000587"'));
    verifyTrue(testCase, contains(marker{1}, '"digital input channel"'));
    verifyTrue(testCase, contains(marker{1}, '"count":1'));
end
% the same rig read by NDR's plain reader states no marker
rdr.daqreader.ndi_daqreader_class = 'ndi.daq.reader.mfdaq.ndr';
rdr.daqreader_ndr.ndi_daqreader_ndr_class = 'ndi.daq.reader.mfdaq.ndr';
plain = runJ({nav, rdr, daqsystemV1('ndi.daq.system.mfdaq')});
for k = 1:numel(plain.migrated)
    verifyFalse(testCase, contains(jsonencode(plain.migrated{k}.toStruct()), '"stimulus marker signal"'));
end
end

% ===================== an unnamed rig is malformed ==========================

function testAnUnnamedRigIsCarriedAsV1AndReportedMalformed(testCase)
% Decided by Jess Haley, 2026-11-26 [unnamed rig is malformed] (did-schema
% docs/plans/did_v2_standing_wiring_plan.md): "a v1 rig with no name is
% malformed source data: its documents are carried unchanged as v1 and the
% migration report names it as malformed [...]; no device is minted with a
% made-up name." Both shapes of "no name": base.name empty, and base.name
% absent. Each is carried byte for byte, nothing is stated, the note and the
% run's migration report name the rig and the reason, and
% summary.unnamed_rigs counts it against its denominator.
named = daqsystemV1('ndi.daq.system.mfdaq');
empty = named;
empty.base.name = '';
absent = named;
absent.base = rmfield(absent.base, 'name');
cases = {empty, absent};
labels = {'empty base.name', 'absent base.name'};
for c = 1:numel(cases)
    out = did2.convert.v1_to_v2({cases{c}}, 'Validate', false, 'TargetVersion', 'did_v2');
    label = labels{c};
    verifyEqual(testCase, out.summary.quarantine_count, 0, label);
    verifyEqual(testCase, numel(out.migrated), 1, [label ': only the v1 source']);
    doc = out.migrated{1};
    verifyEqual(testCase, char(doc.get('document_class.class_name')), 'daqsystem', label);
    verifyEqual(testCase, char(doc.get('document_class.schema_version')), 'did_v1', ...
        [label ': carried, not converted']);
    verifyEqual(testCase, char(did2.document.idOf(doc)), 'system_id_1', label);
    got = doc.toStruct();
    want = cases{c};
    verifyEqual(testCase, jsonencode(got.depends_on), jsonencode(want.depends_on), [label ': edges unchanged']);
    verifyEqual(testCase, jsonencode(got.daqsystem), jsonencode(want.daqsystem), [label ': block unchanged']);
    verifyEqual(testCase, jsonencode(got.base), jsonencode(want.base), [label ': base unchanged']);
    verifyFalse(testCase, any(strcmp(classNames(out), 'device')), [label ': no device minted']);
    notes = out.summary.migration_notes;
    verifyTrue(testCase, isfield(notes, 'carried_as_v1'), [label ': the carry is noted']);
    if isfield(notes, 'carried_as_v1')
        d = notes.carried_as_v1.distinct_details{1};
        % [malformed cases cite carry-120] (Jess Haley, 2026-11-26)
        verifyTrue(testCase, startsWith(d, '[carry-120] malformed: rig system_id_1 has no name'), d);
        verifyTrue(testCase, contains(d, '[unnamed rig is malformed]'), d);
    end
    rep = out.migration_report;
    verifyTrue(testCase, isfield(rep, 'carried_as_v1') && ~isempty(rep.carried_as_v1), ...
        [label ': the migration report lists the carry']);
    if isfield(rep, 'carried_as_v1') && ~isempty(rep.carried_as_v1)
        ca = rep.carried_as_v1;
        hit = strcmp({ca.document_id}, 'system_id_1');
        verifyEqual(testCase, nnz(hit), 1, [label ': one entry for the rig']);
    end
    R = out.summary.unnamed_rigs;
    verifyEqual(testCase, R.daqsystems_inspected, 1, label);
    verifyEqual(testCase, R.converted, 0, label);
    verifyEqual(testCase, R.carried_as_v1, 1, label);
    verifyEqual(testCase, R.quarantined, 0, label);
    verifyEqual(testCase, R.unnamed_carried_malformed, 1, label);
end
end

function testANamedRigStillConvertsBesideAnUnnamedOne(testCase)
% The control for [unnamed rig is malformed]: in one batch, the named rig is
% stated (its device keeps its id), the unnamed one is carried, and the
% counter partitions its denominator.
named = daqsystemV1('ndi.daq.system.mfdaq');
unnamed = named;
unnamed.base.id = 'system_id_2';
unnamed.base.name = '';
unnamed.depends_on(1).id = 'nav_id_2';
unnamed.depends_on(2).id = 'reader_id_2';
out = runJ({named, unnamed});
verifyEqual(testCase, out.summary.quarantine_count, 0);
dev = firstOfClass(out, 'device');
assertNotEmpty(testCase, dev, 'the named rig states its device');
verifyEqual(testCase, char(did2.document.idOf(dev)), 'system_id_1');
verifyEqual(testCase, nnz(strcmp(classNames(out), 'device')), 1, 'one device: the named rig''s');
verifyTrue(testCase, any(cellfun(@(d) strcmp(char(did2.document.idOf(d)), 'system_id_2') ...
    && strcmp(char(d.get('document_class.schema_version')), 'did_v1'), out.migrated)), ...
    'the unnamed rig is carried');
R = out.summary.unnamed_rigs;
verifyEqual(testCase, R.daqsystems_inspected, 2);
verifyEqual(testCase, R.converted, 1);
verifyEqual(testCase, R.carried_as_v1, 1);
verifyEqual(testCase, R.unnamed_carried_malformed, 1);
verifyEqual(testCase, R.converted + R.carried_as_v1 + R.quarantined, R.daqsystems_inspected);
end

function testAnUnnamedRigIsCarriedUnderValidation(testCase)
% With validation on, an unnamed rig quarantines nothing: it is carried as v1
% keeping its id, and so are the navigator and reader it names, whose rig is
% carried (carry-064), keeping theirs.
rig = daqsystemV1('ndi.daq.system.mfdaq');
rig.base.name = '';
out = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts({rig}), ...
    'Validate', true, 'TargetVersion', 'did_v2');
verifyEqual(testCase, out.summary.quarantine_count, 0);
verifyEqual(testCase, out.summary.unnamed_rigs.unnamed_carried_malformed, 1);
ids = cellfun(@(d) char(did2.document.idOf(d)), out.migrated, 'UniformOutput', false);
for id = {'system_id_1', 'nav_id_1', 'reader_id_1'}
    verifyTrue(testCase, any(strcmp(ids, id{1})), [id{1} ' keeps its id']);
end
end

% ===================== hollow documents are carried =========================

function testHollowReadersAndSystemsAreCarriedWithANote(testCase)
% [passthrough stays v1] (Jess Haley, 2026-10-24): a reader, metadata reader
% or daqsystem with nothing to state is carried, stamped did_v1, with a
% `carried_as_v1` note, never handed on as a did_v2 document.
v0 = daqsystemV1('');
v0.depends_on = struct('name', {}, 'id', {});
bodies = {readerV1('reader_id_1', ''), metadataReaderV1('', ''), v0};
for k = 1:numel(bodies)
    out = did2.convert.v1_to_v2({bodies{k}}, 'Validate', false, 'TargetVersion', 'did_v2');
    verifyEqual(testCase, numel(out.migrated), 1);
    label = char(out.migrated{1}.get('document_class.class_name'));
    verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), ...
        'did_v1', [label ': carried']);
    verifyTrue(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
        [label ': the carry is noted']);
end
end

function testAHollowNdrReaderIsCarriedAsItsV1Source(testCase)
% [retired classes leave V2] (1) (Jess Haley, 2026-10-25): a daqreader_ndr
% with no reader class and no reader string is carried; the carry must be the
% UNTOUCHED v1 source, never the migrator's reading copy. Moved from
% testMigratorsJ/testDaqreaderNdrWithNoReaderIsCarriedAsItsV1Source, which
% ran on the configuration set; stated, the reader no daqsystem names is
% carried by its successor rule (jRigSuccessor), so no carry id is asserted.
body = struct();
body.document_class = struct('class_name', 'daqreader_ndr', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base',      'class_version', '1.0.0'), ...
                      struct('class_name', 'daqreader', 'class_version', '1.0.0')]);
body.depends_on = struct('name', {}, 'value', {});
body.base = struct('id', 'ndr_4', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.daqreader = struct('ndi_daqreader_class', '');
body.daqreader_ndr = struct('ndi_daqreader_ndr_class', '', 'ndr_reader_string', '');
did2.convert.reportNote('reset');
out = did2.convert.migrators_j.daqreader_ndr(body);
notes = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
verifyTrue(testCase, iscell(out) && isscalar(out) && isequaln(out{1}, body), ...
    'the carry is not the v1 source');
verifyTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry is noted');
end

function testTheResidualDaqsystemIsCarriedWholeAsV1(testCase)
% [one folder, final classes only] (Jess Haley, 2026-10-29): an all-empty
% daqsystem is carried whole as v1 with a note, never quarantined, under
% validation too.
v1 = daqsystemV1('');
v1.depends_on = struct('name', {}, 'id', {});
out = did2.convert.v1_to_v2({v1}, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEqual(testCase, out.summary.quarantine_count, 0, ...
    'an all-empty daqsystem is carried whole as v1, never quarantined');
verifyEqual(testCase, numel(out.migrated), 1, 'one document: the v1 source');
verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), 'did_v1');
verifyEqual(testCase, char(out.migrated{1}.get('document_class.class_name')), 'daqsystem');
verifyTrue(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), 'the carry is noted');
end

function testTheStatedRigLeavesNoEmptyRequiredEdgeAndNoFragment(testCase)
% quarantine_count alone proves nothing: an edge left empty is skipped by
% the reference check. These are the instruments that see it, on a stated
% rig with a metadata reader, validated.
md = metadataReaderV1('ndi.daq.metadatareader.NewStimStims', 'stims.mat');
nav = navigatorV1('nav_id_1', 'ndi.file.navigator.epochdir', ...
    '{ ''reference.txt'', ''stimtimes.txt'', ''verticalblanking.txt'', ''stims.mat'', ''spike2data.smr'' }', ...
    'ndi.setup.epoch.epochprobemap_daqsystem_vhlab', '{ ''stimtimes.txt'' }');
rdr = readerV1('reader_id_1', 'ndi.setup.daq.reader.mfdaq.stimulus.vhlabvisspike2');
out = did2.convert.v1_to_v2({nav, rdr, md, daqsystemV1('ndi.daq.system.mfdaq', {'mdreader_id_1'})}, ...
    'Validate', true, 'TargetVersion', 'did_v2');
verifyEqual(testCase, out.summary.quarantine_count, 0);
verifyNotEmpty(testCase, firstOfClass(out, 'device'), 'premise: the rig is stated');
verifyEqual(testCase, out.silent_loss.empty_dependency_count, 0);
verifyEqual(testCase, out.silent_loss.vacuous_field_count, 0);
verifyEqual(testCase, out.summary.fragment_count, 0);
end

% ===================== helpers =============================================

function out = runJ(v1)
if ~iscell(v1); v1 = {v1}; end
out = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(v1), ...
    'Validate', false, 'TargetVersion', 'did_v2');
end

function names = classNames(out)
names = cellfun(@(d) did2.unittest.helpers.classKey(d), out.migrated, 'UniformOutput', false);
end

function doc = firstOfClass(out, className)
doc = [];
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), className)
        doc = out.migrated{k};
        return;
    end
end
end

function rels = participation(out)
% the "participates in" (RO:0000056) relations
rels = {};
for k = 1:numel(out.migrated)
    d = out.migrated{k};
    if strcmp(did2.unittest.helpers.classKey(d), 'directed_relation') ...
            && contains(jsonencode(d.toStruct()), '"RO:0000056"')
        rels{end+1} = d; %#ok<AGROW>
    end
end
end

function texts = assertionsAbout(out, entityId)
texts = {};
for k = 1:numel(out.migrated)
    d = out.migrated{k};
    if startsWith(did2.unittest.helpers.classKey(d), 'assertion') ...
            && strcmp(depValue(d, 'entity_id'), entityId)
        texts{end+1} = jsonencode(d.toStruct()); %#ok<AGROW>
    end
end
end

function v = depValue(doc, name)
v = '';
s = doc.toStruct();
if ~isfield(s, 'depends_on') || isempty(s.depends_on); return; end
deps = s.depends_on;
if iscell(deps); deps = [deps{:}]; end
for k = 1:numel(deps)
    if isfield(deps(k), 'name') && strcmp(char(deps(k).name), name)
        for f = {'document_id', 'value', 'id'}
            if isfield(deps(k), f{1}) && ~isempty(deps(k).(f{1}))
                v = char(deps(k).(f{1}));
                return;
            end
        end
    end
end
end

function b = baseOf(id, sid)
b = struct('id', id, 'session_id', sid, 'name', '', 'datestamp', '2024-05-01T00:00:00.000Z');
end

function v1 = navigatorV1(id, cls, patterns, mapClass, mapPatterns)
v1 = struct('document_class', struct('class_name', 'filenavigator'), ...
    'base', baseOf(id, 'session_id_1'), ...
    'filenavigator', struct('ndi_filenavigator_class', cls, 'fileparameters', patterns, ...
        'epochprobemap_class', mapClass, 'epochprobemap_fileparameters', mapPatterns));
end

function v1 = readerV1(id, implClass)
v1 = struct();
v1.document_class = struct('class_name', 'daqreader', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = baseOf(id, '0000000000000000_0000000000000000');
v1.daqreader = struct('ndi_daqreader_class', implClass);
end

function v1 = metadataReaderV1(implClass, tsvParameter)
v1 = struct();
v1.document_class = struct('class_name', 'daqmetadatareader', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = baseOf('mdreader_id_1', '0000000000000000_0000000000000000');
v1.daqmetadatareader = struct('ndi_daqmetadatareader_class', implClass, ...
    'tab_separated_file_parameter', tsvParameter);
end

function v1 = daqsystemV1(implClass, metadataIds)
%DAQSYSTEMV1 A daqsystem as +ndi/+daq/system.m newdocument writes one: the
%   template's bare, empty daqmetadatareader_id beside _1.._N
if nargin < 2; metadataIds = {}; end
v1 = struct();
v1.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', 'system_id_1', 'session_id', 'session_id_1', ...
    'name', 'intan1', 'datestamp', '2024-05-01T00:00:00.000Z');
v1.daqsystem = struct('ndi_daqsystem_class', implClass);
names  = {'filenavigator_id', 'daqreader_id', 'daqmetadatareader_id'};
values = {'nav_id_1', 'reader_id_1', ''};
for k = 1:numel(metadataIds)
    names{end+1} = sprintf('daqmetadatareader_id_%d', k); %#ok<AGROW>
    values{end+1} = metadataIds{k}; %#ok<AGROW>
end
v1.depends_on = struct('name', names, 'id', values);
end
