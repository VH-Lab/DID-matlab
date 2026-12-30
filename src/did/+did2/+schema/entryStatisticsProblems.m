function [problems, inspected] = entryStatisticsProblems(entry, entryDefs, path, excused)
%ENTRYSTATISTICSPROBLEMS What a list entry's `statistics` break: a fit coefficient's.
%
%   [PROBLEMS, INSPECTED] = did2.schema.entryStatisticsProblems(ENTRY, ENTRYDEFS, PATH)
%   [PROBLEMS, INSPECTED] = did2.schema.entryStatisticsProblems(..., EXCUSED)
%   reads one list entry ENTRY that carries its own number and a
%   `statistics` list beside it -- a fit coefficient, `model_fit`'s
%   `coefficients(k)` (and the same list in each named tuning calculator's
%   fit entries, and `polynomial`'s `coefficients(k)`) -- and returns, as a
%   cellstr, one line per break of the rules of did2.schema.statisticsProblems,
%   the rules a value cell's `statistics` are checked by. INSPECTED is the
%   number of `statistics` entries read (the denominator; 0 when the entry
%   carries none). ENTRYDEFS is the declaration of ENTRY's fields as the
%   loaded schema gives it (a cell of field definitions or a struct array);
%   it says whether a statistics entry declares `conditions`, as a value
%   cell's declaration does for did2.schema.statisticsProblems. PATH names
%   ENTRY in the lines. EXCUSED is the paths the run's migration report lists
%   as gaps (did2.schema.reportedGaps), {} if none.
%
%   WHY. Decided by Jess Haley, 2026-12-27 [a value carries its statistics],
%   did-schema docs/plans/did_v2_go_forward_class_audit.md: "Fit coefficients
%   take the same `statistics`". did-schema value/model_fit.json and
%   polynomial.json, and the six named tuning calculators' fit entries,
%   declare `coefficients.statistics` in the shared statistics-entry shape,
%   `conditions` included ([a confidence interval is two entries], Jess
%   Haley, 2026-12-29; did-schema #701, #703). Built for
%   Waltham-Data-Science/did-schema#663 ("DID-matlab checking fit
%   coefficients' statistics"): the builder (did2.build.fitEntry) and the
%   validator (did2.schema.cache, validateQuantityCells) both call this.
%
%   ONE NUMBER PER POSITION: a coefficient is one number, so each statistic
%   holds as many numbers as the coefficient's `numeric` (its
%   `source_numeric` when the canonical is absent); 0 (not checked) when the
%   entry states no number.
%
%   An entry whose declaration declares no `statistics`, or that gives none
%   (absent, [] or a struct with no fields), has nothing to check: {}.
%   The statistic's unit against its variable's `unit_bindings` row is
%   did2.schema.unitBindingProblems' (it reads every {variable, source_unit}
%   entry at any depth), as for a value cell's statistics.
%
%   See also did2.schema.statisticsProblems, did2.build.fitEntry,
%   did2.build.statistic, did2.schema.cache.
arguments
    entry
    entryDefs = {}
    path (1,:) char = 'coefficients'
    excused = {}
end
problems = {};
inspected = 0;
if ~isstruct(entry) || ~isscalar(entry) || ~isfield(entry, 'statistics')
    return;
end
if ~declaresStatistics(entryDefs)
    return;
end
st = entry.statistics;
if isempty(st) || (isstruct(st) && isscalar(st) && isempty(fieldnames(st)))
    return;
end
[problems, inspected] = did2.schema.statisticsProblems(struct('statistics', {st}), ...
    readings(entry), path, excused, entryDefs);
end

% -------------------------------------------------------------------------

function n = readings(e)
% the numbers the entry's own value holds: `numeric`, else `source_numeric`
n = 0;
for f = {'numeric', 'source_numeric'}
    if isfield(e, f{1}) && ~isempty(e.(f{1})) ...
            && (isnumeric(e.(f{1})) || islogical(e.(f{1})))
        n = numel(e.(f{1}));
        return;
    end
end
end

function tf = declaresStatistics(defs)
% does DEFS (a cell of definitions or a struct array) declare `statistics`
% with sub-fields?
tf = false;
if isstruct(defs)
    defs = num2cell(reshape(defs, 1, []));
elseif ~iscell(defs)
    return;
end
for k = 1:numel(defs)
    d = defs{k};
    if isstruct(d) && isscalar(d) && isfield(d, 'name') && strcmp(char(d.name), 'statistics')
        tf = isfield(d, 'fields') && ~isempty(d.fields);
        return;
    end
end
end
