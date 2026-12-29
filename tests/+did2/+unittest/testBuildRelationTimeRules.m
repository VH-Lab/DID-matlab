function tests = testBuildRelationTimeRules
%TESTBUILDRELATIONTIMERULES The time-model rules hold on a directed relation's time.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%     Decided by Jess Haley, 2026-12-27 [a relation carries its own time]: "a
%       `directed_relation` can carry an inline time as an interaction does".
%     Decided by Jess Haley, 2026-12-27 [the epoch of a relation is its
%       time's frame]: "an epoch scope is a time framed by the epoch".
%     Decided by Jess Haley, 2026-11-30 [time combinations refused by rule]:
%       "the time model refuses, each as a named schema rule landed in
%       DID-matlab's `checkRules.m` first".
%     Decided by Jess Haley, 2026-12-02 [a directed relation has one time].
%
%   The rules were written against `interaction` (testBuildTimeRules). This
%   file confirms that +did2/+build/private/checkRules.m and
%   did2.build.checkTimeOrigins check them on a `directed_relation`
%   document, before did-schema declares them on the class (siblings first,
%   Waltham-Data-Science/did-schema#652 step 4):
%
%     time_shared_or_inline         a `time_reference_id` AND an inline
%                                   `time_reference` ([a directed relation
%                                   has one time])
%     absolute_reading_no_origin    a date reading with an `origin_id`
%     relative_reading_owner        a relative reading from an epoch or a
%                                   device with no `clock_owner_id`
%                                   (did2.build.checkTimeOrigins)
%     reading_one_epoch_frame       a reading on a frame of several epochs
%     reading_end_not_before_start  `value.end` before `value.start`
%     origin_acyclic                an `origin_id` naming the relation itself
%     origin_relation_with_frame_or_origin
%                                   a frame or an origin with no
%                                   `origin_relation`, or one with neither and
%                                   an `origin_relation`
%     clock_owner_with_inline_time  a `clock_owner_id` with no inline time
%                                   (its name kept by Jess Haley, 2026-12-11
%                                   [rule and keyword names kept])
%
%   interaction_has_time and assertion_no_time are not declared on a
%   relation: a relation may be timeless (part_of), so a relation with no
%   time is built (testATimelessRelationBuilds).
%
%   setupOnce copies the loaded schema set and, in the COPY only, declares
%   these rules on `directed_relation` (a top-level `rules` list added as
%   text, or, when the loaded class already declares rules, the missing
%   names added to it: a missing anchor is an error, never a skip). Once
%   did-schema declares them, the class must declare every one of them; a
%   class that declares some but not all is an error.
%
%   Documents are built with 'Validate', false: the subject is checkRules,
%   which runs before validation, and the ids are made up.
%
%   Run with:  results = runtests('did2.unittest.testBuildRelationTimeRules');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build relation time-rule tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
editDirectedRelation(findClassFile(tmp, 'directed_relation'));
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the shapes that build ================================

function testATimelessRelationBuilds(testCase)
% part_of holds for good: no time, no frame, no origin relation
doc = relation(testCase, {});
verifyEmpty(testCase, edge(doc, 'time_reference_id'));
verifyEmpty(testCase, edge(doc, 'frame_id'));
end

function testARelationWithASharedTimeBuilds(testCase)
t = newId();
doc = relation(testCase, {'TimeReferenceIds', {t}});
verifyEqual(testCase, edge(doc, 'time_reference_id'), {t});
end

function testTheMigratedEnsembleShapeBuilds(testCase)
% NDI-matlab ndi.migrate.internal.ensembleMembership writes an epoch-scoped
% `member of` as an inline time with no reading, "happens during" its one
% frame, the epoch (VH-Lab/NDI-matlab#1514): every rule passes
ep = newId();
doc = relation(testCase, {'TimeReference', struct('origin_relation', within()), ...
    'FrameIds', {ep}});
verifyEqual(testCase, edge(doc, 'frame_id'), {ep});
end

function testAFramedReadingWithItsOwnerBuilds(testCase)
ep = entity(testCase, 'epoch');
dev = entity(testCase, 'device');
doc = relation(testCase, {'TimeReference', framedTime(reading(secs(1.5), secs(3))), ...
    'FrameIds', {did2.document.idOf(ep)}, 'ClockOwnerId', did2.document.idOf(dev)});
did2.build.checkTimeOrigins(doc, {ep, dev});   % no error
verifyEqual(testCase, edge(doc, 'clock_owner_id'), {did2.document.idOf(dev)});
end

% ===================== time_shared_or_inline ================================

function testASharedAndAnInlineTimeAreRefused(testCase)
% did2.build.directedRelation refuses this itself; a writer that builds the
% class through did2.build.document meets the schema's rule
fields = struct('relation', partOf(), 'order', -1, ...
    'time_reference', framedTime(reading(secs(0), secs(1))));
verifyRule(testCase, @() did2.build.document('directed_relation', fields, ...
    'Edges', struct('child_id', newId(), 'parent_id', newId(), ...
    'time_reference_id', newId(), 'frame_id', newId()), ...
    'SessionId', testCase.TestData.sid, 'Validate', false), 'time_shared_or_inline');
end

% ===================== absolute_reading_no_origin ===========================

function testADateReadingWithNoOriginBuilds(testCase)
doc = relation(testCase, {'TimeReference', framedTime(reading( ...
    dateCell('2021-11-16T10:00:00Z'), dateCell('2021-11-16T11:00:00Z'))), 'FrameIds', {newId()}});
verifyNotEmpty(testCase, edge(doc, 'frame_id'));
end

function testADateReadingWithAnOriginIsRefused(testCase)
verifyRule(testCase, @() relation(testCase, {'TimeReference', ...
    framedTime(reading(dateCell('2021-11-16T10:00:00Z'), [])), ...
    'FrameIds', {newId()}, 'OriginId', newId()}), 'absolute_reading_no_origin');
end

% ===================== relative_reading_owner ===============================

function testAReadingFromAnEpochWithNoOwnerIsRefused(testCase)
% no origin_id: the reading counts from its one frame, the epoch
ep = entity(testCase, 'epoch');
doc = relation(testCase, {'TimeReference', framedTime(reading(secs(0), secs(10))), ...
    'FrameIds', {did2.document.idOf(ep)}});
verifyRule(testCase, @() did2.build.checkTimeOrigins(doc, {ep}), 'relative_reading_owner');
end

function testAReadingFromADeviceWithNoOwnerIsRefused(testCase)
ep = entity(testCase, 'epoch');
dev = entity(testCase, 'device');
doc = relation(testCase, {'TimeReference', framedTime(reading(secs(5), [])), ...
    'FrameIds', {did2.document.idOf(ep)}, 'OriginId', did2.document.idOf(dev)});
verifyRule(testCase, @() did2.build.checkTimeOrigins(doc, {ep, dev}), 'relative_reading_owner');
end

% ===================== reading_one_epoch_frame ==============================

function testAReadingOnSeveralEpochsIsRefused(testCase)
verifyRule(testCase, @() relation(testCase, {'TimeReference', ...
    framedTime(reading(secs(0), secs(1))), 'FrameIds', {newId(), newId()}}), ...
    'reading_one_epoch_frame');
end

function testNoReadingOnSeveralEpochsBuilds(testCase)
% a wiring that holds across several epochs: framed by them, no reading
f = {newId(), newId()};
doc = relation(testCase, {'TimeReference', struct('origin_relation', within()), 'FrameIds', f});
verifyEqual(testCase, sort(edge(doc, 'frame_id')), sort(f));
end

function testAReadingOnAGroupOfEpochsIsRefused(testCase)
grp = entity(testCase, 'group');
doc = relation(testCase, {'TimeReference', framedTime(reading(secs(0), secs(1))), ...
    'FrameIds', {did2.document.idOf(grp)}});
verifyRule(testCase, @() did2.build.checkTimeOrigins(doc, {grp}), 'reading_one_epoch_frame');
noReading = relation(testCase, {'TimeReference', struct('origin_relation', within()), ...
    'FrameIds', {did2.document.idOf(grp)}});
did2.build.checkTimeOrigins(noReading, {grp});   % no error
end

% ===================== reading_end_not_before_start =========================

function testAnEndBeforeTheStartIsRefused(testCase)
verifyRule(testCase, @() relation(testCase, {'TimeReference', ...
    framedTime(reading(secs(5), secs(2))), 'FrameIds', {newId()}}), ...
    'reading_end_not_before_start');
end

function testAnEndAtTheStartBuilds(testCase)
% ends are inclusive ([interval ends are inclusive])
doc = relation(testCase, {'TimeReference', framedTime(reading(secs(2), secs(2))), ...
    'FrameIds', {newId()}});
verifyNotEmpty(testCase, edge(doc, 'frame_id'));
end

% ===================== origin_acyclic =======================================

function testARelationTimeCountingFromItselfIsRefused(testCase)
me = newId();
verifyRule(testCase, @() relation(testCase, {'TimeReference', ...
    framedTime(reading(secs(0), [])), 'FrameIds', {newId()}, 'OriginId', me, 'Id', me}), ...
    'origin_acyclic');
end

% ===================== origin_relation_with_frame_or_origin =================

function testAFramedTimeWithNoOriginRelationIsRefused(testCase)
verifyRule(testCase, @() relation(testCase, {'TimeReference', ...
    struct('value', reading(secs(0), secs(1))), 'FrameIds', {newId()}}), ...
    'origin_relation_with_frame_or_origin');
end

function testAFrameWithNoInlineTimeIsRefused(testCase)
% the epoch is the frame of the relation's TIME, not an edge on its own:
% a `frame_id` with no inline time states no origin relation
verifyRule(testCase, @() relation(testCase, {'FrameIds', {newId()}}), ...
    'origin_relation_with_frame_or_origin');
end

function testAnUnanchoredTimeWithAnOriginRelationIsRefused(testCase)
verifyRule(testCase, @() relation(testCase, {'TimeReference', ...
    framedTime(reading(dateCell('2021-11-16'), []))}), ...
    'origin_relation_with_frame_or_origin');
end

% ===================== clock_owner_with_inline_time =========================

function testAClockOwnerWithNoInlineTimeIsRefused(testCase)
verifyRule(testCase, @() relation(testCase, {'TimeReferenceIds', {newId()}, ...
    'ClockOwnerId', newId()}), 'clock_owner_with_inline_time');
end

% ===================== helpers ==============================================

function doc = relation(testCase, opts)
doc = did2.build.directedRelation(newId(), newId(), partOf(), ...
    'SessionId', testCase.TestData.sid, 'Validate', false, opts{:});
end

function t = partOf()
t = did2.build.term('BFO:0000050', 'part of');
end

function t = within()
t = struct('node', 'RO:0002092', 'name', 'happens during');
end

function t = framedTime(r)
t = struct('origin_relation', within(), 'value', r);
end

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

function c = dateCell(u)
c = struct('datetime', u);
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

function names = ruleNames()
names = {'time_shared_or_inline', 'absolute_reading_no_origin', ...
    'relative_reading_owner', 'reading_one_epoch_frame', ...
    'reading_end_not_before_start', 'origin_acyclic', ...
    'origin_relation_with_frame_or_origin', 'clock_owner_with_inline_time'};
end

function file = findClassFile(root, className)
% the class file anywhere in the copied set (did-schema keeps classes in
% folders by family: relation/directed_relation.json)
hits = dir(fullfile(root, '**', [className '.json']));
if numel(hits) ~= 1
    error('testBuildRelationTimeRules:anchor', ...
        'expected one %s.json under %s; found %d.', className, root, numel(hits));
end
file = fullfile(hits(1).folder, hits(1).name);
end

function editDirectedRelation(file)
txt = fileread(file);
s = jsondecode(txt);
if ~declaresName(s, 'fields', 'time_reference')
    error('testBuildRelationTimeRules:anchor', ...
        '%s declares no inline time_reference (did-schema#677 declares it).', file);
end
declared = declaredNames(s, 'rules');
wanted = ruleNames();
if all(ismember(wanted, declared))
    return;   % did-schema declares them: test the real class
end
if any(ismember(wanted, declared))
    error('testBuildRelationTimeRules:anchor', ...
        '%s declares some of the relation time rules but not %s.', file, ...
        strjoin(setdiff(wanted, declared), ', '));
end
items = cellfun(@(n) sprintf( ...
    '{"name": "%s", "fields": ["time_reference"], "statement": "declared for testBuildRelationTimeRules"}', n), ...
    wanted, 'UniformOutput', false);
if isfield(s, 'rules')
    txt = insertFirst(txt, 'rules', strjoin(items, ', '), file);
else
    % no `rules` list yet: add one as the class's last top-level key
    e = regexp(txt, '\}\s*$', 'once');
    if isempty(e)
        error('testBuildRelationTimeRules:anchor', '%s does not end with "}".', file);
    end
    head = regexprep(txt(1:e-1), '\s*$', '');
    txt = [head ',' newline '    "rules": [' strjoin(items, ', ') ']' newline '}' newline];
end
writeText(file, txt);
end

function tf = declaresName(s, key, name)
tf = any(strcmp(declaredNames(s, key), name));
end

function names = declaredNames(s, key)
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
[~, e] = regexp(txt, ['\n    "' key '":\s*\['], 'once');
if isempty(e)
    error('testBuildRelationTimeRules:anchor', '%s has no top-level "%s" list.', file, key);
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
    error('testBuildRelationTimeRules:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
