function demoRetiredSchema(testCase)
%DEMORETIREDSCHEMA Run the rest of a test on a copy of the loaded schema
%   that holds no V2 `demo` class.
%
%   did2.unittest.helpers.demoRetiredSchema(TESTCASE)
%
%   Decided by Jess Haley, 2026-12-10 [demo stays v1] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): the V2 `demo` class
%   retires and a v1 demoNDI / demoNDIMock document is carried whole as v1.
%   DID-matlab carries it whenever the loaded schema holds no buildable
%   `demo` (+migrators_j/private/jDemoCarried), and DID-matlab CI reads
%   did-schema `main`, which holds `demo` until did-schema retires it. So
%   that the carry is exercised in every CI run, this copies the loaded
%   schema to a temporary folder, deletes `demo.json` there (a copy that
%   has none is left as it is), points the schema cache at the copy, and
%   registers the teardowns that point it back and delete the copy. As
%   did2.unittest.helpers.acquisitionConfigurationSchema does for a rename.

src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
files = dir(fullfile(tmp, '**', 'demo.json'));
for k = 1:numel(files)
    delete(fullfile(files(k).folder, files(k).name));
end
did2.schema.cache.setSchemaPath(tmp);
% (added after the rmdir, so it runs before it)
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
assertFalse(testCase, did2.unittest.helpers.demoIsV2(), ...
    'the copy still holds a buildable V2 `demo` class');
end
