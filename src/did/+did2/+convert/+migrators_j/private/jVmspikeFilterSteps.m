function [steps, other, unplaced] = jVmspikeFilterSteps(other)
%JVMSPIKEFILTERSTEPS The filter steps of a did_v1 vmspikefilteringparameters block.
%
%   [STEPS, OTHER, UNPLACED] = jVmspikeFilterSteps(OTHER) reads the filter
%   settings vmspikefilteringparameters grouped under OTHER.filter
%   (filter_algorithm, filter_algorithm_parameters, rm60_hz), removes them
%   from OTHER, and returns the filter steps the settings run, in order, as
%   a cell of structs {term, parameters} for did2.build.method: the median
%   filter, then the 60 Hz Savitzky-Golay step. UNPLACED (a cellstr, {} when none)
%   names a setting the decided shape cannot hold; the caller then carries
%   the document whole as v1 (carry-186).
%
%   THE DECISIONS (did-schema did_v2_go_forward_class_audit.md):
%     [vmspike 60 Hz removal is a Savitzky-Golay step] (Jess Haley,
%       2026-12-02), replacing [vmspike rm60Hz is a band-stop method]
%       (2026-12-01): rm60Hz 1 is a Savitzky-Golay smoothing filter step
%       (wikidata:Q1228952) with parameters line frequency 60 Hz (utility
%       frequency, wikidata:Q1361387) and polynomial order 1 (polynomial
%       degree, OBI:0200152); no stop band. vlt.signal.remove60hz's default
%       method is 'sgolay', and vmnospikes calls it with no options, so both
%       values are that function's and are not in the document.
%     [vmspike never resamples] (Jess Haley, 2026-12-02): no resampling step.
%     [vmspike resampling target is one interval] (Jess Haley, 2026-12-01):
%       "the median filter is a filter method under [filters are methods],
%       its `MedFilterWidth` the parameter".
%     [multi-step methods are pipelines] (Jess Haley, 2026-12-01): vmspike
%       (median filter, then 60 Hz removal) is a pipeline group entity
%       whose member methods carry their order on `member_of`.
%     [median filter is Wikidata's] (Jess Haley, 2026-12-15, "Yes to all
%       three"; did-schema #537): the median filter step is wikidata:Q304247
%       "median filter", and its MedFilterWidth parameter is EMPTY:0000589
%       "filter window width" (under EMPTY:0000080 parameter), replacing the
%       node-less staged terms "median filter" and "median filter window
%       width". UNTIL did-schema's term registry holds the new nodes (the
%       did-schema PR that records the decision lands after this one), a
%       schema whose registry lacks a node gets the staged term it still
%       registers (decidedOrStaged below); that fallback goes once
%       did-schema main holds both nodes.
%
%   THE WRITER. VH-Lab/vhlab-publishedstudies roy_et_al_2020/
%   intracell_strf_binnedspikeratevm.m runs vlt.neuro.membrane.vmnospikes
%   with 'filter_algorithm' 'medfilt1' and 'MedFilterWidth' (in samples), and
%   stores filter_algorithm_parameters {filter_algorithm_parameter_name
%   'MedFilterWidth', filter_algorithm_parameter_value <width>}. vmnospikes
%   (VH-Lab/vhlab-toolbox-matlab +vlt/+neuro/+membrane/vmnospikes.m) runs
%   `medfilt1(vm, MedFilterWidth)` for 'medfilt1', then
%   vlt.signal.remove60hz when rm60hz is 1. The template's filter_algorithm
%   "0" names no algorithm: no median filter step is written, and the round
%   trip restates "0".
%
%   WHAT IS CARRIED (UNPLACED): a filter_algorithm other than "0" or
%   'medfilt1' (vmnospikes' other algorithm, removespikes, has no decided
%   term); a filter_algorithm_parameters row other than one MedFilterWidth
%   whole number with 'medfilt1', or any non-blank row with "0"; an rm60Hz
%   other than 0 or 1.
%
%   See also jMethodSteps, jSpikeFilterStep.

steps = {};
unplaced = {};
if ~isfield(other, 'filter') || ~isstruct(other.filter)
    return;
end
f = other.filter;
other = rmfield(other, 'filter');

alg = '';
if isfield(f, 'filter_algorithm')
    alg = strtrim(textOf(f.filter_algorithm));
    if isempty(alg) && isnumeric(f.filter_algorithm) && isscalar(f.filter_algorithm)
        alg = sprintf('%g', f.filter_algorithm);
    end
end
rows = struct('name', {}, 'value', {});
if isfield(f, 'filter_algorithm_parameters') && isstruct(f.filter_algorithm_parameters)
    p = f.filter_algorithm_parameters;
    for k = 1:numel(p)
        n = '';
        v = [];
        if isfield(p, 'filter_algorithm_parameter_name'); n = strtrim(textOf(p(k).filter_algorithm_parameter_name)); end
        if isfield(p, 'filter_algorithm_parameter_value'); v = p(k).filter_algorithm_parameter_value; end
        if isempty(n) && (isempty(v) || (ischar(v) && isempty(strtrim(v))))
            continue;   % the template's blank row
        end
        rows(end+1) = struct('name', n, 'value', {v}); %#ok<AGROW>
    end
end

switch lower(alg)
    case {'', '0'}
        if ~isempty(rows)
            unplaced{end+1} = sprintf(['[carry-186] filter_algorithm_parameters %s ' ...
                'with no filter algorithm'], showValue(f.filter_algorithm_parameters));
        end
    case 'medfilt1'
        params = {};
        for k = 1:numel(rows)
            w = numOf(rows(k).value);
            if strcmp(rows(k).name, 'MedFilterWidth') && isempty(params) ...
                    && ~isempty(w) && w >= 1 && mod(w, 1) == 0
                params{end+1} = did2.build.parameter( ...
                    decidedOrStaged('EMPTY:0000589', 'filter window width', 'median filter window width'), ...
                    'Count', w); %#ok<AGROW>
            else
                unplaced{end+1} = sprintf(['[carry-186] filter_algorithm_parameters ' ...
                    '"%s" %s (only one MedFilterWidth, a whole number of samples)'], ...
                    rows(k).name, showValue(rows(k).value)); %#ok<AGROW>
            end
        end
        steps{end+1} = struct('term', decidedOrStaged('wikidata:Q304247', 'median filter', 'median filter'), ...
            'parameters', {params});
    otherwise
        unplaced{end+1} = sprintf(['[carry-186] filter_algorithm "%s" (only "0" and ' ...
            'medfilt1 have a mapping)'], alg);
end

if isfield(f, 'rm60_hz')
    r = numOf(f.rm60_hz);
    if isequal(r, 1)
        steps{end+1} = struct('term', ...
            did2.convert.registeredTerm('wikidata:Q1228952', ['Savitzky' char(8211) 'Golay smoothing filter']), ...
            'parameters', {{ ...
                did2.build.parameter( ...
                    did2.convert.registeredTerm('wikidata:Q1361387', 'utility frequency'), ...
                    'Value', 60, 'Unit', did2.convert.registeredTerm('om:hertz', 'hertz')), ...
                did2.build.parameter( ...
                    did2.convert.registeredTerm('OBI:0200152', 'polynomial degree'), ...
                    'Count', 1)}});
    elseif ~isequal(r, 0)
        unplaced{end+1} = sprintf('[carry-186] rm60Hz %s (not 0 or 1)', showValue(f.rm60_hz));
    end
end
if ~isempty(unplaced)
    steps = {};
end
end

% ===================== helpers =============================================

function t = decidedOrStaged(node, name, stagedName)
% The decided term {NODE, NAME} ([median filter is Wikidata's]); on a schema
% whose term registry does not hold NODE yet, the node-less staged term
% STAGEDNAME that registry still holds. A schema with no registry gets the
% decided term.
t = did2.convert.registeredTerm(node, name);
try
    ix = did2.schema.termIndex();
catch
    return;
end
if isstruct(ix) && isfield(ix, 'present') && ix.present ...
        && ~isKey(ix.byNode, did2.schema.curieKey(node)) ...
        && isKey(ix.byName, did2.schema.termNameKey(stagedName))
    t = did2.convert.registeredTerm('', stagedName);
end
end

function v = numOf(x)
v = [];
if (isnumeric(x) || islogical(x)) && isscalar(x) && ~isnan(double(x))
    v = double(x);
elseif (ischar(x) && ~isempty(strtrim(x))) || (isstring(x) && isscalar(x))
    d = str2double(char(x));
    if ~isnan(d); v = d; end
end
end

function t = textOf(x)
t = '';
if ischar(x); t = x; elseif isstring(x) && isscalar(x); t = char(x); end
end

function s = showValue(x)
try
    s = jsonencode(x);
catch
    s = class(x);
end
end
