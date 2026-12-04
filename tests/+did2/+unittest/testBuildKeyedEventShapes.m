function tests = testBuildKeyedEventShapes
%TESTBUILDKEYEDEVENTSHAPES The unpacked marker and text channels of an
%   ingested events file: a `label` or `text` observation whose value is in a
%   sampled_body keyed to a standalone `time` value of the event times.
%
%   Decided by Jess Haley, 2026-11-17 [event channels are time-valued
%   observations] (did-schema did_v2_go_forward_class_audit.md): "a marker
%   channel is a `label` value (one code per event ...) keyed to a `time`
%   value of the event times; a text channel is a `text` value keyed the same
%   way". Its DID-matlab half reads "Build pending: DID-matlab (validator and
%   builders for the keyed shapes, if any rule is new)" (VH-Lab/DID-matlab#487).
%
%   These tests build both shapes with the did2 builders, call for call as
%   NDI-matlab's ndi.migrate.internal.ingestedArchiveBodies/eventDocuments
%   does (same classes, value kinds, terms, conditions, edges, dimensions,
%   covariates, byte order and formats), but with validation ON (NDI passes
%   'Validate', false and turns the term registry off), so
%   did2.schema.cache/validateDocument runs with the default strict modes.
%   They then check the set with did2.validate.references. Two controls show
%   the checks are live: a body whose `key_id` names no value is reported as
%   an orphan, and an observation with neither a value nor `data_body` is
%   refused by value_inline_or_body.
%
%   No new rule: every rule the schema declares on these classes is one
%   +did2/+build/private/checkRules.m already knows, and the keyed `time`
%   value needs no change (DID-matlab #452, testBuildUnevenTimeKey).
%
%   Run with:  results = runtests('did2.unittest.testBuildKeyedEventShapes');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping keyed event shape tests');
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the fixture ==========================================
% The terms are those ingestedArchiveBodies/eventDocuments writes.

function t = TIME()
t = struct('node', 'om:Time', 'name', 'time');
end

function t = BINARY()
t = struct('node', 'EDAM:format_2333', 'name', 'Binary format');
end

function t = JSON()
t = struct('node', 'EDAM:format_3464', 'name', 'JSON');
end

function [chanTerm, variable] = channelTerms(type)
switch type
    case 'marker'
        chanTerm = struct('node', 'EMPTY:0000377', 'name', 'marker channel');
        variable = struct('node', 'NCIT:C25162', 'name', 'Code');
    case 'text'
        chanTerm = struct('node', 'EMPTY:0000410', 'name', 'text channel');
        variable = struct('node', 'NCIT:C44272', 'name', 'Annotation');
end
end

function f = fixture(type, varargin)
% One unpacked channel of TYPE ('marker' -> a label observation, 'text' -> a
% text observation): the time value of its event times, that value's body,
% the observation, and the observation's body keyed to the time value.
% 'KeyIds', C replaces the key list of the observation's body (a control).
% The ids the set points at but does not hold are f.external.
opts = struct('KeyIds', {[]});
for k = 1:2:numel(varargin)
    opts.(varargin{k}) = varargin{k + 1};
end
f.type = type;
f.sid = did.ido.unique_id();
f.entityId = did.ido.unique_id();          % the wired device (p.entity)
f.sysId = did.ido.unique_id();             % the acquisition system
f.anchors = {did.ido.unique_id()};         % the epoch's time reference
srcId = did.ido.unique_id();               % the ingested archive document
number = 1;
n = 5;                                     % events in the channel
key = sprintf('%s|%s|%d', srcId, type, number);
[chanTerm, variable] = channelTerms(type);
obsId = did2.convert.mintId('unpacked event channel', key);
datumType = 'float64';
if strcmp(type, 'text'); datumType = 'utf8'; end
common = {'DataBody', true, 'DatumType', datumType, 'TimeReferenceIds', f.anchors, ...
    'AcquisitionSystemId', f.sysId, ...
    'Conditions', did2.build.condition(chanTerm, 'Count', number), ...
    'Notes', sprintf('The %s channel of a test events file.', type), ...
    'Id', obsId, 'SessionId', f.sid};
% the time value of the event times, and its body
tvId = did2.convert.mintId('unpacked event times value', key);
f.tv = did2.build.document('time', struct('data_body', true, 'data_type', 'float64'), ...
    'Id', tvId, 'SessionId', f.sid);
f.tbody = did2.build.sampledBody(tvId, did2.build.dimension(TIME(), n), ...
    'ByteOrder', 'little', 'Format', BINARY(), ...
    'Id', did2.convert.mintId('unpacked event times body', key), ...
    'SessionId', f.sid);
if strcmp(type, 'marker')
    f.obs = did2.build.statement('observation', f.entityId, variable, [], ...
        'ValueKind', 'label', common{:});
    fmt = {'ByteOrder', 'little', 'Format', BINARY()};
else
    f.obs = did2.build.statement('observation', f.entityId, variable, [], ...
        'ValueKind', 'text', common{:});
    fmt = {'Format', JSON()};
end
keyIds = {tvId};
if ~isempty(opts.KeyIds); keyIds = opts.KeyIds; end
f.body = did2.build.sampledBody(obsId, did2.build.dimension(TIME(), n), ...
    'Covariates', did2.build.covariate(TIME(), 0, 'Key', 0), 'KeyIds', keyIds, ...
    fmt{:}, ...
    'Id', did2.convert.mintId('unpacked event channel body', key), ...
    'SessionId', f.sid);
f.all = {f.tv, f.tbody, f.obs, f.body};
f.external = [{f.sid, f.entityId, f.sysId}, f.anchors];
end

function ids = edgeIds(doc, name)
ids = {};
deps = doc.depends_on;
if isstruct(deps); deps = num2cell(deps); end
for k = 1:numel(deps)
    if strcmp(char(deps{k}.name), name)
        ids{end+1} = char(deps{k}.document_id); %#ok<AGROW>
    end
end
end

function checkShape(testCase, f, kind)
verifyEqual(testCase, f.obs.document_class.class_name, 'observation');
verifyTrue(testCase, any(strcmp({f.obs.document_class.superclasses.class_name}, kind)), ...
    sprintf('the observation''s value kind is %s', kind));
verifyEqual(testCase, f.tv.document_class.class_name, 'time');
verifyEqual(testCase, edgeIds(f.tbody, 'owner_id'), {did2.document.idOf(f.tv)});
verifyEqual(testCase, edgeIds(f.body, 'owner_id'), {did2.document.idOf(f.obs)});
verifyEqual(testCase, edgeIds(f.body, 'key_id'), {did2.document.idOf(f.tv)});
c = did2.document.blockOf(f.body, 'data').covariates(1);
verifyEqual(testCase, c.variable.node, 'om:Time');
verifyEqual(testCase, c.along, 0);
verifyEqual(testCase, c.key, 0);
verifyEqual(testCase, did2.document.blockOf(f.body, 'data').dimensions(1).n, did2.document.blockOf(f.tbody, 'data').dimensions(1).n);
end

function checkValidates(testCase, f)
cache = did2.schema.cache.shared();
for k = 1:numel(f.all)
    verifyWarningFree(testCase, @() cache.validateDocument(f.all{k}));
end
r = did2.validate.references(f.all, 'KnownIds', f.external);
verifyEqual(testCase, r.total_docs, numel(f.all));
verifyGreaterThan(testCase, r.edges_examined, 0);
verifyEqual(testCase, r.orphan_count, 0);
end

% ===================== the tests ============================================

function testMarkerChannelIsALabelKeyedToTime(testCase)
f = fixture('marker');
checkShape(testCase, f, 'label');
checkValidates(testCase, f);
end

function testTextChannelIsATextKeyedToTime(testCase)
f = fixture('text');
checkShape(testCase, f, 'text');
checkValidates(testCase, f);
end

function testAKeyIdNamingNoValueIsAnOrphan(testCase)
% control: the observation's body keys its time covariate to an id that no
% document in the set (or known outside it) holds
for type = {'marker', 'text'}
    missing = did.ido.unique_id();
    f = fixture(type{1}, 'KeyIds', {missing});
    r = did2.validate.references(f.all, 'KnownIds', f.external);
    verifyEqual(testCase, r.total_docs, numel(f.all));
    verifyEqual(testCase, r.orphan_count, 1, type{1});
    verifyEqual(testCase, r.orphans(1).edge_name, 'key_id');
    verifyEqual(testCase, r.orphans(1).edge_document_id, missing);
    % and taking the time value out of a well-formed set leaves the key dangling
    g = fixture(type{1});
    r = did2.validate.references(g.all([2, 3, 4]), 'KnownIds', g.external);
    names = {r.orphans.edge_name};
    verifyEqual(testCase, sum(strcmp(names, 'key_id')), 1, type{1});
end
end

function testAnObservationWithNoValueAndNoBodyIsRefused(testCase)
% control: the validator is live on these leaves -- neither an inline value
% nor `data_body` breaks value_inline_or_body. The time reference is given
% (an observation needs one, did2:build:missingEdge), so only the value is
% missing.
for kind = {'label', 'text'}
    [~, variable] = channelTerms(ternary(strcmp(kind{1}, 'label'), 'marker', 'text'));
    verifyError(testCase, @() did2.build.statement('observation', did.ido.unique_id(), ...
        variable, [], 'ValueKind', kind{1}, 'TimeReferenceIds', {did.ido.unique_id()}, ...
        'SessionId', did.ido.unique_id()), ...
        'did2:build:ruleViolated', kind{1});
end
end

function out = ternary(cond, a, b)
if cond; out = a; else; out = b; end
end
