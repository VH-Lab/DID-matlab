function tests = testStagedScope
% testStagedScope - did2.schema.stagedScope: the staged terms and staged
%   bindings validation accepts while a write is in progress ([any field can
%   take a suggested term], [a staged variable stages its binding], [bindings
%   can be staged], Jess Haley, 2026-12-21; did-schema
%   docs/plans/did_v2_go_forward_class_audit.md). Outside a write the scope
%   is empty and nothing changes; inside one, did2.schema.unitInSet accepts
%   a source unit a staged binding adds for its variable, and no other.
%
%   Run with:  results = runtests('did2.unittest.testStagedScope');

tests = functiontests(localfunctions);
end

function teardown(~)
did2.schema.stagedScope('-clear');
end

function testTheScopeIsEmptyUntilSetAndRestores(testCase)
did2.schema.stagedScope('-clear');
s = did2.schema.stagedScope();
verifyEmpty(testCase, s.labels);
verifyEmpty(testCase, s.bindings);
prev = did2.schema.stagedScope('-set', struct('labels', {{' my odd mouse '}}, 'bindings', []));
verifyEmpty(testCase, prev.labels, 'the previous scope is returned, to restore');
verifyEqual(testCase, did2.schema.stagedScope().labels, {'my odd mouse'}, 'labels are trimmed');
did2.schema.stagedScope('-set', prev);
verifyEmpty(testCase, did2.schema.stagedScope().labels);
verifyError(testCase, @() did2.schema.stagedScope('-nope'), 'did2:schema:badOption');
end

function testAStagedUnitPassesOnlyForItsVariable(testCase)
reg = struct('unit_bindings', {{struct('variable', struct('node', 'om:Time', 'name', 'time'), ...
    'source_units', {{struct('node', 'om:second-Time', 'name', 'second')}})}});
time = struct('node', 'om:Time', 'name', 'time');
frame = struct('node', 'EMPTY:0000999', 'name', 'video frame');
verifyTrue(testCase, did2.schema.unitInSet(time, struct('node', 'om:second-Time', 'name', 'second'), reg));
verifyFalse(testCase, did2.schema.unitInSet(time, frame, reg), 'outside the list, with no scope');
did2.schema.stagedScope('-set', struct('labels', {{}}, 'bindings', ...
    struct('variable', time, 'units', {{frame}})));
verifyTrue(testCase, did2.schema.unitInSet(time, frame, reg), 'a unit the staged binding adds');
other = struct('node', 'EMPTY:0000998', 'name', 'tick');
verifyFalse(testCase, did2.schema.unitInSet(time, other, reg), 'a unit no binding adds');
did2.schema.stagedScope('-clear');
verifyFalse(testCase, did2.schema.unitInSet(time, frame, reg), 'the scope cleared, refused again');
end

function testAStagedValueWidensAFixedListOnlyWhileTheScopeIsSet(testCase)
% [adding a value to a fixed list is a widening] (Jess Haley, 2026-12-21)
reg = struct('subject_statement_bindings', {{struct('variable', ...
    struct('node', 'NCIT:C178920', 'name', 'Equipment Type'), 'class', 'assertion', ...
    'value_kind', 'term', 'values', {{struct('node', 'OBI:0400169', 'name', 'microscope')}})}});
v = struct('node', 'NCIT:C178920', 'name', 'Equipment Type');
lick = struct('node', '', 'name', 'lick sensor');
verifyTrue(testCase, did2.schema.valueInSet(v, struct('node', 'OBI:0400169', 'name', 'microscope'), reg));
verifyFalse(testCase, did2.schema.valueInSet(v, lick, reg), 'outside the list, with no scope');
did2.schema.stagedScope('-set', struct('labels', {{'lick sensor'}}, 'bindings', [], 'values', {{lick}}));
verifyTrue(testCase, did2.schema.valueInSet(v, lick, reg), 'a value a staged binding adds');
verifyFalse(testCase, did2.schema.valueInSet(v, struct('node', '', 'name', 'other'), reg), ...
    'a value no binding adds');
did2.schema.stagedScope('-clear');
verifyFalse(testCase, did2.schema.valueInSet(v, lick, reg), 'the scope cleared, refused again');
end
