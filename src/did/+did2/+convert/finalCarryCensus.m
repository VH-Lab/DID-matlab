function census = finalCarryCensus(docs)
%FINALCARRYCENSUS Every final document carried as v1, by class and carry register row.
%
%   CENSUS = did2.convert.finalCarryCensus(DOCS) counts, over DOCS (the
%   documents a run writes, at the END of every pass), the documents that
%   are not v2 documents: each by its v1 class and the carry register rows
%   the run's migration report records for it (did2.convert.migrationReport
%   'collect', `carried_as_v1`: {document_id, class, carry, reason}).
%
%   WHY (did-schema corpus round 2026-12-21, DID-matlab run 50704017720).
%   The corpus report counted carries two ways, and neither is the final
%   set: the round trip's `stored_as_v1_by_class` holds pass 1's carries
%   only (Dab's 1605 stimulus_baths, carried by resolveDeferredBaths and the
%   bath fold, and the carry-206 entities carryUnnamedEntities carries are
%   not in it), and `carried_as_v1` counts NOTES, which stay when a later
%   pass drops the document (B's 2484 carry-036 notes on the
%   syncrule_mappings resolveClockAlignment does not migrate). did-schema
%   tools/bar2_gap.py reads this census to say, per corpus and class, which
%   rows hold what the run carries in the end.
%
%   CENSUS, denominator first:
%     measured      true when a migration run is held
%                   (migrationReport('active')): only then are the rows
%                   known; false means the counts below are not measured
%     documents     numel(DOCS)
%     v1_stamped    of them, carried as v1 (every entry of the report's
%                   `carried_as_v1`: not a v2 document, recorded as carried
%                   or stamped did_v1)
%     with_a_row    of those, citing at least one carry register row
%     with_no_row   of those, citing none (v1_stamped - with_a_row)
%     class_counts  struct array {class, count}: each carried document
%                   counted ONCE, under its v1 class; the counts sum to
%                   v1_stamped. This is the per-class document count; read
%                   it, not a sum over class_rows, for how many documents a
%                   class carries
%     class_rows    struct array {class, row, count}: each carried document
%                   counted once under each row it cites, as
%                   did2.convert.reportNote counts its notes (.class_rows):
%                   a document citing carry-064 with other rows counts under
%                   those others only ([dependents of a carried document
%                   carry]), one citing no row under ''
%     register_rows, register_row_counts  each row cited, sorted, and how
%                   many documents cite it (a document citing two rows counts
%                   under each)
%
%   A document citing two rows is listed under each in class_rows and
%   register_rows, and counted once in class_counts, v1_stamped and
%   with_a_row: the per-row listings are not document counts, and summing
%   class_rows over-counts (did-schema corpus round 2026-12-21, DID-matlab run
%   50732876422: JH's 2078 distance_metadata read 4156).
%
%   WHICH ROWS A DOCUMENT CITES. A carry note cites a row by a `[carry-NNN]`
%   tag before the reason the row covers ([carry register], Jess Haley,
%   2026-10-26; did2.convert.reportNote counts .class_rows the same way). A
%   row named in the prose of a reason is not cited: distance_metadata's
%   note reads '[carry-147] needs_mapping: built where the dataset map names
%   the distance element (carry-063) ...', and cites carry-147 only. The
%   census reads the tags in the entry's REASON (the notes' details, kept
%   whole); an entry whose reason holds no tag (recorded directly with a bare
%   row, e.g. did2.convert.migrationReport('carried', ID, CLS, 'carry-206',
%   ...)) is read from its CARRY field, as before. The run's migration
%   report itself is unchanged.
%
%   See also did2.convert.migrationReport, did2.convert.reportNote.

if ~iscell(docs)
    docs = num2cell(docs);
end
census = struct('measured', logical(did2.convert.migrationReport('active')), ...
    'documents', numel(docs), 'v1_stamped', 0, 'with_a_row', 0, 'with_no_row', 0, ...
    'class_counts', struct('class', {}, 'count', {}), ...
    'class_rows', struct('class', {}, 'row', {}, 'count', {}), ...
    'register_rows', {{}}, 'register_row_counts', []);
if ~census.measured
    return;
end
r = did2.convert.migrationReport('collect', docs);
carried = r.carried_as_v1;
census.v1_stamped = numel(carried);
crIndex = containers.Map('KeyType', 'char', 'ValueType', 'double');
rowIndex = containers.Map('KeyType', 'char', 'ValueType', 'double');
clsIndex = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(carried)
    cited = citedRows(carried(k));
    if ~isempty(cited)
        census.with_a_row = census.with_a_row + 1;
    end
    for j = 1:numel(cited)
        if isKey(rowIndex, cited{j})
            i = rowIndex(cited{j});
            census.register_row_counts(i) = census.register_row_counts(i) + 1;
        else
            census.register_rows{end+1} = cited{j};
            census.register_row_counts(end+1) = 1;
            rowIndex(cited{j}) = numel(census.register_rows);
        end
    end
    rows = cited;
    if any(strcmp(rows, 'carry-064')) && numel(rows) > 1
        rows = rows(~strcmp(rows, 'carry-064'));
    end
    if isempty(rows); rows = {''}; end
    cls = char(carried(k).class);
    % the document, once, under its class
    if isKey(clsIndex, cls)
        i = clsIndex(cls);
        census.class_counts(i).count = census.class_counts(i).count + 1;
    else
        census.class_counts(end+1) = struct('class', cls, 'count', 1);
        clsIndex(cls) = numel(census.class_counts);
    end
    for j = 1:numel(rows)
        key = [cls '|' rows{j}];
        if isKey(crIndex, key)
            i = crIndex(key);
            census.class_rows(i).count = census.class_rows(i).count + 1;
        else
            census.class_rows(end+1) = struct('class', cls, 'row', rows{j}, 'count', 1);
            crIndex(key) = numel(census.class_rows);
        end
    end
end
census.with_no_row = census.v1_stamped - census.with_a_row;
[census.register_rows, order] = sort(census.register_rows);
census.register_row_counts = census.register_row_counts(order);
end

function rows = citedRows(entry)
%CITEDROWS The carry register rows ENTRY cites, distinct and sorted: the
%   `[carry-NNN]` tags of its reason, or, when the reason holds none, the rows
%   its carry field names (see WHICH ROWS A DOCUMENT CITES above).
toks = regexp(char(entry.reason), '\[(carry-\d{3})\]', 'tokens');
if ~isempty(toks)
    rows = unique(cellfun(@(t) t{1}, toks, 'UniformOutput', false));
else
    rows = unique(regexp(char(entry.carry), 'carry-\d{3}', 'match'));
end
rows = reshape(rows, 1, []);
end
