function assumeTodaysTimeShape(testCase, replacement)
%ASSUMETODAYSTIMESHAPE Run the rest of a test only on today's time shape.
%
%   did2.unittest.helpers.assumeTodaysTimeShape(TESTCASE, REPLACEMENT) filters
%   the test, through MATLAB's assumption mechanism (so the run reports it as
%   filtered, never as a pass), when the loaded schema declares the time
%   model (did2.convert.timeModel; did-schema #306, #449). For a test whose
%   SUBJECT is retired on that schema: relative_time_reference /
%   absolute_time_reference and what only they carried (a clock term on the
%   time, `referent_id`, a family of several times keyed by clock and
%   referent), retired by Jess Haley's decisions of 2026-11-30 and
%   2026-12-02 [old time classes retire as the new value lands], [time
%   readings have no clock term], [an interaction has one time], [a directed
%   relation has one time], [times are linked from the time, not the epoch].
%   REPLACEMENT names the test(s) that check the time model's shape of the
%   same behaviour; it is part of the filter's message.
assumeFalse(testCase, did2.convert.timeModel(), sprintf( ...
    ['today''s time shape only: the loaded schema declares the time model, which ' ...
     'retires this test''s subject ([old time classes retire as the new value lands] ' ...
     'and the time-model decisions of 2026-11-30 to 2026-12-02); the new shape is ' ...
     'checked by %s'], replacement));
end
