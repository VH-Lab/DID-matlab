function tests = testCorpusPRED
%TESTCORPUSPRED End-to-end converter run against the public PRED corpus.
%
%   Pulls the PRED zip from the public S3 fixture (set up under the
%   step-6d RFC), unwraps it, and runs every contained v1 document
%   through did2.convert.v1_to_v2 with Validate=true. Asserts that
%   the full corpus migrates with zero quarantine entries. This is
%   the corpus-coverage gate.
%
%   The corpus URL:
%       https://ndi-programming-development.s3.us-east-1.amazonaws.com/PRED.zip
%   The zip contains a top-level PRED/ directory of v1-shaped NDI
%   document JSONs (plus __MACOSX/ sidecars that are skipped).
%
%   Validation requires the V_eta schemas to be reachable. The test
%   probes, in order:
%       1. DID_SCHEMA_PATH env var
%       2. did2.schema.cache default (sibling did-schema checkout)
%   and skips via assumeFail if neither resolves. The CI workflow is
%   expected to set DID_SCHEMA_PATH explicitly so this gate is real.
%
%   Network IO: one HTTPS GET to the S3 URL above. The download is
%   cached in tempdir across runs so re-runs in the same session
%   skip the fetch.
%
%   STATUS of the 2026-08-10 batch-post-pass wiring edit: WRITTEN WITHOUT
%   MATLAB. The guarded epochMint call and
%   the post-pass failure assertions have NOT been executed here.
%
%   Run with:
%       results = runtests('did2.unittest.testCorpusPRED');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% Capture the inbound DID_SCHEMA_PATH *before* anything that could
% throw or filter the suite, so teardownOnce always has it to
% restore.
testCase.TestData.previousSchemaPath = getenv('DID_SCHEMA_PATH');
testCase.TestData.didOverrideSchemaPath = false;
testCase.TestData.predDir = '';

schemaPath = resolveSchemaPath();
if isempty(schemaPath)
    assumeFail(testCase, ...
        ['V_eta schemas not found. Set DID_SCHEMA_PATH or check out ', ...
         'did-schema as a sibling of DID-matlab; skipping PRED corpus test.']);
end
setenv('DID_SCHEMA_PATH', schemaPath);
testCase.TestData.didOverrideSchemaPath = true;
did2.schema.cache.resetSingleton();

testCase.TestData.predDir = ensurePREDCorpus();
end

function teardownOnce(testCase)
% Restore the original DID_SCHEMA_PATH so we don't leak the test
% override into subsequent test files. Both fields are seeded at
% the top of setupOnce so this teardown is safe even if setupOnce
% filtered the suite via assumeFail.
if isfield(testCase.TestData, 'didOverrideSchemaPath') ...
        && testCase.TestData.didOverrideSchemaPath
    setenv('DID_SCHEMA_PATH', testCase.TestData.previousSchemaPath);
    did2.schema.cache.resetSingleton();
end
end

function testPREDCorpusMigratesCleanly(testCase)
predDir = testCase.TestData.predDir;
files = dir(fullfile(predDir, '*.json'));
files = files(~startsWith({files.name}, '._'));
verifyGreaterThan(testCase, numel(files), 0, ...
    sprintf('No JSON files found under %s', predDir));

bodies = cell(numel(files), 1);
for k = 1:numel(files)
    bodies{k} = fileread(fullfile(files(k).folder, files(k).name));
end

% T19 COLLECTION, exactly as runCorpusDiscovery does it: v1_to_v2 disarms the
% TermRegistry check for a migration, so a term the registry does not hold
% would pass unseen. Collect them instead, and print them after the passes
% (did2.unittest.helpers.printUnregisteredTerms, below). PRED runs v1_to_v2
% and the passes itself rather than through runCorpusDiscovery, so until this
% it never printed the census did-schema #89 / [variable terms registered
% before required] reads. The previous collect setting is restored on exit.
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

% Migrate to V_eta (the branch's target and the schema DID_SCHEMA_PATH points
% at), then run the same DID-side post-passes as the other corpus tests
% (runCorpusDiscovery): resolve deferred stimulus_baths and finalize the dataset
% entity layer. Previously this called v1_to_v2 with no TargetVersion, defaulting
% to the class-preserving target since removed -- but validation is against the
% V_eta schema, so a class-preserving
% output (e.g. pyraview still carrying the retired epochclocktimes block) fails
% with an "undeclared block" error. Targeting V_eta runs the strict-J migrators
% (migrators_j) so the corpus migrates cleanly under the schema it is checked
% against.
result = did2.convert.v1_to_v2(bodies, 'Validate', true, 'TargetVersion', 'did_v2');
% GUARDED 2026-08-11, in step with runCorpusDiscovery. This pass runs FIRST and
% moves documents from `quarantine` into `migrated`; its per-bath failures were
% swallowed by a bare `catch` with a two-line comment for a body until it
% acquired the `deferred_bath_resolution` report, so "resolved every deferred
% bath" and "resolved none" were the same reading of every corpus run. It runs
% before writeCorpusReport, and PRED has been invisible to the census once
% already. In the FATAL list below: the guard saves the artifact, the assertion
% keeps the gate red.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.resolveDeferredBaths', 'deferred_bath_resolution', ...
    @(r) did2.convert.resolveDeferredBaths(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));
% Region parts (VH-Lab/DID-matlab #488): merge the copies of one region part
% to the earliest source's; a side another document gives stays where it is,
% counted ([duplicate parts merged in DID], [region part ids computed], [side
% said about its region]). After resolveDeferredBaths, as in
% runCorpusDiscovery and ndi.migrate.local.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.resolveRegionParts', 'region_part_resolution', ...
    @(r) did2.convert.resolveRegionParts(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));
% TEAM DECISION 2026-08-11 ("Do B"): assemble the openMINDS dataset CITATION
% graph into the entity tier -- the same six classes metadata_editor emits,
% from the independent openMINDS store. ADDITIVE: neither store dominates and
% 0 of 6 corpora carry both, so this does not replace or weaken that path.
%
% ORDER: BEFORE resolveDatasetEntities, which keeps the RICHEST `dataset`
% entity per id. The entity minted here is keyed on the same dataset id as the
% bare stubs and carries the real names, so it wins that ranking -- but only if
% it exists when the ranking runs.
%
% GUARDED, same rule as epochMint below: this file writes a corpus report ~20
% lines further on, and PRED has been invisible to the census once already. A
% throw here would make it invisible again. The guard keeps the artifact; the
% assertion after the report write keeps the gate red.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.resolveOpenmindsCitations', 'openminds_citations', ...
    @(r) did2.convert.resolveOpenmindsCitations(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));
% GUARDED 2026-08-11: THIS PASS DELETES DOCUMENTS -- the poorer of duplicate
% `dataset` entities, and every `migrated_session_membership` edge whose child
% is absent from the batch -- and counted neither until it acquired the
% `dataset_entity_resolution` report. The two reasons are kept apart there,
% because a dedup loses nothing and a discarded membership edge loses a
% statement. In the FATAL list below.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.resolveDatasetEntities', 'dataset_entity_resolution', ...
    @(r) did2.convert.resolveDatasetEntities(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));
% #60: mint the `epoch` entities, keyed on the (base.session_id, epoch-id
% string) PAIR. Kept in step with runCorpusDiscovery deliberately -- this file
% exists to run the same post-passes on a HARD gate, and a post-pass that runs
% only on the discovery corpora is a post-pass nothing gates.
%
% GUARDED (2026-08-10), same rule as runCorpusDiscovery: the report write is
% ~20 lines below, and PRED has been invisible to the census once already (run
% #3's upload found no files). A throw here would make it invisible again, and
% this time silently, because the failure would look like an ordinary red test.
% The guard keeps the artifact; the assertion added AFTER the report write
% keeps the gate red.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.epochMint', 'epoch_mint', ...
    @(r) did2.convert.epochMint(r, 'Validate', true, 'TargetVersion', 'did_v2'));

% #66 INCREMENT 1: decompose each ingested epoch's `epochprobemap` into
% epoch-scoped `<modality>_observation`s, retiring #30's coarse session-scoped
% observation per probe. Same post-pass set and the SAME ORDER as
% runCorpusDiscovery and testFixtureCorpus -- after epochMint (it anchors to the
% minted `epoch` documents).
%
% PRED holds `pyraview` and `daqreader_ndr` but its ingested epochs are the real
% test here; whether it carries `epochfiles_ingested` documents is not predicted
% in this comment -- the pass prints its own denominator, read that. It can only
% APPEND observations/anchors and REMOVE #30 observations it replaced, so on a
% corpus with no ingested epochs it cannot move PRED's zero-quarantine gate.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.resolveEpochProbemap', 'epoch_probemap_fold', ...
    @(r) did2.convert.resolveEpochProbemap(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));

% #61, the RESOLVER half of the signed stimulus-response fold: the five run
% knobs move from `stimulus_response_scalar_parameters_basic` INLINE onto the
% `harmonic_component_calculation` leaf and the `method_parameters_id` edge goes
% (the schema's rule is the inline field OR the edge, never both). Kept in step
% with runCorpusDiscovery and testFixtureCorpus, in the SAME ORDER, for the same
% reason as the two passes above: a post-pass wired into some call sites and not
% others makes the corpus green while another path does something else.
%
% WHAT THIS PASS WILL REPORT ON PRED IS NOT PREDICTED HERE. PRED's document
% count is small (31 in the last cross-corpus rollup, run 31415147934), and it
% would be easy to write "so every counter will be 0" -- but whether PRED holds
% any stimulus-response document has not been measured, and a guess in a comment
% becomes a fact the next reader quotes. The pass prints its own denominator;
% read that. Wired here regardless: a hard gate that skips a pass is a pass one
% hard gate does not cover.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.resolveResponseParameters', 'response_parameters_fold', ...
    @(r) did2.convert.resolveResponseParameters(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));

% TEAM DECISION 2026-08-11: the `generic_file` -> opaque_body + statement fold.
% WHAT IT WILL REPORT ON PRED IS NOT PREDICTED HERE beyond one measured fact:
% run 31327383671 found ZERO `generic_file` documents in any of the six
% corpora, PRED included, so the expected line is `generic_files_seen 0` and
% that is a statement about the SAMPLE, not about the fold. It is wired here
% regardless -- a hard gate that skips a pass is a pass no hard gate covers --
% and on a corpus with no such documents it cannot move PRED's zero-quarantine
% gate, because with nothing to fold it returns before minting anything.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.foldGenericFiles', 'generic_file_fold', ...
    @(r) did2.convert.foldGenericFiles(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));
% An image's v1 ontologyLabel consumed where its image took it as its variable
% ([an image's label is its variable]; [labelled masks migrate; maps wait for
% the dataset map]); after foldGenericFiles, as in runCorpusDiscovery.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.consumeImageLabels', 'image_label_consumption', ...
    @(r) did2.convert.consumeImageLabels(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));

% TEAM DECISION 2026-08-11: `valid_interval` becomes a boolean-valued
% `subject_statement`. Wired here for the same reason as the four above, in the
% SAME ORDER -- a post-pass wired into some call sites and not others makes one
% path green while another does something else.
%
% ORDER: after epochMint, and that dependence is REAL rather than conventional
% -- it anchors to the `epoch` documents epochMint appends, and run before them
% it would refuse every interval and change nothing.
%
% DORMANT BY TEAM DECISION 2026-08-12 -- it runs as a CENSUS and emits nothing
% (the array-with-a-time-axis model waits on `axes[]`). It cannot move PRED's
% zero-quarantine gate at all now: there is no code path from the dormant
% branch that appends a document.
%
% WHAT IT WILL REPORT ON PRED, with the one measured fact and no guess beyond
% it: run 31327383671 found ZERO `valid_interval` documents in any of the six
% corpora, PRED included, so the expected line is `sources_seen 0` -- a
% statement about the SAMPLE, not about the pass.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.resolveValidIntervals', 'valid_interval_decompose', ...
    @(r) did2.convert.resolveValidIntervals(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));

% #57 syncgraph half. Un-gate `syncgraph` -> `clock_alignment_policy` by
% supplying the session-document id a single-doc migrator cannot resolve. PRED
% holds ONE syncgraph and ONE session document, so the expected reading is
% `syncgraphs_seen 1`, `policies_folded 1`, `refused_total 0`.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.resolveClockAlignment', 'clock_alignment_fold', ...
    @(r) did2.convert.resolveClockAlignment(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));
% [a calculation's time is its data's extent] (Jess Haley, 2026-12-27): each
% calculation timed "during the session" is framed by its inputs' epoch; in
% the SAME ORDER as runCorpusDiscovery.
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.resolveCalculationTimes', 'calculation_time_fold', ...
    @(r) did2.convert.resolveCalculationTimes(r, 'Validate', true, ...
        'TargetVersion', 'did_v2'));
% [an unnamed probe stays carried as v1] (Jess Haley, 2026-12-20): LAST, as
% in runCorpusDiscovery and ndi.migrate.local. PRED's stimulator `rayostim` is
% named by nothing; it is placed by a `participates in` from its v1 session
% instead of being carried, and carried whole as v1 (carry-206) with its
% assertion only when its v1 document names no session (VH-Lab/DID-matlab#726,
% [time places statements, participation places entities]).
result = did2.unittest.helpers.runBatchPass(result, ...
    'did2.convert.carryUnnamedEntities', 'unnamed_entity_carry', ...
    @(r) did2.convert.carryUnnamedEntities(r, bodies, 'WhenStated', true));

% THE T19 TERM CENSUS, the same lines runCorpusDiscovery prints for the other
% corpora, over PRED's FINAL documents (after every batch pass above):
%   --- UNREGISTERED TERMS (PRED): ... ---
%   --- UNREGISTERED TERMS IN FINAL DOCUMENTS (PRED): ... ---
%   --- VARIABLE TERMS IN FINAL DOCUMENTS (PRED): ... ---
% REPORT ONLY: nothing here gates PRED, and the variable census never throws
% (it prints NOT MEASURED when it read nothing).
try
    did2.unittest.helpers.printUnregisteredTerms('PRED', result.migrated);
catch termErr
    fprintf('--- UNREGISTERED TERMS (PRED): NOT MEASURED (%s) ---\n', termErr.message);
end
did2.unittest.helpers.printVariableTerms('PRED', result.migrated);

% RELATION ENDPOINT TYPES (VH-Lab/DID-matlab#642), the census runCorpusDiscovery
% prints for the other corpora, over PRED's FINAL documents (PRED does not go
% through runCorpusDiscovery). REPORT ONLY: nothing here gates PRED; strictMode
% 'RelationEndpointTypes' refuses at build time where did2.build is handed the
% endpoints. Denominator first; writeCorpusReport stores it.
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
% shows nothing would be refused"): every directed and undirected relation in
% the FINAL set, its `relation` term checked against the set did-schema
% generates from that class's relation_bindings rows, as a required binding
% would check it. REPORT ONLY. Denominator first; best-effort.
try
    result.relation_terms = did2.validate.relationTerms(result.migrated);
    rt = result.relation_terms;
    fprintf(['relation terms outside the bound set (REPORT-ONLY): %d doc(s) ' ...
             'inspected, %d relation(s): %d conforming, %d OUTSIDE THE SET, ' ...
             '%d MISSING, %d value unreadable, %d not measured (sets: %d ' ...
             'directed, %d undirected)\n'], rt.docs_inspected, ...
        rt.relations_inspected, rt.relations_conforming, rt.relations_outside_set, ...
        rt.relations_missing, rt.relations_value_unreadable, ...
        rt.relations_not_measured, rt.set_size_directed, rt.set_size_undirected);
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

% THE RIG FILE PATTERN CHECK ([one defined file pattern syntax], [epochs are
% equal stems], Jess Haley, 2026-12-11), as runCorpusDiscovery runs it:
% computed here so it reaches the report, asserted at the end. PRED's two
% rhd_series navigators record no ingested epoch, so they read NOT MEASURED.
result.rig_file_patterns = did2.unittest.helpers.rigFilePatternCheck('PRED', bodies);

% WRITE THE CENSUS REPORT, before the assertions so a red gate still reports.
%
% PRED is a HARD gate (zero quarantine), not a discovery run, so it does not
% go through runCorpusDiscovery -- and as a side effect it has been invisible
% to the census that four open items depend on. Run #3 (31315510527) is the
% evidence: six corpus jobs ran, five artifacts were produced, and PRED's
% upload step said
%
%   ##[warning]No files were found with the provided path: corpus-reports/
%   tests/corpus-reports/. No artifacts will be uploaded.
%
% A corpus we gate on but never measure is a denominator missing from every
% census number we quote. The assertions below are unchanged; this only stops
% the corpus being uncounted.
try
    result.source_census = did2.validate.sourceCensus(bodies);
catch censusErr
    result.source_census = struct('audit_failed', censusErr.message);
end
% Epoch-string retention, for the reason the paragraph above gives: a corpus we
% gate on but never measure is a denominator missing from every figure we quote,
% and PRED is the corpus that had to be told twice. Sited AFTER every batch
% post-pass above, exactly as in runCorpusDiscovery -- `retained_as_epoch_document`
% only means anything once `epochMint` has run, and a pass-1 reading would be
% structurally 0 (the silentLoss tautology, v1_to_v2.m:382 / 203c1f7).
%
% REPORT-ONLY. PRED is a HARD 0-quarantine gate and this instrument is
% deliberately not part of it: nothing has measured the drop yet, so there is no
% number to gate on. PRED is also 31-37 documents, so expect
% `v1_pairs` to be small or 0 -- and 0 there is "this corpus carried no epoch
% string", NOT "nothing was dropped".
try
    result.epoch_string_retention = did2.validate.epochStringRetention( ...
        bodies, result.migrated);
catch retentionErr
    result.epoch_string_retention = struct('audit_failed', retentionErr.message);
end

% THE POST-MINT EPOCH CHAIN (#60, #86a). Mirrors the block in
% runCorpusDiscovery, which carries the full reasoning; the short version is
% that silentLoss runs INSIDE pass 1 (v1_to_v2.m:384) while epochMint appends
% `epoch` documents afterwards, so the `REACH AN EPOCH` headline in
% `silent_loss.epoch_association` is 0 BY CONSTRUCTION and says nothing about
% the corpus. This second call reads the same walk over the SHIPPED batch.
%
% IT IS ADDED HERE AND NOT ONLY IN runCorpusDiscovery FOR THE REASON PRED HAS
% ALREADY COST US ONCE: PRED is a hard 0-quarantine gate rather than a
% discovery run, so it does not go through runCorpusDiscovery, and an
% instrument added only there leaves this corpus unmeasured while looking
% complete. That is exactly how `testCorpusPRED` contributed nothing to the
% census for months, and how its missing `orphan_count` was later read as a
% FAILURE by the corpus-proven rung.
%
% REPORT-ONLY, like the retention block above it. Nothing here gates.
try
    predPostMint = did2.validate.silentLoss(result.migrated);
    if isfield(predPostMint, 'epoch_association')
        result.epoch_association_post_pass = predPostMint.epoch_association;
    else
        result.epoch_association_post_pass = struct( ...
            'audit_failed', 'silentLoss returned no epoch_association block');
    end
catch predPostMintErr
    result.epoch_association_post_pass = struct( ...
        'audit_failed', predPostMintErr.message);
end
% REFERENCE INTEGRITY -- THE OTHER HALF OF THE GATE, ADDED 2026-08-13.
%
% The corpus gate is stated everywhere in this project as "0 quarantine AND 0
% ORPHANS". This file asserted the first half only: it never called
% did2.validate.references at any point, so the corpus we treat as the HARD
% gate was the one corpus with no orphan check at all. runCorpusDiscovery has
% swept for orphans on the other five since it was written; PRED was left out
% by omission rather than by decision, and the omission was invisible because
% a green PRED reads identically whether the sweep ran or not.
%
% IT IS NOT ACADEMIC ON THIS CORPUS, WHICH IS WHY IT IS WORTH THE LINES. PRED
% is where today's new cross-document edges land: pyraview's `time_reference_2`
% pointing at the epoch reference, element's `instrument_id` on the
% voltage_observation, and the daqreader_ndr fold's preserved id, which two
% `daqsystem` documents name through `daqreader_id`. Every one of those is an
% edge that did not exist last week, and a dangling one would have passed this
% gate.
%
% THE SOURCE GRAPH IS CLEAN, so a non-zero here is OURS, not the corpus's --
% measured 2026-08-13 by reading the zip directly:
%
%   DENOMINATOR: 14 document(s), 14 distinct base.id, 1 distinct session_id
%     edges examined 13, empty 4, DANGLING 0
%   The 4 empty edges are the two `element.underlying_element_id` (neither
%   element is derived) and the two `daqsystem.daqmetadatareader_id` bare slots
%   that NDI's add_dependency_value_n leaves empty beside `_id_1`. All four are
%   optional on their V_eta targets, so none can trip #37.
%
% SITED BEFORE writeCorpusReport, deliberately and for the reason this file
% already gives three times: the report must reach the artifact even when the
% gate goes red, and a red orphan gate is exactly the run whose report you
% need. The assertion is BELOW the write, with the other fatal checks.
refRep = [];
refErrMsg = '';
try
    refRep = did2.validate.references(result.migrated);
catch refReportErr
    % A FAILED SWEEP AND A CORPUS THAT NEVER SWEPT MUST NOT RENDER ALIKE.
    % Carried as `audit_failed` with no counts, never as a zero.
    refErrMsg = refReportErr.message;
    fprintf('PRED reference report skipped: %s\n', refErrMsg);
end
result.reference_integrity = ...
    did2.unittest.helpers.referenceIntegrityBlock(refRep, refErrMsg);

% [whole-batch round trip] (Decided by Jess Haley, 2026-10-27, did-schema
% did_v2_go_forward_class_audit.md): the FINAL batch, after every pass above,
% taken back to v1 source by source and compared with the original, with the
% [every v1 id survives] id check (did2.convert.roundtrip.wholeBatch). The
% other corpora get it from runCorpusDiscovery; PRED, a hard gate that does not
% go through it, had no `whole_batch_round_trip` in its report at all (Test
% code run 43077600408, DID-matlab 299fa0f2), so its lossless reading was not
% measured. REPORT-ONLY, as there, and best-effort: a throw is recorded as
% `audit_failed`, never as a clean result, and it gates nothing here, with
% ONE exception, as there: [unaccounted source fails the run] (Decided by
% Jess Haley, 2026-11-30; DID-matlab #536). 'did2:convert:sourcesUnaccounted'
% is recorded here and made FATAL below, after writeCorpusReport; and so is
% 'did2:convert:sourcesNotCarried' ([uncarried sources fail the run], Decided
% by Jess Haley, 2026-11-30, the same document), raised by
% did2.convert.roundtrip.requireSourcesCarried, with the whole report kept.
sourcesUnaccountedFailure = '';
sourcesNotCarriedFailure = '';
idsLostFailure = '';
try
    result.whole_batch_round_trip = did2.convert.roundtrip.wholeBatch(bodies, result);
    wb = result.whole_batch_round_trip;
    fprintf(['[PRED] WHOLE-BATCH ROUND TRIP: %d source(s), %d final document(s); ' ...
        'quarantined in pass 1 %d (resolved by a later pass %d, still %d); ' ...
        'ids kept %d, lost %d, released by decision %d, no id %d; ' ...
        'compared %d, clean %d (compared as stored v1 sources: %d), ' ...
        'not clean %d; changed by a batch pass %d; no inverse %d; ' ...
        'not migrated by a decision %d (accepted losses, not compared); ' ...
        'became nothing %d; no source row %d; unaccounted %d; final documents ' ...
        'no source became %d\n'], wb.sources_inspected, ...
        wb.final_documents, wb.sources_quarantined, wb.sources_resolved_by_batch_pass, ...
        wb.sources_still_quarantined, wb.ids_kept, wb.ids_lost, ...
        wb.ids_released, wb.sources_without_id, wb.sources_compared, wb.sources_ok, ...
        wb.sources_stored_as_v1, wb.failures_total, wb.sources_changed_by_batch_pass, ...
        wb.sources_no_inverse, wb.sources_not_migrated_by_decision, ...
        wb.sources_became_nothing, wb.sources_without_row, ...
        wb.sources_unaccounted, wb.unattributed_documents);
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
            fprintf('[PRED]   not carried (%s) %s: %d, e.g. %s\n', term{1}, ...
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
        fprintf('[PRED] WHOLE-BATCH ROUND TRIP FAILED: %s\n', ncErr.message);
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
        fprintf('[PRED] WHOLE-BATCH ROUND TRIP FAILED: %s\n', idErr.message);
    end
catch wbErr
    result.whole_batch_round_trip = struct('audit_failed', wbErr.message);
    if strcmp(wbErr.identifier, 'did2:convert:sourcesUnaccounted')
        sourcesUnaccountedFailure = wbErr.message;
        result.whole_batch_round_trip.failed = wbErr.identifier;
        fprintf('[PRED] WHOLE-BATCH ROUND TRIP FAILED: %s\n', wbErr.message);
    else
        fprintf('[PRED] WHOLE-BATCH ROUND TRIP NOT MEASURED: %s\n', wbErr.message);
    end
end

% [instrument of an epoch interaction is a link] (Decided by Jess Haley,
% 2026-11-26): the census asked for before it is built (report-only)
result.epoch_instrument_census = did2.unittest.helpers.epochInstrumentCensus('PRED', result);

% WALKED SESSIONS and SESSION ORPHANS ([dataset-level documents have no
% session membership], Jess Haley, 2026-12-10), as runCorpusDiscovery runs
% them, after every batch pass, denominator first. PRED is one whole corpus,
% so it has no session context. [session orphans fail the corpus run] (Jess
% Haley, 2026-12-19): made FATAL below, after writeCorpusReport.
[result.walked_sessions, result.session_orphans] = ...
    did2.unittest.helpers.walkedSessionReport('PRED', result, bodies, {});
sessionOrphansFailure = did2.unittest.helpers.sessionOrphanFailure(result.session_orphans);

reasons = did2.unittest.helpers.topQuarantineReasons(result.quarantine);
did2.unittest.helpers.writeCorpusReport('PRED', result, reasons);

% THE REPORT IS ON DISK -- now make a guarded post-pass failure FATAL. PRED is
% the hard gate, so this is where a batch pass that threw must turn the build
% red. Doing it here rather than letting the pass throw above is the whole
% point of the guard: the artifact lands AND the gate fires, instead of one at
% the cost of the other.
% NOTE, not a change: `response_parameters_fold`, `lawn_plate_subjects` and
% `openminds_citations` are wired above but are NOT in this list, so a throw in
% any of them is recorded in the report and does not turn PRED red. That is
% someone else's call to make; it is written down here rather than silently
% fixed, because a hard gate that covers three of six passes reads exactly like
% one that covers six. `openminds_citations` is here for the same reason as the
% other two -- it has never been executed, and red-gating everyone on an
% unexecuted pass's first run is the judgement resolveSessionAnchors's author
% made and was right about.
% `deferred_bath_resolution` and `dataset_entity_resolution` ARE in the list,
% for the opposite reason to the three above: both ran BARE here for months,
% where a throw was already fatal. Guarding them 2026-08-11 protects the
% artifact; omitting them from this list would have silently downgraded two
% hard failures to log lines.
% THE GATE READS EVERY FIELD OF RESULT (VH-Lab/DID-matlab#640). It used to read
% a hand-kept list of four fields, so a pass in neither that list nor the note
% above was not gated at all: in corpus run 48655007217
% `did2.convert.resolveValidIntervals` threw here and PRED passed. Now every
% guarded pass is fatal unless it is named in `batchPassExempt`. The note above
% is kept as history; `lawn_plate_subjects`, named there, is not a pass this
% file composes.
% THE NOTE ABOVE HAS MET ITS OWN CONDITION ("never been executed"), so
% `batchPassExempt` is now EMPTY (2026-12-11). Corpus run 48675896604
% (DID-matlab #641, head e2b08115) executed both on PRED and on JH, 20211116,
% B and Dab, and reported them green: `ran: true` and no `pass_failed` for
% response_parameters_fold and openminds_citations in every corpus summary,
% and the gate line "[PRED] ... 0 carry a pass failure". Every guarded pass is
% now fatal here. The mechanism stays; tools/test_batch_pass_wiring.py only
% lets this list shrink.
batchPassExempt = {};
batchPassGateFailure = '';
try
    did2.unittest.helpers.requireBatchPassesSucceeded('PRED', result, ...
        batchPassExempt);
catch bpErr
    if ~strcmp(bpErr.identifier, 'did2:unittest:batchPassFailed')
        rethrow(bpErr);
    end
    batchPassGateFailure = bpErr.message;
end
verifyEmpty(testCase, batchPassGateFailure, sprintf( ...
    ['PRED: %s (the corpus report records each under ' ...
     '<field>.pass_failed)'], batchPassGateFailure));
% [unaccounted source fails the run] (Jess Haley, 2026-11-30; DID-matlab
% #536): a v1 source the whole-batch round trip counted under no reason
verifyEmpty(testCase, sourcesUnaccountedFailure, sprintf( ...
    ['PRED: %s (the corpus report records this under ' ...
     'whole_batch_round_trip.audit_failed)'], sourcesUnaccountedFailure));
% [uncarried sources fail the run] (Jess Haley, 2026-11-30): a v1 source
% still quarantined, that became nothing, or that no source row names
verifyEmpty(testCase, sourcesNotCarriedFailure, sprintf( ...
    ['PRED: %s (the corpus report records each class under ' ...
     'whole_batch_round_trip.<term>_by_class and <term>_ids_by_class)'], ...
    sourcesNotCarriedFailure));
% [every v1 id survives] (Jess Haley, 2026-10-27), a gate since did-schema
% #571: a v1 id no final document holds (released and accepted losses apart)
verifyEmpty(testCase, idsLostFailure, sprintf( ...
    ['PRED: %s (the corpus report records each class under ' ...
     'whole_batch_round_trip.ids_lost_by_class and every id under ' ...
     'ids_lost_ids)'], idsLostFailure));
% [session orphans fail the corpus run] (Jess Haley, 2026-12-19)
verifyEmpty(testCase, sessionOrphansFailure, sprintf( ...
    ['PRED: %s (the corpus report records every orphan under ' ...
     'session_orphans.orphan_ids and the failing ones under ' ...
     'session_orphans.failing_ids)'], sessionOrphansFailure));

% [corpus runs fail on an invalid document] (Decided by Jess Haley, 2026-12-04,
% did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#600): every
% FINAL document (after every batch post-pass) is validated with
% did2.schema.cache validateDocument, and any that fails fails the run. Here,
% after writeCorpusReport so the report still reaches the artifact, and while
% the run's migration report (begun above) is still held, so a gap it lists is
% read as excused. The counts print first, with their denominators.
finalValidationFailure = '';
try
    did2.unittest.helpers.validateFinalDocuments('PRED', result.migrated);
catch fvErr
    if ~strcmp(fvErr.identifier, 'did2:unittest:finalDocumentsInvalid')
        rethrow(fvErr);
    end
    finalValidationFailure = fvErr.message;
end
verifyEmpty(testCase, finalValidationFailure, sprintf('%s', ...
    finalValidationFailure));

% Build a readable diagnostic so a failure tells us *which* doc and *why*.
if result.summary.quarantine_count > 0
    lines = cell(1, numel(result.quarantine));
    for k = 1:numel(result.quarantine)
        lines{k} = sprintf('  [%s] %s', ...
            result.quarantine(k).class_name, ...
            result.quarantine(k).reason);
    end
    diag = sprintf('PRED quarantined %d/%d:\n%s', ...
        result.summary.quarantine_count, ...
        result.summary.total, ...
        strjoin(lines, sprintf('\n')));
else
    diag = '';
end

% The gate is zero quarantine: every source document migrates cleanly under the
% V_eta schema. (The old migrated_count == total check assumed 1 -> 1 migration;
% under V_eta the strict-J migrators fan out 1 -> N, so migrated_count > total.)
verifyEqual(testCase, result.summary.quarantine_count, 0, diag);
verifyGreaterThanOrEqual(testCase, result.summary.migrated_count, ...
    result.summary.total, diag);

% ...AND ZERO ORPHANS. The report is already on disk, so this can be fatal
% without costing the run its census -- the same order every other assertion
% in this file follows.
%
% A MISSING SWEEP IS ITS OWN FAILURE, NOT A PASS. If did2.validate.references
% threw, `reference_integrity` carries `audit_failed` and NO counts, and the
% branch below fails on that rather than skipping -- because "no orphans" and
% "nobody looked" printing the same green is the exact defect this project
% has paid for repeatedly.
%
% AND THE DENOMINATOR IS ASSERTED ALONGSIDE THE COUNT. `orphan_count == 0`
% with `edges_examined == 0` means the sweep read nothing; PRED's source
% carries 13 non-empty-or-empty edges and its migration adds more, so a zero
% denominator here would be an instrument fault wearing a clean result.
ri = result.reference_integrity;
sweepFailure = '';
if ~isstruct(ri) || ~isscalar(ri)
    sweepFailure = 'no reference_integrity block was written at all';
elseif isfield(ri, 'audit_failed')
    sweepFailure = ri.audit_failed;
elseif ~isfield(ri, 'orphan_count') || ~isfield(ri, 'edges_examined')
    sweepFailure = 'the block carries no counts';
end
assertEmpty(testCase, sweepFailure, sprintf( ...
    ['PRED: the reference-integrity sweep did not run (%s). A corpus with no ' ...
     'orphan check is not a corpus with no orphans.'], sweepFailure));
verifyGreaterThan(testCase, ri.edges_examined, 0, ...
    ['PRED: the orphan sweep examined 0 edges, so its 0 orphans is a ' ...
     'statement about the sweep and not about the corpus.']);
if ri.orphan_count > 0
    rowLines = cell(1, numel(ri.orphan_rows));
    for k = 1:numel(ri.orphan_rows)
        rowLines{k} = sprintf('  %s x%d', ...
            ri.orphan_rows(k).key, ri.orphan_rows(k).count);
    end
    orphanDiag = sprintf( ...
        'PRED: %d orphan edge(s) of %d examined across %d document(s):\n%s', ...
        ri.orphan_count, ri.edges_examined, ri.total_docs, ...
        strjoin(rowLines, sprintf('\n')));
else
    orphanDiag = '';
end
verifyEqual(testCase, ri.orphan_count, 0, orphanDiag);
% ...AND THE TRANSLATED RIG FILE PATTERNS SELECT V1'S FILES AND EPOCHS
rfp = result.rig_file_patterns;
verifyEqual(testCase, rfp.failed, 0, sprintf(['PRED: %d rig navigator(s) whose translated ' ...
    'file patterns do not select v1''s files and epochs (%d different, %d not translated, ' ...
    'check failed to run: "%s") of %d navigator(s), %d ingested epoch(s)'], rfp.failed, ...
    rfp.different, rfp.not_translated, rfp.audit_failed, rfp.navigators, rfp.ingested_epochs));
end

% --- helpers ---

function p = resolveSchemaPath()
% Return a directory that holds V_eta `*.json` schema files, or '' if
% none can be found. Probe order matches the docstring above.
candidates = {};
envPath = getenv('DID_SCHEMA_PATH');
if ~isempty(envPath)
    candidates{end+1} = envPath; %#ok<AGROW>
end
% Same fallback shape as did2.schema.cache.defaultSchemaPath: assume
% did-schema is a sibling of the DID-matlab checkout.
toolboxDir = did.toolboxdir();
% [schema set renamed did_v2], step 1: the set's new name first, then V_eta
candidates{end+1} = did2.schema.cache.schemaSetTierPath(fullfile(toolboxDir, '..', '..', '..', ...
    'did-schema', 'schemas'), 'stable'); %#ok<AGROW>

p = '';
for k = 1:numel(candidates)
    candidate = candidates{k};
    if isfolder(candidate) && ~isempty(dir(fullfile(candidate, '**', '*.json')))
        p = candidate;
        return;
    end
end
end

function predDir = ensurePREDCorpus()
% Download (if necessary) and extract PRED.zip. The unzip target is
% cached under tempdir so repeated test runs reuse the same files.
% A SAMPLED run (DID_CORPUS_SAMPLE_DIR, test-corpus.yml `sample: true`) reads
% tools/sample_corpus.py's copy. PRED is one session, so the sample is the whole
% corpus; reading it anyway keeps the run's label and its input the same thing.
predDir = did2.unittest.helpers.sampledCorpus('PRED');
if ~isempty(predDir)
    return;
end
corpusURL = 'https://ndi-programming-development.s3.us-east-1.amazonaws.com/PRED.zip';
cacheRoot = fullfile(tempdir(), 'did2-corpus-PRED');
predDir   = fullfile(cacheRoot, 'PRED');
if isfolder(predDir) && ~isempty(dir(fullfile(predDir, '*.json')))
    return;
end
if ~exist(cacheRoot, 'dir')
    mkdir(cacheRoot);
end
zipPath = fullfile(cacheRoot, 'PRED.zip');
if ~isfile(zipPath)
    websave(zipPath, corpusURL);
end
unzip(zipPath, cacheRoot);
end
