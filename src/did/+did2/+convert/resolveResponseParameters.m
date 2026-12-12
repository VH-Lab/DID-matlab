function [result, report] = resolveResponseParameters(result, options)
%RESOLVERESPONSEPARAMETERS Turn each stimulus-response parameters document into a shared `method`.
%
%   [RESULT, REPORT] = did2.convert.resolveResponseParameters(RESULT) takes the
%   struct returned by did2.convert.v1_to_v2 (after the sibling post-passes) and
%   performs the SECOND HALF of #61 -- the half a single-document migrator
%   cannot do. REPORT is also attached as RESULT.response_parameters_fold, so a
%   caller that ignores the second output still carries the measurement.
%
%   ---------------------------------------------------------------------
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   Read by tools/batch_pass_declarations.py and, across the repo boundary, by
%   DID-schema tools/coverage.py, which credits the completion ladder from it.
%   A pass carrying no declaration is an ERROR there, never an empty set.
%
%   BATCH-PASS-CONSUMES: stimulus_response_scalar_parameters_basic
%   BATCH-PASS-EMITS: stimulus_response_scalar_parameters_basic -> document:
%       method
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py derives and checks the
%   pass order from these; [migration reliability practices] (c), Jess Haley,
%   2026-10-26). Read from this file's code, class by class.
%   BATCH-PASS-READS: stimulus_response_scalar_parameters_basic,
%       calculation(harmonic_component), observation(recording per epoch),
%       relative_time_reference(epoch anchor)
%   BATCH-PASS-ADDS: method(response parameters)
%   BATCH-PASS-CHANGES: calculation(harmonic_component)
%   BATCH-PASS-REMOVES: stimulus_response_scalar_parameters_basic
%
%   `inline` IS NOT A SOFTER `document`, AND THE DISTINCTION IS THE THIRD OF
%   THE THREE EMISSION SHAPES row 107 names. The destination is the
%   `subject_interaction.method_parameters` BLOCK, written at :328 onto the
%   response document, with the `method_parameters_id` edge dropped at :329 --
%   no document is minted, and none may be, because subject_interaction.json
%   says a statement carries the inline field OR the edge, NEVER BOTH. The
%   class `method_parameters` nonetheless EXISTS in the built set
%   (schemas/V_eta/stable/method_parameters.json), which is what makes it the
%   decided target the ledger checks the emission against.
%
%   THIS PASS NOW DELETES the source documents THIS run's own edge-walk proves
%   unreferenced (team, 2026-08-21 -- the verify-before-delete, armed PER
%   DOCUMENT so nothing is deleted on the strength of the sample; see the walk
%   at the end of the file). A parameters document anything still points at is
%   KEPT. Until 2026-08-21 it deleted nothing and only MEASURED the eligible
%   count; that gate is now armed conditionally rather than pending.
%   ---------------------------------------------------------------------
%
%   STATUS: WRITTEN 2026-08-11 IN A CONTAINER WITH NO MATLAB. NOT ONE LINE OF
%   THIS FILE HAS BEEN EXECUTED. test-migrators-quick.yml is the first thing
%   with an opinion. Said here rather than in a commit message because a header
%   is what the next reader sees.
%
%   ---------------------------------------------------------------------
%   did-schema #88 AND JESS'S DECISION "b" (2026-10-21). READ THIS FIRST.
%   ---------------------------------------------------------------------
%   Decided by Jess Haley, 2026-10-21 ("b"): a v1
%   `stimulus_response_scalar_parameters_basic` becomes ONE standalone `method`
%   document per source parameters document (id PRESERVED), shared by every
%   response that used it; each response keeps `method_id` pointing at it, with
%   no inline method. So this pass NO LONGER INLINES and NO LONGER DELETES:
%     the response    a `calculation` whose value kind is `harmonic_component`;
%                     left exactly as pass 1 emitted it (edge `method_id`)
%     the parameters  each `stimulus_response_scalar_parameters_basic` is
%                     REPLACED IN PLACE by `method {term, parameters}` with the
%                     same id, so every `method_id` keeps resolving; the term
%                     is EDAM:operation_2945 "Data analysis" ([data analysis
%                     is the general method], Jess Haley, 2026-10-30; the app
%                     `ndi.app.stimulus.tuning_response` before)
%     the knobs       one `{variable, <one value form>}` entry each, the
%                     variable a label of the v1 field name (jParameterList's
%                     convention). A writer-empty `[]` knob takes the meaning
%                     NDI defines for it (Jess Haley, 2026-10-21, "c"):
%                     prestimulus_normalization -> 0 (left out since [fixed
%                     writer values not written], Jess Haley, 2026-11-03, as
%                     is a `temporalfreqfunc` equal to the writer's fixed
%                     'ndi.fun.stimulustemporalfrequency'), prestimulus_time
%                     -> left out; all counted in `knobs_empty_ndi_defined`. Any other
%                     empty knob is not stated and is counted in
%                     `knobs_empty_not_stated`.
%     the check       `freq_response` is still compared with the harmonic of
%                     EVERY response using the document; any disagreement
%                     leaves the parameters document unconverted
%     the counters    `methods_minted` replaces `inlined`;
%                     `parameters_documents_deleted` is 0 by construction
%   The prose below is the history of the inline design and is superseded
%   wherever it says "inline", "drop the edge" or "delete".
%
%   ---------------------------------------------------------------------
%   THE SPIKE-TIMES INPUT, AND `isspike` (Jess Haley, 2026-11-12)
%   ---------------------------------------------------------------------
%   [response computed from the spike times]: a migrated stimulus response
%   (the harmonic_component calculation) also lists, as an `input_id`, the
%   spike-times observation of its unit for the MATCHING EPOCH: the
%   `observation` whose value kind is `time` and whose variable is GO:0001508
%   "action potential", about a sorted unit (did2.convert.isSpikeTimesObservation;
%   [spike times share one variable, the subject decides], Jess Haley,
%   2026-11-30: the same variable about the animal is a probe's spike-time
%   recording, not a unit's train), about the same
%   entity (`entity_id`), whose time anchor names the same epoch entity as the
%   response's own anchor. Those observations are minted from the unit's
%   element_epoch by did2.convert.resolveEpochProbemap, after the migrator, so
%   the edge is added here (the declared READS above put this pass after it).
%   The response's epoch is the referent of its anchor (the epoch entity
%   epochMint mints from `element_epochid`; the stimulator's epoch equals it,
%   [response links: epoch rebuilt, control as input]). A response with no
%   matching observation (its anchor names no epoch, or no spike-times
%   observation of its unit is on that epoch) is listed in the run's migration
%   report, `inputs_not_found` (input 'spike times'), and counted
%   (`spike_input_not_found`); two or more matching observations are listed
%   the same way and counted apart (`spike_input_ambiguous`): never guessed.
%   Then (the same decision, 2) v1 `isspike` is NOT written as a method
%   parameter: the round trip rebuilds it, 1 when the responses using the
%   method have the spike-times input and 0 when they do not
%   (did2.convert.roundtrip.stimulus_response_scalar_parameters_basic). A
%   parameters document whose `isspike` disagrees with those inputs (or states
%   none, or not 0 or 1) is not converted: it stays v1, carried, and counted
%   (`refused_isspike_disagrees`). A parameters document NO converted
%   response uses has no input to rebuild `isspike` from. It was written as a
%   method parameter until [isspike no longer built] (Decided by Jess Haley,
%   2026-11-30, did-schema did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#378 item (i) D4: pass 1 stops building
%   the `isspike` method parameter for a method no converted response uses);
%   now no `isspike` parameter is ever built, and such a document that states
%   an isspike value stays v1, carried, and counted
%   (`refused_isspike_no_converted_user`; carrying it is Proposed (not
%   decided)). One that NOTHING refers to and that has an
%   identical used twin is not migrated at all (ORPHANED SETTINGS, below). `spiketrain_dt` stays ("bin width", EMPTY:0000308). The
%   method keeps the parameters document's id, so method ids stay what they
%   were and every response's `method_id` still names its shared method.
%
%   ---------------------------------------------------------------------
%   ORPHANED SETTINGS (Jess Haley, 2026-11-12)
%   ---------------------------------------------------------------------
%   [orphaned response settings are an accepted loss]: a parameters document
%   referred to by no document (no edge of any document in the batch names
%   it: the walk `referencedIds`) for which a USED parameters document (one
%   some document's edge names) of the same session has identical values in
%   all six fields (temporalfreqfunc, freq_response, prestimulus_time,
%   prestimulus_normalization, isspike, spiketrain_dt; a field one states and
%   the other does not is not identical) is NOT migrated: it is removed from
%   the batch, listed in the run's migration report `known_v1_defects`
%   (did2.convert.migrationReport 'notMigrated': id, class and the reason
%   "orphaned settings, identical to a used one, nothing refers to it"),
%   recorded in RESULT.not_migrated ({id, class_name, reason, decision,
%   twin_id}), and counted (`orphans_dropped_identical_twin`);
%   did2.convert.roundtrip.wholeBatch counts its id as an ACCEPTED LOSS.
%   An unreferenced parameters document with NO identical used twin is not
%   covered by the decision: it is converted as before (a method; one that
%   states an isspike value is carried instead, [isspike no longer built],
%   above) and counted apart (`orphans_kept_no_identical_twin`).
%   `orphans_seen` is their denominator (= the two together). The
%   `parameters_documents_*` sharing counters are read before the drop, over
%   every parameters document seen.
%
%   ---------------------------------------------------------------------
%   THE SIGNED MODEL, AND WHICH LINE OF IT THIS FILE IS
%   ---------------------------------------------------------------------
%   V_eta_stimulus_response_model_plan.md, TEAM-SIGN-OFF [stimulus response],
%   jess@walthamdatascience.com / 2026-08-08:
%
%       stimulus_response_scalar_parameters_basic  FOLD -> method_parameters
%                                                  (inline); id dropped
%
%   and that document's BUILD section, verbatim: *"One migrator plus one
%   resolver pass. A single-document migrator cannot inline the parameters -- it
%   cannot follow `stimulus_response_scalar_parameters_id` -- but the mechanism
%   exists: `did2.convert.resolveDeferredBaths` resolves deferred documents
%   against the migrated batch with no live session. Same shape here."*
%
%   The migrator half is +migrators_j/stimulus_response_scalar.m, which re-homes
%   the v1 edge onto `subject_interaction.method_parameters_id` and leaves the
%   inline field empty. THIS pass reads the referenced document out of the
%   migrated batch, writes the five run knobs INLINE, and REMOVES the edge --
%   because subject_interaction.json says, in the schema's own words, "A
%   statement carries the inline `method_parameters` field OR this edge, NEVER
%   BOTH (team, 2026-08-09)".
%
%   ---------------------------------------------------------------------
%   THE VERIFY-BEFORE-DELETE, NOW ARMED PER DOCUMENT (team, 2026-08-21).
%   ---------------------------------------------------------------------
%   The plan requires a corpus verify-before-delete before the parameters
%   documents may go, the same gate the ensemble fold got. (11,440 of them, and
%   10,124 responses, across five corpora -- test-code.yml run #257 / 0458dae,
%   2026-07-29, quoted from the plan's own corpus table. Those figures are a
%   SAMPLE and a year-old one; this pass reports what it actually saw and every
%   number below comes from the batch in hand, never from that table.) The team
%   armed the delete PER DOCUMENT: rather than a global flip once "our corpora
%   read 0 referenced" -- which would trust the sample -- this pass deletes ONLY
%   the `stimulus_response_scalar_parameters_basic` documents THIS run's own edge
%   walk proves unreferenced, and KEEPS any a real document still points at. A
%   dataset that references one is self-protecting: its edge lands in
%   `referenced` and the source stays. So the numbers it needs are still
%   measured, and now acted on for the eligible subset:
%
%       parameters_documents_seen              the denominator
%       parameters_documents_referenced_after  still pointed at -> KEPT
%       parameters_documents_unreferenced_after  eligible
%       parameters_documents_deleted           actually removed this run
%
%   `unreferenced_after` is computed by walking EVERY edge of EVERY migrated
%   document -- not by assuming this pass removed the only referent -- so the
%   deletion rests on a per-document measurement, never on the sample.
%
%   ---------------------------------------------------------------------
%   THE FIVE FIELDS, AND WHY `freq_response` IS NOT ONE OF THEM
%   ---------------------------------------------------------------------
%   The plan's mapping splits the source document's six fields two ways:
%
%       temporalfreqfunc, prestimulus_time, prestimulus_normalization,
%       isspike, spiketrain_dt          -> method_parameters (inline)
%       response_type + freq_response   -> value.harmonic
%
%   `freq_response` is the harmonic NUMBER, and the migrator has already put it
%   on `harmonic_component.value.harmonic` (via `response_type`, which the
%   writer derives from it two lines earlier -- tuning_response.m:262-266).
%   Copying it into `method_parameters` as well would store one fact in two
%   places, which is the drift surface the plan's own OPEN 3 records against
%   `tuning_curve`. So it is NOT copied -- and it is not ignored either: it is
%   CHECKED against the leaf's harmonic, and a disagreement REFUSES the inline
%   rather than picking a winner. A disagreement would mean the writer-derived
%   identity this whole fold rests on has broken somewhere, and the honest
%   response to that is to stop, not to guess.
%
%   EMPTY VALUES ARE COPIED, NOT SKIPPED. `prestimulus_time` and
%   `prestimulus_normalization` are `[]` at the writer (tuning_response.m:174-175)
%   on every document ever written, and the plan's own worked example shows them
%   inlined as `[]`. Dropping them would make "the writer's default was in
%   force" and "nobody recorded this" the same shape -- and the second is a
%   claim the source never made.
%
%   ---------------------------------------------------------------------
%   WHAT IT REFUSES, AND WHY EACH REFUSAL IS COUNTED RATHER THAN SILENT
%   ---------------------------------------------------------------------
%     no `method_parameters_id` on the leaf   -> leaves_without_edge (not a
%                                                refusal: a leaf whose source
%                                                had no parameters edge is
%                                                complete as it stands)
%     the referenced document is not in batch -> refused_not_in_batch
%     two documents claim that id             -> refused_ambiguous
%     it is there but of the wrong class      -> refused_wrong_class
%     it carries none of the five fields      -> refused_no_fields
%     the leaf already has inline parameters  -> refused_inline_present
%     freq_response ~= value.harmonic         -> refused_harmonic_mismatch
%     a setting the name table does not hold  -> refused_unknown_setting
%       ([parameter names map by table], Jess Haley, 2026-10-27: v1
%       settings names become v2 method parameter variables through
%       did2.convert.tuningNames; "a v1 name missing from the table carries
%       the document": the parameters document stays v1)
%
%   A refused leaf is LEFT EXACTLY AS PASS 1 EMITTED IT -- edge intact, document
%   intact. Refusing costs nothing: the edge still resolves, and the state the
%   corpus is green in today is the state a refusal preserves.
%
%   ---------------------------------------------------------------------
%   WHY `leaves_seen` IS EXPECTED TO BE 0 ON EVERY CORPUS TODAY
%   ---------------------------------------------------------------------
%   AND WHY THAT MUST NOT READ AS "NOTHING TO DO". +migrators_j/
%   stimulus_response_scalar.m carries an EPOCH GATE: when the v1 body has an
%   `element_epochid` string but `jEpochDocId` answers '' -- which it does for
%   every did_v1 document by construction, and the writer sets that string
%   unconditionally -- the fold is SUPPRESSED and the document passes through
%   whole. So pass 1 emits no harmonic_component calculation on real corpora
%   until #60 stamps the `epoch_id` edge.
%
%   A pass whose every counter is 0 is exactly the shape this project keeps
%   getting burned by, so the report separates the two readings itself:
%
%       leaves_seen                     0   nothing to inline
%       suppressed_responses_seen       N   ...because THIS many v1 responses
%                                           are still passing through unfolded
%
%   (N is whatever the batch holds. The plan's table put it at 10,124 over five
%   corpora in 2026-07, which is an illustration of the SHAPE, not a prediction
%   of any run's output.)
%
%   `suppressed_responses_seen` counts surviving `stimulus_response_scalar`
%   documents in the batch. Zero leaves beside a non-zero suppression count is
%   "blocked upstream"; zero beside zero is "this corpus has no responses"; and
%   a non-zero `leaves_seen` with `inlined` at 0 is a real defect in this file.
%   Those three used to be one number.
%
%   ---------------------------------------------------------------------
%   ITS EFFECT ON THE 0-QUARANTINE GATE, STATED RATHER THAN DISCOVERED
%   ---------------------------------------------------------------------
%   TODAY: NONE, and for a reason that is structural rather than lucky. With no
%   leaf in the batch `changedIdx` is empty, the re-validation block never runs,
%   and not one document is touched -- so wiring this pass into the corpus
%   harnesses cannot move a corpus that is currently green at 0 quarantined.
%
%   ONCE #60 OPENS THE GATE: a rebuilt body that fails validation is appended to
%   `quarantine` WHILE THE ORIGINAL STAYS IN `migrated` -- identical to
%   did2.convert.resolveSessionAnchors, deliberately. Nothing is lost, and the
%   0-quarantine gate goes RED. That is the intended behaviour and not a
%   regression to route around: an inline that the schema rejects is a defect in
%   this file, and `fold_quarantined` names it in the report so the cause is not
%   a mystery. The alternative -- swallow it and leave the document unfolded --
%   is a pass that quietly does nothing, which is the defect this project keeps
%   paying for.
%
%   Options (name-value), mirroring the sibling passes:
%     Validate       (1,1 logical, default true)  validate the changed bodies
%     SchemaCache    ([] or a did2.schema.cache)  override the shared cache
%     TargetVersion  (1,:) char, default 'V_eta'  the only target accepted
%
%   See also: did2.convert.v1_to_v2,
%   did2.convert.epochMint, did2.convert.resolveDeferredBaths,
%   did2.convert.migrators_j.stimulus_response_scalar,
%   did2.convert.migrators_j.stimulus_response_scalar_parameters_basic.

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
% did2.build.unregisteredTerms('-collect') is on). [early migration pieces
% fixed] item 3 (Jess Haley, 2026-10-26, did-schema
% did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486): the check stays on
% during migration. Until then this pass turned the check off
% (VH-Lab/DID-matlab#526 measured it): the run knobs it writes as method
% parameters (method.parameters(k).variable, by name with no node, through
% did2.convert.tuningNames) included "isspike", which no registry row holds;
% since [isspike no longer built] (Jess Haley, 2026-11-30) no "isspike"
% parameter is built.
% [V2 builder refuses retired] holds here too: strictMode 'RetiredClasses' is
% left as the caller set it (armed by default), so no step of the migration
% builds a document of a retire class. Its exception for the generic migration
% (2026-10-24) is removed by [retired classes leave V2] step (4) (Jess Haley,
% 2026-10-25), once the corpora showed nothing needs it.

% DENOMINATOR FIRST, and unconditionally. Every field is defined before a single
% document is read, so "did not run" (ran == false, every counter 0) and "ran
% and found nothing" (ran == true, every counter 0) are different readings of
% the same struct rather than the same reading. Operating Rule 5.
report = struct( ...
    'documents_inspected',                     0, ...
    'documents_unreadable',                    0, ...
    'leaves_seen',                             0, ...
    'leaves_with_edge',                        0, ...
    'leaves_without_edge',                     0, ...
    'suppressed_responses_seen',               0, ...
    'parameters_documents_seen',               0, ...
    'leaves_already_on_method',                0, ...
    'methods_minted',                          0, ...
    'fields_copied',                           0, ...
    'knobs_empty_not_stated',                  0, ...
    'knobs_empty_ndi_defined',                 0, ...
    'harmonic_checked',                        0, ...
    'harmonic_uncheckable',                    0, ...
    'refused_not_in_batch',                    0, ...
    'refused_ambiguous',                       0, ...
    'refused_wrong_class',                     0, ...
    'refused_no_fields',                       0, ...
    'refused_inline_present',                  0, ...
    'refused_harmonic_mismatch',               0, ...
    'refused_unknown_setting',                 0, ...
    'refused_total',                           0, ...
    'fold_quarantined',                        0, ...
    'parameters_documents_referenced_after',   0, ...
    'parameters_documents_unreferenced_after', 0, ...
    'parameters_documents_deleted',            0, ...   % never: converted in place
    ... % [response computed from the spike times] (Jess Haley, 2026-11-12)
    'spike_observations_seen',                 0, ...
    'spike_input_linked',                      0, ...
    'spike_input_already_linked',              0, ...
    'spike_input_not_found',                   0, ...
    'spike_input_ambiguous',                   0, ...
    'spike_input_link_quarantined',            0, ...
    'isspike_rebuilt_from_inputs',             0, ...
    'refused_isspike_no_converted_user',       0, ...
    'refused_isspike_disagrees',               0, ...
    ... % [orphaned response settings are an accepted loss] (Jess Haley, 2026-11-12)
    'orphans_seen',                            0, ...
    'orphans_dropped_identical_twin',          0, ...
    'orphans_kept_no_identical_twin',          0, ...
    ... % [mean+F1 is derived from mean and F1] (Jess Haley, 2026-12-01)
    'derived_responses_seen',                  0, ...
    'ran',                                     false);
result.response_parameters_fold = report;

if ~isfield(result, 'migrated') || isempty(result.migrated)
    report.ran = true;
    result.response_parameters_fold = report;
    return;
end
report.ran = true;

DIRECTION  = 'calculation';            % did-schema #88: direction class ...
VALUE_KIND = 'harmonic_component';     % ... plus this value-kind mixin
% [data analysis is the general method] (Jess Haley, 2026-10-30, did-schema
% V_eta_go_forward_class_audit.md): the general term, as the migrator writes it
METHOD_TERM = did2.convert.registeredTerm('EDAM:operation_2945', 'Data analysis');
METHOD = 'method';
PARAMS = 'stimulus_response_scalar_parameters_basic';
SOURCE = 'stimulus_response_scalar';
% The five run knobs, in the plan's own order. `freq_response` is deliberately
% absent -- see the header.
KNOBS = {'temporalfreqfunc', 'prestimulus_time', 'prestimulus_normalization', ...
    'isspike', 'spiketrain_dt'};

docs = result.migrated;
n = numel(docs);
report.documents_inspected = n;

% --- read every document once ---------------------------------------------
% A document this cannot read is COUNTED, never dropped.
bodies    = cell(1, n);
classes   = repmat({''}, 1, n);
isLeaf    = false(1, n);
docIds    = repmat({''}, 1, n);
for k = 1:n
    try
        b = docs{k}.toStruct();
        bodies{k}  = b;
        classes{k} = classNameOf(b);
        % did2.convert.statementKind: the #88 direction + mixin (it also reads
        % a pre-port document's joined class name that way)
        [leafDir, leafKind] = did2.convert.statementKind(b);
        isLeaf(k)  = strcmp(leafDir, DIRECTION) && strcmp(leafKind, VALUE_KIND);
        % [mean+F1 is derived from mean and F1] (Decided by Jess Haley,
        % 2026-12-01, did-schema did_v2_go_forward_class_audit.md;
        % did-schema#437): a 'mean+F1' response is derived from the mean and
        % F1 responses its inputs name, not measured. It is not a leaf here:
        % it gets no spike-times input, and it is not a user of its
        % parameters document in the freq_response and isspike checks, which
        % are about the F1 response that document was made for
        % (did2.convert.isDerivedResponse)
        if isLeaf(k) && did2.convert.isDerivedResponse(b)
            isLeaf(k) = false;
            report.derived_responses_seen = report.derived_responses_seen + 1;
        end
        docIds{k}  = baseField(b, 'id');
    catch
        report.documents_unreadable = report.documents_unreadable + 1;
    end
end

% --- index the batch by base.id, with a COUNT so a duplicate is refused ------
byId    = containers.Map('KeyType', 'char', 'ValueType', 'double');
idCount = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:n
    % CLASS COUNTING FIRST, and NOT under the id guard below. An earlier draft
    % had both inside one `if ~isempty(id)`, so a document with no readable
    % `base.id` would have been missing from `parameters_documents_seen` --
    % silently shrinking the denominator of the verify-before-delete gate, which
    % is the one number here that a deletion would be justified by.
    if strcmp(classes{k}, PARAMS)
        report.parameters_documents_seen = report.parameters_documents_seen + 1;
    elseif strcmp(classes{k}, SOURCE)
        % A v1 response that pass 1 did NOT fold -- the epoch gate. See header.
        report.suppressed_responses_seen = report.suppressed_responses_seen + 1;
    end
    id = docIds{k};
    if isempty(id); continue; end
    if isKey(idCount, id)
        idCount(id) = idCount(id) + 1;
    else
        idCount(id) = 1;
        byId(id) = k;
    end
end

% --- [response computed from the spike times] (Jess Haley, 2026-11-12) ------
% Each response's spike-times input: the spike-times observation of its unit
% (same entity_id) whose anchor names the epoch the response's anchor names.
hasSpike = false(1, n);
[docs, bodies, hasSpike, report] = linkSpikeInputs(docs, bodies, classes, ...
    docIds, isLeaf, hasSpike, report, options);
if report.spike_input_linked > 0
    result.migrated = docs;
    result.summary = recountSummary(result);
end

% --- which responses point at which parameters document --------------------
% The responses are NOT changed by this pass (Jess Haley, 2026-10-21, "b"):
% each keeps its `method_id`, no inline method. This walk only finds, per
% parameters document, the responses that use it -- for the harmonic check.
refsTo = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:n
    if ~isLeaf(k); continue; end
    report.leaves_seen = report.leaves_seen + 1;
    b = bodies{k};
    paramId = depValue(b, 'method_id');
    if isempty(paramId)
        report.leaves_without_edge = report.leaves_without_edge + 1;
        continue;
    end
    report.leaves_with_edge = report.leaves_with_edge + 1;
    if ~isKey(byId, paramId)
        report.refused_not_in_batch = report.refused_not_in_batch + 1;
        continue;
    end
    if idCount(paramId) > 1
        report.refused_ambiguous = report.refused_ambiguous + 1;
        continue;
    end
    cls = classes{byId(paramId)};
    if strcmp(cls, METHOD)
        % already a method document (a re-run): nothing to do for this edge
        report.leaves_already_on_method = report.leaves_already_on_method + 1;
        continue;
    end
    if ~strcmp(cls, PARAMS)
        report.refused_wrong_class = report.refused_wrong_class + 1;
        continue;
    end
    if isKey(refsTo, paramId)
        refsTo(paramId) = [refsTo(paramId), k];
    else
        refsTo(paramId) = k;
    end
end

% --- who points at each parameters document --------------------------------
% Measured over every edge of every document, not inferred.
referenced = referencedIds(bodies);

% --- [orphaned response settings are an accepted loss] (Jess Haley, 2026-11-12)
% an unreferenced parameters document with an identical used twin in its
% session is not migrated (dropped below, after the conversion)
[dropMask, twinOf, report] = orphansWithTwin(bodies, classes, docIds, ...
    referenced, PARAMS, report);

% --- one `method` document per parameters document, id PRESERVED ------------
changedIdx = [];
rebuilt = {};
% Per-changed-body counts, banked and only ADDED TO THE REPORT once the body
% has actually landed in `migrated` -- a counter measuring outcome, not intent.
copiedPer = [];
emptyPer = [];
definedPer = [];
droppedPer = false(1, 0);
for k = 1:n
    if ~strcmp(classes{k}, PARAMS); continue; end
    if dropMask(k); continue; end   % an orphan with an identical used twin
    pid = docIds{k};
    pBlk = blockOf(bodies{k}, PARAMS);
    users = [];
    if ~isempty(pid) && isKey(refsTo, pid); users = refsTo(pid); end

    % NEVER BOTH. A response carrying an inline method BESIDE the edge already
    % breaks the schema's rule; which of the two is authoritative is not this
    % pass's call, so the parameters document is left as it is.
    inlineSeen = false;
    for u = users
        m = blockField(bodies{u}, 'interaction', 'method');
        if isstruct(m) && ~isempty(m) && ~isempty(fieldnames(m))
            inlineSeen = true;
        end
    end
    if inlineSeen
        report.refused_inline_present = report.refused_inline_present + 1;
        continue;
    end

    % freq_response vs every user's value.harmonic. Checked, never copied: the
    % writer dedups parameters documents by freq_response, so every response
    % sharing one must agree with it.
    mismatch = false;
    for u = users
        [verdict, checked] = harmonicAgrees(bodies{u}, pBlk);
        if checked
            report.harmonic_checked = report.harmonic_checked + 1;
        else
            report.harmonic_uncheckable = report.harmonic_uncheckable + 1;
        end
        if ~verdict; mismatch = true; end
    end
    if mismatch
        report.refused_harmonic_mismatch = report.refused_harmonic_mismatch + 1;
        continue;
    end

    if ~isempty(unknownSettings(pBlk, KNOBS))
        % [parameter names map by table] (Jess Haley, 2026-10-27)
        report.refused_unknown_setting = report.refused_unknown_setting + 1;
        continue;
    end
    % [isspike no longer built] (Decided by Jess Haley, 2026-11-30, did-schema
    % did_v2_go_forward_class_audit.md; Waltham-Data-Science/did-schema#378
    % item (i) D4): `isspike` is never built as a method parameter. The knobs
    % are built without it (before, they were built with it and built again
    % without it, so a used method built an "isspike" term it then dropped:
    % 20211116 273, Soph 1,680+ built, 0 kept, Test code run 45938412942 and
    % Soph run 45943752706); ISSPIKESTATED says whether the source states a
    % value, which counts as a setting for the test below, as it did.
    [params, copied, emptied, defined, isspikeStated, isspikeEmpty] = ...
        knobsOf(pBlk, KNOBS, {'isspike'});
    if copied + isspikeStated == 0
        % A method with no settings records nothing the source said.
        report.refused_no_fields = report.refused_no_fields + 1;
        continue;
    end

    % [response computed from the spike times] (2): `isspike` is not written
    % when it is what the responses' inputs rebuild; one that disagrees stays
    % v1.
    dropIsspike = false;
    if ~isempty(users)
        [agrees, why] = isspikeAgrees(pBlk, hasSpike(users));
        if ~agrees
            report.refused_isspike_disagrees = report.refused_isspike_disagrees + 1;
            % carry-register: none (a reason the team has not registered yet)
            did2.convert.reportNote('carried_as_v1', PARAMS, pid, ['unplaced: ' why ...
                ' ([response computed from the spike times]: isspike is rebuilt ' ...
                'from the inputs of the responses that use the method)']);
            continue;
        end
        % (when isspike was its only stated setting the method states no
        % parameter: method.parameters may be empty, and isspike is rebuilt
        % from the inputs)
        dropIsspike = true;
    elseif isspikeStated > 0
        % [isspike no longer built] (Jess Haley, 2026-11-30): a method NO
        % converted response uses has no input to rebuild `isspike` from, and
        % pass 1 no longer builds it (it was written as a method parameter
        % before, `isspike_written_no_converted_user`). So the parameters
        % document is not converted: it stays v1, carried, and counted
        % (`refused_isspike_no_converted_user`), so its value is not lost.
        % (Carrying it, rather than converting it without its isspike, is
        % Proposed (not decided).)
        report.refused_isspike_no_converted_user = ...
            report.refused_isspike_no_converted_user + 1;
        % carry-register: none (a reason the team has not registered yet)
        did2.convert.reportNote('carried_as_v1', PARAMS, pid, ['unplaced: ' ...
            'isspike, and no converted response uses the method to rebuild it ' ...
            'from ([isspike no longer built])']);
        continue;
    else
        % no converted user and no isspike value: nothing to rebuild, nothing
        % lost; an empty isspike is counted as an unstated knob, as before
        emptied = emptied + isspikeEmpty;
    end

    sid = depValue(bodies{k}, 'session_id');
    if isempty(sid); sid = baseField(bodies{k}, 'session_id'); end
    % a stated session: noted outside the body (did2.convert.sessionLedger)
    if isempty(sid); sid = did2.convert.sessionLedger('lookup', bodies{k}); end
    ts = baseField(bodies{k}, 'creation_timestamp');
    if isempty(ts); ts = baseField(bodies{k}, 'datestamp'); end
    % [v1 name goes to the class's own name field] (Decided by Jess Haley,
    % 2026-10-27, did-schema V_eta_go_forward_class_audit.md): a non-empty v1
    % base.name is written to `method.name`, as v1 wrote it; an empty one
    % writes nothing. did2.convert.roundtrip.stimulus_response_scalar_parameters_basic
    % rebuilds base.name from it.
    mdoc = did2.build.method(METHOD_TERM, params, ...
        'Name', baseField(bodies{k}, 'name'), ...
        'SessionId', sid, 'Id', pid, 'CreationTimestamp', ts, 'Validate', false);

    rebuilt{end+1} = mdoc;       %#ok<AGROW>
    changedIdx(end+1) = k;       %#ok<AGROW>
    droppedPer(end+1) = dropIsspike; %#ok<AGROW>
    copiedPer(end+1) = copied;   %#ok<AGROW>
    emptyPer(end+1) = emptied;   %#ok<AGROW>
    definedPer(end+1) = defined; %#ok<AGROW>
end

report.refused_total = report.refused_not_in_batch ...
    + report.refused_ambiguous ...
    + report.refused_wrong_class ...
    + report.refused_no_fields ...
    + report.refused_inline_present ...
    + report.refused_harmonic_mismatch ...
    + report.refused_unknown_setting ...
    + report.refused_isspike_disagrees ...
    + report.refused_isspike_no_converted_user;

if ~isempty(changedIdx)
    % --- validate through the same door every other pass uses --------------
    % A body that cannot validate lands in `quarantine` and the ORIGINAL
    % parameters document is kept, so a bad conversion degrades to "not
    % converted" rather than to a lost document.
    out = did2.convert.v1_to_v2(rebuilt, ...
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

    % Match on base.id (preserved), not on position.
    producedById = containers.Map('KeyType', 'char', 'ValueType', 'double');
    for j = 1:numel(out.migrated)
        try
            producedById(did2.document.idOf(out.migrated{j})) = j;
        catch
        end
    end
    for j = 1:numel(changedIdx)
        id = docIds{changedIdx(j)};
        if ~isempty(id) && isKey(producedById, id)
            docs{changedIdx(j)} = out.migrated{producedById(id)};
            report.methods_minted = report.methods_minted + 1;
            report.fields_copied = report.fields_copied + copiedPer(j);
            report.knobs_empty_not_stated = ...
                report.knobs_empty_not_stated + emptyPer(j);
            report.knobs_empty_ndi_defined = ...
                report.knobs_empty_ndi_defined + definedPer(j);
            report.isspike_rebuilt_from_inputs = ...
                report.isspike_rebuilt_from_inputs + droppedPer(j);
        end
    end

    result.migrated = docs;
    result.summary = recountSummary(result);
end

% --- who still points at each parameters document --------------------------
% (the walk above.) A used parameters document is CONVERTED IN PLACE (id
% preserved), never deleted, so these are evidence about sharing:
% `referenced_after` counts the parameters documents some response (or
% anything else) uses; `unreferenced_after` the rest, the orphans dropped
% below among them (orphans_seen).
for k = 1:n
    if ~strcmp(classes{k}, PARAMS); continue; end
    if ~isempty(docIds{k}) && isKey(referenced, docIds{k})
        report.parameters_documents_referenced_after = ...
            report.parameters_documents_referenced_after + 1;
    else
        report.parameters_documents_unreferenced_after = ...
            report.parameters_documents_unreferenced_after + 1;
    end
end

% --- the orphans with an identical used twin: not migrated, listed ----------
if any(dropMask)
    REASON = 'orphaned settings, identical to a used one, nothing refers to it';
    DECISION = '[orphaned response settings are an accepted loss] (Jess Haley, 2026-11-12)';
    rows = struct('id', {}, 'class_name', {}, 'reason', {}, 'decision', {}, 'twin_id', {});
    for k = find(dropMask)
        % listed after the pass's own v1_to_v2 calls, so none of them begins
        % a run that forgets it
        did2.convert.migrationReport('notMigrated', docIds{k}, PARAMS, REASON);
        rows(end+1) = struct('id', docIds{k}, 'class_name', PARAMS, ...
            'reason', REASON, 'decision', DECISION, 'twin_id', twinOf{k}); %#ok<AGROW>
    end
    if isfield(result, 'not_migrated') && ~isempty(result.not_migrated)
        result.not_migrated = [reshape(result.not_migrated, 1, []), rows];
    else
        result.not_migrated = rows;
    end
    result.migrated = docs(~dropMask);
    result.summary = recountSummary(result);
end

result.response_parameters_fold = report;
end

% ===================== orphaned settings ===================================

function referenced = referencedIds(bodies)
%REFERENCEDIDS Every id some edge (depends_on, any of its spellings) of some
%   body in BODIES names.
referenced = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(bodies)
    b = bodies{k};
    if ~isstruct(b) || ~isfield(b, 'depends_on') || ~isstruct(b.depends_on)
        continue;
    end
    deps = b.depends_on;
    for d = 1:numel(deps)
        v = depEntryValue(deps(d));
        if ~isempty(v); referenced(v) = true; end
    end
end
end

function [dropMask, twinOf, report] = orphansWithTwin(bodies, classes, docIds, ...
        referenced, PARAMS, report)
%ORPHANSWITHTWIN [orphaned response settings are an accepted loss] (Jess
%   Haley, 2026-11-12): DROPMASK(k) is true for a parameters document no edge
%   names (an orphan) when a parameters document some edge does name (used),
%   in the same session, has identical values in all six v1 fields; TWINOF{k}
%   is that used document's id. Counts orphans_seen,
%   orphans_dropped_identical_twin and orphans_kept_no_identical_twin.
n = numel(bodies);
dropMask = false(1, n);
twinOf = repmat({''}, 1, n);
used = containers.Map('KeyType', 'char', 'ValueType', 'any');   % session -> {id, settings}
orphans = [];
for k = 1:n
    if ~strcmp(classes{k}, PARAMS) || isempty(docIds{k})
        continue;
    end
    if isKey(referenced, docIds{k})
        sid = sessionOf(bodies{k});
        if isempty(sid); continue; end
        e = {docIds{k}, sixSettings(blockOf(bodies{k}, PARAMS))};
        if isKey(used, sid)
            used(sid) = [used(sid); e];
        else
            used(sid) = e;
        end
    else
        orphans(end+1) = k; %#ok<AGROW>
    end
end
report.orphans_seen = numel(orphans);
for k = orphans
    sid = sessionOf(bodies{k});
    twin = '';
    if ~isempty(sid) && isKey(used, sid)
        mine = sixSettings(blockOf(bodies{k}, PARAMS));
        cands = used(sid);
        for c = 1:size(cands, 1)
            if isequaln(cands{c, 2}, mine)
                twin = cands{c, 1};
                break;
            end
        end
    end
    if isempty(twin)
        report.orphans_kept_no_identical_twin = report.orphans_kept_no_identical_twin + 1;
    else
        dropMask(k) = true;
        twinOf{k} = twin;
        report.orphans_dropped_identical_twin = report.orphans_dropped_identical_twin + 1;
    end
end
end

function s = sixSettings(pBlk)
%SIXSETTINGS The six v1 settings of a parameters block, each {stated, value}
%   (snake_case, then camelCase): a field one document states and another
%   does not is not identical.
SIX = {'temporalfreqfunc', 'freq_response', 'prestimulus_time', ...
    'prestimulus_normalization', 'isspike', 'spiketrain_dt'};
s = cell(2, numel(SIX));
for k = 1:numel(SIX)
    name = SIX{k};
    camel = toCamel(name);
    if isstruct(pBlk) && isfield(pBlk, name)
        s(:, k) = {true; pBlk.(name)};
    elseif isstruct(pBlk) && isfield(pBlk, camel)
        s(:, k) = {true; pBlk.(camel)};
    else
        s(:, k) = {false; []};
    end
end
end

function sid = sessionOf(b)
sid = depValue(b, 'session_id');
if isempty(sid); sid = baseField(b, 'session_id'); end
% a stated session: noted outside the body (did2.convert.sessionLedger)
if isempty(sid); sid = did2.convert.sessionLedger('lookup', b); end
end

% ===================== the spike-times input ===============================

function [docs, bodies, hasSpike, report] = linkSpikeInputs(docs, bodies, ...
        classes, docIds, isLeaf, hasSpike, report, options)
%LINKSPIKEINPUTS [response computed from the spike times] (Jess Haley,
%   2026-11-12): add to each response (a LEAF) its unit's spike-times
%   observation for its epoch as an `input_id`; list a response with none (or
%   with more than one) in the migration report. HASSPIKE(k) is true for a
%   response that has the input afterwards.
n = numel(bodies);
SPIKE_INPUT = 'spike times';
% anchor id -> the document it names (the epoch entity, for an epoch anchor)
anchorReferent = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:n
    if strcmp(classes{k}, 'relative_time_reference') && ~isempty(docIds{k})
        r = depValue(bodies{k}, 'referent_id');
        if ~isempty(r); anchorReferent(docIds{k}) = r; end
    elseif strcmp(classes{k}, 'time_reference') && ~isempty(docIds{k})
        % the time model (did-schema #306): an epoch's time names its epoch
        % by frame_id
        r = depValue(bodies{k}, 'frame_id');
        if ~isempty(r); anchorReferent(docIds{k}) = r; end
    end
end
% the batch's entities by id: a spike-time observation is a unit's train
% only when its subject is a sorted unit ([spike times share one variable,
% the subject decides], Jess Haley, 2026-11-30, did-schema
% docs/plans/did_v2_go_forward_class_audit.md;
% did2.convert.isSpikeTimesObservation)
entityById = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:n
    if strcmp(classes{k}, 'entity') && ~isempty(docIds{k})
        entityById(docIds{k}) = bodies{k};
    end
end
% entity|epoch -> the spike-times observations of that unit on that epoch
byUnitEpoch = containers.Map('KeyType', 'char', 'ValueType', 'any');
spikeObsIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:n
    if isempty(docIds{k}) || ~did2.convert.isSpikeTimesObservation(bodies{k}, entityById)
        continue;
    end
    report.spike_observations_seen = report.spike_observations_seen + 1;
    spikeObsIds(docIds{k}) = true;
    ent = depValue(bodies{k}, 'entity_id');
    tr = depValue(bodies{k}, 'time_reference_id');
    if isempty(ent) || isempty(tr) || ~isKey(anchorReferent, tr)
        continue;
    end
    key = [ent '|' anchorReferent(tr)];
    if isKey(byUnitEpoch, key)
        byUnitEpoch(key) = [byUnitEpoch(key), docIds(k)];
    else
        byUnitEpoch(key) = docIds(k);
    end
end

linkIdx = [];
linked = {};
for k = find(isLeaf)
    b = bodies{k};
    ins = depValues(b, 'input_id');
    if any(cellfun(@(x) isKey(spikeObsIds, x), ins))
        hasSpike(k) = true;   % a re-run: already linked
        report.spike_input_already_linked = report.spike_input_already_linked + 1;
        continue;
    end
    ent = depValue(b, 'entity_id');
    tr = depValue(b, 'time_reference_id');
    epoch = '';
    if ~isempty(tr) && isKey(anchorReferent, tr); epoch = anchorReferent(tr); end
    hits = {};
    if ~isempty(ent) && ~isempty(epoch) && isKey(byUnitEpoch, [ent '|' epoch])
        hits = byUnitEpoch([ent '|' epoch]);
    end
    if numel(hits) == 1
        linkIdx(end+1) = k; %#ok<AGROW>
        linked{end+1} = addEdge(b, 'input_id', hits{1}); %#ok<AGROW>
        continue;
    end
    if isempty(hits)
        report.spike_input_not_found = report.spike_input_not_found + 1;
        if isempty(epoch)
            why = 'its time anchor names no epoch, so no epoch''s spike times can match it';
        else
            why = sprintf(['no spike-times observation (observation, value kind time, ' ...
                'GO:0001508 "action potential") of its unit %s is on its epoch %s'], ent, epoch);
        end
    else
        report.spike_input_ambiguous = report.spike_input_ambiguous + 1;
        why = sprintf(['%d spike-times observations of its unit %s are on its epoch %s ' ...
            '(%s): not guessed'], numel(hits), ent, epoch, strjoin(hits, ', '));
    end
    did2.convert.migrationReport('inputNotFound', docIds{k}, classes{k}, SPIKE_INPUT, ...
        [why ' ([response computed from the spike times])']);
end
if isempty(linkIdx)
    return;
end
% validated through the same door as every other rebuilt body; one that does
% not validate is kept as it was, counted
out = did2.convert.v1_to_v2(linked, ...
    'Validate',      options.Validate, ...
    'SchemaCache',   options.SchemaCache, ...
    'TargetVersion', options.TargetVersion);
producedById = containers.Map('KeyType', 'char', 'ValueType', 'double');
for j = 1:numel(out.migrated)
    try
        producedById(did2.document.idOf(out.migrated{j})) = j;
    catch
    end
end
for j = 1:numel(linkIdx)
    k = linkIdx(j);
    if isKey(producedById, docIds{k})
        docs{k} = out.migrated{producedById(docIds{k})};
        bodies{k} = docs{k}.toStruct();
        hasSpike(k) = true;
        report.spike_input_linked = report.spike_input_linked + 1;
    else
        report.spike_input_link_quarantined = report.spike_input_link_quarantined + 1;
        did2.convert.migrationReport('inputNotFound', docIds{k}, classes{k}, SPIKE_INPUT, ...
            ['its spike-times input was found but the response did not validate ' ...
            'with it, so it is kept without it ([response computed from the spike times])']);
    end
end
end

function [agrees, why] = isspikeAgrees(pBlk, usersHaveSpike)
%ISSPIKEAGREES Does the parameters document's `isspike` say what the inputs
%   of the responses using it rebuild ([response computed from the spike
%   times] (2), Jess Haley, 2026-11-12): 1 when each has the spike-times
%   input, 0 when none has? WHY says how it disagrees.
agrees = false;
why = '';
v = numField(pBlk, {'isspike', 'isSpike'});
if ~hasKnob(pBlk, 'isspike')
    why = 'it states no isspike';
    return;
end
if ~(isnumeric(v) || islogical(v)) || ~isscalar(v) || ~any(double(v) == [0 1])
    why = sprintf('isspike %s is not 0 or 1', jsonText(v));
    return;
end
nWith = nnz(usersHaveSpike);
nAll = numel(usersHaveSpike);
if double(v) == 1 && nWith == nAll
    agrees = true;
elseif double(v) == 0 && nWith == 0
    agrees = true;
else
    why = sprintf(['isspike %d, but %d of the %d responses using it have the ' ...
        'spike-times input'], double(v), nWith, nAll);
end
end

function tf = hasKnob(pBlk, name)
tf = isstruct(pBlk) && (isfield(pBlk, name) || isfield(pBlk, toCamel(name)));
end

function t = jsonText(v)
try
    t = char(jsonencode(v));
catch
    t = class(v);
end
end

function ids = depValues(b, name)
%DEPVALUES Every target of edge NAME (an edge may repeat), in order.
ids = {};
if ~isstruct(b) || ~isfield(b, 'depends_on') || ~isstruct(b.depends_on)
    return;
end
deps = b.depends_on;
for k = 1:numel(deps)
    if isfield(deps(k), 'name') && strcmp(char(deps(k).name), name)
        v = depEntryValue(deps(k));
        if ~isempty(v); ids{end+1} = v; end %#ok<AGROW>
    end
end
end

function b = addEdge(b, name, id)
%ADDEDGE B with one more NAME edge to ID, spelled as B's own edges are spelled
%   (resolveEpochProbemap's).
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

% ===================== the two comparisons =================================

function [agrees, checked] = harmonicAgrees(leafBody, pBlk)
%HARMONICAGREES Does the parameters document's `freq_response` match the leaf's
%   `harmonic_component.value.harmonic` (the value-kind block on #88)?
%
%   AGREES is true when they match OR when the comparison cannot be made;
%   CHECKED says which of those two it was, so "verified equal" and "could not
%   look" are separate numbers in the report instead of one reassuring one.
%   Returning true for uncheckable is deliberate: absence of `freq_response` is
%   not evidence of a mismatch, and refusing on it would strand documents for a
%   field the fold does not need.
agrees = true;
checked = false;
fr = numField(pBlk, {'freq_response', 'freqResponse'});
if isempty(fr) || ~isnumeric(fr) || ~isscalar(fr)
    return;
end
h = [];
if isFlatBody(leafBody)
    % flat: the kind cell, named for its kind ([a quantity cell is named for
    % its kind], Jess Haley, 2026-12-02), read through valueCellIn
    if ~isempty(did2.document.blockOf(leafBody, 'harmonic_component'))
        c = did2.schema.cache.shared().valueCellIn(leafBody);
        if isstruct(c) && isscalar(c) && isfield(c, 'harmonic'); h = c.harmonic; end
    end
elseif isfield(leafBody, 'harmonic_component') && isstruct(leafBody.harmonic_component) ...
        && isfield(leafBody.harmonic_component, 'value') ...
        && isstruct(leafBody.harmonic_component.value) ...
        && isfield(leafBody.harmonic_component.value, 'harmonic')
    h = leafBody.harmonic_component.value.harmonic;
end
if isempty(h) || ~isnumeric(h) || ~isscalar(h)
    return;
end
checked = true;
agrees = (double(fr) == double(h));
end

function [params, copied, emptied, defined, omittedStated, omittedEmpty] = knobsOf(pBlk, knobs, omit)
%KNOBSOF The run knobs as did-schema #88 `method.parameters` entries, in the
%   plan's order. Snake + camelCase fallback per the standing migrator lesson.
%   An ABSENT knob is skipped. A PRESENT-but-EMPTY one cannot be an entry (#88:
%   exactly one value form) and is counted in EMPTIED rather than copied (see
%   the #88 note in the header). A numeric/logical scalar is a `quantity`
%   (value, and the source as text); a char is `text`; anything else is
%   `text`, JSON-encoded -- the jParameterList convention.
%
%   EMPTY SETTINGS WITH A MEANING NDI DEFINES (Decided by Jess Haley,
%   2026-10-21, [empty response settings] "c"). The writer documents what `[]`
%   means for two knobs (NDI origin/main +ndi/+app/+stimulus/tuning_response.m,
%   the parameter table above `temporalfreqfunc = ...`):
%     prestimulus_normalization  "[] or 0) No normalization"  -> LEFT OUT
%                                (written as 0 until [fixed writer values not
%                                written], Jess Haley, 2026-11-03)
%     prestimulus_time           [] = no baseline period      -> LEFT OUT
%   and `temporalfreqfunc` equal to the writer's fixed
%   'ndi.fun.stimulustemporalfrequency' is LEFT OUT ([fixed writer values not
%   written]). All are counted in DEFINED, not EMPTIED. Never NaN. Any OTHER empty knob has no defined
%   meaning, is not stated, and is counted in EMPTIED.
%   NOT named `inline`: that was a MATLAB function name for two decades.
%
%   OMITTED KNOBS (a cell of knob names, optional): never built ([isspike no
%   longer built], Jess Haley, 2026-11-30: no term is built for them); one
%   the source states with a value is counted in OMITTEDSTATED, one it states
%   empty in OMITTEDEMPTY, and neither is in COPIED or EMPTIED.
if nargin < 3; omit = {}; end
params = [];
copied = 0;
emptied = 0;
defined = 0;
omittedStated = 0;
omittedEmpty = 0;
entries = {};
for k = 1:numel(knobs)
    name = knobs{k};
    camel = toCamel(name);
    if isfield(pBlk, name)
        v = pBlk.(name);
    elseif isfield(pBlk, camel)
        v = pBlk.(camel);
    else
        continue;
    end
    if any(strcmp(name, omit))
        if isempty(v)
            omittedEmpty = omittedEmpty + 1;
        else
            omittedStated = omittedStated + 1;
        end
        continue;
    end
    % [parameter names map by table] (Jess Haley, 2026-10-27)
    v2 = did2.convert.tuningNames('v2', name);
    var = did2.convert.registeredTerm('', v2);
    % [fixed writer values not written] (Decided by Jess Haley, 2026-11-03):
    % a setting whose value is the writer's fixed default is not written; the
    % round trip writes the default back. A value that differs is kept.
    if strcmp(name, 'temporalfreqfunc') && ischar(v) ...
            && strcmp(v, TEMPORAL_FREQUENCY_FUNCTION_DEFAULT())
        defined = defined + 1;
        continue;
    end
    if isempty(v)
        switch name
            case 'prestimulus_normalization'
                % [fixed writer values not written] (2026-11-03) supersedes
                % "written as 0" ([empty response settings] "c", 2026-10-21):
                % the writer's empty default is not written
                defined = defined + 1;
            case 'prestimulus_time'
                defined = defined + 1;      % no baseline period: left out
            otherwise
                emptied = emptied + 1;
        end
        continue;
    end
    if (isnumeric(v) || islogical(v)) && isscalar(v)
        % the source's number, as a number ([numeric shape details] (1))
        e = did2.build.parameter(var, 'Value', double(v), ...
            'SourceValue', double(v));
    elseif ischar(v) && isrow(v)
        e = did2.build.parameter(var, 'Text', v);
    elseif isstring(v) && isscalar(v)
        e = did2.build.parameter(var, 'Text', char(v));
    else
        e = did2.build.parameter(var, 'Text', char(jsonencode(v)));
    end
    entries{end+1} = e; %#ok<AGROW>
    copied = copied + 1;
end
if ~isempty(entries)
    params = did2.build.list(entries{:});
end
end

function v = TEMPORAL_FREQUENCY_FUNCTION_DEFAULT()
%TEMPORAL_FREQUENCY_FUNCTION_DEFAULT The value NDI's tuning writer always
%   writes for `temporalfreqfunc` (+ndi/+app/+stimulus/tuning_response.m:172);
%   did2.convert.roundtrip.stimulus_response_scalar_parameters_basic writes it
%   back.
v = 'ndi.fun.stimulustemporalfrequency';
end

function names = unknownSettings(pBlk, knobs)
%UNKNOWNSETTINGS The fields of the parameters block that hold a value and are
%   neither a knob the name table holds (snake or camelCase) nor
%   freq_response (checked against the harmonic, not a parameter).
names = {};
if ~isstruct(pBlk) || ~isscalar(pBlk)
    return;
end
inTable = knobs(cellfun(@(k) nthOutput2(k), knobs));
known = [inTable, cellfun(@toCamel, inTable, 'UniformOutput', false), ...
    {'freq_response', 'freqResponse'}];
fns = fieldnames(pBlk);
for k = 1:numel(fns)
    v = pBlk.(fns{k});
    if ~any(strcmp(fns{k}, known)) && ~isempty(v)
        names{end+1} = fns{k}; %#ok<AGROW>
    end
end
end

function found = nthOutput2(name)
[~, found] = did2.convert.tuningNames('v2', name);
end

function out = toCamel(name)
%TOCAMEL 'prestimulus_time' -> 'prestimulusTime'. No regexp: this is called once
%   per knob per document, and strsplit has no dialect.
parts = strsplit(name, '_');
out = parts{1};
for k = 2:numel(parts)
    p = parts{k};
    if isempty(p); continue; end
    p(1) = upper(p(1));
    out = [out p]; %#ok<AGROW>
end
end

% ===================== readers =========================================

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
if isFlatBody(b)
    % a flat document keeps base's `creation_timestamp` at its top level; any
    % other name ('session_id', 'datestamp', 'name') is not a base field there
    % both names: [document_creation_timestamp] renames it (siblings first)
    if strcmp(name, 'creation_timestamp')
        for f = {'creation_timestamp', 'document_creation_timestamp'}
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
% did2.document.idOf reads as flat (did-schema #414, [flat document layout is
% the target], Jess Haley, 2026-11-30). Every did_v1 document, and every v2
% document while did-schema has no "layout": "flat", is nested.
tf = isstruct(b) && isscalar(b) && ~isfield(b, 'base') && isfield(b, 'id');
end

function blk = blockOf(b, className)
blk = struct();
x = did2.document.blockOf(b, className);   % either layout; a v1 block as before
if isstruct(x) && isscalar(x)
    blk = x;
end
end

function v = blockField(b, className, fieldName)
v = [];
blk = blockOf(b, className);
if isfield(blk, fieldName); v = blk.(fieldName); end
end

function v = numField(blk, names)
v = [];
for k = 1:numel(names)
    if isstruct(blk) && isfield(blk, names{k})
        v = blk.(names{k});
        return;
    end
end
end

function v = depEntryValue(d)
%DEPENTRYVALUE One edge's target id, under any of the three live spellings.
%   Precedence copied from +did2/+validate/references.m: a body a migrator built
%   spells it `value`, a body through universalRenames spells it `document_id`.
v = '';
if ~isstruct(d); return; end
for key = {'document_id', 'value', 'id'}
    f = key{1};
    if isfield(d, f) && ~isempty(d.(f)) && (ischar(d.(f)) || isstring(d.(f)))
        v = char(d.(f));
        return;
    end
end
end

function v = depValue(b, name)
v = '';
if ~isstruct(b) || ~isfield(b, 'depends_on') || ~isstruct(b.depends_on)
    return;
end
deps = b.depends_on;
for k = 1:numel(deps)
    if isfield(deps(k), 'name') && strcmp(char(deps(k).name), name)
        v = depEntryValue(deps(k));
        return;
    end
end
end

function deps = dropDep(deps, name)
%DROPDEP Remove one edge from a depends_on struct array.
%   Indexed deletion rather than rebuilding by concatenation: a struct array
%   whose entries carry different field sets (`value` on some, `document_id` on
%   others) cannot be concatenated element-by-element, and this pass runs on
%   bodies from both stages of the pipeline.
if ~isstruct(deps) || isempty(deps); return; end
keep = true(1, numel(deps));
for k = 1:numel(deps)
    if isfield(deps(k), 'name') && strcmp(char(deps(k).name), name)
        keep(k) = false;
    end
end
deps = deps(keep);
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
