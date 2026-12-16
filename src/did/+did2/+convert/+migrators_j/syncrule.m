function bodies = syncrule(preBody)
%SYNCRULE Brainstorm-J migrator: did_v1 `syncrule` -> "temporally aligned with" relations between rig devices.
%
%   [rig clock alignment shape], [every device pair aligned] (Jess Haley,
%   2026-12-11): the rule becomes its relations between the session's rig
%   devices (statedRule, below).
%
%   HISTORY. Below, this header records the configuration shape this
%   migrator wrote while the schema kept the configuration classes. That
%   shape, and the code that wrote it, are gone (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]).
%
%   THE RIGS (Jess Haley, 2026-10-27, did-schema
%   V_eta_go_forward_class_audit.md [sync configuration links its rigs] and
%   [sync rule direction is recorded], amending [sync configuration] below):
%   the configuration links the two `acquisition_system` documents directly,
%   role-named -- `from_acquisition_system_id` is v1 daqsystem1,
%   `to_acquisition_system_id` is v1 daqsystem2 (a filefind rule maps
%   daqsystem1's clock to daqsystem2's, NDI +time/+syncrule/filefind.m
%   `apply`, so the pair is ORDERED) -- and a rule's trigger channels
%   (daqsystem_ch1 / daqsystem_ch2) are method parameters. A migrated sync
%   rule writes NO `acquisition_channels` documents. The two edges are
%   OPTIONAL on did-schema until NDI reads them (NDI-matlab
%   ndi.vintage.syncruleParameters reads both shapes); then did-schema removes
%   `acquisition_channels_id` from the class.
%
%   THE TRIGGER CHANNELS (Decided by Jess Haley, 2026-10-30, did-schema
%   V_eta_go_forward_class_audit.md [trigger channels named by their link]):
%   the two trigger channels are the method parameters labelled
%   'from trigger channel' (v1 daqsystem_ch1, the channel read on daqsystem1,
%   commonTriggersOverlappingEpochs.m:29, so it goes with
%   `from_acquisition_system_id`) and 'to trigger channel' (v1 daqsystem_ch2,
%   daqsystem2's, with `to_acquisition_system_id`), not the v1 names
%   'daqsystem ch1' / 'daqsystem ch2' written before. NDI-matlab
%   ndi.vintage.syncruleParameters reads both (NDI-matlab #1101), and
%   did2.convert.roundtrip.syncrule reads both back to daqsystem_ch1 / _ch2.
%
%   INPUT AND OUTPUT (Decided by Jess Haley, 2026-11-10, did-schema
%   did_v2_go_forward_class_audit.md [sync configuration edges are input and
%   output]): the two edges become `input_id` (the rig whose clock is mapped,
%   v1 daqsystem1) and `output_id` (the rig it is mapped onto, v1
%   daqsystem2); the direction is unchanged. The trigger channels become
%   'input trigger channel' / 'output trigger channel'. DID-matlab follows
%   before did-schema renames, so the edges written are the ones the LOADED
%   schema declares on clock_alignment_configuration (systemEdgeNames:
%   `input_id` / `output_id` once declared, else the from / to names), and the
%   channel labels are the term registry's names of their nodes, EMPTY:0000433
%   and EMPTY:0000434 (did2.convert.registeredTerm), so they follow the
%   registry. did2.convert.roundtrip.syncrule reads every spelling.
%
%   TEAM-SIGN-OFF [sync configuration], jess@walthamdatascience.com / 2026-08-08:
%     "syncrule -> `clock_alignment_configuration` (parameters DECLARED not
%      bagged, devices become `acquisition_channels_#` edges, EXACTLY 2 and
%      UNORDERED); syncgraph -> `clock_alignment_policy`, earning its existence
%      on membership; both preserve base.id, and syncrule_id_# is un-tightened
%      back to NDI's optional."
%
%   ---------------------------------------------------------------------
%   GROUND TRUTH -- THE TEMPLATE, THE SCHEMA, AND THE FOUR WRITERS
%   ---------------------------------------------------------------------
%     git show origin/main:src/ndi/ndi_common/database_documents/daq/syncrule.json
%        "syncrule": { "ndi_syncrule_class": "ndi.time.syncrule",
%                      "parameters": [] }
%        (no depends_on at all)
%     git show origin/main:src/ndi/ndi_common/schema_documents/daq/syncrule_schema.json
%        "depends_on": [ ],  ndi_syncrule_class (string), parameters (structure)
%     git show origin/main:src/ndi/+ndi/+time/syncrule.m:183-187
%        ndi.document('syncrule', 'syncrule.ndi_syncrule_class', class(obj), ...
%           'base.id', obj.id(), 'base.session_id', ndi.session.empty_id(), ...
%           'syncrule.parameters', obj.parameters);
%
%   `parameters` is declared as an untyped structure, so the TEMPLATE says
%   nothing about what is inside. The four WRITERS do, and each set is CLOSED --
%   validated field-by-field in `isvalidparameters` with explicit defaults:
%
%     filematch.m:25    number_fullpath_matches (2)
%     filefind.m:32     number_fullpath_matches (1), syncfilename,
%                       daqsystem1, daqsystem2
%     commonTriggersOverlappingEpochs.m:36
%                       daqsystem1_name, daqsystem2_name, daqsystem_ch1,
%                       daqsystem_ch2, epochclocktype, minEmbeddedFileOverlap,
%                       errorOnFailure
%     randomPulses.m:34 the same, minus minEmbeddedFileOverlap
%
%   That is why `parameters` is not migrated as a bag: it is the union of four
%   closed sets, so all of it is DECLARED and queryable. Two spellings differ
%   between rules for the same fact -- `daqsystem1_name` (ctoe, randomPulses) vs
%   `daqsystem1` (filefind) -- and both are read below.
%
%   `errorOnFailure` is a method parameter. The plan's repair 5 dropped it;
%   that was superseded twice: the plan's #73 review item 63 amendment
%   (2026-09-29: one method parameter per v1 knob, `errorOnFailure` included)
%   and [small unread settings] (3) (Jess Haley, 2026-10-26). It is written as
%   EMPTY:0000435 'error on failure', its logical value kept ([sync rule
%   terms], Jess Haley, 2026-11-06); a finite numeric errorOnFailure is the
%   same term with its number as a quantity, so the round trip rebuilds the
%   number (see failureValue). On the configuration arms every other
%   parameter the migrator does not read (filefind's daqsystem1/2 when no
%   stamped system pair reads them, ...) becomes one more method parameter
%   (jParameterList's entry); one that cannot be written (a number that is not
%   finite) carries the rule whole as v1.
%
%   ---------------------------------------------------------------------
%   THE GUARD: NO DEVICE PAIR => NO CONFIGURATION. PASS THE DOCUMENT THROUGH.
%   ---------------------------------------------------------------------
%   `acquisition_channels_#` is declared EXACTLY 2 (min_count 2, max_count 2 --
%   #63 landed, so this is checkable rather than prose), and
%   did2.validate.silentLoss counts the EDGES PRESENT against that range
%   (silentLoss.m:118-126, countFamily at :243). `filematch` names NO devices at
%   all -- its whole parameter set is `number_fullpath_matches` -- so a filematch
%   syncrule cannot produce two `acquisition_channels` documents, and converting
%   it would emit a configuration that violates its own declared cardinality
%   while validating clean (family violations are REPORT-ONLY today).
%
%   So a syncrule that does not name two devices is PASSED THROUGH, the shape
%   used for fitcurve / openminds_stimulus / probe_geometry. This is safe in a
%   way the image_stack passthrough was not: `syncrule` is NOT phase-8 deleted --
%   schemas/V_eta/stable/syncrule.json is present and stable -- so the carried
%   document has a schema to validate against, and its two declared fields
%   (`ndi_syncrule_class`, `parameters`) are exactly what the v1 body holds.
%   The passthrough is also VISIBLE: v1_to_v2 counts an identity return in
%   `unconverted_by_class`, so a corpus where the conversion silently stops
%   working shows up as a number rather than as nothing.
%
%   base.id IS PRESERVED ON BOTH BRANCHES, which is what makes the guard free:
%   `syncgraph`'s `syncrule_id_#` edges and `syncrule_mapping`'s `syncrule_id`
%   edge resolve whether this document converted or passed through, because
%   must_refer is DECLARATIVE (existence-only), not type-checked.
%
%   ---------------------------------------------------------------------
%   WHAT THIS DOES *NOT* PRESERVE, STATED PLAINLY
%   ---------------------------------------------------------------------
%   `ndi.time.syncrule`'s constructor rebuilds a live rule object from
%   `varargin{2}.document_properties.syncrule.parameters` (syncrule.m:21). On a
%   converted document that path is gone -- by design, it is what "parameters
%   DECLARED not bagged" means. That is an NDI-SIDE reader change, not something
%   a migrator can carry, and it is not a QUERY: `syncrule.parameters` is never
%   a `ndi.query` path anywhere on origin/main (checked; the only two hits in
%   .m files are the constructor read and the writer). The one live QUERY in
%   this cluster reads `syncrule_mapping`, which this build leaves untouched --
%   see syncrule_mapping.m.
%
%   READS RAW v1 (did2.convert.rawV1Classes, 2026-10-27; Decided by Jess Haley,
%   2026-10-26 [migrators read raw v1], did-schema
%   V_eta_go_forward_class_audit.md): v1_to_v2 hands this migrator the document
%   exactly as v1 wrote it (NDI syncrule.json + base.json at the locked
%   NDI-matlab `main`, 3cb19a8, as +ndi/+time/syncrule.m newdocument writes it
%   for the four rules). Every v1 field and where it goes;
%   did2.convert.roundtrip.syncrule rebuilds the v1 document and
%   testRawV1RoundTripDaq compares the two:
%
%     base.id, session_id, datestamp  -> the clock_alignment_configuration's
%     base.name                       -> not written (the writer leaves '')
%     syncrule.ndi_syncrule_class     -> the software entity's name
%     syncrule.parameters.*           -> the method parameters (named), the
%                                        clock (epochclocktype), and, on the
%                                        resolved device-pair fold, the
%                                        from / to acquisition_system edges
%                                        (filefind daqsystem1/2; the channel
%                                        rules' daqsystem1_name/2_name). The
%                                        channel strings daqsystem_ch1/_ch2
%                                        are the method parameters 'from
%                                        trigger channel' / 'to trigger
%                                        channel' ([trigger channels named
%                                        by their link], 2026-10-30).
%   A rule that does not fold (any device-pair rule in pass 1, before its
%   systems are resolved) passes through unchanged, as before.
%
%   What the renamed path would have discarded is carried, carry-100, as
%   before; a field or edge no part of this migrator reads now carries the
%   document whole as v1 (private/jRawAccount, jRawCarry; carry-100, [fields outside the template
%   are malformed]).

arguments
    preBody (1,1) struct
end

% THE RAW READ (see READS RAW v1 above). Every field inside `parameters` is
% accounted for below (read, or a method parameter, or carry-008). A body
% did2.convert.resolveClockAlignment hands back (stamped did_v2) was accounted
% for in pass 1; its transient `resolved_acquisition_system_id` stamps are
% read, never emitted.
src = preBody;
[preBody, collision, unplaced] = jRawAccount(src, ...
    struct('syncrule', {{'ndi_syncrule_class', 'parameters'}}), ...
    {'^resolved_acquisition_system_id$'});
if jRawCarry('syncrule', src, collision, unplaced, 'carry-100')
    bodies = {src};
    return;
end

block = struct();
if isfield(preBody, 'syncrule') && isstruct(preBody.syncrule)
    block = preBody.syncrule;
end
params = struct();
if isfield(block, 'parameters') && isstruct(block.parameters) && isscalar(block.parameters)
    params = block.parameters;
end

% [rig clock alignment shape], [every device pair aligned], [rig v1 ids by own
% file; syncgraph rebuilt] (did-schema did_v2_go_forward_class_audit.md, Jess
% Haley, 2026-12-11): the rule becomes its "temporally aligned with" relations
% between the session's rig devices (statedRule). The
% `clock_alignment_configuration` it was written as before is gone (2026-12-15
% [configuration shape removed]).
bodies = statedRule(preBody, src, block, params);
end

function bodies = statedRule(preBody, src, block, params)
%STATEDRULE A v1 sync rule as "temporally aligned with" relations between rig devices.
%
%   The relations are did2.convert.rigAlignments' rows for this rule: a
%   `filefind` rule's one relation, from daqsystem1's device (child) to
%   daqsystem2's (parent), with the synchronization file technique
%   (EMPTY:0000558); a `filematch` rule's one relation per pair of the
%   session's acquisition devices, child the device whose name sorts first,
%   with the shared recording file technique (EMPTY:0000557). Each method
%   holds the rule's `number_fullpath_matches` as the registered parameter
%   EMPTY:0000431 "minimum matching file paths" ([clock alignment terms] (2)).
%   The file name of a filefind rule is not stored ([rig clock alignment
%   shape] (2): NDI finds the file among the child rig's epoch files by its
%   format term). The rule's v1 id goes to its (first) relation.
%
%   Carried whole as v1, with a note: a rule with a parameter none of the
%   above reads (carry-008), and a rule that becomes no relation (a rule
%   class no decision gives a relation, a filefind naming a rig the session
%   does not hold once, a filematch in a session with fewer than two rigs).
implClass = char(jGetCharAny(block, {'ndi_syncrule_class', 'ndiSyncruleClass'}));
read = {};
switch implClass
    case 'ndi.time.syncrule.filefind'
        read = {'number_fullpath_matches', 'syncfilename', 'daqsystem1', 'daqsystem2'};
    case 'ndi.time.syncrule.filematch'
        read = {'number_fullpath_matches'};
end
extra = {};
if isstruct(params) && isscalar(params)
    extra = setdiff(fieldnames(params), read);
end
if ~isempty(extra)
    % carry-register: carry-008
    did2.convert.reportNote('carried_as_v1', 'syncrule', jCarryId(src), ...
        ['[carry-008] unplaced: ' strjoin(strcat('syncrule.parameters.', reshape(extra, 1, [])), ', ')]);
    bodies = {src};
    return;
end
id = char(did2.document.idOf(preBody));
A = did2.convert.rigAlignments(jSid(preBody));
A = A(strcmp({A.rule_id}, id));
if isempty(A)
    % carry-register: carry-215
    did2.convert.reportNote('carried_as_v1', 'syncrule', jCarryId(src), sprintf( ...
        ['[carry-215] awaiting home: rule %s (%s) relates no two rig devices of its session, so no "temporally ' ...
        'aligned with" relation is written ([rig clock alignment shape], [every ' ...
        'device pair aligned])'], id, implClass));
    bodies = {src};
    return;
end
bodies = cell(1, numel(A));
for k = 1:numel(A)
    o = jOpts(preBody, 'Method', did2.convert.registeredTerm(A(k).technique.node, ...
        A(k).technique.name), 'Id', A(k).id);
    if ~isempty(A(k).min_paths)
        o = [o, {'MethodParameters', did2.build.list(did2.build.parameter( ...
            did2.convert.registeredTerm('EMPTY:0000431', 'minimum matching file paths'), ...
            'Count', A(k).min_paths))}]; %#ok<AGROW>
    end
    bodies{k} = did2.build.directedRelation(A(k).child_id, A(k).parent_id, ...
        did2.convert.registeredTerm('EMPTY:0000440', 'temporally aligned with'), o{:});
end
end
