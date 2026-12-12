function tests = testSqliteDbMixedKindLeaf
% testSqliteDbMixedKindLeaf - no silent mixed-type comparison in the SQLite
%   store: documents of different value kinds that share a leaf path are
%   filtered by the kind of the stored value, never compared across kinds.
%
%   Waltham-Data-Science/did-schema#414, acceptance item "No silent
%   mixed-type comparison in the SQLite store: per-kind indexing or a type
%   check in the query layer, with a test that mixes kinds and must fail or
%   filter", under Decided by Jess Haley, 2026-11-30 [flat document layout is
%   the target] (did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   "value leaves compared within one kind, no mixed-type comparison in the
%   SQLite store"). The type check is in did2.database.compileQuery (its exact
%   forms are guarded by the stored value's JSON type, textGuard / numGuard;
%   a form with no guard is rechecked in memory by did2.query). This is the
%   test the item asks for.
%
%   THE FIXTURE. In v2 a leaf such as `value.source_numeric` is shared by
%   every quantity kind, and a kind can hold a number, a text, a logical or a
%   struct at a path another kind uses. The minimal fixture schema has no
%   value kinds, so each document's open struct `multiscales` (demoA,
%   unconstrained sub-fields) stands in for `value`: every document holds
%   `multiscales.kind` (its stand-in kind) and, under the ONE shared leaf
%   `multiscales.source_numeric`, a value of that kind -- the number 5, the
%   number 7, the text '5', the text 'abc', the logical true, a struct, or
%   nothing. SQLite would equate several of them (CAST('5' AS REAL) is 5,
%   CAST('abc' AS REAL) is 0, a JSON true is 1).
%
%   Each query's hits must be (1) exactly the documents of the kind the
%   operator compares (stated by hand below, not derived), and (2) exactly
%   what did2.query's in-memory evaluator returns over the stored documents.
%   It runs on the fixture as it is (nested: `demoA.multiscales...`) and on a
%   copy marked `"layout": "flat"` (`multiscales...` at the top level), as
%   testSqliteDbFlatLayout makes it.
%
%   The whole file is filtered out if mksqlite is not on the MATLAB path.
%
%   Run with:  results = runtests('did2.unittest.testSqliteDbMixedKindLeaf');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
if isempty(which('mksqlite'))
    assumeFail(testCase, ...
        'mksqlite is not on the MATLAB path; skipping the mixed-kind SQLite tests.');
end
thisDir = fileparts(mfilename('fullpath'));
fixtureDir = fullfile(fileparts(thisDir), 'fixtures', 'schema_minimal');
tmp = tempname;
mkdir(tmp);
copyfile(fullfile(fixtureDir, '*.json'), tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
renameDatestamp(fullfile(tmp, 'base.json'));
writeText(fullfile(tmp, 'did_schema_meta.json'), sprintf('{\n    "layout": "flat"\n}\n'));
testCase.TestData.nestedDir = fixtureDir;
testCase.TestData.flatDir = tmp;
end

function teardownOnce(~)
did2.schema.cache.resetSingleton();
end

function setup(testCase)
testCase.TestData.tmpFile = [tempname() '.sqlite'];
end

function teardown(testCase)
if isfield(testCase.TestData, 'db')
    try
        testCase.TestData.db.close();
    catch
    end
end
if isfile(testCase.TestData.tmpFile)
    delete(testCase.TestData.tmpFile);
end
end

% ---- the tests ----

function testMixedKindsOnOneLeafFilterNested(testCase)
checkEveryQuery(testCase, false);
end

function testMixedKindsOnOneLeafFilterFlat(testCase)
checkEveryQuery(testCase, true);
end

% ---- the check ----

function checkEveryQuery(testCase, flat)
if flat
    did2.schema.cache.setSchemaPath(testCase.TestData.flatDir);
    verifyTrue(testCase, did2.schema.cache.shared().isFlat(), 'the copy is not flat');
else
    did2.schema.cache.setSchemaPath(testCase.TestData.nestedDir);
    verifyFalse(testCase, did2.schema.cache.shared().isFlat(), 'the fixture is not nested');
end
db = did2.database.sqlitedb(testCase.TestData.tmpFile);
testCase.TestData.db = db;
ids = fill(db, flat);
leaf = leafPath(flat, 'source_numeric');
others = @(keep) setdiff(fieldnames(ids)', keep);
% {query, the kinds whose documents it must return (by hand)}
cases = {
    did2.query(leaf, 'exact_number', 5),           {'num5'}
    did2.query(leaf, '~exact_number', 5),          others({'num5'})
    did2.query(leaf, 'greaterthan', 3),            {'num5', 'num7'}
    did2.query(leaf, '~greaterthan', 3),           others({'num5', 'num7'})
    did2.query(leaf, 'greaterthaneq', 0),          {'num5', 'num7'}
    did2.query(leaf, 'lessthan', 6),               {'num5'}
    did2.query(leaf, 'lessthaneq', 1),             {}
    did2.query(leaf, '~lessthan', 100),            others({'num5', 'num7'})
    did2.query(leaf, 'exact_string', '5'),         {'text5'}
    did2.query(leaf, '~exact_string', '5'),        others({'text5'})
    did2.query(leaf, 'exact_string_anycase', 'ABC'), {'textabc'}
    did2.query(leaf, 'contains_string', '5'),      {'text5'}
    did2.query(leaf, 'hasfield'),                  others({'absent'})
    did2.query(leaf, '~hasfield'),                 {'absent'}
    and(did2.query('', 'isa', 'demoA'), did2.query(leaf, 'greaterthan', 3)), {'num5', 'num7'}
    };
docs = cellfun(@(id) db.get(id), db.allIds(), 'UniformOutput', false);
kinds = fieldnames(ids)';
fprintf('testSqliteDbMixedKindLeaf (%s): %d queries over %d stored documents (%d kinds on one leaf, %s)\n', ...
    layoutName(flat), size(cases, 1), numel(docs), numel(kinds), leaf);
assertEqual(testCase, numel(docs), numel(kinds), 'one stored document per kind');
for k = 1:size(cases, 1)
    q = cases{k, 1};
    want = sort(cellfun(@(n) ids.(n), cases{k, 2}, 'UniformOutput', false));
    evaluator = {};
    for d = 1:numel(docs)
        if q.matches(docs{d})
            evaluator{end+1} = did2.document.idOf(docs{d}); %#ok<AGROW>
        end
    end
    got = sort(reshape(db.searchIds(q), 1, []));
    label = sprintf('%s query %d (%s %s): got {%s}', layoutName(flat), k, ...
        q.searchstructure(end).field, q.searchstructure(end).operation, ...
        strjoin(kindsOf(ids, got), ', '));
    verifyEqual(testCase, got, reshape(want, 1, []), ['by kind: ' label]);
    verifyEqual(testCase, got, sort(reshape(evaluator, 1, [])), ['the evaluator: ' label]);
end
end

% ---- helpers ----

function ids = fill(db, flat)
% one demoA per stand-in kind, each holding its kind's value (or none) at
% the shared leaf multiscales.source_numeric
values = struct( ...
    'num5', {{'mass', 5}}, ...
    'num7', {{'volume', 7}}, ...
    'text5', {{'text', '5'}}, ...
    'textabc', {{'text', 'abc'}}, ...
    'logical', {{'boolean', true}}, ...
    'struct', {{'term', struct('node', 'EMPTY:0000001', 'name', 'five')}}, ...
    'absent', {{'none'}});
ids = struct();
names = fieldnames(values);
for k = 1:numel(names)
    v = values.(names{k});
    ms = struct('kind', v{1});
    if numel(v) > 1
        ms.source_numeric = v{2};
    end
    doc = demoA(names{k}, ms, flat);
    db.add(doc);
    ids.(names{k}) = did2.document.idOf(doc.documentProperties);
end
end

function doc = demoA(name, multiscales, flat)
d = did2.document.blank('demoA');
d = d.set('base.session_id', sprintf('session-%s', name));
d = d.set('base.name', name);
if flat
    d = d.set('base.creation_timestamp', '2024-06-01T12:00:00.000Z');
end
d = d.set('demoA.value', name);
d = d.set('demoA.multiscales', multiscales);
if flat
    doc = did2.document(flatten(d.toStruct()));
else
    doc = d;
end
end

function p = leafPath(flat, leaf)
if flat
    p = ['multiscales.' leaf];
else
    p = ['demoA.multiscales.' leaf];
end
end

function n = layoutName(flat)
if flat
    n = 'flat';
else
    n = 'nested';
end
end

function k = kindsOf(ids, got)
% the stand-in kind of each id in GOT, for a legible failure
names = fieldnames(ids);
k = cell(1, numel(got));
for j = 1:numel(got)
    hit = names(cellfun(@(n) strcmp(ids.(n), got{j}), names));
    if isempty(hit)
        k{j} = got{j};
    else
        k{j} = hit{1};
    end
end
end

function f = flatten(s)
% a nested body as the flat layout holds it (testSqliteDbFlatLayout's
% flatten): the envelope kept, every block's fields at the top level
envelope = {'document_class', 'depends_on', 'file', 'files'};
f = struct();
names = fieldnames(s);
for k = 1:numel(names)
    if any(strcmp(names{k}, envelope))
        f.(names{k}) = s.(names{k});
    end
end
for k = 1:numel(names)
    if any(strcmp(names{k}, envelope))
        continue;
    end
    blk = s.(names{k});
    fns = fieldnames(blk);
    for j = 1:numel(fns)
        if isfield(f, fns{j})
            error('testSqliteDbMixedKindLeaf:collision', '"%s" is held by two blocks.', fns{j});
        end
        f.(fns{j}) = blk.(fns{j});
    end
end
end

function renameDatestamp(file)
txt = fileread(file);
if numel(strfind(txt, '"name": "datestamp"')) ~= 1
    error('testSqliteDbMixedKindLeaf:anchor', '%s: expected one "name": "datestamp".', file);
end
writeText(file, strrep(txt, '"name": "datestamp"', '"name": "creation_timestamp"'));
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('testSqliteDbMixedKindLeaf:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
