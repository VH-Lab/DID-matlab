function [result, report] = resolveDeferredBaths(result, options)
%RESOLVEDEFERREDBATHS Coarse, DID-only resolution of deferred stimulus_baths.
%
%   [RESULT, REPORT] = did2.convert.resolveDeferredBaths(RESULT) takes the
%   struct returned by did2.convert.v1_to_v2 and resolves the stimulus_bath
%   documents it deferred with did2:convert:needsSessionContext, using ONLY the migrated
%   batch already in hand -- no live NDI session. For each deferred
%   stimulus_bath it:
%
%     - resolves subject_id by following stimulus_element_id to the migrated
%       `element` document in the batch (up the underlying_element_id chain),
%       and
%     - names the session's one time (did2.convert.sessionTime: a
%       `time_reference` framed by the session, "during the session") as the
%       bath's time; did2.convert.epochMint later re-points it at the epoch's
%       time on the bath's clock (resolveBathAnchors).
%
%   It then folds the assembled `bath` (+ anchor) back through v1_to_v2 at the
%   same TargetVersion (they short-circuit as already-target -> pad + validate)
%   and moves the resolved documents from `quarantine` into `migrated`. The
%   bath preserves the source stimulus_bath's base.id, so inbound references
%   resolve to it.
%
%   ---------------------------------------------------------------------
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   Read by tools/batch_pass_declarations.py and, across the repo boundary, by
%   DID-schema tools/coverage.py, which credits the completion ladder from it.
%   A pass carrying no declaration is an ERROR there, never an empty set.
%
%   BATCH-PASS-CONSUMES: stimulus_bath
%   BATCH-PASS-EMITS: stimulus_bath -> document: time_reference,
%       manipulation+formulation, formulation, chemical, observation+term,
%       entity, assertion+term, directed_relation
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py derives and checks the
%   pass order from these; [migration reliability practices] (c), Jess Haley,
%   2026-10-26). Read from this file's code, class by class.
%   BATCH-PASS-READS: stimulus_bath, element, entity(element),
%       directed_relation(element lineage), acquisition_epoch, element_epoch,
%       result.passthrough, result.element_subjects
%   BATCH-PASS-ADDS: time_reference(bath anchor),
%       manipulation(bath), formulation, chemical, observation(bath),
%       entity(pass-1 region part), assertion(pass-1 region part kind),
%       directed_relation(pass-1 region part_of),
%       result.deferred_bath_anchors, result.batch_pass_outputs
%   BATCH-PASS-CHANGES: NONE -- it only appends; the deferred stimulus_bath
%       entries leave the quarantine, not the batch
%   BATCH-PASS-REMOVES: NONE -- it folds no document that is in the batch
%
%   SCOPE OF THAT LINE: V_eta is the only path. The V_zeta branch (makeBath
%   emitting `bath` + `pharmacological_manipulation`, pre-#88 names) was deleted with
%   +migrators_e/+migrators_i (did-schema #88, OPEN_WORK #128): only
%   +migrators_j.stimulus_bath defers a bath now, so no other target can
%   reach this pass with work to do.
%   The `observation` with value kind `term` is CONDITIONAL (makeBathVEta, only when the source names an
%   ANATOMICAL location -- not the generic bath, see below); the declaration
%   states what the pass can emit, not what every document produces.
%
%   WHERE THE BATH IS (Jess Haley, 2026-10-21, replacing D3's
%   located-by-default; did-schema V_eta_go_forward_class_audit.md): "Any
%   statement about an anatomical region of a subject -- manipulation or
%   observation -- targets that region's part entity ... A statement about the
%   whole subject (a whole-prep or whole-slice bath, i.e. the generic 'bath'
%   location NCIm:C0179246) targets the subject." So a bath at an anatomical
%   location (a Marder compartment) is written about that location's region
%   part, in its final shape (did2.convert.regionPart: the tissue entity, its
%   anatomical-structure assertion and its `part_of` relation), the part's ids
%   computed from (subject, region) ([site scaffolding not a loss] (2), Jess
%   Haley, 2026-10-26; [region part ids computed], 2026-11-19), so several
%   documents naming one region of one subject yield one part, whose copies
%   did2.convert.resolveRegionParts merges. A location that is a side
%   (did2.convert.lateralityOf) names no region of its own: it stays the
%   location observation, co-anchored with the bath, which resolveRegionParts
%   counts and attaches to no part ([side said about its region], Jess
%   Haley, 2026-11-25) and the NDI second pass
%   (ndi.migrate.internal.pathSPromotion) reads. The generic bath
%   gets neither -- it is no site on the subject, the same call
%   +migrators_j/private/jTreatmentRoute makes for a treatment.
%   ---------------------------------------------------------------------
%
%   ONE BATH SHAPE (Decided by Jess Haley, 2026-10-27 [one bath shape],
%   did-schema V_eta_go_forward_class_audit.md): this pass keeps each bath's
%   stimulator link and its epoch, in the shape NDI-matlab's
%   ndi.migrate.internal.stimulusBathToBath writes (read at NDI-matlab V2
%   a2ab2d152, its vetaBath):
%     - the stimulator is the manipulation's `instrument_id` (T7), as there
%       ('InstrumentId', stimulatorId);
%     - the anchor is built "during the session" as there, and its epoch is
%       handed on as NDI hands it to epochAnchorFold: one row per bath with an
%       epoch string, {anchor_id, session_id, epoch_string, epoch_clock}, in
%       RESULT.deferred_bath_anchors. did2.convert.epochMint (its
%       resolveBathAnchors stage, the counterpart of NDI's epochAnchorFold)
%       re-points that anchor at the epoch entity it holds for (session, epoch
%       string), with the clock, id preserved; a bath whose epoch is not
%       found stays anchored to its session, counted, as in NDI.
%     - the clock is the stimulator's, read as NDI's bodyResolver
%       epochClockOfElement reads it: the stimulator's element_epoch for that
%       epoch (in this batch an `acquisition_epoch`, its clock names joined by
%       ',', or a carried v1 `element_epoch`'s epoch_clock). NDI's second
%       fallback (an `epochclocktimes` document of that epoch id) is not read
%       here: pass 1 has converted those.
%       With no element_epoch, the ingested epoch table, as NDI's
%       epochClockOfElement(..., 'IngestedEpochTable', true) reads it
%       (VH-Lab/NDI-matlab#1453; SOURCE 'ingested_epochtable'): the
%       `epochfiles_ingested` of that epoch in the stimulator's own session
%       whose `epochprobemap` has a row with the stimulator's name, reference
%       and type -> the v1 `daqsystem`(s) naming its `filenavigator_id` ->
%       their `daqreader_id` -> that reader's `daqreader_*_epochdata_ingested`
%       for the epoch -> `epochtable.epochclock`; 'dev_local_time' when a
%       table names it, else the one clock all name, else none. Decided by
%       Jess Haley, 2026-12-18 [bath clock from the ingested epoch table]
%       (did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#701):
%       baths take their clock in the order stimulus presentations do, a
%       clock record, then the ingested epoch table of the daq system whose
%       probe map names the element, then the fallbacks. The two ingested
%       documents are pass 1's hand-ons (v1 as written, in RESULT.migrated);
%       the daq systems are did2.convert.rigFileKinds' index of the batch
%       (and any v1 daqsystem in RESULT.migrated); the stimulator's name,
%       reference, type and session are did2.convert.probemapSubjects'
%       ('probe'), both loaded by v1_to_v2.
%   A BATH WHOSE EPOCH HAS NO CLOCK RECORD IS CARRIED (Decided by Jess Haley,
%   2026-10-26 [one-reading quick answers] Q2, did-schema
%   V_eta_go_forward_class_audit.md: "a bath epoch with no clock record, is
%   carried as v1 instead of defaulting to `dev_local_time` ([no invented
%   values])"). A bath with an epoch string and no element_epoch of its
%   stimulator for that epoch in the batch, and no ingested epoch table
%   giving it a clock ([bath clock from the ingested epoch table], above),
%   is no longer assembled on
%   'dev_local_time': its v1 source leaves the quarantine carried whole as
%   v1 (stamped 'did_v1', a passthrough record with input_index 0, since
%   the quarantine does not keep the input index), with a `carried_as_v1`
%   note citing register row carry-157 merged into
%   RESULT.summary.migration_notes. Counted in `baths_carried_no_clock`;
%   `bath_clocks_defaulted` stays in the report and reads 0.
%   ONE DIFFERENCE, KEPT ON PURPOSE AND COUNTED: NDI mints NO anchor for a bath
%   with no epoch string or a 'no_time' clock, so its manipulation fails
%   time_reference_id's min_count. Here such a bath keeps its session anchor
%   (`baths_without_epoch_string`, `bath_anchors_no_time`) rather than turning
%   into a quarantine; it is not handed on.
%
%   This is the COARSE resolver for callers without a live session (e.g. corpus
%   discovery). The PRECISE version -- an epoch_bounded_reference on the
%   stimulator's epoch -- is ndi.migrate.local's second pass
%   (ndi.migrate.internal.stimulusBathToBath), which has the element epoch
%   graph. Only one runs per flow: NDI uses the precise path; standalone /
%   corpus callers use this. A stimulus_bath whose element is not in the batch
%   stays quarantined with its original deferral reason.
%
%   Options (name-value):
%     Validate      (1,1 logical, default true) - forwarded to the v1_to_v2
%                   re-validation of the assembled bodies.
%     SchemaCache   ([] or a did2.schema.cache handle, default []) - forwarded.
%     TargetVersion (1,:) char, default 'V_eta') - the migration target the
%                   assembled bodies are tagged with. Only 'V_eta' is
%                   accepted (any other target is an argument error).
%
%   ---------------------------------------------------------------------
%   THE REPORT, AND THE BARE `catch` IT REPLACES
%   ---------------------------------------------------------------------
%   UNTIL 2026-08-11 THE PER-BATH HANDLER WAS TWO COMMENT LINES. Every failure
%   -- an unreadable body, a missing `stimulus_element_id`, an element that is
%   genuinely not in the batch, an assembly bug, a typo in a field name -- left
%   the document quarantined with its original deferral reason and produced no
%   number anywhere. So "resolved every deferred bath" and "resolved none,
%   because every element was missing" were THE SAME READING of every corpus
%   run to date, run 31522068566 (green) included. The pass
%   is not a no-op: it moves documents from `quarantine` into `migrated`, so
%   the size of what it did and did not do was unmeasured in both directions.
%
%   REFUSALS ARE COUNTED BY CAUSE, AND AN UNEXPECTED ERROR IS ITS OWN CAUSE.
%   The single try/catch is now four staged ones, so
%   `refused_element_not_in_batch` means exactly what it says (identifier
%   `did2:convert:noSubjectForElement`, the honest best-effort case this pass
%   was designed around) and anything else lands in
%   `refused_unexpected_error`, with one entry per DISTINCT identifier in
%   `unexpected_error_reasons`. Folding a real bug into the expected case is
%   what the old handler did, and it is the reassuring direction.
%
%   READ `deferred_baths_seen` BESIDE `quarantine_inspected`. Every counter at
%   0 with `deferred_baths_seen` at 0 means this batch deferred no bath -- a
%   fact about the input, not about the resolver. `deferred_baths_seen`
%   non-zero with `baths_resolved` at 0 is the line worth looking at, and the
%   five `refused_*` counters then say which cause.
%
%   `migrated_indexed` IS THE OTHER DENOMINATOR. Resolution walks an index
%   built from `result.migrated`; `elements_indexed` and
%   `lineage_edges_indexed` are how much of it the two subject models found.
%   Zero of both with a non-zero `migrated_indexed` means the index is empty
%   for a reason other than an empty batch, which no other counter here can
%   distinguish.
%
%   STATUS of the 2026-08-11 report edit: WRITTEN IN A CONTAINER WITH NO MATLAB
%   AND NO OCTAVE (`command -v matlab octave octave-cli` exits 1). NOTHING IN
%   IT HAS BEEN EXECUTED. test-migrators-quick.yml (which runs
%   testFixtureCorpus, a bare caller of this pass) is the first thing that will
%   have an opinion.
%
%   CALL SITES: runCorpusDiscovery, testCorpusPRED, testFixtureCorpus and
%   ndi.migrate.local. The two REPORT-WRITING sites now route this pass through
%   did2.unittest.helpers.runBatchPass -- it runs before writeCorpusReport, so
%   an uncaught throw here costs a corpus its entire census -- and both add it
%   to their FATAL pass list, so a throw still turns the gate red.
%   testFixtureCorpus keeps calling it BARE on purpose.
%
%   See also: did2.convert.v1_to_v2, did2.convert.migrators_j.stimulus_bath,
%   ndi.migrate.internal.stimulusBathToBath.

arguments
    result (1,1) struct
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.TargetVersion (1,:) char {mustBeMember(options.TargetVersion, {'did_v2'})} = 'did_v2'
end
% a batch pass of the migration whose output it is given: the sessions of
% the documents it builds are noted (did2.convert.sessionLedger 'pass')
closeLedgerPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>

% The T19 TermRegistry check is left as the caller set it (armed by default),
% so a term this pass builds that the registry does not hold is an error,
% did2:build:unregisteredTerm (it is still collected when
% did2.build.unregisteredTerms('-collect') is on). Decided by Jess Haley,
% 2026-11-30 [bath terms checked, unregistered baths carried] (did-schema
% docs/plans/did_v2_go_forward_class_audit.md): "`resolveDeferredBaths` runs
% with the term check on: a bath whose chemical or location term (taken from
% the v1 dataset's own mixture table, e.g. NCIm:C1098706
% arginine-vasopressin, UBERON:8910010) is not registered stays carried as v1,
% lossless, and each dataset's import registers its own chemicals; the
% substance slot is not exempted". Until then the pass turned the check off
% (VH-Lab/DID-matlab#526), and with the check on a refused bath was left
% QUARANTINED (refused_bath_assembly_failed, its deferral reason kept): the
% refusal is thrown by did2.build inside makeBath and caught at STAGE 4. Now
% a refusal of that identifier carries the v1 source whole, stamped
% 'did_v1', with a `carried_as_v1` note naming the refused term and citing
% carry-180 ([bath with an unregistered term carry row], Decided by Jess
% Haley, 2026-11-30), counted in `baths_carried_unregistered_term` (see
% STAGE 4).
% WHAT THE CHECK SEES ([bath chemicals take ChEBI], [bath units corrected,
% not synonyms], Decided by Jess Haley, 2026-11-30): a mixture-table chemical
% whose v1 NCIm node has a registered ChEBI row is written under the ChEBI
% node, and v1's OM:MolarVolumeUnit "Molar" and OM:Acidity "pH" as the
% registered om:molar and UO:0000196, through the tables in
% did2.convert.bathTermCorrections (the round trip reverses them). Dab's
% three chemicals with no ChEBI node (NCIm:C0069860, NCIm:C1172904,
% NCIm:C0078080) keep their NCIm node, written under the registry's name for
% it (the round trip gives v1's name back); a registry that does not hold one
% leaves it unregistered and its bath is carried. A chemical written with an
% empty or prefix-only node, as Dab writes the vasotocin antagonist (`NCIm:`,
% [vasotocin antagonist waits for the Dab import]), is written as the one
% registered term whose name is v1's name exactly
% (did2.convert.termByExactName; Decided by Jess Haley, 2026-12-22 [the Dab
% vasotocin antagonist is a staged EMPTY term], VH-Lab/DID-matlab#730: "Once
% registered, those baths migrate"); with no such term, or more than one, it
% stays unregistered and its bath is carried (carry-180).
% [V2 builder refuses retired] holds here too: strictMode 'RetiredClasses' is
% left as the caller set it (armed by default), so no step of the migration
% builds a document of a retire class. Its exception for the generic migration
% (2026-10-24) is removed by [retired classes leave V2] step (4) (Jess Haley,
% 2026-10-25), once the corpora showed nothing needs it.

% DENOMINATOR FIRST, and unconditionally -- every field defined before a single
% quarantine entry is read, so "did not run", "ran over an empty quarantine"
% and "ran and refused everything" are three different readings rather than
% one. Operating Rule 5.
report = struct( ...
    'quarantine_inspected',           0, ...
    'migrated_indexed',               0, ...
    'elements_indexed',               0, ...
    'lineage_edges_indexed',          0, ...
    'index_documents_unreadable',     0, ...
    'deferred_baths_seen',            0, ...
    'baths_resolved',                 0, ...
    'bodies_assembled',               0, ...
    'refused_body_unreadable',        0, ...
    'refused_no_stimulus_element_id', 0, ...
    'refused_element_not_in_batch',   0, ...
    'refused_bath_assembly_failed',   0, ...
    'refused_unexpected_error',       0, ...
    'refused_total',                  0, ...
    'documents_appended',             0, ...
    'assembled_bodies_quarantined',   0, ...
    'quarantine_before',              0, ...
    'quarantine_after',               0, ...
    'baths_with_instrument',          0, ...
    'baths_without_epoch_string',     0, ...
    'bath_anchors_handed_over',       0, ...
    'bath_anchors_no_time',           0, ...
    'bath_clocks_from_element_epoch', 0, ...
    'bath_clocks_from_epochtable',    0, ...
    'bath_clocks_defaulted',          0, ...
    'baths_carried_no_clock',         0, ...
    'baths_carried_unread_unit',      0, ...
    'baths_carried_unregistered_term', 0, ...
    'unexpected_error_reasons',       {{}}, ...
    'ran',                            false);
result.deferred_bath_resolution = report;
% [one bath shape]: what epochMint's resolveBathAnchors re-points (one row per
% handed-on anchor); always present, so "none handed on" is not "not run"
result.deferred_bath_anchors = emptyBathAnchors();

if ~isfield(result, 'quarantine')
    % NOT the same as an empty quarantine, and not the same as not running.
    report.ran = true;
    result.deferred_bath_resolution = report;
    return;
end
report.ran = true;
report.quarantine_inspected = numel(result.quarantine);
report.quarantine_before = numel(result.quarantine);
report.quarantine_after = numel(result.quarantine);
if isfield(result, 'migrated')
    report.migrated_indexed = numel(result.migrated);
end
if isempty(result.quarantine)
    % 0 OF 0 INSPECTED, said as such. A `0 refused` with no denominator beside
    % it is the reading that got this project into writing these rules.
    result.deferred_bath_resolution = report;
    return;
end

[byElement, indexStats] = indexElements(result.migrated);
% each v1 element's subject_id ([no observes relation in v2], Decided by Jess
% Haley, 2026-11-26, did-schema docs/plans/did_v2_standing_wiring_plan.md):
% pass 1 writes no `observes`, so a stimulator's subject is its v1 element's,
% handed on by v1_to_v2 (result.element_subjects)
byElement.v1Subject = did2.convert.elementSubjects('map', result);
% the stimulator's clock sources, in order: its element_epoch, then the
% ingested epoch table ([bath clock from the ingested epoch table], Jess
% Haley, 2026-12-18)
clockByElementEpoch = struct('records', indexElementEpochClocks(result.migrated), ...
    'ingested', indexIngestedEpochTables(result.migrated));
report.elements_indexed = indexStats.elements;
report.lineage_edges_indexed = indexStats.lineage_edges;
report.index_documents_unreadable = indexStats.unreadable;

q = result.quarantine;
keep = true(1, numel(q));
assembled = {};
pendingAnchors = struct('bath_id', {}, 'anchor_id', {}, 'session_id', {}, ...
    'epoch_string', {}, 'epoch_clock', {}, 'clock_source', {}, ...
    'part_id', {}, 'part_document_ids', {});
seenErrorIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
% THE TIME MODEL (did-schema #306): [a bath on an epoch names the epoch's time
% on its clock] (Jess Haley, 2026-12-02, R4). epochMint, which mints the
% epochs' times, re-points each bath at its epoch's time on v1's epoch_clock,
% or carries the bath whole as v1 (carry-157) when there is no such time; so
% each handed-on anchor also names the bath's documents and its v1 source
tmBathDocs = containers.Map('KeyType', 'char', 'ValueType', 'any');
carriedBodies = {};   % [one-reading quick answers] Q2: v1 sources carried
carriedNotes = {};    % their carry notes
for k = 1:numel(q)
    if ~isDeferredBath(q(k))
        continue;
    end
    report.deferred_baths_seen = report.deferred_baths_seen + 1;

    % STAGE 1: the source body. An unreadable body is a different fact from an
    % element that is not in the batch, and the old handler said neither.
    try
        v1Body = jsondecode(q(k).original_body);
    catch
        report.refused_body_unreadable = report.refused_body_unreadable + 1;
        continue;
    end

    % STAGE 2: the edge this pass follows. Absent means the source document
    % never named a stimulator -- nothing to resolve, and NOT a missing element.
    stimulatorId = dependencyValue(v1Body, 'stimulus_element_id');
    if isempty(stimulatorId)
        report.refused_no_stimulus_element_id = ...
            report.refused_no_stimulus_element_id + 1;
        continue;
    end

    % STAGE 3: the resolution itself. `did2:convert:noSubjectForElement` is the
    % EXPECTED refusal -- the element is not in this batch, which is the honest
    % best-effort case documented above. Every other identifier is a defect and
    % is counted, named and printed as one rather than absorbed here.
    try
        subjectId = subjectOfElement(byElement, stimulatorId);
    catch resolveErr
        if strcmp(resolveErr.identifier, 'did2:convert:noSubjectForElement')
            report.refused_element_not_in_batch = ...
                report.refused_element_not_in_batch + 1;
        else
            report.refused_unexpected_error = ...
                report.refused_unexpected_error + 1;
            [report, seenErrorIds] = noteUnexpected(report, seenErrorIds, ...
                'subjectOfElement', resolveErr);
        end
        continue;
    end

    % STAGE 3a: a mixture row stated in a unit the generic stage does not
    % read. Decided by Jess Haley, 2026-11-03 [Dab bath units are
    % Dabrowska's] (did-schema did_v2_go_forward_class_audit.md): rows stated
    % in "osm" (an amount; per litre or per kg is not stated) and
    % "saturation" (not a unit) are not read by the generic stage; the bath is
    % carried as v1 ([canonical absent only as needs info]: carry-155) and the
    % Dabrowska dataset map states their meaning. The decided rule [bath ph
    % and osmolarity are formulation fields] still places a row NAMED osm or
    % osmolarity whose unit is read (makeBathVEta).
    unread = unreadUnitRows(v1Body);
    % Decided by Jess Haley, 2026-11-12 [bath concentration prefixes convert to
    % molar]: an ingredient's concentration in a molar unit with a known SI
    % prefix (M, mM, uM, nM, pM ...) gets its canonical in molar; a unit
    % spelling that cannot be read so is carried for mapping (carry-155,
    % [canonical absent only as needs info]), as jTreatmentBodies carries a
    % treatment's concentration unit it does not know.
    unparsed = unparsedConcentrationRows(v1Body);
    if ~isempty(unparsed)
        unread = [unread, unparsed];
    end
    if ~isempty(unread)
        if isfield(v1Body, 'document_class') && isstruct(v1Body.document_class)
            v1Body.document_class.schema_version = 'did_v1';
        end
        carriedBodies{end+1} = v1Body; %#ok<AGROW>
        % carry-register: carry-155
        carriedNotes{end+1} = sprintf(['[carry-155] needs_mapping: mixture ' ...
            'row(s) in a unit the generic stage does not read: %s ([Dab bath ' ...
            'units are Dabrowska''s]; [bath concentration prefixes convert to ' ...
            'molar])'], strjoin(unread, '; ')); %#ok<AGROW>
        report.baths_carried_unread_unit = report.baths_carried_unread_unit + 1;
        keep(k) = false;   % carried -> drop the original deferral
        continue;
    end

    % STAGE 3b: the clock. [one-reading quick answers] Q2 (Decided by Jess
    % Haley, 2026-10-26): a bath whose epoch has no clock record for its
    % stimulator is carried as v1, not anchored on an invented
    % 'dev_local_time' ([no invented values]). A clock record is the
    % stimulator's element_epoch, then the ingested epoch table ([bath clock
    % from the ingested epoch table], Jess Haley, 2026-12-18).
    epochString = bathEpochString(v1Body);
    if ~isempty(epochString)
        [~, clockSource] = stimulatorClock(clockByElementEpoch, stimulatorId, epochString);
        if strcmp(clockSource, 'none')
            if isfield(v1Body, 'document_class') && isstruct(v1Body.document_class)
                v1Body.document_class.schema_version = 'did_v1';
            end
            carriedBodies{end+1} = v1Body; %#ok<AGROW>
            carriedNotes{end+1} = sprintf(['[carry-157] needs_mapping: epoch "%s" has ' ...
                'no clock record for its stimulator %s ([one-reading quick answers] Q2)'], ...
                epochString, char(stimulatorId)); %#ok<AGROW>
            report.baths_carried_no_clock = report.baths_carried_no_clock + 1;
            keep(k) = false;   % carried -> drop the original deferral
            continue;
        end
    end

    % STAGE 4: assembly. A throw here is a defect in this file, except one:
    % did2:build:unregisteredTerm, a chemical, unit or location term the term
    % registry does not hold. [bath terms checked, unregistered baths carried]
    % (Decided by Jess Haley, 2026-11-30): that bath "stays carried as v1,
    % lossless", its v1 source leaving the quarantine whole, stamped
    % 'did_v1', with the refusal as the note's reason.
    try
        [bathBodies, anchorInfo] = makeBath(v1Body, subjectId, stimulatorId, ...
            clockByElementEpoch, options.TargetVersion);
    catch assembleErr
        if strcmp(assembleErr.identifier, 'did2:build:unregisteredTerm')
            if isfield(v1Body, 'document_class') && isstruct(v1Body.document_class)
                v1Body.document_class.schema_version = 'did_v1';
            end
            carriedBodies{end+1} = v1Body; %#ok<AGROW>
            % (concatenated, not sprintf'd: the refusal's text is data)
            % the register row is carry-180 ([bath with an unregistered term
            % carry row], Decided by Jess Haley, 2026-11-30)
            carriedNotes{end+1} = ['[carry-180] needs_mapping: a term the term registry ' ...
                'does not hold: ' char(assembleErr.message) ' ([bath terms ' ...
                'checked, unregistered baths carried]: the dataset''s import ' ...
                'registers its own chemicals)']; %#ok<AGROW>
            report.baths_carried_unregistered_term = ...
                report.baths_carried_unregistered_term + 1;
            keep(k) = false;   % carried -> drop the original deferral
            continue;
        end
        report.refused_bath_assembly_failed = ...
            report.refused_bath_assembly_failed + 1;
        [report, seenErrorIds] = noteUnexpected(report, seenErrorIds, ...
            'makeBath', assembleErr);
        continue;
    end

    assembled = [assembled, bathBodies]; %#ok<AGROW>
    pendingAnchors(end+1) = anchorInfo; %#ok<AGROW>
    ids = {};
    for j = 1:numel(bathBodies)
        if isstruct(bathBodies{j}) && ~isempty(did2.document.idOf(bathBodies{j})) ...
                && ~strcmp(char(did2.document.idOf(bathBodies{j})), anchorInfo.anchor_id)
            ids{end+1} = char(did2.document.idOf(bathBodies{j})); %#ok<AGROW>
        end
    end
    tmBathDocs(anchorInfo.bath_id) = struct('ids', {ids}, 'v1', v1Body);
    report.bodies_assembled = report.bodies_assembled + numel(bathBodies);
    report.baths_resolved = report.baths_resolved + 1;
    keep(k) = false;   % resolved -> drop the original deferral
end

% Summed from the five NAMED causes, never from a difference. `refused_total`
% is a convenience for the deletion-gate readings the sibling passes print; the
% causes are the finding and are never collapsed into it in the printout.
report.refused_total = report.refused_body_unreadable ...
    + report.refused_no_stimulus_element_id ...
    + report.refused_element_not_in_batch ...
    + report.refused_bath_assembly_failed ...
    + report.refused_unexpected_error;

if isempty(assembled) && isempty(carriedBodies)
    result.deferred_bath_resolution = report;
    return;
end

if isempty(assembled)
    sub = struct('migrated', {{}}, 'quarantine', q([]));
else
    sub = did2.convert.v1_to_v2(assembled, ...
        'Validate', options.Validate, ...
        'SchemaCache', options.SchemaCache, ...
        'TargetVersion', options.TargetVersion, ...
        'Verbose', false);
end

result.migrated = [result.migrated, sub.migrated];
result.migrated = did2.convert.keepTimesOnce(result.migrated);   % the time model's shared times (did-schema #306)
result.quarantine = [q(keep), sub.quarantine];
result = carryBaths(result, carriedBodies, carriedNotes);
% [one bath shape]: count what landed, and hand on the anchors of the baths
% that landed (an anchor whose bath was quarantined is not re-pointed)
landed = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(sub.migrated)
    try
        landed(did2.document.idOf(sub.migrated{k})) = true;
    catch
    end
end
for k = 1:numel(pendingAnchors)
    a = pendingAnchors(k);
    if ~isKey(landed, a.bath_id) || ~isKey(landed, a.anchor_id); continue; end
    % [whole-batch round trip] (Jess Haley, 2026-10-27): what the bath
    % became, so the round trip gives its inverse the whole bath (the
    % manipulation, formulation, chemicals, site observation, region part)
    % and not the manipulation alone; its time, the session's shared one,
    % is context (did2.convert.epochMint replaces it with the epoch's time
    % and the epoch when it re-points the bath)
    d = struct('ids', {{}}, 'v1', struct());
    if isKey(tmBathDocs, a.bath_id); d = tmBathDocs(a.bath_id); end
    outIds = d.ids(cellfun(@(x) isKey(landed, x), d.ids));
    result = recordBathOutputs(result, a.bath_id, outIds, {a.anchor_id});
    report.baths_with_instrument = report.baths_with_instrument + 1;
    if isempty(a.epoch_string)
        report.baths_without_epoch_string = report.baths_without_epoch_string + 1;
        continue;
    end
    switch a.clock_source
        case 'element_epoch'
            report.bath_clocks_from_element_epoch = report.bath_clocks_from_element_epoch + 1;
        case 'ingested_epochtable'
            report.bath_clocks_from_epochtable = report.bath_clocks_from_epochtable + 1;
        otherwise
            report.bath_clocks_defaulted = report.bath_clocks_defaulted + 1;
    end
    if strcmp(a.epoch_clock, 'no_time')
        report.bath_anchors_no_time = report.bath_anchors_no_time + 1;
        continue;
    end
    row = struct('anchor_id', a.anchor_id, ...
        'session_id', a.session_id, 'epoch_string', a.epoch_string, ...
        'epoch_clock', a.epoch_clock);
    % the time model: the bath, its documents and its v1 source (R4)
    d = struct('ids', {{}}, 'v1', struct());
    if isKey(tmBathDocs, a.bath_id); d = tmBathDocs(a.bath_id); end
    row.bath_id = a.bath_id;
    row.document_ids = d.ids;
    row.v1_body = d.v1;
    row.part_id = a.part_id;
    row.part_document_ids = a.part_document_ids;
    result.deferred_bath_anchors(end+1) = row;
end
report.bath_anchors_handed_over = numel(result.deferred_bath_anchors);
report.documents_appended = numel(sub.migrated) + numel(carriedBodies);
report.assembled_bodies_quarantined = numel(sub.quarantine);
report.quarantine_after = numel(result.quarantine);
result.summary = recountSummary(result);
result.deferred_bath_resolution = report;
end

function result = recordBathOutputs(result, bathId, outIds, ctxIds)
%RECORDBATHOUTPUTS One RESULT.batch_pass_outputs row {id, pass, output_ids,
%   context_ids} for a landed bath (as did2.convert.epochMint's
%   recordBatchPassOutputs writes one for a re-run pyraview): the round trip
%   (did2.convert.roundtrip.wholeBatch) otherwise gives a source pass 1
%   deferred only the document holding its v1 id.
if ~isfield(result, 'batch_pass_outputs') || isempty(result.batch_pass_outputs)
    result.batch_pass_outputs = struct('id', {}, 'pass', {}, 'output_ids', {}, ...
        'context_ids', {});
end
result.batch_pass_outputs(end+1) = struct('id', char(bathId), ...
    'pass', 'did2.convert.resolveDeferredBaths', ...
    'output_ids', {reshape(outIds, 1, [])}, 'context_ids', {reshape(ctxIds, 1, [])});
end

% ===================== unexpected-error bookkeeping =========================

function [report, seen] = noteUnexpected(report, seen, stage, err)
%NOTEUNEXPECTED Record ONE entry per distinct error identifier.
%   Bounded by construction (distinct identifiers, not occurrences), so a
%   corpus where every bath fails the same way cannot fill the artifact with
%   half a million identical strings -- and a SECOND, different failure is
%   still visible beside the first. The count lives in the counter; this cell
%   says what the failures were.
id = char(err.identifier);
if isempty(id); id = '<no identifier>'; end
key = sprintf('%s:%s', stage, id);
if isKey(seen, key)
    return;
end
seen(key) = true;
report.unexpected_error_reasons{end+1} = sprintf( ...
    '%s threw %s: %s', stage, id, char(err.message));
end

% ===================== element -> subject index ============================

function [idx, stats] = indexElements(migrated)
%INDEXELEMENTS Index the batch for stimulator -> specimen resolution under BOTH
%   subject models: the `elements` map (base.id -> element doc, the V_zeta model
%   where the stimulator is still an `element`) and the `relParent` map (a
%   directed_relation's child -> parent, the V_eta model where the element has
%   become a `subject` whose lineage relation points at its specimen).
%
%   STATS reports what the index actually holds -- `elements`,
%   `lineage_edges`, and the documents it could not read at all. Without it
%   "no element matched" and "the index is empty" print the same, and only one
%   of those is about the corpus.
idx = struct();
idx.elements = containers.Map('KeyType', 'char', 'ValueType', 'any');
idx.relParent = containers.Map('KeyType', 'char', 'ValueType', 'char');
stats = struct('elements', 0, 'lineage_edges', 0, 'unreadable', 0);
for k = 1:numel(migrated)
    doc = migrated{k};
    try
        cn = doc.className();
        if strcmp(cn, 'element') || strcmp(cn, 'entity')
            % #88: an element migrates to an `entity` (its lineage to the
            % specimen is a relation, read below)
            id = did2.document.idOf(doc);
            if ~isempty(id); idx.elements(id) = doc; end
        elseif strcmp(cn, 'directed_relation')
            deps = docDeps(doc);
            child = depFrom(deps, 'child_id');
            if isempty(child); child = depFrom(deps, 'child'); end
            parent = depFrom(deps, 'parent_id');
            if isempty(parent); parent = depFrom(deps, 'parent'); end
            if ~isempty(child) && ~isempty(parent) && ~isKey(idx.relParent, child)
                idx.relParent(child) = parent;
            end
        end
    catch
        % A document whose class/id/deps cannot be read is COUNTED, not
        % silently skipped: it is a hole in the index the resolution below
        % walks, so an unresolved bath in a run with a non-zero count here is
        % not evidence the element was absent.
        stats.unreadable = stats.unreadable + 1;
    end
end
stats.elements = double(idx.elements.Count);
stats.lineage_edges = double(idx.relParent.Count);
end

function subjectId = subjectOfElement(idx, elementId)
%SUBJECTOFELEMENT Resolve the specimen the stimulator belongs to.
%   V_eta: the stimulator is now a `subject`; follow its lineage
%   directed_relation(s) (child -> parent) up to the specimen. V_zeta fallback:
%   walk the `element` docs' underlying_element_id chain to a subject_id.

% -- V_eta: walk the directed_relation lineage from the element-subject, to
% the first element whose v1 subject_id the batch handed on ([no observes
% relation in v2], Jess Haley, 2026-11-26: no `observes` relation states a
% direct element's subject); else to the lineage's end, as before --------
cur = char(elementId);
visited = containers.Map('KeyType', 'char', 'ValueType', 'logical');
v1Subject = containers.Map('KeyType', 'char', 'ValueType', 'char');
if isfield(idx, 'v1Subject') && isa(idx.v1Subject, 'containers.Map')
    v1Subject = idx.v1Subject;
end
while ~isKey(visited, cur)
    if isKey(v1Subject, cur)
        subjectId = v1Subject(cur);
        return;
    end
    if ~isKey(idx.relParent, cur)
        break;
    end
    visited(cur) = true;
    cur = idx.relParent(cur);
end
if ~isempty(cur) && ~strcmp(cur, char(elementId))
    subjectId = cur;   % reached the specimen via the lineage graph
    return;
end

% -- V_zeta fallback: walk the element docs -----------------------------------
cur = char(elementId);
visited = containers.Map('KeyType', 'char', 'ValueType', 'logical');
while ~isempty(cur) && ~isKey(visited, cur)
    visited(cur) = true;
    if ~isKey(idx.elements, cur); break; end
    deps = docDeps(idx.elements(cur));
    sid = depFrom(deps, 'subject_id');
    if ~isempty(sid); subjectId = sid; return; end
    cur = depFrom(deps, 'underlying_element_id');
end
error('did2:convert:noSubjectForElement', ...
    'Could not resolve a subject_id for element "%s" in the batch.', ...
    char(elementId));
end

% ===================== bath assembly (coarse) ==============================

function [bodies, anchorInfo] = makeBath(v1Body, subjectId, stimulatorId, ...
    clockByElementEpoch, targetVersion)
%MAKEBATH Assemble the resolved bath (+ its anchor) for TARGETVERSION. Returns a
%   cell of bodies {anchor, manipulation, ...} to fold back through v1_to_v2.
%   Strict J (V_eta) retired the `bath`/`pharmacological_manipulation` family (pre-#88 names)
%   (D8). A bath is a `manipulation` whose value is the bath's `formulation`,
%   taken through `value_id` -- NOT a dose: "A bath is a manipulation whose
%   value is the formulation (pointed at through `value_id`), not a dose; a
%   dose always has an amount" (Jess Haley, 2026-10-21; did-schema
%   V_eta_go_forward_class_audit.md). A bath gives no amount, so the dose it
%   used to be had an empty `dose.value`, which the value rule
%   (`value_inline_or_body`, did-schema data_body AMENDMENT 5) refuses. The
%   V_zeta/V_epsilon branch that kept the `bath` class was deleted with
%   did-schema #88 (OPEN_WORK #128).
if ~did2.convert.isV2Set(targetVersion)
    error('did2:convert:unsupportedTarget', ...
        ['resolveDeferredBaths assembles did_v2 only; TargetVersion "%s" has ' ...
         'no bath model (the earlier schema sets were deleted, did-schema #88).'], ...
        targetVersion);
end
[bodies, anchorInfo] = makeBathVEta(v1Body, subjectId, stimulatorId, clockByElementEpoch);
end

function [bodies, anchorInfo] = makeBathVEta(v1Body, subjectId, stimulatorId, ...
    clockByElementEpoch)
% did-schema #88, built through did2.build: a "during the session" anchor (the
% session's one `time_reference`, framed by the session entity:
% did2.convert.sessionTime), one `chemical` per mixture row, the `formulation` naming them
% (its ingredient entries carry each row's amount as the source wrote it), the
% `manipulation` (id preserved) whose value kind is `formulation` and whose
% value is that formulation document, through `value_id` (a bath is not a dose:
% Jess Haley, 2026-10-21), and the location observation when the bath names a
% location.
sessionId = baseField(v1Body, 'session_id', '');
datestamp = baseField(v1Body, 'datestamp', '');
if isempty(datestamp); datestamp = did2.convert.migrationTime(); end
bathId    = baseField(v1Body, 'id', '');
% the chemicals and formulation built below take ids derived from the bath's
% v1 id (did2.convert.mintId; practice (b) of [migration reliability
% practices], Jess Haley, 2026-10-26)
mintDepth = did2.convert.mintId('-depth');
did2.convert.mintId('-push', char(bathId));
restoreMint = onCleanup(@() did2.convert.mintId('-popto', mintDepth));
mixture   = parseMixture(v1Body);
% the variable is the general bath-solution term, never the first mixture row
% (e.g. "sodium chloride"); the value is the whole formulation (value_id).
% Decided by Jess Haley, 2026-10-26 [bath is two statements] (1) and
% 2026-10-27 [bath solution minted] (EMPTY:0000409 "bath solution"), did-schema
% V_eta_go_forward_class_audit.md. The ingredient that was really changed is
% the dataset map's statement (2), not this pass's.
variable  = bathSolutionVariable();
o = {'SessionId', char(sessionId), 'CreationTimestamp', char(datestamp), 'Validate', false};

% THE TIME MODEL (did-schema #306): the session's one time
% (did2.convert.sessionTime), the folded anchor id listed
anchorBody = did2.convert.sessionTime(char(sessionId), 'FoldedId', ...
    did2.convert.mintId('build:relative_time_reference'));
anchorId = did2.document.idOf(anchorBody);

bodies = {anchorBody};
ids = {};
entries = {};
props = struct();
gaps = struct('field', {}, 'reason', {});
for i = 1:numel(mixture)
    chem = mixture(i).chemical;
    if isempty(chem.node) && isempty(chem.name)
        continue;
    end
    a = mixture(i).amount;
    % [bath units corrected, not synonyms] (Decided by Jess Haley,
    % 2026-11-30): v1's OM:MolarVolumeUnit "Molar" is written as om:molar
    % "molar", OM:Acidity "pH" as UO:0000196 "pH", through the two-row table
    % in did2.convert.bathTermCorrections; any other unit as registeredTerm
    % gives it. The canonical below still reads the unit name v1 wrote.
    unitTerm = did2.convert.bathTermCorrections('unit', a.source_unit.node, a.source_unit.name);
    % A WHOLE-MIXTURE PROPERTY is not an ingredient: the pH row and the
    % osmolarity row land on the formulation's own `ph` / `osmolarity`, which
    % #88 declares for exactly these (the source writes them as table rows).
    if strcmpi(chem.name, 'pH') && isfinite(a.source_value)
        props.ph = struct('ph', a.source_value, did2.build.sourceNumericField(), a.source_value, ...
            'source_unit', unitTerm, 'approximate', false);
        continue;
    end
    if any(strcmpi(chem.name, {'osm', 'osmolarity'})) && isfinite(a.source_value)
        props.osmolarity = struct(did2.build.sourceNumericField(), a.source_value, ...
            'source_unit', unitTerm, 'approximate', false);
        if isempty(a.source_unit.node) && isempty(a.source_unit.name)
            % no unit stated: none written (as an ingredient's concentration)
            props.osmolarity = rmfield(props.osmolarity, 'source_unit');
        end
        % [bath concentration prefixes convert to molar] (Jess Haley,
        % 2026-11-12): a unit that is osmolar with a known SI prefix gets the
        % canonical `osmolar` (osmoles per litre, arithmetic only); any other
        % unit (a bare "mOsm" says neither per litre nor per kg, as [Dab bath
        % units are Dabrowska's] says of "osm"; "mOsm/kg" is osmolality) or
        % none is a gap in the run's migration report
        [osm, osmOk] = prefixedValue(a.source_value, a.source_unit.name, 'osmolar');
        if osmOk
            props.osmolarity.osmolar = osm;
        else
            gaps(end+1) = struct('field', 'formulation.value.osmolarity.osmolar', ...
                'reason', sprintf(['the source states the osmolarity %s in the ' ...
                'unit "%s", which is not osmoles per litre with a known prefix, ' ...
                'so no canonical value is computed'], ...
                num2str(a.source_value, 17), strtrim(char(a.source_unit.name)))); %#ok<AGROW>
        end
        continue;
    end
    % [bath chemicals take ChEBI] (Decided by Jess Haley, 2026-11-30): a v1
    % NCIm chemical with a registered ChEBI row is written under that ChEBI
    % node and its registered name, and an NCIm-only chemical under its NCIm
    % node and registered name (did2.convert.bathTermCorrections); one with an
    % empty or prefix-only node as the one registered term with its exact name
    % ([the Dab vasotocin antagonist is a staged EMPTY term]); any other
    % chemical as registeredTerm gives it, and an unregistered one is refused
    % by the term check, so the bath is carried (carry-180)
    sub = did2.convert.bathTermCorrections('chemical', chem.node, chem.name);
    c = did2.build.document('chemical', struct('value', struct('substance', sub)), o{:});
    bodies{end+1} = c; %#ok<AGROW>
    ids{end+1} = did2.document.idOf(c); %#ok<AGROW>
    e = struct();
    if isfinite(a.source_value)
        conc = struct(did2.build.sourceNumericField(), a.source_value, 'approximate', false);
        if ~isempty(a.source_unit.node) || ~isempty(a.source_unit.name)
            conc.source_unit = unitTerm;
        end
        % the canonical slot: a molar unit with a known SI prefix, the number
        % converted to molar ([bath concentration prefixes convert to molar],
        % Jess Haley, 2026-11-12; a unit that cannot be read so carried the
        % bath before it got here: unparsedConcentrationRows)
        [m, ok] = prefixedValue(a.source_value, a.source_unit.name, 'molar');
        if ok
            conc.molar = m;
        elseif isempty(strtrim(char(a.source_unit.name)))
            % a number with no unit (jDoseBodies' rule, [canonical absent
            % only as needs info]): no canonical, and a gap
            gaps(end+1) = struct('field', sprintf( ...
                'formulation.value.ingredients(%d).concentration.canonical', ...
                numel(entries) + 1), 'reason', sprintf(['the source states the ' ...
                'number %s with no unit, so no canonical value is computed'], ...
                num2str(a.source_value, 17))); %#ok<AGROW>
        end
        e.concentration = conc;
    end
    entries{end+1} = e; %#ok<AGROW>
end
fv = props;
fv.ingredients = entries;
gapOpt = {};
if ~isempty(gaps)
    gapOpt = {'Gaps', did2.build.gapPath(gaps, 'formulation')};   % either layout
end
f = did2.build.document('formulation', struct('value', fv), ...
    o{:}, 'Edges', struct('ingredient_id', {ids}), gapOpt{:});
bodies{end+1} = f;
% Not a joined class name: did2.build reads the statement as the direction
% `manipulation` with the value kind `formulation`. Its own `value` stays empty;
% the formulation document holds it.
% WHERE THE BATH IS: a bath at an anatomical location is about that
% location's region part, written in its final shape with ids computed from
% (subject, region) ([region parts]; [site scaffolding not a loss] (2) and
% [region part ids computed], Jess Haley, 2026-10-26 / 2026-11-19); the generic
% bath is about the subject; a location that is a side names no region of its
% own, so it stays the site observation about the subject (did2.convert.
% resolveRegionParts attaches it to no part, [side said about its region])
loc = locationTerm(v1Body);
located = (~isempty(loc.node) || ~isempty(loc.name)) && ~isGenericBath(loc);
partBodies = {};
partId = '';
bathEntity = char(subjectId);
if located && ~isempty(bathEntity)
    [~, isSide] = did2.convert.lateralityOf(loc);
    if ~isSide
        [partBodies, partIds] = did2.convert.regionPart(bathEntity, ...
            did2.convert.registeredTerm(loc.node, loc.name), [], ...
            'SessionId', char(sessionId), 'CreationTimestamp', char(datestamp));
        bathEntity = partIds.part;
        partId = partIds.part;
    end
end
% [one bath shape]: the stimulator is the instrument, as NDI's vetaBath writes
bath = did2.build.statement('manipulation', bathEntity, variable, [], ...
    'TimeReferenceIds', {anchorId}, 'ValueId', did2.document.idOf(f), ...
    'InstrumentId', char(stimulatorId), ...
    'Id', char(bathId), o{:}, 'ValueKind', 'formulation');
% and its epoch, handed on for epochMint to re-point the anchor at
epochString = '';
if isfield(v1Body, 'epochid') && isstruct(v1Body.epochid) ...
        && isfield(v1Body.epochid, 'epochid')
    epochString = charOrEmpty(v1Body.epochid.epochid);
end
[epochClock, clockSource] = stimulatorClock(clockByElementEpoch, stimulatorId, epochString);
% the bath's region part (its entity and the documents about it), handed on
% so epochMint, carrying the bath, drops the part only when no document
% that stays names it (VH-Lab/DID-matlab#682; [region parts]: shared)
partDocumentIds = cellfun(@(b) char(did2.document.idOf(b)), partBodies, ...
    'UniformOutput', false);
anchorInfo = struct('bath_id', char(bathId), 'anchor_id', anchorId, ...
    'session_id', char(sessionId), 'epoch_string', epochString, ...
    'epoch_clock', epochClock, 'clock_source', clockSource, ...
    'part_id', partId, 'part_document_ids', {partDocumentIds});
bodies = [{bath}, bodies];
if ~isempty(partBodies)
    bodies = [bodies, partBodies];
elseif located
    bodies{end+1} = makeLocationObs(v1Body, subjectId, anchorId, loc);
end
end

function result = carryBaths(result, bodies, notes)
%CARRYBATHS [one-reading quick answers] Q2 (Jess Haley, 2026-10-26): each
%   v1 source in BODIES (stamped 'did_v1') joins RESULT.migrated, carried
%   whole as v1, with a passthrough record (input_index 0: the quarantine
%   keeps no input index) and its `carried_as_v1` note merged into
%   RESULT.summary.migration_notes. The note buffer is reset first: the
%   v1_to_v2 call above has already reset it, and its own notes are not
%   this batch's.
if isempty(bodies)
    return;
end
did2.convert.reportNote('reset');
for k = 1:numel(bodies)
    b = bodies{k};
    id = char(baseField(b, 'id', ''));
    result.migrated{end+1} = did2.document(b);
    rec = struct('input_index', 0, 'id', id, 'class_name', 'stimulus_bath', 'body', b);
    if isfield(result, 'passthrough') && isstruct(result.passthrough)
        result.passthrough(end+1) = rec;
    else
        result.passthrough = rec;
    end
    % carry-register: carry-155 carry-157 carry-180 (carry-180: a bath
    %   carried because a term it names is not registered, [bath with an
    %   unregistered term carry row], Jess Haley, 2026-11-30)
    did2.convert.reportNote('carried_as_v1', 'stimulus_bath', id, notes{k});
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

function s = bathEpochString(v1Body)
%BATHEPOCHSTRING The bath's v1 epochid.epochid ('' when it names none).
s = '';
if isfield(v1Body, 'epochid') && isstruct(v1Body.epochid) ...
        && isfield(v1Body.epochid, 'epochid')
    s = charOrEmpty(v1Body.epochid.epochid);
end
end

function a = emptyBathAnchors()
% the time model (did-schema #306): also the bath's id, its documents and its
% v1 source, for epochMint's R4 re-pointing or carry
a = struct('anchor_id', {}, 'session_id', {}, 'epoch_string', {}, 'epoch_clock', {}, ...
    'bath_id', {}, 'document_ids', {}, 'v1_body', {}, ...
    'part_id', {}, 'part_document_ids', {});
end

function s = charOrEmpty(x)
s = '';
if ischar(x) || (isstring(x) && isscalar(x))
    s = char(x);
end
end

function idx = indexElementEpochClocks(migrated)
%INDEXELEMENTEPOCHCLOCKS '<element id>|<epoch string>' -> the clock string, as
%   NDI's bodyResolver epochClockOfElement reads an element_epoch's
%   `epoch_clock`: here an `acquisition_epoch` (+migrators_j/element_epoch: the
%   clock names of acquisition_epoch.clocks, joined by ',', as v1 wrote
%   epoch_clock) or a v1 `element_epoch` pass 1 carried. The first document
%   naming a key wins, as there.
idx = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:numel(migrated)
    try
        cn = migrated{k}.className();
        if ~any(strcmp(cn, {'acquisition_epoch', 'element_epoch'})); continue; end
        b = migrated{k}.toStruct();
        el = depFrom(docDeps(migrated{k}), 'element_id');
        es = '';
        if isfield(b, 'epochid') && isstruct(b.epochid) && isfield(b.epochid, 'epochid')
            es = charOrEmpty(b.epochid.epochid);
        end
        if isempty(el) || isempty(es); continue; end
        clk = '';
        if strcmp(cn, 'acquisition_epoch')
            if isfield(b, 'acquisition_epoch') && isstruct(b.acquisition_epoch) ...
                    && isfield(b.acquisition_epoch, 'clocks') && isstruct(b.acquisition_epoch.clocks)
                c = b.acquisition_epoch.clocks;
                names = cell(1, numel(c));
                for j = 1:numel(c)
                    if isfield(c(j), 'name'); names{j} = charOrEmpty(c(j).name); end
                end
                clk = strjoin(names(~cellfun(@isempty, names)), ',');
            end
        elseif isfield(b, 'element_epoch') && isstruct(b.element_epoch) ...
                && isfield(b.element_epoch, 'epoch_clock')
            clk = charOrEmpty(b.element_epoch.epoch_clock);
        end
        key = [el '|' es];
        if ~isempty(clk) && ~isKey(idx, key)
            idx(key) = clk;
        end
    catch
        % unreadable: not indexed (the bath then takes the default clock,
        % counted in bath_clocks_defaulted)
    end
end
end

function [clock, source] = stimulatorClock(idx, stimulatorId, epochString)
% the stimulator's clock for that epoch; SOURCE 'element_epoch' when its
% element_epoch gives it, else 'ingested_epochtable' when the ingested epoch
% table does ([bath clock from the ingested epoch table], Jess Haley,
% 2026-12-18). IDX is struct('records', <element_epoch map>, 'ingested',
% <indexIngestedEpochTables>). With neither the clock is '' and SOURCE
% 'none': [one-reading quick answers] Q2 (Jess Haley, 2026-10-26) carries
% such a bath (carry-157) rather than defaulting to 'dev_local_time' ([no
% invented values]), so the main loop never assembles a bath with an epoch
% string on SOURCE 'none'.
clock = '';
source = 'none';
if isempty(epochString)
    return;
end
key = [char(stimulatorId) '|' char(epochString)];
if isKey(idx.records, key)
    clock = idx.records(key);
    source = 'element_epoch';
    return;
end
c = ingestedEpochClock(idx.ingested, char(stimulatorId), char(epochString));
if ~isempty(c)
    clock = c;
    source = 'ingested_epochtable';
end
end

% ===================== the ingested epoch table ============================

function ing = indexIngestedEpochTables(migrated)
%INDEXINGESTEDEPOCHTABLES The ingested epoch table chain of the batch, as
%   NDI's bodyResolver indexes it (indexGraph, `ingested`):
%     .probeMaps  '<session_id>|<epoch_id>' -> cell of the epochfiles_ingested
%                 blocks of that epoch (pass 1's v1 hand-ons, base.session_id)
%     .readers    filenavigator_id -> cell of the daqreader_ids of the v1
%                 daqsystems naming it (did2.convert.rigFileKinds('systems'),
%                 and any v1 daqsystem in MIGRATED)
%     .tables     '<daqreader_id>|<epoch id>' -> cell of the
%                 daqreader_epochdata_ingested blocks (every
%                 daqreader_*_epochdata_ingested hand-on: recognised by the
%                 block, as NDI recognises it)
ing = struct( ...
    'probeMaps', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'readers',   containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'tables',    containers.Map('KeyType', 'char', 'ValueType', 'any'));
try
    S = did2.convert.rigFileKinds('systems');
catch
    S = struct('navigator_id', {}, 'reader_id', {});
end
for k = 1:numel(S)
    ing.readers = appendUnique(ing.readers, charOrEmpty(S(k).navigator_id), ...
        charOrEmpty(S(k).reader_id));
end
for k = 1:numel(migrated)
    try
        b = migrated{k}.toStruct();
        if ~isstruct(b) || ~isscalar(b)
            continue;
        end
        if isfield(b, 'epochfiles_ingested') && isstruct(b.epochfiles_ingested)
            ep = '';
            if isfield(b.epochfiles_ingested, 'epoch_id')
                ep = charOrEmpty(b.epochfiles_ingested.epoch_id);
            end
            sid = charOrEmpty(baseField(b, 'session_id', ''));
            if ~isempty(ep) && ~isempty(sid)
                ing.probeMaps = appendTo(ing.probeMaps, [sid '|' ep], b);
            end
        elseif isfield(b, 'daqsystem')
            ing.readers = appendUnique(ing.readers, dependencyValue(b, 'filenavigator_id'), ...
                dependencyValue(b, 'daqreader_id'));
        elseif isfield(b, 'daqreader_epochdata_ingested')
            rd = dependencyValue(b, 'daqreader_id');
            ep = bathEpochString(b);
            if ~isempty(rd) && ~isempty(ep)
                ing.tables = appendTo(ing.tables, [rd '|' ep], b);
            end
        end
    catch
        % unreadable: not indexed (a bath it would have clocked is carried,
        % carry-157, and counted in baths_carried_no_clock)
    end
end
end

function m = appendTo(m, key, v)
if isKey(m, key)
    c = m(key);
    c{end+1} = v;
    m(key) = c;
else
    m(key) = {v};
end
end

function m = appendUnique(m, key, v)
if isempty(key) || isempty(v)
    return;
end
if isKey(m, key)
    c = m(key);
    if ~any(strcmp(c, v))
        c{end+1} = v;
        m(key) = c;
    end
else
    m(key) = {v};
end
end

function clock = ingestedEpochClock(ing, elementId, epochId)
%INGESTEDEPOCHCLOCK The clock the ingested epoch table gives the stimulator's
%   epoch ('' when none does), read as NDI's bodyResolver ingestedEpochClock
%   reads it: the stimulator (did2.convert.probemapSubjects 'probe': its v1
%   session, name, reference, type) -> the epochfiles_ingested of that epoch
%   in that session whose epochprobemap has a row with that name, reference
%   and type -> the daqsystems naming that filenavigator -> their daqreader
%   -> that reader's daqreader_*_epochdata_ingested for the epoch ->
%   epochtable.epochclock. Of the clocks found: 'dev_local_time' if named,
%   else the one clock if all name only one, else ''.
clock = '';
try
    p = did2.convert.probemapSubjects('probe', elementId);
catch
    p = [];
end
if isempty(p) || isempty(p.name) || isempty(p.session_id)
    return;
end
key = [p.session_id '|' epochId];
if ~isKey(ing.probeMaps, key)
    return;
end
found = {};
maps = ing.probeMaps(key);
for k = 1:numel(maps)
    m = maps{k};
    if ~probeMapNames(m.epochfiles_ingested, p.name, p.reference, p.type)
        continue;
    end
    nav = dependencyValue(m, 'filenavigator_id');
    if isempty(nav) || ~isKey(ing.readers, nav)
        continue;
    end
    readers = ing.readers(nav);
    for r = 1:numel(readers)
        tkey = [readers{r} '|' epochId];
        if ~isKey(ing.tables, tkey)
            continue;
        end
        tables = ing.tables(tkey);
        for t = 1:numel(tables)
            found = [found, epochTableClocks(tables{t})]; %#ok<AGROW>
        end
    end
end
found = unique(found(~cellfun(@isempty, found)));
if any(strcmp(found, 'dev_local_time'))
    clock = 'dev_local_time';
elseif numel(found) == 1
    clock = found{1};
end
end

function tf = probeMapNames(block, name, ref, typ)
% True when an epochprobemap (v1 text: a tab-separated table whose header
% names the columns, as ndi.epoch.epochprobemap_daqsystem writes it; or a
% struct array with name / reference / type fields) has a row for the probe;
% NDI's bodyResolver probeMapNames.
tf = false;
if ~isfield(block, 'epochprobemap')
    return;
end
pm = block.epochprobemap;
if isstruct(pm)
    for k = 1:numel(pm)
        if strcmp(probeText(pm(k), 'name'), name) ...
                && strcmp(probeText(pm(k), 'reference'), ref) ...
                && strcmp(probeText(pm(k), 'type'), typ)
            tf = true;
            return;
        end
    end
    return;
end
if ~(ischar(pm) || (isstring(pm) && isscalar(pm)))
    return;
end
lines = regexp(char(pm), '\r?\n', 'split');
lines = lines(~cellfun(@(x) isempty(strtrim(x)), lines));
if numel(lines) < 2
    return;
end
header = strtrim(strsplit(lines{1}, sprintf('\t')));
iName = find(strcmp(header, 'name'), 1);
iRef  = find(strcmp(header, 'reference'), 1);
iType = find(strcmp(header, 'type'), 1);
if isempty(iName) || isempty(iRef) || isempty(iType)
    return;
end
for k = 2:numel(lines)
    cols = strtrim(strsplit(lines{k}, sprintf('\t')));
    if numel(cols) < max([iName iRef iType])
        continue;
    end
    if strcmp(cols{iName}, name) && strcmp(cols{iRef}, ref) && strcmp(cols{iType}, typ)
        tf = true;
        return;
    end
end
end

function t = probeText(s, f)
% a struct probe-map row's field as text (a number as an integer's int2str)
t = '';
if ~isfield(s, f)
    return;
end
v = s.(f);
if ischar(v) || (isstring(v) && isscalar(v))
    t = strtrim(char(v));
elseif isnumeric(v) && isscalar(v)
    t = num2str(v);
end
end

function clocks = epochTableClocks(body)
% the clock names of a daqreader_*_epochdata_ingested body's epochtable, as a
% row cell of char (jsondecode gives a cell for a JSON string array)
clocks = {};
blk = body.daqreader_epochdata_ingested;
if ~isstruct(blk) || ~isfield(blk, 'epochtable') || ~isstruct(blk.epochtable) ...
        || ~isfield(blk.epochtable, 'epochclock')
    return;
end
raw = blk.epochtable.epochclock;
if ischar(raw)
    clocks = {raw};
elseif isstring(raw)
    clocks = cellstr(raw(:)');
elseif iscell(raw)
    for k = 1:numel(raw)
        if ischar(raw{k}) || (isstring(raw{k}) && isscalar(raw{k}))
            clocks{end+1} = char(raw{k}); %#ok<AGROW>
        end
    end
end
end

function tf = isGenericBath(loc)
%ISGENERICBATH The whole-prep / whole-slice bath location: a name 'bath', the
%   node NCIm:C0179246 compared as a CURIE key, or a registry term labelled
%   'bath' -- +migrators_j/private/jTreatmentRoute's test, restated here because
%   a private function is not callable from this package.
node = strtrim(char(loc.node));
name = strtrim(char(loc.name));
tf = strcmpi(name, 'bath');
if ~tf && ~isempty(node)
    tf = strcmpi(curieKeyOf(node), curieKeyOf('NCIm:C0179246'));
end
if ~tf
    r = did2.convert.registeredTerm(node, name);
    tf = strcmpi(strtrim(r.name), 'bath');
end
end

function k = curieKeyOf(node)
try
    k = char(did2.schema.curieKey(node));
catch
    k = lower(node);
end
end

function obs = makeLocationObs(v1Body, subjectId, anchorId, loc)
datestamp = baseField(v1Body, 'datestamp', '');
if isempty(datestamp); datestamp = did2.convert.migrationTime(); end
obs = did2.build.statement('observation', char(subjectId), ...
    did2.convert.registeredTerm('NCIT:C13717', 'Anatomic Site'), ...
    did2.convert.registeredTerm(loc.node, loc.name), ...
    'TimeReferenceIds', {anchorId}, ...
    'SessionId', char(baseField(v1Body, 'session_id', '')), ...
    'CreationTimestamp', char(datestamp), 'Validate', false, 'ValueKind', 'term');
end

function variable = bathSolutionVariable()
% [bath is two statements] / [bath solution minted]: every bath's variable, as
% the term registry holds it (did2.convert.registeredTerm)
variable = did2.convert.registeredTerm('EMPTY:0000409', 'bath solution');
end

function term = locationTerm(body)
term = struct('node', '', 'name', '');
if isfield(body, 'stimulus_bath') && isstruct(body.stimulus_bath) ...
        && isfield(body.stimulus_bath, 'location') ...
        && isstruct(body.stimulus_bath.location)
    loc = body.stimulus_bath.location;
    if isfield(loc, 'node');             term.node = loc.node;
    elseif isfield(loc, 'ontologyNode'); term.node = loc.ontologyNode; end
    if isfield(loc, 'name');             term.name = loc.name; end
end
end

function mixture = parseMixture(body)
%PARSEMIXTURE The bath's mixture_table rows, as NDI's writer serialises them:
%   a CSV with a HEADER row (ontologyName,name,value,ontologyUnit,unitName) and
%   double-quoted names that may hold commas ("sodium phosphate, monobasic,
%   anhydrous"). Each row is {chemical {node,name}, amount {source_value,
%   source_unit {node,name}}}; the header is not a row. (The pre-#88 reader
%   split on every comma and kept the header, which produced a chemical whose
%   node was the literal text "ontologyName".)
mixture = struct('chemical', {}, 'amount', {});
if ~(isfield(body, 'stimulus_bath') && isstruct(body.stimulus_bath) ...
        && isfield(body.stimulus_bath, 'mixture_table'))
    return;
end
raw = body.stimulus_bath.mixture_table;
if ~(ischar(raw) || (isstring(raw) && isscalar(raw)))
    return;
end
lines = regexp(char(raw), '\r?\n', 'split');
for i = 1:numel(lines)
    line = strtrim(lines{i});
    if isempty(line); continue; end
    cols = regexp(line, '("([^"]|"")*"|[^,]*)(,|$)', 'tokens');
    cols = cellfun(@(c) unquote(c{1}), cols, 'UniformOutput', false);
    if numel(cols) == 4 && endsWith(line, ',')
        % an empty last column (no unitName): the pattern does not match the
        % empty field at the end, and the row was dropped unseen; it is a row
        % with no unit (a number with no unit is a gap, [bath concentration
        % prefixes convert to molar])
        cols{5} = '';
    end
    if numel(cols) < 5 || isempty(cols{1}); continue; end
    if strcmpi(cols{1}, 'ontologyName'); continue; end      % the header row
    chemical = struct('node', cols{1}, 'name', cols{2});
    amount = struct('source_value', str2double(cols{3}), ...
        'source_unit', struct('node', cols{4}, 'name', cols{5}), 'approximate', false);
    mixture(end+1) = struct('chemical', chemical, 'amount', amount); %#ok<AGROW>
end
end

function rows = unreadUnitRows(body)
%UNREADUNITROWS The mixture rows whose unit the generic stage does not read
%   ([Dab bath units are Dabrowska's], Jess Haley, 2026-11-03): "osm" and
%   "saturation", compared by the row's unit name, edge blanks aside. Each as
%   'name: value unit'; {} when none.
UNREAD = {'osm', 'saturation'};
rows = {};
mixture = parseMixture(body);
for i = 1:numel(mixture)
    u = strtrim(char(mixture(i).amount.source_unit.name));
    if any(strcmp(u, UNREAD))
        rows{end+1} = sprintf('%s: %s %s', mixture(i).chemical.name, ...
            num2str(mixture(i).amount.source_value, 17), u); %#ok<AGROW>
    end
end
end

function rows = unparsedConcentrationRows(body)
%UNPARSEDCONCENTRATIONROWS The ingredient rows (not a pH, osm or osmolarity
%   row, which are the formulation's own fields) that state a finite number
%   and a unit that prefixedValue cannot read as molar ([bath concentration
%   prefixes convert to molar], Jess Haley, 2026-11-12). A row whose unit
%   unreadUnitRows already names ("osm", "saturation") is left to it. Each as
%   'name: value unit'; {} when none.
rows = {};
mixture = parseMixture(body);
for i = 1:numel(mixture)
    chem = mixture(i).chemical;
    a = mixture(i).amount;
    if isempty(chem.node) && isempty(chem.name)
        continue;
    end
    if any(strcmpi(strtrim(chem.name), {'pH', 'osm', 'osmolarity'}))
        continue;
    end
    u = strtrim(char(a.source_unit.name));
    if ~isfinite(a.source_value) || isempty(u) || any(strcmp(u, {'osm', 'saturation'}))
        continue;
    end
    [~, ok] = prefixedValue(a.source_value, u, 'molar');
    if ~ok
        rows{end+1} = sprintf('%s: %s %s', chem.name, ...
            num2str(a.source_value, 17), u); %#ok<AGROW>
    end
end
end

function [v, ok] = prefixedValue(value, spelling, base)
%PREFIXEDVALUE VALUE in SPELLING, converted to the unit BASE ('molar': moles
%   per litre; 'osmolar': osmoles per litre) when SPELLING is BASE with a known
%   SI prefix ([bath concentration prefixes convert to molar], Decided by Jess
%   Haley, 2026-11-12: arithmetic only). OK is false, and V [], for any other
%   spelling. A symbol is read case-sensitively (mM is millimolar; MM is
%   not), a word ignoring case:
%     molar    M, mol/L, mol/l, molar, Molar; with a prefix: mM, uM (or the
%              micro sign or mu), nM,
%              pM, fM, kM, mmol/L, millimolar, micromolar, ...
%     osmolar  Osm/L, Osm/l, osmol/L, osmol/l, OsM, osmolar; with a prefix:
%              mOsm/L, mOsM, milliosmolar, ... (a bare Osm or mOsm states no
%              volume, and is not read)
%   The number is divided by 10^n for a prefix below one (mM: /1e3), so the
%   result is the double nearest the exact quotient.
v = [];
ok = false;
s = strtrim(char(string(spelling)));
if isempty(s) || ~isnumeric(value) || ~isscalar(value)
    return;
end
% symbol prefix, word prefix, power of ten
P = { ...
    '',             '',       0; ...
    'k',            'kilo',   3; ...
    'm',            'milli', -3; ...
    'u',            'micro', -6; ...
    char(181),      '',      -6; ...   % micro sign
    char(956),      '',      -6; ...   % Greek small mu
    'n',            'nano',  -9; ...
    'p',            'pico', -12; ...
    'f',            'femto', -15; ...
    'a',            'atto', -18};
switch base
    case 'molar'
        symbols = {'M', 'mol/L', 'mol/l'};
        word = 'molar';
    case 'osmolar'
        symbols = {'Osm/L', 'Osm/l', 'osmol/L', 'osmol/l', 'OsM'};
        word = 'osmolar';
    otherwise
        return;
end
e = [];
for k = 1:size(P, 1)
    if any(strcmp(s, strcat(P{k, 1}, symbols))) ...
            || ((k == 1 || ~isempty(P{k, 2})) && strcmpi(s, [P{k, 2} word]))
        e = P{k, 3};
        break;
    end
end
if isempty(e)
    return;
end
value = double(value);
if e < 0
    v = value / 10^(-e);
else
    v = value * 10^e;
end
ok = true;
end

function t = unquote(t)
t = strtrim(t);
if numel(t) >= 2 && t(1) == '"' && t(end) == '"'
    t = strrep(t(2:end-1), '""', '"');
end
end
function tf = isDeferredBath(qEntry)
tf = false;
if isfield(qEntry, 'class_name') && strcmp(qEntry.class_name, 'stimulus_bath')
    tf = true;
    return;
end
if isfield(qEntry, 'reason') && ischar(qEntry.reason)
    tf = contains(qEntry.reason, 'needsSessionContext') ...
        || contains(qEntry.reason, 'NDI layer');
end
end

function deps = docDeps(doc)
deps = [];
try
    deps = doc.get('depends_on');
catch
end
end

function v = depFrom(deps, name)
v = '';
for k = 1:numel(deps)
    d = deps(k);
    if isfield(d, 'name') && strcmp(d.name, name)
        if isfield(d, 'value') && ~isempty(d.value); v = char(d.value);
        elseif isfield(d, 'document_id') && ~isempty(d.document_id); v = char(d.document_id); end
        return;
    end
end
end

function v = dependencyValue(body, name)
v = '';
if isfield(body, 'depends_on') && isstruct(body.depends_on)
    for k = 1:numel(body.depends_on)
        d = body.depends_on(k);
        if isfield(d, 'name') && strcmp(d.name, name)
            if isfield(d, 'value'); v = char(d.value);
            elseif isfield(d, 'document_id'); v = char(d.document_id); end
            return;
        end
    end
end
end

function v = baseField(body, name, default)
if strcmp(name, 'id') && ~isempty(did2.document.idOf(body))
    v = did2.document.idOf(body);   % either layout: `id` flat, `base.id` nested
    return;
end
v = default;
if isfield(body, 'base') && isstruct(body.base) && isfield(body.base, name)
    v = body.base.(name);
end
end

function summary = recountSummary(result)
summary = result.summary;
summary.migrated_count = numel(result.migrated);
summary.quarantine_count = numel(result.quarantine);
byClass = struct();
for k = 1:numel(result.migrated)
    name = result.migrated{k}.className();
    fieldName = matlab.lang.makeValidName(name);
    if isfield(byClass, fieldName)
        byClass.(fieldName) = byClass.(fieldName) + 1;
    else
        byClass.(fieldName) = 1;
    end
end
summary.by_class = byClass;
end
