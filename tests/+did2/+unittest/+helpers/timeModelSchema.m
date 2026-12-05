function tmp = timeModelSchema(testCase)
%TIMEMODELSCHEMA Check that the rest of a test runs on the time model's
%   schema, and return that schema's path.
%
%   TMP = did2.unittest.helpers.timeModelSchema(TESTCASE)
%
%   did-schema `main` declares the time model (did-schema #449), and
%   DID-matlab CI reads did-schema `main`, so the loaded schema is the time
%   model's: the concrete `time_reference`, and no relative_time_reference or
%   absolute_time_reference. This asserts that, and returns the loaded schema's
%   path (TMP). Until VH-Lab/DID-matlab#608 it copied the loaded schema and
%   swapped in did-schema #449's class JSON (held under
%   tests/+did2/fixtures/time_model_449/), because `main` did not yet declare
%   the time model; that copy and its fixtures are removed.
c = did2.schema.cache.shared();
tmp = c.schemaPath;
assertTrue(testCase, c.hasTimeModel(), 'the loaded schema does not declare the time model');
assertFalse(testCase, c.hasClass('relative_time_reference'), 'the loaded schema still declares relative_time_reference');
end
