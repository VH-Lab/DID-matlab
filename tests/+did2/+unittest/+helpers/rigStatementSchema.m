function rigStatementSchema(testCase)
%RIGSTATEMENTSCHEMA Point the shared schema cache at a copy without the four configuration classes.
%
%   did2.unittest.helpers.rigStatementSchema(TESTCASE) copies the schema set
%   in use (did2.schema.cache.copySchemaSet, flat) to a temporary folder,
%   deletes acquisition_configuration (or acquisition_system),
%   acquisition_reader, epoch_file_pattern and epoch_parameter_reader from it,
%   and installs it until TESTCASE tears down. On that copy
%   did2.convert.rigStatementShape() is true: the shape of [DAQ setup is
%   statements about the rig] (Decided by Jess Haley, 2026-12-10; did-schema
%   #414) that did-schema has not built yet. The copy holds none of the new
%   terms or relation bindings, so tests on it run with 'Validate', false.
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
for c = {'acquisition_configuration', 'acquisition_system', 'acquisition_reader', ...
        'epoch_file_pattern', 'epoch_parameter_reader'}
    f = fullfile(tmp, [c{1} '.json']);
    if isfile(f)
        delete(f);
    end
end
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
assertTrue(testCase, did2.convert.rigStatementShape(), ...
    'the copy still offers a configuration class');
end
