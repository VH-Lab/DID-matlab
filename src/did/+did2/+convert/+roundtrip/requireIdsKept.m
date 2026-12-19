function requireIdsKept(report)
%REQUIREIDSKEPT Fail the run when a whole-batch round trip loses a v1 id.
%
%   did2.convert.roundtrip.requireIdsKept(REPORT). REPORT is a
%   did2.convert.roundtrip.wholeBatch report. Errors when ids_lost is above
%   0; returns nothing otherwise.
%
%   WHY. [every v1 id survives] (Decided by Jess Haley, 2026-10-27, did-schema
%   did_v2_go_forward_class_audit.md) is the whole-batch id check; until
%   did-schema #571 the corpus drivers printed its ids_lost and wrote it to
%   the report but did not fail on it, so a run that lost ids could pass
%   (Soph run 50312020111, shard 0: 29 session_in_a_dataset ids lost on a
%   green run; the cause was fixed by DID-matlab #699). ids_lost already
%   leaves out every loss a decision allows: ids_released (a released class
%   whose id nothing references) and ids_accepted_lost (an accepted loss)
%   are counted apart from it, never in it (wholeBatch). So any id it counts
%   is a v1 id the batch lost, and the run fails on it (CLAUDE.md, the
%   integrity check: nothing orphaned).
%
%   WHY NOT INSIDE wholeBatch. As did2.convert.roundtrip.requireSourcesCarried:
%   ids_lost is a count an input moves, and a caller that fails on it still
%   needs the report. The corpus drivers (did2.unittest.helpers.
%   runCorpusDiscovery, did2.unittest.testCorpusPRED) keep the whole report
%   in the corpus report and make this error fatal after the report is
%   written.
%
%   ERROR. 'did2:convert:idsLost', naming ids_lost, the denominator
%   (sources_inspected), each class with its count (ids_lost_by_class), and
%   up to 10 of the lost ids (ids_lost_ids; the rest counted).
%
%   See also did2.convert.roundtrip.wholeBatch,
%   did2.convert.roundtrip.requireSourcesCarried.

arguments
    report (1,1) struct
end

n = report.ids_lost;
if n <= 0
    return;
end
classes = 'no class was identified';
if isfield(report, 'ids_lost_by_class') && isstruct(report.ids_lost_by_class)
    cs = fieldnames(report.ids_lost_by_class);
    if ~isempty(cs)
        items = cell(1, numel(cs));
        for k = 1:numel(cs)
            items{k} = sprintf('%s %d', cs{k}, report.ids_lost_by_class.(cs{k}));
        end
        classes = strjoin(items, ', ');
    end
end
ids = {};
if isfield(report, 'ids_lost_ids') && iscell(report.ids_lost_ids)
    ids = report.ids_lost_ids;
end
if isempty(ids)
    eg = 'no id was recorded';
else
    shown = ids(1:min(10, numel(ids)));
    eg = ['e.g. ' strjoin(shown, ', ')];
    if numel(ids) > numel(shown)
        eg = sprintf('%s (and %d more)', eg, numel(ids) - numel(shown));
    end
end
error('did2:convert:idsLost', ...
    ['v1 id(s) no final document holds, of %d source(s) inspected ' ...
    '([every v1 id survives]; released and accepted losses are not counted): ' ...
    'ids_lost %d: %s (%s).'], report.sources_inspected, n, classes, eg);
end
