function tests = testFlatFieldRenames
%TESTFLATFIELDRENAMES The field renames of the flat layout: written by the
%   name the schema declares, read by either name.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md (did-schema #414):
%   Decided by Jess Haley, 2026-12-01 [field renames for consistency]
%   (global_identifier -> global_identifiers; file_pattern -> file_patterns;
%   epoch_map_pattern -> probe_map_patterns; epoch_map_format ->
%   probe_map_class; filename -> file_name; epoch_parameter_reader.file_regex
%   -> file_patterns, a one-entry list) and [timestamps, entity_type and
%   text_kind] (file_created -> file_creation_timestamp, file_modified ->
%   file_modification_timestamp). acquisition_reader.reader_string is NOT
%   renamed: the did-schema switch keeps it (the reader design is
%   undecided), so it is written as on V2 on every schema.
%
%   The tests check that
%     - did2.schema.fieldRenames holds exactly those eight names (written out
%       here, not read from the code under test), and not reader_string;
%     - did2.schema.renamedField gives the old name on the configuration
%       schema set (did2.unittest.helpers.useConfigurationSchema: did-schema
%       at 8f79be1d, whose class files declare the old names) and on a copy
%       of it, and the new name on a copy whose class files declare the new
%       names (made here by renaming the declarations in a copy, as
%       did-schema #414 did);
%     - did2.schema.renamedFieldOf reads whichever name a document carries;
%     - the filenavigator migrator writes file_patterns, probe_map_patterns
%       and probe_map_class on the renamed flat copy, and its inverse
%       rebuilds the v1 document from them;
%     - did2.convert.readerFormat maps a reader string to its file-format term
%       and back, by node first, and finds nothing for a string with no term.
%   The denominator (class files renamed in the copy) is printed first.
%   Until 2026-12-12 the old names were read on that set NESTED; every v2
%   document is flat now ([no nested v2; layout switch is temporary], Jess
%   Haley, 2026-12-01), so it is read flat.
%
%   Run with:  results = runtests('did2.unittest.testFlatFieldRenames');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 flat field-rename tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
old = did2.unittest.helpers.useConfigurationSchema(testCase);
testCase.TestData.oldNames = namesOn(old);
testCase.TestData.old = old;   % stays the old-named set's cache after the switch below
[~, flat] = did2.unittest.helpers.flatLayoutSchema(testCase, 'KindCells', true);
testCase.TestData.flatCopyNames = namesOn(flat);
% rename the declarations in the flat copy, as the switched schema names them
edited = renameDeclarations(flat.schemaPath);
did2.schema.cache.setSchemaPath(flat.schemaPath);   % re-read the edited files
testCase.TestData.edited = edited;
fprintf('testFlatFieldRenames: %d class file(s) renamed in the flat copy: %s\n', ...
    numel(edited), strjoin(edited, ', '));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the table ==============================================

function testTheRenameTableHoldsTheDecidedNames(testCase)
expected = struct( ...
    'global_identifier', 'global_identifiers', ...
    'file_pattern', 'file_patterns', ...
    'epoch_map_pattern', 'probe_map_patterns', ...
    'epoch_map_format', 'probe_map_class', ...
    'filename', 'file_name', ...
    'file_regex', 'file_patterns', ...
    'file_created', 'file_creation_timestamp', ...
    'file_modified', 'file_modification_timestamp');
verifyEqual(testCase, did2.schema.fieldRenames(), expected);
end

% ===================== the writer's name ======================================

function testASchemaThatDeclaresTheOldNamesKeepsThem(testCase)
n = testCase.TestData.oldNames;
for k = 1:size(n, 1)
    verifyEqual(testCase, n{k, 3}, n{k, 2}, sprintf('%s.%s', n{k, 1}, n{k, 2}));
end
end

function testACopyThatDeclaresTheOldNamesKeepsThem(testCase)
% copying the set does not rename a field the class files still declare
% (did2.unittest.helpers.flatLayoutSchema copies the set and names the kind
% cells, nothing else)
n = testCase.TestData.flatCopyNames;
for k = 1:size(n, 1)
    verifyEqual(testCase, n{k, 3}, n{k, 2}, sprintf('%s.%s', n{k, 1}, n{k, 2}));
end
end

function testASchemaThatDeclaresTheNewNamesUsesThem(testCase)
verifyEqual(testCase, did2.schema.renamedField('entity', 'global_identifier'), 'global_identifiers');
verifyEqual(testCase, did2.schema.renamedField('epoch_file_pattern', 'file_pattern'), 'file_patterns');
verifyEqual(testCase, did2.schema.renamedField('epoch_file_pattern', 'epoch_map_pattern'), 'probe_map_patterns');
verifyEqual(testCase, did2.schema.renamedField('epoch_file_pattern', 'epoch_map_format'), 'probe_map_class');
verifyEqual(testCase, did2.schema.renamedField('opaque_body', 'filename'), 'file_name');
verifyEqual(testCase, did2.schema.renamedField('data_body', 'file_created'), 'file_creation_timestamp');
verifyEqual(testCase, did2.schema.renamedField('data_body', 'file_modified'), 'file_modification_timestamp');
% a name outside the table is returned as it is
verifyEqual(testCase, did2.schema.renamedField('entity', 'name'), 'name');
% the reader string keeps its name on the switched schema too
verifyEqual(testCase, did2.schema.renamedField('acquisition_reader', 'reader_string'), 'reader_string');
end

% ===================== the reader's name ======================================

function testAReaderTakesWhicheverNameTheDocumentCarries(testCase)
verifyEqual(testCase, did2.schema.renamedFieldOf(struct('filename', 'a.bin'), 'filename'), 'filename');
verifyEqual(testCase, did2.schema.renamedFieldOf(struct('file_name', 'a.bin'), 'filename'), 'file_name');
verifyEqual(testCase, did2.schema.renamedFieldOf(struct('global_identifiers', {{'doi:1'}}), ...
    'global_identifier'), 'global_identifiers');
verifyEqual(testCase, did2.schema.renamedFieldOf(struct(), 'file_created'), 'file_created');
verifyEqual(testCase, did2.schema.renamedFieldOf([], 'file_modified'), 'file_modified');
end

% ===================== a migrator and its inverse =============================

function testTheFileNavigatorWritesTheNewNamesAndRoundTrips(testCase)
v1 = navBody('{ ''#\.rhd\>'', ''#\.tsv\>'' }', 'ndi.epoch.epochprobemap_daqsystem', ...
    '{ ''(.*)epochprobemap.ndi'' }');
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
efp = [];
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), 'epoch_file_pattern')
        efp = out.migrated{k};
    end
end
assertNotEmpty(testCase, efp);
s = efp.toStruct();
verifyEqual(testCase, s.file_patterns, {'#\.rhd\>', '#\.tsv\>'});
verifyEqual(testCase, s.probe_map_patterns, {'(.*)epochprobemap.ndi'});
verifyEqual(testCase, s.probe_map_class, 'ndi.epoch.epochprobemap_daqsystem');
for old = {'file_pattern', 'epoch_map_pattern', 'epoch_map_format'}
    verifyFalse(testCase, isfield(s, old{1}), ['the old name ' old{1} ' is not written']);
end
% the inverse rebuilds the v1 fields from the new names
bodies = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
[back, spec] = did2.convert.roundtrip.filenavigator(bodies);
verifyEmpty(testCase, spec.unplaced);
verifyEqual(testCase, back.filenavigator.epochprobemap_class, 'ndi.epoch.epochprobemap_daqsystem');
verifyEqual(testCase, back.filenavigator.fileparameters, v1.filenavigator.fileparameters);
verifyEqual(testCase, back.filenavigator.epochprobemap_fileparameters, ...
    v1.filenavigator.epochprobemap_fileparameters);
end

function testTheMigrationsSchemaCacheChoosesTheNames(testCase)
% a migrator is called with no cache: did2.schema.renamedField asks the
% cache the migration was given (did2.schema.migrationCache), not the
% shared one. Here the shared set declares the new names and the
% migration's SchemaCache is the configuration set, which keeps the old ones.
restore = did2.schema.migrationCache('use', testCase.TestData.old);
verifyEqual(testCase, did2.schema.renamedField('entity', 'global_identifier'), 'global_identifier');
clear restore
verifyEmpty(testCase, did2.schema.migrationCache(), 'the registration ends with its scope');
verifyEqual(testCase, did2.schema.renamedField('entity', 'global_identifier'), 'global_identifiers');
% v1_to_v2 registers its SchemaCache for the call and no longer (here the
% shared one; did2.build's default cache is the registered one, so the
% builder and the migrators use one schema)
v1 = navBody('{ ''#\.rhd\>'' }', 'ndi.epoch.epochprobemap_daqsystem', ...
    '{ ''(.*)epochprobemap.ndi'' }');
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'SchemaCache', did2.schema.cache.shared());
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, did2.schema.migrationCache(), 'v1_to_v2 leaves no registration behind');
end

% ===================== the reader string's format term ========================

function testAReaderStringMapsToItsFormatTermAndBack(testCase)
[t, found] = did2.convert.readerFormat('toTerm', 'tiffstack');
verifyTrue(testCase, found);
verifyEqual(testCase, t, struct('node', 'EDAM:format_3591', 'name', 'TIFF'));
[s, found] = did2.convert.readerFormat('toReaderString', t);
verifyTrue(testCase, found);
verifyEqual(testCase, s, 'tiffstack');
% by node first: a name that disagrees does not change the answer
[s, found] = did2.convert.readerFormat('toReaderString', ...
    struct('node', 'EDAM:format_3997', 'name', 'something else'));
verifyTrue(testCase, found);
verifyEqual(testCase, s, 'mp4');
% by name when there is no node
[s, found] = did2.convert.readerFormat('toReaderString', struct('node', '', 'name', 'AVI'));
verifyTrue(testCase, found);
verifyEqual(testCase, s, 'avi');
end

function testAReaderStringWithNoTermFindsNone(testCase)
% 'intan' (Intan RHD) has no EDAM term and no EMPTY term is minted here
[t, found] = did2.convert.readerFormat('toTerm', 'intan');
verifyFalse(testCase, found);
verifyEmpty(testCase, t);
% another spelling of a mapped reader is not mapped: the way back would
% give the other spelling, and the migration is lossless
[~, found] = did2.convert.readerFormat('toTerm', 'tif');
verifyFalse(testCase, found);
[s, found] = did2.convert.readerFormat('toReaderString', struct('node', 'EDAM:format_9999', 'name', ''));
verifyFalse(testCase, found);
verifyEqual(testCase, s, '');
end

% ===================== helpers ================================================

function n = namesOn(cache)
% {class, old name, the name renamedField gives on CACHE}
n = { ...
    'entity', 'global_identifier'; ...
    'epoch_file_pattern', 'file_pattern'; ...
    'epoch_file_pattern', 'epoch_map_pattern'; ...
    'epoch_file_pattern', 'epoch_map_format'; ...
    'opaque_body', 'filename'; ...
    'data_body', 'file_created'; ...
    'data_body', 'file_modified'; ...
    'epoch_parameter_reader', 'file_regex'; ...
    'acquisition_reader', 'reader_string'};
for k = 1:size(n, 1)
    n{k, 3} = did2.schema.renamedField(n{k, 1}, n{k, 2}, cache);
end
end

function edited = renameDeclarations(root)
% rename the field declarations of the plain renames in the class files under
% ROOT (a text edit at the fixed indentation of a class's own fields; each
% anchor must match once). A file that already declares the new name (the
% switched schema) is left as it is.
plan = { ...
    'entity', {'global_identifier', 'global_identifiers'}; ...
    'epoch_file_pattern', {'file_pattern', 'file_patterns'; ...
                           'epoch_map_pattern', 'probe_map_patterns'; ...
                           'epoch_map_format', 'probe_map_class'}; ...
    'data_body', {'filename', 'file_name'; ...
                  'file_created', 'file_creation_timestamp'; ...
                  'file_modified', 'file_modification_timestamp'}};
edited = {};
for p = 1:size(plan, 1)
    files = dir(fullfile(root, '**', [plan{p, 1} '.json']));
    if numel(files) ~= 1
        error('testFlatFieldRenames:anchor', '%d files named %s.json under %s', ...
            numel(files), plan{p, 1}, root);
    end
    file = fullfile(files(1).folder, files(1).name);
    txt = fileread(file);
    pairs = plan{p, 2};
    changed = false;
    for r = 1:size(pairs, 1)
        to = sprintf('\n            "name": "%s",', pairs{r, 2});
        if contains(txt, to)
            continue;   % already the new name
        end
        from = sprintf('\n            "name": "%s",', pairs{r, 1});
        if numel(strfind(txt, from)) ~= 1
            error('testFlatFieldRenames:anchor', '%s: %d top-level `%s` fields', ...
                file, numel(strfind(txt, from)), pairs{r, 1});
        end
        txt = strrep(txt, from, to);
        changed = true;
    end
    if changed
        fid = fopen(file, 'w');
        if fid < 0
            error('testFlatFieldRenames:write', 'cannot write %s', file);
        end
        fwrite(fid, txt);
        fclose(fid);
        edited{end+1} = plan{p, 1}; %#ok<AGROW>
    end
end
end

function v1 = navBody(fileParams, mapClass, mapParams)
% a did_v1 filenavigator, as NDI's template declares it (the same fixture as
% testMigratorsJFileNavSoftware)
v1 = struct();
v1.document_class = struct('class_name', 'filenavigator', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', 'fn_1', 'session_id', 'sess_1', 'name', 'intan1_nav', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.filenavigator = struct( ...
    'ndi_filenavigator_class',      'ndi.file.navigator', ...
    'fileparameters',               fileParams, ...
    'epochprobemap_class',          mapClass, ...
    'epochprobemap_fileparameters', mapParams);
end
