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
%   The writer pyramid keeps its own pipeline_version: its version assertion
%   is written under the registered IAO:0000129 "version number" ([lightsheet
%   pipeline version is version number], Jess Haley, 2026-12-02), and the
%   method is FBbi:00000369 ([lightsheet technique is FBbi SPIM]), both
%   registered (did-schema #430).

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
lvl = levelV1(0, 'none', 'raw', 4, 'manifest');
out = did2.convert.v1_to_v2({p, lvl}, 'Validate', false, 'TargetVersion', 'did_v2');
out = did2.convert.foldGenericFiles(out, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, reasonsOf(out));
verifyEmpty(testCase, refusedTerms(out), 'a term the armed check refuses');
n = 0;
for k = 1:numel(out.migrated)
    s = out.migrated{k}.toStruct();
    if isfield(did2.document.blockOf(s, 'statement'), 'variable') ...
            && strcmpi(char(did2.document.blockOf(s, 'statement').variable.node), 'IAO:0000129')
        n = n + 1;
    end
end
verifyEqual(testCase, n, 1, 'the pipeline version is one "version number" assertion');
end

function testAReducedLevelsStatisticIsTheRegisteredTerm(testCase)
% [lightsheet level statistic is STATO statistic] (Decided by Jess Haley,
% 2026-12-02): a reduced level's body condition has the variable
% STATO:0000039 "statistic" (the name-only "summary statistic" was refused,
% NDI-matlab #1348 No Cloud run, job 143295818000); its value is NCIT
% Arithmetic Mean, or ([one term for maximum], Decided by Jess Haley,
% 2026-12-27, did-schema did_v2_go_forward_class_audit.md;
% VH-Lab/DID-matlab#748) STATO:0000151 maximum observed value (it was
% NCIT:C25564 Maximum) or STATO:0000150 minimum observed value
p = writerPyramidV1();
cases = {'mean', 'NCIT:C53319'; 'max', 'STATO:0000151'; 'min', 'STATO:0000150'};
for k = 1:size(cases, 1)
    lvl = levelV1(k, cases{k, 1}, 'raw', 4, 'manifest');
    out = did2.convert.v1_to_v2({p, lvl}, 'Validate', false, 'TargetVersion', 'did_v2');
    out = did2.convert.foldGenericFiles(out, 'Validate', false, 'TargetVersion', 'did_v2');
    verifyEmpty(testCase, out.quarantine, reasonsOf(out));
    verifyEmpty(testCase, refusedTerms(out), 'a term the armed check refuses');
    n = 0;
    for j = 1:numel(out.migrated)
        s = out.migrated{j}.toStruct();
        if ~isfield(did2.document.blockOf(s, 'data_body'), 'conditions'); continue; end
        c = did2.document.blockOf(s, 'data_body').conditions;
        if iscell(c); c = c{1}; end
        verifyEqual(testCase, upper(char(c(1).variable.node)), 'STATO:0000039', cases{k, 1});
        verifyEqual(testCase, char(c(1).variable.name), 'statistic', cases{k, 1});
        t = c(1).term;
        if iscell(t); t = t{1}; end
        verifyEqual(testCase, char(t.node), cases{k, 2}, cases{k, 1});
        n = n + 1;
    end
    verifyEqual(testCase, n, 1, sprintf('%s: one reduced level body with a condition', cases{k, 1}));
end
end

function testTheChannelAxisIsWrittenByItsNode(testCase)
p = writerPyramidV1();
lvl = levelV1(0, 'none', 'raw', 4, 'manifest');
out = did2.convert.v1_to_v2({p, lvl}, 'Validate', false, 'TargetVersion', 'did_v2');
out = did2.convert.foldGenericFiles(out, 'Validate', false, 'TargetVersion', 'did_v2');
assertEmpty(testCase, out.quarantine, reasonsOf(out));
n = 0;
for k = 1:numel(out.migrated)
    s = out.migrated{k}.toStruct();
    if ~isstruct(did2.document.blockOf(s, 'data')); continue; end
    ax = did2.unittest.helpers.axesOf(did2.document.blockOf(s, 'data'));
    for j = 1:numel(ax)
        if strcmp(did2.convert.axisLetter(ax(j).term), 'C')
            t = ax(j).term;
            if iscell(t); t = t{1}; end
            verifyEqual(testCase, upper(char(t.node)), 'NCIT:C44170', ...
                sprintf('%s: the channel axis', char(did2.document.idOf(s))));
            n = n + 1;
        end
    end
end
verifyGreaterThan(testCase, n, 0, 'no channel axis was found: the test checked nothing');
end

function testChannelNamesAreAnIdentifierTextCovariate(testCase)
% [lightsheet channel names are identifiers] (Jess Haley, 2026-12-03, tracked
% in VH-Lab/DID-matlab#486): a pyramid's v1 channel_names become a `text`
% covariate along `c` with variable NCIT:C25364 "Identifier", as [channel
% name is an identifier] decided for an ingested channel list. As name-only
% `term`s the armed check refused them, and the pyramid migrator's
% try/catch then dropped its carried axes, so the level lost its channel
% names AND its `t` unit with nothing quarantined (NDI-matlab
% TestLightsheetMigrated, V2 run 46965886354). With the check armed, the
% batch pass now completes the level from its pyramid.
p = writerPyramidV1();
lvl = levelV1(0, 'none', 'raw', 4, 'manifest');
out = did2.convert.v1_to_v2({p, lvl}, 'Validate', false, 'TargetVersion', 'did_v2');
[out, rep] = did2.convert.foldGenericFiles(out, 'Validate', false, 'TargetVersion', 'did_v2');
assertEmpty(testCase, out.quarantine, reasonsOf(out));
verifyEqual(testCase, rep.level_bodies_seen, 1, 'the pyramid carried its axes to the pass');
verifyEqual(testCase, rep.level_bodies_completed, 1);
n = 0;
for k = 1:numel(out.migrated)
    s = out.migrated{k}.toStruct();
    if ~isstruct(did2.document.blockOf(s, 'data')); continue; end
    ax = did2.unittest.helpers.axesOf(did2.document.blockOf(s, 'data'));
    if isempty(ax); continue; end
    letters = arrayfun(@(a) did2.convert.axisLetter(a.term), ax, 'UniformOutput', false);
    c = ax(strcmp(letters, 'C'));
    if isempty(c); continue; end
    id = char(did2.document.idOf(s));   % either layout
    assertNotEmpty(testCase, c.cov, sprintf('%s: the channel axis has its names', id));
    v = c.cov.variable;
    if iscell(v); v = v{1}; end
    verifyEqual(testCase, upper(char(v.node)), 'NCIT:C25364', sprintf('%s: variable Identifier', id));
    t = c.cov.text;
    if ischar(t) || isstring(t); t = cellstr(t); end
    verifyEqual(testCase, reshape(cellfun(@char, t, 'UniformOutput', false), 1, []), ...
        {'GCaMP6s', 'tdTomato'}, sprintf('%s: the names as text', id));
    verifyTrue(testCase, ~isfield(c.cov, 'term') || isempty(c.cov.term), ...
        sprintf('%s: no name-only terms', id));
    if strcmp(id, lvl.base.id)
        tAx = ax(strcmp(letters, 'T'));
        u = tAx.cov.unit;
        if iscell(u); u = u{1}; end
        verifyEqual(testCase, char(u.node), 'om:second-Time', 'the level''s t unit, from its pyramid');
    end
    n = n + 1;
end
verifyGreaterThan(testCase, n, 0, 'no named channel axis was found: the test checked nothing');
end

function testABuildErrorInThePyramidsAxesIsSurfaced(testCase)
% "surface or carry, never drop silently" ([lightsheet channel names are
% identifiers], 2026-12-03): a pyramid whose axes cannot be built (here a
% shape with one entry too few) is quarantined with the error, not
% migrated without its axes.
p = writerPyramidV1();
p.lightsheetZarrPyramid.shape_level0 = [2 400 2048 2048];
out = did2.convert.v1_to_v2({p}, 'Validate', false, 'TargetVersion', 'did_v2');
verifyNumElements(testCase, out.quarantine, 1, 'the pyramid is quarantined, not dropped silently');
if ~isempty(out.quarantine)
    verifyEqual(testCase, out.quarantine(1).identifier, 'did2:migrators_j:lightsheet:badAxes');
end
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

f = 2 ^ level;
shape = [1 2 ceil(400 / f) ceil(2048 / f) ceil(2048 / f)];
chunks = [1 1 64 256 256];
v1 = struct();
v1.document_class = struct( ...
    'definition', '$NDIDOCUMENTPATH/data/lightsheetZarrLevel.json', ...
    'validation', '$NDISCHEMAPATH/data/lightsheetZarrLevel_schema.json', ...
    'class_name', 'lightsheetZarrLevel', ...
    'property_list_name', 'lightsheetZarrLevel', ...
    'class_version', 1, ...
    'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.depends_on = struct('name', {'lightsheetZarrPyramid_id', 'subject_id', 'source_file_id'}, ...
    'value', {'pyr_ls_1', 'subj_ls_1', 'fref_store_1'});
v1.base = struct('id', sprintf('lvl_ls_%d_%s', level, reduction), ...
    'session_id', 'sess_ls_1', 'name', '', 'datestamp', '2026-10-01T12:00:00.000Z');
codecParams = '{}';
if strcmp(codec, 'blosc-zstd')
    % NOT the writer's '{"cname":"zstd","clevel":5,"shuffle":1,"blocksize":0}'
    % (makePyramid.m codecParamsJSON): since 2026-10-26 a level with settings
    % beyond the codec name is carried whole as v1 ([compression block and
    % empty levels]; testALevelWithCodecSettingsIsCarriedAsV1). The fold tests
    % keep only the name the codec states, so they still exercise the fold.
    codecParams = '{"cname":"zstd"}';
end
v1.lightsheetZarrLevel = struct( ...
    'label', sprintf('mean level %d (%s)', level, reduction), ...
    'level', level, ...
    'reduction_function', reduction, ...
    'axes_order', 'tczyx', ...
    'shape', shape, ...
    'chunks', chunks, ...
    'chunk_grid', ceil(shape ./ chunks), ...
    'n_chunks_stored', nStored, ...
    'chunk_index_origin', 1, ...
    'chunk_order', 'C', ...
    'dtype', '<u2', ...
    'fill_value', 0, ...
    'byte_order', 'little', ...
    'codec', codec, ...
    'codec_params', codecParams, ...
    'voxel_size', [1 1 2 * f 0.5 * f 0.5 * f], ...
    'voxel_size_units', 'micrometer', ...
    'translation', [0 0 10 0 0]);
loc = @(uid) struct('delete_original', 0, 'uid', uid, ...
    'location', ['/data/ingest/' uid], 'parameters', '', ...
    'location_type', 'file', 'ingest', 1);
switch fileShape
    case 'none'
        v1.files = struct('file_list', {{'chunk.bin'}}, ...
            'file_series', {{'chunk.bin'}}, ...
            'file_info', struct('name', {}, 'locations', {}));
    case 'manifest'
        v1.files = struct('file_list', {{'chunk.bin'}}, ...
            'file_series', {{'chunk.bin'}}, ...
            'file_info', struct('name', 'chunk.bin', 'locations', loc('manifest_uid_1')), ...
            'series_info', struct('name', 'chunk.bin', 'count', nStored, ...
                'n_present', nStored, 'source_root', ''));
    case 'members'
        names = arrayfun(@(k) sprintf('chunk.bin_%d', k), 1:nStored, 'UniformOutput', false);
        info = struct('name', names, 'locations', ...
            arrayfun(@(k) loc(sprintf('member_uid_%d', k)), 1:nStored, 'UniformOutput', false));
        v1.files = struct('file_list', {names}, 'file_series', {{'chunk.bin'}}, ...
            'file_info', info);
end
end
