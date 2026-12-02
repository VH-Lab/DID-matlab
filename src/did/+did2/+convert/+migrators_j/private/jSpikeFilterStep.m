function [step, other, unplaced, malformed] = jSpikeFilterStep(other)
%JSPIKEFILTERSTEP The filter step of a did_v1 spike-extraction settings block.
%
%   [STEP, OTHER, UNPLACED, MALFORMED] = jSpikeFilterStep(OTHER) reads the six filter
%   settings jSpikeExtractionSettings grouped under OTHER.filter (do_filter,
%   filter_type, filter_low, filter_high, filter_order, filter_ripple),
%   removes them from OTHER, and returns the filter step: STEP is [] when
%   the settings run no filter, else a struct {term, parameters} for
%   did2.build.method (a cell of did2.build.parameter). UNPLACED (a cellstr,
%   {} when none) names a setting the decided shape cannot hold; the caller
%   then carries the document whole as v1 (carry-186). MALFORMED (a
%   cellstr, {} when none) names a do_filter that contradicts filter_type;
%   the caller then carries the document whole as v1 (carry-189).
%
%   THE DECISIONS (did-schema did_v2_go_forward_class_audit.md):
%     [spike extractor filter is a method] (Jess Haley, 2026-12-01): "the
%       spike extractor's six `filter.*` settings are built under [filters
%       are methods]: one filter `method` document using registered terms
%       (EMPTY:0000387 Chebyshev type I, wikidata:Q262754 high-pass,
%       EMPTY:0000390, 0000394, 0000395), `do_filter` read as whether that
%       document exists; no new terms." Its do_filter reading is replaced by
%     [the pipeline records what v1 NDI ran] (Jess Haley, 2026-12-02): v1
%       makefilterstruct ignores do_filter, so the pipeline has a filter
%       step whenever filter_type names a filter.
%     [a filter step's presence is the do_filter record] (Jess Haley,
%       2026-12-02): no "do filter" term or parameter. A do_filter that
%       agrees with filter_type (1 with a filter type, 0 with 'none' or no
%       type) is not stored: the step's presence or absence is the record,
%       and the round trip restates it. One that contradicts it (0 with a
%       filter type, 1 with none) carries the document (carry-189, malformed).
%     [multi-step methods are pipelines] (Jess Haley, 2026-12-01): the spike
%       extractor (filter, then detection) is a pipeline group entity whose
%       member methods carry their order on `member_of` (jMethodPipeline).
%
%   THE WRITER (NDI-matlab main +ndi/+app/spikeextractor.m makefilterstruct):
%   'cheby1high' is cheby1(filter_order, filter_ripple,
%   filter_high/(0.5*sample_rate), 'high'), so filter_high is the passband
%   low edge in hertz (EMPTY:0000390 "passband low edge"), filter_order the
%   order (EMPTY:0000394, a count), filter_ripple the passband ripple in
%   decibels (EMPTY:0000395); 'none' is no filter. filter_low is not read by
%   the writer and has no decided term, so only its template value 0 is
%   left unwritten (the round trip restates it). v1 records no units in this
%   family, so no source_unit is written (jSpikeExtractionSettings).
%
%   WHAT IS CARRIED (UNPLACED): a filter_type other than 'cheby1high' or
%   'none'; a do_filter other than 0 or 1; a filter_low other than 0; a
%   non-integer order; with no filter step (filter_type 'none' or absent), a
%   filter setting other than the template's (300 Hz, order 4, 0.8 dB),
%   since no document holds it.
%
%   See also jSpikeExtractionSettings, jMethodPipeline.

step = [];
unplaced = {};
malformed = {};
if ~isfield(other, 'filter') || ~isstruct(other.filter)
    return;
end
f = other.filter;
other = rmfield(other, 'filter');

doFilter = numOf(f, 'do_filter');
type = '';
if isfield(f, 'filter_type'); type = lower(strtrim(textOf(f.filter_type))); end
low = numOf(f, 'filter_low');
high = numOf(f, 'filter_high');
order = numOf(f, 'filter_order');
ripple = numOf(f, 'filter_ripple');

if isfield(f, 'filter_low') && ~isequal(low, 0)
    unplaced{end+1} = sprintf('[carry-186] filter_low %s (not read by the writer; only 0 is left unwritten)', ...
        showValue(f.filter_low));
end
% [a filter step's presence is the do_filter record]: do_filter must be 0
% or 1 and agree with filter_type; it is not stored
if isfield(f, 'do_filter')
    if isempty(doFilter) || ~any(doFilter == [0 1])
        unplaced{end+1} = sprintf('[carry-186] do_filter %s (not 0 or 1)', showValue(f.do_filter));
    elseif xor(doFilter == 1, strcmp(type, 'cheby1high')) && any(strcmp(type, {'cheby1high', 'none', ''}))
        malformed{end+1} = sprintf(['[carry-189] do_filter %g contradicts filter_type "%s" ' ...
            '(v1 makefilterstruct runs the filter filter_type names)'], doFilter, type);
    end
end

switch type
    case 'cheby1high'
    case {'none', ''}
        % no filter step: the other settings must be the template's, which
        % the round trip restates
        defaults = {'filter_high', 300; 'filter_order', 4; 'filter_ripple', 0.8};
        for k = 1:size(defaults, 1)
            if isfield(f, defaults{k, 1}) && ~isequal(numOf(f, defaults{k, 1}), defaults{k, 2})
                unplaced{end+1} = sprintf(['[carry-186] %s %s with filter_type "%s" (no ' ...
                    'filter document holds it)'], defaults{k, 1}, showValue(f.(defaults{k, 1})), type); %#ok<AGROW>
            end
        end
        return;
    otherwise
        unplaced{end+1} = sprintf('[carry-186] filter_type "%s" (only cheby1high and none have a mapping)', type);
        return;
end
if ~isempty(order) && mod(order, 1) ~= 0
    unplaced{end+1} = sprintf('[carry-186] filter_order %g (not an integer)', order);
end
for n = {'filter_high', 'filter_order', 'filter_ripple'}
    if isfield(f, n{1}) && isempty(numOf(f, n{1}))
        unplaced{end+1} = sprintf('[carry-186] %s %s (not a number)', n{1}, showValue(f.(n{1}))); %#ok<AGROW>
    end
end
if ~isempty(unplaced) || ~isempty(malformed)
    return;
end

p = {did2.build.parameter(did2.convert.registeredTerm('EMPTY:0000389', 'filter band'), ...
    'Term', did2.convert.registeredTerm('wikidata:Q262754', 'high-pass filter'))};
if ~isempty(high)
    p{end+1} = did2.build.parameter( ...
        did2.convert.registeredTerm('EMPTY:0000390', 'passband low edge'), ...
        'Value', high, 'Unit', did2.convert.registeredTerm('om:hertz', 'hertz'), ...
        'SourceValue', sourceOf(f.filter_high));
end
if ~isempty(order)
    p{end+1} = did2.build.parameter( ...
        did2.convert.registeredTerm('EMPTY:0000394', 'filter order'), 'Count', order);
end
if ~isempty(ripple)
    p{end+1} = did2.build.parameter( ...
        did2.convert.registeredTerm('EMPTY:0000395', 'passband ripple'), ...
        'Value', ripple, 'Unit', did2.convert.registeredTerm('om:decibel', 'decibel'), ...
        'SourceValue', sourceOf(f.filter_ripple));
end
step = struct('term', did2.convert.registeredTerm('EMPTY:0000387', 'Chebyshev type I filter'), ...
    'parameters', {p});
end

% ===================== helpers =============================================

function v = numOf(s, name)
v = [];
if ~isfield(s, name); return; end
x = s.(name);
if isnumeric(x) && isscalar(x) && ~isnan(x)
    v = double(x);
elseif islogical(x) && isscalar(x)
    v = double(x);
elseif (ischar(x) && ~isempty(x)) || (isstring(x) && isscalar(x))
    d = str2double(char(x));
    if ~isnan(d); v = d; end
end
end

function t = textOf(x)
t = '';
if ischar(x); t = x; elseif isstring(x) && isscalar(x); t = char(x); end
end

function s = sourceOf(x)
% the number as v1 wrote it ([numeric shape details] (1)): its text where v1
% stored text, else the number
if ischar(x) || (isstring(x) && isscalar(x))
    s = char(x);
elseif strcmp(did2.build.numericShape(), 'new')
    s = double(x);
else
    s = sprintf('%.15g', double(x));
end
end

function s = showValue(x)
try
    s = jsonencode(x);
catch
    s = class(x);
end
end
