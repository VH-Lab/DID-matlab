function [v1, spec] = stimulus_response_scalar(bodies, ctx)
%STIMULUS_RESPONSE_SCALAR Rebuild a v1 `stimulus_response_scalar` from what
%   did2.convert.migrators_j.stimulus_response_scalar emitted for it.
%
%   [V1, SPEC] = did2.convert.roundtrip.stimulus_response_scalar(BODIES). V1 is
%   the response in NDI's v1 shape (stimulus_response_scalar.json +
%   stimulus_response.json + base.json at the locked NDI-matlab `main`,
%   3cb19a8, as ndi.app.stimulus.tuning_response/compute_stimulus_response_scalar
%   writes it). BODIES is one of:
%
%   CONVERTED: the `calculation` with the `harmonic_component` value kind, its
%   time anchor, its software (and run) entities, and, when the caller passes
%   it, the epoch entity the anchor names (epochMint mints it; it is not a
%   pass-1 document):
%     base.id, session_id, datestamp     the calculation (rebuildBase)
%     depends_on, in the order NDI's template merge gives it (names sorted):
%       element_id                       entity_id
%       stimulator_id                    instrument_id
%       stimulus_control_id,             the input_id edges, each named from
%       stimulus_presentation_id         the class of the document it points
%                                        at (did2.convert.inputEdgeNames; the
%                                        writer's order, presentation then
%                                        control, when that is not in the
%                                        batch): Decided by Jess Haley,
%                                        2026-10-27 [response links: epoch
%                                        rebuilt, control as input], [input
%                                        names rebuild from the input class];
%                                        '' when absent
%       stimulus_response_scalar_parameters_id  method_id
%     (the spike-times input)            NOT a v1 edge: the input_id the batch
%                                        pass adds ([response computed from
%                                        the spike times], Jess Haley,
%                                        2026-11-12), the spike-times
%                                        observation of the unit for the
%                                        epoch (did2.convert.
%                                        isSpikeTimesObservation: its
%                                        subject a sorted unit), read from
%                                        BODIES or CTX and rebuilt as no edge;
%                                        it is what the parameters' isspike is
%                                        rebuilt from
%     stimulus_response.element_epochid  the epoch entity's local_identifier
%                                        when the anchor names it; '' when the
%                                        anchor is the session; NOT REBUILT
%                                        when the anchor names an epoch that is
%                                        not in BODIES (the round trip reports
%                                        it lost)
%     stimulus_response.stimulator_epochid  the element_epochid
%                                        ([response links: epoch rebuilt,
%                                        control as input]: one that differs
%                                        is carried, carry-050)
%     stimulus_response_scalar.response_type   'mean' for harmonic 0, else
%                                        'F<harmonic>' (the writer's rule);
%                                        'mean+F1' for a value with no
%                                        harmonic whose response inputs are
%                                        one mean and one F1 response ([mean+F1
%                                        is derived from mean and F1], Jess
%                                        Haley, 2026-12-01; those inputs are
%                                        no v1 edge)
%     stimulus_response_scalar.responses       value.real / imaginary /
%                                        control.real / control.imaginary, and
%                                        stimid from the `stimulus` covariate
%                                        along the reading dimension; each as a
%                                        column, the shape jsondecode gives a
%                                        JSON list
%
%   PASSED THROUGH: one `stimulus_response_scalar` document (a guard of the
%   migrator handed it back; v1_to_v2 padded and stamped it): the document
%   itself, its session edge read back into base.session_id and its
%   creation_timestamp into base.datestamp (v1_to_v2's outbound renames).
%
%   [V1, SPEC] = did2.convert.roundtrip.stimulus_response_scalar(BODIES, CTX),
%   in the whole-batch round trip (did2.convert.roundtrip.wholeBatch;
%   [whole-batch round trip], Jess Haley, 2026-10-27): the epoch the anchor
%   names is minted by a batch pass (did2.convert.epochMint), which also
%   re-arms this migrator with the epoch and appends the epoch anchor it
%   returns, so neither is among this source's own documents. An anchor or
%   its referent that is not among BODIES is read from CTX, the index of the
%   final batch, by the id the edge names; it is read, never placed (Test code
%   run 41322059537: 20211116's 273 responses failed, the sample losing
%   element_epochid and stimulator_epochid "t00001", rebuilt '').
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.stimulus_response_scalar.

arguments
    bodies cell
    ctx = []
end

spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), 'stimulus_response_scalar')
    v1 = passedThrough(bodies{1});
    return;
end

used = false(1, numel(bodies));
calc = [];
for k = 1:numel(bodies)
    b = bodies{k};
    if strcmp(classNameOf(b), 'calculation') && ~isempty(did2.document.blockOf(b, 'harmonic_component'))
        calc = b;
        used(k) = true;
        break;
    end
end
if isempty(calc)
    spec.unplaced{end+1} = 'no harmonic_component calculation was emitted';
    return;
end
[base, ~] = rebuildBase(calc);

anchorIds = edgeIds(calc, 'time_reference_id');
roleIds = [edgeIds(calc, 'software_id'), edgeIds(calc, 'operating_system_id'), ...
    edgeIds(calc, 'interpreter_id')];
referent = '';
for k = 1:numel(bodies)
    if used(k); continue; end
    id = idOf(bodies{k});
    if any(strcmp(id, anchorIds)) && strcmp(classNameOf(bodies{k}), 'relative_time_reference')
        r = edgeIds(bodies{k}, 'referent_id');
        if ~isempty(r); referent = r{1}; end
        used(k) = true;
    elseif any(strcmp(id, roleIds)) && strcmp(classNameOf(bodies{k}), 'entity')
        used(k) = true;
    elseif strcmp(classNameOf(bodies{k}), 'assertion') ...
            && any(strcmp(firstId(edgeIds(bodies{k}, 'entity_id')), roleIds))
        used(k) = true;   % a software version (jSoftware), from an `app` block
    end
end
swIds = edgeIds(calc, 'software_id');
if isscalar(swIds)
    % [software components are named as their repo calls them] (Jess Haley,
    % 2026-12-11): a component's program, its version and the "part of"
    % relation are the same `app` block's
    [~, ~, ~, used] = softwareProgram(bodies, used, swIds{1}, '');
end
if isempty(referent) && ~isempty(anchorIds)
    % the anchor is not among this source's documents: the whole batch's
    a = ctxDoc(ctx, anchorIds{1});
    if ~isempty(a) && any(strcmp(classNameOf(a), {'relative_time_reference', 'relative_reference'}))
        r = edgeIds(a, 'referent_id');
        if ~isempty(r); referent = r{1}; end
    end
end
epochString = [];
if isempty(referent) || strcmp(referent, base.session_id)
    epochString = '';
else
    for k = 1:numel(bodies)
        if used(k) || ~strcmp(idOf(bodies{k}), referent)
            continue;
        end
        [lid, ok] = getIn(did2.document.blockOf(bodies{k}, 'entity'), 'local_identifier');
        if strcmp(classNameOf(bodies{k}), 'entity') && ok
            epochString = char(lid);
            used(k) = true;
        end
    end
    if isempty(epochString)
        % an epoch a batch pass minted: read from the whole batch
        e = ctxDoc(ctx, referent);
        [lid, ok] = getIn(did2.document.blockOf(e, 'entity'), 'local_identifier');
        if ~isempty(e) && strcmp(classNameOf(e), 'entity') && ok
            epochString = char(lid);
        end
    end
end
inputs = edgeIds(calc, 'input_id');
% [response computed from the spike times] (Jess Haley, 2026-11-12): the
% spike-times input has no v1 edge; it is set apart before the others are
% named back (inputEdgeNames names by position where the class gives no name)
% A spike-times input is a unit's train: its subject is a sorted unit,
% read from BODIES or CTX ([spike times share one variable, the subject
% decides], Jess Haley, 2026-11-30)
isSpikeIn = false(1, numel(inputs));
subjectOf = @(id) docIn(bodies, ctx, id);
for k = 1:numel(inputs)
    hit = find(strcmp(cellfun(@idOf, bodies, 'UniformOutput', false), inputs{k}), 1);
    if ~isempty(hit)
        isSpikeIn(k) = did2.convert.isSpikeTimesObservation(bodies{hit}, subjectOf);
        if isSpikeIn(k)
            used(hit) = true;   % read for the response, placed by its own source
            % and so is the time the train names: on the time model's schema
            % that is the epoch's shared time ([shared times have
            % content-derived ids], Jess Haley, 2026-12-02), which the batch
            % holds once and may list with this source
            for t = edgeIds(bodies{hit}, 'time_reference_id')
                th = find(strcmp(cellfun(@idOf, bodies, 'UniformOutput', false), t{1}), 1);
                if ~isempty(th); used(th) = true; end
            end
        end
    else
        isSpikeIn(k) = did2.convert.isSpikeTimesObservation(ctxDoc(ctx, inputs{k}), subjectOf);
    end
end
inputs = inputs(~isSpikeIn);
% [mean+F1 is derived from mean and F1] (Decided by Jess Haley, 2026-12-01,
% did-schema did_v2_go_forward_class_audit.md; did-schema#437): a response
% input (another stimulus response) is no v1 edge; a response with no
% harmonic whose response inputs are one 'mean' and one 'F1' response, in
% that order, is the v1 'mean+F1' response
isResponseIn = false(1, numel(inputs));
inputTypes = repmat({''}, 1, numel(inputs));
for k = 1:numel(inputs)
    [r, found] = did2.convert.tuningBatchIndex('response', inputs{k});
    hit = find(strcmp(cellfun(@idOf, bodies, 'UniformOutput', false), inputs{k}), 1);
    if found
        isResponseIn(k) = true;
        inputTypes{k} = r.response_type;
    elseif ~isempty(hit) && strcmp(classNameOf(bodies{hit}), 'calculation') ...
            && ~isempty(did2.document.blockOf(bodies{hit}, 'harmonic_component'))
        isResponseIn(k) = true;
    end
    if isResponseIn(k) && ~isempty(hit)
        used(hit) = true;   % read for the response, placed by its own source
    end
end
responseInputTypes = inputTypes(isResponseIn);
inputs = inputs(~isResponseIn);
for k = find(~used)
    spec.unplaced{end+1} = sprintf('emitted document %d (%s) has no role in a stimulus response', ...
        k, classNameOf(bodies{k}));
end

inputNames = did2.convert.inputEdgeNames(inputs, ...
    {'stimulus_presentation_id', 'stimulus_control_id'});
inputOf = @(nm) firstId(inputs(strcmp(inputNames, nm)));
names = {'element_id', 'stimulator_id', 'stimulus_control_id', ...
    'stimulus_presentation_id', 'stimulus_response_scalar_parameters_id'};
% [a response reaches its stimulator through its presentation] (did-schema
% did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11): "the response
% calculation writes no `instrument_id`; the v1 rebuild takes `stimulator_id`
% from the `instrument_id` of its input presentation". A response that still
% names its instrument (one migrated before the edge left `calculation`) is
% read as it is.
stimulator = firstId(edgeIds(calc, 'instrument_id'));
if isempty(stimulator) && ~isempty(inputOf('stimulus_presentation_id'))
    pres = docIn(bodies, ctx, inputOf('stimulus_presentation_id'));
    if ~isempty(pres)
        stimulator = firstId(edgeIds(pres, 'instrument_id'));
        if isempty(stimulator)
            % a presentation still in its v1 shape (pass 1 hands it on; the
            % NDI second pass decomposes it) names its stimulator by
            % `stimulus_element_id`, which the decision found equal to the
            % response's v1 stimulator_id in every corpus response
            stimulator = firstId(edgeIds(pres, 'stimulus_element_id'));
        end
    end
end
values = {firstId(edgeIds(calc, 'entity_id')), stimulator, ...
    inputOf('stimulus_control_id'), inputOf('stimulus_presentation_id'), ...
    firstId(edgeIds(calc, 'method_id'))};
known = {'stimulus_presentation_id', 'stimulus_control_id'};
for k = 1:numel(inputs)
    if ~any(strcmp(inputNames{k}, known)) ...
            || sum(strcmp(inputNames, inputNames{k})) > 1
        spec.unplaced{end+1} = sprintf('input %s (%s) has no place in a v1 response', ...
            inputs{k}, inputNames{k});
    end
end

v1.document_class = struct('class_name', 'stimulus_response_scalar');
v1.depends_on = struct('name', names, 'value', values);
v1.base = struct('id', base.id, 'session_id', base.session_id, ...
    'datestamp', base.datestamp);
sr = struct();
if ischar(epochString)
    sr.element_epochid = epochString;
    sr.stimulator_epochid = epochString;   % the response's own epoch
end
v1.stimulus_response = sr;

value = kindCellOf(calc, 'harmonic_component');
h = numberOf(getIn(value, 'harmonic'));
responseType = '';
if isequal(h, 0)
    responseType = 'mean';
elseif ~isempty(h)
    responseType = sprintf('F%d', h);
end
if isempty(h) && isequal(responseInputTypes, {'mean', 'F1'})
    responseType = 'mean+F1';   % [mean+F1 is derived from mean and F1]
elseif ~isempty(responseInputTypes)
    spec.unplaced{end+1} = sprintf(['response inputs (%s) have no place in a v1 ' ...
        'response unless it states no harmonic and they are one mean and one F1 ' ...
        'response ([mean+F1 is derived from mean and F1])'], strjoin(responseInputTypes, ', '));
end
responses = struct();
responses.stimid = column(stimidOf(calc));
responses.response_real = column(getIn(value, 'real'));
responses.response_imaginary = column(getIn(value, 'imaginary'));
responses.control_response_real = column(getIn(value, 'control', 'real'));
responses.control_response_imaginary = column(getIn(value, 'control', 'imaginary'));
v1.stimulus_response_scalar = struct('response_type', responseType, ...
    'responses', responses);
end

% ===================== helpers =========================================

function v = stimidOf(calc)
%STIMIDOF The `stimulus` covariate along the reading dimension (0).
v = [];
covs = asCell(getIn(did2.document.blockOf(calc, 'data'), 'covariates'));
if isempty(covs)
    covs = asCell(getIn(did2.document.blockOf(calc, 'statement'), 'covariates'));
end
for k = 1:numel(covs)
    c = covs{k};
    [node, name] = termParts(getIn(c, 'variable'));
    along = getIn(c, 'along');
    if iscell(along); along = cell2mat(along); end
    % NCIT:C41210 "Stimulus" since 2026-11-03 (the label 'stimulus' before)
    if (strcmpi(name, 'stimulus') || strcmpi(node, 'NCIT:C41210')) ...
            && isnumeric(along) && isequal(double(along), 0)
        v = itemNumbers(c);
        return;
    end
end
end

function v = column(x)
%COLUMN A numeric list in the shape jsondecode gives it: N x 1 (a scalar
%   stays a scalar, an empty stays empty).
v = x;
if iscell(v) && all(cellfun(@(e) isnumeric(e) && isscalar(e), v))
    v = cell2mat(v);
end
if isnumeric(v) || islogical(v)
    v = double(v);
    if numel(v) > 1
        v = v(:);
    end
end
end

function id = firstId(ids)
id = '';
if ~isempty(ids)
    id = ids{1};
end
end

function b = docIn(bodies, ctx, id)
% the document of base.id ID in BODIES, else in the batch index CTX; []
b = [];
for k = 1:numel(bodies)
    if strcmp(idOf(bodies{k}), id)
        b = bodies{k};
        return;
    end
end
b = ctxDoc(ctx, id);
end

function id = idOf(body)
id = '';
[v, ok] = getIn(did2.document.blockOf(body, 'base'), 'id');
if ok
    id = char(v);
end
end

function v1 = passedThrough(body)
%PASSEDTHROUGH A passed-through v1 document as v1 stated it: v1_to_v2 moved
%   base.session_id onto a `session_id` edge on the way out; read it back.
v1 = body;
sid = char(did2.convert.sessionOf(body));
if isfield(v1, 'depends_on') && isstruct(v1.depends_on) && ~isempty(v1.depends_on)
    keep = true(1, numel(v1.depends_on));
    for k = 1:numel(v1.depends_on)
        keep(k) = ~strcmp(char(v1.depends_on(k).name), 'session_id');
    end
    v1.depends_on = v1.depends_on(keep);
end
if isfield(v1, 'base') && isstruct(v1.base) && ~isfield(v1.base, 'session_id') && ~isempty(sid)
    v1.base.session_id = sid;
end
% and renamed base.datestamp to creation_timestamp
if isfield(v1, 'base') && isstruct(v1.base) && isfield(v1.base, 'creation_timestamp') ...
        && ~isfield(v1.base, 'datestamp')
    v1.base.datestamp = v1.base.creation_timestamp;
    v1.base = rmfield(v1.base, 'creation_timestamp');
end
end
