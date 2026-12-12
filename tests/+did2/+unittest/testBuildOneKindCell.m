function tests = testBuildOneKindCell
%TESTBUILDONEKINDCELL did2.build checks the rule one_kind_cell: a statement
%   holds exactly one kind cell, matching its value-kind superclass (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-02 [a quantity cell is named for its kind]; the rule's name is
%   Proposed (not decided)).
%
%   The rule landed in DID-matlab before did-schema declared it (siblings
%   first; did-schema #469). did-schema `main` does not declare it; the flat
%   switch (did-schema #414) declares it on `value`. For each schema
%   measured, setupOnce makes two COPIES of it:
%     'field'  `voltage` gains a second own field named `mass`, the name of
%              another value kind (a stand-in for a document holding a cell
%              of the wrong kind; a plain text field, since the rule reads
%              names, not cell shapes), and `value` declares no
%              one_kind_cell: a schema that declares it has the declaration
%              taken out, so this copy is the schema without the rule;
%     'rule'   the same `mass` field, and `value` declares one_kind_cell
%              (added, or kept where the schema already declares it), so
%              every value kind (and every statement through its kind)
%              carries it.
%   The schemas measured are the loaded one (did-schema `main`: nested, the
%   cell named `value`; or a flat kind-cell schema when the loaded one is),
%   and, when the loaded one is nested, its flat kind-cell copy
%   (did2.unittest.helpers.flatLayoutSchema, 'KindCells', true). The edits
%   are text insertions; a missing anchor is an error, never a skip.
%
%   Documents are built with 'Validate', false: the subject is checkRules,
%   which runs before validation, and the extra field is in no registry.
%   The denominator (schemas measured) is printed first.
%
%   Run with:  results = runtests('did2.unittest.testBuildOneKindCell');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 one_kind_cell tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
loaded = did2.schema.cache.shared();
sources = {loaded.schemaPath};
labels = {layoutLabel(loaded)};
if ~loaded.isFlat()
    [~, kc] = did2.unittest.helpers.flatLayoutSchema(testCase, 'KindCells', true);
    sources{end+1} = kc.schemaPath;
    labels{end+1} = layoutLabel(kc);
end
m = struct('label', {}, 'field', {}, 'rule', {});
for k = 1:numel(sources)
    m(end+1) = struct('label', labels{k}, ...
        'field', editedCopy(testCase, sources{k}, false), ...
        'rule', editedCopy(testCase, sources{k}, true)); %#ok<AGROW>
end
% editedCopy builds caches without switching the shared one; the shared
% cache is put back to the loaded schema for the other tests
did2.schema.cache.setSchemaPath(loaded.schemaPath);
testCase.TestData.measured = m;
ids = struct();
for n = {'sid', 'subject', 'timeref', 'a', 'b', 'config', 'policy'}
    ids.(n{1}) = did.ido.unique_id();
end
testCase.TestData.ids = ids;
fprintf('testBuildOneKindCell: %d schema(s) measured: %s\n', numel(m), strjoin({m.label}, ', '));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the rule ==============================================

function testTheRuleIsDeclaredOnlyInTheRuleCopy(testCase)
m = testCase.TestData.measured;
verifyNotEmpty(testCase, m, 'no schema measured');
for k = 1:numel(m)
    verifyTrue(testCase, declaresRule(m(k).rule, 'value'), [m(k).label ': rule copy']);
    verifyFalse(testCase, declaresRule(m(k).field, 'value'), [m(k).label ': field copy']);
end
end

function testOwnCellAloneIsAccepted(testCase)
m = testCase.TestData.measured;
for k = 1:numel(m)
    doc = voltage(testCase, m(k).rule, true, false, false);
    [v, ~, name] = m(k).rule.valueCellIn(doc);
    verifyNotEmpty(testCase, v, [m(k).label ': the voltage cell is read back']);
    verifyEqual(testCase, name, expectedCellName(m(k).rule, 'voltage'), m(k).label);
end
end

function testValueInBodiesWithNoCellIsAccepted(testCase)
% `external` true and no cell: not a second cell, and not the rule's question
m = testCase.TestData.measured;
for k = 1:numel(m)
    voltage(testCase, m(k).rule, false, false, true);
end
end

function testTwoKindCellsAreRefused(testCase)
m = testCase.TestData.measured;
for k = 1:numel(m)
    err = refused(testCase, @() voltage(testCase, m(k).rule, true, true, false), m(k).label);
    verifyTrue(testCase, contains(err.message, 'one_kind_cell') ...
        && contains(err.message, 'exactly one kind cell'), [m(k).label ': ' err.message]);
end
end

function testACellOfAnotherKindIsRefused(testCase)
% only `mass` on a voltage statement whose value is in bodies, so the value
% rule (value_inline_or_body) holds and one_kind_cell is the one refusing
m = testCase.TestData.measured;
for k = 1:numel(m)
    err = refused(testCase, @() voltage(testCase, m(k).rule, false, true, true), m(k).label);
    verifyTrue(testCase, contains(err.message, 'one_kind_cell') ...
        && contains(err.message, 'must match the value kind "voltage"'), [m(k).label ': ' err.message]);
end
end

function testUndeclaredRuleChecksNothing(testCase)
% active only when a class declares it: the same two documents build on the
% copy without the rule
m = testCase.TestData.measured;
for k = 1:numel(m)
    voltage(testCase, m(k).field, true, true, false);
    voltage(testCase, m(k).field, false, true, true);
end
end

function testOtherKindsAndOwnChainKindsAreAccepted(testCase)
% a term assertion (a kind the direction lists) and a clock_alignment (the
% kind `polynomial` in the class's own chain, a class with two parents)
m = testCase.TestData.measured;
ids = testCase.TestData.ids;
for k = 1:numel(m)
    c = m(k).rule;
    common = {'SessionId', ids.sid, 'CreationTimestamp', '2026-12-03T12:00:00.000Z', ...
        'SchemaCache', c, 'Validate', false};
    did2.build.statement('assertion', ids.subject, did2.build.term('NCIT:C45293', 'Species'), ...
        did2.build.term('NCBITaxon:10090', 'Mus musculus'), 'ValueKind', 'term', common{:});
    doc = did2.build.document('clock_alignment', clockAlignmentFields(c), ...
        'Edges', clockAlignmentEdges(c, ids), common{:});
    [~, ~, name] = c.valueCellIn(doc);
    verifyEqual(testCase, name, expectedCellName(c, 'polynomial'), m(k).label);
end
end

% ===================== helpers ===============================================

function f = clockAlignmentFields(c)
% a clock alignment's fields in the shape schema cache C declares: once the
% schema retires the configuration classes, coefficient entries naming their
% power and no `cost` ([a coefficient entry names its power], [field meanings
% batch 2] (3), Jess Haley, 2026-12-11); before, a matrix and a cost
rel = did2.build.term('EMPTY:0000440', 'temporally aligned with');
if did2.convert.declaresEdge('clock_alignment', 'device_alignment_id', c)
    entries = struct('variable', {did2.build.term('STATO:0000656', 'slope'), ...
        did2.build.term('STATO:0000657', 'intercept')}, 'symbol', {'', ''}, ...
        'numeric', {0.5, 1.0001}, 'unit', {[], ...   % the slope has no unit: not given
        struct('node', 'om:second-Time', 'name', 'second')}, 'power', {1, 0});   % [clock shift is in om:second-Time]
    f = struct('value', struct('coefficients', entries, 'degree', 1), 'relation', rel);
else
    f = struct('value', struct('coefficients', [0.5 1.0001], 'degree', 1), ...
        'relation', rel, 'cost', 0);
end
end

function e = clockAlignmentEdges(c, ids)
% its edges in the shape C declares: `device_alignment_id` replaces the
% configuration and policy edges ([clock alignment edge names] (1))
if did2.convert.declaresEdge('clock_alignment', 'device_alignment_id', c)
    e = struct('input_id', ids.a, 'output_id', ids.b, 'device_alignment_id', ids.config);
else
    e = struct('input_id', ids.a, 'output_id', ids.b, ...
        'clock_alignment_configuration_id', ids.config, ...
        'clock_alignment_policy_id', ids.policy);
end
end

function doc = voltage(testCase, c, withCell, withMass, external)
% a voltage observation on schema cache C: its own cell when WITHCELL, the
% stand-in `mass` field when WITHMASS, in data bodies when EXTERNAL
ids = testCase.TestData.ids;
value = [];
opts = {};
if withCell
    value = did2.build.valueCell('voltage', [0.01 0.02 0.03], 'SchemaCache', c);
    opts = {'Dimensions', did2.build.dimension('time', 3)};
end
if external
    opts = [opts, {'DataBody', true}];
end
if withMass
    opts = [opts, {'Fields', struct('mass', 'stand-in cell of another kind')}];
end
doc = did2.build.statement('observation', ids.subject, 'voltage', value, opts{:}, ...
    'TimeReferenceIds', {ids.timeref}, 'ValueKind', 'voltage', ...
    'SessionId', ids.sid, 'CreationTimestamp', '2026-12-03T12:00:00.000Z', ...
    'SchemaCache', c, 'Validate', false);
end

function err = refused(testCase, fn, label)
err = [];
try
    fn();
catch err
end
verifyNotEmpty(testCase, err, [label ': built, expected did2:build:ruleViolated']);
if isempty(err)
    err = MException('testBuildOneKindCell:notRefused', 'not refused');
    return;
end
verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', [label ': ' err.message]);
end

function name = expectedCellName(c, kind)
name = c.valueCellField(kind);
end

function tf = declaresRule(c, className)
tf = false;
s = c.getClass(className);
if ~isfield(s, 'rules') || isempty(s.rules)
    return;
end
r = s.rules;
if ~iscell(r); r = num2cell(r); end
for k = 1:numel(r)
    if isstruct(r{k}) && isfield(r{k}, 'name') && strcmp(char(r{k}.name), 'one_kind_cell')
        tf = true;
        return;
    end
end
end

function s = layoutLabel(c)
if c.isFlat()
    s = sprintf('flat (voltage cell `%s`)', c.valueCellField('voltage'));
else
    s = sprintf('nested (voltage cell `%s`)', c.valueCellField('voltage'));
end
end

function c = editedCopy(testCase, src, withRule)
% a copy of the schema set at SRC with `voltage`'s extra `mass` field and,
% when WITHRULE, `value` declaring one_kind_cell; returns its cache
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
f = onlyFile(tmp, 'voltage.json');
insertAfter(f, sprintf('\n    "fields": ['), sprintf([ ...
    '\n        {' ...
    '\n            "name": "mass",' ...
    '\n            "type": "char",' ...
    '\n            "blank_value": "",' ...
    '\n            "default_value": "",' ...
    '\n            "mustBeNonEmpty": false,' ...
    '\n            "mustBeScalar": true,' ...
    '\n            "mustNotHaveNaN": false,' ...
    '\n            "queryable": false,' ...
    '\n            "ontology": null,' ...
    '\n            "documentation": "TEST ONLY (testBuildOneKindCell): a field named for another value kind.",' ...
    '\n            "constraints": {}' ...
    '\n        },']));
valueFile = onlyFile(tmp, 'value.json');
already = declaresRuleInFile(valueFile);
if withRule && ~already
    insertAfter(valueFile, sprintf('\n    "rules": ['), sprintf([ ...
        '\n        {' ...
        '\n            "name": "one_kind_cell",' ...
        '\n            "fields": [],' ...
        '\n            "statement": "TEST ONLY (testBuildOneKindCell): exactly one kind cell per statement, matching its value-kind superclass."' ...
        '\n        },']));
elseif ~withRule && already
    removeRule(valueFile);
end
did2.schema.cache.setSchemaPath(tmp);
c = did2.schema.cache.shared();
end

function tf = declaresRuleInFile(file)
% does the class file FILE declare the rule one_kind_cell
s = jsondecode(fileread(file));
tf = false;
if ~isfield(s, 'rules') || isempty(s.rules)
    return;
end
r = s.rules;
if ~iscell(r); r = num2cell(r); end
tf = any(cellfun(@(x) isstruct(x) && isfield(x, 'name') ...
    && strcmp(char(x.name), 'one_kind_cell'), r));
end

function removeRule(file)
% take the one_kind_cell rule object out of FILE's `rules` (a text edit; the
% rule object holds no braces). Exactly one must be found: a missing anchor is
% an error, never a skip
txt = fileread(file);
pat = '\{\s*"name"\s*:\s*"one_kind_cell"[^{}]*\}';
n = numel(regexp(txt, pat, 'match'));
if n ~= 1
    error('testBuildOneKindCell:anchor', '%s: one_kind_cell rule found %d time(s)', file, n);
end
if ~isempty(regexp(txt, [',\s*' pat], 'once'))
    txt = regexprep(txt, [',\s*' pat], '', 'once');     % not the first rule
else
    txt = regexprep(txt, [pat '\s*,?'], '', 'once');    % the first (or only) rule
end
fid = fopen(file, 'w');
if fid < 0
    error('testBuildOneKindCell:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
if declaresRuleInFile(file)
    error('testBuildOneKindCell:anchor', '%s: one_kind_cell still declared after removal', file);
end
end

function f = onlyFile(root, name)
d = dir(fullfile(root, '**', name));
if numel(d) ~= 1
    error('testBuildOneKindCell:anchor', '%d file(s) named %s under %s', numel(d), name, root);
end
f = fullfile(d(1).folder, d(1).name);
end

function insertAfter(file, anchor, text)
txt = fileread(file);
at = strfind(txt, anchor);
if numel(at) ~= 1
    error('testBuildOneKindCell:anchor', '%s: anchor found %d time(s)', file, numel(at));
end
e = at + numel(anchor) - 1;
txt = [txt(1:e) text txt(e+1:end)];
fid = fopen(file, 'w');
if fid < 0
    error('testBuildOneKindCell:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
