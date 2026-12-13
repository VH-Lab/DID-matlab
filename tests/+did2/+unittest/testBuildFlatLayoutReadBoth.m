function tests = testBuildFlatLayoutReadBoth
%TESTBUILDFLATLAYOUTREADBOTH DID-matlab reads a FLAT v2 document, and reads
%   a did_v1 document (nested) as stored. did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [flat document layout is the target]; 2026-12-01 [no nested
%   v2; layout switch is temporary] ("a document is did_v1 nested or did_v2
%   flat"; no nested-v2 reader is kept), [one meaning per name, per-class
%   constraints], [shared-name query allowed].
%
%   The layout: no class blocks, every field at the top level in one
%   namespace, the document's id at `id`. Documents are built on the loaded
%   schema (did2.build). The tests check that
%     - every document chain of the loaded schema is one namespace;
%     - a built document is flat and validates, and a nested v2 document is
%       refused (no nested-v2 reader, [no nested v2]);
%     - rehydrate, matrixFieldPaths and queryablePaths read top-level paths;
%     - did2.document.idOf reads the id of a flat document and of a did_v1
%       one; did2.document/get and did2.query read `id` on a flat document
%       and `base.id` on a did_v1 one, each by its own path (the
%       switch-window aliases were removed with the switch, did-schema#556);
%       compileQuery answers both from documents.id.
%   Until 2026-12-12 this file compared each read with the nested layout on
%   a nested schema set; that layout's code is removed.
%
%   Run with:  results = runtests('did2.unittest.testBuildFlatLayoutReadBoth');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 flat-layout read tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
flat = did2.schema.cache.shared();
sid = did.ido.unique_id();
testCase.TestData.sid = sid;

% documents built and validated on the loaded (flat) schema
docs = struct('name', {}, 'flat', {});
docs(end+1) = struct('name', 'entity', 'flat', did2.build.document('entity', ...
    struct('type', did2.build.term('', 'organism'), 'local_identifier', 'mouse 7'), ...
    'SessionId', sid));
docs(end+1) = struct('name', 'observation', 'flat', did2.build.statement('observation', ...
    did.ido.unique_id(), reg('voltage'), did2.build.valueCell('voltage', [0.01 0.02 0.03]), ...
    'Dimensions', did2.build.dimension(reg('time'), 3), ...
    'Covariates', did2.build.covariate(reg('time'), 0, 'Unit', 'second', 'Origin', 0, 'Spacing', 0.1), ...
    'Conditions', did2.build.condition(reg('Temperature'), 'Quantity', 22, 'Unit', 'celsius'), ...
    'MethodParameters', did2.build.parameter(reg('Threshold'), 'Value', 100), ...
    'TimeReferenceIds', {did.ido.unique_id()}, 'InstrumentId', did.ido.unique_id(), ...
    'SessionId', sid, 'ValueKind', 'voltage'));
testCase.TestData.docs = docs;

% blank documents of classes and kinds that declare `matrix` fields, for
% matrixFieldPaths (read from document_class only)
blanks = {flat.buildBlankDocument('observation', 'polynomial'), ...
    flat.buildBlankDocument('observation', 'position'), ...
    flat.buildBlankDocument('observation', 'voltage'), ...
    flat.buildBlankDocument('entity')};
testCase.TestData.blanks = blanks;
testCase.TestData.flat = flat;
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the schema ===========================================

function testEveryDocumentChainIsOneNamespace(testCase)
% the loaded classes are flat: no document's chain (a class, with its value
% kind when it takes one) declares one field name twice, so one namespace
% holds every field. Denominator first.
c = testCase.TestData.flat;
c.loadAllSchemas();
names = c.loadedClasses.keys();
concrete = names(cellfun(@(n) ~isAbstract(c, n), names));
kinds = {};
directions = {};
root = '';
for k = 1:numel(concrete)
    rule = c.valueKindRule(concrete{k});
    if ~isempty(rule) && ~any(strcmp(c.superclasses(concrete{k}), char(rule.root)))
        directions{end+1} = concrete{k}; %#ok<AGROW>
        root = char(rule.root);
    end
end
% a value kind: a concrete descendant of the rule's root whose whole chain is
% the root, its ancestors and its descendants. A class that also descends
% from something else (clock_alignment, a relation; a named calculator, a
% statement) is a document class of its own, not a kind a direction lists.
if ~isempty(root)
    upper = [{root}, c.superclasses(root)];
    for k = 1:numel(concrete)
        chain = c.classChain(concrete{k});
        if ~any(strcmp(chain, root))
            continue;
        end
        inTree = cellfun(@(x) any(strcmp(upper, x)) || any(strcmp(c.superclasses(x), root)), chain);
        if all(inTree)
            kinds{end+1} = concrete{k}; %#ok<AGROW>
        end
    end
end
verifyNotEmpty(testCase, directions, 'no class takes a value kind: nothing was measured');
verifyNotEmpty(testCase, kinds, 'no value kind found: nothing was measured');
checked = 0;
clashes = {};
for k = 1:numel(concrete)
    clashes = [clashes, clashesOf(c, concrete{k}, '')]; %#ok<AGROW>
    checked = checked + 1;
end
for d = 1:numel(directions)
    for j = 1:numel(kinds)
        clashes = [clashes, clashesOf(c, directions{d}, kinds{j})]; %#ok<AGROW>
        checked = checked + 1;
    end
end
fprintf('testEveryDocumentChainIsOneNamespace: %d document chain(s) checked (%d concrete classes; %d direction(s) x %d kind(s)); %d clash(es)\n', ...
    checked, numel(concrete), numel(directions), numel(kinds), numel(clashes));
verifyEmpty(testCase, clashes, strjoin(clashes, '; '));
end

% ===================== validateDocument ======================================

function testABuiltDocumentIsFlatAndValidates(testCase)
docs = testCase.TestData.docs;
for k = 1:numel(docs)
    f = docs(k).flat;
    verifyTrue(testCase, isfield(f, 'id') && ~isfield(f, 'base'), docs(k).name);
    testCase.TestData.flat.validateDocument(f);   % no error
end
end

function testANestedV2DocumentIsRefused(testCase)
% [no nested v2; layout switch is temporary]: no nested-v2 reader. The
% entity's own fields put back in an `entity` block are refused for the block.
f = testCase.TestData.docs(1).flat;
n = rmfield(f, {'entity_type', 'local_identifier'});
n.entity = struct('entity_type', f.entity_type, 'local_identifier', f.local_identifier);
verifyError(testCase, @() testCase.TestData.flat.validateDocument(n), ...
    'did2:validation:undeclaredField');
end

function testFlatFieldChecksNameTheTopLevelPath(testCase)
f = testCase.TestData.docs(1).flat;   % the entity
g = rmfield(f, 'entity_type');
try
    testCase.TestData.flat.validateDocument(g);
    verifyFail(testCase, 'a flat entity with no type validated');
catch err
    verifyEqual(testCase, err.identifier, 'did2:validation:missingField');
    verifySubstring(testCase, err.message, 'Required field "entity_type"');
end
g = f;
g.not_a_field = 1;
verifyError(testCase, @() testCase.TestData.flat.validateDocument(g), ...
    'did2:validation:undeclaredField');
g = f;
g.local_identifier = 7;   % char declared
verifyError(testCase, @() testCase.TestData.flat.validateDocument(g), ...
    'did2:validation:typeMismatch');
end

% ===================== rehydrate, matrixFieldPaths, queryablePaths ============

function testRehydrateRestoresTopLevelFields(testCase)
docs = testCase.TestData.docs;
for k = 1:numel(docs)
    f = docs(k).flat;
    r = testCase.TestData.flat.rehydrate(jsondecode(jsonencode(f)));
    verifyEqual(testCase, sort(fieldnames(r)), sort(fieldnames(f)), docs(k).name);
end
e = docs(2).flat;
e.conditions = [];
r = testCase.TestData.flat.rehydrate(jsondecode(jsonencode(e)));
verifyTrue(testCase, isstruct(r.conditions) && isempty(r.conditions), ...
    'a flat structure array is restored at the top level');
end

function testMatrixPathsStartAtAField(testCase)
c = testCase.TestData.flat;
items = [{testCase.TestData.docs.flat}, testCase.TestData.blanks];
found = 0;
for k = 1:numel(items)
    dc = items{k}.document_class;
    sc = dc.superclasses;
    if iscell(sc); sc = [sc{:}]; end
    classes = [{char(dc.class_name)}, arrayfun(@(x) char(x.class_name), sc, 'UniformOutput', false)];
    names = {};
    for j = 1:numel(classes)
        tagged = c.fieldsFor(classes{j});
        for i = 1:numel(tagged)
            names{end+1} = char(tagged(i).fieldDef.name); %#ok<AGROW>
        end
    end
    pf = c.matrixFieldPaths(items{k});
    for j = 1:numel(pf)
        verifyTrue(testCase, any(strcmp(names, pf{j}{1})), ...
            sprintf('%s: %s starts at a declared field', char(dc.class_name), strjoin(pf{j}, '.')));
    end
    found = found + numel(pf);
end
verifyGreaterThan(testCase, found, 0, 'no matrix field in any document: nothing was measured');
end

function testQueryablePathsHaveNoBlock(testCase)
c = testCase.TestData.flat;
c.loadAllSchemas();
pf = c.queryablePaths();
fprintf('testQueryablePathsHaveNoBlock: %d scalar path(s), %d array path(s)\n', ...
    numel(pf.scalar), numel(pf.array));
verifyNotEmpty(testCase, pf.scalar);
verifyTrue(testCase, any(strcmp({pf.scalar.path}, 'id')));
verifyFalse(testCase, any(strcmp({pf.scalar.path}, 'base.id')));
verifyFalse(testCase, any(strcmp({pf.scalar.path}, 'entity.local_identifier')));
verifyTrue(testCase, any(strcmp({pf.scalar.path}, 'local_identifier')));
end

% ===================== the id, flat and did_v1 ================================

function testIdOfReadsAFlatAndAV1Document(testCase)
f = testCase.TestData.docs(1).flat;
v1 = struct('document_class', struct('class_name', 'subject', 'schema_version', 'did_v1'), ...
    'base', struct('id', 'v1-id', 'session_id', 's'));
verifyEqual(testCase, did2.document.idOf(f), f.id);
verifyEqual(testCase, did2.document.idOf(v1), 'v1-id');
df = did2.document(f);
verifyEqual(testCase, did2.document.idOf(df), f.id);
verifyEqual(testCase, did2.document.idOf(struct('x', 1)), '');
verifyEqual(testCase, df.get('id'), f.id);
% no switch-window alias: `base.id` is a did_v1 document's path only
% ([base.id read through the switch window], "it is removed with the
% switch"; did-schema#556)
verifyError(testCase, @() df.get('base.id'), 'did2:document:missingField');
verifyEqual(testCase, did2.document(v1).get('base.id'), 'v1-id');
end

function testQueryReadsIdOfAFlatDocumentAndBaseIdOfAV1One(testCase)
% each shape by its own path; the switch-window aliases are gone ([base.id
% read through the switch window], [class-prefixed reads through the switch
% window]: "it is removed with the switch"; did-schema#556)
f = testCase.TestData.docs(1).flat;
df = did2.document(f);
v1 = did2.document(struct('document_class', struct('class_name', 'subject', ...
    'schema_version', 'did_v1'), 'base', struct('id', 'v1-id', 'session_id', 's')));
verifyTrue(testCase, did2.query('id', 'exact_string', f.id).matches(df));
verifyFalse(testCase, did2.query('id', 'exact_string', 'other').matches(df));
verifyTrue(testCase, did2.query('id', 'hasfield').matches(df));
verifyFalse(testCase, did2.query('base.id', 'exact_string', f.id).matches(df));
verifyFalse(testCase, did2.query('base.id', 'hasfield').matches(df));
verifyTrue(testCase, did2.query('base.id', 'exact_string', 'v1-id').matches(v1));
verifyFalse(testCase, did2.query('id', 'exact_string', 'v1-id').matches(v1));
% a query that finds either ORs the two ([a query may join v1 and v2 documents])
q = did2.query('id', 'exact_string', f.id) | did2.query('base.id', 'exact_string', f.id);
verifyTrue(testCase, q.matches(df));
% a field named like a block is a top-level field on a flat document, read
% by its own path only
verifyTrue(testCase, did2.query('local_identifier', 'exact_string', 'mouse 7').matches(df));
verifyFalse(testCase, did2.query('entity.local_identifier', 'exact_string', 'mouse 7').matches(df));
end

function testCompileQueryAnswersEachIdPathFromTheColumn(testCase)
q = did2.query('base.id', 'exact_string', 'abc');
[sqlV1, pV1, exactV1] = did2.database.compileQuery(q);
verifySubstring(testCase, sqlV1, 'documents.id');
verifySubstring(testCase, sqlV1, '$.base.id');   % only a document with base.id
verifyEqual(testCase, pV1, {'abc'});
verifyTrue(testCase, exactV1);
[sqlFlat, pFlat, exactFlat] = did2.database.compileQuery(did2.query('id', 'exact_string', 'abc'));
verifySubstring(testCase, sqlFlat, 'documents.id');
verifySubstring(testCase, sqlFlat, '$.base');    % only a document with no base
verifyEqual(testCase, pFlat, {'abc'});
verifyTrue(testCase, exactFlat);
[sqlHas, ~, exactHas] = did2.database.compileQuery(did2.query('base.id', 'hasfield'));
verifySubstring(testCase, sqlHas, '$.base.id');
verifyFalse(testCase, contains(sqlHas, '$.id'''));
verifyFalse(testCase, exactHas);
% a path read with json_extract is never counted exact
[~, ~, exactName] = did2.database.compileQuery(did2.query('name', 'exact_string', 'x'), ...
    'PresentClasses', containers.Map('KeyType', 'char', 'ValueType', 'logical'));
verifyFalse(testCase, exactName);
end

% ===================== helpers ===============================================

function c = row(c)
c = reshape(c, 1, []);
end

function c = clashesOf(cache, className, kind)
% field names two classes of one document's chain both declare
c = {};
tagged = cache.fieldsFor(className);
if ~isempty(kind)
    own = cache.classChain(className);
    extra = cache.fieldsFor(kind);
    extra = extra(~ismember({extra.declaringClass}, own));
    tagged = [tagged, extra];
end
if isempty(tagged)
    return;
end
names = cellfun(@(d) char(d.name), {tagged.fieldDef}, 'UniformOutput', false);
[u, ~, j] = unique(names);
n = accumarray(j(:), 1);
for k = find(n(:)' > 1)
    c{end+1} = sprintf('%s%s: %s', className, kindTag(kind), u{k}); %#ok<AGROW>
end
end

function t = kindTag(kind)
t = '';
if ~isempty(kind)
    t = [' + ' kind];
end
end

function tf = isAbstract(cache, name)
s = cache.getClass(name);
tf = isfield(s, 'document_class') && isfield(s.document_class, 'abstract') ...
    && isequal(s.document_class.abstract, true);
end

function t = reg(name)
% a registered term ({node, name}, did2.unittest.helpers.registeredTerm): a
% bound variable or a dimension's term is one, so these documents build with
% BindingConformance armed ([nested check lands before arming], did-schema
% did_v2_go_forward_class_audit.md)
t = did2.unittest.helpers.registeredTerm(name);
end
