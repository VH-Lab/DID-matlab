function tests = testBuildSoftwareMatch
%TESTBUILDSOFTWAREMATCH did2.build.checkSoftwareMatch warns when a statement's
%   software and its method's name different programs.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md [two software
%   links] (Jess Haley, 2026-12-27): "`method.software_id` names the program
%   the method's settings are for; `interaction.software_id` names what
%   actually ran; they name the same program and may differ in version; the
%   builder warns when the programs differ". VH-Lab/DID-matlab#749.
%
%   Each case builds a shared method, a statement that names it by
%   `method_id`, and the software entities, and checks the warning
%   (did2:build:softwareDiffers) and the answer: true (the same program),
%   false (different programs: warned, never refused) or [] (nothing to
%   compare: not warned).
%
%   The builder cases (VH-Lab/DID-matlab#749) build the observation itself
%   with did2.build.statement / did2.build.document given 'Documents' (the
%   documents held) or 'Database' (a did2.database.sqlitedb holding them):
%   different programs warn and the document is still returned; the same
%   program, or nothing to look the method up in, builds with no warning.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).
%
%   Run with:  results = runtests('did2.unittest.testBuildSoftwareMatch');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build software-match tests');
% made-up terms, as testBuildAuditRules
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the same program ======================================

function testOneSoftwareEntityOnBothIsTheSame(testCase)
sw = software(testCase, 'Kilosort', 'Kilosort@2.5');
[st, m] = pair(testCase, idOf(sw), idOf(sw));
verifyAnswer(testCase, st, m, {sw}, true);
end

function testTwoVersionsOfOneProgramAreTheSame(testCase)
% the method's settings are for one version, the run used another
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'Kilosort', 'Kilosort@3.0');
[st, m] = pair(testCase, idOf(ran), idOf(cfg));
verifyAnswer(testCase, st, m, {ran, cfg}, true);
end

function testWithNoNameTheLocalIdentifierBeforeTheVersionIsTheProgram(testCase)
% NAME@VERSION; spacing and case ignored
ran = software(testCase, '', 'JRCLUST@4.0');
cfg = software(testCase, '', 'jrclust@4.1');
[st, m] = pair(testCase, idOf(ran), idOf(cfg));
verifyAnswer(testCase, st, m, {ran, cfg}, true);
end

% ===================== different programs: a warning, never a refusal ========

function testDifferentProgramsWarn(testCase)
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
[st, m] = pair(testCase, idOf(ran), idOf(cfg));
verifyWarning(testCase, @() did2.build.checkSoftwareMatch(st, m, {ran, cfg}), ...
    'did2:build:softwareDiffers');
w = warning('off', 'did2:build:softwareDiffers');
restore = onCleanup(@() warning(w));
[same, why] = did2.build.checkSoftwareMatch(st, m, {ran, cfg});
verifyEqual(testCase, same, false);
verifySubstring(testCase, why, 'Kilosort');
verifySubstring(testCase, why, 'JRCLUST');
end

% ===================== nothing to compare: no warning =========================

function testASoftwareNotAmongTheDocumentsIsNotCompared(testCase)
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
[st, m] = pair(testCase, idOf(ran), idOf(cfg));
verifyAnswer(testCase, st, m, {ran}, []);
end

function testAStatementWithNoSoftwareIsNotCompared(testCase)
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
[st, m] = pair(testCase, '', idOf(cfg));
verifyAnswer(testCase, st, m, {cfg}, []);
end

function testAMethodWithNoSoftwareIsNotCompared(testCase)
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
[st, m] = pair(testCase, idOf(ran), '');
verifyAnswer(testCase, st, m, {ran}, []);
end

function testAMethodTheStatementDoesNotNameIsNotCompared(testCase)
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
[st, ~] = pair(testCase, idOf(ran), idOf(cfg));
[~, other] = pair(testCase, idOf(ran), idOf(cfg));
[same, why] = verifyAnswer(testCase, st, other, {ran, cfg}, []);
verifyEmpty(testCase, same);
verifySubstring(testCase, why, 'method_id');
end

% ===================== the builder runs it (#749) ============================

function testTheBuilderWarnsFromTheDocumentsHeld(testCase)
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
m = sharedMethod(testCase, idOf(cfg));
verifyWarning(testCase, @() observe(testCase, idOf(m), idOf(ran), ...
    'Documents', {ran, cfg, m}), 'did2:build:softwareDiffers');
verifyBuiltDespiteTheWarning(testCase, idOf(m), idOf(ran), 'Documents', {ran, cfg, m});
end

function testTheBuilderWarnsThroughDocumentToo(testCase)
% did2.build.document, not only the statement wrapper
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
m = sharedMethod(testCase, idOf(cfg));
edges = struct('entity_id', did.ido.unique_id(), ...
    'time_reference_id', {{did.ido.unique_id()}}, ...
    'method_id', idOf(m), 'software_id', idOf(ran));
fields = struct('variable', reg('voltage'), 'value', did2.build.valueCell('voltage', 0.01));
verifyWarning(testCase, @() did2.build.document('observation', fields, ...
    'ValueKind', 'voltage', 'SessionId', testCase.TestData.sid, 'Edges', edges, ...
    'Documents', {ran, cfg, m}), 'did2:build:softwareDiffers');
end

function testTheBuilderIsQuietForTheSameProgram(testCase)
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'Kilosort', 'Kilosort@3.0');
m = sharedMethod(testCase, idOf(cfg));
doc = verifyWarningFree(testCase, @() observe(testCase, idOf(m), idOf(ran), ...
    'Documents', {ran, cfg, m}));
verifyNotEmpty(testCase, idOf(doc));
end

function testTheBuilderComparesNothingWithNothingToLookUp(testCase)
% no 'Documents' and no 'Database': the method cannot be read, so the
% programs are not compared and nothing is said
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
m = sharedMethod(testCase, idOf(cfg));
verifyWarningFree(testCase, @() observe(testCase, idOf(m), idOf(ran)));
end

function testTheBuilderComparesNothingWhenTheMethodIsNotHeld(testCase)
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
m = sharedMethod(testCase, idOf(cfg));
verifyWarningFree(testCase, @() observe(testCase, idOf(m), idOf(ran), ...
    'Documents', {ran, cfg}));
end

function testTheBuilderComparesNothingForAnInlineMethod(testCase)
% an inline method ({term, parameters}) has no software edge: an interaction
% with software and only an inline method has nothing to compare
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
doc = verifyWarningFree(testCase, @() did2.build.statement('observation', ...
    did.ido.unique_id(), reg('voltage'), did2.build.valueCell('voltage', 0.01), ...
    'Method', 'whole-cell patch clamp', 'SoftwareId', idOf(ran), ...
    'TimeReferenceIds', {did.ido.unique_id()}, 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'voltage', 'Documents', {ran}));
verifyNotEmpty(testCase, idOf(doc));
end

function testTheBuilderWarnsFromTheDatabase(testCase)
db = database(testCase);
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
m = sharedMethod(testCase, idOf(cfg));
db.add({did2.document(ran), did2.document(cfg), did2.document(m)});
verifyWarning(testCase, @() observe(testCase, idOf(m), idOf(ran), 'Database', db), ...
    'did2:build:softwareDiffers');
verifyBuiltDespiteTheWarning(testCase, idOf(m), idOf(ran), 'Database', db);
end

function testTheBuilderReadsWhatItDoesNotHoldFromTheDatabase(testCase)
% the method held, the software stored
db = database(testCase);
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
m = sharedMethod(testCase, idOf(cfg));
db.add({did2.document(ran), did2.document(cfg)});
verifyWarning(testCase, @() observe(testCase, idOf(m), idOf(ran), ...
    'Documents', {m}, 'Database', db), 'did2:build:softwareDiffers');
end

function testTheBuilderIsQuietForTheSameProgramInTheDatabase(testCase)
db = database(testCase);
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'Kilosort', 'Kilosort@3.0');
m = sharedMethod(testCase, idOf(cfg));
db.add({did2.document(ran), did2.document(cfg), did2.document(m)});
verifyWarningFree(testCase, @() observe(testCase, idOf(m), idOf(ran), 'Database', db));
end

function testTheBuilderComparesNothingWhenTheDatabaseLacksTheMethod(testCase)
db = database(testCase);
ran = software(testCase, 'Kilosort', 'Kilosort@2.5');
cfg = software(testCase, 'JRCLUST', 'JRCLUST@4.0');
m = sharedMethod(testCase, idOf(cfg));
db.add({did2.document(ran), did2.document(cfg)});
doc = verifyWarningFree(testCase, @() observe(testCase, idOf(m), idOf(ran), 'Database', db));
verifyNotEmpty(testCase, idOf(doc));
end

% ===================== helpers ===============================================

function verifyBuiltDespiteTheWarning(testCase, methodId, ranId, varargin)
% a warning, never a refusal: the document is returned
w = warning('off', 'did2:build:softwareDiffers');
restore = onCleanup(@() warning(w));
doc = observe(testCase, methodId, ranId, varargin{:});
verifyNotEmpty(testCase, idOf(doc));
verifyTrue(testCase, any(strcmp({doc.depends_on.name}, 'software_id')));
end

function doc = observe(testCase, methodId, ranId, varargin)
% an observation that names shared method METHODID and ran RANID
doc = did2.build.statement('observation', did.ido.unique_id(), reg('voltage'), ...
    did2.build.valueCell('voltage', 0.01), 'MethodId', methodId, ...
    'SoftwareId', ranId, 'TimeReferenceIds', {did.ido.unique_id()}, ...
    'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage', varargin{:});
end

function m = sharedMethod(testCase, cfgId)
m = did2.build.method('whole-cell patch clamp', ...
    did2.build.parameter(reg('Threshold'), 'Value', 100), ...
    'SoftwareId', cfgId, 'SessionId', testCase.TestData.sid);
end

function db = database(testCase)
% a fresh did2.database.sqlitedb, removed after the test; needs mksqlite
assumeFalse(testCase, isempty(which('mksqlite')), ...
    'the database cases need mksqlite');
f = [tempname() '.sqlite'];
db = did2.database.sqlitedb(f);
testCase.addTeardown(@() closeAndDelete(db, f));
end

function closeAndDelete(db, f)
try
    db.close();
catch
end
if isfile(f)
    delete(f);
end
end

function [same, why] = verifyAnswer(testCase, st, m, docs, expected)
% the answer is EXPECTED, with no warning
[same, why] = verifyWarningFree(testCase, @() did2.build.checkSoftwareMatch(st, m, docs));
if isempty(expected)
    verifyEmpty(testCase, same, why);
    verifyNotEmpty(testCase, why, 'an answer of [] says why');
else
    verifyEqual(testCase, same, expected, why);
    verifyEqual(testCase, why, '');
end
end

function [st, m] = pair(testCase, ranId, cfgId)
% a shared method whose software is CFGID ('' none), and an observation that
% names it and ran RANID ('' none)
sid = testCase.TestData.sid;
m = did2.build.method('whole-cell patch clamp', ...
    did2.build.parameter(reg('Threshold'), 'Value', 100), ...
    'SoftwareId', cfgId, 'SessionId', sid);
st = did2.build.statement('observation', did.ido.unique_id(), reg('voltage'), ...
    did2.build.valueCell('voltage', 0.01), 'MethodId', idOf(m), ...
    'SoftwareId', ranId, 'TimeReferenceIds', {did.ido.unique_id()}, ...
    'SessionId', sid, 'ValueKind', 'voltage');
end

function e = software(testCase, name, lid)
node = did2.build.vocabulary('entity_type', 'software');
fields = struct('type', did2.build.term(node, 'software'), 'local_identifier', lid);
if ~isempty(name)
    fields.name = name;
end
e = did2.build.document('entity', fields, 'SessionId', testCase.TestData.sid);
end

function id = idOf(d)
id = did2.document.idOf(d);
end

function t = reg(name)
t = did2.unittest.helpers.registeredTerm(name);
end
