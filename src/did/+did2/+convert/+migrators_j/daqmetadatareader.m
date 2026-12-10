function bodies = daqmetadatareader(preBody, rig)
%DAQMETADATAREADER Brainstorm-J migrator: did_v1 daqmetadatareader ->
%   `acquisition_metadata_reader` (+ the `software` entity for the
%   implementation class). 1 -> 2, or 1 -> 1, or a guarded passthrough.
%
%   Routed from did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%
%   STATUS: NOT VERIFIED BY EXECUTION. There is no MATLAB in the authoring
%   environment, so not one line of this file has been run.
%
%   TEAM-SIGN-OFF [daq configuration]: jess@walthamdatascience.com / 2026-08-08
%   (did-schema schemas/V_eta_daq_family_decisions.md:471) --
%   "daqmetadatareader -> `acquisition_metadata_reader`".
%
%   NAME DECIDED separately, team 2026-08-06 (same document, :366-374):
%     "I accept the suggested naming acquisition_metadata_reader /
%      acquisition_metadata_file."
%   The reader finds and parses the companion trial spreadsheet; the file class
%   is that spreadsheet's bytes, preserved per epoch (#66,
%   migrators_j/daqmetadatareader_epochdata_ingested.m).
%
%   ---------------------------------------------------------------------
%   THE SOURCE, FROM NDI origin/main -- TEMPLATE, SCHEMA AND WRITER AGREE
%   ---------------------------------------------------------------------
%   git show origin/main:src/ndi/ndi_common/database_documents/daq/\
%       daqmetadatareader.json
%      superclasses  base
%      depends_on    (none declared)
%      daqmetadatareader {
%         "ndi_daqmetadatareader_class": "ndi.daq.metadatareader",
%         "tab_separated_file_parameter": "" }
%
%   git show origin/main:src/ndi/ndi_common/schema_documents/daq/\
%       daqmetadatareader_schema.json
%      depends_on: [ ]          <- EXPLICITLY NONE
%      both fields "type": "string"
%
%   git show origin/main:src/ndi/+ndi/+daq/metadatareader.m   (newdocument, :193-197)
%      ndi_document_obj = ndi.document('daqmetadatareader',...
%          'daqmetadatareader.ndi_daqmetadatareader_class',class(obj),...
%          'daqmetadatareader.tab_separated_file_parameter', ...
%               obj.tab_separated_file_parameter, ...
%          'base.id', obj.id(),...
%          'base.session_id',ndi.session.empty_id());
%
%   THE MAPPING:
%
%      ndi_daqmetadatareader_class  -> a `software` entity + a software_id edge
%      tab_separated_file_parameter -> acquisition_metadata_reader
%                                        .metadata_file_pattern
%
%   `tab_separated_file_parameter` is GENUINE, not a template leftover: it is
%   read back as a document field at +ndi/+daq/metadatareader.m:36
%   (`tsv_p = varargin{2}.document_properties.daqmetadatareader.` ...
%   `tab_separated_file_parameter`) and drives the per-epoch file search at :69-81.
%   Its sibling `metadata_names` was INVENTED (0 hits across 1,002 .m files and
%   251 .json files on origin/main) and is deleted schema-side by the same
%   sign-off; this migrator therefore has nothing to read for it.
%
%   Note `base.session_id` is `ndi.session.empty_id()` -- the sentinel
%   '0000000000000000_0000000000000000' meaning "applies in any session"
%   (+ndi/+session/empty_id.m) -- not an empty string. It is carried verbatim and
%   satisfies base.session_id's mustBeNonEmpty.
%
%   ---------------------------------------------------------------------
%   base.id IS PRESERVED -- TWO CLASSES REFERENCE IT
%   ---------------------------------------------------------------------
%     daqsystem.daqmetadatareader_id_#                (a NUMBERED FAMILY:
%        +ndi/+daq/system.m:495 loops with add_dependency_value_n)
%     daqmetadatareader_epochdata_ingested.daqmetadatareader_id
%        -> which migrates to acquisition_metadata_file
%           .acquisition_metadata_reader_id, declared REQUIRED
%
%   That second edge is the reason preservation is not optional here: the
%   ingested-payload carrier's REQUIRED edge is filled from the SOURCE
%   document's daqmetadatareader_id (migrators_j/
%   daqmetadatareader_epochdata_ingested.m:74,94), so if this fold minted a new
%   id the carrier would point at nothing.
%
%   ---------------------------------------------------------------------
%   THE GUARD
%   ---------------------------------------------------------------------
%   Nothing to declare -- no class name AND no file parameter -- means an
%   `acquisition_metadata_reader` with an empty optional field, no edge and no
%   content: a hollow document that validates clean and says nothing. Pass the
%   source through instead. Safe because `daqmetadatareader` is in
%   build_v_eta.py's (deleted 2026-10-21) `_KEEP_INFRA` and NOT in `_DELETE_PHASE8`, so its V_eta
%   source tombstone still exists and the document validates as itself.
%
%   A class name with no file parameter, or a file parameter with no class name,
%   are both REAL and both convert -- the second simply omits software_id rather
%   than writing it empty, because +did2/+validate/references.m:90 SKIPS empty
%   edges, so an empty edge is invisible rather than absent.
%
%   READS RAW v1 (did2.convert.rawV1Classes, 2026-10-27; Decided by Jess Haley,
%   2026-10-26 [migrators read raw v1], did-schema
%   V_eta_go_forward_class_audit.md): v1_to_v2 hands this migrator the document
%   exactly as v1 wrote it (NDI daqmetadatareader.json + base.json at the
%   locked NDI-matlab `main`, 3cb19a8, as +ndi/+daq/metadatareader.m
%   newdocument writes it). Every v1 field and where it goes;
%   did2.convert.roundtrip.daqmetadatareader rebuilds the v1 document and
%   testRawV1RoundTripDaq compares the two:
%
%     base.id, session_id, datestamp  -> the epoch_parameter_reader's
%     base.name                       -> not written (the writer leaves '')
%     ndi_daqmetadatareader_class     -> the software entity's name
%     tab_separated_file_parameter    -> file_regex (file_patterns, a
%                                        one-entry list, on a flat schema
%                                        that renames it)
%
%   What the renamed path would have discarded is carried, carry-100, as
%   before; a field or edge no part of this migrator reads now carries the
%   document whole as v1 (private/jRawAccount, jRawCarry; carry-100, [fields outside the template
%   are malformed]).

arguments
    preBody (1,1) struct
    rig = []   % did2.convert.resolveRigStatements: {id, device_id, session_id, datestamp}
end

% THE RAW READ (see READS RAW v1 above)
src = preBody;
[preBody, collision, unplaced] = jRawAccount(src, struct('daqmetadatareader', ...
    {{'ndi_daqmetadatareader_class', 'tab_separated_file_parameter'}}), {});
if jRawCarry('daqmetadatareader', src, collision, unplaced, 'carry-100')
    bodies = {src};
    return;
end

blk = struct();
if isfield(preBody, 'daqmetadatareader') && isstruct(preBody.daqmetadatareader) ...
        && isscalar(preBody.daqmetadatareader)
    blk = preBody.daqmetadatareader;
end

implClass   = jGetChar(blk, 'ndi_daqmetadatareader_class');
filePattern = jGetChar(blk, 'tab_separated_file_parameter');

if isempty(implClass) && isempty(filePattern)
    % [one folder, final classes only] (Jess Haley, 2026-10-29, did-schema
    % V_eta_go_forward_class_audit.md): a retire class's v2 file is deleted once no
    % v1 document passes through under it, so this document, left as v1 on purpose,
    % is carried whole as v1 with a note ([passthrough stays v1], Jess Haley,
    % 2026-10-24) instead of passing through silently. Register row carry-129 covers it.
    % carry-register: carry-129
    did2.convert.reportNote('carried_as_v1', 'daqmetadatareader', jCarryId(src), ...
        '[carry-129] malformed: no reader class and no file parameter, so nothing to declare ([passthrough stays v1])');
    bodies = {src};         % see THE GUARD above
    return;
end

% THE RIG AS STATEMENTS. Decided by Jess Haley, 2026-12-10 [DAQ setup is
% statements about the rig] (did-schema did_v2_go_forward_class_audit.md,
% Waltham-Data-Science/did-schema#414): on a schema without the configuration
% classes (did2.convert.rigStatementShape) the v1 daqmetadatareader id goes
% to the rig's `stimulus parameter file format` assertion (its class, as a
% format term), whose `file name pattern` condition holds the v1 file
% parameter (daq_B_spec OPEN-4: one assertion per parser, so pattern and
% format stay paired when a rig has several).
% Pass 1 hands it on; did2.convert.resolveRigStatements calls back with RIG.
if did2.convert.rigStatementShape()
    if isempty(rig)
        bodies = {src};
    else
        bodies = metadataStatements(src, implClass, filePattern, rig);
    end
    return;
end

sessionId = jSid(preBody);
datestamp = jStamp(preBody);
software = {};
swId     = '';
if ~isempty(implClass)
    [software, swId] = jSoftware(implClass, '', '', sessionId, datestamp);
end
% did-schema #88: `acquisition_metadata_reader` is `epoch_parameter_reader`;
% the tab-separated file parameter is its `file_regex`.
edges = struct();
if ~isempty(swId); edges.software_id = swId; end
% [field renames for consistency] (Jess Haley, 2026-12-01, did-schema #414):
% on a flat schema that declares it, `file_patterns`, a one-entry list
% (did2.schema.renamedField); `file_regex`, the char, otherwise.
f = struct();
if ~isempty(filePattern)
    name = did2.schema.renamedField('epoch_parameter_reader', 'file_regex');
    if strcmp(name, 'file_regex')
        f.file_regex = filePattern;
    else
        f.(name) = {filePattern};
    end
end
o = jOpts(preBody, 'Edges', edges, 'Id', char(did2.document.idOf(preBody)));
reader = did2.build.document('epoch_parameter_reader', f, o{:});
bodies = [{reader}, software];
end

function bodies = metadataStatements(src, implClass, filePattern, rig)
%METADATASTATEMENTS The rig statements a v1 daqmetadatareader becomes. A class
%   the term table does not hold, or no file pattern (the statement that
%   keeps the v1 id), carries the document whole as v1.
T = did2.convert.rigStatementTerms();
k = find(strcmp({T.metadata.v1_class}, implClass), 1);
why = '';
if isempty(filePattern)
    why = 'no file pattern, so no statement can keep the v1 id';
elseif isempty(k)
    why = sprintf('metadata reader class "%s" has no stimulus parameter file format term', implClass);
end
if ~isempty(why)
    did2.convert.reportNote('carried_as_v1', 'daqmetadatareader', jCarryId(src), ...
        ['[DAQ setup is statements about the rig] ' why ' in did2.convert.rigStatementTerms']);
    bodies = {src};
    return;
end
pv = T.variables.file_name_pattern;
cond = did2.build.condition(did2.build.term(pv.node, pv.name), 'Text', filePattern);
bodies = {jRigStatement(rig, 'stimulus_parameter_file_format', T.metadata(k), rig.id, ...
    'Conditions', cond)};
end
