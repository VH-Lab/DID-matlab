function tests = testBuildGaps
%TESTBUILDGAPS A required field may be left out only when the run's migration report lists it.
%
%   Decided by Jess Haley, 2026-11-01 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md): [migration record] drops
%   `base.needs_info`, so a document no longer says what its source left out;
%   [gap accepted when the report lists it]: "a migrated document may lack a
%   required field only when its run's migration report lists that document
%   and field with a reason; any other missing required field fails
%   validation". did2.build.document 'Gaps' lists them in the run's report
%   (did2.convert.migrationReport); the validator reads them there by the
%   document's id. First use: a probe's coordinate system, whose reference
%   point v1 never states.
%
%   Run with:  results = runtests('did2.unittest.testBuildGaps');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build gap tests');
% made-up ids, registered-or-not terms: the builder's mechanics are tested
% here, not the term registry (testBuildTermRegistry tests that)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
cache = did2.schema.cache.shared();
% the root class is `base`, or `document` after the flat switch (did-schema
% #414); did2.schema.cache/rootClassName reads either
if ~cache.hasClass('coordinate_system') || isempty(cache.rootClassName())
    assumeFail(testCase, sprintf('the loaded schema (%s) has no coordinate_system or root class', ...
        char(cache.schemaPath)));
end
testCase.TestData.sid = did.ido.unique_id();
end

function setup(testCase) %#ok<INUSD>
did2.convert.migrationReport('begin');
end

function teardown(testCase) %#ok<INUSD>
did2.convert.migrationReport('end');
end

% ===================== the builder =========================================

function testAGapPathOfAClassNoSchemaReadsIsAsGiven(testCase)
% a struct-only caller with no schema that reads the class (NDI-matlab's
% stimulusBathToBath in its assembler tests, run with no DID_SCHEMA_PATH)
% gets the path as given, not an error; a class the schema reads is named flat
p = 'formulation.value.osmolarity.osmolar';
verifyEqual(testCase, did2.build.gapPath(p, 'no_such_class'), p);
verifyNotEqual(testCase, did2.build.gapPath('coordinate_system.reference_point', ...
    'coordinate_system'), 'coordinate_system.reference_point', ...
    'a class the loaded schema reads: the flat name, no block');
src = did2.schema.cache.shared().schemaPath;
empty = tempname();
mkdir(empty);
testCase.addTeardown(@() rmdir(empty, 's'));
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
did2.schema.cache.setSchemaPath(empty);
verifyEqual(testCase, did2.build.gapPath(p, 'formulation'), p, 'an empty schema set reads no class');
end

function testARequiredFieldListedAsAGapMayBeLeftOut(testCase)
g = struct('field', 'coordinate_system.reference_point', ...
    'reason', 'v1 probe_geometry does not state where zero is');
doc = buildCS(testCase, rmfield(csFields(), 'reference_point'), g);
verifyFalse(testCase, isfield(did2.document.blockOf(doc, 'coordinate_system'), 'reference_point'));
% the document says nothing about it; the run's report lists it
verifyFalse(testCase, isfield(did2.document.blockOf(doc, 'base'), 'needs_info'));
listed = did2.convert.migrationReport('gaps', did2.document.idOf(doc));
verifyEqual(testCase, {listed.field}, {csPath('coordinate_system.reference_point')});
verifyEqual(testCase, listed(1).reason, g.reason);
% and the validator accepts it (did2.build validated it already; once more
% on its own so a failure names the validator)
did2.schema.cache.shared().validateDocument(doc);
end

function testARequiredFieldNotListedIsStillRequired(testCase)
verifyError(testCase, @() buildCS(testCase, rmfield(csFields(), 'reference_point'), []), ...
    'did2:build:missingField');
other = struct('field', 'coordinate_system.axes(1).positive_direction', 'reason', 'r');
verifyError(testCase, @() buildCS(testCase, rmfield(csFields(), 'reference_point'), other), ...
    'did2:build:missingField', 'a gap for another field excuses nothing here');
end

function testANestedFieldIsNamedByItsElementPath(testCase)
f = csFields();
f.axes = rmfield(f.axes, 'positive_direction');
g = struct('field', 'coordinate_system.axes(1).positive_direction', ...
    'reason', 'v1 does not state which way depth runs');
doc = buildCS(testCase, f, g);
verifyFalse(testCase, isfield(did2.document.blockOf(doc, 'coordinate_system').axes, 'positive_direction'));
wrong = struct('field', 'coordinate_system.axes(2).positive_direction', 'reason', 'r');
verifyError(testCase, @() buildCS(testCase, f, wrong), 'did2:build:missingField');
end

function testAGapForAGivenFieldIsRefused(testCase)
g = struct('field', 'coordinate_system.reference_point', 'reason', 'r');
verifyError(testCase, @() buildCS(testCase, csFields(), g), 'did2:build:badGap');
noReason = struct('field', 'coordinate_system.reference_point', 'reason', '');
verifyError(testCase, @() buildCS(testCase, rmfield(csFields(), 'reference_point'), noReason), ...
    'did2:build:badGap');
end

function testAConditionWhoseCanonicalIsListedHoldsItsSourceValue(testCase)
% conditions_one_value ([canonical absent only as needs info], Jess Haley,
% 2026-10-30): a quantity condition that keeps its source_value, its canonical
% absent and listed as a gap, holds ONE value (first use: an image stack's
% acquisition time on a clock that is not UTC, [acquisition time on its
% clock]). Unlisted, it still holds none and is refused.
% The new numeric shape ([one shape for measured numbers], did-schema
% did_v2_numeric_shape_plan.md): `source_numeric` kept, `numeric` absent and
% listed as the gap. The old shape (`quantity.source_value`, gap
% `quantity.value`) is checked too while the schema declares it.
variable = did2.build.term('AFO:AFR_0001158', 'acquisition time');
cond = did2.build.composite('statement', 'conditions', struct( ...
    'variable', variable, 'source_numeric', '739038.5'));
verifyGapHoldsOneValue(testCase, cond, 'statement.conditions(%d).numeric');
doc = buildObs(testCase, cond, struct('field', 'statement.conditions(1).numeric', ...
    'reason', 'a datenum on a clock that is not UTC'));
verifyEqual(testCase, did2.document.blockOf(doc, 'statement').conditions(1).source_numeric, '739038.5');
verifyFalse(testCase, isfield(did2.document.blockOf(doc, 'statement').conditions(1), 'numeric') ...
    && ~isempty(did2.document.blockOf(doc, 'statement').conditions(1).numeric));
old = struct('variable', variable, 'quantity', struct('source_value', '739038.5'));
if did2.unittest.helpers.oldListShapeDeclared()
    cond = did2.build.composite('statement', 'conditions', old);
    verifyGapHoldsOneValue(testCase, cond, 'statement.conditions(%d).quantity.value');
    doc = buildObs(testCase, cond, struct('field', 'statement.conditions(1).quantity.value', ...
        'reason', 'a datenum on a clock that is not UTC'));
    verifyFalse(testCase, isfield(did2.document.blockOf(doc, 'statement').conditions(1).quantity, 'value'));
else
    % did-schema without the old shape (numeric shape plan section 9 step 4)
    verifyError(testCase, @() did2.build.composite('statement', 'conditions', old), ...
        'did2:build:unknownField');
end
end

function verifyGapHoldsOneValue(testCase, cond, gapPattern)
% COND's canonical listed as a gap (GAPPATTERN, with the condition's index):
% the document builds and the report holds the gap; unlisted, or listed for
% another condition, it holds no value and is refused
g = struct('field', sprintf(gapPattern, 1), 'reason', 'a datenum on a clock that is not UTC');
doc = buildObs(testCase, cond, g);
listed = did2.convert.migrationReport('gaps', did2.document.idOf(doc));
verifyEqual(testCase, listed(1).field, did2.build.gapPath(g.field, 'observation', 'ValueKind', 'voltage'));
verifyError(testCase, @() buildObs(testCase, cond, []), 'did2:build:ruleViolated', ...
    'a condition with no value and no gap listed holds none');
other = struct('field', sprintf(gapPattern, 2), 'reason', 'r');
verifyError(testCase, @() buildObs(testCase, cond, other), 'did2:build:ruleViolated', ...
    'a gap for another condition excuses nothing here');
end

function testReportedGapNamesValueReadsThePath(testCase)
% did2.schema.reportedGapNamesValue: the value, or a field within it, by path
cases = {'formulation.value.ingredients(1).concentration', true; ...
    'formulation.value', true; 'value', true; 'statement.value(2).x', true; ...
    'formulation.values', false; 'statement.value_id', false; ...
    'formulation.data_type', false};
for k = 1:size(cases, 1)
    did2.convert.migrationReport('begin');
    id = sprintf('doc%d', k);
    did2.convert.migrationReport('gap', id, 'formulation', cases{k, 1}, 'not stated');
    s = struct('base', struct('id', id));
    verifyEqual(testCase, did2.schema.reportedGapNamesValue(s), cases{k, 2}, cases{k, 1});
    verifyFalse(testCase, did2.schema.reportedGapNamesValue( ...
        struct('base', struct('id', 'another'))), 'a gap of another document');
end
did2.convert.migrationReport('end');
s = struct('base', struct('id', 'doc1'));
verifyFalse(testCase, did2.schema.reportedGapNamesValue(s), 'no run held');
end

function testABlankValueListedAsAGapIsAccepted(testCase)
% value_inline_or_body, [formulation amount needs info] (Decided by Jess Haley,
% 2026-10-31; docs/V2_PLAN.md G67 (a)): the value rule accepts a blank value
% whose gap is recorded -- a formulation in which no ingredient states an
% amount. The builder and the validator both accept it; unlisted, or listed
% for another field, it is refused as before.
cache = did2.schema.cache.shared();
if ~cache.hasClass('formulation') || ~cache.hasClass('chemical')
    assumeFail(testCase, 'the loaded schema has no formulation class');
end
sid = testCase.TestData.sid;
chem = did2.build.document('chemical', struct('value', struct('substance', ...
    did2.build.term('CHEBI:7035', 'muscimol'))), 'SessionId', sid);
value = struct('ingredients', {{struct()}});
edges = struct('ingredient_id', {{did2.document.idOf(chem)}});
g = struct('field', 'formulation.value.ingredients(1).concentration', ...
    'reason', 'the source lists this ingredient but states no amount');
doc = did2.build.document('formulation', struct('value', value), ...
    'SessionId', sid, 'Edges', edges, 'Gaps', did2.build.gapPath(g, 'formulation'));
verifyFalse(testCase, isfield(did2.document.blockOf(doc, 'base'), 'needs_info'));
cache.validateDocument(jsondecode(jsonencode(doc)));
verifyError(testCase, @() did2.build.document('formulation', struct('value', value), ...
    'SessionId', sid, 'Edges', edges), 'did2:build:ruleViolated', ...
    'a blank value no gap lists is nowhere');
% a field of another class of the chain (`data`): on a flat schema the
% formulation's cell is the field `formulation`, so 'formulation.<x>' would
% name a field inside the value there
other = struct('field', 'data.dimensions', 'reason', 'not stated');
verifyError(testCase, @() did2.build.document('formulation', struct('value', value), ...
    'SessionId', sid, 'Edges', edges, 'Gaps', did2.build.gapPath(other, 'formulation')), 'did2:build:ruleViolated', ...
    'a gap for a field outside the value excuses nothing');
end

% ===================== the validator =======================================

function testTheValidatorReadsTheRunsReport(testCase)
cache = did2.schema.cache.shared();
g = struct('field', 'coordinate_system.reference_point', 'reason', 'unstated');
doc = buildCS(testCase, rmfield(csFields(), 'reference_point'), g);
cache.validateDocument(doc);
% without the run's report, the required field is missing ("Re-validating
% migrated documents without the report fails on those fields")
r = did2.convert.migrationReport('collect', {doc});
did2.convert.migrationReport('end');
verifyError(testCase, @() cache.validateDocument(doc), 'did2:validation:missingField');
% loaded again (from the attached file's JSON), it is accepted
did2.convert.migrationReport('load', jsondecode(jsonencode(r)));
cache.validateDocument(doc);
% a gap naming a field the document gives says something false
full = buildCS(testCase, csFields(), []);
did2.convert.migrationReport('gap', did2.document.idOf(full), 'coordinate_system', csPath(g.field), g.reason);
verifyError(testCase, @() cache.validateDocument(full), 'did2:validation:badGap');
end

% ===================== the report ==========================================

function testTheReportListsGapsOfTheDocumentsWritten(testCase)
g = struct('field', 'coordinate_system.reference_point', 'reason', 'unstated');
kept = buildCS(testCase, rmfield(csFields(), 'reference_point'), g);
dropped = buildCS(testCase, rmfield(csFields(), 'reference_point'), g);
r = did2.convert.migrationReport('collect', {kept});
verifyEqual(testCase, {r.gaps.document_id}, {did2.document.idOf(kept)}, ...
    'a gap of a document the run does not write is not reported');
verifyEqual(testCase, r.gaps(1).class, 'coordinate_system');
verifyEqual(testCase, r.gaps(1).field, csPath(g.field));
verifyEqual(testCase, r.gaps(1).reason, g.reason);
verifyEqual(testCase, r.counts.documents, 1);
verifyEqual(testCase, r.counts.gaps, 1);
verifyEqual(testCase, r.counts.documents_with_gaps, 1);
verifyEqual(testCase, r.counts.carried_as_v1, 0);
verifyNotEqual(testCase, did2.document.idOf(dropped), did2.document.idOf(kept));
end

function testTheReportCountsCarriesByRegisterRow(testCase)
% practice (d) of [migration reliability practices] (Jess Haley, 2026-10-26):
% carries counted by carry register row, with the denominator
v1 = @(id) struct('document_class', struct('class_name', 'stimulus_response', ...
    'schema_version', 'did_v1'), 'base', struct('id', id));
did2.convert.reportNote('reset');
did2.convert.reportNote('carried_as_v1', 'stimulus_response', 'a', '[carry-022] needs_mapping: x');
did2.convert.reportNote('carried_as_v1', 'stimulus_response', 'b', ...
    '[carry-022] one; [carry-100] two');
r = did2.convert.migrationReport('collect', {v1('a'), v1('b'), v1('c')});
verifyEqual(testCase, {r.carried_as_v1.document_id}, {'a', 'b', 'c'});
verifyEqual(testCase, r.carried_as_v1(2).carry, 'carry-022, carry-100');
verifyEqual(testCase, r.carried_as_v1(3).carry, '', ...
    'a v1 document with no recorded carry is still listed');
verifyEqual(testCase, r.counts.carried_as_v1, 3);
verifyEqual(testCase, {r.counts.carried_by_register_row.row}, {'carry-022', 'carry-100'});
verifyEqual(testCase, [r.counts.carried_by_register_row.count], [2 1]);
verifyEqual(testCase, r.counts.carried_citing_a_row, 2);
verifyEqual(testCase, r.counts.carried_citing_no_row, 1);
% [kept epoch-file documents cite carry rows] (Jess Haley, 2026-12-02): the
% carries citing no row, by class, summing to carried_citing_no_row
verifyEqual(testCase, {r.counts.carried_citing_no_row_by_class.class}, {'stimulus_response'});
verifyEqual(testCase, [r.counts.carried_citing_no_row_by_class.count], 1);
did2.convert.reportNote('reset');
end

function testUncitedCarriesAreCountedByEveryClass(testCase)
% [kept epoch-file documents cite carry rows] (Jess Haley, 2026-12-02;
% VH-Lab/NDI-matlab#1352): every class with a carry citing no row is listed,
% with no cap (the log line that hid Dab's ninth class capped at 8), and the
% counts sum to carried_citing_no_row. CONTROL: a class whose every carry
% cites a row is not listed.
did2.convert.reportNote('reset');
docs = {};
for k = 1:10
    cls = sprintf('class_%02d', k);
    id = sprintf('u%02d', k);
    docs{end+1} = struct('document_class', struct('class_name', cls, ...
        'schema_version', 'did_v1'), 'base', struct('id', id)); %#ok<AGROW>
end
docs{end+1} = struct('document_class', struct('class_name', 'class_01', ...
    'schema_version', 'did_v1'), 'base', struct('id', 'u01b'));
docs{end+1} = struct('document_class', struct('class_name', 'cited_class', ...
    'schema_version', 'did_v1'), 'base', struct('id', 'c1'));
did2.convert.reportNote('carried_as_v1', 'cited_class', 'c1', '[carry-022] needs_mapping: x');
r = did2.convert.migrationReport('collect', docs);
t = r.counts.carried_citing_no_row_by_class;
verifyEqual(testCase, numel(t), 10, 'every class, no cap');
verifyEqual(testCase, t(1).class, 'class_01');
verifyEqual(testCase, t(1).count, 2);
verifyFalse(testCase, any(strcmp({t.class}, 'cited_class')), 'CONTROL: a cited class');
verifyEqual(testCase, sum([t.count]), r.counts.carried_citing_no_row);
verifyEqual(testCase, r.counts.carried_citing_no_row, 11);
did2.convert.reportNote('reset');
end

% ===================== known v1 defects ====================================
% [known v1 defects list] (Jess Haley, 2026-11-12): a third list of the
% report, `known_v1_defects` {document_id, class, field, reason}, with its
% count; a defect names a field the document GIVES (the opposite of a gap),
% and it is never read as a gap

function testAKnownDefectIsListedApartFromTheGaps(testCase)
doc = buildCS(testCase, csFields(), []);
why = 'the source wrote this value wrongly';
did2.convert.migrationReport('defect', doc, csPath('coordinate_system.reference_point'), why);
verifyEmpty(testCase, did2.convert.migrationReport('gaps', did2.document.idOf(doc)), ...
    'a defect is not a gap');
d = did2.convert.migrationReport('defects', did2.document.idOf(doc));
verifyEqual(testCase, {d.field}, {csPath('coordinate_system.reference_point')});
% the validator reads only the gaps: a gap for this field would be badGap
did2.schema.cache.shared().validateDocument(doc);
r = did2.convert.migrationReport('collect', {doc});
verifyTrue(testCase, all(isfield(r, {'gaps', 'carried_as_v1', 'known_v1_defects', 'counts'})));
verifyEmpty(testCase, r.gaps);
verifyEqual(testCase, numel(r.known_v1_defects), 1);
verifyEqual(testCase, r.known_v1_defects(1).document_id, did2.document.idOf(doc));
verifyEqual(testCase, r.known_v1_defects(1).class, 'coordinate_system');
verifyEqual(testCase, r.known_v1_defects(1).field, csPath('coordinate_system.reference_point'));
verifyEqual(testCase, r.known_v1_defects(1).reason, why);
verifyEqual(testCase, r.counts.known_v1_defects, 1);
verifyEqual(testCase, r.counts.gaps, 0);
% loaded again from the attached file's JSON, it is still a defect
did2.convert.migrationReport('load', jsondecode(jsonencode(r)));
verifyEmpty(testCase, did2.convert.migrationReport('gaps', did2.document.idOf(doc)));
r2 = did2.convert.migrationReport('collect', {doc});
verifyEqual(testCase, r2.counts.known_v1_defects, 1);
end

function testAKnownDefectMustNameAFieldTheDocumentGives(testCase)
g = struct('field', 'coordinate_system.reference_point', 'reason', 'unstated');
doc = buildCS(testCase, rmfield(csFields(), 'reference_point'), g);
verifyError(testCase, @() did2.convert.migrationReport('defect', doc, ...
    csPath('coordinate_system.reference_point'), 'wrong'), 'did2:convert:badKnownDefect');
verifyError(testCase, @() did2.convert.migrationReport('defect', doc, ...
    csPath('coordinate_system.axes'), ''), 'did2:convert:badKnownDefect', 'a reason is needed');
end

function testTheReportHasNoDefectsWhenNoneIsListed(testCase)
doc = buildCS(testCase, csFields(), []);
r = did2.convert.migrationReport('collect', {doc});
verifyTrue(testCase, isfield(r, 'known_v1_defects'));
verifyEmpty(testCase, r.known_v1_defects);
verifyEqual(testCase, r.counts.known_v1_defects, 0);
end

function testADocumentNotMigratedIsListedAsAKnownDefect(testCase)
% [orphaned response settings are an accepted loss] (Jess Haley, 2026-11-12):
% a v1 document a decision does not migrate is listed in known_v1_defects
% with its id, class and reason (field ''), though no written document holds
% it; it survives the attached file's JSON and 'load'
doc = buildCS(testCase, csFields(), []);
why = 'orphaned settings, identical to a used one, nothing refers to it';
did2.convert.migrationReport('notMigrated', 'gone_1', ...
    'stimulus_response_scalar_parameters_basic', why);
r = did2.convert.migrationReport('collect', {doc});
verifyEqual(testCase, numel(r.known_v1_defects), 1);
verifyEqual(testCase, r.known_v1_defects(1).document_id, 'gone_1');
verifyEqual(testCase, r.known_v1_defects(1).class, 'stimulus_response_scalar_parameters_basic');
verifyEqual(testCase, r.known_v1_defects(1).field, '');
verifyEqual(testCase, r.known_v1_defects(1).reason, why);
verifyEqual(testCase, r.counts.known_v1_defects, 1);
verifyEmpty(testCase, r.gaps);
verifyEmpty(testCase, r.carried_as_v1);
d = did2.convert.migrationReport('defects', 'gone_1');
verifyEqual(testCase, {d.field}, {''});
did2.convert.migrationReport('load', jsondecode(jsonencode(r)));
r2 = did2.convert.migrationReport('collect', {doc});
verifyEqual(testCase, r2.counts.known_v1_defects, 1, 'kept through load');
verifyEqual(testCase, r2.known_v1_defects(1).document_id, 'gone_1');
% a document of that id that IS written after all is not listed
did2.convert.migrationReport('notMigrated', char(did2.document.idOf(doc)), 'coordinate_system', why);
r3 = did2.convert.migrationReport('collect', {doc});
verifyEqual(testCase, {r3.known_v1_defects.document_id}, {'gone_1'});
verifyError(testCase, @() did2.convert.migrationReport('notMigrated', 'gone_2', ...
    'stimulus_response_scalar_parameters_basic', ''), 'did2:convert:badKnownDefect', ...
    'a reason is needed');
end

% ===================== helpers =============================================

function doc = buildObs(testCase, conditions, gaps)
args = {'SessionId', testCase.TestData.sid, 'TimeReferenceIds', {did.ido.unique_id()}, ...
    'Conditions', conditions, 'ValueKind', 'voltage'};
if ~isempty(gaps)
    % a gap path as written today, named as did2.build names it on the
    % loaded schema (did2.build.gapPath; did-schema #414)
    args = [args, {'Gaps', did2.build.gapPath(gaps, 'observation', 'ValueKind', 'voltage')}];
end
doc = did2.build.statement('observation', did.ido.unique_id(), reg('voltage'), ...
    did2.build.valueCell('voltage', 0.01), args{:});
end

function f = csFields()
f = struct();
f.reference_point = did2.build.term('EMPTY:0000310', 'image upper-left corner');
f.axes = struct('axis', did2.build.term('STATO:0000006', 'x-axis'), ...
    'positive_direction', did2.build.term('EMPTY:0000311', 'image right'));
end

function doc = buildCS(testCase, fields, gaps)
args = {'SessionId', testCase.TestData.sid, ...
    'Edges', struct('referent_id', did.ido.unique_id())};
if ~isempty(gaps)
    args = [args, {'Gaps', csPath(gaps)}];
end
doc = did2.build.document('coordinate_system', fields, args{:});
end

function t = reg(name)
% a registered term ({node, name}, did2.unittest.helpers.registeredTerm): a
% bound variable or a dimension's term is one, so these documents build with
% BindingConformance armed ([nested check lands before arming], did-schema
% did_v2_go_forward_class_audit.md)
t = did2.unittest.helpers.registeredTerm(name);
end

function p = csPath(p)
%CSPATH A coordinate_system gap path (or 'Gaps' struct) written as on the
%   nested schema, named as did2.build names it on the loaded schema
%   (did2.build.gapPath; did-schema #414, [flat accessor names])
p = did2.build.gapPath(p, 'coordinate_system');
end
