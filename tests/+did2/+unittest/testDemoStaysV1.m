function tests = testDemoStaysV1
%TESTDEMOSTAYSV1 A v1 demo document is carried whole as v1 where V2 has no `demo`.
%
%   Decided by Jess Haley, 2026-12-10 [demo stays v1] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): a v1 `demo` (`demoNDI`)
%   document is carried whole as v1 in every V2 session, NDI's example
%   calculator keeps reading and writing it as v1, and the V2 `demo` class
%   retires. The demo migrators (+migrators_j/demo_ndi.m, demo_ndi_mock.m)
%   ask the loaded schema (private/jDemoCarried): with no buildable `demo`
%   they return the source unchanged, citing carry-207 (demoNDI) or carry-208
%   (demoNDIMock); with one (did-schema `main` until it retires the class)
%   they fold as before (testMigratorsJDemoFold).
%
%   The carry tests run on a copy of the loaded schema with `demo.json`
%   deleted (did2.unittest.helpers.demoRetiredSchema), so they run in every
%   CI run, whichever did-schema ref it reads. testTheLoadedSchemaDecides runs
%   on the loaded schema and checks the branch it selects.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function setup(testCase)
did2.unittest.helpers.installSchemaPath(testCase, ...
    'skipping the [demo stays v1] carry test');
end


function testDemoNdiIsCarriedWholeWhereDemoIsRetired(testCase)
did2.unittest.helpers.demoRetiredSchema(testCase);
v1 = demoNdiV1(5);
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
assertEqual(testCase, numel(out.migrated), 1, ...
    'the demoNDI document did not come out; every assertion below would be vacuous');
verifyTrue(testCase, carried, 'not carried as the untouched v1 source');
verifyTrue(testCase, startsWith(notes, '[carry-207] not_modelled: '), notes);
s = out.migrated{1}.toStruct();
verifyEqual(testCase, char(s.document_class.class_name), 'demoNDI');
verifyEqual(testCase, s.demoNDI.value, 5);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'demoNDI carried', {});
end

function testDemoNdiMockIsCarriedWholeWhereDemoIsRetired(testCase)
% ndi.calc.example.simple writes demoNDIMock (IS-A demoNDI): it is carried
% the same way, with its `mock` block, the self-test marker, untouched.
did2.unittest.helpers.demoRetiredSchema(testCase);
v1 = demoNdiMockV1(10, 1);
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
assertEqual(testCase, numel(out.migrated), 1, ...
    'the demoNDIMock document did not come out; every assertion below would be vacuous');
verifyTrue(testCase, carried, 'not carried as the untouched v1 source');
verifyTrue(testCase, startsWith(notes, '[carry-208] not_modelled: '), notes);
s = out.migrated{1}.toStruct();
verifyEqual(testCase, char(s.document_class.class_name), 'demoNDIMock');
verifyEqual(testCase, s.demoNDI.value, 10);
verifyEqual(testCase, s.mock.ismock, 1);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'demoNDIMock carried', {});
end

function testAFieldOutsideTheTemplateStillCitesCarry100(testCase)
% the raw read runs first: a field outside NDI's template is the malformed
% row's (carry-100), not the demo row's
did2.unittest.helpers.demoRetiredSchema(testCase);
v1 = demoNdiV1(5);
v1.demoNDI.somethingNew = 'x';
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
verifyTrue(testCase, carried);
verifyTrue(testCase, contains(notes, '[carry-100]') && contains(notes, 'demoNDI.somethingNew'), notes);
verifyFalse(testCase, contains(notes, '[carry-207]'), notes);
end

function testCarriedDemoDocumentsValidate(testCase)
did2.unittest.helpers.demoRetiredSchema(testCase);
for v1 = {demoNdiV1(5), demoNdiMockV1(10, 1)}
    out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
    verifyEmpty(testCase, out.quarantine, v1{1}.document_class.class_name);
    assertEqual(testCase, numel(out.migrated), 1, v1{1}.document_class.class_name);
    verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), 'did_v1');
end
end

function testTheLoadedSchemaDecides(testCase)
% on the loaded schema: a buildable V2 `demo` folds, none carries
for v1 = {demoNdiV1(5), demoNdiMockV1(10, 1)}
    [carried, notes, out] = did2.unittest.helpers.carryNote(v1);
    label = v1{1}.document_class.class_name;
    verifyEmpty(testCase, out.quarantine, label);
    assertEqual(testCase, numel(out.migrated), 1, label);
    if did2.unittest.helpers.demoIsV2()
        verifyFalse(testCase, carried, label);
        verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), 'demo', label);
        verifyFalse(testCase, contains(notes, '[carry-207]') || contains(notes, '[carry-208]'), notes);
    else
        verifyTrue(testCase, carried, label);
        verifyTrue(testCase, contains(notes, '[carry-207]') || contains(notes, '[carry-208]'), notes);
    end
end
end


% fixtures as testRawV1RoundTripDemo builds them: NDI's own document shape
% (did2.unittest.helpers.ndiDocument), through JSON, so the carried body can be
% compared with its source exactly
function d = demoNdiV1(value)
d = did2.unittest.helpers.ndiDocument('demoNDI', 'Id', '41268b6f5c6a3d4e_8e0000000000020b');
d.demoNDI = struct('value', value);
d = jsondecode(jsonencode(d));
end

function d = demoNdiMockV1(value, ismock)
d = did2.unittest.helpers.ndiDocument('demoNDIMock', 'Id', '41268b6f5c6a3d4e_8e0000000000020a');
d.demoNDI = struct('value', value);
if isfield(d, 'mock')
    d.mock.ismock = ismock;
else
    d.mock = struct('ismock', ismock);
end
d.files = struct('file_list', {{'filename1.ext'}}, 'file_info', struct('name', 'filename1.ext', ...
    'locations', struct('delete_original', 1, 'uid', '41268b6f5c6a3d4e_8e000000000002f1', ...
    'location', '/tmp/test1_dummy.txt', 'parameters', '', 'location_type', 'file', 'ingest', 1)));
d = jsondecode(jsonencode(d));
end
