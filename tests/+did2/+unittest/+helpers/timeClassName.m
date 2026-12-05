function name = timeClassName()
%TIMECLASSNAME The class a migrated time is written as on the loaded schema.
%
%   NAME = did2.unittest.helpers.timeClassName() is 'time_reference': the
%   time model's class (did-schema #306, #449), which did-schema `main`
%   declares (DID-matlab #608 removed the branch for a schema without it).
%
%   For a test whose subject is a migration that writes a time, not the time
%   class itself: on the time model's schema the writers write
%   `time_reference` ([each time writer writes the new shape]) and
%   relative_time_reference / absolute_time_reference are retired (Decided by
%   Jess Haley, 2026-12-02, [old time classes retire as the new value lands]),
%   so the same test looks for the class the schema holds.
name = 'time_reference';
end
