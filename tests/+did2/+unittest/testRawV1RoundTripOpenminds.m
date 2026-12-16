function tests = testRawV1RoundTripOpenminds
%TESTRAWV1ROUNDTRIPOPENMINDS The openMINDS family read as raw v1, and its round
%   trip: openminds, openminds_subject, openminds_element, openminds_stimulus.
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md): [migrators read raw v1], [migration
%   reliability practices] (a), [renames carry is temporary]; 2026-10-27
%   [fields outside the template are malformed] (carry-100).
%
%   THE v1 DOCUMENTS are built from NDI's templates at the locked NDI-matlab
%   `main` (441530d; tests/+did2/fixtures/ndi_templates, copied verbatim) in
%   the shape ndi.database.fun.openMINDSobj2ndi_document writes:
%     openminds   metadata/openminds.json + base.json: the `openminds` block,
%                 an `openminds_<n>` edge per `ndi://` child in `fields`, or
%                 one empty `openminds` edge for a childless object (JH's
%                 OP50 strain and its species, +haley/doImport.m)
%     openminds_subject   metadata/openminds_subject.json + openminds.json +
%                 base.json, dependency type 'subject': the template's
%                 `subject_id` edge, then the `openminds` edge (JH's sex and
%                 species controlled terms, testWholeBatchRoundTrip's shapes)
%     openminds_element   metadata/openminds_element.json + openminds.json +
%                 base.json, dependency type 'element': the template's
%                 `element_id` edge, then the `openminds` edge (Dab's cell
%                 type, without and with its openMINDS id)
%     openminds_stimulus  metadata/openminds_stimulus.json + epochid.json +
%                 openminds.json + base.json, dependency type 'stimulus'
%                 (+setup/+NDIMaker/stimulusDocMaker.m: a StimulationApproach
%                 term, the epoch, the `stimulus_element_id` edge, then the
%                 `openminds` edge)
%
%   A bare `openminds` document passes through pass 1 unchanged for the batch
%   passes that read it (did2.convert.resolveOpenmindsCitations, NDI's
%   strainAssembly); both read either edge key. It round trips as itself.
%   openminds_subject converts to one term assertion, as before; its
%   `openminds_<n>` edges are read by NDI's subjectStrainAssembly from the v1
%   input, so they do not carry it. openminds_element converts to one term
%   assertion (its description in the notes, its openminds_id not stored:
%   [openMINDS element description in notes], 2026-11-10), as
%   before. openminds_stimulus is carried whole as v1 for NDI's second pass
%   (carry-165, since 2026-11-01). No known findings for the fixtures (a
%   species' definition and synonym are accepted differences, [species text is
%   the openMINDS equivalent]).
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== openminds =======================================

function testOpenmindsIsSwitched(testCase)
verifyTrue(testCase, any(strcmp(did2.convert.rawV1Classes(), 'openminds')));
out = runRaw(strainPair());
verifyEqual(testCase, out.summary.legacy_ndi_document.bodies_read_raw_v1, 2);
end

function testBareOpenmindsPassesThroughAndRoundTrips(testCase)
batch = strainPair();
out = runRaw(batch);
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.passthrough), 2, 'both pass through');
for k = 1:numel(batch)
    v1 = batch{k};
    doc = docWithId(out, v1.base.id);
    % handed on exactly as v1 wrote it, stamped did_v1 ([handed-on are v1 as written], Jess Haley, 2026-11-03);
    % INVERTED: it was a did_v2 passthrough
    verifyEqual(testCase, char(doc.document_class.schema_version), 'did_v1', ...
        'handed on as v1');
    verifyEqual(testCase, doc.openminds, v1.openminds, 'the block, untouched');
    r = did2.convert.roundtrip.check(v1, {doc});
    verifyTrue(testCase, r.carried);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, v1.base.id, {});
end
end

function testTheCitationPassReadsTheRawEdges(testCase)
% referencedIds reads v1's `value` edge key: the strain's child is found
% through its openminds_1 edge
batch = strainPair();
raw = runRaw(batch);
[~, repRaw] = did2.convert.resolveOpenmindsCitations(raw, 'Validate', false, 'TargetVersion', 'did_v2');
verifyGreaterThan(testCase, repRaw.openminds_documents_seen, 0);
verifyGreaterThan(testCase, repRaw.openminds_components_seen, 0);
end

function testAFieldOutsideTheOpenmindsTemplateCarriesIt(testCase)
b = strainPair();
v1 = b{1};
v1.openminds.schema_iri = 'https://openminds.om-i.org/types/Species';
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: openminds.schema_iri');
v1 = did2.unittest.helpers.setDependency(b{1}, 'subject_id', 'subj_1');
verifyCarried(testCase, v1, 'depends_on(subject_id)');
end

% ===================== openminds_subject ===============================

function testOpenmindsSubjectIsSwitched(testCase)
verifyTrue(testCase, any(strcmp(did2.convert.rawV1Classes(), 'openminds_subject')));
out = runRaw(subjectTerm('41268b6f5c6a3d4e_0e00000000000011', 'BiologicalSex', ...
    'hermaphrodite', 'PATO:0001340', '', ''));
verifyEqual(testCase, out.summary.legacy_ndi_document.bodies_read_raw_v1, 1);
end

function testWriterSubjectTermsConvertAndRoundTrip(testCase)
f = subjectFixtures();
for k = 1:size(f, 1)
    [label, v1] = f{k, :};
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    verifyEmpty(testCase, out.passthrough, [label ': converted, not carried']);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyFalse(testCase, r.carried, label);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, label, {});
end
end

function testAChildEdgeDoesNotCarryASubjectTerm(testCase)
% a Strain's children are `openminds_<n>` edges, which NDI's
% subjectStrainAssembly reads from the v1 input: accounted for, not carry-100
v1 = subjectTerm('41268b6f5c6a3d4e_0e00000000000013', 'Strain', 'Escherichia coli OP50', ...
    'NCBITaxon:637912', '', '');
v1.depends_on(2).name = 'openminds_1';
v1.depends_on(2).value = '41268b6f5c6a3d4e_0e00000000000014';
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
verifyFalse(testCase, carried, notes);
verifyFalse(testCase, contains(notes, '[carry-100]'), notes);
end

function testALabMadeStrainWithAnIdConvertsAndRoundTrips(testCase)
% [openMINDS subject leftovers] (Jess Haley, 2026-10-27): "a lab-made strain's
% `openminds_id` goes on the strain entity's `global_identifier` as
% `openminds:<id>`". NDI's second pass writes it there (NDI-matlab a24ee16a,
% #1107), so pass 1 converts the document (it is not carried) and the round trip
% accounts for the id
v1 = labStrain('41268b6f5c6a3d4e_0e00000000000015', 'AVP-Cre', ...
    'https://openminds.om-i.org/instances/strain/5b9a95df');
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'a lab-made strain converts, not carried');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'openminds_subject, lab-made strain', {});
end

function testAStrainWithNoNodeRecordsTheCarry178Field(testCase)
% Decided by Jess Haley, 2026-11-30 [Dab Cre lines carry row] (did-schema
% did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486): carry-178 is a
% field-scoped `needs_mapping` row for an openMINDS Strain with no ontology
% node (Dab's OTR-IRES-Cre, AVP-Cre, CRF-Cre). The document converts (its
% strain term by name only) and the field the row names,
% `openminds.fields.ontologyIdentifier`, is held in the run's migration
% report's carried fields ([one-field carry in the migration report]).
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
names = {'OTR-IRES-Cre', 'AVP-Cre', 'CRF-Cre'};
for k = 1:numel(names)
    id = sprintf('41268b6f5c6a3d4e_0e0000000000008%d', k);
    v1 = labStrain(id, names{k}, '');
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, names{k});
    verifyEmpty(testCase, out.passthrough, [names{k} ': converted, not carried whole']);
    assertNumElements(testCase, out.migrated, 1, names{k});
    t = did2.unittest.helpers.valueCell(out.migrated{1});
    verifyEqual(testCase, char(t.name), names{k}, [names{k} ': written by name']);
    verifyTrue(testCase, ~isfield(t, 'node') || isempty(t.node), [names{k} ': no node']);
    f = did2.convert.migrationReport('carriedFields', id);
    assertNumElements(testCase, f, 1, [names{k} ': one carried field']);
    verifyEqual(testCase, f(1).field, 'openminds.fields.ontologyIdentifier', names{k});
    verifyEqual(testCase, f(1).carry, 'carry-178', names{k});
    verifyEqual(testCase, f(1).value, '', [names{k} ': the v1 value, as v1 wrote it']);
    verifyTrue(testCase, contains(f(1).reason, names{k}), f(1).reason);
    r = out.migration_report;
    verifyEqual(testCase, {r.carried_fields.document_id}, {id}, names{k});
    verifyEqual(testCase, {r.counts.carried_fields_by_register_row.row}, {'carry-178'});
    rt = did2.convert.roundtrip.check(v1, out.migrated);
    verifyFalse(testCase, rt.carried, names{k});
    did2.unittest.helpers.verifyRoundTrip(testCase, rt, ['openminds_subject, ' names{k}], {});
end
% a lab-made strain with an openMINDS id records the carry the same way
id = '41268b6f5c6a3d4e_0e00000000000084';
runRaw(labStrain(id, 'AVP-Cre', 'https://openminds.om-i.org/instances/strain/5b9a95df'));
verifyNumElements(testCase, did2.convert.migrationReport('carriedFields', id), 1);
% CONTROLS: a Strain with a node records nothing (JH's OP50 strain, the
% node in preferredOntologyIdentifier; a lab-made Strain shape with its
% ontologyIdentifier filled), nor does a term of another kind
controls = {subjectTerm('41268b6f5c6a3d4e_0e00000000000085', 'Strain', ...
        'Escherichia coli OP50', 'NCBITaxon:637912', '', ''), ...
    labStrain('41268b6f5c6a3d4e_0e00000000000086', 'XY', ''), ...
    subjectTerm('41268b6f5c6a3d4e_0e00000000000087', 'Species', ...
        'Caenorhabditis elegans', 'NCBITaxon:6239', '', '')};
controls{2}.openminds.fields.ontologyIdentifier = 'RRID:RGD_99999999';
for k = 1:numel(controls)
    c = controls{k};
    out = runRaw(c);
    verifyEmpty(testCase, out.passthrough, sprintf('control %d converts', k));
    assertNumElements(testCase, out.migrated, 1, sprintf('control %d', k));
    verifyEmpty(testCase, did2.convert.migrationReport('carriedFields', char(c.base.id)), ...
        sprintf('control %d: a term with a node records no carried field', k));
    verifyEmpty(testCase, out.migration_report.carried_fields, sprintf('control %d', k));
end
end

function testAGeneticStrainTypeIriResolvesItsNodeAndRoundTrips(testCase)
% Decided by Jess Haley, 2026-11-19 [openMINDS ids rebuild the subject terms]
% and [knockin is NCIT Knock-in] (did-schema did_v2_go_forward_class_audit.md;
% Waltham-Data-Science/did-schema#212): a GeneticStrainType term with an
% openMINDS instance IRI but no node resolves its node from the IRI. Dab's and
% JH's documents, as the writer stores them (Dab 4126945ae9a1feaa_40c388eb7d9d9f11:
% name 'knockin', preferredOntologyIdentifier '', the IRI as openminds_id).
% Before this they were carried (carry-116). Independent of the term
% registry: the node is the decision's (did2.convert.openmindsInstanceNode).
cases = {'wildtype', 'BAO:0000089'; 'transgenic', 'OBI:1000048'; 'knockin', 'NCIT:C22492'};
for k = 1:size(cases, 1)
    [name, node] = cases{k, :};
    v1 = geneticStrainType(sprintf('41268b6f5c6a3d4e_0e0000000000004%d', k), name, ...
        ['https://openminds.om-i.org/instances/geneticStrainType/' name]);
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, name);
    verifyEmpty(testCase, out.passthrough, [name ': converted, not carried']);
    verifyNumElements(testCase, out.migrated, 1, name);
    a = out.migrated{1};
    verifyEqual(testCase, char(a.get('variable').name), 'genetic strain type', name);
    verifyEqual(testCase, char(did2.unittest.helpers.valueCell(a).node), node, [name ': the node from the IRI']);
    verifyNotEmpty(testCase, char(did2.unittest.helpers.valueCell(a).name), name);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyFalse(testCase, r.carried, name);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, ['openminds_subject, ' name], {});
    verifyTrue(testCase, any(strcmp(r.equivalent, 'openminds.openminds_id')), ...
        [name ': the id is read back from the node']);
    verifyTrue(testCase, any(strcmp(r.equivalent, ...
        'openminds.fields.preferredOntologyIdentifier')), [name ': v1''s empty node']);
end
end

function testAGeneticStrainTypeIriWithNoDecidedNodeIsStillCarried(testCase)
% CONTROLS for the test above. (1) An instance the decision does not name
% (knockout) keeps carry-116. (2) A decided instance under another openMINDS
% type gives it no node. (3) A term that names a node of its own that is not
% the decided one does not rebuild the IRI, so it is carried.
v1 = geneticStrainType('41268b6f5c6a3d4e_0e00000000000051', 'knockout', ...
    'https://openminds.om-i.org/instances/geneticStrainType/knockout');
verifyCarried(testCase, v1, '[carry-116]');
v1 = subjectTerm('41268b6f5c6a3d4e_0e00000000000052', 'Species', 'wildtype', '', '', '');
v1.openminds.openminds_id = 'https://openminds.om-i.org/instances/geneticStrainType/wildtype';
verifyCarried(testCase, v1, '[carry-116]');
v1 = geneticStrainType('41268b6f5c6a3d4e_0e00000000000053', 'wildtype', ...
    'https://openminds.om-i.org/instances/geneticStrainType/wildtype');
v1.openminds.fields.preferredOntologyIdentifier = 'OBI:1000048';
verifyCarried(testCase, v1, '[carry-116]');
end

function testTheRoundTripReadsTheGeneticStrainTypeIdThroughTheNode(testCase)
% CONTROL for the round trip read: the migrated wildtype term compared with a
% v1 document whose IRI names another decided instance (transgenic) reports
% the id lost; compared with v1 stating the decided node itself (no IRI) it
% is clean, the other spelling the round trip reads.
v1 = geneticStrainType('41268b6f5c6a3d4e_0e00000000000054', 'wildtype', ...
    'https://openminds.om-i.org/instances/geneticStrainType/wildtype');
out = runRaw(v1);
verifyEmpty(testCase, out.passthrough, 'converted');
other = v1;
other.openminds.openminds_id = 'https://openminds.om-i.org/instances/geneticStrainType/transgenic';
r = did2.convert.roundtrip.check(other, out.migrated);
verifyFalse(testCase, r.ok, 'another instance''s IRI is not the same term');
verifyTrue(testCase, any(strcmp({r.lost.path}, 'openminds.openminds_id')), ...
    'the id is reported lost');
stated = v1;
stated.openminds.openminds_id = '';
stated.openminds.fields.preferredOntologyIdentifier = 'BAO:0000089';
r = did2.convert.roundtrip.check(stated, out.migrated);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'wildtype stated by its node', {});
end

function testAMintedOpenmindsIdConvertsAndIsAnAcceptedLoss(testCase)
% Decided by Jess Haley, 2026-11-19 [openMINDS minted ids are an accepted
% loss] (Waltham-Data-Science/did-schema#212): carry-116's group B, the
% per-document minted ids `<Type>/<uuid>` (Dab 4126945ae99e7be1_408d648e85c6f86d:
% BiologicalSex male, PATO:0000384, BiologicalSex/5e44d246-...; Species
% Rattus norvegicus; Strain SD, RRID:RGD_70508), convert to their term
% assertion; the id is not kept, and the whole-batch round trip lists it as
% the accepted loss, not a failure. No global_identifier is written for it.
cases = {'BiologicalSex', 'male', 'PATO:0000384', 'BiologicalSex/5e44d246-e095-4c78-a284-67c6249e93fe'; ...
    'Species', 'Rattus norvegicus', 'NCBITaxon:10116', 'Species/e1ca41a9-755a-4361-8226-31ff6564849a'};
for k = 1:size(cases, 1)
    [type, name, node, omId] = cases{k, :};
    v1 = subjectTerm(sprintf('41268b6f5c6a3d4e_0e0000000000006%d', k), type, name, node, '', '');
    v1.openminds.openminds_id = omId;
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, type);
    verifyEmpty(testCase, out.passthrough, [type ': converted, not carried']);
    verifyNumElements(testCase, out.migrated, 1, type);
    a = out.migrated{1};
    verifyEqual(testCase, char(did2.unittest.helpers.valueCell(a).node), node, type);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyEqual(testCase, {r.lost.path}, {'openminds.openminds_id'}, ...
        [type ': the minted id is the one value not kept']);
    w = did2.convert.roundtrip.wholeBatch({v1}, out);
    verifyEqual(testCase, w.failures_total, 0, type);
    verifyEqual(testCase, w.accepted_losses_by_name.openMINDSMintedId, 1, type);
    verifyEqual(testCase, w.accepted_losses(1).path, 'openminds.openminds_id', type);
end
s = labStrain('41268b6f5c6a3d4e_0e00000000000063', 'SD', 'Strain/7bfb413d-eab9-482e-8c44-b4d61c070dc5');
s.openminds.fields.ontologyIdentifier = 'RRID:RGD_70508';
out = runRaw(s);
verifyEmpty(testCase, out.passthrough, 'a Strain with a node and a minted id converts');
verifyNumElements(testCase, out.migrated, 1, 'one assertion: no strain entity per id');
end

function testAStrainsChildEdgesAndFieldsAreDeferredToTheSecondPass(testCase)
% Decided by Jess Haley, 2026-11-19 [strain fields checked after the second
% pass]: a converted Strain's `openminds_<n>` child edges and its
% geneticStrainType / species / backgroundStrain references and description,
% which NDI's second pass builds the strain entity from, are DEFERRED to that
% pass, not lost. Dab's SD (4126945ae99e2b5f_c0b0e6cd434852aa: two children)
% and JH's described strains. CONTROL: another Strain field the inverse does
% not rebuild (laboratoryCode) is still lost.
v1 = labStrain('41268b6f5c6a3d4e_0e00000000000065', 'SD', ...
    'Strain/7bfb413d-eab9-482e-8c44-b4d61c070dc5');
v1.openminds.fields.ontologyIdentifier = 'RRID:RGD_70508';
v1.openminds.fields.description = 'Genotype: wild isolate.';
v1.openminds.fields.geneticStrainType = {'ndi://41268b6f5c6a3d4e_0e00000000000066'};
v1.openminds.fields.species = {'ndi://41268b6f5c6a3d4e_0e00000000000067'};
v1.depends_on = struct('name', {'subject_id', 'openminds_1', 'openminds_2'}, ...
    'value', {'41268b6f5c6a3d4e_0e000000000000a1', '41268b6f5c6a3d4e_0e00000000000066', ...
    '41268b6f5c6a3d4e_0e00000000000067'});
v1 = jsondecode(jsonencode(v1));
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'converted');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyEqual(testCase, {r.lost.path}, {'openminds.openminds_id'}, ...
    'only the minted id (an accepted loss in the whole batch)');
verifyEmpty(testCase, r.invented);
verifyEmpty(testCase, r.unplaced);
deferred = {r.deferred.path};
for p = {'depends_on(2).name', 'depends_on(2).value', 'depends_on(3).name', ...
        'depends_on(3).value', 'openminds.fields.geneticStrainType', ...
        'openminds.fields.species', 'openminds.fields.description'}
    verifyTrue(testCase, any(strcmp(deferred, p{1})), [p{1} ' is not deferred']);
end
verifyTrue(testCase, all(strcmp({r.deferred.pass}, 'second_pass')));
w = did2.convert.roundtrip.wholeBatch({v1}, out);
verifyEqual(testCase, w.failures_total, 0, 'clean at the DID stage');
other = v1;
other.openminds.fields.laboratoryCode = 'LAB-1';
r2 = did2.convert.roundtrip.check(other, out.migrated);
verifyTrue(testCase, any(strcmp({r2.lost.path}, 'openminds.fields.laboratoryCode')), ...
    'a field the second pass is not said to build is still lost');
end

function testDabsCreStrainsAreCarriedWholeAsV1WithTheTermCheckOn(testCase)
% Decided by Jess Haley, 2026-12-01 [Dab Cre subjects carried until the
% import] (did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486,
% #568): with the term check on in v1_to_v2, the Dab `openminds_subject`
% documents whose strain is a name-only Cre line ("OTR-IRES-Cre", "AVP-Cre",
% "CRF-Cre") are carried whole as v1 under a document-scoped carry row
% (carry-182) until the Dab import maps them; nothing unregistered is
% written. This test ARMS the check (the file's setupOnce turns it off); the
% tests above describe the migration with the check off, where the term is
% written by name and carry-178 records the field.
prev = did2.schema.cache.strictMode('TermRegistry', true);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
ix = did2.schema.termIndex();
assumeTrue(testCase, ix.present, 'the loaded schema has no term registry');
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
names = {'OTR-IRES-Cre', 'AVP-Cre', 'CRF-Cre'};
ids = cell(1, numel(names));
for k = 1:numel(names)
    assertFalse(testCase, isKey(ix.byName, did2.schema.termNameKey(names{k})), ...
        [names{k} ' is registered: the carry is not exercised']);
    ids{k} = sprintf('41268b6f5c6a3d4e_0e000000000000d%d', k);
    v1 = labStrain(ids{k}, names{k}, '');
    [carried, notes, out] = did2.unittest.helpers.carryNote({v1});
    verifyEmpty(testCase, out.quarantine, [names{k} ': quarantined, not carried']);
    verifyTrue(testCase, carried, [names{k} ': not carried as the untouched v1 source']);
    verifyTrue(testCase, startsWith(notes, '[carry-182] needs_mapping: '), notes);
    verifyTrue(testCase, contains(notes, ['"' names{k} '"']), notes);
    verifyEmpty(testCase, did2.convert.migrationReport('carriedFields', ids{k}), ...
        [names{k} ': a document carried whole holds the field itself (no carry-178 field)']);
    r = out.migration_report;
    verifyEqual(testCase, {r.counts.carried_by_register_row.row}, {'carry-182'}, names{k});
    verifyEmpty(testCase, r.carried_fields, names{k});
    rt = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, rt.carried, [names{k} ': the round trip does not see the carry']);
end
% with an openMINDS id the document is carried the same way
v1 = labStrain('41268b6f5c6a3d4e_0e000000000000d4', 'AVP-Cre', ...
    'https://openminds.om-i.org/instances/strain/5b9a95df');
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
verifyTrue(testCase, carried, 'AVP-Cre with an id: not carried');
verifyTrue(testCase, startsWith(notes, '[carry-182] '), notes);
% CONTROLS, with the check on: a Strain with a registered node converts (Dab's
% SD, RRID:RGD_70508, [rat strains named as RGD names them]), and so does a
% name-only Strain whose name is a STAGED term (a name invented for this test,
% staged in a copy of the registry), which records the carry-178 field as
% before
useRatStrainRows(testCase);
sd = labStrain('41268b6f5c6a3d4e_0e000000000000d5', 'SD', '');
sd.openminds.fields.ontologyIdentifier = 'RRID:RGD_70508';
[carried, notes, out] = did2.unittest.helpers.carryNote({sd});
verifyEmpty(testCase, out.quarantine, 'SD');
verifyFalse(testCase, carried, ['SD is carried: ' notes]);
staged = 'test-only staged strain QX-9';
useStagedTermRow(testCase, staged);
id = '41268b6f5c6a3d4e_0e000000000000d6';
v1 = labStrain(id, staged, '');
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine, 'staged strain');
verifyFalse(testCase, carried, ['the staged strain is carried: ' notes]);
assertNumElements(testCase, out.migrated, 1, 'staged strain');
verifyEqual(testCase, char(did2.unittest.helpers.valueCell(out.migrated{1}).name), staged);
f = did2.convert.migrationReport('carriedFields', id);
assertNumElements(testCase, f, 1, 'the staged strain records one carried field');
verifyEqual(testCase, f(1).carry, 'carry-178');
end

function useStagedTermRow(testCase, name)
% A copy of the loaded schema whose term registry adds NAME as a STAGED term
% (no node), as did-schema writes a staged row; the loaded schema is put back
% on teardown.
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
f = fullfile(tmp, 'term_registry_meta.json');
assertTrue(testCase, isfile(f), 'no term registry in the copied schema');
txt = fileread(f);
assertNotEmpty(testCase, regexp(txt, '"terms"\s*:\s*\[\s*\{', 'once'), ...
    'no non-empty terms list in the copied registry');
add = [jsonencode(struct('node', '', 'name', name, 'status', 'staged')), ','];
txt = regexprep(txt, '("terms"\s*:\s*\[)', ['$1' add], 'once');
fid = fopen(f, 'w');
fwrite(fid, txt);
fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
ix = did2.schema.termIndex();
assertTrue(testCase, isKey(ix.byName, did2.schema.termNameKey(name)), ...
    sprintf('the copy does not hold "%s"', name));
end

function testDabsRatStrainsAreWrittenWithTheirRegisteredNames(testCase)
% Decided by Jess Haley, 2026-11-30 [rat strains named as RGD names them]
% (did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486): Dab's
% rat strains are registered as RRID:RGD_70508 "Sprague-Dawley" and
% RRID:RGD_13508588 "Wistar rat". v1 names them "SD" and "WI" (NDI-matlab
% +setup/+conv/+dabrowska: Strain('name', "SD", 'ontologyIdentifier',
% "RRID:RGD_70508")); the migrator copies the v1 openMINDS `fields.name`, and
% jOntologyTerm writes a node the registry holds with its registered name
% (did2.convert.registeredTerm), which did2.schema.termRegistered matches by
% node AND name. The round trip compares the name by node ([term names
% compare by node]), so the v1 "SD" is notation, not a loss. Runs on the
% loaded registry when it holds both rows, else on a copy that adds them.
useRatStrainRows(testCase);
cases = {'SD', 'RRID:RGD_70508', 'Sprague-Dawley'; ...
    'WI', 'RRID:RGD_13508588', 'Wistar rat'};
for k = 1:size(cases, 1)
    [v1Name, node, registered] = cases{k, :};
    v1 = labStrain(sprintf('41268b6f5c6a3d4e_0e0000000000007%d', k), v1Name, '');
    v1.openminds.fields.ontologyIdentifier = node;
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, v1Name);
    verifyEmpty(testCase, out.passthrough, [v1Name ': converted, not carried']);
    assertNumElements(testCase, out.migrated, 1, v1Name);
    t = did2.unittest.helpers.valueCell(out.migrated{1});
    verifyEqual(testCase, char(t.node), node, v1Name);
    verifyEqual(testCase, char(t.name), registered, ...
        [v1Name ': not written with its registered name']);
    verifyTrue(testCase, did2.schema.termRegistered(t), [v1Name ': not registered as written']);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, v1Name, {});
    verifyFalse(testCase, any(strcmp({r.lost.path}, 'openminds.fields.name')), ...
        [v1Name ': the v1 name is reported lost']);
end
% CONTROLS: a node the registry does not hold keeps its v1 name, and so does a
% name-only (lab-made) strain; neither is registered as written
ix = did2.schema.termIndex();
unheld = 'RRID:RGD_99999999';
assertFalse(testCase, isKey(ix.byNode, did2.schema.curieKey(unheld)), 'the control node is registered');
v1 = labStrain('41268b6f5c6a3d4e_0e00000000000073', 'XY', '');
v1.openminds.fields.ontologyIdentifier = unheld;
out = runRaw(v1);
assertNumElements(testCase, out.migrated, 1, 'unheld node');
t = did2.unittest.helpers.valueCell(out.migrated{1});
verifyEqual(testCase, char(t.name), 'XY', 'a node the registry does not hold keeps its v1 name');
verifyFalse(testCase, did2.schema.termRegistered(t));
labName = 'lab strain XQ-1';
assertFalse(testCase, isKey(ix.byName, did2.schema.termNameKey(labName)), 'the control name is registered');
v1 = labStrain('41268b6f5c6a3d4e_0e00000000000074', labName, '');
out = runRaw(v1);
assertNumElements(testCase, out.migrated, 1, 'name-only strain');
t = did2.unittest.helpers.valueCell(out.migrated{1});
verifyEqual(testCase, char(t.name), labName, 'a name-only strain keeps its v1 name');
% a name-only term may omit `node` altogether, or hold an empty one
verifyTrue(testCase, ~isfield(t, 'node') || isempty(t.node), ...
    'a name-only strain is written with no node');
% and the v1 name is the registered name's spelling only through the node: a
% v1 "SD" with no node stays "SD"
v1 = labStrain('41268b6f5c6a3d4e_0e00000000000075', 'SD', '');
out = runRaw(v1);
assertNumElements(testCase, out.migrated, 1, 'SD without a node');
verifyEqual(testCase, char(did2.unittest.helpers.valueCell(out.migrated{1}).name), 'SD', ...
    'a name with no node is not renamed');
end

function useRatStrainRows(testCase)
% The loaded schema when its term registry holds both of Dab's rat strains
% (did-schema after [rat strains named as RGD names them]); otherwise a copy
% of it whose term registry adds the two rows as that decision writes them.
ROWS = {'RRID:RGD_70508', 'Sprague-Dawley'; 'RRID:RGD_13508588', 'Wistar rat'};
ix = did2.schema.termIndex();
held = false(1, size(ROWS, 1));
for k = 1:size(ROWS, 1)
    key = did2.schema.curieKey(ROWS{k, 1});
    held(k) = ix.present && isKey(ix.byNode, key);
    if held(k)
        e = ix.byNode(key);
        assertEqual(testCase, char(e.name), ROWS{k, 2}, ...
            sprintf('the loaded registry names %s otherwise', ROWS{k, 1}));
    end
end
if all(held)
    return;
end
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
f = fullfile(tmp, 'term_registry_meta.json');
add = '';
for k = find(~held)
    add = [add, jsonencode(struct('node', ROWS{k, 1}, 'name', ROWS{k, 2}, ...
        'status', 'decided')), ',']; %#ok<AGROW>
end
if isfile(f)
    txt = fileread(f);
    % the rows go first in the registry's (non-empty) terms list
    assertNotEmpty(testCase, regexp(txt, '"terms"\s*:\s*\[\s*\{', 'once'), ...
        'no non-empty terms list in the copied registry');
    txt = regexprep(txt, '("terms"\s*:\s*\[)', ['$1' add], 'once');
else
    txt = ['{"terms": [' add(1:end-1) ']}'];
end
fid = fopen(f, 'w');
fwrite(fid, txt);
fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
ix = did2.schema.termIndex();
for k = 1:size(ROWS, 1)
    assertTrue(testCase, isKey(ix.byNode, did2.schema.curieKey(ROWS{k, 1})), ...
        sprintf('the copy does not hold %s', ROWS{k, 1}));
end
end

function testAnIdThatIsNotMintedForItsTypeIsStillCarried(testCase)
% CONTROLS for [openMINDS minted ids are an accepted loss]: a `<Type>/<uuid>`
% whose type is another than the document's, and a `<Type>/<name>` that is not
% a UUID, are not minted ids: carry-116 as before
v1 = subjectTerm('41268b6f5c6a3d4e_0e00000000000064', 'BiologicalSex', 'male', ...
    'PATO:0000384', '', '');
v1.openminds.openminds_id = 'Species/5e44d246-e095-4c78-a284-67c6249e93fe';
verifyCarried(testCase, v1, '[carry-116]');
v1.openminds.openminds_id = 'BiologicalSex/male';
verifyCarried(testCase, v1, '[carry-116]');
verifyTrue(testCase, did2.convert.openmindsMintedId( ...
    'BiologicalSex/5e44d246-e095-4c78-a284-67c6249e93fe', ...
    'https://openminds.om-i.org/types/BiologicalSex'));
verifyFalse(testCase, did2.convert.openmindsMintedId( ...
    'BiologicalSex/5e44d246-e095-4c78-a284-67c6249e93f', ...
    'https://openminds.om-i.org/types/BiologicalSex'), 'not a UUID');
verifyFalse(testCase, did2.convert.openmindsMintedId( ...
    'https://openminds.om-i.org/instances/biologicalSex/male', ...
    'https://openminds.om-i.org/types/BiologicalSex'), 'an instance IRI');
end

function testAFieldOutsideTheSubjectTemplateCarriesIt(testCase)
f = subjectFixtures();
v1 = f{1, 2};
v1.openminds_subject = struct('note', 'kept');
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: openminds_subject.note');
v1 = did2.unittest.helpers.setDependency(f{1, 2}, 'element_id', 'el_1');
verifyCarried(testCase, v1, 'depends_on(element_id)');
v1 = f{1, 2};
v1.openminds.version = '3.0';
verifyCarried(testCase, v1, 'openminds.version');
end

% ===================== openminds_element ===============================

function testOpenmindsElementIsSwitched(testCase)
verifyTrue(testCase, any(strcmp(did2.convert.rawV1Classes(), 'openminds_element')));
out = runRaw(elementTerm('41268b6f5c6a3d4e_0e00000000000021', ''));
verifyEqual(testCase, out.summary.legacy_ndi_document.bodies_read_raw_v1, 1);
end

function testAWriterElementTermConvertsAndRoundTrips(testCase)
v1 = elementTerm('41268b6f5c6a3d4e_0e00000000000021', '');
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'converted, not carried');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'openminds_element', {});
end

function testAnElementTermWithAnIdAndADescriptionConvertsAndRoundTrips(testCase)
% INVERTED 2026-11-10 from testAnElementTermWithAnIdIsCarriedUntouched
% (carry-128). Decided by Jess Haley, 2026-11-10 [openMINDS element
% description in notes]: the description is the assertion's notes and the
% openminds_id is not stored (an openMINDS export rebuilds it); the round trip
% rebuilds both
v1 = elementTerm('41268b6f5c6a3d4e_0e00000000000022', ...
    'CellType/dc2f5dd6-5cea-477c-a035-ca2dd3e6649d');
v1.openminds.fields.description = 'A type of neuron.';
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'converted, not carried');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'openminds_element (id, description)', {});
verifyTrue(testCase, any(strcmp(r.matched, 'openminds.fields.description')), 'description');
verifyTrue(testCase, any(strcmp(r.equivalent, 'openminds.openminds_id')), 'openminds_id');
end

function testAFieldOutsideTheElementTemplateCarriesIt(testCase)
v1 = elementTerm('41268b6f5c6a3d4e_0e00000000000023', '');
v1.openminds_element = struct('note', 'kept');
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: openminds_element.note');
v1 = elementTerm('41268b6f5c6a3d4e_0e00000000000023', '');
v1.depends_on(2).name = 'openminds_1';
v1.depends_on(2).value = '41268b6f5c6a3d4e_0e00000000000024';
verifyCarried(testCase, v1, 'depends_on(openminds_1)');
end

% ===================== openminds_stimulus ==============================

function testOpenmindsStimulusIsSwitched(testCase)
verifyTrue(testCase, any(strcmp(did2.convert.rawV1Classes(), 'openminds_stimulus')));
out = runRaw(approachLabel('41268b6f5c6a3d4e_0e00000000000031'));
verifyEqual(testCase, out.summary.legacy_ndi_document.bodies_read_raw_v1, 1);
end

function testAnApproachLabelIsCarriedForTheSecondPass(testCase)
% INVERTED 2026-11-01. This asserted the document passed through stamped
% did_v2 ("a passthrough, not a carry"), validated against the V_eta
% `openminds_stimulus` tombstone. It is now CARRIED whole as v1 with a note
% (carry-165, [v1 passthroughs accepted]): stamped did_v1, never read against
% V_eta, so the tombstone can be deleted. The epoch must still survive for
% NDI's second pass.
v1 = approachLabel('41268b6f5c6a3d4e_0e00000000000031');
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
doc = docWithId(out, v1.base.id);
verifyEqual(testCase, char(doc.document_class.schema_version), 'did_v1', ...
    'carried whole as v1, not a did_v2 passthrough');
verifyEqual(testCase, doc.epochid.epochid, 't00001', 'the epoch survives for the second pass');
verifyCarried(testCase, v1, '[carry-165]');
end

function testADabTetanusLabelIsReportedAsAwaitingTheDabMap(testCase)
% Decided by Jess Haley, 2026-12-15 [a class only a dataset map can settle is
% settled by the map] (did-schema docs/plans/did_v2_go_forward_class_audit.md):
% Dab's before/after optogenetic tetanus labels have their settled v2 home in
% Dab's dataset map, and the generic run reports them by id as "awaiting the
% Dab map". One label by node (EMPTY:0000221, "after"), one by name only
% ("before"), the test NDI's sliceTetanus applies; a vhlab approach label is
% not Dab's and is reported as needing a dataset map.
after = dabLabel('41268b6f5c6a3d4e_0e00000000000034', 'EMPTY:0000221', ...
    'Approach: after optogenetic tetanus');
before = dabLabel('41268b6f5c6a3d4e_0e00000000000035', '', ...
    'Approach: before optogenetic tetanus');
other = approachLabel('41268b6f5c6a3d4e_0e00000000000036');
verifyCarried(testCase, after, '[carry-165] needs_mapping: awaiting the Dab map');
verifyCarried(testCase, before, '[carry-165] needs_mapping: awaiting the Dab map');
out = runRaw({after, before, other});
verifyEmpty(testCase, out.quarantine);
rep = did2.convert.migrationReport('collect', out.migrated);
verifyEqual(testCase, rep.counts.documents, 3, 'the denominator');
verifyEqual(testCase, rep.counts.not_migrated, 3);
ids = {rep.not_migrated.document_id};
whys = {rep.not_migrated.why};
verifyEqual(testCase, whys(strcmp(ids, after.base.id)), {'awaiting the Dab map'});
verifyEqual(testCase, whys(strcmp(ids, before.base.id)), {'awaiting the Dab map'});
verifyEqual(testCase, whys(strcmp(ids, other.base.id)), {'needs a dataset map'});
verifyEqual(testCase, rep.counts.not_migrated_by_why, ...
    struct('why', {'awaiting the Dab map', 'needs a dataset map'}, 'count', {2, 1}));
end

function testTheInventedStimulusEdgeStillQuarantines(testCase)
v1 = approachLabel('41268b6f5c6a3d4e_0e00000000000032');
v1.depends_on(1).name = 'stimulus_id';
out = runRaw(v1);
verifyEqual(testCase, numel(out.quarantine), 1);
verifyEqual(testCase, out.quarantine(1).identifier, 'did2:convert:openmindsStimulusInventedEdge');
end

function testAFieldOutsideTheStimulusTemplateCarriesIt(testCase)
v1 = approachLabel('41268b6f5c6a3d4e_0e00000000000033');
v1.openminds_stimulus = struct('note', 'kept');
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: openminds_stimulus.note');
v1 = did2.unittest.helpers.setDependency(approachLabel('41268b6f5c6a3d4e_0e00000000000033'), ...
    'element_id', 'el_1');
verifyCarried(testCase, v1, 'depends_on(element_id)');
end

% ===================== the family ======================================

% ===================== fixtures, from the TEMPLATES and WRITER ============

% ===================== [bare taxon number read as NCBITaxon] ============

function testABareTaxonNumberIsReadAsNCBITaxonAndRoundTrips(testCase)
% Decided by Jess Haley, 2026-11-30 [bare taxon number read as NCBITaxon]
% (did-schema did_v2_go_forward_class_audit.md; Waltham-Data-Science/
% did-schema#378 item (i) D1): Soph's openMINDS Species states "9669", a bare
% NCBI Taxonomy number; the migrator reads it as NCBITaxon:9669 (registered,
% "Mustela putorius furo"), and the round trip reads the v1 bare number as
% that node (equivalent, not lost)
v1 = subjectTerm('41268b6f5c6a3d4e_0e00000000000071', 'Species', ...
    'Mustela putorius furo', '9669', '', '');
out = runRaw(v1);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'converted, not carried');
verifyNumElements(testCase, out.migrated, 1);
t = did2.unittest.helpers.valueCell(out.migrated{1});
verifyEqual(testCase, char(t.node), 'NCBITaxon:9669', 'the bare number is read as NCBITaxon');
verifyEqual(testCase, char(t.name), 'Mustela putorius furo');
ix = did2.schema.termIndex();
verifyTrue(testCase, isKey(ix.byNode, did2.schema.curieKey('NCBITaxon:9669')), ...
    'premise: the term registry holds NCBITaxon:9669');
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'Species 9669', {});
verifyTrue(testCase, any(strcmp(r.equivalent, 'openminds.fields.preferredOntologyIdentifier')), ...
    'the v1 bare number is the rebuilt node in another notation');
end

function testARoundTripOfAnotherTaxonNumberIsLost(testCase)
% control for the round trip's reading: a v1 bare number that does not read
% as the rebuilt node (9670 against NCBITaxon:9669) is a loss, not equivalent
v1 = subjectTerm('41268b6f5c6a3d4e_0e00000000000072', 'Species', ...
    'Mustela putorius furo', '9669', '', '');
out = runRaw(v1);
v1.openminds.fields.preferredOntologyIdentifier = '9670';
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, any(strcmp({r.lost.path}, 'openminds.fields.preferredOntologyIdentifier')), ...
    'a different taxon number is not the rebuilt node');
end

function testTaxonNodesThatAreNotBareNumbersAreUnchanged(testCase)
% controls for [bare taxon number read as NCBITaxon]: a Species identifier
% that already names its prefix is kept (not prefixed twice); one that is not
% all digits is kept as written; a bare number on another openMINDS type is
% kept as written
cases = { ...
    'Species, prefixed', 'Species', 'Mustela putorius furo', 'NCBITaxon:9669', 'NCBITaxon:9669'; ...
    'Species, not digits', 'Species', 'ferret', '9669a', '9669a'; ...
    'BiologicalSex, digits', 'BiologicalSex', 'female', '383', '383'};
for k = 1:size(cases, 1)
    [label, type, name, node, want] = cases{k, :};
    v1 = subjectTerm(sprintf('41268b6f5c6a3d4e_0e0000000000008%d', k), type, name, node, '', '');
    out = runRaw(v1);
    verifyEmpty(testCase, out.quarantine, label);
    verifyNumElements(testCase, out.migrated, 1, label);
    t = did2.unittest.helpers.valueCell(out.migrated{1});
    verifyEqual(testCase, char(t.node), want, label);
end
end

function testOpenmindsSpeciesNodeReadsOnlyABareSpeciesNumber(testCase)
% did2.convert.openmindsSpeciesNode, the one place the rule is written
S = 'https://openminds.om-i.org/types/Species';
verifyEqual(testCase, did2.convert.openmindsSpeciesNode('9669', S), 'NCBITaxon:9669');
verifyEqual(testCase, did2.convert.openmindsSpeciesNode(' 9669 ', S), 'NCBITaxon:9669');
verifyEqual(testCase, did2.convert.openmindsSpeciesNode('9669', 'Species'), 'NCBITaxon:9669');
verifyEqual(testCase, did2.convert.openmindsSpeciesNode('NCBITaxon:9669', S), 'NCBITaxon:9669');
verifyEqual(testCase, did2.convert.openmindsSpeciesNode('9669a', S), '9669a');
verifyEqual(testCase, did2.convert.openmindsSpeciesNode('', S), '');
verifyEqual(testCase, did2.convert.openmindsSpeciesNode('9669', ...
    'https://openminds.om-i.org/types/Strain'), '9669');
verifyEqual(testCase, did2.convert.openmindsSpeciesNode('9669', ''), '9669');
end

function f = fixtures()
% {label, batch}
s = [subjectFixtures(); elementFixtures(); ...
    {'openminds_stimulus, approach label', approachLabel('41268b6f5c6a3d4e_0e00000000000031')}];
f = cell(1 + size(s, 1), 2);
f(1, :) = {'openminds, strain and species', strainPair()};
for k = 1:size(s, 1)
    f(1 + k, :) = {s{k, 1}, s(k, 2)};
end
end

function f = elementFixtures()
f = {'openminds_element, cell type', elementTerm('41268b6f5c6a3d4e_0e00000000000021', ''); ...
    'openminds_element, cell type with an id', elementTerm('41268b6f5c6a3d4e_0e00000000000022', ...
        'CellType/dc2f5dd6-5cea-477c-a035-ca2dd3e6649d')};
end

function f = subjectFixtures()
f = {'openminds_subject, sex', subjectTerm('41268b6f5c6a3d4e_0e00000000000011', ...
        'BiologicalSex', 'hermaphrodite', 'PATO:0001340', '', ''); ...
    'openminds_subject, species', subjectTerm('41268b6f5c6a3d4e_0e00000000000012', ...
        'Species', 'Caenorhabditis elegans', 'NCBITaxon:6239', ...
        'Caenorhabditis elegans is a species of nematode.', 'C. elegans')};
end

function v1 = subjectTerm(id, type, name, node, definition, synonym)
% openMINDSobj2ndi_document(term, sessionId, 'subject', subjectId): the
% template's subject_id edge, then the empty `openminds` edge of a childless term
v1 = termDocument('openminds_subject', id, type, name, node, definition, synonym);
v1 = did2.unittest.helpers.setDependency(v1, 'subject_id', '41268b6f5c6a3d4e_0e000000000000a1');
v1.depends_on(2) = struct('name', 'openminds', 'value', '');
v1 = jsondecode(jsonencode(v1));
end

function v1 = geneticStrainType(id, name, openmindsId)
% openMINDSobj2ndi_document(term, sessionId, 'subject', subjectId) for a
% GeneticStrainType controlled term that names no node, its openMINDS
% instance IRI as the id (Dab's and JH's wildtype, knockin, transgenic)
v1 = subjectTerm(id, 'GeneticStrainType', name, '', '', '');
v1.openminds.openminds_id = openmindsId;
end

function v1 = labStrain(id, name, openmindsId)
% openMINDSobj2ndi_document(strain, sessionId, 'subject', subjectId) for a
% Strain with no ontology node (lab-made), its fields in the Strain shape
v1 = did2.unittest.helpers.ndiDocument('openminds_subject', 'Id', id);
flds = struct('alternateIdentifier', '', 'backgroundStrain', [], 'breedingType', [], ...
    'description', '', 'digitalIdentifier', [], 'diseaseModel', [], ...
    'geneticStrainType', [], 'laboratoryCode', '', 'name', name, ...
    'ontologyIdentifier', '', 'phenotype', '', 'species', [], ...
    'stockNumber', [], 'synonym', '');
v1.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/Strain', ...
    'matlab_type', 'openminds.core.research.Strain', 'openminds_id', openmindsId, ...
    'fields', flds);
v1 = did2.unittest.helpers.setDependency(v1, 'subject_id', '41268b6f5c6a3d4e_0e000000000000a1');
v1.depends_on(2) = struct('name', 'openminds', 'value', '');
v1 = jsondecode(jsonencode(v1));
end

function v1 = elementTerm(id, openmindsId)
% Dab's cell type (openMINDSobj2ndi_document(term, sessionId, 'element',
% elementId)): the template's element_id edge, then the empty `openminds` edge
v1 = termDocument('openminds_element', id, 'CellType', 'type III BNST neuron', ...
    'EMPTY:0000073', '', '');
v1.openminds.openminds_id = openmindsId;
v1 = did2.unittest.helpers.setDependency(v1, 'element_id', '41268b6f5c6a3d4e_0e000000000000b1');
v1.depends_on(2) = struct('name', 'openminds', 'value', '');
v1 = jsondecode(jsonencode(v1));
end

function v1 = approachLabel(id)
% stimulusDocMaker.m: openMINDSobj2ndi_document(approach, sessionId,
% 'stimulus', stimulatorId, 'epochid.epochid', epochId)
v1 = did2.unittest.helpers.ndiDocument('openminds_stimulus', 'Id', id);
v1.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/StimulationApproach', ...
    'matlab_type', 'openminds.controlledterms.StimulationApproach', 'openminds_id', '', ...
    'fields', struct('definition', '', 'description', 'Assessing spatial frequency tuning', ...
    'interlexIdentifier', '', 'knowledgeSpaceLink', '', ...
    'name', 'Purpose: Assessing spatial frequency tuning', ...
    'preferredOntologyIdentifier', 'NDIC:00000012', 'synonym', ''));
v1.epochid.epochid = 't00001';
v1 = did2.unittest.helpers.setDependency(v1, 'stimulus_element_id', '41268b6f5c6a3d4e_0e000000000000c1');
v1.depends_on(2) = struct('name', 'openminds', 'value', '');
v1 = jsondecode(jsonencode(v1));
end

function v1 = dabLabel(id, node, name)
% Dab's before/after optogenetic tetanus label: an approach label as
% approachLabel writes it, its term the Dab node (EMPTY:0000220/0000221) and name
v1 = approachLabel(id);
v1.openminds.fields.preferredOntologyIdentifier = node;
v1.openminds.fields.name = name;
v1.openminds.fields.description = '';
end

function v1 = termDocument(cls, id, type, name, node, definition, synonym)
v1 = did2.unittest.helpers.ndiDocument(cls, 'Id', id);
v1.openminds = struct('openminds_type', ['https://openminds.om-i.org/types/' type], ...
    'matlab_type', ['openminds.controlledterms.' type], 'openminds_id', '', ...
    'fields', struct('definition', definition, 'description', '', ...
    'interlexIdentifier', '', 'knowledgeSpaceLink', '', 'name', name, ...
    'preferredOntologyIdentifier', node, 'synonym', synonym));
end

function batch = strainPair()
% +haley/doImport.m: an OP50 Strain whose `species` is a Species child, written
% by openMINDSobj2ndi_document with no dependency type
sp = did2.unittest.helpers.ndiDocument('openminds', 'Id', '41268b6f5c6a3d4e_0e00000000000001');
sp.depends_on = struct('name', 'openminds', 'value', '');
sp.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/Species', ...
    'matlab_type', 'openminds.controlledterms.Species', 'openminds_id', '', ...
    'fields', struct('name', 'Escherichia coli', 'preferredOntologyIdentifier', 'NCBITaxon:562', ...
    'definition', '', 'description', '', 'interlexIdentifier', '', ...
    'knowledgeSpaceLink', '', 'synonym', ''));
st = did2.unittest.helpers.ndiDocument('openminds', 'Id', '41268b6f5c6a3d4e_0e00000000000002');
st.depends_on = struct('name', 'openminds_1', 'value', sp.base.id);
f = struct('name', 'Escherichia coli OP50', 'ontologyIdentifier', 'NCBITaxon:637912', ...
    'description', 'OP50 is a strain of E. coli.', 'laboratoryCode', '', 'synonym', '');
f.species = {['ndi://' sp.base.id]};
st.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/Strain', ...
    'matlab_type', 'openminds.core.research.Strain', 'openminds_id', '', 'fields', f);
batch = {jsondecode(jsonencode(sp)), jsondecode(jsonencode(st))};
end

% ===================== helpers =========================================

function out = runRaw(batch)
if ~iscell(batch); batch = {batch}; end
out = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
end

function s = docWithId(out, id)
s = [];
for k = 1:numel(out.migrated)
    b = out.migrated{k}.toStruct();
    if strcmp(char(b.base.id), id)
        s = b;
        return;
    end
end
end

function verifyCarried(testCase, v1, part)
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
label = sprintf('%s (%s)', v1.document_class.class_name, part);
verifyEmpty(testCase, out.quarantine, label);
verifyTrue(testCase, carried, [label ': not carried as the untouched v1 source']);
verifyTrue(testCase, contains(notes, part), sprintf('%s: the note does not name it: %s', label, notes));
end
