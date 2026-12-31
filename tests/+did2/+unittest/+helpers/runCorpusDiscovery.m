function [corpusDir, result] = runCorpusDiscovery(testCase, corpusName, corpusURL, innerDir, options)
%RUNCORPUSDISCOVERY Shared driver for v1 corpus discovery-mode tests.
%
%   CORPUSDIR = did2.unittest.helpers.runCorpusDiscovery(TESTCASE, CORPUSNAME,
%       CORPUSURL, INNERDIR) is the body of each per-corpus discovery
%   test. It handles the schema-path probe + override, downloads and
%   caches the corpus zip, runs every contained v1 document through
%   did2.convert.v1_to_v2 with Validate=true, writes the per-run
%   summary JSON under corpus-reports/<CORPUSNAME>-summary.json, and
%   prints a stdout summary that the CI log captures.
%
%   The test that calls this function is responsible for any
%   pre-call gating (e.g., env-var guards), and for the schema-path
%   teardown via did2.unittest.helpers.restoreSchemaPath.
%
%   Returns the corpus directory it walked, so callers can layer
%   extra assertions on top if they want.
%
%   This is **discovery mode**: nothing is asserted about the
%   migrated_count / quarantine_count split; the report is the
%   deliverable.
%
%   STATUS of the 2026-08-11 epoch-string retention edit: THE SAME, and said
%   again rather than assumed. WRITTEN WITHOUT MATLAB and NOT EXECUTED --
%   `command -v matlab octave octave-cli` exits 1 in the container it was
%   written in. What IS proven is the static wiring
%   (tools/test_batch_pass_wiring.py::test_the_epoch_string_retention_instrument_is_wired_end_to_end,
%   run green here) and the counter's own unit tests in testEpochStrings.m,
%   which the quick gate runs. What is UNPROVEN is this file's
%   `printEpochStringRetention` body: NO gate available here executes
%   runCorpusDiscovery, so its first run is a real corpus run. That is why the
%   call to it is guarded below.
%
%   STATUS of the 2026-08-10 batch-post-pass wiring edit: WRITTEN WITHOUT
%   MATLAB. The container this was edited in has no MATLAB, so the new
%   `runBatchPass` guard, the `resolveSessionAnchors` call and `printBatchPasses`
%   have NOT been executed. test-migrators-quick.yml is the first thing that
%   will have an opinion; testFixtureCorpus exercises the same post-pass
%   sequence in ~2 minutes and should be read before any full corpus run.

arguments
    testCase
    corpusName (1,:) char
    corpusURL  (1,:) char
    innerDir   (1,:) char
    options.TargetVersion (1,:) char = 'did_v2'
    % V_eta (Brainstorm J) is the migration/validation target. Orphan-freeness
    % is a HARD GATE once a target migrates the whole corpus orphan-free. The
    % full V_eta run now does: every corpus (20211116, B, Dab, JH, Soph)
    % migrates with 0 orphans of >900k edges after the per-table maps (JH patch
    % subject) and the bath -> dose_manipulation retarget, so the sweep is
    % asserted again -- a migrator change that reintroduces an orphan fails the
    % corpus test instead of only logging it.
    options.AssertNoOrphans (1,1) logical = true
    % A local folder of v1 *.json to run instead of downloading CORPUSURL.
    % Used by testFailureFixtures for fixtures tools/extract_failure_fixtures.py
    % wrote; the corpus driver is otherwise unchanged.
    options.CorpusDir char = ''
    % A function handle [BODIES, INFO] = F(BODIES) that keeps a subset of the
    % documents read, applied before anything else sees them. Empty (the
    % default) keeps every document, so a corpus that does not pass one runs
    % exactly as before. testCorpusDab passes
    % did2.unittest.helpers.keepDabrowskaBodies (VH-Lab/DID-matlab#637; Decided
    % by Jess Haley, 2026-12-10, did-schema did_v2_go_forward_class_audit.md
    % [DID Dab test reads only Dabrowska]). INFO must carry documents_read,
    % documents_kept and documents_excluded; it is printed as a DENOMINATOR
    % line and persisted in the corpus report as `corpus_filter`.
    options.BodyFilter = []
end

% TIMESTAMPED PROGRESS (Soph shards 1 and 4 of run 49746838708 printed nothing
% for 5h18m after the probe-map census and ran out of time): every long step
% below prints a [progress <UTC> +<elapsed>] line when it starts and ends, so
% a job that is cancelled still shows where it was. Printing only.
did2.unittest.helpers.progressLine('-reset');
profiling = did2.unittest.helpers.corpusProfile('start', corpusName);
did2.unittest.helpers.progressLine('%s: start (profiler %s)', corpusName, onOff(profiling));
did2.unittest.helpers.installSchemaPath(testCase, sprintf('skipping %s corpus test', corpusName));

% WHERE THE DOCUMENTS COME FROM, in order: an explicit CorpusDir (the quick
% suite's extracted failure fixtures), a SAMPLED copy when the workflow asked
% for one (DID_CORPUS_SAMPLE_DIR; tools/sample_corpus.py), else the full zip.
if ~isempty(options.CorpusDir)
    corpusDir = options.CorpusDir;
else
    corpusDir = did2.unittest.helpers.sampledCorpus(innerDir);
    if isempty(corpusDir)
        cacheName = ['did2-corpus-' innerDir];
        corpusDir = did2.unittest.helpers.ensureCorpus(corpusURL, cacheName, innerDir);
    end
end

files = dir(fullfile(corpusDir, '*.json'));
files = files(~startsWith({files.name}, '._'));
verifyGreaterThan(testCase, numel(files), 0, ...
    sprintf('No JSON files found under %s', corpusDir));

bodies = cell(numel(files), 1);
for k = 1:numel(files)
    bodies{k} = fileread(fullfile(files(k).folder, files(k).name));
end

% THE CORPUS FILTER (VH-Lab/DID-matlab#637), when the caller passed one. The
% denominator is printed first and unconditionally: documents read, kept and
% excluded. Every count below this point (the summary `total`, the source
% census, the round trip) is over the KEPT documents only.
corpusFilter = [];
if ~isempty(options.BodyFilter)
    nRead = numel(bodies);
    [bodies, corpusFilter] = options.BodyFilter(bodies);
    fprintf(['  DENOMINATOR (%s corpus filter %s): documents read %d, kept %d, ' ...
             'excluded %d\n'], corpusName, corpusFilter.name, nRead, ...
        numel(bodies), nRead - numel(bodies));
    if isfield(corpusFilter, 'documents_in_no_session')
        fprintf('  %s documents in no session (excluded): %d\n', corpusName, ...
            corpusFilter.documents_in_no_session);
    end
    if isfield(corpusFilter, 'sessions_kept')
        fprintf('  %s sessions kept: %s\n', corpusName, ...
            strjoin(cellstr(corpusFilter.sessions_kept), ', '));
    end
    verifyEqual(testCase, corpusFilter.documents_read, nRead, ...
        'corpus filter reports a different documents_read than the driver read');
    verifyEqual(testCase, corpusFilter.documents_kept + corpusFilter.documents_excluded, ...
        nRead, 'corpus filter kept + excluded does not equal documents read');
    verifyGreaterThan(testCase, numel(bodies), 0, ...
        sprintf('corpus filter %s kept no document of %d read', corpusFilter.name, nRead));
end

% T19 COLLECTION (did-schema #88 port, 2026-10-21): v1_to_v2 disarms the
% TermRegistry check for a migration, so a term the registry does not hold
% would pass unseen. Collect them instead, and print them after the passes, so
% every unregistered variable / unit / value the migrators write is a listed
% row to register rather than a silence.
did2.build.unregisteredTerms('-reset');
prevCollect = did2.build.unregisteredTerms('-collect', true);
restoreCollect = onCleanup(@() did2.build.unregisteredTerms('-collect', prevCollect)); %#ok<NASGU>

% ONE MIGRATION REPORT FOR THE WHOLE RUN (VH-Lab/DID-matlab#600), as the run
% writers hold it (did2.convert.fromV1Database; NDI's ndi.migrate.local, "one
% report for the whole run, which every did2.convert call below adds to"):
% Decided by Jess Haley, 2026-11-01 (did-schema
% did_v2_go_forward_class_audit.md) [gap accepted when the report lists it],
% [migration record writer]. Without the 'begin', v1_to_v2 began a run of its
% own and the first post-pass that calls v1_to_v2 again began another,
% forgetting the main call's gaps, so a final document the report excuses
% (20211116's 21 neuron_extracellular waveforms, 'voltage.value.volts')
% failed validateDocument afterwards with did2:validation:quantityShape. The
% run is ended on exit, so its gaps are not read against a later corpus's
% documents in the same MATLAB session (deterministic ids).
did2.convert.migrationReport('begin');
endReport = onCleanup(@() did2.convert.migrationReport('end')); %#ok<NASGU>

% THE SESSION CONTEXT of a sharded run (tools/shard_corpus.py): the v1
% `session` documents the other shards hold, indexed for their references
% only, so a session_in_a_dataset is compared with its member session as in
% the full run instead of carried under carry-069 because the shard cut the
% two apart. Printed first, 0 included; none for a full or sampled run.
sessionContext = {};
sampleRoot = getenv('DID_CORPUS_SAMPLE_DIR');
if isempty(options.CorpusDir) && ~isempty(strtrim(sampleRoot))
    ctxDir = fullfile(sampleRoot, [innerDir '.session_context']);
    if isfolder(ctxDir)
        ctxFiles = dir(fullfile(ctxDir, '*.json'));
        sessionContext = cell(1, numel(ctxFiles));
        for k = 1:numel(ctxFiles)
            sessionContext{k} = fileread(fullfile(ctxFiles(k).folder, ctxFiles(k).name));
        end
        fprintf(['  %s session context: %d v1 session document(s) of other shards ' ...
                 '(references only; not migrated, not counted)\n'], corpusName, ...
            numel(sessionContext));
    end
end

did2.unittest.helpers.progressLine('%s: %d v1 document(s) read; did2.convert.v1_to_v2: start', corpusName, numel(bodies));
result = did2.convert.v1_to_v2(bodies, 'Validate', true, ...
    'TargetVersion', options.TargetVersion, 'SessionContext', sessionContext);
% the ids of the context's sessions (none in a full or sampled run), read
% here before any batch pass rebuilds `result`: the reference sweep below
% counts an edge to one as resolved in another shard, never as an orphan
contextSessionIds = result.session_context.session_ids;

% The probe-map census v1_to_v2 indexed (did2.convert.probemapSubjects), read
% before any later pass resets it: how many v1 elements the batch holds, how
% many a probe-map row names, and how many migrators_j.element carries under
% carry-170 for a row naming another subject or another type ([element whose
% probe maps name another subject is malformed], 2026-11-26; [probe map type
% mismatch is malformed], Jess Haley, 2026-11-30).
did2.unittest.helpers.progressLine('did2.convert.v1_to_v2: done (%d migrated, %d quarantined)', numel(result.migrated), numel(result.quarantine));
try
    pmc = did2.convert.probemapSubjects('census');
    fprintf(['  probe-map census: %d v1 element(s) indexed, %d named by a ' ...
             'probe-map row; %d whose rows name another subject, %d whose ' ...
             'rows name another type (carry-170)\n'], pmc.elements, ...
        pmc.elements_named, pmc.elements_other_subject, pmc.elements_other_type);
catch err
    fprintf('  probe-map census: not measured (%s)\n', err.message);
end

% Coarse, DID-only second pass: resolve the stimulus_baths the per-document
% converter deferred (needsSessionContext), using the migrated element docs
% already in this batch for subject_id + a session_relative anchor. This is
% the standalone/corpus counterpart to ndi.migrate.local's precise
% (epoch-bounded) resolution; without a live NDI session it is the honest
% best. A stimulus_bath whose element is not in the corpus stays quarantined.
%
% GUARDED 2026-08-11, and it is a repair rather than a precaution. This pass
% runs FIRST and moves documents from `quarantine` into `migrated`; until it
% acquired a report (`deferred_bath_resolution`) its per-bath failures were
% swallowed by a bare `catch` whose body was two comment lines, so "resolved
% every deferred bath" and "resolved none, every element missing" were the same
% reading of every corpus run -- run 31522068566 included. It runs BEFORE
% writeCorpusReport, so a throw here costs the corpus its entire census, which
% is why every sibling below is guarded; it is in the FATAL pass list after the
% report write, so a throw still turns the run red.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.resolveDeferredBaths', 'deferred_bath_resolution', ...
    @(r) did2.convert.resolveDeferredBaths(r, ...
        'Validate', true, 'TargetVersion', options.TargetVersion));

% Finalize the dataset entity layer (V_eta): dedup the `dataset` entities that
% the dataset-level containers each mint on the shared dataset id (richest wins,
% so the metadata_editor dataset beats the bare stubs), and drop best-effort
% session-membership edges whose linked member session is not in this batch.
%
% THIS LINE USED TO READ "the DID-only counterpart to ndi.migrate's
% dataset-aware second pass", and there was no such pass: ndi.migrate.local
% never called this, and named it once, in a comment about where epochMint
% lives (local.m). So the sentence asserted a production behaviour from the
% existence of the DID one, and for as long as it stood the corpus gate was
% green on a dedup + prune the real migration path did not perform. STATUS:
% ndi.migrate.local now calls this same function as V_eta second-pass step
% (4b) -- WIRED 2026-08-10, NOT EXECUTED (no MATLAB available). Not a
% counterpart: the SAME code, which is what keeps the two pipelines one.
% The batch passes run on the v2 set by EITHER name ([schema set renamed
% did_v2], Jess Haley, 2026-10-25; did2.convert.isV2Set). This was
% strcmp(..., 'V_eta'), so when #352 made 'did_v2' the default, every pass
% but resolveDeferredBaths stopped running and the report said NOT WIRED
% (Test code run 41339468679: no epoch_probemap_fold, and the whole-batch
% report counted nothing changed by a batch pass).
if did2.convert.isV2Set(options.TargetVersion)
    % Region parts: pass 1 (treatment, treatment_drug, virus_injection) and the
    % bath pass above write a body site's region part with ids computed from
    % (subject, region, side), so two documents naming one region of one subject
    % write two copies; this merges them to the earliest source's and leaves a
    % side another document gives where it is, counted ([duplicate parts merged
    % in DID], [region part ids computed], Jess Haley, 2026-11-17 / 2026-11-19;
    % [side said about its region], 2026-11-25; did-schema
    % did_v2_go_forward_class_audit.md). After
    % resolveDeferredBaths, which writes bath parts. GUARDED like its siblings.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.resolveRegionParts', 'region_part_resolution', ...
        @(r) did2.convert.resolveRegionParts(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion));

    % TEAM DECISION 2026-08-11 ("Do B"): assemble the openMINDS dataset
    % CITATION graph into the entity tier -- the same six classes
    % metadata_editor emits, read from the independent openMINDS store. It is
    % ADDITIVE: the graph holds only a DOI for a related publication while the
    % editor blob carries title/DOI/PMID/PMCID, 0 of 6 corpora carry both, and
    % neither store dominates, so the editor path is not replaced or weakened.
    %
    % ORDER: before resolveDatasetEntities (after the region parts, which
    % touch no dataset entity), and that is
    % load-bearing rather than cosmetic. The dedup below keeps the RICHEST
    % `dataset` entity per id; the one minted here is keyed on the same dataset
    % id as the `dataset_remote` / `session_in_a_dataset` / `dataset_session_info`
    % stubs and carries the real names, so it wins that ranking -- but only if
    % it is in the batch when the ranking runs.
    %
    % READ ITS ZEROS WITH `openminds_documents_seen` BESIDE THEM. Every counter
    % at 0 with 0 openminds documents means "this corpus holds no openMINDS
    % graph", which was true of 5 of 6 corpora at the last measurement (run
    % 31441923369: 8 openminds documents, all in JH). Zeros beside a NON-ZERO
    % `components_withheld` mean the orphan guard refused the work, which is a
    % finding; the reason strings say which component and why.
    %
    % GUARDED for the same reason as the passes below: writeCorpusReport is
    % ~230 lines on and an uncaught error here costs the corpus its entire
    % census for a run that already spent an hour. A failure leaves every
    % document in its pass-1 form, which is the state the corpus is green in.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.resolveOpenmindsCitations', 'openminds_citations', ...
        @(r) did2.convert.resolveOpenmindsCitations(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion));

    % GUARDED 2026-08-11, for the same reason as its siblings and one of its
    % own: THIS PASS DELETES DOCUMENTS. Both of its `keep(k) = false` sites --
    % the poorer of duplicate `dataset` entities, and every
    % `migrated_session_membership` edge whose child is absent from the batch
    % -- fed `result.migrated = docs(keep)` while nothing counted either. Its
    % report (`dataset_entity_resolution`) keeps the two reasons apart, because
    % a dedup loses nothing and a discarded membership edge loses a statement.
    % In the FATAL pass list after the report write: the guard is here to save
    % the artifact, not to excuse a throw.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.resolveDatasetEntities', 'dataset_entity_resolution', ...
        @(r) did2.convert.resolveDatasetEntities(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion, ...
            'ContextIds', contextSessionIds));

    % Mint the `epoch` entities did_v1 never had, one per distinct
    % (base.session_id, epoch-id string) -- the PAIR, because an
    % `epochid.epochid` string is reused across sessions (142 of B's 149
    % distinct ids, sourceCensus run 31415147934), so keying on the string
    % alone would FUSE epochs from different sessions. A find-or-create over
    % the whole corpus, which no single-document migrator can do; its report
    % rides on `result.epoch_mint` and is persisted by writeCorpusReport.
    %
    % GUARDED (2026-08-10). Not because a failure is tolerable, but because of
    % WHERE it would land: writeCorpusReport is ~30 lines below, so an uncaught
    % error here costs the corpus its ENTIRE census -- by_class survivors,
    % silent-loss table, source census, the lot -- for a run that already spent
    % an hour. did2.unittest.helpers.runBatchPass records the failure on
    % `result.epoch_mint.pass_failed`, prints it to stderr with the stack, and
    % leaves every document in its pass-1 form. See that file for the rule.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.epochMint', 'epoch_mint', ...
        @(r) did2.convert.epochMint(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion));

    % #66 INCREMENT 1: decompose each ingested epoch's serialized `epochprobemap`
    % into one epoch-scoped `<modality>_observation` per probe row, retiring #30's
    % coarse session-scoped observation for that same probe.
    %
    % ORDER: AFTER epochMint (it anchors to the `epoch` DOCUMENTS epochMint
    % appends -- a REAL dependence, not conventional; run before them it would
    % refuse every row `refused_no_epoch`). It
    % commutes with the passes below it: it reads only `epochfiles_ingested`,
    % `epoch` and `subject` documents and writes only observations + one anchor
    % per epoch; none of them reads or writes those.
    %
    % READ ITS ZEROS WITH `epochfiles_ingested_seen` BESIDE THEM. Only PRED, Dab
    % and Soph carry ingested epochs at all, so `epochfiles_ingested_seen 0` is a
    % statement about the SAMPLE, not the pass. `probe_rows_total` is the fan-out
    % denominator; `observations_emitted` the fan-out.
    %
    % GUARDED like its siblings: writeCorpusReport is below and an uncaught throw
    % here costs the run its whole census. A failure leaves every document in its
    % pre-fold form, which is the state the corpus is green in today.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.resolveEpochProbemap', 'epoch_probemap_fold', ...
        @(r) did2.convert.resolveEpochProbemap(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion));

    % #61, the RESOLVER half of the signed stimulus-response fold: inline the
    % five run knobs from `stimulus_response_scalar_parameters_basic` onto the
    % `harmonic_component_calculation` leaf's `subject_interaction.
    % method_parameters` and drop the `method_parameters_id` edge (the schema's
    % own rule: the inline field OR the edge, NEVER BOTH). A pass-1 migrator
    % cannot do it -- the six values live on a DIFFERENT document and a
    % single-document migrator cannot follow the edge -- which is why the plan's
    % BUILD section reads "one migrator plus one resolver pass".
    %
    % ORDER: last, and it commutes with all three passes above. It reads only
    % `harmonic_component_calculation` and `stimulus_response_scalar_parameters_basic`
    % documents; epochMint appends `epoch` documents and fills the
    % `method_parameters` CLASS's epoch edge (a different thing from the inline
    % `method_parameters` FIELD this pass writes), and resolveDatasetEntities drops
    % only duplicate `dataset` entities and unresolvable membership relations.
    % Running last makes its `documents_inspected` denominator equal the final
    % migrated count, same as the pass above.
    %
    % IT DELETES THE UNREFERENCED SOURCES, PER DOCUMENT (team, 2026-08-21). The
    % verify-before-delete is armed conditionally: a
    % `stimulus_response_scalar_parameters_basic` document is deleted only where
    % THIS run's own edge-walk proves it unreferenced, and kept where anything
    % still points at it -- so `parameters_documents_deleted` is what actually
    % went and `parameters_documents_unreferenced_after` is what was eligible.
    %
    % GUARDED for the same reason as the two above, and expect its counters to
    % read `leaves_seen: 0` beside a NON-ZERO `suppressed_responses_seen` until
    % #60 stamps the `epoch_id` edge -- that pair is the difference between
    % "nothing to do" and "blocked upstream", and the report prints both.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.resolveResponseParameters', 'response_parameters_fold', ...
        @(r) did2.convert.resolveResponseParameters(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion));

    % TEAM DECISION 2026-08-11: `generic_file` folds to an `opaque_body` + a
    % statement whose `variable` comes from the SIBLING ontologyLabel. Batch,
    % not per-document, for the reason the pass's header gives: the `variable`
    % is in another document, so nothing single-doc can reach it.
    %
    % ORDER: last, and it commutes with all five above. It reads only
    % `generic_file` and `ontology_label` documents and writes only a
    % `term_observation` (on the source's own id) plus a new `opaque_body`;
    % none of the five reads or writes either class.
    %
    % ITS STORE-RECORD HALF (Jess 2026-10-14, lightsheet point 3) also reads
    % `file_reference` documents and the observations that carry a transient
    % `source_file_id` (only +migrators_j/lightsheet_zarr_pyramid makes them),
    % strips that carry, and REPLACES each named `file_reference` with an
    % unheld `opaque_body` of the same id. No pass above reads or writes a
    % `file_reference` or a lightsheet observation, so the order still commutes.
    %
    % READ ITS ZEROS WITH `generic_files_seen` BESIDE THEM. All six corpora
    % held ZERO `generic_file` documents at run 31327383671, so all-zero is the
    % EXPECTED reading here and says nothing about whether the fold works --
    % this class is written by the Babu converter for datasets that are not in
    % the gate. A non-zero `generic_files_seen` with `files_folded` at 0 is the
    % interesting line; `refused_*` then says which reason.
    %
    % GUARDED like its four siblings: writeCorpusReport is ~30 lines below and
    % an uncaught throw here costs the run its whole census.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.foldGenericFiles', 'generic_file_fold', ...
        @(r) did2.convert.foldGenericFiles(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion));

    % An image's v1 `ontologyLabel` is consumed where its image migrated with
    % the label as its variable (Decided by Jess Haley, 2026-12-11 [an image's
    % label is its variable]; 2026-12-12 [labelled masks migrate; maps wait for
    % the dataset map]: "the label batch pass, wired at the three call sites
    % testBatchPassWiring checks"). After foldGenericFiles, which reads the
    % labels of generic files; it touches no other label. GUARDED like its
    % siblings.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.consumeImageLabels', 'image_label_consumption', ...
        @(r) did2.convert.consumeImageLabels(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion));

    % DORMANT BY TEAM DECISION 2026-08-12. It is still WIRED and still RUNS --
    % as a CENSUS. It emits nothing.
    %
    % The team chose the ARRAY model (ONE statement per source document holding
    % an ARRAY of booleans against a TIME AXIS) and chose to WAIT for `axes[]`
    % (DID-schema OPEN_WORK #45 -> #32) rather than ship the 1->N
    % one-statement-per-interval decomposition as an interim step. The
    % decomposition code is preserved behind `options.Decompose`, default
    % FALSE; nothing here passes it.
    %
    % WHY IT IS STILL IN THE CHAIN. `sources_seen` and `intervals_seen` are the
    % only measurement anyone has of how much `valid_interval` data is waiting
    % on `axes[]`. Unwiring the pass would replace that number with a silence,
    % and a silence reads as a zero -- which is the whole reason this file
    % prints denominators at all.
    %
    % ORDER: LAST, unchanged. Its dependence on epochMint is REAL for the
    % ARMED path (it anchors to the `epoch` DOCUMENTS epochMint appends), and
    % keeping it last means re-arming it later needs no reordering. Nothing
    % else reads or writes `valid_interval`, `logical_observation` or
    % `relative_reference` in a way that conflicts.
    %
    % IT ADDS AND NEVER REMOVES -- and while dormant it adds nothing at all.
    % The `valid_interval` source document stays in the batch under its own v1
    % tombstone, which is where these documents live until the array model is
    % built.
    %
    % READ ITS ZEROS WITH `sources_seen` BESIDE THEM. Every emission counter is
    % now 0 BY DECISION, so the ONLY informative lines are `sources_seen` and
    % `intervals_seen`. All six corpora held ZERO `valid_interval` documents at
    % run 31327383671, so even those are expected to be 0 -- a statement about
    % the SAMPLE, not about the pass. A non-zero `sources_seen` is the line
    % worth looking at: it is deferred work with a size.
    %
    % GUARDED like its six siblings: writeCorpusReport is below and an uncaught
    % throw here costs the run its whole census.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.resolveValidIntervals', 'valid_interval_decompose', ...
        @(r) did2.convert.resolveValidIntervals(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion));

    % #57 syncgraph half: un-gate the `syncgraph` -> `clock_alignment_policy`
    % fold, which a single-document migrator cannot finish because
    % `clock_alignment_policy.session_id` names the session DOCUMENT's base.id
    % (a corpus-wide lookup). This pass builds a session index
    % (base.session_id -> the session document's base.id), stamps
    % `session_document_id`, and re-runs +migrators_j/syncgraph.
    %
    % ORDER: last, and it commutes with all seven above. It reads only
    % `syncgraph`, `session`, `syncrule` and `acquisition_system` documents and
    % writes only a `clock_alignment_policy` (on the syncgraph's own id), a
    % `clock_alignment_configuration` (on a device-pair syncrule's own id,
    % linked to its two systems as from / to), and `software` entities; none
    % of the seven writes any of the classes it reads.
    %
    % The device-pair arm: a filefind, commonTriggersOverlappingEpochs or
    % randomPulses rule names its two systems by NAME; this pass resolves
    % each within the rule's session to exactly one migrated
    % `acquisition_system` and re-runs +migrators_j/syncrule. Zero or several
    % matches leave the rule a passthrough and are counted.
    %
    % READ ITS ZEROS WITH `syncgraphs_seen` / `syncrule_filefind_seen` /
    % `syncrule_channel_rule_seen` BESIDE THEM. A corpus with no syncgraph or
    % no device-pair rule folds nothing, which says nothing about whether the
    % fold works.
    %
    % GUARDED like its seven siblings: writeCorpusReport is below and an
    % uncaught throw here costs the run its whole census. A failure leaves every
    % syncgraph in its pass-1 passthrough, which is the state the corpus is
    % green in today.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.resolveClockAlignment', 'clock_alignment_fold', ...
        @(r) did2.convert.resolveClockAlignment(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion));
    % [a calculation's time is its data's extent] (Jess Haley, 2026-12-27;
    % VH-Lab/DID-matlab#741): each calculation pass 1 timed "during the
    % session" is framed by the one epoch its inputs' data come from; one
    % whose inputs' extent is not found is listed in the migration report
    % (inputs_not_found). After every pass that adds or changes a
    % calculation or a time (epochMint, resolveEpochProbemap,
    % resolveResponseParameters), before carryUnnamedEntities. GUARDED like
    % its siblings.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.resolveCalculationTimes', 'calculation_time_fold', ...
        @(r) did2.convert.resolveCalculationTimes(r, ...
            'Validate', true, 'TargetVersion', options.TargetVersion));
    % [an unnamed probe stays carried as v1] (Jess Haley, 2026-12-20, which
    % keeps [unnamed devices carry as v1] in both repositories and replaces [a
    % probe nothing names states its session]): LAST, as ndi.migrate.local
    % runs it after its second pass. An entity no interaction in its session
    % names is placed by a `participates in` from its v1 session instead
    % (VH-Lab/DID-matlab#726, [time places statements, participation places
    % entities]), and carried whole as v1 (carry-206), with the assertions
    % about it, only when its v1 document names no session.
    result = did2.unittest.helpers.runBatchPass(result, ...
        'did2.convert.carryUnnamedEntities', 'unnamed_entity_carry', ...
        @(r) did2.convert.carryUnnamedEntities(r, bodies, 'WhenStated', true));
end

% Census of the v1 SOURCE bodies -- the only instrument here that reads the
% INPUT rather than the output. Three separate open items each say a build must
% not proceed until something is MEASURED on real data, and none of those
% numbers exists anywhere: whether grouping on `epochid.epochid` would fuse
% distinct epochs, whether a `session` document is present to be the referent of
% a required `relative_to`, and whether one stimulation approach covers several
% interactions. All three are properties of the v1 documents, so they are read
% here, where the corpus is in hand, rather than inferred later from class
% totals. Best-effort: the migration summary is the primary deliverable and a
% census failure must not mask it.
did2.unittest.helpers.progressLine('did2.validate.sourceCensus: start');
try
    result.source_census = did2.validate.sourceCensus(bodies);
catch censusErr
    result.source_census = struct('audit_failed', censusErr.message);
end

% [whole-batch round trip] (Decided by Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): the FINAL batch -- after every pass above --
% taken back to v1 source by source and compared with the original
% (did2.convert.roundtrip.wholeBatch), with the [every v1 id survives] id check.
% REPORT-ONLY here: it is written to the summary and printed, denominators
% first; a source a batch pass changed (no inverse for that pass yet) or a
% class with no inverse is counted, not compared. Best-effort for the same
% reason as the census above, with ONE exception: [unaccounted source fails
% the run] (Decided by Jess Haley, 2026-11-30, did-schema
% did_v2_go_forward_class_audit.md; DID-matlab #536). wholeBatch raises
% 'did2:convert:sourcesUnaccounted' when a v1 source is counted under no
% reason; that is recorded and printed here, and made FATAL below, after
% writeCorpusReport, so the report still reaches the artifact. And, extending
% it, [uncarried sources fail the run] (Decided by Jess Haley, 2026-11-30, the
% same document): did2.convert.roundtrip.requireSourcesCarried raises
% 'did2:convert:sourcesNotCarried' when a source is still quarantined, became
% nothing, or has no source row; the whole report is kept, and that too is
% made FATAL below.
did2.unittest.helpers.progressLine('did2.convert.roundtrip.wholeBatch: start (%d final document(s))', numel(result.migrated));
sourcesUnaccountedFailure = '';
sourcesNotCarriedFailure = '';
idsLostFailure = '';
try
    % the other shards' sessions (THE SESSION CONTEXT above; none for a full
    % or sampled run): a membership whose session another shard holds
    % rebuilds its session_reference from it
    result.whole_batch_round_trip = did2.convert.roundtrip.wholeBatch(bodies, result, ...
        'SessionContext', sessionContext);
    wb = result.whole_batch_round_trip;
    fprintf(['[%s] WHOLE-BATCH ROUND TRIP: %d source(s), %d final document(s); ' ...
        'quarantined in pass 1 %d (resolved by a later pass %d, still %d); ' ...
        'ids kept %d, lost %d, released by decision %d, no id %d; ' ...
        'compared %d, clean %d ' ...
        '(compared as stored v1 sources: %d), ' ...
        'not clean %d; changed by a batch pass %d; no inverse %d; ' ...
        'not migrated by a decision %d (accepted losses, not compared); ' ...
        'became nothing %d; no source row %d; unaccounted %d; final documents ' ...
        'no source became %d\n'], corpusName, wb.sources_inspected, ...
        wb.final_documents, wb.sources_quarantined, wb.sources_resolved_by_batch_pass, ...
        wb.sources_still_quarantined, wb.ids_kept, wb.ids_lost, ...
        wb.ids_released, wb.sources_without_id, wb.sources_compared, wb.sources_ok, ...
        wb.sources_stored_as_v1, ...
        wb.failures_total, wb.sources_changed_by_batch_pass, ...
        wb.sources_no_inverse, wb.sources_not_migrated_by_decision, ...
        wb.sources_became_nothing, wb.sources_without_row, ...
        wb.sources_unaccounted, wb.unattributed_documents);
    % DEFERRED TO THE SECOND PASS: values NDI-matlab's second pass writes,
    % not lost at this stage ([archive segment lengths measured after the
    % second pass], Jess Haley, 2026-11-12), by class and field
    dp = wb.deferred_to_second_pass;
    fprintf(['[%s] DEFERRED TO THE SECOND PASS: of %d compared source(s), %d ' ...
        'with deferred value(s) (%d of them clean at the DID stage); %d value(s)\n'], ...
        corpusName, dp.sources_compared, dp.sources, dp.sources_ok, dp.values);
    for k = 1:numel(dp.fields)
        fprintf('[%s]   deferred %s %s: %d source(s)\n', corpusName, ...
            dp.fields(k).class_name, dp.fields(k).path, dp.fields(k).sources);
    end
    % ACCEPTED LOSSES: recorded exceptions to the lossless rule, by name, and
    % the check an accepted id loss needs first (did2.convert.roundtrip.wholeBatch)
    ic = wb.accepted_id_check;
    fprintf(['[%s] ACCEPTED LOSSES: %d value(s); ids accepted lost %d. ' ...
        'Id check: %d v1 document(s) scanned for %d id(s); %d id(s) referenced ' ...
        '(not accepted)\n'], corpusName, wb.accepted_losses_total, ...
        wb.ids_accepted_lost, ic.documents_scanned, ic.ids_checked, ic.ids_referenced);
    names = fieldnames(wb.accepted_losses_by_name);
    for k = 1:numel(names)
        fprintf('[%s]   accepted loss %s: %d\n', corpusName, names{k}, ...
            wb.accepted_losses_by_name.(names{k}));
    end
    for k = 1:numel(ic.referenced)
        h = ic.referenced(k);
        fprintf('[%s]   id %s (%s) is named by %s (%s) at %s\n', corpusName, h.id, ...
            h.class_name, h.by_id, h.by_class, h.field);
    end
    % [uncarried sources fail the run] (Decided by Jess Haley, 2026-11-30,
    % did-schema did_v2_go_forward_class_audit.md): a v1 source still
    % quarantined, that became nothing, or that no source row names. Each
    % class is printed with its count and up to 5 ids, and the whole report
    % (with <term>_by_class and <term>_ids_by_class) is kept; the error is
    % made FATAL below, after writeCorpusReport.
    for term = {'still_quarantined', 'became_nothing', 'without_row'}
        cnt = wb.([term{1} '_by_class']);
        eg = wb.([term{1} '_ids_by_class']);
        cs = fieldnames(cnt);
        for k = 1:numel(cs)
            ids = {};
            if isfield(eg, cs{k}); ids = eg.(cs{k}); end
            fprintf('[%s]   not carried (%s) %s: %d, e.g. %s\n', corpusName, term{1}, ...
                cs{k}, cnt.(cs{k}), strjoin(ids, ', '));
        end
    end
    try
        did2.convert.roundtrip.requireSourcesCarried(wb);
    catch ncErr
        if ~strcmp(ncErr.identifier, 'did2:convert:sourcesNotCarried')
            rethrow(ncErr);
        end
        sourcesNotCarriedFailure = ncErr.message;
        result.whole_batch_round_trip.failed = ncErr.identifier;
        fprintf('[%s] WHOLE-BATCH ROUND TRIP FAILED: %s\n', corpusName, ncErr.message);
    end
    % [every v1 id survives] (Decided by Jess Haley, 2026-10-27, did-schema
    % did_v2_go_forward_class_audit.md), made a gate by did-schema #571: a v1
    % id no final document holds, other than a released or accepted loss
    % (counted apart from ids_lost), fails the run. Made FATAL below, after
    % writeCorpusReport, so the report (with ids_lost_by_class and every id in
    % ids_lost_ids) still reaches the artifact.
    try
        did2.convert.roundtrip.requireIdsKept(wb);
    catch idErr
        if ~strcmp(idErr.identifier, 'did2:convert:idsLost')
            rethrow(idErr);
        end
        idsLostFailure = idErr.message;
        fprintf('[%s] WHOLE-BATCH ROUND TRIP FAILED: %s\n', corpusName, idErr.message);
    end
catch wbErr
    result.whole_batch_round_trip = struct('audit_failed', wbErr.message);
    if strcmp(wbErr.identifier, 'did2:convert:sourcesUnaccounted')
        sourcesUnaccountedFailure = wbErr.message;
        result.whole_batch_round_trip.failed = wbErr.identifier;
        fprintf('[%s] WHOLE-BATCH ROUND TRIP FAILED: %s\n', corpusName, wbErr.message);
    else
        fprintf('[%s] WHOLE-BATCH ROUND TRIP NOT MEASURED: %s\n', corpusName, wbErr.message);
    end
end

% [instrument of an epoch interaction is a link] (Decided by Jess Haley,
% 2026-11-26): the census asked for before it is built
did2.unittest.helpers.progressLine('epochInstrumentCensus: start');
result.epoch_instrument_census = did2.unittest.helpers.epochInstrumentCensus(corpusName, result);

% THE EPOCH-STRING RETENTION MEASUREMENT. did2.validate.epochStringRetention was
% written 2026-08-10 and, until this line, was called from TESTS ONLY -- 8
% executable call sites, 7 in testEpochStrings.m and 1 in
% testStimulusResponseEpochGuard.m, 0 in src/ and 0 in tools/. A validator that
% has never run on real data is a validator whose value nobody knows. This is
% the first time it sees a corpus.
%
% REPORT-ONLY, AND DELIBERATELY SO. It raises nothing, gates nothing, and is not
% in the fatal post-pass list below. Nothing has measured how big the drop is,
% so arming anything on it would be a mistake
% did2.schema.cache.strictMode('BindingConformance') was armed only after its
% corpus count to avoid: you do not gate on a number before you have the number.
%
% ---------------------------------------------------------------------------
% WHERE IT RUNS, AND WHY HERE RATHER THAN BESIDE silentLoss
% ---------------------------------------------------------------------------
% did2.validate.silentLoss is called EXACTLY ONCE, at v1_to_v2.m:382, INSIDE
% PASS 1 -- before any batch post-pass in this file exists to have run. That is
% why its `0 epoch document(s) in this batch` has been a tautology (DID-matlab
% 203c1f7, V_eta_OPEN_WORK.md #86a): epochMint appends the `epoch` documents
% AFTER silentLoss has already counted, so silentLoss cannot see one by
% construction and its zero says nothing about the corpus.
%
% This call is placed AFTER every batch post-pass, and that choice is what the
% number means:
%
%   * A PASS-1 NUMBER would answer "which migrators drop the string", and it
%     would count every pair epochMint turned into an `epoch` document as a
%     DROP -- because at that point no `epoch` document has been minted. The
%     instrument's own `retained_as_epoch_document` would be structurally 0,
%     which is the silentLoss tautology reproduced in a second instrument.
%   * A POST-PASS NUMBER, this one, answers "did the epoch string survive the
%     migration AS SHIPPED" -- retained because a document still spells it out,
%     OR retained because it became an `epoch` entity. That is the question the
%     drop matters for.
%
% THE TWO ARE NOT THE SAME NUMBER AND MUST NOT BE QUOTED AS ONE. What this
% placement CANNOT do is attribute a surviving drop to pass 1 versus a post-pass:
% `dropped_by_v1_class` names the v1 class that carried the string, not the
% stage that lost it. Separating those needs a SECOND call sited at pass-1
% output, which is deliberately not added here -- one number, sited once, with
% its meaning written down, rather than two numbers nobody can tell apart.
%
% WHAT IT CANNOT SEE, so the zeros are readable:
%   * a pair is RETAINED if ANY migrated document carries it. A class that drops
%     its own string shows up only when it was the SOLE carrier of that pair in
%     the whole corpus.
%   * a QUARANTINED source is not in result.migrated, so its pairs count as
%     dropped unless another document carries them. That is the honest reading
%     (a quarantined document migrated nothing) but it is a different cause from
%     a migrator that ate the field.
%   * `syncrule_mapping`'s endpoint strings are DECLINED by
%     did2.validate.epochStrings and are excluded from the denominator; they are
%     reported on their own line rather than folded in.
%   * a pre-`base` legacy document whose session id has not landed on `base` yet
%     keys as (empty session, string) on the v1 side and (real session, string)
%     on the migrated side -- a FALSE drop. `legacy_ndi_document` reports 0 such
%     documents in all six corpora, so this is a named risk, not a live one.
%
% Best-effort like the census above it: the migration summary is the primary
% deliverable and an instrument failure must not mask it.
did2.unittest.helpers.progressLine('did2.validate.epochStringRetention: start');
try
    result.epoch_string_retention = did2.validate.epochStringRetention( ...
        bodies, result.migrated);
catch retentionErr
    result.epoch_string_retention = struct('audit_failed', retentionErr.message);
end

% ---------------------------------------------------------------------------
% THE EPOCH CHAIN, RE-READ AFTER THE MINT (#60, #86a)
% ---------------------------------------------------------------------------
% SAME DEFECT AS THE BLOCK ABOVE, SAME FIX, ONE TIER OVER -- and this one has
% been printing a structural zero into every corpus report we have.
%
% did2.validate.silentLoss carries an `epoch_association` block whose headline
% is `REACH AN EPOCH`, which the digest labels "the number the decision rests
% on". silentLoss is called EXACTLY ONCE, at v1_to_v2.m:384, INSIDE PASS 1 --
% and did2.convert.epochMint appends every `epoch` document AFTERWARDS. So the
% chain walk runs over a batch that CANNOT contain an epoch, `epoch_documents`
% is 0 by construction, and `reach_an_epoch` is 0 by construction with it.
%
% The digest already says so in its own words, which is why this is a gap and
% not a discovery: *"AT THIS STAGE IT CANNOT BE ANYTHING BUT 0, so it is not
% evidence that nothing reaches an epoch. The post-mint value is UNMEASURED.
% Do not take the epoch decision on it."* This call is what makes it measured.
%
% RE-CALLING silentLoss RATHER THAN REIMPLEMENTING THE WALK. The chain walk is
% ~200 lines of schema-driven traversal (eaClassInfo / eaMemberOutcome /
% eaWalk) embedded in silentLoss's per-document loop. A second implementation
% of "does this statement reach an epoch" that disagreed with the first would
% be worse than one that is missing -- the reason DID-schema's corpus_proven.py
% reaches back across the repo boundary rather than reimplementing a verdict.
% So: ONE implementation, called TWICE, at two stages, with the two results
% kept apart and never summed.
%
% ONLY THE `epoch_association` BLOCK IS KEPT. The rest of a second silentLoss
% report -- its quarantine rollup, its empty-edge census, its fragment count --
% describes a DIFFERENT batch from the pass-1 report those numbers are quoted
% from, and two `quarantined` figures in one artifact is an invitation to
% quote the wrong one. Discarded at the point of capture rather than filtered
% at the point of rendering.
%
% WHAT THE TWO NUMBERS MEAN, so neither can be quoted for the other:
%   * `epoch_association`           PASS 1. "Before any epoch exists, what did
%                                   the migrators leave the chain pointing at?"
%                                   Its epoch counts are 0 BY CONSTRUCTION.
%   * `epoch_association_post_pass` AFTER the whole chain. "As shipped, does a
%                                   statement reach its epoch?" This is the one
%                                   #60 is answerable from.
%
% Best-effort, like every instrument in this block: the migration summary is
% the primary deliverable and an audit failure must not mask it.
did2.unittest.helpers.progressLine('did2.validate.silentLoss: start');
try
    % No SchemaCache argument, deliberately: this file does not thread one --
    % `v1_to_v2` at :72 is called without it too, so silentLoss's own default
    % is the SAME cache the pass-1 call used. Passing an undefined variable
    % here would have been an error at the first real corpus run rather than
    % at any gate that runs in this container.
    postMint = did2.validate.silentLoss(result.migrated);
    if isfield(postMint, 'epoch_association')
        result.epoch_association_post_pass = postMint.epoch_association;
    else
        % Not a silent [] -- if the block ever disappears from silentLoss the
        % artifact must say that, or a reader sees an absent key and assumes
        % the pass did not run.
        result.epoch_association_post_pass = struct( ...
            'audit_failed', 'silentLoss returned no epoch_association block');
    end
catch postMintErr
    result.epoch_association_post_pass = struct( ...
        'audit_failed', postMintErr.message);
end

% REFERENCE-INTEGRITY SWEEP -- COMPUTED HERE, AND THE POSITION IS THE WHOLE
% POINT OF THIS BLOCK. It used to run ~65 lines BELOW writeCorpusReport, which
% meant the number existed, was asserted, and could never reach the artifact
% the digest reads. The corpus gate is quoted everywhere in this project as
% "0 quarantine + 0 orphans"; `quarantine_count` has been persisted since the
% report was written and `orphan_count` never has, so EVERY "0 quarantine +
% 0 orphans" ever quoted from a digest has quoted one measurement and one
% silence (V_eta_OPEN_WORK.md #101). The assert stays where it was, below --
% only the COMPUTATION moved up, so the gate's behaviour is unchanged and the
% figure now also lands in <corpus>-summary.json.
%
% STILL BEST-EFFORT, for the reason every instrument above it is: writeCorpusReport
% is the next statement, and an uncaught throw here would cost the corpus its
% entire census to protect a counter. The catch is deliberately NOT widened to
% the assert -- that stays outside, below, so a real orphan still fails the job.
%
% A FAILED SWEEP AND A CORPUS THAT NEVER SWEPT MUST NOT RENDER ALIKE. If the
% validator throws we persist the block anyway, carrying `audit_failed` and no
% counts; a corpus that never calls the validator (testCorpusPRED does not)
% persists no block at all. The digest tells those two apart and prints both as
% NOT MEASURED rather than as 0 -- an absent count is never summed as a zero.
did2.unittest.helpers.progressLine('did2.validate.references: start');
refRep = [];
refErrMsg = '';
try
    refRep = did2.validate.references(result.migrated, ...
        'ContextIds', contextSessionIds);
catch refReportErr
    refErrMsg = refReportErr.message;
    fprintf('reference report skipped: %s\n', refErrMsg);
end
% MOVED to +helpers/referenceIntegrityBlock.m 2026-08-13, unchanged, when
% testCorpusPRED became a second caller. One implementation of "how an orphan
% sweep is recorded", so the two call sites cannot drift into reporting the
% same fact two ways.
result.reference_integrity = ...
    did2.unittest.helpers.referenceIntegrityBlock(refRep, refErrMsg);

did2.unittest.helpers.progressLine('unregistered and variable terms, name checks: start');
did2.unittest.helpers.printUnregisteredTerms(corpusName, result.migrated);
% did-schema #89 / [variable terms registered before required]: every bound
% `variable` slot in the final documents ([every variable slot measured before
% required], Jess Haley, 2026-11-30: statement.variable, the conditions,
% compression parameters, covariates and method parameters), totals and one
% row per slot, how many have an empty node and how many a node the registry
% lacks. REPORT ONLY; never throws, and prints NOT MEASURED when it read
% nothing (a slot with 0 entries read included).
did2.unittest.helpers.printVariableTerms(corpusName, result.migrated);
printV1NameCheck(corpusName, result);
printUnnamedRigs(corpusName, result);

% ENTITY-TYPE `requires` CENSUS -- REPORT-ONLY (Jess Haley, 2026-10-21, "b").
% Per entity type and required field (binding_registry_meta.json
% entity_type_bindings): entities inspected, missing. Nothing quarantines on
% it; arming it is a later decision taken from this count. Over the FINAL set,
% so the batch passes' entities (epochs, ...) are in it. Best-effort.
did2.unittest.helpers.progressLine('entity, dose and relation censuses: start');
try
    result.entity_requires = did2.validate.entityRequires(result.migrated);
    er = result.entity_requires;
    fprintf(['entity requires (REPORT-ONLY): %d doc(s) inspected, %d entity(ies), ' ...
             '%d untyped, %d of a type with no registry row; %d missing\n'], ...
        er.docs_inspected, er.entities_inspected, er.entities_untyped, ...
        er.entities_type_without_row, er.missing_total);
    for i = 1:numel(er.by_type_field)
        row = er.by_type_field(i);
        fprintf('    %-14s %-18s inspected %6d  missing %6d\n', ...
            row.entity_type, row.field, row.inspected, row.missing);
    end
catch erErr
    result.entity_requires = struct('audit_failed', erErr.message);
    fprintf('entity requires census skipped: %s\n', erErr.message);
end

% KIND-STATEMENT CENSUS -- REPORT-ONLY ([kind-defining statements], Jess
% Haley, 2026-12-27: "the writer and the corpus checks warn, never refuse, on
% an entity of such a type with no kind statement"; VH-Lab/DID-matlab#747).
% Per kind row (binding_registry_meta.json `kind_defining` + `kind_of`, or the
% old `subject_defining`): entities of that type inspected, and those with no
% assertion of the kind variable, by id. A warning: nothing quarantines and
% nothing fails on it. Over the FINAL set. Best-effort.
try
    result.kind_statements = did2.validate.kindStatements(result.migrated);
    did2.unittest.helpers.printKindStatements(corpusName, result.kind_statements);
catch ksErr
    result.kind_statements = struct('audit_failed', ksErr.message);
    fprintf('kind statement census skipped: %s\n', ksErr.message);
end

% DOSE `ingredient_in_formulation`, a batch census (Jess Haley, 2026-10-21
% [dose per ingredient]): every dose with its formulation run through
% did2.build.checkDoseIngredients. Counts, denominator first; best-effort.
try
    result.dose_ingredients = did2.validate.doseIngredients(result.migrated);
    di = result.dose_ingredients;
    fprintf(['dose ingredient_in_formulation: %d doc(s) inspected, %d dose(s) ' ...
             '(%d with ingredient_id), %d formulation not in batch, %d checked, ' ...
             '%d violation(s)\n'], di.docs_inspected, di.doses_inspected, ...
        di.doses_with_ingredients, di.formulation_not_in_batch, di.doses_checked, ...
        di.violations);
catch diErr
    result.dose_ingredients = struct('audit_failed', diErr.message);
    fprintf('dose ingredient census skipped: %s\n', diErr.message);
end

% RELATION ENDPOINT TYPES, a batch census (VH-Lab/DID-matlab#642): every
% directed and undirected relation in the FINAL set, its child and parent (or
% relata) looked up in the same set and checked against the did-schema
% relation_bindings row (child_types / parent_types, relatum_types, or the
% split <side>_entity_types / <side>_classes of did-schema#685). REPORT
% ONLY: strictMode 'RelationEndpointTypes' (armed by default since [relation
% endpoints checked on build], Jess Haley, 2026-12-15) refuses where
% did2.build is handed the endpoints; this counts the whole final set.
% Denominator first; best-effort.
try
    result.relation_endpoints = did2.validate.relationEndpoints(result.migrated);
    re = result.relation_endpoints;
    fprintf(['relation endpoint types (REPORT-ONLY): %d doc(s) inspected, ' ...
             '%d relation(s): %d no registry row, %d unconstrained, %d endpoint ' ...
             'not in batch (not checked), %d conforming, %d VIOLATING\n'], ...
        re.docs_inspected, re.relations_inspected, re.relations_without_row, ...
        re.relations_unconstrained, re.relations_endpoint_missing, ...
        re.relations_conforming, re.relations_violating);
    if re.registry_unavailable
        fprintf('    registry UNAVAILABLE: every relation count is NOT MEASURED\n');
    end
    for i = 1:numel(re.by_relation_type_pair)
        row = re.by_relation_type_pair(i);
        fprintf('    %6d  %s "%s"  %s  (allowed %s)\n', row.count, ...
            row.relation_node, row.relation_name, row.type_pair, row.allowed);
    end
    for i = 1:numel(re.without_row_terms)
        row = re.without_row_terms(i);
        fprintf('    %6d  no row: %s %s "%s"\n', row.count, row.class, ...
            row.relation_node, row.relation_name);
    end
catch reErr
    result.relation_endpoints = struct('audit_failed', reErr.message);
    fprintf('relation endpoint census skipped: %s\n', reErr.message);
end

% RELATION TERMS OUTSIDE THE BOUND SET, a batch census (did-schema
% did_v2_go_forward_class_audit.md [relation binding required], Jess Haley,
% 2026-12-11: the `relation` binding "becomes required once a corpus count
% shows nothing would be refused"): every directed and undirected relation and
% every clock_alignment in the FINAL set, its `relation` term checked against the set did-schema
% generates from that class's relation_bindings rows, as a required binding
% would check it. REPORT ONLY. Denominator first; best-effort.
try
    result.relation_terms = did2.validate.relationTerms(result.migrated);
    rt = result.relation_terms;
    fprintf(['relation terms outside the bound set (REPORT-ONLY): %d doc(s) ' ...
             'inspected, %d relation(s): %d conforming, %d OUTSIDE THE SET, ' ...
             '%d MISSING, %d value unreadable, %d not measured (sets: %d ' ...
             'directed, %d undirected, %d clock_alignment)\n'], rt.docs_inspected, ...
        rt.relations_inspected, rt.relations_conforming, rt.relations_outside_set, ...
        rt.relations_missing, rt.relations_value_unreadable, ...
        rt.relations_not_measured, rt.set_size_directed, rt.set_size_undirected, ...
        rt.set_size_clock_alignment);
    fprintf(['    inspected by class: %d directed_relation, %d undirected_relation, ' ...
             '%d clock_alignment\n'], rt.inspected_by_class.directed_relation, ...
        rt.inspected_by_class.undirected_relation, rt.inspected_by_class.clock_alignment);
    if rt.registry_unavailable
        fprintf('    registry UNAVAILABLE: every relation count is NOT MEASURED\n');
    end
    for i = 1:numel(rt.outside_by_term)
        row = rt.outside_by_term(i);
        fprintf('    %6d  outside: %s %s "%s"  e.g. %s\n', row.count, row.class, ...
            row.relation_node, row.relation_name, strjoin(row.example_ids, ', '));
    end
    if ~isempty(rt.missing_example_ids)
        fprintf('    missing, e.g. %s\n', strjoin(rt.missing_example_ids, ', '));
    end
catch rtErr
    result.relation_terms = struct('audit_failed', rtErr.message);
    fprintf('relation term census skipped: %s\n', rtErr.message);
end

% THE RIG FILE PATTERN CHECK (did-schema did_v2_go_forward_class_audit.md,
% Jess Haley, 2026-12-11 [one defined file pattern syntax]: "a corpus run
% fails if a translated pattern selects a different file set than v1 did";
% [epochs are equal stems]: it "must show each translated rig selects v1's
% files and v1's epochs"). Computed here so it reaches the report; ASSERTED
% below, after writeCorpusReport (did2.unittest.helpers.rigFilePatternCheck
% never throws: a check that cannot run counts as failed).
did2.unittest.helpers.progressLine('rigFilePatternCheck: start');
result.rig_file_patterns = did2.unittest.helpers.rigFilePatternCheck(corpusName, bodies);

% WALKED SESSIONS, the acceptance census of [session index walks relations]
% (did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11): every
% entity the session index places by walking relations ([relations place by
% link and by containment]), its derived sessions against its v1 source's
% base.session_id, every mismatch by id, and apart the parts placed in
% sessions of their whole that v1 did not record; the entities still in no
% session split into session-less kinds and the rest, by type and reason.
% And SESSION ORPHANS, the integrity check of [dataset-level documents have no
% session membership] (2026-12-10), over the same derivation; a session another
% shard holds (contextSessionIds) places what it would in the full run.
% Denominator first; walkedSessionReport never throws. [session orphans fail
% the corpus run] (Jess Haley, 2026-12-19): made FATAL below, after
% writeCorpusReport, so the report (every orphan id) still reaches the artifact.
did2.unittest.helpers.progressLine('walkedSessionCensus: start');
[result.walked_sessions, result.session_orphans] = ...
    did2.unittest.helpers.walkedSessionReport(corpusName, result, bodies, contextSessionIds);
sessionOrphansFailure = did2.unittest.helpers.sessionOrphanFailure(result.session_orphans);

% Set here, just before the write, so no batch pass that rebuilds `result` can
% drop it (VH-Lab/DID-matlab#637).
did2.unittest.helpers.progressLine('writeCorpusReport: start');
if ~isempty(corpusFilter)
    result.corpus_filter = corpusFilter;
end
reasons = did2.unittest.helpers.topQuarantineReasons(result.quarantine);
reportPath = did2.unittest.helpers.writeCorpusReport(corpusName, result, reasons);

% THE REPORT IS NOW ON DISK, so a guarded post-pass failure can be made FATAL
% without costing the run its census. This is the second half of the guard and
% the half that matters: runBatchPass exists to protect the ARTIFACT, not to
% excuse the failure. Without this line a pass that threw would leave a green
% discovery run whose documents are silently in pass-1 form -- a pass that
% quietly does nothing, which is the defect this project keeps paying for.
% verifyThat is non-fatal in a function-based test, so the summary below still
% prints and the orphan gate below still runs.
% THE GATE READS EVERY FIELD OF RESULT (VH-Lab/DID-matlab#640). It used to read
% a hand-kept list of three fields, so a pass in neither that list nor the
% exemption below was not gated at all (`epoch_probemap_fold`,
% `clock_alignment_fold`). Now every guarded pass is fatal unless it is named in
% `batchPassExempt`. The exemption recorded below is kept as history; its exit
% condition is met and `batchPassExempt` is empty (see the note at the list).
% `lawn_plate_subjects`, named in it, is not a pass this file composes.
% FIVE PASSES ARE DELIBERATELY NOT IN THIS LIST, and saying so is the point --
% an omission nobody wrote down is the thing this whole file exists to stop.
% THIS COUNT SAID "THREE" AND WAS WRONG WHILE SAYING SO, which is the failure in
% miniature: it named `response_parameters_fold`, `lawn_plate_subjects` and
% `openminds_citations` while `generic_file_fold` was already unlisted too, and
% `valid_interval_decompose` has since joined them. A hand-kept enumeration
% beside a hand-kept count drifts the moment a pass lands; the enumeration is
% the load-bearing half, so it is now complete:
%   response_parameters_fold, lawn_plate_subjects, openminds_citations,
%   generic_file_fold, valid_interval_decompose, region_part_resolution
% -- all new, all NEVER EXECUTED, and making a throw fatal for an unexecuted pass
% red-gates the corpus for everyone on a first run. That is the same judgement
% resolveSessionAnchors's author made when they left it unwired, and it is
% correct while it is STATED: printBatchPasses above prints
% `*** FAILED: <message>` for either of them, so a throw is visible in the log
% of every corpus run rather than silent. Move them into this list once a real
% corpus run has reported them green.
% `deferred_bath_resolution` and `dataset_entity_resolution` ARE in the list,
% and the reason is the opposite of the five above: both have run on every
% corpus for months as BARE calls, where a throw was already fatal. Guarding
% them 2026-08-11 saved the artifact; leaving them out of this list would have
% quietly DOWNGRADED two hard failures into log lines, which is a regression
% wearing the costume of a safety improvement.
% THE EXEMPTION ABOVE HAS MET ITS OWN EXIT CONDITION, so `batchPassExempt` is
% now EMPTY (2026-12-11). It was written by Claude, not decided by the team, and
% it said "Move them into this list once a real corpus run has reported them
% green". Corpus run 48675896604 (DID-matlab #641, head e2b08115) reported every
% one of the five green on JH, 20211116, B, Dab and PRED: each corpus summary
% has `ran: true` and no `pass_failed` for response_parameters_fold,
% openminds_citations, generic_file_fold, valid_interval_decompose and
% region_part_resolution, and each gate line reads "0 carry a pass failure".
% So every guarded pass is now fatal here. The mechanism stays: a future
% exemption is a named entry in this list, which
% tools/test_batch_pass_wiring.py only lets shrink.
batchPassExempt = {};
batchPassGateFailure = '';
try
    did2.unittest.helpers.requireBatchPassesSucceeded(corpusName, result, ...
        batchPassExempt);
catch bpErr
    if ~strcmp(bpErr.identifier, 'did2:unittest:batchPassFailed')
        rethrow(bpErr);
    end
    batchPassGateFailure = bpErr.message;
end
verifyEmpty(testCase, batchPassGateFailure, sprintf( ...
    ['%s: %s (the corpus report at %s was still written, and records each ' ...
     'under <field>.pass_failed)'], ...
    corpusName, batchPassGateFailure, reportPath));
% [unaccounted source fails the run] (Jess Haley, 2026-11-30; DID-matlab
% #536): a v1 source the whole-batch round trip counted under no reason
verifyEmpty(testCase, sourcesUnaccountedFailure, sprintf( ...
    ['%s: %s (the corpus report at %s was still written, and records this ' ...
     'under whole_batch_round_trip.audit_failed)'], ...
    corpusName, sourcesUnaccountedFailure, reportPath));
% [uncarried sources fail the run] (Jess Haley, 2026-11-30): a v1 source
% still quarantined, that became nothing, or that no source row names
verifyEmpty(testCase, sourcesNotCarriedFailure, sprintf( ...
    ['%s: %s (the corpus report at %s was still written, and records each ' ...
     'class under whole_batch_round_trip.<term>_by_class and ' ...
     '<term>_ids_by_class)'], corpusName, sourcesNotCarriedFailure, reportPath));
% [every v1 id survives] (Jess Haley, 2026-10-27), a gate since did-schema
% #571: a v1 id no final document holds (released and accepted losses apart)
verifyEmpty(testCase, idsLostFailure, sprintf( ...
    ['%s: %s (the corpus report at %s was still written, and records each ' ...
     'class under whole_batch_round_trip.ids_lost_by_class and every id under ' ...
     'ids_lost_ids)'], corpusName, idsLostFailure, reportPath));
% [session orphans fail the corpus run] (Jess Haley, 2026-12-19): a v2
% document in no session, other than the session-less kinds and the kinds
% [orphan report unchanged] keeps listing
verifyEmpty(testCase, sessionOrphansFailure, sprintf( ...
    ['%s: %s (the corpus report at %s was still written, and records every ' ...
     'orphan under session_orphans.orphan_ids and the failing ones under ' ...
     'session_orphans.failing_ids)'], corpusName, sessionOrphansFailure, reportPath));

% [corpus runs fail on an invalid document] (Decided by Jess Haley, 2026-12-04,
% did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#600): every
% FINAL document (after every batch post-pass) is validated with
% did2.schema.cache validateDocument, and any that fails fails the run. Here,
% after writeCorpusReport so the report still reaches the artifact, and while
% the run's migration report (begun above) is still held, so a gap it lists is
% read as excused. The counts print first, with their denominators.
did2.unittest.helpers.progressLine('final document validation: start');
finalValidationFailure = '';
try
    did2.unittest.helpers.validateFinalDocuments(corpusName, result.migrated);
catch fvErr
    if ~strcmp(fvErr.identifier, 'did2:unittest:finalDocumentsInvalid')
        rethrow(fvErr);
    end
    finalValidationFailure = fvErr.message;
end
verifyEmpty(testCase, finalValidationFailure, sprintf('%s (the corpus report is at %s)', ...
    finalValidationFailure, reportPath));

% Per-term routing inventory (best-effort): makes the heuristic
% treatment / ontology_table_row routing auditable against real corpus
% terms so the authoritative per-term tables can be curated. Never let it
% break the discovery run -- the summary is the primary deliverable.
try
    did2.unittest.helpers.writeRoutingReport(corpusName, result.migrated);
catch routingErr
    fprintf('routing report skipped: %s\n', routingErr.message);
end

% Reference-integrity sweep: after the 1->N splits and class folds, every
% depends_on edge in the migrated batch must resolve to a document in that
% batch. Orphans = dangling references the migration would introduce (e.g. a
% split that didn't preserve a referenced id, or a ref to a
% deferred/quarantined doc). As of the V_zeta line every corpus migrates
% orphan-free, so this is now a HARD GATE (AssertNoOrphans, default true): a
% migrator change that reintroduces an orphan fails the corpus test instead of
% only logging it. Building the report is still best-effort (a failure to run
% the validator must not mask the migrated/quarantine signal), but the
% resulting orphan_count is asserted below, outside the catch.
%
% THE COMPUTATION MOVED ABOVE writeCorpusReport so the count reaches the
% artifact; `refRep` is the SAME struct this block always asserted on, and this
% site is unchanged apart from no longer computing it. Deliberately NOT
% recomputed here: two sweeps could disagree, and then the number in the report
% and the number in the gate would be different numbers wearing one name.
if ~isempty(refRep)
    fprintf('\n--- reference integrity (%s): %d orphan(s) of %d edges ---\n', ...
        corpusName, refRep.orphan_count, refRep.edges_examined);
    % edges to a session another shard holds (the session context): their
    % own line, 0 included, so a sharded run never hides them in "resolved"
    fprintf(['  %d edge(s) resolved in ANOTHER SHARD (session context: %d ' ...
        'session id(s) not in this shard); not orphans\n'], ...
        refRep.context_resolved_count, refRep.context_ids);
    [ctxNames, ctxCounts] = ...
        did2.unittest.helpers.aggregateOrphans(refRep.context_resolved);
    for i = 1:numel(ctxNames)
        fprintf('  %6d  %s (resolved in another shard)\n', ctxCounts(i), ctxNames{i});
    end
    [orphNames, orphCounts] = ...
        did2.unittest.helpers.aggregateOrphans(refRep.orphans);
    for i = 1:numel(orphNames)
        fprintf('  %6d  %s\n', orphCounts(i), orphNames{i});
    end
    if options.AssertNoOrphans
        breakdown = '';
        for i = 1:numel(orphNames)
            breakdown = sprintf('%s\n  %d  %s', breakdown, orphCounts(i), orphNames{i});
        end
        verifyEqual(testCase, refRep.orphan_count, 0, sprintf( ...
            ['%s: migration introduced %d orphan depends_on edge(s) ', ...
             '(dangling references) of %d examined:%s'], ...
            corpusName, refRep.orphan_count, refRep.edges_examined, breakdown));
    end
end

rfp = result.rig_file_patterns;
verifyEqual(testCase, rfp.failed, 0, sprintf(['%s: %d rig navigator(s) whose translated ' ...
    'file patterns do not select v1''s files and epochs (%d different, %d not translated, ' ...
    'check failed to run: "%s") of %d navigator(s), %d ingested epoch(s) ' ...
    '([one defined file pattern syntax], [epochs are equal stems])'], corpusName, ...
    rfp.failed, rfp.different, rfp.not_translated, rfp.audit_failed, rfp.navigators, ...
    rfp.ingested_epochs));

did2.unittest.helpers.progressLine('%s: checks done; summary', corpusName);
did2.unittest.helpers.corpusProfile('stop', corpusName);
fprintf('\n=== Corpus %s discovery summary (target %s) ===\n', ...
    corpusName, options.TargetVersion);
fprintf('total:            %d\n', result.summary.total);
fprintf('migrated_count:   %d\n', result.summary.migrated_count);
fprintf('quarantine_count: %d\n', result.summary.quarantine_count);
printMigrationReportCounts(result);
fprintf('report:           %s\n', reportPath);
printUnconvertedCensus(result);
printFragmentCensus(result);
printSilentLossCensus(result);
% GUARDED, and for the same reason did2.unittest.helpers.runBatchPass guards a
% post-pass: this printout is NEW CODE THAT NO GATE AVAILABLE TO ITS AUTHOR
% COULD EXECUTE (no MATLAB in the container; test-migrators-quick.yml does not
% run runCorpusDiscovery), and a throw here would turn a corpus job RED after it
% had already spent an hour and written a correct report. The guard protects the
% RUN, not the defect: the failure is PRINTED with its message, so a broken
% printout is a visible line in the log rather than an absence. The other
% print helpers around it are unguarded because they have run.
try
    printEpochStringRetention(result);
catch retentionPrintErr
    fprintf(['epoch-string retention: THE PRINTOUT FAILED (%s). The block IS ' ...
             'in the corpus report on disk under `epoch_string_retention`; ' ...
             'only this rendering broke.\n'], retentionPrintErr.message);
end
printFileListAudit(result);
printSourceCensus(result);
notWired = printBatchPasses(result);
% A v2 run that wires a batch pass NOT is a failed run, not a smaller one:
% after #352 the passes stopped behind a gate on the old set name, and runs
% printing "NOT WIRED" for 9 of 10 stayed green (Test code run 41339468679,
% B 13.7k documents instead of 32k). Report-only above, FAILED here.
if did2.convert.isV2Set(options.TargetVersion)
    verifyEmpty(testCase, notWired, sprintf(['%s: batch post-pass(es) NOT WIRED ' ...
        'into a %s run: %s'], corpusName, options.TargetVersion, strjoin(notWired, ', ')));
end
fprintf('top quarantine reasons:\n');
for k = 1:min(numel(reasons), 15)
    fprintf('  %5d  [%s] %s\n', reasons(k).count, ...
        reasons(k).class_name, reasons(k).reason);
end
end


function printV1NameCheck(corpusName, result)
% [v1 name goes to the class's own name field] (Jess Haley, 2026-10-27): of the
% converted sources pass 1's name check read (the denominator), those with a
% non-empty v1 name, those carried as statements (carry-106), and those whose
% name no emitted document keeps (`v1_name_not_kept`), by class. Printed
% unconditionally; "not measured" when pass 1 did not report it.
fprintf('\n--- v1 NAME CHECK (%s) ---\n', corpusName);
if ~isfield(result, 'summary') || ~isfield(result.summary, 'v1_name')
    fprintf('  not measured (pass 1 wrote no v1_name summary)\n');
    return;
end
V = result.summary.v1_name;
fprintf(['  %d converted source(s) checked; %d with a non-empty v1 name; ' ...
    '%d carried as a statement (carry-106); %d v1_name_not_kept\n'], ...
    V.sources_inspected, V.with_v1_name, V.statement_carried, V.not_kept);
t = V.not_kept_by_class;
if isstruct(t)
    for f = fieldnames(t)'
        fprintf('  %7d  %s\n', t.(f{1}), f{1});
    end
end
if isfield(result.summary, 'migration_notes') ...
        && isfield(result.summary.migration_notes, 'v1_name_not_kept') ...
        && isfield(result.summary.migration_notes.v1_name_not_kept, 'distinct_details')
    n = result.summary.migration_notes.v1_name_not_kept;
    fprintf('  %d distinct name(s) not kept; the first %d:\n', ...
        numel(n.distinct_details), min(20, numel(n.distinct_details)));
    for k = 1:min(20, numel(n.distinct_details))
        fprintf('      %6d  %s\n', n.distinct_detail_counts(k), n.distinct_details{k});
    end
end
end

function printUnnamedRigs(corpusName, result)
% [unnamed rig is malformed] (Jess Haley, 2026-11-26): of the v1 daqsystems
% pass 1 routed to their migrator (the denominator), those carried as v1
% because the rig has no name, each named. Printed unconditionally; "not
% measured" when pass 1 did not report it.
fprintf('\n--- UNNAMED RIGS (%s) ---\n', corpusName);
if ~isfield(result, 'summary') || ~isfield(result.summary, 'unnamed_rigs')
    fprintf('  not measured (pass 1 wrote no unnamed_rigs summary)\n');
    return;
end
R = result.summary.unnamed_rigs;
fprintf(['  %d v1 daqsystem(s) inspected -> %d converted, %d carried as v1, ' ...
    '%d quarantined; %d MALFORMED (no name), carried as v1\n'], ...
    R.daqsystems_inspected, R.converted, R.carried_as_v1, R.quarantined, ...
    R.unnamed_carried_malformed);
for j = 1:numel(R.malformed)
    fprintf('    MALFORMED: %s\n', R.malformed{j});
end
end

function printFragmentCensus(result)
%PRINTFRAGMENTCENSUS Phase 1 report-only: migrations that emitted ONLY
%   scaffolding (a time reference or a relation) and dropped the payload.
%   Neither silentLoss nor the unconverted counter can see this: nothing is
%   blank and output WAS produced.
if ~isfield(result.summary, 'fragment_count'); return; end
fprintf('fragments (REPORT ONLY): %d migration(s) emitted only scaffolding\n', ...
    result.summary.fragment_count);
if result.summary.fragment_count > 0
    tbl = result.summary.fragment_by_class;
    names = fieldnames(tbl);
    counts = zeros(1, numel(names));
    for k = 1:numel(names); counts(k) = tbl.(names{k}); end
    [counts, order] = sort(counts, 'descend');
    for k = 1:min(numel(names), 20)
        fprintf('    %6d  %s\n', counts(k), names{order(k)});
    end
end
end


function printSilentLossCensus(result)
%PRINTSILENTLOSSCENSUS Phase 1 report-only census (V_eta_ground_truth_plan.md).
%   Data that migrates away without tripping any gate: required depends_on
%   edges left empty, and required fields present but all-blank. NOT a
%   failure -- this is the count that ranks the migrator repair work.
if ~isfield(result, 'silent_loss'); return; end
sl = result.silent_loss;
if isfield(sl, 'audit_failed')
    fprintf('silent-loss audit: FAILED (%s)\n', sl.audit_failed);
    return;
end
fprintf('silent-loss (REPORT ONLY): %d empty required edge(s), %d vacuous required field(s)\n', ...
    sl.empty_dependency_count, sl.vacuous_field_count);
if sl.empty_dependency_count > 0
    fprintf('  top empty required edges:\n');
    for k = 1:min(numel(sl.empty_required_dependency), 20)
        e = sl.empty_required_dependency(k);
        fprintf('    %6d  %s.%s\n', e.count, e.class_name, e.edge_name);
    end
end
if sl.vacuous_field_count > 0
    fprintf('  top vacuous required fields:\n');
    for k = 1:min(numel(sl.vacuous_required_field), 20)
        f = sl.vacuous_required_field(k);
        fprintf('    %6d  %s / %s.%s\n', f.count, f.class_name, f.block, f.field_name);
    end
end
end


function printEpochStringRetention(result)
%PRINTEPOCHSTRINGRETENTION Did a did_v1 epoch-id string survive the migration?
%
%   REPORT ONLY. The first real-data reading of did2.validate.epochStringRetention,
%   which until this run was called from tests only.
%
%   DENOMINATORS FIRST AND UNCONDITIONALLY, in the order Rule 5 asks for: how
%   many documents went in, how many CLASSES were inspected, how many documents
%   carried an epoch string on the way in, and how many distinct (session,
%   string) pairs that came to -- BEFORE the retained/dropped split, and before
%   any per-class figure.
%
%   AND EVERY PER-CLASS LINE CARRIES ITS OWN DENOMINATOR. `0 dropped` and
%   `0 of 0 inspected` read identically and only one of them is good news:
%   `generic_file_fold` and `valid_interval_decompose` each processed ZERO
%   source documents in the last run and that was nearly read as a pass. The two
%   classes whose migrators drop the string by construction -- `vmspikefit` and
%   `pyraview`, both of which build new bodies and never copy the block -- are
%   named explicitly and print a line whether or not the corpus holds one, so
%   "absent from this corpus" is never rendered as "measured and clean".
if ~isfield(result, 'epoch_string_retention'); return; end
r = result.epoch_string_retention;
if isfield(r, 'audit_failed')
    fprintf('epoch-string retention: FAILED (%s)\n', r.audit_failed);
    return;
end
if ~isfield(r, 'ran') || ~r.ran
    fprintf(['epoch-string retention: DID NOT RUN (the instrument returned ' ...
             'before reading anything -- not the same as a clean zero)\n']);
    return;
end
fprintf(['\n--- epoch-string retention (REPORT ONLY): %d v1 document(s) ' ...
         'inspected (%d unreadable), %d migrated document(s) inspected ' ...
         '(%d unreadable) ---\n'], ...
    r.v1_documents_inspected, r.v1_documents_unreadable, ...
    r.migrated_documents_inspected, r.migrated_documents_unreadable);
fprintf(['  v1 side: %d class(es) inspected, %d of them carried an epoch ' ...
         'string; %d document(s) carried one, %d string(s) read, %d ' ...
         'distinct (session,string) pair(s)  <- THE DENOMINATOR\n'], ...
    r.v1_classes_inspected, r.v1_classes_with_string, ...
    r.v1_documents_with_string, r.v1_strings_read, r.v1_pairs);
for k = 1:numel(r.v1_by_source)
    s = r.v1_by_source(k);
    fprintf('      %-38s %6d doc(s)  %6d distinct string(s)\n', ...
        s.source, s.documents, s.distinct_strings);
end
% NOT in the denominator above, and said so rather than left out: a source this
% reader declines cannot inflate the retention rate, and must not be forgotten.
fprintf(['      declined (syncrule_mapping endpoints, out of scope by ' ...
         'design): %d hit(s), %d distinct -- EXCLUDED from the denominator\n'], ...
    r.v1_declined, r.v1_declined_distinct);
if r.v1_pairs == 0
    % Rule 5 in the log rather than left to the reader. Every number below is
    % 0 out of 0, and 0 of 0 is "did not look", not "nothing was dropped".
    fprintf(['  0 of 0 pair(s) inspected -- NO v1 DOCUMENT IN THIS CORPUS ' ...
             'CARRIED AN EPOCH STRING. Every figure below is VACUOUS, not ' ...
             'clean.\n']);
end
fprintf(['  retained: %d of %d pair(s)  (%d still spelled out on a migrated ' ...
         'document, %d as a minted `epoch` document; %d `epoch` document(s) ' ...
         'seen in the batch)\n'], ...
    r.retained_total, r.v1_pairs, r.retained_as_string, ...
    r.retained_as_epoch_document, r.epoch_documents_seen);
fprintf('  DROPPED:  %d of %d pair(s)\n', r.pairs_dropped, r.v1_pairs);
% The per-class table. Its `dropped` column counts a dropped pair against EVERY
% class that carried it, so it does not sum to `pairs_dropped` above -- stated
% here rather than left for someone to add up and mistrust.
fprintf(['  by v1 class (dropped / pairs carried; a pair carried by two ' ...
         'classes is counted against both):\n']);
if isempty(r.v1_by_class)
    fprintf('      (no class carried an epoch string -- see the 0-of-0 line above)\n');
end
for k = 1:numel(r.v1_by_class)
    c = r.v1_by_class(k);
    fprintf('      %-42s %6d dropped of %6d pair(s) carried, %6d doc(s)\n', ...
        c.class_name, c.pairs_dropped, c.distinct_pairs, c.documents_with_string);
end
% CROSS-CHECK, not decoration. `dropped_by_v1_class` (a struct keyed by mangled
% class name) and the `pairs_dropped` column above are two derivations of one
% fact, computed in two loops. They are locked together here for the same reason
% v1_to_v2 locks the silent-loss census against the quarantine rollup: when two
% paired implementations disagree about a class, that disagreement IS the
% signal, and nothing else in the pipeline would ever surface it.
nNamed = numel(fieldnames(r.dropped_by_v1_class));
nWithDrops = 0;
for k = 1:numel(r.v1_by_class)
    if r.v1_by_class(k).pairs_dropped > 0; nWithDrops = nWithDrops + 1; end
end
if nNamed ~= nWithDrops
    fprintf(['      *** the two per-class derivations DISAGREE: ' ...
             'dropped_by_v1_class names %d class(es), the table above shows ' ...
             '%d with a non-zero drop. One of them has drifted.\n'], ...
        nNamed, nWithDrops);
else
    fprintf('      (%d class(es) with a non-zero drop; both derivations agree)\n', ...
        nNamed);
end
% THE TWO CLASSES THE 19-CLASS SURVEY SAYS DROP THE STRING BY CONSTRUCTION.
% Printed whether or not this corpus holds one, because absence and cleanliness
% are the reading this whole function exists to keep apart. Verified against the
% migrators at 32166b8: +migrators_j/vmspikefit.m and +migrators_j/pyraview.m
% both build NEW bodies (a score_observation / a voltage_observation plus
% bodies, an anchor, a software or filter document) and never return preBody, so
% the `epochid` block has no successor in their output.
for want = {'vmspikefit', 'pyraview'}
    row = [];
    for k = 1:numel(r.v1_by_class)
        if strcmp(r.v1_by_class(k).class_name, want{1})
            row = r.v1_by_class(k); break;
        end
    end
    if isempty(row)
        fprintf(['      %-42s 0 of 0 INSPECTED -- this corpus holds no such ' ...
                 'document carrying an epoch string. NOT a measured zero.\n'], ...
            want{1});
    else
        fprintf(['      %-42s MEASURED: %d dropped of %d pair(s) carried\n'], ...
            want{1}, row.pairs_dropped, row.distinct_pairs);
    end
end
for k = 1:min(numel(r.dropped_detail), 10)
    d = r.dropped_detail(k);
    fprintf('        e.g. session %s / epoch "%s" (carried by: %s)\n', ...
        d.session_id, d.epoch_string, strjoin(d.v1_classes, ', '));
end
end


function printFileListAudit(result)
%PRINTFILELISTAUDIT #64, report-only: files a class DECLARES that the document
%   does not carry (the direction that loses data), and files carried that the
%   class does not declare. Neither trips any existing gate.
if ~isfield(result, 'file_list_audit'); return; end
fl = result.file_list_audit;
if isfield(fl, 'audit_failed')
    fprintf('file-list audit: FAILED (%s)\n', fl.audit_failed);
    return;
end
fprintf(['file-list (REPORT ONLY): %d document(s) inspected, %d carrying files; ' ...
         '%d declared-but-absent, %d present-but-undeclared\n'], ...
    fl.total_docs, fl.docs_with_files, ...
    fl.declared_absent_count, fl.present_undeclared_count);
if fl.declared_absent_count > 0
    fprintf('  declared by the class, ABSENT from the document:\n');
    for k = 1:min(numel(fl.declared_but_absent), 20)
        e = fl.declared_but_absent(k);
        fprintf('    %6d  %s / %s\n', e.count, e.class_name, e.file_name);
    end
end
if fl.present_undeclared_count > 0
    fprintf('  carried by the document, DECLARED NOWHERE:\n');
    for k = 1:min(numel(fl.present_but_undeclared), 20)
        e = fl.present_but_undeclared(k);
        fprintf('    %6d  %s / %s\n', e.count, e.class_name, e.file_name);
    end
end
end


function printUnconvertedCensus(result)
%PRINTUNCONVERTEDCENSUS Phase 1 report-only: documents that came out of the
%   migration UNCONVERTED -- the migrator handed its input straight back.
%
%   Not a failure, and not always wrong: a class deferred to the NDI second
%   pass is SUPPOSED to appear here. The signal is a class that is meant to
%   convert showing a high count, which means its migrator is looking for
%   fields the real documents do not have and silently falling through. Those
%   documents are counted in migrated_count today, because nothing errored.
if ~isfield(result.summary, 'unconverted_count'); return; end
fprintf('unconverted (REPORT ONLY): %d document(s) returned unchanged by their migrator\n', ...
    result.summary.unconverted_count);
if result.summary.unconverted_count == 0; return; end
tbl = result.summary.unconverted_by_class;
names = fieldnames(tbl);
counts = zeros(1, numel(names));
for k = 1:numel(names); counts(k) = tbl.(names{k}); end
[counts, order] = sort(counts, 'descend');
fprintf('  by class (deferred-by-design classes are expected here):\n');
for k = 1:min(numel(names), 25)
    fprintf('    %6d  %s\n', counts(k), names{order(k)});
end
end


function notWired = printBatchPasses(result)
%PRINTBATCHPASSES Did the batch post-passes run, and what did each measure?
%
%   DENOMINATOR FIRST, and the denominator here is the LIST OF PASSES ITSELF.
%   Each expected pass prints a line whether or not its report is present, so
%   "the pass ran and changed nothing" and "the pass was never wired into this
%   call site" are different lines rather than the same silence. That
%   distinction is the entire subject of this change: `resolveSessionAnchors`
%   sat unwired for a day and no corpus log said so, because a pass that is not
%   called prints nothing anywhere.
%
%   THIS TABLE IS HAND-KEPT AND CANNOT DISAGREE WITH THE COMPOSED CHAIN.
%   Deriving it inside MATLAB would mean reading this file's own text at run
%   time -- an instrument that measures its own source is worse than the
%   disagreement it prevents. So the disagreement is made UNCOMMITTABLE
%   instead, in BOTH directions, from tools/test_batch_pass_wiring.py (fast
%   gate, under a second, no MATLAB needed):
%
%     * every did2.convert pass routed through runBatchPass in THIS FILE must
%       appear here      -> test_every_pass_is_printed_by_the_discovery_run
%     * every row here must BE a runBatchPass call in THIS FILE, same report
%       field and same function name, with no extra rows
%                        -> test_the_printed_table_is_exactly_the_composed_chain
%     * the printed headline must be `size(expected, 1)`, never a literal
%                        -> test_the_printed_pass_count_is_derived_from_the_table
%
%   The count below is derived from the table, the table is pinned to the
%   chain, and the pair cannot drift without a red gate. It printed
%   "7 expected" while this file composed 9 for as long as only the first of
%   those three checks existed.
expected = { ...
    'deferred_bath_resolution',  'did2.convert.resolveDeferredBaths'; ...
    'region_part_resolution',   'did2.convert.resolveRegionParts'; ...
    'openminds_citations',      'did2.convert.resolveOpenmindsCitations'; ...
    'dataset_entity_resolution', 'did2.convert.resolveDatasetEntities'; ...
    'epoch_mint',               'did2.convert.epochMint'; ...
    'epoch_probemap_fold',      'did2.convert.resolveEpochProbemap'; ...
    'response_parameters_fold', 'did2.convert.resolveResponseParameters'; ...
    'generic_file_fold',        'did2.convert.foldGenericFiles'; ...
    'image_label_consumption',  'did2.convert.consumeImageLabels'; ...
    'valid_interval_decompose', 'did2.convert.resolveValidIntervals'; ...
    'clock_alignment_fold',     'did2.convert.resolveClockAlignment'; ...
    'calculation_time_fold',    'did2.convert.resolveCalculationTimes'; ...
    'unnamed_entity_carry',     'did2.convert.carryUnnamedEntities'};
fprintf('\n--- batch post-passes (%d expected) ---\n', size(expected, 1));
notWired = {};   % the passes with no report on the result (the caller fails a v2 run on any)
for k = 1:size(expected, 1)
    field = expected{k, 1};
    name  = expected{k, 2};
    if ~isfield(result, field)
        fprintf('  %-34s NOT WIRED INTO THIS RUN (no `%s` on the result)\n', ...
            name, field);
        notWired{end+1} = name; %#ok<AGROW>
        continue;
    end
    rep = result.(field);
    if isfield(rep, 'pass_failed') && ~isempty(rep.pass_failed)
        fprintf('  %-34s *** FAILED: %s\n', name, rep.pass_failed);
        continue;
    end
    if isfield(rep, 'ran') && ~rep.ran
        fprintf(['  %-34s did not run (non-V_eta target, or an empty ' ...
                 'batch)\n'], name);
        continue;
    end
    switch field
        case 'region_part_resolution'
            % the denominators first: documents inspected, then the
            % region-part documents and side observations among them
            fprintf(['  %-34s inspected %d doc(s), %d unreadable; %d ' ...
                     'region-part document(s), %d part(s); %d side ' ...
                     'observation(s) (+ %d with no manipulation, left)\n'], name, ...
                numGet(rep, 'documents_inspected'), ...
                numGet(rep, 'documents_unreadable'), ...
                numGet(rep, 'region_part_documents_seen'), ...
                numGet(rep, 'parts_seen'), ...
                numGet(rep, 'side_observations_seen'), ...
                numGet(rep, 'side_observations_not_co_anchored'));
            fprintf(['      merge: %d duplicate id(s), %d copy(ies) dropped, ' ...
                     '%d still differing (kept the earliest source''s)\n'], ...
                numGet(rep, 'duplicate_ids'), ...
                numGet(rep, 'duplicate_copies_dropped'), ...
                numGet(rep, 'duplicate_copies_differing'));
            % [side said about its region] (2026-11-25): no side another
            % document gives is attached; of them, those whose subject has
            % exactly one unsided part (the case the old rule attached)
            fprintf(['      sides: %d not attached (of the %d side observation(s)); ' ...
                     '%d of them about a subject with exactly one unsided part\n'], ...
                numGet(rep, 'sides_not_attached'), ...
                numGet(rep, 'side_observations_seen'), ...
                numGet(rep, 'sides_not_attached_subject_has_one_unsided_part'));
        case 'deferred_bath_resolution'
            % THE DENOMINATOR IS `quarantine_inspected`, and the pair to read
            % is it beside `deferred_baths_seen`. 0 baths seen out of a large
            % quarantine means this corpus deferred none -- a fact about the
            % input. 0 seen out of 0 means there was no quarantine at all.
            % Those printed identically until 2026-08-11, along with "every
            % bath resolved" and "every bath failed", because the per-bath
            % handler was a bare `catch` with a two-line comment for a body.
            fprintf(['  %-34s %d quarantine entr(ies) inspected, %d ' ...
                     'deferred bath(s) seen\n'], name, ...
                numGet(rep, 'quarantine_inspected'), ...
                numGet(rep, 'deferred_baths_seen'));
            fprintf(['      index: %d migrated doc(s) read -> %d element(s), ' ...
                     '%d lineage edge(s); %d unreadable\n'], ...
                numGet(rep, 'migrated_indexed'), ...
                numGet(rep, 'elements_indexed'), ...
                numGet(rep, 'lineage_edges_indexed'), ...
                numGet(rep, 'index_documents_unreadable'));
            fprintf(['      resolved %d bath(s) -> %d assembled body(ies) -> ' ...
                     '%d document(s) appended, %d quarantined on ' ...
                     're-validation; quarantine %d -> %d\n'], ...
                numGet(rep, 'baths_resolved'), ...
                numGet(rep, 'bodies_assembled'), ...
                numGet(rep, 'documents_appended'), ...
                numGet(rep, 'assembled_bodies_quarantined'), ...
                numGet(rep, 'quarantine_before'), ...
                numGet(rep, 'quarantine_after'));
            % WHERE THE RESOLVED BATHS END UP: did2.convert.epochMint, which
            % runs next, re-points each one's documents at its epoch's time
            % or, when the epoch holds no one time on the bath's clock,
            % drops them and carries the stimulus_bath whole as v1
            % (carry-157, [a bath on an epoch names the epoch's time on its
            % clock]). "resolved" alone read as landed (Dab, DID-matlab
            % corpus run 50704017720: 353 resolved, all 353 then carried)
            em = [];
            if isfield(result, 'epoch_mint'); em = result.epoch_mint; end
            fprintf(['      of the %d resolved, by did2.convert.epochMint: %d on ' ...
                     'their epoch''s time (stay v2), %d carried as v1: the epoch ' ...
                     'holds no one time on the bath''s clock (carry-157), %d ' ...
                     'refused, %d waiting for the epoch time resolveEpochProbemap ' ...
                     'mints from the ingested archive\n'], ...
                numGet(rep, 'baths_resolved'), ...
                numGet(em, 'bath_anchors_on_epoch_time'), ...
                numGet(em, 'bath_anchors_carried_no_epoch_time'), ...
                numGet(em, 'bath_anchors_refused_invalid'), ...
                numGet(em, 'bath_anchors_waiting_for_ingested_times'));
            % the waiting baths, after did2.convert.resolveEpochProbemap
            % (its epoch_probemap_fold report: waitingBaths)
            pf = [];
            if isfield(result, 'epoch_probemap_fold'); pf = result.epoch_probemap_fold; end
            fprintf(['      of the %d waiting, by did2.convert.resolveEpochProbemap: ' ...
                     '%d on their epoch''s time (stay v2), %d carried as v1 ' ...
                     '(carry-157), %d refused; %d epoch time(s) kept for them\n'], ...
                numGet(pf, 'waiting_baths_seen'), ...
                numGet(pf, 'waiting_baths_on_epoch_time'), ...
                numGet(pf, 'waiting_baths_carried_no_epoch_time'), ...
                numGet(pf, 'waiting_baths_refused_invalid'), ...
                numGet(pf, 'epoch_clock_references_named_by_waiting_baths'));
            % [one-reading quick answers] Q2 (Jess Haley, 2026-10-26): a bath
            % whose epoch has no clock record for its stimulator is carried
            % as v1 (carry-157), not anchored on an invented dev_local_time
            fprintf(['      carried %d bath(s) as v1: epoch has no clock ' ...
                     'record (carry-157)\n'], numGet(rep, 'baths_carried_no_clock'));
            % [bath clock from the ingested epoch table] (Jess Haley,
            % 2026-12-18): with no element_epoch, the ingested epoch table
            % of the daq system whose probe map names the stimulator
            fprintf(['      %d resolved bath(s) took their clock from the ingested ' ...
                     'epoch table, %d from the stimulator''s element_epoch\n'], ...
                numGet(rep, 'bath_clocks_from_epochtable'), ...
                numGet(rep, 'bath_clocks_from_element_epoch'));
            fprintf(['      carried %d bath(s) as v1: a mixture row in a unit the ' ...
                     'generic stage does not read, osm or saturation (carry-155)\n'], ...
                     numGet(rep, 'baths_carried_unread_unit'));
            % [bath terms checked, unregistered baths carried] (Jess Haley,
            % 2026-11-30): the pass runs with the term check on
            fprintf(['      carried %d bath(s) as v1: a chemical, unit or location ' ...
                     'term the term registry does not hold\n'], ...
                     numGet(rep, 'baths_carried_unregistered_term'));
            % REFUSALS BY CAUSE, NEVER SUMMED INTO ONE. Only
            % `element-not-in-batch` is the designed best-effort outcome; the
            % other four are defects, and the last one is a defect this pass
            % did not anticipate.
            fprintf(['      refused %d: %d element-not-in-batch (the ' ...
                     'designed case), %d unreadable-body, %d ' ...
                     'no-stimulus_element_id, %d assembly-failed, %d ' ...
                     'UNEXPECTED\n'], ...
                numGet(rep, 'refused_total'), ...
                numGet(rep, 'refused_element_not_in_batch'), ...
                numGet(rep, 'refused_body_unreadable'), ...
                numGet(rep, 'refused_no_stimulus_element_id'), ...
                numGet(rep, 'refused_bath_assembly_failed'), ...
                numGet(rep, 'refused_unexpected_error'));
            if isfield(rep, 'unexpected_error_reasons') ...
                    && ~isempty(rep.unexpected_error_reasons)
                for w = 1:numel(rep.unexpected_error_reasons)
                    fprintf('        UNEXPECTED: %s\n', ...
                        rep.unexpected_error_reasons{w});
                end
            end
            if numGet(rep, 'deferred_baths_seen') == 0
                fprintf(['      (0 deferred baths of %d quarantine entr(ies) ' ...
                         '-- the lines above are VACUOUS, not clean)\n'], ...
                    numGet(rep, 'quarantine_inspected'));
            end
        case 'dataset_entity_resolution'
            fprintf(['  %-34s inspected %d doc(s), %d unreadable; %d ' ...
                     '`dataset` entit(ies) over %d distinct id(s)\n'], name, ...
                numGet(rep, 'documents_inspected'), ...
                numGet(rep, 'documents_unreadable'), ...
                numGet(rep, 'dataset_entities_seen'), ...
                numGet(rep, 'distinct_dataset_ids'));
            % THE TWO DELETION REASONS, ON SEPARATE LINES AND NEVER ADDED UP.
            % A dedup keeps the content under the same base.id; a discarded
            % membership edge is a `session -part_of-> dataset` statement that
            % no longer exists anywhere. One total would let the second hide
            % inside the first.
            fprintf(['      dedup: %d poorer duplicate(s) dropped (%d of them ' ...
                     'a TIE, kept by file order alone)\n'], ...
                numGet(rep, 'duplicates_dropped_poorer_richness'), ...
                numGet(rep, 'duplicate_ties_incumbent_kept'));
            fprintf(['      membership edges: %d seen -> %d kept, %d kept ' ...
                     '(child in ANOTHER SHARD, of %d context session id(s)), ' ...
                     '%d dropped (child absent from batch), %d dropped (no ' ...
                     'child edge at all)\n'], ...
                numGet(rep, 'membership_relations_seen'), ...
                numGet(rep, 'membership_kept_child_present'), ...
                numGet(rep, 'membership_kept_child_in_another_shard'), ...
                numGet(rep, 'context_ids'), ...
                numGet(rep, 'membership_dropped_child_absent'), ...
                numGet(rep, 'membership_dropped_no_child_edge'));
            fprintf(['      dataset''s own session: %d session entit(ies) ' ...
                     'under a dataset id dropped; %d reference(s) became the ' ...
                     'dataset''s local_identifier, %d CONFLICT(S) kept the ' ...
                     'dataset''s own\n'], ...
                numGet(rep, 'session_entities_dropped_dataset_id'), ...
                numGet(rep, 'dataset_local_identifier_from_session'), ...
                numGet(rep, 'dataset_local_identifier_conflicts'));
            % THE ARITHMETIC CHECK. `documents_removed` is read off the keep
            % mask, not off the reasons, so a removal with no stated cause
            % shows up here instead of being reconciled away.
            fprintf(['      migrated %d -> %d; %d document(s) removed, %d of ' ...
                     'them UNATTRIBUTED (must be 0)\n'], ...
                numGet(rep, 'migrated_before'), ...
                numGet(rep, 'migrated_after'), ...
                numGet(rep, 'documents_removed'), ...
                numGet(rep, 'documents_removed_unattributed'));
            if numGet(rep, 'documents_unreadable') > 0
                % The prune decides on ABSENCE from an index built by reading
                % base.id, so an unreadable document is a hole in that index.
                fprintf(['      (%d unreadable document(s): ' ...
                         '`child absent from batch` is an UPPER BOUND this ' ...
                         'run, not a measurement)\n'], ...
                    numGet(rep, 'documents_unreadable'));
            end
            if numGet(rep, 'dataset_entities_seen') == 0 ...
                    && numGet(rep, 'membership_relations_seen') == 0
                fprintf(['      (0 dataset entities and 0 membership edges ' ...
                         'of %d document(s) -- nothing for this pass to do ' ...
                         'here, which is not the same as nothing to do)\n'], ...
                    numGet(rep, 'documents_inspected'));
            end
        case 'epoch_mint'
            fprintf(['  %-34s inspected %d doc(s), %d unreadable; %d session ' ...
                     'doc(s)\n'], name, numGet(rep, 'documents_inspected'), ...
                numGet(rep, 'documents_unreadable'), ...
                numGet(rep, 'session_documents_seen'));
            fprintf(['      epochs: %d minted, %d already present; %d distinct ' ...
                     '(session,id) pair(s) vs %d distinct id string(s) ' ...
                     '[fusion avoided: %d]\n'], ...
                numGet(rep, 'epochs_minted'), ...
                numGet(rep, 'epochs_found_existing'), ...
                numGet(rep, 'distinct_session_epoch_pairs'), ...
                numGet(rep, 'distinct_epoch_id_strings'), ...
                numGet(rep, 'pairs_minus_strings'));
            fprintf(['      refused: %d synthetic, %d no-session-id, %d ' ...
                     'no-session-doc, %d ambiguous-session; %d quarantined\n'], ...
                numGet(rep, 'skipped_synthetic'), ...
                numGet(rep, 'skipped_no_session_id'), ...
                numGet(rep, 'skipped_no_session_document'), ...
                numGet(rep, 'skipped_ambiguous_session'), ...
                numGet(rep, 'mint_quarantined'));
            fprintf('      method_parameters: %d seen, %d edge(s) filled, %d unresolved\n', ...
                numGet(rep, 'method_parameters_seen'), ...
                numGet(rep, 'method_parameters_edges_filled'), ...
                numGet(rep, 'method_parameters_unresolved'));
        case 'epoch_probemap_fold'
            fprintf('  %-34s inspected %d doc(s), %d unreadable\n', name, ...
                numGet(rep, 'documents_inspected'), ...
                numGet(rep, 'documents_unreadable'));
            % DENOMINATORS FIRST. `epochfiles_ingested_seen` gates everything
            % below it: 0 seen is a corpus with no ingested epochs (a fact about
            % the SAMPLE), and `probe_rows_total` is the fan-out denominator.
            fprintf(['      %d epochfiles_ingested seen; %d refused (no epoch ' ...
                     'doc); %d probe row(s) total\n'], ...
                numGet(rep, 'epochfiles_ingested_seen'), ...
                numGet(rep, 'refused_no_epoch'), ...
                numGet(rep, 'probe_rows_total'));
            % THE ROW PARTITION, never summed into probe_rows_total silently:
            % probe_rows_total = (rows that emitted) + no-subjectstring +
            % no-subject + unresolved-modality + image-deferred + stimulator.
            fprintf(['      rows: %d no-subjectstring, %d unresolved-subject, ' ...
                     '%d unresolved-modality, %d image-deferred, %d stimulator\n'], ...
                numGet(rep, 'rows_no_subjectstring'), ...
                numGet(rep, 'refused_no_subject'), ...
                numGet(rep, 'rows_unresolved_modality'), ...
                numGet(rep, 'rows_image_deferred'), ...
                numGet(rep, 'rows_stimulator'));
            fprintf(['      emitted %d observation(s) + %d manipulation(s) ' ...
                     '(%d instrument-resolved, %d instrument-omitted); %d ' ...
                     'epoch anchor(s) minted; %d quarantined\n'], ...
                numGet(rep, 'observations_emitted'), ...
                numGet(rep, 'manipulations_emitted'), ...
                numGet(rep, 'instrument_resolved'), ...
                numGet(rep, 'instrument_omitted'), ...
                numGet(rep, 'epoch_anchors_minted'), ...
                numGet(rep, 'fold_quarantined'));
            % [stimulator manipulation dropped]: rows_stimulator is the
            % denominator of these four
            fprintf(['      stimulator rows: %d with no manipulation (wiring and ' ...
                     'element hold them); manipulation kept for %d with no wiring, ' ...
                     '%d naming another subject; %d with no ' ...
                     'manipulation (v1 epochfiles_ingested carried whole), %d ' ...
                     'withheld (manifest failed validation)\n'], ...
                numGet(rep, 'stimulator_manipulations_not_written'), ...
                numGet(rep, 'stimulator_manipulations_kept_no_wiring'), ...
                numGet(rep, 'stimulator_manipulations_kept_other_subject'), ...
                numGet(rep, 'stimulator_manipulations_not_written_row_carried'), ...
                numGet(rep, 'stimulator_manipulations_withheld_manifest_kept'));
            % THE #30 REPLACEMENT, on its own line. A retirement happens only
            % where EXACTLY ONE #30 obs names the probe AND a replacement
            % survived validation; `retire_skipped_ambiguous` is the patch/sharp
            % two-observation case, kept rather than risked.
            % 2026-10-21 (Jess Haley): the epoch's files are the recording
            % observations' data bodies. BY LOCATION = NAMED, NOT CHECKED: the
            % corpus zips carry document JSON only, so every by-location file
            % is "named but absent" here. That is a KNOWN PROPERTY OF THE TEST
            % DATA, declared on this line, not a failure.
            fprintf(['      file bodies: %d epoch(s) with observations -> %d ' ...
                     'from ingested archives (%d body(ies), %d member(s) as ' ...
                     'attached), %d by location (%d body(ies), files NAMED; ' ...
                     'presence not checked -- the test corpora ship document ' ...
                     'JSON only, a known property of the test data, not a ' ...
                     'failure), %d with no file named; %d owner link(s); %d ' ...
                     'build-refused; %d quarantined; %d `observes` retired\n'], ...
                numGet(rep, 'epochs_with_observations'), ...
                numGet(rep, 'epochs_from_archive'), ...
                numGet(rep, 'bodies_from_archive'), ...
                numGet(rep, 'archive_members_carried'), ...
                numGet(rep, 'epochs_by_location'), ...
                numGet(rep, 'bodies_by_location'), ...
                numGet(rep, 'epochs_no_file_named'), ...
                numGet(rep, 'body_owner_links'), ...
                numGet(rep, 'body_build_refused'), ...
                numGet(rep, 'bodies_quarantined'), ...
                numGet(rep, 'observes_retired'));
            if isfield(rep, 'body_build_first_error') && ~isempty(rep.body_build_first_error)
                fprintf('      first body build error: %s\n', rep.body_build_first_error);
            end
            % [a file takes its rig file kind's format] (Jess Haley,
            % 2026-12-27): the files by location, denominator first
            fprintf(['      epoch file formats: %d file(s) by location inspected; %d in ' ...
                     'their rig file kind''s format; not placed under one kind (extension ' ...
                     'guess kept, listed as epoch_file_kind_not_placed): %d with no rig ' ...
                     'kinds, %d matching no kind, %d matching several\n'], ...
                numGet(rep, 'epoch_files_inspected'), ...
                numGet(rep, 'epoch_files_format_of_kind'), ...
                numGet(rep, 'epoch_files_no_rig_kinds'), ...
                numGet(rep, 'epoch_files_no_kind_matched'), ...
                numGet(rep, 'epoch_files_several_kinds'));
            fprintf(['      #30 replace: %d retired, %d anchor(s) removed, %d ' ...
                     'skipped-ambiguous, %d no-match\n'], ...
                numGet(rep, 'session30_observations_retired'), ...
                numGet(rep, 'session30_anchors_removed'), ...
                numGet(rep, 'retire_skipped_ambiguous'), ...
                numGet(rep, 'retire_no_match'));
            % 2026-10-21 (Jess Haley, "a"): spike trains, v1 archive retirement
            % and pyraview levels. Each line states what it inspected first.
            fprintf(['      spike trains: %d spikes element_epoch(s) seen -> %d ' ...
                     'observation(s) emitted (%d instrument-resolved), %d ' ...
                     'body(ies) (%d quarantined); %d no epoch, %d no .vhsb file\n'], ...
                numGet(rep, 'spike_epochs_seen'), ...
                numGet(rep, 'spike_trains_emitted'), ...
                numGet(rep, 'spike_instrument_resolved'), ...
                numGet(rep, 'spike_bodies'), ...
                numGet(rep, 'spike_bodies_quarantined'), ...
                numGet(rep, 'spike_refused_no_epoch'), ...
                numGet(rep, 'spike_epochs_no_file'));
            fprintf(['      v1 ingested archives: %d inspected -> %d retired, ' ...
                     '%d kept with unowned files (%d file(s) unowned), %d kept ' ...
                     'because referenced (%d dangling reference(s) found)\n'], ...
                numGet(rep, 'archive_docs_inspected'), ...
                numGet(rep, 'archive_docs_retired'), ...
                numGet(rep, 'archive_docs_kept_unowned_files'), ...
                numGet(rep, 'archive_files_unowned'), ...
                numGet(rep, 'archive_kept_referenced'), ...
                numGet(rep, 'archive_dangling_references'));
            % [stimulus log owned by its presentation] (Jess Haley, 2026-11-19);
            % [an unmatched stimulus log is carried as v1] (2026-12-26)
            fprintf(['      stimulus-log archives: %d seen -> %d to their presentation; kept: ' ...
                     '%d no presentation (carry-222), %d several presentations, ' ...
                     '%d no epoch, %d no system, %d clock, ' ...
                     '%d not built; %d quarantined; %d body(ies), %d clock ' ...
                     'reference(s) emitted\n'], ...
                numGet(rep, 'stimulus_log_archives_seen'), ...
                numGet(rep, 'stimulus_log_to_presentation'), ...
                numGet(rep, 'stimulus_log_kept_no_presentation'), ...
                numGet(rep, 'stimulus_log_kept_several_presentations'), ...
                numGet(rep, 'stimulus_log_kept_no_epoch'), ...
                numGet(rep, 'stimulus_log_kept_no_system'), ...
                numGet(rep, 'stimulus_log_kept_clock'), ...
                numGet(rep, 'stimulus_log_kept_not_built'), ...
                numGet(rep, 'stimulus_log_quarantined'), ...
                numGet(rep, 'stimulus_log_bodies'), ...
                numGet(rep, 'stimulus_log_clock_references_emitted'));
            fprintf(['      epoch clocks from ingested archives: %d epochtable(s) read, ' ...
                     '%d clock(s) stated (%d no time, %d refused) -> %d time ' ...
                     'reference(s) minted, %d emitted; %d archive(s) kept ' ...
                     'because a clock was not carried\n'], ...
                numGet(rep, 'epoch_clock_archives_read'), ...
                numGet(rep, 'epoch_clocks_stated'), ...
                numGet(rep, 'epoch_clocks_no_time'), ...
                numGet(rep, 'epoch_clocks_refused'), ...
                numGet(rep, 'epoch_clock_references_minted'), ...
                numGet(rep, 'epoch_clock_references_emitted'), ...
                numGet(rep, 'archive_kept_clock_not_carried'));
            % [ingested stimulus file is a body of the presentation] (Jess
            % Haley, 2026-10-26): NDI's second pass folds these, so this pass
            % carries every one as v1 (DID-matlab #536: the line used to read
            % the five counters of the removed fold and printed NaN for each)
            fprintf(['      v1 metadata archives: %d inspected -> %d carried as ' ...
                     'v1 for NDI''s second pass\n'], ...
                numGet(rep, 'metadata_archives_inspected'), ...
                numGet(rep, 'metadata_archives_carried_for_ndi'));
            fprintf(['      pyraview: %d observation(s) seen -> %d retired, %d ' ...
                     'level body(ies) re-pointed to the recording observation; ' ...
                     '%d kept (no recording observation), %d kept (referenced), ' ...
                     '%d re-point quarantined\n'], ...
                numGet(rep, 'pyraview_observations_seen'), ...
                numGet(rep, 'pyraview_observations_retired'), ...
                numGet(rep, 'pyraview_levels_repointed'), ...
                numGet(rep, 'pyraview_kept_no_recording_observation'), ...
                numGet(rep, 'pyraview_kept_referenced'), ...
                numGet(rep, 'pyraview_repoint_quarantined'));
            fprintf(['      pyraview fold (schema form): %d data type(s) placed ' ...
                     'on a recording observation, %d kept (data type conflict); ' ...
                     'anchor: %d equal to the epoch (dropped), %d differs (start ' ...
                     'on the time key), %d not comparable (start on the time ' ...
                     'key), %d kept (start conflict)\n'], ...
                numGet(rep, 'pyraview_data_type_moved'), ...
                numGet(rep, 'pyraview_kept_data_type_conflict'), ...
                numGet(rep, 'pyraview_anchor_equal_epoch_dropped'), ...
                numGet(rep, 'pyraview_anchor_to_time_key'), ...
                numGet(rep, 'pyraview_anchor_not_comparable_to_time_key'), ...
                numGet(rep, 'pyraview_kept_start_conflict'));
            fprintf(['      sorter input: %d sorter calculation(s) seen -> %d ' ...
                     'linked to the electrode''s recording observations (%d ' ...
                     'input_id edge(s)), %d fell back to the electrode entity, ' ...
                     '%d link quarantined\n'], ...
                numGet(rep, 'sorter_calculations_seen'), ...
                numGet(rep, 'sorter_inputs_linked'), ...
                numGet(rep, 'sorter_input_edges'), ...
                numGet(rep, 'sorter_input_fallback_entity'), ...
                numGet(rep, 'sorter_link_quarantined'));
            if numGet(rep, 'epochfiles_ingested_seen') == 0
                fprintf(['      (0 epochfiles_ingested -- the lines above are ' ...
                         'VACUOUS, not clean)\n']);
            end
        case 'response_parameters_fold'
            fprintf('  %-34s inspected %d doc(s), %d unreadable\n', name, ...
                numGet(rep, 'documents_inspected'), ...
                numGet(rep, 'documents_unreadable'));
            % THE TWO NUMBERS THAT MUST BE READ TOGETHER. `leaves_seen: 0` on
            % its own is "nothing to inline"; `leaves_seen: 0` beside a non-zero
            % `suppressed_responses_seen` is "pass 1's epoch gate is still shut
            % and #60 is what opens it". They used to be one silence.
            fprintf(['      leaves: %d seen (%d with the edge, %d without); ' ...
                     '%d v1 response(s) STILL SUPPRESSED by the epoch gate\n'], ...
                numGet(rep, 'leaves_seen'), numGet(rep, 'leaves_with_edge'), ...
                numGet(rep, 'leaves_without_edge'), ...
                numGet(rep, 'suppressed_responses_seen'));
            % `methods_minted` replaces `inlined` (resolveResponseParameters)
            fprintf(['      methods minted %d (%d field value(s) copied); ' ...
                     'harmonic %d checked, %d uncheckable; %d quarantined\n'], ...
                numGet(rep, 'methods_minted'), numGet(rep, 'fields_copied'), ...
                numGet(rep, 'harmonic_checked'), ...
                numGet(rep, 'harmonic_uncheckable'), ...
                numGet(rep, 'fold_quarantined'));
            fprintf(['      refused %d: %d not-in-batch, %d ambiguous, %d ' ...
                     'wrong-class, %d no-fields, %d inline-present, %d ' ...
                     'harmonic-mismatch, %d unknown-setting\n'], ...
                numGet(rep, 'refused_total'), ...
                numGet(rep, 'refused_not_in_batch'), ...
                numGet(rep, 'refused_ambiguous'), ...
                numGet(rep, 'refused_wrong_class'), ...
                numGet(rep, 'refused_no_fields'), ...
                numGet(rep, 'refused_inline_present'), ...
                numGet(rep, 'refused_harmonic_mismatch'), ...
                numGet(rep, 'refused_unknown_setting'));
            % THE VERIFY-BEFORE-DELETE EVIDENCE, printed every run for the same
            % reason the anchor fold prints its refusals: the plan requires this
            % measurement before the parameters documents may go, and it
            % belongs in the log rather than in an artifact somebody must still
            % have. It is EVIDENCE, never authorisation -- the corpora are a
            % sample.
            fprintf(['      parameters documents: %d seen, %d still ' ...
                     'referenced (KEPT), %d unreferenced (eligible); %d ' ...
                     'deleted (per-document, only what this run proved ' ...
                     'unreferenced)\n'], ...
                numGet(rep, 'parameters_documents_seen'), ...
                numGet(rep, 'parameters_documents_referenced_after'), ...
                numGet(rep, 'parameters_documents_unreferenced_after'), ...
                numGet(rep, 'parameters_documents_deleted'));
            % [orphaned response settings are an accepted loss] (Jess Haley,
            % 2026-11-12): the whole-batch round trip counts the dropped ones
            % as NOT MIGRATED BY A DECISION
            fprintf(['      orphaned parameters documents: %d seen -> %d not ' ...
                     'migrated (identical used twin; accepted loss), %d ' ...
                     'converted (no identical used twin)\n'], ...
                numGet(rep, 'orphans_seen'), ...
                numGet(rep, 'orphans_dropped_identical_twin'), ...
                numGet(rep, 'orphans_kept_no_identical_twin'));
        case 'openminds_citations'
            fprintf(['  %-34s inspected %d doc(s), %d unreadable; %d ' ...
                     'openminds doc(s) in %d component(s)\n'], name, ...
                numGet(rep, 'documents_inspected'), ...
                numGet(rep, 'documents_unreadable'), ...
                numGet(rep, 'openminds_documents_seen'), ...
                numGet(rep, 'openminds_components_seen'));
            % THE ALL-OR-NONE DECISION, ONE LINE, WITH ITS THREE OUTCOMES KEPT
            % APART. planned == consumed + withheld + reverted; a non-zero
            % `withheld` is the ORPHAN GUARD refusing, and it is a finding, not
            % a passthrough statistic. `components_without_dataset_version` is
            % the strain family and anything else with no citation root -- it
            % is left untouched by design, not skipped by accident.
            fprintf(['      roots: %d DatasetVersion(s), %d superseded by a ' ...
                     'newer one; %d component(s) with no DatasetVersion ' ...
                     '(left untouched)\n'], ...
                numGet(rep, 'dataset_versions_seen'), ...
                numGet(rep, 'dataset_versions_superseded_by_newer'), ...
                numGet(rep, 'components_without_dataset_version'));
            fprintf(['      decision: %d planned -> %d consumed, %d WITHHELD ' ...
                     '(orphan guard), %d reverted on validation; %d source ' ...
                     'doc(s) consumed, %d body(ies) quarantined\n'], ...
                numGet(rep, 'components_planned'), ...
                numGet(rep, 'components_consumed'), ...
                numGet(rep, 'components_withheld'), ...
                numGet(rep, 'components_reverted_on_validation'), ...
                numGet(rep, 'documents_consumed'), ...
                numGet(rep, 'bodies_quarantined'));
            % [metadata editor graph compared with its form] (Jess Haley,
            % 2026-11-20): the forms read from pass 1, and what became of a
            % graph beside its form
            fprintf(['      forms: %d metadata_editor form(s) in %d source_outputs ' ...
                     'row(s) (%d carried as v1); %d component(s) compared with ' ...
                     'their form -> %d DROPPED as derived (%d doc(s)), %d carried ' ...
                     'as v1 differing (carry-174); %d component(s) with no form\n'], ...
                numGet(rep, 'forms_seen'), numGet(rep, 'source_outputs_read'), ...
                numGet(rep, 'forms_carried_as_v1'), ...
                numGet(rep, 'components_compared_with_form'), ...
                numGet(rep, 'components_dropped_as_derived'), ...
                numGet(rep, 'graph_documents_dropped_as_derived'), ...
                numGet(rep, 'components_withheld_differing_from_form'), ...
                numGet(rep, 'components_without_form'));
            % [several metadata forms are malformed] (Jess Haley, 2026-11-25)
            fprintf(['      MALFORMED: %d dataset(s) with several metadata_editor ' ...
                     'forms (%d form(s), all carried as v1); %d graph component(s) ' ...
                     'carried with them (%d doc(s))\n'], ...
                numGet(rep, 'datasets_with_several_forms'), ...
                numGet(rep, 'forms_in_datasets_with_several_forms'), ...
                numGet(rep, 'components_withheld_several_forms_malformed'), ...
                numGet(rep, 'graph_documents_carried_malformed'));
            if isfield(rep, 'malformed_datasets') && ~isempty(rep.malformed_datasets)
                for w = 1:numel(rep.malformed_datasets)
                    fprintf('        MALFORMED: %s\n', rep.malformed_datasets{w});
                end
            end
            if isfield(rep, 'withheld_reasons') && ~isempty(rep.withheld_reasons)
                for w = 1:numel(rep.withheld_reasons)
                    fprintf('        WITHHELD: %s\n', rep.withheld_reasons{w});
                end
            end
            fprintf(['      emitted: %d dataset, %d person (%d id-preserved), ' ...
                     '%d organization (%d id-preserved), %d funding, ' ...
                     '%d publication, %d web_resource, %d relation(s); ' ...
                     '%d document(s) appended\n'], ...
                numGet(rep, 'datasets_emitted'), ...
                numGet(rep, 'persons_emitted'), ...
                numGet(rep, 'persons_id_preserved'), ...
                numGet(rep, 'organizations_emitted'), ...
                numGet(rep, 'organizations_id_preserved'), ...
                numGet(rep, 'funding_emitted'), ...
                numGet(rep, 'publications_emitted'), ...
                numGet(rep, 'web_resources_emitted'), ...
                numGet(rep, 'relations_emitted'), ...
                numGet(rep, 'documents_appended'));
            % THE BIMODAL FIELD, SPLIT. A single total would hide which shape
            % `fullDocumentation` arrived in, and the two are read differently.
            fprintf(['      fullDocumentation: %d from a WebResource IRI, ' ...
                     '%d from a DOI identifier; %d publication(s) skipped ' ...
                     'for having no DOI; %d empty funding slot(s) skipped\n'], ...
                numGet(rep, 'web_resources_from_iri'), ...
                numGet(rep, 'web_resources_from_doi'), ...
                numGet(rep, 'publications_without_doi_skipped'), ...
                numGet(rep, 'funding_slots_empty_skipped'));
            % CONSUMED WITH NOWHERE TO PUT IT. Real loss, with a number on it
            % rather than a shrug. Author ORDER survives as `order`; the
            % role does not, because `person` has no role field.
            fprintf(['      consumed without a home: %d Contribution role ' ...
                     'doc(s), %d SemanticDataType, %d technique; %d second-' ...
                     'or-later affiliation(s) dropped. experimental_approach: ' ...
                     '%d term(s) emitted\n'], ...
                numGet(rep, 'contribution_documents_consumed_without_a_home'), ...
                numGet(rep, 'data_type_documents_consumed_without_a_home'), ...
                numGet(rep, 'technique_documents_consumed_without_a_home'), ...
                numGet(rep, 'affiliations_beyond_first_dropped'), ...
                numGet(rep, 'experimental_approach_terms_emitted'));
        case 'valid_interval_decompose'
            fprintf(['  %-34s inspected %d doc(s), %d unreadable; %d ' ...
                     'valid_interval source(s), %d epoch document(s) to ' ...
                     'anchor to\n'], name, ...
                numGet(rep, 'documents_inspected'), ...
                numGet(rep, 'documents_unreadable'), ...
                numGet(rep, 'sources_seen'), ...
                numGet(rep, 'epoch_documents_seen'));
            % `sources_seen` AT 0 IS THE EXPECTED READING and is not evidence
            % about the decompose: markgarbage is opt-in and no tested corpus
            % has ever held one of these. It IS evidence about hazard 1 --
            % 0 sources must produce 0 statements, because absence means "all
            % of this is good data" and must keep meaning that.
            fprintf(['      %d interval(s) seen -> %d decomposed; %d ' ...
                     'statement(s) + %d reference(s) emitted; %d split-anchor ' ...
                     'interval(s)\n'], ...
                numGet(rep, 'intervals_seen'), ...
                numGet(rep, 'intervals_decomposed'), ...
                numGet(rep, 'statements_emitted'), ...
                numGet(rep, 'references_emitted'), ...
                numGet(rep, 'split_anchor_intervals'));
            % THE DELETION GATE, printed as a gate and not as a statistic. The
            % `valid_interval` tombstone may be retired only when every source
            % is fully decomposed and refused_total is 0 -- verify before
            % delete, the epochfiles_ingested rule.
            fprintf(['      deletion gate: %d source(s) FULLY decomposed, ' ...
                     '%d partly, refused_total %d\n'], ...
                numGet(rep, 'sources_fully_decomposed'), ...
                numGet(rep, 'sources_partly_decomposed'), ...
                numGet(rep, 'refused_total'));
            fprintf(['      refused: %d no element_id, %d no intervals, ' ...
                     '%d no anchor block, %d no epoch string, %d no epoch ' ...
                     'document, %d ambiguous epoch, %d no clock, %d ' ...
                     'non-finite times, %d negative extent\n'], ...
                numGet(rep, 'refused_no_element_id'), ...
                numGet(rep, 'refused_no_intervals'), ...
                numGet(rep, 'refused_no_anchor_block'), ...
                numGet(rep, 'refused_no_epoch_string'), ...
                numGet(rep, 'refused_no_epoch_document'), ...
                numGet(rep, 'refused_ambiguous_epoch'), ...
                numGet(rep, 'refused_no_clock'), ...
                numGet(rep, 'refused_non_finite_times'), ...
                numGet(rep, 'refused_negative_extent'));
            % HAZARD 3, REPORT-ONLY. `inheritance_candidates` is how many
            % subjects hold a `derived_from` edge to an element this pass wrote
            % statements for -- the population NDI's `underlying_element`
            % fallback serves. NOTHING is emitted for them; the team has not
            % decided between re-deriving and materialising, and this number is
            % so the decision has a size attached.
            fprintf(['      OPEN (not decided): %d inheritance candidate(s) ' ...
                     '(derived_from an element with statements); %d source(s) ' ...
                     'carried an `app` block that stays on the source; %d ' ...
                     'staged ontology node(s)\n'], ...
                numGet(rep, 'inheritance_candidates'), ...
                numGet(rep, 'sources_with_app_block'), ...
                numGet(rep, 'staged_ontology_nodes'));
            fprintf(['      %d reference(s) quarantined, %d statement(s) ' ...
                     'quarantined, %d statement(s) WITHHELD for a lost ' ...
                     'anchor; %d document(s) appended\n'], ...
                numGet(rep, 'references_quarantined'), ...
                numGet(rep, 'statements_quarantined'), ...
                numGet(rep, 'statements_withheld_lost_anchor'), ...
                numGet(rep, 'documents_appended'));
        case 'clock_alignment_fold'
            fprintf(['  %-34s inspected %d doc(s), %d unreadable; %d ' ...
                     'syncgraph(s) seen -> %d policy(ies) folded, %d refused\n'], ...
                name, ...
                numGet(rep, 'documents_inspected'), ...
                numGet(rep, 'documents_unreadable'), ...
                numGet(rep, 'syncgraphs_seen'), ...
                numGet(rep, 'policies_folded'), ...
                numGet(rep, 'refused_total'));
            % THE DEVICE-PAIR ARM. The denominator is `syncrules_seen` (every
            % syncrule pass 1 left), split into filefind, the channel rules
            % (commonTriggersOverlappingEpochs, randomPulses) and the rest.
            % `syncrule_not_device_pair` replaces `syncrule_not_filefind`, and
            % a fold writes no acquisition_channels (ad8a6ce8)
            fprintf(['      syncrule: %d seen (%d filefind, %d channel rule, ' ...
                     '%d not a device pair)\n'], ...
                numGet(rep, 'syncrules_seen'), ...
                numGet(rep, 'syncrule_filefind_seen'), ...
                numGet(rep, 'syncrule_channel_rule_seen'), ...
                numGet(rep, 'syncrule_not_device_pair'));
            % [a clock fact has one home] (DID-matlab #707): the clock
            % alignments a shared recording file relation states leave
            fprintf(['      clock alignments: %d seen; %d shared recording file ' ...
                     '-> NOT MIGRATED, %d shared file but not the identity ' ...
                     '(kept), %d device relation not in the batch (kept)\n'], ...
                numGet(rep, 'clock_alignments_seen'), ...
                numGet(rep, 'clock_alignments_shared_file_not_migrated'), ...
                numGet(rep, 'clock_alignments_shared_file_kept_not_identity'), ...
                numGet(rep, 'clock_alignments_relation_not_found'));
            % [a measured alignment is stored in one direction]
            fprintf(['      measured alignments: %d synchronization file; %d ' ...
                     'reverse(s) -> NOT MIGRATED (exact inverse of the forward), ' ...
                     '%d reverse(s) kept (no forward, or not its inverse)\n'], ...
                numGet(rep, 'clock_alignments_sync_file_seen'), ...
                numGet(rep, 'clock_alignments_reverse_not_migrated'), ...
                numGet(rep, 'clock_alignments_reverse_kept'));
            fprintf(['      device pair: %d FOLDED -> %d software appended, ' ...
                     '%d rig relation(s) appended; ' ...
                     '%d fold(s) quarantined (rule kept)\n'], ...
                numGet(rep, 'syncrule_configurations_folded'), ...
                numGet(rep, 'syncrule_software_emitted'), ...
                numGet(rep, 'syncrule_rig_relations_emitted'), ...
                numGet(rep, 'syncrule_fold_quarantined'));
            fprintf(['      device pair refused %d: %d no session, %d no ' ...
                     'system name, %d name matches NO system (%d name(s)), ' ...
                     '%d name matches SEVERAL (%d name(s)), %d no device ' ...
                     '(%d name(s)), %d migrator declined\n'], ...
                numGet(rep, 'syncrule_refused_total'), ...
                numGet(rep, 'syncrule_refused_no_session_id'), ...
                numGet(rep, 'syncrule_refused_no_system_name'), ...
                numGet(rep, 'syncrule_refused_name_missing'), ...
                numGet(rep, 'syncrule_names_missing'), ...
                numGet(rep, 'syncrule_refused_name_ambiguous'), ...
                numGet(rep, 'syncrule_names_ambiguous'), ...
                numGet(rep, 'syncrule_refused_no_device'), ...
                numGet(rep, 'syncrule_names_no_device'), ...
                numGet(rep, 'syncrule_refused_migrator_declined'));
    end
end
end

function v = numGet(rep, name)
%NUMGET One numeric field off a report struct, NaN when it is not there.
%   NaN rather than 0 on purpose: a missing counter must not print as a
%   measured zero.
v = NaN;
if isstruct(rep) && isfield(rep, name)
    x = rep.(name);
    if isnumeric(x) && isscalar(x); v = double(x); end
end
end


function printSourceCensus(result)
%PRINTSOURCECENSUS The v1 SOURCE census: the three pre-build measurements.
%   Report-only, and deliberately verbose about its DENOMINATOR first -- a
%   count without one is not evidence, which is the lesson from a census that
%   printed zeros while reading nothing for two days.
if ~isfield(result, 'source_census'); return; end
sc = result.source_census;
if isfield(sc, 'audit_failed')
    fprintf('source census: FAILED (%s)\n', sc.audit_failed);
    return;
end
fprintf(['\n--- v1 SOURCE census (REPORT ONLY): %d document(s) read, ' ...
         '%d unreadable ---\n'], sc.total_docs, sc.skipped_docs);

fprintf('  epoch ids: %d document(s) carry one, %d distinct\n', ...
    sc.docs_with_epoch_id, sc.distinct_epoch_ids);
% [dev_global_time unit is measured] (Jess Haley, 2026-12-02): the v1
% dev_global_time readings, their count and range (about 700,000: a datenum)
if isfield(sc, 'dev_global_time')
    g = sc.dev_global_time;
    fprintf(['  dev_global_time (MEASURED, [dev_global_time unit is measured]): ' ...
        '%d epoch document(s) read, %d stating it, %d reading(s); t0 in [%s], ' ...
        't1 in [%s]; %d datenum-sized, %d seconds-sized\n'], g.documents_read, ...
        g.documents_stating, g.readings, rangeText(g.t0_min, g.t0_max), ...
        rangeText(g.t1_min, g.t1_max), g.datenum_sized, g.seconds_sized);
end
for k = 1:numel(sc.epoch_id_by_prefix)
    e = sc.epoch_id_by_prefix(k);
    fprintf('      %-16s %6d distinct  %8d doc(s)\n', ...
        e.prefix, e.distinct_ids, e.doc_count);
end
fprintf('    grouping hazard: %d synthetic (whole_session_) id(s); %d id(s) span >1 session\n', ...
    sc.synthetic_epoch_id_count, sc.cross_session_epoch_id_count);
for k = 1:min(numel(sc.synthetic_epoch_ids), 10)
    s = sc.synthetic_epoch_ids(k);
    fprintf('      would fuse %3d element span(s): %s (%d doc(s), %d class(es))\n', ...
        s.distinct_elements, s.epoch_id, s.doc_count, s.distinct_classes);
end

fprintf('  session documents: %d   (distinct base.session_id values: %d)\n', ...
    sc.session_doc_count, sc.distinct_session_ids);
if sc.session_doc_count == 0
    fprintf('      NONE -- a required `relative_to` would have no referent here\n');
end

fprintf('  stimulation approaches: %d document(s) over %d epoch(s)\n', ...
    sc.approach_doc_count, sc.approach_epochs);
% BOTH SIDES' DENOMINATORS. Dab reported 635 approaches, 635 epochs, and 635 of
% those epochs carrying NO presentation -- a result that cannot be read at all
% without knowing whether this census saw any presentations to begin with.
if isfield(sc, 'presentation_doc_count')
    fprintf('      stimulus_presentation documents seen: %d (%d carry an epoch id)\n', ...
        sc.presentation_doc_count, sc.presentation_docs_with_epoch);
end
% WHY THE TWO SIDES DO NOT MEET. Printed whenever either side exists, because
% the interesting case is precisely the one where both are non-zero and the
% overlap is not -- Dab. The pooled prefix histogram above cannot answer it: it
% mixes every class together.
if sc.approach_doc_count > 0 || sc.presentation_doc_count > 0
    if isfield(sc, 'approach_presentation_shared_epochs')
        fprintf('      epoch ids carried by BOTH classes: %d\n', ...
            sc.approach_presentation_shared_epochs);
    end
    printPrefixTally('      approach epoch ids', sc, 'approach_epoch_prefixes');
    printPrefixTally('      presentation epoch ids', sc, 'presentation_epoch_prefixes');
end

if sc.approach_doc_count > 0
    fprintf('      distinct subjects per approach epoch:\n');
    if isempty(sc.subjects_per_approach_epoch)
        fprintf('        (none -- no approach epoch had a presentation)\n');
    end
    for k = 1:numel(sc.subjects_per_approach_epoch)
        d = sc.subjects_per_approach_epoch(k);
        fprintf('        %3d subject(s): %6d epoch(s)\n', d.n_subjects, d.n_epochs);
    end
    fprintf('        %6d approach epoch(s) with NO presentation document\n', ...
        sc.approach_epochs_no_presentation);
end
end

function printPrefixTally(label, sc, field)
%PRINTPREFIXTALLY One class's epoch-id prefix breakdown, buckets always shown.
%   Every bucket prints even at zero: which bucket is EMPTY is the finding here,
%   so suppressing zeros would hide the answer.
if ~isfield(sc, field); return; end
t = sc.(field);
fprintf('%s:\n', label);
if isempty(t)
    fprintf('        (no epoch ids on this class)\n');
    return;
end
for k = 1:numel(t)
    fprintf('        %-16s %4d distinct  %6d doc(s)\n', ...
        t(k).prefix, t(k).n_distinct, t(k).n_docs);
end
end

function printMigrationReportCounts(result)
% the counts of v1_to_v2's migration report (did2.convert.migrationReport
% 'collect' over the documents pass 1 wrote), denominator first; a list the
% report does not hold reads "not measured", never 0
if ~isfield(result, 'migration_report') || ~isfield(result.migration_report, 'counts')
    fprintf('migration report: not measured (v1_to_v2 returned none)\n');
    return;
end
c = result.migration_report.counts;
fprintf('migration report: %d document(s) (pass 1); %s gap(s); %s carried as v1; %s known v1 defect(s)\n', ...
    c.documents, countOr(c, 'gaps'), countOr(c, 'carried_as_v1'), countOr(c, 'known_v1_defects'));
if isfield(result.migration_report, 'known_v1_defects') && ~isempty(result.migration_report.known_v1_defects)
    d = result.migration_report.known_v1_defects;
    [u, ~, j] = unique({d.class});
    for k = 1:numel(u)
        fprintf('  known v1 defects of %s: %d\n', u{k}, nnz(j == k));
    end
end
end

function t = countOr(c, name)
if isfield(c, name)
    t = sprintf('%d', c.(name));
else
    t = 'not measured';
end
end

function t = rangeText(a, b)
% '<a>, <b>' to full precision, or 'none' when nothing was read
if isempty(a) || isempty(b)
    t = 'none';
else
    t = sprintf('%.17g, %.17g', a, b);
end
end

function s = onOff(tf)
if tf
    s = 'on';
else
    s = 'off';
end
end
