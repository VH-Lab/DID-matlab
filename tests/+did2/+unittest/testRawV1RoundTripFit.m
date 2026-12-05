function tests = testRawV1RoundTripFit
%TESTRAWV1ROUNDTRIPFIT The curve fits read as raw v1, and their round trip:
%   fitcurve, vmspikefit.
%
%   Decided by Jess Haley, 2026-10-26 (did-schema
%   V_eta_go_forward_class_audit.md): [migrators read raw v1], [migration
%   reliability practices] (a), [renames carry is temporary]; 2026-10-27 [fit
%   classes kept; session list rebuilt] (both keep their target, a
%   `calculation` with value kind `model_fit`), [fields outside the template
%   are malformed] (carry-100).
%
%   THE v1 DOCUMENTS are built from NDI's templates at the locked NDI-matlab
%   `main` (441530d; tests/+did2/fixtures/ndi_templates, copied verbatim):
%     fitcurve    data/fitcurve.json + base.json
%     vmspikefit  apps/vhlab_voltage2firingrate/vmspikefit.json + base.json +
%                 epochid.json + app.json
%   NEITHER HAS A WRITER at that `main` (vmspikefit's, vhlab_voltage2firingrate,
%   is in no repository we hold) and no corpus of the four zips holds one, so
%   the fixtures are the templates with every field set, as a writer would set
%   it. A fitcurve has a subject only when it names one, which its template
%   does not: the fixture adds `element_id`; the bare template is carried
%   (carry-136).
%
%   EVERY FIT IS CARRIED TODAY (INVERTED 2026-12-05: these tests used to
%   assert the `model_fit` calculation and its round trip through the
%   inverse). Decided by Jess Haley, 2026-12-04 [free-text fits by a table per
%   fit] and 2026-12-05 [fitcurve carried until its table] (did-schema
%   did_v2_go_forward_class_audit.md, did-schema #478): until a table maps a
%   fit type, a fit with a subject is carried whole as v1 and counted, under
%   carry-199 (fitcurve) or carry-200 (vmspikefit), `needs_mapping`; no table
%   exists yet. A fit with no subject is still carried under carry-136 /
%   carry-137, checked first. The round trip of a carry is the carry itself:
%   nothing is lost.
%
%   (Before 2026-12-05 the conversion lost two fields, listed here as KNOWN
%   FINDINGS: fitcurve.fit_data.output_number_examples and, for vmspikefit,
%   epochid.epochid. A carried fit loses neither; the tests below assert it.)
%
%   A FIT THAT NAMES NO SUBJECT is about what its input is about (Decided by
%   Jess Haley, 2026-11-10 [a fit is about its input's subject]): the
%   migration follows its input edge (`fit_example_data_id` for fitcurve,
%   `fit_input_id` for vmspikefit) to that document and takes its subject
%   (did2.convert.fitInputSubjects); when the chain names none it is carried
%   as before (carry-136, carry-137), never given the session. The inputs here
%   are fits built from the same templates, the first naming its subject in
%   `element_id`. A fit whose input gives it a subject now reaches the
%   table check and is carried under carry-199 / carry-200, NOT carry-136 /
%   carry-137: which row its note cites is how these tests see that the
%   input's subject was found.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== fitcurve ========================================

function testFitcurveIsSwitched(testCase)
verifyTrue(testCase, any(strcmp(did2.convert.rawV1Classes(), 'fitcurve')));
out = runRaw(writerFitcurve('fc_1'));
verifyEqual(testCase, out.summary.legacy_ndi_document.bodies_read_raw_v1, 1);
end

function testAFitcurveWithASubjectIsCarriedUntilItsTable(testCase)
% INVERTED 2026-12-05 (was testAFitcurveWithASubjectConvertsAndRoundTrips).
% [fitcurve carried until its table] (Jess Haley, 2026-12-05): no table maps a
% fit type yet, so a fitcurve WITH a subject is carried whole as v1 under
% carry-199 (`needs_mapping`), id kept, stamped did_v1, counted; the round
% trip of the carry loses nothing (fit_data.output_number_examples included).
for withApp = [false true]
    v1 = writerFitcurve('fc_1', withApp);
    label = sprintf('fitcurve (app named: %d)', withApp);
    out = verifyCarriedUntilItsTable(testCase, {v1}, 'carry-199', label);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, r.carried, label);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, label, {});
end
end

function testTheBareFitcurveTemplateIsCarried(testCase)
% the template states no subject: carried whole as v1 (carry-136), as before
v1 = did2.unittest.helpers.ndiDocument('fitcurve', 'Id', 'fc_t');
v1 = jsondecode(jsonencode(v1));
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
verifyTrue(testCase, carried, 'carried as the untouched v1 source');
verifyTrue(testCase, contains(notes, '[carry-136] '), notes);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'fitcurve (template)', {});
end

function testAFieldOutsideTheFitcurveTemplateCarriesIt(testCase)
v1 = writerFitcurve('fc_x');
v1.fitcurve.fit_rsquared = 0.9;
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: fitcurve.fit_rsquared');
% an `app` block is read (jModelFit names the run's software from it,
% testMigratorsJ testFitcurveFoldsToResidualScore); a field outside app.json
% carries the document
v1 = writerFitcurve('fc_x', true);
v1.app.license = 'MIT';
verifyCarried(testCase, v1, 'app.license');
v1 = did2.unittest.helpers.setDependency(writerFitcurve('fc_x'), 'stimulus_presentation_id', 'sp_1');
verifyCarried(testCase, v1, 'depends_on(stimulus_presentation_id)');
end

% ===================== vmspikefit ======================================

function testVmspikefitIsSwitched(testCase)
verifyTrue(testCase, any(strcmp(did2.convert.rawV1Classes(), 'vmspikefit')));
out = runRaw(writerVmspikefit('vf_1', false));
verifyEqual(testCase, out.summary.legacy_ndi_document.bodies_read_raw_v1, 1);
end

function testAVmspikefitIsCarriedUntilItsTable(testCase)
% INVERTED 2026-12-05 (was testAVmspikefitConvertsAndRoundTrips).
% [free-text fits by a table per fit] (Jess Haley, 2026-12-04): "a fit outside
% the table (every `vmspikefit` until a writer is found) is carried as v1 and
% counted": carry-200 (`needs_mapping`), id kept, stamped did_v1; the round
% trip of the carry loses nothing (epochid.epochid included).
for withApp = [false true]
    v1 = writerVmspikefit('vf_1', withApp);
    label = sprintf('vmspikefit (app named: %d)', withApp);
    out = verifyCarriedUntilItsTable(testCase, {v1}, 'carry-200', label);
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, r.carried, label);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, label, {});
end
end

function testTheBareVmspikefitTemplateIsCarried(testCase)
% the template's element_id is empty: no subject, carried whole as v1
% (carry-137), as before
v1 = did2.unittest.helpers.ndiDocument('vmspikefit', 'Id', 'vf_t');
v1 = jsondecode(jsonencode(v1));
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
verifyTrue(testCase, carried, 'carried as the untouched v1 source');
verifyTrue(testCase, contains(notes, '[carry-137] '), notes);
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyTrue(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'vmspikefit (template)', {});
end

function testAFieldOutsideTheVmspikefitTemplateCarriesIt(testCase)
v1 = writerVmspikefit('vf_x', false);
v1.vmspikefit.fit_rsquared = 0.9;
verifyCarried(testCase, v1, '[carry-100] malformed: outside the NDI template, unplaced: vmspikefit.fit_rsquared');
v1 = writerVmspikefit('vf_x', true);
v1.app.license = 'MIT';
verifyCarried(testCase, v1, 'app.license');
v1 = did2.unittest.helpers.setDependency(writerVmspikefit('vf_x', false), 'stimulus_presentation_id', 'sp_1');
verifyCarried(testCase, v1, 'depends_on(stimulus_presentation_id)');
end

% ===================== a fit about its input's subject =================

function testAFitcurveWithNoSubjectIsAboutItsInputsSubject(testCase)
% UPDATED 2026-12-05: the fit is about its input's subject, so it is not
% carried for want of one (carry-136); with a subject it reaches the table
% check and is carried under carry-199 ([fitcurve carried until its table]).
a = writerFitcurve('fc_a');
b = fitcurveAbout('fc_b', 'fc_a');
out = verifyCarriedUntilItsTable(testCase, {b, a}, 'carry-199', 'fc_b');
verifyWholeBatch(testCase, {b, a}, out, {'fc_b', 'fc_a'});
end

function testAVmspikefitWithNoSubjectIsAboutItsInputsSubject(testCase)
% UPDATED 2026-12-05: as above; a vmspikefit with a subject is carried under
% carry-200 ([free-text fits by a table per fit]), not carry-137
a = writerFitcurve('fc_a');
v = writerVmspikefit('vf_b', false);
v = did2.unittest.helpers.setDependency(v, 'fit_input_id', 'fc_a');
v = did2.unittest.helpers.setDependency(v, 'element_id', '');
v = jsondecode(jsonencode(v));
out = verifyCarriedUntilItsTable(testCase, {v, a}, 'carry-200', 'vf_b');
verifyEqual(testCase, carryRowsOf(out, 'fc_a'), {'carry-199'}, 'fc_a');
verifyWholeBatch(testCase, {v, a}, out, {'vf_b', 'fc_a'});
end

function testTheInputChainIsFollowed(testCase)
% fc_c -> fc_b (names no subject) -> fc_a (names its element). UPDATED
% 2026-12-05: every fit of the chain has a subject, so none is carried under
% carry-136; each is carried under carry-199 until a table maps its fit type
a = writerFitcurve('fc_a');
b = fitcurveAbout('fc_b', 'fc_a');
c = fitcurveAbout('fc_c', 'fc_b');
out = verifyCarriedUntilItsTable(testCase, {c, b, a}, 'carry-199', 'fc_c');
verifyEqual(testCase, carryRowsOf(out, 'fc_b'), {'carry-199'}, 'fc_b');
verifyEqual(testCase, carryRowsOf(out, 'fc_a'), {'carry-199'}, 'fc_a');
verifyWholeBatch(testCase, {c, b, a}, out, {'fc_c', 'fc_b', 'fc_a'});
end

function testAFitWhoseInputNamesNoSubjectIsCarried(testCase)
% the input is not in the batch; the input names no subject and has no input
% of its own; a cycle
cases = { ...
    {fitcurveAbout('fc_b', 'fc_missing')}, 'input_not_in_batch'; ...
    {fitcurveAbout('fc_b', 'fc_n'), fitcurveAbout('fc_n', '')}, 'chain_names_none'; ...
    {fitcurveAbout('fc_b', 'fc_y'), fitcurveAbout('fc_y', 'fc_b')}, 'cycle'};
for k = 1:size(cases, 1)
    [batch, why] = cases{k, :};
    [carried, notes, out] = did2.unittest.helpers.carryNote(batch);
    verifyEmpty(testCase, out.quarantine, why);
    verifyTrue(testCase, carried, [why ': carried as the untouched v1 source']);
    verifyTrue(testCase, contains(notes, '[carry-136] '), notes);
    verifyTrue(testCase, contains(notes, ['(' why ')']), notes);
end
end

function testAFitIsNeverAboutTheSession(testCase)
% an input chain ending at a session gives no subject: carried
sess = did2.unittest.helpers.ndiDocument('session', 'Id', 'sess_1');
sess = jsondecode(jsonencode(sess));
[carried, notes] = did2.unittest.helpers.carryNote({fitcurveAbout('fc_b', 'sess_1'), sess});
verifyTrue(testCase, carried, 'carried as the untouched v1 source');
verifyTrue(testCase, contains(notes, '(session)'), notes);
end

function testFitInputSubjectsReadsWhatTheInputIsAbout(testCase)
% the index directly: an element or a subject is itself, a document naming a
% subject gives it, a session gives none
elem = struct('document_class', struct('class_name', 'element'), ...
    'base', struct('id', 'el_1'), 'depends_on', struct('name', 'subject_id', 'value', 'sub_1'));
subj = struct('document_class', struct('class_name', 'subject'), 'base', struct('id', 'sub_1'));
sess = struct('document_class', struct('class_name', 'session'), 'base', struct('id', 'se_1'));
other = struct('document_class', struct('class_name', 'stimulus_response_scalar'), ...
    'base', struct('id', 'sr_1'), 'depends_on', struct('name', 'element_id', 'value', 'el_1'));
onSession = struct('document_class', struct('class_name', 'stimulus_response_scalar'), ...
    'base', struct('id', 'sr_2'), 'depends_on', struct('name', 'subject_id', 'value', 'se_1'));
fits = {};
for t = {'el_1', 'sub_1', 'se_1', 'sr_1', 'sr_2'}
    fits{end+1} = struct('document_class', struct('class_name', 'vmspikefit'), ...
        'base', struct('id', ['vf_' t{1}]), ...
        'depends_on', struct('name', {'fit_input_id', 'element_id'}, 'value', {t{1}, ''})); %#ok<AGROW>
end
did2.convert.fitInputSubjects('reset');
testCase.addTeardown(@() did2.convert.fitInputSubjects('reset'));
did2.convert.fitInputSubjects('load', [{elem, subj, sess, other, onSession}, fits]);
expect = {'el_1', ''; 'sub_1', ''; '', 'session'; 'el_1', ''; '', 'session'};
for k = 1:numel(fits)
    [s, why] = did2.convert.fitInputSubjects('get', fits{k}, {'fit_input_id'});
    verifyEqual(testCase, s, expect{k, 1}, fits{k}.base.id);
    verifyEqual(testCase, why, expect{k, 2}, fits{k}.base.id);
end
[s, why] = did2.convert.fitInputSubjects('get', fits{1}, {'fit_example_data_id'});
verifyEqual(testCase, s, '');
verifyEqual(testCase, why, 'no_input');
end

% ===================== both ============================================

function testAChangedValueIsReportedLost(testCase)
% the check still sees a value that differs from what the batch carries
f = fixtures();
for k = 1:size(f, 1)
    [label, v1] = f{k, :};
    out = runRaw(v1);
    cls = v1.document_class.class_name;
    v1.(cls).fit_sse = 99;
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyTrue(testCase, r.carried, [label ': carried until its table']);
    verifyTrue(testCase, any(strcmp([cls '.fit_sse'], {r.lost.path})), label);
end
end

function testAnUnplacedDocumentFailsTheRoundTrip(testCase)
% a second document beside the one the source became is not the carry
v1 = writerFitcurve('fc_1');
out = runRaw(v1);
verifyNumElements(testCase, out.migrated, 1, 'the source is carried as one document');
extra = runRaw(writerFitcurve('fc_2')).migrated;
r = did2.convert.roundtrip.check(v1, [out.migrated, extra(1)]);
verifyFalse(testCase, r.ok);
verifyNotEmpty(testCase, r.unplaced);
end

% ===================== fixtures, from the TEMPLATES ======================

function f = fixtures()
f = {'fitcurve, template + element_id', writerFitcurve('fc_1'); ...
    'fitcurve, template + element_id + app', writerFitcurve('fc_3', true); ...
    'vmspikefit, template', writerVmspikefit('vf_1', false); ...
    'vmspikefit, template + app', writerVmspikefit('vf_2', true)};
end

function v1 = writerVmspikefit(id, withApp)
% apps/vhlab_voltage2firingrate/vmspikefit.json (+ epochid, app), every fit
% field set; the template's two edges set in its order
v1 = did2.unittest.helpers.ndiDocument('vmspikefit', 'Id', id);
v1.vmspikefit.fit_name = 'double exponential';
v1.vmspikefit.fit_equation = 'exp2';
v1.vmspikefit.fit_parameters = [1 -0.5 2 -0.05];
v1.vmspikefit.fit_parameter_names = 'a b c d';
v1.vmspikefit.fit_sse = 3.25;
v1.vmspikefit.fit_sse_perpoint = 0.0325;
v1.vmspikefit.fit_constraints = struct('fit_constraint_name', 'b', 'fit_constraint_value', 0);
v1.epochid.epochid = 't00023';
if withApp
    v1.app.name = 'vhlab_voltage2firingrate';
    v1.app.version = '0.9';
end
v1 = did2.unittest.helpers.setDependency(v1, 'fit_input_id', '41268b6f5c6a3d4e_af00000000000001');
v1 = did2.unittest.helpers.setDependency(v1, 'element_id', '41268b6f5c6a3d4e_af000000000000e1');
v1 = jsondecode(jsonencode(v1));
end

function v1 = writerFitcurve(id, withApp)
% data/fitcurve.json, every field set; the subject edge a fit needs to convert
% appended after the template's own (as set_dependency_value appends); with
% WITHAPP, an app.json block (outside the template, read by jModelFit)
if nargin < 2
    withApp = false;
end
v1 = did2.unittest.helpers.ndiDocument('fitcurve', 'Id', id);
v1.fitcurve.fit_name = 'power law';
v1.fitcurve.fit_equation = 'y=a+b*x.^c';
v1.fitcurve.fit_parameters = [0.5 2 1.5];
v1.fitcurve.fit_parameter_names = 'a b c';
v1.fitcurve.fit_independent_variable_names = 'x';
v1.fitcurve.fit_dependent_variable_names = 'y';
v1.fitcurve.fit_sse = 12.5;
v1.fitcurve.fit_constraints = struct('fit_constraint_name', 'c', 'fit_constraint_value', 1.5);
v1.fitcurve.fit_data = struct('input_data_field', 'mydocumenttype.x', ...
    'output_data_field', 'mydocumenttype.y', 'output_number_examples', 20);
if withApp
    v1.app = struct('name', 'curve fitter', 'version', '1');
end
v1 = did2.unittest.helpers.setDependency(v1, 'fit_example_data_id', '41268b6f5c6a3d4e_fc00000000000001');
v1 = did2.unittest.helpers.setDependency(v1, 'element_id', '41268b6f5c6a3d4e_fc000000000000e1');
v1 = jsondecode(jsonencode(v1));
end

function v1 = fitcurveAbout(id, inputId)
% data/fitcurve.json as the template has it (no subject edge), every fit field
% set, its `fit_example_data_id` naming INPUTID
v1 = did2.unittest.helpers.ndiDocument('fitcurve', 'Id', id);
v1.fitcurve.fit_name = 'power law';
v1.fitcurve.fit_equation = 'y=a+b*x.^c';
v1.fitcurve.fit_parameters = [0.5 2 1.5];
v1.fitcurve.fit_parameter_names = 'a b c';
v1.fitcurve.fit_independent_variable_names = 'x';
v1.fitcurve.fit_dependent_variable_names = 'y';
v1.fitcurve.fit_sse = 12.5;
v1.fitcurve.fit_constraints = struct('fit_constraint_name', 'c', 'fit_constraint_value', 1.5);
v1.fitcurve.fit_data = struct('input_data_field', 'mydocumenttype.x', ...
    'output_data_field', 'mydocumenttype.y', 'output_number_examples', 20);
v1 = did2.unittest.helpers.setDependency(v1, 'fit_example_data_id', inputId);
v1 = jsondecode(jsonencode(v1));
end

% ===================== helpers =========================================

function out = verifyCarriedUntilItsTable(testCase, batch, row, label)
% BATCH{1} is carried whole as v1 ([free-text fits by a table per fit] /
% [fitcurve carried until its table]): one document, stamped did_v1, equal to
% its source, its id kept, nothing quarantined, recorded as a pass-1
% passthrough, and its carried_as_v1 note citing ROW (carry-199 / carry-200)
% alone, `needs_mapping`, naming the fit's equation; the run's notes count it
% under ROW
[carried, notes, out] = did2.unittest.helpers.carryNote(batch);
v1 = batch{1};
id = char(v1.base.id);
verifyEmpty(testCase, out.quarantine, label);
verifyTrue(testCase, carried, [label ': not carried as the untouched v1 source']);
verifyTrue(testCase, any(strcmp(arrayfun(@(p) char(p.id), out.passthrough, ...
    'UniformOutput', false), id)), [label ': not recorded as a pass-1 passthrough']);
verifyEqual(testCase, carryRowsOf(out, id), {row}, label);
d = carryDetailOf(out, id);
verifyTrue(testCase, startsWith(d, ['[' row '] needs_mapping: ']), d);
verifyTrue(testCase, contains(d, char(v1.(v1.document_class.class_name).fit_equation)), d);
verifyFalse(testCase, contains(notes, '[carry-136]') || contains(notes, '[carry-137]'), ...
    [label ': a fit with a subject was carried as one with none: ' notes]);
n = out.summary.migration_notes.carried_as_v1;
k = find(strcmp(n.register_rows, row));
verifyNotEmpty(testCase, k, [label ': the run counts nothing under ' row]);
if ~isempty(k)
    verifyGreaterThanOrEqual(testCase, n.register_row_counts(k), 1, label);
end
end

function rows = carryRowsOf(out, docId)
% the carry register rows the carried_as_v1 note of the source DOCID cites
rows = regexp(carryDetailOf(out, docId), 'carry-\d{3}', 'match');
rows = unique(rows);
end

function d = carryDetailOf(out, docId)
% the DETAIL of the carried_as_v1 note of the source DOCID ('' when none)
d = '';
n = out.summary.migration_notes;
if ~isfield(n, 'carried_as_v1'); return; end
k = find(strcmp(cellstr(n.carried_as_v1.ids), docId), 1);
if ~isempty(k); d = char(n.carried_as_v1.details{k}); end
end

function verifyWholeBatch(testCase, v1s, out, sourceIds)
% each source of SOURCEIDS is carried and round trips through the whole-batch
% check losing nothing (the carry is the v1 source)
r = did2.convert.roundtrip.wholeBatch(v1s, out);
verifyEqual(testCase, r.sources_compared, numel(v1s), 'every source compared');
for j = 1:numel(sourceIds)
    sourceId = sourceIds{j};
    k = find(strcmp({r.failures.source_id}, sourceId));
    verifyEmpty(testCase, k, sprintf('%s: the round trip of the carry failed', sourceId));
end
end

function out = runRaw(v1)
if ~iscell(v1); v1 = {v1}; end
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function verifyCarried(testCase, v1, part)
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
label = sprintf('%s (%s)', v1.document_class.class_name, part);
verifyEmpty(testCase, out.quarantine, label);
verifyTrue(testCase, carried, [label ': not carried as the untouched v1 source']);
verifyTrue(testCase, contains(notes, part), sprintf('%s: the note does not name it: %s', label, notes));
end
