function tests = testBuildRulesReadFlat
%TESTBUILDRULESREADFLAT did2.build's rule checks read the flat document it
%   writes, not its in-memory class blocks (Waltham-Data-Science/did-schema#569;
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-15 [no nested v2 governs stored documents]: in-memory
%   working shapes may stay nested "until a cleanup issue rewrites them flat:
%   DID-matlab's did2.build rule checks (checkRules.m, blockView.m,
%   timeReading.m)").
%
%   The tests check that
%     - the three private files and did2.build.document's call read no class
%       block: no "in-memory working shape" marker is left in them, and
%       checkRules is handed the flattened document;
%     - a rule still refuses a flat document that breaks it, for a rule that
%       reads a field only some classes declare (a standalone `method`'s
%       `parameters`, read by its class chain) and one that reads the renamed
%       value cell (one_kind_cell, through ruleView);
%     - a time handed to did2.build.checkTimeOrigins is read at its top level
%       (timeReading): a flat time with a relative reading counted from an
%       epoch is refused, and with its clock's owner named it is not.
%
%   Run with:  results = runtests('did2.unittest.testBuildRulesReadFlat');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 flat rule-check tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the source ============================================

function testTheRuleFilesReadNoClassBlocks(testCase)
here = fileparts(which('did2.build.document'));
verifyNotEmpty(testCase, here, 'did2.build.document is not on the path');
files = {fullfile(here, 'private', 'checkRules.m'), ...
    fullfile(here, 'private', 'blockView.m'), ...
    fullfile(here, 'private', 'timeReading.m'), ...
    fullfile(here, 'document.m')};
fprintf('testTheRuleFilesReadNoClassBlocks: %d file(s) read\n', numel(files));
for k = 1:numel(files)
    verifyTrue(testCase, isfile(files{k}), ['missing: ' files{k}]);
    txt = fileread(files{k});
    verifyFalse(testCase, contains(txt, 'in-memory working shape'), ...
        [files{k} ': still marks an in-memory working shape']);
    verifyFalse(testCase, contains(txt, 'doc.(blocks{'), ...
        [files{k} ': still indexes a class block']);
end
doc = fileread(files{4});
verifyTrue(testCase, contains(doc, 'checkRules(cache, className, ruleView(doc, cellName), chain, doc);'), ...
    'did2.build.document hands checkRules the flat document');
end

% ===================== the rules on the flat document =========================

function testAStandaloneMethodsRepeatedSettingIsRefused(testCase)
% parameter_variable_once on a standalone `method`: its `parameters` are read
% because its chain holds `method`
sid = testCase.TestData.sid;
% 'Validate', false: the subject is the rule check, and the hand-named
% settings have no registered node
ok = did2.build.method('x', did2.build.list( ...
    did2.build.parameter('gain', 'Value', 1), did2.build.parameter('offset', 'Value', 2)), ...
    'SessionId', sid, 'Validate', false);
verifyFalse(testCase, isfield(ok, 'method'), 'a flat method document has no `method` block');
verifyTrue(testCase, isfield(ok, 'parameters'), 'a flat method document holds `parameters`');
err = refused(@() did2.build.method('x', did2.build.list( ...
    did2.build.parameter('gain', 'Value', 1), did2.build.parameter('gain', 'Value', 2)), ...
    'SessionId', sid, 'Validate', false));
verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', err.message);
verifyTrue(testCase, contains(err.message, 'parameter_variable_once'), err.message);
end

function testAStatementsOwnCellIsOneKindCell(testCase)
% one_kind_cell reads the flat document's top-level cells; a voltage
% observation holding its own cell builds where a class declares the rule
c = did2.schema.cache.shared();
sid = testCase.TestData.sid;
obs = did2.build.statement('observation', did.ido.unique_id(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'TimeReferenceIds', {did.ido.unique_id()}, ...
    'ValueKind', 'voltage', 'SessionId', sid, 'Validate', false);
[~, ~, name] = c.valueCellIn(obs);
verifyNotEmpty(testCase, name, 'the observation holds a value cell');
verifyTrue(testCase, isfield(obs, name), ['the cell `' name '` is at the top level']);
end

% ===================== checkTimeOrigins reads the flat time ===================

function testAFlatTimeIsReadAtItsTopLevel(testCase)
sid = testCase.TestData.sid;
epoch = did2.build.document('entity', struct('type', did2.build.term( ...
    did2.build.vocabulary('entity_type', 'epoch'), 'epoch'), 'local_identifier', 't00001'), ...
    'SessionId', sid);
edge = struct('name', 'origin_id', 'document_id', did2.document.idOf(epoch));
value = struct('start', struct('seconds', 1.5));
flat = struct('id', 'time_flat', 'document_class', struct('class_name', 'time_reference'), ...
    'depends_on', edge, 'value', value);
verifyError(testCase, @() did2.build.checkTimeOrigins(flat, {epoch}), ...
    'did2:build:ruleViolated');
owned = flat;
owned.depends_on = [edge, struct('name', 'clock_owner_id', 'document_id', did.ido.unique_id())];
did2.build.checkTimeOrigins(owned, {epoch});   % the owner is named: no error
end

% ===================== helpers ===============================================

function err = refused(fn)
err = MException('testBuildRulesReadFlat:notRefused', 'built; expected a refusal');
try
    fn();
catch err
end
end
