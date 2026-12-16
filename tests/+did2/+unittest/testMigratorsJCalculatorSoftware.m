function tests = testMigratorsJCalculatorSoftware
%TESTMIGRATORSJCALCULATORSOFTWARE A calculator output's `app` block becomes its software, through v1_to_v2.
%
%   TEAM-SIGN-OFF [software] (jess, 2026-08-06, did-schema
%   schemas/V_eta_tenet_audit.md:10): "the `app` mixin is replaced by a
%   `software` ENTITY (deduplicated by name+version) referenced from a
%   statement by `software_id`, with the run-specific os / interpreter details
%   in `execution_environment` on the interaction (R1). The class name stops
%   being copied into every calculator output."
%
%   These three tests were in testMigratorsJFileNavSoftware, whose other tests
%   were of the configuration shape (the filenavigator's `epoch_file_pattern`
%   fold) and went with it (did-schema did_v2_go_forward_class_audit.md, Jess
%   Haley, 2026-12-15 [configuration shape removed]); their subject is the
%   calculator's software, so they stay, moved here unchanged. Every test
%   drives did2.convert.v1_to_v2, not the migrator directly, so the body the
%   migrator sees is the one the pipeline hands it.
%
%   Until 2026-12-15 the file ran on the configuration set (did-schema
%   8f79be1d); these run on the loaded schema.
%
%   Run with:  results = runtests('did2.unittest.testMigratorsJCalculatorSoftware');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% v1_to_v2 disarms the TermRegistry strict mode for the call (T19: the check
% is for imports); a test that calls a migrator directly runs it the same way
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function testAppBlockBecomesSoftwareOnTheFullPipeline(testCase)
% THE REGRESSION TEST. This is the same fold testMigratorsJ.m:1707 asserts, run
% through v1_to_v2 instead of by direct call -- so universalRenames runs first and
% the migrator sees `app_name` / `app_version` rather than `name` / `version`.
% Before private/jSoftwareFromApp.m read both spellings this produced 2 bodies
% (leaf + anchor) with no software entity and no software_id edge, while
% execution_environment (whose fields are not renamed) filled in normally.
v1 = struct();
v1.document_class = struct('class_name', 'oridirtuning_calc', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'orientation_direction_tuning', 'class_version', '1.0.0'), ...
                      struct('class_name', 'tuning_fit', 'class_version', '1.0.0')]);
v1.depends_on = [ struct('name', 'element_id', 'value', 'neuron_9'), ...
                  struct('name', 'stimulus_tuningcurve_id', 'value', 'tc_9')];
v1.base = struct('id', 'oc_2', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
% EXACTLY the seven fields NDI's app template declares
% (ndi_common/database_documents/app.json on origin/main).
v1.app = struct('name', 'ndi.calc.vis.oridir', 'version', '1.2', ...
    'url', 'https://github.com/VH-Lab/NDI-matlab', 'os', 'Linux', ...
    'os_version', '22.04', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
% a setting the name table holds ([parameter names map by table], Jess Haley,
% 2026-10-27: a name outside it carries the document)
v1.oridirtuning_calc = struct('input_parameters', struct('independent_label', 'direction'));
% response_units EMPTY (the writers' real value); this test is about the app
% fold.
props = struct();
props.response_units = [];
v1.orientation_direction_tuning = struct( ...
    'properties', props, ...
    'tuning_curve', struct('direction', [0 90 180 270], 'mean', [10 2 9 3]), ...
    'vector', struct('orientation_preference', 47.5));

out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
names = classNames(out);
verifyTrue(testCase, any(strcmp(names, 'software')), ...
    ['no software entity was minted -- the app fold read a field name that ' ...
     'universalRenames had already rewritten']);
sw = out.migrated{find(strcmp(names, 'software'), 1)};
verifyEqual(testCase, sw.get('name'), 'ndi.calc.vis.oridir');
% #88: the version is a text_assertion about the software (see local_identifier)

% the dedup key the deferred second pass will merge on
verifyEqual(testCase, sw.get('local_identifier'), 'ndi.calc.vis.oridir@1.2');
% CHANGED 2026-12-11 ([software components are named as their repo calls
% them], Decided by Jess Haley, did-schema did_v2_go_forward_class_audit.md):
% the calculator is a component "part of" its program, the software named from
% app.url, which carries the url (entity.global_identifier, a plain string)
% and the version; before, the url rode on the one software entity
isProg = cellfun(@(d) strcmp(did2.unittest.helpers.classKey(d), 'software') ...
    && strcmp(d.get('name'), 'NDI-matlab'), out.migrated);
verifyEqual(testCase, nnz(isProg), 1, 'the program the calculator is part of');
prog = out.migrated{find(isProg, 1)};
verifyEqual(testCase, cellstr(prog.get(did2.unittest.helpers.renamedPath('entity', 'global_identifier'))), {'https://github.com/VH-Lab/NDI-matlab'});
isPart = cellfun(@(d) strcmp(did2.unittest.helpers.classKey(d), 'directed_relation'), out.migrated);
verifyGreaterThanOrEqual(testCase, nnz(isPart), 1, 'the component is part of its program');

leaf = out.migrated{find(strcmp(names, 'orientation_direction_tuning_calculation'), 1)};
verifyEqual(testCase, depValue(leaf.toStruct(), 'software_id'), did2.document.idOf(sw));
% run-specific details go to execution_environment on the interaction, NOT onto
% the software entity (the software's identity is name+version; the os it
% happened to run on is a fact about this run).
% #88: the os and interpreter are `software` entities the calculation names
verifyEqual(testCase, entityName(out, depValue(leaf.toStruct(), 'interpreter_id')), 'MATLAB');
verifyEqual(testCase, entityName(out, depValue(leaf.toStruct(), 'operating_system_id')), 'Linux');
% "The class name stops being copied into every calculator output": no app block
% survives on the migrated document.
verifyFalse(testCase, isfield(leaf.toStruct(), 'app'));
end

function testCalculatorWithNoAppBlockFoldsWithNoSoftware(testCase)
% UPDATED 2026-12-15 (was testCalculatorWithNoAppBlockFoldsWithItsMethodSoftware):
% [calculation with no app writes no software] (Jess Haley, 2026-12-15) replaces
% the software entity minted from the calculator's name: the document still
% folds, and mints no software, no OS and no interpreter. (DID-matlab #663,
% made in testMigratorsJFileNavSoftware, which this file's tests came from.)
% INVERTED AGAIN 2026-10-21 (was testCalculatorWithNoAppBlockMintsNoSoftware,
% itself an inversion of the pre-#88 behaviour). The reason it passed through
% -- #88's calculation REQUIRED an operating_system_id only `app.os` can supply
% -- is gone: the edge is OPTIONAL (Jess Haley, 2026-10-21
% [calculation-os-optional]). So a calculator output with no `app` block
% folds again, with a software entity minted from the calculator's name and
% no operating system (none is invented).
v1 = struct();
v1.document_class = struct('class_name', 'oridirtuning_calc', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'orientation_direction_tuning', 'class_version', '1.0.0'), ...
                      struct('class_name', 'tuning_fit', 'class_version', '1.0.0')]);
v1.depends_on = struct('name', 'element_id', 'value', 'neuron_9');
v1.base = struct('id', 'oc_3', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
% A curve, so there is a value to state: a calculator output with NO curve
% passes through for that reason alone (jCalculation: the value is required),
% which is not what this test is about.
v1.orientation_direction_tuning = struct('vector', struct('orientation_preference', 12), ...
    'tuning_curve', struct('direction', [0; 90; 180; 270], 'mean', [1; 5; 2; 4]));
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
names = classNames(out);
verifyFalse(testCase, any(strcmp(names, 'oridirtuning_calc')), ...
    'the document folds instead of passing through');
verifyEqual(testCase, sum(strcmp(names, 'software')), 0, ...
    'no software entity: none named after the calculator, no OS, no interpreter');
end


function testSoftwareIsNotDedupedInPassOne(testCase)
% Two outputs of the same calculator each mint their own software entity in
% pass 1; the dedup is a later batch pass. UPDATED for #88: the fixture states
% an operating system (a calculation requires one), so each output also mints
% an OS software entity; the assertion is about the APP software, picked by name.
a = calcBodyNamed('oc_a', 'ndi.calc.vis.oridir', '1.2');
b = calcBodyNamed('oc_b', 'ndi.calc.vis.oridir', '1.2');
a.app.os = 'Linux'; b.app.os = 'Linux';
% and a tuning curve: with none the required result value is empty and the
% calculator passes through, minting no software at all
% (testCalculatorWithNoCurvePassesThrough).
a.orientation_direction_tuning.tuning_curve = struct('direction', [0 90], 'mean', [3 4]);
b.orientation_direction_tuning.tuning_curve = struct('direction', [0 90], 'mean', [3 4]);
out = runJ({a, b});
verifyEmpty(testCase, out.quarantine);
sw = {};
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), 'software') ...
            && strcmp(out.migrated{k}.get('name'), 'ndi.calc.vis.oridir')
        sw{end+1} = out.migrated{k}; %#ok<AGROW>
    end
end
verifyEqual(testCase, numel(sw), 2);
verifyEqual(testCase, sw{1}.get('local_identifier'), 'ndi.calc.vis.oridir@1.2');
verifyEqual(testCase, sw{2}.get('local_identifier'), 'ndi.calc.vis.oridir@1.2');
verifyNotEqual(testCase, did2.document.idOf(sw{1}), did2.document.idOf(sw{2}));
end


% ===================== helpers =============================================

function out = runJ(v1)
%RUNJ The full pipeline at V_eta with validation OFF (transform assertions).
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end


function v1 = calcBodyNamed(docId, appName, appVersion)
%CALCBODYNAMED A minimal calculator output naming a program in its app block.
v1 = struct();
v1.document_class = struct('class_name', 'oridirtuning_calc', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'orientation_direction_tuning', 'class_version', '1.0.0'), ...
                      struct('class_name', 'tuning_fit', 'class_version', '1.0.0')]);
v1.depends_on = struct('name', 'element_id', 'value', 'neuron_9');
v1.base = struct('id', docId, 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.app = struct('name', appName, 'version', appVersion, 'url', '', ...
    'os', '', 'os_version', '', 'interpreter', '', 'interpreter_version', '');
v1.orientation_direction_tuning = struct('vector', struct('orientation_preference', 12));
end


function names = classNames(out)
names = cellfun(@(d) did2.unittest.helpers.classKey(d), out.migrated, ...
    'UniformOutput', false);
end


function v = depValue(b, name)
%DEPVALUE Read an edge off a RAW BODY STRUCT, accepting BOTH spellings.
%   universalRenames normalises v1's {name, value} to {name, document_id}
%   (universalRenames.m:372-380), so which one a body carries depends on where it
%   came from: a migrator that BUILT the edge still has `value`, an edge that
%   came through the rename has `document_id`. Precedence copied from
%   +did2/+validate/references.m:176-179.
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


function n = entityName(out, id)
% the entity.name of the document with base.id ID ('' when none)
n = '';
for k = 1:numel(out.migrated)
    if strcmp(did2.document.idOf(out.migrated{k}), id)
        e = did2.document.blockOf(out.migrated{k}, 'entity');
        if isfield(e, 'name'); n = char(e.name); end
        return;
    end
end
end

