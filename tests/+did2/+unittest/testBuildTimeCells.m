function tests = testBuildTimeCells
%TESTBUILDTIMECELLS Each end of a time is a `time` or a `datetime` cell.
%
%   Decided by Jess Haley, 2026-12-03 [a time's start and end are time or
%   datetime cells] (did-schema did_v2_go_forward_class_audit.md; declared on
%   did-schema #449 at 0e44ba95, branch claude/time-cells): a time's
%   value.start and value.end are each a `time` cell (seconds, source_unit,
%   source_numeric, approximate, tolerance {minus, plus}) or a `datetime`
%   cell (datetime, zone, source_value, approximate, tolerance), declared as
%   a choice of the two leaves ([a field may be typed as one of two value
%   leaves], DID-matlab #591).
%
%   did2.build.timeReference (through did2.build.timeValue) gains the per-end
%   options 'StartApproximate' / 'EndApproximate', 'StartTolerance' /
%   'EndTolerance', 'StartSourceValue' / 'EndSourceValue',
%   'StartSourceUnit' / 'EndSourceUnit' and 'StartSourceNumeric' /
%   'EndSourceNumeric', and writes each only where the loaded schema declares
%   that slot (did2.build.timeSlots); an option for a slot it does not
%   declare is refused (did2:build:undeclaredTimeSlot), never dropped.
%   The use case: NDI's Haley import (NDI-matlab #1358,
%   ndi.setup.V2.utcReference) writes hand-written times good to +/- 60 s and
%   keeps the source's own non-ISO text.
%
%   The builder job fails on a filtered test, so no test here is filtered:
%   each checks what the loaded schema declares (did-schema `main` declares
%   the time model; DID-matlab #608 removed the branch for a schema without
%   it). On a time-model schema whose ends are the bare
%   {seconds, datetime, zone} only those are listed and the per-end options
%   are refused; on the time-cells schema they are written. The
%   interaction's inline time is checked the same way, and once in a schema
%   copy whose inline ends are given the leaf choice, so the inline path is
%   shown writing them wherever a schema declares them.
%
%   Run with:  results = runtests('did2.unittest.testBuildTimeCells');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build time-cell tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== which slots the schema declares =======================

function testTimeSlotsFollowTheLoadedSchema(testCase)
shape = endShape();
s = did2.build.timeSlots('seconds');
d = did2.build.timeSlots('datetime');
switch shape
    case 'plain'
        verifyEqual(testCase, sort(s), sort({'seconds', 'datetime', 'zone'}));
        verifyEqual(testCase, sort(d), sort({'seconds', 'datetime', 'zone'}));
    case 'cells'
        % [a value carries its statistics] (Jess Haley, 2026-12-27): once
        % did-schema declares `aggregate` and `statistics` on the `time`
        % cell (Waltham-Data-Science/did-schema#663), an end that is a time
        % cell declares them too; the set is exact in either state
        timeCell = {'seconds', 'source_unit', 'source_numeric', 'approximate', 'tolerance'};
        verifyTrue(testCase, isequal(sort(s), sort(timeCell)) ...
            || isequal(sort(s), sort([timeCell, {'aggregate', 'statistics'}])), ...
            ['a seconds end is a `time` cell; got ' strjoin(s, ', ')]);
        % [three renames finished] (Jess Haley, 2026-12-28): the source text
        % is `source_value` before the rename and `source_text` after; the
        % set is exact under either
        verifyTrue(testCase, isequal(sort(d), ...
            sort({'datetime', 'zone', 'source_value', 'approximate', 'tolerance'})) ...
            || isequal(sort(d), ...
            sort({'datetime', 'zone', 'source_text', 'approximate', 'tolerance'})), ...
            ['a date-time end is a `datetime` cell; got ' strjoin(d, ', ')]);
end
verifyEqual(testCase, did2.build.timeSlots('datetime', 'End', 'end'), d, ...
    'the end declares what the start does');
end

% ===================== the Haley use case ====================================

function testAHandWrittenTimeKeepsItsBoundAndItsText(testCase)
% NDI-matlab #1358: a time written by hand to the minute, good to +/- 60 s,
% with the source's own text, which is not ISO 8601
sid = testCase.TestData.sid;
build = @() did2.build.timeReference('StartDatetime', '2019-05-02T14:30', ...
    'StartTolerance', [60 60], 'StartSourceValue', '5/2/19 2:30pm', ...
    'EndDatetime', '2019-05-02T15:10', 'EndTolerance', [60 60], ...
    'EndSourceValue', '5/2/19 3:10pm', 'SessionId', sid);
switch endShape()
    case 'plain'
        verifyError(testCase, build, 'did2:build:undeclaredTimeSlot');
    case 'cells'
        t = build();
        v = did2.document.blockOf(t, 'time_reference').value;
        verifyEqual(testCase, v.start.datetime, '2019-05-02T14:30', 'written as the source had it');
        verifyEqual(testCase, v.start.tolerance, struct('minus', 60, 'plus', 60));
        verifyTrue(testCase, v.start.approximate, 'a non-zero bound sets approximate');
        verifyEqual(testCase, did2.schema.slotOf(v.start, 'datetime', 'source_value'), '5/2/19 2:30pm');
        verifyEqual(testCase, v.end.tolerance, struct('minus', 60, 'plus', 60));
        verifyEqual(testCase, did2.schema.slotOf(v.end, 'datetime', 'source_value'), '5/2/19 3:10pm');
        verifyTrue(testCase, v.end.approximate);
end
end

function testAnExplicitApproximateIsKept(testCase)
sid = testCase.TestData.sid;
build = @() did2.build.timeReference('StartDatetime', '2019-05-02T14:30:00Z', ...
    'StartTolerance', [0 59], 'StartApproximate', false, 'SessionId', sid);
switch endShape()
    case 'plain'
        verifyError(testCase, build, 'did2:build:undeclaredTimeSlot');
    case 'cells'
        v = did2.document.blockOf(build(), 'time_reference').value;
        verifyFalse(testCase, v.start.approximate, 'an explicit Approximate is kept');
        verifyEqual(testCase, v.start.tolerance, struct('minus', 0, 'plus', 59));
end
end

function testASecondsEndKeepsItsSourceRecord(testCase)
sid = testCase.TestData.sid;
minute = did2.build.term('om:minute-Time', 'minute');
build = @() did2.build.timeReference('Frame', did.ido.unique_id(), ...
    'StartSeconds', 90, 'StartSourceUnit', minute, 'StartSourceNumeric', 1.5, ...
    'EndSeconds', 120, 'EndApproximate', true, ...
    'OriginRelation', did2.convert.originRelation(), 'SessionId', sid);
switch endShape()
    case 'plain'
        verifyError(testCase, build, 'did2:build:undeclaredTimeSlot');
    case 'cells'
        v = did2.document.blockOf(build(), 'time_reference').value;
        verifyEqual(testCase, v.start.seconds, 90);
        verifyEqual(testCase, v.start.source_unit, minute);
        verifyEqual(testCase, v.start.source_numeric, 1.5);
        verifyEqual(testCase, v.end.seconds, 120);
        verifyTrue(testCase, v.end.approximate);
end
end

% ===================== nothing new asked: nothing new written ================

function testWithNoPerEndOptionTheValueIsAsBefore(testCase)
% did2.build.timeValue reads no schema when no per-end option is given, so
% this holds on every schema
verifyEqual(testCase, did2.build.timeValue('StartSeconds', 0, 'EndSeconds', 2), ...
    struct('start', struct('seconds', 0), 'end', struct('seconds', 2)));
verifyEqual(testCase, did2.build.timeValue('StartDatetime', '2024-03-01T09:00', ...
    'Zone', 'America/New_York'), ...
    struct('start', struct('datetime', '2024-03-01T09:00', 'zone', 'America/New_York')));
verifyEqual(testCase, did2.build.timeValue(), struct());
end

% ===================== refused, on every schema ==============================

function testASlotOfTheOtherReadingIsRefused(testCase)
% checked before the schema is asked, so on every schema
verifyError(testCase, @() did2.build.timeValue('StartSeconds', 1, ...
    'StartSourceValue', 'one second'), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.timeValue('StartDatetime', '2024-03-01', ...
    'StartSourceNumeric', 1), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.timeValue('StartDatetime', '2024-03-01', ...
    'StartSourceUnit', did2.build.term('om:second-Time', 'second')), 'did2:build:ruleViolated');
end

function testAnOptionForAnEndWithNoReadingIsRefused(testCase)
verifyError(testCase, @() did2.build.timeValue('StartSeconds', 1, ...
    'EndTolerance', [1 1]), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.timeValue('StartApproximate', true), ...
    'did2:build:ruleViolated');
end

function testTheReadingRulesStillHold(testCase)
verifyError(testCase, @() did2.build.timeValue('StartSeconds', 1, ...
    'StartDatetime', '2024-03-01'), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.timeValue('EndSeconds', 1), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.timeValue('StartSeconds', 1, 'Zone', 'UTC'), ...
    'did2:build:ruleViolated');
end

function testASlotTheSchemaLacksIsRefusedNotDropped(testCase)
build = @() did2.build.timeValue('StartDatetime', '2024-03-01T09:00', ...
    'StartTolerance', [60 60]);
if any(strcmp(did2.build.timeSlots('datetime'), 'tolerance'))
    v = build();
    verifyEqual(testCase, v.start.tolerance, struct('minus', 60, 'plus', 60));
else
    verifyError(testCase, build, 'did2:build:undeclaredTimeSlot');
end
end

function testABadToleranceIsRefused(testCase)
if ~any(strcmp(did2.build.timeSlots('seconds'), 'tolerance'))
    % refused as undeclared before its numbers are read
    verifyError(testCase, @() did2.build.timeValue('StartSeconds', 1, ...
        'StartTolerance', [-1 1]), 'did2:build:undeclaredTimeSlot');
    return;
end
verifyError(testCase, @() did2.build.timeValue('StartSeconds', 1, ...
    'StartTolerance', [-1 1]), 'did2:build:badTolerance');
verifyError(testCase, @() did2.build.timeValue('StartSeconds', 1, ...
    'StartTolerance', 60), 'did2:build:badTolerance');
end

% ===================== the interaction's inline time =========================

function testTheInlineTimeWritesWhatTheInteractionDeclares(testCase)
declared = did2.build.timeSlots('datetime', 'For', 'interaction');
build = @() did2.build.timeValue('StartDatetime', '2019-05-02T14:30', ...
    'StartTolerance', [60 60], 'StartSourceValue', '5/2/19 2:30pm', 'For', 'interaction');
if all(ismember({'tolerance', 'approximate'}, declared)) ...
        && any(ismember({'source_value', 'source_text'}, declared))
    v = build();
    verifyEqual(testCase, v.start.tolerance, struct('minus', 60, 'plus', 60));
    verifyEqual(testCase, did2.schema.slotOf(v.start, 'datetime', 'source_value'), '5/2/19 2:30pm');
    verifyTrue(testCase, isfield(v.start, did2.schema.slotName('datetime', 'source_value', declared)), ...
        'the source text is written under the name the schema declares');
else
    verifyError(testCase, build, 'did2:build:undeclaredTimeSlot');
end
end

function testTheInlineTimeWritesTheCellsWhereTheyAreDeclared(testCase)
% A schema copy whose interaction's inline value.start / value.end are the
% choice of the `time` and `datetime` leaves (as time_reference's are on the
% time-cells schema): the inline path writes the slots and an observation
% carries them. Needs both leaves and the inline time; on a schema without
% them (did-schema `main`) the copy cannot be made, and the inline path is
% shown refusing instead.
cache = did2.schema.cache.shared();
if ~(cache.hasClass('time') && cache.hasClass('datetime') && inlineTimeDeclared(cache))
    verifyError(testCase, @() did2.build.timeValue('StartSeconds', 1, ...
        'StartTolerance', [1 1], 'For', 'interaction'), 'did2:build:undeclaredTimeSlot');
    return;
end
src = cache.schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
giveInlineEndsTheLeafChoice(classFileIn(tmp, 'interaction'));
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
inl = did2.build.timeSlots('datetime', 'For', 'interaction');
verifyTrue(testCase, isequal(sort(inl), ...
    sort({'datetime', 'zone', 'source_value', 'approximate', 'tolerance'})) ...
    || isequal(sort(inl), ...
    sort({'datetime', 'zone', 'source_text', 'approximate', 'tolerance'})), strjoin(inl, ', '));
v = did2.build.timeValue('StartDatetime', '2019-05-02T14:30', ...
    'StartTolerance', [60 60], 'StartSourceValue', '5/2/19 2:30pm', 'For', 'interaction');
obs = did2.build.statement('observation', did.ido.unique_id(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'voltage', 'Validate', false, ...
    'Fields', struct('time_reference', struct('value', v)));
p = obs;
if isa(p, 'did2.document'); p = p.documentProperties; end
if isfield(p, 'interaction'); p = p.interaction; end
s = p.time_reference.value.start;
verifyEqual(testCase, s.datetime, '2019-05-02T14:30');
verifyEqual(testCase, s.tolerance, struct('minus', 60, 'plus', 60));
verifyEqual(testCase, did2.schema.slotOf(s, 'datetime', 'source_value'), '5/2/19 2:30pm');
verifyTrue(testCase, s.approximate);
end

% ===================== helpers ===============================================

function shape = endShape()
% what the loaded schema declares on time_reference's value.start, read from
% the class file itself (not through the code under test): 'plain' (a
% structure of {seconds, datetime, zone}) or 'cells' (the
% choice of the `time` and `datetime` leaves)
cache = did2.schema.cache.shared();
raw = jsondecode(fileread(classFileIn(cache.schemaPath, 'time_reference')));
value = subField(raw.fields, 'value');
start = subField(value.fields, 'start');
if iscell(start.type) || (isstring(start.type) && numel(start.type) > 1)
    shape = 'cells';
else
    shape = 'plain';
end
end

function tf = inlineTimeDeclared(cache)
tf = false;
if ~cache.hasClass('interaction'); return; end
raw = jsondecode(fileread(classFileIn(cache.schemaPath, 'interaction')));
try
    tr = subField(raw.fields, 'time_reference');
    value = subField(tr.fields, 'value');
    subField(value.fields, 'start');
    tf = true;
catch
end
end

function giveInlineEndsTheLeafChoice(file)
raw = jsondecode(fileread(file));
fields = asCell(raw.fields);
t = findIn(fields, 'time_reference');
tr = fields{t};
trFields = asCell(tr.fields);
v = findIn(trFields, 'value');
val = trFields{v};
ends = asCell(val.fields);
for e = 1:numel(ends)
    if any(strcmp(ends{e}.name, {'start', 'end'}))
        ends{e}.type = {'time'; 'datetime'};
        ends{e}.blank_value = struct();
        if isfield(ends{e}, 'default_value'); ends{e}.default_value = struct(); end
        % (did-schema #449 from 7f3991ef already types the inline ends as
        % the choice, with no `fields` of their own)
        if isfield(ends{e}, 'fields'); ends{e} = rmfield(ends{e}, 'fields'); end
    end
end
val.fields = ends;
trFields{v} = val;
tr.fields = trFields;
fields{t} = tr;
raw.fields = fields;
fid = fopen(file, 'w');
fwrite(fid, jsonencode(raw, 'PrettyPrint', true));
fclose(fid);
end

function file = classFileIn(folder, className)
% the one class file of CLASSNAME under FOLDER, at any depth
hits = dir(fullfile(folder, '**', [className '.json']));
if numel(hits) ~= 1
    error('did2:test:classFile', '%d files named %s.json under %s', numel(hits), className, folder);
end
file = fullfile(hits(1).folder, hits(1).name);
end

function f = subField(list, name)
list = asCell(list);
f = list{findIn(list, name)};
end

function k = findIn(list, name)
k = find(cellfun(@(x) isstruct(x) && isfield(x, 'name') && strcmp(char(x.name), name), list), 1);
if isempty(k)
    error('did2:test:noField', 'no field "%s"', name);
end
end

function c = asCell(x)
if iscell(x)
    c = reshape(x, 1, []);
elseif isstruct(x)
    c = num2cell(reshape(x, 1, []));
else
    c = {};
end
end
