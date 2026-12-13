function tests = testMigratorsJAppFold
%TESTMIGRATORSJAPPFOLD The `app` -> `software` fold on the migrators that BUILD
%   NEW BODIES: jrclust_clusters, kilosort_clusters, kiasort_clusters,
%   neuron_extracellular, vmspikefit (carried whole as v1, app block and all,
%   since 2026-12-05: [free-text fits by a table per fit], carry-200).
%
%   STATUS: NEVER EXECUTED. There is no MATLAB in the environment this file was
%   written in, so every assertion below is UNVERIFIED. Read it as a
%   specification of intended behaviour, not as a passing suite.
%   Run with:  results = runtests('did2.unittest.testMigratorsJAppFold');
%
%   Do NOT merge these into testMigratorsJ.m -- that file is being edited
%   concurrently. See "TESTS ELSEWHERE THAT MUST BE INVERTED" below for the two
%   assertions in it that this change breaks ON PURPOSE.
%
%   ---------------------------------------------------------------------
%   THE SILENT LOSS THIS CLOSES
%   ---------------------------------------------------------------------
%   A did_v1 document that declares the `app` superclass carries the identity of
%   the program that wrote it: app.name, app.version, app.url, plus the four
%   run-time os/interpreter fields. A migrator that PASSES ITS SOURCE THROUGH
%   keeps that block on the tombstone. A migrator that BUILDS NEW BODIES keeps
%   only what it copies -- and these five copied nothing, so the software
%   provenance of every document they convert was discarded.
%
%   NO COUNTER SAW IT. did2.validate.silentLoss counts empty edges, vacuous
%   fields and fragments; did2.validate.isFragment counts bodies that carry
%   almost nothing. A SOURCE BLOCK WITH NO SUCCESSOR is none of those three: the
%   emitted documents are complete and correct as far as they go.
%
%   ---------------------------------------------------------------------
%   THE `app` SUPERCLASS IS REAL ON ALL FIVE -- NDI origin/main, read 2026-08-10
%   ---------------------------------------------------------------------
%     apps/jrclust/jrclust_clusters.json      superclasses [ base, app ]
%     apps/kilosort/kilosort_clusters.json    superclasses [ base, app ]
%     apps/kiasort/kiasort_clusters.json      superclasses [ base, app ]
%     neuron/neuron_extracellular.json        superclasses [ base, app ]
%     apps/vhlab_voltage2firingrate/vmspikefit.json
%                                             superclasses [ base, epochid, app ]
%
%   ---------------------------------------------------------------------
%   WHY EVERY TEST DRIVES did2.convert.v1_to_v2 AND NOT THE MIGRATOR
%   ---------------------------------------------------------------------
%   Not a stylistic choice. did2.convert.universalRenames runs FIRST on the real
%   pipeline and rewrites `app.name` -> `app.app_name` and `app.version` ->
%   `app.app_version` (universalRenames.m:145-164). A direct migrator call skips
%   it -- which is exactly how the calculator fold shipped reading a field name
%   that no real document has, minted nothing on any real document, and stayed
%   green for weeks because testMigratorsJ.m:1707 calls the migrator directly.
%   So the fixtures below spell the app block AS NDI'S TEMPLATE SPELLS IT
%   (`name`, `version`), and the pipeline does the rename. A test that
%   hand-wrote `app_name` would re-create the original blind spot.
%
%   ---------------------------------------------------------------------
%   WHERE THE EDGE IS ALLOWED TO GO -- CHECKED, NOT ASSUMED
%   ---------------------------------------------------------------------
%   `software_id` is declared ONCE in the statement tier, on
%   `subject_interaction` (did-schema schemas/V_eta/stable/subject_interaction.json,
%   must_refer_to_document_class `software`), alongside the
%   `execution_environment` field. So a body may carry the edge only if
%   subject_interaction is in its chain:
%
%       count_observation  -> subject_observation -> subject_interaction   YES
%       score_observation  -> subject_observation -> subject_interaction   YES
%       sampled_body / opaque_body -> data_body -> data -> base            NO
%       session_relative_reference -> time_reference -> base                NO
%       subject -> entity -> base                                          NO
%       directed_relation -> relation -> base                              NO
%
%   testSoftwareIdIsDeclaredWhereWeHangIt below asserts that from the SCHEMA at
%   run time, so an invented edge cannot creep back in behind a passing fold.
%
%   ---------------------------------------------------------------------
%   RequireSession IS TRUE ON ALL FIVE, AND WHY THAT COSTS NOTHING
%   ---------------------------------------------------------------------
%   `base.session_id` is mustBeNonEmpty (schemas/V_eta/stable/base.json) and
%   v1_to_v2 quarantines the SOURCE when any body it produced fails, so an
%   unguarded mint can turn a clean fold into a loss. It takes nothing away
%   here: every body these five migrators already emit takes its session_id from
%   the same preBody.base.session_id, so a sessionless source was already going
%   to fail on those. The guard only makes it impossible for the NEW body to be
%   the reason. testNoSessionMintsNoSoftware pins it.
%
%   ---------------------------------------------------------------------
%   TWO RESIDUAL LOSSES ARE ASSERTED AS LOSSES, NOT PAPERED OVER
%   ---------------------------------------------------------------------
%   `neuron_extracellular` emits its score_observation only when
%   `quality_number` is a numeric scalar, and `vmspikefit` emits its
%   score_observation only when `fit_sse` is. WITHOUT that observation there is
%   no body in the emitted set that declares `software_id`, so the app block
%   still has nowhere typed to go. This file asserts the CURRENT behaviour
%   (no software document) rather than inventing a slot -- inventing an edge on
%   a class that does not declare it is the pattern that produced the
%   invented-empty-edge family. INVERT the two tests named
%   *StillHasNowhereToPutItsSoftware when the team gives those bodies a home.
%
%   ---------------------------------------------------------------------
%   TESTS ELSEWHERE THAT MUST BE INVERTED (not patched) BY WHOEVER LANDS THIS
%   ---------------------------------------------------------------------
%   tests/+did2/+unittest/testMigratorsJ.m  (line numbers as of 2026-08-10; that
%   file is being edited concurrently, so trust the FUNCTION NAMES over them)
%     testKilosortClustersFoldsToCountObservationPlusOpaqueBody   :2281, assert :2299
%         `verifyEqual(testCase, numel(out), 3)` -- its fixture carries
%         `body.app` (:2294), so the correct count is now 4.
%     testKiasortClustersFoldsToCountObservationPlusOpaqueBody    :2317, assert :2331
%         same assertion, same fixture (:2326), same correction.
%   Both assert the OLD arity, which encoded the drop. They were right about the
%   shape and wrong about the count, and were left untouched here only because
%   testMigratorsJ.m is being edited concurrently.
%
%   NOT AFFECTED, checked one by one: testJrclustClustersFoldsToCountObservation
%   (:2250), testNeuronExtracellularMintsDerivedSubject (:2550) and
%   testVmspikefitFoldsToResidualScore (:2712) all use fixtures with NO `app`
%   block, so their counts are unchanged BY THIS CHANGE.
%
%   AMENDED 2026-08-17, and the amendment is why the qualifier is there:
%   testNeuronExtracellularMintsDerivedSubject's count DID move, 4 -> 5, for an
%   unrelated reason -- the mean-waveform fold added a `count_assertion` for
%   `cluster_index` to every neuron_extracellular. Its `app` reasoning above is
%   unaffected; only the arity is. The two neuron tests in THIS file moved for
%   the same reason (5 -> 6 and 3 -> 4). testFixtureCorpus.m's
%   fx_kilosort_clusters / fx_kiasort_clusters DO carry `app` but assert only
%   0 quarantine / 0 orphans, which the extra entity does not disturb.
%
%   ---------------------------------------------------------------------
%   NOT COVERED HERE, DELIBERATELY: control_stimulus_ids
%   ---------------------------------------------------------------------
%   It is the sixth body-building migrator that drops an `app` block, and it is
%   the one case where the drop is NOT silent: `control_designation` is
%   `base`-only and declares no `software_id`, migrators_j/control_stimulus_ids.m
%   says so in its header ("deferred, tracked" item 2), and
%   testMigratorsJStimulusModel.m:307 ASSERTS the drop, citing the signed
%   stimulus plan's naming pass. Changing it is a team call on the schema, not a
%   migrator repair, so nothing here touches it.

tests = functiontests(localfunctions);
end

% ===================== harness =============================================

function out = runJ(v1)
%RUNJ The full pipeline at V_eta, validation OFF (transform assertions).
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function out = runJValidated(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
end

function names = classNames(out)
names = cell(1, numel(out.migrated));
for k = 1:numel(out.migrated)
    names{k} = did2.unittest.helpers.classKey(out.migrated{k});
end
end

function d = onlyClass(testCase, out, className)
d = [];
n = 0;
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), className)
        d = out.migrated{k};
        n = n + 1;
    end
end
assertEqual(testCase, n, 1, sprintf('expected exactly one %s document', className));
end

function tf = hasClass(out, className)
tf = any(strcmp(classNames(out), className));
end

function v = depValue(doc, name)
%DEPVALUE Read an edge tolerantly: `value` on a body a migrator built,
%   `document_id` once universalRenames has normalised it. Same precedence as
%   +did2/+validate/references.m.
v = '';
s = doc;
if isa(doc, 'did2.document'); s = doc.toStruct(); end
if ~isfield(s, 'depends_on') || isempty(s.depends_on); return; end
for k = 1:numel(s.depends_on)
    d = s.depends_on(k);
    if ~isfield(d, 'name') || ~strcmp(char(d.name), name); continue; end
    if isfield(d, 'document_id') && ~isempty(d.document_id)
        v = char(d.document_id);
    elseif isfield(d, 'value') && ~isempty(d.value)
        v = char(d.value);
    end
    return;
end
end

function app = ndiAppBlock()
%NDIAPPBLOCK The app block EXACTLY as NDI's template declares it and as
%   ndi.app.newdocument fills it (+ndi/app.m:105-113 -- 'app.name', 'app.version',
%   'app.url', 'app.os', 'app.os_version', 'app.interpreter',
%   'app.interpreter_version'). Spelled `name`/`version` on purpose: the rename
%   to app_name/app_version is universalRenames' job and must happen in the test,
%   not in the fixture.
app = struct('name', 'ndi.app.spikesorter', 'version', '1.4.2', ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', ...
    'os', 'GLNXA64', 'os_version', '5.15.0', ...
    'interpreter', 'MATLAB', 'interpreter_version', '9.13');
end

% ===================== fixtures ============================================

function v1 = sorterBody(className, dirField, withApp, sessionId)
%SORTERBODY kilosort_clusters / kiasort_clusters as NDI's templates declare
%   them: superclasses [base, app], one element_id edge, a session-relative
%   output directory and a curated-output MD5.
if nargin < 4; sessionId = 'sess_09'; end
v1 = struct();
v1.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'app',  'class_version', '1.0.0') ]);
v1.depends_on = struct('name', {'element_id'}, 'value', {'rec_sub_1'});
v1.base = struct('id', 'srt_1', 'session_id', sessionId, 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
if withApp; v1.app = ndiAppBlock(); end
blk = struct('curated_output_MD5_checksum', 'd41d8cd98f00b204e9800998ecf8427e');
blk.(dirField) = 'sorter_out/session1';
v1.(className) = blk;
end

function v1 = jrclustBody(withApp)
v1 = struct();
v1.document_class = struct('class_name', 'jrclust_clusters', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'app',  'class_version', '1.0.0') ]);
v1.depends_on = struct('name', {'element_id'}, 'value', {'rec_sub_1'});
v1.base = struct('id', 'jc_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
if withApp; v1.app = ndiAppBlock(); end
v1.jrclust_clusters = struct('res_mat_md5_checksum', ...
    'd41d8cd98f00b204e9800998ecf8427e');
v1.files = struct('file_list', {{'clusters.mat'}});
end

function v1 = neuronBody(withApp, withQuality)
v1 = struct();
v1.document_class = struct('class_name', 'neuron_extracellular', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'app',  'class_version', '1.0.0') ]);
v1.depends_on = struct('name', {'element_id'}, 'value', {'rec_sub_1'});
v1.base = struct('id', 'ne_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
if withApp; v1.app = ndiAppBlock(); end
blk = struct('cluster_index', 7, 'number_of_channels', 1);   % no waveform: the writers' 1 (a 4 would be carried as v1)
if withQuality; blk.quality_number = 3; end
v1.neuron_extracellular = blk;
end

function v1 = vmspikefitBody(withApp, withSse)
v1 = struct();
v1.document_class = struct('class_name', 'vmspikefit', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base',    'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid', 'class_version', '1.0.0'), ...
                      struct('class_name', 'app',     'class_version', '1.0.0') ]);
v1.depends_on = struct('name', {'element_id'}, 'value', {'rec_sub_1'});
v1.base = struct('id', 'vf_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.epochid = struct('epochid', 't00023');
if withApp; v1.app = ndiAppBlock(); end
blk = struct('fit_equation', 'exp2');
if withSse; blk.fit_sse = 3.25; end
v1.vmspikefit = blk;
end

% ===================== the schema-side guard ===============================

function testSoftwareIdIsDeclaredWhereWeHangIt(testCase)
% software_id is declared on #88's `interaction` (observation, manipulation,
% calculation), and on nothing the sorter folds hang it off besides that.
% UPDATED for #88: the class names are interaction / observation / data bodies /
% time references / entity / directed_relation.
cache = did2.schema.cache.shared();
for c = {'observation', 'calculation'}
    chain = [c, cache.superclasses(c{1})];
    verifyTrue(testCase, any(strcmp(chain, 'interaction')), ...
        sprintf('%s must reach interaction to carry software_id', c{1}));
end
for c = {'sampled_body', 'opaque_body', did2.unittest.helpers.timeClassName(), ...
         'entity', 'directed_relation'}
    chain = [c, cache.superclasses(c{1})];
    verifyFalse(testCase, any(strcmp(chain, 'interaction')), ...
        sprintf('%s does NOT declare software_id; nothing may hang it there', c{1}));
end
si = cache.getClass('interaction');
deps = si.depends_on;
if ~iscell(deps); deps = num2cell(deps); end
found = false;
for k = 1:numel(deps)
    if strcmp(char(deps{k}.name), 'software_id'); found = true; end
end
verifyTrue(testCase, found, 'interaction must declare software_id');
end


% ===================== kilosort / kiasort (via jSorterOutput) ==============

function testKilosortAppBecomesASoftwareEntityAndEdge(testCase)
% UPDATED for #88: the software is an `entity` of type software whose version
% is a text_assertion about it (`version number`).
% UPDATED 2026-10-21: the sorter output is a calculation with the `label` value
% kind (TEAM-SIGN-OFF [spike-sorter output] 2026-09-29; built after Jess
% Haley's [sorter input] / [sorter keys], 2026-10-21). A calculation also names
% the run's operating system and interpreter, so the app block yields THREE
% software entities (app, OS, interpreter), each with a version assertion:
% 9 bodies = calc + body + anchor + 3 software + 3 versions.
out = runJ(sorterBody('kilosort_clusters', 'kilosort_directory', true));
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 9);
sw = softwareNamed(testCase, out, 'ndi.app.spikesorter');
verifyEqual(testCase, sw.get('name'), 'ndi.app.spikesorter');
verifyEqual(testCase, sw.get('local_identifier'), 'ndi.app.spikesorter@1.4.2');
ver = versionOf(testCase, out, did2.document.idOf(sw));
verifyEqual(testCase, ver.get('variable').name, 'version number');
verifyEqual(testCase, did2.unittest.helpers.valueCell(ver).text, '1.4.2');
verifyEqual(testCase, did2.unittest.helpers.sessionRead(sw, depValue(sw, 'session_id')), 'sess_09');
obs = onlyClass(testCase, out, 'calculation+label');
verifyEqual(testCase, depValue(obs, 'software_id'), did2.document.idOf(sw));
verifyEqual(testCase, did2.document.idOf(obs), 'srt_1');            % id still preserved
verifyEqual(testCase, depValue(obs, 'entity_id'), 'rec_sub_1');
end


function testKilosortExecutionEnvironmentIsCarried(testCase)
% INVERTED AGAIN 2026-10-21. On #88 an operating system and interpreter have a
% slot only on a CALCULATION (operating_system_id / interpreter_id); while the
% sorter output was an observation they were not carried, and this asserted
% their absence. The sorter output is now a calculation (TEAM-SIGN-OFF
% [spike-sorter output] 2026-09-29), so the loss closes: both are software
% entities named by the run's edges. Still nothing invents a third home.
out = runJ(sorterBody('kilosort_clusters', 'kilosort_directory', true));
obs = onlyClass(testCase, out, 'calculation+label');
verifyEqual(testCase, depValue(obs, 'operating_system_id'), ...
    did2.document.idOf(softwareNamed(testCase, out, 'GLNXA64')));
verifyEqual(testCase, depValue(obs, 'interpreter_id'), ...
    did2.document.idOf(softwareNamed(testCase, out, 'MATLAB')));
verifyFalse(testCase, hasClass(out, 'runtime_environment'));
s = obs.toStruct();
verifyFalse(testCase, isfield(did2.document.blockOf(s, 'interaction'), 'execution_environment'));
end


function testKilosortUrlRidesOnTheEntityGlobalIdentifier(testCase)
% UPDATED for #88: a global identifier is a plain string (the URL itself).
out = runJ(sorterBody('kilosort_clusters', 'kilosort_directory', true));
sw  = softwareNamed(testCase, out, 'ndi.app.spikesorter');
gid = cellstr(sw.get(did2.unittest.helpers.renamedPath('entity', 'global_identifier')));
verifyEqual(testCase, gid, {'https://github.com/VH-Lab/NDI-matlab'});
end


function testKiasortFoldsTheSameWay(testCase)
% Sibling class, same helper (private/jSorterOutput.m). Asserted separately
% because "the sibling is covered by the other test" is how a divergence hides.
out = runJ(sorterBody('kiasort_clusters', 'kiasort_directory', true));
verifyEmpty(testCase, out.quarantine);
sw  = softwareNamed(testCase, out, 'ndi.app.spikesorter');
obs = onlyClass(testCase, out, 'calculation+label');
verifyEqual(testCase, depValue(obs, 'software_id'), did2.document.idOf(sw));
% INVERTED 2026-10-29 from method term 'kiasort': [method terms are general]
% (Jess Haley, 2026-10-26, did-schema V_eta_go_forward_class_audit.md) -- the
% method term is wikidata:Q2003571 "Spike sorting"; the sorter is the software.
verifyEqual(testCase, char(obs.get('method.term.node')), 'wikidata:Q2003571');
end

function testSorterObservationValueIsInItsOpaqueBody(testCase)
% did-schema data_body AMENDMENT 5 (rule value_inline_or_body): the sorter's
% count observation has no inline value, so data_body is true; the body is an
% opaque_body, whose format term is the encoding, so no data_type (Jess Haley,
% 2026-10-21).
out = runJ(sorterBody('kilosort_clusters', 'kilosort_directory', true));
verifyEmpty(testCase, out.quarantine);
obs = onlyClass(testCase, out, 'calculation+label');
verifyTrue(testCase, did2.unittest.helpers.valueIsExternal(obs));
s = obs.toStruct();
verifyFalse(testCase, isfield(did2.document.blockOf(s, 'value'), 'data_type') && ~isempty(did2.document.blockOf(s, 'value').data_type));
onlyClass(testCase, out, 'opaque_body');
end

function testSorterWithoutAnAppBlockNamesTheSorterAsItsSoftware(testCase)
% INVERTED 2026-10-21 (was testSorterWithoutAnAppBlockIsUnchanged: 3 bodies, no
% software). A calculation REQUIRES its calculator (`software_id`, rule
% require_inherited), so with no app block the software is the sorter by name,
% as jCalculation does for any calculator with no app block -- no version, no
% OS, no interpreter invented. 4 bodies: calc + body + anchor + software.
out = runJ(sorterBody('kilosort_clusters', 'kilosort_directory', false));
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 4);
sw = softwareNamed(testCase, out, 'kilosort');
obs = onlyClass(testCase, out, 'calculation+label');
verifyEqual(testCase, depValue(obs, 'software_id'), did2.document.idOf(sw));
verifyEmpty(testCase, depValue(obs, 'operating_system_id'));
verifyEmpty(testCase, depValue(obs, 'interpreter_id'));
verifyFalse(testCase, hasClass(out, 'assertion+text'), 'no version is invented');
end


function testNoSessionMintsNoSoftware(testCase)
% UPDATED for #88: every V_eta document carries a session_id edge and the
% statement needs a session time reference, so a sorter document with NO
% session id cannot fold at all. It is QUARANTINED with the reason named
% (jSessionAnchor), not emitted with an invented session -- and no software is
% minted for it.
out = runJ(sorterBody('kilosort_clusters', 'kilosort_directory', true, ''));
verifyFalse(testCase, hasClass(out, 'software'));
verifyEmpty(testCase, out.migrated);
verifyEqual(testCase, numel(out.quarantine), 1);
verifyNotEmpty(testCase, regexp(out.quarantine(1).reason, 'no session id', 'once'));
end


function testKilosortFoldValidates(testCase)
out = runJValidated(sorterBody('kilosort_clusters', 'kilosort_directory', true));
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 9);   % 5 before 2026-10-21: see above
end


% ===================== jrclust_clusters ====================================

function testJrclustAppBecomesASoftwareEntityAndEdge(testCase)
% UPDATED for #88: the .mat is an opaque body; the software carries a version
% assertion; os/interpreter have no slot on an observation (see above).
out = runJ(jrclustBody(true));
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 9);   % 5 before 2026-10-21: + OS, interpreter
verifyTrue(testCase, hasClass(out, 'opaque_body'));
sw  = softwareNamed(testCase, out, 'ndi.app.spikesorter');
obs = onlyClass(testCase, out, 'calculation+label');
verifyEqual(testCase, depValue(obs, 'software_id'), did2.document.idOf(sw));
verifyEqual(testCase, did2.document.idOf(obs), 'jc_1');             % id still preserved
end


function testJrclustWithoutAnAppBlockNamesJrclustAsItsSoftware(testCase)
% INVERTED 2026-10-21 (was testJrclustWithoutAnAppBlockIsUnchanged): a
% calculation requires its software; with no app block it is 'jrclust'.
out = runJ(jrclustBody(false));
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 4);
sw = softwareNamed(testCase, out, 'jrclust');
verifyEqual(testCase, depValue(onlyClass(testCase, out, 'calculation+label'), 'software_id'), ...
    did2.document.idOf(sw));
end

% ===================== neuron_extracellular ================================

function testNeuronExtracellularHangsSoftwareOnTheQualityObservation(testCase)
% INVERTED 2026-10-21 (did-schema #73 review item 48, signed
% [spatial_transcriptomics_family]): every statement about the unit is a
% CALCULATION, so each names the app's software and the run's OS and
% interpreter. The name is kept for history.
out = runJ(neuronBody(true, true));
verifyEmpty(testCase, out.quarantine);
sw = softwareNamed(testCase, out, 'ndi.app.spikesorter');
qcalc = onlyClass(testCase, out, 'calculation+score');
verifyEqual(testCase, depValue(qcalc, 'software_id'), did2.document.idOf(sw));
verifyNotEmpty(testCase, depValue(qcalc, 'operating_system_id'));
verifyNotEmpty(testCase, depValue(qcalc, 'interpreter_id'));
cidx = onlyClass(testCase, out, 'calculation+label');
verifyEqual(testCase, depValue(cidx, 'software_id'), did2.document.idOf(sw));
% [neuron uses the sorted unit's cell] (Jess Haley, 2026-10-27): no unit entity
% and no derived_from are minted, so nothing but the calculations names it
verifyFalse(testCase, hasClass(out, 'cell'));
verifyFalse(testCase, hasClass(out, 'directed_relation'));
verifyFalse(testCase, hasClass(out, 'observation+score'));
end


function testNeuronExtracellularWithoutQualityStillHasNowhereToPutItsSoftware(testCase)
% INVERTED 2026-10-21, as this test asked to be "when the team gives those
% bodies a home": item 48 makes the cluster index a label CALCULATION, which
% declares software_id, so a unit with neither a quality number nor a waveform
% still names its software. The name is kept for history.
out = runJ(neuronBody(true, false));
verifyEmpty(testCase, out.quarantine);
verifyFalse(testCase, hasClass(out, 'calculation+score'));
verifyFalse(testCase, hasClass(out, 'calculation+voltage'));
sw = softwareNamed(testCase, out, 'ndi.app.spikesorter');
cidx = onlyClass(testCase, out, 'calculation+label');
verifyEqual(testCase, depValue(cidx, 'software_id'), did2.document.idOf(sw));
end

% ===================== vmspikefit ==========================================

function testVmspikefitIsCarriedWithItsAppBlock(testCase)
% INVERTED 2026-12-05 (was testVmspikefitHangsSoftwareOnTheResidualObservation,
% which pinned the model_fit calculation and its three software entities).
% Decided by Jess Haley, 2026-12-04 [free-text fits by a table per fit]
% (did-schema did_v2_go_forward_class_audit.md, did-schema #478): "a fit
% outside the table (every `vmspikefit` until a writer is found) is carried as
% v1 and counted". The fit is carried whole as v1, so its `app` block is kept
% on the carried document itself (nothing to fold, nothing lost): ONE
% document, stamped did_v1, id kept, the app block as v1 wrote it, no software
% entity minted, counted under carry-200.
v1 = vmspikefitBody(true, true);
out = runJ(v1);
verifyCarriedUnderCarry200(testCase, v1, out);
end


function testVmspikefitWithoutSseIsCarriedToo(testCase)
% INVERTED 2026-12-05 (was testVmspikefitWithoutSseStillHasNowhereToPutItsSoftware):
% with no SSE the fit is carried the same way, carry-200.
v1 = vmspikefitBody(true, false);
out = runJ(v1);
verifyCarriedUnderCarry200(testCase, v1, out);
verifyFalse(testCase, hasClass(out, 'observation+score'));
end


function testVmspikefitCarryIsNotQuarantinedUnderValidation(testCase)
% REPLACED 2026-12-05 (was testVmspikefitFoldValidates, 8 documents): with
% validation on, the carried fit is counted, not quarantined.
v1 = vmspikefitBody(true, true);
out = runJValidated(v1);
verifyCarriedUnderCarry200(testCase, v1, out);
end


function verifyCarriedUnderCarry200(testCase, v1, out)
verifyEmpty(testCase, out.quarantine);
assertEqual(testCase, numel(out.migrated), 1, strjoin(classNames(out), ', '));
d = out.migrated{1};
verifyEqual(testCase, char(d.get('document_class.schema_version')), 'did_v1');
verifyEqual(testCase, char(d.get('document_class.class_name')), 'vmspikefit');
verifyEqual(testCase, char(did2.document.idOf(d)), char(v1.base.id), 'id kept');
verifyEqual(testCase, jsonencode(d.get('app')), jsonencode(v1.app), ...
    'the app block is carried as v1 wrote it');
verifyEqual(testCase, jsonencode(d.get('vmspikefit')), jsonencode(v1.vmspikefit));
verifyEqual(testCase, jsonencode(d.get('epochid')), jsonencode(v1.epochid), ...
    'the epoch string is carried');
verifyFalse(testCase, hasClass(out, 'calculation+model_fit'));
verifyFalse(testCase, hasClass(out, 'entity'), 'no software entity is minted for a carry');
notes = out.summary.migration_notes;
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry is noted');
verifyEqual(testCase, notes.carried_as_v1.count, 1);
verifyEqual(testCase, notes.carried_as_v1.register_rows, {'carry-200'});
verifyTrue(testCase, startsWith(notes.carried_as_v1.details{1}, ...
    '[carry-200] needs_mapping: '), notes.carried_as_v1.details{1});
end


% ===================== the rename trap, pinned =============================

function testTheFoldReadsTheV1AppSpelling(testCase)
% THE REGRESSION TEST FOR THE BUG THAT MADE THIS FOLD EMIT NOTHING FOR WEEKS
% (a rename pass rewrote app.name -> app.app_name and the fold read one
% spelling). The rename pass is deleted ([migrators read raw v1]): the fold
% reads the v1 document as v1 writes it, `app.name`.
v1 = sorterBody('kilosort_clusters', 'kilosort_directory', true);
verifyTrue(testCase, isfield(v1.app, 'name'), ...
    'the fixture must carry v1''s app.name -- if not, this test is vacuous');
verifyFalse(testCase, isfield(v1.app, 'app_name'));

out = runJ(v1);
sw  = softwareNamed(testCase, out, 'ndi.app.spikesorter');
verifyEqual(testCase, sw.get('name'), 'ndi.app.spikesorter');
end

function d = softwareNamed(testCase, out, name)
%SOFTWARENAMED The one software entity named NAME (several software entities
%   are normal on a calculation: its program, OS and interpreter).
d = [];
k = 0;
for i = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{i}), 'software') ...
            && strcmp(entityNameOf(out.migrated{i}), name)
        d = out.migrated{i};
        k = k + 1;
    end
end
assertEqual(testCase, k, 1, sprintf('expected exactly one software named %s', name));
end

function d = versionOf(testCase, out, entityId)
%VERSIONOF The one text assertion about ENTITYID.
d = [];
k = 0;
for i = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{i}), 'assertion+text') ...
            && strcmp(depValue(out.migrated{i}, 'entity_id'), entityId)
        d = out.migrated{i};
        k = k + 1;
    end
end
assertEqual(testCase, k, 1, 'expected exactly one version assertion');
end

function n = entityNameOf(d)
n = '';
if strcmp(d.get('document_class.class_name'), 'entity')
    e = did2.document.blockOf(d, 'entity');
    if isfield(e, 'name'); n = char(e.name); end
end
end
