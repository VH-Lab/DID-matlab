function cache = useConfigurationSchema(testCase)
%USECONFIGURATIONSCHEMA Run the rest of a test on a schema that keeps the configuration classes.
%
%   CACHE = did2.unittest.helpers.useConfigurationSchema(TESTCASE)
%
%   The tests that call this pin the shape a schema that keeps
%   `acquisition_configuration`, `acquisition_reader`, `epoch_file_pattern`,
%   `epoch_parameter_reader`, `clock_alignment_configuration` and
%   `clock_alignment_policy` as persist classes is written in. did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-10 [DAQ setup is
%   statements about the rig] and [clock alignment setup is statements about
%   the rigs] retire them (did-schema `main` holds them in retiring/);
%   DID-matlab writes whichever shape the loaded schema holds
%   (did2.convert.rigsAreStated), and both shapes are tested: these tests on
%   a schema that keeps the classes, testStatedRigs on one that retires them.
%
%   When the loaded schema keeps them, nothing changes. When it retires them,
%   the loaded set is copied to a temporary folder (did2.schema.cache.copySchemaSet)
%   and, in the COPY only, those classes are taken off the `retired` list of
%   class_disposition_meta.json; the copy becomes the shared schema (and
%   DID_SCHEMA_PATH, which a reset of the shared cache reads), with
%   teardowns that switch back and delete the copy. The classes are the
%   loaded ones, so the documents are flat, as every v2 document is
%   ([no nested v2; layout switch is temporary], Jess Haley, 2026-12-01).
%   Until 2026-12-12 this loaded a nested schema set (DID_NESTED_SCHEMA_PATH,
%   did-schema's last nested main), removed with the nested-v2 code. A copy
%   that still retires them is an error, never a skip.
%
%   See also did2.convert.rigsAreStated, did2.schema.retiredIndex.

cache = did2.schema.cache.shared();
if ~did2.convert.rigsAreStated()
    return;
end
keep = {'acquisition_configuration', 'acquisition_reader', 'epoch_file_pattern', ...
    'epoch_parameter_reader', 'clock_alignment_configuration', 'clock_alignment_policy'};
src = cache.schemaPath;
prevEnv = getenv('DID_SCHEMA_PATH');
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
file = fullfile(tmp, 'class_disposition_meta.json');
if ~isfile(file)
    error('useConfigurationSchema:noDisposition', ...
        'the copied schema set has no class_disposition_meta.json (%s)', file);
end
meta = jsondecode(fileread(file));
rows = meta.retired;
if isstruct(rows)
    rows = num2cell(rows);
end
names = cellfun(@(r) char(r.class_name), rows, 'UniformOutput', false);
meta.retired = rows(~ismember(names, keep));
if isempty(meta.retired)
    meta.retired = {};
end
fid = fopen(file, 'w');
if fid < 0
    error('useConfigurationSchema:write', 'cannot write %s', file);
end
fwrite(fid, jsonencode(meta));
fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
% also DID_SCHEMA_PATH, which a reset of the shared cache reads
% (did2.schema.cache.shared('-reset') then shared(): defaultSchemaPath).
% Without it, a migration that resets the cache built on the loaded set
% again (Quick run 48918144143).
setenv('DID_SCHEMA_PATH', tmp);
testCase.addTeardown(@() setenv('DID_SCHEMA_PATH', prevEnv));
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
cache = did2.schema.cache.shared();
if did2.convert.rigsAreStated()
    error('useConfigurationSchema:noConfigurationSchema', ...
        'the copy at %s still retires the configuration classes', tmp);
end
end
