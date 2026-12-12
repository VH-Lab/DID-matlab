function [result, report] = foldGenericFiles(result, options)
%FOLDGENERICFILES Fold did_v1 `generic_file` into a statement + an `opaque_body`.
%
%   [RESULT, REPORT] = did2.convert.foldGenericFiles(RESULT) takes the struct
%   did2.convert.v1_to_v2 returns (after the sibling post-passes) and rewrites
%   every `generic_file` document it can fold HONESTLY into
%
%       `observation`+`term` the statement -- `subject_id` from the source's
%                          `document_id`, `variable` from the SIBLING
%                          ontologyLabel's `ontologyNode`, storage_mode 'body'.
%                          ITS base.id IS THE SOURCE'S base.id, unchanged.
%       opaque_body        the bytes -- format from `format_ontology`,
%                          filename from `filename`, content_hash from
%                          `checksum`, `statement` -> the observation, and the
%                          attached file carried over verbatim. Fresh id.
%
%   1 -> 2. A document it cannot fold is LEFT EXACTLY AS IT IS, counted under
%   the reason it was refused.
%
%   AND ITS SIBLING, THE UNHELD HALF: a did_v1 `fileReference` named by a
%   lightsheet pyramid's `source_file_id` becomes that pyramid observation's
%   UNHELD `opaque_body`, its id kept (see "THE STORE RECORDS" below). NDI's
%   own writer makes the two classes one choice apart --
%   ndi.fun.doc.lightsheet.makeSourceFile returns a `generic_file` when it
%   ATTACHES the file and a `fileReference` when it only DESCRIBES it -- so
%   both land in this one pass: the held record and the unheld record of an
%   external file.
%
%   ---------------------------------------------------------------------
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   Read by tools/batch_pass_declarations.py and, across the repo boundary, by
%   DID-schema tools/coverage.py, which credits the completion ladder from it.
%   A pass carrying no declaration is an ERROR there, never an empty set --
%   the grammar is in the parser's docstring.
%
%   BATCH-PASS-CONSUMES: generic_file, ontologyLabel, ontology_label, fileReference, file_reference
%   BATCH-PASS-EMITS: generic_file -> document: observation+term, opaque_body
%   BATCH-PASS-EMITS: fileReference -> document: opaque_body
%   BATCH-PASS-EMITS: file_reference -> document: opaque_body
%   BATCH-PASS-EMITS: ontologyLabel -> nothing: the v1 spelling, which pass 1
%       hands over now that ontologyLabel reads raw v1 (did2.convert.rawV1Classes).
%       Read in the label loop (the one guarded by isOntologyLabelClass) for
%       the sibling label's `ontologyNode`, which becomes the observation's
%       `variable`. The label document itself is left exactly where it is.
%   BATCH-PASS-EMITS: ontology_label -> nothing: the renamed spelling, read in
%       the same loop the same way. The label document itself is left exactly
%       where it is.
%   ---------------------------------------------------------------------
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py derives and checks the
%   pass order from these; [migration reliability practices] (c), Jess Haley,
%   2026-10-26). Read from this file's code, class by class.
%   (It selects only the labels whose document_id names a generic_file; an
%   image's label is consumeImageLabels', [an image's label is its variable].)
%   BATCH-PASS-READS: generic_file, ontologyLabel(of a generic file),
%       ontology_label(of a generic file),
%       fileReference, file_reference, observation(file carrier),
%       sampled_body(lightsheet pyramid level), result.source_outputs
%   BATCH-PASS-ADDS: observation(generic file),
%       opaque_body(directory store by location),
%       opaque_body(generic file content),
%       relative_time_reference(generic file)
%   BATCH-PASS-CHANGES: observation(file carrier),
%       sampled_body(lightsheet pyramid level)
%   BATCH-PASS-REMOVES: generic_file, fileReference, file_reference
%
%   ---------------------------------------------------------------------
%   STATUS: WRITTEN 2026-08-11 in a container with NO MATLAB AND NO OCTAVE
%   (`command -v matlab octave octave-cli` -> nothing, exit 1), so nothing here
%   was ever run by its author. CI IS THE ONLY THING THAT HAS EXECUTED IT.
%   First execution, fixture run 31496802183 / job 93796494861, printed by the
%   fold itself:
%
%       --- generic_file fold: 181 inspected, 2 generic_file(s),
%           2 label(s) of which 1 point at a file ---
%         folded 1   refused 1 (no label 1 / ambiguous 0 / node empty 0 /
%         no document_id 0 / referent absent 0)   quarantined 0
%         dates dropped 1
%
%   That run went RED, on this file, for one reason -- `containers.Map.Count`
%   is a uint64 and this report's counters are doubles (fixed below, at the
%   source). Every other assertion in testFixtureCorpus GATE 4 passed on that
%   same run, along with GATE 1 (0 quarantine) and GATE 2 (0 orphans).
%
%   WHAT IS STILL UNEXECUTED ANYWHERE: the four refusal arms other than
%   `no label`, and the quarantine-degradation path. They are reachable only
%   from shapes the fixture does not contain, and no corpus contains a
%   `generic_file` at all.
%   ---------------------------------------------------------------------
%
%   THE DECISION THIS BUILDS. Team, 2026-08-11, verbatim (recorded in
%   did-schema/schemas/V_eta_OPEN_WORK.md, "generic_file folds to opaque_body +
%   a subject_statement"): *"opaque_body + a subject_statement whose variable
%   comes from that sibling label -- 'subject S has a plasmid map, here are the
%   bytes.' Is the correct way"*. Option (b) -- bytes hung directly off the
%   subject with `format_ontology` as its own descriptor -- is REJECTED.
%
%   ---------------------------------------------------------------------
%   THE JOIN, RE-DERIVED FROM THE WRITER (not taken from the decision note)
%   ---------------------------------------------------------------------
%   NDI origin/main `42c94e53b`, +ndi/+setup/+conv/+babu/import.m. Two
%   construction sites, plasmid (:526-537) and LC-MS (:575-586):
%
%       generic_file = struct('filename',<f>,'formatOntology',<CURIE>, ...
%           'checksum',checksum,'dateCreated',<datenum>,'dateUpdated',<datenum>);
%       doc = ndi.document('generic_file','generic_file',generic_file) + ...
%       doc = doc.add_file('generic_file.ext',lcmsFile,'delete_original',0);
%       doc = doc.set_dependency_value('document_id', <the subject-ish id>);
%       label = ndi.document('ontologyLabel','ontologyLabel', ...
%           struct('ontologyNode','EDAM:data_1286')) + session.newdocument;
%       label = label.set_dependency_value('document_id', doc.id);
%
%   So the chain runs LABEL -> FILE -> SUBJECT, and the label points DOWN at
%   the file, not the other way round:
%
%       ontologyLabel --document_id--> generic_file --document_id--> <subject>
%         ontologyNode  = WHAT the data is   -> `variable`
%                         formatOntology = HOW it is encoded -> `format`
%
%       plasmid   EDAM:data_1286   EMPTY:0000253
%       LC-MS     EDAM:data_2536   EDAM:format_3620
%
%   ONE CORRECTION TO THE JOIN AS IT WAS HANDED TO ME. It was written as
%   `generic_file --document_id--> subject_group`. That is the PLASMID branch
%   only. The LC-MS branch sets `document_id` from
%   `lcmsTable.SubjectDocumentIdentifier{i}`, which import.m:550 fills from
%   `subjectTable.SubjectDocumentIdentifier` -- a SUBJECT document id -- and
%   only the single 'All_set' row is overwritten with `subject_group_lcms.id`
%   at :562. So the referent is a subject OR a subject_group depending on the
%   branch and the row. This pass therefore does NOT check the referent's
%   class; it checks only that the id RESOLVES inside the batch. The V_eta
%   tombstone already reasoned this out and types the edge `subject`, because
%   migrators_j.subject_group folds 1->1 carrying the v1 `base` block, so a
%   subject_group id is a subject id after migration.
%
%   ---------------------------------------------------------------------
%   WHY A BATCH PASS AND NOT A MIGRATOR
%   ---------------------------------------------------------------------
%   The `variable` lives in a DIFFERENT DOCUMENT. No per-document migrator can
%   reach the sibling ontologyLabel, so `migrators_j.generic_file` could only
%   ever emit a statement with a guessed or blank `variable` -- and
%   `subject_statement.variable` is mustBeNonEmpty, so a blank one quarantines.
%   Everything the fold needs (the file, its label, the referent) is already in
%   the migrated batch and none of it needs a session, a database or the file
%   BYTES, which is the standing criterion that put `epochMint` and
%   `resolveSessionAnchors` DID-side rather than in the NDI second pass.
%
%   THE FILE BYTES ARE NEVER READ. Only the declaration is carried: the `files`
%   block moves to the body untouched.
%
%   ---------------------------------------------------------------------
%   THE ID IS PRESERVED, AND WHY THAT IS BOTH SAFE AND NECESSARY
%   ---------------------------------------------------------------------
%   The statement takes the source `generic_file`'s `base.id`; only the
%   opaque_body gets a fresh one. Re-verified rather than repeated:
%
%       $ cd NDI-matlab && git grep -c "generic_file_id" origin/main
%       (no output -- 0 files of 91 templates / 1467 files)
%       $ cd DID-matlab && grep -rn "generic_file_id" src/ tests/
%       (no output -- 0 migrator references)
%
%   Nothing joins to this class by id, so a decompose cannot strand a referent.
%   That LICENSES the decompose; it does not licence carelessness -- a
%   dissolution that changed ids produced 11,448 orphans in Soph. Preserving is
%   also NECESSARY here and not merely tidy: the sibling ontologyLabel's
%   `document_id` points AT the generic_file, and that edge is the only join
%   the label has. Preserve the id and the label keeps resolving, at the
%   statement, with no second document to rewrite.
%
%   ---------------------------------------------------------------------
%   THE LABEL IS **NOT** CONSUMED. IT IS LEFT PASSING THROUGH.
%   ---------------------------------------------------------------------
%   This pass MUTATES NO ontology_label DOCUMENT AT ALL -- not the ones it
%   reads, and by construction not the ones it does not. `report.labels_deleted`
%   and `report.labels_modified` are reported every run and are 0 by
%   construction, so the claim is readable from the log instead of trusted.
%   Four reasons, in the order they mattered:
%
%     1. SIZE. `ontology_label` is a `retire` guarded passthrough of ~7,007
%        documents, the overwhelming majority of which label things that have
%        nothing to do with `generic_file` (10 of 10 writer sites call
%        `set_dependency_value('document_id',...)`; only 2 of them label a
%        generic_file -- babu/import.m:534 and :583, against 8 haley/doImport.m
%        sites labelling image stacks). A pass that consumed the ones it read
%        would make one class behave two ways depending on what its sibling
%        happens to be, and would do it to a class ten times the size of the
%        one being built.
%     2. READING IS NOT CONSUMING. The label document is the RECORD of the
%        labelling act; the statement's `variable` is a PROJECTION of it. If
%        the leaf-class question below is ever answered differently, the
%        `variable` has to be re-derived -- and it can be, because the label is
%        still there pointing at the same id.
%     3. THE EDGE STILL RESOLVES. Because the statement keeps the source id,
%        `ontology_label.document_id` needs no rewrite. Deleting the label
%        would instead take `orphan_count` DOWN while losing a fact, which is
%        the one direction the gates cannot see (testFixtureCorpus GATE 3
%        exists for exactly this and asserts on this very edge).
%     4. IT IS NOT THIS PASS'S DECISION TO MAKE. `ontology_label`'s own
%        disposition is deferred to the NDI second pass; retiring 7,007
%        documents as a side effect of a 2-site fold would be that decision
%        taken sideways.
%
%   The duplication that leaves is bounded and explainable: the label says
%   "document X is EDAM:data_1286", the statement says "subject S has
%   EDAM:data_1286 data, bytes here". Both remain true; neither is derived from
%   a guess.
%
%   ---------------------------------------------------------------------
%   THE LEAF CLASS IS THE ONE THING THIS BUILD HAD TO CHOOSE, SO IT IS STATED
%   ---------------------------------------------------------------------
%   The team said `subject_statement`. `subject_statement` is ABSTRACT --
%   `did2:validation:abstractInstantiation`, +did2/+schema/cache.m:670-674 --
%   and every concrete statement in V_eta is direction x data_type (T3), so a
%   `data_type` composite has to be named. NO `data_type` composite carries an
%   uninterpreted payload: of the 40 composites, every one either REQUIRES a
%   typed `value` (term, image, date, tuning_curve, ...) or names a physical
%   quantity the bytes of a plasmid map do not have.
%
%   CHOSEN: an `observation` with value kind `term`, with
%   `subject_statement.variable` = the label's node, verbatim per the team, and
%   `term.value` = THE SAME NODE. That restatement is the cost, and it is
%   deliberate: `term.value` is mustBeNonEmpty, the label's node is the only
%   term this document carries, and a statement whose value slot repeats its
%   variable is REDUNDANT but TRUE. The alternatives were worse:
%
%     * an empty `term.value` -> mustBeNonEmpty -> every Babu document
%       QUARANTINES. The gate would stay green (0 generic_file in all six
%       corpora) while the data it exists for was rejected.
%     * an `observation` with value kind `count` with an empty `count` block, which is what
%       migrators_j.private.jSorterOutput does for an opaque sorter directory.
%       It validates (`count.value` is optional) and the class name is FALSE:
%       a plasmid map is not a count of anything. A false class name survives
%       every gate we have.
%     * minting a `data_type` for "uninterpreted bytes". That is a MODEL call
%       (Rule 4, and T12's mint-of-last-resort test), and T13 has already
%       killed one container-named composite for this exact reason -- `array`
%       was removed because a bare payload container duplicates the body tier.
%       Proposing it is in scope; deciding it is not.
%
%   So: when a composite for an opaque payload exists, `term.value` drops and
%   the class name changes. Because the id is preserved, that is a class
%   rename, not a re-identification -- nothing downstream has to be found again.
%
%   ---------------------------------------------------------------------
%   WHAT THE FOLD LOSES, SAID PLAINLY
%   ---------------------------------------------------------------------
%   `date_created` and `date_updated` (MATLAB datenums, the source file's
%   filesystem timestamps) have NO home. The SIGNED data_body model
%   (did-schema/schemas/V_eta_data_body_model_plan.md, section 6) lists
%   format / compression / filename / content_hash / description and the
%   statement edge -- and no dates. They survive only on a REFUSED document.
%
%   This CONTRADICTS the team note's "THE ONE REMAINING BLOCKER IS ONE FIELD",
%   which named only `checksum`; the older build_v_eta.py (deleted 2026-10-21) comment had it right
%   ("no content_hash ... and no created/updated dates"). Two fields were
%   missing, not one. `checksum` is fixed -- opaque_body now declares
%   `content_hash` and this pass carries the MD5 into it. The dates are NOT,
%   and inventing a slot for them (stuffing them into `description`, or
%   re-purposing `base.datestamp`, which means when the DOCUMENT was made) is
%   the kind of convention that lives in a migrator and nowhere else.
%   SINCE 2026-10-25 A FILE THAT STATES EITHER DATE IS NOT FOLDED ([generic
%   stage is lossless], [partly placed is carried as v1], Jess Haley): it is
%   refused, counted as `report.refused_unplaced_dates`, and carried whole as
%   v1. (`report.date_fields_dropped`, which counted the dates a fold lost, is
%   gone: no fold loses them now.)
%
%   ---------------------------------------------------------------------
%   ONE MORE DIVERGENCE, REPORTED NOT REPAIRED
%   ---------------------------------------------------------------------
%   `opaque_body` declares its file slot `body_data`; the carried block names
%   `generic_file.ext`. The files block is moved VERBATIM, because the slot
%   name is how the stored bytes are found and renaming it in the manifest
%   without renaming the blob would lose them. `did2.validate.fileList` will
%   therefore report `opaque_body|body_data` declared-but-absent and
%   `opaque_body|generic_file.ext` present-but-undeclared. That audit is
%   REPORT-ONLY and non-gating, and the same divergence already exists on
%   migrators_j/image_stack.m:356 (source slot `imageStack` -> sampled_body).
%   It is one question -- what a body's file slot is called after a fold --
%   and it is not this fold's to answer alone.
%
%   Idempotent: a second run finds no `generic_file` and folds nothing.
%   TargetVersion accepts only 'V_eta' (any other target is an argument error).
%
%   ---------------------------------------------------------------------
%   THE STORE RECORDS -- fileReference -> an UNHELD opaque_body
%   ---------------------------------------------------------------------
%   THE DECISION. Jess, 2026-10-14 (DID-schema review/73/OPEN_ITEMS.md,
%   "Lightsheet migrator points", point 3; NO `TEAM-SIGN-OFF` line), under
%   signed #73 review item 25 (schemas/V_eta_spatial_transcriptomics_plan.md:
%   "An external file not held in the database ... is an UNHELD body of the
%   statement whose value it stores -- recorded by location, not ingested")
%   and `file_reference.decided_targets = ["opaque_body"]`. The pyramid
%   migrator makes no store body; the `fileReference` the pyramid names IS
%   the store body. POINT 4 (Jess, 2026-10-14) extends it to a SmartSPIM
%   pyramid: its fileReference (the folder of raw TIFF slices the levels were
%   stitched from) becomes an unheld opaque_body of the observation the same
%   way, with format TIFF, no keys and `redundant` false.
%
%   THE JOIN. +migrators_j/lightsheet_zarr_pyramid.m keeps the pyramid's id
%   on its observation and CARRIES three things there, all TRANSIENT: the v1
%   `source_file_id` edge verbatim, the full-resolution array's axes in
%   `data.dimensions` + `data.covariates` (OME-Zarr only; `keys` until
%   data_body AMENDMENT 6), and the pyramid's NGFF multiscales name and type
%   as CARRIED FIELDS of the observation in the run's migration report
%   (`pyramid_name`, `pyramid_type`; [pyramid type kept as text], Jess Haley,
%   2026-10-25), which this pass writes into the store body's description
%   as 'NGFF multiscales name "..."; NGFF multiscales type "..."' and then
%   removes from the report (migrationReport 'placedField'). Until [notes are
%   not storage] (Jess Haley, 2026-12-11) they rode as the TAIL of
%   `statement.notes`, after the label and NOTES_SEPARATOR; an observation
%   migrated then is still split at the separator. The label STAYS on the
%   observation (Jess 2026-10-15). WHICH SOURCE it is (OME-Zarr store or SmartSPIM
%   TIFF folder) is read here exactly as the migrator reads it, off the
%   pyramid's dtype: the observation's `value.source_data_type` is an NGFF
%   typestring ('<u2') for an OME-Zarr pyramid and absent for a SmartSPIM one
%   (its 'uint16' is canonical, so no source spelling is kept). A single-document
%   migrator cannot read the fileReference; this pass can, because both are in
%   the migrated batch (the resolveResponseParameters pattern: the migrator
%   re-homes the edge, the pass follows it and removes it). A CARRIER is an
%   observation (`observation` or `*_observation`) with a `source_file_id`
%   edge; the spatial-transcriptomics classes that DECLARE that edge are not
%   observations and are never touched.
%
%   THE FOLD, per carrier whose edge names exactly one `file_reference` in the
%   batch that no other carrier names:
%     the observation   loses the edge, the keys and the notes TAIL (id
%                       unchanged): notes is split at the LAST
%                       NOTES_SEPARATOR; the label before it stays as the
%                       observation's notes (notes removed only when that
%                       part is empty), the tail goes to the description
%     the body          opaque_body, base.id = THE fileReference's id (so
%                       every inbound edge to the record still resolves),
%                       owner_id = the observation; it REPLACES the
%                       fileReference in the batch
%       format          an ontology TERM since point 4 (data_body.format is
%                       a bound ontology_term, did-schema 877bbde):
%                       OME-Zarr EMPTY:0000259 (OME_ZARR_FORMAT below, the one
%                       place it is spelled) or TIFF EDAM:format_3591
%       redundant       false, stated, for a SmartSPIM folder (point 4)
%       filename        <- filename
%       files           member body_data_0 recorded BY LOCATION, not
%                       ingested: file_info.locations = {location =
%                       original_path, location_type 'file', ingest 0,
%                       delete_original 0} -- the record ndi.document/add_file
%                       writes for a file it does not take in, and the one
%                       NDI's Haley v2 import writes for a recording
%                       (sessionDocuments.m). DID-matlab has no other "not
%                       held" marker (item 34 of the spatial-transcriptomics
%                       review, did-schema's
%                       did_v2_spatial_transcriptomics_plan.md, asks for one;
%                       not built).
%       size_bytes      <- file_size, ONLY WHEN > 0: the fileReference schema
%                       says 0 means "not recorded", and makeSourceFile writes
%                       0 for every DIRECTORY -- which an OME-Zarr store is.
%       file_created    <- date_created, file_modified <- date_updated: MATLAB
%                       datenums, written 'yyyy-mm-ddTHH:MM:SS.FFF' with NO
%                       zone. The writer converts a datetime in the WRITING
%                       machine's local zone to a datenum, which drops the
%                       zone; stamping 'Z' here would claim UTC on the
%                       migrating machine's guess. 0 or NaN (makeSourceFile's
%                       "could not read it") is unrecorded and left out.
%       keys            moved from the observation, verbatim (OME-Zarr only)
%       description     what the source is, the carried notes tail (the
%                       NGFF multiscales name), and the checksum sentence
%                       below
%       content_hash    NEVER SET. Lightsheet L4 / L3(e): makeSourceFile
%                       computes an OME-Zarr store's checksum over its
%                       `.zattrs` file ONLY, so it is not a hash of the
%                       payload, which is what content_hash promises. The
%                       value and its algorithm are put in `notes`, with
%                       that explanation; `hash_algorithm` stays empty because
%                       it describes content_hash.
%   Both halves are re-validated through v1_to_v2 and accepted ONLY TOGETHER;
%   on a quarantine the originals stay.
%
%   REFUSALS, each counted, and each still STRIPS the carrier (the edge is
%   undeclared and the keys belong on bodies -- DID-schema point 2 -- so
%   nothing transient survives this pass; the keys and the notes tail are then
%   lost, the label stays, and `store_carriers_stripped` says how often):
%     store_refused_not_in_batch          the named id is not in the batch
%     store_refused_not_a_file_reference  it names a document of another class
%     store_refused_shared                two carriers name one record (one
%                                         body cannot have two owners)
%     store_refused_no_original_path      the record has no location to keep
%   ---------------------------------------------------------------------
%   THE SESSION TIME REFERENCES (point 1, Jess 2026-10-14, option A)
%   ---------------------------------------------------------------------
%   A document a migrator could not anchor in time carries a TRANSIENT marker
%   edge (did2.convert.mintSessionDuring('marker'), valued with the document's
%   own id). This pass hands every marked document to
%   did2.convert.mintSessionDuring, which finds the batch's session document
%   for its base.session_id (resolveSessionAnchors' lookup), mints a
%   relative_time_reference 'intervalDuring' it, points the document's
%   time_reference_id there and removes the marker on every path. No session
%   document: no reference, counted (observations_without_session). The minted
%   references are validated with the rest and appended to the batch.
%
%   ---------------------------------------------------------------------
%   THE LEVELS -- the pyramid's units and channel names (point 8)
%   ---------------------------------------------------------------------
%   Jess, 2026-10-14. A v1 level carries only `voxel_size_units`; the per-axis
%   `axes_units` (a `t` unit among them) and the `channel_names` exist only on
%   the pyramid. The pyramid migrator carries them on its observation as the
%   full-resolution keys (for EVERY pyramid, OME-Zarr or SmartSPIM, with or
%   without a source). For every `sampled_body` whose owner_id is such an
%   observation this pass copies the `t` unit onto the level's `t` key
%   (scaling the level's raw origin/spacing by the same factor the pyramid's
%   were), names the `c` positions by channel when the counts agree, and
%   CHECKS z/y/x units: a disagreement is counted, never overwritten. The
%   observation's carried keys are then removed, as the store fields are. A
%   level body whose owner is not in the batch keeps its keys and is counted.
%   Counters: level_bodies_seen / _completed / _without_pyramid,
%   level_unit_disagreements, level_completion_quarantined. This touches only
%   documents +migrators_j/lightsheet_zarr_level already emitted, so it adds
%   no BATCH-PASS line: the class is credited to that migrator.
%
%   A `file_reference` NO carrier names is left exactly as it is (a
%   passthrough; the `.gef` sources are a separate build) and counted in
%   `store_records_left_passthrough`.
%
%   A `file_reference` PASS 1 CARRIED AS v1 IS NOT FOLDED (Decided by Jess
%   Haley, 2026-10-27 [carried file references are not folded], did-schema
%   V_eta_go_forward_class_audit.md). A carried document is the untouched v1
%   source, stamped 'did_v1' by v1_to_v2 (did2.schema.isV1Stamp 'Explicit',
%   the mark did2.validate.silentLoss and did2.convert.roundtrip.check read);
%   folding it would leave it half-converted under a carry note that says it
%   was kept whole. It is left exactly as it is, counted in
%   `store_records_carried_as_v1`, and a carrier naming it is not folded
%   either (`store_skipped_carried_as_v1`): the pyramid's observation KEEPS
%   its `source_file_id` edge to the unchanged v1 document, and its notes
%   whole (the NGFF name in the tail has no store body to go to); only its
%   carried dimensions and covariates go, after the level completion has read
%   them, as on every other carrier.
%
%   See also: did2.convert.v1_to_v2,
%   did2.unittest.testFoldGenericFiles, did2.unittest.testBatchPassWiring.

arguments
    result (1,1) struct
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.TargetVersion (1,:) char {mustBeMember(options.TargetVersion, {'did_v2'})} = 'did_v2'
end
% a batch pass of the migration whose output it is given: the sessions of
% the documents it builds are noted (did2.convert.sessionLedger 'pass')
closeLedgerPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
% the NGFF text each pyramid observation carries in the run's migration report
% ([notes are not storage]), read before this pass revalidates anything: a
% v1_to_v2 call with no run writer begins a run of its own
storeTexts = reportedStoreTexts(result);
% Ids this pass mints are derived from their source document's id and role,
% counted in one context for the run (did2.convert.mintId; practice (b) of
% [migration reliability practices], Jess Haley, 2026-10-26).
mintDepth = did2.convert.mintId('-depth');
did2.convert.mintId('-push', '');
restoreMint = onCleanup(@() did2.convert.mintId('-popto', mintDepth));
% field names follow options.SchemaCache (did2.schema.migrationCache)
restoreMigrationCache = did2.schema.migrationCache('use', options.SchemaCache); %#ok<NASGU>

% The T19 TermRegistry check is left as the caller set it (armed by default),
% so a term this pass builds that the registry does not hold is an error,
% did2:build:unregisteredTerm (it is still collected when
% did2.build.unregisteredTerms('-collect') is on). [early migration pieces
% fixed] item 3 (Jess Haley, 2026-10-26, did-schema
% did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486): the check stays on
% during migration. This pass builds no unregistered term in DID-matlab's
% Test code (unit tests and corpora), Quick migrator and did2.build runs or
% in NDI-matlab's No Cloud, end-to-end, assemblers and Dab runs (checked on
% VH-Lab/DID-matlab#526), so it does not turn the check off;
% did2.convert.v1_to_v2 and resolveResponseParameters, the batch pass that
% still builds unregistered terms, do; migrationRecord, resolveDeferredBaths
% and resolveEpochProbemap leave it as set since the 2026-11-30 decisions
% ([migration record writes no format parameters], [bath terms checked,
% unregistered baths carried], [no stimulator manipulation on a carried row]).
% [V2 builder refuses retired] holds here too: strictMode 'RetiredClasses' is
% left as the caller set it (armed by default), so no step of the migration
% builds a document of a retire class. Its exception for the generic migration
% (2026-10-24) is removed by [retired classes leave V2] step (4) (Jess Haley,
% 2026-10-25), once the corpora showed nothing needs it.

% DENOMINATOR FIRST AND UNCONDITIONALLY (Operating Rule 5). The report is
% attached BEFORE a single document is read, so "the pass never ran" and "the
% pass ran and found nothing" can never print the same. `ran` is the
% discriminator; the counts are meaningless while it is false.
report = struct( ...
    'pass',                          'did2.convert.foldGenericFiles', ...
    'documents_inspected',           0, ...
    'documents_unreadable',          0, ...
    'generic_files_seen',            0, ...
    'ontology_labels_seen',          0, ...
    'labels_pointing_at_a_file',     0, ...
    'files_folded',                  0, ...
    'refused_no_label',              0, ...
    'refused_ambiguous_label',       0, ...
    'refused_label_node_empty',      0, ...
    'refused_no_document_id',        0, ...
    'refused_referent_not_in_batch', 0, ...
    'refused_unplaced_dates',        0, ...
    'refused_no_format',             0, ...
    'refused_carried_as_v1',         0, ...
    'refused_total',                 0, ...
    'fold_quarantined',              0, ...
    'labels_deleted',                0, ...
    'labels_modified',               0, ...
    'store_records_seen',            0, ...
    'store_carriers_seen',           0, ...
    'stores_folded',                 0, ...
    'stores_folded_ome_zarr',        0, ...
    'stores_folded_tiff_folder',     0, ...
    'store_refused_total',           0, ...
    'store_refused_not_in_batch',    0, ...
    'store_refused_not_a_file_reference', 0, ...
    'store_refused_shared',          0, ...
    'store_refused_no_original_path', 0, ...
    'store_carriers_stripped',       0, ...
    'store_fold_quarantined',        0, ...
    'store_records_left_passthrough', 0, ...
    'store_records_carried_as_v1',   0, ...
    'store_skipped_carried_as_v1',   0, ...
    'store_checksums_to_description', 0, ...
    'store_sizes_unrecorded',        0, ...
    'level_bodies_seen',             0, ...
    'level_bodies_completed',        0, ...
    'level_unit_disagreements',      0, ...
    'level_bodies_without_pyramid',  0, ...
    'level_completion_quarantined',  0, ...
    'pyramid_key_units_name_only',   0, ...
    'session_references_marked',     0, ...
    'session_references_minted',     0, ...
    'observations_without_session',  0, ...
    'session_references_ambiguous',  0, ...
    'session_references_quarantined', 0, ...
    'ran',                           false);
result.generic_file_fold = report;

if ~isfield(result, 'migrated') || isempty(result.migrated)
    report.ran = true;
    result.generic_file_fold = report;
    return;
end
report.ran = true;

docs = result.migrated;
n = numel(docs);
report.documents_inspected = n;

% --- read every document once ----------------------------------------------
% A document this cannot read is COUNTED, never dropped.
bodies    = cell(1, n);
classes   = repmat({''}, 1, n);
docIds    = repmat({''}, 1, n);
for k = 1:n
    try
        b = docs{k}.toStruct();
        bodies{k}  = b;
        classes{k} = classNameOf(b);
        docIds{k}  = baseField(b, 'id');
    catch
        report.documents_unreadable = report.documents_unreadable + 1;
    end
end

% --- index ids present, and the labels that point at a generic_file ---------
idsPresent = containers.Map('KeyType', 'char', 'ValueType', 'logical');
genericIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:n
    if ~isempty(docIds{k}); idsPresent(docIds{k}) = true; end
    if strcmp(classes{k}, 'generic_file') && ~isempty(docIds{k})
        genericIdx(docIds{k}) = k;
    end
end
% double(), NOT genericIdx.Count. `containers.Map.Count` is a **uint64**, and
% this line shipped without the cast: fixture run 31496802183, job 93796494861,
%
%     verifyEqual failed.
%     --> Classes do not match.
%         Actual Class:   uint64
%         Expected Class: double
%
% Every other counter in this report is a double, so an unconverted Count made
% ONE field of the struct a different numeric type from its neighbours -- which
% jsonencode would have hidden in the artifact and any strict comparison
% downstream would have tripped on later, further from the cause. Fixed at the
% source rather than by loosening the assertion.
report.generic_files_seen = double(genericIdx.Count);

% A label is matched to its target ONLY when the target is a generic_file in
% this batch. Every other label -- the ~7,007 that are not about a file, and
% any whose target is out of batch -- is not even looked up, and none is
% touched either way. A label is found under either class name
% (did2.convert.isOntologyLabelClass): `ontologyLabel` as v1 writes it and pass
% 1 now hands it over (did2.convert.rawV1Classes), or the renamed
% `ontology_label`; its block is read in the same two spellings.
labelNode  = containers.Map('KeyType', 'char', 'ValueType', 'char');
labelCount = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:n
    if ~did2.convert.isOntologyLabelClass(classes{k}); continue; end
    report.ontology_labels_seen = report.ontology_labels_seen + 1;
    targetId = depValueOf(bodies{k}, 'document_id');
    if isempty(targetId) || ~isKey(genericIdx, targetId); continue; end
    report.labels_pointing_at_a_file = report.labels_pointing_at_a_file + 1;
    if isKey(labelCount, targetId)
        labelCount(targetId) = labelCount(targetId) + 1;
    else
        labelCount(targetId) = 1;
        labelBlock = blockOf(bodies{k}, 'ontology_label');
        if isempty(fieldnames(labelBlock))
            labelBlock = blockOf(bodies{k}, 'ontologyLabel');
        end
        labelNode(targetId)  = charField(labelBlock, {'ontology_node', 'ontologyNode'});
    end
end

% A generic_file PASS 1 CARRIED AS v1 is not folded. Pass 1 hands every
% generic_file on as v1 (stamped did_v1, [ensemble and generic_file checked as
% v1], Jess Haley, 2026-11-01), so the stamp cannot tell a carried one (a field
% outside its NDI template, carry-100; an edge to a carried document, carry-064)
% from one handed on to this fold: pass 1's per-source record can
% (result.source_outputs, `carried`). Folding a carried one would leave it
% half-converted under a carry note that says it was kept whole.
carriedSourceIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
if isfield(result, 'source_outputs') && isstruct(result.source_outputs) ...
        && isfield(result.source_outputs, 'carried')
    for k = 1:numel(result.source_outputs)
        so = result.source_outputs(k);
        if so.carried && ~isempty(so.id)
            carriedSourceIds(char(so.id)) = true;
        end
    end
end

% --- fold every generic_file that can be folded honestly --------------------
rebuilt    = {};      % the new bodies, statement and body interleaved
changedIdx = [];      % index into docs of the source each PAIR replaces
pairBodyId = {};      % the fresh opaque_body id of each pair
pairAnchorId = {};    % the session time reference each statement names (#88)
noFormatIds = {};    % [generic file with no format needs mapping]: carried, noted
fileIds = genericIdx.keys();
for f = 1:numel(fileIds)
    id  = fileIds{f};
    k   = genericIdx(id);
    b   = bodies{k};
    blk = blockOf(b, 'generic_file');

    if isKey(carriedSourceIds, id)
        report.refused_carried_as_v1 = report.refused_carried_as_v1 + 1;
        continue;
    end
    subjectId = depValueOf(b, 'document_id');
    if isempty(subjectId)
        report.refused_no_document_id = report.refused_no_document_id + 1;
        continue;
    end
    if ~isKey(idsPresent, subjectId)
        % `subject_id` is REQUIRED on the statement while the source's
        % `document_id` was optional, so folding an unresolvable referent would
        % turn a quiet passthrough into a dangling REQUIRED edge. Refusing
        % leaves the document exactly as the corpus is green with today. In a
        % subset/discovery batch this is the expected answer, not a defect --
        % the same stance jSessionAnchor's note records.
        report.refused_referent_not_in_batch = ...
            report.refused_referent_not_in_batch + 1;
        continue;
    end
    if ~isKey(labelCount, id)
        report.refused_no_label = report.refused_no_label + 1;
        continue;
    end
    if labelCount(id) > 1
        % Two labels on one file is two answers to "what is this". Refuse
        % rather than take the first: a guessed `variable` is the queryable
        % identity of the statement and would be indistinguishable from a read
        % one afterwards.
        report.refused_ambiguous_label = report.refused_ambiguous_label + 1;
        continue;
    end
    node = labelNode(id);
    if isempty(node)
        report.refused_label_node_empty = report.refused_label_node_empty + 1;
        continue;
    end
    % [generic stage is lossless] and [partly placed is carried as v1] (Jess
    % Haley, 2026-10-25, did-schema V_eta_go_forward_class_audit.md): the fold
    % has no place for `date_created` / `date_updated` (see "WHAT THE FOLD
    % LOSES" above), so a file that states either is not folded: it is left
    % exactly as it is and carried whole as v1, counted here.
    % Both spellings: pass 1 hands a `generic_file` on as v1 writes it
    % (`dateCreated`, `dateUpdated`; [ensemble and generic_file checked as v1],
    % Jess Haley, 2026-11-01); the snake_case pair is what the deleted rename
    % pass wrote.
    if ~isempty(charField(blk, {'date_created', 'dateCreated'})) ...
            || ~isempty(charField(blk, {'date_updated', 'dateUpdated'})) ...
            || isNumericField(blk, 'date_created') ...
            || isNumericField(blk, 'date_updated') ...
            || isNumericField(blk, 'dateCreated') ...
            || isNumericField(blk, 'dateUpdated')
        report.refused_unplaced_dates = report.refused_unplaced_dates + 1;
        continue;
    end
    % [generic file with no format needs mapping] (Decided by Jess Haley,
    % 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md): a
    % v1 generic_file whose formatOntology is empty (NDI's
    % +gene/makeSourceFile.m and +lightsheet/makeSourceFile.m default it to
    % '') is carried whole as v1 under carry-179 (needs_mapping, document
    % level), resolved by the dataset's import stating the format. An
    % opaque_body requires a format, and the migration writes no "generic
    % file" name for one (it did until this decision).
    if isempty(strtrim(charField(blk, {'format_ontology', 'formatOntology'})))
        report.refused_no_format = report.refused_no_format + 1;
        noFormatIds{end+1} = id; %#ok<AGROW>
        continue;
    end

    bodyId = did2.convert.mintId('opaque_body', id);   % derived (practice (b))
    [stmt, anchor] = makeStatement(b, node, subjectId);
    rebuilt{end+1} = stmt;                                    %#ok<AGROW>
    rebuilt{end+1} = makeOpaqueBody(b, blk, bodyId, id);      %#ok<AGROW>
    rebuilt{end+1} = anchor;                                  %#ok<AGROW>
    changedIdx(end+1) = k;                                    %#ok<AGROW>
    pairBodyId{end+1} = bodyId;                               %#ok<AGROW>
    pairAnchorId{end+1} = did2.document.idOf(anchor);                     %#ok<AGROW>
end

report.refused_total = report.refused_no_label ...
    + report.refused_ambiguous_label ...
    + report.refused_label_node_empty ...
    + report.refused_no_document_id ...
    + report.refused_referent_not_in_batch ...
    + report.refused_unplaced_dates ...
    + report.refused_no_format ...
    + report.refused_carried_as_v1;

if isempty(changedIdx)
    result = noteNoFormatCarries(result, noFormatIds);
    [result, report] = foldStoreRecords(result, report, options, storeTexts);
    result.generic_file_fold = report;
    return;
end

% --- validate through the same door every other pass uses -------------------
% The bodies are tagged schema_version == TargetVersion, so v1_to_v2
% short-circuits them (isAlreadyTarget) to validate. A pair
% is accepted ONLY IF BOTH HALVES SURVIVE: a statement without its bytes, or
% bytes with no statement to hang off, is worse than an unfolded document.
out = did2.convert.v1_to_v2(rebuilt, ...
    'Validate',      options.Validate, ...
    'SchemaCache',   options.SchemaCache, ...
    'TargetVersion', options.TargetVersion);

produced = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(out.migrated)
    try
        produced(did2.document.idOf(out.migrated{k})) = out.migrated{k};
    catch
    end
end

appended = {};
for j = 1:numel(changedIdx)
    stmtId = docIds{changedIdx(j)};      % PRESERVED: the source's own id
    bodyId = pairBodyId{j};
    anchorId = pairAnchorId{j};
    if isempty(stmtId) || ~isKey(produced, stmtId) || ~isKey(produced, bodyId) ...
            || ~isKey(produced, anchorId)
        % Degrade to "not folded": the ORIGINAL stays in the batch.
        report.fold_quarantined = report.fold_quarantined + 1;
        continue;
    end
    docs{changedIdx(j)} = produced(stmtId);
    appended{end+1} = produced(bodyId); %#ok<AGROW>
    appended{end+1} = produced(anchorId); %#ok<AGROW>
    report.files_folded = report.files_folded + 1;
end

if ~isempty(out.quarantine)
    if isfield(result, 'quarantine') && ~isempty(result.quarantine)
        result.quarantine = [result.quarantine, out.quarantine];
    else
        result.quarantine = out.quarantine;
    end
end

result.migrated = [docs, appended];
result.migrated = did2.convert.keepTimesOnce(result.migrated);   % the time model's shared times (did-schema #306)
result.summary = recountSummary(result);
% recorded after this pass's v1_to_v2 call, which resets the note buffer
result = noteNoFormatCarries(result, noFormatIds);
[result, report] = foldStoreRecords(result, report, options, storeTexts);
result.generic_file_fold = report;
end

function result = noteNoFormatCarries(result, ids)
%NOTENOFORMATCARRIES The `carried_as_v1` note of each generic_file in IDS (an
%   empty formatOntology, left in the batch as pass 1 handed it on, stamped
%   'did_v1'), merged into RESULT.summary.migration_notes ([generic file with
%   no format needs mapping], Jess Haley, 2026-11-30; register row carry-179).
if isempty(ids); return; end
did2.convert.reportNote('reset');
for k = 1:numel(ids)
    % carry-register: carry-179
    did2.convert.reportNote('carried_as_v1', 'generic_file', ids{k}, ...
        ['[carry-179] needs_mapping: generic_file.formatOntology is empty, and ' ...
         'an opaque_body requires a format ([generic file with no format ' ...
         'needs mapping]: the dataset''s import states it)']);
end
fresh = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
if ~isfield(result, 'summary') || ~isstruct(result.summary)
    result.summary = struct();
end
old = struct();
if isfield(result.summary, 'migration_notes')
    old = result.summary.migration_notes;
end
result.summary.migration_notes = did2.convert.reportNote('merge', old, fresh);
end

% ===================== the store records =================================

function [result, report] = foldStoreRecords(result, report, options, storeTexts)
%FOLDSTORERECORDS fileReference -> an UNHELD opaque_body of the observation
%   whose transient `source_file_id` edge names it, and (point 8) the pyramid's
%   per-axis units and channel names onto the keys of each of its levels'
%   sampled_bodies. See the header, "THE STORE RECORDS" and "THE LEVELS".
%   Every counter is a `store_*` or `level_*` field of REPORT.
arguments
    result (1,1) struct
    report (1,1) struct
    options (1,1) struct
    storeTexts = containers.Map('KeyType', 'char', 'ValueType', 'any')
end

docs = result.migrated;
n = numel(docs);
bodies  = cell(1, n);
classes = repmat({''}, 1, n);
docIds  = repmat({''}, 1, n);
for k = 1:n
    try
        b = docs{k}.toStruct();
        bodies{k}  = b;
        classes{k} = classNameOf(b);
        docIds{k}  = baseField(b, 'id');
    catch
        % already counted by the generic_file half's read of the same batch
    end
end

idIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:n
    if ~isempty(docIds{k}); idIdx(docIds{k}) = k; end
end
isRecord = cellfun(@did2.convert.isFileReferenceClass, classes);   % both spellings
report.store_records_seen = sum(isRecord);
% [carried file references are not folded] (Jess Haley, 2026-10-27): a record
% pass 1 carried as v1 is stamped 'did_v1'
isCarriedRecord = false(1, n);
for k = find(isRecord)
    isCarriedRecord(k) = did2.schema.isV1Stamp(bodies{k}, 'Explicit', true);
end
report.store_records_carried_as_v1 = sum(isCarriedRecord);

% --- POINT 1: mint the session time references the migrators marked --------
% Done first, on the structs, so every later step (stripping the store and key
% carriers) works on documents that already carry their minted edge.
MARKER = did2.convert.mintSessionDuring('marker');
marked = [];
for k = 1:n
    if hasEdge(bodies{k}, MARKER); marked(end+1) = k; end %#ok<AGROW>
end
[bodies, sessionRefs, mintRep] = did2.convert.mintSessionDuring(bodies, classes, marked, ...
    struct('SchemaCache', options.SchemaCache));
for f = reshape(fieldnames(mintRep), 1, [])
    report.(f{1}) = report.(f{1}) + mintRep.(f{1});
end

% --- the carriers: what the pyramid migrator left on its observation --------
% A STORE carrier names a record through `source_file_id`; a KEY carrier holds
% the full-resolution dimensions + covariates (point 8: they carry the
% pyramid's axes_units and channel_names to its levels; `keys` until did-schema
% data_body AMENDMENT 6). Only lightsheet_zarr_pyramid writes an observation
% with `data_body` true AND dimensions, so the rule cannot reach another
% class's documents.
carriers = [];
keyCarrier = false(1, n);
named = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:n
    c = classes{k};
    if ~(strcmp(c, 'observation') || endsWith(c, '_observation')); continue; end
    target = depValueOf(bodies{k}, 'source_file_id');
    keyCarrier(k) = carriesKeys(bodies{k});
    if isempty(target)
        continue;
    end
    carriers(end+1) = k; %#ok<AGROW>
    if isKey(named, target)
        named(target) = named(target) + 1;
    else
        named(target) = 1;
    end
end
report.store_carriers_seen = numel(carriers);
for k = find(isRecord)
    if ~isKey(named, docIds{k})
        report.store_records_left_passthrough = report.store_records_left_passthrough + 1;
    end
end
strip = unique([carriers, find(keyCarrier)]);

% --- THE LEVELS (point 8): every sampled_body owned by a key carrier ---------
pyramidKeys = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = find(keyCarrier)
    pyramidKeys(docIds{k}) = struct( ...
        'dimensions', {blockFieldOf(bodies{k}, 'dimensions')}, ...
        'covariates', {blockFieldOf(bodies{k}, 'covariates')});
    % Point 10: a unit with no unambiguous OM mapping stays name-only; COUNT it.
    carried = pyramidKeys(docIds{k});   % a Map value is indexed one level at a time
    pk = keyCells(carried.covariates);
    for i = 1:numel(pk)
        if isfield(pk{i}, 'unit') && isstruct(pk{i}.unit) ...
                && (~isfield(pk{i}.unit, 'node') || isempty(pk{i}.unit.node)) ...
                && isfield(pk{i}.unit, 'name') && ~isempty(pk{i}.unit.name)
            report.pyramid_key_units_name_only = report.pyramid_key_units_name_only + 1;
        end
    end
end
levelIdx = [];
for k = 1:n
    if ~strcmp(classes{k}, 'sampled_body'); continue; end
    owner = depValueOf(bodies{k}, 'owner_id');
    if isempty(owner); continue; end
    if isKey(pyramidKeys, owner)
        levelIdx(end+1) = k; %#ok<AGROW>
    elseif ~isKey(idIdx, owner) && isLightsheetLevelBody(bodies{k})
        % its pyramid is not in this batch: the level keeps its own axes
        report.level_bodies_without_pyramid = report.level_bodies_without_pyramid + 1;
    end
end
report.level_bodies_seen = numel(levelIdx);

if isempty(strip) && isempty(levelIdx) && isempty(marked)
    return;
end

% --- build the replacements -----------------------------------------------
rebuilt = {};
plan = struct('obsIdx', {}, 'recIdx', {}, 'obsId', {}, 'recId', {}, 'omeZarr', {});
for c = 1:numel(strip)
    k = strip(c);
    obs = bodies{k};
    target = depValueOf(obs, 'source_file_id');
    carriedTarget = ~isempty(target) && isKey(idIdx, target) ...
        && isCarriedRecord(idIdx(target));
    % a carrier naming a carried record keeps its edge and its notes
    [obsStripped, keys, notes] = stripCarrier(obs, carriedTarget);
    if isempty(notes)
        % [notes are not storage] (Jess Haley, 2026-12-11): the pyramid
        % migrator carries the NGFF name and type as carried fields in the
        % run's migration report, no longer in the notes tail (which is still
        % split above, for a pyramid migrated before)
        if isKey(storeTexts, docIds{k})
            notes = storeTexts(docIds{k});
        end
    end
    recIdx = 0;
    if isempty(target)
        % a key carrier only: nothing to fold, its transient axes go
    elseif ~isKey(idIdx, target)
        report.store_refused_not_in_batch = report.store_refused_not_in_batch + 1;
    elseif ~did2.convert.isFileReferenceClass(classes{idIdx(target)})
        report.store_refused_not_a_file_reference = ...
            report.store_refused_not_a_file_reference + 1;
    elseif carriedTarget
        % [carried file references are not folded]: the record stays the
        % untouched v1 document and the pyramid keeps its link to it
        report.store_skipped_carried_as_v1 = report.store_skipped_carried_as_v1 + 1;
    elseif named(target) > 1
        report.store_refused_shared = report.store_refused_shared + 1;
    else
        rec = bodies{idIdx(target)};
        blk = recordBlock(rec);
        location = charField(blk, {'original_path', 'originalPath'});
        if isempty(location)
            report.store_refused_no_original_path = ...
                report.store_refused_no_original_path + 1;
        else
            recIdx = idIdx(target);
            isOmeZarr = isNgffSource(obs);
            [body, hadChecksum, sizeKnown] = makeStoreBody(rec, blk, location, ...
                docIds{k}, keys, notes, isOmeZarr);
            % the store body's description now holds them: placed
            did2.convert.migrationReport('placedField', docIds{k}, 'pyramid_name');
            did2.convert.migrationReport('placedField', docIds{k}, 'pyramid_type');
            report.store_checksums_to_description = ...
                report.store_checksums_to_description + double(hadChecksum);
            report.store_sizes_unrecorded = ...
                report.store_sizes_unrecorded + double(~sizeKnown);
        end
    end
    rebuilt{end+1} = obsStripped; %#ok<AGROW>
    if recIdx > 0
        rebuilt{end+1} = body; %#ok<AGROW>
    elseif ~isempty(target) && ~carriedTarget
        report.store_carriers_stripped = report.store_carriers_stripped + 1;
    end
    plan(end+1) = struct('obsIdx', k, 'recIdx', recIdx, ...
        'obsId', docIds{k}, 'recId', target, ...
        'omeZarr', recIdx > 0 && isNgffSource(obs)); %#ok<AGROW>
end
for k = setdiff(marked, strip)
    % a marked document that carries nothing else (the version assertion,
    % or an observation already stripped of nothing): it changed, so it is
    % rebuilt like every other
    rebuilt{end+1} = bodies{k}; %#ok<AGROW>
    plan(end+1) = struct('obsIdx', k, 'recIdx', 0, 'obsId', docIds{k}, ...
        'recId', '', 'omeZarr', false); %#ok<AGROW>
end
refIds = cell(1, numel(sessionRefs));
for r = 1:numel(sessionRefs)
    rebuilt{end+1} = sessionRefs{r}; %#ok<AGROW>
    refIds{r} = did2.document.idOf(sessionRefs{r});
end

report.store_refused_total = report.store_refused_not_in_batch ...
    + report.store_refused_not_a_file_reference ...
    + report.store_refused_shared ...
    + report.store_refused_no_original_path;

levelPlan = struct('idx', {}, 'id', {});
for j = 1:numel(levelIdx)
    k = levelIdx(j);
    lvl = bodies{k};
    pk = pyramidKeys(depValueOf(lvl, 'owner_id'));
    [lvl, changed, disagreements] = completeLevelKeys(lvl, pk);
    report.level_unit_disagreements = report.level_unit_disagreements + disagreements;
    if ~changed; continue; end
    rebuilt{end+1} = lvl; %#ok<AGROW>
    levelPlan(end+1) = struct('idx', k, 'id', docIds{k}); %#ok<AGROW>
end

% --- validate through the same door every other pass uses ------------------
out = did2.convert.v1_to_v2(rebuilt, ...
    'Validate',      options.Validate, ...
    'SchemaCache',   options.SchemaCache, ...
    'TargetVersion', options.TargetVersion);
produced = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(out.migrated)
    try
        produced(did2.document.idOf(out.migrated{k})) = out.migrated{k};
    catch
    end
end
for j = 1:numel(plan)
    p = plan(j);
    tr = depValueOf(bodies{p.obsIdx}, 'time_reference_id');
    refLost = ~isempty(tr) && any(strcmp(tr, refIds)) && ~isKey(produced, tr);
    if ~isKey(produced, p.obsId) || (p.recIdx > 0 && ~isKey(produced, p.recId)) || refLost
        % Degrade to "not folded": the ORIGINALS stay, carrier included. A
        % minted reference that did not validate takes its document with it,
        % so no edge is left naming a reference that is not in the batch.
        report.store_fold_quarantined = report.store_fold_quarantined + 1;
        continue;
    end
    docs{p.obsIdx} = produced(p.obsId);
    if p.recIdx > 0
        % The body takes the record's id AND its slot: no duplicate id, ever.
        docs{p.recIdx} = produced(p.recId);
        report.stores_folded = report.stores_folded + 1;
        if p.omeZarr
            report.stores_folded_ome_zarr = report.stores_folded_ome_zarr + 1;
        else
            report.stores_folded_tiff_folder = report.stores_folded_tiff_folder + 1;
        end
    end
end
for j = 1:numel(levelPlan)
    p = levelPlan(j);
    if ~isKey(produced, p.id)
        report.level_completion_quarantined = report.level_completion_quarantined + 1;
        continue;
    end
    docs{p.idx} = produced(p.id);
    report.level_bodies_completed = report.level_bodies_completed + 1;
end
if ~isempty(out.quarantine)
    if isfield(result, 'quarantine') && ~isempty(result.quarantine)
        result.quarantine = [result.quarantine, out.quarantine];
    else
        result.quarantine = out.quarantine;
    end
end
appendRefs = {};
for r = 1:numel(refIds)
    if isKey(produced, refIds{r})
        appendRefs{end+1} = produced(refIds{r}); %#ok<AGROW>
    else
        report.session_references_quarantined = report.session_references_quarantined + 1;
    end
end
result.migrated = [docs, appendRefs];
result.migrated = did2.convert.keepTimesOnce(result.migrated);   % the time model's shared times (did-schema #306)
result.summary = recountSummary(result);
end

function tf = hasEdge(b, name)
arguments
    b % a migrated body, or [] where it could not be read
    name {mustBeText}
end

tf = false;
if ~isstruct(b) || ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
deps = b.depends_on;
if iscell(deps); deps = [deps{:}]; end
tf = any(arrayfun(@(d) isfield(d, 'name') && strcmp(d.name, name), deps));
end

function tf = carriesKeys(obs)
%CARRIESKEYS An observation holding its value in bodies (data_body true) that
%   still carries `dimensions` (`keys` until data_body AMENDMENT 6): the
%   pyramid migrator's transient carry (point 8).
arguments
    obs (1,1) struct
end

tf = false;
v = blockFieldOf(obs, 'data_body');
if isempty(v)
    % the flag's name on a schema where it is `external` (did-schema
    % [data_body flag is external], Jess Haley, 2026-12-01; the flat schema)
    v = blockFieldOf(obs, 'external');
end
if ~(islogical(v) || isnumeric(v)) || isempty(v) || ~v(1); return; end
k = blockFieldOf(obs, 'dimensions');
tf = ~isempty(k);
end

function tf = isLightsheetLevelBody(b)
%ISLIGHTSHEETLEVELBODY A level body's dimensions name t/c/z/y/x-style axes;
%   used only to count levels whose pyramid is out of the batch (a
%   sampled_body of another family is not a lightsheet level and is not
%   counted). An axis is found by its DIMENSION'S TERM name (data_body
%   AMENDMENT 6; the key's variable before).
arguments
    b (1,1) struct
end

tf = false;
dims = keyCells(blockFieldOf(b, 'dimensions'));
if isempty(dims); return; end
names = cellfun(@dimensionName, dims, 'UniformOutput', false);
tf = all(ismember(names, {'time', 'channel', 'z', 'y', 'x'})) ...
    && any(ismember(names, {'z', 'y', 'x'}));
end

function [lvl, changed, disagreements] = completeLevelKeys(lvl, pyramidKeys)
%COMPLETELEVELKEYS Point 8 (Jess 2026-10-14): a v1 level carries only
%   voxel_size_units, so its `t` covariate has no unit and its `c` covariate
%   no covariate (its positions are only 0..n-1, not written since Jess Haley
%   2026-10-22 [covariate rules named], 6.2a). The pyramid's have both. Copy
%   the t unit (scaling the level's raw origin/spacing exactly as the
%   pyramid's were scaled), name the c positions by channel when the counts
%   agree (a new covariate along the level's channel dimension), and CHECK z/y/x units --
%   a disagreement is counted, never overwritten.
%
%   did-schema data_body AMENDMENT 6 (`keys` until 2026-10-22): an axis is
%   FOUND BY ITS DIMENSION'S TERM name ('time', 'channel', 'z', ...), and what
%   is read and completed is the COVARIATE along exactly that dimension
%   (jLightsheetAxes writes one per axis, its variable the same term).
arguments
    lvl (1,1) struct
    pyramidKeys % struct {dimensions, covariates} of the pyramid's full-resolution array
end

changed = false;
disagreements = 0;
[blockName, rawDims] = blockWith(lvl, 'dimensions');
if isempty(rawDims); return; end
lc = keyCells(blockFieldOf(lvl, 'covariates'));
la = axisCells(rawDims, lc);
pa = axisCells(pyramidKeys.dimensions, keyCells(pyramidKeys.covariates));
if isempty(la) || isempty(pa); return; end
pNames = cellfun(@(a) a.name, pa, 'UniformOutput', false);
for i = 1:numel(la)
    name = la{i}.name;
    j = find(strcmp(pNames, name), 1);
    if ~isempty(j) && strcmp(name, 'channel') && isempty(la{i}.cov) ...
            && ~isempty(pa{j}.cov)
        % The level's channel axis is a bare dimension: its positions were
        % only 0..n-1, which is not written (Jess Haley 2026-10-22
        % [covariate rules named], 6.2a). The pyramid's channel names become
        % its covariate, along this dimension: a `text` covariate, variable
        % NCIT:C25364 "Identifier" ([lightsheet channel names are
        % identifiers], Jess Haley, 2026-12-03), or, from a pyramid migrated
        % before that, name-only `term`s.
        [form, names] = channelNamesOf(pa{j}.cov);
        if ~isempty(form) && numel(labelList(names)) == double(la{i}.n)
            lc{end+1} = struct('variable', pa{j}.cov.variable, 'along', i - 1, ...
                form, {names}); %#ok<AGROW>
            changed = true;
            continue;
        end
    end
    if isempty(j) || isempty(la{i}.cov) || isempty(pa{j}.cov); continue; end
    P = pa{j}.cov;
    L = la{i}.cov;
    switch name
        case 'time'
            if ~hasUnit(L) && hasUnit(P)
                L.unit = P.unit;
                converted = isfield(P, 'source_unit') && ~isempty(sourceSpelling(P.source_unit));
                if converted
                    L.source_unit = P.source_unit;
                    factor = scaleOf(P);
                    if isfield(L, 'origin') && isnumeric(L.origin) && ~isempty(L.origin) ...
                            && isfield(L, 'spacing') && isnumeric(L.spacing) && ~isempty(L.spacing)
                        % the numeric shape ([one shape for measured
                        % numbers], Jess Haley, 2026-11-17): flat origin and
                        % spacing beside source_origin and source_spacing;
                        % an old {value, source_value} block was refused by
                        % scaleOf (did2.read.numeric)
                        L.source_origin = L.origin;
                        L.source_spacing = L.spacing;
                        L.origin = L.origin * factor;
                        L.spacing = L.spacing * factor;
                    end
                end
                lc{la{i}.covIdx} = L;
                changed = true;
            end
        case 'channel'
            [form, names] = channelNamesOf(P);
            [own, ~] = channelNamesOf(L);
            if ~isempty(form) && isempty(own) ...
                    && numel(labelList(names)) == double(la{i}.n)
                % the numeric shape's number ([one shape for measured numbers])
                if isfield(L, 'numeric'); L.numeric = []; end
                if isfield(L, 'source_numeric'); L.source_numeric = []; end
                % the names in the pyramid's form and under its variable
                % (text, NCIT:C25364 "Identifier", since [lightsheet channel
                % names are identifiers], 2026-12-03)
                L.variable = P.variable;
                L.(form) = names;
                lc{la{i}.covIdx} = L;
                changed = true;
            end
        case {'z', 'y', 'x'}
            % Same canonical unit AND the same source spelling: a level stamped
            % 'micrometer' under a pyramid whose z is in 'millimeter' both read
            % canonically as metres, and still disagree by a factor of 1000.
            if hasUnit(L) && hasUnit(P) && (~strcmp(unitText(L.unit), unitText(P.unit)) ...
                    || ~strcmpi(sourceUnitOf(L), sourceUnitOf(P)))
                disagreements = disagreements + 1;
            end
    end
end
if changed
    if isempty(blockName)
        lvl.covariates = packKeys(lc);   % a flat body: its fields are its top level
    else
        lvl.(blockName).covariates = packKeys(lc);
    end
end
end

function [form, names] = channelNamesOf(K)
%CHANNELNAMESOF A channel covariate's names: FORM 'text' with NAMES its
%   strings ([lightsheet channel names are identifiers], Jess Haley,
%   2026-12-03: variable NCIT:C25364 "Identifier"), else FORM 'term' with
%   NAMES its terms (a pyramid migrated before that decision), else FORM ''.
arguments
    K % a covariate struct, or [] for none
end

form = '';
names = {};
if ~isstruct(K); return; end
if isfield(K, 'text') && ~isempty(K.text)
    form = 'text';
    names = K.text;
    if ischar(names) || isstring(names); names = cellstr(names); end
elseif isfield(K, 'term') && ~isempty(K.term)
    form = 'term';
    names = K.term;
end
end

function a = axisCells(dims, covs)
%AXISCELLS Each dimension with the covariate that runs along it ALONE.
%   A = axisCells(DIMS, COVS): one struct per dimension, {name (its term's
%   name), n, cov (the covariate whose `along` is exactly this dimension's
%   0-based index, or []), covIdx (its position in COVS)}. Finding an axis by
%   its dimension's term, and its positions in the covariate along it, is how
%   a former key (variable + positions) is read on the AMENDMENT 6 shape.
arguments
    dims % struct array or cell of dimensions, or empty
    covs {mustBeA(covs, 'cell')}
end

d = keyCells(dims);
a = cell(1, numel(d));
for k = 1:numel(d)
    a{k} = struct('name', dimensionName(d{k}), 'n', fieldOrEmpty(d{k}, 'n'), ...
        'cov', [], 'covIdx', 0);
    for c = 1:numel(covs)
        al = fieldOrEmpty(covs{c}, 'along');
        if iscell(al); al = cell2mat(al); end
        if isnumeric(al) && isscalar(al) && double(al) == k - 1
            a{k}.cov = covs{c};
            a{k}.covIdx = c;
            break;
        end
    end
end
end

function v = fieldOrEmpty(s, name)
v = [];
if isstruct(s) && isfield(s, name); v = s.(name); end
end

function f = scaleOf(P)
%SCALEOF canonical / source, read off the pyramid key's own pair.
arguments
    P struct
end

f = 1;
% the flat origin / spacing and source_origin / source_spacing
% (did2.read.numeric, which refuses the old {value, source_value} pair; [one
% shape for measured numbers], Jess Haley, 2026-11-17)
r = did2.read.numeric(P);
if ~strcmp(r.form, 'origin')
    return;
end
for name = {'spacing', 'origin'}
    sv = double(r.(['source_' name{1}]));
    v = double(r.(name{1}));
    if ~isempty(sv) && sv ~= 0
        f = v / sv;
        return;
    end
end
end

function tf = hasUnit(K)
arguments
    K struct
end

tf = isfield(K, 'unit') && ~isempty(unitText(K.unit));
end

function t = sourceUnitOf(K)
%SOURCEUNITOF The unit as the source spelled it: source_unit, else the unit's
%   name (a key omits source_unit when the source was already canonical).
%   source_unit is text, or a term whose name is read (did-schema
%   V_eta_source_unit_plan.md: a term where the schema declares one).
arguments
    K struct
end

t = '';
if isfield(K, 'source_unit') && ~isempty(sourceSpelling(K.source_unit))
    t = sourceSpelling(K.source_unit);
elseif isfield(K, 'unit') && isstruct(K.unit) && isfield(K.unit, 'name')
    t = char(K.unit.name);
elseif isfield(K, 'unit') && (ischar(K.unit) || isstring(K.unit))
    t = char(K.unit);
end
end

function t = sourceSpelling(u)
%SOURCESPELLING A source_unit's text: itself (char), or a term's name (its node
%   when it has no name); '' for a blank term or anything else.
arguments
    u
end

t = '';
if isstruct(u) && ~isempty(u)
    if isfield(u, 'name') && ~isempty(u(1).name)
        t = char(u(1).name);
    elseif isfield(u, 'node') && ~isempty(u(1).node)
        t = char(u(1).node);
    end
elseif ischar(u) || isstring(u)
    t = char(u);
end
end

function t = unitText(u)
arguments
    u % a {node, name} struct, text, or anything else (read as '')
end

t = '';
if isstruct(u)
    if isfield(u, 'node') && ~isempty(u.node); t = char(u.node); end
    if isfield(u, 'name') && ~isempty(u.name); t = [t '|' char(u.name)]; end
elseif ischar(u) || isstring(u)
    t = char(u);
end
end

function n = dimensionName(D)
%DIMENSIONNAME The axis a dimension's `term` names (the axis is found by its
%   term): did2.convert.axisKey, so X-Coordinate (NCIT:C44477) reads 'x'.
arguments
    D % a dimension; anything that is not a struct names nothing
end

n = '';
if ~isstruct(D) || ~isfield(D, 'term'); return; end
% by node first (x/y/z/time as the registry writes them, did2.convert.axisTerm),
% then by name: 'time', 'channel', 'z', 'y', 'x', or the term's own name
n = did2.convert.axisKey(D.term);
end

function c = keyCells(k)
arguments
    k % keys as a struct array or a cell, or empty
end

c = {};
if isempty(k); return; end
if iscell(k)
    c = reshape(k, 1, []);
elseif isstruct(k)
    c = reshape(num2cell(k), 1, []);
end
end

function L = labelList(labels)
arguments
    labels % a cell, or an array num2cell can split
end

if iscell(labels); L = labels; else; L = num2cell(labels); end
end

function k = packKeys(c)
%PACKKEYS One struct array, as the validator requires (`data.covariates` must
%   be a struct): the union of the entries' fields, a field an entry lacks set
%   to [] -- exactly how did2.build's mergeRagged packs a ragged list.
arguments
    c {mustBeA(c, 'cell')}
end

k = struct([]);
if isempty(c); return; end
names = {};
for i = 1:numel(c)
    f = fieldnames(c{i});
    names = [names, f(~ismember(f, names))']; %#ok<AGROW>
end
for i = 1:numel(c)
    e = c{i};
    for j = 1:numel(names)
        if ~isfield(e, names{j}); e.(names{j}) = []; end
    end
    c{i} = orderfields(e, names);
end
k = [c{:}];
end

function [blockName, v] = blockWith(s, field)
arguments
    s (1,1) struct
    field {mustBeText}
end

blockName = 'data'; v = [];
if isFlatBody(s)
    % a FLAT document keeps its fields at its top level (did-schema #414,
    % [flat document layout is the target], Jess Haley, 2026-11-30):
    % BLOCKNAME '' says so to a caller that writes back
    if isfield(s, field)
        blockName = '';
        v = s.(field);
    end
    return;
end
fns = fieldnames(s);
for k = 1:numel(fns)
    b = s.(fns{k});
    if isstruct(b) && isscalar(b) && isfield(b, field) ...
            && ~any(strcmp(fns{k}, {'base', 'document_class', 'files', 'depends_on'}))
        blockName = fns{k};
        v = b.(field);
        return;
    end
end
end

function v = blockFieldOf(s, field)
arguments
    s (1,1) struct
    field {mustBeText}
end

[~, v] = blockWith(s, field);
end

function [obs, keys, notes] = stripCarrier(obs, keepLink)
%   KEYS is struct {dimensions, covariates} of the full-resolution array (the
%   carried axes; `keys` until data_body AMENDMENT 6), or [] when none.
%STRIPCARRIER Remove the three transient things the pyramid migrator carried.
%   NOTES is the transient TAIL of statement.notes (after the LAST
%   NOTES_SEPARATOR); the label before it stays on the observation, and
%   `notes` is removed only when that label is empty. Notes with no
%   separator are all label: left exactly as they are, NOTES ''.
%   KEEPLINK true (a carrier naming a record pass 1 carried as v1, [carried
%   file references are not folded]) keeps the `source_file_id` edge and the
%   notes whole; only the dimensions and covariates go.
arguments
    obs (1,1) struct
    keepLink (1,1) logical = false
end

keys = []; notes = '';
if ~keepLink && isfield(obs, 'depends_on') && ~isempty(obs.depends_on)
    deps = obs.depends_on;
    keep = true(1, numel(deps));
    for k = 1:numel(deps)
        keep(k) = ~(isfield(deps(k), 'name') && strcmp(deps(k).name, 'source_file_id'));
    end
    obs.depends_on = deps(keep);
end
if isFlatBody(obs)
    % a FLAT observation carries them at its top level (did-schema #414)
    [obs, keys, notes] = stripFlatCarrier(obs, keepLink);
    return;
end
names = fieldnames(obs);
for k = 1:numel(names)
    blk = obs.(names{k});
    if ~isstruct(blk) || ~isscalar(blk) || any(strcmp(names{k}, {'base', 'document_class', 'files'}))
        continue;
    end
    if isfield(blk, 'dimensions')
        covs = [];
        if isfield(blk, 'covariates'); covs = blk.covariates; end
        keys = struct('dimensions', {blk.dimensions}, 'covariates', {covs});
        obs.(names{k}) = rmfield(blk, intersect({'dimensions', 'covariates'}, fieldnames(blk)));
        blk = obs.(names{k});
    end
    if isfield(blk, 'notes') && ~keepLink
        allNotes = blk.notes;
        if ~ischar(allNotes); allNotes = char(string(allNotes)); end
        at = strfind(allNotes, NOTES_SEPARATOR());
        if isempty(at); continue; end
        label = allNotes(1:at(end) - 1);
        notes = allNotes(at(end) + numel(NOTES_SEPARATOR()):end);
        if isempty(strtrim(label))
            obs.(names{k}) = rmfield(blk, 'notes');
        else
            blk.notes = label;
            obs.(names{k}) = blk;
        end
    end
end
end

function [obs, keys, notes] = stripFlatCarrier(obs, keepLink)
%STRIPFLATCARRIER stripCarrier's dimensions, covariates and notes on a FLAT
%   observation, whose fields are its top level (did-schema #414). The same
%   rules as stripCarrier's nested loop; the edge is handled by the caller.
keys = []; notes = '';
if isfield(obs, 'dimensions')
    covs = [];
    if isfield(obs, 'covariates'); covs = obs.covariates; end
    keys = struct('dimensions', {obs.dimensions}, 'covariates', {covs});
    obs = rmfield(obs, intersect({'dimensions', 'covariates'}, fieldnames(obs)));
end
if isfield(obs, 'notes') && ~keepLink
    allNotes = obs.notes;
    if ~ischar(allNotes); allNotes = char(string(allNotes)); end
    at = strfind(allNotes, NOTES_SEPARATOR());
    if isempty(at); return; end
    label = allNotes(1:at(end) - 1);
    notes = allNotes(at(end) + numel(NOTES_SEPARATOR()):end);
    if isempty(strtrim(label))
        obs = rmfield(obs, 'notes');
    else
        obs.notes = label;
    end
end
end

function tf = isFlatBody(b)
% a FLAT v2 document: top-level `id` and no `base` block, the shape
% did2.document.idOf reads as flat (did-schema #414, [flat document layout is
% the target], Jess Haley, 2026-11-30). Every did_v1 document is nested.
tf = isstruct(b) && isscalar(b) && ~isfield(b, 'base') && isfield(b, 'id');
end

function m = reportedStoreTexts(result)
%REPORTEDSTORETEXTS obsId -> the store body's NGFF text the pyramid migrator
%   carried for that observation in the run's migration report (fields
%   `pyramid_name`, `pyramid_type`, carry-208 / carry-209):
%   'NGFF multiscales name "..."; NGFF multiscales type "..."', as the notes
%   tail spelled them. Only documents of RESULT.migrated with a carried one.
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isfield(result, 'migrated')
    return;
end
for k = 1:numel(result.migrated)
    id = char(did2.document.idOf(result.migrated{k}));
    if isempty(id)
        continue;
    end
    f = did2.convert.migrationReport('carriedFields', id);
    if isempty(f)
        continue;
    end
    parts = {};
    for nm = {'pyramid_name', 'name'; 'pyramid_type', 'type'}'
        hit = find(strcmp({f.field}, nm{1}), 1);
        if ~isempty(hit) && ~isempty(f(hit).value)
            parts{end+1} = sprintf('NGFF multiscales %s "%s"', nm{2}, ...
                char(string(f(hit).value))); %#ok<AGROW>
        end
    end
    if ~isempty(parts)
        m(id) = strjoin(parts, '; ');
    end
end
end

function s = NOTES_SEPARATOR()
% Between a lightsheet pyramid's label (kept on its observation) and the text
% this pass moves into the store body's notes, in an observation migrated
% before [notes are not storage] (Jess Haley, 2026-12-11). Nothing writes it
% any more (+migrators_j/lightsheet_zarr_pyramid.m carries the text in the
% migration report); it is still split here and in NDI-matlab
% ndi.vintage.lightsheetPyramid so such an observation reads the same.
s = sprintf('\n-- store body: ');
end

function blk = recordBlock(rec)
arguments
    rec (1,1) struct
end

blk = blockOf(rec, 'file_reference');
if isempty(fieldnames(blk))
    blk = blockOf(rec, 'fileReference');
end
end

function [body, hadChecksum, sizeKnown] = makeStoreBody(rec, blk, location, ...
    ownerId, keys, notes, isOmeZarr)
%MAKESTOREBODY The UNHELD opaque_body, with the fileReference's own id.
%   ISOMEZARR: an OME-Zarr store (dimensions + covariates, OME-Zarr format) or
%   a SmartSPIM folder of raw TIFF slices (none, TIFF, `redundant` false).
arguments
    rec (1,1) struct
    blk struct
    location {mustBeText}
    ownerId {mustBeText}
    keys % the pyramid's {dimensions, covariates}, or [] when the carrier held none
    notes {mustBeText}
    isOmeZarr (1,1) logical
end

recId = baseField(rec, 'id');
sessionId = did2.convert.sessionOf(rec);
created = creationTime(rec);
if ~ischar(created); created = ''; end

fields = struct();
fn = charField(blk, {'filename'});
if ~isempty(fn); fields.(did2.schema.renamedField('data_body', 'filename')) = fn; end   % file_name on a flat schema ([field renames for consistency])
sizeBytes = numField(blk, {'file_size', 'fileSize'});
sizeKnown = ~isempty(sizeBytes) && isfinite(sizeBytes) && sizeBytes > 0;
if sizeKnown; fields.size_bytes = sizeBytes; end
c = datenumText(numField(blk, {'date_created', 'dateCreated'}));
if ~isempty(c); fields.(did2.schema.renamedField('data_body', 'file_created')) = c; end   % file_creation_timestamp on a flat schema
m = datenumText(numField(blk, {'date_updated', 'dateUpdated'}));
if ~isempty(m); fields.(did2.schema.renamedField('data_body', 'file_modified')) = m; end   % file_modification_timestamp on a flat schema ([timestamps, entity_type and text_kind])

if isOmeZarr
    parts = {'OME-Zarr store, not held in the database'};
    format = OME_ZARR_FORMAT();
else
    parts = {['the folder of raw TIFF slices the levels were stitched from, ' ...
        'not held in the database']};
    format = TIFF_FORMAT();
    fields.redundant = false;
end
if ~isempty(strtrim(notes)); parts{end+1} = strtrim(notes); end
parts{end+1} = 'recorded by location, not ingested';
checksum = charField(blk, {'checksum'});
hadChecksum = ~isempty(checksum);
if hadChecksum
    alg = charField(blk, {'checksum_algorithm', 'checksumAlgorithm'});
    if isempty(alg); alg = 'unnamed algorithm'; end
    parts{end+1} = sprintf(['the source record''s checksum %s (%s) is of the ' ...
        'directory''s .zattrs file only (ndi.fun.doc.lightsheet.makeSourceFile), ' ...
        'not of its contents, so it is not a content_hash'], checksum, alg);
end

body = did2.build.opaqueBody(ownerId, format, ...
    'Notes', strjoin(parts, '; '), ...
    'Fields', fields, ...
    'Files', {'body_data_0'}, ...
    'Id', recId, 'SessionId', sessionId, 'CreationTimestamp', created, ...
    'Validate', false);
if isOmeZarr && ~isempty(keys) && ~isempty(keys.dimensions)
    if isstruct(body) && ~isfield(body, 'base') && isfield(body, 'id')
        % a FLAT body (did-schema #414): `data`'s fields are its top level
        body.dimensions = keys.dimensions;
        if ~isempty(keys.covariates)
            body.covariates = keys.covariates;
        end
    else
        if ~isfield(body, 'data') || ~isstruct(body.data); body.data = struct(); end
        body.data.dimensions = keys.dimensions;
        if ~isempty(keys.covariates)
            body.data.covariates = keys.covariates;
        end
    end
end
% NOT HELD: the one member is recorded BY LOCATION, ingest 0, exactly as
% ndi.document/add_file records a file it does not take in.
body.files.file_info = struct('name', 'body_data_0', 'locations', struct( ...
    'delete_original', 0, 'uid', did2.convert.mintId('file_uid', baseField(rec, 'id')), 'location', location, ...
    'parameters', '', 'location_type', 'file', 'ingest', 0));
end

function f = formatOf(curie)
%FORMATOF generic_file's format_ontology CURIE as the body's format, in the
%   form the loaded schema declares (did2.build.formatTerm: a {node, name} term
%   on the current schema, the CURIE string on v_eta-pre73). '' when absent.
arguments
    curie {mustBeText}
end

f = did2.build.formatTerm(curie);
if isempty(f); f = ''; end
end

function t = OME_ZARR_FORMAT()
%OME_ZARR_FORMAT THE one spelling of the OME-Zarr format term (point 4): minted
%   in EMPTY by Jess 2026-10-14 (Waltham-Data-Science/empty-ontology#22, not
%   yet released), a kind of EDAM:format_3915 (Zarr).
t = struct('node', 'EMPTY:0000259', 'name', 'OME-Zarr');
end

function t = TIFF_FORMAT()
%TIFF_FORMAT EDAM's TIFF (checked on OLS by Jess, 2026-10-14).
t = struct('node', 'EDAM:format_3591', 'name', 'TIFF');
end

function tf = isNgffSource(obs)
%ISNGFFSOURCE True when the pyramid observation's source dtype is an NGFF
%   typestring ('<u2'): an OME-Zarr pyramid. The migrator applies the same rule
%   to the v1 dtype; the observation keeps it as value.source_data_type.
arguments
    obs % a body; anything that is not a struct is not an NGFF source
end

tf = false;
if ~isstruct(obs); return; end
fns = fieldnames(obs);
for k = 1:numel(fns)
    b = obs.(fns{k});
    if isstruct(b) && isscalar(b) && isfield(b, 'source_data_type')
        v = b.source_data_type;
        if (ischar(v) || isstring(v)) && ~isempty(regexp(char(v), '^[<>|][uifcb]\d+$', 'once'))
            tf = true;
            return;
        end
    end
end
end

function v = numField(block, names)
arguments
    block % a block; anything that is not a struct yields []
    names {mustBeText}
end

v = [];
if ~isstruct(block); return; end
for i = 1:numel(names)
    if isfield(block, names{i}) && isnumeric(block.(names{i})) ...
            && isscalar(block.(names{i}))
        v = double(block.(names{i}));
        return;
    end
end
end

function t = datenumText(v)
%DATENUMTEXT A MATLAB datenum as ISO-8601 local wall-clock time, NO zone
%   (the datenum carries none). 0, NaN or absent -> '' (unrecorded).
arguments
    v {mustBeNumeric}
end

t = '';
if isempty(v) || ~isfinite(v) || v <= 0
    return;
end
dt = datetime(v, 'ConvertFrom', 'datenum');
dt.Second = round(dt.Second * 1000) / 1000;   % datenum is a double: no 4.9999 s
t = char(dt, 'yyyy-MM-dd''T''HH:mm:ss.SSS');
end

% ===================== the two bodies ==================================

function [body, anchor] = makeStatement(src, node, subjectId)
%MAKESTATEMENT The `observation` (value kind `term`), WITH THE SOURCE'S OWN base.id.
%   did-schema #88: built by did2.build.statement. `variable` is the label's
%   node (the team's instruction, verbatim); the term value restates it,
%   because the node is the only term the source carries. Both go through the
%   term registry (T19) so a registered node carries its registered label.
%
%   An #88 observation REQUIRES a time reference, and the only times the
%   source carries are filesystem datenums, which are not an anchor, so the
%   statement is "during the session": a relative_time_reference onto the
%   session (ANCHOR, returned for the caller to validate). The bytes are named by
%   the opaque_body's owner_id edge; the statement does not set `data_body`
%   (the same conservative choice as jSorterOutput: a data_body statement
%   requires a `data_type` the source does not state).
term = did2.convert.registeredTerm(char(node), '');
[sid, ds] = sessionAndTime(src);
% its id derived from the source's (did2.convert.mintId; practice (b) of
% [migration reliability practices], Jess Haley, 2026-10-26)
% THE TIME MODEL (did-schema #306): the session's one time
% (did2.convert.sessionTime), the folded anchor id listed
anchor = did2.convert.sessionTime(sid, 'FoldedId', ...
    did2.convert.mintId('generic_file anchor', baseField(src, 'id')));
body = did2.build.statement('observation', char(subjectId), term, term, ...
    'TimeReferenceIds', {did2.document.idOf(anchor)}, ...
    'Id', baseField(src, 'id'), 'SessionId', sid, 'CreationTimestamp', ds, ...
    'Validate', false, 'ValueKind', 'term');
% NOTHING from the source `generic_file` block reaches the statement: filename,
% format_ontology and checksum all belong to the BYTES and land on the
% opaque_body; the two datenums land nowhere (see the header).
end

function body = makeOpaqueBody(src, blk, bodyId, statementId)
%MAKEOPAQUEBODY The bytes. Fresh id; owner_id -> the observation.
%   format       <- format_ontology as a bound term (did2.build.formatTerm);
%                   a source that states none is not folded at all ([generic
%                   file with no format needs mapping], Jess Haley,
%                   2026-11-30: carried as v1, carry-179), so it is never
%                   named "generic file" here
%   filename     <- filename
%   content_hash <- checksum
%   The BYTES ARE NOT READ; the manifest moves verbatim.
fmt = formatOf(charField(blk, {'format_ontology', 'formatOntology'}));
[sid, ds] = sessionAndTime(src);
f = struct();
fn = charField(blk, {'filename'});
if ~isempty(fn); f.(did2.schema.renamedField('data_body', 'filename')) = fn; end   % file_name on a flat schema ([field renames for consistency])
% The datenums are the FILE's times, which #88 data_body now has fields for
% (file_created / file_modified), so they land there instead of nowhere.
c = datenumText(numField(blk, {'date_created', 'dateCreated'}));
if ~isempty(c); f.(did2.schema.renamedField('data_body', 'file_created')) = c; end   % file_creation_timestamp on a flat schema
m = datenumText(numField(blk, {'date_updated', 'dateUpdated'}));
if ~isempty(m); f.(did2.schema.renamedField('data_body', 'file_modified')) = m; end   % file_modification_timestamp on a flat schema ([timestamps, entity_type and text_kind])
body = did2.build.opaqueBody(char(statementId), fmt, ...
    'ContentHash', charField(blk, {'checksum'}), 'Fields', f, ...
    'Id', char(bodyId), 'SessionId', sid, 'CreationTimestamp', ds, ...
    'Validate', false);
if isfield(src, 'files'); body.files = src.files; end
if isfield(src, 'file');  body.file  = src.file;  end
end

function [sid, ds] = sessionAndTime(src)
sid = ''; ds = did2.convert.migrationTime();
if isstruct(src)
    sid = char(did2.convert.sessionOf(src));
    ds0 = creationTime(src);
    if ~isempty(ds0); ds = ds0; end
end
end

% ===================== helpers =========================================

function supers = supersOf(chain)
supers = struct('class_name', {}, 'class_version', {});
for k = 1:numel(chain)
    supers(end+1) = struct('class_name', chain{k}, 'class_version', '1.0.0'); %#ok<AGROW>
end
end

function base = freshBase(src, id)
% no `name`: V2 `base` has none ([base.name kept until retire classes leave])
sessionId = ''; ds = did2.convert.migrationTime();
% the source's session and creation time, nested or flat (a flat source has
% top-level `id` and no `base` block; creationTime reads either)
if isstruct(src) && ((isfield(src, 'base') && isstruct(src.base)) || isfield(src, 'id'))
    sessionId = did2.convert.sessionOf(src);
    ds0 = creationTime(src);
    if ~isempty(ds0)
        ds = ds0;
    end
end
base = struct('id', char(id), 'session_id', sessionId, ...
    'creation_timestamp', ds);
end

function cn = classNameOf(b)
cn = '';
if isstruct(b) && isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    cn = char(b.document_class.class_name);
end
end

function v = baseField(b, name)
if strcmp(name, 'id') && ~isempty(did2.document.idOf(b))
    v = did2.document.idOf(b);   % either layout: `id` flat, `base.id` nested
    return;
end
v = '';
if isstruct(b) && isfield(b, 'base') && isstruct(b.base) && isfield(b.base, name)
    v = char(b.base.(name));
end
end

function blk = blockOf(b, className)
blk = struct();
if isstruct(b) && isfield(b, className) && isstruct(b.(className))
    blk = b.(className);
end
end

function v = charField(block, names)
%CHARFIELD The first of NAMES present and non-empty, as char.
%   Both spellings are accepted: pass 1 hands a v1 document on as v1 writes it
%   (camelCase), and a body written while the rename pass (universalRenames,
%   deleted) still ran carries snake_case; reading one spelling only is the bug
%   that made the calc fold emit nothing on every real document for weeks.
v = '';
if ~isstruct(block); return; end
for i = 1:numel(names)
    if isfield(block, names{i})
        raw = block.(names{i});
        if ischar(raw) || isstring(raw)
            c = char(raw);
            if ~isempty(c); v = c; return; end
        end
    end
end
end

function tf = isNumericField(block, name)
tf = isstruct(block) && isfield(block, name) && isnumeric(block.(name)) ...
    && ~isempty(block.(name));
end

function v = depValueOf(b, name)
v = '';
if ~isstruct(b) || ~isfield(b, 'depends_on'); return; end
deps = b.depends_on;
for k = 1:numel(deps)
    if isfield(deps(k), 'name') && strcmp(deps(k).name, name)
        if isfield(deps(k), 'value') && ~isempty(deps(k).value)
            v = char(deps(k).value);
        elseif isfield(deps(k), 'document_id') && ~isempty(deps(k).document_id)
            v = char(deps(k).document_id);
        end
        return;
    end
end
end

function summary = recountSummary(result)
summary = struct();
if isfield(result, 'summary') && isstruct(result.summary); summary = result.summary; end
summary.migrated_count = numel(result.migrated);
if isfield(result, 'quarantine'); summary.quarantine_count = numel(result.quarantine); end
byClass = struct();
for k = 1:numel(result.migrated)
    fieldName = matlab.lang.makeValidName(result.migrated{k}.className());
    if isfield(byClass, fieldName)
        byClass.(fieldName) = byClass.(fieldName) + 1;
    else
        byClass.(fieldName) = 1;
    end
end
summary.by_class = byClass;
end

function ts = creationTime(body)
%CREATIONTIME The document's creation time, EITHER VINTAGE.
%   V_eta renamed `base.datestamp` -> `base.creation_timestamp` (did-schema,
%   signed 2026-08-13) and the rename is applied OUTBOUND, inside
%   did2.convert.v1_to_v2 (renameOutboundBaseFields, v1_to_v2.m:272). Every
%   batch post-pass runs AFTER that, so the bodies reaching this file carry
%   the NEW key while a pre-migration body carries the old one.
%
%   Reading only `datestamp` returned '' on every migrated document and the
%   caller then substituted a default -- a WRONG timestamp on a valid-looking
%   document, which no gate would ever flag. That is the quiet half of the
%   same rename whose loud half stopped the database write dead
%   (did2.database.sqlitedb/requireCreationTimestamp).
%
%   Returns '' when neither key is present, so callers keep their own
%   fallback rather than having one imposed here.
ts = '';
if isstruct(body) && isscalar(body) && ~isfield(body, 'base') && isfield(body, 'id')
    % a FLAT document (did-schema #414, [flat document layout is the target],
    % Jess Haley, 2026-11-30): base's creation_timestamp is at the top level
    % both names: [document_creation_timestamp] renames it (siblings first)
    for f = {'creation_timestamp', 'document_creation_timestamp'}
        if isfield(body, f{1}) && ~isempty(body.(f{1}))
            ts = body.(f{1});
            break;
        end
    end
    return;
end
if ~isstruct(body) || ~isfield(body, 'base') || ~isstruct(body.base)
    return;
end
for name = {'creation_timestamp', 'datestamp'}
    f = name{1};
    if isfield(body.base, f) && ~isempty(body.base.(f))
        ts = body.base.(f);
        return;
    end
end
end
