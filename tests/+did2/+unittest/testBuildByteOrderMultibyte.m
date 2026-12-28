function tests = testBuildByteOrderMultibyte
%TESTBUILDBYTEORDERMULTIBYTE The rule byte_order_multibyte lands in
%   DID-matlab before did-schema declares it on sampled_body (siblings first).
%
%   Decided by Jess Haley, 2026-12-27 [one consistency batch] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; the 2026-12-27 v2 schema
%   review's D10; VH-Lab/DID-matlab#750, Waltham-Data-Science/did-schema#670):
%   did-schema sampled_body.json says `byte_order` is "REQUIRED in practice
%   whenever `data_type` is multi-byte" in prose only; the fix is the rule
%   `byte_order_multibyte`.
%
%   Two halves:
%     * checkRules KNOWS the rule: a schema whose sampled_body declares it
%       builds a body instead of raising did2:build:unknownRule. Nothing is
%       checked per body, because the element type is the OWNER's
%       `data_type` and a sampled_body never repeats it (value.json).
%     * did2.build.checkByteOrderMultibyte(OWNER, BODIES) checks the pair: a
%       sampled_body owned by an owner of a multi-byte `data_type` with no
%       `byte_order` is refused (did2:build:ruleViolated, naming the rule),
%       unless the run's migration report lists `byte_order` as a gap of that
%       body ([an unstated byte order is a gap], Decided by Jess Haley,
%       2026-12-28: "the rule accepts a listed gap (no assumed 'little')");
%       a body of one-byte data that gives a `byte_order` is refused once the
%       schema declares the rule (the builder's choice of 2026-12-28, with
%       VH-Lab/DID-matlab#750), counted and not refused before.
%
%   setupOnce copies the loaded schema set and, in the COPY only, adds the
%   rule to sampled_body's `rules` unless the class already declares it (the
%   pattern of testBuildSlotAndOwnerRules). Once did-schema declares it, the
%   copy is left as it is and the same tests run on the real class.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   test-builder.yml is the first place these run.
%
%   Run with:  results = runtests('did2.unittest.testBuildByteOrderMultibyte');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping byte_order_multibyte tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
declareRule(tmp, 'sampled_body', 'byte_order_multibyte');
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== checkRules knows the rule ============================

function testTheCopyDeclaresTheRule(testCase)
% the premise of the next test: the class under test does declare it
rules = did2.schema.cache.shared().getClass('sampled_body').rules;
if isstruct(rules); rules = num2cell(rules); end
names = cellfun(@(r) char(r.name), rules, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(names, 'byte_order_multibyte')), strjoin(names, ', '));
end

function testABodyBuildsWhenItsClassDeclaresTheRule(testCase)
% without the rule in checkRules this raised did2:build:unknownRule
b = body(testCase, newId(), '');
verifyEqual(testCase, char(b.document_class.class_name), 'sampled_body');
b = body(testCase, newId(), 'little');
verifyEqual(testCase, did2.document.blockOf(b, 'sampled_body').byte_order, 'little');
end

% ===================== the owner and its bodies =============================

function testAMultiByteBodyWithNoByteOrderIsRefused(testCase)
o = owner('float64');
verifyRule(testCase, @() did2.build.checkByteOrderMultibyte(o, ...
    {body(testCase, o.id, '')}));
end

function testEveryMultiByteTypeIsChecked(testCase)
for t = {'uint16', 'uint32', 'uint64', 'int16', 'int32', 'int64', ...
        'float16', 'float32', 'float64', 'complex64', 'complex128'}
    o = owner(t{1});
    verifyRule(testCase, @() did2.build.checkByteOrderMultibyte(o, ...
        {body(testCase, o.id, '')}));
end
end

function testAMultiByteBodyWithAByteOrderPasses(testCase)
for order = {'little', 'big'}
    o = owner('int16');
    did2.build.checkByteOrderMultibyte(o, {body(testCase, o.id, order{1})});
end
end

function testASingleByteBodyNeedsNoByteOrder(testCase)
for t = {'uint8', 'int8', 'bool', 'utf8'}
    o = owner(t{1});
    r = did2.build.checkByteOrderMultibyte(o, {body(testCase, o.id, '')});
    verifyEqual(testCase, r.bodies_inspected, 1, t{1});
    verifyEqual(testCase, r.single_byte_none, 1, t{1});
end
end

% ===================== an unstated byte order is a gap ======================

function testAMultiByteBodyWhoseGapIsListedPasses(testCase)
% [an unstated byte order is a gap]: the source never states it, so the body
% leaves it out and the run's migration report lists it; no 'little' assumed
beginRun(testCase);
for t = {'uint16', 'float64', 'complex128'}
    o = owner(t{1});
    b = gapBody(testCase, o.id);
    verifyTrue(testCase, ~isfield(b, 'byte_order') || isempty(b.byte_order), ...
        'no byte order is written for the gap');
    r = did2.build.checkByteOrderMultibyte(o, {b});
    verifyEqual(testCase, r.bodies_inspected, 1, t{1});
    verifyEqual(testCase, r.gap_listed, 1, t{1});
    verifyEqual(testCase, r.stated, 0, t{1});
end
end

function testAGapListedForAnotherBodyDoesNotExcuseThisOne(testCase)
% the gap is the body's own: one listed under another document's id is not
beginRun(testCase);
o = owner('float32');
listed = gapBody(testCase, o.id);
verifyRule(testCase, @() did2.build.checkByteOrderMultibyte(o, ...
    {listed, body(testCase, o.id, '')}));
end

function testAGapForAnotherFieldDoesNotExcuseTheByteOrder(testCase)
beginRun(testCase);
o = owner('int32');
b = body(testCase, o.id, '');
did2.convert.migrationReport('gap', char(did2.document.idOf(b)), 'sampled_body', ...
    'datum_order', 'a gap for another field');
verifyRule(testCase, @() did2.build.checkByteOrderMultibyte(o, {b}));
end

function testTheRefusalNamesTheGapRoute(testCase)
o = owner('float64');
try
    did2.build.checkByteOrderMultibyte(o, {body(testCase, o.id, '')});
    verifyFail(testCase, 'no error');
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated');
    verifySubstring(testCase, err.message, 'gap');
    verifySubstring(testCase, err.message, 'float64');
end
end

function testAStatedByteOrderIsNeverAGap(testCase)
% a body that gives its byte order AND lists it as a gap says something
% false: did2.build.document refuses the gap (did2:build:badGap)
beginRun(testCase);
o = owner('float64');
verifyError(testCase, @() did2.build.sampledBody(o.id, oneDim(), 'ByteOrder', 'little', ...
    'Gaps', struct('field', did2.build.gapPath('sampled_body.byte_order', 'sampled_body'), ...
        'reason', 'unstated'), ...
    'SessionId', testCase.TestData.sid, 'Validate', false), 'did2:build:badGap');
end

% ===================== the one-byte half ====================================

function testAOneByteBodyWithAByteOrderIsRefusedWhenTheRuleIsDeclared(testCase)
% the copy declares the rule: a byte order on one-byte data is "meaningless,
% and left empty" (sampled_body.json), so giving one is refused
for t = {'uint8', 'int8', 'bool', 'utf8'}
    o = owner(t{1});
    try
        did2.build.checkByteOrderMultibyte(o, {body(testCase, o.id, 'little')});
        verifyFail(testCase, sprintf('%s: no error', t{1}));
    catch err
        verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', err.message);
        verifySubstring(testCase, err.message, 'byte_order_multibyte');
        verifySubstring(testCase, err.message, 'one byte');
    end
end
end

function testAOneByteBodyWithAByteOrderIsCountedWhenTheRuleIsNotDeclared(testCase)
% before the schema declares the rule (siblings first) the one-byte half is
% counted, never refused: a schema whose sampled_body declares no rules
undeclared = struct('classChain', @(c) {c}, ...
    'getClass', @(c) struct('rules', {{}}));
o = owner('uint8');
r = did2.build.checkByteOrderMultibyte(o, {body(testCase, o.id, 'big')}, ...
    'SchemaCache', undeclared);
verifyFalse(testCase, r.rule_declared);
verifyEqual(testCase, r.bodies_inspected, 1);
verifyEqual(testCase, {r.outcomes.outcome}, {'single_byte_stated'});
% ... and the multi-byte half is refused all the same: it is the rule's
% decided half, which the migrators' gaps already meet
o = owner('uint16');
verifyRule(testCase, @() did2.build.checkByteOrderMultibyte(o, ...
    {body(testCase, o.id, '')}, 'SchemaCache', undeclared));
end

function testTheReportGivesItsDenominatorFirst(testCase)
beginRun(testCase);
o = owner('float32');
other = owner('float32');
r = did2.build.checkByteOrderMultibyte(o, {body(testCase, o.id, 'big'), ...
    gapBody(testCase, o.id), body(testCase, other.id, '')});
names = fieldnames(r);
verifyEqual(testCase, names{1}, 'bodies_inspected');
verifyEqual(testCase, r.bodies_inspected, 2, 'another owner''s body is not inspected');
verifyEqual(testCase, [r.stated, r.gap_listed, r.single_byte_none, r.not_checked], [1 1 0 0]);
verifyEqual(testCase, numel(r.outcomes), 2);
end

function testTheRunCountsReadTheNotes(testCase)
% did2.convert.byteOrderCounts: the bodies checked first, then each outcome
did2.convert.reportNote('reset');
testCase.addTeardown(@() did2.convert.reportNote('reset'));
for d = {'stated', 'gap_listed', 'gap_listed', 'single_byte_none'}
    did2.convert.reportNote('byte_order', 'imageStack', newId(), d{1});
end
n = did2.convert.reportNote('collect');
c = did2.convert.byteOrderCounts(n.byte_order);
names = fieldnames(c);
verifyEqual(testCase, names{1}, 'bodies_checked');
verifyEqual(testCase, c.bodies_checked, 4);
verifyEqual(testCase, [c.stated, c.gap_listed, c.single_byte_none, c.single_byte_stated, ...
    c.not_checked, c.no_detail, c.unread], [1 2 1 0 0 0 0]);
end

function testAnUnknownDataTypeIsCountedNotChecked(testCase)
o = owner('');
r = did2.build.checkByteOrderMultibyte(o, {body(testCase, o.id, '')});
verifyEqual(testCase, r.bodies_inspected, 1);
verifyEqual(testCase, r.not_checked, 1);
end

function testAnOwnerWithNoDataTypeIsNotThisRulesQuestion(testCase)
o = owner('');
did2.build.checkByteOrderMultibyte(o, {body(testCase, o.id, '')});
verifyTrue(testCase, true);
end

function testOnlyTheOwnersBodiesAreRead(testCase)
o = owner('float32');
other = body(testCase, newId(), '');   % another owner's body, no byte order
mine = body(testCase, o.id, 'little');
did2.build.checkByteOrderMultibyte(o, {other, mine});
% one of the owner's own bodies with no byte order, beside a good one, fails
verifyRule(testCase, @() did2.build.checkByteOrderMultibyte(o, ...
    {mine, body(testCase, o.id, '')}));
end

function testADocumentObjectIsRead(testCase)
o = owner('float64');
verifyRule(testCase, @() did2.build.checkByteOrderMultibyte(o, ...
    {did2.document(body(testCase, o.id, ''))}));
end

% ===================== helpers ==============================================

function id = newId()
id = did.ido.unique_id();
end

function o = owner(dataType)
% a flat owner document: only what the check reads (its id and `data_type`)
o = struct('id', newId(), ...
    'document_class', struct('class_name', 'observation', 'class_version', '1.0.0', ...
        'superclasses', {{}}), ...
    'data_type', dataType);
end

function dims = oneDim()
dims = did2.build.list(did2.build.dimension( ...
    did2.unittest.helpers.registeredTerm('time'), 100));
end

function b = body(testCase, ownerId, byteOrder)
b = did2.build.sampledBody(ownerId, oneDim(), 'ByteOrder', byteOrder, ...
    'SessionId', testCase.TestData.sid, 'Validate', false);
end

function b = gapBody(testCase, ownerId)
% a body with no byte order, listed as a gap of the body in the run's report
b = did2.build.sampledBody(ownerId, oneDim(), ...
    'Gaps', struct('field', did2.build.gapPath('sampled_body.byte_order', 'sampled_body'), ...
        'reason', 'the source does not state its byte order'), ...
    'SessionId', testCase.TestData.sid, 'Validate', false);
end

function beginRun(testCase)
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
end

function verifyRule(testCase, fn)
try
    fn();
    verifyFail(testCase, 'no error; wanted did2:build:ruleViolated for byte_order_multibyte');
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', err.message);
    verifySubstring(testCase, err.message, 'byte_order_multibyte');
end
end

% ---- the schema copy --------------------------------------------------------

function declareRule(root, className, ruleName)
% add RULENAME to the `rules` of CLASSNAME's file in the schema copy at ROOT,
% unless the class declares it already. Inserted as text: a jsondecode /
% jsonencode round trip would change what is tested.
file = fullfile(root, [className '.json']);
if ~isfile(file)
    error('testBuildByteOrderMultibyte:anchor', 'the schema copy has no %s.json.', className);
end
txt = fileread(file);
s = jsondecode(txt);
if isfield(s, 'rules') && ~isempty(s.rules)
    items = s.rules;
    if isstruct(items); items = num2cell(items); end
    if any(cellfun(@(r) isstruct(r) && isfield(r, 'name') && strcmp(r.name, ruleName), items))
        return;
    end
end
item = sprintf(['{"name": "%s", "fields": ["byte_order"], ' ...
    '"statement": "declared for testBuildByteOrderMultibyte"}'], ruleName);
[~, e] = regexp(txt, '\n    "rules":\s*\[', 'once');
if isempty(e)
    [~, e] = regexp(txt, '^\s*\{', 'once');
    if isempty(e)
        error('testBuildByteOrderMultibyte:anchor', '%s does not start with "{".', file);
    end
    txt = [txt(1:e) newline '    "rules": [' item '],' txt(e+1:end)];
else
    rest = txt(e+1:end);
    if isempty(regexp(rest, '^\s*\]', 'once'))
        item = [item ', '];
    end
    txt = [txt(1:e) item rest];
end
fid = fopen(file, 'w');
if fid < 0
    error('testBuildByteOrderMultibyte:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
