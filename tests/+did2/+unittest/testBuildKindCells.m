function tests = testBuildKindCells
%TESTBUILDKINDCELLS did2.build writes, and DID-matlab reads, a statement's
%   value cell under the name the schema gives it: today's role field `value`
%   with a `data_body` flag on did-schema `main`, and a field named for the
%   value kind with the flag `external` beside it where the schema says so
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-02 [a quantity cell is named for its kind], [a kind's slot
%   is named for its unit or its quantity]; 2026-12-01 [data_body flag is
%   external]; 2026-12-03 [external is declared on value, not in the kind
%   cell]; did-schema #414).
%
%   did-schema does not declare kind cells yet. setupOnce builds each writer's
%   document on the loaded (nested) schema, then on a FLAT copy whose value
%   kinds name their cell for the kind and whose `value` declares `external`
%   (did2.unittest.helpers.flatLayoutSchema, 'KindCells', true), with the same
%   inputs, ids and timestamps. Callers are unchanged: they pass `value` and
%   'DataBody' as today. The tests check that
%     - on the kind-cell schema the cell is named for the kind, there is no
%       `value` and no `data_body`, and `external` is top-level, never in
%       the cell;
%     - the cell holds what the nested `value` holds, and `external` what
%       `data_body` says;
%     - did2.schema.cache/valueCellIn reads cell and flag in both;
%     - did2.read.canonical reads the same numbers from both;
%     - the value rule (value_inline_or_body) holds on both, in the builder
%       and the validator;
%     - each document validates on its schema and round trips through JSON.
%   The denominator (writers built, kinds renamed) is printed first.
%
%   Run with:  results = runtests('did2.unittest.testBuildKindCells');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 kind-cell tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
% the nested set this file compares with its flat copy, on either loaded schema
nested = did2.unittest.helpers.useNestedSchema(testCase);
testCase.TestData.nestedIsFlat = nested.isFlat();
ids = struct();
for n = {'sid', 'subject', 'timeref', 'voltage', 'external', 'term', 'logical', ...
        'chemical', 'alignment', 'a', 'b', 'config', 'policy'}
    ids.(n{1}) = did.ido.unique_id();
end
testCase.TestData.ids = ids;
w = writerList();
testCase.TestData.writers = w;
testCase.TestData.nested = nested;
testCase.TestData.nestedDocs = buildAll(w, ids, nested);
[~, flat, kinds] = did2.unittest.helpers.flatLayoutSchema(testCase, 'KindCells', true);
testCase.TestData.flat = flat;
testCase.TestData.kinds = kinds;
testCase.TestData.flatDocs = buildAll(w, ids, flat);
fprintf('testBuildKindCells: %d value kind(s) named for their kind in the copy; %d writer(s): %s\n', ...
    numel(kinds), numel(w), strjoin({w.name}, ', '));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the schema ============================================

function testTheCopyNamesEachCellForItsKind(testCase)
assumeLoadedSchemaIsNested(testCase);
c = testCase.TestData.flat;
kinds = testCase.TestData.kinds;
verifyNotEmpty(testCase, kinds, 'no value kind renamed: nothing was measured');
verifyTrue(testCase, any(strcmp(kinds, 'mass')) && any(strcmp(kinds, 'voltage')));
for k = 1:numel(kinds)
    [name, def, owner] = c.valueCellField(kinds{k});
    verifyEqual(testCase, name, kinds{k});
    verifyEqual(testCase, owner, kinds{k});
    subs = cellfun(@(d) char(d.name), defsOf(def.fields), ...
        'UniformOutput', false);
    verifyFalse(testCase, any(strcmp(subs, 'external')), [kinds{k} ': the cell carries no flag']);
    [nName, ~, nOwner] = testCase.TestData.nested.valueCellField(kinds{k});
    verifyEqual(testCase, nName, 'value', [kinds{k} ': today''s schema names it value']);
    verifyEqual(testCase, nOwner, kinds{k});
end
% a direction takes its kind's cell; a class with two parents its own kind's
verifyEqual(testCase, c.valueCellField('observation', 'temperature'), 'temperature');
verifyEqual(testCase, c.valueCellField('clock_alignment'), 'polynomial');
verifyEqual(testCase, testCase.TestData.nested.valueCellField('clock_alignment'), 'value');
verifyEqual(testCase, c.valueCellField('entity'), '', 'an entity holds no value cell');
own = cellfun(@(d) char(d.name), c.ownFields('value'), 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(own, 'external')) && ~any(strcmp(own, 'data_body')), ...
    '`value` declares `external`');
end

function testAnEmbeddedCellHasTheKindsShape(testCase)
% a dose's `mass` is a mass cell: the same fields as a statement's `mass`
% ([external is declared on value, not in the kind cell]: one shape)
c = testCase.TestData.flat;
d = c.getClass('dose');
f = defsOf(d.fields);
cellDef = f{cellfun(@(x) strcmp(char(x.name), 'dose'), f)};
subs = defsOf(cellDef.fields);
massDef = subs{cellfun(@(x) strcmp(char(x.name), 'mass'), subs)};
inner = cellfun(@(x) char(x.name), defsOf(massDef.fields), ...
    'UniformOutput', false);
verifyTrue(testCase, any(strcmp(inner, 'grams')), 'the embedded mass cell is expanded');
[~, own] = c.valueCellField('mass');
mine = cellfun(@(x) char(x.name), defsOf(own.fields), 'UniformOutput', false);
verifyEqual(testCase, inner, mine, 'the embedded cell has the kind cell''s fields');
end

function testOnlyTheStatementsCellIsASeries(testCase)
% the value kind's own cell holds a series (`grams` an array); a copy
% embedded in a dose holds one reading
c = testCase.TestData.flat;
[~, own] = c.valueCellField('mass');
[defs, kind] = did2.schema.numericShapeFields(own.fields, 'mass', ...
    did2.schema.classCanonical('mass', c));
verifyEqual(testCase, kind, 'cell');
g = defs{cellfun(@(x) strcmp(char(x.name), 'grams'), defs)};
verifyTrue(testCase, isfield(g, 'series') && g.series, 'the statement''s cell: a series');
d = c.getClass('dose');
f = defsOf(d.fields);
cellDef = f{cellfun(@(x) strcmp(char(x.name), 'dose'), f)};
subs = defsOf(cellDef.fields);
massDef = subs{cellfun(@(x) strcmp(char(x.name), 'mass'), subs)};
[defs, kind] = did2.schema.numericShapeFields(massDef.fields, 'mass', ...
    did2.schema.classCanonical('mass', c));
verifyEqual(testCase, kind, 'cell');
g = defs{cellfun(@(x) strcmp(char(x.name), 'grams'), defs)};
verifyFalse(testCase, isfield(g, 'series') && g.series, 'the embedded cell: one reading');
end

% ===================== the writers ===========================================

function testEveryWriterBuildsOnBothSchemas(testCase)
w = testCase.TestData.writers;
for k = 1:numel(w)
    n = testCase.TestData.nestedDocs{k};
    f = testCase.TestData.flatDocs{k};
    verifyFalse(testCase, isa(n, 'MException'), sprintf('%s, nested: %s', w(k).name, messageOf(n)));
    verifyFalse(testCase, isa(f, 'MException'), sprintf('%s, kind cells: %s', w(k).name, messageOf(f)));
end
end

function testTheCellIsNamedForItsKind(testCase)
assumeLoadedSchemaIsNested(testCase);
[w, nd, fd] = built(testCase);
for k = 1:numel(w)
    f = fd{k};
    n = nd{k};
    what = w(k).name;
    verifyFalse(testCase, isfield(f, 'value'), [what ': no `value`']);
    verifyFalse(testCase, isfield(f, 'data_body'), [what ': no `data_body`']);
    if w(k).external
        verifyEqual(testCase, f.external, true, [what ': `external` at the top level']);
        verifyFalse(testCase, isfield(f, w(k).cell), [what ': no inline cell']);
        verifyTrue(testCase, n.value.data_body, [what ': nested, `data_body` on the value block']);
        verifyFalse(testCase, isfield(n.(w(k).owner), 'value'), what);
        continue;
    end
    verifyTrue(testCase, isfield(f, w(k).cell), [what ': the cell is named for its kind']);
    fv = f.(w(k).cell);
    verifyFalse(testCase, isstruct(fv) && isfield(fv, 'external'), [what ': no flag in the cell']);
    nv = n.(w(k).owner).value;
    verifyEqual(testCase, fv, nv, [what ': the cell holds what `value` holds']);
end
end

function testValueCellInReadsBothSchemas(testCase)
assumeLoadedSchemaIsNested(testCase);
[w, nd, fd] = built(testCase);
for k = 1:numel(w)
    [nv, nx, nn] = testCase.TestData.nested.valueCellIn(nd{k});
    [fv, fx, fn] = testCase.TestData.flat.valueCellIn(fd{k});
    verifyEqual(testCase, nn, 'value', w(k).name);
    verifyEqual(testCase, fn, w(k).cell, w(k).name);
    verifyEqual(testCase, fx, nx, [w(k).name ': the same data-body flag']);
    verifyEqual(testCase, fx, w(k).external, w(k).name);
    if ~w(k).external
        verifyEqual(testCase, fv, nv, w(k).name);
    end
end
end

function testCanonicalReadsTheSameNumbers(testCase)
[w, nd, fd] = built(testCase);
measured = 0;
for k = find(strcmp({w.name}, 'voltage observation') | strcmp({w.name}, 'logical assertion'))
    did2.schema.cache.setSchemaPath(testCase.TestData.nested.schemaPath);
    rn = did2.read.canonical(nd{k});
    did2.schema.cache.setSchemaPath(testCase.TestData.flat.schemaPath);
    rf = did2.read.canonical(fd{k});
    verifyEqual(testCase, rf.numbers, rn.numbers, w(k).name);
    verifyEqual(testCase, rf.field, rn.field, w(k).name);
    verifyNotEmpty(testCase, rf.numbers, w(k).name);
    measured = measured + 1;
end
verifyEqual(testCase, measured, 2, 'the two numeric writers were read');
end

function testEachValidatesAndRoundTrips(testCase)
[w, nd, fd] = built(testCase);
caches = {testCase.TestData.nested, testCase.TestData.flat};
for k = 1:numel(w)
    docs = {nd{k}, fd{k}};
    for L = 1:2
        c = caches{L};
        c.validateDocument(docs{L});   % no error
        txt = did2.document(docs{L}).toJSON('SchemaCache', c);
        back = c.rehydrate(jsondecode(txt));
        verifyEqual(testCase, did2.document(back).toJSON('SchemaCache', c), txt, ...
            sprintf('%s (%d): JSON text after a round trip', w(k).name, L));
        c.validateDocument(back);   % no error
    end
end
end

% ===================== the value rule ========================================

function testAValueNeitherInlineNorInBodiesIsRefused(testCase)
ids = testCase.TestData.ids;
c = testCase.TestData.flat;
verifyError(testCase, @() did2.build.statement('observation', ids.subject, reg('voltage'), [], ...
    'TimeReferenceIds', {ids.timeref}, 'SessionId', ids.sid, 'ValueKind', 'voltage', ...
    'SchemaCache', c), 'did2:build:ruleViolated');
% the validator, on a document whose cell is removed
f = testCase.TestData.flatDocs{strcmp({testCase.TestData.writers.name}, 'voltage observation')};
verifyError(testCase, @() c.validateDocument(rmfield(f, 'voltage')), ...
    'did2:validation:valueNowhere');
% `external` false is not a value
g = rmfield(f, 'voltage');
g.external = false;
verifyError(testCase, @() c.validateDocument(g), 'did2:validation:valueNowhere');
% `external` true is
g.external = true;
c.validateDocument(g);   % no error
end

function testACallerMayNameTheCellItself(testCase)
ids = testCase.TestData.ids;
c = testCase.TestData.flat;
v = did2.build.valueCell('voltage', [0.01 0.02 0.03], 'SchemaCache', c);
d = did2.build.document('observation', struct('variable', reg('voltage'), ...
    'voltage', v), 'SessionId', ids.sid, 'ValueKind', 'voltage', ...
    'Edges', struct('entity_id', ids.subject, 'time_reference_id', ids.timeref), 'SchemaCache', c);
verifyEqual(testCase, d.voltage, v);
verifyError(testCase, @() did2.build.document('observation', struct( ...
    'variable', reg('voltage'), 'voltage', v, 'value', v), ...
    'SessionId', ids.sid, 'ValueKind', 'voltage', ...
    'Edges', struct('entity_id', ids.subject, 'time_reference_id', ids.timeref), ...
    'SchemaCache', c), 'did2:build:ambiguousField');
end

% ===================== writers ===============================================

function w = writerList()
% name, the kind cell's name on the kind-cell schema, the class that
% declares it (its block on the nested schema), and whether the value is in
% data bodies
w = struct('name', {}, 'cell', {}, 'owner', {}, 'external', {});
w(end+1) = struct('name', 'voltage observation', 'cell', 'voltage', 'owner', 'voltage', 'external', false);
w(end+1) = struct('name', 'intensity observation in bodies', 'cell', 'intensity', 'owner', 'intensity', 'external', true);
w(end+1) = struct('name', 'term assertion', 'cell', 'term', 'owner', 'term', 'external', false);
w(end+1) = struct('name', 'logical assertion', 'cell', 'logical', 'owner', 'logical', 'external', false);
w(end+1) = struct('name', 'chemical document', 'cell', 'chemical', 'owner', 'chemical', 'external', false);
w(end+1) = struct('name', 'clock_alignment', 'cell', 'polynomial', 'owner', 'polynomial', 'external', false);
end

function doc = makeDoc(name, ids, c)
common = {'SessionId', ids.sid, 'CreationTimestamp', '2026-12-03T12:00:00.000Z', 'SchemaCache', c};
switch name
    case 'voltage observation'
        doc = did2.build.statement('observation', ids.subject, reg('voltage'), ...
            did2.build.valueCell('voltage', [0.01 0.02 0.03], 'SchemaCache', c), ...
            'Dimensions', did2.build.dimension(reg('time'), 3), ...
            'TimeReferenceIds', {ids.timeref}, 'ValueKind', 'voltage', 'Id', ids.voltage, common{:});
    case 'intensity observation in bodies'
        doc = did2.build.statement('observation', ids.subject, reg('Fluorescence Intensity'), [], ...
            'DataBody', true, 'TimeReferenceIds', {ids.timeref}, 'ValueKind', 'intensity', ...
            'Id', ids.external, common{:});
    case 'term assertion'
        doc = did2.build.statement('assertion', ids.subject, did2.build.term('NCIT:C45293', 'Species'), ...
            did2.build.term('NCBITaxon:10090', 'Mus musculus'), 'ValueKind', 'term', ...
            'Id', ids.term, common{:});
    case 'logical assertion'
        doc = did2.build.statement('assertion', ids.subject, reg('control condition'), ...
            did2.build.valueCell('logical', [true false true], 'Shape', 'new', 'SchemaCache', c), ...
            'ValueKind', 'logical', 'Id', ids.logical, common{:});
    case 'chemical document'
        doc = did2.build.document('chemical', struct('value', struct('substance', ...
            did2.build.term('CHEBI:7035', 'muscimol'))), 'Id', ids.chemical, common{:});
    case 'clock_alignment'
        doc = did2.build.document('clock_alignment', struct( ...
            'value', struct('coefficients', [0.5 1.0001], 'degree', 1), ...
            'relation', did2.build.term('EMPTY:0000440', 'temporally aligned with'), ...
            'cost', 0), 'Edges', struct('input_id', ids.a, 'output_id', ids.b, ...
            'clock_alignment_configuration_id', ids.config, ...
            'clock_alignment_policy_id', ids.policy), 'Id', ids.alignment, common{:});
    otherwise
        error('testBuildKindCells:writer', 'no writer "%s"', name);
end
end

function docs = buildAll(w, ids, c)
docs = cell(1, numel(w));
for k = 1:numel(w)
    try
        docs{k} = makeDoc(w(k).name, ids, c);
    catch err
        docs{k} = err;
    end
end
end

function [w, nd, fd] = built(testCase)
w = testCase.TestData.writers;
nd = testCase.TestData.nestedDocs;
fd = testCase.TestData.flatDocs;
ok = ~cellfun(@(d) isa(d, 'MException'), nd) & ~cellfun(@(d) isa(d, 'MException'), fd);
w = w(ok);
nd = nd(ok);
fd = fd(ok);
assertNotEmpty(testCase, w, 'no writer built on both schemas: nothing to measure');
end

function c = defsOf(raw)
% a schema `fields` list as a cell of definitions ({} when it declares none)
if isempty(raw)
    c = {};
elseif isstruct(raw)
    c = num2cell(reshape(raw, 1, []));
else
    c = reshape(raw, 1, []);
end
end

function m = messageOf(x)
m = '';
if isa(x, 'MException')
    m = sprintf('%s: %s', x.identifier, x.message);
end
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
