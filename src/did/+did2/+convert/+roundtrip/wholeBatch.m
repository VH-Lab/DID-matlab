function report = wholeBatch(v1Bodies, result, options)
%WHOLEBATCH Take a migrated batch's FINAL documents back to v1, source by
%   source, and compare each with the v1 document it came from.
%
%   REPORT = did2.convert.roundtrip.wholeBatch(V1BODIES, RESULT). V1BODIES is
%   what was handed to did2.convert.v1_to_v2 (a cell of structs or JSON text,
%   in the same order); RESULT is its result AFTER every batch pass has run on
%   it (epochs, baths, the file-reference fold, ...: the batch as it will be
%   stored). RESULT.source_outputs (written by v1_to_v2) names, for each source,
%   the base.id of every document it became.
%
%   WHY. Decided by Jess Haley, 2026-10-27 [whole-batch round trip] (did-schema
%   V_eta_go_forward_class_audit.md): "one test takes a migrated corpus's FINAL
%   V2 batch (after every batch pass: epochs, baths, the file-reference fold)
%   back to v1 and compares it with the original, alongside the per-class round
%   trips ([lossless means round trip]); it runs before the final corpus run".
%   And [every v1 id survives] (the same day): "each v1 document's id becomes
%   the id of the V2 document that most directly replaces it ... a whole-batch
%   id check".
%
%   HOW. For each source: its documents are looked up in the final batch by
%   the ids pass 1 gave them. When all are still there, they are handed --
%   as the batch passes left them -- to did2.convert.roundtrip.check, the
%   per-class inverse, with an index of the whole final batch
%   (private/batchContext) for an inverse that reads documents a batch pass
%   made (an ingested epoch's probe-map statements, a clock mapping's
%   per-system references). When one is gone (a batch pass replaced or folded
%   it), the source is counted CHANGED BY A BATCH PASS and not compared: that
%   pass has no inverse yet (Build pending: an inverse for each batch pass). A
%   class with no inverse is counted NO INVERSE. Nothing is guessed.
%
%   AN INVERSE FOR A BATCH PASS. A class listed in BATCH_PASS_INVERSES (below)
%   has an inverse that reads, from CTX, what a batch pass did to its
%   documents; such a source is compared on the documents of its that remain,
%   counted in sources_compared and also in sources_compared_after_batch_pass
%   (by class: compared_after_batch_pass_by_class). Its failures are counted
%   like any other. Today: `element`, whose subject is read from the
%   recording observations did2.convert.resolveEpochProbemap writes
%   (did2.convert.roundtrip.element reads it there; no `observes` relation
%   since [no observes relation in v2], Jess Haley, 2026-11-26).
%   Test code run 41322059537 counted element CHANGED BY A BATCH PASS in B
%   (143) and Dab (547). And `daqreader_mfdaq_epochdata_ingested`, the v1
%   ingested archive did2.convert.resolveEpochProbemap RETIRES once its files
%   and clocks have new owners ([segment length is the time chunk], Jess
%   Haley, 2026-10-29): NONE of its documents remains, so it is compared on
%   the documents that pass made of it, found here (LOCATED AFTER A BATCH
%   PASS: the `opaque_body` documents whose file_info holds a location uid of
%   the archive's, which resolveEpochProbemap carries verbatim), and
%   roundtrip.daqreader_mfdaq_epochdata_ingested reads the rest from CTX. Its
%   id is released ([a rebuilt document may lose its id]), so the rebuilt
%   document's base.id, which nothing could rebuild, is not counted against
%   it: it is in ids_released already. Test code run 43077600408 (DID-matlab
%   299fa0f2) counted it CHANGED BY A BATCH PASS in B (1,242) and Dab (2,846).
%
%   AN ID A BATCH PASS MOVED. A source whose v1 id a batch pass gave to the
%   document that replaces it is compared on that document like any other,
%   and its inverse reads the rest from CTX. `element_epoch`: its pass-1
%   acquisition_epoch is dissolved by did2.convert.resolveEpochProbemap into
%   an observation that keeps the element_epoch's id, its own time reference
%   onto the epoch, and the .vhsb as the observation's data body ([epoch
%   dissolution before merge]); roundtrip.element_epoch rebuilds the v1
%   document from the four, for a tied and an untied (session-anchored)
%   epoch alike. Before that inverse, DID-matlab PR #459 (which dissolves
%   20211116's 252 untied element_epochs) read 252 element_epoch failures
%   there, each "no acquisition_epoch was emitted".
%
%   STORED AS ITS v1 SOURCE. A source pass 1 passed through unchanged is in
%   RESULT.passthrough with the body pass 1 emitted for it. When the final
%   document of its id is still IDENTICAL to that body (isequaln of the two
%   structs), the pipeline stores the v1 SOURCE in its place, stamped 'did_v1'
%   (NDI-matlab ndi.migrate.internal.carryUnchangedAsV1, the last step of
%   ndi.migrate.local; Decided by Jess Haley, 2026-10-24 [passthrough stays
%   v1] and [passthrough stays v1: how]). So that is the document compared
%   here, exactly as that step makes it, and the source is also counted
%   STORED AS v1 (sources_stored_as_v1, by class): it round trips because it
%   was not converted, which is a different statement from a conversion that
%   round trips. A passthrough a later step changed is compared as it is.
%
%   REPORT, the denominators first (Operating Rule 5):
%     sources_inspected        numel(V1BODIES)
%     final_documents          numel(RESULT.migrated)
%     sources_quarantined      sources pass 1 quarantined (its denominator:
%                              of these,)
%       sources_resolved_by_batch_pass, resolved_by_batch_pass_by_class
%                              a later pass put a document under the source's
%                              v1 id (did2.convert.resolveDeferredBaths
%                              re-migrates the baths pass 1 defers, carrying or
%                              converting each under its id): the source is
%                              then id-checked and compared on that document
%                              like any other. Until 2026-11-01 these were
%                              skipped, so on Test code run 41322059537 Dab's
%                              1,605 deferred baths were neither id-checked
%                              nor compared. A pass that re-migrates
%                              a deferred source through v1_to_v2 records
%                              every document the re-run made of it in
%                              RESULT.batch_pass_outputs ({id, pass,
%                              output_ids, context_ids}; today
%                              did2.convert.epochMint for a deferred
%                              pyraview), and the source is compared on
%                              all of them plus its context_ids (the epoch
%                              its anchor names). Without that record it
%                              was compared on the one document holding
%                              its id: PRED's pyraview, on Test code run
%                              43169466173, read "no level body was
%                              emitted" while its level bodies were
%                              in the batch.
%       sources_still_quarantined  no final document holds its id
%                              (still_quarantined_by_class, and
%                              still_quarantined_ids_by_class: UNCARRIED,
%                              below)
%     ids_kept / ids_lost      sources whose v1 id some final document holds,
%                              or does not ([every v1 id survives]);
%                              ids_lost_by_class, ids_lost_ids (all of them)
%                              (a corpus run fails when ids_lost is above 0:
%                              did2.convert.roundtrip.requireIdsKept,
%                              did-schema #571)
%     ids_released             of the ids no final document holds, those a
%                              decision lets go (RELEASED_ID_CLASSES, below):
%                              the source's class is listed there AND no final
%                              document references the id ([a rebuilt document
%                              may lose its id], Jess Haley, 2026-10-27:
%                              allowed "when no other document references
%                              it"). Counted apart from ids_lost, never in it;
%                              ids_released_by_class. A listed class whose id
%                              IS referenced is counted lost.
%     ACCEPTED LOSSES          a v1 value a decision lets go as a recorded
%                              exception to the lossless rule, listed by name
%                              and counted, never silently (ACCEPTED_LOSSES,
%                              below):
%       accepted_losses_total, accepted_losses_by_name
%                              how many values each accepted loss covered
%       accepted_losses        struct array {name, decision, source_id,
%                              class_name, path}, every one (they are few)
%       ids_accepted_lost, ids_accepted_lost_by_class
%                              of the ids no final document holds, those an
%                              accepted loss covers (counted apart from
%                              ids_lost and ids_released, and in
%                              accepted_losses)
%       NOT MIGRATED BY A DECISION. A source a batch pass did not migrate by
%                              a decision is in RESULT.not_migrated ({id,
%                              class_name, reason, decision, ...}; today
%                              did2.convert.resolveResponseParameters, an
%                              orphaned parameters document with an
%                              identical used twin, [orphaned response
%                              settings are an accepted loss], Jess Haley,
%                              2026-11-12; and did2.convert.
%                              resolveOpenmindsCitations, the openminds
%                              documents of a dataset graph that matches its
%                              metadata_editor form, [metadata editor graph
%                              compared with its form], Jess Haley,
%                              2026-11-20, twin_id the form's id; the id
%                              check does not count a graph document naming
%                              another one dropped with it). An accepted loss
%                              marked LISTED
%                              covers only such a source: its id is counted
%                              in ids_accepted_lost (after the id check
%                              below) and the source is not compared, as
%                              there is no document of it to compare: the
%                              whole document is the accepted loss. One
%                              whose id is referenced is counted lost.
%       accepted_id_check      the check an accepted id loss needs first
%                              ([v1 session document id not kept]: "the
%                              build first checks that no v1 document in the
%                              corpora points at such an id (by depends_on
%                              or by value); one that does is reported, not
%                              dropped"): {documents_scanned, ids_checked,
%                              ids_referenced, referenced} where referenced
%                              is a struct array {id, class_name, by_id,
%                              by_class, field}: a v1 document (or, by_class
%                              '<final batch>', a final document) that
%                              names the id. A referenced id is NOT accepted:
%                              it counts in ids_lost
%     sources_without_id       sources stating no v1 id
%     sources_compared         sources handed to the per-class check
%     sources_ok               of those, the ones that round trip clean
%     sources_stored_as_v1, stored_as_v1_by_class   of the compared, the
%                              passthroughs still unchanged at the end, so
%                              stored as their v1 source (see above)
%     DEFERRED TO THE SECOND PASS  a v1 value this batch cannot hold because
%                              NDI-matlab's second pass writes it, as the
%                              class's inverse declares it (spec.deferred,
%                              did2.convert.roundtrip.check): listed by field
%                              and counted, never silently, and never lost.
%                              First case: an ingested archive's
%                              sample_analog_segment and
%                              sample_digital_segment ([archive segment
%                              lengths measured after the second pass], Jess
%                              Haley, 2026-11-12). A source whose only
%                              difference is such a value is clean at the DID
%                              stage: it counts in sources_ok, and in
%                              deferred_to_second_pass.sources_ok.
%       deferred_to_second_pass  struct, its denominator first:
%                              sources_compared (as above), sources (of those,
%                              with at least one deferred value), sources_ok
%                              (of those, clean at the DID stage), values
%                              (deferred values in all), fields (struct array
%                              {class_name, path, sources, decision}, one per
%                              class and field)
%     sources_compared_after_batch_pass, compared_after_batch_pass_by_class
%                              of the compared, those some (or, for a class
%                              locatedAfterPass finds, all) of whose documents
%                              a batch pass removed, read by an inverse for
%                              that pass (BATCH_PASS_INVERSES)
%     sources_changed_by_batch_pass, changed_by_class
%     sources_no_inverse, no_inverse_by_class
%     NOT COMPARED, AND WHY    every source not handed to the per-class
%                              check is counted under exactly one reason, so
%                              that sources_inspected closes (Operating Rule
%                              5; DID-matlab #536: on Soph run 45870909504,
%                              shard 2 printed "compared 15868" of 17184
%                              sources with nothing on the line naming the
%                              1,316 it did not compare):
%       sources_not_migrated_by_decision, not_migrated_by_decision_by_class
%                              NOT MIGRATED BY A DECISION (above): an accepted
%                              loss of the whole document, so there is no
%                              document of it to compare
%       sources_became_nothing a source whose migrator wrote no document
%                              (became_nothing_by_class,
%                              became_nothing_ids_by_class)
%       sources_without_row    a source no RESULT.source_outputs row names
%                              (source_rows_out_of_range: rows whose
%                              input_index names no source;
%                              without_row_by_class, without_row_ids_by_class,
%                              the class read from the v1 body)
%       sources_unaccounted    sources_inspected minus sources_compared,
%                              sources_still_quarantined, the three above,
%                              sources_changed_by_batch_pass and
%                              sources_no_inverse: 0 when every source is
%                              accounted for; anything else is a defect of
%                              this instrument, not of the batch. ABOVE 0 IS
%                              AN ERROR, 'did2:convert:sourcesUnaccounted'
%                              (Decided by Jess Haley, 2026-11-30
%                              [unaccounted source fails the run]: "a
%                              whole-batch migration whose
%                              `sources_unaccounted` count is above 0 fails
%                              the run"; DID-matlab #536), raised by
%                              did2.convert.roundtrip.closeSourceSum, which
%                              closes the sum
%       sources_unaccounted_ids  the v1 id of every source counted under no
%                              reason ('<input K>' when it states none); the
%                              error names up to 5
%     UNCARRIED                sources_still_quarantined,
%                              sources_became_nothing and sources_without_row
%                              each count v1 documents the batch does not
%                              carry. Each has a by-class count
%                              (<term>_by_class, keyed as failures_by_class)
%                              and the first 5 source ids of each class
%                              (<term>_ids_by_class, '<input K>' for a source
%                              stating no id). Decided by Jess Haley,
%                              2026-11-30 [uncarried sources fail the run]
%                              (did-schema did_v2_go_forward_class_audit.md),
%                              extending [unaccounted source fails the run]:
%                              any of the three above 0 fails the run. This
%                              function only counts them, so that a caller
%                              keeps the whole report;
%                              did2.convert.roundtrip.requireSourcesCarried
%                              raises 'did2:convert:sourcesNotCarried', and
%                              the corpus drivers call it after this
%     unattributed_documents   final documents no source became (minted by a
%                              batch pass)
%     failures_total, failures_by_class   compared sources that are not
%                              clean, counted exactly
%     lost_by_class_path       struct array {class_name, path, count}: every
%                              lost field of every failing source, counted
%                              exactly per v1 class and round-trip path (the
%                              failures sample below holds at most 5 sources
%                              a class; this holds them all), sorted by
%                              class, then path
%     failures                 struct array {source_id, class_name, lost,
%                              lost_values, invented, unplaced, deferred
%                              (the paths deferred to the second pass)}: in batch
%                              order, at most CLASS_CAP (5) per class and
%                              FAILURE_CAP (200) in all (a sample of every
%                              failing class; the counts above are exact).
%                              lost_values holds the first CLASS_CAP lost
%                              fields as text, 'path: v1 <...> rebuilt <...>',
%                              each value JSON-encoded and cut to 200
%                              characters
%     ok                       compared sources all clean, no id lost, nothing
%                              changed and nothing without an inverse
%     session_context          {documents, sessions}: how many v1 session
%                              documents of other shards were passed as
%                              'SessionContext' (below), and how many
%                              sessions they index; 0 and 0 for a whole-
%                              dataset run
%
%   REPORT = did2.convert.roundtrip.wholeBatch(..., 'SessionContext', C).
%   C is the cell of v1 `session` documents of OTHER shards that the batch's
%   did2.convert.v1_to_v2 was given as its 'SessionContext' (a sharded
%   corpus run, tools/shard_corpus.py). With it, the session_in_a_dataset
%   inverse rebuilds the `session_reference` of a membership whose member
%   session another shard holds: migrators_j.session_in_a_dataset dropped it
%   because it equals that session's reference, which the other shard's
%   session entity holds as its local_identifier ([ingested session
%   membership], [linked session reference follows the ingested rule], Jess
%   Haley, 2026-10-26 / 2026-10-27). Read only for a session no final
%   document of this batch is; a session in the batch is read from its
%   entity, as before. Without it, such a membership reads its reference
%   (and input1, the copy of it) lost: Soph run 50941402390 shard 0, 29
%   session_in_a_dataset failures, all 29 memberships
%   resolveDatasetEntities kept as child in another shard.
%
%   See also did2.convert.roundtrip.check, did2.convert.v1_to_v2.

arguments
    v1Bodies
    result (1,1) struct
    options.SessionContext = {}
end

bodies = asCellOfStructs(v1Bodies);
reloadBatchIndexes(bodies);
if ~isfield(result, 'source_outputs')
    error('did2:convert:roundtrip:noSourceOutputs', ...
        ['RESULT has no source_outputs: it was not made by a v1_to_v2 that ' ...
        'records what each source became.']);
end
rows = result.source_outputs;
final = result.migrated;
finalIds = cell(1, numel(final));
finalBodies = cell(1, numel(final));
for k = 1:numel(final)
    finalBodies{k} = bodyOf(final{k});
    finalIds{k} = idOf(finalBodies{k});
end
% the whole batch as the inverses read it: on the time model's schema
% (did-schema #306) each time_reference read as today's shape, as check reads
% a source's own documents (timeReferenceView), so an inverse that looks a
% time up in the batch (a stimulus log's clocks, a syncrule endpoint, an
% archive's epoch clocks) finds it; unchanged on today's schema
ctx = batchContext(did2.convert.roundtrip.timeReferenceView(finalBodies, finalBodies));
% indexed once for the view check runs on each source's documents against the
% whole batch; indexing it per source was sources x documents
% (VH-Lab/DID-matlab#685)
ctx.time_reference_index = did2.convert.roundtrip.timeReferenceView('-index', ctx.docs);
notMigrated = notMigratedIds(result);
% an accepted loss's PATHSOF may ask whether an id a v1 document names was
% not migrated by a decision (releasedMetadataReaderEdges)
ctx.not_migrated = notMigrated;
% which decision listed each (an id loss is credited to its own decision)
ctx.not_migrated_decision = notMigratedDecisions(result);
% the references of the sessions other shards hold (option SessionContext)
ctx.context_session_references = did2.convert.sessionReferences('index', options.SessionContext);
passBody = passthroughBodies(result);
passOutputs = batchPassOutputs(result);
% [ingested epochs keep their source files] (Jess Haley, 2026-12-29): the
% epochfiles_ingested did2.convert.resolveEpochProbemap RETIRED, by v1 id,
% with what it recorded each became; the manifest each would have been is
% read back from those documents into the batch index, for the inverses
% that read an epoch's manifest (syncrule_mapping, the stimulus log clocks of
% daqreader_mfdaq_epochdata_ingested)
retiredOutputs = retiredEpochFiles(result);
ctx = withRetiredManifests(ctx, retiredOutputs, finalIds, finalBodies);

report = struct('sources_inspected', numel(bodies), 'final_documents', numel(final), ...
    'sources_quarantined', 0, 'sources_resolved_by_batch_pass', 0, ...
    'resolved_by_batch_pass_by_class', struct(), 'sources_still_quarantined', 0, ...
    'still_quarantined_by_class', struct(), 'still_quarantined_ids_by_class', struct(), ...
    'ids_kept', 0, 'ids_lost', 0, ...
    'ids_lost_by_class', struct(), 'ids_lost_ids', {{}}, ...
    'ids_released', 0, 'ids_released_by_class', struct(), ...
    'ids_accepted_lost', 0, 'ids_accepted_lost_by_class', struct(), ...
    'accepted_losses_total', 0, 'accepted_losses_by_name', struct(), ...
    'accepted_losses', struct('name', {}, 'decision', {}, 'source_id', {}, ...
        'class_name', {}, 'path', {}), ...
    'accepted_id_check', struct(), 'sources_without_id', 0, ...
    'sources_compared', 0, 'sources_ok', 0, ...
    'deferred_to_second_pass', struct('sources_compared', 0, 'sources', 0, ...
        'sources_ok', 0, 'values', 0, 'fields', struct('class_name', {}, ...
        'path', {}, 'sources', {}, 'decision', {})), ...
    'sources_stored_as_v1', 0, 'stored_as_v1_by_class', struct(), ...
    'sources_compared_after_batch_pass', 0, 'compared_after_batch_pass_by_class', struct(), ...
    'sources_changed_by_batch_pass', 0, 'changed_by_class', struct(), ...
    'sources_no_inverse', 0, 'no_inverse_by_class', struct(), ...
    'sources_not_migrated_by_decision', 0, 'not_migrated_by_decision_by_class', struct(), ...
    'sources_became_nothing', 0, 'became_nothing_by_class', struct(), ...
    'became_nothing_ids_by_class', struct(), ...
    'sources_without_row', 0, 'without_row_by_class', struct(), ...
    'without_row_ids_by_class', struct(), ...
    'source_rows_out_of_range', 0, 'sources_unaccounted', 0, ...
    'sources_unaccounted_ids', {{}}, ...
    'unattributed_documents', 0, 'failures_total', 0, 'failures_by_class', struct(), ...
    'lost_by_class_path', struct('class_name', {}, 'path', {}, 'count', {}), ...
    'failures', struct('source_id', {}, 'class_name', {}, 'lost', {}, ...
        'lost_values', {}, 'invented', {}, 'unplaced', {}, 'deferred', {}), 'ok', false);
report.session_context = struct('documents', numel(options.SessionContext), ...
    'sessions', double(ctx.context_session_references.Count));
accepted = ACCEPTED_LOSSES();
[report.accepted_id_check, idReferenced] = acceptedIdCheck(bodies, rows, accepted, ctx, notMigrated);
sampled = struct();
lostCounts = containers.Map('KeyType', 'char', 'ValueType', 'double');   % lost_by_class_path
uidIndex = [];   % bodyUidIndex, built on first use (uidIndexBuilt)
uidIndexBuilt = false;
attributed = false(1, numel(final));
hasRow = false(1, numel(bodies));
accounted = false(1, numel(bodies));   % counted under a reason (sources_unaccounted_ids)
for r = 1:numel(rows)
    row = rows(r);
    if row.input_index < 1 || row.input_index > numel(bodies)
        report.source_rows_out_of_range = report.source_rows_out_of_range + 1;
        continue;
    end
    hasRow(row.input_index) = true;
    v1 = bodies{row.input_index};
    contextIds = {};
    cls = row.class_name;
    if isempty(cls); cls = v1ClassName(v1); end
    if isempty(row.id)
        % v1_to_v2 records a source's id and class only when it migrates; a
        % source it deferred (quarantine) has neither, so read them from the
        % v1 body (a later pass may have put a document under that id)
        row.id = v1Id(v1);
    end
    if ~row.done
        report.sources_quarantined = report.sources_quarantined + 1;
        if isempty(row.id) || ~any(strcmp(finalIds, row.id))
            report.sources_still_quarantined = report.sources_still_quarantined + 1;
            report.still_quarantined_by_class = bump(report.still_quarantined_by_class, cls);
            report.still_quarantined_ids_by_class = noteId( ...
                report.still_quarantined_ids_by_class, cls, row.id, row.input_index);
            accounted(row.input_index) = true;
            continue;
        end
        % a later pass put a document under its v1 id (sources_resolved_by_batch_pass)
        report.sources_resolved_by_batch_pass = report.sources_resolved_by_batch_pass + 1;
        report.resolved_by_batch_pass_by_class = bump(report.resolved_by_batch_pass_by_class, cls);
        row.output_ids = {row.id};
        if isKey(passOutputs, row.id)
            % the pass recorded every document its re-run made of the source
            % (RESULT.batch_pass_outputs; see sources_resolved_by_batch_pass)
            rec = passOutputs(row.id);
            row.output_ids = rec.output_ids;
            contextIds = rec.context_ids;
        end
    end
    % [every v1 id survives]
    released = false;
    listed = ~isempty(row.id) && isKey(notMigrated, row.id);
    if isempty(row.id)
        report.sources_without_id = report.sources_without_id + 1;
    elseif any(strcmp(finalIds, row.id))
        report.ids_kept = report.ids_kept + 1;
    elseif any(strcmp(cls, RELEASED_ID_CLASSES())) && isempty(ctxReferrers(ctx, row.id))
        report.ids_released = report.ids_released + 1;
        report.ids_released_by_class = bump(report.ids_released_by_class, cls);
        released = true;
    elseif ~isempty(acceptedIdLoss(accepted, cls, listed, listedDecision(ctx, row.id))) ...
            && ~isKey(idReferenced, row.id)
        a = acceptedIdLoss(accepted, cls, listed, listedDecision(ctx, row.id));
        report.ids_accepted_lost = report.ids_accepted_lost + 1;
        report.ids_accepted_lost_by_class = bump(report.ids_accepted_lost_by_class, cls);
        report = noteAccepted(report, a, row.id, cls, '(the v1 id)');
        if a.listed
            % NOT MIGRATED BY A DECISION: nothing of it to compare
            report.sources_not_migrated_by_decision = ...
                report.sources_not_migrated_by_decision + 1;
            report.not_migrated_by_decision_by_class = ...
                bump(report.not_migrated_by_decision_by_class, cls);
            accounted(row.input_index) = true;
            continue;
        end
    else
        report.ids_lost = report.ids_lost + 1;
        report.ids_lost_by_class = bump(report.ids_lost_by_class, cls);
        report.ids_lost_ids{end+1} = row.id;
    end
    outs = row.output_ids;
    if ischar(outs); outs = {outs}; end
    [present, where] = ismember(outs, finalIds);
    attributed(where(present)) = true;
    afterPass = false;
    located = [];
    if ~all(present)
        if any(strcmp(cls, BATCH_PASS_INVERSES())) && ~any(present)
            % none remains: what the pass made of it (LOCATED AFTER A BATCH PASS)
            if ~uidIndexBuilt
                uidIndex = bodyUidIndex(finalBodies);
                uidIndexBuilt = true;
            end
            located = locatedAfterPass(cls, v1, uidIndex);
            if strcmp(cls, 'epochfiles_ingested') && isKey(retiredOutputs, row.id)
                % a RETIRED epochfiles_ingested: the documents the pass
                % recorded it became, and its epoch and rig device
                rec = retiredOutputs(row.id);
                [inBatch, at] = ismember([rec.output_ids, rec.context_ids], finalIds);
                located = at(inBatch);
            end
        end
        if ~any(strcmp(cls, BATCH_PASS_INVERSES())) || (~any(present) && isempty(located))
            report.sources_changed_by_batch_pass = report.sources_changed_by_batch_pass + 1;
            report.changed_by_class = bump(report.changed_by_class, cls);
            accounted(row.input_index) = true;
            continue;
        end
        afterPass = true;   % compared on what remains (AN INVERSE FOR A BATCH PASS)
    end
    if isempty(outs)
        % a source that became nothing (its migrator wrote none)
        report.sources_became_nothing = report.sources_became_nothing + 1;
        report.became_nothing_by_class = bump(report.became_nothing_by_class, cls);
        report.became_nothing_ids_by_class = noteId( ...
            report.became_nothing_ids_by_class, cls, row.id, row.input_index);
        accounted(row.input_index) = true;
        continue;
    end
    docs = finalBodies(where(present));
    if ~isempty(located)
        docs = finalBodies(located);
    end
    if ~isempty(contextIds)
        % documents the inverse reads that the source did not become (the
        % epoch a deferred pyraview names); one gone is not supplied, and the
        % inverse says what it could not rebuild
        [cPresent, cWhere] = ismember(contextIds, finalIds);
        docs = [docs, finalBodies(cWhere(cPresent))];
    end
    storedAsV1 = false;
    if isempty(located) && isscalar(outs) && isKey(passBody, outs{1})
        rec = passBody(outs{1});
        if rec.input_index == row.input_index && isequaln(docs{1}, rec.body)
            % the pipeline stores the v1 source in its place (see HOW)
            src = v1;
            src.document_class.schema_version = 'did_v1';
            docs = {src};
            storedAsV1 = true;
        end
    end
    try
        c = did2.convert.roundtrip.check(v1, docs, ctx);
    catch err
        if strcmp(err.identifier, 'did2:convert:roundtrip:noInverse')
            report.sources_no_inverse = report.sources_no_inverse + 1;
            report.no_inverse_by_class = bump(report.no_inverse_by_class, cls);
            accounted(row.input_index) = true;
            continue;
        end
        rethrow(err);
    end
    % an ACCEPTED LOSS is listed and counted, and is not a failure
    [c, report] = takeAcceptedLosses(c, report, accepted, row.id, cls, v1, docs, ctx, idReferenced, listed);
    if released && ~isempty(c.lost)
        % a RELEASED id ([a rebuilt document may lose its id]) is counted in
        % ids_released; the rebuilt document cannot hold it, and that is the
        % same fact, not a second loss
        c.lost = c.lost(~strcmp({c.lost.path}, 'base.id'));
        c.ok = isempty(c.lost) && isempty(c.invented) && isempty(c.unplaced);
    end
    report.sources_compared = report.sources_compared + 1;
    accounted(row.input_index) = true;
    report.deferred_to_second_pass = noteDeferred(report.deferred_to_second_pass, c, cls);
    if afterPass
        report.sources_compared_after_batch_pass = report.sources_compared_after_batch_pass + 1;
        report.compared_after_batch_pass_by_class = bump(report.compared_after_batch_pass_by_class, cls);
    end
    if storedAsV1
        report.sources_stored_as_v1 = report.sources_stored_as_v1 + 1;
        report.stored_as_v1_by_class = bump(report.stored_as_v1_by_class, cls);
    end
    if c.ok
        report.sources_ok = report.sources_ok + 1;
        if isfield(c, 'deferred') && ~isempty(c.deferred)
            report.deferred_to_second_pass.sources_ok = ...
                report.deferred_to_second_pass.sources_ok + 1;
        end
    else
        report.failures_total = report.failures_total + 1;
        report.failures_by_class = bump(report.failures_by_class, cls);
        for j = 1:numel(c.lost)
            key = [cls, char(9), char(c.lost(j).path)];
            if isKey(lostCounts, key)
                lostCounts(key) = lostCounts(key) + 1;
            else
                lostCounts(key) = 1;
            end
        end
        f = matlab.lang.makeValidName(cls);
        nThis = 0;
        if isfield(sampled, f); nThis = sampled.(f); end
        if numel(report.failures) < 200 && nThis < 5   % FAILURE_CAP, CLASS_CAP
            sampled.(f) = nThis + 1;
            lostPaths = {};
            if ~isempty(c.lost); lostPaths = {c.lost.path}; end
            report.failures(end+1) = struct('source_id', row.id, 'class_name', cls, ...
                'lost', {lostPaths}, 'lost_values', {lostValues(c.lost, 5)}, ...
                'invented', {c.invented}, 'unplaced', {c.unplaced}, ...
                'deferred', {deferredPaths(c)});
        end
    end
end
report.unattributed_documents = nnz(~attributed);
keys = sort(lostCounts.keys());
for j = 1:numel(keys)
    parts = strsplit(keys{j}, char(9));
    report.lost_by_class_path(end+1) = struct('class_name', parts{1}, ...
        'path', strjoin(parts(2:end), char(9)), 'count', lostCounts(keys{j}));
end
report.sources_without_row = nnz(~hasRow);
for k = find(~hasRow)
    cls = v1ClassName(bodies{k});
    report.without_row_by_class = bump(report.without_row_by_class, cls);
    report.without_row_ids_by_class = noteId(report.without_row_ids_by_class, ...
        cls, v1Id(bodies{k}), k);
end
accounted(~hasRow) = true;   % counted in sources_without_row
for k = find(~accounted)
    id = v1Id(bodies{k});
    if isempty(id); id = sprintf('<input %d>', k); end
    report.sources_unaccounted_ids{end+1} = id;
end
report.deferred_to_second_pass.sources_compared = report.sources_compared;
report.ok = report.sources_ok == report.sources_compared && report.ids_lost == 0 ...
    && report.sources_changed_by_batch_pass == 0 && report.sources_no_inverse == 0;
% sources_unaccounted, and [unaccounted source fails the run]: an error when
% it is above 0
report = did2.convert.roundtrip.closeSourceSum(report);
end

% ===================== helpers =========================================

function m = batchPassOutputs(result)
% v1 id -> {output_ids, context_ids} of each source a batch pass re-migrated
% (RESULT.batch_pass_outputs; did2.convert.epochMint's
% resolveDeferredPyraviews). A source recorded twice keeps its last record.
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isfield(result, 'batch_pass_outputs') || ~isstruct(result.batch_pass_outputs)
    return;
end
for k = 1:numel(result.batch_pass_outputs)
    r = result.batch_pass_outputs(k);
    if isempty(r.id); continue; end
    o = r.output_ids;
    if ischar(o); o = {o}; end
    c = r.context_ids;
    if ischar(c); c = {c}; end
    m(char(r.id)) = struct('output_ids', {reshape(o, 1, [])}, ...
        'context_ids', {reshape(c, 1, [])});
end
end

function id = v1Id(v1)
% the base.id a v1 body states ('' when none)
id = '';
if isstruct(v1) && ~isempty(did2.document.idOf(v1)) ...
        && (ischar(did2.document.idOf(v1)) || (isstring(did2.document.idOf(v1)) && isscalar(did2.document.idOf(v1))))
    id = char(did2.document.idOf(v1));
end
end

function c = v1ClassName(v1)
% the class a v1 body names ('<unknown>' when it names none)
c = '<unknown>';
if isstruct(v1) && isfield(v1, 'document_class') && isstruct(v1.document_class) ...
        && isfield(v1.document_class, 'class_name') && ~isempty(v1.document_class.class_name)
    c = char(v1.document_class.class_name);
end
end

function c = BATCH_PASS_INVERSES()
% the classes whose inverse reads, from the whole batch, what a batch pass did
% to their documents (AN INVERSE FOR A BATCH PASS, above)
c = {'element', ...   % the subject is on resolveEpochProbemap's observations; roundtrip.element
    'daqreader_mfdaq_epochdata_ingested', ...   % resolveEpochProbemap retires the archive
    'epochfiles_ingested'};   % resolveEpochProbemap retires it ([ingested epochs keep their source files])
end

function idx = locatedAfterPass(cls, v1, uidIndex)
%LOCATEDAFTERPASS The positions, in batch order, of the final documents a
%   batch pass made of a source NONE of whose own documents remains ([] when
%   none, or when the class has no such lookup). A
%   `daqreader_mfdaq_epochdata_ingested`: the opaque_body documents
%   resolveEpochProbemap built from its attached files, which hold its
%   location uids verbatim (UIDINDEX, bodyUidIndex), or the sampled_body
%   documents NDI-matlab's second pass made of them.
idx = [];
if ~strcmp(cls, 'daqreader_mfdaq_epochdata_ingested') || ~isstruct(v1) ...
        || ~isfield(v1, 'files') || ~isstruct(v1.files) || ~isfield(v1.files, 'file_info')
    return;
end
for u = fileUids(v1.files.file_info)
    if isKey(uidIndex, u{1})
        idx = [idx, uidIndex(u{1})]; %#ok<AGROW>
    end
end
idx = unique(idx);
end

function m = bodyUidIndex(finalBodies)
% location uid -> the positions of every final opaque_body or sampled_body
% whose file_info holds it (NDI-matlab's second pass turns pass 1's
% opaque_body documents into sampled_body documents, the files unchanged)
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(finalBodies)
    b = finalBodies{k};
    if ~any(strcmp(classNameOf(b), {'opaque_body', 'sampled_body'})) || ~isfield(b, 'files') ...
            || ~isstruct(b.files) || ~isfield(b.files, 'file_info')
        continue;
    end
    for u = fileUids(b.files.file_info)
        if isKey(m, u{1})
            m(u{1}) = [m(u{1}), k];
        else
            m(u{1}) = k;
        end
    end
end
end

function uids = fileUids(fileInfo)
% every location uid a files.file_info list holds, in order (1xN cellstr)
uids = {};
infos = fileInfo;
if isstruct(infos); infos = num2cell(reshape(infos, 1, [])); end
if ~iscell(infos); return; end
for i = 1:numel(infos)
    if ~isstruct(infos{i}) || ~isscalar(infos{i}) || ~isfield(infos{i}, 'locations')
        continue;
    end
    locs = infos{i}.locations;
    if isstruct(locs); locs = num2cell(reshape(locs, 1, [])); end
    if ~iscell(locs); continue; end
    for j = 1:numel(locs)
        if isstruct(locs{j}) && isscalar(locs{j}) && isfield(locs{j}, 'uid') ...
                && ~isempty(locs{j}.uid) && (ischar(locs{j}.uid) || isstring(locs{j}.uid))
            uids{end+1} = char(locs{j}.uid); %#ok<AGROW>
        end
    end
end
end

function d = noteDeferred(d, c, cls)
% count C's values deferred to the second pass (DEFERRED TO THE SECOND PASS)
if ~isfield(c, 'deferred') || isempty(c.deferred)
    return;
end
d.sources = d.sources + 1;
d.values = d.values + numel(c.deferred);
for k = 1:numel(c.deferred)
    p = c.deferred(k).path;
    j = find(strcmp({d.fields.class_name}, cls) & strcmp({d.fields.path}, p), 1);
    if isempty(j)
        d.fields(end+1) = struct('class_name', cls, 'path', p, 'sources', 1, ...
            'decision', c.deferred(k).why);
    else
        d.fields(j).sources = d.fields(j).sources + 1;
    end
end
end

function p = deferredPaths(c)
% the paths C deferred to the second pass (cellstr)
p = {};
if isfield(c, 'deferred') && ~isempty(c.deferred)
    p = {c.deferred.path};
end
end

function a = ACCEPTED_LOSSES()
%ACCEPTED_LOSSES The v1 values a decision lets go, as recorded exceptions to
%   the lossless rule ([lossless means round trip], [every v1 id survives]).
%   Each: NAME (how the report lists it), DECISION (the did-schema
%   did_v2_go_forward_class_audit.md tag), CLASSES (the v1 classes), PATHS
%   (the round-trip paths it covers; '(the v1 id)' for the source's own id in
%   the id check), ID (true when the source's v1 id itself may be gone: the id
%   is first checked, acceptedIdCheck) and WHEN (@(v1, docs, ctx) -> true when
%   the loss applies to this source; [] for always). LISTED (true: only for a
%   source RESULT.not_migrated lists, NOT MIGRATED BY A DECISION) is set
%   false on every entry but those that say otherwise, at the end. PATHSOF
%   (@(v1, docs, ctx) -> cellstr: more paths the loss covers for this
%   source, where they depend on the source, such as an entry of a list) is
%   [] on every entry but those that say otherwise.
a = struct('name', {}, 'decision', {}, 'classes', {}, 'paths', {}, 'id', {}, 'when', {});
% [v1 session document id not kept] (Decided by Jess Haley, 2026-11-03): the
% own base.id of a v1 `session` and of a v1 `dataset_remote` document is not
% kept; the session (dataset) entity keeps the session (dataset) id, as NDI's
% v2 writer does
a(end+1) = struct('name', 'v1 session document id', ...
    'decision', '[v1 session document id not kept] (Jess Haley, 2026-11-03)', ...
    'classes', {{'session', 'dataset_remote'}}, 'paths', {{'base.id'}}, ...
    'id', true, 'when', []);
% [dataset storage session date dropped] (Decided by Jess Haley, 2026-11-03):
% when a dataset's own v1 `session` document folds into the dataset entity
% ([dataset session reference]), its base.datestamp is not kept; the dataset
% entity keeps the dataset document's creation time. Experiment sessions keep
% their own: accepted only when the session's one document is a dataset entity
a(end+1) = struct('name', 'dataset storage session date', ...
    'decision', '[dataset storage session date dropped] (Jess Haley, 2026-11-03)', ...
    'classes', {{'session'}}, 'paths', {{'base.datestamp'}}, ...
    'id', false, 'when', @foldedIntoDataset);
% [clamp mode of unrecorded probe dropped] (Decided by Jess Haley, 2026-11-03):
% a patch, sharp or imaging element with no recording keeps its device kind
% and its v1 `element type` statement is not kept; did2.convert.
% resolveEpochProbemap drops it. Accepted only for such an element: its v1
% type is one of a device kind several types share, and its documents hold
% that kind and no `element type` statement
a(end+1) = struct('name', 'mode of a probe that never recorded', ...
    'decision', '[clamp mode of unrecorded probe dropped] (Jess Haley, 2026-11-03)', ...
    'classes', {{'element'}}, 'paths', {{'element.type'}}, ...
    'id', false, 'when', @unrecordedModeDropped);
% [unlinked device is not an element] (Decided by Jess Haley, 2026-11-11): a
% migrated v1 probe whose device no statement names as its `instrument_id`
% and no wiring (`connected to`, RO:0002170) names in the final batch is not
% an element ([element recognised by its links]). Since Decided by Jess Haley,
% 2026-11-30 [any instrument is a link], ANY statement naming it links it
% (an observation, a manipulation or a calculation, on an epoch or not), so
% this loss is left only for a device named by nothing; it still applies
% (PRED's `rayostim`, named by no statement). It keeps its device entity
% (type, subject link), and no "ndi element class" assertion is kept for it,
% so its v1 ndi_element_class is not rebuilt: a known difference from v1 (a
% probe with no epochs reads back as a device, not an element). Accepted only
% for such a device (unlinkedDevice). This batch is the one before
% NDI-matlab's second pass, which mints the recordings of an epoch with no
% ingested cache; a device that pass links is an element in NDI-matlab.
a(end+1) = struct('name', 'device with no links is not an element', ...
    'decision', '[unlinked device is not an element] (Jess Haley, 2026-11-11)', ...
    'classes', {{'element'}}, 'paths', {{'element.ndi_element_class'}}, ...
    'id', false, 'when', @unlinkedDevice);
% [jrclust settings-file name dropped] (Decided by Jess Haley, 2026-11-11,
% replacing [one-reading quick answers] Q5): the settings-file name a
% `jrclust_clusters` holds -- base.name, which NDI-matlab's writer
% (+ndi/+fun/+probe/+import/+jrclust/probe.m) sets from its `prmName` option,
% and the Soph vintage's ndi_document.name ('jrclust.prm'), which
% did2.convert.roundtrip.check compares as base.name ([ndi_document read as
% base]) -- is not carried: the document migrates to its decided shape, and
% the name is a recorded difference from v1, whatever its value
% (did2.convert.jrclustSettingsNameDropped; roundtrip.jrclust_clusters does
% not rebuild it)
a(end+1) = struct('name', 'jrclust settings file name', ...
    'decision', '[jrclust settings-file name dropped] (Jess Haley, 2026-11-11)', ...
    'classes', {{'jrclust_clusters'}}, 'paths', {{'base.name'}}, ...
    'id', false, 'when', []);
% [copyright round-trip losses] (Decided by Jess Haley, 2026-11-17) (1): a
% migrated v1 openMINDS `Copyright` ([copyright from another tool is
% emitted]) does not keep its openMINDS instance id; "its openMINDS instance
% id is an accepted loss". Accepted only for a Copyright that was emitted
% (its documents are the one schema:copyrightYear assertion that keeps its id,
% copyrightEmitted); any other openminds document's instance id is lost
a(end+1) = struct('name', 'openMINDS Copyright instance id', ...
    'decision', '[copyright round-trip losses] (Jess Haley, 2026-11-17)', ...
    'classes', {{'openminds'}}, 'paths', {{'openminds.openminds_id'}}, ...
    'id', false, 'when', @copyrightEmitted);
% [metadata editor id and datestamp not kept] (Decided by Jess Haley,
% 2026-11-19; VH-Lab/DID-matlab#505): "a `metadata_editor`'s own id and
% datestamp are an accepted loss, like the session id ([v1 session document id
% not kept]); its content is carried by the v2 documents it writes". The id
% is checked first (acceptedIdCheck: one a document names is lost); the
% datestamp is the shared dataset entity's creation time
% (did2.convert.roundtrip.metadata_editor)
a(end+1) = struct('name', 'metadata editor id and datestamp', ...
    'decision', '[metadata editor id and datestamp not kept] (Jess Haley, 2026-11-19)', ...
    'classes', {{'metadata_editor'}}, 'paths', {{'base.id', 'base.datestamp'}}, ...
    'id', true, 'when', []);
% [openMINDS minted ids are an accepted loss] (Decided by Jess Haley,
% 2026-11-19; Waltham-Data-Science/did-schema#212): "If these are just
% artifacts, accept the loss". A converted openminds_subject's per-document
% minted `<Type>/<uuid>` id (did2.convert.openmindsMintedId) is not kept.
% Accepted only when v1's id is such an id (mintedOpenmindsId)
a(end+1) = struct('name', 'openMINDS minted id', ...
    'decision', '[openMINDS minted ids are an accepted loss] (Jess Haley, 2026-11-19)', ...
    'classes', {{'openminds_subject'}}, 'paths', {{'openminds.openminds_id'}}, ...
    'id', false, 'when', @mintedOpenmindsId);
[a.listed] = deal(false);
[a.pathsOf] = deal([]);
% [removed file locations are an accepted loss] (Decided by Jess Haley,
% 2026-11-18): "when NDI's second pass rebuilds `channel_list.bin` or an
% `evmktx` events file exactly from v2 documents and removes it, the v1 epoch
% document's record of that file, its uid and its location in NDI's file
% store ... the removed file's v1 storage record is an accepted loss".
% Accepted only for the file_info entry of a file the rebuild says the second
% pass removed (removedFileLocations): channel_list.bin when the channel list
% is rebuilt from the documents, an evmktx file whose body is gone.
% [removed time segment locations are an accepted loss] (Decided by Jess
% Haley, 2026-11-19: "yes, accept the loss for the time segments too"):
% a removed evenly spaced time segment's (`ti_group<g>_seg.nbf_<m>`) v1
% storage record is an accepted loss as well, again only when the segment is
% removed (no time body remains and the documents rebuild it, R.time_segments)
a(end+1) = struct('name', 'removed archive file location', ...
    'decision', ['[removed file locations are an accepted loss] (Jess Haley, 2026-11-18); ' ...
        '[removed time segment locations are an accepted loss] (Jess Haley, 2026-11-19)'], ...
    'classes', {{'daqreader_mfdaq_epochdata_ingested'}}, 'paths', {{}}, ...
    'id', false, 'when', [], 'listed', false, 'pathsOf', @removedFileLocations);
% [orphaned response settings are an accepted loss] (Decided by Jess Haley,
% 2026-11-12): an orphaned stimulus_response_scalar_parameters_basic (referred
% to by no document) with an identical used twin in its session is not
% migrated; it is listed in known_v1_defects and its loss is accepted here.
% LISTED: only a source did2.convert.resolveResponseParameters recorded in
% RESULT.not_migrated; any other parameters document whose id is gone is lost
a(end+1) = struct('name', 'orphaned response settings', ...
    'decision', '[orphaned response settings are an accepted loss] (Jess Haley, 2026-11-12)', ...
    'classes', {{'stimulus_response_scalar_parameters_basic'}}, 'paths', {{'base.id'}}, ...
    'id', true, 'when', [], 'listed', true, 'pathsOf', []);
% [metadata editor graph compared with its form] (Decided by Jess Haley,
% 2026-11-20, amending [metadata editor form is the source]; did-schema
% did_v2_go_forward_class_audit.md): "(1) both present and matching: the
% graph's documents are dropped as derived"; "the round trip lists a dropped
% graph's ids as an accepted loss, since the form path mints its own". LISTED:
% only an openminds document did2.convert.resolveOpenmindsCitations recorded
% in RESULT.not_migrated; the graph's documents name each other, which the id
% check does not count against a document dropped with them (acceptedIdCheck)
a(end+1) = struct('name', 'openMINDS graph derived from its form', ...
    'decision', '[metadata editor graph compared with its form] (Jess Haley, 2026-11-20)', ...
    'classes', {{'openminds'}}, 'paths', {{'base.id'}}, ...
    'id', true, 'when', [], 'listed', true, 'pathsOf', []);
[a.ignoreReferrers] = deal({});
% [rig v1 ids by own file; syncgraph rebuilt] (2) (did-schema
% did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11): "a v1
% `syncgraph` keeps no id under [a rebuilt document may lose its id]: its rule
% list is rebuilt as the session's rig relations, its class name is not stored
% (T22), and the per-epoch `clock_alignment` documents point at their rig
% relation ..., so nothing in v2 references it". LISTED: only a syncgraph
% did2.convert.resolveClockAlignment recorded in RESULT.not_migrated (once
% rigs are stated). The v1 syncrule_mappings that name it by syncgraph_id do
% not count against it (IGNOREREFERRERS): their clock alignments point at
% their device relation instead, and their rebuilt syncgraph_id is the
% accepted loss below.
a(end+1) = struct('name', 'sync graph rebuilt as device relations', ...
    'decision', '[rig v1 ids by own file; syncgraph rebuilt] (Jess Haley, 2026-12-11)', ...
    'classes', {{'syncgraph'}}, 'paths', {{'base.id'}}, ...
    'id', true, 'when', [], 'listed', true, 'pathsOf', [], ...
    'ignoreReferrers', {{'syncrule_mapping'}});
a(end+1) = struct('name', 'clock mapping sync graph', ...
    'decision', '[rig v1 ids by own file; syncgraph rebuilt] (Jess Haley, 2026-12-11)', ...
    'classes', {{'syncrule_mapping'}}, 'paths', {{}}, ...
    'id', false, 'when', @alignmentNamesDevices, 'listed', false, ...
    'pathsOf', @syncgraphEdgePath, 'ignoreReferrers', {{}});
% [a clock fact has one home] (VH-Lab/DID-matlab#707; did-schema
% did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-19): "A
% shared-recording-file alignment between two devices is stated once, by the
% "temporally aligned with" relation and its method term (identical clocks
% follow from the method's meaning); migration writes no `clock_alignment`
% for it." Its v1 syncrule_mapping is rebuilt from that relation, so its id
% goes under [a rebuilt document may lose its id] (Jess Haley, 2026-10-27)
% once the id check finds nothing naming it. LISTED: only a mapping
% did2.convert.resolveClockAlignment recorded in RESULT.not_migrated.
a(end+1) = struct('name', 'clock fact stated by its shared file relation', ...
    'decision', '[a clock fact has one home] (Jess Haley, 2026-12-19)', ...
    'classes', {{'syncrule_mapping'}}, 'paths', {{'base.id'}}, ...
    'id', true, 'when', [], 'listed', true, 'pathsOf', [], ...
    'ignoreReferrers', {{}});
% [a measured alignment is stored in one direction] (VH-Lab/DID-matlab#707;
% Jess Haley, 2026-12-19): "the reverse is not migrated and its v1 id is an
% accepted loss under [a rebuilt document may lose its id]; NDI inverts when
% it needs the other direction". LISTED: only a mapping
% did2.convert.resolveClockAlignment recorded under this decision.
a(end+1) = struct('name', 'reverse of a measured clock alignment', ...
    'decision', '[a measured alignment is stored in one direction] (Jess Haley, 2026-12-19)', ...
    'classes', {{'syncrule_mapping'}}, 'paths', {{'base.id'}}, ...
    'id', true, 'when', [], 'listed', true, 'pathsOf', [], ...
    'ignoreReferrers', {{}});
% [PRED rigs settled] (1) (Jess Haley, 2026-12-11): the v1 `RayoLabStims`
% metadata reader, "which reads nothing from disk and returns
% `struct('stimid', 1)`, keeps no id under [a rebuilt document may lose its
% id]". LISTED: only one did2.convert.resolveClockAlignment recorded in
% RESULT.not_migrated; its v1 daqsystem's daqmetadatareader_id names it, and
% the daqsystem became its device, which names none.
a(end+1) = struct('name', 'Rayo lab stimulus metadata reader', ...
    'decision', '[PRED rigs settled] (Jess Haley, 2026-12-11)', ...
    'classes', {{'daqmetadatareader'}}, 'paths', {{'base.id'}}, ...
    'id', true, 'when', [], 'listed', true, 'pathsOf', [], ...
    'ignoreReferrers', {{'daqsystem'}});
% [tenets T21 and T22] (Jess Haley, 2026-12-11), T22 "A document never stores
% a code class name": once rigs are stated ([DAQ setup is statements about the
% rig], [clock alignment setup is statements about the rigs]) NDI chooses its
% daq system, reader, navigator and sync rule classes in code, so the v1
% class names a stated rig's documents held, and the class a sync mapping
% endpoint named, are not stored and the round trip rebuilds them empty: a
% decided loss, not a failure (rigs are always stated: the configuration
% shape is gone, 2026-12-15 [configuration shape removed]). The navigator's probe-map class
% (`epochprobemap_class`), the metadata reader's class and the NDR reader's
% class are such names too: [DAQ setup is statements about the rig] (Jess
% Haley, 2026-12-10) "stores no class name as data" and supersedes [probe map
% class name]'s field, and the rig's probe-map and stimulus files are known
% by their format terms ([rig output file format assertions]).
a(end+1) = struct('name', 'class name not stored (T22)', ...
    'decision', '[tenets T21 and T22] (Jess Haley, 2026-12-11)', ...
    'classes', {{'daqsystem', 'daqreader', 'daqreader_ndr', 'filenavigator', 'syncrule', ...
        'syncrule_mapping', 'daqmetadatareader'}}, ...
    'paths', {{'daqsystem.ndi_daqsystem_class', 'daqreader.ndi_daqreader_class', ...
        'filenavigator.ndi_filenavigator_class', 'syncrule.ndi_syncrule_class', ...
        'syncrule_mapping.epochnode_a.objectclass', 'syncrule_mapping.epochnode_b.objectclass', ...
        'filenavigator.epochprobemap_class', 'daqmetadatareader.ndi_daqmetadatareader_class', ...
        'daqreader_ndr.ndi_daqreader_ndr_class'}}, ...
    'id', false, 'when', [], 'listed', false, 'pathsOf', [], ...
    'ignoreReferrers', {{}});
% [one defined file pattern syntax] (Jess Haley, 2026-12-11): "v2 stores a
% rig's file name patterns in one defined syntax, not v1's MATLAB-dialect
% strings. Migration translates every v1 pattern into it, and a corpus run
% fails if a translated pattern selects a different file set than v1 did";
% [epochs are equal stems] (Jess Haley, 2026-12-11): the check covers v1's
% epochs too. So a navigator's and a metadata reader's v1 pattern strings are
% not kept, and the round trip rebuilds them empty: a decided loss, whose
% proof is the corpus check (did2.unittest.helpers.rigFilePatternCheck, which
% fails the corpus). Accepted only while the source's documents state a
% translated pattern (patternStated: its epoch
% file format assertion holds a "Regular expression", EDAM:data_1352,
% condition).
a(end+1) = struct('name', 'v1 file pattern spelling', ...
    'decision', ['[one defined file pattern syntax] (Jess Haley, 2026-12-11); ' ...
        '[epochs are equal stems] (Jess Haley, 2026-12-11)'], ...
    'classes', {{'filenavigator', 'daqmetadatareader'}}, ...
    'paths', {{'filenavigator.fileparameters', 'filenavigator.epochprobemap_fileparameters', ...
        'daqmetadatareader.tab_separated_file_parameter'}}, ...
    'id', false, 'when', @patternStated, 'listed', false, 'pathsOf', [], ...
    'ignoreReferrers', {{}});
% [a clock mapping points at its own device pair] (Jess Haley, 2026-12-12):
% "a migrated clock alignment's `device_alignment_id` points at the
% "temporally aligned with" relation of the two devices it actually relates,
% chosen by that device pair; the v1 `syncrule_id` only breaks a tie". B's
% v1 mappings all name the filefind rule (vhintan and vhvis_spike2) while
% relating vhspike2 and vhvis_spike2, so the rebuilt syncrule_id is the id of
% the relation the alignment names, not v1's rule's. Accepted only when the
% relation that keeps v1's rule id relates another device pair than the one
% the alignment names (syncruleOfAnotherPair); a different id on the same
% pair is still lost.
a(end+1) = struct('name', 'clock mapping rule of another device pair', ...
    'decision', '[a clock mapping points at its own device pair] (Jess Haley, 2026-12-12)', ...
    'classes', {{'syncrule_mapping'}}, 'paths', {{}}, ...
    'id', false, 'when', [], 'listed', false, ...
    'pathsOf', @syncruleOfAnotherPair, 'ignoreReferrers', {{}});
% [PRED rigs settled] (1) (Jess Haley, 2026-12-11): the v1 `RayoLabStims`
% metadata reader "keeps no id" (the 'Rayo lab stimulus metadata reader'
% entry above). Its v1 daqsystem's daqmetadatareader_id_<n> edge names that
% id, and the daqsystem's device, which names none, rebuilds no such edge:
% the same decided loss, seen from the daqsystem. Accepted only for an edge
% whose id RESULT.not_migrated lists and the batch does not hold
% (releasedMetadataReaderEdges).
a(end+1) = struct('name', 'edge to a released metadata reader', ...
    'decision', '[PRED rigs settled] (Jess Haley, 2026-12-11)', ...
    'classes', {{'daqsystem'}}, 'paths', {{}}, ...
    'id', false, 'when', [], 'listed', false, ...
    'pathsOf', @releasedMetadataReaderEdges, 'ignoreReferrers', {{}});
% [reader nickname spelling not kept] (Jess Haley, 2026-12-10): "which of a
% reader's equivalent nicknames a v1 `daqreader_ndr.ndr_reader_string` used is
% not kept: the migration states the reader by what the nickname means, and
% the round trip restores a canonical nickname; the spelling is a recorded
% accepted loss, not a failure". Accepted only when the v1 nickname and the
% rebuilt one name the same NDR reader (sameNdrReader).
a(end+1) = struct('name', 'reader nickname spelling', ...
    'decision', '[reader nickname spelling not kept] (Jess Haley, 2026-12-10)', ...
    'classes', {{'daqreader_ndr'}}, 'paths', {{'daqreader_ndr.ndr_reader_string'}}, ...
    'id', false, 'when', @sameNdrReader, 'listed', false, 'pathsOf', [], ...
    'ignoreReferrers', {{}});
end

function tf = patternStated(~, docs, ~)
% one of DOCS is an epoch file format assertion holding a translated pattern
% ("Regular expression", EDAM:data_1352, condition)
tf = false;
for k = 1:numel(docs)
    if strcmp(classNameOf(docs{k}), 'assertion')
        txt = '';
        try
            txt = jsonencode(docs{k});
        catch
        end
        if contains(txt, 'EMPTY:0000548') && contains(txt, 'EDAM:data_1352')
            tf = true;
            return;
        end
    end
end
end

function tf = alignmentNamesDevices(~, docs, ~)
% the clock alignment points at a device relation (`device_alignment_id`),
% not at a policy: once rigs are stated
tf = false;
for k = 1:numel(docs)
    if strcmp(classNameOf(docs{k}), 'clock_alignment') ...
            && ~isempty(edgeIds(docs{k}, 'device_alignment_id'))
        tf = true;
        return;
    end
end
end

function paths = syncgraphEdgePath(v1, ~, ~)
% the leaf path of a v1 mapping's syncgraph_id
paths = {};
if ~isstruct(v1) || ~isfield(v1, 'depends_on') || ~isstruct(v1.depends_on)
    return;
end
for k = 1:numel(v1.depends_on)
    if isfield(v1.depends_on(k), 'name') && strcmp(char(v1.depends_on(k).name), 'syncgraph_id')
        paths{end+1} = sprintf('depends_on(%d).value', k); %#ok<AGROW>
    end
end
end

function paths = syncruleOfAnotherPair(v1, docs, ctx)
% the leaf path of a v1 mapping's syncrule_id when the clock alignment in DOCS
% names (`device_alignment_id`) a relation whose device pair differs from the
% pair of the relation that keeps v1's rule id ([a clock mapping points at its
% own device pair]); {} when either relation is not in CTX, or they are one
% relation, or they relate the same pair
paths = {};
if isempty(ctx) || ~isstruct(v1) || ~isfield(v1, 'depends_on') || ~isstruct(v1.depends_on)
    return;
end
k = 0;
for j = 1:numel(v1.depends_on)
    if isfield(v1.depends_on(j), 'name') && strcmp(char(v1.depends_on(j).name), 'syncrule_id')
        k = j;
        break;
    end
end
if k == 0
    return;
end
ruleId = char(v1.depends_on(k).value);
own = '';
for j = 1:numel(docs)
    if strcmp(classNameOf(docs{j}), 'clock_alignment')
        ids = edgeIds(docs{j}, 'device_alignment_id');
        if ~isempty(ids); own = ids{1}; end
        break;
    end
end
if isempty(ruleId) || isempty(own) || strcmp(own, ruleId)
    return;
end
relOwn = ctxDoc(ctx, own);
relRule = ctxDoc(ctx, ruleId);
if isempty(relOwn) || isempty(relRule)
    return;
end
pairOwn = sort([edgeIds(relOwn, 'child_id'), edgeIds(relOwn, 'parent_id')]);
pairRule = sort([edgeIds(relRule, 'child_id'), edgeIds(relRule, 'parent_id')]);
if numel(pairOwn) ~= 2 || numel(pairRule) ~= 2 || isequal(pairOwn, pairRule)
    return;
end
paths = {sprintf('depends_on(%d).value', k)};
end

function paths = releasedMetadataReaderEdges(v1, ~, ctx)
% the leaf paths (name and value) of V1's daqmetadatareader_id* edges whose id
% RESULT.not_migrated lists (CTX.not_migrated, set by wholeBatch) and the
% batch does not hold ([PRED rigs settled] (1))
paths = {};
if isempty(ctx) || ~isfield(ctx, 'not_migrated') || ~isstruct(v1) ...
        || ~isfield(v1, 'depends_on') || ~isstruct(v1.depends_on)
    return;
end
for j = 1:numel(v1.depends_on)
    if ~isfield(v1.depends_on(j), 'name') || ~startsWith(char(v1.depends_on(j).name), 'daqmetadatareader_id')
        continue;
    end
    id = char(v1.depends_on(j).value);
    if ~isempty(id) && isKey(ctx.not_migrated, id) && isempty(ctxDoc(ctx, id))
        paths = [paths, {sprintf('depends_on(%d).name', j), sprintf('depends_on(%d).value', j)}]; %#ok<AGROW>
    end
end
end

function tf = sameNdrReader(v1, docs, ~)
% V1's ndr_reader_string and the canonical nickname the round trip restores
% (roundtrip.daqreader_ndr) name one NDR reader: NDR-matlab maps `intan`,
% `RHD` and `intanRHD` to ndr.reader.intan_rhd, and `tif`, `tiff`,
% `multipagetiff`, `tiffstack` to ndr.reader.tiffstack ([reader nickname
% spelling not kept], Jess Haley, 2026-12-10)
tf = false;
if ~isstruct(v1) || ~isfield(v1, 'daqreader_ndr') || ~isfield(v1.daqreader_ndr, 'ndr_reader_string')
    return;
end
groups = {{'intan', 'rhd', 'intanrhd'}, {'tif', 'tiff', 'multipagetiff', 'tiffstack'}};
nick = lower(char(v1.daqreader_ndr.ndr_reader_string));
for g = 1:numel(groups)
    if any(strcmp(nick, groups{g}))
        txt = '';
        try
            txt = jsonencode(docs);
        catch
        end
        tf = ~isempty(txt) && ((g == 1 && contains(txt, 'EMPTY:0000549')) || ...
            (g == 2 && contains(txt, 'EDAM:format_3591')));
        return;
    end
end
end

function paths = removedFileLocations(v1, docs, ctx)
% the leaf paths of V1's files.file_info entries ([removed file locations are
% an accepted loss]) whose file NDI-matlab's second pass removed after
% rebuilding it from the v2 documents: `channel_list.bin` when
% did2.convert.roundtrip.ingestedArchiveFiles rebuilds the channel list
% (state 'rebuilt': no body of it remains, and the converted groups and
% unpacked channels give its rows), an `evmktx_group<g>_seg.nbf_<m>` whose
% events are rebuilt from the unpacked channels and whose body is gone
% (carried false), and ([removed time segment locations are an accepted
% loss]) a `ti_group<g>_seg.nbf_<m>` the rebuild lists in R.time_segments
% (no time body remains: the evenly spaced time is the groups' covariate).
% Only the entry's `locations` (uid, location, ...); its name is still
% compared
paths = {};
if isempty(ctx) || ~isstruct(v1) || ~isfield(v1, 'files') || ~isstruct(v1.files) ...
        || ~isfield(v1.files, 'file_info') || ~isstruct(v1.files.file_info)
    return;
end
R = did2.convert.roundtrip.ingestedArchiveFiles(docs, ctx);
removed = {};
if strcmp(R.channel_list_state, 'rebuilt'); removed{end+1} = 'channel_list.bin'; end
for e = 1:numel(R.evmktx)
    if ~R.evmktx(e).carried; removed{end+1} = R.evmktx(e).name; end %#ok<AGROW>
end
removed = [removed, reshape(R.time_segments, 1, [])];
if isempty(removed); return; end
fi = v1.files.file_info;
leaves = flattenLeaves(struct('files', struct('file_info', fi)));
for k = 1:numel(fi)
    if ~isfield(fi(k), 'name') || ~any(strcmp(char(fi(k).name), removed))
        continue;
    end
    if isscalar(fi)
        stem = 'files.file_info.locations';
    else
        stem = sprintf('files.file_info(%d).locations', k);
    end
    for j = 1:numel(leaves)
        p = leaves(j).path;
        if strcmp(p, stem) || startsWith(p, [stem '.']) || startsWith(p, [stem '('])
            paths{end+1} = p; %#ok<AGROW>
        end
    end
end
end

function tf = mintedOpenmindsId(v1, ~, ~)
% V1's openminds_id is a per-document minted id of its own openMINDS type
tf = false;
if ~isstruct(v1) || ~isfield(v1, 'openminds') || ~isstruct(v1.openminds) ...
        || ~isfield(v1.openminds, 'openminds_id') || ~isfield(v1.openminds, 'openminds_type')
    return;
end
tf = did2.convert.openmindsMintedId(v1.openminds.openminds_id, v1.openminds.openminds_type);
end

function tf = copyrightEmitted(~, docs, ~)
% DOCS is the one schema:copyrightYear assertion
% did2.convert.resolveOpenmindsCitations writes for a Copyright
tf = false;
if ~isscalar(docs) || ~strcmp(classNameOf(docs{1}), 'assertion')
    return;
end
[node, ~] = termParts(getIn(did2.document.blockOf(docs{1}, 'statement'), 'variable'));
tf = sameCurie(node, 'schema:copyrightYear');
end

function d = listedDecision(ctx, id)
% the decision RESULT.not_migrated lists ID under ('' when none)
d = '';
if isstruct(ctx) && isfield(ctx, 'not_migrated_decision') && isKey(ctx.not_migrated_decision, id)
    d = ctx.not_migrated_decision(id);
end
end

function m = notMigratedDecisions(result)
% v1 id -> the decision RESULT.not_migrated lists it under ('' when the row
% names none)
m = containers.Map('KeyType', 'char', 'ValueType', 'char');
if ~isfield(result, 'not_migrated') || ~isstruct(result.not_migrated)
    return;
end
for k = 1:numel(result.not_migrated)
    r = result.not_migrated(k);
    if ~isfield(r, 'id') || isempty(r.id)
        continue;
    end
    d = '';
    if isfield(r, 'decision') && ~isempty(r.decision)
        d = char(r.decision);
    end
    m(char(r.id)) = d;
end
end

function m = notMigratedIds(result)
% v1 id -> true for each source RESULT.not_migrated lists (NOT MIGRATED BY A
% DECISION)
m = containers.Map('KeyType', 'char', 'ValueType', 'logical');
if ~isfield(result, 'not_migrated') || ~isstruct(result.not_migrated)
    return;
end
for k = 1:numel(result.not_migrated)
    id = result.not_migrated(k).id;
    if ischar(id) || (isstring(id) && isscalar(id))
        if ~isempty(char(id)); m(char(id)) = true; end
    end
end
end

function tf = unlinkedDevice(v1, docs, ctx)
% DOCS' entity is a `device` (by node), CTX holds no statement naming it as
% instrument, no `connected to` wiring of it and no carried v1 document
% naming it (deviceLinks, [any instrument is a link], [a carried v1 document
% naming a device is a link]), and its documents keep
% no "ndi element class" assertion (one that is kept wins: [assertion wins
% while written])
tf = false;
if isempty(ctx) || ~isstruct(v1) || isempty(did2.document.idOf(v1))
    return;
end
id = char(did2.document.idOf(v1));
isDevice = false;
for k = 1:numel(docs)
    b = docs{k};
    if isEntityOfType(b, 'device') && strcmp(idOf(b), id)
        isDevice = true;
    elseif strcmp(classNameOf(b), 'assertion')
        % the class variable by node, EMPTY:0000401 "software class"
        % ([variable terms batch 1], Jess Haley, 2026-11-19), or, migrated
        % before that decision, by the label 'ndi element class'
        [vnode, variable] = termParts(getIn(did2.document.blockOf(b, 'statement'), 'variable'));
        if strcmpi(strtrim(char(vnode)), 'EMPTY:0000401') || ...
                (isempty(strtrim(char(vnode))) && strcmpi(variable, 'ndi element class'))
            return;
        end
    end
end
tf = isDevice && isempty(deviceLinks(ctx, id));
end

function tf = foldedIntoDataset(~, docs, ~)
% the session's one final document is the dataset entity (a dataset's own
% session, roundtrip.session)
tf = isscalar(docs) && isEntityOfType(docs{1}, 'dataset');
end

function tf = unrecordedModeDropped(v1, docs, ctx)
% V1's element.type is a type of a shared device kind, DOCS state that kind
% and no `element type`, and no observation in CTX names the element as its
% instrument: the probe never recorded. A RECORDED probe whose statement was
% dropped ([recording mode terms]) rebuilds its word from its observations'
% modes, so a difference there is a failure, not this accepted loss.
tf = false;
if ~isempty(ctx) && ~isempty(did2.document.idOf(v1))
    id = char(did2.document.idOf(v1));
    for k = ctxReferrers(ctx, id)
        b = ctx.docs{k};
        if strcmp(classNameOf(b), 'observation') && any(strcmp(edgeIds(b, 'instrument_id'), id))
            return;
        end
    end
end
if ~isstruct(v1) || ~isfield(v1, 'element') || ~isstruct(v1.element) ...
        || ~isfield(v1.element, 'type')
    return;
end
type = strtrim(char(v1.element.type));
kind = did2.convert.elementDeviceKind(type);
if isempty(kind) || ~isempty(did2.convert.elementTypeOfKind(kind.node))
    return;
end
hasKind = false;
for k = 1:numel(docs)
    b = docs{k};
    st = did2.document.blockOf(b, 'statement');   % either layout (did-schema #414)
    if isempty(st) || ~isfield(st, 'variable') || ~isstruct(st.variable)
        continue;
    end
    v = lower(char(st.variable.name));
    if strcmp(v, 'element type')
        return;
    end
    if strcmp(v, 'equipment type') && ~isempty(did2.document.blockOf(b, 'term'))
        % the term cell, read through valueCellIn on the flat document ([no
        % kind value alias], Jess Haley, 2026-12-03); a nested `term.value`
        % is not read ([no nested v2; layout switch is temporary],
        % did-schema#556)
        c = [];
        if ~isfield(b, 'base') && isfield(b, 'id')
            c = did2.schema.cache.shared().valueCellIn(b);
        end
        if isstruct(c) && isfield(c, 'node') && strcmp(char(c.node), char(kind.node))
            hasKind = true;
        end
    end
end
tf = hasKind;
end

function a = acceptedIdLoss(accepted, cls, listed, decision)
% the accepted loss that lets a source of class CLS lose its own v1 id ([] if
% none); one marked LISTED only when the source is (LISTED true). DECISION,
% when given, is the decision RESULT.not_migrated lists the source under: a
% listed loss of that decision is taken first (two decisions list sources
% of one class: [a clock fact has one home], [a measured alignment is
% stored in one direction])
a = [];
if nargin > 3 && listed && ~isempty(decision)
    for k = 1:numel(accepted)
        if accepted(k).listed && accepted(k).id && any(strcmp(accepted(k).classes, cls)) ...
                && strcmp(accepted(k).decision, decision)
            a = accepted(k);
            return;
        end
    end
end
for k = 1:numel(accepted)
    if accepted(k).listed && ~listed
        continue;
    end
    if accepted(k).id && any(strcmp(accepted(k).classes, cls))
        a = accepted(k);
        return;
    end
end
end

function report = noteAccepted(report, a, sourceId, cls, path)
report.accepted_losses_total = report.accepted_losses_total + 1;
report.accepted_losses_by_name = bump(report.accepted_losses_by_name, a.name);
report.accepted_losses(end+1) = struct('name', a.name, 'decision', a.decision, ...
    'source_id', sourceId, 'class_name', cls, 'path', path);
end

function [c, report] = takeAcceptedLosses(c, report, accepted, sourceId, cls, v1, docs, ctx, idReferenced, listed)
% move the lost fields an accepted loss covers out of C.lost into the report's
% accepted list, and recompute C.ok
if isempty(c.lost)
    return;
end
keep = true(1, numel(c.lost));
for k = 1:numel(accepted)
    a = accepted(k);
    if ~any(strcmp(a.classes, cls)) || (a.listed && ~listed)
        continue;
    end
    if a.id && isKey(idReferenced, sourceId)
        continue;   % a referenced id is not accepted (acceptedIdCheck)
    end
    if ~isempty(a.when) && ~a.when(v1, docs, ctx)
        continue;
    end
    covered = a.paths;
    if ~isempty(a.pathsOf)
        covered = [covered, a.pathsOf(v1, docs, ctx)]; %#ok<AGROW>
    end
    for j = find(keep)
        if any(strcmp(c.lost(j).path, covered))
            keep(j) = false;
            if a.id && strcmp(c.lost(j).path, 'base.id') && ~isempty(report.accepted_losses) ...
                    && strcmp(report.accepted_losses(end).source_id, sourceId) ...
                    && strcmp(report.accepted_losses(end).name, a.name)
                continue;   % the same value the id check listed: once
            end
            report = noteAccepted(report, a, sourceId, cls, c.lost(j).path);
        end
    end
end
c.lost = c.lost(keep);
c.ok = isempty(c.lost) && isempty(c.invented) && isempty(c.unplaced);
end

function [check, referenced] = acceptedIdCheck(bodies, rows, accepted, ctx, notMigrated)
%ACCEPTEDIDCHECK Before an accepted loss lets a v1 id go, check that nothing
%   points at it: no other v1 document names it, by a depends_on value or as
%   any value anywhere in the document (its JSON text holds the id), and no
%   final document references it. REFERENCED maps each id that something
%   names to true; CHECK reports the denominator and every hit.
referenced = containers.Map('KeyType', 'char', 'ValueType', 'logical');
check = struct('documents_scanned', 0, 'ids_checked', 0, 'ids_referenced', 0, ...
    'referenced', struct('id', {}, 'class_name', {}, 'by_id', {}, 'by_class', {}, 'field', {}));
ids = {};
classes = {};
owners = [];
losses = {};
ignores = {};
for r = 1:numel(rows)
    row = rows(r);
    if row.input_index < 1 || row.input_index > numel(bodies)
        continue;
    end
    v1 = bodies{row.input_index};
    cls = row.class_name;
    if isempty(cls); cls = v1ClassName(v1); end
    id = v1Id(v1);
    if isempty(id) || isempty(acceptedIdLoss(accepted, cls, isKey(notMigrated, id), ...
            listedDecision(ctx, id)))
        continue;
    end
    ids{end+1} = id; %#ok<AGROW>
    classes{end+1} = cls; %#ok<AGROW>
    owners(end+1) = row.input_index; %#ok<AGROW>
    a = acceptedIdLoss(accepted, cls, isKey(notMigrated, id), listedDecision(ctx, id));
    if a.listed; losses{end+1} = a.name; else; losses{end+1} = ''; end %#ok<AGROW>
    ignores{end+1} = a.ignoreReferrers; %#ok<AGROW>
end
check.ids_checked = numel(ids);
if isempty(ids)
    check.documents_scanned = numel(bodies);
    return;
end
for k = 1:numel(bodies)
    check.documents_scanned = check.documents_scanned + 1;
    try
        txt = jsonencode(bodies{k});
    catch
        txt = '';
    end
    % a document not migrated by the same LISTED loss is dropped with the id
    % it names ([metadata editor graph compared with its form]: a dropped
    % graph's documents name each other), so it does not count against it
    kLoss = '';
    kClass = v1ClassName(bodies{k});
    kId = v1Id(bodies{k});
    if ~isempty(kId) && isKey(notMigrated, kId)
        ka = acceptedIdLoss(accepted, v1ClassName(bodies{k}), true);
        if ~isempty(ka) && ka.listed; kLoss = ka.name; end
    end
    for i = 1:numel(ids)
        if owners(i) == k || ~contains(txt, ids{i})
            continue;
        end
        if ~isempty(kLoss) && strcmp(kLoss, losses{i})
            continue;
        end
        if any(strcmp(kClass, ignores{i}))
            continue;   % a referrer whose reference a decision drops (ignoreReferrers)
        end
        referenced(ids{i}) = true;
        check.referenced(end+1) = struct('id', ids{i}, 'class_name', classes{i}, ...
            'by_id', v1Id(bodies{k}), 'by_class', v1ClassName(bodies{k}), ...
            'field', fieldNaming(bodies{k}, ids{i}, ''));
    end
end
for i = 1:numel(ids)
    hits = ctxReferrers(ctx, ids{i});
    if ~isempty(hits)
        referenced(ids{i}) = true;
        check.referenced(end+1) = struct('id', ids{i}, 'class_name', classes{i}, ...
            'by_id', idOf(ctx.docs{hits(1)}), 'by_class', '<final batch>', 'field', '');
    end
end
check.ids_referenced = double(referenced.Count);
end

function p = fieldNaming(v, id, path)
% the first path under V whose text value holds ID ('' when none is found)
p = '';
if ischar(v) || (isstring(v) && isscalar(v))
    if contains(char(v), id); p = path; end
elseif isstruct(v)
    for e = 1:numel(v)
        fns = fieldnames(v);
        for f = 1:numel(fns)
            sub = path;
            if numel(v) > 1; sub = sprintf('%s(%d)', sub, e); end
            if isempty(sub); sub = fns{f}; else; sub = [sub '.' fns{f}]; end %#ok<AGROW>
            p = fieldNaming(v(e).(fns{f}), id, sub);
            if ~isempty(p); return; end
        end
    end
elseif iscell(v)
    for e = 1:numel(v)
        p = fieldNaming(v{e}, id, sprintf('%s{%d}', path, e));
        if ~isempty(p); return; end
    end
end
end

function c = RELEASED_ID_CLASSES()
% the v1 classes a decision lets lose their id when nothing references it
% ([a rebuilt document may lose its id], Jess Haley, 2026-10-27, amending
% [every v1 id survives]):
%   dataset_session_info  the decision's own example: rebuilt from the
%                         memberships, it writes no v2 document
%   daqreader_mfdaq_epochdata_ingested  [segment length is the time chunk]
%                         (Jess Haley, 2026-10-29): "The v1 archive document
%                         is not kept: its id goes under [a rebuilt document
%                         may lose its id] unless something links to it"
%                         (did2.convert.resolveEpochProbemap retires it only
%                         then)
%   epochfiles_ingested  Proposed (not decided): [a rebuilt document may
%                         lose its id] applied to it. Since [ingested epochs
%                         keep their source files] (Jess Haley, 2026-12-29)
%                         resolveEpochProbemap writes no ingestion_manifest
%                         (the document that held this id until then); a
%                         retired one is rebuilt from its epoch, its rows'
%                         statements and wirings, and the by-location bodies
%                         of its files (roundtrip.epochfiles_ingested, THE
%                         RETIRED SOURCE). One kept whole keeps its id.
c = {'dataset_session_info', 'daqreader_mfdaq_epochdata_ingested', 'epochfiles_ingested'};
end

function m = retiredEpochFiles(result)
% v1 id -> {output_ids, context_ids} of each epochfiles_ingested
% did2.convert.resolveEpochProbemap retired (its RESULT.batch_pass_outputs
% rows, pass 'did2.convert.resolveEpochProbemap'; retireDecision)
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isfield(result, 'batch_pass_outputs') || ~isstruct(result.batch_pass_outputs)
    return;
end
for k = 1:numel(result.batch_pass_outputs)
    r = result.batch_pass_outputs(k);
    if isempty(r.id) || ~strcmp(char(r.pass), 'did2.convert.resolveEpochProbemap')
        continue;
    end
    o = r.output_ids;
    if ischar(o); o = {o}; end
    c = r.context_ids;
    if ischar(c); c = {c}; end
    m(char(r.id)) = struct('output_ids', {reshape(o, 1, [])}, ...
        'context_ids', {reshape(c, 1, [])});
end
end

function ctx = withRetiredManifests(ctx, retired, finalIds, finalBodies)
% CTX with, for each retired epochfiles_ingested, the manifest it would have
% been (private/retiredManifest) appended to ctx.docs and indexed by its edges
% in ctx.referrers, as batchContext indexes a stored document. Not added to
% ctx.byId (it has no id) and never written anywhere.
ids = retired.keys;
for i = 1:numel(ids)
    rec = retired(ids{i});
    [inBatch, at] = ismember([rec.output_ids, rec.context_ids], finalIds);
    [m, ~, ~, ~] = retiredManifest(finalBodies(at(inBatch)));
    if isempty(m); continue; end
    ctx.docs{end+1} = m;
    pos = numel(ctx.docs);
    for e = {'acquisition_system_id', 'epoch_id'}
        for t = edgeIds(m, e{1})
            if isKey(ctx.referrers, t{1})
                ctx.referrers(t{1}) = [ctx.referrers(t{1}), pos];
            else
                ctx.referrers(t{1}) = pos;
            end
        end
    end
end
end

function reloadBatchIndexes(bodies)
%RELOADBATCHINDEXES Index the WHOLE v1 batch again for the inverses that read
%   it: did2.convert.elementSubjects (roundtrip.element rebuilds a sorted
%   unit's subject_id from its probe's, [unit direct and subject rebuild from
%   the probe]), did2.convert.stimulusPresentationSpecs (roundtrip.hartley_calc
%   rebuilds stimulus_properties from the presentation, [hartley leftovers
%   checked]) and did2.convert.tuningBatchIndex (did2.convert.inputEdgeNames
%   and did2.convert.tuningStimids, read by the tuning and response inverses,
%   [input names rebuild from the input class], [tuning stimids rebuild]).
%
%   WHY. did2.convert.v1_to_v2 resets and loads these per call. The batch
%   passes call v1_to_v2 again on their own small sub-batches (epochMint,
%   resolveEpochProbemap, foldGenericFiles, ...), so after the last pass the
%   indexes hold the LAST SUB-BATCH, not the batch this report reads. Every
%   inverse that read them then found nothing: on Test code run 41322059537
%   (DID-matlab b513b228) every 20211116 element with an underlying element
%   (21, all sorted units) lost its subject_id, and the sampled hartley_calc
%   failures their stimulus_properties, while the per-class round-trip tests
%   (one v1_to_v2 call) rebuild both. The whole-batch report indexes V1BODIES
%   itself, as v1_to_v2 does.
for f = {@did2.convert.elementSubjects, @did2.convert.stimulusPresentationSpecs, ...
        @did2.convert.tuningBatchIndex}
    f{1}('reset');
    f{1}('load', bodies);
end
end

function c = asCellOfStructs(v1Bodies)
if isstruct(v1Bodies)
    c = num2cell(reshape(v1Bodies, 1, []));
elseif iscell(v1Bodies)
    c = reshape(v1Bodies, 1, []);
else
    c = {v1Bodies};
end
for k = 1:numel(c)
    if ischar(c{k}) || (isstring(c{k}) && isscalar(c{k}))
        c{k} = jsondecode(char(c{k}));
    end
end
end

function b = bodyOf(d)
% a final document as a struct (did2.document's toStruct)
b = d;
try
    if isa(d, 'did2.document')
        b = d.toStruct();
    end
catch
    b = struct();
end
end

function id = idOf(b)
id = '';
if isstruct(b) && isscalar(b) && ~isempty(did2.document.idOf(b))
    id = char(did2.document.idOf(b));
end
end

function m = passthroughBodies(result)
% base.id -> {input_index, body} of each document pass 1 passed through
% (did2.convert.v1_to_v2's result.passthrough)
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isfield(result, 'passthrough') || ~isstruct(result.passthrough)
    return;
end
for k = 1:numel(result.passthrough)
    rec = result.passthrough(k);
    id = char(rec.id);
    if ~isempty(id) && ~isKey(m, id)
        m(id) = struct('input_index', rec.input_index, 'body', rec.body);
    end
end
end

function out = lostValues(lost, cap)
% the first CAP lost fields as text: 'path: v1 <...> rebuilt <...>'
out = {};
for k = 1:min(cap, numel(lost))
    out{end+1} = sprintf('%s: v1 %s rebuilt %s', lost(k).path, ...
        shortText(lost(k).v1), shortText(lost(k).rebuilt)); %#ok<AGROW>
end
end

function t = shortText(v)
try
    t = jsonencode(v);
catch
    t = '<not encodable>';
end
if numel(t) > 200
    t = [t(1:200) '...'];
end
end

function s = bump(s, name)
f = matlab.lang.makeValidName(name);
if isfield(s, f)
    s.(f) = s.(f) + 1;
else
    s.(f) = 1;
end
end

function s = noteId(s, name, id, inputIndex)
% the first CLASS_CAP (5) source ids of a class, keyed as bump keys it
% ('<input K>' for a source that states no id), so that a count
% that [uncarried sources fail the run] fails on names its classes and some ids
if isempty(id); id = sprintf('<input %d>', inputIndex); end
f = matlab.lang.makeValidName(name);
if ~isfield(s, f)
    s.(f) = {};
end
if numel(s.(f)) < 5
    s.(f){end+1} = char(id);
end
end
