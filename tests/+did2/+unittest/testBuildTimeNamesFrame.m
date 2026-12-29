function tests = testBuildTimeNamesFrame
%TESTBUILDTIMENAMESFRAME A time names its frame unless its reading is a date.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%     Decided by Jess Haley, 2026-12-27 [every time names its frame]: "a time
%       with no frame is refused unless its reading is a calendar date, both
%       a statement's inline time (rule `interaction_has_time` ...) and a
%       `time_reference` document". VH-Lab/DID-matlab#742,
%       Waltham-Data-Science/did-schema#656.
%     Decided by Jess Haley, 2026-12-29 [a relation's time names its frame]:
%       "yes" (to "Should a relation's own time, when it has one, have to
%       name its frame unless it's a calendar date?"); a relation with no
%       time stays allowed.
%
%   +did2/+build/private/checkRules.m checks it under two names:
%
%     interaction_has_time          (declared on `interaction` by did-schema)
%                                   an interaction's inline time with no
%                                   `frame_id` and a reading that is not a
%                                   date, or no reading, is refused. A
%                                   shared time's frame is on its own
%                                   document.
%     time_names_frame_unless_date  (the builder's name) the same on a
%                                   `time_reference` document (the document
%                                   is the time) and on a directed
%                                   relation's inline time, when it has
%                                   one; a relation with no inline time
%                                   passes.
%
%   A date reading is one whose every given end is a `datetime` cell (a
%   calendar date or a date-time, with or without a zone): did-schema
%   time_reference.json `value.start`, "`datetime` is a date reading: ISO
%   8601 date or date-time"; [a bare date-time has no frame and no origin
%   relation] (Jess Haley, 2026-12-02).
%
%   setupOnce copies the loaded schema set and, in the COPY only, declares
%   time_names_frame_unless_date on `time_reference` and `directed_relation`
%   unless the class already declares it (siblings first: did-schema declares
%   it after this lands). A missing anchor is an error, never a skip.
%
%   Documents are built with 'Validate', false: the subject is checkRules,
%   which runs before validation, and the ids are made up.
%
%   Run with:  results = runtests('did2.unittest.testBuildTimeNamesFrame');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build time-frame rule tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
declareRule(tmp, 'time_reference', ruleName());
declareRule(tmp, 'directed_relation', ruleName());
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== an interaction's inline time ==========================

function testAnInlineSecondsReadingWithNoFrameIsRefused(testCase)
verifyFrameRule(testCase, @() observation(testCase, 'Fields', struct('time_reference', ...
    struct('value', reading(secs(2), secs(3))))), 'interaction_has_time');
end

function testAnInlineTimeWithNoReadingAndNoFrameIsRefused(testCase)
% a time with nothing but its clock's precision places nothing
verifyFrameRule(testCase, @() observation(testCase, 'Fields', struct('time_reference', ...
    struct('clock_tolerance', secs(5)))), 'interaction_has_time');
end

function testAFramedInlineSecondsReadingBuilds(testCase)
% CONTROL: the same reading, framed by an epoch
ep = newId();
doc = observation(testCase, 'Edges', struct('frame_id', ep), ...
    'Fields', struct('time_reference', struct('origin_relation', within(), ...
    'value', reading(secs(2), secs(3)))));
verifyEqual(testCase, edge(doc, 'frame_id'), {ep});
end

function testAnInlineDateWithNoFrameBuilds(testCase)
% the date exception: a calendar date, an instant and a local date-time
for u = {'2021-11-16', '2021-11-16T10:00:00Z', '2021-11-16T10:00:00'}
    doc = observation(testCase, 'Fields', struct('time_reference', ...
        struct('value', reading(dateCell(u{1}), []))));
    verifyEmpty(testCase, edge(doc, 'frame_id'), u{1});
end
doc = observation(testCase, 'Fields', struct('time_reference', ...
    struct('value', reading(dateCell('2021-11-16'), dateCell('2021-11-18')))));
verifyEmpty(testCase, edge(doc, 'frame_id'), 'a date interval');
end

function testASharedTimeNeedsNoFrameOnTheInteraction(testCase)
% CONTROL: a shared time names its frame on its own document
doc = observation(testCase, 'TimeReferenceIds', {newId()});
verifyEmpty(testCase, edge(doc, 'frame_id'));
end

% ===================== a time_reference document =============================

function testASecondsTimeWithNoFrameIsRefused(testCase)
verifyFrameRule(testCase, @() did2.build.timeReference('StartSeconds', 0, 'EndSeconds', 1, ...
    'SessionId', testCase.TestData.sid, 'Validate', false), ruleName());
end

function testASecondsTimeWithAnOriginButNoFrameIsRefused(testCase)
% the decision as written: an origin is not a frame. NDI-matlab writes this
% shape today (+ndi/+setup/+conv/+dabrowska/sliceTetanus.m, a window after
% an epoch's end), a question for the team in VH-Lab/DID-matlab#764
verifyFrameRule(testCase, @() did2.build.timeReference('Origin', newId(), ...
    'OriginRelation', within(), 'StartSeconds', 0, 'EndSeconds', 1, ...
    'SessionId', testCase.TestData.sid, 'Validate', false), ruleName());
end

function testATimeWithNoReadingAndNoFrameIsRefused(testCase)
verifyFrameRule(testCase, @() did2.build.timeReference('ClockTolerance', 5, ...
    'SessionId', testCase.TestData.sid, 'Validate', false), ruleName());
end

function testAFramedTimeBuilds(testCase)
% CONTROL: framed, with a reading and with none
ep = newId();
t = did2.build.timeReference('Frame', ep, 'OriginRelation', within(), ...
    'StartSeconds', 0, 'EndSeconds', 1, 'SessionId', testCase.TestData.sid, 'Validate', false);
verifyEqual(testCase, edge(t, 'frame_id'), {ep});
t = did2.build.timeReference('Frame', ep, 'OriginRelation', within(), ...
    'SessionId', testCase.TestData.sid, 'Validate', false);
verifyEqual(testCase, edge(t, 'frame_id'), {ep});
end

function testADateTimeWithNoFrameBuilds(testCase)
% the date exception (a treatment's onset, did2.convert's jTreatmentAnchor)
for u = {'2021-11-16', '2021-11-16T10:00:00Z', '2021-11-16T10:00:00'}
    t = did2.build.timeReference('StartDatetime', u{1}, ...
        'SessionId', testCase.TestData.sid, 'Validate', false);
    verifyEmpty(testCase, edge(t, 'frame_id'), u{1});
end
t = did2.build.timeReference('StartDatetime', '2021-11-16', 'EndDatetime', '2021-11-18', ...
    'SessionId', testCase.TestData.sid, 'Validate', false);
verifyEmpty(testCase, edge(t, 'frame_id'), 'a date interval');
end

% ===================== a directed relation's inline time =====================

function testATimelessRelationBuilds(testCase)
% CONTROL: a relation with no time stays allowed
doc = relation(testCase, {});
verifyEmpty(testCase, edge(doc, 'frame_id'));
verifyEmpty(testCase, edge(doc, 'time_reference_id'));
end

function testARelationWithASharedTimeBuilds(testCase)
% CONTROL: the shared time names its frame on its own document
t = newId();
doc = relation(testCase, {'TimeReferenceIds', {t}});
verifyEqual(testCase, edge(doc, 'time_reference_id'), {t});
end

function testARelationSecondsTimeWithNoFrameIsRefused(testCase)
verifyFrameRule(testCase, @() relation(testCase, {'TimeReference', ...
    struct('value', reading(secs(0), secs(1)))}), ruleName());
end

function testARelationTimeWithNoReadingAndNoFrameIsRefused(testCase)
verifyFrameRule(testCase, @() relation(testCase, {'TimeReference', ...
    struct('clock_tolerance', secs(5))}), ruleName());
end

function testTheEnsembleShapeBuilds(testCase)
% CONTROL: NDI-matlab's ensemble membership, an inline time with no reading
% "happens during" its frame, the epoch
ep = newId();
doc = relation(testCase, {'TimeReference', struct('origin_relation', within()), ...
    'FrameIds', {ep}});
verifyEqual(testCase, edge(doc, 'frame_id'), {ep});
end

function testARelationDateWithNoFrameBuilds(testCase)
for u = {'2021-11-16', '2021-11-16T10:00:00Z', '2021-11-16T10:00:00'}
    doc = relation(testCase, {'TimeReference', struct('value', reading(dateCell(u{1}), []))});
    verifyEmpty(testCase, edge(doc, 'frame_id'), u{1});
end
end

% ===================== helpers ==============================================

function n = ruleName()
n = 'time_names_frame_unless_date';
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

function t = within()
t = struct('node', 'RO:0002092', 'name', 'happens during');
end

function doc = observation(testCase, varargin)
doc = did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'voltage', 'Validate', false, varargin{:});
end

function doc = relation(testCase, opts)
doc = did2.build.directedRelation(newId(), newId(), did2.build.term('BFO:0000050', 'part of'), ...
    'SessionId', testCase.TestData.sid, 'Validate', false, opts{:});
end

function ids = edge(doc, name)
ids = {};
if isa(doc, 'did2.document'); doc = doc.documentProperties; end
for k = 1:numel(doc.depends_on)
    if strcmp(doc.depends_on(k).name, name)
        ids{end+1} = doc.depends_on(k).document_id; %#ok<AGROW>
    end
end
end

function verifyFrameRule(testCase, fn, name)
% refused under NAME, and for the frame (not for having no time at all)
try
    fn();
    verifyFail(testCase, sprintf('no error; wanted did2:build:ruleViolated for %s', name));
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', err.message);
    verifySubstring(testCase, err.message, name);
    verifySubstring(testCase, err.message, 'names no frame (`frame_id`)');
end
end

% ---- the schema copy --------------------------------------------------------

function declareRule(root, className, name)
% add NAME to the `rules` of CLASSNAME's file in the schema copy at ROOT,
% unless the class declares it already. Inserted as text: a jsondecode /
% jsonencode round trip would change what is tested.
file = classFile(root, className);
txt = fileread(file);
s = jsondecode(txt);
if isfield(s, 'rules') && ~isempty(s.rules)
    items = s.rules;
    if isstruct(items); items = num2cell(items); end
    if any(cellfun(@(r) isstruct(r) && isfield(r, 'name') && strcmp(r.name, name), items))
        return;
    end
end
item = sprintf(['{"name": "%s", "fields": [], ' ...
    '"statement": "declared for testBuildTimeNamesFrame"}'], name);
[~, e] = regexp(txt, '\n    "rules":\s*\[', 'once');
if isempty(e)
    % no top-level `rules` list: add one as the class's first key
    [~, e] = regexp(txt, '^\s*\{', 'once');
    if isempty(e)
        error('testBuildTimeNamesFrame:anchor', '%s does not start with "{".', file);
    end
    txt = [txt(1:e) newline '    "rules": [' item '],' txt(e+1:end)];
else
    rest = txt(e+1:end);
    if isempty(regexp(rest, '^\s*\]', 'once'))
        item = [item ', '];
    end
    txt = [txt(1:e) item rest];
end
fid = fopen(file, 'w');
if fid < 0
    error('testBuildTimeNamesFrame:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end

function file = classFile(root, className)
% the class file anywhere in the copied set (flat, or in folders by family)
hits = dir(fullfile(root, '**', [className '.json']));
if numel(hits) ~= 1
    error('testBuildTimeNamesFrame:anchor', ...
        'expected one %s.json under %s; found %d.', className, root, numel(hits));
end
file = fullfile(hits(1).folder, hits(1).name);
end
