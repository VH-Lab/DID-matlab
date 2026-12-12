function [v1, spec] = tuningInverse(bodies, leafClass, v1Class, methodName, family, resultBlock, inputs)
%TUNINGINVERSE Rebuild a v1 tuning calculator document from what
%   did2.convert.migrators_j.private.jCalculation emitted when it CONVERTED it.
%
%   [V1, SPEC] = tuningInverse(BODIES, LEAFCLASS, V1CLASS, METHODNAME, FAMILY,
%   RESULTBLOCK, INPUTS): the calculation LEAFCLASS and its run entities
%   (calcParts) give the identity, `app` and input_parameters; the result
%   block RESULTBLOCK is rebuilt for FAMILY by tuningBlock ('oridir',
%   'contrast', 'sf', 'tf'), rawCurveBlock ('stimulus') or csfBlock ('csf',
%   RESULTBLOCK is the calculator's own block).
%
%   depends_on, in the writers' order: element_id (the calculation's
%   entity_id), then the input_id edges named by INPUTS:
%     'stimulus_tuningcurve_id'      one input (ndi.calc.vis.* tuning fits)
%     'stimulus_response_scalar_id'  one input (ndi.calc.stimulus.tuningcurve)
%     'csf'                          jCalculation's order [response,
%                                    contrast tunings..., presentation] as
%                                    ndi.calc.vis.contrast_sensitivity writes
%                                    them: stimulus_presentation_id,
%                                    stimulus_response_scalar_id,
%                                    contrasttuning_id_1..N
%   Only the order of the inputs is kept in v2, not their v1 names. Decided
%   by Jess Haley, 2026-10-27 [input names rebuild from the input class]
%   (did-schema V_eta_go_forward_class_audit.md): each single-input name is
%   rebuilt from the class of the document the input points at
%   (did2.convert.inputEdgeNames, from the batch index), the writer's name
%   when that document is not in the batch. The migrator carries a document
%   whose names do not rebuild ([carry-100] malformed).
%
%   THE OTHER 2026-10-27 DECISIONS read back here (Jess Haley):
%     [tuning fits use curve fitting now]   calcParts 'Tuning': the method's
%                 own parameters ('function', 'response transform') are not
%                 v1 settings; the rest are named back by the table
%                 ([parameter names map by table]);
%     [absolute-value fits are fit entries] (Decided by Jess Haley,
%                 2026-10-28)  the calculation's model_fit entries with
%                 response_transform 'absolute value' are the SF / TF
%                 `abs.fit_<model>` blocks (tuningBlock's ABSFITS);
%     [interpolated values are a list] (2026-10-30)  the calculation's
%                 'absolute value' interpolated_values entry is `abs.fitless`
%                 (tuningBlock's ABSFITLESS);
%     [absolute-value fits are a second calculation] (2026-10-27, superseded
%                 by the two above; the migrator no longer writes it)  a
%                 second calculation (calcParts' ABSLEAF) is still read as
%                 the `abs` block, so a batch migrated before reads back; a
%                 field of `abs` stated both there and on the calculation is
%                 unplaced;
%     [tuning log in notes]   tuningcurve_calc.log is the statement's notes;
%     [varied properties are conditions by V2 name]   tuningcurve_calc's
%                 stim_property_list is the conditions, named back by the
%                 table;
%     [tuning best value is a condition] (2026-10-28)   the conditions of
%                 the variables the v1 `selection` setting selects as `best`
%                 are not stim_property_list: the log (the notes) and that
%                 setting already hold them; each must be the value the log
%                 states (did2.convert.tuningBestValues). Since [tuning
%                 selection rule stated once] (2026-11-09) the migrator
%                 writes no '<V2 name> selection' = 'best' parameter, so the
%                 best variables are read from the setting; such a parameter
%                 in a batch migrated before must name the same variables;
%     [tuning stated value is a condition] (2026-11-11)   the conditions of
%                 the properties the v1 `selection` setting fixes at a number
%                 (exact_number) are not stim_property_list: that setting,
%                 written back unchanged, holds them; each must be the number
%                 it states (did2.convert.tuningStatedValues);
%     [tuning stimids rebuild]   rawCurveBlock rebuilds stimid and
%                 stimulus_presentation_number (did2.convert.tuningStimids).

[v1, leaf, ins, spec, absLeaf] = calcParts(bodies, leafClass, v1Class, methodName, ...
    'Tuning', true, 'Table', ~strcmp(family, 'csf'));
if isempty(leaf)
    return;
end
% [a tuning curve from mean+F1 names its calculation] (Decided by Jess Haley,
% 2026-12-02, did-schema did_v2_go_forward_class_audit.md): a fit family's
% last input, when it is the mean+F1 response, is the source the curve names,
% not a v1 edge; it restates properties.response_type 'mean+F1'
meanPlusF1 = '';
if ~any(strcmp(family, {'stimulus', 'csf'}))
    [ins, meanPlusF1, bad] = meanPlusF1Input(ins, leaf);
    spec.unplaced = [spec.unplaced, bad];
end
absFitless = struct();
absFits = struct();
switch family
    case 'stimulus'
        own = struct();
        if isfield(v1, v1Class); own = v1.(v1Class); end
        responseId = '';
        if ~isempty(ins); responseId = ins{1}; end
        [blk, bad] = rawCurveBlock(leaf, own, responseId);
        % [depends on name not written when it equals the edge] (Decided by
        % Jess Haley, 2026-11-12): input_parameters.depends_on.name is left
        % out when it names the curve's own response edge, so it is the
        % same as that edge's name ([restated values checked], as the
        % calculator block's inner depends_on copy below)
        if ~strcmp(v1Class, resultBlock) && ischar(inputs) ...
                && strcmp(inputs, 'stimulus_response_scalar_id') && ~isempty(ins)
            whyName = ['input_parameters.depends_on.name restates the curve''s ' ...
                'stimulus_response_scalar_id edge ([depends on name not written when ' ...
                'it equals the edge], Jess Haley, 2026-11-12)'];
            for pth = {'.input_parameters.depends_on.name', '.input_parameters.depends_on(1).name'}
                spec.equivalents(end+1) = struct('path', [v1Class pth{1}], ...
                    'values', {{'stimulus_response_scalar_id'}}, 'why', whyName);
            end
        end
        % [display label compared loosely] (Decided by Jess Haley,
        % 2026-11-10, did-schema did_v2_go_forward_class_audit.md): the
        % migration does not write v1 input_parameters.independent_label; it
        % is rebuilt from the curve's registered variable name(s), the label
        % rawCurveBlock rebuilds, unless the configuration (migrated before)
        % still holds it as a parameter. Only a calculator's own block holds
        % it (tuningcurve_calc); a bare stimulus_tuningcurve (the
        % tuning_response app's) has no input_parameters
        if ~strcmp(v1Class, resultBlock) ...
                && ~(isfield(own, 'input_parameters') && isstruct(own.input_parameters) ...
                && isfield(own.input_parameters, 'independent_label')) ...
                && isfield(blk, 'independent_variable_label')
            lbl = blk.independent_variable_label;
            if iscell(lbl) && isscalar(lbl); lbl = lbl{1}; end
            if ischar(lbl) && ~isempty(lbl)
                if ~isfield(v1, v1Class) || ~isstruct(v1.(v1Class)); v1.(v1Class) = struct(); end
                if ~isfield(v1.(v1Class), 'input_parameters') ...
                        || ~isstruct(v1.(v1Class).input_parameters)
                    v1.(v1Class).input_parameters = struct();
                end
                v1.(v1Class).input_parameters.independent_label = lbl;
            end
        end
        whyLabel = ['a display label rebuilt from the registered variable name is ' ...
            'the same when it differs from v1''s only in letter case or in ''_'' ' ...
            'versus space, part by part at the '','' the writer splits at ' ...
            '([display label compared loosely], Jess Haley, 2026-11-10)'];
        if ~strcmp(v1Class, resultBlock)
            spec.same(end+1) = struct('path', [v1Class '.input_parameters.independent_label'], ...
                'fn', @sameDisplayLabel, 'why', whyLabel);
        end
        spec.same(end+1) = struct('path', [resultBlock '.independent_variable_label'], ...
            'fn', @sameDisplayLabel, 'why', whyLabel);
    case 'csf'
        [blk, bad] = csfBlock(leaf);
        % [contrast sensitivity from mean+F1 names its calculation] (Decided
        % by Jess Haley, 2026-12-03, did-schema
        % did_v2_go_forward_class_audit.md): no response type is written when
        % the response input (the first, v1 stimulus_response_scalar_id) is
        % the mean+F1 response; it restates response_type 'mean+F1'
        if ~isempty(ins) && ~isfield(kindCellOf(leaf, 'contrast_sensitivity'), 'response_type')
            [r, found] = did2.convert.tuningBatchIndex('response', ins{1});
            if found && strcmp(r.response_type, 'mean+F1')
                blk.response_type = 'mean+F1';
            end
        end
    otherwise
        [blk, bad, absFitless, absFits] = tuningBlock(leaf, family);
end
spec.unplaced = [spec.unplaced, bad];
if ~isempty(meanPlusF1)
    blk.properties.response_type = meanPlusF1;
end
if ~isempty(absLeaf)
    if any(strcmp(family, {'sf', 'tf'}))
        [ab, bad] = tuningBlock(absLeaf, family);
        spec.unplaced = [spec.unplaced, cellfun(@(x) ['abs: ' x], bad, ...
            'UniformOutput', false)];
        blk.abs = ab;
    else
        spec.unplaced{end+1} = sprintf('an absolute-value calculation has no place in a %s', v1Class);
    end
end
% [interpolated values are a list] and [absolute-value fits are fit entries]:
% the calculation's |response| entries are v1 `abs`, fitless first, then the
% fits, in the writers' order (NDIcalc-vis-matlab spatial_frequency_tuning.m)
absOut = struct();
if ~isempty(fieldnames(absFitless))
    absOut.fitless = absFitless;
end
fns = fieldnames(absFits);
for k = 1:numel(fns)
    absOut.(fns{k}) = absFits.(fns{k});
end
fns = fieldnames(absOut);
for k = 1:numel(fns)
    if isfield(blk, 'abs') && isfield(blk.abs, fns{k})
        spec.unplaced{end+1} = sprintf(['abs.%s is stated twice: on the calculation ' ...
            '(response_transform ''absolute value'') and on a second calculation'], fns{k}); %#ok<AGROW>
    else
        if ~isfield(blk, 'abs'); blk.abs = struct(); end
        blk.abs.(fns{k}) = absOut.(fns{k});
    end
end
% [spelling is notation] (Jess Haley, 2026-10-26): a recognised
% response_units spelling comes back as its registered term's name; the v1
% spelling is the same thing when it is that term's name or one of its
% registry `synonyms` (sameTermSpelling)
whyUnits = ['equivalent spellings of one registered term are the same thing ' ...
    '([spelling is notation], Jess Haley, 2026-10-26); the migrator writes the ' ...
    'term, its spellings are the term''s registry synonyms'];
switch family
    case 'csf'
        unitPaths = {};
    case 'stimulus'
        unitPaths = {[resultBlock '.response_units']};
    case {'sf', 'tf'}
        unitPaths = {[resultBlock '.properties.response_units'], ...
            [resultBlock '.abs.properties.response_units']};
    otherwise
        unitPaths = {[resultBlock '.properties.response_units']};
end
for k = 1:numel(unitPaths)
    spec.same(end+1) = struct('path', unitPaths{k}, 'fn', @sameTermSpelling, ...
        'why', whyUnits);
end
if strcmp(family, 'oridir')
    % [hotelling spellings are one field] (Jess Haley, 2026-10-27): the
    % template's `hotelling2test` and the writer's `Hotelling2Test` are one
    % field; the round trip writes back the spelling v1 used
    spec.spellings = struct('paths', {{[resultBlock '.vector.Hotelling2Test'], ...
        [resultBlock '.vector.hotelling2test']}}, ...
        'why', '[hotelling spellings are one field] (Jess Haley, 2026-10-27)');
    % [bandwidth accepted, not stored] (Decided by Jess Haley, 2026-12-01,
    % did-schema did_v2_go_forward_class_audit.md; did-schema#435): v1
    % `vector.bandwidth` is not written; it is computed from the stored half
    % points (did2.convert.oridirBandwidth), so a v1 bandwidth equal to that
    % is restated, and one v1 did not write is not invented
    if isfield(blk, 'vector') && isstruct(blk.vector) && ~isfield(blk.vector, 'bandwidth') ...
            && isfield(blk.vector, 'half_low') && isfield(blk.vector, 'half_high')
        lo = blk.vector.half_low;
        hi = blk.vector.half_high;
        bw = did2.convert.oridirBandwidth(lo, hi);
        if ~isempty(bw)
            % [bandwidth accepted within 1e-12] (Decided by Jess Haley,
            % 2026-12-02, the same document): the v1 value is restated when
            % the migrator accepted it, i.e. within a relative 1e-12 of the
            % computation (Inf and NaN exactly), so the round trip and the
            % migrator apply one rule
            spec.equivalents(end+1) = struct('path', [resultBlock '.vector.bandwidth'], ...
                'values', {{bw, @(v) acceptedBandwidth(lo, hi, v)}}, ...
                'why', ['computed from the stored half points: ' ...
                'Inf when either is NaN, else log2(half_high/half_low) ' ...
                '([bandwidth accepted, not stored], Jess Haley, 2026-12-01), ' ...
                'within a relative 1e-12 when finite ([bandwidth accepted ' ...
                'within 1e-12], Jess Haley, 2026-12-02)']);
        end
    end
end
if strcmp(family, 'stimulus')
    % [tuning log in notes], [varied properties are conditions by V2 name]
    % (Jess Haley, 2026-10-27): the calculator's own block
    ownV1 = struct();
    if isfield(v1, v1Class); ownV1 = v1.(v1Class); end
    [extraOwn, bad] = curveOwnBlock(leaf, ownV1);
    spec.unplaced = [spec.unplaced, bad];
    if ~isempty(fieldnames(extraOwn)) && ~strcmp(v1Class, resultBlock)
        own = struct();
        if isfield(v1, v1Class); own = v1.(v1Class); end
        fns = fieldnames(extraOwn);
        for k = 1:numel(fns)
            own.(fns{k}) = extraOwn.(fns{k});
        end
        v1.(v1Class) = own;
    elseif ~isempty(fieldnames(extraOwn))
        spec.unplaced{end+1} = sprintf('notes or conditions have no place in a %s', v1Class);
    end
end
if isfield(v1, resultBlock)
    own = v1.(resultBlock);
    fns = fieldnames(blk);
    for k = 1:numel(fns)
        own.(fns{k}) = blk.(fns{k});
    end
    blk = own;
end
v1.(resultBlock) = blk;

entity = edgeIds(leaf, 'entity_id');
names = {'element_id'};
values = {''};
if isscalar(entity)
    values = entity;
else
    spec.unplaced{end+1} = sprintf('%d entity_id edges', numel(entity));
end
if strcmp(inputs, 'csf')
    if numel(ins) >= 2
        names = [names, {'stimulus_presentation_id', 'stimulus_response_scalar_id'}, ...
            arrayfun(@(k) sprintf('contrasttuning_id_%d', k), 1:numel(ins) - 2, ...
            'UniformOutput', false)];
        values = [values, ins(end), ins(1), ins(2:end - 1)];
    elseif ~isempty(ins)
        spec.unplaced{end+1} = 'one input_id: the response and the presentation are both written';
    end
else
    rebuiltNames = did2.convert.inputEdgeNames(ins, {inputs});
    for k = 1:numel(ins)
        if isempty(rebuiltNames{k})
            spec.unplaced{end+1} = sprintf('input_id %s has no v1 edge name', ins{k}); %#ok<AGROW>
            continue;
        end
        names{end+1} = rebuiltNames{k}; %#ok<AGROW>
        values{end+1} = ins{k}; %#ok<AGROW>
    end
end
v1.depends_on = struct('name', names, 'value', values);

% the inner copy of the edges in the calculator block: left unwritten only when
% each entry restated the top-level edge of its name ([restated values
% checked], Jess Haley, 2026-10-26; jCalculation innerDependsOnDiffers)
why = ['the calculator block''s inner depends_on copy restates a top-level ' ...
    'edge ([restated values checked], Jess Haley, 2026-10-26)'];
for k = 1:numel(names)
    spec.equivalents(end+1) = struct('path', sprintf('%s.depends_on(%d).name', v1Class, k), ...
        'values', {names}, 'why', why);
    spec.equivalents(end+1) = struct('path', sprintf('%s.depends_on(%d).value', v1Class, k), ...
        'values', {values}, 'why', why);
end
end

function [own, bad] = curveOwnBlock(leaf, ownV1)
%CURVEOWNBLOCK tuningcurve_calc's `log` (the statement's notes) and
%   `stim_property_list` (its conditions, named back through
%   did2.convert.tuningNames), as the writer stores them and jsondecode reads
%   them: names a cell column, values a column (one name: a 1 x 1 cell and a
%   scalar). OWNV1 is the calculator block calcParts rebuilt (its
%   input_parameters).
%   The conditions of a `best` selection ([tuning best value is a condition],
%   Jess Haley, 2026-10-28) are not in stim_property_list: one per selection,
%   else listed in BAD. Since [calculator gaps closed] (2) (Jess Haley,
%   2026-12-11) the value is not compared with the log in the notes: no code
%   extracts a value from `notes`. Which variables are best-selected is read
%   from the v1 `selection` setting ([tuning selection rule stated once],
%   Jess Haley, 2026-11-09: the rule is stated once, there); a '<V2 name>
%   selection' = 'best' method parameter (written before that decision) must
%   name the same variables. The conditions of an exact_number selection's
%   property ([tuning stated value is a condition], Jess Haley, 2026-11-11)
%   are not in stim_property_list either: each must be the number the
%   `selection` setting states (did2.convert.tuningStatedValues).
own = struct();
bad = {};
notes = getIn(did2.document.blockOf(leaf, 'statement'), 'notes');
if ischar(notes) || isstring(notes)
    % the v1 label's line, when the notes end with one, is not the log
    % ([tuning axes named from the varied property], did2.convert.tuningLabelNote)
    notes = did2.convert.tuningLabelNote('read', notes);
end
if (ischar(notes) || isstring(notes)) && ~isempty(char(notes))
    own.log = char(notes);
end
% [calculator gaps closed] (2) (Decided by Jess Haley, 2026-12-11, did-schema
% did_v2_go_forward_class_audit.md): the log stays verbatim in `notes` and is
% copied back word for word, but no code extracts a value from `notes`: the
% best selections are read from the v1 `selection` setting only (the log is
% not handed over), and the value each chose is its condition, read at
% migration from the v1 log (jCalculation), not compared with the notes here
props = did2.convert.tuningBestValues(getIn(ownV1, 'input_parameters'), '');
best = cell(1, numel(props));
for k = 1:numel(props)
    [best{k}, found] = did2.convert.tuningNames('v2', props{k});
    if ~found
        bad{end+1} = sprintf('best selection of "%s": no v2 name in the table', props{k}); %#ok<AGROW>
        best{k} = props{k};
    end
end
rules = bestRuleVariables(leaf);
if ~isempty(rules) && ~isequal(sort(lower(rules)), sort(lower(best)))
    bad{end+1} = sprintf(['the method''s best-selection parameters (%s) are not the ' ...
        'setting''s best selections (%s)'], strjoin(rules, ', '), strjoin(best, ', '));
end
% [tuning stated value is a condition] (Jess Haley, 2026-11-11): the
% conditions of the properties an exact_number selection fixes at a number are
% not stim_property_list either; each must be the number the setting states
[sprops, svalues, whyStated] = did2.convert.tuningStatedValues(getIn(ownV1, 'input_parameters'));
stated2 = cell(1, numel(sprops));
for k = 1:numel(sprops)
    [stated2{k}, found] = did2.convert.tuningNames('v2', sprops{k});
    if ~found
        bad{end+1} = sprintf('exact_number selection of "%s": no v2 name in the table', sprops{k}); %#ok<AGROW>
        stated2{k} = sprops{k};
    end
end
if ~isempty(whyStated)
    bad{end+1} = sprintf('exact_number selection: %s', whyStated);
end
statedSeen = nan(1, numel(stated2));
bestSeen = nan(1, numel(best));
conds = asCell(getIn(did2.document.blockOf(leaf, 'statement'), 'conditions'));
names = {};
values = [];
for k = 1:numel(conds)
    [~, v2] = termParts(getIn(conds{k}, 'variable'));
    [v1Name, found] = did2.convert.tuningNames('v1', v2);
    q = numberOf(itemNumbers(conds{k}));
    if ~found || isempty(q)
        bad{end+1} = sprintf('condition "%s" is not a tuning property', v2); %#ok<AGROW>
        continue;
    end
    ix = find(strcmpi(v2, best), 1);
    if ~isempty(ix)
        if ~isnan(bestSeen(ix))
            bad{end+1} = sprintf('two conditions of the best-selected "%s"', v2); %#ok<AGROW>
        end
        bestSeen(ix) = q;
        continue;
    end
    ix = find(strcmpi(v2, stated2), 1);
    if ~isempty(ix)
        if ~isnan(statedSeen(ix))
            bad{end+1} = sprintf('two conditions of the exact_number-selected "%s"', v2); %#ok<AGROW>
        end
        statedSeen(ix) = q;
        continue;
    end
    names{end+1, 1} = v1Name; %#ok<AGROW>
    values(end+1, 1) = q; %#ok<AGROW>
end
if ~isempty(names)
    own.stim_property_list = struct('names', {names}, 'values', values);
end
if isempty(whyStated)
    for k = 1:numel(stated2)
        if isnan(statedSeen(k))
            bad{end+1} = sprintf('the exact_number selection of "%s" has no condition', ...
                stated2{k}); %#ok<AGROW>
        elseif svalues(k) ~= statedSeen(k)
            bad{end+1} = sprintf('condition %s = %.17g is not the %.17g the selection states', ...
                stated2{k}, statedSeen(k), svalues(k)); %#ok<AGROW>
        end
    end
end
for k = 1:numel(best)
    if isnan(bestSeen(k))
        bad{end+1} = sprintf('the best selection of "%s" has no condition', best{k}); %#ok<AGROW>
    end
end
end

function best = bestRuleVariables(leaf)
%BESTRULEVARIABLES The v2 variables a '<name> selection' = 'best' method
%   parameter names ([tuning best value is a condition]; no longer written
%   since [tuning selection rule stated once], read for a batch migrated
%   before).
best = {};
entries = asCell(getIn(did2.document.blockOf(leaf, 'interaction'), 'method', 'parameters'));
for k = 1:numel(entries)
    [~, name] = termParts(getIn(entries{k}, 'variable'));
    t = regexp(name, '^(.+) selection$', 'tokens', 'once');
    if isempty(t) || ~strcmp(char(getIn(entries{k}, 'text')), 'best')
        continue;
    end
    [~, found] = did2.convert.tuningNames('v1', t{1});
    if found
        best{end+1} = t{1}; %#ok<AGROW>
    end
end
end

function tf = sameDisplayLabel(a, b)
%SAMEDISPLAYLABEL True when two display labels differ only in letter case or
%   in '_' versus space ([display label compared loosely], Decided by Jess
%   Haley, 2026-11-10), part by part: each is text or a cell of text, split at
%   ',' and each part trimmed, as NDI's tuningcurve calculator reads its
%   independent_label (+ndi/+calc/+stimulus/tuningcurve.m: split, strtrim).
pa = labelParts(a);
pb = labelParts(b);
tf = ~isempty(pa) && numel(pa) == numel(pb) && isequal(pa, pb);
end

function p = labelParts(x)
p = {};
if isstring(x); x = cellstr(x); end
if iscell(x)
    if ~all(cellfun(@ischar, x(:))); return; end
    x = strjoin(reshape(x, 1, []), ',');
end
if ~ischar(x) || isempty(strtrim(x)); return; end
p = strtrim(strsplit(x, ','));
p = cellfun(@(c) lower(regexprep(c, '[_\s]+', ' ')), p, 'UniformOutput', false);
end

function tf = acceptedBandwidth(lo, hi, v)
[~, tf] = did2.convert.oridirBandwidth(lo, hi, v);
end
