function report = closeSourceSum(report)
%CLOSESOURCESUM Close a whole-batch round trip's source sum, and fail the run
%   when a v1 source is not accounted for.
%
%   REPORT = did2.convert.roundtrip.closeSourceSum(REPORT). REPORT is a
%   did2.convert.roundtrip.wholeBatch report. Sets REPORT.sources_unaccounted
%   to sources_inspected minus every count that accounts for a source
%   (sources_compared, sources_still_quarantined,
%   sources_not_migrated_by_decision, sources_became_nothing,
%   sources_without_row, sources_changed_by_batch_pass, sources_no_inverse),
%   and errors when it is above 0.
%
%   WHY. Decided by Jess Haley, 2026-11-30 [unaccounted source fails the run]
%   (did-schema did_v2_go_forward_class_audit.md): "a whole-batch migration
%   whose `sources_unaccounted` count is above 0 fails the run: every v1
%   document it does not carry must be counted as not migrated by a recorded
%   decision (such as [orphaned response settings are an accepted loss])".
%   Tracked in DID-matlab #536. Before DID-matlab #537, wholeBatch skipped
%   the documents NOT MIGRATED BY A DECISION without counting them, and Soph
%   shard 2 printed "compared 15868" of 17184 sources with the 1,316 named
%   nowhere (Soph run 45870909504).
%
%   ERROR. 'did2:convert:sourcesUnaccounted', naming the count, the
%   denominator, every term of the sum, and up to 5 of the source ids
%   REPORT.sources_unaccounted_ids lists (wholeBatch lists every source it
%   counted under no reason; a source with no v1 id is listed as
%   '<input K>').
%
%   A NEGATIVE value (a source counted under two reasons) is not covered by
%   the decision and does not error here; it is reported as it is.
%
%   See also did2.convert.roundtrip.wholeBatch.

arguments
    report (1,1) struct
end

report.sources_unaccounted = report.sources_inspected - report.sources_compared ...
    - report.sources_still_quarantined - report.sources_not_migrated_by_decision ...
    - report.sources_became_nothing - report.sources_without_row ...
    - report.sources_changed_by_batch_pass - report.sources_no_inverse;
if report.sources_unaccounted <= 0
    return;
end
ids = {};
if isfield(report, 'sources_unaccounted_ids') && iscell(report.sources_unaccounted_ids)
    ids = report.sources_unaccounted_ids;
end
if isempty(ids)
    eg = 'no source id was identified';
else
    eg = ['e.g. ' strjoin(ids(1:min(5, numel(ids))), ', ')];
    if numel(ids) > 5
        eg = sprintf('%s (and %d more)', eg, numel(ids) - 5);
    end
end
error('did2:convert:sourcesUnaccounted', ...
    ['%d of %d v1 source(s) are not accounted for by the whole-batch round ' ...
    'trip ([unaccounted source fails the run]): every v1 document the batch ' ...
    'does not carry must be counted as not migrated by a recorded decision. ' ...
    'Counted: compared %d, still quarantined %d, not migrated by a decision %d, ' ...
    'became nothing %d, no source row %d, changed by a batch pass %d, ' ...
    'no inverse %d; %s.'], ...
    report.sources_unaccounted, report.sources_inspected, report.sources_compared, ...
    report.sources_still_quarantined, report.sources_not_migrated_by_decision, ...
    report.sources_became_nothing, report.sources_without_row, ...
    report.sources_changed_by_batch_pass, report.sources_no_inverse, eg);
end
