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

% ===================== helpers ===============================================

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
