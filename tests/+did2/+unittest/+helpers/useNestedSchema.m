function nested = useNestedSchema(testCase)
%USENESTEDSCHEMA Make the shared schema cache a NESTED schema set for the
%   length of a test class, whichever schema the run loaded.
%
%   NESTED = did2.unittest.helpers.useNestedSchema(TESTCASE) returns the
%   shared cache (did2.schema.cache.shared) when the loaded schema set is
%   nested, unchanged. When it says `"layout": "flat"` (did-schema #469, the
%   switch), it makes the nested set at DID_NESTED_SCHEMA_PATH the shared
%   schema (did2.schema.cache.setSchemaPath) and returns its cache; a
%   teardown registered on TESTCASE puts the loaded set back.
%
%   For the tests whose premise is a nested schema beside a flat copy of it
%   (testBuildFlatLayoutReadBoth, testBuildFlatLayoutWriters,
%   testBuildKindCells, testConvertReadsBothLayouts): they compare the nested layout with the flat one,
%   so on a flat run they load the nested set they need instead of being
%   filtered. The CI workflows assemble did-schema `main` (nested until the
%   switch, step 8 of did-schema #414) into DID_NESTED_SCHEMA_PATH. With the
%   loaded set flat and no nested set at that path (unset, missing, or itself
%   flat), this is an ERROR naming what is missing, never a skip.
%
%   See also did2.unittest.helpers.flatLayoutSchema, did2.schema.cache/isFlat.
loaded = did2.schema.cache.shared();
if ~loaded.isFlat()
    nested = loaded;
    return;
end
p = getenv('DID_NESTED_SCHEMA_PATH');
if isempty(p) || ~isfolder(p)
    error('useNestedSchema:noNestedSchema', ...
        ['the loaded schema set (%s) is flat, and this test needs a nested one: ' ...
         'set DID_NESTED_SCHEMA_PATH to an assembled nested schema set (the CI ' ...
         'workflows assemble did-schema main there); it is "%s"'], loaded.schemaPath, p);
end
src = loaded.schemaPath;
did2.schema.cache.setSchemaPath(p);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
nested = did2.schema.cache.shared();
if nested.isFlat()
    error('useNestedSchema:notNested', ...
        'DID_NESTED_SCHEMA_PATH (%s) is a flat schema set too; this test needs a nested one', p);
end
end
