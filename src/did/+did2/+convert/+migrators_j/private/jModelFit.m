function bodies = jModelFit(preBody, blk, inputEdges)
%JMODELFIT A v1 curve fit (`fitcurve`, `vmspikefit`) as did-schema #88's
%   `calculation` whose value kind is
%   `model_fit` (#73 review item 68, decided 2026-09-29: "fitcurve -> a
%   standalone model_fit data type ... model_fit + model_fit_calculation ...  (pre-#88)
%   no subject -> refused").
%
%   BODIES = jModelFit(PREBODY, BLK, INPUTEDGES). BLK is the v1 fit block
%   ({fit_name, fit_equation, fit_parameters, fit_parameter_names,
%   fit_independent_variable_names, fit_dependent_variable_names, fit_sse,
%   fit_sse_perpoint, fit_constraints, fit_data}); INPUTEDGES the v1 edge names
%   whose ids become `input_id`.
%
%   value: model (fit_name, a label), equation, coefficients[] {variable:
%   the named parameter, value}, constraints[] {variable, value},
%   independent_variables[] / dependent_variable (the names), goodness {sse,
%   sse_per_point}, input_field / output_field (fit_data).
%
%   CARRIES EVERY FIT whole as v1 TODAY (returns {PREBODY} with one
%   `carried_as_v1` note), for one of two reasons, checked in this order:
%     1. the document has no subject, its own or its input's (decided: "no
%        subject -> refused"; [a fit is about its input's subject]): carry-136
%        (fitcurve) / carry-137 (vmspikefit), as before;
%     2. no table of [free-text fits by a table per fit] (Decided by Jess
%        Haley, 2026-12-04, did-schema did_v2_go_forward_class_audit.md) maps
%        its fit type yet, and none exists: carry-199 (fitcurve, Decided by
%        Jess Haley, 2026-12-05 [fitcurve carried until its table]) /
%        carry-200 (vmspikefit, [free-text fits by a table per fit]), kind
%        `needs_mapping`. Built for did-schema #478.
%   The `model_fit` calculation below (coefficients named by labels, with no
%   `symbol`) is therefore NOT REACHED. It is kept, unreached, for the fit
%   types a table will map: the table names each coefficient's term and
%   symbol, and the rest of the fold (equation, goodness, inputs, software,
%   method) is what a mapped fit is expected to reuse.
%
%   (Until 2026-10-29 a document with no subject was a silent passthrough the
%   v1 tombstone validated.) A missing
%   operating system no longer passes it through: `operating_system_id` is
%   OPTIONAL (Jess Haley, 2026-10-21 [calculation-os-optional]), so the edge is
%   omitted, never invented.

bodies = {preBody};
subjectId = jSubjectOf(preBody, {'element_id', 'subject_id'});
reason = '';
if isempty(subjectId)
    % [a fit is about its input's subject] (Decided by Jess Haley, 2026-11-10):
    % a fit with no element_id or subject_id of its own is about what its input
    % is about. v1_to_v2 indexed the batch (did2.convert.fitInputSubjects),
    % which follows INPUTEDGES to that document and takes its subject; never
    % the session.
    [subjectId, reason] = did2.convert.fitInputSubjects('get', preBody, inputEdges);
end
if isempty(subjectId)
    % [one folder, final classes only] (Jess Haley, 2026-10-29, did-schema
    % V_eta_go_forward_class_audit.md): a retire class's v2 file is deleted once
    % no v1 document passes through under it, so this document, refused on
    % purpose, is carried whole as v1 with a note ([passthrough stays v1], Jess
    % Haley, 2026-10-24) instead of passing through silently. Register rows
    % carry-136 (fitcurve) and carry-137 (vmspikefit) cover it, narrowed by [a
    % fit is about its input's subject] to a fit whose input chain names none.
    stamp = did2.convert.v1read.readStamp(preBody);
    tag = '[carry-136]';
    if strcmp(stamp.class_name, 'vmspikefit'); tag = '[carry-137]'; end
    % carry-register: carry-136 carry-137
    did2.convert.reportNote('carried_as_v1', stamp.class_name, jCarryId(preBody), ...
        [tag ' awaiting_home: no element_id or subject_id, so no calculation subject: ' ...
        'its input names none (' reason ') ([a fit is about its input''s subject])']);
    return;
end

% NO TABLE MAPS A FIT TYPE YET, SO THE FIT IS CARRIED. Decided by Jess Haley,
% 2026-12-04 [free-text fits by a table per fit] (did-schema
% did_v2_go_forward_class_audit.md): "a free-text model fit is mapped by a table
% keyed by fit type, symbol to registered term ...; a fit outside the table
% (every `vmspikefit` until a writer is found) is carried as v1 and counted";
% and 2026-12-05 [fitcurve carried until its table]: "until [free-text fits by
% a table per fit]'s table maps a fit type, a v1 `fitcurve` is carried whole as
% v1 and counted". No table exists yet, so every fit that has a subject is
% carried here: register rows carry-199 (fitcurve) and carry-200 (vmspikefit),
% kind `needs_mapping`. The source goes on untouched (nothing is lost) and the
% carried_as_v1 note is the count; DETAIL names the fit's v1 name and equation
% so the fit types a table must map can be seen. The no-subject carry above
% (carry-136 / carry-137) is checked first, as before.
stamp = did2.convert.v1read.readStamp(preBody);
tag = '[carry-199]';
decision = '[fitcurve carried until its table]';
if strcmp(stamp.class_name, 'vmspikefit')
    tag = '[carry-200]';
    decision = '[free-text fits by a table per fit]';
end
% carry-register: carry-199 carry-200
did2.convert.reportNote('carried_as_v1', stamp.class_name, jCarryId(preBody), ...
    sprintf(['%s needs_mapping: no table of [free-text fits by a table per fit] ' ...
    'maps this fit type yet (fit_name ''%s'', fit_equation ''%s'') (%s)'], ...
    tag, charOf(blk, 'fit_name'), charOf(blk, 'fit_equation'), decision));
return;

% NOT REACHED until a table maps a fit type (above): the model_fit calculation,
% coefficients named by labels. Kept for the fold a mapped fit will reuse.
[software, swId, execEnv] = jSoftwareFromApp(preBody, 'RequireSession', true);
[runDocs, osId, interpreterId] = jRunEntities(preBody, execEnv);

v = struct();
nm = charOf(blk, 'fit_name');
if ~isempty(nm); v.model = jLabel(nm); end
eq = charOf(blk, 'fit_equation');
if ~isempty(eq); v.equation = eq; end
p = numOf(blk, 'fit_parameters');
names = splitNames(charOf(blk, 'fit_parameter_names'));
if ~isempty(p)
    c = cell(1, numel(p));
    for k = 1:numel(p)
        label = sprintf('parameter %d', k);
        if k <= numel(names); label = names{k}; end
        c{k} = coefficient(jLabel(label), p(k));
    end
    v.coefficients = did2.build.list(c{:});
end
ind = splitNames(charOf(blk, 'fit_independent_variable_names'));
if ~isempty(ind)
    c = cellfun(@(n) struct('variable', jLabel(n)), ind, 'UniformOutput', false);
    v.independent_variables = did2.build.list(c{:});
end
dep = splitNames(charOf(blk, 'fit_dependent_variable_names'));
if ~isempty(dep)
    v.dependent_variable = struct('variable', jLabel(dep{1}));
end
cons = {};
if isfield(blk, 'fit_constraints') && isstruct(blk.fit_constraints)
    for k = 1:numel(blk.fit_constraints)
        cn = charOf(blk.fit_constraints(k), 'fit_constraint_name');
        cv = numOf(blk.fit_constraints(k), 'fit_constraint_value');
        if ~isempty(cn) && isscalar(cv)
            cons{end+1} = coefficient(jLabel(cn), cv); %#ok<AGROW>
        end
    end
end
if ~isempty(cons); v.constraints = did2.build.list(cons{:}); end
g = struct();
sse = numOf(blk, 'fit_sse');
if isscalar(sse); g.sse = sse; end
spp = numOf(blk, 'fit_sse_perpoint');
if isscalar(spp); g.sse_per_point = spp; end
if ~isempty(fieldnames(g)); v.goodness = g; end
if isfield(blk, 'fit_data') && isstruct(blk.fit_data)
    fi = charOf(blk.fit_data, 'input_data_field');
    if ~isempty(fi); v.input_field = fi; end
    fo = charOf(blk.fit_data, 'output_data_field');
    if ~isempty(fo); v.output_field = fo; end
end
value = did2.build.composite('model_fit', 'value', v);

inputs = {};
for k = 1:numel(inputEdges)
    id = jDependency(preBody, inputEdges{k});
    if ~isempty(id); inputs{end+1} = id; end %#ok<AGROW>
end
anchor = jSessionAnchor(preBody, 'during');
if isempty(swId)
    [software, swId] = jSoftware(char(jFirst(nm, 'curve fit')), '', '', jSid(preBody), jStamp(preBody));
end
% [data analysis is the general method] (Decided by Jess Haley, 2026-10-30,
% did-schema V_eta_go_forward_class_audit.md; docs/V2_PLAN.md G29): a generic
% fit's method term is OBI:0200072 "curve fitting data transformation", as
% contrast_sensitivity_calc and the tuning fits write it (jCalculation); the
% fit's model is its value's `model`, the fitter its software.
fitting = jMethod(did2.convert.registeredTerm('OBI:0200072', ...
    'curve fitting data transformation'));
calc = jStatement(preBody, 'calculation', subjectId, ...
    ... % BAO:0000625 "curve fit model", by node: [variable terms batch 1]
    ... % (Jess Haley, 2026-11-19; 'model fit' before)
    did2.convert.registeredTerm('BAO:0000625', 'curve fit model'), value, ...
    'Fields', struct('method', fitting), ...
    'TimeReferenceIds', {did2.document.idOf(anchor)}, 'InputIds', inputs, ...
    'SoftwareId', swId, 'OperatingSystemId', osId, 'InterpreterId', interpreterId, ...
    'Id', char(did2.document.idOf(preBody)), 'ValueKind', 'model_fit');
bodies = [{calc, anchor}, software, runDocs];
end

function c = coefficient(variable, x)
% a coefficient or constraint: in the new numeric shape the list item
% {variable, numeric} ([one shape for measured numbers], plan section 8,
% answer 5: "unit optional, empty for migrated fits since v1 states none"),
% as did2.build.fitEntry writes it; in the old shape {variable, value}
if strcmp(did2.build.numericShape(), 'new')
    c = struct('variable', variable, 'numeric', x);
else
    c = struct('variable', variable, 'value', x);
end
end

function s = jFirst(a, b)
s = a;
if isempty(s); s = b; end
end

function s = charOf(b, name)
s = '';
if isstruct(b) && isfield(b, name)
    x = b.(name);
    if ischar(x); s = strtrim(x); elseif isstring(x) && isscalar(x); s = strtrim(char(x)); end
end
end

function v = numOf(b, name)
% A number, as the source stored it: numeric, or TEXT -- the NDI template types
% fit_sse as a string (did-schema's fitcurve tombstone keeps that), so '12.5'
% is read as 12.5. Text that is not a number reads as absent, never as NaN.
v = [];
if ~(isstruct(b) && isfield(b, name)) || isempty(b.(name))
    return;
end
x = b.(name);
if isnumeric(x)
    v = double(x(:)');
elseif ischar(x) || (isstring(x) && isscalar(x))
    d = str2double(x);
    if isfinite(d); v = d; end
end
end

function c = splitNames(s)
c = {};
if isempty(s); return; end
c = regexp(strtrim(s), '[\s,]+', 'split');
c = c(~cellfun(@isempty, c));
end
