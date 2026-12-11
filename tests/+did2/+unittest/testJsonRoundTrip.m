function tests = testJsonRoundTrip
% testJsonRoundTrip - a written document must be readable, and re-validate.
%
%   Run with:
%       results = runtests('did2.unittest.testJsonRoundTrip');
%
%   NOTHING IN EITHER REPOSITORY ASSERTED THIS BEFORE 2026-08-14, and the
%   gap is why a migration could report `quarantined: 0` and leave seven
%   documents that could not be read back. Validation ran on the
%   IN-MEMORY body, on the way in, and never on what came out. Every
%   corpus figure the project quotes -- the 633,432-document run included
%   -- was measured the same way.
%
%   HOW IT SURFACED. A real session, re-opened:
%
%       documents seen   : 41
%       quarantined      : 7
%          software: Field "entity.global_identifier" must be a struct.
%          acquisition_system: Field "entity.global_identifier" must be a struct.
%
%   Those 41 came OUT of the database that had just been written with
%   `quarantined: 0`.
%
%   THE CAUSE IS DECODE, NOT ENCODE. A writer with no identifiers to
%   report emits a 0x0 struct array deliberately (jSoftware.m:120,
%   "present-and-empty rather than absent-and-guessed-at"). `jsonencode`
%   renders that `[]`, which is a faithful record of "zero elements" --
%   the subfield names were never document data. `jsondecode` then has to
%   pick a MATLAB type for `[]` and picks `double`, because JSON cannot
%   say "empty array OF OBJECTS" and nothing was consulting the schema.
%
%   THE TESTS ARE ORDERED SMALLEST-FIRST ON PURPOSE. The first two pin
%   MATLAB's own behaviour, so that if a future release makes `jsondecode`
%   correct without a schema, the failure says so rather than looking like
%   a regression in our code.
%
%   See also: did2.schema.cache/rehydrate, did2.document/fromJSON.

tests = functiontests(localfunctions);
end

% ===================== the premise ==========================================

function testAnEmptyStructArrayDoesNotSurviveJsonAlone(testCase)
% THE WHOLE DEFECT IN ONE LINE.
gids = struct('scheme', {}, 'value', {});
verifyTrue(testCase, isstruct(gids), ...
    'Precondition: the writer idiom really is a struct array.');
verifyEqual(testCase, numel(gids), 0);

roundTripped = jsondecode(jsonencode(gids));
verifyFalse(testCase, isstruct(roundTripped), ...
    ['jsondecode(jsonencode(<0x0 struct array>)) is now a struct. ' ...
     'MATLAB changed; did2.schema.cache.rehydrate''s empty branch can ' ...
     'be retired.']);
end

function testARaggedObjectArrayDecodesAsACell(testCase)
% THE ONE THAT HAS NOT BITTEN YET. `subject_statement.conditions` holds
% entries carrying `count` OR `quantity`, never both -- so as soon as the
% data_body tier starts writing them, this is the shape that comes back.
% Pinned now, while it is cheap.
decoded = jsondecode('[{"a":1},{"b":2}]');
verifyTrue(testCase, iscell(decoded), ...
    ['A JSON array of objects with differing keys no longer decodes to ' ...
     'a cell. rehydrate''s ragged branch may be retirable.']);
end

% ===================== the repair ===========================================

% PORTED TO did-schema #88 (2026-10-21). The defect was found on
% `entity.global_identifier`, a non-scalar `structure` {scheme, value} on the
% pre-#88 `software` class. #88 has ONE `entity` class (software is its `type`)
% and its `global_identifier` is a list of strings, not of structures, so that
% field can no longer carry the shape under test. rehydrate's repair is about
% ANY non-scalar `structure` field, so these tests drive the one the #88 schema
% declares with the plainest subfields. That was `acquisition_channels.channels`
% {type, numbers} until did-schema retired the class (Jess Haley 2026-11-01
% [probe wiring is a relation]); it is now `coordinate_system.axes`
% {axis, positive_direction, spacing}, a persist class. The round trip below
% keeps the entity, as the writer emits it.

function testRehydrateRestoresAnEmptyStructArrayField(testCase)
cache = localCache(testCase);
s = localStructArrayBody(testCase, cache);
s = withAxes(s, []);     % what jsondecode hands back

out = cache.rehydrate(s);

verifyTrue(testCase, isstruct(axesOf(out)), sprintf( ...
    ['rehydrate left coordinate_system.axes a %s. That is the exact ' ...
     'shape that made seven documents unreadable.'], ...
    class(axesOf(out))));
verifyEqual(testCase, numel(axesOf(out)), 0, ...
    'An empty field must rehydrate to ZERO elements, not one blank one.');
verifyEqual(testCase, sort(fieldnames(axesOf(out))), ...
    {'axis'; 'positive_direction'; 'spacing'}, ...
    'The declared subfield names come from the schema, not from the data.');
end

function testRehydrateRestoresARaggedArrayToAStructArray(testCase)
cache = localCache(testCase);
s = localStructArrayBody(testCase, cache);
x = struct('node', '', 'name', 'x');
up = struct('node', '', 'name', 'up');
s = withAxes(s, { struct('axis', x), ...
                   struct('positive_direction', up) });

out = cache.rehydrate(s);

g = axesOf(out);
verifyTrue(testCase, isstruct(g), sprintf( ...
    'A ragged array stayed a %s after rehydrate.', class(g)));
verifyEqual(testCase, numel(g), 2);
verifyEqual(testCase, g(1).axis, x);
verifyEmpty(testCase, g(1).positive_direction, ...
    'A key absent from one JSON object must fill as [], not vanish.');
verifyEmpty(testCase, g(2).axis);
verifyEqual(testCase, g(2).positive_direction, up);
end

function testRehydrateLeavesAPopulatedFieldAlone(testCase)
% The repair must be a no-op on documents that were already fine.
cache = localCache(testCase);
s = localStructArrayBody(testCase, cache);
x = struct('node', '', 'name', 'x');
up = struct('node', '', 'name', 'up');
s = withAxes(s, struct('axis', x, 'positive_direction', up));

out = cache.rehydrate(s);

a = axesOf(out);
verifyEqual(testCase, numel(a), 1);
verifyEqual(testCase, a(1).axis, x);
verifyEqual(testCase, a(1).positive_direction, up);
end

function testRehydrateDoesNotInventAnAbsentField(testCase)
% ABSENT AND EMPTY ARE DIFFERENT FACTS and this repair must not merge
% them. `mustBeNonEmpty` and `undeclaredField` own that question; a
% rehydrator that helpfully materialised missing fields would answer it
% silently and wrongly.
cache = localCache(testCase);
s = localStructArrayBody(testCase, cache);
s = withoutAxes(s);

out = cache.rehydrate(s);

verifyFalse(testCase, hasAxes(out), ...
    'rehydrate materialised a field the document did not carry.');
end

function testRehydrateLeavesARealTypeErrorForTheValidator(testCase)
% A NON-EMPTY wrong-typed value must survive to be reported. Coercing it
% would turn a type error into a silent reshape -- the failure mode this
% repair exists to remove, reintroduced by the repair.
cache = localCache(testCase);
s = localStructArrayBody(testCase, cache);
s = withAxes(s, 42);

out = cache.rehydrate(s);

verifyEqual(testCase, axesOf(out), 42, ...
    'rehydrate silently reshaped a value that is genuinely wrong.');
end

function testRehydrateSurvivesAClassWhoseBlockDeclaresNoFields(testCase)
% THE CRASH THE FIRST VERSION SHIPPED WITH, pinned so it cannot come back.
%
%   `resolvePlacement` returns TWO things that do not have the same keys:
%   `blocksContributed` (a concrete class ALWAYS contributes a block) and
%   `fieldsByBlock` (a class earns an entry only if it DECLARES a field).
%   rehydrate iterated the first and indexed the second, so any class with
%   an empty `fields` list threw
%
%       The specified key is not present in this container.
%
%   It is not a corner: 88 of 242 concrete V_eta classes declare zero own
%   fields -- every `*_observation`, every `*_assertion`, every
%   `*_calculation` leaf, and `acquisition_system`, which is what
%   `daqsystem_load` searches for. So the FIRST real read after opening a
%   migrated session hit it.
%
%   The guard is not novel: validateDocument and buildBlockFromEntries both
%   already test isKey before indexing this map. Two call sites had the
%   pattern and the third did not copy it -- which is why this asserts the
%   BEHAVIOUR rather than trusting the reading.
cache = localCache(testCase);
% the rig's configuration under the name this schema holds ([acquisition
% configuration renamed], Jess Haley 2026-11-19)
cls = did2.convert.acquisitionConfigurationClass(cache);
if ~cache.hasClass(cls)
    assumeFail(testCase, ...
        [cls ' is not in this schema set; nothing to check.']);
end
info = cache.resolvePlacement(cls);
testCase.log(sprintf( ...
    'DENOMINATOR: %s contributes %d block(s); %d carry a fieldsByBlock entry', cls, ...
    numel(info.blocksContributed), ...
    sum(cellfun(@(b) double(isKey(info.fieldsByBlock, b)), info.blocksContributed))));

doc = did2.document.blank(cls, 'SchemaCache', cache);
s = doc.toStruct();

% Must not throw. The assertion IS that the call returns.
out = cache.rehydrate(s);
verifyTrue(testCase, isstruct(out), ...
    'rehydrate did not return a struct for a class with a fieldless block.');
verifyTrue(testCase, isfield(out, cls), ...
    'rehydrate dropped the fieldless block it was iterating over.');
end

function testRehydrateIsANoOpForAnUnknownClass(testCase)
% Reading must not be gated on a schema being present: validation is where
% "no such class" belongs, and it already raises there.
cache = localCache(testCase);
s = struct('document_class', ...
    struct('class_name', 'no_such_class_anywhere', 'class_version', '1.0.0'), ...
    'depends_on', [], ...
    'no_such_class_anywhere', struct('x', []));

out = cache.rehydrate(s);
verifyEqual(testCase, out.no_such_class_anywhere.x, []);
end

% ===================== the property that matters ============================

function testWrittenDocumentSurvivesAFullDatabaseRoundTrip(testCase)
% THE TEST THAT SHOULD HAVE EXISTED. Write -> sqlite -> read -> validate.
% Everything above is a unit; this is the actual claim.
%
% EVERY STEP IS NAMED AND ITS ERROR IS PRINTED TO STDOUT, and that is not
% belt-and-braces. This test failed in CI on 2026-08-14 and the cause was
% NOT RECOVERABLE FROM THE LOG: the harness's verdict block prints failing
% test NAMES only, and MATLAB's own diagnostic never reached the output --
% `grep` for "Error occurred in", "Verification failed" and "did2:" each
% returned 0 hits across the whole job log. The test knew why it failed
% and the log did not, which makes a red branch undebuggable from a
% distance.
%
% `fprintf` rather than `testCase.log`, deliberately: log() output is
% suppressed at the default verbosity the runner uses, so it would have
% been just as invisible. This is an instrument that has to report where
% it stopped, which is the same rule everything else in this work follows.
localAssumeMksqlite(testCase);
cache = localCache(testCase);

step = 'start';
try
    step = 'tempname';
    dbFile = [tempname '.sqlite'];
    fileCleanup = onCleanup(@() localDelete(dbFile)); %#ok<NASGU>

    step = 'open sqlitedb';
    db = did2.database.sqlitedb(dbFile, 'SchemaCache', cache);
    dbCleanup = onCleanup(@() localClose(db)); %#ok<NASGU>

    step = 'build the fixture body';
    body = localSoftwareBody(testCase, cache, 'https://example.org/tool');

    step = 'construct did2.document';
    doc = did2.document(body);

    step = 'db.add (this is where validation on WRITE happens)';
    db.add(doc, 'Validate', true);

    step = 'db.get (this is the READ the whole test is about)';
    readBack = db.get(doc.get('base.id'));
catch err
    % PRINTED, not just thrown. The stack is included because "which line
    % of which file" is exactly what the verdict block cannot say.
    fprintf(2, ['\n*** testJsonRoundTrip round trip FAILED at step: %s\n' ...
                '    identifier: %s\n    message   : %s\n'], ...
        step, err.identifier, err.message);
    for k = 1:numel(err.stack)
        fprintf(2, '    at %s (line %d)\n', err.stack(k).name, err.stack(k).line);
    end
    fprintf(2, '\n');
    verifyFail(testCase, sprintf( ...
        'Round trip threw at "%s": %s (%s)', step, err.message, err.identifier));
    return;
end

% DENOMINATOR first, and unconditionally. fprintf so it survives the
% runner's verbosity, for the reason in the header.
fprintf('DENOMINATOR: 1 document written and read back, class "%s"\n', ...
    readBack.className());

% #88: `entity.global_identifier` is a list of strings (pre-#88 it was a
% {scheme, value} structure array, which is what the 2026-08-14 defect broke).
% The value written must be the value read back, in a shape `cellstr` accepts.
gids = readBack.get(['entity.' did2.schema.renamedField('entity', 'global_identifier', cache)]);
readOk = (iscell(gids) || ischar(gids) || isstring(gids));
verifyTrue(testCase, readOk, sprintf( ...
    'entity.global_identifier came back as a %s, not a list of strings.', ...
    class(gids)));
if readOk
    verifyEqual(testCase, cellstr(gids(:)'), {'https://example.org/tool'}, ...
        'entity.global_identifier did not survive the database round trip.');
end
typ = did2.document.entityTypeOf(readBack);   % either layout and name (entity_type on the switch schema)
verifyEqual(testCase, char(typ.name), 'software', ...
    'entity.type did not survive the database round trip.');

% AND IT MUST RE-VALIDATE. `isstruct` passing is necessary and not
% sufficient: the original failure was raised BY the validator, so the
% validator is what has to agree. Caught rather than left to propagate so
% the diagnostic carries the validator's own message.
revalidated = true;
why = '';
try
    readBack.validate('SchemaCache', cache);
catch err
    revalidated = false;
    why = err.message;
end
verifyTrue(testCase, revalidated, sprintf( ...
    'The round-tripped document does not re-validate: %s', why));
end

% ===================== helpers ==============================================

function s = localSoftwareBody(testCase, cache, url)
% A did-schema #88 `entity` of type software, built the way the migrators'
% jEntity builds it (did2.build.document('entity', ...) with a bare-name
% `type` term), so the WRITER is the truth and the schema supplies the
% chain, the block layout and the session edge. Built UNVALIDATED here: the
% write below is where validation is under test.
fields = struct('type', did2.build.term('', 'software'), ...
    'name', 'round-trip-fixture', 'local_identifier', 'round-trip-fixture');
if ~isempty(url)
    fields.(did2.schema.renamedField('entity', 'global_identifier', cache)) = {url};
end
try
    s = did2.build.document('entity', fields, ...
        'SessionId', did.ido.unique_id(), ...
        'CreationTimestamp', '2024-01-01T00:00:00.000Z', ...
        'Validate', false, 'SchemaCache', cache);
catch err
    assumeFail(testCase, sprintf( ...
        'Cannot build an `entity` (type software) document here: %s', err.message));
end
end

function s = localStructArrayBody(testCase, cache)
% A blank `coordinate_system`: a persist class whose `axes` is a non-scalar
% `structure` with plain subfields {axis, positive_direction, spacing}.
% rehydrate is called directly on it; nothing here is validated. A schema
% set without it is a FAILURE, not an assumption: these five tests used to
% drive `acquisition_channels` behind a hasClass guard, which would have
% turned them into silent no-ops the day did-schema retired that class.
assertTrue(testCase, cache.hasClass('coordinate_system'), ...
    'coordinate_system is not in this schema set; pick another non-scalar structure field.');
doc = did2.document.blank('coordinate_system', 'SchemaCache', cache);
s = doc.toStruct();
if cache.isFlat()
    % did2.document.blank writes the class-scoped (nested) blank; on a flat
    % schema (did-schema #414) the document rehydrate reads is that blank
    % flattened: the envelope kept and the blocks' fields at the top level,
    % as testSqliteDbFlatLayout builds its flat fixtures
    s = flattenBlank(s);
end
end

function f = flattenBlank(s)
envelope = {'document_class', 'depends_on', 'file', 'files'};
f = struct();
names = fieldnames(s);
for k = 1:numel(names)
    if any(strcmp(names{k}, envelope))
        f.(names{k}) = s.(names{k});
    end
end
for k = 1:numel(names)
    if any(strcmp(names{k}, envelope)) || ~isstruct(s.(names{k}))
        continue;
    end
    blk = s.(names{k});
    fns = fieldnames(blk);
    for j = 1:numel(fns)
        if ~isfield(f, fns{j})
            f.(fns{j}) = blk.(fns{j});
        end
    end
end
end

% `axes` is read and written where the blank keeps it: in its
% `coordinate_system` block (nested), or at its top level (a flat schema,
% did-schema #414, [flat document layout is the target], Jess Haley,
% 2026-11-30). rehydrate repairs the field in either layout.
function tf = isNestedBody(s)
tf = isfield(s, 'coordinate_system') && isstruct(s.coordinate_system);
end

function v = axesOf(s)
if isNestedBody(s)
    v = s.coordinate_system.axes;
else
    v = s.axes;
end
end

function tf = hasAxes(s)
if isNestedBody(s)
    tf = isfield(s.coordinate_system, 'axes');
else
    tf = isfield(s, 'axes');
end
end

function s = withAxes(s, v)
if isNestedBody(s)
    s.coordinate_system.axes = v;
else
    s.axes = v;
end
end

function s = withoutAxes(s)
if isNestedBody(s)
    if isfield(s.coordinate_system, 'axes')
        s.coordinate_system = rmfield(s.coordinate_system, 'axes');
    end
elseif isfield(s, 'axes')
    s = rmfield(s, 'axes');
end
end

function c = localCache(testCase)
p = getenv('DID_SCHEMA_PATH');
if isempty(p) || ~did2.schema.cache.classFilesIn(p).isKey('entity')
    % ASSUMPTION FAILURE, NOT A TEST FAILURE. "no assembled V_eta schema
    % set here" and "the round trip is broken" are different findings and
    % must not print alike.
    assumeFail(testCase, ...
        ['DID_SCHEMA_PATH does not point at an assembled V_eta schema ' ...
         'set (no entity.json beside it), so the round trip cannot ' ...
         'be checked here.']);
end
% setSchemaPath, not shared(p): `shared` only honours its argument when no
% singleton exists yet, so a cache built earlier in the session would keep
% its old path and this test would silently check the wrong schema set.
% That is the same stale-singleton trap the V_eta walkthrough hit.
did2.schema.cache.setSchemaPath(p);
c = did2.schema.cache.shared();
end

function localAssumeMksqlite(testCase)
if isempty(which('mksqlite'))
    assumeFail(testCase, 'mksqlite is not on the path.');
end
end

function localClose(db)
try
    db.close();
catch
    % already closed
end
end

function localDelete(f)
if isfile(f)
    delete(f);
end
end
