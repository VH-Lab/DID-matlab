function tests = testBuildTimeRules
%TESTBUILDTIMERULES did2.build checks the eight time-model rules (Decided by
%   Jess Haley, 2026-11-30 [time combinations refused by rule], and
%   2026-12-02 [an interaction has a time], did-schema
%   did_v2_go_forward_class_audit.md; design in did-schema #306):
%
%     absolute_reading_no_origin    a date reading with an `origin_id`
%     relative_reading_owner        a relative reading from an epoch or device
%                                   with no `clock_owner_id` (needs the origin:
%                                   did2.build.checkTimeOrigins)
%     reading_one_epoch_frame       a reading on a frame of several epochs
%     reading_end_not_before_start  `value.end` before `value.start`
%                                   (end == start is allowed: ends are
%                                   inclusive, [interval ends are inclusive])
%     origin_acyclic                an `origin_id` chain that loops
%     time_shared_or_inline         a `time_reference_id` AND an inline
%                                   `time_reference` on one interaction
%     assertion_no_time             a time on an assertion
%     interaction_has_time          an interaction with neither a shared nor
%                                   an inline time
%     origin_relation_with_frame_or_origin
%                                   a time with a frame or an origin and no
%                                   `origin_relation`, or one with neither and
%                                   an `origin_relation` (2026-12-02 [a bare
%                                   date-time has no frame and no origin
%                                   relation]); on a second probe class,
%                                   `origin_relation_probe`, so the first
%                                   probe's tests are unchanged
%
%   The rules land in DID-matlab before did-schema declares them (siblings
%   first), so no loaded schema declares them yet. setupOnce therefore copies
%   the loaded schema set and, in the COPY only, (1) adds a test class
%   `time_rule_probe` (a stand-in for the coming `time_reference` class:
%   `value` ({start, end}, [time fields are value start and end], Jess
%   Haley, 2026-12-01), `frame_id` (multiple), `origin_id`,
%   `clock_owner_id`) that
%   declares five of the rules, (2) gives `interaction` an inline
%   `time_reference`, makes its `time_reference_id` optional (a time is
%   shared or inline) and declares time_shared_or_inline,
%   reading_end_not_before_start and interaction_has_time, and (3) gives
%   `assertion` the edge and the inline field and declares assertion_no_time
%   (unless it already does), so that a time can reach an assertion for the
%   rule to refuse. The edits are text insertions, and a missing anchor is
%   an error, never a skip.
%
%   Once did-schema declares the time model (step 2 of #306), `interaction`
%   already has the inline `time_reference`, the optional edge and those
%   three rules. Step (2) then checks that the loaded class declares them
%   and leaves the file as it is; a class that has the inline field but not
%   the rules is an error, never a skip.
%
%   A date cell carries `datetime` (ISO 8601, optional named `zone`: [a date
%   reading is an ISO date-time, zone only when known], 2026-12-01); a
%   relative cell carries `seconds`. testBuildTimeModelReadBoth checks the same
%   rules on the real class names, in a schema copy where `time_reference`
%   gains the new fields.
%
%   Documents are built with 'Validate', false: the subject is checkRules,
%   which runs before validation, and the probe class is in no registry.
%
%   Run with:  results = runtests('did2.unittest.testBuildTimeRules');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build time-rule tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
% the probes descend from the schema's root class, `base`, or `document`
% once did-schema switches layout (did2.schema.cache/rootClassName)
root = did2.schema.cache.shared().rootClassName();
writeText(fullfile(tmp, 'time_rule_probe.json'), probeClassJson(root));
writeText(fullfile(tmp, 'origin_relation_probe.json'), originRelationProbeJson(root));
editInteraction(fullfile(tmp, 'interaction.json'));
editAssertion(fullfile(tmp, 'assertion.json'), root);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== absolute_reading_no_origin ===========================

function testADateReadingWithNoOriginBuilds(testCase)
doc = probe(testCase, reading(dateCell('2021-11-16T10:00:00Z'), dateCell('2021-11-16T11:00:00Z')), ...
    {'frame_id', newId()});
verifyEqual(testCase, did2.document.blockOf(doc, 'time_rule_probe').value.start.datetime, '2021-11-16T10:00:00Z');
end

function testADateReadingWithAnOriginIsRefused(testCase)
verifyRule(testCase, @() probe(testCase, reading(dateCell('2021-11-16T10:00:00Z'), []), ...
    {'frame_id', newId(); 'origin_id', newId()}), 'absolute_reading_no_origin');
end

function testASecondsReadingWithAnOriginBuilds(testCase)
o = newId();
doc = probe(testCase, reading(secs(1.5), secs(2.5)), {'frame_id', newId(); 'origin_id', o});
verifyEqual(testCase, edge(doc, 'origin_id'), {o});
end

% ===================== relative_reading_owner ===============================

function testARelativeReadingFromAnEpochWithItsOwnerPasses(testCase)
ep = entity(testCase, 'epoch');
dev = entity(testCase, 'device');
t = probe(testCase, reading(secs(0), secs(930.34795)), ...
    {'frame_id', did2.document.idOf(ep); 'origin_id', did2.document.idOf(ep); 'clock_owner_id', did2.document.idOf(dev)});
did2.build.checkTimeOrigins(t, {ep, dev});   % no error
end

function testARelativeReadingFromAnEpochWithNoOwnerIsRefused(testCase)
ep = entity(testCase, 'epoch');
t = probe(testCase, reading(secs(0), secs(10)), {'frame_id', did2.document.idOf(ep); 'origin_id', did2.document.idOf(ep)});
verifyRule(testCase, @() did2.build.checkTimeOrigins(t, {ep}), 'relative_reading_owner');
end

function testARelativeReadingFromADeviceWithNoOwnerIsRefused(testCase)
ep = entity(testCase, 'epoch');
dev = entity(testCase, 'device');
t = probe(testCase, reading(secs(5), []), {'frame_id', did2.document.idOf(ep); 'origin_id', did2.document.idOf(dev)});
verifyRule(testCase, @() did2.build.checkTimeOrigins(t, {ep, dev}), 'relative_reading_owner');
end

function testTheOriginDefaultsToTheFrame(testCase)
% no origin_id: the reading counts from its one frame, here an epoch
ep = entity(testCase, 'epoch');
t = probe(testCase, reading(secs(0), secs(10)), {'frame_id', did2.document.idOf(ep)});
verifyRule(testCase, @() did2.build.checkTimeOrigins(t, {ep}), 'relative_reading_owner');
end

function testARelativeReadingFromASessionNeedsNoOwner(testCase)
ses = entity(testCase, 'session');
t = probe(testCase, reading(secs(12), secs(14)), {'frame_id', did2.document.idOf(ses)});
did2.build.checkTimeOrigins(t, {ses});   % no error
end

function testAnOriginNotGivenIsRefusedNotPassed(testCase)
% a check that cannot see the origin has not checked it
t = probe(testCase, reading(secs(0), secs(10)), {'frame_id', newId(); 'origin_id', newId()});
try
    did2.build.checkTimeOrigins(t, {});
    verifyFail(testCase, 'no error; wanted did2:build:ruleViolated for an origin not given');
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated');
    verifySubstring(testCase, err.message, 'not among the documents given');
end
end

% ===================== reading_one_epoch_frame ==============================

function testAReadingOnOneEpochBuilds(testCase)
doc = probe(testCase, reading(secs(0), secs(10)), {'frame_id', newId()});
verifyEqual(testCase, numel(edge(doc, 'frame_id')), 1);
end

function testAReadingOnSeveralEpochsIsRefused(testCase)
verifyRule(testCase, @() probe(testCase, reading(secs(0), secs(10)), ...
    {'frame_id', {newId(), newId()}}), 'reading_one_epoch_frame');
end

function testATimeWithNoReadingMaySpanSeveralEpochs(testCase)
% a fact across several epochs (a wiring) has a frame and no reading
doc = probe(testCase, [], {'frame_id', {newId(), newId(), newId()}});
verifyEqual(testCase, numel(edge(doc, 'frame_id')), 3);
end

function testAReadingOnAGroupOfEpochsIsRefused(testCase)
grp = entity(testCase, 'group');
t = probe(testCase, reading(secs(0), secs(10)), {'frame_id', did2.document.idOf(grp)});
verifyRule(testCase, @() did2.build.checkTimeOrigins(t, {grp}), 'reading_one_epoch_frame');
noReading = probe(testCase, [], {'frame_id', did2.document.idOf(grp)});
did2.build.checkTimeOrigins(noReading, {grp});   % no error
end

% ===================== reading_end_not_before_start =========================

function testAnEndEqualToItsStartBuilds(testCase)
% [interval ends are inclusive]: an end is the last instant covered
doc = probe(testCase, reading(secs(3.25), secs(3.25)), {'frame_id', newId()});
verifyEqual(testCase, did2.document.blockOf(doc, 'time_rule_probe').value.end.seconds, 3.25);
doc = probe(testCase, reading(dateCell('2021-11-16T10:00:00.500Z'), dateCell('2021-11-16T10:00:00.500Z')), ...
    {'frame_id', newId()});
verifyEqual(testCase, did2.document.blockOf(doc, 'time_rule_probe').value.end.datetime, '2021-11-16T10:00:00.500Z');
end

function testAnEndAfterItsStartBuilds(testCase)
probe(testCase, reading(secs(0), secs(930.34795)), {'frame_id', newId()});
probe(testCase, reading(dateCell('2021-11-16T10:00:00Z'), dateCell('2021-11-16T23:59:59Z')), {'frame_id', newId()});
end

function testAnEndBeforeItsStartIsRefused(testCase)
verifyRule(testCase, @() probe(testCase, reading(secs(10), secs(9.999)), ...
    {'frame_id', newId()}), 'reading_end_not_before_start');
verifyRule(testCase, @() probe(testCase, ...
    reading(dateCell('2021-11-16T10:00:00Z'), dateCell('2021-11-16T09:59:59Z')), ...
    {'frame_id', newId()}), 'reading_end_not_before_start');
verifyRule(testCase, @() probe(testCase, ...
    reading(dateCell('2021-11-16T10:00:00Z'), dateCell('2021-11-15', 'UTC')), ...
    {'frame_id', newId()}), 'reading_end_not_before_start');
end

function testADateEndCoversItsLastUnit(testCase)
% "a date's last day at its precision": an end of 2021-11-16 covers the whole
% day, so it is not before a start at 10:00 that day (both in UTC: a date with
% no zone is local time and is not compared with an instant)
probe(testCase, reading(dateCell('2021-11-16T10:00:00Z'), dateCell('2021-11-16', 'UTC')), {'frame_id', newId()});
probe(testCase, reading(dateCell('2021-11-16T10:00:00Z'), dateCell('2021-11', 'UTC')), {'frame_id', newId()});
% and a stated precision widens the end the same way
probe(testCase, reading(dateCell('2021-11-16T10:00:00Z'), ...
    struct('datetime', '2021-11-16T00:00:00Z', 'precision', 'day')), {'frame_id', newId()});
end

function testALocalDateReadingWithAnOriginIsRefused(testCase)
% a date with no zone is local wall-clock time on its frame's clock; it still
% counts from no other document
verifyRule(testCase, @() probe(testCase, reading(dateCell('2021-11-16T10:00:00.000000'), []), ...
    {'frame_id', newId(); 'origin_id', newId()}), 'absolute_reading_no_origin');
end

function testLocalDatesAreComparedOnTheirOwnClock(testCase)
% two readings without a zone are on one wall clock: compared as written
probe(testCase, reading(dateCell('2021-07-23T16:28:23.000000'), ...
    dateCell('2021-07-23T16:29:49.000000')), {'frame_id', newId()});
verifyRule(testCase, @() probe(testCase, reading(dateCell('2021-07-23T16:28:23.000000'), ...
    dateCell('2021-07-23T16:28:22.999999')), {'frame_id', newId()}), ...
    'reading_end_not_before_start');
end

function testAnInstantAndALocalTimeAreNotCompared(testCase)
% "comparable only with readings on that clock": a local end is not refused
% against a UTC start, whatever its digits
doc = probe(testCase, reading(dateCell('2021-11-16T10:00:00Z'), ...
    dateCell('2021-11-16T09:00:00')), {'frame_id', newId()});
verifyEqual(testCase, did2.document.blockOf(doc, 'time_rule_probe').value.end.datetime, '2021-11-16T09:00:00');
end

function testANamedZoneIsAnInstant(testCase)
% 10:00 in New York on 2021-11-16 is 15:00Z, so an end at 14:00Z is before it
% and one at 15:00Z is not (MATLAB's time-zone database; EST is UTC-5 then)
probe(testCase, reading(dateCell('2021-11-16T10:00:00', 'America/New_York'), ...
    dateCell('2021-11-16T15:00:00Z')), {'frame_id', newId()});
verifyRule(testCase, @() probe(testCase, ...
    reading(dateCell('2021-11-16T10:00:00', 'America/New_York'), ...
    dateCell('2021-11-16T14:00:00Z')), {'frame_id', newId()}), ...
    'reading_end_not_before_start');
end

function testADateReadingReadsBack(testCase)
% the reader the rules use: precision, instant or local, datenum
r = did2.build.datetimeReading(struct('datetime', '2021-11-16T10:00:00.500000Z'));
verifyTrue(testCase, r.ok);
verifyTrue(testCase, r.instant);
verifyEqual(testCase, r.unit, 'fraction');
verifyEqual(testCase, r.afterSecond - r.firstSecond, 1e-6, 'AbsTol', 1e-9);
r = did2.build.datetimeReading(struct('datetime', '2021-11-16'));
verifyFalse(testCase, r.instant);
verifyEqual(testCase, r.afterDay - r.firstDay, 1);
verifyEqual(testCase, r.afterSecond, r.firstSecond);
% a bare offset is not a zone, and Z with another zone disagrees: not read
verifyFalse(testCase, did2.build.datetimeReading('2021-11-16T10:00:00+05:00').ok);
verifyFalse(testCase, did2.build.datetimeReading(struct('datetime', ...
    '2021-11-16T10:00:00Z', 'zone', 'America/New_York')).ok);
% a v1 datenum written to microseconds reads back as the same double
x = 739289.668060123;
day = floor(x);
us = round((x - day) * 86400 * 1e6);
txt = sprintf('%sT%02d:%02d:%09.6f', datestr(day, 'yyyy-mm-dd'), floor(us / 3.6e9), ...
    floor(mod(us, 3.6e9) / 6e7), mod(us, 6e7) / 1e6); %#ok<DATST>
verifyEqual(testCase, did2.build.datetimeReading(txt).datenum, x);
end

% ===================== origin_acyclic =======================================

function testAnOriginThatIsItselfIsRefused(testCase)
me = newId();
verifyRule(testCase, @() probe(testCase, reading(secs(1), []), ...
    {'frame_id', newId(); 'origin_id', me}, 'Id', me), 'origin_acyclic');
end

function testALoopOfOriginsIsRefused(testCase)
a = newId();
b = newId();
ta = probe(testCase, reading(secs(1), []), {'frame_id', newId(); 'origin_id', b}, 'Id', a);
tb = probe(testCase, reading(secs(2), []), {'frame_id', newId(); 'origin_id', a}, 'Id', b);
verifyRule(testCase, @() did2.build.checkTimeOrigins(ta, {tb}), 'origin_acyclic');
end

function testAChainOfOriginsEndingAtAnEpochPasses(testCase)
ep = entity(testCase, 'epoch');
dev = entity(testCase, 'device');
stim = probe(testCase, reading(secs(5), secs(6)), ...
    {'frame_id', did2.document.idOf(ep); 'origin_id', did2.document.idOf(ep); 'clock_owner_id', did2.document.idOf(dev)});
later = probe(testCase, reading(secs(0.25), []), {'frame_id', did2.document.idOf(ep); 'origin_id', did2.document.idOf(stim)});
did2.build.checkTimeOrigins(later, {stim, ep, dev});   % no error
end

% ===================== time_shared_or_inline ================================

function testASharedTimeBuilds(testCase)
doc = observation(testCase, 'TimeReferenceIds', {newId()});
verifyEqual(testCase, numel(edge(doc, 'time_reference_id')), 1);
end

function testAnInlineTimeBuilds(testCase)
% framed: a seconds reading names its frame ([every time names its frame],
% Jess Haley, 2026-12-27; testBuildTimeNamesFrame)
doc = observation(testCase, 'Edges', struct('frame_id', newId()), ...
    'Fields', struct('time_reference', ...
    struct('origin_relation', within(), 'value', reading(secs(2), secs(2)))));
verifyEqual(testCase, did2.document.blockOf(doc, 'interaction').time_reference.value.start.seconds, 2);
end

function testASharedAndAnInlineTimeAreRefused(testCase)
verifyRule(testCase, @() observation(testCase, 'TimeReferenceIds', {newId()}, ...
    'Edges', struct('frame_id', newId()), 'Fields', struct('time_reference', ...
    struct('origin_relation', within(), 'value', reading(secs(2), [])))), ...
    'time_shared_or_inline');
end

function testAnInlineTimeIsCheckedForItsEnd(testCase)
% reading_end_not_before_start reads an inline time as it reads a shared one
% (framed, so the end is its only fault)
verifyRule(testCase, @() observation(testCase, 'Edges', struct('frame_id', newId()), ...
    'Fields', struct('time_reference', struct('origin_relation', within(), ...
    'value', reading(secs(2), secs(1))))), 'reading_end_not_before_start');
end

% ===================== interaction_has_time =================================

function testAnInteractionWithNoTimeIsRefused(testCase)
% [an interaction has a time]: neither a shared nor an inline time
verifyRule(testCase, @() observation(testCase), 'interaction_has_time');
end

function testAnInteractionWithABlankInlineTimeIsRefused(testCase)
% an inline time with nothing in it is no time
verifyRule(testCase, @() observation(testCase, 'Fields', struct('time_reference', ...
    struct('value', struct()))), 'interaction_has_time');
end

function testEitherTimeSatisfiesInteractionHasTime(testCase)
shared = observation(testCase, 'TimeReferenceIds', {newId()});
verifyEqual(testCase, numel(edge(shared, 'time_reference_id')), 1);
inline = observation(testCase, 'Edges', struct('frame_id', newId()), ...
    'Fields', struct('time_reference', ...
    struct('origin_relation', within(), 'value', reading(secs(0), []))));
verifyEmpty(testCase, edge(inline, 'time_reference_id'));
end

% ===================== origin_relation_with_frame_or_origin =================

function testAFramedTimeStatesItsOriginRelation(testCase)
% [a time states its relation to its origin], as amended 2026-12-02
doc = orProbe(testCase, struct('origin_relation', within(), ...
    'value', reading(secs(0), secs(1))), {'frame_id', newId()});
verifyEqual(testCase, did2.document.blockOf(doc, 'origin_relation_probe').origin_relation.node, 'RO:0002092');
orProbe(testCase, struct('origin_relation', within(), 'value', reading(secs(2), [])), ...
    {'origin_id', newId()});   % an origin alone also takes one
end

function testAFrameOrAnOriginWithNoRelationIsRefused(testCase)
verifyRule(testCase, @() orProbe(testCase, struct('value', reading(secs(0), secs(1))), ...
    {'frame_id', newId()}), 'origin_relation_with_frame_or_origin');
verifyRule(testCase, @() orProbe(testCase, struct('value', reading(secs(0), [])), ...
    {'origin_id', newId()}), 'origin_relation_with_frame_or_origin');
end

function testABareDateTimeHasNoFrameAndNoRelation(testCase)
% [a bare date-time has no frame and no origin relation] (Jess Haley, 2026-12-02)
doc = orProbe(testCase, struct('value', reading(dateCell('2021-11-16T10:00:00Z'), [])), {});
verifyEmpty(testCase, edge(doc, 'frame_id'));
verifyRule(testCase, @() orProbe(testCase, struct('origin_relation', within(), ...
    'value', reading(dateCell('2021-11-16T10:00:00Z'), [])), {}), ...
    'origin_relation_with_frame_or_origin');
end

function testAnInlineTimeIsCheckedTheSameWay(testCase)
% the inline time's relation is read from the block's `time_reference`; its
% edges are the document's
orProbe(testCase, struct('time_reference', struct('origin_relation', within(), ...
    'value', reading(secs(0), []))), {'frame_id', newId()});
verifyRule(testCase, @() orProbe(testCase, struct('time_reference', ...
    struct('value', reading(secs(0), []))), {'frame_id', newId()}), ...
    'origin_relation_with_frame_or_origin');
verifyRule(testCase, @() orProbe(testCase, struct('time_reference', ...
    struct('origin_relation', within(), 'value', reading(dateCell('2021-11-16'), []))), {}), ...
    'origin_relation_with_frame_or_origin');
end

% ===================== assertion_no_time ====================================

function testAnAssertionWithNoTimeBuilds(testCase)
doc = assertion(testCase);
verifyEmpty(testCase, edge(doc, 'time_reference_id'));
end

function testAnAssertionWithASharedTimeIsRefused(testCase)
verifyRule(testCase, @() assertion(testCase, 'TimeReferenceIds', {newId()}), 'assertion_no_time');
end

function testAnAssertionWithAnInlineTimeIsRefused(testCase)
verifyRule(testCase, @() assertion(testCase, 'Fields', struct('time_reference', ...
    struct('value', reading(secs(0), secs(1))))), 'assertion_no_time');
end

% ===================== helpers ==============================================

function id = newId()
id = did.ido.unique_id();
end

function r = reading(startCell, endCell)
r = struct();
if ~isempty(startCell); r.start = startCell; end
if ~isempty(endCell); r.end = endCell; end
end

function c = secs(s)
c = struct('seconds', s);
end

function c = dateCell(u, zone)
c = struct('datetime', u);
if nargin > 1; c.zone = zone; end
end

function doc = probe(testCase, r, edges, varargin)
fields = struct();
if ~isempty(r); fields.value = r; end
doc = did2.build.document('time_rule_probe', fields, 'Edges', edges, ...
    'SessionId', testCase.TestData.sid, 'Validate', false, varargin{:});
end

function doc = orProbe(testCase, fields, edges)
doc = did2.build.document('origin_relation_probe', fields, 'Edges', edges, ...
    'SessionId', testCase.TestData.sid, 'Validate', false);
end

function t = within()
t = struct('node', 'RO:0002092', 'name', 'happens during');
end

function doc = observation(testCase, varargin)
doc = did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'voltage', 'Validate', false, varargin{:});
end

function doc = assertion(testCase, varargin)
doc = did2.build.statement('assertion', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'voltage', 'Validate', false, varargin{:});
end

function e = entity(testCase, type)
node = did2.build.vocabulary('entity_type', type);
name = sprintf('%s %s', type, newId());
f = struct('type', did2.build.term(node, type), 'name', name, 'local_identifier', name);
e = did2.build.document('entity', f, 'SessionId', testCase.TestData.sid, 'Validate', false);
end

function ids = edge(doc, name)
ids = {};
for k = 1:numel(doc.depends_on)
    if strcmp(doc.depends_on(k).name, name)
        ids{end+1} = doc.depends_on(k).document_id; %#ok<AGROW>
    end
end
end

function verifyRule(testCase, fn, ruleName)
try
    fn();
    verifyFail(testCase, sprintf('no error; wanted did2:build:ruleViolated for %s', ruleName));
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', err.message);
    verifySubstring(testCase, err.message, ruleName);
end
end

% ---- the schema copy --------------------------------------------------------

function s = probeClassJson(root)
edgeDef = @(name, multiple, doc) sprintf([ ...
    '{"name": "%s", "mustBeNonEmpty": false, "multiple": %s, ' ...
    '"must_refer_to_document_class": "%s", "documentation": "%s"}'], ...
    name, multiple, root, doc);
rule = @(name) sprintf( ...
    '{"name": "%s", "fields": ["value"], "statement": "declared for testBuildTimeRules"}', name);
s = ['{' newline ...
    '"document_class": {"class_name": "time_rule_probe", "class_version": "1.0.0", ' ...
    '"superclasses": [{"class_name": "' root '"}]},' newline ...
    '"depends_on": [' ...
    edgeDef('frame_id', 'true', 'what the time belongs to') ', ' ...
    edgeDef('origin_id', 'false', 'what the reading counts from') ', ' ...
    edgeDef('clock_owner_id', 'false', 'whose clock counted it') '],' newline ...
    '"file": [],' newline ...
    '"fields": [' structureField('value', 'start and end, each a datetime or seconds cell') '],' newline ...
    '"rules": [' strjoin(cellfun(rule, {'absolute_reading_no_origin', ...
        'relative_reading_owner', 'reading_one_epoch_frame', ...
        'reading_end_not_before_start', 'origin_acyclic'}, 'UniformOutput', false), ', ') ']' newline ...
    '}' newline];
end

function s = originRelationProbeJson(root)
edgeDef = @(name, multiple) sprintf([ ...
    '{"name": "%s", "mustBeNonEmpty": false, "multiple": %s, ' ...
    '"must_refer_to_document_class": "%s", "documentation": "for the test"}'], name, multiple, root);
s = ['{' newline ...
    '"document_class": {"class_name": "origin_relation_probe", "class_version": "1.0.0", ' ...
    '"superclasses": [{"class_name": "' root '"}]},' newline ...
    '"depends_on": [' edgeDef('frame_id', 'true') ', ' edgeDef('origin_id', 'false') '],' newline ...
    '"file": [],' newline ...
    '"fields": [' structureField('origin_relation', 'the time''s relation to its origin') ', ' ...
        structureField('value', 'start and end') ', ' ...
        structureField('time_reference', 'an inline time') '],' newline ...
    '"rules": [{"name": "origin_relation_with_frame_or_origin", ' ...
        '"fields": ["origin_relation", "time_reference.origin_relation"], ' ...
        '"statement": "declared for testBuildTimeRules"}]' newline ...
    '}' newline];
end

function f = structureField(name, doc)
f = sprintf(['{"name": "%s", "type": "structure", "blank_value": {}, "default_value": {}, ' ...
    '"mustBeNonEmpty": false, "mustBeScalar": true, "mustNotHaveNaN": false, ' ...
    '"queryable": true, "ontology": null, "documentation": "%s", "constraints": {}}'], name, doc);
end

function editInteraction(file)
txt = fileread(file);
rules = {'time_shared_or_inline', 'reading_end_not_before_start', 'interaction_has_time'};
if declaresName(jsondecode(txt), 'fields', 'time_reference')
    % did-schema has declared the time model on interaction: test the real
    % class, which must declare the rules this file tests
    missing = setdiff(rules, declaredNames(jsondecode(txt), 'rules'));
    if ~isempty(missing)
        error('testBuildTimeRules:anchor', ...
            '%s declares the inline time_reference but not rule(s) %s.', file, strjoin(missing, ', '));
    end
    return;
end
% a time is shared OR inline, so the shared edge is no longer required
tok = regexp(txt, '"min_count":\s*1\s*,', 'match');
if numel(tok) ~= 1
    error('testBuildTimeRules:anchor', ...
        '%s: expected one "min_count": 1 (time_reference_id); found %d.', file, numel(tok));
end
txt = regexprep(txt, '"min_count":\s*1\s*,', '"min_count": 0,', 'once');
txt = insertFirst(txt, 'fields', structureField('time_reference', 'the interaction''s own time'), file);
txt = insertFirst(txt, 'rules', ...
    ['{"name": "time_shared_or_inline", "fields": ["time_reference"], ' ...
     '"statement": "declared for testBuildTimeRules"}, ' ...
     '{"name": "reading_end_not_before_start", "fields": ["time_reference"], ' ...
     '"statement": "declared for testBuildTimeRules"}, ' ...
     '{"name": "interaction_has_time", "fields": ["time_reference"], ' ...
     '"statement": "declared for testBuildTimeRules"}'], file);
writeText(file, txt);
end

function editAssertion(file, root)
txt = fileread(file);
declared = any(strcmp(declaredNames(jsondecode(txt), 'rules'), 'assertion_no_time'));
txt = insertFirst(txt, 'depends_on', ...
    ['{"name": "time_reference_id", "mustBeNonEmpty": false, "multiple": true, ' ...
     '"must_refer_to_document_class": "' root '", "documentation": "for the test"}'], file);
txt = insertFirst(txt, 'fields', structureField('time_reference', 'for the test'), file);
if ~declared
    txt = insertFirst(txt, 'rules', ...
        ['{"name": "assertion_no_time", "fields": ["time_reference"], ' ...
         '"statement": "declared for testBuildTimeRules"}'], file);
end
writeText(file, txt);
end

function tf = declaresName(s, key, name)
tf = any(strcmp(declaredNames(s, key), name));
end

function names = declaredNames(s, key)
% the `name` of each entry of the class's top-level list KEY (jsondecode
% gives a struct array, or a cell when the entries' keys differ)
names = {};
if ~isfield(s, key) || isempty(s.(key))
    return;
end
items = s.(key);
if isstruct(items)
    items = num2cell(items);
end
for k = 1:numel(items)
    if isstruct(items{k}) && isfield(items{k}, 'name')
        names{end+1} = char(items{k}.name); %#ok<AGROW>
    end
end
end

function txt = insertFirst(txt, key, item, file)
% ITEM becomes the first entry of the class's top-level list KEY (did-schema
% writes class files with indent 4, so a top-level key starts its line with
% four spaces). Inserted as text: a jsondecode/jsonencode round trip would
% turn one-element arrays into objects and change what is tested.
[~, e] = regexp(txt, ['\n    "' key '":\s*\['], 'once');
if isempty(e)
    error('testBuildTimeRules:anchor', '%s has no top-level "%s" list.', file, key);
end
rest = txt(e+1:end);
if isempty(regexp(rest, '^\s*\]', 'once'))
    item = [item ', '];
end
txt = [txt(1:e) item rest];
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('testBuildTimeRules:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
