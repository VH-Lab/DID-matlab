function tests = testBuildFlatLayoutWriters
%TESTBUILDFLATLAYOUTWRITERS did2.build writes a FLAT v2 document when the
%   loaded schema says `"layout": "flat"`, and today's nested document when
%   it does not (step 7 of the flat-layout plan, Waltham-Data-Science/
%   did-schema#414; did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-11-30 [flat document layout is the target];
%   2026-12-01 [no nested v2; layout switch is temporary], [one meaning per
%   name, per-class constraints]).
%
%   did-schema `main` does not declare the layout yet (step 8), so setupOnce
%   builds every writer's document on the loaded (nested) schema, then on a
%   copy of it with `"layout": "flat"` added (did2.unittest.helpers.
%   flatLayoutSchema, the mechanism of DID-matlab #576), with the same
%   inputs, ids and timestamps. The tests check, for every writer, that
%     - the flat document has no class block: every top-level key is a field
%       its chain declares or an envelope key, and its id is `id`;
%     - it is the nested document with its blocks merged (flatten), and the
%       nested document is the flat one put back into blocks (unflatten);
%     - each validates on its own schema and is refused on the other;
%     - each round trips through JSON text (toJSON, jsondecode, rehydrate,
%       toJSON) unchanged, and the flat one through a did2 SQLite database;
%   and that the gap paths, the shared-name rule and the builder's checkers
%   (checkPipelineMembers, checkMethodSharedAndOwn, checkTimeOrigins) work on
%   the flat shape. The denominator (writers built) is printed first.
%
%   Run with:  results = runtests('did2.unittest.testBuildFlatLayoutWriters');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 flat-layout writer tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
% the nested set this file compares with its flat copy, on either loaded schema
nested = did2.unittest.helpers.useNestedSchema(testCase);
testCase.TestData.nestedIsFlat = nested.isFlat();
ids = struct();
for n = {'sid', 'entity', 'subject', 'observation', 'timeref', 'instrument', ...
        'method', 'software', 'child', 'parent', 'directed', 'undirected', ...
        'a', 'b', 'owner', 'sampled', 'opaque', 'absolute', 'relative', ...
        'referent', 'coordinates', 'alignment'}
    ids.(n{1}) = did.ido.unique_id();
end
testCase.TestData.ids = ids;
writers = writerList(ids);
testCase.TestData.writers = writers;
testCase.TestData.nestedDocs = buildAll(writers, ids, nested);
testCase.TestData.nested = nested;
[~, flat] = did2.unittest.helpers.flatLayoutSchema(testCase);
testCase.TestData.flat = flat;
testCase.TestData.flatDocs = buildAll(writers, ids, flat);
fprintf('testBuildFlatLayoutWriters: %d writer(s) built on each layout: %s\n', ...
    numel(writers), strjoin({writers.name}, ', '));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== every writer ===========================================

function testEveryWriterBuildsOnBothLayouts(testCase)
assumeLoadedSchemaIsNested(testCase);
verifyFalse(testCase, testCase.TestData.nestedIsFlat, ...
    'the loaded schema (did-schema main) has no "layout" key: nested');
verifyTrue(testCase, testCase.TestData.flat.isFlat());
w = testCase.TestData.writers;
verifyNotEmpty(testCase, w, 'no writer was built: nothing was measured');
for k = 1:numel(w)
    n = testCase.TestData.nestedDocs{k};
    f = testCase.TestData.flatDocs{k};
    verifyFalse(testCase, isa(n, 'MException'), sprintf('%s on the nested schema: %s', ...
        w(k).name, messageOf(n)));
    verifyFalse(testCase, isa(f, 'MException'), sprintf('%s on the flat schema: %s', ...
        w(k).name, messageOf(f)));
end
end

function testAFlatDocumentHasNoClassBlock(testCase)
assumeLoadedSchemaIsNested(testCase);
envelope = {'document_class', 'depends_on', 'file', 'files'};
[w, nd, fd] = built(testCase);
for k = 1:numel(w)
    f = fd{k};
    info = testCase.TestData.flat.resolvePlacementFor(w(k).className, w(k).kind);
    declared = declaredNames(info);
    extra = setdiff(fieldnames(f), [declared, envelope]);
    verifyEmpty(testCase, extra, sprintf('%s: top-level keys that are not fields: %s', ...
        w(k).name, strjoin(extra, ', ')));
    verifyFalse(testCase, isfield(f, 'base'), w(k).name);
    verifyTrue(testCase, isfield(f, 'id'), w(k).name);
    verifyEqual(testCase, f.id, nd{k}.base.id, w(k).name);
    verifyEqual(testCase, did2.document.idOf(f), w(k).id, w(k).name);
    verifyEqual(testCase, did2.document.idOf(nd{k}), w(k).id, w(k).name);
    blocks = intersect(fieldnames(f), info.blocksContributed);
    blocks = setdiff(blocks, declared);   % a field named like a class is a field
    verifyEmpty(testCase, blocks, sprintf('%s: class blocks in a flat document: %s', ...
        w(k).name, strjoin(blocks, ', ')));
end
end

function testFlatIsTheNestedDocumentFlattened(testCase)
assumeLoadedSchemaIsNested(testCase);
[w, nd, fd] = built(testCase);
for k = 1:numel(w)
    verifyEqual(testCase, orderfields(fd{k}), orderfields(flatten(nd{k})), w(k).name);
    verifyEqual(testCase, unflatten(testCase.TestData.nested, fd{k}, w(k)), nd{k}, ...
        [w(k).name ': the flat document put back into blocks']);
end
end

function testEachLayoutValidatesOnItsOwnSchemaOnly(testCase)
assumeLoadedSchemaIsNested(testCase);
[w, nd, fd] = built(testCase);
for k = 1:numel(w)
    testCase.TestData.flat.validateDocument(fd{k});      % no error
    testCase.TestData.nested.validateDocument(nd{k});    % no error
    % [no nested v2; layout switch is temporary]: no nested-v2 reader
    verifyError(testCase, @() testCase.TestData.flat.validateDocument(nd{k}), ...
        'did2:validation:undeclaredField', w(k).name);
    verifyError(testCase, @() testCase.TestData.nested.validateDocument(fd{k}), ...
        'did2:validation:missingClassBlock', w(k).name);
end
end

function testEachLayoutRoundTripsThroughJson(testCase)
[w, nd, fd] = built(testCase);
caches = {testCase.TestData.nested, testCase.TestData.flat};
for k = 1:numel(w)
    docs = {nd{k}, fd{k}};
    back = cell(1, 2);
    for L = 1:2
        c = caches{L};
        txt = did2.document(docs{L}).toJSON('SchemaCache', c);
        back{L} = c.rehydrate(jsondecode(txt));
        again = did2.document(back{L}).toJSON('SchemaCache', c);
        verifyEqual(testCase, again, txt, sprintf('%s (%s): JSON text after a round trip', ...
            w(k).name, layoutName(L)));
        c.validateDocument(back{L});   % no error
    end
    verifyEqual(testCase, orderfields(back{2}), orderfields(flatten(back{1})), ...
        [w(k).name ': read back, the flat document is the nested one flattened']);
end
end

function testFlatDocumentsRoundTripThroughADatabase(testCase)
[w, ~, fd] = built(testCase);
c = testCase.TestData.flat;
tmpFile = [tempname '.sqlite'];
db = did2.database.sqlitedb(tmpFile);
testCase.addTeardown(@() deleteIfThere(tmpFile));
testCase.addTeardown(@() db.close());
db.add(cellfun(@(d) did2.document(d), fd, 'UniformOutput', false));
verifyEqual(testCase, sort(reshape(db.allIds(), 1, [])), sort({w.id}));
for k = 1:numel(w)
    got = db.get(w(k).id);
    verifyEqual(testCase, got.toJSON('SchemaCache', c), ...
        did2.document(fd{k}).toJSON('SchemaCache', c), [w(k).name ': stored and read back']);
    q = did2.query('base.id', 'exact_string', w(k).id);   % [base.id read through the switch window]
    verifyEqual(testCase, numel(db.search(q)), 1, w(k).name);
end
end

% ===================== the root block, gaps, shared names ======================

function testTheRootFieldsComeFromTheOptions(testCase)
[w, ~, fd] = built(testCase);
for k = 1:numel(w)
    verifyEqual(testCase, fd{k}.creation_timestamp, timestamp(), w(k).name);
end
sid = testCase.TestData.ids.sid;
verifyError(testCase, @() did2.build.document('entity', ...
    struct('type', did2.build.term('', 'organism'), 'id', 'x'), 'SessionId', sid), ...
    'did2:build:unknownField', 'the id is an option, not a field');
verifyError(testCase, @() did2.build.document('entity', ...
    struct('type', did2.build.term('', 'organism'), 'base', struct('id', 'x')), ...
    'SessionId', sid), 'did2:build:unknownField');
end

function testAGapIsNamedByItsFlatPath(testCase)
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
sid = testCase.TestData.ids.sid;
f = rmfield(csFields(), 'reference_point');
args = {'SessionId', sid, 'Edges', struct('referent_id', did.ido.unique_id())};
g = struct('field', 'reference_point', 'reason', 'v1 probe_geometry does not state where zero is');
doc = did2.build.document('coordinate_system', f, args{:}, 'Gaps', g);
verifyFalse(testCase, isfield(doc, 'reference_point'));
listed = did2.convert.migrationReport('gaps', did2.document.idOf(doc));
verifyEqual(testCase, {listed.field}, {'reference_point'});
% the nested name is not the flat document's path
nestedName = struct('field', 'coordinate_system.reference_point', 'reason', 'r');
verifyError(testCase, @() did2.build.document('coordinate_system', f, args{:}, ...
    'Gaps', nestedName), 'did2:build:missingField');
% a nested field of an array element
f = csFields();
f.axes = rmfield(f.axes, 'positive_direction');
g = struct('field', 'axes(1).positive_direction', 'reason', 'v1 does not state which way depth runs');
doc = did2.build.document('coordinate_system', f, args{:}, 'Gaps', g);
verifyFalse(testCase, isfield(doc.axes, 'positive_direction'));
% a gap for a field the document gives is refused
g = struct('field', 'reference_point', 'reason', 'r');
verifyError(testCase, @() did2.build.document('coordinate_system', csFields(), args{:}, ...
    'Gaps', g), 'did2:build:badGap');
end

function testARequiredFieldIsNamedByItsFlatPath(testCase)
sid = testCase.TestData.ids.sid;
try
    did2.build.document('entity', struct('local_identifier', 'mouse 7'), 'SessionId', sid);
    verifyFail(testCase, 'an entity with no type was built');
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:missingField');
    verifySubstring(testCase, err.message, 'Required field "type"');
end
end

function testAnEnvelopeNamedFieldCannotBeWrittenFlat(testCase)
% ingestion_manifest.files is named like the envelope's `files` (did-schema
% #414 census, F4); [manifest file list is file_paths] (Jess Haley,
% 2026-12-01) renames it in the schema. Until then a flat one is refused,
% never written over the envelope.
c = testCase.TestData.flat;
if ~c.hasClass('ingestion_manifest')
    return;
end
own = c.ownFields('ingestion_manifest');
if ~any(cellfun(@(d) strcmp(char(d.name), 'files'), own))
    return;   % renamed: nothing to refuse
end
verifyError(testCase, @() did2.build.document('ingestion_manifest', ...
    struct('files', {{'/data/t00001/a.rhd'}}), 'SessionId', testCase.TestData.ids.sid, ...
    'Edges', struct('epoch_file_pattern_id', did.ido.unique_id(), ...
    'epoch_id', did.ido.unique_id())), 'did2:build:ambiguousField');
end

% ===================== the checkers read the flat shape ========================

function testCheckPipelineMembersReadsFlatDocuments(testCase)
sid = testCase.TestData.ids.sid;
pipe = softwareEntity(sid, 'a pipeline');
progs = {softwareEntity(sid, 'program 1'), softwareEntity(sid, 'program 2')};
rels = did2.build.pipelineMembership(did2.document.idOf(pipe), ...
    cellfun(@did2.document.idOf, progs, 'UniformOutput', false), 'SessionId', sid);
verifyFalse(testCase, isfield(rels{1}, 'directed_relation'), 'the relation is flat');
verifyEqual(testCase, rels{2}.order, 1);
did2.build.checkPipelineMembers(pipe, [progs, rels]);   % no error
member = did2.build.term(did2.build.vocabulary('relation', 'member_of'), 'member of');
bad = {did2.build.directedRelation(did2.document.idOf(progs{1}), did2.document.idOf(pipe), ...
    member, 'Order', 1, 'SessionId', sid), ...
    did2.build.directedRelation(did2.document.idOf(progs{2}), did2.document.idOf(pipe), ...
    member, 'Order', 2, 'SessionId', sid)};
verifyError(testCase, @() did2.build.checkPipelineMembers(pipe, [progs, bad]), ...
    'did2:build:ruleViolated', 'orders 1 and 2 do not start at 0');
end

function testCheckMethodSharedAndOwnReadsFlatDocuments(testCase)
sid = testCase.TestData.ids.sid;
grp = did2.build.document('entity', struct('type', did2.build.term( ...
    did2.build.vocabulary('entity_type', 'Group'), 'Group'), ...
    'local_identifier', 'a two-step method'), 'SessionId', sid);
member = did2.build.term(did2.build.vocabulary('relation', 'member_of'), 'member of');
steps = cell(1, 2);
rels = cell(1, 2);
for k = 1:2
    p = did2.build.list(did2.build.parameter(stepTerm(k), 'Count', k));
    steps{k} = did2.build.method([], p, 'SessionId', sid, 'Validate', false);
    verifyTrue(testCase, isfield(steps{k}, 'parameters') && ~isfield(steps{k}, 'method'), ...
        'a flat method document holds its parameters at the top level');
    rels{k} = did2.build.directedRelation(did2.document.idOf(steps{k}), ...
        did2.document.idOf(grp), member, 'Order', k - 1, 'SessionId', sid);
end
did2.build.checkPipelineMembers(grp, [steps, rels]);   % no error
mine = did2.build.list(did2.build.parameter( ...
    did2.convert.registeredTerm('EMPTY:0000395', 'passband ripple'), 'Count', 1));
st = struct('id', 'obs_1', ...
    'document_class', struct('class_name', 'observation', 'superclasses', ...
    struct('class_name', {'interaction', 'statement', 'base'})), ...
    'depends_on', struct('name', 'method_id', 'document_id', did2.document.idOf(grp)), ...
    'method', struct('parameters', mine));
did2.build.checkMethodSharedAndOwn(st, grp, [steps, rels]);   % no error
st.method.parameters = did2.build.list(did2.build.parameter(stepTerm(1), 'Count', 2));
verifyError(testCase, @() did2.build.checkMethodSharedAndOwn(st, grp, [steps, rels]), ...
    'did2:build:ruleViolated', 'a shared step setting given inline');
% a standalone method: its parameters are its top level
m = steps{1};
st.depends_on = struct('name', 'method_id', 'document_id', did2.document.idOf(m));
verifyError(testCase, @() did2.build.checkMethodSharedAndOwn(st, m), ...
    'did2:build:ruleViolated', 'a setting both inline and on the flat method document');
end

function testCheckTimeOriginsReadsAFlatEntity(testCase)
% relative_reading_owner: a relative reading counted from an epoch names
% whose clock counted it. The epoch is a flat entity here.
c = testCase.TestData.flat;
sid = testCase.TestData.ids.sid;
epoch = did2.build.document('entity', struct('type', did2.build.term( ...
    did2.build.vocabulary('entity_type', 'epoch'), 'epoch'), 'local_identifier', 't00001'), ...
    'SessionId', sid);
t = struct('id', 'time_1', 'document_class', struct('class_name', 'time_reference'), ...
    'depends_on', struct('name', 'origin_id', 'document_id', did2.document.idOf(epoch)), ...
    'value', struct('start', struct('seconds', 1.5)));
verifyError(testCase, @() did2.build.checkTimeOrigins(t, {epoch}), ...
    'did2:build:ruleViolated');
end

% ===================== the writers ===========================================

function w = writerList(ids)
% Each writer: a name, the class and value kind it builds, and its id.
% makeDoc builds it with fixed inputs on a given schema cache.
w = struct('name', {}, 'className', {}, 'kind', {}, 'id', {});
w(end+1) = writer('document (entity)', 'entity', '', ids.entity);
w(end+1) = writer('statement (voltage observation)', 'observation', 'voltage', ids.observation);
w(end+1) = writer('method', 'method', '', ids.method);
w(end+1) = writer('directedRelation', 'directed_relation', '', ids.directed);
w(end+1) = writer('undirectedRelation', 'undirected_relation', '', ids.undirected);
w(end+1) = writer('sampledBody', 'sampled_body', '', ids.sampled);
w(end+1) = writer('opaqueBody', 'opaque_body', '', ids.opaque);
% THE TIME MODEL (did-schema #306): [old time classes retire as the new
% value lands] (Jess Haley, 2026-12-02): the one time class's writer
w(end+1) = writer('timeReference', 'time_reference', '', ids.relative);
w(end+1) = writer('document (coordinate_system)', 'coordinate_system', '', ids.coordinates);
% a class with two parents (relation and polynomial): its root is not first
% in its chain
w(end+1) = writer('document (clock_alignment)', 'clock_alignment', '', ids.alignment);
end

function e = writer(name, className, kind, id)
e = struct('name', name, 'className', className, 'kind', kind, 'id', id);
end

function doc = makeDoc(name, ids, c)
% writer NAME's document, built on schema cache C with fixed inputs
sid = ids.sid;
common = {'SessionId', sid, 'CreationTimestamp', timestamp(), 'SchemaCache', c};
switch name
    case 'document (entity)'
        doc = did2.build.document('entity', struct('type', did2.build.term('', 'organism'), ...
            'local_identifier', 'mouse 7', 'name', 'mouse seven'), 'Id', ids.entity, common{:});
    case 'statement (voltage observation)'
        doc = did2.build.statement('observation', ids.subject, reg('voltage'), ...
            did2.build.valueCell('voltage', [0.01 0.02 0.03]), ...
            'Dimensions', did2.build.dimension(reg('time'), 3), ...
            'Covariates', did2.build.covariate(reg('time'), 0, 'Unit', 'second', 'Origin', 0, 'Spacing', 0.1), ...
            'Conditions', did2.build.condition(reg('Temperature'), 'Quantity', 22, 'Unit', 'celsius'), ...
            'MethodParameters', did2.build.parameter(reg('Threshold'), 'Value', 100), ...
            'TimeReferenceIds', {ids.timeref}, 'InstrumentId', ids.instrument, ...
            'ValueKind', 'voltage', 'Id', ids.observation, common{:});
    case 'method'
        doc = did2.build.method('drifting sinusoidal grating', did2.build.list( ...
            did2.build.parameter(reg('Orientation'), 'Value', 90, 'Unit', 'degree'), ...
            did2.build.parameter(reg('Contrast'), 'Value', 1)), ...
            'Name', 'default', 'SoftwareId', ids.software, 'Id', ids.method, common{:});
    case 'directedRelation'
        doc = did2.build.directedRelation(ids.child, ids.parent, did2.build.term('', 'part_of'), ...
            'Order', 2, 'Method', 'image registration', ...
            'MethodParameters', did2.build.parameter(reg('Threshold'), 'Value', 0.5), ...
            'Id', ids.directed, common{:});
    case 'undirectedRelation'
        doc = did2.build.undirectedRelation({ids.a, ids.b}, did2.build.term('', 'same_as'), ...
            'Method', 'manual curation', 'Id', ids.undirected, common{:});
    case 'sampledBody'
        dims = did2.build.list(did2.build.dimension(reg('time'), 100, 'Chunk', 50), ...
            did2.build.dimension(reg('Channel'), 2));
        covs = did2.build.list( ...
            did2.build.covariate(reg('time'), 0, 'Unit', 'second', 'Origin', 0, 'Spacing', 0.01), ...
            did2.build.covariate(reg('Channel'), 1, 'Term', {'A1', 'A2'}));
        doc = did2.build.sampledBody(ids.owner, dims, 'Covariates', covs, 'DatumOrder', 'F', ...
            'ByteOrder', 'little', 'Chunks', 2, 'Id', ids.sampled, common{:});
    case 'opaqueBody'
        doc = did2.build.opaqueBody(ids.owner, 'EDAM:format_3591', 'HashAlgorithm', 'MD5', ...
            'ContentHash', 'd41d8cd98f00b204e9800998ecf8427e', 'Id', ids.opaque, common{:});
    case 'timeReference'
        doc = did2.build.timeReference('Frame', ids.referent, 'StartSeconds', 12.5, ...
            'EndSeconds', 14.5, 'OriginRelation', did2.convert.originRelation('within', c), ...
            'Id', ids.relative, common{:});
    case 'document (coordinate_system)'
        doc = did2.build.document('coordinate_system', csFields(), ...
            'Edges', struct('referent_id', ids.referent), 'Id', ids.coordinates, common{:});
    case 'document (clock_alignment)'
        doc = did2.build.document('clock_alignment', struct( ...
            'value', struct('coefficients', [0.5 1.0001], 'degree', 1), ...
            'relation', did2.build.term('EMPTY:0000440', 'temporally aligned with'), ...
            'cost', 0), 'Edges', struct('input_id', ids.a, 'output_id', ids.b, ...
            'clock_alignment_configuration_id', ids.parent, ...
            'clock_alignment_policy_id', ids.child), 'Id', ids.alignment, common{:});
    otherwise
        error('testBuildFlatLayoutWriters:writer', 'no writer "%s"', name);
end
end

function docs = buildAll(writers, ids, cache)
% each writer's document on CACHE's schema, or the error it raised (the
% tests report it per writer)
docs = cell(1, numel(writers));
for k = 1:numel(writers)
    try
        docs{k} = makeDoc(writers(k).name, ids, cache);
    catch err
        docs{k} = err;
    end
end
end

function [w, nd, fd] = built(testCase)
% the writers both layouts built (testEveryWriterBuildsOnBothLayouts
% reports the others)
w = testCase.TestData.writers;
nd = testCase.TestData.nestedDocs;
fd = testCase.TestData.flatDocs;
ok = ~cellfun(@(d) isa(d, 'MException'), nd) & ~cellfun(@(d) isa(d, 'MException'), fd);
w = w(ok);
nd = nd(ok);
fd = fd(ok);
assertNotEmpty(testCase, w, 'no writer built on both layouts: nothing to measure');
end

% ===================== helpers ===============================================

function ts = timestamp()
ts = '2026-12-03T12:00:00.000Z';
end

function m = messageOf(x)
m = '';
if isa(x, 'MException')
    m = sprintf('%s: %s', x.identifier, x.message);
end
end

function n = layoutName(L)
names = {'nested', 'flat'};
n = names{L};
end

function f = csFields()
f = struct();
f.reference_point = did2.build.term('EMPTY:0000310', 'image upper-left corner');
f.axes = struct('axis', did2.build.term('STATO:0000006', 'x-axis'), ...
    'positive_direction', did2.build.term('EMPTY:0000311', 'image right'));
end

function e = softwareEntity(sid, name)
node = did2.build.vocabulary('entity_type', 'software');
e = did2.build.document('entity', struct('type', did2.build.term(node, 'software'), ...
    'name', name, 'local_identifier', name), 'SessionId', sid);
end

function t = stepTerm(k)
terms = {{'EMPTY:0000394', 'filter order'}, {'NCIT:C54669', 'Overlap'}};
t = did2.convert.registeredTerm(terms{k}{1}, terms{k}{2});
end

function f = flatten(s)
% a nested v2 document as the flat layout holds it: the envelope kept, every
% block's fields merged into the top level. A name two blocks hold is an
% error (one namespace per document, testBuildFlatLayoutReadBoth).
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
            error('testBuildFlatLayoutWriters:collision', ...
                '"%s" is held by two blocks (the second is %s).', fns{j}, b);
        end
        f.(fns{j}) = blk.(fns{j});
    end
end
end

function n = unflatten(cache, f, w)
% the flat document F put back into the blocks its class and kind declare
% (on CACHE's schema), in the order the builder writes them
n = struct();
n.document_class = f.document_class;
n.depends_on = f.depends_on;
info = cache.resolvePlacementFor(w.className, w.kind);
for k = 1:numel(info.blocksContributed)
    b = info.blocksContributed{k};
    blk = struct();
    if isKey(info.fieldsByBlock, b)
        entries = info.fieldsByBlock(b);
        for j = 1:numel(entries)
            name = char(entries(j).fieldDef.name);
            if isfield(f, name)
                blk.(name) = f.(name);
            end
        end
    end
    n.(b) = blk;
end
if isfield(f, 'files')
    n.files = f.files;
end
end

function names = declaredNames(info)
% every field name INFO (resolvePlacementFor) declares, over all its blocks
names = {};
for k = 1:numel(info.blocksContributed)
    b = info.blocksContributed{k};
    if ~isKey(info.fieldsByBlock, b)
        continue;
    end
    entries = info.fieldsByBlock(b);
    for j = 1:numel(entries)
        names{end+1} = char(entries(j).fieldDef.name); %#ok<AGROW>
    end
end
names = unique(names);
end

function deleteIfThere(file)
if isfile(file)
    delete(file);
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
