function tests = testMigratorsJLightsheet
%TESTMIGRATORSJLIGHTSHEET The lightsheet migrators, 'lightsheet_zarr_pyramid'
%   and 'lightsheet_zarr_level', through did2.convert.v1_to_v2 (TargetVersion
%   'V_eta', validated against the schema DID_SCHEMA_PATH names).
%
%   THE DESIGN THEY IMPLEMENT IS NOT SIGNED: DID-schema review/73/OPEN_ITEMS.md,
%   "Lightsheet OME-Zarr", L1-L4, walked 2026-09-25 and agreed with no
%   TEAM-SIGN-OFF line. These tests pin the most literal reading of it, so a
%   team decision the other way shows up as a named failing test.
%
%   THE FIXTURES ARE THE WRITER'S, NOT A SCHEMA'S. Every v1 document below is
%   shaped as NDI's one writer builds it, NDI-matlab origin/main
%   src/ndi/+ndi/+fun/+doc/+lightsheet/makePyramid.m:
%     pyramid  session.newdocument('lightsheetZarrPyramid', ...) with label,
%              pyramid_name, pyramid_type, axes_order (names joined),
%              axes_units (joined with ','), channel_names, n_channels,
%              shape_level0, voxel_size_level0, voxel_size_units
%              'micrometer', translation_level0, dtype, pipeline_version,
%              byte_order 'little'; depends_on subject_id, element_id,
%              source_file_id
%     level    makeOneLevel: level, reduction_function, axes_order, shape,
%              chunks, chunk_grid, n_chunks_stored (0 unless materialized),
%              chunk_index_origin 1, chunk_order 'C', dtype, fill_value 0,
%              byte_order 'little', codec 'raw' | 'blosc-zstd', codec_params,
%              voxel_size, voxel_size_units, translation; depends_on
%              lightsheetZarrPyramid_id, subject_id, source_file_id; bytes
%              (only when materialized) as the file series `chunk.bin`
%   The OME-Zarr path's dtype is the store's `.zarray` typestring ('<u2',
%   TestFromOMEZarr.m:145); the SmartSPIM path's is a MATLAB class name
%   ('uint16', fromSPIM.m), with axes_units ',,micrometer,micrometer,micrometer'.
%
%   L4 -- "the DID-matlab migrator test must decompress a real NDI chunk with
%   no parameters" -- is testARealNdiBloscChunkDecodesWithNoParameters. NO REAL
%   NDI BLOSC CHUNK EXISTS IN ANY REPOSITORY this was written against
%   (DID-matlab, did-schema, NDI-matlab, NDR-matlab were searched), so that
%   test SKIPS, saying so, unless DID_LIGHTSHEET_BLOSC_CHUNK names one. It is
%   never faked with a chunk this test makes itself.
%
%   STATUS: NEVER RUN LOCALLY. There is no MATLAB in the authoring container;
%   CI is the first execution.
%
%   Run with:  results = runtests('did2.unittest.testMigratorsJLightsheet');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, ...
    'skipping the lightsheet migrator tests');
% The v1 lightsheet shape is read where carried v1 is validated now (Decided by
% Jess Haley, 2026-10-27 [carried v1 validates against NDI templates]): NDI's v1
% templates (did2.schema.v1Templates: DID_NDI_TEMPLATE_PATH, else $NDI_MATLAB),
% else DID-matlab's flat copy of them, tests/+did2/fixtures/ndi_templates.
% did-schema no longer holds the lightsheet_zarr_* tombstones
% (VH-Lab/DID-matlab#653).
if ~did2.schema.v1Templates().present
    prev = getenv('DID_NDI_TEMPLATE_PATH');
    testCase.addTeardown(@() setenv('DID_NDI_TEMPLATE_PATH', prev));
    setenv('DID_NDI_TEMPLATE_PATH', fixtureTemplateRoot());
end
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function setup(testCase) %#ok<INUSD>
% EVERY TEST STARTS FROM NO MIGRATION (VH-Lab/DID-matlab#671). The run's
% report (did2.convert.migrationReport) and the session ledger
% (did2.convert.sessionLedger) are process-wide, so a run an earlier test left
% held (a standalone v1_to_v2 leaves its run held, a 'gap' or 'carriedField'
% begins one that no later call replaces) leaked its carries into the next
% test, and a test could pass only because of it. A test that needs a run
% writer's run begins one itself.
did2.convert.migrationReport('end');
did2.convert.sessionLedger('clear');
end

function teardown(testCase) %#ok<INUSD>
did2.convert.migrationReport('end');
did2.convert.sessionLedger('clear');
end

% ===================== the pyramid =========================================

function testTheFixturesHaveTheV1TemplatesShape(testCase)
% The fixtures below are the writer's (makePyramid / makeOneLevel /
% makeSourceFile). Carried v1 is validated against NDI's v1 templates (Decided
% by Jess Haley, 2026-10-27 [carried v1 validates against NDI templates]), so
% each fixture's property block holds exactly the fields its template
% declares, and names only edges the template declares (VH-Lab/DID-matlab#653).
assumeV1Template(testCase, {'lightsheetZarrPyramid', 'lightsheetZarrLevel', 'fileReference'});
T = did2.schema.v1Templates();
fixtures = {writerPyramidV1(), levelV1(0, 'none', 'raw', 4, 'manifest'), ...
    fileReferenceV1('fref_store_1')};
for k = 1:numel(fixtures)
    v1 = fixtures{k};
    cls = v1.document_class.class_name;
    t = T.byClass(cls);
    verifyEqual(testCase, sort(fieldnames(v1.(cls)))', sort(t.blocks.(cls)), ...
        sprintf('%s: the fixture''s fields are not the template''s (%s)', cls, T.root));
    edges = {v1.depends_on.name};
    verifyEmpty(testCase, setdiff(edges, t.edges), ...
        sprintf('%s: an edge the template does not declare', cls));
end
end


function testPyramidBecomesAnIntensityObservationWithItsIdPreserved(testCase)
assumeCompositionSchema(testCase);
v1 = pyramidV1();
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
obs = pickById(out, v1.base.id);
verifyNotEmpty(testCase, obs, 'the observation must keep the pyramid''s id');
verifyEqual(testCase, obs.document_class.class_name, 'observation');
supers = superNames(obs);
verifyTrue(testCase, any(strcmp(supers, 'intensity')), ...
    sprintf('the value kind must be intensity; superclasses: %s', strjoin(supers, ', ')));
end

function testPyramidEdges(testCase)
assumeCompositionSchema(testCase);
v1 = pyramidV1();
out = runJ(v1);
obs = pickById(out, v1.base.id);
verifyEqual(testCase, edge(obs, 'entity_id'), 'subj_ls_1');
verifyEqual(testCase, edge(obs, 'instrument_id'), 'elem_scope_1');
sw = pickByClass(out, 'entity');
verifyEqual(testCase, numel(sw), 1);
verifyEqual(testCase, edge(obs, 'software_id'), did2.document.idOf(sw{1}));
verifyEqual(testCase, did2.document.blockOf(sw{1}, 'entity').name, ...
    'NDI lightsheet pyramid builder (ndi.fun.doc.lightsheet.makePyramid)', ...
    'point 5: named for the program, not for pipeline_version');
verifyEqual(testCase, did2.build.vocabularyHandle('entity_type', did2.document.entityTypeOf(sw{1})), 'software');
% The pyramid carries no time; nothing may claim one (migrator header).
verifyEqual(testCase, edge(obs, 'time_reference_id'), '');
% The edges every member of the batch names resolve inside it, given the two
% entities the pyramid points at from outside (subject and microscope).
% `fref_store_1` is the fileReference the TRANSIENT `source_file_id` names;
% it is outside this one-document batch (foldGenericFiles removes the edge).
ref = did2.validate.references(out.migrated, 'KnownIds', ...
    [{'subj_ls_1', 'elem_scope_1', 'fref_store_1'}, ...
     did2.unittest.helpers.sessionKnownIds(out.migrated)]);
verifyEqual(testCase, ref.orphan_count, 0);
end

function testPyramidDtypeBecomesDataTypeWithTheSourceSpelling(testCase)
assumeCompositionSchema(testCase);
v1 = pyramidV1();
out = runJ(v1);
obs = pickById(out, v1.base.id);
verifyEqual(testCase, did2.document.blockOf(obs, 'value').data_type, 'uint16');
verifyEqual(testCase, did2.document.blockOf(obs, 'value').source_data_type, '<u2');
verifyTrue(testCase, did2.unittest.helpers.valueIsExternal(obs));
end

function testThePyramidMigratorMakesNoStoreBodyAndCarriesTheJoin(testCase)
% Lightsheet point 3 (Jess, 2026-10-14): the migrator makes NO store body. It
% carries the v1 `source_file_id` edge and the full-resolution keys on the
% observation, TRANSIENTLY, and the NGFF multiscales name in the run's
% migration report ([notes are not storage]), for foldGenericFiles.
assumeCompositionSchema(testCase);
v1 = pyramidV1();
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, numel(pickByClass(out, 'opaque_body')), 0, ...
    'the pyramid migrator must not make a store body of its own');
obs = pickById(out, v1.base.id);
verifyEqual(testCase, edge(obs, 'source_file_id'), 'fref_store_1');
verifyFalse(testCase, isempty(blockField(obs, 'dimensions')), 'the dimensions are carried');
verifyFalse(testCase, isempty(blockField(obs, 'covariates')), 'the covariates are carried');
end

function testTheStoreRecordBecomesTheObservationsUnheldBody(testCase)
% The pyramid, its fileReference and a level, through v1_to_v2 and the batch
% pass: ONE store body, the fileReference's id, owned by the observation,
% recorded by location and not ingested, no content_hash, the checksum and
% its algorithm carried in the run's migration report (carry-216, carry-217;
% [notes are not storage covers every notes field], Jess Haley, 2026-12-15),
% the notes prose only; nothing transient left on the observation; no orphans.
assumeCompositionSchema(testCase);
assumeV1Template(testCase, {'fileReference'});
p = pyramidV1();
batch = {p, fileReferenceV1('fref_store_1'), levelV1(0, 'none', 'raw', 4, 'manifest')};
[out, rep] = runWithPass(batch);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
fprintf(['\n--- store records: %d record(s), %d carrier(s), folded %d, ' ...
    'refused %d, stripped %d, quarantined %d, left %d ---\n'], ...
    rep.store_records_seen, rep.store_carriers_seen, rep.stores_folded, ...
    rep.store_refused_total, rep.store_carriers_stripped, ...
    rep.store_fold_quarantined, rep.store_records_left_passthrough);
verifyEqual(testCase, rep.store_records_seen, 1);
verifyEqual(testCase, rep.store_carriers_seen, 1);
verifyEqual(testCase, rep.stores_folded, 1);
verifyEqual(testCase, rep.store_refused_total, 0);
verifyEqual(testCase, rep.store_records_left_passthrough, 0);
verifyEqual(testCase, rep.store_checksums_to_report, 1);
verifyEqual(testCase, rep.store_sizes_unrecorded, 1, ...
    'makeSourceFile writes file_size 0 for a directory store');

verifyEqual(testCase, numel(pickByClass(out, 'file_reference')) ...
    + numel(pickByClass(out, 'fileReference')), 0, ...
    'the fileReference became the body; it must not also pass through');
bodies = pickByClass(out, 'opaque_body');
verifyEqual(testCase, numel(bodies), 1);
b = bodies{1};
verifyEqual(testCase, did2.document.idOf(b), 'fref_store_1', 'the record''s id is kept');
verifyEqual(testCase, edge(b, 'owner_id'), p.base.id);
verifyEqual(testCase, did2.document.blockOf(b, 'data_body').format.node, 'EMPTY:0000259');
verifyEqual(testCase, did2.document.blockOf(b, 'data_body').format.name, 'OME-Zarr');
verifyEqual(testCase, rep.stores_folded_ome_zarr, 1);
verifyEqual(testCase, rep.stores_folded_tiff_folder, 0);
verifyEqual(testCase, did2.document.blockOf(b, 'data_body').(did2.schema.renamedField('data_body', 'filename')), 'brain7.ome.zarr');
verifyFalse(testCase, isfield(did2.document.blockOf(b, 'data_body'), 'size_bytes') && ~isequal(did2.document.blockOf(b, 'data_body').size_bytes, 0), ...
    'file_size 0 means unrecorded: no size_bytes');
verifyEqual(testCase, did2.document.blockOf(b, 'data_body').(did2.schema.renamedField('data_body', 'file_created')), '2024-01-02T03:04:05.000');
verifyEqual(testCase, did2.document.blockOf(b, 'data_body').(did2.schema.renamedField('data_body', 'file_modified')), '2024-01-03T03:04:05.000');
verifyFalse(testCase, isfield(did2.document.blockOf(b, 'data_body'), 'content_hash') && ~isempty(did2.document.blockOf(b, 'data_body').content_hash), ...
    'the .zattrs MD5 is not a payload hash (L3(e) / L4)');
% [notes are not storage covers every notes field] (Jess Haley, 2026-12-15):
% the checksum and its algorithm are carried fields of the body (it keeps the
% record's id), not notes; the notes may still say, in prose, why the
% checksum is not a content_hash. INVERTED: the value was in the notes.
verifyFalse(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')), '0123456789abcdef0123456789abcdef'), ...
    'the checksum value is not in the notes');
verifyFalse(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')), 'MD5'), 'nor its algorithm');
verifyTrue(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')), '.zattrs'), 'the prose why stays');
cf = did2.convert.migrationReport('carriedFields', 'fref_store_1');
assertNotEmpty(testCase, cf, 'the checksum is carried in the report');
hit = find(strcmp({cf.field}, 'checksum'), 1);
assertNotEmpty(testCase, hit);
verifyEqual(testCase, cf(hit).value, '0123456789abcdef0123456789abcdef');
verifyEqual(testCase, cf(hit).carry, 'carry-216');
hit = find(strcmp({cf.field}, 'checksumAlgorithm'), 1);
assertNotEmpty(testCase, hit);
verifyEqual(testCase, cf(hit).value, 'MD5');
verifyEqual(testCase, cf(hit).carry, 'carry-217');
r = did2.convert.migrationReport('collect', out.migrated);
verifyEqual(testCase, sort({r.carried_fields(strcmp({r.carried_fields.document_id}, ...
    'fref_store_1')).field}), {'checksum', 'checksumAlgorithm'}, ...
    'the report the run writes lists both, by the body''s id');
% Jess 2026-10-15: the label stays on the observation. [notes are not
% storage covers every notes field]: the NGFF multiscales name and type are
% not copied into the store body's notes (they stay carried fields of the
% observation: testTheNgffNameAndTypeStayCarriedAfterThePass). INVERTED: the
% name was in the notes.
verifyFalse(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')), 'NGFF'), did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')));
verifyFalse(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')), 'brain 7 cleared'), ...
    'the label is the observation''s, not the store body''s');
verifyFalse(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')), 'multiscales type'), ...
    'this fixture states no pyramid_type');
verifyFalse(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')), '-- store body:'), ...
    'the separator is not copied into the description');
% recorded BY LOCATION, NOT INGESTED
info = b.files.file_info;
if iscell(info); info = info{1}; end
verifyEqual(testCase, info(1).name, 'body_data_0');
loc = info(1).locations;
if iscell(loc); loc = loc{1}; end
verifyEqual(testCase, loc(1).location, '/data/stores/brain7.ome.zarr');
verifyEqual(testCase, double(loc(1).ingest), 0);
% the full-resolution keys moved onto the body
keys = axisList(did2.document.blockOf(b, 'data'));
verifyEqual(testCase, cellfun(@(k) did2.convert.axisKey(k.dimTerm), keys, 'UniformOutput', false), ...
    {'time', 'channel', 'z', 'y', 'x'});
% each axis is written as the term registry holds it ([migrator writes the
% registry spelling], Jess Haley, 2026-10-26): X-Coordinate NCIT:C44477,
% Y-Coordinate NCIT:C44478, Z-Coordinate NCIT:C44479, time om:Time -- each
% only where the loaded registry holds the node (did2.convert.axisTerm)
for a = {'time', 'z', 'y', 'x'}
    k = keys{strcmp(cellfun(@(q) did2.convert.axisKey(q.dimTerm), keys, ...
        'UniformOutput', false), a{1})};
    want = did2.convert.axisTerm(a{1});
    verifyEqual(testCase, char(k.variable.name), want.name, [a{1} ': the registry''s label']);
    if ~isempty(want.node)
        verifyEqual(testCase, char(k.variable.node), want.node, [a{1} ': the registry''s node']);
    end
end
verifyEqual(testCase, cellfun(@(k) double(k.n), keys), [1 2 400 2048 2048]);
% [lightsheet channel names are identifiers] (Jess Haley, 2026-12-03): a
% `text` covariate along c, variable NCIT:C25364 "Identifier" (name-only
% `term`s until then, which the armed term check refuses)
verifyEqual(testCase, textNames(keys{2}.text), {'GCaMP6s', 'tdTomato'});
verifyEqual(testCase, termNode(keys{2}.variable), 'NCIT:C25364');
% nothing transient left on the observation; the label is its name
obs = pickById(out, p.base.id);
verifyEqual(testCase, edge(obs, 'source_file_id'), '');
verifyTrue(testCase, isempty(blockField(obs, 'dimensions')));
verifyLabel(testCase, obs, 'brain 7 cleared', ...
    '[statements have a display name]: the label is the observation''s name');
ref = did2.validate.references(out.migrated, 'KnownIds', [{'subj_ls_1', 'elem_scope_1'}, ...
    did2.unittest.helpers.sessionKnownIds(out.migrated)]);
verifyEqual(testCase, ref.orphan_count, 0);
end

function testASmartSpimFolderBecomesTheObservationsUnheldTiffBody(testCase)
% Point 4 (Jess 2026-10-14): a SmartSPIM pyramid's fileReference -- the folder
% of raw TIFF slices the levels were stitched from -- becomes an unheld
% opaque_body of the observation in the same fold: the record's id, format
% TIFF, no keys, `redundant` false.
assumeCompositionSchema(testCase);
assumeV1Template(testCase, {'fileReference'});
p = smartSpimPyramidV1();
fr = fileReferenceV1('fref_store_1');
fr.fileReference.filename = 'brain7_tiles';
fr.fileReference.originalPath = '/data/spim/brain7_tiles';
fr.fileReference.checksum = '';
fr.fileReference.checksumAlgorithm = '';
lvl = levelV1(0, 'none', 'raw', 4, 'manifest');
lvl.lightsheetZarrLevel.dtype = 'uint16';
[out, rep] = runWithPass({p, fr, lvl});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, rep.store_carriers_seen, 1);
verifyEqual(testCase, rep.stores_folded, 1);
verifyEqual(testCase, rep.stores_folded_tiff_folder, 1);
verifyEqual(testCase, rep.stores_folded_ome_zarr, 0);
verifyEqual(testCase, rep.store_checksums_to_report, 0);
verifyEqual(testCase, numel(pickByClass(out, 'file_reference')) ...
    + numel(pickByClass(out, 'fileReference')), 0);
bodies = pickByClass(out, 'opaque_body');
verifyEqual(testCase, numel(bodies), 1);
b = bodies{1};
verifyEqual(testCase, did2.document.idOf(b), 'fref_store_1');
verifyEqual(testCase, edge(b, 'owner_id'), p.base.id);
verifyEqual(testCase, did2.document.blockOf(b, 'data_body').format.node, 'EDAM:format_3591');
verifyEqual(testCase, did2.document.blockOf(b, 'data_body').format.name, 'TIFF');
verifyTrue(testCase, isfield(did2.document.blockOf(b, 'data_body'), 'redundant') && isequal(did2.document.blockOf(b, 'data_body').redundant, false));
verifyTrue(testCase, ~isfield(did2.document.blockOf(b, 'data'), 'dimensions') || isempty(did2.document.blockOf(b, 'data').dimensions), ...
    'a TIFF folder body carries no dimensions');
verifyTrue(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')), 'folder of raw TIFF slices'));
verifyFalse(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')), 'NGFF'), ...
    '[notes are not storage covers every notes field]: no NGFF text in the notes');
% the record states no checksum, so nothing is carried for the body: counted
% above (store_checksums_to_report 0), and the report lists nothing for it
% (each test starts from no run, `setup`; VH-Lab/DID-matlab#671)
verifyEmpty(testCase, did2.convert.migrationReport('carriedFields', 'fref_store_1'), ...
    'the record states no checksum: nothing is carried for the body');
info = b.files.file_info;
if iscell(info); info = info{1}; end
loc = info(1).locations;
if iscell(loc); loc = loc{1}; end
verifyEqual(testCase, loc(1).location, '/data/spim/brain7_tiles');
verifyEqual(testCase, double(loc(1).ingest), 0);
verifyEqual(testCase, numel(pickByClass(out, 'sampled_body')), 1, 'the level keeps its own body');
obs = pickById(out, p.base.id);
verifyEqual(testCase, edge(obs, 'source_file_id'), '');
verifyLabel(testCase, obs, 'brain 7 cleared', ...
    'a SmartSPIM pyramid keeps its label too');
ref = did2.validate.references(out.migrated, 'KnownIds', [{'subj_ls_1', 'elem_scope_1'}, ...
    did2.unittest.helpers.sessionKnownIds(out.migrated)]);
verifyEqual(testCase, ref.orphan_count, 0);
end

% ===================== Jess 2026-10-15: method, label, pyramid_name =======

function testEveryPyramidsMethodIsLightSheetMicroscopy(testCase)
% Jess 2026-10-15: every migrated pyramid's observation carries `method`
% FBbi:00000369, OME-Zarr and SmartSPIM alike, with or without a source, and
% the batch pass leaves it alone. NDI finds migrated pyramids by this node.
assumeCompositionSchema(testCase);
noSource = pyramidV1();
noSource.depends_on = noSource.depends_on(~strcmp({noSource.depends_on.name}, 'source_file_id'));
cases = {pyramidV1(), smartSpimPyramidV1(), noSource};
for c = 1:numel(cases)
    out = runJ(cases{c});
    verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
    obs = pickById(out, 'pyr_ls_1');
    verifyLightSheetMethod(testCase, obs, sprintf('case %d, no pass', c));
    [out, ~] = runWithPass(cases(c));
    obs = pickById(out, 'pyr_ls_1');
    verifyLightSheetMethod(testCase, obs, sprintf('case %d, after the pass', c));
end
end

function testWithoutThePassTheNameIsTheLabelAndTheNgffNameIsACarriedField(testCase)
% A bare v1_to_v2 call. [notes are not storage] (Decided by Jess Haley,
% 2026-12-11: "no code writes data into `statement.notes` or parses it
% back"): the observation's name is the label alone ([statements have a
% display name], 2026-12-16; its notes until then), and the NGFF multiscales name the
% pass would move is a carried field of the observation in the run's
% migration report (carry-208). Until then it rode in the notes after a
% separator.
assumeCompositionSchema(testCase);
out = runJ(pyramidV1());
obs = pickById(out, 'pyr_ls_1');
verifyLabel(testCase, obs, 'brain 7 cleared', 'without the pass');
verifyFalse(testCase, contains(jsonencode(obs), 'NGFF'), 'no NGFF text on the observation');
f = did2.convert.migrationReport('carriedFields', 'pyr_ls_1');
assertNotEmpty(testCase, f, 'the name is carried in the report');
hit = find(strcmp({f.field}, 'pyramid_name'), 1);
assertNotEmpty(testCase, hit);
verifyEqual(testCase, f(hit).value, 'mean');
verifyEqual(testCase, f(hit).carry, 'carry-208');
verifyFalse(testCase, any(strcmp({f.field}, 'pyramid_type')), 'this fixture states no pyramid_type');
r = did2.convert.migrationReport('collect', out.migrated);
verifyTrue(testCase, any(strcmp({r.carried_fields.field}, 'pyramid_name')), ...
    'the report lists it while no pass has placed it');
end

function testAPyramidWithNoSourceKeepsJustItsLabel(testCase)
% No source_file_id and no NGFF name or type: the name is the label alone,
% before and after the pass, and the file-less store body holds no NGFF text.
assumeCompositionSchema(testCase);
v1 = pyramidV1();
v1.depends_on = v1.depends_on(~strcmp({v1.depends_on.name}, 'source_file_id'));
v1.lightsheetZarrPyramid.pyramid_name = '';
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
obs = pickById(out, 'pyr_ls_1');
verifyLabel(testCase, obs, 'brain 7 cleared', 'no source, without the pass');
[out, ~] = runWithPass({v1});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
obs = pickById(out, 'pyr_ls_1');
verifyLabel(testCase, obs, 'brain 7 cleared', 'no source, after the pass');
bodies = pickByClass(out, 'opaque_body');
assertEqual(testCase, numel(bodies), 1, 'the file-less store body');
verifyFalse(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(bodies{1}, 'data_body')), 'NGFF'), ...
    did2.unittest.helpers.notesOf(did2.document.blockOf(bodies{1}, 'data_body')));
end

function testAnEmptyLabelLeavesNoNameAndNoNotesAfterThePass(testCase)
% The label part is empty: the observation has no `name` ([statements have a
% display name]: "Empty label: no name") and no `notes`, before or after
% the pass, and the store body's notes hold no NGFF text ([notes are not
% storage covers every notes field], Jess Haley, 2026-12-15).
assumeCompositionSchema(testCase);
assumeV1Template(testCase, {'fileReference'});
p = pyramidV1();
p.lightsheetZarrPyramid.label = '';
[out, rep] = runWithPass({p, fileReferenceV1('fref_store_1')});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, rep.stores_folded, 1);
obs = pickById(out, 'pyr_ls_1');
verifyTrue(testCase, isempty(blockField(obs, 'notes')));
verifyTrue(testCase, isempty(blockField(obs, 'name')));
b = pickByClass(out, 'opaque_body');
verifyFalse(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(b{1}, 'data_body')), 'NGFF'));
end

% ===================== point 8: the pyramid completes its levels ==========

function testALevelGetsTheTUnitAndTheChannelNamesFromItsPyramid(testCase)
% Point 8 (Jess 2026-10-14): a v1 level carries only voxel_size_units; the
% pyramid's axes_units ('second' on t) and channel_names reach the level's keys
% through the batch pass, and nothing transient stays on the observation.
assumeCompositionSchema(testCase);
[out, rep] = runWithPass({pyramidV1(), levelV1(0, 'none', 'raw', 4, 'manifest')});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
fprintf(['\n--- levels: %d seen, %d completed, %d unit disagreement(s), ' ...
    '%d without pyramid ---\n'], rep.level_bodies_seen, rep.level_bodies_completed, ...
    rep.level_unit_disagreements, rep.level_bodies_without_pyramid);
verifyEqual(testCase, rep.level_bodies_seen, 1);
verifyEqual(testCase, rep.level_bodies_completed, 1);
verifyEqual(testCase, rep.level_unit_disagreements, 0);
b = onlyBody(testCase, out);
keys = axisList(did2.document.blockOf(b, 'data'));
names = cellfun(@(k) did2.convert.axisKey(k.dimTerm), keys, 'UniformOutput', false);
t = keys{strcmp(names, 'time')};
% units are OM terms (Jess 2026-10-21), node and English label from om-2.0.rdf
verifyEqual(testCase, t.unit.name, 'second');
verifyEqual(testCase, t.unit.node, 'om:second-Time', 'OM, not UO');
z = keys{strcmp(names, 'z')};
verifyEqual(testCase, z.unit.node, 'om:metre');
verifyEqual(testCase, z.unit.name, 'metre', 'OM''s label, not the NGFF spelling');
verifyEqual(testCase, rep.pyramid_key_units_name_only, 0);
c = keys{strcmp(names, 'channel')};
verifyEqual(testCase, textNames(c.text), {'GCaMP6s', 'tdTomato'}, ...
    '[lightsheet channel names are identifiers]: text, not terms');
verifyEqual(testCase, termNode(c.variable), 'NCIT:C25364');
verifyFalse(testCase, (isfield(c, 'quantity') && ~isempty(c.quantity)) ...
    || (isfield(c, 'numeric') && ~isempty(c.numeric)), ...
    'named positions replace the index positions');
obs = pickById(out, 'pyr_ls_1');
verifyTrue(testCase, isempty(blockField(obs, 'dimensions')), 'the carried dimensions are removed');
verifyTrue(testCase, isempty(blockField(obs, 'covariates')), 'the carried covariates are removed');
end

function testAZUnitMismatchBetweenLevelAndPyramidIsCountedNotOverwritten(testCase)
assumeCompositionSchema(testCase);
p = pyramidV1();
p.lightsheetZarrPyramid.axes_units = 'second,,millimeter,micrometer,micrometer';
[out, rep] = runWithPass({p, levelV1(0, 'none', 'raw', 4, 'manifest')});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, rep.level_unit_disagreements, 1, ...
    'z: the pyramid says millimeter, the level micrometer');
b = onlyBody(testCase, out);
keys = axisList(did2.document.blockOf(b, 'data'));
names = cellfun(@(k) did2.convert.axisKey(k.dimTerm), keys, 'UniformOutput', false);
z = keys{strcmp(names, 'z')};
% the source's spelling, or on a schema where source_unit is a term
% (V_eta_source_unit_plan.md) that spelling's OM term (Jess 2026-10-21)
if did2.schema.cache.shared().sourceUnitIsTerm()
    verifyEqual(testCase, z.source_unit.node, 'om:micrometre', 'the unit table''s term for micrometer');
    verifyEqual(testCase, z.source_unit.name, 'micrometre', 'OM''s label for it');
else
    verifyEqual(testCase, z.source_unit, 'micrometer', 'the level''s own unit is kept');
end
end

function testALevelWhosePyramidIsAbsentKeepsItsKeysAndIsCounted(testCase)
assumeCompositionSchema(testCase);
[out, rep] = runWithPass({levelV1(0, 'none', 'raw', 4, 'manifest')});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, rep.level_bodies_seen, 0);
verifyEqual(testCase, rep.level_bodies_without_pyramid, 1);
b = onlyBody(testCase, out);
keys = axisList(did2.document.blockOf(b, 'data'));
names = cellfun(@(k) did2.convert.axisKey(k.dimTerm), keys, 'UniformOutput', false);
t = keys{strcmp(names, 'time')};
verifyFalse(testCase, isfield(t, 'unit') && ~isempty(t.unit), 'nothing to complete it from');
end

function testAnAxisWithOnlyIndexPositionsHasNoCovariate(testCase)
% INVERTED 2026-10-22 (was testAnAxisWithNoScaleIsRegularIndicesWithNoUnit,
% which asserted origin 0, spacing 1, no unit -- Jess 2026-10-15 -- and the
% channel's quantity 0..n-1). Jess Haley 2026-10-22 [covariate rules named],
% 6.2a: "a covariate that only repeats its dimension's positions 0..n-1 is not
% written". A space or time axis with no voxel size, and a channel axis with
% no names, are BARE dimensions: the five dimensions stay, no covariate runs
% along them. Through the batch pass too: a level with no unit on z/y/x must
% not count as a unit disagreement.
assumeCompositionSchema(testCase);
p = pyramidV1();
p.lightsheetZarrPyramid.voxel_size_level0 = [];
p.lightsheetZarrPyramid.channel_names = '';
out = runJ(p);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
obs = pickById(out, 'pyr_ls_1');
ax = did2.unittest.helpers.axesOf(obsAxes(obs));
names = arrayfun(@(a) did2.convert.axisKey(a.term), ax, 'UniformOutput', false);
verifyEqual(testCase, names, {'time', 'channel', 'z', 'y', 'x'}, 'every dimension is still written');
verifyEqual(testCase, [ax.nCov], zeros(1, 5), 'no covariate repeats 0..n-1');
verifyTrue(testCase, isempty(blockField(obs, 'covariates')), 'no covariates at all');

lvl = levelV1(0, 'none', 'raw', 4, 'manifest');
lvl.lightsheetZarrLevel.voxel_size = [];
[out, rep] = runWithPass({p, lvl});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, rep.level_unit_disagreements, 0, ...
    'unit-less index axes must not trip the z/y/x unit check');
b = onlyBody(testCase, out);
lax = did2.unittest.helpers.axesOf(did2.document.blockOf(b, 'data'));
verifyEqual(testCase, numel(lax), 5);
verifyEqual(testCase, [lax.nCov], zeros(1, 5), 'the level''s axes are bare too');
end

function testANamedChannelAxisKeepsItsNamesAndAScaledAxisItsSpacing(testCase)
% The other side of 6.2a: positions that say more than 0..n-1 are written.
assumeCompositionSchema(testCase);
out = runJ(pyramidV1());
obs = pickById(out, 'pyr_ls_1');
ax = did2.unittest.helpers.axesOf(obsAxes(obs));
names = arrayfun(@(a) did2.convert.axisKey(a.term), ax, 'UniformOutput', false);
c = ax(strcmp(names, 'channel'));
verifyEqual(testCase, textNames(c.cov.text), {'GCaMP6s', 'tdTomato'}, ...
    '[lightsheet channel names are identifiers]: text, not terms');
verifyEqual(testCase, termNode(c.cov.variable), 'NCIT:C25364');
z = ax(strcmp(names, 'z'));
verifyTrue(testCase, isRegular(z.cov), 'z: origin + spacing from the voxel size');
end

function testTheObservationsVariableIsFluorescenceIntensity(testCase)
% Point 10 (Jess 2026-10-14, option C): NCIT:C184706 replaces the bare name.
assumeCompositionSchema(testCase);
out = runJ(pyramidV1());
obs = pickById(out, 'pyr_ls_1');
v = blockField(obs, 'variable');
if iscell(v); v = v{1}; end
verifyEqual(testCase, v.node, 'NCIT:C184706');
verifyEqual(testCase, v.name, 'Fluorescence Intensity');
end

function testAnUnreadUnitCarriesTheDocumentWholeAsV1(testCase)
% [canonical absent only as needs info] (Decided by Jess Haley, 2026-10-30):
% "A unit spelling the migrator does not recognise is carried for mapping,
% not written without a canonical" (carry register carry-155, v1_class *).
% REWRITTEN for VH-Lab/DID-matlab#653: it was
% testAnUnmappedUnitStaysNameOnlyAndIsCounted (point 10, 2026-10-14: the unit
% stays name-only, pyramid_key_units_name_only 1), a shape that decision
% replaced; with the term check armed the name-only unit was refused and the
% pyramid quarantined (Test code run 49080275575, job 150973851337).
% Validate false, as the other carried-as-v1 tests: a carry is the untouched
% v1 source, checked against NDI's templates, not against V2.
assumeCompositionSchema(testCase);
p = pyramidV1();
p.lightsheetZarrPyramid.axes_units = 'second,,micrometer,micrometer,furlong';
out = did2.convert.v1_to_v2(p, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, numel(out.migrated), 1, 'one document: the v1 source');
verifyEqual(testCase, numel(out.passthrough), 1, 'recorded as a pass-1 passthrough');
verifyEqual(testCase, char(did2.document.idOf(out.migrated{1})), p.base.id);
notes = out.summary.migration_notes;
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry was not noted');
d = notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-155]') && contains(d, 'furlong') ...
    && contains(d, 'axis "x"'), d);
[~, rep] = runWithPass({p});
verifyEqual(testCase, rep.pyramid_key_units_name_only, 0, 'no name-only unit is written');

% a level whose voxel_size_units the table does not read is carried the same way
lvl = levelV1(0, 'none', 'raw', 4, 'manifest');
lvl.lightsheetZarrLevel.voxel_size_units = 'furlong';
out = did2.convert.v1_to_v2(lvl, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, numel(out.passthrough), 1, 'the level is carried as v1');
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-155]') && contains(d, 'voxel_size_units'), d);
end

function testEveryNgffUnitSpellingIsItsOmTerm(testCase)
% Jess 2026-10-21: units are OM terms. The canonical unit of a converted axis is
% OM's metre / second; where source_unit is a term (V_eta_source_unit_plan.md)
% the source spelling becomes its OM term, named by OM's English label.
assumeCompositionSchema(testCase);
p = pyramidV1();
p.lightsheetZarrPyramid.axes_units = 'millisecond,,nanometer,millimeter,centimeter';
out = runJ(p);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
obs = pickById(out, 'pyr_ls_1');
keys = axisList(obsAxes(obs));
names = cellfun(@(k) did2.convert.axisKey(k.dimTerm), keys, 'UniformOutput', false);
expect = {'time', 'om:second-Time', 'second', 'millisecond', 'om:millisecond-Time', 'millisecond'; ...
          'z',    'om:metre',       'metre',  'nanometer',   'om:nanometre',        'nanometre'; ...
          'y',    'om:metre',       'metre',  'millimeter',  'om:millimetre',       'millimetre'; ...
          'x',    'om:metre',       'metre',  'centimeter',  'om:centimetre',       'centimetre'};
for r = 1:size(expect, 1)
    k = keys{strcmp(names, expect{r, 1})};
    verifyEqual(testCase, k.unit.node, expect{r, 2}, [expect{r, 1} ': canonical unit node']);
    verifyEqual(testCase, k.unit.name, expect{r, 3}, [expect{r, 1} ': canonical unit name']);
    if did2.schema.cache.shared().sourceUnitIsTerm()
        verifyEqual(testCase, k.source_unit.node, expect{r, 5}, [expect{r, 1} ': source unit node']);
        verifyEqual(testCase, k.source_unit.name, expect{r, 6}, [expect{r, 1} ': source unit name']);
    else
        verifyEqual(testCase, k.source_unit, expect{r, 4}, [expect{r, 1} ': source spelling kept']);
    end
end
end

% ===================== point 1: the session time reference ================

function testThePassAnchorsTheObservationDuringTheSession(testCase)
% Point 1 (Jess 2026-10-14, option A): the batch pass finds the session
% document for the observation's base.session_id and points the observation
% at ONE time "during" it; the marker is gone; no orphans. That time is the
% time model's (did-schema #306): Decided by Jess Haley, 2026-12-02 [old time
% classes retire as the new value lands] retired `relative_time_reference`,
% and [each time writer writes the new shape] made it the session's one
% `time_reference`, framed by the session (`frame_id`) and "within" it
% (origin_relation RO:0002092; did2.convert.sessionTime). This test asserted
% a relative_time_reference whose referent_id is the session and whose
% relation is time:intervalDuring until VH-Lab/DID-matlab#653.
assumeCompositionSchema(testCase);
did2.unittest.helpers.timeModelSchema(testCase);
% THE SESSION DOCUMENT IS BUILT INSIDE THE MIGRATION, as NDI builds it in
% ndi.migrate.local (a run writer's run). On a schema where the session is
% stated, not stored ([session membership is stated, not stored]), the builder
% notes a document's session for the batch passes only while a migration is
% in progress (did2.convert.migrationReport 'inProgress';
% testBuildSessionStated/testOutsideAMigrationTheGivenSessionIsNotNoted), so a
% session built outside one carries no session the pass can index. This test
% passed only on report state an earlier test left behind (run 49662261141
% failed it once that state was reset; VH-Lab/DID-matlab#671).
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
sess = sessionEntity();
[out, rep] = runWithPass({pyramidV1(), sess});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
fprintf(['\n--- session references: %d marked, %d minted, %d without session, ' ...
    '%d ambiguous ---\n'], rep.session_references_marked, rep.session_references_minted, ...
    rep.observations_without_session, rep.session_references_ambiguous);
verifyEqual(testCase, rep.session_references_marked, 1);
verifyEqual(testCase, rep.session_references_minted, 1);
verifyEqual(testCase, rep.observations_without_session, 0);
obs = pickById(out, 'pyr_ls_1');
trs = edgeAll(obs, 'time_reference_id');
verifyNumElements(testCase, trs, 1, 'exactly one time reference');
ref = pickById(out, trs{1});
verifyNotEmpty(testCase, ref, 'the time reference is in the batch');
verifyEqual(testCase, ref.document_class.class_name, 'time_reference');
verifyEqual(testCase, edgeAll(ref, 'frame_id'), {did2.document.idOf(sess)}, 'framed by the session document');
tr = did2.document.blockOf(ref, 'time_reference');
verifyEqual(testCase, tr.origin_relation.node, 'RO:0002092', 'within the session');
verifyEqual(testCase, edge(obs, did2.convert.mintSessionDuring('marker')), '', ...
    'the transient marker is removed');
ref2 = did2.validate.references(out.migrated, 'KnownIds', [{'subj_ls_1', 'elem_scope_1'}, ...
    did2.unittest.helpers.sessionKnownIds(out.migrated)]);
verifyEqual(testCase, ref2.orphan_count, 0);
end

function testWithNoSessionDocumentTheObservationHasNoTimeReference(testCase)
assumeCompositionSchema(testCase);
[out, rep] = runWithPass({pyramidV1()});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, rep.session_references_marked, 1);
verifyEqual(testCase, rep.session_references_minted, 0);
verifyEqual(testCase, rep.observations_without_session, 1);
obs = pickById(out, 'pyr_ls_1');
verifyEmpty(testCase, edgeAll(obs, 'time_reference_id'), 'no id is ever invented');
verifyEqual(testCase, edge(obs, did2.convert.mintSessionDuring('marker')), '');
ref = did2.validate.references(out.migrated, 'KnownIds', [{'subj_ls_1', 'elem_scope_1'}, ...
    did2.unittest.helpers.sessionKnownIds(out.migrated)]);
verifyEqual(testCase, ref.orphan_count, 0);
end

function testAFileReferenceNamedByNoPyramidStaysAPassthrough(testCase)
assumeCompositionSchema(testCase);
assumeV1Template(testCase, {'fileReference'});
[out, rep] = runWithPass({fileReferenceV1('fref_other_1')});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, rep.store_records_seen, 1);
verifyEqual(testCase, rep.store_carriers_seen, 0);
verifyEqual(testCase, rep.stores_folded, 0);
verifyEqual(testCase, rep.store_records_left_passthrough, 1);
% the raw passthrough keeps v1's class name (did2.convert.rawV1Classes)
verifyEqual(testCase, numel(pickByClass(out, 'fileReference')), 1);
verifyEqual(testCase, numel(pickByClass(out, 'file_reference')), 0);
verifyEqual(testCase, numel(pickByClass(out, 'opaque_body')), 0);
end

function testAPyramidWhoseRecordIsAbsentIsStrippedAndCounted(testCase)
% Not in the batch: no body (there is no record to make it from), and the
% transient edge must not survive as an orphan.
assumeCompositionSchema(testCase);
[out, rep] = runWithPass({pyramidV1()});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, rep.store_refused_not_in_batch, 1);
verifyEqual(testCase, rep.store_carriers_stripped, 1);
verifyEqual(testCase, numel(pickByClass(out, 'opaque_body')), 0);
obs = pickById(out, 'pyr_ls_1');
verifyEqual(testCase, edge(obs, 'source_file_id'), '');
verifyTrue(testCase, isempty(blockField(obs, 'dimensions')));
end

function testASmartSpimPyramidHasNoStoreBody(testCase)
% fromSPIM's source is a directory of TIFF slices, not an OME-Zarr store, and
% its dtype is a MATLAB class name: no opaque_body may call it OME-Zarr.
assumeCompositionSchema(testCase);
v1 = pyramidV1();
v1.lightsheetZarrPyramid.dtype = 'uint16';
v1.lightsheetZarrPyramid.axes_units = ',,micrometer,micrometer,micrometer';
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, numel(pickByClass(out, 'opaque_body')), 0);
obs = pickById(out, v1.base.id);
verifyEqual(testCase, edge(obs, 'source_file_id'), 'fref_store_1', ...
    'point 4: a SmartSPIM source is joined too (its TIFF folder)');
verifyFalse(testCase, isempty(blockField(obs, 'dimensions')), ...
    'point 8: the keys ride along (transient) so the pass can complete the levels');
verifyEqual(testCase, did2.document.blockOf(obs, 'value').data_type, 'uint16');
verifyFalse(testCase, isfield(did2.document.blockOf(obs, 'value'), 'source_data_type') ...
    && ~isempty(did2.document.blockOf(obs, 'value').source_data_type), 'uint16 is canonical: no source spelling');
end

function testNoPipelineVersionStillNamesTheBuilderButAssertsNoVersion(testCase)
% Point 5 (Jess 2026-10-14): the builder is known whether or not the document
% records a pipeline_version, so the software entity and the observation's
% software_id are always there; only the version assertion is not.
assumeCompositionSchema(testCase);
v1 = pyramidV1();
v1.lightsheetZarrPyramid.pipeline_version = '';
v1.depends_on = v1.depends_on(~strcmp({v1.depends_on.name}, 'element_id'));
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
sw = pickByClass(out, 'entity');
verifyEqual(testCase, numel(sw), 1);
obs = pickById(out, v1.base.id);
verifyEqual(testCase, edge(obs, 'software_id'), did2.document.idOf(sw{1}));
verifyEqual(testCase, edge(obs, 'instrument_id'), '');
verifyEmpty(testCase, versionAssertions(out), 'no version to assert');
end

function testPipelineVersionIsAVersionAssertionAboutTheBuilder(testCase)
% Point 5: pipeline_version is the writer's tag for the pyramid
% (makePyramid.m:28), recorded the way ndi.setup.V2.entityDocuments records a
% software version: a text_assertion 'version' about the software entity.
assumeCompositionSchema(testCase);
out = runJ(pyramidV1());
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
sw = pickByClass(out, 'entity');
va = versionAssertions(out);
verifyNumElements(testCase, va, 1);
verifyEqual(testCase, edge(va{1}, 'entity_id'), did2.document.idOf(sw{1}));
verifyTrue(testCase, contains(jsonencode(va{1}), 'lightsheet-pipeline 0.3.1'), ...
    'the assertion carries the pipeline_version text');
end

function testAPyramidWithNoSubjectQuarantines(testCase)
% subject_id is required by NDI's own schema and by the statement; a pyramid
% without one must fail loudly, never become an observation of nobody.
assumeCompositionSchema(testCase);
v1 = pyramidV1();
v1.depends_on(strcmp({v1.depends_on.name}, 'subject_id')).value = '';
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 1);
verifyEqual(testCase, numel(out.migrated), 0);
end

% ===================== the levels ==========================================

function testAMetadataOnlyLevelBecomesAFileLessBody(testCase)
% INVERTED 2026-10-26 (was testAMetadataOnlyLevelFoldsToNothingAndIsCounted,
% #73 L3(c)). materializeChunks defaults to FALSE, so this is what most levels
% look like. [compression block and empty levels] (2) (Jess Haley,
% 2026-10-26): it becomes a FILE-LESS sampled_body that keeps the level's id,
% dimensions and metadata and says no bytes are stored, so an edge to the level
% still resolves.
assumeCompositionSchema(testCase);
v1 = levelV1(1, 'max', 'raw', 0, 'none');
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, out.summary.emitted_nothing_count, 0);
verifyEqual(testCase, out.summary.unconverted_count, 0);
b = onlyBody(testCase, out);
verifyEqual(testCase, did2.document.idOf(b), v1.base.id, 'the level keeps its id');
verifyEqual(testCase, edge(b, 'owner_id'), 'pyr_ls_1');
verifyFalse(testCase, isfield(b, 'files'), 'a level holding no bytes has no file member');
% [light-sheet level label is a note] (Jess Haley, 2026-10-27): the level's
% label is its description, unchanged; no files says no bytes are stored
verifyEqual(testCase, did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body')), v1.lightsheetZarrLevel.label);
keys = axisList(did2.document.blockOf(b, 'data'));
verifyEqual(testCase, cellfun(@(k) double(k.n), keys), [1 2 200 1024 1024]);
verifyTrue(testCase, isequal(did2.document.blockOf(b, 'data_body').redundant, true), 'a reduced level stays redundant');
end

function testALevelWithCodecSettingsIsCarriedAsV1(testCase)
% [compression block and empty levels] (1), interim (Jess Haley, 2026-10-26):
% the writer's Blosc settings (clevel, shuffle, blocksize) have no home until
% `compression` is a {term, parameters} block, so on a schema that types it as
% char the level is carried whole as v1 (they were dropped under #73 L4).
% testALevelWithCodecSettingsWritesTheBlock is the other shape.
assumeCompositionSchema(testCase);
assumeFalse(testCase, did2.build.compressionBlockDeclared(), ...
    'the loaded schema declares the compression block: the settings have a home');
v1 = levelV1(1, 'mean', 'blosc-zstd', 4, 'manifest');
v1.lightsheetZarrLevel.codec_params = ...
    '{"cname":"zstd","clevel":5,"shuffle":1,"blocksize":0}';   % makePyramid.m codecParamsJSON
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, numel(out.migrated), 1, 'one document: the v1 source');
verifyEqual(testCase, numel(out.passthrough), 1, 'recorded as a pass-1 passthrough');
verifyEqual(testCase, char(did2.document.idOf(out.migrated{1})), v1.base.id);
notes = out.summary.migration_notes;
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry was not noted');
d = notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, contains(d, 'clevel') && contains(d, 'shuffle'), d);
verifyFalse(testCase, contains(d, 'cname'), ['cname "zstd" restates the codec ' ...
    'name blosc-zstd: ' d]);
end

function testALevelWithCodecSettingsWritesTheBlock(testCase)
% [compression block and empty levels] (1) (Jess Haley, 2026-10-26): once the
% schema declares `compression` as the {term, parameters} block, the writer's
% Blosc settings go in it -- the codec as the term (Blosc), every codec_params
% key a parameter, in order -- and the level migrates instead of being carried
% (its carry register row retires). Run on a schema copy that declares the block until
% did-schema does (did2.unittest.helpers.compressionBlockSchema).
assumeCompositionSchema(testCase);
did2.unittest.helpers.compressionBlockSchema(testCase);
v1 = levelV1(1, 'mean', 'blosc-zstd', 4, 'manifest');
params = '{"cname":"zstd","clevel":5,"shuffle":1,"blocksize":0}';   % makePyramid.m codecParamsJSON
v1.lightsheetZarrLevel.codec_params = params;
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, numel(out.passthrough), 0, 'not carried: the settings have a home');
b = onlyBody(testCase, out);
verifyEqual(testCase, did2.document.idOf(b), v1.base.id);
c = did2.document.blockOf(b, 'data_body').compression;
assertTrue(testCase, isstruct(c) && isfield(c, 'term'), 'compression is the block');
verifyEqual(testCase, c.term.name, 'Blosc');
[codec, settings] = did2.build.compressionCodec(c);
verifyEqual(testCase, codec, 'blosc-zstd');
verifyEqual(testCase, jsonencode(settings), params);
% and the round trip rebuilds the level's codec and codec_params exactly
rebuilt = did2.convert.roundtrip.lightsheetZarrLevel({b});
verifyEqual(testCase, rebuilt.lightsheetZarrLevel.codec, 'blosc-zstd');
verifyEqual(testCase, rebuilt.lightsheetZarrLevel.codec_params, params);
end

function testALevelWhoseBlockWouldNotReadBackIsCarried(testCase)
% [lossless means round trip]: a setting that contradicts the codec's own
% name ('blosc-zstd' with cname lz4) cannot be written as the block and read
% back as the level's codec, so the level is carried whole as v1 (malformed
% input; the note says why).
assumeCompositionSchema(testCase);
did2.unittest.helpers.compressionBlockSchema(testCase);
v1 = levelV1(1, 'mean', 'blosc-zstd', 4, 'manifest');
v1.lightsheetZarrLevel.codec_params = '{"cname":"lz4","clevel":5,"shuffle":1,"blocksize":0}';
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, numel(out.passthrough), 1, 'carried as v1');
notes = out.summary.migration_notes;
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry was not noted');
d = notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, contains(d, 'codec_params') && contains(d, 'lz4'), d);
end

function testALevelCountingChunksItDoesNotCarryQuarantines(testCase)
assumeCompositionSchema(testCase);
out = runJ(levelV1(0, 'none', 'raw', 4, 'none'));
verifyEqual(testCase, numel(out.migrated), 0);
verifyEqual(testCase, numel(out.quarantine), 1);
verifyEqual(testCase, out.quarantine(1).identifier, ...
    'did2:migrators_j:lightsheet:chunksDeclaredButAbsent');
end

function testLevelZeroBecomesTheMeasurementBody(testCase)
assumeCompositionSchema(testCase);
v1 = levelV1(0, 'none', 'raw', 4, 'manifest');
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
b = onlyBody(testCase, out);
verifyEqual(testCase, edge(b, 'owner_id'), 'pyr_ls_1');
% on the block the schema declares it on (`data` since did-schema #88, D-5)
verifyEqual(testCase, did2.document.blockOf(b, did2.schema.cache.shared().datumOrderBlock()).datum_order, 'C');
verifyEqual(testCase, did2.document.blockOf(b, 'sampled_body').byte_order, 'little');
verifyEqual(testCase, did2.document.blockOf(b, 'sampled_body').fill_value, '0');
% `complete` was removed by data_body AMENDMENT 6 [no complete]: a level is
% a dense grid, and says so by having no row dimension
verifyFalse(testCase, isfield(did2.document.blockOf(b, 'data'), 'complete'));
verifyFalse(testCase, isfield(did2.document.blockOf(b, 'data_body'), 'compression') && ~isempty(did2.document.blockOf(b, 'data_body').compression), ...
    'codec raw means no compression');
verifyFalse(testCase, isfield(did2.document.blockOf(b, 'data_body'), 'redundant') && isequal(did2.document.blockOf(b, 'data_body').redundant, true), ...
    'level 0 is the measurement, not redundant');
verifyFalse(testCase, isfield(did2.document.blockOf(b, 'data_body'), 'conditions') && ~isempty(did2.document.blockOf(b, 'data_body').conditions));
keys = axisList(did2.document.blockOf(b, 'data'));
verifyEqual(testCase, cellfun(@(k) double(k.chunk), keys), [1 1 64 256 256]);
verifyEqual(testCase, cellfun(@(k) double(k.n), keys), [1 2 400 2048 2048]);
end

function testALevelsBodyKeepsTheLevelsId(testCase)
% Lightsheet point 11 (Jess 2026-10-14, option A): the body IS the level, so
% it keeps the v1 level document's base.id, for every level that holds bytes,
% through the batch pass too; and nothing in the batch dangles.
assumeCompositionSchema(testCase);
% the session in the batch gets the time model's session time (did-schema #306,
% [old time classes retire as the new value lands]; relative_time_reference
% was asked for here until VH-Lab/DID-matlab#653)
did2.unittest.helpers.timeModelSchema(testCase);
lvl0 = levelV1(0, 'none', 'raw', 4, 'manifest');
lvl1 = levelV1(1, 'mean', 'blosc-zstd', 4, 'manifest');
out = runJ(lvl0);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
b = onlyBody(testCase, out);
verifyEqual(testCase, did2.document.idOf(b), lvl0.base.id);

[out, ~] = runWithPass({pyramidV1(), lvl0, lvl1, sessionEntity()});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
bodies = pickByClass(out, 'sampled_body');
verifyEqual(testCase, numel(bodies), 2);
ids = sort(cellfun(@(d) did2.document.idOf(d), bodies, 'UniformOutput', false));
verifyEqual(testCase, ids, sort({lvl0.base.id, lvl1.base.id}));
ref = did2.validate.references(out.migrated, 'KnownIds', [{'subj_ls_1', 'elem_scope_1'}, ...
    did2.unittest.helpers.sessionKnownIds(out.migrated)]);
verifyEqual(testCase, ref.orphan_count, 0);
end

function testTheChunkSeriesIsRenamedAndItsLocationsKept(testCase)
assumeCompositionSchema(testCase);
v1 = levelV1(0, 'none', 'raw', 4, 'manifest');
out = runJ(v1);
b = onlyBody(testCase, out);
verifyEqual(testCase, cellstr(b.files.file_list), {'body_data'});
verifyEqual(testCase, b.files.file_info(1).name, 'body_data');
verifyEqual(testCase, b.files.file_info(1).locations, v1.files.file_info(1).locations);
verifyEqual(testCase, b.files.series_info(1).name, 'body_data');
verifyEqual(testCase, double(b.files.series_info(1).count), 4);
end

function testNamedChunkMembersShiftToZeroBased(testCase)
% chunk.bin_k -> body_data_{k-1}: V_eta numbers body_data members from 0
% (item 17); the v1 series from 1 (chunk_index_origin).
assumeCompositionSchema(testCase);
v1 = levelV1(0, 'none', 'raw', 2, 'members');
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
b = onlyBody(testCase, out);
verifyEqual(testCase, {b.files.file_info.name}, {'body_data_0', 'body_data_1'});
rep = did2.validate.fileList(out.migrated);
verifyEqual(testCase, rep.present_undeclared_count, 0, ...
    'body_data_0/1 are members of the declared series body_data');
end

function testTheFirstMigratedMemberIsBodyDataZeroAndTheSameSlot(testCase)
% Point 6 (Jess 2026-10-14, keep DID-schema #73 item 17): V_eta numbers
% body_data members from 0, v1 series from 1, against the same manifest. So
% chunk.bin_1 on the v1 level and body_data_0 on the migrated body must name
% the SAME manifest slot and the same stored bytes.
assumeCompositionSchema(testCase);
v1 = levelV1(0, 'none', 'raw', 4, 'manifest');
out = runJ(v1);
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
b = onlyBody(testCase, out);
vDoc = did.document(v1);
eDoc = did.document(b);
verifyEqual(testCase, vDoc.seriesMemberBase(), 1);
verifyEqual(testCase, eDoc.seriesMemberBase(), 0, 'the migrated body is a V_eta document');
[vStem, vIndex] = vDoc.seriesMemberOf('chunk.bin_1');
[eStem, eIndex] = eDoc.seriesMemberOf('body_data_0');
verifyEqual(testCase, vStem, 'chunk.bin');
verifyEqual(testCase, eStem, 'body_data');
verifyEqual(testCase, eIndex, vIndex, 'body_data_0 is the slot chunk.bin_1 named');
verifyEmpty(testCase, vDoc.seriesMemberOf('chunk.bin_0'), ...
    'the v1 level has no member 0');
% the manifest that resolves both is the same stored file
verifyEqual(testCase, b.files.file_info(1).locations, v1.files.file_info(1).locations);

% named members: chunk.bin_k -> body_data_{k-1}, the same stored bytes
v1m = levelV1(0, 'none', 'raw', 2, 'members');
outm = runJ(v1m);
verifyEqual(testCase, numel(outm.quarantine), 0, reasonsOf(outm));
bm = onlyBody(testCase, outm);
k = find(strcmp({bm.files.file_info.name}, 'body_data_0'));
verifyNumElements(testCase, k, 1);
src = find(strcmp({v1m.files.file_info.name}, 'chunk.bin_1'));
verifyEqual(testCase, bm.files.file_info(k).locations, v1m.files.file_info(src).locations, ...
    'body_data_0 reads the bytes chunk.bin_1 named');
end

function testAReducedLevelIsRedundantWithItsSummaryStatistic(testCase)
assumeCompositionSchema(testCase);
out = runJ(levelV1(2, 'max', 'blosc-zstd', 4, 'manifest'));
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
b = onlyBody(testCase, out);
verifyTrue(testCase, isequal(did2.document.blockOf(b, 'data_body').redundant, true));
% the codec name verbatim (it was 'blosc', which lost the inner compressor)
% (read in either shape: the char, or the {term, parameters} block once the
% schema declares it -- [compression block and empty levels])
verifyEqual(testCase, did2.build.compressionCodec(did2.document.blockOf(b, 'data_body').compression), 'blosc-zstd');
cond = did2.document.blockOf(b, 'data_body').conditions;
if iscell(cond); cond = cond{1}; end
verifyEqual(testCase, numel(cond), 1);
% [lightsheet level statistic is STATO statistic] (Jess Haley, 2026-12-02)
verifyEqual(testCase, cond(1).variable.name, 'statistic');
verifyEqual(testCase, cond(1).variable.node, 'STATO:0000039');
% [one term for maximum] (Decided by Jess Haley, 2026-12-27, did-schema
% did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#748): maximum is
% STATO:0000151 'maximum observed value' (point 10 wrote NCIT:C25564 'Maximum')
verifyEqual(testCase, termName(cond(1).term), 'maximum observed value');
verifyEqual(testCase, termNode(cond(1).term), 'STATO:0000151', '[one term for maximum]');

out = runJ(levelV1(1, 'mean', 'blosc-zstd', 4, 'manifest'));
b = onlyBody(testCase, out);
cond = did2.document.blockOf(b, 'data_body').conditions;
if iscell(cond); cond = cond{1}; end
verifyEqual(testCase, termName(cond(1).term), 'Arithmetic Mean');
verifyEqual(testCase, termNode(cond(1).term), 'NCIT:C53319', 'point 10');

% [one term for maximum]: minimum is STATO:0000150 'minimum observed value'
% (it was the name-only 'minimum')
out = runJ(levelV1(1, 'min', 'blosc-zstd', 4, 'manifest'));
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
b = onlyBody(testCase, out);
cond = did2.document.blockOf(b, 'data_body').conditions;
if iscell(cond); cond = cond{1}; end
verifyEqual(testCase, termName(cond(1).term), 'minimum observed value');
verifyEqual(testCase, termNode(cond(1).term), 'STATO:0000150', '[one term for maximum]');
end

function testLevelZeroOfASingleReductionStoreIsStillTheMeasurement(testCase)
% makePyramid.m stamps 'none' only on a level SHARED by several reductions; a
% store ingested with one reduction has level 0 stamped 'mean'. It is still
% the full-resolution measurement.
assumeCompositionSchema(testCase);
out = runJ(levelV1(0, 'mean', 'raw', 4, 'manifest'));
b = onlyBody(testCase, out);
verifyFalse(testCase, isfield(did2.document.blockOf(b, 'data_body'), 'redundant') && isequal(did2.document.blockOf(b, 'data_body').redundant, true));
verifyFalse(testCase, isfield(did2.document.blockOf(b, 'data_body'), 'conditions') && ~isempty(did2.document.blockOf(b, 'data_body').conditions));
end

function testPyramidAndLevelsTogetherResolve(testCase)
assumeCompositionSchema(testCase);
batch = {pyramidV1(), levelV1(0, 'none', 'raw', 4, 'manifest'), ...
    levelV1(1, 'mean', 'blosc-zstd', 4, 'manifest'), levelV1(1, 'max', 'raw', 0, 'none')};
out = did2.convert.v1_to_v2(batch, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
% 2026-10-26: the level holding no bytes is a file-less body ([compression
% block and empty levels]), so three bodies and nothing emitted-nothing
verifyEqual(testCase, numel(pickByClass(out, 'sampled_body')), 3);
verifyEqual(testCase, out.summary.emitted_nothing_count, 0);
% fref_store_1: the transient source_file_id (no batch pass ran here).
ref = did2.validate.references(out.migrated, 'KnownIds', ...
    [{'subj_ls_1', 'elem_scope_1', 'fref_store_1'}, ...
     did2.unittest.helpers.sessionKnownIds(out.migrated)]);
verifyEqual(testCase, ref.orphan_count, 0, ...
    'every body''s owner_id must name the pyramid''s preserved id');
end

% ===================== L4: a real NDI Blosc chunk ===========================

function testARealNdiBloscChunkDecodesWithNoParameters(testCase)
%   #73 L4 dropped `codec_params` on the claim that a Blosc chunk is
%   self-describing: its 16-byte header records shuffle and typesize, so it
%   decodes with no parameters. That was checked with python-blosc on bytes
%   compressed the way the writer compresses -- NOT on a chunk NDI wrote. This
%   test is the check on a real one. It needs:
%     DID_LIGHTSHEET_BLOSC_CHUNK  a chunk.bin_k file written by
%                                 ndi.fun.doc.lightsheet.makePyramid with codec
%                                 'blosc-zstd', and beside it <file>.json
%                                 {"dtype": "<u2"|"uint16"|..., "chunks": [..]}
%                                 copied from its lightsheetZarrLevel document
%     ndr.format.blosc.decode     on the path (NDR-matlab)
%   Without either it SKIPS. It does not make a chunk itself: a chunk this test
%   wrote would prove only that the test's encoder agrees with the decoder.
chunkPath = getenv('DID_LIGHTSHEET_BLOSC_CHUNK');
assumeFalse(testCase, isempty(chunkPath), ...
    ['L4 NOT CHECKED: no real NDI blosc-zstd chunk is available. None is ' ...
     'committed to DID-matlab, did-schema, NDI-matlab or NDR-matlab; set ' ...
     'DID_LIGHTSHEET_BLOSC_CHUNK to a chunk.bin_k file NDI''s makePyramid ' ...
     'wrote (with its level''s dtype and chunks in <file>.json) to run it.']);
assumeTrue(testCase, isfile(chunkPath), ...
    sprintf('L4 NOT CHECKED: DID_LIGHTSHEET_BLOSC_CHUNK names no file (%s).', chunkPath));
assumeTrue(testCase, isfile([chunkPath '.json']), ...
    sprintf('L4 NOT CHECKED: %s.json (the level''s dtype and chunks) is missing.', chunkPath));
assumeFalse(testCase, isempty(which('ndr.format.blosc.decode')), ...
    'L4 NOT CHECKED: ndr.format.blosc.decode (NDR-matlab) is not on the path.');

meta = jsondecode(fileread([chunkPath '.json']));
fid = fopen(chunkPath, 'r');
raw = fread(fid, Inf, '*uint8');
fclose(fid);
verifyGreaterThanOrEqual(testCase, numel(raw), 16, 'a Blosc chunk has a 16-byte header');
% Blosc v1 header: version, versionlz, flags, typesize, nbytes (uint32 LE), ...
flags = raw(3);
typesize = double(raw(4));
nbytes = double(typecast(raw(5:8), 'uint32'));
verifyEqual(testCase, bitand(flags, uint8(1)), uint8(1), ...
    'the writer compresses with shuffle 1 (makePyramid.m padEncodeAndWrite)');
expectedTypesize = elementBytes(char(meta.dtype));
verifyEqual(testCase, typesize, expectedTypesize, ...
    'the header must record the element size, or codec_params could not be dropped');
expected = prod(double(meta.chunks)) * expectedTypesize;
verifyEqual(testCase, nbytes, expected);

out = ndr.format.blosc.decode(raw);   % NO parameters: the whole point of L4
verifyEqual(testCase, numel(out), expected, ...
    'decoding with no parameters must give the full padded chunk');
end

% ===================== harness =============================================

function out = runJ(v1)
arguments
    v1 (1,1) struct
end

out = did2.convert.v1_to_v2({v1}, 'Validate', true, 'TargetVersion', 'did_v2');
end

function [out, rep] = runWithPass(batch)
arguments
    batch {mustBeA(batch, 'cell')}
end

out = did2.convert.v1_to_v2(batch, 'Validate', true, 'TargetVersion', 'did_v2');
[out, rep] = did2.convert.foldGenericFiles(out, 'Validate', true, 'TargetVersion', 'did_v2');
end

function verifyLightSheetMethod(testCase, obs, msg)
arguments
    testCase (1,1) matlab.unittest.TestCase
    obs struct
    msg {mustBeText}
end

m = blockField(obs, 'method');
if iscell(m); m = m{1}; end
if isstruct(m) && isfield(m, 'term')
    m = m.term;   % did-schema #88: method {term, parameters}; NDI queries method.term.node
end
verifyTrue(testCase, isstruct(m) && isfield(m, 'node'), [msg ': no method']);
if ~(isstruct(m) && isfield(m, 'node')); return; end
verifyEqual(testCase, m.node, 'FBbi:00000369', msg);
verifyEqual(testCase, m.name, 'selective plane illumination fluorescence microscopy', msg);
verifyTrue(testCase, isfield(did2.document.blockOf(obs, 'interaction'), 'method'), ...
    [msg ': method is declared by `interaction`, the path NDI queries']);
end

function verifyLabel(testCase, obs, want, msg)
%VERIFYLABEL The pyramid's v1 label is the observation's display `name`
%   ([statements have a display name], Jess Haley, 2026-12-16,
%   did-schema#597), and its notes are empty. On a did-schema from before
%   that decision (no statement `name` declared) the builder writes it as the
%   notes, as it did since 2026-10-15; this reads the schema in use.
own = did2.schema.cache.shared().ownFields('statement');
if iscell(own)
    names = cellfun(@(f) char(f.name), own, 'UniformOutput', false);
else
    names = arrayfun(@(f) char(f.name), own, 'UniformOutput', false);
end
if any(strcmp(names, 'name'))
    verifyEqual(testCase, blockField(obs, 'name'), want, msg);
    verifyTrue(testCase, isempty(blockField(obs, 'notes')), ...
        [msg ': the label is no longer in the notes']);
else
    verifyEqual(testCase, blockField(obs, 'notes'), want, ...
        [msg ' (a schema with no statement name: the notes)']);
end
end

function v = blockField(d, name)
%BLOCKFIELD The value of field NAME in whichever property block holds it: the
%   top level of a FLAT v2 document (top-level `id`, no `base`; did-schema
%   [flat document layout is the target], Jess Haley, 2026-11-30), else the
%   property block of a nested one.
arguments
    d struct
    name {mustBeText}
end

v = [];
if isfield(d, 'id') && ~isfield(d, 'base')
    if isfield(d, name)
        v = d.(name);
    end
    return;
end
fns = fieldnames(d);
for k = 1:numel(fns)
    b = d.(fns{k});
    if isstruct(b) && isscalar(b) && isfield(b, name) ...
            && ~any(strcmp(fns{k}, {'base', 'document_class', 'files'}))
        v = b.(name);
        return;
    end
end
end

function assumeCompositionSchema(testCase)
%ASSUMECOMPOSITIONSCHEMA Skip unless the schema has what these targets need:
%   statements by composition (an `observation` that takes a value kind, and
%   `intensity`), the two body classes and `entity`; and unless the v1
%   lightsheet shape can be read, from NDI's v1 templates (assumeV1Template).
%   The v1 classes are not asked of DID_SCHEMA_PATH: did-schema deleted its v1
%   tombstones (Decided by Jess Haley, 2026-10-27 [carried v1 validates against
%   NDI templates]), so asking it filtered every test here
%   (VH-Lab/DID-matlab#653).
try
    cache = did2.schema.cache.shared();
    need = {'observation', 'intensity', 'sampled_body', 'opaque_body', 'entity'};
    missing = need(~cellfun(@(c) cache.hasClass(c), need));
    hasKind = cache.hasClass('observation') && ~isempty(cache.valueKindRule('observation'));
catch err
    assumeFail(testCase, ['the schema cache did not load: ' err.message]);
    return;
end
assumeEmpty(testCase, missing, sprintf( ...
    'DID_SCHEMA_PATH lacks %s: not a did-schema with the lightsheet targets.', ...
    strjoin(missing, ', ')));
assumeTrue(testCase, hasKind, ...
    'DID_SCHEMA_PATH predates statements by composition (observation takes no value kind).');
assumeV1Template(testCase, {'lightsheetZarrPyramid', 'lightsheetZarrLevel'});
end

function assumeV1Template(testCase, classNames)
%ASSUMEV1TEMPLATE Skip unless NDI's v1 templates (did2.schema.v1Templates) hold
%   every class in CLASSNAMES, by NDI's own camelCase class_name.
arguments
    testCase (1,1) matlab.unittest.TestCase
    classNames {mustBeA(classNames, 'cell')}
end

T = did2.schema.v1Templates();
assumeTrue(testCase, T.present, sprintf( ...
    'no NDI v1 templates are readable (root "%s"): the v1 lightsheet shape cannot be read.', T.root));
missing = classNames(~cellfun(@(c) isKey(T.byClass, c), classNames));
assumeEmpty(testCase, missing, sprintf('the NDI v1 templates at %s lack %s.', ...
    T.root, strjoin(missing, ', ')));
end

function root = fixtureTemplateRoot()
%FIXTURETEMPLATEROOT DID-matlab's flat copy of NDI's v1 templates.
root = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'fixtures', 'ndi_templates');
end

function msg = reasonsOf(out)
arguments
    out (1,1) struct
end

if isempty(out.quarantine)
    msg = 'no quarantined documents';
    return;
end
msg = '';
for k = 1:numel(out.quarantine)
    msg = [msg sprintf('[%s] %s\n', out.quarantine(k).class_name, ...
        out.quarantine(k).reason)]; %#ok<AGROW>
end
end

function s = pickById(out, id)
arguments
    out (1,1) struct
    id {mustBeText}
end

s = [];
for k = 1:numel(out.migrated)
    d = out.migrated{k}.toStruct();
    if strcmp(did2.document.idOf(d), id)
        s = d;
        return;
    end
end
end

function c = pickByClass(out, className)
arguments
    out (1,1) struct
    className {mustBeText}
end

c = {};
for k = 1:numel(out.migrated)
    d = out.migrated{k}.toStruct();
    if strcmp(d.document_class.class_name, className)
        c{end+1} = d; %#ok<AGROW>
    end
end
end

function b = onlyBody(testCase, out)
arguments
    testCase (1,1) matlab.unittest.TestCase
    out (1,1) struct
end

c = pickByClass(out, 'sampled_body');
assertEqual(testCase, numel(c), 1, reasonsOf(out));
b = c{1};
end

function names = superNames(d)
arguments
    d struct
end

sc = d.document_class.superclasses;
if isstruct(sc); sc = num2cell(sc); end
names = cellfun(@(s) char(s.class_name), sc, 'UniformOutput', false);
end

function v = edge(d, name)
arguments
    d % a body, or [] when the test found none (then '')
    name {mustBeText}
end

v = '';
if ~isfield(d, 'depends_on') || isempty(d.depends_on); return; end
deps = d.depends_on;
if isstruct(deps); deps = num2cell(deps); end
for k = 1:numel(deps)
    if strcmp(deps{k}.name, name)
        if isfield(deps{k}, 'document_id'); v = char(deps{k}.document_id);
        else; v = char(deps{k}.value); end
        return;
    end
end
end

function v = edgeAll(d, name)
%EDGEALL Every value of the edge NAME (an edge family repeats its name).
arguments
    d % a body, or [] when the test found none (then {})
    name {mustBeText}
end

v = {};
if ~isfield(d, 'depends_on') || isempty(d.depends_on); return; end
deps = d.depends_on;
if isstruct(deps); deps = num2cell(deps); end
for k = 1:numel(deps)
    if strcmp(deps{k}.name, name)
        if isfield(deps{k}, 'document_id'); v{end+1} = char(deps{k}.document_id); %#ok<AGROW>
        else; v{end+1} = char(deps{k}.value); end %#ok<AGROW>
    end
end
end

function c = versionAssertions(out)
%VERSIONASSERTIONS The statements whose variable is the software version:
%   IAO:0000129 "version number" ([lightsheet pipeline version is version
%   number], Jess Haley, 2026-12-02; 'version' before).
arguments
    out (1,1) struct
end

c = {};
for k = 1:numel(out.migrated)
    d = out.migrated{k}.toStruct();
    v = blockField(d, 'variable');
    if iscell(v) && ~isempty(v); v = v{1}; end
    if isstruct(v) && isfield(v, 'node') && strcmpi(char(v.node), 'IAO:0000129')
        c{end+1} = d; %#ok<AGROW>
    end
end
end

function s = sessionEntity()
%SESSIONENTITY The session DOCUMENT, in the V_eta form
%   ndi.setup.V2.entityDocuments writes: an `entity` of type session, its
%   base.session_id the session's id.
s = did2.build.document('entity', struct('type', 'session', 'local_identifier', 'brain 7 session'), ...
    'SessionId', 'sess_ls_1', 'Validate', false);
end

function keys = axisList(blk)
%AXISLIST One entry per dimension of BLK (a `data` block), in array order:
%   the covariate along exactly that dimension (data_body AMENDMENT 6; the
%   former key's positions), with the dimension's own `n`, `chunk` and term
%   (`dimTerm`) added. A dimension with no covariate gives {variable: its
%   term, n, chunk}. jLightsheetAxes writes one covariate per dimension, its
%   variable the dimension's term, so `variable.name` names the axis.
ax = did2.unittest.helpers.axesOf(blk);
keys = cell(1, numel(ax));
for i = 1:numel(ax)
    k = ax(i).cov;
    if isempty(k); k = struct('variable', ax(i).term); end
    k.n = ax(i).n;
    k.chunk = ax(i).chunk;
    k.dimTerm = ax(i).term;
    keys{i} = k;
end
end

function blk = obsAxes(obs)
%OBSAXES The carried dimensions + covariates of a pyramid observation, as a block.
blk = struct('dimensions', {blockField(obs, 'dimensions')}, ...
    'covariates', {blockField(obs, 'covariates')});
end

function tf = isRegular(k)
%ISREGULAR origin + spacing present (AMENDMENT 6 removed `regular`; their
%   presence says it).
tf = isfield(k, 'origin') && ~isempty(k.origin) && isfield(k, 'spacing') && ~isempty(k.spacing);
end

function names = textNames(t)
%TEXTNAMES A `text` covariate's strings as a 1xN cellstr (a JSON round trip
%   may give a char for one string).
if ischar(t) || isstring(t); t = cellstr(t); end
names = reshape(cellfun(@char, t, 'UniformOutput', false), 1, []);
end

function n = termNode(v)
arguments
    v % a term, a cell holding one, or anything else (then '')
end

if iscell(v); v = v{1}; end
n = '';
if isstruct(v) && isfield(v, 'node'); n = char(v(1).node); end
end

function n = termName(v)
arguments
    v % a term, a cell holding one, or text
end

if iscell(v); v = v{1}; end
if isstruct(v); n = char(v(1).name); else; n = char(v); end
end

function b = elementBytes(dtype)
arguments
    dtype {mustBeText}
end

tok = regexp(dtype, '^[<>|][uifcb](\d+)$', 'tokens', 'once');
if ~isempty(tok)
    b = str2double(tok{1});
    return;
end
switch dtype
    case {'uint8', 'int8', 'logical'};          b = 1;
    case {'uint16', 'int16'};                   b = 2;
    case {'uint32', 'int32', 'single'};         b = 4;
    case {'uint64', 'int64', 'double'};         b = 8;
    otherwise;                                  b = NaN;
end
end

% ===================== fixtures, built from the writer ======================

function v1 = pyramidV1()
%PYRAMIDV1 writerPyramidV1 with `pyramid_type` empty, so the tests of the
%   fold keep their exact carried fields; the writer's own type is kept
%   as text ([pyramid type kept as text], Jess Haley, 2026-10-25,
%   testAPyramidsTypeIsKeptAsTextInTheReport).
v1 = writerPyramidV1();
v1.lightsheetZarrPyramid.pyramid_type = '';
end

function testAPyramidsTypeIsKeptAsTextInTheReport(testCase)
% [pyramid type kept as text] (Jess Haley, 2026-10-25, "4d"; replaces the
% 2026-10-15 drop): the writer's NGFF multiscales type is carried beside the
% name, verbatim, as carried fields in the migration report ([notes are not
% storage], 2026-12-11; the notes tail before). [notes are not storage covers
% every notes field] (Jess Haley, 2026-12-15): they STAY there after the
% pass. INVERTED: the pass moved both into the store body's notes and removed
% them from the report. INVERTS testAPyramidStatingItsTypeIsCarriedWholeAsV1.
assumeCompositionSchema(testCase);
out = runJ(writerPyramidV1());
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
obs = pickById(out, 'pyr_ls_1');
verifyLabel(testCase, obs, 'brain 7 cleared', ...
    'the label is the display name ([statements have a display name])');
f = did2.convert.migrationReport('carriedFields', 'pyr_ls_1');
verifyEqual(testCase, sort({f.field}), {'pyramid_name', 'pyramid_type'}, ...
    'name and type are carried fields until the pass places them ([notes are not storage])');
% the store body is built from the fileReference record, so the batch needs it
assumeV1Template(testCase, {'fileReference'});
% a run writer's run, as fromV1Database and ndi.migrate.local hold one: the
% pass's own revalidation does not begin a run of its own inside it
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
[out, ~] = runWithPass({writerPyramidV1(), fileReferenceV1('fref_store_1')});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
bodies = pickByClass(out, 'opaque_body');
assertEqual(testCase, numel(bodies), 1, reasonsOf(out));
d = did2.unittest.helpers.notesOf(did2.document.blockOf(bodies{1}, 'data_body'));
verifyFalse(testCase, contains(d, 'NGFF'), d);
f = did2.convert.migrationReport('carriedFields', 'pyr_ls_1');
verifyEqual(testCase, sort({f.field}), {'pyramid_name', 'pyramid_type'}, ...
    'still carried after the pass');
verifyEqual(testCase, f(strcmp({f.field}, 'pyramid_type')).value, 'mean');
r = did2.convert.migrationReport('collect', out.migrated);
verifyEqual(testCase, sort({r.carried_fields(strcmp({r.carried_fields.document_id}, ...
    'pyr_ls_1')).field}), {'pyramid_name', 'pyramid_type'}, ...
    'the report the run writes lists both');
end

function testTheNgffNameAndTypeStayCarriedAfterThePass(testCase)
% [notes are not storage covers every notes field] (Jess Haley, 2026-12-15):
% with the source record folded into the store body, the NGFF multiscales
% name (pyramidV1 states no type) stays a carried field of the observation
% (carry-208) in the run's report, and no document's notes hold it.
assumeCompositionSchema(testCase);
assumeV1Template(testCase, {'fileReference'});
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
[out, rep] = runWithPass({pyramidV1(), fileReferenceV1('fref_store_1')});
verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
verifyEqual(testCase, rep.stores_folded, 1);
f = did2.convert.migrationReport('carriedFields', 'pyr_ls_1');
hit = find(strcmp({f.field}, 'pyramid_name'), 1);
assertNotEmpty(testCase, hit, 'the name is still carried after the fold');
verifyEqual(testCase, f(hit).value, 'mean');
verifyEqual(testCase, f(hit).carry, 'carry-208');
for k = 1:numel(out.migrated)
    verifyFalse(testCase, contains(jsonencode(out.migrated{k}.toStruct()), 'NGFF multiscales'), ...
        sprintf('document %d', k));
end
end

function testANoSourcePyramidGetsAFileLessStoreBody(testCase)
% [no-source pyramid gets a file-less store body] (Jess Haley, 2026-10-25;
% replaces [no-source pyramid carried as v1], which INVERTED this test): with no
% source file the migrator itself mints the store body, an opaque_body of the
% observation with no file member, its format from the dtype ('<u2' is an NGFF
% typestring: OME-Zarr), saying the source's location is not recorded. It
% validates, and the pass leaves it alone. [notes are not storage covers every
% notes field] (Jess Haley, 2026-12-15): the NGFF name and type are carried
% fields of the observation, as for a pyramid with a source, and are in no
% document's notes. INVERTED: the body's notes held them.
assumeCompositionSchema(testCase);
v1 = writerPyramidV1();
v1.depends_on = v1.depends_on(~strcmp({v1.depends_on.name}, 'source_file_id'));
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
for pass = [false true]
    if pass
        [out, ~] = runWithPass({v1});
    else
        out = runJ(v1);
    end
    f = did2.convert.migrationReport('carriedFields', 'pyr_ls_1');
    verifyEqual(testCase, sort({f.field}), {'pyramid_name', 'pyramid_type'}, ...
        sprintf('pass %d: carried with no source too', pass));
    verifyEqual(testCase, f(strcmp({f.field}, 'pyramid_name')).carry, 'carry-208');
    verifyEqual(testCase, f(strcmp({f.field}, 'pyramid_type')).carry, 'carry-209');
    verifyEqual(testCase, numel(out.quarantine), 0, reasonsOf(out));
    verifyEqual(testCase, numel(out.passthrough), 0, 'nothing is carried as v1');
    bodies = pickByClass(out, 'opaque_body');
    assertEqual(testCase, numel(bodies), 1, reasonsOf(out));
    b = bodies{1};
    verifyEqual(testCase, edge(b, 'owner_id'), 'pyr_ls_1');
    verifyEqual(testCase, did2.document.blockOf(b, 'data_body').format.node, 'EMPTY:0000259');
    verifyTrue(testCase, ~isfield(b, 'files') || isempty(b.files) ...
        || ~isfield(b.files, 'file_list') || isempty(b.files.file_list), 'no file member');
    d = did2.unittest.helpers.notesOf(did2.document.blockOf(b, 'data_body'));
    verifyFalse(testCase, contains(d, 'NGFF'), d);
    verifyTrue(testCase, contains(d, 'location is not recorded'), d);
    obs = pickById(out, 'pyr_ls_1');
    verifyFalse(testCase, contains(jsonencode(obs), 'NGFF'), 'no NGFF text on the observation');
end
end

function testANoSourcePyramidWithNoDtypeIsCarriedAsV1(testCase)
% No source file and no dtype: the store body's format cannot be read, so the
% pyramid is carried whole as v1 rather than given an invented format.
v1 = writerPyramidV1();
v1.depends_on = v1.depends_on(~strcmp({v1.depends_on.name}, 'source_file_id'));
v1.lightsheetZarrPyramid.dtype = '';
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, numel(out.migrated), 1, 'one document: the v1 source');
verifyEqual(testCase, numel(out.passthrough), 1, 'recorded as a pass-1 passthrough');
verifyTrue(testCase, contains(out.summary.migration_notes.carried_as_v1.distinct_details{1}, ...
    'no dtype'));
end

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

function v1 = smartSpimPyramidV1()
%SMARTSPIMPYRAMIDV1 A pyramid as fromSPIM makes one: dtype a MATLAB class name,
%   axes_units with t and c unitless; its source_file_id names the folder.
v1 = pyramidV1();
v1.lightsheetZarrPyramid.dtype = 'uint16';
v1.lightsheetZarrPyramid.axes_units = ',,micrometer,micrometer,micrometer';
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

function v1 = fileReferenceV1(id)
%FILEREFERENCEV1 A fileReference as ndi.fun.doc.lightsheet.makeSourceFile
%   describes an OME-Zarr store (a DIRECTORY): fileSize 0 (only a plain file
%   is sized), checksum the MD5 of `.zattrs`, dates as datenums, formatOntology
%   left empty. Field names as universalRenames leaves them (snake_case).
arguments
    id {mustBeText}
end

v1 = struct();
v1.document_class = struct( ...
    'definition', '$NDIDOCUMENTPATH/fileReference.json', ...
    'validation', '$NDISCHEMAPATH/fileReference_schema.json', ...
    'class_name', 'fileReference', ...
    'property_list_name', 'fileReference', ...
    'class_version', 1, ...
    'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.depends_on = struct('name', {}, 'value', {});   % makeSourceFile: no documentID given
v1.base = struct('id', id, 'session_id', 'sess_ls_1', 'name', '', ...
    'datestamp', '2026-10-01T12:00:00.000Z');
v1.fileReference = struct( ...
    'filename', 'brain7.ome.zarr', ...
    'originalPath', '/data/stores/brain7.ome.zarr', ...
    'formatOntology', '', ...
    'dateCreated', datenum(2024, 1, 2, 3, 4, 5), ...
    'dateUpdated', datenum(2024, 1, 3, 3, 4, 5), ...
    'fileSize', 0, ...
    'checksum', '0123456789abcdef0123456789abcdef', ...
    'checksumAlgorithm', 'MD5');
end
