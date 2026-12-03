function assumeTimeModel(testCase, todaysCoverage)
%ASSUMETIMEMODEL Filter a test of the time model's shape on today's schema.
%   did2.unittest.helpers.assumeTimeModel(TESTCASE, TODAYSCOVERAGE) marks the
%   test FILTERED (MATLAB's assumption, never a silent pass) when the loaded
%   did-schema does not declare the time model (did-schema #306;
%   did2.convert.timeModel). TODAYSCOVERAGE names the test that checks the same
%   behaviour in today's shape, and is printed in the filter's diagnostic.
%   The test covers: did-schema with the time model (#449 and later).
%
%   See also did2.unittest.helpers.assumeTodaysTimeShape.
arguments
    testCase
    todaysCoverage (1,:) char
end
assumeTrue(testCase, did2.convert.timeModel(), sprintf(['time model only: the ' ...
    'loaded did-schema declares today''s time classes; %s'], todaysCoverage));
end
