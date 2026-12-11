function tests = testResolveDatasetEntitiesBothLayouts
%TESTRESOLVEDATASETENTITIESBOTHLAYOUTS did2.convert.resolveDatasetEntities
%   gives the same result on a nested schema and on a flat copy of it.
%
%   The pass read the entity type, local_identifier and global_identifier,
%   the relation of a membership, and base.name through did2.document/get
%   with class-prefixed paths ('entity.type', 'base.name', ...). On a flat
%   document those reads worked only through the switch-window read aliases
%   ([class-prefixed reads through the switch window], [base.id read through
%   the switch window], did-schema did_v2_go_forward_class_audit.md, Jess
%   Haley), which go with the switch (did-schema #414 step 10). It reads the
%   class blocks through did2.document.blockOf now, and base.name only from a
%   nested `base` block.
%
%   The same v1 batch (a dataset_remote, two v1 session documents stored with
%   the dataset, and a session_in_a_dataset naming a session that is not in
%   the batch) is migrated and resolved once on the nested schema and once on
%   a flat copy with kind cells (did2.unittest.helpers.flatLayoutSchema), and
%   the two reports and outcomes are compared.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping the both-layout dataset-entity test');
testCase.addTeardown(@() did2.unittest.helpers.restoreSchemaPath(testCase));
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
nested = did2.unittest.helpers.useNestedSchema(testCase);
testCase.assertFalse(nested.isFlat(), 'the premise is a nested schema');
[outN, repN] = resolve();
[~, flat] = did2.unittest.helpers.flatLayoutSchema(testCase, 'KindCells', true);
testCase.assertTrue(flat.isFlat(), 'the copy is flat');
[outF, repF] = resolve();
testCase.TestData.nested = struct('out', outN, 'rep', repN);
testCase.TestData.flat = struct('out', outF, 'rep', repF);
end

function testTheFlatRunMadeFlatDocuments(testCase)
docs = testCase.TestData.flat.out.migrated;
testCase.assertNotEmpty(docs, 'the flat run migrated nothing');
ds = datasetEntities(docs);
testCase.assertNumElements(ds, 1);
s = ds{1}.toStruct();
verifyFalse(testCase, isfield(s, 'entity'), 'the dataset entity is flat (no entity block)');
verifyTrue(testCase, isfield(s, 'id'));
end

function testTheReportsAreTheSame(testCase)
n = testCase.TestData.nested.rep;
f = testCase.TestData.flat.rep;
verifyTrue(testCase, n.ran && f.ran, 'the pass ran on both schemas');
verifyGreaterThan(testCase, n.migrated_before, 0, 'the denominator');
names = {'migrated_before', 'migrated_after', 'dataset_entities_seen', ...
    'distinct_dataset_ids', 'duplicates_dropped_poorer_richness', ...
    'duplicate_ties_incumbent_kept', 'membership_relations_seen', ...
    'membership_kept_child_present', 'membership_dropped_child_absent', ...
    'membership_dropped_no_child_edge', 'session_entities_dropped_dataset_id', ...
    'dataset_local_identifier_from_session', 'dataset_local_identifier_conflicts', ...
    'documents_removed'};
for k = 1:numel(names)
    verifyEqual(testCase, f.(names{k}), n.(names{k}), names{k});
end
% the control: the batch exercises the reads this pass makes
verifyEqual(testCase, n.session_entities_dropped_dataset_id, 2);
verifyEqual(testCase, n.dataset_local_identifier_from_session, 1);
verifyEqual(testCase, n.dataset_local_identifier_conflicts, 1);
fprintf('membership relations seen: nested %d, flat %d\n', ...
    n.membership_relations_seen, f.membership_relations_seen);
end

function testTheDatasetEntityIsTheSame(testCase)
for run = {'nested', 'flat'}
    ds = datasetEntities(testCase.TestData.(run{1}).out.migrated);
    assertNumElements(testCase, ds, 1, run{1});
    e = did2.document.blockOf(ds{1}, 'entity');
    verifyEqual(testCase, char(did2.document.idOf(ds{1})), 'dsid_1', run{1});
    verifyEqual(testCase, char(e.local_identifier), 'first_ref', ...
        [run{1} ': the first reference is kept; the second does not overwrite it']);
end
end

% ------------------------------------------------------------------ fixtures

function [out, rep] = resolve()
batch = {jsonencode(datasetRemoteDoc()), jsonencode(sessionDoc('s_a', 'first_ref')), ...
    jsonencode(sessionDoc('s_b', 'second_ref')), jsonencode(sessionInADatasetDoc('absent_sess'))};
out = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
[out, rep] = did2.convert.resolveDatasetEntities(out, 'Validate', false, 'TargetVersion', 'did_v2');
end

function ds = datasetEntities(docs)
ds = {};
for k = 1:numel(docs)
    b = did2.document.blockOf(docs{k}, 'entity');
    if isstruct(b) && isscalar(b) && isfield(b, 'type') ...
            && did2.build.isVocabulary(b.type, 'entity_type', 'dataset')
        ds{end+1} = docs{k}; %#ok<AGROW>
    end
end
end

function v1 = datasetRemoteDoc()
% as testMigratorsJ's fixture: a bare dataset stub on dsid_1
v1 = struct();
v1.document_class = struct('class_name', 'dataset_remote', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', 'dr_01', 'session_id', 'dsid_1', ...
    'name', 'remote', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.dataset_remote = struct('dataset_id', 'd-12345', 'organization_id', 'ndicloud-lab');
end

function v1 = sessionDoc(id, ref)
% a v1 session document stored with the dataset ([dataset session reference])
v1 = struct('document_class', struct('class_name', 'session', ...
        'class_version', '1.0.0', 'superclasses', struct('class_name', {'base'}, ...
        'class_version', {'1.0.0'})), ...
    'base', struct('id', id, 'session_id', 'dsid_1', 'name', 'ts', ...
        'datestamp', '2024-06-01T12:00:00.000Z'), ...
    'session', struct('reference', ref));
end

function v1 = sessionInADatasetDoc(memberSession)
% as testMigratorsJ's fixture: an ingested membership, opener stated
v1 = struct();
v1.document_class = struct('class_name', 'session_in_a_dataset', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', 'sid_01', 'session_id', 'dsid_1', ...
    'name', 'sid', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.session_in_a_dataset = struct('session_id', memberSession, 'is_linked', 0, ...
    'session_creator', 'ndi.session.dir');
end
