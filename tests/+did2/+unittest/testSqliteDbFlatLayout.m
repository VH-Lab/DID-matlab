function tests = testSqliteDbFlatLayout
% testSqliteDbFlatLayout - did2.database.sqlitedb on a FLAT schema (step 3 of
%   the flat-layout plan, Waltham-Data-Science/did-schema#414; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [flat document layout is the target], 2026-12-01 [no nested
%   v2; layout switch is temporary], [shared-name query allowed]).
%
%   setupOnce copies the minimal fixture schema (tests/+did2/fixtures/
%   schema_minimal; every v2 document is flat, and its root names the
%   creation time `creation_timestamp`, its V_eta name). One database then holds flat v2 documents (fields at
%   the top level, the id at `id`) beside a carried did_v1 document (nested,
%   `base.id`), as a database on the flat layout will. The tests check that
%   add, get, search, searchValues, searchJson and jsonById read both
%   shapes, and that
%   every search returns exactly what did2.query's in-memory evaluator
%   returns over the stored documents. The nested suite (testSqliteDb*) runs
%   on the fixture as it is and is not touched.
%
%   The whole file is filtered out if mksqlite is not on the MATLAB path.
%
%   Run with:  results = runtests('did2.unittest.testSqliteDbFlatLayout');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
if isempty(which('mksqlite'))
    assumeFail(testCase, ...
        'mksqlite is not on the MATLAB path; skipping the v2 SQLite flat-layout tests.');
end
thisDir = fileparts(mfilename('fullpath'));
fixtureDir = fullfile(fileparts(thisDir), 'fixtures', 'schema_minimal');
tmp = tempname;
mkdir(tmp);
copyfile(fullfile(fixtureDir, '*.json'), tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
renameDatestamp(fullfile(tmp, 'base.json'));
did2.schema.cache.setSchemaPath(tmp);
testCase.TestData.schemaDir = tmp;
end

function teardownOnce(~)
did2.schema.cache.resetSingleton();
end

function setup(testCase)
testCase.TestData.tmpFile = [tempname() '.sqlite'];
testCase.TestData.db = did2.database.sqlitedb(testCase.TestData.tmpFile);
end

function teardown(testCase)
try
    testCase.TestData.db.close();
catch
end
if isfile(testCase.TestData.tmpFile)
    delete(testCase.TestData.tmpFile);
end
end

% ---- the schema and its paths ----

function testQueryablePathsHaveNoBlock(testCase)
paths = testCase.TestData.db.testHookQueryableScalarPaths();
verifyTrue(testCase, all(ismember({'id', 'name', 'value'}, paths)));
verifyFalse(testCase, any(ismember({'base.id', 'base.name', 'demoA.value'}, paths)));
end

% ---- add / get ----

function testAFlatDocumentIsStoredAndReadBack(testCase)
db = testCase.TestData.db;
doc = flatDemoA('alice', 'a1');
report = db.add(doc);
verifyEqual(testCase, report.validated, 1);
id = doc.documentProperties.id;
verifyTrue(testCase, db.has(id));
got = db.get(id).toStruct();
verifyEqual(testCase, got.id, id);
verifyEqual(testCase, got.value, 'a1');
verifyFalse(testCase, isfield(got, 'base'));
verifyEqual(testCase, db.allIds(), {id});
end

function testANestedV2DocumentIsRefused(testCase)
% [no nested v2]: on a flat schema a v2 document is flat
verifyError(testCase, @() testCase.TestData.db.add(nestedDemoA('bob', 'b1')), ...
    'did2:validation:undeclaredField');
verifyEqual(testCase, testCase.TestData.db.count(), 0);
end

function testAFlatDocumentWithNoIdIsRefused(testCase)
doc = flatDemoA('carol', 'c1');
s = rmfield(doc.documentProperties, 'id');
verifyError(testCase, @() testCase.TestData.db.add(did2.document(s), 'Validate', false), ...
    'did2:database:missingField');
end

% ---- search: both shapes, one answer ----

function testEachIdPathFindsItsOwnShape(testCase)
% `id` is a flat document's id, `base.id` a did_v1 one's; the switch-window
% alias that read `base.id` from a flat `id` was removed with the switch
% ([base.id read through the switch window], did-schema#556). An `or` of the
% two finds either ([a query may join v1 and v2 documents]).
db = testCase.TestData.db;
[flatIds, v1Id] = fill(db);
verifyEqual(testCase, db.searchIds(did2.query('id', 'exact_string', flatIds{1})), flatIds(1));
verifyEmpty(testCase, db.searchIds(did2.query('id', 'exact_string', v1Id)));
verifyEqual(testCase, db.searchIds(did2.query('base.id', 'exact_string', v1Id)), {v1Id});
verifyEmpty(testCase, db.searchIds(did2.query('base.id', 'exact_string', flatIds{1})));
either = did2.query('id', 'exact_string', flatIds{1}) | did2.query('base.id', 'exact_string', flatIds{1});
verifyEqual(testCase, db.searchIds(either), flatIds(1));
either = did2.query('id', 'exact_string', v1Id) | did2.query('base.id', 'exact_string', v1Id);
verifyEqual(testCase, db.searchIds(either), {v1Id});
end

function testSearchesAgreeWithTheEvaluator(testCase)
db = testCase.TestData.db;
[flatIds, v1Id] = fill(db);
queries = {
    did2.query('base.id', 'exact_string', flatIds{2})
    did2.query('base.id', 'exact_string', v1Id)
    did2.query('base.id', '~exact_string', flatIds{2})
    did2.query('base.id', 'exact_string_anycase', upper(flatIds{1}))
    did2.query('base.id', 'regexp', ['^' flatIds{3}(1:6)])
    did2.query('base.id', 'hasfield')
    did2.query('base.id', '~hasfield')
    or(did2.query('base.id', 'exact_string', flatIds{1}), did2.query('base.id', 'exact_string', v1Id))
    or(did2.query('id', 'exact_string', flatIds{1}), did2.query('base.id', 'exact_string', v1Id))
    did2.query('id', 'exact_string', flatIds{1})
    did2.query('id', 'exact_string', v1Id)
    did2.query('id', '~exact_string', flatIds{2})
    did2.query('id', 'exact_string_anycase', upper(flatIds{1}))
    did2.query('id', 'regexp', ['^' flatIds{3}(1:6)])
    did2.query('id', 'hasfield')
    did2.query('id', '~hasfield')
    did2.query('name', 'exact_string', 'alice')
    did2.query('name', 'contains_string', 'a')
    did2.query('name', '~exact_string', 'alice')
    did2.query('value', 'exact_string', 'a1')
    did2.query('axes[*].unit', 'exact_string', 'um')
    and(did2.query('', 'isa', 'demoA'), did2.query('name', 'exact_string', 'bob'))
    did2.query('', 'isa', 'demoArray')
    did2.query('demoA.value', 'exact_string', 'a1')
    did2.query('base.name', 'exact_string', 'v1 passthrough')
    % '<class>.<field>' on a flat document: read as written, never from
    % its top-level <field> ([class-prefixed reads through the switch
    % window] was removed with the switch, did-schema#556)
    did2.query('base.name', 'exact_string', 'alice')
    did2.query('demoA.name', 'exact_string', 'bob')
    did2.query('demoA.value', '~exact_string', 'a1')
    did2.query('demoA.value', 'hasfield')
    did2.query('demoA.value', '~hasfield')
    did2.query('demoArray.axes[*].unit', 'exact_string', 'um')
    did2.query('demoArray.value', 'exact_string', 'a1')
    did2.query('demoB.value', 'exact_string', 'a1')
    or(did2.query('demoA.value', 'exact_string', 'b2'), did2.query('name', 'exact_string', 'erin'))
    };
docs = cellfun(@(id) db.get(id), db.allIds(), 'UniformOutput', false);
fprintf('testSearchesAgreeWithTheEvaluator: %d queries over %d stored documents (%d flat, 1 did_v1)\n', ...
    numel(queries), numel(docs), numel(flatIds));
verifyEqual(testCase, numel(docs), numel(flatIds) + 1);
for k = 1:numel(queries)
    q = queries{k};
    expect = {};
    for d = 1:numel(docs)
        if q.matches(docs{d})
            expect{end+1} = did2.document.idOf(docs{d}); %#ok<AGROW>
        end
    end
    got = db.searchIds(q);
    verifyEqual(testCase, sort(reshape(got, 1, [])), sort(reshape(expect, 1, [])), ...
        sprintf('query %d (%s %s)', k, q.searchstructure(1).field, q.searchstructure(1).operation));
end
end

function testAClassPrefixedPathIsReadAsWritten(testCase)
% [class-prefixed reads through the switch window] (did-schema
% did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-03) was removed with
% the switch (did-schema#556): demoA.value finds no flat document (none has
% a `demoA` field); the flat path `value` finds them
db = testCase.TestData.db;
flatIds = fill(db);
verifyEmpty(testCase, db.searchIds(did2.query('demoA.value', 'exact_string', 'b2')));
verifyEmpty(testCase, db.searchIds(did2.query('demoA.value', 'hasfield')));
verifyEqual(testCase, db.searchIds(did2.query('value', 'exact_string', 'b2')), flatIds(2));
end

function testASharedNameMatchesEveryClass(testCase)
% [shared-name query allowed]: `name` (base) on a demoA and a demoArray
db = testCase.TestData.db;
a = flatDemoA('dora', 'd1');
b = flatDemoArray('dora', struct('unit', {'um', 'ms'}));
db.add({a, b});
hits = db.searchIds(did2.query('name', 'exact_string', 'dora'));
verifyEqual(testCase, sort(reshape(hits, 1, [])), ...
    sort({a.documentProperties.id, b.documentProperties.id}));
end

function testSearchValuesSearchJsonAndJsonByIdReadFlatPaths(testCase)
db = testCase.TestData.db;
[flatIds, v1Id] = fill(db);
q = did2.query('id', 'exact_string', flatIds{1});
rows = db.searchValues(q, {'value', 'name', 'document_class.class_name'});
verifyNumElements(testCase, rows, 1);
verifyEqual(testCase, rows(1).doc_id, flatIds{1});
verifyEqual(testCase, rows(1).values, {'a1', 'alice', 'demoA'});
rows = db.searchJson(q, {'value', 'name'});
verifyNumElements(testCase, rows, 1);
verifyEqual(testCase, rows(1).doc_id, flatIds{1});
verifyEqual(testCase, rows(1).values, {'a1', 'alice'});
rows = db.jsonById({flatIds{2}, v1Id}, {'name'});
verifyNumElements(testCase, rows, 2);
verifyEqual(testCase, rows(1).doc_id, flatIds{2});
verifyEqual(testCase, rows(1).values, {'bob'});
verifyEqual(testCase, rows(2).doc_id, v1Id);
end

% ---- helpers ----

function [flatIds, v1Id] = fill(db)
docs = {flatDemoA('alice', 'a1'), flatDemoA('bob', 'b2'), ...
    flatDemoArray('erin', struct('unit', {'um', 's'}))};
db.add(docs);
flatIds = cellfun(@(d) d.documentProperties.id, docs, 'UniformOutput', false);
v1 = makeV1Body('aaaa1111bbbb2222_flatlayoutv1_01');
db.add(did2.document(v1));
v1Id = v1.base.id;
end

function doc = nestedDemoA(name, value)
% the flat demoA put back into class blocks: the nested v2 shape no reader
% accepts ([no nested v2; layout switch is temporary])
f = flatDemoA(name, value).toStruct();
s = struct('document_class', f.document_class, 'depends_on', f.depends_on);
s.base = struct('id', f.id, 'session_id', f.session_id, 'name', f.name, ...
    'creation_timestamp', f.creation_timestamp);
s.demoA = struct('value', f.value);
doc = did2.document(s);
end

function doc = flatDemoA(name, value)
% did2.document.blank writes the flat document
doc = did2.document.blank('demoA');
doc = doc.set('session_id', sprintf('session-%s', name));
doc = doc.set('name', name);
doc = doc.set('creation_timestamp', '2024-06-01T12:00:00.000Z');
doc = doc.set('value', value);
end

function doc = flatDemoArray(name, axes)
doc = did2.document.blank('demoArray');
doc = doc.set('session_id', sprintf('session-%s', name));
doc = doc.set('name', name);
doc = doc.set('creation_timestamp', '2024-06-01T12:00:00.000Z');
doc = doc.set('axes', axes);
end

function b = makeV1Body(id)
% a did_v1 body as testSqliteDb's makeV1Body writes it (nested, base.id)
b = struct();
b.document_class = struct( ...
    'definition', '$NDIDOCUMENTPATH/demoArray.json', ...
    'validation', '$NDISCHEMAPATH/demoArray_schema.json', ...
    'class_name', 'demoArray', ...
    'property_list_name', 'demoArray', ...
    'class_version', 1, ...
    'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'), ...
    'schema_version', 'did_v1');
b.depends_on = struct('name', 'underlying', 'value', 'aaaa1111bbbb2222_0000000000000001');
b.base = struct('id', id, 'session_id', 'aaaa1111bbbb2222_session00000001', ...
    'name', 'v1 passthrough', 'datestamp', '2024-06-01T12:00:00.000Z');
b.demoArray = struct('axes', [], 'legacy_v1_field', 'only v1 has this');
end

function renameDatestamp(file)
txt = fileread(file);
if contains(txt, '"name": "creation_timestamp"') && ~contains(txt, '"name": "datestamp"')
    return;   % the fixture already names it creation_timestamp
end
if numel(strfind(txt, '"name": "datestamp"')) ~= 1
    error('testSqliteDbFlatLayout:anchor', '%s: expected one "name": "datestamp".', file);
end
writeText(file, strrep(txt, '"name": "datestamp"', '"name": "creation_timestamp"'));
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('testSqliteDbFlatLayout:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
