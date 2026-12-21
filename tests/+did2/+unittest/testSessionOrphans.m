function tests = testSessionOrphans
% testSessionOrphans - did2.database.sessionOrphans and
%   did2.database.sessionLessKinds on their own (no database): a v2
%   document with no session membership is an orphan unless its kind is a
%   dataset-level kind the binding registry lists (the dataset entity, a
%   person, an organization, funding, a publication, software, a method).
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-10 [dataset-level documents have no session membership];
%   did-schema #414.

tests = functiontests(localfunctions);
end

function testTheRegistryListIsRead(testCase)
k = did2.database.sessionLessKinds(registryDir(testCase, true));
verifyTrue(testCase, k.found);
verifyEqual(testCase, sort(k.type_nodes), sort({'NCIT:C47824', 'NCIT:C25190', 'OBI:0000245', ...
    'NCIT:C16644', 'IAO:0000311', 'IAO:0000010'}));
verifyEqual(testCase, k.classes, {'method'});
end

function testNoListIsNotMeasured(testCase)
k = did2.database.sessionLessKinds(registryDir(testCase, false));
verifyFalse(testCase, k.found, 'a registry without the rows is not a list');
r = did2.database.sessionOrphans(facts(), memberRows(), k);
verifyEqual(testCase, r.documents, numel(facts()), 'the denominator, measured or not');
verifyFalse(testCase, r.measured);
verifyTrue(testCase, isnan(r.orphans), 'not measured is never 0');
verifyEmpty(testCase, r.orphan_ids);
end

function testADatasetLevelKindIsNotAnOrphan(testCase)
k = did2.database.sessionLessKinds(registryDir(testCase, true));
r = did2.database.sessionOrphans(facts(), memberRows(), k);
verifyEqual(testCase, r.documents, 11);
verifyEqual(testCase, r.v1_not_checked, 1, 'a carried v1 document keeps base.session_id');
verifyEqual(testCase, r.checked, 10);
verifyEqual(testCase, r.with_membership, 2, 'the session and its observation');
% DS (by node), PER (by node), SW (by node), PUB (by name, no node), MT (a
% method, by class)
verifyEqual(testCase, r.session_less, 5);
verifyTrue(testCase, r.measured);
verifyEqual(testCase, r.orphans, 3);
verifyEqual(testCase, sort(r.orphan_ids), {'DEV', 'O_none', 'SW_wrongnode'});
verifyEqual(testCase, r.checked, r.with_membership + r.session_less + r.orphans, ...
    'every checked document is counted once');
end

function testATypeIsComparedByNodeFirst(testCase)
% SW_wrongnode is named `software` but its node is a device's: by node it
% is not software, so it is an orphan
k = did2.database.sessionLessKinds(registryDir(testCase, true));
r = did2.database.sessionOrphans(facts(), memberRows(), k);
verifyTrue(testCase, any(strcmp(r.orphan_ids, 'SW_wrongnode')));
byKind = containers.Map(r.orphans_by_kind(:, 1), r.orphans_by_kind(:, 2));
verifyEqual(testCase, byKind('entity: device'), 1);
verifyEqual(testCase, byKind('observation'), 1);
end

function testAnAssertionAboutADatasetLevelEntityIsSessionLess(testCase)
% [an assertion about a dataset-level entity is dataset-level] (Jess Haley,
% 2026-12-21): the dataset's license (A_DS, about DS) and an assertion about
% the software (A_SW) belong to no session and are not orphans; so is one
% naming two dataset-level entities (A_both)
k = did2.database.sessionLessKinds(registryDir(testCase, true));
r = did2.database.sessionOrphans([facts(), assertionFacts()], memberRows(), k);
verifyEqual(testCase, r.documents, 11 + 8);
verifyEqual(testCase, r.checked, 10 + 8);
verifyEqual(testCase, r.session_less_assertions, 3, 'A_DS, A_SW, A_both');
verifyEqual(testCase, r.session_less, 5 + 3);
verifyEqual(testCase, r.session_less_relations, 0);
verifyFalse(testCase, any(ismember(r.orphan_ids, {'A_DS', 'A_SW', 'A_both'})));
verifyEqual(testCase, r.checked, r.with_membership + r.session_less + r.orphans, ...
    'every checked document is counted once');
end

function testAnAssertionAboutAnyOtherEntityIsStillAnOrphan(testCase)
% the other direction: an assertion with no session about a device (A_DEV),
% about the dataset and a device (A_mixed), about an entity not in the batch
% (A_gone), or with no entity_id (A_none) is an orphan, and so is an
% observation about the dataset (O_DS): only assertions are dataset-level
k = did2.database.sessionLessKinds(registryDir(testCase, true));
r = did2.database.sessionOrphans([facts(), assertionFacts()], memberRows(), k);
verifyEqual(testCase, r.orphans, 3 + 5);
verifyTrue(testCase, all(ismember({'A_DEV', 'A_mixed', 'A_gone', 'A_none', 'O_DS'}, ...
    r.orphan_ids)));
verifyTrue(testCase, all(ismember({'A_DEV', 'A_mixed', 'A_gone', 'A_none', 'O_DS'}, ...
    r.failing_ids)), 'these orphans fail the run');
byKind = containers.Map(r.orphans_by_kind(:, 1), r.orphans_by_kind(:, 2));
verifyEqual(testCase, byKind('assertion'), 4);
end

function testAnAssertionIsNotCountedWhenNotMeasured(testCase)
k = did2.database.sessionLessKinds(registryDir(testCase, false));
r = did2.database.sessionOrphans([facts(), assertionFacts()], memberRows(), k);
verifyFalse(testCase, r.measured);
verifyEqual(testCase, r.session_less_assertions, 0, ...
    'with no registry list nothing is read as dataset-level');
verifyTrue(testCase, isnan(r.orphans));
end

% ---- fixtures ----

function testADocumentInAStudyOrAnEpochOnlyIsNotAnOrphan(testCase)
% [the four experimental units], [time places statements, participation
% places entities] (Jess Haley, 2026-12-22): a subject a study names (SU),
% with no session, is placed in the study, not an orphan, and so is the
% study ST, which is dataset-level and in itself; an epoch's own row does
% not place it (EQ, an epoch part of no session, is still an orphan); a
% document with no unit row is as before (O_none). Without UNITS the report
% is as before: SU and ST are orphans
k = did2.database.sessionLessKinds(registryDir(testCase, true));
docs = [facts(), ...
    fact('SU', {'entity', 'base'}, 'type', term('COB:0000022', 'organism')), ...
    fact('ST', {'entity', 'base'}, 'type', term('NCIT:C63536', 'Study')), ...
    fact('EQ', {'entity', 'base'}, 'type', term('EMPTY:0000383', 'recording epoch'))];
units = struct('unit_id', {{'ST'; 'ST'; 'EQ'}}, 'document_id', {{'SU'; 'ST'; 'EQ'}}, ...
    'via', {{'has_participant'; 'study'; 'epoch'}});
r = did2.database.sessionOrphans(docs, memberRows(), k, units);
verifyEqual(testCase, r.in_unit_only, 2, 'SU and ST');
verifyFalse(testCase, any(ismember(r.orphan_ids, {'SU', 'ST'})));
verifyTrue(testCase, any(strcmp(r.orphan_ids, 'EQ')), 'an epoch in no session is an orphan');
verifyTrue(testCase, any(strcmp(r.orphan_ids, 'O_none')));
verifyEqual(testCase, r.checked, r.with_membership + r.in_unit_only + r.session_less + r.orphans, ...
    'every checked document is counted once');
r0 = did2.database.sessionOrphans(docs, memberRows(), k);
verifyEqual(testCase, r0.in_unit_only, 0);
verifyTrue(testCase, all(ismember({'SU', 'ST', 'EQ'}, r0.orphan_ids)), 'without UNITS, as before');
end

function d = registryDir(testCase, withRows)
d = tempname;
mkdir(d);
testCase.addTeardown(@() rmdir(d, 's'));
reg = struct('relation_bindings', {{}});
if withRows
    t = @(node, name) struct('node', node, 'name', name);
    reg.session_less_kinds = {
        struct('entity_type', t('NCIT:C47824', 'Data Set'))
        struct('entity_type', t('NCIT:C25190', 'Person'))
        struct('entity_type', t('OBI:0000245', 'organization'))
        struct('entity_type', t('NCIT:C16644', 'Grant'))
        struct('entity_type', t('IAO:0000311', 'publication'))
        struct('entity_type', t('IAO:0000010', 'software'))
        struct('class_name', 'method')
        };
end
fid = fopen(fullfile(d, 'binding_registry_meta.json'), 'w');
fwrite(fid, jsonencode(reg));
fclose(fid);
end

function docs = facts()
docs = [ ...
    fact('S1', {'entity', 'base'}, 'type', term('NCIT:C67447', 'Session')), ...
    fact('O1', {'observation', 'interaction', 'statement', 'base'}), ...
    fact('DS', {'entity', 'base'}, 'type', term('NCIT:C47824', 'Data Set')), ...
    fact('PER', {'entity', 'base'}, 'type', term('NCIT:C25190', 'Person')), ...
    fact('SW', {'entity', 'base'}, 'type', term('IAO:0000010', 'software')), ...
    fact('PUB', {'entity', 'base'}, 'type', term('', 'publication')), ...
    fact('MT', {'method', 'base'}), ...
    fact('DEV', {'entity', 'base'}, 'type', term('COB:0001300', 'device')), ...
    fact('SW_wrongnode', {'entity', 'base'}, 'type', term('COB:0001300', 'software')), ...
    fact('O_none', {'observation', 'interaction', 'statement', 'base'}), ...
    fact('V1', {'demoArray'}, 'v1', true)];
end

function docs = assertionFacts()
% assertions (and one observation) with no session, about the entities of
% facts()
A = {'assertion', 'statement', 'base'};
docs = [ ...
    fact('A_DS', A, 'edges', edges('DS')), ...
    fact('A_SW', A, 'edges', edges('SW')), ...
    fact('A_both', A, 'edges', edges('DS', 'PER')), ...
    fact('A_DEV', A, 'edges', edges('DEV')), ...
    fact('A_mixed', A, 'edges', edges('DS', 'DEV')), ...
    fact('A_gone', A, 'edges', edges('NOT_IN_BATCH')), ...
    fact('A_none', A), ...
    fact('O_DS', {'observation', 'interaction', 'statement', 'base'}, 'edges', edges('DS'))];
end

function e = edges(varargin)
% entity_id edges to each target
e = struct('name', repmat({'entity_id'}, 1, numel(varargin)), 'target', varargin);
end

function rows = memberRows()
rows = struct('session_id', {{'S1'; 'S1'}}, 'document_id', {{'S1'; 'O1'}}, ...
    'via', {{'session'; 'frame'}});
end

function f = fact(id, chain, varargin)
f = struct('id', id, 'chain', {chain}, 'edges', struct('name', {}, 'target', {}), ...
    'v1', false, 'v1Session', '', 'type', [], 'relation', [], 'distributive', false, ...
    'timeValue', []);
for k = 1:2:numel(varargin)
    f.(varargin{k}) = varargin{k + 1};
end
end

function t = term(node, name)
t = struct('node', node, 'name', name);
end
