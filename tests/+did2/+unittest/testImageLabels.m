function tests = testImageLabels
%TESTIMAGELABELS An image's v1 ontologyLabel is its variable; a labelled mask
%   migrates; a map waits for the dataset map; the label is consumed only
%   where its image migrated.
%
%   Decided by Jess Haley, 2026-12-11 [an image's label is its variable] and
%   2026-12-12 [labelled masks migrate; maps wait for the dataset map]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md; did-schema
%   #535). Covers did2.convert.imageLabelTerm (the node table),
%   did2.convert.imageLabels (the batch index), migrators_j.image_stack
%   (variable, mask calculation, map carry) and the batch pass
%   did2.convert.consumeImageLabels, on an imageStack fixture shaped as
%   testMigratorsJ's (testImageStackBecomesBodyBackedObservation) and a
%   v1 ontologyLabel as NDI's writer makes it (ontologyLabel.ontologyNode,
%   depends_on document_id -> the image).
%
%   UNVERIFIED when written: no MATLAB where it was written; CI is its first
%   run.
%
%   Run with:  results = runtests('did2.unittest.testImageLabels');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function setup(testCase) %#ok<INUSD>
did2.convert.migrationReport('begin');
end

% ---- the node table ----

function testTheNodeTableIsTheDecidedOne(testCase)
t = did2.convert.imageLabelTerm('EMPTY:0000130');
verifyEqual(testCase, t.role, 'mask');
verifyEqual(testCase, t.variable.node, 'NCIT:C85402');
verifyEqual(testCase, t.location.node, 'EMPTY:0000326');
t = did2.convert.imageLabelTerm('EMPTY:0000131');
verifyEqual(testCase, t.role, 'mask');
verifyEqual(testCase, t.variable.node, 'NCIT:C85402');
verifyEqual(testCase, t.location.node, 'EMPTY:0000325');
t = did2.convert.imageLabelTerm('EMPTY:0000132');
verifyEqual(testCase, t.role, 'map');
verifyEmpty(testCase, t.variable);
t = did2.convert.imageLabelTerm('EMPTY:0000129');
verifyEqual(testCase, t.role, 'image');
verifyEqual(testCase, t.variable.node, 'NCIT:C91063');
t = did2.convert.imageLabelTerm('EMPTY:0000133');
verifyEqual(testCase, t.role, 'image');
verifyEqual(testCase, t.variable.node, 'EMPTY:0000133');
t = did2.convert.imageLabelTerm('EDAM:data_1286');
verifyEqual(testCase, t.role, '', 'any other node is not an image label');
end

function testTheIndexReadsOneNodePerImage(testCase)
did2.convert.imageLabels('reset');
did2.convert.imageLabels('load', {stack('is_01', 'a stack'), label('lab_1', 'is_01', 'EMPTY:0000133'), ...
    label('lab_2', 'is_02', 'EMPTY:0000130'), label('lab_3', 'is_02', 'EMPTY:0000131')});
verifyEqual(testCase, did2.convert.imageLabels('get', 'is_01'), 'EMPTY:0000133');
[n, why] = did2.convert.imageLabels('get', 'is_02');
verifyEmpty(testCase, n);
verifyEqual(testCase, why, 'several_nodes');
[n, why] = did2.convert.imageLabels('get', 'is_09');
verifyEmpty(testCase, n);
verifyEqual(testCase, why, 'no_label');
did2.convert.imageLabels('reset');
end

% ---- image_stack and the batch pass ----

function testAnImagesLabelIsItsVariableAndTheLabelIsConsumed(testCase)
out = run({stack('is_01', 'a two-photon stack'), label('lab_1', 'is_01', 'EMPTY:0000129')});
obs = docById(out, 'is_01');
assertNotEmpty(testCase, obs, 'the image did not migrate');
verifyEqual(testCase, did2.unittest.helpers.classKey(obs), 'observation+intensity');
verifyEqual(testCase, obs.get('statement.variable').node, 'NCIT:C91063', ...
    'EMPTY:0000129 video recording is written as Video Recording');
verifyEmpty(testCase, docById(out, 'lab_1'), 'the label was not consumed');
r = out.image_label_consumption;
verifyEqual(testCase, r.labels_seen, 1);
verifyEqual(testCase, r.consumed, 1);
end

function testAKeptNodeIsTheVariableAsWritten(testCase)
out = run({stack('is_01', 'a stack'), label('lab_1', 'is_01', 'EMPTY:0000133')});
verifyEqual(testCase, docById(out, 'is_01').get('statement.variable').node, 'EMPTY:0000133');
verifyEmpty(testCase, docById(out, 'lab_1'));
end

function testALabelledMaskIsALogicalCalculationWithItsLocation(testCase)
% a mask whose v1 label words read as a mask (carried, carry-154, without
% its label) migrates once its label names the region
out = run({stack('is_m', 'arena mask'), label('lab_m', 'is_m', 'EMPTY:0000130')});
m = docById(out, 'is_m');
assertNotEmpty(testCase, m, 'the labelled mask did not migrate');
verifyEqual(testCase, did2.unittest.helpers.classKey(m), 'calculation+logical');
verifyEqual(testCase, m.get('statement.variable').node, 'NCIT:C85402');
conds = m.get('statement.conditions');
if ~iscell(conds); conds = num2cell(conds); end
loc = conds(cellfun(@(c) isstruct(c.variable) && strcmp(c.variable.node, 'NCIT:C25341'), conds));
assertNumElements(testCase, loc, 1, 'one Location condition');
verifyEqual(testCase, loc{1}.term.node, 'EMPTY:0000326', 'Location = arena');
verifyEmpty(testCase, docById(out, 'lab_m'), 'the mask''s label was not consumed');
% the bacterial patch mask
out = run({stack('is_b', 'bacteria mask'), label('lab_b', 'is_b', 'EMPTY:0000131')});
conds = docById(out, 'is_b').get('statement.conditions');
if ~iscell(conds); conds = num2cell(conds); end
loc = conds(cellfun(@(c) isstruct(c.variable) && strcmp(c.variable.node, 'NCIT:C25341'), conds));
verifyEqual(testCase, loc{1}.term.node, 'EMPTY:0000325', 'Location = bacterial patch');
end

function testAnUnlabelledMaskIsStillCarried(testCase)
% CONTROL: without a label the mask words still carry it (carry-154)
out = run({stack('is_m', 'arena mask')});
m = docById(out, 'is_m');
assertNotEmpty(testCase, m);
verifyEqual(testCase, char(m.get('document_class.class_name')), 'imageStack');
end

function testAMapIsCarriedAndKeepsItsLabel(testCase)
out = run({stack('is_c', 'closest identifier map'), label('lab_c', 'is_c', 'EMPTY:0000132')});
c = docById(out, 'is_c');
assertNotEmpty(testCase, c);
verifyEqual(testCase, char(c.get('document_class.class_name')), 'imageStack', ...
    'a closest identifier map is carried whole as v1');
verifyNotEmpty(testCase, docById(out, 'lab_c'), 'a map''s label stays carried with it');
notes = out.summary.migration_notes;
verifyTrue(testCase, isfield(notes, 'carried_as_v1') && any(contains( ...
    cellstr(notes.carried_as_v1.ids), 'is_c')), 'the map is reported by id');
r = out.image_label_consumption;
verifyEqual(testCase, r.kept_map, 1);
verifyEqual(testCase, r.map_label_ids, {'lab_c'});
verifyEqual(testCase, r.consumed, 0);
end

function testTheLabelOfACarriedImageIsKept(testCase)
% an image carried for another reason (no subject) keeps its label
s = stack('is_n', 'a stack');
s.depends_on = struct('name', {'subject_id'}, 'value', {''});
out = run({s, label('lab_n', 'is_n', 'EMPTY:0000133')});
verifyNotEmpty(testCase, docById(out, 'lab_n'));
verifyEqual(testCase, out.image_label_consumption.kept_target_carried, 1);
end

% ---- fixtures ----

function out = run(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
out = did2.convert.consumeImageLabels(out, 'Validate', false, 'TargetVersion', 'did_v2');
end

function v1 = stack(id, labelText)
v1 = struct();
v1.document_class = struct('class_name', 'imageStack', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', id, 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.imageStack = struct('formatOntology', 'EDAM:format_3591', 'label', labelText);
v1.imageStack_parameters = struct('data_type', 'uint8', ...
    'dimension_order', 'YX', 'dimension_size', [64 64], ...
    'dimension_scale', [1 1], 'clocktype', 'dev_local_time', 'timestamp', 0);
end

function v1 = label(id, target, node)
% NDI's writer (+setup/+conv/+haley/doImport.m): ontologyLabel.ontologyNode
% and one edge, document_id, to the image
v1 = struct();
v1.document_class = struct('class_name', 'ontologyLabel', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'document_id'}, 'value', {target});
v1.base = struct('id', id, 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.ontologyLabel = struct('ontologyNode', node);
end

function d = docById(out, id)
d = [];
for k = 1:numel(out.migrated)
    x = out.migrated{k};
    try
        xid = char(did2.document.idOf(x.toStruct()));
    catch
        xid = '';
    end
    if strcmp(xid, id)
        d = x;
        return;
    end
end
end
