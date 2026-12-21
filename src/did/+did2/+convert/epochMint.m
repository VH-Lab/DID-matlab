function [result, report] = epochMint(result, options)
%EPOCHMINT Mint one `epoch` entity per distinct (session, epoch-id string).
%
%   STATUS: WRITTEN 2026-08-10, EXTENDED 2026-08-11 (the ingested-metadata
%   fold), NEVER EXECUTED HERE. This container has no MATLAB -- `command -v
%   matlab octave octave-cli` prints nothing and exits 1 -- so not one line
%   below has been run in this environment. The quick gate
%   (test-migrators-quick.yml) is the first thing that will have an opinion
%   about it, and the CI run ids are the only durable evidence.
%
%   [RESULT, REPORT] = did2.convert.epochMint(RESULT) takes the struct returned
%   by did2.convert.v1_to_v2 (after resolveDeferredBaths / resolveDatasetEntities)
%   and mints the `epoch` documents that did_v1 never had. REPORT is also
%   attached to RESULT as `RESULT.epoch_mint`, so a caller that ignores the
%   second output still carries the measurement.
%
%   ---------------------------------------------------------------------
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   Read by tools/batch_pass_declarations.py and, across the repo boundary, by
%   DID-schema tools/coverage.py, which credits the completion ladder from it.
%   A pass carrying no declaration is an ERROR there, never an empty set.
%
%   BATCH-PASS-CONSUMES: epochid, daqmetadatareader_epochdata_ingested,
%       element_epoch, acquisition_epoch, stimulus_response_scalar,
%       syncrule_mapping, pyraview, spikewaves,
%       spike_extraction_parameters_modification, vmspikefilteringparameters
%   BATCH-PASS-EMITS: epochid -> document: epoch
%   BATCH-PASS-EMITS: element_epoch -> document: time_reference
%   BATCH-PASS-EMITS: acquisition_epoch -> document: time_reference
%   BATCH-PASS-EMITS: daqmetadatareader_epochdata_ingested -> nothing: the loop
%       only STAMPS the `epoch_id` edge onto the body and re-runs the ARMED
%       per-class migrator, which on did-schema #88 declines (its target
%       `acquisition_metadata_file` is retired, #73 item 61). The opaque_body
%       it becomes is minted by did2.convert.resolveEpochProbemap and declared
%       there.
%   BATCH-PASS-EMITS: stimulus_response_scalar -> nothing: SAME REASON, exactly.
%       The second armed loop stamps the `epoch_id` edge and re-runs
%       +migrators_j/stimulus_response_scalar; the
%       `calculation` (value kind `harmonic_component`) and its anchor are minted THERE
%       and are already credited to that migrator, whose rung 3 reads `yes` on
%       the ladder today. Declaring them here would count one emission twice --
%       which is the failure the `-> nothing` form exists to prevent, and is
%       why arming a migrator is NOT the same shape as `acquisition_epoch`
%       below, where this pass mints the document itself.
%   BATCH-PASS-EMITS: pyraview -> nothing: SAME REASON (did-schema #88). The
%       fourth armed loop stamps `epoch_id` onto the passed-through pyraview
%       and re-runs +migrators_j/pyraview, which mints the voltage observation,
%       its bodies and the epoch's `time_reference`.
%   BATCH-PASS-EMITS: spikewaves -> nothing: SAME REASON ([spike waveforms
%       built now], Jess Haley, 2026-11-10, D3). resolveDeferredSpikewaves
%       stamps `epoch_id` onto the deferred spikewaves and re-runs
%       +migrators_j/spikewaves, which mints the two calculations, their
%       bodies and the epoch anchor, credited to that migrator.
%   BATCH-PASS-EMITS: spike_extraction_parameters_modification -> nothing:
%       SAME REASON ([parked epochid is a link, not a term], Jess Haley,
%       2026-12-01). resolveDeferredMethods stamps `epoch_id` onto the
%       deferred settings document and re-runs its migrator, which mints the
%       method documents; one it cannot resolve is carried whole as v1.
%   BATCH-PASS-EMITS: vmspikefilteringparameters -> nothing: SAME REASON.
%   BATCH-PASS-EMITS: syncrule_mapping -> nothing: SAME REASON, the third time.
%       The third armed loop stamps `epoch_id_1` / `epoch_id_2` onto the
%       passed-through mapping and re-runs +migrators_j/syncrule_mapping; the
%       `clock_alignment` between its two `time_reference` endpoints is minted
%       THERE, in +migrators_j, and credited to that migrator. Declaring them
%       here would count one emission twice.
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py derives and checks the
%   pass order from these; [migration reliability practices] (c), Jess Haley,
%   2026-10-26). Read from this file's code, class by class.
%   BATCH-PASS-READS: epochid, entity(session), entity(epoch),
%       element_epoch, acquisition_epoch, daqmetadatareader_epochdata_ingested,
%       stimulus_response_scalar, syncrule_mapping, pyraview, spikewaves,
%       spike_extraction_parameters_modification, vmspikefilteringparameters,
%       epochfiles_ingested, method(method_parameters), acquisition_system,
%       acquisition_configuration,
%       entity(element), directed_relation(element lineage),
%       result.deferred_bath_anchors
%   BATCH-PASS-ADDS: entity(epoch), time_reference(epoch anchor),
%       time_reference(clock alignment endpoint),
%       calculation(harmonic_component),
%       entity(software minted by a batch pass), observation(pyraview),
%       sampled_body(pyraview level), method(pyraview), clock_alignment,
%       calculation(spike times), calculation(spike waveforms),
%       sampled_body(spike times), sampled_body(spike waveforms),
%       result.epoch_mint, result.batch_pass_outputs,
%       result.bath_anchors_waiting
%   BATCH-PASS-CHANGES: manipulation(bath), observation(bath), formulation,
%       chemical, daqmetadatareader_epochdata_ingested(epoch_id edge stamped)
%   BATCH-PASS-REMOVES: stimulus_response_scalar, syncrule_mapping, pyraview,
%       spikewaves, spike_extraction_parameters_modification,
%       vmspikefilteringparameters, entity(pass-1 region part),
%       assertion(pass-1 region part kind),
%       assertion(pass-1 region part laterality),
%       directed_relation(pass-1 region part_of)
%
%   THE BATH ITEMS (resolveBathAnchors / bathOnEpochTimes). On the time model
%   (did-schema #306) the bath's anchor is the session's shared time, and this
%   pass does not edit it: it re-points the `time_reference_id` of the bath's
%   own documents (manipulation(bath), observation(bath)) at the epoch's time,
%   or, when the epoch holds no one time on the bath's clock, drops every
%   document resolveDeferredBaths assembled for that bath and carries the
%   stimulus_bath whole as v1 (carry-157). THE BATH'S REGION PART
%   (VH-Lab/DID-matlab#682): a part is shared ([region parts]) and
%   resolveRegionParts, which runs earlier, keeps one copy per id, so the
%   copy the bath's ids name may be the one another document is about. It is
%   dropped with the bath (REMOVES: entity(pass-1 region part), its kind and
%   laterality assertions, its part_of relation) only when no document that
%   stays names it; a part some document still names is left as it is
%   (keepNamedRegionParts; counted in bath_region_parts_kept_named_elsewhere
%   / bath_region_parts_dropped_with_carry). So the parts are REMOVED, not
%   CHANGED: what goes is what no later pass is meant to read, and a part
%   that stays is not edited. That declaration makes tools/batch_pass_order.py
%   require resolveRegionParts before this pass (R2), which the drop needs:
%   one copy per id, so dropping an id leaves no stray copy behind.
%
%   `acquisition_epoch` ADDED 2026-08-17, and it was a REAL OMISSION, not a
%   tidy-up. The #60 OPTION A loop below reads `acquisition_epoch` bodies (see
%   `if ~strcmp(rows(k).class_name, 'acquisition_epoch')`) and mints one
%   `relative_reference` (today a `time_reference`) per distinct clock onto
%   `epoch.time_reference_#`. That
%   is a consumption and an emission the declaration did not state, so
%   DID-schema's completion ladder could not credit it: `element_epoch` read
%   stage 1 and `epochclocktimes` read rung 3 = `no` while the work was
%   shipping. Same shape as the `jSoftwareFromApp` mis-score fixed the same day,
%   one channel over -- and the same direction, understating what is built.
%
%   THE NAME IS THE MIGRATED ONE ON PURPOSE. This pass runs AFTER the per-class
%   migrators, so the batch carries `acquisition_epoch`, never the did_v1
%   `element_epoch` it was renamed from. Whether DID-schema's ledger can
%   JOIN that name to the `element_epoch` row is a question about the ledger,
%   not about this sentence: both rows currently carry `veta_class = None`, so
%   the join may not reach them. Declaring what the code does is right either
%   way; a declaration bent to fit a matcher would be the reassuring direction.
%
%   `epochid` is the did_v1 MIXIN, and it is the class this pass dissolves: the
%   string was only ever a way to find the epoch, and the epoch now has a
%   document. The string is read through did2.validate.epochStrings, whose
%   other two sources -- `epochfiles_ingested` and `method_parameters` -- are
%   NOT declared as consumed: this pass reads a string off them and rewrites
%   neither. `epochfiles_ingested` already carries `epoch` in the ledger's
%   `second_pass` column for the same emission.
%   ---------------------------------------------------------------------
%
%   ---------------------------------------------------------------------
%   WHY THIS IS A BATCH PASS AND NOT A MIGRATOR
%   ---------------------------------------------------------------------
%   A single-document migrator cannot do this, and the reason is not
%   convenience. Minting one epoch per distinct epoch id is a FIND-OR-CREATE
%   over the whole corpus: several documents share one epoch (corpus B carries
%   1,239 `element_epoch` documents over 149 distinct epoch-id strings), so a
%   per-document mint would emit one `epoch` per REFERENCING DOCUMENT -- N
%   duplicate entities for one recording. `+migrators_j/private/jEpochDocId.m`
%   is the seam that has been holding the line: it answers '' for every did_v1
%   document by construction and says so in its own header, so nothing emits an
%   `epoch_id` edge it cannot fill.
%
%   This file is the DID-side counterpart of ndi.migrate.internal.pathSPromotion
%   (a corpus-wide find-or-create keyed on (animal, site)); it sits beside
%   did2.convert.resolveDatasetEntities and resolveDeferredBaths, which are the
%   batch-level post-passes already in this package.
%
%   ---------------------------------------------------------------------
%   THE KEY IS THE PAIR (base.session_id, epoch-id string). NEVER THE STRING.
%   ---------------------------------------------------------------------
%   MEASURED, corpus run 31415147934 (`02854c7`, 2026-08-10) --
%   did2.validate.sourceCensus over 6 corpora, 221,827 v1 documents, 0
%   unreadable:
%
%                 synthetic (whole_session_) ids   ids spanning >1 session
%       20211116              0                             0
%       B                     0                           142   (of 149 distinct)
%       Dab                   0                           142   (of 1754 distinct)
%       JH                    0                             0
%       PRED                  0                             0
%       Soph                  0                            12   (of 18 distinct)
%
%   V_eta_epoch_plan.md predicted ONE hazard -- the synthetic
%   `whole_session_<reference>` id, minted per ELEMENT by
%   ndi.element.oneepoch.m:42 -- and it measures ZERO everywhere. The hazard the
%   data actually has is a DIFFERENT one: an `epochid.epochid` string is REUSED
%   ACROSS SESSIONS (`t00070` restarts in every session directory). In corpus B
%   that is 142 of 149 distinct ids -- almost the whole corpus. Grouping on the
%   string alone would FUSE epochs belonging to different sessions, which is a
%   silent merge of recordings from different animals.
%
%   So the mint key is the PAIR, and `pairs_minus_strings` in the report is the
%   number of epochs that keying on the string alone would have destroyed.
%
%   ---------------------------------------------------------------------
%   WHAT IT REFUSES TO DO, AND WHY EACH REFUSAL IS COUNTED
%   ---------------------------------------------------------------------
%   `epoch.session_id` is REQUIRED (mustBeNonEmpty). An `epoch` minted with that
%   edge empty would, until #37, VALIDATE CLEAN --
%   +did2/+validate/references.m:90 short-circuits on an empty documentId,
%   correctly, because an edge naming no document cannot dangle and that
%   function is the ORPHAN check -- and would rebuild the invented-empty-edge
%   pattern under the repair's own name. With #37's
%   did2.schema.cache.strictMode('RequiredDependencies') it stops being silent
%   and becomes a quarantine instead. Either way the answer is the same: do not
%   emit it. So:
%
%     * a document with no `base.session_id`               -> no mint, counted
%     * a session id with no `session` DOCUMENT in the batch -> no mint, counted
%     * a session id with SEVERAL session documents        -> no mint, counted
%
%   The third is not hypothetical caution: guessing which of two session
%   documents is the referent is exactly the kind of quiet decision that
%   produces a wrong graph nobody can audit later.
%
%   `epoch.session_id` points at the session DOCUMENT's `base.id`, which is NOT
%   the `base.session_id` its siblings carry: `ndi.document.m:57` mints
%   `base.id` from a fresh `ndi.ido()`, and `ndi.session.m:215`
%   (`newdocument`) sets `base.session_id` from `session.id()` separately. The
%   pass therefore INDEXES the session documents rather than assuming the two
%   strings are equal.
%
%   ---------------------------------------------------------------------
%   THE SYNTHETIC IDS ARE SKIPPED -- AND THAT IS AN UNSIGNED DECISION
%   ---------------------------------------------------------------------
%   `whole_session_<reference>` names a span nothing recorded as one epoch
%   (ndi.element.oneepoch.m:42). V_eta_epoch_plan.md's fork A1 -- CHOSEN by the
%   team 2026-08-10, NOT SIGNED -- says no `epoch` entity is minted for it,
%   because that would make `epoch` mean both a recording and a derived
%   aggregate. This pass implements the refusal (a refusal cannot fuse anything)
%   and COUNTS it as `skipped_synthetic`. It measures 0 in all six corpora, so
%   it changes nothing today; if the team signs the other way, delete the guard
%   and the count tells you exactly what it was suppressing.
%
%   ---------------------------------------------------------------------
%   WHAT IT DOES NOT BUILD
%   ---------------------------------------------------------------------
%   The `epochid`-carrying classes are NOT rewired to an `epoch_id` edge here.
%   They cannot be: only a handful of V_eta classes declare an `epoch_id`
%   DEPENDENCY at all. Measured over the built schema set -- and a plain grep
%   for the name will NOT show this, because it also matches
%   `epochfiles_ingested`'s `epoch_id` FIELD, which is a char string and not an
%   edge:
%
%   THE COUNT ON THIS BLOCK SAID **THREE**, AND THE DENOMINATOR SAID 245. BOTH
%   WERE STALE, AND STALE IN THE UNDER-REPORTING DIRECTION -- the list omitted
%   `directed_relation`, which is precisely the ONE class the 2026-08-10
%   amendment to the #60 sign-off names as the place a direct edge BELONGS
%   ("a direct `epoch_id` edge is added ONLY where the epoch is the document's
%   own content (`directed_relation`)"). A rewire planned off this block would
%   have read its own affirmative case as absent. Re-measured 2026-08-11 against
%   the built tree, deps distinguished from fields by JSON path, not by grep:
%
%     DENOMINATOR: 247 built schema files read
%       dep    acquisition_metadata_file   depends_on.1.name
%       dep    directed_relation           depends_on.3.name   <- WAS MISSING
%       dep    ingestion_manifest          depends_on.1.name
%       dep    method_parameters           depends_on.2.name
%       field  epochfiles_ingested         fields.0.name       <- char, NOT an edge
%       field  syncrule_mapping            fields.{2,3}...     <- char, NOT an edge
%
%   `syncrule_mapping` is the second field-not-edge case and it is NESTED (inside
%   the two `epochnode` blocks), so a top-level-only sweep misses it as well.
%
%   `did2.convert.epochIndex`'s own header derives the same FOUR independently
%   and states the carrier side as NINETEEN did_v1 classes (15 declaring
%   `epochid` directly, plus daqreader_image_/mfdaq_epochdata_ingested, oneepoch
%   and pyraview transitively). The "15" in the first line of this block is the
%   DIRECT-declaration count only; it is not the number of epoch-scoped v1
%   classes.
%
%   -- and two of the four are not emitted by pass 1. Stamping an edge a class
%   does not declare is the invented-edge pattern with the sign flipped. The
%   rewire needs its own schema increment (declaring `epoch_id` on those
%   classes) and is a separate line in #60.
%
%   AMENDED 2026-08-11 -- ONE OF THOSE FOUR IS NOW FILLED HERE, and the
%   sentence above is why it took a fold rather than a stamp. Read it as
%   written: `acquisition_metadata_file` DECLARES the edge and is simply not
%   EMITTED by pass 1, and it is not emitted for exactly one reason -- its
%   migrator is guarded on an epoch document that did not exist when pass 1
%   ran. This function is the moment one does. So the loop "arm the
%   ingested-metadata fold" below stamps the edge onto the passed-through
%   `daqmetadatareader_epochdata_ingested` body and re-runs
%   +migrators_j/daqmetadatareader_epochdata_ingested, which is the handoff
%   +migrators_j/private/jEpochDocId.m documents in its own header. Nothing
%   about the paragraph above is relaxed: no edge is stamped on a class that
%   does not declare it, and `ingestion_manifest` -- the other of the three --
%   is still NOT folded, for the `epochprobemap` reason recorded two paragraphs
%   down and unchanged.
%
%   `method_parameters` IS filled, because it is the one class that declares the
%   edge, is emitted by pass 1, and has the epoch string parked for exactly this
%   moment: `+migrators_j/private/jMethodParameters.m:112-119` writes the string
%   to `other.epochid` when jEpochDocId answers ''. Filling the edge and
%   removing the parked string is one fact moving to one place.
%
%   `epochfiles_ingested` is NOT folded to `ingestion_manifest` here either,
%   although #60 signs that rename: `ingestion_manifest` declares no
%   `epochprobemap`, and the probemap is the per-epoch subject attribution
%   (non-empty on 2,484 of 2,484 corpus-B documents). Folding today would drop
%   it. Its epoch id IS read as a mint key, so the epochs exist for the fold the
%   day it can be done losslessly.
%
%   ---------------------------------------------------------------------
%   THE ARMING PATH IS NOW 1 -> N. IT WAS 1 -> 1 UNTIL 2026-08-12.
%   ---------------------------------------------------------------------
%   THREE migrators are waiting on this pass to stamp `epoch_id` onto their
%   pre-body, and each says so in its own header. All three were re-checked
%   2026-08-12 by reading the armed branch, and all three return MORE THAN ONE
%   BODY there:
%
%     +migrators_j/stimulus_response_scalar.m:287,307-310
%         `bodies = jCalculation(...)` -> {leaf, anchor[, software]}
%         (jCalculation.m:118-121), then the armed `if ~isempty(epochDocId)`
%         branch REPLACES bodies{2} with `epochAnchor`'s relative_reference and
%         retargets the leaf's `time_reference_1` onto it.
%     +migrators_j/daqreader_epochdata_ingested.m:105
%         `bodies = [{preBody}, refs]` -- did2.convert.epochClockReferences mints ONE
%         relative_reference PER epochtable entry.
%     +migrators_j/daqreader_image_epochdata_ingested.m:103   same, same helper.
%
%   The two assertions this pass USED to rest on were, verbatim:
%
%     :641   if iscell(folded) && isscalar(folded); folded = folded{1}; end
%     :689   "v1_to_v2 preserves input order and this batch is 1 -> 1 throughout"
%
%   Reusing them for any of the three would have DROPPED the minted references
%   and left `time_reference_1` pointing at a document not in the batch -- an
%   ORPHAN, which the digest prints no counter for (open item #95). Both are
%   gone. The arming path now takes whatever cell of bodies a migrator returns,
%   carries body 1 back into the slot the source occupied and APPENDS bodies
%   2..N to the batch, and it is ATOMIC PER CALL: if any body of one call fails
%   to come back out of the re-fold, NONE of that call's bodies are carried and
%   the original passthrough stays. That is what makes the orphan unreachable
%   rather than merely unlikely -- a surviving primary can never reference a
%   sibling that quarantined, because they live or die together.
%
%   THREE MORE THINGS THE CARRY REFUSES, each counted, none of them hypothetical:
%
%     * a primary body that does NOT preserve `base.id`. Replacing docs{k} with
%       a differently-identified document deletes the original id from the batch
%       and every inbound reference to it dangles -- the 11,448-orphan
%       dissolution failure recorded in CLAUDE.md, arriving through a fold.
%     * a returned body carrying `epoch_id` whose CLASS does not declare that
%       dependency. This is the invented-edge pattern with the sign flipped and
%       NOTHING ELSE CATCHES IT: cache.m:761 lists `depends_on` wholesale in
%       `allowedTop`, so an undeclared edge NAME validates clean. The schema is
%       the authority, read through did2.convert.epochIndex/classDeclaresEpochEdge.
%     * an arming whose epoch document did not survive validation.
%
%   THE COUNTER THAT WOULD HAVE CAUGHT THE ORIGINAL BUG. `arming_bodies_offered`
%   is the denominator -- every body every armed migrator handed back --
%   `arming_bodies_carried` is how many reached `result.migrated`, and
%   `arming_bodies_dropped` is the difference, split by named reason. A body a
%   migrator mints and this pass discards is now a number instead of a silence.
%   `arming_vacuous` is TRUE when no arming call was made at all, so a run with
%   nothing to arm cannot read as a run that armed everything. And
%   `arming_max_bodies_per_call` is the 1 -> N witness: it reads 1 while
%   `daqmetadatareader_epochdata_ingested` is the only armed migrator, and the
%   day a class declares the edge it reads what that migrator returned.
%
%   THE 1 -> N PATH IS EXERCISED, NOT MERELY WRITTEN. Nothing in production
%   returns more than one body on an armed branch today (see the schema block
%   below), so `ArmingMigrators` exists as a name-value override for exactly one
%   purpose: to let a test drive a real N-body return through the real
%   registration and carry code. It defaults to the production table. An
%   untested 1 -> N path would be this file's own recurring error -- machinery
%   whose zero is a property of never having run.
%
%   THE TWO daqreader INGESTED-EPOCH CLASSES ARE NOT ARMED, BY DECISION. This
%   block used to call their armed branches DEAD, waiting on a schema increment
%   that would declare `epoch_id` on daqreader_epochdata_ingested and
%   daqreader_image_epochdata_ingested so this pass could stamp it. That wait is
%   over: Decided by Jess Haley, 2026-11-03 [handed-on are v1 as written]
%   (did-schema did_v2_go_forward_class_audit.md; built by DID-matlab #372,
%   5339621a, and #374, da487311; did-schema #105, which asked for the edge,
%   closed as superseded on 2026-11-10) -- the two classes are HANDED ON
%   unchanged as v1 (v1_to_v2's HAND_ON_CLASSES, stamped did_v1, never
%   validated against v2), so no `epoch_id` is stamped on them, and
%   defaultArmingMigrators has no row for either. No v1 source carries the
%   edge (NDI's templates declare only `daqreader_id`; private/jEpochDocId's
%   header), so their migrators hand every real document on as v1; their
%   converting branches are reached only by test fixtures that add the edge
%   (testMigratorsJIngested's `withEpochEdge`). A document handed on and not
%   converted by a batch pass is stored as its v1 source at the end of the
%   batch ([handed-on classes carried at the end]). The `undeclared_edge` refusal
%   still stops a row from being added for a class that does not declare the
%   edge: it reads the schema, so it cannot go stale the way a list kept here
%   would.
%
%   `stimulus_response_scalar` is the one whose stamp would NOT persist --
%   jCalculation.m:82-92 builds the leaf's `deps` by NAMING the edges it carries
%   and never copies `preBody.depends_on` wholesale, so the transient
%   `epoch_id` does not reach the emitted leaf. Whether that makes it armable
%   without a schema increment is a question about the SOURCE tombstone, not
%   about this machinery, and it is not answered here.
%
%   NOTHING BELOW HAS BEEN EXECUTED IN THIS CONTAINER. It has no MATLAB and no
%   Octave -- `command -v matlab octave octave-cli` prints nothing and exits 1
%   (re-checked 2026-08-12) -- so the quick gate is the first thing that will
%   have an opinion about the 1 -> N path, and the CI run ids are the only
%   durable evidence.
%
%   ---------------------------------------------------------------------
%   THE EPOCH-STRING READER MOVED OUT, AND WIDENED (2026-08-10)
%   ---------------------------------------------------------------------
%   The local `epochStringOf` is GONE. It read three sources and was blind to a
%   fourth and a fifth: `stimulus_response_scalar` does not carry the `epochid`
%   superclass (its template superclasses are base + stimulus_response), so its
%   two epoch strings -- `stimulus_response.element_epochid` and
%   `.stimulator_epochid` -- were invisible to this pass AND to
%   did2.validate.sourceCensus. The reader is now did2.validate.epochStrings,
%   which names every source it reads AND every source it declines, so an
%   omission is a number in `strings_by_source` / `strings_declined` rather than
%   a silence. That matters here specifically: an epoch this pass does not mint
%   is an epoch nothing can anchor to, and
%   +migrators_j/stimulus_response_scalar.m now SUPPRESSES its fold rather than
%   drop the string, so the suppression only lifts once these epochs exist.
%
%   The mint loop therefore iterates EVERY string a document carries, not the
%   first: the stimulator's epoch and the recording element's epoch are two
%   different epochs joined by syncgraph.time_convert, not two spellings of one.
%
%   Options (name-value), mirroring the sibling passes:
%     Validate       (1,1 logical, default true)  validate minted/changed bodies
%     SchemaCache    ([] or a did2.schema.cache)  override the shared cache
%     TargetVersion  (1,:) char, default 'V_eta'  the only target accepted
%     ArmingMigrators ([] or struct)              source class -> migrator
%                    handle. [] means the production table (one row today).
%                    Exists so the 1 -> N carry can be DRIVEN by a test; see
%                    the arming block above.
%     V1FileReader   ([] or function handle)      the reader of v1 attached
%                    files the deferred spikewaves re-run hands v1_to_v2
%                    (did2.convert.v1Files). [] uses the reader the last
%                    v1_to_v2 set (did2.convert.v1Files('get')).
%
%   See also: did2.convert.v1_to_v2, did2.convert.resolveDatasetEntities,
%   did2.convert.resolveDeferredBaths, did2.validate.sourceCensus,
%   did2.convert.migrators_j.private.jEpochDocId.

arguments
    result (1,1) struct
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.TargetVersion (1,:) char {mustBeMember(options.TargetVersion, {'did_v2'})} = 'did_v2'
    options.ArmingMigrators = []
    options.V1FileReader = []
    options.BathAnchorsOnly (1,1) logical = false
end
% a batch pass of the migration whose output it is given: the sessions of
% the documents it builds are noted (did2.convert.sessionLedger 'pass')
closeLedgerPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
% THE BATHS WAITING FOR THEIR EPOCH'S INGESTED TIMES ('BathAnchorsOnly',
% true; called by did2.convert.resolveEpochProbemap once it has minted
% them). A bath whose clock is its ingested epoch table's ([bath clock from
% the ingested epoch table], Jess Haley, 2026-12-18) names the epoch's time
% on that clock ([a bath on an epoch names the epoch's time on its clock],
% R4), and that time is minted by resolveEpochProbemap from the ingested
% archive, after this pass. Such a bath waits here
% (RESULT.bath_anchors_waiting) instead of being carried under carry-157 for
% a time not minted yet; this call re-points it, or carries it if its epoch
% still holds no one time on its clock. Only the bath step runs, and
% RESULT.epoch_mint is left as the full pass wrote it; REPORT holds the bath
% counters of this call only.
if options.BathAnchorsOnly
    [result, report] = resolveWaitingBathAnchors(result, options);
    return;
end
% The reader of v1 attached files the deferred spikewaves re-run needs
% (did2.convert.v1Files; [spike waveforms built now], D4): the one given, else
% the one the last did2.convert.v1_to_v2 set, read BEFORE this pass's own
% re-runs reset it.
if isempty(options.V1FileReader)
    options.V1FileReader = did2.convert.v1Files('get');
end

% Ids this pass mints are derived from their source document's id and role,
% counted in one context for the run (did2.convert.mintId; practice (b) of
% [migration reliability practices], Jess Haley, 2026-10-26), so two minted
% for one (source, role) are told apart by their ordinal.
mintDepth = did2.convert.mintId('-depth');
did2.convert.mintId('-push', '');
restoreMint = onCleanup(@() did2.convert.mintId('-popto', mintDepth)); %#ok<NASGU>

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
armingMigrators = options.ArmingMigrators;
if isempty(armingMigrators)
    armingMigrators = defaultArmingMigrators();
end

% DENOMINATOR FIRST, and unconditionally. Every field below is defined before a
% single document is read, so "did not run" and "ran and found nothing" are
% different readings of the same struct rather than the same reading.
report = struct( ...
    'documents_inspected',            0, ...
    'documents_unreadable',           0, ...
    'documents_with_epoch_id',        0, ...
    'epoch_strings_read',             0, ...
    'strings_by_source', struct('source', {}, 'documents', {}, ...
                                'distinct_strings', {}), ...
    'strings_declined',               0, ...
    'strings_declined_distinct',      0, ...
    'session_documents_seen',         0, ...
    'distinct_epoch_id_strings',      0, ...
    'distinct_session_epoch_pairs',   0, ...
    'pairs_minus_strings',            0, ...
    'epochs_found_existing',          0, ...
    'epochs_minted',                  0, ...
    'epoch_session_links_emitted',    0, ...
    'epoch_session_links_lost',       0, ...
    'skipped_synthetic',              0, ...
    'skipped_no_session_id',          0, ...
    'skipped_no_session_document',    0, ...
    'skipped_ambiguous_session',      0, ...
    'method_parameters_seen',         0, ...
    'method_parameters_edges_filled', 0, ...
    'method_parameters_unresolved',   0, ...
    'method_parameters_epoch_not_in_batch', 0, ...
    ...
    ... % THE ARMING DENOMINATOR AND WHAT BECAME OF IT. `..._offered` counts
    ... % every body every armed migrator handed back; `..._carried` counts the
    ... % ones that reached result.migrated; `..._dropped` is the difference and
    ... % equals the sum of the five named reasons below it. A body minted by a
    ... % migrator and discarded here is the defect this instrument exists for --
    ... % it would have left `time_reference_1` pointing outside the batch, and
    ... % the corpus digest prints no orphan counter (open item #95).
    'arming_calls',                        0, ...
    'arming_bodies_offered',               0, ...
    'arming_bodies_carried',               0, ...
    'arming_bodies_dropped',               0, ...
    'arming_bodies_dropped_declined',      0, ...
    'arming_bodies_dropped_id_not_preserved',   0, ...
    'arming_bodies_dropped_undeclared_edge',    0, ...
    'arming_bodies_dropped_not_rebuilt',   0, ...
    'arming_bodies_dropped_epoch_lost',    0, ...
    'arming_extra_bodies_offered',         0, ...
    'arming_extra_bodies_carried',         0, ...
    'arming_calls_returning_multiple',     0, ...
    'arming_max_bodies_per_call',          0, ...
    'arming_edge_declaration_unchecked',   0, ...
    'arming_vacuous',                   true, ...
    'epoch_index_report',      did2.convert.epochIndex.blankReport(), ...
    ... % #60 OPTION A -- acquisition_epoch's clocks become the epoch's own
    ... % time_reference_# family. `..._sources_seen` is the DENOMINATOR: how
    ... % many acquisition_epoch documents this pass looked at, whether or not
    ... % any produced a reference. `..._vacuous` is TRUE when the batch held
    ... % none at all, so a run with nothing to do cannot read as a run that
    ... % did everything -- every zero under it is then a zero over a zero.
    'epoch_extent_sources_seen',           0, ...
    'epoch_extent_clocks_read',            0, ...
    'epoch_extent_references_emitted',     0, ...
    ... % emitted MINUS survived: a reference built and validated but dropped by
    ... % the re-fold, which would leave the epoch's edge dangling. Optional edges
    ... % do not fail validation, so without this counter the loss is silent.
    'epoch_extent_references_lost',        0, ...
    'epoch_extent_epochs_given_extent',    0, ...
    'epoch_extent_refused_no_epoch_string', 0, ...
    'epoch_extent_refused_no_clocks',      0, ...
    'epoch_extent_refused_no_epoch_document', 0, ...
    'epoch_extent_refused_no_session_document', 0, ...
    'epoch_extent_skipped_no_time',        0, ...
    'epoch_extent_duplicate_clock',        0, ...
    'epoch_extent_conflicting_clock',      0, ...
    ... % [dev_global_time unit is measured]: on the time model's schema, a
    ... % dev_global_time clock carries its source as v1 (0 on today's schema)
    'epoch_extent_dev_global_time_carried', 0, ...
    'epoch_extent_refused_no_system',      0, ...
    'epoch_extent_referent_device',        0, ...
    'epoch_extent_refused_no_device',      0, ...
    ... % [agreeing untied sources count as one] (Jess Haley, 2026-11-12):
    ... % `..._untied_epochs` is the DENOMINATOR of the untied decision (distinct
    ... % (session, epoch) pairs holding at least one untied source); every one
    ... % is either anchored or carried, so anchored + epochs_carried equals it.
    ... % `..._several_sources_anchored` is the part of `..._session_anchored`
    ... % whose epoch had MORE THAN ONE untied source, all stating the same
    ... % clocks in the same order with identical t0/t1.
    'epoch_extent_untied_epochs',          0, ...
    'epoch_extent_untied_session_anchored', 0, ...
    'epoch_extent_untied_several_sources_anchored', 0, ...
    'epoch_extent_untied_epochs_carried',  0, ...
    'epoch_extent_carried_sources',        0, ...
    'epoch_extent_carried_source_ids',     {{}}, ...
    'epoch_extent_vacuous',             true, ...
    'metadata_ingested_seen',              0, ...
    'metadata_ingested_already_folded',    0, ...
    'metadata_ingested_edges_stamped',     0, ...
    'metadata_ingested_folds_emitted',     0, ...
    'metadata_ingested_folds_withheld',    0, ...
    'metadata_refused_no_epoch_string',    0, ...
    'metadata_refused_no_epoch_document',  0, ...
    'metadata_refused_migrator_declined',  0, ...
    'metadata_refused_unsafe_output',      0, ...
    'metadata_refused_total',              0, ...
    'metadata_fold_vacuous',               true, ...
    ... % THE SECOND ARMED FOLD (#60, 2026-08-17) -- `stimulus_response_scalar`.
    ... % A PARALLEL COUNTER SET rather than a widened `metadata_*` one: the two
    ... % folds refuse for the same REASONS and over different DENOMINATORS, and
    ... % one shared counter would make "273 responses had no epoch document"
    ... % indistinguishable from "59 metadata readers did". The vocabulary is
    ... % deliberately identical name-for-name so the two can be read side by
    ... % side, and tests/+did2/+unittest/testEpochMintResponseArming.m asserts
    ... % that correspondence rather than trusting it to survive editing.
    'response_scalar_seen',                0, ...
    'response_scalar_already_folded',      0, ...
    'response_scalar_edges_stamped',       0, ...
    'response_scalar_folds_emitted',       0, ...
    'response_scalar_folds_withheld',      0, ...
    'response_refused_no_epoch_string',    0, ...
    'response_refused_no_epoch_document',  0, ...
    'response_refused_migrator_declined',  0, ...
    'response_refused_unsafe_output',      0, ...
    'response_refused_total',              0, ...
    'response_fold_vacuous',               true, ...
    ... % THE THIRD ARMED FOLD (#60) -- `syncrule_mapping`. A PARALLEL COUNTER
    ... % SET, name-for-name with the other two, for the same reason: the three
    ... % folds refuse for the same REASONS over different DENOMINATORS, and one
    ... % shared counter would make "273 responses had no epoch document"
    ... % indistinguishable from "2,484 sync mappings did". The vocabulary is
    ... % identical so the three can be read side by side;
    ... % tests/+did2/+unittest/testEpochMintResponseArming.m asserts that
    ... % correspondence rather than trusting it to survive editing. This fold
    ... % stamps TWO endpoint edges (epoch_id_1 / epoch_id_2) per source, one per
    ... % epochnode, and its migrator's branch 1 emits clock_alignment + two
    ... % relative_reference bodies; `edges_stamped` counts the source documents
    ... % whose BOTH endpoints resolved, not the individual edges.
    'syncrule_seen',                       0, ...
    'pyraview_seen',                       0, ...
    'pyraview_refused_no_epoch_string',    0, ...
    'pyraview_refused_no_epoch_document',  0, ...
    'pyraview_refused_migrator_declined',  0, ...
    'pyraview_refused_unsafe_output',      0, ...
    'pyraview_folds_emitted',              0, ...
    'pyraview_folds_withheld',             0, ...
    'pyraview_deferred_seen',              0, ...
    'pyraview_deferred_resolved',          0, ...
    'pyraview_deferred_unresolved',        0, ...
    'pyraview_deferred_epochs_minted',     0, ...
    ... % [every epoch clock time names its system's device] (T7, Jess Haley,
    ... % 2026-12-03), the time model only: owner-less lift times given their
    ... % system's device (ownLiftedTimes), and deferred pyraviews' epoch times
    ... % found to be one device's time on the epoch (ownPyraviewTimes)
    'epoch_lift_times_owned',              0, ...
    'pyraview_times_owned',                0, ...
    ... % [spike waveforms built now] (Jess Haley, 2026-11-10), D3: the
    ... % spikewaves pass 1 deferred (did2:convert:needsEpochContext), re-run
    ... % with their epoch (resolveDeferredSpikewaves). seen is the denominator:
    ... % seen = resolved + unresolved + carried_dependent + quarantined.
    'spikewaves_deferred_seen',            0, ...
    'spikewaves_deferred_resolved',        0, ...
    'spikewaves_deferred_unresolved',      0, ...
    'spikewaves_deferred_quarantined',     0, ...
    'spikewaves_deferred_carried_dependent', 0, ...
    'spikewaves_deferred_epochs_minted',   0, ...
    ... % [parked epochid is a link, not a term] (Jess Haley, 2026-12-01):
    ... % the settings documents pass 1 deferred for their epoch
    ... % (spike_extraction_parameters_modification, vmspikefilteringparameters;
    ... % did2:convert:needsEpochContext), re-run with their epoch link
    ... % (resolveDeferredMethods), or carried whole as v1 (carry-185). seen is
    ... % the denominator: seen = resolved + carried_unresolved + quarantined.
    'methods_deferred_seen',               0, ...
    'methods_deferred_resolved',           0, ...
    'methods_deferred_carried_unresolved', 0, ...
    'methods_deferred_quarantined',        0, ...
    'methods_deferred_epochs_minted',      0, ...
    ... % [one bath shape] (Jess Haley, 2026-10-27): the bath anchors
    ... % resolveDeferredBaths handed on (see resolveBathAnchors).
    ... % handed_over is the denominator. [a bath on an epoch names the
    ... % epoch's time on its clock] (R4): baths re-pointed at their epoch's
    ... % time on v1's epoch_clock, baths carried (carry-157) because the
    ... % epoch has no one such time, and re-pointed baths that did not
    ... % validate. (The old shape's found / repointed / refused_* counters
    ... % went with that shape, DID-matlab #608.)
    'bath_anchors_handed_over',            0, ...
    'bath_anchors_on_epoch_time',          0, ...
    'bath_anchors_carried_no_epoch_time',  0, ...
    'bath_anchors_refused_invalid',        0, ...
    ... % baths whose clock is their ingested epoch table's and whose epoch
    ... % has no time on it yet: the ingested archive is in the batch and
    ... % resolveEpochProbemap mints the epoch's times from it, then re-points
    ... % them (or carries them, carry-157). handed_over = on_epoch_time +
    ... % carried_no_epoch_time + waiting_for_ingested_times.
    'bath_anchors_waiting_for_ingested_times', 0, ...
    ... % of the carried baths' region parts (VH-Lab/DID-matlab#682): kept
    ... % because a document that stays names the part ([region parts]: one
    ... % per subject and region, shared), or dropped with the bath because
    ... % none does. Each part is counted once.
    'bath_region_parts_kept_named_elsewhere', 0, ...
    'bath_region_parts_dropped_with_carry',   0, ...
    'syncrule_already_folded',             0, ...
    'syncrule_edges_stamped',              0, ...
    'syncrule_folds_emitted',              0, ...
    'syncrule_folds_withheld',             0, ...
    'syncrule_refused_no_epoch_string',    0, ...
    'syncrule_refused_no_epoch_document',  0, ...
    'syncrule_refused_migrator_declined',  0, ...
    'syncrule_refused_unsafe_output',      0, ...
    'syncrule_endpoint_unplaced',  0, ...
    'syncrule_endpoint_references_minted', 0, ...
    'syncrule_refused_total',              0, ...
    'syncrule_fold_vacuous',               true, ...
    'syncrule_endpoint_first_reason',      '', ...
    ... % ==================================================================
    ... % #2 "MEASURE FIRST" (team decision 2026-08-20) -- REPORT-ONLY.
    ... % Two numbers the epochprobemap-decomposition decision needs, taken off
    ... % the batch this pass already reads and CHANGING NOTHING: no document is
    ... % minted, folded or edge-stamped from any counter below. It is the same
    ... % stance as `pairs_minus_strings` and `strings_by_source` above -- an
    ... % observation, not a conversion. See measureIngestionProbemap.
    ... %
    ... % MEASUREMENT 1 -- PROBES-PER-EPOCH. `epochfiles_ingested.epochprobemap`
    ... % is the tab-delimited serialize() of an ndi.epoch.epochprobemap_daqsystem
    ... % array (NDI origin/main +ndi/+epoch/epochprobemap_daqsystem.m:136-168):
    ... % a header line `name<TAB>reference<TAB>type<TAB>devicestring<TAB>
    ... % subjectstring` then ONE line per probe. The probe-row count is the fold's
    ... % 1 -> N fan-out. `probemap_vacuous` LEADS the group, for the reason every
    ... % other _vacuous flag in this report does: a corpus with no
    ... % epochfiles_ingested document makes every number below it a zero over a
    ... % zero denominator, and must not read as a corpus where the fold found
    ... % nothing to fan out.
    'probemap_vacuous',                    true, ...
    'probemap_documents_seen',             0, ...
    'probemap_nonempty',                   0, ...
    'probemap_empty',                      0, ...
    'probemap_char_shape',                 0, ...
    'probemap_struct_shape',               0, ...
    'probemap_unrecognized_header',        0, ...
    'probemap_probe_rows_total',           0, ...
    'probemap_docs_with_rows',             0, ...
    'probemap_docs_zero_rows',             0, ...
    'probemap_probe_rows_min',             0, ...
    'probemap_probe_rows_max',             0, ...
    ... % The full per-count tally {probe_rows, documents}. A struct array, not a
    ... % scalar -- rendered by a dedicated block in tools/census_digest.py and
    ... % listed in test_batch_pass_wiring.NOT_RENDERED_YET, exactly as
    ... % `strings_by_source` is.
    'probemap_rows_by_count', struct('probe_rows', {}, 'documents', {}), ...
    ... %
    ... % MEASUREMENT 2 -- #30-OBSERVATION OVERLAP. The question the team asked is
    ... % "would minting a per-epoch observation from the probemap DUPLICATE a #30
    ... % recording-observation that already covers the same (subject, epoch)".
    ... % What is COMPUTABLE at this hook and what is NOT is stated in the header
    ... % of measureIngestionProbemap; the short version is that a #30 observation
    ... % (base.name == 'migrated_recording_observation', from jRecordingObservation)
    ... % carries a SESSION anchor, never an epoch one, so the per-EPOCH overlap is
    ... % 0 by construction (recording_obs_epoch_scoped) and the answerable overlap
    ... % is at the (session, subject) level.
    'overlap_vacuous',                     true, ...
    'recording_obs_seen',                  0, ...
    'recording_obs_session_scoped',        0, ...
    'recording_obs_epoch_scoped',          0, ...
    'recording_obs_anchor_unresolved',     0, ...
    'probemap_subject_attributions',       0, ...
    'probemap_distinct_subject_strings',   0, ...
    'probemap_subject_strings_matched',    0, ...
    'probemap_subject_strings_unmatched',  0, ...
    'probemap_epoch_subject_covered',      0, ...
    'probemap_epoch_subject_uncovered',    0, ...
    'mint_quarantined',               0, ...
    'ran',                            false, ...
    'epoch_index', struct('session_id', {}, 'local_identifier', {}, ...
                          'epoch_document_id', {}));
result.epoch_mint = report;

if ~isfield(result, 'migrated') || isempty(result.migrated)
    report.ran = true;
    % a settings document pass 1 deferred for its epoch, alone in its batch:
    % no epoch can be resolved, so it is carried ([parked epochid is a link,
    % not a term], resolveDeferredMethods)
    if ~isfield(result, 'migrated'); result.migrated = {}; end
    [result, report] = resolveDeferredMethods(result, report, ...
        containers.Map('KeyType', 'char', 'ValueType', 'char'), options);
    result.epoch_mint = report;
    return;
end
report.ran = true;

docs = result.migrated;
n = numel(docs);
report.documents_inspected = n;

% --- read every document once into a flat row -----------------------------
% A document this cannot read is COUNTED, never dropped. An all-zero report
% that could not read its input must not be indistinguishable from a clean one:
% that is the silentLoss failure, and it cost two days.
% `epochValues{k}` / `epochSources{k}` are CELL ROWS held beside `rows` rather
% than inside it: a struct array field cannot hold a cell without the
% struct('f', {{c}}) double-brace, and that trap has already produced one
% silently-empty reader in this package. `rows(k).epoch_string` is kept as the
% FIRST string only, for the code paths that want a single answer.
rows = struct('class_name', {}, 'value_kind', {}, 'epoch_string', {}, ...
              'session_id', {}, 'doc_id', {}, 'datestamp', {});
bodies = cell(1, n);
epochValues  = cell(1, n);
epochSources = cell(1, n);
declinedValues = {};
for k = 1:n
    epochValues{k}  = {};
    epochSources{k} = {};
    try
        b = docs{k}.toStruct();
        bodies{k} = b;
        [hits, declined] = did2.validate.epochStrings(b);
        epochValues{k}  = {hits.value};
        epochSources{k} = {hits.source};
        if ~isempty(declined)
            declinedValues = [declinedValues, {declined.value}]; %#ok<AGROW>
        end
        first = '';
        if ~isempty(hits); first = hits(1).value; end
        [~, valueKind] = did2.convert.statementKind(b);
        rows(k) = struct( ...
            'class_name',   classNameOf(b), ...
            'value_kind',   valueKind, ...
            'epoch_string', first, ...
            'session_id',   did2.convert.sessionOf(b), ...
            'doc_id',       baseField(b, 'id'), ...
            'datestamp',    creationTime(b));
    catch
        report.documents_unreadable = report.documents_unreadable + 1;
        rows(k) = struct('class_name', '', 'value_kind', '', 'epoch_string', '', ...
            'session_id', '', 'doc_id', '', 'datestamp', '');
    end
end

allStrings = [epochValues{:}];
report.epoch_strings_read = numel(allStrings);
hasEpoch = ~cellfun(@isempty, epochValues);
report.documents_with_epoch_id = sum(hasEpoch);
if isempty(allStrings)
    report.distinct_epoch_id_strings = 0;
else
    report.distinct_epoch_id_strings = numel(unique(allStrings));
end
% PER-SOURCE, so a source that contributes nothing is visibly a zero rather than
% an absence. This is the whole point of consolidating onto one reader: the
% stimulus-response rows below were invisible to every previous counter.
report.strings_by_source = perSourceCounts(epochValues, epochSources);
report.strings_declined = numel(declinedValues);
if isempty(declinedValues)
    report.strings_declined_distinct = 0;
else
    report.strings_declined_distinct = numel(unique(declinedValues));
end

% --- #2 "measure first": probemap fan-out + #30 overlap (REPORT-ONLY) ------
% Computed HERE, off the snapshots `rows` / `bodies` taken at the top of this
% function, so it reads the batch as it ARRIVED -- before this pass mints any
% epoch, stamps any edge or folds anything. It writes only `report.*` fields and
% returns nothing to the batch, so every later return path carries the numbers
% and none of them changes a document. See measureIngestionProbemap.
report = measureIngestionProbemap(report, rows, bodies, n);

% --- index the session documents ------------------------------------------
% base.session_id -> the session document's base.id, plus a count so a session
% id claimed by two documents is refused rather than guessed at.
sessionDocId = containers.Map('KeyType', 'char', 'ValueType', 'char');
sessionDocCount = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:n
    if ~strcmp(rows(k).class_name, 'session'); continue; end
    report.session_documents_seen = report.session_documents_seen + 1;
    sid = rows(k).session_id;
    if isempty(sid) || isempty(rows(k).doc_id); continue; end
    if isKey(sessionDocCount, sid)
        sessionDocCount(sid) = sessionDocCount(sid) + 1;
    else
        sessionDocCount(sid) = 1;
        sessionDocId(sid) = rows(k).doc_id;
    end
end

% --- FIND, then create ----------------------------------------------------
% Seed the index from the `epoch` documents ALREADY in the batch. Without this
% the pass is not idempotent, and ndi.migrate.local documents itself as
% idempotent: re-running on a dataset that already has a <target>.sqlite reads
% every document back and runs the second pass again, so every re-run would mint
% a second `epoch` for the same (session, id) pair while the source documents
% still carry their `epochid` string. A find-or-create that only creates is a
% duplicate factory.
epochIdByKey = containers.Map('KeyType', 'char', 'ValueType', 'char');
% The epochs that were ALREADY in the batch. They are never rebuilt, so they
% cannot fail validation here and are alive unconditionally -- which is exactly
% what the carry decision below needs to know, and what it must not confuse
% with "absent from out.migrated".
foundExistingIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
indexRows = struct('session_id', {}, 'local_identifier', {}, ...
                   'epoch_document_id', {});
for k = 1:n
    if ~strcmp(rows(k).class_name, 'epoch'); continue; end
    lid = '';
    for blk = {'entity', 'epoch'}   % #88: the entity block; `epoch` before
        e = did2.document.blockOf(bodies{k}, blk{1});   % either layout
        if ~isempty(e) && isempty(lid)
            lid = charField(e, {'local_identifier'});
        end
    end
    if isempty(lid) || isempty(rows(k).doc_id); continue; end
    existingKey = pairKey(rows(k).session_id, lid);
    if isKey(epochIdByKey, existingKey); continue; end
    epochIdByKey(existingKey) = rows(k).doc_id;
    foundExistingIds(rows(k).doc_id) = true;
    report.epochs_found_existing = report.epochs_found_existing + 1;
    indexRows(end+1) = struct('session_id', rows(k).session_id, ...
        'local_identifier', lid, 'epoch_document_id', rows(k).doc_id); %#ok<AGROW>
end

% --- mint one epoch per distinct (session, epoch string) ------------------
% ONE DOCUMENT MAY CARRY SEVERAL EPOCH STRINGS, and they may name DIFFERENT
% epochs: `stimulus_response.stimulator_epochid` is the STIMULATOR's epoch and
% `element_epochid` is the RECORDING ELEMENT's, mapped onto each other by
% syncgraph.time_convert (tuning_response.m:245-246). Taking only the first
% would mint one of the two and silently lose the other, which is the same
% single-answer assumption that made the census blind to this family in the
% first place. So the loop is over every hit, not over `rows(k).epoch_string`.
refusedKeys = containers.Map('KeyType', 'char', 'ValueType', 'logical');
minted = {};
epochLinks = {};   % epochSessionLink: each minted epoch's included_in, where membership is stated
for k = 1:n
    sid = rows(k).session_id;
    for j = 1:numel(epochValues{k})
        es = epochValues{k}{j};
        if isempty(es); continue; end
        key = pairKey(sid, es);
        if isKey(epochIdByKey, key) || isKey(refusedKeys, key)
            continue;   % find-or-create: this pair already has its answer
        end
        if startsWith(es, 'whole_session_')
            refusedKeys(key) = true;
            report.skipped_synthetic = report.skipped_synthetic + 1;
            continue;
        end
        if isempty(sid)
            refusedKeys(key) = true;
            report.skipped_no_session_id = report.skipped_no_session_id + 1;
            continue;
        end
        if ~isKey(sessionDocId, sid)
            refusedKeys(key) = true;
            report.skipped_no_session_document = ...
                report.skipped_no_session_document + 1;
            continue;
        end
        if sessionDocCount(sid) > 1
            refusedKeys(key) = true;
            report.skipped_ambiguous_session = ...
                report.skipped_ambiguous_session + 1;
            continue;
        end
        body = mintEpoch(es, sid, sessionDocId(sid), rows(k).datestamp);
        epochIdByKey(key) = did2.document.idOf(body);
        minted{end+1} = body; %#ok<AGROW>
        % the epoch's session link, where membership is stated: validated and
        % emitted beside the mints, never in `minted` (every entry there is an epoch)
        epochLinks = [epochLinks, epochSessionLink(body, sessionDocId(sid), sid, rows(k).datestamp)]; %#ok<AGROW>
        indexRows(end+1) = struct('session_id', sid, 'local_identifier', es, ...
            'epoch_document_id', did2.document.idOf(body)); %#ok<AGROW>
    end
end

% --- #60 OPTION A: the epoch carries its own extents ------------------------
% TEAM DECISION (jess, in session, 2026-08-14), answering the one thing the #60
% signature left open. The signature says "acquisition_epoch dissolves and its
% clocks become relative_reference documents" and does NOT say who HOLDS them.
% Two readings were possible and only one survives the class going away:
%
%   (a) CHOSEN. The `epoch` holds them -- `epoch.time_reference_#` -> one
%       `relative_reference` per clock -- and each reference's `relative_to`
%       points at the SESSION. Non-circular, and it is the only option that
%       still stands when acquisition_epoch is gone. The team's words:
%       "A. Acquisition_epoch won't exist."
%   (b) REJECTED. acquisition_epoch keeps holding them, pointing at the epoch
%       (the shape `daqreader_epochdata_ingested` uses). Consistent with that
%       precedent, but it keeps a dissolving class load-bearing.
%
% WHY `relative_to` IS THE SESSION AND NOT THE EPOCH. Under (a) the holder IS
% the epoch, so anchoring to the epoch would make the document point at its own
% holder -- a self-reference that says nothing. The session is the referent the
% extent is actually measured against, and #51 established a session document
% exists in every corpus (run 31327383671, all six), so the required
% `relative_to` can always be filled. A reference that cannot be anchored is
% NOT emitted: `RequiredDependencies` is armed, so an empty required edge
% quarantines rather than sitting silently, and that is the correct outcome.
%
% THE INLINE `clocks` BLOCK IS DELIBERATELY LEFT IN PLACE. This pass ADDS the
% references and removes nothing, which is row #60's own rule -- "Nothing may
% be deleted until the corpus proves the fold" -- and the discipline that the
% 2,484 corpus-B quarantines were the price of skipping. Clearing the block is
% a follow-up gated on a corpus run, not on a decision. Until then the fact is
% stored twice, which is #69's defect and is the LESSER of the two evils here,
% recorded rather than glossed.
%
% ONE REFERENCE PER CLOCK, AND THE UNIQUENESS IS ALREADY DECLARED. `epoch.json`
% carries `referent_unique_by: {time_reference_#, value.clock}` -- so several
% acquisition_epoch documents sharing one epoch (the normal case: corpus B has
% 1,239 element_epoch documents over 149 epoch strings) must not each add their
% own copy of the same clock. Duplicates are counted and dropped; a duplicate
% that DISAGREES about t0/t1 is counted separately and still dropped, because
% picking a winner would be inventing a fact neither source states.
%
% [device clocks on one epoch] (Decided by Jess Haley, 2026-10-26, did-schema
% V_eta_go_forward_class_audit.md) amends option A: an epoch is ONE RECORDING,
% possibly from several acquisition systems, and "each system's extent is its
% own `relative_time_reference` on the epoch ... its `referent_id` THAT
% ACQUISITION SYSTEM's entity -- not the session". So each acquisition_epoch is
% first tied to its system: its element, up the `derived_from` chain, to the
% probe a probemap row of the same (session, epoch) names; the row's device
% string before ':' names the system (acquisition_system base.name, preserved
% from the v1 daqsystem). An extent that cannot be tied to EXACTLY ONE system
% mints nothing and its source is CARRIED (listed in
% `epoch_extent_carried_source_ids`, which resolveEpochProbemap keeps), and so
% is the second of two sources disagreeing about ONE system's clock (4).
% Uniqueness is by clock AND referent (the amended [time_reference uniqueness
% rule]).
%
% [untied epochs keep the session anchor] (Decided by Jess Haley, 2026-10-26):
% an epoch that cannot be tied to an acquisition system "is not carried when
% all of its extents come from one untied source and agree: it keeps a
% session-anchored time reference, using only the times the epoch states.
% Extents that come from several sources, or disagree, still carry it." So
% an untied source is held aside (untiedByKey) and decided after the loop.
% [agreeing untied sources count as one] (Jess Haley, 2026-11-12) amends it:
% SEVERAL untied sources of one epoch keep the session anchor too when they
% all state the same clock list in the same order with identical t0/t1
% (exact, isequaln); any difference still carries all of them.
sysIdx = deviceClockIndex(bodies, rows, n, result);
% THE SOURCES READ. An element's slice of an epoch is a v1 `element_epoch`
% handed on by pass 1 ([retired classes leave V2], Decided by Jess Haley,
% 2026-10-25, step (1): v1_to_v2 HAND_ON_CLASSES), or, in a batch written
% before, the `acquisition_epoch` pass 1 renamed it to. A v1 element_epoch
% pass 1 CARRIED (result.source_outputs `carried`: [dependents of a carried
% document carry], carry-064; a clock list it cannot read, carry-038 /
% carry-009) is not read: the stamp alone cannot tell it from one handed on,
% as in did2.convert.foldGenericFiles, and it was never read before.
passOneCarried = passOneCarriedIds(result);
carriedSources = {};
clocksByKey = containers.Map('KeyType', 'char', 'ValueType', 'any');
untiedByKey = containers.Map('KeyType', 'char', 'ValueType', 'any');
SESSION_ANCHOR = char([0 'session']);   % referent placeholder: the session document
for k = 1:n
    if ~isElementEpochSlice(rows(k).class_name, rows(k).doc_id, passOneCarried); continue; end
    report.epoch_extent_sources_seen = report.epoch_extent_sources_seen + 1;
    % The `epochid` MIXIN string specifically -- acquisition_epoch's chain is
    % {base, epochid}, the same shape the metadata fold reads. Taking
    % "whichever string this body has" is the error the loops above avoid.
    es = valueForSource(epochValues{k}, epochSources{k}, 'epochid');
    if isempty(es)
        report.epoch_extent_refused_no_epoch_string = ...
            report.epoch_extent_refused_no_epoch_string + 1;
        continue;
    end
    entries = acquisitionEpochClocks(bodies{k});
    if isempty(entries)
        report.epoch_extent_refused_no_clocks = ...
            report.epoch_extent_refused_no_clocks + 1;
        continue;
    end
    report.epoch_extent_clocks_read = ...
        report.epoch_extent_clocks_read + numel(entries);
    sysId = extentSystemOf(bodies{k}, rows(k).session_id, es, sysIdx);
    if isempty(sysId)
        report.epoch_extent_refused_no_system = ...
            report.epoch_extent_refused_no_system + 1;
        ukey = pairKey(rows(k).session_id, es);
        held = {};
        if isKey(untiedByKey, ukey); held = untiedByKey(ukey); end
        held{end+1} = struct('source', rows(k).doc_id, 'entries', {entries}); %#ok<AGROW>
        untiedByKey(ukey) = held;
        continue;
    end
    % [a rig's clock belongs to its device] (Jess Haley, 2026-11-19, did-schema
    % docs/plans/did_v2_standing_wiring_plan.md): the reference's referent is
    % the rig's device entity (the acquisition_system's `device_id`, minted by
    % +migrators_j/daqsystem.m), not the configuration. There is no fallback
    % to the configuration ([unnamed rig is malformed], Jess Haley,
    % 2026-11-26: a rig with no name is carried as v1 and has no
    % configuration; every other rig has its device): a system that names no
    % device places no reference, and the source is carried, counted.
    owner = clockOwnerOf(sysIdx, sysId);
    if isempty(owner)
        report.epoch_extent_refused_no_device = ...
            report.epoch_extent_refused_no_device + 1;
        carriedSources{end+1} = rows(k).doc_id; %#ok<AGROW>
        continue;
    end
    report.epoch_extent_referent_device = ...
        report.epoch_extent_referent_device + numel(entries);
    for i = 1:numel(entries)
        entries{i}.system = owner;
        entries{i}.source = rows(k).doc_id;
    end
    key = pairKey(rows(k).session_id, es);
    if isKey(clocksByKey, key)
        clocksByKey(key) = [clocksByKey(key), entries];
    else
        clocksByKey(key) = entries;
    end
end
% [untied epochs keep the session anchor], as amended by [agreeing untied
% sources count as one] (Jess Haley, 2026-11-12): an epoch whose extents ALL
% come from untied sources (no tied extent for it either), each agreeing with
% itself and, when there are several, all stating the same clocks in the same
% order with identical t0/t1, keeps them, anchored on the session document;
% otherwise every untied source is carried. The sources state one extent, so
% the FIRST source's entries are kept and its id is the one the reference
% derives from; the others restate it and are neither kept nor carried.
untiedKeys = untiedByKey.keys();
report.epoch_extent_untied_epochs = numel(untiedKeys);
for u = 1:numel(untiedKeys)
    held = untiedByKey(untiedKeys{u});
    if ~isKey(clocksByKey, untiedKeys{u}) && untiedSourcesAgree(held)
        entries = held{1}.entries;
        for i = 1:numel(entries)
            entries{i}.system = SESSION_ANCHOR;
            entries{i}.source = held{1}.source;
        end
        clocksByKey(untiedKeys{u}) = entries;
        report.epoch_extent_untied_session_anchored = ...
            report.epoch_extent_untied_session_anchored + 1;
        if ~isscalar(held)
            report.epoch_extent_untied_several_sources_anchored = ...
                report.epoch_extent_untied_several_sources_anchored + 1;
        end
    else
        report.epoch_extent_untied_epochs_carried = ...
            report.epoch_extent_untied_epochs_carried + 1;
        for h = 1:numel(held)
            carriedSources{end+1} = held{h}.source; %#ok<AGROW>
        end
    end
end
report.epoch_extent_vacuous = (report.epoch_extent_sources_seen == 0);

% `.Count`, NOT `numel`: numel() on a containers.Map returns 1 (it is a scalar
% handle object), so a count written that way reads 1 forever regardless of what
% is in the map. A denominator that cannot move is worse than no denominator.
% double(), and it is not cosmetic. `containers.Map.Count` returns UINT64, and
% uint64 arithmetic SATURATES: `pairs - strings` below could never go negative,
% so a day when the string count exceeded the pair count -- which would mean the
% reader or the key is broken -- would report a reassuring 0 instead of a
% negative number. An instrument whose error case is indistinguishable from
% "nothing to report" is the defect this whole pass exists to avoid. It also
% made verifyEqual fail on class rather than value, which is how it was found.
report.distinct_session_epoch_pairs = ...
    double(epochIdByKey.Count) + double(refusedKeys.Count);
% THE MEASUREMENT THIS PASS EXISTS FOR, restated as a number the report carries.
% Keying on the id STRING alone would produce `distinct_epoch_id_strings`
% groups; keying on the PAIR produces `distinct_session_epoch_pairs`. The
% difference is the number of epochs that the string key would have FUSED --
% 142 of 149 distinct ids in corpus B, measured, not predicted.
report.pairs_minus_strings = ...
    report.distinct_session_epoch_pairs - report.distinct_epoch_id_strings;

% --- fill the ONE declared, fillable epoch edge ---------------------------
changedIdx = [];
% The primary body whose id must come back out of the re-fold for `changedIdx(j)`
% to be replaced. Kept EXPLICITLY rather than taken from `rows(...).doc_id`,
% because a fold that does not preserve the id would otherwise match nothing,
% leave the original in place and report nothing -- a silent no-op. The carry
% loop refuses such a fold out loud instead, and this array is what lets it.
changedPrimaryId = {};
% Which armed call, if any, produced the body at changedIdx(j). Index into
% `armings`; 0 for a plain in-place edge fill (method_parameters) that no
% migrator was involved in.
changedArming = [];
% One entry per armed migrator CALL, not per body: {index, primary_id,
% extra_ids, body_count, epoch_id, is_metadata_fold}. The CALL is the unit
% because the carry decision is all-or-nothing across it.
armings = {};
extraBodies = {};    % bodies 2..N of every armed call, awaiting the re-fold

% THE IDS ARE TRACKED SEPARATELY, AND THAT IS THE WHOLE BUG FROM 68a1900.
% Putting a body in `extraBodies` gets it VALIDATED (it joins `rebuildIn`) and
% does NOT get it EMITTED: the append-back loop below is driven entirely by
% `armings{a}.extra_ids`, so a body with no arming entry is built, validated and
% then dropped on the floor -- the exact failure the comment above that loop
% names. The epoch meanwhile kept the `time_reference_#` edge pointing at it, so
% the result was a dangling reference. CI caught all three tests; this list and
% the append loop after the mint are the repair.
extentRefIds = {};
% the time model (did-schema #306, #449): the extents are the epoch's times,
% and the epoch names none of them
% (epoch document id | system id | clock) -> {reference id, t0, t1}: the
% per-system references a syncrule_mapping's two ends become ([device clocks on
% one epoch] (3)), and minted index by epoch id so an endpoint may add one
extentByKey = containers.Map('KeyType', 'char', 'ValueType', 'any');
mintedIdxById = containers.Map('KeyType', 'char', 'ValueType', 'double');
for m = 1:numel(minted)
    mintedIdxById(char(did2.document.idOf(minted{m}))) = m;
end
for m = 1:numel(minted)
    epochBody = minted{m};
    key = pairKey(did2.convert.sessionOf(epochBody), ...
        did2.document.blockOf(epochBody, 'entity').local_identifier);   % either layout
    if ~isKey(clocksByKey, key); continue; end
    sessionDocumentId = depValueOf(epochBody, 'session_id');
    if isempty(sessionDocumentId)
        % a stated session ([session membership is stated, not stored]):
        % mintEpoch wrote no edge, and the session it was given -- what the
        % edge would name -- is noted outside the body
        sessionDocumentId = did2.convert.sessionLedger('lookup', epochBody);
    end
    if isempty(sessionDocumentId)
        % Cannot happen through mintEpoch, which sets it unconditionally --
        % asserted rather than assumed, because a silently unanchored
        % reference is the invented-empty-edge pattern.
        report.epoch_extent_refused_no_session_document = ...
            report.epoch_extent_refused_no_session_document + 1;
        continue;
    end
    entriesHere = clocksByKey(key);
    for i = 1:numel(entriesHere)
        if strcmp(entriesHere{i}.system, SESSION_ANCHOR)
            entriesHere{i}.system = sessionDocumentId;   % [untied epochs keep the session anchor]
        end
    end
    [refs, stats] = epochExtentReferences(entriesHere, ...
        sessionDocumentId, did2.convert.sessionOf(epochBody), creationTime(epochBody), ...
        did2.document.idOf(epochBody));
    report.epoch_extent_dev_global_time_carried = ...
        report.epoch_extent_dev_global_time_carried + stats.dev_global_time;
    report.epoch_extent_skipped_no_time = ...
        report.epoch_extent_skipped_no_time + stats.no_time;
    report.epoch_extent_duplicate_clock = ...
        report.epoch_extent_duplicate_clock + stats.duplicate;
    report.epoch_extent_conflicting_clock = ...
        report.epoch_extent_conflicting_clock + stats.conflicting;
    carriedSources = [carriedSources, stats.carried]; %#ok<AGROW>
    if isempty(refs); continue; end
    for r = 1:numel(refs)
        % did-schema #88: one `time_reference_id` edge declared `multiple`,
        % repeated, not a numbered `time_reference_#` family
        % [times are linked from the time, not the epoch] (Jess Haley,
        % 2026-12-02): on the time model's schema the epoch names no time;
        % its times name it by frame_id (did2.convert.epochTime)
        % TWO LISTS, TWO JOBS. `extraBodies` gets the body VALIDATED (it joins
        % rebuildIn); `extentRefIds` gets it EMITTED (the append loop after the
        % mint). Using only the first is what dropped them in 68a1900.
        extraBodies{end+1} = refs{r}; %#ok<AGROW>
        extentRefIds{end+1} = did2.document.idOf(refs{r}); %#ok<AGROW>
        [rc, rs, rd] = extentValue(refs{r});
        extentByKey(extentKey(did2.document.idOf(epochBody), referentOf(refs{r}), rc)) = ...
            {did2.document.idOf(refs{r}), rs, rd};
    end
    % Code scanning flags this line as "variable appears to change size on
    % every loop iteration" (alert 218). FALSE POSITIVE, verified by reading
    % rather than assumed -- the same check did2.convert.epochClockReferences records for
    % alerts 170 and 171. `minted` is indexed by `m` over `1:numel(minted)`, so
    % this OVERWRITES an existing cell and cannot grow it; the only growth in
    % this loop is `extraBodies{end+1}` two lines up, which carries the
    % house-style AGROW pragma. Preallocating here would mean preallocating a
    % cell that is already exactly the right size.
    minted{m} = epochBody;
    report.epoch_extent_references_emitted = ...
        report.epoch_extent_references_emitted + numel(refs);
    report.epoch_extent_epochs_given_extent = ...
        report.epoch_extent_epochs_given_extent + 1;
end
carriedSources = unique(carriedSources(~cellfun(@isempty, carriedSources)), 'stable');
report.epoch_extent_carried_source_ids = carriedSources;
report.epoch_extent_carried_sources = numel(carriedSources);

% The epoch-edge declaration check reads the SCHEMA (epochIndex, which walks the
% superclass chain and answers false when it cannot look). It is consulted only
% when the caller asked for validation: `Validate=false` says the caller has
% turned schema checking off for this call, and a guard whose verdict depended
% on whether a schema path happened to be configured would make a silent
% configuration difference change the DATA. The skips are counted, not assumed.
edgeIndex = did2.convert.epochIndex([], 'SchemaCache', options.SchemaCache);
checkEdgeDeclaration = options.Validate;
% class name -> 1 declares / 0 does not / -1 could not be checked. See
% declaresEpochEdge for why the third value cannot be recovered from
% epochIndex's counters alone.
edgeMemo = containers.Map('KeyType', 'char', 'ValueType', 'double');
% NOTE the `is_metadata_fold` flag on each `armings` entry, which replaced a
% parallel `metadataFoldIdx` array. The reason for recording it at all is
% unchanged: after the rebuild the body in `docs{k}` may be either the folded
% document or the original passthrough (whichever survived), so asking "what
% class is it now" cannot tell an emitted fold from a withheld one -- which is
% precisely the number to report.
% The standalone `method` document (did-schema #88; the class was
% `method_parameters` before, and jCalculation / the spike-settings migrators
% emit `method`). The report counters keep their `method_parameters_*` names:
% they are report keys tools/census_digest.py and runCorpusDiscovery read, and
% renaming them would break the comparison with earlier runs. The source name
% 'method_parameters' below is did2.validate.epochStrings' label for the parked
% string, not a class name.
for k = 1:n
    if ~strcmp(rows(k).class_name, 'method'); continue; end
    report.method_parameters_seen = report.method_parameters_seen + 1;
    if ~isempty(depValueOf(bodies{k}, 'epoch_id'))
        continue;   % already filled (a re-run); find-or-create, not create
    end
    % The PARKED string specifically, not "whichever string this body has".
    % jMethodParameters:120-127 writes it to `other.epochid`, and the removal
    % below removes exactly that field -- reading a different source here would
    % fill the edge from one fact and delete another.
    es = valueForSource(epochValues{k}, epochSources{k}, 'method_parameters');
    if isempty(es); continue; end
    key = pairKey(rows(k).session_id, es);
    if ~isKey(epochIdByKey, key)
        report.method_parameters_unresolved = ...
            report.method_parameters_unresolved + 1;
        continue;
    end
    b = bodies{k};
    b = setDep(b, 'epoch_id', epochIdByKey(key));
    % The parked string leaves in the same step the edge arrives. Leaving both
    % would store one fact twice with nothing saying which is authoritative --
    % the defect open item #69 exists for.
    mb = did2.document.blockOf(b, 'method');   % either layout (a standalone method)
    if ~isempty(mb) && isfield(mb, 'parameters') ...
            && (isstruct(mb.parameters) || iscell(mb.parameters))
        % #88: the parked string is the 'epochid' parameter entry; the edge
        % now says it, so the entry goes. The list is a struct array when
        % built and may be a cell of structs once it has been through a
        % document round trip (ragged entries), so both are read.
        ps = mb.parameters;
        keepP = true(1, numel(ps));
        for ii = 1:numel(ps)
            if iscell(ps); e = ps{ii}; else; e = ps(ii); end
            keepP(ii) = ~(isstruct(e) && isfield(e, 'variable') && isstruct(e.variable) ...
                && isfield(e.variable, 'name') ...
                && strcmp(char(e.variable.name), 'epochid'));
        end
        % a (flat) method document: its fields are the document's top level
        b.parameters = ps(keepP);
        if isempty(b.parameters)
            b = rmfield(b, 'parameters');
        end
    end
    bodies{k} = b;
    changedIdx(end+1)      = k;                %#ok<AGROW>
    changedPrimaryId{end+1} = rows(k).doc_id;  %#ok<AGROW>
    changedArming(end+1)   = 0;                %#ok<AGROW>
    report.method_parameters_edges_filled = ...
        report.method_parameters_edges_filled + 1;
end

% --- arm the ingested-metadata fold ---------------------------------------
% `daqmetadatareader_epochdata_ingested` -> `acquisition_metadata_file`, the
% TEAM-SIGNED fold (V_eta_ingested_payload_findings.md, TEAM-SIGN-OFF [daq
% ingested payloads], jess@walthamdatascience.com / 2026-08-08: "ONE new class,
% `acquisition_metadata_file`").
%
% THIS IS NOT A SECOND FOLD IMPLEMENTATION. The fold lives in
% +migrators_j/daqmetadatareader_epochdata_ingested.m and is called here
% unchanged. All this loop does is STAMP THE `epoch_id` EDGE the migrator is
% guarded on -- which is the handoff its own guard names in as many words:
%
%   +migrators_j/private/jEpochDocId.m
%     "The day the epoch pass stamps an `epoch_id` edge, these migrators
%      convert with no further change; the tests drive both branches."
%
% So the arming is one assignment, the fold stays under the tests that already
% pin it (testMigratorsJIngested's metadata block), and there is exactly one
% place that knows what an `acquisition_metadata_file` looks like.
%
% WHY HERE AND NOT IN A NEW BATCH PASS. Three reasons, in order of weight:
%
%   1. This pass already owns the exact half that was missing. Its own header
%      says the rewire is blocked because only a handful of V_eta classes
%      declare an `epoch_id` DEPENDENCY at all -- FOUR, re-measured 2026-08-11;
%      this sentence quoted the header's stale "THREE" and is corrected with it
%      -- and two of the four are not emitted by pass 1.
%      `acquisition_metadata_file` is one of those four. It is not
%      emitted by pass 1 for ONE reason -- no epoch document existed when the
%      migrator ran -- and this is the function, and the moment, at which one
%      does. `method_parameters` above is the same operation on the one class
%      that needed no fold to reach its edge.
%   2. A new pass could not be wired on both sides from here. The gate in
%      tests/+did2/+unittest/testBatchPassWiring.m requires every batch
%      post-pass to be called from all three DID harnesses AND from
%      ndi.migrate.local, which is in NDI-matlab -- a repository this session
%      has READ access to and no more. The escape hatch (a crossRepoDivergence
%      row) exists for divergences that are INTENDED; "the author could not
%      write the other repository" is not one, and taking it would convert a
%      real gap into an approved one, which that file names as the worse
%      failure. epochMint is already called from all four sites.
%   3. Ordering is already correct and already load-bearing. The stamp must
%      follow the mint, and the mint is above.
%
% NOTHING CAN BE LOST HERE, and that is a property of the rebuild path below
% rather than a claim about this loop. EVERY body an armed migrator returns is
% pushed through did2.convert.v1_to_v2 -- body 1 alongside the other changed
% bodies, bodies 2..N alongside the mints -- and the carry decision is ALL OR
% NOTHING per call: unless every one of them came back out, `docs{k}` keeps the
% ORIGINAL passthrough document (valid under its own restored source tombstone)
% and the extras are not appended. Whatever quarantined still lands in
% `result.quarantine`, which is a 0-quarantine gate failure and the correct
% volume for a builder that emitted an invalid document.
%
% "NOTHING CAN BE LOST" IS NOW A MEASURED CLAIM RATHER THAN AN ARGUMENT.
% `arming_bodies_offered` minus `arming_bodies_carried` is the number of bodies
% this loop discarded, split by named reason, and it is the counter whose
% absence let the 1 -> 1 assumption stand unexamined.
%
% VACUITY IS REPORTED, NOT INFERRED FROM ZEROS. `metadata_fold_vacuous` is TRUE
% when this batch held no source documents at all, so a run with nothing to do
% cannot read as a run that did everything. Every `metadata_*` zero below it is
% then a zero over a zero denominator.
for k = 1:n
    if strcmp(rows(k).class_name, 'acquisition_metadata_file')
        % A re-run. find-or-create, not create: ndi.migrate.local re-reads
        % every document on a second pass over the same dataset.
        report.metadata_ingested_already_folded = ...
            report.metadata_ingested_already_folded + 1;
        continue;
    end
    if ~strcmp(rows(k).class_name, 'daqmetadatareader_epochdata_ingested')
        continue;
    end
    report.metadata_ingested_seen = report.metadata_ingested_seen + 1;
    % The `epochid` MIXIN string specifically. Reading "whichever string this
    % body has" is the error epochMint already avoids one loop up: a document
    % may carry several, and they may name different epochs.
    es = valueForSource(epochValues{k}, epochSources{k}, 'epochid');
    if isempty(es)
        report.metadata_refused_no_epoch_string = ...
            report.metadata_refused_no_epoch_string + 1;
        continue;
    end
    key = pairKey(rows(k).session_id, es);
    if ~isKey(epochIdByKey, key)
        % Refused above (synthetic id / no session id / no session document /
        % ambiguous session), or the mint quarantined. Either way there is no
        % epoch to point at, and `acquisition_metadata_file.epoch_id` is
        % REQUIRED -- emitting it empty is the invented-empty-edge pattern,
        % which +did2/+validate/references.m:90 would let through clean.
        report.metadata_refused_no_epoch_document = ...
            report.metadata_refused_no_epoch_document + 1;
        continue;
    end
    b = setDep(bodies{k}, 'epoch_id', epochIdByKey(key));
    report.metadata_ingested_edges_stamped = ...
        report.metadata_ingested_edges_stamped + 1;
    % 1 -> N FROM HERE DOWN. The migrator's return is taken as a CELL OF BODIES
    % -- the same contract v1_to_v2/normaliseMigratorOutput applies to every
    % split migrator -- and not as one body that happens to be wrapped.
    migrator = armingMigratorFor(armingMigrators, ...
        'daqmetadatareader_epochdata_ingested');
    % the arming migrator mints in a context keyed on its source, as v1_to_v2
    % keys one on every source ([migration reliability practices] (b))
    mk = did2.convert.mintKey(b);
    if ~isempty(mk); mk = ['epochMint|' mk]; end
    did2.convert.mintId('-push', mk);
    offered = normaliseArmingOutput(migrator(lendSessionIdField(b)));
    did2.convert.mintId('-popto', mintDepth + 1);
    nOffered = numel(offered);
    report.arming_calls          = report.arming_calls + 1;
    report.arming_bodies_offered = report.arming_bodies_offered + nOffered;
    report.arming_extra_bodies_offered = ...
        report.arming_extra_bodies_offered + max(0, nOffered - 1);
    if nOffered > report.arming_max_bodies_per_call
        report.arming_max_bodies_per_call = nOffered;
    end
    if nOffered > 1
        report.arming_calls_returning_multiple = ...
            report.arming_calls_returning_multiple + 1;
    end
    [safe, why, unchecked] = armingIsSafe(offered, ...
        'acquisition_metadata_file', rows(k).doc_id, ...
        checkEdgeDeclaration, edgeIndex, edgeMemo);
    report.arming_edge_declaration_unchecked = ...
        report.arming_edge_declaration_unchecked + unchecked;
    if ~safe
        switch why
            case 'declined'
                % The migrator's OTHER guards -- no reader edge, no bytes --
                % fired and it returned the source. It is the authority on
                % whether the fold is safe; this loop only supplies the epoch.
                % The stamped edge is dropped with the body, so the passthrough
                % is byte-identical to no-op.
                report.metadata_refused_migrator_declined = ...
                    report.metadata_refused_migrator_declined + 1;
                report.arming_bodies_dropped_declined = ...
                    report.arming_bodies_dropped_declined + nOffered;
            case 'id_not_preserved'
                report.metadata_refused_unsafe_output = ...
                    report.metadata_refused_unsafe_output + 1;
                report.arming_bodies_dropped_id_not_preserved = ...
                    report.arming_bodies_dropped_id_not_preserved + nOffered;
            case 'undeclared_edge'
                report.metadata_refused_unsafe_output = ...
                    report.metadata_refused_unsafe_output + 1;
                report.arming_bodies_dropped_undeclared_edge = ...
                    report.arming_bodies_dropped_undeclared_edge + nOffered;
            otherwise
                % UNREACHABLE by construction -- armingIsSafe returns one of
                % the three above -- and it ERRORS rather than folding into a
                % neighbouring counter, because a refusal counted under the
                % wrong name is worse than a loud stop. runCorpusDiscovery
                % records this on `epoch_mint.pass_failed` and leaves every
                % document in its pass-1 form.
                error('did2:convert:epochMint:unknownRefusal', ...
                    ['armingIsSafe returned refusal "%s", which no counter ' ...
                     'names. Add the counter; do not widen an existing ' ...
                     'one.'], why);
        end
        % A REFUSED FOLD IS A WITHHELD FOLD, and this line is why CI went red
        % on the commit that introduced the refusals. The withheld tally runs
        % over `armings` (see the carry loop), and a refusal `continue`s BEFORE
        % the `armings{end+1}` append below -- so a fold refused here was
        % counted in `metadata_refused_*` and in `arming_bodies_dropped_*` and
        % then vanished from the emitted/withheld pair, which is the split a
        % reader uses to ask "did every source document get folded?".
        %
        % `metadata_ingested_seen` counts the sources; emitted + withheld is
        % what it is meant to be reconciled against. Leaving refusals out makes
        % that sum quietly short -- a source seen, not emitted, and not
        % withheld either. Same shape as the counters this file already
        % records: not a wrong number, a MISSING one, which reads as "nothing
        % happened" rather than "we refused".
        %
        % Every arming in this loop is the metadata fold (`is_metadata_fold` is
        % set unconditionally below), so no guard is needed here; if a second
        % fold kind is ever armed in this loop, this line needs the same flag
        % the append uses.
        report.metadata_ingested_folds_withheld = ...
            report.metadata_ingested_folds_withheld + 1;
        continue;
    end
    % Body 1 takes the source document's slot; bodies 2..N are NEW documents
    % and are appended to the batch after the re-fold. Neither is carried
    % unless ALL of them come back out of it -- see the carry loop.
    bodies{k} = offered{1};
    extraIds  = cell(1, nOffered - 1);
    for e = 2:nOffered
        extraBodies{end+1} = offered{e};        %#ok<AGROW>
        extraIds{e-1}      = baseIdOf(offered{e});
    end
    armEntry = struct();
    armEntry.index            = k;
    armEntry.primary_id       = baseIdOf(offered{1});
    armEntry.extra_ids        = extraIds;
    armEntry.body_count       = nOffered;
    armEntry.epoch_id         = epochIdByKey(key);
    armEntry.is_metadata_fold = true;
    % Set here too, and NOT left absent: `armings` entries are asked for this
    % field by the carry loop, and a struct set whose members disagree about
    % which fields exist makes the read an ERROR rather than a false.
    armEntry.is_response_fold = false;
    armEntry.is_syncrule_fold = false;
    armEntry.is_pyraview_fold = false;
    armings{end+1} = armEntry;                      %#ok<AGROW>
    changedIdx(end+1)       = k;                    %#ok<AGROW>
    changedPrimaryId{end+1} = armEntry.primary_id;  %#ok<AGROW>
    changedArming(end+1)    = numel(armings);       %#ok<AGROW>
end
% ===========================================================================
% THE SECOND ARMED FOLD -- `stimulus_response_scalar` (#60, 2026-08-17)
% ===========================================================================
% WHY A SEPARATE LOOP AND NOT A ROW IN THE ONE ABOVE. The table
% (`defaultArmingMigrators`) generalises; the LOOP does not. The metadata block
% hard-codes four things this fold differs on:
%
%     source class    daqmetadatareader_epochdata_ingested  vs stimulus_response_scalar
%     epoch string    the `epochid` MIXIN                   vs `stimulus_response.element_epochid`
%     primary class   acquisition_metadata_file             vs calculation + harmonic_component
%     counters        metadata_*                            vs response_*
%
% Unifying the two would be the better end state and is OWED -- but it means
% editing a corpus-green path that cannot be executed in the authoring
% environment, and this repository's own rule is that a change you cannot run
% is a guess. The duplication is therefore DELIBERATE and TEMPORARY: unify once
% this fold is corpus-proven, and until then
% testEpochMintResponseArming/testTheTwoArmedFoldsShareARefusalVocabulary keeps
% the two from drifting.
%
% WHY THIS FAMILY NEEDS NO SCHEMA INCREMENT, unlike the two daqreader arms.
% Derived in +migrators_j/stimulus_response_scalar.m's own header by ENUMERATING
% every `depends_on` write on the fold path: the leaf's edges are set BY NAME
% (jCarrySubject, jCalculation, this migrator's setDep calls) and nothing copies
% `preBody.depends_on` wholesale, so the transient `epoch_id` stamped below
% CANNOT reach either emitted body. `armingIsSafe`'s `undeclared_edge` refusal
% therefore cannot fire on a FOLDED document. It can and should fire on a
% GUARDED one -- those return `{preBody}`, which does carry the stamp -- and
% that refusal leaves the document exactly as it is today.
%
% THE GATE THIS OPENS. Branch 2 of that migrator is live on every did_v1
% document because `jEpochDocId` answers '' by construction; stamping the edge
% is what lets branch 1 take over, with no change in the migrator. Measured on
% 20211116: `stimulus_response.element_epochid` is populated on 273 of 273
% documents over 11 distinct values, and the mint already SEES that source
% (did2.validate.epochStrings reads it), so the epochs those anchors need exist.
%
% [mean+F1 is derived from mean and F1] (Decided by Jess Haley, 2026-12-01,
% did-schema did_v2_go_forward_class_audit.md; did-schema#437): the migrator
% finds a 'mean+F1' response's mean and F1 sources in
% did2.convert.tuningBatchIndex, which the batch passes before this one
% reset to their own sub-batches (did2.convert.v1_to_v2 resets it per call).
% The batch's v1 responses are indexed again here, before the migrator is
% re-run on them ('load' adds to what the index holds).
did2.convert.tuningBatchIndex('load', bodies(strcmp({rows.class_name}, ...
    'stimulus_response_scalar')));
for k = 1:n
    if isStatementRow(rows(k), 'calculation', 'harmonic_component')
        % A re-run -- find-or-create, as the metadata block above.
        report.response_scalar_already_folded = ...
            report.response_scalar_already_folded + 1;
        continue;
    end
    if ~strcmp(rows(k).class_name, 'stimulus_response_scalar'); continue; end
    report.response_scalar_seen = report.response_scalar_seen + 1;
    % `element_epochid` SPECIFICALLY, never "whichever string this body has".
    % The class carries TWO (`stimulus_response.stimulator_epochid` as well) and
    % they name different epochs -- the stimulator's and the element's. The
    % caller anchoring a RESPONSE wants the element's, which is what
    % did2.validate.epochStrings' own header records at :87.
    es = valueForSource(epochValues{k}, epochSources{k}, ...
        'stimulus_response.element_epochid');
    if isempty(es)
        report.response_refused_no_epoch_string = ...
            report.response_refused_no_epoch_string + 1;
        continue;
    end
    key = pairKey(rows(k).session_id, es);
    if ~isKey(epochIdByKey, key)
        report.response_refused_no_epoch_document = ...
            report.response_refused_no_epoch_document + 1;
        continue;
    end
    b = setDep(bodies{k}, 'epoch_id', epochIdByKey(key));
    report.response_scalar_edges_stamped = ...
        report.response_scalar_edges_stamped + 1;
    migrator = armingMigratorFor(armingMigrators, 'stimulus_response_scalar');
    % the arming migrator mints in a context keyed on its source, as v1_to_v2
    % keys one on every source ([migration reliability practices] (b))
    mk = did2.convert.mintKey(b);
    if ~isempty(mk); mk = ['epochMint|' mk]; end
    did2.convert.mintId('-push', mk);
    offered = normaliseArmingOutput(migrator(lendSessionIdField(b)));
    did2.convert.mintId('-popto', mintDepth + 1);
    nOffered = numel(offered);
    report.arming_calls          = report.arming_calls + 1;
    report.arming_bodies_offered = report.arming_bodies_offered + nOffered;
    report.arming_extra_bodies_offered = ...
        report.arming_extra_bodies_offered + max(0, nOffered - 1);
    if nOffered > report.arming_max_bodies_per_call
        report.arming_max_bodies_per_call = nOffered;
    end
    if nOffered > 1
        report.arming_calls_returning_multiple = ...
            report.arming_calls_returning_multiple + 1;
    end
    [safe, why, unchecked] = armingIsSafe(offered, ...
        {'calculation', 'harmonic_component'}, rows(k).doc_id, ...
        checkEdgeDeclaration, edgeIndex, edgeMemo);
    report.arming_edge_declaration_unchecked = ...
        report.arming_edge_declaration_unchecked + unchecked;
    if ~safe
        switch why
            case 'declined'
                % The migrator's OTHER guards fired -- no `element_id`, an
                % unparseable `response_type`, or no `responses.response_real`.
                % It is the authority; this loop only supplies the epoch.
                report.response_refused_migrator_declined = ...
                    report.response_refused_migrator_declined + 1;
                report.arming_bodies_dropped_declined = ...
                    report.arming_bodies_dropped_declined + nOffered;
            case 'id_not_preserved'
                report.response_refused_unsafe_output = ...
                    report.response_refused_unsafe_output + 1;
                report.arming_bodies_dropped_id_not_preserved = ...
                    report.arming_bodies_dropped_id_not_preserved + nOffered;
            case 'undeclared_edge'
                report.response_refused_unsafe_output = ...
                    report.response_refused_unsafe_output + 1;
                report.arming_bodies_dropped_undeclared_edge = ...
                    report.arming_bodies_dropped_undeclared_edge + nOffered;
            otherwise
                error('did2:convert:epochMint:unknownRefusal', ...
                    ['armingIsSafe returned refusal "%s", which no counter ' ...
                     'names. Add the counter; do not widen an existing ' ...
                     'one.'], why);
        end
        % SAME REASON AS THE METADATA BLOCK: a refusal `continue`s before the
        % `armings{end+1}` append, so without this line a refused fold would be
        % counted in `response_refused_*` and then vanish from the
        % emitted/withheld pair that `response_scalar_seen` is reconciled
        % against -- a source seen, not emitted, not withheld either.
        report.response_scalar_folds_withheld = ...
            report.response_scalar_folds_withheld + 1;
        continue;
    end
    bodies{k} = offered{1};
    extraIds  = cell(1, nOffered - 1);
    for e = 2:nOffered
        extraBodies{end+1} = offered{e};        %#ok<AGROW>
        extraIds{e-1}      = baseIdOf(offered{e});
    end
    armEntry = struct();
    armEntry.index            = k;
    armEntry.primary_id       = baseIdOf(offered{1});
    armEntry.extra_ids        = extraIds;
    armEntry.body_count       = nOffered;
    armEntry.epoch_id         = epochIdByKey(key);
    % BOTH FLAGS ON EVERY ENTRY. The carry loop filters on
    % `is_metadata_fold`; adding a second kind without giving the first kind's
    % entries the new field would make `armings` a struct set with
    % inconsistent fields, and asking for a missing field is an error rather
    % than a false. Set explicitly on both sides.
    armEntry.is_metadata_fold = false;
    armEntry.is_response_fold = true;
    armEntry.is_syncrule_fold = false;
    armEntry.is_pyraview_fold = false;
    armings{end+1} = armEntry;                      %#ok<AGROW>
    changedIdx(end+1)       = k;                    %#ok<AGROW>
    changedPrimaryId{end+1} = armEntry.primary_id;  %#ok<AGROW>
    changedArming(end+1)    = numel(armings);       %#ok<AGROW>
end
% ===========================================================================
% THE THIRD ARMED FOLD -- `syncrule_mapping` (#60, the clock-alignment endpoints)
% ===========================================================================
% WHY A SEPARATE LOOP, AGAIN. Same reasoning as the response block above -- the
% table generalises, the loop does not -- and this fold differs on FOUR things
% AND a fifth the other two do not have:
%
%     source class    stimulus_response_scalar   vs syncrule_mapping
%     epoch string    element_epochid (ONE)      vs TWO, one per endpoint node
%     primary class   calculation+harmonic_component vs clock_alignment
%     counters        response_*                 vs syncrule_*
%     edges stamped   ONE (epoch_id)             vs TWO (epoch_id_1, epoch_id_2)
%
% THE TWO ENDPOINTS. A did_v1 syncrule_mapping relates the clocks of TWO epochs
% (epochnode_a / epochnode_b). Branch 1 of its migrator is gated on BOTH endpoint
% epoch documents existing (syncrule_mapping.m/epochDocIds reads `epoch_id_1` and
% `epoch_id_2`), so this loop must resolve two (session, string) pairs and stamp
% two edges. Either endpoint unresolved => no fold, for the same reason the other
% folds refuse a single missing epoch: relative_reference.relative_to is REQUIRED,
% and a clock_alignment naming a reference whose referent is empty is the
% invented-empty-edge pattern the sync cluster's sign-off REMOVED (the phantom
% `epochid`, 5,316 documents, 100% empty).
%
% THE EPOCH STRINGS ARE THE ENDPOINTS' OWN, and they are NOT minted by this
% document. did2.validate.epochStrings returns the syncrule endpoints in its
% DECLINED bucket, not HITS, so the mint loop above never made an epoch from
% them; the endpoint epochs exist only because the element_epoch / ingested
% documents that share those strings minted them. If nothing else in the batch
% carried the string, `epochIdByKey` has no entry and this loop refuses -- which
% is correct: there is no epoch to anchor to.
for k = 1:n
    if strcmp(rows(k).class_name, 'clock_alignment')
        % A re-run -- find-or-create, as the two folds above. The armed branch
        % emitted a clock_alignment last time; do not re-fold it.
        report.syncrule_already_folded = report.syncrule_already_folded + 1;
        continue;
    end
    if ~strcmp(rows(k).class_name, 'syncrule_mapping'); continue; end
    report.syncrule_seen = report.syncrule_seen + 1;
    % BOTH endpoint strings, read off the (possibly reshaped) passthrough body.
    [esA, esB] = syncEndpointEpochStrings(bodies{k});
    if isempty(esA) || isempty(esB)
        report.syncrule_refused_no_epoch_string = ...
            report.syncrule_refused_no_epoch_string + 1;
        continue;
    end
    % SAME session key the mint used: rows(k).session_id (this document's
    % base.session_id), paired with each endpoint's epoch string.
    keyA = pairKey(rows(k).session_id, esA);
    keyB = pairKey(rows(k).session_id, esB);
    if ~isKey(epochIdByKey, keyA) || ~isKey(epochIdByKey, keyB)
        report.syncrule_refused_no_epoch_document = ...
            report.syncrule_refused_no_epoch_document + 1;
        continue;
    end
    % [device clocks on one epoch] (3) (Jess Haley, 2026-10-26): the
    % clock_alignment is BETWEEN the two per-system references on the epochs.
    % Each endpoint names its system (objectname); objectname / objectclass are
    % left unwritten only when they equal that system's name / class, the
    % epochprobemap only when it equals the epoch's manifest, and the extent
    % must agree with the system's reference on the epoch (or becomes it).
    % Anything else: the mapping stays, carried.
    [refA, whyA, newA] = syncEndpointReference(bodies{k}, {'epochnode_a', 'epochNodeA'}, ...
        rows(k).session_id, esA, epochIdByKey(keyA), sysIdx, extentByKey, mintedIdxById);
    [refB, whyB, newB] = syncEndpointReference(bodies{k}, {'epochnode_b', 'epochNodeB'}, ...
        rows(k).session_id, esB, epochIdByKey(keyB), sysIdx, extentByKey, mintedIdxById);
    if isempty(refA) || isempty(refB)
        report.syncrule_endpoint_unplaced = ...
            report.syncrule_endpoint_unplaced + 1;
        report.syncrule_folds_withheld = report.syncrule_folds_withheld + 1;
        if isempty(report.syncrule_endpoint_first_reason)
            report.syncrule_endpoint_first_reason = firstNonEmptyText(whyA, whyB);
        end
        continue;
    end
    % an endpoint whose system has no extent on the epoch yet gives it one
    newRefs = [newA, newB];
    for r = 1:numel(newRefs)
        nr = newRefs{r};
        [rc, rs, rd] = extentValue(nr);
        ek = extentKey(depValueOf(nr, 'epoch_holder'), referentOf(nr), rc);
        if isKey(extentByKey, ek)
            % the other endpoint just minted the same one: share it
            prior = extentByKey(ek);
            if strcmp(refA, did2.document.idOf(nr)); refA = prior{1}; end
            if strcmp(refB, did2.document.idOf(nr)); refB = prior{1}; end
            continue;
        end
        nr = rmEpochHolder(nr);
        extraBodies{end+1} = nr; %#ok<AGROW>
        extentRefIds{end+1} = did2.document.idOf(nr); %#ok<AGROW>
        extentByKey(ek) = {did2.document.idOf(nr), rs, rd};
        report.syncrule_endpoint_references_minted = ...
            report.syncrule_endpoint_references_minted + 1;
    end
    b = setDep(bodies{k}, 'epoch_id_1', epochIdByKey(keyA));
    b = setDep(b, 'epoch_id_2', epochIdByKey(keyB));
    b = setDep(b, 'time_reference_id_1', refA);
    b = setDep(b, 'time_reference_id_2', refB);
    report.syncrule_edges_stamped = report.syncrule_edges_stamped + 1;
    migrator = armingMigratorFor(armingMigrators, 'syncrule_mapping');
    % the arming migrator mints in a context keyed on its source, as v1_to_v2
    % keys one on every source ([migration reliability practices] (b))
    mk = did2.convert.mintKey(b);
    if ~isempty(mk); mk = ['epochMint|' mk]; end
    did2.convert.mintId('-push', mk);
    offered = normaliseArmingOutput(migrator(lendSessionIdField(b)));
    did2.convert.mintId('-popto', mintDepth + 1);
    nOffered = numel(offered);
    report.arming_calls          = report.arming_calls + 1;
    report.arming_bodies_offered = report.arming_bodies_offered + nOffered;
    report.arming_extra_bodies_offered = ...
        report.arming_extra_bodies_offered + max(0, nOffered - 1);
    if nOffered > report.arming_max_bodies_per_call
        report.arming_max_bodies_per_call = nOffered;
    end
    if nOffered > 1
        report.arming_calls_returning_multiple = ...
            report.arming_calls_returning_multiple + 1;
    end
    % Primary is `clock_alignment`: jClockAlignmentBodies preserves base.id from
    % the source (align.base.id <- preBody.base.id), so id-preservation holds and
    % the syncgraph_id / syncrule_id edges into it still resolve.
    [safe, why, unchecked] = armingIsSafe(offered, ...
        'clock_alignment', rows(k).doc_id, ...
        checkEdgeDeclaration, edgeIndex, edgeMemo);
    report.arming_edge_declaration_unchecked = ...
        report.arming_edge_declaration_unchecked + unchecked;
    if ~safe
        switch why
            case 'declined'
                % The migrator's OTHER guards fired -- no polynomial, a 'no_time'
                % clock, a non-finite extent, or a missing syncgraph_id /
                % syncrule_id -- and branch 1 returned {} so branch 2 handed back
                % the passthrough (class syncrule_mapping, not clock_alignment).
                % It is the authority; this loop only supplies the epochs. The
                % stamped edges are dropped with the body, so the passthrough is
                % byte-identical to no-op.
                report.syncrule_refused_migrator_declined = ...
                    report.syncrule_refused_migrator_declined + 1;
                report.arming_bodies_dropped_declined = ...
                    report.arming_bodies_dropped_declined + nOffered;
            case 'id_not_preserved'
                report.syncrule_refused_unsafe_output = ...
                    report.syncrule_refused_unsafe_output + 1;
                report.arming_bodies_dropped_id_not_preserved = ...
                    report.arming_bodies_dropped_id_not_preserved + nOffered;
            case 'undeclared_edge'
                report.syncrule_refused_unsafe_output = ...
                    report.syncrule_refused_unsafe_output + 1;
                report.arming_bodies_dropped_undeclared_edge = ...
                    report.arming_bodies_dropped_undeclared_edge + nOffered;
            otherwise
                error('did2:convert:epochMint:unknownRefusal', ...
                    ['armingIsSafe returned refusal "%s", which no counter ' ...
                     'names. Add the counter; do not widen an existing ' ...
                     'one.'], why);
        end
        % SAME REASON AS THE OTHER TWO BLOCKS: a refusal `continue`s before the
        % `armings{end+1}` append, so without this line a refused fold would be
        % counted in `syncrule_refused_*` and then vanish from the
        % emitted/withheld pair that `syncrule_seen` is reconciled against.
        report.syncrule_folds_withheld = report.syncrule_folds_withheld + 1;
        continue;
    end
    bodies{k} = offered{1};
    extraIds  = cell(1, nOffered - 1);
    for e = 2:nOffered
        extraBodies{end+1} = offered{e};        %#ok<AGROW>
        extraIds{e-1}      = baseIdOf(offered{e});
    end
    armEntry = struct();
    armEntry.index            = k;
    armEntry.primary_id       = baseIdOf(offered{1});
    armEntry.extra_ids        = extraIds;
    armEntry.body_count       = nOffered;
    % ENDPOINT A represents "an armed epoch is in the batch" for the carry loop's
    % epoch-lost guard. One epoch_id per arming entry, and endpoint A is chosen
    % arbitrarily: if endpoint B's epoch quarantined the run already fails the
    % 0-quarantine gate, exactly as the existing single-epoch tolerance assumes.
    armEntry.epoch_id         = epochIdByKey(keyA);
    armEntry.is_metadata_fold = false;
    armEntry.is_response_fold = false;
    armEntry.is_syncrule_fold = true;
    armEntry.is_pyraview_fold = false;
    armings{end+1} = armEntry;                      %#ok<AGROW>
    changedIdx(end+1)       = k;                    %#ok<AGROW>
    changedPrimaryId{end+1} = armEntry.primary_id;  %#ok<AGROW>
    changedArming(end+1)    = numel(armings);       %#ok<AGROW>
end

% ---- the fourth armed fold: pyraview (did-schema #88) -----------------------
% On #88 a pyraview's epoch-scoped time is a relative_time_reference onto the
% EPOCH ENTITY this pass mints, so +migrators_j/pyraview passes a pyraview with
% an epoch string through pass 1. Here the `epoch_id` edge is stamped and the
% migrator re-run, exactly as for syncrule_mapping; the primary body is the
% voltage observation, id preserved.
%
% WHAT THE RE-RUN IS HANDED, SINCE pyraview READS RAW v1 (did2.convert.
% rawV1Classes, 2026-10-27). A pyraview naming an epoch DEFERS in pass 1 (below,
% resolveDeferredPyraviews), so a `pyraview` row in the batch is only ever a
% document pass 1 CARRIED, and a carry is the untouched v1 source (stamped
% did_v1): the raw shape the migrator reads. It was universalRenames' output
% before the switch, which the migrator also read (by normalised name). The
% migrator accounts for it again, with the `epoch_id` stamped here allowed, and
% a document carried for a field outside its template carries again (declined).
for k = 1:n
    if isStatementRow(rows(k), 'observation', 'voltage') ...
            && isstruct(bodies{k}) && isfield(bodies{k}, 'pyraview')
        continue;
    end
    if ~strcmp(rows(k).class_name, 'pyraview'); continue; end
    report.pyraview_seen = report.pyraview_seen + 1;
    es = valueForSource(epochValues{k}, epochSources{k}, 'epochid');
    if isempty(es)
        report.pyraview_refused_no_epoch_string = ...
            report.pyraview_refused_no_epoch_string + 1;
        continue;
    end
    key = pairKey(rows(k).session_id, es);
    if ~isKey(epochIdByKey, key)
        report.pyraview_refused_no_epoch_document = ...
            report.pyraview_refused_no_epoch_document + 1;
        continue;
    end
    b = setDep(bodies{k}, 'epoch_id', epochIdByKey(key));
    migrator = armingMigratorFor(armingMigrators, 'pyraview');
    % the arming migrator mints in a context keyed on its source, as v1_to_v2
    % keys one on every source ([migration reliability practices] (b))
    mk = did2.convert.mintKey(b);
    if ~isempty(mk); mk = ['epochMint|' mk]; end
    did2.convert.mintId('-push', mk);
    offered = normaliseArmingOutput(migrator(lendSessionIdField(b)));
    did2.convert.mintId('-popto', mintDepth + 1);
    nOffered = numel(offered);
    report.arming_calls          = report.arming_calls + 1;
    report.arming_bodies_offered = report.arming_bodies_offered + nOffered;
    report.arming_extra_bodies_offered = ...
        report.arming_extra_bodies_offered + max(0, nOffered - 1);
    if nOffered > report.arming_max_bodies_per_call
        report.arming_max_bodies_per_call = nOffered;
    end
    if nOffered > 1
        report.arming_calls_returning_multiple = ...
            report.arming_calls_returning_multiple + 1;
    end
    [safe, why, unchecked] = armingIsSafe(offered, ...
        {'observation', 'voltage'}, rows(k).doc_id, ...
        checkEdgeDeclaration, edgeIndex, edgeMemo);
    report.arming_edge_declaration_unchecked = ...
        report.arming_edge_declaration_unchecked + unchecked;
    if ~safe
        switch why
            case 'declined'
                report.pyraview_refused_migrator_declined = ...
                    report.pyraview_refused_migrator_declined + 1;
                report.arming_bodies_dropped_declined = ...
                    report.arming_bodies_dropped_declined + nOffered;
            case 'id_not_preserved'
                report.pyraview_refused_unsafe_output = ...
                    report.pyraview_refused_unsafe_output + 1;
                report.arming_bodies_dropped_id_not_preserved = ...
                    report.arming_bodies_dropped_id_not_preserved + nOffered;
            case 'undeclared_edge'
                report.pyraview_refused_unsafe_output = ...
                    report.pyraview_refused_unsafe_output + 1;
                report.arming_bodies_dropped_undeclared_edge = ...
                    report.arming_bodies_dropped_undeclared_edge + nOffered;
            otherwise
                error('did2:convert:epochMint:unknownRefusal', ...
                    ['armingIsSafe returned refusal "%s", which no counter ' ...
                     'names. Add the counter; do not widen an existing ' ...
                     'one.'], why);
        end
        report.pyraview_folds_withheld = report.pyraview_folds_withheld + 1;
        continue;
    end
    bodies{k} = offered{1};
    extraIds  = cell(1, nOffered - 1);
    for e = 2:nOffered
        extraBodies{end+1} = offered{e};        %#ok<AGROW>
        extraIds{e-1}      = baseIdOf(offered{e});
    end
    armEntry = struct();
    armEntry.index            = k;
    armEntry.primary_id       = baseIdOf(offered{1});
    armEntry.extra_ids        = extraIds;
    armEntry.body_count       = nOffered;
    armEntry.epoch_id         = epochIdByKey(key);
    armEntry.is_metadata_fold = false;
    armEntry.is_response_fold = false;
    armEntry.is_syncrule_fold = false;
    armEntry.is_pyraview_fold = true;
    armings{end+1} = armEntry;                      %#ok<AGROW>
    changedIdx(end+1)       = k;                    %#ok<AGROW>
    changedPrimaryId{end+1} = armEntry.primary_id;  %#ok<AGROW>
    changedArming(end+1)    = numel(armings);       %#ok<AGROW>
end

report.arming_vacuous = (report.arming_calls == 0);
report.metadata_refused_total = report.metadata_refused_no_epoch_string ...
    + report.metadata_refused_no_epoch_document ...
    + report.metadata_refused_migrator_declined ...
    + report.metadata_refused_unsafe_output;
report.metadata_fold_vacuous = (report.metadata_ingested_seen == 0);
report.response_refused_total = report.response_refused_no_epoch_string ...
    + report.response_refused_no_epoch_document ...
    + report.response_refused_migrator_declined ...
    + report.response_refused_unsafe_output;
report.response_fold_vacuous = (report.response_scalar_seen == 0);
report.syncrule_refused_total = report.syncrule_refused_no_epoch_string ...
    + report.syncrule_refused_no_epoch_document ...
    + report.syncrule_endpoint_unplaced ...
    + report.syncrule_refused_migrator_declined ...
    + report.syncrule_refused_unsafe_output;
report.syncrule_fold_vacuous = (report.syncrule_seen == 0);

report.epochs_minted = numel(minted);
report.epoch_index = indexRows;
if isempty(minted) && isempty(changedIdx)
    % Nothing to re-fold. Every body an armed migrator offered was refused
    % before this point, so all of them are dropped and the arithmetic must say
    % so rather than reading 0 dropped over an unstated denominator.
    report.arming_bodies_dropped = report.arming_bodies_offered;
    report.epoch_index_report = edgeIndex.report;
    [result, report] = resolveDeferredPyraviews(result, report, epochIdByKey, options);
    [result, report] = resolveDeferredSpikewaves(result, report, epochIdByKey, options);
    [result, report] = resolveDeferredMethods(result, report, epochIdByKey, options);
    [result, report] = resolveBathAnchors(result, report, options);
    result.epoch_mint = report;
    return;
end

% --- validate, through the same door every other pass uses ----------
% The bodies are tagged schema_version == TargetVersion, so v1_to_v2
% short-circuits them (isAlreadyTarget) to validate. A body
% that cannot validate lands in `quarantine` and is NOT emitted -- loudly, on a
% 0-quarantine gate, which is the correct volume for a builder that produced an
% invalid document.
% `extraBodies` -- bodies 2..N of every armed call -- go through the SAME door.
% They are new documents, so they are appended rather than replacing anything,
% but they must be validated exactly like a mint: an unvalidated extra is a
% document nobody checked, referenced by a document that did validate.
rebuildIn = [bodies(changedIdx), extraBodies, minted, epochLinks];
out = did2.convert.v1_to_v2(rebuildIn, ...
    'Validate',      options.Validate, ...
    'SchemaCache',   options.SchemaCache, ...
    'TargetVersion', options.TargetVersion);

report.mint_quarantined = numel(out.quarantine);
if ~isempty(out.quarantine)
    if isfield(result, 'quarantine') && ~isempty(result.quarantine)
        result.quarantine = [result.quarantine, out.quarantine];
    else
        result.quarantine = out.quarantine;
    end
end

% POSITION IS NO LONGER USABLE AND THE OLD COMMENT SAYING IT WAS IS GONE. It
% read "this batch is 1 -> 1 throughout", which was true only while the single
% armed migrator returned one body; an armed call returning N puts N entries
% into `rebuildIn` for one entry of `changedIdx`. Matching is on base.id, which
% was already the fallback and is now the only rule.
producedById = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(out.migrated)
    try
        producedById(did2.document.idOf(out.migrated{k})) = k;
    catch
        % a produced body with no readable id cannot be matched; it is still
        % counted in out.migrated and appended below if it is a mint.
    end
end

% --- decide each armed call, ALL OR NOTHING -------------------------------
% An armed migrator's bodies reference each other -- the leaf's
% `time_reference_1` names the anchor it minted alongside it -- so carrying the
% primary while an extra quarantined would emit a document pointing at one that
% is not in the batch. That is an ORPHAN, and the corpus digest prints no orphan
% counter (open item #95), so nothing downstream would say so. They live or die
% together, and the refusal is COUNTED in whole bodies so `offered - carried`
% closes.
armingCarried = false(1, numel(armings));
for a = 1:numel(armings)
    ar = armings{a};
    alive = ~isempty(ar.primary_id) && isKey(producedById, ar.primary_id);
    for e = 1:numel(ar.extra_ids)
        alive = alive && ~isempty(ar.extra_ids{e}) ...
            && isKey(producedById, ar.extra_ids{e});
    end
    if ~alive
        report.arming_bodies_dropped_not_rebuilt = ...
            report.arming_bodies_dropped_not_rebuilt + ar.body_count;
        continue;
    end
    % The epoch this call was armed FOR must itself be in the batch. A minted
    % epoch that failed validation is not a document anything may point at, and
    % `acquisition_metadata_file.epoch_id` is REQUIRED, so carrying the fold
    % anyway would emit a required edge naming a document nobody can resolve.
    if ~isempty(ar.epoch_id) && ~isKey(producedById, ar.epoch_id) ...
            && ~isKey(foundExistingIds, ar.epoch_id)
        report.arming_bodies_dropped_epoch_lost = ...
            report.arming_bodies_dropped_epoch_lost + ar.body_count;
        continue;
    end
    armingCarried(a) = true;
end

for j = 1:numel(changedIdx)
    armIdx = changedArming(j);
    if armIdx > 0 && ~armingCarried(armIdx)
        continue;   % refused: docs{k} keeps the ORIGINAL passthrough document
    end
    id = changedPrimaryId{j};
    if isempty(id) || ~isKey(producedById, id); continue; end
    docs{changedIdx(j)} = out.migrated{producedById(id)};
    if armIdx > 0
        report.arming_bodies_carried = report.arming_bodies_carried + 1;
    elseif ~isempty(rows(changedIdx(j)).class_name) ...
            && strcmp(rows(changedIdx(j)).class_name, 'method')
        % MEASURED, NOT REPAIRED, and deliberately so. `method.epoch_id`
        % is OPTIONAL, so an epoch that quarantined leaves this body carrying an
        % edge to a document not in the batch -- an orphan. That path predates
        % this rebuild and changing it would change a current result, so it is
        % counted here and left for the team. It is reachable only when a mint
        % quarantined, which is already a 0-quarantine gate failure.
        eid = depValueOf(bodies{changedIdx(j)}, 'epoch_id');
        if ~isempty(eid) && ~isKey(producedById, eid) ...
                && ~isKey(foundExistingIds, eid)
            report.method_parameters_epoch_not_in_batch = ...
                report.method_parameters_epoch_not_in_batch + 1;
        end
    end
end

% --- append bodies 2..N of every carried call -----------------------------
% THE HALF THAT DID NOT EXIST BEFORE. Without this loop an armed migrator's
% minted references are built, validated, and then dropped on the floor.
for a = 1:numel(armings)
    if ~armingCarried(a); continue; end
    ar = armings{a};
    for e = 1:numel(ar.extra_ids)
        docs{end+1} = out.migrated{producedById(ar.extra_ids{e})}; %#ok<AGROW>
        report.arming_extra_bodies_carried = ...
            report.arming_extra_bodies_carried + 1;
        report.arming_bodies_carried = report.arming_bodies_carried + 1;
    end
end
report.arming_bodies_dropped = ...
    report.arming_bodies_offered - report.arming_bodies_carried;

% THE FOLD'S OWN DENOMINATOR, split by what actually landed. A fold that
% quarantined leaves `docs{k}` holding the ORIGINAL passthrough document, so
% nothing is lost -- but nothing was gained either, and the two must not print
% the same. `withheld` is the count of documents that stayed did_v1 despite
% having an epoch to point at, and it is exactly the number a 0-quarantine gate
% failure should be read against. Read off the CARRY DECISION rather than off
% `producedById` alone: a fold whose primary validated but whose sibling did not
% is withheld, and asking only whether the primary came back would call it
% emitted.
for a = 1:numel(armings)
    if armings{a}.is_metadata_fold
        if armingCarried(a)
            report.metadata_ingested_folds_emitted = ...
                report.metadata_ingested_folds_emitted + 1;
        else
            report.metadata_ingested_folds_withheld = ...
                report.metadata_ingested_folds_withheld + 1;
        end
    elseif armings{a}.is_response_fold
        % THE SAME READ FOR THE SECOND FOLD, and for the same stated reason:
        % after the rebuild `docs{k}` holds either the folded document or the
        % original passthrough, so the CLASS cannot tell an emitted fold from a
        % withheld one. The carry decision can.
        if armingCarried(a)
            report.response_scalar_folds_emitted = ...
                report.response_scalar_folds_emitted + 1;
        else
            report.response_scalar_folds_withheld = ...
                report.response_scalar_folds_withheld + 1;
        end
    elseif armings{a}.is_syncrule_fold
        % THE SAME READ FOR THE THIRD FOLD. A carried call means the
        % clock_alignment (and its two relative_reference endpoints) reached the
        % batch; a withheld one means the syncrule_mapping passthrough stayed.
        if armingCarried(a)
            report.syncrule_folds_emitted = ...
                report.syncrule_folds_emitted + 1;
        else
            report.syncrule_folds_withheld = ...
                report.syncrule_folds_withheld + 1;
        end
    elseif armings{a}.is_pyraview_fold
        % THE FOURTH FOLD (pyraview, #88 part 5). It had no reader here, so
        % `pyraview_folds_emitted` stayed 0 whatever happened -- the
        % missing-number failure the note below exists to prevent.
        if armingCarried(a)
            report.pyraview_folds_emitted = ...
                report.pyraview_folds_emitted + 1;
        else
            report.pyraview_folds_withheld = ...
                report.pyraview_folds_withheld + 1;
        end
    end
    % NO `else` BRANCH, DELIBERATELY: a FIFTH fold kind added without a reader
    % here would be silently uncounted, so the invariant is asserted in
    % testEpochMintResponseArming rather than guessed at with a catch-all that
    % would attribute it to whichever counter came last.
end
mintedIds = cellfun(@(b) did2.document.idOf(b), minted, 'UniformOutput', false);
emitted = 0;
for j = 1:numel(mintedIds)
    if isKey(producedById, mintedIds{j})
        docs{end+1} = out.migrated{producedById(mintedIds{j})}; %#ok<AGROW>
        emitted = emitted + 1;
    end
end
report.epochs_minted = emitted;

% --- append the epoch-extent references (#60 option A) ---------------------
% Same shape as the mint append directly above, and for the same reason: a
% document that survived the re-fold must be EMITTED, not merely validated.
% A reference that did NOT survive is counted rather than passed over --
% `time_reference_#` is optional (min_count 0), so a dangling edge does not fail
% validation and would otherwise be silent. The corpus gate is 0-quarantine, so
% any loss here already fails the run loudly; this counter says WHICH loss.
for j = 1:numel(extentRefIds)
    if isKey(producedById, extentRefIds{j})
        docs{end+1} = out.migrated{producedById(extentRefIds{j})}; %#ok<AGROW>
    else
        report.epoch_extent_references_lost = ...
            report.epoch_extent_references_lost + 1;
    end
end
% --- append each minted epoch's session link (epochSessionLink) ----------
% Emitted as the mints are; one that did not survive is counted, since an
% epoch without it is a member of no session where membership is stated.
for j = 1:numel(epochLinks)
    lid = did2.document.idOf(epochLinks{j});
    if isKey(producedById, lid)
        docs{end+1} = out.migrated{producedById(lid)}; %#ok<AGROW>
        report.epoch_session_links_emitted = report.epoch_session_links_emitted + 1;
    else
        report.epoch_session_links_lost = report.epoch_session_links_lost + 1;
    end
end
% Keep the index honest: an epoch that did not survive validation is not an
% epoch anything may point at. Entries that were FOUND (already in the batch)
% were never rebuilt, so they are kept unconditionally; only the minted ones are
% filtered on whether they came back out of the re-fold.
if emitted < numel(mintedIds)
    mintedSet = containers.Map(mintedIds, num2cell(1:numel(mintedIds)));
    keep = true(1, numel(indexRows));
    for j = 1:numel(indexRows)
        eid = indexRows(j).epoch_document_id;
        if isKey(mintedSet, eid) && ~isKey(producedById, eid)
            keep(j) = false;
        end
    end
    report.epoch_index = indexRows(keep);
end

result.migrated = docs;
if did2.convert.timeModel(options.SchemaCache)
    [result.migrated, report.epoch_lift_times_owned] = ownLiftedTimes(result.migrated);
end
result.migrated = did2.convert.keepTimesOnce(result.migrated);   % the time model's shared times (did-schema #306)
result.summary = recountSummary(result);
% The schema authority's own counters, carried out with the report so
% `arming_edge_declaration_unchecked` can be read against WHY it could not look:
% `schema_lookups_unavailable` (no cache at all) and `schema_lookups_failed`
% (the chain lookup threw) are different problems with different owners.
report.epoch_index_report = edgeIndex.report;
[result, report] = resolveDeferredPyraviews(result, report, epochIdByKey, options);
[result, report] = resolveDeferredSpikewaves(result, report, epochIdByKey, options);
[result, report] = resolveDeferredMethods(result, report, epochIdByKey, options);
[result, report] = resolveBathAnchors(result, report, options);
result.epoch_mint = report;
end

function [result, report] = resolveDeferredPyraviews(result, report, epochIdByKey, options)
%RESOLVEDEFERREDPYRAVIEWS The pyraviews pass 1 DEFERRED, folded now.
%   did-schema #88: a pyraview's v1 tombstone does not declare the
%   `epochclocktimes` block every v1 pyraview carries, so a pyraview cannot
%   pass through pass 1 and wait for the arming loop above. Instead
%   +migrators_j/pyraview DEFERS (error did2:convert:needsEpochContext, the
%   stimulus_bath pattern), the document lands in the quarantine with its
%   original body, and this stage -- once the epochs exist -- stamps `epoch_id`
%   onto the v1 body and runs it through v1_to_v2 again. A resolved deferral
%   leaves the quarantine; an unresolvable one stays there, counted.
%
%   The quarantined `original_body` is the v1 document as pass 1 received it
%   (v1_to_v2 encodes its input before any rename), so this re-run hands the
%   pyraview migrator the RAW v1 document plus the `epoch_id` edge, which is
%   what it reads since pyraview reads raw v1 (did2.convert.rawV1Classes,
%   2026-10-27); v1_to_v2 routes it raw. Before the switch the same document
%   went through universalRenames first.
if ~isfield(result, 'quarantine') || isempty(result.quarantine)
    return;
end
q = result.quarantine;
keep = true(1, numel(q));
stamped = {};
deferredIds = {};        % the v1 id of each pyraview stamped (in order)
deferredEpochIds = {};   % and the epoch its epoch_id edge names
nDeferredFolded = 0;
% The sessions the batch holds: a #88 session entity's base.id IS its session id.
sessionIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(result.migrated)
    try
        b = result.migrated{k}.toStruct();
        if strcmp(classNameOf(b), 'session')
            sessionIds(char(did2.document.idOf(b))) = true;
        end
    catch
    end
end
for k = 1:numel(q)
    if ~isfield(q(k), 'class_name') || ~strcmp(q(k).class_name, 'pyraview') ...
            || ~isfield(q(k), 'identifier') ...
            || ~strcmp(q(k).identifier, 'did2:convert:needsEpochContext')
        continue;
    end
    report.pyraview_deferred_seen = report.pyraview_deferred_seen + 1;
    try
        v1 = jsondecode(q(k).original_body);
    catch
        report.pyraview_deferred_unresolved = report.pyraview_deferred_unresolved + 1;
        continue;
    end
    es = '';
    if isfield(v1, 'epochid') && isstruct(v1.epochid) && isfield(v1.epochid, 'epochid')
        es = char(v1.epochid.epochid);
    end
    sid = '';
    if isfield(v1, 'base') && isstruct(v1.base) && isfield(v1.base, 'session_id')
        sid = char(v1.base.session_id);
    end
    key = pairKey(sid, es);
    if ~isempty(es) && ~isKey(epochIdByKey, key) && ~isempty(sid) ...
            && isKey(sessionIds, sid)
        % The deferred document may be the ONLY one naming this epoch (PRED:
        % its one pyraview), and it sat in the quarantine while the mint read
        % the batch. Mint the epoch here, by the same rule as above: one per
        % (session, epoch string), and only for a session the batch holds.
        ds = '';
        if isfield(v1.base, 'datestamp'); ds = char(v1.base.datestamp); end
        e = mintEpoch(es, sid, sid, ds);
        epochIdByKey(key) = did2.document.idOf(e);
        stamped{end+1} = e; %#ok<AGROW>
        stamped = [stamped, epochSessionLink(e, sid, sid, ds)]; %#ok<AGROW>
        report.pyraview_deferred_epochs_minted = ...
            report.pyraview_deferred_epochs_minted + 1;
    end
    if isempty(es) || ~isKey(epochIdByKey, key)
        report.pyraview_deferred_unresolved = report.pyraview_deferred_unresolved + 1;
        continue;
    end
    stamped{end+1} = setDep(v1, 'epoch_id', epochIdByKey(key)); %#ok<AGROW>
    vid = '';
    if isfield(v1.base, 'id'); vid = char(did2.document.idOf(v1)); end
    deferredIds{end+1} = vid; %#ok<AGROW>
    deferredEpochIds{end+1} = epochIdByKey(key); %#ok<AGROW>
    nDeferredFolded = nDeferredFolded + 1;
    keep(k) = false;
end
if isempty(stamped)
    return;
end
out = did2.convert.v1_to_v2(stamped, 'Validate', options.Validate, ...
    'SchemaCache', options.SchemaCache, 'TargetVersion', options.TargetVersion);
report.pyraview_deferred_resolved = nDeferredFolded - numel(out.quarantine);
result = recordBatchPassOutputs(result, out, deferredIds, deferredEpochIds, ...
    'did2.convert.epochMint (resolveDeferredPyraviews)');
% The epochs minted here ARE this pass's mints, so they count in epochs_minted
% (the census digest checks that figure against the epochs in the batch).
for j = 1:numel(out.migrated)
    try
        if strcmp(classNameOf(out.migrated{j}.toStruct()), 'epoch')
            report.epochs_minted = report.epochs_minted + 1;
        end
    catch
    end
end
if did2.convert.timeModel(options.SchemaCache)
    [out.migrated, report.pyraview_times_owned] = ownPyraviewTimes(result.migrated, out.migrated);
end
result.migrated = [result.migrated, out.migrated];
result.migrated = did2.convert.keepTimesOnce(result.migrated);   % the time model's shared times (did-schema #306)
result.quarantine = [q(keep), out.quarantine];
result.summary = recountSummary(result);
end

function result = recordBatchPassOutputs(result, out, sourceIds, contextIds, passName)
%RECORDBATCHPASSOUTPUTS What each source a batch pass re-migrated became.
%   [whole-batch round trip] (Jess Haley, 2026-10-27): the round trip takes
%   each source's FINAL documents back to v1, found by the ids it became
%   (RESULT.source_outputs, written by pass 1). Pass 1 records nothing for a
%   source it DEFERRED, so a deferred pyraview, which this pass re-runs
%   through v1_to_v2, became documents no record named: the round trip saw
%   only the one that holds its v1 id (the observation) and reported "no level
%   body was emitted" (PRED, DID-matlab Test code run 43169466173). This
%   appends, per re-migrated source, the ids its re-run made (OUT.
%   source_outputs, matched by v1 id) to RESULT.batch_pass_outputs, a struct
%   array {id, pass, output_ids, context_ids}. CONTEXT_IDS are documents the
%   source's inverse reads that the source did not become -- the epoch entity
%   its epoch_id edge names, whose local_identifier is the v1 epochid
%   (did2.convert.roundtrip.pyraview) -- and none for a source the re-run
%   carried whole as v1 (it is its own document).
if ~isfield(result, 'batch_pass_outputs') || isempty(result.batch_pass_outputs)
    result.batch_pass_outputs = struct('id', {}, 'pass', {}, 'output_ids', {}, ...
        'context_ids', {});
end
if ~isfield(out, 'source_outputs') || isempty(out.source_outputs)
    return;
end
rows = out.source_outputs;
for j = 1:numel(sourceIds)
    if isempty(sourceIds{j})
        continue;   % a source stating no v1 id: the round trip cannot find it by id
    end
    hit = find(strcmp({rows.id}, sourceIds{j}) & [rows.done], 1);
    if isempty(hit)
        continue;   % the re-run quarantined it: still quarantined, nothing to name
    end
    outIds = rows(hit).output_ids;
    if ischar(outIds); outIds = {outIds}; end
    ctxIds = {contextIds{j}};
    if rows(hit).carried
        ctxIds = {};
    end
    result.batch_pass_outputs(end+1) = struct('id', sourceIds{j}, 'pass', passName, ...
        'output_ids', {reshape(outIds, 1, [])}, 'context_ids', {ctxIds});
end
end

function [result, report] = resolveDeferredSpikewaves(result, report, epochIdByKey, options)
%RESOLVEDEFERREDSPIKEWAVES The spikewaves pass 1 DEFERRED, migrated now.
%   [spike waveforms built now] (Jess Haley, 2026-11-10, did-schema
%   did_v2_go_forward_class_audit.md), D3: "add a `spikewaves` arming/deferral
%   step to `epochMint.m`". +migrators_j/spikewaves defers a document whose
%   epoch has no entity yet (did2:convert:needsEpochContext, the pyraview
%   pattern above); here, once the epochs exist, the `epoch_id` edge is
%   stamped onto the quarantined v1 body and it runs through v1_to_v2 again,
%   with the run's v1 file reader (OPTIONS.V1FileReader), since the migrator
%   reads its two files. An epoch no document of the batch names is minted, as
%   for a pyraview, for a session the batch holds.
%
%   [dependents of a carried document carry] (carry-064): pass 1's
%   carryDependents cannot see a deferred document, so it is checked here: a
%   spikewaves whose element or extraction settings document is in the batch
%   CARRIED as v1 is carried whole as v1 too (counted carried_dependent),
%   never converted with an edge to a v1 document.
if ~isfield(result, 'quarantine') || isempty(result.quarantine)
    return;
end
q = result.quarantine;
keep = true(1, numel(q));
stamped = {};
carriedV1 = {};
% the ids the batch holds as CARRIED v1 documents (not the handed-on classes
% v1_to_v2 carryDependents does not follow)
handedOn = {'stimulus_presentation', 'daqmetadatareader_epochdata_ingested', ...
    'control_stimulus_ids', 'openminds_stimulus'};
carriedIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
sessionIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(result.migrated)
    try
        b = result.migrated{k}.toStruct();
        cn = classNameOf(b);
        if strcmp(cn, 'session')
            sessionIds(char(did2.document.idOf(b))) = true;
        end
        if isfield(b.document_class, 'schema_version') ...
                && strcmp(char(b.document_class.schema_version), 'did_v1') ...
                && ~any(strcmp(cn, handedOn))
            carriedIds(char(did2.document.idOf(b))) = true;
        end
    catch
    end
end
for k = 1:numel(q)
    if ~isfield(q(k), 'class_name') || ~strcmp(q(k).class_name, 'spikewaves') ...
            || ~isfield(q(k), 'identifier') ...
            || ~strcmp(q(k).identifier, 'did2:convert:needsEpochContext')
        continue;
    end
    report.spikewaves_deferred_seen = report.spikewaves_deferred_seen + 1;
    try
        v1 = jsondecode(q(k).original_body);
    catch
        report.spikewaves_deferred_unresolved = report.spikewaves_deferred_unresolved + 1;
        continue;
    end
    deps = {};
    if isfield(v1, 'depends_on') && ~isempty(v1.depends_on)
        d = v1.depends_on;
        if iscell(d); d = [d{:}]; end
        for j = 1:numel(d)
            if isfield(d, 'value') && ~isempty(d(j).value); deps{end+1} = char(d(j).value); end %#ok<AGROW>
        end
    end
    if any(cellfun(@(x) isKey(carriedIds, x), deps))
        c = v1;
        c.document_class.schema_version = 'did_v1';
        carriedV1{end+1} = did2.document(c); %#ok<AGROW>
        report.spikewaves_deferred_carried_dependent = ...
            report.spikewaves_deferred_carried_dependent + 1;
        keep(k) = false;
        continue;
    end
    es = '';
    if isfield(v1, 'epochid') && isstruct(v1.epochid) && isfield(v1.epochid, 'epochid')
        es = char(v1.epochid.epochid);
    end
    sid = '';
    if isfield(v1, 'base') && isstruct(v1.base) && isfield(v1.base, 'session_id')
        sid = char(v1.base.session_id);
    end
    key = pairKey(sid, es);
    if ~isempty(es) && ~isKey(epochIdByKey, key) && ~isempty(sid) ...
            && isKey(sessionIds, sid)
        ds = '';
        if isfield(v1.base, 'datestamp'); ds = char(v1.base.datestamp); end
        e = mintEpoch(es, sid, sid, ds);
        epochIdByKey(key) = did2.document.idOf(e);
        stamped{end+1} = e; %#ok<AGROW>
        stamped = [stamped, epochSessionLink(e, sid, sid, ds)]; %#ok<AGROW>
        report.spikewaves_deferred_epochs_minted = ...
            report.spikewaves_deferred_epochs_minted + 1;
    end
    if isempty(es) || ~isKey(epochIdByKey, key)
        report.spikewaves_deferred_unresolved = report.spikewaves_deferred_unresolved + 1;
        continue;
    end
    stamped{end+1} = setDep(v1, 'epoch_id', epochIdByKey(key)); %#ok<AGROW>
    keep(k) = false;
end
if isempty(stamped) && isempty(carriedV1)
    return;
end
out = struct('migrated', {{}}, 'quarantine', struct([]));
nStampedSw = 0;
for j = 1:numel(stamped)
    if strcmp(classNameOf(stamped{j}), 'spikewaves'); nStampedSw = nStampedSw + 1; end
end
if ~isempty(stamped)
    out = did2.convert.v1_to_v2(stamped, 'Validate', options.Validate, ...
        'SchemaCache', options.SchemaCache, 'TargetVersion', options.TargetVersion, ...
        'V1FileReader', options.V1FileReader);
end
report.spikewaves_deferred_quarantined = numel(out.quarantine);
report.spikewaves_deferred_resolved = nStampedSw - numel(out.quarantine);
for j = 1:numel(out.migrated)
    try
        if strcmp(classNameOf(out.migrated{j}.toStruct()), 'epoch')
            report.epochs_minted = report.epochs_minted + 1;
        end
    catch
    end
end
result.migrated = [result.migrated, out.migrated, carriedV1];
result.migrated = did2.convert.keepTimesOnce(result.migrated);   % the time model's shared times (did-schema #306)
if isempty(out.quarantine)
    result.quarantine = q(keep);
else
    result.quarantine = [q(keep), out.quarantine];
end
result.summary = recountSummary(result);
end

function [result, report] = resolveDeferredMethods(result, report, epochIdByKey, options)
%RESOLVEDEFERREDMETHODS The settings documents pass 1 DEFERRED for their epoch.
%   [parked epochid is a link, not a term] (Decided by Jess Haley,
%   2026-12-01, did-schema did_v2_go_forward_class_audit.md): "the epoch
%   string that pass 1 parks for `spike_extraction_parameters_modification`
%   and `vmspikefilteringparameters` (`epochid.epochid`, kept because the
%   epoch document does not exist yet) is not a vocabulary term: the epoch
%   pass turns it into the epoch link, and one it cannot resolve is carried."
%   Their migrators (private/jMethodParameters) defer a document whose epoch
%   has no entity yet (did2:convert:needsEpochContext, the spikewaves pattern
%   above) instead of writing the string as a parameter; here the `epoch_id`
%   edge is stamped onto the quarantined v1 body and it runs through v1_to_v2
%   again. An epoch no document of the batch names is minted, as for a
%   spikewaves, for a session the batch holds. One whose epoch cannot be
%   resolved (no epoch string, or no session the batch holds to mint it for)
%   is carried whole as v1, citing carry-185, and counted
%   methods_deferred_carried_unresolved.
CLASSES = {'spike_extraction_parameters_modification', 'vmspikefilteringparameters'};
if ~isfield(result, 'quarantine') || isempty(result.quarantine)
    return;
end
q = result.quarantine;
keep = true(1, numel(q));
stamped = {};
carried = {};
carriedNotes = {};
deferredIds = {};
deferredEpochIds = {};
sessionIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(result.migrated)
    try
        b = result.migrated{k}.toStruct();
        if strcmp(classNameOf(b), 'session')
            sessionIds(char(did2.document.idOf(b))) = true;
        end
    catch
    end
end
for k = 1:numel(q)
    if ~isfield(q(k), 'class_name') || ~any(strcmp(q(k).class_name, CLASSES)) ...
            || ~isfield(q(k), 'identifier') ...
            || ~strcmp(q(k).identifier, 'did2:convert:needsEpochContext')
        continue;
    end
    report.methods_deferred_seen = report.methods_deferred_seen + 1;
    try
        v1 = jsondecode(q(k).original_body);
    catch
        report.methods_deferred_quarantined = report.methods_deferred_quarantined + 1;
        continue;
    end
    es = '';
    if isfield(v1, 'epochid') && isstruct(v1.epochid) && isfield(v1.epochid, 'epochid')
        es = char(v1.epochid.epochid);
    end
    sid = '';
    if isfield(v1, 'base') && isstruct(v1.base) && isfield(v1.base, 'session_id')
        sid = char(v1.base.session_id);
    end
    key = pairKey(sid, es);
    if ~isempty(es) && ~isKey(epochIdByKey, key) && ~isempty(sid) ...
            && isKey(sessionIds, sid)
        ds = '';
        if isfield(v1.base, 'datestamp'); ds = char(v1.base.datestamp); end
        e = mintEpoch(es, sid, sid, ds);
        epochIdByKey(key) = did2.document.idOf(e);
        stamped{end+1} = e; %#ok<AGROW>
        stamped = [stamped, epochSessionLink(e, sid, sid, ds)]; %#ok<AGROW>
        report.methods_deferred_epochs_minted = report.methods_deferred_epochs_minted + 1;
    end
    if isempty(es) || ~isKey(epochIdByKey, key)
        c = v1;
        c.document_class.schema_version = 'did_v1';
        carried{end+1} = c; %#ok<AGROW>
        % carry-register: carry-185
        carriedNotes{end+1} = sprintf(['[carry-185] needs_mapping: %s.epochid "%s" names ' ...
            'no epoch the epoch pass can resolve in session "%s" ([parked epochid is ' ...
            'a link, not a term])'], q(k).class_name, es, sid); %#ok<AGROW>
        report.methods_deferred_carried_unresolved = ...
            report.methods_deferred_carried_unresolved + 1;
        keep(k) = false;
        continue;
    end
    stamped{end+1} = setDep(v1, 'epoch_id', epochIdByKey(key)); %#ok<AGROW>
    vid = '';
    if isfield(v1.base, 'id'); vid = char(did2.document.idOf(v1)); end
    deferredIds{end+1} = vid; %#ok<AGROW>
    deferredEpochIds{end+1} = epochIdByKey(key); %#ok<AGROW>
    keep(k) = false;
end
if isempty(stamped) && isempty(carried)
    return;
end
out = struct('migrated', {{}}, 'quarantine', struct([]));
nStamped = 0;
for j = 1:numel(stamped)
    if any(strcmp(classNameOf(stamped{j}), CLASSES)); nStamped = nStamped + 1; end
end
if ~isempty(stamped)
    out = did2.convert.v1_to_v2(stamped, 'Validate', options.Validate, ...
        'SchemaCache', options.SchemaCache, 'TargetVersion', options.TargetVersion, ...
        'V1FileReader', options.V1FileReader);
end
report.methods_deferred_quarantined = report.methods_deferred_quarantined + numel(out.quarantine);
report.methods_deferred_resolved = nStamped - numel(out.quarantine);
for j = 1:numel(out.migrated)
    try
        if strcmp(classNameOf(out.migrated{j}.toStruct()), 'epoch')
            report.epochs_minted = report.epochs_minted + 1;
        end
    catch
    end
end
result.migrated = [result.migrated, out.migrated];
if isempty(out.quarantine)
    result.quarantine = q(keep);
else
    result.quarantine = [q(keep), out.quarantine];
end
if ~isempty(deferredIds)
    result = recordBatchPassOutputs(result, out, deferredIds, deferredEpochIds, ...
        'did2.convert.epochMint (resolveDeferredMethods)');
end
% what the re-run carried (a filter the decided shape cannot hold, carry-186)
% is recorded as pass 1 records a carry: its passthrough row and its note
if isfield(out, 'passthrough') && ~isempty(out.passthrough)
    if isfield(result, 'passthrough') && isstruct(result.passthrough) && ~isempty(result.passthrough)
        try
            result.passthrough = [result.passthrough, reshape(out.passthrough, 1, [])];
        catch
            for j = 1:numel(out.passthrough)
                result.passthrough(end+1) = struct('input_index', 0, ...
                    'id', out.passthrough(j).id, 'class_name', out.passthrough(j).class_name, ...
                    'body', out.passthrough(j).body);
            end
        end
    else
        result.passthrough = out.passthrough;
    end
end
if isfield(out, 'summary') && isstruct(out.summary) && isfield(out.summary, 'migration_notes')
    if ~isfield(result, 'summary') || ~isstruct(result.summary)
        result.summary = struct();
    end
    old = struct();
    if isfield(result.summary, 'migration_notes')
        old = result.summary.migration_notes;
    end
    result.summary.migration_notes = did2.convert.reportNote('merge', old, ...
        out.summary.migration_notes);
end
result = carryDeferredMethods(result, carried, carriedNotes);
result.summary = recountSummary(result);
end

function result = carryDeferredMethods(result, bodies, notes)
%CARRYDEFERREDMETHODS Each v1 source in BODIES (stamped 'did_v1') joins
%   RESULT.migrated carried whole as v1, with a passthrough record and its
%   `carried_as_v1` note merged into RESULT.summary.migration_notes (the
%   resolveDeferredBaths carryBaths pattern).
if isempty(bodies)
    return;
end
did2.convert.reportNote('reset');
for k = 1:numel(bodies)
    b = bodies{k};
    id = char(baseIdOf(b));
    cn = classNameOf(b);
    result.migrated{end+1} = did2.document(b);
    rec = struct('input_index', 0, 'id', id, 'class_name', cn, 'body', b);
    if isfield(result, 'passthrough') && isstruct(result.passthrough) && ~isempty(result.passthrough)
        result.passthrough(end+1) = rec;
    else
        result.passthrough = rec;
    end
    % carry-register: carry-185
    did2.convert.reportNote('carried_as_v1', cn, id, notes{k});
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
result.summary.passthrough_count = numel(result.passthrough);
end

function [result, report] = resolveWaitingBathAnchors(result, options)
%RESOLVEWAITINGBATHANCHORS The bath step for the baths that waited for their
%   epoch's ingested times (RESULT.bath_anchors_waiting, see the
%   'BathAnchorsOnly' block at the top): the epochs are the ones this pass
%   minted (RESULT.epoch_mint.epoch_index); nothing waits again, so a bath
%   whose epoch still holds no one time on its clock is carried (carry-157).
report = struct('bath_anchors_handed_over', 0, 'bath_anchors_on_epoch_time', 0, ...
    'bath_anchors_carried_no_epoch_time', 0, 'bath_anchors_refused_invalid', 0, ...
    'bath_anchors_waiting_for_ingested_times', 0, ...
    'bath_region_parts_kept_named_elsewhere', 0, ...
    'bath_region_parts_dropped_with_carry', 0, 'epoch_index', []);
if ~isfield(result, 'bath_anchors_waiting') || isempty(result.bath_anchors_waiting)
    report = rmfield(report, 'epoch_index');
    return;
end
if isfield(result, 'epoch_mint') && isstruct(result.epoch_mint) ...
        && isfield(result.epoch_mint, 'epoch_index')
    report.epoch_index = result.epoch_mint.epoch_index;
end
anchors = result.bath_anchors_waiting;
result.bath_anchors_waiting = anchors([]);
[result, report] = resolveBathAnchors(result, report, options, anchors, false);
report = rmfield(report, 'epoch_index');
end

function [result, report] = resolveBathAnchors(result, report, options, anchors, mayWait)
%RESOLVEBATHANCHORS Re-point each resolved bath's anchor at its epoch.
%   Decided by Jess Haley, 2026-10-27 [one bath shape] (did-schema
%   V_eta_go_forward_class_audit.md): DID's bath step keeps the bath's epoch as
%   NDI's does. did2.convert.resolveDeferredBaths builds the anchor "during the
%   session" and hands on {anchor_id, session_id, epoch_string, epoch_clock} in
%   RESULT.deferred_bath_anchors, exactly as ndi.migrate.internal.
%   stimulusBathToBath hands its anchorInfo to epochAnchorFold; this is the
%   DID-side counterpart of that fold. On the time model (bathOnEpochTimes,
%   [a bath on an epoch names the epoch's time on its clock], R4) each bath
%   names its epoch's time on v1's epoch_clock, or is carried whole as v1
%   (carry-157) when the epoch holds no one such time. The epochs read are
%   the ones this pass leaves in the batch (REPORT.epoch_index, each checked
%   present), so no bath names an epoch that is not there.
%   MAYWAIT (default true): a bath whose epoch has no time on its clock yet,
%   while the epoch's ingested archive (whose table names that clock) is in
%   the batch, waits for resolveEpochProbemap to mint the time
%   (RESULT.bath_anchors_waiting; 'BathAnchorsOnly' above) instead of being
%   carried now.
if nargin < 4
    if ~isfield(result, 'deferred_bath_anchors') || isempty(result.deferred_bath_anchors)
        return;
    end
    anchors = result.deferred_bath_anchors;
end
if nargin < 5
    mayWait = true;
end
if isempty(anchors)
    return;
end
report.bath_anchors_handed_over = numel(anchors);
present = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(result.migrated)
    try
        present(did2.document.idOf(result.migrated{k})) = k;
    catch
    end
end
epochByPair = containers.Map('KeyType', 'char', 'ValueType', 'char');
rowsIdx = report.epoch_index;
for k = 1:numel(rowsIdx)
    eid = char(rowsIdx(k).epoch_document_id);
    key = pairKey(char(rowsIdx(k).session_id), char(rowsIdx(k).local_identifier));
    if ~isempty(eid) && isKey(present, eid) && ~isKey(epochByPair, key)
        epochByPair(key) = eid;
    end
end
% the epochs resolveDeferredPyraviews minted are in the batch too
for k = 1:numel(result.migrated)
    try
        b = result.migrated{k}.toStruct();
        if ~strcmp(classNameOf(b), 'epoch'); continue; end
        lid = '';
        e = did2.document.blockOf(b, 'entity');   % either layout
        if ~isempty(e)
            lid = charField(e, {'local_identifier'});
        end
        sid = baseField(b, 'session_id');
        if isempty(sid); sid = depValueOf(b, 'session_id'); end
        % a stated session: noted outside the body (did2.convert.sessionLedger)
        if isempty(sid); sid = did2.convert.sessionLedger('lookup', b); end
        key = pairKey(char(sid), lid);
        if ~isempty(lid) && ~isKey(epochByPair, key)
            epochByPair(key) = char(did2.document.idOf(b));
        end
    catch
    end
end
% the time model (did-schema #306, #449): each bath names its epoch's time
[result, report] = bathOnEpochTimes(result, report, anchors, epochByPair, options, mayWait);
end

function result = setBathContext(result, bathId, ctxIds)
%SETBATHCONTEXT The context of the bath's RESULT.batch_pass_outputs row
%   (did2.convert.resolveDeferredBaths recordBathOutputs) set to CTXIDS (the
%   epoch's time it now names, and the epoch), or, with CTXIDS [], the row
%   removed (the bath is carried whole as v1).
if ~isfield(result, 'batch_pass_outputs') || isempty(result.batch_pass_outputs)
    return;
end
hit = strcmp({result.batch_pass_outputs.id}, char(bathId)) ...
    & strcmp({result.batch_pass_outputs.pass}, 'did2.convert.resolveDeferredBaths');
if ~any(hit); return; end
if isempty(ctxIds) && isnumeric(ctxIds)
    result.batch_pass_outputs = result.batch_pass_outputs(~hit);
    return;
end
for k = find(hit)
    result.batch_pass_outputs(k).context_ids = reshape(ctxIds, 1, []);
end
end

function pending = ingestedEpochClocks(docs)
%INGESTEDEPOCHCLOCKS '<session_id>|<epoch id>' -> the clocks the epoch's
%   ingested archive's table names (a v1 daqreader_*_epochdata_ingested the
%   batch still holds): the epochs resolveEpochProbemap mints times for
%   (epoch clocks from ingested archives).
pending = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(docs)
    try
        b = docs{k}.toStruct();
    catch
        continue;
    end
    if ~any(strcmp(classNameOf(b), {'daqreader_epochdata_ingested', ...
            'daqreader_mfdaq_epochdata_ingested', 'daqreader_image_epochdata_ingested'}))
        continue;
    end
    ep = '';
    if isfield(b, 'epochid') && isstruct(b.epochid) && isfield(b.epochid, 'epochid')
        ep = char(b.epochid.epochid);
    end
    % the session as resolveEpochProbemap reads it (did2.convert.sessionOf:
    % a stated session is noted outside the body, [no stored session_id])
    sid = did2.convert.sessionOf(b);
    blk = [];
    if isfield(b, 'daqreader_epochdata_ingested') && isstruct(b.daqreader_epochdata_ingested)
        blk = b.daqreader_epochdata_ingested;
    end
    clocks = {};
    if isstruct(blk) && isfield(blk, 'epochtable') && isstruct(blk.epochtable) ...
            && isfield(blk.epochtable, 'epochclock')
        c = blk.epochtable.epochclock;
        if ischar(c) || isstring(c); c = cellstr(c); end
        if iscell(c); clocks = cellfun(@char, c, 'UniformOutput', false); end
    end
    if isempty(ep) || isempty(sid) || isempty(clocks); continue; end
    key = pairKey(char(sid), ep);
    if isKey(pending, key)
        pending(key) = unique([pending(key), reshape(clocks, 1, [])]);
    else
        pending(key) = unique(reshape(clocks, 1, []));
    end
end
end

function [clockName, toleranceSeconds, verdict] = bathClockTerm(raw)
% NDI's epochAnchorFold clockTerm, verbatim in effect: the v1 clock string ->
% the v2 clock name, an approx_ clock's 5 s tolerance, or a refusal
verdict = 'ok';
toleranceSeconds = 0;
clockName = '';
raw = char(raw);
if isempty(raw)
    return;
end
switch raw
    case {'utc', 'dev_local_time', 'dev_global_time', 'exp_global_time'}
        clockName = raw;
    case 'approx_utc'
        clockName = 'utc';              toleranceSeconds = 5;
    case 'approx_dev_global_time'
        clockName = 'dev_global_time';  toleranceSeconds = 5;
    case 'approx_exp_global_time'
        clockName = 'exp_global_time';  toleranceSeconds = 5;
    case 'no_time'
        verdict = 'no_time';
    case 'inherited'
        verdict = 'inherited';
    otherwise
        verdict = 'unknown';
end
end

function [result, report] = bathOnEpochTimes(result, report, anchors, epochByPair, options, mayWait)
%BATHONEPOCHTIMES The time model's bath re-pointing (did-schema #306; Decided
%   by Jess Haley, 2026-12-02, R4 [a bath on an epoch names the epoch's time
%   on its clock]): each resolved bath's documents name, by
%   time_reference_id, the epoch's time on v1's epoch_clock (the
%   time_reference framed by the epoch that holds a reading on that clock:
%   seconds from the epoch for dev_local_time, a zoneless datetime for
%   exp_global_time, `Z` for utc; approx_ with clock_tolerance 5), in place of
%   the session's shared time resolveDeferredBaths gave them. When the epoch
%   is not in the batch, or holds no one such time, the bath is carried whole
%   as v1 under carry-157, as a bath whose epoch has no clock record is.
times = containers.Map('KeyType', 'char', 'ValueType', 'any');   % epoch -> {id, clock, tol}
docIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(result.migrated)
    try
        b = result.migrated{k}.toStruct();
    catch
        continue;
    end
    if isempty(did2.document.idOf(b)); continue; end
    docIdx(char(did2.document.idOf(b))) = k;
    if ~strcmp(classNameOf(b), 'time_reference'); continue; end
    f = depValueOf(b, 'frame_id');
    tr = did2.document.blockOf(b, 'time_reference');   % either layout
    if isempty(f) || isempty(tr) || ~isfield(tr, 'value'); continue; end
    v = tr.value;
    if ~isfield(v, 'start') || ~isstruct(v.start); continue; end
    clk = '';
    if isfield(v.start, 'seconds') && ~isempty(v.start.seconds) && strcmp(depValueOf(b, 'origin_id'), f)
        clk = 'dev_local_time';
    elseif isfield(v.start, 'datetime') && ~isempty(v.start.datetime)
        clk = 'exp_global_time';
        if endsWith(char(v.start.datetime), 'Z'); clk = 'utc'; end
    end
    if isempty(clk); continue; end
    tol = 0;
    if isfield(tr, 'clock_tolerance') && isstruct(tr.clock_tolerance) ...
            && isfield(tr.clock_tolerance, 'seconds') ...
            && ~isempty(tr.clock_tolerance.seconds)
        tol = double(tr.clock_tolerance.seconds);
    end
    e = struct('id', char(did2.document.idOf(b)), 'clock', clk, 'tol', tol);
    if isKey(times, f); times(f) = [times(f), e]; else; times(f) = e; end
end
changed = {};
changedAt = [];
carry = false(1, numel(result.migrated));
waiting = anchors([]);
pending = containers.Map('KeyType', 'char', 'ValueType', 'any');
if mayWait
    pending = ingestedEpochClocks(result.migrated);
end
carriedV1 = {};
carriedNotes = {};
carriedParts = struct('part_id', {}, 'ids', {});
for k = 1:numel(anchors)
    a = anchors(k);
    if ~isfield(a, 'bath_id') || isempty(a.document_ids); continue; end
    [clockName, tolerance, verdict] = bathClockTerm(a.epoch_clock);
    key = pairKey(a.session_id, a.epoch_string);
    hit = {};
    if strcmp(verdict, 'ok') && isKey(epochByPair, key) && isKey(times, epochByPair(key))
        cand = times(epochByPair(key));
        sel = strcmp({cand.clock}, clockName) & [cand.tol] == tolerance;
        hit = unique({cand(sel).id});
    end
    if isscalar(hit)
        for j = 1:numel(a.document_ids)
            id = a.document_ids{j};
            if ~isKey(docIdx, id); continue; end
            b = result.migrated{docIdx(id)}.toStruct();
            [b, did] = renameEdgeValue(b, 'time_reference_id', a.anchor_id, hit{1});
            if did
                changed{end+1} = b; %#ok<AGROW>
                changedAt(end+1) = docIdx(id); %#ok<AGROW>
            end
        end
        report.bath_anchors_on_epoch_time = report.bath_anchors_on_epoch_time + 1;
        % the round trip reads the bath with the time it now names and that
        % time's epoch (resolveDeferredBaths' batch_pass_outputs row)
        result = setBathContext(result, a.bath_id, {hit{1}, epochByPair(key)});
        continue;
    end
    % no time on that clock yet, and the epoch's ingested archive names it:
    % resolveEpochProbemap mints the epoch's time from the archive, then
    % re-points this bath (resolveWaitingBathAnchors)
    if isempty(hit) && isKey(pending, key) && any(strcmp(pending(key), char(a.epoch_clock)))
        waiting(end+1) = a; %#ok<AGROW>
        report.bath_anchors_waiting_for_ingested_times = ...
            report.bath_anchors_waiting_for_ingested_times + 1;
        continue;
    end
    % no one epoch time on that clock: carried whole as v1 (carry-157)
    for j = 1:numel(a.document_ids)
        if isKey(docIdx, a.document_ids{j}); carry(docIdx(a.document_ids{j})) = true; end
    end
    if isfield(a, 'part_id') && ~isempty(a.part_id)
        carriedParts(end+1) = struct('part_id', char(a.part_id), ...
            'ids', {cellstr(a.part_document_ids)}); %#ok<AGROW>
    end
    v1 = a.v1_body;
    if isfield(v1, 'document_class') && isstruct(v1.document_class)
        v1.document_class.schema_version = 'did_v1';
    end
    carriedV1{end+1} = v1; %#ok<AGROW>
    carriedNotes{end+1} = sprintf(['[carry-157] needs_mapping: epoch "%s" has no one time on ' ...
        'its clock %s ([a bath on an epoch names the epoch''s time on its clock])'], ...
        a.epoch_string, char(a.epoch_clock)); %#ok<AGROW>
    report.bath_anchors_carried_no_epoch_time = report.bath_anchors_carried_no_epoch_time + 1;
    % carried whole: the bath is its own v1 document again, as pass 1's
    % record says, so the row naming what it became goes
    result = setBathContext(result, a.bath_id, []);
end
% THE CARRIED BATH'S REGION PART (VH-Lab/DID-matlab#682). A region part is
% "one per subject and region, shared" ([region parts], Jess Haley,
% 2026-10-21), its ids computed from (subject, region, side) ([region part
% ids computed], 2026-11-19), and resolveRegionParts, which runs earlier,
% keeps one copy per id ([duplicate parts merged in DID], 2026-11-17). So the
% copy a carried bath's ids name may be the one a treatment, or a bath that
% stays, is about. It goes with the bath only when no document that stays
% names it; otherwise the part, its kind and laterality assertions and its
% part_of relation stay, unchanged.
[carry, report] = keepNamedRegionParts(result.migrated, carry, carriedParts, docIdx, report);
if mayWait
    result.bath_anchors_waiting = waiting;
end
if ~isempty(changed)
    out = did2.convert.v1_to_v2(changed, 'Validate', options.Validate, ...
        'SchemaCache', options.SchemaCache, 'TargetVersion', options.TargetVersion);
    got = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for k = 1:numel(out.migrated)
        try
            got(did2.document.idOf(out.migrated{k})) = out.migrated{k};
        catch
        end
    end
    for j = 1:numel(changed)
        id = char(did2.document.idOf(changed{j}));
        if isKey(got, id)
            result.migrated{changedAt(j)} = got(id);
        else
            report.bath_anchors_refused_invalid = report.bath_anchors_refused_invalid + 1;
        end
    end
end
if any(carry) || ~isempty(carriedV1)
    result.migrated = result.migrated(~carry);
    did2.convert.reportNote('reset');
    for k = 1:numel(carriedV1)
        b = carriedV1{k};
        id = char(did2.document.idOf(b));
        result.migrated{end+1} = did2.document(b);
        rec = struct('input_index', 0, 'id', id, 'class_name', 'stimulus_bath', 'body', b);
        if isfield(result, 'passthrough') && isstruct(result.passthrough) && ~isempty(result.passthrough)
            result.passthrough(end+1) = rec;
        else
            result.passthrough = rec;
        end
        % carry-register: carry-157
        did2.convert.reportNote('carried_as_v1', 'stimulus_bath', id, carriedNotes{k});
    end
    fresh = did2.convert.reportNote('collect');
    did2.convert.reportNote('reset');
    old = struct();
    if isfield(result, 'summary') && isstruct(result.summary) && isfield(result.summary, 'migration_notes')
        old = result.summary.migration_notes;
    end
    result.summary.migration_notes = did2.convert.reportNote('merge', old, fresh);
end
end

function [carry, report] = keepNamedRegionParts(docs, carry, parts, docIdx, report)
%KEEPNAMEDREGIONPARTS Of the region parts of carried baths (PARTS, each
%   {part_id, ids}: the part entity and the documents about it), unmark in
%   CARRY the documents of each part that a document not in CARRY names by
%   any depends_on edge. Each part is counted once, kept or dropped.
if isempty(parts)
    return;
end
want = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for g = 1:numel(parts)
    want(parts(g).part_id) = true;
end
named = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = find(~carry)
    try
        deps = did2.convert.v1read.readDependsOn(docs{k}.toStruct());
    catch
        continue;
    end
    for j = 1:numel(deps)
        id = char(deps(j).document_id);
        if ~isempty(id) && isKey(want, id)
            named(id) = true;
        end
    end
end
done = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for g = 1:numel(parts)
    pid = parts(g).part_id;
    if isKey(done, pid); continue; end
    done(pid) = true;
    if ~isKey(named, pid)
        report.bath_region_parts_dropped_with_carry = ...
            report.bath_region_parts_dropped_with_carry + 1;
        continue;
    end
    % every carried bath that names this part: the ids are the same
    % (computed from the key), so the first bath's list is the part's
    for j = 1:numel(parts(g).ids)
        if isKey(docIdx, parts(g).ids{j})
            carry(docIdx(parts(g).ids{j})) = false;
        end
    end
    report.bath_region_parts_kept_named_elsewhere = ...
        report.bath_region_parts_kept_named_elsewhere + 1;
end
end

function [b, did] = renameEdgeValue(b, name, from, to)
% B with every edge NAME naming FROM naming TO instead
did = false;
if ~isfield(b, 'depends_on') || ~isstruct(b.depends_on); return; end
d = b.depends_on;
key = 'document_id';
if ~isfield(d, key); key = 'value'; end
for j = 1:numel(d)
    if strcmp(char(d(j).name), name) && strcmp(char(d(j).(key)), from)
        d(j).(key) = to;
        did = true;
    end
end
b.depends_on = d;
end

% ===================== builders ========================================

function body = mintEpoch(epochString, sessionId, sessionDocumentId, datestamp)
%MINTEPOCH One `epoch ⊂ entity` body.
%   `local_identifier` is declared ON epoch and REQUIRED (build_v_eta.py's (deleted 2026-10-21) #60
%   block): `entity` deliberately declares none so a child can ADD it as
%   required, the same reason `subject` does. The v1 epoch string IS that
%   handle -- 30 live NDI sites match it by exact_string.
%
%   NO `time_reference_#` and NO `instrument_id` are emitted. Both are optional,
%   and neither can be populated from the epoch string alone: the per-clock
%   extents live in `daqreader_epochdata_ingested.epochtable` and the recording
%   device needs the daq graph (#59). An edge emitted empty is the defect, not a
%   placeholder.
if isempty(datestamp); datestamp = did2.convert.migrationTime(); end
% did-schema #88: an `entity` of type epoch (the `epoch` class went,
% V_eta_entity_composition_plan.md sec. 4), its local_identifier the v1 epoch
% string. Its `session_id` edge names the session entity, whose base.id IS
% the session id (V_eta_relation_inheritance_plan.md item 4), so
% SESSIONDOCUMENTID and SESSIONID are the same id on #88.
% The type is written with its registered node, EMPTY:0000383 "recording
% epoch" (Jess Haley 2026-10-22 [vocabulary nodes] L3; did2.build.vocabulary
% holds the node), not as a bare name. did2.build.document then writes the
% node and name of the schema's entity.type value-set member for that node
% ({EMPTY:0000383, "epoch"} on did-schema #88).
epochType = did2.convert.registeredTerm( ...
    did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch');
% one epoch per (session, epoch string): its id is derived from that pair
% (did2.convert.mintId; practice (b) of [migration reliability practices],
% Jess Haley, 2026-10-26), so two runs mint the same epoch id
body = did2.build.document('entity', ...
    struct('type', epochType, 'local_identifier', epochString), ...
    'Id', did2.convert.mintId('epoch', [char(sessionId) '|' char(epochString)]), ...
    'SessionId', sessionId, 'CreationTimestamp', datestamp, 'Validate', false);
if ~strcmp(sessionDocumentId, sessionId) && ~did2.schema.cache.shared().sessionIdIsEdge()
    body = setDep(body, 'session_id', sessionDocumentId);
end
end

function rels = epochSessionLink(epochBody, sessionDocumentId, sessionId, datestamp)
%EPOCHSESSIONLINK The epoch's `included_in` relation to its session, where membership is stated.
%   {} on a schema that stores the session (did-schema `main`: the epoch's
%   `session_id` edge says it). Where membership is stated
%   (did2.schema.cache/sessionIsStated: the flat root declares no
%   `session_id`), an epoch belongs to the session it is `included_in`
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-11-30 [session membership is stated, not stored]: "other
%   documents follow their links (a data body its owner, an epoch
%   `included_in`, an entity its relations)"; the session index reads it,
%   did2.database.deriveSessionMembership rule 2). Without it a minted epoch
%   is a member of no session, and every session-scoped read of it
%   (member_of_session) finds nothing. `included_in` is schema:isPartOf, as
%   for a session in a dataset ([membership is included_in on every
%   schema], 2026-12-10). Its id is derived from the epoch's, so two runs
%   mint the same relation.
rels = {};
if ~did2.schema.cache.shared().sessionIsStated()
    return;
end
epochId = char(did2.document.idOf(epochBody));
if isempty(datestamp); datestamp = did2.convert.migrationTime(); end
rels = {did2.build.directedRelation(epochId, char(sessionDocumentId), ...
    did2.build.term('schema:isPartOf', 'included_in'), ...
    'Id', did2.convert.mintId('epoch included_in', epochId), ...
    'SessionId', char(sessionId), 'CreationTimestamp', datestamp, 'Validate', false, ...
    'Endpoints', {epochBody})};   % [relation endpoints checked on build]: the epoch is at hand
end

% ===================== the arming path =================================

function tbl = defaultArmingMigrators()
%DEFAULTARMINGMIGRATORS SOURCE CLASS -> the migrator this pass re-runs armed.
%   THREE ROWS. It said TWO ROWS until `syncrule_mapping` was armed (#60, the
%   clock-alignment endpoints), and read ONE ROW before that -- each superseded
%   count kept in the note that withdrew it (HISTORICAL-BUILD-CLAIM). An earlier
%   paragraph said "ONE ROW TODAY, and the reason there is only one is a SCHEMA
%   fact" and listed `stimulus_response_scalar` among the classes that could not
%   be armed. THAT REASONING WAS SOUND FOR THE TWO daqreader ARMS AND WRONG FOR
%   THIS ONE, and the distinction is worth stating because it is not visible
%   from the schema alone.
%
%   THE `syncrule_mapping` ROW is the same shape as `stimulus_response_scalar`:
%   its armed branch 1 (jClockAlignmentBodies) emits a `clock_alignment` plus two
%   `relative_reference` bodies whose edges are set BY NAME -- it never copies
%   `preBody.depends_on`, so the transient `epoch_id_1` / `epoch_id_2` this pass
%   stamps CANNOT reach an emitted body, and `armingIsSafe`'s `undeclared_edge`
%   refusal therefore cannot fire on a FOLDED document. It DOES fire on the
%   branch-2 passthrough (which returns the stamped body), leaving it exactly as
%   it is today. Unlike the other folds this one stamps TWO endpoint edges (one
%   per epochnode) rather than one, because a mapping anchors two epochs.
%
%   WHAT THE SCHEMA SAYS, re-derived 2026-08-17 over the built tree (249 JSON
%   files, 243 with a document_class, deps read by JSON path rather than by
%   grep): exactly FOUR classes declare an `epoch_id` dependency --
%   acquisition_metadata_file, ingestion_manifest, directed_relation,
%   method_parameters. Unchanged from the 2026-08-12 reading, and
%   a `calculation` with value kind `harmonic_component` is NOT among them.
%
%   WHY THAT DOES NOT BLOCK THIS ROW. The refusal exists to stop a body being
%   PERSISTED with an `epoch_id` its class does not declare. The two daqreader
%   arms RETURN THE STAMPED PRE-BODY, so for them the schema is decisive. The
%   stimulus_response_scalar FOLD does not: it emits a leaf and an anchor whose
%   edges are set BY NAME and never copies `preBody.depends_on` wholesale, so
%   the stamp cannot reach either emitted body. Derived by enumerating every
%   `depends_on` write on that path in +migrators_j/stimulus_response_scalar.m's
%   own header, which states the conclusion and explicitly declines to act on
%   it: "Adding a row to epochMint's arming table is #60's build and that
%   file's owner's call; nothing here arms anything."
%
%   THE GUARD STILL COVERS THE OTHER HALF. That migrator's four guard paths
%   return `{preBody}`, which DOES carry the stamp, on a class that does not
%   declare the edge -- so `armingIsSafe` refuses them as `undeclared_edge` and
%   the document keeps the passthrough it has today. The refusal is not being
%   worked around; it is doing exactly its job on the arm where it applies.
%
%   The two daqreader ingested-epoch classes have no row: they are handed on
%   unchanged as v1 ([handed-on are v1 as written], Jess Haley, 2026-11-03),
%   so no `epoch_id` is stamped on them; a row added for either would still
%   be caught by that refusal, which reads the schema rather than this list.
tbl = struct( ...
    'daqmetadatareader_epochdata_ingested', ...
        @did2.convert.migrators_j.daqmetadatareader_epochdata_ingested, ...
    'stimulus_response_scalar', ...
        @did2.convert.migrators_j.stimulus_response_scalar, ...
    'syncrule_mapping', ...
        @did2.convert.migrators_j.syncrule_mapping, ...
    'pyraview', ...
        @did2.convert.migrators_j.pyraview);
end

function fcn = armingMigratorFor(tbl, sourceClass)
%ARMINGMIGRATORFOR The handle for one source class, or an error.
%   ERRORS rather than falling back to the production migrator. A caller that
%   overrode the table meant to override it, and quietly running the real
%   migrator instead would make a test that thinks it is driving the 1 -> N path
%   pass while driving the 1 -> 1 one -- a green result from machinery that
%   never ran, which is this file's own recurring failure.
if ~isstruct(tbl) || ~isfield(tbl, sourceClass)
    error('did2:convert:epochMint:noArmingMigrator', ...
        ['ArmingMigrators carries no entry for "%s". The table must name ' ...
         'every source class this pass arms.'], sourceClass);
end
fcn = tbl.(sourceClass);
end

function bodies = normaliseArmingOutput(out)
%NORMALISEARMINGOUTPUT A migrator's return as a CELL OF BODIES, N >= 0.
%   Same contract as did2.convert.v1_to_v2/normaliseMigratorOutput -- a struct
%   array is N bodies, a cell is N bodies, a scalar struct is one -- so an armed
%   re-run reads a migrator's output exactly the way pass 1 does. The old code
%   here unwrapped a 1-cell and treated everything else as a failure, which is
%   why a 1 -> N migrator would have lost every body after the first.
%   An unrecognised return is EMPTY, not an error: the caller reports it as a
%   refusal and keeps the passthrough, which is the safe reading of "the
%   migrator did not give me documents".
if iscell(out)
    bodies = out(:)';
elseif isstruct(out)
    bodies = cell(1, numel(out));
    for k = 1:numel(out)
        bodies{k} = out(k);
    end
else
    bodies = {};
end
end

function [declares, checkable] = declaresEpochEdge(edgeIndex, memo, className)
%DECLARESEPOCHEDGE Does CLASSNAME declare `epoch_id`, and could we even look?
%   did2.convert.epochIndex/classDeclaresEpochEdge answers FALSE for both "no"
%   and "could not check", which is right for a writer guard and wrong for a
%   caller that must tell them apart. It does keep the two apart in its report,
%   so the delta on `schema_lookups_unavailable + schema_lookups_failed` is the
%   discriminator -- but ONLY ON THE FIRST CALL for a class: the `failed` branch
%   MEMOISES its false (epochIndex.m:333), so the counter never moves again and
%   a second look would read "the schema said no". Hence this memo, which
%   records -1 for uncheckable and is consulted before the delta ever is.
declares  = false;
checkable = true;
if isempty(className)
    return;     % a body with no class name cannot be checked against a schema
end
if isKey(memo, className)
    v = memo(className);
    checkable = (v >= 0);
    declares  = (v == 1);
    return;
end
before = edgeIndex.report.schema_lookups_unavailable ...
    + edgeIndex.report.schema_lookups_failed;
tf = edgeIndex.classDeclaresEpochEdge(className);
after = edgeIndex.report.schema_lookups_unavailable ...
    + edgeIndex.report.schema_lookups_failed;
if after > before
    checkable = false;
    memo(className) = -1;
    return;
end
declares = tf;
memo(className) = double(tf);
end

function [safe, why, unchecked] = armingIsSafe(offered, primaryClass, ...
        originalId, checkDeclaration, edgeIndex, edgeMemo)
%ARMINGISSAFE May this armed call's bodies be carried into the batch?
%   Returns SAFE false plus a named WHY, and UNCHECKED counts the bodies whose
%   edge declaration could not be consulted (see the caller for when that is).
%
%   THE THREE REFUSALS, in the order they are asked:
%     declined          the migrator's own guards fired and it did not produce
%                       the target class. It is the authority on that.
%     id_not_preserved  the primary does not carry the source's `base.id`.
%                       Replacing docs{k} with it would delete that id from the
%                       batch and dangle every inbound reference -- the
%                       11,448-orphan dissolution failure, arriving as a fold.
%     undeclared_edge   some returned body would PERSIST an `epoch_id` on a
%                       class that does not declare it. Nothing else catches
%                       this: did2.schema.cache:761 puts `depends_on` in
%                       `allowedTop` wholesale, so an undeclared edge NAME
%                       validates clean. This is the guard that keeps the two
%                       daqreader arms -- which return their stamped pre-body --
%                       from being armed before their schema increment lands.
safe = false;
why  = '';
unchecked = 0;
if isempty(offered)
    why = 'declined';
    return;
end
primary = offered{1};
if ~isstruct(primary) || ~isscalar(primary) ...
        || ~isPrimaryClass(primary, primaryClass)
    why = 'declined';
    return;
end
if ~strcmp(baseIdOf(primary), originalId)
    why = 'id_not_preserved';
    return;
end
for k = 1:numel(offered)
    b = offered{k};
    if ~isstruct(b) || ~isscalar(b)
        why = 'declined';
        return;
    end
    if isempty(depValueOf(b, 'epoch_id')); continue; end
    if ~checkDeclaration
        unchecked = unchecked + 1;
        continue;
    end
    % "THE SCHEMA SAID NO" AND "THE SCHEMA COULD NOT BE CONSULTED" ARE NOT THE
    % SAME ANSWER. Refusing on the second would make the fold depend on whether
    % a schema path happened to resolve -- a configuration difference changing
    % the DATA. A lookup that could not be made is counted as UNCHECKED and does
    % not refuse; only a schema that answered NO refuses.
    [declares, checkable] = declaresEpochEdge(edgeIndex, edgeMemo, classNameOf(b));
    if ~checkable
        unchecked = unchecked + 1;
        continue;
    end
    if ~declares
        why = 'undeclared_edge';
        return;
    end
end
safe = true;
end

% ===================== readers =========================================

function id = baseIdOf(b)
%BASEIDOF `base.id` off a body STRUCT, '' when it has none.
id = '';
if ~isstruct(b) || ~isscalar(b); return; end
id = baseField(b, 'id');
end

function k = pairKey(sessionId, epochString)
%PAIRKEY The mint key -- DELEGATED, no longer a copy.
%   This was the FIRST of four byte-identical hand-rolled copies
%   (did2.convert.resolveValidIntervals/pairKey,
%   did2.validate.epochStringRetention/pairKey, and
%   did2.convert.epochIndex.pairKey, whose header calls itself "the ONE
%   implementation any NEW consumer must use" and records the removal of the
%   other three as follow-up). This is that follow-up, for one of them: the
%   body is gone and the call goes to the shared static. A key that differs
%   between the writer and the reader resolves to nothing while looking like a
%   data problem, and four copies is four chances for that.
k = did2.convert.epochIndex.pairKey(sessionId, epochString);
end

function [added, nOwned] = ownPyraviewTimes(batch, added)
%OWNPYRAVIEWTIMES [every epoch clock time names its system's device] (T7,
%   Decided by Jess Haley, 2026-12-03; did-schema #306): a deferred
%   pyraview's epoch time (+migrators_j/pyraview, did2.convert.epochTime with
%   no owner: a per-document migrator does not see the acquisition system)
%   is the device's time on that epoch when exactly one device's time in
%   BATCH states the same reading on the same epoch (frame, start, end), the
%   rule resolveEpochProbemap applies to an element_epoch's reading
%   (epochReadingOwners). Then that time is the pyraview's: every edge in
%   ADDED naming the owner-less time names it instead, and the owner-less
%   copy is dropped. No device time, or two devices stating that reading,
%   leave it as written (no owner chosen; an untied epoch has none, R3).
nOwned = 0;
owned = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(batch)
    b = bodyOf(batch{k});
    if ~isTimeWithReading(b) || isempty(depValueOf(b, 'clock_owner_id')); continue; end
    key = readingKey(depValueOf(b, 'frame_id'), did2.document.blockOf(b, 'time_reference').value);
    if isempty(key); continue; end
    id = char(did2.document.idOf(b));
    if isKey(owned, key)
        owned(key) = unique([owned(key), {id}]);
    else
        owned(key) = {id};
    end
end
if owned.Count == 0; return; end
renamed = containers.Map('KeyType', 'char', 'ValueType', 'char');
drop = false(1, numel(added));
for k = 1:numel(added)
    b = bodyOf(added{k});
    if ~isTimeWithReading(b) || ~isempty(depValueOf(b, 'clock_owner_id')); continue; end
    key = readingKey(depValueOf(b, 'frame_id'), did2.document.blockOf(b, 'time_reference').value);
    if isempty(key) || ~isKey(owned, key) || ~isscalar(owned(key)); continue; end
    target = owned(key);
    renamed(char(did2.document.idOf(b))) = target{1};
    drop(k) = true;
    nOwned = nOwned + 1;
end
if renamed.Count == 0; return; end
added = added(~drop);
for k = 1:numel(added)
    b = bodyOf(added{k});
    if ~isstruct(b) || ~isfield(b, 'depends_on') || isempty(b.depends_on); continue; end
    deps = b.depends_on;
    wasCell = iscell(deps);
    if wasCell; deps = [deps{:}]; end
    changed = false;
    for j = 1:numel(deps)
        for fld = {'value', 'document_id'}
            if isfield(deps, fld{1}) && ischar(deps(j).(fld{1})) && isKey(renamed, deps(j).(fld{1}))
                deps(j).(fld{1}) = renamed(deps(j).(fld{1}));
                changed = true;
            end
        end
    end
    if ~changed; continue; end
    if wasCell; deps = num2cell(deps); end
    b.depends_on = deps;
    added{k} = did2.document(b);
end
end

function b = bodyOf(d)
% a batch entry as a struct ([] when it cannot be read)
b = [];
try
    if isa(d, 'did2.document'); b = d.toStruct(); else; b = d; end
catch
end
end

function tf = isTimeWithReading(b)
% a time-model time_reference holding a value
tf = false;
if ~isstruct(b) || ~strcmp(classNameOf(b), 'time_reference'); return; end
tr = did2.document.blockOf(b, 'time_reference');   % either layout
tf = ~isempty(tr) && isfield(tr, 'value') && isstruct(tr.value);
end

function key = readingKey(frame, v)
% (frame, start, end) of a two-ended reading, as text; '' when it is not one
% (resolveEpochProbemap's readingKeyOf, the same text)
key = '';
if isempty(frame) || ~isfield(v, 'start') || ~isfield(v, 'end') ...
        || ~isstruct(v.start) || ~isstruct(v.('end'))
    return;
end
a = readingText(v.start);
z = readingText(v.('end'));
if isempty(a) || isempty(z); return; end
key = [char(frame) '|' a '|' z];
end

function t = readingText(c)
t = '';
if isfield(c, 'datetime') && ~isempty(c.datetime)
    t = ['d:' char(c.datetime)];
elseif isfield(c, 'seconds') && ~isempty(c.seconds)
    t = sprintf('s:%.17g', double(c.seconds));
end
end

function [docs, nOwned] = ownLiftedTimes(docs)
%OWNLIFTEDTIMES [every epoch clock time names its system's device] (T7,
%   Decided by Jess Haley, 2026-12-03; did-schema #306): the epoch times an
%   ingested lift wrote in pass 1 (+migrators_j/daqreader_epochdata_ingested,
%   did2.convert.epochClockReferences) name no owner, since pass 1 does not
%   see the acquisition system. Here the lift's v1 source, kept in the batch,
%   names its reader (daqreader_id) and its epoch (epoch_id); the
%   acquisition system with that reader names its device, and each owner-less
%   time with a reading framed by that epoch becomes that device's: its
%   clock_owner_id is the device and its id is content-derived from (epoch,
%   clock, owner) as did2.convert.epochTime derives it, every edge naming the
%   old id renamed. A reader no system names, or a system with no device,
%   leaves the times as they are (an untied epoch has no owner, R3).
nOwned = 0;
bodies = cell(1, numel(docs));
for k = 1:numel(docs)
    try
        if isa(docs{k}, 'did2.document'); bodies{k} = docs{k}.toStruct(); else; bodies{k} = docs{k}; end
    catch
        bodies{k} = [];
    end
end
deviceOfReader = containers.Map('KeyType', 'char', 'ValueType', 'char');
% once rigs are stated (did2.convert.statedRigRows; did-schema
% did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10 [DAQ setup is
% statements about the rig]) no configuration names a reader's device: the
% rig plans do, and the device is the v1 daqsystem's id
for r = reshape(did2.convert.statedRigRows([], {}), 1, [])
    if isempty(r.reader_id); continue; end
    if isKey(deviceOfReader, r.reader_id) && ~strcmp(deviceOfReader(r.reader_id), r.device_id)
        deviceOfReader(r.reader_id) = '';
    else
        deviceOfReader(r.reader_id) = r.device_id;
    end
end
ownerOfEpoch = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:numel(bodies)
    b = bodies{k};
    if ~isstruct(b) || ~any(strcmp(classNameOf(b), {'daqreader_epochdata_ingested', ...
            'daqreader_mfdaq_epochdata_ingested'}))
        continue;
    end
    r = depValueOf(b, 'daqreader_id');
    e = depValueOf(b, 'epoch_id');
    if isempty(r) || isempty(e) || ~isKey(deviceOfReader, r) || isempty(deviceOfReader(r)); continue; end
    if isKey(ownerOfEpoch, e) && ~strcmp(ownerOfEpoch(e), deviceOfReader(r))
        ownerOfEpoch(e) = '';   % two systems' lifts on one epoch string: each must name its own
    else
        ownerOfEpoch(e) = deviceOfReader(r);
    end
end
if ownerOfEpoch.Count == 0; return; end
renamed = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:numel(bodies)
    t = bodies{k};
    if ~isstruct(t) || ~strcmp(classNameOf(t), 'time_reference') ...
            || ~isempty(depValueOf(t, 'clock_owner_id'))
        continue;
    end
    tr = did2.document.blockOf(t, 'time_reference');   % either layout
    if isempty(tr) || ~isfield(tr, 'value') || ~isstruct(tr.value) || ~isfield(tr.value, 'start')
        continue;
    end
    f = depValueOf(t, 'frame_id');
    if isempty(f) || ~isKey(ownerOfEpoch, f) || isempty(ownerOfEpoch(f)); continue; end
    owner = ownerOfEpoch(f);
    v = tr.value;
    clk = 'dev_local_time';
    if isstruct(v.start) && isfield(v.start, 'datetime') && ~isempty(v.start.datetime)
        clk = 'exp_global_time';
        if endsWith(char(v.start.datetime), 'Z'); clk = 'utc'; end
    end
    old = char(did2.document.idOf(t));
    t = did2.document.setIdOf(t, did2.convert.contentId(sprintf('epoch time %s on %s', clk, owner), ...
        struct('base', struct('id', f))));
    t = addDep(t, 'clock_owner_id', owner);
    renamed(old) = char(did2.document.idOf(t));
    bodies{k} = t;
    docs{k} = did2.document(t);
    nOwned = nOwned + 1;
end
if renamed.Count == 0; return; end
for k = 1:numel(bodies)
    b = bodies{k};
    if ~isstruct(b) || ~isfield(b, 'depends_on') || isempty(b.depends_on) || iscell(b.depends_on); continue; end
    changed = false;
    for j = 1:numel(b.depends_on)
        for fld = {'value', 'document_id'}
            if isfield(b.depends_on, fld{1}) && ischar(b.depends_on(j).(fld{1})) ...
                    && isKey(renamed, b.depends_on(j).(fld{1}))
                b.depends_on(j).(fld{1}) = renamed(b.depends_on(j).(fld{1}));
                changed = true;
            end
        end
    end
    if changed; docs{k} = did2.document(b); end
end
end

function cn = classNameOf(b)
%CLASSNAMEOF The class name, except that an `entity` (did-schema #88: one
%   entity class with a bound type) answers its TYPE ('session', 'epoch',
%   ...), so the rows below keep comparing on 'session' and 'epoch'. The
%   standalone `method` (#88; `method_parameters` before) answers its own
%   name, 'method', which the epoch_id stamping loop looks for. A
%   statement answers its DIRECTION ('observation', ...; an old-vintage joined
%   leaf is read as its direction too); its value kind is `rows(k).value_kind`
%   (did2.convert.statementKind).
cn = '';
if isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    cn = char(b.document_class.class_name);
end
et = [];
if strcmp(cn, 'entity')
    et = did2.document.entityTypeOf(b);   % either layout, `entity_type` or `type`
end
if strcmp(cn, 'entity') && ~isempty(et)
    % by node: the stored name is the ontology label ("recording epoch",
    % "Session"; [vocabulary nodes] L1, L2), the handle is 'epoch', 'session'
    t = did2.build.vocabularyHandle('entity_type', et);
    if ~isempty(t); cn = t; end
elseif strcmp(cn, 'method')
    % its own name (did-schema #88); no alias to the pre-#88 class
else
    cn = did2.convert.statementKind(b);
end
end

function tf = isStatementRow(row, direction, kind)
%ISSTATEMENTROW Is ROW a statement of DIRECTION with value kind KIND? Both
%   vintages: the #88 direction + mixin, and an old joined leaf (read by
%   did2.convert.statementKind).
tf = strcmp(row.class_name, direction) && strcmp(row.value_kind, kind);
end

function tf = isPrimaryClass(primary, primaryClass)
%ISPRIMARYCLASS PRIMARYCLASS is a class name, or {direction, value kind} for
%   a statement (did-schema #88).
if iscell(primaryClass)
    [d, k] = did2.convert.statementKind(primary);
    tf = strcmp(d, primaryClass{1}) && strcmp(k, primaryClass{2});
else
    tf = strcmp(classNameOf(primary), primaryClass);
end
end

% EPOCHSTRINGOF -- DELETED 2026-08-10. It was the SECOND of three epoch-string
% readers in this toolbox, each with a different blind spot, and its own was the
% stimulus-response family: `stimulus_response_scalar` does NOT carry the
% `epochid` superclass (template superclasses are base + stimulus_response), so
% neither of its two epoch strings could ever be seen here. The reader now lives
% in did2.validate.epochStrings, which NAMES every source it reads and every
% source it declines, and is pinned source-by-source by
% tests/+did2/+unittest/testEpochStrings.m.

function v = valueForSource(values, sources, wanted)
%VALUEFORSOURCE The epoch string a NAMED reader source contributed, '' if none.
v = '';
for k = 1:numel(sources)
    if strcmp(sources{k}, wanted)
        v = values{k};
        return;
    end
end
end

function k = extentKey(epochId, systemId, clock)
%EXTENTKEY (epoch, system, clock): one epoch's references are unique by clock AND
%   referent ([device clocks on one epoch]; the amended [time_reference
%   uniqueness rule]).
k = [char(epochId) char(0) char(systemId) char(0) char(clock)];
end

function [clk, startSec, durSec] = extentValue(ref)
%EXTENTVALUE The clock handle, start and duration (seconds) of a built reference.
%   The clock is its did_v1 handle ('dev_local_time'), read BY NODE first and
%   then by name (did2.build.vocabularyHandle 'clock'): extentKey compares it
%   with the v1 clocktype string of an epochtable row, and the stored name
%   becomes the label once did-schema fills the nodes (Decided by Jess Haley,
%   2026-10-26 [clock terms get nodes]: code compares clock nodes first).
clk = ''; startSec = NaN; durSec = NaN;
if isa(ref, 'did2.document'); ref = ref.toStruct(); end
if isfield(ref, 'document_class') && strcmp(char(ref.document_class.class_name), 'time_reference')
    % the time model's epoch time (did2.convert.epochTime): its v1 clock and
    % reading, in v1's units (a date clock's datenum), as today's extents
    [clk, startSec, durSec] = timeModelExtent(ref);
    return;
end
if ~isfield(ref, 'relative_time_reference'); return; end
v = ref.relative_time_reference.value;
if isfield(v, 'clock')
    clk = char(did2.build.vocabularyHandle('clock', v.clock));
end
if isfield(v, 'start') && isstruct(v.start) && isfield(v.start, 'seconds')
    startSec = double(v.start.seconds);
end
if isfield(v, 'duration') && isstruct(v.duration) && isfield(v.duration, 'seconds')
    durSec = double(v.duration.seconds);
end
end

function b = rmEpochHolder(b)
%RMEPOCHHOLDER Drop the transient `epoch_holder` edge syncEndpointReference uses
%   to say which epoch a new endpoint reference belongs on.
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
d = b.depends_on;
if iscell(d)
    keep = cellfun(@(x) ~(isstruct(x) && isfield(x, 'name') && strcmp(char(x.name), 'epoch_holder')), d);
else
    keep = ~arrayfun(@(x) strcmp(char(x.name), 'epoch_holder'), d);
end
b.depends_on = d(keep);
end

function t = firstNonEmptyText(a, b)
t = a;
if isempty(t); t = b; end
end

function [refId, why, newRefs] = syncEndpointReference(body, nodeNames, sessionId, ...
    epochString, epochId, sysIdx, extentByKey, mintedIdxById)
%SYNCENDPOINTREFERENCE The per-system reference one syncrule_mapping endpoint
%   names, or '' and WHY when the endpoint cannot be placed whole ([device
%   clocks on one epoch] (3), Jess Haley, 2026-10-26):
%     - `objectname` names exactly one acquisition system of the session;
%     - `objectclass`, when stated, is that system's class (its software);
%     - `epochprobemap`, when stated, equals the epoch's manifest (the
%       epochfiles_ingested of that system's file pattern for this epoch);
%     - the clock is a bound clock (an `approx_` tolerance is not placed) and
%       t0_t1 is finite;
%     - the system's reference on the epoch for that clock, when it exists,
%       states the same extent; when it does not exist and the epoch was minted
%       here, NEWREFS holds the one to add (its transient `epoch_holder` edge
%       names the epoch).
refId = ''; why = ''; newRefs = {};
sm = struct();
if isfield(body, 'syncrule_mapping') && isstruct(body.syncrule_mapping)
    sm = body.syncrule_mapping;
end
node = [];
for j = 1:numel(nodeNames)
    if isfield(sm, nodeNames{j}) && isstruct(sm.(nodeNames{j})) && isscalar(sm.(nodeNames{j}))
        node = sm.(nodeNames{j}); break;
    end
end
if isempty(node); why = 'no endpoint node'; return; end
objName = charField(node, {'objectname', 'objectName'});
objClass = charField(node, {'objectclass', 'objectClass'});
pm = charField(node, {'epochprobemap', 'epochProbeMap'});
clk = charField(node, {'epoch_clock', 'epochClock'});
if isempty(clk) && isfield(node, 'time_reference') && isstruct(node.time_reference)
    clk = charField(node.time_reference, {'epoch_clock', 'epochClock'});
end
t = [];
for f = {'t0_t1', 't0t1'}
    if isfield(node, f{1}) && isnumeric(node.(f{1})); t = double(node.(f{1})(:)'); break; end
end
sk = pairKey(sessionId, objName);
if isempty(objName) || ~isKey(sysIdx.systems, sk); why = 'objectname names no acquisition system'; return; end
ids = unique(sysIdx.systems(sk));
if numel(ids) ~= 1; why = 'objectname names more than one acquisition system'; return; end
sysId = ids{1};
if ~isempty(objClass)
    cls = '';
    if isfield(sysIdx, 'classOf') && isKey(sysIdx.classOf, sysId)
        % a stated rig keeps no software entity (T22): its v1 daqsystem's
        % class, held by the migration and never written
        cls = sysIdx.classOf(sysId);
    end
    if ~strcmp(cls, objClass); why = 'objectclass is not the system''s class'; return; end
end
if ~isempty(pm)
    man = '';
    if isKey(sysIdx.navOf, sysId)
        mk = [pairKey(sessionId, epochString) char(0) sysIdx.navOf(sysId)];
        if isKey(sysIdx.manifests, mk); man = sysIdx.manifests(mk); end
    end
    if ~strcmp(normaliseText(man), normaliseText(pm))
        why = 'epochprobemap is not the epoch''s manifest'; return;
    end
end
if isempty(clk) || strcmp(clk, 'no_time') || strncmp(clk, 'approx_', 7)
    why = 'clock not placed'; return;
end
if numel(t) < 2 || ~all(isfinite(t(1:2))); why = 'no finite t0_t1'; return; end
% the clock is the rig's device's ([a rig's clock belongs to its device]):
% the reference is keyed on, and refers to, the device; a system that names
% no device is not placed ([unnamed rig is malformed], no fallback)
owner = clockOwnerOf(sysIdx, sysId);
if isempty(owner); why = 'the acquisition system names no device'; return; end
ek = extentKey(epochId, owner, clk);
if isKey(extentByKey, ek)
    prior = extentByKey(ek);
    if abs(prior{2} - t(1)) > 1e-9 * max(1, abs(t(1))) ...
            || abs(prior{3} - (t(2) - t(1))) > 1e-9 * max(1, abs(t(2) - t(1)))
        why = 'extent disagrees with the system''s reference on the epoch'; return;
    end
    refId = prior{1};
    return;
end
if ~isKey(mintedIdxById, epochId); why = 'epoch not minted here'; return; end
try
    % its id derived from the (epoch, system, clock) it is the extent of
    % (did2.convert.mintId; practice (b) of [migration reliability practices])
    % the time model: the epoch's time on this clock of the device
    % (did2.convert.epochTime), the same document its extent is
    [ref, tmWhy] = did2.convert.epochTime(epochId, clk, t(1), t(2), 'Owner', owner, ...
        'SessionId', sessionId, 'FoldedId', did2.convert.mintId('epoch extent time reference', ...
            strrep(ek, char(0), '|')));
    if isempty(ref); why = ['clock not placed in the time model: ' tmWhy]; return; end
catch
    why = 'clock not in the bound set'; return;
end
ref = addDep(ref, 'epoch_holder', epochId);
refId = did2.document.idOf(ref);
newRefs = {ref};
end

function t = normaliseText(s)
t = strtrim(regexprep(char(s), '\r\n?', newline));
end

function [esA, esB] = syncEndpointEpochStrings(body)
%SYNCENDPOINTEPOCHSTRINGS The two endpoint epoch-id strings of a syncrule_mapping.
%   Reads them off a (possibly reshaped) `syncrule_mapping` body. did_v1 stores
%   each endpoint's id flat at `epochnode_a.epoch_id`; +migrators_j/syncrule_mapping.m's
%   #58 passthrough reshape nests it under `epochnode_a.time_reference.epoch_id`.
%   Try the reshaped location first, then the flat one, with the camelCase
%   fallbacks the nested-read rule calls for (universalRenames snake_cases only
%   the IMMEDIATE fields of a property block, so these deeper fields keep raw v1
%   casing on a body that never went through it). Returns ('', '') when the block
%   or a node is absent. Same declined-source read as did2.validate.epochStrings,
%   split per-endpoint because the mapping's own gate needs one answer per node.
esA = '';
esB = '';
if ~isstruct(body) || ~isscalar(body) ...
        || ~isfield(body, 'syncrule_mapping') || ~isstruct(body.syncrule_mapping) ...
        || ~isscalar(body.syncrule_mapping)
    return;
end
sm = body.syncrule_mapping;
esA = endpointEpochString(sm, {'epochnode_a', 'epochNodeA'});
esB = endpointEpochString(sm, {'epochnode_b', 'epochNodeB'});
end

function es = endpointEpochString(sm, nodeNames)
%ENDPOINTEPOCHSTRING One endpoint's epoch-id string, '' if the node is absent.
es = '';
node = [];
for j = 1:numel(nodeNames)
    if isfield(sm, nodeNames{j}) && isstruct(sm.(nodeNames{j})) ...
            && isscalar(sm.(nodeNames{j}))
        node = sm.(nodeNames{j});
        break;
    end
end
if isempty(node); return; end
% the #58 passthrough reshape nests it one level down, under time_reference
for trName = {'time_reference', 'timeReference'}
    if isfield(node, trName{1}) && isstruct(node.(trName{1})) ...
            && isscalar(node.(trName{1}))
        es = charField(node.(trName{1}), {'epoch_id', 'epochId', 'epochID', 'epochid'});
        if ~isempty(es); return; end
    end
end
% a raw did_v1 (unreshaped) body carries it flat on the node
es = charField(node, {'epoch_id', 'epochId', 'epochID', 'epochid'});
end

function rowsOut = perSourceCounts(epochValues, epochSources)
%PERSOURCECOUNTS {source, documents, distinct_strings} for every source SEEN.
%   Sources with no hits do not appear -- the reader's own header is the list of
%   what exists, and a caller comparing the two learns which sources this batch
%   simply has no documents for.
%   Plain parallel arrays, NOT a containers.Map. The source list is bounded by
%   the reader's own header (six today), so a linear scan costs nothing -- and
%   `map(key) = {}` on a ValueType 'any' Map is the kind of construct that reads
%   as an initialisation and can behave as a deletion. Not worth the risk in a
%   counter whose whole purpose is to be believed.
rowsOut = struct('source', {}, 'documents', {}, 'distinct_strings', {});
order     = {};
docCounts = [];
valLists  = {};
for k = 1:numel(epochSources)
    seenHere = {};
    for j = 1:numel(epochSources{k})
        s = epochSources{k}{j};
        idx = find(strcmp(order, s), 1);
        if isempty(idx)
            order{end+1}     = s;    %#ok<AGROW>
            docCounts(end+1) = 0;    %#ok<AGROW>
            valLists{end+1}  = {};   %#ok<AGROW>
            idx = numel(order);
        end
        if ~any(strcmp(seenHere, s))
            docCounts(idx) = docCounts(idx) + 1;
            seenHere{end+1} = s; %#ok<AGROW>
        end
        valLists{idx}{end+1} = epochValues{k}{j};
    end
end
for k = 1:numel(order)
    rowsOut(end+1) = struct('source', order{k}, ...
        'documents', docCounts(k), ...
        'distinct_strings', numel(unique(valLists{k}))); %#ok<AGROW>
end
end

% ===================== #2 "measure first" instrument ===================

function report = measureIngestionProbemap(report, rows, bodies, n)
%MEASUREINGESTIONPROBEMAP #2 "measure first" (team, 2026-08-20). REPORT-ONLY.
%
%   Fills the `probemap_*`, `recording_obs_*` and `overlap_*` fields of REPORT
%   and CHANGES NOTHING ELSE. It mints no document, folds nothing and stamps no
%   edge -- it reads the snapshots `rows` / `bodies` this pass already took of
%   the incoming batch and counts. Same stance as `pairs_minus_strings`: an
%   observation, not a conversion. The two numbers it produces are the inputs to
%   the `epochfiles_ingested.epochprobemap` decomposition decision (#60 option B,
%   still open), so they are gathered on the next corpus run BEFORE the fold is
%   designed rather than after.
%
%   ---------------------------------------------------------------------
%   MEASUREMENT 1 -- PROBES-PER-EPOCH (the fold's 1 -> N fan-out)
%   ---------------------------------------------------------------------
%   `epochfiles_ingested` is a guarded PASSTHROUGH (+migrators_j/epochfiles_ingested.m),
%   so it reaches this batch as a did_v1 body whose block `epochfiles_ingested`
%   carries `{epoch_id, epochprobemap, files}`. `epochprobemap` is the char
%   serialize() of an ndi.epoch.epochprobemap_daqsystem array. CONFIRMED from the
%   writer, NDI origin/main src/ndi/+ndi/+epoch/epochprobemap_daqsystem.m
%   serialize() (:136-168):
%
%       s = '';                              % header line, then one line/probe
%       fn = {'name','reference','type','devicestring','subjectstring'};
%       <join fn by sprintf('\t')>, sprintf('\n')      % HEADER, tab-delimited
%       for each probe:  <join the 5 field values by '\t'>, sprintf('\n')
%
%   so the shape is a HEADER line `name<TAB>reference<TAB>type<TAB>devicestring
%   <TAB>subjectstring` then ONE '\n'-terminated line per probe. `reference` is
%   int2str'd; every other column is the raw string. The PROBE-ROW COUNT is the
%   data-line count (all lines after the header). Note an EMPTY probemap object
%   still serialises to the header line alone -- a non-empty string with ZERO
%   data rows -- which is why `probemap_docs_zero_rows` is counted apart from
%   `probemap_empty` (an absent / '' field).
%
%   PARSED DEFENSIVELY. carryProbeMap (+migrators_j/syncrule_mapping.m:194-253)
%   records that the field is USUALLY a char but CAN be a struct, and the
%   template default is '' -- so `probemap_empty`, `probemap_struct_shape` and
%   `probemap_char_shape` partition the seen documents, and only the char shape
%   is parsed for rows (a struct cannot be counted without the writer's
%   serialize(), and guessing would be the distance_metadata wrong-shape bug).
%   `probemap_unrecognized_header` flags a char whose first line is NOT the
%   5-column header the writer always emits; on that anomaly every non-empty line
%   is counted as a probe row rather than silently dropping a real one.
%
%   ---------------------------------------------------------------------
%   MEASUREMENT 2 -- #30-OBSERVATION OVERLAP: WHAT IS AND IS NOT COMPUTABLE HERE
%   ---------------------------------------------------------------------
%   The decision is "mint NEW per-epoch observations from the probemap" vs
%   "attach the probemap's attribution to the #30 recording-observations that
%   already exist". The literal question -- would a per-epoch probemap
%   observation DUPLICATE a #30 observation of the same (subject, EPOCH) -- has a
%   structural answer that this instrument makes explicit rather than assumes:
%
%     A #30 recording-observation (+migrators_j/private/jRecordingObservation.m,
%     driven from +migrators_j/element.m:144-148) is emitted ONE PER ELEMENT with
%     a SESSION 'during' anchor -- jSessionAnchor(preBody,'during'), a
%     `relative_time_reference` whose referent is the session entity (it was a
%     `session_relative_reference` before #73, folded later by
%     resolveSessionAnchors; nothing mints that class now) -- NEVER an epoch
%     anchor. Its own header says so: "one observation per element is emitted,
%     with the shared session 'during' anchor -- coarse but true. Per-epoch
%     observations are the second pass".
%     (Since 2026-10-21 pass 1 emits no such observation at all: the per-epoch
%     recording observations are minted after this pass by
%     resolveEpochProbemap; testEpochProbemapMeasurement pins that.)
%
%   So `recording_obs_epoch_scoped` is expected 0 -- there is NO per-epoch #30
%   observation for a per-epoch probemap observation to duplicate -- and that 0
%   is MEASURED (by resolving each observation's `time_reference_1` to the class
%   of the document it points at) rather than asserted, so a future epoch-scoped
%   observation would move it. The `recording_obs_*` block is the fully reliable
%   half: it needs no name join, only edge resolution within the batch.
%
%   WHAT IS COMPUTABLE at the (session, SUBJECT) level, and how reliably: for
%   each (session, subjectstring) the probemap attributes, does a #30
%   recording-observation already exist on that subject in that session? The join
%   is subjectstring (probemap column 5, a v1 subject local identifier) ->
%   migrated `subject` document (matched on `subject.local_identifier`) ->
%   `subject_id` edge of a #30 observation. That join's RELIABILITY is itself
%   reported -- `probemap_subject_strings_matched` / `_unmatched` is its
%   denominator -- so an unreliable match on real data is a visible number, never
%   a silent 0. `_covered` / `_uncovered` are the (session, subject) overlap over
%   the MATCHED strings only.
%
%   WHAT IS NOT COMPUTABLE HERE, stated so the gap has a shape: the true
%   per-(subject, EPOCH) overlap, because #30 carries no epoch to compare the
%   probemap's epoch against. It is not a stage limitation this hook could fix by
%   moving -- no DID-side pass emits an epoch-scoped recording-observation today
%   (that is the deferred #30 second pass) -- so the epoch-level overlap is 0
%   everywhere by construction, which `recording_obs_epoch_scoped` records.
%
%   `overlap_vacuous` is TRUE when the batch holds no epochfiles_ingested
%   document OR no #30 observation, so an all-zero overlap block cannot be read
%   as "measured and empty" when it is "nothing to compare".

report.probemap_documents_seen = 0;   % re-assigned below; declared for clarity

% ---- pre-pass: index classes, subjects and #30 observations --------------
% id -> class name (resolving a time_reference edge to its target's class), and
% subject document local_identifier <-> id (the probemap join key). Built from
% the same `rows` / `bodies` snapshots, so nothing is read twice off a document.
classById        = containers.Map('KeyType', 'char', 'ValueType', 'char');
bodyById         = containers.Map('KeyType', 'char', 'ValueType', 'any');
subjectLocalById = containers.Map('KeyType', 'char', 'ValueType', 'char');
subjectIdByLocal = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:n
    id = rows(k).doc_id;
    cn = rows(k).class_name;
    if isempty(id); continue; end
    if ~isempty(cn) && ~isKey(classById, id); classById(id) = cn; end
    if ~isKey(bodyById, id) && isstruct(bodies{k}); bodyById(id) = bodies{k}; end
    subjBlock = '';
    if isstruct(bodies{k}) && isfield(bodies{k}, 'subject') && isstruct(bodies{k}.subject)
        subjBlock = 'subject';                       % pre-#73
    elseif ~isempty(did2.document.blockOf(bodies{k}, 'entity'))
        subjBlock = 'entity';                        % did-schema #88, either layout
    end
    if ~isempty(subjBlock)
        lid = charField(did2.document.blockOf(bodies{k}, subjBlock), {'local_identifier'});
        if ~isempty(lid)
            if ~isKey(subjectLocalById, id);  subjectLocalById(id) = lid; end
            if ~isKey(subjectIdByLocal, lid); subjectIdByLocal(lid) = id; end
        end
    end
end

% (session, subject-local-id) -> a #30 recording-observation covers it. The
% marker is the assembler's OWN base.name stamp, set at exactly one site
% (jRecordingObservation.m: obs.base.name = 'migrated_recording_observation'),
% so it needs no modality-class list to maintain and is precisely the set the
% overlap question is about.
coveredSubjectSession = containers.Map('KeyType', 'char', 'ValueType', 'logical');
recSeen = 0; recSession = 0; recEpoch = 0; recUnresolved = 0;
for k = 1:n
    if ~isRecordingObservation(bodies{k}); continue; end
    recSeen = recSeen + 1;
    trId = depValueOf(bodies{k}, 'time_reference_1');
    if isempty(trId); trId = depValueOf(bodies{k}, 'time_reference_id'); end
    % The session anchor is a `relative_time_reference` whose referent is the
    % session entity (jSessionAnchor; the pre-#73 `session_relative_reference`
    % and `session_bounded_reference` classes no longer exist and nothing mints
    % them). Anything not epoch-scoped is session-scoped, so it needs no
    % class-name test of its own.
    if isempty(trId) || ~isKey(classById, trId)
        recUnresolved = recUnresolved + 1;
    elseif isKey(bodyById, trId) ...
            && referenceIsEpochScoped(bodyById(trId), classById)
        recEpoch = recEpoch + 1;
    else
        % the session anchor, an absolute reference, or a relative reference
        % anchored to anything but an epoch -- none is epoch-scoped.
        recSession = recSession + 1;
    end
    subjId = depValueOf(bodies{k}, 'subject_id');
    if isempty(subjId); subjId = depValueOf(bodies{k}, 'entity_id'); end
    if isempty(subjId) || ~isKey(subjectLocalById, subjId); continue; end
    coveredSubjectSession(pairKey(rows(k).session_id, ...
        subjectLocalById(subjId))) = true;
end
report.recording_obs_seen              = recSeen;
report.recording_obs_session_scoped    = recSession;
report.recording_obs_epoch_scoped      = recEpoch;
report.recording_obs_anchor_unresolved = recUnresolved;

% ---- the probemap loop ---------------------------------------------------
countTally          = containers.Map('KeyType', 'double', 'ValueType', 'double');
distinctSubjStrings = containers.Map('KeyType', 'char',   'ValueType', 'logical');
coveredPairs        = containers.Map('KeyType', 'char',   'ValueType', 'logical');
uncoveredPairs      = containers.Map('KeyType', 'char',   'ValueType', 'logical');
docsSeen = 0; nonEmpty = 0; emptyN = 0; charN = 0; nonCharN = 0;
unrecHeader = 0; rowsTotal = 0; docsWithRows = 0; docsZeroRows = 0;
rowMin = Inf; rowMax = 0; attributions = 0;
for k = 1:n
    if ~strcmp(rows(k).class_name, 'epochfiles_ingested'); continue; end
    docsSeen = docsSeen + 1;
    pm = probemapField(bodies{k});
    if isempty(pm)
        emptyN = emptyN + 1;
        continue;
    end
    nonEmpty = nonEmpty + 1;
    if ~(ischar(pm) || (isstring(pm) && isscalar(pm)))
        % a struct (the shape carryProbeMap notes) or any other non-char value.
        % Not parseable for rows without the writer's serialize(); counted apart
        % rather than guessed at.
        nonCharN = nonCharN + 1;
        continue;
    end
    charN = charN + 1;
    [nrows, subjStrings, recognized] = parseProbemap(char(pm));
    if ~recognized; unrecHeader = unrecHeader + 1; end
    rowsTotal = rowsTotal + nrows;
    if nrows == 0
        docsZeroRows = docsZeroRows + 1;
    else
        docsWithRows = docsWithRows + 1;
        if nrows < rowMin; rowMin = nrows; end
        if nrows > rowMax; rowMax = nrows; end
    end
    if isKey(countTally, nrows)
        countTally(nrows) = countTally(nrows) + 1;
    else
        countTally(nrows) = 1;
    end
    % (session, subject) overlap. Distinct subjectstrings PER DOCUMENT feed the
    % attribution count; matched/covered are resolved against the pre-pass maps.
    sess = rows(k).session_id;
    perDocSeen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
    for s = 1:numel(subjStrings)
        ss = subjStrings{s};
        if isempty(ss); continue; end
        if ~isKey(perDocSeen, ss)
            perDocSeen(ss) = true;
            attributions = attributions + 1;
        end
        distinctSubjStrings(ss) = true;
        if ~isempty(sess) && isKey(subjectIdByLocal, ss)
            pk = pairKey(sess, ss);
            if isKey(coveredSubjectSession, pk)
                coveredPairs(pk) = true;
            else
                uncoveredPairs(pk) = true;
            end
        end
    end
end

report.probemap_documents_seen      = docsSeen;
report.probemap_vacuous             = (docsSeen == 0);
report.probemap_nonempty            = nonEmpty;
report.probemap_empty               = emptyN;
report.probemap_char_shape          = charN;
report.probemap_struct_shape        = nonCharN;
report.probemap_unrecognized_header = unrecHeader;
report.probemap_probe_rows_total    = rowsTotal;
report.probemap_docs_with_rows      = docsWithRows;
report.probemap_docs_zero_rows      = docsZeroRows;
if isfinite(rowMin)
    report.probemap_probe_rows_min = rowMin;
else
    report.probemap_probe_rows_min = 0;   % no document carried a probe row
end
report.probemap_probe_rows_max      = rowMax;
report.probemap_rows_by_count       = tallyToStruct(countTally);

report.probemap_subject_attributions     = attributions;
nDistinct = double(distinctSubjStrings.Count);
report.probemap_distinct_subject_strings = nDistinct;
matched = 0;
ssKeys = distinctSubjStrings.keys;
for i = 1:numel(ssKeys)
    if isKey(subjectIdByLocal, ssKeys{i}); matched = matched + 1; end
end
report.probemap_subject_strings_matched   = matched;
report.probemap_subject_strings_unmatched = nDistinct - matched;
report.probemap_epoch_subject_covered     = double(coveredPairs.Count);
report.probemap_epoch_subject_uncovered   = double(uncoveredPairs.Count);
report.overlap_vacuous = (docsSeen == 0) || (recSeen == 0);
end

function v = probemapField(body)
%PROBEMAPFIELD The raw `epochprobemap` value off a migrated epochfiles_ingested
%   body, [] when the block or field is absent or the value is empty ('').
%   Snake-first with a camelCase fallback, per the standing nested-read rule.
v = [];
if ~isstruct(body) || ~isfield(body, 'epochfiles_ingested') ...
        || ~isstruct(body.epochfiles_ingested) ...
        || ~isscalar(body.epochfiles_ingested)
    return;
end
blk = body.epochfiles_ingested;
for name = {'epochprobemap', 'epochProbeMap'}
    f = name{1};
    if isfield(blk, f) && ~isempty(blk.(f))
        v = blk.(f);
        return;
    end
end
end

function [nrows, subjStrings, recognized] = parseProbemap(s)
%PARSEPROBEMAP Probe-row count + per-row subjectstring of a serialize() char.
%   The writer (NDI epochprobemap_daqsystem.serialize) emits a 5-column
%   tab-delimited HEADER line then one '\n'-terminated line per probe. Returns
%   NROWS (data-line count), SUBJSTRINGS (column 5 of each data line) and
%   RECOGNIZED (was the first line the expected header). On an unrecognised
%   header every non-empty line is counted as a probe row, so a real row is
%   never dropped to a mis-detected header; the anomaly is flagged instead.
nrows = 0;
subjStrings = {};
recognized = false;
s = char(s);
tab = sprintf('\t');
nl  = sprintf('\n');
% CollapseDelimiters false so an empty column keeps its position; the trailing
% '\n' after every line is stripped by the non-empty filter below.
lines = strsplit(s, nl, 'CollapseDelimiters', false);
keep = {};
for i = 1:numel(lines)
    if ~isempty(strtrim(lines{i})); keep{end+1} = lines{i}; end %#ok<AGROW>
end
if isempty(keep); return; end
expected = {'name', 'reference', 'type', 'devicestring', 'subjectstring'};
hfields = strsplit(keep{1}, tab, 'CollapseDelimiters', false);
recognized = numel(hfields) == numel(expected) ...
    && all(cellfun(@(a, b) strcmpi(strtrim(a), b), hfields, expected));
if recognized
    dataLines = keep(2:end);
else
    dataLines = keep;
end
nrows = numel(dataLines);
subjStrings = cell(1, nrows);
for i = 1:nrows
    cols = strsplit(dataLines{i}, tab, 'CollapseDelimiters', false);
    if numel(cols) >= 5
        subjStrings{i} = strtrim(cols{5});
    else
        subjStrings{i} = '';
    end
end
end

function tf = isRecordingObservation(body)
%ISRECORDINGOBSERVATION True for a #30 observation, by its assembler's own stamp.
%   On did-schema #88 there is no base.name to stamp (#73 item 54), so the
%   observation is recognised by its SHAPE, which only jRecordingObservation
%   produces: an `observation` of a recording value kind, naming an
%   instrument_id, and carrying NO value (the samples live in the recording,
%   not on the statement).
tf = false;
if ~isstruct(body) || ~isfield(body, 'document_class')
    return;
end
if ~strcmp(char(body.document_class.class_name), 'observation')
    return;
end
hasInstrument = false;
if isfield(body, 'depends_on') && isstruct(body.depends_on)
    hasInstrument = any(strcmp({body.depends_on.name}, 'instrument_id'));
end
if ~hasInstrument
    return;
end
kinds = {'voltage', 'current', 'time', 'acceleration', 'temperature', 'intensity'};
% a (flat) v2 document: the kind is in the class chain, and its cell is
% written only when the value is inline ([the one-kind-cell rule], Jess
% Haley, 2026-12-03)
for k = 1:numel(kinds)
    if ~isempty(did2.document.blockOf(body, kinds{k}))
        tf = isempty(did2.schema.cache.shared().valueCellIn(body));
        return;
    end
end
end

function tf = referenceIsEpochScoped(refBody, classById)
%REFERENCEISEPOCHSCOPED True when a reference document's referent
%   (`referent_id`, or the pre-#88 `relative_to`) names an `epoch`.
tf = false;
if ~isstruct(refBody); return; end
target = depValueOf(refBody, 'relative_to');
if isempty(target); target = depValueOf(refBody, 'referent_id'); end
if isempty(target); return; end
tf = isKey(classById, target) && strcmp(classById(target), 'epoch');
end

function s = tallyToStruct(m)
%TALLYTOSTRUCT A containers.Map(probe_rows -> documents) as a sorted struct array.
s = struct('probe_rows', {}, 'documents', {});
if m.Count == 0; return; end
ks = sort(cell2mat(m.keys));
for i = 1:numel(ks)
    s(end+1) = struct('probe_rows', ks(i), 'documents', m(ks(i))); %#ok<AGROW>
end
end

function v = depValueOf(b, name)
%DEPVALUEOF The value of one depends_on entry on a body STRUCT, '' when absent
%   OR present-and-empty. Tolerant of both key spellings, same precedence as
%   +did2/+validate/references.m.
v = '';
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
deps = b.depends_on;
if iscell(deps)
    items = deps(:)';
elseif isstruct(deps)
    items = num2cell(deps(:)');
else
    return;
end
for k = 1:numel(items)
    d = items{k};
    if ~isstruct(d) || ~isfield(d, 'name') || ~strcmp(char(d.name), name)
        continue;
    end
    for key = {'document_id', 'value', 'id'}
        if isfield(d, key{1})
            x = d.(key{1});
            if (ischar(x) || isstring(x)) && ~isempty(char(x)); v = char(x); end
        end
        if ~isempty(v); return; end
    end
    return;
end
end

function v = charField(s, names)
v = '';
for k = 1:numel(names)
    if ~isfield(s, names{k}); continue; end
    x = s.(names{k});
    if (ischar(x) || isstring(x)) && ~isempty(char(x)); v = char(x); return; end
end
end

function v = baseField(b, name)
% the root's field NAME of a body: its id in either layout (did2.document.idOf:
% `id` flat, `base.id` on a did_v1 body), and, on a FLAT v2 body, the creation
% timestamp at its top level; '' otherwise. A flat document has no other root
% field ('session_id', 'datestamp', 'name' are not root fields there), and a
% v2 body is flat ([no nested v2 governs stored documents], Jess Haley,
% 2026-12-15; did-schema#569)
if strcmp(name, 'id') && ~isempty(did2.document.idOf(b))
    v = did2.document.idOf(b);
    return;
end
v = '';
if isFlatBody(b) && strcmp(name, 'creation_timestamp')
    % both names: [document_creation_timestamp] renames it (siblings first)
    for f = {'creation_timestamp', 'document_creation_timestamp'}
        if isfield(b, f{1}) && ~isempty(b.(f{1}))
            x = b.(f{1});
            if ischar(x) || isstring(x); v = char(x); end
            break;
        end
    end
end
end

function tf = isFlatBody(b)
% a FLAT v2 document: top-level `id` and no `base` block, the shape
% did2.document.idOf reads as flat (did-schema #414, [flat document layout is
% the target], Jess Haley, 2026-11-30). Every did_v1 document, and every v2
% document while did-schema has no "layout": "flat", is nested.
% serves carried did_v1 documents (did-schema#556): the flat test; a nested body here is a did_v1 one (creationTime reads its base.datestamp)
tf = isstruct(b) && isscalar(b) && ~isfield(b, 'base') && isfield(b, 'id');
end

function b = setDep(b, name, value)
%SETDEP Add or overwrite one depends_on entry on a body STRUCT.
%   The pipeline uses two spellings at different stages -- a body that has been
%   through universalRenames carries `document_id`, one a migrator built carries
%   `value` -- and +did2/+validate/references.m reads either. So an EXISTING
%   entry is updated in whichever keys it already has, and a NEW entry is given
%   the same key set as its neighbours (a struct array cannot hold two field
%   sets). On an empty `depends_on` the shape is `value`, matching the minted
%   bodies in ndi.migrate.internal.pathSPromotion, which is the proven path
%   through the v1_to_v2 re-fold.
entry = struct('name', name, 'value', value);
if ~isfield(b, 'depends_on') || isempty(b.depends_on)
    b.depends_on = entry;
    return;
end
deps = b.depends_on;
if iscell(deps)
    for k = 1:numel(deps)
        if isstruct(deps{k}) && isfield(deps{k}, 'name') ...
                && strcmp(char(deps{k}.name), name)
            deps{k} = entry; b.depends_on = deps; return;
        end
    end
    deps{end+1} = entry;
    b.depends_on = deps;
    return;
end
for k = 1:numel(deps)
    if isfield(deps(k), 'name') && strcmp(char(deps(k).name), name)
        if isfield(deps, 'value');       deps(k).value = value; end
        if isfield(deps, 'document_id'); deps(k).document_id = value; end
        b.depends_on = deps;
        return;
    end
end
% Append: the existing array's field set decides which keys the new entry may
% carry, because a struct array cannot hold two different field sets.
fn = fieldnames(deps);
newEntry = struct();
for k = 1:numel(fn)
    switch fn{k}
        case 'name';        newEntry.name = name;
        case 'value';       newEntry.value = value;
        case 'document_id'; newEntry.document_id = value;
        otherwise;          newEntry.(fn{k}) = '';
    end
end
if ~isfield(newEntry, 'name'); newEntry.name = name; end
b.depends_on = [deps(:)', newEntry];
end

function b = addDep(b, name, value)
%ADDDEP Append a depends_on entry NAME -> VALUE (an edge declared `multiple`
%   repeats its name), in the shape the entries already have.
if ~isfield(b, 'depends_on') || isempty(b.depends_on)
    b.depends_on = struct('name', name, 'document_id', value);
    return;
end
deps = b.depends_on;
if iscell(deps)
    deps{end+1} = struct('name', name, 'document_id', value);
    b.depends_on = deps;
    return;
end
fn = fieldnames(deps);
e = struct();
for k = 1:numel(fn)
    switch fn{k}
        case 'name';        e.name = name;
        case 'value';       e.value = value;
        case 'document_id'; e.document_id = value;
        otherwise;          e.(fn{k}) = '';
    end
end
b.depends_on = [reshape(deps, 1, []), e];
end

function summary = recountSummary(result)
%RECOUNTSUMMARY Same contract as resolveDatasetEntities' local copy.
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

function entries = acquisitionEpochClocks(body)
%ACQUISITIONEPOCHCLOCKS The `clocks` struct array, as a cell of {name,t0,t1}.
%
%   The block is REQUIRED on acquisition_epoch and its three sub-fields are all
%   mustBeNonEmpty, so a valid document always has them -- but this pass runs
%   over a batch that may include bodies from a partial or re-run migration, so
%   the shape is READ rather than assumed. A missing block yields {}, which the
%   caller counts as `refused_no_clocks` rather than treating as zero clocks.
%
%   NOT snake_case-fallback'd: `clocks` is an IMMEDIATE field of the property
%   block, so universalRenames has already normalised it. The camelCase fallback
%   rule applies one level down, which is why did2.convert.epochClockReferences needs it for
%   `epochtable.epochclock` and this does not.
%
%   EITHER SHAPE ([retired classes leave V2]): the records are read by
%   did2.convert.elementEpochClockRecords, from a v1 element_epoch's
%   epoch_clock / t0_t1 or from an acquisition_epoch's `clocks`.
entries = {};
c = did2.convert.elementEpochClockRecords(body);
if ~isstruct(c); return; end
for k = 1:numel(c)
    e = struct('name', '', 't0', NaN, 't1', NaN);
    if isfield(c(k), 'name'); e.name = char(c(k).name); end
    if isfield(c(k), 't0') && isscalar(c(k).t0); e.t0 = double(c(k).t0); end
    if isfield(c(k), 't1') && isscalar(c(k).t1); e.t1 = double(c(k).t1); end
    entries{end+1} = e; %#ok<AGROW>
end
end

function [refs, stats] = epochExtentReferences(entries, sessionDocumentId, ...
    sessionId, datestamp, epochId)
% sessionDocumentId: the caller's guard, and the referent of an untied
% extent (no owner in the time model). epochId: the epoch the extents are of
% (the time model's frame and origin).
%EPOCHEXTENTREFERENCES One `relative_time_reference` per DISTINCT (clock,
%   acquisition system) of an epoch.
%
%   [device clocks on one epoch] (Jess Haley, 2026-10-26): each reference's
%   `referent_id` is the ACQUISITION SYSTEM whose clock it is (entries{k}.system,
%   tied by the caller), no longer the session; since [a rig's clock belongs to
%   its device] (Jess Haley, 2026-11-19) the caller ties it to the system's
%   DEVICE entity (clockOwnerOf), so entries{k}.system is the device's id; the epoch HOLDS the references
%   (`time_reference_id`), as under #60 option A. Uniqueness is by clock AND
%   referent: two systems' dev_local_time are two references.
%
%   `relation` IS OMITTED: it carries the qualitative Allen relation used when
%   there is NO metric offset, and here the offsets are the content.
%
%   NO TIMES => NO REFERENCE. A clock with no finite t0/t1, or the `no_time`
%   sentinel, produces nothing rather than a NaN-valued document.
%
%   TWO SOURCES DISAGREEING about one system's clock is malformed: the first
%   reading stands and the second source is CARRIED (stats.carried lists its
%   document id; [device clocks on one epoch] (4)).
refs = {};
stats = struct('no_time', 0, 'duplicate', 0, 'conflicting', 0, 'carried', {{}}, ...
    'dev_global_time', 0);
seen = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(entries)
    e = entries{k};
    if isempty(e.name) || strcmp(e.name, 'no_time') ...
            || ~isfinite(e.t0) || ~isfinite(e.t1)
        stats.no_time = stats.no_time + 1;
        continue;
    end
    sk = [e.name char(0) e.system];
    if isKey(seen, sk)
        prior = seen(sk);
        if prior.t0 ~= e.t0 || prior.t1 ~= e.t1
            stats.conflicting = stats.conflicting + 1;
            stats.carried{end+1} = e.source;
        else
            stats.duplicate = stats.duplicate + 1;
        end
        continue;
    end
    seen(sk) = e;
    % THE TIME MODEL (did-schema #306): the epoch's time on this clock,
    % origin and frame the epoch, owner the device (none for an untied
    % extent, whose referent is the session document)
    owner = e.system;
    if strcmp(owner, sessionDocumentId); owner = ''; end
    folded = did2.convert.mintId(['epoch clock ' e.name ' on ' char(e.system)], char(e.source));
    [ref, why] = did2.convert.epochTime(epochId, e.name, e.t0, e.t1, 'Owner', owner, ...
        'SessionId', sessionId, 'CreationTimestamp', datestamp, 'FoldedId', folded);
    if strcmp(why, 'dev_global_time')
        % [dev_global_time unit is measured]: the epoch's source is
        % carried as v1 until the clock's unit is measured
        stats.dev_global_time = stats.dev_global_time + 1;
        stats.carried{end+1} = e.source;
        continue;
    end
    if isempty(ref)
        stats.no_time = stats.no_time + 1;
        continue;
    end
    refs{end+1} = ref; %#ok<AGROW>
end
end

function idx = deviceClockIndex(bodies, rows, n, result)
%DEVICECLOCKINDEX What ties an acquisition_epoch to its acquisition system
%   ([device clocks on one epoch]): acquisition systems by (session, name);
%   entity local_identifiers by id; `derived_from` parents by child; and the
%   probemap rows (probe local_identifier, device name) of every v1
%   epochfiles_ingested by (session, epoch string).
idx = struct();
idx.systems = containers.Map('KeyType', 'char', 'ValueType', 'any');
idx.lidOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
idx.parentOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
idx.probemap = containers.Map('KeyType', 'char', 'ValueType', 'any');
idx.navOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
idx.manifests = containers.Map('KeyType', 'char', 'ValueType', 'char');
idx.deviceOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
% a stated rig's v1 daqsystem class (did2.convert.statedRigRows system_class):
% read for the endpoint check only, never written ([tenets T21 and T22])
idx.classOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:n
    b = bodies{k};
    if ~isstruct(b); continue; end
    cn = '';
    if isfield(b, 'document_class') && isfield(b.document_class, 'class_name')
        cn = char(b.document_class.class_name);
    end
    id = rows(k).doc_id;
    sid = rows(k).session_id;
    switch cn
        case 'entity'
            e = did2.document.blockOf(b, 'entity');   % either layout
            if ~isempty(e) && ~isempty(id)
                lid = charField(e, {'local_identifier'});
                if ~isempty(lid); idx.lidOf(id) = lid; end
            end
        case 'directed_relation'
            r = [];
            dr = did2.document.blockOf(b, 'directed_relation');   % either layout
            if ~isempty(dr) && isfield(dr, 'relation')
                r = dr.relation;
            end
            if ~isempty(r) && did2.build.isVocabulary(r, 'relation', 'derived_from')
                ch = depValueOf(b, 'child_id');
                if ~isempty(ch) && ~isKey(idx.parentOf, ch)
                    idx.parentOf(ch) = depValueOf(b, 'parent_id');
                end
            end
        case 'epochfiles_ingested'
            if ~isfield(b, 'epochfiles_ingested') || ~isstruct(b.epochfiles_ingested)
                continue;
            end
            es = charField(b.epochfiles_ingested, {'epoch_id'});
            pm = charField(b.epochfiles_ingested, {'epochprobemap'});
            if isempty(es) || isempty(pm); continue; end
            key = pairKey(sid, es);
            nav = depValueOf(b, 'filenavigator_id');
            if ~isempty(nav); idx.manifests([key char(0) nav]) = pm; end
            got = probemapDevices(pm);
            if isKey(idx.probemap, key)
                idx.probemap(key) = [idx.probemap(key), got];
            else
                idx.probemap(key) = got;
            end
    end
end
% once rigs are stated, each converted rig stands in for its configuration:
% its device is the system (its id is the v1 daqsystem's), named by the rig
% name, reading its v1 navigator (did2.convert.statedRigRows; [DAQ setup is
% statements about the rig], [rig v1 ids go to their assertions], Jess Haley,
% 2026-12-10/11)
for r = reshape(did2.convert.statedRigRows(result, {}), 1, [])
    id = r.device_id;
    if ~isempty(r.navigator_id); idx.navOf(id) = r.navigator_id; end
    if isfield(r, 'system_class') && ~isempty(r.system_class); idx.classOf(id) = r.system_class; end
    idx.deviceOf(id) = id;
    key = pairKey(r.session_id, r.name);
    if isKey(idx.systems, key)
        idx.systems(key) = unique([idx.systems(key), {id}]);
    else
        idx.systems(key) = {id};
    end
end
end

function rowsOut = probemapDevices(pm)
%PROBEMAPDEVICES {probe local_identifier, device name} per row of a v1
%   epochprobemap (tab-separated, header `name reference type devicestring
%   subjectstring`). The local_identifier is +migrators_j/element.m's,
%   did2.convert.elementHandle: 'name | reference', or the name alone
%   ([element local identifier is name and reference], Jess Haley,
%   2026-10-26; written beside the entity's `name` since [element name and
%   reference stored apart], 2026-10-29); a row that cannot be written
%   matches no element (element.m carries such an element). The device is the
%   devicestring before ':'.
rowsOut = {};
lines = regexp(char(pm), '\r?\n', 'split');
if isempty(lines); return; end
hdr = strtrim(strsplit(lines{1}, sprintf('\t')));
iName = find(strcmp(hdr, 'name'), 1);
iRef = find(strcmp(hdr, 'reference'), 1);
iDev = find(strcmp(hdr, 'devicestring'), 1);
if isempty(iName) || isempty(iDev); return; end
for i = 2:numel(lines)
    if isempty(strtrim(lines{i})); continue; end
    c = strsplit(lines{i}, sprintf('\t'));
    if numel(c) < max([iName, iDev, iRef]); continue; end
    nm = strtrim(c{iName});
    ref = '';
    if ~isempty(iRef)
        ref = strtrim(c{iRef});
    end
    if ~isempty(regexp(ref, '^-?\d+$', 'once'))
        ref = str2double(ref);   % the int2str text, written back as element.m does
    end
    lid = did2.convert.elementHandle(nm, ref);
    if isempty(lid); continue; end
    dev = strtrim(c{iDev});
    colon = find(dev == ':', 1);
    if ~isempty(colon); dev = strtrim(dev(1:colon-1)); end
    if isempty(dev); continue; end
    rowsOut{end+1} = struct('lid', lid, 'device', dev); %#ok<AGROW>
end
end

function owner = clockOwnerOf(idx, sysId)
%CLOCKOWNEROF What a rig's clock is the clock of: the rig's device entity, the
%   `device_id` of the acquisition_system SYSID (Decided by Jess Haley,
%   2026-11-19 [a rig's clock belongs to its device], did-schema
%   docs/plans/did_v2_standing_wiring_plan.md), or '' when the system names
%   no device: no fallback to SYSID ([unnamed rig is malformed], Jess Haley,
%   2026-11-26; the callers refuse).
owner = '';
if ~isempty(sysId) && isKey(idx.deviceOf, sysId)
    owner = idx.deviceOf(sysId);
end
end

function sysId = extentSystemOf(body, sessionId, epochString, idx)
%EXTENTSYSTEMOF The id of the ONE acquisition system whose clock an
%   acquisition_epoch's extent is, or '' when it cannot be tied to exactly one:
%   its element and the element's `derived_from` ancestors (a neuron -> its
%   probe) are matched by local_identifier to the probemap rows of the same
%   (session, epoch); the rows must name one device, and that device one
%   acquisition_system of the session.
sysId = '';
key = pairKey(sessionId, epochString);
if ~isKey(idx.probemap, key); return; end
pmRows = idx.probemap(key);
lids = {};
id = depValueOf(body, 'element_id');
for hop = 1:16
    if isempty(id); break; end
    if isKey(idx.lidOf, id); lids{end+1} = idx.lidOf(id); end %#ok<AGROW>
    if ~isKey(idx.parentOf, id); break; end
    id = idx.parentOf(id);
end
if isempty(lids); return; end
devices = {};
for r = 1:numel(pmRows)
    if any(strcmp(pmRows{r}.lid, lids))
        devices{end+1} = pmRows{r}.device; %#ok<AGROW>
    end
end
devices = unique(devices);
if numel(devices) ~= 1; return; end
sk = pairKey(sessionId, devices{1});
if ~isKey(idx.systems, sk); return; end
ids = unique(idx.systems(sk));
if numel(ids) ~= 1; return; end
sysId = ids{1};
end

function ts = creationTime(body)
%CREATIONTIME The document's creation time, EITHER VINTAGE.
%   A flat v2 document keeps it at its top level, `creation_timestamp`; a v1
%   document (carried, or handed on unchanged as v1 wrote it) keeps it as
%   `base.datestamp`. Pass 1 renames nothing in a v1 `base` any more (Decided
%   by Jess Haley, 2026-12-16 [unchanged passthroughs are v1 as written];
%   did-schema#569), so no body reaching this file has a
%   `base.creation_timestamp`.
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
if isFlatBody(body)
    % flat (did-schema #414): base's creation_timestamp is at the top level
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
% a did_v1 document: carried, or handed on unchanged ([unchanged
% passthroughs are v1 as written])
if isfield(body.base, 'datestamp') && ~isempty(body.base.datestamp)
    ts = body.base.datestamp;
end
end

function b = lendSessionIdField(b)
%LENDSESSIONIDFIELD Put `base.session_id` back on a migrated body a migrator re-reads.
%   This pass re-runs a per-document migrator on a body that has ALREADY been
%   through did2.convert.v1_to_v2. On a schema where `session_id` is an edge
%   (did-schema V_eta_relation_inheritance_plan.md, 2026-10-20) that body
%   carries the edge and no field, while every migrator reads the did_v1 field
%   -- so without this the bodies it emits would name no session and quarantine
%   on the required edge. The field is lent from the edge; v1_to_v2's outbound
%   pass moves it back onto the edge when the bodies are validated. A body that
%   still has the field (the field shape) is returned unchanged.
arguments
    b (1,1) struct
end

% serves carried did_v1 documents (did-schema#556): lends a v1 body re-run through a v1 migrator the base.session_id field the migrator reads
if ~isfield(b, 'base') || ~isstruct(b.base) || ~isscalar(b.base) ...
        || isfield(b.base, 'session_id')
    return;
end
sid = did2.convert.sessionOf(b);
if ~isempty(sid)
    b.base.session_id = sid;
end
end

function tf = untiedSourcesAgree(held)
%UNTIEDSOURCESAGREE True when every untied source of one epoch agrees with
%   itself (untiedEntriesAgree) and every source states the same clock list,
%   in the same order, with identical t0/t1 as the first ([agreeing untied
%   sources count as one], Jess Haley, 2026-11-12: exact, isequaln; any
%   difference carries all of them). One source reduces to
%   untiedEntriesAgree, which is [untied epochs keep the session anchor].
tf = false;
if isempty(held); return; end
ref = held{1}.entries;
for h = 1:numel(held)
    e = held{h}.entries;
    if ~untiedEntriesAgree(e); return; end
    if h == 1; continue; end
    if numel(e) ~= numel(ref); return; end
    for i = 1:numel(e)
        if ~strcmp(e{i}.name, ref{i}.name) ...
                || ~isequaln([e{i}.t0 e{i}.t1], [ref{i}.t0 ref{i}.t1])
            return;
        end
    end
end
tf = true;
end

function tf = untiedEntriesAgree(entries)
%UNTIEDENTRIESAGREE True when one untied source states no clock twice with
%   different times ([untied epochs keep the session anchor], Jess Haley,
%   2026-10-26: "Extents that ... disagree, still carry it").
tf = true;
seen = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(entries)
    e = entries{k};
    if isKey(seen, e.name)
        p = seen(e.name);
        if ~isequaln(p, [e.t0 e.t1])
            tf = false;
            return;
        end
    else
        seen(e.name) = [e.t0 e.t1];
    end
end
end

function m = passOneCarriedIds(result)
% the v1 ids of the sources pass 1 carried as v1 (result.source_outputs,
% `carried`); empty when the result holds no such record
m = containers.Map('KeyType', 'char', 'ValueType', 'logical');
if ~isfield(result, 'source_outputs') || ~isstruct(result.source_outputs) ...
        || ~isfield(result.source_outputs, 'carried')
    return;
end
for k = 1:numel(result.source_outputs)
    so = result.source_outputs(k);
    if so.carried && ~isempty(so.id)
        m(char(so.id)) = true;
    end
end
end

function tf = isElementEpochSlice(className, docId, passOneCarried)
% an element's slice of an epoch this pass reads: an acquisition_epoch (a batch
% written before [retired classes leave V2]), or a v1 element_epoch pass 1
% handed on, not one it carried
tf = strcmp(className, 'acquisition_epoch') || (strcmp(className, 'element_epoch') ...
    && ~(~isempty(docId) && isKey(passOneCarried, char(docId))));
end

function r = referentOf(ref)
%REFERENTOF What a per-system reference is on: today's `referent_id`, or, in
%   the time model, its `clock_owner_id` ('' for an untied extent).
r = depValueOf(ref, 'referent_id');
if isempty(r)
    r = depValueOf(ref, 'clock_owner_id');
end
end

function [clk, startV, durV] = timeModelExtent(ref)
%TIMEMODELEXTENT A time-model epoch time's v1 clock and reading in v1's units.
clk = ''; startV = NaN; durV = NaN;
tr = did2.document.blockOf(ref, 'time_reference');   % either layout
if isempty(tr) || ~isfield(tr, 'value')
    return;
end
v = tr.value;
if ~isfield(v, 'start') || ~isstruct(v.start); return; end
if isfield(v.start, 'datetime') && ~isempty(v.start.datetime)
    r0 = did2.build.datetimeReading(v.start);
    clk = 'exp_global_time';
    if r0.instant; clk = 'utc'; end
    startV = r0.datenum;
    if isfield(v, 'end') && isstruct(v.('end')) && isfield(v.('end'), 'datetime')
        r1 = did2.build.datetimeReading(v.('end'));
        durV = r1.datenum - r0.datenum;
    end
elseif isfield(v.start, 'seconds') && ~isempty(v.start.seconds)
    clk = 'dev_local_time';
    startV = double(v.start.seconds);
    if isfield(v, 'end') && isstruct(v.('end')) && isfield(v.('end'), 'seconds')
        durV = double(v.('end').seconds) - startV;
    end
end
end
