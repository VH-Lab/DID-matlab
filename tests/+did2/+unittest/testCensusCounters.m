function tests = testCensusCounters
%TESTCENSUSCOUNTERS did2.unittest.helpers.censusCounters on a small fixture:
%   each counter's count AND its denominator. Report-only counters for the
%   corpus census (`census_counters` in <C>-summary.json). The fixture is
%   flat document structs, so no schema is read.
tests = functiontests(localfunctions);
end

function testEmptyRunInspectsNothing(testCase)
c = did2.unittest.helpers.censusCounters({}, struct());
verifyEqual(testCase, c.documents_inspected, 0);
verifyEqual(testCase, c.relation_epoch_id.directed_relations_inspected, 0);
verifyTrue(testCase, isfield(c.epoch_groups.before, 'not_measured'), ...
    'no fold report is "not measured", never 0');
verifyTrue(testCase, isfield(c.d4_fit_entries, 'not_measured'));
end

function testRelationEpochId(testCase)
c = did2.unittest.helpers.censusCounters(fixture(), struct());
r = c.relation_epoch_id;
verifyEqual(testCase, r.directed_relations_inspected, 4, 'the denominator');
verifyEqual(testCase, r.with_epoch_id, 2);
verifyEqual(testCase, r.member_of_total, 3);
verifyEqual(testCase, r.member_of_with_epoch_id, 1);
verifyEqual(testCase, r.member_of_framed_by_epoch, 1);
end

function testRigFileFormatRoles(testCase)
c = did2.unittest.helpers.censusCounters(fixture(), struct());
verifyEqual(testCase, c.rig_file_format_roles.format_assertions_total, 2, 'the denominator');
verifyEqual(testCase, c.rig_file_format_roles.with_role, 1);
end

function testEpochGroupsBeforeAndAfter(testCase)
fold = struct('wiring_setup_epochs', 4, 'wiring_rig_setups', 2, ...
    'wiring_setups_multi_epoch', 1, 'wiring_setup_epochs_shared', 3, ...
    'wiring_epoch_groups_minted', 1, 'wiring_group_memberships', 3, ...
    'wiring_relations_grouped', 2);
c = did2.unittest.helpers.censusCounters(fixture(), struct('epoch_probemap_fold', fold));
verifyEqual(testCase, c.epoch_groups.before.wiring_setup_epochs, 4, 'the denominator');
verifyEqual(testCase, c.epoch_groups.before.wiring_setups_multi_epoch, 1);
verifyEqual(testCase, c.epoch_groups.after.wiring_epoch_groups_minted, 1);
% in the output: two member_of relations from an epoch, to one group
verifyEqual(testCase, c.epoch_groups.after.epoch_memberships_in_output, 2);
verifyEqual(testCase, c.epoch_groups.after.epoch_groups_in_output, 1);
end

function testLightsheetLevels(testCase)
c = did2.unittest.helpers.censusCounters(fixture(), struct());
l = c.lightsheet_levels;
verifyEqual(testCase, l.sampled_bodies_inspected, 4);
verifyEqual(testCase, l.level_bodies_with_statistic, 3, 'the denominator');
verifyEqual(testCase, l.with_STATO_0000151, 1);
verifyEqual(testCase, l.with_NCIT_C25564, 1);
end

function testCoordinateSystemReferencePoint(testCase)
c = did2.unittest.helpers.censusCounters(fixture(), struct());
s = c.coordinate_system_reference_point;
verifyEqual(testCase, s.coordinate_systems_total, 3, 'the denominator');
verifyEqual(testCase, s.reference_point_absent, 1);
verifyEqual(testCase, s.reference_point_C179711, 1);
end

% --- fixture ----------------------------------------------------------------

function docs = fixture()
docs = {};
docs{end+1} = entity('ep1', 'EMPTY:0000383');
docs{end+1} = entity('ep2', 'EMPTY:0000383');
docs{end+1} = entity('grp', 'EMPTY:0000999');
docs{end+1} = relation('r1', 'RO:0002350', 'member of', {'child_id', 'ep1'; 'parent_id', 'grp'});
docs{end+1} = relation('r2', 'RO:0002350', 'member of', ...
    {'child_id', 'ep2'; 'parent_id', 'grp'; 'epoch_id', 'ep2'});
docs{end+1} = relation('r3', 'RO:0002350', 'member of', ...
    {'child_id', 'x'; 'parent_id', 'y'; 'frame_id', 'ep1'});
docs{end+1} = relation('r4', 'RO:0002170', 'connected to', ...
    {'child_id', 'p'; 'parent_id', 'rig'; 'epoch_id', 'ep1'});
docs{end+1} = rigFormat('a1', true);
docs{end+1} = rigFormat('a2', false);
docs{end+1} = sampled('b0', {});
docs{end+1} = sampled('b1', {'STATO:0000151'});
docs{end+1} = sampled('b2', {'NCIT:C25564'});
docs{end+1} = sampled('b3', {'NCIT:C53319'});
docs{end+1} = coord('c1', []);
docs{end+1} = coord('c2', struct('node', 'NCIT:C179711', 'name', 'Cannot Be Determined'));
docs{end+1} = coord('c3', struct('node', 'NCIT:C12345', 'name', 'bregma'));
end

function d = base(id, cls, supers)
sc = cellfun(@(n) struct('class_name', n), supers, 'UniformOutput', false);
d = struct('id', id, 'document_class', struct('class_name', cls, 'superclasses', {sc}));
d.depends_on = struct('name', {}, 'value', {});
end

function d = entity(id, typeNode)
d = base(id, 'entity', {'document'});
d.entity_type = struct('node', typeNode, 'name', 'x');
end

function d = relation(id, node, name, deps)
d = base(id, 'directed_relation', {'relation', 'document'});
d.relation = struct('node', node, 'name', name);
d.depends_on = struct('name', deps(:, 1)', 'value', deps(:, 2)');
end

function d = rigFormat(id, withRole)
d = base(id, 'assertion', {'statement', 'document'});
d.variable = struct('node', 'EMPTY:0000548', 'name', 'epoch file format');
conds = {struct('variable', struct('node', 'EDAM:data_1352', 'name', 'Regular expression'))};
if withRole
    conds{end+1} = struct('variable', struct('node', 'EMPTY:0000600', 'name', 'epoch file role'));
end
d.conditions = conds;
end

function d = sampled(id, statNodes)
d = base(id, 'sampled_body', {'document'});
conds = {};
for k = 1:numel(statNodes)
    conds{end+1} = struct('variable', struct('node', 'STATO:0000039', 'name', 'statistic'), ...
        'term', struct('node', statNodes{k}, 'name', 's')); %#ok<AGROW>
end
d.conditions = conds;
end

function d = coord(id, rp)
d = base(id, 'coordinate_system', {'document'});
if ~isempty(rp); d.reference_point = rp; end
end
