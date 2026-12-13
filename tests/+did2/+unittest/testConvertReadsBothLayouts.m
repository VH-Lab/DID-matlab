function tests = testConvertReadsBothLayouts
%TESTCONVERTREADSBOTHLAYOUTS The +convert readers read a FLAT v2 document
%   (did2.unittest.helpers.flatLayoutSchema, a copy of the loaded set with
%   kind cells).
%
%   Waltham-Data-Science/did-schema#414; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [flat document layout is the target]; 2026-12-01 [no nested v2;
%   layout switch is temporary]; 2026-12-02 [a quantity cell is named for its
%   kind]; 2026-12-03 [no kind value alias]. The documents are built by
%   did2.build with fixed inputs, ids and timestamps. The tests check that
%     - each document builds, validates and is flat;
%     - did2.document.blockOf and idOf read the entity and statement fields;
%     - did2.convert.isSortedUnitEntity and did2.convert.hasSpikeTimesVariable
%       answer for them;
%     - did2.convert.keepTimesOnce drops a second copy of one time, and keeps
%       a copy that states a different reading; it sets the creation time
%       aside under either name (creation_timestamp,
%       document_creation_timestamp).
%   The denominator (documents built) is printed first. Until 2026-12-12 each
%   document was also built nested on a nested schema set and the answers
%   compared; that layout's code is removed.
%
%   Run with:  results = runtests('did2.unittest.testConvertReadsBothLayouts');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 convert read tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
ids = struct();
for n = {'sid', 'unit', 'organism', 'subject', 'spikes', 'timeref', 'frame', 'time'}
    ids.(n{1}) = did.ido.unique_id();
end
testCase.TestData.ids = ids;
names = docNames();
testCase.TestData.names = names;
[~, flat] = did2.unittest.helpers.flatLayoutSchema(testCase, 'KindCells', true);
testCase.TestData.flat = flat;
testCase.TestData.flatDocs = buildAll(names, ids, flat);
fprintf('testConvertReadsBothLayouts: %d document(s) built: %s\n', ...
    numel(names), strjoin(names, ', '));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the documents ==========================================

function testEveryDocumentBuildsValidatesAndIsFlat(testCase)
names = testCase.TestData.names;
verifyNotEmpty(testCase, names, 'no document was built: nothing was measured');
for k = 1:numel(names)
    f = testCase.TestData.flatDocs{k};
    assertFalse(testCase, isa(f, 'MException'), sprintf('%s: %s', names{k}, messageOf(f)));
    testCase.TestData.flat.validateDocument(f);     % no error
    verifyFalse(testCase, isfield(f, 'base'), [names{k} ': flat has no `base`']);
end
end

% ===================== the accessors ==========================================

function testIdOfAndBlockOfReadTheFields(testCase)
f = docOf(testCase, 'unit entity');
verifyEqual(testCase, did2.document.idOf(f), testCase.TestData.ids.unit);
verifyEqual(testCase, did2.document.blockOf(f, 'entity').local_identifier, 'unit 1');
verifyEqual(testCase, did2.document.entityTypeOf(f).node, 'CL:0000000');   % `entity_type` or `type`
f = docOf(testCase, 'spike-time observation');
verifyEqual(testCase, did2.document.blockOf(f, 'statement').variable.node, 'GO:0001508');
verifyEmpty(testCase, did2.document.blockOf(f, 'entity'), ...
    'a class not in the chain is not a block of a flat document');
end

% ===================== the +convert readers ===================================

function testIsSortedUnitEntity(testCase)
verifyTrue(testCase, did2.convert.isSortedUnitEntity(docOf(testCase, 'unit entity')));
verifyFalse(testCase, did2.convert.isSortedUnitEntity(docOf(testCase, 'organism entity')));
end

function testHasSpikeTimesVariable(testCase)
verifyTrue(testCase, did2.convert.hasSpikeTimesVariable(docOf(testCase, 'spike-time observation')));
verifyFalse(testCase, did2.convert.hasSpikeTimesVariable(docOf(testCase, 'unit entity')));
end

function testKeepTimesOnceDropsACopy(testCase)
t = docOf(testCase, 'time');
other = docOf(testCase, 'time, another reading');
verifyEqual(testCase, did2.document.idOf(other), did2.document.idOf(t), ...
    'the two times share one id');
kept = did2.convert.keepTimesOnce({t, t});
verifyNumElements(testCase, kept, 1, 'a second copy of one time is dropped');
kept = did2.convert.keepTimesOnce({t, other});
verifyNumElements(testCase, kept, 2, 'a copy that states a different reading is kept');
end

function testKeepTimesOnceSetsAsideEitherCreationTimestampName(testCase)
% [document_creation_timestamp] (Jess Haley, 2026-12-01) renames the flat
% creation_timestamp; readers take both names before did-schema renames it
% (siblings first). A copy written under the new name at another time is
% still the same time.
t = docOf(testCase, 'time');
% the other name than the one the loaded schema writes
if isfield(t, 'creation_timestamp')
    renamed = rmfield(t, 'creation_timestamp');
    renamed.document_creation_timestamp = '2026-12-09T08:00:00.000Z';
else
    renamed = rmfield(t, 'document_creation_timestamp');
    renamed.creation_timestamp = '2026-12-09T08:00:00.000Z';
end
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
% document by testEveryDocumentBuildsValidatesAndIsFlat)
docs = cell(1, numel(names));
for k = 1:numel(names)
    try
        docs{k} = makeDoc(names{k}, ids, cache);
    catch err
        docs{k} = err;
    end
end
end

function d = docOf(testCase, name)
k = find(strcmp(testCase.TestData.names, name), 1);
assertNotEmpty(testCase, k, sprintf('no document "%s"', name));
d = testCase.TestData.flatDocs{k};
assertFalse(testCase, isa(d, 'MException'), sprintf('%s: %s', name, messageOf(d)));
end

function m = messageOf(x)
m = '';
if isa(x, 'MException')
    m = sprintf('%s: %s', x.identifier, x.message);
end
end
