function tests = testLightsheetTermCheck
%TESTLIGHTSHEETTERMCHECK The lightsheet migrators under the armed term check.
%
%   testMigratorsJLightsheet assumes the v1 tombstones lightsheet_zarr_pyramid
%   and lightsheet_zarr_level are on DID_SCHEMA_PATH, which they no longer are
%   ([carried v1 validates against NDI templates]), so every one of its tests
%   is filtered and none of them ran with the TermRegistry check armed. NDI-matlab
%   #1348's No Cloud run (job 143021487710) found what that hid: the channel
%   axis was written as a name-only 'channel', which the check refuses because
%   the registry holds it as NCIT:C44170 "Channel" ([fixture terms F17-F20]
%   F18, Jess Haley, 2026-12-01). These tests need only the schema set (with
%   its term registry), not the tombstones, and arm the check themselves.
%
%   The writer pyramid's pipeline_version is left empty here: the variable its
%   version assertion is written under ("version", unregistered) is waiting
%   for a team answer (whether it is the registered IAO:0000129 "version
%   number"); once decided, the fixture keeps the writer's version.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, ...
    'skipping the armed lightsheet term tests');
ix = did2.schema.termIndex();
assertTrue(testCase, isstruct(ix) && isfield(ix, 'present') && ix.present, ...
    'the schema set has no term registry: the armed check would check nothing');
testCase.TestData.prev = did2.schema.cache.strictMode('TermRegistry', true);
end

function teardownOnce(testCase)
did2.schema.cache.strictMode('TermRegistry', testCase.TestData.prev);
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function testThePyramidAndALevelConvertWithTheCheckArmed(testCase)
p = writerPyramidV1();
p.lightsheetZarrPyramid.pipeline_version = '';   % pending: see the header
lvl = levelV1(0, 'none', 'raw', 4, 'manifest');
out = did2.convert.v1_to_v2({p, lvl}, 'Validate', false, 'TargetVersion', 'did_v2');
out = did2.convert.foldGenericFiles(out, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, reasonsOf(out));
verifyEmpty(testCase, refusedTerms(out), 'a term the armed check refuses');
end

function testTheChannelAxisIsWrittenByItsNode(testCase)
p = writerPyramidV1();
p.lightsheetZarrPyramid.pipeline_version = '';
lvl = levelV1(0, 'none', 'raw', 4, 'manifest');
out = did2.convert.v1_to_v2({p, lvl}, 'Validate', false, 'TargetVersion', 'did_v2');
out = did2.convert.foldGenericFiles(out, 'Validate', false, 'TargetVersion', 'did_v2');
assertEmpty(testCase, out.quarantine, reasonsOf(out));
n = 0;
for k = 1:numel(out.migrated)
    s = out.migrated{k}.toStruct();
    if ~isfield(s, 'data') || ~isstruct(s.data); continue; end
    ax = did2.unittest.helpers.axesOf(s.data);
    for j = 1:numel(ax)
        if strcmp(did2.convert.axisLetter(ax(j).term), 'C')
            t = ax(j).term;
            if iscell(t); t = t{1}; end
            verifyEqual(testCase, upper(char(t.node)), 'NCIT:C44170', ...
                sprintf('%s: the channel axis', char(s.base.id)));
            n = n + 1;
        end
    end
end
verifyGreaterThan(testCase, n, 0, 'no channel axis was found: the test checked nothing');
end

% ===================== helpers =============================================

function r = refusedTerms(out)
r = {};
for k = 1:numel(out.quarantine)
    if strcmp(out.quarantine(k).identifier, 'did2:build:unregisteredTerm')
        r{end+1} = out.quarantine(k).reason; %#ok<AGROW>
    end
end
end

function msg = reasonsOf(out)
msg = '';
for k = 1:numel(out.quarantine)
    msg = sprintf('%s[%s] %s; ', msg, out.quarantine(k).class_name, out.quarantine(k).reason);
end
end

% ===================== fixtures (copied from testMigratorsJLightsheet) ======

function v1 = writerPyramidV1()
%WRITERPYRAMIDV1 A lightsheetZarrPyramid as makePyramid writes one from an
%   OME-Zarr store (fromOMEZarr): dtype from `.zarray`, two channels, a t axis.
v1 = struct();
v1.document_class = struct( ...
    'definition', '$NDIDOCUMENTPATH/data/lightsheetZarrPyramid.json', ...
    'validation', '$NDISCHEMAPATH/data/lightsheetZarrPyramid_schema.json', ...
    'class_name', 'lightsheetZarrPyramid', ...
    'property_list_name', 'lightsheetZarrPyramid', ...
    'class_version', 1, ...
    'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.depends_on = struct('name', {'subject_id', 'element_id', 'source_file_id'}, ...
    'value', {'subj_ls_1', 'elem_scope_1', 'fref_store_1'});
v1.base = struct('id', 'pyr_ls_1', 'session_id', 'sess_ls_1', 'name', '', ...
    'datestamp', '2026-10-01T12:00:00.000Z');
v1.lightsheetZarrPyramid = struct( ...
    'label', 'brain 7 cleared', ...
    'pyramid_name', 'mean', ...
    'pyramid_type', 'mean', ...
    'axes_order', 'tczyx', ...
    'axes_units', 'second,,micrometer,micrometer,micrometer', ...
    'channel_names', 'GCaMP6s,tdTomato', ...
    'n_channels', 2, ...
    'shape_level0', [1 2 400 2048 2048], ...
    'voxel_size_level0', [1 1 2 0.5 0.5], ...
    'voxel_size_units', 'micrometer', ...
    'translation_level0', [0 0 10 0 0], ...
    'dtype', '<u2', ...
    'pipeline_version', 'lightsheet-pipeline 0.3.1', ...
    'byte_order', 'little');
end

function v1 = levelV1(level, reduction, codec, nStored, fileShape)
%LEVELV1 A lightsheetZarrLevel as makeOneLevel writes one. FILESHAPE:
%   'none'      no bytes attached (materializeChunks false, the default)
%   'manifest'  the series attached by did.document/addFileSeries: the
%               manifest under the bare name chunk.bin (file_info) plus its
%               series_info record (ingest_locations stripped, as stored)
%   'members'   members listed by name, chunk.bin_1 .. chunk.bin_NSTORED
arguments
    level (1,1) {mustBeNumeric}
    reduction {mustBeText}
    codec {mustBeText}
    nStored (1,1) {mustBeNumeric}
    fileShape {mustBeText}
end
