function tests = testMintId
%TESTMINTID did2.convert.mintId: deterministic ids for the documents the
%   migration mints (practice (b) of [migration reliability practices], Jess
%   Haley, 2026-10-26, did-schema V_eta_go_forward_class_audit.md): derived
%   from the source id and the role, so two runs on the same input give the
%   same ids; random outside a migration, as before.
tests = functiontests(localfunctions);
end

function teardown(~)
did2.convert.mintId('-reset');
end

function testTheFormatIsDidIdo(testCase)
did2.convert.mintId('-reset');
src = did.ido.unique_id();
did2.convert.mintId('-push', src);
a = did2.convert.mintId('build:manipulation');
verifyTrue(testCase, did.ido.isvalid(a), a);
verifyEqual(testCase, a(1:16), src(1:16), 'the time half is the source''s');
did2.convert.mintId('-push', 'not_a_did_ido_id');
b = did2.convert.mintId('build:manipulation');
verifyTrue(testCase, did.ido.isvalid(b), b);
end

function testTwoRunsGiveTheSameIds(testCase)
ids1 = runOnce();
ids2 = runOnce();
verifyEqual(testCase, ids1, ids2);
verifyEqual(testCase, numel(unique(ids1)), numel(ids1), 'ids within a run are distinct');
    function ids = runOnce()
        did2.convert.mintId('-reset');
        ids = {};
        for s = {'41e1b2c3d4e5f607_0123456789abcdef', '41e1b2c3d4e5f608_0123456789abcdef'}
            did2.convert.mintId('-push', s{1});
            ids{end+1} = did2.convert.mintId('build:chemical'); %#ok<AGROW>
            ids{end+1} = did2.convert.mintId('build:chemical'); %#ok<AGROW>
            ids{end+1} = did2.convert.mintId('build:formulation'); %#ok<AGROW>
            ids{end+1} = did2.convert.mintId('file_uid', ['other_' s{1}]); %#ok<AGROW>
            did2.convert.mintId('-pop');
        end
    end
end

function testOutsideAContextItIsRandom(testCase)
did2.convert.mintId('-reset');
a = did2.convert.mintId('build:entity');
b = did2.convert.mintId('build:entity');
verifyNotEqual(testCase, a, b);
did2.convert.mintId('-push', '');
verifyNotEqual(testCase, did2.convert.mintId('x'), did2.convert.mintId('x'), ...
    'an empty key mints random ids');
end

function testTheMigrationMintsNoRandomIdWithoutASource(testCase)
% [migration reliability practices] (b), "two runs on the same input are
% identical": a mint made from the migration's own code (a did2.convert
% function on the stack) with no source key is an error, not a random id.
% did2.convert.contentId is such a caller; a body jsonencode cannot encode
% gives it no key.
did2.convert.mintId('-reset');
unencodable = struct('f', @sin);
assertEmpty(testCase, did2.convert.mintKey(unencodable), 'premise: no mint key');
verifyError(testCase, @() did2.convert.contentId('probe', unencodable), ...
    'did2:convert:mintId:noSource');
verifyEqual(testCase, did2.convert.mintId('-depth'), 0, 'contentId closes its context');
% the same call from outside the migration (this test) is random, as before
did2.convert.mintId('-push', '');
verifyNotEqual(testCase, did2.convert.mintId('x'), did2.convert.mintId('x'));
end

function testNoHashIsAnErrorNotARandomId(testCase)
% with no SHA-256 the id cannot be derived: an error, where it was a random
% id and a warning
did2.convert.mintId('-reset');
did2.convert.mintId('-push', '41e1b2c3d4e5f607_0123456789abcdef');
good = did2.convert.mintId('build:chemical');
verifyTrue(testCase, did.ido.isvalid(good), good);
did2.convert.mintId('-simulateNoHash', true);
verifyError(testCase, @() did2.convert.mintId('build:chemical'), ...
    'did2:convert:mintId:noHash');
verifyError(testCase, @() did2.convert.mintId('file_uid', 'some_source'), ...
    'did2:convert:mintId:noHash');
did2.convert.mintId('-reset');
did2.convert.mintId('-push', '41e1b2c3d4e5f607_0123456789abcdef');
verifyEqual(testCase, did2.convert.mintId('build:chemical'), good, ...
    '-reset clears the simulation');
end

function testPopToRestoresTheDepth(testCase)
did2.convert.mintId('-reset');
did2.convert.mintId('-push', 'a');
d = did2.convert.mintId('-depth');
did2.convert.mintId('-push', 'b');
did2.convert.mintId('-push', 'c');
did2.convert.mintId('-popto', d);
verifyEqual(testCase, did2.convert.mintId('-depth'), 1);
end

function testAMigratedBatchMintsTheSameIdsTwice(testCase)
% end to end: v1_to_v2 over the same v1 treatment_drug twice (a dose at a body
% site: the manipulation keeps the v1 id; chemicals, formulation, anchor and
% site observation are minted) gives the same ids both times
v1 = struct();
v1.document_class = struct('class_name', 'treatment_drug', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', '41e1b2c3d4e5f609_0123456789abcdef', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.treatment_drug = struct('mixture_table', ...
    sprintf('ontologyName,name,value,ontologyUnit,unitName\nNCIT:C227,alprazolam,0.25,SNOMED:396163008,mg/kg'), ...
    'location_ontologyNode', 'UBERON:0001179', 'location_name', 'peritoneal cavity');
prev = did2.schema.cache.strictMode('TermRegistry', false);
cleanup = onCleanup(@() did2.schema.cache.strictMode('TermRegistry', prev)); %#ok<NASGU>
r1 = did2.convert.v1_to_v2({v1}, 'Validate', false);
r2 = did2.convert.v1_to_v2({v1}, 'Validate', false);
verifyEmpty(testCase, r1.quarantine);
verifyGreaterThan(testCase, numel(r1.migrated), 1, 'the dose mints documents');
verifyEqual(testCase, idsOf(r1), idsOf(r2));
verifyEqual(testCase, did2.convert.mintId('-depth'), 0, 'v1_to_v2 closes its contexts');
end

function ids = idsOf(r)
ids = cellfun(@(d) char(did2.document.idOf(d)), r.migrated, 'UniformOutput', false);
ids = sort(ids);
end

% ===== the mint key: a document with no `base` block (practice (b)) =====

function testTheMintKeyIsBaseIdThenTheLegacyIdThenTheJson(testCase)
withBase = struct('base', struct('id', '41e1b2c3d4e5f60a_0123456789abcdef'));
verifyEqual(testCase, did2.convert.mintKey(withBase), '41e1b2c3d4e5f60a_0123456789abcdef');
v2020 = struct('ndi_document', struct('id', '41e1b2c3d4e5f60b_0123456789abcdef', ...
    'session_id', 's', 'name', '', 'type', '', 'datestamp', '', 'database_version', 1));
verifyEqual(testCase, did2.convert.mintKey(v2020), '41e1b2c3d4e5f60b_0123456789abcdef');
v2019 = struct('ndi_document', struct('experiment_unique_reference', 'e', ...
    'document_unique_reference', '41e1b2c3d4e5f60c_0123456789abcdef', 'name', '', ...
    'type', '', 'datestamp', '', 'database_version', 1));
verifyEqual(testCase, did2.convert.mintKey(v2019), '41e1b2c3d4e5f60c_0123456789abcdef');
noId = struct('document_class', struct('class_name', 'x'), 'x', struct('a', 1));
k1 = did2.convert.mintKey(noId);
verifyTrue(testCase, startsWith(k1, 'json:'), k1);
verifyEqual(testCase, did2.convert.mintKey(noId), k1, 'the same input gives the same key');
noId.x.a = 2;
verifyNotEqual(testCase, did2.convert.mintKey(noId), k1, 'another input another key');
end

function testABaseLessDocumentMintsTheSameIdsTwice(testCase)
% a 2020-vintage treatment (identity only in `ndi_document`) whose migration
% mints an anchor: converting it twice gives identical ids. (It minted random
% ids before mintKey.)
v1 = struct();
v1.document_class = struct('class_name', 'treatment', 'class_version', 1);
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_1'});
v1.ndi_document = struct('id', '41e1b2c3d4e5f60d_0123456789abcdef', ...
    'session_id', '41e1b2c3d4e5f60d_00000000000000a1', 'name', '', 'type', '', ...
    'datestamp', '2021-06-01T12:00:00.000Z', 'database_version', 1);
v1.treatment = struct('ontologyName', 'EMPTY:0000199', ...
    'name', 'treatment: grating direction-of-motion visual stimulation', ...
    'numeric_value', 6.5, 'string_value', '');
r1 = did2.convert.v1_to_v2({v1}, 'Validate', false);
r2 = did2.convert.v1_to_v2({v1}, 'Validate', false);
verifyEmpty(testCase, r1.quarantine);
verifyGreaterThan(testCase, numel(r1.migrated), 1, 'the anchor was not minted');
verifyEqual(testCase, cellfun(@(d) did2.document.idOf(d), r1.migrated, 'UniformOutput', false), ...
    cellfun(@(d) did2.document.idOf(d), r2.migrated, 'UniformOutput', false));
end
