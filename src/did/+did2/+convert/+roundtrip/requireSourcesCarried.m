function requireSourcesCarried(report)
%REQUIRESOURCESCARRIED Fail the run when a whole-batch round trip counts a v1
%   source the batch does not carry.
%
%   did2.convert.roundtrip.requireSourcesCarried(REPORT). REPORT is a
%   did2.convert.roundtrip.wholeBatch report. Errors when any of
%   sources_still_quarantined, sources_became_nothing or sources_without_row
%   is above 0; returns nothing otherwise.
%
%   WHY. Decided by Jess Haley, 2026-11-30 [uncarried sources fail the run]
%   (did-schema did_v2_go_forward_class_audit.md), extending [unaccounted
%   source fails the run] (did2.convert.roundtrip.closeSourceSum, DID-matlab
%   #539): a whole-batch round trip also fails the run when any of
%   `sources_still_quarantined`, `sources_became_nothing` or
%   `sources_without_row` is above 0, and each has a by-class breakdown in the
%   report so that a failure names its classes and a few ids.
%
%   WHY NOT INSIDE wholeBatch. closeSourceSum raises its error inside
%   wholeBatch, which is right for a count no input can move (a source counted
%   under no reason is a defect of the instrument). These three are counts an
%   input moves, and a caller that fails on them still needs the report: the
%   corpus drivers (did2.unittest.helpers.runCorpusDiscovery,
%   did2.unittest.testCorpusPRED) keep the whole report, with its by-class
%   breakdown, in the corpus report, and make this error fatal after the
%   report is written.
%
%   ERROR. 'did2:convert:sourcesNotCarried', naming, for each term above 0,
%   the report field, its count, the denominator (sources_inspected), and each
%   class with its count and up to 5 source ids (<term>_by_class and
%   <term>_ids_by_class; '<input K>' for a source that states no id).
%
%   See also did2.convert.roundtrip.wholeBatch,
%   did2.convert.roundtrip.closeSourceSum.

arguments
    report (1,1) struct
end

terms = {'sources_still_quarantined', 'still quarantined', 'still_quarantined'; ...
    'sources_became_nothing', 'became nothing', 'became_nothing'; ...
    'sources_without_row', 'no source row', 'without_row'};
parts = {};
for t = 1:size(terms, 1)
    n = report.(terms{t, 1});
    if n <= 0
        continue;
    end
    parts{end+1} = sprintf('%s (%s) %d: %s', terms{t, 1}, terms{t, 2}, n, ...
        byClass(report, terms{t, 3})); %#ok<AGROW>
end
if isempty(parts)
    return;
end
error('did2:convert:sourcesNotCarried', ...
    ['v1 source(s) the whole-batch round trip counts as not carried, of %d ' ...
    'inspected ([uncarried sources fail the run]): %s.'], ...
    report.sources_inspected, strjoin(parts, '; '));
end

function s = byClass(report, stem)
% "<class> <n> (e.g. id, id); ..." from <stem>_by_class and <stem>_ids_by_class
counts = struct();
ids = struct();
if isfield(report, [stem '_by_class']) && isstruct(report.([stem '_by_class']))
    counts = report.([stem '_by_class']);
end
if isfield(report, [stem '_ids_by_class']) && isstruct(report.([stem '_ids_by_class']))
    ids = report.([stem '_ids_by_class']);
end
classes = fieldnames(counts);
if isempty(classes)
    s = 'no class was identified';
    return;
end
items = cell(1, numel(classes));
for k = 1:numel(classes)
    c = classes{k};
    eg = 'no source id was identified';
    if isfield(ids, c) && iscell(ids.(c)) && ~isempty(ids.(c))
        eg = ['e.g. ' strjoin(ids.(c), ', ')];
        if counts.(c) > numel(ids.(c))
            eg = sprintf('%s (and %d more)', eg, counts.(c) - numel(ids.(c)));
        end
    end
    items{k} = sprintf('%s %d (%s)', c, counts.(c), eg);
end
s = strjoin(items, ', ');
end
