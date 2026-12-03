function [out, found] = tuningBatchIndex(action, arg)
%TUNINGBATCHINDEX What the tuning and response migrators need to know about
%   OTHER v1 documents of the batch.
%
%   A per-document migrator is called with one body and cannot follow an edge.
%   Three decisions need what an edge names (Jess Haley, 2026-10-27, did-schema
%   V_eta_go_forward_class_audit.md):
%     [input names rebuild from the input class]  the class of the document an
%         input edge points at;
%     [tuning stimids rebuild]  a tuning curve's response (its readings'
%         `stimid`, and the presentation it names) and that presentation's
%         stimuli.
%   did2.convert.v1_to_v2 therefore indexes them before the first migrator
%   runs, as it does the presentations' generator settings for hartley_calc
%   (did2.convert.stimulusPresentationSpecs), and the migrators and their round
%   trips read them here.
%
%   did2.convert.tuningBatchIndex('reset')          forget all
%   did2.convert.tuningBatchIndex('load', BODIES)   index the v1 documents of
%       the cell BODIES (adds to what is held; v1_to_v2 resets first)
%   [CLS, FOUND] = did2.convert.tuningBatchIndex('class', ID)
%       the v1 class name of document ID, for the classes an input edge of a
%       tuning calculation or a response names (INPUT_CLASSES below)
%   [R, FOUND] = did2.convert.tuningBatchIndex('response', ID)
%       a v1 stimulus_response_scalar: R.stimid (its readings' stimulus
%       numbers, a row) and R.presentation_id
%   [S, FOUND] = did2.convert.tuningBatchIndex('presentation', ID)
%       a v1 stimulus_presentation: S, a cell of its stimuli's `parameters`
%       structs, in order (struct() for a stimulus with none)
%   [SRC, FOUND] = did2.convert.tuningBatchIndex('meanPlusF1Sources', ID)
%       for the v1 'mean+F1' response ID, the responses it is computed from
%       ([mean+F1 is derived from mean and F1], Decided by Jess Haley,
%       2026-12-01, did-schema did_v2_go_forward_class_audit.md;
%       did-schema#437): SRC.mean and SRC.f1, cellstrs of the ids of the
%       batch's 'mean' and 'F1' responses the writer computed it with. NDI
%       tuning_response.m compute_stimulus_response_scalar writes all three
%       in one call with the same element_id, stimulator_id,
%       stimulus_presentation_id, stimulus_control_id and element_epochid,
%       and the 'mean+F1' one with the F1 one's parameters document; so a
%       source is a response of that type with those four edges and epoch
%       (and, for F1, that parameters edge). FOUND is false when ID is not a
%       held response. The caller decides what other than one of each means.
%   [RID, FOUND] = did2.convert.tuningBatchIndex('curveResponse', ID)
%       for the v1 tuning curve ID (a stimulus_tuningcurve or a
%       tuningcurve_calc), the id its `stimulus_response_scalar_id` edge
%       names: the response the curve is built from ([a tuning curve from
%       mean+F1 names its calculation], Decided by Jess Haley, 2026-12-02,
%       did-schema did_v2_go_forward_class_audit.md). FOUND is false when ID
%       is not a held tuning curve or the curve names no response.
%
%   FOUND is false when ID is not in the index. Not found is never a pass: the
%   caller carries what it could not check.
%
%   See also did2.convert.tuningStimids, did2.convert.inputEdgeNames,
%            did2.convert.stimulusPresentationSpecs.

arguments
    action (1,:) char {mustBeMember(action, {'reset', 'load', 'class', 'response', ...
        'presentation', 'meanPlusF1Sources', 'curveResponse'})}
    arg = []
end

persistent classes responses presentations curves
if isempty(classes) || ~isa(classes, 'containers.Map') || ~isa(curves, 'containers.Map')
    classes = containers.Map('KeyType', 'char', 'ValueType', 'char');
    responses = containers.Map('KeyType', 'char', 'ValueType', 'any');
    presentations = containers.Map('KeyType', 'char', 'ValueType', 'any');
    curves = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
out = [];
found = false;
switch action
    case 'reset'
        classes = containers.Map('KeyType', 'char', 'ValueType', 'char');
        responses = containers.Map('KeyType', 'char', 'ValueType', 'any');
        presentations = containers.Map('KeyType', 'char', 'ValueType', 'any');
        curves = containers.Map('KeyType', 'char', 'ValueType', 'char');
    case 'load'
        bodies = arg;
        if isstruct(bodies); bodies = num2cell(bodies); end
        if ~iscell(bodies); return; end
        for k = 1:numel(bodies)
            b = bodies{k};
            if ischar(b) || (isstring(b) && isscalar(b))
                % a JSON body (v1_to_v2 accepts them): decoded only when it can
                % be one of the classes held here
                if ~mentionsAny(char(b))
                    continue;
                end
                try
                    b = jsondecode(char(b));
                catch
                    continue;
                end
            end
            [id, cls] = identity(b);
            if isempty(id) || ~any(strcmp(cls, INPUT_CLASSES()))
                continue;
            end
            classes(id) = cls;
            switch cls
                case 'stimulus_response_scalar'
                    responses(id) = responseOf(b);
                case 'stimulus_presentation'
                    presentations(id) = stimuliOf(b);
                case {'stimulus_tuningcurve', 'tuningcurve_calc'}
                    rid = curveResponseOf(b);
                    if ~isempty(rid)
                        curves(id) = rid;
                    end
            end
        end
    case 'class'
        id = char(arg);
        if ~isempty(id) && isKey(classes, id)
            out = classes(id);
            found = true;
        else
            out = '';
        end
    case 'response'
        id = char(arg);
        if ~isempty(id) && isKey(responses, id)
            out = responses(id);
            found = true;
        end
    case 'presentation'
        id = char(arg);
        if ~isempty(id) && isKey(presentations, id)
            out = presentations(id);
            found = true;
        end
    case 'curveResponse'
        id = char(arg);
        out = '';
        if ~isempty(id) && isKey(curves, id)
            out = curves(id);
            found = true;
        end
    case 'meanPlusF1Sources'
        id = char(arg);
        out = struct('mean', {{}}, 'f1', {{}});
        if isempty(id) || ~isKey(responses, id)
            return;
        end
        found = true;
        r = responses(id);
        ids = keys(responses);
        for k = 1:numel(ids)
            if strcmp(ids{k}, id); continue; end
            c = responses(ids{k});
            if ~sameRun(r, c); continue; end
            if strcmp(c.response_type, 'mean')
                out.mean{end+1} = ids{k};
            elseif strcmp(c.response_type, 'F1') && strcmp(c.parameters_id, r.parameters_id)
                out.f1{end+1} = ids{k};
            end
        end
end
end

function tf = sameRun(a, b)
%SAMERUN Two responses of one compute_stimulus_response_scalar call: the
%   same element, stimulator, presentation, control and element epoch.
tf = strcmp(a.element_id, b.element_id) && strcmp(a.stimulator_id, b.stimulator_id) ...
    && strcmp(a.presentation_id, b.presentation_id) ...
    && strcmp(a.control_id, b.control_id) ...
    && strcmp(a.element_epochid, b.element_epochid) ...
    && ~isempty(a.element_id) && ~isempty(a.presentation_id);
end

function c = INPUT_CLASSES()
%INPUT_CLASSES The v1 classes an input edge of a tuning calculation or a
%   stimulus response names (did2.convert.inputEdgeNames).
c = {'stimulus_response_scalar', 'stimulus_tuningcurve', 'tuningcurve_calc', ...
    'stimulus_presentation', 'contrasttuning_calc', 'contrast_tuning_calc', ...
    'control_stimulus_ids'};
end

function tf = mentionsAny(s)
tf = false;
names = INPUT_CLASSES();
for k = 1:numel(names)
    if contains(s, names{k})
        tf = true;
        return;
    end
end
end

function [id, cls] = identity(b)
id = '';
cls = '';
if ~isstruct(b) || ~isscalar(b)
    return;
end
try
    st = did2.convert.v1read.readStamp(b);
    cls = char(st.class_name);
    bs = did2.convert.v1read.readBase(b);
    if ischar(bs.id)
        id = bs.id;
    end
catch
    id = '';
end
end

function rid = curveResponseOf(b)
%CURVERESPONSEOF The id a tuning curve's stimulus_response_scalar_id edge names
%   ('' when it names none, or more than one).
rid = '';
try
    deps = did2.convert.v1read.readDependsOn(b);
    hit = deps(strcmp({deps.name}, 'stimulus_response_scalar_id'));
    if isscalar(hit) && ~isempty(hit.document_id)
        rid = char(hit.document_id);
    end
catch
end
end

function r = responseOf(b)
r = struct('stimid', [], 'presentation_id', '', 'element_id', '', ...
    'stimulator_id', '', 'control_id', '', 'parameters_id', '', ...
    'response_type', '', 'element_epochid', '');
edgeField = {'stimulus_presentation_id', 'presentation_id'; ...
    'element_id', 'element_id'; 'stimulator_id', 'stimulator_id'; ...
    'stimulus_control_id', 'control_id'; ...
    'stimulus_response_scalar_parameters_id', 'parameters_id'};
try
    deps = did2.convert.v1read.readDependsOn(b);
    for k = 1:numel(deps)
        hit = find(strcmp(edgeField(:, 1), deps(k).name), 1);
        if ~isempty(hit)
            r.(edgeField{hit, 2}) = char(deps(k).document_id);
        end
    end
catch
end
if isfield(b, 'stimulus_response_scalar') && isstruct(b.stimulus_response_scalar) ...
        && isscalar(b.stimulus_response_scalar) ...
        && isfield(b.stimulus_response_scalar, 'response_type') ...
        && (ischar(b.stimulus_response_scalar.response_type) ...
        || (isstring(b.stimulus_response_scalar.response_type) ...
        && isscalar(b.stimulus_response_scalar.response_type)))
    r.response_type = char(b.stimulus_response_scalar.response_type);
end
if isfield(b, 'stimulus_response') && isstruct(b.stimulus_response) ...
        && isscalar(b.stimulus_response) ...
        && isfield(b.stimulus_response, 'element_epochid') ...
        && ischar(b.stimulus_response.element_epochid)
    r.element_epochid = b.stimulus_response.element_epochid;
end
if isfield(b, 'stimulus_response_scalar') && isstruct(b.stimulus_response_scalar) ...
        && isscalar(b.stimulus_response_scalar) ...
        && isfield(b.stimulus_response_scalar, 'responses') ...
        && isstruct(b.stimulus_response_scalar.responses) ...
        && isscalar(b.stimulus_response_scalar.responses) ...
        && isfield(b.stimulus_response_scalar.responses, 'stimid')
    s = b.stimulus_response_scalar.responses.stimid;
    if isnumeric(s)
        r.stimid = reshape(double(s), 1, []);
    end
end
end

function c = stimuliOf(b)
c = {};
if ~isfield(b, 'stimulus_presentation') || ~isstruct(b.stimulus_presentation)
    return;
end
blk = b.stimulus_presentation;
if ~isscalar(blk); blk = blk(1); end
if ~isfield(blk, 'stimuli'); return; end
st = blk.stimuli;
if isstruct(st)
    st = num2cell(reshape(st, 1, []));
end
if ~iscell(st); return; end
c = cell(1, numel(st));
for k = 1:numel(st)
    p = struct();
    s = st{k};
    if isstruct(s) && isscalar(s) && isfield(s, 'parameters') && isstruct(s.parameters) ...
            && ~isempty(s.parameters)
        p = s.parameters(1);
    end
    c{k} = p;
end
end
