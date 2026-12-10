function tests = testConvertReadsBothLayouts
%TESTCONVERTREADSBOTHLAYOUTS The +convert readers give the same answer on a
%   document built nested (the loaded schema, no "layout" key) and on the same
%   document built flat (a copy of it with `"layout": "flat"` and kind cells,
%   did2.unittest.helpers.flatLayoutSchema).
%
%   Flat-layout step 1, siblings first (Waltham-Data-Science/did-schema#414;
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-11-30 [flat document layout is the target]; 2026-12-01 [no
%   nested v2; layout switch is temporary]; 2026-12-02 [a quantity cell is
%   named for its kind]; 2026-12-03 [no kind value alias]). The documents are
%   built by did2.build with the same inputs, ids and timestamps on each
%   schema. The tests check that
%     - each document validates on its own schema, and the nested one still
%       validates on the loaded schema (no "layout" key: nested is accepted);
%     - did2.document.blockOf and idOf read the same entity and statement
%       fields from both;
%     - did2.convert.isSortedUnitEntity and did2.convert.hasSpikeTimesVariable
%       answer the same for both;
%     - did2.convert.keepTimesOnce drops a second copy of one time in either
%       layout, and keeps a copy that states a different reading; on a flat
%       time it sets the creation time aside under either name
%       (creation_timestamp, document_creation_timestamp).
%   The denominator (documents built per layout) is printed first.
%
%   Run with:  results = runtests('did2.unittest.testConvertReadsBothLayouts');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 convert read-both tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
% the nested set this file compares with its flat copy, on either loaded schema
nested = did2.unittest.helpers.useNestedSchema(testCase);
testCase.TestData.nestedIsFlat = nested.isFlat();
ids = struct();
for n = {'sid', 'unit', 'organism', 'subject', 'spikes', 'timeref', 'frame', 'time'}
    ids.(n{1}) = did.ido.unique_id();
end
testCase.TestData.ids = ids;
names = docNames();
testCase.TestData.names = names;
testCase.TestData.nestedDocs = buildAll(names, ids, nested);
testCase.TestData.nested = nested;
[~, flat] = did2.unittest.helpers.flatLayoutSchema(testCase, 'KindCells', true);
testCase.TestData.flat = flat;
testCase.TestData.flatDocs = buildAll(names, ids, flat);
fprintf('testConvertReadsBothLayouts: %d document(s) built on each layout: %s\n', ...
    numel(names), strjoin(names, ', '));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the documents ==========================================

function testEveryDocumentBuildsAndValidatesOnItsOwnSchema(testCase)
assumeLoadedSchemaIsNested(testCase);
verifyFalse(testCase, testCase.TestData.nestedIsFlat, ...
    'the loaded schema has no "layout" key: nested');
verifyTrue(testCase, testCase.TestData.flat.isFlat());
names = testCase.TestData.names;
verifyNotEmpty(testCase, names, 'no document was built: nothing was measured');
for k = 1:numel(names)
    n = testCase.TestData.nestedDocs{k};
    f = testCase.TestData.flatDocs{k};
    assertFalse(testCase, isa(n, 'MException'), sprintf('%s nested: %s', names{k}, messageOf(n)));
    assertFalse(testCase, isa(f, 'MException'), sprintf('%s flat: %s', names{k}, messageOf(f)));
    % a nested v2 document is still accepted while the key is absent
    testCase.TestData.nested.validateDocument(n);   % no error
    testCase.TestData.flat.validateDocument(f);     % no error
    verifyTrue(testCase, isfield(n, 'base'), [names{k} ': nested keeps `base`']);
    verifyFalse(testCase, isfield(f, 'base'), [names{k} ': flat has no `base`']);
end
end

% ===================== the accessors ==========================================

function testIdOfAndBlockOfReadTheSameFields(testCase)
[n, f] = docPair(testCase, 'unit entity');
verifyEqual(testCase, did2.document.idOf(f), did2.document.idOf(n));
verifyEqual(testCase, did2.document.idOf(n), testCase.TestData.ids.unit);
verifyEqual(testCase, did2.document.blockOf(f, 'entity').local_identifier, ...
    did2.document.blockOf(n, 'entity').local_identifier);
verifyEqual(testCase, did2.document.blockOf(f, 'entity').type, ...
    did2.document.blockOf(n, 'entity').type);
[n, f] = docPair(testCase, 'spike-time observation');
verifyEqual(testCase, did2.document.blockOf(f, 'statement').variable, ...
    did2.document.blockOf(n, 'statement').variable);
verifyEmpty(testCase, did2.document.blockOf(f, 'entity'), ...
    'a class not in the chain is not a block of a flat document');
end

% ===================== the +convert readers ===================================

function testIsSortedUnitEntityAgrees(testCase)
[n, f] = docPair(testCase, 'unit entity');
verifyTrue(testCase, did2.convert.isSortedUnitEntity(n), 'nested');
verifyTrue(testCase, did2.convert.isSortedUnitEntity(f), 'flat');
[n, f] = docPair(testCase, 'organism entity');
verifyFalse(testCase, did2.convert.isSortedUnitEntity(n), 'nested');
verifyFalse(testCase, did2.convert.isSortedUnitEntity(f), 'flat');
end

function testHasSpikeTimesVariableAgrees(testCase)
[n, f] = docPair(testCase, 'spike-time observation');
verifyTrue(testCase, did2.convert.hasSpikeTimesVariable(n), 'nested');
verifyTrue(testCase, did2.convert.hasSpikeTimesVariable(f), 'flat');
[n, f] = docPair(testCase, 'unit entity');
verifyFalse(testCase, did2.convert.hasSpikeTimesVariable(n), 'nested');
verifyFalse(testCase, did2.convert.hasSpikeTimesVariable(f), 'flat');
end

function testKeepTimesOnceDropsACopyInEitherLayout(testCase)
for layout = {'nested', 'flat'}
    t = docOf(testCase, layout{1}, 'time');
    other = docOf(testCase, layout{1}, 'time, another reading');
    verifyEqual(testCase, did2.document.idOf(other), did2.document.idOf(t), ...
        'the two times share one id');
    kept = did2.convert.keepTimesOnce({t, t});
    verifyNumElements(testCase, kept, 1, [layout{1} ': a second copy of one time is dropped']);
    kept = did2.convert.keepTimesOnce({t, other});
    verifyNumElements(testCase, kept, 2, ...
        [layout{1} ': a copy that states a different reading is kept']);
end
end

function testKeepTimesOnceSetsAsideEitherCreationTimestampName(testCase)
% [document_creation_timestamp] (Jess Haley, 2026-12-01) renames the flat
% creation_timestamp; readers take both names before did-schema renames it
% (siblings first). A copy written under the new name at another time is
% still the same time.
t = docOf(testCase, 'flat', 'time');
renamed = rmfield(t, 'creation_timestamp');
renamed.document_creation_timestamp = '2026-12-09T08:00:00.000Z';
kept = did2.convert.keepTimesOnce({t, renamed});
verifyNumElements(testCase, kept, 1, ...
    'the creation time is set aside under either name');
end

% ===================== helpers ================================================

function names = docNames()
names = {'unit entity', 'organism entity', 'spike-time observation', 'time', ...
    'time, another reading'};
end

function doc = makeDoc(name, ids, c)
% document NAME, built on schema cache C with fixed inputs
common = {'SessionId', ids.sid, 'CreationTimestamp', '2026-12-08T12:00:00.000Z', ...
    'SchemaCache', c};
switch name
    case 'unit entity'
        doc = did2.build.document('entity', struct( ...
            'type', did2.build.term('CL:0000000', 'cell'), ...
            'local_identifier', 'unit 1'), 'Id', ids.unit, common{:});
    case 'organism entity'
        doc = did2.build.document('entity', struct( ...
            'type', did2.build.term('', 'organism'), ...
            'local_identifier', 'mouse 7'), 'Id', ids.organism, common{:});
    case 'spike-time observation'
        doc = did2.build.statement('observation', ids.subject, ...
            did2.build.term('GO:0001508', 'action potential'), ...
            did2.build.valueCell('time', 1.5), ...
            'TimeReferenceIds', {ids.timeref}, ...
            'ValueKind', 'time', 'Id', ids.spikes, common{:});
    case 'time'
        doc = did2.build.timeReference('Frame', ids.frame, 'StartSeconds', 12.5, ...
            'EndSeconds', 14.5, 'OriginRelation', did2.convert.originRelation('within', c), ...
            'Id', ids.time, common{:});
    case 'time, another reading'
        doc = did2.build.timeReference('Frame', ids.frame, 'StartSeconds', 20, ...
            'EndSeconds', 22, 'OriginRelation', did2.convert.originRelation('within', c), ...
            'Id', ids.time, common{:});
    otherwise
        error('testConvertReadsBothLayouts:doc', 'no document "%s"', name);
end
if isa(doc, 'did2.document'); doc = doc.toStruct(); end
end

function docs = buildAll(names, ids, cache)
% each document on CACHE's schema, or the error it raised (reported per
% document by testEveryDocumentBuildsAndValidatesOnItsOwnSchema)
docs = cell(1, numel(names));
for k = 1:numel(names)
    try
        docs{k} = makeDoc(names{k}, ids, cache);
    catch err
        docs{k} = err;
    end
end
end

function [n, f] = docPair(testCase, name)
n = docOf(testCase, 'nested', name);
f = docOf(testCase, 'flat', name);
end

function d = docOf(testCase, layout, name)
k = find(strcmp(testCase.TestData.names, name), 1);
assertNotEmpty(testCase, k, sprintf('no document "%s"', name));
if strcmp(layout, 'nested')
    d = testCase.TestData.nestedDocs{k};
else
    d = testCase.TestData.flatDocs{k};
end
assertFalse(testCase, isa(d, 'MException'), sprintf('%s %s: %s', name, layout, messageOf(d)));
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
