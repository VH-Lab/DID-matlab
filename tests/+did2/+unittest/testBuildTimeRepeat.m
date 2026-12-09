function tests = testBuildTimeRepeat
%TESTBUILDTIMEREPEAT The 'Repeat' option of did2.build.timeReference.
%
%   [repeat is a schema field and a build option] (Decided by Jess Haley,
%   2026-12-02, did-schema did_v2_go_forward_class_audit.md; DID-matlab #484
%   W3): on the DID side `repeat` is a did-schema field on the time and a
%   did2.build option only; no migrator writes it (v1 holds no repeat). The
%   field ([repeat on a time], 2026-11-09): count, period (start to start) and
%   gap (end to next start), at least one of period and gap; a repeat needs a
%   start; with both, period = (end - start) + gap.
%   did-schema `main` declares the time model (DID-matlab #608 removed the
%   branch for a schema without it).
tests = functiontests(localfunctions);
end

function testARepeatIsWrittenOnTheTime(testCase)
t = repeated(struct('count', 10, 'period', 5));
if isa(t, 'did2.document'); t = t.toStruct(); end
verifyEqual(testCase, did2.document.blockOf(t, 'time_reference').repeat.count, 10);
verifyEqual(testCase, did2.document.blockOf(t, 'time_reference').repeat.period.seconds, 5);
verifyFalse(testCase, isfield(did2.document.blockOf(t, 'time_reference').repeat, 'gap'));
t = repeated(struct('period', 5, 'gap', 3));   % the time is 0..2 s
if isa(t, 'did2.document'); t = t.toStruct(); end
verifyEqual(testCase, did2.document.blockOf(t, 'time_reference').repeat.gap.seconds, 3);
end

function testARepeatIsChecked(testCase)
verifyError(testCase, @() repeated(struct('count', 3)), 'did2:build:ruleViolated');
verifyError(testCase, @() repeated(struct('period', 6, 'gap', 3)), 'did2:build:ruleViolated');
verifyError(testCase, @() repeated(struct('period', 5, 'count', 0)), 'did2:build:badOption');
verifyError(testCase, @() repeated(struct('period', 5, 'every', 2)), 'did2:build:badOption');
verifyError(testCase, @() did2.build.timeReference('Frame', did.ido.unique_id(), ...
    'OriginRelation', did2.convert.originRelation(), 'Repeat', struct('period', 5), ...
    'SessionId', did.ido.unique_id(), 'Validate', false), 'did2:build:ruleViolated');
end

function t = repeated(rep)
% a 0..2 s time of an epoch, repeated by REP
t = did2.build.timeReference('Frame', did.ido.unique_id(), ...
    'StartSeconds', 0, 'EndSeconds', 2, 'OriginRelation', did2.convert.originRelation(), ...
    'Repeat', rep, 'SessionId', did.ido.unique_id(), 'Validate', false);
end
