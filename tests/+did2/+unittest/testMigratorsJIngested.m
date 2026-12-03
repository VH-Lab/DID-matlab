function tests = testMigratorsJIngested
%TESTMIGRATORSJINGESTED The daq ingested-payload family (#66), TargetVersion 'V_eta'.
%
%   Covers the three did_v1 ingestion classes and the mfdaq subtype that folds
%   into one of them:
%
%     daqmetadatareader_epochdata_ingested -> acquisition_metadata_file
%     daqreader_epochdata_ingested         -> + N relative_reference (source kept as v1)
%     daqreader_image_epochdata_ingested   -> + N relative_reference (source kept as v1)
%     daqreader_mfdaq_epochdata_ingested   -> handed on as v1 ([retired classes leave V2])
%
%   ---------------------------------------------------------------------
%   WHAT THE FIXTURES ARE BUILT FROM, AND WHY IT MATTERS
%   ---------------------------------------------------------------------
%   EVERY fixture below is built from the NDI WRITER on `origin/main`, never from
%   a DID-side schema and never from the template alone. The template says only
%   `epochtable: { epochclock: "", t0_t1: "" }`; the writer says what is inside:
%
%     +ndi/+daq/+reader/mfdaq.m:775-781  and  +ndi/+daq/+reader/image.m:182-189
%        ec_{i} = ec{i}.ndi_clocktype2char();          % CELL of char
%        ...epochtable.epochclock = ec_;
%        ...epochtable.t0_t1 = ndi.fun.doc.t0_t1cell2array(obj.t0_t1(epochfiles));
%     +ndi/+fun/+doc/t0_t1cell2array.m
%        t0t1_out = zeros(2,numel(t0t1_in));           % 2-by-Nclocks MATRIX
%     +ndi/+daq/metadatareader.m:134-144
%        epochid_struct.epochid = epoch_id;
%        d = d.set_dependency_value('daqmetadatareader_id', obj.id());
%        d = d.add_file('data.bin',[metadatafile '.nbf.tgz']);
%
%   Building a fixture from an ASSUMED shape is what produced the ~2,078
%   distance_metadata quarantines: the migrator's unit test passed against a
%   shape no real document has, so the migrator never worked on real data.
%
%   ---------------------------------------------------------------------
%   THE GUARD IS THE SUBJECT OF HALF THESE TESTS, NOT AN EDGE CASE
%   ---------------------------------------------------------------------
%   All three targets need an `epoch` DOCUMENT to point at, and no migrator mints
%   one yet (#60's migrator half). So on every real did_v1 document today these
%   migrators pass their input through, and the fold is exercised here by adding
%   the `epoch_id` edge the epoch pass will add. Both branches are tested,
%   deliberately: a test that only drove the fold would be asserting behaviour
%   the corpus never reaches, and a test that only drove the guard would not
%   notice the fold rotting.
%
%   UNVERIFIED: there is no MATLAB in the authoring environment, so none of these
%   tests has been executed. They are written from the code as it stands and from
%   the writer evidence quoted above.
%
%   Run with:  results = runtests('did2.unittest.testMigratorsJIngested');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% The migrators run inside did2.convert.v1_to_v2, which disarms the
% TermRegistry strict mode for the call (T19: the check is for imports; a
% migrator transcribes the source's own terms, which the registry need not
% hold yet). A test that calls a migrator directly runs it the same way.
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== harness =============================================

function out = runJ(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function out = runJValidated(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
end

function v = depVal(doc, name)
%DEPVAL Read a depends_on target tolerantly.
%   A body a migrator MINTS spells the target `value`; a body that has been
%   through did2.convert.universalRenames spells it `document_id`. A passthrough
%   test and a fold test therefore read different keys off the same field name,
%   and hard-coding either one makes half the assertions silently read ''.
v = '';
deps = doc.get('depends_on');
for k = 1:numel(deps)
    d = deps(k);
    if ~isfield(d, 'name') || ~strcmp(char(d.name), name)
        continue;
    end
    for key = {'document_id', 'value', 'id'}
        f = key{1};
        if isfield(d, f) && ~isempty(d.(f))
            v = char(d.(f));
            return;
        end
    end
    return;
end
end

function names = classNames(out)
names = cell(1, numel(out.migrated));
for k = 1:numel(out.migrated)
    names{k} = did2.unittest.helpers.classKey(out.migrated{k});
end
end

function docs = docsOfClass(out, className)
%DOCSOFCLASS OUT's documents of CLASSNAME. For relative_time_reference on the
%   time model's schema (did-schema #306, where it is retired: [old time
%   classes retire as the new value lands], Jess Haley, 2026-12-02), the
%   migration's time_reference documents read in today's shape through
%   did2.convert.roundtrip.timeReferenceView (helpers.viewResultTimes, which
%   fails if a retired class was written), so every check of the lifted
%   clock, its extent and its referent runs on both schemas.
docs = {};
if strcmp(className, 'relative_time_reference')
    out = did2.unittest.helpers.viewResultTimes(out, standInEpochs(out));
end
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), className)
        docs{end+1} = out.migrated{k}; %#ok<AGROW>
    end
end
end

function stubs = standInEpochs(out)
%STANDINEPOCHS The epochs the reader lift's times are framed by, as entities.
%   These unit tests run one ingested document, so the epoch its epoch_id
%   names (whose time the lift writes: did2.convert.epochClockReferences,
%   frame and, for dev_local_time, origin the epoch) is not in the batch. The
%   view (did2.convert.roundtrip.timeReferenceView) places a time by what its
%   frame IS, so each missing frame is given as a bare epoch entity, which is
%   what the lift's epoch_id names. Only on the time model's schema.
stubs = {};
if ~did2.convert.timeModel(); return; end
have = {};
frames = {};
for k = 1:numel(out.migrated)
    b = out.migrated{k};
    if isa(b, 'did2.document'); b = b.toStruct(); end
    if ~isempty(did2.document.idOf(b)); have{end+1} = char(did2.document.idOf(b)); end %#ok<AGROW>
    if ~isfield(b, 'depends_on') || isempty(b.depends_on); continue; end
    deps = b.depends_on;
    if iscell(deps); deps = [deps{:}]; end
    for e = 1:numel(deps)
        if strcmp(deps(e).name, 'frame_id')
            if isfield(deps(e), 'value') && ~isempty(deps(e).value)
                frames{end+1} = char(deps(e).value); %#ok<AGROW>
            elseif isfield(deps(e), 'document_id') && ~isempty(deps(e).document_id)
                frames{end+1} = char(deps(e).document_id); %#ok<AGROW>
            end
        end
    end
end
epochType = did2.convert.registeredTerm(did2.build.vocabulary('entity_type', 'epoch'), ...
    'recording epoch');
missing = setdiff(unique(frames), have);
for i = 1:numel(missing)
    stubs{end+1} = struct('document_class', struct('class_name', 'entity'), ...
        'base', struct('id', missing{i}), 'depends_on', struct('name', {}, 'value', {}), ...
        'entity', struct('type', epochType, 'local_identifier', missing{i})); %#ok<AGROW>
end
end

function assumeVEtaSchemas(testCase)
%ASSUMEVETASCHEMAS Skip unless the schema cache can resolve the V_eta classes.
%   UPDATED for did-schema #88: it probes what the folds emit on #88 -- the
%   relative_time_reference lift. (`acquisition_metadata_file` was retired by
%   #73 item 61; probing it skipped every test here.)
%
%   UPDATED 2026-10-30: it no longer probes the
%   `daqmetadatareader_epochdata_ingested` tombstone. [one folder, final
%   classes only] (Jess Haley, 2026-10-29, did-schema
%   V_eta_go_forward_class_audit.md) deletes a retire class's JSON file once no
%   v1 document passes through under it; every v1 metadata document is carried
%   whole as v1 (+migrators_j/daqmetadatareader_epochdata_ingested.m, carry-046),
%   so that file goes, and probing it would skip every test here -- the same
%   trap as the acquisition_metadata_file probe above. The gate probes only
%   relative_time_reference (what the reader lift emits), whose did-schema
%   disposition is `persist` and which sits in the stable tier, the one
%   installSchemaPath falls back to.
did2.unittest.helpers.installSchemaPath(testCase, ...
    'skipping the V_eta validation tests');
try
    cache = did2.schema.cache.shared();
    % what the reader lift emits: relative_time_reference today,
    % time_reference on the time model's schema (did-schema #306), so the
    % gate does not filter every test there
    cache.getClass(did2.unittest.helpers.timeClassName());
catch err
    assumeFail(testCase, ...
        ['DID_SCHEMA_PATH does not resolve the V_eta ingested-payload ' ...
         'targets (' err.message ').']);
end
end


function names = fieldNamesOf(cache, className)
%FIELDNAMESOF Top-level field names declared anywhere in CLASSNAME's chain.
%   Reads the cache rather than a json path, so it follows superclasses and
%   cannot go stale against a moved file.
tagged = cache.fieldsFor(className);
names = {};
for k = 1:numel(tagged)
    fd = tagged(k).fieldDef;
    if isstruct(fd) && isfield(fd, 'name')
        names{end+1} = char(fd.name); %#ok<AGROW>
    end
end
end

function fd = namedField(cache, className, fieldName)
%NAMEDFIELD The declaration of one top-level field, or [] if absent.
fd = [];
tagged = cache.fieldsFor(className);
for k = 1:numel(tagged)
    d = tagged(k).fieldDef;
    if isstruct(d) && isfield(d, 'name') && strcmp(char(d.name), fieldName)
        fd = d;
        return;
    end
end
end

function names = subFieldNames(fieldDef)
%SUBFIELDNAMES Names nested one level inside a `structure` field declaration.
%   The json decoder gives `fields` as a struct array when every entry has the
%   same keys and a CELL array when they differ, and the axis entry mixes
%   shapes (ontology_term, boolean, structure), so both are handled. Returning
%   {} for a field with no nested declarations is correct, not an error.
names = {};
if ~isstruct(fieldDef) || ~isfield(fieldDef, 'fields')
    return;
end
sub = fieldDef.fields;
if iscell(sub)
    for k = 1:numel(sub)
        if isstruct(sub{k}) && isfield(sub{k}, 'name')
            names{end+1} = char(sub{k}.name); %#ok<AGROW>
        end
    end
elseif isstruct(sub)
    for k = 1:numel(sub)
        if isfield(sub(k), 'name')
            names{end+1} = char(sub(k).name); %#ok<AGROW>
        end
    end
end
end

% ===================== fixtures, built from the writer ======================

function v1 = metadataIngestedV1()
%METADATAINGESTEDV1 A daqmetadatareader_epochdata_ingested exactly as
%   +ndi/+daq/metadatareader.m:126-147 writes one: the epochid STRING block, the
%   daqmetadatareader_id edge, one file, and NO fields (the template's own
%   property block is `{}`).
v1 = struct();
v1.document_class = struct('class_name', 'daqmetadatareader_epochdata_ingested', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
        struct('class_name', 'epochid', 'class_version', '1.0.0') ]);
v1.depends_on = struct('name', {'daqmetadatareader_id'}, 'value', {'mdr_1'});
v1.base = struct('id', 'amf_1', 'session_id', 'sess_09', ...
    'name', 'ingested_metadata', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.epochid = struct('epochid', 't00001');
v1.daqmetadatareader_epochdata_ingested = struct();
v1.files = struct('file_list', {{'data.bin'}});
end

function v1 = readerIngestedV1(epochclock, t0t1)
%READERINGESTEDV1 A daqreader_epochdata_ingested with the writer's epochtable.
%   EPOCHCLOCK is a cell of clock names; T0T1 is the 2-by-Nclocks matrix
%   t0_t1cell2array produces (or, for the round-trip degeneracy reader.m:93
%   documents, a bare 2-vector).
v1 = struct();
v1.document_class = struct('class_name', 'daqreader_epochdata_ingested', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
        struct('class_name', 'epochid', 'class_version', '1.0.0') ]);
v1.depends_on = struct('name', {'daqreader_id'}, 'value', {'dr_1'});
v1.base = struct('id', 'ing_1', 'session_id', 'sess_09', ...
    'name', 'ingested', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.epochid = struct('epochid', 't00001');
v1.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {epochclock}, 't0_t1', t0t1));
% The recording archives mfdaq.m:829,916,955 attaches under runtime-computed
% names. The template declares NO files (#64, the undeclared-file gap), which is
% precisely why these bytes must survive the migration untouched.
v1.files = struct('file_list', {{'channel_list.bin', 'ai_group1_seg.nbf_1'}});
end

function v1 = imageIngestedV1()
%IMAGEINGESTEDV1 A daqreader_image_epochdata_ingested as
%   +ndi/+daq/+reader/image.m:164-232 writes one -- header + the INHERITED
%   daqreader_epochdata_ingested.epochtable + epochid + frames.bin, and exactly
%   ONE dependency, daqreader_id.
v1 = struct();
v1.document_class = struct('class_name', 'daqreader_image_epochdata_ingested', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
        struct('class_name', 'daqreader_epochdata_ingested', 'class_version', '1.0.0') ]);
v1.depends_on = struct('name', {'daqreader_id'}, 'value', {'dr_img'});
v1.base = struct('id', 'img_1', 'session_id', 'sess_09', ...
    'name', 'ingested_frames', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.epochid = struct('epochid', 't00007');
v1.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {{'dev_local_time'}}, 't0_t1', [0; 12.5]));
v1.daqreader_image_epochdata_ingested = struct( ...
    'dimension_order', 'YXCZT', ...
    'dimension_size', [64 64 1 1 3], ...
    'data_type', 'uint16', ...
    'num_frames', 3, ...
    'frametimes', [0 0.5 1.0], ...
    'clocktype', 'dev_local_time', ...
    'metadata', struct('israster', false, 'frame_period', NaN, ...
        'line_period', NaN, 'dwell_time', NaN, 'lines_per_frame', NaN, ...
        'pixels_per_line', NaN, 'bidirectional', false));
v1.files = struct('file_list', {{'frames.bin'}});
end

function v1 = withEpochEdge(v1, epochDocId)
%WITHEPOCHEDGE Add the `epoch_id` edge #60's epoch pass will add.
%   NO did_v1 DOCUMENT CARRIES THIS. It is added here, in the tests only, to
%   drive the fold branch; see jEpochDocId's header for the two commands showing
%   why it is absent today.
v1.depends_on(end+1) = struct('name', 'epoch_id', 'value', epochDocId);
end

% ===================== daqmetadatareader_epochdata_ingested ================

function testMetadataIngestedPassesThroughWithoutAnEpochDocument(testCase)
% PASS ONE, IN ISOLATION. This is the migrator's own behaviour with no epoch
% document in reach: 2,659 documents (B 1,242 / Dab 1,242 / Soph 175) pass
% through intact rather than becoming carriers with an empty required edge.
%
% WHAT CHANGED 2026-08-11, so this comment is not read as the pipeline's whole
% story: `did2.convert.epochMint` now ARMS the fold in the batch pass, after it
% has minted the epochs. It stamps the `epoch_id` edge onto exactly these
% passed-through bodies and re-runs this migrator, which is the handoff
% jEpochDocId's header describes. So a full pipeline run folds what pass 1
% leaves alone -- and this assertion stays exactly as it is, because pass 1
% must keep refusing on its own. See testEpochMint's ingested-metadata section
% for the batch half.
out = runJ(metadataIngestedV1());
verifyEqual(testCase, numel(out.migrated), 1);
doc = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(doc), ...
    'daqmetadatareader_epochdata_ingested');
% the epoch identity survives as the STRING, because that is all there is
verifyEqual(testCase, doc.get('epochid.epochid'), 't00001');
verifyEqual(testCase, depVal(doc, 'daqmetadatareader_id'), 'mdr_1');
% the bytes survive
verifyEqual(testCase, doc.get('files.file_list'), {'data.bin'});
% and it is REPORTED as a passthrough rather than counted as a success
verifyEqual(testCase, out.summary.unconverted_count, 1);% [ingested stimulus file is a body of the presentation] (Jess Haley,
% 2026-10-26): carried UNCHANGED as v1 for NDI's second pass -- stamped did_v1
verifyEqual(testCase, char(doc.get('document_class.schema_version')), 'did_v1');
verifyTrue(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'));
end

function testMetadataIngestedFoldsWhenTheEpochEdgeIsPresent(testCase)
% INVERTED for did-schema #88, which RETIRED the fold target
% `acquisition_metadata_file` (#73 item 61: the bytes become an opaque_body of
% the stimulator's term_manipulation, an NDI second-pass need). Even with the
% epoch edge present the migrator now DECLINES: the document comes back
% unchanged and passes through as its did_v1 tombstone.
out = runJ(withEpochEdge(metadataIngestedV1(), 'epoch_doc_1'));
verifyEqual(testCase, numel(out.migrated), 1);
doc = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(doc), ...
    'daqmetadatareader_epochdata_ingested');
verifyEqual(testCase, doc.get('base.id'), 'amf_1');
verifyEqual(testCase, depVal(doc, 'daqmetadatareader_id'), 'mdr_1');
verifyEqual(testCase, doc.get('files.file_list'), {'data.bin'});
verifyEqual(testCase, out.summary.unconverted_count, 1);
end


function testMetadataFoldDropsTheEpochidBlockForTheEdge(testCase)
% INVERTED for #88 with the test above: nothing folds, so the epochid block --
% the document's only epoch attribution on the passthrough -- is KEPT.
out = runJ(withEpochEdge(metadataIngestedV1(), 'epoch_doc_1'));
s = out.migrated{1}.toStruct();
verifyTrue(testCase, isfield(s, 'epochid'));
verifyEqual(testCase, out.migrated{1}.get('epochid.epochid'), 't00001');
end


function testMetadataIngestedWithNoReaderEdgePassesThrough(testCase)
v1 = withEpochEdge(metadataIngestedV1(), 'epoch_doc_1');
v1.depends_on(1).value = '';          % daqmetadatareader_id emptied
out = runJ(v1);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), ...
    'daqmetadatareader_epochdata_ingested');
end

function testMetadataIngestedWithNoBytesPassesThrough(testCase)
% `data.bin` is REQUIRED on both the NDI schema document and the V_eta class,
% and unlike depends_on NOTHING skips an empty `file` -- so a byte-less carrier
% would be a hollow document with no excuse.
v1 = withEpochEdge(metadataIngestedV1(), 'epoch_doc_1');
v1.files = struct('file_list', {{}});
out = runJ(v1);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), ...
    'daqmetadatareader_epochdata_ingested');
end

function testMetadataIngestedReadsTheFileSpellingNDIAlsoUses(testCase)
% A document written with NDI's other spelling (`file`, not `files`) still
% reaches the same disposition. UPDATED for #88: that disposition is the
% passthrough.
v1 = withEpochEdge(metadataIngestedV1(), 'epoch_doc_1');
v1 = rmfield(v1, 'files');
v1.file = struct('file_list', {{'data.bin'}});
out = runJ(v1);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), ...
    'daqmetadatareader_epochdata_ingested');
verifyEqual(testCase, out.migrated{1}.get('base.id'), 'amf_1');
end


% ===================== daqreader_epochdata_ingested ========================

function testReaderIngestedPassesThroughWithoutAnEpochDocument(testCase)
out = runJ(readerIngestedV1({'dev_local_time'}, [0; 10]));
verifyEqual(testCase, numel(out.migrated), 1);
doc = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(doc), ...
    'daqreader_epochdata_ingested');
verifyEqual(testCase, out.summary.unconverted_count, 1);
% the recording archives are untouched -- for an ingested session they are the
% only copy, which is why the source is never retired here
verifyEqual(testCase, numel(doc.get('files.file_list')), 2);
end

function testReaderIngestedLiftsOneClockToARelativeReference(testCase)
out = runJ(withEpochEdge(readerIngestedV1({'dev_local_time'}, [0; 10]), 'epoch_doc_1'));
verifyEqual(testCase, numel(out.migrated), 2);
verifyTrue(testCase, any(strcmp(classNames(out), 'daqreader_epochdata_ingested')));

refs = docsOfClass(out, 'relative_time_reference');
verifyEqual(testCase, numel(refs), 1);
ref = refs{1};
verifyEqual(testCase, depVal(ref, 'referent_id'), 'epoch_doc_1');
% INVERTED for #65 increment 2. THREE things this block used to assert are now
% wrong, and two of them were wrong before the change as well:
%   * `value.clock` was read as a bare CHAR while the schema has typed it
%     `ontology_term` since increment 1 -- the assertion agreed with the
%     migrator and with nothing else. It is now {node, name}, node STAGED EMPTY
%     (no NDIC authority is in any repo in scope).
%   * `value.end` no longer exists (CHANGE 1): the extent is `value.duration`,
%     t1 - t0, so an approximate anchor and an exact span stop contaminating
%     each other. 0..10 becomes start 0 + duration 10.
%   * `time_reference.is_approximate` is DEPRECATED (CHANGE 2) and this emitter
%     no longer writes it at all.
did2.unittest.helpers.verifyClock(testCase, ref.get('relative_time_reference.value.clock'), 'dev_local_time');   % by node [clock terms get nodes]
verifyEqual(testCase, ref.get('relative_time_reference.value.start.seconds'), 0);
val = ref.get('relative_time_reference.value');
if did2.convert.timeModel()
    % the time model: a reading is its start and end ([time fields are value
    % start and end], Jess Haley, 2026-12-01), in seconds; it stores no
    % duration and no source unit, and the view reads its end as written
    verifyEqual(testCase, val.end.seconds, 10);
else
    verifyFalse(testCase, isfield(val, 'end'));
    verifyEqual(testCase, val.duration.seconds, 10);
    verifyEqual(testCase, val.duration.source_unit.name, 'second');   % #88: a registry term
end
% dev_local_time is the precise tier (within 0.1 ms). It states NO tolerance, so
% no clock_tolerance is written -- absence, not a fabricated zero.
tr = did2.document.blockOf(ref, 'time_reference');
verifyFalse(testCase, isfield(tr, 'clock_tolerance'));
verifyEqual(testCase, ref.get('base.session_id'), 'sess_09');
end

function testReaderIngestedSourceSurvivesTheLift(testCase)
% ADDITIVE, NOT A RETIREMENT. The class's other half -- the attached recording
% archives -- has no target until #30, so retiring the document would drop the
% only copy of an ingested session's data.
out = runJ(withEpochEdge(readerIngestedV1({'dev_local_time'}, [0; 10]), 'epoch_doc_1'));
src = docsOfClass(out, 'daqreader_epochdata_ingested');
verifyEqual(testCase, numel(src), 1);
verifyEqual(testCase, src{1}.get('base.id'), 'ing_1');
verifyEqual(testCase, src{1}.get('epochid.epochid'), 't00001');
verifyEqual(testCase, numel(src{1}.get('files.file_list')), 2);
% [retired classes leave V2] (1): kept as the v1 document it is, not written as
% the retire class `daqreader_epochdata_ingested` (until 2026-11-19 it was
% stamped did_v2 with that class's superclass list)
verifyKeptAsV1(testCase, src{1}, readerIngestedV1({'dev_local_time'}, [0; 10]));
end

function testReaderIngestedLiftsEveryClockInTheCellArray(testCase)
% epochclock is a CELL ARRAY -- one (clock, interval) pair per entry, several per
% epoch (+ndi/+daq/reader.m:83-90 loops over it). A single `clock` field would be
% lossy in exactly the way a flattened polynomial would have been. t0_t1's column
% k belongs to epochclock{k} (t0_t1cell2array), so the PAIRING is asserted here,
% not just the count.
t0t1 = [0 100; 10 110];      % column 1 = [0 10], column 2 = [100 110]
out = runJ(withEpochEdge( ...
    readerIngestedV1({'dev_local_time', 'exp_global_time'}, t0t1), 'epoch_doc_1'));
verifyEqual(testCase, numel(out.migrated), 3);

refs = docsOfClass(out, 'relative_time_reference');
verifyEqual(testCase, numel(refs), 2);
byClock = containers.Map();
for k = 1:numel(refs)
    v = refs{k}.get('relative_time_reference.value');
    % INVERTED for #65 increment 2: the clock is an ontology_term cell, and the
    % pair is (anchor, EXTENT) rather than (start, end). The pairing this test
    % exists to protect -- t0_t1's column k belongs to epochclock{k} -- is
    % unchanged and is still what a wrong answer here would reveal.
    % keyed by the clock's v1 handle, read by node first ([clock terms get
    % nodes]): the stored name becomes the term label
    byClock(did2.build.vocabularyHandle('clock', v.clock)) = [v.start.seconds, v.duration.seconds];
    did2.unittest.helpers.verifyClock(testCase, v.clock, did2.build.vocabularyHandle('clock', v.clock));
end
verifyEqual(testCase, byClock('dev_local_time'), [0 10]);
verifyEqual(testCase, byClock('exp_global_time'), [100 10]);
end

function testReaderIngestedAcceptsTheDegenerateVectorT0T1(testCase)
% NDI's own reader defends against this shape (reader.m:93, "this fixes a
% to-json, from-json, to-json conversion problem"): with one clock the 2x1
% column comes back as a bare 2-element vector.
out = runJ(withEpochEdge(readerIngestedV1({'dev_local_time'}, [0 10]), 'epoch_doc_1'));
refs = docsOfClass(out, 'relative_time_reference');
verifyEqual(testCase, numel(refs), 1);
val = refs{1}.get('relative_time_reference.value');
verifyEqual(testCase, val.start.seconds, 0);
% INVERTED for #65 increment 2: the extent is `duration` (t1 - t0), not `end`.
verifyEqual(testCase, val.duration.seconds, 10);
end

function testNoTimeClockEmitsNoReference(testCase)
% NO TIMES => NO REFERENCE. `no_time` is reachable, not theoretical:
% +ndi/+daq/+reader/image.m:204-207 falls back to it for a clockless epoch and
% migrators_i/image_stack.m:182 did the same (+migrators_i was deleted
% 2026-10-21, 5879994).
out = runJ(withEpochEdge(readerIngestedV1({'no_time'}, [0; 0]), 'epoch_doc_1'));
verifyEqual(testCase, numel(out.migrated), 1);
verifyEmpty(testCase, docsOfClass(out, 'relative_time_reference'));
verifyEqual(testCase, out.summary.unconverted_count, 1);
end

function testNaNIntervalEmitsNoReference(testCase)
% Also reachable: the abstract ndi.daq.reader.mfdaq/t0_t1 docstring says "The
% abstract class always returns {[NaN NaN]}". A NaN reference is a hollow
% document -- the exact thing silentLoss and isFragment exist to catch.
out = runJ(withEpochEdge( ...
    readerIngestedV1({'dev_local_time'}, [NaN; NaN]), 'epoch_doc_1'));
verifyEqual(testCase, numel(out.migrated), 1);
verifyEmpty(testCase, docsOfClass(out, 'relative_time_reference'));
end

function testMixedClocksDropOnlyTheUninterpretableOne(testCase)
% A per-entry guard, not a per-document one: one usable clock beside `no_time`
% must still produce its reference.
t0t1 = [0 0; 10 0];
out = runJ(withEpochEdge( ...
    readerIngestedV1({'dev_local_time', 'no_time'}, t0t1), 'epoch_doc_1'));
refs = docsOfClass(out, 'relative_time_reference');
verifyEqual(testCase, numel(refs), 1);
did2.unittest.helpers.verifyClock(testCase, refs{1}.get('relative_time_reference.value.clock'), 'dev_local_time');   % by node [clock terms get nodes]
end

function testApproxClockDeEncodesToAClockToleranceNotABoolean(testCase)
% INVERTED for #65 increment 2, and the inversion is the whole point of CHANGE 4.
% This test used to assert that `approx_utc` set two BOOLEANS. That was the error
% the team caught: the prefix hides a NUMBER in a docstring
% (+ndi/+time/clocktype.m:21 "within 5 seconds"), and a boolean has no magnitude,
% so the five seconds were being thrown away. It de-encodes to DATA instead --
% the bare clock plus an explicit tolerance on the ROOT -- and the four-term
% vocabulary has no `approx_utc` member for the clock term to have carried.
t0t1 = [0; 10];
if did2.convert.timeModel()
    % the time model writes a date clock's reading as an ISO date-time from
    % v1's datenum, only where the datenum reads exactly (did2.convert.epochTime,
    % did2.convert.isoOfDatenum); a datenum of 0..10 (year 0) does not, so
    % the fixture states real datenums there (2024-03-10 12:00 to 2024-03-11)
    t0t1 = [739321.5; 739322];
end
out = runJ(withEpochEdge(readerIngestedV1({'approx_utc'}, t0t1), 'epoch_doc_1'));
refs = docsOfClass(out, 'relative_time_reference');
verifyEqual(testCase, numel(refs), 1);
did2.unittest.helpers.verifyClock(testCase, refs{1}.get('relative_time_reference.value.clock'), 'utc');   % by node [clock terms get nodes]
verifyEqual(testCase, refs{1}.get('time_reference.clock_tolerance.seconds'), 5);
% and the magnitude did NOT collapse back into a flag on either value cell
val = refs{1}.get('relative_time_reference.value');
verifyFalse(testCase, isfield(val, 'approximate'));
verifyFalse(testCase, logical(val.start.approximate));
end

function testReferenceOmitsRelationWhenItHasAMetric(testCase)
% `relation` is the qualitative Allen relation used when there is NO metric
% offset. Emitting both would assert the same fact twice, in two vocabularies.
out = runJ(withEpochEdge(readerIngestedV1({'dev_local_time'}, [0; 10]), 'epoch_doc_1'));
refs = docsOfClass(out, 'relative_time_reference');
val = refs{1}.get('relative_time_reference.value');
verifyFalse(testCase, isfield(val, 'relation'));
end

% ===================== daqreader_mfdaq_epochdata_ingested ==================

function testMfdaqIngestedIsHandedOnUnchanged(testCase)
% [retired classes leave V2] (Decided by Jess Haley, 2026-10-25), step (1):
% the migrator no longer renames the cache to the retired V2 class
% `daqreader_epochdata_ingested` (moving its parameters onto it); it returns
% the v1 document unchanged, and v1_to_v2 hands it on stamped did_v1
% (HAND_ON_CLASSES) to resolveEpochProbemap. This test asserted the rename
% until then.
body = mfdaqIngestedV1();
out = did2.convert.migrators_j.daqreader_mfdaq_epochdata_ingested(body);
verifyTrue(testCase, isstruct(out));
verifyTrue(testCase, isscalar(out));
verifyTrue(testCase, isequaln(out, body), 'the handed-on document is not the v1 source');
res = runJ(body);
verifyEqual(testCase, numel(res.migrated), 1);
verifyEqual(testCase, numel(res.passthrough), 1);
doc = res.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(doc), 'daqreader_mfdaq_epochdata_ingested');
verifyEqual(testCase, char(doc.get('document_class.schema_version')), 'did_v1');
verifyEqual(testCase, ...
    doc.get('daqreader_mfdaq_epochdata_ingested.parameters.sample_analog_segment'), 1000000);
verifyEqual(testCase, char(doc.get('epochid.epochid')), 't00001');
end

function testMfdaqIngestedWithAnEpochEdgeIsHandedOnUnchanged(testCase)
% The delegated epoch lift is gone with the rename: with an `epoch_id` edge
% (no v1 document has one) the cache is still handed on unchanged, and no
% reference is written here; resolveEpochProbemap writes the epoch's clocks
% from the archive's epochtable.
body = withEpochEdge(mfdaqIngestedV1(), 'epoch_doc_1');
out = runJ(body);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEmpty(testCase, docsOfClass(out, 'relative_time_reference'));
verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), 'did_v1');
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), ...
    'daqreader_mfdaq_epochdata_ingested');
end

function v1 = mfdaqIngestedV1()
v1 = struct();
v1.document_class = struct('class_name', 'daqreader_mfdaq_epochdata_ingested', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
        struct('class_name', 'daqreader_epochdata_ingested', 'class_version', '1.0.0') ]);
v1.depends_on = struct('name', {'daqreader_id'}, 'value', {'dr_1'});
v1.base = struct('id', 'mfdaq_1', 'session_id', 'sess_09', ...
    'name', 'ingested', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.epochid = struct('epochid', 't00001');
v1.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {{'dev_local_time'}}, 't0_t1', [0; 10]));
v1.daqreader_mfdaq_epochdata_ingested = struct('parameters', ...
    struct('sample_analog_segment', 1000000, 'sample_digital_segment', 1000000));
end

% ===================== daqreader_image_epochdata_ingested ==================

function testImageIngestedPassesThroughWithoutAnEpochDocument(testCase)
out = runJ(imageIngestedV1());
verifyEqual(testCase, numel(out.migrated), 1);
doc = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(doc), ...
    'daqreader_image_epochdata_ingested');
verifyEqual(testCase, doc.get('daqreader_image_epochdata_ingested.num_frames'), 3);
verifyEqual(testCase, doc.get('files.file_list'), {'frames.bin'});
end

function testImageIngestedLiftsTheInheritedEpochTable(testCase)
% The clock extents live on the INHERITED daqreader_epochdata_ingested block,
% which the writer builds and passes as a separate property block
% (+ndi/+daq/+reader/image.m:187-188, 216-219) -- not on the image header.
out = runJ(withEpochEdge(imageIngestedV1(), 'epoch_doc_7'));
verifyEqual(testCase, numel(out.migrated), 2);
refs = docsOfClass(out, 'relative_time_reference');
verifyEqual(testCase, numel(refs), 1);
verifyEqual(testCase, depVal(refs{1}, 'referent_id'), 'epoch_doc_7');
% INVERTED for #65 increment 2: `value.end` is gone, the extent is
% `value.duration` = t1 - t0. The fixture's epoch runs 0 .. 12.5 s, so the span
% is the same number here -- which is exactly why the assertion has to name the
% new field rather than the old value.
verifyEqual(testCase, refs{1}.get('relative_time_reference.value.duration.seconds'), 12.5);
end

function testImageIngestedEmitsNoSubjectlessObservation(testCase)
% THE GUARD THAT IS THE POINT OF THIS CLASS. The writer sets exactly one
% dependency, daqreader_id (+ndi/+daq/+reader/image.m:220) -- no subject_id, no
% element_id, and there is no other construction site. image_observation
% requires subject_id (inherited from subject_statement), and an empty required
% edge validates clean because +did2/+validate/references.m:90 skips it. That is
% the image_stack husk, 4,563 JH documents, guarded three days ago at 5e53f79;
% this asserts the same shape is not rebuilt one class over.
out = runJ(withEpochEdge(imageIngestedV1(), 'epoch_doc_7'));
names = classNames(out);
verifyFalse(testCase, any(strcmp(names, 'observation+intensity')));
verifyFalse(testCase, any(strcmp(names, 'sampled_body')));
end

function testImageIngestedKeepsTheMetadataThatHasNoHome(testCase)
% The 7-field acquisition-metadata struct (+ndi/+daq/+reader/image.m:373-380,
% `emptymetadata`) is declared by the V_eta source tombstone and by NEITHER
% image_observation NOR sampled_body. Retiring the source would drop it
% silently; the passthrough keeps it losslessly.
out = runJ(withEpochEdge(imageIngestedV1(), 'epoch_doc_7'));
src = docsOfClass(out, 'daqreader_image_epochdata_ingested');
verifyEqual(testCase, numel(src), 1);
md = src{1}.get('daqreader_image_epochdata_ingested.metadata');
verifyTrue(testCase, isfield(md, 'israster'));
verifyTrue(testCase, isfield(md, 'lines_per_frame'));
% [retired classes leave V2] (1): the source is the v1 document, not a V2
% `daqreader_image_epochdata_ingested` (a retire class)
verifyKeptAsV1(testCase, src{1}, imageIngestedV1());
end

function testTheEpochLiftWritesNoRetiredClassAsV2(testCase)
% [retired classes leave V2] (Decided by Jess Haley, 2026-10-25), step (1)'s
% remaining path: the `epoch_id` lift (reached only by these fixtures) wrote
% its source as the V2 retire class. Now, validated: nothing quarantines, the
% two sources are stamped did_v1 with v1's own class list, and only the lifted
% clock references are V2 documents.
assumeVEtaSchemas(testCase);
fixtures = {withEpochEdge(readerIngestedV1({'dev_local_time', 'exp_global_time'}, ...
    [0 100; 10 110]), 'epoch_doc_1'), withEpochEdge(imageIngestedV1(), 'epoch_doc_7')};
originals = {readerIngestedV1({'dev_local_time', 'exp_global_time'}, [0 100; 10 110]), ...
    imageIngestedV1()};
classes = {'daqreader_epochdata_ingested', 'daqreader_image_epochdata_ingested'};
for k = 1:numel(fixtures)
    out = runJValidated(fixtures{k});
    verifyEmpty(testCase, out.quarantine, [classes{k} ': the lift quarantined']);
    src = docsOfClass(out, classes{k});
    assertEqual(testCase, numel(src), 1, [classes{k} ': the source is not in the output']);
    verifyKeptAsV1(testCase, src{1}, originals{k});
    refs = docsOfClass(out, 'relative_time_reference');
    verifyNotEmpty(testCase, refs, [classes{k} ': no clock reference was lifted']);
    for r = 1:numel(refs)
        verifyEqual(testCase, char(refs{r}.get('document_class.schema_version')), 'did_v2');
    end
    verifyEqual(testCase, numel(out.migrated), numel(refs) + 1);
end
end

function verifyKeptAsV1(testCase, doc, v1)
%VERIFYKEPTASV1 DOC is the v1 source V1 handed on: stamped did_v1, its class
%   and superclass list as v1 wrote them.
verifyEqual(testCase, char(doc.get('document_class.schema_version')), 'did_v1');
dc = doc.get('document_class');
verifyEqual(testCase, char(dc.class_name), v1.document_class.class_name);
verifyEqual(testCase, {dc.superclasses.class_name}, ...
    {v1.document_class.superclasses.class_name}, ...
    'the kept source''s superclass list is not the one v1 wrote');
end

function testImageIngestedCarriesNoEdgeToASubjectOrElement(testCase)
% A DURABLE FACT about the did_v1 class, not a snapshot of unfinished work --
% this one never needs inverting, and it is the reason the signed fold
% (V_eta_ingested_payload_findings.md:275) cannot be built rather than merely
% being deferred.
%
% The writer sets exactly one dependency, `daqreader_id`
% (+ndi/+daq/+reader/image.m:220), and the template declares exactly that one.
% What was not recorded until 2026-08-12 is that a BATCH POST-PASS -- the usual
% rescue for a missing subject -- has nothing to walk either. Over the NDI
% template graph, all 91 origin/main templates parsed:
%
%   forward closure from this class:  {daqreader_image_epochdata_ingested,
%                                      daqreader};  neither declares subject_id
%                                      or element_id
%   pointing AT daqreader:            the three ingested classes + daqsystem,
%                                      whose own edges are filenavigator_id /
%                                      daqreader_id / daqmetadatareader_id
%   declaring a subject_id edge:      10 of 91 (element, image, imageCollection,
%                                      imageStack, measurement, openminds_subject,
%                                      subjectmeasurement, treatment,
%                                      treatment_drug, virus_injection)
%   of those 10, declaring daqreader_id or daqsystem_id: NONE
%
% The device-to-subject join is not in the database at all: +ndi/+daq/system.m:
% 229-234 matches `strcmpi(myprobemap.devicename, obj.name)` against the
% EPOCHPROBEMAP FILES and takes `subject_id` from `epc(ec).subjectstring`, one
% daqsystem to MANY probes. If this test ever goes red, a source shape gained an
% edge and the migrator header's blocker 1 is the thing to re-read first.
out = runJ(imageIngestedV1());
% ASSERT, not verify: everything below reads out.migrated{1}, and a verify on
% the count would let an empty result set pass the rest vacuously.
assertEqual(testCase, numel(out.migrated), 1, ...
    'the passthrough emitted no document; every assertion below would be vacuous');
doc = out.migrated{1};
deps = did2.unittest.helpers.dropSessionEdge(doc.get('depends_on'));   % base's own edge is not the migrator's
assertEqual(testCase, numel(deps), 1, ...
    'daqreader_image_epochdata_ingested acquired a second edge; see the migrator header');
verifyEqual(testCase, char(deps(1).name), 'daqreader_id');
verifyEqual(testCase, depVal(doc, 'daqreader_id'), 'dr_img');
% stated separately from the count so a failure says WHICH edge appeared
verifyEmpty(testCase, depVal(doc, 'subject_id'));
verifyEmpty(testCase, depVal(doc, 'element_id'));
end

function testImageIngestedPassthroughKeepsEveryHeaderFieldWithNoDestination(testCase)
% THE PASSTHROUGH'S ACTUAL CONTRACT, asserted across the WHOLE header rather
% than the two fields that happened to be spot-checked.
%
% Revision 2 of the signed plan (V_eta_ingested_payload_findings.md:307-317)
% re-specifies the fold through the data_body AXIS ENTRY -- dimension_order to
% the order of the axes[] entries, dimension_size to each axis's n, data_type to
% `datum_type` ON THE STATEMENT, frametimes to the time axis's `values`.
%
% THIS COMMENT USED TO SAY THOSE DESTINATIONS DID NOT EXIST -- "`datum_type` has
% 0 declarations; `axes` [...] NOT by subject_statement; [...] NO axes shape
% declares a per-sample `values` slot". Measured over 245 json files on
% 2026-08-12; ALL THREE ARE FALSE AS OF THE SIGNED data_body BUILD, and the
% wording is corrected rather than dropped because it read as schema work
% outstanding when the schema work had landed. See the migrator header's 4' for
% the re-derivation (247 files / 241 classes / 1021 field paths), and
% testImageIngestedFoldDestinationsExistSoOnlyTheSubjectBlocks below, which
% MACHINE-CHECKS it so it cannot go stale silently a second time.
%
% What the fold still lacks is a SUBJECT, not a slot. Until that is answered,
% every one of these seven fields survives only because the document is carried
% whole -- which is what this asserts.
out = runJ(imageIngestedV1());
assertEqual(testCase, numel(out.migrated), 1, ...
    'the passthrough emitted no document; every assertion below would be vacuous');
doc = out.migrated{1};
blk = doc.get('daqreader_image_epochdata_ingested');
headerFields = {'dimension_order', 'dimension_size', 'data_type', 'num_frames', ...
                'frametimes', 'clocktype', 'metadata'};
% the loop's iterable is a literal, and its length is pinned so it cannot shrink
% to nothing and still pass
assertEqual(testCase, numel(headerFields), 7);
for k = 1:numel(headerFields)
    verifyTrue(testCase, isfield(blk, headerFields{k}), ...
        ['the passthrough dropped header field ' headerFields{k}]);
end
% and the values, not merely the keys -- a field present but blanked is the
% silent-loss shape this repository keeps paying for
verifyEqual(testCase, blk.dimension_order, 'YXCZT');
verifyEqual(testCase, blk.dimension_size, [64 64 1 1 3]);
verifyEqual(testCase, blk.data_type, 'uint16');
verifyEqual(testCase, blk.frametimes, [0 0.5 1.0]);
verifyEqual(testCase, blk.clocktype, 'dev_local_time');
% the INHERITED parent block, which is where the clock extents live, and the file
verifyEqual(testCase, ...
    doc.get('daqreader_epochdata_ingested.epochtable.t0_t1'), [0; 12.5]);
verifyEqual(testCase, doc.get('files.file_list'), {'frames.bin'});
end

function testImageIngestedFoldDestinationsExistSoOnlyTheSubjectBlocks(testCase)
% WHY THE SIGNED FOLD IS STILL UNBUILT, ASSERTED AGAINST THE SCHEMA RATHER THAN
% RESTATED IN PROSE. Four of this class's recorded blockers have now been
% checked twice by hand and gone stale twice in the SAME direction -- claiming
% less built than exists -- so the ones that can be machine-read are read.
%
% Two halves, and the test's whole point is that they now disagree:
%
%   the DESTINATIONS exist   -- revision 2 of the signed plan
%       (V_eta_ingested_payload_findings.md:307-317) routes the raster header
%       through the data_body axis entry, and every slot it names is in the
%       built tree since TEAM-SIGN-OFF [data_body] 2026-08-14.
%   the SUBJECT does not     -- image_observation requires `subject_id`, and
%       the did_v1 document carries exactly one edge, `daqreader_id`
%       (+ndi/+daq/+reader/image.m:220), with no id path to a subject anywhere
%       in the 91 templates.
%
% So a red line HERE means the schema moved and the migrator header's 4' needs
% re-deriving; a red line in
% testImageIngestedCarriesNoEdgeToASubjectOrElement means the SOURCE moved and
% blocker 1 -- the team question -- may have an answer. Those are different
% events and this file must not report them as one.
%
% PORTED TO did-schema #88 (2026-10-21). #88 retired `image_observation` and the
% V_eta `image` value (#73 item 51); a statement is a direction class
% (`observation`) and the subject edge is `entity_id`, required on `statement`.
% The data_body tier was restated too: the axis entry is `data.keys[]`
% (`axes[]` before), the element type is `value.data_type` (`datum_type` on the
% statement before), irregular numeric positions are `keys[].quantity`
% (`values` until 2026-10-19), and a body's link to what it holds is the
% OPTIONAL `data_body.owner_id` (the REQUIRED `statement` edge before). So on
% #88 the body no longer hangs off a required edge at all -- and the subject
% STILL blocks the observation, which is the half of this test that matters.
assumeVEtaSchemas(testCase);
cache = did2.schema.cache.shared();
% The classes this test reads are in several of did-schema's family folders
% (statement, observation and value at the top, sampled_body in data_body/).
% CI assembles the whole did_v2 set into one flat directory
% (tools/assemble_schema_set.py; there are no tiers); a local path may hold
% less. Probe what THIS test needs.
try
    cache.getClass('observation');
    cache.getClass('value');
    cache.getClass('sampled_body');
catch err
    assumeFail(testCase, ...
        ['DID_SCHEMA_PATH resolves the stable tier but not the DRAFT ' ...
         'classes this test reads (' err.message '). Point it at an ' ...
         'assembled stable+draft V_eta set.']);
end

% -- the subject is REQUIRED on the unemitted observation ------------------
% stated as a set membership rather than a count: the assertion is about the
% subject edge specifically, and a count would pass on the wrong edge.
obsRequired = cache.requiredDependencies('observation');
verifyTrue(testCase, any(strcmp(obsRequired, 'entity_id')), ...
    ['observation no longer requires entity_id; blocker 1 in ' ...
     '+migrators_j/daqreader_image_epochdata_ingested.m is the thing to re-read']);
% the body names its owner through an edge the schema DECLARES (optional on #88)
verifyTrue(testCase, ismember('owner_id', declaredDependencies(cache, 'sampled_body')), ...
    'sampled_body declares no `owner_id`; the body has no way to name its statement');

% -- and the destinations the header would land in DO exist ---------------
valueFields = fieldNamesOf(cache, 'value');
verifyTrue(testCase, ismember('data_type', valueFields), ...
    'value.data_type is where revision 2 puts `data_type`');
verifyTrue(testCase, ismember('dimensions', valueFields) && ismember('covariates', valueFields), ...
    ['value.dimensions + value.covariates (inherited from data; `keys` until ' ...
     'data_body AMENDMENT 6) are the value half of the axis entry']);

% the IRREGULAR case specifically -- `frametimes` is one time per frame
% (+ndi/+daq/+reader/image.m:180, :196-202), so origin/spacing cannot hold it
% and a stored-positions slot is the only landing place: a covariate's
% `numeric` along the frame dimension, with `source_numeric` beside it
% (`quantity` {value, source_value} before the numeric shape, did-schema
% did_v2_numeric_shape_plan.md [one shape for measured numbers]).
dimsDef = namedField(cache, 'sampled_body', 'dimensions');
covsDef = namedField(cache, 'sampled_body', 'covariates');
assertNotEmpty(testCase, dimsDef, ...
    'sampled_body declares no `dimensions`; every assertion below would be vacuous');
assertNotEmpty(testCase, covsDef, ...
    'sampled_body declares no `covariates`; every assertion below would be vacuous');
covSub = subFieldNames(covsDef);
verifyTrue(testCase, ismember('numeric', covSub) && ismember('source_numeric', covSub), ...
    'sampled_body.covariates[].numeric (with source_numeric) is the only home for irregular frametimes');
verifyTrue(testCase, ismember('origin', covSub) && ismember('spacing', covSub), ...
    'origin + spacing (their presence says regular) distinguish generated coordinates from stored ones');
verifyTrue(testCase, ismember('n', subFieldNames(dimsDef)), ...
    'each dimension''s `n` is where dimension_size lands');
end

function names = declaredDependencies(cache, className)
%DECLAREDDEPENDENCIES Every depends_on name declared anywhere in CLASSNAME's
%   chain, required or not. jsondecode gives a CELL when the entries' keys
%   differ, so both shapes are walked.
names = {};
chain = cache.classChain(className);
for k = 1:numel(chain)
    c = cache.getClass(chain{k});
    if ~isstruct(c) || ~isfield(c, 'depends_on'); continue; end
    deps = c.depends_on;
    if isstruct(deps); deps = num2cell(deps); end
    if ~iscell(deps); continue; end
    for d = 1:numel(deps)
        if isstruct(deps{d}) && isfield(deps{d}, 'name')
            names{end+1} = char(deps{d}.name); %#ok<AGROW>
        end
    end
end
end

% ===================== under the real V_eta validator ======================

function testMetadataFoldValidatesUnderVEta(testCase)
% THE INSTRUMENT for the inversions above. The metadata fold declines because
% #88 has no `acquisition_metadata_file`. If the class comes back, this goes
% red and the fold in +migrators_j/daqmetadatareader_epochdata_ingested.m is
% to be re-armed rather than left declining.
assumeVEtaSchemas(testCase);
cache = did2.schema.cache.shared();
gone = false;
try
    cache.getClass('acquisition_metadata_file');
catch
    gone = true;
end
verifyTrue(testCase, gone, ...
    'acquisition_metadata_file is back in the schema -- re-arm the metadata fold');
end


function testMetadataPassthroughValidatesUnderVEta(testCase)
% Under validation the metadata document must not quarantine -- deleting its
% tombstone ahead of the carry once put 2,484 corpus-B documents in quarantine.
%
% UPDATED 2026-10-30. The protection no longer comes from a V_eta tombstone:
% the migrator carries every v1 metadata document whole as v1 (carry-046,
% stamped did_v1), and v1_to_v2 never validates a carried document against
% V_eta (`if options.Validate && ~carried`); it only counts one whose class has
% no V_eta schema (passthrough_unvalidated_no_schema). [one folder, final
% classes only] (Jess Haley, 2026-10-29) deletes the tombstone, so this test
% asserts the property that survives that deletion: no quarantine, the document
% kept, stamped did_v1, under validation, whether or not the file exists.
assumeVEtaSchemas(testCase);
out = runJValidated(metadataIngestedV1());
verifyEqual(testCase, out.summary.quarantine_count, 0, reasonsOf(out));
assertEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), 'did_v1');
end

function testReferenceLiftValidatesUnderVEta(testCase)
assumeVEtaSchemas(testCase);
out = runJValidated(withEpochEdge( ...
    readerIngestedV1({'dev_local_time'}, [0; 10]), 'epoch_doc_1'));
verifyEqual(testCase, out.summary.quarantine_count, 0, reasonsOf(out));
verifyEqual(testCase, numel(docsOfClass(out, 'relative_time_reference')), 1);
end

function testTheFoldLeavesNoEmptyRequiredEdgeAndNoFragment(testCase)
% UPDATED for #88: on the passthrough (the only disposition now) nothing is
% emitted with an empty required edge, a vacuous field, a fragment, or a
% declared-absent file.
assumeVEtaSchemas(testCase);
out = runJValidated(metadataIngestedV1());
verifyEqual(testCase, out.summary.quarantine_count, 0, reasonsOf(out));
verifyEqual(testCase, out.silent_loss.empty_dependency_count, 0);
verifyEqual(testCase, out.silent_loss.vacuous_field_count, 0);
verifyEqual(testCase, out.summary.fragment_count, 0);
verifyEqual(testCase, out.file_list_audit.declared_absent_count, 0);
end

function msg = reasonsOf(out)
%REASONSOF The quarantine reasons, as a NON-EMPTY diagnostic.
%   A test that says only "expected 0, got 3" sends the reader back to a corpus
%   run to find out why; the reason text is already in hand here.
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
