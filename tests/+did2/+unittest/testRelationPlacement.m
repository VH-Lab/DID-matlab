function tests = testRelationPlacement
% testRelationPlacement - did2.database.relationPlacement on its own (no
%   database): the binding registry's `places_child_in_parent_sessions`
%   column, read by node and by name, and the session-less kinds the walk of
%   relations skips.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-11 [session placement is its own column], [relations
%   place by link and by containment]; did-schema #414.

tests = functiontests(localfunctions);
end

function testTheColumnIsRead(testCase)
p = did2.database.relationPlacement(registryDir(testCase, true));
verifyTrue(testCase, p.found);
verifyEqual(testCase, p.rows, 3);
verifyTrue(testCase, isKey(p.both, 'BFO:0000050') && isKey(p.both, 'part of'));
verifyTrue(testCase, isKey(p.both, 'owl:sameAs') && isKey(p.both, 'sameAs'));
verifyFalse(testCase, isKey(p.both, 'EMPTY:0000382') || isKey(p.both, 'instance of'), ...
    'a row that says no places no child');
verifyTrue(testCase, p.sessionLess.found);
verifyEqual(testCase, p.sessionLess.type_nodes, {'OBI:0000272'});
end

function testARegistryWithoutTheColumnPlacesNoChild(testCase)
p = did2.database.relationPlacement(registryDir(testCase, false));
verifyFalse(testCase, p.found, 'no row carries the column');
verifyEqual(testCase, p.rows, 3, 'the rows read, measured or not');
verifyEqual(testCase, p.both.Count, uint64(0));
end

function testNoSchemaPathReadsNothing(testCase)
p = did2.database.relationPlacement('');
verifyFalse(testCase, p.found);
verifyEqual(testCase, p.both.Count, uint64(0));
verifyFalse(testCase, p.sessionLess.found);
end

% ---- fixtures ----

function d = registryDir(testCase, withColumn)
d = tempname;
mkdir(d);
testCase.addTeardown(@() rmdir(d, 's'));
t = @(node, name) struct('node', node, 'name', name);
rows = {
    struct('relation', t('BFO:0000050', 'part of'), 'class', 'directed_relation', 'passes', 'assertions')
    struct('relation', t('EMPTY:0000382', 'instance of'), 'class', 'directed_relation', 'passes', 'assertions')
    struct('relation', t('owl:sameAs', 'sameAs'), 'class', 'undirected_relation', 'passes', 'nothing')
    };
if withColumn
    yes = [true, false, true];
    for k = 1:numel(rows)
        rows{k}.places_child_in_parent_sessions = yes(k);
    end
end
reg = struct('relation_bindings', {rows}, ...
    'session_less_kinds', {{struct('entity_type', t('OBI:0000272', 'protocol'))}});
fid = fopen(fullfile(d, 'binding_registry_meta.json'), 'w');
fwrite(fid, jsonencode(reg));
fclose(fid);
end
