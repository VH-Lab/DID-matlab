function [v1, spec] = vmspikefilteringparameters(bodies, ctx)
%VMSPIKEFILTERINGPARAMETERS Rebuild a v1 `vmspikefilteringparameters` from the
%   `method` did2.convert.migrators_j.vmspikefilteringparameters folded it to.
%
%   [V1, SPEC] = did2.convert.roundtrip.vmspikefilteringparameters(BODIES).
%   BODIES is the `method` (base.id preserved) and the `software` entity its
%   v1 `app` block names (private/methodDocParts: base, app, the `element_id`
%   edge from `entity_id`). The block, in NDI's v1 shape
%   (apps/vhlab_voltage2firingrate/vmspikefilteringparameters.json at the
%   locked NDI-matlab `main`):
%     refract     the `refractory period` parameter
%     threshold   the `absolute voltage threshold` parameter: its
%                 `source_value` text when v1 stated text (the template's
%                 "0.030"), else the number
%     sampling_rate, filter_algorithm, filter_algorithm_parameters, rm60Hz
%                 the parameter bag (private/methodParameters; the `filter`
%                 group flattened; the bag's `rm60_hz`, the spelling the
%                 renamed path gave it, back to the template's `rm60Hz`)
%     new_sampling_rate  the input sample interval parameter,
%                 wikidata:Q137925352 "sampling period" ([vmspike keeps its
%                 input sample interval], Decided by Jess Haley, 2026-12-03,
%                 did-schema did_v2_go_forward_class_audit.md): its
%                 `source_value` text when v1 stated text, else the number
%     spiketimes  not rebuilt: the migrator folds only a document whose
%                 `spiketimes` is empty (a non-empty one is carried whole as
%                 v1, carry-143, and never reaches this inverse)
%   and `epochid.epochid` from the parked epoch string
%   (private/parkedMethodBlocks). A document stating the run's os or
%   interpreter is carried (carry-005), as is one with a field outside the
%   template (carry-100); did2.convert.roundtrip.check compares a carry itself.
%
%   The class reads raw v1 (did2.convert.rawV1Classes, [migrators read raw
%   v1], Jess Haley, 2026-10-26).
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.vmspikefilteringparameters.

arguments
    bodies cell
    ctx = []
end

CLASS = 'vmspikefilteringparameters';
TEMPLATE = {'sampling_rate', 'new_sampling_rate', 'threshold', 'spiketimes', ...
    'filter_algorithm', 'filter_algorithm_parameters', 'rm60Hz', 'refract'};
[v1, entries, spec, steps] = methodDocParts(bodies, CLASS, struct('entity_id', 'element_id'), ctx);
if isempty(fieldnames(v1))
    return;
end
blk = struct();
rest = {};
for k = 1:numel(entries)
    e = entries{k};
    [node, name] = termParts(getIn(e, 'variable'));
    if sameCurie(node, 'wikidata:Q137925352')
        name = 'sampling period';   % [vmspike keeps its input sample interval]
    end
    switch lower(name)
        % the decided terms (Jess Haley, 2026-12-01; the migrator's THE
        % TERMS), and the names written before them
        case {'detection refractory period', 'refractory period'}
            field = 'refract';
        case {'threshold', 'absolute voltage threshold'}
            field = 'threshold';
        case 'sampling period'
            field = 'new_sampling_rate';
        otherwise
            rest{end+1} = e; %#ok<AGROW>
            continue;
    end
    if isfield(blk, field)
        spec.unplaced{end+1} = sprintf('parameter "%s" is stated twice', name); %#ok<AGROW>
        continue;
    end
    [x, ok] = boundValue(e);
    if ~ok
        spec.unplaced{end+1} = sprintf('parameter "%s" states no number', name); %#ok<AGROW>
        continue;
    end
    blk.(field) = x;
end
[bag, bad] = methodParameters(rest);
spec.unplaced = [spec.unplaced, bad];
[bag, v1] = parkedMethodBlocks(bag, v1);
if isfield(bag, 'filter') && isstruct(bag.filter)
    f = bag.filter;
    bag = rmfield(bag, 'filter');
    fns = fieldnames(f);
    for k = 1:numel(fns)
        bag.(fns{k}) = f.(fns{k});
    end
end
if isfield(bag, 'rm60_hz') && ~isfield(bag, 'rm60Hz')
    bag.rm60Hz = bag.rm60_hz;
    bag = rmfield(bag, 'rm60_hz');
end
bag = templateSpelling(bag, TEMPLATE);
fns = fieldnames(bag);
for k = 1:numel(fns)
    if isfield(blk, fns{k})
        spec.unplaced{end+1} = sprintf('the bag restates %s', fns{k}); %#ok<AGROW>
    else
        blk.(fns{k}) = bag.(fns{k});
    end
end
% the filter steps after the settings ([vmspike resampling target is one
% interval], [multi-step methods are pipelines], Jess Haley, 2026-12-01;
% [vmspike 60 Hz removal is a Savitzky-Golay step], Jess Haley, 2026-12-02;
% +migrators_j/private/jVmspikeFilterSteps): a median filter step is
% filter_algorithm 'medfilt1' with its MedFilterWidth, a Savitzky-Golay step
% (line frequency 60 Hz, polynomial order 1) rm60Hz 1
[f, eq, bad] = filterStepFields(steps, CLASS);
spec.unplaced = [spec.unplaced, bad];
spec.equivalents = [spec.equivalents, eq];
for fn = fieldnames(f)'
    if isfield(blk, fn{1})
        spec.unplaced{end+1} = sprintf('the parameters restate %s', fn{1});
    else
        blk.(fn{1}) = f.(fn{1});
    end
end
if ~isfield(blk, 'sampling_rate')
    % [vmspike resampling target is one interval] (Jess Haley, 2026-12-01):
    % the unset sampling_rate (0, the template's) is not written
    spec.equivalents(end+1) = struct('path', [CLASS '.sampling_rate'], ...
        'values', {{0}}, 'why', ['the unset sampling rate (0) is not written: ' ...
        'the input''s spacing is the recording''s own ([vmspike resampling ' ...
        'target is one interval])']);
end
% [writer spellings are read] (Decided by Jess Haley, 2026-12-11): the class's
% one writer (VH-Lab/vhlab-v2fr-matlab intracell_strf_binnedspikeratevm.m)
% spells `filter_algoritm` and `rm60hz`; the round trip writes back the
% spelling v1 used, as for [hotelling spellings are one field]
sp = struct('paths', {{[CLASS '.filter_algorithm'], [CLASS '.filter_algoritm']}, ...
    {[CLASS '.rm60Hz'], [CLASS '.rm60hz']}}, ...
    'why', 'the writer''s spelling of the template field ([writer spellings are read])');
if isfield(spec, 'spellings') && ~isempty(spec.spellings)
    spec.spellings = [spec.spellings(:)', sp];
else
    spec.spellings = sp;
end
v1.(CLASS) = blk;
end

function [x, ok] = boundValue(e)
%BOUNDVALUE A bound parameter's v1 value: the text v1 wrote (`source_value`)
%   when it is not just the number's own spelling (the migrator writes
%   sprintf('%.15g') for a number), else the number.
x = numberOf(itemNumbers(e));
ok = ~isempty(x);
if ~ok
    return;
end
src = itemSource(e);
if (ischar(src) || (isstring(src) && isscalar(src))) && ~isempty(strtrim(char(src))) ...
        && ~strcmp(char(src), sprintf('%.15g', x))
    x = char(src);
end
end

function [f, equivalents, bad] = filterStepFields(steps, P)
f = struct();
bad = {};
why = ['[multi-step methods are pipelines] (Jess Haley, 2026-12-01): ' ...
    'jVmspikeFilterSteps writes no step for the template''s value'];
equivalents = struct('path', {}, 'values', {}, 'why', {});
if ~isempty(steps.before)
    bad{end+1} = sprintf('%d pipeline step(s) before the settings', numel(steps.before));
end
medianSteps = {};
sgolay = {};
for k = 1:numel(steps.after)
    [node, name] = termParts(getIn(did2.document.blockOf(steps.after{k}, 'method'), 'term'));
    if strcmpi(node, 'wikidata:Q1228952')
        sgolay{end+1} = steps.after{k}; %#ok<AGROW>
    elseif strcmpi(node, 'wikidata:Q304247') || (isempty(node) && strcmpi(name, 'median filter'))
        medianSteps{end+1} = steps.after{k}; %#ok<AGROW>
    else
        bad{end+1} = sprintf('a pipeline step "%s" (%s) with no v1 place', name, node); %#ok<AGROW>
    end
end
if numel(medianSteps) > 1 || numel(sgolay) > 1 ...
        || (~isempty(medianSteps) && ~isempty(sgolay) && ~isequal(steps.after, [medianSteps, sgolay]))
    bad{end+1} = 'the steps are not one median filter then one Savitzky-Golay step';
end
if isempty(medianSteps)
    equivalents(end+1) = struct('path', [P '.filter_algorithm'], 'values', {{'0'}}, 'why', why);
else
    f.filter_algorithm = 'medfilt1';
    for e = asCell(getIn(did2.document.blockOf(medianSteps{1}, 'method'), 'parameters'))
        [vnode, vname] = termParts(getIn(e{1}, 'variable'));
        c = getIn(e{1}, 'count');
        % [median filter is Wikidata's] (Jess Haley, 2026-12-15): the median
        % filter is wikidata:Q304247 and its width EMPTY:0000589 "filter
        % window width"; compared by node, by name only when there is none
        % (the staged name too, which a schema whose registry does not hold
        % EMPTY:0000589 yet still gets; jVmspikeFilterSteps decidedOrStaged)
        if (strcmpi(vnode, 'EMPTY:0000589') || (isempty(vnode) ...
                && any(strcmpi(vname, {'filter window width', 'median filter window width'})))) ...
                && isnumeric(c) && isscalar(c)
            f.filter_algorithm_parameters = struct( ...
                'filter_algorithm_parameter_name', 'MedFilterWidth', ...
                'filter_algorithm_parameter_value', double(c));
        else
            bad{end+1} = sprintf('the median filter has a parameter "%s" with no v1 place', vname); %#ok<AGROW>
        end
    end
end
if isempty(sgolay)
    equivalents(end+1) = struct('path', [P '.rm60Hz'], 'values', {{0}}, 'why', why);
else
    % vlt.signal.remove60hz's sgolay method: 60 Hz, polynomial order 1, its
    % own values, so only those are rm60Hz 1
    seen = struct('line', false, 'order', false);
    for e = asCell(getIn(did2.document.blockOf(sgolay{1}, 'method'), 'parameters'))
        [vnode, vname] = termParts(getIn(e{1}, 'variable'));
        if strcmpi(vnode, 'wikidata:Q1361387') && ~seen.line ...
                && isequal(numberOf(itemNumbers(e{1})), 60)
            seen.line = true;
        elseif strcmpi(vnode, 'OBI:0200152') && ~seen.order ...
                && isequal(double(getIn(e{1}, 'count')), 1)
            seen.order = true;
        else
            bad{end+1} = sprintf('the Savitzky-Golay step has a parameter "%s" (%s) v1 cannot hold', vname, vnode); %#ok<AGROW>
        end
    end
    if ~(seen.line && seen.order)
        bad{end+1} = 'the Savitzky-Golay step is not line frequency 60 Hz with polynomial order 1';
    end
    f.rm60Hz = 1;
end
end
