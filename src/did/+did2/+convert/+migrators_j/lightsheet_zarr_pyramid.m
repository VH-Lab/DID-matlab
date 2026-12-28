function bodies = lightsheet_zarr_pyramid(preBody)
%LIGHTSHEET_ZARR_PYRAMID Brainstorm-J migrator: did_v1 lightsheetZarrPyramid ->
%   an `observation` of intensity (the lightsheet volume) of its subject, id
%   PRESERVED, plus the `software` entity that built it (and its version); it carries the
%   `source_file_id` join a batch pass follows to make the source's
%   fileReference (OME-Zarr store or TIFF folder) the observation's unheld body.
%
%   Routed from did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%
%   THE DESIGN IS NOT SIGNED. It is the #73 lightsheet walkthrough L1-L4
%   (DID-schema review/73/OPEN_ITEMS.md, section "Lightsheet OME-Zarr", walked
%   2026-09-25, agreed by jess, NO `TEAM-SIGN-OFF` line), recorded as this
%   class's `decided_targets` in DID-schema schemas/V_eta_migration_targets.json
%   (b005527). Nothing here is a team decision; it is the most literal reading
%   of that record, and the points where the record is silent are listed under
%   OPEN POINTS below rather than resolved.
%
%   ---------------------------------------------------------------------
%   WHAT THE WRITER PUTS ON THE DOCUMENT (the writer wins over the docs)
%   ---------------------------------------------------------------------
%   NDI origin/main src/ndi/+ndi/+fun/+doc/+lightsheet/makePyramid.m, the ONE
%   construction site (`session.newdocument('lightsheetZarrPyramid', ...)`):
%     label, pyramid_name, pyramid_type   from the first multiscales entry
%     axes_order    the axis names joined ('tczyx'; 'czyx' when the store has
%                   no t -- whatever ndr.format.omezarr.listPyramids reports)
%     axes_units    the per-axis NGFF units joined with ','  (fromSPIM writes
%                   ',,micrometer,micrometer,micrometer': t and c unitless)
%     channel_names, n_channels, shape_level0, voxel_size_level0 (NGFF
%                   `scale`), translation_level0, dtype, pipeline_version
%     voxel_size_units  'micrometer', hard-coded; byte_order 'little',
%                   hard-coded
%     depends_on    subject_id (always), element_id and source_file_id (only
%                   when given)
%   `dtype` is an NGFF typestring ('<u2') on the OME-Zarr path (fromOMEZarr ->
%   listPyramids reads `.zarray`) and a MATLAB class name ('uint16') on the
%   SmartSPIM path (fromSPIM.m `dtype = char(spim.dtype)`). jDatumType reads
%   both.
%
%   ---------------------------------------------------------------------
%   WHAT IT BECOMES
%   ---------------------------------------------------------------------
%   1. THE OBSERVATION (id = the pyramid's base.id, so every level's
%      `lightsheetZarrPyramid_id` edge names it and the levels' sampled_bodies
%      hang off it through `owner_id`). Built with did2.build.statement as
%      an `observation` with 'ValueKind' 'intensity' (did-schema #88: the
%      direction class listing the `intensity` mixin).
%        entity_id      <- subject_id
%        instrument_id  <- element_id (the microscope, promoted to an entity
%                          with its id preserved), when present
%        software_id    <- the software entity below (always)
%        method         <- FBbi:00000369 'selective plane illumination
%                          fluorescence microscopy' (light-sheet microscopy),
%                          for EVERY pyramid, OME-Zarr and SmartSPIM alike
%                          (Jess 2026-10-15; DECIDED below)
%        name           <- label, the pyramid's display name, typed by
%                          whoever built it ([statements have a display
%                          name], Jess Haley, 2026-12-16; it was the
%                          observation's notes from 2026-10-15). Empty
%                          label: no name.
%        data_type      <- dtype (jDatumType), source_data_type its spelling
%        data_body      true: the values are in bodies, never inline
%      The dimensions are NOT on the observation. did-schema `data.dimensions`:
%      "with `data_body` true, each body carries the dimensions of its own
%      array" (`keys` until data_body AMENDMENT 6). They go on the store body
%      here and on each level's sampled_body.
%   2. THE SOFTWARE ENTITY, `entity` with type `software`, named for the
%      program that writes every v1 pyramid (point 5), always; plus a
%      text-valued `assertion` 'version' about it carrying pipeline_version when that
%      is non-empty.
%   3. NO STORE BODY, when the pyramid names a source file (a pyramid with
%      none gets a FILE-LESS store body from this migrator; see
%      sourcelessStoreBody). The OME-Zarr store's body is the v1 `fileReference` the
%      pyramid's `source_file_id` names, folded by a BATCH PASS
%      (did2.convert.foldGenericFiles, its store-record half) into an UNHELD
%      `opaque_body` owned by this observation, with the fileReference's id
%      KEPT and the store recorded BY LOCATION, not ingested (#73 item 25;
%      Jess 2026-10-14, lightsheet point 3). A single-document migrator
%      cannot read the fileReference, so it CARRIES what the pass needs on
%      the observation, all three of them TRANSIENT -- the pass removes them
%      from every observation it finds them on, whether it folds or not:
%        depends_on `source_file_id`  the v1 edge, VERBATIM. No V_eta class
%                       declares it on an observation; the validator lists
%                       depends_on wholesale, so it validates, and it is the
%                       join (the resolveResponseParameters pattern: the
%                       migrator re-homes the v1 edge, the pass follows it
%                       and removes it).
%        data.dimensions + data.covariates  the full-resolution array's
%                       axes and their positions (axes / shape /
%                       voxel size / translation / units / channel names
%                       from this document), which only this document has.
%                       Carried for EVERY pyramid (point 8, Jess 2026-10-14):
%                       the pass copies the `t` unit and the channel names
%                       onto each level's sampled_body covariates, and checks
%                       the z/y/x units. They become the store body's only
%                       for an OME-Zarr source.
%      The edge is written whenever the pyramid names a source.
%   THE NGFF MULTISCALES NAME AND TYPE, with or without a source, are CARRIED
%      FIELDS of the observation in the run's migration report
%      (`pyramid_name`, carry-208; `pyramid_type`, carry-209; each only when
%      non-empty), and only there: they are copies of the store's own `.zattrs`
%      multiscales[0].name / .type, which the store body points at by location
%      ([notes are not storage covers every notes field], Decided by Jess
%      Haley, 2026-12-15). They rode after the label in the observation's
%      notes until [notes are not storage] (Jess Haley, 2026-12-11), and in
%      the store body's notes until 2026-12-15. The label is the
%      observation's `name` ([statements have a display name]); the
%      observation has no notes.
%      The dimensions reach the STORE BODY only when its dtype is an NGFF typestring -- the
%      writer-grounded sign that the source IS an OME-Zarr store. A SmartSPIM
%      pyramid's source is a folder of raw TIFF slices; point 4 (Jess
%      2026-10-14) makes it an unheld opaque_body of the observation too, in
%      the same fold, with format TIFF (EDAM:format_3591), no dimensions and
%      `redundant` false. The pass tells the two apart by the same NGFF rule,
%      read off the observation's value.source_data_type.
%      WITHOUT THE PASS (a bare v1_to_v2 call) the three stay on the
%      observation: the source_file_id edge and the dimensions and covariates;
%      the report keeps the NGFF name and type as carried fields, as it does
%      with the pass.
%      Every DID-side harness and ndi.migrate.local run the pass.
%
%   Returns {observation, storeBody?, software, versionAssertion?}; the store
%   body only for a pyramid with no source file (see sourcelessStoreBody).
%
%   ---------------------------------------------------------------------
%   OPEN POINTS -- RECORDED, NOT RESOLVED (the design does not say)
%   ---------------------------------------------------------------------
%   * TIME REFERENCE -- DECIDED (Jess 2026-10-14, lightsheet point 1, option
%     A). The pyramid carries no time, and the referent a "during the
%     session" relation needs is the session DOCUMENT's id, which a
%     single-document migrator cannot know. The observation is built without
%     one (did2.build insists on time_reference_id's min_count, so a stand-in
%     id satisfies the builder and is removed straight after) and carries the
%     transient marker did2.convert.mintSessionDuring('marker');
%     did2.convert.foldGenericFiles hands it to mintSessionDuring, which mints
%     a relative_time_reference 'intervalDuring' the session document and
%     points the observation's time_reference_id at it. No session document in
%     the batch: no reference, counted (observations_without_session).
%   * SOFTWARE -- DECIDED (Jess 2026-10-14, lightsheet point 5): one
%     `software` entity named 'NDI lightsheet pyramid builder
%     (ndi.fun.doc.lightsheet.makePyramid)', always emitted, always the
%     observation's software_id; pipeline_version (the writer's tag for the
%     pyramid, makePyramid.m:28) is an `assertion` (value kind `text`) 'version' about it when
%     non-empty.
%   * `label`, `pyramid_name`, `pyramid_type` -- DECIDED (Jess 2026-10-15):
%     `label` is the observation's `notes`, permanently, with or without a
%     source and with or without the pass. SUPERSEDED for the label:
%     [statements have a display name] (Jess Haley, 2026-12-16,
%     did-schema#597) makes it the observation's `name`, a display name
%     NDI's LightsheetManager shows, sorts and groups by ([field meanings
%     batch 5] forbids code reading data from notes). On a did-schema from
%     before that decision (no statement `name` declared) did2.build.statement
%     writes it as notes, as before. `pyramid_name` (the NGFF
%     multiscales name) was the store body's description; `pyramid_type` was
%     DROPPED: it repeats the levels' summary statistic, and the v1 docs say
%     not to trust it (an earlier writer labelled mean pyramids `gaussian`).
%     SUPERSEDED: [pyramid type kept as text] (2026-10-25) kept the type, and
%     [notes are not storage covers every notes field] (2026-12-15) keeps
%     both in the migration report's carried fields only (header, item 3). `byte_order` (always 'little', and repeated on
%     every level) is carried by the levels' sampled_bodies, not here.
%   * METHOD -- DECIDED (Jess 2026-10-15): every migrated pyramid's
%     observation carries `method` FBbi:00000369 'selective plane
%     illumination fluorescence microscopy' (checked on OLS), OME-Zarr and
%     SmartSPIM alike: every v1 pyramid is a light-sheet volume. NDI
%     (ndi.vintage.lightsheetPyramidDocs) finds migrated pyramids by this
%     node, no longer by the software entity's name; the entity stays, as the
%     record of what built the pyramid.
%   * TERMS -- DECIDED (Jess 2026-10-14, lightsheet point 10, option C;
%     nodes checked on OLS): the observation's `variable` is NCIT:C184706
%     'Fluorescence Intensity' (it was the bare name 'fluorescence'); the
%     keys' canonical units are OM terms (second om:second-Time, metre
%     om:metre; Jess 2026-10-21, replacing the UO nodes); an unrecognised
%     unit carries the pyramid whole as v1 (carry-155, [canonical absent
%     only as needs info]; it stayed name-only until #653); the levels'
%     `summary statistic` values carry nodes (Arithmetic Mean NCIT:C53319;
%     maximum observed value STATO:0000151 and minimum observed value
%     STATO:0000150 since [one term for maximum], Jess Haley, 2026-12-27,
%     Maximum NCIT:C25564 before). The axis names (time, channel, z, y, x)
%     and the variable 'summary statistic' stay names with no node (term
%     worksheet).
%
%   ---------------------------------------------------------------------
%   READS RAW v1 (did2.convert.rawV1Classes, 2026-10-27; Decided by Jess
%   Haley, 2026-10-26 [migrators read raw v1], did-schema
%   V_eta_go_forward_class_audit.md)
%   ---------------------------------------------------------------------
%   v1_to_v2 hands this migrator the document exactly as v1 wrote it
%   (`lightsheetZarrPyramid`, data/lightsheetZarrPyramid.json at the locked
%   NDI-matlab `main` 3cb19a8, as makePyramid.m writes it). The block is read
%   in either spelling (`lightsheetZarrPyramid`, else the renamed
%   `lightsheet_zarr_pyramid`); its fields are snake_case in both, so the
%   conversion is unchanged. Every v1 field and where it goes
%   (did2.convert.roundtrip.lightsheetZarrPyramid rebuilds the v1 document;
%   testRawV1RoundTripLightsheet compares the two):
%     base.id, session_id, datestamp   the observation's id and stamps
%     depends_on subject_id            entity_id
%     depends_on element_id            instrument_id
%     depends_on source_file_id        the transient join (above)
%     label                            name (notes on a schema before
%                                      [statements have a display name])
%     pyramid_name, pyramid_type       carried fields in the migration report
%                                      (carry-208, carry-209), with or
%                                      without the batch pass
%     axes_order, shape_level0,        the full-resolution dimensions and
%     voxel_size_level0, translation_  covariates (jLightsheetAxes)
%     level0, axes_units,
%     voxel_size_units, channel_names
%     n_channels                       restated by the `c` dimension's size
%     dtype                            value.data_type / source_data_type
%     pipeline_version                 the version assertion
%     byte_order                       not on the pyramid's documents: the
%                                      levels' sampled_bodies carry it
%   What the renamed path would have discarded is carried, carry-100; a field,
%   block or edge outside the template carries the document whole as v1
%   (private/jRawAccount, jRawCarry; [fields outside the template are
%   malformed], carry-100). Every carry returns the untouched v1 source.
%
%   STATUS: NEVER RUN LOCALLY. There is no MATLAB in the authoring container;
%   tests/+did2/+unittest/testMigratorsJLightsheet.m is the evidence, in CI.

arguments
    preBody (1,1) struct
end

% THE RAW READ (see READS RAW v1 above). SRC is the untouched source: every
% carry returns it.
src = preBody;
[preBody, collision, unplaced] = jRawAccount(src, struct( ...
    'lightsheetZarrPyramid', {{'label', 'pyramid_name', 'pyramid_type', ...
        'axes_order', 'axes_units', 'channel_names', 'n_channels', ...
        'shape_level0', 'voxel_size_level0', 'voxel_size_units', ...
        'translation_level0', 'dtype', 'pipeline_version', 'byte_order'}}), ...
    {'^subject_id$', '^element_id$', '^source_file_id$'});
if jRawCarry('lightsheet_zarr_pyramid', src, collision, unplaced, 'carry-100')
    bodies = {src};
    return;
end

blk = block(preBody, 'lightsheetZarrPyramid');
if isempty(fieldnames(blk))
    blk = block(preBody, 'lightsheet_zarr_pyramid');   % the renamed spelling
end
[obsId, sessionId, created] = baseOf(preBody);

subjectId = depValue(preBody, 'subject_id');
elementId = depValue(preBody, 'element_id');
sourceId  = depValue(preBody, 'source_file_id');

% `pyramid_name` and `pyramid_type` are the source store's own NGFF
% multiscales name and type, kept VERBATIM as text ([pyramid type kept as
% text], Jess Haley, 2026-10-25, "4d"; replaces the 2026-10-15 drop of
% pyramid_type) in the run's migration report's carried fields ([notes are
% not storage covers every notes field], Jess Haley, 2026-12-15). The type is descriptive only:
% NDI's lightsheetZarrPyramid.md says an earlier writer labelled mean pyramids
% `gaussian`; the level documents' reduction_function is the reduction code
% branches on. A pyramid with NO source file still gets its store body, one
% with no file ([no-source pyramid gets a file-less store body], Jess Haley,
% 2026-10-25, replacing [no-source pyramid carried as v1]): this migrator mints
% it, since there is no fileReference for the batch pass to fold. Its format
% comes from the dtype by the pass's own rule (an NGFF typestring is OME-Zarr,
% else TIFF); with NO dtype the format is unknown, so the pyramid is carried
% whole as v1 rather than guessing one ([no invented values]).
pyramidName = strtrim(char(field(blk, 'pyramid_name', '')));
pyramidType = strtrim(char(string(field(blk, 'pyramid_type', ''))));
rawDtype = strtrim(char(string(field(blk, 'dtype', ''))));
if isempty(sourceId) && isempty(rawDtype)
    % carry-register: carry-019
    did2.convert.reportNote('carried_as_v1', 'lightsheet_zarr_pyramid', obsId, ...
        '[carry-019] unplaced: lightsheet_zarr_pyramid (no source file and no dtype, so the store body''s format is unknown)');
    bodies = {src};   % the untouched source
    return;
end
% [canonical absent only as needs info] (Decided by Jess Haley, 2026-10-30):
% "A unit spelling the migrator does not recognise is carried for mapping,
% not written without a canonical". An axis unit the lightsheet unit table
% does not read (e.g. 'furlong') carries the pyramid whole as v1 under
% carry-155; it was written name-only until VH-Lab/DID-matlab#653 (point 10,
% 2026-10-14), which the armed term check refused, quarantining the pyramid.
unitAxes = char(field(blk, 'axes_order', ''));
unread = jLightsheetUnreadUnits(unitAxes, field(blk, 'voxel_size_level0', []), ...
    defaultSpaceUnits(splitList(field(blk, 'axes_units', ''), numel(unitAxes)), ...
    unitAxes, char(field(blk, 'voxel_size_units', ''))));
if ~isempty(unread)
    % carry-register: carry-155
    did2.convert.reportNote('carried_as_v1', 'lightsheet_zarr_pyramid', obsId, ...
        ['[carry-155] needs_mapping: lightsheet_zarr_pyramid.axes_units (' unread ...
         ' is not a unit the lightsheet unit table reads; [canonical absent only as needs info])']);
    bodies = {src};   % the untouched source
    return;
end

[dataType, sourceDataType] = jDatumType(field(blk, 'dtype', ''));

% ---- the software entity (point 5, Jess 2026-10-14) ------------------------
% NAMED for the program that writes every v1 pyramid, always emitted: the
% builder is known whether or not the document records a pipeline_version.
% `pipeline_version` is the writer's "tag for the pyramid" (makePyramid.m:28),
% NOT a program name, so it becomes an `assertion` with value kind `text` (variable 'version')
% about this entity, the way ndi.setup.V2.entityDocuments records a software
% version -- only when it is non-empty. Software dedup across pyramids is
% NDI's resolveSoftwareDedup's job, not this migrator's.
bodies = {};
BUILDER = 'NDI lightsheet pyramid builder (ndi.fun.doc.lightsheet.makePyramid)';
software = did2.build.document('entity', ...
    struct('type', 'software', 'name', BUILDER), ...
    'SessionId', sessionId, 'CreationTimestamp', created, 'Validate', false);
softwareId = did2.document.idOf(software);
pipelineVersion = strtrim(char(field(blk, 'pipeline_version', '')));
versionAssertion = [];
if ~isempty(pipelineVersion)
    % No time reference: an assertion declares no time_reference_id
    % (statement.json's depends_on is entity_id and value_id only), and
    % ndi.setup.V2.entityDocuments passes none.
    % [lightsheet pipeline version is version number] (Decided by Jess Haley,
    % 2026-12-02, did-schema did_v2_go_forward_class_audit.md): the registered
    % IAO:0000129 "version number", as every other software version
    % (private/jSoftware); "version" is not a registered term
    versionAssertion = did2.build.statement('assertion', softwareId, ...
        did2.build.term('IAO:0000129', 'version number'), ...
        did2.build.valueCell('text', {pipelineVersion}), ...
        'SessionId', sessionId, 'CreationTimestamp', created, 'Validate', false, 'ValueKind', 'text');
end

% ---- the label, and what the store-record pass needs (header, item 3) ---
% The label is the observation's display name ([statements have a display
% name], Jess Haley, 2026-12-16, replacing its notes of 2026-10-15). The
% NGFF multiscales name and type ([pyramid type kept as text], above) are
% carried fields of the observation in the run's migration report, with or
% without a source, and are written into no document's notes ([notes are not
% storage covers every notes field], Jess Haley, 2026-12-15: they are copies
% of the store's own .zattrs multiscales[0].name / .type, which the store
% body points at by location).
carryStore = ~isempty(sourceId);
label = strtrim(char(field(blk, 'label', '')));
% the latest migration of an id is the one reported: drop what an earlier one
% carried
did2.convert.migrationReport('placedField', obsId, 'pyramid_name');
did2.convert.migrationReport('placedField', obsId, 'pyramid_type');
if ~isempty(pyramidName)
    % carry-register: carry-208
    did2.convert.migrationReport('carriedField', obsId, 'lightsheetZarrPyramid', ...
        'pyramid_name', pyramidName, '[carry-208]', ['the NGFF multiscales name, ' ...
        'a copy of the store''s own .zattrs multiscales[0].name, which the ' ...
        'store body points at by location']);
end
if ~isempty(pyramidType)
    % carry-register: carry-209
    did2.convert.migrationReport('carriedField', obsId, 'lightsheetZarrPyramid', ...
        'pyramid_type', pyramidType, '[carry-209]', ['the NGFF multiscales type, ' ...
        'a copy of the store''s own .zattrs multiscales[0].type, which the ' ...
        'store body points at by location']);
end
carried = {};
nameOpt = {};
if ~isempty(label)
    nameOpt = {'Name', label};   % the observation's only; the store body takes none
end
% The full-resolution dimensions + covariates are carried for EVERY pyramid
% (point 8): they hold
% the per-axis units (the `t` unit among them) and the channel names, which no
% level document has, and the batch pass copies them onto each level's covariates.
% They reach the store body only for an OME-Zarr source (point 4).
% NEVER DROPPED SILENTLY ([lightsheet channel names are identifiers], Jess
% Haley, 2026-12-03, tracked in VH-Lab/DID-matlab#486: "surface or carry,
% never drop silently"). Until then a `try ... catch end` here dropped the
% axes on any build error, so a refused channel-name term (the armed term
% check, since VH-Lab/DID-matlab#568) silently cost every level its `t`
% unit and channel names. A build error now propagates: v1_to_v2's
% per-document catch quarantines the pyramid with the error as its reason.
axesOrder = char(field(blk, 'axes_order', ''));
units = splitList(field(blk, 'axes_units', ''), numel(axesOrder));
units = defaultSpaceUnits(units, axesOrder, char(field(blk, 'voxel_size_units', '')));
[dims, covs] = jLightsheetAxes(axesOrder, field(blk, 'shape_level0', []), ...
    field(blk, 'voxel_size_level0', []), field(blk, 'translation_level0', []), ...
    units, splitList(field(blk, 'channel_names', ''), 0), []);
carried = [carried, {'Dimensions', dims, 'Covariates', covs}];

% ---- the observation -------------------------------------------------------
% did2.build insists on the schema's time_reference_id min_count; there is no
% time to state (header, OPEN POINTS), so a stand-in id satisfies the builder
% and the edge is removed straight after. Nothing else about the document
% depends on it.
standIn = 'lightsheet_no_time_reference';
% Point 10 (Jess 2026-10-14, checked on OLS): the variable is NCIT's
% 'Fluorescence Intensity', replacing the bare name 'fluorescence'.
FLUORESCENCE_INTENSITY = struct('node', 'NCIT:C184706', 'name', 'Fluorescence Intensity');
% Jess 2026-10-15: every v1 pyramid is a light-sheet volume.
LIGHTSHEET_METHOD = struct('node', 'FBbi:00000369', ...
    'name', 'selective plane illumination fluorescence microscopy');
obs = did2.build.statement('observation', subjectId, FLUORESCENCE_INTENSITY, [], ...
    'Fields', struct('method', jMethod(LIGHTSHEET_METHOD)), ...   % #88: method {term, parameters}
    'DataBody', true, ...
    'DatumType', dataType, ...
    'SourceDatumType', sourceDataType, ...
    'TimeReferenceIds', {standIn}, ...
    'InstrumentId', elementId, ...
    'SoftwareId', softwareId, ...
    nameOpt{:}, carried{:}, ...
    'SessionId', sessionId, 'Id', obsId, 'CreationTimestamp', created, ...
    'Validate', false, 'ValueKind', 'intensity');
keep = ~strcmp({obs.depends_on.name}, 'time_reference_id');
obs.depends_on = obs.depends_on(keep);
if carryStore
    % The v1 edge, verbatim and TRANSIENT: did2.convert.foldGenericFiles
    % follows it to the fileReference and removes it.
    obs.depends_on(end+1) = edgeEntry(obs.depends_on, 'source_file_id', sourceId);
end
% POINT 1 (Jess 2026-10-14, option A): the pyramid carries no time, so the
% observation is anchored "during the session" by the batch pass, which alone
% can find the session DOCUMENT. The TRANSIENT marker it looks for is a
% depends_on entry named did2.convert.mintSessionDuring('marker') whose value
% is this document's own id (so it can never dangle); the pass removes it on
% every path.
obs.depends_on(end+1) = edgeEntry(obs.depends_on, ...
    did2.convert.mintSessionDuring('marker'), obsId);
bodies{end+1} = obs;
if ~carryStore
    bodies{end+1} = sourcelessStoreBody(obsId, rawDtype, carried, ...
        sessionId, created);
end
bodies{end+1} = software;
if ~isempty(versionAssertion)
    bodies{end+1} = versionAssertion;
end
end

% ===================== helpers =============================================

function body = sourcelessStoreBody(obsId, rawDtype, carried, sessionId, created)
%SOURCELESSSTOREBODY The store body of a pyramid that names no source file: an
%   UNHELD opaque_body of the observation with NO file member, described as
%   did2.convert.foldGenericFiles describes a folded one, plus that the
%   source's location is not recorded ([no-source pyramid gets a file-less
%   store body], Jess Haley, 2026-10-25). The format rule is the pass's
%   isNgffSource rule, applied to the v1 dtype. Its notes are prose only: the
%   NGFF name and type are carried fields of the observation ([notes are not
%   storage covers every notes field], Jess Haley, 2026-12-15).
arguments
    obsId {mustBeText}
    rawDtype {mustBeText}
    carried cell
    sessionId {mustBeText}
    created {mustBeText}
end

fields = struct();
isOmeZarr = ~isempty(regexp(rawDtype, '^[<>|][uifcb]\d+$', 'once'));
if isOmeZarr
    parts = {'OME-Zarr store, not held in the database'};
    format = 'EMPTY:0000259';   % did2.build.formatTerm names it
else
    parts = {['the folder of raw TIFF slices the levels were stitched from, ' ...
        'not held in the database']};
    format = 'EDAM:format_3591';
    fields.redundant = false;
end
parts{end+1} = 'its location is not recorded: the v1 pyramid names no source file';
opts = {};
if isOmeZarr
    at = find(strcmp(carried(1:2:end), 'Dimensions'), 1);
    if ~isempty(at)
        opts = {'Dimensions', carried{2*at}, 'Covariates', carried{2*at + 2}};
    end
end
body = did2.build.opaqueBody(obsId, format, opts{:}, ...
    'Notes', strjoin(parts, '; '), ...
    'Fields', fields, ...
    'SessionId', sessionId, 'CreationTimestamp', created, ...
    'Validate', false);
% NO FILE: the builder defaults to one member; this body has none.
if isfield(body, 'files'); body = rmfield(body, 'files'); end
end

function e = edgeEntry(deps, name, value)
% One depends_on entry shaped like the builder's own (its field names).
arguments
    deps % the depends_on struct array so far (may be empty)
    name {mustBeText}
    value {mustBeText}
end

e = struct();
names = {'name', 'document_id'};
if ~isempty(deps) && isstruct(deps)
    names = fieldnames(deps).';
end
for k = 1:numel(names)
    e.(names{k}) = '';
end
e.name = name;
if isfield(e, 'document_id')
    e.document_id = value;
else
    e.value = value;
end
end

function units = defaultSpaceUnits(units, axesOrder, voxelUnits)
% A space axis with no unit of its own takes `voxel_size_units`, which the
% writer stamps as the unit of `voxel_size_level0` (makePyramid.m). Only space
% axes: the same hard-coded 'micrometer' sits beside the t and c entries of
% voxel_size_level0, where it cannot be a length.
arguments
    units {mustBeA(units, 'cell')}
    axesOrder {mustBeText}
    voxelUnits {mustBeText}
end

for k = 1:numel(axesOrder)
    if any(axesOrder(k) == 'zyx') && isempty(units{k})
        units{k} = voxelUnits;
    end
end
end

function c = splitList(s, n)
% A writer's comma-joined list -> cellstr. N > 0 pads/keeps N entries (one per
% axis, empty entries kept); N == 0 drops empties.
arguments
    s % a comma-separated list as the v1 document stores it; char() below
    n (1,1) {mustBeNumeric}
end

s = char(s);
if isempty(strtrim(s))
    c = repmat({''}, 1, n);
    return;
end
c = strtrim(strsplit(s, ',', 'CollapseDelimiters', false));
if n > 0
    if numel(c) < n; c(end+1:n) = {''}; end
else
    c = c(~cellfun(@isempty, c));
end
end

function b = block(body, name)
arguments
    body (1,1) struct
    name {mustBeText}
end

b = struct();
if isfield(body, name) && isstruct(body.(name)) && isscalar(body.(name))
    b = body.(name);
end
end

function v = field(s, name, default)
arguments
    s (1,1) struct
    name {mustBeText}
    default
end

v = default;
if isfield(s, name) && ~isempty(s.(name))
    v = s.(name);
end
end

function [id, sessionId, created] = baseOf(body)
arguments
    body (1,1) struct
end

sessionId = ''; created = '';
id = char(did2.document.idOf(body));   % either layout: `id` flat, `base.id` nested
if isfield(body, 'base') && isstruct(body.base)
    b = body.base;
    if isfield(b, 'id'); id = char(b.id); end
    if isfield(b, 'session_id'); sessionId = char(b.session_id); end
    if isfield(b, 'creation_timestamp') && ~isempty(b.creation_timestamp)
        created = char(b.creation_timestamp);
    elseif isfield(b, 'datestamp') && ~isempty(b.datestamp)
        created = char(b.datestamp);
    end
end
end

function v = depValue(body, name)
arguments
    body (1,1) struct
    name {mustBeText}
end

v = '';
if ~isfield(body, 'depends_on') || ~isstruct(body.depends_on); return; end
for k = 1:numel(body.depends_on)
    e = body.depends_on(k);
    if ~isfield(e, 'name') || ~strcmp(e.name, name); continue; end
    if isfield(e, 'document_id') && ~isempty(e.document_id)
        v = char(e.document_id);
    elseif isfield(e, 'value') && ~isempty(e.value)
        v = char(e.value);
    end
    return;
end
end
