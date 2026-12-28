function bodies = hartley_calc(preBody)
%HARTLEY_CALC Brainstorm-J migrator: the ndi.calc.vis.hartley reverse-correlation
%   OUTPUT document -> the named calculator class `receptive_field_calculation`,
%   id- and depends_on-PRESERVED, plus the response volume in TWO `sampled_body`
%   documents (one per plane) and the windowed spike train as a THIRD,
%   input-side body. (The `receptive_field` value kind this once paired with
%   is retired into `receptive_field_calculation`: [receptive field value
%   retires], Jess Haley, 2026-12-11, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md.)
%
%   Routed from did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%
%   STATUS: written 2026-08-17 in a container with neither MATLAB nor Octave;
%   it has been executed by CI since. What runs it: the did2.unittest suite
%   (test-code.yml, test-migrators-quick.yml), in particular
%   tests/+did2/+unittest/testMigratorsJHartleyCalc.m (45 tests, all passed in
%   DID-matlab run 49735395129 on V2 930add40) and the hartley cases in
%   testMigratorsJ.m; and the corpus 20211116 run (test-corpus.yml), which
%   folds its 210 `hartley_calc` documents (run 49746835059 on 930add40: 420
%   `sampled_body` documents carrying `hartley_results.ngrid`, two per source).
%
%   ---------------------------------------------------------------------
%   THE SIGNED MODEL
%   ---------------------------------------------------------------------
%   DID-schema schemas/V_eta_ngrid_family_findings.md,
%   TEAM-SIGN-OFF [receptive field fold] + TEAM-SIGN-OFF [receptive field
%   naming], jess@walthamdatascience.com / 2026-08-17, verbatim in the parts
%   this file implements:
%
%     "A `hartley_calc` document migrates 1->1, id- and deps-PRESERVED, into a
%      `receptive_field_calculation` leaf (= `subject_calculation` (pre-#88) +
%      `receptive_field`), with the payload in TWO `sampled_body` documents --
%      one for the STA plane, one for the p-value plane, because the writer
%      itself gives the length-2 dimension no coordinates (436 coordinate
%      values against a data_dim summing to 438). `ngrid.coordinates` folds
%      into `axes[].values` [...] `reverse_correlation.method` becomes a bound
%      term on the composite, NOT part of the class name. [...] `spiketimes` is
%      carried as CALCULATION INPUT with `derived_from` the neuron, not as
%      archival data; `stimulus_properties` is checked for equality against the
%      presentation's generator spec and dropped only when equal, refused and
%      reported when not."
%
%   WHAT THAT SIGNATURE EXPLICITLY DOES NOT COVER, and this file does not
%   touch: retiring the `ngrid` class (gated on BOTH consumers -- `ontology_image`
%   still consumes it), vintage B's raster home, and the unenforced-dependency
%   gap (already closed elsewhere: `RequiredDependencies` is ARMED BY DEFAULT).
%
%   ---------------------------------------------------------------------
%   THE SOURCE, MEASURED -- 210 REAL DOCUMENTS, NOT A TEMPLATE
%   ---------------------------------------------------------------------
%   Corpus 20211116, read directly off the unpacked corpus with python3. Every
%   claim this migrator relies on was checked against all 210, and the
%   denominator is stated first:
%
%     DENOMINATOR: 1220 json file(s) in the corpus; 210 of class `hartley_calc`
%       210  data_dim=[200, 200, 36, 2]        (one shape, no variation)
%       210  data_type='double'   data_size=8
%       210  len(coordinates)=436              (data_dim sums to 438)
%       210  method='Hartley'                  dimension_labels=''
%       210  len(T)=36 len(T_coords)=36 len(X_coords)=200 len(Y_coords)=200
%       210  T == reconstruction_properties.T_coords
%       210  coords segmented [36,200,200] == (T_coords, X_coords, Y_coords)
%       210  X_coords == 1..200      Y_coords == 1..200
%       210  dep names=['element_id', 'stimulus_presentation_id'], BOTH non-empty
%       210  files=['hartley_results.ngrid']
%       210  top blocks = app, base, depends_on, document_class, files,
%            hartley_calc, hartley_reverse_correlation, ngrid, reverse_correlation
%       len(frameTimes)=3360 in all 210; len(spiketimes) takes 194 distinct
%       values (4 .. 13379), i.e. it is genuinely per-document
%       21 distinct element_id x 10 distinct stimulus_presentation_id = 210
%
%   THE COORDINATE ORDER IS NOT THE data_dim ORDER, and that is the single
%   fact this fold turns on. `data_dim` is [200 200 36 2]; the stored
%   `coordinates` vector is [T(36); X(200); Y(200)]. The segmentation
%   [36,200,200] is the ONLY subset of the dims summing to 436 (438 - 2), so
%   the length-2 dimension has no coordinates -- which is the writer saying, in
%   the data, that it is not a coordinate axis. That is why two bodies and not
%   a length-2 axis.
%
%   BECAUSE THE ORDER IS THE WRITER'S AND NOT `mat2ngrid`'s, THIS MIGRATOR
%   SEGMENTS THE VECTOR ITSELF and hands jNgridBody the per-axis vectors, which
%   VERIFIES that they re-concatenate to the stored vector exactly. A caller
%   that guessed the order would silently mislabel two axes; jNgridBody refuses
%   rather than accept an unverifiable segmentation. See its header.
%
%   THE LAG AXIS IS CARRIED AS `values`, NOT AS origin+spacing, AND THAT IS A
%   LOSSLESSNESS RESULT RATHER THAN A PREFERENCE. T looks like
%   -0.1 : 0.01 : 0.25, and it is not:
%
%     DENOMINATOR: 210 hartley_calc document(s); 1 distinct T vector
%     T reproducible EXACTLY by origin -0.1 + k*0.01 :   0 of 210
%     6 of the 36 entries differ at the ulp (T(25) = 0.14 vs 0.13999999999999999)
%
%   So a regular axis would re-derive different doubles from the ones stored.
%   `values` keeps them. The two 200-axes ARE the default index vector
%   (verified 1..200 in 210/210), so they stay regular with origin 1 / spacing 1
%   and carry no `values` -- nothing is lost, because `n` restates them.
%
%   THE TWO 200-AXES ARE Y-Coordinate (ROWS) AND X-Coordinate (COLUMNS), read
%   from the writer's code, not from the document ([term picks batch 1] (3),
%   Decided by Jess Haley, 2026-11-03; the evidence is at planeAxes). Until
%   then they were `axis_1`, `axis_2`: nothing IN the document tells X from Y
%   (identical index vectors, `dimension_labels` '' in 210 of 210). The lag
%   axis is AFO:AFR_0001625 "delay" (batch 2, 2026-11-03), on positive
%   evidence: its coordinates equal `hartley_calc.input_parameters.T`, the
%   reverse-correlation lag vector, in 210 of 210.
%
%   TWO STATEMENTS, ONE PER PLANE ([hartley planes are two statements], Decided
%   by Jess Haley, 2026-11-03): the spike-triggered average (the source id) and
%   the null cumulative probability (a new id, did2.convert.mintId), each the
%   owner of its plane body, with no "represented quantity" condition (the
%   second is built by the same fold and shares the first's edges). Their
%   variables are the terms of [hartley plane terms] (Decided by Jess Haley,
%   2026-11-18): wikidata:Q7577165 "spike-triggered average" and EMPTY:0000448
%   "null cumulative probability" (planeVariables; plain labels until then).
%
%   THE HARTLEY NUMBERS ARE DATA ([hartley numbers stored, copies not], Decided
%   by Jess Haley, 2026-11-03): S, KXV, KYV, ORDER as covariates of one body,
%   dimension EMPTY:0000260 "frame", owned by the spike-triggered average
%   (hartleyNumbersBody); the four covariates' variables are the terms of
%   [hartley column terms] (Decided by Jess Haley, 2026-11-19): S EMPTY:0000449
%   "contrast polarity", KXV EMPTY:0000450 "horizontal spatial frequency
%   component", KYV EMPTY:0000451 "vertical spatial frequency component",
%   ORDER NCIT:C25390 "Index" (hartleyNumberColumns). `T` is not written when it is an exact copy of the
%   delay axis (batch 2). The same decision says the frame times and the spike
%   times are not stored and the round trip rebuilds them; on the corpora the
%   round trip has no document to rebuild them from (the presentation's timing
%   is in presentation_time.bin, the spikes in the element's .vhsb), so that
%   part is NOT built here and they are still stored as before (a question for
%   the team).
%
%   ---------------------------------------------------------------------
%   BLOCK-BY-BLOCK, AND WHERE EACH FIELD LANDS
%   ---------------------------------------------------------------------
%   Field names are the POST-`universalRenames` spellings. That pass
%   snake_cases block keys and the field names ONE level inside each block, and
%   nothing deeper (universalRenames.m snakeCasePropertyBlocks /
%   snakeCaseBlockFields). So `frameTimes` arrives as `frame_times` while
%   `T_coords`, `K_max`, `KXV` and friends -- all two levels down -- arrive
%   VERBATIM. Both spellings are accepted for the one block-level field that
%   moves, per the standing rule in DID-schema CLAUDE.md.
%
%     ngrid.data_dim            -> one axis entry per dimension, per PLANE
%     ngrid.coordinates         -> axes[].quantity (the lag axis) / dropped as
%                                  redundant (the two index axes)
%     ngrid.data_type 'double'  -> value.data_type 'float64' on the leaf
%                                  + source_data_type 'double' (jDatumType)
%     ngrid.data_size 8         -> DROPPED. Bytes-per-element restates the
%                                  dtype; it is derivable, unlike coordinates.
%     reverse_correlation.method 'Hartley'
%                               -> NOT CARRIED on did-schema #88. #73 item 57
%                                  moved the method off the composite onto the
%                                  statement, whose `interaction.method.term` is
%                                  the calculator, 'ndi.calc.vis.hartley'
%                                  (jCalculation). Still NOT in the class name
%                                  (T11: the name must not read as how it was
%                                  made).
%     reverse_correlation.dimension_labels ''
%                               -> DROPPED ONLY WHEN EMPTY (empty in 210 of
%                                  210); otherwise the document is carried
%                                  whole as v1 ([hartley leftovers checked],
%                                  Jess Haley, 2026-10-26).
%     hartley_calc.input_parameters {T, X_sample, Y_sample}
%                               -> interaction.method.parameters, via
%                                  jCalculation's shared reader.
%     hartley_reverse_correlation.reconstruction_properties.{T,X,Y}_coords
%                               -> the axis segmentation (above). They are the
%                                  un-concatenated form of `ngrid.coordinates`;
%                                  carrying both would be the drift T14 exists
%                                  to prevent, so they land ONCE, on axes[].
%     hartley_reverse_correlation.spiketimes
%                               -> a THIRD sampled_body, INPUT side, with
%                                  `derived_from_1` -> the neuron. See below.
%     hartley_reverse_correlation.stimulus_properties
%                               -> DROPPED, GUARDED. See below.
%     hartley_reverse_correlation.frame_times
%                               -> method_parameters.stimulus_sequence. See below.
%     hartley_reverse_correlation.hartley_numbers
%                               -> a `frame` body (hartleyNumbersBody)
%     app                       -> a `software` entity + execution_environment
%                                  (jSoftwareFromApp, the R1 model).
%     base.id                   -> PRESERVED on the leaf. depends_on carried.
%
%   ---------------------------------------------------------------------
%   `spiketimes`: WHY A BODY, AND WHY ON THE CALCULATION
%   ---------------------------------------------------------------------
%   The signature diverges from finding F6 deliberately and says why: F6 read
%   these as "primary archival data on the neuron-subject" under the ensemble
%   model, and the team decided otherwise, on the data --
%   `neuron_extracellular` carries no spike train at all, and these spike times
%   are WINDOWED to one presentation (210 sets over 21 neurons x 10
%   presentations, reproduced in the census above). "Filing a windowed subset
%   as archival would make a partial train indistinguishable from a complete
%   one."
%
%   So the body's `statement` edge points at the CALCULATION, and a
%   `derived_from_1` edge points at the neuron the times came from. The event
%   times are the axis COORDINATES of a one-axis irregular body -- the same
%   idiom the signed model uses for `frameTimes` ("the irregular time axis")
%   -- because a `sampled_body` has no inline value slot and there are no bytes
%   to attach for this block.
%
%   `derived_from_1` IS NOT DECLARED ON `data_body`, WHICH DECLARES ONLY
%   `statement` (required) AND `filter_id`. An undeclared edge is TOLERATED:
%   +did2/+schema/cache.m allows `depends_on` as a whole (`allowedTop`, :898)
%   and only checks that DECLARED-required edges are non-empty (:910-928).
%   It resolves in the reference sweep because element ids are PRESERVED by
%   +migrators_j/element.m. Whether `data_body` should DECLARE the edge is a
%   team question and is reported as one; it is not decided here.
%
%   ---------------------------------------------------------------------
%   `stimulus_properties`: THE GUARD
%   ---------------------------------------------------------------------
%   The signature says: checked for equality against the presentation's
%   generator spec, dropped only when equal, REFUSED AND REPORTED when not
%   (2026-08-17; "refused" is now "carried whole as v1", below).
%
%   THE EQUALITY CHECK IS DONE HERE (2026-10-26). A migrator is called with
%   one body and cannot follow `stimulus_presentation_id`, so v1_to_v2 indexes
%   the generator settings of every presentation in its batch first
%   (did2.convert.stimulusPresentationSpecs), and this migrator compares each
%   of the eight values against them. [hartley leftovers checked] (Jess Haley,
%   2026-10-26): the block is left unwritten only when every value equals the
%   presentation's; when one differs, a key is outside the eight, the edge is
%   empty, or the presentation is not in the batch, the document is CARRIED
%   WHOLE AS V1 with a `carried_as_v1` note. Before, the key-only check here
%   raised `did2:convert:hartleyStimulusPropertiesUnverifiable` (a quarantine)
%   and the values were compared only by did2.validate.sourceCensus, which
%   reports and still does.
%
%   THE EIGHT KEYS AND THEIR PRESENTATION COUNTERPARTS, measured over all 210
%   documents joined to their referenced presentation (10 presentations, all
%   resolved):
%
%     DENOMINATOR: 210 hartley_calc doc(s) x their referenced presentation
%       210  M == M            210  L_max == L_absmax   210  K_max == K_absmax
%       210  sf_max == sfmax   210  fps == fps          210  rect == rect
%       210  color_high == chromhigh                    210  color_low == chromlow
%       210  ALL 8 EQUAL: True
%
%   THAT IS A MEASUREMENT, NOT A LICENCE. It is one corpus, and the corpora are
%   a sample; that is exactly why the guard below compares the VALUES per
%   document rather than trusting the number.
%
%   ---------------------------------------------------------------------
%   `frame_times` + `hartley_numbers`: PARKED, AND SAID OUT LOUD
%   ---------------------------------------------------------------------
%   The signature sends `frameTimes` to "the irregular time axis of the
%   per-presentation `timed_sequence`", and says NOTHING about
%   `hartley_numbers` (S / KXV / KYV / ORDER, four parallel 3360-vectors that
%   name which basis function was shown on each frame). They are one table:
%   frame k showed stimulus (S, KXV, KYV, ORDER)(k) at time frame_times(k), and
%   3360 == 3360 in 210 of 210.
%
%   NEITHER CAN BE BUILT HERE. `timed_sequence` WAS DECLARED ABSTRACT
%   (schemas/V_eta/draft/timed_sequence.json, replaced by `item` in did-schema
%   c12d778, 2026-10-04; this paragraph predates that) and +did2/+schema/cache.m raises
%   `did2:validation:abstractInstantiation` for any document naming an abstract
%   class, so the destination cannot be instantiated at all; it belongs to the
%   stimulus model (#31), which is out of this signature's scope.
%
%   THEY ARE THEREFORE CARRIED, NOT DROPPED, in the method parameters
%   (`interaction.method.parameters` on did-schema #88, entries named
%   `stimulus sequence.<field>`; `subject_interaction.method_parameters
%   .stimulus_sequence` before). That field is
%   declared free-form and its documentation is "the calculator input_parameters
%   that produced it [...] Retaining it keeps the computation reproducible" --
%   and these two blocks ARE the reverse-correlation's regressors, i.e. exactly
%   what makes it reproducible. It is a HOLDING SLOT, not a model decision:
%   when #31 lands, the sequence moves to the `timed_sequence` (now `item`) and this key
%   goes. Dropping them instead would be a silent loss of 5 x 3360 real values
%   per document, which is the failure this repository's whole error history is
%   made of. Reported as a team question.
%
%   See also: did2.convert.migrators_j.private.jCalculation,
%             did2.convert.migrators_j.private.jNgridBody,
%             did2.convert.migrators_j.ontology_image,
%             did2.validate.sourceCensus

arguments
    preBody (1,1) struct
end

% READS RAW v1 (did2.convert.rawV1Classes; Decided by Jess Haley, 2026-10-26
% [migrators read raw v1]): v1_to_v2 hands this migrator the document exactly
% as v1 wrote it, with no universalRenames and no superclass migrator. The one
% superclass migrator the renamed path ran for it, +v1read/ngridBlock.m
% (a guard against a reshaped `ngrid` block; it changes nothing), is called
% here on the raw block ([early migration pieces fixed] (1)); it stays for
% ontology_image, which calls it on its raw block too. Identity through jRawBody; the `app`
% block in either spelling (did2.convert.v1read.readApp); `frameTimes` as v1
% writes it (or `frame_times`, the renamed spelling). Every v1 field is
% accounted for: a field this fold reads nowhere carries the document whole as
% v1 (unreadFields below and jCalculation 'AccountForEveryField': carry-100
% for a field outside the NDI template, carry-056 for a template field with no
% home, [tuning stray fields are malformed]).
% A carry is the untouched v1 source. did2.convert.roundtrip.hartley_calc
% rebuilds the v1 document; testRawV1RoundTripSpike compares the two on the
% writer's own output (NDIcalc-vis-matlab mock/hartley/mock.1.json).
body = jRawBody(preBody, 'hartley_calc');
collision = jResponseRenameCollisions(preBody, cell(0, 3));
if ~isempty(collision)
    % what universalRenames would have discarded (a depends_on version or
    % second id, an ndi_document beside base, two differing app spellings):
    % the renamed path carried such a document before any migrator ran, and so
    % does this one ([renames carry is temporary])
    % carry-register: carry-100 (a rename-era clash: [rename clashes are malformed])
    did2.convert.reportNote('carried_as_v1', 'hartley_calc', char(did2.document.idOf(body)), ...
        ['[carry-100] malformed: outside the NDI template, unplaced: ' strjoin(collision, ', ')]);
    bodies = {preBody};
    return;
end
body = did2.convert.v1read.ngridBlock(body);
bodies = fold(body);
if isscalar(bodies) && isequaln(bodies{1}, body)
    bodies = {preBody};   % a carry (or a passthrough) is the untouched v1 source
end
end

function bodies = fold(preBody)
%FOLD The fold itself, on the identity-normalised raw body (jRawBody).

% `receptive_field.value` declared no sub-fields (the volume is on the plane
% bodies, #73 audit 2 D11; the `receptive_field` value kind has since retired
% into `receptive_field_calculation`, [receptive field value retires]). Until 2026-10-21 it was also REQUIRED, so no
% document could satisfy it and this fold passed through (corpus run
% 39550766416 quarantined all 210 of 20211116's documents before that guard).
% did-schema data_body AMENDMENT 5 (rule `value_inline_or_body`, Jess Haley,
% signed 2026-10-21) replaced the required value: a receptive field is
% `data_body: true` with an empty `value`, so the signed fold runs.

% The eight keys the referenced stimulus_presentation's generator spec
% supplies, and therefore the eight this document may drop. Named here, once,
% because the guard and the census must agree on the SAME list -- two lists
% that drift apart is how a check comes to pass while checking nothing.
% Measured against the real presentations: hartley key -> presentation key.
%   M -> M, L_max -> L_absmax, K_max -> K_absmax, sf_max -> sfmax, fps -> fps,
%   color_high -> chromhigh, color_low -> chromlow, rect -> rect
STIMULUS_PROPERTY_KEYS = { ...
    'M',          'M'; ...
    'L_max',      'L_absmax'; ...
    'K_max',      'K_absmax'; ...
    'sf_max',     'sfmax'; ...
    'fps',        'fps'; ...
    'color_high', 'chromhigh'; ...
    'color_low',  'chromlow'; ...
    'rect',       'rect'};

rc  = blockOf(preBody, 'reverse_correlation');
hrc = blockOf(preBody, 'hartley_reverse_correlation');

% ---- GUARD 1: the ngrid block must be here ---------------------------------
% Without it there is no response volume, and a receptive_field with
% `storage_mode: body` and no body is a husk that validates clean -- the
% 4,563-document image_stack lesson.
if ~isfield(preBody, 'ngrid') || ~isstruct(preBody.ngrid)
    error('did2:convert:hartleyNgridBlockMissing', ...
        ['hartley_calc "%s" carries no `ngrid` block, so there is no response ' ...
         'volume to fold. NDIcalc-vis builds the document with `ngrid` as one ' ...
         'of its four blocks (V_eta_ngrid_family_findings.md F1), and all 210 ' ...
         'documents in corpus 20211116 carry it. Refusing rather than emitting ' ...
         'a receptive_field whose value lives nowhere.'], sourceId(preBody));
end

% ---- GUARD 2: stimulus_properties may only be dropped when it is redundant --
% [hartley leftovers checked] (Jess Haley, 2026-10-26): `stimulus_properties`
% is left unwritten only when its VALUES equal the referenced presentation's
% generator settings, and `dimension_labels` only when empty, as TEAM-SIGN-OFF
% [receptive field fold] says ("dropped only when equal"); otherwise the
% document is carried whole as v1 ([partly placed is carried as v1], Jess
% Haley, 2026-10-25). This replaces the key-only check, which quarantined.
presentationId = firstDepValue(preBody, {'stimulus_presentation_id'});
unplaced = stimulusPropertiesNotDroppable(hrc, presentationId, ...
    STIMULUS_PROPERTY_KEYS);
if isfield(rc, 'dimension_labels') && ~isEmptyValue(rc.dimension_labels)
    unplaced{end+1} = '[carry-015] reverse_correlation.dimension_labels (not empty)';
end
if ~isempty(unplaced)
    % carry-register: carry-014 carry-015 carry-040 (the items above; carry-040
    % for stimulus_properties that could not be compared)
    did2.convert.reportNote('carried_as_v1', 'hartley_calc', sourceId(preBody), ...
        ['unplaced: ' strjoin(unplaced, ', ')]);
    bodies = {preBody};
    return;
end

% ---- the axis segmentation, VERIFIED against the stored vector -------------
% One vector per data_dim entry of ONE PLANE, in data_dim order. jNgridBody
% checks that these re-concatenate (in some order) to `ngrid.coordinates`
% exactly, so a wrong assignment here fails loudly instead of mislabelling.
[planeDim, axisCoords, axisLabels] = planeAxes(preBody, hrc);

% ---- the leaf, via the shared calculator fold ------------------------------
% jCalculation owns everything that makes a calculator fold a calculator:
% base.id PRESERVED (so inbound refs resolve -- the 11,448-orphan lesson),
% element_id -> subject_id, the session anchor + its time_reference_1 edge,
% input_parameters -> method_parameters, and app -> a software entity.
% `valueOverride` is the documented hook for a composite whose value is
% RESHAPED rather than carried verbatim; the RF value is descriptors only,
% because the payload is body-backed.
% did-schema #88: the bodies are built first (the leaf's id is the preserved
% source id, so they can name their owner), then the leaf, carrying the
% bodies' data type, `data_body` true, the stimulus sequence among its method
% parameters, and the presentation among its inputs.
leafId = char(did2.document.idOf(preBody));
% [hartley planes are two statements] (Decided by Jess Haley, 2026-11-03): the
% second plane's statement is a new document, its id derived from the source
% (did2.convert.mintId), so two runs give the same id
pValueId = did2.convert.mintId('receptive_field_calculation null cumulative probability');
[planeBodies, datumType, sourceDatumType] = planeSampledBodies(preBody, ...
    {leafId, pValueId}, planeDim, axisCoords, axisLabels);
extra = [];
sequence = stimulusSequence(hrc);
if ~isempty(fieldnames(sequence))
    extra = jParameterList(struct('stimulus_sequence', sequence), '', @sequenceParameterName);
end
% [hartley numbers stored, copies not] (Decided by Jess Haley, 2026-11-03): the
% per-frame hartley numbers are data, one row per frame, not method parameters
[numbersBody, numbersUnplaced] = hartleyNumbersBody(preBody, hrc, leafId);
% batch 2 (Jess Haley, 2026-11-03: "Ok"): the setting `T` is not written when it
% is an exact copy of the delay axis (T_coords); the round trip writes it back
% from that axis. A T that differs is kept as a method parameter.
calcBody = withoutRestatedLagSetting(preBody, hrc);
inputs = {};
if ~isempty(presentationId)
    inputs = {presentationId};
end
% reverse_correlation.method 'Hartley' is implied: placed, not dropped
% ([hartley method implied], Jess Haley, 2026-10-25, did-schema
% V_eta_go_forward_class_audit.md; earlier 2026-10-21, "a"). It was implied
% by the method term ndi.calc.vis.hartley; since [data analysis is the general
% method] (Jess Haley, 2026-10-30) the method term is EDAM:operation_2945 "Data
% analysis" (jCalculation) and the calculator ndi.calc.vis.hartley is the
% software, so Hartley is implied by this receptive_field_calculation, which
% only hartley_calc writes. Any OTHER method is not implied, so it is unplaced
% and jCalculation carries the document whole as v1.
dropped = {};
if isfield(rc, 'method') && ~isempty(rc.method) ...
        && ~strcmpi(strtrim(char(string(rc.method))), 'Hartley')
    dropped{end+1} = 'reverse_correlation.method';
end
% every other field of the four hartley blocks is accounted for (unreadFields):
% one this fold reads nowhere is unplaced, and jCalculation carries the
% document whole as v1 (carry-100 outside the template, carry-056 inside it),
% as it does for an unread calculator field
dropped = [dropped, unreadFields(preBody), numbersUnplaced];
% NO SUBJECT: jCalculation hands such a document back unchanged (a calculation
% requires its subject). [one folder, final classes only] (Jess Haley,
% 2026-10-29, did-schema V_eta_go_forward_class_audit.md): a retire class's v2
% file is deleted once no v1 document passes through under it, so it is carried
% whole as v1 with a note here ([passthrough stays v1], Jess Haley, 2026-10-24)
% instead of passing through silently. Register row carry-138 covers it,
% narrowed by [a fit is about its input's subject] (Decided by Jess Haley,
% 2026-11-10): a hartley_calc with no element_id or subject_id of its own is
% about what its input is about, so v1_to_v2's index
% (did2.convert.fitInputSubjects) follows its input edge,
% `stimulus_presentation_id`, to that document and takes its subject; never the
% session. A v1 stimulus_presentation names only its stimulator
% (`stimulus_element_id`, NDI's template and writer, decoder.m), not a subject,
% so on a writer-shaped presentation the chain names none and the document is
% carried as before. The resolved subject is handed to jCalculation as the
% calculation's `subject_id` edge on the copy it reads (calcBody), never on
% the v1 source.
if isempty(jSubjectOf(preBody, {'element_id', 'subject_id'}))
    [inputSubject, reason] = did2.convert.fitInputSubjects('get', preBody, ...
        {'stimulus_presentation_id'});
    if isempty(inputSubject)
        % carry-register: carry-138
        did2.convert.reportNote('carried_as_v1', 'hartley_calc', sourceId(preBody), ...
            ['[carry-138] awaiting_home: no element_id or subject_id, so no ' ...
             'calculation subject: its input names none (' reason ') ([a fit is ' ...
             'about its input''s subject])']);
        bodies = {preBody};
        return;
    end
    calcBody = withSubjectEdge(calcBody, inputSubject);
end
calcOpts = {'ExtraParameters', extra, 'ExtraInputs', inputs, 'DataBody', true, ...
    'DatumType', datumType, 'SourceDatumType', sourceDatumType, ...
    'Dropped', dropped, 'AccountForEveryField', true, ...
    'ParameterNames', did2.convert.hartleyParameterNames(), ...
    'OtherBlocks', {'files', 'hartley_reverse_correlation', 'ngrid', ...
    'reverse_correlation'}};
planeVars = planeVariables();
bodies = jCalculation(calcBody, 'receptive_field_calculation', 'rf', ...
    'hartley_calc', planeVars(1).name, 'ndi.calc.vis.hartley', calcOpts{:}, ...
    'VariableTerm', planeVars(1));
leaf = bodies{1};
if isscalar(bodies) && strcmp(leaf.document_class.class_name, 'hartley_calc')
    bodies = {preBody};
    return;     % carried (or passed through): the untouched v1 source, no bodies
end
% the second statement: the same calculation, its value the null cumulative
% probability plane. Its variable is EMPTY:0000448 ([hartley plane terms],
% planeVariables).
% It is BUILT (the same fold, its own id and variable), not copied, so its
% variable goes through did2.build's term check like every other term (the
% registry check, the unregistered-term census). Its edges are then the
% first statement's: the same entity, inputs, time anchor and software, so
% the anchor and entities the second fold minted are not kept.
pBody = calcBody;
pBody.base.id = pValueId;
pOut = jCalculation(pBody, 'receptive_field_calculation', 'rf', ...
    'hartley_calc', planeVars(2).name, 'ndi.calc.vis.hartley', calcOpts{:}, ...
    'VariableTerm', planeVars(2));
pValue = pOut{1};
pValue.depends_on = leaf.depends_on;
bodies{end+1} = pValue;
for k = 1:numel(planeBodies)
    bodies{end+1} = planeBodies{k}; %#ok<AGROW>
end
if ~isempty(numbersBody)
    bodies{end+1} = numbersBody;
end

spikeBody = spikeTimesBody(preBody, hrc, leaf);
if ~isempty(spikeBody)
    bodies{end+1} = spikeBody;
end

% [receptive field result declared] (Decided by Jess Haley, 2026-12-16,
% did-schema did_v2_go_forward_class_audit.md; did-schema#591): the class
% declares its two result planes and their axes (rule
% `receptive_field_planes`). did2.build checks each statement's half when it
% builds it; the bodies' half needs the bodies, which only this fold holds, so
% it is checked here, once the schema in use declares the rule (siblings
% first). A plane that is not the declared one is refused, never written.
if schemaDeclaresRule('receptive_field_calculation', 'receptive_field_planes')
    did2.build.checkReceptiveFieldPlanes(leaf, bodies);
    did2.build.checkReceptiveFieldPlanes(pValue, bodies);
end
% rule `byte_order_multibyte` ([one consistency batch], Jess Haley,
% 2026-12-27) and [an unstated byte order is a gap] (Jess Haley, 2026-12-28):
% each plane's bytes are the v1 ngrid file, whose byte order v1 does not
% state, so jNgridBody lists it as a gap of a multi-byte plane; checked here,
% where both statements and their planes are held, and counted. Only the
% plane bodies are handed in: the hartley numbers and the windowed spike
% times are sampled bodies of the first statement whose values are their
% covariates, with no v1 binary behind them (open with VH-Lab/DID-matlab#750).
jByteOrderCheck(preBody, leaf, planeBodies);
jByteOrderCheck(preBody, pValue, planeBodies);
end

function tf = schemaDeclaresRule(className, ruleName)
%SCHEMADECLARESRULE Does the schema in use declare rule RULENAME on CLASSNAME?
%   The schema the migration registered (did2.schema.migrationCache), else the
%   shared cache, as jSchemaHasPath asks. False when it cannot be read.
tf = false;
try
    cache = did2.schema.migrationCache();
    if isempty(cache)
        cache = did2.schema.cache.shared();
    end
    s = cache.getClass(className);
catch
    return;
end
if ~isstruct(s) || ~isfield(s, 'rules') || isempty(s.rules)
    return;
end
rules = s.rules;
if isstruct(rules)
    rules = num2cell(rules);
end
for k = 1:numel(rules)
    if isstruct(rules{k}) && isfield(rules{k}, 'name') && strcmp(char(rules{k}.name), ruleName)
        tf = true;
        return;
    end
end
end

function t = planeVariables()
%PLANEVARIABLES The two planes' variables, in plane order ([hartley plane
%   terms], Decided by Jess Haley, 2026-11-18): the spike-triggered average is
%   the existing Wikidata term Q7577165; the significance plane is the EMPTY
%   term minted for it (empty-ontology #49). Each is written as the schema's
%   term registry names it (did2.convert.registeredTerm), and with its node
%   where the registry does not hold it yet.
t = [did2.convert.registeredTerm('wikidata:Q7577165', 'spike-triggered average'), ...
    did2.convert.registeredTerm('EMPTY:0000448', 'null cumulative probability')];
end

function [planeDim, axisCoords, axisLabels] = planeAxes(preBody, hrc)
%PLANEAXES Split `ngrid` into ONE PLANE's dims and their coordinate vectors.
%
%   Returns, for one plane:
%     planeDim    the data_dim entries that describe a plane, in order
%     axisCoords  1xN cell, the coordinate vector for each of them ([] = none)
%     axisLabels  1xN cellstr, the axis variable names ('' = positional)
%
%   THE PLANE DIMENSION IS FOUND BY SUBTRACTION, NOT BY POSITION. `data_dim` is
%   [200 200 36 2] and `coordinates` has 436 entries; 200+200+36 = 436 and
%   200+200+36+2 = 438, so the length-2 dimension is the one with no
%   coordinates. That is the signature's own reasoning ("the writer itself
%   gives the length-2 dimension no coordinates"), and it is re-derived per
%   document here rather than hard-coded, because a hard-coded 2 would silently
%   accept a document shaped differently.
%
%   THE COORDINATE VECTORS COME FROM `reconstruction_properties`, which holds
%   the SAME numbers un-concatenated -- T_coords, X_coords, Y_coords -- and
%   they are matched to dims BY LENGTH. jNgridBody then verifies that they
%   re-concatenate to `ngrid.coordinates` exactly, so a length collision that
%   produced a wrong assignment cannot pass silently.
%
%   `reconstruction_properties` is TWO levels down, so universalRenames does not
%   touch its field names: `T_coords` arrives verbatim (snakeCaseBlockFields
%   runs one level inside each block only).
block   = preBody.ngrid;
dataDim = numericRow(fieldOr(block, 'data_dim', []));
coords  = numericColumn(fieldOr(block, 'coordinates', []));

if isempty(dataDim)
    error('did2:convert:hartleyNgridDataDimMissing', ...
        ['hartley_calc "%s" declares no `ngrid.data_dim`, so the response ' ...
         'volume has no shape and no axis entry can be built. All 210 ' ...
         'documents in corpus 20211116 declare [200 200 36 2].'], ...
        sourceId(preBody));
end

recon = struct();
if isstruct(hrc) && isfield(hrc, 'reconstruction_properties') ...
        && isstruct(hrc.reconstruction_properties)
    recon = hrc.reconstruction_properties;
end
lagCoords = numericColumn(fieldOr(recon, 'T_coords', []));
xCoords   = numericColumn(fieldOr(recon, 'X_coords', []));
yCoords   = numericColumn(fieldOr(recon, 'Y_coords', []));
% [term picks batch 1] (3) (Decided by Jess Haley, 2026-11-03, did-schema
% did_v2_go_forward_class_audit.md): the two spatial dimensions are NCIT:C44478
% "Y-Coordinate" (the stimulus grid ROWS, `Y_coords`) and NCIT:C44477
% "X-Coordinate" (the COLUMNS, `X_coords`), in that array order. Read from the
% code that fills the M x M x T block (NDIcalc-vis-matlab 00e3e0f
% vis.revcorr.generate_STA -> hartley_stimulus_resampled_time, which reshapes
% vlt.neuro.reverse_correlation.hartley.hartley_image(s, kx, ky, M) into
% planes; hartley_image is `[l,m] = meshgrid(0:M-1,0:M-1); IM = s *
% cas(2*pi*(kx.*l+ky.*m)/M)`, so kx varies along dimension 2, the columns, and
% ky along dimension 1, the rows; vis.revcorr.setRF and main.m build their
% receptive fields with the same meshgrid convention, and the calculator's plot
% shows each plane with imshow, rows down the screen). The time dimension is
% AFO:AFR_0001625 "delay" (batch 2, Jess Haley, 2026-11-03: "Ok"), named on
% positive evidence: its coordinates equal `hartley_calc.input_parameters.T`.
% Matched to dims BY LENGTH, in this order: the first M-long dim is the rows.
supplied  = {lagCoords, yCoords, xCoords};
suppliedLabels = {did2.convert.registeredTerm('AFO:AFR_0001625', 'delay'), ...
    did2.convert.axisTerm('y'), did2.convert.axisTerm('x')};
present = ~cellfun(@isempty, supplied);
supplied  = supplied(present);
suppliedLabels = suppliedLabels(present);

% Which dims does the coordinate vector account for? Drop dims from the END
% until the remainder sums to numel(coords) -- the trailing plane-count
% dimension is the writer's own layout (`data_dim = [size(sta) 2]`).
planeDim = dataDim;
while ~isempty(planeDim) && sum(planeDim) > numel(coords)
    planeDim(end) = [];
end
if isempty(planeDim) || sum(planeDim) ~= numel(coords)
    error('did2:convert:hartleyCoordinateCountUnaccounted', ...
        ['hartley_calc "%s": `ngrid.coordinates` has %d value(s) and no ' ...
         'leading run of data_dim [%s] sums to it, so which dimensions are ' ...
         'coordinate axes cannot be established. The measured shape is ' ...
         'data_dim [200 200 36 2] with 436 coordinates (the trailing 2-plane ' ...
         'dimension carries none) in 210 of 210 documents. Refusing rather ' ...
         'than guessing which axis the numbers describe.'], ...
        sourceId(preBody), numel(coords), num2str(dataDim));
end

% Match each plane dim to a supplied vector of the same length. A vector may be
% used once. An unmatched dim gets [] and becomes a plain index axis.
axisCoords = cell(1, numel(planeDim));
axisLabels = repmat({''}, 1, numel(planeDim));
used = false(1, numel(supplied));
for k = 1:numel(planeDim)
    for s = 1:numel(supplied)
        if ~used(s) && numel(supplied{s}) == planeDim(k)
            axisCoords{k}  = supplied{s};
            axisLabels{k}  = suppliedLabels{s};
            used(s) = true;
            break;
        end
    end
end
if any(~used)
    error('did2:convert:hartleyReconstructionCoordsUnplaced', ...
        ['hartley_calc "%s": %d of %d reconstruction_properties coordinate ' ...
         'vector(s) match no dimension of data_dim [%s]. They are the ' ...
         'un-concatenated form of `ngrid.coordinates`, so a vector with ' ...
         'nowhere to go means the two disagree about the volume. Refusing.'], ...
        sourceId(preBody), sum(~used), numel(supplied), num2str(planeDim));
end
end

% ===================== the bodies ==========================================

function [planeBodies, datumType, sourceDatumType] = planeSampledBodies( ...
        preBody, statementIds, planeDim, axisCoords, axisLabels)
%PLANESAMPLEDBODIES One `sampled_body` per plane of the response volume.
%
%   TWO BODIES, ONE FILE, AND THAT IS STATED RATHER THAN HIDDEN. The v1
%   document attaches a single `hartley_results.ngrid` holding
%   `cat(4, sta, p_val)`, so both planes live in one byte stream and there is
%   no byte-range field anywhere in `data_body` to split it with. Both bodies
%   therefore declare the SAME file, and each says in `notes` which plane
%   of it is its own. Declaring the file on only one body would make the other
%   plane's bytes unreachable from the document that describes them, which is
%   the worse of the two.
%
%   The file name is carried VERBATIM. universalRenames skips the structural
%   keys outright (skip = {'document_class','depends_on','file','files'}), so
%   `hartley_results.ngrid` arrives unrenamed and must leave unrenamed -- the
%   image_stack tombstone declared `imagestack_file` while NDI writes
%   `imageStack`, which is this exact mistake in both directions at once.
%   [hartley planes are two statements] (Decided by Jess Haley, 2026-11-03):
%   each plane is the value of its own statement, so plane k's body is owned
%   by STATEMENTIDS{k} (the spike-triggered average; the null cumulative
%   probability) and carries no "represented quantity" condition.
nPlanes = 2;
planeVars = planeVariables();
planeNames = {planeVars.name};
planeBodies = cell(1, nPlanes);
datumType = '';
sourceDatumType = '';
for k = 1:nPlanes
    desc = sprintf(['plane %d of %d in the source ngrid file: ' ...
            'the %s. The v1 writer stores both planes in one stream ' ...
            '(cat(4, sta, p_val)), so both bodies name the same file.'], ...
            k, nPlanes, planeNames{k});
    bodyOpts = {'DatumOrder', 'F', 'Notes', desc};
    fname = sourceFileName(preBody);
    if ~isempty(fname)
        bodyOpts = [bodyOpts, {'Fields', struct(did2.schema.renamedField('data_body', 'filename'), fname)}]; %#ok<AGROW>
    end
    [b, dt, sdt] = jNgridBody(preBody, statementIds{k}, ...
        sprintf('migrated_receptive_field_plane_%d', k), axisLabels, ...
        'DataDim', planeDim, 'AxisCoordinates', axisCoords, 'BodyOptions', bodyOpts);
    if k == 1
        datumType = dt;
        sourceDatumType = sdt;
    end
    % the v1 file rides as written (its name and locations): the body's
    % declared file is `body_data`, and renaming the v1 attachment would cut
    % it from the bytes NDI stores under that name
    if isfield(preBody, 'files'); b.files = preBody.files; end
    if isfield(preBody, 'file');  b.file  = preBody.file;  end
    planeBodies{k} = b;
end
end

function block = datumOrderBlock()
%DATUMORDERBLOCK The block that declares `datum_order` in the loaded schema.
%   `data` since did-schema #88 (Haley audit D-5, 2026-10-20); `sampled_body`
%   on did-schema main before #88 merged (2026-10-23) and on v_eta-pre73. A migrator holds no cache handle, so
%   it asks the shared one; `sampled_body` when no schema can be asked.
block = '';
try
    block = did2.schema.cache.shared().datumOrderBlock();
catch
    % no schema to ask
end
if isempty(block)
    block = 'sampled_body';
end
end

function body = spikeTimesBody(preBody, hrc, leaf)
%SPIKETIMESBODY The windowed spike train, as CALCULATION INPUT.
%
%   Returns [] when there are no spike times: an empty body is a husk, and this
%   block is genuinely per-document (194 distinct lengths across the 210).
%
%   The times are the axis COORDINATES of a single irregular axis. That is the
%   signed idiom for event times ("the irregular time axis"), and it is the
%   only lossless one available: `sampled_body` carries values in bytes, and
%   this block has no attached file.
times = numericColumn(fieldOr(hrc, 'spiketimes', []));
if isempty(times)
    body = [];
    return;
end
% one `time` dimension, the times a `time` covariate along it (data_body
% AMENDMENT 6; the former irregular `time` key)
[dims, covs] = jDimCov({jAxis(jOntologyTerm('', 'time'), numel(times), ...
    'quantity', struct('value', times, 'source_value', times))});
o = jOpts(preBody, 'Notes', ...
    ['the spike times the reverse correlation consumed, WINDOWED to one ' ...
     'stimulus presentation. Calculation input, not archival data: a ' ...
     'windowed subset filed as archival would be indistinguishable from a ' ...
     'complete train (TEAM-SIGN-OFF [receptive field fold]).']);
% the neuron (the pre-#73 `derived_from_1` on this body) is the leaf's own
% entity; a data_body declares no lineage edge
body = did2.build.sampledBody(char(did2.document.idOf(leaf)), dims, 'Covariates', covs, o{:});
end

% ===================== the stimulus blocks =================================

function unplaced = stimulusPropertiesNotDroppable(hrc, presentationId, keys)
%STIMULUSPROPERTIESNOTDROPPABLE Why `stimulus_properties` cannot be left
%   unwritten, as a cell of reasons ({} when it can).
%
%   THREE CONDITIONS, each of which carries the document whole as v1 when it
%   fails ([hartley leftovers checked], Jess Haley, 2026-10-26):
%
%     (1) THE REFERENT MUST BE NAMED AND IN HAND. Dropping the block is
%         lossless only because the referenced `stimulus_presentation` holds the
%         same spec and survives migration. Its settings are read from
%         did2.convert.stimulusPresentationSpecs, which v1_to_v2 loads from the
%         batch; a presentation not in the batch is not a pass.
%     (2) EVERY KEY MUST BE ONE THE SPEC SUPPLIES (KEYS, column 1). A key
%         outside the measured eight is a field no presentation is known to
%         carry.
%     (3) EVERY VALUE MUST EQUAL THE PRESENTATION'S (KEYS, column 2), compared
%         as did2.validate.sourceCensus compares them: numeric vectors by their
%         values (shape-insensitive), everything else exactly.
unplaced = {};
if ~isstruct(hrc) || ~isfield(hrc, 'stimulus_properties') ...
        || isEmptyValue(hrc.stimulus_properties)
    return;    % nothing to drop
end
props = hrc.stimulus_properties;
if ~isstruct(props) || ~isscalar(props)
    unplaced{end+1} = '[carry-040] hartley_reverse_correlation.stimulus_properties (not one struct)';
    return;
end
if isempty(presentationId)
    unplaced{end+1} = ['[carry-040] hartley_reverse_correlation.stimulus_properties ' ...
        '(no stimulus_presentation_id to compare against)'];
    return;
end
extra = setdiff(fieldnames(props), keys(:, 1));
if ~isempty(extra)
    unplaced{end+1} = sprintf(['[carry-040] hartley_reverse_correlation.stimulus_properties ' ...
        '(key(s) %s not in the presentation''s generator settings)'], ...
        strjoin(reshape(extra, 1, []), ', '));
    return;
end
[spec, found] = did2.convert.stimulusPresentationSpecs('get', presentationId);
if ~found || ~isstruct(spec) || isempty(fieldnames(spec))
    unplaced{end+1} = sprintf(['[carry-040] hartley_reverse_correlation.stimulus_properties ' ...
        '(presentation %s not in the batch, so its values were not compared)'], ...
        presentationId);
    return;
end
differing = {};
for j = 1:size(keys, 1)
    a = keys{j, 1};
    c = keys{j, 2};
    if ~isfield(props, a); continue; end
    if ~isfield(spec, c) || ~isequaln(normaliseNumeric(props.(a)), ...
            normaliseNumeric(spec.(c)))
        differing{end+1} = a; %#ok<AGROW>
    end
end
if ~isempty(differing)
    unplaced{end+1} = sprintf(['[carry-014] hartley_reverse_correlation.stimulus_properties ' ...
        '(%s differ from presentation %s)'], strjoin(differing, ', '), presentationId);
end
end

function v = normaliseNumeric(v)
%NORMALISENUMERIC Numeric vectors compare by value, whatever their orientation
%   (did2.validate.sourceCensus's rule); nothing else is normalised.
if isnumeric(v) && ~isscalar(v)
    v = double(v(:))';
elseif isnumeric(v)
    v = double(v);
end
end

function tf = isEmptyValue(v)
%ISEMPTYVALUE '' / [] / an empty struct or cell, or a struct with no fields.
tf = isempty(v) || (isstruct(v) && isempty(fieldnames(v))) ...
    || ((ischar(v) || isstring(v)) && all(strlength(strtrim(string(v))) == 0));
end

function sequence = stimulusSequence(hrc)
%STIMULUSSEQUENCE The parked stimulus regressors. See the header.
%
%   `frameTimes` is a BLOCK-LEVEL field, so universalRenames snake_cases it to
%   `frame_times`. Both spellings are read, per the standing rule -- the cost
%   is one line and the failure it prevents is a silent drop of 3,360 values.
%
%   THE COPY IS KEPT HERE, ALWAYS. Decided by Jess Haley, 2026-12-12 [hartley
%   frame times rebuilt once the file is readable] (did-schema
%   did_v2_go_forward_class_audit.md): "[calculator gaps closed] (3) applies
%   only when the presentation's presentation_time.bin can be read. While it
%   cannot, the frame-time copy is kept, as [hartley copies kept while files
%   absent] decided. The rebuild from the stimulator's frame-event
%   observations, and the carry of any calculation whose rebuild does not
%   match, run in NDI-matlab's second pass." This pass reads no
%   presentation_time.bin (a per-document migrator sees no file), so the
%   condition never holds here and the copy is written; NDI-matlab's second
%   pass (ndi.migrate.internal.hartleyFrameTimes) drops it once the file was
%   read and its frame events rebuild it.
sequence = struct();
frameTimes = fieldOr(hrc, 'frame_times', fieldOr(hrc, 'frameTimes', []));
if ~isempty(frameTimes)
    sequence.frame_times = frameTimes;
end
% hartley_numbers: data, not parameters (hartleyNumbersBody)
end

function [variable, known] = sequenceParameterName(path)
%SEQUENCEPARAMETERNAME The variable of a stimulus-sequence parameter, named
%   before the entry is built (jParameterList's NAMEFN).
%
%   Decided by Jess Haley, 2026-11-19 [hartley frame times are onset times]
%   (did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486): the
%   v1 `hartley_reverse_correlation.frameTimes` is the time each Hartley frame
%   came on screen, and "the parameter's variable is the registered
%   EMPTY:0000368 "onset time" ([onset and offset terms]), with the
%   stimulus-sequence grouping kept as the other hartley entries keep theirs;
%   the values and units are unchanged; no new term". The other hartley
%   entries named by a decided term (X_sample, Y_sample) keep their v1 place
%   through did2.convert.hartleyParameterNames ({v1 path, v2 name}), which the
%   round trip reads back; the frame times' row there is
%   `stimulus_sequence.frame_times` -> 'onset time'. The node is written here,
%   not looked up by name, so it does not depend on the registry in use (the
%   name is the registry's label when it holds the node). Only the variable
%   changes: the entry's value form and value are jParameterList's, as before.
%   Before this decision the variable was the label 'stimulus sequence.frame
%   times' (the round trip reads both).
%
%   The term is given to did2.build.parameter itself, so the label is never
%   built: before, the entry was built with the label and relabelled after,
%   and the label reached did2.build as an unregistered term. Any other path
%   keeps jParameterList's own label (its v1 path, underscores as spaces), so
%   nothing is left unwritten (KNOWN is always true).
known = true;
if strcmp(path, 'stimulus_sequence.frame_times')
    variable = did2.convert.registeredTerm('EMPTY:0000368', 'onset time');
else
    variable = strrep(path, '_', ' ');
end
end

function [body, unplaced] = hartleyNumbersBody(preBody, hrc, ownerId)
%HARTLEYNUMBERSBODY The per-frame hartley numbers as data: one `sampled_body`
%   owned by the spike-triggered-average statement, one dimension EMPTY:0000260
%   "frame" (one position per stimulus frame), and one covariate along it per
%   number (S, KXV, KYV, ORDER), each holding that number for every frame.
%
%   [hartley numbers stored, copies not] (Decided by Jess Haley, 2026-11-03):
%   computed by the stimulus program's hartleystim / hartleynumbers, code the
%   database does not hold, so they are stored, one row per frame. The four
%   column variables are the nodes of [hartley column terms] (Decided by Jess
%   Haley, 2026-11-19; hartleyNumberColumns), written through the term
%   registry (did2.convert.registeredTerm); before that decision they were the
%   plain labels 'hartley S', 'hartley KXV', 'hartley KYV', 'hartley ORDER',
%   which the round trip still reads.
%
%   Returns [] when the block holds no numbers (the current writer moves them to
%   hartley_numbers.bin and leaves empty arrays). UNPLACED names why the block
%   cannot be stored this way (a field other than the four, a value that is not
%   a numeric vector, columns of different lengths): the caller carries the
%   document whole as v1 (jCalculation 'Dropped').
body = [];
unplaced = {};
if ~isstruct(hrc) || ~isfield(hrc, 'hartley_numbers') || isEmptyValue(hrc.hartley_numbers)
    return;
end
hn = hrc.hartley_numbers;
if ~isstruct(hn) || ~isscalar(hn)
    unplaced{end+1} = 'hartley_reverse_correlation.hartley_numbers (not one struct)';
    return;
end
COLUMNS = hartleyNumberColumns();
extra = setdiff(fieldnames(hn), COLUMNS(:, 1));
if ~isempty(extra)
    unplaced{end+1} = sprintf('hartley_reverse_correlation.hartley_numbers.%s (not a hartley number)', ...
        strjoin(reshape(extra, 1, []), ', '));
    return;
end
vals = {};
names = {};
n = [];
for k = 1:size(COLUMNS, 1)
    if ~isfield(hn, COLUMNS{k, 1}) || isempty(hn.(COLUMNS{k, 1}))
        continue;
    end
    v = hn.(COLUMNS{k, 1});
    if ~(isnumeric(v) || islogical(v)) || ~isvector(v)
        unplaced{end+1} = sprintf('hartley_reverse_correlation.hartley_numbers.%s (not a numeric vector)', ...
            COLUMNS{k, 1}); %#ok<AGROW>
        continue;
    end
    v = double(v(:));
    if isempty(n)
        n = numel(v);
    elseif numel(v) ~= n
        unplaced{end+1} = sprintf(['hartley_reverse_correlation.hartley_numbers.%s ' ...
            '(%d values, not one per frame: %d)'], COLUMNS{k, 1}, numel(v), n); %#ok<AGROW>
        continue;
    end
    vals{end+1} = v; %#ok<AGROW>
    names{end+1} = did2.convert.registeredTerm(COLUMNS{k, 2}, COLUMNS{k, 3}); %#ok<AGROW>
end
if ~isempty(unplaced) || isempty(vals)
    return;
end
dims = did2.build.list(did2.build.dimension( ...
    did2.convert.registeredTerm('EMPTY:0000260', 'frame'), n));
covList = cell(1, numel(vals));
for k = 1:numel(vals)
    % in the new numeric shape (did2.build.numericItem): numeric, source_numeric
    covList{k} = did2.build.composite('data', 'covariates', did2.build.numericItem(struct( ...
        'variable', names{k}, 'along', 0, ...
        'quantity', struct('value', vals{k}, 'source_value', vals{k}))));
end
o = jOpts(preBody, 'Notes', ...
    ['the hartley numbers of each stimulus frame (S, KXV, KYV, ORDER: which ' ...
     'basis function was shown on that frame), as the stimulus program ' ...
     'computed them ([hartley numbers stored, copies not])']);
body = did2.build.sampledBody(ownerId, dims, 'Covariates', did2.build.list(covList{:}), o{:});
end

function c = hartleyNumberColumns()
%HARTLEYNUMBERCOLUMNS v1 field -> {node, name} of its covariate's variable,
%   and the plain label written before the terms were decided.
%
%   [hartley column terms] (Decided by Jess Haley, 2026-11-19, did-schema
%   did_v2_go_forward_class_audit.md): "S ... a new EMPTY term 'contrast
%   polarity'"; "KXV a new EMPTY term 'horizontal spatial frequency
%   component'"; "KYV a new EMPTY term 'vertical spatial frequency
%   component'"; "ORDER ... NCIT:C25390 'Index'". The round trip
%   (did2.convert.roundtrip.hartley_calc) reads the same table, by node first
%   and then by either name.
c = { ...
    'S',     'EMPTY:0000449', 'contrast polarity',                      'hartley S'; ...
    'KXV',   'EMPTY:0000450', 'horizontal spatial frequency component', 'hartley KXV'; ...
    'KYV',   'EMPTY:0000451', 'vertical spatial frequency component',   'hartley KYV'; ...
    'ORDER', 'NCIT:C25390',   'Index',                                  'hartley ORDER'};
end

function out = withoutRestatedLagSetting(preBody, hrc)
%WITHOUTRESTATEDLAGSETTING PREBODY less `hartley_calc.input_parameters.T` when
%   T is an exact copy of `reconstruction_properties.T_coords`, the delay axis
%   (NDIcalc-vis-matlab hartley.m writes `'T_coords', parameters.input_parameters.T`).
%   Otherwise PREBODY unchanged: a differing T is kept as a method parameter.
out = preBody;
if ~isfield(preBody, 'hartley_calc') || ~isstruct(preBody.hartley_calc) ...
        || ~isfield(preBody.hartley_calc, 'input_parameters') ...
        || ~isstruct(preBody.hartley_calc.input_parameters) ...
        || ~isfield(preBody.hartley_calc.input_parameters, 'T')
    return;
end
T = preBody.hartley_calc.input_parameters.T;
recon = struct();
if isstruct(hrc) && isfield(hrc, 'reconstruction_properties') ...
        && isstruct(hrc.reconstruction_properties)
    recon = hrc.reconstruction_properties;
end
Tc = fieldOr(recon, 'T_coords', []);
if isnumeric(T) && isnumeric(Tc) && ~isempty(T) && numel(T) == numel(Tc) ...
        && isequal(double(T(:)), double(Tc(:)))
    out.hartley_calc.input_parameters = rmfield(out.hartley_calc.input_parameters, 'T');
end
end

% ===================== every field accounted for ===========================

function c = unreadFields(preBody)
%UNREADFIELDS The fields of the hartley blocks this fold reads nowhere and
%   that hold a value, as paths (jCalculation cites each: carry-100 outside
%   the NDI template, carry-056 inside it).
%
%   READ (and where it lands): hartley_reverse_correlation.stimulus_properties
%   (compared, above), .reconstruction_properties.{T,X,Y}_coords (the axes),
%   .spiketimes (the input body), .frameTimes / .frame_times and
%   .hartley_numbers (the stimulus sequence parameters); ngrid.data_dim,
%   .coordinates, .data_type (the bodies) and .data_size, left unwritten only
%   when it restates the data type's byte size ([restated values checked],
%   Jess Haley, 2026-10-26); reverse_correlation.method (implied, above) and
%   .dimension_labels (empty, above). A `frameTimes` beside a differing
%   `frame_times` states two things, and only one is read.
c = {};
hrc = blockOf(preBody, 'hartley_reverse_correlation');
c = [c, rest(hrc, 'hartley_reverse_correlation', {'stimulus_properties', ...
    'reconstruction_properties', 'spiketimes', 'frameTimes', 'frame_times', ...
    'hartley_numbers'})];
if isfield(hrc, 'frameTimes') && isfield(hrc, 'frame_times') ...
        && ~isequaln(hrc.frameTimes, hrc.frame_times)
    c{end+1} = 'hartley_reverse_correlation.frame_times (differs from frameTimes)';
end
if isfield(hrc, 'reconstruction_properties')
    c = [c, rest(hrc.reconstruction_properties, ...
        'hartley_reverse_correlation.reconstruction_properties', ...
        {'T_coords', 'X_coords', 'Y_coords'})];
end
ng = blockOf(preBody, 'ngrid');
c = [c, rest(ng, 'ngrid', {'data_size', 'data_type', 'data_dim', 'coordinates'})];
if isfield(ng, 'data_size') && ~isEmptyValue(ng.data_size)
    want = bytesOf(fieldOr(ng, 'data_type', ''));
    if isempty(want) || ~isnumeric(ng.data_size) || ~isscalar(ng.data_size) ...
            || double(ng.data_size) ~= want
        c{end+1} = 'ngrid.data_size (does not restate the data type''s byte size)';
    end
end
c = [c, rest(blockOf(preBody, 'reverse_correlation'), 'reverse_correlation', ...
    {'method', 'dimension_labels'})];
end

function c = rest(blk, path, read)
%REST The fields of BLK outside READ that hold a value, as 'PATH.field'.
c = {};
if ~isstruct(blk) || ~isscalar(blk)
    return;
end
fns = fieldnames(blk);
for k = 1:numel(fns)
    if ~any(strcmp(fns{k}, read)) && ~isEmptyValue(blk.(fns{k}))
        c{end+1} = [path '.' fns{k}]; %#ok<AGROW>
    end
end
end

function n = bytesOf(dataType)
%BYTESOF The byte size NDI's mat2ngrid stores as `data_size` for DATATYPE
%   ([] for a type it does not name).
n = [];
switch lower(strtrim(char(string(dataType))))
    case {'double', 'int64', 'uint64'}
        n = 8;
    case {'single', 'int32', 'uint32'}
        n = 4;
    case {'int16', 'uint16'}
        n = 2;
    case {'int8', 'uint8', 'char', 'logical'}
        n = 1;
end
end

% ===================== small readers =======================================

function b = blockOf(preBody, name)
b = struct();
if isfield(preBody, name) && isstruct(preBody.(name)) && isscalar(preBody.(name))
    b = preBody.(name);
end
end

function v = fieldOr(s, nm, dflt)
v = dflt;
if isstruct(s) && isfield(s, nm)
    v = s.(nm);
end
end

function v = numericRow(x)
v = [];
if isempty(x); return; end
if isnumeric(x); v = double(x(:)'); end
end

function v = numericColumn(x)
v = [];
if isempty(x); return; end
if isnumeric(x); v = double(x(:)); end
end

function v = baseField(bodyStruct, nm, dflt)
if strcmp(nm, 'id') && ~isempty(did2.document.idOf(bodyStruct))
    v = did2.document.idOf(bodyStruct);   % either layout: `id` flat, `base.id` nested
    return;
end
v = dflt;
if isfield(bodyStruct, 'base') && isstruct(bodyStruct.base) ...
        && isfield(bodyStruct.base, nm) && ~isempty(bodyStruct.base.(nm))
    v = bodyStruct.base.(nm);
end
end

function name = sourceFileName(preBody)
%SOURCEFILENAME The v1 attachment's name, or '' -- never invented.
name = '';
if isfield(preBody, 'files') && isstruct(preBody.files) ...
        && isfield(preBody.files, 'file_list')
    raw = preBody.files.file_list;
    if ~iscell(raw); raw = {raw}; end
    if ~isempty(raw) && (ischar(raw{1}) || isstring(raw{1}))
        name = char(raw{1});
    end
elseif isfield(preBody, 'file') && isstruct(preBody.file) ...
        && ~isempty(preBody.file) && isfield(preBody.file, 'name')
    name = char(preBody.file(1).name);
end
end

function v = firstDepValue(preBody, names)
%FIRSTDEPVALUE The first present edge value among NAMES, or ''.
%
%   Reads `.value` AND `.document_id`, the two spellings jCarrySubject accepts.
%   ontology_image.m once read a third (`.id`) that jCarrySubject did not, and
%   the divergence produced an observation about nobody that validated clean.
v = '';
if ~isfield(preBody, 'depends_on') || ~isstruct(preBody.depends_on)
    return;
end
for s = 1:numel(names)
    for k = 1:numel(preBody.depends_on)
        d = preBody.depends_on(k);
        if isfield(d, 'name') && strcmp(d.name, names{s})
            if isfield(d, 'value') && ~isempty(d.value)
                v = char(d.value); return;
            elseif isfield(d, 'document_id') && ~isempty(d.document_id)
                v = char(d.document_id); return;
            end
        end
    end
end
end

function id = sourceId(preBody)
id = '<no base.id>';
if ~isempty(did2.document.idOf(preBody))
    id = char(did2.document.idOf(preBody));
end
end

function b = withSubjectEdge(b, subjectId)
%WITHSUBJECTEDGE B with a `subject_id` edge naming SUBJECTID, for jCalculation
%   to read as the calculation's subject ([a fit is about its input's
%   subject]). Only the copy jCalculation reads gets it.
entry = struct('name', 'subject_id', 'value', subjectId);
if ~isfield(b, 'depends_on') || isempty(b.depends_on)
    b.depends_on = entry;
    return;
end
deps = b.depends_on;
if ~isstruct(deps)
    deps = [deps(:)', {entry}];
    b.depends_on = deps;
    return;
end
add = cell2struct(cell(numel(fieldnames(deps)), 1), fieldnames(deps), 1);
add.name = 'subject_id';
if isfield(add, 'value'); add.value = subjectId; end
if isfield(add, 'document_id'); add.document_id = subjectId; end
b.depends_on(end+1) = add;
end
