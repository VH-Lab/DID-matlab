function tests = testUnchangedPassthroughIsV1
%TESTUNCHANGEDPASSTHROUGHISV1 A v1 document its migrator returns unchanged leaves pass 1 as v1 wrote it.
%
%   Decided by Jess Haley, 2026-12-16 [unchanged passthroughs are v1 as
%   written] (did-schema docs/plans/did_v2_go_forward_class_audit.md): "pass 1
%   hands every unchanged v1 document on exactly as v1 wrote it, as [handed-on
%   are v1 as written] does". Before it, such a document (`ontologyLabel`,
%   `fileReference`, `imageStack`, ...) left pass 1 with its `datestamp`
%   renamed to `base.creation_timestamp`, its `session_id` dropped and a did_v2
%   stamp, and NDI's last step turned it back into v1.
%
%   What is pinned: the document comes out stamped did_v1 and otherwise
%   identical to its v1 source (`base.datestamp` and `base.session_id` where v1
%   wrote them); it is recorded as a passthrough whose body is what was
%   emitted, so ndi.migrate.internal.carryUnchangedAsV1 still finds it
%   unchanged; it is NOT recorded as carried (no carry note, source_outputs
%   `carried` false), so a batch pass that converts it still can; and the
%   summary counts it under handed_on_as_v1.unchanged_handed_on.
%
%   Run with:  results = runtests('did2.unittest.testUnchangedPassthroughIsV1');

tests = functiontests(localfunctions);
end

function testAnUnchangedLabelIsHandedOnAsV1WroteIt(testCase)
v1 = haleyLabel('lab_pv1', 'is_pv1', 'EMPTY:0000129');
out = did2.convert.v1_to_v2({v1}, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
assertEqual(testCase, numel(out.migrated), 1, 'one document in, one out');
s = out.migrated{1}.toStruct();
verifyEqual(testCase, char(s.document_class.schema_version), 'did_v1', ...
    'an unchanged passthrough is stamped did_v1');
verifyEqual(testCase, s.base.datestamp, v1.base.datestamp, ...
    'base.datestamp is kept where v1 wrote it');
verifyFalse(testCase, isfield(s.base, 'creation_timestamp'), ...
    'base.datestamp was renamed');
verifyEqual(testCase, s.base.session_id, v1.base.session_id, ...
    'base.session_id is kept where v1 wrote it');
bare = s;
bare.document_class = rmfield(bare.document_class, 'schema_version');
verifyTrue(testCase, isequaln(bare, v1), ...
    'apart from the stamp, the document is not its v1 source');
end

function testItIsAPassthroughNotACarry(testCase)
v1 = haleyLabel('lab_pv2', 'is_pv2', 'EMPTY:0000131');
out = did2.convert.v1_to_v2({v1}, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
assertEqual(testCase, numel(out.passthrough), 1, 'not recorded as a passthrough');
verifyTrue(testCase, isequaln(out.passthrough(1).body, out.migrated{1}.toStruct()), ...
    'the passthrough record is not the emitted body');
verifyEqual(testCase, numel(out.source_outputs), 1);
verifyFalse(testCase, logical(out.source_outputs(1).carried), ...
    'an unchanged passthrough is recorded as carried');
verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
    'an unchanged passthrough has a carry note');
h = out.summary.handed_on_as_v1;
verifyEqual(testCase, h.unchanged_handed_on, 1);
verifyEqual(testCase, h.bodies_handed_on, 0, ...
    'counted as a HAND_ON_CLASSES document');
end

function testItIsStillUnchangedForNdiLastStep(testCase)
% what ndi.migrate.internal.carryUnchangedAsV1 compares: the document of its
% id at the end against the recorded body (isequaln); with no later step it is
% the same, so NDI stores its v1 source as before
v1 = haleyLabel('lab_pv3', 'is_pv3', 'EMPTY:0000257');
out = did2.convert.v1_to_v2({v1}, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
assertEqual(testCase, numel(out.passthrough), 1);
verifyTrue(testCase, isequaln(out.migrated{1}.toStruct(), out.passthrough(1).body));
end

% ===================== helpers =================================================

function v1 = haleyLabel(id, stackId, node)
% ndi.document('ontologyLabel', 'ontologyLabel', struct('ontologyNode', ...))
% + session.newdocument, then set_dependency_value('document_id', ...)
% (as testRawV1RoundTripImage builds it)
tpl = loadTemplate('ontologyLabel');
btpl = loadTemplate('base');
v1 = struct();
v1.base = btpl.base;
v1.base.id = id;
v1.base.session_id = '41269430c597c3e6_c0c9895d35d19b54';
v1.base.datestamp = '2025-09-04T16:17:18.000Z';
v1.depends_on = tpl.depends_on;
v1.depends_on.value = stackId;
v1.document_class = tpl.document_class;
v1.ontologyLabel = struct('ontologyNode', node);
v1 = jsondecode(jsonencode(v1));
end

function tpl = loadTemplate(name)
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', [name '.json']);
tpl = jsondecode(fileread(f));
end
