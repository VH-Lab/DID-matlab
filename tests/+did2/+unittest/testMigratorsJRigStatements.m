function tests = testMigratorsJRigStatements
%TESTMIGRATORSJRIGSTATEMENTS A rig's acquisition setup as statements about its device.
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the rig]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md; tracked in
%   Waltham-Data-Science/did-schema#414): the v1 daqsystem id goes to the
%   rig's device entity, the v1 filenavigator, daqreader and
%   daqmetadatareader ids to the assertions that replace them, and the device
%   is 'read by' a real reading program.
%
%   Both shapes are tested, keyed on the schema (did2.convert.rigStatementShape):
%     - the schema in use (did-schema `main`: the configuration classes are
%       declared): the shape of today, unchanged;
%     - a copy without the four classes (did2.unittest.helpers.rigStatementSchema):
%       the rig statements, and their round trip to v1.
%
%   Every term is a placeholder (did2.convert.rigStatementTerms), so the rig
%   tests run with 'Validate', false.
%
%   Fixtures follow the NDI writers as testMigratorsJDaqConfiguration's do
%   (+ndi/+daq/system.m, +daq/reader.m, +daq/metadatareader.m,
%   +file/navigator.m newdocument).
%
%   NOT VERIFIED BY EXECUTION: there is no MATLAB in the authoring
%   environment, so none of these tests has been run.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, ...
    'skipping the rig statement tests');
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== today's schema: unchanged ===========================

function testTodaysSchemaKeepsTheConfigurationShape(testCase)
assumeTrue(testCase, did2.schema.cache.shared().hasClass('epoch_file_pattern'), ...
    'the schema in use no longer declares epoch_file_pattern');
verifyFalse(testCase, did2.convert.rigStatementShape());
out = runJ(rigBatch('ndi.daq.reader.mfdaq.intan', ''));
names = classNames(out);
verifyTrue(testCase, any(strcmp(names, did2.convert.acquisitionConfigurationClass())));
verifyTrue(testCase, any(strcmp(names, 'acquisition_reader')));
verifyTrue(testCase, any(strcmp(names, 'epoch_file_pattern')));
verifyTrue(testCase, any(strcmp(names, 'epoch_parameter_reader')));
verifyEmpty(testCase, rigAssertions(out));
end

% ===================== the rig statements ==================================

function testTheRigIsItsDeviceUnderTheDaqsystemId(testCase)
did2.unittest.helpers.rigStatementSchema(testCase);
out = runJ({daqsystemV1('ndi.daq.system.mfdaq', {})});
dev = byId(out, 'system_id_1');
verifyNotEmpty(testCase, dev, 'the device does not take the v1 daqsystem id');
verifyEqual(testCase, did2.unittest.helpers.classKey(dev), 'device');
verifyEqual(testCase, dev.get('entity.name'), 'intan1');
names = classNames(out);
verifyFalse(testCase, any(strcmp(names, 'acquisition_configuration')) ...
    || any(strcmp(names, 'acquisition_system')));
verifyFalse(testCase, any(strcmp(names, 'software')), ...
    'no class-string software entity is written for the system');
ix = did2.convert.rigStatementIndex(out.migrated);
e = ix.byDevice('system_id_1');
verifyTrue(testCase, isfield(e, 'equipment_type'));
end

function testComponentsBecomeAssertionsOnTheDeviceUnderTheirV1Ids(testCase)
did2.unittest.helpers.rigStatementSchema(testCase);
out = runJ(rigBatch('ndi.daq.reader.mfdaq.intan', ''));
ix = did2.convert.rigStatementIndex(out.migrated);
verifyEqual(testCase, ix.roleOf('nav_id_1'), 'recording_file_pattern');
verifyEqual(testCase, ix.roleOf('reader_id_1'), 'recording_file_format');
verifyEqual(testCase, ix.roleOf('md_id_1'), 'stimulus_parameter_file_format');
for id = {'nav_id_1', 'reader_id_1', 'md_id_1'}
    verifyEqual(testCase, ix.deviceOf(id{1}), 'system_id_1', ...
        sprintf('%s is not about the rig''s device', id{1}));
end
e = ix.byDevice('system_id_1');
verifyTrue(testCase, isfield(e, 'epoch_file_grouping'));
verifyTrue(testCase, isfield(e, 'probe_map_file_pattern'));
verifyTrue(testCase, isfield(e, 'probe_map_file_format'));
% the patterns are the v1 list
v = did2.convert.rigStatementValue(ix.statements('nav_id_1'));
verifyEqual(testCase, v, {'.*\.rhd\>', 'reference.txt'});
% the stimulus file pattern is the format statement's condition
[fmt, pattern] = did2.convert.rigStatementValue(ix.statements('md_id_1'));
verifyEqual(testCase, char(fmt.name), 'NewStim stims.mat file');
verifyEqual(testCase, pattern, 'stims.mat');
% no configuration class, no class-string software
names = classNames(out);
verifyFalse(testCase, any(strcmp(names, 'acquisition_reader')) ...
    || any(strcmp(names, 'epoch_file_pattern')) || any(strcmp(names, 'epoch_parameter_reader')));
end

function testTheDeviceIsReadByARealProgram(testCase)
did2.unittest.helpers.rigStatementSchema(testCase);
out = runJ(rigBatch('ndi.daq.reader.mfdaq.ndr', 'intan'));
ix = did2.convert.rigStatementIndex(out.migrated);
verifyTrue(testCase, isKey(ix.readBy, 'system_id_1'), 'no read-by relation from the device');
sw = byId(out, ix.readBy('system_id_1'));
verifyEqual(testCase, sw.get('entity.name'), 'NDR-matlab');
fmt = did2.convert.rigStatementValue(ix.statements('reader_id_1'));
verifyEqual(testCase, char(fmt.name), 'Intan RHD2000 data file', ...
    'the NDR reader string ''intan'' is the Intan RHD format');
end

function testAnUnmappedReaderKeepsTheWholeRigAsV1(testCase)
did2.unittest.helpers.rigStatementSchema(testCase);
out = runJ(rigBatch('ndi.daq.reader.mfdaq.nosuchreader', ''));
verifyEmpty(testCase, rigAssertions(out), 'a rig with an unmapped reader is partly stated');
rows = out.source_outputs;
for c = {'daqsystem', 'filenavigator', 'daqreader', 'daqmetadatareader'}
    r = rows(strcmp({rows.class_name}, c{1}));
    verifyTrue(testCase, r.carried, sprintf('%s is not carried with its rig', c{1}));
end
end

function testAComponentNoRigNamesStaysV1(testCase)
did2.unittest.helpers.rigStatementSchema(testCase);
out = runJ({daqreaderV1('ndi.daq.reader.mfdaq.intan', 'reader_lonely')});
verifyEmpty(testCase, rigAssertions(out));
verifyNotEmpty(testCase, byId(out, 'reader_lonely'));
end

function testTheIngestedEpochEdgeResolvesToTheFormatAssertion(testCase)
% the ingested-epoch documents keep v1's daqreader_id (they are handed on as
% v1); the id now names the rig's recording file format assertion
did2.unittest.helpers.rigStatementSchema(testCase);
out = runJ(rigBatch('ndi.daq.reader.mfdaq.intan', ''));
fmt = byId(out, 'reader_id_1');
verifyEqual(testCase, did2.unittest.helpers.classKey(fmt), 'assertion');
end

function testTheRigRoundTripsToV1(testCase)
did2.unittest.helpers.rigStatementSchema(testCase);
v1 = rigBatch('ndi.daq.reader.mfdaq.intan', '');
out = runJ(v1);
rep = did2.convert.roundtrip.wholeBatch(v1, out);
verifyEqual(testCase, rep.sources_compared, rep.sources_ok, ...
    'a rig source does not round trip to its v1 document');
end

function testAnNdrNicknameComesBackCanonical(testCase)
% the accepted loss: 'intan' and 'RHD' are one format; the inverse writes the
% first row of the table for (format, NDR-matlab), 'RHD'
did2.unittest.helpers.rigStatementSchema(testCase);
out = runJ(rigBatch('ndi.daq.reader.mfdaq.ndr', 'intan'));
docs = out.migrated(cellfun(@(d) any(strcmp(char(did2.document.idOf(d)), ...
    {'reader_id_1', 'system_id_1'})) || strcmp(did2.unittest.helpers.classKey(d), 'software') ...
    || strcmp(did2.unittest.helpers.classKey(d), 'directed_relation'), out.migrated));
bodies = cellfun(@(d) d.toStruct(), docs, 'UniformOutput', false);
v1 = did2.convert.roundtrip.daqreader_ndr(bodies);
verifyEqual(testCase, v1.daqreader_ndr.ndr_reader_string, 'RHD');
verifyEqual(testCase, v1.daqreader.ndi_daqreader_class, 'ndi.daq.reader.mfdaq.ndr');
end

function testTheTermTableIsInvertible(testCase)
% every (format, program) pair names one v1 reader class, so NDI and the
% round trip can choose the class from data
T = did2.convert.rigStatementTerms();
keys = arrayfun(@(r) [lower(r.name) '|' r.software], T.readers, 'UniformOutput', false);
classes = {T.readers.v1_class};
[u, ~, j] = unique(keys);
for k = 1:numel(u)
    verifyEqual(testCase, numel(unique(classes(j == k))), 1, ...
        sprintf('format and program %s name more than one reader class', u{k}));
end
for f = {'systems', 'navigators', 'probe_maps', 'metadata'}
    names = lower({T.(f{1}).name});
    verifyEqual(testCase, numel(unique(names)), numel(names), ...
        sprintf('two %s rows share a term', f{1}));
end
end

% ===================== harness =============================================

function out = runJ(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function names = classNames(out)
names = cellfun(@(d) did2.unittest.helpers.classKey(d), out.migrated, 'UniformOutput', false);
end

function d = byId(out, id)
d = [];
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), id)
        d = out.migrated{k};
        return;
    end
end
end

function ids = rigAssertions(out)
ix = did2.convert.rigStatementIndex(out.migrated);
ids = ix.roleOf.keys();
end

% ===================== fixtures, built from the writers ====================

function v1 = rigBatch(readerClass, readerString)
%RIGBATCH One rig of one session: daqsystem, navigator, reader, metadata reader.
%   The readers carry the rig's session, not the "any session" sentinel, so
%   that the round trip compares like with like (daq_B_spec OPEN-7).
v1 = {daqsystemV1('ndi.daq.system.mfdaq', {'md_id_1'}), navigatorV1(), ...
    daqreaderV1(readerClass, 'reader_id_1', readerString), metadataReaderV1()};
end

function v1 = daqsystemV1(implClass, metadataIds)
v1 = struct();
v1.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', 'system_id_1', 'session_id', 'session_id_1', ...
    'name', 'intan1', 'datestamp', '2024-05-01T00:00:00.000Z');
v1.daqsystem = struct('ndi_daqsystem_class', implClass);
names  = {'filenavigator_id', 'daqreader_id', 'daqmetadatareader_id'};
values = {'nav_id_1',         'reader_id_1',  ''};
for k = 1:numel(metadataIds)
    names{end+1}  = sprintf('daqmetadatareader_id_%d', k); %#ok<AGROW>
    values{end+1} = metadataIds{k};                        %#ok<AGROW>
end
v1.depends_on = struct('name', names, 'value', values);
end

function v1 = navigatorV1()
v1 = struct();
v1.document_class = struct('class_name', 'filenavigator', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', 'nav_id_1', 'session_id', 'session_id_1', 'name', '', ...
    'datestamp', '2024-05-01T00:00:00.000Z');
v1.filenavigator = struct( ...
    'ndi_filenavigator_class', 'ndi.file.navigator.epochdir', ...
    'fileparameters', '{ ''.*\.rhd\>'', ''reference.txt'' }', ...
    'epochprobemap_class', 'ndi.epoch.epochprobemap_daqsystem', ...
    'epochprobemap_fileparameters', '{ ''.*\.epochprobemap.txt\>'' }');
end

function v1 = daqreaderV1(implClass, id, readerString)
if nargin < 2; id = 'reader_id_1'; end
if nargin < 3; readerString = ''; end
v1 = struct();
if isempty(readerString)
    v1.document_class = struct('class_name', 'daqreader', 'class_version', '1.0.0', ...
        'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
else
    v1.document_class = struct('class_name', 'daqreader_ndr', 'class_version', '1.0.0', ...
        'superclasses', [struct('class_name', 'base', 'class_version', '1.0.0'), ...
                         struct('class_name', 'daqreader', 'class_version', '1.0.0')]);
end
v1.base = struct('id', id, 'session_id', 'session_id_1', 'name', '', ...
    'datestamp', '2024-05-01T00:00:00.000Z');
v1.daqreader = struct('ndi_daqreader_class', implClass);
if ~isempty(readerString)
    v1.daqreader_ndr = struct('ndr_reader_string', readerString, ...
        'ndi_daqreader_ndr_class', implClass);
end
end

function v1 = metadataReaderV1()
v1 = struct();
v1.document_class = struct('class_name', 'daqmetadatareader', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', 'md_id_1', 'session_id', 'session_id_1', 'name', '', ...
    'datestamp', '2024-05-01T00:00:00.000Z');
v1.daqmetadatareader = struct( ...
    'ndi_daqmetadatareader_class', 'ndi.daq.metadatareader.NewStimStims', ...
    'tab_separated_file_parameter', 'stims.mat');
end
