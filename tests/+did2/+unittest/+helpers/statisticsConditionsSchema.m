function counts = statisticsConditionsSchema(testCase, declared)
%STATISTICSCONDITIONSSCHEMA Run the rest of a test on a copy of the loaded
%   schema whose shared statistics entry declares `conditions` (DECLARED
%   true) or does not (DECLARED false).
%
%   COUNTS = did2.unittest.helpers.statisticsConditionsSchema(TESTCASE, DECLARED)
%
%   [a confidence interval is two entries] (Decided by Jess Haley,
%   2026-12-29, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#770): an interval is two statistics entries, lower
%   confidence limit (STATO:0000315) and upper confidence limit
%   (STATO:0000314), and its level (95%, ...) is a condition on each limit.
%   DID-matlab follows first: did2.build.statistic takes 'Conditions' and
%   did2.schema.statisticsProblems checks them where the LOADED schema
%   declares `conditions` on the statistics entry. DID-matlab CI reads
%   did-schema `main`, which does not declare it until did-schema's side
%   lands. So that BOTH states are exercised in every CI run, whatever
%   did-schema `main` holds, this copies the loaded schema to a temporary
%   folder and, in every class file of the copy, edits each `statistics`
%   declaration whose entry declares a `variable` (the shared statistics
%   entry, in every copy of it): DECLARED true adds a `conditions` field, a
%   verbatim copy of the statement class's own `conditions` declaration (the
%   shared condition-entry shape of T6, with did-schema's own sub-fields,
%   types and documentation), as the entry's last field; DECLARED false
%   removes a `conditions` field the entry declares. An entry already in the
%   asked state is left as it is. It then points the schema cache at the
%   copy, asserts voltage's cell reads as asked, and registers the teardowns
%   that point the cache back and delete the copy.
%
%   COUNTS: class_files (read), entries (statistics declarations with a
%   `variable`, the denominator), changed (those edited). Printed first.
%
%   The declarations are moved as text, the way contrastMetricsSchema edits
%   a copy, so nothing else in a file moves.

declared = logical(declared);
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
files = did2.schema.cache.classFilesIn(tmp);
cond = conditionsDeclaration(testCase, files);
names = sort(files.keys());
counts = struct('class_files', numel(names), 'entries', 0, 'changed', 0);
for k = 1:numel(names)
    f = files(names{k});
    t = fileread(f);
    if isempty(regexp(t, '"name"\s*:\s*"statistics"', 'once'))
        continue;
    end
    [t, nEntries, nChanged] = rewrite(t, cond, declared, names{k});
    counts.entries = counts.entries + nEntries;
    counts.changed = counts.changed + nChanged;
    if nChanged > 0
        jsondecode(t);   % still JSON
        fid = fopen(f, 'w', 'n', 'UTF-8');
        fwrite(fid, t, 'char');
        fclose(fid);
    end
end
fprintf(['statisticsConditionsSchema(declared = %d): %d class file(s) read, %d shared ' ...
    'statistics entr(y/ies) found, %d edited\n'], declared, counts.class_files, ...
    counts.entries, counts.changed);
assertGreaterThan(testCase, counts.entries, 0, ...
    'the loaded schema declares no statistics entry with a `variable`');
did2.schema.cache.setSchemaPath(tmp);
% (added after the rmdir, so it runs before it)
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
assertTrue(testCase, did2.unittest.helpers.schemaDeclares('voltage', ...
    {'value', 'statistics', 'variable'}), 'the copy declares no statistics entry on voltage');
assertEqual(testCase, did2.unittest.helpers.schemaDeclares('voltage', ...
    {'value', 'statistics', 'conditions', 'variable'}), declared, ...
    sprintf('the copy does not read as statistics conditions declared = %d', declared));
end

function decl = conditionsDeclaration(testCase, files)
% the statement class's own `conditions` declaration, as text
cls = 'statement';
if ~isKey(files, cls)
    cls = 'subject_statement';   % before 2026-10-08
end
assertTrue(testCase, isKey(files, cls), 'the schema in use has no statement class');
t = fileread(files(cls));
s = regexp(t, '"name"\s*:\s*"conditions"');
assertEqual(testCase, numel(s), 1, [cls ': expected one conditions declaration']);
objStart = find(t(1:s - 1) == '{', 1, 'last');
decl = t(objStart:closing(t, objStart));
end

function [t, nEntries, nChanged] = rewrite(t, cond, declared, cls)
nEntries = 0;
nChanged = 0;
starts = regexp(t, '"name"\s*:\s*"statistics"');
for q = numel(starts):-1:1   % last first, so earlier offsets hold
    s = starts(q);
    objStart = find(t(1:s - 1) == '{', 1, 'last');
    objEnd = closing(t, objStart);
    obj = t(objStart:objEnd);
    lb = regexp(obj, '"fields"\s*:\s*\[', 'end', 'once');
    if isempty(lb)
        continue;
    end
    rb = closing(obj, lb);
    [items, names] = elements(obj(lb:rb));
    if ~any(strcmp(names, 'variable'))
        continue;   % not the shared statistics entry
    end
    nEntries = nEntries + 1;
    isCond = strcmp(names, 'conditions');
    if declared
        if any(isCond)
            continue;   % already declared
        end
        kept = [items, {cond}];
    else
        if ~any(isCond)
            continue;   % already undeclared
        end
        kept = items(~isCond);
    end
    indent = regexp(obj(lb + 1:end), '^\s*', 'match', 'once');
    list = ['[' indent strjoin(kept, [',' indent]) ']'];
    obj = [obj(1:lb - 1) list obj(rb + 1:end)];
    t = [t(1:objStart - 1) obj t(objEnd + 1:end)];
    nChanged = nChanged + 1;
end
if nChanged > 0 && nEntries == 0
    error('did2:unittest:statisticsConditionsSchema', '%s: edited no entry', cls);
end
end

function [items, names] = elements(list)
% the top-level objects of the JSON array LIST (from '[' to ']'), as text,
% and each one's `name`
items = {};
names = {};
i = 2;
while i < numel(list)
    if list(i) == '{'
        e = closing(list, i);
        items{end+1} = list(i:e); %#ok<AGROW>
        names{end+1} = regexp(items{end}, '^\{\s*"name"\s*:\s*"([^"]*)"', 'tokens', 'once'); %#ok<AGROW>
        if isempty(names{end}); names{end} = ''; else; names{end} = names{end}{1}; end
        i = e + 1;
    else
        i = i + 1;
    end
end
end

function e = closing(t, s)
% the index of the bracket closing the one at S, skipping JSON strings
depth = 0;
inStr = false;
esc = false;
for i = s:numel(t)
    c = t(i);
    if inStr
        if esc
            esc = false;
        elseif c == '\'
            esc = true;
        elseif c == '"'
            inStr = false;
        end
        continue;
    end
    if c == '"'
        inStr = true;
    elseif c == '{' || c == '['
        depth = depth + 1;
    elseif c == '}' || c == ']'
        depth = depth - 1;
        if depth == 0
            e = i;
            return;
        end
    end
end
error('did2:unittest:statisticsConditionsSchema', 'unbalanced JSON from index %d', s);
end
