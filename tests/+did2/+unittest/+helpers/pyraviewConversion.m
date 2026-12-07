function pyraviewConversion(testCase, on)
%PYRAVIEWCONVERSION Set the pyraview conversion switch for one test (or one
%   test file, when called from setupOnce), and restore it afterwards.
%
%   did2.unittest.helpers.pyraviewConversion(TESTCASE) turns the switch ON:
%   +migrators_j/pyraview.m converts a pyraview (the observation, its level
%   bodies, the anchor and the filter method) instead of carrying it whole as
%   v1. did2.unittest.helpers.pyraviewConversion(TESTCASE, false) turns it OFF
%   (unset), as in a normal run.
%
%   Decided by Jess Haley, 2026-12-07 [pyraview conversion kept behind a
%   switch] (did-schema did_v2_go_forward_class_audit.md): the conversion is
%   kept behind a switch that is OFF in normal runs ([pyraview carried until a
%   dataset has its recording], carry-198), and the tests that cover the
%   conversion turn it on so it keeps working. The switch is the environment
%   variable DID_CONVERT_PYRAVIEW (+migrators_j/private/jPyraviewConversionOn).
%   The prior value is restored by a teardown registered on TESTCASE.

if nargin < 2
    on = true;
end
name = 'DID_CONVERT_PYRAVIEW';
prev = getenv(name);
testCase.addTeardown(@() setenv(name, prev));
if on
    setenv(name, '1');
else
    setenv(name, '');
end
end
