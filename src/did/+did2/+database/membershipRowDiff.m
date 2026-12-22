function [del, ins, changed, report] = membershipRowDiff(affected, stored, newDocs, keyCols)
%MEMBERSHIPROWDIFF The rows of a membership table an incremental upkeep must delete and insert.
%
%   [DEL, INS, CHANGED, REPORT] = did2.database.membershipRowDiff(AFFECTED, STORED, NEWDOCS, KEYCOLS)
%   compares, document by document, the rows a membership table stores for
%   the documents an upkeep derived again (AFFECTED) with the rows the
%   derivation gave them, so that did2.database.sqlitedb.updateMembership
%   writes only the rows that differ (VH-Lab/DID-matlab #729). It reads
%   nothing from disk and writes nothing.
%
%   A row is its document id and a KEY: its other columns joined by
%   char(1) (unit_membership: unit_id, via; session_membership: session_id,
%   via; session_membership_deps: dep).
%
%   AFFECTED  cellstr: the documents derived again.
%   STORED    struct array, one element per affected document that has
%             stored rows, with fields `d` (the document id), `g` (its
%             stored keys joined by char(2), in any order) and `n` (how
%             many). sqlitedb reads it with one GROUP BY query, so the
%             rows of a document whose membership did not change never
%             leave SQLite one by one.
%   NEWDOCS   cell column: the document id of each derived row.
%   KEYCOLS   1xK cell, each a cell column as long as NEWDOCS: the key
%             columns of each derived row, in key order.
%
%   DEL       cellstr: the full keys (document id, char(1), key) of the
%             stored rows the derivation no longer gives.
%   INS       column of indices into NEWDOCS: the derived rows not stored
%             (each (document, key) once), and every derived row of a
%             document not in AFFECTED (written as before, INSERT OR IGNORE).
%   CHANGED   cellstr: the affected documents with a row in DEL or INS.
%   REPORT    the denominator first: `documents` (affected), `stored` (the
%             stored rows of those documents), `derived` (their derived
%             rows), `deleted`, `inserted` and `changed` (documents).
%
%   A document's stored keys and derived keys are compared first as one
%   sorted, joined string each; only when they differ are they split and
%   compared row by row. Equal strings mean equal sets whatever order SQLite
%   joined them in; a different order only costs the slower comparison.

affected = unique(reshape(affected(~cellfun(@isempty, affected)), 1, []));
newDocs = reshape(newDocs, [], 1);
for c = 1:numel(keyCols)
    keyCols{c} = reshape(keyCols{c}, [], 1);
end
report = struct('documents', numel(affected), 'stored', 0, 'derived', 0, ...
    'deleted', 0, 'inserted', 0, 'changed', 0);
del = {};
changed = {};
mine = ismember(newDocs, affected);
ins = find(~mine);
storedIx = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(stored)
    storedIx(char(stored(k).d)) = k;
    report.stored = report.stored + double(stored(k).n);
end
mineIx = find(mine);
% the key of every derived row of an affected document, built at once
keys = rowKeys(keyCols, mineIx);
groupOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isempty(mineIx)
    [ud, ~, gi] = unique(newDocs(mineIx));
    groups = accumarray(gi(:), (1:numel(mineIx))', [numel(ud) 1], @(x) {x});
    for k = 1:numel(ud)
        groupOf(ud{k}) = groups{k};
    end
end
report.derived = numel(mineIx);
sep = char(2);
for a = 1:numel(affected)
    doc = affected{a};
    if isKey(groupOf, doc)
        at = groupOf(doc);   % positions in mineIx
    else
        at = zeros(0, 1);
    end
    [uk, ia] = unique(keys(at));
    uk = reshape(uk, 1, []);
    newStr = strjoin(uk, sep);
    oldStr = '';
    if isKey(storedIx, doc)
        g = stored(storedIx(doc)).g;
        if ischar(g)
            oldStr = g;
        end
    end
    if strcmp(newStr, oldStr)
        continue;
    end
    if isempty(oldStr)
        oldKeys = {};
    else
        oldKeys = unique(strsplit(oldStr, sep, 'CollapseDelimiters', false));
    end
    gone = reshape(setdiff(oldKeys, uk), 1, []);
    fresh = ~ismember(uk, oldKeys);
    if isempty(gone) && ~any(fresh)
        continue;
    end
    if ~isempty(gone)
        del = [del, strcat({doc}, char(1), gone)]; %#ok<AGROW>
    end
    pos = reshape(at(ia(fresh)), [], 1);
    ins = [ins; reshape(mineIx(pos), [], 1)]; %#ok<AGROW>
    changed{end+1} = doc; %#ok<AGROW>
end
report.deleted = numel(del);
report.inserted = numel(ins);
report.changed = numel(changed);
end

function keys = rowKeys(keyCols, idx)
% the key of each row IDX (a 1xN cellstr): its key columns joined by char(1)
if isempty(idx)
    keys = {};
    return;
end
keys = reshape(keyCols{1}(idx), 1, []);
for c = 2:numel(keyCols)
    keys = strcat(keys, char(1), reshape(keyCols{c}(idx), 1, []));
end
end
