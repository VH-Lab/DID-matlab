function [f, equivalents, bad] = spikeFilterFields(steps, className)
%SPIKEFILTERFIELDS The v1 filter settings of a spike-extraction settings
%   document, rebuilt from the filter step of its pipeline.
%
%   [F, EQUIVALENTS, BAD] = spikeFilterFields(STEPS, CLASSNAME). STEPS is
%   methodDocParts' fourth output. +migrators_j/private/jSpikeFilterStep
%   writes filter_type cheby1high as one filter `method` before the
%   detection settings (Chebyshev type I, high-pass; passband low edge =
%   filter_high in hertz; order = filter_order; passband ripple =
%   filter_ripple in decibels), and filter_type 'none' as no filter document
%   ([spike extractor filter is a method], [multi-step methods are
%   pipelines], Jess Haley, 2026-12-01; [the pipeline records what v1 NDI
%   ran] and [a filter step's presence is the do_filter record], Jess Haley,
%   2026-12-02: do_filter is not stored; the step's presence restates it, 1
%   with the step and 0 without, since a contradicting do_filter was carried,
%   carry-189). F holds the fields the step states (do_filter, filter_type,
%   filter_high, filter_order, filter_ripple); EQUIVALENTS (spec.equivalents
%   rows) the ones it leaves unwritten because they can only be the
%   template's: filter_low 0 (the writer does not read it), and, with no
%   filter step, do_filter 0, filter_type 'none' and the template's 300 / 4 /
%   0.8. BAD lists what the steps hold that is not that shape.

f = struct();
bad = {};
P = className;
why = ['[spike extractor filter is a method] (Jess Haley, 2026-12-01): ' ...
    'jSpikeFilterStep leaves unwritten only a template value'];
equivalents = struct('path', [P '.filter_low'], 'values', {{0}}, 'why', why);
if ~isempty(steps.after)
    bad{end+1} = sprintf('%d pipeline step(s) after the detection settings', numel(steps.after));
end
if isempty(steps.before)
    defaults = {'do_filter', 0; 'filter_type', 'none'; 'filter_high', 300; ...
        'filter_order', 4; 'filter_ripple', 0.8};
    for k = 1:size(defaults, 1)
        equivalents(end+1) = struct('path', [P '.' defaults{k, 1}], ...
            'values', {defaults(k, 2)}, 'why', why); %#ok<AGROW>
    end
    return;
end
if numel(steps.before) ~= 1
    bad{end+1} = sprintf('%d pipeline steps before the detection settings, not one filter', ...
        numel(steps.before));
    return;
end
m = steps.before{1};
[node, ~] = termParts(getIn(did2.document.blockOf(m, 'method'), 'term'));
if ~strcmpi(node, 'EMPTY:0000387')
    bad{end+1} = sprintf('the filter step''s term is "%s", not Chebyshev type I', node);
    return;
end
f.do_filter = 1;
f.filter_type = 'cheby1high';
for e = asCell(getIn(did2.document.blockOf(m, 'method'), 'parameters'))
    p = e{1};
    [vnode, vname] = termParts(getIn(p, 'variable'));
    switch upper(vnode)
        case 'EMPTY:0000389'
            [bnode, ~] = termParts(getIn(p, 'term'));
            if ~strcmpi(bnode, 'wikidata:Q262754')
                bad{end+1} = sprintf('the filter band is "%s", not high-pass', bnode); %#ok<AGROW>
            end
        case 'EMPTY:0000390'
            f.filter_high = numberOf(itemNumbers(p));
        case 'EMPTY:0000394'
            c = getIn(p, 'count');
            if isnumeric(c) && isscalar(c); f.filter_order = double(c);
            else; f.filter_order = numberOf(itemNumbers(p)); end
        case 'EMPTY:0000395'
            f.filter_ripple = numberOf(itemNumbers(p));
        otherwise
            bad{end+1} = sprintf('the filter step has a parameter "%s" with no v1 place', vname); %#ok<AGROW>
    end
end
end
