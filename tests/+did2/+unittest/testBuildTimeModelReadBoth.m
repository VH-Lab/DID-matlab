function tests = testBuildTimeModelReadBoth
%TESTTIMEMODELREADBOTH DID-matlab reads both time shapes before did-schema
%   declares the new one (step 1 of the time-model pass; did-schema #306;
%   Decided by Jess Haley, 2026-11-30 [one time reference class], [time
%   combinations refused by rule]; 2026-12-01 [time fields are value start
%   and end], [a date reading is an ISO date-time, zone only when known]).
%
%   The decided shape: one class, `time_reference`, whose time is
%   `value.start` / `value.end`, each a cell holding `seconds` or `datetime`
%   (ISO 8601, optional named `zone`), with edges `frame_id`, `origin_id` and
%   `clock_owner_id`; an interaction names a shared time by
%   `time_reference_id` or carries an inline `time_reference`.
%
%   No loaded schema declares that yet, and today `time_reference` is the
%   superclass of `relative_time_reference` and `absolute_time_reference`.
%   setupOnce therefore copies the loaded schema set and, in the COPY only,
%   makes `time_reference` concrete (it is abstract today) and gives it the
%   new `value`, the three edges and the five
%   per-time rules, and gives `interaction` an inline `time_reference` (its
%   `time_reference_id` optional) with time_shared_or_inline and
%   reading_end_not_before_start. This is what did-schema step 2 declares;
%   the tests check that
%     - today's builders still build today's shape, validated, unchanged,
%       although `time_reference` now declares a `value` of its own and the
%       rules it declares are inherited by both of today's classes;
%     - a document of the new shape builds and the rules read it on the
%       real class names;
%     - the round-trip inverses read the new shape as the same v1 clocks
%       (did2.convert.roundtrip.timeReferenceView), and today's documents
%       pass through it untouched.
%   The edits are text insertions; a missing anchor is an error, never a
%   skip.
%
%   Once did-schema declares the time model (step 2 of #306), the loaded
%   `time_reference` is concrete with that `value`, those edges and rules,
%   and `interaction` has the inline time and its rules (with
%   interaction_has_time, [an interaction has a time], Jess Haley,
%   2026-12-02). setupOnce then checks that the loaded classes declare what
%   these tests need and leaves them as they are, so the same tests run on
%   the real classes. A class half declared (the field without its rules)
%   is an error, never a skip.
%
%   Run with:  results = runtests('did2.unittest.testBuildTimeModelReadBoth');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2 time-model read-both tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
editTimeReference(fullfile(tmp, 'time_reference.json'));
editInteraction(fullfile(tmp, 'interaction.json'));
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== today's shape, unchanged =============================

function testTodaysRelativeReferenceBuildsUnchanged(testCase)
if ~todaysClassesLoaded()
    % [old time classes retire as the new value lands] (Jess Haley, 2026-12-02):
    % the loaded schema (did-schema #449) holds the time model's class and has
    % retired relative_time_reference / absolute_time_reference, so there is
    % no today's shape to build beside it: the old builders refuse, and the
    % new shape is checked by this file's tests on the real class
    % (testANewTimeBuilds, testTheRulesReadTheRealClass, the view tests).
    verifyError(testCase, @() did2.build.relativeTimeReference(did.ido.unique_id(), ...
        'Clock', 'dev_local_time', 'Start', 0, 'Duration', 1, ...
        'SessionId', testCase.TestData.sid), 'did2:schema:missingClass');
    verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
        'SessionId', testCase.TestData.sid), 'did2:schema:missingClass');
    return;
end
sid = testCase.TestData.sid;
ep = did.ido.unique_id();
ref = did2.build.relativeTimeReference(ep, 'Clock', 'dev_local_time', ...
    'Start', 0, 'StartSourceValue', 0, 'Duration', 930.34795, ...
    'DurationSourceValue', 930.34795, 'ClockTolerance', 5, 'SessionId', sid);
did2.unittest.helpers.verifyClock(testCase, did2.document.blockOf(ref, 'relative_time_reference').value.clock, 'dev_local_time');
verifyEqual(testCase, did2.document.blockOf(ref, 'relative_time_reference').value.start.seconds, 0);
verifyEqual(testCase, did2.document.blockOf(ref, 'relative_time_reference').value.duration.seconds, 930.34795);
verifyEqual(testCase, did2.document.blockOf(ref, 'time_reference').clock_tolerance.seconds, 5);
verifyFalse(testCase, isfield(did2.document.blockOf(ref, 'time_reference'), 'value'), ...
    'today''s offsets stay in the relative_time_reference block');
verifyEqual(testCase, edge(ref, 'referent_id'), {ep});
during = did2.build.relativeTimeReference(sid, 'Relation', 'intervalDuring', 'SessionId', sid);
verifyEqual(testCase, did2.document.blockOf(during, 'relative_time_reference').value.relation.node, 'time:intervalDuring');
end

function testTodaysAbsoluteReferenceBuildsUnchanged(testCase)
if ~todaysClassesLoaded()
    % [old time classes retire as the new value lands] (Jess Haley, 2026-12-02):
    % the loaded schema (did-schema #449) holds the time model's class and has
    % retired relative_time_reference / absolute_time_reference, so there is
    % no today's shape to build beside it: the old builders refuse, and the
    % new shape is checked by this file's tests on the real class
    % (testANewTimeBuilds, testTheRulesReadTheRealClass, the view tests).
    verifyError(testCase, @() did2.build.relativeTimeReference(did.ido.unique_id(), ...
        'Clock', 'dev_local_time', 'Start', 0, 'Duration', 1, ...
        'SessionId', testCase.TestData.sid), 'did2:schema:missingClass');
    verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
        'SessionId', testCase.TestData.sid), 'did2:schema:missingClass');
    return;
end
ref = did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
    'SessionId', testCase.TestData.sid);
verifyEqual(testCase, did2.document.blockOf(ref, 'absolute_time_reference').value.start.utc, '2024-03-01T09:00:00.000Z');
verifyFalse(testCase, isfield(ref.time_reference, 'value'));
end

function testInheritedRulesReadTodaysOffsets(testCase)
% the rules time_reference declares reach today's subclasses; today's
% offsets are `value.start` / `value.end` in seconds too, so an end before
% its start is refused under the time model's rule name as well
if ~todaysClassesLoaded()
    % [old time classes retire as the new value lands] (Jess Haley, 2026-12-02):
    % the loaded schema (did-schema #449) holds the time model's class and has
    % retired relative_time_reference / absolute_time_reference, so there is
    % no today's shape to build beside it: the old builders refuse, and the
    % new shape is checked by this file's tests on the real class
    % (testANewTimeBuilds, testTheRulesReadTheRealClass, the view tests).
    verifyError(testCase, @() did2.build.relativeTimeReference(did.ido.unique_id(), ...
        'Clock', 'dev_local_time', 'Start', 0, 'Duration', 1, ...
        'SessionId', testCase.TestData.sid), 'did2:schema:missingClass');
    verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
        'SessionId', testCase.TestData.sid), 'did2:schema:missingClass');
    % the inherited rule reads the one class's offsets: an end before its start
    verifyRule(testCase, @() newTime(testCase, struct('start', secs(10), 'end', secs(9)), ...
        {'frame_id', did.ido.unique_id()}), 'reading_end_not_before_start');
    return;
end
verifyRule(testCase, @() did2.build.relativeTimeReference(did.ido.unique_id(), ...
    'Clock', 'dev_local_time', 'Start', 10, 'End', 9, 'SessionId', testCase.TestData.sid, ...
    'Validate', false), {'reading_end_not_before_start', 'end_consistent'});
end

% ===================== the new shape, on the real class =====================

function testANewTimeBuilds(testCase)
ep = entity(testCase, 'epoch');
dev = entity(testCase, 'device');
t = newTime(testCase, struct('start', secs(0), 'end', secs(930.34795)), ...
    {'frame_id', did2.document.idOf(ep); 'origin_id', did2.document.idOf(ep); 'clock_owner_id', did2.document.idOf(dev)});
verifyEqual(testCase, did2.document.blockOf(t, 'time_reference').value.end.seconds, 930.34795);
verifyEqual(testCase, t.document_class.class_name, 'time_reference');
did2.build.checkTimeOrigins(t, {ep, dev});   % no error
end

function testTheRulesReadTheRealClass(testCase)
verifyRule(testCase, @() newTime(testCase, struct('start', dateCell('2021-07-23T16:28:23.000000')), ...
    {'frame_id', did.ido.unique_id(); 'origin_id', did.ido.unique_id()}), 'absolute_reading_no_origin');
verifyRule(testCase, @() newTime(testCase, struct('start', secs(2), 'end', secs(1)), ...
    {'frame_id', did.ido.unique_id()}), 'reading_end_not_before_start');
verifyRule(testCase, @() newTime(testCase, struct('start', secs(0), 'end', secs(1)), ...
    {'frame_id', {did.ido.unique_id(), did.ido.unique_id()}}), 'reading_one_epoch_frame');
ep = entity(testCase, 'epoch');
t = newTime(testCase, struct('start', secs(0), 'end', secs(1)), {'frame_id', did2.document.idOf(ep)});
verifyRule(testCase, @() did2.build.checkTimeOrigins(t, {ep}), 'relative_reading_owner');
end

function testAnInteractionWithNoTimeIsRefusedOnTheRealClass(testCase)
% [an interaction has a time] (Jess Haley, 2026-12-02)
verifyRule(testCase, @() observation(testCase), 'interaction_has_time');
end

function testAnInlineTimeOnTheRealInteraction(testCase)
doc = observation(testCase, 'Fields', struct('time_reference', ...
    struct('value', struct('start', secs(2), 'end', secs(3)))));
verifyEqual(testCase, did2.document.blockOf(doc, 'interaction').time_reference.value.end.seconds, 3);
verifyRule(testCase, @() observation(testCase, 'TimeReferenceIds', {did.ido.unique_id()}, ...
    'Fields', struct('time_reference', struct('value', struct('start', secs(2))))), ...
    'time_shared_or_inline');
end

% ===================== the round-trip view ==================================

function testADeviceClockReadingReadsAsDevLocalTime(testCase)
% [epoch device-clock reading]: 20211116's dev_local_time [0, 930.35]
ep = entity(testCase, 'epoch');
dev = entity(testCase, 'device');
t = newTime(testCase, struct('start', secs(0), 'end', secs(930.34795)), ...
    {'frame_id', did2.document.idOf(ep); 'origin_id', did2.document.idOf(ep); 'clock_owner_id', did2.document.idOf(dev)});
[v, n] = did2.convert.roundtrip.timeReferenceView({t}, {ep, dev});
verifyEqual(testCase, n, 1);
r = v{1};
verifyEqual(testCase, r.document_class.class_name, 'relative_time_reference');
verifyEqual(testCase, did2.document.idOf(r), did2.document.idOf(t), 'the id is kept');
did2.unittest.helpers.verifyClock(testCase, r.relative_time_reference.value.clock, 'dev_local_time');
verifyEqual(testCase, r.relative_time_reference.value.start.seconds, 0);
verifyEqual(testCase, r.relative_time_reference.value.duration.seconds, 930.34795);
% step 3 (did-schema #306; relayed decision of Jess Haley, 2026-12-02, [each
% time writer writes the new shape]): the epoch's time on a device's clock is
% ONE document (did2.convert.epochTime), today's two shapes of it (epochMint's
% extent, referent the device; the series' reading, referent the epoch) fold
% into it, and the view reads it as the extent: referent the clock's owner.
% Its epoch is the time's frame (kept on the view), which the inverse reads
% (did2.convert.roundtrip.element_epoch).
verifyEqual(testCase, edge(r, 'referent_id'), {did2.document.idOf(dev)});
verifyEqual(testCase, edge(r, 'frame_id'), {did2.document.idOf(ep)});
end

function testALocalDateReadsAsExpGlobalTimeInDays(testCase)
% Dab's exp_global_time, a datenum in days, written as a zoneless datetime
% ([a date reading is an ISO date-time, zone only when known]) reads back as
% the same doubles in today's shape (VH-Lab/DID-matlab#567)
ep = entity(testCase, 'epoch');
d0 = 739289.668060123;
d1 = 739289.669297891;
t = newTime(testCase, struct('start', dateCell(isoOf(d0)), 'end', dateCell(isoOf(d1))), ...
    {'frame_id', did2.document.idOf(ep)});
v = did2.convert.roundtrip.timeReferenceView({t}, {ep});
did2.unittest.helpers.verifyClock(testCase, v{1}.relative_time_reference.value.clock, 'exp_global_time');
verifyEqual(testCase, v{1}.relative_time_reference.value.start.seconds, d0);
verifyEqual(testCase, v{1}.relative_time_reference.value.end.seconds, d1);
verifyEqual(testCase, edge(v{1}, 'referent_id'), {did2.document.idOf(ep)});
end

function testAnInstantReadsAsUtc(testCase)
ep = entity(testCase, 'epoch');
t = newTime(testCase, struct('start', dateCell('2021-11-16T15:00:00.000000Z')), {'frame_id', did2.document.idOf(ep)});
v = did2.convert.roundtrip.timeReferenceView({t});
did2.unittest.helpers.verifyClock(testCase, v{1}.relative_time_reference.value.clock, 'utc');
verifyEqual(testCase, v{1}.relative_time_reference.value.start.seconds, ...
    datenum(2021, 11, 16, 15, 0, 0), 'AbsTol', 1e-9); %#ok<DATNM>
end

function testAFrameWithNoReadingReadsAsDuring(testCase)
% [no epoch is during the session]: a time with a frame and no numbers
ses = entity(testCase, 'session');
t = newTime(testCase, [], {'frame_id', did2.document.idOf(ses)});
v = did2.convert.roundtrip.timeReferenceView({t});
verifyEqual(testCase, v{1}.relative_time_reference.value.relation.name, 'intervalDuring');
verifyEqual(testCase, edge(v{1}, 'referent_id'), {did2.document.idOf(ses)});
end

function testAnUndecidedClockIsNotPlaced(testCase)
% seconds from a session: no v1 clock is decided, so the view leaves it
ses = entity(testCase, 'session');
t = newTime(testCase, struct('start', secs(12)), {'frame_id', did2.document.idOf(ses)});
[v, n] = did2.convert.roundtrip.timeReferenceView({t}, {ses});
verifyEqual(testCase, n, 0);
verifyEqual(testCase, v{1}, t);
end

function testTodaysShapePassesThroughTheView(testCase)
if ~todaysClassesLoaded()
    % [old time classes retire as the new value lands] (Jess Haley, 2026-12-02):
    % the loaded schema (did-schema #449) holds the time model's class and has
    % retired relative_time_reference / absolute_time_reference, so there is
    % no today's shape to build beside it: the old builders refuse, and the
    % new shape is checked by this file's tests on the real class
    % (testANewTimeBuilds, testTheRulesReadTheRealClass, the view tests).
    verifyError(testCase, @() did2.build.relativeTimeReference(did.ido.unique_id(), ...
        'Clock', 'dev_local_time', 'Start', 0, 'Duration', 1, ...
        'SessionId', testCase.TestData.sid), 'did2:schema:missingClass');
    verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
        'SessionId', testCase.TestData.sid), 'did2:schema:missingClass');
    % what passes through the view untouched on this schema: a document of
    % another class, and a time it cannot place on a v1 clock
    ses = entity(testCase, 'session');
    t = newTime(testCase, struct('start', secs(12)), {'frame_id', ses.base.id});
    in = {ses, t};
    [out, n] = did2.convert.roundtrip.timeReferenceView(in, in);
    verifyEqual(testCase, n, 0);
    verifyEqual(testCase, out, in);
    return;
end
sid = testCase.TestData.sid;
ref = did2.build.relativeTimeReference(did.ido.unique_id(), 'Clock', 'dev_local_time', ...
    'Start', 0, 'Duration', 85.94, 'SessionId', sid);
ab = did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', 'SessionId', sid);
in = {ref, ab};
[out, n] = did2.convert.roundtrip.timeReferenceView(in);
verifyEqual(testCase, n, 0);
verifyEqual(testCase, out, in);
end

% ===================== helpers ==============================================

function c = secs(s)
c = struct('seconds', s);
end

function c = dateCell(u)
c = struct('datetime', u);
end

function txt = isoOf(x)
% a v1 datenum written to microseconds, as the time-model migration writes it
day = floor(x);
us = round((x - day) * 86400 * 1e6);
txt = sprintf('%sT%02d:%02d:%09.6f', datestr(day, 'yyyy-mm-dd'), floor(us / 3.6e9), ...
    floor(mod(us, 3.6e9) / 6e7), mod(us, 6e7) / 1e6); %#ok<DATST>
end

function doc = newTime(testCase, value, edges)
fields = struct();
if ~isempty(value); fields.value = value; end
% did-schema's time class (#306, did-schema #449) declares `origin_relation`,
% which a time with a frame or an origin states ([a time states its relation
% to its origin]; [a bare date-time has no frame and no origin relation],
% Jess Haley, 2026-12-02). The schema copy of today's shape has no such field.
if declaresOriginRelation() && any(ismember(edges(:, 1), {'frame_id', 'origin_id'}))
    fields.origin_relation = struct('node', 'RO:0002092', 'name', 'happens during');
end
doc = did2.build.document('time_reference', fields, 'Edges', edges, ...
    'SessionId', testCase.TestData.sid, 'Validate', false);
end

function tf = todaysClassesLoaded()
% today's two time classes are in the loaded schema (did-schema main), which
% retires them once it declares the time model (did-schema #449)
c = did2.schema.cache.shared();
tf = c.hasClass('relative_time_reference') && c.hasClass('absolute_time_reference');
end

function tf = declaresOriginRelation()
s = did2.schema.cache.shared().getClass('time_reference');
tf = any(strcmp(declaredNames(s, 'fields'), 'origin_relation'));
end

function doc = observation(testCase, varargin)
doc = did2.build.statement('observation', did.ido.unique_id(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'voltage', 'Validate', false, varargin{:});
end

function e = entity(testCase, type)
node = did2.build.vocabulary('entity_type', type);
name = sprintf('%s %s', type, did.ido.unique_id());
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

function verifyRule(testCase, fn, ruleNames)
if ischar(ruleNames); ruleNames = {ruleNames}; end
try
    fn();
    verifyFail(testCase, sprintf('no error; wanted did2:build:ruleViolated for %s', ...
        strjoin(ruleNames, ' or ')));
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', err.message);
    verifyTrue(testCase, any(cellfun(@(r) contains(err.message, r), ruleNames)), err.message);
end
end

% ---- the schema copy --------------------------------------------------------

function editTimeReference(file)
txt = fileread(file);
s = jsondecode(txt);
if ~(isfield(s.document_class, 'abstract') && isequal(s.document_class.abstract, true)) ...
        && any(strcmp(declaredNames(s, 'fields'), 'value'))
    % did-schema declares the time model: test the real class
    requireDeclared(s, 'depends_on', {'frame_id', 'origin_id', 'clock_owner_id'}, file);
    requireDeclared(s, 'rules', {'absolute_reading_no_origin', 'relative_reading_owner', ...
        'reading_one_epoch_frame', 'reading_end_not_before_start', 'origin_acyclic'}, file);
    return;
end
% today `time_reference` is abstract (only its two subclasses are built); the
% time model builds it
tok = regexp(txt, '"abstract":\s*true', 'match');
if numel(tok) ~= 1
    error('testBuildTimeModelReadBoth:anchor', '%s: expected one "abstract": true; found %d.', file, numel(tok));
end
txt = regexprep(txt, '"abstract":\s*true', '"abstract": false', 'once');
edgeDef = @(name, multiple, doc) sprintf([ ...
    '{"name": "%s", "mustBeNonEmpty": false, "multiple": %s, ' ...
    '"must_refer_to_document_class": "base", "documentation": "%s"}'], ...
    name, multiple, doc);
txt = insertFirst(txt, 'depends_on', [ ...
    edgeDef('frame_id', 'true', 'what the time belongs to') ', ' ...
    edgeDef('origin_id', 'false', 'what the reading counts from') ', ' ...
    edgeDef('clock_owner_id', 'false', 'whose clock counted it')], file);
cell1 = @(name) sprintf(['{"name": "%s", "type": "structure", "blank_value": {}, ' ...
    '"default_value": {}, "mustBeNonEmpty": false, "mustBeScalar": true, ' ...
    '"mustNotHaveNaN": false, "queryable": true, "ontology": null, ' ...
    '"documentation": "seconds or datetime", "constraints": {}, "fields": [' ...
    leaf('seconds', 'double', '0.0') ', ' leaf('datetime', 'char', '""') ', ' ...
    leaf('zone', 'char', '""') ']}'], name);
value = ['{"name": "value", "type": "structure", "blank_value": {}, "default_value": {}, ' ...
    '"mustBeNonEmpty": false, "mustBeScalar": true, "mustNotHaveNaN": false, ' ...
    '"queryable": true, "ontology": null, "documentation": "the time: start and end", ' ...
    '"constraints": {}, "fields": [' cell1('start') ', ' cell1('end') ']}'];
txt = insertFirst(txt, 'fields', value, file);
rule = @(name) sprintf( ...
    '{"name": "%s", "fields": ["value"], "statement": "declared for testBuildTimeModelReadBoth"}', name);
rules = strjoin(cellfun(rule, {'absolute_reading_no_origin', 'relative_reading_owner', ...
    'reading_one_epoch_frame', 'reading_end_not_before_start', 'origin_acyclic'}, ...
    'UniformOutput', false), ', ');
if isempty(regexp(txt, '\n    "rules":\s*\[', 'once'))
    [~, e] = regexp(txt, '\n    "file":\s*\[\s*\],', 'once');
    if isempty(e)
        error('testBuildTimeModelReadBoth:anchor', '%s has no top-level "file": [] to add "rules" after.', file);
    end
    txt = [txt(1:e) newline '    "rules": [' rules '],' txt(e+1:end)];
else
    txt = insertFirst(txt, 'rules', rules, file);
end
writeText(file, txt);
end

function f = leaf(name, type, blank)
f = sprintf(['{"name": "%s", "type": "%s", "blank_value": %s, "default_value": %s, ' ...
    '"mustBeNonEmpty": false, "mustBeScalar": true, "mustNotHaveNaN": false, ' ...
    '"queryable": true, "ontology": null, "documentation": "", "constraints": {}}'], ...
    name, type, blank, blank);
end

function editInteraction(file)
txt = fileread(file);
s = jsondecode(txt);
if any(strcmp(declaredNames(s, 'fields'), 'time_reference'))
    % did-schema declares the inline time: test the real class
    requireDeclared(s, 'rules', {'time_shared_or_inline', 'reading_end_not_before_start', ...
        'interaction_has_time'}, file);
    return;
end
tok = regexp(txt, '"min_count":\s*1\s*,', 'match');
if numel(tok) ~= 1
    error('testBuildTimeModelReadBoth:anchor', ...
        '%s: expected one "min_count": 1 (time_reference_id); found %d.', file, numel(tok));
end
txt = regexprep(txt, '"min_count":\s*1\s*,', '"min_count": 0,', 'once');
txt = insertFirst(txt, 'fields', sprintf(['{"name": "time_reference", "type": "structure", ' ...
    '"blank_value": {}, "default_value": {}, "mustBeNonEmpty": false, "mustBeScalar": true, ' ...
    '"mustNotHaveNaN": false, "queryable": true, "ontology": null, ' ...
    '"documentation": "the interaction''s own time", "constraints": {}}']), file);
txt = insertFirst(txt, 'rules', ...
    ['{"name": "time_shared_or_inline", "fields": ["time_reference"], ' ...
     '"statement": "declared for testBuildTimeModelReadBoth"}, ' ...
     '{"name": "reading_end_not_before_start", "fields": ["time_reference"], ' ...
     '"statement": "declared for testBuildTimeModelReadBoth"}, ' ...
     '{"name": "interaction_has_time", "fields": ["time_reference"], ' ...
     '"statement": "declared for testBuildTimeModelReadBoth"}'], file);
writeText(file, txt);
end

function requireDeclared(s, key, names, file)
missing = setdiff(names, declaredNames(s, key));
if ~isempty(missing)
    error('testBuildTimeModelReadBoth:anchor', ...
        '%s declares the time model but not %s %s.', file, key, strjoin(missing, ', '));
end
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
% writes class files with indent 4). Inserted as text: a jsondecode/jsonencode
% round trip would turn one-element arrays into objects.
[~, e] = regexp(txt, ['\n    "' key '":\s*\['], 'once');
if isempty(e)
    error('testBuildTimeModelReadBoth:anchor', '%s has no top-level "%s" list.', file, key);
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
    error('testBuildTimeModelReadBoth:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
