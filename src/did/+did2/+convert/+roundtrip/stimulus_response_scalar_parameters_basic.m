function [v1, spec] = stimulus_response_scalar_parameters_basic(bodies, ctx)
%STIMULUS_RESPONSE_SCALAR_PARAMETERS_BASIC Rebuild a v1
%   `stimulus_response_scalar_parameters_basic` from what the migration made of
%   it.
%
%   [V1, SPEC] = did2.convert.roundtrip.stimulus_response_scalar_parameters_basic(BODIES).
%   V1 is the parameters document in NDI's v1 shape
%   (stimulus_response_scalar_parameters_basic.json +
%   stimulus_response_scalar_parameters.json + base.json at the locked
%   NDI-matlab `main`, 3cb19a8, as ndi.app.stimulus.tuning_response writes it:
%   the six knobs, by vlt.data.var2struct). BODIES is one of:
%
%   PASSED THROUGH (pass 1): one `stimulus_response_scalar_parameters_basic`
%   document, the migrator's passthrough as v1_to_v2 padded and stamped it:
%   the document itself, its session edge read back into base.session_id and
%   its creation_timestamp into base.datestamp.
%
%   CONVERTED (did2.convert.resolveResponseParameters): the `method` document
%   (id preserved), optionally with the harmonic_component calculations whose
%   `method_id` names it (the responses that use it):
%     base.id, session_id, datestamp     the method (rebuildBase)
%     base.name                          the method's `name`, when it has one
%                                        ([v1 name goes to the class's own
%                                        name field])
%     the knobs                          each `method.parameters` entry, its
%                                        variable named back to the v1 knob
%                                        through the name table
%                                        (did2.convert.tuningNames; Decided by
%                                        Jess Haley, 2026-10-27 [parameter
%                                        names map by table]): its quantity
%                                        value, or its text
%     prestimulus_time                   not written when v1 held [] (no
%                                        baseline period): rebuilt absent
%     temporalfreqfunc                   not written when it is the writer's
%                                        fixed 'ndi.fun.stimulustemporalfrequency'
%                                        ([fixed writer values not written],
%                                        Jess Haley, 2026-11-03): rebuilt so
%     prestimulus_normalization          not written when v1 held [] (since
%                                        2026-11-03, the same decision):
%                                        rebuilt []; written 0 before
%                                        ([empty response settings] "c"):
%                                        rebuilt 0, and a v1 [] counts as
%                                        equal to it (SPEC.same; Decided by
%                                        Jess Haley, 2026-10-27 [empty
%                                        prestimulus normalization is zero]:
%                                        "count `[]` and `0` as the same value
%                                        for this one setting")
%     isspike                            not written when the responses that
%                                        use the method are converted
%                                        ([response computed from the spike
%                                        times], Jess Haley, 2026-11-12):
%                                        rebuilt 1 when they list their unit's
%                                        spike-times observation as an input
%                                        (did2.convert.isSpikeTimesObservation;
%                                        value kind `time`), 0 when they do
%                                        not (the input is continuous); not
%                                        rebuilt when they disagree, or when
%                                        no response using it is in BODIES or
%                                        CTX. A method no converted response
%                                        uses stated it as a parameter until
%                                        [isspike no longer built] (Jess
%                                        Haley, 2026-11-30): such a document
%                                        that states an isspike value is now
%                                        carried as v1 (compared as itself);
%                                        a method migrated before then that
%                                        states it is read as before
%     freq_response                     NOT a parameter: the batch pass checks
%                                        it against the harmonic of the
%                                        responses that use the method. Rebuilt
%                                        from those responses when BODIES holds
%                                        them and they agree; otherwise not
%                                        rebuilt (reported lost)
%
%   [V1, SPEC] = ...(BODIES, CTX), in the whole-batch round trip
%   (did2.convert.roundtrip.wholeBatch; [whole-batch round trip], Jess Haley,
%   2026-10-27): the responses that use this method are OTHER sources'
%   documents, so they are read from CTX, the index of the final batch, as the
%   documents whose method_id names this method (read, never placed). Test
%   code run 41322059537: all 273 of 20211116 failed, the sample losing
%   freq_response 0.
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.stimulus_response_scalar_parameters_basic,
%            did2.convert.resolveResponseParameters.

arguments
    bodies cell
    ctx = []
end

CLASS = 'stimulus_response_scalar_parameters_basic';
spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), CLASS)
    v1 = passedThrough(bodies{1});
    return;
end

used = false(1, numel(bodies));
m = [];
for k = 1:numel(bodies)
    if strcmp(classNameOf(bodies{k}), 'method')
        m = bodies{k};
        used(k) = true;
        break;
    end
end
if isempty(m)
    spec.unplaced{end+1} = 'no method document was emitted';
    return;
end
[base, ~] = rebuildBase(m);

% the responses that use this method: their harmonic is the v1 freq_response,
% and whether they list a spike-times input is the v1 isspike
harmonics = [];
spiking = false(1, 0);
userIdx = [];
for k = 1:numel(bodies)
    if used(k); continue; end
    b = bodies{k};
    if strcmp(classNameOf(b), 'calculation') && ~isempty(did2.document.blockOf(b, 'harmonic_component')) ...
            && isequal(edgeIds(b, 'method_id'), {base.id})
        used(k) = true;
        % [mean+F1 is derived from mean and F1] (Jess Haley, 2026-12-01): a
        % derived response uses the F1 response's parameters document; it
        % says nothing of its freq_response or isspike
        if did2.convert.isDerivedResponse(b)
            continue;
        end
        h = numberOf(getIn(kindCellOf(b, 'harmonic_component'), 'harmonic'));
        if ~isempty(h)
            harmonics(end+1) = h; %#ok<AGROW>
        end
        userIdx(end+1) = k; %#ok<AGROW>
    end
end
bodyIds = baseIds(bodies);   % read once: hasSpikeInput looks inputs up by id
for k = userIdx
    [spiking(end+1), obsAt] = hasSpikeInput(bodies{k}, bodies, ctx, bodyIds); %#ok<AGROW>
    used(obsAt) = true;   % the spike-times observation read for it
end
% ... and, in the whole batch, the responses of other sources (CTX)
for k = ctxReferrers(ctx, base.id)
    b = ctx.docs{k};
    if strcmp(classNameOf(b), 'calculation') && ~isempty(did2.document.blockOf(b, 'harmonic_component')) ...
            && isequal(edgeIds(b, 'method_id'), {base.id}) ...
            && ~did2.convert.isDerivedResponse(b)
        h = numberOf(getIn(kindCellOf(b, 'harmonic_component'), 'harmonic'));
        if ~isempty(h)
            harmonics(end+1) = h; %#ok<AGROW>
        end
        spiking(end+1) = hasSpikeInput(b, {}, ctx, {}); %#ok<AGROW>
    end
end
for k = find(~used)
    spec.unplaced{end+1} = sprintf('emitted document %d (%s) has no role in a parameters document', ...
        k, classNameOf(bodies{k}));
end

blk = struct();
entries = asCell(getIn(did2.document.blockOf(m, 'method'), 'parameters'));
for k = 1:numel(entries)
    e = entries{k};
    [~, name] = termParts(getIn(e, 'variable'));
    if isempty(name)
        spec.unplaced{end+1} = sprintf('method parameter %d names no variable', k);
        continue;
    end
    [field, inTable] = did2.convert.tuningNames('v1', name);
    if ~inTable
        spec.unplaced{end+1} = sprintf('method parameter "%s" is not in the name table', name);
        continue;
    end
    [q, hasQ] = itemNumbers(e);
    [t, hasT] = getIn(e, 'text');
    if hasT && ~isempty(t)
        blk.(field) = char(t);
    elseif hasQ && ~isempty(q)
        blk.(field) = q;
    else
        spec.unplaced{end+1} = sprintf('method parameter "%s" has no quantity or text', name);
    end
end
% [fixed writer values not written] (Decided by Jess Haley, 2026-11-03): a
% setting the migration left out because it was the writer's fixed default is
% written back: `temporalfreqfunc` 'ndi.fun.stimulustemporalfrequency', an
% empty `prestimulus_normalization`
if ~isfield(blk, 'temporalfreqfunc')
    blk.temporalfreqfunc = 'ndi.fun.stimulustemporalfrequency';
end
if ~isfield(blk, 'prestimulus_normalization')
    blk.prestimulus_normalization = [];
end
% [response computed from the spike times] (Jess Haley, 2026-11-12): isspike,
% when the method does not state it, is rebuilt from its responses' inputs
if ~isfield(blk, 'isspike') && ~isempty(spiking)
    if all(spiking)
        blk.isspike = 1;
    elseif ~any(spiking)
        blk.isspike = 0;
    else
        spec.unplaced{end+1} = sprintf(['%d of the %d responses using this method ' ...
            'list a spike-times input: isspike cannot be rebuilt'], nnz(spiking), numel(spiking));
    end
end
if ~isempty(harmonics)
    if all(harmonics == harmonics(1))
        blk.freq_response = harmonics(1);
    else
        spec.unplaced{end+1} = 'the responses using this method state different harmonics';
    end
end

v1.document_class = struct('class_name', CLASS);
v1.base = struct('id', base.id, 'session_id', base.session_id, ...
    'datestamp', base.datestamp);
% [v1 name goes to the class's own name field] (Jess Haley, 2026-10-27):
% resolveResponseParameters writes a non-empty v1 base.name to method.name
methodName = fieldText(did2.document.blockOf(m, 'method'), 'name');
if ~isempty(methodName)
    v1.base.name = methodName;
end
v1.(CLASS) = blk;
% [empty prestimulus normalization is zero] (Jess Haley, 2026-10-27): for this
% one setting a v1 [] and the v2 0 are the same value (the writer gives them
% one meaning: tuning_response.m, "[] or 0) No normalization")
spec.same(end+1) = struct('path', [CLASS '.prestimulus_normalization'], ...
    'fn', @(a, b) (isempty(a) && isnumeric(b) && isscalar(b) && b == 0) ...
        || (isnumeric(a) && isscalar(a) && a == 0 && isempty(b)), ...
    'why', '[empty prestimulus normalization is zero] (Jess Haley, 2026-10-27)');
end

% ===================== helpers =========================================

function [tf, at] = hasSpikeInput(calc, bodies, ctx, bodyIds)
%HASSPIKEINPUT Does the response CALC list a spike-times observation
%   (did2.convert.isSpikeTimesObservation) as an input? AT are the positions
%   in BODIES of the ones found there (read from CTX otherwise).
%   A spike-times observation is a unit's train: its subject is a sorted
%   unit, read from BODIES or CTX ([spike times share one variable, the
%   subject decides], Jess Haley, 2026-11-30).
%   BODYIDS are the base ids of BODIES (baseIds), read once by the caller:
%   reading them here, per input of each response, was responses x inputs x
%   bodies (VH-Lab/DID-matlab#685).
tf = false;
at = [];
subjectOf = @(sid) subjectDocIn(bodies, ctx, sid, bodyIds);
for id = edgeIds(calc, 'input_id')
    k = find(strcmp(bodyIds, id{1}), 1);
    found = ~isempty(k);
    if found && did2.convert.isSpikeTimesObservation(bodies{k}, subjectOf)
        tf = true;
        at(end+1) = k; %#ok<AGROW>
    end
    if ~found && did2.convert.isSpikeTimesObservation(ctxDoc(ctx, id{1}), subjectOf)
        tf = true;
    end
end
end

function b = subjectDocIn(bodies, ctx, id, bodyIds)
% the document of base.id ID in BODIES (whose ids are BODYIDS), else in the
% batch index CTX; []
k = find(strcmp(bodyIds, id), 1);
if ~isempty(k)
    b = bodies{k};
    return;
end
b = ctxDoc(ctx, id);
end

function ids = baseIds(bodies)
% the base id of each of BODIES, as hasSpikeInput compared them
ids = cell(1, numel(bodies));
for k = 1:numel(bodies)
    ids{k} = fieldText(did2.document.blockOf(bodies{k}, 'base'), 'id');
end
end

function v1 = passedThrough(body)
%PASSEDTHROUGH A passed-through v1 document as v1 stated it (v1_to_v2's
%   outbound renames undone: the session edge, creation_timestamp).
v1 = body;
sid = char(did2.convert.sessionOf(body));
if isfield(v1, 'depends_on') && isstruct(v1.depends_on)
    if ~isempty(v1.depends_on)
        keep = true(1, numel(v1.depends_on));
        for k = 1:numel(v1.depends_on)
            keep(k) = ~strcmp(char(v1.depends_on(k).name), 'session_id');
        end
        v1.depends_on = v1.depends_on(keep);
    end
    if isempty(v1.depends_on)
        v1 = rmfield(v1, 'depends_on');   % v1 writes no depends_on here
    end
end
if isfield(v1, 'base') && isstruct(v1.base) && ~isfield(v1.base, 'session_id') && ~isempty(sid)
    v1.base.session_id = sid;
end
if isfield(v1, 'base') && isstruct(v1.base) && isfield(v1.base, 'creation_timestamp') ...
        && ~isfield(v1.base, 'datestamp')
    v1.base.datestamp = v1.base.creation_timestamp;
    v1.base = rmfield(v1.base, 'creation_timestamp');
end
end
