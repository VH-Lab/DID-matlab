function tests = testEntityRequires
%TESTENTITYREQUIRES did2.validate.entityRequires, the REPORT-ONLY census of
%   binding_registry_meta.json's entity_type_bindings `requires` (Jess Haley,
%   2026-10-21, "b"). Built from constructed entity bodies against a stub
%   registry, so it runs on any schema checkout.
tests = functiontests(localfunctions);
end

function testDenominatorFirstAndMissingCounted(testCase)
docs = {ent('e1', 'session', 'sess A', ''), ent('e2', 'session', '', ''), ...
        ent('e3', 'person', '', 'Ada'), ent('e4', 'person', '', ''), ...
        nonEntity('n1')};
rep = did2.validate.entityRequires(docs, 'SchemaCache', stubCache());
verifyEqual(testCase, rep.docs_inspected, 5);
verifyEqual(testCase, rep.entities_inspected, 4);
verifyEqual(testCase, rep.missing_total, 2);
s = row(rep, 'session', 'local_identifier');
verifyEqual(testCase, [s.inspected s.missing], [2 1]);
verifyEqual(testCase, s.missing_ids, {'e2'});
p = row(rep, 'person', 'name');
verifyEqual(testCase, [p.inspected p.missing], [2 1]);
verifyFalse(testCase, rep.registry_unavailable);
end

function testUntypedAndUnknownTypesAreCountedApart(testCase)
docs = {ent('e1', '', 'x', ''), ent('e2', 'spaceship', 'y', '')};
rep = did2.validate.entityRequires(docs, 'SchemaCache', stubCache());
verifyEqual(testCase, rep.entities_untyped, 1);
verifyEqual(testCase, rep.entities_type_without_row, 1);
verifyEqual(testCase, rep.missing_total, 0);
end

function testItRaisesNothingAndQuarantinesNothing(testCase)
% report-only: a batch of nothing but violations returns a report, no error
docs = {ent('e1', 'session', '', ''), ent('e2', 'session', '', '')};
rep = did2.validate.entityRequires(docs, 'SchemaCache', stubCache());
verifyEqual(testCase, rep.missing_total, 2);
end

function testAnOrganizationNeedsANameOrAnIdentifier(testCase)
% [organization needs a name or an identifier] (Decided by Jess Haley,
% 2026-10-27, did-schema V_eta_go_forward_class_audit.md): "an `organization`
% entity requires at least one of `name` and `global_identifier`", so an NDI
% Cloud organization known only by `ndicloud:<id>` is valid
c = struct('bindingRegistry', struct('entity_type_bindings', ...
    struct('type', {'organization'}, 'requires', {{'name'}})));
named = ent('o1', 'organization', '', 'Analytical Society');
cloud = ent('o2', 'organization', '', '');
% the identifier field as the schema names it, `global_identifiers` ([field
% renames for consistency]); UPDATED 2026-12-15: the stub cache here used to
% make did2.schema.renamedField fall back to the old name, a fallback that
% served only did-schema 8f79be1d and is gone ([configuration shape removed])
cloud.global_identifiers = {'ndicloud:649b1b1bea20f31db68d4f9f'};
neither = ent('o3', 'organization', '', '');
rep = did2.validate.entityRequires({named, cloud, neither}, 'SchemaCache', c);
r = row(rep, 'organization', 'name|global_identifiers');
verifyEqual(testCase, [r.inspected r.missing], [3 1]);
verifyEqual(testCase, r.missing_ids, {'o3'});
% a registry row may state the alternatives itself
c2 = struct('bindingRegistry', struct('entity_type_bindings', ...
    struct('type', {'device'}, 'requires', {{}}, ...
    'requires_one_of', {{{'name', 'local_identifier'}}})));
d1 = ent('d1', 'device', 'probe 1', '');
d2 = ent('d2', 'device', '', '');
rep = did2.validate.entityRequires({d1, d2}, 'SchemaCache', c2);
r = row(rep, 'device', 'name|local_identifier');
verifyEqual(testCase, [r.inspected r.missing], [2 1]);
end

% ---- fixtures -------------------------------------------------------------

function c = stubCache()
c = struct('bindingRegistry', struct('entity_type_bindings', ...
    struct('type', {'session', 'person'}, 'requires', {{'local_identifier'}, {'name'}})));
end

function b = ent(id, typ, lid, nm)
% a FLAT entity, as every v2 document is (UPDATED 2026-12-16: this fixture
% was a nested v2 body, `base` and `entity` blocks, a shape [no nested v2
% governs stored documents] (Jess Haley, 2026-12-15, did-schema
% did_v2_go_forward_class_audit.md) replaced; did-schema#569)
b = struct();
b.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'document', 'class_version', '1.0.0'));
b.depends_on = struct('name', {}, 'value', {});
b.id = id;
b.document_creation_timestamp = '2024-01-01T00:00:00.000Z';
b.entity_type = struct('node', '', 'name', typ);
b.name = nm;
b.local_identifier = lid;
end

function b = nonEntity(id)
b = struct();
b.document_class = struct('class_name', 'chemical', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'document', 'class_version', '1.0.0'));
b.id = id;
end

function r = row(rep, t, f)
r = rep.by_type_field(strcmp({rep.by_type_field.entity_type}, t) ...
    & strcmp({rep.by_type_field.field}, f));
assert(isscalar(r), 'no single %s/%s row', t, f);
end
