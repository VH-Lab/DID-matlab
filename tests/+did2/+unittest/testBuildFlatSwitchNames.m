function tests = testBuildFlatSwitchNames
%TESTBUILDFLATSWITCHNAMES did2 writes and reads the names the flat-layout
%   switch gives (Waltham-Data-Science/did-schema#414; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley):
%     - 2026-12-01 [timestamps, entity_type and text_kind]: entity.type ->
%       `entity_type` ("NDI and DID code first");
%     - 2026-12-01 [data_body flag is external] and 2026-12-03 [external is
%       declared on value, not in the kind cell]: the value's `data_body`
%       flag is `external`, at a flat document's top level;
%     - 2026-11-30 [flat document layout is the target] and 2026-12-01
%       [document_creation_timestamp]: the root class is `document`, with
%       top-level `id` and `document_creation_timestamp`.
%
%   did-schema `main` holds none of these names yet, so setupOnce makes a
%   flat copy of the nested schema set with all of them
%   (did2.unittest.helpers.flatLayoutSchema with 'KindCells', 'EntityType'
%   and 'DocumentRoot'), and builds the same documents on the nested set and
%   on the copy. The nested documents keep today's names (the schema's
%   layout key decides; key absent: old names, exactly as today). The
%   denominator (documents built on each schema) is printed first.
%
%   Run with:  results = runtests('did2.unittest.testBuildFlatSwitchNames');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 flat-switch name tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nested = did2.unittest.helpers.useNestedSchema(testCase);
testCase.TestData.nested = nested;
ids = struct();
for n = {'sid', 'epoch', 'group', 'subject', 'timeref', 'external'}
    ids.(n{1}) = did.ido.unique_id();
end
testCase.TestData.ids = ids;
testCase.TestData.nestedDocs = buildAll(ids, nested);
[~, flat] = did2.unittest.helpers.flatLayoutSchema(testCase, ...
    'KindCells', true, 'EntityType', true, 'DocumentRoot', true);
testCase.TestData.flat = flat;
testCase.TestData.flatDocs = buildAll(ids, flat);
fprintf(['testBuildFlatSwitchNames: %d document(s) built on the nested schema, ' ...
    '%d on the flat copy with the switch names\n'], ...
    numel(fieldnames(testCase.TestData.nestedDocs)), numel(fieldnames(testCase.TestData.flatDocs)));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the schemas ==========================================

function testTheRootClassIsAskedOfTheSchema(testCase)
verifyEqual(testCase, testCase.TestData.nested.rootClassName(), 'base', ...
    'the nested schema (did-schema main) names its root `base`');
verifyEqual(testCase, testCase.TestData.flat.rootClassName(), 'document', ...
    'the switched copy names its root `document`');
verifyTrue(testCase, testCase.TestData.flat.sessionIdIsEdge(), ...
    'the session edge is read from the root, whatever its name');
end

% ===================== entity_type ============================================

function testAnEntityIsWrittenWithItsTypeUnderTheSchemasName(testCase)
n = testCase.TestData.nestedDocs;
f = testCase.TestData.flatDocs;
verifyNotEmpty(testCase, fieldnames(f), 'no document was built: nothing was measured');
for k = {'epoch', 'group'}
    verifyTrue(testCase, isfield(n.(k{1}), 'entity') && isfield(n.(k{1}).entity, 'type'), ...
        [k{1} ': nested, `type` in the entity block (did-schema main, unchanged)']);
    verifyFalse(testCase, isfield(n.(k{1}).entity, 'entity_type'), k{1});
    verifyTrue(testCase, isfield(f.(k{1}), 'entity_type'), ...
        [k{1} ': flat, `entity_type` at the top level']);
    verifyFalse(testCase, isfield(f.(k{1}), 'type'), [k{1} ': flat, no `type`']);
    verifyFalse(testCase, isfield(f.(k{1}), 'entity'), [k{1} ': flat, no entity block']);
    verifyEqual(testCase, f.(k{1}).entity_type, n.(k{1}).entity.type, ...
        [k{1} ': the same term under either name']);
    testCase.TestData.flat.validateDocument(f.(k{1}));   % no error
end
end

function testEntityTypeOfReadsEitherLayoutAndName(testCase)
n = testCase.TestData.nestedDocs;
f = testCase.TestData.flatDocs;
verifyTrue(testCase, did2.build.isVocabulary(did2.document.entityTypeOf(n.epoch), ...
    'entity_type', 'epoch'), 'nested: entity.type');
verifyTrue(testCase, did2.build.isVocabulary(did2.document.entityTypeOf(f.epoch), ...
    'entity_type', 'epoch'), 'flat: entity_type');
verifyTrue(testCase, did2.build.isVocabulary(did2.document.entityTypeOf(did2.document(f.epoch)), ...
    'entity_type', 'epoch'), 'a did2.document');
% a flat entity written before the rename keeps `type` at the top level
old = f.epoch;
old.type = old.entity_type;
old = rmfield(old, 'entity_type');
verifyTrue(testCase, did2.build.isVocabulary(did2.document.entityTypeOf(old), ...
    'entity_type', 'epoch'), 'flat, before the rename: type');
verifyEmpty(testCase, did2.document.entityTypeOf(f.external), 'not an entity');
verifyEmpty(testCase, did2.document.entityTypeOf(struct('a', 1)), 'not a document');
end

function testBothNamesForTheTypeAreRefused(testCase)
t = did2.build.term(did2.build.vocabulary('entity_type', 'epoch'), 'epoch');
verifyError(testCase, @() did2.build.document('entity', ...
    struct('type', t, 'entity_type', t, 'local_identifier', 't9'), ...
    'SessionId', testCase.TestData.ids.sid, 'SchemaCache', testCase.TestData.flat), ...
    'did2:build:ambiguousField');
% the schema's own name, given directly, is written as given: the field is
% `entity_type` and its term is the one given, by node. The stored label is
% the term registry's for that node (did-schema did_v2_term_registry.json:
% EMPTY:0000383 is "recording epoch"), not the handle the caller spelled it
% with; terms compare by node ([vocabulary nodes] L2)
d = did2.build.document('entity', struct('entity_type', t, 'local_identifier', 't9'), ...
    'SessionId', testCase.TestData.ids.sid, 'SchemaCache', testCase.TestData.flat);
verifyTrue(testCase, isfield(d, 'entity_type') && ~isfield(d, 'type'), ...
    'the type is written under the schema''s name, entity_type');
verifyEqual(testCase, d.entity_type.node, t.node);
verifyTrue(testCase, did2.build.isVocabulary(d.entity_type, 'entity_type', 'epoch'));
verifyTrue(testCase, any(strcmp(char(d.entity_type.name), {'epoch', 'recording epoch'})), ...
    sprintf('the label is the handle or the registry''s label for %s, not "%s"', ...
    t.node, char(d.entity_type.name)));
end

function testTheCheckersReadAFlatEntityType(testCase)
% checkTimeOrigins reads the epoch's type: a relative reading counted from an
% epoch names whose clock counted it, so one without a clock owner is refused
f = testCase.TestData.flatDocs;
t = struct('id', 'time_1', 'document_class', struct('class_name', 'time_reference'), ...
    'depends_on', struct('name', 'origin_id', 'document_id', did2.document.idOf(f.epoch)), ...
    'value', struct('start', struct('seconds', 1.5)));
verifyError(testCase, @() did2.build.checkTimeOrigins(t, {f.epoch}), ...
    'did2:build:ruleViolated', 'the epoch is read as an epoch by its entity_type');
end

% ===================== external ==============================================

function testTheDataBodyFlagIsExternalAtTheTopLevel(testCase)
n = testCase.TestData.nestedDocs.external;
f = testCase.TestData.flatDocs.external;
verifyTrue(testCase, isfield(n, 'value') && isequal(n.value.data_body, true), ...
    'nested: `data_body` on the value block (did-schema main, unchanged)');
verifyTrue(testCase, isfield(f, 'external') && isequal(f.external, true), ...
    'flat: `external` at the top level');
verifyFalse(testCase, isfield(f, 'data_body'), 'flat: no `data_body`');
[~, ext] = testCase.TestData.flat.valueCellIn(f);
verifyTrue(testCase, ext, 'valueCellIn reads `external`');
end

% ===================== the root: document, id, document_creation_timestamp ====

function testTheRootFieldsAreTopLevelUnderTheSwitchNames(testCase)
f = testCase.TestData.flatDocs;
n = testCase.TestData.nestedDocs;
names = fieldnames(f);
for k = 1:numel(names)
    d = f.(names{k});
    w = names{k};
    verifyFalse(testCase, isfield(d, 'base') || isfield(d, 'document'), [w ': no root block']);
    verifyEqual(testCase, d.id, testCase.TestData.ids.(w), [w ': `id` at the top level']);
    verifyEqual(testCase, did2.document.idOf(d), testCase.TestData.ids.(w), w);
    verifyEqual(testCase, d.document_creation_timestamp, timestamp(), ...
        [w ': `document_creation_timestamp` at the top level']);
    verifyFalse(testCase, isfield(d, 'creation_timestamp'), [w ': no `creation_timestamp`']);
    sc = d.document_class.superclasses;
    if iscell(sc); sc = [sc{:}]; end
    verifyTrue(testCase, any(strcmp({sc.class_name}, 'document')) ...
        && ~any(strcmp({sc.class_name}, 'base')), [w ': the chain names `document`']);
    % a reader that takes the root block reads the top level
    verifyEqual(testCase, did2.document.blockOf(d, 'base'), d, [w ': blockOf base']);
    verifyEqual(testCase, did2.document.blockOf(d, 'document'), d, [w ': blockOf document']);
    % nested, unchanged
    verifyEqual(testCase, n.(w).base.creation_timestamp, timestamp(), [w ': nested']);
    verifyFalse(testCase, isfield(n.(w).base, 'document_creation_timestamp'), [w ': nested']);
end
end

function testQueryAllAndTheDatabaseReadTheDocumentRoot(testCase)
f = testCase.TestData.flatDocs;
names = fieldnames(f);
for k = 1:numel(names)
    verifyTrue(testCase, did2.query.all().matches(did2.document(f.(names{k}))), names{k});
    verifyTrue(testCase, did2.query.all().matches(did2.document( ...
        testCase.TestData.nestedDocs.(names{k}))), [names{k} ': nested']);
end
tmpFile = [tempname '.sqlite'];
db = did2.database.sqlitedb(tmpFile);
testCase.addTeardown(@() deleteIfThere(tmpFile));
testCase.addTeardown(@() db.close());
docs = cellfun(@(x) did2.document(f.(x)), names, 'UniformOutput', false);
db.add(docs);
verifyEqual(testCase, sort(reshape(db.allIds(), 1, [])), ...
    sort(cellfun(@(x) testCase.TestData.ids.(x), reshape(names, 1, []), 'UniformOutput', false)));
verifyEqual(testCase, numel(db.search(did2.query.all())), numel(names), ...
    'did2.query.all finds every document whose root is `document`');
for k = 1:numel(names)
    got = db.get(testCase.TestData.ids.(names{k}));
    verifyEqual(testCase, got.toStruct().document_creation_timestamp, timestamp(), names{k});
end
end

% ===================== the documents ==========================================

function docs = buildAll(ids, c)
common = {'SessionId', ids.sid, 'CreationTimestamp', timestamp(), 'SchemaCache', c};
docs = struct();
docs.epoch = did2.build.document('entity', struct('type', did2.build.term( ...
    did2.build.vocabulary('entity_type', 'epoch'), 'epoch'), 'local_identifier', 't00001'), ...
    'Id', ids.epoch, common{:});
docs.group = did2.build.document('entity', struct('type', did2.build.term( ...
    did2.build.vocabulary('entity_type', 'Group'), 'Group'), 'local_identifier', 'a group'), ...
    'Id', ids.group, common{:});
docs.external = did2.build.statement('observation', ids.subject, ...
    did2.unittest.helpers.registeredTerm('Fluorescence Intensity'), [], ...
    'DataBody', true, 'TimeReferenceIds', {ids.timeref}, 'ValueKind', 'intensity', ...
    'Id', ids.external, common{:});
end

function t = timestamp()
t = '2026-12-10T12:00:00.000Z';
end

function deleteIfThere(f)
if isfile(f)
    delete(f);
end
end
