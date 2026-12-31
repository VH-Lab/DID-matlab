function tests = testMigratorsJ
%TESTMIGRATORSJ Brainstorm-J split/fold migrator tests (TargetVersion 'V_eta').
%
%   Exercises the did_v1 -> V_eta migrators routed by did2.convert.v1_to_v2
%   when TargetVersion == 'V_eta'. Covers:
%     - subject_group      -> bare `subject` (v3.0.0; no is_group/is_biological)
%     - treatment_transfer -> carried whole as v1 ([treatment transfer stays v1])
%                             + session anchor (1 -> 3, D4)
%     - ontology_table_row -> every row carried whole as v1 with a carry-026
%                             note ([table rows carried as v1], Jess Haley,
%                             2026-10-30); no subject, no statements, no
%                             per-table map
%     - treatment          -> temperature_/dose_/term_manipulation by structure,
%                             + a site term_observation for a located site (D3)
%     - treatment_drug     -> dose_manipulation (mixture -> dose composite)
%     - virus_injection    -> dose_manipulation (virus + dilution)
%     - probe_location     -> term_observation about the probe-subject (D5)
%     - ontology_label     -> DEFERRED passthrough (the label value was fine; the
%                             referent was not -- see the migrator header)
%     - image_stack        -> body-backed image_observation + sampled_body (§C.4)
%   D10/D11 are decided (parameters on subject_statement; per-table subject
%   maps; multi-party events bind via a shared time_reference). Tables are moved
%   off the naive per-column seed onto their maps one at a time (see Contents.m).
%
%   Runs with Validate=false so they assert the TRANSFORM (routing + field
%   placement) without a V_eta schema cache at the runner working directory.
%
%   STATUS of the 2026-08-11 ontology_label pair
%   (testOntologyLabelKeepsExactlyTheOneRealEdge,
%   testOntologyLabelDocumentIdSurvivesTheWholePipeline): WRITTEN WITHOUT
%   MATLAB -- there is neither MATLAB nor Octave in the environment they were
%   authored in, and NEITHER TEST HAS BEEN EXECUTED. Their mutation sensitivity
%   was checked by transcribing the three real code paths they depend on
%   (universalRenames.renameDependsOnEntries, the migrator body, the edge
%   reader) and breaking each in turn; that is a transcription, not a run. CI is
%   the gate.
%
%   STATUS of the 2026-08-11 ontology_table_row patch/cultivation set
%   (testCultivationPlateIsNotMigratedAsABacterialPatch,
%   testPatchGeometryCarriesUnenumeratedColumns,
%   testPatchGeometryStillDispatchesOnGeometryEvidence, and the amended document
%   count in testPatchGeometryTableMap): SAME CAVEAT -- WRITTEN WITHOUT MATLAB,
%   NOT EXECUTED. The property they pin (that the C. elegans CULTIVATION-PLATE
%   table and the bacterial-patch GEOMETRY table produce identical answers for
%   all three of the old dispatch clauses) was settled outside MATLAB, from NDI
%   origin/main `+haley/doImport.m` + `+haley/tableDoc_dictionary.json`, with a
%   transliteration of extractColumns/colByKey/isPatchGeometryTable driven by
%   the real column sets of all nine ontologyTableRow-producing tables. CI is
%   the gate.
%
%   STATUS of the 2026-08-11 image_stack `document_id` set
%   (testImageStackFoldCarriesDocumentIdIntoTheOntologyTableRowSlot -- which is
%   the INVERSION of testImageStackFoldDropsDocumentIdForWantOfASlot, not a
%   patch of it; testImageStackDocumentIdReferentSurvivesTheBatch, rewritten to
%   grade the REAL emitted edge instead of a synthetic probe;
%   testImageStackBabuShapeOmitsTheSlotRatherThanEmittingItBlank and
%   testImageStackBlankDocumentIdIsOmittedNotCarriedThrough, both new; plus the
%   behaviourImageStack / behaviourPlateRow / babuImageStack fixtures): SAME
%   CAVEAT -- WRITTEN WITHOUT MATLAB. There is neither MATLAB nor Octave in the
%   environment they were authored in and NOTHING IN THIS REPO WAS EXECUTED
%   there. What they assert was settled from NDI origin/main (+haley/doImport.m,
%   +babu/import.m, +NDIMaker/tableDocMaker.m, the ontologyTableRow template),
%   from the did-schema working tree (image_observation's new
%   `ontology_table_row_id` slot, 6cf31f2) and from this repo's own sources and
%   `git log`; the migrator header names each command. Their MUTATION
%   SENSITIVITY was proven on CI, not by transcription --
%   `test-migrators-quick.yml` on a throwaway branch, one mutation per run:
%
%       CONTROL     31463389188  259d4ca  SUCCESS
%       MUTATION A  31463723277  305bf07  carry DELETED    -> 2 FAILED of 885
%                   ...FoldCarriesDocumentIdIntoTheOntologyTableRowSlot
%                   ...DocumentIdReferentSurvivesTheBatch
%       MUTATION B  31463724722  b03a411  carry UNCONDITIONAL (blank edge)
%                                                          -> 2 FAILED of 885
%                   ...BabuShapeOmitsTheSlotRatherThanEmittingItBlank
%                   ...BlankDocumentIdIsOmittedNotCarriedThrough
%
%   TWO mutations, opposite directions, because ONE would not distinguish a
%   test that sees the carry from a test that sees the CONDITION on it.
%   CI is the gate.
%
%   Run with:  results = runtests('did2.unittest.testMigratorsJ');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% The migrators run inside did2.convert.v1_to_v2, which disarms the
% TermRegistry strict mode for the call (T19: the check is for imports; a
% migrator transcribes the source's own terms, which the registry need not
% hold yet). A test that calls a migrator directly runs it the same way.
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function setup(testCase) %#ok<INUSD>
% each test is its own migration run: its gaps and carries only
% (did2.convert.migrationReport; v1_to_v2 keeps a run it did not begin)
did2.convert.migrationReport('begin');
end

function out = runJ(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function out = viewedJ(testCase, out)
%VIEWEDJ OUT with its times read in today's shape, on either schema.
%   On the time model's schema (did-schema #306) it first checks that the
%   migration wrote `time_reference` and no retired time class ([old time
%   classes retire as the new value lands], Jess Haley, 2026-12-02), then
%   reads each time through did2.convert.roundtrip.timeReferenceView, so the
%   caller's checks of the anchor (its start as written, the edge naming it,
%   "during the session") run on the new shape too. On today's schema it
%   checks that today's time classes were written and returns OUT unchanged.
did2.unittest.helpers.verifyTimesWritten(testCase, out.migrated);
out = did2.unittest.helpers.viewResultTimes(out);
end

function verifyImageStackTimeJ(testCase, out, obs)
%VERIFYIMAGESTACKTIMEJ An image stack's time, in the loaded schema's shape.
%   Today's schema: one relative_time_reference anchor, named by
%   time_reference_id (3 documents: observation, sampled_body, anchor).
%   The time model (did-schema #306, rule time_shared_or_inline; [an
%   interaction has one time], Jess Haley, 2026-12-02): the stack's own time
%   is inline on the observation, its frame named by frame_id, and no anchor
%   document is written (2 documents).
edges = sort(did2.unittest.helpers.dropSessionEdge(depNamesOf(obs)));
verifyEqual(testCase, numel(out.migrated), 2, ...
    'the fold arm is 1 -> intensity_observation + sampled_body (time inline)');
verifyEqual(testCase, nLeafJ(out.migrated, 'time_reference'), 0);
b = obs.toStruct();
verifyTrue(testCase, isfield(did2.document.blockOf(b, 'interaction'), 'time_reference') ...
    && ~isempty(did2.document.blockOf(b, 'interaction').time_reference), 'the stack''s time is inline');
verifyEqual(testCase, edges, {'entity_id', 'frame_id'});
verifyNotEmpty(testCase, depVal(obs, 'frame_id'));
end

function out = runJUnit(v1)
% a sorted unit (element el_1) whose sorting run labels it a single unit:
% [sorted units are cells or groups] (Jess Haley, 2026-10-26); without a label
% it is a Group ([an unlabelled unit is a group], testRawV1RoundTripElement).
% Its probe (the underlying element) is in the batch, on the unit's subject:
% a unit whose probe is not in the batch is carried, carry-151 ([unit with no
% probe in the batch carried], Jess Haley, 2026-10-29). The probe's own
% documents are then left out of OUT.migrated, so the assertions see only what
% the unit emitted, as before.
probe = unitProbeOf(v1);
batch = {v1};
if ~isempty(probe); batch{end+1} = probe; end
out = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2', ...
    'UnitQualityLabels', {'el_1', 'single'});
if isempty(probe); return; end
probeId = probe.base.id;
unitId = v1.base.id;
keep = true(1, numel(out.migrated));
for k = 1:numel(out.migrated)
    d = out.migrated{k}.toStruct();
    if strcmp(char(did2.document.idOf(d)), probeId)
        keep(k) = false;
        continue;
    end
    refs = {};
    if isfield(d, 'depends_on') && ~isempty(d.depends_on)
        deps = d.depends_on;
        if iscell(deps); deps = [deps{:}]; end
        for j = 1:numel(deps)
            for f = {'value', 'document_id', 'id'}
                if isfield(deps(j), f{1}) && ischar(deps(j).(f{1}))
                    refs{end+1} = deps(j).(f{1}); %#ok<AGROW>
                end
            end
        end
    end
    keep(k) = ~(any(strcmp(refs, probeId)) && ~any(strcmp(refs, unitId)));
end
out.migrated = out.migrated(keep);
end

function probe = unitProbeOf(unit)
%UNITPROBEOF The probe a sorted-unit element fixture is built on (an n-trode
%   on the unit's subject, id = the unit's underlying_element_id), or [] when
%   the fixture names no underlying element.
probe = [];
deps = unit.depends_on;
under = deps(strcmp({deps.name}, 'underlying_element_id'));
if isempty(under) || isempty(under(1).value); return; end
subj = deps(strcmp({deps.name}, 'subject_id'));
probe = elementDoc('probe', 'n-trode', 'ndi.probe.timeseries.mfdaq', 1, subj(1).value, '');
probe.base.id = char(under(1).value);
end

function v = depVal(doc, name)
%DEPVAL Read an edge off a CONVERTED document.
%
%   BOTH SPELLINGS ARE ACCEPTED, and that is a repair rather than a
%   convenience. A did2 edge is `document_id` after universalRenames
%   (universalRenames.m:372-380) and `value` on a raw migrator body, and BOTH
%   reach this helper depending on which document is under test -- the
%   `oneepoch` fold failed twice on exactly this before the tolerant read was
%   used. `+did2/+validate/references.m:176-179` already resolves it the same
%   way and in the same order, so this mirrors the validator rather than
%   inventing a second convention. Reading `.value` alone did not merely miss
%   the edge, it ERRORED on a struct that carries only the other field.
v = '';
deps = doc.get('depends_on');
for k = 1:numel(deps)
    if isfield(deps(k), 'name') && strcmp(deps(k).name, name)
        if isfield(deps(k), 'document_id') && ~isempty(deps(k).document_id)
            v = deps(k).document_id;
        elseif isfield(deps(k), 'value')
            v = deps(k).value;
        end
        return;
    end
end
end

function names = depNamesOf(doc)
%DEPNAMESOF The `name` of every edge on a CONVERTED document, as a cellstr.
%
%   depVal answers "what is this edge's value" and returns '' for BOTH "the
%   edge is missing" and "the edge is present and empty". Those two are not the
%   same thing: an emitted-but-blank edge is the invented-empty-edge pattern
%   (7,233 documents in the last census, every one of them validating clean
%   because references.m:90 skips empty edges). Any test that has to tell them
%   apart reads the names instead.
names = {};
deps = doc.get('depends_on');
for k = 1:numel(deps)
    if isfield(deps(k), 'name')
        names{end+1} = deps(k).name; %#ok<AGROW>
    end
end
end

% ===================== subject_group -> bare subject ===================

function testSubjectGroupBecomesBareSubject(testCase)
v1 = struct();
v1.document_class = struct('class_name', 'subject_group', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'document_id', {});
v1.base = struct('id', 'aa_11', 'session_id', 'aa_99', ...
    'name', 'cohortA', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.subject_group = struct('group_name', 'cohortA', 'description', 'the treated cohort');
out = runJ(v1);

verifyEqual(testCase, numel(out.migrated), 1);
doc = out.migrated{1};
% did-schema #88: a subject_group is an `entity` of type group
verifyEqual(testCase, did2.unittest.helpers.classKey(doc), 'group');
verifyEqual(testCase, doc.get('document_class.schema_version'), 'did_v2');
verifyEqual(testCase, doc.get('local_identifier'), 'cohortA');
% bare identity: is_group / is_biological must NOT be present in V_eta
sub = did2.document.blockOf(doc, 'entity');
verifyFalse(testCase, isfield(sub, 'is_group'));
verifyFalse(testCase, isfield(sub, 'is_biological'));
end

function testSubjectGroupEmptyNameIsCarriedWholeAsV1(testCase)
% INVERTED 2026-10-25 (was testSubjectGroupEmptyNameFallsBackToId: the required
% local_identifier was filled with the document id). [no invented values] /
% [generic stage is lossless] (Jess Haley): the group is carried whole as v1.
v1 = struct();
v1.document_class = struct('class_name', 'subject_group', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'document_id', {});
v1.base = struct('id', 'grp_noname', 'session_id', 'aa_99', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.subject_group = struct('group_name', '', 'description', '');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyEqual(testCase, out.migrated{1}.className(), 'subject_group');
end

function testSubjectWithNoLocalIdIsCarriedWholeAsV1(testCase)
% INVERTED 2026-10-25 (was testSubjectCarryForwardFillsLocalId: an empty
% local_identifier was filled from the document id). [no invented values] /
% [generic stage is lossless] (Jess Haley): the subject is carried whole as v1.
v1 = struct();
v1.document_class = struct('class_name', 'subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'document_id', {});
v1.base = struct('id', 'sub_bare', 'session_id', 'sess_09', ...
    'name', 'subject', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.subject = struct('local_identifier', '', 'description', '');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyEqual(testCase, out.migrated{1}.className(), 'subject');
end

function testSubjectCarryForwardPreservesLocalId(testCase)
% A v1 subject that already has a handle keeps it (fallback only fires when empty).
v1 = struct();
v1.document_class = struct('class_name', 'subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'document_id', {});
v1.base = struct('id', 'sub_named', 'session_id', 'sess_09', ...
    'name', 'subject', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.subject = struct('local_identifier', 'mouse_42@lab', 'description', '');
out = runJ(v1);
doc = out.migrated{1};
verifyEqual(testCase, doc.get('local_identifier'), 'mouse_42@lab');
end

function testSubjectGroupMintsMemberRelations(testCase)
% A subject_group carrying member links (subject_id_1..N) becomes the bare
% subject PLUS one member_of directed_relation per member (child = member,
% parent = the group), so the membership is preserved rather than dropped.
v1 = struct();
v1.document_class = struct('class_name', 'subject_group', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id_1', 'subject_id_2', 'subject_id_3'}, ...
    'value', {'m_1', 'm_2', 'm_3'});
v1.base = struct('id', 'grp_1', 'session_id', 'aa_99', ...
    'name', 'cohortB', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.subject_group = struct('group_name', 'cohortB', 'description', '');
out = runJ(v1);

% 1 subject + 3 member_of relations
verifyEqual(testCase, numel(out.migrated), 4);
sub = firstOfClassJ(out.migrated, 'group');   % #88: an entity of type group
verifyEqual(testCase, did2.document.idOf(sub), 'grp_1');   % group id preserved
verifyEqual(testCase, out.summary.by_class.directed_relation, 3);
% each relation is member --member_of--> group
children = {};
for k = 1:numel(out.migrated)
    d = out.migrated{k};
    if strcmp(d.get('document_class.class_name'), 'directed_relation')
        verifyEqual(testCase, did2.build.vocabularyHandle('relation', d.get('relation')), 'member_of');
        verifyEqual(testCase, depVal(d, 'parent_id'), 'grp_1');   % the group
        children{end+1} = depVal(d, 'child_id'); %#ok<AGROW>
    end
end
verifyEqual(testCase, sort(children), {'m_1', 'm_2', 'm_3'});
end

% ============ openminds_subject -> term_assertion (decompose) ==========

function testOpenmindsSubjectBecomesTermAssertion(testCase)
% Brainstorm J does not store the openMINDS bundle: each openMINDS entity about
% a subject (Species / Strain / Sex) decomposes into one term_assertion on that
% subject. The entity type names the variable; the ontology id is the value.
v1 = struct();
v1.document_class = struct('class_name', 'openminds_subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id', 'openminds'}, 'value', {'subj_007', ''});
v1.base = struct('id', 'om_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/Species', ...
    'matlab_type', 'openminds.controlledterms.Species', ...
    'fields', struct('name', 'Caenorhabditis elegans', ...
        'preferredOntologyIdentifier', 'NCBITaxon:6239', 'synonym', 'C. elegans'));
out = runJ(v1);

verifyEqual(testCase, numel(out.migrated), 1);
a = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(a), 'assertion+term');
% the entity type -> the asserted variable; the ontology id + label -> the value
% the registry label for NCIT:C45293 is 'Species' (#88 writes registry labels)
verifyEqual(testCase, a.get('variable').name, 'Species');
verifyEqual(testCase, did2.unittest.helpers.valueCell(a).node, 'NCBITaxon:6239');
verifyEqual(testCase, did2.unittest.helpers.valueCell(a).name, 'Caenorhabditis elegans');
verifyEqual(testCase, depVal(a, 'entity_id'), 'subj_007');
% an assertion is timeless: #88 class `assertion`, not an interaction
verifyEqual(testCase, a.get('document_class.class_name'), 'assertion');
end

function testOpenmindsGeneticStrainTypeVariableIsDeCamelCased(testCase)
v1 = struct();
v1.document_class = struct('class_name', 'openminds_subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'om_2', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/GeneticStrainType', ...
    'fields', struct('name', 'knockout', 'ontologyIdentifier', 'X:1'));
out = runJ(v1);
a = out.migrated{1};
verifyEqual(testCase, a.get('variable').name, 'genetic strain type');
verifyEqual(testCase, did2.unittest.helpers.valueCell(a).node, 'X:1');
end

function testAnOpenmindsIdThatDoesNotRebuildIsCarried(testCase)
% [openMINDS subject leftovers] (Decided by Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): a controlled term's openminds_id is rebuilt
% from the term through the registry's `equivalent` list, "and a document whose
% id does not rebuild is carried" (register row carry-116); "a lab-made
% strain's `openminds_id` goes on the strain entity's `global_identifier`",
% which NDI's second pass writes (NDI-matlab a24ee16a, #1107), so a lab-made
% strain converts to its term assertion like any other subject document.
% The id is NOT openMINDS's own C. elegans instance: since did-schema #231
% ([species text is the openMINDS equivalent], Jess Haley, 2026-10-29) the
% registry records `openminds:species/caenorhabditisElegans` as NCBITaxon:6239's
% equivalent, so that id rebuilds and the document converts. An id under the
% same term that names no recorded equivalent is the case this test is about.
v1 = struct();
v1.document_class = struct('class_name', 'openminds_subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'om_3', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/Species', ...
    'matlab_type', 'openminds.controlledterms.Species', ...
    'openminds_id', 'https://openminds.om-i.org/instances/species/caenorhabditisElegansLabVariant', ...
    'fields', struct('name', 'Caenorhabditis elegans', ...
        'preferredOntologyIdentifier', 'NCBITaxon:6239'));
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-116] '), d);
lab = v1;
lab.base.id = 'om_4';
lab.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/Strain', ...
    'matlab_type', 'openminds.core.research.Strain', ...
    'openminds_id', 'https://openminds.om-i.org/instances/strain/abc123', ...
    'fields', struct('name', 'OP50-GFP'));
out = runJ(lab);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'a lab-made strain converts, not carried');
verifyNumElements(testCase, out.migrated, 1);
a = out.migrated{1};
% NCIT:C14419 "Organism Strain" (Jess Haley, 2026-11-03), not the label 'strain'
verifyEqual(testCase, a.get('variable').name, 'Organism Strain');
verifyEqual(testCase, a.get('variable').node, 'NCIT:C14419');
verifyEqual(testCase, did2.unittest.helpers.valueCell(a).name, 'OP50-GFP');
end

function testAnOpenmindsIdRebuildsThroughTheEquivalentList(testCase)
% the rebuild reads the registry row's `equivalent` list ([term equivalents
% recorded]); a stub registry stands in until did-schema adds the column
reg = struct('terms', {{struct('name', 'Caenorhabditis elegans', 'node', 'NCBITaxon:6239', ...
    'equivalent', {{'openminds:caenorhabditisElegans', 'wikidata:Q91703'}}), ...
    struct('name', 'Mus musculus', 'node', 'NCBITaxon:10090')}});
ix = did2.schema.termIndex(reg);
verifyTrue(testCase, ix.present);
verifyTrue(testCase, did2.convert.openmindsIdRebuilds('NCBITaxon:6239', ...
    'https://openminds.om-i.org/instances/species/caenorhabditisElegans', ix));
verifyTrue(testCase, did2.convert.openmindsIdRebuilds('NCBITaxon:6239', ...
    'caenorhabditisElegans', ix));
verifyFalse(testCase, did2.convert.openmindsIdRebuilds('NCBITaxon:6239', ...
    'https://openminds.om-i.org/instances/species/musMusculus', ix));
verifyFalse(testCase, did2.convert.openmindsIdRebuilds('NCBITaxon:10090', ...
    'musMusculus', ix), 'a row with no equivalent list rebuilds nothing');
end

function testAnOpenmindsIriRebuildsThroughItsRegisteredCurie(testCase)
% [term equivalents recorded] (Jess Haley, 2026-10-27): a filled `equivalent`
% list holds CURIEs in a registered prefix and spelling (did-schema
% check_term_registry R13). did-schema's CURIE registry writes the openMINDS
% instance https://openminds.om-i.org/instances/<terminology>/<name> as
% `openminds:<terminology>/<name>`, so v1's IRI id rebuilds through that form
reg = struct('terms', {{struct('name', 'Caenorhabditis elegans', 'node', 'NCBITaxon:6239', ...
    'equivalent', {{'openminds:species/caenorhabditisElegans'}})}});
ix = did2.schema.termIndex(reg);
base = 'https://openminds.om-i.org/instances/';
verifyTrue(testCase, did2.convert.openmindsIdRebuilds('NCBITaxon:6239', ...
    'https://openminds.om-i.org/instances/species/caenorhabditisElegans', ix, base));
verifyTrue(testCase, did2.convert.openmindsIdRebuilds('ncbitaxon:6239', ...
    'https://openminds.om-i.org/instances/species/caenorhabditisElegans', ix, base), ...
    'a CURIE''s prefix case is notation');
verifyFalse(testCase, did2.convert.openmindsIdRebuilds('NCBITaxon:6239', ...
    'https://openminds.om-i.org/instances/species/musMusculus', ix, base));
verifyFalse(testCase, did2.convert.openmindsIdRebuilds('NCBITaxon:6239', ...
    'https://openminds.ebrains.eu/instances/species/caenorhabditisElegans', ix, base), ...
    'an IRI outside the registered uri_base does not rebuild');
end

function testADecidedOpenmindsInstanceRebuildsFromItsNode(testCase)
% Decided by Jess Haley, 2026-11-19 [openMINDS ids rebuild the subject terms]
% and [knockin is NCIT Knock-in] (Waltham-Data-Science/did-schema#212): the
% GeneticStrainType instances wildtype, transgenic and knockin rebuild from
% their decided nodes, BAO:0000089, OBI:1000048 and NCIT:C22492, whatever the
% registry holds: a stub registry with none of the three rows (and an empty
% one) gives the same answer.
iri = 'https://openminds.om-i.org/instances/geneticStrainType/';
reg = struct('terms', {{struct('name', 'Mus musculus', 'node', 'NCBITaxon:10090')}});
ix = did2.schema.termIndex(reg);
verifyTrue(testCase, ix.present);
cases = {'wildtype', 'BAO:0000089'; 'transgenic', 'OBI:1000048'; 'knockin', 'NCIT:C22492'};
for k = 1:size(cases, 1)
    [name, node] = cases{k, :};
    verifyTrue(testCase, did2.convert.openmindsIdRebuilds(node, [iri name], ix), name);
    verifyTrue(testCase, did2.convert.openmindsIdRebuilds(node, ...
        ['openminds:geneticStrainType/' name], ix), [name ', the registered CURIE']);
    [n, label] = did2.convert.openmindsInstanceNode([iri name], ...
        'https://openminds.om-i.org/types/GeneticStrainType');
    verifyEqual(testCase, n, node, name);
    verifyNotEmpty(testCase, label, name);
end
verifyTrue(testCase, did2.convert.openmindsIdRebuilds('ncit:C22492', [iri 'knockin'], ix), ...
    'a CURIE''s prefix case is notation');
% CONTROLS: another node, an instance the decision does not name, another
% type, another IRI base
verifyFalse(testCase, did2.convert.openmindsIdRebuilds('OBI:1000048', [iri 'wildtype'], ix));
verifyFalse(testCase, did2.convert.openmindsIdRebuilds('', [iri 'wildtype'], ix), 'no node');
verifyFalse(testCase, did2.convert.openmindsIdRebuilds('BAO:0000089', [iri 'knockout'], ix));
verifyEmpty(testCase, did2.convert.openmindsInstanceNode([iri 'knockout']));
verifyEmpty(testCase, did2.convert.openmindsInstanceNode([iri 'wildtype'], ...
    'https://openminds.om-i.org/types/Species'), 'another openMINDS type');
verifyEmpty(testCase, did2.convert.openmindsInstanceNode( ...
    'https://openminds.ebrains.eu/instances/geneticStrainType/wildtype'));
end

% ============ element -> subject (+ kind assertions + lineage) =========

function el = elementDoc(name, typ, ndiClass, direct, subjectId, underlyingId)
el = struct();
el.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
deps = struct('name', {'subject_id'}, 'value', {subjectId});
if ~isempty(underlyingId)
    deps(end+1) = struct('name', 'underlying_element_id', 'value', underlyingId);
end
el.depends_on = deps;
el.base = struct('id', 'el_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
el.element = struct('ndi_element_class', ndiClass, 'name', name, ...
    'reference', '1', 'type', typ, 'direct', direct);
end

function testElementDerivedBecomesSubjectDerivedFrom(testCase)
% A derived element (direct=0 with an underlying element) -> a subject (id
% preserved) + kind assertions (nothing dropped) + a derived_from lineage edge.
%
% 2026-10-21: a derived `spikes` element emits NO observation (a recording is
% one observation per epoch with its files as bodies; the spike train's
% per-epoch body is an open question). From 2026-08-18 it emitted a value-less
% time_observation, refused by rule value_inline_or_body. Every
% assertion below still holds -- the term_assertion count is unchanged at 2,
% because the observation is not an assertion -- so this test keeps passing and
% would keep passing if that emission regressed. It is NOT the gate for it:
% testMigratorsJRecordingObservation.m owns that, and the note is here so the
% next reader does not mistake a green run of this test for coverage of it.
out = runJUnit(elementDoc('unit3', 'spikes', 'ndi.neuron', 0, 'subj_007', 'probe_1'));
sub = firstOfClassJ(out.migrated, 'cell');   % #88: a spikes element is an entity of type cell
verifyEqual(testCase, did2.document.idOf(sub), 'el_1');                 % id preserved
% [element local identifier is name and reference] (Jess Haley, 2026-10-26)
verifyEqual(testCase, sub.get('local_identifier'), 'unit3 | 1');
% the v1 type `spikes` is the entity type, not a statement ([cell spellings
% are one meaning], [cell spellings amended], Jess Haley, 2026-10-27); and
% since [ndi element class not kept] (Jess Haley, 2026-10-27; built
% 2026-11-10) `ndi.neuron` is rebuilt from the entity type, not written: no
% term assertion at all (it was one, the class, before)
verifyEqual(testCase, nLeafJ(out.migrated, 'assertion+term'), 0);
% lineage: derived_from the underlying element (safe computational lineage)
rel = firstOfClassJ(out.migrated, 'directed_relation');
verifyTrue(testCase, did2.build.isVocabulary(rel.get('relation'), 'relation', 'derived_from'));   % by node (L1)
verifyEqual(testCase, depVal(rel, 'child_id'), 'el_1');
verifyEqual(testCase, depVal(rel, 'parent_id'), 'probe_1');
end

function testElementKeepsTheSortingRunItWasDerivedFrom(testCase)
% [neuron derived from its sorting run] (Jess Haley, 2026-10-25): a sorted
% neuron whose `jrclust_clusters_id` names a JRCLUST run keeps that link as a
% `prov:wasDerivedFrom` relation from the neuron entity to the JRCLUST
% calculation (whose id jrclust_clusters.m keeps), beside its `derived_from`
% the electrode. INVERTS the old behaviour: element.m read only `subject_id`
% and `underlying_element_id`, and the edge was dropped (1,554 Soph and 21
% 20211116 elements, drop census).
v1 = elementDoc('leftcortex_17', 'spikes', 'ndi.neuron', 0, 'subj_007', 'probe_1');
v1.depends_on(end+1) = struct('name', 'jrclust_clusters_id', 'value', 'jrc_run_1');
out = runJUnit(v1);
rels = allOfClassJ(out.migrated, 'directed_relation');
parents = cellfun(@(r) depVal(r, 'parent_id'), rels, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(parents, 'probe_1')), 'the electrode lineage is still there');
ix = find(strcmp(parents, 'jrc_run_1'));
verifyNumElements(testCase, ix, 1, 'the sorting-run edge was dropped');
if isscalar(ix)
    r = rels{ix};
    verifyEqual(testCase, depVal(r, 'child_id'), 'el_1');
    t = r.get('relation');
    verifyEqual(testCase, char(t.node), 'prov:wasDerivedFrom');
    verifyEqual(testCase, char(t.name), 'wasDerivedFrom');
end
end

function testElementWithNoSortingRunEmitsNoSortingRunEdge(testCase)
% the other half: no `jrclust_clusters_id`, so exactly the one lineage edge
out = runJUnit(elementDoc('unit3', 'spikes', 'ndi.neuron', 0, 'subj_007', 'probe_1'));
verifyNumElements(testCase, allOfClassJ(out.migrated, 'directed_relation'), 1);
end

function testElementDirectDeviceObservesSpecimen(testCase)
% INVERTED 2026-11-27 for [no observes relation in v2] (Decided by Jess Haley,
% 2026-11-26, did-schema docs/plans/did_v2_standing_wiring_plan.md): "v2 has
% no `observes` relation: DID-matlab's first pass stops turning a v1
% element's `subject_id` into one". Pass 1 writes no relation for a direct
% device; NDI's second pass reads its v1 subject_id. Until then this test
% asserted the `observes` relation; the control below is that a derived
% element still gets its `derived_from`.
% The history before that:
% INVERTED AGAIN 2026-10-21 -- the name is true again. From 2026-08-10 this
% asserted that pass 1 drops the loose `observes` relation because element.m
% emitted the replacement: a session-wide voltage_observation carrying the
% probe as `instrument_id`. Decided by Jess Haley, 2026-10-21 (did-schema
% V_eta_recording_observation_plan.md): a recording is ONE observation per
% element PER EPOCH whose value is that epoch's files (data bodies). An element
% names no epoch and carries no file, so pass 1 emits no observation, and with
% nothing in its place `observes` is KEPT (dropping a link with no replacement
% is loss, not retirement). did2.convert.resolveEpochProbemap retires it when it
% emits the per-epoch observation (testMigratorsJRecordingObservation's
% testObservesRelationIsGoneForAMappedRecordingElement pins that half).
% [element class not rebuilt is carried] (Jess Haley, 2026-12-11): class
% ndi.probe.timeseries does not rebuild for an n-trode and would now be
% carried; the fixture takes the class NDI writes for it (probetype2object.json)
out = runJ(elementDoc('probeA', 'n-trode', 'ndi.probe.timeseries.mfdaq', 1, 'subj_007', ''));

verifyEmpty(testCase, firstOfClassJ(out.migrated, 'directed_relation'), ...
    'pass 1 wrote a lineage relation for a direct device ([no observes relation in v2])');
% the control: a derived element keeps its `derived_from` the underlying element
der = runJUnit(elementDoc('unit3', 'spikes', 'ndi.neuron', 0, 'subj_007', 'probe_1'));
rel = firstOfClassJ(der.migrated, 'directed_relation');
verifyNotEmpty(testCase, rel, 'a derived element lost its lineage relation');
verifyEqual(testCase, did2.build.vocabularyHandle('relation', rel.get('relation')), 'derived_from');

verifyEmpty(testCase, firstOfClassJ(out.migrated, 'observation+voltage'), ...
    'pass 1 emitted a recording observation; it is per epoch, minted by the batch pass');

% The element itself is still promoted to a subject with its id PRESERVED --
% ~50 documents reference `element_id`, and moving it is the 11,448-orphan
% shape.
subj = firstOfClassJ(out.migrated, 'device');   % #88: an entity of type device
verifyNotEmpty(testCase, subj, 'the element must still become a subject');
verifyEqual(testCase, did2.document.idOf(subj), 'el_1');
end

% ============ an n-trode's number of electrodes ==========================
%
% Decided by Jess Haley, 2026-10-29 [n-trode count from the channel list]
% (did-schema V_eta_go_forward_class_audit.md): the "number of electrodes"
% (EMPTY:0000408, [number of electrodes minted]) of an n-trode ([n-trode is a
% multielectrode array]) is the count of channels its epochprobemap
% `devicestring` names, cross-checked against the sites of its
% probe_geometry / site2channelmap where one exists; when they disagree the
% device is carried as v1, needs_mapping (carry-156).

function batch = nTrodeBatch(deviceString, geometrySites, mapSites)
% the n-trode el_1 ('probeA', reference 1, session sess_09), an
% epochfiles_ingested whose epochprobemap names it with DEVICESTRING ('' for
% none), and a probe_geometry / site2channelmap of el_1 with that many sites
% ([] for none)
% [element class not rebuilt is carried] (Jess Haley, 2026-12-11): class
% ndi.probe.timeseries does not rebuild for an n-trode and would now be
% carried; the fixture takes the class NDI writes for it (probetype2object.json)
batch = {elementDoc('probeA', 'n-trode', 'ndi.probe.timeseries.mfdaq', 1, 'subj_007', '')};
if ~isempty(deviceString)
    efi = struct();
    efi.document_class = struct('class_name', 'epochfiles_ingested', 'class_version', '1.0.0', ...
        'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
    efi.depends_on = struct('name', {'filenavigator_id'}, 'value', {'fn_1'});
    efi.base = struct('id', 'efi_1', 'session_id', 'sess_09', ...
        'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
    efi.epochfiles_ingested = struct('epoch_id', 't00001', 'files', {{'t00001.rhd'}}, ...
        'epochprobemap', sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'probeA\t1\tn-trode\t%s\tsubj_007\n'], deviceString));
    batch{end+1} = efi;
end
if ~isempty(geometrySites)
    g = struct();
    g.document_class = struct('class_name', 'probe_geometry', 'class_version', '1.0.0', ...
        'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
    g.depends_on = struct('name', {'probe_id'}, 'value', {'el_1'});
    g.base = struct('id', 'geom_1', 'session_id', 'sess_09', ...
        'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
    g.probe_geometry = struct('site_locations_leftright', zeros(1, geometrySites), ...
        'site_locations_frontback', 25 * (0:geometrySites - 1), 'unit', 'um');
    batch{end+1} = g;
end
if ~isempty(mapSites)
    m = struct();
    m.document_class = struct('class_name', 'site2channelmap', 'class_version', '1.0.0', ...
        'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
    m.depends_on = struct('name', {'probe_id', 'probe_geometry_id'}, 'value', {'el_1', 'geom_1'});
    m.base = struct('id', 'map_1', 'session_id', 'sess_09', ...
        'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
    m.site2channelmap = struct('map', (1:mapSites)');
    batch{end+1} = m;
end
% the shape a corpus delivers (so a carry compares equal to its source)
batch = cellfun(@(b) jsondecode(jsonencode(b)), batch, 'UniformOutput', false);
end

function d = electrodeCountOf(out, entityId)
% the "number of electrodes" assertion about ENTITYID, [] when none
d = [];
for k = 1:numel(out.migrated)
    doc = out.migrated{k};
    if ~strcmp(did2.unittest.helpers.classKey(doc), 'assertion+count'); continue; end
    v = doc.get('variable');
    if strcmp(v.name, 'number of electrodes') && strcmp(depVal(doc, 'entity_id'), entityId)
        d = doc;
        return;
    end
end
end

function c = countValue(doc)
v = did2.unittest.helpers.valueCell(doc);
if iscell(v); v = v{1}; end
c = v(1).count;
end

function n = electrodeCountNote(out)
n = '';
notes = out.summary.migration_notes;
if isfield(notes, 'ntrode_electrode_count')
    n = strjoin(cellstr(notes.ntrode_electrode_count.distinct_details), ' || ');
end
end

function testNTrodeNumberOfElectrodesIsItsChannelCount(testCase)
out = runJ(nTrodeBatch('intan1:ai1-4', [], []));
d = electrodeCountOf(out, 'el_1');
assertNotEmpty(testCase, d, 'no "number of electrodes" assertion');
verifyEqual(testCase, countValue(d), 4);
verifyEqual(testCase, d.get('variable').node, 'EMPTY:0000408');
verifyEqual(testCase, electrodeCountNote(out), 'written from the epochprobemap channel list');
% the device itself still converts
verifyNotEmpty(testCase, firstOfClassJ(out.migrated, 'device'));
end

function testNTrodeChannelCountAgreesWithItsGeometry(testCase)
out = runJ(nTrodeBatch('intan1:ai1-2,7,9', 4, 4));
d = electrodeCountOf(out, 'el_1');
assertNotEmpty(testCase, d, 'no "number of electrodes" assertion');
verifyEqual(testCase, countValue(d), 4);
verifyTrue(testCase, contains(electrodeCountNote(out), 'equal to its geometry''s sites'), ...
    electrodeCountNote(out));
end

function testNTrodeWhoseChannelsAndSitesDisagreeIsCarried(testCase)
% carry-156: the channel list names 4 channels, the geometry 8 sites
for c = {{8, []}, {[], 8}, {4, 8}}
    [g, m] = c{1}{:};
    batch = nTrodeBatch('intan1:ai1-4', g, m);
    [carried, notes, out] = did2.unittest.helpers.carryNote(batch);
    verifyTrue(testCase, carried, 'the n-trode is carried as its untouched v1 source');
    verifyTrue(testCase, contains(notes, ['[carry-156] needs_mapping: n-trode: its ' ...
        'epochprobemap channel list names 4 channel(s)']), notes);
    verifyEmpty(testCase, electrodeCountOf(out, 'el_1'), 'a count was written for a carry');
end
end

function testNTrodeWithNoChannelListWritesNoCount(testCase)
% the v1 element holds no count; with no epochprobemap row of it in the batch
% none is written (nothing invented), and the note says why
out = runJ(nTrodeBatch('', 4, []));
verifyEmpty(testCase, electrodeCountOf(out, 'el_1'));
verifyEqual(testCase, electrodeCountNote(out), ...
    'not written: no epochprobemap row of it in the batch');
verifyNotEmpty(testCase, firstOfClassJ(out.migrated, 'device'), 'the device must still convert');
end

function testNTrodeChannelCountReadsEveryGroup(testCase)
% ndi.daq.daqsystemstring: groups ';'-separated, numbers or inclusive ranges
did2.convert.nTrodeElectrodeCounts('reset');
cleanup = onCleanup(@() did2.convert.nTrodeElectrodeCounts('reset')); %#ok<NASGU>
did2.convert.nTrodeElectrodeCounts('load', nTrodeBatch('intan1:ai27-28,45;di1-4', [], []));
info = did2.convert.nTrodeElectrodeCounts('get', 'el_1');
verifyEqual(testCase, info.rows, 1);
verifyEqual(testCase, info.channel_counts, 7);
did2.convert.nTrodeElectrodeCounts('reset');
did2.convert.nTrodeElectrodeCounts('load', nTrodeBatch('intan1:ai4-1', [], []));
info = did2.convert.nTrodeElectrodeCounts('get', 'el_1');
verifyEqual(testCase, info.unparsed, 1, 'a reversed range is not a count');
verifyEmpty(testCase, info.channel_counts);
end

% ============ treatment_transfer -> term_manipulation + relation =======

function v1 = babuTransferV1(id, timestamp)
% A did_v1 treatment_transfer as the Babu importer writes it
% (+setup/+conv/+babu/TreatmentCreator.m: clocktype 'dev_local_time',
% timestamp = seconds(hours(-TransferTime)), a NUMBER of seconds; the
% treatmentMaker sets recipient_id and donor_id).
v1 = struct();
v1.document_class = struct('class_name', 'treatment_transfer', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = [ ...
    struct('name', 'recipient_id', 'value', 'worm_1'), ...
    struct('name', 'donor_id',     'value', 'plate_1')];
v1.base = struct('id', id, 'session_id', 'sess_babu', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.treatment_transfer = struct('timestamp', timestamp, 'clocktype', 'dev_local_time', ...
    'entity_name', 'Caenorhabditis elegans', 'entity_ontologyNode', 'NCBITaxon:6239', ...
    'method_name', 'pick', 'method_ontologyNode', 'EMPTY:0000001');
end

function testATransferIsCarriedWholeAsV1(testCase)
% [treatment transfer stays v1] (Decided by Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): "a v1 `treatment_transfer` is carried whole
% as v1 with a needs-mapping register row, for the Babu reimport; the generic
% stage converts none". INVERTS the conversion tests that stood here
% (testTransferAnchoredAtItsTimestampOnTheSessionClock,
% testAGlobalClockTransferTimeIsInDays,
% testTransferWithNoTimestampIsDuringTheSession,
% testTreatmentTransferBecomesTermManipulationPlusProvenance) and
% testATransferWithNoClocktypeIsCarried, whose carry now has the one reason.
cases = {babuTransferV1('tt_ts', -72000), babuTransferV1('tt_glob', 739000.5), ...
    babuTransferV1('tt_nots', NaN), babuTransferV1('tt_noclk', -72000)};
cases{2}.treatment_transfer.clocktype = 'exp_global_time';
cases{4}.treatment_transfer.clocktype = '';
for k = 1:numel(cases)
    v1 = cases{k};
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+term'), 0);
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, '[carry-107] needs_mapping: '), d);
end
end

% ============ ontology_table_row -> carried whole as v1 (1 -> 1) =========

function otr = tableRow()
otr = struct();
otr.document_class = struct('class_name', 'ontologyTableRow', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
otr.depends_on = struct('name', {'subject_id'}, 'value', {'subj_001'});
otr.base = struct('id', 'otr_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
otr.ontologyTableRow = struct( ...
    'variableNames', 'BodyWeight,StartleAmplitude,TrialType,SubjectLocalIdentifier', ...
    'names', 'body weight,acoustic startle maximum amplitude,trial type,subject local identifier', ...
    'ontologyNodes', 'EMPTY:1,EMPTY:2,EMPTY:3,EMPTY:4', ...
    'data', struct('BodyWeight', 24.3, 'StartleAmplitude', 38, ...
        'TrialType', 'Startle 95 dB', 'SubjectLocalIdentifier', 'rat_1'));
end

function testAnOntologyTableRowWithASubjectIsCarriedNeedingAMapping(testCase)
% INVERTS testOntologyTableRowSplitsByShape, ...PreservesSourceIdOnFirstBody,
% ...NumericColumn, ...StringColumnIsTermObservation and ...AmplitudeIsIntensity:
% each column's direction and value kind was chosen from words in its label
% ("body weight" -> mass, an unrecognised number -> intensity, a string -> a
% term observation). Decided by Jess Haley, 2026-10-26 [one correct reading],
% [dataset audit batch 1 and 2] (4): the row is carried whole as v1, its note
% naming the v2 homes and what decides between them.
v1 = tableRow();
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), 'ontologyTableRow');
verifyEqual(testCase, out.migrated{1}.get('ontologyTableRow.data'), v1.ontologyTableRow.data);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-026] needs_mapping: assertion | observation | manipulation'), d);
verifyTableRowCarryNote(testCase, out);
end

% ===================== treatment -> manipulation leaves ================

function v1 = treatmentDoc(node, name, numeric, stringValue)
v1 = struct();
v1.document_class = struct('class_name', 'treatment', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'tr_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
t = struct('ontology_name', node, 'name', name);
if ~isempty(numeric); t.numeric_value = numeric; end
if nargin >= 4 && ~isempty(stringValue); t.string_value = stringValue; end
v1.treatment = t;
end

function testATreatmentRoutedByLabelWordsIsCarriedNeedingAMapping(testCase)
% INVERTS testTreatmentTemperatureIsTemperatureManipulation,
% testTreatmentProcedureIsTermManipulation and
% testUnlabelledTreatmentNumberOnATermManipulation: a treatment whose reading
% was chosen from words in its label ("cold" -> a temperature in degrees C,
% "craniotomy" -> a term manipulation) is carried whole as v1 with a
% `needs_mapping` note (Decided by Jess Haley, 2026-10-26 [one correct
% reading], [dataset audit batch 1 and 2] (4)).
cases = {treatmentDoc('', 'cold exposure', 4.0, ''), ...
    treatmentDoc('', 'craniotomy', [], ''), ...
    treatmentDoc('', 'craniotomy', 3, ''), ...
    treatmentDoc('NCIT:C1', 'drug injection', [], '')};
for k = 1:numel(cases)
    v1 = cases{k};
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), 'treatment');
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, '[carry-022] needs_mapping: manipulation'), d);
    verifyFalse(testCase, isfield(out.summary.migration_notes, 'treatment_number_unlabelled'));
end
end

function testVhlabDateRowsReachTheGenericFallback(testCase)
% Decided by Jess Haley, 2026-11-03 [treatment word list deleted] (did-schema
% did_v2_go_forward_class_audit.md): the label-word list that carried "date of
% birth" / "experiment time" rows under carry-032 is deleted; the rows vhlab's
% treatmentTable writes reach the generic fallback and are carried whole as v1
% under carry-022. INVERTED: they cited carry-032 ("not a manipulation").
cases = {treatmentDoc('EMPTY:Treatment: Date of birth', '', [], '2021-03-04'), ...
    treatmentDoc('EMPTY:Treatment: Non-survival experiment time', '', [], '2021-05-06'), ...
    treatmentDoc('', 'experiment time', [], 't00001')};
for k = 1:numel(cases)
    v1 = cases{k};
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, '[carry-022] needs_mapping: manipulation'), d);
    verifyFalse(testCase, contains(d, 'carry-032'), d);
end
end

function testATreatmentWhoseStringValueIsATermIsCarried(testCase)
% INVERTS testTreatmentSubstanceIsDoseManipulation, which drove a dose at a
% body site through a CURIE-shaped string_value. Code audit batch 1 (C4)
% (Jess Haley, 2026-11-26, under [one correct reading]): a CURIE-shaped
% `string_value` is not read as the treatment's location -- the term may be
% the site, what was given or a value -- so the treatment is carried whole as
% v1 with a `needs_mapping` note (no register row yet), and nothing is built:
% no dose, no formulation, no region part, no site observation.
cases = {treatmentDoc('CHEBI:5613', 'haloperidol', 2.5, 'uberon:0002436'), ...
    treatmentDoc('CHEBI:7035', 'muscimol', [], 'UBERON:0002436'), ...
    treatmentDoc('CHEBI:15377', 'water', [], 'NCBITaxon:562')};
for k = 1:numel(cases)
    v1 = cases{k};
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), 'treatment');
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, ['[carry-176] needs_mapping: its string_value ' ...
        v1.treatment.string_value ' is a term']), d);
    verifyEqual(testCase, count(d, '[carry-'), 1, d);  % cites carry-176 and no other row
    verifyFalse(testCase, isfield(out.summary.migration_notes, 'treatment_number_unlabelled'));
end
end

function testATermStatedNumberWithATermStringValueIsCarried(testCase)
% Code audit batch 1 (C4): a term that states its number's kind converts
% (testVhlabGratingTrainingHoursIsADurationOfTheTerm), but beside a
% CURIE-shaped string_value it is carried whole as v1 -- the branch used to
% drop that term, read as a site, from the manipulation it wrote.
v1 = treatmentDoc('EMPTY:0000199', ...
    'treatment: grating direction-of-motion visual stimulation', 6.5, 'UBERON:0002436');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-176] needs_mapping: its string_value UBERON:0002436 is a term'), d);
end

function testANonSubstanceTermStringValueKeepsItsRow(testCase)
% Control for C4: a treatment whose node is neither a ChEBI substance nor a
% term-stated kind (the Dab "Target Location" rows, node EMPTY:0000074) was
% already carried under carry-022; its note is unchanged.
v1 = treatmentDoc('EMPTY:0000074', ...
    'Optogenetic Tetanus Stimulation Target Location', [], 'UBERON:0001930');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-022] needs_mapping: manipulation'), d);
end

function testATreatmentWithNoLocationIsCarried(testCase)
% [one-reading quick answers] (Q1) (Jess Haley, 2026-10-26): a treatment with
% no recorded location is carried as v1 instead of becoming a dose with a NaN
% amount (it was "a dose with NaN ... listed as route unknown", 2026-10-21).
v1 = treatmentDoc('CHEBI:5613', 'haloperidol', 2.5, '');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-023] needs_mapping: manipulation (immersion | dose)'), d);
verifyEqual(testCase, routeUnknownCount(out, 'treatment'), 0);
end

function testVhlabGratingTrainingHoursIsADurationOfTheTerm(testCase)
% NDI origin/main +setup/+conv/+vhlab/treatmentTable.m row 1:
%   {'EMPTY:Treatment: Grating direction-of-motion visual stimulation', "", duration_hours}
% written by treatmentMaker.create_treatment_doc as ontologyName (the looked-up
% id, EMPTY:0000199) + name + numeric_value. The term's definition says the
% number is "provided in hours", so it is a duration (time) of that term, in
% hours (Jess Haley, 2026-10-21, "yes") -- not an amount, not quarantined.
out = runJ(treatmentDoc('EMPTY:0000199', ...
    'treatment: grating direction-of-motion visual stimulation', 6.5, ''));
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 2);   % manip + anchor
m = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(m), 'manipulation+time');
verifyEqual(testCase, did2.document.idOf(m), 'tr_01');
verifyEqual(testCase, m.get('variable').node, 'EMPTY:0000199');
t = did2.unittest.helpers.valueCell(m);
verifyEqual(testCase, t(1).source_numeric, 6.5);   % the new numeric shape
verifyEqual(testCase, t(1).seconds, 6.5 * 3600, 'AbsTol', 1e-9);
verifyEqual(testCase, t(1).source_unit.name, 'hour');
notes = out.summary.migration_notes;
verifyFalse(testCase, isfield(notes, 'treatment_number_unlabelled'));
verifyFalse(testCase, isfield(notes, 'route_unknown'));
end

function testTreatmentDrugAnchoredAtItsAdministrationOnset(testCase)
% Jess Haley, 2026-10-21 ("a"): a treatment is anchored at the recorded
% administration_onset_time, and at the session only when none is recorded.
% Babu writes the onset as a time of day (+babu/TreatmentCreator.m:70,
% string(..., 'hh:mm:ss')). (On a dose since 2026-10-26: Babu's heat pulse is
% carried as v1, testBabuHeatRowIsCarriedNeedingAMapping.)
v1 = treatmentDrugDoc('td_onset', ...
    sprintf('ontologyName,name,value,ontologyUnit,unitName\nNCIT:C227,alprazolam,0.25,SNOMED:396163008,mg/kg'), ...
    'UBERON:0001179', 'peritoneal cavity');
v1.treatment_drug.administration_onset_time = '10:32:00';
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
m = out.migrated{1};
% [durations and text offsets carried as v1 until their import]
% (carry-192, Jess Haley, 2026-12-02): on the time model's schema a
% time of day is not an ISO 8601 date or date-time, so the drug is
% carried whole as v1 until its dataset's import states the origin
verifyEqual(testCase, numel(out.passthrough), 1, 'a time of day: carried (carry-192)');
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-192] needs_mapping: the onset "10:32:00"'), d);
% an ISO-8601 UTC onset on a dose: the instant is normalised; the dose is
% about its site's region part ([region parts], [region part ids computed])
v1 = treatmentDrugDoc('td_onset_iso', ...
    sprintf('ontologyName,name,value,ontologyUnit,unitName\nNCIT:C227,alprazolam,0.25,SNOMED:396163008,mg/kg'), ...
    'UBERON:0001179', 'peritoneal cavity');
v1.treatment_drug.administration_onset_time = '2024-06-01T09:15:00Z';
out = viewedJ(testCase, runJ(v1));
verifyEmpty(testCase, out.quarantine);
d = out.migrated{1};
a = firstOfClassJ(out.migrated, 'absolute_time_reference');
verifyNotEmpty(testCase, a);
verifyEqual(testCase, a.get('absolute_time_reference.value.start.source_value'), '2024-06-01T09:15:00Z');
verifyNotEmpty(testCase, a.get('absolute_time_reference.value.start.utc'));
verifyEqual(testCase, depVal(d, 'time_reference_id'), did2.document.idOf(a));
site = regionKindJ(testCase, out.migrated, 'subj_007');
verifyEqual(testCase, did2.unittest.helpers.valueCell(site).node, 'UBERON:0001179');
end

function testTreatmentDrugWithNoOnsetIsAnchoredDuringTheSession(testCase)
% No administration_onset_time (the template blank []): "during the session".
v1 = treatmentDrugDoc('td_no_onset', ...
    sprintf('ontologyName,name,value,ontologyUnit,unitName\nNCIT:C227,alprazolam,0.25,SNOMED:396163008,mg/kg'), ...
    'UBERON:0001179', 'peritoneal cavity');
v1.treatment_drug.administration_onset_time = [];
out = viewedJ(testCase, runJ(v1));
verifyEmpty(testCase, out.quarantine);
d = out.migrated{1};
a = firstOfClassJ(out.migrated, 'relative_time_reference');
verifyNotEmpty(testCase, a);
verifyEqual(testCase, depVal(d, 'time_reference_id'), did2.document.idOf(a));
verifyEmpty(testCase, firstOfClassJ(out.migrated, 'absolute_time_reference'));
end

function testTreatmentTargetLocationIsCarried(testCase)
% INVERTS testTreatmentTargetLocationLabelIsKeptAsTheVariableName and
% testTreatmentTargetLocationIsAboutItsRegionPart. Code audit batch 1 (C4)
% (Jess Haley, 2026-11-26): the Dab "Target Location" idiom (a ChEBI
% substance whose string_value is the site CURIE) made a dose about the
% site's region part; the string_value is no longer read as the location, so
% the row is carried whole as v1, untouched, with or without the suffix.
for name = {'muscimol Target Location', 'muscimol'}
    v1 = treatmentDoc('CHEBI:7035', name{1}, [], 'uberon:0002436');
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+dose'), 0, name{1});
    verifyEqual(testCase, nLeafJ(out.migrated, 'observation+term'), 0, name{1});
    verifyEqual(testCase, out.migrated{1}.get('treatment.name'), name{1});
    verifyEqual(testCase, out.migrated{1}.get('treatment.string_value'), 'uberon:0002436');
end
end

% ===================== treatment_drug / virus_injection ================

function testTreatmentDrugBecomesDoseManipulation(testCase)
v1 = struct();
v1.document_class = struct('class_name', 'treatment_drug', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'td_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.treatment_drug = struct('mixture_table', 'CHEBI:5613,haloperidol,5', ...
    'location_ontologyNode', 'uberon:0002436', 'location_name', 'primary visual cortex');
out = runJ(v1);
% #88: dose + chemical + formulation + anchor + the region part (entity, kind
% assertion, part_of; [region part ids computed])
verifyEqual(testCase, numel(out.migrated), 7);
d = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(d), 'manipulation+dose');
% #88 dose chain: dose -> formulation_id -> formulation (ingredient entry carries
% the amount) -> ingredient_id -> chemical (the substance)
[f, c] = doseChainJ(out.migrated, d);
verifyEqual(testCase, did2.unittest.helpers.valueCell(c).substance.name, 'haloperidol');
verifyEqual(testCase, did2.unittest.helpers.valueCell(f).ingredients(1).concentration.source_numeric, 5);
% [canonical absent only as needs info] (Jess Haley, 2026-10-30): a number with
% no unit keeps its source_value, has no canonical, and the canonical is
% listed as a gap in the migration report
fs = f.toStruct();
assertNotEmpty(testCase, gapFieldsJ(fs), 'the missing canonical is not listed as a gap');
verifyEqual(testCase, gapFieldsJ(fs), ...
    {gapJ(fs, 'formulation.value.ingredients(1).concentration.canonical')});
verifyFalse(testCase, isfield(did2.document.blockOf(fs, 'base'), 'needs_info'), ...
    'the document no longer says what its source left out ([migration record])');
verifyEqual(testCase, d.get('variable').name, 'haloperidol');
% a body site (a brain area) -> a dose; the row gives no amount unit -> no
% value, listed as a gap (NaN until [canonical absent only as needs info])
verifyDoseNoAmountJ(testCase, d);
verifyEqual(testCase, routeUnknownCount(out, 'treatment_drug'), 0);
% the site node survives the universalRenames snake-casing (location_ontologyNode
% -> location_ontology_node), on the region part's kind assertion
site = regionKindJ(testCase, out.migrated, 'subj_007');
verifyEqual(testCase, did2.unittest.helpers.valueCell(site).node, regNode('uberon:0002436'));
end

function testAnIngredientWithNoAmountIsListedWithNoValue(testCase)
% [canonical absent only as needs info] (Decided by Jess Haley, 2026-10-30,
% did-schema V_eta_go_forward_class_audit.md): "an amount the source never
% states ... is left out (the ingredient is still listed) rather than written
% as `source_value` NaN (T14: missing is not a value)"; the document's
% migration report lists it as a gap. INVERTS jDoseBodies' NaN for an ingredient beside one
% that states an amount.
v1 = treatmentDrugDoc('td_partial', sprintf('CHEBI:5613,haloperidol,5\nCHEBI:7035,muscimol,'), ...
    'uberon:0002436', 'primary visual cortex');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
d = out.migrated{1};
assertEqual(testCase, did2.unittest.helpers.classKey(d), 'manipulation+dose');
f = doseChainJ(out.migrated, d);
fs = f.toStruct();
ing = did2.unittest.helpers.valueCell(fs).ingredients;
assertEqual(testCase, numel(ing), 2, 'both ingredients are listed');
verifyEqual(testCase, numel(dependencyIds(fs, 'ingredient_id')), 2);
verifyEqual(testCase, ing(1).concentration.source_numeric, 5);
verifyTrue(testCase, ~isfield(ing, 'concentration') || isempty(ing(2).concentration) ...
    || (isstruct(ing(2).concentration) && ~isfield(ing(2).concentration, 'source_numeric') ...
        && ~isfield(ing(2).concentration, 'source_value')), ...
    'the unstated amount is left out, not NaN');
[fields, reasons] = gapFieldsJ(fs);
verifyEqual(testCase, sort(fields), sort({ ...
    gapJ(fs, 'formulation.value.ingredients(1).concentration.canonical'), ...
    gapJ(fs, 'formulation.value.ingredients(2).concentration')}));
verifyTrue(testCase, all(~cellfun(@isempty, reasons)));
% the dose states no amount of its own either (the row's number is the
% ingredient's): no value, listed as a gap ('dose.value', jDoseValue; it was
% volume.liters = NaN with no note until then), so the report notes count 3
verifyDoseNoAmountJ(testCase, d);
n = out.summary.migration_notes;
assertTrue(testCase, isfield(n, 'gap'), 'the gaps are counted');
verifyEqual(testCase, n.gap.count, 3);
% and the call's migration report lists them, by document
r = out.migration_report;
verifyEqual(testCase, sum(strcmp({r.gaps.document_id}, did2.document.idOf(fs))), 2);
verifyEqual(testCase, sum(strcmp({r.gaps.document_id}, did2.document.idOf(d))), 1);
% the formulation validates as written
did2.schema.cache.shared().validateDocument(fs);
end

function testAFormulationWithNoAmountAtAllListsItAsAGap(testCase)
% INVERTS testAFormulationWithNoAmountAtAllKeepsItsNaNUntilTheValueRuleAllowsIt.
% [formulation amount needs info] (Decided by Jess Haley, 2026-10-31, did-schema
% did_v2_go_forward_class_audit.md; docs/V2_PLAN.md G67 (a)): "the value rule
% accepts a blank value that `needs_info` names" (since [migration record],
% 2026-11-01, the run's migration report lists it), so when NO ingredient
% states an amount the formulation lists its ingredient with no amount, lists
% it as a gap, and validates; the pre-decision NaN is gone.
v1 = treatmentDrugDoc('td_none', 'CHEBI:7035,muscimol,', 'uberon:0002436', 'primary visual cortex');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
f = doseChainJ(out.migrated, out.migrated{1});
verifyIngredientNoAmountJ(testCase, f, 1);
fs = f.toStruct();
did2.schema.cache.shared().validateDocument(fs);
end

function ids = dependencyIds(s, name)
ids = {};
for k = 1:numel(s.depends_on)
    if strcmp(char(s.depends_on(k).name), name)
        ids{end+1} = char(s.depends_on(k).document_id); %#ok<AGROW>
    end
end
end

function v1 = virusInjectionV1(id, adminDate)
% A did_v1 virus_injection in the shape NDI's writer makes it
% (+setup/+NDIMaker/treatmentMaker.m create_virus_injection_doc: every column
% set, virus_AdministrationDate as char, virus_AdministrationPND as double).
v1 = struct();
v1.document_class = struct('class_name', 'virus_injection', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', id, 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.virus_injection = struct('virus_OntologyName', 'addgene:26973', ...
    'virus_name', 'pAAV-hSyn-hChR2(H134R)-EYFP', ...
    'virusLocation_OntologyName', 'uberon:0002436', 'virusLocation_name', 'V1', ...
    'virus_AdministrationDate', adminDate, 'virus_AdministrationPND', 21, ...
    'dilution', 1000, 'diluent_OntologyName', '', 'diluent_name', '');
end

function testVirusInjectionAnchoredAtItsAdministrationDate(testCase)
% Jess Haley, 2026-10-21 ("a") [virus injection onset]: virus_AdministrationDate
% is the onset, so the dose is anchored there; it is about its site's region
% part ([region part ids computed]).
out = viewedJ(testCase, runJ(virusInjectionV1('vi_date', '2024-05-02')));
verifyEmpty(testCase, out.quarantine);
d = out.migrated{1};
a = firstOfClassJ(out.migrated, 'absolute_time_reference');
assertNotEmpty(testCase, a, 'no absolute time reference at the administration date');
verifyEqual(testCase, a.get('absolute_time_reference.value.start.source_value'), '2024-05-02');
verifyEqual(testCase, depVal(d, 'time_reference_id'), did2.document.idOf(a));
regionKindJ(testCase, out.migrated, 'subj_007');
% the age at injection stays about the subject, on the injection's anchor
age = firstOfClassJ(out.migrated, 'observation+time');
assertNotEmpty(testCase, age);
verifyEqual(testCase, depVal(age, 'entity_id'), 'subj_007');
verifyEqual(testCase, depVal(age, 'time_reference_id'), did2.document.idOf(a));
end

function testVirusInjectionWithNoAdministrationDateIsDuringTheSession(testCase)
% The date blank (the template's ""): "during the session", as before.
out = viewedJ(testCase, runJ(virusInjectionV1('vi_nodate', '')));
verifyEmpty(testCase, out.quarantine);
d = out.migrated{1};
verifyEmpty(testCase, firstOfClassJ(out.migrated, 'absolute_time_reference'));
a = firstOfClassJ(out.migrated, 'relative_time_reference');
assertNotEmpty(testCase, a);
verifyEqual(testCase, depVal(d, 'time_reference_id'), did2.document.idOf(a));
end

function testVirusInjectionAdministrationDateCamelCaseIsRead(testCase)
% Read as written too (a path that does not snake_case the block).
v1 = virusInjectionV1('vi_camel', '');
v1.virus_injection = rmfield(v1.virus_injection, 'virus_AdministrationDate');
v1.virus_injection.virusAdministrationDate = '2024-05-03';
out = viewedJ(testCase, runJ(v1));
a = firstOfClassJ(out.migrated, 'absolute_time_reference');
assertNotEmpty(testCase, a);
verifyEqual(testCase, a.get('absolute_time_reference.value.start.source_value'), '2024-05-03');
end

function testVirusInjectionBecomesDoseManipulation(testCase)
v1 = struct();
v1.document_class = struct('class_name', 'virus_injection', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'vi_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.virus_injection = struct('virus_OntologyName', 'addgene:26973', ...
    'virus_name', 'pAAV-hSyn-hChR2(H134R)-EYFP', 'dilution', 1000, ...
    'virusLocation_OntologyName', 'uberon:0002436', 'virusLocation_name', 'V1');
out = runJ(v1);
% #88: dose + chemical + formulation + anchor + the region part (entity, kind
% assertion, part_of; [region part ids computed])
verifyEqual(testCase, numel(out.migrated), 7);
d = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(d), 'manipulation+dose');
[f, c] = doseChainJ(out.migrated, d);
verifyEqual(testCase, did2.unittest.helpers.valueCell(c).substance.name, 'pAAV-hSyn-hChR2(H134R)-EYFP');
conc = did2.unittest.helpers.valueCell(f).ingredients(1).concentration;
verifyEqual(testCase, conc.source_numeric, 1000);
% [virus dilution needs info] (Decided by Jess Haley, 2026-10-31, did-schema
% did_v2_go_forward_class_audit.md; docs/V2_PLAN.md G71): a dilution is a
% source number with no unit, so no unit is written (the migrator's own label
% 'dilution' is gone), no canonical is computed, the canonical is listed as a
% gap of the formulation, and the document is not carried (carry-155)
verifyFalse(testCase, isfield(conc, 'source_unit') && isstruct(conc.source_unit) ...
    && ~isempty(conc.source_unit) && ~isempty(char(conc.source_unit.name)), ...
    'a dilution has no unit');
verifyFalse(testCase, isfield(conc, 'molar'), 'a dilution has no molar canonical');
fs = f.toStruct();
verifyTrue(testCase, any(strcmp(gapFieldsJ(fs), ...
    gapJ(fs, 'formulation.value.ingredients(1).concentration.canonical'))), ...
    'the dilution''s canonical is listed as a gap');
verifyFalse(testCase, isfield(out.summary, 'migration_notes') ...
    && isfield(out.summary.migration_notes, 'carried_as_v1'), 'not carried');
% [fixture terms F21-F26] F26 (Jess Haley, 2026-12-01): written RRID:Addgene_<n>
verifyEqual(testCase, d.get('variable').node, 'RRID:Addgene_26973');
% a body site makes a virus_injection a dose, with no value and a gap when its
% amount is unrecorded (its volume NaN until [canonical absent only as needs
% info]), its dilution staying on the formulation (Jess Haley, 2026-10-21
% [treatment-location], [virus-location])
verifyDoseNoAmountJ(testCase, d);
verifyEqual(testCase, routeUnknownCount(out, 'virus_injection'), 0);
% site node survives snake-casing (virusLocation_OntologyName -> virus_location_ontology_name),
% on the region part's kind assertion
site = regionKindJ(testCase, out.migrated, 'subj_007');
verifyEqual(testCase, did2.unittest.helpers.valueCell(site).node, regNode('uberon:0002436'));
end

function testTreatmentDrugInTheBathIsAnImmersion(testCase)
% Birren writes chronic CNO as a treatment_drug located in the bath
% (+birren/TreatmentCreator.m: location NCIm:C0179246 'bath', mixture_table by
% writetablechar, HEADER row first). "a bath location makes the treatment an
% immersion (a manipulation valued by its formulation through value_id)"
% (Jess Haley, 2026-10-21): no dose, no location observation (the bath is no
% site on the subject), and the Molar row stays the ingredient's concentration.
v1 = treatmentDrugDoc('td_bath', ...
    sprintf('ontologyName,name,value,ontologyUnit,unitName\nNCIm:C0212364,clozapine N-oxide,1e-05,OM:MolarVolumeUnit,Molar'), ...
    'NCIm:C0179246', 'bath');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
% manipulation + chemical + formulation + anchor
verifyEqual(testCase, numel(out.migrated), 4);
verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+formulation'), 1);
verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+dose'), 0);
verifyEqual(testCase, nLeafJ(out.migrated, 'observation+term'), 0);
m = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(m), 'manipulation+formulation');
verifyEqual(testCase, did2.document.idOf(m), 'td_bath');
verifyEmpty(testCase, depVal(m, 'formulation_id'));
formId = depVal(m, 'value_id');
verifyNotEmpty(testCase, formId, 'an immersion takes its value through value_id');
form = [];
for k = 1:numel(out.migrated)
    if strcmp(did2.document.idOf(out.migrated{k}), formId); form = out.migrated{k}; end
end
verifyNotEmpty(testCase, form);
if ~isempty(form)
    verifyEqual(testCase, form.get('document_class.class_name'), 'formulation');
    conc = did2.unittest.helpers.valueCell(form).ingredients(1).concentration;
    verifyEqual(testCase, conc.source_numeric, 1e-5, 'AbsTol', 1e-12);
    % [canonical absent only as needs info] (Jess Haley, 2026-10-30): the
    % unit table knows Molar (om:molar), so the canonical is filled.
    % INVERTED 2026-11-30: the source's term {OM:MolarVolumeUnit, Molar} was
    % kept as written; [treatment units corrected like baths] (Decided by
    % Jess Haley, 2026-11-30) writes it as om:molar "molar"
    % (did2.convert.bathTermCorrections 'unit')
    verifyTrue(testCase, isfield(conc, 'molar'), 'a Molar row gets its canonical molar');
    if isfield(conc, 'molar')
        verifyEqual(testCase, conc.molar, 1e-5, 'AbsTol', 1e-12);
    end
    verifyEqual(testCase, conc.source_unit.node, 'om:molar');
    verifyEqual(testCase, conc.source_unit.name, 'molar');
end
% the header row is not a chemical. UPDATED 2026-12-01: [clozapine N-oxide
% is CHEBI 169893] (Decided by Jess Haley, 2026-12-01, did-schema
% did_v2_go_forward_class_audit.md): Birren's NCIm:C0212364 is the registered
% CHEBI:169893 row's `equivalent`, so the writer corrects the node and
% writes the row's name, where the loaded registry holds that row (did-schema
% #430); with a registry that does not, v1's node and name as written
cno = 'clozapine N-oxide';
cnoNode = 'NCIm:C0212364';
ix = did2.schema.termIndex();
key = char(did2.schema.curieKey('CHEBI:169893'));
if isstruct(ix) && isfield(ix, 'present') && ix.present && isKey(ix.byNode, key)
    e = ix.byNode(key);
    cno = char(e.name);
    cnoNode = char(e.node);
end
verifyEqual(testCase, m.get('variable').name, cno);
verifyEqual(testCase, m.get('variable').node, cnoNode);
verifyEqual(testCase, routeUnknownCount(out, 'treatment_drug'), 0);
end

function testMolarConcentrationRowsGetTheirCanonical(testCase)
% The unit table's concentration rows (jSourceUnit: Molar, molar, M -> om:molar,
% factor 1). [canonical absent only as needs info] (Decided by Jess Haley,
% 2026-10-30): "every quantity holds exactly one canonical value"; carry-155 is
% resolved_by "a new row in the unit table". Each spelling, in an immersion
% (bath) and in a dose (a UBERON site), fills `molar`; the formulation names
% no gap for it and the document is not carried.
cases = {'OM:MolarVolumeUnit', 'Molar'; '', 'Molar'; '', 'molar'; '', 'M'; ...
    'om:molar', 'molar'};
locs = {'NCIm:C0179246', 'bath'; 'uberon:0002436', 'primary visual cortex'};
for c = 1:size(cases, 1)
    for L = 1:size(locs, 1)
        label = sprintf('%s/%s at %s', cases{c, 1}, cases{c, 2}, locs{L, 2});
        v1 = treatmentDrugDoc('td_molar', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
            'NCIm:C0212364,clozapine N-oxide,2.5e-06,%s,%s'], cases{c, 1}, cases{c, 2}), ...
            locs{L, 1}, locs{L, 2});
        out = runJ(v1);
        verifyEmpty(testCase, out.quarantine, label);
        verifyFalse(testCase, isfield(out.summary, 'migration_notes') ...
            && isfield(out.summary.migration_notes, 'carried_as_v1'), ...
            [label ': a known concentration unit does not carry']);
        form = firstOfClassJ(out.migrated, 'formulation');
        assertNotEmpty(testCase, form, label);
        conc = did2.unittest.helpers.valueCell(form).ingredients(1).concentration;
        verifyEqual(testCase, conc.source_numeric, 2.5e-6, 'AbsTol', 1e-15, label);
        verifyTrue(testCase, isfield(conc, 'molar'), [label ': molar filled']);
        if isfield(conc, 'molar')
            verifyEqual(testCase, conc.molar, 2.5e-6, 'AbsTol', 1e-15, label);
        end
        % CHANGED 2026-11-30: the term the row gives is read through the bath
        % unit table ([treatment units corrected like baths], Decided by Jess
        % Haley, 2026-11-30): OM:MolarVolumeUnit "Molar" is om:molar "molar";
        % every other case here is as registeredTerm gives it
        given = did2.convert.bathTermCorrections('unit', cases{c, 1}, cases{c, 2});
        verifyEqual(testCase, char(conc.source_unit.name), char(given.name), ...
            [label ': the source unit is the term the row gives']);
        % a term with no node is written with no `node` field ('' / 'M')
        writtenNode = '';
        if isfield(conc.source_unit, 'node'); writtenNode = char(conc.source_unit.node); end
        verifyEqual(testCase, writtenNode, char(given.node), [label ': the source unit node']);
        fs = form.toStruct();
        verifyFalse(testCase, any(contains(gapFieldsJ(fs), 'concentration')), ...
            [label ': no gap for a computed canonical']);
    end
end
end

function testPrefixedMolarConcentrationRowsGetTheirMolar(testCase)
% The unit table's millimolar, micromolar and nanomolar rows (jSourceUnit:
% mM, millimolar, Millimolar -> om:millimolar; uM, micromolar, Micromolar ->
% om:micromolar; nM, nanomolar, Nanomolar -> om:nanomolar). The three are
% registered ([common units are registered], Jess Haley, 2026-12-27,
% did-schema did_v2_go_forward_class_audit.md) with canonical unit om:molar,
% and the factor is the registry's ([units convert through the registry]).
% Each spelling, in an immersion (bath) and in a dose (a UBERON site), fills
% `molar` with the number times the factor; the formulation names no gap for
% it and the document is not carried ([canonical absent only as needs info];
% carry-155 is resolved_by "a new row in the unit table"). The micro-sign and
% mu spellings are in testMicroSignMolarConcentrationRowsGetTheirMolar.
% {ontologyUnit, unitName, number, molar}
cases = { ...
    '', 'mM', 125, 0.125; ...
    '', 'millimolar', 2.5, 0.0025; ...
    '', 'Millimolar', 2.5, 0.0025; ...
    'om:millimolar', 'millimolar', 2.5, 0.0025; ...
    '', 'uM', 10, 1e-5; ...
    '', 'micromolar', 3, 3e-6; ...
    '', 'Micromolar', 3, 3e-6; ...
    'om:micromolar', 'micromolar', 3, 3e-6; ...
    '', 'nM', 200, 2e-7; ...
    '', 'nanomolar', 200, 2e-7; ...
    '', 'Nanomolar', 200, 2e-7; ...
    'om:nanomolar', 'nanomolar', 200, 2e-7};
verifyPrefixedMolarRows(testCase, cases);
end

function testMicroSignMolarConcentrationRowsGetTheirMolar(testCase)
% As testPrefixedMolarConcentrationRowsGetTheirMolar, for micromolar written
% with the micro sign (char 181) and the Greek small mu (char 956). Kept
% apart because Octave, which runs these tests in session tooling, rejects
% char(181) as invalid UTF-8 in regexp (testRegisteredSourceUnitsCarryTheirNode);
% MATLAB reads both.
cases = { ...
    '', [char(181) 'M'], 10, 1e-5; ...
    '', [char(956) 'M'], 10, 1e-5};
verifyPrefixedMolarRows(testCase, cases);
end

function verifyPrefixedMolarRows(testCase, cases)
% CASES {ontologyUnit, unitName, number, molar}: each row as a clozapine
% N-oxide treatment_drug, in a bath and at a UBERON site
locs = {'NCIm:C0179246', 'bath'; 'uberon:0002436', 'primary visual cortex'};
for c = 1:size(cases, 1)
    for L = 1:size(locs, 1)
        label = sprintf('%s/%s at %s', cases{c, 1}, cases{c, 2}, locs{L, 2});
        v1 = treatmentDrugDoc('td_prefixed_molar', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
            'NCIm:C0212364,clozapine N-oxide,%s,%s,%s'], num2str(cases{c, 3}, 17), ...
            cases{c, 1}, cases{c, 2}), locs{L, 1}, locs{L, 2});
        out = runJ(v1);
        verifyEmpty(testCase, out.quarantine, label);
        verifyFalse(testCase, isfield(out.summary, 'migration_notes') ...
            && isfield(out.summary.migration_notes, 'carried_as_v1'), ...
            [label ': a known concentration unit does not carry']);
        form = firstOfClassJ(out.migrated, 'formulation');
        assertNotEmpty(testCase, form, label);
        conc = did2.unittest.helpers.valueCell(form).ingredients(1).concentration;
        verifyEqual(testCase, conc.source_numeric, cases{c, 3}, label);
        verifyTrue(testCase, isfield(conc, 'molar'), [label ': molar filled']);
        if isfield(conc, 'molar')
            verifyEqual(testCase, conc.molar, cases{c, 4}, 'RelTol', 1e-12, label);
        end
        % the source unit is the term the row gives, as in
        % testMolarConcentrationRowsGetTheirCanonical
        given = did2.convert.bathTermCorrections('unit', cases{c, 1}, cases{c, 2});
        verifyEqual(testCase, char(conc.source_unit.name), char(given.name), ...
            [label ': the source unit is the term the row gives']);
        writtenNode = '';
        if isfield(conc.source_unit, 'node'); writtenNode = char(conc.source_unit.node); end
        verifyEqual(testCase, writtenNode, char(given.node), [label ': the source unit node']);
        fs = form.toStruct();
        verifyFalse(testCase, any(contains(gapFieldsJ(fs), 'concentration')), ...
            [label ': no gap for a computed canonical']);
    end
end
end

function testPercentVolumePerVolumeFillsLitersPerLiter(testCase)
% [percent volume per volume converted] (Decided by Jess Haley, 2026-11-01,
% did-schema did_v2_go_forward_class_audit.md; docs/V2_PLAN.md G72): Babu's
% 'Percent Volume per Volume' (NCIT:C48571) is converted "x0.01 to
% concentration.liters_per_liter". The unit table names the row's slot, so
% `molar` is not written; the document is not carried and the formulation
% lists no gap for it.
locs = {'NCIm:C0179246', 'bath'; 'uberon:0002436', 'primary visual cortex'};
for L = 1:size(locs, 1)
    label = sprintf('10 %%v/v at %s', locs{L, 2});
    v1 = treatmentDrugDoc('td_pct_vv', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
        'CHEBI:15837,isoamylol,10,NCIT:C48571,Percent Volume per Volume']), ...
        locs{L, 1}, locs{L, 2});
    out = runJ(v1);
    verifyEmpty(testCase, out.quarantine, label);
    verifyFalse(testCase, isfield(out.summary, 'migration_notes') ...
        && isfield(out.summary.migration_notes, 'carried_as_v1'), ...
        [label ': a known concentration unit does not carry']);
    form = firstOfClassJ(out.migrated, 'formulation');
    assertNotEmpty(testCase, form, label);
    conc = did2.unittest.helpers.valueCell(form).ingredients(1).concentration;
    verifyEqual(testCase, conc.source_numeric, 10, label);
    verifyTrue(testCase, isfield(conc, 'liters_per_liter'), [label ': liters_per_liter filled']);
    if isfield(conc, 'liters_per_liter')
        verifyEqual(testCase, conc.liters_per_liter, 0.1, 'AbsTol', 1e-15, label);
    end
    verifyFalse(testCase, isfield(conc, 'molar') && ~isempty(conc.molar) && conc.molar ~= 0, ...
        [label ': no molar canonical']);
    verifyEqual(testCase, char(conc.source_unit.node), 'NCIT:C48571', label);
end
end

function testAnUnknownConcentrationUnitIsCarried(testCase)
% carry-155 ([canonical absent only as needs info], Decided by Jess Haley,
% 2026-10-30): "A unit spelling the migrator does not recognise is carried for
% mapping, not written without a canonical." pM is exact, but om:picomolar
% is not a registered term, so the unit table has no row for it yet; a row in
% pM (here in a bath) carries the document whole as v1. So does a mass
% concentration with no molar mass (mg/ml), in a dose.
% CHANGED 2026-12-31: the bath row was in mM until om:millimolar was
% registered ([common units are registered], Jess Haley, 2026-12-27) and the
% unit table gained its row (testPrefixedMolarConcentrationRowsGetTheirMolar);
% pM is the same case with a unit the registry still does not hold.
cases = {'', 'pM', 'NCIm:C0179246', 'bath'; ...
    '', 'mg/ml', 'uberon:0002436', 'primary visual cortex'};
for c = 1:size(cases, 1)
    v1 = treatmentDrugDoc('td_unknown_conc', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
        'NCIm:C0212364,clozapine N-oxide,10,%s,%s'], cases{c, 1}, cases{c, 2}), ...
        cases{c, 3}, cases{c, 4});
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    if isfield(out.summary, 'migration_notes') ...
            && isfield(out.summary.migration_notes, 'carried_as_v1')
        d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
        verifyTrue(testCase, startsWith(d, '[carry-155] needs_mapping:'), d);
        verifyTrue(testCase, contains(d, ['"' cases{c, 2} '"']), d);
    end
end
end

function testANonUberonLocationIsNotABodySiteAndCarries(testCase)
% [one-reading quick answers] (Q1) (Jess Haley, 2026-10-26): a treatment at a
% non-body location is carried as v1. The body-site test is UBERON ([region
% parts]; the UBERON decision, 2026-10-21 "b"): Hunsberger's
% SNOMED:783351009 "Intraperitoneal" and Babu's agar plate medium are not
% UBERON terms, so neither is placed as a dose.
for loc = {{'SNOMED:783351009', 'Intraperitoneal'}, {'MICRO:0000480', 'agar plate medium'}}
    v1 = treatmentDrugDoc('td_loc', ...
        sprintf('ontologyName,name,value,ontologyUnit,unitName\nNCIT:C227,alprazolam,0.25,SNOMED:396163008,mg/kg'), ...
        loc{1}{1}, loc{1}{2});
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, '[carry-028] needs_mapping: manipulation (dose | exposure | temperature)'), d);
end
end

function testTreatmentDrugIntraperitonealTakesTheSourcesAmount(testCase)
% (Located at UBERON:0001179 peritoneal cavity since 2026-10-26: the writer's
% SNOMED "Intraperitoneal" is not an UBERON term and carries,
% testANonUberonLocationIsNotABodySiteAndCarries.)
% Hunsberger writes alprazolam as a treatment_drug at Intraperitoneal
% (SNOMED:783351009) with a mixture row `0.25 mg/kg` (SNOMED:396163008)
% (+hunsberger/TreatmentCreator.m). A body site -> a dose "with the source's
% amount when it has one": the mg/kg row is the amount per body mass OF THE
% ALPRAZOLAM, not of the solution (Jess Haley, 2026-10-21 [dose per
% ingredient]): a `value.ingredients` entry with an `ingredient_id` edge to the
% alprazolam chemical, taken off the formulation's ingredient entry (it is not a
% concentration). The whole solution's injected volume is unrecorded: left
% out and listed as a gap since [canonical absent only as needs info]
% (Decided by Jess Haley, 2026-10-30; NaN until then).
v1 = treatmentDrugDoc('td_ip', ...
    sprintf('ontologyName,name,value,ontologyUnit,unitName\nNCIT:C227,alprazolam,0.25,SNOMED:396163008,mg/kg'), ...
    'UBERON:0001179', 'peritoneal cavity');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
% dose + chemical + formulation + anchor + the region part (entity, kind
% assertion, part_of; [region part ids computed])
verifyEqual(testCase, numel(out.migrated), 7);
d = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(d), 'manipulation+dose');
dv = did2.unittest.helpers.valueCell(d);
verifyDoseVolumeGapJ(testCase, d, dv);   % the solution's volume is unrecorded
assertEqual(testCase, numel(dv.ingredients), 1, 'one per-ingredient amount');
a = dv.ingredients(1).amount_per_body_mass;
verifyEqual(testCase, a.source_numeric, 0.25);
verifyEqual(testCase, a.grams_per_gram, 0.25e-6, 'AbsTol', 1e-15);
% registered as SNOMEDCT:396163008 ([fixture terms F21-F26] F25, Jess Haley,
% 2026-12-01), so written by the registry's node where the loaded registry
% holds it (as written, SNOMED:396163008, where it does not)
verifyEqual(testCase, a.source_unit.node, ...
    did2.convert.registeredTerm('SNOMED:396163008', '').node);
[f, c] = doseChainJ(out.migrated, d);
verifyEqual(testCase, did2.unittest.helpers.valueCell(c).substance.name, 'alprazolam');
verifyEqual(testCase, depVal(d, 'ingredient_id'), did2.document.idOf(c), ...
    'the ingredient_id edge names the alprazolam chemical');
% the per-body-mass amount is the dose's, not the ingredient's concentration:
% the formulation's entry states no amount and is listed as a gap
% ([formulation amount needs info], Jess Haley, 2026-10-31; NaN until then)
verifyIngredientNoAmountJ(testCase, f, 1);
site = regionKindJ(testCase, out.migrated, 'subj_007');
verifyEqual(testCase, did2.unittest.helpers.valueCell(site).node, 'UBERON:0001179');
verifyEqual(testCase, routeUnknownCount(out, 'treatment_drug'), 0);
end

function testSalinePerBodyMassIsAPlaceholderNotAnAmount(testCase)
% Hunsberger's control group is written `saline, 1 mg/kg` (EFO:0002677,
% +hunsberger/TreatmentCreator.m): the drug group's per-body-mass number copied
% onto a vehicle. It is the amount of NO active ingredient (Jess Haley,
% 2026-10-21 [dose per ingredient]), so it is not an ingredient amount and not
% a concentration, and the migration report carries `amount_placeholder`.
% INVERTED 2026-10-25: the dose used to be built with the placeholder written
% nowhere (volume NaN). [generic stage is lossless] (Jess Haley, audit item 6):
% the treatment is carried whole as v1, the placeholder still noted.
v1 = treatmentDrugDoc('td_saline', ...
    sprintf('ontologyName,name,value,ontologyUnit,unitName\nEFO:0002677,saline,1,SNOMED:396163008,mg/kg'), ...
    'UBERON:0001179', 'peritoneal cavity');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyEqual(testCase, out.migrated{1}.className(), 'treatment_drug');
notes = out.summary.migration_notes;
assertTrue(testCase, isfield(notes, 'amount_placeholder'), 'the placeholder was not reported');
verifyEqual(testCase, notes.amount_placeholder.count, 1);
verifyEqual(testCase, notes.amount_placeholder.ids, {'td_saline'});
verifyEqual(testCase, notes.amount_placeholder.details, {'saline: 1 mg/kg'});
verifyTrue(testCase, contains(notes.carried_as_v1.distinct_details{1}, ...
    'vehicle amount placeholder: saline: 1 mg/kg'));
end

function testEachAmountRowFillsItsOwnDoseSlot(testCase)
% Jess Haley, 2026-10-21 ("a"): when a treatment has more than one amount row,
% EACH amount goes in its matching dose slot -- not only when exactly one row
% exists. INVERTED for the refinement of the same day ("a"): a MASS row that
% NAMES a chemical is that chemical's, so the alprazolam 2 mg goes into its
% `value.ingredients` entry (with an `ingredient_id` edge to it), not the top
% level; the saline 0.5 mL (a volume) stays the top-level amount. Both are taken
% off the formulation's rows (they are amounts, not concentrations); nothing noted.
v1 = treatmentDrugDoc('td_two_kinds', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'NCIT:C227,alprazolam,2,UO:0000022,mg\n' ...
    'NCIT:C62467,saline,0.5,UO:0000098,mL']), ...
    'UBERON:0001179', 'peritoneal cavity');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
d = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(d), 'manipulation+dose');
v = did2.unittest.helpers.valueCell(d);
verifyFalse(testCase, isfield(v, 'mass') && isstruct(v.mass) && ~isempty(v.mass) ...
    && isfield(v.mass, 'grams') && ~isempty(v.mass.grams), ...
    'a mass row naming a chemical is not the top-level mass');
assertEqual(testCase, numel(v.ingredients), 1);
verifyEqual(testCase, v.ingredients(1).mass.grams, 2e-3, 'AbsTol', 1e-15);
verifyEqual(testCase, v.ingredients(1).mass.source_numeric, 2);
verifyEqual(testCase, v.volume.liters, 0.5e-3, 'AbsTol', 1e-15);
verifyEqual(testCase, v.volume.source_numeric, 0.5);
[f, c] = doseChainJ(out.migrated, d);
verifyEqual(testCase, depVal(d, 'ingredient_id'), did2.document.idOf(c), ...
    'the entry is paired with the alprazolam chemical');
ing = did2.unittest.helpers.valueCell(f).ingredients;
if iscell(ing); ing = [ing{:}]; end
verifyEqual(testCase, numel(ing), 2);
% an amount taken by the dose is not also an ingredient concentration: each
% entry states none ([formulation amount needs info], Jess Haley, 2026-10-31;
% NaN until then)
verifyIngredientNoAmountJ(testCase, f, 1);
verifyIngredientNoAmountJ(testCase, f, 2);
verifyFalse(testCase, isfield(out.summary.migration_notes, 'dose_amount_conflict'));
end

function testSubstanceAmountRowFillsSubstanceAmount(testCase)
% A row in a substance-amount unit (mmol) that names a chemical is that
% chemical's substance_amount: its `value.ingredients` entry (Jess Haley,
% 2026-10-21, "a"). INVERTED from the top-level substance_amount.
v1 = treatmentDrugDoc('td_mol', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'NCIT:C227,alprazolam,3,UO:0000040,mmol']), ...
    'UBERON:0001179', 'peritoneal cavity');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
v = did2.unittest.helpers.valueCell(out.migrated{1});
assertEqual(testCase, numel(v.ingredients), 1);
verifyEqual(testCase, v.ingredients(1).substance_amount.moles, 3e-3, 'AbsTol', 1e-15);
verifyEqual(testCase, v.ingredients(1).substance_amount.source_numeric, 3);
verifyDoseVolumeGapJ(testCase, out.migrated{1}, v);   % the whole formulation's amount is unrecorded
end

function testDoseIngredientsAreCheckedAgainstTheirFormulationInBatch(testCase)
% did-schema rule ingredient_in_formulation (Jess Haley, 2026-10-21 [dose per
% ingredient]) needs the formulation, so it runs as a BATCH census
% (did2.validate.doseIngredients -> did2.build.checkDoseIngredients) and counts.
v1 = treatmentDrugDoc('td_ing_chk', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'NCIT:C227,alprazolam,0.25,SNOMED:396163008,mg/kg']), ...
    'UBERON:0001179', 'peritoneal cavity');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
rep = did2.validate.doseIngredients(out.migrated);
verifyEqual(testCase, rep.docs_inspected, numel(out.migrated));
verifyEqual(testCase, rep.doses_inspected, 1);
verifyEqual(testCase, rep.doses_with_ingredients, 1);
verifyEqual(testCase, rep.doses_checked, 1);
verifyEqual(testCase, rep.violations, 0, 'the migrated dose names its own ingredient');
% the same batch with the dose pointing at something its formulation lacks
docs = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
dep = docs{1}.depends_on;
k = find(strcmp({dep.name}, 'ingredient_id'), 1);
if isfield(dep, 'value'); dep(k).value = 'not_an_ingredient'; end
if isfield(dep, 'document_id'); dep(k).document_id = 'not_an_ingredient'; end
docs{1}.depends_on = dep;
rep = did2.validate.doseIngredients(docs);
verifyEqual(testCase, rep.doses_checked, 1);
verifyEqual(testCase, rep.violations, 1, 'a foreign ingredient_id is counted');
verifyEqual(testCase, rep.violation_examples(1).id, 'td_ing_chk');
end

function testANamedDrugMassRowIsThatIngredientsMass(testCase)
% Jess Haley, 2026-10-21 ("a"): a mass row naming a drug -> that chemical's
% ingredient entry `.mass`, with an `ingredient_id` edge to its chemical; a
% per-body-mass row on the same chemical merges into the SAME entry.
v1 = treatmentDrugDoc('td_named_mass', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'NCIT:C227,alprazolam,0.5,UO:0000022,mg']), ...
    'UBERON:0001179', 'peritoneal cavity');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
d = out.migrated{1};
v = did2.unittest.helpers.valueCell(d);
assertEqual(testCase, numel(v.ingredients), 1);
verifyEqual(testCase, v.ingredients(1).mass.grams, 0.5e-3, 'AbsTol', 1e-15);
[~, c] = doseChainJ(out.migrated, d);
verifyEqual(testCase, did2.unittest.helpers.valueCell(c).substance.name, 'alprazolam');
verifyEqual(testCase, depVal(d, 'ingredient_id'), did2.document.idOf(c));
verifyDoseVolumeGapJ(testCase, d, v);
end

function testTwoDisagreeingRowsOfOneKindAreCarriedWholeAsV1(testCase)
% Two volume rows that disagree. INVERTED 2026-10-25 (was
% testTwoDisagreeingRowsOfOneKindKeepTheFirstAndReportTheRest: the dose kept
% the first and the second was written nowhere). [generic stage is lossless]
% (Jess Haley): the treatment is carried whole as v1; the disagreement is still
% reported (`dose_amount_conflict`).
v1 = treatmentDrugDoc('td_two_vols', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'NCIT:C227,alprazolam,1,UO:0000098,mL\n' ...
    'NCIT:C62467,saline,2,UO:0000098,mL']), ...
    'UBERON:0001179', 'peritoneal cavity');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
notes = out.summary.migration_notes;
assertTrue(testCase, isfield(notes, 'dose_amount_conflict'), 'the disagreement was not reported');
n = notes.dose_amount_conflict;
verifyEqual(testCase, n.count, 1);
verifyEqual(testCase, n.ids, {'td_two_vols'});
verifyEqual(testCase, n.by_class.treatment_drug, 1);
verifyEqual(testCase, n.details, {'volume: kept 1 mL, not 2 mL'});
end

function testTwoAgreeingRowsOfOneKindAreNotAConflict(testCase)
% The same amount twice (1 mL and 1000 uL) is one amount: kept once, no note.
v1 = treatmentDrugDoc('td_same_vols', sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
    'NCIT:C227,alprazolam,1,UO:0000098,mL\n' ...
    'NCIT:C62467,saline,1000,UO:0000101,uL']), ...
    'UBERON:0001179', 'peritoneal cavity');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
v = did2.unittest.helpers.valueCell(out.migrated{1});
verifyEqual(testCase, v.volume.source_numeric, 1);
verifyFalse(testCase, isfield(out.summary.migration_notes, 'dose_amount_conflict'));
end

function testAStatedUnitWithNoAmountIsAGapWithItsUnit(testCase)
% Decided by Jess Haley, 2026-11-03 [stated unit with no amount is a gap]
% (did-schema did_v2_go_forward_class_audit.md): a treatment that states the
% unit of an amount but no number is written with the amount left out, not as
% NaN with the unit, and the migration report lists the gap with the unit in
% its reason. INVERTS testAStatedAmountKindWithNoNumberPutsTheNaNInThatKind
% ([unknown-amount-slot], [blank per-body-mass on the ingredient],
% 2026-10-21: a NaN ingredient amount_per_body_mass, or NaN in the stated
% kind's quantity).
cases = { ...
    'mg/kg, a chemical', sprintf('ontologyName,name,value,ontologyUnit,unitName\nNCIT:C227,alprazolam,,SNOMED:396163008,mg/kg'), ...
        'dose.value.amount_per_body_mass', 'amount not stated; unit mg/kg (alprazolam)'; ...
    'mL of a named substance', sprintf('ontologyName,name,value,ontologyUnit,unitName\nNCIT:C62467,saline,,UO:0000098,mL'), ...
        'dose.value.volume', 'amount not stated; unit mL (saline)'};
for k = 1:size(cases, 1)
    [label, table, field, reason] = cases{k, :};
    v1 = treatmentDrugDoc(sprintf('td_kind%d', k), table, 'UBERON:0001179', 'peritoneal cavity');
    out = runJ(v1);
    verifyEmpty(testCase, out.quarantine, label);
    d = firstOfClassJ(out.migrated, 'manipulation+dose');
    assertNotEmpty(testCase, d, [label ': no dose']);
    ds = d.toStruct();
    txt = jsonencode(ds);
    verifyFalse(testCase, contains(txt, 'NaN') || contains(txt, 'null'), ...
        [label ': an amount was written: ' txt]);
    dv = did2.unittest.helpers.valueCell(ds);
    verifyTrue(testCase, isempty(dv) ...
        || ~isfield(dv, 'ingredients') || isempty(dv.ingredients), ...
        [label ': an ingredient entry with no amount']);
    [fields, reasons] = gapFieldsJ(ds);
    hit = find(strcmp(fields, gapJ(ds, field)), 1);
    assertNotEmpty(testCase, hit, sprintf('%s: gaps %s', label, strjoin(fields, ', ')));
    verifyEqual(testCase, reasons{hit}, reason, label);
end
end

function testTreatmentDrugWithNoLocationIsCarried(testCase)
% INVERTS testTreatmentDrugWithNoLocationIsRouteUnknown: [one-reading quick
% answers] (Q1) (Jess Haley, 2026-10-26) -- no location, carried as v1.
v1 = treatmentDrugDoc('td_none', 'CHEBI:5613,haloperidol,5', '', '');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyTrue(testCase, startsWith(out.summary.migration_notes.carried_as_v1.distinct_details{1}, ...
    '[carry-027] needs_mapping:'));
verifyEqual(testCase, routeUnknownCount(out, 'treatment_drug'), 0);
end

function testVirusInjectionAtTheBathIsAnImmersion(testCase)
% INVERTED from testVirusInjectionAtTheBathIsStillADose. Birren records AAV
% DREADDs for cell cultures as virus_injection located in the bath
% (+birren/TreatmentCreator.m, createSayaTreatments.m), with dilution 0, the
% template blank. "virus_injection follows the same location rule as the other
% treatments: a bath location makes it an immersion (a manipulation of the
% subject valued by the virus formulation through value_id, no location
% observation) ... A dilution of 0 is treated as not recorded (NaN), not as a
% measured 0." (Jess Haley, 2026-10-21 [virus-location])
v1 = struct();
v1.document_class = struct('class_name', 'virus_injection', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'vi_bath', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.virus_injection = struct('virus_OntologyName', 'addgene:50474', ...
    'virus_name', 'AAV9-hSyn-hM3D(Gq)-mCherry', 'dilution', 0, ...
    'virusLocation_OntologyName', 'NCIm:C0179246', 'virusLocation_name', 'bath', ...
    'diluent_OntologyName', 'NCIm:C0043047', 'diluent_name', 'Water');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
% manipulation + virus chemical + diluent chemical + formulation + anchor
verifyEqual(testCase, numel(out.migrated), 5);
verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+formulation'), 1);
verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+dose'), 0);
verifyEqual(testCase, nLeafJ(out.migrated, 'observation+term'), 0);
m = out.migrated{1};
verifyEqual(testCase, did2.document.idOf(m), 'vi_bath');
% [fixture terms F21-F26] F26 (Jess Haley, 2026-12-01): written RRID:Addgene_<n>
verifyEqual(testCase, m.get('variable').node, 'RRID:Addgene_50474');
formId = depVal(m, 'value_id');
verifyNotEmpty(testCase, formId, 'an immersion takes its value through value_id');
verifyEmpty(testCase, depVal(m, 'formulation_id'));
form = [];
for k = 1:numel(out.migrated)
    if strcmp(did2.document.idOf(out.migrated{k}), formId); form = out.migrated{k}; end
end
verifyNotEmpty(testCase, form);
if ~isempty(form)
    % dilution 0 is not recorded, and the diluent states no amount: no
    % ingredient states one, so each entry has no amount and is listed as a
    % gap; the blank value is accepted ([formulation amount needs info],
    % Decided by Jess Haley, 2026-10-31; docs/V2_PLAN.md G67 (a)), not NaN
    ing = did2.unittest.helpers.valueCell(form).ingredients;
    if iscell(ing); ing = [ing{:}]; end
    verifyEqual(testCase, numel(ing), 2, 'the virus and the diluent are listed');
    verifyFalse(testCase, isfield(ing, 'concentration') ...
        && any(arrayfun(@(e) ~isempty(e.concentration), ing)), ...
        'a dilution of 0 is no amount, not NaN and not a measured 0');
    fs = form.toStruct();
    named = gapFieldsJ(fs);
    verifyTrue(testCase, any(strcmp(named, gapJ(fs, 'formulation.value.ingredients(1).concentration'))), ...
        'the virus''s missing amount is listed as a gap');
    verifyTrue(testCase, any(strcmp(named, gapJ(fs, 'formulation.value.ingredients(2).concentration'))), ...
        'the diluent''s missing amount is listed as a gap');
end
verifyEqual(testCase, routeUnknownCount(out, 'virus_injection'), 0);
end

function testVirusInjectionWithNoLocationIsCarried(testCase)
% INVERTS testVirusInjectionWithNoLocationIsRouteUnknown: [one-reading quick
% answers] (Q1) (Jess Haley, 2026-10-26) -- no location, carried as v1.
v1 = struct();
v1.document_class = struct('class_name', 'virus_injection', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'vi_none', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.virus_injection = struct('virus_OntologyName', 'addgene:26973', ...
    'virus_name', 'pAAV-hSyn-hChR2(H134R)-EYFP', 'dilution', 1000);
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyEqual(testCase, routeUnknownCount(out, 'virus_injection'), 0);
end

function testBabuAgarMediumIsCarriedNeedingAMapping(testCase)
% INVERTS testBabuAgarMediumIsAnExposure: the Babu media routing left the
% generic stage (Decided by Jess Haley, 2026-10-26 [dataset audit batch 1 and
% 2] (2), superseding [babu-media] there; [one correct reading]: "a medium the
% worms live on written as a dose" is never written). A treatment_drug at agar
% plate medium is carried whole as v1, its note naming the v2 homes.
v1 = treatmentDrugDoc('td_agar', ...
    sprintf('ontologyName,name,value,ontologyUnit,unitName\nCHEBI:82021,imazapyr,0.08,OM:MolarVolumeUnit,Molar'), ...
    'MICRO:0000480', 'agar plate medium');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-028] needs_mapping: manipulation (dose | exposure | temperature)'), d);
verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+dose'), 0);
verifyEqual(testCase, routeUnknownCount(out, 'treatment_drug'), 0);
end

function testBabuAmbientAirIsCarriedNeedingAMapping(testCase)
% INVERTS testBabuAmbientAirIsAnExposure (same decision): Babu's odour training
% rows, located in ambient air (XCO:0000918), are carried whole as v1.
v1 = treatmentDrugDoc('td_air', ...
    sprintf(['ontologyName,name,value,ontologyUnit,unitName\n' ...
             'CHEBI:16583,"butane-2,3-dione",1,NCIT:C48571,Percent Volume per Volume\n' ...
             'CHEBI:16236,ethanol,99,NCIT:C48571,Percent Volume per Volume']), ...
    'XCO:0000918', 'ambient air');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-028] needs_mapping:'), d);
end

function testBabuHeatRowIsCarriedNeedingAMapping(testCase)
% INVERTS testBabuHeatRowIsATemperatureManipulation (same decision): Babu's
% heat pulse (one mixture row OM:Heat, 37 Degree Celsius) is carried whole as
% v1, its note naming a temperature manipulation as a v2 home.
v1 = treatmentDrugDoc('td_heat', ...
    sprintf('ontologyName,name,value,ontologyUnit,unitName\nOM:Heat,heat,37,NCIT:C42559,Degree Celsius'), ...
    'MICRO:0000480', 'agar plate medium');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-028] needs_mapping: manipulation (dose | exposure | temperature)'), d);
verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+temperature'), 0);
end

function v1 = treatmentDrugDoc(id, mixtureTable, locNode, locName)
v1 = struct();
v1.document_class = struct('class_name', 'treatment_drug', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', id, 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.treatment_drug = struct('mixture_table', mixtureTable, ...
    'location_ontologyNode', locNode, 'location_name', locName);
end

function n = routeUnknownCount(out, className)
% did2.convert.reportNote's `route_unknown` count for one source class.
n = 0;
if ~isfield(out.summary, 'migration_notes'); n = -1; return; end
notes = out.summary.migration_notes;
if isfield(notes, 'route_unknown') && isfield(notes.route_unknown.by_class, className)
    n = notes.route_unknown.by_class.(className);
end
end

% ===================== probe_location / ontology_label =================

function testProbeLocationBecomesTermObservation(testCase)
v1 = struct();
v1.document_class = struct('class_name', 'probe_location', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_42'});
v1.base = struct('id', 'pl_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.probe_location = struct('ontology_name', 'uberon:0002436', 'name', 'primary visual cortex');
out = runJ(v1);
verifyEqual(testCase, numel(out.migrated), 2);   % obs + anchor
o = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(o), 'observation+term');
verifyEqual(testCase, did2.unittest.helpers.valueCell(o).node, regNode('uberon:0002436'));
% variable "anatomical location" is NCIT:C13717 "Anatomic Site" (Jess Haley,
% 2026-10-21 [anatomy variable terms])
verifyEqual(testCase, o.get('variable').node, 'NCIT:C13717');
verifyEqual(testCase, o.get('variable').name, 'Anatomic Site');
% the probe is the subject (device-as-subject, D2)
verifyEqual(testCase, depVal(o, 'entity_id'), 'probe_42');
end

function v1 = ontologyLabelBody()
% Fixture built from the NDI TEMPLATE (ndi_common/database_documents/data/
% ontologyLabel.json), not from our schema. ONE property field, ONE dependency.
v1 = struct();
v1.document_class = struct('class_name', 'ontologyLabel', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'document_id'}, 'value', {'imstack_9'});
v1.base = struct('id', 'ol_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
% ontologyNode, snake_cased by universalRenames
v1.ontologyLabel = struct('ontologyNode', 'uberon:3373');
end

function testOntologyLabelDefersToSecondPass(testCase)
% The label value was never the problem -- the REFERENT was. The real class has
% one dependency, `document_id`, pointing at the document being labelled (an
% image stack, typically), and the old migrator asked for element_id/subject_id/
% probe_id instead. jStartInteraction ASSIGNS depends_on rather than extending
% it, so every real document came out with an EMPTY subject_id and the
% document_id edge DISCARDED: the term survived, what it was about did not.
% Reaching the subject means following document_id through the migrated-id
% graph, so the document is carried through intact for the second pass.
out = did2.convert.migrators_j.ontology_label(ontologyLabelBody());
verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'ontologyLabel');
verifyEqual(testCase, out{1}.ontologyLabel.ontologyNode, 'uberon:3373');
% the link to the labelled document is kept, and no husk observation is minted
verifyEqual(testCase, depValue(out{1}, 'document_id'), 'imstack_9');
verifyFalse(testCase, isfield(out{1}, 'subject_statement'));
end

function testOntologyLabelKeepsExactlyTheOneRealEdge(testCase)
% THE OTHER HALF OF THE OLD BUG, asserted directly rather than by proxy.
%
% `testOntologyLabelDefersToSecondPass` above checks that `document_id` is
% PRESENT. That alone does not catch the regression that actually happened: the
% pre-fix body ASSIGNED `body.depends_on = jCarrySubject(...)`
% (+migrators_j/private/jStartInteraction.m:38), which both discarded
% `document_id` AND minted a `subject_id` entry whose value was '' -- because
% none of the {element_id, subject_id, probe_id} it looked for exists on this
% class (+migrators_j/private/jCarrySubject.m, last line:
% `deps = struct('name','subject_id','value',subjectVal)`).
%
% So the property is not "document_id is there", it is "the edge set is EXACTLY
% the one edge the source had". An invented empty edge is invisible to
% did2.validate.references (:90 skips empty edges) and, on this class, invisible
% to did2.validate.silentLoss too -- the V_eta tombstone declares
% `mustBeNonEmpty: false` on document_id, and silentLoss.m:930-961 only counts
% edges declared mustBeNonEmpty. Nothing but this assertion is watching.
out = did2.convert.migrators_j.ontology_label(ontologyLabelBody());
verifyEqual(testCase, numel(out{1}.depends_on), 1, ...
    'ontology_label must carry exactly the one edge the source had');
verifyEqual(testCase, out{1}.depends_on(1).name, 'document_id');
verifyEqual(testCase, depValue(out{1}, 'subject_id'), '', ...
    'no subject_id edge may be minted: the referent is not a subject');
end

function testOntologyLabelDocumentIdSurvivesTheWholePipeline(testCase)
% THE GAP THIS TEST EXISTS TO CLOSE. Every ontology_label assertion above calls
% the migrator DIRECTLY, so none of them touches the one function in the
% pipeline that rewrites `depends_on`: universalRenames' renameDependsOnEntries
% (universalRenames.m:369+), which converts v1's {name, value} to
% {name, document_id}. If that step ever dropped the entry, renamed it, or lost
% the `name`, every direct-call test would still pass and the loss would be
% silent -- +did2/+schema/cache.m accepts depends_on wholesale and never checks
% that a SOURCE edge survived, which is why a dropped edge is invisible in a way
% an invented one is not.
%
% This runs the real V_eta route (did2.convert.v1_to_v2 -> universalRenames ->
% +migrators_j.ontology_label) and reads the edge off the converted document.
%
% MUTATION MATRIX (transcription harness, NOT MATLAB -- 3 transcribed code
% paths, 3 tests, 14 assertions, 6 mutations = 1 control + 5 breaks). Each row
% is a mutation; each column a test. The point is the two columns of PASS:
%
%   mutation                     defers  keepsOneEdge  survivesPipeline
%   none (control)                PASS      PASS            PASS
%   restore jStartInteraction     FAIL      FAIL            FAIL   <- historical
%   rename the edge subject_id    FAIL      FAIL            FAIL
%   renameDependsOn drops entry   PASS      PASS            FAIL   <- only here
%   renameDependsOn loses `name`  PASS      PASS            FAIL   <- only here
%   extend with empty subject_id  PASS      FAIL            FAIL   <- near-miss
%
% The two universalRenames mutations are caught by NOTHING except this test,
% which is the whole reason it exists.
out = runJ(ontologyLabelBody());
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 1);
doc = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(doc), 'ontologyLabel');
% the load-bearing assertion: the referent id, after the rename step
verifyEqual(testCase, depVal(doc, 'document_id'), 'imstack_9', ...
    'the document_id edge must survive universalRenames + the migrator');
verifyEqual(testCase, numel(did2.unittest.helpers.dropSessionEdge(doc.get('depends_on'))), 1);
% and the passthrough is counted as one -- a DELIBERATE one, per class, so an
% accidental fall-through to a fallback would show up here as well
verifyEqual(testCase, out.summary.unconverted_by_class.ontologyLabel, 1);
end

function testOntologyLabelRejectsInventedShape(testCase)
% ontology_name/label_id/label came from the false provenance line in the
% v2 conversion doc (since corrected). None exists on the real class.
v1 = ontologyLabelBody();
v1.ontologyLabel = struct('ontology_name', 'Allen CCF v3', 'label_id', 12345, ...
    'label', 'primary visual cortex');
verifyError(testCase, @() did2.convert.migrators_j.ontology_label(v1), ...
    'did2:convert:ontologyLabelInventedShape');
end

% ===================== image_stack -> body-backed observation ==========

function testDidV1ImageMigratesSoTheNameCollisionCannotBite(testCase)
% A did_v1 `image` with a subject folds exactly as image_stack does. UPDATED for
% did-schema #88: the fold emits an intensity_observation (variable 'image
% intensity', value.data_type from the parameters block, value.data_body true)
% whose pixels live on a sampled_body; the v1 `image` name is now the
% deprecated tombstone (#73 item 51), so a fold never re-uses it.
v1 = struct();
v1.document_class = struct('class_name', 'image', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'image_stack_parameters'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
% 2026-10-26: the collection edge is empty (the template's own placeholder): an
% image that names a collection is carried whole as v1 ([image file details
% placed]; testDidV1ImageInACollectionIsCarriedAsV1)
v1.depends_on = [ struct('name', 'subject_id', 'value', 'subj_007'), ...
                  struct('name', 'imageCollection_id', 'value', '')];
v1.base = struct('id', 'img_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
% (no label: a label is the observation's notes since 2026-10-29,
% testDidV1ImageLabelIsTheObservationsNotes)
v1.image = struct('label', '', 'format', 'tiff', ...
    'compression', 'lzw');
v1.image_stack_parameters = struct('data_type', 'uint8', ...
    'dimension_order', 'YXC', 'dimension_size', [1024 1024 3], ...
    'dimension_scale', [0.25 0.25 1], 'clocktype', 'no_time', 'timestamp', 0);

out = runJ(v1);
verifyEqual(testCase, numel(out.migrated), 3);   % observation + sampled_body + anchor
obs = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(obs), 'observation+intensity');
verifyEqual(testCase, did2.document.idOf(obs), 'img_01');     % id PRESERVED
verifyEqual(testCase, depVal(obs, 'entity_id'), 'subj_007');
verifyTrue(testCase, did2.unittest.helpers.valueIsExternal(obs));
% dtype comes from the parameters block, never guessed from the pixels
verifyEqual(testCase, obs.get('data_type'), 'uint8');
names = cellfun(@(d) did2.unittest.helpers.classKey(d), out.migrated, ...
    'UniformOutput', false);
verifyFalse(testCase, any(strcmp(names, 'image')));
% [image file details placed] (Jess Haley, 2026-10-26): the file's format and
% compression are the body's (they were dropped as "deferred")
body = out.migrated{strcmp(names, 'sampled_body')};
fmt = body.get('format');
% [migrator writes the registry spelling] (Jess Haley, 2026-10-26): 'tiff' is
% the registry's TIFF, EDAM:format_3591 (its media type on a char-format schema)
if isstruct(fmt)
    verifyEqual(testCase, char(fmt.node), 'EDAM:format_3591');
    verifyEqual(testCase, char(fmt.name), 'TIFF');
else
    verifyEqual(testCase, char(fmt), 'image/tiff');
end
% either shape ([compression block and empty levels]): did2.build.compressionCodec
verifyEqual(testCase, did2.build.compressionCodec(body.get('compression')), 'lzw');
end


function testDidV1ImageLabelIsTheObservationsNotes(testCase)
% INVERTED 2026-10-29 from testDidV1ImageWithALabelIsCarriedAsV1, which pinned
% the carry of an image that states a label (a carry row retired 2026-11-06,
% Jess Haley, did-schema did_v2_go_forward_class_audit.md). [image label goes to
% the observation's notes] (Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md; supersedes [image label goes to notes]):
% "a non-empty v1 `image.label` is written to the image observation's `notes`;
% `data_body` gains no field". The image converts, its label on the
% observation's statement notes as v1 wrote it, and nothing is carried.
v1 = struct();
v1.document_class = struct('class_name', 'image', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'image_stack_parameters'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'img_05', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.image = struct('label', 'a histology section', 'format', 'tiff', 'compression', '');
v1.image_stack_parameters = struct('data_type', 'uint8', ...
    'dimension_order', 'YX', 'dimension_size', [8 8], ...
    'dimension_scale', [1 1], 'clocktype', 'no_time', 'timestamp', 0);
out = runJ(v1);
verifyEqual(testCase, out.summary.quarantine_count, 0);
verifyEmpty(testCase, out.passthrough, 'the image converts; it is not carried');
verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
    'a label no longer carries the image');
verifyEqual(testCase, numel(out.migrated), 3);   % observation + sampled_body + anchor
names = cellfun(@(d) did2.unittest.helpers.classKey(d), out.migrated, ...
    'UniformOutput', false);
obs = out.migrated{strcmp(names, 'observation+intensity')};
verifyEqual(testCase, did2.document.idOf(obs), 'img_05');
verifyEqual(testCase, obs.get('notes'), 'a histology section');
% `data_body` gains no field: the body holds no copy of the label
body = out.migrated{strcmp(names, 'sampled_body')};
verifyFalse(testCase, contains(jsonencode(body.toStruct()), 'a histology section'), ...
    'the label is written to the observation only');
end

function testDidV1ImageWithNoLabelHasEmptyNotes(testCase)
% [image label goes to the observation's notes] (Jess Haley, 2026-10-29): only
% a NON-EMPTY label is written; the template's empty placeholder leaves the
% notes empty.
v1 = struct();
v1.document_class = struct('class_name', 'image', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'image_stack_parameters'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'img_06', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.image = struct('label', '', 'format', 'tiff', 'compression', '');
v1.image_stack_parameters = struct('data_type', 'uint8', ...
    'dimension_order', 'YX', 'dimension_size', [8 8], ...
    'dimension_scale', [1 1], 'clocktype', 'no_time', 'timestamp', 0);
out = runJ(v1);
verifyEqual(testCase, out.summary.quarantine_count, 0);
names = cellfun(@(d) did2.unittest.helpers.classKey(d), out.migrated, ...
    'UniformOutput', false);
obs = out.migrated{strcmp(names, 'observation+intensity')};
% An empty field is left out of the document, so "no notes" is the field
% being absent, or present and empty.
stmt = did2.document.blockOf(obs.documentProperties, 'statement');
verifyTrue(testCase, ~isfield(stmt, 'notes') || isempty(stmt.notes), ...
    'an image with no label writes no notes');
end

function testDidV1ImageInACollectionIsCarriedAsV1(testCase)
% INVERTED 2026-10-26 (was testDidV1ImageDoesNotMintADanglingCollectionEdge,
% which folded the image and dropped the edge). [image file details placed]
% (Jess Haley, 2026-10-26): the imageCollection_id edge becomes a `member_of`
% relation to a group entity -- a later step -- so until then an image that
% names a collection is carried whole as v1. Still no dangling edge: the v1
% document is carried, not a v2 one naming a document that does not exist.
v1 = struct();
v1.document_class = struct('class_name', 'image', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'image_stack_parameters'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
v1.depends_on = [ struct('name', 'subject_id', 'value', 'subj_007'), ...
                  struct('name', 'imageCollection_id', 'value', 'coll_1')];
v1.base = struct('id', 'img_02', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.image = struct('label', '', 'format', 'tiff', 'compression', '');
v1.image_stack_parameters = struct('data_type', 'uint8', ...
    'dimension_order', 'YXC', 'dimension_size', [8 8 3], ...
    'dimension_scale', [1 1 1], 'clocktype', 'no_time', 'timestamp', 0);

out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), 'image');
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, contains(d, 'imageCollection_id'), d);
% [image collection carried until a writer] (Jess Haley, 2026-10-30): malformed,
% register row carry-153 (it cited an awaiting_home row, a member_of home, before)
verifyTrue(testCase, startsWith(d, '[carry-153] malformed: '), d);
end

function testASubjectlessImageStackInACollectionIsNotedCarry153(testCase)
% [image collection carried until a writer] (Jess Haley, 2026-10-30): every v1
% image or imageStack with a non-empty imageCollection_id is carried, malformed.
% The check runs before the subject check, so a subject-less one is noted too
% (it passed through with no note before).
v1 = foldableBehaviourImageStack();
v1.depends_on = struct('name', {'subject_id', 'imageCollection_id'}, ...
    'value', {'', 'coll_9'});
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-153] malformed: depends_on imageCollection_id'), d);
end

function testAnEmptyCollectionEdgeIsNotACarry(testCase)
% the edge NDI's template declares, left empty, is no collection: the stack
% folds as before
v1 = foldableBehaviourImageStack();
v1.depends_on(end+1) = struct('name', 'imageCollection_id', 'value', '');
out = runJ(v1);
verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'));
verifyNotEmpty(testCase, firstOfClassJ(out.migrated, 'sampled_body'));
end

function testImageStackDataLimitsOtherThanItsTypeRangeAreAValueRange(testCase)
% INVERTS testImageStackDataLimitsOtherThanItsTypeRangeAreCarriedAsV1 (the term
% was not registered then). [image file details placed] (Jess Haley,
% 2026-10-26): `data_limits` is left unwritten when it is its data type's range;
% another range is a body condition with variable EMPTY:0000402 "value range"
% ([census terms] T3), its value the [minimum maximum] pair.
v1 = foldableBehaviourImageStack();
v1.imageStack_parameters.data_type = 'uint8';
v1.imageStack_parameters.data_limits = [0 255];
out = runJ(v1);
b = firstOfClassJ(out.migrated, 'sampled_body');
assertNotEmpty(testCase, b, 'the type''s range folds');
bs = b.toStruct();
verifyFalse(testCase, isfield(did2.document.blockOf(bs, 'data_body'), 'conditions') && ~isempty(did2.document.blockOf(bs, 'data_body').conditions), ...
    'the type''s range is not written');
v1.imageStack_parameters.data_limits = [10 200];
out = runJ(v1);
b = firstOfClassJ(out.migrated, 'sampled_body');
assertNotEmpty(testCase, b, 'another range folds too');
c = did2.document.blockOf(b.toStruct(), 'data_body').conditions;
if iscell(c); c = c{1}; end
verifyEqual(testCase, char(c(1).variable.node), 'EMPTY:0000402');
verifyEqual(testCase, double(c(1).numeric(:)'), [10 200]);   % the new numeric shape
end

function testACarriedImageStackIsTheV1SourceNotTheSuperclassReshape(testCase)
% A carry emits the v1 source: the image_stack_parameters superclass override
% strips an EMPTY `timestamp` before the concrete migrator runs, and a carried
% stack used to come out with it stripped, unrecorded as a passthrough (so
% stamped did_v2 under its tombstone). It is now the universalRenames output,
% recorded as a pass-1 passthrough, the timestamp still there.
v1 = foldableBehaviourImageStack();
v1.imageStack_parameters.timestamp = [];
v1.imageStack_parameters.data_limits = 'not a pair';   % carried: not a [min max] pair
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyTrue(testCase, isfield(out.migrated{1}.get('imageStack_parameters'), 'timestamp'), ...
    'the carried document lost what the superclass override strips');
end

function testImageStackFormatOntologyIsTheBodysFormat(testCase)
% [image file details placed]: an imageStack's `formatOntology` is the body's
% `format` (it was dropped as derivable). CHANGED 2026-12-11 ([image formats
% are the EDAM rows; Dab MAT layout] (1), Decided by Jess Haley, did-schema
% did_v2_go_forward_class_audit.md): an NCIT format is written as its EDAM term
% (NCIT:C85437 Portable Network Graphics -> EDAM:format_3603 PNG); a format
% with no pair is written as it is
pairs = {'NCIT:C85437', 'EDAM:format_3603'; 'NCIT:C70631', 'EDAM:format_3591'; ...
    'NCIT:C190180', 'EDAM:format_3997'; 'EDAM:format_3591', 'EDAM:format_3591'};
for k = 1:size(pairs, 1)
    v1 = foldableBehaviourImageStack();
    v1.imageStack.formatOntology = pairs{k, 1};
    out = runJ(v1);
    body = firstOfClassJ(out.migrated, 'sampled_body');
    assertNotEmpty(testCase, body);
    fmt = body.get('format');
    if isstruct(fmt); fmt = fmt.node; end
    verifyEqual(testCase, char(fmt), pairs{k, 2}, pairs{k, 1});
    % and the round trip reads the EDAM term back as v1's NCIT spelling
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, any(strcmp('imageStack.formatOntology', [r.matched, r.equivalent])), ...
        pairs{k, 1});
end
end

% ---- the subject-less did_v1 `image`: refused, because it cannot pass through --

function testDidV1ImageWithNoSubjectIsRefusedLoudlyBecauseItsNameIsTaken(testCase)
% INVERTED for did-schema #88. This test pinned a REFUSAL that existed because
% V_eta spent the name `image` on an abstract raster data_type, so a subject-less
% did_v1 image could not pass through under its own name. #88 retired that
% data_type and restated `image` as the did_v1 TOMBSTONE in deprecated/ (#73
% item 51), so the reason for the refusal is gone: a subject-less image now
% passes through unchanged, exactly as a subject-less image_stack does (Jess's
% rule: pass through, never invent a subject). The function name is kept so the
% history is searchable; the assertion is the passthrough.
v1 = struct();
v1.document_class = struct('class_name', 'image', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'image_stack_parameters'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
v1.depends_on = struct('name', {'imageCollection_id'}, 'value', {'coll_1'});
v1.base = struct('id', 'img_03', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.image = struct('label', 'a lawn plate', 'format', 'tiff', 'compression', '');
v1.image_stack_parameters = struct('data_type', 'uint8', ...
    'dimension_order', 'YX', 'dimension_size', [512 512], ...
    'dimension_scale', [0.5 0.5], 'clocktype', 'no_time', 'timestamp', 0);

out = runJ(v1);
verifyEqual(testCase, out.summary.total, 1);
verifyEqual(testCase, out.summary.quarantine_count, 0);
verifyEqual(testCase, numel(out.migrated), 1, ...
    'a subject-less did_v1 image passes through as exactly one document');
doc = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(doc), 'image');
verifyEqual(testCase, did2.document.idOf(doc), 'img_03');
verifyEqual(testCase, out.summary.unconverted_by_class.image, 1);
end


function testDidV1ImageWithABlankSubjectEdgeIsRefusedToo(testCase)
% INVERTED for #88 with the test above: the blank-subject image passes through
% to the deprecated `image` tombstone too, so "absent" and "present but empty"
% still land on the same arm.
v1 = struct();
v1.document_class = struct('class_name', 'image', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'image_stack_parameters'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
v1.depends_on = [ struct('name', 'subject_id', 'value', ''), ...
                  struct('name', 'imageCollection_id', 'value', '')];
v1.base = struct('id', 'img_04', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.image = struct('label', '', 'format', 'tiff', 'compression', 'lzw');
v1.image_stack_parameters = struct('data_type', 'uint16', ...
    'dimension_order', 'YX', 'dimension_size', [64 64], ...
    'dimension_scale', [1 1], 'clocktype', 'no_time', 'timestamp', 0);

out = runJ(v1);
verifyEqual(testCase, out.summary.total, 1);
verifyEqual(testCase, out.summary.quarantine_count, 0);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), 'image');
end


% RETIRED 2026-10-28 with did-schema's deprecated/ tombstones (Decided by Jess
% Haley, 2026-10-27 [carried v1 validates against NDI templates], did-schema
% V_eta_go_forward_class_audit.md): a carried or passed-through v1 document is
% checked against NDI's v1 templates (did2.validate.v1Document), not a
% did-schema tombstone, and one whose class has no v2 schema is counted
% (summary.passthrough_unvalidated_no_schema_count), never quarantined
% (v1_to_v2.m). This test asserted the `image` / `image_stack` schema EXISTS, which
% that decision removes; the passthrough tests beside it, which assert no
% quarantine, are the guard now.

function testImageStackWithNoSubjectPassesThroughInsteadOfObservingNobody(testCase)
% THE 4,563. NDI's own writer leaves subject_id empty on three of its seven
% imageStack sites (+setup/+conv/+haley/doImport.m:789,811,827 -- the image /
% mask / closest-patch loop set only document_id), so this fixture carries
% `document_id` and NO subject, which is what a real JH document of that kind
% looks like. Before the guard this emitted an image_observation with an empty
% required subject_id: an observation about nobody, invisible to every gate
% because references.m skips empty edges.
%
% The passthrough is safe without a v2 schema: since 2026-10-28 ([carried v1
% validates against NDI templates]) a passed-through document whose class v2
% does not hold is counted, not quarantined.
v1 = struct();
v1.document_class = struct('class_name', 'imageStack', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'document_id'}, 'value', {'otr_42'});
v1.base = struct('id', 'is_02', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.imageStack = struct('formatOntology', 'NCIT:C70631', 'label', 'an image');
v1.imageStack_parameters = struct('data_type', 'uint8', ...
    'dimension_order', 'YX', 'dimension_size', [512 512], ...
    'dimension_scale', [0.5 0.5], 'clocktype', 'exp_global_time', 'timestamp', 0);

out = runJ(v1);

verifyEqual(testCase, numel(out.migrated), 1, ...
    'a subject-less image_stack must pass through as exactly one document');
verifyEqual(testCase, nLeafJ(out.migrated, 'observation+intensity'), 0, ...
    'must NOT emit an observation with no subject');
% NOTE THE ACCESSOR. v1_to_v2 returns did2.document OBJECTS, read with
% .get('dotted.path') -- NOT structs. The first draft of these two tests used
% struct field access, carried over from the fitcurve tests, which call the
% migrator DIRECTLY and so really do get structs back. Two green CI jobs went
% red on that alone.
doc = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(doc), 'imageStack');
verifyEqual(testCase, did2.document.idOf(doc), 'is_02');
% the payload survives for the second pass
verifyEqual(testCase, doc.get('imageStack_parameters.data_type'), 'uint8');
end

function testImageStackWithAnEmptySubjectEdgeIsAlsoGuarded(testCase)
% Edge PRESENT but blank -- the shape the invented-empty-edge pattern produces.
v1 = struct();
v1.document_class = struct('class_name', 'imageStack', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {''});
v1.base = struct('id', 'is_03', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.imageStack = struct('formatOntology', 'NCIT:C70631', 'label', 'an image');
v1.imageStack_parameters = struct('data_type', 'uint8', ...
    'dimension_order', 'YX', 'dimension_size', [512 512], ...
    'dimension_scale', [0.5 0.5], 'clocktype', 'exp_global_time', 'timestamp', 0);

out = runJ(v1);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), 'imageStack');
end

function testImageStackBecomesBodyBackedObservation(testCase)
% UPDATED for did-schema #88: an image stack folds to an intensity_observation
% (variable NCIT:C221750 "Imaging Signal Intensity" by node since [variable
% terms batch 1], 'image intensity' before; the v1 label rides on statement.notes; the
% acquisition timestamp is a whole-statement condition) + a sampled_body whose
% data.keys carry one key per dimension in dimension_order, owned by the
% observation (owner_id), datum_order 'F' (a MATLAB array, column-major) + the
% session anchor.
v1 = struct();
v1.document_class = struct('class_name', 'imageStack', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'is_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.imageStack = struct('formatOntology', 'EDAM:format_3591', ...
    'label', 'a two-photon stack');
v1.imageStack_parameters = struct('data_type', 'uint16', ...
    'dimension_order', 'YXCZT', 'dimension_size', [512 512 1 1 10], ...
    'dimension_scale', [0.5 0.5 1 1 1], 'clocktype', 'dev_local_time', 'timestamp', 0);
out = runJ(v1);
verifyEqual(testCase, nLeafJ(out.migrated, 'observation+intensity'), 1);
verifyEqual(testCase, nLeafJ(out.migrated, 'sampled_body'), 1);
obs = out.migrated{1};
verifyImageStackTimeJ(testCase, out, obs);
verifyEqual(testCase, did2.unittest.helpers.classKey(obs), 'observation+intensity');
verifyEqual(testCase, obs.get('variable').node, 'NCIT:C221750');
verifyEqual(testCase, obs.get('notes'), 'a two-photon stack');
verifyEqual(testCase, depVal(obs, 'entity_id'), 'subj_007');
verifyEqual(testCase, obs.get('data_type'), 'uint16');
verifyTrue(testCase, did2.unittest.helpers.valueIsExternal(obs));
sb = out.migrated{2};
verifyEqual(testCase, did2.unittest.helpers.classKey(sb), 'sampled_body');
verifyEqual(testCase, depVal(sb, 'owner_id'), did2.document.idOf(obs));
verifyEqual(testCase, sb.get('datum_order'), 'F');
% the stack's formatOntology is a format term: EDAM:format_3591 TIFF (the
% fixture's node was edam:3382, which is EDAM topic_3382 "Imaging", not a format)
fmt = sb.get('format');
if isstruct(fmt)
    verifyEqual(testCase, char(fmt.node), 'EDAM:format_3591');
    verifyEqual(testCase, char(fmt.name), 'TIFF');
else
    verifyEqual(testCase, char(fmt), 'image/tiff');
end
keys = did2.unittest.helpers.axesOf(sb.toStruct());   % AMENDMENT 6: dimensions + covariates
verifyEqual(testCase, numel(keys), 5);               % YXCZT
verifyEqual(testCase, did2.convert.axisKey(keys(1).term), 'y');
verifyEqual(testCase, keys(1).term.name, did2.convert.axisTerm('y').name);   % Y-Coordinate where registered
verifyEqual(testCase, keys(1).n, 512);
verifyTrue(testCase, ~isempty(keys(1).cov.origin));
verifyEqual(testCase, keys(1).cov.spacing, 0.5);   % the new numeric shape: flat
verifyEqual(testCase, keys(1).cov.origin, 0);
% C/Z/T carry a recorded scale of 1, so they are calibrated, not index axes
verifyEqual(testCase, keys(3).cov.spacing, 1);
verifyEqual(testCase, keys(3).cov.origin, 0);
verifyEqual(testCase, did2.convert.axisKey(keys(5).term), 'time');   % 't' is time (om:Time) where registered
verifyEqual(testCase, keys(5).term.name, did2.convert.axisTerm('t').name);
verifyEqual(testCase, keys(5).n, 10);
end


function testAxisTermsAreTheRegistrysWhereItHoldsThem(testCase)
% [migrator writes the registry spelling] and [term labels stay as the
% ontology spells them] (Jess Haley, 2026-10-26): an axis letter is written as
% the registry's term -- x NCIT:C44477 X-Coordinate, y NCIT:C44478
% Y-Coordinate, z NCIT:C44479 Z-Coordinate, t/time om:Time time -- ONLY where
% the loaded registry holds that node; otherwise by name, as before.
want = {'x', 'NCIT:C44477', 'X-Coordinate'; 'y', 'NCIT:C44478', 'Y-Coordinate'; ...
    'z', 'NCIT:C44479', 'Z-Coordinate'; 't', 'om:Time', 'time'; 'time', 'om:Time', 'time'};
nHeld = 0;
for r = 1:size(want, 1)
    t = did2.convert.axisTerm(want{r, 1});
    held = did2.convert.registeredTerm(want{r, 2}, '');
    if isempty(held.name)
        % not registered: by name, never with an unregistered node
        verifyFalse(testCase, strcmpi(t.node, want{r, 2}), ...
            [want{r, 1} ': an unregistered node is not written']);
    else
        nHeld = nHeld + 1;
        verifyEqual(testCase, t.node, want{r, 2}, want{r, 1});
        verifyEqual(testCase, t.name, want{r, 3}, want{r, 1});
        verifyEqual(testCase, t.name, held.name, [want{r, 1} ': the registry''s label']);
    end
    % read back to its axis, whichever way it was written
    k = did2.convert.axisKey(t);
    if strcmp(want{r, 1}, 't'); verifyEqual(testCase, k, 'time');
    else; verifyEqual(testCase, k, want{r, 1}); end
end
% any other axis name is written as before
verifyEqual(testCase, did2.convert.axisTerm('axis_3').name, 'axis_3');
verifyEqual(testCase, did2.convert.axisKey(struct('node', '', 'name', 'axis_3')), 'axis_3');
fprintf('axis terms: %d of %d axis spellings resolved to a registered node\n', ...
    nHeld, size(want, 1));
end

% ---- [no invented values] (Jess Haley, 2026-10-25) ---------------------
%
% A value the v1 source does not state is not invented: no assumed
% dimension order or data type, and a document with no creation time carries
% the time the migration ran, never the old '2024-01-01T00:00:00.000Z'.

function v1 = imageStackNoInventionDoc()
v1 = struct();
v1.document_class = struct('class_name', 'imageStack', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subj_007'});
v1.base = struct('id', 'is_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.imageStack = struct('formatOntology', 'EDAM:format_3591', ...
    'label', 'a two-photon stack');
v1.imageStack_parameters = struct('data_type', 'uint16', ...
    'dimension_order', 'YXCZT', 'dimension_size', [512 512 1 1 10], ...
    'dimension_scale', [0.5 0.5 1 1 1], 'clocktype', 'dev_local_time', 'timestamp', 0);
end

function testImageStackWithNoDimensionOrderPassesThroughAsV1(testCase)
% No dimension order: no key can be built honestly, so the document passes
% through unchanged. It used to be given 'YXCZT'.
v1 = imageStackNoInventionDoc();
v1.imageStack_parameters = rmfield(v1.imageStack_parameters, 'dimension_order');
out = runJ(v1);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), 'imageStack');
end

function testImageStackWithNoDataTypeLeavesDatumTypeEmpty(testCase)
% No data type: value.data_type is left empty ("not stated"). It used to be
% given 'uint16'.
v1 = imageStackNoInventionDoc();
v1.imageStack_parameters = rmfield(v1.imageStack_parameters, 'data_type');
out = runJ(v1);
verifyEqual(testCase, nLeafJ(out.migrated, 'observation+intensity'), 1);
obs = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(obs), 'observation+intensity');
s = obs.toStruct();   % not stated: the field is absent or empty
verifyTrue(testCase, ~isfield(did2.document.blockOf(s, 'value'), 'data_type') || isempty(did2.document.blockOf(s, 'value').data_type));
end

function testSourceDatestampIsKept(testCase)
% A v1 document that states its creation time keeps it.
out = runJ(imageStackNoInventionDoc());
verifyEqual(testCase, did2.unittest.helpers.creationTimestampOf(out.migrated{1}), ...
    '2024-06-01T12:00:00.000Z');
end

function testNoSourceDatestampGetsTheMigrationTime(testCase)
% A v1 document with no creation time carries the time the migration ran:
% the pinned run time, the same on every document of the run.
v1 = imageStackNoInventionDoc();
v1.base = rmfield(v1.base, 'datestamp');
verifyEmpty(testCase, did2.convert.migrationTime('get'));
pinned = did2.convert.migrationTime('pin');
unpin = onCleanup(@() did2.convert.migrationTime('unpin')); %#ok<NASGU>
out = runJ(v1);
verifyGreaterThan(testCase, numel(out.migrated), 1);
for k = 1:numel(out.migrated)
    ts = did2.unittest.helpers.creationTimestampOf(out.migrated{k});
    verifyEqual(testCase, ts, pinned, sprintf('document %d', k));
    verifyNotEqual(testCase, ts, '2024-01-01T00:00:00.000Z');
end
end

function testMigrationTimeIsPinnedPerCallAndReleased(testCase)
% v1_to_v2 pins one time for its own call when nothing is pinned, and
% releases it after; an explicit pin is kept and survives the call.
verifyEmpty(testCase, did2.convert.migrationTime('get'));
v1 = imageStackNoInventionDoc();
v1.base = rmfield(v1.base, 'datestamp');
out = runJ(v1);
verifyEmpty(testCase, did2.convert.migrationTime('get'));   % released
ts = cellfun(@(d) did2.unittest.helpers.creationTimestampOf(d), out.migrated, ...
    'UniformOutput', false);
verifyEqual(testCase, numel(unique(ts)), 1);                % one time per call
verifyMatches(testCase, ts{1}, '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$');
verifyNotEqual(testCase, ts{1}, '2024-01-01T00:00:00.000Z');
p = did2.convert.migrationTime('pin');
unpin = onCleanup(@() did2.convert.migrationTime('unpin')); %#ok<NASGU>
runJ(v1);
verifyEqual(testCase, did2.convert.migrationTime('get'), p); % kept
end


% ---- image_stack: the `document_id` edge on the FOLD arm ---------------
%
% The guard arm (subject-less, E. coli) passes the document through INTACT and
% therefore keeps `document_id`. The fold arm REBUILDS `depends_on` from
% scratch (image_stack.m: `obs.depends_on = [...]`) and USED TO lose it; since
% did-schema 6cf31f2 gave `image_observation` an `ontology_table_row_id` slot it
% carries it instead. The fixtures below are the haley BEHAVIOUR shape --
% doImport.m:421-441, which sets BOTH edges -- because every fold-arm fixture
% that existed before them carried `subject_id` only, so the drop was
% structurally invisible to the suite. That is the same hole the `files`-block
% defect used (testTemplateLiteralTypeTraps' image_stack fixtures declare no
% files, and a tombstone declaring a file no document has went green for it),
% arriving one key over on `depends_on`.
%
% THE CARRY IS CONDITIONAL, so ONE fixture cannot gate it. The fold arm sees
% TWO of NDI's three imageStack populations and they disagree about the edge:
% haley behaviour has it, babu (+setup/+conv/+babu/import.m:474) does not. The
% babu fixture below is what proves the absent case OMITS the entry rather than
% emitting it blank -- and blank is not a cosmetic difference, it is the
% invented-empty-edge pattern that put 7,233 documents in the census while the
% RequiredDependencies gate is armed and the corpus is at 0 quarantine /
% 0 orphans.

function testImageStackScaleUnitsAreSplitPerAxis(testCase)
% v1's `dimension_scale_units` is per-axis and positionally aligned with
% `dimension_order`. UPDATED for #88: each key on the sampled_body carries its
% own source_unit, written with the registry label ('micrometer' is the
% registry's om:micrometre 'micrometre'; 'second' is om:second-Time).
out = runJ(foldableBehaviourImageStack());
sb = firstOfClassJ(out.migrated, 'sampled_body');
keys = did2.unittest.helpers.axesOf(sb.toStruct());   % AMENDMENT 6: dimensions + covariates
verifyEqual(testCase, numel(keys), 3, 'dimension_order YXT is three dimensions');
verifyEqual(testCase, keys(1).term.name, did2.convert.axisTerm('y').name);
verifyEqual(testCase, keys(3).term.name, did2.convert.axisTerm('t').name);
verifyEqual(testCase, keys(1).cov.source_unit.name, 'micrometre');
verifyEqual(testCase, keys(2).cov.source_unit.name, 'micrometre');
verifyEqual(testCase, keys(3).cov.source_unit.name, 'second');
verifyEqual(testCase, keys(1).cov.spacing, 1.5);   % the new numeric shape: flat
verifyEqual(testCase, keys(3).cov.spacing, 0.2);
end


function testRegisteredSourceUnitsCarryTheirNode(testCase)
% jSourceUnit: a unit spelling the term registry holds is written with the
% registry's node and name (V_eta_source_unit_plan.md item 4): degree, radian
% and hertz are om:degree, om:radian, om:hertz; volt, millivolt, microvolt,
% kilogram, kilohertz, ampere, milliampere, microampere, nanoampere and
% picoampere are their om: terms. A spelling the table does not know stays
% {node '', name SPELLING}. (The micro-sign spelling of microvolt is in the
% table too; it is not exercised here because Octave, which runs these tests
% in session tooling, rejects char(181) as invalid UTF-8 in regexp.)
cases = { ...
    'degrees,radians,Hz', {'om:degree', 'degree'; 'om:radian', 'radian'; 'om:hertz', 'hertz'}; ...
    'deg,rad,kHz',        {'om:degree', 'degree'; 'om:radian', 'radian'; 'om:kilohertz', 'kilohertz'}; ...
    'V,mV,uV',            {'om:volt', 'volt'; 'om:millivolt', 'millivolt'; 'om:microvolt', 'microvolt'}; ...
    'volts,millivolt,microvolt', {'om:volt', 'volt'; 'om:millivolt', 'millivolt'; 'om:microvolt', 'microvolt'}; ...
    'volt,microvolt,kg',  {'om:volt', 'volt'; 'om:microvolt', 'microvolt'; 'om:kilogram', 'kilogram'}; ...
    'A,mA,uA',            {'om:ampere', 'ampere'; 'om:milliampere', 'milliampere'; 'om:microampere', 'microampere'}; ...
    'nA,pA,furlong',      {'om:nanoampere', 'nanoampere'; 'om:picoampere', 'picoampere'; '', 'furlong'}};
for c = 1:size(cases, 1)
    v1 = foldableBehaviourImageStack();
    v1.imageStack_parameters.dimension_scale_units = cases{c, 1};
    out = runJ(v1);
    sb = firstOfClassJ(out.migrated, 'sampled_body');
    keys = did2.unittest.helpers.axesOf(sb.toStruct());
    assertEqual(testCase, numel(keys), 3, cases{c, 1});
    want = cases{c, 2};
    for k = 1:3
        u = keys(k).cov.source_unit;
        verifyEqual(testCase, termNodeJ(u), want{k, 1}, sprintf('%s axis %d node', cases{c, 1}, k));
        verifyEqual(testCase, char(u.name), want{k, 2}, sprintf('%s axis %d name', cases{c, 1}, k));
    end
end
end


function testImageStackAxisWithNoRecordedScaleIsABareDimension(testCase)
% INVERTED 2026-10-22 (was testImageStackAxisWithNoRecordedScaleIsAnIndexAxis:
% origin 1, spacing 1, no unit). A dimension with no recorded scale has only
% its own positions, and a covariate that only repeats them (0..n-1 or 1..n)
% is not written (Jess Haley 2026-10-22 [covariate rules named] 6.2a, and
% "yes" to 1..n): three bare dimensions. A recorded scale, even 1, is still a
% covariate (testImageStackBecomesBodyBackedObservation).
v1 = foldableBehaviourImageStack();
v1.imageStack_parameters.dimension_scale = [];        % nothing recorded
v1.imageStack_parameters.dimension_scale_units = '';
out = runJ(v1);
keys = did2.unittest.helpers.axesOf(firstOfClassJ(out.migrated, 'sampled_body').toStruct());
verifyEqual(testCase, numel(keys), 3, 'every dimension is still written');
verifyEqual(testCase, [keys.nCov], [0 0 0], 'no covariate repeats the positions');
end


function v1 = arenaMaskImageStack()
%ARENAMASKIMAGESTACK The JH arena mask, as NDI's writer builds it
%   (+setup/+conv/+haley/doImport.m, "Arena mask imageStack"): YX, logical,
%   label = the definition ndi.ontology.lookup('EMPTY:0000130') returns,
%   document_id = the plate row, subject_id = the subject group, no app block.
%   The plate row is left out here: a mask naming one is carried whole as v1
%   (testImageStackNamingADocumentIsCarriedAsNeedsMapping); these tests are of the
%   mask fold, which runs on a mask it can place whole.
v1 = foldableBehaviourImageStack();
v1.base.id = 'is_mask_01';
v1.imageStack = struct('formatOntology', 'NCIT:C85437', 'label', ...
    ['A binary image (logical matrix) where pixels within the experimental ' ...
     'arena for C. elegans are marked (true) and pixels outside are unmarked ' ...
     '(false). This mask defines the region of interest for worm tracking ' ...
     'and behavioral analysis.']);
v1.imageStack_parameters = struct('data_type', 'logical', ...
    'dimension_order', 'YX', 'dimension_labels', 'height,width', ...
    'dimension_size', [1024 1024], 'dimension_scale', [1.5 1.5], ...
    'dimension_scale_units', 'micrometer,micrometer', 'data_limits', [0 1]);
end

function testAMaskIsCarriedWholeAsV1NamingItsHome(testCase)
% INVERTS testImageStackMaskIsALogicalCalculationOfItsRegion and
% testABacterialPatchMaskMarksTheBacterialLawnRegion: the region a mask marks
% was read from Haley label words ("arena", "bacteria" / "lawn"), which left the
% generic migration (Decided by Jess Haley, 2026-10-26 [dataset-specific logic
% leaves the generic migration], [one correct reading]). Every mask -- the arena
% mask, the bacterial-patch mask and one whose label names no region -- is
% carried whole as v1 with a `needs_mapping` note naming its v2 home.
% 2026-10-30 [Haley mask words leave the generic stage] (Jess Haley): "the
% generic stage carries a mask whose region it cannot read" -- register row
% carry-154 (it cited carry-025, mask or map, before).
labels = {arenaMaskImageStack().imageStack.label, ...
    ['A binary image mask (logical matrix) representing the union of all ' ...
     'individually detected bacterial patch areas on an assay plate. This ' ...
     'mask defines all food-containing regions.'], ...
    'a mask'};
for k = 1:numel(labels)
    v1 = arenaMaskImageStack();
    v1.imageStack.label = labels{k};
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), 'imageStack');
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, '[carry-154] needs_mapping: a mask whose region'), d);
    verifyTrue(testCase, contains(d, '[Haley mask words leave the generic stage]'), d);
end
end

function testTheGenericStageReadsNoRegionWord(testCase)
% [Haley mask words leave the generic stage] (Jess Haley, 2026-10-30): no Haley
% region word changes what the generic stage writes. A mask naming the arena,
% the lawn or a reference mark gets the same note as one naming none.
base = arenaMaskImageStack();
notes = {};
for lbl = {'arena mask', 'bacteria lawn mask', 'reference mark mask', 'a mask'}
    v1 = base;
    v1.imageStack.label = lbl{1};
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    notes{end+1} = out.summary.migration_notes.carried_as_v1.distinct_details{1}; %#ok<AGROW>
end
verifyEqual(testCase, numel(unique(notes)), 1, strjoin(notes, ' || '));
src = fileread(which('did2.convert.migrators_j.image_stack'));
code = regexprep(src, '%[^\n]*', '');
for w = {'arena', 'bacteri', 'lawn', 'reference mark'}
    verifyEmpty(testCase, strfind(lower(code), w{1}), ...
        sprintf('image_stack.m code (not comments) reads the Haley word "%s"', w{1}));
end
end

function testALabelReadingAsMaskAndMapCitesTheMaskOrMapRow(testCase)
% mask-vs-map detection stays generic: a label that reads as BOTH cannot be
% told apart, so it keeps carry-025 (mask or map), not carry-154
v1 = arenaMaskImageStack();
v1.imageStack.label = 'a label map mask';
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, startsWith(d, '[carry-025] needs_mapping: calculation'), d);
end

function testAClosestPatchMapIsCarriedNeedingAMapping(testCase)
% INVERTS testAClosestPatchMapIsNotAMaskAndStaysALabel: a map is recognised by
% words in its label ("each pixel's value is the identifier"), so it is carried
% as v1 with a needs_mapping note ([one-reading quick answers] (Q3), Jess Haley,
% 2026-10-26).
v1 = arenaMaskImageStack();
v1.imageStack.label = ['An image or map where each pixel''s value is the ' ...
    'identifier of the bacterial patch closest to that pixel''s location.'];
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyTrue(testCase, startsWith(out.summary.migration_notes.carried_as_v1.distinct_details{1}, ...
    '[carry-025] needs_mapping:'));
end

function testAnIntensityImageStackIsStillAnObservation(testCase)
% THE OTHER DIRECTION: the behaviour video is not a mask.
out = did2.convert.migrators_j.image_stack(foldableBehaviourImageStack());
names = cellfun(@did2.unittest.helpers.classKey, out, 'UniformOutput', false);
verifyTrue(testCase, ismember('observation+intensity', names));
verifyFalse(testCase, ismember('calculation+label', names));
end

function testADerivedRasterIsCarriedNeedingAMapping(testCase)
% Code audit batch 1 (C16) (Jess Haley, 2026-11-26, under [one correct
% reading]): a non-mask raster stays an observation of "Imaging Signal
% Intensity", but one whose label says it was computed from other images (a
% projection, an average, a ratio, ...) is carried whole as v1 with a
% `needs_mapping` note (no register row yet): what it computes is not in the
% document.
labels = {'A maximum intensity projection of the plate', ...
    'Average of 30 frames', 'A dF/F ratio image', 'background-subtracted frames', ...
    'Derived image'};
for k = 1:numel(labels)
    v1 = foldableBehaviourImageStack();
    v1.imageStack.label = labels{k};
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, '[carry-177] needs_mapping: its label says the raster is derived'), ...
        sprintf('%s: %s', labels{k}, d));
    verifyEqual(testCase, count(d, '[carry-'), 1, d);  % cites carry-177 and no other row
end
end

function testADerivedWordInsideAnotherWordIsNotRead(testCase)
% Control for C16: the words are whole words. A label with 'min' inside
% 'minnow', 'sum' inside 'summit' or 'mean' inside 'meantime' is not derived,
% and the raster stays an observation of intensity.
v1 = foldableBehaviourImageStack();
v1.imageStack.label = 'A minnow tank video, meantime at the summit';
out = did2.convert.migrators_j.image_stack(v1);
names = cellfun(@did2.unittest.helpers.classKey, out, 'UniformOutput', false);
verifyTrue(testCase, ismember('observation+intensity', names), strjoin(names, ', '));
end

function v1 = behaviourImageStack()
%BEHAVIOURIMAGESTACK The JH C. elegans behaviour-plate imageStack, as NDI's own
%   writer builds it: +setup/+conv/+haley/doImport.m:421-441.
%
%       :429-430   set_dependency_value('document_id', dataTable.plate_id{p})
%       :431-432   set_dependency_value('subject_id',  subjectGroup_id)
%       :441       add_file('imageStack', videoFileName)
%
%   `plate_id` is the id of an `ontologyTableRow` document (doImport.m:233-237
%   -> tableDocMaker.table2ontologyTableRowDocs -> tableDocMaker.m:221), so the
%   edge names a real document, not a bare label.
%
%   THE `files` BLOCK IS DELIBERATE and is NDI's own spelling, `imageStack` --
%   the file key is one of the four structural keys universalRenames skips
%   (universalRenames.m:308), so it is NOT snake_cased on the way through.
v1 = struct();
v1.document_class = struct('class_name', 'imageStack', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'imageStack_parameters'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
v1.depends_on = struct('name', {'document_id', 'subject_id'}, ...
                       'value', {'otr_plate_1', 'subjgrp_7'});
v1.base = struct('id', 'is_beh_01', 'session_id', 'sess_celegans', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.imageStack = struct('formatOntology', 'NCIT:C190180', ...
    'label', 'A video recording capturing the behavior of C. elegans');
v1.imageStack_parameters = struct('data_type', 'uint8', ...
    'dimension_order', 'YXT', 'dimension_size', [1024 1024 30], ...
    'dimension_scale', [1.5 1.5 0.2], ...
    'dimension_scale_units', 'micrometer,micrometer,second', ...
    'clocktype', 'exp_global_time', 'timestamp', 739000);
v1.files = struct('file_list', {{'imageStack'}});
end

function v1 = foldableBehaviourImageStack()
%FOLDABLEBEHAVIOURIMAGESTACK behaviourImageStack without its `document_id`
%   (the plate row). Since [generic stage is lossless] (Jess Haley, 2026-10-25)
%   a stack that names a row is carried whole as v1 (#88 has no edge for it:
%   testImageStackNamingADocumentIsCarriedAsNeedsMapping), so the tests of the fold
%   itself (axes, units, masks) drive a stack the fold can place whole.
v1 = behaviourImageStack();
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subjgrp_7'});
end

function v1 = babuImageStack()
%BABUIMAGESTACK The OTHER fold-arm population: +setup/+conv/+babu/import.m:474.
%
%   It is the reason the carry has to be conditional rather than
%   unconditional, and it is the site the migrator header missed when it said
%   there were SEVEN imageStack sites -- there are EIGHT:
%
%       $ git grep -n "ndi\.document('imageStack'" origin/main -- '*.m'
%       .../+babu/import.m:474
%       .../+haley/doImport.m:421,461,477,496,789,811,827
%
%       import.m:478-479   set_dependency_value('subject_id', ...
%                              imStackTable.SubjectGroupIdentifier_Column{i})
%       import.m:483       add_file('imageStack', imStackFile, ...)
%
%   NO `document_id` IS SET ANYWHERE IN THAT LOOP, so this document reaches the
%   fold arm (it has a subject) with nothing to carry. The parameters block is
%   the real one from import.m:455-464 -- a compressed .mp4, hence the T axis
%   and the frame-rate scale.
v1 = struct();
v1.document_class = struct('class_name', 'imageStack', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'imageStack_parameters'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'subjgrp_babu_3'});
v1.base = struct('id', 'is_babu_01', 'session_id', 'sess_babu', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.imageStack = struct('formatOntology', 'NCIT:C190180', ...
    'label', 'A video recording of a behaving animal');
v1.imageStack_parameters = struct('data_type', 'uint8', ...
    'dimension_order', 'YXT', 'dimension_size', [480 640 900], ...
    'dimension_scale', [1 1 30], ...
    'dimension_scale_units', 'pixel,pixel,second', ...
    'clocktype', 'exp_global_time', 'timestamp', 739000);
v1.files = struct('file_list', {{'imageStack'}});
end

function otr = behaviourPlateRow()
%BEHAVIOURPLATEROW The `ontologyTableRow` the fixture above points at: the JH
%   behaviour-plate table (doImport.m:230-237; columns doImport.m:101-106).
%
%   IT IS CARRIED WHOLE AS V1, like every row since [table rows carried as
%   v1] (Jess Haley, 2026-10-30). Before that it reached the guarded
%   passthrough for the reason the real corpus documents did: `tableDocMaker` sets exactly
%   one dependency in the whole file and it is `document_id`
%   (tableDocMaker.m:231), so there is no `subject_id` for
%   `resolvedSubject` to find. It is not an encounter table (no
%   EncounterIdentifier) and not a patch-geometry table (behaviorPlateVariables
%   has no `patchID` column, so no BacterialPatchIdentifier, and no radius /
%   circularity / centre), so neither per-table map claims it.
%
%   The `data` KEYS are shortName(term) and cannot be evaluated here --
%   `ndi.ontology.lookup` lives in ndi-ontology-matlab, which is not checked
%   out. They are derived from +haley/tableDoc_dictionary.json's term labels
%   (e.g. "temp" -> "EMPTY:ambient temperature") the same way
%   cultivationPlateRow's are, and NOTHING below turns on their spelling: the
%   test asserts id survival and dispatch, both of which are decided by the
%   ABSENCE of the map signatures.
keys = {'ExperimentSessionIdentifier', 'CElegansAssayPhase', ...
    'BacterialPlateIdentifier', 'BacterialOD600Label', ...
    'BacterialOD600Measurement', 'BacterialColonyFormingUnitsCFUMeasurement', ...
    'AmbientTemperature', 'AmbientHumidity', ...
    'CElegansBehavioralAssay_PlateOrArenaDiameter', 'BacterialPatchSpacingTarget'};
data = struct();
data.ExperimentSessionIdentifier = '0001';
data.CElegansAssayPhase = 'behavior';
data.BacterialPlateIdentifier = '0017';
data.BacterialOD600Label = '1.00';
data.BacterialOD600Measurement = 0.98;
data.BacterialColonyFormingUnitsCFUMeasurement = 1.96e9;
data.AmbientTemperature = 20;
data.AmbientHumidity = 45;
data.CElegansBehavioralAssay_PlateOrArenaDiameter = 90;
data.BacterialPatchSpacingTarget = 0;
nodes = strjoin(repmat({'EMPTY:0'}, 1, numel(keys)), ',');
otr = struct();
otr.document_class = struct('class_name', 'ontologyTableRow', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
% THE EDGE IS PRESENT AND EMPTY, which is what the WRITER produces, not a
% convenience. The NDI template ships `depends_on: [{"name":"document_id",
% "value":""}]`, and NOT ONE of the nine `table2ontologyTableRowDocs` calls in
% doImport.m passes `dependencyVariable` (200, 234, 295, 351, 533, 688, 741,
% 757, 855) -- the only thing that would fill it in
% (tableDocMaker.m:227-235). So every JH row carries the declared edge unset.
otr.depends_on = struct('name', {'document_id'}, 'value', {''});
otr.base = struct('id', 'otr_plate_1', 'session_id', 'sess_celegans', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
otr.ontologyTableRow = struct('variableNames', strjoin(keys, ','), ...
    'names', strjoin(keys, ','), 'ontologyNodes', nodes, 'data', data);
end

function testImageStackNamingADocumentIsCarriedAsNeedsMapping(testCase)
% INVERTED 2026-10-29 from testImageStackNamingATableRowIsCarriedWholeAsV1,
% which pinned the note '[carry-052] unplaced: depends_on document_id'. Since
% [image stack link needs mapping] (Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md) the edge is carried `needs_mapping`: each
% dataset says what it means. The carry itself is unchanged (it INVERTED
% testImageStackFoldCarriesDocumentIdIntoTheOntologyTableRowSlot under
% [generic stage is lossless] and [partly placed is carried as v1], Jess
% Haley, 2026-10-25): one document, the source, the edge kept.
v1 = behaviourImageStack();
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.migrated{1};
verifyEqual(testCase, char(d.get('document_class.class_name')), 'imageStack');
verifyEqual(testCase, depVal(d, 'document_id'), 'otr_plate_1', 'the edge is kept');
verifyEqual(testCase, depVal(d, 'subject_id'), 'subjgrp_7');
verifyEqual(testCase, out.summary.migration_notes.carried_as_v1.distinct_details{1}, ...
    ['[carry-052] needs_mapping: depends_on document_id (what the edge ' ...
    'means is decided by each dataset)']);
end

function testImageStackFoldWithNoTableRowStillPlacesTheStack(testCase)
% the fold arm itself, on a stack it can place whole (no plate row): the edge
% set is exactly entity_id + time_reference_id, the bytes land on the body
out = runJ(foldableBehaviourImageStack());
verifyEmpty(testCase, out.quarantine);
obs = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(obs), 'observation+intensity');
verifyImageStackTimeJ(testCase, out, obs);
verifyEqual(testCase, depVal(obs, 'entity_id'), 'subjgrp_7');
verifyEqual(testCase, did2.document.idOf(obs), 'is_beh_01');
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{2}), 'sampled_body');
sbStruct = out.migrated{2}.toStruct();
verifyTrue(testCase, isfield(sbStruct, 'files'), 'the carried bytes must land on the sampled_body');
verifyEqual(testCase, sbStruct.files.file_list{1}, 'imageStack', ...
    'and under NDI''s own spelling -- universalRenames skips file keys');
verifyFalse(testCase, isfield(obs.toStruct(), 'files'), ...
    'the observation is the handle; the bytes belong to the body');
end


function testImageStackDocumentIdReferentSurvivesTheBatch(testCase)
% UPDATED for did-schema #88 (see the test above: the plate-row edge is not
% carried). What still holds, and is asserted: in a self-contained batch (image,
% plate row, subject group) the plate row survives on exactly one document,
% passes through, and nothing orphans; and without the row nothing orphans
% either, because no emitted edge names it.
group = struct();
group.document_class = struct('class_name', 'subject_group', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
group.depends_on = struct('name', {}, 'value', {});
group.base = struct('id', 'subjgrp_7', 'session_id', 'sess_celegans', ...
    'name', 'plate_worms', 'datestamp', '2024-06-01T12:00:00.000Z');
group.subject_group = struct('group_name', 'plate_worms', 'description', '');

out = runJ({behaviourImageStack(), behaviourPlateRow(), group});
verifyEmpty(testCase, out.quarantine);
% UPDATED for [generic stage is lossless] (Jess Haley, 2026-10-25): the image
% names the row, so it is carried whole as v1 (1 -> 1), edge and all
verifyEqual(testCase, numel(out.migrated), 3);   % image 1->1 (v1), row 1->1, group 1->1
ids = cellfun(@(d) did2.document.idOf(d), out.migrated, 'UniformOutput', false);
verifyEqual(testCase, sum(strcmp(ids, 'otr_plate_1')), 1);
classes = cellfun(@(d) did2.unittest.helpers.classKey(d), out.migrated, ...
    'UniformOutput', false);
verifyTrue(testCase, any(strcmp(classes, 'ontologyTableRow')));
rep = did2.validate.references(out.migrated, ...
    'KnownIds', did2.unittest.helpers.sessionKnownIds(out.migrated));
verifyGreaterThan(testCase, rep.edges_examined, 0);
verifyEqual(testCase, rep.orphan_count, 0);

% INVERTED with the carry: the v1 image keeps its `document_id`, so a batch
% that leaves the row out has exactly that one edge dangling (the v1 truth,
% not an invented edge); with the row present (above) nothing orphans.
outNoRow = runJ({behaviourImageStack(), group});
repMissing = did2.validate.references(outNoRow.migrated, ...
    'KnownIds', did2.unittest.helpers.sessionKnownIds(outNoRow.migrated));
verifyGreaterThan(testCase, repMissing.edges_examined, 0);
verifyEqual(testCase, repMissing.orphan_count, 1, ...
    'the carried v1 image names the absent plate row');
end


function testImageStackBabuShapeOmitsTheSlotRatherThanEmittingItBlank(testCase)
% A babu imageStack (subject, no document_id) folds like any other. UPDATED for
% #88: leaf intensity_observation; edges exactly entity_id + time_reference_id.
out = runJ(babuImageStack());
verifyEmpty(testCase, out.quarantine);
obs = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(obs), 'observation+intensity');
verifyEqual(testCase, depVal(obs, 'entity_id'), 'subjgrp_babu_3');
verifyImageStackTimeJ(testCase, out, obs);
end


function testImageStackBlankDocumentIdIsOmittedNotCarriedThrough(testCase)
% An empty source document_id must not become an empty edge. UPDATED for #88.
v1 = babuImageStack();
v1.depends_on = struct('name', {'subject_id', 'document_id'}, ...
                       'value', {'subjgrp_babu_3', ''});
out = runJ(v1);
obs = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(obs), 'observation+intensity');
verifyEqual(testCase, depVal(obs, 'entity_id'), 'subjgrp_babu_3');
verifyImageStackTimeJ(testCase, out, obs);
end

% ===== ontology_table_row: the JH encounter table is not mapped here ====

function otr = encounterRow()
P = 'CElegansBehavioralAssay_';
keys = {'SubjectDocumentIdentifier', [P 'EncounterIdentifier'], ...
    'BacterialPatchDocumentIdentifier', [P 'EncounterOnsetTime'], ...
    [P 'EncounterOffsetTime'], [P 'DecelerationUponEncounter'], ...
    [P 'MinimumVelocityDuringEncounter'], [P 'PeakVelocityBeforeEncounterOnset'], ...
    [P 'MinimumVelocityAfterEncounterOffset'], [P 'PosteriorProbabilityOfExploitation'], ...
    [P 'PosteriorProbabilityOfSensing'], [P 'RelativeDensityOfEncounteredBacteria'], ...
    [P 'RelativeDensityOfCultivationBacteria']};
data = struct();
data.SubjectDocumentIdentifier = 'worm_1';
data.([P 'EncounterIdentifier']) = 5;
data.BacterialPatchDocumentIdentifier = 'patch_1';
data.([P 'EncounterOnsetTime']) = 1249.72;
data.([P 'EncounterOffsetTime']) = 1265.39;
data.([P 'DecelerationUponEncounter']) = 3.15;
data.([P 'MinimumVelocityDuringEncounter']) = 130.4;
data.([P 'PeakVelocityBeforeEncounterOnset']) = 196.3;
data.([P 'MinimumVelocityAfterEncounterOffset']) = 130.4;
data.([P 'PosteriorProbabilityOfExploitation']) = 1.99e-5;
data.([P 'PosteriorProbabilityOfSensing']) = 7.5e-4;
data.([P 'RelativeDensityOfEncounteredBacteria']) = 0.557;
data.([P 'RelativeDensityOfCultivationBacteria']) = 2.238;
nodes = strjoin(repmat({'EMPTY:0'}, 1, numel(keys)), ',');
otr = struct();
otr.document_class = struct('class_name', 'ontologyTableRow', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
otr.depends_on = struct('name', {}, 'value', {});
otr.base = struct('id', 'otr_enc', 'session_id', 'sess_1', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
otr.ontologyTableRow = struct('variableNames', strjoin(keys, ','), ...
    'names', strjoin(keys, ','), 'ontologyNodes', nodes, 'data', data);
end

function kind = regionKindJ(testCase, migrated, subjectId, m)
%REGIONKINDJ The region part the first document (a manipulation) is about, in
%   its final shape ([region parts], [site scaffolding not a loss] (2),
%   [region part ids computed], VH-Lab/DID-matlab #488): a `tissue` entity
%   whose id is did2.convert.regionPartIds' for (SUBJECTID, the region), its
%   anatomical-structure (UBERON:0000061) term assertion -- returned, its
%   `term.value` the site -- and a `part_of` relation to SUBJECTID, each id the
%   computed one. No site observation is left.
kind = [];
if nargin < 4
    m = migrated{1};
end
partId = depVal(m, 'entity_id');
part = [];
rel = [];
for k = 1:numel(migrated)
    d = migrated{k};
    key = did2.unittest.helpers.classKey(d);
    if strcmp(did2.document.idOf(d), partId); part = d; end
    if strcmp(key, 'assertion+term') && strcmp(depVal(d, 'entity_id'), partId) ...
            && strcmpi(d.get('variable').node, 'UBERON:0000061')
        kind = d;
    end
    if strcmp(d.get('document_class.class_name'), 'directed_relation') ...
            && strcmp(depVal(d, 'child_id'), partId)
        rel = d;
    end
end
assertNotEmpty(testCase, part, 'the manipulation is not about a region part in the batch');
verifyEqual(testCase, did2.document.entityTypeOf(part).name, 'tissue');
assertNotEmpty(testCase, kind, 'the region part has no anatomical-structure assertion');
assertNotEmpty(testCase, rel, 'the region part has no part_of relation');
verifyEqual(testCase, depVal(rel, 'parent_id'), subjectId);
% the relation term as the schema stores it: BFO:0000050, named "part of"
verifyEqual(testCase, rel.get('relation').node, 'BFO:0000050');
ids = did2.convert.regionPartIds(subjectId, did2.unittest.helpers.valueCell(kind), []);
verifyEqual(testCase, partId, ids.part, 'the part id is not the computed one');
verifyEqual(testCase, did2.document.idOf(kind), ids.kind);
verifyEqual(testCase, did2.document.idOf(rel), ids.relation);
verifyEqual(testCase, part.get('local_identifier'), ids.local_identifier);
verifyEmpty(testCase, firstOfClassJ(migrated, 'observation+term'), ...
    'a site observation is left beside the region part');
end

function d = firstOfClassJ(migrated, className)
d = [];
for k = 1:numel(migrated)
    % #88: a class name OR a leaf name (`observation+term`, `organism`, ...; classKey)
    if strcmp(migrated{k}.get('document_class.class_name'), className) ...
            || strcmp(did2.unittest.helpers.classKey(migrated{k}), className)
        d = migrated{k}; return;
    end
end
end

function otr = placeableEncounterRow()
%PLACEABLEENCOUNTERROW An encounter row the retired JH encounter map placed
%   WHOLE: the EncounterIdentifier column is present but empty, and no column
%   carries an ontology node. Kept to show the generic stage maps neither shape.
otr = encounterRow();
otr.ontologyTableRow.data.CElegansBehavioralAssay_EncounterIdentifier = [];
otr.ontologyTableRow.ontologyNodes = '';
end

function verifyCarriedWholeAsV1(testCase, v1, out)
%VERIFYCARRIEDWHOLEASV1 [generic stage is lossless] / [partly placed is carried
%   as v1] (Jess Haley, 2026-10-25): the source comes back as ONE document, the
%   v1 body unchanged, recorded in pass 1's passthrough list (which
%   ndi.migrate.local stamps 'did_v1'), and noted `carried_as_v1`.
verifyEqual(testCase, numel(out.migrated), 1, 'one document: the v1 source');
verifyEqual(testCase, out.summary.quarantine_count, 0);
verifyEqual(testCase, numel(out.passthrough), 1, 'recorded as a pass-1 passthrough');
verifyEqual(testCase, char(out.passthrough(1).id), char(v1.base.id));
verifyEqual(testCase, char(did2.document.idOf(out.migrated{1})), char(v1.base.id));
notes = out.summary.migration_notes;
verifyTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry is noted');
if isfield(notes, 'carried_as_v1')
    verifyEqual(testCase, notes.carried_as_v1.count, 1);
end
end

function verifyTableRowCarryNote(testCase, out)
%VERIFYTABLEROWCARRYNOTE [table rows carried as v1] (Jess Haley, 2026-10-30):
%   every ontology_table_row is carried with the carry-026 `needs_mapping` note.
notes = out.summary.migration_notes;
verifyTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry is noted');
if isfield(notes, 'carried_as_v1')
    d = notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, startsWith(d, '[carry-026] needs_mapping: '), d);
    verifyTrue(testCase, contains(d, '[table rows carried as v1]'), d);
end
end

function testAnEncounterRowIsNotMappedByTheGenericStage(testCase)
% INVERTS testEncounterTableMap / testAnEncounterRowTheMapCannotPlaceIs...:
% the JH C. elegans encounter map left the generic migration (Decided by Jess
% Haley, 2026-10-26 [dataset-specific logic leaves the generic migration],
% [dataset audit batch 1 and 2]). An encounter row -- even one the old map
% placed whole -- is now an ordinary row: it comes back as the v1 row, every
% cell kept, carried with a carry-026 note ([table rows carried as v1], Jess
% Haley, 2026-10-30); no window, no `encountered` relation and no worm
% observation is written.
rows = {encounterRow(), placeableEncounterRow()};
for r = 1:numel(rows)
    v1 = rows{r};
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    verifyTableRowCarryNote(testCase, out);
    verifyEqual(testCase, numel(out.migrated), 1, 'the v1 row, alone');
    verifyEqual(testCase, out.summary.quarantine_count, 0);
    d = out.migrated{1};
    verifyEqual(testCase, char(d.get('document_class.class_name')), 'ontologyTableRow');
    verifyEqual(testCase, char(did2.document.idOf(d)), 'otr_enc');
    verifyEqual(testCase, d.get('ontologyTableRow.data'), v1.ontologyTableRow.data);
    verifyEqual(testCase, nLeafJ(out.migrated, 'directed_relation'), 0);
    verifyEqual(testCase, nLeafJ(out.migrated, 'relative_time_reference'), 0);
end
end

% ==== ontology_table_row: the JH patch geometry table is not mapped here ==

function otr = patchGeometryRow()
keys = {'BacterialPlateIdentifier', 'BacterialPatchIdentifier', ...
    'BacterialOD600TargetAtSeeding', 'BacterialPatchVolume', ...
    'BacterialPatchCenter_XCoordinate', 'BacterialPatchCenter_YCoordinate', ...
    'BacterialPatchRadius', 'BacterialPatchCircularity'};
data = struct();
data.BacterialPlateIdentifier = '0061';
data.BacterialPatchIdentifier = '0017';
data.BacterialOD600TargetAtSeeding = 0.05;
data.BacterialPatchVolume = 0.5;
data.BacterialPatchCenter_XCoordinate = 806.3578700078308;
data.BacterialPatchCenter_YCoordinate = 684.8410336726703;
data.BacterialPatchRadius = 28.512513907289925;
data.BacterialPatchCircularity = 0.9847680561323107;
nodes = strjoin(repmat({'EMPTY:0'}, 1, numel(keys)), ',');
otr = struct();
otr.document_class = struct('class_name', 'ontologyTableRow', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
otr.depends_on = struct('name', {}, 'value', {});
otr.base = struct('id', 'otr_patch', 'session_id', 'sess_1', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
otr.ontologyTableRow = struct('variableNames', strjoin(keys, ','), ...
    'names', strjoin(keys, ','), 'ontologyNodes', nodes, 'data', data);
end

function testAPatchGeometryRowIsNotMappedByTheGenericStage(testCase)
% INVERTS testPatchGeometryTableMap: the JH bacterial-patch geometry map (a
% `culture` entity named plate/<p>/patch/<q> and six fixed measures) left the
% generic migration (Decided by Jess Haley, 2026-10-26 [dataset-specific logic
% leaves the generic migration], [dataset audit batch 1 and 2]). The row comes
% back as the v1 row, every cell kept, carried with a carry-026 note ([table
% rows carried as v1], Jess Haley, 2026-10-30); no patch entity is minted under
% any handle.
v1 = patchGeometryRow();
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyTableRowCarryNote(testCase, out);
verifyEqual(testCase, numel(out.migrated), 1, 'the v1 row, alone');
verifyEqual(testCase, out.summary.quarantine_count, 0);
d = out.migrated{1};
verifyEqual(testCase, char(d.get('document_class.class_name')), 'ontologyTableRow');
verifyEqual(testCase, char(did2.document.idOf(d)), 'otr_patch');
verifyEqual(testCase, d.get('ontologyTableRow.data'), v1.ontologyTableRow.data);
verifyEqual(testCase, nLeafJ(out.migrated, 'culture'), 0);
verifyEqual(testCase, nLeafJ(out.migrated, 'relative_time_reference'), 0);
end

% ==== ontology_table_row: the C. elegans CULTIVATION PLATE is not a patch ===

function otr = cultivationPlateRow()
%CULTIVATIONPLATEROW The JH C. elegans cultivation-plate table
%   (+setup/+conv/+haley/doImport.m:179-201), which is NOT the bacterial-patch
%   geometry table and must not be migrated as one.
%
%   THE THREE SIGNATURE KEYS ARE THE POINT, and they are corpus-proven (the
%   patch map fires on them today). The cultivation table earns all three:
%
%     BacterialOD600TargetAtSeeding  <- doImport.m:100 `growthOD600`. The
%         dictionary maps THREE columns -- patchOD600, growthOD600, OD600 --
%         to the ONE term "EMPTY:bacterial OD600 (target) at seeding", and a
%         `data` key is shortName(term), so all three are the same key.
%     BacterialPatchIdentifier       <- doImport.m:192 `patchID`, set to the
%         CONSTANT '0001' for every cultivation-plate row.
%     BacterialPatchDocumentIdentifier -- absent, as on the geometry table.
%
%   What it does NOT have is patch GEOMETRY: no radius, no circularity, no
%   centre. That is the discriminator.
%
%   The plate-level column keys below are DERIVED from the dictionary's term
%   labels, NOT verified -- `ndi.ontology.lookup` (ndi-ontology-matlab) is not
%   in this repo, so shortName cannot be evaluated here. Nothing this test
%   asserts depends on their spelling: they are filler that makes the row the
%   right WIDTH, and the dispatch turns only on the four keys named above.
keys = {'ExperimentSessionIdentifier', 'CElegansAssayPhase', ...
    'BacterialPlateIdentifier', 'BacterialPatchIdentifier', ...
    'BacterialOD600TargetAtSeeding', 'BacterialPatchVolume', ...
    'BacterialOD600Measurement', 'BacterialColonyFormingUnitsCFUMeasurement', ...
    'AmbientTemperature', 'CElegansBehavioralAssay_PlateOrArenaDiameter'};
data = struct();
data.ExperimentSessionIdentifier = '0001';
data.CElegansAssayPhase = 'cultivation';
data.BacterialPlateIdentifier = '0901';
data.BacterialPatchIdentifier = '0001';        % constant, doImport.m:192
data.BacterialOD600TargetAtSeeding = 1.0;      % `growthOD600`
data.BacterialPatchVolume = 200;               % `lawnVolume`, doImport.m:193
data.BacterialOD600Measurement = 0.98;         % `OD600Real` -- currently dropped
data.BacterialColonyFormingUnitsCFUMeasurement = 1.96e9;   % `CFU` -- dropped
data.AmbientTemperature = 20;                  % `temp` -- dropped
data.CElegansBehavioralAssay_PlateOrArenaDiameter = 90;    % dropped
nodes = strjoin(repmat({'EMPTY:0'}, 1, numel(keys)), ',');
otr = struct();
otr.document_class = struct('class_name', 'ontologyTableRow', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
otr.depends_on = struct('name', {}, 'value', {});
otr.base = struct('id', 'otr_cultivation', 'session_id', 'sess_1', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
otr.ontologyTableRow = struct('variableNames', strjoin(keys, ','), ...
    'names', strjoin(keys, ','), 'ontologyNodes', nodes, 'data', data);
end

function testCultivationPlateIsNotMigratedAsABacterialPatch(testCase)
%TESTCULTIVATIONPLATEISNOTMIGRATEDASABACTERIALPATCH Regression for a live loss.
%
%   `isPatchGeometryTable` used to be three clauses, and the cultivation-plate
%   table satisfied all three (see cultivationPlateRow). Every cultivation
%   plate was therefore minted as a bacterial-patch SUBJECT -- with
%   local_identifier '0001', the same string on every such row in the corpus --
%   and read against a 6-measure enumeration it does not have: of the REAL
%   table's 22 columns, 2 were carried, 1 was spent as the identity, and 19 were
%   dropped in silence. (The fixture below is a 10-column stand-in; only the
%   four dispatch-relevant keys have to be exact.)
%
%   With no `subject_id` dependency on the source document (the NDI
%   ontologyTableRow template declares only `document_id`), the row is carried
%   whole as v1 -- as every row is since [table rows carried as v1] (Jess
%   Haley, 2026-10-30) -- with a carry-026 note.
v1 = cultivationPlateRow();
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyTableRowCarryNote(testCase, out);
verifyEqual(testCase, numel(out.migrated), 1, ...
    'the cultivation plate was fanned out instead of passed through');
d = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(d), 'ontologyTableRow');
verifyEqual(testCase, did2.document.idOf(d), 'otr_cultivation');
bc = out.summary.by_class;
% NOT a patch: no minted subject, and none of the geometry-map outputs
% #88: by_class counts raw classes, so the leaves are counted directly
verifyEqual(testCase, nLeafJ(out.migrated, 'culture'), 0, ...
    'a cultivation plate was minted as a bacterial-patch subject');
verifyEqual(testCase, nLeafJ(out.migrated, 'observation+concentration'), 0);
verifyEqual(testCase, nLeafJ(out.migrated, 'observation+volume'), 0);
verifyEqual(testCase, nLeafJ(out.migrated, 'relative_time_reference'), 0);
verifyFalse(testCase, isfield(bc, 'entity'));
% and nothing was quarantined to achieve that
verifyEmpty(testCase, out.quarantine);
end

% ==== deferred stimulus_bath -> manipulation valued by its formulation =====

function testDeferredBathIsAManipulationValuedByItsFormulation(testCase)
% A stimulus_bath defers per-document (needsSessionContext). At V_eta the
% resolveDeferredBaths pass assembles it (D8 retired the `bath` /
% `pharmacological_manipulation` family) as a `manipulation` whose value kind
% is `formulation` and whose value is the bath's formulation document, through
% `value_id`: "A bath is a manipulation whose value is the formulation
% (pointed at through `value_id`), not a dose; a dose always has an amount"
% (Jess Haley, 2026-10-21; did-schema V_eta_go_forward_class_audit.md).
% INVERTED from testDeferredBathBecomesDoseManipulation, which asserted a
% `dose_manipulation` naming its formulation by `formulation_id`: that dose had
% an empty `dose.value`, which the value rule (`value_inline_or_body`,
% did-schema data_body AMENDMENT 5) refuses.
subjId = 'aabb1122ccdd3344_5500000000000001';
stimId = 'aabb1122ccdd3344_5500000000000002';

elem = struct();
elem.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
elem.depends_on = struct('name', {'subject_id'}, 'value', {subjId});
elem.base = struct('id', stimId, 'session_id', 'aabb1122ccdd3344_9900aabbccddeeff', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
% base.name '': what ndi.element/newdocument writes (NDI-matlab main 441530d0,
% +ndi/element.m newdocument sets element.* only); a non-empty one is carried
% since [element name and reference stored apart] (+migrators_j/element.m)
% a stimulator element is an ndi.probe.timeseries.stimulator (NDI
% probetype2object.json): [element types have no default] makes a probe type a
% device only on an ndi.probe.* class (Jess Haley, 2026-10-26)
elem.element = struct('ndi_element_class', 'ndi.probe.timeseries.stimulator', 'name', 'stim', ...
    'reference', 1, 'type', 'stimulator', 'direct', 0);

bath = struct();
bath.document_class = struct('class_name', 'stimulus_bath', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid', 'class_version', '1.0.0')]);
bath.depends_on = struct('name', {'stimulus_element_id'}, 'value', {stimId});
bath.base = struct('id', 'aabb1122ccdd3344_5500000000000004', ...
    'session_id', 'aabb1122ccdd3344_9900aabbccddeeff', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
bath.epochid = struct('epochid', 'epoch_t00001');
bath.stimulus_bath = struct( ...
    'location', struct('ontologyNode', 'uberon:0001017', 'name', 'CNS'), ...
    'mixture_table', 'chebi:6904,muscimol,5,,mM');

% the stimulator's clock record for the bath's epoch: without one the bath
% is carried, carry-157 ([one-reading quick answers] Q2;
% testDeferredBathWithNoClockRecordIsCarried)
ee = stimulatorEpochDoc(stimId, 'aabb1122ccdd3344_9900aabbccddeeff', 'epoch_t00001', ...
    'aabb1122ccdd3344_5500000000000005');
out = did2.convert.v1_to_v2({jsonencode(elem), jsonencode(ee), jsonencode(bath)}, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyTrue(testCase, any(arrayfun(@(q) strcmp(q.class_name, 'stimulus_bath'), ...
    out.quarantine)), 'stimulus_bath was not deferred');

out = did2.convert.resolveDeferredBaths(out, 'Validate', false, ...
    'TargetVersion', 'did_v2');

% a manipulation valued by its formulation; never a dose, never the retired `bath`
verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+formulation'), 1, ...
    'no formulation-valued manipulation produced');
verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+dose'), 0, ...
    'a bath is not a dose (a dose always has an amount)');
verifyFalse(testCase, isfield(out.summary.by_class, 'bath'), ...
    'retired `bath` class must not be emitted at V_eta');
for k = 1:numel(out.quarantine)
    verifyEmpty(testCase, regexp(out.quarantine(k).reason, ...
        'needsSessionContext|NDI layer|class "bath"', 'once'), ...
        sprintf('bath left unresolved: %s', out.quarantine(k).reason));
end

m = firstOfClassJ(out.migrated, 'manipulation+formulation');
verifyNotEmpty(testCase, m);
if isempty(m); return; end
verifyEqual(testCase, m.get('document_class.class_name'), 'manipulation');
verifyEqual(testCase, did2.document.idOf(m), 'aabb1122ccdd3344_5500000000000004', ...
    'the bath keeps the stimulus_bath id');
% about the region part of its location (CNS), part_of the subject
% (regionKindJ below)
verifyNotEqual(testCase, depVal(m, 'entity_id'), subjId);
verifyNotEmpty(testCase, depVal(m, 'time_reference_id'));
verifyEmpty(testCase, depVal(m, 'formulation_id'), ...
    'the formulation is the value (value_id), not a dose''s formulation_id');
% INVERTED 2026-10-30: the variable is the general bath-solution term, not the
% first mixture row (Decided by Jess Haley, 2026-10-26 [bath is two
% statements]; 2026-10-27 [bath solution minted]); the formulation is the value
verifyEqual(testCase, char(m.get('variable').node), 'EMPTY:0000409');
verifyEqual(testCase, char(m.get('variable').name), 'bath solution');
% its value is the formulation document, through value_id; its own value is empty
formId = depVal(m, 'value_id');
verifyNotEmpty(testCase, formId, 'the bath must take its value through value_id');
form = []; chem = [];
for k = 1:numel(out.migrated)
    if strcmp(did2.document.idOf(out.migrated{k}), formId); form = out.migrated{k}; end
end
verifyNotEmpty(testCase, form);
if ~isempty(form)
    verifyEqual(testCase, form.get('document_class.class_name'), 'formulation');
    chemId = depVal(form, 'ingredient_id');
    for k = 1:numel(out.migrated)
        if strcmp(did2.document.idOf(out.migrated{k}), chemId); chem = out.migrated{k}; end
    end
    % the mixture row's amount rides on the formulation's ingredient entry
    verifyEqual(testCase, did2.unittest.helpers.valueCell(form).ingredients(1).concentration.source_numeric, 5);
end
verifyNotEmpty(testCase, chem, 'the formulation must name its chemical');
if ~isempty(chem)
    verifyEqual(testCase, did2.unittest.helpers.valueCell(chem).substance.name, 'muscimol');
end
% the anchor is an ordinal relative_time_reference (#88; it was a
% session_relative_reference with relation 'during')
did2.unittest.helpers.verifyTimesWritten(testCase, out.migrated);
anchor = firstOfClassJ(did2.unittest.helpers.viewResultTimes(out).migrated, 'relative_time_reference');
verifyNotEmpty(testCase, anchor);
rel = anchor.get('relative_time_reference.value').relation;
verifyEqual(testCase, rel.name, 'intervalDuring');
% INVERTED 2026-11-19 ([site scaffolding not a loss] (2), [region part ids
% computed], VH-Lab/DID-matlab #488): the bath at an anatomical location is
% about that location's region part, written in its final shape (not dropped,
% and no longer a site observation for NDI's second pass to promote)
kind = regionKindJ(testCase, out.migrated, subjId, m);
verifyEqual(testCase, did2.unittest.helpers.valueCell(kind).name, 'CNS');
end

function testDeferredGenericBathHasNoLocationObservation(testCase)
% "A statement about the whole subject (a whole-prep or whole-slice bath, i.e.
% the generic 'bath' location NCIm:C0179246) targets the subject" (Jess Haley,
% 2026-10-21): the generic bath is no site on the subject, so no `anatomical
% location` observation is emitted and the NDI second pass has nothing to
% promote. Dabrowska writes this location on every bath
% (dabrowska_bathtargets.json), with the name 'Baths, Water, Laboratory'.
subjId = 'aabb1122ccdd3344_5500000000000011';
stimId = 'aabb1122ccdd3344_5500000000000012';
elem = struct();
elem.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
elem.depends_on = struct('name', {'subject_id'}, 'value', {subjId});
elem.base = struct('id', stimId, 'session_id', 'aabb1122ccdd3344_9900aabbccddeeff', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
% base.name '': what ndi.element/newdocument writes (NDI-matlab main 441530d0,
% +ndi/element.m newdocument sets element.* only); a non-empty one is carried
% since [element name and reference stored apart] (+migrators_j/element.m)
% a stimulator element is an ndi.probe.timeseries.stimulator (NDI
% probetype2object.json): [element types have no default] makes a probe type a
% device only on an ndi.probe.* class (Jess Haley, 2026-10-26)
elem.element = struct('ndi_element_class', 'ndi.probe.timeseries.stimulator', 'name', 'bath_x', ...
    'reference', 1, 'type', 'stimulator', 'direct', 0);
for loc = {struct('ontologyNode', 'NCIm:C0179246', 'name', 'Baths, Water, Laboratory'), ...
           struct('ontologyNode', '', 'name', 'bath')}
    bath = struct();
    bath.document_class = struct('class_name', 'stimulus_bath', 'class_version', '1.0.0', ...
        'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                          struct('class_name', 'epochid', 'class_version', '1.0.0')]);
    bath.depends_on = struct('name', {'stimulus_element_id'}, 'value', {stimId});
    bath.base = struct('id', 'aabb1122ccdd3344_5500000000000014', ...
        'session_id', 'aabb1122ccdd3344_9900aabbccddeeff', ...
        'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
    bath.epochid = struct('epochid', 'epoch_t00001');
    bath.stimulus_bath = struct('location', loc{1}, ...
        'mixture_table', 'chebi:6904,muscimol,5,,mM');
    % its stimulator's clock record for the epoch ([one-reading quick
    % answers] Q2: without one the bath is carried)
    ee = stimulatorEpochDoc(stimId, 'aabb1122ccdd3344_9900aabbccddeeff', ...
        'epoch_t00001', 'aabb1122ccdd3344_5500000000000013');
    out = did2.convert.v1_to_v2({jsonencode(elem), jsonencode(ee), jsonencode(bath)}, ...
        'Validate', false, 'TargetVersion', 'did_v2');
    out = did2.convert.resolveDeferredBaths(out, 'Validate', false, ...
        'TargetVersion', 'did_v2');
    verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+formulation'), 1);
    verifyEmpty(testCase, firstOfClassJ(out.migrated, 'observation+term'), ...
        sprintf('the generic bath (%s) is no site on the subject', loc{1}.name));
    m = firstOfClassJ(out.migrated, 'manipulation+formulation');
    verifyEqual(testCase, depVal(m, 'entity_id'), subjId, ...
        'the generic bath is about the whole subject');
end
end

function ee = stimulatorEpochDoc(stimId, sessId, epochString, id)
%STIMULATOREPOCHDOC The stimulator's v1 element_epoch for EPOCHSTRING: its
%   clock record (+ndi/element.m), the shape
%   testDeferredBathKeepsItsStimulatorAndItsEpoch uses.
ee = struct();
ee.document_class = struct('class_name', 'element_epoch', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid', 'class_version', '1.0.0')]);
ee.depends_on = struct('name', {'element_id'}, 'value', {stimId});
ee.base = struct('id', id, 'session_id', sessId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
ee.epochid = struct('epochid', epochString);
ee.element_epoch = struct('epoch_clock', 'dev_local_time', 't0_t1', [0 10]);
end

function testDeferredBathWithNoClockRecordIsCarried(testCase)
% Decided by Jess Haley, 2026-10-26 [one-reading quick answers] Q2 (did-schema
% V_eta_go_forward_class_audit.md): "a bath epoch with no clock record, is
% carried as v1 instead of defaulting to `dev_local_time` ([no invented
% values])". Register row carry-157. The bath names epoch epoch_t00009; its
% stimulator has no element_epoch for it in the batch (it has one for another
% epoch), so the bath leaves the quarantine as its untouched v1 source,
% stamped did_v1, a passthrough, and noted. Nothing is assembled for it and
% nothing is anchored on 'dev_local_time'.
subjId = 'aabb1122ccdd3344_5500000000000031';
stimId = 'aabb1122ccdd3344_5500000000000032';
sessId = 'aabb1122ccdd3344_9900aabbccddeeff';
elem = struct();
elem.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
elem.depends_on = struct('name', {'subject_id'}, 'value', {subjId});
elem.base = struct('id', stimId, 'session_id', sessId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
elem.element = struct('ndi_element_class', 'ndi.probe.timeseries.stimulator', 'name', 'bath_z', ...
    'reference', 1, 'type', 'stimulator', 'direct', 0);
ee = stimulatorEpochDoc(stimId, sessId, 'epoch_t00001', 'aabb1122ccdd3344_5500000000000033');
bath = struct();
bath.document_class = struct('class_name', 'stimulus_bath', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid', 'class_version', '1.0.0')]);
bath.depends_on = struct('name', {'stimulus_element_id'}, 'value', {stimId});
bath.base = struct('id', 'aabb1122ccdd3344_5500000000000034', 'session_id', sessId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
bath.epochid = struct('epochid', 'epoch_t00009');
bath.stimulus_bath = struct( ...
    'location', struct('ontologyNode', 'NCIm:C0179246', 'name', 'Baths, Water, Laboratory'), ...
    'mixture_table', 'chebi:6904,muscimol,5,,mM');

out = did2.convert.v1_to_v2({jsonencode(elem), jsonencode(ee), jsonencode(bath)}, ...
    'Validate', false, 'TargetVersion', 'did_v2');
nPassBefore = numel(out.passthrough);
out = did2.convert.resolveDeferredBaths(out, 'Validate', false, 'TargetVersion', 'did_v2');
rep = out.deferred_bath_resolution;
verifyEqual(testCase, rep.deferred_baths_seen, 1);
verifyEqual(testCase, rep.baths_carried_no_clock, 1);
verifyEqual(testCase, rep.baths_resolved, 0, 'assembled on an invented clock');
verifyEqual(testCase, rep.bath_clocks_defaulted, 0);
verifyEmpty(testCase, out.deferred_bath_anchors, 'an anchor was handed on');
verifyFalse(testCase, any(arrayfun(@(q) strcmp(q.class_name, 'stimulus_bath'), ...
    out.quarantine)), 'the bath stayed quarantined');
verifyEqual(testCase, nLeafJ(out.migrated, 'manipulation+formulation'), 0);
hit = [];
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), bath.base.id)
        hit = out.migrated{k}.toStruct();
    end
end
assertNotEmpty(testCase, hit, 'the bath was not carried');
verifyEqual(testCase, hit.document_class.schema_version, 'did_v1');
verifyEqual(testCase, hit.epochid.epochid, 'epoch_t00009');
verifyEqual(testCase, numel(out.passthrough), nPassBefore + 1, 'no passthrough record');
verifyEqual(testCase, out.summary.passthrough_count, numel(out.passthrough));
n = out.summary.migration_notes.carried_as_v1;
ix = find(strcmp(n.ids, bath.base.id), 1);
assertNotEmpty(testCase, ix, 'no carried_as_v1 note for the bath');
verifyTrue(testCase, startsWith(n.details{ix}, ['[carry-157] needs_mapping: epoch ' ...
    '"epoch_t00009" has no clock record for its stimulator']), n.details{ix});
verifyTrue(testCase, any(strcmp(n.register_rows, 'carry-157')));
end

function testDeferredBathTakesItsClockFromTheIngestedEpochTable(testCase)
% Decided by Jess Haley, 2026-12-18 [bath clock from the ingested epoch table]
% (did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#701): a bath
% takes its clock as a stimulus presentation does, a clock record, then the
% ingested epoch table of the daq system whose probe map names the element.
% The fixture of testDeferredBathWithNoClockRecordIsCarried (no element_epoch
% of the stimulator for the bath's epoch) with the stimulator's daq system
% ingested, in the shapes NDI-matlab's TestMigrateLocalEta reads from B.zip:
% the epochfiles_ingested of epoch_t00009 whose epochprobemap names the
% stimulator (name, reference, type), its daqsystem, and that reader's
% daqreader_mfdaq_epochdata_ingested naming dev_local_time and
% exp_global_time. The bath is assembled on dev_local_time (NDI's
% bodyResolver rule: 'dev_local_time' when a table names it), not carried.
[out, bathId] = ingestedClockBath(testCase, 'table');
rep = out.deferred_bath_resolution;
verifyEqual(testCase, rep.deferred_baths_seen, 1);
verifyEqual(testCase, rep.baths_carried_no_clock, 0, 'carried although the table gives a clock');
verifyEqual(testCase, rep.baths_resolved, 1);
verifyEqual(testCase, rep.bath_clocks_from_epochtable, 1);
verifyEqual(testCase, rep.bath_clocks_from_element_epoch, 0);
verifyEqual(testCase, rep.bath_clocks_defaulted, 0);
a = out.deferred_bath_anchors;
assertEqual(testCase, numel(a), 1);
verifyEqual(testCase, a.epoch_string, 'epoch_t00009');
verifyEqual(testCase, a.epoch_clock, 'dev_local_time');
verifyEqual(testCase, a.bath_id, bathId);
verifyFalse(testCase, any(arrayfun(@(q) strcmp(q.class_name, 'stimulus_bath'), ...
    out.quarantine)), 'the bath stayed quarantined');
end

function testDeferredBathClockRecordWinsOverTheIngestedEpochTable(testCase)
% [bath clock from the ingested epoch table] (Jess Haley, 2026-12-18): the
% clock record comes first. The stimulator's element_epoch names
% dev_local_time; the table names only exp_global_time; the clock is the
% record's.
out = ingestedClockBath(testCase, 'record');
rep = out.deferred_bath_resolution;
verifyEqual(testCase, rep.bath_clocks_from_element_epoch, 1);
verifyEqual(testCase, rep.bath_clocks_from_epochtable, 0);
a = out.deferred_bath_anchors;
assertEqual(testCase, numel(a), 1);
verifyEqual(testCase, a.epoch_clock, 'dev_local_time');
end

function testDeferredBathIngestedTableMustNameItsStimulator(testCase)
% [bath clock from the ingested epoch table] (Jess Haley, 2026-12-18), read
% as NDI's bodyResolver reads it: the probe-map row must name the
% stimulator's name, reference and type, in the stimulator's own session.
% A table reached through a row naming another reference, or an
% epochfiles_ingested of another session, gives no clock, and the bath is
% carried (carry-157) as before.
for variant = {'other_reference', 'other_session'}
    out = ingestedClockBath(testCase, variant{1});
    rep = out.deferred_bath_resolution;
    verifyEqual(testCase, rep.baths_carried_no_clock, 1, variant{1});
    verifyEqual(testCase, rep.bath_clocks_from_epochtable, 0, variant{1});
    verifyEmpty(testCase, out.deferred_bath_anchors, variant{1});
end
end

function [out, bathId] = ingestedClockBath(testCase, variant, withSession) %#ok<INUSL>
%INGESTEDCLOCKBATH A deferred bath on epoch_t00009 whose stimulator has no
%   element_epoch for it (VARIANT 'record': it has one, on dev_local_time),
%   and its daq system ingested; run through v1_to_v2 and resolveDeferredBaths.
%   WITHSESSION (default false) adds the v1 `session` document, as every real
%   session holds one: did2.convert.epochMint mints an epoch only for a
%   session whose document is in the batch (skipped_no_session_document), and
%   did2.convert.resolveEpochProbemap reads an ingested archive only for an
%   epoch that exists (refused_no_epoch). Without it the archive is never
%   read (epoch_clock_archives_read 0, DID-matlab #717 at 22ee8375).
if nargin < 3
    withSession = false;
end
subjId = 'aabb1122ccdd3344_5500000000000071';
stimId = 'aabb1122ccdd3344_5500000000000072';
sessId = 'aabb1122ccdd3344_9900aabbccddeeff';
navId  = 'aabb1122ccdd3344_5500000000000075';
readId = 'aabb1122ccdd3344_5500000000000076';
sysId  = 'aabb1122ccdd3344_5500000000000077';
efiId  = 'aabb1122ccdd3344_5500000000000078';
ingId  = 'aabb1122ccdd3344_5500000000000079';
bathId = 'aabb1122ccdd3344_5500000000000074';
baseSuper = struct('class_name', 'base', 'class_version', '1.0.0');
cls = @(name, supers) struct('class_name', name, 'class_version', '1.0.0', ...
    'superclasses', supers);
base = @(id, name, sid) struct('id', id, 'session_id', sid, 'name', name, ...
    'datestamp', '2024-06-01T12:00:00.000Z');
elem = struct();
elem.document_class = cls('element', baseSuper);
elem.depends_on = struct('name', {'subject_id'}, 'value', {subjId});
elem.base = base(stimId, '', sessId);
elem.element = struct('ndi_element_class', 'ndi.probe.timeseries.stimulator', 'name', 'bath_t', ...
    'reference', 1, 'type', 'stimulator', 'direct', 0);
nav = struct();
nav.document_class = cls('filenavigator', baseSuper);
nav.depends_on = struct('name', {}, 'value', {});
nav.base = base(navId, '', sessId);
nav.filenavigator = struct('ndi_filenavigator_class', 'ndi.file.navigator.epochdir', ...
    'fileparameters', '{ ''.*\.smr\>'' }', ...
    'epochprobemap_class', 'ndi.epoch.epochprobemap_daqsystem', ...
    'epochprobemap_fileparameters', '');
rd = struct();
rd.document_class = cls('daqreader', baseSuper);
rd.depends_on = struct('name', {}, 'value', {});
rd.base = base(readId, '', sessId);
rd.daqreader = struct('ndi_daqreader_class', 'ndi.daq.reader.mfdaq.cedspike2');
sys = struct();
sys.document_class = cls('daqsystem', baseSuper);
sys.depends_on = struct('name', {'filenavigator_id', 'daqreader_id', 'daqmetadatareader_id'}, ...
    'value', {navId, readId, ''});
sys.base = base(sysId, 'stim_daq', sessId);
sys.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
rowName = 'bath_t'; rowRef = '1'; rowType = 'stimulator'; efiSession = sessId;
switch variant
    case 'other_reference'
        rowRef = '2';
    case 'other_session'
        efiSession = 'aabb1122ccdd3344_9900aabbccddee00';
end
efi = struct();
efi.document_class = cls('epochfiles_ingested', baseSuper);
efi.depends_on = struct('name', {'filenavigator_id'}, 'value', {navId});
efi.base = base(efiId, '', efiSession);
efi.epochfiles_ingested = struct('epoch_id', 'epoch_t00009', ...
    'files', {{'epochid://epoch_t00009', '/a/path/epoch_t00009/data.smr'}}, ...
    'epochprobemap', sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
    '%s\t%s\t%s\tstim_daq:mk1\tanimalA\n'], rowName, rowRef, rowType));
clocks = {'dev_local_time', 'exp_global_time'};
if strcmp(variant, 'record')
    clocks = {'exp_global_time'};
end
ing = struct();
ing.document_class = cls('daqreader_mfdaq_epochdata_ingested', [baseSuper, ...
    struct('class_name', 'epochid', 'class_version', '1.0.0'), ...
    struct('class_name', 'daqreader_epochdata_ingested', 'class_version', '1.0.0')]);
ing.depends_on = struct('name', {'daqreader_id'}, 'value', {readId});
ing.base = base(ingId, '', sessId);
ing.epochid = struct('epochid', 'epoch_t00009');
ing.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {clocks}, 't0_t1', [0 100]));
ing.daqreader_mfdaq_epochdata_ingested = struct('parameters', ...
    struct('sample_analog_segment', 1e6, 'sample_digital_segment', 1e7));
bath = struct();
bath.document_class = cls('stimulus_bath', [baseSuper, ...
    struct('class_name', 'epochid', 'class_version', '1.0.0')]);
bath.depends_on = struct('name', {'stimulus_element_id'}, 'value', {stimId});
bath.base = base(bathId, '', sessId);
bath.epochid = struct('epochid', 'epoch_t00009');
bath.stimulus_bath = struct( ...
    'location', struct('ontologyNode', 'NCIm:C0179246', 'name', 'Baths, Water, Laboratory'), ...
    'mixture_table', 'chebi:6904,muscimol,5,,mM');
bodies = {jsonencode(elem), jsonencode(nav), jsonencode(rd), jsonencode(sys), ...
    jsonencode(efi), jsonencode(ing), jsonencode(bath)};
if withSession
    % the session document: its own id, the session's id as base.session_id
    % (NDI mints them apart, as in the corpora)
    ses = struct();
    ses.document_class = cls('session', baseSuper);
    ses.depends_on = struct('name', {}, 'value', {});
    ses.base = base('aabb1122ccdd3344_550000000000007b', '', sessId);
    ses.session = struct('reference', 'exp_ingested_bath');
    bodies = [{jsonencode(ses)}, bodies];
end
if strcmp(variant, 'record')
    bodies{end+1} = jsonencode(stimulatorEpochDoc(stimId, sessId, 'epoch_t00009', ...
        'aabb1122ccdd3344_550000000000007a'));
end
out = did2.convert.v1_to_v2(bodies, 'Validate', false, 'TargetVersion', 'did_v2');
out = did2.convert.resolveDeferredBaths(out, 'Validate', false, 'TargetVersion', 'did_v2');
end

function testABathOnAnIngestedTableClockWaitsForItsEpochsTime(testCase)
% [bath clock from the ingested epoch table] (Jess Haley, 2026-12-18) with
% [a bath on an epoch names the epoch's time on its clock] (R4, 2026-12-02):
% a bath whose clock is its ingested epoch table's names the epoch's time on
% that clock, and resolveEpochProbemap mints that time from the ingested
% archive, after epochMint. Corpus run 50704017720 (Dab): all 353 such baths
% were carried under carry-157 ("has no one time on its clock
% dev_local_time"), because epochMint's bath step ran before the time
% existed. epochMint now leaves the bath waiting, and resolveEpochProbemap
% re-points it once the time is minted.
[out, bathId] = ingestedClockBath(testCase, 'table', true);
out = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
rep = out.epoch_mint;
verifyEqual(testCase, rep.bath_anchors_handed_over, 1);
verifyEqual(testCase, rep.bath_anchors_carried_no_epoch_time, 0, ...
    'carried before the epoch''s ingested time was minted');
verifyEqual(testCase, rep.bath_anchors_waiting_for_ingested_times, 1);
assertEqual(testCase, numel(out.bath_anchors_waiting), 1);
verifyEqual(testCase, out.bath_anchors_waiting.bath_id, bathId);
out = did2.convert.resolveEpochProbemap(out, 'Validate', false, 'TargetVersion', 'did_v2');
p = out.epoch_probemap_fold;
% what the pass did with the epoch's ingested archive, for a failure's reading
why = sprintf(['epoch_mint: epochs_minted %d, skipped_no_session_document %d; ' ...
    'epoch_probemap_fold: epochfiles_ingested_seen %d, refused_no_epoch %d, ' ...
    'epoch_clock_archives_read %d, ' ...
    'epoch_clocks_stated %d, epoch_clock_references_minted %d, ' ...
    'epoch_clock_references_emitted %d, ' ...
    'epoch_clock_references_named_by_waiting_baths %d, waiting_baths_seen %d, ' ...
    'waiting_baths_on_epoch_time %d, waiting_baths_carried_no_epoch_time %d'], ...
    rep.epochs_minted, rep.skipped_no_session_document, ...
    p.epochfiles_ingested_seen, p.refused_no_epoch, ...
    p.epoch_clock_archives_read, p.epoch_clocks_stated, ...
    p.epoch_clock_references_minted, p.epoch_clock_references_emitted, ...
    p.epoch_clock_references_named_by_waiting_baths, p.waiting_baths_seen, ...
    p.waiting_baths_on_epoch_time, p.waiting_baths_carried_no_epoch_time);
verifyEqual(testCase, p.waiting_baths_seen, 1, why);
verifyEqual(testCase, p.waiting_baths_on_epoch_time, 1, ['the bath was not re-pointed. ' why]);
verifyEqual(testCase, p.waiting_baths_carried_no_epoch_time, 0, why);
verifyEmpty(testCase, out.bath_anchors_waiting, 'a bath is still waiting');
m = firstOfClassJ(out.migrated, 'manipulation+formulation');
assertNotEmpty(testCase, m, 'the bath left the batch');
tid = depVal(m, 'time_reference_id');
t = [];
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), tid); t = out.migrated{k}; end
end
assertNotEmpty(testCase, t, 'the bath names no time in the batch');
epochId = '';
for k = 1:numel(rep.epoch_index)
    if strcmp(rep.epoch_index(k).local_identifier, 'epoch_t00009')
        epochId = char(rep.epoch_index(k).epoch_document_id);
    end
end
verifyEqual(testCase, depVal(t, 'frame_id'), epochId, 'the bath does not name its epoch''s time');
% the round trip reads the whole bath: resolveDeferredBaths' row of what it
% became, its context the epoch's time and the epoch once re-pointed
assertTrue(testCase, isfield(out, 'batch_pass_outputs'), 'no batch_pass_outputs');
row = out.batch_pass_outputs(strcmp({out.batch_pass_outputs.id}, bathId));
assertEqual(testCase, numel(row), 1, 'no batch_pass_outputs row for the bath');
verifyTrue(testCase, ismember(char(did2.document.idOf(m)), row.output_ids), ...
    'the manipulation is not among what the bath became');
verifyEqual(testCase, sort(row.context_ids), sort({tid, epochId}), ...
    'the context is not the epoch''s time and the epoch');
end

function testAWaitingBathWithNoTimeIsCarried(testCase)
% The bath waits for the time resolveEpochProbemap mints; when its epoch
% still holds no one time on its clock after that, it is carried whole as v1
% under carry-157, as before ([a bath on an epoch names the epoch's time on
% its clock], R4). Here epochMint's bath step is run on the waiting bath with
% no ingested time minted.
[out, bathId] = ingestedClockBath(testCase, 'table', true);
out = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
assertEqual(testCase, numel(out.bath_anchors_waiting), 1);
mintReport = out.epoch_mint;
[out, b] = did2.convert.epochMint(out, 'BathAnchorsOnly', true, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, b.bath_anchors_handed_over, 1);
verifyEqual(testCase, b.bath_anchors_carried_no_epoch_time, 1);
verifyEqual(testCase, b.bath_anchors_waiting_for_ingested_times, 0, 'a bath waited twice');
verifyEqual(testCase, out.epoch_mint, mintReport, 'the bath step rewrote the pass''s report');
verifyEmpty(testCase, out.bath_anchors_waiting);
carried = false;
for k = 1:numel(out.migrated)
    d = out.migrated{k}.toStruct();
    if strcmp(char(did2.document.idOf(d)), bathId)
        carried = strcmp(d.document_class.schema_version, 'did_v1');
    end
end
verifyTrue(testCase, carried, 'the bath is not carried whole as v1');
verifyEmpty(testCase, firstOfClassJ(out.migrated, 'manipulation+formulation'), ...
    'the carried bath''s manipulation stayed');
end

function testDeferredBathKeepsItsStimulatorAndItsEpoch(testCase)
% Decided by Jess Haley, 2026-10-27 [one bath shape] (did-schema
% V_eta_go_forward_class_audit.md): DID's bath step keeps the bath's link to
% its stimulator and to its epoch, in the shape NDI-matlab's
% ndi.migrate.internal.stimulusBathToBath writes: the stimulator is the
% manipulation's `instrument_id`, and the anchor, built "during the session",
% is re-pointed at the epoch entity once epochMint holds it (NDI's
% epochAnchorFold), with the stimulator's clock, its id preserved.
subjId = 'aabb1122ccdd3344_5500000000000021';
stimId = 'aabb1122ccdd3344_5500000000000022';
sessId = 'aabb1122ccdd3344_9900aabbccddeeff';
epochId = 'aabb1122ccdd3344_55000000000000e1';
elem = struct();
elem.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
elem.depends_on = struct('name', {'subject_id'}, 'value', {subjId});
elem.base = struct('id', stimId, 'session_id', sessId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
% base.name '': what ndi.element/newdocument writes (NDI-matlab main 441530d0,
% +ndi/element.m newdocument sets element.* only); a non-empty one is carried
% since [element name and reference stored apart] (+migrators_j/element.m)
elem.element = struct('ndi_element_class', 'ndi.probe.timeseries.stimulator', 'name', 'bath_y', ...
    'reference', 1, 'type', 'stimulator', 'direct', 0);
% the stimulator's element_epoch for that epoch: its clock (+ndi/element.m)
ee = struct();
ee.document_class = struct('class_name', 'element_epoch', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid', 'class_version', '1.0.0')]);
ee.depends_on = struct('name', {'element_id'}, 'value', {stimId});
ee.base = struct('id', 'aabb1122ccdd3344_5500000000000023', 'session_id', sessId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
ee.epochid = struct('epochid', 'epoch_t00007');
ee.element_epoch = struct('epoch_clock', 'dev_local_time', 't0_t1', [0 10]);
bath = struct();
bath.document_class = struct('class_name', 'stimulus_bath', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid', 'class_version', '1.0.0')]);
bath.depends_on = struct('name', {'stimulus_element_id'}, 'value', {stimId});
bath.base = struct('id', 'aabb1122ccdd3344_5500000000000024', 'session_id', sessId, ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
bath.epochid = struct('epochid', 'epoch_t00007');
bath.stimulus_bath = struct( ...
    'location', struct('ontologyNode', 'NCIm:C0179246', 'name', 'Baths, Water, Laboratory'), ...
    'mixture_table', 'chebi:6904,muscimol,5,,mM');

out = did2.convert.v1_to_v2({jsonencode(elem), jsonencode(ee), jsonencode(bath)}, ...
    'Validate', false, 'TargetVersion', 'did_v2');
out = did2.convert.resolveDeferredBaths(out, 'Validate', false, 'TargetVersion', 'did_v2');
rep = out.deferred_bath_resolution;
verifyEqual(testCase, rep.baths_resolved, 1);
verifyEqual(testCase, rep.baths_with_instrument, 1);
verifyEqual(testCase, rep.bath_anchors_handed_over, 1);
verifyEqual(testCase, rep.bath_clocks_from_element_epoch, 1, ...
    'the clock was not read off the stimulator''s element_epoch');
m = firstOfClassJ(out.migrated, 'manipulation+formulation');
assertNotEmpty(testCase, m);
% THE STIMULATOR LINK: instrument_id, as NDI's vetaBath ('InstrumentId')
verifyEqual(testCase, depVal(m, 'instrument_id'), stimId);
anchorId = depVal(m, 'time_reference_id');
a = out.deferred_bath_anchors;
assertEqual(testCase, numel(a), 1);
verifyEqual(testCase, a.anchor_id, anchorId);
verifyEqual(testCase, a.epoch_string, 'epoch_t00007');
verifyEqual(testCase, a.epoch_clock, 'dev_local_time');

% THE EPOCH: epochMint holds the epoch entity for (session, string) and
% re-points the anchor at it (an existing entity here: the find half)
epochType = did2.convert.registeredTerm( ...
    did2.build.vocabulary('entity_type', 'epoch'), 'recording epoch');
e = did2.build.document('entity', ...
    struct('type', epochType, 'local_identifier', 'epoch_t00007'), ...
    'Id', epochId, 'SessionId', sessId, ...
    'CreationTimestamp', '2024-06-01T12:00:00.000Z', 'Validate', false);
out.migrated{end+1} = did2.document(e);
% THE TIME MODEL: [a bath on an epoch names the epoch's time on its clock]
% (Decided by Jess Haley, 2026-12-02, R4): the epoch holds its time on
% dev_local_time (seconds from the epoch, did2.convert.epochTime), and
% the bath names that time in place of the session's; no anchor is
% re-pointed (today's relative_time_reference with referent_id the
% epoch is retired, [old time classes retire as the new value lands])
et = did2.convert.epochTime(epochId, 'dev_local_time', 0, 10, 'SessionId', sessId, ...
    'CreationTimestamp', '2024-06-01T12:00:00.000Z');
if isa(et, 'did2.document'); et = et.toStruct(); end
out.migrated{end+1} = did2.document(et);
out = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, out.epoch_mint.bath_anchors_handed_over, 1);
verifyEqual(testCase, out.epoch_mint.bath_anchors_on_epoch_time, 1);
m = firstOfClassJ(out.migrated, 'manipulation+formulation');
assertNotEmpty(testCase, m, 'the bath left the batch');
verifyEqual(testCase, depVal(m, 'time_reference_id'), char(did2.document.idOf(et)), ...
    'the bath does not name the epoch''s time');
viewed = did2.unittest.helpers.viewResultTimes(out).migrated;
anchor = [];
for k = 1:numel(viewed)
    if strcmp(did2.document.idOf(viewed{k}), char(did2.document.idOf(et))); anchor = viewed{k}; end
end
assertNotEmpty(testCase, anchor, 'the epoch''s time left the batch');
verifyEqual(testCase, depVal(anchor, 'referent_id'), epochId, 'the time is not on the epoch');
v = anchor.get('relative_time_reference.value');
did2.unittest.helpers.verifyClock(testCase, v.clock, 'dev_local_time');
end

% ============ metadata_editor -> dataset + entities + relations =========

function ds = allOfClassJ(migrated, className)
ds = {};
for k = 1:numel(migrated)
    if strcmp(migrated{k}.get('document_class.class_name'), className) ...
            || strcmp(did2.unittest.helpers.classKey(migrated{k}), className)
        ds{end+1} = migrated{k}; %#ok<AGROW>
    end
end
end

function v1 = metadataEditorDoc()
% A representative metadata_editor: the NDIMetaDataEditorApp `metadata_structure`
% blob (built by metadata_ds_core.convertDatasetInfoToDocument). Nested field
% names are PascalCase and are LEFT UNTOUCHED by universalRenames (only immediate
% block-field names are snake-cased), so the migrator reads them as-is.
v1 = struct();
v1.document_class = struct('class_name', 'metadata_editor', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', 'me_01', 'session_id', 'sess_09', ...
    'name', 'ds_meta', 'datestamp', '2024-06-01T12:00:00.000Z');
ms = struct();
ms.DatasetFullName = 'The Big Worm Dataset';
ms.DatasetShortName = 'BigWorm';
ms.VersionIdentifier = '1.0.0';
ms.Description = 'A dataset of worms.';
ms.License = 'CC-BY-4.0';
ms.ReleaseDate = '2024-01-15';
ms.VersionInnovation = 'first release';        % bucket 1 (dataset metadata) -> kept
ms.Keyword = {'worm', 'calcium imaging'};      % bucket 1 (repeatable) -> kept
ms.ExperimentalApproach = {'electrophysiology', 'behavior'};  % -> term assertions ([dataset form terms])
% two authors, both affiliated to the SAME organization (dedup to one org)
a1 = struct('givenName', 'Ada', 'familyName', 'Lovelace', ...
    'digitalIdentifier', struct('identifier', '0000-0001-2345-6789'), ...
    'contactInformation', struct('email', 'ada@example.org'), ...
    'affiliation', struct('memberOf', struct('fullName', 'Analytical Society')), ...
    'authorRole', '');   % a role is read by no migrator: since the raw-v1
                         % switch a stated one carries the form (testRawV1RoundTripSession)
a2 = struct('givenName', 'Alan', 'familyName', 'Turing', ...
    'digitalIdentifier', struct('identifier', ''), ...
    'contactInformation', struct('email', ''), ...
    'affiliation', struct('memberOf', struct('fullName', 'Analytical Society')), ...
    'authorRole', '');
ms.Author = [a1 a2];
ms.Funding = struct('funder', 'NIH', 'awardTitle', 'BRAIN Initiative', ...
    'awardNumber', 'R01-12345');
ms.RelatedPublication = struct('Publication', 'On Worms', 'DOI', '10.1/worm', ...
    'PMID', '123', 'PMCID', 'PMC9');
ms.FullDocumentation = 'https://example.org/docs';
ms.TechniquesEmployed = 'patch clamp';     % -> a Technique assertion, openMINDS term
% subjects: a non-empty list carries the form ([dataset form lists carried
% until homed], testANonEmptyFormListCarriesTheForm); none here
ms.Subjects = [];
v1.metadata_editor = struct('metadata_structure', ms);
end

function testANonEmptyFormListCarriesTheForm(testCase)
% [dataset form lists carried until homed] (Decided by Jess Haley, 2026-10-27,
% did-schema V_eta_go_forward_class_audit.md): a dataset form whose subject,
% species, strain or sex list is non-empty is carried whole as v1 with a
% needs-home register row (carry-105), not dropped.
lists = {'Subjects', struct('SubjectName', 'worm_1', 'BiologicalSexList', 'male'); ...
    'SpeciesList', struct('name', 'Caenorhabditis elegans', 'preferredOntologyIdentifier', 'NCBITaxon:6239'); ...
    'StrainList', struct('name', 'N2'); ...
    'BiologicalSexList', 'hermaphrodite'};
for k = 1:size(lists, 1)
    v1 = metadataEditorDoc();
    v1.metadata_editor.metadata_structure.(lists{k, 1}) = lists{k, 2};
    v1 = jsondecode(jsonencode(v1));
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    verifyTrue(testCase, contains(d, ['[carry-105] ' ...
        'awaiting_home: ' lists{k, 1}]), d);
end
% an empty list states nothing: the form converts
out = runJ(jsondecode(jsonencode(metadataEditorDoc())));
verifyEmpty(testCase, out.passthrough);
end

function testMetadataEditorDecomposes(testCase)
% UPDATED for did-schema #88: every thing the editor names is an `entity` with a
% type (dataset, person, organization, funding, publication, protocol); the
% dataset's and each person's own attributes become assertions ABOUT that
% entity (abbreviation, version number, version innovation, License, release
% date, Keyword; given name, family name, E-mail Address). The documentation
% link is a `protocol` entity (#88 has no web_resource). Experimental approach,
% techniques and subjects are still not stored (projections).
out = runJ(metadataEditorDoc());
m = out.migrated;
% 8 entities + 14 assertions + 8 relations
verifyEqual(testCase, numel(m), 30);   % + 3 dataset form term assertions ([dataset form terms])
verifyEqual(testCase, nLeafJ(m, 'dataset'), 1);
verifyEqual(testCase, nLeafJ(m, 'person'), 2);
verifyEqual(testCase, nLeafJ(m, 'organization'), 2);   % Analytical Society (deduped) + NIH
verifyEqual(testCase, nLeafJ(m, 'funding'), 1);
verifyEqual(testCase, nLeafJ(m, 'publication'), 1);
verifyEqual(testCase, nLeafJ(m, 'protocol'), 1);
verifyEqual(testCase, nLeafJ(m, 'directed_relation'), 8);
verifyEqual(testCase, out.summary.by_class.assertion, 14);
% no subject is minted and nothing about the editor's Subjects is asserted
verifyEqual(testCase, nLeafJ(m, 'organism'), 0);
ds = firstOfClassJ(m, 'dataset');
for k = 1:numel(m)
    if strcmp(m{k}.get('document_class.class_name'), 'assertion')
        verifyTrue(testCase, any(strcmp(depVal(m{k}, 'entity_id'), ...
            [{did2.document.idOf(ds)}, cellfun(@(p) did2.document.idOf(p), allOfClassJ(m, 'person'), ...
            'UniformOutput', false)])), 'an assertion is about something the editor named');
    end
end
end


function testMetadataEditorDatasetEntity(testCase)
% UPDATED for #88: the dataset is an entity (name, description) whose id is the
% session id, and its other attributes are assertions about it.
out = runJ(metadataEditorDoc());
ds = firstOfClassJ(out.migrated, 'dataset');
id = did2.document.idOf(ds);
verifyEqual(testCase, id, 'sess_09');
verifyEqual(testCase, ds.get('name'), 'The Big Worm Dataset');
verifyEqual(testCase, did2.unittest.helpers.notesOf(did2.document.blockOf(ds.documentProperties, 'entity')), ...
    'A dataset of worms.');   % `notes` ([one free-text field: notes])
verifyEqual(testCase, textAboutJ(out.migrated, id, 'Abbreviation'), {'BigWorm'});
verifyEqual(testCase, textAboutJ(out.migrated, id, 'version number'), {'1.0.0'});
% [version innovation is release notes] (Jess Haley, 2026-12-08): the variable
% is schema:releaseNotes, written with the registry's label when it holds one
rn = did2.convert.registeredTerm('schema:releaseNotes', 'version innovation');
verifyEqual(testCase, textAboutJ(out.migrated, id, rn.name), {'first release'});
lic = assertionAboutJ(out.migrated, id, 'License');
% [migrator writes the registry spelling] (Jess Haley, 2026-10-26): the SPDX id
% is the node, and a licence the registry holds carries the registry's label
verifyEqual(testCase, did2.unittest.helpers.valueCell(lic).node, 'spdx:CC-BY-4.0');
reg = did2.convert.registeredTerm('spdx:CC-BY-4.0', '');
if isempty(reg.name)
    verifyEqual(testCase, did2.unittest.helpers.valueCell(lic).name, 'CC-BY-4.0');
else
    verifyEqual(testCase, reg.name, 'Creative Commons Attribution 4.0 International');
    verifyEqual(testCase, did2.unittest.helpers.valueCell(lic).name, reg.name);
end
rd = assertionAboutJ(out.migrated, id, 'release date');
% either date leaf ([the date leaf becomes datetime], Jess Haley, 2026-12-03)
verifyEqual(testCase, did2.convert.dateText(did2.unittest.helpers.valueCell(rd)), '2024-01-15');
kw = textAboutJ(out.migrated, id, 'Keyword');
verifyEqual(testCase, sort(kw), {'calcium imaging', 'worm'});
% INVERTED 2026-10-26 (they were dropped as projections): [dataset form terms]
% (Jess Haley, 2026-10-25) -- term assertions about the dataset entity, each value
% a term of the binding's closed list
ea = assertionAboutJ(out.migrated, id, 'experimental approach');
assertNotEmpty(testCase, ea);
verifyTrue(testCase, startsWith(char(did2.unittest.helpers.valueCell(ea).node), 'ILX:'));
te = assertionAboutJ(out.migrated, id, 'Technique');
assertNotEmpty(testCase, te);
verifyEqual(testCase, char(did2.unittest.helpers.valueCell(te).node), 'openminds:technique/patchClamp');
end

function testADatasetFormValueOutsideTheClosedListCarriesTheForm(testCase)
% [dataset form terms]: "A form value that is not in the list carries the form
% whole as v1 rather than being dropped." Soph's "derivedData" is openMINDS's own
% id for semanticDataType derivedData, so it is in the list.
v1 = metadataEditorDoc();
v1.metadata_editor.metadata_structure.DataType = 'derivedData';
out = runJ(v1);
dt = assertionAboutJ(out.migrated, 'sess_09', 'Scientific Data Type');
assertNotEmpty(testCase, dt);
verifyEqual(testCase, char(did2.unittest.helpers.valueCell(dt).node), 'openminds:semanticDataType/derivedData');
v1.metadata_editor.metadata_structure.TechniquesEmployed = 'interpretive dance';
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, contains(d, 'interpretive dance'), d);
end


function testAFormFieldWithNoBindingInTheLoadedSchemaFailsLoudly(testCase)
% [pipeline defects are not carries] (Jess Haley, 2026-10-26, did-schema
% V_eta_go_forward_class_audit.md): a form field whose binding the LOADED
% SCHEMA lacks is a pipeline defect, not a fact about the v1 document. It used
% to carry the form whole as v1 (with no carry register row); now the run fails
% loudly, naming the missing binding. The schema here is a copy of the loaded
% one without its binding registry.
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
if isfile(fullfile(tmp, 'binding_registry_meta.json'))
    delete(fullfile(tmp, 'binding_registry_meta.json'));
end
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
v1 = metadataEditorDoc();
verifyError(testCase, @() did2.convert.migrators_j.metadata_editor(v1), ...
    'did2:convert:schemaTooOld');
try
    did2.convert.migrators_j.metadata_editor(v1);
catch err
    verifySubstring(testCase, err.message, 'loaded schema is too old');
    verifySubstring(testCase, err.message, 'EMPTY:0000356');   % ExperimentalApproach
end
% through the pipeline: a quarantine with that identifier, never a carry
out = runJ(v1);
assertEqual(testCase, numel(out.quarantine), 1);
verifyEqual(testCase, out.quarantine(1).identifier, 'did2:convert:schemaTooOld');
verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
    'a schema defect is not a carry');
end

function testMetadataEditorAuthorWithTwoAffiliationsGetsARelationEach(testCase)
% INVERTED 2026-10-28 from ...IsCarriedWholeAsV1 (the retired carry interim): Decided
% by Jess Haley, 2026-10-27 [one affiliation relation each] (did-schema
% V_eta_go_forward_class_audit.md, answers did-schema #148). An author with two
% affiliations (AuthorData.addAffiliation's struct array) gets one
% affiliated_with relation to each organization. Checked on the fixture shape
% and on the jsondecode shape; the round trip of a writer-shaped form with two
% affiliations is testRawV1RoundTripSession/testWriterFormsConvertAndRoundTrip.
two = struct('memberOf', {struct('fullName', 'Analytical Society'), ...
    struct('fullName', 'Royal Society')});
for viaJson = [false true]
    v1 = metadataEditorDoc();
    v1.metadata_editor.metadata_structure.Author(1).affiliation = two;
    if viaJson
        out = runJRoundTrip(v1);
    else
        out = runJ(v1);
    end
    verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
        'two affiliations are placed, not carried');
    orgs = allOfClassJ(out.migrated, 'organization');
    names = cellfun(@(o) o.get('name'), orgs, 'UniformOutput', false);
    verifyEqual(testCase, sum(strcmp(names, 'Royal Society')), 1);
    % author 1: Analytical Society + Royal Society; author 2: Analytical Society
    verifyEqual(testCase, countRelsByName(out.migrated, 'affiliated_with'), 3);
end
end

function testMetadataEditorEthicsAssessmentIsTheJurisdiction(testCase)
% Jess Haley 2026-10-22 [ethics assessment to jurisdiction]
% (V_eta_term_registry_plan.md): the editor's EthicsAssessment becomes an
% `ethics jurisdiction` (EMPTY:0000359) assertion about the dataset, through
% did2.convert.ethicsJurisdiction; the obsolete EMPTY:0000355 `ethics
% assessment` is never written. "EU compliant +" is the European Union with the
% "+" kept as a note; "US compliant" the United States. INVERTED 2026-10-25
% for "not required" (and any other value): it made no statement and was
% dropped; since [generic stage is lossless] / [partly placed is carried as
% v1] (Jess Haley) the whole metadata_editor document is carried as v1.
values = {'EU compliant', 'EU compliant +', 'US compliant', 'not required'};
nodes = {'wikidata:Q458', 'wikidata:Q458', 'wikidata:Q30', ''};
for k = 1:numel(values)
    v1 = metadataEditorDoc();
    v1.metadata_editor.metadata_structure.EthicsAssessment = values{k};
    out = runJ(v1);
    if isempty(nodes{k})
        verifyCarriedWholeAsV1(testCase, v1, out);
        verifyEqual(testCase, out.migrated{1}.get( ...
            'metadata_editor.metadata_structure.EthicsAssessment'), values{k});
        continue;
    end
    m = out.migrated;
    id = did2.document.idOf(firstOfClassJ(m, 'dataset'));
    hits = {};
    for j = 1:numel(m)
        d = m{j};
        txt = jsonencode(d.toStruct());
        verifyFalse(testCase, contains(txt, 'EMPTY:0000355'), ...
            sprintf('%s: the obsolete ethics assessment term is written', values{k}));
        if strcmp(d.get('document_class.class_name'), 'assertion') ...
                && strcmp(depVal(d, 'entity_id'), id)
            var = d.get('variable');
            verifyFalse(testCase, strcmpi(char(var.name), 'ethics assessment'), values{k});
            if strcmp(termNodeJ(var), 'EMPTY:0000359')
                hits{end+1} = d; %#ok<AGROW>
            end
        end
    end
    assertEqual(testCase, numel(hits), 1, sprintf('%s: one jurisdiction', values{k}));
    verifyEqual(testCase, did2.unittest.helpers.valueCell(hits{1}).node, nodes{k}, values{k});
    if contains(values{k}, '+')
        verifySubstring(testCase, hits{1}.get('notes'), ...
            'additional ethics assessment');
    end
end
end


function testMetadataEditorAuthorsAndOrcid(testCase)
% UPDATED for #88: a person is an entity named 'given family', its ORCID a
% `ORCID:` global identifier; given name, family name and e-mail are assertions
% about it; authorship is has_author (dataset -> person) with an order
% (`directed_relation.order`, `sequence` until did-schema T20).
out = runJ(metadataEditorDoc());
persons = allOfClassJ(out.migrated, 'person');
verifyEqual(testCase, numel(persons), 2);
ada = personByFamily(persons, 'Lovelace');
verifyEqual(testCase, textAboutJ(out.migrated, did2.document.idOf(ada), 'given name'), {'Ada'});
verifyEqual(testCase, textAboutJ(out.migrated, did2.document.idOf(ada), 'E-mail Address'), {'ada@example.org'});
gid = cellstr(ada.get(did2.unittest.helpers.renamedPath('entity', 'global_identifier')));
verifyEqual(testCase, gid, {'ORCID:0000-0001-2345-6789'});
alan = personByFamily(persons, 'Turing');
verifyEmpty(testCase, globalIdsJ(alan));
ds = firstOfClassJ(out.migrated, 'dataset');
seqs = [];
adaOrder = [];
for k = 1:numel(out.migrated)
    d = out.migrated{k};
    if strcmp(d.get('document_class.class_name'), 'directed_relation') ...
            && strcmp(did2.build.vocabularyHandle('relation', d.get('relation')), 'has_author')
        verifyEqual(testCase, depVal(d, 'child_id'), did2.document.idOf(ds));
        seqs(end+1) = d.get('order'); %#ok<AGROW>
        verifyFalse(testCase, isfield(did2.document.blockOf(d.documentProperties, 'directed_relation'), 'sequence'));
        if strcmp(depVal(d, 'parent_id'), did2.document.idOf(ada))
            adaOrder = d.get('order');
        end
    end
end
% UPDATED 2026-10-21. Decided by Jess Haley, 2026-10-21 [author order from 0]
% (did-schema V_eta_study_plan.md): "the first author is `order: 0`". Was [1 2].
verifyEqual(testCase, sort(seqs), [0 1]);
verifyEqual(testCase, adaOrder, 0, 'Ada is the first author in the source');
end


function p = personByFamily(persons, family)
% #88: a person entity is named 'given family'
p = [];
for k = 1:numel(persons)
    if endsWith(char(persons{k}.get('name')), [' ' family]); p = persons{k}; return; end
end
end


function testMetadataEditorOrgDedupAndAffiliation(testCase)
% One organization per distinct name, and both authors' affiliated_with point at
% the same one. UPDATED for #88: an organization is an entity; its name is
% entity.name.
out = runJ(metadataEditorDoc());
orgs = allOfClassJ(out.migrated, 'organization');
names = cellfun(@(o) o.get('name'), orgs, 'UniformOutput', false);
verifyEqual(testCase, sum(strcmp(names, 'Analytical Society')), 1);
verifyEqual(testCase, sum(strcmp(names, 'NIH')), 1);
society = orgs{strcmp(names, 'Analytical Society')};
affParents = {};
for k = 1:numel(out.migrated)
    d = out.migrated{k};
    if strcmp(d.get('document_class.class_name'), 'directed_relation') ...
            && strcmp(did2.build.vocabularyHandle('relation', d.get('relation')), 'affiliated_with')
        affParents{end+1} = depVal(d, 'parent_id'); %#ok<AGROW>
    end
end
verifyEqual(testCase, numel(affParents), 2);
verifyEqual(testCase, unique(affParents), {did2.document.idOf(society)});
end


function testMetadataEditorFundingPublicationDocumentation(testCase)
% UPDATED for #88: the award is a `funding` entity (title -> entity.name, award
% number -> entity.local_identifier); the publication's DOI/PMID/PMCID are
% CURIE global identifiers; the documentation URL is a `protocol` entity whose
% global identifier is the URL.
out = runJ(metadataEditorDoc());
ds = firstOfClassJ(out.migrated, 'dataset');
award = firstOfClassJ(out.migrated, 'funding');
verifyEqual(testCase, award.get('name'), 'BRAIN Initiative');
verifyEqual(testCase, award.get('local_identifier'), 'R01-12345');
funded = relByName(out.migrated, 'funded_by');
verifyEqual(testCase, depVal(funded, 'child_id'), did2.document.idOf(ds));
verifyEqual(testCase, depVal(funded, 'parent_id'), did2.document.idOf(award));
issued = relByName(out.migrated, 'issued_by');
verifyEqual(testCase, depVal(issued, 'child_id'), did2.document.idOf(award));
pub = firstOfClassJ(out.migrated, 'publication');
verifyEqual(testCase, pub.get('name'), 'On Worms');
verifyEqual(testCase, sort(globalIdsJ(pub)), sort({'doi:10.1/worm', 'PMID:123', 'PMCID:PMC9'}));
cites = relByName(out.migrated, 'cites');
verifyEqual(testCase, depVal(cites, 'parent_id'), did2.document.idOf(pub));
wr = firstOfClassJ(out.migrated, 'protocol');
verifyEqual(testCase, globalIdsJ(wr), {'https://example.org/docs'});
documented = relByName(out.migrated, 'documented_by');
verifyEqual(testCase, depVal(documented, 'child_id'), did2.document.idOf(ds));
verifyEqual(testCase, depVal(documented, 'parent_id'), did2.document.idOf(wr));
end


% ---- metadata_editor THROUGH A JSON ROUND TRIP -------------------------
%
% STATUS 2026-08-11: the five tests below
%   testMetadataEditorSurvivesTheJsonRoundTrip
%   testMetadataEditorAuthorsSurviveTheCellDecode
%   testMetadataEditorFundingAndPublicationSurviveTheCellDecode
%   testMetadataEditorEmptyStructureStillYieldsTheUnnamedDataset
%   testMetadataEditorStructureInsideACellIsStillRead
% and the `runJRoundTrip` helper were WRITTEN WITHOUT MATLAB -- there is neither
% MATLAB nor Octave in the container they were authored in, and NONE OF THEM
% HAS BEEN EXECUTED. Their mutation sensitivity was checked by transcribing
% jsondecode's documented array rule together with the two readers changed in
% migrators_j/metadata_editor.m (getScalarStruct, getStructArray); that is a
% transcription, not a run. CI is the gate.
%
% WHY THEY EXIST. Every other fixture in this file hands `v1_to_v2` a
% hand-written MATLAB struct. A CORPUS body is raw JSON text
% (helpers/runCorpusDiscovery.m:59 `fileread`) that ensureStruct pushes
% through `jsondecode` (v1_to_v2.m:332-341), and jsondecode does NOT return a
% struct array for every JSON array of objects: it returns a CELL unless all
% the objects carry the same field names in the same order. `getStructArray`
% used to answer `struct([])` for a cell, so the Author / Funding /
% RelatedPublication loops ran zero times and the migrator emitted a lone
% `dataset` -- with no error and no counter, and invisible to all four
% detectors (unconverted_by_class sees output ~= input, isFragment sees a
% substantive dataset, the empty-required-edge census sees no edges because
% dataset/person declare `depends_on: []`, and the vacuous-required-field
% census was defeated by the old `(unnamed dataset)` fallback). A struct fixture
% cannot see any of that. The round trip is the point of these tests, so do
% NOT "simplify" them by dropping the jsonencode/jsondecode pair.
%
% TRANSCRIBED MUTATION RESULT (guard reverted to the struct-only readers vs
% the readers as committed). NOT a MATLAB run -- see the STATUS above.
%
%   DENOMINATOR: 5 tests, each evaluated twice
%   test                                  mutated -> guarded   sensitive?
%   SurvivesTheJsonRoundTrip              16 -> 16             no, by design
%   AuthorsSurviveTheCellDecode            9 -> 16   person 0 -> 2      YES
%   FundingAndPublicationSurvive...       10 -> 22   funding 0 -> 2,
%                                                    publication 0 -> 2 YES
%   EmptyStructureYieldsADataset...        1 ->  1             no, by design
%   StructureInsideACellIsStillRead        1 -> 16             YES
%
% The two insensitive ones are PINS, not proofs: the baseline pins that the
% round trip alone changes nothing, and the empty-structure one pins that the
% NDI template's own default yields one dataset with no invented name.

function out = runJRoundTrip(v1)
%RUNJROUNDTRIP Run the migrator on the shape the CORPUS delivers, not the
%   shape a MATLAB fixture is written in: serialise the fixture and decode it
%   back exactly as `v1_to_v2/ensureStruct` does for a corpus file.
out = did2.convert.v1_to_v2(jsondecode(jsonencode(v1)), ...
    'Validate', false, 'TargetVersion', 'did_v2');
end

function n = countRelsByName(migrated, relName)
n = 0;
for k = 1:numel(migrated)
    d = migrated{k};
    if strcmp(d.get('document_class.class_name'), 'directed_relation') ...
            && strcmp(did2.build.vocabularyHandle('relation', d.get('relation')), relName)
        n = n + 1;
    end
end
end

function testMetadataEditorSurvivesTheJsonRoundTrip(testCase)
% The decomposition is unchanged by a jsonencode/jsondecode round trip.
% UPDATED for #88 (entity types, assertions; 27 documents).
out = runJRoundTrip(metadataEditorDoc());
m = out.migrated;
verifyEqual(testCase, numel(m), 30);   % + 3 dataset form term assertions ([dataset form terms])
verifyEqual(testCase, nLeafJ(m, 'dataset'), 1);
verifyEqual(testCase, nLeafJ(m, 'person'), 2);
verifyEqual(testCase, nLeafJ(m, 'organization'), 2);
verifyEqual(testCase, nLeafJ(m, 'funding'), 1);
verifyEqual(testCase, nLeafJ(m, 'publication'), 1);
verifyEqual(testCase, nLeafJ(m, 'protocol'), 1);
verifyEqual(testCase, nLeafJ(m, 'directed_relation'), 8);
ds = firstOfClassJ(m, 'dataset');
verifyEqual(testCase, did2.document.idOf(ds), 'sess_09');
verifyEqual(testCase, ds.get('name'), 'The Big Worm Dataset');
verifyEqual(testCase, sort(textAboutJ(m, 'sess_09', 'Keyword')), {'calcium imaging', 'worm'});
ada = personByFamily(allOfClassJ(m, 'person'), 'Lovelace');
verifyNotEmpty(testCase, ada);
verifyEqual(testCase, textAboutJ(m, did2.document.idOf(ada), 'E-mail Address'), {'ada@example.org'});
end


function v1 = metadataEditorDocCellShapedAuthors()
% Two authors whose objects DIFFER IN FIELD ORDER, which is one of the two
% documented triggers for jsondecode returning a cell instead of a struct
% array (the other is a differing field-name set; author 2 also omits
% `authorRole`, so both triggers are present). Author 1 is written in the
% order ndi.database.metadata_app.class.AuthorData.getDefaultAuthorItem
% produces (affiliation, contactInformation, digitalIdentifier, familyName,
% givenName, authorRole). Assigned as a CELL because a MATLAB struct array
% cannot hold elements with different fields -- and a cell is precisely what
% comes back out of jsondecode.
v1 = metadataEditorDoc();
ms = v1.metadata_editor.metadata_structure;
a1 = struct( ...
    'affiliation',        struct('memberOf', struct('fullName', 'Analytical Society')), ...
    'contactInformation', struct('email', 'ada@example.org'), ...
    'digitalIdentifier',  struct('identifier', '0000-0001-2345-6789'), ...
    'familyName',         'Lovelace', ...
    'givenName',          'Ada', ...
    'authorRole',         '');   % a stated role carries the form (see metadataEditorDoc)
a2 = struct( ...
    'givenName',          'Alan', ...
    'familyName',         'Turing', ...
    'contactInformation', struct('email', ''), ...
    'digitalIdentifier',  struct('identifier', ''), ...
    'affiliation',        struct('memberOf', struct('fullName', 'Analytical Society')));
ms.Author = {a1, a2};
v1.metadata_editor.metadata_structure = ms;
end

function testMetadataEditorAuthorsSurviveTheCellDecode(testCase)
% Authors given as a cell (heterogeneous structs) decode the same as a struct
% array. UPDATED for #88.
out = runJRoundTrip(metadataEditorDocCellShapedAuthors());
m = out.migrated;
verifyEqual(testCase, numel(m), 30);   % + 3 dataset form term assertions ([dataset form terms])
verifyEqual(testCase, nLeafJ(m, 'person'), 2);
verifyEqual(testCase, nLeafJ(m, 'organization'), 2);      % Analytical Society + NIH
verifyEqual(testCase, countRelsByName(m, 'has_author'), 2);
verifyEqual(testCase, countRelsByName(m, 'affiliated_with'), 2);
persons = allOfClassJ(m, 'person');
ada = personByFamily(persons, 'Lovelace');
verifyNotEmpty(testCase, ada);
verifyEqual(testCase, textAboutJ(m, did2.document.idOf(ada), 'given name'), {'Ada'});
verifyEqual(testCase, textAboutJ(m, did2.document.idOf(ada), 'E-mail Address'), {'ada@example.org'});
verifyEqual(testCase, globalIdsJ(ada), {'ORCID:0000-0001-2345-6789'});
alan = personByFamily(persons, 'Turing');
verifyNotEmpty(testCase, alan);
verifyEqual(testCase, textAboutJ(m, did2.document.idOf(alan), 'given name'), {'Alan'});
verifyEmpty(testCase, globalIdsJ(alan));
orgs = allOfClassJ(m, 'organization');
names = cellfun(@(o) o.get('name'), orgs, 'UniformOutput', false);
verifyEqual(testCase, sum(strcmp(names, 'Analytical Society')), 1);
end


function v1 = metadataEditorDocCellShapedFundingAndPublications()
% The same cell trigger on the other two lists the migrator reads with
% getStructArray. Two funders and two publications, each pair differing in
% field order / field set.
v1 = metadataEditorDoc();
ms = v1.metadata_editor.metadata_structure;
f1 = struct('funder', 'NIH', 'awardTitle', 'BRAIN Initiative', ...
    'awardNumber', 'R01-12345');
f2 = struct('awardTitle', 'Neural Circuits', 'funder', 'NSF');   % no awardNumber
ms.Funding = {f1, f2};
p1 = struct('Publication', 'On Worms', 'DOI', '10.1/worm', ...
    'PMID', '123', 'PMCID', 'PMC9');
p2 = struct('DOI', '10.1/worms-again', 'Publication', 'On Worms, Again');
ms.RelatedPublication = {p1, p2};
v1.metadata_editor.metadata_structure = ms;
end

function testMetadataEditorFundingAndPublicationSurviveTheCellDecode(testCase)
% Funding and publications given as cells decode in full. UPDATED for #88.
out = runJRoundTrip(metadataEditorDocCellShapedFundingAndPublications());
m = out.migrated;
verifyEqual(testCase, nLeafJ(m, 'funding'), 2);
verifyEqual(testCase, nLeafJ(m, 'publication'), 2);
verifyEqual(testCase, nLeafJ(m, 'organization'), 3);      % Analytical Society + NIH + NSF
verifyEqual(testCase, countRelsByName(m, 'funded_by'), 2);
verifyEqual(testCase, countRelsByName(m, 'issued_by'), 2);
verifyEqual(testCase, countRelsByName(m, 'cites'), 2);
verifyEqual(testCase, numel(m), 36);   % 11 entities + 11 assertions + 11 relations + 3 dataset form term assertions ([dataset form terms])
awards = allOfClassJ(m, 'funding');
titles = cellfun(@(a) a.get('name'), awards, 'UniformOutput', false);
verifyEqual(testCase, sort(titles), {'BRAIN Initiative', 'Neural Circuits'});
nsf = awards{strcmp(titles, 'Neural Circuits')};
verifyEmpty(testCase, globalIdsJ(nsf));
pubs = allOfClassJ(m, 'publication');
ptitles = cellfun(@(p) p.get('name'), pubs, 'UniformOutput', false);
again = pubs{strcmp(ptitles, 'On Worms, Again')};
verifyEqual(testCase, globalIdsJ(again), {'doi:10.1/worms-again'});
end


function testMetadataEditorEmptyStructureYieldsADatasetWithNoName(testCase)
% An editor with no structure still yields the dataset entity, with no name:
% [dataset name not invented] (Jess Haley, 2026-10-25) retired the
% '(unnamed dataset)' fallback. INVERTED: this test used to pin that name.
v1 = metadataEditorDoc();
v1.metadata_editor = struct('metadata_structure', []);
out = runJRoundTrip(v1);
verifyEqual(testCase, numel(out.migrated), 1);
ds = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(ds), 'dataset');
verifyEqual(testCase, did2.document.idOf(ds), 'sess_09');
s = ds.toStruct();    % not stated: the field is absent or empty
verifyTrue(testCase, ~isfield(did2.document.blockOf(s, 'entity'), 'name') || isempty(did2.document.blockOf(s, 'entity').name));
end


function testMetadataEditorStructureInsideACellIsStillRead(testCase)
% A structure wrapped in a cell beside other keys is still read. UPDATED for #88.
v1 = metadataEditorDoc();
ms = v1.metadata_editor.metadata_structure;
other = struct('SomeOtherKey', 'ignored');
v1.metadata_editor.metadata_structure = {ms, other};
out = runJRoundTrip(v1);
verifyEqual(testCase, numel(out.migrated), 30);   % + 3 dataset form term assertions ([dataset form terms])
ds = firstOfClassJ(out.migrated, 'dataset');
verifyEqual(testCase, ds.get('name'), 'The Big Worm Dataset');
end


function r = relByName(migrated, relName)
r = [];
for k = 1:numel(migrated)
    d = migrated{k};
    if strcmp(d.get('document_class.class_name'), 'directed_relation') ...
            && strcmp(did2.build.vocabularyHandle('relation', d.get('relation')), relName)
        r = d; return;
    end
end
end

% ============ dataset containers -> entity + relations (D-F) ============

function v1 = datasetRemoteDoc()
v1 = struct();
v1.document_class = struct('class_name', 'dataset_remote', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', 'dr_01', 'session_id', 'dsid_1', ...
    'name', 'remote', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.dataset_remote = struct('dataset_id', 'd-12345', 'organization_id', 'ndicloud-lab');
end

function testDatasetRemoteDissolves(testCase)
% UPDATED for did-schema #88: the remote copy's cloud id is a CURIE global
% identifier on the dataset entity itself (ndicloud:<id>), and the hosting
% organization is an entity the dataset is hosted_by. #88 has no web_resource,
% so there is no stored_at hop.
out = runJ(datasetRemoteDoc());
m = out.migrated;
verifyEqual(testCase, nLeafJ(m, 'dataset'), 1);
verifyEqual(testCase, nLeafJ(m, 'organization'), 1);
verifyEqual(testCase, nLeafJ(m, 'directed_relation'), 1);   % hosted_by
ds = firstOfClassJ(m, 'dataset');
verifyEqual(testCase, did2.document.idOf(ds), 'dsid_1');
verifyEqual(testCase, globalIdsJ(ds), {'ndicloud:d-12345'});
hosted = relByName(m, 'hosted_by');
verifyEqual(testCase, depVal(hosted, 'child_id'), 'dsid_1');
org = firstOfClassJ(m, 'organization');
% [cloud organization id is a global identifier] (Decided by Jess Haley,
% 2026-10-27): the v1 organization_id is the NDI Cloud organization's id, so it
% is the organization's global_identifier `ndicloud:<org id>`, not its name; no
% name (no v1 name states one) and no local_identifier
verifyEqual(testCase, globalIdsJ(org), {'ndicloud:ndicloud-lab'});
e = did2.document.blockOf(org, 'entity');
verifyFalse(testCase, isfield(e, 'name') && ~isempty(e.name), 'the id is not a name');
verifyFalse(testCase, isfield(e, 'local_identifier') && ~isempty(e.local_identifier));
verifyEqual(testCase, depVal(hosted, 'parent_id'), did2.document.idOf(org));
end


function v1 = sessionInADatasetDoc(memberSession)
% An INGESTED membership the generic stage places whole: no session_reference
% (one whose session is not in the batch is carried, carry-069). UPDATED
% 2026-10-29: it states its opener `ndi.session.dir`, as every writer does
% (+ndi/dataset.m), since an unstated one is carried ([unstated session
% creator carried], Jess Haley, 2026-10-29; carry-119).
v1 = writerSessionInADatasetDoc(memberSession);
v1.session_in_a_dataset = struct('session_id', memberSession, 'is_linked', 0, ...
    'session_creator', 'ndi.session.dir');
end

function v1 = writerSessionInADatasetDoc(memberSession)
% session_in_a_dataset as NDI's writer fills it.
v1 = struct();
v1.document_class = struct('class_name', 'session_in_a_dataset', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', 'sid_01', 'session_id', 'dsid_1', ...
    'name', 'sid', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.session_in_a_dataset = struct('session_id', memberSession, ...
    'session_reference', 'exp_demo', 'is_linked', 0, ...
    'session_creator', 'ndi.session.dir', 'session_creator_input1', 'exp_demo', ...
    'session_creator_input2', '', 'session_creator_input3', '', ...
    'session_creator_input4', '', 'session_creator_input5', '', ...
    'session_creator_input6', '');
end

function testAnIngestedSessionsMembershipSaysSo(testCase)
% [session membership records linked or ingested] (Jess Haley, 2026-10-25):
% the relation's method.term says how the session joined -- EMPTY:0000399
% "database ingestion" ([census terms]).
out = runJ(sessionInADatasetDoc('member_sess_9'));
rel = firstOfClassJ(out.migrated, 'directed_relation');
assertNotEmpty(testCase, rel);
m = did2.document.blockOf(rel, 'relation').method;
verifyEqual(testCase, char(m.term.node), 'EMPTY:0000399');
end

function testALinkedSessionsMembershipKeepsItsPathNotItsOpener(testCase)
% A LINKED session: method EMPTY:0000400 "database linking", parameter its
% path (NCIT:C47922 Pathname); an input restating the session id is dropped
% as a copy. No opener class: [session membership stores no software class]
% (Jess Haley, 2026-12-16, did-schema did_v2_go_forward_class_audit.md)
% replaced the "software class" (EMPTY:0000401) parameter this test read.
v1 = sessionInADatasetDoc('member_sess_9');
v1.session_in_a_dataset = struct('session_id', 'member_sess_9', 'is_linked', 1, ...
    'session_creator', 'ndi.session.dir', 'session_creator_input1', '', ...
    'session_creator_input2', '/data/exp_demo', 'session_creator_input3', 'member_sess_9');
out = runJ(v1);
rel = firstOfClassJ(out.migrated, 'directed_relation');
assertNotEmpty(testCase, rel);
m = did2.document.blockOf(rel, 'relation').method;
verifyEqual(testCase, char(m.term.node), 'EMPTY:0000400');
p = m.parameters;
if iscell(p); p = [p{:}]; end
nodes = arrayfun(@(x) char(x.variable.node), p, 'UniformOutput', false);
verifyEqual(testCase, nodes, {'NCIT:C47922'});
texts = arrayfun(@(x) char(x.text), p, 'UniformOutput', false);
verifyEqual(testCase, texts, {'/data/exp_demo'});
end

function testSessionMembershipOpenCasesAreCarried(testCase)
% The open cases carry the document whole as v1 ([generic stage is lossless]):
% an ingested session's `session_reference` whose session is not in the batch
% (it cannot be compared with the session's local_identifier). The linked half
% of this test (a LINKED session's reference was always carried) is INVERTED
% 2026-10-29 into testALinkedSessionsEqualReferenceIsDropped.
v1 = writerSessionInADatasetDoc('member_sess_9');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyTrue(testCase, contains(out.summary.migration_notes.carried_as_v1.distinct_details{1}, ...
    '[carry-069] session_reference (the session is not in the batch'), ...
    'the note cites its carry register row');
end

function testALinkedSessionsEqualReferenceIsDropped(testCase)
% INVERTED 2026-10-29 from the linked half of
% testSessionMembershipOpenCasesAreCarried (which pinned: a LINKED session's
% reference is carried). [linked session reference follows the ingested rule]
% (Jess Haley, 2026-10-27, did-schema V_eta_go_forward_class_audit.md): "a
% linked session's `session_in_a_dataset.session_reference` is dropped when it
% equals the session entity's `local_identifier`, else carried
% `needs_mapping`" (carry-074).
v1 = writerSessionInADatasetDoc('member_sess_9');
v1.session_in_a_dataset.is_linked = 1;
v1.session_in_a_dataset.session_creator_input2 = '/data/exp_demo';
out = runJ({v1sessionDoc('member_sess_9', 'exp_demo'), v1});
verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
    'the membership was carried');
rel = firstOfClassJ(out.migrated, 'directed_relation');
assertNotEmpty(testCase, rel);
m = did2.document.blockOf(rel, 'relation').method;
verifyEqual(testCase, char(m.term.node), 'EMPTY:0000400');
p = m.parameters;
if iscell(p); p = [p{:}]; end
texts = arrayfun(@(x) char(x.text), p, 'UniformOutput', false);
% no "software class" beside the Pathname: [session membership stores no
% software class] (Jess Haley, 2026-12-16, did-schema
% did_v2_go_forward_class_audit.md) replaced the 'ndi.session.dir' this read
verifyEqual(testCase, texts, {'/data/exp_demo'}, ...
    'the reference is not a parameter: it is the session entity''s local_identifier');
% differs: carried, carry-074
out = runJ({v1sessionDoc('member_sess_9', 'another_name'), v1});
n = out.summary.migration_notes.carried_as_v1;
verifyEqual(testCase, n.count, 1);
verifyTrue(testCase, contains(n.distinct_details{1}, '[carry-074]'), n.distinct_details{1});
verifyEqual(testCase, n.register_rows, {'carry-074'});
% not in the batch: carried, carry-069 ([linked session not in the batch],
% Jess Haley, 2026-10-29)
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
n = out.summary.migration_notes.carried_as_v1;
verifyTrue(testCase, contains(n.distinct_details{1}, '[carry-069]'), n.distinct_details{1});
verifyEqual(testCase, n.register_rows, {'carry-069'});
end

function testAMembershipWithNoCreatorIsCarried(testCase)
% [unstated session creator carried] (Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md): "a session membership with no
% `session_creator` is carried whole as v1 under carry-119, like one whose
% `session_creator` is not `ndi.session.dir`". Ingested and linked, the
% session in the batch; an absent field and an empty one.
for linked = [0 1]
    for absent = [false true]
        v1 = writerSessionInADatasetDoc('member_sess_9');
        v1.session_in_a_dataset.is_linked = linked;
        if absent
            v1.session_in_a_dataset = rmfield(v1.session_in_a_dataset, 'session_creator');
        else
            v1.session_in_a_dataset.session_creator = '';
        end
        out = runJ({v1sessionDoc('member_sess_9', 'exp_demo'), v1});
        n = out.summary.migration_notes.carried_as_v1;
        verifyEqual(testCase, n.count, 1);
        verifyTrue(testCase, contains(n.distinct_details{1}, ...
            '[carry-119] session_creator not stated'), n.distinct_details{1});
        verifyEqual(testCase, n.register_rows, {'carry-119'});
    end
end
end

function testAMembershipsOtherOpenerOrLaterInputIsCarried(testCase)
% [session opener inputs] (Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): "a membership whose `session_creator` is
% not `ndi.session.dir` is carried whole as v1, `needs_mapping`" (carry-119);
% "a non-empty `session_creator_input4..6` (never read by NDI-matlab
% `+ndi/dataset.m`) carries the membership whole as v1" (carry-075). Both on
% an ingested and on a linked membership whose session is in the batch.
for linked = [0 1]
    base = writerSessionInADatasetDoc('member_sess_9');
    base.session_in_a_dataset.is_linked = linked;
    v1 = base;
    v1.session_in_a_dataset.session_creator = 'ndi.session.other';
    out = runJ({v1sessionDoc('member_sess_9', 'exp_demo'), v1});
    n = out.summary.migration_notes.carried_as_v1;
    verifyEqual(testCase, n.count, 1);
    verifyTrue(testCase, contains(n.distinct_details{1}, '[carry-119]'), n.distinct_details{1});
    verifyEqual(testCase, n.register_rows, {'carry-119'});
    for k = 4:6
        v1 = base;
        % a copy of the reference is still carried: input 4..6 is never read
        v1.session_in_a_dataset.(sprintf('session_creator_input%d', k)) = 'exp_demo';
        out = runJ({v1sessionDoc('member_sess_9', 'exp_demo'), v1});
        n = out.summary.migration_notes.carried_as_v1;
        verifyEqual(testCase, n.count, 1);
        verifyTrue(testCase, contains(n.distinct_details{1}, ...
            sprintf('[carry-075] session_creator_input%d', k)), n.distinct_details{1});
        verifyEqual(testCase, n.register_rows, {'carry-075'});
    end
end
end

function testAnIngestedSessionsEqualReferenceIsDroppedAndNoCreatorWritten(testCase)
% [ingested session membership] (Jess Haley, 2026-10-26): for an INGESTED
% session, `session_reference` equal to the session entity's local_identifier
% is dropped. The "database ingestion" (EMPTY:0000399) method has no
% parameter: [session membership stores no software class] (Jess Haley,
% 2026-12-16, did-schema did_v2_go_forward_class_audit.md) replaced the
% "software class" (EMPTY:0000401) parameter this test read.
v1 = writerSessionInADatasetDoc('member_sess_9');
out = runJ({v1sessionDoc('member_sess_9', 'exp_demo'), v1});
verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
    'the membership was carried');
rel = firstOfClassJ(out.migrated, 'directed_relation');
assertNotEmpty(testCase, rel);
m = did2.document.blockOf(rel, 'relation').method;
verifyEqual(testCase, char(m.term.node), 'EMPTY:0000399');
p = [];
if isfield(m, 'parameters'); p = m.parameters; end
if iscell(p); p = [p{:}]; end
verifyEmpty(testCase, p, 'no "software class" parameter is written');
end

function testAnIngestedSessionsDifferingReferenceIsCarried(testCase)
% [ingested session membership]: a `session_reference` that differs from the
% session entity's local_identifier carries the document as v1 (carry-060).
v1 = writerSessionInADatasetDoc('member_sess_9');
out = runJ({v1sessionDoc('member_sess_9', 'another_name'), v1});
n = out.summary.migration_notes.carried_as_v1;
verifyEqual(testCase, n.count, 1);
verifyTrue(testCase, contains(n.distinct_details{1}, '[carry-060]'), n.distinct_details{1});
verifyEqual(testCase, n.register_rows, {'carry-060'});
end

function v1 = v1sessionDoc(sessionId, reference)
v1 = struct();
v1.document_class = struct('class_name', 'session', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', sessionId, 'session_id', sessionId, ...
    'name', 'sess', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.session = struct('reference', reference);
end

function [name, node] = membershipRelation()
% the record-membership relation: always `included_in` (schema:isPartOf), on
% every schema (did-schema did_v2_tenets.md T5; [membership is included_in on
% every schema], Jess Haley, 2026-12-10). It used to read `part_of` wherever
% `session_id` was not an edge, a premise the code shared, so this helper could
% not catch the fallback; the expectation is now fixed, not asked of the schema.
name = 'included_in'; node = 'schema:isPartOf';
end

function testSessionInADatasetMembership(testCase)
% UPDATED for #88: the dataset is an entity; membership is the relation
% membershipRelation() names; V_eta writes no base.name (#73 item 54).
out = runJ(sessionInADatasetDoc('member_sess_9'));
verifyEqual(testCase, nLeafJ(out.migrated, 'dataset'), 1);
verifyEqual(testCase, nLeafJ(out.migrated, 'directed_relation'), 1);
ds = firstOfClassJ(out.migrated, 'dataset');
verifyEqual(testCase, did2.document.idOf(ds), 'dsid_1');
rel = firstOfClassJ(out.migrated, 'directed_relation');
[relName, relNode] = membershipRelation();
verifyEqual(testCase, did2.build.vocabularyHandle('relation', rel.get('relation')), relName);
verifyEqual(testCase, rel.get('relation').node, relNode);
verifyEqual(testCase, depVal(rel, 'child_id'), 'member_sess_9');   % the member session
verifyEqual(testCase, depVal(rel, 'parent_id'), 'dsid_1');          % the dataset
end


function testDatasetSessionInfoAggregate(testCase)
% INVERTED 2026-10-27 (was: one membership relation per listed session).
% [fit classes kept; session list rebuilt] (Decided by Jess Haley, 2026-10-27,
% did-schema V_eta_go_forward_class_audit.md): a dataset_session_info "writes
% no V2 document: the round trip rebuilds it from the session entities'
% `included_in` relations to the dataset, and one that does not rebuild
% exactly is carried whole as v1" (carry-118)
info = struct();
info.document_class = struct('class_name', 'dataset_session_info', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
info.depends_on = struct('name', {}, 'value', {});
info.base = struct('id', 'dsi_01', 'session_id', 'dsid_1', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
e1 = struct('session_id', 'member_a', 'is_linked', 0, 'session_creator', 'ndi.session.dir');
e2 = struct('session_id', 'member_b', 'is_linked', 0, 'session_creator', 'ndi.session.dir');
info.dataset_session_info = struct('dataset_session_info', [e1 e2]);
m1 = sessionInADatasetDoc('member_a');
m1.base.id = 'sid_a';
m1.base.name = '';
m2 = sessionInADatasetDoc('member_b');
m2.base.id = 'sid_b';
m2.base.name = '';
% rebuilt exactly by the two memberships: nothing written, nothing carried
out = did2.convert.v1_to_v2({m1, m2, info}, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
ids = cellfun(@(d) char(did2.document.idOf(d)), out.migrated, 'UniformOutput', false);
verifyFalse(testCase, any(strcmp(ids, 'dsi_01')), 'the list writes no v2 document');
verifyFalse(testCase, any(strcmp({out.passthrough.id}, 'dsi_01')), 'not carried');
% alone, another order, or another value: carried whole as v1
v = info;
v.dataset_session_info.dataset_session_info(2).is_linked = 1;
% [a rebuilt document may lose its id] (Decided by Jess Haley, 2026-10-27):
% a list that rebuilds may lose its id only when nothing references it; one
% another document names is carried
ref = struct();
ref.document_class = struct('class_name', 'projectvar', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
ref.depends_on = struct('name', {'session_list_id'}, 'value', {'dsi_01'});
ref.base = struct('id', 'ref_01', 'session_id', 'dsid_1', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
ref.projectvar = struct('foo', 'bar');  % carried whole as v1 (carry-162)
for c = {{info}, {m2, m1, info}, {m1, m2, v}, {m1, m2, info, ref}}
    batch = c{1};
    out = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
    verifyEmpty(testCase, out.quarantine);
    hit = strcmp({out.passthrough.id}, 'dsi_01');
    verifyEqual(testCase, nnz(hit), 1, 'carried');
    d = strjoin(cellstr(out.summary.migration_notes.carried_as_v1.distinct_details), ' || ');
    verifyTrue(testCase, contains(d, '[carry-118] awaiting_home: '), d);
end
end


function testResolveDatasetEntitiesDedupAndPrune(testCase)
% Three sources each mint a dataset entity on dsid_1; the batch pass keeps ONE
% (the editor's, which carries a name) and prunes membership edges to sessions
% not in the batch. UPDATED for #88: the dataset is an entity of type dataset.
editor = metadataEditorDoc();                 % base.session_id = sess_09
editor.base.session_id = 'dsid_1';            % put it on the same dataset id
remote = datasetRemoteDoc();                  % base.session_id = dsid_1 (bare stub)
member = sessionInADatasetDoc('absent_sess'); % member session NOT in the batch
batch = {jsonencode(editor), jsonencode(remote), jsonencode(member)};
out = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
verifyGreaterThan(testCase, nLeafJ(out.migrated, 'dataset'), 1);
out = did2.convert.resolveDatasetEntities(out, 'Validate', false, 'TargetVersion', 'did_v2');
datasets = allOfClassJ(out.migrated, 'dataset');
verifyEqual(testCase, numel(datasets), 1);
verifyEqual(testCase, did2.document.idOf(datasets{1}), 'dsid_1');
verifyEqual(testCase, datasets{1}.get('name'), 'The Big Worm Dataset');
relName = membershipRelation();
for k = 1:numel(out.migrated)
    d = out.migrated{k};
    if strcmp(d.get('document_class.class_name'), 'directed_relation') ...
            && strcmp(did2.build.vocabularyHandle('relation', d.get('relation')), relName)
        verifyNotEqual(testCase, depVal(d, 'child_id'), 'absent_sess');
    end
end
end


function testADatasetsOwnSessionDoesNotDuplicateTheDatasetId(testCase)
% REGRESSION (NDI e2e run 39688367871, NDI:migrate:duplicateIds
% "4126900def47f5c1_40bc968437441768 x2: entity, entity"). A dataset's own
% session has the dataset's id as its session id (NDI: D.id() is the
% base.session_id of everything stored with the dataset), so a v1 `session`
% document stored there makes +migrators_j/session mint a session entity under
% the SAME id as the dataset entity. did-schema base.json `session_id`: "The
% session or dataset this document is stored with: the `entity` document of
% type session or dataset", so that id already has its entity -- the dataset.
% The batch must end with ONE entity per id.
ses = struct();
ses.document_class = struct('class_name', 'session', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
ses.base = struct('id', 'sess_doc_ds', 'session_id', 'dsid_1', ...
    'name', 'ts', 'datestamp', '2024-06-01T12:00:00.000Z');
ses.session = struct('reference', 'the_dataset_session');
remote = datasetRemoteDoc();                    % dataset entity dsid_1
member = sessionInADatasetDoc('dsid_1');        % lists its own session (jMembershipBodies skips it)
batch = {jsonencode(ses), jsonencode(remote), jsonencode(member)};
out = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
[out, rep] = did2.convert.resolveDatasetEntities(out, 'Validate', false, 'TargetVersion', 'did_v2');
ids = cellfun(@(d) char(did2.document.idOf(d)), out.migrated, 'UniformOutput', false);
[u, ~, j] = unique(ids);
dup = u(accumarray(j(:), 1) > 1);
verifyEmpty(testCase, dup, sprintf('duplicate ids: %s', strjoin(dup, ', ')));
hits = out.migrated(strcmp(ids, 'dsid_1'));
assertEqual(testCase, numel(hits), 1);
verifyEqual(testCase, did2.build.vocabularyHandle('entity_type', did2.document.entityTypeOf(hits{1})), 'dataset');
verifyEqual(testCase, rep.session_entities_dropped_dataset_id, 1);
% Decided by Jess Haley, 2026-10-22 [dataset session reference]: the dropped
% session's reference becomes the dataset entity's local_identifier
verifyEqual(testCase, char(hits{1}.get('local_identifier')), 'the_dataset_session');
verifyEqual(testCase, rep.dataset_local_identifier_from_session, 1);
verifyEqual(testCase, rep.dataset_local_identifier_conflicts, 0);
% and no relation is left pointing from that id to itself
for k = 1:numel(out.migrated)
    d = out.migrated{k};
    if strcmp(d.get('document_class.class_name'), 'directed_relation')
        verifyNotEqual(testCase, depVal(d, 'child_id'), depVal(d, 'parent_id'), ...
            'a relation from the dataset to itself');
    end
end
end


function testADifferentDatasetLocalIdentifierIsKeptAndCounted(testCase)
% [dataset session reference], the other direction: "if the dataset already
% has a different `local_identifier`, nothing is overwritten and the conflict
% is counted". Two v1 session documents stored with the dataset: the first
% reference fills the slot, the second differs and is counted, not written.
mk = @(id, ref) struct('document_class', struct('class_name', 'session', ...
        'class_version', '1.0.0', 'superclasses', struct('class_name', {'base'}, ...
        'class_version', {'1.0.0'})), ...
    'base', struct('id', id, 'session_id', 'dsid_1', 'name', 'ts', ...
        'datestamp', '2024-06-01T12:00:00.000Z'), ...
    'session', struct('reference', ref));
batch = {jsonencode(datasetRemoteDoc()), jsonencode(mk('s_a', 'first_ref')), ...
    jsonencode(mk('s_b', 'second_ref'))};
out = did2.convert.v1_to_v2(batch, 'Validate', false, 'TargetVersion', 'did_v2');
[out, rep] = did2.convert.resolveDatasetEntities(out, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep.session_entities_dropped_dataset_id, 2, 'DENOMINATOR');
verifyEqual(testCase, rep.dataset_local_identifier_from_session, 1);
verifyEqual(testCase, rep.dataset_local_identifier_conflicts, 1);
ds = allOfClassJ(out.migrated, 'dataset');
assertEqual(testCase, numel(ds), 1);
verifyEqual(testCase, char(ds{1}.get('local_identifier')), 'first_ref', ...
    'the first reference is kept; the second does not overwrite it');
end


% ============ regression: relations carry no stale subject_relation block =====

function testDirectedRelationsHaveNoSubjectRelationBlock(testCase)
% subject_relation was renamed to `relation` (abstract, no fields) -> migrators
% must NOT emit a subject_relation property block, or the doc fails validation
% with "undeclared top-level block subject_relation" and quarantines (the JH
% 163k-orphan regression). Check the element + subject_group relation emitters.
outs = {runJUnit(elementDoc('unit3', 'spikes', 'ndi.neuron', 0, 'subj_007', 'probe_1')), ...
        runJ(subjectGroupWithMembers())};
for i = 1:numel(outs)
    for k = 1:numel(outs{i}.migrated)
        d = outs{i}.migrated{k};
        if strcmp(d.get('document_class.class_name'), 'directed_relation')
            verifyError(testCase, @() d.get('subject_relation'), ?MException, ...
                'a directed_relation still carries a subject_relation block');
            supers = d.get('document_class.superclasses');
            verifyEqual(testCase, supers(1).class_name, 'relation');
        end
    end
end
end

function v1 = subjectGroupWithMembers()
v1 = struct();
v1.document_class = struct('class_name', 'subject_group', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id_1', 'subject_id_2'}, 'value', {'m_1', 'm_2'});
v1.base = struct('id', 'grp_9', 'session_id', 'aa_99', ...
    'name', 'cohortC', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.subject_group = struct('group_name', 'cohortC', 'description', '');
end

function testDaqreaderNdrWithADifferentNdrClassIsCarriedAsV1(testCase)
% [restated values checked] (Jess Haley, 2026-10-26): `ndi_daqreader_ndr_class`
% is dropped only when it restates `daqreader.ndi_daqreader_class` (equal in
% the one Dab document); one that differs is carried whole as v1.
body = struct();
body.document_class = struct('class_name', 'daqreader_ndr', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base',      'class_version', '1.0.0'), ...
                      struct('class_name', 'daqreader', 'class_version', '1.0.0')]);
body.depends_on = struct('name', {}, 'value', {});
body.base = struct('id', 'ndr_2', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.daqreader = struct('ndi_daqreader_class', 'ndi.daq.reader.mfdaq.ndr');
body.daqreader_ndr = struct('ndi_daqreader_ndr_class', 'ndi.daq.reader.mfdaq.other', ...
    'ndr_reader_string', 'intan');
did2.convert.reportNote('reset');
out = did2.convert.migrators_j.daqreader_ndr(body);
notes = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
verifyTrue(testCase, iscell(out) && isscalar(out) && isequaln(out{1}, body), ...
    'returned unchanged');
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry was not noted');
verifyTrue(testCase, contains(notes.carried_as_v1.distinct_details{1}, ...
    'ndi_daqreader_ndr_class'));
end

function testDaqreaderNdrWithAFileExtensionIsCarriedAsV1(testCase)
% [generic stage is lossless] (Jess Haley, 2026-10-25): `file_extension` is
% written nowhere on the v2 output (acquisition_reader declares software_id
% and reader_string only) and restated nowhere, so a document that sets one
% is carried whole as v1 instead of losing it.
body = struct();
body.document_class = struct('class_name', 'daqreader_ndr', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base',      'class_version', '1.0.0'), ...
                      struct('class_name', 'daqreader', 'class_version', '1.0.0')]);
body.depends_on = struct('name', {}, 'value', {});
body.base = struct('id', 'ndr_3', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.daqreader = struct('ndi_daqreader_class', 'ndi.daq.reader.mfdaq.ndr');
body.daqreader_ndr = struct('ndi_daqreader_ndr_class', 'ndi.daq.reader.mfdaq.ndr', ...
    'ndr_reader_string', 'intan', 'file_extension', '.rhd');
did2.convert.reportNote('reset');
out = did2.convert.migrators_j.daqreader_ndr(body);
notes = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
verifyTrue(testCase, iscell(out) && isscalar(out) && isequaln(out{1}, body));
verifyTrue(testCase, isfield(notes, 'carried_as_v1') && ...
    contains(notes.carried_as_v1.distinct_details{1}, 'file_extension'));
end

function testMfdaqIngestedIsHandedOnAsV1WithItsEpochid(testCase)
% Chunk c used to de-encode daqreader_mfdaq_epochdata_ingested onto the
% generic daqreader_epochdata_ingested (the mfdaq `parameters` block moved onto
% the parent, the mfdaq block removed). Since [retired classes leave V2]
% (Decided by Jess Haley, 2026-10-25, step (1)) the retired class is not
% written: the migrator returns the v1 document unchanged, handed on as v1
% (v1_to_v2 HAND_ON_CLASSES). The epochid block is still the epoch identity.
%
% THE `epochid` ASSERTION IS INVERTED FROM WHAT IT USED TO BE. This test
% required `epochid` to be ABSENT, on chunk (b)'s premise that "the epoch link is
% the epochid dep". There is no epochid dependency in did_v1 -- all three NDI
% ingest templates declare exactly one, daqreader_id, and epochid is a
% SUPERCLASS whose block holds the epoch-id STRING, set by both concrete
% writers. The migrator was deleting it outright, destroying the only record of
% which epoch the ingested bytes belong to, and this test was pinning that
% behaviour in place. A test written from the same wrong reading as the code
% cannot catch the code.
body = struct();
body.document_class = struct('class_name', 'daqreader_mfdaq_epochdata_ingested', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
        struct('class_name', 'daqreader_epochdata_ingested', 'class_version', '1.0.0')]);
body.depends_on = struct('name', {'daqreader_id'}, 'value', {'dr_1'});
body.base = struct('id', 'mfdaq_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.epochid = struct('epochid', 't00001');
body.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {{'dev_local_time'}}, 't0_t1', [0, 10]));
body.daqreader_mfdaq_epochdata_ingested = struct('parameters', ...
    struct('sample_analog_segment', 1000000, 'sample_digital_segment', 1000000));
out = did2.convert.migrators_j.daqreader_mfdaq_epochdata_ingested(body);
verifyEqual(testCase, did2.unittest.helpers.classKey(out), 'daqreader_mfdaq_epochdata_ingested');
verifyTrue(testCase, isequaln(out, body), 'handed on unchanged');
% the mfdaq `parameters` stay where v1 wrote them, epochtable preserved
verifyEqual(testCase, out.daqreader_mfdaq_epochdata_ingested.parameters.sample_analog_segment, 1000000);
verifyTrue(testCase, isfield(out.daqreader_epochdata_ingested, 'epochtable'));
% the epochid block SURVIVES -- it is the epoch identity, not a stale duplicate
verifyTrue(testCase, isfield(out, 'epochid'), ...
    'epochid is a did_v1 superclass block, not a dependency -- it must survive');
verifyEqual(testCase, out.epochid.epochid, 't00001');
end

function testElementEpochIsHandedOnUnchanged(testCase)
% Chunk e renamed element_epoch to the retired acquisition_epoch (its clocks as
% records). Since [retired classes leave V2] (Decided by Jess Haley,
% 2026-10-25, step (1)) the migrator returns the v1 document unchanged, handed
% on as v1 (v1_to_v2 HAND_ON_CLASSES); the clocks are read by the batch passes
% (did2.convert.elementEpochClockRecords), as the migrator read them.
body = struct();
body.document_class = struct('class_name', 'element_epoch', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base',    'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid', 'class_version', '1.0.0')]);
body.depends_on = struct('name', {'element_id'}, 'value', {'sub_1'});
body.base = struct('id', 'ee_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.epochid = struct('epochid', 't00001');
body.element_epoch = struct('epoch_clock', 'dev_local_time', 't0_t1', [0; 930.35]);
out = did2.convert.migrators_j.element_epoch(body);
verifyTrue(testCase, isequaln(out, body), 'handed on unchanged');
verifyEqual(testCase, did2.unittest.helpers.classKey(out), 'element_epoch');
clocks = did2.convert.elementEpochClockRecords(out);
verifyEqual(testCase, clocks(1).name, 'dev_local_time');
verifyEqual(testCase, clocks(1).t0, 0);
verifyEqual(testCase, clocks(1).t1, 930.35);
end

function testDistanceMetadataIsCarriedWholeAsV1(testCase)
% INVERTED 2026-10-29 from testDistanceMetadataReshapesFlatEndpoints, which
% asserted that the FLAT v1 distance_metadata (ontologyNode_A/_B,
% integerIDs_A/_B, ontologyStringValues_A/_B, ontologyNumericValues_A/_B,
% units) was reshaped 1 -> 1 into the V_eta retire class `distance_metadata`
% (a nested `endpoints` array + a `units` term). Since [reshaped retire
% classes carried] (Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md, "B"): v1 `distance_metadata` is "carried
% whole as v1 for now, not reshaped into [its] retire class"; the reshape
% waits for its v2 home. So the same document comes back as its untouched v1
% source, noted under register row carry-147. What stays true: no
% length_observation and no endpoint relation is written.
v1 = struct();
v1.document_class = struct('class_name', 'distance_metadata', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'element_id'}, 'value', {'elem_9'});
v1.base = struct('id', 'dm_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.distance_metadata = struct( ...
    'ontologyNode_A', 'animal_9',   'integerIDs_A', 1, ...
    'ontologyNumericValues_A', [],  'ontologyStringValues_A', 'uid_a1,uid_a2', ...
    'ontologyNode_B', 'patch_9',    'integerIDs_B', [2 3], ...
    'ontologyNumericValues_B', [],  'ontologyStringValues_B', 'uid_b1', ...
    'units', 'NCIT:C48367');

bodies = did2.convert.migrators_j.distance_metadata(v1);
verifyEqual(testCase, numel(bodies), 1, 'the v1 source only');
verifyTrue(testCase, isequaln(bodies{1}, v1), 'returned untouched');

out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
doc = out.migrated{1};
verifyEqual(testCase, char(doc.get('document_class.schema_version')), 'did_v1');
verifyEqual(testCase, char(doc.get('document_class.class_name')), 'distance_metadata');
% the flat per-endpoint fields are kept as v1 wrote them; no endpoints array
s = doc.toStruct();
verifyEqual(testCase, s.distance_metadata.ontologyNode_A, 'animal_9');
verifyEqual(testCase, s.distance_metadata.ontologyStringValues_B, 'uid_b1');
verifyFalse(testCase, isfield(s.distance_metadata, 'endpoints'));
verifyTrue(testCase, startsWith(out.summary.migration_notes.carried_as_v1.distinct_details{1}, ...
    '[carry-147] needs_mapping: '), 'the note cites carry-147');
verifyTrue(testCase, contains(out.summary.migration_notes.carried_as_v1.distinct_details{1}, ...
    'distance and its metadata are one statement'), 'the note names the decision');
% NOT a length_observation and no endpoint relation minted
names = cellfun(@(d) did2.unittest.helpers.classKey(d), out.migrated, 'UniformOutput', false);
verifyFalse(testCase, any(strcmp(names, 'observation+length')));
verifyFalse(testCase, any(strcmp(names, 'directed_relation')));
end

function testPyraviewFoldsToObservationPlusSampledBody(testCase)
% #9 pattern-setter: pyraview (a multi-resolution signal pyramid) dissolves into a
% body-backed voltage_observation + ONE sampled_body PER RESOLUTION LEVEL + a
% session anchor. 1 -> 2+N.
%
% The levels are KEPT, not dropped. All level bodies share the statement (the
% observation) -- the multi-body-per-statement stream sampled_body was designed
% for -- and are told apart by the time axis spacing, the per-level rate, level 1
% native. Each body owns exactly its level_k.bin. A pyramid is a precomputed
% performance cache, not a disposable thumbnail, so nothing is discarded.
% (Decided in review; commit 7ce8e8c superseded the earlier drop-the-levels fold.)
%
% This comment previously read "The decimated levels are dropped (regenerable
% cache)" -- text left over from the superseded design, sitting nineteen lines
% above assertions that require the opposite. It was read as the decision.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
body = struct();
body.document_class = struct('class_name', 'pyraview', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'filter',  'class_version', '1.0.0'), ...
                      struct('class_name', 'base',    'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid', 'class_version', '1.0.0')]);
body.depends_on = struct('name', {'element_id'}, 'value', {'sub_7'});
body.base = struct('id', 'pv_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.pyraview = struct('label', 'lfp', 'nativeRate', 1000, ...
    'nativeStartTime', 0, 'channels', 4, 'dataType', 'int16', ...
    'decimationSamplingRates', [1000 500]);
% THE EPOCH INTERVAL IS PART OF THE FIXTURE BECAUSE IT IS PART OF THE DOCUMENT:
% pyraview.json declares `epochclocktimes` as a superclass, and the real PRED
% document carries it. The fixture omitted it, which mattered once the axis fold
% landed -- v1 records NO sample count anywhere, so the per-level extent is
% derivable only from this interval and the level's rate, and a fixture without
% it silently exercises the no-axes path instead of the one the assertions below
% are about. 10 s at 1000 Hz -> 10000 samples; the decimated level, 500 Hz -> 5000.
body.epochclocktimes = struct('clocktype', 'dev_local_time', 't0_t1', [0 10]);
body.files = struct('file_list', {{'level1.bin', 'level2.bin'}});

out = did2.convert.migrators_j.pyraview(body);
verifyClass(testCase, out, 'cell');
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(names, 'observation+voltage')));
verifyTrue(testCase, any(strcmp(names, did2.unittest.helpers.timeClassName())));
% ONE sampled_body per stored level (2 here) -> 1 obs + 2 bodies + 1 anchor
sbods = out(strcmp(names, 'sampled_body'));
verifyEqual(testCase, numel(sbods), 2);

obs = out{find(strcmp(names, 'observation+voltage'), 1)};
verifyEqual(testCase, did2.document.idOf(obs), 'pv_1');
verifyTrue(testCase, did2.unittest.helpers.valueIsExternal(obs));   % #88: the value lives in bodies
verifyEqual(testCase, did2.document.blockOf(obs, 'value').data_type, 'int16');
% [variable terms batch 1] (Jess Haley, 2026-11-19): AFO:AFR_0001916 "voltage"
% by node; the v1 label, exactly as written, in the observation's notes
verifyEqual(testCase, did2.document.blockOf(obs, 'statement').variable.node, 'AFO:AFR_0001916');
verifyEqual(testCase, did2.document.blockOf(obs, 'statement').notes, 'lfp');
verifyEqual(testCase, depValue(obs, 'entity_id'), 'sub_7');
% every level body shares the statement (the observation) and owns one file;
% levels are told apart by dt (native 1/1000 vs decimated 1/500)
for j = 1:numel(sbods)
    verifyEqual(testCase, depValue(sbods{j}, 'owner_id'), 'pv_1');   % #88: owner_id
    % `datum` collapsed (signed sec.5); the encoding is on the STATEMENT now,
    % normalised -- 'int16' is already canonical, so no source spelling is kept.
    verifyFalse(testCase, isfield(did2.document.blockOf(sbods{j}, 'data'), 'datum'));   % #88: the `data` block
    verifyEqual(testCase, numel(sbods{j}.files.file_list), 1);
end
% THE AXES ARE POSITIONAL, AND THIS IS THE ASSERTION THAT SAYS SO. The schema's
% `axes` documentation is `axes[k] IS array dimension k`, so the ORDER is load
% bearing and not a presentation detail. ccfb1eb shipped a one-entry list
% holding `channel`, which asserts that array dimension 1 is channels; the NDI
% writer slices `data(start_idx:end_idx, :)`, so dimension 1 is SAMPLES. The
% whole MATLAB suite was green over that defect because nothing here looked at
% axes at all -- the file's own lesson, that a test written from the same
% premise as the code cannot catch the code, in its weaker form: there was no
% test, so there was no premise to be wrong about.
for j = 1:numel(sbods)
    % #88: `axes` became `data.keys`; AMENDMENT 6: `data.dimensions`, each
    % with its positions as a covariate along it
    ax = did2.unittest.helpers.axesOf(sbods{j});
    verifyEqual(testCase, numel(ax), 2, ...
        'both dimensions or neither -- a positional list has no partial mode');
    verifyEqual(testCase, ax(1).term.name, 'time');
    verifyEqual(testCase, lower(ax(2).term.name), 'channel');   % the registry's label (NCIT:C44170 'Channel', did-schema 34a15e2 [channel types])
    verifyEqual(testCase, ax(2).n, 4);          % the `channels` field
    % the channel's 1..4 numbering only repeated the positions: a bare
    % dimension (Jess Haley 2026-10-22, 6.2a and "yes" to 1..n)
    verifyEqual(testCase, ax(2).nCov, 0, 'no index covariate along channel');
    verifyNotEmpty(testCase, ax(1).cov.origin, 'the time covariate is origin + spacing');
end
% Levels are told apart by the spacing of the time covariate on `data` now, not
% by the retired sample_time.dt -- that block is no longer written here (step 5
% of the signed build order), and writing the cadence into both would store one
% fact twice.
dts = sort(arrayfun(@(k) did2.document.blockOf(sbods{k}, 'data').covariates(1).source_spacing, ...   % the new numeric shape
    1:numel(sbods)));
verifyEqual(testCase, dts, [1e-3 2e-3], 'AbsTol', 1e-9);
% and by extent: 10 s at 1000 Hz and at 500 Hz. `n` was hardcoded 0 on every
% body until this change, on bodies with real bytes attached.
ns = sort(arrayfun(@(k) did2.document.blockOf(sbods{k}, 'data').dimensions(1).n, 1:numel(sbods)));
verifyEqual(testCase, ns, [5000 10000]);
verifyFalse(testCase, isfield(sbods{1}, 'sampled_body') ...
    && isfield(sbods{1}.sampled_body, 'sample_time'));
end

function body = spikewavesBody()
% Fixture built from the NDI TEMPLATE (ndi_common/database_documents/apps/
% spikeextractor/spikewaves.json). ONE property field; both counts the old
% fixture carried live in the spikewaves.vsw binary header, not in the document.
body = struct();
body.document_class = struct('class_name', 'spikewaves', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'epochid', 'app'}, ...
                           'class_version', {'1.0.0', '1.0.0', '1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'sub_5'), ...
                    struct('name', 'extraction_parameters_id', 'value', 'sep_1')];
body.base = struct('id', 'sw_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.spikewaves = struct('extraction_name', 'thresh_5sd');
body.files = struct('file_list', {{'spikewaves.vsw', 'spiketimes.bin'}});
end

function testSpikewavesDefersToSecondPass(testCase)
% The old fold declared a sampled_body of n = num_spikes data of shape
% samples_per_spike. Neither field exists, so both defaulted to 0 and every
% document described an extraction of ZERO spikes of ZERO samples -- a
% fabricated measurement that validates cleanly and that neither Phase 1
% counter can see. The real counts are in the .vsw header. Since 2026-11-10
% ([spike waveforms built now]) the migrator reads the two files' bytes; this
% fixture attaches none it can read, so the document is carried whole as v1
% (testMigratorsJSpikewaves covers the conversion).
out = did2.convert.migrators_j.spikewaves(spikewavesBody());
verifyClass(testCase, out, 'cell');
verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'spikewaves');
verifyEqual(testCase, out{1}.spikewaves.extraction_name, 'thresh_5sd');
% the bytes ride along untouched, and no stray anchor is left behind
verifyEqual(testCase, numel(out{1}.files.file_list), 2);
verifyFalse(testCase, isfield(out{1}, 'subject_statement'));
end

function testSpikewavesRejectsInventedShape(testCase)
body = spikewavesBody();
body.spikewaves = struct('extraction_name', 'thresh_5sd', ...
    'num_spikes', 120, 'samples_per_spike', 32, 'sample_rate', 30000);
verifyError(testCase, @() did2.convert.migrators_j.spikewaves(body), ...
    'did2:convert:spikewavesInventedShape');
end

function body = binnedSpikeRateBody()
% Fixture built from the NDI TEMPLATE (ndi_common/database_documents/apps/
% vhlab_voltage2firingrate/binnedspikeratevm.json). The bin width is
% parameters.binsize -- nested, and spelled without the underscore -- and there
% is no bin count anywhere in the class.
body = struct();
body.document_class = struct('class_name', 'binnedspikeratevm', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'epochid', 'app'}, ...
                           'class_version', {'1.0.0', '1.0.0', '1.0.0'}));
body.depends_on = [ struct('name', 'vmspikefilteringparameters_id', 'value', 'vfp_1'), ...
                    struct('name', 'element_id', 'value', 'sub_3')];
body.base = struct('id', 'br_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.binnedspikeratevm = struct( ...
    'parameters', struct('binsize', 0.030, 'vm_baseline_correction', 0, ...
        'vm_baseline_correct_time', 0, 'vm_baseline_correct_func', 'median', ...
        'number_of_points', 0), ...
    'voltage_observations', '', 'firingrate_observations', '', ...
    'stimids', '', 'timepoints', '', 'exactbintime', '');
end

function testBinnedSpikeRateDefersToSecondPass(testCase)
% Two reasons this cannot be repaired by renaming, both from a missing writer:
% the payload fields are "string"-typed with an undocumented encoding, and
% nothing states whether the binned values are rates or spikes-per-bin -- at the
% template's 0.030 s binsize those differ by 33x. The old code hardcoded Hz on a
% series of ZERO samples at dt = 0. NDI-matlab, NDIcalc-vis/-ephys/-marder/
% -birren and vhlab-toolbox were all searched; no writer exists in any of them.
out = did2.convert.migrators_j.binnedspikeratevm(binnedSpikeRateBody());
verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'binnedspikeratevm');
verifyEqual(testCase, out{1}.binnedspikeratevm.parameters.binsize, 0.030, 'AbsTol', 1e-12);
verifyFalse(testCase, isfield(out{1}, 'subject_statement'));
end

function testBinnedSpikeRateRejectsInventedShape(testCase)
% bin_size and the real parameters.binsize differ by one underscore and one
% nesting level; the guard is on the flat, underscored spelling only.
body = binnedSpikeRateBody();
body.binnedspikeratevm = struct('bin_size', 0.05, 'num_bins', 600);
verifyError(testCase, @() did2.convert.migrators_j.binnedspikeratevm(body), ...
    'did2:convert:binnedSpikeRateInventedShape');
end

function body = vmSpikeSummaryBody()
% Fixture built from the NDI TEMPLATE (ndi_common/database_documents/apps/
% vhlab_voltage2firingrate/vmspikesummary.json). The class is a mean spike
% WAVEFORM plus eight spike-shape medians -- not the four firing-summary scalars
% the old fixture carried, none of which exist. Everything is an ARRAY.
body = struct();
body.document_class = struct('class_name', 'vmspikesummary', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'epochid'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'sub_2'), ...
                    struct('name', 'spike_extraction_id', 'value', 'se_1')];
body.base = struct('id', 'vs_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.epochid = struct('epochid', 't00001');
body.vmspikesummary = struct( ...
    'mean_spikewave', [0 -0.5 -62.5 10 0], 'sample_times', [0 1 2 3 4], ...
    'number_of_spikes', 249, ...
    'median_spikekink_vm', -45.2, 'median_voltageofhalfmaximum', -20.1, ...
    'median_fullwidthhalfmaximum', 0.0011, ...
    'median_presk_halfwidthmaximum', 0.0004, ...
    'median_postsk_halfwidthmaximum', 0.0007, ...
    'median_max_dvdt', 180.4, 'median_kink_index', 2.3, ...
    'slope_criterion', '20');
end

function testVmSpikeSummaryDefersToSecondPass(testCase)
% The old fold dispatched on mean_vm / mean_firing_rate / num_spikes /
% recording_duration, emitting one inline scalar observation per hit. The real
% class shares NO field name with that. num_spikes vs number_of_spikes is the
% only near-miss, and even corrected it would have failed: the real field is an
% ARRAY and the migrator required isscalar. All four reads missed, so the
% document already fell through to carry-unchanged -- a passthrough the counter
% can see, which is why this was wrong rather than destructive.
out = did2.convert.migrators_j.vmspikesummary(vmSpikeSummaryBody());
verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'vmspikesummary');
verifyEqual(testCase, out{1}.vmspikesummary.number_of_spikes, 249);
verifyEqual(testCase, out{1}.vmspikesummary.median_max_dvdt, 180.4, 'AbsTol', 1e-9);
% the extraction edge the old tombstone did not declare is carried
verifyEqual(testCase, depValue(out{1}, 'spike_extraction_id'), 'se_1');
verifyFalse(testCase, isfield(out{1}, 'subject_statement'));
end

function testVmSpikeSummaryRejectsInventedShape(testCase)
body = vmSpikeSummaryBody();
body.vmspikesummary = struct('mean_vm', -62.5, 'mean_firing_rate', 8.3, ...
    'num_spikes', 249, 'recording_duration', 30.0);
verifyError(testCase, @() did2.convert.migrators_j.vmspikesummary(body), ...
    'did2:convert:vmSpikeSummaryInventedShape');
end

function testContrastTuningFoldsToCalculationLeaf(testCase)
% UPDATED 2026-10-25 ([generic stage is lossless]): the fixture states a
% field the fold has no home for, so the migrator carries it whole as v1;
% foldPlaceable asserts that, removes exactly the fields the carry names, and
% folds what is left -- the assertions below are about the placed fields.
% contrast_tuning -> the contrast_tuning_calculation leaf, id-preserved (did-schema
% #88). UPDATED for #88: a calculation REQUIRES operating_system_id, read from the
% v1 `app.os`, so the fixture now carries the `app` block every real calculator
% document has (ndi.app.newdocument stamps it; all Soph *_calc samples carry it).
% (Since 2026-10-21 a document without it still folds, with no
% operating_system_id -- see testCalculationWithNoOperatingSystemFoldsWithoutTheEdge.) Out: leaf + session anchor +
% three software entities (app, os, interpreter), each with a version assertion.
body = struct();
body.document_class = struct('class_name', 'contrast_tuning', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'sub_8'), ...
                    struct('name', 'stimulus_tuningcurve_id', 'value', 'tc_1')];
body.base = struct('id', 'ct_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = calcAppJ('ndi.calc.vis.contrast');
body.contrast_tuning = struct( ...
    'properties', struct('response_units', 'spikes/s', 'response_type', 'mean'), ...
    'tuning_curve', struct('contrast', [0 0.25 0.5 1], 'mean', [2 5 9 12]));

out = foldPlaceable(testCase, @did2.convert.migrators_j.contrast_tuning, body);
verifyEqual(testCase, numel(out), 10);   % + the program entity and the calculator's "part of" it ([software components are named as their repo calls them], 2026-12-11)
leaf = calcLeafJ(testCase, out, 'contrast_tuning_calculation', 'ct_1', 'sub_8');
verifyEqual(testCase, depValue(leaf, 'input_id'), 'tc_1');
verifyEqual(testCase, did2.unittest.helpers.termNode(did2.document.blockOf(leaf, 'interaction').method.term), did2.unittest.helpers.techniqueNode('contrast', 'OBI:0200072'));   % [calculator provenance is software and technique], 2026-12-11   % [tuning fits use curve fitting now], Jess Haley 2026-10-27
verifyEqual(testCase, did2.unittest.helpers.valueCell(leaf).mean, [2 5 9 12]);
verifyEqual(testCase, did2.document.blockOf(leaf, 'data').covariates(1).numeric, [0 0.25 0.5 1]);
verifyEqual(testCase, lower(did2.document.blockOf(leaf, 'data').dimensions(1).term.name), 'contrast');
end


function testOrientationDirectionTuningFoldsToCalculationLeaf(testCase)
% UPDATED 2026-10-25 ([generic stage is lossless]): the fixture states a
% field the fold has no home for, so the migrator carries it whole as v1;
% foldPlaceable asserts that, removes exactly the fields the carry names, and
% folds what is left -- the assertions below are about the placed fields.
% orientation_direction_tuning -> orientation_direction_tuning_calculation,
% id-preserved (#88). UPDATED for #88: app block added (operating_system_id is
% required); `vector` lands on the leaf's circular_statistics, significance on
% tuning_curve_calculation, the `fit` block on model_fit, the direction axis on
% data.keys, and the consumed curve on input_id (was derived_from_1).
body = struct();
body.document_class = struct('class_name', 'orientation_direction_tuning', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'neuron_1'), ...
                    struct('name', 'stimulus_tuningcurve_id', 'value', 'tc_1')];
body.base = struct('id', 'odt_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = calcAppJ('ndi.calc.vis.oridir');
body.orientation_direction_tuning = struct( ...
    'properties', struct('response_units', 'spikes/s'), ...
    'tuning_curve', struct('direction', [0 90 180 270], 'mean', [10 2 9 3]), ...
    'vector', struct('orientation_preference', 47.5, 'circular_variance', 0.3), ...
    'significance', struct('visual_response_anova_p', 0.002), ...
    'fit', struct('hwhh', 22.0));

out = foldPlaceable(testCase, @did2.convert.migrators_j.orientation_direction_tuning, body);
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyEqual(testCase, numel(out), 10);   % + the program entity and the calculator's "part of" it ([software components are named as their repo calls them], 2026-12-11)
verifyFalse(testCase, any(strcmp(names, 'observation+frequency')));   % not decomposed
verifyFalse(testCase, any(strcmp(names, 'observation+angle')));
leaf = calcLeafJ(testCase, out, 'orientation_direction_tuning_calculation', 'odt_1', 'neuron_1');
verifyEqual(testCase, depValue(leaf, 'input_id'), 'tc_1');
verifyEqual(testCase, did2.unittest.helpers.termNode(did2.document.blockOf(leaf, 'interaction').method.term), did2.unittest.helpers.techniqueNode('oridir', 'OBI:0200072'));   % [calculator provenance is software and technique], 2026-12-11   % [tuning fits use curve fitting now], Jess Haley 2026-10-27
verifyEqual(testCase, did2.document.blockOf(leaf, 'data').covariates(1).numeric, [0 90 180 270]);
verifyEqual(testCase, did2.unittest.helpers.valueCell(leaf).mean, [10 2 9 3]);
verifyEqual(testCase, did2.unittest.helpers.tuningSummary(leaf, 'significance').visual_response_anova_p, ...
    0.002, 'AbsTol', 1e-9);
cs = did2.unittest.helpers.tuningSummary(leaf, 'circular_statistics');   % [tuning summaries in the value]
verifyEqual(testCase, cs.orientation_preference, 47.5, 'AbsTol', 1e-9);
verifyEqual(testCase, cs.circular_variance, 0.3, 'AbsTol', 1e-9);
mf = did2.unittest.helpers.tuningSummary(leaf, 'model_fit');   % [one fit entry], Jess Haley 2026-10-22
verifyEqual(testCase, numel(mf), 1);
verifyEqual(testCase, mf(1).metrics.half_width_at_half_maximum, 22.0, 'AbsTol', 1e-9);
end


function testOridirtuningCalcUndefersToLeaf(testCase)
% UPDATED 2026-10-25 ([generic stage is lossless]): the fixture states a
% field the fold has no home for, so the migrator carries it whole as v1;
% foldPlaceable asserts that, removes exactly the fields the carry names, and
% folds what is left -- the assertions below are about the placed fields.
% The ndi.calc.vis.oridir OUTPUT document folds 1 -> 1, id-preserved, into the
% SAME leaf as its result sibling. UPDATED for #88: input_parameters ->
% interaction.method.parameters (a list of entries); the app block -> a software
% entity (software_id), the os -> operating_system_id and the interpreter ->
% interpreter_id, each a `software` entity with a version text_assertion (the
% runtime_environment entity was deleted, #73 item 53); the consumed curve ->
% input_id.
body = struct();
body.document_class = struct('class_name', 'oridirtuning_calc', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'orientation_direction_tuning'; 'tuning_fit'}, ...
                           'class_version', {'1.0.0'; '1.0.0'; '1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'neuron_9'), ...
                    struct('name', 'stimulus_tuningcurve_id', 'value', 'tc_9')];
body.base = struct('id', 'oc_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = struct('name', 'ndi.calc.vis.oridir', 'version', '1.2', ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', 'os', 'Linux', ...
    'os_version', '22.04', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
% (a setting the name table holds: [parameter names map by table], Jess Haley,
% 2026-10-27; a name outside it carries the document)
body.oridirtuning_calc = struct('input_parameters', ...
    struct('independent_label', 'direction'));
body.orientation_direction_tuning = struct( ...
    'properties', struct('response_units', 'spikes/s'), ...
    'tuning_curve', struct('direction', [0 90 180 270], 'mean', [10 2 9 3]), ...
    'vector', struct('orientation_preference', 47.5));

out = foldPlaceable(testCase, @did2.convert.migrators_j.oridirtuning_calc, body);
verifyEqual(testCase, numel(out), 10);   % + the program entity and the calculator's "part of" it ([software components are named as their repo calls them], 2026-12-11)
leaf = calcLeafJ(testCase, out, 'orientation_direction_tuning_calculation', 'oc_1', 'neuron_9');
verifyEqual(testCase, depValue(leaf, 'input_id'), 'tc_9');
verifyEqual(testCase, paramTextJ(leaf, 'independent label'), 'direction');
sw = entityByNameJ(out, 'ndi.calc.vis.oridir');
verifyEqual(testCase, did2.document.blockOf(sw, 'entity').local_identifier, 'ndi.calc.vis.oridir@1.2');
verifyEqual(testCase, depValue(leaf, 'software_id'), did2.document.idOf(sw));
os = entityByNameJ(out, 'Linux');
verifyEqual(testCase, depValue(leaf, 'operating_system_id'), did2.document.idOf(os));
it = entityByNameJ(out, 'MATLAB');
verifyEqual(testCase, depValue(leaf, 'interpreter_id'), did2.document.idOf(it));
verifyEqual(testCase, did2.document.blockOf(leaf, 'data').covariates(1).numeric, [0 90 180 270]);
end


function testACalculatorsInnerDependsOnThatRestatesTheEdgesIsNotACarry(testCase)
% [restated values checked] (Jess Haley, 2026-10-26): the calculator block's
% inner `depends_on` copy is left unwritten when it restates the top-level
% edges (measured equal on every held document), so it is never the reason a
% document is carried.
body = oridirCalcInnerDepsBodyJ();
did2.convert.reportNote('reset');
did2.convert.migrators_j.oridirtuning_calc(body);
notes = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
if isfield(notes, 'carried_as_v1')
    verifyFalse(testCase, contains(notes.carried_as_v1.distinct_details{1}, 'depends_on'), ...
        notes.carried_as_v1.distinct_details{1});
end
end

function testACalculatorsInnerDependsOnThatDiffersIsCarriedAsV1(testCase)
% ... and one that does NOT restate them is carried whole as v1, the copy named.
body = oridirCalcInnerDepsBodyJ();
body.oridirtuning_calc.depends_on(2).value = 'tc_OTHER';
did2.convert.reportNote('reset');
out = did2.convert.migrators_j.oridirtuning_calc(body);
notes = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
verifyTrue(testCase, isscalar(out) && isequaln(out{1}, body), 'returned unchanged');
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry was not noted');
d = notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, contains(d, 'oridirtuning_calc.depends_on (stimulus_tuningcurve_id'), d);
end

function body = oridirCalcInnerDepsBodyJ()
% testOridirtuningCalcUndefersToLeaf's body, with the inner copy NDI's
% calculator writes on its own block (equal to the top-level edges).
body = struct();
body.document_class = struct('class_name', 'oridirtuning_calc', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'orientation_direction_tuning'; 'tuning_fit'}, ...
                           'class_version', {'1.0.0'; '1.0.0'; '1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'neuron_9'), ...
                    struct('name', 'stimulus_tuningcurve_id', 'value', 'tc_9')];
body.base = struct('id', 'oc_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = struct('name', 'ndi.calc.vis.oridir', 'version', '1.2', ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', 'os', 'Linux', ...
    'os_version', '22.04', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
body.oridirtuning_calc = struct('input_parameters', ...
    struct('independent_label', 'direction'), ...
    'depends_on', body.depends_on);
body.orientation_direction_tuning = struct( ...
    'properties', struct('response_units', 'spikes/s'), ...
    'tuning_curve', struct('direction', [0 90 180 270], 'mean', [10 2 9 3]), ...
    'vector', struct('orientation_preference', 47.5));
end

function testContrastSensitivityCalcUndefersToLeaf(testCase)
% The aggregate ndi.calc.vis.contrast_sensitivity output folds 1 -> 1,
% id-preserved, into contrast_sensitivity_calculation. UPDATED for #88: the
% spatial frequencies are the statement's key (data.keys), each RB/RBN/RBNS
% Naka-Rushton variant is one value.model_fit entry per spatial frequency
% (since 2026-11-11, [tuning fit coefficients named by symbol]; one per
% variant before) whose coefficients are a {variable, value} list, input_parameters -> method.parameters, the consumed
% responses -> input_id. INVERTED 2026-10-23 (Jess Haley [contrast sensitivity
% lossless]): the stimulus_presentation_id is an input too (after the
% responses), and `is_modulated_response` 1 -> significance.modulated_response
% true (was dropped). The 0 and absent cases are
% testContrastSensitivityModulatedResponseFalseAndAbsent.
body = struct();
body.document_class = struct('class_name', 'contrast_sensitivity_calc', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'calculator'}, 'class_version', {'1.0.0'; '1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'neuron_cs'), ...
                    struct('name', 'stimulus_response_scalar_id', 'value', 'resp_cs'), ...
                    struct('name', 'stimulus_presentation_id', 'value', 'pres_cs')];
body.base = struct('id', 'cs_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = struct('name', 'ndi.calc.vis.contrast_sensitivity', 'version', '1.0', ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', 'os', 'Linux', ...
    'os_version', '22.04', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
body.contrast_sensitivity_calc = struct('spatial_frequencies', [0.5 1 2 4], ...
    'sensitivity_rb', [10 20 15 5], 'empirical_c50_rb', [0.2 0.3 0.4 0.5], ...
    'parameters_rb', [12 13 14 15; 0.25 0.26 0.27 0.28], ...
    'sensitivity_rbns', [9 18 14 4], ...
    'parameters_rbns', [11 12 13 14; 0.27 0.28 0.29 0.3; 2.1 2.2 2.3 2.4; 1 1.1 1.2 1.3], ...
    'fitless_interpolated_c50', [0.21 0.31 0.41 0.51], ...
    'visual_response_p_bonferroni', [0.01 0.02 0.03 0.04], ...
    'is_modulated_response', 1, 'response_type', 'mean', ...
    'input_parameters', struct('threshold', 1));

out = did2.convert.migrators_j.contrast_sensitivity_calc(body);
verifyEqual(testCase, numel(out), 10);   % + the program entity and the calculator's "part of" it ([software components are named as their repo calls them], 2026-12-11)
leaf = calcLeafJ(testCase, out, 'contrast_sensitivity_calculation', 'cs_1', 'neuron_cs');
verifyEqual(testCase, depValuesJ(leaf, 'input_id'), {'resp_cs', 'pres_cs'});
% INVERTED 2026-10-29 from "the method term is the calculator class
% 'ndi.calc.vis.contrast_sensitivity'": [method terms are general] (Jess Haley,
% 2026-10-26, did-schema V_eta_go_forward_class_audit.md) -- the term names the
% general procedure, a fit (OBI:0200072); the calculator is the software entity.
verifyEqual(testCase, did2.unittest.helpers.termNode(did2.document.blockOf(leaf, 'interaction').method.term), did2.unittest.helpers.techniqueNode('csf', 'OBI:0200072'));   % [calculator provenance is software and technique], 2026-12-11
verifyNotEqual(testCase, lower(char(did2.document.blockOf(leaf, 'interaction').method.term.name)), 'ndi.calc.vis.contrast_sensitivity');
verifyEqual(testCase, paramValueJ(leaf, 'threshold'), 1);
verifyEqual(testCase, did2.document.blockOf(leaf, 'data').covariates(1).numeric, [0.5 1 2 4]);
csv = did2.unittest.helpers.valueCell(leaf);
% UPDATED 2026-11-11 ([tuning fit coefficients named by symbol], Decided by
% Jess Haley, did-schema docs/plans/did_v2_go_forward_class_audit.md): one
% Naka-Rushton fit (EMPTY:0000416) per variant and spatial frequency, the
% variant told by its constraints (RB: n = 1, s = 1; RBNS: none), the
% coefficients named by symbol, the per-SF values on the fit of their
% spatial frequency (the j-th fit of a variant is spatial frequency j)
mfc = csv.model_fit;
if isstruct(mfc); mfc = num2cell(mfc); end
verifyEqual(testCase, numel(mfc), 8);            % rb and rbns at 4 SFs, not rbn
verifyTrue(testCase, all(cellfun(@(e) strcmp(char(e.model.node), 'EMPTY:0000416'), mfc)));
held = cellfun(@(e) constraintTextJ(e), mfc, 'UniformOutput', false);
rbFits = mfc(strcmp(held, 'n=1;s=1'));
verifyEqual(testCase, numel(rbFits), 4);
verifyEqual(testCase, nnz(strcmp(held, '')), 4);   % rbns
verifyEqual(testCase, nnz(strcmp(held, 's=1')), 0);   % no rbn
sens = [10 20 15 5];
c50s = [0.2 0.3 0.4 0.5];
P = [12 13 14 15; 0.25 0.26 0.27 0.28];
for j = 1:4
    rb = rbFits{j};
    % the metrics where the schema declares them: flat, or under `metrics`
    % ([the shared fit entry], Jess Haley, 2026-12-29)
    [met, hmFit] = did2.unittest.helpers.contrastFitMetrics(rb);
    verifyEqual(testCase, met.sensitivity, sens(j));       % metric rides INSIDE its fit
    % [one spelling for the half-maximum point] (Jess Haley, 2026-11-10): the name
    % the loaded schema declares, half_maximum_below once did-schema renames c50
    verifyEqual(testCase, met.(hmFit), c50s(j));
    co = rb.coefficients;
    if iscell(co); co = [co{:}]; end
    verifyEqual(testCase, arrayfun(@fitSymbolT, co, 'UniformOutput', false), {'Rm', 'c50'});
    verifyEqual(testCase, [co.numeric], P(:, j)');   % the new numeric shape: {variable, numeric}
end
% [interpolated values are a list] (Decided by Jess Haley, 2026-10-30, did-schema
% V_eta_go_forward_class_audit.md): one structure, or a list once the loaded
% schema declares it; either way the one entry as stated, and no |response|
% entry (contrast_sensitivity_calc states none)
[iv, ivAbs, nIv] = did2.unittest.helpers.interpolatedEntries(csv.interpolated_values);
verifyEqual(testCase, nIv, 1);
verifyEqual(testCase, iv.(halfMaximumNameJ('interpolated_values')), [0.21 0.31 0.41 0.51]);
verifyEmpty(testCase, fieldnames(ivAbs));
verifyEqual(testCase, csv.significance.visual_response_p_bonferroni, [0.01 0.02 0.03 0.04]);
verifyEqual(testCase, csv.significance.modulated_response, true);
% INVERTED 2026-11-13: [response type harmonics are integers] (Decided by Jess
% Haley, 2026-11-12, did-schema did_v2_go_forward_class_audit.md): v1 `mean`
% is NCIT:C53319 Arithmetic Mean ('mean', no node, until then)
verifyEqual(testCase, char(csv.response_type.node), 'NCIT:C53319');
verifyEqual(testCase, char(csv.response_type.name), 'Arithmetic Mean');
% INVERTED 2026-12-26: [contrast sensitivity is its own variable] (Decided by
% Jess Haley, 2026-12-26, did-schema did_v2_go_forward_class_audit.md;
% did-schema #644). Until then (INVERTED 2026-10-23, [unstated response
% variable]) the variable was the general term EMPTY:0000398 "neural
% response", because contrast_sensitivity_calc carries no response_units. Now
% it is EMPTY:0000599 "contrast sensitivity" (1/threshold contrast), unit
% om:one, whatever the source; the fits' R stays neural response
v = did2.document.blockOf(leaf, 'statement').variable;
verifyEqual(testCase, char(v.node), 'EMPTY:0000599');
verifyEqual(testCase, char(v.name), 'contrast sensitivity');
verifyEqual(testCase, char(csv.response_unit.node), 'om:one');
sw = entityByNameJ(out, 'ndi.calc.vis.contrast_sensitivity');
verifyEqual(testCase, depValue(leaf, 'software_id'), did2.document.idOf(sw));
end


function testContrastSensitivityModulatedResponseFalseAndAbsent(testCase)
% Jess Haley 2026-10-23 [contrast sensitivity lossless]: v1
% is_modulated_response 0 -> significance.modulated_response false; ABSENT ->
% no field at all (the schema's blank is null, so missing never reads as
% false). Neither case leaves a field_dropped note for it.
body = struct();
body.document_class = struct('class_name', 'contrast_sensitivity_calc', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'calculator'}, 'class_version', {'1.0.0'; '1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'neuron_cs'), ...
                    struct('name', 'stimulus_response_scalar_id', 'value', 'resp_cs'), ...
                    struct('name', 'stimulus_presentation_id', 'value', 'pres_cs')];
body.base = struct('id', 'cs_2', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = struct('name', 'ndi.calc.vis.contrast_sensitivity', 'version', '1.0', ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', 'os', 'Linux', ...
    'os_version', '22.04', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
body.contrast_sensitivity_calc = struct('spatial_frequencies', [0.5 1 2 4], ...
    'sensitivity_rb', [10 20 15 5], 'parameters_rb', [12 13 14 15; 0.25 0.26 0.27 0.28], ...
    'visual_response_p_bonferroni', [0.01 0.02 0.03 0.04], ...
    'is_modulated_response', 0, 'response_type', 'mean', ...
    'input_parameters', struct('threshold', 1));

did2.convert.reportNote('reset');
cleanup = onCleanup(@() did2.convert.reportNote('reset'));
out = did2.convert.migrators_j.contrast_sensitivity_calc(body);
leaf = calcLeafJ(testCase, out, 'contrast_sensitivity_calculation', 'cs_2', 'neuron_cs');
verifyEqual(testCase, did2.unittest.helpers.tuningSummary(leaf, 'significance').modulated_response, false);
verifyEqual(testCase, depValuesJ(leaf, 'input_id'), {'resp_cs', 'pres_cs'});

body.contrast_sensitivity_calc = rmfield(body.contrast_sensitivity_calc, 'is_modulated_response');
body.base.id = 'cs_3';
out = did2.convert.migrators_j.contrast_sensitivity_calc(body);
leaf = calcLeafJ(testCase, out, 'contrast_sensitivity_calculation', 'cs_3', 'neuron_cs');
sig = did2.unittest.helpers.tuningSummary(leaf, 'significance');
verifyTrue(testCase, ~isfield(sig, 'modulated_response') || isempty(sig.modulated_response), ...
    'an absent is_modulated_response must not be written (never false)');
notes = did2.convert.reportNote('collect');
if isfield(notes, 'field_dropped')
    verifyFalse(testCase, any(contains(notes.field_dropped.distinct_details, 'is_modulated_response')), ...
        'is_modulated_response is carried now, never reported as field_dropped');
end
end


function v = depValuesJ(b, name)
% Every edge named NAME on a raw body, in order, as a 1xN cellstr (depValue
% returns the first only). Same document_id-then-value precedence as depValue.
v = {};
if ~isfield(b, 'depends_on'); return; end
for k = 1:numel(b.depends_on)
    if ~strcmp(b.depends_on(k).name, name); continue; end
    if isfield(b.depends_on(k), 'document_id') && ~isempty(b.depends_on(k).document_id)
        v{end+1} = char(b.depends_on(k).document_id); %#ok<AGROW>
    elseif isfield(b.depends_on(k), 'value')
        v{end+1} = char(b.depends_on(k).value); %#ok<AGROW>
    end
end
end


function testTuningcurveCalcUndefersToLeaf(testCase)
% UPDATED 2026-10-25 ([generic stage is lossless]): the fixture states a
% field the fold has no home for, so the migrator carries it whole as v1;
% foldPlaceable asserts that, removes exactly the fields the carry names, and
% folds what is left -- the assertions below are about the placed fields.
% The ndi.calc.stimulus.tuningcurve OUTPUT folds 1 -> 1, id-preserved, into the
% concrete tuning_curve_calculation leaf (#88). element_id -> entity_id; the
% inherited stimulus_tuningcurve block is reshaped (response_mean -> value.mean,
% the independent variable -> data.keys); input_parameters -> method.parameters;
% the consumed stimulus_response_scalar -> input_id.
body = struct();
body.document_class = struct('class_name', 'tuningcurve_calc', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'stimulus_tuningcurve'}, ...
        'class_version', {'1.0.0'; '1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'neuron_tc'), ...
                    struct('name', 'stimulus_response_scalar_id', 'value', 'resp_tc')];
body.base = struct('id', 'tcc_1', 'session_id', 'sess_11', 'name', '', ...
    'datestamp', '2024-07-01T12:00:00.000Z');
body.app = struct('name', 'ndi.calc.stimulus.tuningcurve', 'version', '1.0', ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', 'os', 'Linux', ...
    'os_version', '22.04', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
body.stimulus_tuningcurve = struct( ...
    'independent_variable_label', 'contrast', ...
    'independent_variable_value', [0 0.25 0.5 1], ...
    'response_mean', [1 4 8 11], 'response_units', 'Spikes/s');
body.tuningcurve_calc = struct('log', 'ok', ...
    'input_parameters', struct('best_algorithm', 'empirical_maximum'));

out = foldPlaceable(testCase, @did2.convert.migrators_j.tuningcurve_calc, body);
verifyEqual(testCase, numel(out), 10);   % + the program entity and the calculator's "part of" it ([software components are named as their repo calls them], 2026-12-11)
leaf = calcLeafJ(testCase, out, 'tuning_curve_calculation', 'tcc_1', 'neuron_tc');
verifyEqual(testCase, depValue(leaf, 'input_id'), 'resp_tc');
% INVERTED 2026-10-30: [data analysis is the general method] (Jess Haley, did-schema
% V_eta_go_forward_class_audit.md, G29): the method term of a calculation that
% is not a fit is EDAM:operation_2945 "Data analysis"; the calculator is the software.
verifyEqual(testCase, char(did2.document.blockOf(leaf, 'interaction').method.term.node), 'EDAM:operation_2945');
% [term picks batch 3] (Jess Haley, 2026-11-09): best_algorithm is NCIT:C16275
% Algorithm, its value text
verifyEqual(testCase, paramTextJ(leaf, 'Algorithm'), 'empirical_maximum');
verifyEqual(testCase, did2.unittest.helpers.valueCell(leaf).mean, [1 4 8 11]);
verifyEqual(testCase, did2.document.blockOf(leaf, 'data').covariates(1).numeric, [0 0.25 0.5 1]);
sw = entityByNameJ(out, 'ndi.calc.stimulus.tuningcurve');
verifyEqual(testCase, depValue(leaf, 'software_id'), did2.document.idOf(sw));
os = entityByNameJ(out, 'Linux');
verifyEqual(testCase, depValue(leaf, 'operating_system_id'), did2.document.idOf(os));
end


function testStimulusTuningcurveRawFoldsToCalculationLeaf(testCase)
% UPDATED 2026-10-25 ([generic stage is lossless]): the fixture states a
% field the fold has no home for, so the migrator carries it whole as v1;
% foldPlaceable asserts that, removes exactly the fields the carry names, and
% folds what is left -- the assertions below are about the placed fields.
% A raw ndi.app.stimulus.tuning_response curve folds to the SAME leaf class as
% tuningcurve_calc, so stimulus_tuningcurve_id refs resolve to either. UPDATED for
% #88: the fixture carries the `app` block ndi.app.newdocument stamps (an
% operating system is required); a raw curve has no input_parameters, so the
% method carries its term and no parameters.
body = struct();
body.document_class = struct('class_name', 'stimulus_tuningcurve', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'neuron_rt'), ...
                    struct('name', 'stimulus_response_scalar_id', 'value', 'resp_rt')];
body.base = struct('id', 'stc_1', 'session_id', 'sess_11', 'name', '', ...
    'datestamp', '2024-07-01T12:00:00.000Z');
body.app = calcAppJ('ndi.app.stimulus.tuning_response');
body.stimulus_tuningcurve = struct( ...
    'independent_variable_label', 'direction', ...
    'independent_variable_value', [0 90 180 270], ...
    'response_mean', [10 2 9 3], 'response_units', 'Spikes/s');

out = foldPlaceable(testCase, @did2.convert.migrators_j.stimulus_tuningcurve, body);
verifyEqual(testCase, numel(out), 10);   % + the program entity and the calculator's "part of" it ([software components are named as their repo calls them], 2026-12-11)
leaf = calcLeafJ(testCase, out, 'tuning_curve_calculation', 'stc_1', 'neuron_rt');
verifyEqual(testCase, depValue(leaf, 'input_id'), 'resp_rt');
% INVERTED 2026-10-30: [data analysis is the general method] (Jess Haley, did-schema
% V_eta_go_forward_class_audit.md, G29): the method term of a calculation that
% is not a fit is EDAM:operation_2945 "Data analysis"; the calculator is the software.
verifyEqual(testCase, char(did2.document.blockOf(leaf, 'interaction').method.term.node), 'EDAM:operation_2945');
verifyEqual(testCase, depValue(leaf, 'software_id'), ...
    did2.document.idOf(entityByNameJ(out, 'ndi.app.stimulus.tuning_response')));
verifyEqual(testCase, did2.unittest.helpers.valueCell(leaf).mean, [10 2 9 3]);
verifyEqual(testCase, nParamsJ(leaf), 0);
end

function testSpeedTuningFoldsToCalculationLeaf(testCase)
% UPDATED 2026-10-25 ([generic stage is lossless]): the fixture states a
% field the fold has no home for, so the migrator carries it whole as v1;
% foldPlaceable asserts that, removes exactly the fields the carry names, and
% folds what is left -- the assertions below are about the placed fields.
% speed_tuning -> speed_tuning_calculation, id-preserved (#88). UPDATED for #88:
% app block added (an operating system is required); the two stimulus axes
% (SF, TF) become ONE key whose positions are labelled by both values.
body = struct();
body.document_class = struct('class_name', 'speed_tuning', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = struct('name', {'element_id'}, 'value', {'sub_s'});
body.base = struct('id', 'sp_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = calcAppJ('ndi.calc.vis.speed');
body.speed_tuning = struct( ...
    'properties', struct('response_units', 'spikes/s'), ...
    'tuning_curve', struct('spatial_frequency', [0.5 0.5 1], ...
        'temporal_frequency', [2 4 4], 'mean', [5 8 6]));

out = foldPlaceable(testCase, @did2.convert.migrators_j.speed_tuning, body);
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyEqual(testCase, numel(out), 10);   % + the program entity and the calculator's "part of" it ([software components are named as their repo calls them], 2026-12-11)
verifyFalse(testCase, any(strcmp(names, 'observation+frequency')));
leaf = calcLeafJ(testCase, out, 'speed_tuning_calculation', 'sp_1', 'sub_s');
verifyEqual(testCase, did2.unittest.helpers.termNode(did2.document.blockOf(leaf, 'interaction').method.term), did2.unittest.helpers.techniqueNode('speed', 'OBI:0200072'));   % [calculator provenance is software and technique], 2026-12-11   % [tuning fits use curve fitting now], Jess Haley 2026-10-27
verifyEqual(testCase, did2.unittest.helpers.valueCell(leaf).mean, [5 8 6]);
% AMENDMENT 6, [tuning grid] (Jess Haley 2026-10-22): the 3 sampled points
% are not a full grid of the 2 x 2 frequencies, so ONE dimension of 3, its term
% XCO:0000000 "experimental condition" ([stimulus condition term]; no longer
% the joined 'spatial frequency x temporal frequency'), with one quantity
% covariate PER VARIABLE along it
verifyEqual(testCase, numel(did2.document.blockOf(leaf, 'data').dimensions), 1);
verifyEqual(testCase, did2.document.blockOf(leaf, 'data').dimensions(1).n, 3);
verifyEqual(testCase, did2.document.blockOf(leaf, 'data').dimensions(1).term.node, 'XCO:0000000');
verifyEqual(testCase, did2.document.blockOf(leaf, 'data').dimensions(1).term.name, 'experimental condition');
covs = did2.document.blockOf(leaf, 'data').covariates;
verifyEqual(testCase, numel(covs), 2);
verifyEqual(testCase, arrayfun(@(c) char(c.variable.name), covs, 'UniformOutput', false), ...
    {regName('spatial frequency'), regName('temporal frequency')});
verifyEqual(testCase, [covs.along], [0 0]);
verifyEqual(testCase, covs(1).numeric, [0.5 0.5 1]);   % the new numeric shape
verifyEqual(testCase, covs(2).numeric, [2 4 4]);
end


function v1 = ontologyImageVintageA()
% VINTAGE A (legacy, DID-schema V_alpha/V_beta ancestry): the region is two
% coordinated chars and `element_id` supplies the subject. Shape taken from
% schemas/V_alpha/ontologyImage.json, NOT from our own V_eta schema.
v1 = struct();
v1.document_class = struct('class_name', 'ontology_image', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'element_id'}, 'value', {'elem_9'});
v1.base = struct('id', 'oi_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.ontology_image = struct('ontology_name', 'uberon:0002436', ...
    'ontology_region', 'primary visual cortex');
end

function v1 = ontologyImageVintageB()
% VINTAGE B (current NDI production): `ontology_nodes` is a comma-joined list
% of CURIEs and the only edge is `ontology_table_row_id` -- NOT a subject.
% Shape taken from NDI's ndi_common/database_documents/data/ontologyImage.json
% plus +ndi/+setup/+NDIMaker/imageDocMaker (which writes the PLURAL key).
v1 = struct();
v1.document_class = struct('class_name', 'ontology_image', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'ngrid'}, 'class_version', {'1.0.0', '1.0.0'}));
v1.depends_on = struct('name', {'ontology_table_row_id'}, 'value', {'otr_3'});
v1.base = struct('id', 'oi_2', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.ontology_image = struct('ontology_nodes', 'uberon:0000955,uberon:0002436');
v1.ngrid = struct('data_size', 8, 'data_type', 'double', ...
    'data_dim', [4 4], 'coordinates', [1;2;3;4;1;2;3;4]);
end

function testUnconvertedCounterSeesAPassthrough(testCase)
% Phase 1 report-only counter. site2channelmap now DEFERS explicitly (its `map`
% only has meaning joined to the probe_geometry it references), so it hands its
% input straight back. That document still lands in migrated_count, because
% nothing errored -- which is exactly why a passthrough used to be
% indistinguishable from a real migration. The counter is what separates them,
% whether the passthrough is deliberate (as here) or accidental (as it was when
% the migrator was reading the non-existent `num_sites`).
v1 = struct();
v1.document_class = struct('class_name', 'site2channelmap', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_1'});
v1.base = struct('id', 's2c_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
% the REAL field, per the NDI template -- so the migrator's num_sites read
% finds nothing and falls through to its carry-unchanged branch
v1.site2channelmap = struct('map', [1 2; 2 3; 3 4]);

out = runJ(v1);
verifyEqual(testCase, out.summary.unconverted_count, 1, ...
    'a migrator returning its input unchanged must be counted');
verifyTrue(testCase, isfield(out.summary.unconverted_by_class, 'site2channelmap'));
% and it is still reported as migrated -- that is the camouflage this counter exists to strip
verifyEqual(testCase, out.summary.quarantine_count, 0);
end

function testUnconvertedCounterIgnoresARealMigration(testCase)
% A migrator that actually converts must NOT be counted as unconverted,
% otherwise the census is noise. ontology_image's older layout converts to a
% term_observation plus a session anchor.
out = runJ(ontologyImageVintageA());
verifyEqual(testCase, out.summary.unconverted_count, 0);
end

function testOntologyImageVintageABecomesTermObservation(testCase)
% VINTAGE A is fully resolvable single-doc: term from the two coordinated
% chars, subject from element_id. 1 -> 2 (observation + session anchor).
out = did2.convert.migrators_j.ontology_image(ontologyImageVintageA());
verifyEqual(testCase, numel(out), 2);
o = out{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(o), 'observation+term');
% [variable terms batch 1] (Jess Haley, 2026-11-19): NCIT:C13717 by node
verifyEqual(testCase, did2.document.blockOf(o, 'statement').variable.node, 'NCIT:C13717');
verifyEqual(testCase, did2.unittest.helpers.valueCell(o).node, regNode('uberon:0002436'));
verifyEqual(testCase, did2.unittest.helpers.valueCell(o).name, 'primary visual cortex');
verifyEqual(testCase, depValue(o, 'entity_id'), 'elem_9');
end

function testOntologyImageVintageBPassesThroughForSecondPass(testCase)
% VINTAGE B is DEFERRED: its only edge is a table row, not a subject, so the
% subject needs the migrated-id graph. The document must pass through INTACT
% (ngrid block and all) so the NDI second pass can decompose it -- and must
% NOT become a term_observation with an empty subject_id.
% 2026-10-29 [ngrid with no statement carried] (Jess Haley, did-schema
% V_eta_go_forward_class_audit.md): its only edge is the table row, so the
% intact document is now a CARRY, noted needs_mapping.
v1 = ontologyImageVintageB();
did2.convert.reportNote('reset');
out = did2.convert.migrators_j.ontology_image(v1);
nCarry = did2.convert.reportNote('pending', 'carried_as_v1');
did2.convert.reportNote('reset');
verifyEqual(testCase, nCarry, 1, 'the carry is noted');
verifyEqual(testCase, numel(out), 1);
o = out{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(o), 'ontology_image');
verifyEqual(testCase, o.ontology_image.ontology_nodes, 'uberon:0000955,uberon:0002436');
% the raster block must survive for the second pass. NOTE: this calls the
% migrator directly, so `coordinates` is still present here -- in the real
% pipeline the ngrid SUPERCLASS migrator runs first and deletes it. That
% deletion is a known, separate data loss (see V_eta_ngrid_family_findings.md);
% this assertion only proves THIS migrator strips nothing.
verifyTrue(testCase, isfield(o, 'ngrid'));
verifyEqual(testCase, o.ngrid.coordinates, [1;2;3;4;1;2;3;4]);
% and no husk observation was minted
verifyFalse(testCase, isfield(o, 'subject_statement'));
end

function testOntologyImageRejectsBaseMigratorRegionShape(testCase)
% THE GUARD. `region` is the base (+migrators) migrator's OUTPUT, not a did_v1 field.
% The previous implementation read it, so it matched only a fixture built to
% our own schema and silently emitted an empty observation about nobody.
% Reading it again must be loud, not silent.
v1 = ontologyImageVintageA();
v1.ontology_image = struct('region', ...
    struct('node', 'uberon:0002436', 'name', 'primary visual cortex'));
verifyError(testCase, @() did2.convert.migrators_j.ontology_image(v1), ...
    'did2:convert:ontologyImageBaseMigratorShape');
end

function testOntologyImageRejectsUnknownShape(testCase)
% A block matching no known vintage must quarantine rather than migrate to a
% content-free husk (an empty ontology_term still has fieldnames, so it
% satisfies mustBeNonEmpty, and an empty depends_on edge is skipped by
% did2.validate.references -- neither gate would have caught it).
v1 = ontologyImageVintageA();
v1.ontology_image = struct('something_else', 'x');
verifyError(testCase, @() did2.convert.migrators_j.ontology_image(v1), ...
    'did2:convert:ontologyImageUnknownShape');
end

function testElectrodeOffsetVoltageBecomesVoltageObservation(testCase)
% electrode_offset_voltage -> a voltage_observation of the probe-subject,
% qualified by the temperature it was measured at, + anchor. 1 -> 2.
%
% Fixture built from the NDI TEMPLATE + writer
% (+ndi/+setup/+conv/+marder/makeVoltageOffsets.m). The previous one used
% offset_voltages and voltage_units -- neither exists -- so the isempty guard
% always fired and every real document was carried through unconverted while
% this test passed.
%
% The real class is {offset, temperature}, both SCALARS: the writer makes one
% document per CSV row, not a per-channel array.
v1 = struct();
v1.document_class = struct('class_name', 'electrode_offset_voltage', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_7'});
v1.base = struct('id', 'eo_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.electrode_offset_voltage = struct('offset', 0.5, 'temperature', 11);

out = did2.convert.migrators_j.electrode_offset_voltage(v1);
verifyEqual(testCase, numel(out), 2);
o = out{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(o), 'observation+voltage');
verifyEqual(testCase, depValue(o, 'entity_id'), 'probe_7');
% a single reading, expressed as a length-1 array
vals = did2.unittest.helpers.valueCell(o);
verifyEqual(testCase, numel(vals), 1);
verifyEqual(testCase, vals(1).source_numeric, 0.5, 'AbsTol', 1e-9);   % the new numeric shape
% #88: a bound term; 'V' is the registry's om:volt 'volt' (jSourceUnit)
verifyEqual(testCase, vals(1).source_unit.node, 'om:volt');
verifyEqual(testCase, vals(1).source_unit.name, 'volt');
verifyEqual(testCase, vals(1).volts, 0.5, 'AbsTol', 1e-9);
% temperature qualifies the SAME statement rather than becoming its own doc
c = did2.document.blockOf(o, 'statement').conditions;   % #88: conditions live on `statement`
verifyEqual(testCase, c.variable.name, regName('temperature'));
verifyEqual(testCase, c.numeric, 11, 'AbsTol', 1e-9);
% [numeric shape details] (1), Jess Haley, 2026-11-17: v1 stored a number
verifyEqual(testCase, c.source_numeric, 11, ...
    'a condition''s source_numeric is the source''s number, as a number');
% no unit is asserted for temperature -- the source states no scale
verifyFalse(testCase, isfield(c, 'source_unit') && ~isempty(c.source_unit));
verifyFalse(testCase, isfield(c, 'unit'));
end

function testElectrodeOffsetVoltageOmitsUnrecordedTemperature(testCase)
% The writer stores NaN when no temperature was recorded. NaN means "not
% measured", so no condition should be minted for it.
v1 = struct();
v1.document_class = struct('class_name', 'electrode_offset_voltage', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_7'});
v1.base = struct('id', 'eo_2', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.electrode_offset_voltage = struct('offset', -0.3, 'temperature', NaN);

out = did2.convert.migrators_j.electrode_offset_voltage(v1);
o = out{1};
verifyEqual(testCase, getfield(did2.unittest.helpers.valueCell(o), {1}, 'source_numeric'), -0.3, 'AbsTol', 1e-9);
verifyFalse(testCase, isfield(did2.document.blockOf(o, 'statement'), 'conditions'));
end

function testElectrodeOffsetVoltageRejectsInventedShape(testCase)
% offset_voltages/voltage_units are V_alpha inventions. Reading them again must
% be loud, not a silent carry-through.
v1 = struct();
v1.document_class = struct('class_name', 'electrode_offset_voltage', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_7'});
v1.base = struct('id', 'eo_3', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.electrode_offset_voltage = struct('offset_voltages', [0.5 -0.3], 'voltage_units', 'mV');
verifyError(testCase, @() did2.convert.migrators_j.electrode_offset_voltage(v1), ...
    'did2:convert:electrodeOffsetInventedShape');
end
function testOpenmindsElementBecomesTermAssertion(testCase)
% openminds_element mirrors openminds_subject, but the openMINDS entity is about
% an ELEMENT/DEVICE: the subject is carried from element_id (fallback subject_id).
% Each openMINDS controlled-term entity decomposes into one term_assertion on the
% element-subject: the entity type names the variable; the ontology id is the value.
body = struct();
body.document_class = struct('class_name', 'openminds_element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
body.depends_on = struct('name', {'element_id', 'openminds'}, 'value', {'elem_9', ''});
body.base = struct('id', 'ome_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/Species', ...
    'matlab_type', 'openminds.controlledterms.Species', ...
    'fields', struct('name', 'Caenorhabditis elegans', ...
        'preferredOntologyIdentifier', 'NCBITaxon:6239', 'synonym', 'C. elegans'));

out = did2.convert.migrators_j.openminds_element(body);
verifyEqual(testCase, numel(out), 1);
a = out{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(a), 'assertion+term');
verifyEqual(testCase, did2.document.blockOf(a, 'statement').variable.name, 'Species');   % the registry label of NCIT:C45293
verifyEqual(testCase, did2.unittest.helpers.valueCell(a).node, 'NCBITaxon:6239');
verifyEqual(testCase, did2.unittest.helpers.valueCell(a).name, 'Caenorhabditis elegans');
verifyEqual(testCase, depValue(a, 'entity_id'), 'elem_9');
verifyEqual(testCase, a.document_class.class_name, 'assertion');   % #88
end

function testAnOpenmindsElementsDescriptionIsItsNotesAndItsIdIsNotStored(testCase)
% INVERTED 2026-11-10 from testAnOpenmindsElementWithAnIdOrADescriptionIsCarried
% ([openMINDS element leftovers carried], carry-128). Decided by Jess Haley,
% 2026-11-10 [openMINDS element description in notes] (did-schema
% did_v2_go_forward_class_audit.md): the description is the term assertion's
% notes, and the openminds_id is not stored (an openMINDS export rebuilds it).
body = struct();
body.document_class = struct('class_name', 'openminds_element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
body.depends_on = struct('name', {'element_id', 'openminds'}, 'value', {'elem_9', ''});
body.base = struct('id', 'ome_2', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/CellType', ...
    'matlab_type', 'openminds.controlledterms.CellType', ...
    'openminds_id', 'CellType/dc2f5dd6-5cea-477c-a035-ca2dd3e6649d', ...
    'fields', struct('name', 'type III BNST neuron', ...
        'preferredOntologyIdentifier', 'EMPTY:0000073', 'description', 'A type of neuron.'));
out = runJ(body);
assertNotEmpty(testCase, out.migrated);
a = out.migrated{1}.toStruct();
verifyEqual(testCase, a.document_class.class_name, 'assertion');
verifyEqual(testCase, char(did2.document.blockOf(a, 'statement').notes), 'A type of neuron.');
verifyFalse(testCase, contains(jsonencode(a), 'dc2f5dd6-5cea-477c-a035-ca2dd3e6649d'), ...
    'the openminds_id is not stored');
notes = struct();
if isfield(out.summary, 'migration_notes'); notes = out.summary.migration_notes; end
verifyFalse(testCase, isfield(notes, 'carried_as_v1') && ...
    any(contains(cellstr(notes.carried_as_v1.distinct_details), '[carry-128]')), ...
    'carry-128 is no longer cited');
end

function testOpenmindsStimulusPassesThroughForSecondPass(testCase)
% INVERTED, not updated. This test used to assert the document became a
% `term_assertion` whose subject_id came from a `stimulus_id` dependency -- and
% it passed, because the fixture invented the same edge name the migrator read.
% A test written from the same premise as the code cannot catch the code.
%
% The real document (stimulusDocMaker.m:407-412) is a StimulationApproach term +
% a stimulator + an EPOCH, with the edge named `stimulus_element_id`. It is not a
% statement about a subject: the assertion tier is timeless, so an assertion
% cannot carry the epoch, and calling the stimulator a spatial-frequency-tuning
% is false. Destination is `interaction_purpose` via the NDI second pass, so
% pass 1 carries the document intact.
body = struct();
body.document_class = struct('class_name', 'openminds_stimulus', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'epochid'; 'openminds'}, ...
                           'class_version', {'1.0.0'; '1.0.0'; '1.0.0'}));
body.depends_on = struct('name', {'stimulus_element_id'}, 'value', {'stim_042'});
body.base = struct('id', 'om_s1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.epochid = struct('epochid', 't00001');
body.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/StimulationApproach', ...
    'matlab_type', 'openminds.controlledterms.StimulationApproach', ...
    'fields', struct('name', 'Purpose: Assessing spatial frequency tuning', ...
        'preferredOntologyIdentifier', 'NDIC:00000012', ...
        'description', 'Assessing spatial frequency tuning'));

out = did2.convert.migrators_j.openminds_stimulus(body);
verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'openminds_stimulus');
% carried INTACT -- the epoch and the referent both survive for the second pass
verifyEqual(testCase, out{1}.epochid.epochid, 't00001');
verifyEqual(testCase, out{1}.depends_on(1).name, 'stimulus_element_id');
verifyEqual(testCase, out{1}.depends_on(1).value, 'stim_042');
verifyEqual(testCase, out{1}.openminds.fields.name, ...
    'Purpose: Assessing spatial frequency tuning');
end

function testOpenmindsStimulusRejectsInventedStimulusIdEdge(testCase)
% The guard. `stimulus_id` is a DID-side invention -- NDI's template, schema and
% writer all name the edge `stimulus_element_id` -- so a body carrying it was
% built against our snapshot rather than a real document, and must fail loudly
% instead of migrating to something plausible.
body = struct();
body.document_class = struct('class_name', 'openminds_stimulus', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
body.depends_on = struct('name', {'stimulus_id'}, 'value', {'stim_042'});
body.base = struct('id', 'om_s1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/StimulationApproach', ...
    'matlab_type', 'openminds.controlledterms.StimulationApproach', 'fields', struct());

verifyError(testCase, @() did2.convert.migrators_j.openminds_stimulus(body), ...
    'did2:convert:openmindsStimulusInventedEdge');
end

function testJrclustClustersFoldsToCountObservation(testCase)
% #9 (pattern 1, body-backed): jrclust_clusters (per-spike JRCLUST cluster
% labels) -> count_observation + sampled_body (one datum per spike) + anchor.
% 1->3.
body = struct();
body.document_class = struct('class_name', 'jrclust_clusters', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'app'}, 'class_version', {'1.0.0'; '1.0.0'}));
body.depends_on = struct('name', {'element_id'}, 'value', {'sub_8'});
body.base = struct('id', 'jc_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.jrclust_clusters = struct('res_mat_md5_checksum', 'd41d8cd98f00b204e9800998ecf8427e');
body.files = struct('file_list', {{'clusters.mat'}});

out = did2.convert.migrators_j.jrclust_clusters(body);
% UPDATED 2026-10-21: a calculation with the `label` value kind (TEAM-SIGN-OFF
% [spike-sorter output] 2026-09-29), which requires its software; this fixture
% has no app block, so the software is 'jrclust' by name. 3 -> 4.
verifyEqual(testCase, numel(out), 4);
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(names, 'calculation+label')));
% #88: the .mat is an OPAQUE body (format EDAM:format_2333), not a sampled one
verifyTrue(testCase, any(strcmp(names, 'opaque_body')));
verifyTrue(testCase, any(strcmp(names, did2.unittest.helpers.timeClassName())));

obs = out{find(strcmp(names, 'calculation+label'), 1)};
verifyEqual(testCase, depValue(obs, 'entity_id'), 'sub_8');
% [data analysis is the general method] (Jess Haley, 2026-10-30, G29): JRCLUST's
% method term is wikidata:Q2003571 "Spike sorting", as kilosort's is
verifyEqual(testCase, char(did2.document.blockOf(obs, 'interaction').method.term.node), 'wikidata:Q2003571');

% #88: the .mat payload is an OPAQUE body owned by the observation; it states no
% extent at all (the real spike count lives in the payload), so there is no key
% to assert and none is invented.
sbod = out{find(strcmp(names, 'opaque_body'), 1)};
verifyEqual(testCase, depValue(sbod, 'owner_id'), did2.document.idOf(obs));   % == 'jc_1'
% data_body AMENDMENT 5: the value is in the opaque body; no data_type (opaque)
verifyTrue(testCase, did2.unittest.helpers.valueIsExternal(obs));
verifyFalse(testCase, isfield(did2.document.blockOf(obs, 'value'), 'data_type') && ~isempty(did2.document.blockOf(obs, 'value').data_type));
verifyEqual(testCase, did2.document.blockOf(sbod, 'data_body').format.node, 'EDAM:format_2333');
verifyTrue(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(sbod, 'data_body')), 'd41d8cd9'));   % MD5 noted
verifyEqual(testCase, sbod.files.file_list{1}, 'clusters.mat');
end

function testKilosortClustersFoldsToCountObservationPlusOpaqueBody(testCase)
% #9 D-C (spike-sorting family, external-directory variant): kilosort_clusters (a
% Kilosort RUN referencing a session-relative output DIRECTORY + curated MD5) ->
% an id-preserved count_observation handle on the recording subject + an
% opaque_body (the directory) + a session anchor. 1->3. Sibling of
% jrclust_clusters, but the sorter output is an external dir (opaque_body), not
% attached bytes (sampled_body).
body = struct();
body.document_class = struct('class_name', 'kilosort_clusters', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'app'}, 'class_version', {'1.0.0'; '1.0.0'}));
body.depends_on = struct('name', {'element_id'}, 'value', {'sub_ks'});
body.base = struct('id', 'ks_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.app = struct('name', 'ndi.app.kilosort', 'version', '1.0');
body.kilosort_clusters = struct('kilosort_directory', 'ks_out/session1', ...
    'curated_output_MD5_checksum', 'd41d8cd98f00b204e9800998ecf8427e');

out = did2.convert.migrators_j.kilosort_clusters(body);
% 3 -> 4 (2026-08-10): the fold now also mints a `software` entity from the
% v1 `app` block, which this fixture carries. It was being DROPPED ON THE
% FLOOR -- jSorterOutput built its bodies from scratch and never read the
% block -- and NO COUNTER SAW IT: silentLoss counts empty edges, vacuous
% fields and fragments, and a dropped SOURCE BLOCK is none of the three.
% The edge lands on count_observation, which is the only one of the three
% bodies that declares software_id (via subject_observation ->
% subject_interaction); the opaque_body and the anchor do not.
verifyEqual(testCase, numel(out), 5);   % #88: + the software version text_assertion
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(names, 'calculation+label')));
verifyTrue(testCase, any(strcmp(names, 'opaque_body')));
verifyTrue(testCase, any(strcmp(names, 'software')), ...
    'the app block must become a software entity, not vanish');
verifyTrue(testCase, any(strcmp(names, did2.unittest.helpers.timeClassName())));

obs = out{find(strcmp(names, 'calculation+label'), 1)};
verifyEqual(testCase, did2.document.idOf(obs), 'ks_1');                            % id preserved
% INVERTED 2026-10-29 from "method = algorithm" ('kilosort'): [method terms are
% general] (Jess Haley, 2026-10-26, did-schema V_eta_go_forward_class_audit.md)
% -- the method term is wikidata:Q2003571 "Spike sorting"; Kilosort is the
% software entity.
verifyEqual(testCase, char(did2.document.blockOf(obs, 'interaction').method.term.node), 'wikidata:Q2003571');
verifyNotEqual(testCase, lower(char(did2.document.blockOf(obs, 'interaction').method.term.name)), 'kilosort');
verifyEqual(testCase, depValue(obs, 'entity_id'), 'sub_ks');
% data_body AMENDMENT 5: no inline value, so the value is in data bodies; and
% no data_type, because the body is opaque (Jess Haley, 2026-10-21)
verifyTrue(testCase, did2.unittest.helpers.valueIsExternal(obs));
verifyFalse(testCase, isfield(did2.document.blockOf(obs, 'value'), 'data_type') && ~isempty(did2.document.blockOf(obs, 'value').data_type));

ob = out{find(strcmp(names, 'opaque_body'), 1)};
verifyEqual(testCase, depValue(ob, 'owner_id'), 'ks_1');              % body -> the obs
verifyEqual(testCase, did2.document.blockOf(ob, 'data_body').(did2.schema.renamedField('data_body', 'filename')), 'ks_out/session1');    % directory preserved
% Jess Haley, 2026-10-21 ("a"): the directory BY LOCATION (body_data_0, not
% ingested) and the curated MD5 as the body's checksum, not in the description
verifyEqual(testCase, ob.files.file_info(1).name, 'body_data_0');
verifyEqual(testCase, ob.files.file_info(1).locations.location, 'ks_out/session1');
verifyEqual(testCase, double(ob.files.file_info(1).locations.ingest), 0);
verifyEqual(testCase, did2.document.blockOf(ob, 'data_body').content_hash, 'd41d8cd98f00b204e9800998ecf8427e');
verifyEqual(testCase, did2.document.blockOf(ob, 'data_body').hash_algorithm, 'MD5');
verifyFalse(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(ob, 'data_body')), 'd41d8cd9'), ...
    'the MD5 is the checksum, not free text');
verifyEqual(testCase, did2.document.blockOf(ob, 'data_body').format.node, 'EMPTY:0000315');   % "directory of files"
% Decided by Jess Haley, 2026-10-21 [sorter keys]: kilosort carries NO keys --
% the output folder is the value as-is
verifyFalse(testCase, isfield(did2.document.blockOf(obs, 'statement'), 'keys') ...
    && ~isempty(did2.document.blockOf(obs, 'statement').keys));
% (keys became dimensions + covariates on `data`, data_body AMENDMENT 6)
verifyFalse(testCase, isfield(did2.document.blockOf(obs, 'data'), 'dimensions') && ~isempty(did2.document.blockOf(obs, 'data').dimensions));
verifyFalse(testCase, isfield(did2.document.blockOf(ob, 'data'), 'dimensions') && ~isempty(did2.document.blockOf(ob, 'data').dimensions));
end

function testKiasortClustersFoldsToCountObservationPlusOpaqueBody(testCase)
% Sibling of kilosort: kiasort_clusters decomposes identically (method "Spike
% sorting" since [method terms are general], kiasort_directory).
body = struct();
body.document_class = struct('class_name', 'kiasort_clusters', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'app'}, 'class_version', {'1.0.0'; '1.0.0'}));
body.depends_on = struct('name', {'element_id'}, 'value', {'sub_ka'});
body.base = struct('id', 'ka_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.app = struct('name', 'ndi.app.kiasort', 'version', '1.0');
body.kiasort_clusters = struct('kiasort_directory', 'ka_out/session1', ...
    'curated_output_MD5_checksum', 'd41d8cd98f00b204e9800998ecf8427e');

out = did2.convert.migrators_j.kiasort_clusters(body);
% 3 -> 4: the app block now becomes a `software` entity instead of being
% dropped -- see the sibling kilosort test above for why this arity moved.
verifyEqual(testCase, numel(out), 5);   % #88: + the software version text_assertion
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(names, 'software')), ...
    'the app block must become a software entity, not vanish');
obs = out{find(strcmp(names, 'calculation+label'), 1)};
verifyEqual(testCase, did2.document.idOf(obs), 'ka_1');
% INVERTED 2026-10-29 from method 'kiasort': [method terms are general] (Jess
% Haley, 2026-10-26) -- wikidata:Q2003571 "Spike sorting"; Kiasort is software.
verifyEqual(testCase, char(did2.document.blockOf(obs, 'interaction').method.term.node), 'wikidata:Q2003571');
ob = out{find(strcmp(names, 'opaque_body'), 1)};
verifyEqual(testCase, did2.document.blockOf(ob, 'data_body').(did2.schema.renamedField('data_body', 'filename')), 'ka_out/session1');
% [sorter keys] (Jess Haley, 2026-10-21): no keys on kiasort either
verifyFalse(testCase, isfield(did2.document.blockOf(obs, 'statement'), 'keys') ...
    && ~isempty(did2.document.blockOf(obs, 'statement').keys));
% (keys became dimensions + covariates on `data`, data_body AMENDMENT 6)
verifyFalse(testCase, isfield(did2.document.blockOf(obs, 'data'), 'dimensions') && ~isempty(did2.document.blockOf(obs, 'data').dimensions));
end

function body = sortingOutputsBody()
% Fixture built from the NDI TEMPLATE (ndi_common/database_documents/sorting/
% SpikeInterfaceSortingOutputs.json). Note `depends_on: []` -- the class
% declares NO edges at all, so there is no subject to observe.
body = struct();
body.document_class = struct('class_name', 'spike_interface_sorting_outputs', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = struct('name', {}, 'value', {});
body.base = struct('id', 'sis_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.spike_interface_sorting_outputs = struct('sorter_name', 'kilosort', ...
    'sample_rate', 30000, 'unit', 'ms');
body.files = struct('file_list', {{'sorting.sioutputs.zip'}});
end

function testSortingOutputsDefersToSecondPass(testCase)
% Both halves of the old fold were wrong: `num_units` does not exist (the unit
% count is inside sorting.sioutputs.zip, and single-document migrators do not
% read file bytes), and neither does `element_id` -- the class declares NO
% dependencies, so there is no subject to attach an observation to. Because
% num_units never matched, these documents were ALREADY carried through
% unconverted; the change is making the deferral explicit rather than accidental.
out = did2.convert.migrators_j.spike_interface_sorting_outputs(sortingOutputsBody());
verifyClass(testCase, out, 'cell');
verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'spike_interface_sorting_outputs');
verifyEqual(testCase, out{1}.spike_interface_sorting_outputs.sorter_name, 'kilosort');
verifyEqual(testCase, out{1}.spike_interface_sorting_outputs.unit, 'ms');
verifyFalse(testCase, isfield(out{1}, 'subject_statement'));
end

function testSortingOutputsRejectsInventedShape(testCase)
body = sortingOutputsBody();
body.spike_interface_sorting_outputs = struct('sorter_name', 'kilosort', ...
    'num_units', 12, 'sample_rate', 30000);
verifyError(testCase, @() did2.convert.migrators_j.spike_interface_sorting_outputs(body), ...
    'did2:convert:sortingOutputsInventedShape');
end

function testProbeGeometryBecomesPerAxisLengthObservations(testCase)
% probe_geometry -> one length_observation PER POPULATED SPATIAL AXIS about the
% probe-subject, + anchor, + a probe-model term_assertion.
%
% Fixture built from the NDI TEMPLATE. The previous one used num_channels,
% channel_positions, position_units and probe_type -- NOT ONE of which exists on
% the real class, so channel_positions never matched, the isempty guard always
% fired, and every real document was carried through unconverted while this test
% passed.
%
% The real source is three already-named parallel per-site arrays, so each is
% kept as its own observation rather than concatenated into one anonymous array.
%
% UPDATED 2026-10-30 ([site positions are coordinates], [site frame is a
% coordinate system], Jess Haley, 2026-10-27): the variables are NCIT
% X-Coordinate / Y-Coordinate (they were the labels 'site location
% (left-right)' / '(front-back)'), and each names the probe's coordinate
% system (testProbeGeometryWritesOneCoordinateSystem).
v1 = struct();
v1.document_class = struct('class_name', 'probe_geometry', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_5'});
v1.base = struct('id', 'pg_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.probe_geometry = struct( ...
    'site_locations_leftright', [0 20], ...
    'site_locations_frontback', [0 0], ...
    'site_locations_depth', [], ...
    'ndim', 2, 'unit', 'um', ...
    'probe_model', 'linear');
% 2026-10-26: no `manufacturer` (it was 'acme'): a document that sets one is
% carried whole as v1 ([probe contact geometry carried];
% testProbeGeometryWithContactGeometryIsCarriedAsV1).

out = did2.convert.migrators_j.probe_geometry(v1);
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
% two populated axes -> two observations; depth is empty so it is NOT emitted
verifyEqual(testCase, sum(strcmp(names, 'observation+length')), 2);
vars = {};
for k = 1:numel(out)
    if strcmp(names{k}, 'observation+length')
        vars{end+1} = did2.document.blockOf(out{k}, 'statement').variable.node; %#ok<AGROW>
    end
end
verifyTrue(testCase, any(strcmp(vars, 'NCIT:C44477')), 'X-Coordinate (left-right)');
verifyTrue(testCase, any(strcmp(vars, 'NCIT:C44478')), 'Y-Coordinate (front-back)');
verifyFalse(testCase, any(strcmp(vars, 'NCIT:C44479')), 'Z-Coordinate (depth): not populated');

lr = out{find(strcmp(names, 'observation+length'), 1)};
verifyEqual(testCase, depValue(lr, 'entity_id'), 'probe_5');
% the new numeric shape: the series is ONE cell of arrays (plan section 8, answer 4)
verifyEqual(testCase, numel(did2.unittest.helpers.valueCell(lr)), 1);
verifyEqual(testCase, numel(did2.unittest.helpers.valueCell(lr).source_numeric), 2);
verifyEqual(testCase, did2.unittest.helpers.valueCell(lr).source_numeric(2), 20, 'AbsTol', 1e-9);
verifyEqual(testCase, did2.unittest.helpers.valueCell(lr).source_unit.name, 'micrometre');   % registry label for 'um'
verifyEqual(testCase, did2.unittest.helpers.valueCell(lr).meters(2), 2e-5, 'AbsTol', 1e-12);

% probe_model, not the invented probe_type
% [fixture terms F21-F26] (Jess Haley, 2026-12-01), F21: the model name is
% the assertion's text, not a term (it was assertion+term)
assertion = out{find(strcmp(names, 'assertion+text'), 1)};
% [variable terms batch 1] (Jess Haley, 2026-11-19): NCIT:C99285 by node
verifyEqual(testCase, did2.document.blockOf(assertion, 'statement').variable.node, 'NCIT:C99285');
verifyEqual(testCase, char(getfield(did2.unittest.helpers.valueCell(assertion), {1}, 'text')), 'linear');
end

function testProbeGeometryWritesOneCoordinateSystem(testCase)
% [site frame is a coordinate system] (Jess Haley, 2026-10-27): each probe gets
% ONE coordinate_system whose referent_id is the probe's device entity, axes x,
% y and z in that order with NDI's positive directions (probe_geometry_schema.json:
% left negative / right positive, front negative / back positive, "from facing
% the electrode"), and every site X/Y/Z value names it by coordinate_system_id.
% v1 states neither the zero point nor depth's sign. [an unknown zero point is
% stated] (Jess Haley, 2026-12-27): reference_point is NCIT:C179711 "Cannot Be
% Determined", no gap, with one `reference_point` report note. [missing facts
% are needs info] (Jess Haley, 2026-10-29): axes(3).positive_direction is
% absent, listed as a gap in the migration report, with one `gap` note. This
% INVERTS the earlier assertion that reference_point is absent and a gap.
v1 = struct();
v1.document_class = struct('class_name', 'probe_geometry', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_7'});
v1.base = struct('id', 'pg_7', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.probe_geometry = struct( ...
    'site_locations_leftright', [0 20 0], ...
    'site_locations_frontback', [0 0 0], ...
    'site_locations_depth', [0 25 50], ...
    'ndim', 2, 'unit', 'um', 'probe_model', '');
did2.convert.reportNote('reset');
out = did2.convert.migrators_j.probe_geometry(v1);
notes = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);

% one coordinate system, about the probe
isCS = strcmp(names, 'coordinate_system');
verifyEqual(testCase, sum(isCS), 1, 'one coordinate system per probe');
if sum(isCS) ~= 1; return; end
cs = out{isCS};
verifyEqual(testCase, depValue(cs, 'referent_id'), 'probe_7');

% axes x, y, z in that order; x positive right, y positive back, z unstated
ax = did2.document.blockOf(cs, 'coordinate_system').axes;
verifyEqual(testCase, numel(ax), 3);
verifyEqual(testCase, {ax(1).axis.node, ax(2).axis.node, ax(3).axis.node}, ...
    {'STATO:0000006', 'STATO:0000008', 'STATO:0000012'});
verifyEqual(testCase, ax(1).positive_direction.node, 'PATO:0000367');   % right
verifyEqual(testCase, ax(2).positive_direction.node, 'PATO:0001901');   % back
verifyTrue(testCase, ~isfield(ax, 'positive_direction') || isempty(ax(3).positive_direction), ...
    'depth''s positive direction is not stated in v1');
% the zero point v1 never states is stated as unknown, not left out
csBlk = did2.document.blockOf(cs, 'coordinate_system');
assertTrue(testCase, isfield(csBlk, 'reference_point'), ...
    'the unknown zero point is stated, not left out');
verifyEqual(testCase, csBlk.reference_point.node, 'NCIT:C179711');
verifyEqual(testCase, csBlk.reference_point.name, 'Cannot Be Determined');

% the one gap in the run's migration report, and nothing else (the stated
% zero point is no gap); the document itself says nothing about it
% ([migration record])
verifyFalse(testCase, isfield(did2.document.blockOf(cs, 'base'), 'needs_info'));
[fields, reasons] = gapFieldsJ(cs);
verifyEqual(testCase, fields, {gapJ(cs, 'coordinate_system.axes(3).positive_direction')});
verifyFalse(testCase, any(strcmp(fields, gapJ(cs, 'coordinate_system.reference_point'))), ...
    'a stated zero point is not a gap');
verifyTrue(testCase, all(~cellfun(@isempty, reasons)), 'each gap gives a reason');
[~, problems] = did2.schema.reportedGaps(cs);
verifyEmpty(testCase, problems);
% ... and the report notes count them: one gap, one zero point stated unknown
verifyTrue(testCase, isfield(notes, 'gap'), 'no gap report note');
if isfield(notes, 'gap')
    verifyEqual(testCase, notes.gap.count, 1);
    verifyEqual(testCase, notes.gap.distinct_details, ...
        {'coordinate_system.axes(3).positive_direction'});
end
verifyTrue(testCase, isfield(notes, 'reference_point'), 'no reference_point report note');
if isfield(notes, 'reference_point')
    verifyEqual(testCase, notes.reference_point.count, 1);
    verifyEqual(testCase, notes.reference_point.distinct_details, ...
        {'stated unknown: NCIT:C179711 Cannot Be Determined'});
end

% every site observation names it
isObs = strcmp(names, 'observation+length');
verifyEqual(testCase, sum(isObs), 3, 'three populated axes');
vars = {};
for k = find(isObs)
    verifyEqual(testCase, depValue(out{k}, 'coordinate_system_id'), char(did2.document.idOf(cs)), ...
        sprintf('observation %d does not name the coordinate system', k));
    verifyEqual(testCase, depValue(out{k}, 'entity_id'), 'probe_7');
    vars{end+1} = did2.document.blockOf(out{k}, 'statement').variable.node; %#ok<AGROW>
end
verifyEqual(testCase, vars, {'NCIT:C44477', 'NCIT:C44478', 'NCIT:C44479'}, ...
    'X-, Y- and Z-Coordinate, in NDI''s field order');
% the anchor names none (only site values are coordinates)
anchor = out{end};
verifyEmpty(testCase, depValue(anchor, 'coordinate_system_id'));
end

function testProbeGeometryWithNoUnitListsEachCanonicalAsAGap(testCase)
% [canonical absent only as needs info] (Decided by Jess Haley, 2026-10-30,
% did-schema did_v2_go_forward_class_audit.md): "every quantity holds exactly
% one canonical value; it may be absent only when ... named", and the
% validator now checks a number with no unit too. A probe_geometry whose
% `unit` is blank writes each site value with its source_value alone, and
% each observation's canonical `meters` is ONE gap in the run's migration
% report ([waveform unit gap once], Jess Haley, 2026-11-03), so each
% observation validates.
v1 = struct();
v1.document_class = struct('class_name', 'probe_geometry', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_8'});
v1.base = struct('id', 'pg_8', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.probe_geometry = struct( ...
    'site_locations_leftright', [0 20], ...
    'site_locations_frontback', [5 5], ...
    'site_locations_depth', [], ...
    'ndim', 2, 'unit', '', 'probe_model', '');
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
out = did2.convert.migrators_j.probe_geometry(v1);
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
isObs = find(strcmp(names, 'observation+length'));
verifyEqual(testCase, numel(isObs), 2, 'two populated axes');
for k = isObs
    obs = out{k};
    if isa(obs, 'did2.document'); obs = obs.toStruct(); end
    verifyFalse(testCase, isfield(did2.unittest.helpers.valueCell(obs), 'meters') ...
        && any(~cellfun(@isempty, {did2.unittest.helpers.valueCell(obs).meters})), ...
        'no unit: no canonical is computed');
    fields = gapFieldsJ(obs);
    verifyEqual(testCase, fields, {gapJ(obs, 'length.value.meters')}, ...
        'one gap for the value, not one per site');
    did2.schema.cache.shared().validateDocument(obs);
end
end

function testProbeGeometryWithContactGeometryIsCarriedAsV1(testCase)
% [probe contact geometry carried] (Jess Haley, 2026-10-26): `shank_id`, the
% contact shape and its width / height / radius, `manufacturer`,
% `has_planar_contour` and the contour have no v2 home until a contact-geometry
% model exists, so a document that sets any of them is carried whole as v1
% (they were dropped as "still deferred"). One field at a time.
% (has_planar_contour 2: neither writer default -- 0 and 1 count as not set,
% testProbeGeometryWritersContourFlagDoesNotCarry)
fields = {'shank_id', [1 1]; 'contact_shape', 'circle'; ...
    'contact_shape_width', 12; 'contact_shape_height', 12; ...
    'contact_shape_radius', 6; 'manufacturer', 'acme'; ...
    'has_planar_contour', 2; 'contour_x', [0 1 1 0]; 'contour_y', [0 0 1 1]};
for k = 1:size(fields, 1)
    v1 = struct();
    v1.document_class = struct('class_name', 'probe_geometry', 'class_version', '1.0.0', ...
        'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
    v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_5'});
    v1.base = struct('id', 'pg_3', 'session_id', 'sess_09', 'name', '', ...
        'datestamp', '2024-06-01T12:00:00.000Z');
    v1.probe_geometry = struct('site_locations_leftright', [0 20], ...
        'site_locations_frontback', [0 0], 'ndim', 2, 'unit', 'um', ...
        'probe_model', 'linear');
    v1.probe_geometry.(fields{k, 1}) = fields{k, 2};
    did2.convert.reportNote('reset');
    out = did2.convert.migrators_j.probe_geometry(v1);
    notes = did2.convert.reportNote('collect');
    did2.convert.reportNote('reset');
    verifyTrue(testCase, isscalar(out) && isequaln(out{1}, v1), ...
        sprintf('%s set: not returned unchanged', fields{k, 1}));
    verifyTrue(testCase, isfield(notes, 'carried_as_v1'), fields{k, 1});
    if isfield(notes, 'carried_as_v1')
        verifyTrue(testCase, contains(notes.carried_as_v1.distinct_details{1}, ...
            ['probe_geometry.' fields{k, 1}]), notes.carried_as_v1.distinct_details{1});
    end
end
end

function testProbeGeometryWritersContourFlagDoesNotCarry(testCase)
% [writer default is not set] (Jess Haley, 2026-10-26): has_planar_contour
% equal to an NDI writer's fixed default -- 1 (template probe_geometry.json:33)
% or 0 (fromStruct.m:73) -- counts as not set, so it alone does not carry the
% document; the fold runs. A non-default value still carries it.
for v = {1, 0, true}
    v1 = struct();
    v1.document_class = struct('class_name', 'probe_geometry', 'class_version', '1.0.0', ...
        'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
    v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_5'});
    v1.base = struct('id', 'pg_4', 'session_id', 'sess_09', 'name', '', ...
        'datestamp', '2024-06-01T12:00:00.000Z');
    v1.probe_geometry = struct('site_locations_leftright', [0 20], ...
        'site_locations_frontback', [0 0], 'ndim', 2, 'unit', 'um', ...
        'probe_model', 'linear', 'has_planar_contour', v{1});
    out = did2.convert.migrators_j.probe_geometry(v1);
    verifyGreaterThan(testCase, numel(out), 1, ...
        sprintf('has_planar_contour %g alone carried the document', double(v{1})));
end
v1.probe_geometry.has_planar_contour = 3;
out = did2.convert.migrators_j.probe_geometry(v1);
verifyTrue(testCase, isscalar(out) && isequaln(out{1}, v1), 'a non-default value carries');
end

function testProbeGeometryRejectsInventedShape(testCase)
% channel_positions/position_units/probe_type are V_alpha inventions. Reading
% them again must be loud, not a silent carry-through.
v1 = struct();
v1.document_class = struct('class_name', 'probe_geometry', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'probe_id'}, 'value', {'probe_5'});
v1.base = struct('id', 'pg_2', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.probe_geometry = struct('channel_positions', [0 0; 20 0], ...
    'position_units', 'um', 'probe_type', 'linear');
verifyError(testCase, @() did2.convert.migrators_j.probe_geometry(v1), ...
    'did2:convert:probeGeometryInventedShape');
end
function body = site2ChannelMapBody()
% Fixture built from the NDI TEMPLATE (ndi_common/database_documents/probe/
% site2channelmap.json). ONE property field, `map`, and a second dependency the
% old fixture omitted -- probe_geometry_id, which is what makes `map` readable.
body = struct();
body.document_class = struct('class_name', 'site2channelmap', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = [ struct('name', 'probe_id', 'value', 'probe_6'), ...
                    struct('name', 'probe_geometry_id', 'value', 'pg_2')];
body.base = struct('id', 's2c_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.site2channelmap = struct('map', [5; 6; 7; 8]);
end

function testSite2ChannelMapDefersToSecondPass(testCase)
% `num_sites` does not exist, so these documents were ALREADY carried through
% unconverted -- the right outcome reached by accident. `map` is not migratable
% from this document alone either: its i-th element is the channel wired to SITE
% i OF THE REFERENCED probe_geometry, so the numbers mean nothing without that
% document's site ordering. The join is the second pass's to make.
out = did2.convert.migrators_j.site2channelmap(site2ChannelMapBody());
verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'site2channelmap');
verifyEqual(testCase, out{1}.site2channelmap.map, [5; 6; 7; 8]);
% the edge that gives `map` its meaning is kept
verifyEqual(testCase, depValue(out{1}, 'probe_geometry_id'), 'pg_2');
verifyFalse(testCase, isfield(out{1}, 'subject_statement'));
end

function testSite2ChannelMapRejectsInventedShape(testCase)
body = site2ChannelMapBody();
body.site2channelmap = struct('num_sites', 32, ...
    'site_to_channel', struct('site', 1, 'channel', 5));
verifyError(testCase, @() did2.convert.migrators_j.site2channelmap(body), ...
    'did2:convert:site2ChannelMapInventedShape');
end

function body = positionMetadataBody()
% the JH writer's shape (+setup/+conv/+haley/doImport.m, Step 6), in the v1
% spelling the migrator reads since it reads raw v1 (did2.convert.rawV1Classes)
body = struct();
body.document_class = struct('class_name', 'position_metadata', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
body.depends_on = struct('name', {'element_id'}, 'value', {'pos_elem_7'});
body.base = struct('id', 'pm_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.position_metadata = struct('ontologyNode', 'EMPTY:0000200', ...
    'units', 'NCIT:C48367', 'dimensions', 'NCIT:C44477,NCIT:C44478');
end

function testPositionMetadataWithUnitsOrDimensionsIsCarriedWholeAsV1(testCase)
% INVERTS what testPositionMetadataBecomesTermObservation asserted for the
% writer's shape: the term observation dropped `units` and `dimensions`. Since
% [generic stage is lossless] / [partly placed is carried as v1] (Jess Haley,
% 2026-10-25) the document is carried whole as v1, each field on its own too.
v1 = positionMetadataBody();
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
verifyEqual(testCase, out.migrated{1}.get('position_metadata.units'), 'NCIT:C48367');
for f = {'units', 'dimensions'}
    one = positionMetadataBody();
    other = setdiff({'units', 'dimensions'}, f);
    one.position_metadata.(other{1}) = '';
    outOne = runJ(one);
    verifyCarriedWholeAsV1(testCase, one, outOne);
    verifyEqual(testCase, outOne.summary.migration_notes.carried_as_v1.distinct_details{1}, ...
        ['[carry-053] unplaced: position_metadata.' f{1}]);
end
end

function testPositionMetadataIsCarriedNotATermObservation(testCase)
% INVERTED 2026-10-29 from testPositionMetadataBecomesTermObservation, which
% asserted that a position_metadata stating only an ontologyNode folded to a
% term observation of the element's entity (variable 'position', value the
% ontologyNode) plus a session anchor, 1 -> 2. Since [position and its metadata
% are one statement] (Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): "no term observation is written"; the
% metadata and its element's values map to ONE position calculation, and
% "until position elements are mapped (carry-063) both stay carried together".
% So the same document is carried whole as v1: one document, the source.
body = positionMetadataBody();
body.position_metadata.units = '';
body.position_metadata.dimensions = '';

bodies = did2.convert.migrators_j.position_metadata(body);
verifyEqual(testCase, numel(bodies), 1, 'the v1 source only');
verifyTrue(testCase, isequaln(bodies{1}, body), 'returned untouched');

out = runJ(body);
verifyCarriedWholeAsV1(testCase, body, out);
verifyEqual(testCase, char(out.migrated{1}.get('document_class.class_name')), ...
    'position_metadata');
for k = 1:numel(out.migrated)
    verifyFalse(testCase, strcmp(did2.unittest.helpers.classKey(out.migrated{k}), ...
        'observation+term'), 'no term observation is written');
end
verifyTrue(testCase, contains(out.summary.migration_notes.carried_as_v1.distinct_details{1}, ...
    'its metadata are one statement'), 'the note names the decision');
end

function testSpatialFrequencyTuningFoldsToCalculationLeaf(testCase)
% UPDATED 2026-10-25 ([generic stage is lossless]): the fixture states a
% field the fold has no home for, so the migrator carries it whole as v1;
% foldPlaceable asserts that, removes exactly the fields the carry names, and
% folds what is left -- the assertions below are about the placed fields.
% spatial_frequency_tuning -> spatial_frequency_tuning_calculation, id-preserved
% (#88). UPDATED for #88: app block added (an operating system is required);
% significance on tuning_curve_calculation, `fitless` on the leaf's
% interpolated_values, `fit_dog` one model_fit entry (its r2 -> goodness.r2, its
% pref -> metrics.preferred_value).
body = struct();
body.document_class = struct('class_name', 'spatial_frequency_tuning', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'neuron_2'), ...
                    struct('name', 'stimulus_tuningcurve_id', 'value', 'tc_2')];
body.base = struct('id', 'sf_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = calcAppJ('ndi.calc.vis.spatial_frequency_tuning');
body.spatial_frequency_tuning = struct( ...
    'properties', struct('response_units', 'spikes/s'), ...
    'tuning_curve', struct('spatial_frequency', [0.05 0.1 0.2 0.5], 'mean', [2 8 5 1]), ...
    'significance', struct('visual_response_anova_p', 0.01, 'across_stimuli_anova_p', 0.03), ...
    'fitless', struct('pref', 0.12, 'l50', 0.06, 'h50', 0.28, 'bandwidth', 2.2, ...
        'low_pass_index', 0.3, 'high_pass_index', 0.7), ...
    'fit_dog', struct('r2', 0.95, 'pref', 0.13));

out = foldPlaceable(testCase, @did2.convert.migrators_j.spatial_frequency_tuning, body);
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyEqual(testCase, numel(out), 10);   % + the program entity and the calculator's "part of" it ([software components are named as their repo calls them], 2026-12-11)
verifyFalse(testCase, any(strcmp(names, 'observation+score')));
verifyFalse(testCase, any(strcmp(names, 'observation+frequency')));
leaf = calcLeafJ(testCase, out, 'spatial_frequency_tuning_calculation', 'sf_1', 'neuron_2');
verifyEqual(testCase, depValue(leaf, 'input_id'), 'tc_2');
verifyEqual(testCase, char(did2.document.blockOf(leaf, 'interaction').method.term.node), 'OBI:0200072');   % [tuning fits use curve fitting now], Jess Haley 2026-10-27
mf = did2.unittest.helpers.tuningSummary(leaf, 'model_fit');   % [one fit entry], Jess Haley 2026-10-22
verifyEqual(testCase, numel(mf), 1);
verifyEqual(testCase, char(mf(1).model.node), 'EMPTY:0000442');   % [tuning fit coefficients named by symbol]
verifyEqual(testCase, did2.schema.slotOf(mf(1).goodness, 'goodness', 'r2'), 0.95, ...
    'AbsTol', 1e-9);   % r2 or r_squared ([abbreviations spelled out])
verifyEqual(testCase, mf(1).metrics.preferred_value, 0.13, 'AbsTol', 1e-9);
verifyEqual(testCase, did2.unittest.helpers.tuningSummary(leaf, 'significance').visual_response_anova_p, ...
    0.01, 'AbsTol', 1e-9);
% [interpolated values are a list] (Decided by Jess Haley, 2026-10-30): one
% structure, or a list once the loaded schema declares it; this fixture has no
% `abs` block, so either way the one entry as stated
[iv, ivAbs, nIv] = did2.unittest.helpers.interpolatedEntries( ...
    did2.unittest.helpers.tuningSummary(leaf, 'interpolated_values'));   % [tuning summaries in the value]
verifyEqual(testCase, nIv, 1);
verifyEmpty(testCase, fieldnames(ivAbs));
verifyEqual(testCase, iv.preferred_value, 0.12, 'AbsTol', 1e-9);
verifyEqual(testCase, iv.half_maximum_below, 0.06, 'AbsTol', 1e-9);
end


% ==== temporal_frequency_tuning: the fifth tuning family, built FROM THE WRITER ====

function body = temporalFrequencyTuningBody()
%TEMPORALFREQUENCYTUNINGBODY The did_v1 `temporal_frequency_tuning` body, taken from
%   the WRITER rather than from any DID-side schema. The class ships NO NDI-matlab
%   template -- it is one of the vhlab calculator classes -- measured rather than
%   assumed, and case-insensitively, because this project has twice reported an
%   absence that was a property of the query:
%
%     $ cd NDI-matlab && git ls-files | wc -l
%     1450
%     $ git grep -ril temporal_frequency_tuning   -- . | wc -l    ->  0
%     $ git grep -ril temporalfrequencytuning     -- . | wc -l    ->  0
%     $ git grep -ril tftuning                    -- . | wc -l    ->  0
%
%   So the writer is NDIcalc-vis-matlab, and it is the ONLY construction site of the
%   bare class name in that repository:
%
%     DENOMINATOR: 153 .m file(s) tracked in NDIcalc-vis-matlab (65718ed);
%                  1 construction site for class `temporal_frequency_tuning`
%     +ndi/+calc/+vis/temporal_frequency_tuning.m
%       :274-293  builds the block
%       :295-296  ndi.document('temporal_frequency_tuning', ...
%                     'temporal_frequency_tuning', temporal_frequency_tuning)
%       :297-300  set_dependency_value('element_id', ...) and
%                 set_dependency_value('stimulus_tuningcurve_id', tuning_doc.id())
%
%   THE FIELD NAMES BELOW ARE THE WRITER'S, VERBATIM, AND FOUR OF THEM DIFFER FROM
%   THE ONES THE SIBLING FIXTURE ABOVE GUESSED (testSpatialFrequencyTuningFoldsTo
%   CalculationLeaf builds `fitless.pref/.l50/.h50` and `fit_dog.r2`; the writer
%   emits `Pref`/`L50`/`H50`, and sets no `R2` on the DOG fit at all). The empirical
%   summary block spells its three frequency landmarks CAPITALISED, and the sibling
%   family's writer agrees -- +vis/+frequency/spatial_frequency_analysis.m:66 is the
%   same line for SF. Positive evidence, +vis/+frequency/temporal_frequency_analysis.m:58-68:
%
%     [tf_props.fitless.L50,tf_props.fitless.Pref,tf_props.fitless.H50] = ...
%     tf_props.fitless.bandwidth = vis.frequency.bandwidth(...)
%     tf_props.fitless.low_pass_index  = ...
%     tf_props.fitless.high_pass_index = ...
%
%   and universalRenames does NOT lower-case them: its snake_case sweep touches only
%   the IMMEDIATE field names of a property block ("nested struct values ... are left
%   alone for per-class migrators to handle", universalRenames.m:33-37), and `L50`
%   sits one level down inside `fitless`. So the migrator really does see `Pref`.
%
%   THERE ARE FIVE CO-EXISTING FITS, not one, and their coefficient blocks are NOT
%   the same shape as each other -- read off all 8 of the writer's own mock documents
%   (+ndi/+calc/+vis/mock/temporal_frequency_tuning/mock.[1-8].json):
%
%     DENOMINATOR: 8 mock document(s) read; every field below present in 8/8
%     fit_dog        parameters values fit L50 Pref H50 bandwidth        (no R2)
%     fit_movshon    parameters values fit L50 Pref H50 bandwidth R2
%     fit_movshon_c  parameters values fit L50 Pref H50 bandwidth R2
%     fit_spline                values fit L50 Pref H50 bandwidth        (no parameters)
%     fit_gausslog   parameters values fit L50 Pref H50 bandwidth        (no R2)
%
%   The TEMPLATE disagrees with the writer in at least two ways that matter here,
%   and per the ground-truth rule the WRITER WINS:
%   ndi_common/database_documents/vision/temporal_frequency_tuning.json declares a
%   `fit_sgauss` block the writer never emits, and gives `fit_dog` an `R2` the writer
%   never sets (it also omits `fit_gausslog`, which the writer always emits). The
%   fixture follows the writer; none of the template-only fields appear below.
%
%   `abs` (a complete second analysis of the rectified responses: fitless + the same
%   five fits, writer :288-293) IS included here because real documents carry it. So
%   are `properties.response_units` -- whose real value is EMPTY in 8/8 mocks -- and
%   the five control-response fields, which the writer puts INSIDE `tuning_curve`
%   (:260-264), not beside it. The current reshape carries none of those three; that
%   is reported as an open item and is deliberately NOT asserted here, so repairing
%   the reshape does not have to fight a test that pinned the gap.
body = struct();
body.document_class = struct('class_name', 'temporal_frequency_tuning', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'tf_elem_3'), ...
                    struct('name', 'stimulus_tuningcurve_id', 'value', 'tc_tf_9')];
body.base = struct('id', 'tft_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
% The `app` block every real calculator document carries (a Soph
% temporal_frequency_tuning_calc sample has exactly these keys). #88's calculation
% requires an operating system, read from app.os.
body.app = calcAppJ('ndi.calc.vis.temporal_frequency_tuning');

% properties: response_units is EMPTY in 8/8 of the writer's mock documents, so it is
% built by assignment rather than through struct(), which would be a lie about shape.
props = struct('response_type', 'mean');
props.response_units = [];

% tuning_curve, writer :254-264. The independent axis is named `temporal_frequency`;
% the control vectors live in here, not on the block.
tc = struct( ...
    'temporal_frequency', [1; 2; 4; 8], ...
    'mean',               [1; 5; 9; 3], ...
    'stddev',             [0.1; 0.2; 0.3; 0.4], ...
    'stderr',             [0.05; 0.1; 0.15; 0.2], ...
    'control_mean',       [0.5; 0.5; 0.5; 0.5], ...
    'control_stddev',     [0.02; 0.02; 0.02; 0.02], ...
    'control_stderr',     [0.01; 0.01; 0.01; 0.01], ...
    'control_mean_stddev', 0.02, ...
    'control_mean_stderr', 0.01);
tc.individual = [1.0 5.1 8.8 3.2; 1.1 4.9 9.2 2.8];   % vlt.data.cellarray2mat(resp.ind)

fitless = struct('L50', 1.4, 'Pref', 4.2, 'H50', 9.6, 'bandwidth', 2.78, ...
    'low_pass_index', 0.31, 'high_pass_index', 0.07);

fitDog = struct('parameters', [0; 1.1; 2.2; 3.3; 4.4], 'values', [1; 2; 4; 8], ...
    'fit', [1.2; 5.0; 8.9; 3.1], 'L50', 1.5, 'Pref', 4.1, 'H50', 9.4, ...
    'bandwidth', 2.65);
fitMovshon = struct('parameters', [1; 2; 3; 4], 'values', [1; 2; 4; 8], ...
    'fit', [1.1; 5.2; 8.7; 3.0], 'L50', 1.6, 'Pref', 4.0, 'H50', 9.1, ...
    'R2', 0.83, 'bandwidth', 2.51);
fitMovshonC = struct('parameters', [1; 2; 3; 4; 5], 'values', [1; 2; 4; 8], ...
    'fit', [1.0; 5.3; 8.6; 3.4], 'L50', 1.7, 'Pref', 3.9, 'H50', 9.0, ...
    'R2', 0.87, 'bandwidth', 2.40);
fitSpline = struct('values', [1; 2; 4; 8], 'fit', [1.0; 5.0; 9.0; 3.0], ...
    'L50', 1.3, 'Pref', 4.3, 'H50', 9.8, 'bandwidth', 2.91);
fitGausslog = struct('parameters', [1; 2; 3; 4], 'values', [1; 2; 4; 8], ...
    'fit', [1.3; 4.8; 9.1; 2.9], 'L50', 1.45, 'Pref', 4.15, 'H50', 9.5, ...
    'bandwidth', 2.71);

blk = struct();
blk.properties    = props;
blk.tuning_curve  = tc;
blk.significance  = struct('visual_response_anova_p', 0.002, ...
                           'across_stimuli_anova_p', 0.031);
blk.fitless       = fitless;
blk.fit_dog       = fitDog;
blk.fit_movshon   = fitMovshon;
blk.fit_movshon_c = fitMovshonC;
blk.fit_spline    = fitSpline;
blk.fit_gausslog  = fitGausslog;
% the rectified-response duplicate analysis, abridged to two of its six sub-blocks
blk.abs = struct('fitless', fitless, 'fit_dog', fitDog);

body.temporal_frequency_tuning = blk;
end

function testTemporalFrequencyTuningFoldsToCalculationLeaf(testCase)
% UPDATED 2026-10-25 ([generic stage is lossless]): the fixture states a
% field the fold has no home for, so the migrator carries it whole as v1;
% foldPlaceable asserts that, removes exactly the fields the carry names, and
% folds what is left -- the assertions below are about the placed fields.
% did_v1 temporal_frequency_tuning -> temporal_frequency_tuning_calculation
% (#88), from the WRITER-shaped fixture below. UPDATED for #88: the leaf is the
% concrete *_calculation class (under tuning_curve_calculation); the consumed
% curve -> input_id; the TF axis -> data.keys; the five co-existing fits ->
% tuning_curve_calculation.model_fit with {model, coefficients list, goodness,
% metrics, sampled_fit}; `fitless` -> the leaf's interpolated_values.
% UPDATED 2026-10-27 ([absolute-value fits are a second calculation], Jess
% Haley): the `abs` block no longer carries the document; it is a second
% calculation of the same class, whose method says the response was made
% absolute.
% UPDATED 2026-10-30 ([interpolated values are a list], Decided by Jess Haley,
% 2026-10-30, did-schema V_eta_go_forward_class_audit.md): run on a copy of the
% loaded schema without the list and with it (did2.unittest.helpers.
% interpolatedListSchema), so both shapes are checked whatever did-schema
% `main` declares. With the list, v1 `abs.fitless` is the main calculation's
% second interpolated_values entry ('absolute value').
% UPDATED 2026-10-30 ([absolute-value fits are fit entries], Decided by Jess
% Haley, 2026-10-28; supersedes [absolute-value fits are a second
% calculation]): there is no second calculation; the abs fit (the fixture's
% abridged `abs` holds fit_dog) is a sixth model_fit entry of the ONE
% calculation, response_transform 'absolute value'. Without the list declared
% `abs.fitless` has no home, so the document carries (carry-056).
% [one real class per calculator] (Jess Haley, 2026-12-11): in the temporal
% frequency calculator's own block once the schema declares it
[tfBlock, tfInBlock] = did2.unittest.helpers.resultBlockName('temporal_frequency_tuning_calculation');
if tfInBlock
    assertTrue(testCase, did2.unittest.helpers.schemaDeclares('temporal_frequency_tuning_calculation', ...
        {tfBlock, 'model_fit', 'response_transform'}), ...
        'the schema in use declares no model_fit response_transform on the calculator');
else
    assertTrue(testCase, did2.unittest.helpers.fitDeclares({'response_transform'}), ...
        'the schema in use declares no model_fit response_transform (did-schema f02a251)');
end
for listDeclared = [false true]
    did2.unittest.helpers.interpolatedListSchema(testCase, listDeclared);
    checkTemporalFrequencyFold(testCase, listDeclared);
end
end

function checkTemporalFrequencyFold(testCase, listDeclared)
% testTemporalFrequencyTuningFoldsToCalculationLeaf on the schema in use, which
% declares interpolated_values a list when LISTDECLARED
body = temporalFrequencyTuningBody();
out = did2.convert.migrators_j.temporal_frequency_tuning(body);
if ~listDeclared
    % abs.fitless has no home without the list: carried whole as v1
    verifyTrue(testCase, isscalar(out) && isequaln(out{1}, body), ...
        'no interpolated_values list: abs.fitless has no home, the document carries');
    return;
end
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyEqual(testCase, numel(out), 10, ['no second (absolute-value) calculation; + the program entity ' ...
    'and the calculator''s "part of" it ([software components are named as their repo calls them], 2026-12-11)']);
nCalcs = 0;
for k = 1:numel(out)
    if ~isempty(did2.document.blockOf(out{k}, 'temporal_frequency_tuning_calculation'))
        nCalcs = nCalcs + 1;
    end
end
verifyEqual(testCase, nCalcs, 1, 'one calculation per calculator output (T10)');
verifyFalse(testCase, any(strcmp(names, 'observation+frequency')));
leaf = calcLeafJ(testCase, out, 'temporal_frequency_tuning_calculation', 'tft_1', 'tf_elem_3');
verifyEqual(testCase, depValue(leaf, 'input_id'), 'tc_tf_9');
if did2.schema.cache.shared().sessionIsStated()
    % [session membership is stated, not stored]: no session_id edge is kept
    verifyEmpty(testCase, depValue(leaf, 'session_id'), ...
        'a schema that states membership stores no session_id edge');
else
    verifyEqual(testCase, depValue(leaf, 'session_id'), 'sess_09');
end
superNames = {leaf.document_class.superclasses.class_name};
verifyTrue(testCase, any(strcmp(superNames, 'tuning_curve_calculation')));
verifyEqual(testCase, char(did2.document.blockOf(leaf, 'interaction').method.term.node), 'OBI:0200072');   % [tuning fits use curve fitting now], Jess Haley 2026-10-27
% [one calculation per named calculator output] (Jess Haley, 2026-10-28): the
% method holds no `function` list; the five fits name their own models
verifyEqual(testCase, nParamsJ(leaf), 0, ...
    'a bare temporal_frequency_tuning document carries no input_parameters, and its five models write no function list');
verifyEqual(testCase, paramTextJ(leaf, 'function'), '');

verifyEqual(testCase, did2.document.blockOf(leaf, 'data').covariates(1).numeric, [1 2 4 8]);
verifyEqual(testCase, lower(did2.document.blockOf(leaf, 'data').dimensions(1).term.name), 'temporal frequency');
% the statistics under either name ([abbreviations spelled out], Decided by
% Jess Haley, 2026-12-28; the name written: testSpelledOutNames)
v = did2.unittest.helpers.oldSlotNames(did2.unittest.helpers.valueCell(leaf), 'tuning_curve');
verifyEqual(testCase, v.mean, [1; 5; 9; 3]);
verifyEqual(testCase, v.stddev, [0.1; 0.2; 0.3; 0.4]);
verifyEqual(testCase, v.stderr, [0.05; 0.1; 0.15; 0.2]);
verifyEqual(testCase, size(v.individual), [4 2]);   % #88 D3: stimuli x trials
verifyEqual(testCase, v.control.mean, [0.5; 0.5; 0.5; 0.5]);
verifyEqual(testCase, did2.unittest.helpers.tuningSummary(leaf, 'significance').visual_response_anova_p, ...
    0.002, 'AbsTol', 1e-12);
verifyEqual(testCase, did2.unittest.helpers.tuningSummary(leaf, 'significance').across_stimuli_anova_p, ...
    0.031, 'AbsTol', 1e-12);
[iv, ivAbs, nIv] = did2.unittest.helpers.interpolatedEntries( ...
    did2.unittest.helpers.tuningSummary(leaf, 'interpolated_values'));   % [tuning summaries in the value]
verifyEqual(testCase, iv.preferred_value, 4.2, 'AbsTol', 1e-12);
% the values as stated first, then |response| (the fixture's abs.fitless is
% the same struct as its fitless)
verifyEqual(testCase, nIv, 2, 'as stated, then |response|');
ivList = did2.unittest.helpers.tuningSummary(leaf, 'interpolated_values');
if iscell(ivList); ivList = [ivList{:}]; end
verifyTrue(testCase, ~isfield(ivList, 'response_transform') ...
    || isempty(ivList(1).response_transform), 'the first entry is as stated');
verifyEqual(testCase, did2.schema.enumText(ivList(2).response_transform, 'response_transform'), ...
    'absolute value');   % the char or its term ([enum values are terms])
verifyEqual(testCase, ivAbs.preferred_value, 4.2, 'AbsTol', 1e-12);

mfAll = did2.unittest.helpers.tuningSummary(leaf, 'model_fit');   % [one fit entry], Jess Haley 2026-10-22
if iscell(mfAll); mfAll = [mfAll{:}]; end
transforms = arrayfun(@(e) fitTransformJ(e), mfAll, 'UniformOutput', false);
% [absolute-value fits are fit entries]: the abridged abs block's fit_dog,
% after the five fits as stated
verifyEqual(testCase, transforms, [repmat({''}, 1, 5), {'absolute value'}]);
absFit = mfAll(strcmp(transforms, 'absolute value'));
assertEqual(testCase, numel(absFit), 1, 'one absolute-value fit entry (fit_dog)');
verifyEqual(testCase, char(absFit.model.node), 'EMPTY:0000442');   % [tuning fit coefficients named by symbol]
verifyEqual(testCase, absFit.metrics.bandwidth, 2.65, 'AbsTol', 1e-12);
mf = mfAll(strcmp(transforms, ''));
assertEqual(testCase, numel(mf), 5, ...
    ['the TF family carries five co-existing fits (dog, movshon, movshon_c, ' ...
     'spline, gausslog); a single model_fit means the array collapsed']);
% UPDATED 2026-11-11 ([tuning fit coefficients named by symbol], Jess Haley):
% each model is a term found by node; movshon and movshon c are one model
% (EMPTY:0000443), movshon with the constraint C = 0
gotModels = sort(arrayfun(@(e) char(e.model.node), mf, 'UniformOutput', false));
verifyEqual(testCase, gotModels, {'EMPTY:0000442', 'EMPTY:0000443', 'EMPTY:0000443', ...
    'EMPTY:0000444', 'EMPTY:0000445'});
byNode = @(node, held) mf(arrayfun(@(e) strcmp(char(e.model.node), node) ...
    && strcmp(constraintTextJ(e), held), mf));
mv = byNode('EMPTY:0000443', 'C=0');
assertEqual(testCase, numel(mv), 1, 'expected exactly one movshon entry');
verifyEqual(testCase, did2.schema.slotOf(mv.goodness, 'goodness', 'r2'), 0.83, ...
    'AbsTol', 1e-12);   % r2 or r_squared ([abbreviations spelled out])
verifyEqual(testCase, mv.metrics.preferred_value, 4.0, 'AbsTol', 1e-12);
verifyEqual(testCase, nCoeffJ(mv), 4);   % [k fc fh B]
mvc = byNode('EMPTY:0000443', '');
assertEqual(testCase, numel(mvc), 1, 'expected exactly one movshon c entry');
verifyEqual(testCase, nCoeffJ(mvc), 5);   % [k fc fh B C]
dg = byNode('EMPTY:0000442', '');
assertEqual(testCase, numel(dg), 1, 'expected exactly one dog entry');
% the writer's leading constant 0 is not a coefficient: [a1 b1 a2 b2]
verifyEqual(testCase, nCoeffJ(dg), 4);
verifyEqual(testCase, dg.metrics.bandwidth, 2.65, 'AbsTol', 1e-12);
sp = byNode('EMPTY:0000445', '');
assertEqual(testCase, numel(sp), 1, 'expected exactly one spline entry');
verifyEqual(testCase, nCoeffJ(sp), 0, ...
    'the spline fit has no parameters block in the writer; coefficients here would be invented');
verifyFalse(testCase, any(strcmp(gotModels, 'abs')));
end

function s = constraintTextJ(e)
% a model_fit entry's constraints as sorted 'symbol=value' text ('' when none)
s = '';
if ~isfield(e, 'constraints') || isempty(e.constraints)
    return;
end
c = e.constraints;
if isstruct(c); c = num2cell(c); end
parts = cellfun(@(x) sprintf('%s=%g', fitSymbolT(x), x.numeric), c, ...   % the new numeric shape
    'UniformOutput', false);
s = strjoin(sort(parts), ';');
end

function t = fitTransformJ(e)
% a model_fit entry's response_transform ('' when absent or empty)
t = '';
if isfield(e, 'response_transform') && ~isempty(e.response_transform)
    % the char or its term ([enum values are terms], Decided by Jess Haley,
    % 2026-12-28; did2.schema.enumText reads either)
    t = did2.schema.enumText(e.response_transform, 'response_transform');
end
end

% ---- helpers for the #88 calculation tests ----


function testNeuronExtracellularMintsDerivedSubject(testCase)
% #9 grain-B pattern: a sorted unit is a DERIVED subject, not an observation of the
% recording. neuron_extracellular -> entity (cell) + derived_from relation (unit <-
% the recording element) + anchor + CALCULATIONS about the unit (#73 review item
% 48, 2026-10-21): cluster_index as a label, quality_number as a score. No app
% block here, so NO software (Decided by Jess Haley, 2026-10-22 [sorter
% software]; it was the invented 'spike sorter' fallback until then). 1 -> 5.
%
% WAS 4 UNTIL 2026-08-17. The fifth body is the `count_assertion` carrying
% `cluster_index`, which until then survived only as text inside
% `subject.local_identifier`. This fixture carries NO `mean_waveform`, so the
% sixth body (the voltage_observation) is correctly absent here -- that fold has
% its own file, testMigratorsJNeuronExtracellular.m.
body = struct();
body.document_class = struct('class_name', 'neuron_extracellular', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = struct('name', {'element_id'}, 'value', {'rec_sub_1'});
body.base = struct('id', 'ne_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.neuron_extracellular = struct('cluster_index', 7, 'quality_number', 3, ...
    'number_of_channels', 1);   % no waveform: the writers' 1 (a 4 is carried as v1)

out = did2.convert.migrators_j.neuron_extracellular(body);
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
% INVERTED 2026-10-27 ([neuron uses the sorted unit's cell], Jess Haley): no
% unit entity and no derived_from are minted; the calculations are about the
% element's own entity (rec_sub_1). 1 -> 3: the anchor and two calculations.
verifyEqual(testCase, numel(out), 3, ...
    sprintf('expected 3 bodies, got %d: %s', numel(out), strjoin(names, ', ')));
verifyFalse(testCase, any(strcmp(names, 'cell')), 'no entity of its own');
verifyFalse(testCase, any(strcmp(names, 'directed_relation')), 'no derived_from of its own');
verifyTrue(testCase, any(strcmp(names, 'calculation+score')));
verifyTrue(testCase, any(strcmp(names, 'calculation+label')));
verifyFalse(testCase, any(strcmp(names, 'software')), 'no software is invented');
verifyFalse(testCase, any(strcmp(names, 'calculation+voltage')), ...
    'no mean_waveform in this fixture -- a calculation here would be a husk');
% the quality calculation is about the sorted unit's entity, the element
qobs = out{find(strcmp(names, 'calculation+score'), 1)};
verifyEqual(testCase, depValue(qobs, 'entity_id'), 'rec_sub_1');
verifyEqual(testCase, did2.unittest.helpers.valueCell(qobs).score, 3, 'AbsTol', 1e-9);
% [every v1 id survives]: the first calculation (the cluster index) keeps ne_1
lab = out{find(strcmp(names, 'calculation+label'), 1)};
verifyEqual(testCase, did2.document.idOf(lab), 'ne_1');
end

function body = spikeClustersBody()
% Fixture built from the NDI TEMPLATE (ndi_common/database_documents/apps/
% spikesorter/spike_clusters.json). Three property fields, none of which the old
% fixture had; four dependencies, of which the old fixture had two.
body = struct();
body.document_class = struct('class_name', 'spike_clusters', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'app'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
body.depends_on = [ struct('name', 'sorting_parameters_id', 'value', 'sp_1'), ...
                    struct('name', 'element_id', 'value', 'sub_8'), ...
                    struct('name', 'extraction_parameters_id', 'value', 'ep_1'), ...
                    struct('name', 'spikewaves_doc_id', 'value', 'sw_1')];
body.base = struct('id', 'sc_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
body.spike_clusters = struct('epoch_info', struct('epoch_number', 1), ...
    'clusterinfo', struct('number', {1, 2}, 'quality', {'good', 'mua'}), ...
    'waveform_sample_times', [0; 1; 2]);
body.files = struct('file_list', {{'spike_cluster.bin'}});
end

function testSpikeClustersDefersToSecondPass(testCase)
% The old fold declared a sampled_body of n = num_spikes. `num_spikes` does not
% exist, so it defaulted to 0 and every document claimed the sorter assigned NO
% spikes -- a fabricated measurement invisible to both Phase 1 counters (the
% value is numeric 0, not a blank, and output WAS produced). The count is
% recoverable only from spike_cluster.bin, which single-document migrators carry
% without reading.
out = did2.convert.migrators_j.spike_clusters(spikeClustersBody());
verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'spike_clusters');
verifyEqual(testCase, numel(out{1}.spike_clusters.clusterinfo), 2);
verifyEqual(testCase, out{1}.spike_clusters.waveform_sample_times, [0; 1; 2]);
verifyEqual(testCase, out{1}.files.file_list{1}, 'spike_cluster.bin');
verifyFalse(testCase, isfield(out{1}, 'subject_statement'));
end

function testSpikeClustersRejectsInventedShape(testCase)
body = spikeClustersBody();
body.spike_clusters = struct('num_clusters', 5, 'num_spikes', 400);
verifyError(testCase, @() did2.convert.migrators_j.spike_clusters(body), ...
    'did2:convert:spikeClustersInventedShape');
end

function testHartleyCalcWithoutAnNgridBlockIsRefused(testCase)
% INVERTED 2026-10-21 (was testHartleyCalcPassesThroughOn88). The passthrough
% existed because receptive_field.value was a REQUIRED structure declaring no
% sub-fields, so no receptive_field_calculation could validate (corpus run
% 39550766416 quarantined all 210 of 20211116's documents). did-schema
% data_body AMENDMENT 5 (rule value_inline_or_body) lifted that: the fold
% runs, and this fixture, which carries no `ngrid` block and so no response
% volume, is REFUSED rather than emitted as a receptive field whose value
% lives nowhere. testMigratorsJHartleyCalc owns the fold itself.
body = struct();
body.document_class = struct('class_name', 'hartley_calc', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = struct('name', {'element_id'}, 'value', {'sub_h'});
body.base = struct('id', 'hc_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.hartley_calc = struct('input_parameters', struct());
verifyError(testCase, @() did2.convert.migrators_j.hartley_calc(body), ...
    'did2:convert:hartleyNgridBlockMissing');
end

function testFitcurveWithASubjectIsCarriedUntilItsTable(testCase)
% INVERTED 2026-12-05 (was testFitcurveFoldsToResidualScore, which pinned the
% `model_fit` calculation). Decided by Jess Haley, 2026-12-05 [fitcurve
% carried until its table] (did-schema did_v2_go_forward_class_audit.md,
% did-schema #478): "until [free-text fits by a table per fit]'s table maps a
% fit type, a v1 `fitcurve` is carried whole as v1 and counted". No table
% exists, so a fitcurve WITH a subject (and an app block naming the run) comes
% back as its untouched source, id kept, with ONE carried_as_v1 note citing
% carry-199 (`needs_mapping`) and naming its equation; no calculation is
% written.
body = fitcurveBody('fc_1', 'sub_9');
body.app = struct('name', 'ndi.fit', 'version', '1.0', 'os', 'GLNXA64', ...
    'os_version', '6.1', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
verifyFitCarriedUntilItsTable(testCase, @did2.convert.migrators_j.fitcurve, body, 'carry-199');
end

function testFitcurveWithNoOperatingSystemIsCarriedUntilItsTable(testCase)
% INVERTED 2026-12-05 (was testFitcurveWithNoOperatingSystemFoldsWithoutTheEdge;
% before 2026-10-21 testFitcurveWithNoOperatingSystemPassesThrough). The same
% fitcurve with no `app` block: carried under carry-199 as above.
verifyFitCarriedUntilItsTable(testCase, @did2.convert.migrators_j.fitcurve, ...
    fitcurveBody('fc_1', 'sub_9'), 'carry-199');
end

function verifyFitCarriedUntilItsTable(testCase, migrator, body, row)
% MIGRATOR on BODY (a fit WITH a subject) returns BODY untouched, one
% document, and writes exactly one carried_as_v1 note: ROW, `needs_mapping`,
% naming the fit's equation ([free-text fits by a table per fit] / [fitcurve
% carried until its table])
did2.convert.reportNote('reset');
cleanup = onCleanup(@() did2.convert.reportNote('reset'));
out = migrator(body);
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
assertEqual(testCase, numel(out), 1, strjoin(names, ', '));
verifyTrue(testCase, isequaln(out{1}, body), 'carried whole: the source, untouched');
verifyEqual(testCase, out{1}.base.id, body.base.id, 'id kept');
verifyFalse(testCase, any(strcmp(names, 'calculation+model_fit')), ...
    'no model_fit calculation is written until a table maps the fit type');
notes = did2.convert.reportNote('collect');
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry is noted');
verifyEqual(testCase, notes.carried_as_v1.count, 1);
d = notes.carried_as_v1.details{1};
verifyTrue(testCase, startsWith(d, ['[' row '] needs_mapping: ']), d);
cls = body.document_class.class_name;
verifyTrue(testCase, contains(d, body.(cls).fit_equation), d);
verifyEqual(testCase, notes.carried_as_v1.register_rows, {row});
verifyEqual(testCase, notes.carried_as_v1.ids, {body.base.id});
end

function body = fitcurveBody(id, elementId)
% Built from the NDI TEMPLATE: fit_equation and fit_sse are what it carries.
body = struct();
body.document_class = struct('class_name', 'fitcurve', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = struct('name', {'element_id'}, 'value', {elementId});
body.base = struct('id', id, 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.fitcurve = struct('fit_equation', 'gaussian', 'fit_sse', 12.5);
end

function testFitcurveWithNoSubjectPassesThroughInsteadOfObservingNobody(testCase)
% THE GUARD. This fixture is the NDI TEMPLATE EXACTLY: one dependency,
% `fit_example_data_id`, and no subject-bearing edge of any kind. That is what
% a real fitcurve document looks like -- `element_id` has never been in the
% template's history and NDI has no writer for the class at all.
%
% NOTE WHAT THIS MEANS ABOUT THE TEST ABOVE. testFitcurveFoldsToResidualScore
% hands the migrator an `element_id`, i.e. it asserts the migrator's own
% assumption back to it, so it could never have caught this. It stays, because
% documents MAY carry edges the template does not declare and that path has to
% keep working -- but it is not evidence that the path is ever taken.
%
% Before the guard this emitted a score_observation with an empty subject_id:
% a residual sum of squares about nobody, invisible to every gate because
% references.m skips empty edges.
body = struct();
body.document_class = struct('class_name', 'fitcurve', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = struct('name', {'fit_example_data_id'}, 'value', {''});
body.base = struct('id', 'fc_2', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.fitcurve = struct('fit_equation', 'gaussian', 'fit_sse', 12.5);

out = did2.convert.migrators_j.fitcurve(body);

verifyEqual(testCase, numel(out), 1, ...
    'a subject-less fitcurve must pass through as exactly one document');
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyFalse(testCase, any(strcmp(names, 'observation+score')), ...
    'must NOT emit an observation with no subject');
verifyEqual(testCase, names{1}, 'fitcurve');
% id preserved and the payload intact, so the second pass still has both.
verifyEqual(testCase, out{1}.base.id, 'fc_2');
verifyEqual(testCase, out{1}.fitcurve.fit_sse, 12.5, 'AbsTol', 1e-9);
verifyEqual(testCase, out{1}.fitcurve.fit_equation, 'gaussian');
end

function testASubjectlessFitIsCarriedWholeAsV1WithANote(testCase)
% [one folder, final classes only] (Decided by Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md): the guard above no longer passes the fit
% through silently under its retire class; through the pipeline it is carried
% whole as v1 with a `carried_as_v1` note ([passthrough stays v1]). No register
% row covers it yet, so the note cites none.
v1 = struct();
v1.document_class = struct('class_name', 'fitcurve', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
v1.depends_on = struct('name', {'fit_example_data_id'}, 'value', {''});
v1.base = struct('id', 'fc_4', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.fitcurve = struct('fit_equation', 'gaussian', 'fit_sse', 12.5);
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyTrue(testCase, contains(d, 'no calculation subject'), d);
end

function testFitcurveWithAnEmptyElementIdIsAlsoGuarded(testCase)
% The edge being PRESENT but blank is the same defect as the edge being absent
% -- and it is the shape the invented-empty-edge pattern produces, so it is
% worth pinning separately rather than assuming the isempty covers it.
body = struct();
body.document_class = struct('class_name', 'fitcurve', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = struct('name', {'element_id'}, 'value', {''});
body.base = struct('id', 'fc_3', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.fitcurve = struct('fit_equation', 'gaussian', 'fit_sse', 1.5);

out = did2.convert.migrators_j.fitcurve(body);

verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'fitcurve');
verifyEqual(testCase, out{1}.base.id, 'fc_3');
end

function testVmspikefitIsCarriedUntilItsTable(testCase)
% INVERTED 2026-12-05 (was testVmspikefitFoldsToResidualScore, which pinned the
% `model_fit` calculation). Decided by Jess Haley, 2026-12-04 [free-text fits
% by a table per fit] (did-schema did_v2_go_forward_class_audit.md, did-schema
% #478): "a fit outside the table (every `vmspikefit` until a writer is found)
% is carried as v1 and counted". With a subject, with and without an app
% block: the untouched source, id kept, one carried_as_v1 note citing
% carry-200 (`needs_mapping`).
body = struct();
body.document_class = struct('class_name', 'vmspikefit', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = struct('name', {'element_id'}, 'value', {'sub_a'});
body.base = struct('id', 'vf_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.vmspikefit = struct('fit_equation', 'exp2', 'fit_sse', 3.25);
verifyFitCarriedUntilItsTable(testCase, @did2.convert.migrators_j.vmspikefit, body, 'carry-200');
body.app = struct('name', 'vm', 'version', '1', 'os', 'GLNXA64');
verifyFitCarriedUntilItsTable(testCase, @did2.convert.migrators_j.vmspikefit, body, 'carry-200');
end

function body = simpleCalcDoc()
% Built from the NDI template + writer (+ndi/+calc/+example/simple.m), NOT from
% our schema: the block is {input_parameters, answer}, the only edge is
% document_id pointing at the INPUT document, and the parent is app -- not the
% result_value/result_units/element_id/calculator shape our V_alpha snapshot
% claimed.
body = struct();
body.document_class = struct('class_name', 'simple_calc', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base', 'app'}, 'class_version', {'1.0.0', '1.0.0'}));
body.depends_on = struct('name', {'document_id'}, 'value', {'input_doc_1'});
body.base = struct('id', 'sm_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = struct('name', 'ndi.calc.example.simple', 'version', '1.0');
body.simple_calc = struct('input_parameters', struct('answer', 5), 'answer', 5);
end

function testSimpleCalcDefersToSecondPass(testCase)
% simple_calc has no subject-bearing edge: the writer sets only document_id,
% pointing at the document the calculation ran ON. Reaching a subject means
% following that edge, which needs the migrated-id graph. So the document is
% carried through intact rather than turned into an observation about nobody.
out = did2.convert.migrators_j.simple_calc(simpleCalcDoc());
verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'simple_calc');
verifyEqual(testCase, out{1}.simple_calc.answer, 5);
% no husk observation, and no stray anchor left behind either
verifyFalse(testCase, isfield(out{1}, 'subject_statement'));
end

function testSimpleCalcRejectsInventedShape(testCase)
% result_value/result_units are DID-side inventions -- the class has no units
% field at all. Their presence means a fixture or caller was built against our
% schema instead of the real document, which is the mistake being corrected.
body = simpleCalcDoc();
body.simple_calc = struct('result_value', 12.5, 'result_units', 'Hz');
verifyError(testCase, @() did2.convert.migrators_j.simple_calc(body), ...
    'did2:convert:simpleCalcInventedShape');
end

function testTheNeedsHomeClassesAreCarriedWholeAsV1(testCase)
% [simple_calc carries as needs home] and [unbuilt spike classes carry as needs
% home] (Decided by Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): each is carried whole as v1 through the
% carry path, citing a needs-home register row (carry-102..104), read raw so
% the carry is
% the untouched v1 source.
% spikewaves left this list on 2026-11-10 ([spike waveforms built now]): it
% converts (testMigratorsJSpikewaves).
fixtures = {simpleCalcDoc(), spikeClustersBody(), binnedSpikeRateBody()};
for k = 1:numel(fixtures)
    v1 = jsondecode(jsonencode(fixtures{k}));
    cls = v1.document_class.class_name;
    verifyTrue(testCase, any(strcmp(did2.convert.rawV1Classes(), cls)), [cls ': read raw']);
    out = runJ(v1);
    verifyCarriedWholeAsV1(testCase, v1, out);
    emitted = out.migrated{1}.toStruct();
    verifyEqual(testCase, emitted.document_class.schema_version, 'did_v1', cls);
    emitted.document_class = rmfield(emitted.document_class, 'schema_version');
    verifyTrue(testCase, isequaln(emitted, v1), [cls ': the carry is not the v1 source']);
    d = out.summary.migration_notes.carried_as_v1.distinct_details{1};
    rowOf = struct('simple_calc', 'carry-104', ...
        'spike_clusters', 'carry-102', 'binnedspikeratevm', 'carry-103');
    verifyTrue(testCase, startsWith(d, ['[' rowOf.(cls) '] ']), [cls ': ' d]);
    verifyTrue(testCase, contains(d, 'awaiting_home'), [cls ': ' d]);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, r.carried, cls);
    verifyTrue(testCase, r.ok, cls);
end
end

function body = vmResidualsBody()
% Fixture built from the NDI TEMPLATE (ndi_common/database_documents/apps/
% vhlab_voltage2firingrate/vmneuralresponseresiduals.json). element_id is the
% ONLY dependency -- the vmspikefit_id edge the old fixture carried does not
% exist -- and the fit-quality fields are goodness_of_fit / total_power /
% residual_power, not mean_residual.
body = struct();
body.document_class = struct('class_name', 'vmneuralresponseresiduals', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = struct('name', {'element_id'}, 'value', {'sub_c'});
body.base = struct('id', 'rr_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.vmneuralresponseresiduals = struct( ...
    'element_epochid', 't00001', ...
    'parameters', struct('number_traces', 1, 'samples_per_trace', 1000, 'units', 'V'), ...
    'column_labels', struct('first_column', 'Time (s)', ...
        'second_column', 'Raw signal', 'third_column', 'Raw signal with spikes', ...
        'fourth_column', 'Fit signal', 'fifth_column', 'Residual signal'), ...
    'goodness_of_fit', '', 'total_power', '', 'residual_power', '');
end

function testVmResidualsDefersToSecondPass(testCase)
% THE FRAGMENT FAILURE MODE, and the reason Phase 1 needed more than one
% counter. `mean_residual` never matched, so the isnumeric guard never passed
% and the old migrator fell out of its only branch having emitted nothing but a
% bare session anchor: payload dropped, stray time-reference left behind. That
% is not hollow (no blank required field) and not an unconverted document
% (output WAS produced), so NO counter saw it.
out = did2.convert.migrators_j.vmneuralresponseresiduals(vmResidualsBody());
verifyEqual(testCase, numel(out), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out{1}), 'vmneuralresponseresiduals');
verifyEqual(testCase, out{1}.vmneuralresponseresiduals.element_epochid, 't00001');
verifyEqual(testCase, out{1}.vmneuralresponseresiduals.column_labels.fifth_column, ...
    'Residual signal');
% no husk observation, and no stray anchor either
verifyFalse(testCase, isfield(out{1}, 'subject_statement'));
end

function testVmResidualsRejectsInventedShape(testCase)
body = vmResidualsBody();
body.vmneuralresponseresiduals = struct('mean_residual', 1.7);
verifyError(testCase, @() did2.convert.migrators_j.vmneuralresponseresiduals(body), ...
    'did2:convert:vmResidualsInventedShape');
end

function testAnUnplacedSyncruleMappingIsCarriedUntouched(testCase)
% INVERTS testSyncruleMappingEpochnodeToTimeReference, which pinned the #58
% reshape (epoch_clock / epoch_id nested under a time_reference, stamped
% did_v2). A mapping that cannot be placed between two per-system references is
% carried UNTOUCHED as v1 ([passthrough stays v1], [generic stage is lossless];
% [device clocks on one epoch] (3), Jess Haley, 2026-10-26).
body = struct();
body.document_class = struct('class_name', 'syncrule_mapping', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = [ struct('name', 'syncgraph_id', 'value', 'sg_1'), ...
                    struct('name', 'syncrule_id',  'value', 'sr_1') ];
body.base = struct('id', 'sm_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
nodeA = struct('epoch_clock', 'dev_local_time', 'epoch_id', 't00001', ...
    'epoch_session_id', 'sess_09', 'epochprobemap', 'name\treference\n', ...
    'objectclass', 'ndi.daq.system.mfdaq', 'objectname', 'vhvis_spike2', ...
    't0_t1', [0 300]);
nodeB = struct('epoch_clock', 'utc', 'epoch_id', 't00002', ...
    'epoch_session_id', 'sess_09', 'epochprobemap', '', 'objectclass', '', ...
    'objectname', 'vhintan', 't0_t1', [5 305]);
body.syncrule_mapping = struct('cost', 1.0, 'mapping', [1 0; 0 1], ...
    'epochnode_a', nodeA, 'epochnode_b', nodeB);
bodies = did2.convert.migrators_j.syncrule_mapping(body);
verifyEqual(testCase, numel(bodies), 1);
verifyTrue(testCase, isequaln(bodies{1}, body), 'returned untouched');
out = runJ(body);
verifyEqual(testCase, numel(out.migrated), 1);
d = out.migrated{1};
verifyEqual(testCase, char(d.get('document_class.schema_version')), 'did_v1');
verifyEqual(testCase, d.get('syncrule_mapping.epochnode_a.epoch_clock'), 'dev_local_time');
verifyEqual(testCase, d.get('syncrule_mapping.epochnode_b.objectname'), 'vhintan');
verifyTrue(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'));
end

% ===================== oneepoch: carried whole as v1 =========================
%
% `oneepoch` reached 2026-08-10 with no V_eta schema, no migrator and no row on
% any worklist, because coverage.py tagged it non-production. It is production:
% ndi.element.oneepoch concatenates an element's N epochs into one, written at
% src/ndi/element.m:387 and read back at +ndi/+element/oneepoch.m:78-80. Until
% 2026-10-29 the migrator kept the class and folded its inherited
% element_epoch block onto it (as `clocks`). Since [reshaped retire classes
% carried] (Jess Haley, 2026-10-29, did-schema V_eta_go_forward_class_audit.md,
% "B") every oneepoch is carried whole as v1: one on a global clock with its
% output element, citing the element's carry ([global-clock oneepoch carried
% with its element], Jess Haley, 2026-10-30; these tests), one stitched on
% device-local time under carry-126 (testRawV1RoundTripOneEpoch).
%
% These drive the FULL pipeline via runJ, not the migrator directly.

function v1 = oneEpochOnAGlobalClock(id)
% a oneepoch whose clocks include a global one (utc)
v1 = struct();
v1.document_class = struct('class_name', 'oneepoch', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'element_epoch', 'class_version', '1.0.0'), ...
                      struct('class_name', 'base',          'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid',       'class_version', '1.0.0')]);
v1.depends_on = struct('name', {'element_id'}, 'value', {'elem_1'});
v1.base = struct('id', id, 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.epochid = struct('epochid', 'whole_session_ref1');
v1.element_epoch = struct('epoch_clock', 'utc,dev_local_time', 't0_t1', [0 1; 2 3]);
v1.oneepoch = struct('epoch_ids', 't00001,t00002,t00003');
end

function testOneEpochOnAGlobalClockIsCarriedWholeAsV1(testCase)
% INVERTED 2026-10-29 from testOneEpochFoldsItsInheritedBlockAndKeepsItsClass,
% which asserted the class was KEPT (`oneepoch`, stamped v2) with its
% element_epoch block folded away. [reshaped retire classes carried] (Jess
% Haley, 2026-10-29): it is carried whole as v1. [global-clock oneepoch
% carried with its element] (Jess Haley, 2026-10-30): its note cites its
% output element's carry; its element (elem_1) is not in this batch, so the
% note says so and cites no row (the awaiting_home row it cited until then is
% dropped). testOneEpochCitesItsElementsCarry has the element.
v1 = oneEpochOnAGlobalClock('oe_1');
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
d = out.migrated{1};
verifyEqual(testCase, char(d.get('document_class.schema_version')), 'did_v1');
verifyEqual(testCase, char(d.get('document_class.class_name')), 'oneepoch');
% the inherited block is KEPT as v1 wrote it: nothing folded
sOut = d.toStruct();
verifyTrue(testCase, isfield(sOut, 'element_epoch'), 'the v1 element_epoch block is kept');
verifyFalse(testCase, isfield(sOut.oneepoch, 'clocks'), 'nothing folded onto oneepoch');
note = out.summary.migration_notes.carried_as_v1.distinct_details{1};
verifyEmpty(testCase, regexp(note, 'carry-\d{3}', 'once'), ['cites a row: ' note]);
verifyTrue(testCase, contains(note, 'elem_1, which is not in this batch'), note);
verifyTrue(testCase, contains(note, '[global-clock oneepoch carried with its element]'), note);
verifyEqual(testCase, out.summary.migration_notes.carried_with_element.count, 1);
end

function testOneEpochCitesItsElementsCarry(testCase)
% [global-clock oneepoch carried with its element] (Decided by Jess Haley,
% 2026-10-30, did-schema V_eta_go_forward_class_audit.md, "Q5 a"): a
% global-clock oneepoch is carried with its output element, citing that
% element's carry. ndi.element.oneepoch's output element keeps its input's
% probe type on class ndi.element.oneepoch, which [element types have no
% default] carries (carry-063), so the oneepoch's note cites carry-063. The
% element is listed AFTER the oneepoch: the note is written once the whole
% batch is placed, not when the oneepoch is read.
v1 = oneEpochOnAGlobalClock('oe_5');
el = elementDoc('probeA', 'n-trode', 'ndi.element.oneepoch', 0, 'subj_007', '');
el.base.id = 'elem_1';
out = runJ({v1, el});
verifyEmpty(testCase, out.quarantine);
ids = cellfun(@(d) char(did2.document.idOf(d)), out.migrated, 'UniformOutput', false);
for id = {'oe_5', 'elem_1'}
    d = out.migrated{strcmp(ids, id{1})};
    verifyEqual(testCase, char(d.get('document_class.schema_version')), 'did_v1', ...
        [id{1} ': carried whole as v1']);
end
n = out.summary.migration_notes.carried_as_v1;
verifyEqual(testCase, n.count, 2, 'one note each: the element and its oneepoch');
mine = n.details{strcmp(n.ids, 'oe_5')};
verifyTrue(testCase, startsWith(mine, '[carry-063] a oneepoch on a global clock, carried with its output element elem_1'), mine);
verifyTrue(testCase, contains(mine, '[global-clock oneepoch carried with its element]'), mine);
verifyEqual(testCase, n.register_rows, {'carry-063'}, 'cites only its element''s row');
end

function testOneEpochOfAConvertedElementSaysSo(testCase)
% [global-clock oneepoch carried with its element]: the decision says every
% such element is carried. One whose element CONVERTS (here a device: a probe
% type on an ndi.probe.* class) is still carried, since nothing converts a
% oneepoch, and its note says the element is not carried and cites no row
% (no row is invented; the finding is the team's).
v1 = oneEpochOnAGlobalClock('oe_6');
% [element class not rebuilt is carried] (Jess Haley, 2026-12-11): class
% ndi.probe.timeseries does not rebuild for an n-trode and would now be
% carried; the fixture takes the class NDI writes for it (probetype2object.json)
el = elementDoc('probeA', 'n-trode', 'ndi.probe.timeseries.mfdaq', 1, 'subj_007', '');
el.base.id = 'elem_1';
out = runJ({v1, el});
n = out.summary.migration_notes.carried_as_v1;
ix = find(strcmp(n.ids, 'oe_6'), 1);
assertNotEmpty(testCase, ix, 'the oneepoch has no carry note');
verifyTrue(testCase, contains(n.details{ix}, 'elem_1, which this batch does not carry'), n.details{ix});
verifyEmpty(testCase, regexp(n.details{ix}, 'carry-\d{3}', 'once'), n.details{ix});
end

function testOneEpochCarryKeepsBothClocksAsV1WroteThem(testCase)
% INVERTED 2026-10-29 from testOneEpochCarriesTheClocksTheBaseMigratorBuilt,
% which asserted the base element_epoch migrator's `clocks` records landed on
% `oneepoch.clocks`. The document is now carried whole as v1 ([reshaped retire
% classes carried]): the multi-clock case (oneepoch.m:124 writes
% strjoin(ecs,',')) comes back exactly as v1 wrote it, the comma-joined names
% and the 2-by-N t0_t1.
v1 = oneEpochOnAGlobalClock('oe_2');
s = runJ(v1).migrated{1}.toStruct();
verifyEqual(testCase, s.element_epoch.epoch_clock, 'utc,dev_local_time', ...
    'both clocks in the comma-joined list must survive');
verifyEqual(testCase, s.element_epoch.t0_t1, [0 1; 2 3]);
end

function testOneEpochCarryKeepsTheSourceEpochIdsAndTheElementEdge(testCase)
% INVERTED 2026-10-29 from testOneEpochKeepsTheSourceEpochIdsAndTheElementEdge,
% which asserted them on the kept class. epoch_ids is the ONLY field the class
% declares itself; the calculation that replaces the carry turns it into its
% per-epoch input_id links. On the carry it, the SYNTHETIC epoch id
% (sourceCensus tracks that string as a grouping hazard, citing oneepoch.m:42)
% and the element_id edge are all the v1 source's.
v1 = oneEpochOnAGlobalClock('oe_3');
v1.element_epoch = struct('epoch_clock', 'utc,dev_local_time', 't0_t1', [0 1; 930.35 931.35]);
out = runJ(v1);
verifyCarriedWholeAsV1(testCase, v1, out);
s = out.migrated{1}.toStruct();
verifyEqual(testCase, s.oneepoch.epoch_ids, 't00001,t00002,t00003');
verifyEqual(testCase, s.epochid.epochid, 'whole_session_ref1');
% read tolerantly: depValue takes `document_id` when present, else `value`
verifyEqual(testCase, depValue(s, 'element_id'), 'elem_1');
end

function testOneEpochOnAGlobalClockIsCarriedUnderValidation(testCase)
% INVERTED 2026-10-29 from testOneEpochValidatesAgainstItsNewTombstone, which
% asserted the kept class validated against its V_eta tombstone. A carried
% document is v1 and is never validated against V_eta (v1_to_v2: "A 'did_v1'
% body is never validated against V_eta"), so with validation ON it must still
% not quarantine, and comes back carried.
v1 = oneEpochOnAGlobalClock('oe_4');
out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
if ~isempty(out.quarantine)
    verifyFail(testCase, sprintf('oneepoch quarantined under validation: %s', ...
        out.quarantine(1).reason));
end
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), 'did_v1');
verifyEqual(testCase, char(out.migrated{1}.get('document_class.class_name')), 'oneepoch');
end

function v = depValue(b, name)
% Read an edge off a RAW BODY STRUCT (a direct migrator call, or toStruct()).
%
% ACCEPTS BOTH SPELLINGS, deliberately. universalRenames normalises v1's
% {name, value} to {name, document_id} (universalRenames.m:372-380), so which one
% a body carries depends on where it came from: a migrator that BUILT the edge
% still has `value`, while an edge that came through the rename -- as any
% passthrough's does -- has `document_id`. Observed, not inferred: scratch probe
% 9 (run 31424544834) printed `fieldnames: name, document_id` on a migrated
% oneepoch body, and reading only `value` threw MATLAB:nonExistentField.
%
% This precedence is copied from +did2/+validate/references.m:176-179, which
% takes document_id when present and falls back to value. That the orphan checker
% needs the same fallback is the evidence that both shapes are genuinely live.
%
% `depVal` above reads ONLY `value`, so it is not a drop-in for this. Which of
% the two is right depends on the body, and this one is safe for either.
v = '';
if ~isfield(b, 'depends_on'); return; end
for k = 1:numel(b.depends_on)
    if ~strcmp(b.depends_on(k).name, name); continue; end
    if isfield(b.depends_on(k), 'document_id') && ~isempty(b.depends_on(k).document_id)
        v = b.depends_on(k).document_id;
    elseif isfield(b.depends_on(k), 'value')
        v = b.depends_on(k).value;
    end
    return;
end
end

function testCalculationWithNoOperatingSystemFoldsWithoutTheEdge(testCase)
% INVERTED 2026-10-21 (was testCalculationWithNoOperatingSystemPassesThrough).
% did-schema #88's `calculation.operating_system_id` is OPTIONAL (Jess Haley,
% 2026-10-21 [calculation-os-optional]). A v1 calculator document with no
% `app.os` now FOLDS to its named calculation, id preserved, with the edge
% omitted -- an operating system is never invented.
body = struct();
body.document_class = struct('class_name', 'contrast_tuning', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'sub_8'), ...
                    struct('name', 'stimulus_tuningcurve_id', 'value', 'tc_1')];
body.base = struct('id', 'ct_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.contrast_tuning = struct( ...
    'tuning_curve', struct('contrast', [0 0.25 0.5 1], 'mean', [2 5 9 12]));
out = did2.convert.migrators_j.contrast_tuning(body);
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
assertTrue(testCase, any(strcmp(names, 'contrast_tuning_calculation')), strjoin(names, ', '));
leaf = out{find(strcmp(names, 'contrast_tuning_calculation'), 1)};
verifyEqual(testCase, did2.document.idOf(leaf), 'ct_1', 'id preserved');
verifyEmpty(testCase, depValue(leaf, 'operating_system_id'));
% UPDATED 2026-12-15 ([calculation with no app writes no software], Jess
% Haley): this body has no `app`, so no software is named either (it was named
% from the calculator's method name, the fallback that decision replaces)
verifyEmpty(testCase, depValue(leaf, 'software_id'), ...
    'no software is named after a code class');
end


function a = calcAppJ(name)
% The v1 `app` block ndi.app.newdocument stamps on every app/calculator
% document; values from a real Soph temporal_frequency_tuning_calc document.
a = struct('name', name, 'version', '3c482d1', ...
    'url', 'https://github.com/VH-Lab/NDIcalc-vis-matlab', 'os', 'MACA64', ...
    'os_version', '15.4.1', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
end


function leaf = calcLeafJ(testCase, out, leafClass, id, entityId)
% The #88 calculation contract every calculator fold shares: the named leaf class,
% id preserved, the entity edge, a time reference that is one of the emitted
% documents, and the required software + operating-system edges.
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
at = find(strcmp(names, leafClass), 1);
assertNotEmpty(testCase, at, sprintf('no %s leaf; got: %s', leafClass, strjoin(names, ', ')));
leaf = out{at};
verifyEqual(testCase, did2.document.idOf(leaf), id);
verifyEqual(testCase, depValue(leaf, 'entity_id'), entityId);
ids = cellfun(@(b) char(did2.document.idOf(b)), out, 'UniformOutput', false);
tr = depValue(leaf, 'time_reference_id');
verifyNotEmpty(testCase, tr);
verifyTrue(testCase, any(strcmp(ids, tr)), 'the time reference is not among the emitted documents');
verifyTrue(testCase, any(strcmp(ids, depValue(leaf, 'software_id'))));
verifyTrue(testCase, any(strcmp(ids, depValue(leaf, 'operating_system_id'))));
end


function e = entityByNameJ(out, name)
e = [];
for k = 1:numel(out)
    b = out{k};
    if strcmp(b.document_class.class_name, 'entity') && isfield(did2.document.blockOf(b, 'entity'), 'name') ...
            && strcmp(char(did2.document.blockOf(b, 'entity').name), name)
        e = b; return;
    end
end
error('no entity named %s', name);
end


function e = paramEntryJ(leaf, varName)
e = [];
p = did2.document.blockOf(leaf, 'interaction').method;
if ~isfield(p, 'parameters'); return; end
p = p.parameters;
for k = 1:numel(p)
    if isstruct(p(k).variable) && strcmpi(char(p(k).variable.name), varName)
        e = p(k); return;
    end
end
end


function verifyDoseVolumeGapJ(testCase, d, v)
% [canonical absent only as needs info] (Decided by Jess Haley, 2026-10-30,
% did-schema V_eta_go_forward_class_audit.md): a dose that states only its
% ingredients' amounts leaves the whole formulation's amount out (no
% `volume.liters = NaN`) and lists it as a gap in the migration report
% (jDoseValue).
verifyFalse(testCase, isfield(v, 'volume') && isstruct(v.volume) && ~isempty(v.volume) ...
    && isfield(v.volume, 'liters') && ~isempty(v.volume.liters) && any(isnan(v.volume.liters)), ...
    'the unrecorded amount is left out, not NaN');
ds = d.toStruct();
named = gapFieldsJ(ds);
assertNotEmpty(testCase, named, 'the unrecorded amount is not listed as a gap');
verifyTrue(testCase, any(strcmp(named, gapJ(ds, 'dose.value.volume'))), strjoin(named, ', '));
end

function verifyDoseNoAmountJ(testCase, d)
% [canonical absent only as needs info] (Decided by Jess Haley, 2026-10-30):
% a dose whose source states no amount, nor its kind, states no value (no
% `volume.liters = NaN`), and the run's migration report lists 'dose.value'
% as a gap ([migration record], [gap accepted when the report lists it],
% 2026-11-01; jDoseValue)
ds = d.toStruct();
verifyTrue(testCase, ~isfield(ds, 'dose') ...
    || isempty(did2.unittest.helpers.valueCell(ds)), 'the unrecorded amount is left out, not NaN');
named = gapFieldsJ(ds);
verifyTrue(testCase, any(strcmp(named, gapJ(ds, 'dose.value'))), strjoin(named, ', '));
end

function g = gapJ(doc, path)
% the gap PATH (written as on today's nested schema) as did2.build names it
% for DOC on the schema in use (did2.build.gapPath; did-schema #414)
if isa(doc, 'did2.document'); doc = doc.toStruct(); end
[~, kind] = did2.convert.statementKind(doc);
g = did2.build.gapPath(path, char(doc.document_class.class_name), 'ValueKind', kind);
end

function [fields, reasons] = gapFieldsJ(doc)
% the gaps the run's migration report lists for DOC ([migration record], [gap
% accepted when the report lists it], Jess Haley, 2026-11-01): the fields and
% their reasons, as cellstrs
if isa(doc, 'did2.document'); doc = doc.toStruct(); end
g = did2.convert.migrationReport('gaps', char(did2.document.idOf(doc)));
fields = reshape({g.field}, 1, []);
reasons = reshape({g.reason}, 1, []);
end

function verifyIngredientNoAmountJ(testCase, f, k)
% [canonical absent only as needs info] (Decided by Jess Haley, 2026-10-30) and
% [formulation amount needs info] (2026-10-31, docs/V2_PLAN.md G67 (a)): the
% formulation's ingredient K states no amount (no NaN) and the migration
% report lists 'formulation.value.ingredients(K).concentration' as a gap
% (jDoseBodies).
ing = did2.unittest.helpers.valueCell(f).ingredients;
if iscell(ing); ing = [ing{:}]; end
assertGreaterThanOrEqual(testCase, numel(ing), k);
e = ing(k);
verifyFalse(testCase, isfield(e, 'concentration') && ~isempty(e.concentration), ...
    sprintf('ingredient %d states no amount (not NaN)', k));
fs = f.toStruct();
named = gapFieldsJ(fs);
verifyTrue(testCase, any(strcmp(named, ...
    gapJ(fs, sprintf('formulation.value.ingredients(%d).concentration', k)))), strjoin(named, ', '));
end

function t = paramTextJ(leaf, varName)
e = paramEntryJ(leaf, varName);
t = '';
if ~isempty(e); t = char(e.text); end
end


function v = paramValueJ(leaf, varName)
e = paramEntryJ(leaf, varName);
v = [];
if ~isempty(e); v = e.numeric; end   % the new numeric shape
end


function n = nParamsJ(leaf)
n = 0;
m = did2.document.blockOf(leaf, 'interaction').method;
if ~isfield(m, 'parameters') || ~isstruct(m.parameters); return; end
for k = 1:numel(m.parameters)
    v = m.parameters(k).variable;
    if isstruct(v) && isfield(v, 'name') && ~isempty(v.name); n = n + 1; end
end
end


function n = nCoeffJ(fit)
n = 0;
if ~isfield(fit, 'coefficients') || ~isstruct(fit.coefficients); return; end
c = fit.coefficients;
for k = 1:numel(c)
    if isfield(c(k), 'variable') && isstruct(c(k).variable) && isfield(c(k).variable, 'name') ...
            && ~isempty(c(k).variable.name) && ~isempty(c(k).numeric)   % the new numeric shape
        n = n + 1;
    end
end
end

function n = nLeafJ(migrated, leaf)
% #88: summary.by_class counts raw class names (`observation`, `entity`); a test
% asking for a leaf (`term_observation`, `organism`) counts it here.
n = 0;
for k = 1:numel(migrated)
    if strcmp(did2.unittest.helpers.classKey(migrated{k}), leaf)
        n = n + 1;
    end
end
end


function [f, c] = doseChainJ(migrated, dose)
% #88 dose chain: the dose names its formulation (formulation_id); the
% formulation names its ingredient chemical (ingredient_id).
f = []; c = [];
fId = depVal(dose, 'formulation_id');
for k = 1:numel(migrated)
    if strcmp(did2.document.idOf(migrated{k}), fId); f = migrated{k}; end
end
if isempty(f); error('the formulation the dose names is not in the batch'); end
cId = depVal(f, 'ingredient_id');
for k = 1:numel(migrated)
    if strcmp(did2.document.idOf(migrated{k}), cId); c = migrated{k}; end
end
if isempty(c); error('the chemical the formulation names is not in the batch'); end
end

function a = assertionAboutJ(migrated, entityId, varName)
% #88: the first assertion about entityId whose variable is named varName.
a = [];
for k = 1:numel(migrated)
    d = migrated{k};
    if strcmp(d.get('document_class.class_name'), 'assertion') ...
            && strcmp(depVal(d, 'entity_id'), entityId)
        v = d.get('variable');
        if isstruct(v) && strcmpi(char(v.name), varName)
            a = d; return;
        end
    end
end
end


function n = termNodeJ(t)
% A term's node; '' when the term carries none (the builder leaves an empty
% node out).
n = '';
if isstruct(t) && isfield(t, 'node') && ~isempty(t.node); n = char(t.node); end
end


function t = textAboutJ(migrated, entityId, varName)
% #88: the text value(s) of the text_assertion about entityId named varName,
% as a cell row ({} when there is none).
t = {};
a = assertionAboutJ(migrated, entityId, varName);
if isempty(a); return; end
v = did2.unittest.helpers.valueCell(a);
if iscell(v); v = [v{:}]; end
t = arrayfun(@(e) char(e.text), v, 'UniformOutput', false);
t = reshape(t, 1, []);
end


function g = globalIdsJ(e)
% #88: an entity's global identifiers as a cell row ({} when none).
g = {};
s = did2.document.blockOf(e, 'entity');
f = did2.schema.renamedField('entity', 'global_identifier');
if isfield(s, f) && ~isempty(s.(f))
    g = reshape(cellstr(s.(f)), 1, []);
end
end

function out = foldPlaceable(testCase, migrator, body)
%FOLDPLACEABLE [generic stage is lossless] / [partly placed is carried as v1]
%   (Jess Haley, 2026-10-25): a writer-shaped calculator fixture that states a
%   field the fold has no home for is CARRIED WHOLE as v1 (returned unchanged,
%   one `carried_as_v1` note naming the fields). Asserted here. Then exactly
%   those fields are removed and the rest is folded, so a fold test still
%   asserts the fold of everything that IS placed.
%   UPDATED 2026-10-30 ([spelling is notation], Jess Haley, 2026-10-26): a
%   recognised response_units spelling ('spikes/s', 'Spikes/s') is placed now,
%   so a fixture whose ONLY unplaced field was that spelling folds as it
%   stands: its first fold is the fold, and it must keep its response unit.
did2.convert.reportNote('reset');
first = migrator(body);
notes = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
if ~(isscalar(first) && isequaln(first{1}, body))
    verifyFalse(testCase, isfield(notes, 'carried_as_v1'), ...
        'the document folded and was also noted as carried');
    verifyGreaterThan(testCase, numel(first), 1, 'the document did not fold');
    out = first;
    return;
end
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry was not noted');
d = notes.carried_as_v1.distinct_details{1};
% each path follows its carry register row tag ('[carry-056] ', [carry register]),
% or the '[carry-100] malformed: ...' head of a field outside the NDI template
% ([tuning stray fields are malformed]): did2.unittest.helpers.carryPaths
paths = did2.unittest.helpers.carryPaths(d);
for k = 1:numel(paths)
    body = removePathJ(body, strsplit(paths{k}, '.'));
end
out = migrator(body);
verifyGreaterThan(testCase, numel(out), 1, ...
    sprintf('with %s removed the document still did not fold', d));
end

function s = removePathJ(s, parts)
%REMOVEPATHJ Remove the field PARTS (a path) from struct S, matching each part
%   case-insensitively (the fold lower-cases fit field names).
if ~isstruct(s) || ~isscalar(s) || isempty(parts); return; end
fn = fieldnames(s);
ix = find(strcmpi(fn, parts{1}), 1);
if isempty(ix); return; end
if isscalar(parts)
    s = rmfield(s, fn{ix});
else
    s.(fn{ix}) = removePathJ(s.(fn{ix}), parts(2:end));
end
end

function n = regNode(node)
%REGNODE NODE as the loaded term registry spells it when it holds it ([migrator
%   writes the registry spelling], Jess Haley, 2026-10-26), else as given.
t = did2.convert.registeredTerm(node, '');
n = node;
if ~isempty(t.name); n = t.node; end
end

function n = regName(name)
%REGNAME NAME as the loaded term registry labels it when it holds it, else as
%   given ([term labels stay as the ontology spells them]).
t = did2.convert.registeredTerm('', name);
n = t.name;
end

function name = halfMaximumNameJ(block)
% contrast_sensitivity.value.<BLOCK>'s half-maximum field as the loaded schema
% spells it ([one spelling for the half-maximum point], Jess Haley, 2026-11-10)
name = 'c50';
if did2.unittest.helpers.schemaDeclares('contrast_sensitivity_calculation', {'value', block, 'half_maximum_below'})
    name = 'half_maximum_below';
end
end

% ============ a probe-map row naming another subject =====================
%
% Decided by Jess Haley, 2026-11-26 (on VH-Lab/NDI-matlab#1309: "This is
% malformed v1", then "Yes"): an element whose v1 epoch probe maps name a
% subject other than its own `subject_id` is malformed v1, carried whole,
% citing carry-170. The Dab case: the bath stimulator bath_230616_BNSTIII_a,
% its own rat (OTRCre) named in 7 epochs' rows, another rat (WT) in 6.

function batch = otherSubjectBatch(rowSubjects)
% the stimulator el_1 ('bath_a', reference 1, session sess_09) of subject
% subj_007 (local identifier 'rat_own@lab'), the subject subj_008
% ('rat_other@lab'), and one epochfiles_ingested per entry of ROWSUBJECTS
% whose epochprobemap names el_1 with that subjectstring
batch = {elementDoc('bath_a', 'stimulator', 'ndi.probe.timeseries.stimulator', 1, 'subj_007', '')};
lids = {'subj_007', 'rat_own@lab'; 'subj_008', 'rat_other@lab'};
for k = 1:size(lids, 1)
    s = struct();
    s.document_class = struct('class_name', 'subject', 'class_version', '1.0.0', ...
        'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
    s.depends_on = struct('name', {}, 'value', {});
    s.base = struct('id', lids{k, 1}, 'session_id', 'sess_09', ...
        'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
    s.subject = struct('local_identifier', lids{k, 2}, 'description', '');
    batch{end+1} = s; %#ok<AGROW>
end
for k = 1:numel(rowSubjects)
    efi = struct();
    efi.document_class = struct('class_name', 'epochfiles_ingested', 'class_version', '1.0.0', ...
        'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
    efi.depends_on = struct('name', {'filenavigator_id'}, 'value', {'fn_1'});
    efi.base = struct('id', sprintf('efi_%d', k), 'session_id', 'sess_09', ...
        'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
    efi.epochfiles_ingested = struct('epoch_id', sprintf('t%05d', k), ...
        'files', {{sprintf('t%05d.abf', k)}}, ...
        'epochprobemap', sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'bath_a\t1\tstimulator\tdab_ephys:ao1\t%s\n'], rowSubjects{k}));
    batch{end+1} = efi; %#ok<AGROW>
end
batch = cellfun(@(b) jsondecode(jsonencode(b)), batch, 'UniformOutput', false);
end

function testAStimulatorWhoseRowsNameAnotherSubjectIsCarried(testCase)
% the carried case: rows name its own rat and another
batch = otherSubjectBatch({'rat_own@lab', 'rat_other@lab', 'rat_own@lab'});
[carried, notes] = did2.unittest.helpers.carryNote(batch);
verifyTrue(testCase, carried, 'the stimulator is carried as its untouched v1 source');
verifyTrue(testCase, contains(notes, ['[carry-170] malformed: its epochprobemap rows ' ...
    'name a subject other than its own (rat_other@lab)']), notes);
% one row naming only the other subject is the same case
[carried, notes] = did2.unittest.helpers.carryNote(otherSubjectBatch({'rat_other@lab'}));
verifyTrue(testCase, carried, notes);
end

function testAStimulatorWhoseRowsNameOnlyItsOwnSubjectConverts(testCase)
% the control: every row names its own subject (by local identifier), so it
% converts, as do the n-trode fixtures above whose rows hold the subject id
batch = otherSubjectBatch({'rat_own@lab', 'rat_own@lab'});
[carried, notes, out] = did2.unittest.helpers.carryNote(batch);
verifyFalse(testCase, carried, notes);
verifyFalse(testCase, contains(notes, 'carry-170'), notes);
verifyNotEmpty(testCase, firstOfClassJ(out.migrated, 'device'), 'the stimulator must convert');
verifyEmpty(testCase, did2.convert.probemapSubjects('others', 'el_1'), ...
    'its own subject is not "another"');
end

% ============ a probe-map row of another type ============================
%
% Decided by Jess Haley, 2026-11-30 [probe map type mismatch is malformed]
% (did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486,
% answer "11. A"): a probe-map row whose type differs from its element's type
% is malformed, as a row naming another subject is under carry-170; the
% element is carried whole as v1 citing carry-170, nothing lost.

function batch = typedRowsBatch(rows)
% otherSubjectBatch's stimulator el_1 and its two subjects, with one
% epochfiles_ingested per row of ROWS ({subjectstring, type} each) naming el_1
batch = otherSubjectBatch({});
for k = 1:size(rows, 1)
    efi = struct();
    efi.document_class = struct('class_name', 'epochfiles_ingested', 'class_version', '1.0.0', ...
        'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
    efi.depends_on = struct('name', {'filenavigator_id'}, 'value', {'fn_1'});
    efi.base = struct('id', sprintf('efi_%d', k), 'session_id', 'sess_09', ...
        'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
    efi.epochfiles_ingested = struct('epoch_id', sprintf('t%05d', k), ...
        'files', {{sprintf('t%05d.abf', k)}}, ...
        'epochprobemap', sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'bath_a\t1\t%s\tdab_ephys:ao1\t%s\n'], rows{k, 2}, rows{k, 1}));
    batch{end+1} = jsondecode(jsonencode(efi)); %#ok<AGROW>
end
end

function testAnElementWhoseRowsNameAnotherTypeIsCarried(testCase)
% the carried case: one of its rows names the type 'display', not its own
% 'stimulator'; the note cites carry-170 and names both types
batch = typedRowsBatch({'rat_own@lab', 'stimulator'; 'rat_own@lab', 'display'});
[carried, notes] = did2.unittest.helpers.carryNote(batch);
verifyTrue(testCase, carried, ['the element is carried as its untouched v1 ' ...
    'source: ' notes]);
verifyTrue(testCase, contains(notes, ['[carry-170] malformed: its epochprobemap rows ' ...
    'name a type other than its own "stimulator" ("display") ([probe map type ' ...
    'mismatch is malformed])']), notes);
verifyEqual(testCase, did2.convert.probemapSubjects('othertypes', 'el_1'), {'display'});
c = did2.convert.probemapSubjects('census');
verifyEqual(testCase, [c.elements, c.elements_named, c.elements_other_subject, ...
    c.elements_other_type], [1 1 0 1], 'the census');
% every row of another type is the same case
[carried, notes] = did2.unittest.helpers.carryNote(typedRowsBatch({'rat_own@lab', 'display'}));
verifyTrue(testCase, carried, notes);
end

function testAnElementWhoseRowsStateItsTypeConverts(testCase)
% the control: every row states the element's own type (whitespace aside),
% so it converts
batch = typedRowsBatch({'rat_own@lab', 'stimulator'; 'rat_own@lab', ' stimulator '});
[carried, notes, out] = did2.unittest.helpers.carryNote(batch);
verifyFalse(testCase, carried, notes);
verifyFalse(testCase, contains(notes, 'carry-170'), notes);
verifyNotEmpty(testCase, firstOfClassJ(out.migrated, 'device'), 'the stimulator must convert');
verifyEmpty(testCase, did2.convert.probemapSubjects('othertypes', 'el_1'));
c = did2.convert.probemapSubjects('census');
verifyEqual(testCase, [c.elements, c.elements_named, c.elements_other_subject, ...
    c.elements_other_type], [1 1 0 0], 'the census');
end

function testAnElementWhoseRowsNameAnotherSubjectStillCarries(testCase)
% the control: a row naming another subject, of the element's own type, is
% still carried under carry-170 for its subject, not for its type
batch = typedRowsBatch({'rat_own@lab', 'stimulator'; 'rat_other@lab', 'stimulator'});
[carried, notes] = did2.unittest.helpers.carryNote(batch);
verifyTrue(testCase, carried, notes);
verifyTrue(testCase, contains(notes, ['[carry-170] malformed: its epochprobemap rows ' ...
    'name a subject other than its own (rat_other@lab)']), notes);
verifyFalse(testCase, contains(notes, 'name a type other than its own'), notes);
end

function s = fitSymbolT(x)
% a tuning fit coefficient's or constraint's symbol: its `symbol` once the
% schema declares it ([fit symbols need term nodes], Decided by Jess Haley,
% 2026-12-03, did-schema did_v2_go_forward_class_audit.md: `variable` is then
% the symbol's registered term), else its variable's name (the symbol as a
% label, [tuning fit coefficients named by symbol])
if isfield(x, 'symbol') && ~isempty(x.symbol)
    s = char(x.symbol);
else
    s = char(x.variable.name);
end
end
