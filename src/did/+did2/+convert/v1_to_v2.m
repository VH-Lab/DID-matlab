function result = v1_to_v2(v1Bodies, options)
%V1_TO_V2 Convert did_v1 document bodies to V_eta (pass 1, per document).
%
%   RESULT = did2.convert.v1_to_v2(V1BODIES) takes one or more
%   did_v1-shaped document bodies (struct, struct array, cell array, or
%   JSON char) and routes each, by its v1 class (the v1 spelling, read
%   from the RAW document by did2.convert.v1read.readStamp), to exactly one
%   of these. No pass rewrites a v1 document before it is routed: Decided
%   by Jess Haley, 2026-10-26 [migrators read raw v1], "a migrator reads v1
%   exactly as v1 defines it"; did2.convert.universalRenames is deleted.
%
%     1. a class listed by did2.convert.rawV1Classes: its +migrators_j
%        migrator reads the RAW v1 document and writes v2.
%     2. a class listed by did2.convert.noMigratorCarryRows has no
%        migrator: it is carried whole as v1, the untouched v1 source,
%        citing its own carry register row (Decided by Jess Haley,
%        2026-10-31 [classes without a migrator carry as v1]; 2026-11-01
%        [last rename-pass classes] for hartley_reverse_correlation and
%        reverse_correlation).
%     3. `ensemble` and `generic_file` (LATER_STEP_CLASSES below):
%        checked against NDI's v1 template for the class (did2.validate.
%        v1Document) and handed on UNCHANGED, stamped did_v1, to the later
%        step that converts them (NDI's second pass for `ensemble`,
%        did2.convert.foldGenericFiles for `generic_file`); one holding a
%        field outside its template is carried under carry-100 (Decided by
%        Jess Haley, 2026-11-01 [ensemble and generic_file keep their
%        conversions], [ensemble and generic_file checked as v1]).
%        The classes whose migrator hands a document on unchanged to a
%        later BATCH pass (HAND_ON_CLASSES below) are handed on the same
%        way, exactly as v1 wrote them, stamped did_v1 (Decided by Jess
%        Haley, 2026-11-03 [handed-on are v1 as written]); what the batch
%        passes leave unconverted is carried at the end of the batch
%        ([handed-on classes carried at the end] (1), 2026-11-02). So is
%        EVERY v1 document a migrator returns unchanged, whatever its class
%        (`ontologyLabel`, `fileReference`, `imageStack`, ...): its
%        `datestamp` is not renamed, its `session_id` is not dropped and it
%        is not stamped did_v2 (Decided by Jess Haley, 2026-12-16
%        [unchanged passthroughs are v1 as written], did-schema
%        did_v2_go_forward_class_audit.md).
%     4. a section-only class standing alone (did2.convert.sectionOnlyClasses:
%        `app`, `calculator`, `epochid`, `ngrid`, `geneExpression`,
%        `imageStack_parameters`, ...; checked before every other route):
%        malformed, carried whole under carry-100 (Decided by Jess Haley,
%        2026-12-11 [section-only classes fold in]).
%     5. any other class: there is no migrator and no recorded decision, so
%        the document QUARANTINES (did2:convert:noMigrator). There is no
%        identity fallback ([early migration pieces fixed] (1), Jess Haley,
%        2026-10-26: "a class with no migrator is a recorded decision, not
%        an identity fallback").
%
%   Each converted (not carried) body is then validated as its migrator
%   emitted it: nothing pads class blocks or rewrites the superclass list
%   ([early migration pieces fixed] (2), Jess Haley, 2026-10-26: "the builder
%   produces a complete document").
%
%   Bodies that are already converted (document_class.schema_version is a
%   v2 stamp, 'did_v2' -- a stamp check, not a rank against 'V_eta', [early
%   migration pieces fixed] (4), Jess Haley, 2026-10-26 -- AND no v1-only
%   underscore-prefixed top-level markers; did2.convert.isAlreadyTarget)
%   skip the routing and
%   go straight to validate. Makes the converter
%   safely re-runnable so a partial normalisation or migration run can
%   resume after an interruption
%   without corrupting already-converted docs.
%
%   Documents that fail any step land in the quarantine table; nothing
%   is silently dropped.
%
%   The result struct has these fields:
%     migrated   - cell array of did2.document instances that survived
%                  every step.
%     quarantine - struct array with original_body (char, JSON-encoded
%                  input), class_name (char, the v1 class name as v1
%                  spells it, or '<unknown>' if reading the header failed),
%                  reason (char, the captured error message), and
%                  failed_at (UTC ISO-8601 timestamp).
%     passthrough - struct array, one per v1 document pass 1 emits
%                  unchanged (a migrator returned its input, a carry, or a
%                  class handed on to its later step): `input_index` (its
%                  position in V1BODIES), `id` (base.id), `class_name`, and
%                  `body` (the struct emitted for it). Report-only here; see
%                  ndi.migrate.local, which stamps the ones still unchanged at
%                  the end of the whole pipeline 'did_v1' ([passthrough stays
%                  v1: how]). `summary.passthrough_count` is its length.
%     summary    - struct with `total`, `migrated_count`,
%                  `quarantine_count`, and a `by_class` struct mapping
%                  each emitted class name to its migrated count.
%
%   Options (name-value):
%     Validate         (1,1 logical, default true) - validate each
%                      migrated document via
%                      did2.schema.cache.validateDocument. Validation
%                      failures route to quarantine.
%     SchemaCache      ([] or a did2.schema.cache handle, default []) -
%                      override the shared schema cache. Used by tests.
%     Verbose          (1,1 logical, default false) - print the
%                      end-of-run summary report to stdout.
%     CheckReferences  (1,1 logical, default false) - after the per-doc
%                      pipeline finishes, run did2.validate.references
%                      against the migrated batch. The result lands
%                      under result.references. Orphan edges are NOT
%                      routed to quarantine; the report lets callers
%                      decide how to react.
%     ReferenceDatabase (did2.database.sqlitedb or [], default []) -
%                      if supplied, references-check accepts edges
%                      that resolve to documents already stored in
%                      this DB (e.g. when ingesting an incremental
%                      batch on top of a populated database).
%     V1FileReader     (function handle or [], default []) - TEXT =
%                      READER(V1BODY, FILENAME): the bytes of a file a v1
%                      document attaches, for a migrator that must read it
%                      (did2.convert.v1Files; first: gene_list_mapping reads
%                      `mapping.tsv`, [key covariate index], [mapping rows
%                      counted, indices 0-based], Jess Haley, 2026-11-01).
%                      [] reads a local `file` location when one exists; a
%                      file that cannot be read carries its document as v1.
%     UnitQualityLabels (cell, default {}) - {ELEMENTID, LABEL, ...}: the
%                      single/multi label of sorted units whose
%                      neuron_extracellular is not in this batch
%                      (did2.convert.unitQualityLabels; [sorted units are
%                      cells or groups], Jess Haley, 2026-10-26). The batch's
%                      own neuron_extracellular documents are read anyway.
%     SessionContext   (cell, default {}) - v1 `session` documents (structs
%                      or JSON text) of sessions NOT in this batch, indexed by
%                      did2.convert.sessionReferences beside the batch's own,
%                      so a session_in_a_dataset naming one is compared with
%                      its reference as in a run that holds it ([ingested
%                      session membership], Jess Haley, 2026-10-26). Nothing
%                      else reads them; they are not migrated or counted. A
%                      sharded corpus run passes the other shards' sessions
%                      (tools/shard_corpus.py, SESSION CONTEXT).
%                      result.session_context reports them: `documents`
%                      (how many were passed) and `session_ids` (the ids
%                      of those sessions not in the batch; an edge to one
%                      is resolved in another shard, not an orphan).
%     Audits           (1,1 logical, default true) - run the report-only
%                      census instruments over the batch (silentLoss,
%                      fileList, timeReferenceFamilies) into
%                      result.silent_loss / .file_list_audit /
%                      .time_reference_families. They raise nothing and
%                      change no outcome. Pass false on a READ path that
%                      discards them: on one-document reads they cost more
%                      than the conversion itself (NDI reading the 10,536
%                      Haley v2 subjects: 23.5 s of 51 s profiled). When false,
%                      each of the three fields is struct('audit_skipped',
%                      true) -- never an empty census, which would read as
%                      clean.
%     TargetVersion    (1,:) char, default 'V_eta') - migration target.
%                      'V_eta' is the only target; any other name is an
%                      argument-validation error. The option is kept so
%                      callers can name the target they mean.
%                      'V_eta' routes classes that have a Brainstorm-J
%                      split/fold migrator under +did2.+convert.+migrators_j
%                      (did2.convert.rawV1Classes) through that migrator,
%                      targeting the V_eta model
%                      (one `entity` class with a bound `type`; statements
%                      whose class is the direction -- observation, assertion,
%                      manipulation, calculation -- with the value kind as a
%                      mixin; directed_relation documents; no injection/bath,
%                      no escape hatch). A 'V_eta' target stamps
%                      document_class.schema_version with the target name.
%                      THIS IS PASS 1 ONLY: the batch post-passes and the
%                      NDI second pass that complete a V_eta migration
%                      run in ndi.migrate.local, not here.
%                      The 'V_epsilon' and 'V_zeta' targets (+migrators_e,
%                      +migrators_i) were removed with did-schema #88, which
%                      deleted schemas/V_alpha .. V_zeta (OPEN_WORK #128);
%                      asking for either is an argument-validation error.
%
%   STATUS of the 2026-08-11 edit (`summary.legacy_ndi_document`, the
%   accumulator and its printer): WRITTEN WITHOUT MATLAB OR OCTAVE AND NOT
%   EXECUTED. Neither is available in the environment it was written in, so
%   CI is the first run of this code.
%
%   See also: did2.convert.rawV1Classes, did2.convert.noMigratorCarryRows,
%   did2.validate.v1Document.

arguments
    v1Bodies
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.Verbose (1,1) logical = false
    options.CheckReferences (1,1) logical = false
    options.ReferenceDatabase = []
    options.TargetVersion (1,:) char {mustBeMember(options.TargetVersion, {'did_v2'})} = 'did_v2'
    options.Audits (1,1) logical = true
    options.UnitQualityLabels cell = {}
    options.SessionContext cell = {}
    options.V1FileReader = []
end

% The classes pass 1 hands on unchanged, stamped did_v1, to the later step that
% converts them: NDI's second pass converts `ensemble`
% (ndi.migrate.internal.ensembleMembership; [ensemble retired]),
% did2.convert.foldGenericFiles converts `generic_file`. Each is first checked
% against NDI's v1 template for its class (Decided by Jess Haley, 2026-11-01
% [ensemble and generic_file keep their conversions], [ensemble and
% generic_file checked as v1]).
LATER_STEP_CLASSES = {'ensemble', 'generic_file'};
% Section-only v1 classes (did2.convert.sectionOnlyClasses): a class that only
% ever appears as a section inside another document. One standing alone is
% malformed, carried whole under carry-100 (Decided by Jess Haley, 2026-12-11
% [section-only classes fold in], replacing the four treatments in use: the five
% superclass-only templates of [last rename-pass classes] carried as malformed,
% a standalone `ngrid` carried needs_mapping under a row of its own, the
% NDIcalc-vis superclass blocks carried with rows of their own (the register
% rows of [ngrid with no statement carried], [last rename-pass classes] and
% [bootstrap classes carried for now], which this supersedes), a
% `geneExpression` passed through, and `imageStack_parameters`, `epochclocktimes`,
% `filter` and `mock`, which had no route and quarantined). NOT "no writer writes
% one as a leaf": NDIcalc-vis-matlab +ndi/+calc/+vis/contrast_sensitivity.m
% writes `stimulus_response_scalar_parameters` as a leaf (its mock documents),
% and such a document is malformed under the rule.
SECTION_ONLY_CLASSES = did2.convert.sectionOnlyClasses();
% v1 classes whose migrator HANDS ON a document unchanged to a later batch
% pass (resolveClockAlignment: syncrule; epochMint / resolveEpochProbemap:
% epochfiles_ingested; resolveResponseParameters: stimulus_response_scalar and
% its parameters; resolveOpenmindsCitations: openminds; epochMint:
% daqreader_epochdata_ingested and daqreader_image_epochdata_ingested when
% their source names no epoch document). Such a document is handed on EXACTLY
% AS v1 WROTE IT, stamped did_v1 and never validated against v2, as `ensemble`
% and `generic_file` are (Decided by Jess Haley, 2026-11-03 [handed-on are v1
% as written]: (1) the five classes, and `did2.convert.handOnSuperclasses`
% (DID-matlab #372), a temporary step, removed; (2) the two daqreader
% ingested-epoch kinds stay on the hand-on path). What the batch passes leave
% unconverted is still that v1 document at the end of the batch, and is stored
% as its v1 source there ([handed-on classes carried at the end] (1), Decided
% by Jess Haley, 2026-11-02: "carried at the end of the batch, not in pass
% 1"; ndi.migrate.internal.carryUnchangedAsV1, and
% did2.convert.roundtrip.wholeBatch for the corpus harness). Their retire
% class files are then read by nothing on this path.
% `daqreader_mfdaq_epochdata_ingested` (resolveEpochProbemap: the ingested
% archive) is handed on the same way: its migrator wrote it as the retired V2
% class `daqreader_epochdata_ingested` until Decided by Jess Haley, 2026-10-25
% [retired classes leave V2] (1): "the generic migration stops writing retired
% classes as V2 documents ... each is carried as v1 until it has a V2 home".
% `element_epoch` (epochMint, resolveEpochProbemap: one element's slice of an
% epoch, dissolved into its observation) likewise: its migrator renamed it to
% the retired `acquisition_epoch` until the same decision.
% `syncgraph` and `daqmetadatareader` (resolveClockAlignment) likewise: a v1
% syncgraph keeps no id and its migrator hands it on unchanged for the clock
% pass, which lists it as not migrated ([rig v1 ids by own file; syncgraph
% rebuilt] (2), Jess Haley, 2026-12-11), as it does a released metadata reader
% ([PRED rigs settled] (1)). While the configuration shape was written they
% were converted (to a clock_alignment_policy, an epoch_parameter_reader); with
% it gone (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
% 2026-12-15 [configuration shape removed]) the stated path's unchanged
% return was stamped did_v2 with its v1 `base`, which [handed-on are v1 as
% written] does not allow.
HAND_ON_CLASSES = {'syncrule', 'epochfiles_ingested', 'stimulus_response_scalar', ...
    'stimulus_response_scalar_parameters_basic', 'openminds', ...
    'daqreader_epochdata_ingested', 'daqreader_image_epochdata_ingested', ...
    'daqreader_mfdaq_epochdata_ingested', 'element_epoch', 'syncgraph', ...
    'daqmetadatareader'};

% The T19 TermRegistry check is left as the caller set it (armed by default),
% so a term a migrator builds that the registry does not hold is an error,
% did2:build:unregisteredTerm, and the per-body catch below quarantines that
% document (the term is still collected when
% did2.build.unregisteredTerms('-collect') is on). [early migration pieces
% fixed] item 3 (Jess Haley, 2026-10-26, did-schema
% did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486): the check stays
% on during migration, an unregistered term becoming a carry with a register
% row or a registry row. Until then this call turned the check off while it
% ran.
% [V2 builder refuses retired] holds here too: strictMode 'RetiredClasses' is
% left as the caller set it (armed by default), so no step of the migration
% builds a document of a retire class. Its exception for the generic migration
% (2026-10-24) is removed by [retired classes leave V2] step (4) (Jess Haley,
% 2026-10-25), once the corpora showed nothing needs it.
% A document whose v1 source states no creation time carries the time the
% migration ran ([no invented values], Jess Haley, 2026-10-25): one time for the
% whole call, unless a caller already pinned one for a longer run.
if isempty(did2.convert.migrationTime('get'))
    did2.convert.migrationTime('pin');
    unpinMigrationTime = onCleanup(@() did2.convert.migrationTime('unpin'));
end
% The run's migration report ([migration record], [gap accepted when the report
% lists it], Jess Haley, 2026-11-01): a run writer begins one around the whole
% run; a call with none held begins its own and leaves it held after it
% returns, until the next such call (migrationReport 'call').
[closeReportCall, beganRun] = did2.convert.migrationReport('call'); %#ok<ASGLU>
% A new migration starts with an empty did2.convert.sessionLedger (it is
% process-wide): when this call began its own run and is not the call a
% batch pass makes inside its own context (did2.convert.mintId depth 0), so
% a pass never forgets the sessions noted for the documents it is given. A
% run writer clears it when it begins (fromV1Database; NDI's
% ndi.migrate.local). A call made while a batch pass runs (sessionLedger
% 'inPass': a pass validating its folds through this door, outside any mint
% context) is that pass's, never a new migration.
if beganRun && did2.convert.mintId('-depth') == 0 && ~did2.convert.sessionLedger('inPass')
    did2.convert.sessionLedger('clear');
end
% The migrators write the field names of the schema this call validates
% against (did2.schema.renamedField asks did2.schema.migrationCache).
restoreMigrationCache = did2.schema.migrationCache('use', options.SchemaCache); %#ok<NASGU>

bodies = normaliseInput(v1Bodies);

% The generator settings of every v1 stimulus_presentation in this batch, read
% by a migrator that must compare a copy against them and cannot follow an
% edge itself (hartley_calc: [hartley leftovers checked], Jess Haley,
% 2026-10-26). Reset per batch, like the notes below.
did2.convert.stimulusPresentationSpecs('reset');
did2.convert.stimulusPresentationSpecs('load', bodies);
% The classes, responses and presentations the tuning and response migrators
% need from other documents (Jess Haley, 2026-10-27: [input names rebuild from
% the input class], [tuning stimids rebuild]). Reset per batch.
did2.convert.tuningBatchIndex('reset');
did2.convert.tuningBatchIndex('load', bodies);
% The reference of every v1 session in this batch, read by jMembershipBodies
% to compare an ingested session's session_reference ([ingested session
% membership], Jess Haley, 2026-10-26).
did2.convert.sessionReferences('reset');
did2.convert.sessionReferences('load', bodies);
% sessions of other shards (SessionContext above): their references only
did2.convert.sessionReferences('load', options.SessionContext);
% ...and their ids, minus the batch's own sessions: a membership converted
% through the context names a session entity only another shard holds, and
% the reference sweep counts that edge as resolved in another shard, by its
% own count, not as an orphan (result.session_context; did2.validate.references
% 'ContextIds'). Empty for a whole-dataset run (NDI's ndi.migrate.local
% passes no context).
contextSessionIds = setdiff(did2.convert.sessionReferences('ids', options.SessionContext), ...
    did2.convert.sessionReferences('ids', bodies), 'stable');
contextSessionIds = reshape(contextSessionIds, 1, []);
% The single/multi label each sorted unit's sorting run gives it (the
% `quality_label` of the neuron_extracellular naming it), read by
% migrators_j.element ([sorted units are cells or groups], Jess Haley,
% 2026-10-26).
did2.convert.unitQualityLabels('reset');
did2.convert.unitQualityLabels('load', bodies);
% The reader of the files a v1 document attaches (did2.convert.v1Files), for
% gene_list_mapping's mapping.tsv ([key covariate index], Jess Haley, 2026-11-01)
did2.convert.v1Files('reset');
did2.convert.v1Files('set', options.V1FileReader);
did2.convert.unitQualityLabels('add', options.UnitQualityLabels);
% The subject_id of every v1 element in this batch, read by
% migrators_j.element to check a sorted unit's subject against its probe's,
% and by roundtrip.element to rebuild it ([unit direct and subject rebuild
% from the probe], Jess Haley, 2026-10-27).
did2.convert.elementSubjects('reset');
did2.convert.elementSubjects('load', bodies);
batchElementSubjects = did2.convert.elementSubjects('snapshot');   % result.element_subjects
% Every v1 document of this batch, read by jModelFit and migrators_j.
% hartley_calc for a fit that names no subject of its own: it is about what its
% input is about (Decided by Jess Haley, 2026-11-10 [a fit is about its input's
% subject]).
did2.convert.fitInputSubjects('reset');
did2.convert.fitInputSubjects('load', bodies);
% The `ontologyLabel` node on each document of this batch, read by
% migrators_j.image_stack: an image's label is its variable, and a labelled
% mask migrates (Decided by Jess Haley, 2026-12-11 [an image's label is its
% variable]; 2026-12-12 [labelled masks migrate; maps wait for the dataset
% map]).
did2.convert.imageLabels('reset');
did2.convert.imageLabels('load', bodies);
% The channel counts every n-trode's epochprobemap rows name, and its
% geometry's site counts, read by migrators_j.element for the n-trode's
% "number of electrodes" ([n-trode count from the channel list], Jess Haley,
% 2026-10-29).
did2.convert.nTrodeElectrodeCounts('reset');
did2.convert.nTrodeElectrodeCounts('load', bodies);
% The subjectstrings every probe's epochprobemap rows name, read by
% migrators_j.element to carry a probe recorded from several subjects
% ([dataset-specific logic leaves the generic migration]).
did2.convert.probemapSubjects('reset');
did2.convert.probemapSubjects('load', bodies);
% The v1 navigators and readers, read by migrators_j.daqsystem to state the
% rig's epoch file format assertions ([rig output file format assertions],
% Jess Haley, 2026-12-11): a v1 daqsystem names them by id only.
% Inside a batch pass (did2.convert.sessionLedger('inPass')) the pass's
% sub-batch is ADDED to the index rather than replacing it: the rig of a
% re-migrated document (a syncrule_mapping epochMint folds, a v1 id a rig
% plan places) is named by documents of the whole batch, not of the sub-batch.
if ~did2.convert.sessionLedger('inPass')
    did2.convert.rigFileKinds('reset');
end
did2.convert.rigFileKinds('load', bodies);
% Where each v1 rig's ids go once rigs are stated (did2.convert.rigPlans;
% [rig v1 ids by own file; syncgraph rebuilt], Jess Haley, 2026-12-11),
% handed on as result.rig_plans: a batch pass's own v1_to_v2 call reloads the
% index with its sub-batch only. Empty on a schema that keeps the
% configuration classes.
batchRigPlans = did2.convert.rigPlans();
% The sessions with a v1 epochfiles_ingested, read by migrators_j.element,
% which builds no `element type` statement for a probe of a kind several types
% share in such a session and records it instead ([patch element type no
% longer built], Jess Haley, 2026-11-30); the records are handed on in
% result.deferred_element_types, below.
did2.convert.deferredElementTypes('reset');
did2.convert.deferredElementTypes('load', bodies);

% [session membership is stated, not stored] (Decided by Jess Haley,
% 2026-11-30): on a flat schema whose root declares no `session_id`
% (did2.schema.cache/sessionIsStated) a v2 body carries no session id; a
% document carried or handed on whole as v1 keeps its `base.session_id`,
% which the session index reads. Asked ONCE per call. See
% dropOutboundSessionId.
sessionStated = outboundSchemaCache(options.SchemaCache).sessionIsStated();
% THE TIME MODEL'S SHARED TIMES (did-schema #306, step 3): on a schema that
% declares the time model (did2.convert.timeModel), a time several sources
% write under one id (a session's one time, an epoch's time on one clock:
% did2.convert.sessionTime, did2.convert.epochTime, whose ids are pure
% functions of what they are the time of) is kept ONCE, the first copy, and
% named among the outputs of every source that wrote it. Asked once; never
% on did-schema `main` today, where no writer shares a time.
shareTimes = did2.convert.timeModel(outboundSchemaCache(options.SchemaCache));
sharedTimeIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');

migrated = {};
quarantine = struct( ...
    'original_body', {}, ...
    'class_name',    {}, ...
    'identifier',    {}, ...
    'reason',        {}, ...
    'failed_at',     {});
quarNames = {}; quarValues = [];
classCountNames = {};
classCountValues = [];
% Phase 1 report-only: documents a migrator handed back UNCHANGED. See
% countUnconverted below for why this is counted separately from `migrated`.
unconvNames = {};
unconvValues = [];
% Phase 1 report-only: FRAGMENTS -- see countFragments below. The third failure
% mode, and the only one no counter could see.
fragNames = {};
fragValues = [];
% WHICH sources fragmented, by v1 base.id, so a failing corpus run names the
% documents tools/extract_failure_fixtures.py lifts into a quick-suite fixture.
% Complete (one short id per fragment); the counts above stay the census.
fragIds = {};
% Report-only: documents a migrator CONSUMED and EMITTED NOTHING for -- an empty
% cell back from a split migrator (a metadata-only lightsheetZarrLevel was one,
% #73 L3(c), until it became a file-less body on 2026-10-26). Without this the source would vanish from every count: it is not
% migrated, not quarantined, not unconverted and not a fragment.
emptyNames = {};
emptyValues = [];
% PASSED THROUGH, by input position (Decided by Jess Haley, 2026-10-24
% [passthrough stays v1] and [passthrough stays v1: how], did-schema
% V_eta_go_forward_class_audit.md): a v1 document pass 1 emits unchanged -- a
% migrator handed back its input, or a class handed on to its later step -- is
% recorded with the body this pass emitted for it. Pass 1 still emits it as today (the NDI second pass keeps
% receiving what it receives today); the caller that runs the WHOLE pipeline
% (ndi.migrate.local) compares each recorded body with the document at the
% end, and one still identical is stored as its v1 source, stamped 'did_v1'.
% Recording changes no outcome here.
passthrough = struct('input_index', {}, 'id', {}, 'class_name', {}, 'body', {});
% Of those, the ones whose class has no V_eta schema (no tombstone): carried
% as v1 without V_eta validation, by class (see the validation step).
v1NoSchemaNames = {};
v1NoSchemaValues = [];
% Of the documents a migrator carried whole as v1, those V_eta validation
% refused (a tombstone that does not describe the v1 shape): counted, by class.
carriedUnvalNames = {};
carriedUnvalValues = [];
% the documents handed on as v1 to a later batch pass (HAND_ON_CLASSES), by
% class; and of the bodies already stamped did_v2 (isAlreadyTarget), those of a
% HAND_ON_CLASSES class, handed on as the v1 document they are (below)
handOnNames = {};
handOnValues = [];
handOnTargetNames = {};
handOnTargetValues = [];
% the other v1 documents a migrator returned unchanged, handed on as v1 as
% written ([unchanged passthroughs are v1 as written], Jess Haley,
% 2026-12-16), by class
unchangedNames = {};
unchangedValues = [];
% THE v1 NAME CHECK, MEASURED ([v1 name goes to the class's own name field],
% Jess Haley, 2026-10-27): of the converted sources the check below reads (the
% denominator), how many hold a non-empty v1 name, how many of those were
% carried as statements (carry-106), and how many no emitted document keeps
% (`v1_name_not_kept`), by class. Zero is a measurement, not an absent field.
v1NameInspected = 0;
v1NameWithName = 0;
v1NameStatementCarried = 0;
v1NameNotKeptNames = {};
v1NameNotKeptValues = [];
% DIMENSION TERMS WITH NO NODE (Jess Haley 2026-10-22 [covariate details],
% answer "B" to 5.4): a dimension's term is bound `preferred` for now, and
% each corpus report counts the dimensions whose term has no node, so the move
% to `required` (with variables, OPEN_WORK #129) rests on a measured number.
% Per emitted class: dimensions written (the denominator) and how many of
% them have a term with an empty node. Counted on every migrated document's
% `data` and `acquisition_epoch` blocks, the two that declare AMENDMENT 6's
% `dimensions`.
dimTermClasses = {};
dimTermWritten = [];
dimTermNoNode = [];
% HOW EACH BODY WAS ROUTED (the summary key keeps its old name,
% `legacy_ndi_document`, which tools/census_digest.py reads). DENOMINATOR FIRST
% AND UNCONDITIONALLY (Operating Rule 5): this struct is complete before the
% loop starts and is attached to the summary whether or not any body is routed
% to a given branch, so an all-zero row means "no body in this batch took that
% branch" and never means "nothing looked". Every body takes exactly one
% branch, or fails before any (`bodies_unreached`); the seven sum to
% `bodies_total` by construction (see the subtraction after the loop).
%
%   bodies_skipped_already_target   already a v2 document (isAlreadyTarget)
%   bodies_read_raw_v1              its +migrators_j migrator read it raw
%   bodies_carried_no_migrator      a class with no migrator, carried whole
%                                   citing its own row (noMigratorCarryRows)
%   bodies_handed_to_later_step     `ensemble` / `generic_file`, checked
%                                   against its NDI template and handed on
%   bodies_carried_parent_only      a section-only class standing alone
%                                   (did2.convert.sectionOnlyClasses),
%                                   carried under carry-100
%   bodies_no_migrator_quarantined  a class with no migrator and no recorded
%                                   decision: quarantined
%   bodies_unreached                failed before it could be routed (a
%                                   non-struct input, undecodable JSON)
%
% `ndi_document_block_seen` counts the bodies that hold a non-empty legacy
% `ndi_document` block beside `base`, which is read as `base` ([ndi_document
% read as base], Jess Haley, 2026-10-31). Of the bodies handed to a later step,
% `later_step_template_checked` were checked against an NDI template,
% `later_step_template_not_checked` could not be (no template set:
% DID_NDI_TEMPLATE_PATH / NDI_MATLAB), and `later_step_carried_malformed` held
% a field outside it and were carried under carry-100 instead.
legacy = struct( ...
    'bodies_total',                    numel(bodies), ...
    'bodies_skipped_already_target',   0, ...
    'bodies_read_raw_v1',              0, ...
    'bodies_carried_no_migrator',      0, ...
    'bodies_handed_to_later_step',     0, ...
    'bodies_carried_parent_only',      0, ...
    'bodies_no_migrator_quarantined',  0, ...
    'bodies_unreached',                0, ...
    'ndi_document_block_seen',         0, ...
    'later_step_template_checked',     0, ...
    'later_step_template_not_checked', 0, ...
    'later_step_carried_malformed',    0);
% Notes a migrator leaves about HOW it migrated a document (did2.convert.
% reportNote), e.g. a treatment whose route is unknown. Reset per batch; a
% quarantined body's notes are dropped, since that body did not migrate.
did2.convert.reportNote('reset');
% Deterministic ids for the documents a migrator MINTS (practice (b) of
% [migration reliability practices], Jess Haley, 2026-10-26): each source body
% opens a did2.convert.mintId context keyed on its v1 base.id, so a minted
% document's id is derived from that id and its role, and two runs on the same
% input give the same ids. A body with no id mints random ids, as before.
mintDepth = did2.convert.mintId('-depth');
restoreMint = onCleanup(@() did2.convert.mintId('-popto', mintDepth));

% What each source became, for [dependents of a carried document carry]
% (carryDependents, after the loop): done (not quarantined), carried as v1,
% already a v2 document, its class, its id, its depends_on edges, and
% the indices of its documents in `migrated`.
nBodies = numel(bodies);
srcDone = false(nBodies, 1);
srcCarried = false(nBodies, 1);
srcTarget = false(nBodies, 1);
srcClass = cell(nBodies, 1);
srcId = cell(nBodies, 1);
srcDepNames = cell(nBodies, 1);
srcDepIds = cell(nBodies, 1);
srcOut = cell(nBodies, 1);
srcOutIds = cell(nBodies, 1);   % the base.id of each document a source became
% [global-clock oneepoch carried with its element] (carryOneEpochsWithElement):
% the register rows each source's carry note cites, and which sources a
% migrator handed back to be carried with their output element
srcCarryRows = repmat({{}}, nBodies, 1);
srcWithElement = false(nBodies, 1);
% [unnamed rig is malformed] (Decided by Jess Haley, 2026-11-26, did-schema
% docs/plans/did_v2_standing_wiring_plan.md): which sources are v1 daqsystems
% routed to their migrator (the denominator), and which of them the migrator
% carried as v1 because the rig has no name (summary.unnamed_rigs).
srcIsRig = false(nBodies, 1);
srcRigUnnamed = false(nBodies, 1);
UNNAMED_RIG_TAG = '[unnamed rig is malformed]';

for k = 1:numel(bodies)
    rawBody = bodies{k};
    nBefore = numel(migrated);
    originalJSON = encodeForQuarantine(rawBody);
    className = '<unknown>';
    passedThrough = false;
    carried = false;
    laterStep = false;   % handed on unchanged to its later step (see the routing)
    noteMark = did2.convert.reportNote('mark');
    did2.convert.mintId('-popto', mintDepth);
    try
        preBody = ensureStruct(rawBody);
        % the mint key: base.id, else the legacy identity, else the source's
        % JSON (did2.convert.mintKey), so a base-less document mints the same
        % ids on every run too (practice (b))
        did2.convert.mintId('-push', did2.convert.mintKey(preBody));
        refuseUnknownSchemaVersion(preBody);
        if did2.convert.isAlreadyTarget(preBody, options.TargetVersion)
            % Idempotency short-circuit: the body is already stamped
            % did_v2 (a stamp check), so skip the routing and the per-class migrators.
            % Validate still runs (gate against drift); the body is not
            % padded or re-chained, so one whose superclass list has
            % drifted from its schema fails validation. Keeps the database
            % normalisation and migration commands safely re-runnable
            % after an interruption.
            v2Body = preBody;
            if isfield(v2Body, 'document_class') ...
                    && isstruct(v2Body.document_class) ...
                    && isfield(v2Body.document_class, 'class_name')
                className = char(v2Body.document_class.class_name);
            end
            v2Bodies = {v2Body};
            srcTarget(k) = true;
            legacy.bodies_skipped_already_target = ...
                legacy.bodies_skipped_already_target + 1;
            if any(strcmp(className, HAND_ON_CLASSES))
                % A HANDED-ON DOCUMENT STAMPED did_v2 (the shape DID-matlab #372
                % handed these classes on in, before [handed-on are v1 as
                % written], Jess Haley, 2026-11-03): it is a v1 document a
                % migrator handed on unchanged, so it is handed on again as a
                % v1 passthrough (stamped did_v1, not validated against v2),
                % never validated against a retire class file that need not
                % exist (did2:schema:missingClass would quarantine it).
                laterStep = true;
                passedThrough = true;
                [handOnTargetNames, handOnTargetValues] = bumpClassCounter( ...
                    handOnTargetNames, handOnTargetValues, className);
            end
        else
            rawClass = rawV1ClassNameOf(preBody);
            if hasLegacyBlockBesideBase(preBody)
                legacy.ndi_document_block_seen = legacy.ndi_document_block_seen + 1;
            end
            if any(strcmp(rawClass, SECTION_ONLY_CLASSES))
                % A SECTION-ONLY CLASS STANDING ALONE (Decided by Jess Haley,
                % 2026-12-11 [section-only classes fold in]: "a standalone
                % document of such a class is malformed, stays in v1, and is
                % reported by id with the reason"). Inside a document, the
                % containing document's migrator reads the section; standing
                % alone it is carried whole, carry-100, and the note (which the
                % migration report lists by id) names the class and the
                % classes that hold it. Checked before every other route, so a
                % section-only class with a migrator of its own is still this.
                legacy.bodies_carried_parent_only = legacy.bodies_carried_parent_only + 1;
                className = rawClass;
                [~, holders] = did2.convert.sectionOnlyClasses(rawClass);
                % carry-register: carry-100
                did2.convert.reportNote('carried_as_v1', className, ...
                    sourceIdOf(preBody), sprintf(['[carry-100] malformed: %s only ' ...
                    'appears as a section of another document (%s), written here ' ...
                    'standing alone ([section-only classes fold in])'], rawClass, ...
                    strjoin(holders, ', ')));
                v2Body = preBody;
                carryBody = preBody;
                superUnchanged = true;
                v2Bodies = {preBody};
                carried = true;
            elseif any(strcmp(rawClass, did2.convert.rawV1Classes()))
                % A CLASS WITH A MIGRATOR (did2.convert.rawV1Classes;
                % Decided by Jess Haley, 2026-10-26 [migrators read raw v1]):
                % its migrator reads the document exactly as v1 wrote it; a
                % carry is the untouched v1 source. Counted in the denominator
                % below (`bodies_read_raw_v1`).
                legacy.bodies_read_raw_v1 = legacy.bodies_read_raw_v1 + 1;
                className = rawClass;
                v2Body = preBody;
                carryBody = preBody;
                superUnchanged = true;
                % Decided by Jess Haley, 2026-10-31 [ndi_document read as
                % base] (amends [old ndi_document blocks carry]): a legacy
                % `ndi_document` block beside `base` is read as v1 `base`
                % and the rules already decided apply; the migrator reads
                % the block folded into `base` (readLegacyBlockAsBase). What
                % the block states that `base` cannot hold -- a field the two
                % state with different non-empty values, or a non-empty field
                % outside base.json's four (`type`, `database_version`, ...) --
                % is outside the template: carried whole, carry-100 ([fields
                % outside the template are malformed]). A `jrclust_clusters`'s
                % settings-file name is not carried (Decided by Jess Haley,
                % 2026-11-11 [jrclust settings-file name dropped]): its
                % ndi_document.name is dropped from the reading copy first
                % (did2.convert.jrclustSettingsNameDropped), so it neither
                % conflicts with `base` nor carries the document.
                readSource = preBody;
                if strcmp(className, 'jrclust_clusters')
                    readSource = did2.convert.jrclustSettingsNameDropped(preBody);
                end
                [readBody, legacyUnplaced] = readLegacyBlockAsBase(readSource);
                if ~isempty(legacyUnplaced)
                    % carry-register: carry-100
                    did2.convert.reportNote('carried_as_v1', className, ...
                        sourceIdOf(preBody), ['[carry-100] malformed: outside ' ...
                        'the NDI template, unplaced: ' strjoin(legacyUnplaced, ', ')]);
                    v2Bodies = {preBody};
                else
                    v2Bodies = runRawV1Migrator(readBody, className);
                    % a migrator's carry or passthrough of the reading copy is
                    % the untouched v1 source
                    for bi = 1:numel(v2Bodies)
                        if isequaln(v2Bodies{bi}, readBody)
                            v2Bodies{bi} = preBody;
                        end
                    end
                end
                if isscalar(v2Bodies) && isequaln(v2Bodies{1}, preBody) ...
                        && (did2.convert.reportNote('pending', 'carried_as_v1') > 0 ...
                        || did2.convert.reportNote('pending', 'carried_with_element') > 0)
                    carried = true;
                end
            elseif ~isempty(did2.convert.noMigratorCarryRows(rawClass))
                % A CLASS WITH NO MIGRATOR (did2.convert.noMigratorCarryRows;
                % Decided by Jess Haley, 2026-10-31 [classes without a
                % migrator carry as v1]: "the 9 v1 classes with no migrator
                % are kept unchanged as v1 [...] Each would get a carry row,
                % and a migrator can replace that row later"; 2026-11-01 [last
                % rename-pass classes]: hartley_reverse_correlation and
                % reverse_correlation "carried unchanged as v1, each with its
                % own carry row", superseded 2026-12-11 by [section-only
                % classes fold in]: both are section-only, the first route
                % above). Carried whole as v1: the untouched v1
                % source. Counted in the denominator below
                % (`bodies_carried_no_migrator`). A legacy `ndi_document`
                % block beside `base` is read as `base` ([ndi_document read
                % as base], Jess Haley, 2026-10-31), so it needs no carry of
                % its own: the class's row is cited. (A standalone `ngrid`,
                % carried here under its own row until 2026-12-11, is a
                % section-only class: the first route above.)
                legacy.bodies_carried_no_migrator = legacy.bodies_carried_no_migrator + 1;
                className = rawClass;
                carryNote = sprintf(['%s awaiting_home: %s has no migrator ' ...
                    '([classes without a migrator carry as v1])'], ...
                    did2.convert.noMigratorCarryRows(rawClass), rawClass);
                % carry-register: carry-158 carry-159 carry-160 carry-161
                %   carry-162 carry-163 carry-164 carry-204 carry-218
                %   carry-219 carry-223 via noMigratorCarryRows.m
                did2.convert.reportNote('carried_as_v1', className, ...
                    sourceIdOf(preBody), carryNote);
                v2Body = preBody;
                carryBody = preBody;
                superUnchanged = true;
                v2Bodies = {preBody};
                carried = true;
            elseif any(strcmp(rawClass, LATER_STEP_CLASSES))
                % HANDED ON TO ITS LATER STEP (Decided by Jess Haley,
                % 2026-11-01 [ensemble and generic_file keep their
                % conversions] and [ensemble and generic_file checked as v1]:
                % "in the first pass, a v1 `ensemble` or `generic_file` is
                % checked against NDI's v1 template at the locked main, as a
                % carried v1 document already is ([carried v1 validates
                % against NDI templates]), and is then converted by its later
                % step as before"). Pass 1 emits the v1 document unchanged,
                % stamped did_v1 (never validated against V_eta), recorded as
                % a passthrough: NDI's second pass converts `ensemble`
                % (ensembleMembership), did2.convert.foldGenericFiles converts
                % `generic_file`, and what neither converts is stored as its
                % v1 source (ndi.migrate.local carryUnchangedAsV1). A legacy
                % `ndi_document` block beside `base` is read as `base`, as on
                % every raw path.
                legacy.bodies_handed_to_later_step = legacy.bodies_handed_to_later_step + 1;
                className = rawClass;
                carryBody = preBody;
                superUnchanged = true;
                [readBody, legacyUnplaced] = readLegacyBlockAsBase(preBody);
                problems = legacyUnplaced;
                if isempty(problems)
                    [problems, checked] = laterStepTemplateProblems(readBody);
                    if checked
                        legacy.later_step_template_checked = ...
                            legacy.later_step_template_checked + 1;
                    else
                        legacy.later_step_template_not_checked = ...
                            legacy.later_step_template_not_checked + 1;
                    end
                end
                if ~isempty(problems)
                    % [fields outside the template are malformed] (Jess Haley,
                    % 2026-10-27): carried whole, never converted half-read
                    legacy.later_step_carried_malformed = ...
                        legacy.later_step_carried_malformed + 1;
                    % carry-register: carry-100
                    did2.convert.reportNote('carried_as_v1', className, ...
                        sourceIdOf(preBody), ['[carry-100] malformed: outside ' ...
                        'the NDI template: ' strjoin(problems, ', ')]);
                    v2Body = preBody;
                    v2Bodies = {preBody};
                    carried = true;
                else
                    v2Body = readBody;
                    v2Bodies = {readBody};
                    laterStep = true;
                end
            else
                % NO MIGRATOR AND NO RECORDED DECISION ([early migration
                % pieces fixed] (1), Jess Haley, 2026-10-26: "a class with no
                % migrator is a recorded decision, not an identity fallback").
                % Quarantined, so the class is named in the run's quarantine
                % table rather than passed through unread.
                legacy.bodies_no_migrator_quarantined = ...
                    legacy.bodies_no_migrator_quarantined + 1;
                className = rawClass;
                if isempty(className)
                    className = '<unknown>';
                end
                error('did2:convert:noMigrator', ...
                    ['v1 class "%s" has no migrator (did2.convert.rawV1Classes) ' ...
                    'and no recorded decision (did2.convert.noMigratorCarryRows, ' ...
                    'or a class pass 1 hands on or carries in v1_to_v2).'], rawClass);
            end
            % [v1 name goes to the class's own name field] (Decided by Jess
            % Haley, 2026-10-27, did-schema V_eta_go_forward_class_audit.md):
            % a v1 base.name is written to the v2 class's own name field
            % (entity, method, acquisition_system, element, measurement) or,
            % for a data body, to its free text; "a statement with a non-empty
            % v1 name is carried whole as v1 with a needs-home register row,
            % and the number of such statements is counted in the next corpus
            % run". THE CHECK, for every CONVERTED source whose replacement
            % (the emitted document holding its id, else the first) is a
            % STATEMENT: a non-empty v1 name no emitted document holds (a
            % top-level `name` or `notes` of its own blocks,
            % v1NameIsKept) carries the source whole as v1, and is noted
            % `v1_name_statement_carried` (the count); the register row is
            % carry-106. Writing the name to the own name field of the other
            % targets is each migrator's
            % (jBaseName: entities; jMethodParameters and
            % resolveResponseParameters: method.name; daqsystem:
            % acquisition_system.name; image_stack: its body). THE MEASURE,
            % for every other CONVERTED source: a non-empty v1 name no
            % emitted document holds in one of its own blocks (`base` is not
            % read: v2 base.name is kept only until the retire classes leave,
            % [base.name kept until retire classes leave]) is noted
            % `v1_name_not_kept` (DETAIL the name), so a migrator that drops
            % it, or a target class with no name field, is counted rather than
            % silent. It does not carry: what such a document should do is not
            % decided (Proposed, not decided), so it has no register row.
            if ~carried && ~isempty(v2Bodies) ...
                    && ~(isscalar(v2Bodies) && isequaln(v2Bodies{1}, v2Body))
                v1Name = v1NameOf(preBody);
                if isNameNotCarried(className)
                    v1Name = '';   % dropped by decision; an accepted loss
                end
                v1NameInspected = v1NameInspected + 1;
                if ~isempty(v1Name)
                    v1NameWithName = v1NameWithName + 1;
                end
                if ~isempty(v1Name) && replacementIsStatement(v2Bodies, sourceIdOf(preBody)) ...
                        && ~v1NameIsKept(v2Bodies, v1Name)
                    what = 'a statement has no name field';
                    did2.convert.reportNote('v1_name_statement_carried', className, ...
                        sourceIdOf(preBody), v1Name);
                    v1NameStatementCarried = v1NameStatementCarried + 1;
                    % carry-register: carry-106
                    did2.convert.reportNote('carried_as_v1', className, sourceIdOf(preBody), ...
                        sprintf(['[carry-106] awaiting_home: base.name "%s" (%s; [v1 name ' ...
                        'goes to the class''s own name field])'], v1Name, what));
                    v2Body = carryBody;
                    superUnchanged = true;
                    v2Bodies = {v2Body};
                    carried = true;
                elseif ~isempty(v1Name) && ~v1NameIsKept(v2Bodies, v1Name)
                    % [v1 name goes to the class's own name field]: a
                    % converted non-statement whose v1 name no emitted
                    % document holds -- counted, not carried
                    did2.convert.reportNote('v1_name_not_kept', className, ...
                        sourceIdOf(preBody), v1Name);
                    [v1NameNotKeptNames, v1NameNotKeptValues] = bumpClassCounter( ...
                        v1NameNotKeptNames, v1NameNotKeptValues, className);
                end
            end
            % PHASE 1 REPORT-ONLY (V_eta_ground_truth_plan.md): did the migrator
            % hand its input straight back? `bodies = {preBody}` is how a
            % migrator says "nothing to do here". It is used BOTH deliberately
            % (a class whose conversion needs the migrated-id graph, so pass 1
            % leaves it for the NDI second pass) AND accidentally (the migrator
            % looked for a field the source document does not have, found
            % nothing, and fell through to its fallback). The two are
            % indistinguishable downstream: an unconverted document is counted
            % in `migrated_count` because nothing errored, so an accidental
            % passthrough looks exactly like a successful migration.
            %
            % Counting it per class separates them by expectation rather than by
            % code: a class that is SUPPOSED to convert but shows a high
            % unconverted count is a bug, in one line, without reading anything.
            % probe_geometry, electrode_offset_voltage, site2channelmap and
            % spike_interface_sorting_outputs all fail exactly this way -- and
            % did2.validate.silentLoss cannot see them, because the carried
            % document is a perfectly valid v1-class document.
            %
            % Deliberately NOT computed on the idempotency short-circuit above:
            % that path skips the migrators by design and is not a passthrough.
            if isempty(v2Bodies)
                [emptyNames, emptyValues] = bumpClassCounter( ...
                    emptyNames, emptyValues, className);
            elseif isscalar(v2Bodies) && isequaln(v2Bodies{1}, v2Body)
                [unconvNames, unconvValues] = bumpClassCounter( ...
                    unconvNames, unconvValues, className);
                passedThrough = superUnchanged;
                if passedThrough && ~carried && any(strcmp(className, HAND_ON_CLASSES))
                    % HANDED ON AS v1 TO ITS BATCH PASS ([handed-on are v1 as
                    % written], Jess Haley, 2026-11-03): exactly as v1 wrote
                    % it, as `ensemble` and `generic_file` are (below: stamped
                    % did_v1, not validated against v2, recorded as a
                    % passthrough)
                    laterStep = true;
                    [handOnNames, handOnValues] = bumpClassCounter( ...
                        handOnNames, handOnValues, className);
                elseif passedThrough && ~carried && ~laterStep
                    % ANY OTHER v1 DOCUMENT ITS MIGRATOR RETURNED UNCHANGED
                    % (`ontologyLabel`, `fileReference`, `imageStack`, ...):
                    % handed on exactly as v1 wrote it too, stamped did_v1,
                    % not validated against v2, recorded as a passthrough
                    % (Decided by Jess Haley, 2026-12-16 [unchanged
                    % passthroughs are v1 as written]: "pass 1 hands every
                    % unchanged v1 document on exactly as v1 wrote it, as
                    % [handed-on are v1 as written] does"). Its `datestamp`
                    % and `session_id` stay where v1 wrote them, and NDI's
                    % last step (ndi.migrate.internal.carryUnchangedAsV1)
                    % finds it unchanged and stores its v1 source, as before.
                    laterStep = true;
                    [unchangedNames, unchangedValues] = bumpClassCounter( ...
                        unchangedNames, unchangedValues, className);
                end
            elseif did2.validate.isFragment(v2Bodies, 'SchemaCache', options.SchemaCache)
                % PHASE 1 REPORT-ONLY: the FRAGMENT mode. See countFragments.
                [fragNames, fragValues] = bumpClassCounter( ...
                    fragNames, fragValues, className);
                fragIds{end+1} = sourceIdOf(preBody); %#ok<AGROW>
            end
        end
        sharedHere = {};
        % Collect every produced body. Each is optionally validated and
        % counted independently so a 1 -> N split lands N documents in
        % `migrated` (or quarantines the whole source body on the first
        % failure, as before).
        for bi = 1:numel(v2Bodies)
            % THE v1 SOURCE KEPT BESIDE WHAT ITS MIGRATOR ADDED ([retired
            % classes leave V2] (1), Jess Haley, 2026-10-25: "the generic
            % migration stops writing retired classes as V2 documents"; [handed-on
            % are v1 as written], 2026-11-03): a HAND_ON_CLASSES migrator that
            % returns its v1 source unchanged beside documents it added (the
            % ingested-epoch clock lift, reached only by test fixtures that add
            % an `epoch_id` edge) hands that source on as the v1 document it is,
            % stamped did_v1 and never validated against v2, exactly as when it
            % is returned alone; the added documents are v2. Any other class's
            % migrator that does the same hands its source on the same way
            % ([unchanged passthroughs are v1 as written], Jess Haley,
            % 2026-12-16: "every unchanged v1 document").
            sourceKept = ~carried && ~laterStep && numel(v2Bodies) > 1 ...
                && isequaln(v2Bodies{bi}, preBody);
            if carried || laterStep || sourceKept
                % A CARRIED DOCUMENT IS v1 END TO END ([generic stage is
                % lossless], [passthrough stays v1: how], Jess Haley,
                % 2026-10-24/25): the v1 source, no V_eta
                % class blocks padded on, no base fields renamed, stamped
                % 'did_v1' here and not left for the end of the pipeline --
                % a did2_v2 stamp let a later reader (a batch pass's
                % re-validation, NDI's second pass) validate it against the
                % V_eta tombstone of the same name (PRED pyraview:
                % `filter.type` refused by the `filter` tombstone). A
                % 'did_v1' body is never validated against V_eta
                % (did2.schema.cache.validateDocument / rehydrate). A
                % document handed on to its later step (`ensemble`,
                % `generic_file`) is a v1 document until that step converts
                % it, checked against its NDI template above, not against
                % V_eta ([ensemble and generic_file checked as v1]); so is a
                % document handed on to a batch pass (HAND_ON_CLASSES; its
                % migrator checked it against the template, jRawAccount)
                % ([handed-on are v1 as written]), and so is every other v1
                % document a migrator returned unchanged ([unchanged
                % passthroughs are v1 as written]).
                outBody = v2Bodies{bi};
                if isfield(outBody, 'document_class') && isstruct(outBody.document_class)
                    outBody.document_class.schema_version = 'did_v1';
                end
            else
                % NO PADDING ([early migration pieces fixed] (2), Jess Haley,
                % 2026-10-26: "`ensureClassBlocks` padding goes: the builder
                % produces a complete document"; [handed-on classes carried at
                % the end] (2)): each migrator emits its complete document, and
                % one that does not fails validation below.
                outBody = v2Bodies{bi};
                outBody = dropOutboundSessionId(outBody, options.TargetVersion, sessionStated);
                if isfield(outBody, 'document_class') ...
                        && isstruct(outBody.document_class)
                    % the STAMP, not the set name TargetVersion (Jess Haley,
                    % 2026-10-25 [document stamps]: a v2 document is 'did_v2')
                    outBody.document_class.schema_version = ...
                        did2.convert.targetStamp(options.TargetVersion);
                end
            end
            doc = did2.document(outBody);
            if options.Validate && (carried || laterStep) && passedThrough
                % not validated, but still COUNTED when V_eta keeps no
                % schema for its class (passthrough_unvalidated_no_schema)
                try
                    vc = options.SchemaCache;
                    if isempty(vc); vc = did2.schema.cache.shared(); end
                    vc.getClass(className);
                catch
                    [v1NoSchemaNames, v1NoSchemaValues] = bumpClassCounter( ...
                        v1NoSchemaNames, v1NoSchemaValues, className);
                end
            end
            if options.Validate && ~carried && ~laterStep && ~sourceKept
                try
                    doc.validate('SchemaCache', options.SchemaCache);
                catch vErr
                    % [generic stage is lossless] / [partly placed is carried
                    % as v1] and [passthrough stays v1: how] (Jess Haley,
                    % 2026-10-25 / 2026-10-24): a v1 document carried WHOLE
                    % whose class V_eta keeps no tombstone for is a v1
                    % document, stored as did_v1 without V_eta validation; it
                    % is counted here instead of quarantined. Any other
                    % failure, and any failure of a document a migrator
                    % changed, still quarantines.
                    % A CARRIED document is v1 by definition: V_eta validation
                    % (its tombstone, if any) is not its contract, so a
                    % failure is counted, never a quarantine.
                    if passedThrough && strcmp(vErr.identifier, 'did2:schema:missingClass')
                        [v1NoSchemaNames, v1NoSchemaValues] = bumpClassCounter( ...
                            v1NoSchemaNames, v1NoSchemaValues, className);
                    elseif carried
                        [carriedUnvalNames, carriedUnvalValues] = bumpClassCounter( ...
                            carriedUnvalNames, carriedUnvalValues, className);
                    else
                        rethrow(vErr);
                    end
                end
            end
            if shareTimes && strcmp(classNameOfBody(outBody), 'time_reference')
                tid = sourceIdOf(outBody);
                if isKey(sharedTimeIds, tid)
                    sharedHere{end+1} = tid; %#ok<AGROW>
                    continue;
                end
                sharedTimeIds(tid) = true;
            end
            migrated{end+1} = doc; %#ok<AGROW>
            if passedThrough
                passthrough(end+1) = struct('input_index', k, ...
                    'id', sourceIdOf(outBody), 'class_name', className, ...
                    'body', outBody); %#ok<AGROW>
            end
            outName = className;
            if isfield(outBody, 'document_class') ...
                    && isstruct(outBody.document_class) ...
                    && isfield(outBody.document_class, 'class_name')
                outName = char(outBody.document_class.class_name);
            end
            [classCountNames, classCountValues] = bumpClassCounter( ...
                classCountNames, classCountValues, outName);
            [nDim, nNoNode] = dimensionTermCounts(outBody);
            if nDim > 0
                ix = find(strcmp(dimTermClasses, outName), 1);
                if isempty(ix)
                    dimTermClasses{end+1} = outName; %#ok<AGROW>
                    dimTermWritten(end+1) = 0; %#ok<AGROW>
                    dimTermNoNode(end+1) = 0; %#ok<AGROW>
                    ix = numel(dimTermClasses);
                end
                dimTermWritten(ix) = dimTermWritten(ix) + nDim;
                dimTermNoNode(ix) = dimTermNoNode(ix) + nNoNode;
            end
        end
        srcDone(k) = true;
        srcCarried(k) = carried;
        srcWithElement(k) = carried ...
            && did2.convert.reportNote('pending', 'carried_with_element') > 0;
        srcCarryRows{k} = carryRowsCited( ...
            did2.convert.reportNote('pendingDetails', 'carried_as_v1'));
        if carried && strcmp(className, 'daqsystem')
            srcRigUnnamed(k) = any(contains( ...
                did2.convert.reportNote('pendingDetails', 'carried_as_v1'), ...
                UNNAMED_RIG_TAG));
        end
        srcClass{k} = className;
        [srcId{k}, srcDepNames{k}, srcDepIds{k}] = sourceEdges(preBody);
        srcOut{k} = nBefore + 1:numel(migrated);
        srcOutIds{k} = cellfun(@(d) did2.document.idOf(d), migrated(srcOut{k}), ...
            'UniformOutput', false);
        if ~isempty(sharedHere)
            srcOutIds{k} = [reshape(srcOutIds{k}, 1, []), unique(sharedHere, 'stable')];
        end
        % [patch element type no longer built] (Jess Haley, 2026-11-30): the
        % id migrators_j.element reserved for an `element type` statement it
        % did not build is one of the element's outputs, as when it was built:
        % resolveEpochProbemap builds it under that id where it keeps it, and
        % the whole-batch round trip finds it there, or (dropped) gone
        if strcmp(className, 'element') && ~carried
            deferredRec = did2.convert.deferredElementTypes('get', srcId{k});
            if isstruct(deferredRec) && ~isempty(deferredRec.statement_id) ...
                    && any(strcmp(srcOutIds{k}, srcId{k}))
                srcOutIds{k}{end+1} = char(deferredRec.statement_id);
            end
        end
    catch err
        did2.convert.reportNote('truncate', noteMark);
        % a body that quarantines did not pass through: drop its record if
        % it was made before the failure (validation runs after the record)
        if passedThrough && ~isempty(passthrough) && passthrough(end).input_index == k
            passthrough(end) = [];
        end
        % `identifier` is carried alongside `reason` so the rollup can group
        % by FAILURE KIND rather than by message text. Messages interpolate
        % class and edge names, so every one of the 7,233 empty-required-edge
        % quarantines has a slightly different string -- grouping on those
        % would produce 7,233 groups of one and hide the shape completely.
        entry = struct( ...
            'original_body', originalJSON, ...
            'class_name',    className, ...
            'identifier',    err.identifier, ...
            'reason',        err.message, ...
            'failed_at',     currentUTCTimestamp());
        quarantine(end+1) = entry; %#ok<AGROW>
        [quarNames, quarValues] = bumpClassCounter(quarNames, quarValues, ...
            sprintf('%s|%s', className, err.identifier));
    end
    % a v1 daqsystem routed to its migrator, whatever became of it
    srcIsRig(k) = strcmp(className, 'daqsystem') && ~srcTarget(k);
    did2.convert.mintId('-popto', mintDepth);
end

% [several metadata forms are malformed] (Decided by Jess Haley, 2026-11-25,
% did-schema docs/plans/did_v2_go_forward_class_audit.md): a dataset with more
% than one `metadata_editor` form is malformed source data; none of its forms
% is converted, each is carried unchanged as v1, and the report names the
% dataset and the number of forms (did2.convert.resolveOpenmindsCitations
% carries its openMINDS graph with them).
[migrated, passthrough, classCountNames, classCountValues, srcCarried, srcOut] = ...
    carrySeveralMetadataForms(bodies, migrated, passthrough, classCountNames, ...
    classCountValues, srcDone, srcCarried, srcTarget, srcClass, srcId, srcOut);

% [fit classes kept; session list rebuilt] (Decided by Jess Haley, 2026-10-27,
% did-schema V_eta_go_forward_class_audit.md): a dataset_session_info writes no
% v2 document; it is rebuilt from the dataset's session memberships, and one
% that does not rebuild exactly is carried whole as v1.
[migrated, passthrough, classCountNames, classCountValues, srcCarried] = ...
    carryUnrebuiltSessionLists(bodies, migrated, passthrough, classCountNames, ...
    classCountValues, srcDone, srcCarried, srcTarget, srcClass, srcId, ...
    srcDepIds);

% [dependents of a carried document carry] (Jess Haley, 2026-10-26, did-schema
% V_eta_go_forward_class_audit.md): a document whose edge names a document
% carried as v1 is carried too, down the chain (carry-064).
% Its note cites carry-064 and then the rows that carry the document its edge
% names (srcCarryRows), so the run's report says which decision holds the chain
% (reportNote .class_rows); srcCarryRows comes back with those rows for each
% document it carried.
[migrated, passthrough, classCountNames, classCountValues, srcCarried, ...
    srcCarryRows] = carryDependents( ...
    bodies, migrated, passthrough, classCountNames, classCountValues, ...
    srcDone, srcCarried, srcTarget, srcClass, srcId, srcDepNames, ...
    srcDepIds, srcOut, srcCarryRows);

% [global-clock oneepoch carried with its element] (Jess Haley, 2026-10-30,
% did-schema V_eta_go_forward_class_audit.md): a global-clock oneepoch is
% carried with its output element, its note citing the element's carry. Once
% every source, and every dependent of a carried one, is placed.
carryOneEpochsWithElement(srcDone, srcCarried, srcWithElement, srcClass, ...
    srcId, srcDepNames, srcDepIds, srcCarryRows);

% [carried v1 validates against NDI templates] (Decided by Jess Haley,
% 2026-10-27, did-schema V_eta_go_forward_class_audit.md): "a document carried
% whole as v1 is validated against NDI-matlab's v1 templates at the locked NDI
% `main`, not against did-schema tombstones". Every carried source -- its v1
% SOURCE, which is what ndi.migrate.local stores -- is checked against its
% class's NDI template (did2.validate.v1Document) when Validate is on. REPORT,
% not quarantine: a carry for a field outside the template (carry-100) is
% meant to fail it. With no template set (DID_NDI_TEMPLATE_PATH / NDI_MATLAB
% unset or empty) it says NOT CHECKED.
carriedTemplateCheck = carriedV1TemplateCheck(bodies, srcCarried, srcDone, ...
    srcClass, srcId, options.Validate);

% `bodies_unreached` closes the denominator: every body took the idempotency
% short-circuit, or one of the five routes, or failed before any (a non-struct
% input, undecodable JSON). Written as a subtraction so the seven sum to
% `total` by construction rather than by hope.
legacy.bodies_unreached = legacy.bodies_total ...
    - legacy.bodies_skipped_already_target ...
    - legacy.bodies_read_raw_v1 ...
    - legacy.bodies_carried_no_migrator ...
    - legacy.bodies_handed_to_later_step ...
    - legacy.bodies_carried_parent_only ...
    - legacy.bodies_no_migrator_quarantined;

result = struct();
result.migrated = migrated;
result.quarantine = quarantine;
result.passthrough = passthrough;
% THE SESSION CONTEXT (option SessionContext): always present, 0 included,
% so a run with none and a run that never reported one read differently
result.session_context = struct('documents', numel(options.SessionContext), ...
    'session_ids', {contextSessionIds});
% [whole-batch round trip] (Decided by Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): what each source became, by id, so
% did2.convert.roundtrip.batch can take the FINAL batch (after every batch
% pass) back to v1 source by source. One row per input body: its index, v1 id
% and class, whether it was carried as v1 (here or by carryDependents), and
% the base.id of every document it became ({} when it quarantined). A carried
% source became its own v1 document.
srcOutRows = cell(1, nBodies);
for k = 1:nBodies
    outIds = srcOutIds{k};
    if srcCarried(k)
        outIds = {srcId{k}};
    end
    if isempty(outIds); outIds = {}; end
    srcOutRows{k} = struct('input_index', k, 'id', char(srcId{k}), ...
        'class_name', char(srcClass{k}), 'done', srcDone(k), ...
        'carried', srcCarried(k), 'output_ids', {reshape(outIds, 1, [])});
end
if isempty(srcOutRows)
    result.source_outputs = struct('input_index', {}, 'id', {}, 'class_name', {}, ...
        'done', {}, 'carried', {}, 'output_ids', {});
else
    result.source_outputs = [srcOutRows{:}];
end
result.summary = struct( ...
    'total',            numel(bodies), ...
    'migrated_count',   numel(migrated), ...
    'quarantine_count', numel(quarantine), ...
    'quarantine_by_class', buildByClassTable(quarNames, quarValues), ...
    'by_class',         buildByClassTable(classCountNames, classCountValues), ...
    'unconverted_count', sum(unconvValues), ...
    'unconverted_by_class', buildByClassTable(unconvNames, unconvValues), ...
    'fragment_count',     sum(fragValues), ...
    'fragment_by_class',  buildByClassTable(fragNames, fragValues), ...
    'fragment_source_ids', {fragIds}, ...
    'emitted_nothing_count',    sum(emptyValues), ...
    'emitted_nothing_by_class', buildByClassTable(emptyNames, emptyValues), ...
    'passthrough_count', numel(passthrough), ...
    'passthrough_unvalidated_no_schema_count', sum(v1NoSchemaValues), ...
    'passthrough_unvalidated_no_schema_by_class', buildByClassTable(v1NoSchemaNames, v1NoSchemaValues), ...
    'carried_failing_veta_validation_count', sum(carriedUnvalValues), ...
    'carried_failing_veta_validation_by_class', buildByClassTable(carriedUnvalNames, carriedUnvalValues), ...
    'legacy_ndi_document', legacy, ...
    'carried_v1_template_check', carriedTemplateCheck, ...
    'handed_on_as_v1', struct('bodies_handed_on', sum(handOnValues), ...
        'by_class', buildByClassTable(handOnNames, handOnValues), ...
        'already_target_handed_on', sum(handOnTargetValues), ...
        'already_target_by_class', buildByClassTable(handOnTargetNames, handOnTargetValues), ...
        'unchanged_handed_on', sum(unchangedValues), ...
        'unchanged_by_class', buildByClassTable(unchangedNames, unchangedValues)), ...
    'v1_name', struct('sources_inspected', v1NameInspected, ...
        'with_v1_name', v1NameWithName, ...
        'statement_carried', v1NameStatementCarried, ...
        'not_kept', sum(v1NameNotKeptValues), ...
        'not_kept_by_class', buildByClassTable(v1NameNotKeptNames, v1NameNotKeptValues)), ...
    'dimension_terms', dimensionTermSummary(numel(migrated), ...
        dimTermClasses, dimTermWritten, dimTermNoNode), ...
    'unnamed_rigs', unnamedRigSummary(srcIsRig, srcRigUnnamed, srcDone, ...
        srcCarried, srcId), ...
    'migration_notes', did2.convert.reportNote('collect'));
% [an unknown zero point is stated] (Jess Haley, 2026-12-27): of the
% coordinate systems written, how many state their zero point as unknown
result.summary.reference_points = referencePointSummary(result.summary);
% the report of this call's documents (gaps, carries, counts); a run writer
% collects the whole run's instead (did2.convert.migrationRecord)
result.migration_report = did2.convert.migrationReport('collect', migrated);
% The subject_id of every v1 element of this batch, handed on to the batch
% passes (did2.convert.resolveEpochProbemap): Decided by Jess Haley,
% 2026-11-26 [no observes relation in v2] (did-schema
% docs/plans/did_v2_standing_wiring_plan.md), pass 1 writes no `observes`
% relation, and a later v1_to_v2 call resets did2.convert.elementSubjects
% (see its 'snapshot').
result.element_subjects = batchElementSubjects;
% Every v1 rig's plan, taken when this call loaded its indexes
% (did2.convert.rigPlans), for the batch passes.
result.rig_plans = batchRigPlans;
% The `element type` statements pass 1 did not build ([patch element type no
% longer built], Jess Haley, 2026-11-30), handed on to
% did2.convert.resolveEpochProbemap, which builds the ones it keeps; taken now,
% before a batch pass's own v1_to_v2 call resets the store.
result.deferred_element_types = did2.convert.deferredElementTypes('snapshot');
% The elements migrators_j.element carried whole under carry-181 instead of
% keeping an `element type` statement ([element type not rebuilt carries the
% element], Jess Haley, 2026-11-30), counted for the batch pass's report.
result.element_type_carries = did2.convert.deferredElementTypes('carries');
% The v1 elements migrators_j.element carried whole as malformed under
% carry-170, handed on to did2.convert.resolveEpochProbemap: Decided by Jess
% Haley, 2026-12-11 [an epoch file kept for a malformed element is malformed]
% (did-schema did_v2_go_forward_class_audit.md); taken now, before a batch
% pass's own v1_to_v2 call resets the store.
result.elements_carried_malformed = did2.convert.probemapSubjects('carried');

% PHASE 1, REPORT-ONLY (V_eta_ground_truth_plan.md). Count the data that
% migrates away without a trace: required depends_on edges left empty, and
% required fields whose value is present but vacuous (an all-blank struct).
%
% THE PARAGRAPH THAT WAS HERE IS NOW HISTORY, and the change of state matters
% enough to say so rather than overwrite it. It read: "Neither is visible to
% the existing gates ... This RAISES NOTHING and changes no outcome; it
% produces the census that ranks the repair work. Enforcement lands only once
% these counts reach zero."
%
% As of 2026-08-10 BOTH conditions ARE visible to the gates -- #38 and then
% #37 were armed by default in did2.schema.cache.strictMode -- so a document
% with an empty required edge now QUARANTINES here instead of migrating clean.
% Enforcement did NOT wait for these counts to reach zero; the team armed #37
% against a measured 7,233 on purpose, to see the issues rather than ship
% hollow documents.
%
% This audit still RAISES NOTHING and still changes no outcome. Its job has
% changed, though: it no longer decides WHEN to enforce, it PREDICTS what
% enforcement costs, over the same batch, by the same rules. When the census
% and the quarantine rollup disagree about a class, one of the two paired
% implementations has drifted -- that is the signal, and it is why they are
% locked together by test.
if options.Audits
    try
        result.silent_loss = did2.validate.silentLoss(migrated, ...
            'SchemaCache', options.SchemaCache);
    catch auditErr
        result.silent_loss = struct('audit_failed', auditErr.message);
    end

    % #64: the same shape one tier over -- a class declares payload FILES and the
    % document carries none, or carries bytes the class never declares. The schema
    % cache allows `file`/`files` as a top-level key and never looks inside, so
    % neither direction trips anything. REPORT ONLY, raises nothing.
    try
        result.file_list_audit = did2.validate.fileList(migrated, ...
            'SchemaCache', options.SchemaCache);
    catch fileErr
        result.file_list_audit = struct('audit_failed', fileErr.message);
    end

    % #52 EVIDENCE, not a gate: how many time references does one statement carry,
    % and what shapes occur when it carries more than one. The team has to name (or
    % decline to name) the roles of `time_reference_1..N`, and the one thing it does
    % not have is the distribution and the shapes over real data. This produces
    % them. REPORT ONLY -- it raises nothing and changes no outcome, and it proposes
    % no role vocabulary.
    %
    % It is a SEPARATE INSTRUMENT from silentLoss's `family_uniqueness_violation`,
    % which asks whether the members of a family violate the signed uniqueness rule.
    % A batch can satisfy that rule perfectly and still be full of shapes nobody has
    % decided the meaning of: distinct clocks and distinct anchors are both
    % "unique", and they are not the same modelling situation.
    try
        result.time_reference_families = did2.validate.timeReferenceFamilies( ...
            migrated, 'SchemaCache', options.SchemaCache);
    catch trfErr
        result.time_reference_families = struct('audit_failed', trfErr.message);
    end
else
    skipped = struct('audit_skipped', true);
    result.silent_loss = skipped;
    result.file_list_audit = skipped;
    result.time_reference_families = skipped;
end

if options.CheckReferences
    if ~isempty(options.ReferenceDatabase)
        result.references = did2.validate.references(migrated, ...
            'Database', options.ReferenceDatabase, 'ContextIds', contextSessionIds);
    else
        result.references = did2.validate.references(migrated, ...
            'ContextIds', contextSessionIds);
    end
end

if options.Verbose
    printSummary(result);
end
end

function bodies = normaliseInput(v1Bodies)
if iscell(v1Bodies)
    bodies = v1Bodies(:);
elseif isstruct(v1Bodies)
    if isscalar(v1Bodies)
        bodies = {v1Bodies};
    else
        bodies = cell(numel(v1Bodies), 1);
        for k = 1:numel(v1Bodies)
            bodies{k} = v1Bodies(k);
        end
    end
elseif (ischar(v1Bodies) && isvector(v1Bodies)) ...
        || (isstring(v1Bodies) && isscalar(v1Bodies))
    bodies = {char(v1Bodies)};
else
    error('did2:convert:badInput', ...
        'v1_to_v2 accepts struct, struct array, cell array, or JSON char.');
end
end

function out = ensureStruct(body)
if isstruct(body) && isscalar(body)
    out = body;
elseif ischar(body) || (isstring(body) && isscalar(body))
    decoded = jsondecode(char(body));
    if ~isstruct(decoded) || ~isscalar(decoded)
        error('did2:convert:badInput', ...
            'JSON body must decode to a JSON object (got %s).', class(decoded));
    end
    out = decoded;
else
    error('did2:convert:badInput', ...
        'v1 body must be a scalar struct or JSON char (got %s).', class(body));
end
end

function refuseUnknownSchemaVersion(body)
%REFUSEUNKNOWNSCHEMAVERSION Stop, rather than migrate a vintage we do not know.
%   A body whose `document_class.schema_version` is present but NOT on the
%   did_v1 -> did_v2 line is either RETIRED (an earlier name of the v2 stamp,
%   'V_eta' or 'V_delta', no longer accepted: [V_eta stamp not accepted], Jess
%   Haley, 2026-10-25) or written by a did2 NEWER than this one. Both are
%   refused with the same identifier; the message says which. There are
%   only two things to do with it and one of them is destructive:
%
%     convert it  -- run the v1-era per-class migrators
%                    over a document from the future, reshaping fields whose
%                    meaning this code does not know. SILENT, and lossy.
%     refuse it   -- quarantine with a named reason and let the caller decide.
%
%   The first version of the ordering fix chose CONVERT, on the reasoning that
%   an unrecognised name is "not at the target, so migrate it forward". That is
%   backwards: forward from WHERE is precisely what is unknown. Corrected on the
%   team's instruction, 2026-08-14 -- "an unrecognized version shouldn't
%   convert".
%
%   A body with NO schema_version at all is did_v1 and is NOT refused: absence
%   is the origin of the line (rank 0), not an unknown vintage. Collapsing those
%   two would quarantine every real v1 document in existence.
%
%   Thrown rather than returned so the per-body catch quarantines it with an
%   IDENTIFIER, which is what the rollup groups by -- message text interpolates
%   the version name and would scatter one failure kind across many groups.
if ~isstruct(body) || ~isscalar(body) ...
        || ~isfield(body, 'document_class') ...
        || ~isstruct(body.document_class) || ~isscalar(body.document_class) ...
        || ~isfield(body.document_class, 'schema_version')
    return;
end
sv = body.document_class.schema_version;
if isstring(sv) && isscalar(sv)
    sv = char(sv);
end
if ~ischar(sv) || isempty(sv)
    return;      % absent or blank == did_v1, the origin of the line
end
[~, known] = did2.convert.schemaVersionRank(sv);
if ~known && any(strcmp(sv, {'V_eta', 'V_delta'}))
    error('did2:convert:unknownSchemaVersion', ...
        ['document_class.schema_version is ''%s'', a RETIRED name of the v2 ' ...
         'stamp. did2 no longer accepts it: v2 documents are stamped ''%s'' ' ...
         '([V_eta stamp not accepted], 2026-10-25). Re-run the import or ' ...
         'migration that wrote this document with the current did2.'], ...
        sv, did2.schema.v2Stamp());
end
if ~known
    error('did2:convert:unknownSchemaVersion', ...
        ['document_class.schema_version is ''%s'', which is not on the ' ...
         'did_v1 -> did_v2 line this did2 knows. Refusing to migrate it: ' ...
         'this document was written by a NEWER did2, and running the v1-era ' ...
         'migrators over it would reshape fields whose meaning is unknown ' ...
         'here. Upgrade did2, or migrate this document with the version that ' ...
         'wrote it.'], sv);
end
end

function id = sourceIdOf(body)
%SOURCEIDOF The v1 document's base.id, or '' when it carries none.
id = '';
if isstruct(body) && isscalar(body) && ~isempty(did2.document.idOf(body))
    v = did2.document.idOf(body);
    if ischar(v); id = v; elseif isstring(v) && isscalar(v); id = char(v); end
end
end

function name = v1NameOf(body)
%V1NAMEOF The v1 base.name (or the legacy identity block's name) as text, ''
%   when there is none or it is empty.
name = '';
b = did2.convert.v1read.readBase(body);
v = b.name;
if ischar(v)
    name = v;
elseif isstring(v) && isscalar(v)
    name = char(v);
end
if isempty(strtrim(name))
    name = '';
end
end

function tf = isNameNotCarried(className)
%ISNAMENOTCARRIED True for a class whose v1 name is dropped by decision, so a
%   non-empty one neither carries the document (carry-106) nor is counted as
%   not kept: [jrclust settings-file name dropped] (Decided by Jess Haley,
%   2026-11-11, did-schema did_v2_go_forward_class_audit.md): the
%   settings-file name a `jrclust_clusters` holds (base.name, set by NDI's
%   writer from its `prmName` option, or the Soph vintage's ndi_document.name)
%   is not carried; the document migrates to its decided shape, and the round
%   trip lists the name as an accepted loss (did2.convert.roundtrip.wholeBatch).
%   It replaces [jrclust default name is notation] (2026-10-27), under which
%   only the default 'jrclust.prm' was notation and any other name carried.
tf = any(strcmp(className, {'jrclust_clusters'}));
end

function tf = v1NameIsKept(bodies, name)
%V1NAMEISKEPT True when an emitted document holds NAME, unchanged, in a
%   top-level `name` or `notes` field of one of its own blocks
%   (entity.name, acquisition_system.name, method.name, data_body.notes,
%   ...). `base`, `document_class`, `depends_on`, `files` and `statement` are
%   not read: a statement's notes are not its name.
tf = false;
skip = {'base', 'document_class', 'depends_on', 'files', 'file', 'statement'};
for k = 1:numel(bodies)
    b = bodies{k};
    if ~isstruct(b) || ~isscalar(b)
        continue;
    end
    if ~isfield(b, 'base') && isfield(b, 'id')
        % a FLAT document (did-schema #414): its classes' fields are its top
        % level; a statement's `notes` are still not its name
        own = {'name'};
        if isempty(did2.document.blockOf(b, 'statement')); own{end+1} = 'notes'; end
        for f = own
            if isfield(b, f{1}) && (ischar(b.(f{1})) || (isstring(b.(f{1})) ...
                    && isscalar(b.(f{1})))) && strcmp(char(b.(f{1})), name)
                tf = true;
                return;
            end
        end
        continue;
    end
    % serves carried did_v1 documents (did-schema#556, #569): a body with
    % class blocks here is a did_v1 document handed on to a later step, whose
    % class block keeps its name. Measured (did-schema#569, DID-matlab probe
    % branch claude/probe-nested-569 at 751cdd93, Quick migrator job
    % 153254419449, 3056 tests): 13 of 13 bodies reaching this scan were v1
    % daqreader_epochdata_ingested / daqreader_image_epochdata_ingested
    % documents (HAND_ON_CLASSES), 0 nested v2; 0 reached it in the Fixture
    % corpus job 153254419497
    fns = fieldnames(b);
    for j = 1:numel(fns)
        if any(strcmp(fns{j}, skip)) || ~isstruct(b.(fns{j})) || ~isscalar(b.(fns{j}))
            continue;
        end
        blk = b.(fns{j});
        for f = {'name', 'notes'}
            if isfield(blk, f{1}) && (ischar(blk.(f{1})) || (isstring(blk.(f{1})) ...
                    && isscalar(blk.(f{1})))) && strcmp(char(blk.(f{1})), name)
                tf = true;
                return;
            end
        end
    end
end
end

function tf = replacementIsStatement(bodies, sourceId)
%REPLACEMENTISSTATEMENT True when the emitted document that most directly
%   replaces the source -- the one holding its id, else the first -- is a
%   statement (it has a `statement` block).
tf = false;
pick = [];
for k = 1:numel(bodies)
    b = bodies{k};
    if isstruct(b) && isscalar(b) && ~isempty(did2.document.idOf(b)) && strcmp(char(did2.document.idOf(b)), sourceId)
        pick = b;
        break;
    end
end
if isempty(pick) && isstruct(bodies{1})
    pick = bodies{1};
end
tf = isstruct(pick) && isscalar(pick) && ~isempty(did2.document.blockOf(pick, 'statement'));   % either layout
end

function tf = hasLegacyBlockBesideBase(body)
%HASLEGACYBLOCKBESIDEBASE True when a v1 body holds a NON-EMPTY `ndi_document`
%   block beside `base`, which is read as `base` ([ndi_document read as base],
%   Decided by Jess Haley, 2026-10-31, amending [old ndi_document blocks
%   carry]). An EMPTY block -- [], JSON `{}`, or one whose every field is
%   empty -- states nothing: [empty ndi_document block is
%   notation] (Decided by Jess Haley, 2026-10-27: "Its absence is not a
%   loss"); the document converts, and the round trip counts a missing block
%   and an empty one as the same. A body with only `ndi_document` (a pre-2023
%   vintage, whose block IS its identity) is not this case.
tf = isstruct(body) && isscalar(body) && isfield(body, 'ndi_document') ...
    && isfield(body, 'base') && ~did2.convert.isEmptyBlock(body.ndi_document);
end

function [readBody, unplaced] = readLegacyBlockAsBase(body)
%READLEGACYBLOCKASBASE The reading copy of a raw v1 body whose legacy
%   `ndi_document` block beside `base` is read as `base` (Decided by Jess Haley,
%   2026-10-31 [ndi_document read as base], did-schema
%   did_v2_go_forward_class_audit.md: "But yes. a makes sense", to "treat
%   `ndi_document` as v1 `base`?"). READBODY is BODY with each of base.json's
%   four fields (id, session_id, name, datestamp) that `base` leaves empty read
%   from the block (did2.convert.v1read.readBase), and the block removed.
%   UNPLACED lists what the block states that `base` cannot hold, as
%   'ndi_document.<field>' paths: a field of the four the two state with
%   different non-empty values (readBase `conflict`), and a non-empty field
%   outside the four (`type`, `database_version`, the 2019 identity names).
%   The caller carries a body with UNPLACED under carry-100 ([fields outside
%   the template are malformed]); READBODY is then BODY. A body with no block
%   beside `base`, or an empty one ([empty ndi_document block is notation]),
%   is returned as it is.
readBody = body;
unplaced = {};
if ~hasLegacyBlockBesideBase(body)
    return;
end
if ~isstruct(body.ndi_document) || ~isscalar(body.ndi_document) ...
        || ~isstruct(body.base) || ~isscalar(body.base)
    unplaced = {'ndi_document'};   % not a block that can be read as `base`
    return;
end
b = did2.convert.v1read.readBase(body);
unplaced = b.conflict;
lextra = fieldnames(b.legacy_extra);
for k = 1:numel(lextra)
    if ~did2.convert.isEmptyBlock(b.legacy_extra.(lextra{k}))
        unplaced{end+1} = ['ndi_document.' lextra{k}]; %#ok<AGROW>
    end
end
if ~isempty(unplaced)
    return;
end
for f = {'id', 'session_id', 'name', 'datestamp'}
    if any(strcmp(b.present, f{1}))
        readBody.base.(f{1}) = b.(f{1});
    end
end
readBody = rmfield(readBody, 'ndi_document');
end

function name = rawV1ClassNameOf(body)
%RAWV1CLASSNAMEOF A raw v1 body's class name, as v1 spells it ('' if none).
%   The switch (did2.convert.rawV1Classes) is keyed on the v1 spelling, read by
%   did2.convert.v1read.readStamp.
stamp = did2.convert.v1read.readStamp(body);
name = stamp.class_name;
if ~ischar(name)
    name = '';
end
end

function [problems, checked] = laterStepTemplateProblems(body)
%LATERSTEPTEMPLATEPROBLEMS An `ensemble` or `generic_file` checked against
%   NDI's v1 template for its class at the locked main (did2.schema.v1Templates,
%   did2.validate.v1Document; Decided by Jess Haley, 2026-11-01 [ensemble and
%   generic_file checked as v1]). PROBLEMS lists what the document holds
%   outside the template ([fields outside the template are malformed]);
%   CHECKED is false when no template is set (DID_NDI_TEMPLATE_PATH /
%   NDI_MATLAB), and PROBLEMS is then empty: NOT CHECKED, counted by the
%   caller (`later_step_template_not_checked`), never read as valid.
%
%   A writer field the template omits counts as a template field (Decided by
%   Jess Haley, 2026-10-27 [writer fields over the template are template
%   fields]): NDI's ensemble writer, ndi.element.ensemble/buildMapDoc at the
%   locked main, adds `neuron_id_1`, `neuron_id_2`, ... with
%   add_dependency_value_n('neuron_id', ...), and ensemble.json declares only
%   `element_id` and `element_epoch_id` (ensemble_schema.json declares
%   `neuron_id`).
problems = {};
checked = false;
T = did2.schema.v1Templates();
if ~T.present
    return;
end
checked = true;
r = did2.validate.v1Document(body, T);
problems = r.problems;
if strcmp(r.class_name, 'ensemble')
    keep = true(size(problems));
    for k = 1:numel(problems)
        keep(k) = isempty(regexp(problems{k}, ...
            '^depends_on\(neuron_id_\d+\) \(not in the template\)$', 'once'));
    end
    problems = problems(keep);
end
end

function bodies = runRawV1Migrator(rawBody, className)
%RUNRAWV1MIGRATOR Run a switched class's migrator on the RAW v1 body.
%   A class listed by did2.convert.rawV1Classes has its own +migrators_j
%   migrator by definition ([early migration pieces fixed] (1): no identity
%   fallback), so a missing one is an error, which quarantines the document.
%   The migrator's name is the v1 name, except where rawV1Classes' one table
%   maps it (contrasttuning_calc -> contrast_tuning_calc, temporary).
fqn = ['did2.convert.migrators_j.', did2.convert.rawV1Classes(className)];
if isempty(which(fqn))
    error('did2:convert:rawV1NoMigrator', ...
        ['%s is listed by did2.convert.rawV1Classes but has no ' ...
        '+migrators_j migrator.'], className);
end
bodies = normaliseMigratorOutput(feval(str2func(fqn), rawBody));
end

function bodies = normaliseMigratorOutput(out)
%NORMALISEMIGRATOROUTPUT Coerce a migrator's output to a cell of bodies.
if iscell(out)
    bodies = out(:)';
elseif isstruct(out)
    if isscalar(out)
        bodies = {out};
    else
        bodies = cell(1, numel(out));
        for k = 1:numel(out)
            bodies{k} = out(k);
        end
    end
else
    error('did2:convert:badMigratorOutput', ...
        'A split migrator must return a struct or cell of bodies (got %s).', ...
        class(out));
end
end

function cache = outboundSchemaCache(cache)
% The cache the batch validates against: the caller's, else the shared one.
if isempty(cache)
    cache = did2.schema.cache.shared();
end
end

function body = dropOutboundSessionId(body, targetVersion, sessionStated)
%DROPOUTBOUNDSESSIONID A v2 body leaves pass 1 with no stored session id.
%
%   ONE PLACE, ON THE WAY OUT, FOR EVERY CONVERTED BODY (every body that is
%   not carried or handed on as v1), immediately before validation.
%
%   `session_id` -> NOTHING, when SESSIONSTATED (a flat schema whose root
%   declares no `session_id`: did2.schema.cache/sessionIsStated; Decided by
%   Jess Haley, 2026-11-30 [session membership is stated, not stored]): any
%   `session_id` edge is removed, and the document's sessions come from its
%   stated links (did2.database.deriveSessionMembership). The id it had is
%   noted in did2.convert.sessionLedger under the body's id, for the batch
%   passes (did2.convert.sessionOf); never in the body.
%
%   NO NESTED `base` IS READ OR WRITTEN HERE. This step used to rename a
%   `base` block's `datestamp` to `creation_timestamp` and move or drop its
%   `session_id`. The bodies that still reached it with a v1 `base` were the
%   v1 documents a migrator returned unchanged; they are now handed on
%   exactly as v1 wrote it, stamped did_v1, and never come here (Decided by
%   Jess Haley, 2026-12-16 [unchanged passthroughs are v1 as written];
%   did-schema#569, [no nested v2 governs stored documents]). A converted
%   body is flat: its creation time is a top-level field its migrator wrote.
arguments
    body
    targetVersion (1,:) char
    sessionStated (1,1) logical = false
end
if ~did2.convert.isV2Set(targetVersion)
    return;
end
if sessionStated
    % the session the body is dropping is kept OUTSIDE it, for the batch
    % passes that group by session (did2.convert.sessionOf)
    did2.convert.sessionLedger('record', did2.document.idOf(body), ...
        did2.schema.cache.sessionIdOf(body));
    body = dropSessionIdEdge(body);
end
end

function body = dropSessionIdEdge(body)
%DROPSESSIONIDEDGE A v2 body with no `session_id` edge
%   ([session membership is stated, not stored]). A top-level field is left
%   alone: a flat class may declare a field of that name, and an undeclared
%   one fails validation.
if ~isfield(body, 'depends_on') || isempty(body.depends_on)
    return;
end
deps = body.depends_on;
if iscell(deps)
    keep = true(1, numel(deps));
    for k = 1:numel(deps)
        keep(k) = ~(isstruct(deps{k}) && isfield(deps{k}, 'name') ...
            && strcmp(char(deps{k}.name), 'session_id'));
    end
    body.depends_on = deps(keep);
elseif isstruct(deps) && isfield(deps, 'name')
    body.depends_on = deps(~arrayfun(@(d) strcmp(char(d.name), 'session_id'), deps));
end
end

function ts = currentUTCTimestamp()
ts = char(datetime('now', 'TimeZone', 'UTC', ...
    'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z'''));
end

function text = encodeForQuarantine(rawBody)
if ischar(rawBody) || (isstring(rawBody) && isscalar(rawBody))
    text = char(rawBody);
elseif isstruct(rawBody)
    try
        % the v1 body as v1 wrote it: NaN / Infinity kept (jsonencodenan)
        text = jsonencode(rawBody, 'ConvertInfAndNaN', false);
    catch
        text = '';
    end
else
    text = '';
end
end

function [id, depNames, depIds] = sourceEdges(body)
%SOURCEEDGES A v1 source's id (base.id, or its legacy identity block's) and
%   its depends_on edges (did2.convert.v1read), for carryDependents.
id = '';
depNames = {};
depIds = {};
try
    b = did2.convert.v1read.readBase(body);
    if ischar(b.id); id = b.id; end
    deps = did2.convert.v1read.readDependsOn(body);
    for k = 1:numel(deps)
        if ischar(deps(k).document_id) && ~isempty(deps(k).document_id)
            depNames{end+1} = char(deps(k).name); %#ok<AGROW>
            depIds{end+1} = deps(k).document_id; %#ok<AGROW>
        end
    end
catch
end
end

function rows = carryRowsCited(details)
%CARRYROWSCITED The carry register rows ('carry-NNN') DETAILS cite, sorted.
rows = {};
for j = 1:numel(details)
    toks = regexp(char(details{j}), '\[(carry-\d{3})\]', 'tokens');
    for t = 1:numel(toks)
        rows{end+1} = toks{t}{1}; %#ok<AGROW>
    end
end
rows = unique(rows);
end

function carryOneEpochsWithElement(done, carried, withElement, cls, ids, ...
        depNames, depIds, carryRows)
%CARRYONEEPOCHSWITHELEMENT [global-clock oneepoch carried with its element]
%   (Decided by Jess Haley, 2026-10-30, did-schema
%   V_eta_go_forward_class_audit.md, "Q5 a"): "in the generic stage a
%   global-clock `oneepoch` is carried with its output element (carry-062 /
%   carry-063 / carry-064, which already carry every such element)".
%
%   migrators_j.oneepoch hands such a oneepoch back unchanged with a
%   `carried_with_element` note; the loop carried it (stamped did_v1, a
%   passthrough) without a `carried_as_v1` note, because a per-document
%   migrator cannot see how its element was carried. Here, once every source
%   and every dependent of a carried source is placed, each one gets its
%   `carried_as_v1` note: the `[carry-NNN]` rows its element's own carry
%   note cites (carryDependents' carry-064 for an element carried there).
%   An element that is not carried in this batch (not in it, or converted:
%   the decision says every such element is carried, so this is a finding,
%   not a reading) gives a note that says so and cites no row; the oneepoch
%   is carried all the same, since nothing converts it.
for k = reshape(find(done & carried & withElement), 1, [])
    elementId = '';
    j = find(strcmp(depNames{k}, 'element_id'), 1);
    if ~isempty(j)
        elementId = char(depIds{k}{j});
    end
    e = [];
    if ~isempty(elementId)
        e = find(done & strcmp(ids, elementId) & strcmp(cls, 'element'), 1);
    end
    if ~isempty(e) && carried(e) && ~isempty(carryRows{e})
        tags = strjoin(cellfun(@(r) ['[' r ']'], carryRows{e}, ...
            'UniformOutput', false), ' ');
        % carry-register: forwarded (the rows its output element's own carry
        % note cites, read from that note: the element rows of the register)
        did2.convert.reportNote('carried_as_v1', cls{k}, ids{k}, sprintf( ...
            ['%s a oneepoch on a global clock, carried with its output element ' ...
            '%s ([global-clock oneepoch carried with its element])'], tags, elementId));
    else
        if isempty(elementId)
            why = 'names no element_id';
        elseif isempty(e)
            why = sprintf('names element %s, which is not in this batch', elementId);
        elseif carried(e)
            why = sprintf('names element %s, whose carry note cites no register row', elementId);
        else
            why = sprintf('names element %s, which this batch does not carry', elementId);
        end
        % carry-register: none (the decision expects every such element to be
        % carried; one that is not is reported here, no row invented)
        did2.convert.reportNote('carried_as_v1', cls{k}, ids{k}, sprintf( ...
            ['a oneepoch on a global clock, not carried with its output element: ' ...
            'it %s ([global-clock oneepoch carried with its element])'], why));
    end
end
end

function [migrated, passthrough, names, counts, carried, outs] = carrySeveralMetadataForms( ...
        bodies, migrated, passthrough, names, counts, done, carried, target, ...
        cls, ids, outs)
%CARRYSEVERALMETADATAFORMS [several metadata forms are malformed] (Decided by
%   Jess Haley, 2026-11-25, did-schema docs/plans/did_v2_go_forward_class_audit.md):
%   "a dataset with more than one `metadata_editor` form is malformed source
%   data: none of its forms and not its openMINDS graph is converted, all are
%   carried unchanged as v1, and the migration report names the dataset and
%   the number of forms as malformed." NDI-matlab `origin/main`
%   +metadata_ds_core/saveEditor2Doc.m deletes every existing
%   `metadata_editor` document before it saves one, and
%   +metadata_app/+fun/readExistingMetadata.m reads only the first, so NDI's
%   writer never leaves two.
%
%   After every source has migrated: the `metadata_editor` sources of this
%   batch are grouped by their dataset (base.session_id, the dataset's id: the
%   form is saved into the dataset's own session). In a dataset with more
%   than one, each CONVERTED form has its documents replaced by its v1 source
%   carried whole (the raw document, as every other carry), stamped did_v1
%   and recorded as a passthrough; a form already carried stays carried.
%   EVERY form of that dataset gets a `carried_as_v1` note naming the dataset
%   and the number of forms as malformed, so the run's migration report lists
%   each form with that reason. A form with no dataset id is left as it is.
%   The graph is carried by did2.convert.resolveOpenmindsCitations, which
%   reads these forms (all carried) from result.source_outputs.
%   OUTS (each source's indices into MIGRATED) is returned renumbered for the
%   documents removed, so carryDependents, which reads it next, still finds
%   every source's documents; a form carried here owns its v1 document.
isForm = cellfun(@(c) ischar(c) && strcmp(c, 'metadata_editor'), cls);
formIdx = reshape(find(done & ~target & isForm), 1, []);
if numel(formIdx) < 2
    return;
end
dsOf = repmat({''}, 1, numel(formIdx));
for j = 1:numel(formIdx)
    body = ensureStruct(bodies{formIdx(j)});
    if isfield(body, 'base') && isstruct(body.base) && isfield(body.base, 'session_id') ...
            && ~isempty(body.base.session_id)
        dsOf{j} = char(body.base.session_id);
    end
end
datasets = unique(dsOf(~cellfun(@isempty, dsOf)));
drop = false(1, numel(migrated));
for d = 1:numel(datasets)
    here = formIdx(strcmp(dsOf, datasets{d}));
    if numel(here) < 2
        continue;
    end
    detail = sprintf(['[carry-120] malformed: dataset %s holds %d metadata_editor forms (%s); ' ...
        'NDI''s writer keeps one, so none of them, and not the dataset''s openMINDS ' ...
        'graph, is converted ([several metadata forms are malformed], Jess Haley, ' ...
        '2026-11-25)'], datasets{d}, numel(here), strjoin(reshape(ids(here), 1, []), ', '));
    for k = here
        if ~carried(k)
            body = ensureStruct(bodies{k});   % the v1 source, as every carry
            if isfield(body, 'document_class') && isstruct(body.document_class)
                body.document_class.schema_version = 'did_v1';
            end
            for i = outs{k}
                [names, counts] = dropClassCounter(names, counts, migrated{i}.className());
            end
            drop(outs{k}) = true;
            migrated{end+1} = did2.document(body); %#ok<AGROW>
            drop(end+1) = false; %#ok<AGROW>
            outs{k} = numel(migrated);
            [names, counts] = bumpClassCounter(names, counts, cls{k});
            passthrough([passthrough.input_index] == k) = [];
            passthrough(end+1) = struct('input_index', k, 'id', ids{k}, ...
                'class_name', cls{k}, 'body', body); %#ok<AGROW>
            carried(k) = true;
        end
        % [malformed cases cite carry-120] (Jess Haley, 2026-11-26, did-schema
        % did_v2_go_forward_class_audit.md): the note cites carry-120 [values
        % no writer produces are malformed]
        % carry-register: carry-120
        did2.convert.reportNote('carried_as_v1', cls{k}, ids{k}, detail);
    end
end
if ~any(drop)
    return;
end
kept = ~drop;
renumber = cumsum(kept);
for j = 1:numel(outs)
    o = outs{j};
    if isempty(o); continue; end
    outs{j} = renumber(o(kept(o)));
end
migrated = migrated(kept);
end

function [migrated, passthrough, names, counts, carried, carryRows] = carryDependents(bodies, ...
        migrated, passthrough, names, counts, done, carried, target, ...
        cls, ids, depNames, depIds, outs, carryRows)
%CARRYDEPENDENTS [dependents of a carried document carry] (Jess Haley,
%   2026-10-26, did-schema V_eta_go_forward_class_audit.md): "a document whose
%   edge points at a document carried as v1 (e.g. an element_epoch,
%   position_metadata or spike train of a carried element) is carried too,
%   down the chain, rather than converting with an edge to a v1 document"
%   (carry-064, any class).
%
%   After every source has been migrated: a CONVERTED source (not carried, not
%   quarantined, not already a v2 document) any of whose depends_on edges names
%   the id of a CARRIED source in this batch has its documents replaced by its
%   v1 source carried whole -- the raw document, as every other carry --
%   stamped did_v1, recorded as a passthrough, and noted
%   `carried_as_v1` citing carry-064. Repeated until nothing changes, so a
%   chain carries to its end. A carried document outside this batch is not
%   seen. The notes the source's conversion left stay in the report.
%
%   THE ROOT CARRY. The note names, after carry-064, the rows that carry the
%   document the edge names (CARRYROWS of that document, carry-064 left out;
%   down a chain, the rows at its root): "... which is carried as v1 (carried
%   by [carry-062])". A document carried here gets carry-064 and those rows in
%   CARRYROWS. The note's first row stays carry-064, which is what NDI's
%   carryUnchangedAsV1 attributes it to.
%
%   NOT A v1 END STATE, so not followed: a document pass 1 carries only to hand
%   it to NDI's second pass, which converts it -- `stimulus_presentation`
%   (carry-045: "a retired class, decomposed by NDI's second pass") and
%   `daqmetadatareader_epochdata_ingested` (carry-046: "made an opaque_body of
%   the epoch's presentation by NDI's second pass"). An edge to one of them
%   does not end as "an edge to a v1 document", which is what the decision
%   prevents; following it would carry every stimulus response.
%   `control_stimulus_ids` is handed on the same way (carry-152, [control
%   records carried in pass 1], Jess Haley, 2026-10-30: "with
%   `stimulus_presentation`'s reason").
%   `openminds_stimulus` likewise (carry-165, [v1 passthroughs accepted]):
%   NDI's second pass reads it toward interaction_purpose.
handedOn = {'stimulus_presentation', 'daqmetadatareader_epochdata_ingested', ...
    'control_stimulus_ids', 'openminds_stimulus'};
isHandedOn = cellfun(@(c) ischar(c) && any(strcmp(c, handedOn)), cls);
carriedIds = ids(done & carried & ~isHandedOn);
carriedIds = carriedIds(~cellfun(@isempty, carriedIds));
if isempty(carriedIds)
    return;
end
drop = false(1, numel(migrated));
changed = true;
while changed
    changed = false;
    for k = reshape(find(done & ~carried & ~target), 1, [])
        j = find(ismember(depIds{k}, carriedIds), 1);
        if isempty(j)
            continue;
        end
        body = ensureStruct(bodies{k});   % the v1 source, as every carry
        if isfield(body, 'document_class') && isstruct(body.document_class)
            body.document_class.schema_version = 'did_v1';
        end
        for i = outs{k}
            [names, counts] = dropClassCounter(names, counts, migrated{i}.className());
        end
        drop(outs{k}) = true;
        migrated{end+1} = did2.document(body); %#ok<AGROW>
        drop(end+1) = false; %#ok<AGROW>
        [names, counts] = bumpClassCounter(names, counts, cls{k});
        % ONE RECORD PER SOURCE. A source the loop recorded as a passthrough
        % (a migrator handed it back unchanged, no carry note: an
        % ontologyLabel, an E. coli imageStack) and that is carried here had
        % two records, the first naming the did_v2-stamped body that is no
        % longer emitted; NDI's carryUnchangedAsV1 then counted the one
        % document twice (once changed_after_pass_one, once carried_as_v1).
        % The carry replaces that record.
        passthrough([passthrough.input_index] == k) = [];
        passthrough(end+1) = struct('input_index', k, 'id', ids{k}, ...
            'class_name', cls{k}, 'body', body); %#ok<AGROW>
        % the rows that carry the document its edge names (its root carry)
        p = find(strcmp(ids, depIds{k}{j}), 1);
        roots = {};
        if ~isempty(p)
            roots = carryRows{p};
            roots = roots(~strcmp(roots, 'carry-064'));
        end
        why = sprintf('[carry-064] needs_mapping: its %s edge names %s, which is carried as v1', ...
            depNames{k}{j}, depIds{k}{j});
        if ~isempty(roots)
            why = sprintf('%s (carried by %s)', why, strjoin(cellfun(@(r) ['[' r ']'], ...
                roots, 'UniformOutput', false), ' '));
        end
        % carry-register: carry-064 (and, forwarded, the rows of the document its edge names)
        did2.convert.reportNote('carried_as_v1', cls{k}, ids{k}, why);
        carryRows{k} = unique([{'carry-064'}, reshape(roots, 1, [])]);
        carried(k) = true;
        if ~isempty(ids{k})
            carriedIds{end+1} = ids{k}; %#ok<AGROW>
        end
        changed = true;
    end
end
migrated = migrated(~drop);
end

function rep = carriedV1TemplateCheck(bodies, carried, done, cls, ids, validate)
%CARRIEDV1TEMPLATECHECK [carried v1 validates against NDI templates]: each
%   carried source checked against NDI-matlab's v1 template for its class.
%   Denominators first: carried_inspected, then checked / valid / invalid.
rep = struct('checked', false, 'reason', '', 'template_root', '', ...
    'template_count', 0, 'carried_inspected', nnz(carried & done), ...
    'valid', 0, 'invalid', 0, 'invalid_by_class', struct(), ...
    'problems_sample', {{}}, 'problem_ids_sample', {{}});
if ~validate
    rep.reason = 'NOT CHECKED: Validate is off';
    return;
end
try
    T = did2.schema.v1Templates();
catch err
    rep.reason = ['NOT CHECKED: the templates could not be read: ' err.message];
    return;
end
rep.template_root = T.root;
rep.template_count = T.count;
if ~T.present
    rep.reason = ['NOT CHECKED: no NDI v1 templates (set DID_NDI_TEMPLATE_PATH to ' ...
        'NDI-matlab src/ndi/ndi_common/database_documents at the locked main)'];
    return;
end
rep.checked = true;
for k = reshape(find(carried & done), 1, [])
    try
        r = did2.validate.v1Document(ensureStruct(bodies{k}), T);
        ok = r.ok;
        problems = r.problems;
    catch err
        ok = false;
        problems = {['unreadable: ' err.message]};
    end
    if ok
        rep.valid = rep.valid + 1;
        continue;
    end
    rep.invalid = rep.invalid + 1;
    f = matlab.lang.makeValidName(char(cls{k}));
    if isfield(rep.invalid_by_class, f)
        rep.invalid_by_class.(f) = rep.invalid_by_class.(f) + 1;
    else
        rep.invalid_by_class.(f) = 1;
    end
    if numel(rep.problems_sample) < 20
        rep.problems_sample{end+1} = strjoin(problems, '; ');
        rep.problem_ids_sample{end+1} = char(ids{k});
    end
end
end

function [migrated, passthrough, names, counts, carried] = carryUnrebuiltSessionLists( ...
        bodies, migrated, passthrough, names, counts, done, carried, target, ...
        cls, ids, depIds)
%CARRYUNREBUILTSESSIONLISTS [fit classes kept; session list rebuilt] (Decided
%   by Jess Haley, 2026-10-27, did-schema V_eta_go_forward_class_audit.md):
%   "`dataset_session_info` (still written by NDI-matlab main +dataset/dir.m,
%   +session/dir.m) is not retired and writes no V2 document: the round trip
%   rebuilds it from the session entities' `included_in` relations to the
%   dataset, and one that does not rebuild exactly is carried whole as v1".
%
%   migrators_j.dataset_session_info writes nothing. Here, after every source
%   has migrated, each such source's list is rebuilt from the batch: the
%   CONVERTED `session_in_a_dataset` sources of the same dataset (base.session_id),
%   in batch order, each one's v1 block -- what its own round trip rebuilds
%   from its membership relation (testRawV1RoundTripSession). The list must be
%   the v1 `dataset_session_info.dataset_session_info` exactly: the same
%   number of entries, in order, each equal field by field. Anything else --
%   a member missing, carried or quarantined, an extra member, another order,
%   another value -- carries the document whole as v1 (the v1 source, as every
%   other carry). The register
%   row is carry-118 (awaiting_home).
%
%   ITS ID. [a rebuilt document may lose its id] (Decided by Jess Haley,
%   2026-10-27, amending [every v1 id survives]): a list that rebuilds writes
%   no v2 document and so keeps no id, which is allowed only when no other
%   document references it; a list some source in the batch names by an edge
%   is carried whole as v1 instead.
isList = cellfun(@(c) ischar(c) && strcmp(c, 'dataset_session_info'), cls);
for k = reshape(find(done & ~carried & ~target & isList), 1, [])
    body = ensureStruct(bodies{k});
    entries = struct([]);
    if isfield(body, 'dataset_session_info') && isstruct(body.dataset_session_info) ...
            && isfield(body.dataset_session_info, 'dataset_session_info')
        entries = body.dataset_session_info.dataset_session_info;
    end
    datasetId = '';
    if isfield(body, 'base') && isstruct(body.base) && isfield(body.base, 'session_id')
        datasetId = char(body.base.session_id);
    end
    rebuilt = {};
    for j = reshape(find(done & ~carried & ~target), 1, [])
        if ~strcmp(cls{j}, 'session_in_a_dataset')
            continue;
        end
        m = ensureStruct(bodies{j});
        % serves carried did_v1 documents (did-schema#556): m is a v1 session_in_a_dataset body, which keeps base.session_id
        if ~isfield(m, 'base') || ~isstruct(m.base) || ~isfield(m.base, 'session_id') ...
                || ~strcmp(char(m.base.session_id), datasetId) ...
                || ~isfield(m, 'session_in_a_dataset') || ~isstruct(m.session_in_a_dataset)
            continue;
        end
        rebuilt{end+1} = m.session_in_a_dataset; %#ok<AGROW>
    end
    why = '';
    if ~isstruct(entries) && ~isempty(entries)
        why = 'its list is not a struct array';
    elseif numel(entries) ~= numel(rebuilt)
        why = sprintf('%d entries; the converted memberships of dataset %s rebuild %d', ...
            numel(entries), datasetId, numel(rebuilt));
    else
        for e = 1:numel(entries)
            if ~isequaln(entries(e), rebuilt{e})
                why = sprintf('entry %d differs from the membership the batch rebuilds', e);
                break;
            end
        end
    end
    if isempty(why) && ~isempty(ids{k})
        for j = reshape(find(done), 1, [])
            if j ~= k && iscell(depIds{j}) && any(strcmp(depIds{j}, ids{k}))
                why = sprintf(['document %s references it, so its id must survive ' ...
                    '([a rebuilt document may lose its id])'], char(ids{j}));
                break;
            end
        end
    end
    if isempty(why)
        continue;
    end
    if isfield(body, 'document_class') && isstruct(body.document_class)
        body.document_class.schema_version = 'did_v1';
    end
    migrated{end+1} = did2.document(body); %#ok<AGROW>
    [names, counts] = bumpClassCounter(names, counts, cls{k});
    passthrough([passthrough.input_index] == k) = [];
    passthrough(end+1) = struct('input_index', k, 'id', ids{k}, ...
        'class_name', cls{k}, 'body', body); %#ok<AGROW>
    % carry-register: carry-118
    did2.convert.reportNote('carried_as_v1', cls{k}, ids{k}, sprintf( ...
        ['[carry-118] awaiting_home: the session list does not rebuild from the dataset''s ' ...
        'memberships: %s ([fit classes kept; session list rebuilt])'], why));
    carried(k) = true;
end
end

function [names, counts] = dropClassCounter(names, counts, name)
idx = find(strcmp(names, name), 1);
if ~isempty(idx) && counts(idx) > 0
    counts(idx) = counts(idx) - 1;
end
end

function [names, counts] = bumpClassCounter(names, counts, name)
idx = find(strcmp(names, name), 1);
if isempty(idx)
    names{end+1} = name;
    counts(end+1) = 1;
else
    counts(idx) = counts(idx) + 1;
end
end

function tbl = buildByClassTable(names, counts)
tbl = struct();
for k = 1:numel(names)
    fieldName = matlab.lang.makeValidName(names{k});
    tbl.(fieldName) = counts(k);
end
end

function printSummary(result)
fprintf('did2.convert.v1_to_v2 summary:\n');
fprintf('  total:            %d\n', result.summary.total);
fprintf('  migrated_count:   %d\n', result.summary.migrated_count);
fprintf('  quarantine_count: %d\n', result.summary.quarantine_count);
printUnconverted(result);
printFragments(result);
printEmittedNothing(result);
printDimensionTerms(result);
printStimulusControlEdges(result);
printTuningResponseVariable(result);
printTuningAxisNaming(result);
printByteOrder(result);
printTuningFitModels(result);
printReferencePoints(result);
printMigrationNotes(result);
printLegacyNdiDocument(result);
printUnnamedRigs(result);
printSilentLoss(result);
printQuarantine(result);
end

function s = unnamedRigSummary(isRig, unnamed, done, carried, ids)
%UNNAMEDRIGSUMMARY [unnamed rig is malformed] (Decided by Jess Haley,
%   2026-11-26, did-schema docs/plans/did_v2_standing_wiring_plan.md): "a v1
%   rig with no name is malformed source data: its documents are carried
%   unchanged as v1 and the migration report names it as malformed". Of the
%   v1 daqsystems routed to +migrators_j/daqsystem.m (`daqsystems_inspected`,
%   the denominator, reported first and whatever it is), how many converted,
%   how many were carried as v1 (for any reason, carryDependents included),
%   how many quarantined, and how many were carried because the rig has no
%   name (`unnamed_carried_malformed`), each named in `malformed` as
%   'rig <id>: <reason>'. Every such rig also has a `carried_as_v1` note, so
%   the run's migration report lists it with the same reason.
%   `converted + carried_as_v1 + quarantined == daqsystems_inspected`.
idx = reshape(find(unnamed & isRig), 1, []);
malformed = cell(1, numel(idx));
for j = 1:numel(idx)
    malformed{j} = sprintf(['rig %s: no name (base.name absent or empty), so ' ...
        'no device is minted; carried unchanged as v1'], char(ids{idx(j)}));
end
s = struct( ...
    'daqsystems_inspected', sum(isRig), ...
    'converted', sum(isRig & done & ~carried), ...
    'carried_as_v1', sum(isRig & done & carried), ...
    'quarantined', sum(isRig & ~done), ...
    'unnamed_carried_malformed', numel(idx), ...
    'malformed', {malformed});
end

function printUnnamedRigs(result)
% [unnamed rig is malformed] (Jess Haley, 2026-11-26): denominator first.
if ~isfield(result.summary, 'unnamed_rigs'); return; end
R = result.summary.unnamed_rigs;
fprintf(['  rigs (v1 daqsystem): %d inspected -> %d converted, %d carried as ' ...
    'v1, %d quarantined; %d MALFORMED (no name), carried as v1\n'], ...
    R.daqsystems_inspected, R.converted, R.carried_as_v1, R.quarantined, ...
    R.unnamed_carried_malformed);
for j = 1:numel(R.malformed)
    fprintf('    MALFORMED: %s\n', R.malformed{j});
end
end

function [n, noNode] = dimensionTermCounts(body)
%DIMENSIONTERMCOUNTS The dimensions BODY writes (in its `data` and
%   `acquisition_epoch` blocks) and how many of them have a term with no node.
%   A FLAT document (did-schema #414) keeps them at its top level, read once
%   when either class is in its chain (did2.document.blockOf).
n = 0;
noNode = 0;
holders = {};
if isstruct(body) && isscalar(body) && ~isfield(body, 'base') && isfield(body, 'id')
    if ~isempty(did2.document.blockOf(body, 'data')) ...
            || ~isempty(did2.document.blockOf(body, 'acquisition_epoch'))
        holders = {body};
    end
end
% a nested `data` / `acquisition_epoch` block is not read (V_eta blocks; no
% nested-v2 reader is kept, [no nested v2; layout switch is temporary],
% did-schema#556)
for h = 1:numel(holders)
    if ~isfield(holders{h}, 'dimensions')
        continue;
    end
    d = holders{h}.dimensions;
    if iscell(d)
        d = d(cellfun(@isstruct, d));
    elseif isstruct(d)
        d = num2cell(d);
    else
        continue;
    end
    for k = 1:numel(d)
        n = n + 1;
        t = [];
        if isfield(d{k}, 'term'); t = d{k}.term; end
        if iscell(t) && ~isempty(t); t = t{1}; end
        node = '';
        if isstruct(t) && ~isempty(t) && isfield(t, 'node'); node = t(1).node; end
        if isempty(node) || (isstring(node) && strlength(node) == 0)
            noNode = noNode + 1;
        end
    end
end
end

function s = dimensionTermSummary(nDocs, classes, written, noNode)
%DIMENSIONTERMSUMMARY summary.dimension_terms: DENOMINATORS FIRST
%   (documents_inspected, dimensions_written), then without_node, then per
%   class {dimensions_written, without_node}. A class that writes no
%   dimension has no row; documents_inspected says how many were looked at.
byClass = struct();
for k = 1:numel(classes)
    byClass.(matlab.lang.makeValidName(classes{k})) = struct( ...
        'dimensions_written', written(k), 'without_node', noNode(k));
end
s = struct('documents_inspected', nDocs, ...
    'dimensions_written', sum(written), ...
    'without_node', sum(noNode), ...
    'by_class', byClass);
end

function printDimensionTerms(result)
%PRINTDIMENSIONTERMS [covariate details] 5.4: dimensions whose term has no node.
if ~isfield(result.summary, 'dimension_terms'); return; end
d = result.summary.dimension_terms;
fprintf(['  dimension terms: %d of %d dimension(s) written have a term with ' ...
    'no node (%d migrated document(s) inspected)\n'], d.without_node, ...
    d.dimensions_written, d.documents_inspected);
cls = fieldnames(d.by_class);
for j = 1:numel(cls)
    r = d.by_class.(cls{j});
    fprintf('      %-40s %d of %d\n', cls{j}, r.without_node, r.dimensions_written);
end
end

function printStimulusControlEdges(result)
%PRINTSTIMULUSCONTROLEDGES [covariate rules named] 6.4: the v1
%   `stimulus_control_id` edges the response migrators drop ([control as
%   covariate]), against the response documents they converted.
dropped = 0;
total = 0;
if isfield(result.summary, 'migration_notes') ...
        && isfield(result.summary.migration_notes, 'stimulus_control_id')
    n = result.summary.migration_notes.stimulus_control_id;
    total = n.count;
    hit = strcmp(n.distinct_details, 'dropped');
    if any(hit); dropped = n.distinct_detail_counts(hit); end
end
fprintf(['  stimulus_control_id edges dropped: %d of %d converted stimulus ' ...
    'response document(s)\n'], dropped, total);
end

function printTuningResponseVariable(result)
%PRINTTUNINGRESPONSEVARIABLE [response variable] / [dF/F as variable]: the
%   folded tuning documents (jCalculation, one 'tuning_response_variable' note
%   each), DENOMINATOR FIRST, then how many had `variable` set from v1
%   `response_units` and how many got the general term EMPTY:0000398
%   "neural response" because the source was empty or its spelling
%   unrecognised ([unstated response variable], 2026-10-23).
total = 0;
names = {'neural firing rate', 'dF/F', 'not stated'};
counts = zeros(1, numel(names));
other = 0;
if isfield(result.summary, 'migration_notes') ...
        && isfield(result.summary.migration_notes, 'tuning_response_variable')
    n = result.summary.migration_notes.tuning_response_variable;
    total = n.count;
    for j = 1:numel(names)
        hit = strcmp(n.distinct_details, names{j});
        if any(hit); counts(j) = n.distinct_detail_counts(hit); end
    end
    other = total - sum(counts);
end
fprintf(['  tuning response variable: %d folded tuning document(s); set from ' ...
    'response_units: %d (neural firing rate %d, dF/F %d); general term ' ...
    '"neural response": %d (source empty %d, spelling unrecognised %d)\n'], ...
    total, counts(1) + counts(2), counts(1), counts(2), counts(3) + other, ...
    counts(3), other);
end

function printTuningFitModels(result)
%PRINTTUNINGFITMODELS [fit symbols need term nodes] (Decided by Jess Haley,
%   2026-12-03, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   did-schema #474): the tuning fits written with a model row (jCalculation,
%   one 'tuning_fit_model' note each), DENOMINATOR FIRST, then the count of
%   each '<stem> | <how>'. No note at all reads "not measured", never 0.
if ~isfield(result.summary, 'migration_notes') ...
        || ~isfield(result.summary.migration_notes, 'tuning_fit_model')
    fprintf('  tuning fits by model: not measured (no tuning fit with a model row written)\n');
    return;
end
n = result.summary.migration_notes.tuning_fit_model;
fprintf('  tuning fits by model: %d fit(s) written with a model row\n', n.count);
for k = 1:numel(n.distinct_details)
    fprintf('    %-45s %d\n', n.distinct_details{k}, n.distinct_detail_counts(k));
end
end

function printByteOrder(result)
%PRINTBYTEORDER Rule `byte_order_multibyte` ([one consistency batch], Jess
%   Haley, 2026-12-27) and [an unstated byte order is a gap] (Jess Haley,
%   2026-12-28, did-schema docs/plans/did_v2_go_forward_class_audit.md): the
%   sampled bodies of v1 binaries checked (one 'byte_order' note each,
%   did2.convert.byteOrderCounts), DENOMINATOR FIRST, then how many state
%   their byte order and how many list it as a gap. No note at all reads
%   "not measured", never 0.
if ~isfield(result.summary, 'migration_notes') ...
        || ~isfield(result.summary.migration_notes, 'byte_order')
    fprintf('  byte order: not measured (no sampled body of a v1 binary checked)\n');
    return;
end
c = did2.convert.byteOrderCounts(result.summary.migration_notes.byte_order);
fprintf(['  byte order: %d sampled body(ies) checked; multi-byte, stated: %d; ' ...
    'multi-byte, listed as a gap: %d; one-byte, none: %d; one-byte, stated: %d; ' ...
    'owner states no data type: %d; no reason recorded: %d; unread: %d\n'], ...
    c.bodies_checked, c.stated, c.gap_listed, c.single_byte_none, ...
    c.single_byte_stated, c.not_checked, c.no_detail, c.unread);
end

function printTuningAxisNaming(result)
%PRINTTUNINGAXISNAMING [tuning label choices confirmed] (Decided by Jess Haley,
%   2026-11-17, did-schema docs/plans/did_v2_go_forward_class_audit.md): the
%   folded raw tuning curves (jCalculation, one 'tuning_axis_naming' note
%   each), DENOMINATOR FIRST, then how many had their axis named from v1
%   independent_parameter and how many from the v1 display label, by why.
%   No note at all (no raw curve folded, or a run before the count) reads
%   "not measured", never 0.
if ~isfield(result.summary, 'migration_notes') ...
        || ~isfield(result.summary.migration_notes, 'tuning_axis_naming')
    fprintf('  tuning axis naming: not measured (no raw tuning curve folded)\n');
    return;
end
n = result.summary.migration_notes.tuning_axis_naming;
c = did2.convert.tuningAxisNamingCounts(n);
fprintf(['  tuning axis naming: %d folded raw tuning curve(s); named from ' ...
    'independent_parameter: %d; named from the v1 label: %d (no ' ...
    'independent_parameter %d, not in the name table %d, count not the ' ...
    'columns %d); no reason recorded: %d; unread reason: %d\n'], c.curves_folded, ...
    c.named_from_varied_parameter, c.named_from_label, ...
    c.label_no_independent_parameter, c.label_not_in_name_table, ...
    c.label_count_mismatch, c.no_detail, c.unread);
for k = 1:numel(c.not_in_name_table)
    fprintf('    not in the name table: %s (%d)\n', c.not_in_name_table{k}, ...
        c.not_in_name_table_counts(k));
end
end

function s = referencePointSummary(summary)
%REFERENCEPOINTSUMMARY [an unknown zero point is stated] (Decided by Jess
%   Haley, 2026-12-27, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#746): `coordinate_system.reference_point` is required,
%   and where the source never states where zero is it is NCIT:C179711
%   "Cannot Be Determined", not left out. Of the coordinate systems this call
%   wrote (`coordinate_systems_written`, summary.by_class, the DENOMINATOR,
%   reported first and whatever it is), how many a migrator noted as stated
%   unknown (`stated_unknown`: 'reference_point' report notes whose DETAIL
%   starts 'stated unknown:', written by +migrators_j/probe_geometry.m), and
%   the rest (`not_noted_unknown`: a reference point the source states, or a
%   coordinate system no migrator noted). `measured` is false when no
%   coordinate system was written: then the counts say nothing ("not
%   measured", never 0 of 0 read as clean).
written = 0;
if isfield(summary, 'by_class') && isfield(summary.by_class, 'coordinate_system')
    written = summary.by_class.coordinate_system;
end
unknown = 0;
if isfield(summary, 'migration_notes') ...
        && isfield(summary.migration_notes, 'reference_point')
    n = summary.migration_notes.reference_point;
    hit = startsWith(n.distinct_details, 'stated unknown:');
    unknown = sum(n.distinct_detail_counts(hit));
end
s = struct('coordinate_systems_written', written, ...
    'stated_unknown', unknown, ...
    'not_noted_unknown', written - unknown, ...
    'measured', written > 0);
end

function printReferencePoints(result)
%PRINTREFERENCEPOINTS [an unknown zero point is stated] (Jess Haley,
%   2026-12-27): the coordinate systems written, DENOMINATOR FIRST, then how
%   many state their zero point as NCIT:C179711 Cannot Be Determined
%   (referencePointSummary). None written reads "not measured", never 0.
if ~isfield(result.summary, 'reference_points'); return; end
R = result.summary.reference_points;
if ~R.measured
    fprintf(['  coordinate system reference_point: not measured (no coordinate ' ...
        'system written)\n']);
    return;
end
fprintf(['  coordinate system reference_point: %d coordinate system(s) written; ' ...
    'stated unknown (NCIT:C179711 Cannot Be Determined): %d; other: %d\n'], ...
    R.coordinate_systems_written, R.stated_unknown, R.not_noted_unknown);
end

function printMigrationNotes(result)
%PRINTMIGRATIONNOTES Notes migrators left (did2.convert.reportNote), per kind.
if ~isfield(result.summary, 'migration_notes'); return; end
notes = result.summary.migration_notes;
kinds = fieldnames(notes);
for k = 1:numel(kinds)
    n = notes.(kinds{k});
    fprintf('  migration note %s: %d document(s)\n', kinds{k}, n.count);
    cls = fieldnames(n.by_class);
    for j = 1:numel(cls)
        fprintf('      %-40s %d\n', cls{j}, n.by_class.(cls{j}));
    end
    % carries by carry register row (practice (d) of [migration reliability
    % practices], Jess Haley, 2026-10-26), denominator first: every carry,
    % then those citing a row and those citing none (reportNote 'collect')
    if isfield(n, 'register_rows')
        fprintf(['      by carry register row: %d carry note(s); citing a row %d; ' ...
            'citing no row %d\n'], n.count, n.notes_citing_a_row, ...
            n.notes_citing_no_row);
        for j = 1:numel(n.register_rows)
            fprintf('        %-38s %d\n', n.register_rows{j}, n.register_row_counts(j));
        end
    end
    % what the notes name (field_dropped: the field path), distinct, counted.
    % distinct_details is exact over every note; ids/details are a sample
    % (did2.convert.reportNote), so the sample is stated, never passed off
    % as the whole list.
    if isfield(n, 'distinct_details')
        [u, order] = sort(n.distinct_details);
        c = n.distinct_detail_counts(order);
        for j = 1:numel(u)
            fprintf('        %-38s %d\n', u{j}, c(j));
        end
    elseif isfield(n, 'details')
        d = n.details(~cellfun(@isempty, n.details));
        [u, ~, ix] = unique(d);
        for j = 1:numel(u)
            fprintf('        %-38s %d\n', u{j}, sum(ix == j));
        end
    end
    if isfield(n, 'sample_kept')
        fprintf('      ids held: %d of %d note(s) (a sample: the first %d per class)\n', ...
            n.sample_kept, n.count, n.sample_cap_per_class);
    end
end
end

function printLegacyNdiDocument(result)
%PRINTLEGACYNDIDOCUMENT How each body was routed, denominator first.
%
%   PRINTED UNCONDITIONALLY, including when every counter is zero: a zero row
%   means "no body in this batch took that route", and an absent line and a
%   zero line would be the same output, which is the failure this project
%   keeps paying for.
if ~isfield(result.summary, 'legacy_ndi_document'); return; end
L = result.summary.legacy_ndi_document;
fprintf('  routing: %d body(ies)\n', L.bodies_total);
fprintf('      %8d  already a v2 document\n', L.bodies_skipped_already_target);
fprintf('      %8d  read raw v1 by its migrator (did2.convert.rawV1Classes)\n', ...
    L.bodies_read_raw_v1);
fprintf('      %8d  carried whole, no migrator (did2.convert.noMigratorCarryRows)\n', ...
    L.bodies_carried_no_migrator);
fprintf(['      %8d  handed on to its later step (ensemble, generic_file): ' ...
    '%d checked against the NDI template, %d NOT CHECKED, %d carried ' ...
    'malformed\n'], L.bodies_handed_to_later_step, ...
    L.later_step_template_checked, L.later_step_template_not_checked, ...
    L.later_step_carried_malformed);
fprintf('      %8d  a superclass-only class standing alone, carried (carry-100)\n', ...
    L.bodies_carried_parent_only);
fprintf('      %8d  no migrator and no recorded decision: QUARANTINED\n', ...
    L.bodies_no_migrator_quarantined);
fprintf('      %8d  failed before routing\n', L.bodies_unreached);
fprintf('      %8d  held an `ndi_document` block beside `base` (read as `base`)\n', ...
    L.ndi_document_block_seen);
end

function printQuarantine(result)
%PRINTQUARANTINE Quarantines PER CLASS AND REASON, denominator first.
%
%   WHY THIS IS A ROLLUP AND NOT A LIST. Arming #37 (2026-08-10) is expected
%   to quarantine ~7,233 documents in two known rows --
%   stimulus_presentation.element_id 2,670 and (pre-#88) image_observation.subject_id
%   4,563. The previous version printed ONE LINE PER DOCUMENT, so that is
%   7,233 near-identical lines; the summary line above it prints ONE NUMBER,
%   7,233. Both are unreadable in the same way, from opposite ends: neither
%   lets you see a THIRD row appear.
%
%   A gate that is going to sit red for a while has exactly one job -- make a
%   NEW offender distinguishable from the known ones on the day it shows up.
%   So: group by (class, error identifier), largest first, denominator
%   printed FIRST and UNCONDITIONALLY per the standing rule, and keep a
%   bounded sample of full messages for the detail a count cannot carry.
%
%   Grouping is on the IDENTIFIER, not the message: messages interpolate
%   class and edge names, so grouping on text yields N groups of one.
%
%   The labels are rebuilt from the RAW entries rather than read off
%   summary.quarantine_by_class, deliberately. That table runs its keys
%   through matlab.lang.makeValidName so they can be struct fieldnames, which
%   rewrites both the '|' separator and the ':' inside every error identifier
%   into underscores -- 'a|did2:validation:x' renders as
%   'a_did2_validation_x', where the class/reason boundary is no longer
%   recoverable. The table stays for programmatic callers, matching the
%   existing by_class convention; the human-readable rollup is computed here
%   from strings that were never mangled.
if isempty(result.quarantine)
    return;
end
labels = {};
counts = [];
for k = 1:numel(result.quarantine)
    ident = result.quarantine(k).identifier;
    if isempty(ident); ident = '(no identifier)'; end
    label = sprintf('%s | %s', result.quarantine(k).class_name, ident);
    idx = find(strcmp(labels, label), 1);
    if isempty(idx)
        labels{end+1} = label; %#ok<AGROW>
        counts(end+1) = 1;     %#ok<AGROW>
    else
        counts(idx) = counts(idx) + 1;
    end
end
[counts, order] = sort(counts, 'descend');
names = labels(order);

% DENOMINATOR FIRST: how many documents were quarantined, out of how many
% inspected, across how many distinct (class, reason) rows. A count without
% its denominator is not evidence.
fprintf(['  quarantine: %d of %d document(s), in %d (class, reason) ' ...
    'row(s):\n'], numel(result.quarantine), result.summary.total, ...
    numel(names));
for k = 1:numel(names)
    fprintf('    %8d  %s\n', counts(k), names{k});
end

% A bounded sample of real messages. The counts say WHICH rows exist; a
% message says what one actually looked like. Capped so a red corpus run
% stays readable -- and the cap ANNOUNCES ITSELF rather than truncating
% silently, because a silent truncation is how a report starts lying.
sampleCap = 10;
shown = min(sampleCap, numel(result.quarantine));
fprintf('  quarantine sample (%d of %d shown):\n', shown, ...
    numel(result.quarantine));
for k = 1:shown
    fprintf('    [%s] %s\n', result.quarantine(k).class_name, ...
        result.quarantine(k).reason);
end
end


function printSilentLoss(result)
%PRINTSILENTLOSS Report-only census of data that migrates away unseen.
if ~isfield(result, 'silent_loss'); return; end
sl = result.silent_loss;
if isfield(sl, 'audit_failed')
    fprintf('  silent-loss audit: FAILED (%s)\n', sl.audit_failed);
    return;
end
if sl.empty_dependency_count == 0 && sl.vacuous_field_count == 0
    return;
end
fprintf(['  silent-loss audit (REPORT ONLY -- not a failure): %d empty required ' ...
         'edge(s), %d vacuous required field(s)\n'], ...
    sl.empty_dependency_count, sl.vacuous_field_count);
for k = 1:min(numel(sl.empty_required_dependency), 15)
    e = sl.empty_required_dependency(k);
    fprintf('    %6d  empty edge   %s.%s\n', e.count, e.class_name, e.edge_name);
end
for k = 1:min(numel(sl.vacuous_required_field), 15)
    f = sl.vacuous_required_field(k);
    fprintf('    %6d  blank value  %s / %s.%s\n', f.count, f.class_name, ...
        f.block, f.field_name);
end
end


function printFragments(result)
%PRINTFRAGMENTS Report-only: migrations that produced ONLY scaffolding.
%   The third failure mode, and the one nothing could see before. See
%   countFragments (below) for what it means and why it matters.
if ~isfield(result.summary, 'fragment_count'); return; end
if result.summary.fragment_count == 0; return; end
fprintf(['  FRAGMENTS (REPORT ONLY -- migrator emitted only scaffolding, ' ...
         'payload dropped): %d\n'], result.summary.fragment_count);
tbl = result.summary.fragment_by_class;
names = fieldnames(tbl);
counts = zeros(1, numel(names));
for k = 1:numel(names); counts(k) = tbl.(names{k}); end
[counts, order] = sort(counts, 'descend');
for k = 1:min(numel(names), 20)
    fprintf('    %6d  %s\n', counts(k), names{order(k)});
end
end

function printEmittedNothing(result)
%PRINTEMITTEDNOTHING Report-only: sources a migrator consumed into nothing.
%   Not a failure when the class is meant to fold away (a lightsheetZarrLevel
%   that holds no bytes); a count on any other class is the signal.
arguments
    result (1,1) struct
end

if ~isfield(result.summary, 'emitted_nothing_count'); return; end
if result.summary.emitted_nothing_count == 0; return; end
fprintf(['  emitted nothing (REPORT ONLY -- migrator consumed the source ' ...
         'and returned no document): %d\n'], result.summary.emitted_nothing_count);
tbl = result.summary.emitted_nothing_by_class;
names = fieldnames(tbl);
for k = 1:numel(names)
    fprintf('    %6d  %s\n', tbl.(names{k}), names{k});
end
end

function printUnconverted(result)
%PRINTUNCONVERTED Report-only: documents a migrator handed back unchanged.
%   Not a failure. A high count on a class that is meant to convert is the
%   signal; a class deferred to the NDI second pass is expected to be here.
if ~isfield(result.summary, 'unconverted_count'); return; end
if result.summary.unconverted_count == 0; return; end
fprintf(['  unconverted (REPORT ONLY -- migrator returned its input ' ...
         'unchanged): %d\n'], result.summary.unconverted_count);
tbl = result.summary.unconverted_by_class;
names = fieldnames(tbl);
counts = zeros(1, numel(names));
for k = 1:numel(names); counts(k) = tbl.(names{k}); end
[counts, order] = sort(counts, 'descend');
for k = 1:min(numel(names), 20)
    fprintf('    %6d  %s\n', counts(k), names{order(k)});
end
end

function c = classNameOfBody(b)
c = '';
if isstruct(b) && isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    c = char(b.document_class.class_name);
end
end
