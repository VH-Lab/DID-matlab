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
%       `byte_order` is refused (did2:build:ruleViolated, naming the rule).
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
    did2.build.checkByteOrderMultibyte(o, {body(testCase, o.id, '')});
end
verifyTrue(testCase, true);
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

function b = body(testCase, ownerId, byteOrder)
dims = did2.build.list(did2.build.dimension( ...
    did2.unittest.helpers.registeredTerm('time'), 100));
b = did2.build.sampledBody(ownerId, dims, 'ByteOrder', byteOrder, ...
    'SessionId', testCase.TestData.sid, 'Validate', false);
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
