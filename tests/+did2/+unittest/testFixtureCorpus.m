function tests = testFixtureCorpus
%TESTFIXTURECORPUS Fast validating fixture corpus -- the edit-loop counterpart to
%   the ~2-hour full corpus test (did2.unittest.testCorpus*). It runs a SMALL set
%   of self-contained v1 fixtures through the FULL V_eta migration pipeline WITH
%   schema validation ON (Validate=true), then asserts the two corpus gates:
%   0 quarantine and 0 orphan depends_on edges. It catches the errors the full
%   corpus catches -- wrong shapes, reviving a dead class, dangling references --
%   in seconds instead of hours.
%
%   Requires the assembled V_eta schema on DID_SCHEMA_PATH (the CI workflow
%   test-fixtures.yml assembles it by copying did-schema V_eta stable+draft, same
%   as the full corpus workflow). Skips validation gracefully if absent.
%
%   Fixtures are SELF-CONTAINED (every referenced id is minted in the same batch),
%   so a clean run is 0 orphans by construction. Add a fixture per migrator here as
%   coverage grows -- keep them self-contained (include any subject/element a doc
%   references, or use a no-dependency variant).
%
%   STATUS of the 2026-08-11 GATE 3 edit (the ontology_label document_id
%   assertion + the `edgeOf` helper): WRITTEN WITHOUT MATLAB -- there is neither
%   MATLAB nor Octave in the environment it was authored in, and it has NOT been
%   executed. It asserts a property the two gates above are structurally unable
%   to see; see the comment at the assertion. CI is the gate.
%
%   STATUS of the 2026-08-11 generic_file edit (`genericFileBatch`, the
%   `did2.convert.foldGenericFiles` call and GATE 4): WRITTEN WITHOUT MATLAB
%   OR OCTAVE -- `command -v matlab octave octave-cli` returns nothing in the
%   environment it was authored in, so it has NOT been executed. UNLIKE the
%   session-anchor note above, this fixture DOES exercise the fold's happy
%   path: it mints the sibling ontologyLabel the pass needs, so GATE 4 is a
%   real test of the fold and not only of the refusal arm. What it still does
%   NOT prove is anything about real Babu data -- all six corpora hold ZERO
%   `generic_file` documents (run 31327383671), so this fixture is currently
%   the ONLY thing anywhere that runs this code.
%
%   Run with:  results = runtests('did2.unittest.testFixtureCorpus');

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

function fixtures = v1Fixtures()
% A self-contained set of representative v1 documents -- one (or a small batch)
% per migrator, so a change to any covered migrator is caught by this fast gate
% instead of only the ~2h corpus. SELF-CONTAINED: every id a doc depends_on is
% minted in the same batch. ON did-schema #88 THAT INCLUDES THE SESSION:
% base.session_id becomes a required `session_id` EDGE to the session entity
% (V_eta_relation_inheritance_plan.md), so the batch carries one v1 `session`
% document per session id the fixtures use (sessionFixture); before #88 it was a
% plain field and no session document was needed. Shapes are lifted from the
% migrator unit tests (did2.unittest.testMigratorsJ), which are known-good migrator
% INPUTS -- but those run Validate=false, so this corpus is the first to put them
% through full V_eta schema validation + the 0-quarantine / 0-orphan gates.
fixtures = [ ...
    { sessionFixture('sess_09'), sessionFixture('sess_10') }, ...
    { subjectGroupDoc(), metadataEditorDoc() }, ...
    manipulationBatch(), ...
    observationBatch(), ...
    zooBatch(), ...
    gapBatch(), ...
    genericFileBatch(), ...
    ];
end

% ----- batch 6: the generic_file fold (TEAM DECISION 2026-08-11) -----------
% Written 2026-08-11, NEVER EXECUTED (no MATLAB in this container).
%
% THREE documents on purpose, because the pass has three outcomes and a
% fixture that only exercises the happy one cannot tell "folded" from "did
% nothing":
%
%   om_gf_01  HAS a sibling ontologyLabel and states its dates -> REFUSED
%             (refused_unplaced_dates): the fold has no place for the dates,
%             so since [generic stage is lossless] (Jess Haley, 2026-10-25)
%             it is carried whole as v1. This is the writer's shape.
%   om_gf_03  HAS a sibling ontologyLabel and NO dates -> FOLDS to
%             term_observation (base.id om_gf_03, PRESERVED) + a fresh
%             opaque_body.
%   om_gf_02  has NO label -> REFUSED, and must still validate as a
%             `generic_file` tombstone. This arm is the one that matters for
%             the 0-quarantine gate: it is why the class is not phase-8
%             deleted, and deleting it would turn every refusal into the
%             epochfiles_ingested regression.
%
% Field spellings and values are the WRITER'S, +setup/+conv/+babu/import.m
% :526-537 (plasmid), as v1 writes them: pass 1 hands a generic_file on
% unchanged ([ensemble and generic_file checked as v1], Jess Haley,
% 2026-11-01), and a rename-pass spelling (format_ontology, ...) is outside
% NDI's template, so it would be carried malformed (carry-100). The datenums
% are real-shaped doubles, so `refused_unplaced_dates` counts om_gf_01.
function batch = genericFileBatch()
sub = subjDoc('om_gf_subj', 'plasmidHostStrain');

gf1 = struct();
gf1.document_class = struct('class_name', 'generic_file', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
gf1.depends_on = struct('name', {'document_id'}, 'value', {'om_gf_subj'});
gf1.base = struct('id', 'om_gf_01', 'session_id', 'sess_09', ...
    'name', 'plasmid', 'datestamp', '2024-06-01T12:00:00.000Z');
gf1.generic_file = struct('filename', 'plasmids/pXY-12.gb', ...
    'formatOntology', 'EMPTY:0000253', ...
    'checksum', 'd41d8cd98f00b204e9800998ecf8427e', ...
    'dateCreated', 739000.5, 'dateUpdated', 739001.5);
gf1.files = struct('file_list', {{'generic_file.ext'}});

% The sibling label. This is the whole point of the batch pass: `variable`
% lives HERE, not on the file, so no single-document migrator could reach it.
% In NDI's own spelling, `ontologyLabel` (see ontologyLabelV1).
ol2 = ontologyLabelV1('om_gf_lbl', 'om_gf_01', 'EDAM:data_1286');

gf2 = struct();
gf2.document_class = struct('class_name', 'generic_file', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
gf2.depends_on = struct('name', {'document_id'}, 'value', {'om_gf_subj'});
gf2.base = struct('id', 'om_gf_02', 'session_id', 'sess_09', ...
    'name', 'unlabelled', 'datestamp', '2024-06-01T12:00:00.000Z');
gf2.generic_file = struct('filename', 'misc/notes.txt', ...
    'formatOntology', '', 'checksum', '', ...
    'dateCreated', 739002.5, 'dateUpdated', 739002.5);

% om_gf_03: om_gf_01 without its dates, with its own label, so the fold's happy
% path is still driven under validation.
gf3 = gf1;
gf3.base.id = 'om_gf_03';
gf3.generic_file = rmfield(gf3.generic_file, {'dateCreated', 'dateUpdated'});
ol3 = ontologyLabelV1('om_gf_lbl3', 'om_gf_03', 'EDAM:data_1286');

batch = { sub, gf1, ol2, gf2, gf3, ol3 };
end

% ----- batch 4: the new-on-main NDI app outputs (ex-ledger gaps). kilosort_clusters
% and kiasort_clusters now DECOMPOSE (D-C, #9): each Kilosort/Kiasort run ->
% count_observation (id-preserved handle) + opaque_body (the external sorter output
% directory) + session anchor. ensemble stays PASSTHROUGH -- NOT "pending its grain
% decision", which was signed off on 2026-08-06 (TEAM-SIGN-OFF [ensemble],
% DID-schema V_eta_ensemble_plan.md), but because the signed model puts `member_of` and
% the derived cache in the NDI SECOND PASS, and deferred task 5 says the map document
% "stays a green passthrough -- do NOT phase-8-delete early" until the
% verify-before-delete gate (0 stranded per-neuron trains) has run on a real corpus.
% Each rides on a minted recording subject;
% element_epoch_id is left empty. Confirms both the decompositions and the passthrough
% validate (0 quarantine / 0 orphan).
function batch = gapBatch()
batch = [ fx_ensemble(), fx_kilosort_clusters(), fx_kiasort_clusters() ];
end

function batch = fx_kilosort_clusters()
sub = subjDoc('ks_sub', 'recSubKS');
d = struct();
d.document_class = struct('class_name','kilosort_clusters','class_version','1.0.0', ...
    'superclasses', [ struct('class_name','base','class_version','1.0.0'), ...
                      struct('class_name','app','class_version','1.0.0') ]);
d.depends_on = struct('name','element_id','value','ks_sub');
d.base = struct('id','ks_01','session_id','sess_09','name','ks','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.app.kilosort','version','1.0');
d.kilosort_clusters = struct('kilosort_directory','ks_out', ...
    'curated_output_MD5_checksum','d41d8cd98f00b204e9800998ecf8427e');
batch = { sub, d };
end

function batch = fx_kiasort_clusters()
sub = subjDoc('ka_sub', 'recSubKA');
d = struct();
d.document_class = struct('class_name','kiasort_clusters','class_version','1.0.0', ...
    'superclasses', [ struct('class_name','base','class_version','1.0.0'), ...
                      struct('class_name','app','class_version','1.0.0') ]);
d.depends_on = struct('name','element_id','value','ka_sub');
d.base = struct('id','ka_01','session_id','sess_09','name','ka','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.app.kiasort','version','1.0');
d.kiasort_clusters = struct('kiasort_directory','ka_out', ...
    'curated_output_MD5_checksum','d41d8cd98f00b204e9800998ecf8427e');
batch = { sub, d };
end

% #29 ensemble. THE ROSTER AND THE FILE ARE PART OF THE FIXTURE, and they were not
% before -- the old fixture carried element_id + element_epoch_id and no files block,
% which is the TEMPLATE's shape, not a real document's. NDI's writer
% (+ndi/+element/ensemble.m:272-277 on origin/main) writes:
%
%     mapdoc = mapdoc.set_dependency_value('element_id', obj.id());
%     mapdoc = mapdoc.set_dependency_value('element_epoch_id', epochdoc.id());
%     for i = 1:numel(neuron_ids)
%         mapdoc = mapdoc.add_dependency_value_n('neuron_id', neuron_ids{i});
%     end
%     mapdoc = mapdoc.add_file('neuron_names.txt', names_tempfile);
%
% so a REAL map document carries `neuron_id_1..n` (the per-epoch roster, in column
% order) and one attached file. `neuron_id` is declared in NDI's SCHEMA and written by
% the WRITER but is ABSENT FROM THE TEMPLATE, which is why a fixture built from the
% template alone -- this one -- exercised neither. Same shape as the `image_stack`
% fixtures that were all built without a `files` block and so missed a file defect that
% four green MATLAB tests also missed.
%
% The neurons are minted here (self-contained rule) so the roster edges resolve and the
% 0-orphan gate means something. ensemble stays PASSTHROUGH -- the signed model's
% `member_of` edges are the NDI second pass's (ndi.migrate.internal.ensembleMembership),
% NOT pass 1's, so nothing here mints one.
%
% NOT RUN: this container has no MATLAB.
function batch = fx_ensemble()
sub = subjDoc('en_sub', 'recSubEN');
n1  = subjDoc('en_neuron_1', 'neuronEN1');
n2  = subjDoc('en_neuron_2', 'neuronEN2');
d = struct();
d.document_class = struct('class_name','ensemble','class_version','1.0.0', ...
    'superclasses', [ struct('class_name','base','class_version','1.0.0'), ...
                      struct('class_name','epochid','class_version','1.0.0'), ...
                      struct('class_name','app','class_version','1.0.0') ]);
d.depends_on = [ struct('name','element_id','value','en_sub'), ...
                 struct('name','element_epoch_id','value',''), ...
                 struct('name','neuron_id_1','value','en_neuron_1'), ...
                 struct('name','neuron_id_2','value','en_neuron_2') ];
d.base = struct('id','en_01','session_id','sess_09','name','ens','datestamp','2024-06-01T12:00:00.000Z');
d.epochid = struct('epochid','t00001');
d.app = struct('name','ndi.app.ensemble','version','1.0');
d.ensemble = struct('ensemble_name','ens1','value_type','rate', ...
    'value_description','firing rate','num_neurons',2,'clocktype','dev_local_time');
% NDI's OWN file name, verbatim: pass 1 hands an ensemble on unchanged, as v1
% ([ensemble and generic_file checked as v1]).
d.files = struct('file_list', {{'neuron_names.txt'}});
batch = { sub, n1, n2, d };
end

% ----- batch 3: the observation/analysis/entity/rename zoo. Shapes harvested
% verbatim from did2.unittest.testMigratorsJ (spot-checked against the source),
% each wrapped self-contained (a subjDoc minted for every depends_on id). Covers
% the spike/waveform body-backed folds, the inline quantity observations, the
% tuning decompositions, the dataset entities, and the in-place renames.
% fx_pyraview IS NOT IN THE ZOO on did-schema #88: every real pyraview names an
% epoch (its template carries `epochid`), and #88 anchors it to the EPOCH
% ENTITY epochMint mints, which needs a session document this corpus
% deliberately lacks (see the header). The pyraview DEFERS and would stay in the
% quarantine here by design; testMigratorsJMeasurementFilter covers its fold.
% (Since [pyraview carried until a dataset has its recording], Jess Haley,
% 2026-12-04, a pyraview is carried whole as v1, carry-198, and never defers;
% the fold runs only with DID_CONVERT_PYRAVIEW on, [pyraview conversion kept
% behind a switch], 2026-12-07. testRawV1RoundTripPyraview covers the carry.)
function batch = zooBatch()
batch = [ ...
    fx_spikewaves(), fx_spike_clusters(), fx_jrclust_clusters(), ...
    fx_binnedspikeratevm(), fx_neuron_extracellular(), ...
    fx_vmspikefit(), fx_vmspikesummary(), fx_vmspikefilteringparameters(), ...
    fx_vmneuralresponseresiduals(), ...
    fx_fitcurve(), fx_simple_calc(), fx_contrast_tuning(), ...
    fx_orientation_direction_tuning(), fx_oridirtuning_calc(), ...
    fx_contrast_sensitivity_calc(), fx_speed_tuning(), ...
    fx_tuningcurve_calc(), fx_stimulus_tuningcurve_raw(), ...
    fx_spatial_frequency_tuning(), fx_probe_geometry(), fx_position_metadata(), ...
    fx_distance_metadata(), fx_electrode_offset_voltage(), fx_site2channelmap(), ...
    fx_spike_interface_sorting_outputs(), fx_dataset_remote(), ...
    fx_dataset_session_info(), fx_session_in_a_dataset(), fx_element_epoch(), ...
    fx_ontology_image(), fx_ontology_image_ndi(), fx_image(), ...
    fx_spike_extraction_parameters_modification(), ...
    fx_openminds_element(), fx_openminds_stimulus(), fx_openminds() ];
end

% ----- batch 2: term_manipulation+relation, body-backed sampled_body,
% term_assertion. Each rides on its own minted subject(s). Covers:
% treatment_transfer->carried whole as v1 ([treatment transfer stays v1], Jess
% Haley, 2026-10-27),
% virus_injection->dose_manipulation (+ site), ontology_label->deferred
% passthrough (its document_id edge points at the image_stack below, whose id
% the image_stack fold preserves, so the link still resolves after migration),
% image_stack->image_observation + sampled_body, openminds_subject->term_assertion.
function batch = observationBatch()
recipient = subjDoc('om_rec_1', 'recipientR');
donor     = subjDoc('om_don_1', 'donorD');
animalV   = subjDoc('om_animal_v', 'animalV');
elemO     = subjDoc('om_elem_o', 'elementO');
animalI   = subjDoc('om_animal_i', 'animalI');
animalOm  = subjDoc('om_animal_s', 'animalS');

tt = struct();
tt.document_class = struct('class_name', 'treatment_transfer', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
tt.depends_on = [ ...
    struct('name', 'recipient_id', 'document_id', 'om_rec_1'), ...
    struct('name', 'donor_id',     'document_id', 'om_don_1')];
tt.base = struct('id', 'om_tt_01', 'session_id', 'sess_09', ...
    'name', 'graft', 'datestamp', '2024-06-01T12:00:00.000Z');
tt.treatment_transfer = struct('entity_ontologyNode', 'UBERON:0005291', ...
    'entity_name', 'embryonic tissue', 'method_name', 'transplantation');

vi = struct();
vi.document_class = struct('class_name', 'virus_injection', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
vi.depends_on = struct('name', {'subject_id'}, 'value', {'om_animal_v'});
vi.base = struct('id', 'om_vi_01', 'session_id', 'sess_09', ...
    'name', 'vi', 'datestamp', '2024-06-01T12:00:00.000Z');
vi.virus_injection = struct('virus_OntologyName', 'addgene:26973', ...
    'virus_name', 'pAAV-hSyn-hChR2(H134R)-EYFP', 'dilution', 1000, ...
    'virusLocation_OntologyName', 'uberon:0002436', 'virusLocation_name', 'V1');

% ontologyLabel, built from the NDI template: ONE property field
% (ontologyNode) and ONE dependency, document_id, pointing at the document being
% labelled -- here the image_stack below. The previous fixture used
% ontology_name/label_id/label and an element_id edge, none of which exist.
% Deferred passthrough: reaching the subject means following document_id
% through the migrated-id graph, which is the second pass's job.
ol = ontologyLabelV1('om_ol_01', 'om_is_01', 'uberon:3373');

is = struct();
is.document_class = struct('class_name', 'imageStack', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
is.depends_on = struct('name', {'subject_id'}, 'value', {'om_animal_i'});
is.base = struct('id', 'om_is_01', 'session_id', 'sess_09', ...
    'name', 'stack', 'datestamp', '2024-06-01T12:00:00.000Z');
is.imageStack = struct('formatOntology', 'EDAM:format_3591', ...
    'label', 'a two-photon stack');
is.imageStack_parameters = struct('data_type', 'uint16', ...
    'dimension_order', 'YXCZT', 'dimension_size', [512 512 1 1 10], ...
    'dimension_scale', [0.5 0.5 1 1 1], 'clocktype', 'dev_local_time', 'timestamp', 0);

om = struct();
om.document_class = struct('class_name', 'openminds_subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
om.depends_on = struct('name', {'subject_id'}, 'value', {'om_animal_s'});
om.base = struct('id', 'om_om_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
om.openminds = struct('openminds_type', 'https://openminds.om-i.org/types/Species', ...
    'matlab_type', 'openminds.controlledterms.Species', ...
    'fields', struct('name', 'Caenorhabditis elegans', ...
        'preferredOntologyIdentifier', 'NCBITaxon:6239', 'synonym', 'C. elegans'));

batch = { recipient, donor, animalV, elemO, animalI, animalOm, tt, vi, ol, is, om };
end

% ----- an NDI ontologyLabel, in NDI's spelling ------------------------------
% MOVED 2026-10-30 from snake-spelled `ontology_label` fixtures, which no NDI
% writer emits (NDI writes `ontologyLabel`: +setup/+conv/+haley/doImport.m,
% +setup/+conv/+babu/import.m) and which validated against did-schema's
% `ontology_label` V_eta tombstone. [one folder, final classes only] (Jess
% Haley, 2026-10-29, did-schema V_eta_go_forward_class_audit.md) deletes that
% file. NDI's spelling is read raw (did2.convert.rawV1Classes) and passes
% through under its v1 class name, for which V_eta has no schema with or
% without the file: v1_to_v2 counts it (passthrough_unvalidated_no_schema)
% instead of quarantining it, and foldGenericFiles finds it under either name
% (did2.convert.isOntologyLabelClass). Built from the NDI template
% (tests/+did2/fixtures/ndi_templates/ontologyLabel.json) as
% testRawV1RoundTripImage's haleyLabel is.
function v1 = ontologyLabelV1(id, targetId, node)
v1 = did2.unittest.helpers.ndiDocument('ontologyLabel', 'Id', id, ...
    'SessionId', 'sess_09', 'Name', 'ol', 'Datestamp', '2024-06-01T12:00:00.000Z');
v1 = did2.unittest.helpers.setDependency(v1, 'document_id', targetId);
v1.ontologyLabel = struct('ontologyNode', node);
end

% ----- shared minimal v1 subject (the in-batch anchor for observations) -----
function s = subjDoc(id, name)
s = struct();
s.document_class = struct('class_name', 'subject', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
s.depends_on = struct('name', {}, 'value', {});
s.base = struct('id', id, 'session_id', 'sess_09', ...
    'name', 'subject', 'datestamp', '2024-06-01T12:00:00.000Z');
s.subject = struct('local_identifier', name, 'description', '');
end

% ----- manipulation / observation proof batch (one shared animal + probe) -----
% Covers: treatment carried as v1 (a temperature read from label words,
% [one correct reading]), treatment_drug->dose_manipulation
% (+ site term_observation), probe_location->term_observation, element->subject
% (+ observes relation) -- exercising the manipulation leaf, dose, term_observation,
% session anchor, derived subject, and directed_relation patterns. Every doc rides
% on subjDoc('animal_1') or subjDoc('probe_1'), both minted here.
function batch = manipulationBatch()
animal = subjDoc('animal_1', 'animalA');
probe  = subjDoc('probe_1', 'probeA');

trt = struct();
trt.document_class = struct('class_name', 'treatment', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
trt.depends_on = struct('name', {'subject_id'}, 'value', {'animal_1'});
trt.base = struct('id', 'trt_01', 'session_id', 'sess_09', ...
    'name', 'trt', 'datestamp', '2024-06-01T12:00:00.000Z');
trt.treatment = struct('ontology_name', '', 'name', 'cold exposure', 'numeric_value', 4.0);

drug = struct();
drug.document_class = struct('class_name', 'treatment_drug', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
drug.depends_on = struct('name', {'subject_id'}, 'value', {'animal_1'});
drug.base = struct('id', 'drug_01', 'session_id', 'sess_09', ...
    'name', 'td', 'datestamp', '2024-06-01T12:00:00.000Z');
drug.treatment_drug = struct('mixture_table', 'CHEBI:5613,haloperidol,5', ...
    'location_ontologyNode', 'uberon:0002436', 'location_name', 'primary visual cortex');

ploc = struct();
ploc.document_class = struct('class_name', 'probe_location', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
ploc.depends_on = struct('name', {'probe_id'}, 'value', {'probe_1'});
ploc.base = struct('id', 'ploc_01', 'session_id', 'sess_09', ...
    'name', 'pl', 'datestamp', '2024-06-01T12:00:00.000Z');
ploc.probe_location = struct('ontology_name', 'uberon:0002436', 'name', 'primary visual cortex');

elem = struct();
elem.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
elem.depends_on = struct('name', {'subject_id'}, 'value', {'animal_1'});
elem.base = struct('id', 'elem_01', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
% [element class not rebuilt is carried] (Jess Haley, 2026-12-11): class
% ndi.probe.timeseries does not rebuild for an n-trode and would now be
% carried; the fixture takes the class NDI writes for it (probetype2object.json)
elem.element = struct('ndi_element_class', 'ndi.probe.timeseries.mfdaq', 'name', 'probeA', ...
    'reference', '1', 'type', 'n-trode', 'direct', 1);

batch = { animal, probe, trt, drug, ploc, elem };
end

function testFixturesMigrateCleanUnderValidation(testCase)
if isempty(getenv('DID_SCHEMA_PATH'))
    assumeFail(testCase, ...
        'DID_SCHEMA_PATH not set; run under test-fixtures.yml (assembled V_eta schema).');
end

bodies = v1Fixtures();

% the full V_eta corpus pipeline, validation ON (fixturePipeline)
result = fixturePipeline(bodies, true);

% GATE 1: nothing quarantined. Each one is NAMED first (class, error id,
% message), so a red gate is readable from the log rather than as a count.
for q = 1:numel(result.quarantine)
    e = result.quarantine(q);
    fprintf('QUARANTINED %s [%s]: %s\n', e.class_name, e.identifier, e.reason);
end
verifyEmpty(testCase, result.quarantine, ...
    'fixture(s) quarantined under schema validation');
verifyNotEmpty(testCase, result.migrated);

% GATE 2: no dangling references (self-contained fixtures -> 0 by construction)
refRep = did2.validate.references(result.migrated);
for o = 1:min(numel(refRep.orphans), 20)
    fprintf('ORPHAN %s\n', jsonencode(refRep.orphans(o)));
end
verifyEqual(testCase, refRep.orphan_count, 0, ...
    sprintf('%d orphan depends_on edge(s) of %d examined', ...
        refRep.orphan_count, refRep.edges_examined));

% GATE 3, targeted: a SOURCE edge that survived. NEITHER gate above can see a
% DROPPED edge -- quarantine only fires on what a schema forbids, and the orphan
% checker only examines edges that are still there, so deleting one takes
% orphan_count DOWN. `ontology_label.document_id` is the label's only referent
% (10 of 10 NDI writer sites set it and nothing else: +setup/+conv/+haley/
% doImport.m 445/470/486/505/799/816/832, +setup/+conv/+babu/import.m
% 487/534/583), and it is invisible to did2.validate.silentLoss as well, because
% the V_eta tombstone declares it `mustBeNonEmpty: false` and silentLoss counts
% only required edges. This assertion is the only thing watching it under
% validation.
verifyEqual(testCase, edgeOf(result.migrated, 'om_ol_01', 'document_id'), ...
    'om_is_01', ...
    'ontologyLabel lost its document_id edge -- the label now says nothing');

% GATE 4: the generic_file fold (TEAM DECISION 2026-08-11). DENOMINATOR FIRST
% and unconditionally, so a pass that read nothing cannot read as a clean one.
rep = result.generic_file_fold;
fprintf(['\n--- generic_file fold: %d inspected, %d generic_file(s), ' ...
         '%d label(s) of which %d point at a file ---\n'], ...
    rep.documents_inspected, rep.generic_files_seen, ...
    rep.ontology_labels_seen, rep.labels_pointing_at_a_file);
fprintf(['  folded %d   refused %d (no label %d / ambiguous %d / node empty ' ...
         '%d / no document_id %d / referent absent %d / unplaced dates %d)   ' ...
         'quarantined %d\n'], ...
    rep.files_folded, rep.refused_total, rep.refused_no_label, ...
    rep.refused_ambiguous_label, rep.refused_label_node_empty, ...
    rep.refused_no_document_id, rep.refused_referent_not_in_batch, ...
    rep.refused_unplaced_dates, rep.fold_quarantined);
verifyTrue(testCase, rep.ran, 'the generic_file fold did not run');
verifyEqual(testCase, rep.generic_files_seen, 3);
verifyEqual(testCase, rep.files_folded, 1);
verifyEqual(testCase, rep.refused_no_label, 1);
% INVERTED 2026-10-25: this used to assert `date_fields_dropped` 1 (om_gf_01
% folded and lost its dates). [generic stage is lossless] (Jess Haley): a file
% whose dates the fold cannot place is refused and carried whole as v1.
verifyEqual(testCase, rep.refused_unplaced_dates, 1);
verifyEqual(testCase, rep.refused_total, 2);
verifyEqual(testCase, rep.fold_quarantined, 0);
verifyEqual(testCase, classOf(result.migrated, 'om_gf_01'), 'generic_file', ...
    'a generic_file whose dates cannot be placed was folded anyway');
verifyEqual(testCase, result.migrated{strcmp(cellfun(@(d) char(did2.document.idOf(d)), ...
    result.migrated, 'UniformOutput', false), 'om_gf_01')}.get('generic_file.dateCreated'), ...
    739000.5, 'the carried file keeps its dates');

% THE ID IS PRESERVED and the class changed under it.
verifyEqual(testCase, classOf(result.migrated, 'om_gf_03'), 'observation+term', ...
    ['the folded generic_file did not keep its id -- a changed id is the ' ...
     'dissolution that produced 11,448 orphans in Soph']);
verifyEqual(testCase, edgeOf(result.migrated, 'om_gf_03', 'entity_id'), ...
    'om_gf_subj', 'the statement lost the subject the file belonged to');

% THE REFUSED ONE IS UNTOUCHED AND STILL VALIDATES. This is the assertion that
% justifies keeping the `generic_file` tombstone in the built set.
verifyEqual(testCase, classOf(result.migrated, 'om_gf_02'), 'generic_file', ...
    'a refused generic_file was folded anyway');

% THE LABEL IS NOT CONSUMED. Same class, same edge, same target -- and the
% target still resolves precisely because the statement kept the source id.
verifyEqual(testCase, classOf(result.migrated, 'om_gf_lbl'), 'ontologyLabel', ...
    'the sibling label was consumed; it must pass through untouched');
verifyEqual(testCase, edgeOf(result.migrated, 'om_gf_lbl', 'document_id'), ...
    'om_gf_01', 'the label''s only join stopped resolving');
verifyEqual(testCase, classOf(result.migrated, 'om_gf_lbl3'), 'ontologyLabel');
verifyEqual(testCase, edgeOf(result.migrated, 'om_gf_lbl3', 'document_id'), ...
    'om_gf_03', 'the label''s only join stopped resolving after the fold');
verifyEqual(testCase, rep.labels_deleted, 0);
verifyEqual(testCase, rep.labels_modified, 0);

% THE BYTES AND THE HASH LANDED. Exactly one opaque_body, pointing back at the
% statement, carrying the MD5 in the field added for this fold.
bodyIdx = [];
for k = 1:numel(result.migrated)
    if strcmp(result.migrated{k}.className(), 'opaque_body') ...
            && strcmp(char(edgeOfDoc(result.migrated{k}, 'owner_id')), 'om_gf_03')   % `statement` before did-schema #88
        bodyIdx(end+1) = k; %#ok<AGROW>
    end
end
verifyNumElements(testCase, bodyIdx, 1, ...
    'expected exactly one opaque_body hanging off the folded statement');
if isscalar(bodyIdx)
    ob = result.migrated{bodyIdx};
    verifyEqual(testCase, char(ob.get('content_hash')), ...
        'd41d8cd98f00b204e9800998ecf8427e', ...
        'the MD5 was dropped -- the field opaque_body gained exists for it');
    % format is an ontology TERM since lightsheet point 4 (the CURIE is its
    % node); on v_eta-pre73, which test-fixtures.yml pinned until the
    % 2026-10-21 migrator port, it is the CURIE
    % string (did2.build.formatTerm follows the loaded schema).
    fmt = ob.get('format');
    if isstruct(fmt); fmt = fmt.node; end
    verifyEqual(testCase, char(fmt), 'EMPTY:0000253');
    verifyEqual(testCase, char(ob.get(did2.unittest.helpers.renamedPath('data_body', 'filename'))), ...
        'plasmids/pXY-12.gb');
end

% GATE 5: the free-text fits are carried until a table maps their fit type.
% Decided by Jess Haley, 2026-12-04 [free-text fits by a table per fit] and
% 2026-12-05 [fitcurve carried until its table] (did-schema
% did_v2_go_forward_class_audit.md, did-schema #478): fx_fitcurve (fc_01) and
% fx_vmspikefit (vf_01) each name a subject, so each is carried whole as v1,
% id kept, stamped did_v1, and counted under carry-199 / carry-200
% (`needs_mapping`), not converted and not quarantined (GATE 1).
fits = {'fc_01', 'fitcurve', 'carry-199'; 'vf_01', 'vmspikefit', 'carry-200'};
notes = result.summary.migration_notes;
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'no carry was noted');
for k = 1:size(fits, 1)
    [fid, fcls, frow] = fits{k, :};
    verifyEqual(testCase, classOf(result.migrated, fid), fcls, ...
        sprintf('%s: not carried as its v1 class', fid));
    at = find(strcmp(cellfun(@(d) char(did2.document.idOf(d)), result.migrated, ...
        'UniformOutput', false), fid));
    verifyNumElements(testCase, at, 1, sprintf('%s: one document, its id kept', fid));
    if isscalar(at)
        verifyEqual(testCase, char(result.migrated{at}.get('document_class.schema_version')), ...
            'did_v1', sprintf('%s: not stamped did_v1', fid));
    end
    verifyTrue(testCase, any(strcmp(notes.carried_as_v1.register_rows, frow)), ...
        sprintf('%s: nothing counted under %s', fid, frow));
    j = find(strcmp(cellstr(notes.carried_as_v1.ids), fid), 1);
    verifyNotEmpty(testCase, j, sprintf('%s: no carried_as_v1 note', fid));
    if ~isempty(j)
        verifyTrue(testCase, startsWith(notes.carried_as_v1.details{j}, ...
            ['[' frow '] needs_mapping: ']), notes.carried_as_v1.details{j});
    end
end
end

function testTheFixturePipelineMintsTheSameIdsTwice(testCase)
% Practice (b) of [migration reliability practices] (Decided by Jess Haley,
% 2026-10-26, did-schema docs/plans/did_v2_go_forward_class_audit.md):
% "deterministic ids: a document the migration mints gets an id derived from
% its v1 source id and its role, so two runs on the same input are identical
% and can be diffed". The whole fixture pipeline (v1_to_v2 and every batch
% pass) runs twice on the same v1 fixtures, and the two runs' documents must
% hold the same ids. Every id that differs is printed with its class, so a red
% run names the writer that still mints at random.
%
% [ids from content when v1 states none] (Jess Haley, 2026-11-12): the
% fixtures also hold copies that state NO v1 id (idlessFixtures: a
% dataset_remote and a metadata_editor with no id and no session id, which
% jDatasetId reads, a jrclust_clusters and an image), whose ids are derived
% from their content; they must be the same in both runs too, and present.
if isempty(getenv('DID_SCHEMA_PATH'))
    assumeFail(testCase, ...
        'DID_SCHEMA_PATH not set; run under test-fixtures.yml (assembled V_eta schema).');
end
bodies = [v1Fixtures(), idlessFixtures()];
r1 = fixturePipeline(bodies, false);
r2 = fixturePipeline(bodies, false);
[ids1, cls1] = idsAndClasses(r1.migrated);
[ids2, ~] = idsAndClasses(r2.migrated);
fprintf('testTheFixturePipelineMintsTheSameIdsTwice: %d documents in run 1, %d in run 2\n', ...
    numel(ids1), numel(ids2));
verifyNotEmpty(testCase, ids1, 'the pipeline migrated nothing: no denominator');
verifyFalse(testCase, any(cellfun(@isempty, ids1)), 'a migrated document has no id');
base = fixturePipeline(v1Fixtures(), false);
fprintf('  %d documents without the id-less copies\n', numel(base.migrated));
verifyGreaterThanOrEqual(testCase, numel(ids1) - numel(base.migrated), ...
    numel(idlessFixtures()), 'DENOMINATOR: each id-less copy migrates to a document');
onlyFirst = setdiff(ids1, ids2);
for k = 1:min(numel(onlyFirst), 40)
    fprintf('  id of run 1 only: %s (%s)\n', onlyFirst{k}, ...
        cls1{find(strcmp(ids1, onlyFirst{k}), 1)});
end
verifyEmpty(testCase, onlyFirst, sprintf( ...
    '%d of %d ids differ between two runs on the same input', ...
    numel(onlyFirst), numel(ids1)));
verifyEqual(testCase, sort(ids1), sort(ids2));
end

function bodies = idlessFixtures()
%IDLESSFIXTURES Copies of four fixtures that state no v1 id ([ids from content
%   when v1 states none], Jess Haley, 2026-11-12). The dataset-level two also
%   state no session id, so jDatasetId has nothing to read but the content.
%   Each copy's content differs from its original (the id), so nothing here
%   is the same document as a fixture.
dr = fx_dataset_remote();
me = metadataEditorDoc();
jc = fx_jrclust_clusters();
im = fx_image();
bodies = {noId(dr{end}, true), noId(me, true), noId(jc{end}, false), ...
    noId(im{end}, false)};
end

function b = noId(b, alsoSession)
b.base.id = '';
if alsoSession
    b.base.session_id = '';
end
end

function [ids, classes] = idsAndClasses(migrated)
% the base.id (or a carried v1 document's legacy id) and class of each document
ids = cell(1, numel(migrated));
classes = cell(1, numel(migrated));
for k = 1:numel(migrated)
    d = migrated{k};
    if isa(d, 'did2.document'); d = d.toStruct(); end
    ids{k} = '';
    classes{k} = '';
    if isstruct(d) && ~isempty(did2.document.idOf(d))
        ids{k} = char(did2.document.idOf(d));
    elseif isstruct(d) && isfield(d, 'ndi_document') && isstruct(d.ndi_document) ...
            && isfield(d.ndi_document, 'id')
        ids{k} = char(d.ndi_document.id);
    end
    if isstruct(d) && isfield(d, 'document_class') && isfield(d.document_class, 'class_name')
        classes{k} = char(d.document_class.class_name);
    end
end
end

function testUnregisteredTermsTheMigrationWrites(testCase)
% REPORT ONLY. [early migration pieces fixed] (3) (Jess Haley, 2026-10-26,
% did-schema V_eta_go_forward_class_audit.md): the TermRegistry strict check is
% to stay ON during migration, an unregistered term becoming a carry with a
% register row or a registry row. v1_to_v2 and epochMint still turn it off.
% This measures what turning it on would refuse: every fixture body is
% migrated ALONE (so each term is attributed to its v1 class) with the check
% off and did2.build.unregisteredTerms collecting, then the whole batch goes
% through the batch passes the same way. Each line is
% 'UNREGISTERED-TERM <v1 class> | <field> | <node> | <name> | <reason>'.
% Denominator first: the bodies run. It asserts only that something was run.
if isempty(getenv('DID_SCHEMA_PATH'))
    assumeFail(testCase, ...
        'DID_SCHEMA_PATH not set; run under test-fixtures.yml (assembled V_eta schema).');
end
prevCollect = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevCollect));
bodies = v1Fixtures();
fprintf('\nUNREGISTERED-TERMS DENOMINATOR: %d fixture body(ies), each migrated alone\n', ...
    numel(bodies));
nLines = 0;
classesWithTerms = {};
for k = 1:numel(bodies)
    b = bodies{k};
    cn = '<unknown>';
    if isfield(b, 'document_class') && isfield(b.document_class, 'class_name')
        cn = char(b.document_class.class_name);
    end
    did2.build.unregisteredTerms('-reset');
    try
        did2.convert.v1_to_v2({b}, 'Validate', false, 'TargetVersion', 'did_v2');
    catch err
        fprintf('UNREGISTERED-TERMS %s: the run threw %s (not measured)\n', ...
            cn, err.identifier);
        continue;
    end
    rows = did2.build.unregisteredTerms();
    for r = 1:numel(rows)
        fprintf('UNREGISTERED-TERM %s | %s | %s | %s | %s (x%d)\n', cn, ...
            rows(r).field, rows(r).node, rows(r).name, rows(r).reason, rows(r).count);
        nLines = nLines + 1;
    end
    if ~isempty(rows); classesWithTerms{end+1} = cn; end %#ok<AGROW>
end
fprintf(['UNREGISTERED-TERMS per-document: %d term line(s); %d of %d body(ies) ' ...
    'write one (classes: %s)\n'], nLines, numel(classesWithTerms), numel(bodies), ...
    strjoin(unique(classesWithTerms), ', '));
% the batch passes, on the whole batch
did2.build.unregisteredTerms('-reset');
try
    result = did2.convert.v1_to_v2(bodies, 'Validate', false, 'TargetVersion', 'did_v2');
    did2.build.unregisteredTerms('-reset');
    result = did2.convert.resolveDeferredBaths(result, 'Validate', false, 'TargetVersion', 'did_v2');
    result = did2.convert.resolveRegionParts(result, 'Validate', false, 'TargetVersion', 'did_v2');
    result = did2.convert.resolveOpenmindsCitations(result, 'Validate', false, 'TargetVersion', 'did_v2');
    result = did2.convert.resolveDatasetEntities(result, 'Validate', false, 'TargetVersion', 'did_v2');
    result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
    did2.convert.resolveEpochProbemap(result, 'Validate', false, 'TargetVersion', 'did_v2');
    rows = did2.build.unregisteredTerms();
    for r = 1:numel(rows)
        fprintf('UNREGISTERED-TERM <batch pass> | %s | %s | %s | %s (x%d)\n', ...
            rows(r).field, rows(r).node, rows(r).name, rows(r).reason, rows(r).count);
    end
    fprintf('UNREGISTERED-TERMS batch passes: %d term line(s)\n', numel(rows));
catch err
    fprintf('UNREGISTERED-TERMS batch passes: threw %s: %s (not measured)\n', ...
        err.identifier, err.message);
end
verifyGreaterThan(testCase, numel(bodies), 0, 'the measurement ran on nothing');
end

function testACarriedCalculatorWithNoTombstoneIsCountedNotQuarantined(testCase)
% [generic stage is lossless] / [partly placed is carried as v1] (Jess Haley,
% 2026-10-25): a contrast_tuning that states a field the fold has no home for
% is carried whole as v1. UPDATED 2026-10-30: the fixture's recognised
% response_units spelling is placed now ([spelling is notation], Jess Haley,
% 2026-10-26), so a field outside the NDI template is added here to keep the
% carry this test is about ([tuning stray fields are malformed], carry-100). V_eta keeps no tombstone for that
% class, so it cannot validate as V_eta; it is a v1 document (stored as did_v1
% unvalidated, [passthrough stays v1: how]) and is COUNTED, not quarantined.
if isempty(getenv('DID_SCHEMA_PATH'))
    assumeFail(testCase, ...
        'DID_SCHEMA_PATH not set; run under test-fixtures.yml (assembled V_eta schema).');
end
batch = fx_contrast_tuning();
batch{3}.contrast_tuning.properties.unplaced_note = 'outside the template';
result = did2.convert.v1_to_v2(batch, 'Validate', true, ...
    'TargetVersion', 'did_v2');
verifyEmpty(testCase, result.quarantine, 'a carried v1 document was quarantined');
verifyGreaterThanOrEqual(testCase, result.summary.passthrough_unvalidated_no_schema_count, 1);
verifyTrue(testCase, isfield(result.summary.passthrough_unvalidated_no_schema_by_class, ...
    'contrast_tuning'));
end

function cn = classOf(migrated, docId)
%CLASSOF The class of the migrated document with base.id == DOCID; '' if absent.
cn = '';
for k = 1:numel(migrated)
    if strcmp(char(did2.document.idOf(migrated{k})), docId)
        cn = char(did2.unittest.helpers.classKey(migrated{k}));
        return;
    end
end
end

function v = edgeOfDoc(doc, edgeName)
%EDGEOFDOC One edge off an already-located document; '' if absent.
v = '';
try
    deps = doc.get('depends_on');
catch
    return;
end
for d = 1:numel(deps)
    if ~strcmp(deps(d).name, edgeName); continue; end
    if isfield(deps(d), 'document_id') && ~isempty(deps(d).document_id)
        v = deps(d).document_id;
    elseif isfield(deps(d), 'value')
        v = deps(d).value;
    end
    return;
end
end

function v = edgeOf(migrated, docId, edgeName)
% Read one edge off the migrated document with base.id == DOCID; '' if either
% the document or the edge is absent. Accepts BOTH edge spellings for the same
% reason depValue in testMigratorsJ does: universalRenames normalises v1's
% {name, value} to {name, document_id}, and +did2/+validate/references.m:176-179
% resolves them in this order.
v = '';
for k = 1:numel(migrated)
    if ~strcmp(char(did2.document.idOf(migrated{k})), docId); continue; end
    deps = migrated{k}.get('depends_on');
    for d = 1:numel(deps)
        if ~strcmp(deps(d).name, edgeName); continue; end
        if isfield(deps(d), 'document_id') && ~isempty(deps(d).document_id)
            v = deps(d).document_id;
        elseif isfield(deps(d), 'value')
            v = deps(d).value;
        end
        return;
    end
    return;
end
end

% ===================== fixtures (self-contained) =========================

function v1 = subjectGroupDoc()
% a group with NO members -> a bare subject (1 -> 1, no external references)
v1 = struct();
v1.document_class = struct('class_name', 'subject_group', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', 'grp_01', 'session_id', 'sess_09', ...
    'name', 'cohortA', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.subject_group = struct('group_name', 'cohortA', 'description', 'the treated cohort');
end

function v1 = metadataEditorDoc()
% the NDIMetaDataEditorApp metadata_structure -> dataset + person/org/funding/
% publication/web_resource entities + directed_relations. 1 -> N, ALL endpoints
% minted in-batch, so it is self-contained (no orphans).
v1 = struct();
v1.document_class = struct('class_name', 'metadata_editor', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', 'me_01', 'session_id', 'sess_10', ...
    'name', 'ds_meta', 'datestamp', '2024-06-01T12:00:00.000Z');
ms = struct();
ms.DatasetFullName = 'The Big Worm Dataset';
ms.DatasetShortName = 'BigWorm';
ms.VersionIdentifier = '1.0.0';
ms.Description = 'A dataset of worms.';
ms.License = 'CC-BY-4.0';
ms.ReleaseDate = '2024-01-15';
a1 = struct('givenName', 'Ada', 'familyName', 'Lovelace', ...
    'digitalIdentifier', struct('identifier', '0000-0001-2345-6789'), ...
    'contactInformation', struct('email', 'ada@example.org'), ...
    'affiliation', struct('memberOf', struct('fullName', 'Analytical Society')));
ms.Author = a1;
ms.Funding = struct('funder', 'NIH', 'awardTitle', 'BRAIN Initiative', ...
    'awardNumber', 'R01-12345');
ms.RelatedPublication = struct('Publication', 'On Worms', 'DOI', '10.1/worm');
ms.FullDocumentation = 'https://example.org/docs';
v1.metadata_editor = struct('metadata_structure', ms);
end

% ===================== batch 3 zoo fixtures (harvested) ==================

% ---- spikewaves (element_id + extraction_parameters_id) --------------------
% Built from the NDI template: ONE property field. The previous fixture added
% num_spikes/samples_per_spike/sample_rate, none of which exist -- both counts
% live in the spikewaves.vsw binary header. Deferred passthrough.
function batch = fx_spikewaves()
sub  = subjDoc('sw_sub', 'animalSW');
sep  = subjDoc('sw_sep', 'sepSW');
d = struct();
d.document_class = struct('class_name','spikewaves','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'epochid'; 'app'}, ...
                           'class_version', {'1.0.0'; '1.0.0'; '1.0.0'}));
d.depends_on = [ struct('name','element_id','value','sw_sub'), ...
                 struct('name','extraction_parameters_id','value','sw_sep') ];
d.base = struct('id','sw_01','session_id','sess_09','name','sw','datestamp','2024-06-01T12:00:00.000Z');
d.epochid = struct('epochid','t00001');
d.app = struct('name','ndi.app.spikeextractor','version','1.0');
d.spikewaves = struct('extraction_name','thresh_5sd');
d.files = struct('file_list', {{'spikewaves.vsw','spiketimes.bin'}});
batch = { sub, sep, d };
end

% ---- spike_clusters (4 dependencies) ---------------------------------------
% Built from the NDI template. The previous fixture used num_clusters/num_spikes
% -- neither exists; the spike count lives only inside spike_cluster.bin.
% Deferred passthrough.
function batch = fx_spike_clusters()
sub = subjDoc('sc_sub', 'animalSC');
sp  = subjDoc('sc_sp',  'sortparamsSC');
ep  = subjDoc('sc_ep',  'extractparamsSC');
sw  = subjDoc('sc_sw',  'spikewavesSC');
d = struct();
d.document_class = struct('class_name','spike_clusters','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'app'}, ...
                           'class_version', {'1.0.0'; '1.0.0'}));
d.depends_on = [ struct('name','sorting_parameters_id','value','sc_sp'), ...
                 struct('name','element_id','value','sc_sub'), ...
                 struct('name','extraction_parameters_id','value','sc_ep'), ...
                 struct('name','spikewaves_doc_id','value','sc_sw') ];
d.base = struct('id','sc_01','session_id','sess_09','name','sc','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.app.spikesorter','version','1.0');
d.spike_clusters = struct('epoch_info', struct('epoch_number',1), ...
    'clusterinfo', struct('number',{1,2},'quality',{'good','mua'}), ...
    'waveform_sample_times', [0;1;2]);
d.files = struct('file_list', {{'spike_cluster.bin'}});
batch = { sub, sp, ep, sw, d };
end

% ---- jrclust_clusters (superclasses base + app) ----------------------------
function batch = fx_jrclust_clusters()
sub = subjDoc('jc_sub', 'animalJC');
d = struct();
d.document_class = struct('class_name','jrclust_clusters','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'app'}, 'class_version', {'1.0.0'; '1.0.0'}));
d.depends_on = struct('name','element_id','value','jc_sub');
d.base = struct('id','jc_01','session_id','sess_09','name','jc','datestamp','2024-06-01T12:00:00.000Z');
d.jrclust_clusters = struct('res_mat_md5_checksum','d41d8cd98f00b204e9800998ecf8427e');
d.files = struct('file_list', {{'clusters.mat'}});
batch = { sub, d };
end

% ---- binnedspikeratevm -----------------------------------------------------
% Built from the NDI template. The previous fixture used bin_size/num_bins;
% the real bin width is parameters.binsize (nested, no underscore) and there is
% no bin count at all. Deferred passthrough -- the app has no writer anywhere,
% so the "string"-typed payload fields have no documented encoding and nothing
% says whether the values are rates or spikes-per-bin.
function batch = fx_binnedspikeratevm()
sub = subjDoc('br_sub', 'animalBR');
vfp = subjDoc('br_vfp', 'filterparamsBR');
d = struct();
d.document_class = struct('class_name','binnedspikeratevm','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'epochid'; 'app'}, ...
                           'class_version', {'1.0.0'; '1.0.0'; '1.0.0'}));
d.depends_on = [ struct('name','vmspikefilteringparameters_id','value','br_vfp'), ...
                 struct('name','element_id','value','br_sub') ];
d.base = struct('id','br_01','session_id','sess_09','name','br','datestamp','2024-06-01T12:00:00.000Z');
d.epochid = struct('epochid','t00001');
d.app = struct('name','ndi.app.vhlab_voltage2firingrate','version','1.0');
d.binnedspikeratevm = struct( ...
    'parameters', struct('binsize',0.030,'vm_baseline_correction',0, ...
        'vm_baseline_correct_time',0,'vm_baseline_correct_func','median', ...
        'number_of_points',0), ...
    'voltage_observations','', 'firingrate_observations','', ...
    'stimids','', 'timepoints','', 'exactbintime','');
batch = { sub, vfp, d };
end

% ---- pyraview (superclasses filter + base + epochid) -----------------------
function batch = fx_pyraview()
sub = subjDoc('pv_sub', 'animalPV');
d = struct();
d.document_class = struct('class_name','pyraview','class_version','1.0.0', ...
    'superclasses', [ struct('class_name','filter','class_version','1.0.0'), ...
                      struct('class_name','base','class_version','1.0.0'), ...
                      struct('class_name','epochid','class_version','1.0.0') ]);
d.depends_on = struct('name','element_id','value','pv_sub');
d.base = struct('id','pv_01','session_id','sess_09','name','pyr','datestamp','2024-06-01T12:00:00.000Z');
d.pyraview = struct('label','lfp','nativeRate',1000, ...
    'nativeStartTime',0,'channels',4,'dataType','int16', ...
    'decimationSamplingRates',[1000 500]);
d.files = struct('file_list', {{'level1.bin','level2.bin'}});
batch = { sub, d };
end

% ---- neuron_extracellular --------------------------------------------------
function batch = fx_neuron_extracellular()
sub = subjDoc('ne_sub', 'recSubNE');
d = struct();
d.document_class = struct('class_name','neuron_extracellular','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = struct('name','element_id','value','ne_sub');
d.base = struct('id','ne_01','session_id','sess_09','name','ne','datestamp','2024-06-01T12:00:00.000Z');
d.neuron_extracellular = struct('cluster_index',7,'quality_number',3,'number_of_channels',1);   % no waveform: the writers' 1
batch = { sub, d };
end

% ---- vmspikefit ------------------------------------------------------------
function batch = fx_vmspikefit()
sub = subjDoc('vf_sub', 'animalVF');
d = struct();
d.document_class = struct('class_name','vmspikefit','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = struct('name','element_id','value','vf_sub');
d.base = struct('id','vf_01','session_id','sess_09','name','vf','datestamp','2024-06-01T12:00:00.000Z');
% The NDI template's fields (fit_equation, fit_sse) and its epochid superclass,
% so the fixture is what a real document is (the old fit_function/r_squared
% never existed). It names a subject, so since 2026-12-05 it is carried whole
% as v1 under carry-200 ([free-text fits by a table per fit]); GATE 5 asserts it.
d.document_class.superclasses(end+1) = struct('class_name','epochid','class_version','1.0.0');
d.epochid = struct('epochid','t00001');
d.vmspikefit = struct('fit_equation','exp2','fit_sse',3.25);
batch = { sub, d };
end

% ---- vmspikesummary (element_id + spike_extraction_id) ---------------------
% Built from the NDI template: a mean spike WAVEFORM plus eight spike-shape
% medians, all arrays. The previous fixture carried mean_vm/mean_firing_rate/
% num_spikes/recording_duration, none of which exist. Deferred passthrough.
function batch = fx_vmspikesummary()
sub = subjDoc('vs_sub', 'animalVS');
se  = subjDoc('vs_se',  'extractionVS');
d = struct();
d.document_class = struct('class_name','vmspikesummary','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'epochid'}, ...
                           'class_version', {'1.0.0'; '1.0.0'}));
d.depends_on = [ struct('name','element_id','value','vs_sub'), ...
                 struct('name','spike_extraction_id','value','vs_se') ];
d.base = struct('id','vs_01','session_id','sess_09','name','vs','datestamp','2024-06-01T12:00:00.000Z');
d.epochid = struct('epochid','t00001');
d.vmspikesummary = struct( ...
    'mean_spikewave',[0 -0.5 -62.5 10 0], 'sample_times',[0 1 2 3 4], ...
    'number_of_spikes',249, ...
    'median_spikekink_vm',-45.2, 'median_voltageofhalfmaximum',-20.1, ...
    'median_fullwidthhalfmaximum',0.0011, ...
    'median_presk_halfwidthmaximum',0.0004, ...
    'median_postsk_halfwidthmaximum',0.0007, ...
    'median_max_dvdt',180.4, 'median_kink_index',2.3, ...
    'slope_criterion','20');
batch = { sub, se, d };
end

% ---- vmspikefilteringparameters (NO migrator -- passthrough by default) -----
% There is no migrators_j entry for this class, so it reaches validation in its
% original shape. Until now the V_eta tombstone declared filter_type and
% filter_window -- neither of which exists -- so undeclaredField would have
% rejected every real field it carries. Nothing caught it because the whole
% vhlab_voltage2firingrate app has no writer we can reach, and none of the five
% corpora under test holds one of these documents. That is NOT the same as no
% documents existing: the corpora are a SAMPLE OF DATASETS, and a dataset still
% waiting to migrate may be full of them. So this fixture is the only thing that
% exercises the tombstone, and the tombstone has to be right on that basis.
function batch = fx_vmspikefilteringparameters()
sub = subjDoc('vfp_sub', 'animalVFP');
d = struct();
d.document_class = struct('class_name','vmspikefilteringparameters','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'epochid'; 'app'}, ...
                           'class_version', {'1.0.0'; '1.0.0'; '1.0.0'}));
d.depends_on = struct('name','element_id','value','vfp_sub');
d.base = struct('id','vfp_01','session_id','sess_09','name','vfp','datestamp','2024-06-01T12:00:00.000Z');
d.epochid = struct('epochid','t00001');
d.app = struct('name','ndi.app.vhlab_voltage2firingrate','version','1.0');
d.vmspikefilteringparameters = struct( ...
    'sampling_rate',30000, 'new_sampling_rate',10000, ...
    'threshold',0.030, 'spiketimes',0, 'filter_algorithm','cheby1', ...
    'filter_algorithm_parameters', struct( ...
        'filter_algorithm_parameter_name',{'order','ripple'}, ...
        'filter_algorithm_parameter_value',{'4','0.8'}), ...
    'rm60_hz',1, 'refract',0.0025);
batch = { sub, d };
end

% ---- vmneuralresponseresiduals (element_id -- the ONLY dependency) ---------
% Built from the NDI template. The previous fixture used mean_residual and a
% vmspikefit_id edge; neither exists. Deferred passthrough -- goodness_of_fit is
% typed number-or-string with no documented range or polarity, and the app has
% no writer in any repository.
function batch = fx_vmneuralresponseresiduals()
sub = subjDoc('rr_sub', 'animalRR');
d = struct();
d.document_class = struct('class_name','vmneuralresponseresiduals','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = struct('name','element_id','value','rr_sub');
d.base = struct('id','rr_01','session_id','sess_09','name','rr','datestamp','2024-06-01T12:00:00.000Z');
d.vmneuralresponseresiduals = struct( ...
    'element_epochid','t00001', ...
    'parameters', struct('number_traces',1,'samples_per_trace',1000,'units','V'), ...
    'column_labels', struct('first_column','Time (s)','second_column','Raw signal', ...
        'third_column','Raw signal with spikes','fourth_column','Fit signal', ...
        'fifth_column','Residual signal'), ...
    'goodness_of_fit','', 'total_power','', 'residual_power','');
batch = { sub, d };
end

% ---- fitcurve --------------------------------------------------------------
function batch = fx_fitcurve()
sub = subjDoc('fc_sub', 'animalFC');
d = struct();
d.document_class = struct('class_name','fitcurve','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = struct('name','element_id','value','fc_sub');
d.base = struct('id','fc_01','session_id','sess_09','name','fc','datestamp','2024-06-01T12:00:00.000Z');
% The NDI template's fields: fit_equation and fit_sse (fit_function and
% goodness_of_fit never existed; a #88 passthrough exposes them). It names a
% subject, so since 2026-12-05 it is carried whole as v1 under carry-199
% ([fitcurve carried until its table]); GATE 5 asserts it.
d.fitcurve = struct('fit_equation','gaussian','fit_sse','0.94');   % the template types it as a string
batch = { sub, d };
end

% ---- simple_calc -----------------------------------------------------------
% Built from the NDI template + writer (+ndi/+calc/+example/simple.m): the block
% is {input_parameters, answer}, the only edge is document_id pointing at the
% INPUT document, and the parent is app. The previous fixture used
% result_value/result_units/element_id/calculator -- a shape from our own V_alpha
% snapshot that no real document has, which is why the migrator read nothing and
% the test still passed.
%
% simple_calc has no subject-bearing edge, so it DEFERS to the NDI second pass
% and passes through unchanged. This fixture's job is to prove the passthrough
% VALIDATES against the reshaped tombstone under Validate=true.
function batch = fx_simple_calc()
d = struct();
d.document_class = struct('class_name','simple_calc','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base','app'}, 'class_version', {'1.0.0','1.0.0'}));
d.depends_on = struct('name','document_id','value','');
d.base = struct('id','smc_01','session_id','sess_09','name','sm','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.calc.example.simple','version','1.0');
d.simple_calc = struct('input_parameters', struct('answer', 5), 'answer', 5);
batch = { d };
end

% ---- contrast_tuning (element_id + stimulus_tuningcurve_id) -----------------
function batch = fx_contrast_tuning()
sub = subjDoc('ct_sub', 'animalCT');
tc  = subjDoc('ct_tc',  'tuningcurveCT');
d = struct();
d.document_class = struct('class_name','contrast_tuning','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = [ struct('name','element_id','value','ct_sub'), ...
                 struct('name','stimulus_tuningcurve_id','value','ct_tc') ];
d.base = struct('id','ct_01','session_id','sess_09','name','ct','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.calc.vis.fixture','version','1.0','os','GLNXA64','os_version','6.1','interpreter','MATLAB','interpreter_version','24.2');   % #88: a calculation names its OS
d.contrast_tuning = struct( ...
    'properties', struct('response_units','spikes/s','response_type','mean'), ...
    'tuning_curve', struct('contrast',[0 0.25 0.5 1],'mean',[2 5 9 12]));
batch = { sub, tc, d };
end

% ---- orientation_direction_tuning (element_id + stimulus_tuningcurve_id) ----
function batch = fx_orientation_direction_tuning()
sub = subjDoc('od_sub', 'animalOD');
tc  = subjDoc('od_tc',  'tuningcurveOD');
d = struct();
d.document_class = struct('class_name','orientation_direction_tuning','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = [ struct('name','element_id','value','od_sub'), ...
                 struct('name','stimulus_tuningcurve_id','value','od_tc') ];
d.base = struct('id','od_01','session_id','sess_09','name','od','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.calc.vis.fixture','version','1.0','os','GLNXA64','os_version','6.1','interpreter','MATLAB','interpreter_version','24.2');   % #88: a calculation names its OS
d.orientation_direction_tuning = struct( ...
    'properties', struct('response_units','spikes/s'), ...
    'tuning_curve', struct('direction',[0 90 180 270],'mean',[10 2 9 3]));
batch = { sub, tc, d };
end

% ---- oridirtuning_calc (the CALCULATOR OUTPUT doc, un-deferred) -------------
% The ndi.calc.vis.oridir output document: superclasses base + the result composite
% + tuning_fit; its own block carries input_parameters; an app block records the
% program+version; depends_on the recording element + the raw stimulus_tuningcurve.
% Folds 1->1 (id-preserved) to orientation_direction_tuning_calculation, proving the
% calculator un-defers under schema validation with 0 orphan (subject + curve minted).
function batch = fx_oridirtuning_calc()
sub = subjDoc('ocx_sub', 'neuronOCX');
tc  = subjDoc('ocx_tc',  'tuningcurveOCX');   % the input curve (existence anchor)
d = struct();
d.document_class = struct('class_name','oridirtuning_calc','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base';'orientation_direction_tuning';'tuning_fit'}, ...
                           'class_version', {'1.0.0';'1.0.0';'1.0.0'}));
d.depends_on = [ struct('name','element_id','value','ocx_sub'), ...
                 struct('name','stimulus_tuningcurve_id','value','ocx_tc') ];
d.base = struct('id','ocx_1','session_id','sess_09','name','oc','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.calc.vis.oridir','version','1.2','url','https://github.com/VH-Lab/NDI-matlab','os','Linux','os_version','22.04','interpreter','MATLAB','interpreter_version','24.2');
d.oridirtuning_calc = struct('input_parameters', struct('independent_variable','direction'));
d.orientation_direction_tuning = struct( ...
    'properties', struct('response_units','spikes/s'), ...
    'tuning_curve', struct('direction',[0 90 180 270],'mean',[10 2 9 3]), ...
    'vector', struct('orientation_preference',47.5));
batch = { sub, tc, d };
end

% ---- contrast_sensitivity_calc (the AGGREGATE calculator output, un-deferred) -
% base + calculator, a flat bag of sensitivity/gain matrices on its own block +
% inherited input_parameters; HAS element_id so it folds single-doc to
% contrast_sensitivity_calculation (a newly-authored composite). Proves the flat-bag
% calc un-defers under schema validation (subject + raw responses minted; 0 orphan).
function batch = fx_contrast_sensitivity_calc()
sub  = subjDoc('csx_sub', 'neuronCSX');
resp = subjDoc('csx_resp', 'responseCSX');   % raw responses (derived_from anchor)
d = struct();
d.document_class = struct('class_name','contrastsensitivity_calc','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base';'calculator'}, 'class_version', {'1.0.0';'1.0.0'}));
d.depends_on = [ struct('name','element_id','value','csx_sub'), ...
                 struct('name','stimulus_response_scalar_id','value','csx_resp') ];
d.base = struct('id','csx_1','session_id','sess_09','name','cs','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.calc.vis.contrast_sensitivity','version','1.0','url','https://github.com/VH-Lab/NDI-matlab','os','Linux','os_version','22.04','interpreter','MATLAB','interpreter_version','24.2');
d.contrastsensitivity_calc = struct('spatial_frequencies',[0.5 1 2 4], ...
    'sensitivity_RB',[10 20 15 5], 'response_type','mean', ...
    'input_parameters', struct());
% [fixture terms F2 and F13-F16] (Decided by Jess Haley, 2026-12-01, did-schema
% did_v2_go_forward_class_audit.md), F16: the calculator takes no input
% parameters (its writer says so, and a Soph document holds
% `input_parameters: []`), so the `threshold` setting this fixture held, a
% fixture artifact, is gone.
batch = { sub, resp, d };
end

% ---- tuningcurve_calc (the CALCULATOR OUTPUT doc, un-deferred) --------------
% The ndi.calc.stimulus.tuningcurve output: IS-A stimulus_tuningcurve (v1 superclass),
% so it carries the inherited element_id (populated by the writer from the consumed
% stimulus_response_scalar). The tuning-curve result sits on the inherited
% stimulus_tuningcurve block; the calc block carries input_parameters; an app block
% records the program+version. Folds 1->1 (id-preserved) to
% stimulus_tuningcurve_calculation, proving the last vision calculator un-defers under
% schema validation with 0 orphan (subject via element_id; derived_from the responses).
function batch = fx_tuningcurve_calc()
sub  = subjDoc('tcx_sub',  'neuronTCX');
resp = subjDoc('tcx_resp', 'responseTCX');   % raw responses (derived_from anchor)
d = struct();
d.document_class = struct('class_name','tuningcurve_calc','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base';'stimulus_tuningcurve'}, ...
                           'class_version', {'1.0.0';'1.0.0'}));
d.depends_on = [ struct('name','element_id','value','tcx_sub'), ...
                 struct('name','stimulus_response_scalar_id','value','tcx_resp') ];
d.base = struct('id','tcx_1','session_id','sess_09','name','tc','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.calc.stimulus.tuningcurve','version','1.0','url','https://github.com/VH-Lab/NDI-matlab','os','Linux','os_version','22.04','interpreter','MATLAB','interpreter_version','24.2');
d.tuningcurve_calc = struct('log','ok', ...
    'input_parameters', struct('best_algorithm','empirical_maximum'));
d.stimulus_tuningcurve = struct( ...
    'independent_variable_label','contrast', ...
    'independent_variable_value',[0 0.25 0.5 1], ...
    'response_mean',[1 4 8 11], 'response_units','Spikes/s');
batch = { sub, resp, d };
end

% ---- stimulus_tuningcurve (raw pre-calculator app output, un-deferred) ------
% A raw ndi.app.stimulus.tuning_response tuning curve: base + a self-named result
% block, populated element_id, no calc input_parameters/app. Folds to the SAME leaf as
% tuningcurve_calc, proving downstream stimulus_tuningcurve_id refs resolve to either.
function batch = fx_stimulus_tuningcurve_raw()
sub  = subjDoc('rtx_sub',  'neuronRTX');
resp = subjDoc('rtx_resp', 'responseRTX');
d = struct();
d.document_class = struct('class_name','stimulus_tuningcurve','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = [ struct('name','element_id','value','rtx_sub'), ...
                 struct('name','stimulus_response_scalar_id','value','rtx_resp') ];
d.base = struct('id','rtx_1','session_id','sess_09','name','rawtc','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.calc.vis.fixture','version','1.0','os','GLNXA64','os_version','6.1','interpreter','MATLAB','interpreter_version','24.2');   % #88: a calculation names its OS
d.stimulus_tuningcurve = struct( ...
    'independent_variable_label','direction', ...
    'independent_variable_value',[0 90 180 270], ...
    'response_mean',[10 2 9 3], 'response_units','Spikes/s');
batch = { sub, resp, d };
end

% ---- speed_tuning (element_id only) ----------------------------------------
function batch = fx_speed_tuning()
sub = subjDoc('sp_sub', 'animalSP');
d = struct();
d.document_class = struct('class_name','speed_tuning','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = struct('name','element_id','value','sp_sub');
d.base = struct('id','sp_01','session_id','sess_09','name','sp','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.calc.vis.fixture','version','1.0','os','GLNXA64','os_version','6.1','interpreter','MATLAB','interpreter_version','24.2');   % #88: a calculation names its OS
d.speed_tuning = struct( ...
    'properties', struct('response_units','spikes/s'), ...
    'tuning_curve', struct('spatial_frequency',[0.5 0.5 1], ...
        'temporal_frequency',[2 4 4],'mean',[5 8 6]));
batch = { sub, d };
end

% ---- spatial_frequency_tuning (element_id + stimulus_tuningcurve_id) --------
function batch = fx_spatial_frequency_tuning()
sub = subjDoc('sf_sub', 'neuronSF');
tc  = subjDoc('sf_tc',  'tuningcurveSF');
d = struct();
d.document_class = struct('class_name','spatial_frequency_tuning','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = [ struct('name','element_id','value','sf_sub'), ...
                 struct('name','stimulus_tuningcurve_id','value','sf_tc') ];
d.base = struct('id','sf_01','session_id','sess_09','name','sf','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.calc.vis.fixture','version','1.0','os','GLNXA64','os_version','6.1','interpreter','MATLAB','interpreter_version','24.2');   % #88: a calculation names its OS
d.spatial_frequency_tuning = struct( ...
    'properties', struct('response_units','spikes/s'), ...
    'tuning_curve', struct('spatial_frequency',[0.05 0.1 0.2 0.5],'mean',[2 8 5 1]), ...
    'significance', struct('visual_response_anova_p',0.01,'across_stimuli_anova_p',0.03), ...
    'fitless', struct('pref',0.12,'l50',0.06,'h50',0.28,'bandwidth',2.2, ...
        'low_pass_index',0.3,'high_pass_index',0.7), ...
    'fit_dog', struct('r2',0.95,'pref',0.13));
batch = { sub, tc, d };
end

% ---- probe_geometry (probe_id) ---------------------------------------------
% Built from the NDI template: three parallel per-site coordinate arrays plus
% unit/ndim/probe_model. The previous fixture used channel_positions /
% position_units / probe_type, none of which exists on the real class.
function batch = fx_probe_geometry()
sub = subjDoc('pg_sub', 'probePG');
d = struct();
d.document_class = struct('class_name','probe_geometry','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
d.depends_on = struct('name','probe_id','value','pg_sub');
d.base = struct('id','pg_01','session_id','sess_09','name','pg','datestamp','2024-06-01T12:00:00.000Z');
d.probe_geometry = struct( ...
    'site_locations_leftright',[0 20], ...
    'site_locations_frontback',[0 0], ...
    'site_locations_depth',[], ...
    'ndim',2,'unit','um', ...
    'probe_model','linear');
% no `manufacturer` (2026-10-26): one that is set carries the document whole as
% v1 ([probe contact geometry carried]), and this fixture exercises the fold
batch = { sub, d };
% 2026-10-30: the fold writes the probe's coordinate system with a gap
% ([site frame is a coordinate system], [missing facts are needs info]),
% listed in the run's migration report since [migration record] (2026-11-01),
% so any schema holds it; its zero point is NCIT:C179711 Cannot Be Determined
% since [an unknown zero point is stated] (2026-12-27), a gap before
end

% ---- position_metadata (element_id) ----------------------------------------
function batch = fx_position_metadata()
sub = subjDoc('pm_sub', 'elemPM');
d = struct();
d.document_class = struct('class_name','position_metadata','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
d.depends_on = struct('name','element_id','value','pm_sub');
d.base = struct('id','pm_01','session_id','sess_09','name','pm','datestamp','2024-06-01T12:00:00.000Z');
d.position_metadata = struct('ontologyNode','EMPTY:0000200', ...
    'units','NCIT:C48367','dimensions','NCIT:C44477,NCIT:C44478');
batch = { sub, d };
end

% ---- distance_metadata (element_id) -- REAL FLAT v1 shape ------------------
% The writer emits FLAT per-endpoint fields (ontologyNode_A/_B, integerIDs_A/_B,
% ontologyStringValues_A/_B, ontologyNumericValues_A/_B empty by design, units),
% NOT a nested `endpoints` block. Until 2026-10-29 the migrator reshaped flat ->
% the nested `endpoints` array of the retire class; since [reshaped retire
% classes carried] (Jess Haley, 2026-10-29) it carries the document whole as v1
% (carry-147), and this fixture checks the carry does not quarantine under
% validation.
function batch = fx_distance_metadata()
sub = subjDoc('dm_sub', 'elemDM');
d = struct();
d.document_class = struct('class_name','distance_metadata','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
d.depends_on = struct('name','element_id','value','dm_sub');
d.base = struct('id','dm_01','session_id','sess_09','name','dm','datestamp','2024-06-01T12:00:00.000Z');
d.distance_metadata = struct( ...
    'ontologyNode_A','dm_sub',       'integerIDs_A',1, ...
    'ontologyNumericValues_A',[],    'ontologyStringValues_A','uid_a1,uid_a2', ...
    'ontologyNode_B','patch_row_1',  'integerIDs_B',[2 3], ...
    'ontologyNumericValues_B',[],    'ontologyStringValues_B','uid_b1', ...
    'units','NCIT:C48367');
batch = { sub, d };
end

% ---- electrode_offset_voltage (probe_id) -----------------------------------
% Built from the NDI template + writer: {offset, temperature}, both scalars,
% one document per CSV row. The previous fixture used offset_voltages /
% voltage_units, neither of which exists on the real class.
function batch = fx_electrode_offset_voltage()
sub = subjDoc('eo_sub', 'probeEO');
d = struct();
d.document_class = struct('class_name','electrode_offset_voltage','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
d.depends_on = struct('name','probe_id','value','eo_sub');
d.base = struct('id','eo_01','session_id','sess_09','name','eo','datestamp','2024-06-01T12:00:00.000Z');
d.electrode_offset_voltage = struct('offset',0.5,'temperature',11);
batch = { sub, d };
end

% ---- site2channelmap (probe_id + probe_geometry_id) ------------------------
% Built from the NDI template: ONE property field, `map`, plus the
% probe_geometry_id edge the previous fixture omitted -- which is precisely what
% gives `map` its meaning (element i = the channel wired to site i of that
% geometry). Deferred passthrough; the join is the second pass's to make.
function batch = fx_site2channelmap()
sub = subjDoc('s2c_sub', 'probeS2C');
pg  = subjDoc('s2c_pg',  'probegeomS2C');
d = struct();
d.document_class = struct('class_name','site2channelmap','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = [ struct('name','probe_id','value','s2c_sub'), ...
                 struct('name','probe_geometry_id','value','s2c_pg') ];
d.base = struct('id','s2c_01','session_id','sess_09','name','s2c','datestamp','2024-06-01T12:00:00.000Z');
d.site2channelmap = struct('map',[5;6;7;8]);
batch = { sub, pg, d };
end

% ---- spike_interface_sorting_outputs (NO dependencies) ---------------------
% Built from the NDI template, which declares `depends_on: []` -- the previous
% fixture invented an element_id edge and a num_units field. With no edges there
% is no subject to observe, and the unit count is inside the .zip. Deferred
% passthrough.
function batch = fx_spike_interface_sorting_outputs()
sub = subjDoc('sis_sub', 'recSubSIS');
d = struct();
d.document_class = struct('class_name','SpikeInterfaceSortingOutputs','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
d.depends_on = struct('name', {}, 'value', {});
d.base = struct('id','sis_01','session_id','sess_09','name','sis','datestamp','2024-06-01T12:00:00.000Z');
d.SpikeInterfaceSortingOutputs = struct('sorter_name','kilosort', ...
    'sample_rate',30000,'unit','ms');
d.files = struct('file_list', {{'sorting.sioutputs.zip'}});
batch = { sub, d };
end

% ---- spike_extraction_parameters (NO migrator -- passthrough by default) ---
% Built from the NDI template: a flat bundle of FIFTEEN algorithm settings and,
% importantly, NO dependencies at all. The tombstone previously declared four
% fields, required a `threshold` scalar that does not exist, and invented an
% element_id edge -- so a real document could not validate. The threshold is
% really three fields (method + parameter + sign): -4 means four standard
% deviations, not -4 volts, which is why one scalar could never carry it.
% Nothing exercised this before, which is how it stayed broken.
function batch = fx_spike_extraction_parameters()
d = struct();
d.document_class = struct('class_name','spike_extraction_parameters','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'app'}, ...
                           'class_version', {'1.0.0'; '1.0.0'}));
d.depends_on = struct('name', {}, 'value', {});
d.base = struct('id','sep_01','session_id','sess_09','name','sep','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.app.spikeextractor','version','1.0');
d.spike_extraction_parameters = spikeExtractionSettings();
batch = { d };
end

% ---- spike_extraction_parameters_modification (NO migrator) ----------------
% The SAME fifteen settings -- it is a revised parameter set, not a description
% of a revision, so the old modified_fields/modification_reason pair described a
% document that does not exist. Both real edges were undeclared and a third was
% invented.
function batch = fx_spike_extraction_parameters_modification()
sub = subjDoc('sepm_sub', 'recSubSEPM');
base = fx_spike_extraction_parameters();
d = struct();
d.document_class = struct('class_name','spike_extraction_parameters_modification', ...
    'class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'app'}, ...
                           'class_version', {'1.0.0'; '1.0.0'}));
d.depends_on = [ struct('name','extraction_parameters_id','value','sep_01'), ...
                 struct('name','element_id','value','sepm_sub') ];
d.base = struct('id','sepm_01','session_id','sess_09','name','sepm','datestamp','2024-06-01T12:00:00.000Z');
d.app = struct('name','ndi.app.spikeextractor','version','1.0');
d.spike_extraction_parameters_modification = spikeExtractionSettings();
batch = [ base, { sub, d } ];
end

function s = spikeExtractionSettings()
% The fifteen real settings, values straight from the NDI template.
s = struct('center_range_time',0.0005, 'overlap',0.5, 'read_time',30, ...
    'refractory_time',0.001, 'spike_start_time',-0.00045, 'spike_end_time',0.001, ...
    'do_filter',1, 'filter_type','cheby1high', 'filter_low',0, 'filter_high',300, ...
    'filter_order',4, 'filter_ripple',0.8, 'threshold_method','standard_deviation', ...
    'threshold_parameter',-4, 'threshold_sign',-1);
end

% ---- image (did_v1 `image`, the NAME COLLISION class) -----------------------
% did_v1 has an `image` class and so does V_eta -- a completely different one
% (the R6 raster data_type). The v1 class is consumed by migrators_j.image so no
% document can reach that schema under that name. Since 2026-10-26 an image
% that names a collection, or states a label, is carried whole as v1 ([image
% file details placed]; no home for the label yet), and a carried image's
% collection edge would dangle here, so this fixture names neither: it
% exercises the fold, format and compression included, under validation.
function batch = fx_image()
sub = subjDoc('img_sub', 'animalIMG');
d = struct();
d.document_class = struct('class_name','image','class_version','1.0.0', ...
    'superclasses', struct('class_name', {'base'; 'image_stack_parameters'}, ...
                           'class_version', {'1.0.0'; '1.0.0'}));
d.depends_on = [ struct('name','subject_id','value','img_sub'), ...
                 struct('name','imageCollection_id','value','') ];
d.base = struct('id','img_01','session_id','sess_09','name','img','datestamp','2024-06-01T12:00:00.000Z');
d.image = struct('label','','format','tiff','compression','lzw');
d.image_stack_parameters = struct('data_type','uint8', ...
    'dimension_order','YXC','dimension_size',[1024 1024 3], ...
    'dimension_scale',[0.25 0.25 1],'clocktype','no_time','timestamp',0);
d.files = struct('file_list', {{'imageFile'}});
batch = { sub, d };
end

% ---- dataset_remote (no depends_on) ----------------------------------------
function batch = fx_dataset_remote()
d = struct();
d.document_class = struct('class_name','dataset_remote','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
d.depends_on = struct('name', {}, 'value', {});
d.base = struct('id','dr_01','session_id','dr_dsid_1','name','remote','datestamp','2024-06-01T12:00:00.000Z');
d.dataset_remote = struct('dataset_id','d-12345','organization_id','ndicloud-lab');
batch = { d };
end

% ---- dataset_session_info (aggregate; no depends_on) -----------------------
function batch = fx_dataset_session_info()
d = struct();
d.document_class = struct('class_name','dataset_session_info','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
d.depends_on = struct('name', {}, 'value', {});
d.base = struct('id','dsi_01','session_id','dsi_dsid_1','name','dsi','datestamp','2024-06-01T12:00:00.000Z');
e1 = struct('session_id','dsi_member_a','is_linked',0);
e2 = struct('session_id','dsi_member_b','is_linked',1);
d.dataset_session_info = struct('dataset_session_info', [e1 e2]);
batch = { d };
end

% ---- session_in_a_dataset (no depends_on) ----------------------------------
function batch = fx_session_in_a_dataset()
d = struct();
d.document_class = struct('class_name','session_in_a_dataset','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
d.depends_on = struct('name', {}, 'value', {});
d.base = struct('id','sida_01','session_id','sida_dsid_1','name','sid','datestamp','2024-06-01T12:00:00.000Z');
d.session_in_a_dataset = struct('session_id','sida_member_9', ...
    'session_reference','exp_demo','is_linked',0, ...
    'session_creator','ndi.session.dir','session_creator_input1','exp_demo', ...
    'session_creator_input2','','session_creator_input3','', ...
    'session_creator_input4','','session_creator_input5','', ...
    'session_creator_input6','');
batch = { d };
end

% ---- element_epoch (element_id; superclasses base + epochid) ---------------
function batch = fx_element_epoch()
sub = subjDoc('ee_sub', 'elemEE');
d = struct();
d.document_class = struct('class_name','element_epoch','class_version','1.0.0', ...
    'superclasses', [ struct('class_name','base','class_version','1.0.0'), ...
                      struct('class_name','epochid','class_version','1.0.0') ]);
d.depends_on = struct('name','element_id','value','ee_sub');
d.base = struct('id','ee_01','session_id','sess_09','name','t00001','datestamp','2024-06-01T12:00:00.000Z');
d.epochid = struct('epochid','t00001');
d.element_epoch = struct('epoch_clock','dev_local_time','t0_t1',[0; 930.35]);
batch = { sub, d };
end

% ---- ontology_image, OLDER LAYOUT (ontology_name + element_id) --------------
% NDI redefined ontologyImage, so two incompatible layouts are both v1. This is
% the older one (schemas/V_alpha/ontologyImage.json): the region is two
% coordinated text fields and element_id names the subject. It MIGRATES to a
% term_observation.
%
% This fixture previously used `ontology_image.region`, which is not a v1 field
% at all -- it is what the base (+migrators) migrator PRODUCES. The migrator was written
% to match that invented shape and so silently emitted an empty observation on
% every real document. The guard now rejects `region` by name, and this fixture
% carries the real field names.
function batch = fx_ontology_image()
sub = subjDoc('oi_sub', 'elemOI');
d = struct();
d.document_class = struct('class_name','ontologyImage','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
d.depends_on = struct('name','element_id','value','oi_sub');
d.base = struct('id','oi_01','session_id','sess_09','name','oi','datestamp','2024-06-01T12:00:00.000Z');
d.ontologyImage = struct('ontology_name','uberon:0002436', ...
    'ontology_region','primary visual cortex');
batch = { sub, d };
end

% ---- ontology_image, CURRENT NDI LAYOUT (ontologyNodes + ngrid) -------------
% Written by +ndi/+setup/+NDIMaker/imageDocMaker: the terms are a comma-joined
% CURIE list, the raster rides an ngrid block, and the only edge is to an
% ontologyTableRow -- which is NOT a subject. The subject is reachable only
% through that table row, i.e. only with the migrated-id graph, so this layout
% is DEFERRED to the NDI second pass and passes through UNCHANGED.
%
% The point of this fixture is that the passthrough must VALIDATE: it exercises
% the reshaped ontology_image tombstone (ngrid superclass + ontology_nodes) under
% Validate=true. Without it nothing checks that the deferred document can
% actually land.
%
% The ontology_table_row_id edge is left EMPTY here to keep the fixture
% self-contained (empty edges are skipped by the orphan check). Whether the
% passthrough should carry a populated edge is an open question -- see the note
% in V_eta_ngrid_family_findings.md; ontology_table_row mints fresh ids per
% column, so a populated edge may not resolve.
function batch = fx_ontology_image_ndi()
d = struct();
d.document_class = struct('class_name','ontologyImage','class_version','1.0.0', ...
    'superclasses', struct('class_name',{'base','ngrid'}, 'class_version',{'1.0.0','1.0.0'}));
d.depends_on = struct('name','ontologyTableRow_id','value','');
d.base = struct('id','oi_02','session_id','sess_09','name','oi2','datestamp','2024-06-01T12:00:00.000Z');
d.ontologyImage = struct('ontologyNodes','uberon:0000955,uberon:0002436');
d.ngrid = struct('data_size',8,'data_type','double','data_dim',[4 4], ...
    'coordinates',[1;2;3;4;1;2;3;4]);
batch = { d };
end

% ---- openminds (the BARE bundle class -- a GUARDED passthrough) -------------
% BUILT FROM THE WRITER, NOT FROM OUR SCHEMA.
%
% CORRECTED 2026-08-11. This block said "NO migrator ... there is no
% +migrators_j/openminds.m (81 migrators; only openminds_element, _stimulus,
% _subject), so v1_to_v2 falls through lookupMigrator to
% did2.convert.migrators.identity". THAT IS NO LONGER TRUE:
% +migrators_j/openminds.m exists and this class is routed to it. The OUTCOME
% for this fixture is unchanged -- the migrator carries the body VERBATIM in
% every arm, because two batch assemblers depend on that (this pair is
% ndi.migrate.internal.strainAssembly's input; the citation graph is
% did2.convert.resolveOpenmindsCitations') -- but it now ERRORS on a body with
% no `openminds` block, or with neither `matlab_type` nor `openminds_type`.
% This fixture carries both, so it still passes through clean.
%
% Nothing in this repo exercised that path before this fixture -- the claim "it
% passes through clean" was a code read, and this fixture is what makes it a
% gate. It ALSO now gates the citation assembler's leave-it-alone arm: this
% component holds no DatasetVersion, so resolveOpenmindsCitations must count it
% under `components_without_dataset_version` and consume nothing.
%
% SHAPE, from ndi.database.fun.openMINDSobj2ndi_document (NDI origin/main):
%   - docName is 'openminds' whenever the caller passes NO dependency_type.
%     ndi.setup.conv.haley.doImport.m:87 does exactly that for the OP50
%     bacterial strain, which is where JH's bare `openminds` documents come
%     from; +metadata_ds_core/convertFormDataToDocuments.m:197 does it for the
%     WHOLE dataset metadata graph (Dataset/DatasetVersion/Person/...).
%   - the child link is a NUMBERED EDGE FAMILY. ndi.document/
%     add_dependency_value_n names members `<name>_<n>` starting at 1, and the
%     template's own `openminds` entry (openminds_schema.json, mustbenotempty 0)
%     is left in place beside it -- so a parent carries BOTH `openminds` (empty)
%     and `openminds_1..n`. A childless object carries only the empty one
%     (the `if ~added_dependency` branch).
%   - V_eta's openminds.json declares `depends_on: []`, i.e. NEITHER edge is
%     declared. tools/check_tombstones.py grades that LOSSY, not BLOCKING, and
%     this fixture is why: an UNDECLARED edge is not validated (cache.m's
%     allowedTop lets `depends_on` through wholesale and nothing checks entry
%     names), while did2.validate.references DOES follow it, so the family must
%     still resolve. Both halves are asserted by the two corpus gates.
%
% Self-contained: `openminds_1` points at the Species document minted below.
function batch = fx_openminds()
% the Species child (childless -> only the template's empty `openminds` entry)
sp = struct();
sp.document_class = struct('class_name','openminds','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
sp.depends_on = struct('name', {'openminds'}, 'value', {''});
sp.base = struct('id','om_bare_species','session_id','sess_09','name','', ...
    'datestamp','2024-06-01T12:00:00.000Z');
sp.openminds = struct( ...
    'openminds_type','https://openminds.om-i.org/types/Species', ...
    'matlab_type','openminds.controlledterms.Species', ...
    'openminds_id','', ...
    'fields', struct('name','Escherichia coli', ...
        'preferredOntologyIdentifier','NCBITaxon:562', ...
        'definition','Escherichia coli is a species of bacteria.', ...
        'synonym','E. coli'));

% the OP50 Strain parent -- haley/doImport.m:78-88 verbatim in shape
st = struct();
st.document_class = struct('class_name','openminds','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
st.depends_on = struct('name', {'openminds','openminds_1'}, ...
    'value', {'','om_bare_species'});
st.base = struct('id','om_bare_strain','session_id','sess_09','name','', ...
    'datestamp','2024-06-01T12:00:00.000Z');
% `fields.species` is a CELL of 'ndi://<id>' strings in the real document
% (openMINDSobj2struct builds fields_here{k} = ['ndi://' childId]). Assigned
% after the struct() call on purpose: a cell passed INTO struct() fans the
% struct into an array.
omFields = struct('name','Escherichia coli OP50', ...
    'ontologyIdentifier','NCBITaxon:637912', ...
    'description','OP50 is a strain of E. coli.', ...
    'geneticStrainType','wild type');
omFields.species = {'ndi://om_bare_species'};
st.openminds = struct( ...
    'openminds_type','https://openminds.om-i.org/types/Strain', ...
    'matlab_type','openminds.core.research.Strain', ...
    'openminds_id','', ...
    'fields', omFields);

batch = { sp, st };
end

% ---- openminds_element (element_id + empty openminds dep) ------------------
function batch = fx_openminds_element()
sub = subjDoc('ome_sub', 'elemOME');
d = struct();
d.document_class = struct('class_name','openminds_element','class_version','1.0.0', ...
    'superclasses', struct('class_name','base','class_version','1.0.0'));
d.depends_on = struct('name', {'element_id','openminds'}, 'value', {'ome_sub',''});
d.base = struct('id','ome_01','session_id','sess_09','name','','datestamp','2024-06-01T12:00:00.000Z');
d.openminds = struct('openminds_type','https://openminds.om-i.org/types/Species', ...
    'matlab_type','openminds.controlledterms.Species', ...
    'fields', struct('name','Caenorhabditis elegans', ...
        'preferredOntologyIdentifier','NCBITaxon:6239','synonym','C. elegans'));
batch = { sub, d };
end

% ---- openminds_stimulus (PASSTHROUGH; real writer shape) -------------------
% BUILT FROM THE WRITER, NOT FROM OUR SCHEMA. The previous fixture declared a
% `stimulus_id` dependency and a Species payload; both were inventions, and
% because the migrator read the same invented name the test could not catch the
% code. What stimulusDocMaker.m:407-412 and add_stimulus_approach.m:59-65
% actually produce is a StimulationApproach term, an epoch, and an edge named
% `stimulus_element_id` pointing at the stimulator element.
%
% The document is CARRIED whole as v1 for the NDI second pass (its destination
% is `interaction_purpose`, which needs the migrated graph; carry-165 since
% 2026-11-01, so it is no longer validated against a V_eta tombstone), and the
% fixture asserts it reaches the batch with 0 orphans.
function batch = fx_openminds_stimulus()
sub = subjDoc('oms_sub', 'stimOMS');
d = struct();
d.document_class = struct('class_name','openminds_stimulus','class_version','1.0.0', ...
    'superclasses', struct('class_name',{'base';'epochid';'openminds'}, ...
                           'class_version',{'1.0.0';'1.0.0';'1.0.0'}));
d.depends_on = struct('name', {'stimulus_element_id'}, 'value', {'oms_sub'});
d.base = struct('id','oms_01','session_id','sess_09','name','','datestamp','2024-06-01T12:00:00.000Z');
d.epochid = struct('epochid','t00001');
d.openminds = struct('openminds_type','https://openminds.om-i.org/types/StimulationApproach', ...
    'matlab_type','openminds.controlledterms.StimulationApproach', ...
    'fields', struct('name','Purpose: Assessing spatial frequency tuning', ...
        'preferredOntologyIdentifier','NDIC:00000012', ...
        'description','Assessing spatial frequency tuning'));
batch = { sub, d };
end

function b = sessionFixture(sessionId)
% A v1 `session` document (ndi.session.dir writes one per session); on #88 it
% becomes the session entity whose base.id IS the session id.
b = struct();
b.document_class = struct('class_name', 'session', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
b.depends_on = struct('name', {}, 'value', {});
b.base = struct('id', ['sd_' sessionId], 'session_id', sessionId, 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
b.session = struct('reference', ['fixture ' sessionId]);
end

function result = fixturePipeline(bodies, validate)
%FIXTUREPIPELINE The full V_eta corpus pipeline over BODIES, in the order of
%   runCorpusDiscovery and testCorpusPRED, with validation VALIDATE. One copy,
%   for testFixturesMigrateCleanUnderValidation and
%   testTheFixturePipelineMintsTheSameIdsTwice.
result = did2.convert.v1_to_v2(bodies, 'Validate', validate, 'TargetVersion', 'did_v2');
result = did2.convert.resolveDeferredBaths(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
% Region parts (VH-Lab/DID-matlab #488): the copies of one region part merged
% (a side another document gives stays where it is, [side said about its
% region]); after the baths, as in
% runCorpusDiscovery and ndi.migrate.local.
result = did2.convert.resolveRegionParts(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
% TEAM DECISION 2026-08-11 ("Do B"): assemble the openMINDS dataset CITATION
% graph into the entity tier. BEFORE resolveDatasetEntities, and that order is
% load-bearing -- the `dataset` entity minted here is keyed on the same dataset
% id as the `dataset_remote` / `session_in_a_dataset` stubs, and the dedup below
% keeps the RICHEST per id. Run after, and the stub would already have won.
% Called BARE here on purpose: this file writes no report, so a raw stack trace
% is strictly more useful than a captured message (runBatchPass.m states the
% rule).
result = did2.convert.resolveOpenmindsCitations(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
result = did2.convert.resolveDatasetEntities(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
% #60: mint the `epoch` entities (one per (session, epoch-id) PAIR). Same
% post-pass set as runCorpusDiscovery and testCorpusPRED; this is the fast gate,
% so it is where a broken mint should be caught first.
result = did2.convert.epochMint(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
% #66 INCREMENT 1: decompose an ingested epoch's `epochprobemap` into
% epoch-scoped `<modality>_observation`s, retiring #30's coarse session-scoped
% observation per probe. Same post-pass set and the SAME ORDER as
% runCorpusDiscovery and testCorpusPRED. CALLED BARE, like the passes above and
% for the identical reason: this test writes no report, so there is nothing for
% the guard to protect and a raw stack trace is strictly more informative.
result = did2.convert.resolveEpochProbemap(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
% #61: inline the stimulus-response run knobs onto the
% `harmonic_component_calculation` leaf and drop `method_parameters_id`. Same
% post-pass set and the SAME ORDER as runCorpusDiscovery and testCorpusPRED.
% CALLED BARE, like the pass above and for the identical reason: this test
% writes no report, so there is nothing for the guard to protect and a raw stack
% trace is strictly more informative than a captured message.
result = did2.convert.resolveResponseParameters(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
% TEAM DECISION 2026-08-11: `generic_file` -> an `opaque_body` + a statement
% whose `variable` comes from the sibling ontologyLabel. Same post-pass set and
% the SAME ORDER as runCorpusDiscovery and testCorpusPRED. CALLED BARE, like
% the passes above and for the identical reason: this test writes no report, so
% there is nothing for the guard to protect and a raw stack trace is strictly
% more informative than a captured message.
result = did2.convert.foldGenericFiles(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
% [an image's label is its variable]; [labelled masks migrate; maps wait for
% the dataset map]: an image's v1 ontologyLabel consumed where its image took
% it as its variable. After foldGenericFiles, as in runCorpusDiscovery and
% testCorpusPRED. CALLED BARE, like the passes above.
result = did2.convert.consumeImageLabels(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
% DORMANT BY TEAM DECISION 2026-08-12: the target is ONE statement holding an
% ARRAY of booleans on a TIME AXIS, and we wait for `axes[]` rather than ship
% the 1->N decomposition. Called with the DEFAULT (`Decompose` false), so this
% runs as a census and appends nothing; it stays in the chain, in the SAME
% ORDER as runCorpusDiscovery and testCorpusPRED, so re-arming it later needs
% no reordering. CALLED BARE, like the passes above and for the identical
% reason.
result = did2.convert.resolveValidIntervals(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');

% #57 syncgraph half: un-gate syncgraph -> clock_alignment_policy. In the SAME
% ORDER as runCorpusDiscovery and testCorpusPRED. CALLED BARE like the passes
% above, for the identical reason.
result = did2.convert.resolveClockAlignment(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
% [a calculation's time is its data's extent] (Jess Haley, 2026-12-27): in
% the SAME ORDER as runCorpusDiscovery and testCorpusPRED. CALLED BARE.
result = did2.convert.resolveCalculationTimes(result, ...
    'Validate', validate, 'TargetVersion', 'did_v2');
% [an unnamed probe stays carried as v1] (Jess Haley, 2026-12-20): last, as
% in runCorpusDiscovery and testCorpusPRED; an unnamed entity is placed by a
% `participates in` from its v1 session instead of carried where it can be
% (VH-Lab/DID-matlab#726). CALLED BARE.
result = did2.convert.carryUnnamedEntities(result, bodies, 'WhenStated', true);
end

function testSessionMembershipCheckOnTheFixtureCorpus(testCase)
% REPORT ONLY (step 6 of the flat-layout plan, did-schema #414; Decided by
% Jess Haley, 2026-11-30 [session membership is stated, not stored],
% 2026-12-01 [a relation's sessions], [session membership is its own
% table]). The migrated fixture corpus is stored in a did2.database.sqlitedb
% and its stated membership (did2.database.deriveSessionMembership, which the
% session index uses once the schema has no `session_id`) is compared with
% today's documents.session_id. The comparison is PRINTED, denominator first;
% the only assertions are on the denominator and on the counts summing to
% it, since the frames that state an interaction's session come with the time
% model (did-schema #306), so on today's schema most documents state no
% session yet. The index on today's schema is checked to be today's
% session_id exactly.
if isempty(getenv('DID_SCHEMA_PATH'))
    assumeFail(testCase, ...
        'DID_SCHEMA_PATH not set; run under test-fixtures.yml (assembled V_eta schema).');
end
if isempty(which('mksqlite'))
    assumeFail(testCase, 'mksqlite is not on the MATLAB path.');
end
bodies = v1Fixtures();
stored = storedBatch(fixturePipeline(bodies, true), bodies);
docs = cell(1, numel(stored));
for k = 1:numel(stored)
    % membership reads no file; the fixtures' file locations are not on disk
    s = stored{k}.toStruct();
    if isfield(s, 'files'); s = rmfield(s, 'files'); end
    docs{k} = did2.document(s);
end
tmpFile = [tempname() '.sqlite'];
db = did2.database.sqlitedb(tmpFile);
cleanup = onCleanup(@() closeAndDelete(db, tmpFile)); %#ok<NASGU>
db.add(docs, 'Validate', false);
fprintf('\n--- session membership on the fixture corpus: %d migrated documents, index mode %s ---\n', ...
    numel(docs), db.sessionMembershipMode());
report = db.checkSessionMembership();
verifyEqual(testCase, report.documents, numel(docs), 'DENOMINATOR: every migrated document is compared');
verifyGreaterThan(testCase, report.documents, 0);
verifyEqual(testCase, report.agree + report.agree_and_more + report.differ + ...
    report.derived_none + report.derived_only + report.neither, report.documents);
if strcmp(db.sessionMembershipMode(), 'session_id')
    rows = db.sessionMembership();
    verifyEqual(testCase, numel(rows), report.with_session_id, ...
        'on today''s schema the index is one row per documents.session_id');
end
v = db.verifySessionMembership();
verifyEqual(testCase, v.documents, numel(docs), 'DENOMINATOR: the index check reads every document');
verifyTrue(testCase, v.same, 'the index add keeps is the one a full rebuild writes');
end

function testStoredBaseBlockCensusOnTheFixtureCorpus(testCase)
% NO STORED did_v2 DOCUMENT CARRIES A NESTED `base` (Waltham-Data-Science/
% did-schema#580; [no nested v2 governs stored documents], Jess Haley,
% 2026-12-15). The fixture corpus is migrated and made into the batch a
% database stores (storedBatch: an unchanged passthrough becomes its v1
% source, stamped did_v1, [passthrough stays v1: how]); a stored body is the
% document as it is (did2.document/toJSON encodes documentProperties
% unchanged). A did_v1 document carried whole keeps `base` by rule; a did_v2
% one must not. The census of which (stamp, class) rows carry `base`, and
% which keys, is printed, denominator first. Before the carry step was
% applied, 3 did_v2 `ontologyLabel` documents (carry-096, handed on to NDI's
% second pass) carried `base` keys creation_timestamp,id,name (Fixture corpus
% run 49745765451).
if isempty(getenv('DID_SCHEMA_PATH'))
    assumeFail(testCase, ...
        'DID_SCHEMA_PATH not set; run under test-fixtures.yml (assembled V_eta schema).');
end
bodies = v1Fixtures();
stored = storedBatch(fixturePipeline(bodies, true), bodies);
n = numel(stored);
fprintf('\n--- BASE CENSUS: %d stored documents (DENOMINATOR) ---\n', n);
rowKeys = {};
rows = struct('stamp', {}, 'class', {}, 'documents', {}, 'with_base', {}, 'keys', {});
nBaseV2 = 0;
nBaseOther = 0;
v2WithBase = {};
for k = 1:n
    s = stored{k}.toStruct();
    stamp = char(did2.schema.stampOf(s));
    cls = '';
    if isfield(s, 'document_class') && isstruct(s.document_class) ...
            && isfield(s.document_class, 'class_name')
        cls = char(s.document_class.class_name);
    end
    key = [stamp '|' cls];
    r = find(strcmp(rowKeys, key), 1);
    if isempty(r)
        rowKeys{end+1} = key; %#ok<AGROW>
        rows(end+1) = struct('stamp', stamp, 'class', cls, 'documents', 0, ...
            'with_base', 0, 'keys', {{}}); %#ok<AGROW>
        r = numel(rows);
    end
    rows(r).documents = rows(r).documents + 1;
    if isfield(s, 'base')
        rows(r).with_base = rows(r).with_base + 1;
        if isstruct(s.base)
            rows(r).keys = union(rows(r).keys, fieldnames(s.base)');
        else
            rows(r).keys = union(rows(r).keys, {'(base is not a struct)'});
        end
        if did2.schema.isV2Stamp(stamp)
            nBaseV2 = nBaseV2 + 1;
            v2WithBase{end+1} = sprintf('%s (%s)', char(did2.document.idOf(s)), cls); %#ok<AGROW>
        else
            nBaseOther = nBaseOther + 1;
        end
    end
end
fprintf('BASE CENSUS: %d of %d carry `base`: %d stamped did_v2, %d with another stamp; %d (stamp, class) rows\n', ...
    nBaseV2 + nBaseOther, n, nBaseV2, nBaseOther, numel(rows));
[~, order] = sort(rowKeys);
for r = reshape(order, 1, [])
    if rows(r).with_base == 0
        continue;
    end
    fprintf('BASE CENSUS ROW: stamp=%s class=%s documents=%d with_base=%d base_keys=%s\n', ...
        rows(r).stamp, rows(r).class, rows(r).documents, rows(r).with_base, ...
        strjoin(reshape(rows(r).keys, 1, []), ','));
end
fprintf('BASE CENSUS: classes with no `base` on any document: %d rows, %d documents\n', ...
    sum([rows.with_base] == 0), sum([rows([rows.with_base] == 0).documents]));
verifyGreaterThan(testCase, n, 0, 'DENOMINATOR: the census read no document');
verifyEqual(testCase, sum([rows.documents]), n, 'DENOMINATOR: every stored document is counted');
verifyEqual(testCase, nBaseV2, 0, sprintf( ...
    'stored did_v2 document(s) carry a nested `base`: %s', strjoin(v2WithBase, ', ')));
end

function stored = storedBatch(result, bodies)
%STOREDBATCH The documents a database stores for RESULT, the fixture pipeline
%   run on BODIES: each document pass 1 passed through unchanged is replaced by
%   its v1 source, stamped did_v1 (did2.convert.carryUnchangedAsV1, the step
%   ndi.migrate.local and did2.convert.fromV1Database run before storing).
stored = reshape(result.migrated, 1, []);
if isfield(result, 'passthrough')
    [stored, report] = did2.convert.carryUnchangedAsV1(stored, result.passthrough, bodies);
    fprintf(['stored batch: %d documents; %d passed through pass 1, %d carried as v1, ' ...
        '%d changed later, %d absent at the end\n'], report.documents_inspected, ...
        report.passed_through_pass_one, report.carried_as_v1, ...
        report.changed_after_pass_one, report.absent_at_end);
end
end

function closeAndDelete(db, file)
try
    db.close();
catch
end
if isfile(file)
    delete(file);
end
end
