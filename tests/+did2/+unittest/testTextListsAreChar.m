function tests = testTextListsAreChar
%TESTTEXTLISTSARECHAR A list of text is built and validated the same whether
%   the schema types it `string` or `char` with mustBeScalar false.
%
%   Decided by Jess Haley, 2026-12-27 [one consistency batch] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; the 2026-12-27 v2 schema
%   review's D7; VH-Lab/DID-matlab#750, Waltham-Data-Science/did-schema#670):
%   the three fields did-schema types `string` (entity.global_identifiers,
%   ingestion_manifest.file_paths, a covariate's `text`) become `char`, as
%   every other list is its primitive with mustBeScalar false, DID-matlab
%   first (CLAUDE.md section 3 of did-schema). Before this, `char` meant one
%   row of text to the builder (private/fillField) and to the validator
%   (did2.schema.cache/validateTypeShape), so a list typed `char` was
%   refused (did2:build:typeMismatch, did2:validation:typeMismatch).
%
%   setupOnce copies the loaded schema set and, in the COPY only, retypes
%   every field declared `"type": "string"` to `"char"`. The denominator (the
%   class files and declarations retyped) is printed first. Each test builds
%   the same document on the loaded set and on the copy and requires the two
%   to be equal, and a list on the copy to validate. Once did-schema retypes
%   the fields, the copy holds no `string` and both sides are the real
%   schema.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   test-builder.yml is the first place these run.
%
%   Run with:  results = runtests('did2.unittest.testTextListsAreChar');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping text-list tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
[files, n] = retypeStringFields(tmp);
fprintf(['testTextListsAreChar: %d `string` declaration(s) retyped `char` in ' ...
    '%d class file(s) of the copy: %s\n'], n, numel(files), strjoin(files, ', '));
testCase.TestData.src = src;
testCase.TestData.tmp = tmp;
testCase.TestData.sid = did.ido.unique_id();
% one id each, so a document built on the loaded set and on the copy is equal
testCase.TestData.entityId = did.ido.unique_id();
testCase.TestData.ownerId = did.ido.unique_id();
testCase.TestData.bodyId = did.ido.unique_id();
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the copy ==============================================

function testTheCopyTypesTheListsChar(testCase)
% the premise: on the copy, global_identifiers is a `char` list
did2.schema.cache.setSchemaPath(testCase.TestData.tmp);
def = fieldDef(did2.schema.cache.shared().getClass('entity'), 'global_identifiers');
verifyEqual(testCase, char(def.type), 'char');
verifyFalse(testCase, logical(def.mustBeScalar));
end

% ===================== a top-level list: entity.global_identifiers ==========

function testAnEntitysIdentifiersBuildTheSameOnBoth(testCase)
ids = {'ORCID:0000-0002-1825-0097', 'https://lab.example.org/haley'};
a = entityOn(testCase, testCase.TestData.src, ids);
b = entityOn(testCase, testCase.TestData.tmp, ids);
verifyEqual(testCase, b, a);
verifyEqual(testCase, cellstr(b.global_identifiers), ids);
end

function testOneIdentifierBuildsTheSameOnBoth(testCase)
a = entityOn(testCase, testCase.TestData.src, {'doi:10.1234/abc'});
b = entityOn(testCase, testCase.TestData.tmp, {'doi:10.1234/abc'});
verifyEqual(testCase, b, a);
end

function testAStringArrayBuildsTheSameOnBoth(testCase)
ids = ["doi:10.1/a", "doi:10.1/b"];
a = entityOn(testCase, testCase.TestData.src, ids);
b = entityOn(testCase, testCase.TestData.tmp, ids);
verifyEqual(testCase, b, a);
end

function testAListOfTextValidatesOnTheCopyAsOnTheLoadedSet(testCase)
% the same outcome on both (the validator refused a `char` list with
% did2:validation:typeMismatch before), and on the loaded set it validates
ids = {'ORCID:0000-0002-1825-0097', 'doi:10.1234/abc'};
before = validationOutcome(testCase, testCase.TestData.src, ids);
after = validationOutcome(testCase, testCase.TestData.tmp, ids);
verifyEqual(testCase, before, '', 'the entity does not validate on the loaded set');
verifyEqual(testCase, after, before);
end

function testNumbersFailValidationOnTheCopyAsOnTheLoadedSet(testCase)
before = validationOutcome(testCase, testCase.TestData.src, [1 2]);
after = validationOutcome(testCase, testCase.TestData.tmp, [1 2]);
verifyEqual(testCase, before, 'did2:validation:typeMismatch');
verifyEqual(testCase, after, before);
end

function testNumbersAreStillRefusedOnTheCopy(testCase)
did2.schema.cache.setSchemaPath(testCase.TestData.tmp);
c = did2.schema.cache.shared();
verifyError(testCase, @() entity(testCase, [1 2], c), 'did2:build:typeMismatch');
end

% ===================== a nested list: a covariate's `text` ==================

function testATextCovariateBuildsTheSameOnBoth(testCase)
a = bodyOn(testCase, testCase.TestData.src);
b = bodyOn(testCase, testCase.TestData.tmp);
verifyEqual(testCase, b, a);
cov = did2.document.blockOf(b, 'data').covariates;
if iscell(cov); cov = cov{1}; end
verifyEqual(testCase, reshape(cellstr(cov(1).text), 1, []), {'A1', 'A2'});
end

% ===================== helpers ==============================================

function s = entityOn(testCase, schemaPath, ids)
did2.schema.cache.setSchemaPath(schemaPath);
s = entity(testCase, ids, did2.schema.cache.shared());
end

function s = entity(testCase, ids, c)
fields = struct('type', did2.build.term('', 'person'), ...
    'local_identifier', 'haley', 'name', 'J. Haley');
fields.global_identifiers = ids;
s = did2.build.document('entity', fields, 'Id', testCase.TestData.entityId, ...
    'SessionId', testCase.TestData.sid, ...
    'CreationTimestamp', '2026-12-28T00:00:00.000Z', 'SchemaCache', c, 'Validate', false);
if isa(s, 'did2.document'); s = s.toStruct(); end
end

function id = validationOutcome(testCase, schemaPath, ids)
% '' when the entity holding IDS validates on SCHEMAPATH, else the error id.
% The document is built with the builder's type check bypassed for IDS (the
% field is set after building), so the validator's own check is measured.
did2.schema.cache.setSchemaPath(schemaPath);
c = did2.schema.cache.shared();
s = entity(testCase, {'doi:10.1234/placeholder'}, c);
s.global_identifiers = ids;
id = '';
try
    c.validateDocument(s);
catch err
    id = err.identifier;
end
end

function b = bodyOn(testCase, schemaPath)
did2.schema.cache.setSchemaPath(schemaPath);
reg = @(n) did2.unittest.helpers.registeredTerm(n);
dims = did2.build.list(did2.build.dimension(reg('Channel'), 2));
covs = did2.build.list(did2.build.covariate(reg('Channel'), 0, 'Text', {'A1', 'A2'}));
b = did2.build.sampledBody(testCase.TestData.ownerId, dims, 'Covariates', covs, ...
    'ByteOrder', 'little', 'Id', testCase.TestData.bodyId, ...
    'SessionId', testCase.TestData.sid, ...
    'CreationTimestamp', '2026-12-28T00:00:00.000Z', 'Validate', false);
if isa(b, 'did2.document'); b = b.toStruct(); end
end

function d = fieldDef(cls, name)
d = [];
f = cls.fields;
if isstruct(f); f = num2cell(f); end
for k = 1:numel(f)
    if strcmp(char(f{k}.name), name)
        d = f{k};
        return;
    end
end
error('testTextListsAreChar:anchor', 'the class declares no `%s`.', name);
end

function [edited, n] = retypeStringFields(root)
% retype every `"type": "string"` declaration in the class files of the copy
% at ROOT `char`, as text (a jsondecode / jsonencode round trip would change
% what is tested); EDITED names the files changed, N the declarations
edited = {};
n = 0;
files = did2.schema.cache.classFilesIn(root);
names = files.keys();
for k = 1:numel(names)
    file = files(names{k});
    txt = fileread(file);
    hits = numel(regexp(txt, '"type":\s*"string"', 'match'));
    if hits == 0
        continue;
    end
    txt = regexprep(txt, '"type":(\s*)"string"', '"type":$1"char"');
    fid = fopen(file, 'w');
    if fid < 0
        error('testTextListsAreChar:write', 'cannot write %s', file);
    end
    fwrite(fid, txt);
    fclose(fid);
    edited{end+1} = names{k}; %#ok<AGROW>
    n = n + hits;
end
end
