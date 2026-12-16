function bodies = stimulus_response_scalar(preBody)
%STIMULUS_RESPONSE_SCALAR Brainstorm-J migrator: did_v1 stimulus_response_scalar
%   -> a `calculation` whose value kind is `harmonic_component` (id PRESERVED),
%   + its time anchor (+ the software entities of its v1 `app`, when it has
%   one). Routed from
%   did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%
%   THE TARGET (did-schema #88). The 2026-08-08 sign-off (V_eta_stimulus_
%   response_model_plan.md, TEAM-SIGN-OFF [stimulus response], with its three
%   revisions) named a calculation leaf for this; issue #67 decision 10 deleted
%   it and #73 review item 37 restored it (V_eta_spatial_transcriptomics_plan.md).
%   On #88 a statement is its DIRECTION class plus ONE value-kind mixin
%   (V_eta_entity_composition_plan.md sec. 1), so the emitted document is class
%   `calculation` with `harmonic_component` in its superclasses
%   (did2.build.statement's 'ValueKind'). There is no leaf class to name.
%
%   GROUND TRUTH -- the WRITER. NDI-matlab `+ndi/+app/+stimulus/tuning_response.m`
%   (`compute_stimulus_response_scalar`, origin/main):
%     - five edges, set unconditionally: stimulus_response_scalar_parameters_id,
%       element_id, stimulus_presentation_id, stimulus_control_id, stimulator_id;
%     - `responses` = struct('stimid', ..., 'response_real', ...,
%       'response_imaginary', ..., 'control_response_real', ...,
%       'control_response_imaginary', ...), parallel per-reading row vectors;
%     - response_type = 'mean' when freq_response == 0, else ['F' int2str(n)],
%       so the harmonic number is a total function of `response_type`;
%     - `stimulus_response.element_epochid` / `.stimulator_epochid`.
%
%   MAPPING (the signed mapping, with its three revisions, in #88's names)
%     element_id                     -> entity_id (element.m keeps ids)
%     stimulator_id                  -> instrument_id
%     stimulus_presentation_id       -> input_id, the first input
%     stimulus_control_id            -> input_id, after the presentation
%                                       ([response links: epoch rebuilt,
%                                       control as input], Jess Haley,
%                                       2026-10-27, superseding [control as
%                                       covariate], 2026-10-22, under which it
%                                       was not carried): NDI's second pass
%                                       turns the control record (v1
%                                       control_stimulus_ids) into the pairing
%                                       `calculation`, id preserved, so the
%                                       edge keeps resolving; its v1 name is
%                                       rebuilt from that class
%                                       (did2.convert.inputEdgeNames)
%     (no v1 edge)                   -> input_id, the spike-times observation
%                                       of the unit for the response's epoch,
%                                       added AFTER this migrator by the batch
%                                       pass did2.convert.resolveResponseParameters
%                                       ([response computed from the spike
%                                       times], Jess Haley, 2026-11-12): the
%                                       observation is minted from the unit's
%                                       element_epoch by
%                                       did2.convert.resolveEpochProbemap
%     stimulus_response_scalar_parameters_id
%                                    -> method_id (see THE PARAMETERS below)
%     response_type                  -> value.harmonic ('mean' 0, 'F<n>' n)
%     responses.response_real        -> value.real
%     responses.response_imaginary   -> value.imaginary
%     responses.control_response_real      -> value.control.real
%     responses.control_response_imaginary -> value.control.imaginary
%                                       (item 69: the control nests like
%                                       tuning's). Both parts of both pairs are
%                                       kept: migration is lossless for complex
%                                       responses (Jess Haley, 2026-10-21).
%     responses.stimid               -> dimension 0: term NCIT:C41210 'Stimulus',
%                                       n readings; the stimid values a
%                                       `stimulus` covariate along it (revision
%                                       1: an axis, not a condition; data_body
%                                       AMENDMENT 6, a key before)
%     stimulus_response.element_epochid -> the time anchor (revision 2): a
%                                       relative_time_reference onto the epoch
%                                       document when one exists
%     stimulus_response.stimulator_epochid -> DROPPED by the plan (a copy of the
%                                       presentation's own epoch), REPORTED
%   `variable` is EMPTY:0000398 'neural response' ([term picks batch 1] (1),
%   Jess Haley, 2026-11-03; the label 'stimulus response' before): the quantity measured (rate,
%   voltage) is recorded on no document in this family (the plan's OPEN 1/2).
%   `value.response_unit` is not written: the response document records none.
%
%   THE PARAMETERS. The v1 parameters edge becomes `method_id`, and the
%   response carries NO inline method beside it (#88: the inline `method` OR
%   `method_id`, never both). The batch pass did2.convert.resolveResponseParameters
%   replaces each parameters document with ONE standalone `method` document
%   (id PRESERVED, term EDAM:operation_2945 "Data analysis", the knobs as
%   parameters) shared by
%   every response that names it, so the edge keeps resolving (Decided by Jess
%   Haley, 2026-10-21, "b"). A response with no parameters edge carries the
%   inline method term at once. The term is EDAM:operation_2945 "Data
%   analysis" ([data analysis is the general method], Jess Haley, 2026-10-30,
%   did-schema V_eta_go_forward_class_audit.md): a response is not a fit; the
%   app, when the v1 document names one, is the software, not the method
%   term.
%
%   SOFTWARE. [stimulus response with no app writes no software] (Decided
%   by Jess Haley, 2026-12-16, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#593): "a `stimulus_response_scalar` whose
%   v1 document names no app writes no `software_id` and the run reports one
%   note per document, as [calculation with no app writes no software] does
%   for calculators". No v1 document of the class records an app (20211116
%   273 of 273, Soph 9,851 of 9,851 name none), so on the corpora no software
%   entity is written and each response leaves one
%   'calculation_software_not_recorded' note, the note jCalculation leaves
%   (VH-Lab/DID-matlab#663). Until this line the calculator was a software
%   entity named from a constant ('ndi.app.stimulus.tuning_response', no
%   version). A v1 document that does carry an `app` block still names its
%   software, operating system and interpreter from it (jSoftwareFromApp,
%   jRunEntities); no operating_system_id otherwise (optional on #88, Jess
%   Haley 2026-10-21 [calculation-os-optional]).
%
%   THE GUARDS, each returning the document UNCHANGED (1, 2, 3 and 5 carried,
%   kind malformed, carry-100; 1b carry-050; 4 handed on):
%     1. no `element_id` -> no subject (#88 requires `entity_id`).
%     1b. a `stimulus_response.stimulator_epochid` that differs from the
%        response's `element_epochid` (one equal to it is rebuilt), or input
%        edges whose names do not rebuild from their classes (carry-100); see
%        THE 2026-10-27 DECISIONS below.
%     2. `response_type` not 'mean' | 'F<n>' -> the harmonic is unknown.
%     3. `responses.response_real` absent or empty -> no value.
%     4. an `element_epochid` string with no `epoch` document (jEpochDocId '')
%        -> folding would drop the string. This is the live branch on every
%        did_v1 document until did2.convert.epochMint stamps `epoch_id`
%        (epochMint arms this family and re-calls this migrator).
%     5. `stimid` present with a length other than the readings' -> the
%        dimension would misdescribe the value.
%   With no epoch string at all, the fold runs on the 'during' session anchor.
%
%   1 -> 2 (calculation + anchor), + the software entities of an `app`.
%
%   READS RAW v1 (did2.convert.rawV1Classes; Decided by Jess Haley, 2026-10-26
%   [migrators read raw v1]): v1_to_v2 hands this migrator the document exactly
%   as v1 wrote it (NDI stimulus_response_scalar.json + stimulus_response.json
%   + base.json at the locked NDI-matlab `main`, 3cb19a8, as
%   ndi.app.stimulus.tuning_response/compute_stimulus_response_scalar writes
%   it): no universalRenames, no superclass migrators (there are none for
%   `stimulus_response` or `base`). Edges are read by name in either v1 key
%   (`value`, the older `id`; jDependency); identity through jRawBody for a
%   legacy-only `ndi_document`; a carry or a passthrough is the untouched v1
%   source. What universalRenames would have discarded (a depends_on
%   `version` or a second, different id; an `ndi_document` beside `base`; an
%   `app` name conflict; a camelCase twin of a field read here) is carried,
%   carry-100, as the renamed path carried it. Every v1 field and where it
%   goes is the MAPPING above; did2.convert.roundtrip.stimulus_response_scalar
%   rebuilds the v1 document and testRawV1RoundTripStimulusResponse compares.
%
%   THE 2026-10-27 DECISIONS (Jess Haley, did-schema
%   V_eta_go_forward_class_audit.md), which supersede the MAPPING rows above
%   for the two edges and the guards:
%     [response links: epoch rebuilt, control as input] ("29 yes"): the
%       stimulator epoch is not written: it equals the response's epoch on its
%       time anchor (`element_epochid`), and the round trip rebuilds it from
%       that; a response whose `stimulator_epochid` differs from its
%       `element_epochid` is carried (carry-050). The control
%       (`stimulus_control_id`) is an `input_id` of the calculation, after the
%       presentation (NDI's second pass turns the control record into the
%       pairing `calculation`, id preserved, [control pairing is a
%       calculation], so the edge keeps resolving). Its v1 names are rebuilt
%       from the classes of the documents they point at ([input names rebuild
%       from the input class]; did2.convert.inputEdgeNames): a response whose
%       input names do not rebuild (e.g. a control and no presentation) is
%       carried, kind malformed (carry-100).
%     [unreadable responses are malformed] ("5 yes"): a response the migrator
%       cannot read (guards 1, 2, 3 and 5 below: no element link, an unknown
%       response type, no response values, a stimid list of another length) is
%       carried whole as v1, kind malformed, citing the generic malformed row
%       (carry-100). Guard 4 (an epoch with no epoch document yet) is not
%       unreadable: it is the pass-1 hand-on epochMint re-calls, unchanged.

%   'mean+F1' ([mean+F1 is derived from mean and F1], Decided by Jess Haley,
%   2026-12-01, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#437). NDI-matlab e3fe3025c's
%   compute_stimulus_response_scalar also writes, whenever it computes both
%   the mean and F1, a response of response_type 'mean+F1' (each trial
%   mean_i*exp(i*theta) + F1_i, theta the phase of the vector-averaged F1;
%   tuning_response.meanPlusF1), on the F1 response's parameters document.
%   It is recorded as DERIVED from the mean and F1 responses it is computed
%   from, not as an independent measured response, and no new term is
%   minted: the same `calculation` with the harmonic_component value kind,
%   its value WITHOUT a `harmonic` (it is not one harmonic), and, after the
%   presentation and control inputs, the 'mean' and then the 'F1' response
%   as `input_id` edges (did2.convert.tuningBatchIndex 'meanPlusF1Sources':
%   the responses of the same call). The batch pass gives it no spike-times
%   input (did2.convert.isDerivedResponse). A 'mean+F1' response whose mean
%   or F1 source is not exactly one response of the batch is carried whole
%   as v1 (carry-188). The round trip rebuilds response_type 'mean+F1' from
%   those two inputs. (The value shape and the carry are Proposed (not
%   decided): the decision states the derivation, not the fields.)

arguments
    preBody (1,1) struct
end

% READS RAW v1 (did2.convert.rawV1Classes). PREBODY is the document exactly as
% v1 wrote it; every read below is of BODY (PREBODY, with a legacy-only
% identity block read into `base` by jRawBody), and every carry or passthrough
% returns PREBODY untouched. First, what universalRenames would have discarded
% on the renamed path, which carried such a document before any migrator ran
% (carry-100, [renames carry is temporary]): carried the same way here.
collision = jResponseRenameCollisions(preBody, {'stimulus_response_scalar', 'responseType', 'response_type'; ...
    'stimulus_response', 'elementEpochid', 'element_epochid'; ...
    'stimulus_response', 'stimulatorEpochid', 'stimulator_epochid'});
if ~isempty(collision)
    % carry-register: carry-100 (a rename-era clash: [rename clashes are malformed])
    did2.convert.reportNote('carried_as_v1', 'stimulus_response_scalar', ...
        sourceIdText(preBody), ['[carry-100] malformed: outside the NDI template, unplaced: ' ...
        strjoin(collision, ', ')]);
    bodies = {preBody};
    return;
end
body = identityBody(preBody);

blk  = subBlock(body, 'stimulus_response_scalar');
resp = subBlock(blk, 'responses');

subjectId = jSubjectOf(body, {'element_id'});
harmonic  = harmonicFromResponseType(charAny(blk, {'response_type', 'responseType'}));
% [mean+F1 is derived from mean and F1] (Jess Haley, 2026-12-01): the
% writer's exact spelling
derived = strcmp(charAny(blk, {'response_type', 'responseType'}), 'mean+F1');
realPart  = numAny(resp, {'response_real', 'responseReal'});
% [unreadable responses are malformed] (Jess Haley, 2026-10-27): guards 1-3
unreadable = {};
if isempty(subjectId)
    unreadable{end+1} = 'no element_id edge';
end
if isempty(harmonic) && ~derived
    unreadable{end+1} = sprintf('response_type "%s" is not mean or F<n>', ...
        charAny(blk, {'response_type', 'responseType'}));
end
if isempty(realPart)
    unreadable{end+1} = 'no responses.response_real';
end
if ~isempty(unreadable)
    bodies = carryMalformed(preBody, body, unreadable);
    return;
end

% [response links: epoch rebuilt, control as input] (Jess Haley, 2026-10-27):
% the stimulator epoch is left unwritten when it is the response's own epoch
% (the round trip rebuilds it from `element_epochid`); one that differs is
% carried, as every stated one was before (carry-050).
srBlock = subBlock(body, 'stimulus_response');
stimEpoch = charAny(srBlock, {'stimulator_epochid', 'stimulatorEpochid'});
if ~strcmp(stimEpoch, charAny(srBlock, {'element_epochid', 'elementEpochid'}))
    % carry-register: carry-050
    did2.convert.reportNote('carried_as_v1', 'stimulus_response_scalar', ...
        char(did2.document.idOf(body)), ['[carry-050] unplaced: stimulus_response.stimulator_epochid ' ...
        '(differs from element_epochid)']);
    bodies = {preBody};
    return;
end
% the inputs, presentation then control, named back from their classes
[inputs, inputNames] = responseInputs(body);
if ~isequal(inputNames, did2.convert.inputEdgeNames(inputs, ...
        {'stimulus_presentation_id', 'stimulus_control_id'}))
    bodies = carryMalformed(preBody, body, {sprintf(['input edges %s do not rebuild ' ...
        'from the classes they point at: [input names rebuild from the input class]'], ...
        strjoin(inputNames, ', '))});
    return;
end

% [mean+F1 is derived from mean and F1]: the mean and F1 responses it is
% computed from, by the edges and epoch the writer gives all three
derivedFrom = {};
if derived
    [src, found] = did2.convert.tuningBatchIndex('meanPlusF1Sources', char(did2.document.idOf(body)));
    if ~found || numel(src.mean) ~= 1 || numel(src.f1) ~= 1
        nMean = 0; nF1 = 0;
        if found; nMean = numel(src.mean); nF1 = numel(src.f1); end
        % carry-register: carry-188 (kind malformed since Jess Haley's
        %   decision of 2026-12-02 in did-schema
        %   docs/plans/did_v2_go_forward_class_audit.md)
        did2.convert.reportNote('carried_as_v1', 'stimulus_response_scalar', ...
            char(did2.document.idOf(body)), sprintf(['[carry-188] malformed: a ''mean+F1'' ' ...
            'response whose sources are not one mean and one F1 response of the ' ...
            'batch (%d mean, %d F1 with its element, stimulator, presentation, ' ...
            'control and epoch, the F1 on its parameters document): [mean+F1 is ' ...
            'derived from mean and F1]'], nMean, nF1));
        bodies = {preBody};
        return;
    end
    derivedFrom = [src.mean, src.f1];
end

% GUARD 4 -- the epoch gate, read through the same reader epochMint mints from.
epochString = epochStringOf(body, 'stimulus_response.element_epochid');
epochDocId  = jEpochDocId(body);
if ~isempty(epochString) && isempty(epochDocId)
    bodies = {preBody};
    return;
end

% GUARD 5 -- the reading dimension must describe the value it indexes
% ([unreadable responses are malformed]).
stimid = numAny(resp, {'stimid'});
if ~isempty(stimid) && numel(stimid) ~= numel(realPart)
    bodies = carryMalformed(preBody, body, {sprintf('%d stimid for %d readings', ...
        numel(stimid), numel(realPart))});
    return;
end

% The value. Built by assignment so a cell-valued field cannot turn it into a
% struct array.
value = struct();
if ~derived
    value.harmonic = harmonic;   % a 'mean+F1' response is not one harmonic
end
value.real      = realPart;
value.imaginary = numAny(resp, {'response_imaginary', 'responseImaginary'});
control = struct();
cr = numAny(resp, {'control_response_real', 'controlResponseReal'});
ci = numAny(resp, {'control_response_imaginary', 'controlResponseImaginary'});
if ~isempty(cr); control.real = cr; end
if ~isempty(ci); control.imaginary = ci; end
if ~isempty(fieldnames(control)); value.control = control; end
if isempty(value.imaginary); value = rmfield(value, 'imaginary'); end

% one `stimulus` dimension over the readings, the stimid values a covariate
% along it (data_body AMENDMENT 6; the former `stimulus` key)
dims = [];
covs = [];
if ~isempty(stimid)
    % NCIT:C41210 "Stimulus" (Jess Haley, 2026-11-03, "Ok" to Claude's answers
    % on docs/V2_PLAN.md G96 batch 2)
    stimulusTerm = did2.convert.registeredTerm('NCIT:C41210', 'Stimulus');
    dims = did2.build.dimension(stimulusTerm, numel(stimid));
    covs = did2.build.covariate(stimulusTerm, 0, 'Value', double(stimid(:))');
end

% The time anchor: the epoch (revision 2) when its document exists, else the
% session ('during').
if ~isempty(epochDocId)
    % THE TIME MODEL (did-schema #306): the epoch's one time with no reading
    % (did2.convert.epochDuringTime); today's anchor names dev_local_time, the
    % writer's constant, with no reading on it (Proposed, not decided)
    anchor = did2.convert.epochDuringTime(epochDocId, jSid(body), ...
        'FoldedId', did2.convert.mintId('build:relative_time_reference'));
else
    anchor = jSessionAnchor(body, 'during');
end

[software, swId, execEnv] = jSoftwareFromApp(body);
[runDocs, osId, interpreterId] = jRunEntities(body, execEnv);
if isempty(swId)
    % [stimulus response with no app writes no software] (Decided by Jess
    % Haley, 2026-12-16, did-schema did_v2_go_forward_class_audit.md;
    % Waltham-Data-Science/did-schema#593): no software is named from a
    % constant; one note per such document keeps the count visible, as
    % jCalculation's for a calculator with no app.
    software = {};
    did2.convert.reportNote('calculation_software_not_recorded', ...
        'stimulus_response_scalar', char(did2.document.idOf(body)), ...
        noSoftwareDetail(body));
end

% The presentation, then the control ([response links: epoch rebuilt, control
% as input], Jess Haley, 2026-10-27; superseding "responses point at the
% presentation only" of [control as covariate], 2026-10-22): INPUTS, read
% above by responseInputs.

methodId = jDependency(body, 'stimulus_response_scalar_parameters_id');
methodOpt = {};
if isempty(methodId)
    % [data analysis is the general method]: the general term; the app, when
    % the v1 document names one, is the software (above)
    methodOpt = {'Method', did2.convert.registeredTerm('EDAM:operation_2945', 'Data analysis')};
else
    methodOpt = {'MethodId', methodId};
end

% [term picks batch 1] (1) (Decided by Jess Haley, 2026-11-03): the variable is
% the registered EMPTY:0000398 "neural response" ("stimulus response" before)
calc = jStatement(body, 'calculation', subjectId, ...
    did2.convert.registeredTerm('EMPTY:0000398', 'neural response'), value, ...
    'ValueKind', 'harmonic_component', ...
    'Dimensions', dims, 'Covariates', covs, ...
    'TimeReferenceIds', {did2.document.idOf(anchor)}, ...
    'InstrumentId', stimulatorEdge(body), ...
    'InputIds', [inputs, derivedFrom], ...
    'SoftwareId', swId, ...
    'OperatingSystemId', osId, ...
    'InterpreterId', interpreterId, ...
    methodOpt{:}, ...
    'Id', char(did2.document.idOf(body)));   % id preserved -> inbound references resolve

bodies = [{calc, anchor}, software, runDocs];

% The v1 `stimulus_control_id` edge: ONE note per response document this
% migrator converts, as Jess Haley 2026-10-22 decided ([covariate rules named],
% answer "A" to 6.4), so the note count stays the denominator. DETAIL 'input'
% when the edge is an input_id ([response links: epoch rebuilt, control as
% input], 2026-10-27), 'none' when it was empty; 'dropped' is no longer
% written.
controlDetail = 'none';
if ~isempty(jDependency(body, 'stimulus_control_id'))
    controlDetail = 'input';
end
did2.convert.reportNote('stimulus_control_id', 'stimulus_response_scalar', ...
    char(did2.document.idOf(body)), controlDetail);
end

function bodies = carryMalformed(preBody, body, why)
%CARRYMALFORMED Carry a response the migrator cannot read whole as v1, kind
%   malformed ([unreadable responses are malformed], Jess Haley, 2026-10-27),
%   citing the generic malformed row.
id = '';
if ~isempty(did2.document.idOf(body))
    id = char(did2.document.idOf(body));
end
if isempty(id)
    id = sourceIdText(preBody);
end
% carry-register: carry-100
did2.convert.reportNote('carried_as_v1', 'stimulus_response_scalar', id, ...
    ['[carry-100] malformed: ' strjoin(why, '; ')]);
bodies = {preBody};
end

function [ids, names] = responseInputs(body)
%RESPONSEINPUTS The response's input edges, presentation then control, with
%   their v1 names.
ids = {};
names = {};
for nm = {'stimulus_presentation_id', 'stimulus_control_id'}
    v = jDependency(body, nm{1});
    if ~isempty(v)
        ids{end+1} = v; %#ok<AGROW>
        names{end+1} = nm{1}; %#ok<AGROW>
    end
end
end

% ===================== helpers =============================================

function d = noSoftwareDetail(body)
%NOSOFTWAREDETAIL The note's DETAIL: whether the v1 `app` block is absent or
%   names no software (the wording jCalculation's note uses).
if isfield(body, 'app') && isstruct(body.app) && ~isempty(body.app)
    d = 'its v1 app block names no software, so no software_id is written';
else
    d = 'its v1 document has no app block, so no software_id is written';
end
end

function body = identityBody(preBody)
%IDENTITYBODY The raw v1 document with its identity where the builders read
%   it. A document with a `base` block is returned as it is. A pre-2023
%   document whose only identity block is the legacy `ndi_document` (and which
%   states an id) gets a `base` from it through jRawBody, as universalRenames'
%   wholesale move gave the migrator before the switch. A document with no
%   readable id is returned as it is, so it fails (or passes through) exactly
%   where it did on the renamed path.
body = preBody;
b = did2.convert.v1read.readBase(preBody);
if (strcmp(b.source, 'ndi_document') && any(strcmp(b.present, 'id'))) ...
        || (strcmp(b.source, 'base') && isfield(preBody, 'ndi_document'))
    % a block beside `base` is read as `base` too ([ndi_document read as
    % base], Jess Haley, 2026-10-31)
    body = jRawBody(preBody, 'stimulus_response_scalar');
end
end

function id = sourceIdText(preBody)
b = did2.convert.v1read.readBase(preBody);
id = b.id;
if ~ischar(id); id = ''; end
end

function v = epochStringOf(preBody, wantedSource)
%EPOCHSTRINGOF One NAMED source's epoch string, via the shared reader.
v = '';
hits = did2.validate.epochStrings(preBody);
for k = 1:numel(hits)
    if strcmp(hits(k).source, wantedSource)
        v = hits(k).value;
        return;
    end
end
end

function h = harmonicFromResponseType(rt)
%HARMONICFROMRESPONSETYPE 'mean' -> 0, 'F1' -> 1, 'F2' -> 2; [] when unparseable.
%   The inverse of the writer's derivation; anything else is not guessed.
h = [];
if isempty(rt)
    return;
end
rt = strtrim(lower(char(rt)));
if strcmp(rt, 'mean')
    h = 0;
    return;
end
if numel(rt) >= 2 && rt(1) == 'f'
    tail = rt(2:end);
    if all(isstrprop(tail, 'digit'))
        h = str2double(tail);
    end
end
end

function b = subBlock(bodyStruct, name)
b = struct();
if isstruct(bodyStruct) && isscalar(bodyStruct) && isfield(bodyStruct, name) ...
        && isstruct(bodyStruct.(name)) && isscalar(bodyStruct.(name))
    b = bodyStruct.(name);
end
end

function s = charAny(block, names)
%CHARANY First present name, as char (snake + camelCase: universalRenames
%   does not rename the sub-fields of a nested structure).
s = '';
for k = 1:numel(names)
    if isfield(block, names{k})
        v = block.(names{k});
        if ischar(v)
            s = v; return;
        elseif isstring(v) && isscalar(v)
            s = char(v); return;
        end
    end
end
end

function v = numAny(block, names)
%NUMANY First present name, value as-is ([] when absent).
v = [];
for k = 1:numel(names)
    if isfield(block, names{k})
        v = block.(names{k});
        return;
    end
end
end

function id = stimulatorEdge(body)
%STIMULATOREDGE The response's instrument, while a calculation still declares one.
%   [no rig edges on calculations] and [a response reaches its stimulator
%   through its presentation] (did-schema did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-11): "the response calculation writes no
%   `instrument_id`; the v1 rebuild takes `stimulator_id` from the
%   `instrument_id` of its input presentation" (every corpus v1 response's
%   stimulator_id equals its presentation's stimulus_element_id: 20211116 273
%   of 273, Soph 9,851 of 9,851). On a schema that still declares
%   `instrument_id` on every interaction the v1 stimulator_id is written there,
%   as before.
id = '';
if did2.convert.declaresEdge('calculation', 'instrument_id')
    id = jDependency(body, 'stimulator_id');
end
end
