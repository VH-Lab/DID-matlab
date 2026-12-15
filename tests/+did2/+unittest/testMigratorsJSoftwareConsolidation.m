function tests = testMigratorsJSoftwareConsolidation
%TESTMIGRATORSJSOFTWARECONSOLIDATION Brainstorm-J: ONE builder for `software`.
%
%   Item #25 (software follow-ups) had three copies of the `software` fold:
%
%     private/jSoftware.m            the R1 builder -- writes local_identifier
%     private/jSyncSoftware.m        syncrule/syncgraph -- did NOT write it
%     softwareEntity() inside
%       private/jMethodParameters.m  the settings classes -- did NOT write it
%
%   Two of the three omitted `software.local_identifier`, which is the dedup
%   HANDLE the deferred corpus-wide merge reads, so two thirds of the corpus's
%   software entities carried no handle. jSyncSoftware's own comment gave the
%   reason -- "jCalculation's software entities do not set it either" -- and that
%   had stopped being true: jCalculation folds through jSoftwareFromApp, which
%   calls jSoftware, which sets it. A justification that expired silently.
%
%   Both now delegate to jSoftware. This file pins the consolidation from the
%   OUTSIDE: it asserts what the emitted documents contain, so the assertions
%   survive any later re-arrangement of which helper calls which.
%
%   ---------------------------------------------------------------------
%   EVERY TEST HERE DRIVES did2.convert.v1_to_v2, NOT THE MIGRATOR DIRECTLY
%   ---------------------------------------------------------------------
%   Same reason as testMigratorsJFileNavSoftware.m, and it is not a stylistic
%   choice. did2.convert.universalRenames runs FIRST on the real pipeline and
%   rewrites `app.name` -> `app.app_name` / `app.version` -> `app.app_version`
%   (universalRenames.m:145-164). A direct call skips it, which is exactly how
%   the app -> software fold shipped reading a field name that no real document
%   has, minted no entity on any real document, and stayed green.
%
%   ---------------------------------------------------------------------
%   STATUS: NOT VERIFIED BY EXECUTION
%   ---------------------------------------------------------------------
%   There is no MATLAB in the authoring environment. No test in this file has
%   ever been run.
%
%   Run with:  results = runtests('did2.unittest.testMigratorsJSoftwareConsolidation');

tests = functiontests(localfunctions);
end

% ============ family 1: the sync cluster (was jSyncSoftware's own build) ====

function testSyncruleSoftwareCarriesTheDedupHandle(testCase)
% the configuration shape: this test's v1 rig is a fixture whose file kinds
% have no decided format term, so on a schema that retires the
% configuration classes ([DAQ setup is statements about the rig], [clock
% alignment setup is statements about the rigs], Jess Haley, 2026-12-10)
% they are not stated; it is tested on a schema that keeps them
% (did2.unittest.helpers.useConfigurationSchema), as testStatedRigs tests
% the stated shape
did2.unittest.helpers.useConfigurationSchema(testCase);
out = runJ(syncruleBody('ndi.time.syncrule.commonTriggersOverlappingEpochs'));
verifyEmpty(testCase, out.quarantine);
sw = firstOfClass(testCase, out, 'software');
verifyEqual(testCase, sw.get('name'), ...
    'ndi.time.syncrule.commonTriggersOverlappingEpochs');
verifyEqual(testCase, sw.get('local_identifier'), ...
    'ndi.time.syncrule.commonTriggersOverlappingEpochs');
cfg = firstOfClass(testCase, out, 'clock_alignment_configuration');
verifyEqual(testCase, depValue(cfg.toStruct(), 'software_id'), did2.document.idOf(sw));
end


function testSyncSoftwareVersionStaysEmptyAndTheHandleHasNoAtSign(testCase)
% the configuration shape: this test's v1 rig is a fixture whose file kinds
% have no decided format term, so on a schema that retires the
% configuration classes ([DAQ setup is statements about the rig], [clock
% alignment setup is statements about the rigs], Jess Haley, 2026-12-10)
% they are not stated; it is tested on a schema that keeps them
% (did2.unittest.helpers.useConfigurationSchema), as testStatedRigs tests
% the stated shape
did2.unittest.helpers.useConfigurationSchema(testCase);
% UPDATED for #88: a version is a text_assertion about the software, so "no
% version" is "no version assertion".
out = runJ(syncruleBody('ndi.time.syncrule.commonTriggersOverlappingEpochs'));
sw = firstOfClass(testCase, out, 'software');
verifyFalse(testCase, any(strcmp(classNames(out), 'assertion+text')));
verifyFalse(testCase, contains(sw.get('local_identifier'), '@'));
end


function testSyncSoftwareGlobalIdentifierStaysEmpty(testCase)
% the configuration shape: this test's v1 rig is a fixture whose file kinds
% have no decided format term, so on a schema that retires the
% configuration classes ([DAQ setup is statements about the rig], [clock
% alignment setup is statements about the rigs], Jess Haley, 2026-12-10)
% they are not stated; it is tested on a schema that keeps them
% (did2.unittest.helpers.useConfigurationSchema), as testStatedRigs tests
% the stated shape
did2.unittest.helpers.useConfigurationSchema(testCase);
out = runJ(syncruleBody('ndi.time.syncrule.randomPulses'));
sw = firstOfClass(testCase, out, 'software');
e = did2.document.blockOf(sw, 'entity');
f = did2.schema.renamedField('entity', 'global_identifier');
verifyTrue(testCase, ~isfield(e, f) || isempty(e.(f)));
end


function testSyncruleWithNoImplementationClassMintsNoSoftware(testCase)
% the configuration shape: this test's v1 rig is a fixture whose file kinds
% have no decided format term, so on a schema that retires the
% configuration classes ([DAQ setup is statements about the rig], [clock
% alignment setup is statements about the rigs], Jess Haley, 2026-12-10)
% they are not stated; it is tested on a schema that keeps them
% (did2.unittest.helpers.useConfigurationSchema), as testStatedRigs tests
% the stated shape
did2.unittest.helpers.useConfigurationSchema(testCase);
% No identity -> no entity AND no edge, rather than a `software` named '' with
% an edge pointing at it. An empty edge is INVISIBLE, not absent
% (+did2/+validate/references.m:90 skips empty edges), which is the mechanism
% behind the whole invented-empty-edge census.
out = runJ(syncruleBody(''));
verifyEmpty(testCase, out.quarantine);
names = classNames(out);
verifyFalse(testCase, any(strcmp(names, 'software')));
cfg = firstOfClass(testCase, out, 'clock_alignment_configuration');
verifyEqual(testCase, depValue(cfg.toStruct(), 'software_id'), '');
end

% ====== family 2: method_parameters (was jMethodParameters.softwareEntity) ==

function testSettingsSoftwareCarriesTheDedupHandleWithItsVersion(testCase)
% UPDATED for #88: the version is a text_assertion about the software entity.
out = runJ(extractionParamsBody('ndi.app.spikeextractor', '2.1'));
verifyEmpty(testCase, out.quarantine);
sw = firstOfClass(testCase, out, 'software');
verifyEqual(testCase, sw.get('name'), 'ndi.app.spikeextractor');
verifyEqual(testCase, sw.get('local_identifier'), 'ndi.app.spikeextractor@2.1');
ver = firstOfClass(testCase, out, 'assertion+text');
verifyEqual(testCase, depValue(ver.toStruct(), 'entity_id'), did2.document.idOf(sw));
verifyEqual(testCase, did2.unittest.helpers.valueCell(ver).text, '2.1');
mp = firstOfClass(testCase, out, 'method');
verifyEqual(testCase, depValue(mp.toStruct(), 'software_id'), did2.document.idOf(sw));
% [the pipeline carries the v1 id] (Jess Haley, 2026-12-02): the filter makes
% the settings a pipeline, whose group keeps the v1 id
kept = out.migrated(cellfun(@(d) strcmp(did2.document.idOf(d), 'sep_1'), out.migrated));
assertNumElements(testCase, kept, 1, 'one document keeps the v1 id');
verifyEqual(testCase, char(kept{1}.get('document_class.class_name')), 'entity', ...
    'the v1 id is the pipeline group''s');
verifyNotEqual(testCase, did2.document.idOf(mp), 'sep_1');
end


function testSettingsAppBlockReadsThePostRenameSpelling(testCase)
% universalRenames has already rewritten app.name -> app.app_name by the time
% this migrator runs. The fixture is built PRE-rename (as a v1 document is), so
% a fold that read only the bare spelling would mint nothing here -- and would
% still pass a direct-call test. That is the bug this whole file's harness
% choice exists to catch.
out = runJ(extractionParamsBody('ndi.app.spikeextractor', '2.1'));
names = classNames(out);
verifyTrue(testCase, any(strcmp(names, 'software')), ...
    ['no software entity was minted -- the app fold read a field name that ' ...
     'universalRenames had already rewritten']);
end

function testSettingsNamingTheRunEnvironmentAreCarriedAsV1(testCase)
% INVERTED 2026-10-26 (was testSettingsExecutionEnvironmentIsParkedNotDropped,
% which asserted the run environment was dropped from the method). [small
% unread settings] (1) (Jess Haley, 2026-10-26): `method` gains no OS or
% interpreter link (v2 records a run's environment on the calculation), so a
% settings document whose app block names one is carried whole as v1, and no
% software entity is minted for it.
v1 = extractionParamsBody('ndi.app.spikeextractor', '2.1');
v1.app.os = 'Linux';
v1.app.os_version = '22.04';
v1.app.interpreter = 'MATLAB';
v1.app.interpreter_version = '24.2';
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 1, 'one document: the v1 source');
verifyEqual(testCase, out.migrated{1}.get('document_class.class_name'), ...
    'spike_extraction_parameters');
verifyFalse(testCase, any(strcmp(classNames(out), 'software')));
end


function testSettingsWithNoSessionParksTheWholeAppBlock(testCase)
% UPDATED for #88: a document with no session id cannot be built (every V_eta
% document's session_id edge is required), so it is QUARANTINED by the builder
% rather than emitted with an invented session; no software is minted for it.
v1 = extractionParamsBody('ndi.app.spikeextractor', '2.1');
v1.base.session_id = '';
% [unknown v1 field carries the document] (Jess Haley, 2026-12-01): "only the
% tests about a missing session (`app.app name`, `app.app version`,
% `app.url`) turn the check off" -- with no session the app block is kept
% as name-only settings, which the check would refuse before the builder
% reaches the missing session
prev = did2.schema.cache.strictMode('TermRegistry', false);
restore = onCleanup(@() did2.schema.cache.strictMode('TermRegistry', prev));  %#ok<NASGU>
out = runJ(v1);
if did2.schema.cache.shared().sessionIsStated()
    % [session membership is stated, not stored] (Jess Haley, 2026-11-30):
    % no document stores a session, so the builder does not require one, and
    % a method and a software entity are kinds with no session membership
    % ([dataset-level documents have no session membership], Jess Haley,
    % 2026-12-10). The premise above (a required session_id edge) does not
    % hold: the document is not quarantined for a missing session.
    verifyEmpty(testCase, out.quarantine, 'no session is required where membership is stated');
    verifyNotEmpty(testCase, out.migrated);
    return;
end
verifyEmpty(testCase, out.migrated);
verifyEqual(testCase, numel(out.quarantine), 1);
verifyNotEmpty(testCase, regexp(out.quarantine(1).reason, 'SessionId', 'once'));
end


% ============ family 3: the calculator path must be UNCHANGED ==============

function testCalculatorNamelessAppStillYieldsAnExecutionEnvironment(testCase)
% An app block with no name still states the run's os and interpreter. UPDATED
% for #88: the calculation names them as `software` entities by
% operating_system_id / interpreter_id. UPDATED 2026-12-15 ([calculation with
% no app writes no software], Jess Haley; [software is the program at its
% version]: "A code name is not stored"): the app names no software, so no
% `software_id` is written (it was named after the calculator's code name,
% 'ndi.calc.vis.oridir'), and the run notes it once. The fixture now carries a tuning curve: with no curve the
% required result value is empty and the document passes through
% (testCalculatorWithNoCurvePassesThrough).
v1 = calcBody('', '');
v1.app.os = 'Linux';
v1.app.interpreter = 'MATLAB';
v1.orientation_direction_tuning.tuning_curve = struct('direction', [0 90], 'mean', [3 4]);
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
names = classNames(out);
verifyTrue(testCase, any(strcmp(names, 'software')));
leaf = out.migrated{find(strcmp(names, 'orientation_direction_tuning_calculation'), 1)};
s = leaf.toStruct();
verifyEqual(testCase, nameOf(out, depValue(s, 'operating_system_id')), 'Linux');
verifyEqual(testCase, nameOf(out, depValue(s, 'interpreter_id')), 'MATLAB');
verifyEmpty(testCase, depValue(s, 'software_id'), 'no software is named after a code class');
notes = out.summary.migration_notes;
verifyEqual(testCase, notes.calculation_software_not_recorded.count, 1);
verifyEqual(testCase, notes.calculation_software_not_recorded.by_class.oridirtuning_calc, 1);
end

function testCalculatorWithNoAppWritesNoSoftware(testCase)
% [calculation with no app writes no software] (Decided by Jess Haley,
% 2026-12-15; VH-Lab/DID-matlab#660): a v1 calculator document with no `app`
% block writes no `software_id` and no software entity, migrates otherwise,
% and leaves one 'calculation_software_not_recorded' note naming its id.
v1 = calcBody('', '');
v1 = rmfield(v1, 'app');
v1.orientation_direction_tuning.tuning_curve = struct('direction', [0 90], 'mean', [3 4]);
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
names = classNames(out);
verifyEqual(testCase, sum(strcmp(names, 'orientation_direction_tuning_calculation')), 1, ...
    sprintf('the calculation migrates (got: %s)', strjoin(names, ', ')));
verifyFalse(testCase, any(strcmp(names, 'software')), ...
    sprintf('no software entity is minted (got: %s)', strjoin(names, ', ')));
leaf = out.migrated{find(strcmp(names, 'orientation_direction_tuning_calculation'), 1)};
verifyEmpty(testCase, depValue(leaf.toStruct(), 'software_id'));
notes = out.summary.migration_notes;
verifyEqual(testCase, notes.calculation_software_not_recorded.count, 1);
verifyEqual(testCase, notes.calculation_software_not_recorded.ids, {'oc_9'});
verifyEqual(testCase, notes.calculation_software_not_recorded.details, ...
    {'its v1 document has no app block, so no software_id is written'});
end

function testCalculatorWithAnAppStillNamesItsSoftware(testCase)
% the with-`app` path is unchanged: the software comes from the app block and
% no 'calculation_software_not_recorded' note is left
v1 = calcBody('ndi.calc.vis.oridir_tuning', '1.2');
v1.app.url = 'https://github.com/VH-Lab/NDIcalc-vis-matlab';
v1.orientation_direction_tuning.tuning_curve = struct('direction', [0 90], 'mean', [3 4]);
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
names = classNames(out);
leaf = out.migrated{find(strcmp(names, 'orientation_direction_tuning_calculation'), 1)};
verifyNotEmpty(testCase, depValue(leaf.toStruct(), 'software_id'));
verifyFalse(testCase, isfield(out.summary, 'migration_notes') ...
    && isfield(out.summary.migration_notes, 'calculation_software_not_recorded'));
end


% ===================== fixtures ============================================

function out = runJ(v1)
%RUNJ The full pipeline at V_eta with validation OFF (transform assertions).
%   Validation is off deliberately: these are assertions about what the fold
%   PRODUCES. testMigratorsJFileNavSoftware.m owns the validating runs for the
%   `software` shape and they are not duplicated here.
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function v1 = syncruleBody(implClass)
% UPDATED for did-schema #88: a FILE-BASED rule (no device pair). A channel-based
% rule passes through on #88 (its DAQ system names cannot become an
% acquisition_system_id inside one document), so the software it would mint is
% exercised here on the rule shape that still folds. The implementation class
% is whatever the test passes; the software is named by it either way.
v1 = struct();
v1.document_class = struct('class_name', 'syncrule', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});   % the template declares none
v1.base = struct('id', 'sr_1', ...
    'session_id', '0000000000000000_0000000000000000', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.syncrule = struct('ndi_syncrule_class', implClass, ...
    'parameters', struct('number_fullpath_matches', 2));
end


function v1 = extractionParamsBody(appName, appVersion)
%EXTRACTIONPARAMSBODY A did_v1 `spike_extraction_parameters`.
%   Template: superclasses [base, app], NO depends_on key at all
%     git show origin/main:src/ndi/ndi_common/database_documents/apps/\
%         spikeextractor/spike_extraction_parameters.json
%   The app block carries EXACTLY the seven fields NDI's app template declares
%   (git show origin/main:src/ndi/ndi_common/database_documents/app.json), in
%   their PRE-rename spelling, because that is what a v1 document holds.
v1 = struct();
v1.document_class = struct('class_name', 'spike_extraction_parameters', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'app',  'class_version', '1.0.0')]);
% 2026-12-01: named, as ndi.app.spikeextractor names every extraction (its
% extraction name), and filter_low 0 as the template has it: the filter is a
% method step of a pipeline whose group needs the name, and the writer does
% not read filter_low ([spike extractor filter is a method], [multi-step
% methods are pipelines], Jess Haley, 2026-12-01); a nameless document or
% another filter_low is carried (carry-186, testMigratorsJMethodParams)
v1.base = struct('id', 'sep_1', 'session_id', 'sess_1', ...
    'name', 'default', 'datestamp', '2024-06-01T12:00:00.000Z');
% 2026-10-26: the run-environment four (os, os_version, interpreter,
% interpreter_version) are left empty: a settings document whose app block
% names them is carried whole as v1 ([small unread settings] (1), Jess Haley,
% 2026-10-26; testSettingsNamingTheRunEnvironmentAreCarriedAsV1).
v1.app = struct('name', appName, 'version', appVersion, ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', 'os', '', ...
    'os_version', '', 'interpreter', '', 'interpreter_version', '');
v1.spike_extraction_parameters = struct( ...
    'refractory_time', 0.002, 'spike_start_time', -0.001, ...
    'spike_end_time', 0.002, 'threshold_method', 'standard_deviation', ...
    'threshold_parameter', 4, 'threshold_sign', -1, ...
    'do_filter', 1, 'filter_type', 'cheby1high', 'filter_low', 0, ...
    'filter_high', 10000, 'filter_order', 4, 'filter_ripple', 0.8, ...
    'center_range_time', 0.0004, 'overlap', 0.5, 'read_time', 30);
end

function v1 = calcBody(appName, appVersion)
%CALCBODY A minimal calculator output, the jCalculation path.
v1 = struct();
v1.document_class = struct('class_name', 'oridirtuning_calc', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'orientation_direction_tuning', ...
                             'class_version', '1.0.0'), ...
                      struct('class_name', 'tuning_fit', 'class_version', '1.0.0')]);
v1.depends_on = struct('name', 'element_id', 'value', 'neuron_9');
v1.base = struct('id', 'oc_9', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.app = struct('name', appName, 'version', appVersion, 'url', '', ...
    'os', '', 'os_version', '', 'interpreter', '', 'interpreter_version', '');
v1.orientation_direction_tuning = struct('vector', ...
    struct('orientation_preference', 12));
end

% ===================== accessors ==========================================

function names = classNames(out)
names = cellfun(@(d) did2.unittest.helpers.classKey(d), out.migrated, ...
    'UniformOutput', false);
end

function doc = firstOfClass(testCase, out, className)
names = classNames(out);
idx = find(strcmp(names, className), 1);
verifyNotEmpty(testCase, idx, sprintf( ...
    'no %s document was emitted (got: %s)', className, strjoin(names, ', ')));
doc = out.migrated{idx};
end

function v = depValue(b, name)
%DEPVALUE Read an edge off a RAW BODY STRUCT, accepting BOTH spellings.
%   universalRenames normalises v1's {name, value} to {name, document_id}, so
%   which one a body carries depends on where it came from. Precedence copied
%   from +did2/+validate/references.m:176-179.
v = '';
if ~isstruct(b) || ~isfield(b, 'depends_on') || ~isstruct(b.depends_on)
    return;
end
for k = 1:numel(b.depends_on)
    d = b.depends_on(k);
    if ~isfield(d, 'name') || ~strcmp(d.name, name); continue; end
    if isfield(d, 'document_id') && ~isempty(d.document_id)
        v = char(d.document_id); return;
    elseif isfield(d, 'value') && ~isempty(d.value)
        v = char(d.value); return;
    end
end
end

function testCalculatorWithNoCurvePassesThrough(testCase)
% did-schema #88's result composite REQUIRES its value. A calculator output whose
% result block carries no curve has nothing to state there, so it passes through
% unchanged (never a quarantine, never an invented curve).
v1 = calcBody('', '');
v1.app.os = 'Linux';
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, classNames(out), {'oridirtuning_calc'});
verifyEqual(testCase, out.summary.unconverted_count, 1);
end

function testCalculatorWithNoCurvePassesThroughWithSummariesInTheValue(testCase)
% [tuning summaries in the value] (Decided by Jess Haley, 2026-11-10): on a
% schema copy that declares circular_statistics in tuning_curve.value, the
% calculator's `vector` (a summary, not a curve) does not count as a curve:
% the no-curve calculator still passes through unchanged, as above.
did2.unittest.helpers.tuningSummariesSchema(testCase);
testCalculatorWithNoCurvePassesThrough(testCase);
end


function n = nameOf(out, id)
n = '';
for k = 1:numel(out.migrated)
    if strcmp(did2.document.idOf(out.migrated{k}), id)
        e = did2.document.blockOf(out.migrated{k}, 'entity');
        if isfield(e, 'name'); n = char(e.name); end
        return;
    end
end
end
