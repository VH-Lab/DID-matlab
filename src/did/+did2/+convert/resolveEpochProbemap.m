function [result, report] = resolveEpochProbemap(result, options)
%RESOLVEEPOCHPROBEMAP Decompose an ingested epoch's serialized `epochprobemap`
%   into one epoch-scoped observation (direction `observation` + the modality's
%   value-kind mixin) per probe row, retiring #30's
%   coarse session-scoped observation for that same probe.
%
%   The epochprobemap decomposition (DID-schema V_eta_OPEN_WORK.md row #66),
%   ALL THREE INCREMENTS:
%     1  OBSERVATION half: one epoch-scoped observation of the modality per probe
%        row (subject_id, instrument_id, per-epoch 'during' anchor).
%     2  DEVICE half: the row's `devicestring` (`intan1:ai27-28,45;di1-4`)
%        splits into an `acquisition_system_id` edge (device name resolved
%        against `acquisition_system.base.name`) and a structured `channels`
%        field ({type, numbers} per group) on the observation.
%     3  RETIRE: the source `epochfiles_ingested` retires once its probemap
%        has been decomposed off it and every original file it lists is a
%        by-location body of its epoch (retireDecision). Until 2026-12-29 it
%        was renamed to `ingestion_manifest`; no manifest is written since
%        [ingested epochs keep their source files] (Jess Haley, 2026-12-29)
%        and [files belong to the data they hold] (2026-12-27). STIMULATOR rows ALSO
%        decompose as of the 2026-08-21 increment -- one `manipulation` (value kind `term`) each
%        (T3, mkManipulation) -- so only IMAGING rows still ride the string alone.
%
%   ---------------------------------------------------------------------
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   Read by tools/batch_pass_declarations.py and, across the repo boundary, by
%   DID-schema tools/coverage.py, which credits the completion ladder from it.
%   A pass carrying no declaration is an ERROR there, never an empty set.
%
%   `element` is consumed because each per-epoch recording observation (Jess
%   Haley 2026-10-21 [epoch files as data bodies], [spike trains as epoch
%   bodies]) is the observation OF that element: its instrument is the
%   element-entity +migrators_j/element.m kept under the element's own id,
%   found by the probe-map row's name and reference, and the element's
%   `observes` relation is retired here once that observation carries the
%   instrument_id edge. The same documents are also listed under
%   epochfiles_ingested, whose probe-map rows and files they are built from.
%
%   `daqreader_mfdaq_epochdata_ingested` is consumed because its epoch table
%   and files are read here: each clock it states with times becomes the
%   epoch's `time_reference` on that clock (did2.convert.epochClockReferences)
%   and each file a data body (`opaque_body`) of the epoch's recording
%   observation; the archive is then retired (`archive_docs_retired`), or kept
%   whole with a carry row when any of that fails (carry-191).
%
%   BATCH-PASS-CONSUMES: epochfiles_ingested, element_epoch, acquisition_epoch, pyraview, element, daqreader_mfdaq_epochdata_ingested
%   BATCH-PASS-EMITS: epochfiles_ingested -> document: observation+voltage, observation+current, observation+time, observation+acceleration, observation+temperature, manipulation+term, time_reference, opaque_body, observation+intensity, directed_relation, observation+logical, manipulation+voltage
%   BATCH-PASS-EMITS: element_epoch -> document: observation+time, opaque_body, time_reference
%   BATCH-PASS-EMITS: acquisition_epoch -> document: observation+time, opaque_body, time_reference
%   BATCH-PASS-EMITS: pyraview -> nothing: its level bodies (minted by
%       +migrators_j/pyraview through epochMint) are RE-POINTED to the epoch's
%       recording observation and its separate observation retired; nothing
%       new is minted for it here, so crediting it would count epochMint's
%       emission twice.
%   BATCH-PASS-EMITS: element -> document: observation+voltage, observation+current, observation+intensity, observation+acceleration, observation+temperature, observation+time, opaque_body, time_reference
%   BATCH-PASS-EMITS: daqreader_mfdaq_epochdata_ingested -> document: time_reference, opaque_body
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py derives and checks the
%   pass order from these; [migration reliability practices] (c), Jess Haley,
%   2026-10-26). Read from this file's code, class by class.
%   BATCH-PASS-READS: element_epoch, acquisition_epoch, epochfiles_ingested,
%       daqmetadatareader_epochdata_ingested, daqreader_mfdaq_epochdata_ingested, sampled_body(pyraview level),
%       entity(epoch), acquisition_system, acquisition_configuration,
%       directed_relation(element lineage),
%       directed_relation(observes), entity(element), result.element_subjects,
%       calculation(spike sorter), calculation(spike times),
%       calculation(spike waveforms), observation(session-scoped recording),
%       observation(pyraview),
%       time_reference(session anchor of a recording observation),
%       time_reference(epoch anchor), result.epoch_mint,
%       manipulation(stimulus presentation), result.deferred_element_types,
%       result.element_type_carries, result.bath_anchors_waiting,
%       result.batch_pass_outputs
%   BATCH-PASS-ADDS: observation(recording per epoch),
%       opaque_body(stimulus log),
%       manipulation(stimulator per epoch), opaque_body(epoch file by location),
%       opaque_body(spike train), opaque_body(ingested archive),
%       time_reference(epoch anchor),
%       opaque_body(ingested epoch's source file by location),
%       directed_relation(wiring),
%       observation(channel group owner), manipulation(channel group owner)
%   BATCH-PASS-CHANGES: sampled_body(pyraview level), calculation(spike sorter),
%       calculation(spike times), calculation(spike waveforms),
%       manipulation(bath), observation(bath), formulation, chemical
%   BATCH-PASS-REMOVES: element_epoch, acquisition_epoch, epochfiles_ingested,
%       daqmetadatareader_epochdata_ingested,
%       observation(session-scoped recording), observation(pyraview),
%       directed_relation(observes), assertion(element type),
%       entity(pass-1 region part), assertion(pass-1 region part kind),
%       assertion(pass-1 region part laterality),
%       directed_relation(pass-1 region part_of)
%
%   THE WAITING BATHS (waitingBaths, after the pass): the baths
%   did2.convert.epochMint left waiting for the epoch times this pass mints
%   from the ingested archives are re-pointed at them, or carried whole as v1
%   (carry-157) with their region parts as epochMint carries a bath.
%
%   The stimulus-log step ([stimulus log owned by its presentation]) also
%   reads the v1 stimulus_presentation in DID-matlab's own chain, where pass
%   1 carries it and no batch pass removes it. It is not in READS: in
%   NDI-matlab's second pass resolveStimulusPresentations removes it before
%   this pass runs, and this pass reads the manipulation it became.
%   READS lists it as manipulation(stimulus presentation).
%
%   ---------------------------------------------------------------------
%   THE EPOCH'S FILES ARE THE OBSERVATIONS' DATA BODIES (2026-10-21)
%   ---------------------------------------------------------------------
%   Decided by Jess Haley, 2026-10-21 (did-schema
%   V_eta_recording_observation_plan.md): migrated recordings link their epoch
%   files as data bodies, matching native v2 (NDI
%   ndi.setup.V2.recordingDocuments): one observation per element per epoch,
%   `external` true (`data_body` until [data_body flag is external]; the
%   builder's 'DataBody' option), an `opaque_body` per epoch file by location (ingested
%   archives as attached), SHARED by the electrodes recorded in it, with the
%   channel map; a file named but absent is still recorded by location.
%
%   This pass is where that is buildable from the document batch, because the
%   epochfiles_ingested document names the epoch, its probe-map rows (which
%   electrode, which channels) AND its files. So every recording observation
%   minted here says `external: true`, and, per epoch:
%
%     INGESTED   the epoch's `daqreader_*_epochdata_ingested` document carries
%                the recording as attached file series (`ai_group1_seg.nbf_#`,
%                `channel_list.bin`, ...). Joined through the stated rig
%                (did2.convert.statedRigRows; [DAQ setup is statements about
%                the rig], Jess Haley, 2026-12-10: no acquisition_system
%                document is written): epochfiles_ingested.filenavigator_id =
%                the rig's navigator_id (the v1 filenavigator id), whose
%                reader_id = the archive's daqreader_id, at the same epoch
%                string. One
%                opaque_body per attached series, its members carried AS
%                ATTACHED (locations verbatim) as body_data_0..N-1.
%     OTHERWISE  one opaque_body per file the cache names (`epochid://` entries
%                excluded), recorded BY LOCATION: location = the path v1
%                recorded, location_type 'file', ingest 0, never copied. Size
%                and checksum are OMITTED: this pass reads documents, never a
%                disk, so it cannot know whether the file is present (the test
%                corpora ship document JSON only -- "files named but absent"
%                is a property of that test data, counted, not a failure).
%
%   Every body names, through a REPEATED `owner_id` (did-schema data_body,
%   T15), every recording observation of that epoch that survived validation,
%   except an ingested digital, auxiliary or analog output channel group,
%   which has its own owner ([non-specimen channel groups get their own
%   owner], Jess Haley, 2026-11-17; groupOwner, below): a `logical`
%   observation of a digital group, a voltage observation of an auxiliary
%   group, and, for an analog output group, a manipulation of the subject
%   by the wired device or an observation of the acquisition system's
%   output;
%   each observation's rig is its `acquisition_system_id` and its channels are
%   its probe's `connected to` wiring relation (below). And the
%   loose `probe observes specimen` relation that +migrators_j/element.m keeps
%   is RETIRED here for every (probe, specimen) pair that now has a surviving
%   observation carrying the `instrument_id` edge (`observes_retired`).
%
%   NOT HERE: epochs with no epochfiles_ingested cache (PRED, 20211116: their
%   files are found by the file navigator, so the NDI second pass mints them).
%
%   THREE MORE JOBS, all decided by Jess Haley, 2026-10-21 ("a"):
%     SPIKE TRAINS   a derived `spikes` element (a sorted neuron) gets one
%                    `observation` (value kind `time`) per epoch -- entity the neuron, instrument
%                    the element it was sorted from (`derived_from`), variable
%                    GO:0001508 "action potential", `data_body` true -- and its
%                    element_epoch's epoch_binary_data.vhsb is the opaque_body
%                    owned by it (spike_* counters). A probe-map `spikes` row
%                    (the acquisition system detected spikes on the probe,
%                    unsorted) is a RECORDING with the same variable, about
%                    the animal: [spike times share one variable, the subject
%                    decides] (Jess Haley, 2026-11-30, did-schema
%                    docs/plans/did_v2_go_forward_class_audit.md;
%                    recordingVariable). The two are told apart by subject
%                    (did2.convert.isSpikeTimesObservation): the trains are
%                    counted by it (spike_trains_subject_unit, _other), the
%                    rows' observations as spike_time_recordings_emitted.
%     v1 ARCHIVES    a daqreader_*_epochdata_ingested is RETIRED once every file
%                    it holds is carried by a surviving per-epoch body, verified
%                    per document, and only if nothing that survives names it;
%                    otherwise kept and counted (archive_* counters), with a
%                    `carried_as_v1` note citing carry-191 ([kept epoch-file
%                    documents cite carry rows], Jess Haley, 2026-12-02;
%                    keptCarryNotes).
%     PYRAVIEW       each pyraview level body (epochMint's fold) is re-pointed
%                    to the recording observation emitted here for the same
%                    element (instrument) and epoch, and the separate pyraview
%                    observation is retired; with no such observation it is
%                    kept as it was, and counted (pyraview_* counters). The
%                    pyraview observation's data type and its anchor are folded
%                    as [pyraview leftovers, schema form] decides (see the
%                    re-point step below).
%
%   IMAGING ROWS ARE NO LONGER DEFERRED (2026-10-21). They were left to the
%   second pass because the old `image` value cell was required and a probemap
%   row carries no raster metadata. did-schema #88 retired `image` (a camera
%   frame is an observation of `intensity`, as jRecordingModality maps it), and with
%   the frames in the epoch's file bodies (`data_body` true) nothing inline is
%   needed, so an imaging row is an ordinary recording row. `rows_image_deferred`
%   is kept as a counter and now reads 0.
%
%   `epochfiles_ingested` IS now consumed: after its probemap is decomposed into
%   observations, the document itself RETIRES once every original file it
%   lists is a by-location body of its epoch (retireDecision; until
%   2026-12-29 it was rewritten to `ingestion_manifest`), GUARDED -- a
%   document with no filenavigator_id, no resolvable epoch, a row without a
%   home, a file entry that is not a path, no rig device, or a file no
%   surviving body holds is left as the
%   `epochfiles_ingested` tombstone rather than quarantined, with a
%   `carried_as_v1` note citing carry-190 that says which keep path held
%   ([kept epoch-file documents cite carry rows], Jess Haley, 2026-12-02,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/NDI-matlab#1352; counted epochfiles_kept_carry_noted, and
%   archives_kept_carry_noted for the archives). One kept only because every
%   row without a home is an unwirable row of a v1 element pass 1 carried as
%   malformed (carry-170) cites carry-170 and that element instead, malformed
%   by dependency (Decided by Jess Haley, 2026-12-11 [an epoch file kept for
%   a malformed element is malformed]; RESULT.elements_carried_malformed;
%   counted epochfiles_kept_malformed_noted). The other emissions
%   are the per-probe observations and, one per epoch, the shared 'during' anchor
%   they point at.
%
%   ---------------------------------------------------------------------
%   WHY THIS IS A BATCH PASS AND NOT A MIGRATOR
%   ---------------------------------------------------------------------
%   Each probe row must be attributed to a SUBJECT (the specimen it records) and
%   an INSTRUMENT (its own element-subject, T7), and both are OTHER documents:
%   the subjectstring column names a `subject.local_identifier` and the
%   (name, reference) columns name an element-subject minted by
%   +migrators_j/element.m. It must also anchor to the `epoch` DOCUMENT that
%   epochMint minted for this ingested epoch -- a find over the whole batch.
%   A single-document migrator sees one document; this is a corpus-wide join,
%   the same wall as epochMint, resolveSessionAnchors and jEpochDocId.
%
%   ---------------------------------------------------------------------
%   ORDER: AFTER epochMint (it needs the `epoch` documents to anchor to). It
%   mints its OWN 'during' anchor as a final reference directly rather than a
%   pass-1 handle needing a later fold.
%   ---------------------------------------------------------------------
%
%   ---------------------------------------------------------------------
%   THE PRIVATE HELPERS ARE RECONSTRUCTED LOCALLY, ON PURPOSE
%   ---------------------------------------------------------------------
%   The observation shape (jRecordingObservation), the type->modality map
%   (jRecordingModality) and the ontology-term / class-block / quantity-block
%   builders all live in +did2/+convert/+migrators_j/private, which is
%   UNREACHABLE from this package (+convert) -- MATLAB `private` folders are
%   visible only to functions in the parent folder. So they are rebuilt here,
%   the same reason did2.convert.epochMint reconstructs its own readers. The
%   ROWS of `localModality` are pinned against jRecordingModality by
%   tests/+did2/+unittest/testResolveEpochProbemap.m so the two cannot drift in
%   silence. If jRecordingModality gains a row, add it here and to that test.
%
%   ---------------------------------------------------------------------
%   WHAT IT REFUSES TO DO, AND COUNTS INSTEAD
%   ---------------------------------------------------------------------
%   A probe row it cannot attribute honestly emits NOTHING and is counted:
%
%     no epoch document for this ingested epoch  -> refused_no_epoch (whole doc)
%     empty subjectstring column                 -> rows_no_subjectstring
%     subjectstring resolves to no `subject`     -> refused_no_subject
%     modality is 'stimulator'                   -> rows_stimulator
%     modality is imaging (image, not emittable)  -> rows_image_deferred
%     modality is 'unresolved'                   -> rows_unresolved_modality
%
%   A stimulator row writes its per-epoch Stimulator manipulation only when it
%   carries something its wiring relation and its element do not: no wiring
%   relation, or another subject than the element's
%   (stimulator_manipulations_kept_*). A row of another type than its
%   element's is not one of them: its element is carried whole in pass 1
%   ([probe map type mismatch is malformed], carry-170), and the branch that
%   kept a manipulation for it is removed ([unreachable element branches
%   removed], Jess Haley, 2026-11-30, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md). Otherwise it writes none and its wiring
%   relation and epoch anchor are kept for it
%   (stimulator_manipulations_not_written; [stimulator manipulation dropped],
%   Jess Haley, 2026-11-09, did-schema did_v2_standing_wiring_plan.md).
%   A stimulator row whose v1 epochfiles_ingested is carried whole writes no
%   manipulation either, because the carried document already holds the row
%   ([no stimulator manipulation on a carried row], Jess Haley, 2026-11-30,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#486). The document is carried whole when it is not
%   retired: a row without a home, or no filenavigator_id
%   (stimulator_manipulations_not_written_row_carried), or, found after
%   validation, a file of it that no surviving body holds
%   (stimulator_manipulations_withheld_manifest_kept, retireDecision; the
%   name is the one it had when the cause was a manifest failing validation). The stimulator_manipulations_kept_* counters count the
%   manipulations written (before validation). A manipulation that is
%   written takes as its term the row type's registered device kind
%   (did2.convert.elementDeviceKind), else SNOMEDCT:36645008 "Stimulator"
%   (mkManipulation).
%
%   `subject_id` is the ONE required edge on the observation chain, and an empty
%   required edge validates clean because +did2/+validate/references.m:90 skips
%   empty edges -- the invented-empty-edge pattern, 7,233 documents and counting.
%   So a row with no resolvable subject emits NO observation, never an empty one.
%   `instrument_id` is OPTIONAL, so an unresolved instrument OMITS the edge
%   (`instrument_omitted`) rather than emitting it empty or dropping the row.
%
%   THE RECORDING OR IMAGING MODE is the recording observation's method term
%   ([element type is a device kind term], [imaging mode is a method term],
%   [element types batch 1], [element types batch 2]; recordingModeMethod):
%   `patch-attached` OBI:0002179, `brightfield-imaging` EMPTY:0000300, and
%   ([recording mode terms], [imaging mode terms], 2026-11-01) the current
%   clamp, voltage clamp, wide-field, two-photon and one-photon terms. A bare
%   `patch` or `sharp` row writes no observation at all since 2026-11-26: its
%   modality is unresolved (code audit batch 1 (C13); localModality).
%   `mode_methods_written` counts the observations built with one. The
%   element's `element type` statement (+migrators_j/element.m) is then
%   dropped where its device kind and those modes rebuild the word
%   (mode_statements_dropped_recorded), or where the probe never recorded
%   (mode_statements_dropped_unrecorded). It is never built or kept here
%   since [element type not rebuilt carries the element] (Jess Haley,
%   2026-11-30): pass 1 carries the element whole as v1 where this pass would
%   have kept the statement (elements_carried_type_not_ingested,
%   elements_carried_type_not_rebuilt; carry-181), and a statement this pass
%   would still keep is quarantined, unbuilt
%   (mode_statements_quarantined_not_carried).
%
%   A PROBE IN SEVERAL ROWS IS ONE WIRING (Decided by Jess Haley, 2026-11-03,
%   [probe in several rows is one wiring]). A probe listed in several rows of
%   one epoch's probe map (B and Dab: a stimulator once per marker channel,
%   `vhvis_spike2:mk1`, `...:mk2`, ...) gets ONE statement and ONE `connected
%   to` relation per acquisition system its rows name, holding every row's
%   channels in row order (NDI's ndi.probe.getchanneldevinfo joins the
%   matching rows' channels in row order); its later rows fold into the first
%   (severalRowsPlan). Rows of the probe that disagree on anything but the
%   devicestring (type, subject) do not merge: they keep their statements and
%   their v1 document. A joined channel list whose types interleave keeps the
%   v1 document as any interleaved row does. Counters:
%   `wiring_several_rows_merged` (relations holding several rows' channels),
%   `wiring_several_rows_folded` (rows folded into an earlier row of their
%   group) and `wiring_several_rows_disagree` (rows that keep their v1
%   document because the probe's rows disagree). The round trip writes the
%   merged row (`vhvis_spike2:mk1-3;e1-3;md1`), the probe and channels NDI
%   reads (did2.convert.roundtrip.epochfiles_ingested).
%
%   Options mirror the sibling passes (Validate / SchemaCache / TargetVersion).
%
%   See also: did2.convert.v1_to_v2, did2.convert.epochMint,
%   did2.convert.migrators_j (element, epochfiles_ingested).

arguments
    result (1,1) struct
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.TargetVersion (1,:) char {mustBeMember(options.TargetVersion, {'did_v2'})} = 'did_v2'
    % baths the CALLER re-points after this pass (NDI-matlab's bath epoch
    % anchor fold): a struct array with session_id, epoch_string and
    % epoch_clock. Each one's epoch time on its clock is kept, as a waiting
    % bath's is (clocksNamedByWaitingBaths).
    options.KeepEpochTimesFor = []
end
% a batch pass of the migration whose output it is given: the sessions of
% the documents it builds are noted (did2.convert.sessionLedger 'pass')
closeLedgerPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>
[result, report] = probemapPass(result, options);
[result, report] = waitingBaths(result, report, options);
result.epoch_probemap_fold = report;
end

function [result, report] = waitingBaths(result, report, options)
%WAITINGBATHS The baths that waited for this pass ([a bath on an epoch names
%   the epoch's time on its clock], R4; [bath clock from the ingested epoch
%   table], Jess Haley, 2026-12-18). A bath whose clock is its ingested epoch
%   table's names the epoch's time on that clock, and that time is minted
%   HERE, from the ingested archive (epoch clocks from ingested archives),
%   after did2.convert.epochMint's bath step ran. epochMint left those baths
%   waiting (RESULT.bath_anchors_waiting) rather than carry them for a time
%   not minted yet; its bath step now runs on them ('BathAnchorsOnly'): each
%   is re-pointed at its epoch's time, or carried whole as v1 (carry-157)
%   when the epoch still holds no one time on its clock. Counted here,
%   waiting_baths_seen = waiting_baths_on_epoch_time +
%   waiting_baths_carried_no_epoch_time (a re-pointed bath that does not
%   validate is waiting_baths_refused_invalid).
if ~isfield(result, 'bath_anchors_waiting') || isempty(result.bath_anchors_waiting)
    return;
end
[result, b] = did2.convert.epochMint(result, 'BathAnchorsOnly', true, ...
    'Validate', options.Validate, 'SchemaCache', options.SchemaCache, ...
    'TargetVersion', options.TargetVersion);
report.waiting_baths_seen = b.bath_anchors_handed_over;
report.waiting_baths_on_epoch_time = b.bath_anchors_on_epoch_time;
report.waiting_baths_carried_no_epoch_time = b.bath_anchors_carried_no_epoch_time;
report.waiting_baths_refused_invalid = b.bath_anchors_refused_invalid;
report.waiting_bath_region_parts_kept = b.bath_region_parts_kept_named_elsewhere;
report.waiting_bath_region_parts_dropped = b.bath_region_parts_dropped_with_carry;
end

function [survivor, report] = clocksNamedByWaitingBaths(result, survivor, ...
    idsByEpoch, bodyById, producedById, epochIdByKey, report, callerBaths)
% each waiting bath's epoch time on its clock, among the clock references
% this pass minted from that epoch's ingested archive, marked as named; and
% the same for each bath the caller folds after this pass (CALLERBATHS, the
% 'KeepEpochTimesFor' option: NDI-matlab's own bath anchors)
w = struct('session_id', {}, 'epoch_string', {}, 'epoch_clock', {});
if isfield(result, 'bath_anchors_waiting') && ~isempty(result.bath_anchors_waiting)
    a = result.bath_anchors_waiting;
    w = struct('session_id', {a.session_id}, 'epoch_string', {a.epoch_string}, ...
        'epoch_clock', {a.epoch_clock});
end
if isstruct(callerBaths) && ~isempty(callerBaths) ...
        && all(isfield(callerBaths, {'session_id', 'epoch_string', 'epoch_clock'}))
    w = [reshape(w, 1, []), reshape(struct('session_id', {callerBaths.session_id}, ...
        'epoch_string', {callerBaths.epoch_string}, ...
        'epoch_clock', {callerBaths.epoch_clock}), 1, [])];
end
for k = 1:numel(w)
    if isempty(w(k).epoch_string) || isempty(w(k).epoch_clock); continue; end
    key = epochKey(char(w(k).session_id), char(w(k).epoch_string));
    if ~isKey(epochIdByKey, key) || ~isKey(idsByEpoch, epochIdByKey(key)); continue; end
    clk = regexprep(char(w(k).epoch_clock), '^approx_', '');
    ids = idsByEpoch(epochIdByKey(key));
    for c = 1:numel(ids)
        if ~isKey(producedById, ids{c}) || ~isKey(bodyById, ids{c}); continue; end
        if ~strcmp(referenceClock(bodyById(ids{c})), clk); continue; end
        if ~isKey(survivor, ids{c})
            survivor(ids{c}) = true;
            report.epoch_clock_references_named_by_waiting_baths = ...
                report.epoch_clock_references_named_by_waiting_baths + 1;
        end
    end
end
end

function clk = referenceClock(b)
% the clock of an epoch time (did2.convert.epochTime): seconds are
% dev_local_time, a datetime ending in Z utc, any other datetime
% exp_global_time; '' when it holds no reading
clk = '';
if isa(b, 'did2.document'); b = b.toStruct(); end
tr = did2.document.blockOf(b, 'time_reference');
if isempty(tr) || ~isfield(tr, 'value') || ~isstruct(tr.value) || ~isfield(tr.value, 'start') ...
        || ~isstruct(tr.value.start)
    return;
end
st = tr.value.start;
if isfield(st, 'seconds') && ~isempty(st.seconds)
    clk = 'dev_local_time';
elseif isfield(st, 'datetime') && ~isempty(st.datetime)
    clk = 'exp_global_time';
    if endsWith(char(st.datetime), 'Z'); clk = 'utc'; end
end
end

function [result, report] = probemapPass(result, options)
% the pass itself (see the header above); its caller then runs the waiting
% baths and writes RESULT.epoch_probemap_fold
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
% during migration. The terms that kept this pass disarmed (VH-Lab/DID-matlab#526
% measured them) are resolved by decisions of Jess Haley, 2026-11-30, in the
% same document: an imaging row's variable is NCIT:C221750 "Imaging Signal
% Intensity" ([imaging intensity is the registered term]); a text epoch file's
% format is CSV, TSV or Textual format ([text epoch files take their own
% format]); a probe-map `spikes` row's variable is GO:0001508 "action
% potential" ([spike times share one variable, the subject decides],
% VH-Lab/DID-matlab#553); a stimulator manipulation is written only for a row
% on a converted epoch, its term the type's registered device kind
% (did2.convert.elementDeviceKind) or SNOMEDCT:36645008 "Stimulator" ([no
% stimulator manipulation on a carried row], VH-Lab/DID-matlab#557); and no
% bare "element type" statement is built, the element being carried whole
% instead ([element type not rebuilt carries the element],
% VH-Lab/DID-matlab#561). The one exception is the quarantine body of a kept
% `element type` record (quarantineNotCarried, uncheckedTypeStatementBody),
% built with the check off for that call only (Jess Haley, 2026-12-01
% [quarantine body built without the term check], did-schema
% did_v2_go_forward_class_audit.md).
% [V2 builder refuses retired] holds here too: strictMode 'RetiredClasses' is
% left as the caller set it (armed by default), so no step of the migration
% builds a document of a retire class. Its exception for the generic migration
% (2026-10-24) is removed by [retired classes leave V2] step (4) (Jess Haley,
% 2026-10-25), once the corpora showed nothing needs it.

% DENOMINATOR FIRST, and unconditionally (Operating Rule 5). Every field is
% defined before a single document is read, so "did not run" and "ran and found
% nothing" are different readings of the same struct.
report = struct( ...
    'documents_inspected',            0, ...
    'documents_unreadable',           0, ...
    'epochfiles_ingested_seen',       0, ...
    'manifest_entries_epochid',       0, ...
    'manifest_entries_path',          0, ...
    'manifest_entries_not_a_path',    0, ...
    'refused_no_epoch',               0, ...
    'probe_rows_total',               0, ...
    'rows_no_subjectstring',          0, ...
    'refused_no_subject',             0, ...
    'rows_unresolved_modality',       0, ...
    'rows_image_deferred',            0, ...
    'rows_stimulator',                0, ...
    'observations_emitted',           0, ...
    'mode_methods_written',           0, ...
    'manipulations_emitted',          0, ...
    'stimulator_manipulations_not_written',     0, ...
    'stimulator_manipulations_kept_no_wiring',  0, ...
    'stimulator_manipulations_kept_other_subject', 0, ...
    'stimulator_manipulations_not_written_row_carried', 0, ...
    'stimulator_manipulations_withheld_manifest_kept', 0, ...
    'instrument_resolved',            0, ...
    'instrument_omitted',             0, ...
    'device_strings_seen',            0, ...
    'device_acqsystem_resolved',      0, ...
    'device_acqsystem_unresolved',    0, ...
    'rigs_without_daqsystem',         0, ...
    'device_channels_parsed',         0, ...
    'device_channels_unparsable',     0, ...
    'epoch_anchors_minted',           0, ...
    'session30_observations_retired', 0, ...
    'session30_anchors_removed',      0, ...
    'retire_skipped_ambiguous',       0, ...
    'retire_no_match',                0, ...
    'manifests_renamed',              0, ...
    'rename_skipped_no_filenavigator',0, ...
    'rename_skipped_no_epoch',        0, ...
    'rename_quarantined',             0, ...
    'rename_skipped_rows_without_home',0, ...
    'rename_skipped_non_path_entry', 0, ...
    'rename_skipped_no_rig_device',   0, ...
    ... % [ingested epochs keep their source files] (Jess Haley, 2026-12-29):
    ... % no ingestion_manifest is written (manifests_renamed stays 0); an
    ... % epochfiles_ingested every row of which has a home RETIRES once every
    ... % original file it lists is on a surviving by-location body of its
    ... % epoch, else it is kept whole (carry-190), counted by why
    'epochfiles_retire_candidates',   0, ...
    'epochfiles_retired',             0, ...
    'retire_kept_files_not_carried',  0, ...
    'retire_kept_nothing_made',       0, ...
    ... % the original files of INGESTED epochs (denominator first), each a
    ... % by-location body beside the archive's bodies, by the role of the
    ... % rig file kind it is placed under
    'source_files_inspected',         0, ...
    'ingested_epochs_source_files',   0, ...
    'ingested_source_file_bodies',    0, ...
    'source_file_bodies_by_presentation', 0, ...
    'source_file_bodies_role_recorded', 0, ...
    'source_file_bodies_role_probe_map', 0, ...
    'source_file_bodies_role_other',  0, ...
    'source_file_bodies_role_not_placed', 0, ...
    'epochfiles_kept_carry_noted',    0, ...
    'epochfiles_kept_malformed_noted',0, ...
    'archives_kept_carry_noted',      0, ...
    'wiring_relations_minted',        0, ...
    ... % THE TIME MODEL (#484 W1, W2): [a wiring names its epoch group
    ... % through its time] (Jess Haley, 2026-12-02), [one epoch group per
    ... % rig setup] (Jess Haley, 2026-12-27): wirings timed by a group, the
    ... % group entities (one per rig setup held in two or more epochs), the
    ... % epochs' member_of relations, the rig setups seen (the denominator of
    ... % the groups: every (session, rig, set of wirings), one-epoch ones too)
    ... % and the relations a wiring held across a rewiring adds, one per
    ... % further setup (also counted in wiring_relations_minted)
    'wiring_relations_grouped',       0, ...
    'wiring_epoch_groups_minted',     0, ...
    'wiring_group_memberships',       0, ...
    'wiring_rig_setups',              0, ...
    'wiring_setup_epochs',            0, ...
    'wiring_setups_multi_epoch',      0, ...
    'wiring_setup_epochs_shared',     0, ...
    'wiring_relations_per_setup',     0, ...
    'wiring_parent_device',           0, ...
    'rig_devices_indexed',            0, ...
    'rows_unwirable',                 0, ...
    'rows_unwirable_rig_no_device',   0, ...
    'wiring_types_interleaved',       0, ...
    'wiring_several_rows_merged',     0, ...
    'wiring_several_rows_folded',     0, ...
    'wiring_several_rows_disagree',   0, ...
    'channels_unbindable_type',       0, ...
    'channels_derived_read_mode',     0, ...
    'fold_quarantined',               0, ...
    'epochs_with_observations',       0, ...
    'epochs_from_archive',            0, ...
    'epochs_by_location',             0, ...
    'epochs_no_file_named',           0, ...
    'bodies_from_archive',            0, ...
    'archive_members_carried',        0, ...
    'bodies_by_location',             0, ...
    'bodies_size_and_checksum_omitted',0, ...
    'epoch_files_inspected',          0, ...
    'epoch_files_format_of_kind',     0, ...
    'epoch_files_no_rig_kinds',       0, ...
    'epoch_files_no_kind_matched',    0, ...
    'epoch_files_several_kinds',      0, ...
    'body_owner_links',               0, ...
    'archive_series_seen',            0, ...
    'archive_series_specimen',        0, ...
    'archive_series_other',           0, ...
    'channel_groups_non_specimen',    0, ...
    'group_owners_digital',           0, ...
    'group_owners_auxiliary',         0, ...
    'group_owners_analog_output_manipulations', 0, ...
    'group_owners_analog_output_observations',  0, ...
    'group_owner_entity_wired_device', 0, ...
    'group_owner_entity_acquisition_system_unwired', 0, ...
    'group_owner_entity_acquisition_system_several_devices', 0, ...
    'group_owner_kept_recording_no_device', 0, ...
    'group_owners_quarantined',       0, ...
    'bodies_quarantined',             0, ...
    'body_build_refused',             0, ...
    'body_build_first_error',         '', ...
    'observes_retired',               0, ...
    'spike_epochs_seen',              0, ...
    'spike_trains_emitted',           0, ...
    ... % [spike times share one variable, the subject decides] (Jess Haley,
    ... % 2026-11-30): the emitted trains by subject (a sorted unit: cell or
    ... % Group; any other: 0 by construction), and the probe-map `spikes`
    ... % rows' recordings, GO:0001508 about the row's subject
    'spike_trains_subject_unit',      0, ...
    'spike_trains_subject_other',     0, ...
    'spike_time_recordings_emitted',  0, ...
    'spike_refused_no_epoch',         0, ...
    'spike_epochs_no_file',           0, ...
    'spike_instrument_resolved',      0, ...
    'spike_bodies',                   0, ...
    'spike_bodies_quarantined',       0, ...
    'acquisition_epoch_seen',         0, ...
    'acquisition_epoch_dissolved',    0, ...
    'acquisition_epoch_kept_type_undecided', 0, ...
    'acquisition_epoch_kept_types',   '', ...
    'acquisition_epoch_kept_no_epoch', 0, ...
    'acquisition_epoch_kept_no_file', 0, ...
    'acquisition_epoch_kept_clock',   0, ...
    'acquisition_epoch_kept_not_rebuilt', 0, ...
    'acquisition_epoch_kept_ensemble_unverified', 0, ...
    'acquisition_epoch_kept_extent_carried', 0, ...
    'element_epoch_anchors_minted',   0, ...
    ... % the time model's schema only: the series' epoch time is the device
    ... % extent epochMint wrote for that reading (0 on today's schema)
    'element_epoch_anchors_owner_from_extent', 0, ...
    'epoch_clock_archives_read',      0, ...
    'epoch_clocks_stated',            0, ...
    'epoch_clocks_no_time',           0, ...
    'epoch_clocks_refused',           0, ...
    'epoch_clock_references_minted',  0, ...
    'epoch_clock_references_emitted', 0, ...
    ... % of those emitted, named by no observation but by a bath epochMint
    ... % left waiting for its epoch's time (clocksNamedByWaitingBaths)
    'epoch_clock_references_named_by_waiting_baths', 0, ...
    'observations_withheld_clock',    0, ...
    'archive_kept_clock_not_carried', 0, ...
    'archive_docs_inspected',         0, ...
    'archive_docs_retired',           0, ...
    'archive_docs_kept_unowned_files',0, ...
    'archive_files_unowned',          0, ...
    'archive_kept_referenced',        0, ...
    'archive_dangling_references',    0, ...
    'stimulus_log_archives_seen',     0, ...
    'stimulus_log_to_presentation',   0, ...
    'stimulus_log_kept_no_epoch',     0, ...
    'stimulus_log_kept_no_system',    0, ...
    'stimulus_log_kept_clock',        0, ...
    'stimulus_log_kept_several_presentations', 0, ...
    ... % no presentation: carried as v1, carry-222 ([an unmatched stimulus
    ... % log is carried as v1], Jess Haley, 2026-12-26)
    'stimulus_log_kept_no_presentation', 0, ...
    'stimulus_log_kept_not_built',    0, ...
    'stimulus_log_quarantined',       0, ...
    'stimulus_log_bodies',            0, ...
    'stimulus_log_clock_references_emitted', 0, ...
    'metadata_archives_inspected',    0, ...
    'metadata_archives_carried_for_ndi', 0, ...
    'pyraview_observations_seen',     0, ...
    'pyraview_levels_repointed',      0, ...
    'pyraview_observations_retired',  0, ...
    'pyraview_kept_no_recording_observation', 0, ...
    'pyraview_kept_referenced',       0, ...
    'pyraview_repoint_quarantined',   0, ...
    'pyraview_data_type_moved',       0, ...
    'pyraview_kept_data_type_conflict', 0, ...
    'pyraview_anchor_equal_epoch_dropped', 0, ...
    'mode_statements_seen',           0, ...
    'mode_statements_dropped_unrecorded', 0, ...
    'mode_statements_dropped_recorded', 0, ...
    'mode_statements_kept_session_not_ingested', 0, ...
    'mode_statements_deferred_read',  0, ...
    'mode_statements_built_kept',     0, ...
    'mode_statements_build_quarantined', 0, ...
    'elements_carried_type_not_ingested', NaN, ...
    'elements_carried_type_not_rebuilt', NaN, ...
    'mode_statements_quarantined_not_carried', 0, ...
    'pyraview_anchor_to_time_key',    0, ...
    'pyraview_anchor_not_comparable_to_time_key', 0, ...
    'pyraview_kept_start_conflict',   0, ...
    'sorter_calculations_seen',       0, ...
    'sorter_inputs_linked',           0, ...
    'sorter_input_edges',             0, ...
    'sorter_input_fallback_entity',   0, ...
    'sorter_link_quarantined',        0, ...
    ... % [spike waveforms built now] (Jess Haley, 2026-11-10), D1: the
    ... % spikewaves calculations (spike times, spike waveforms) take the
    ... % element's recording observation of their epoch as input. seen =
    ... % linked + fallback.
    'spike_calculations_seen',        0, ...
    'spike_calculations_linked',      0, ...
    'spike_calculation_input_edges',  0, ...
    'spike_calculation_input_fallback', 0, ...
    'spike_calculation_link_quarantined', 0, ...
    ... % the baths did2.convert.epochMint left waiting for the epoch times
    ... % this pass mints from the ingested archives (waitingBaths): seen =
    ... % on_epoch_time + carried_no_epoch_time; refused_invalid of the
    ... % re-pointed; the carried baths' region parts kept or dropped
    'waiting_baths_seen',             0, ...
    'waiting_baths_on_epoch_time',    0, ...
    'waiting_baths_carried_no_epoch_time', 0, ...
    'waiting_baths_refused_invalid',  0, ...
    'waiting_bath_region_parts_kept', 0, ...
    'waiting_bath_region_parts_dropped', 0, ...
    'ran',                            false);
result.epoch_probemap_fold = report;

if ~isfield(result, 'migrated') || isempty(result.migrated)
    report.ran = true;
    result.epoch_probemap_fold = report;
    return;
end
report.ran = true;

docs = result.migrated;
n = numel(docs);
report.documents_inspected = n;

% --- read every document once ---------------------------------------------
% A document this cannot read is COUNTED, never dropped.
bodies = cell(1, n);
classOf = repmat({''}, 1, n);
kindOf = repmat({''}, 1, n);     % a statement's value kind (classOf is its direction)
sessionIds = repmat({''}, 1, n);
docIds = repmat({''}, 1, n);
for k = 1:n
    try
        b = docs{k}.toStruct();
        bodies{k} = b;
        classOf{k} = classNameOf(b);
        [~, kindOf{k}] = did2.convert.statementKind(b);
        sessionIds{k} = did2.convert.sessionOf(b);
        docIds{k} = baseField(b, 'id');
    catch
        report.documents_unreadable = report.documents_unreadable + 1;
    end
end

% the batch's entities by id: what a spike-time observation is about decides
% whether it is a unit's train ([spike times share one variable, the subject
% decides]; did2.convert.isSpikeTimesObservation)
entityById = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:n
    if isstruct(bodies{k}) && isfield(bodies{k}, 'document_class') ...
            && isfield(bodies{k}.document_class, 'class_name') ...
            && strcmp(char(bodies{k}.document_class.class_name), 'entity') && ~isempty(docIds{k})
        entityById(docIds{k}) = bodies{k};
    end
end

% --- index epochs, subjects and #30 observations --------------------------
% (a) minted/found `epoch` documents by (session_id, local_identifier) -> id.
epochIdByKey = containers.Map('KeyType', 'char', 'ValueType', 'char');
% (b) `subject` documents by (session_id, local_identifier) -> id. This one map
%     resolves BOTH joins: the subjectstring column (a bare local identifier)
%     and the probe (name, reference) columns (encoded 'name | X' the way
%     +migrators_j/element.m mints a probe-subject's local_identifier).
subjectIdByKey = containers.Map('KeyType', 'char', 'ValueType', 'char');
% (c) `acquisition_system` documents by (session_id, base.name) -> id. The device
%     half: a probemap devicestring names a rig by NAME (daqsystem.base.name,
%     PRESERVED onto the acquisition_system by +migrators_j/daqsystem.m), so this
%     resolves that name to the migrated document id. base.name is the join key
%     the live NDI query uses too (system.m:229 / syncgraph.m:404-408).
acqSystemIdByName = containers.Map('KeyType', 'char', 'ValueType', 'char');
rigsWithoutSystem = containers.Map('KeyType', 'char', 'ValueType', 'logical');
% (c') the rig's DEVICE: acquisition_system id -> its `device_id` (the device
%     entity +migrators_j/daqsystem.m mints per rig per session). Decided by
%     Jess Haley, 2026-11-19, did-schema docs/plans/did_v2_standing_wiring_plan.md
%     [acquisition system is a device entity]: a probe's `connected to`
%     wiring names the device, not the configuration. There is no fallback
%     to the system: Decided by Jess Haley, 2026-11-26 [unnamed rig is
%     malformed] (same plan) carries a rig with no name whole as v1, so it
%     has no configuration here, and +migrators_j/daqsystem.m, the one
%     writer of a configuration in a migration, gives every other rig its
%     device. A configuration that still names no device is read as a rig
%     with no configuration: its rows are unwirable, counted
%     (rows_unwirable_rig_no_device), and keep their v1 document. The devices
%     are kept out of the subject / probe index below: a rig is not a
%     probe-map subject or probe.
deviceOfSystem = containers.Map('KeyType', 'char', 'ValueType', 'char');
rigDeviceIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
% A rig is stated (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
% 2026-12-10 [DAQ setup is statements about the rig]; the configuration shape
% is gone, 2026-12-15 [configuration shape removed]), so no configuration is
% written: a rig is its device
% entity, whose id is the v1 daqsystem's ([rig v1 ids go to their
% assertions]), so the "system" and its device are one document. Each v1 rig
% the batch converted (did2.convert.rigPlans) stands in for its configuration
% here and in the name, reader and navigator indexes below
% (did2.convert.statedRigRows).
statedRigs = did2.convert.statedRigRows(result, docIds);
for r = 1:numel(statedRigs)
    deviceOfSystem(statedRigs(r).device_id) = statedRigs(r).device_id;
    rigDeviceIds(statedRigs(r).device_id) = true;
end
% [a file takes its rig file kind's format] (Jess Haley, 2026-12-27): each
% v1 navigator's stated rig file kinds (did2.convert.rigPlan), the kinds an
% epoch file by location is placed under (epochFileFormat)
rigKindsByNav = rigKindsByNavigator(result);
report.rig_devices_indexed = double(rigDeviceIds.Count);
% (d) #30 observations keyed by the (subject_id, instrument_id, class_name)
%     TRIPLE -- NOT instrument_id alone. jRecordingObservation stamps
%     base.name = 'migrated_recording_observation'; but a single probe (instrument)
%     carries MORE THAN ONE #30 observation whenever it is spike-sorted: its own
%     direct recording (subject = the specimen) AND one per derived neuron
%     (subject = the neuron, instrument = this probe, per the spike-train leaf).
%     Keying on instrument alone made every such probe `retire_skipped_ambiguous`
%     (174 of 174 on Soph, 0 retired). The probemap observation supersedes ONLY
%     the probe's own direct recording of the SAME specimen and modality, so the
%     subject and the class must be in the key. A cell of {index} per triple.
obs30ByTriple = containers.Map('KeyType', 'char', 'ValueType', 'any');
% (e) 2026-10-21, the file bodies: a stated rig's navigator_id (the v1
%     filenavigator id; did2.convert.statedRigRows, which replaced the
%     acquisition_system's epoch_file_pattern_id) -> its reader_id (the v1 daqreader id),
%     and each `daqreader_*_epochdata_ingested` archive by (session, reader,
%     epoch string). (f) the loose `observes` relations, by (child, parent).
readerIdByNavId = containers.Map('KeyType', 'char', 'ValueType', 'char');
% the acquisition_system reading each filenavigator's files (the first one), the
% system a non-specimen channel group's owner names ([non-specimen channel
% groups get their own owner], mkEpochFileBodies)
systemIdByNavId = containers.Map('KeyType', 'char', 'ValueType', 'char');
archiveIdxByKey = containers.Map('KeyType', 'char', 'ValueType', 'double');
observesIdxByPair = containers.Map('KeyType', 'char', 'ValueType', 'any');
% element entity id -> its v1 element `type` (the `element type` assertion of
% +migrators_j/element.m). The element_epoch dissolution keys on it. A device
% whose kind alone rebuilds its type has no `element type` assertion ([element
% type is a device kind term]): its type is the one its Equipment Type
% assertion names (did2.convert.elementTypeOfKind), read when it has no
% `element type` assertion. A sorted unit has neither: [cell spellings are one
% meaning] and [cell spellings amended] (Decided by Jess Haley, 2026-10-27,
% did-schema did_v2_go_forward_class_audit.md) keep no `element type`
% assertion for v1 `spikes`, `neuron` or `cell`, and the unit is its entity
% type, `cell` or `group` (by node); its type is read as 'spikes' from that,
% after both assertions (an ensemble, also a group, keeps its assertion).
elementTypeById = containers.Map('KeyType', 'char', 'ValueType', 'char');
kindTypeById = containers.Map('KeyType', 'char', 'ValueType', 'char');
unitTypeById = containers.Map('KeyType', 'char', 'ValueType', 'char');
derivedParent = containers.Map('KeyType', 'char', 'ValueType', 'char');
% each v1 element's subject_id ([no observes relation in v2], Decided by Jess
% Haley, 2026-11-26, did-schema docs/plans/did_v2_standing_wiring_plan.md:
% pass 1 writes no `observes`, so a stimulator row's subject is compared with
% the v1 element's): handed on by did2.convert.v1_to_v2 (`element_subjects`),
% else read from did2.convert.elementSubjects as this pass starts (before
% any v1_to_v2 call of its own resets it)
elementSubjectOf = did2.convert.elementSubjects('map', result);
% An element's slice of an epoch is a v1 `element_epoch` pass 1 handed on
% ([retired classes leave V2], Decided by Jess Haley, 2026-10-25, step (1):
% v1_to_v2 HAND_ON_CLASSES), or, in a batch written before, the
% `acquisition_epoch` pass 1 renamed it to; both are read the same way below
% (isElementEpochSlice; clocks through did2.convert.elementEpochClockRecords).
% A v1 element_epoch pass 1 CARRIED (result.source_outputs `carried`) is not
% read: it was never renamed, so it was never read before, and the stamp alone
% cannot tell it from one handed on (as in did2.convert.foldGenericFiles).
passOneCarried = passOneCarriedIds(result);
% [an epoch file kept for a malformed element is malformed] (Decided by Jess Haley, 2026-12-11,
% did-schema did_v2_go_forward_class_audit.md): the v1 elements pass 1
% carried whole as malformed under carry-170 (RESULT.elements_carried_malformed,
% recorded by migrators_j.element), by (session, probe local identifier), as a
% probe-map row names its probe
malformedProbeByKey = malformedProbeIndex(result, bodies, classOf, docIds, sessionIds);
acqEpochIdx = [];
sampledIdx = [];
archiveIdxAll = [];
% (g) #73 review item 61: each v1 `daqmetadatareader_epochdata_ingested` (the
%     epoch's parsed stimulus parameters, one .nbf.tgz as `data.bin`) by
%     (session, metadata reader, epoch string), and each acquisition system's
%     epoch parameter readers (the v1 daqmetadatareaders, ids preserved by
%     +migrators_j/daqsystem.m) by its file pattern (the v1 filenavigator).
metaArchiveIdxByKey = containers.Map('KeyType', 'char', 'ValueType', 'double');
paramReadersByNavId = containers.Map('KeyType', 'char', 'ValueType', 'any');
metaArchiveIdxAll = [];
for k = 1:n
    if isempty(bodies{k}); continue; end
    b = bodies{k};
    if isElementEpochSlice(classOf{k}, docIds{k}, passOneCarried); acqEpochIdx(end+1) = k; end %#ok<AGROW>
    if strcmp(classOf{k}, 'sampled_body'); sampledIdx(end+1) = k; end %#ok<AGROW>
    if isArchiveClass(classOf{k}); archiveIdxAll(end+1) = k; end %#ok<AGROW>
    if strcmp(classOf{k}, 'daqmetadatareader_epochdata_ingested')
        metaArchiveIdxAll(end+1) = k; %#ok<AGROW>
        mrd = depValueOf(b, 'daqmetadatareader_id');
        mep = archiveEpochOf(b);
        if ~isempty(mrd) && ~isempty(mep)
            mk = archiveKey(sessionIds{k}, mrd, mep);
            if ~isKey(metaArchiveIdxByKey, mk); metaArchiveIdxByKey(mk) = k; end
        end
    end
    et = elementTypeOfAssertion(b);
    if ~isempty(et)
        eid = depValueOf(b, 'entity_id');
        if ~isempty(eid) && ~isKey(elementTypeById, eid)
            elementTypeById(eid) = et;
        end
    end
    if any(strcmp(classOf{k}, {'cell', 'group'})) && ~isempty(docIds{k}) ...
            && ~isKey(unitTypeById, docIds{k})
        unitTypeById(docIds{k}) = 'spikes';
    end
    kt = lower(did2.convert.elementTypeOfKind(equipmentKindOfAssertion(b)));
    if ~isempty(kt)
        eid = depValueOf(b, 'entity_id');
        if ~isempty(eid) && ~isKey(kindTypeById, eid)
            kindTypeById(eid) = kt;
        end
    end
    switch classOf{k}
        case 'epoch'
            lid = '';
            e = did2.document.blockOf(b, 'entity');   % either layout
            if ~isempty(e)
                lid = charField(e, {'local_identifier'});
            end
            if ~isempty(lid) && ~isempty(docIds{k})
                key = epochKey(sessionIds{k}, lid);
                if ~isKey(epochIdByKey, key); epochIdByKey(key) = docIds{k}; end
            end
        case 'directed_relation'
            if did2.build.isVocabulary(relationOf(b), 'relation', 'derived_from')   % by node (L1)
                ch = depValueOf(b, 'child_id');
                if ~isempty(ch) && ~isKey(derivedParent, ch)
                    derivedParent(ch) = depValueOf(b, 'parent_id');
                end
            end
            if did2.build.isVocabulary(relationOf(b), 'relation', 'observes')   % a pass-1 handle with no node
                pk = [depValueOf(b, 'child_id') '|' depValueOf(b, 'parent_id')];
                if isKey(observesIdxByPair, pk)
                    observesIdxByPair(pk) = [observesIdxByPair(pk), k];
                else
                    observesIdxByPair(pk) = k;
                end
            end
        otherwise
            if isArchiveClass(classOf{k})
                rdr = depValueOf(b, 'daqreader_id');
                ep = archiveEpochOf(b);
                if ~isempty(rdr) && ~isempty(ep)
                    ak = archiveKey(sessionIds{k}, rdr, ep);
                    if ~isKey(archiveIdxByKey, ak); archiveIdxByKey(ak) = k; end
                end
            end
            % did-schema #88: an animal, a probe, a cell are all one `entity`
            % class told apart by `type`; any entity that is not a record
            % (session, dataset, software, ...) can be a probemap subject or
            % the probe itself, found by its local_identifier.
            e = did2.document.blockOf(b, 'entity');   % either layout
            if ~isempty(e) ...
                    && ~any(strcmp(classOf{k}, {'session', 'dataset', 'software', ...
                    'operating_system', 'organization', 'person', 'protocol'})) ...
                    && ~isKey(rigDeviceIds, docIds{k})
                lid = charField(e, {'local_identifier'});
                if ~isempty(lid) && ~isempty(docIds{k})
                    key = epochKey(sessionIds{k}, lid);
                    if ~isKey(subjectIdByKey, key); subjectIdByKey(key) = docIds{k}; end
                end
            end
    end
    if isRecording30Observation(b)
        subj  = depValueOf(b, 'entity_id');
        instr = depValueOf(b, 'instrument_id');
        if ~isempty(subj) && ~isempty(instr)
            tk = obs30TripleKey(subj, instr, classOf{k}, kindOf{k});
            if isKey(obs30ByTriple, tk)
                obs30ByTriple(tk) = [obs30ByTriple(tk), {k}];
            else
                obs30ByTriple(tk) = {k};
            end
        end
    end
end

% the stated rigs, as the configurations above would have been indexed
for r = 1:numel(statedRigs)
    sr = statedRigs(r);
    key = epochKey(sr.session_id, sr.name);
    if ~isKey(acqSystemIdByName, key)
        acqSystemIdByName(key) = sr.device_id;
    end
    if ~isempty(sr.navigator_id) && ~isempty(sr.reader_id) && ~isKey(readerIdByNavId, sr.navigator_id)
        readerIdByNavId(sr.navigator_id) = sr.reader_id;
    end
    if ~isempty(sr.navigator_id) && ~isKey(systemIdByNavId, sr.navigator_id)
        systemIdByNavId(sr.navigator_id) = sr.device_id;
    end
    if ~isempty(sr.navigator_id) && ~isempty(sr.metadata_reader_ids) ...
            && ~isKey(paramReadersByNavId, sr.navigator_id)
        paramReadersByNavId(sr.navigator_id) = sr.metadata_reader_ids;
    end
end

% --- [patch element type no longer built] ---------------------------------
% Decided by Jess Haley, 2026-11-30 (did-schema did_v2_go_forward_class_audit.md;
% Waltham-Data-Science/did-schema#378 item (i) D5): "pass 1 stops building the
% `element type` patch-I / patch-Vm terms it later drops". For a probe of a
% kind several types share in an ingested session, +migrators_j/element.m
% builds no `element type` statement and records the v1 word
% (did2.convert.deferredElementTypes, handed on in
% result.deferred_element_types). Here the word is read as the statement was
% (the element's type, elementTypeById), and the statement is built, under
% the id pass 1 reserved, exactly where it would have been kept ([clamp mode
% of unrecorded probe dropped], [recording mode terms], below; and every
% record when this pass emits nothing), so the final batch is unchanged.
% Counted: mode_statements_deferred_read (the denominator),
% mode_statements_built_kept, mode_statements_build_quarantined.
% SINCE [element type not rebuilt carries the element] (Jess Haley,
% 2026-11-30) nothing is built here: pass 1 carries the element whole where
% the statement would be kept (carry-181), and a record still kept here is
% quarantined unbuilt (quarantineNotCarried). mode_statements_built_kept and
% mode_statements_build_quarantined have no path left and read 0.
deferredTypes = deferredTypesInBatch(result, docIds, bodies);
report.mode_statements_deferred_read = double(deferredTypes.Count);
% [element type not rebuilt carries the element] (Jess Haley, 2026-11-30):
% the elements pass 1 carried whole (carry-181) instead of deferring a
% statement this pass would keep; NaN (not measured) when the result does
% not carry pass 1's count
if isfield(result, 'element_type_carries') && isstruct(result.element_type_carries) ...
        && isfield(result.element_type_carries, 'not_ingested') ...
        && isfield(result.element_type_carries, 'not_rebuilt')
    report.elements_carried_type_not_ingested = double(result.element_type_carries.not_ingested);
    report.elements_carried_type_not_rebuilt = double(result.element_type_carries.not_rebuilt);
end
deferredEnts = deferredTypes.keys;
for i = 1:numel(deferredEnts)
    if ~isKey(elementTypeById, deferredEnts{i})
        rec = deferredTypes(deferredEnts{i});
        elementTypeById(deferredEnts{i}) = lower(strtrim(char(rec.type)));
    end
end

% --- the probemap loop ----------------------------------------------------
newBodies = {};       % structs to validate + append
newGroupAnchor = {};  % base.id of the epoch anchor each new observation points at
anchorByEpochId = containers.Map('KeyType', 'char', 'ValueType', 'char');
anchorBodyById  = containers.Map('KeyType', 'char', 'ValueType', 'any');
% the time model's device-clock epoch times already in the batch (read once)
tmOwners = [];
tmOwnersRead = false;
retire30Ids = {};     % #30 observation base.ids to remove, once replacements land
% For each retired #30 obs, remember which new-body ids replace it, so the
% removal is gated on a replacement actually surviving validation.
retireReplacementIds = containers.Map('KeyType', 'char', 'ValueType', 'any');
% #30 anchor id -> {retired-obs-id, ...}: candidate for removal once its obs go.
retire30AnchorCand = containers.Map('KeyType', 'char', 'ValueType', 'any');
% [ingested epochs keep their source files] (Jess Haley, 2026-12-29): source
% epochfiles_ingested docId -> {k, epoch_id, device_id, paths, statement_ids}
% of a document every row of which has a home: it retires in the rebuild,
% GUARDED on its original files being on surviving bodies (retireDecision).
% No ingestion_manifest is written (it was until 2026-12-29).
retireCandBySrcId = containers.Map('KeyType', 'char', 'ValueType', 'any');
acIdByKey   = containers.Map('KeyType', 'char', 'ValueType', 'char');
acBodyById  = containers.Map('KeyType', 'char', 'ValueType', 'any');
% [one epoch group per rig setup] (Jess Haley, 2026-12-27): each wiring's
% rig device and its wiring key (session, probe, rig, channels), the setup a
% rig holds in an epoch being the set of its wirings' keys (groupWirings)
acRigById   = containers.Map('KeyType', 'char', 'ValueType', 'char');
acKeyById   = containers.Map('KeyType', 'char', 'ValueType', 'char');
% THE TIME MODEL (did-schema #306; DID-matlab #484 W1, W2): [wiring recorded
% once] -- identical wirings (session, probe, system, channels) are one
% relation whatever the epoch, and [a wiring names its epoch group through
% its time] (Decided by Jess Haley, 2026-12-02, did-schema
% did_v2_go_forward_class_audit.md) / [one epoch group per rig setup]
% (Decided by Jess Haley, 2026-12-27): a wiring is timed by a time framed by
% the standing group of the epochs in which its rig holds the same wirings
% (groupWirings).
acEpochsById = containers.Map('KeyType', 'char', 'ValueType', 'any');   % wiring -> epoch ids
acSidById = containers.Map('KeyType', 'char', 'ValueType', 'char');     % wiring -> session id
epochStringById = containers.Map('KeyType', 'char', 'ValueType', 'char');
% wiring relation id -> the subject of the probe-map row that minted it (an
% analog output group's manipulation names it, mkEpochFileBodies)
acSubjectById = containers.Map('KeyType', 'char', 'ValueType', 'char');
newGroupAc = {};     % wiring relation base.id each new body depends on ('' = none)
% [stimulator manipulation dropped]: a stimulator row whose wiring relation and
% element hold all it says writes no manipulation; its wiring relation and
% epoch anchor are kept for it, {wiring id, anchor id} per row
wiringOnlyRows = cell(0, 2);
% [clock only on the time reference] (Decided by Jess Haley, 2026-11-01,
% did-schema did_v2_go_forward_class_audit.md): "the recording observation's
% time references say when the epoch starts on each clock". An ingested
% epoch's clocks and t0_t1 are stated only by its v1 archive
% (daqreader_*_epochdata_ingested.epochtable), which this pass retires once
% its files have new owners. So, per archive, one relative_time_reference per
% clock onto the epoch entity, {clock, start, duration}, built by
% did2.convert.epochClockReferences (the shape the ingested migrators write),
% and named by every recording observation minted from that epoch's
% epochfiles_ingested, beside the epoch's 'during' anchor.
newGroupClock = {};  % the clock reference ids each new body names ({} = none)
clockIdsByArchive = containers.Map('KeyType', 'char', 'ValueType', 'any');   % archive key -> {ids}
clockIdsByArchiveIdx = containers.Map('KeyType', 'double', 'ValueType', 'any');
clockStatsByArchiveIdx = containers.Map('KeyType', 'double', 'ValueType', 'any');
clockBodyById = containers.Map('KeyType', 'char', 'ValueType', 'any');
clockIdsByEpoch = containers.Map('KeyType', 'char', 'ValueType', 'any');   % epoch document id -> {ids}
% 2026-10-21: per epochfiles_ingested document, the observations it minted and
% where their files are -- the bodies are built after validation, owned by the
% observations that survived.
epochSpecs = struct('src', {}, 'obsIds', {}, 'sid', {}, 'datestamp', {}, ...
    'epochString', {}, 'navId', {}, 'anchorId', {}, 'clockIds', {});
% [kept epoch-file documents cite carry rows] (Jess Haley, 2026-12-02,
% did-schema docs/plans/did_v2_go_forward_class_audit.md;
% VH-Lab/NDI-matlab#1352): why each epochfiles_ingested (carry-190) and
% each ingested archive (carry-191) this pass keeps whole is kept, by id,
% for its `carried_as_v1` note (noteKeptCarries)
epochFileKeptWhy = containers.Map('KeyType', 'char', 'ValueType', 'char');
archiveKeptWhy = containers.Map('KeyType', 'char', 'ValueType', 'char');
% [an epoch file kept for a malformed element is malformed]: an epochfiles_ingested kept only
% because its unwirable rows name elements carried as malformed (carry-170):
% id -> those elements' ids
epochFileMalformed = containers.Map('KeyType', 'char', 'ValueType', 'char');
% #73 review item 61: per epochfiles_ingested document, the stimulator
% manipulations it minted -- the owners of that epoch's metadata archive.
stimSpecs = struct('manipIds', {}, 'sid', {}, 'epochString', {}, 'navId', {});
% [no stimulator manipulation on a carried row]: manipulation id -> the
% epochfiles_ingested it was minted from, so a manipulation whose source is
% found, after validation, to be kept whole (retireDecision) is withheld
manipSrcById = containers.Map('KeyType', 'char', 'ValueType', 'char');
obsPairById = containers.Map('KeyType', 'char', 'ValueType', 'char');
modeNodeByObsId = containers.Map('KeyType', 'char', 'ValueType', 'char');   % obs id -> its mode node ('' none)
recByInstrEpoch = containers.Map('KeyType', 'char', 'ValueType', 'char');
spikeObsIds = containers.Map('KeyType', 'char', 'ValueType', 'double');  % obs id -> acquisition_epoch idx
spikeAnchorByObs = containers.Map('KeyType', 'char', 'ValueType', 'char');  % obs id -> its own anchor id
seriesKindById = containers.Map('KeyType', 'char', 'ValueType', 'char');    % stmt id -> its report counter

ingestedSessions = containers.Map('KeyType', 'char', 'ValueType', 'logical');
namedInstruments = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:n
    if ~strcmp(classOf{k}, 'epochfiles_ingested'); continue; end
    % the ids minted for this source derive from its id (did2.convert.mintId;
    % practice (b) of [migration reliability practices], Jess Haley,
    % 2026-10-26), keyed apart from the ids v1_to_v2 minted for the same
    % source, whose ordinals this context does not continue
    did2.convert.mintId('-popto', mintDepth + 1);
    did2.convert.mintId('-push', ['resolveEpochProbemap|' sourceKey(docIds{k}, bodies{k})]);
    report.epochfiles_ingested_seen = report.epochfiles_ingested_seen + 1;
    % [manifest file list is file_paths]: every entry kind, counted per run
    report = countManifestEntries(report, bodies{k});
    b = bodies{k};
    sid = sessionIds{k};
    % [clamp mode of unrecorded probe dropped]: which sessions are ingested,
    % and which probes any of their probe-map rows names (modeRetire, below)
    ingestedSessions(char(sid)) = true;
    pmAll = probemapCharOf(b);
    if ~isempty(pmAll)
        rowsAll = parseProbemapRows(pmAll);
        for r = 1:numel(rowsAll)
            lidAll = probeLocalIdentifier(rowsAll(r).name, rowsAll(r).reference);
            if ~isempty(lidAll) && isKey(subjectIdByKey, epochKey(sid, lidAll))
                namedInstruments(subjectIdByKey(epochKey(sid, lidAll))) = true;
            end
        end
    end
    es = epochStringOf(b);
    if isempty(es) || ~isKey(epochIdByKey, epochKey(sid, es))
        report.refused_no_epoch = report.refused_no_epoch + 1;
        report.rename_skipped_no_epoch = report.rename_skipped_no_epoch + 1;
        epochFileKeptWhy = keepWhy(epochFileKeptWhy, docIds{k}, sprintf( ...
            'its epoch string "%s" names no epoch of its session (refused_no_epoch)', es));
        continue;     % no epoch -> cannot fill ingestion_manifest.epoch_id; stays
    end
    epochDocId = epochIdByKey(epochKey(sid, es));
    datestamp = baseField(b, 'creation_timestamp');
    if isempty(datestamp); datestamp = baseField(b, 'datestamp'); end
    if isempty(datestamp); datestamp = did2.convert.migrationTime(); end
    fnId = depValueOf(b, 'filenavigator_id');
    clockIds = {};
    if ~isempty(fnId) && isKey(readerIdByNavId, fnId)
        cak = archiveKey(sid, readerIdByNavId(fnId), es);
        if isKey(archiveIdxByKey, cak)
            if ~isKey(clockIdsByArchive, cak)
                aIdx = archiveIdxByKey(cak);
                arcB = bodies{aIdx};
                arcStamp = baseField(arcB, 'creation_timestamp');
                if isempty(arcStamp); arcStamp = baseField(arcB, 'datestamp'); end
                if isempty(arcStamp); arcStamp = datestamp; end
                % [every epoch clock time names its system's device] (T7, Jess
                % Haley, 2026-12-03): the archive's clocks are its rig's
                % (the system whose file navigator read it), owned by that
                % rig's device
                arcOwner = '';
                if did2.convert.timeModel(options.SchemaCache) && isKey(systemIdByNavId, fnId) ...
                        && isKey(deviceOfSystem, systemIdByNavId(fnId))
                    arcOwner = deviceOfSystem(systemIdByNavId(fnId));
                end
                [crefs, cstats] = did2.convert.epochClockReferences( ...
                    archiveEpochTable(arcB), char(epochDocId), char(sid), char(arcStamp), arcOwner);
                if did2.convert.timeModel(options.SchemaCache)
                    % THE TIME MODEL: an archive's clock is the epoch's time on
                    % that clock; where epochMint wrote it for one device (the
                    % same reading), it is that document
                    if ~tmOwnersRead; tmOwners = epochReadingOwners(bodies, classOf); tmOwnersRead = true; end
                    crefs = ownedByExtent(crefs, tmOwners, char(epochDocId), char(sid));
                end
                ids = cell(1, numel(crefs));
                for c = 1:numel(crefs)
                    ids{c} = char(did2.document.idOf(crefs{c}));
                    clockBodyById(ids{c}) = crefs{c};
                end
                clockIdsByArchive(cak) = ids;
                clockIdsByArchiveIdx(aIdx) = ids;
                if isKey(clockIdsByEpoch, char(epochDocId))
                    clockIdsByEpoch(char(epochDocId)) = [clockIdsByEpoch(char(epochDocId)), ids];
                else
                    clockIdsByEpoch(char(epochDocId)) = ids;
                end
                clockStatsByArchiveIdx(aIdx) = cstats;
                report.epoch_clock_archives_read = report.epoch_clock_archives_read + 1;
                report.epoch_clocks_stated = report.epoch_clocks_stated + cstats.stated;
                report.epoch_clocks_no_time = report.epoch_clocks_no_time + cstats.no_time;
                report.epoch_clocks_refused = report.epoch_clocks_refused + cstats.refused;
                report.epoch_clock_references_minted = ...
                    report.epoch_clock_references_minted + cstats.emitted;
            end
            clockIds = clockIdsByArchive(cak);
        end
    end

    % did-schema #88 (#73 review item 39): ingestion_manifest carries NO
    % serialized epochprobemap. Every row must have a home before the v1
    % document may be renamed; a row that does not decompose (an imaging row,
    % an unresolved type, a row naming no resolvable subject) keeps the WHOLE
    % v1 document as a passthrough, so the row is never silently dropped.
    rowsWithoutHome = 0;
    % [an epoch file kept for a malformed element is malformed]: of rowsWithoutHome, the
    % unwirable rows whose probe is a v1 element carried as malformed
    rowsMalformedDependency = 0;
    malformedElementIds = {};
    specObsIds = {};
    specManipIds = {};
    % [no stimulator manipulation on a carried row]: this document's
    % stimulator manipulations wait until every row is read, since whether
    % the document is carried whole is known only then. Per entry: {the
    % manipulation, its anchor id, its wiring id, the kept_* counter}
    pendingManips = cell(0, 4);
    pm = probemapCharOf(b);
    rowsPM = [];
    if ~isempty(pm); rowsPM = parseProbemapRows(pm); end
    % A probe listed in several rows of THIS probe map (B and Dab: a
    % stimulator once per marker channel) is one wiring: see severalRowsPlan
    % and THE WIRING below. groupOf{r} lists, for a row that leads its
    % (probe, system) group, every row of the group in row order; foldedInto(r)
    % is the leading row a later row of the group folds into (0: none);
    % disagree(r) marks a row of a probe whose rows disagree on anything but
    % the devicestring (it keeps its v1 document).
    [groupOf, foldedInto, disagree] = severalRowsPlan(rowsPM);
    for r = 1:numel(rowsPM)
        report.probe_rows_total = report.probe_rows_total + 1;
        row = rowsPM(r);
        if foldedInto(r) > 0
            % [probe in several rows is one wiring]: this row's statement is
            % its leading row's (alike: same probe, type, subject and system)
            % and its channels are on that row's one wiring relation, after
            % the leading row's own, in row order
            report.wiring_several_rows_folded = report.wiring_several_rows_folded + 1;
            continue;
        end
        if isempty(row.subjectstring)
            report.rows_no_subjectstring = report.rows_no_subjectstring + 1;
            rowsWithoutHome = rowsWithoutHome + 1;
            continue;
        end
        subjKey = epochKey(sid, row.subjectstring);
        if ~isKey(subjectIdByKey, subjKey)
            report.refused_no_subject = report.refused_no_subject + 1;
            rowsWithoutHome = rowsWithoutHome + 1;
            continue;
        end
        subjectId = subjectIdByKey(subjKey);

        [entries, disposition] = localModality(row.type);
        switch disposition
            case 'stimulator'
                report.rows_stimulator = report.rows_stimulator + 1;
            case 'recording'
            case 'image_deferred'
                report.rows_image_deferred = report.rows_image_deferred + 1;
                rowsWithoutHome = rowsWithoutHome + 1;
                continue;
            otherwise    % 'unresolved' or anything unexpected
                report.rows_unresolved_modality = ...
                    report.rows_unresolved_modality + 1;
                rowsWithoutHome = rowsWithoutHome + 1;
                continue;
        end

        instrumentId = '';
        probeLocalId = probeLocalIdentifier(row.name, row.reference);
        probeKey = epochKey(sid, probeLocalId);
        if ~isempty(probeLocalId) && isKey(subjectIdByKey, probeKey)
            instrumentId = subjectIdByKey(probeKey);
        end

        acqSystemId = '';
        channels = emptyChannels();
        if ~isempty(row.devicestring)
            % the row, and, when it leads a probe's several rows on one
            % system, every row of that group in row order: their channels
            % are joined in that order, never sorted (NDI's
            % ndi.probe.getchanneldevinfo concatenates the matching rows'
            % channels in row order)
            members = groupOf{r};
            if isempty(members); members = r; end
            for mi = 1:numel(members)
                report.device_strings_seen = report.device_strings_seen + 1;
                [deviceNameM, channelsM, chanOk] = ...
                    parseDeviceString(rowsPM(members(mi)).devicestring);
                if mi == 1
                    deviceName = deviceNameM;
                    channels = channelsM;
                else
                    channels = [channels, channelsM]; %#ok<AGROW>
                end
                if chanOk
                    report.device_channels_parsed = report.device_channels_parsed + 1;
                else
                    report.device_channels_unparsable = ...
                        report.device_channels_unparsable + 1;
                end
            end
            if ~isempty(deviceName)
                dk = epochKey(sid, deviceName);
                if isKey(acqSystemIdByName, dk)
                    acqSystemId = acqSystemIdByName(dk);
                    report.device_acqsystem_resolved = ...
                        report.device_acqsystem_resolved + 1;
                else
                    % [rig minting with edges] (Jess Haley 2026-10-22, 2a): a
                    % system is only ever the one migrated from the rig's v1
                    % daqsystem, with its reader and navigator (a stated rig's
                    % reader_id and navigator_id, did2.convert.statedRigRows);
                    % a rig with no daqsystem document gets NO system (never a
                    % name-only one) and is counted, once per (session, rig)
                    report.device_acqsystem_unresolved = ...
                        report.device_acqsystem_unresolved + 1;
                    if ~isKey(rigsWithoutSystem, dk)
                        rigsWithoutSystem(dk) = true;
                        report.rigs_without_daqsystem = report.rigs_without_daqsystem + 1;
                    end
                end
            end
        end

        if isKey(anchorByEpochId, epochDocId)
            anchorId = anchorByEpochId(epochDocId);
        else
            anchor = mkEpochAnchor(epochDocId, sid, datestamp);
            anchorId = did2.document.idOf(anchor);
            anchorByEpochId(epochDocId) = anchorId;
            anchorBodyById(anchorId) = anchor;
            report.epoch_anchors_minted = report.epoch_anchors_minted + 1;
        end

        % THE WIRING (Decided by Jess Haley, 2026-11-01, did-schema
        % did_v2_go_forward_class_audit.md [probe wiring is a relation],
        % [wiring relation term]; replaces #73 item 56's shared
        % `acquisition_channels` document): the probe is `connected to`
        % (RO:0002170) the acquisition system by a directed_relation -- child
        % the probe, parent the system -- timed by the epoch's anchor, with one
        % condition per channel type (variable the registered channel-type
        % term of [channel types], value the matrix of that type's channel
        % numbers). One relation per (session, probe, system, epoch,
        % channels), shared by the row's statements, which name the system
        % directly (`acquisition_system_id`).
        % A row whose channels cannot be wired -- no probe entity to be the
        % child (an element carried as v1), or no system to be the parent (a
        % rig with no daqsystem) -- still gets its statements, but its
        % channels have no v2 home: the row counts as without a home, so the
        % v1 epochfiles_ingested is carried whole beside them and its
        % devicestring is never dropped (rows_unwirable). A channel type
        % outside the bound set is not invented into a condition: no relation,
        % and the row is counted (as before, when no acquisition_channels
        % document was minted for it).
        acId = '';
        if ~isempty(channels)
            if ~channelsBindable(channels)
                report.channels_unbindable_type = report.channels_unbindable_type + 1;
                report.channels_derived_read_mode = ...
                    report.channels_derived_read_mode + derivedReadModes(channels);
            elseif isempty(instrumentId) || isempty(acqSystemId)
                report.rows_unwirable = report.rows_unwirable + 1;
                rowsWithoutHome = rowsWithoutHome + 1;
                if isempty(instrumentId) && ~isempty(probeLocalId) ...
                        && isKey(malformedProbeByKey, probeKey)
                    % no probe entity because its v1 element was carried as
                    % malformed (carry-170), so the file is kept because of
                    % the element: [an epoch file kept for a malformed element
                    % is malformed]. This holds whatever subject the row
                    % names: a row naming another animal is unwirable for the
                    % same reason (Jess Haley, 2026-12-12, answering the build
                    % report: "All 25 cite carry-170 with the element id")
                    rowsMalformedDependency = rowsMalformedDependency + 1;
                    malformedElementIds{end+1} = malformedProbeByKey(probeKey).id; %#ok<AGROW>
                end
            elseif ~isKey(deviceOfSystem, acqSystemId)
                % the rig's configuration names no device: no parent to wire
                % to ([acquisition system is a device entity]; no fallback
                % to the configuration since [unnamed rig is malformed]),
                % so the row is unwirable, as a rig with no configuration is
                report.rows_unwirable = report.rows_unwirable + 1;
                report.rows_unwirable_rig_no_device = ...
                    report.rows_unwirable_rig_no_device + 1;
                rowsWithoutHome = rowsWithoutHome + 1;
            elseif disagree(r)
                % [probe in several rows is one wiring], guard (3): a probe
                % whose several rows disagree on anything but the devicestring
                % (its type, its subject) is not one wiring. Its rows keep
                % their statements and their v1 document, counted.
                report.wiring_several_rows_disagree = ...
                    report.wiring_several_rows_disagree + 1;
                rowsWithoutHome = rowsWithoutHome + 1;
            elseif typesInterleaved(channels)
                % one condition per channel type cannot hold 'ai1-4;di1;ai9':
                % the order of the groups (NDI's channel order) would be lost,
                % so the row keeps its v1 document, counted. For a probe in
                % several rows this is the JOINED list ('mk1', 'e1', 'mk2'):
                % those rows keep their v1 document too.
                report.wiring_types_interleaved = report.wiring_types_interleaved + 1;
                rowsWithoutHome = rowsWithoutHome + 1;
            else
                wiringTime = '';   % [wiring recorded once]: not per epoch
                ak = wiringKey(sid, instrumentId, acqSystemId, wiringTime, channels);
                if isKey(acIdByKey, ak)
                    acId = acIdByKey(ak);
                else
                    % the parent: the rig's device ([acquisition system is a
                    % device entity]); a rig with none was refused above
                    wiringParent = deviceOfSystem(acqSystemId);
                    report.wiring_parent_device = report.wiring_parent_device + 1;
                    acBody = mkWiring(instrumentId, wiringParent, channels, ...
                        anchorId, sid, datestamp);
                    acId = did2.document.idOf(acBody);
                    acIdByKey(ak) = acId;
                    acBodyById(acId) = acBody;
                    acRigById(acId) = char(wiringParent);
                    acKeyById(acId) = ak;
                    acSubjectById(acId) = char(subjectId);
                    report.wiring_relations_minted = ...
                        report.wiring_relations_minted + 1;
                end
                if numel(groupOf{r}) > 1
                    report.wiring_several_rows_merged = ...
                        report.wiring_several_rows_merged + 1;
                end
                held = {};
                if isKey(acEpochsById, acId); held = acEpochsById(acId); end
                if ~any(strcmp(held, char(epochDocId)))
                    held{end+1} = char(epochDocId); %#ok<AGROW>
                end
                acEpochsById(acId) = held;
                acSidById(acId) = char(sid);
                epochStringById(char(epochDocId)) = char(es);
            end
        end

        if strcmp(disposition, 'stimulator')
            if isempty(instrumentId)
                report.instrument_omitted = report.instrument_omitted + 1;
            else
                report.instrument_resolved = report.instrument_resolved + 1;
            end
            % [stimulator manipulation dropped] (Jess Haley, 2026-11-09,
            % did-schema did_v2_standing_wiring_plan.md): the
            % body-less per-epoch Stimulator manipulation is no longer
            % written, "except for a row that carries something the wiring
            % and the element do not". The row is read back from its wiring
            % relation (rig, channels) and its element (name, reference,
            % type, and its v1 subject_id, or what it is `derived_from`;
            % an `observes` relation from a pass 1 before [no observes
            % relation in v2] is read too)
            % ([probe map rows compared as a set]; NDI-matlab
            % ndi.vintage.ingestedEpochs, +roundtrip/private/manifestProbemap).
            % So the manipulation is still written for a row with no wiring
            % relation and a row whose subject is not its element's, when the
            % row's epoch is converted. A row whose type is not its
            % element's had a branch of its own (kept_other_type); since
            % [probe map type mismatch is malformed] (Jess Haley,
            % 2026-11-30) its element is carried whole in pass 1 (carry-170),
            % so only an element outside the batch could reach it, and it is
            % removed ([unreachable element branches removed], Jess Haley,
            % 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md;
            % 0 in every corpus). The census (VH-Lab/DID-matlab#486, 2026-11-30)
            % finds no row of another subject in any corpus: the 25 Dab bath
            % rows that name a second rat (bath_230616_BNSTIII_a,
            % bath_230620_BNSTIII_a) belong to elements carried whole under
            % carry-170 ([element whose probe maps name another subject is
            % malformed]), so they have no wiring, and no carry row covers a
            % row whose type is not its element's. A row whose v1
            % epochfiles_ingested is carried whole writes none: the carried
            % document already holds it ([no stimulator manipulation on a
            % carried row], Jess Haley, 2026-11-30); see pendingManips,
            % decided after the last row.
            if isempty(acId)
                keptAs = 'stimulator_manipulations_kept_no_wiring';
            elseif ~((isKey(elementSubjectOf, char(instrumentId)) ...
                    && strcmp(elementSubjectOf(char(instrumentId)), subjectId)) ...
                    || isKey(observesIdxByPair, [char(instrumentId) '|' char(subjectId)]) ...
                    || (isKey(derivedParent, instrumentId) ...
                    && strcmp(derivedParent(instrumentId), subjectId)))
                keptAs = 'stimulator_manipulations_kept_other_subject';
            else
                report.stimulator_manipulations_not_written = ...
                    report.stimulator_manipulations_not_written + 1;
                wiringOnlyRows(end+1, :) = {acId, anchorId}; %#ok<AGROW>
                continue;
            end
            manip = mkManipulation(row.type, subjectId, instrumentId, ...
                anchorId, sid, datestamp, acqSystemId);
            pendingManips(end+1, :) = {manip, anchorId, acId, keptAs}; %#ok<AGROW>
            continue;
        end

        modeMethod = recordingModeMethod(row.type);
        if ~isempty(modeMethod)
            report.mode_methods_written = report.mode_methods_written + numel(entries);
        end
        for e = 1:numel(entries)
            obs = mkObservation(entries(e), subjectId, instrumentId, ...
                oneTime([{anchorId}, clockIds]), sid, datestamp, acqSystemId, modeMethod);
            newBodies{end+1} = obs;                 %#ok<AGROW>
            specObsIds{end+1} = did2.document.idOf(obs);        %#ok<AGROW>
            if ~isempty(instrumentId)
                obsPairById(did2.document.idOf(obs)) = [char(instrumentId) '|' char(subjectId)];
                modeNodeByObsId(did2.document.idOf(obs)) = modeNodeOf(modeMethod);
                rk = recKey(instrumentId, epochDocId, entries(e).class, entries(e).mixin);
                if ~isKey(recByInstrEpoch, rk); recByInstrEpoch(rk) = did2.document.idOf(obs); end
            end
            newGroupAnchor{end+1} = anchorId;       %#ok<AGROW>
            newGroupAc{end+1} = acId;               %#ok<AGROW>
            newGroupClock{end+1} = clockIds;        %#ok<AGROW>

            if ~isempty(instrumentId)
                tk = obs30TripleKey(subjectId, instrumentId, entries(e).class, entries(e).mixin);
                if isKey(obs30ByTriple, tk)
                    hits = obs30ByTriple(tk);
                    if isscalar(hits)
                        obs30Id = docIds{hits{1}};
                        if ~isempty(obs30Id) && ~any(strcmp(obs30Id, retire30Ids))
                            retire30Ids{end+1} = obs30Id;         %#ok<AGROW>
                            retireReplacementIds(obs30Id) = {did2.document.idOf(obs)};
                            anchorId30 = depValueOf(bodies{hits{1}}, 'time_reference_id');
                            if ~isempty(anchorId30)
                                retire30AnchorCand(anchorId30) = {obs30Id};
                            end
                        elseif ~isempty(obs30Id) && isKey(retireReplacementIds, obs30Id)
                            retireReplacementIds(obs30Id) = ...
                                [retireReplacementIds(obs30Id), {did2.document.idOf(obs)}];
                        end
                    elseif numel(hits) > 1
                        report.retire_skipped_ambiguous = ...
                            report.retire_skipped_ambiguous + 1;
                    end
                else
                    report.retire_no_match = report.retire_no_match + 1;
                end
            end
        end
        if isempty(instrumentId)
            report.instrument_omitted = report.instrument_omitted + numel(entries);
        else
            report.instrument_resolved = report.instrument_resolved + numel(entries);
        end
    end

    % [no stimulator manipulation on a carried row] (Jess Haley, 2026-11-30,
    % did-schema docs/plans/did_v2_go_forward_class_audit.md;
    % VH-Lab/DID-matlab#486): "When a stimulator probe-map row's
    % epochfiles_ingested document is carried whole as v1, ... writes no
    % stimulator manipulation for it, because the carried document already
    % holds the row." The document is carried whole when it is not retired
    % (the guard below: no filenavigator_id, or a row without a home); a
    % file no surviving body holds is found after validation
    % (retireDecision).
    srcCarried = isempty(fnId) || rowsWithoutHome > 0;
    for pmi = 1:size(pendingManips, 1)
        if srcCarried
            report.stimulator_manipulations_not_written_row_carried = ...
                report.stimulator_manipulations_not_written_row_carried + 1;
            continue;
        end
        [manip, mAnchor, mAc, keptAs] = pendingManips{pmi, :};
        report.(keptAs) = report.(keptAs) + 1;
        newBodies{end+1} = manip;              %#ok<AGROW>
        newGroupAnchor{end+1} = mAnchor;       %#ok<AGROW>
        newGroupAc{end+1} = mAc;               %#ok<AGROW>
        newGroupClock{end+1} = {};             %#ok<AGROW>
        specManipIds{end+1} = did2.document.idOf(manip);   %#ok<AGROW>
        manipSrcById(char(did2.document.idOf(manip))) = char(docIds{k});
    end

    if ~isempty(specObsIds)
        specAnchor = '';
        if isKey(anchorByEpochId, epochDocId); specAnchor = anchorByEpochId(epochDocId); end
        epochSpecs(end+1) = struct('src', k, 'obsIds', {specObsIds}, ...
            'sid', sid, 'datestamp', datestamp, 'epochString', es, ...
            'navId', fnId, 'anchorId', specAnchor, 'clockIds', {clockIds}); %#ok<AGROW>
    end
    if ~isempty(specManipIds)
        stimSpecs(end+1) = struct('manipIds', {specManipIds}, 'sid', sid, ...
            'epochString', es, 'navId', fnId); %#ok<AGROW>
    end

    if isempty(fnId)
        report.rename_skipped_no_filenavigator = ...
            report.rename_skipped_no_filenavigator + 1;
        epochFileKeptWhy = keepWhy(epochFileKeptWhy, docIds{k}, sprintf( ...
            'epoch "%s" has no filenavigator_id (rename_skipped_no_filenavigator)', es));
    elseif rowsWithoutHome > 0
        report.rename_skipped_rows_without_home = ...
            report.rename_skipped_rows_without_home + 1;
        epochFileKeptWhy = keepWhy(epochFileKeptWhy, docIds{k}, sprintf( ...
            ['%d of the %d probe-map row(s) of epoch "%s" have no home ' ...
            '(rename_skipped_rows_without_home)'], rowsWithoutHome, numel(rowsPM), es));
        if rowsMalformedDependency == rowsWithoutHome && ~isempty(docIds{k})
            % every row without a home is a row of an element carried as
            % malformed: the document is kept only because of it
            % ([an epoch file kept for a malformed element is malformed])
            epochFileMalformed(char(docIds{k})) = strjoin(unique(malformedElementIds, 'stable'), ', ');
        end
    elseif ~isempty(manifestNonPathEntries(b))
        % [manifest file list is file_paths] (Jess Haley, 2026-12-01): "the
        % build refuses, rather than drops, a non-path entry"; the document
        % is kept whole and counted (carry-190)
        report.rename_skipped_non_path_entry = ...
            report.rename_skipped_non_path_entry + 1;
        epochFileKeptWhy = keepWhy(epochFileKeptWhy, docIds{k}, sprintf( ...
            ['epoch "%s" lists a file entry that is not a path: %s ' ...
            '(rename_skipped_non_path_entry)'], es, ...
            strjoin(manifestNonPathEntries(b), ', ')));
    elseif ~isKey(systemIdByNavId, fnId)
        % [clock alignment edge names] (2) (Jess Haley, 2026-12-11): the
        % manifest points at its rig's device; a navigator no converted rig
        % names leaves the epoch's files with no device to point at
        report.rename_skipped_no_rig_device = report.rename_skipped_no_rig_device + 1;
        epochFileKeptWhy = keepWhy(epochFileKeptWhy, docIds{k}, sprintf( ...
            ['epoch "%s": no converted rig names its filenavigator %s, so no ' ...
            'device is its acquisition system (rename_skipped_no_rig_device)'], es, fnId));
    else
        % [ingested epochs keep their source files] (Decided by Jess Haley,
        % 2026-12-29, did-schema docs/plans/did_v2_go_forward_class_audit.md;
        % [files belong to the data they hold]): no ingestion_manifest is
        % written. Every row has a home, so the document is a candidate to
        % RETIRE: it goes once every original file it lists is on a
        % surviving by-location body of its epoch (retireDecision, below)
        report.epochfiles_retire_candidates = report.epochfiles_retire_candidates + 1;
        retireCandBySrcId(docIds{k}) = struct('k', k, 'epoch_id', epochDocId, ...
            'device_id', char(systemIdByNavId(fnId)), ...
            'paths', {originalPaths(b)}, 'statement_ids', {[specObsIds, specManipIds]});
    end
end
did2.convert.mintId('-popto', mintDepth + 1);   % back to the run's context

% ---- the element_epoch dissolution (F1, D2) -----------------------------
% Decided by Jess Haley, 2026-10-22 [epoch dissolution before merge] (F1,
% did-schema V_eta_epoch_plan.md, building TEAM-SIGN-OFF [epoch] 2026-08-08 /
% 2026-08-17 and its AMENDMENT 1), with [spike trains as epoch bodies] and
% [spike train variable] (Jess Haley, 2026-10-21,
% V_eta_recording_observation_plan.md). A v1 element_epoch (here
% acquisition_epoch, its interim name) is ONE element's slice of one epoch: its
% own clock extent and its own .vhsb payload. It DISSOLVES into
%   - ONE observation per (element, epoch), base.id PRESERVED (the v1
%     element_epoch id, so `ensemble.element_epoch_id` and any other inbound
%     edge keeps resolving), entity = the element entity, instrument = the
%     element it was derived from (its `derived_from` parent), `data_body` true;
%   - its OWN relative_time_reference onto the minted `epoch` entity, built
%     from the v1 t0_t1 + epoch_clock (clock, start t0, end t1): the spike
%     times in the body are readings of that clock;
%   - the .vhsb, carried as attached, as the observation's data body
%     (opaque_body, `body_data_0`; the NDI second pass,
%     ndi.migrate.internal.epochSeriesBodies, re-describes it as a sampled_body
%     with complete extents when the bytes are on the computer doing the
%     migration -- a document-only corpus never has them).
% and the acquisition_epoch LEAVES the batch once all three survived
% validation. One statement per epoch, not one per element: the
% time_reference_id family on an interaction names ONE extent (interaction.json),
% so twelve epochs cannot share one statement's anchor.
%
% KEYED ON THE ELEMENT `type`, never on spikes (AMENDMENT 1: the .vhsb is a
% generic (timepoints, datapoints) series). derivedSeriesKind is the one table;
% a type with no decided row keeps its acquisition_epoch, counted by type.
% THE JH ROWS LEFT (Decided by Jess Haley, 2026-10-26 [dataset audit batch 1
% and 2] (1), did-schema V_eta_go_forward_class_audit.md, superseding [JH
% position and distance] for the generic stage): a Haley `position` / `distance`
% epoch has no row here, so it keeps its acquisition_epoch, counted by type; the
% Haley v2 import makes the worm tracks.
seriesGroups = containers.Map('KeyType', 'double', 'ValueType', 'any');  % k -> {stmt ids}
% [device clocks on one epoch] (Jess Haley, 2026-10-26): an acquisition_epoch
% whose extent did2.convert.epochMint could not tie to exactly one acquisition
% system (or the second of two sources disagreeing about one system's clock) is
% CARRIED: it is kept whole, never dissolved, so its extent is not lost.
extentCarried = containers.Map('KeyType', 'char', 'ValueType', 'logical');
if isfield(result, 'epoch_mint') && isstruct(result.epoch_mint) ...
        && isfield(result.epoch_mint, 'epoch_extent_carried_source_ids')
    ids = result.epoch_mint.epoch_extent_carried_source_ids;
    if ischar(ids); ids = {ids}; end
    for i = 1:numel(ids)
        if ~isempty(ids{i}); extentCarried(char(ids{i})) = true; end
    end
end
for i = 1:numel(acqEpochIdx)
    k = acqEpochIdx(i);
    b = bodies{k};
    % the ids minted for this source derive from its id (did2.convert.mintId;
    % practice (b) of [migration reliability practices], Jess Haley,
    % 2026-10-26), keyed apart from the ids v1_to_v2 minted for the same
    % source, whose ordinals this context does not continue
    did2.convert.mintId('-popto', mintDepth + 1);
    did2.convert.mintId('-push', ['resolveEpochProbemap|' sourceKey(docIds{k}, bodies{k})]);
    report.acquisition_epoch_seen = report.acquisition_epoch_seen + 1;
    if isKey(extentCarried, docIds{k})
        report.acquisition_epoch_kept_extent_carried = ...
            report.acquisition_epoch_kept_extent_carried + 1;
        continue;
    end
    elId = depValueOf(b, 'element_id');
    elType = '';
    if ~isempty(elId) && isKey(elementTypeById, elId); elType = elementTypeById(elId);
    elseif ~isempty(elId) && isKey(kindTypeById, elId); elType = kindTypeById(elId);
    elseif ~isempty(elId) && isKey(unitTypeById, elId); elType = unitTypeById(elId); end
    kind = derivedSeriesKind(elType);
    if strcmp(elType, 'ensemble')
        % An ensemble element's epoch holds the COMBINED (times, neuron)
        % bytes. Decided by Jess Haley, 2026-10-22 [no ensemble cache]: not
        % kept as a cache, and "dropped only after every member neuron's
        % train is verified present for that epoch" -- a check over the
        % ensemble map, which ndi.migrate.internal.ensembleMembership makes
        % (and drops this document with the map when it passes). Here,
        % unverified, it stays, counted.
        report.acquisition_epoch_kept_ensemble_unverified = ...
            report.acquisition_epoch_kept_ensemble_unverified + 1;
        continue;
    end
    if isempty(kind)
        report.acquisition_epoch_kept_type_undecided = ...
            report.acquisition_epoch_kept_type_undecided + 1;
        report.acquisition_epoch_kept_types = tallyName( ...
            report.acquisition_epoch_kept_types, firstNonEmptyChar(elType, 'no-element-type'));
        continue;
    end
    if strcmp(elType, 'spikes')
        report.spike_epochs_seen = report.spike_epochs_seen + 1;
    end
    sid = sessionIds{k};
    es = archiveEpochOf(b);
    if isempty(es) || ~isKey(epochIdByKey, epochKey(sid, es))
        report.spike_refused_no_epoch = report.spike_refused_no_epoch + strcmp(elType, 'spikes');
        report.acquisition_epoch_kept_no_epoch = report.acquisition_epoch_kept_no_epoch + 1;
        continue;
    end
    if isempty(vhsbFileInfo(b))
        report.spike_epochs_no_file = report.spike_epochs_no_file + strcmp(elType, 'spikes');
        report.acquisition_epoch_kept_no_file = report.acquisition_epoch_kept_no_file + 1;
        continue;
    end
    [clk, t0, t1] = epochLocalClock(b);
    if isempty(clk)
        % no dev_local_time record: an offset "from the epoch" is defined
        % only on the epoch's own clock. Its other clocks (JH's
        % exp_global_time) are the epoch's own extents, minted onto the epoch
        % entity by did2.convert.epochMint (#60 option A) from this document.
        report.acquisition_epoch_kept_clock = report.acquisition_epoch_kept_clock + 1;
        continue;
    end
    % about the element, with the element it was derived from as instrument
    entityId = elId;
    instrumentId = '';
    if isKey(derivedParent, elId); instrumentId = derivedParent(elId); end
    epochDocId = epochIdByKey(epochKey(sid, es));
    datestamp = baseField(b, 'creation_timestamp');
    if isempty(datestamp); datestamp = baseField(b, 'datestamp'); end
    if isempty(datestamp); datestamp = did2.convert.migrationTime(); end
    % THE TIME MODEL (did-schema #306): the epoch's time on its device
    % clock ([epoch device-clock reading]), the SAME document as the
    % device's extent epochMint wrote for that reading ([an epoch keeps a
    % time per clock]), so the series names it; its owner is that
    % extent's device, or none when no one extent states this reading
    if ~tmOwnersRead; tmOwners = epochReadingOwners(bodies, classOf); tmOwnersRead = true; end
    rk = readingKeyOf(char(epochDocId), struct('start', struct('seconds', t0), ...
        'end', struct('seconds', t1)));
    owner = '';
    if isKey(tmOwners, rk) && isscalar(tmOwners(rk))
        o = tmOwners(rk); owner = o{1};
        report.element_epoch_anchors_owner_from_extent = ...
            report.element_epoch_anchors_owner_from_extent + 1;
    end
    anchor = did2.convert.epochTime(char(epochDocId), clk, t0, t1, 'Owner', owner, ...
        'SessionId', char(sid), 'CreationTimestamp', char(datestamp), ...
        'FoldedId', did2.convert.mintId('build:relative_time_reference'));
    if isempty(anchor)
        report.acquisition_epoch_kept_clock = report.acquisition_epoch_kept_clock + 1;
        continue;
    end
    anchorId = did2.document.idOf(anchor);
    % keyed per series (its own extent), so the group carry below treats it as
    % any other anchor: alive only if validated, emitted only if referenced
    anchorByEpochId(['element_epoch|' docIds{k}]) = anchorId;
    anchorBodyById(anchorId) = anchor;
    report.element_epoch_anchors_minted = report.element_epoch_anchors_minted + 1;
    common = {'DataBody', true, 'TimeReferenceIds', {anchorId}, ...
        'InstrumentId', char(instrumentId), ...
        'SessionId', char(sid), 'CreationTimestamp', char(datestamp), 'Validate', false};
    group = {};
    for j = 1:numel(kind.statements)
        st = kind.statements(j);
        args = [common, {'ValueKind', st.valueKind}];
        if j == 1; args = [args, {'Id', char(docIds{k})}]; end %#ok<AGROW>
        if ~isempty(st.method)
            args = [args, {'Method', st.method}]; %#ok<AGROW>
            if ~isempty(st.methodParameters)
                args = [args, {'MethodParameters', st.methodParameters}]; %#ok<AGROW>
            end
        end
        if ~isempty(st.conditions); args = [args, {'Conditions', st.conditions}]; end %#ok<AGROW>
        stmt = did2.build.statement(kind.className, char(entityId), st.variable, [], args{:});
        newBodies{end+1} = stmt;             %#ok<AGROW>
        newGroupAnchor{end+1} = anchorId;    %#ok<AGROW>
        newGroupAc{end+1} = '';              %#ok<AGROW> no channels
        newGroupClock{end+1} = {};           %#ok<AGROW> its own anchor states its clock
        spikeObsIds(did2.document.idOf(stmt)) = k;
        spikeAnchorByObs(did2.document.idOf(stmt)) = anchorId;
        seriesKindById(did2.document.idOf(stmt)) = st.counter;
        group{end+1} = did2.document.idOf(stmt); %#ok<AGROW>
    end
    seriesGroups(k) = group;
    if ~isempty(instrumentId)
        report.spike_instrument_resolved = report.spike_instrument_resolved + 1;
    end
end
did2.convert.mintId('-popto', mintDepth + 1);   % back to the run's context

report.archive_docs_inspected = numel(archiveIdxAll);
report.metadata_archives_inspected = numel(metaArchiveIdxAll);
pyraviewOwners = pyraviewOwnerIndex(bodies, classOf, kindOf, docIds, sampledIdx);
report.pyraview_observations_seen = double(pyraviewOwners.Count);

% [sorter input] (Jess Haley, 2026-10-21; did-schema
% V_eta_go_forward_class_audit.md): a spike-sorter output -- the calculation
% with the `label` value kind and variable 'spike cluster assignment' that
% +migrators_j/jrclust_clusters and jSorterOutput emit, about the sorted
% electrode -- "takes as its input the per-epoch recording observations of
% the electrode it sorted, when they exist, falling back to the electrode
% entity when they do not". Those observations are emitted HERE (the electrode
% is their instrument), so the input edges are added here; the fallback is the
% calculation's own entity_id (the electrode), with no input_id, because
% `input_id` is typed to statements, never an entity (calculation.json).
sorterIdx = [];
for k = 1:n
    if strcmp(classOf{k}, 'calculation') && strcmp(kindOf{k}, 'label') ...
            && isSorterVariable(bodies{k})
        sorterIdx(end+1) = k; %#ok<AGROW>
    end
end
report.sorter_calculations_seen = numel(sorterIdx);
% [spike waveforms built now] D1: the two calculations +migrators_j/spikewaves
% emits, about the element, variable GO:0001508 "action potential", value
% kind `time` (the spike times) or `voltage` (the waveforms)
spikeCalcIdx = [];
for k = 1:n
    if strcmp(classOf{k}, 'calculation') && any(strcmp(kindOf{k}, {'time', 'voltage'})) ...
            && isSpikeVariable(bodies{k})
        spikeCalcIdx(end+1) = k; %#ok<AGROW>
    end
end
report.spike_calculations_seen = numel(spikeCalcIdx);

% An archive's clock references are minted whenever its epochtable is read;
% the stimulus-log owners (stimulusLogOwners, below) need them validated even
% when no statement or wiring was made, e.g. an epoch whose v1
% epochfiles_ingested is carried whole and writes no stimulator manipulation
% ([no stimulator manipulation on a carried row], Jess Haley, 2026-11-30).
% Before that decision such an epoch's manipulations kept this pass running.
haveClockRefs = clockBodyById.Count > 0;
if isempty(newBodies) && isempty(wiringOnlyRows) && ~haveClockRefs
    % nothing emitted: no archive file has a new owner, and no pyraview has a
    % recording observation to move to -- both kept, and counted as such
    report.archive_docs_kept_unowned_files = report.archive_docs_inspected;
    report.archive_files_unowned = countArchiveFiles(bodies, archiveIdxAll);
    for i = 1:numel(archiveIdxAll)
        archiveKeptWhy = keepWhy(archiveKeptWhy, docIds{archiveIdxAll(i)}, ...
            ['this pass converted nothing, so no file it holds has a new owner ' ...
            '(archive_docs_kept_unowned_files)']);
    end
    report.metadata_archives_carried_for_ndi = report.metadata_archives_inspected;
    report.pyraview_kept_no_recording_observation = report.pyraview_observations_seen;
    report.sorter_input_fallback_entity = report.sorter_calculations_seen;
    report.spike_calculation_input_fallback = report.spike_calculations_seen;
    % [patch element type no longer built], [element type not rebuilt
    % carries the element] (Jess Haley, 2026-11-30): with nothing emitted
    % no recording rebuilds a word, so a deferred statement is dropped where
    % the probe never recorded ([clamp mode of unrecorded probe dropped])
    % and, where a row names the probe, quarantined unbuilt (pass 1 deferred
    % it expecting its recordings; none was made). It is never built.
    keptEarly = {};
    earlyEnts = deferredTypes.keys;
    for i = 1:numel(earlyEnts)
        report.mode_statements_seen = report.mode_statements_seen + 1;
        if isKey(namedInstruments, earlyEnts{i})
            keptEarly{end+1} = deferredTypes(earlyEnts{i}); %#ok<AGROW>
        else
            report.mode_statements_dropped_unrecorded = ...
                report.mode_statements_dropped_unrecorded + 1;
        end
    end
    [report, result] = quarantineNotCarried(keptEarly, report, result);
    % [ingested epochs keep their source files]: with nothing made, no body
    % or statement of its epoch holds a retire candidate, so it is kept
    candIds = retireCandBySrcId.keys;
    for i = 1:numel(candIds)
        report.retire_kept_nothing_made = report.retire_kept_nothing_made + 1;
        epochFileKeptWhy = keepWhy(epochFileKeptWhy, candIds{i}, ...
            ['no body or statement of its epoch was made of it, so nothing ' ...
            'holds its epoch''s files (retire_kept_nothing_made)']);
    end
    % [kept epoch-file documents cite carry rows]: nothing was retired, so
    % every epochfiles_ingested and archive is kept as it came
    [keptNotes, report] = keptCarryNotes(true(1, n), docIds, classOf, epochFileKeptWhy, ...
        archiveKeptWhy, passOneCarried, {}, report, epochFileMalformed);
    result = noteKeptCarries(result, keptNotes);
    if ~isempty(keptEarly)
        result.summary = recountSummary(result);
    end
    result.epoch_probemap_fold = report;
    return;
end

% --- validate the OBSERVATIONS + anchors: quarantines here are REAL --------
% Observations + their epoch anchors go through together, so an observation's
% `time_reference_1` names a document present in the same batch. Cross-batch
% edges (subject_id, instrument_id) point OUTSIDE this rebuild set, exactly as
% resolveSessionAnchors' relative_to does -- v1_to_v2's per-batch validate does
% not resolve references (that is the corpus orphan gate), so this is fine.
% A quarantined observation is a defect and propagates to the 0-quarantine gate.
groupBodies = {};
groupTimeOfAc = containers.Map('KeyType', 'char', 'ValueType', 'char');
groupDocsOfTime = containers.Map('KeyType', 'char', 'ValueType', 'any');
if acEpochsById.Count > 0
    % validated with the wirings below, and emitted with a wiring that
    % survives (not in newBodies, which is indexed alike with newGroupAnchor)
    [acBodyById, groupBodies, gStats, groupTimeOfAc, groupDocsOfTime, acOfEpoch, cloneOrigin, ...
        acEpochsById, acSidById] = groupWirings(acBodyById, acEpochsById, acSidById, ...
        epochStringById, acRigById, acKeyById, anchorByEpochId);
    report.wiring_relations_grouped = report.wiring_relations_grouped + gStats.grouped;
    report.wiring_epoch_groups_minted = report.wiring_epoch_groups_minted + gStats.groups;
    report.wiring_group_memberships = report.wiring_group_memberships + gStats.members;
    report.wiring_rig_setups = report.wiring_rig_setups + gStats.setups;
    report.wiring_setup_epochs = report.wiring_setup_epochs + gStats.setup_epochs;
    report.wiring_setups_multi_epoch = report.wiring_setups_multi_epoch + gStats.setups_multi;
    report.wiring_setup_epochs_shared = report.wiring_setup_epochs_shared + gStats.setup_epochs_shared;
    report.wiring_relations_per_setup = report.wiring_relations_per_setup + gStats.split;
    report.wiring_relations_minted = report.wiring_relations_minted + gStats.split;
    % a wiring held across a rewiring is one relation per rig setup
    % (groupWirings): each body, and each wiring-only row, names the relation
    % of its own epoch's setup, so it survives with that relation
    epochOfAnchorId = containers.Map('KeyType', 'char', 'ValueType', 'char');
    aks = anchorByEpochId.keys;
    for a = 1:numel(aks)
        if ~startsWith(aks{a}, 'element_epoch|')
            epochOfAnchorId(anchorByEpochId(aks{a})) = aks{a};
        end
    end
    for j = 1:numel(newGroupAc)
        newGroupAc{j} = setupWiringOf(newGroupAc{j}, newGroupAnchor{j}, epochOfAnchorId, acOfEpoch);
    end
    for j = 1:size(wiringOnlyRows, 1)
        wiringOnlyRows{j, 1} = setupWiringOf(wiringOnlyRows{j, 1}, wiringOnlyRows{j, 2}, ...
            epochOfAnchorId, acOfEpoch);
    end
    cks = cloneOrigin.keys;
    for c = 1:numel(cks)
        orig = cloneOrigin(cks{c});
        if isKey(acSubjectById, orig); acSubjectById(cks{c}) = acSubjectById(orig); end
    end
end
producedById = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isempty(newBodies) || ~isempty(wiringOnlyRows) || haveClockRefs
    anchorBodies = anchorBodyById.values;
    acBodies = acBodyById.values;
    clockBodies = clockBodyById.values;
    out = did2.convert.v1_to_v2([newBodies, anchorBodies(:)', acBodies(:)', clockBodies(:)', ...
        reshape(groupBodies, 1, [])], ...
        'Validate',      options.Validate, ...
        'SchemaCache',   options.SchemaCache, ...
        'TargetVersion', options.TargetVersion);
    report.fold_quarantined = numel(out.quarantine);
    if ~isempty(out.quarantine)
        if isfield(result, 'quarantine') && ~isempty(result.quarantine)
            result.quarantine = [result.quarantine, out.quarantine];
        else
            result.quarantine = out.quarantine;
        end
    end
    % Match on base.id, not position: a quarantined body leaves no slot.
    for k = 1:numel(out.migrated)
        try
            producedById(did2.document.idOf(out.migrated{k})) = out.migrated{k};
        catch
        end
    end
end

% --- carry ALL-OR-NOTHING per epoch group ---------------------------------
% An observation references its anchor; if the anchor quarantined, its whole
% group is withheld (mirror epochMint's carry). An observation that quarantined
% while its anchor survived is dropped alone. An anchor is emitted only if at
% least one observation pointing at it survived.
anchorAlive = containers.Map('KeyType', 'char', 'ValueType', 'logical');
anchorKeys = anchorByEpochId.values;
for a = 1:numel(anchorKeys)
    aid = anchorKeys{a};
    anchorAlive(aid) = isKey(producedById, aid);
end
anchorHasSurvivor = containers.Map('KeyType', 'char', 'ValueType', 'logical');
acHasSurvivor = containers.Map('KeyType', 'char', 'ValueType', 'logical');
clockHasSurvivor = containers.Map('KeyType', 'char', 'ValueType', 'logical');

emittedNewIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
recIdsByInstr = containers.Map('KeyType', 'char', 'ValueType', 'any');   % electrode -> its recording observations
recIdsByInstrEpoch = containers.Map('KeyType', 'char', 'ValueType', 'any');   % electrode|epoch -> its recording observations
epochOfAnchor = containers.Map('KeyType', 'char', 'ValueType', 'char');   % a recording row's epoch anchor -> its epoch
aKeys = anchorByEpochId.keys;
for a = 1:numel(aKeys)
    if ~startsWith(aKeys{a}, 'element_epoch|')
        epochOfAnchor(anchorByEpochId(aKeys{a})) = aKeys{a};
    end
end
appended = {};
for j = 1:numel(newBodies)
    id = did2.document.idOf(newBodies{j});
    aid = newGroupAnchor{j};
    if ~anchorAlive(aid); continue; end          % group withheld: anchor died
    if ~isKey(producedById, id); continue; end    % this body quarantined
    acId = newGroupAc{j};
    if ~isempty(acId) && ~isKey(producedById, acId); continue; end  % its wiring died
    cids = newGroupClock{j};
    if ~all(cellfun(@(c) isKey(producedById, c), cids))
        % a clock reference it names quarantined: withheld, so it never
        % names a missing document; its epoch's files then have no new
        % owner and the v1 archive (which states the clock) is kept
        report.observations_withheld_clock = report.observations_withheld_clock + 1;
        continue;
    end
    for c = 1:numel(cids); clockHasSurvivor(cids{c}) = true; end
    appended{end+1} = producedById(id); %#ok<AGROW>
    % newBodies carries BOTH the recording observations and the stimulator
    % manipulations (#66 increment 3). Count each into its own counter, by the
    % base.name the mint sites set, so a manipulation is never counted as an
    % observation. Both are survivor-counts (post-validation).
    if strcmp(newBodies{j}.document_class.class_name, 'manipulation')
        report.manipulations_emitted = report.manipulations_emitted + 1;
    elseif isKey(spikeObsIds, id)
        c = seriesKindById(id);
        report.(c) = report.(c) + 1;
        if strcmp(c, 'spike_trains_emitted')
            if did2.convert.isSpikeTimesObservation(newBodies{j}, entityById)
                report.spike_trains_subject_unit = report.spike_trains_subject_unit + 1;
            else
                report.spike_trains_subject_other = report.spike_trains_subject_other + 1;
            end
        end
    else
        report.observations_emitted = report.observations_emitted + 1;
        if did2.convert.hasSpikeTimesVariable(newBodies{j})
            report.spike_time_recordings_emitted = report.spike_time_recordings_emitted + 1;
        end
        instr = depValueOf(newBodies{j}, 'instrument_id');
        if ~isempty(instr)
            if isKey(recIdsByInstr, instr)
                recIdsByInstr(instr) = [recIdsByInstr(instr), {id}];
            else
                recIdsByInstr(instr) = {id};
            end
            if isKey(epochOfAnchor, aid)
                ek = [instr '|' epochOfAnchor(aid)];
                if isKey(recIdsByInstrEpoch, ek)
                    recIdsByInstrEpoch(ek) = [recIdsByInstrEpoch(ek), {id}];
                else
                    recIdsByInstrEpoch(ek) = {id};
                end
            end
        end
    end
    emittedNewIds(id) = true;
    anchorHasSurvivor(aid) = true;
    if ~isempty(acId); acHasSurvivor(acId) = true; end
end
% a stimulator row that writes no manipulation ([stimulator manipulation
% dropped]) keeps its wiring relation and its epoch anchor, which hold it
for j = 1:size(wiringOnlyRows, 1)
    [acId, aid] = wiringOnlyRows{j, :};
    if anchorAlive(aid) && isKey(producedById, acId)
        anchorHasSurvivor(aid) = true;
        acHasSurvivor(acId) = true;
    end
end
acKeys = acHasSurvivor.keys;
for a = 1:numel(acKeys)
    appended{end+1} = producedById(acKeys{a}); %#ok<AGROW>
end
% a surviving wiring of an epoch group brings its group, the epochs'
% memberships and the group's time, once each (#484 W1, W2)
groupEmitted = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for a = 1:numel(acKeys)
    if ~isKey(groupTimeOfAc, acKeys{a}); continue; end
    tId = groupTimeOfAc(acKeys{a});
    if isKey(groupEmitted, tId); continue; end
    groupEmitted(tId) = true;
    gIds = groupDocsOfTime(tId);
    for g = 1:numel(gIds)
        if isKey(producedById, gIds{g})
            appended{end+1} = producedById(gIds{g}); %#ok<AGROW>
        end
    end
end
% Clock references: emitted where a surviving observation names them, or
% where a bath epochMint left waiting will name it (waitingBaths, below:
% [a bath on an epoch names the epoch's time on its clock], R4). An epoch
% whose probe map holds only the stimulator has no recording observation to
% name its time, and the bath would otherwise find none.
[clockHasSurvivor, report] = clocksNamedByWaitingBaths(result, clockHasSurvivor, ...
    clockIdsByEpoch, clockBodyById, producedById, epochIdByKey, report, ...
    options.KeepEpochTimesFor);
clockKeys = clockHasSurvivor.keys;
for a = 1:numel(clockKeys)
    appended{end+1} = producedById(clockKeys{a}); %#ok<AGROW>
end
report.epoch_clock_references_emitted = numel(clockKeys);
% Anchors: emit only where a surviving observation references them.
for a = 1:numel(anchorKeys)
    aid = anchorKeys{a};
    if isKey(anchorHasSurvivor, aid) && anchorHasSurvivor(aid) ...
            && isKey(producedById, aid)
        appended{end+1} = producedById(aid); %#ok<AGROW>
    end
end

% --- 2026-10-21: the epoch files, as data bodies of the surviving observations
% [non-specimen channel groups get their own owner]: what the owner of a
% digital, auxiliary or analog output group is read from -- the wiring
% relations that survived (with the subject of the row that minted each), the
% system reading each filenavigator's files, and each system's rig device
% A wiring held for several epochs is timed by its epoch group's time
% (groupWirings), not by an epoch's anchor, so each wiring's epoch anchors are
% kept here for wiredDevices to find it from any of its epochs
wiringAnchors = containers.Map('KeyType', 'char', 'ValueType', 'any');
acHeld = acEpochsById.keys;
for a = 1:numel(acHeld)
    held = acEpochsById(acHeld{a});
    held = held(isKey(anchorByEpochId, held));
    wiringAnchors(acHeld{a}) = cellfun(@(e) anchorByEpochId(e), held, 'UniformOutput', false);
end
groupOwnerCtx = struct('wirings', {{}}, 'wiringSubject', acSubjectById, ...
    'systemIdByNavId', systemIdByNavId, 'deviceOfSystem', deviceOfSystem, ...
    'wiringAnchors', wiringAnchors);
acAlive = acHasSurvivor.keys;
for a = 1:numel(acAlive)
    if isKey(acBodyById, acAlive{a})
        groupOwnerCtx.wirings{end+1} = acBodyById(acAlive{a});
    end
end
[fileBodies, report, newQuarantine, archiveCarried, kindNotes, sourceBodies] = mkEpochFileBodies(epochSpecs, ...
    emittedNewIds, bodies, docIds, readerIdByNavId, archiveIdxByKey, options, report, ...
    groupOwnerCtx, rigKindsByNav);
appended = [appended, fileBodies];

% --- [stimulus log owned by its presentation] (Jess Haley, 2026-11-19) ------
% an archive no recording owns that holds only a stimulus system's log
% (channel_list.bin and an evmktx file): its files become bodies of the
% epoch's stimulus presentation; the archive then retires below like any
% other. With no presentation the archive is carried as v1, carry-222 ([an
% unmatched stimulus log is carried as v1], Jess Haley, 2026-12-26, which
% replaces [stimulus log fallback is a manipulation]) (stimulusLogOwners)
[logDocs, logQuarantine, archiveCarried, report, logCarryNotes, logKindNotes] = stimulusLogOwners(bodies, classOf, kindOf, ...
    sessionIds, docIds, archiveIdxAll, archiveCarried, clockIdsByArchiveIdx, ...
    clockHasSurvivor, producedById, anchorByEpochId, anchorHasSurvivor, epochIdByKey, ...
    subjectIdByKey, readerIdByNavId, options, report, rigKindsByNav, sourceBodies);
appended = [appended, logDocs];
newQuarantine = [newQuarantine, logQuarantine];
kindNotes = [kindNotes, logKindNotes];

% the spike-train bodies: one per surviving spike observation
[spikeBodies, spikeQ] = mkSpikeBodies(seriesGroups, emittedNewIds, bodies, ...
    sessionIds, options);
report.spike_bodies = numel(spikeBodies);
report.spike_bodies_quarantined = numel(spikeQ);
appended = [appended, spikeBodies];
newQuarantine = [newQuarantine, spikeQ];
% THE DISSOLUTION COMMITS PER TRAIN, ALL OR NOTHING: the observation, its own
% anchor and its body all survived -> the acquisition_epoch leaves (the
% observation carries its id). Any one missing -> the observation and its
% anchor are withdrawn and the acquisition_epoch stays, counted, so an id is
% never held by two documents and no observation claims bytes it has no body for.
bodyOwners = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for j = 1:numel(spikeBodies)
    try
        sb = spikeBodies{j};
        if isa(sb, 'did2.document'); sb = sb.toStruct(); end
        ow = depValuesOf(sb, 'owner_id');
        for m = 1:numel(ow); bodyOwners(ow{m}) = true; end
    catch
    end
end
acqEpochRetire = containers.Map('KeyType', 'char', 'ValueType', 'logical');
withdraw = containers.Map('KeyType', 'char', 'ValueType', 'logical');
groupKs = cell2mat(seriesGroups.keys);
okGroup = containers.Map('KeyType', 'double', 'ValueType', 'logical');
for j = 1:numel(groupKs)
    g = seriesGroups(groupKs(j));
    ok = ~isempty(g);
    for m = 1:numel(g)
        ok = ok && isKey(emittedNewIds, g{m}) && isKey(bodyOwners, g{m});
    end
    okGroup(groupKs(j)) = ok;
end
for j = 1:numel(groupKs)
    kk = groupKs(j);
    g = seriesGroups(kk);
    if okGroup(kk)
        acqEpochRetire(docIds{kk}) = true;
        report.acquisition_epoch_dissolved = report.acquisition_epoch_dissolved + 1;
        continue;
    end
    report.acquisition_epoch_kept_not_rebuilt = report.acquisition_epoch_kept_not_rebuilt + 1;
    for m = 1:numel(g)
        tid = g{m};
        if isKey(emittedNewIds, tid)
            withdraw(tid) = true;
            c = seriesKindById(tid);
            report.(c) = report.(c) - 1;
            remove(emittedNewIds, tid);
        end
        if isKey(spikeAnchorByObs, tid); withdraw(spikeAnchorByObs(tid)) = true; end
    end
    % the group's body (owned by its statements only) goes with them
    for m = 1:numel(spikeBodies)
        try
            sb = spikeBodies{m};
            if isa(sb, 'did2.document'); sb = sb.toStruct(); end
            if any(ismember(depValuesOf(sb, 'owner_id'), g))
                withdraw(char(did2.document.idOf(sb))) = true;
                report.spike_bodies = report.spike_bodies - 1;
            end
        catch
        end
    end
end
if withdraw.Count > 0
    keepA = true(1, numel(appended));
    for j = 1:numel(appended)
        a = appended{j};
        aid = did2.document.idOf(a);   % either layout, struct or did2.document
        keepA(j) = ~isKey(withdraw, aid);
    end
    appended = appended(keepA);
end
if did2.convert.timeModel(options.SchemaCache)
    % THE TIME MODEL (did-schema #306): an epoch's time on one clock is one
    % document (did2.convert.epochTime), which epochMint may already have
    % written; a time the batch holds, or this pass writes twice, is kept once
    appended = keepTimesOnce(appended, docIds);
end

% ---- the epoch's metadata archive: LEFT FOR NDI'S SECOND PASS ------------
% #73 review item 61 folded a v1 daqmetadatareader_epochdata_ingested here into
% an opaque_body owned by the stimulator's manipulation. Decided by Jess Haley,
% 2026-10-26 [ingested stimulus file is a body of the presentation] (did-schema
% V_eta_go_forward_class_audit.md): it becomes a body of the epoch's
% STIMULUS-PRESENTATION manipulation, made in NDI's second pass
% (ndi.migrate.internal.ingestedStimulusBodies), and pass 1 carries the document
% as v1 for it. So this pass no longer folds it (whichever fold ran first used
% to win); every such document stays the clean v1 carry, counted.
metaReplace = containers.Map('KeyType', 'char', 'ValueType', 'any');
report.metadata_archives_carried_for_ndi = report.metadata_archives_inspected;

% ---- pyraview levels move to the recording observation -------------------
% (Jess Haley, 2026-10-21, "a"; the signed plan): each pyraview level is a
% data body owned by that epoch's recording observation -- the one emitted
% above for the same element (its instrument) and epoch -- and the separate
% pyraview observation is no longer emitted. Where no recording observation
% exists for that element and epoch, it is kept as it was, and counted.
pyraviewRetire = containers.Map('KeyType', 'char', 'ValueType', 'logical');
levelReplace = containers.Map('KeyType', 'char', 'ValueType', 'any');
levelIdsByPv = containers.Map('KeyType', 'char', 'ValueType', 'any');
recDataType = containers.Map('KeyType', 'char', 'ValueType', 'any');   % recId -> {dt, sdt}
pvFold = containers.Map('KeyType', 'char', 'ValueType', 'any');        % pvId -> what moved
idxByIdAll = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(docIds)
    if ~isempty(docIds{k}); idxByIdAll(docIds{k}) = k; end
end
pvKeys = pyraviewOwners.keys;
for i = 1:numel(pvKeys)
    pv = pyraviewOwners(pvKeys{i});
    rk = recKey(pv.entityId, pv.epochDocId, pv.className, pv.valueKind);
    if isempty(pv.epochDocId) || ~isKey(recByInstrEpoch, rk) ...
            || ~isKey(emittedNewIds, recByInstrEpoch(rk))
        report.pyraview_kept_no_recording_observation = ...
            report.pyraview_kept_no_recording_observation + 1;
        continue;
    end
    recId = recByInstrEpoch(rk);
    % [pyraview leftovers, schema form] (Jess Haley, 2026-10-21; did-schema
    % V_eta_recording_observation_plan.md): "the retired pyraview observation's
    % data type goes on the recording observation's value (value.data_type,
    % which covers its sampled_body levels; a sampled_body never repeats it),
    % and a time anchor that does not equal the epoch becomes the level body's
    % time key (start offset) and is counted. No new body fields."
    %
    % THE DATA TYPE. One recording observation may receive the levels of
    % several pyraviews (one per filter band); its one value.data_type must
    % cover them all, so a pyraview whose type differs from one already placed
    % there is kept as it was, and counted -- never overwritten.
    [dt, sdt] = valueDataType(bodies{pv.obsIdx});
    if ~isempty(dt) && isKey(recDataType, recId) ...
            && ~isequal(recDataType(recId), {dt, sdt})
        report.pyraview_kept_data_type_conflict = report.pyraview_kept_data_type_conflict + 1;
        report.pyraview_kept_no_recording_observation = ...
            report.pyraview_kept_no_recording_observation + 1;
        continue;
    end
    % THE ANCHOR. +migrators_j/pyraview anchors on the epoch with the v1
    % epochclocktimes: clock, start t0, duration t1-t0 -- clock READINGS, the
    % convention epochMint's own extent references use. NDI's writer
    % (+ndi/+gui/+app/+pyraview/makePyraviewDoc.m) takes t0/t1 from the epoch
    % table and writes nativeStartTime = decimationStartTimes = t0, so each
    % level's time key origin is ALREADY that start on that clock. So:
    %   equal to the epoch (same clock, start, duration as one of the epoch's
    %     own extent references)        -> dropped, counted;
    %   not equal, or the epoch states no extent on that clock (not
    %     comparable)                    -> the start lives in the level's time
    %     key: every level origin must equal the anchor's start, which is then
    %     the start offset the key carries; counted;
    %   a level origin that differs from that start -> two facts disagree and
    %     neither is picked: kept as it was, counted.
    [anchorState, startSec] = anchorAgainstEpoch(bodies, idxByIdAll, pv);
    if ~strcmp(anchorState, 'equal')
        allAt = true;
        for j = 1:numel(pv.levelIdx)
            o = timeKeyOrigin(bodies{pv.levelIdx(j)});
            if isempty(o) || isempty(startSec) || abs(o - startSec) > 1e-9 * max(1, abs(startSec))
                allAt = false;
            end
        end
        if ~allAt
            report.pyraview_kept_start_conflict = report.pyraview_kept_start_conflict + 1;
            report.pyraview_kept_no_recording_observation = ...
                report.pyraview_kept_no_recording_observation + 1;
            continue;
        end
    end
    moved = {};
    for j = 1:numel(pv.levelIdx)
        lb = bodies{pv.levelIdx(j)};
        lb = setOwner(lb, recId);
        moved{end+1} = lb; %#ok<AGROW>
    end
    res = did2.convert.v1_to_v2(moved, ...
        'Validate',      options.Validate, ...
        'SchemaCache',   options.SchemaCache, ...
        'TargetVersion', options.TargetVersion);
    if ~isempty(res.quarantine) || numel(res.migrated) ~= numel(moved)
        report.pyraview_repoint_quarantined = report.pyraview_repoint_quarantined + 1;
        report.pyraview_kept_no_recording_observation = ...
            report.pyraview_kept_no_recording_observation + 1;
        continue;
    end
    lids = {};
    for j = 1:numel(res.migrated)
        lid = did2.document.idOf(res.migrated{j});
        levelReplace(lid) = res.migrated{j};
        lids{end+1} = lid; %#ok<AGROW>
    end
    levelIdsByPv(pvKeys{i}) = lids;
    report.pyraview_levels_repointed = report.pyraview_levels_repointed + numel(moved);
    pyraviewRetire(pvKeys{i}) = true;
    pvFold(pvKeys{i}) = struct('recId', recId, 'dt', dt, 'sdt', sdt, 'anchor', anchorState);
    if ~isempty(dt); recDataType(recId) = {dt, sdt}; end
end

% ---- v1 ingested archives retire once every file has a new owner ---------
% (Jess Haley, 2026-10-21, "a"): a daqreader_*_epochdata_ingested document is
% retired only when EVERY file it holds is carried by a surviving per-epoch
% data body above, verified per document; one file without a new owner keeps
% the document (counted). Its id must not be referenced by anything that
% survives: a reference keeps it too, and is counted.
archiveRetire = containers.Map('KeyType', 'char', 'ValueType', 'logical');
candidates = {};
for i = 1:numel(archiveIdxAll)
    k = archiveIdxAll(i);
    held = archiveFileNames(bodies{k});
    carried = {};
    if isKey(archiveCarried, k); carried = archiveCarried(k); end
    unowned = setdiff(held, carried);
    if isempty(held) || ~isempty(unowned)
        report.archive_docs_kept_unowned_files = report.archive_docs_kept_unowned_files + 1;
        report.archive_files_unowned = report.archive_files_unowned + numel(unowned);
        if isempty(held)
            why = 'it holds no file (archive_docs_kept_unowned_files)';
        else
            shown = unowned(1:min(5, numel(unowned)));
            more = '';
            if numel(unowned) > numel(shown); more = ', ...'; end
            why = sprintf(['%d of the %d file(s) it holds are carried by no surviving ' ...
                'data body (%s%s) (archive_docs_kept_unowned_files)'], numel(unowned), ...
                numel(held), strjoin(shown, ', '), more);
        end
        archiveKeptWhy = keepWhy(archiveKeptWhy, docIds{k}, why);
        continue;
    end
    % [clock only on the time reference]: the archive is also the only record
    % of the epoch's clocks and t0_t1. It retires only when every clock it
    % states with times is on an emitted time reference.
    if ~archiveClocksCarried(k, clockStatsByArchiveIdx, clockIdsByArchiveIdx, clockHasSurvivor)
        report.archive_kept_clock_not_carried = report.archive_kept_clock_not_carried + 1;
        archiveKeptWhy = keepWhy(archiveKeptWhy, docIds{k}, ['a clock its epoch table ' ...
            'states with times is on no emitted time reference (archive_kept_clock_not_carried)']);
        continue;
    end
    candidates{end+1} = docIds{k}; %#ok<AGROW>
end

% the final set's references, with every planned removal applied
plannedGone = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for c = 1:numel(candidates); plannedGone(candidates{c}) = true; end
pvIds = pyraviewRetire.keys;
for c = 1:numel(pvIds); plannedGone(pvIds{c}) = true; end
lvKeys = levelReplace.keys;
for c = 1:numel(lvKeys); plannedGone(lvKeys{c}) = true; end   % replaced below
refs = referencedIdSet(bodies, docIds, plannedGone, [appended, levelReplace.values]);
for c = 1:numel(candidates)
    if isKey(refs, candidates{c})
        report.archive_kept_referenced = report.archive_kept_referenced + 1;
        report.archive_dangling_references = report.archive_dangling_references + 1;
        archiveKeptWhy = keepWhy(archiveKeptWhy, candidates{c}, ...
            'a document that survives names it (archive_kept_referenced)');
        continue;
    end
    archiveRetire(candidates{c}) = true;
    report.archive_docs_retired = report.archive_docs_retired + 1;
end
dtByRec = containers.Map('KeyType', 'char', 'ValueType', 'any');
for c = 1:numel(pvIds)
    if isKey(refs, pvIds{c})
        % something that survives still names the pyraview observation: keep it
        remove(pyraviewRetire, pvIds{c});
        lids = levelIdsByPv(pvIds{c});
        for j = 1:numel(lids); remove(levelReplace, lids{j}); end   % levels stay with it
        report.pyraview_levels_repointed = report.pyraview_levels_repointed - numel(lids);
        report.pyraview_kept_referenced = report.pyraview_kept_referenced + 1;
        continue;
    end
    report.pyraview_observations_retired = report.pyraview_observations_retired + 1;
    f = pvFold(pvIds{c});
    switch f.anchor
        case 'equal';  report.pyraview_anchor_equal_epoch_dropped = report.pyraview_anchor_equal_epoch_dropped + 1;
        case 'differs'; report.pyraview_anchor_to_time_key = report.pyraview_anchor_to_time_key + 1;
        otherwise; report.pyraview_anchor_not_comparable_to_time_key = ...
                report.pyraview_anchor_not_comparable_to_time_key + 1;
    end
    if ~isempty(f.dt); dtByRec(f.recId) = {f.dt, f.sdt}; end
end
% the data type lands on each recording observation whose pyraview retired
recIdsDt = dtByRec.keys;
for c = 1:numel(recIdsDt)
    for m = 1:numel(appended)
        a = appended{m};
        aid = did2.document.idOf(a);   % either layout, struct or did2.document
        if ~strcmp(aid, recIdsDt{c}); continue; end
        pair = dtByRec(recIdsDt{c});
        st = a;
        if isa(st, 'did2.document'); st = st.toStruct(); end
        st = setBlockField(st, 'value', 'data_type', pair{1});
        if ~isempty(pair{2}); st = setBlockField(st, 'value', 'source_data_type', pair{2}); end
        res = did2.convert.v1_to_v2({st}, ...
            'Validate',      options.Validate, ...
            'SchemaCache',   options.SchemaCache, ...
            'TargetVersion', options.TargetVersion);
        if isempty(res.quarantine) && isscalar(res.migrated)
            appended{m} = res.migrated{1};
            report.pyraview_data_type_moved = report.pyraview_data_type_moved + 1;
        else
            report.pyraview_repoint_quarantined = report.pyraview_repoint_quarantined + 1;
        end
        break;
    end
end
if ~isempty(newQuarantine)
    if isfield(result, 'quarantine') && ~isempty(result.quarantine)
        result.quarantine = [result.quarantine, newQuarantine];
    else
        result.quarantine = newQuarantine;
    end
end

% --- 2026-10-21: retire `observes` where a surviving observation now carries
% the same (instrument, specimen) pair as its instrument_id / entity_id edges.
observesRetire = containers.Map('KeyType', 'char', 'ValueType', 'logical');
emittedKeys = emittedNewIds.keys;
for i = 1:numel(emittedKeys)
    if ~isKey(obsPairById, emittedKeys{i}); continue; end
    pk = obsPairById(emittedKeys{i});
    if ~isKey(observesIdxByPair, pk); continue; end
    idxs = observesIdxByPair(pk);
    for j = 1:numel(idxs)
        rid = docIds{idxs(j)};
        if ~isempty(rid) && ~isKey(observesRetire, rid)
            observesRetire(rid) = true;
            report.observes_retired = report.observes_retired + 1;
        end
    end
end

% --- [clamp mode of unrecorded probe dropped] ------------------------------
% Decided by Jess Haley, 2026-11-03 (did-schema did_v2_go_forward_class_audit.md):
% "a patch, sharp or imaging element with no recording keeps its device kind
% (e.g. EMPTY:0000411 patch electrode) and its v1 `element type` statement is
% not kept for the mode; the clamp or imaging mode of a probe that never
% recorded is not migrated, a recorded exception to [every v1 id survives] /
% lossless for that one value, and the round trip reports it as an accepted
% loss". +migrators_j/element.m writes the `element type` statement for every
% type of a kind several types share (patch electrode, sharp electrode,
% microscope), because it cannot see the recordings; here they are seen. The
% statement is DROPPED when its element has such a shared device kind, its
% session is ingested (it has an epochfiles_ingested document, so its
% recordings are the probe-map rows decomposed here) and NO probe-map row of
% that session names the probe: the probe never recorded. When a row names
% the probe it is dropped only where the probe's recording observations
% rebuild the word ([recording mode terms], below), and kept otherwise; it is
% KEPT when the session has no ingested epoch (its recordings are minted
% later, by NDI's second pass, which reads the mode from the statement).
% Counters mode_statements_*. Since [element type not rebuilt carries the
% element] (Jess Haley, 2026-11-30) pass 1 builds no such statement: the
% kept cases are carried whole in pass 1, so this loop reads only a
% statement a batch made before then, and the deferred loop below quarantines
% what it would keep (quarantineNotCarried).
modeRetire = containers.Map('KeyType', 'char', 'ValueType', 'logical');
modeIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
sharedKind = containers.Map('KeyType', 'char', 'ValueType', 'char');   % entity -> its shared kind node
for k = 1:n
    if ~strcmp(classOf{k}, 'assertion'); continue; end
    b = bodies{k};
    ent = depValueOf(b, 'entity_id');
    if isempty(ent); continue; end
    [vName, valNode] = assertionTerms(b);
    if strcmpi(vName, 'element type')
        modeIdx(ent) = k;
    elseif strcmpi(vName, 'equipment type') && ~isempty(valNode) ...
            && isempty(did2.convert.elementTypeOfKind(valNode))
        sharedKind(ent) = valNode;
    end
end
% [recording mode terms] (Decided by Jess Haley, 2026-11-01), its Build
% pending line: "`+roundtrip/element.m` rebuilds the v1 word from kind plus
% mode; the `element type` assertion stops for these types, but stays for v1
% `sharp-I`" ([element type is a device kind term]: "the round trip rebuilds
% the v1 word from kind plus mode"). A probe a row names is a RECORDED probe:
% its statement is DROPPED when its kind and the mode terms of its surviving
% recording observations rebuild its word exactly -- the one type the kind
% and the modes name (did2.convert.elementTypeOfKindAndMode), or, when the
% observations carry no mode of that kind, its kind's general type
% (did2.convert.elementGeneralTypeOfKind: a bare `patch` or `sharp`), the
% rule did2.convert.roundtrip.element and NDI-matlab's
% ndi.vintage.elementTypeOf read it back by. It is KEPT when they do not
% (rows of another type, two modes, no surviving observation): nothing is
% dropped that the round trip could not rebuild. (`sharp-I` never reaches
% here: such an element is carried whole, [element types batch 4] (9).)
% The KEPT outcome for a recorded probe (mode_statements_kept_named_in_probemap)
% is removed ([unreachable element branches removed], Jess Haley, 2026-11-30,
% did-schema docs/plans/did_v2_go_forward_class_audit.md; 0 in every corpus):
% since [probe map type mismatch is malformed] and [element type not rebuilt
% carries the element] pass 1 carries such an element whole (carry-170,
% carry-181). What is not rebuilt is left as it is: a statement already in
% the batch is not retired, and a deferred record is quarantined unbuilt
% (quarantineNotCarried), as when this pass emits nothing.
modesByInstr = containers.Map('KeyType', 'char', 'ValueType', 'any');
obsKeys = modeNodeByObsId.keys;
for i = 1:numel(obsKeys)
    if ~isKey(emittedNewIds, obsKeys{i}); continue; end
    pair = obsPairById(obsKeys{i});
    cut = strfind(pair, '|');
    instr = pair(1:cut(1) - 1);
    if isKey(modesByInstr, instr)
        modesByInstr(instr) = [modesByInstr(instr), {modeNodeByObsId(obsKeys{i})}];
    else
        modesByInstr(instr) = {modeNodeByObsId(obsKeys{i})};
    end
end
modeEnts = modeIdx.keys;
for i = 1:numel(modeEnts)
    ent = modeEnts{i};
    if ~isKey(sharedKind, ent); continue; end
    k = modeIdx(ent);
    report.mode_statements_seen = report.mode_statements_seen + 1;
    if ~isKey(ingestedSessions, char(sessionIds{k}))
        report.mode_statements_kept_session_not_ingested = ...
            report.mode_statements_kept_session_not_ingested + 1;
    elseif isKey(namedInstruments, ent)
        if ~isempty(docIds{k}) && isKey(modesByInstr, ent) ...
                && strcmp(rebuiltWord(sharedKind(ent), modesByInstr(ent)), ...
                    elementTypeOfAssertionExact(bodies{k}))
            modeRetire(docIds{k}) = true;
            report.mode_statements_dropped_recorded = ...
                report.mode_statements_dropped_recorded + 1;
        end
    elseif ~isempty(docIds{k})
        modeRetire(docIds{k}) = true;
        report.mode_statements_dropped_unrecorded = ...
            report.mode_statements_dropped_unrecorded + 1;
    end
end
% [patch element type no longer built] (Jess Haley, 2026-11-30): a statement
% pass 1 did not build is decided by the same rule, and BUILT only where the
% rule keeps it (a dropped one is never built)
keptDeferred = {};
for i = 1:numel(deferredEnts)
    ent = deferredEnts{i};
    rec = deferredTypes(ent);
    keep = true;
    if isKey(sharedKind, ent)
        report.mode_statements_seen = report.mode_statements_seen + 1;
        if ~isKey(ingestedSessions, char(rec.session_id))
            report.mode_statements_kept_session_not_ingested = ...
                report.mode_statements_kept_session_not_ingested + 1;
        elseif isKey(namedInstruments, ent)
            if isKey(modesByInstr, ent) ...
                    && strcmp(rebuiltWord(sharedKind(ent), modesByInstr(ent)), ...
                        strtrim(char(rec.type)))
                keep = false;
                report.mode_statements_dropped_recorded = ...
                    report.mode_statements_dropped_recorded + 1;
            end
        else
            keep = false;
            report.mode_statements_dropped_unrecorded = ...
                report.mode_statements_dropped_unrecorded + 1;
        end
    end
    if keep
        keptDeferred{end+1} = rec; %#ok<AGROW>
    end
end
% [element type not rebuilt carries the element] (Jess Haley, 2026-11-30):
% a statement this rule keeps is not built. Pass 1 carries the element whole
% wherever it can see that the word will not be rebuilt (carry-181); one it
% kept anyway (its rows made no surviving recording) is quarantined unbuilt,
% a defect the 0-quarantine gate shows, never an `element type` statement.
[report, result] = quarantineNotCarried(keptDeferred, report, result);

% --- commit retirements, gated on a surviving replacement -----------------
% A matched #30 observation is removed ONLY if at least one of the observations
% minted to replace it survived. Otherwise the coarse observation is kept -- a
% quarantined replacement already fails the 0-quarantine gate loudly, and
% keeping #30 means nothing is stranded in the meantime.
retireSet = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for i = 1:numel(retire30Ids)
    obs30Id = retire30Ids{i};
    repl = retireReplacementIds(obs30Id);
    survived = false;
    for m = 1:numel(repl)
        if isKey(emittedNewIds, repl{m}); survived = true; break; end
    end
    if survived
        retireSet(obs30Id) = true;
        report.session30_observations_retired = ...
            report.session30_observations_retired + 1;
    end
end

% --- decide which #30 session anchors become removable --------------------
% A #30 anchor (base.name == 'migrated_session_anchor') whose only referent was
% a retired observation, and which nothing in the FINAL document set references,
% is removed. The referent check is positive: build the set of every id still
% pointed at after the retirements, and remove an anchor only if its id is
% absent from it.
removeAnchorSet = containers.Map('KeyType', 'char', 'ValueType', 'logical');
anchorCandKeys = retire30AnchorCand.keys;
if ~isempty(anchorCandKeys)
    referenced = referencedIdSet(bodies, docIds, retireSet, appended);
    for i = 1:numel(anchorCandKeys)
        aid = anchorCandKeys{i};
        % find the anchor document in the existing set and confirm its marker
        idx = findDocById(docIds, aid);
        if idx == 0; continue; end
        if ~isSessionAnchor(bodies{idx}, sessionIds{idx})
            continue;
        end
        if ~isKey(referenced, aid)
            removeAnchorSet(aid) = true;
            report.session30_anchors_removed = ...
                report.session30_anchors_removed + 1;
        end
    end
end

% ---- [sorter input]: the sorted electrode's recording observations ------
sorterReplace = containers.Map('KeyType', 'char', 'ValueType', 'any');
for i = 1:numel(sorterIdx)
    sb = bodies{sorterIdx(i)};
    el = depValueOf(sb, 'entity_id');
    if isempty(el) || ~isKey(recIdsByInstr, el)
        report.sorter_input_fallback_entity = report.sorter_input_fallback_entity + 1;
        continue;
    end
    ins = recIdsByInstr(el);
    for m = 1:numel(ins)
        sb = addEdge(sb, 'input_id', ins{m});
    end
    res = did2.convert.v1_to_v2({sb}, ...
        'Validate',      options.Validate, ...
        'SchemaCache',   options.SchemaCache, ...
        'TargetVersion', options.TargetVersion);
    if ~isempty(res.quarantine) || ~isscalar(res.migrated)
        % kept as it was (the electrode fallback), and counted
        report.sorter_link_quarantined = report.sorter_link_quarantined + 1;
        report.sorter_input_fallback_entity = report.sorter_input_fallback_entity + 1;
        continue;
    end
    sorterReplace(docIds{sorterIdx(i)}) = res.migrated{1};
    report.sorter_inputs_linked = report.sorter_inputs_linked + 1;
    report.sorter_input_edges = report.sorter_input_edges + numel(ins);
end

% ---- [spike waveforms built now] D1: the element's recording observation of
% the calculation's epoch is its input (as [sorter input], per epoch). The
% epoch is the referent of the calculation's own anchor; no recording
% observation of that element in that epoch (a derived element, an epoch not
% ingested) leaves the calculation as it is, counted (input_id is typed to
% statements, so there is no entity fallback edge).
anchorReferent = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:n
    if strcmp(classOf{k}, 'relative_time_reference') && ~isempty(docIds{k})
        r = depValueOf(bodies{k}, 'referent_id');
        if ~isempty(r); anchorReferent(docIds{k}) = r; end
    elseif strcmp(classOf{k}, 'time_reference') && ~isempty(docIds{k})
        % the time model: a time is framed by its epoch ([times are linked
        % from the time, not the epoch], Jess Haley, 2026-12-02)
        r = depValueOf(bodies{k}, 'frame_id');
        if ~isempty(r); anchorReferent(docIds{k}) = r; end
    end
end
for i = 1:numel(spikeCalcIdx)
    sb = bodies{spikeCalcIdx(i)};
    el = depValueOf(sb, 'entity_id');
    tr = depValueOf(sb, 'time_reference_id');
    ek = '';
    if ~isempty(el) && ~isempty(tr) && isKey(anchorReferent, tr)
        ek = [el '|' anchorReferent(tr)];
    end
    if isempty(ek) || ~isKey(recIdsByInstrEpoch, ek)
        report.spike_calculation_input_fallback = report.spike_calculation_input_fallback + 1;
        continue;
    end
    ins = recIdsByInstrEpoch(ek);
    for m = 1:numel(ins)
        sb = addEdge(sb, 'input_id', ins{m});
    end
    res = did2.convert.v1_to_v2({sb}, ...
        'Validate',      options.Validate, ...
        'SchemaCache',   options.SchemaCache, ...
        'TargetVersion', options.TargetVersion);
    if ~isempty(res.quarantine) || ~isscalar(res.migrated)
        report.spike_calculation_link_quarantined = report.spike_calculation_link_quarantined + 1;
        report.spike_calculation_input_fallback = report.spike_calculation_input_fallback + 1;
        continue;
    end
    sorterReplace(docIds{spikeCalcIdx(i)}) = res.migrated{1};
    report.spike_calculations_linked = report.spike_calculations_linked + 1;
    report.spike_calculation_input_edges = report.spike_calculation_input_edges + numel(ins);
end

% --- [ingested epochs keep their source files]: retire or keep each candidate
% (Decided by Jess Haley, 2026-12-29, did-schema
% docs/plans/did_v2_go_forward_class_audit.md; [files belong to the data they
% hold], 2026-12-27: `ingestion_manifest` retires). An epochfiles_ingested
% every row of which has a home RETIRES when every original file it lists is
% on a surviving by-location body of its epoch, and something made of it
% survives (a body, else a statement of the rows). Otherwise it is kept whole
% (carry-190) and the stimulator manipulations of its rows are withheld, as
% the carried document holds the rows ([no stimulator manipulation on a
% carried row]).
[result, report, retiredSrc, epochFileKeptWhy, appended] = retireDecision(result, ...
    report, retireCandBySrcId, sourceBodies, appended, manipSrcById, epochFileKeptWhy);

% --- rebuild the migrated set: drop retired obs + removable anchors and the
% retired epochfiles_ingested, append
kept = {};
keptUnchanged = false(1, n);   % source k is kept as it came (keptCarryNotes)
for k = 1:n
    id = docIds{k};
    if ~isempty(id) && (isKey(retireSet, id) || isKey(removeAnchorSet, id) ...
            || isKey(observesRetire, id) || isKey(archiveRetire, id) ...
            || isKey(pyraviewRetire, id) || isKey(modeRetire, id))
        continue;
    end
    if ~isempty(id) && isKey(acqEpochRetire, id) && isElementEpochSlice(classOf{k}, id, passOneCarried)
        continue;   % dissolved: its observation (same id) is in `appended`
    end
    if ~isempty(id) && isKey(levelReplace, id)
        kept{end+1} = levelReplace(id); %#ok<AGROW>
        continue;
    end
    if ~isempty(id) && isKey(sorterReplace, id)
        kept{end+1} = sorterReplace(id); %#ok<AGROW>
        continue;
    end
    if ~isempty(id) && isKey(metaReplace, id)
        kept{end+1} = metaReplace(id); %#ok<AGROW>
        continue;
    end
    if ~isempty(id) && isKey(retiredSrc, id)
        continue;   % retired: its files, rows and epoch are held elsewhere
    end
    kept{end+1} = docs{k}; %#ok<AGROW>
    keptUnchanged(k) = true;
end
result.migrated = [kept, appended];
% [kept epoch-file documents cite carry rows]: an archive the stimulus-log
% step already noted (carry-222) is not noted again
[keptNotes, report] = keptCarryNotes(keptUnchanged, docIds, classOf, epochFileKeptWhy, ...
    archiveKeptWhy, passOneCarried, {logCarryNotes.id}, report, epochFileMalformed);
result = noteKeptCarries(result, [logCarryNotes, keptNotes]);
result = noteEpochFileKinds(result, kindNotes);
result.summary = recountSummary(result);
result.epoch_probemap_fold = report;
end

function [result, report, retired, keptWhy, appended] = retireDecision(result, report, ...
        cands, sourceBodies, appended, manipSrcById, keptWhy)
%RETIREDECISION Which retire candidates go, and the record of what each became.
%
%   Decided by Jess Haley, 2026-12-29 [ingested epochs keep their source
%   files] (did-schema docs/plans/did_v2_go_forward_class_audit.md): an
%   ingested epoch keeps every original file it was ingested from as a
%   by-location body of its epoch, "which lets `ingestion_manifest` retire
%   ([files belong to the data they hold])". So no manifest is written.
%
%   CANDS: source id -> {k, epoch_id, device_id, paths, statement_ids}, each
%   an epochfiles_ingested every row of which has a home. SOURCEBODIES:
%   source id -> {ids, paths} of the by-location bodies made of its files.
%   APPENDED: the documents this pass emits (validated). A candidate
%     RETIRES (epochfiles_retired) when every path it lists is a location of
%       a surviving body made of it, and at least one document made of it
%       survives (a body; with no path, a statement of its rows);
%     is KEPT whole (carry-190), with its why, otherwise:
%       retire_kept_files_not_carried  a listed file is on no surviving body
%       retire_kept_nothing_made       no listed file, and no statement of its
%                                      rows survives
%   and a kept candidate's stimulator manipulations are withheld from
%   APPENDED (stimulator_manipulations_withheld_manifest_kept: the carried v1
%   document holds the rows, [no stimulator manipulation on a carried row]).
%
%   THE RECORD. Each retired source is recorded in RESULT.batch_pass_outputs
%   ({id, pass, output_ids, context_ids}, as did2.convert.epochMint records a
%   re-migrated source): OUTPUT_IDS the bodies of its files in the order the
%   v1 list names them (with no file, the surviving statements of its rows),
%   CONTEXT_IDS its epoch entity and its rig's device. The whole-batch round
%   trip (did2.convert.roundtrip.wholeBatch) rebuilds the v1 document from
%   those documents; its id is released (Proposed, not decided: [a rebuilt
%   document may lose its id], Jess Haley, 2026-10-27, applied to
%   epochfiles_ingested; did2.convert.roundtrip.wholeBatch
%   RELEASED_ID_CLASSES). The denominator, epochfiles_retire_candidates, is
%   counted where the candidates are found.
retired = containers.Map('KeyType', 'char', 'ValueType', 'logical');
present = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for j = 1:numel(appended)
    try
        present(char(did2.document.idOf(appended{j}))) = true;
    catch
    end
end
if ~isfield(result, 'batch_pass_outputs') || isempty(result.batch_pass_outputs)
    result.batch_pass_outputs = struct('id', {}, 'pass', {}, 'output_ids', {}, ...
        'context_ids', {});
end
keptCand = containers.Map('KeyType', 'char', 'ValueType', 'logical');
ids = cands.keys;
for i = 1:numel(ids)
    id = ids{i};
    c = cands(id);
    bodyIds = {};
    bodyPaths = {};
    if isKey(sourceBodies, id)
        sb = sourceBodies(id);
        for j = 1:numel(sb.ids)
            if isKey(present, sb.ids{j})
                bodyIds{end+1} = sb.ids{j}; %#ok<AGROW>
                bodyPaths{end+1} = sb.paths{j}; %#ok<AGROW>
            end
        end
    end
    paths = reshape(cellstr(c.paths), 1, []);
    if isempty(c.paths); paths = {}; end
    missing = paths(~ismember(paths, bodyPaths));
    stIds = {};
    for j = 1:numel(c.statement_ids)
        if isKey(present, c.statement_ids{j}); stIds{end+1} = c.statement_ids{j}; end %#ok<AGROW>
    end
    if ~isempty(missing)
        report.retire_kept_files_not_carried = report.retire_kept_files_not_carried + 1;
        keptWhy = keepWhy(keptWhy, id, sprintf(['%d of the %d original file(s) it ' ...
            'lists are on no surviving body of its epoch, e.g. %s ' ...
            '(retire_kept_files_not_carried)'], numel(missing), numel(paths), missing{1}));
        keptCand(id) = true;
        continue;
    end
    if isempty(bodyIds) && isempty(stIds)
        report.retire_kept_nothing_made = report.retire_kept_nothing_made + 1;
        keptWhy = keepWhy(keptWhy, id, ['it lists no original file and no statement ' ...
            'of its rows survives, so nothing holds it (retire_kept_nothing_made)']);
        keptCand(id) = true;
        continue;
    end
    retired(id) = true;
    report.epochfiles_retired = report.epochfiles_retired + 1;
    outIds = bodyIds;
    if isempty(outIds); outIds = stIds; end
    result.batch_pass_outputs(end+1) = struct('id', id, ...
        'pass', 'did2.convert.resolveEpochProbemap', ...
        'output_ids', {outIds}, 'context_ids', {{c.epoch_id, c.device_id}});
end
if keptCand.Count == 0; return; end
keep = true(1, numel(appended));
for j = 1:numel(appended)
    try
        aid = char(did2.document.idOf(appended{j}));
    catch
        continue;
    end
    if isKey(manipSrcById, aid) && isKey(keptCand, manipSrcById(aid))
        keep(j) = false;
        report.stimulator_manipulations_withheld_manifest_kept = ...
            report.stimulator_manipulations_withheld_manifest_kept + 1;
        report.manipulations_emitted = report.manipulations_emitted - 1;
    end
end
appended = appended(keep);
end

function paths = originalPaths(body)
%ORIGINALPATHS The original paths an epochfiles_ingested lists: its `files`
%   without v1's leading 'epochid://<epoch_id>' entry and without an empty
%   entry (an entry naming no file).
paths = {};
for f = manifestPaths(ingestedFilesOf(body))
    e = char(f{1});
    if isempty(strtrim(e)) || contains(e, '://'); continue; end
    paths{end+1} = e; %#ok<AGROW>
end
end

function result = noteKeptCarries(result, notes)
%NOTEKEPTCARRIES The `carried_as_v1` notes of the documents this pass keeps
%   whole, merged into RESULT.summary.migration_notes: the stimulus-log
%   archives with no presentation, carried as v1 ([an unmatched stimulus log
%   is carried as v1], Jess Haley, 2026-12-26), and the epochfiles_ingested
%   and ingested archives kept on the keep paths ([kept epoch-file documents
%   cite carry rows], Jess Haley, 2026-12-02; keptCarryNotes). They are
%   recorded here, after this pass's last v1_to_v2 call, because each
%   v1_to_v2 call resets the note buffer (resolveDeferredBaths's carryBaths
%   does the same).
if isempty(notes); return; end
did2.convert.reportNote('reset');
for k = 1:numel(notes)
    % carry-register: carry-170 carry-190 carry-191 carry-222 (the
    %   `[carry-222]` detail is written in stimulusLogOwners, the
    %   `[carry-170]`, `[carry-190]` and `[carry-191]` details in
    %   keptCarryNotes, below)
    did2.convert.reportNote('carried_as_v1', notes(k).class, notes(k).id, notes(k).detail);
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

function m = keepWhy(m, id, why)
%KEEPWHY Record WHY the document ID is kept whole ([kept epoch-file documents
%   cite carry rows]); a second reason for one document is added to the first.
if isempty(id); return; end
id = char(id);
if isKey(m, id)
    m(id) = [m(id) '; ' why];
else
    m(id) = why;
end
end

function [notes, report] = keptCarryNotes(keptUnchanged, docIds, classOf, epochFileWhy, ...
        archiveWhy, passOneCarried, skipIds, report, epochFileMalformed)
%KEPTCARRYNOTES The `carried_as_v1` notes of the epochfiles_ingested and
%   ingested archives this pass keeps whole, one per document, citing the
%   carry register row of its keep ([kept epoch-file documents cite carry
%   rows], Jess Haley, 2026-12-02, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/NDI-matlab#1352):
%     carry-190  an epochfiles_ingested not retired (refused_no_epoch,
%                rename_skipped_no_filenavigator,
%                rename_skipped_rows_without_home, rename_skipped_non_path_entry,
%                rename_skipped_no_rig_device, retire_kept_files_not_carried,
%                retire_kept_nothing_made)
%     carry-191  an ingested archive (daqreader_*_epochdata_ingested) kept
%                (archive_docs_kept_unowned_files,
%                archive_kept_clock_not_carried, archive_kept_referenced)
%   Only a source KEPTUNCHANGED(k) (kept as it came, in the final set) is
%   noted. A source pass 1 carried as v1 already has its note, and an id in SKIPIDS
%   (an archive the stimulus-log step noted, carry-222) is not noted again.
%   Counted epochfiles_kept_carry_noted and archives_kept_carry_noted.
%   EXCEPT: an epochfiles_ingested in EPOCHFILEMALFORMED (id -> element ids),
%   kept only because the elements its unwirable rows name were carried as
%   malformed, with no other keep reason, cites carry-170 and those elements:
%   malformed by dependency (Decided by Jess Haley, 2026-12-11 [an epoch file
%   kept for a malformed element is malformed]), counted
%   epochfiles_kept_malformed_noted instead.
if nargin < 9 || isempty(epochFileMalformed)
    epochFileMalformed = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
notes = struct('class', {}, 'id', {}, 'detail', {});
skip = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for i = 1:numel(skipIds)
    if ~isempty(skipIds{i}); skip(char(skipIds{i})) = true; end
end
tag = '([kept epoch-file documents cite carry rows], Jess Haley, 2026-12-02)';
for k = 1:numel(docIds)
    id = docIds{k};
    if ~keptUnchanged(k) || isempty(id) || isKey(passOneCarried, id) || isKey(skip, id)
        continue;
    end
    if strcmp(classOf{k}, 'epochfiles_ingested') && isKey(epochFileWhy, id) ...
            && isKey(epochFileMalformed, id) && ~contains(epochFileWhy(id), '; ')
        notes(end+1) = struct('class', classOf{k}, 'id', id, 'detail', sprintf( ...
            ['[carry-170] malformed: kept whole by dependency: its probe-map rows ' ...
            'name element(s) %s, carried as malformed v1 (carry-170), so they ' ...
            'cannot be wired: %s ([an epoch file kept for a malformed element is ' ...
            'malformed], Jess Haley, 2026-12-11)'], epochFileMalformed(id), ...
            epochFileWhy(id))); %#ok<AGROW>
        report.epochfiles_kept_malformed_noted = report.epochfiles_kept_malformed_noted + 1;
    elseif strcmp(classOf{k}, 'epochfiles_ingested') && isKey(epochFileWhy, id)
        notes(end+1) = struct('class', classOf{k}, 'id', id, 'detail', sprintf( ...
            ['[carry-190] needs_mapping: not retired, so kept whole: %s %s'], ...
            epochFileWhy(id), tag)); %#ok<AGROW>
        report.epochfiles_kept_carry_noted = report.epochfiles_kept_carry_noted + 1;
    elseif isArchiveClass(classOf{k}) && isKey(archiveWhy, id)
        notes(end+1) = struct('class', classOf{k}, 'id', id, 'detail', sprintf( ...
            ['[carry-191] needs_mapping: ingested archive not retired, so kept ' ...
            'whole: %s %s'], archiveWhy(id), tag)); %#ok<AGROW>
        report.archives_kept_carry_noted = report.archives_kept_carry_noted + 1;
    end
end
end

% ===================== builders ========================================

function obs = mkObservation(entry, subjectId, instrumentId, timeRefIds, ...
        sessionId, datestamp, acqSystemId, modeMethod)
% A recording row -> an observation of the specimen (did-schema #88: a
% direction + a value kind), the probe as instrument (T7), the rig as
% acquisition_system_id and the channels on the probe's wiring relation
% ([probe wiring is a relation]). Its value is the epoch's files:
% `data_body` true (2026-10-21, native v2 shape; mkEpochFileBodies builds them).
% MODEMETHOD, when not empty, is the recording or imaging mode, written as the
% observation's method term (recordingModeMethod).
if nargin < 7; acqSystemId = ''; end
if nargin < 8; modeMethod = []; end
methodOpt = {};
if ~isempty(modeMethod); methodOpt = {'Method', modeMethod}; end
% did-schema #88: the direction class plus ONE value-kind mixin
obs = did2.build.statement(entry.class, char(subjectId), ...
    recordingVariable(entry.variable), [], 'ValueKind', entry.mixin, ...
    'DataBody', true, ...
    'TimeReferenceIds', timeRefIds, 'InstrumentId', char(instrumentId), ...
    'AcquisitionSystemId', char(acqSystemId), methodOpt{:}, ...
    'SessionId', char(sessionId), 'CreationTimestamp', char(datestamp), ...
    'Validate', false);
end

function t = recordingVariable(name)
%RECORDINGVARIABLE The recording observation's variable term for the modality
%   variable NAME. Decided by Jess Haley, 2026-11-03 [voltage AFO, current
%   NCIT] (did-schema did_v2_go_forward_class_audit.md): "the recording
%   observation's variable for a voltage is AFO:AFR_0001916 "voltage" and for
%   a current NCIT:C48434 "Electrical Current"". Written by node and name, so
%   the node is there before did-schema registers AFO:AFR_0001916 (siblings
%   first). Decided by Jess Haley, 2026-11-30 [imaging intensity is the
%   registered term]: an imaging row's variable is NCIT:C221750 "Imaging Signal
%   Intensity" (localModality names it). A `spikes` row's spike times
%   (localModality's 'spike') are GO:0001508 "action potential" (registered),
%   the variable a sorted unit's train takes too: [spike times share one variable, the subject decides]
%   (Jess Haley, 2026-11-30, same document); the row's observation is about
%   the row's subject (the animal), which tells it from a unit's train. It was
%   the bare name "spike", with no node, before. Any other variable is looked
%   up by name, as before.
switch char(name)
    case 'voltage'
        t = did2.convert.registeredTerm('AFO:AFR_0001916', 'voltage');
    case 'current'
        t = did2.convert.registeredTerm('NCIT:C48434', 'Electrical Current');
    case 'spike'
        t = did2.convert.registeredTerm('GO:0001508', 'action potential');
    case 'Imaging Signal Intensity'
        t = did2.convert.registeredTerm('NCIT:C221750', 'Imaging Signal Intensity');
    otherwise
        t = did2.convert.registeredTerm('', name);
end
end

function node = modeNodeOf(modeMethod)
% the node of a recording observation's mode term ('' when it has none)
node = '';
if isstruct(modeMethod) && isscalar(modeMethod) && isfield(modeMethod, 'node')
    node = char(modeMethod.node);
end
end

function deferred = deferredTypesInBatch(result, docIds, bodies)
%DEFERREDTYPESINBATCH The `element type` statements pass 1 did not build
%   ([patch element type no longer built], Jess Haley, 2026-11-30;
%   did2.convert.deferredElementTypes) whose element is an `entity` of this
%   batch with no `element type` assertion of its own: element_id -> record.
deferred = containers.Map('KeyType', 'char', 'ValueType', 'any');
recs = did2.convert.deferredElementTypes('map', result);
if recs.Count == 0
    return;
end
entityIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
stated = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(bodies)
    if isempty(bodies{k}); continue; end
    % classOf reads an entity as its TYPE ('device', 'cell', ...; see
    % classNameOf), never 'entity', so the stored class is read here
    if strcmp(storedClassOf(bodies{k}), 'entity') && ~isempty(docIds{k})
        entityIds(docIds{k}) = true;
    end
    if ~isempty(elementTypeOfAssertion(bodies{k}))
        e = depValueOf(bodies{k}, 'entity_id');
        if ~isempty(e); stated(e) = true; end
    end
end
ids = recs.keys;
for i = 1:numel(ids)
    if isKey(entityIds, ids{i}) && ~isKey(stated, ids{i})
        deferred(ids{i}) = recs(ids{i});
    end
end
end

function c = storedClassOf(b)
% the stored document_class.class_name ('entity' for every entity)
c = '';
if isstruct(b) && isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    c = char(b.document_class.class_name);
end
end

function [report, result] = quarantineNotCarried(recs, report, result)
%QUARANTINENOTCARRIED The `element type` statements of the records RECS (a
%   cell) that this pass's rule would keep, quarantined unbuilt.
%   [element type not rebuilt carries the element] (Decided by Jess Haley,
%   2026-11-30, did-schema did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#486): where the kind and the recording modes cannot
%   rebuild the v1 word, the element is carried whole as v1, not kept with
%   an `element type` statement. +migrators_j/element.m carries it in pass 1
%   (carry-181) wherever its probe-map rows show it; a record reaching here
%   kept is one pass 1 deferred expecting a recording this pass did not make
%   (an epoch refused, an observation that did not validate). This pass
%   cannot carry an element converted in pass 1, so the statement pass 1
%   would have built goes to result.quarantine, word and all, and is counted
%   (mode_statements_quarantined_not_carried): a defect for the team, not a
%   statement. 0 in every corpus measured (Test code run 46434022080:
%   mode_statements_built_kept 0).
%   Proposed (not decided): quarantine, rather than carrying the element
%   from this pass.
if isempty(recs)
    return;
end
q = struct('original_body', {}, 'class_name', {}, 'identifier', {}, ...
    'reason', {}, 'failed_at', {});
for i = 1:numel(recs)
    rec = recs{i};
    try
        body = uncheckedTypeStatementBody(rec);
    catch
        body = jsonencode(struct('element_id', char(rec.element_id), 'type', char(rec.type)));
    end
    q(end+1) = struct('original_body', body, ...
        'class_name', 'assertion', ...
        'identifier', 'did2:convert:elementTypeNotCarried', ...
        'reason', sprintf(['[element type not rebuilt carries the element]: the ' ...
            '`element type` "%s" of element %s is not rebuilt by its kind and ' ...
            'recording modes, and pass 1 did not carry the element'], ...
            char(rec.type), char(rec.element_id)), ...
        'failed_at', did2.convert.migrationTime()); %#ok<AGROW>
end
report.mode_statements_quarantined_not_carried = ...
    report.mode_statements_quarantined_not_carried + numel(q);
if isfield(result, 'quarantine') && ~isempty(result.quarantine)
    result.quarantine = [reshape(result.quarantine, 1, []), q];
else
    result.quarantine = q;
end
end

function body = uncheckedTypeStatementBody(rec)
%UNCHECKEDTYPESTATEMENTBODY The JSON of the `element type` statement of the
%   record REC, built for its quarantine entry with the TermRegistry check off
%   for this call only: Jess Haley, 2026-12-01 [quarantine body built without
%   the term check], did-schema did_v2_go_forward_class_audit.md. A quarantine
%   body describes what could not be built normally, so it need not pass the
%   term registry; its bare "element type" label and v1 word are not
%   registered. The caller's setting is restored on return and on error, and
%   every other document this pass builds stays checked.
prevTermRegistry = did2.schema.cache.strictMode('TermRegistry', false);
restoreTermRegistry = onCleanup(@() did2.schema.cache.strictMode('TermRegistry', prevTermRegistry)); %#ok<NASGU>
body = jsonencode(deferredTypeStatement(rec));
end

function b = deferredTypeStatement(rec)
% the `element type` term assertion +migrators_j/element.m wrote (jStatement:
% session and timestamp of the v1 element, the v1 word exactly as v1 wrote it,
% a registered term only when its name IS the word), with the reserved id
typeTerm = did2.convert.registeredTerm('', char(rec.type));
if ~strcmp(char(typeTerm.name), char(rec.type))
    typeTerm = did2.build.term('', char(rec.type));
end
b = did2.build.statement('assertion', char(rec.element_id), ...
    did2.convert.registeredTerm('', 'element type'), typeTerm, ...
    'SessionId', char(rec.session_id), 'CreationTimestamp', char(rec.creation_timestamp), ...
    'Id', char(rec.statement_id), 'Validate', false, 'ValueKind', 'term');
end

function w = rebuiltWord(kindNode, modeNodes)
% the v1 word a shared device kind and its recording modes read back as: the
% one type they name, else the kind's general type ('' for a microscope)
w = did2.convert.elementTypeOfKindAndMode(kindNode, modeNodes);
if isempty(w)
    w = did2.convert.elementGeneralTypeOfKind(kindNode);
end
end

function t = elementTypeOfAssertionExact(b)
% the value name of an `element type` term assertion, exactly as written
% (edge blanks aside); '' for any other document
t = '';
v = kindCellOf(b, 'term');   % either layout
if isempty(v)
    return;
end
if isstruct(v) && isscalar(v) && isfield(v, 'name') && ~isempty(v.name)
    t = strtrim(char(v.name));
end
end

function t = recordingModeMethod(elementType)
%RECORDINGMODEMETHOD The decided recording or imaging mode of a probe-map row's
%   v1 type, as the method term of its recording observation; [] when no mode
%   term is decided for the type. The table, with each term's decision, is
%   did2.convert.elementRecordingMode (moved there so the round trip reads the
%   same one: did2.convert.elementTypeOfKindAndMode).
t = did2.convert.elementRecordingMode(elementType);
end

function m = mkManipulation(stimType, subjectId, instrumentId, anchorId, ...
        sessionId, datestamp, acqSystemId)
% A stimulator row -> a `manipulation` with value kind `term` of the specimen: the stimulator's
% term as both the variable and the term value (#66 increment 3), the stimulator
% element-subject as instrument (T7), the rig as acquisition_system_id, the
% channels on the stimulator's wiring relation ([probe wiring is a relation]).
% THE TERM ([no stimulator manipulation on a carried row], Jess Haley,
% 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md): the
% device's registered kind, did2.convert.elementDeviceKind of the row's v1
% type, where one exists ("stimulator" SNOMEDCT:36645008, "intraoral-cannula"
% NCIT:C50343, "optogenetic-fiber" NCIT:C50358), and SNOMEDCT:36645008
% "Stimulator" otherwise ("display", "stim-n-trode", "n-LED"). It was the row's
% type by name, which the registry held only for "stimulator".
if nargin < 7; acqSystemId = ''; end
typeTerm = stimulatorManipulationTerm(stimType);
m = did2.build.statement('manipulation', char(subjectId), typeTerm, typeTerm, ...
    'TimeReferenceIds', {anchorId}, 'InstrumentId', char(instrumentId), ...
    'AcquisitionSystemId', char(acqSystemId), ...
    'SessionId', char(sessionId), 'CreationTimestamp', char(datestamp), ...
    'Validate', false, 'ValueKind', 'term');
end

function t = stimulatorManipulationTerm(stimType)
% a kept stimulator manipulation's term (mkManipulation): the v1 type's
% registered device kind, else SNOMEDCT:36645008 "Stimulator"
t = did2.convert.elementDeviceKind(stimType);
if isempty(t)
    t = did2.build.term('SNOMEDCT:36645008', 'Stimulator');
end
t = did2.convert.registeredTerm(char(t.node), char(t.name));
end

function et = archiveEpochTable(b)
% the v1 archive's `daqreader_epochdata_ingested.epochtable` (struct() if none)
et = struct();
if isfield(b, 'daqreader_epochdata_ingested') && isstruct(b.daqreader_epochdata_ingested) ...
        && isscalar(b.daqreader_epochdata_ingested) ...
        && isfield(b.daqreader_epochdata_ingested, 'epochtable') ...
        && isstruct(b.daqreader_epochdata_ingested.epochtable) ...
        && isscalar(b.daqreader_epochdata_ingested.epochtable)
    et = b.daqreader_epochdata_ingested.epochtable;
end
end

function tf = archiveClocksCarried(k, statsByIdx, idsByIdx, survivor)
% true when every clock archive K states with times is on an emitted time
% reference: its epochtable was read, none of its clocks was refused, and each
% reference built from it was named by a surviving observation
tf = false;
if ~isKey(statsByIdx, k); return; end
st = statsByIdx(k);
if st.refused > 0; return; end
ids = idsByIdx(k);
for i = 1:numel(ids)
    if ~isKey(survivor, ids{i}); return; end
end
tf = true;
end

function anchor = mkEpochAnchor(epochDocId, sessionId, ~)
% "during the epoch": the time model's (did-schema #306) epoch's one time with
% no reading (did2.convert.epochDuringTime), shared
anchor = did2.convert.epochDuringTime(char(epochDocId), char(sessionId), ...
    'FoldedId', did2.convert.mintId('build:relative_time_reference'));
end

function ids = oneTime(ids)
% [an interaction has one time] (Jess Haley, 2026-12-02): on the time model's
% schema a statement names ONE time, its epoch's (the first); the epoch's
% clock times are found by their frame_id, not named by the statement. They
% are still emitted with it (newGroupClock).
if numel(ids) > 1
    ids = ids(1);
end
end

function [variableName, valueNode] = assertionTerms(b)
% an assertion's variable name and its term value's node ('' when absent)
variableName = '';
valueNode = '';
st = did2.document.blockOf(b, 'statement');   % either layout
if ~isempty(st) && isfield(st, 'variable')
    v = st.variable;
    if isstruct(v) && isfield(v, 'name'); variableName = char(v.name); end
end
v = kindCellOf(b, 'term');
if isstruct(v) && isfield(v, 'node'); valueNode = char(v.node); end
end

function rel = mkWiring(probeId, acqSystemId, channels, anchorId, sessionId, datestamp)
% [probe wiring is a relation] / [wiring relation term] (Jess Haley,
% 2026-11-01): the probe `connected to` (RO:0002170) its acquisition system
% (ACQSYSTEMID: the rig's device entity since [acquisition system is a device
% entity], Jess Haley 2026-11-19; the acquisition_system for a rig with none),
% timed by the epoch's anchor, one condition per channel type: variable the
% channel-type term, value the matrix of that type's numbers. v1's
% devicestring may give one type in several adjacent groups ('ai1-4;ai9');
% they are joined here, in order, so a variable appears once (a type whose
% groups are not adjacent never reaches here: typesInterleaved).
conds = {};
seen = {};
for i = 1:numel(channels)
    node = char(channels(i).type.node);
    j = find(strcmp(seen, node), 1);
    if isempty(j)
        seen{end+1} = node; %#ok<AGROW>
        conds{end+1} = {channels(i).type, double(channels(i).numbers(:)')}; %#ok<AGROW>
    else
        conds{j}{2} = [conds{j}{2}, double(channels(i).numbers(:)')];
    end
end
entries = cell(1, numel(conds));
for i = 1:numel(conds)
    entries{i} = did2.build.condition(conds{i}{1}, 'Matrix', conds{i}{2});
end
rel = did2.build.directedRelation(char(probeId), char(acqSystemId), ...
    did2.convert.registeredTerm('RO:0002170', 'connected to'), ...
    'TimeReferenceIds', {char(anchorId)}, ...
    'Fields', struct('conditions', {did2.build.list(entries{:})}), ...
    'SessionId', char(sessionId), 'CreationTimestamp', char(datestamp), ...
    'Validate', false);
end

function [groupOf, foldedInto, disagree] = severalRowsPlan(rows)
%SEVERALROWSPLAN Which rows of one probe map are one probe's several rows,
%   and how they merge.
%   Decided by Jess Haley, 2026-11-03, did-schema
%   did_v2_go_forward_class_audit.md [probe in several rows is one wiring]: a
%   probe listed in several rows of one epoch's probe map (a stimulator once
%   per marker channel, mk1..mk7) is wired by ONE `connected to` relation per
%   acquisition system, holding all its rows' channels, and the rows' alike
%   statements merge into one. Guards: (1) channels kept in row order, never
%   sorted; (2) one relation per acquisition system the rows name; (3) only
%   rows that agree on everything else (e.g. the subject column) merge,
%   otherwise the rows keep their v1 document, counted.
%
%   A probe is a row's (name, reference), as NDI's epochprobemapmatch and
%   probeLocalIdentifier read it; only rows that name a device count (a row
%   with no devicestring is wired by nothing, and is read as before). For a
%   probe in two or more such rows:
%     - the rows AGREE when their name, reference, type and subjectstring are
%       the same text. Then the rows are grouped by the device name of their
%       devicestring (the acquisition system), each group in row order: its
%       first row LEADS (groupOf{lead} = the group's rows, in row order) and
%       every later row FOLDS into it (foldedInto(row) = lead). A group of one
%       row is an ordinary row.
%     - otherwise every such row of the probe is marked DISAGREE.
%   ROWS is parseProbemapRows' struct array.
n = numel(rows);
groupOf = cell(1, n);
foldedInto = zeros(1, n);
disagree = false(1, n);
probeKeys = cell(1, n);
for r = 1:n
    probeKeys{r} = '';
    if isempty(rows(r).devicestring); continue; end
    probeKeys{r} = probeLocalIdentifier(rows(r).name, rows(r).reference);
end
named = find(~cellfun(@isempty, probeKeys));
done = false(1, n);
for r = named
    if done(r); continue; end
    same = named(strcmp(probeKeys(named), probeKeys{r}));
    done(same) = true;
    if isscalar(same); continue; end
    agree = true;
    for f = {'name', 'reference', 'type', 'subjectstring'}
        vals = arrayfun(@(i) char(rows(i).(f{1})), same, 'UniformOutput', false);
        if ~all(strcmp(vals, vals{1}))
            agree = false;
        end
    end
    if ~agree
        disagree(same) = true;
        continue;
    end
    devs = arrayfun(@(i) deviceNameOf(rows(i).devicestring), same, 'UniformOutput', false);
    taken = false(1, numel(same));
    for i = 1:numel(same)
        if taken(i); continue; end
        g = find(strcmp(devs, devs{i}));    % in row order
        taken(g) = true;
        groupOf{same(i)} = same(g);
        foldedInto(same(g(2:end))) = same(i);
    end
end
end

function d = deviceNameOf(devicestring)
% the device (acquisition system) name of a devicestring, as parseDeviceString
% reads it
[d, ~, ~] = parseDeviceString(devicestring);
end

function tf = typesInterleaved(channels)
% true when a channel type's groups are not contiguous ('ai1-4;di1;ai9'):
% joining them into one condition would reorder the probe's channels
tf = false;
seen = {};
last = '';
for i = 1:numel(channels)
    node = char(channels(i).type.node);
    if strcmp(node, last); continue; end
    if any(strcmp(seen, node)); tf = true; return; end
    seen{end+1} = node; %#ok<AGROW>
    last = node;
end
end

function tf = channelsBindable(channels)
% a wiring condition's variable is one of the ten channel types (did-schema
% #88, Jess Haley 2026-10-22 [channel types]; ai | ao | di | do before). did2.convert.channelType gives a node to exactly those, so a
% type is bindable when it has a node: compared BY NODE ([vocabulary nodes]
% L2), never by label.
tf = true;
for i = 1:numel(channels)
    if isempty(char(channels(i).type.node))
        tf = false; return;
    end
end
end

function n = derivedReadModes(channels)
% how many channel groups name one of NDI's eight derived read modes, which
% are not channel types ([channel types])
n = 0;
for i = 1:numel(channels)
    [~, kind] = did2.convert.channelType(char(channels(i).type.name));
    if isempty(char(channels(i).type.node)) && strcmp(kind, 'derived')
        n = n + 1;
    end
end
end

function [acBodyById, out, stats, timeOfAc, docsOfTime, acOfEpoch, cloneOrigin, ...
        acEpochsById, acSidById] = groupWirings(acBodyById, acEpochsById, acSidById, ...
        epochStringById, acRigById, acKeyById, anchorByEpochId)
%GROUPWIRINGS THE TIME MODEL (DID-matlab #484 W1, W2). Decided by Jess
%   Haley, 2026-12-02 (did-schema did_v2_go_forward_class_audit.md):
%   [a wiring names its epoch group through its time]: a wiring recorded once
%   for a group of epochs names the group as the frame of its time: the
%   time's frame_id is the standing group entity of epochs (T20, [group of
%   epochs frames a statement]), origin_relation RO:0002092 "happens during",
%   no reading; no new field on the relation.
%   ONE GROUP PER RIG SETUP. Decided by Jess Haley, 2026-12-27 [one epoch
%   group per rig setup], which revisits [one epoch group per distinct epoch
%   set] ("a content id of the sorted epoch ids"): "the wirings a rig holds
%   together share one standing epoch group per rig setup in a session; each
%   new epoch adds one `member of` to its rig setup's group; a rewiring
%   starts a new group." A rig's SETUP in an epoch is the set of its wirings
%   that hold in that epoch, each by its wiring key (session, probe, rig,
%   channels; wiringKey), so the epochs of one session in which a rig holds
%   the same wirings share one group, whose id is a content id of that
%   setup (session, rig, wiring keys), not of its epochs; epochs join it by
%   member_of. A wiring that holds across a rewiring (its rig holds it in
%   epochs of two setups) is one relation per setup, each timed by its
%   setup's group: the first (by setup key) keeps the wiring's id, each other
%   takes a content id of (wiring, group) (CLONEORIGIN: clone id -> the
%   wiring's id). Proposed (not decided): that split, which the decision
%   implies ("a rewiring starts a new group") but does not spell out.
%   A SETUP HELD IN ONE EPOCH. A wiring held for ONE epoch keeps that epoch's
%   anchor as its time, as today ([a one-epoch wiring keeps its epoch's
%   time]); a setup held in one epoch is read the same way, so its wirings
%   keep that epoch's anchor and it makes no group. Proposed (not decided):
%   applying that rule to a one-epoch setup.
%   OUT holds each group entity, its member_of relations and its time, once
%   per (session, rig, setup). The wiring bodies in ACBODYBYID are rewritten
%   to name their time (and each split adds its relation). TIMEOFAC: wiring
%   id -> its group's time id; DOCSOFTIME: group time id -> the ids of the
%   group, its memberships and its time (emitted with a surviving wiring);
%   ACOFEPOCH: '<wiring id>|<epoch id>' -> the relation of that wiring that
%   holds in that epoch. ACEPOCHSBYID and ACSIDBYID are returned with each
%   relation's own epochs and session.
stats = struct('grouped', 0, 'groups', 0, 'members', 0, 'setups', 0, 'split', 0, ...
    'setup_epochs', 0, 'setups_multi', 0, 'setup_epochs_shared', 0);
out = {};
timeOfAc = containers.Map('KeyType', 'char', 'ValueType', 'char');
docsOfTime = containers.Map('KeyType', 'char', 'ValueType', 'any');
acOfEpoch = containers.Map('KeyType', 'char', 'ValueType', 'char');
cloneOrigin = containers.Map('KeyType', 'char', 'ValueType', 'char');
made = containers.Map('KeyType', 'char', 'ValueType', 'char');   % setup key -> group time id
groupType = did2.convert.registeredTerm(did2.build.vocabulary('entity_type', 'group'), 'Group');
memberOf = did2.build.term(did2.build.vocabulary('relation', 'member_of'), 'member of');
ids = acEpochsById.keys;
% each (session, rig, epoch): the keys of the rig's wirings that hold in it
keysOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(ids)
    acId = ids{k};
    if ~isKey(acBodyById, acId) || ~isKey(acRigById, acId); continue; end
    epochs = acEpochsById(acId);
    for e = 1:numel(epochs)
        ek = [acSidById(acId) '|' acRigById(acId) '|' epochs{e}];
        held = {};
        if isKey(keysOf, ek); held = keysOf(ek); end
        held{end+1} = acKeyById(acId); %#ok<AGROW>
        keysOf(ek) = held;
    end
end
% the setup of each (session, rig, epoch), and each setup's epochs
setupOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
epochsOfSetup = containers.Map('KeyType', 'char', 'ValueType', 'any');
ek = keysOf.keys;
for i = 1:numel(ek)
    parts = strsplit(ek{i}, '|');
    epochId = parts{end};
    sr = strjoin(parts(1:end-1), '|');
    sk = [sr '|' strjoin(sort(unique(keysOf(ek{i}))), char(1))];
    setupOf(ek{i}) = sk;
    held = {};
    if isKey(epochsOfSetup, sk); held = epochsOfSetup(sk); end
    held{end+1} = epochId; %#ok<AGROW>
    epochsOfSetup(sk) = held;
end
stats.setups = double(epochsOfSetup.Count);
% report only (census counters, 2026-12-30): the (session, rig, epoch)
% holdings, the setups held in 2+ epochs, and the epochs those hold
stats.setup_epochs = double(keysOf.Count);
sv = epochsOfSetup.values;
for i = 1:numel(sv)
    ne = numel(unique(sv{i}));
    if ne >= 2
        stats.setups_multi = stats.setups_multi + 1;
        stats.setup_epochs_shared = stats.setup_epochs_shared + ne;
    end
end
for k = 1:numel(ids)
    acId = ids{k};
    if ~isKey(acBodyById, acId); continue; end
    epochs = sort(acEpochsById(acId));
    sid = acSidById(acId);
    if ~isKey(acRigById, acId)
        for e = 1:numel(epochs); acOfEpoch([acId '|' epochs{e}]) = acId; end
        continue;
    end
    rig = acRigById(acId);
    % the wiring's epochs, by the setup its rig holds in each
    sks = cellfun(@(e) setupOf([sid '|' rig '|' e]), epochs, 'UniformOutput', false);
    [uks, ~, which] = unique(sks);
    body0 = acBodyById(acId);
    for u = 1:numel(uks)
        sk = uks{u};
        mine = epochs(which == u);
        setupEpochs = sort(epochsOfSetup(sk));
        relId = acId;
        if u > 1
            % a wiring held across a rewiring: its relation for this setup
            relId = did2.convert.contentId('wiring per rig setup', ...
                struct('wiring_id', acId, 'setup', strrep(sk, char(1), char(10))));
            cloneOrigin(relId) = acId;
            stats.split = stats.split + 1;
        end
        b = body0;
        if numel(setupEpochs) < 2
            % a setup held in one epoch: the wiring keeps that epoch's anchor
            if isKey(anchorByEpochId, setupEpochs{1})
                b = withTime(b, anchorByEpochId(setupEpochs{1}));
            end
        else
            if ~isKey(made, sk)
                first = numel(out) + 1;
                what = struct('session_id', sid, 'rig_id', rig, ...
                    'wirings', {reshape(sort(unique(strrep(strsplit( ...
                        sk(numel([sid '|' rig '|'])+1:end), char(1)), char(0), char(10)))), 1, [])});
                groupId = did2.convert.contentId('rig setup epoch group', what);
                labels = cellfun(@(e) epochLabel(epochStringById, e), setupEpochs, 'UniformOutput', false);
                groupDoc = did2.build.document('entity', ...
                    struct('type', groupType, 'name', ['epochs ' strjoin(sort(labels), ', ')]), ...
                    'Id', groupId, 'SessionId', sid, 'Validate', false);
                out{end+1} = groupDoc; %#ok<AGROW>
                stats.groups = stats.groups + 1;
                for e = 1:numel(setupEpochs)
                    % [relation endpoints checked on build]: the group is at
                    % hand (the epochs are ids here)
                    out{end+1} = did2.build.directedRelation(setupEpochs{e}, groupId, memberOf, ...
                        'Id', did2.convert.contentId('epoch group membership', ...
                            struct('epoch_id', setupEpochs{e}, 'group_id', groupId)), ...
                        'SessionId', sid, 'Validate', false, 'Endpoints', {groupDoc}); %#ok<AGROW>
                    stats.members = stats.members + 1;
                end
                t = did2.build.timeReference('Frame', groupId, ...
                    'OriginRelation', did2.convert.originRelation('within'), ...
                    'Id', did2.convert.contentId('epoch group time', struct('group_id', groupId)), ...
                    'SessionId', sid, 'Validate', false);
                if isa(t, 'did2.document'); t = t.toStruct(); end
                out{end+1} = t; %#ok<AGROW>
                made(sk) = char(did2.document.idOf(t));
                docsOfTime(char(did2.document.idOf(t))) = cellfun(@docIdOf, out(first:end), 'UniformOutput', false);
            end
            b = withTime(b, made(sk));
            timeOfAc(relId) = made(sk);
            stats.grouped = stats.grouped + 1;
        end
        if u > 1
            b = withId(b, relId);
        end
        acBodyById(relId) = b;
        acEpochsById(relId) = reshape(mine, 1, []);
        acSidById(relId) = sid;
        for e = 1:numel(mine); acOfEpoch([acId '|' mine{e}]) = relId; end
    end
end
end

function relId = setupWiringOf(acId, anchorId, epochOfAnchorId, acOfEpoch)
% the relation of wiring ACID that holds in the epoch of ANCHORID (groupWirings:
% one relation per rig setup); ACID itself when it is not split or unknown
relId = acId;
if isempty(acId) || isempty(anchorId) || ~isKey(epochOfAnchorId, anchorId); return; end
k = [char(acId) '|' epochOfAnchorId(anchorId)];
if isKey(acOfEpoch, k); relId = acOfEpoch(k); end
end

function b = withId(b, id)
% the wiring body B with base.id ID (a wiring's relation for another rig setup)
isDoc = isa(b, 'did2.document');
if isDoc; b = b.toStruct(); end
b = did2.document.setIdOf(b, char(id));
if isDoc; b = did2.document(b); end
end

function id = docIdOf(d)
% a built document's base.id
id = did2.document.idOf(d);   % either layout, struct or did2.document
end

function s = epochLabel(epochStringById, epochId)
% an epoch's v1 string, for the group's name (its id when none is known)
s = epochId;
if isKey(epochStringById, epochId); s = epochStringById(epochId); end
end

function b = withTime(b, timeId)
% the wiring body B with its time_reference_id edge naming TIMEID
isDoc = isa(b, 'did2.document');
if isDoc; b = b.toStruct(); end
deps = b.depends_on;
wasCell = iscell(deps);
if wasCell; deps = [deps{:}]; end
for j = 1:numel(deps)
    if strcmp(char(deps(j).name), 'time_reference_id')
        if isfield(deps, 'value'); deps(j).value = timeId; end
        if isfield(deps, 'document_id'); deps(j).document_id = timeId; end
    end
end
if wasCell; deps = num2cell(deps); end
b.depends_on = deps;
if isDoc; b = did2.document(b); end
end

function k = wiringKey(sessionId, probeId, acqSystemId, anchorId, channels)
parts = {char(sessionId), char(probeId), char(acqSystemId), char(anchorId)};
for i = 1:numel(channels)
    t = channels(i).type;
    key = char(t.node);
    if isempty(key); key = char(t.name); end
    parts{end+1} = [key sprintf('%d,', channels(i).numbers)]; %#ok<AGROW>
end
k = strjoin(parts, char(0));
end

function t = mkOntologyTerm(node, name)
t = struct('node', char(node), 'name', char(name));
end

function key = sourceKey(docId, body)
%SOURCEKEY The key this pass mints a source's ids from: its id, or, for a
%   source stating none, 'content|' and did2.convert.mintKey's content key
%   ([ids from content when v1 states none], Jess Haley, 2026-11-12), so two
%   sources with no id never mint the same ids.
key = char(docId);
if isempty(key)
    key = ['content|' did2.convert.mintKey(body)];
end
end

function paths = manifestPaths(files)
% FILES without v1's leading 'epochid://<epoch_id>' entry
paths = files;
if ~isempty(paths) && startsWith(paths{1}, 'epochid://')
    paths = paths(2:end);
end
end

function report = countManifestEntries(report, body)
% counts each entry of an epochfiles_ingested list by kind: the leading
% 'epochid://' entry, a path, or not a path (manifestNonPathEntries)
files = ingestedFilesOf(body);
nBad = numel(manifestNonPathEntries(body));
nLead = double(~isempty(files) && startsWith(char(files{1}), 'epochid://'));
report.manifest_entries_epochid = report.manifest_entries_epochid + nLead;
report.manifest_entries_not_a_path = report.manifest_entries_not_a_path + nBad;
report.manifest_entries_path = report.manifest_entries_path + numel(files) - nLead - nBad;
end

function bad = manifestNonPathEntries(body)
%MANIFESTNONPATHENTRIES The entries of an epochfiles_ingested list that are
%   not file paths: an empty entry, or any 'scheme://' entry other than the
%   leading 'epochid://' one. [manifest file list is file_paths]: such an
%   entry is refused, never dropped.
files = ingestedFilesOf(body);
bad = {};
for i = 1:numel(files)
    e = char(files{i});
    if i == 1 && startsWith(e, 'epochid://')
        continue;
    end
    if isempty(strtrim(e)) || ~isempty(regexp(e, '^[A-Za-z][A-Za-z0-9+.-]*://', 'once'))
        bad{end+1} = ['"' e '"']; %#ok<AGROW>
    end
end
end

function files = ingestedFilesOf(body)
%INGESTEDFILESOF The `files` list off an epochfiles_ingested block, {} if absent.
files = {};
if ~isstruct(body) || ~isfield(body, 'epochfiles_ingested') ...
        || ~isstruct(body.epochfiles_ingested)
    return;
end
blk = body.epochfiles_ingested;
if isfield(blk, 'files') && ~isempty(blk.files)
    v = blk.files;
    if iscell(v); files = v(:)';
    elseif ischar(v); files = {v};
    elseif isstring(v); files = cellstr(v(:)');
    end
end
end

function k = obs30TripleKey(subjectId, instrumentId, className, valueKind)
%OBS30TRIPLEKEY The (subject, instrument, class, value kind) key a probemap
%   observation and the #30 observation it supersedes must share (did-schema
%   #88: the class is the direction, the value kind its mixin). NUL-joined so
%   no component value can bleed into the next (ids and class names never
%   contain NUL).
k = [char(subjectId), char(0), char(instrumentId), char(0), char(className), ...
    char(0), char(valueKind)];
end

% ===================== the device string ==============================

function ch = emptyChannels()
%EMPTYCHANNELS A 0x0 struct array of the channels shape, so `isempty` is true and
%   the observation OMITS the field (absent-is-valid) when no device string
%   parsed. Fields match the pre-#88 subject_observation.channels ({type, numbers}).
ch = struct('type', {}, 'numbers', {});
end

function [deviceName, channels, ok] = parseDeviceString(devicestring)
%PARSEDEVICESTRING Split v1's devicestring into a device NAME and grouped
%   {type, numbers} CHANNELS -- the two halves the epoch plan mounts on the
%   observation. Format (ndi daqsystemstring / acquisition_channels.json):
%
%       'intan1:ai27-28,45,88;di1-4'
%        \____/ \_______________________/
%        name   groups, ';'-separated; each is a TYPE (letters) + a
%               ','-separated list of numbers or 'a-b' inclusive ranges.
%
%   `deviceName` is '' when there is no ':'. `channels` is a struct array, one
%   entry per group. `ok` is false when a group could not be parsed; what did
%   parse is still emitted (partial, never invented).
deviceName = '';
channels = emptyChannels();
ok = true;
s = strtrim(char(devicestring));
if isempty(s); return; end
colon = find(s == ':', 1);
if isempty(colon)
    deviceName = s;      % a bare device name, no channel spec
    return;
end
deviceName = strtrim(s(1:colon-1));
spec = strtrim(s(colon+1:end));
if isempty(spec); return; end
groups = strsplit(spec, ';');
for g = 1:numel(groups)
    grp = strtrim(groups{g});
    if isempty(grp); continue; end
    tok = regexp(grp, '^([A-Za-z]+)(.*)$', 'tokens', 'once');
    if isempty(tok); ok = false; continue; end
    [nums, numsOk] = parseNumberSpec(tok{2});
    if ~numsOk; ok = false; end
    % the v1 prefix -> its channel type term (Jess Haley 2026-10-22 [channel
    % types]); a derived read mode or an unknown prefix stays a bare label,
    % which channelsBindable refuses and the caller counts
    channels(end+1) = struct('type', did2.convert.channelType(tok{1}), ...
        'numbers', nums); %#ok<AGROW>
end
end

function [nums, ok] = parseNumberSpec(s)
%PARSENUMBERSPEC 'ai27-28,45,88' tail -> [27 28 45 88]. Comma-separated single
%   numbers or 'a-b' inclusive ranges. ok is false on an unparsable token.
nums = [];
ok = true;
s = strtrim(char(s));
if isempty(s); return; end
parts = strsplit(s, ',');
for p = 1:numel(parts)
    part = strtrim(parts{p});
    if isempty(part); continue; end
    rng = regexp(part, '^(\d+)-(\d+)$', 'tokens', 'once');
    if ~isempty(rng)
        a = str2double(rng{1}); b = str2double(rng{2});
        if isfinite(a) && isfinite(b) && b >= a
            nums = [nums, a:b]; %#ok<AGROW>
        else
            ok = false;
        end
        continue;
    end
    v = str2double(part);
    if isfinite(v) && v == floor(v)
        nums = [nums, v]; %#ok<AGROW>
    else
        ok = false;
    end
end
end

% ===================== the modality map ================================

function [entries, disposition] = localModality(elementType)
%LOCALMODALITY DUPLICATE of +migrators_j/private/jRecordingModality's type map,
%   reconstructed here because that private helper is unreachable from +convert.
%   Its rows are pinned against jRecordingModality's by
%   testResolveEpochProbemap.m so the two cannot drift. Covers the SAME rows;
%   `multichannel` is dropped (this pass mints no body, so there is no axis to
%   flag). Since 2026-10-21 there is NO divergence: imaging maps to
%   an observation of intensity with disposition 'recording', as in jRecordingModality
%   (it was 'image_deferred'; see the note below). If jRecordingModality gains a
%   row, add it here and update that test.
if nargin < 1 || isempty(elementType); elementType = ''; end
key = lower(strtrim(char(elementType)));

entries = emptyEntries();
disposition = 'unresolved';
if isempty(key); return; end

% ONE READING (code audit batch 1 (C13), Jess Haley, 2026-11-26, under [one
% correct reading]; jRecordingModality's header): 'event' is no longer read as
% a stimulator, and a bare 'patch' / 'sharp' no longer as both voltage and
% current. All three are 'unresolved', so the row writes nothing and its
% epoch's v1 epochfiles_ingested is carried whole (rows_unresolved_modality).
if any(strcmp(key, {'stimulator', 'intraoral-cannula', ...
        'optogenetic-fiber', 'display', 'stim-n-trode', 'n-led'}))
    disposition = 'stimulator';
    return;
end

% multi-site electrode families: 'n-trode' and any '...electrode-' stem
if strcmp(key, 'n-trode') || ~isempty(regexp(key, '^([a-z0-9_]*_)?electrode-', 'once'))
    entries = mkEntry('voltage', 'voltage');
    disposition = 'recording';
    return;
end

% IMAGE IS DEFERRED, NOT UNRESOLVED. Imaging types ARE a recognised modality --
% jRecordingModality maps them to an intensity `observation` and the entry below records
% that mapping so the map still mirrors it -- but they cannot be emitted VALIDLY
% in increment 1. `image` is the one data_type whose `value` cell is
% mustBeNonEmpty, and a probemap row carries NO raster metadata, so every
% descriptor (dtype/axes/color_model) is genuinely unknown. A blank `value` cell
% is REFUSED by the #38 NonVacuousFields gate (armed by default: +did2/+schema/
% cache.m validateField -> did2:validation:vacuousField), and inventing a dtype
% to satisfy it is exactly the guess R6/#30 wrote their rule against. So imaging
% is COUNTED (rows_image_deferred) and left to the second pass, which reaches the
% raster metadata -- never emitted as a vacuous husk. This differs from
% jRecordingModality only in the DISPOSITION (the type->leaf mapping is identical);
% jRecordingObservation carries the same latent blank-cell shape, untested because
% its own tests validate with Validate=false.
%
% NO LONGER DEFERRED, 2026-10-21 (the paragraph above is history): #88 maps a
% camera frame to an observation of `intensity` (jRecordingModality, row for row), and
% with the frames in the epoch's file bodies (`data_body` true) no value cell is
% needed, so there is nothing to leave blank.
if any(strcmp(key, {'wide-field-imaging', 'two-photon-imaging', ...
        'one-photon-imaging', 'brightfield-imaging'}))
    % [imaging intensity is the registered term] (Decided by Jess Haley,
    % 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md): the
    % variable is NCIT:C221750 "Imaging Signal Intensity" (recordingVariable),
    % no longer the bare name "intensity"; the value kind stays `intensity`
    entries = mkEntry('intensity', 'Imaging Signal Intensity');
    disposition = 'recording';
    return;
end

switch key
    case {'patch-vm', 'patch-attached', 'sharp-vm'}
        entries = mkEntry('voltage', 'voltage');
    case {'patch-i', 'sharp-i', 'sharp-im'}
        entries = mkEntry('current', 'current');
    case 'spikes'
        entries = mkEntry('time', 'spike');
    case {'ecg', 'eeg'}
        entries = mkEntry('voltage', 'voltage');
    case 'accelerometer'
        entries = mkEntry('acceleration', 'acceleration');
    case 'thermometer'
        entries = mkEntry('temperature', 'temperature');
    otherwise
        return;   % 'lick-spout', 'reward-well', 'ppg', 'patch', 'sharp', 'event', anything new -> unresolved
end
disposition = 'recording';
end

function e = emptyEntries()
e = struct('class', {}, 'mixin', {}, 'variable', {});
end

function e = mkEntry(mixin, variable)
% did-schema #88: an `observation` (the direction) listing ONE value-kind mixin
e = struct('class', 'observation', 'mixin', mixin, 'variable', variable);
end

% ===================== probemap parsing ================================

function rows = parseProbemapRows(s)
%PARSEPROBEMAPROWS All FIVE columns per probe row of a serialize() char.
%   Extends epochMint's parseProbemap (which returns only nrows + subjectstring)
%   to the whole row. The writer (NDI epochprobemap_daqsystem.serialize) emits a
%   5-column tab-delimited HEADER then one '\n'-terminated line per probe:
%   name<TAB>reference<TAB>type<TAB>devicestring<TAB>subjectstring. On an
%   unrecognised header every non-empty line is treated as a data row, so a real
%   row is never dropped to a mis-detected header.
rows = struct('name', {}, 'reference', {}, 'type', {}, ...
    'devicestring', {}, 'subjectstring', {});
s = char(s);
tab = sprintf('\t');
nl  = sprintf('\n');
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
for i = 1:numel(dataLines)
    cols = strsplit(dataLines{i}, tab, 'CollapseDelimiters', false);
    rows(end+1) = struct( ...
        'name',          colAt(cols, 1), ...
        'reference',     colAt(cols, 2), ...
        'type',          colAt(cols, 3), ...
        'devicestring',  colAt(cols, 4), ...
        'subjectstring', colAt(cols, 5)); %#ok<AGROW>
end
end

function v = colAt(cols, i)
if numel(cols) >= i; v = strtrim(cols{i}); else; v = ''; end
end

function s = probemapCharOf(body)
%PROBEMAPCHAROF The `epochprobemap` value off an epochfiles_ingested body, '' if
%   absent/empty or not a char. Snake-first with a camelCase fallback.
s = '';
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
        if ischar(v); s = v; elseif isstring(v) && isscalar(v); s = char(v); end
        return;
    end
end
end

function es = epochStringOf(body)
%EPOCHSTRINGOF The epoch-id char field off an epochfiles_ingested block.
es = '';
if ~isstruct(body) || ~isfield(body, 'epochfiles_ingested') ...
        || ~isstruct(body.epochfiles_ingested)
    return;
end
es = charField(body.epochfiles_ingested, {'epoch_id', 'epochId', 'epochid'});
end

function lid = probeLocalIdentifier(name, reference)
%PROBELOCALIDENTIFIER The element-subject local_identifier a probe row maps to.
%   +migrators_j/element.m's, did2.convert.elementHandle: 'name | reference',
%   or the name alone ([element local identifier is name and reference], Jess
%   Haley, 2026-10-26; written beside the entity's `name` since [element name
%   and reference stored apart], 2026-10-29). The probemap serialises
%   `reference` with int2str and elementHandle writes an integer reference
%   with int2str, so the two meet. '' when the pair cannot be written (both
%   empty, or a reference that is not one number or text: element.m carries
%   such an element; nothing matches).
if (ischar(reference) || isstring(reference)) ...
        && ~isempty(regexp(strtrim(char(reference)), '^-?\d+$', 'once'))
    reference = str2double(strtrim(char(reference)));   % the int2str text
end
lid = did2.convert.elementHandle(char(name), reference);
end

% ===================== the epoch files as bodies (2026-10-21) ==========

function [out, report, quarantine, archiveCarried, kindNotes, sourceBodies] = mkEpochFileBodies(specs, emittedIds, bodies, ...
        docIds, readerIdByNavId, archiveIdxByKey, options, report, ownerCtx, rigKindsByNav)
%MKEPOCHFILEBODIES One opaque_body per epoch file, owned by every surviving
%   recording observation of that epoch (owner_id repeats). Ingested: the
%   archive's attached series, carried as attached; a digital, auxiliary or
%   analog output channel group is owned by its own statement instead
%   (groupOwner, [non-specimen channel groups get their own owner]).
%   Otherwise: the files the cache names, by location, each in the format of
%   the rig file kind it is placed under (epochFileFormat; KINDNOTES, one
%   per file placed under no single kind, for the migration report).
%   An INGESTED epoch ALSO keeps every original file its v1 cache lists as
%   a by-location body, beside the archive's bodies (Decided by Jess Haley,
%   2026-12-29 [ingested epochs keep their source files], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md: "Should ingested epochs
%   keep their original .mat/.smr files as by-location bodies, as
%   non-ingested epochs already do?" "Ok"), each in the format, and so the
%   role, of the rig file kind it is placed under (sourceFileBodies).
%   SOURCEBODIES: source epochfiles_ingested id -> {ids, paths} of the
%   by-location bodies made of its files (both kinds of epoch), for the
%   retire guard (retireDecision).
%   Validated here; a quarantine is a real defect.
out = {};
sourceBodies = containers.Map('KeyType', 'char', 'ValueType', 'any');
quarantine = [];
pending = {};
kindNotes = struct('class', {}, 'id', {}, 'detail', {});
rootOf = epochFileRoots(specs, bodies, rigKindsByNav);
archiveCarried = containers.Map('KeyType', 'double', 'ValueType', 'any');
carriedById = containers.Map('KeyType', 'char', 'ValueType', 'any');  % body id -> {archive idx, names}
ownerIdOfBody = containers.Map('KeyType', 'char', 'ValueType', 'logical');  % the channel-group owners minted
for s = 1:numel(specs)
    sp = specs(s);
    groupOwners = {};
    owners = {};
    for i = 1:numel(sp.obsIds)
        if isKey(emittedIds, sp.obsIds{i}); owners{end+1} = sp.obsIds{i}; end %#ok<AGROW>
    end
    if isempty(owners); continue; end
    report.epochs_with_observations = report.epochs_with_observations + 1;
    src = bodies{sp.src};
    made = {};
    archive = [];
    archiveIdx = 0;
    if ~isempty(sp.navId) && isKey(readerIdByNavId, sp.navId)
        ak = archiveKey(sp.sid, readerIdByNavId(sp.navId), sp.epochString);
        if isKey(archiveIdxByKey, ak)
            archiveIdx = archiveIdxByKey(ak);
            archive = bodies{archiveIdx};
        end
    end
    try
        if ~isempty(archive)
            [made, nMembers, memberNames, groupOwners, report] = archiveBodies( ...
                archive, owners, sp, ownerCtx, report);
            for mi = 1:numel(made)
                carriedById(char(did2.document.idOf(made{mi}))) = {archiveIdx, memberNames{mi}};
            end
            if ~isempty(made)
                report.epochs_from_archive = report.epochs_from_archive + 1;
                report.bodies_from_archive = report.bodies_from_archive + numel(made);
                report.archive_members_carried = report.archive_members_carried + nMembers;
            end
        end
        kindCtx = [];
        if ~isempty(sp.navId) && isKey(rigKindsByNav, sp.navId)
            kindCtx = rigKindsByNav(sp.navId);
            kindCtx.root = '';
            rk = [char(sp.sid) '|' char(sp.navId)];
            if isKey(rootOf, rk); kindCtx.root = rootOf(rk); end
        end
        if ~isempty(made)
            % [ingested epochs keep their source files]: the original files
            % too, by location, beside the archive's bodies NDI reads
            [srcMade, srcPaths, report, srcNotes] = sourceFileBodies(src, owners, sp, ...
                kindCtx, report, false);
            kindNotes = [kindNotes, srcNotes]; %#ok<AGROW>
            if ~isempty(srcMade)
                report.ingested_epochs_source_files = report.ingested_epochs_source_files + 1;
                noteSourceBodies(sourceBodies, char(docIds{sp.src}), srcMade, srcPaths);
            end
            made = [made, srcMade]; %#ok<AGROW>
        else
            [made, placed, paths] = locationBodies(src, owners, sp, kindCtx);
            if ~isempty(made)
                noteSourceBodies(sourceBodies, char(docIds{sp.src}), made, paths);
            end
            report.epoch_files_inspected = report.epoch_files_inspected + numel(placed);
            for pi_ = 1:numel(placed)
                switch placed(pi_).status
                    case 'kind'
                        report.epoch_files_format_of_kind = report.epoch_files_format_of_kind + 1;
                    case 'no rig kinds'
                        report.epoch_files_no_rig_kinds = report.epoch_files_no_rig_kinds + 1;
                    case 'no kind'
                        report.epoch_files_no_kind_matched = report.epoch_files_no_kind_matched + 1;
                    case 'several kinds'
                        report.epoch_files_several_kinds = report.epoch_files_several_kinds + 1;
                end
                if ~strcmp(placed(pi_).status, 'kind')
                    kindNotes(end+1) = struct('class', 'epochfiles_ingested', ...
                        'id', char(baseField(src, 'id')), 'detail', placed(pi_).detail); %#ok<AGROW>
                end
            end
            if ~isempty(made)
                report.epochs_by_location = report.epochs_by_location + 1;
                report.bodies_by_location = report.bodies_by_location + numel(made);
                report.bodies_size_and_checksum_omitted = ...
                    report.bodies_size_and_checksum_omitted + numel(made);
            end
        end
    catch err
        made = {};
        groupOwners = {};
        if ~isempty(docIds{sp.src}) && isKey(sourceBodies, char(docIds{sp.src}))
            remove(sourceBodies, char(docIds{sp.src}));   % none of it is emitted
        end
        report.body_build_refused = report.body_build_refused + 1;
        if isempty(report.body_build_first_error)
            report.body_build_first_error = sprintf('%s: %s', err.identifier, err.message);
        end
    end
    if isempty(made)
        report.epochs_no_file_named = report.epochs_no_file_named + 1;
        continue;
    end
    for mi = 1:numel(made)
        report.body_owner_links = report.body_owner_links + ...
            numel(depValuesOf(made{mi}, 'owner_id'));
    end
    pending = [pending, groupOwners, made]; %#ok<AGROW>
    for gi = 1:numel(groupOwners)
        ownerIdOfBody(char(did2.document.idOf(groupOwners{gi}))) = true;
    end
end
if isempty(pending); return; end
res = did2.convert.v1_to_v2(pending, ...
    'Validate',      options.Validate, ...
    'SchemaCache',   options.SchemaCache, ...
    'TargetVersion', options.TargetVersion);
quarantine = res.quarantine;
out = res.migrated(:)';
% a channel group's own owner that did not validate takes its body with it,
% so no body names a missing owner; the group's files then have no new owner
% and the v1 archive stays ([non-specimen channel groups get their own
% owner]); its quarantine is a real defect, kept in QUARANTINE
survived = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for i = 1:numel(out)
    try
        survived(did2.document.idOf(out{i})) = true;
    catch
    end
end
ownerKeys = ownerIdOfBody.keys;
nOwnersLost = 0;
for i = 1:numel(ownerKeys)
    if ~isKey(survived, ownerKeys{i}); nOwnersLost = nOwnersLost + 1; end
end
report.group_owners_quarantined = report.group_owners_quarantined + nOwnersLost;
report.bodies_quarantined = numel(res.quarantine) - nOwnersLost;
keepOut = true(1, numel(out));
for i = 1:numel(out)
    ow = {};
    try
        ow = depValuesOf(out{i}.toStruct(), 'owner_id');
    catch
    end
    for o = 1:numel(ow)
        if isKey(ownerIdOfBody, ow{o}) && ~isKey(survived, ow{o})
            keepOut(i) = false;
        end
    end
end
out = out(keepOut);
for i = 1:numel(out)
    try
        bid = did2.document.idOf(out{i});
    catch
        continue;
    end
    if ~isKey(carriedById, bid); continue; end
    c = carriedById(bid);
    prev = {};
    if isKey(archiveCarried, c{1}); prev = archiveCarried(c{1}); end
    archiveCarried(c{1}) = [prev, c{2}];
end
end

function [out, quarantine, archiveCarried, report, carryNotes, logKindNotes] = stimulusLogOwners(bodies, classOf, kindOf, ...
        sessionIds, docIds, archiveIdxAll, archiveCarried, clockIdsByArchiveIdx, ...
        clockHasSurvivor, producedById, ~, ~, epochIdByKey, ...
        subjectIdByKey, readerIdByNavId, options, report, rigKindsByNav, sourceBodies)
%STIMULUSLOGOWNERS A stimulus system's ingested archive files, owned by the
%   epoch's stimulus presentation; with none, the archive is carried as v1.
%
%   THE SOURCE FILES. Decided by Jess Haley, 2026-12-29 [ingested epochs
%   keep their source files]: the original files the stimulus system's v1
%   epochfiles_ingested of that epoch lists (session, the archive's reader,
%   epoch) are by-location bodies of the same presentation, beside its log
%   (sourceFileBodies), made and kept with the log's bodies, all or none;
%   those that survive are noted in SOURCEBODIES (a handle Map, as
%   mkEpochFileBodies notes them) for the retire guard. A source whose
%   files mkEpochFileBodies already made (a recording owns them) is not made
%   again.
%
%   Decided by Jess Haley, 2026-11-19 [stimulus log owned by its presentation]
%   (did-schema docs/plans/did_v2_standing_wiring_plan.md): "an epoch's
%   stimulus-system archive files (the event file `evmktx_group1_seg.nbf_1`
%   and `channel_list.bin`, read by `vhlabvisspike2`; kept as v1 archives with
%   no owner ...) become a data body of that epoch's stimulus-presentation
%   `timed_sequence_manipulation` (pre-#88 name, quoted: the presentation's
%   `manipulation`), the raw timing it was built from; where an
%   epoch has no presentation, an observation of the stimulus rig's device
%   owns them, as [non-specimen channel groups get their own owner] does,
%   counted; the archive document then goes ([segment length is the time
%   chunk])." NDI-matlab reads the log from both homes first (NDI-matlab
%   #1293, ndi.vintage.ingestedStimulusLogBodies), by its key whatever owns
%   it. With no presentation the archive is carried as v1 (NO PRESENTATION,
%   below).
%
%   WHICH ARCHIVES. A v1 `daqreader_*_epochdata_ingested` that no recording
%   observation's bodies carried (mkEpochFileBodies) and whose every attached
%   file is `channel_list.bin` or an `evmktx_group<g>_seg.nbf_<s>`, with at
%   least one event file: denominator `stimulus_log_archives_seen`.
%
%   THE PRESENTATION. Pass 1 carries a v1 `stimulus_presentation` whole, id
%   kept ([stimulus_presentation retired]); NDI-matlab's second pass makes it
%   the manipulation, same id, so a body owned by that id is the
%   manipulation's. Both shapes are read, because this pass runs in both
%   chains: in DID-matlab's own (v1_to_v2, epochMint, this) the presentation
%   is the v1 document (its `epochid.epochid`, its `stimulus_element_id`); in
%   NDI-matlab's second pass (ndi.migrate.local) this pass runs AFTER
%   resolveStimulusPresentations and resolveEpochAnchorFold, so it is the
%   `manipulation` of value kind `item`, its instrument the stimulator, timed
%   by a relative_time_reference onto the epoch entity (its epoch is that
%   entity's local_identifier). The archive's presentation is the one of its session and
%   epoch (`epochid.epochid`) whose `stimulus_element_id` is a probe of a row
%   of the probe map of that epoch on the archive's system (the
%   epochfiles_ingested of a file navigator whose system's reader is the
%   archive's `daqreader_id`): the join measured on 2026-11-19
%   (DID-matlab#487: B 1,242, Dab 1,242, Soph 175 archives, each matched to
%   exactly one, 0 to none, 0 to several). Several: the decision does not say
%   which wins, so the archive is kept, counted.
%
%   NO PRESENTATION. Decided by Jess Haley, 2026-12-26 [an unmatched
%   stimulus log is carried as v1] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; did-schema #644): "Yes,
%   carry it as v1". It replaces [stimulus log fallback is a manipulation]
%   (2026-11-25, did_v2_standing_wiring_plan.md), which made the log a data
%   body of a `manipulation` of the stimulator's subject (variable
%   NCIT:C41210 "Stimulus", value kind time), and with it the subject rules
%   of [stimulus log fallback names the stimulator's subject] (2026-11-26),
%   which only that manipulation used. An archive whose epoch has no
%   presentation its stimulator matches is now kept whole as v1, counted
%   `stimulus_log_kept_no_presentation`, with a `carried_as_v1` note citing
%   carry-222 (needs_mapping: the dataset's import decides what the log
%   means), recorded after the pass's last v1_to_v2 call and merged into
%   result.summary.migration_notes, as resolveDeferredBaths does, because
%   each v1_to_v2 call resets the note buffer. No corpus has the case (2,659
%   of 2,659 logs matched one presentation, DID-matlab#487).
%
%   THE BODIES. One opaque_body per attached series (archiveBodies, the bytes
%   as attached), notes opening with the key NDI's readers find them by,
%   "The stimulus log of epoch <e>, read by the NDI reader <r>." (NDI-matlab
%   ndi.vintage.ingestedStimulusLogKey: the same text, written here because
%   DID-matlab does not depend on NDI-matlab).
%
%   THE CLOCKS. The archive's clock references (minted from its epochtable
%   with the others, [clock only on the time reference]) are emitted: no
%   recording names them, and NDI-matlab reads, for an epoch with a log and
%   no recording on the reader's systems, the references onto the epoch that
%   no other system's statement names. An archive with a clock not built
%   (`epoch_clocks_refused`, or a reference that did not validate) is kept,
%   counted `stimulus_log_kept_clock`.
%
%   The archive retires below, by the rule every archive retires by.
%   Counters: see the report fields `stimulus_log_*`.
out = {};
quarantine = [];
presBy = containers.Map('KeyType', 'char', 'ValueType', 'any');    % sid|epoch -> {id, element}
sysBy = containers.Map('KeyType', 'char', 'ValueType', 'any');     % sid|reader -> {system ids}
probesBy = containers.Map('KeyType', 'char', 'ValueType', 'any');  % sid|reader|epoch -> {probe ids}
carryNotes = struct('class', {}, 'id', {}, 'detail', {});
logKindNotes = struct('class', {}, 'id', {}, 'detail', {});   % sourceFileBodies' kind notes
efiBy = containers.Map('KeyType', 'char', 'ValueType', 'any');     % sid|reader|epoch -> epochfiles_ingested positions
efiSpecs = struct('src', {}, 'sid', {}, 'navId', {});              % every epochfiles_ingested (epochFileRoots)
% once rigs are stated, each converted rig (its device keeps the v1
% daqsystem's id) stands in for its configuration (did2.convert.statedRigRows)
statedRigs = did2.convert.statedRigRows([], docIds);
for r = 1:numel(statedRigs)
    if isempty(statedRigs(r).reader_id); continue; end
    key = [char(statedRigs(r).session_id) '|' statedRigs(r).reader_id];
    held = {};
    if isKey(sysBy, key); held = sysBy(key); end
    held{end+1} = statedRigs(r).device_id; %#ok<AGROW>
    sysBy(key) = unique(held);
end
% A v1 element still in the batch is one carried as v1: no entity minted,
% so subjectIdByKey does not hold its probe. [element whose probe maps name
% another subject is malformed] (Jess Haley, 2026-11-26) carries a
% stimulator whose rows name another subject (carry-170); its rows still
% name it, so it is the stimulator here (its v1 id, which a v1
% presentation's stimulus_element_id names), and the rules below decide
% what its log becomes: its presentation's bodies when it has one, else
% carried as v1 (carry-222).
carriedProbeByKey = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:numel(bodies)
    b = bodies{k};
    if isempty(b) || isempty(docIds{k}) || ~strcmp(classOf{k}, 'element') ...
            || ~isfield(b, 'element') || ~isstruct(b.element) || ~isfield(b.element, 'name')
        continue;
    end
    ref = [];
    if isfield(b.element, 'reference'); ref = b.element.reference; end
    try
        lid = probeLocalIdentifier(b.element.name, ref);
    catch
        lid = '';
    end
    if isempty(lid); continue; end
    key = epochKey(char(sessionIds{k}), lid);
    if ~isKey(carriedProbeByKey, key); carriedProbeByKey(key) = docIds{k}; end
end
for k = 1:numel(bodies)
    b = bodies{k};
    if isempty(b) || isempty(docIds{k}); continue; end
    sid = char(sessionIds{k});
    switch classOf{k}
        case 'stimulus_presentation'
            es = archiveEpochOf(b);
            if isempty(es); continue; end
            key = [sid '|' es];
            held = {};
            if isKey(presBy, key); held = presBy(key); end
            held{end+1} = struct('id', docIds{k}, ...
                'element', depValueOf(b, 'stimulus_element_id')); %#ok<AGROW>
            presBy(key) = held;
        case 'epochfiles_ingested'
            navId = depValueOf(b, 'filenavigator_id');
            es = epochStringOf(b);
            if isempty(navId) || isempty(es) || ~isKey(readerIdByNavId, navId); continue; end
            key = [sid '|' readerIdByNavId(navId) '|' es];
            efiSpecs(end+1) = struct('src', k, 'sid', sid, 'navId', navId); %#ok<AGROW>
            heldE = [];
            if isKey(efiBy, key); heldE = efiBy(key); end
            efiBy(key) = [heldE, k];
            rows = parseProbemapRows(probemapCharOf(b));
            held = {};
            if isKey(probesBy, key); held = probesBy(key); end
            for r = 1:numel(rows)
                pk = epochKey(sid, probeLocalIdentifier(rows(r).name, rows(r).reference));
                probeId = '';
                if isKey(subjectIdByKey, pk)
                    probeId = subjectIdByKey(pk);
                elseif isKey(carriedProbeByKey, pk)
                    probeId = carriedProbeByKey(pk);   % carried as v1 (above)
                end
                if ~isempty(probeId)
                    held{end+1} = probeId; %#ok<AGROW>
                end
            end
            probesBy(key) = unique(held);
    end
end

% the presentation manipulations of NDI-matlab's second pass (above): each
% item-valued manipulation, by the epochs its time references are onto
referentOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
epochLidOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:numel(bodies)
    b = bodies{k};
    if isempty(b) || isempty(docIds{k}); continue; end
    if strcmp(classOf{k}, 'relative_time_reference')
        r = depValueOf(b, 'referent_id');
        if ~isempty(r); referentOf(docIds{k}) = r; end
    elseif strcmp(classOf{k}, 'time_reference')
        % the time model: the epoch a time is onto is its frame
        r = depValueOf(b, 'frame_id');
        if ~isempty(r); referentOf(docIds{k}) = r; end
    elseif strcmp(classOf{k}, 'epoch') && ~isempty(did2.document.blockOf(b, 'entity'))
        lid = charField(did2.document.blockOf(b, 'entity'), {'local_identifier'});
        if ~isempty(lid); epochLidOf(docIds{k}) = lid; end
    end
end
for k = 1:numel(bodies)
    b = bodies{k};
    if isempty(b) || isempty(docIds{k}) || ~strcmp(classOf{k}, 'manipulation') ...
            || ~strcmp(kindOf{k}, 'item')
        continue;
    end
    el = depValueOf(b, 'instrument_id');
    if isempty(el); continue; end
    sid = char(sessionIds{k});
    for t = depValuesOf(b, 'time_reference_id')
        if ~isKey(referentOf, t{1}) || ~isKey(epochLidOf, referentOf(t{1})); continue; end
        key = [sid '|' epochLidOf(referentOf(t{1}))];
        held = {};
        if isKey(presBy, key); held = presBy(key); end
        held{end+1} = struct('id', docIds{k}, 'element', el); %#ok<AGROW>
        presBy(key) = held;
    end
end

plans = struct('k', {}, 'ids', {}, 'names', {}, 'clocks', {}, 'sources', {});
pending = {};
rootOf = epochFileRoots(efiSpecs, bodies, rigKindsByNav);
for i = 1:numel(archiveIdxAll)
    k = archiveIdxAll(i);
    if isKey(archiveCarried, k); continue; end
    b = bodies{k};
    if ~isStimulusLogArchive(b); continue; end
    report.stimulus_log_archives_seen = report.stimulus_log_archives_seen + 1;
    sid = char(sessionIds{k});
    rdr = depValueOf(b, 'daqreader_id');
    es = archiveEpochOf(b);
    if isempty(es) || ~isKey(epochIdByKey, epochKey(sid, es))
        report.stimulus_log_kept_no_epoch = report.stimulus_log_kept_no_epoch + 1;
        continue;
    end
    sysIds = {};
    if ~isempty(rdr) && isKey(sysBy, [sid '|' rdr]); sysIds = sysBy([sid '|' rdr]); end
    if numel(sysIds) ~= 1
        report.stimulus_log_kept_no_system = report.stimulus_log_kept_no_system + 1;
        continue;
    end
    cids = {};
    if isKey(clockIdsByArchiveIdx, k); cids = clockIdsByArchiveIdx(k); end
    if isempty(cids) || ~all(cellfun(@(c) isKey(producedById, c), cids))
        report.stimulus_log_kept_clock = report.stimulus_log_kept_clock + 1;
        continue;
    end
    probes = {};
    if isKey(probesBy, [sid '|' rdr '|' es]); probes = probesBy([sid '|' rdr '|' es]); end
    cands = {};
    if isKey(presBy, [sid '|' es]); cands = presBy([sid '|' es]); end
    match = {};
    for c = 1:numel(cands)
        if ~isempty(cands{c}.element) && any(strcmp(probes, cands{c}.element))
            match{end+1} = cands{c}.id; %#ok<AGROW>
        end
    end
    match = unique(match);
    if numel(match) > 1
        report.stimulus_log_kept_several_presentations = ...
            report.stimulus_log_kept_several_presentations + 1;
        continue;
    end
    if isempty(match)
        % [an unmatched stimulus log is carried as v1] (Decided by Jess
        % Haley, 2026-12-26, did-schema
        % docs/plans/did_v2_go_forward_class_audit.md; did-schema #644),
        % replacing [stimulus log fallback is a manipulation]: no
        % manipulation of the subject is written; the archive is kept as v1,
        % a needs_mapping carry (carry-222), noted after the pass's last
        % v1_to_v2 call
        report.stimulus_log_kept_no_presentation = ...
            report.stimulus_log_kept_no_presentation + 1;
        carryNotes(end+1) = struct('class', classOf{k}, ...
            'id', char(baseField(b, 'id')), 'detail', sprintf(['[carry-222] ' ...
            'needs_mapping: the stimulus log of epoch %s, read by the NDI reader %s, ' ...
            'matches no stimulus presentation, so it is carried whole as v1; what ' ...
            'the stimulator''s event log records, and which statement owns it, is ' ...
            'the dataset import''s to decide ([an unmatched stimulus log is carried ' ...
            'as v1], Jess Haley, 2026-12-26)'], es, rdr)); %#ok<AGROW>
        continue;
    end
    ds = baseField(b, 'creation_timestamp');
    if isempty(ds); ds = baseField(b, 'datestamp'); end
    if isempty(ds); ds = did2.convert.migrationTime(); end
    sp = struct('sid', sid, 'epochString', es, 'datestamp', ds);
    made = {};
    try
        ownerId = match{1};
        % a log holds no digital, auxiliary or analog-output group, so
        % archiveBodies mints no group owner; its series counters are the
        % recording archives' and are left as they were (a copy is passed)
        [files, ~, memberNames] = archiveBodies(b, {ownerId}, sp, [], report);
        key = stimulusLogKey(es, rdr);
        for m = 1:numel(files)
            files{m} = setBlockField(files{m}, 'data_body', 'notes', [key ' ' ...
                char(did2.document.blockOf(files{m}, 'data_body').notes) ...
                ' Owned by the epoch''s stimulus presentation' ...
                ' ([stimulus log owned by its presentation], Jess Haley, 2026-11-19).']);
        end
        made = [made, files]; %#ok<AGROW>
        % [ingested epochs keep their source files]: the stimulus system's
        % original files of this epoch, owned by the same presentation
        srcOf = struct('id', {}, 'ids', {}, 'paths', {});
        efiKey = [sid '|' rdr '|' es];
        if ~isempty(files) && isKey(efiBy, efiKey)
            for e = efiBy(efiKey)
                srcId = char(docIds{e});
                if isempty(srcId) || isKey(sourceBodies, srcId); continue; end
                navId = depValueOf(bodies{e}, 'filenavigator_id');
                kindCtx = [];
                if isKey(rigKindsByNav, navId)
                    kindCtx = rigKindsByNav(navId);
                    kindCtx.root = '';
                    if isKey(rootOf, [sid '|' navId]); kindCtx.root = rootOf([sid '|' navId]); end
                end
                es2 = baseField(bodies{e}, 'creation_timestamp');
                if isempty(es2); es2 = baseField(bodies{e}, 'datestamp'); end
                if isempty(es2); es2 = did2.convert.migrationTime(); end
                spE = struct('sid', sid, 'epochString', es, 'datestamp', es2);
                [srcMade, srcPaths, report, srcNotes] = sourceFileBodies(bodies{e}, ...
                    {ownerId}, spE, kindCtx, report, true);
                logKindNotes = [logKindNotes, srcNotes]; %#ok<AGROW>
                if isempty(srcMade); continue; end
                report.ingested_epochs_source_files = report.ingested_epochs_source_files + 1;
                srcOf(end+1) = struct('id', srcId, 'ids', {cellfun(@(d) char(did2.document.idOf(d)), ...
                    srcMade, 'UniformOutput', false)}, 'paths', {srcPaths}); %#ok<AGROW>
                made = [made, srcMade]; %#ok<AGROW>
            end
        end
    catch err
        report.stimulus_log_kept_not_built = report.stimulus_log_kept_not_built + 1;
        if isempty(report.body_build_first_error)
            report.body_build_first_error = sprintf('%s: %s', err.identifier, err.message);
        end
        continue;
    end
    if isempty(files)
        report.stimulus_log_kept_not_built = report.stimulus_log_kept_not_built + 1;
        continue;
    end
    ids = cellfun(@(d) char(did2.document.idOf(d)), made, 'UniformOutput', false);
    plans(end+1) = struct('k', k, 'ids', {ids}, 'names', {[memberNames{:}]}, ...
        'clocks', {cids}, 'sources', {srcOf}); %#ok<AGROW>
    pending = [pending, made]; %#ok<AGROW>
end
if isempty(pending); return; end
res = did2.convert.v1_to_v2(pending, ...
    'Validate',      options.Validate, ...
    'SchemaCache',   options.SchemaCache, ...
    'TargetVersion', options.TargetVersion);
quarantine = res.quarantine;
report.stimulus_log_quarantined = numel(res.quarantine);
survived = containers.Map('KeyType', 'char', 'ValueType', 'any');
for j = 1:numel(res.migrated)
    try
        survived(did2.document.idOf(res.migrated{j})) = res.migrated{j};
    catch
    end
end
for p = 1:numel(plans)
    pl = plans(p);
    if ~all(cellfun(@(i) isKey(survived, i), pl.ids))
        % a document of this log did not validate: none of it is emitted, and
        % the archive keeps its files (kept, counted unowned below)
        continue;
    end
    for j = 1:numel(pl.ids)
        out{end+1} = survived(pl.ids{j}); %#ok<AGROW>
    end
    report.stimulus_log_to_presentation = report.stimulus_log_to_presentation + 1;
    % the log's own bodies: pl.ids also holds the epoch's source-file bodies
    % ([ingested epochs keep their source files]), counted by sourceFileBodies
    nSourceBodies = 0;
    for e = 1:numel(pl.sources)
        nSourceBodies = nSourceBodies + numel(pl.sources(e).ids);
    end
    report.stimulus_log_bodies = report.stimulus_log_bodies + numel(pl.ids) - nSourceBodies;
    for c = 1:numel(pl.clocks)
        if ~isKey(clockHasSurvivor, pl.clocks{c})
            clockHasSurvivor(pl.clocks{c}) = true;
            out{end+1} = producedById(pl.clocks{c}); %#ok<AGROW>
            report.stimulus_log_clock_references_emitted = ...
                report.stimulus_log_clock_references_emitted + 1;
            report.epoch_clock_references_emitted = report.epoch_clock_references_emitted + 1;
        end
    end
    archiveCarried(pl.k) = pl.names;
    for e = 1:numel(pl.sources)
        if isKey(sourceBodies, pl.sources(e).id); continue; end
        sourceBodies(pl.sources(e).id) = struct('ids', {pl.sources(e).ids}, ...
            'paths', {pl.sources(e).paths});
    end
end
end


function key = stimulusLogKey(epochId, readerId)
% NDI-matlab ndi.vintage.ingestedStimulusLogKey, the same text: the epoch id
% ends at ", read by" and the reader id at the final "."
key = sprintf('The stimulus log of epoch %s, read by the NDI reader %s.', ...
    char(epochId), char(readerId));
end

function tf = isStimulusLogArchive(b)
% every attached file a stimulus system's log: channel_list.bin or an evmktx
% segment, with at least one evmktx
names = archiveFileNames(b);
isEv = ~cellfun(@isempty, regexp(names, '^evmktx_group\d+_seg\.nbf_\d+$', 'once'));
tf = ~isempty(names) && any(isEv) && all(isEv | strcmp(names, 'channel_list.bin'));
end

function [made, nMembers, memberNames, groupOwners, report] = archiveBodies(archive, owners, sp, ownerCtx, report)
%ARCHIVEBODIES The ingested recording, one opaque_body per attached file series
%   of a daqreader_*_epochdata_ingested document. A series slot `foo_#` holds
%   the members `foo_1`, `foo_2`, ... (mfdaq.m attaches its segments that way);
%   they become body_data_0, body_data_1, ... in order, locations VERBATIM, so
%   the bytes are the very ones v1 attached. A declared slot with no attached
%   member is skipped (mfdaq declares 62 slots and fills those it used).
%   OWNERS: the epoch's recording observations, except a digital, auxiliary
%   or analog output channel group (`di_`, `do_`, `ax_`, `ao_group<g>_...`),
%   which is owned by the statement groupOwner mints for it, returned in
%   GROUPOWNERS ([non-specimen channel groups get their own owner]).
made = {};
nMembers = 0;
memberNames = {};   % per made body: the v1 file_info names it carries
groupOwners = {};   % the statements minted to own a non-specimen group
if ~isfield(archive, 'files') || ~isstruct(archive.files); return; end
list = {};
if isfield(archive.files, 'file_list'); list = cellstrOf(archive.files.file_list); end
infos = {};
if isfield(archive.files, 'file_info') && ~isempty(archive.files.file_info)
    fi = archive.files.file_info;
    if isstruct(fi); infos = num2cell(fi(:)'); elseif iscell(fi); infos = fi(:)'; end
end
names = cell(1, numel(infos));
for i = 1:numel(infos)
    names{i} = '';
    if isstruct(infos{i}) && isfield(infos{i}, 'name'); names{i} = char(infos{i}.name); end
end
% the bodies carry the ARCHIVE's own creation time, the v1 archive's
% datestamp, so its round trip rebuilds it (did2.convert.roundtrip.
% daqreader_mfdaq_epochdata_ingested). Under the time model the archive's
% clock times are shared with every other writer of the epoch's time on that
% clock and device (did2.convert.epochTime) and no longer carry it
% (VH-Lab/DID-matlab#613); the epoch's manifest (SP.datestamp) is another
% v1 document with its own time
arcStamp = baseField(archive, 'creation_timestamp');
if isempty(arcStamp); arcStamp = baseField(archive, 'datestamp'); end
if isempty(arcStamp); arcStamp = sp.datestamp; end
for L = 1:numel(list)
    slot = list{L};
    if endsWith(slot, '_#')
        stem = slot(1:end-1);
        idx = []; seg = [];
        for i = 1:numel(names)
            if startsWith(names{i}, stem)
                tail = names{i}(numel(stem)+1:end);
                if ~isempty(tail) && all(isstrprop(tail, 'digit'))
                    idx(end+1) = i; seg(end+1) = str2double(tail); %#ok<AGROW>
                end
            end
        end
        [~, order] = sort(seg);
        idx = idx(order);
    else
        idx = find(strcmp(names, slot));
        idx = idx(1:min(1, numel(idx)));
    end
    if isempty(idx); continue; end
    flds = struct(did2.schema.renamedField('data_body', 'filename'), slot);   % file_name on a flat schema ([field renames for consistency])
    comp = compressionOf(names{idx(1)});
    if isempty(comp); comp = compressionOf(slot); end
    report.archive_series_seen = report.archive_series_seen + 1;
    bodyOwners = owners;
    [prefix, group] = channelGroupOfSlot(slot);
    if any(strcmp(prefix, {'di', 'do', 'ax', 'ao'}))
        report.channel_groups_non_specimen = report.channel_groups_non_specimen + 1;
        [ownerStmt, report] = groupOwner(prefix, group, slot, archive, sp, ownerCtx, report);
        if ~isempty(ownerStmt)
            groupOwners{end+1} = ownerStmt; %#ok<AGROW>
            bodyOwners = {char(did2.document.idOf(ownerStmt))};
        end
    elseif strcmp(prefix, 'ai')
        report.archive_series_specimen = report.archive_series_specimen + 1;
    else
        report.archive_series_other = report.archive_series_other + 1;
    end
    % an ingested segment series (`<prefix>_group<g>_seg.nbf_#`, NDI-compress
    % .nbf.tgz files) is NDI binary format (Decided by Jess Haley, 2026-12-28
    % [ingested segments are NDI binary format]); any other slot
    % (`channel_list.bin`, written by ndi.file.type.mfdaq_epoch_channel) stays
    % Binary format
    fmt = binaryFormat();
    if isSegmentSlot(slot); fmt = ndiBinaryFormat(); end
    body = did2.build.opaqueBody(bodyOwners, fmt, ...
        'Chunks', numel(idx), ...
        'Fields', flds, 'Compression', comp, ...
        'Notes', sprintf(['The ingested recording of epoch %s: v1 attached ' ...
            'file series %s, carried as attached (%d member(s)).'], ...
            sp.epochString, slot, numel(idx)), ...
        'Id', did2.convert.mintId(['ingested recording body ' slot], baseField(archive, 'id')), ...
        'SessionId', sp.sid, 'CreationTimestamp', arcStamp, 'Validate', false);
    fi = struct('name', {}, 'locations', {});
    for m = 1:numel(idx)
        loc = struct();
        if isfield(infos{idx(m)}, 'locations'); loc = infos{idx(m)}.locations; end
        fi(end+1) = struct('name', sprintf('body_data_%d', m-1), 'locations', {loc}); %#ok<AGROW>
    end
    body.files.file_info = fi;
    made{end+1} = body; %#ok<AGROW>
    memberNames{end+1} = names(idx); %#ok<AGROW>
    nMembers = nMembers + numel(idx);
end
end

function [prefix, group] = channelGroupOfSlot(slot)
% the channel prefix and group number of an mfdaq series slot
% (`di_group1_seg.nbf_#` -> 'di', 1); '' and NaN for any other slot
% (`channel_list.bin`)
prefix = '';
group = NaN;
tok = regexp(char(slot), '^([a-z]+)_group(\d+)_', 'tokens', 'once');
if isempty(tok); return; end
prefix = tok{1};
group = str2double(tok{2});
end

function [stmt, report] = groupOwner(prefix, group, slot, archive, sp, ctx, report)
%GROUPOWNER The statement that owns a channel group that is not the specimen's
%   signal. did-schema docs/plans/did_v2_go_forward_class_audit.md
%   [non-specimen channel groups get their own owner] (Jess Haley, 2026-11-17):
%   "a digital group (`di`, `do`) is owned by an `observation` of value kind
%   `logical`, an auxiliary group (`ax`) by an `observation` of value kind
%   voltage; each with entity the device wired to those channels ([event
%   channel observes its wired device]), the acquisition system where none is
%   wired (counted), and instrument the acquisition system; an analog output
%   group (`ao`) is a manipulation of the subject with the wired stimulating
%   device as instrument where the probe map ties the output to a device and a
%   subject, otherwise an observation of the acquisition system's output;
%   analog input groups (`ai`) stay owned by the recording observation."
%
%   THE DETAILS the decision is silent on are [channel group owners details]
%   (Jess Haley, 2026-11-19): (a) no `instrument_id` on the observations,
%   (b) the variable is the group's channel-type term, (c) several wired
%   devices fall back to the rig's device, counted.
%
%   THE ACQUISITION SYSTEM AS AN ENTITY is the rig's device ([acquisition
%   system is a device entity], Jess Haley, 2026-11-19, did-schema
%   docs/plans/did_v2_standing_wiring_plan.md): the `device_id` of the
%   stated rig that reads the epoch's files (the rig whose navigator_id is
%   the epochfiles_ingested's filenavigator_id, did2.convert.statedRigRows).
%   It is the entity where no device is wired.
%
%   THE INSTRUMENT, the acquisition system, is named by
%   `acquisition_system_id`, as NDI-matlab's unpacked event channel
%   observations name it (ndi.migrate.internal.ingestedArchiveBodies,
%   [event channel observes its wired device]); no `instrument_id` is
%   written. An `instrument_id` naming the rig's device would make the rig a
%   probe: NDI-matlab's ndi.vintage.linkedElements (probeLinks) and
%   +roundtrip/private/deviceLinks read a device any statement names as its
%   instrument as a probe ([element recognised by its links], [any
%   instrument is a link], Jess Haley, 2026-11-30), and
%   ndi.vintage.ingestedEpochs reads a statement with an instrument and a rig
%   as a probe-map row; a statement with no instrument is "not a probe-map
%   row". The analog output manipulation's instrument is the wired
%   stimulating device, which is a probe already (it is wired).
%   `acquisition_system_id` is also how NDI-matlab's readers find the body
%   (ndi.vintage.ingestedArchive, THE OWNERS). The statement is timed by the
%   epoch's 'during' anchor and clock references, as the recording
%   observations are, so the round trip reads the same epoch, clocks and
%   reader from every owner.
%
%   THE WIRED DEVICE is the child of the surviving `connected to` wiring
%   relations of this epoch (timed by its anchor, parent the rig's device,
%   the only parent a wiring has since [unnamed rig is malformed]) with a
%   condition of the group's channel type listing a channel of this group. A channel's group is NDI's rule, 1 + floor(number /
%   channels per group), 400 per group for analog and auxiliary channels and
%   512 for digital ones (ndi.file.type.mfdaq_epoch_channel/create_properties,
%   the defaults ndi.daq.reader.mfdaq ingests with). A `di` group may hold
%   digital output channels (v1 mfdaq writes digital_out as `di`;
%   ndi.migrate.internal.ingestedArchiveBodies reads it the same way), so its
%   wiring is read for both digital channel types. One device: it is the
%   entity. None: the acquisition system (counted, unwired). Several: the
%   group is not one device's signal; the acquisition system, counted apart
%   (several_devices).
%
%   THE VARIABLE is the group's channel-type term ([channel types]: "digital
%   input channel", "digital output channel", "auxiliary input channel",
%   "analog output channel"), so the statement says which channels it holds,
%   and the round trip tells it from a probe-map row's statement
%   (+roundtrip/private/manifestProbemap); [channel group owners details]
%   (b).
%
%   An acquisition system with no device (a rig with no name, a batch
%   migrated before the rig's device) gives no entity to fall back to: no
%   statement is minted and the recording observations keep the body
%   (counted, kept_recording_no_device). STMT is [] then.
stmt = [];
sysId = '';
if ~isempty(sp.navId) && isKey(ctx.systemIdByNavId, sp.navId)
    sysId = ctx.systemIdByNavId(sp.navId);
end
rigDevice = '';
if ~isempty(sysId) && isKey(ctx.deviceOfSystem, sysId)
    rigDevice = ctx.deviceOfSystem(sysId);
end
if isempty(rigDevice) || isempty(sp.anchorId)
    report.group_owner_kept_recording_no_device = ...
        report.group_owner_kept_recording_no_device + 1;
    return;
end
switch prefix
    case 'di', types = {'di', 'do'}; perGroup = 512;
    case 'do', types = {'do'};       perGroup = 512;
    case 'ax', types = {'ax'};       perGroup = 400;
    case 'ao', types = {'ao'};       perGroup = 400;
end
[devices, wirings] = wiredDevices(ctx.wirings, {rigDevice}, sp.anchorId, ...
    types, group, perGroup, ctx.wiringAnchors);
entity = rigDevice;
switch numel(devices)
    case 1
        entity = devices{1};
        report.group_owner_entity_wired_device = report.group_owner_entity_wired_device + 1;
    case 0
        report.group_owner_entity_acquisition_system_unwired = ...
            report.group_owner_entity_acquisition_system_unwired + 1;
    otherwise
        report.group_owner_entity_acquisition_system_several_devices = ...
            report.group_owner_entity_acquisition_system_several_devices + 1;
end
variable = did2.convert.channelType(prefix);
className = 'observation';
valueKind = 'voltage';
instrument = '';   % THE INSTRUMENT: the system, by acquisition_system_id
switch prefix
    case {'di', 'do'}
        valueKind = 'logical';
        report.group_owners_digital = report.group_owners_digital + 1;
        what = 'digital';
    case 'ax'
        report.group_owners_auxiliary = report.group_owners_auxiliary + 1;
        what = 'auxiliary';
    case 'ao'
        % a manipulation of the subject, by the wired stimulating device,
        % where the probe map ties the output to one device and a subject: the
        % subject of the probe-map row whose wiring holds these channels
        subject = '';
        if isscalar(devices)
            subs = {};
            for w = 1:numel(wirings)
                wid = char(did2.document.idOf(wirings{w}));
                if isKey(ctx.wiringSubject, wid) && ~isempty(ctx.wiringSubject(wid))
                    subs{end+1} = ctx.wiringSubject(wid); %#ok<AGROW>
                end
            end
            subs = unique(subs);
            if isscalar(subs); subject = subs{1}; end
        end
        if ~isempty(subject)
            className = 'manipulation';
            instrument = entity;
            entity = subject;
            report.group_owners_analog_output_manipulations = ...
                report.group_owners_analog_output_manipulations + 1;
            what = 'analog output, a manipulation of the subject by the wired device';
        else
            report.group_owners_analog_output_observations = ...
                report.group_owners_analog_output_observations + 1;
            what = 'analog output, the acquisition system''s output';
        end
end
stmt = did2.build.statement(className, char(entity), variable, [], ...
    'ValueKind', valueKind, 'DataBody', true, ...
    'TimeReferenceIds', oneTime([{char(sp.anchorId)}, sp.clockIds]), ...
    'InstrumentId', char(instrument), 'AcquisitionSystemId', char(sysId), ...
    'Notes', sprintf(['The owner of the ingested channel group %s of epoch %s ' ...
        '(%s): [non-specimen channel groups get their own owner].'], ...
        slot, sp.epochString, what), ...
    'Id', did2.convert.mintId(['channel group owner ' slot], baseField(archive, 'id')), ...
    'SessionId', char(sp.sid), 'CreationTimestamp', char(sp.datestamp), ...
    'Validate', false);
end

function [devices, hits] = wiredDevices(wirings, parents, anchorId, types, group, perGroup, wiringAnchors)
% the children of WIRINGS (`connected to` relations) timed by ANCHORID whose
% parent is one of PARENTS and that hold a condition of one of the channel
% TYPES (v1 prefixes) listing a channel of GROUP (NDI's 1 + floor(n /
% PERGROUP)); HITS the relations themselves. A wiring held for several
% epochs is timed by its epoch group's time (groupWirings, [a wiring names
% its epoch group through its time]); it is timed by ANCHORID when ANCHORID
% is the anchor of one of its epochs (WIRINGANCHORS: wiring id -> those
% anchors).
nodes = cell(1, numel(types));
for t = 1:numel(types)
    tt = did2.convert.channelType(types{t});
    nodes{t} = char(tt.node);
end
devices = {};
hits = {};
for w = 1:numel(wirings)
    b = wirings{w};
    wid = char(did2.document.idOf(b));
    timed = any(strcmp(depValuesOf(b, 'time_reference_id'), anchorId)) ...
        || (isKey(wiringAnchors, wid) && any(strcmp(wiringAnchors(wid), anchorId)));
    if ~timed || ~any(ismember(depValuesOf(b, 'parent_id'), parents))
        continue;
    end
    conds = {};
    dr = did2.document.blockOf(b, 'directed_relation');   % either layout
    if ~isempty(dr) && isfield(dr, 'conditions')
        conds = dr.conditions;
    elseif isfield(b, 'conditions')
        conds = b.conditions;
    end
    if isstruct(conds); conds = num2cell(conds); end
    held = false;
    for c = 1:numel(conds)
        cc = conds{c};
        if ~isstruct(cc) || ~isfield(cc, 'variable') || ~isstruct(cc.variable) ...
                || ~isfield(cc.variable, 'node') || ~any(strcmp(char(cc.variable.node), nodes))
            continue;
        end
        nums = [];
        % the channel numbers are `numeric`; an old-shape `matrix` is refused
        % (did-schema did_v2_numeric_shape_plan.md section 9 step 4, [no
        % migrated database is kept], Jess Haley, 2026-11-19)
        old = did2.read.oldNumericForm(cc);
        if ~isempty(old)
            did2.read.refuseOldNumericShape('A wiring relation''s channel group', old);
        end
        if isfield(cc, 'numeric') && isnumeric(cc.numeric); nums = double(cc.numeric(:)); end
        if any(1 + floor(nums / perGroup) == group)
            held = true;
        end
    end
    if held
        hits{end+1} = b; %#ok<AGROW>
        ch = depValueOf(b, 'child_id');
        if ~isempty(ch) && ~any(strcmp(devices, ch)); devices{end+1} = ch; end %#ok<AGROW>
    end
end
end

function [made, placed, paths, roles] = locationBodies(src, owners, sp, kindCtx, ingested)
%LOCATIONBODIES One opaque_body per file the epochfiles_ingested cache names,
%   recorded BY LOCATION (ingest 0, never copied), exactly as
%   ndi.setup.V2.recordingDocuments / ndi.document/add_file record a file they
%   do not take in. `epochid://` entries name the epoch, not a file. No size, no
%   checksum: this pass reads documents, not a disk. Each body's format is
%   the format of the rig file kind it is placed under (epochFileFormat,
%   KINDCTX the epoch's rig kinds or []); PLACED says, per file, how
%   ({status, detail}); PATHS the v1 path of each body made, in order; ROLES
%   the role ({node, name}, or [] when the file is placed under no single
%   kind) of the kind each is placed under ([a file's role is what it
%   holds], Jess Haley, 2026-12-28). INGESTED (default false) is true for an
%   ingested epoch's original files ([ingested epochs keep their source
%   files], Jess Haley, 2026-12-29): the notes then say the file is the
%   source the epoch was ingested from, read from the database's archive.
if nargin < 5; ingested = false; end
made = {};
placed = struct('status', {}, 'detail', {});
paths = {};
roles = {};
files = ingestedFilesOf(src);
for f = 1:numel(files)
    path = char(files{f});
    if isempty(strtrim(path)) || contains(path, '://'); continue; end
    [~, stem, ext] = fileparts(path);
    flds = struct(did2.schema.renamedField('data_body', 'filename'), [stem ext]);   % file_name on a flat schema
    comp = compressionOf([stem ext]);
    [fmt, status, detail, role] = epochFileFormat(path, ext, kindCtx);
    placed(end+1) = struct('status', status, 'detail', detail); %#ok<AGROW>
    body = did2.build.opaqueBody(owners, fmt, ...
        'Fields', flds, 'Compression', comp, ...
        'Notes', locationNotes(sp.epochString, role, ingested), ...
        'Id', did2.convert.mintId('recording file body', baseField(src, 'id')), ...
        'SessionId', sp.sid, 'CreationTimestamp', sp.datestamp, 'Validate', false);
    body.files.file_info = struct('name', 'body_data_0', 'locations', struct( ...
        'delete_original', 0, 'uid', did2.convert.mintId('file_uid', baseField(src, 'id')), 'location', path, ...
        'parameters', '', 'location_type', 'file', 'ingest', 0));
    made{end+1} = body; %#ok<AGROW>
    paths{end+1} = path; %#ok<AGROW>
    roles{end+1} = role; %#ok<AGROW>
end
end

function t = locationNotes(epochString, role, ingested)
%LOCATIONNOTES The notes of a body recorded by location: what the file holds
%   (the role of the rig file kind it is placed under; a file placed under
%   no single kind is "a file"), and how the epoch keeps it.
R = did2.convert.rigFileRoles();
if isRoleOf(role, R.recorded)
    what = 'A raw recording file';
elseif isRoleOf(role, R.probeMap)
    what = 'The probe-map file';
elseif isstruct(role) && isfield(role, 'name') && ~isempty(role.name)
    what = sprintf('A file holding %s', char(role.name));
else
    what = 'A file';
end
if ingested
    t = sprintf(['%s of epoch %s, recorded by location where the source keeps ' ...
        'it (named by the v1 epochfiles_ingested cache; never copied). The ' ...
        'epoch was ingested: NDI reads its data from the archive''s bodies ' ...
        '([ingested epochs keep their source files], Jess Haley, 2026-12-29).'], ...
        what, epochString);
else
    t = sprintf(['%s of epoch %s, recorded by location where the source keeps ' ...
        'it (named by the v1 epochfiles_ingested cache; not ingested, never ' ...
        'copied).'], what, epochString);
end
end

function tf = isRoleOf(role, want)
% ROLE ({node, name} or []) is the role WANT
tf = isstruct(role) && isscalar(role) && isfield(role, 'node') ...
    && strcmp(char(role.node), char(want.node));
end

function [made, paths, report, kindNotes] = sourceFileBodies(src, owners, sp, kindCtx, report, byPresentation)
%SOURCEFILEBODIES The original files of an INGESTED epoch, by location
%   (locationBodies, INGESTED true), with the counters: files inspected
%   first (source_files_inspected), then bodies made and their roles, and a
%   KINDNOTES entry per file placed under no single kind, as for an epoch
%   recorded by location ([a file takes its rig file kind's format]).
%   BYPRESENTATION: the owner is the epoch's stimulus presentation.
[made, placed, paths, roles] = locationBodies(src, owners, sp, kindCtx, true);
kindNotes = struct('class', {}, 'id', {}, 'detail', {});
R = did2.convert.rigFileRoles();
report.source_files_inspected = report.source_files_inspected + numel(placed);
report.epoch_files_inspected = report.epoch_files_inspected + numel(placed);
for i = 1:numel(placed)
    switch placed(i).status
        case 'kind'
            report.epoch_files_format_of_kind = report.epoch_files_format_of_kind + 1;
        case 'no rig kinds'
            report.epoch_files_no_rig_kinds = report.epoch_files_no_rig_kinds + 1;
        case 'no kind'
            report.epoch_files_no_kind_matched = report.epoch_files_no_kind_matched + 1;
        case 'several kinds'
            report.epoch_files_several_kinds = report.epoch_files_several_kinds + 1;
    end
    if ~strcmp(placed(i).status, 'kind')
        kindNotes(end+1) = struct('class', 'epochfiles_ingested', ...
            'id', char(baseField(src, 'id')), 'detail', placed(i).detail); %#ok<AGROW>
    end
    if isRoleOf(roles{i}, R.recorded)
        report.source_file_bodies_role_recorded = report.source_file_bodies_role_recorded + 1;
    elseif isRoleOf(roles{i}, R.probeMap)
        report.source_file_bodies_role_probe_map = report.source_file_bodies_role_probe_map + 1;
    elseif isstruct(roles{i}) && ~isempty(roles{i})
        report.source_file_bodies_role_other = report.source_file_bodies_role_other + 1;
    else
        report.source_file_bodies_role_not_placed = report.source_file_bodies_role_not_placed + 1;
    end
end
report.ingested_source_file_bodies = report.ingested_source_file_bodies + numel(made);
report.bodies_size_and_checksum_omitted = report.bodies_size_and_checksum_omitted + numel(made);
if byPresentation
    report.source_file_bodies_by_presentation = ...
        report.source_file_bodies_by_presentation + numel(made);
end
end

function noteSourceBodies(sourceBodies, srcId, made, paths)
% SOURCEBODIES (a handle Map) srcId -> {ids, paths} of the by-location bodies
% made of a source's files, appended
if isempty(srcId) || isempty(made); return; end
ids = cellfun(@(d) char(did2.document.idOf(d)), made, 'UniformOutput', false);
prev = struct('ids', {{}}, 'paths', {{}});
if isKey(sourceBodies, srcId); prev = sourceBodies(srcId); end
sourceBodies(srcId) = struct('ids', {[prev.ids, ids]}, 'paths', {[prev.paths, paths]});
end

function t = SPIKE_TRAIN_VARIABLE()
%SPIKE_TRAIN_VARIABLE The variable of a spike-train observation: GO:0001508
%   "action potential" (Jess Haley, 2026-10-21). The ONE place it is chosen.
t = struct('node', 'GO:0001508', 'name', 'action potential');
end

function t = elementTypeOfAssertion(b)
% The value of +migrators_j/element.m's `element type` term assertion (the v1
% element.type, e.g. 'spikes'), lower-cased; '' for any other document.
t = '';
st = did2.document.blockOf(b, 'statement');   % either layout
if isempty(st) || ~isfield(st, 'variable'); return; end
v = st.variable;
if ~(isstruct(v) && isfield(v, 'name') && strcmp(char(v.name), 'element type')); return; end
% a (flat) document's value cell is the one field named for its kind
x = kindCellOf(b, '');
if isstruct(x) && isscalar(x) && isfield(x, 'name') && ~isempty(x.name)
    t = lower(strtrim(char(x.name)));
end
end

function node = equipmentKindOfAssertion(b)
% The node of +migrators_j/element.m's Equipment Type (NCIT:C178920) term
% assertion (a device's kind); '' for any other document.
node = '';
st = did2.document.blockOf(b, 'statement');   % either layout
if isempty(st) || ~isfield(st, 'variable'); return; end
v = st.variable;
if ~(isstruct(v) && isscalar(v) && isfield(v, 'node') && strcmp(char(v.node), 'NCIT:C178920')); return; end
c = kindCellOf(b, 'term');
if isstruct(c) && isscalar(c) && isfield(c, 'node')
    node = char(c.node);
end
end

function kind = derivedSeriesKind(elementType)
%DERIVEDSERIESKIND What a derived element's per-epoch series (its v1
%   element_epoch .vhsb) becomes, by the element's v1 `type` -- THE ONE TABLE
%   (F1 AMENDMENT 1: key on type, never assume spikes). [] when no row is
%   decided: that element_epoch is kept as acquisition_epoch and counted by
%   type (acquisition_epoch_kept_types). Each row names its direction class
%   and one entry per statement, the first keeping the epoch's id; the
%   statements are about the element, with its `derived_from` parent as the
%   instrument.
%     spikes    observation + time, GO:0001508 "action potential" (Jess Haley,
%               2026-10-21 [spike train variable]; [spike train leaf])
%   The JH `position` / `distance` rows left the generic stage (Decided by Jess
%   Haley, 2026-10-26 [dataset audit batch 1 and 2] (1)): such an epoch stays
%   a plain acquisition_epoch, and the Haley v2 import makes the tracks.
kind = [];
blank = struct('variable', [], 'valueKind', '', 'method', [], 'methodParameters', [], ...
    'conditions', [], 'counter', '');
switch lower(strtrim(char(elementType)))
    case 'spikes'
        st = blank;
        st.variable = SPIKE_TRAIN_VARIABLE(); st.valueKind = 'time';
        st.counter = 'spike_trains_emitted';
        kind = struct('className', 'observation', 'statements', st);
end
end

function [clk, t0, t1] = epochLocalClock(b)
% The dev_local_time clock record of an acquisition_epoch (`clocks`: {name, t0,
% t1}); '' when there is none or it is malformed. Other clocks (JH's
% exp_global_time) are not offsets from the epoch; the epoch carries them as
% its own extents (did2.convert.epochMint, #60 option A).
% Either shape: a v1 element_epoch's epoch_clock / t0_t1, or an
% acquisition_epoch's `clocks` (did2.convert.elementEpochClockRecords).
clk = ''; t0 = []; t1 = [];
c = did2.convert.elementEpochClockRecords(b);
if isempty(c); return; end
if isstruct(c); c = num2cell(c); end
if ~iscell(c); return; end
hit = {};
for i = 1:numel(c)
    e = c{i};
    if isstruct(e) && isscalar(e) && isfield(e, 'name') && strcmp(char(e.name), 'dev_local_time') ...
            && isfield(e, 't0') && isfield(e, 't1')
        hit{end+1} = e; %#ok<AGROW>
    end
end
if numel(hit) ~= 1; return; end
a = double(hit{1}.t0); z = double(hit{1}.t1);
if ~isscalar(a) || ~isscalar(z) || ~isfinite(a) || ~isfinite(z) || z < a; return; end
clk = 'dev_local_time'; t0 = a; t1 = z;
end

function s = tallyName(s, name)
% "name=count; ..." -- a by-name tally kept as text in a scalar report field
parts = regexp(s, '([^=;\s]+)=(\d+)', 'tokens');
names = cellfun(@(p) p{1}, parts, 'UniformOutput', false);
counts = cellfun(@(p) str2double(p{2}), parts);
hit = find(strcmp(names, name), 1);
if isempty(hit)
    names{end+1} = name; counts(end+1) = 1;
else
    counts(hit) = counts(hit) + 1;
end
items = cell(1, numel(names));
for i = 1:numel(names); items{i} = sprintf('%s=%d', names{i}, counts(i)); end
s = strjoin(items, '; ');
end

function s = firstNonEmptyChar(a, b)
s = char(a);
if isempty(s); s = char(b); end
end

function k = recKey(instrumentId, epochDocId, className, valueKind)
k = [char(instrumentId), char(0), char(epochDocId), char(0), char(className), ...
    char(0), char(valueKind)];
end

function fi = vhsbFileInfo(b)
% the `epoch_binary_data.vhsb` file_info entry of an acquisition_epoch, [] if none
fi = [];
infos = fileInfos(b);
for i = 1:numel(infos)
    if isstruct(infos{i}) && isfield(infos{i}, 'name') ...
            && strcmp(char(infos{i}.name), 'epoch_binary_data.vhsb')
        fi = infos{i};
        return;
    end
end
end

function infos = fileInfos(b)
infos = {};
if ~isstruct(b) || ~isfield(b, 'files') || ~isstruct(b.files) ...
        || ~isfield(b.files, 'file_info') || isempty(b.files.file_info)
    return;
end
fi = b.files.file_info;
if isstruct(fi); infos = num2cell(fi(:)'); elseif iscell(fi); infos = fi(:)'; end
end

function names = archiveFileNames(b)
% every file a v1 ingested archive holds: its attached file_info names
names = {};
infos = fileInfos(b);
for i = 1:numel(infos)
    if isstruct(infos{i}) && isfield(infos{i}, 'name') && ~isempty(infos{i}.name)
        names{end+1} = char(infos{i}.name); %#ok<AGROW>
    end
end
names = unique(names);
end

function n = countArchiveFiles(bodies, idx)
n = 0;
for i = 1:numel(idx)
    n = n + numel(archiveFileNames(bodies{idx(i)}));
end
end

function s = firstLocation(loc)
% the first stored location string of a file_info `locations` value, '' if none
s = '';
if iscell(loc) && ~isempty(loc); loc = loc{1}; end
if isstruct(loc) && ~isempty(loc) && isfield(loc, 'location')
    s = char(loc(1).location);
end
end

function [out, quarantine] = mkSpikeBodies(seriesGroups, emittedIds, bodies, sessionIds, options)
% one opaque_body per dissolved element_epoch: its epoch_binary_data.vhsb,
% locations VERBATIM (the bytes v1 attached), owned by EVERY statement the
% epoch became (owner_id repeats, T15) -- built only when all of them
% survived validation
out = {};
quarantine = [];
pending = {};
ks = seriesGroups.keys;
for i = 1:numel(ks)
    k = ks{i};
    g = seriesGroups(k);
    if isempty(g) || ~all(cellfun(@(x) isKey(emittedIds, x), g)); continue; end
    b = bodies{k};
    fi = vhsbFileInfo(b);
    datestamp = baseField(b, 'creation_timestamp');
    if isempty(datestamp); datestamp = baseField(b, 'datestamp'); end
    if isempty(datestamp); datestamp = did2.convert.migrationTime(); end
    body = did2.build.opaqueBody(g, binaryFormat(), ...
        'Fields', struct(did2.schema.renamedField('data_body', 'filename'), 'epoch_binary_data.vhsb'), ...   % file_name on a flat schema
        'Notes', sprintf(['The (timepoints, datapoints) series of epoch %s: ' ...
            'the v1 element_epoch file epoch_binary_data.vhsb, carried as attached.'], ...
            archiveEpochOf(b)), ...
        'SessionId', char(sessionIds{k}), 'CreationTimestamp', datestamp, ...
        'Id', did2.convert.mintId('element_epoch opaque_body', baseField(b, 'id')), ...
        'Validate', false);
    loc = struct();
    if isfield(fi, 'locations'); loc = fi.locations; end
    body.files.file_info = struct('name', 'body_data_0', 'locations', {loc});
pending{end+1} = body; %#ok<AGROW>
end
if isempty(pending); return; end
res = did2.convert.v1_to_v2(pending, ...
    'Validate',      options.Validate, ...
    'SchemaCache',   options.SchemaCache, ...
    'TargetVersion', options.TargetVersion);
quarantine = res.quarantine;
out = res.migrated(:)';
end

function owners = pyraviewOwnerIndex(bodies, classOf, kindOf, docIds, sampledIdx)
%PYRAVIEWOWNERINDEX The pyraview observations in the batch, keyed by id: an
%   observation with `data_body` true whose sampled_bodies epochMint folded from
%   a v1 pyraview -- recognised as a recording-kind observation that names NO
%   instrument (the element itself is its entity, +migrators_j/pyraview.m) and
%   owns sampled_bodies. Each entry: entityId, epochDocId (its anchor's
%   referent when that is an epoch), className (the direction), valueKind,
%   levelIdx (its bodies). A recording-kind observation is an `observation`
%   whose value kind is voltage or current; did2.convert.statementKind also
%   reads a pre-port document's joined class name that way.
owners = containers.Map('KeyType', 'char', 'ValueType', 'any');
idxById = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(docIds)
    if ~isempty(docIds{k}); idxById(docIds{k}) = k; end
end
for i = 1:numel(sampledIdx)
    sb = bodies{sampledIdx(i)};
    oid = depValueOf(sb, 'owner_id');
    if isempty(oid) || ~isKey(idxById, oid); continue; end
    ok = idxById(oid);
    ob = bodies{ok};
    cn = classOf{ok};
    vk = kindOf{ok};
    if ~strcmp(cn, 'observation') || ~any(strcmp(vk, {'voltage', 'current'})); continue; end
    if ~isempty(depValueOf(ob, 'instrument_id')); continue; end
    if isKey(owners, oid)
        e = owners(oid);
        e.levelIdx(end+1) = sampledIdx(i);
        owners(oid) = e;
        continue;
    end
    epochDocId = '';
    aid = depValueOf(ob, 'time_reference_id');
    if ~isempty(aid) && isKey(idxById, aid)
        ab = bodies{idxById(aid)};
        rid = depValueOf(ab, 'referent_id');
        if isempty(rid)
            % the time model (did-schema #306; [times are linked from the
            % time, not the epoch], Jess Haley, 2026-12-02): pyraview's time is
            % the epoch's time (did2.convert.epochTime), framed by the epoch
            rid = depValueOf(ab, 'frame_id');
        end
        if ~isempty(rid) && isKey(idxById, rid) && strcmp(classOf{idxById(rid)}, 'epoch')
            epochDocId = rid;
        end
    end
    anchorIdx = 0;
    if ~isempty(aid) && isKey(idxById, aid); anchorIdx = idxById(aid); end
    owners(oid) = struct('entityId', depValueOf(ob, 'entity_id'), ...
        'epochDocId', epochDocId, 'className', cn, 'valueKind', vk, ...
        'levelIdx', sampledIdx(i), 'obsIdx', ok, 'anchorIdx', anchorIdx);
end
end

function [dt, sdt] = valueDataType(b)
% the statement's value.data_type / source_data_type, '' when absent
dt = ''; sdt = '';
vb = did2.document.blockOf(b, 'value');   % either layout
if isstruct(vb) && ~isempty(vb)
    if isfield(vb, 'data_type'); dt = char(vb.data_type); end
    if isfield(vb, 'source_data_type'); sdt = char(vb.source_data_type); end
end
end

function [state, startSec] = anchorAgainstEpoch(bodies, idxById, pv)
%ANCHORAGAINSTEPOCH 'equal' when the pyraview's anchor states the same clock,
%   start and duration as one of its epoch's own extent references (epochMint:
%   the epoch's `time_reference_id` edges); 'differs' when the epoch states an
%   extent on that clock and it is not the same; 'not_comparable' when the epoch
%   states none on that clock (a third state, never read as equal). STARTSEC is
%   the anchor's start in seconds ([] when it has none).
state = 'not_comparable';
startSec = [];
if pv.anchorIdx == 0; return; end
[clk, startSec, dur] = refValue(bodies{pv.anchorIdx});
if isempty(startSec)
    % no metric offset: "during the epoch" is the epoch itself
    state = 'equal';
    return;
end
if ~isKey(idxById, pv.epochDocId); return; end
eb = bodies{idxById(pv.epochDocId)};
refIds = depValuesOf(eb, 'time_reference_id');
if isempty(refIds)
    % the time model ([times are linked from the time, not the epoch], Jess
    % Haley, 2026-12-02): the epoch names no time; its extents are the
    % time_reference documents framed by it (did2.convert.epochTime), other
    % than the anchor itself
    anchorId = did2.document.idOf(bodies{pv.anchorIdx});   % '' when it has none
    ab = bodies{pv.anchorIdx};
    if strcmp(classNameOf(ab), 'time_reference') && ~isempty(depValueOf(ab, 'clock_owner_id')) ...
            && strcmp(depValueOf(ab, 'frame_id'), pv.epochDocId)
        % [every epoch clock time names its system's device] (T7, Jess
        % Haley, 2026-12-03): the anchor IS a device's time on the epoch
        % (epochMint>ownPyraviewTimes names it only when it states that
        % time's reading), so it is the epoch's own extent
        state = 'equal';
        return;
    end
    ids = idxById.keys;
    for q = 1:numel(ids)
        tb = bodies{idxById(ids{q})};
        if strcmp(ids{q}, anchorId) || ~isstruct(tb) || ~strcmp(classNameOf(tb), 'time_reference')
            continue;
        end
        if strcmp(depValueOf(tb, 'frame_id'), pv.epochDocId); refIds{end+1} = ids{q}; end %#ok<AGROW>
    end
end
for r = 1:numel(refIds)
    if ~isKey(idxById, refIds{r}); continue; end
    [c2, s2, d2] = refValue(bodies{idxById(refIds{r})});
    if isempty(s2) || ~strcmpi(c2, clk); continue; end
    same = abs(s2 - startSec) <= 1e-9 * max(1, abs(startSec));
    if ~isempty(dur) || ~isempty(d2)
        same = same && ~isempty(dur) && ~isempty(d2) ...
            && abs(d2 - dur) <= 1e-9 * max(1, abs(dur));
    end
    if same; state = 'equal'; else; state = 'differs'; end
    return;
end
end

function [clk, startSec, dur] = refValue(b)
% a relative_time_reference's clock handle, start and duration (seconds).
% The clock is read BY NODE first, then by name (did2.build.vocabularyHandle
% 'clock'), so an anchor written with the node and an extent written without
% it still compare equal (Decided by Jess Haley, 2026-10-26 [clock terms get
% nodes]: code compares clock nodes first, then the stored name changes).
clk = ''; startSec = []; dur = [];
if isstruct(b) && strcmp(classNameOf(b), 'time_reference')
    [clk, startSec, dur] = timeModelRefValue(b);
    return;
end
if ~isstruct(b) || ~isfield(b, 'relative_time_reference'); return; end
v = b.relative_time_reference;
if ~isstruct(v) || ~isfield(v, 'value') || ~isstruct(v.value); return; end
v = v.value;
if isfield(v, 'clock')
    c = v.clock;
    if isstruct(c) || ischar(c) || isstring(c)
        clk = char(did2.build.vocabularyHandle('clock', c));
    end
end
if isfield(v, 'start') && isstruct(v.start) && isfield(v.start, 'seconds') ...
        && ~isempty(v.start.seconds)
    startSec = double(v.start.seconds);
end
if isfield(v, 'duration') && isstruct(v.duration) && isfield(v.duration, 'seconds') ...
        && ~isempty(v.duration.seconds)
    dur = double(v.duration.seconds);
end
end

function [clk, startSec, dur] = timeModelRefValue(b)
% the time model's time (did-schema #306): its v1 clock read from its reading,
% origin and frame ([time readings have no clock term]: readers derive the
% clock), start and extent in seconds. A seconds reading from the epoch (its
% origin, else its one frame) is dev_local_time; a date-time is
% exp_global_time, or utc with `Z` (did2.convert.epochTime). A time with no
% reading states no clock (clk ''), as today's "during" anchor.
clk = ''; startSec = []; dur = [];
tr = did2.document.blockOf(b, 'time_reference');   % either layout
if isempty(tr) || ~isfield(tr, 'value') || ~isstruct(tr.value)
    return;
end
v = tr.value;
if ~isfield(v, 'start') || ~isstruct(v.start) || isempty(v.start); return; end
s0 = v.start;
if isfield(s0, 'seconds') && ~isempty(s0.seconds)
    o = depValueOf(b, 'origin_id');
    if ~isempty(o) && ~strcmp(o, depValueOf(b, 'frame_id')); return; end
    clk = 'dev_local_time';
    startSec = double(s0.seconds);
    if isfield(v, 'end') && isstruct(v.end) && isfield(v.end, 'seconds') && ~isempty(v.end.seconds)
        dur = double(v.end.seconds) - startSec;
    end
elseif isfield(s0, 'datetime') && ~isempty(s0.datetime)
    r0 = did2.build.datetimeReading(s0);
    if ~r0.ok; return; end
    clk = 'exp_global_time';
    if r0.instant; clk = 'utc'; end
    startSec = r0.datenum;   % v1 stores a date clock's t0 as a datenum
    if isfield(v, 'end') && isstruct(v.end) && isfield(v.end, 'datetime') && ~isempty(v.end.datetime)
        r1 = did2.build.datetimeReading(v.end);
        if r1.ok; dur = r1.datenum - r0.datenum; end
    end
end
end

function o = timeKeyOrigin(b)
% the origin (seconds) of a body's time axis, [] when it has none.
% did-schema data_body AMENDMENT 6 (`keys` until 2026-10-22): found as the
% COVARIATE WHOSE VARIABLE is 'time' and that carries `origin` (pyraview's
% regular time covariate, along its time dimension); the dimension itself is
% not consulted, since the origin lives only on the covariate.
o = [];
db = did2.document.blockOf(b, 'data');   % either layout
if isempty(db) || ~isfield(db, 'covariates'); return; end
cs = db.covariates;
if iscell(cs); cs = [cs{:}]; end
for k = 1:numel(cs)
    if ~isfield(cs(k), 'variable'); continue; end
    v = cs(k).variable;
    nm = '';
    if isstruct(v) && isfield(v, 'name'); nm = char(v.name); end
    % the flat origin (did2.read.numeric, which refuses the old {value,
    % source_value} block; [one shape for measured numbers], Jess Haley, 2026-11-17)
    r = did2.read.numeric(cs(k));
    if strcmpi(nm, 'time') && strcmp(r.form, 'origin') && ~isempty(r.origin)
        o = double(r.origin);
        return;
    end
end
end

function v = depValuesOf(b, name)
% every target of the edge NAME (an edge declared `multiple` repeats)
v = {};
if ~isstruct(b) || ~isfield(b, 'depends_on'); return; end
deps = b.depends_on;
if iscell(deps); deps = [deps{:}]; end
for k = 1:numel(deps)
    d = deps(k);
    if ~isfield(d, 'name') || ~strcmp(d.name, name); continue; end
    x = '';
    if isfield(d, 'value') && ~isempty(d.value); x = char(d.value);
    elseif isfield(d, 'document_id') && ~isempty(d.document_id); x = char(d.document_id); end
    if ~isempty(x); v{end+1} = x; end %#ok<AGROW>
end
end

function tf = isSorterVariable(b)
% the spike-sorter output's variable: OBI:0000648 "clustered data set" ([term
% picks batch 1] (2), Jess Haley, 2026-11-03), compared by node first, or, in a
% batch migrated before it, the label 'spike cluster assignment'
tf = false;
st = did2.document.blockOf(b, 'statement');   % either layout
if isempty(st) || ~isfield(st, 'variable'); return; end
v = st.variable;
if isstruct(v) && isfield(v, 'node') && strcmpi(strtrim(char(v.node)), 'OBI:0000648')
    tf = true;
elseif isstruct(v) && isfield(v, 'name')
    tf = any(strcmpi(strtrim(char(v.name)), {'spike cluster assignment', 'clustered data set'}));
end
end

function b = addEdge(b, name, id)
% B with one more NAME edge to ID, spelled as B's own edges are spelled
deps = b.depends_on;
if iscell(deps); deps = [deps{:}]; end
d = deps(1);
fn = fieldnames(d);
for f = 1:numel(fn); d.(fn{f}) = ''; end
d.name = name;
if isfield(d, 'value'); d.value = char(id); end
if isfield(d, 'document_id'); d.document_id = char(id); end
b.depends_on = [deps(:)', d];
end

function b = setOwner(b, ownerId)
% a body struct with its `owner_id` edge(s) replaced by the one OWNERID
deps = b.depends_on;
if iscell(deps); deps = [deps{:}]; end
keep = ~strcmp({deps.name}, 'owner_id');
d = deps(find(~keep, 1));
if isfield(d, 'value'); d.value = char(ownerId); end          % set only the fields
if isfield(d, 'document_id'); d.document_id = char(ownerId); end   % it already has
b.depends_on = [deps(keep), d];
end

function c = compressionOf(name)
%COMPRESSIONOF A data body's `compression`: 'gzip' when the file name ends in
%   .tgz or .gz (the ingested `.nbf.tgz` segments), else '' -- left empty.
%   Jess Haley, 2026-10-21 ("a"). The spelling is handed to the builder's
%   'Compression' option, which writes it as the schema declares the field: a
%   char, or the {term, parameters} block once did-schema declares it
%   ([compression block and empty levels], Jess Haley, 2026-10-26;
%   did2.build.compression).
c = '';
n = lower(strtrim(char(name)));
if endsWith(n, '.tgz') || endsWith(n, '.gz')
    c = 'gzip';
end
end

function f = ndiBinaryFormat()
%NDIBINARYFORMAT EMPTY:0000367 "NDI binary format" (Jess Haley, 2026-10-22
%   [NDI binary format]; minted in empty-ontology draft PR #23, registered in
%   did-schema dad8567): the format of an ingested segment series
%   (archiveBodies; Decided by Jess Haley, 2026-12-28 [ingested segments are
%   NDI binary format]).
f = struct('node', 'EMPTY:0000367', 'name', 'NDI binary format');
end

function tf = isSegmentSlot(slot)
% an archive slot of NDI-compress segments: `<...>.nbf_#` or `<...>.nbf_<n>`
% (mfdaq.m names them `<prefix>_group<g>_seg.nbf_<seg>`)
tf = ~isempty(regexp(char(slot), '\.nbf_(#|\d+)$', 'once'));
end

function f = binaryFormat()
f = struct('node', 'EDAM:format_2333', 'name', 'Binary format');
end

function [fmt, status, detail, role] = epochFileFormat(path, ext, kindCtx)
%EPOCHFILEFORMAT The format of one epoch file recorded by location.
%
%   Decided by Jess Haley, 2026-12-27 [a file takes its rig file kind's
%   format] (did-schema docs/plans/did_v2_go_forward_class_audit.md): "every
%   file body of an epoch (`opaque_body` / `sampled_body` `format`) takes the
%   format term of the rig file kind (epoch file format assertion) whose
%   pattern matched it ... No extension guessing for epoch files ... in
%   migration a file that cannot be placed under one kind is listed in the
%   migration report with its extension guess shown."
%
%   PATH is the file's v1 path; KINDCTX the epoch's rig (rigKindsByNavigator:
%   its stated kinds, its v1 navigator class and ROOT, the folder below which
%   its non-epochdir files lie), or [] when the epoch's navigator states no
%   rig. The file is matched by its path relative to the session folder
%   ([epochs are equal stems]): an epochdir navigator's file by its last two
%   path parts, any other by its path below ROOT, as
%   did2.convert.rigfiles.corpusCheck rebuilds them. A hidden file matches no
%   kind (did2.convert.rigfiles.isHidden).
%
%   FMT is the kind's format when exactly one kind's pattern matches (STATUS
%   'kind'). Otherwise STATUS is 'no rig kinds', 'no kind' or 'several kinds',
%   DETAIL names the file, the kinds and the extension guess
%   (formatForExtension), and FMT is that guess. ROLE is the kind's role
%   ({node, name}; [a file's role is what it holds]) when one kind matches,
%   else []. Proposed (not decided): the
%   body of a file placed under no single kind keeps the extension guess as
%   its format, so the file is still carried (lossless), and the report says
%   so.
guess = formatForExtension(ext);
fmt = guess;
detail = '';
role = [];
norm = strrep(char(path), '\', '/');
if isempty(kindCtx) || ~isstruct(kindCtx) || isempty(kindCtx.kinds)
    status = 'no rig kinds';
    detail = sprintf('%s: its rig states no epoch file kinds; extension guess %s (%s)', ...
        norm, guess.name, guess.node);
    return;
end
if strcmp(kindCtx.navigator_class, 'ndi.file.navigator.epochdir')
    parts = strsplit(norm, '/');
    rel = strjoin(parts(max(1, end-1):end), '/');
elseif ~isempty(kindCtx.root) && startsWith(norm, [kindCtx.root '/'])
    rel = norm(numel(kindCtx.root)+2:end);
else
    parts = strsplit(norm, '/');
    rel = parts{end};
end
hits = [];
if ~did2.convert.rigfiles.isHidden(rel)
    for k = 1:numel(kindCtx.kinds)
        if did2.convert.rigfiles.fullMatch(rel, kindCtx.kinds(k).pattern)
            hits(end+1) = k; %#ok<AGROW>
        end
    end
end
if isscalar(hits)
    f = kindCtx.kinds(hits).format;
    fmt = struct('node', char(f.node), 'name', char(f.name));
    status = 'kind';
    if isfield(kindCtx.kinds(hits), 'role')
        role = kindCtx.kinds(hits).role;
    end
    return;
end
if isempty(hits)
    status = 'no kind';
    detail = sprintf('%s (matched as %s): no rig file kind''s pattern matches it; extension guess %s (%s)', ...
        norm, rel, guess.name, guess.node);
else
    status = 'several kinds';
    detail = sprintf('%s (matched as %s): %d rig file kinds match it (%s); extension guess %s (%s)', ...
        norm, rel, numel(hits), strjoin({kindCtx.kinds(hits).pattern}, ', '), guess.name, guess.node);
end
end

function m = rigKindsByNavigator(result)
%RIGKINDSBYNAVIGATOR v1 navigator id -> {kinds, navigator_class}: the stated
%   rig file kinds (pattern, format) of the rig whose v1 navigator it is
%   (did2.convert.rigPlans; the first rig when two name one navigator).
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
plans = did2.convert.rigPlans(result);
for p = 1:numel(plans)
    P = plans(p);
    if ~P.found || isempty(P.navigator_id) || isKey(m, char(P.navigator_id))
        continue;
    end
    kinds = P.kinds;
    if ~isempty(kinds)
        kinds = kinds([kinds.stated]);
    end
    navClass = '';
    if isfield(P, 'navigator_class'); navClass = char(P.navigator_class); end
    m(char(P.navigator_id)) = struct('kinds', kinds, 'navigator_class', navClass);
end
end

function rootOf = epochFileRoots(specs, bodies, rigKindsByNav)
%EPOCHFILEROOTS (session|navigator) -> the folder all that navigator's epoch
%   files in that session lie below, '/'-separated: the session folder the
%   rig's patterns are matched under, rebuilt as
%   did2.convert.rigfiles.corpusCheck does (relativeEpochs) for a navigator
%   that is not an epochdir one.
rootOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
filesOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
for s = 1:numel(specs)
    sp = specs(s);
    if isempty(sp.navId) || ~isKey(rigKindsByNav, sp.navId); continue; end
    k = [char(sp.sid) '|' char(sp.navId)];
    fs = ingestedFilesOf(bodies{sp.src});
    keep = {};
    for f = 1:numel(fs)
        x = strrep(char(fs{f}), '\', '/');
        if isempty(strtrim(x)) || contains(x, '://'); continue; end
        keep{end+1} = x; %#ok<AGROW>
    end
    prev = {};
    if isKey(filesOf, k); prev = filesOf(k); end
    filesOf(k) = [prev, keep];
end
ks = filesOf.keys;
for i = 1:numel(ks)
    paths = filesOf(ks{i});
    if isempty(paths); continue; end
    parts = strsplit(paths{1}, '/');
    n = numel(parts) - 1;
    for j = 2:numel(paths)
        q = strsplit(paths{j}, '/');
        mm = min(n, numel(q) - 1);
        c = 0;
        while c < mm && strcmp(parts{c+1}, q{c+1})
            c = c + 1;
        end
        n = c;
    end
    rootOf(ks{i}) = strjoin(parts(1:n), '/');
end
end

function result = noteEpochFileKinds(result, notes)
%NOTEEPOCHFILEKINDS One `epoch_file_kind_not_placed` note per epoch file
%   recorded by location that is placed under no single rig file kind ([a
%   file takes its rig file kind's format]: "listed in the migration report
%   with its extension guess shown"), merged into
%   RESULT.summary.migration_notes as noteKeptCarries merges its notes. The
%   denominator is the pass report's epoch_files_inspected.
if isempty(notes); return; end
did2.convert.reportNote('reset');
for k = 1:numel(notes)
    did2.convert.reportNote('epoch_file_kind_not_placed', notes(k).class, notes(k).id, notes(k).detail);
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

function f = formatForExtension(ext)
%FORMATFOREXTENSION An EDAM file-format term for a raw file, by extension, as
%   the native v2 Haley import chooses one (sessionDocuments.m: .mp4 MPEG-4,
%   .tif TIFF); every other extension is Binary format. Since [a file takes
%   its rig file kind's format] (Jess Haley, 2026-12-27) an epoch file takes
%   its rig file kind's format (epochFileFormat), and this is only the guess
%   shown for a file placed under no single kind (an Intan .rhd file has its
%   own term, EMPTY:0000549, [Intan RHD format term]).
%   TEXT FILES TAKE THEIR OWN FORMAT (Decided by Jess Haley, 2026-11-30 [text
%   epoch files take their own format], did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): a .csv file is
%   EDAM:format_3752 "CSV", a .tsv file EDAM:format_3475 "TSV" and a .txt file
%   EDAM:format_2330 "Textual format" (it was format_2330 for all three).
switch lower(char(ext))
    case '.mp4',            f = struct('node', 'EDAM:format_3997', 'name', 'MPEG-4');
    case {'.tif', '.tiff'}, f = struct('node', 'EDAM:format_3591', 'name', 'TIFF');
    case '.csv',            f = struct('node', 'EDAM:format_3752', 'name', 'CSV');
    case '.tsv',            f = struct('node', 'EDAM:format_3475', 'name', 'TSV');
    case '.txt',            f = struct('node', 'EDAM:format_2330', 'name', 'Textual format');
    otherwise,              f = binaryFormat();
end
end

function tf = isArchiveClass(cn)
tf = startsWith(cn, 'daqreader_') && endsWith(cn, 'epochdata_ingested');
end

function k = archiveKey(sessionId, readerId, epochString)
k = [char(sessionId) '|' char(readerId) '|' char(epochString)];
end

function es = archiveEpochOf(b)
es = '';
if isfield(b, 'epochid') && isstruct(b.epochid)
    es = charField(b.epochid, {'epochid', 'epoch_id'});
end
end

function c = cellstrOf(v)
c = {};
if iscell(v); c = cellfun(@char, v(:)', 'UniformOutput', false);
elseif ischar(v) && ~isempty(v); c = {v};
elseif isstring(v); c = cellstr(v(:)');
end
end

function r = relationOf(b)
% the relation term, {node, name} (a bare name from an older writer as {'', name})
r = struct('node', '', 'name', '');
dr = did2.document.blockOf(b, 'directed_relation');   % either layout
if isempty(dr) || ~isfield(dr, 'relation')
    return;
end
v = dr.relation;
if isstruct(v) && isscalar(v)
    if isfield(v, 'node'); r.node = char(v.node); end
    if isfield(v, 'name'); r.name = char(v.name); end
elseif ischar(v) || isstring(v)
    r.name = char(v);
end
end

% ===================== small readers ===================================

function k = epochKey(sessionId, localIdentifier)
%EPOCHKEY The shared (session, string) key -- delegated so it cannot drift from
%   epochMint's mint key.
k = did2.convert.epochIndex.pairKey(char(sessionId), char(localIdentifier));
end

function tf = isRecording30Observation(body)
%ISRECORDING30OBSERVATION True for a #30 observation, by its assembler's stamp
%   On did-schema #88 there is no base.name to stamp (#73 item 54), so the
%   observation is recognised by its SHAPE, which only jRecordingObservation
%   produces: an `observation` of a recording value kind, naming an
%   instrument_id, and carrying NO value (the samples live in the recording,
%   not on the statement). A pre-#88 body is still recognised by its stamp.
tf = false;
if ~isstruct(body) || ~isfield(body, 'document_class')
    return;
end
if isfield(body, 'base') && isstruct(body.base) && isfield(body.base, 'name') ...
        && strcmp(char(body.base.name), 'migrated_recording_observation')
    tf = true;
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
% a (flat) document: the kind is in the class chain, and its cell is written
% only when the value is inline ([the one-kind-cell rule], Jess Haley,
% 2026-12-03)
for k = 1:numel(kinds)
    if ~isempty(did2.document.blockOf(body, kinds{k}))
        c = kindCellOf(body, kinds{k});
        tf = isempty(c);
        return;
    end
end
end

function tf = isSessionAnchor(body, sessionId)
%ISSESSIONANCHOR A "during the session" anchor: a pre-#88 body by its stamp, a
%   #88 relative_time_reference by its shape -- its referent is the session
%   and it states no start (no base.name is written on #88, item 54).
tf = false;
if ~isstruct(body); return; end
if strcmp(baseField(body, 'name'), 'migrated_session_anchor')
    tf = true; return;
end
if ~strcmp(classNameOf(body), 'relative_time_reference'); return; end
if isempty(sessionId) || ~strcmp(depValueOf(body, 'referent_id'), sessionId); return; end
v = struct();
if isfield(body, 'relative_time_reference') && isstruct(body.relative_time_reference) ...
        && isfield(body.relative_time_reference, 'value')
    v = body.relative_time_reference.value;
end
tf = ~(isstruct(v) && isfield(v, 'start') && ~isempty(v.start));
end

function cn = classNameOf(b)
% The class to switch on. did-schema #88: an `entity` reads as its type
% ('epoch', 'organism', ...); a statement as its DIRECTION ('observation', ...),
% its value kind read separately by did2.convert.statementKind (which also
% reads a pre-port joined class name as direction + kind).
cn = '';
if isstruct(b) && isfield(b, 'document_class') && isstruct(b.document_class) ...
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
elseif ~isempty(cn)
    cn = did2.convert.statementKind(b);
end
end

function v = baseField(b, name)
% B's `base` field NAME as char, '' when absent. A FLAT document (isFlatBody)
% keeps the two fields `base` declares, `id` and `creation_timestamp`, at its
% top level (did-schema #414, [flat document layout is the target], Jess
% Haley, 2026-11-30); any other name ('name', 'datestamp') is not a base
% field there and reads as '' (a flat entity's own `name` is not base.name).
v = '';
if isFlatBody(b)
    names = {name};
    if strcmp(name, 'creation_timestamp')
        % both names: [document_creation_timestamp] renames it (siblings first)
        names = {'creation_timestamp', 'document_creation_timestamp'};
    end
    if any(strcmp(name, {'id', 'creation_timestamp'}))
        for f = names
            if isfield(b, f{1}) && ~isempty(b.(f{1}))
                x = b.(f{1});
                if ischar(x) || isstring(x); v = char(x); end
                break;
            end
        end
    end
elseif isstruct(b) && isfield(b, 'base') && isstruct(b.base) && isfield(b.base, name)
    x = b.base.(name);
    if ischar(x) || isstring(x); v = char(x); end
end
end

function tf = isFlatBody(b)
% a FLAT v2 document: top-level `id` and no `base` block, the shape
% did2.document.idOf reads as flat (did-schema #414). Every did_v1 document,
% and every v2 document while did-schema has no "layout": "flat", is nested.
% serves carried did_v1 documents (did-schema#556): the flat test; baseField reads a v1 body's base.id/name/datestamp otherwise
tf = isstruct(b) && isscalar(b) && ~isfield(b, 'base') && isfield(b, 'id');
end

function c = kindCellOf(b, kind)
% the value cell of B's value kind KIND ('term', 'voltage', ...), [] when B
% holds none. NESTED: B.(KIND).value, as before. FLAT: the cell
% did2.schema.cache/valueCellIn reads, the field named for the kind ([a
% quantity cell is named for its kind], Jess Haley, 2026-12-02; [no kind
% value alias], 2026-12-03), when KIND is in B's class chain; KIND '' takes
% the cell of whatever kind B has.
c = [];
if ~isstruct(b) || ~isscalar(b); return; end
% a (flat) v2 document
if ~isempty(kind) && isempty(did2.document.blockOf(b, kind)); return; end
c = did2.schema.cache.shared().valueCellIn(b);
end

function b = setBlockField(b, block, field, v) %#ok<INUSL>
% B with class BLOCK's FIELD set to V where B keeps it: at the top level of
% a (flat) v2 document. BLOCK names the declaring class, for the reader.
b.(field) = v;
end

function v = charField(s, candidates)
v = '';
for k = 1:numel(candidates)
    if isstruct(s) && isfield(s, candidates{k})
        x = s.(candidates{k});
        if ischar(x) || isstring(x); v = char(x); return; end
    end
end
end

function v = depValueOf(b, name)
%DEPVALUEOF Value of one depends_on entry on a body STRUCT, '' when absent or
%   present-and-empty. Tolerant of `value`/`document_id` and of cell/struct.
v = '';
if ~isstruct(b) || ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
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
    if isfield(d, 'value') && ~isempty(d.value)
        v = char(d.value); return;
    elseif isfield(d, 'document_id') && ~isempty(d.document_id)
        v = char(d.document_id); return;
    end
    return;
end
end

function idx = findDocById(docIds, id)
idx = 0;
for k = 1:numel(docIds)
    if strcmp(docIds{k}, id); idx = k; return; end
end
end

function refset = referencedIdSet(bodies, docIds, retireSet, appended)
%REFERENCEDIDSET Every id pointed at by a depends_on in the FINAL document set:
%   existing bodies MINUS the retired observations, PLUS the appended new ones.
%   Used only to confirm a candidate #30 anchor is truly unreferenced before
%   removing it -- positive evidence, never absence of a search.
refset = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(bodies)
    if isempty(bodies{k}); continue; end
    id = docIds{k};
    if ~isempty(id) && isKey(retireSet, id); continue; end   % retired: gone
    addRefs(refset, bodies{k});
end
for k = 1:numel(appended)
    try
        addRefs(refset, appended{k}.toStruct());
    catch
    end
end
end

function addRefs(refset, b)
if ~isstruct(b) || ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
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
    if ~isstruct(d); continue; end
    val = '';
    if isfield(d, 'value') && ~isempty(d.value); val = char(d.value);
    elseif isfield(d, 'document_id') && ~isempty(d.document_id); val = char(d.document_id); end
    if ~isempty(val); refset(val) = true; end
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

function tf = isSpikeVariable(b)
% a statement whose variable is GO:0001508 "action potential" (by node), the
% variable +migrators_j/spikewaves writes on both its calculations
tf = false;
st = did2.document.blockOf(b, 'statement');   % either layout
if isempty(st) || ~isfield(st, 'variable')
    return;
end
v = st.variable;
tf = isstruct(v) && isfield(v, 'node') && strcmpi(char(v.node), 'GO:0001508');
end

function m = malformedProbeIndex(result, bodies, classOf, docIds, sessionIds)
%MALFORMEDPROBEINDEX (session, probe local identifier) -> struct (id: the v1
%   element id), for
%   every v1 element of the batch pass 1 carried whole as malformed under
%   carry-170 (RESULT.elements_carried_malformed, recorded by
%   migrators_j.element through did2.convert.probemapSubjects): the key a
%   probe-map row names its probe by (probeLocalIdentifier, epochKey).
%   Decided by Jess Haley, 2026-12-11 [an epoch file kept for a malformed
%   element is malformed]. Empty when the result records none.
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isfield(result, 'elements_carried_malformed') || isempty(result.elements_carried_malformed)
    return;
end
ids = cellstr(result.elements_carried_malformed);
for k = 1:numel(bodies)
    b = bodies{k};
    if isempty(b) || isempty(docIds{k}) || ~strcmp(classOf{k}, 'element') ...
            || ~any(strcmp(ids, char(docIds{k}))) ...
            || ~isfield(b, 'element') || ~isstruct(b.element) || ~isfield(b.element, 'name')
        continue;
    end
    ref = [];
    if isfield(b.element, 'reference'); ref = b.element.reference; end
    try
        lid = probeLocalIdentifier(b.element.name, ref);
    catch
        lid = '';
    end
    if isempty(lid); continue; end
    key = epochKey(char(sessionIds{k}), lid);
    if ~isKey(m, key)
        m(key) = struct('id', char(docIds{k}));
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
% an element's slice of an epoch this pass dissolves: an acquisition_epoch (a
% batch written before [retired classes leave V2]), or a v1 element_epoch pass
% 1 handed on, not one it carried
tf = strcmp(className, 'acquisition_epoch') || (strcmp(className, 'element_epoch') ...
    && ~(~isempty(docId) && isKey(passOneCarried, char(docId))));
end

function owners = epochReadingOwners(bodies, classOf)
%EPOCHREADINGOWNERS The time model's device-clock epoch times already in the
%   batch, by (epoch, t0, t1): the devices (clock_owner_id) whose time states
%   that reading on that epoch.
owners = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = find(strcmp(classOf, 'time_reference'))
    b = bodies{k};
    f = depValueOf(b, 'frame_id');
    o = depValueOf(b, 'clock_owner_id');
    tr = did2.document.blockOf(b, 'time_reference');   % either layout
    if isempty(f) || isempty(o) || isempty(tr) || ~isfield(tr, 'value'); continue; end
    key = readingKeyOf(f, tr.value);
    if isempty(key); continue; end
    if isKey(owners, key)
        owners(key) = unique([owners(key), {o}]);
    else
        owners(key) = {o};
    end
end
end

function appended = keepTimesOnce(appended, existingIds)
%KEEPTIMESONCE Drop a `time_reference` the batch already holds, or that APPENDED
%   holds twice (the time model's shared times; did2.convert.epochTime).
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(existingIds)
    if ~isempty(existingIds{k}); seen(char(existingIds{k})) = true; end
end
keep = true(1, numel(appended));
for j = 1:numel(appended)
    a = appended{j};
    if isa(a, 'did2.document'); a = a.toStruct(); end
    if ~strcmp(classNameOf(a), 'time_reference'); continue; end
    id = char(did2.document.idOf(a));
    if isKey(seen, id)
        keep(j) = false;
    else
        seen(id) = true;
    end
end
appended = appended(keep);
end

function key = readingKeyOf(frame, v)
%READINGKEYOF (frame, start, end) of a time-model reading, as text ('' when
%   the time holds no two-ended reading).
key = '';
if ~isstruct(v) || ~isfield(v, 'start') || ~isstruct(v.start) || ~isfield(v, 'end') ...
        || ~isstruct(v.('end'))
    return;
end
a = cellText(v.start);
b = cellText(v.('end'));
if isempty(a) || isempty(b); return; end
key = [char(frame) '|' a '|' b];
end

function t = cellText(c)
t = '';
if isfield(c, 'datetime') && ~isempty(c.datetime)
    t = ['d:' char(c.datetime)];
elseif isfield(c, 'seconds') && ~isempty(c.seconds)
    t = sprintf('s:%.17g', double(c.seconds));
end
end

function crefs = ownedByExtent(crefs, owners, epochId, sessionId)
%OWNEDBYEXTENT An archive's epoch time, rewritten as the one device extent that
%   states the same reading on the epoch (its owner, so its id), when there is
%   exactly one; else as written (no owner).
for c = 1:numel(crefs)
    t = crefs{c};
    if ~isempty(depValueOf(t, 'clock_owner_id')); continue; end
    key = readingKeyOf(epochId, did2.document.blockOf(t, 'time_reference').value);
    if isempty(key) || ~isKey(owners, key) || ~isscalar(owners(key)); continue; end
    o = owners(key);
    t = setClockOwner(t, o{1});
    crefs{c} = t;
end
end

function t = setClockOwner(t, owner)
% the same time with clock_owner_id OWNER, under the id did2.convert.epochTime
% gives (epoch, clock, owner)
v = did2.document.blockOf(t, 'time_reference').value;   % either layout
frame = depValueOf(t, 'frame_id');
clk = 'dev_local_time';
if isfield(v.start, 'datetime') && ~isempty(v.start.datetime)
    clk = 'exp_global_time';
    if endsWith(char(v.start.datetime), 'Z'); clk = 'utc'; end
end
t = did2.document.setIdOf(t, did2.convert.contentId( ...
    sprintf('epoch time %s on %s', clk, owner), struct('base', struct('id', frame))));
d = reshape(t.depends_on, 1, []);
row = d(1);
for f = reshape(fieldnames(row), 1, [])
    row.(f{1}) = '';
end
row.name = 'clock_owner_id';
row.document_id = owner;
t.depends_on = [d, row];
end
