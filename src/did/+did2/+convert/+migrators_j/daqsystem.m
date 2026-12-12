function bodies = daqsystem(preBody)
%DAQSYSTEM Brainstorm-J migrator: did_v1 daqsystem -> `acquisition_configuration`
%   (`acquisition_system` until [acquisition configuration renamed], Jess
%   Haley 2026-11-19; written as the class the loaded schema holds)
%   (configuration off `base`) + a `software` entity for its own
%   implementation class + the rig's `device` entity. 1 -> 3 (1 -> 2 when
%   there is no class name). base.id AND base.name PRESERVED on the
%   acquisition_system. A rig with no name is malformed and is carried
%   unchanged as v1 (see "A RIG WITH NO NAME" in the body).
%
%   ON A SCHEMA THAT RETIRES THE CONFIGURATION CLASSES (did2.convert.
%   rigsAreStated; did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-10 [DAQ setup is statements about the rig], 2026-12-11 [rig v1
%   ids go to their assertions], [rig v1 ids by own file; syncgraph
%   rebuilt]) the daqsystem becomes its rig's device entity, keeping the
%   daqsystem's id, with its "participates in" relation and the "epoch file
%   format" assertions no other v1 document's id goes to (statedRig, below).
%   The shape described next is the one written on a schema that keeps them.
%
%   CURRENT SHAPE (did-schema #88; the signed 2026-08-08 text further down
%   says `<- entity`; Jess Haley 2026-10-22 [audit mechanical
%   fixes 2] retired the stale names below, [required acquisition edges] H2a):
%       acquisition_system   base.id PRESERVED   name "intan1"
%          depends_on: software_id                -> software entity
%                      reader_id        REQUIRED  -> acquisition_reader
%                      epoch_file_pattern_id REQUIRED -> epoch_file_pattern
%                      epoch_parameter_reader_id (multiple) -> epoch_parameter_reader
%                      device_id                  -> entity, type device (the rig)
%       entity (type device)  name = the v1 rig name (no local_identifier)
%   (Jess Haley 2026-11-19 [acquisition system is a device entity],
%   [migration mints the device by name], [one device per session],
%   did-schema docs/plans/did_v2_standing_wiring_plan.md; see "THE RIG'S
%   DEVICE" at the end of the migrator body.) A probe's `connected to` wiring and the
%   rig's clocks name the device (did2.convert.resolveEpochProbemap,
%   did2.convert.epochMint, did2.convert.resolveClockAlignment).
%   A v1 daqsystem without its daqreader or filenavigator is quarantined (the
%   v1 template requires both too). The quoted text below keeps the 2026-08
%   names (`<- entity`, `acquisition_metadata_reader_#`) as the record.
%
%   Routed from did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%
%   STATUS: NOT VERIFIED BY EXECUTION. There is no MATLAB in the authoring
%   environment, so not one line of this file has been run.
%
%   STATUS, SECOND HALF: THE GUARD IS GONE AND THE FOLD IS LIVE (2026-08-12).
%   This block used to read "ON EVERY REAL did_v1 DOCUMENT THIS MIGRATOR IS A
%   PASSTHROUGH TODAY", because the source's one field had nowhere to land and
%   the NDI writer sets it on every document it creates. The team named a home
%   on 2026-08-12 (option A -- a second software edge, `software_id`), so the
%   fold now runs on real documents and `daqsystem` should LEAVE
%   `unconverted_by_class`. See "WHAT CHANGED" and "THE CORPUS CONSEQUENCE".
%
%   TEAM-SIGN-OFF [daq configuration]: jess@walthamdatascience.com / 2026-08-08
%   (did-schema schemas/V_eta_daq_family_decisions.md:471) --
%   "daqsystem -> `acquisition_system` <- entity, base.id AND base.name
%    preserved because the name is the join key".
%
%   The signed shape (same document, :210-214, as corrected 2026-08-08), plus
%   the 2026-08-12 addition marked below:
%
%       acquisition_system <- entity   base.id PRESERVED  base.name "intan1"
%          depends_on: software_id                   -> software   <- ADDED
%                      reader_id                     -> software
%                      epoch_file_pattern_id         -> epoch_file_pattern
%                      acquisition_metadata_reader_# -> acquisition_metadata_reader
%
%   ---------------------------------------------------------------------
%   THE SOURCE, FROM NDI origin/main -- TEMPLATE, SCHEMA AND WRITER AGREE
%   ---------------------------------------------------------------------
%   git show origin/main:src/ndi/ndi_common/database_documents/daq/daqsystem.json
%      superclasses  base
%      depends_on    filenavigator_id, daqreader_id, daqmetadatareader_id
%      daqsystem { "ndi_daqsystem_class": "" }
%
%   git show origin/main:src/ndi/ndi_common/schema_documents/daq/daqsystem_schema.json
%      filenavigator_id      "mustbenotempty": 1
%      daqreader_id          "mustbenotempty": 1
%      daqmetadatareader_id  "mustbenotempty": 0
%
%   git show origin/main:src/ndi/+ndi/+daq/system.m   (newdocument, :485-497)
%      ndi_document_obj_set{3} = ndi.document('daqsystem',...
%          'daqsystem.ndi_daqsystem_class', class(ndi_daqsystem_obj),...
%          'base.id', ndi_daqsystem_obj.id(),...
%          'base.name', ndi_daqsystem_obj.name,...
%          'base.session_id', ndi_daqsystem_obj.session.id());
%      ... set_dependency_value('filenavigator_id', ...)
%      ... set_dependency_value('daqreader_id', ...)
%      for i=1:numel(ndi_daqsystem_obj.daqmetadatareader)
%          ... add_dependency_value_n('daqmetadatareader_id', ...)
%
%   THE EDGE MAPPING (all three targets keep the SOURCE id, so every edge
%   resolves by existence -- must_refer_to_document_class is DECLARATIVE):
%
%      filenavigator_id       -> epoch_file_pattern_id
%                                (migrators_j/filenavigator.m, id preserved)
%      daqreader_id           -> reader_id
%                                (migrators_j/daqreader.m -> software, id preserved)
%      daqmetadatareader_id_# -> epoch_parameter_reader_id (one multiple edge;
%                                `acquisition_metadata_reader_#` before #88)
%                                (migrators_j/daqmetadatareader.m, id preserved)
%
%   `daqmetadatareader_id` is a NUMBERED FAMILY, not a scalar. NDI's
%   add_dependency_value_n appends entries named '<name>_<n+1>'
%   (+ndi/+document.m:119-120) while the TEMPLATE's own bare `daqmetadatareader_id`
%   entry stays behind with an empty value. So a real document carries
%   daqmetadatareader_id (empty) plus daqmetadatareader_id_1 ... _N, and the
%   family is re-indexed contiguously from 1 here. A system with no metadata
%   reader never enters the loop, which is why NDI marks it "mustbenotempty": 0
%   and V_eta gives epoch_parameter_reader_id min_count 0.
%
%   ---------------------------------------------------------------------
%   base.name IS PRESERVED, AND IT IS THE JOIN KEY -- NOT DECORATION
%   ---------------------------------------------------------------------
%   `daqsystem_id` is referenced by NOTHING as an edge, and a depends_on sweep
%   therefore says this class is unreferenced. It is not. The name is matched by
%   string at live NDI sites:
%
%      +ndi/+daq/system.m:229    strcmpi(myprobemap.devicename, obj.name)
%                                  -- getprobes(): probe -> device attribution
%      +ndi/+time/+syncrule/commonTriggersOverlappingEpochs.m
%                                  parameters.daqsystem1_name / daqsystem2_name
%      +ndi/session.m:137-174    daqsystem_load('name', ...) rewrites 'name' to
%                                  a base.name query
%
%   Dissolving the name would silently break probe -> device attribution. It is
%   carried verbatim with the rest of `base`.
%
%   ---------------------------------------------------------------------
%   THE GUARD IS GONE (2026-08-12) -- `ndi_daqsystem_class` HAS A HOME NOW
%   ---------------------------------------------------------------------
%   THIS SECTION IS KEPT RATHER THAN DELETED, because the reason the guard
%   existed is the reason the new edge is shaped the way it is. Read it as
%   history down to "WHAT CHANGED".
%
%   The signed `acquisition_system` declared THREE dependencies and NO fields
%   (schemas/V_eta/stable/acquisition_system.json: "fields": []). The source's
%   one field, `ndi_daqsystem_class` ('ndi.daq.system.mfdaq' /
%   'ndi.daq.system.image'), had nowhere to land.
%
%   A name-grep says it is written once and read nowhere:
%
%      DENOMINATOR: 1,002 .m files and 251 .json files on NDI origin/main
%      git grep -n "ndi_daqsystem_class" origin/main -- '*.m'
%         src/ndi/+ndi/+daq/system.m:486        <- the only hit, and it is a WRITE
%
%   THAT READING IS WRONG, in exactly the way this project has been wrong before
%   -- the field name is CONSTRUCTED, so no literal grep can find the reader:
%
%      +ndi/+database/+fun/ndi_document2ndi_object.m:38-42
%          obj_struct = getfield(doc.document_properties, obj_parent_string);
%          obj_string = getfield(obj_struct,['ndi_' obj_parent_string '_class']);
%          o = eval([obj_string '(ndi_session_obj, ndi_document_obj);']);
%
%      +ndi/session.m:167-169   (daqsystem_load, reached from 8+ call sites)
%          dev_doc = ndi_session_obj.database_search(q);   % isa daqsystem
%          dev{i} = ndi.database.fun.ndi_document2ndi_object(dev_doc{i}, ...);
%
%   So `ndi_daqsystem_class` is the OBJECT-RECONSTRUCTION KEY for this class, and
%   the same generic site reads `ndi_daqreader_class`, `ndi_daqmetadatareader_class`
%   and `ndi_filenavigator_class` (+ndi/+daq/system.m:57-61). The signed model
%   gives the other three a home -- each becomes a `software` entity, and the
%   sign-off says so in general terms ("The class NAMES all move to deduplicated
%   `software` entities", V_eta_daq_family_decisions.md:264-265) -- but the
%   `acquisition_system` shape it declared had only ONE software edge,
%   `reader_id`, which is spoken for by the daqreader.
%
%   ---------------------------------------------------------------------
%   WHAT CHANGED -- OPTION A, DECIDED 2026-08-12
%   ---------------------------------------------------------------------
%   jess@walthamdatascience.com decided it on 2026-08-12: OPTION A --
%   `acquisition_system` gains a SECOND software edge so `ndi_daqsystem_class`
%   has a home. (Recorded in prose; the signature for this family lives in
%   did-schema schemas/V_eta_daq_family_decisions.md, and is not written here.)
%
%   The edge is `software_id`, built in did-schema tools/build_v_eta.py (deleted 2026-10-21) beside
%   the class it belongs to, with the naming argument in full there. In short:
%   it is the SAME concept the two siblings minted from the same decision
%   already spell `software_id` (epoch_file_pattern.software_id <-
%   ndi_filenavigator_class, acquisition_metadata_reader.software_id <-
%   ndi_daqmetadatareader_class), so T11's "one canonical spelling per concept"
%   settles the name. The pair on this class reads:
%
%       software_id   the rig's OWN implementation -- what this document IS
%       reader_id     a DIFFERENT component's identity, from v1 `daqreader_id`
%                     -- what this rig acquires THROUGH
%
%   IT IS OPTIONAL (`mustBeNonEmpty: false`), and that is not timidity: #37
%   RequiredDependencies is ARMED BY DEFAULT (+did2/+schema/cache.m:967-968), so
%   a required edge this migrator cannot always populate would QUARANTINE the
%   document. It cannot always populate it -- NDI's own schema gives
%   `ndi_daqsystem_class` "default_value": "" and no "mustbenotempty", and
%   jSoftware returns [] for an empty name, so the no-software path is real.
%
%   THE ROUTING FOLLOWS THE ESTABLISHED PATTERN, not a new one: the class name
%   goes to private/jSoftware.m exactly as filenavigator.m:147 and
%   daqmetadatareader.m:128-131 send theirs, this document emits the `software`
%   body ALONGSIDE its own, and the corpus-wide merge on (session, name,
%   version) is the deferred NDI second pass
%   (ndi.migrate.internal.softwareDedup), which retargets inbound edges BY
%   TARGET ID rather than by edge name -- so a second software edge on one
%   document needs nothing added there.
%
%   base.id IS NOT PRESERVED ON THE software BODY HERE, and that is the
%   difference from daqreader.m. daqreader DISSOLVES, so its id has to move to
%   the software document or four templates' `daqreader_id` edges dangle. A
%   daqsystem does NOT dissolve: its base.id stays on the `acquisition_system`
%   document (and its base.name is the join key), so the software entity takes
%   a fresh id -- the same choice filenavigator.m and daqmetadatareader.m make.
%
%   WHAT REMAINS A PASSTHROUGH. Only a document with NOTHING to declare: no
%   class name AND no edges. That is unchanged in kind, but it is now much
%   narrower -- a real NDI-written daqsystem always carries the class name
%   (+ndi/+daq/system.m:486 writes class(obj)), so the corpus stops passing
%   through. See "THE CORPUS CONSEQUENCE" next.
%
%   ---------------------------------------------------------------------
%   THE CORPUS CONSEQUENCE -- STATED IN ADVANCE, NOT DISCOVERED LATER
%   ---------------------------------------------------------------------
%   THREE numbers move, and each is visible in a named place:
%
%     1. `unconverted_by_class.daqsystem` goes from its FULL corpus count to 0.
%        Visible in v1_to_v2/printSummary and in the corpus report the census
%        digest rolls up (tools/census_digest.py).
%     2. `acquisition_system` appears in the migrated counts for the FIRST time,
%        at that same count. Nothing has ever emitted one on real data.
%     3. THE TOTAL DOCUMENT COUNT RISES, because this is a 1 -> 2 fold on every
%        document that carries a class name (the acquisition_system plus its
%        `software` entity), exactly as filenavigator and daqmetadatareader
%        already behave. "Total-doc counts are the invariant" is a rule about
%        classes DISSOLVING; a fold that mints an entity is the other case, and
%        saying so here is cheaper than explaining a surprise later.
%
%   THE COUNT ITSELF IS QUOTED, NOT MEASURED, AND THE DIFFERENCE MATTERS.
%   No corpus report exists on the authoring container -- did-schema
%   `status_board --check` prints "census roots: 0 walked, 2 missing" -- so
%   nothing here re-derives it. The figure on record is
%   did-schema schemas/V_eta_daq_family_decisions.md:359, written for a
%   different argument (the filenavigator naming):
%
%       "178 filenavigator : 178 daqsystem across four corpora, while
%        daqreader is NOT exact -- Dab has 40 systems and 39 readers"
%
%   and V_eta_statement_referent_findings.md:17 puts 96 of those 178 in Soph.
%   SIX corpora run today, not four, so treat 178 as a LOWER BOUND on a stale
%   denominator, not as the expected number. The check on the next corpus run is
%   the SHAPE, which does not depend on the figure: `daqsystem` absent from
%   `unconverted_by_class`, `acquisition_system` present at the same count, and
%   `software` up by that count.
%
%   AND WATCH `software_id` BY NAME, not `quarantine == 0`. Every edge on
%   `acquisition_system` is OPTIONAL and +did2/+validate/references.m:90 SKIPS
%   empty edges, so a migrator that failed to populate one would emit a hollow
%   document that validates. That is condition 1 of the signed decision
%   (V_eta_daq_family_decisions.md:273, "check those edge names BY NAME in the
%   silentLoss output rather than trusting quarantine=0"), and it now covers a
%   fifth name.
%
%   ONE RECORD IS KNOWINGLY LEFT STALE, because Claude may not write to
%   did-schema `schemas/` (operating rule 1). `V_eta_migration_targets.json`'s
%   hand-authored `flags` prose for this row still says "BUILT BUT GUARDED, AND
%   ON EVERY REAL did_v1 DOCUMENT IT IS A PASSTHROUGH TODAY", and
%   `V_eta_coverage_ledger.md` renders it verbatim.
%   `refresh_migration_targets.py` derives `targets` only and says so in its own
%   words -- "their `how`/`flags` prose ... is NOT touched by this tool: rewrite
%   it by hand". It needs a hand edit by someone who may make one. The stale
%   direction is the safe one (it claims LESS progress than exists), but it is
%   recorded here rather than left to be found.
%
%   READS RAW v1 (did2.convert.rawV1Classes, 2026-10-27; Decided by Jess Haley,
%   2026-10-26 [migrators read raw v1], did-schema
%   V_eta_go_forward_class_audit.md): v1_to_v2 hands this migrator the document
%   exactly as v1 wrote it (NDI daqsystem.json + base.json at the locked
%   NDI-matlab `main`, 3cb19a8, as +ndi/+daq/system.m newdocument writes it).
%   Every v1 field and where it goes; did2.convert.roundtrip.daqsystem rebuilds
%   the v1 document and testRawV1RoundTripDaq compares the two:
%
%     base.id, session_id, datestamp -> the acquisition_system's
%     base.name                      -> acquisition_system.name (the join key)
%     daqsystem.ndi_daqsystem_class  -> the software entity's name (software_id)
%     depends_on filenavigator_id    -> epoch_file_pattern_id
%     depends_on daqreader_id        -> reader_id
%     depends_on daqmetadatareader_id, _1.._N
%                                    -> epoch_parameter_reader_id, in order (the
%                                       template's bare entry is empty on every
%                                       writer document)
%
%   Edges are read with either key (`value`, as v1 writes them, or `id` /
%   `document_id`). What the renamed path would have discarded (a depends_on
%   `version`, a second id, an `ndi_document` beside `base`) is carried,
%   carry-100, [rename clashes are malformed]; a field or edge no part of this migrator reads, which
%   the renamed path dropped without a word, now carries the document whole as
%   v1 (private/jRawAccount, jRawCarry; carry-100, [fields outside the template
%   are malformed]).

arguments
    preBody (1,1) struct
end

% THE RAW READ (see READS RAW v1 above): what the migrator does not read
% carries the untouched v1 document; a legacy identity block is read as base.
src = preBody;
[preBody, collision, unplaced] = jRawAccount(src, ...
    struct('daqsystem', {{'ndi_daqsystem_class'}}), ...
    {'^filenavigator_id$', '^daqreader_id$', '^daqmetadatareader_id(_\d+)?$'});
if jRawCarry('daqsystem', src, collision, unplaced, 'carry-100')
    bodies = {src};
    return;
end

% A RIG WITH NO NAME. Decided by Jess Haley, 2026-11-26 [unnamed rig is
% malformed] (did-schema docs/plans/did_v2_standing_wiring_plan.md): "a v1 rig
% with no name is malformed source data: its documents are carried unchanged
% as v1 and the migration report names it as malformed [...]; no device is
% minted with a made-up name." `acquisition_configuration.device_id` is
% required (did-schema #376) and the rig's device is named by the v1 rig name
% only ([migration mints the device by name]), so a daqsystem whose base.name
% is absent or empty has no device to point at. NDI's writer always writes
% one (+ndi/+daq/system.m newdocument, 'base.name', ndi_daqsystem_obj.name).
% The document is carried whole as v1 before anything is minted; a document
% whose edge names it is carried too, by did2.convert.v1_to_v2's
% carryDependents (carry-064). The note names the rig (its id) and the
% reason, so the run's migration report lists it under `carried_as_v1`, and
% v1_to_v2 counts it in `summary.unnamed_rigs`, whose denominator is every
% daqsystem routed to this migrator.
srcName = '';
if isfield(preBody, 'base') && isstruct(preBody.base) && isscalar(preBody.base)
    srcName = jGetChar(preBody.base, 'name');
end
if isempty(srcName)
    % [malformed cases cite carry-120] (Jess Haley, 2026-11-26, did-schema
    % did_v2_go_forward_class_audit.md): the note cites carry-120 [values no
    % writer produces are malformed]
    % carry-register: carry-120
    did2.convert.reportNote('carried_as_v1', 'daqsystem', jCarryId(src), ...
        sprintf(['[carry-120] malformed: rig %s has no name (base.name is absent or empty), ' ...
        'so no device is minted for it and no acquisition_configuration can ' ...
        'name one ([unnamed rig is malformed], Jess Haley, 2026-11-26)'], ...
        jCarryId(src)));
    bodies = {src};
    return;
end

if did2.convert.rigsAreStated()
    bodies = statedRig(preBody, src, srcName);
    return;
end

blk = struct();
if isfield(preBody, 'daqsystem') && isstruct(preBody.daqsystem) ...
        && isscalar(preBody.daqsystem)
    blk = preBody.daqsystem;
end

implClass = jGetChar(blk, 'ndi_daqsystem_class');

navId    = jSyncDependency(preBody, 'filenavigator_id');
readerId = jSyncDependency(preBody, 'daqreader_id');
mdIds    = dependencyFamily(preBody, 'daqmetadatareader_id');

if isempty(implClass) && isempty(navId) && isempty(readerId) && isempty(mdIds)
    % Nothing to declare. An acquisition_system with no edges and no fields is a
    % hollow document.
    %
    % THE NEXT CLAUSE USED TO READ "the source at least still carries its base
    % identity", AND THAT IS FALSE. Measured on this branch's first execution of
    % it (CI, 2026-08-12): the body passed through here QUARANTINES. The
    % `daqsystem` tombstone requires `filenavigator_id` and `daqreader_id`
    % non-empty and the `ndi_daqsystem_class` FIELD non-empty -- the same three
    % facts whose absence is the condition for arriving here. So the only body
    % that reaches this branch is the only body the tombstone rejects, and with
    % #37 RequiredDependencies and #38 NonVacuousFields armed it is dropped, not
    % preserved. The passthrough rescues nothing.
    %
    % IT IS LEFT AS IT IS, DELIBERATELY, and pinned by
    % testTheResidualPassthroughIsAQuarantinePathByConstruction (since 2026-10-29
    % testTheResidualDaqsystemIsCarriedWholeAsV1). NDI sets
    % `ndi_daqsystem_class` on every document it writes and gives every real rig
    % a filenavigator and a daqreader, so this branch is unreachable for real
    % data; relaxing the tombstone to admit a hollow document would trade a live
    % guard for a case that cannot occur. Whether the branch should be deleted or
    % made to refuse LOUDLY is a team call, recorded rather than taken here.
    %
    % `implClass` JOINED THIS TEST WHEN THE GUARD WAS DELETED. Before 2026-08-12
    % a class name meant "pass through" (it had no home); now it is the one fact
    % that can carry a document on its own, via the software_id edge, so it has
    % to be counted as something-to-declare or a class-name-only daqsystem would
    % fall into a passthrough that is no longer warranted.
    %
    % CARRIED, NOT PASSED THROUGH, since 2026-10-29: the quarantine described
    % above came from validating the passthrough against the `daqsystem`
    % tombstone; a carried document is v1 and is not read against v2.
    % [one folder, final classes only] (Jess Haley, 2026-10-29, did-schema
    % V_eta_go_forward_class_audit.md): a retire class's v2 file is deleted once no
    % v1 document passes through under it, so this document, left as v1 on purpose,
    % is carried whole as v1 with a note ([passthrough stays v1], Jess Haley,
    % 2026-10-24) instead of passing through silently. Register row carry-131 covers it.
    % carry-register: carry-131
    did2.convert.reportNote('carried_as_v1', 'daqsystem', jCarryId(src), ...
        '[carry-131] malformed: no daqsystem class, navigator, reader or metadata reader, so nothing to declare ([passthrough stays v1])');
    bodies = {src};
    return;
end

sessionId = jSid(preBody);
datestamp = jStamp(preBody);
software = {};
swId     = '';
if ~isempty(implClass)
    [software, swId] = jSoftware(implClass, '', '', sessionId, datestamp);
end

% did-schema #88: `acquisition_system` is configuration off `base` (sec. 8),
% with a required `name` -- the v1 daqsystem's base.name, the string NDI's
% getprobes matches devices by -- and edges to its reader, its file pattern
% and its epoch parameter readers (the v1 daqmetadatareaders, renamed
% `epoch_parameter_reader` on #88; one multiple edge, not a numbered family).
edges = struct();
if ~isempty(swId);     edges.software_id = swId;              end
if ~isempty(readerId); edges.reader_id = readerId;            end
if ~isempty(navId);    edges.epoch_file_pattern_id = navId;   end
if ~isempty(mdIds);    edges.epoch_parameter_reader_id = mdIds; end
f = struct();
f.name = srcName;   % never empty here: a rig with no name was carried above
% THE RIG'S DEVICE. Decided by Jess Haley, 2026-11-19, did-schema
% docs/plans/did_v2_standing_wiring_plan.md: [acquisition system is a device
% entity] (the digitizer is an `entity` of type device; this document is the
% configuration that points at it by `device_id`), [migration mints the
% device by name] (named by the v1 rig name, `daqsystem` base.name, only)
% and [one device per session] (one device per rig per session: a rig of one
% name in two sessions is two devices, T18). One v1 daqsystem document is one
% rig of one session, so it mints one device. The `device` entity type
% requires `name`, not `local_identifier` ([local identifier required only
% where looked up], Jess Haley, 2026-11-19, did-schema
% docs/plans/did_v2_go_forward_class_audit.md: "a rig's device, minted once
% per session, writes `name` only"), so the device writes the v1 rig name
% in `name` and leaves `local_identifier` empty. The rig name is the only
% identifier v1 records for the rig, and what NDI joins a rig by
% (+ndi/+daq/system.m getprobes, `strcmpi(devicename, obj.name)`); NDI-matlab's
% V2 readers reach the device by id through the acquisition_system's
% `device_id` (ndi.vintage.rigSystems) and read the system's name, not the
% device's local_identifier. Two sessions that each have a rig of one name
% hold two devices of one name, as two sessions' probes of one name do. Its
% id is derived from this v1
% daqsystem (did2.convert.mintId role 'rig device', [migration reliability
% practices] (b)). A rig with no name never reaches here: it is malformed and
% was carried as v1 above ([unnamed rig is malformed], Jess Haley,
% 2026-11-26), so every configuration this migrator writes has its
% `device_id`.
device = {jEntity(preBody, 'device', ...
    struct('name', srcName), ...
    'Id', did2.convert.mintId('rig device'))};
edges.device_id = did2.document.idOf(device{1});
o = jOpts(preBody, 'Edges', edges, 'Id', char(did2.document.idOf(preBody)));
% THE CLASS. Decided by Jess Haley, 2026-11-19 [acquisition configuration
% renamed] (did-schema docs/plans/did_v2_standing_wiring_plan.md):
% `acquisition_system` is renamed `acquisition_configuration`, how a device's
% recordings are read. Written as the class the loaded schema holds
% (did2.convert.acquisitionConfigurationClass), so it is the new name once
% did-schema renames the class and the old one until then.
if strcmp(did2.convert.acquisitionConfigurationClass(), 'acquisition_configuration')
    out = did2.build.document('acquisition_configuration', f, o{:});
else
    out = did2.build.document('acquisition_system', f, o{:});
end
% [every rig states its session] (Decided by Jess Haley, 2026-12-11,
% did-schema docs/plans/did_v2_go_forward_class_audit.md): where membership
% is stated, the rig's device "participates in" (RO:0000056) the session this
% v1 daqsystem's base.session_id names (private/jParticipatesIn); nothing on
% a schema that stores the session.
rels = jParticipatesIn(preBody, edges.device_id, 'daqsystem');
formats = rigFileFormatAssertions(preBody, edges.device_id, navId, readerId);
bodies = [{out}, software, device, rels, formats];
end

function bodies = statedRig(preBody, src, srcName)
%STATEDRIG The rig as its device entity and the facts stated about it.
%
%   On a schema that retires the configuration classes
%   (did2.convert.rigsAreStated), did-schema did_v2_go_forward_class_audit.md:
%   [DAQ setup is statements about the rig] (Jess Haley, 2026-12-10): "a rig's
%   acquisition setup is stated as facts about the rig's `device` entity ...
%   The four configuration classes and the class-string software entities
%   retire"; [rig v1 ids go to their assertions] (2026-12-11): "the
%   `daqsystem` id goes to the rig `device` entity". So the v1 daqsystem
%   becomes:
%     - the rig's device entity, keeping the daqsystem's id and named by its
%       base.name ([migration mints the device by name]);
%     - its "participates in" relation to its session ([every rig states its
%       session]);
%     - one "epoch file format" assertion per kind of epoch file whose v1 id
%       did2.convert.rigPlan gives to no other v1 document (each kind that
%       takes the navigator's, reader's or a metadata reader's id is written
%       by that document's migrator, so that each v1 document's successor is
%       its own output);
%     - the stimulus marker assertion of a Rayo lab stimulus rig.
%   No `acquisition_configuration` and no software entity naming a class is
%   written (T22). A daqsystem whose navigator is not in the batch is carried
%   whole as v1: its file kinds cannot be stated.
P = did2.convert.rigPlan(char(did2.document.idOf(preBody)));
if ~P.found
    % carry-register: carry-213
    did2.convert.reportNote('carried_as_v1', 'daqsystem', jCarryId(src), ...
        sprintf(['[carry-213] malformed: rig %s: its filenavigator is not in the batch, so its epoch file ' ...
        'formats cannot be stated ([DAQ setup is statements about the rig])'], srcName));
    bodies = {src};
    return;
end
deviceId = P.device_id;
device = {jEntity(preBody, 'device', struct('name', srcName), 'Id', deviceId)};
rels = jParticipatesIn(preBody, deviceId, 'daqsystem');
formats = {};
for k = 1:numel(P.kinds)
    if ~P.kinds(k).stated
        did2.convert.reportNote('rig_file_kind_not_stated', 'daqsystem', deviceId, ...
            sprintf('%s: %s', P.kinds(k).v1_pattern, P.kinds(k).why));
        continue;
    end
    if ~isempty(P.kinds(k).id)
        continue;   % written by the migrator of the v1 document whose id it keeps
    end
    formats{end+1} = jRigFormatAssertion(preBody, deviceId, P.kinds(k), ''); %#ok<AGROW>
end
for k = 1:numel(P.unplaced)
    did2.convert.reportNote('rig_v1_id_not_placed', 'daqsystem', deviceId, ...
        sprintf('the %s %s: %s', P.unplaced(k).role, P.unplaced(k).id, P.unplaced(k).why));
end
K = did2.convert.rigFileKinds('get', {P.navigator_id, P.reader_id});
bodies = [device, rels, formats, stimulusMarkerAssertion(preBody, deviceId, K)];
end

function docs = rigFileFormatAssertions(preBody, deviceId, navId, readerId)
%RIGFILEFORMATASSERTIONS The rig device's epoch file format assertions.
%
%   One assertion per kind of file the rig's epochs hold (one per v1
%   navigator pattern), about the rig's device: `variable` "epoch file
%   format" (EMPTY:0000548), `term` the files' format
%   (did2.convert.rigFileFormat), and one condition, variable "Regular
%   expression" (EDAM:data_1352), holding the v1 pattern translated to a rig
%   file pattern (did2.convert.rigfiles.translate).
%   did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-11: [rig output file format assertions] ("one assertion per kind
%   of file it writes ... `term` the file's format, and one `conditions`
%   entry holding the file name pattern"), [epoch file format variable],
%   [terms owed by today's decisions] (1), [file patterns are I-Regexp],
%   [epochs are equal stems].
%
%   The assertions take new ids, and the v1 configuration documents are
%   still written beside them: where the `filenavigator`, `daqreader` and
%   `daqmetadatareader` ids go ([rig v1 ids go to their assertions]) waits on
%   the team's answer to the id collision of the navigator and reader ids
%   (did-schema #414), and the configuration classes retire with it.
%   A kind with no translation or no decided format term is not stated; the
%   run reports it (`rig_file_kind_not_stated`), and the rig's other kinds
%   are still stated.
docs = {};
K = did2.convert.rigFileKinds('get', {navId, readerId});
if isempty(K)
    return;
end
variable = did2.convert.registeredTerm('EMPTY:0000548', 'epoch file format');
regex = did2.convert.registeredTerm('EDAM:data_1352', 'Regular expression');
for k = 1:numel(K.patterns)
    [pattern, ok, why] = did2.convert.rigfiles.translate(K.patterns{k}, K.navigator_class);
    [format, found] = did2.convert.rigFileFormat(K.patterns{k}, K.ndr_reader);
    if ~ok || ~found
        if ok
            why = 'no decided format term';
        end
        did2.convert.reportNote('rig_file_kind_not_stated', 'daqsystem', ...
            char(did2.document.idOf(preBody)), sprintf('%s: %s', K.patterns{k}, why));
        continue;
    end
    o = jOpts(preBody, 'ValueKind', 'term', ...
        'Conditions', did2.build.condition(regex, 'Text', pattern), ...
        'Id', did2.convert.mintId('rig file format'));
    docs{end+1} = did2.build.statement('assertion', deviceId, variable, ...
        did2.convert.registeredTerm(format.node, format.name), o{:}); %#ok<AGROW>
end
docs = [docs, stimulusMarkerAssertion(preBody, deviceId, K)];
end

function docs = stimulusMarkerAssertion(preBody, deviceId, K)
%STIMULUSMARKERASSERTION The stimulus marker wiring of a rig read as Rayo lab stimuli.
%
%   v1 reads PRED's stimulus rig with
%   ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries, whose help says
%   "Digital input 1 idles high (logical 1) and pulses low (logical 0) during
%   a stimulus presentation". did-schema did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-11 [stimulus marker signal terms] ([PRED
%   rigs settled] (3)): the rig states one assertion, variable "stimulus
%   marker signal" (EMPTY:0000586), value "active-low pulse" (EMPTY:0000587),
%   and one condition, variable digital input channel (EMPTY:0000372), count
%   1. NDI chooses the reader from this assertion and the rig's Intan RHD
%   format. The assertion takes a new id: the v1 reader's id is the recorded
%   data's format assertion's ([rig v1 ids by own file; syncgraph rebuilt]).
docs = {};
if ~strcmp(K.reader_class, 'ndi.setup.daq.reader.mfdaq.stimulus.rayolab_intanseries')
    return;
end
o = jOpts(preBody, 'ValueKind', 'term', ...
    'Conditions', did2.build.condition( ...
        did2.convert.registeredTerm('EMPTY:0000372', 'digital input channel'), 'Count', 1), ...
    'Id', did2.convert.mintId('rig stimulus marker'));
docs = {did2.build.statement('assertion', deviceId, ...
    did2.convert.registeredTerm('EMPTY:0000586', 'stimulus marker signal'), ...
    did2.convert.registeredTerm('EMPTY:0000587', 'active-low pulse'), o{:})};
end

function ids = dependencyFamily(bodyStruct, baseName)
%DEPENDENCYFAMILY The populated members of a NUMBERED depends_on family, in order.
%   Reads '<baseName>' and '<baseName>_<n>' and returns their non-empty target
%   ids as a 1xN cellstr ordered by n (the bare, unsuffixed entry first).
%
%   The bare entry is included because NDI's TEMPLATE ships it -- with an empty
%   value -- and add_dependency_value_n appends '_1', '_2', ... beside it
%   (+ndi/+document.m:119-120) rather than filling it. So on a real document the
%   bare entry contributes nothing and the suffixed ones carry the family; a
%   document written by another route could populate the bare one, and dropping
%   it on that assumption is the kind of shape-guess that produced the ~2,078
%   distance_metadata quarantines.
ids = {};
if ~isfield(bodyStruct, 'depends_on') || isempty(bodyStruct.depends_on) ...
        || ~isstruct(bodyStruct.depends_on)
    return;
end
deps = bodyStruct.depends_on;
order  = [];
values = {};
for k = 1:numel(deps)
    d = deps(k);
    if ~isfield(d, 'name')
        continue;
    end
    nm = char(d.name);
    if strcmp(nm, baseName)
        idx = 0;
    else
        prefix = [baseName '_'];
        if numel(nm) <= numel(prefix) || ~strncmp(nm, prefix, numel(prefix))
            continue;
        end
        suffix = nm(numel(prefix)+1:end);
        if any(~ismember(suffix, '0123456789'))
            continue;   % '<baseName>_something_else' is a different edge
        end
        idx = str2double(suffix);
    end
    v = '';
    for key = {'document_id', 'value', 'id'}
        f = key{1};
        if isfield(d, f) && ~isempty(d.(f))
            v = char(d.(f));
            break;
        end
    end
    if isempty(v)
        continue;
    end
    order(end+1)  = idx; %#ok<AGROW>
    values{end+1} = v;   %#ok<AGROW>
end
if isempty(order)
    return;
end
[~, sortIdx] = sort(order);
ids = values(sortIdx);
end
