function tests = testUnnamedProbeSessions
% testUnnamedProbeSessions - did2.convert.unnamedProbeSessions: a probe no
%   document names states its v1 session by a "participates in" relation;
%   a named probe gets none.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
%   2026-12-20 [a probe nothing names states its session]
%   (VH-Lab/DID-matlab#706).

tests = functiontests(localfunctions);
end

function testAnUnnamedProbeStatesItsSessionAndANamedOneDoesNot(testCase)
% E1 is named by nothing (an assertion about it does not name it); E2 is the
% instrument of an observation; E3 is named by nothing but its v1 element
% names no session
r = struct('migrated', {migrated()});
out = did2.convert.unnamedProbeSessions(r, v1Bodies());
rep = out.probe_session_participation;
verifyEqual(testCase, rep.documents, 5, 'the denominator: the migrated documents read');
if ~did2.convert.writesParticipation()
    verifyFalse(testCase, rep.measured, 'nothing is written where membership is not stated');
    verifyNotEmpty(testCase, rep.why);
    verifyEqual(testCase, numel(out.migrated), 5);
    return;
end
verifyTrue(testCase, rep.measured);
verifyEqual(testCase, rep.probes, 3);
verifyEqual(testCase, rep.named, 1, 'E2');
verifyEqual(testCase, rep.written, 1, 'E1');
verifyEqual(testCase, rep.written_ids, {'E1'});
verifyEqual(testCase, rep.no_v1_session, 1, 'E3: no session is invented');
verifyEqual(testCase, rep.no_v1_session_ids, {'E3'});
verifyEqual(testCase, numel(out.migrated), 6, 'one relation added, nothing else');
rb = out.migrated{end}.toStruct();
verifyEqual(testCase, char(rb.document_class.class_name), 'directed_relation');
verifyEqual(testCase, did2.document.blockOf(rb, 'directed_relation').relation.node, 'RO:0000056');
child = did2.convert.v1read.readDependsOn(rb, 'Name', '^child_id$');
parent = did2.convert.v1read.readDependsOn(rb, 'Name', '^parent_id$');
verifyEqual(testCase, char(child(1).document_id), 'E1');
verifyEqual(testCase, char(parent(1).document_id), 'S1');
% stamped with the v1 element's datestamp, not the wall clock, so two runs
% write the same document
verifyEqual(testCase, char(rb.document_creation_timestamp), '2026-01-02T03:04:05.000Z');
% run again: E1 now states its session, so nothing more is written, and the
% relation's id is the same as a second run would mint
again = did2.convert.unnamedProbeSessions(out, v1Bodies());
verifyEqual(testCase, again.probe_session_participation.written, 0);
verifyEqual(testCase, again.probe_session_participation.stated, 1);
verifyEqual(testCase, numel(again.migrated), 6);
fresh = did2.convert.unnamedProbeSessions(r, v1Bodies());
verifyEqual(testCase, did2.document.idOf(fresh.migrated{end}.toStruct()), ...
    did2.document.idOf(rb), 'the id is derived, not random');
end

% ---- fixtures ----

function m = migrated()
dev = struct('node', did2.build.vocabulary('entity_type', 'device'), 'name', 'device');
m = {flat('E1', 'entity', {}, struct('name', {}, 'value', {}), 'type', dev), ...
    flat('E2', 'entity', {}, struct('name', {}, 'value', {}), 'type', dev), ...
    flat('E3', 'entity', {}, struct('name', {}, 'value', {}), 'type', dev), ...
    flat('A1', 'assertion', {'statement'}, struct('name', {'entity_id'}, 'value', {'E1'})), ...
    flat('O2', 'observation', {'interaction', 'statement'}, ...
        struct('name', {'instrument_id'}, 'value', {'E2'}))};
end

function b = v1Bodies()
b = {v1Element('E1', 'S1'), v1Element('E2', 'S1'), v1Element('E3', ''), ...
    struct('document_class', struct('class_name', 'subject'), ...
        'base', struct('id', 'SUBJ', 'session_id', 'S1'))};
end

function e = v1Element(id, sid)
e = struct('document_class', struct('class_name', 'element'), ...
    'base', struct('id', id, 'session_id', sid, 'datestamp', '2026-01-02T03:04:05.000Z'), ...
    'element', struct('name', id, 'type', 'stimulator', 'direct', true));
end

function d = flat(id, cls, supers, deps, varargin)
d = struct('id', id, 'document_class', struct('class_name', cls, ...
    'schema_version', did2.schema.v2Stamp(), 'superclasses', struct('class_name', supers)), ...
    'depends_on', deps);
for k = 1:2:numel(varargin)
    d.(varargin{k}) = varargin{k + 1};
end
end
