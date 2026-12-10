function tests = testBuildFlatLayoutReadBoth
%TESTBUILDFLATLAYOUTREADBOTH DID-matlab reads a FLAT v2 document when the
%   loaded schema says `"layout": "flat"`, and reads today's nested documents
%   unchanged when it does not (step 3 of the flat-layout plan,
%   Waltham-Data-Science/did-schema#414; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [flat document layout is the target]; 2026-12-01 [no nested
%   v2; layout switch is temporary], [one meaning per name, per-class
%   constraints], [shared-name query allowed]).
%
%   The decided layout: no class blocks, every field at the top level in one
%   namespace, the document's id at `id`. did-schema `main` does not declare
%   it yet. setupOnce therefore copies the loaded schema set and, in the COPY
%   only, adds `"layout": "flat"` to did_schema_meta.json; the class files
%   are the loaded ones, whose fields already share one namespace per
%   document (testEveryDocumentChainIsOneNamespace measures it). Documents are
%   built with today's (nested) builders on the loaded schema, then
%   flattened here (blocks merged into the top level, `base.id` -> `id`),
%   because the writers change only in step 7. The tests check that
%     - isFlat reads the key, and today's schema reads nested;
%     - a flattened document validates on the copy, and the nested one is
%       refused there (no nested-v2 reader, [no nested v2]);
%     - rehydrate, matrixFieldPaths and queryablePaths give on the copy what
%       they give on today's schema, with the block segment dropped;
%     - did2.document.idOf, did2.document/get('base.id') and did2.query read
%       the id of either shape; compileQuery answers `base.id` from
%       documents.id only when told the database is flat.
%   The one edit is a text insertion; a missing anchor is an error, never a
%   skip.
%
%   Run with:  results = runtests('did2.unittest.testBuildFlatLayoutReadBoth');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 flat-layout read-both tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
% the nested set this file compares with its flat copy, on either loaded schema
nested = did2.unittest.helpers.useNestedSchema(testCase);
src = nested.schemaPath;
sid = did.ido.unique_id();
testCase.TestData.sid = sid;
testCase.TestData.nestedIsFlat = nested.isFlat();

% documents built and validated on today's (nested) schema
docs = struct('name', {}, 'nested', {});
docs(end+1) = struct('name', 'entity', 'nested', did2.build.document('entity', ...
    struct('type', did2.build.term('', 'organism'), 'local_identifier', 'mouse 7'), ...
    'SessionId', sid));
docs(end+1) = struct('name', 'observation', 'nested', did2.build.statement('observation', ...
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
blanks = {nested.buildBlankDocument('observation', 'polynomial'), ...
    nested.buildBlankDocument('observation', 'position'), ...
    nested.buildBlankDocument('observation', 'voltage'), ...
    nested.buildBlankDocument('entity')};
testCase.TestData.blanks = blanks;

nested.loadAllSchemas();
testCase.TestData.nestedPaths = nested.queryablePaths();
testCase.TestData.nested = nested;

tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
setFlat(fullfile(tmp, 'did_schema_meta.json'));
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.TestData.flat = did2.schema.cache.shared();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the switch ===========================================

function testTheKeySaysFlatAndTodaysSchemaSaysNested(testCase)
assumeLoadedSchemaIsNested(testCase);
verifyFalse(testCase, testCase.TestData.nestedIsFlat, ...
    'the loaded schema (did-schema main) has no "layout" key: nested');
verifyTrue(testCase, testCase.TestData.flat.isFlat());
end

function testLayoutKeyValues(testCase)
verifyEqual(testCase, did2.schema.cache.layoutIn(struct('title', 'x'), 'f'), 'nested');
verifyEqual(testCase, did2.schema.cache.layoutIn(struct('layout', 'flat'), 'f'), 'flat');
% [layout key is flat or absent] (Jess Haley, 2026-12-02): "nested" is refused
verifyError(testCase, @() did2.schema.cache.layoutIn(struct('layout', 'nested'), 'f'), ...
    'did2:schema:unknownLayout');
verifyError(testCase, @() did2.schema.cache.layoutIn(struct('layout', 'Flat'), 'f'), ...
    'did2:schema:unknownLayout');
verifyError(testCase, @() did2.schema.cache.layoutIn(struct('layout', 'sideways'), 'f'), ...
    'did2:schema:unknownLayout');
verifyError(testCase, @() did2.schema.cache.layoutIn(struct('layout', true), 'f'), ...
    'did2:schema:unknownLayout');
end

function testEveryDocumentChainIsOneNamespace(testCase)
% the copy's classes are flat: no document's chain (a class, with its value
% kind when it takes one) declares one field name twice, so merging the
% blocks loses nothing. Denominator first.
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

function testAFlattenedDocumentValidates(testCase)
docs = testCase.TestData.docs;
for k = 1:numel(docs)
    f = flatten(docs(k).nested);
    verifyTrue(testCase, isfield(f, 'id') && ~isfield(f, 'base'), docs(k).name);
    testCase.TestData.flat.validateDocument(f);   % no error
    testCase.TestData.nested.validateDocument(docs(k).nested);   % and today's, unchanged
end
end

function testANestedDocumentIsRefusedOnAFlatSchema(testCase)
assumeLoadedSchemaIsNested(testCase);
% [no nested v2; layout switch is temporary]: no nested-v2 reader
for k = 1:numel(testCase.TestData.docs)
    verifyError(testCase, @() testCase.TestData.flat.validateDocument( ...
        testCase.TestData.docs(k).nested), 'did2:validation:undeclaredField');
end
end

function testAFlatDocumentIsRefusedOnTodaysSchema(testCase)
assumeLoadedSchemaIsNested(testCase);
f = flatten(testCase.TestData.docs(1).nested);
verifyError(testCase, @() testCase.TestData.nested.validateDocument(f), ...
    'did2:validation:missingClassBlock');
end

function testFlatFieldChecksNameTheTopLevelPath(testCase)
f = flatten(testCase.TestData.docs(1).nested);   % the entity
g = rmfield(f, 'type');
try
    testCase.TestData.flat.validateDocument(g);
    verifyFail(testCase, 'a flat entity with no type validated');
catch err
    verifyEqual(testCase, err.identifier, 'did2:validation:missingField');
    verifySubstring(testCase, err.message, 'Required field "type"');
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

function testRehydrateGivesTheFlattenedNestedResult(testCase)
docs = testCase.TestData.docs;
for k = 1:numel(docs)
    n = docs(k).nested;
    variants = {n};
    if isfield(n, 'statement') && isfield(n.statement, 'conditions')
        % an array of structures jsondecode reads as 0x0 double
        e = n;
        e.statement.conditions = [];
        variants{end+1} = e; %#ok<AGROW>
    end
    for v = 1:numel(variants)
        rn = testCase.TestData.nested.rehydrate(jsondecode(jsonencode(variants{v})));
        rf = testCase.TestData.flat.rehydrate(jsondecode(jsonencode(flatten(variants{v}))));
        verifyEqual(testCase, orderfields(rf), orderfields(flatten(rn)), docs(k).name);
    end
end
e = flatten(docs(2).nested);
e.conditions = [];
r = testCase.TestData.flat.rehydrate(jsondecode(jsonencode(e)));
verifyTrue(testCase, isstruct(r.conditions) && isempty(r.conditions), ...
    'a flat structure array is restored at the top level');
end

function testMatrixPathsDropTheBlock(testCase)
assumeLoadedSchemaIsNested(testCase);
items = [{testCase.TestData.docs.nested}, testCase.TestData.blanks];
found = 0;
for k = 1:numel(items)
    pn = testCase.TestData.nested.matrixFieldPaths(items{k});
    pf = testCase.TestData.flat.matrixFieldPaths(items{k});
    expect = row(unique(cellfun(@(p) strjoin(p(2:end), '.'), pn, 'UniformOutput', false)));
    got = row(unique(cellfun(@(p) strjoin(p, '.'), pf, 'UniformOutput', false)));
    verifyEqual(testCase, got, expect, items{k}.document_class.class_name);
    found = found + numel(pf);
end
verifyGreaterThan(testCase, found, 0, 'no matrix field in any document: nothing was measured');
end

function testQueryablePathsDropTheBlock(testCase)
assumeLoadedSchemaIsNested(testCase);
pn = testCase.TestData.nestedPaths;
c = testCase.TestData.flat;
c.loadAllSchemas();
pf = c.queryablePaths();
[expectScalar, mixedScalar] = stripped(pn.scalar);
[expectArray, mixedArray] = stripped(pn.array);
fprintf('testQueryablePathsDropTheBlock: %d nested scalar path(s) -> %d flat (%d left out, two affinities); %d nested array path(s) -> %d flat (%d left out)\n', ...
    numel(pn.scalar), numel(pf.scalar), numel(mixedScalar), ...
    numel(pn.array), numel(pf.array), numel(mixedArray));
verifyNotEmpty(testCase, pf.scalar);
verifyEqual(testCase, sort(row({pf.scalar.path})), sort(row(expectScalar)));
verifyEqual(testCase, sort(row({pf.array.path})), sort(row(expectArray)));
verifyTrue(testCase, any(strcmp({pf.scalar.path}, 'id')));
verifyFalse(testCase, any(strcmp({pf.scalar.path}, 'base.id')));
end

% ===================== the id, in either shape ================================

function testIdOfReadsEitherShape(testCase)
assumeLoadedSchemaIsNested(testCase);
n = testCase.TestData.docs(1).nested;
f = flatten(n);
verifyEqual(testCase, did2.document.idOf(n), n.base.id);
verifyEqual(testCase, did2.document.idOf(f), n.base.id);
df = did2.document(f);
dn = did2.document(n);
verifyEqual(testCase, did2.document.idOf(df), n.base.id);
verifyEqual(testCase, did2.document.idOf(struct('x', 1)), '');
verifyEqual(testCase, df.get('base.id'), n.base.id);
verifyEqual(testCase, dn.get('base.id'), n.base.id);
end

function testQueryReadsBaseIdOfAFlatDocument(testCase)
assumeLoadedSchemaIsNested(testCase);
n = testCase.TestData.docs(1).nested;
f = flatten(n);
q = did2.query('base.id', 'exact_string', n.base.id);
verifyTrue(testCase, q.matches(did2.document(n)));
verifyTrue(testCase, q.matches(did2.document(f)));
verifyFalse(testCase, did2.query('base.id', 'exact_string', 'other').matches(did2.document(f)));
verifyTrue(testCase, did2.query('base.id', 'hasfield').matches(did2.document(f)));
verifyTrue(testCase, did2.query('id', 'exact_string', n.base.id).matches(did2.document(f)));
% a field named like a block is a top-level field on a flat document
verifyTrue(testCase, did2.query('local_identifier', 'exact_string', 'mouse 7').matches(did2.document(f)));
% and the block path reads it too through the switch window ([class-prefixed
% reads through the switch window], Jess Haley, 2026-12-03; removed in step
% 10): `entity` is in the flat document's chain (testClassPrefixedFlatReads)
verifyTrue(testCase, did2.query('entity.local_identifier', 'exact_string', 'mouse 7').matches(did2.document(f)));
end

function testCompileQueryAnswersBaseIdFromTheColumnOnlyWhenFlat(testCase)
q = did2.query('base.id', 'exact_string', 'abc');
[sqlNested, ~, exactNested] = did2.database.compileQuery(q);
[sqlFlat, pFlat, exactFlat] = did2.database.compileQuery(q, 'Flat', true);
verifySubstring(testCase, sqlNested, '$.base.id');
verifyFalse(testCase, contains(sqlNested, 'documents.id ='));
verifyFalse(testCase, exactNested, 'unchanged: a json_extract text match on base, a stored chain block');
verifySubstring(testCase, sqlFlat, 'documents.id');
verifyFalse(testCase, contains(sqlFlat, '$.base.id'));
verifyEqual(testCase, pFlat, {'abc'});
verifyTrue(testCase, exactFlat);
[sqlHas, ~, exactHas] = did2.database.compileQuery(did2.query('base.id', 'hasfield'), 'Flat', true);
verifySubstring(testCase, sqlHas, '$.id');
verifyFalse(testCase, exactHas);
% a path read with json_extract is never counted exact on a flat database
[~, ~, exactName] = did2.database.compileQuery(did2.query('name', 'exact_string', 'x'), ...
    'Flat', true, 'PresentClasses', containers.Map('KeyType', 'char', 'ValueType', 'logical'));
verifyFalse(testCase, exactName);
end

% ===================== helpers ===============================================

function c = row(c)
c = reshape(c, 1, []);
end

function f = flatten(s)
% a nested v2 document as the flat layout holds it: the envelope kept, every
% block's fields merged into the top level. A name two blocks hold is an
% error (the test's premise, testEveryDocumentChainIsOneNamespace).
envelope = {'document_class', 'depends_on', 'file', 'files'};
if ~isfield(s, 'base') && isfield(s, 'id')
    f = s;   % already flat: built on a schema that says flat (did-schema #469)
    return;
end
f = struct();
names = fieldnames(s);
for k = 1:numel(names)
    if any(strcmp(names{k}, envelope))
        f.(names{k}) = s.(names{k});
    end
end
for k = 1:numel(names)
    b = names{k};
    if any(strcmp(b, envelope))
        continue;
    end
    blk = s.(b);
    fns = fieldnames(blk);
    for j = 1:numel(fns)
        if isfield(f, fns{j})
            error('testBuildFlatLayoutReadBoth:collision', ...
                '"%s" is held by two blocks (the second is %s).', fns{j}, b);
        end
        f.(fns{j}) = blk.(fns{j});
    end
end
end

function [paths, mixed] = stripped(entries)
% the flat paths the nested ENTRIES stand for (first segment dropped), and
% the ones two declarations give different affinities (left out)
paths = {};
mixed = {};
aff = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:numel(entries)
    p = entries(k).path;
    dot = find(p == '.', 1);
    p = p(dot+1:end);
    if isKey(aff, p)
        if ~strcmp(aff(p), entries(k).affinity) && ~any(strcmp(mixed, p))
            mixed{end+1} = p; %#ok<AGROW>
        end
        continue;
    end
    aff(p) = entries(k).affinity;
    paths{end+1} = p; %#ok<AGROW>
end
paths = setdiff(paths, mixed);
paths = reshape(paths, 1, []);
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

function setFlat(file)
% add "layout": "flat" as the first key of did_schema_meta.json (a text
% insertion: a jsondecode/jsonencode round trip would rewrite the file)
if ~isfile(file)
    error('testBuildFlatLayoutReadBoth:anchor', ...
        'the copied schema set has no did_schema_meta.json (%s)', file);
end
txt = fileread(file);
if contains(txt, '"layout"')
    % a schema set that already says flat (did-schema #469, the switch) is
    % the flat copy as it is; any other "layout" value is not one to add to
    if ~isempty(regexp(txt, '"layout"\s*:\s*"flat"', 'once'))
        return;
    end
    error('testBuildFlatLayoutReadBoth:anchor', '%s already has a "layout" key that is not "flat"', file);
end
[s, e] = regexp(txt, '^\s*\{', 'once');
if isempty(s)
    error('testBuildFlatLayoutReadBoth:anchor', '%s does not start with {', file);
end
txt = [txt(1:e) newline '    "layout": "flat",' txt(e+1:end)];
fid = fopen(file, 'w');
if fid < 0
    error('testBuildFlatLayoutReadBoth:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end

function assumeLoadedSchemaIsNested(testCase)
%ASSUMELOADEDSCHEMAISNESTED Skip a test whose premise is a nested loaded schema.
%   On a schema that already says flat (did-schema #469) the "nested" side of
%   this file is flat too, so the test has nothing to compare; it is
%   filtered (assumeFalse) with the reason, never passed or deleted.
assumeFalse(testCase, testCase.TestData.nestedIsFlat, ...
    ['the loaded schema already says "layout": "flat" (did-schema #469, the ' ...
     'switch): this test measures the nested layout beside the flat one, and ' ...
     'there is no nested v2 layout to measure ([no nested v2; layout switch ' ...
     'is temporary])']);
end

function t = reg(name)
% a registered term ({node, name}, did2.unittest.helpers.registeredTerm): a
% bound variable or a dimension's term is one, so these documents build with
% BindingConformance armed ([nested check lands before arming], did-schema
% did_v2_go_forward_class_audit.md)
t = did2.unittest.helpers.registeredTerm(name);
end
