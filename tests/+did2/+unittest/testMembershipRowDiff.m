function tests = testMembershipRowDiff
% testMembershipRowDiff - did2.database.membershipRowDiff, the comparison
%   sqlitedb.updateMembership writes the index by (VH-Lab/DID-matlab #729):
%   applying its deletes and inserts to the stored rows gives exactly the
%   derived rows of the affected documents, and the rows of every other
%   document unchanged; it deletes only stored rows the derivation no
%   longer gives and inserts only derived rows not stored; a document whose
%   rows did not change gives nothing to write, whatever order its stored
%   rows were joined in. No database is needed.
tests = functiontests(localfunctions);
end

function testApplyingTheDiffGivesTheDerivedRows(testCase)
rng(729, 'twister');
docs = arrayfun(@(i) sprintf('d%d', i), 1:8, 'UniformOutput', false);
units = arrayfun(@(i) sprintf('u%d', i), 1:6, 'UniformOutput', false);
vias = {'frame', 'entity', 'participates_in'};
nTrials = 300;
for t = 1:nTrials
    S = randomRows(docs, units, vias, randi(30));
    D = randomRows(docs, units, vias, randi(30));
    stored = unique(strcat(S.d, char(1), S.u, char(1), S.v));
    affected = docs(rand(1, 8) < 0.6);
    keep = ismember(D.d, affected);
    D = struct('d', {D.d(keep)}, 'u', {D.u(keep)}, 'v', {D.v(keep)});
    if ~isempty(D.d)   % a derived row given twice
        j = randi(numel(D.d));
        D.d(end+1) = D.d(j); D.u(end+1) = D.u(j); D.v(end+1) = D.v(j);
    end
    grouped = groupStored(stored, affected);
    [del, ins, changed, rep] = did2.database.membershipRowDiff(affected, grouped, ...
        reshape(D.d, [], 1), {reshape(D.u, [], 1), reshape(D.v, [], 1)});
    derived = unique(strcat(D.d, char(1), D.u, char(1), D.v));
    inserted = strcat(D.d(ins), char(1), D.u(ins), char(1), D.v(ins));
    isAffected = ismember(docOf(stored), affected);
    what = sprintf('trial %d', t);
    verifyEqual(testCase, rowSorted(unique([setdiff(stored, del), inserted])), ...
        rowSorted(unique([stored(~isAffected), derived])), [what ': the result']);
    verifyEqual(testCase, rowSorted(del), rowSorted(setdiff(stored(isAffected), derived)), ...
        [what ': only the rows that left are deleted']);
    verifyEqual(testCase, rowSorted(inserted), rowSorted(setdiff(derived, stored)), ...
        [what ': only the rows that entered are inserted, each once']);
    moved = unique(docOf(setxor(stored(isAffected), derived)));
    verifyEqual(testCase, rowSorted(changed), rowSorted(moved), [what ': the changed documents']);
    verifyEqual(testCase, rep.documents, numel(unique(affected)), [what ': the denominator']);
    verifyEqual(testCase, rep.stored, sum(isAffected));
    verifyEqual(testCase, rep.derived, numel(D.d));
    verifyEqual(testCase, rep.deleted, numel(del));
    verifyEqual(testCase, rep.inserted, numel(ins));
end
fprintf('testApplyingTheDiffGivesTheDerivedRows: %d random trials\n', nTrials);
end

function testAnUnchangedDocumentGivesNothingToWrite(testCase)
% stored in another order than the derivation gives them
stored = struct('d', 'a', 'g', ['u2' char(1) 'y' char(2) 'u1' char(1) 'x'], 'n', 2);
[del, ins, changed, rep] = did2.database.membershipRowDiff({'a'}, stored, {'a'; 'a'}, ...
    {{'u1'; 'u2'}, {'x'; 'y'}});
verifyEmpty(testCase, del);
verifyEmpty(testCase, ins);
verifyEmpty(testCase, changed);
verifyEqual(testCase, [rep.documents, rep.stored, rep.derived, rep.deleted, rep.inserted, rep.changed], ...
    [1, 2, 2, 0, 0, 0]);
end

function testRowsOfADocumentNotDerivedAgainAreWrittenAsBefore(testCase)
% a derived row of a document not in AFFECTED is inserted (INSERT OR
% IGNORE), as the whole-rewrite upkeep did
[del, ins, changed] = did2.database.membershipRowDiff({'a'}, [], {'b'}, {{'u1'}});
verifyEmpty(testCase, del);
verifyEqual(testCase, ins, 1);
verifyEmpty(testCase, changed);
end

function R = randomRows(docs, units, vias, n)
R = struct('d', {docs(randi(numel(docs), 1, n))}, 'u', {units(randi(numel(units), 1, n))}, ...
    'v', {vias(randi(numel(vias), 1, n))});
end

function g = groupStored(stored, affected)
% STORED (full keys) as sqlitedb reads them: one joined string per
% affected document with rows, in a random order
g = struct('d', {}, 'g', {}, 'n', {});
for a = 1:numel(affected)
    mine = stored(strcmp(docOf(stored), affected{a}));
    if isempty(mine)
        continue;
    end
    mine = mine(randperm(numel(mine)));
    keys = cellfun(@(k) k(numel(affected{a}) + 2:end), mine, 'UniformOutput', false);
    g(end+1) = struct('d', affected{a}, 'g', strjoin(keys, char(2)), 'n', numel(keys)); %#ok<AGROW>
end
end

function d = docOf(keys)
d = cellfun(@(k) k(1:find(k == char(1), 1) - 1), keys, 'UniformOutput', false);
end

function x = rowSorted(x)
if isempty(x)
    x = cell(1, 0);
    return;
end
x = reshape(sort(x), 1, []);
end
