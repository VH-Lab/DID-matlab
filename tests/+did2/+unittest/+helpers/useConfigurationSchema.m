function cache = useConfigurationSchema(testCase)
%USECONFIGURATIONSCHEMA Run the rest of a test on a schema that keeps the configuration classes.
%
%   CACHE = did2.unittest.helpers.useConfigurationSchema(TESTCASE)
%
%   The tests that call this pin the shape a schema that keeps
%   `acquisition_configuration`, `acquisition_reader`, `epoch_file_pattern`,
%   `epoch_parameter_reader`, `clock_alignment_configuration` and
%   `clock_alignment_policy` as persist classes is written in (did-schema
%   `main` today). did-schema did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-10 [DAQ setup is statements about the rig] and [clock alignment
%   setup is statements about the rigs] retire them on the flat-switch
%   branch; DID-matlab writes whichever shape the loaded schema holds
%   (did2.convert.rigsAreStated), and both shapes are tested: these tests on
%   a schema that keeps the classes, testStatedRigs on one that retires them.
%
%   When the loaded schema keeps them, nothing changes. When it retires them,
%   this switches to the nested set DID_NESTED_SCHEMA_PATH (did-schema main,
%   which the CI workflows assemble; did2.unittest.helpers.useNestedSchema),
%   with a teardown that switches back, and errors when that set retires them
%   too.
%
%   See also did2.unittest.helpers.useNestedSchema, did2.convert.rigsAreStated.

cache = did2.schema.cache.shared();
if ~did2.convert.rigsAreStated()
    return;
end
prevEnv = getenv('DID_SCHEMA_PATH');
cache = did2.unittest.helpers.useNestedSchema(testCase);
% also DID_SCHEMA_PATH, which a reset of the shared cache reads
% (did2.schema.cache.shared('-reset') then shared(): defaultSchemaPath).
% Without it, a migration that resets the cache built on the loaded set
% again (Quick run 48918144143: flat documents under this pin).
setenv('DID_SCHEMA_PATH', cache.schemaPath);
testCase.addTeardown(@() setenv('DID_SCHEMA_PATH', prevEnv));
if did2.convert.rigsAreStated()
    error('useConfigurationSchema:noConfigurationSchema', ...
        ['DID_NESTED_SCHEMA_PATH (%s) retires the configuration classes too; ' ...
         'this test needs a schema that keeps them'], cache.schemaPath);
end
end
