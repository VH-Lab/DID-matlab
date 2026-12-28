function bodies = neuron_extracellular(preBody)
%NEURON_EXTRACELLULAR Brainstorm-J migrator: did_v1 neuron_extracellular ->
%   CALCULATIONS about the sorted unit's own entity (+ the shared session
%   anchor, the software and its run); no entity of its own.
%
%   Decided by Jess Haley, 2026-10-27 (did-schema
%   V_eta_go_forward_class_audit.md):
%     [neuron uses the sorted unit's cell]  a v1 `neuron_extracellular` mints
%         no entity of its own; its statements point at the entity of the
%         sorted-unit `element` it came from (its `element_id`, which
%         migrators_j.element makes a cell, a group, or carries). The entity
%         and derived_from relation listed below are no longer emitted. A
%         neuron with no element_id has no unit entity to point at and is
%         carried whole as v1 (register row pending).
%     [every v1 id survives]  the v1 id becomes the id of the v2 document that
%         most directly replaces it: the mean waveform calculation; with no
%         waveform, the first calculation emitted (cluster index, quality
%         label, quality number, in that order). A neuron that yields no
%         calculation is carried whole as v1 (register row pending).
%     [sample times equal within one rounding step], amended by [sample
%         times within eight rounding steps] (Jess Haley, 2026-10-27): the
%         waveform's sample times are stored as start + step when every v1
%         time differs from start + step * k by at most EIGHT rounding steps
%         (eight ulps of the
%         largest-magnitude v1 time: regularTimebase); a list start + step
%         misses by more is carried whole as v1, kind malformed (register row
%         pending). A single sample keeps its one value.
%
%   2026-10-21, did-schema #73 review item 48 (V_eta_spatial_transcriptomics_plan.md,
%   signed by [spatial_transcriptomics_family], 2026-09-29): "every statement
%   about the unit is a CALCULATION (computed from the spike sort) with
%   input_id -> the sorting output". Emitted:
%
%       (entity (cell)     NO LONGER EMITTED, 2026-10-27: see above)
%       (directed_relation NO LONGER EMITTED, 2026-10-27: see above)
%       calculation+label  `cluster_index` (a nominal label, not a count).
%       calculation+label  `quality_label` ('multi' / 'single'), variable
%                          EMPTY:0000446 'unit isolation quality'.
%       calculation+voltage  the mean spike waveform, INLINE over a time key
%                          and a channel key, variable EMPTY:0000447 'spike
%                          waveform', method NCIT:C53319 Arithmetic Mean.
%                          Only when the source has one.
%       calculation+score  `quality_number`, variable EMPTY:0000446 'unit
%                          isolation quality'.
%   THE TERMS (Decided by Jess Haley, 2026-11-12 [spike unit quality and mean
%   waveform terms], did-schema docs/plans/did_v2_go_forward_class_audit.md):
%   "the two Soph `neuron_extracellular` statements get variable terms
%   T19-first: an existing term if the search finds one, else EMPTY 'unit
%   isolation quality' and 'spike waveform'; the average waveform's method is
%   NCIT:C53319 Arithmetic Mean". The OLS search found none, so both are EMPTY
%   terms (empty-ontology #48; did-schema term registry rows). They were
%   'spike sort quality' and 'mean spike waveform', with no node, until then;
%   the round trip reads both spellings.
%       relative_time_reference  (pass-1 session handle, folded later) the
%                          'during' anchor every calculation shares.
%       entity (software)  the `app` block (+ its version assertion), with the
%                          run's OS and interpreter entities.
%   Each calculation carries `input_id` = the source's `spike_clusters_id`
%   when it is populated (the sorting output; see the body), never empty.
%
%   The paragraphs below were written for the earlier observation shape; the
%   facts they record about the 21 corpus documents, the axes, the units and
%   the guards are unchanged. Where they name the earlier observation and
%   assertion shapes, read the calculations above.
%
%   STATUS OF THE WAVEFORM FOLD: WRITTEN 2026-08-17 IN A CONTAINER WITH NEITHER
%   MATLAB NOR OCTAVE (`command -v matlab octave` exits 1). Not one line of it has
%   been executed. tests/+did2/+unittest/testMigratorsJNeuronExtracellular.m is
%   the first thing with an opinion; treat a green CI run as the evidence, not
%   this header.
%
%   ---------------------------------------------------------------------
%   WHAT THE 21 REAL DOCUMENTS CONTAIN -- MEASURED, NOT ASSUMED
%   ---------------------------------------------------------------------
%   Read directly off the unpacked corpus (the ground-truth rule: from the
%   documents and the writer, never from a DID-side schema):
%
%     DENOMINATOR: 1220 json file(s) in corpus 20211116; 21 of class
%                  `neuron_extracellular`; 21 readable, 0 skipped
%       21/21  blocks = app, base, depends_on, document_class, neuron_extracellular
%       21/21  NO `file` and NO `files` block  <- see "WHY NOT A sampled_body"
%       21/21  mean_waveform is 21x32, and all 21 are DISTINCT
%              (global range -316.7018 .. 259.4120)
%       21/21  waveform_sample_times has 21 entries; ONE distinct vector overall
%       21/21  number_of_samples_per_channel == 21 == size(mean_waveform,1)
%       21/21  number_of_channels           == 32 == size(mean_waveform,2)
%       21/21  cluster_index 1..21, all distinct;  quality_number in {1,4};
%              quality_label in {'multi','single'}
%       21/21  element_id POPULATED
%       21/21  spike_clusters_id DECLARED AND EMPTY   <- see "THE EMPTY EDGE"
%
%     THE TIME BASE IS EXACTLY REGULAR:
%       21 entries, distinct diffs [5e-05], origin -0.00025 s, spacing 5e-05 s
%       (20 kHz), and max |t(i) - (origin + i*spacing)| = 1.08e-19 across all 21.
%
%   `mean_waveform` IS (samples x channels), ON POSITIVE EVIDENCE, not on the
%   arithmetic that 21 ~= 32. Three independent statements say so:
%     NDI template schema  neuron_extracellular_schema.json, mean_waveform:
%                          "The mean waveform (NumSamples x NumChannels)."
%     an NDI READER        +ndi/+gui/+app/pyraview.m:722-723
%                            waveform = ...neuron_extracellular.mean_waveform; % N x C
%                            [numSamples, numChannels] = size(waveform);
%     an NDI WRITER        +ndi/+fun/+probe/+import/+kilosort/probe.m:546-548
%                            ne.number_of_samples_per_channel = max(size(meanWf,1),1);
%                            ne.number_of_channels           = max(size(meanWf,2),1);
%   That ordering is what `axes` asserts, so it is checked below rather than
%   trusted: axes[k] IS array dimension k, and a positional list has no partial
%   or approximate mode (the pyraview lesson).
%
%   ---------------------------------------------------------------------
%   THE STALE BLOCKER THIS FILE USED TO CARRY, CORRECTED
%   ---------------------------------------------------------------------
%   Until 2026-08-17 the header read:
%
%     "DEFERRED: the inline `mean_waveform` matrix (needs a body-serialization
%      decision -- a sampled_body carries files, not an inline matrix)"
%
%   That was true when written and is not now. `axes[]` landed 2026-08-14
%   (DID-schema V_eta_data_body_model_plan.md, TEAM-SIGN-OFF [data_body]), so an
%   extent no longer needs a body to describe it. The consequence was a real
%   drop, sized in DID-schema V_eta_go_forward_class_audit.md: 672 numbers per
%   document, unique to every neuron, 14,112 across this corpus -- the most
%   identifying physiological feature a sorted unit has -- reaching no emitted
%   document at all.
%
%   ---------------------------------------------------------------------
%   WHY THIS IS AN INLINE STATEMENT AND NOT A `sampled_body`
%   ---------------------------------------------------------------------
%   THIS IS A DEVIATION FROM THE SHAPE THE INVESTIGATION SKETCHED, and it is
%   recorded here rather than done quietly. The audit note proposed "a
%   `sampled_body` with TWO axes: time and channel". Everything else in that
%   sketch is built exactly as written -- a `voltage_observation` (pre-#88; now a `calculation`+`voltage`, header) of the
%   neuron-subject, over a time axis and a channel axis. What moved is WHERE the
%   axes mount, and the signed model makes that a consequence rather than a
%   choice:
%
%     V_eta_data_body_model_plan.md sec.3, and it is a CHECKED rule, not a style:
%       "storage_mode: inline -> subject_statement.axes[] populated; no bodies
%        storage_mode: body   -> each sampled_body.axes[] populated; statement EMPTY"
%     sec.7:  "Axes live with the thing whose extent they describe."
%
%   A `sampled_body` is bytes: `data_body` declares filename / format /
%   compression / content_hash and a `body_data` file, and there is no value slot
%   anywhere in it. THESE DOCUMENTS HAVE NO BYTES -- 0 of 21 carry a `file` or
%   `files` block, and NDI's own schema for the class declares `"file": [ ]`, so
%   there never will be any. A sampled_body here would describe a 21x32 array of
%   nothing, and all 672 numbers would still be dropped: the same
%   validates-cleanly husk as the 4,563 subject-less image_observations, arrived
%   at from the other direction. The inline path is the only one that actually
%   CARRIES the waveform, which is what the fold exists to do.
%
%   The value is `voltage.value`, a length-672 array of measurement composites --
%   series-as-cardinality (Brainstorm I), the same shape jMeasureArray already
%   builds for electrode_offset_voltage.
%
%   ONE THING THE INLINE PATH CANNOT SAY, AND IT IS A TEAM QUESTION, NOT A BUG.
%   `datum_order` (C | F) is declared on `sampled_body` ONLY. An inline value is
%   a flat array, so a two-axis inline statement has no declared place to say how
%   its dimensions were linearised. This fold flattens column-major -- `w(:)`,
%   MATLAB's own linearisation, which is the order hartley_calc records
%   explicitly as `datum_order = 'F'` and calls "a property of the language" --
%   and axes are emitted in source-dimension order (time, then channel), so
%   `reshape(values, [n_time n_channel])` is the inverse. Recorded rather than
%   worked around: the convention is not stated in the document, and where an
%   inline multi-axis value should state it is a schema decision.
%   [did-schema #88, Haley audit D-5, signed 2026-10-20: `datum_order` moved to
%   `data`, beside `keys` (now `dimensions`), so an inline value has the
%   slot, and EMPTY MEANS F.
%   On that schema this fold's column-major flatten is the declared default;
%   on did-schema main before #88 merged (2026-10-23) / v_eta-pre73 the
%   paragraph above held.]
%
%   ---------------------------------------------------------------------
%   THE UNIT IS DELIBERATELY UNSTATED
%   ---------------------------------------------------------------------
%   The waveform numbers are microvolt-SCALE (-316.7 .. 259.4), but no unit is
%   declared anywhere. Checked, and the checks are the claim:
%     NDI template            neuron_extracellular.json      -- no unit field
%     NDI schema doc          "The mean waveform (NumSamples x NumChannels)."
%     all three NDI writers   spikesorter.m:254, kilosort/probe.m:548,
%                             kiasort/probe.m:322 -- each assigns a bare matrix
%   So `source_unit` is left '' -- the honest "the source states no unit" -- and
%   the canonical `volts` sub-field is not written at all, because there is no
%   factor to convert by. Inferring microvolts from the magnitude would be a
%   guess recorded as a fact in a queryable field, which is this repository's
%   documented failure mode. Same stance as electrode_offset_voltage.m:90's
%   temperature qualifier ("Unit deliberately left unstated").
%
%   THE TIME AXIS UNIT IS DIFFERENT -- IT IS EVIDENCED, so it is stated as `s`:
%   +ndi/+fun/+probe/+import/+kilosort/probe.m:538 builds it as
%   `wst = ((0:size(meanWf,1)-1)' - (troughsamp-1)) / sample_rate`, samples over
%   a rate, and the V_eta tombstone's own documentation says "(seconds, in the
%   element's local clock)". `source_unit` carries it; the bound canonical `unit`
%   term is left blank, the pyraview.m:414 precedent, so no term is staged.
%
%   ---------------------------------------------------------------------
%   THE TWO COUNT FIELDS ARE DROPPED, AND THE DROP IS CHECKED PER DOCUMENT
%   ---------------------------------------------------------------------
%   `number_of_samples_per_channel` and `number_of_channels` are `size(...,1)`
%   and `size(...,2)` of the matrix beside them -- the writer assigns them from
%   exactly that (kilosort/probe.m:546-547). They go the way `ngrid.data_size`
%   goes: an axis already carries `n`, and storing the same fact twice is the #69
%   shape.
%
%   BUT REDUNDANT IS A PROPERTY OF THE DOCUMENT, NOT OF THE CLASS. A count that
%   disagrees with the matrix means one of the two is wrong, and silently
%   preferring the matrix would drop a real discrepancy. So each is compared,
%   and since 2026-10-26 a disagreement (or a count that is not one finite
%   number) CARRIES THE DOCUMENT WHOLE AS V1 instead of erroring ([restated
%   values checked], Jess Haley, 2026-10-26). It holds on 21 of 21 here. A
%   count that is ABSENT is nothing to check against. With no waveform the
%   counts are not compared (the writer then sets each to 1, max(size(..),1)).
%
%   ---------------------------------------------------------------------
%   CLUSTER_INDEX -- A `calculation` WITH VALUE KIND `label`
%   ---------------------------------------------------------------------
%   `cluster_index` is the sorter's own label for the unit, unique per neuron
%   (1..21 across the corpus). It is emitted as a `calculation` with value kind
%   `label` about the sorted unit's entity (`entity_id` = the source's
%   `element_id`), when `cluster_index` is one finite number:
%
%       variable           AFO:AFR_0003339 "cluster identifier"
%       label.value.name   the index as an integer string,
%                          sprintf('%d', round(cluster_index))
%
%   A cluster index is a NOMINAL label, not a count (did-schema #73 review item
%   48), so it takes the `label` value kind: a `label` value is a string even
%   when it looks numeric. Like every calculation here it carries the 'during'
%   anchor, the software and run edges (below) and, when `spike_clusters_id`
%   is populated, `input_id`.
%
%   ---------------------------------------------------------------------
%   THE EMPTY EDGE THAT IS NOT EMITTED
%   ---------------------------------------------------------------------
%   `spike_clusters_id` is DECLARED AND EMPTY on all 21 source documents. It is
%   not a V_eta defect and it is not repaired here -- it is simply never carried
%   onto any emitted body. `RequiredDependencies` is ARMED BY DEFAULT
%   (+did2/+schema/cache.m:72), so a required edge nothing can fill quarantines
%   the document; an optional one validates clean and is invisible, which is the
%   7,233-document invented-empty-edge pattern. Neither is created: no emitted
%   body declares the edge at all.
%
%   ---------------------------------------------------------------------
%   THE `app` BLOCK -> A software ENTITY ON EVERY CALCULATION
%   ---------------------------------------------------------------------
%   STATUS OF THIS REPAIR: NOT RUN. There is no MATLAB in the environment it was
%   written in. The gate is tests/+did2/+unittest/testMigratorsJAppFold.m, unrun.
%
%   `neuron_extracellular` declares the `app` superclass on NDI origin/main --
%   read from the template:
%
%     git show origin/main:src/ndi/ndi_common/database_documents/neuron/neuron_extracellular.json
%         superclasses: [ base.json, app.json ]
%
%   This migrator builds new bodies, so the block had no successor and the
%   sorting program that produced the unit was discarded on every document.
%
%   jSoftwareFromApp (RequireSession true) folds the block into a `software`
%   ENTITY (R1, TEAM-SIGN-OFF [software], V_eta_tenet_audit.md), and
%   jRunEntities makes the run's operating system and interpreter (the block's
%   os / interpreter fields) `software` entities of their own; each software's
%   version, when given, is an `assertion` with value kind `text` (jSoftware).
%   EVERY emitted calculation -- the mean waveform, the cluster index, the
%   quality label and the quality number -- carries the same edges:
%
%       software_id          the app's `software` entity, when the block names a
%                            program and the document has a session; else no
%                            edge and no entity, nothing invented (Decided by
%                            Jess Haley, 2026-10-22 [sorter software], quoted
%                            in the body)
%       operating_system_id  the run's OS entity, when the block records one
%       interpreter_id       the run's interpreter entity, when it records one
%
%   So any unit with at least one calculation carries its software. The
%   software and run entities are emitted after the calculations, and only
%   when at least one calculation is emitted (a neuron with none is carried
%   whole as v1, carry-112), so none is left unreferenced.
%
%   ---------------------------------------------------------------------
%   FOUR UNMINTED TERMS ARE ADDED, NAMED HERE SO THE DEBT IS NOT ANONYMOUS
%   ---------------------------------------------------------------------
%   DID-schema tools/check_empty_ontology_nodes.py, the #70 ratchet, moves
%   56 -> 60 on this change. Every one of the four is a jOntologyTerm built with
%   a real name and a BLANK node -- staged, not minted:
%
%   (AND THE PHRASING OF THAT SENTENCE IS LOAD-BEARING. The harvester matches a
%   regex over the raw file and does NOT skip comments, so writing the call
%   pattern out literally in this header counted as a 61st emission with the
%   name `<computed: name>`. Caught by running the tool; the count was 61 before
%   this paragraph was reworded. Name the helper in prose, never spell the call.)
%
%       'mean spike waveform'         the statement's `variable` (since
%                                     2026-11-12 EMPTY:0000447 "spike
%                                     waveform", [spike unit quality and
%                                     mean waveform terms])
%       'time'                        the time axis's `variable` (ONE call site;
%                                     the term is built above the regular/
%                                     irregular branch so it is not staged twice)
%       'channel'                     the channel axis's `variable`
%       'spike sorter cluster index'  the cluster-index statement's `variable` (since
%                                     2026-10-27 AFO:AFR_0003339 "cluster
%                                     identifier", [afo prefix registered])
%
%   NONE OF THEM COULD HAVE BEEN MINTED HERE. An NDI-side identifier is
%   `NDIC:<n>` and that table moved out of NDI to VH-Lab/ndi-ontology-matlab,
%   which is not in this session's scope -- the same reason recorded against
%   every other row of that backlog. THE BASELINE IS NOT RAISED FROM THIS
%   REPOSITORY: `BASELINE_MIGRATORS` lives in DID-schema and raising it is a
%   deliberate act by whoever owns that repo, which is exactly what the ratchet
%   is for. Until it is raised, that gate is RED on this change, by design.
%
%   `time` and `channel` are already staged unminted by pyraview.m:370,414 under
%   the same names, so this adds no NEW vocabulary for those two -- only new
%   call sites, which is what the instrument counts.
%
%   RequireSession is TRUE: base.session_id is mustBeNonEmpty and v1_to_v2
%   quarantines the SOURCE when a body it produced fails. It removes nothing --
%   all bodies take the same session_id, so a sessionless document already fails;
%   the guard only stops the new body being the cause.

arguments
    preBody (1,1) struct
end

% READS RAW v1 (did2.convert.rawV1Classes; Decided by Jess Haley, 2026-10-26
% [migrators read raw v1]): the document exactly as NDI's writers wrote it
% (+ndi/+fun/+probe/+import/+jrclust/probe.m, +kilosort/probe.m,
% +kiasort/probe.m, +ndi/+app/spikesorter.m), with no universalRenames and no
% superclass migrator (none exists for `base` or `app`). Identity through
% jRawBody; the `app` block in either spelling (jSoftwareFromApp, checked by
% did2.convert.v1read.readApp). What universalRenames would have discarded
% carries the document as the renamed path did (carry-100). Every other v1
% field is accounted for (unreadFields): one this fold reads nowhere carries
% the document whole as v1. A carry is the untouched v1 source. Inverse:
% did2.convert.roundtrip.neuron_extracellular; testRawV1RoundTripSpike.
raw = preBody;
preBody = jRawBody(raw, 'neuron_extracellular');
collision = jResponseRenameCollisions(raw, cell(0, 3));
if ~isempty(collision)
    % carry-register: carry-100 (a rename-era clash: [rename clashes are malformed])
    did2.convert.reportNote('carried_as_v1', 'neuron_extracellular', char(did2.document.idOf(preBody)), ...
        ['[carry-100] malformed: outside the NDI template, unplaced: ' strjoin(collision, ', ')]);
    bodies = {raw};
    return;
end
unread = unreadFields(preBody);
% a field, block or edge outside the template ([fields outside the template
% are malformed], carry-100), or a template field whose value this fold
% cannot place, stated as `path (why)` (no register row yet)
isValue = contains(unread, ' (');
if jRawCarry('neuron_extracellular', raw, {}, unread(~isValue), 'carry-100', unread(isValue))
    bodies = {raw};
    return;
end

blk = getBlock(preBody, 'neuron_extracellular');

% ---- the two count fields are droppable only if they AGREE ------------------
% [restated values checked] (Jess Haley, 2026-10-26): `number_of_samples_per_channel`
% and `number_of_channels` stay unwritten because they restate the waveform's
% axis lengths; when one does not, the document is carried whole as v1 ([partly
% placed is carried as v1], Jess Haley, 2026-10-25). Until 2026-10-26 a
% disagreement raised did2:convert:neuronWaveformShapeMismatch (a quarantine).
w = getField(blk, 'mean_waveform');
% carryTag (set in both branches below): the carry register row this branch's carry cites
if isnumeric(w) && ~isempty(w) && ismatrix(w)
    carryTag = '[carry-018] ';
    unplaced = [checkRedundantCount(blk, 'number_of_samples_per_channel', ...
        size(w, 1), 'size(mean_waveform,1)'), ...
        checkRedundantCount(blk, 'number_of_channels', size(w, 2), ...
        'size(mean_waveform,2)')];
else
    % NO WAVEFORM: nothing to compare the counts with. They restate the
    % writer's own value for an empty waveform and are dropped only then:
    % 1 from the import writers, max(size(meanWf,k),1) (NDI-matlab
    % +ndi/+fun/+probe/+import/+kilosort/probe.m:551-552, +kiasort/probe.m:
    % 325-326, +jrclust/probe.m:309-310), 0 from +ndi/+app/spikesorter.m:252-253
    % (size(meanshape,k) of an empty mean shape), or absent / [] (the
    % template). Any other count states something nothing else does
    % ([lossless means round trip], Jess Haley, 2026-10-26): carried as v1.
    carryTag = '[carry-041] ';
    unplaced = [writerDefaultCount(blk, 'number_of_samples_per_channel'), ...
        writerDefaultCount(blk, 'number_of_channels')];
end
if ~isempty(unplaced)
    % carry-register: carry-018 (counts that differ from the waveform's axis
    % lengths); carry-041 (counts with no waveform that are not the writer's
    % default)
    did2.convert.reportNote('carried_as_v1', 'neuron_extracellular', ...
        char(baseField(preBody, 'id', '')), [carryTag 'unplaced: ' strjoin(unplaced, ', ')]);
    bodies = {raw};
    return;
end

% [neuron uses the sorted unit's cell] (Decided by Jess Haley, 2026-10-27): no
% entity is minted here; every statement is about the sorted unit's entity,
% the element this neuron names by `element_id` (its id preserved by
% migrators_j.element). The register row(s): carry-111, carry-113, carry-112.
neuronId = dependencyValue(preBody, 'element_id');
if isempty(neuronId)
    % carry-register: carry-111
    did2.convert.reportNote('carried_as_v1', 'neuron_extracellular', ...
        char(baseField(preBody, 'id', '')), ['[carry-111] needs_mapping: ' ...
        'no element_id, so no sorted-unit entity for its statements to be about ' ...
        '([neuron uses the sorted unit''s cell])']);
    bodies = {raw};
    return;
end
% [sample times equal within one rounding step] (Decided by Jess Haley,
% 2026-10-27): a waveform whose sample times start + step cannot reproduce to
% within eight rounding steps ([sample times within eight rounding steps]) is
% carried whole as v1, kind malformed
wst = getField(blk, 'waveform_sample_times');
if isnumeric(w) && ~isempty(w) && isnumeric(wst) && numel(wst) >= 2
    [timesRegular, ~, ~, worst] = regularTimebase(double(wst(:)));
    if ~timesRegular
        % carry-register: carry-113
        did2.convert.reportNote('carried_as_v1', 'neuron_extracellular', ...
            char(baseField(preBody, 'id', '')), sprintf(['[carry-113] malformed: ' ...
            'neuron_extracellular.waveform_sample_times are not start + step to ' ...
            'within eight rounding steps (worst miss %g rounding steps; [sample ' ...
            'times within eight rounding steps])'], worst));
        bodies = {raw};
        return;
    end
end

clusterIndex = getField(blk, 'cluster_index');

anchor = jSessionAnchor(preBody, 'during');
anchorId = did2.document.idOf(anchor);

bodies = {anchor};

% did-schema #73 review item 48 (V_eta_spatial_transcriptomics_plan.md,
% signed by the [spatial_transcriptomics_family] sign-off, 2026-09-29): every
% statement about the unit is COMPUTED from the spike sort, so each is a
% CALCULATION whose `input_id` names the sorting output -- `cluster_index` and
% `quality_label` with the `label` value kind, `quality_number` with `score`,
% `mean_waveform` with `voltage`. The unit entity and its derived_from
% relation are unchanged.
%
% THE INPUT. All four NDI writers set `spike_clusters_id` to the sorting
% output (origin/main: +ndi/+app/spikesorter.m:279 spike_clusters_doc;
% +ndi/+fun/+probe/+import/+kilosort/probe.m:562, +kiasort/probe.m:336 and
% +jrclust/probe.m:320 the *_clusters document). The kilosort / kiasort /
% jrclust sorter documents keep their ids as the `calculation + label` they
% migrate to (jSorterOutput, jrclust_clusters.m), so the edge carries over
% verbatim. EMPTY on all 21 documents of corpus 20211116, and then NO
% `input_id` is written: an empty edge validates clean and says nothing (the
% invented-empty-edge pattern). The spikesorter case points at a
% `spike_clusters` document, which pass 1 carries through unchanged for the
% NDI second pass (spike_clusters.m).
inputId = dependencyValue(preBody, 'spike_clusters_id');
inputOpt = {};
if ~isempty(inputId); inputOpt = {'InputIds', {inputId}}; end

% THE SOFTWARE: the `app` block's, with the run's OS and interpreter
% (operating_system_id / interpreter_id), as jCalculation and jSorterOutput do.
% Decided by Jess Haley, 2026-10-22 [sorter software]: "a sorted unit
% (`neuron_extracellular`) with no software record has no `software_id` (per
% [calculation-software-optional decided]), not an invented 'spike sorter'".
[software, swId, execEnv] = jSoftwareFromApp(preBody, 'RequireSession', true);
[runDocs, osId, interpreterId] = jRunEntities(preBody, execEnv);
calcOpt = [{'TimeReferenceIds', {anchorId}, 'OperatingSystemId', osId, ...
    'InterpreterId', interpreterId}, inputOpt];
if ~isempty(swId); calcOpt = [calcOpt, {'SoftwareId', swId}]; end
nCalc = 0;
% [every v1 id survives] (Decided by Jess Haley, 2026-10-27): the FIRST
% calculation emitted takes the v1 id -- the mean waveform when there is one
% (emitted first for that reason), else the cluster index, the quality label,
% the quality number, in that order. idOpt holds it until it is used.
idOpt = {'Id', char(baseField(preBody, 'id', ''))};

wcalc = meanWaveformCalculation(preBody, blk, neuronId, [calcOpt, idOpt]);
if ~isempty(wcalc)
    bodies{end+1} = wcalc;
    nCalc = nCalc + 1;
    idOpt = {};
end

% cluster_index: the sorter's own label for the unit, a NOMINAL number (item
% 48: "a cluster index is a nominal label, not a count"). A `label` value is a
% string even when it looks numeric (did-schema `label`.value.name). Its
% variable is AFO:AFR_0003339 "cluster identifier" (Decided by Jess Haley,
% 2026-10-27 [afo prefix registered], did-schema
% V_eta_go_forward_class_audit.md: the `afo` prefix is registered and its
% "cluster identifier" takes the place of the label 'spike sorter cluster
% index'; registry row in did-schema V_eta_term_registry.json).
if isnumeric(clusterIndex) && isscalar(clusterIndex) && isfinite(clusterIndex)
    bodies{end+1} = jStatement(preBody, 'calculation', neuronId, ...
        did2.convert.registeredTerm('AFO:AFR_0003339', 'cluster identifier'), ...
        struct(labelSlot(), sprintf('%d', round(double(clusterIndex)))), ...
        calcOpt{:}, idOpt{:}, 'ValueKind', 'label');
    nCalc = nCalc + 1;
    idOpt = {};
end

% quality_label: the human-readable twin of quality_number ('multi' /
% 'single' in the corpus), until now dropped.
qualityLabel = getField(blk, 'quality_label');
if (ischar(qualityLabel) || isstring(qualityLabel)) && ~isempty(strtrim(char(qualityLabel)))
    bodies{end+1} = jStatement(preBody, 'calculation', neuronId, ...
        unitIsolationQuality(), ...
        struct(labelSlot(), strtrim(char(qualityLabel))), ...
        calcOpt{:}, idOpt{:}, 'ValueKind', 'label');
    nCalc = nCalc + 1;
    idOpt = {};
end

quality = getField(blk, 'quality_number');
if isnumeric(quality) && isscalar(quality)
    qv = did2.build.composite('score', 'value', ...
        struct('score', double(quality), 'approximate', false));
    bodies{end+1} = jStatement(preBody, 'calculation', neuronId, ...
        unitIsolationQuality(), qv, calcOpt{:}, idOpt{:}, 'ValueKind', 'score');
    nCalc = nCalc + 1;
end

% [every v1 id survives]: no calculation, so no v2 document takes the v1 id;
% the neuron is carried whole as v1
if nCalc == 0
    % carry-register: carry-112
    did2.convert.reportNote('carried_as_v1', 'neuron_extracellular', ...
        char(baseField(preBody, 'id', '')), ['[carry-112] awaiting_home: no ' ...
        'calculation about the unit, so no v2 document takes its id ([every v1 ' ...
        'id survives])']);
    bodies = {raw};
    return;
end
% The software and run entities are emitted when a calculation names them.
bodies = [bodies, software, runDocs];
end

function obs = meanWaveformCalculation(preBody, blk, neuronId, calcOpt)
%MEANWAVEFORMCALCULATION The mean spike waveform as an inline calculation
%   (value kind voltage, #73 item 48) about the sorted unit, over a time key
%   and a channel key.
%
%   Returns [] when the source carries no waveform, and that is a REAL, EXPECTED
%   case rather than a defect: the writer sets both halves to empty together --
%   +ndi/+fun/+probe/+import/+kilosort/probe.m:543-545
%       else,
%           meanWf = [];
%           wst    = [];
%   -- when `waveform_source` is not 'templates'. An observation minted from
%   nothing would be a husk that validates clean, so nothing is minted.
obs = [];
w = getField(blk, 'mean_waveform');
t = getField(blk, 'waveform_sample_times');
if ~isnumeric(w) || isempty(w) || ~isnumeric(t) || isempty(t)
    return;
end
if ~ismatrix(w)
    error('did2:convert:neuronWaveformNotAMatrix', ...
        ['neuron_extracellular `mean_waveform` has %d dimensions. NDI declares ' ...
         'it (NumSamples x NumChannels) and all 21 documents in corpus ' ...
         '20211116 are 21x32; a higher-rank array cannot be described by the ' ...
         'two axes this fold emits. Refusing rather than mislabelling them.'], ...
        ndims(w));
end
nTime     = size(w, 1);
nChannels = size(w, 2);

% (the two count fields were checked against this shape on entry: a document
% whose counts disagree is carried whole as v1 before anything is built)

t = double(t(:));
if numel(t) ~= nTime
    error('did2:convert:neuronWaveformTimebaseMismatch', ...
        ['neuron_extracellular `waveform_sample_times` has %d entr(ies) but ' ...
         '`mean_waveform` has %d sample row(s). The writer assigns the two ' ...
         'together (kilosort/probe.m:547-548) and they match in 21 of 21 real ' ...
         'documents, so a disagreement means an unknown writer. The time axis ' ...
         'extent would have to be guessed; refusing instead.'], numel(t), nTime);
end

% ---- the time axis: regular ONLY IF this document's own vector says so ------
% The term is built ONCE, above the branch, rather than once per arm. Both arms
% describe the same axis, so two call sites would stage the same unminted term
% twice and count twice in DID-schema tools/check_empty_ontology_nodes.py -- the
% #70 backlog is the record of what still needs a CURIE, and inflating it with a
% duplicate makes it a worse record.
timeVariable = jOntologyTerm('', 'time');
[timeIsRegular, timeOrigin, timeSpacing] = regularTimebase(t);
if timeIsRegular
    timeAxis = jAxis(timeVariable, nTime, ...
        'source_unit', 's', ...
        'origin',      struct('value', timeOrigin,  'source_value', timeOrigin), ...
        'spacing',     struct('value', timeSpacing, 'source_value', timeSpacing));
else
    % Lossless fallback, and it is not dead code: regularity is a property of
    % the stored vector, and hartley_calc's lag axis is the standing example of
    % a vector that looks regular and is not reproducible from origin+spacing at
    % the ulp. `values` keeps the stored doubles exactly.
    timeAxis = jAxis(timeVariable, nTime, ...
        'source_unit', 's', ...
        'quantity',    struct('value', t, 'source_value', t));
end

% ---- the channel axis: a BARE dimension -------------------------------------
% The document records no channel identities -- `site2channelmap` and
% `probe_geometry` are where those live -- so the only thing it says about a
% channel is its position. That is the dimension's own (0-based) position, and
% a covariate that only repeats it (1..N here until 2026-10-22) is not written
% (Jess Haley 2026-10-22 [covariate rules named] 6.2a, and "yes" to 1..N).
% MATLAB's channel number is position + 1.
channelAxis = jAxis(jOntologyTerm('', 'channel'), nChannels);

% time and channel dimensions, each with its positions as a covariate along
% it (data_body AMENDMENT 6; the former `time` and `channel` keys)
[dims, covs] = jDimCov({timeAxis, channelAxis});
[datumType, sourceDatumType] = jDatumType(class(w));
% the samples carry no unit in v1, so the cells carry only what was written.
% [waveform unit gap once] (Decided by Jess Haley, 2026-11-03, did-schema
% did_v2_go_forward_class_audit.md): "a value with no stated unit is one gap
% in the migration report, however many samples it holds (v1 mean spike
% waveforms: one entry per waveform, not per sample)" -- the canonical
% `volts` it cannot have, listed once
gap = struct('field', did2.build.gapPath('voltage.value.volts', 'voltage'), 'reason', sprintf( ...
    'unit not stated: the mean waveform''s %d samples (%d x %d) carry no unit in v1', ...
    numel(w), nTime, nChannels));
% [spike unit quality and mean waveform terms] (Decided by Jess Haley,
% 2026-11-12): the variable is EMPTY:0000447 "spike waveform" and the
% average is the method, NCIT:C53319 Arithmetic Mean
obs = jStatement(preBody, 'calculation', neuronId, ...
    did2.convert.registeredTerm('EMPTY:0000447', 'spike waveform'), ...
    jQuantity('voltage', double(w(:))', '', 'approximate', false), ...
    'Method', did2.convert.registeredTerm('NCIT:C53319', 'Arithmetic Mean'), ...
    'Dimensions', dims, 'Covariates', covs, ...
    'DatumType', datumType, 'SourceDatumType', sourceDatumType, ...
    calcOpt{:}, 'ValueKind', 'voltage', 'Gaps', gap);
did2.convert.reportNote('gap', 'neuron_extracellular', ...
    char(baseField(preBody, 'id', '')), gap.field);
end

function t = unitIsolationQuality()
% [spike unit quality and mean waveform terms] (Decided by Jess Haley,
% 2026-11-12): the sort quality's variable, label and number alike
t = did2.convert.registeredTerm('EMPTY:0000446', 'unit isolation quality');
end

function why = writerDefaultCount(blk, name)
%WRITERDEFAULTCOUNT {} when a count beside NO waveform is what the writers
%   write for an empty one (absent, [], 0 or 1), else a one-element cell.
why = {};
v = getField(blk, name);
if isempty(v)
    return;
end
if ~isnumeric(v) || ~isscalar(v) || ~any(double(v) == [0 1])
    why = {sprintf('neuron_extracellular.%s (no waveform to restate it)', name)};
end
end

function why = checkRedundantCount(blk, name, derived, derivedFrom)
%CHECKREDUNDANTCOUNT {} when the count may be dropped, else a one-element cell
%   naming why not. ABSENT or empty is nothing to check. A value that is not
%   one finite number, or one that disagrees with the shape, is NOT restated by
%   the waveform, so dropping it would lose it ([restated values checked], Jess
%   Haley, 2026-10-26): the caller carries the document whole as v1.
why = {};
v = getField(blk, name);
if isempty(v)
    return;
end
if ~isnumeric(v) || ~isscalar(v) || ~isfinite(v)
    why = {sprintf('neuron_extracellular.%s (not one finite number)', name)};
elseif double(v) ~= derived
    why = {sprintf('neuron_extracellular.%s %g (differs from %s %d)', ...
        name, double(v), derivedFrom, derived)};
end
end

function [isRegular, origin, spacing, worst] = regularTimebase(t)
%REGULARTIMEBASE Is this stored vector reproducible from a start and a step?
%   DERIVED PER DOCUMENT, never assumed. Corpus 20211116 has ONE distinct time
%   vector across all 21 documents -- 21 entries, one distinct diff (5e-05),
%   origin -0.00025 s, spacing 5e-05 s (20 kHz) -- and the reconstruction error
%   is 1.08e-19.
%
%   [sample times equal within one rounding step] (Decided by Jess Haley,
%   2026-10-27, did-schema V_eta_go_forward_class_audit.md: "store nothing
%   extra. The round trip counts two sample times as equal when they differ by
%   no more than one rounding step"; the check behind it: "one rounding step of
%   a double at 0.0005-0.0016 s is 1.1e-19 to 2.2e-19"). ONE ROUNDING STEP is
%   one ulp of the vector's largest-magnitude time, eps(max(abs(t))): the scale
%   of the values in that check. (One ulp of EACH value would refuse nearly
%   every real vector: a time at or next to zero has a far smaller ulp than the
%   rounding of start + step * k, which happens at the span's scale.) WORST is
%   the largest miss in those steps. did2.convert.roundtrip.neuron_extracellular
%   compares with the same rule.
%
%   `spacing` is taken as the total span over (n-1) rather than as diff(t)(1):
%   the endpoint form is what a reader reconstructing the axis will use, so it
%   is the one whose error should be bounded.
n = numel(t);
origin  = t(1);
spacing = 0;
isRegular = false;
worst = 0;
if n < 2
    % A single sample has no step. `regular` would have to invent one, so the
    % coordinate is stored instead.
    return;
end
spacing = (t(end) - t(1)) / (n - 1);
model = origin + spacing * (0:(n - 1))';
step = eps(max(abs(t)));
worst = max(abs(model - t)) / step;
% [sample times within eight rounding steps] (Decided by Jess Haley,
% 2026-10-27): "every time differs by at most 8 ulps of the largest absolute
% time"; it amends the one step of [sample times equal within one rounding
% step], which left about a third of simulated Kilosort windows missing by 2-4
isRegular = worst <= 8;
end

% ===================== every field accounted for ===========================

function c = unreadFields(preBody)
%UNREADFIELDS The v1 fields this fold reads nowhere that hold a value: a
%   top-level block other than the five NDI's template declares; a
%   neuron_extracellular field other than its seven; an `app` field outside
%   NDI's app.json; a depends_on edge other than element_id (or subject_id,
%   read when there is no element_id) and spike_clusters_id. A cluster index
%   that is not a whole number is unplaced too: the unit's name and its label
%   calculation state it rounded.
c = {};
known = {'document_class', 'depends_on', 'base', 'app', 'neuron_extracellular'};
top = fieldnames(preBody);
for k = 1:numel(top)
    if ~any(strcmp(top{k}, known)) && ~isEmptyValue(preBody.(top{k}))
        c{end+1} = top{k}; %#ok<AGROW>
    end
end
blk = getBlock(preBody, 'neuron_extracellular');
read = {'number_of_samples_per_channel', 'number_of_channels', 'mean_waveform', ...
    'waveform_sample_times', 'cluster_index', 'quality_number', 'quality_label'};
fns = fieldnames(blk);
for k = 1:numel(fns)
    if ~any(strcmp(fns{k}, read)) && ~isEmptyValue(blk.(fns{k}))
        c{end+1} = ['neuron_extracellular.' fns{k}]; %#ok<AGROW>
    end
end
w = getField(blk, 'mean_waveform');
t = getField(blk, 'waveform_sample_times');
hasW = isnumeric(w) && ~isempty(w);
hasT = isnumeric(t) && ~isempty(t);
if ~isempty(w) && ~(isnumeric(w) && ismatrix(w))
    c{end+1} = 'neuron_extracellular.mean_waveform (not a numeric matrix)';
elseif hasW && ~hasT
    c{end+1} = 'neuron_extracellular.mean_waveform (no waveform_sample_times to place it on)';
end
if ~isempty(t) && ~isnumeric(t)
    c{end+1} = 'neuron_extracellular.waveform_sample_times (not numeric)';
elseif hasT && ~hasW
    c{end+1} = 'neuron_extracellular.waveform_sample_times (no mean_waveform to place them on)';
end
ci = getField(blk, 'cluster_index');
if ~isempty(ci) && (~isnumeric(ci) || ~isscalar(ci) || ~isfinite(ci) || ci ~= round(ci))
    c{end+1} = 'neuron_extracellular.cluster_index (not one whole number)';
end
qn = getField(blk, 'quality_number');
if ~isempty(qn) && ~(isnumeric(qn) && isscalar(qn))
    c{end+1} = 'neuron_extracellular.quality_number (not one number)';
end
ql = getField(blk, 'quality_label');
if ~isempty(ql) && ~(ischar(ql) || (isstring(ql) && isscalar(ql)))
    c{end+1} = 'neuron_extracellular.quality_label (not text)';
elseif ~isempty(ql) && ~strcmp(strtrim(char(ql)), char(ql))
    c{end+1} = 'neuron_extracellular.quality_label (surrounding spaces)';
end
a = did2.convert.v1read.readApp(preBody);
ex = fieldnames(a.extra);
for k = 1:numel(ex)
    if ~isEmptyValue(a.extra.(ex{k}))
        c{end+1} = ['app.' ex{k}]; %#ok<AGROW>
    end
end
deps = did2.convert.v1read.readDependsOn(preBody);
for k = 1:numel(deps)
    nm = deps(k).name;
    if isempty(deps(k).document_id) || any(strcmp(nm, {'element_id', 'spike_clusters_id'})) ...
            || (strcmp(nm, 'subject_id') && isempty(dependencyValue(preBody, 'element_id')))
        continue;
    end
    c{end+1} = ['depends_on ' nm]; %#ok<AGROW>
end
end

function tf = isEmptyValue(v)
if isstruct(v)
    tf = true;
    for k = 1:numel(v)
        fns = fieldnames(v(k));
        for j = 1:numel(fns)
            if ~isEmptyValue(v(k).(fns{j}))
                tf = false;
                return;
            end
        end
    end
elseif isstring(v)
    tf = isempty(v) || all(strlength(v) == 0);
else
    tf = isempty(v);
end
end

% ===================== small helpers =======================================

function t = otTerm(node, name)
t = struct('node', char(node), 'name', char(name));
end

function b = getBlock(bodyStruct, name)
b = struct();
if isfield(bodyStruct, name) && isstruct(bodyStruct.(name)); b = bodyStruct.(name); end
end

function v = getField(block, name)
v = [];
if isfield(block, name); v = block.(name); end
end

function s = firstNonEmpty(varargin)
s = '';
for k = 1:numel(varargin)
    if ~isempty(varargin{k}); s = varargin{k}; return; end
end
end

function v = dependencyValue(bodyStruct, name)
v = '';
if isfield(bodyStruct, 'depends_on') && isstruct(bodyStruct.depends_on)
    for k = 1:numel(bodyStruct.depends_on)
        d = bodyStruct.depends_on(k);
        if isfield(d, 'name') && strcmp(d.name, name)
            if isfield(d, 'value') && ~isempty(d.value)
                v = char(d.value);
            elseif isfield(d, 'document_id') && ~isempty(d.document_id)
                v = char(d.document_id);
            end
            return;
        end
    end
end
end

function v = baseField(bodyStruct, name, default)
if strcmp(name, 'id') && ~isempty(did2.document.idOf(bodyStruct))
    v = did2.document.idOf(bodyStruct);   % either layout: `id` flat, `base.id` nested
    return;
end
v = default;
if isfield(bodyStruct, 'base') && isstruct(bodyStruct.base) ...
        && isfield(bodyStruct.base, name) && ~isempty(bodyStruct.base.(name))
    v = bodyStruct.base.(name);
end
end

function name = labelSlot()
%LABELSLOT The field a `label` cell writes its text in: `name` before
%   [three renames finished] (Decided by Jess Haley, 2026-12-28, did-schema
%   did_v2_go_forward_class_audit.md: label.name -> label.label), `label`
%   after; the one the loaded schema declares (did2.schema.slotName).
name = did2.schema.slotName('label', 'name', did2.build.cellSlotNames('label'));
end
