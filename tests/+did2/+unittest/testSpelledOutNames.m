function tests = testSpelledOutNames
%TESTSPELLEDOUTNAMES DID writes the spelled-out names and the enum terms as the schema declares, and reads either.
%
%   Decided by Jess Haley, 2026-12-28 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; Waltham-Data-Science/did-schema#670,
%   VH-Lab/DID-matlab#750):
%     [abbreviations spelled out]
%       goodness.r2         -> r_squared           (a fit entry's goodness)
%       goodness.sse        -> sum_squared_error
%       tuning_curve.stddev -> standard_deviation  (the value, its control and
%       tuning_curve.stderr -> standard_error       the pooled control)
%       pressure.mmhg       -> millimeters_of_mercury (the canonical field)
%     [enum values are terms]
%       response_transform 'absolute value' -> STATO:0000668 "absolute value"
%       angle_convention   'compass' / 'cartesian' -> EMPTY:0000606 "compass
%         angle convention" / EMPTY:0000607 "cartesian angle convention"
%         (read by node, and by label)
%
%   Code first (did-schema CLAUDE.md §3), the pattern of VH-Lab/DID-matlab#760
%   and #761:
%     * a WRITER writes what the LOADED SCHEMA declares: the name
%       (did2.schema.slotName on the names did2.build.declaredField or the
%       migrators' jSchemaField give), and the char or the term by the field's
%       declared type (did2.schema.enumValue);
%     * a READER reads either (did2.schema.slotOf, did2.schema.enumText; the
%       round trip's slotsAsOld; did2.read.canonical for pressure).
%
%   setupOnce copies the loaded schema set and, in the COPY only, makes the
%   changes did-schema will make: the five sub-fields renamed, and
%   `angle_convention` and every `response_transform` made `ontology_term`
%   (their enum dropped). A class file that already holds the change is left
%   as it is, so every test still runs, on both, once did-schema has changed.
%   Each test runs the writer on the loaded set and on the copy.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   test-builder.yml / test-migrators-quick.yml are the first places these run.
%
%   Run with:  results = runtests('did2.unittest.testSpelledOutNames');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping spelled-out name tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
src = did2.schema.cache.shared().schemaPath;
testCase.TestData.src = src;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
files = dir(fullfile(tmp, '**', '*.json'));
nFiles = numel(files);
fprintf('testSpelledOutNames: %d schema file(s) in the copy\n', nFiles);
assert(nFiles > 0, 'testSpelledOutNames:anchor', 'the schema copy holds no class file');
counts = struct('r2', 0, 'sse', 0, 'stddev', 0, 'stderr', 0, 'mmhg', 0, ...
    'angle_convention', 0, 'response_transform', 0);
for k = 1:nFiles
    file = fullfile(files(k).folder, files(k).name);
    txt = fileread(file);
    orig = txt;
    [~, base] = fileparts(file);
    % the fit entry's goodness: model_fit and every calculator's copy
    [txt, n] = renameField(txt, 'r2', 'r_squared');         counts.r2 = counts.r2 + n;
    [txt, n] = renameField(txt, 'sse', 'sum_squared_error'); counts.sse = counts.sse + n;
    if strcmp(base, 'tuning_curve')
        [txt, n] = renameField(txt, 'stddev', 'standard_deviation'); counts.stddev = counts.stddev + n;
        [txt, n] = renameField(txt, 'stderr', 'standard_error');     counts.stderr = counts.stderr + n;
    end
    if strcmp(base, 'pressure')
        [txt, n] = renameField(txt, 'mmhg', 'millimeters_of_mercury');
        % its default cell and its `canonical` row name it too
        txt = regexprep(txt, '"mmhg":', '"millimeters_of_mercury":');
        txt = regexprep(txt, '"field":(\s*)"mmhg"', '"field":$1"millimeters_of_mercury"');
        counts.mmhg = counts.mmhg + n;
    end
    [txt, n] = toTerm(txt, 'angle_convention');   counts.angle_convention = counts.angle_convention + n;
    [txt, n] = toTerm(txt, 'response_transform'); counts.response_transform = counts.response_transform + n;
    if ~strcmp(txt, orig)
        writeText(file, txt);
    end
end
% the denominators: what the copy changed (0 for a change the loaded set
% already holds; the premise tests below check the copy either way)
disp(counts);
testCase.TestData.counts = counts;
testCase.TestData.renamed = tmp;
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the tables and the helpers ===========================

function testTheTableHoldsTheFiveRenames(testCase)
t = did2.schema.slotRenames();
rows = strcat({t.class}, '.', {t.old}, '->', {t.new});
for want = {'goodness.r2->r_squared', 'goodness.sse->sum_squared_error', ...
        'tuning_curve.stddev->standard_deviation', 'tuning_curve.stderr->standard_error', ...
        'pressure.mmhg->millimeters_of_mercury'}
    verifyTrue(testCase, any(strcmp(rows, want{1})), want{1});
end
% scoped: another class's r2 / stddev / mmhg is not renamed
verifyEqual(testCase, did2.schema.slotName('metrics', 'r2', {'r_squared'}), 'r2');
verifyEqual(testCase, did2.schema.slotName('voltage', 'stddev', {'standard_deviation'}), 'stddev');
verifyEqual(testCase, did2.schema.slotName('goodness', 'sse_per_point', {'sse_per_point'}), ...
    'sse_per_point', 'sse_per_point is not one of the decided renames');
verifyEqual(testCase, did2.schema.slotName('goodness', 'r2', {'r_squared', 'sse'}), 'r_squared');
verifyEqual(testCase, did2.schema.slotName('goodness', 'r2', {'r2', 'sse'}), 'r2');
verifyEqual(testCase, did2.schema.slotOf(struct('standard_error', 3), 'tuning_curve', 'stderr'), 3);
verifyEqual(testCase, did2.schema.slotOf(struct('stderr', 3), 'tuning_curve', 'stderr'), 3);
end

function testTheEnumTableAndItsWriter(testCase)
t = did2.schema.enumTerms();
rows = strcat({t.field}, ':', {t.value}, '->', {t.name});
verifyEqual(testCase, sort(rows), sort({'response_transform:absolute value->absolute value', ...
    'angle_convention:compass->compass angle convention', ...
    'angle_convention:cartesian->cartesian angle convention'}));
verifyEqual(testCase, t(strcmp({t.field}, 'response_transform')).node, 'STATO:0000668');
verifyEqual(testCase, t(strcmp({t.value}, 'compass')).node, 'EMPTY:0000606');
verifyEqual(testCase, t(strcmp({t.value}, 'cartesian')).node, 'EMPTY:0000607');
% a char field: the char
verifyEqual(testCase, did2.schema.enumValue('angle_convention', 'compass', 'char'), 'compass');
verifyEqual(testCase, did2.schema.enumValue('response_transform', 'absolute value', ''), ...
    'absolute value');
% an ontology_term field: the term
v = did2.schema.enumValue('response_transform', 'absolute value', 'ontology_term');
verifyEqual(testCase, did2.schema.curieKey(v.node), did2.schema.curieKey('STATO:0000668'));
verifyEqual(testCase, lower(v.name), 'absolute value');
v = did2.schema.enumValue('angle_convention', 'Compass', 'ontology_term');
verifyEqual(testCase, did2.schema.curieKey(v.node), did2.schema.curieKey('EMPTY:0000606'));
verifyEqual(testCase, lower(v.name), 'compass angle convention');
% no term is invented for a value the list does not hold
verifyError(testCase, @() did2.schema.enumValue('angle_convention', 'polar', 'ontology_term'), ...
    'did2:schema:enumValueHasNoTerm');
end

function testTheEnumReaderReadsTheCharOrTheTerm(testCase)
[x, k] = did2.schema.enumText('absolute value', 'response_transform');
verifyEqual(testCase, {x, k}, {'absolute value', true});
[x, k] = did2.schema.enumText("compass", 'angle_convention');
verifyEqual(testCase, {x, k}, {'compass', true});
% by node
[x, k] = did2.schema.enumText(struct('node', 'STATO:0000668', 'name', 'anything'), ...
    'response_transform');
verifyEqual(testCase, {x, k}, {'absolute value', true});
[x, k] = did2.schema.enumText(struct('node', 'EMPTY:0000607', 'name', 'anything'), ...
    'angle_convention');
verifyEqual(testCase, {x, k}, {'cartesian', true});
% by label too (a term written before its node was known), whatever node it has
[x, k] = did2.schema.enumText(struct('node', 'EMPTY:9999990', 'name', 'Cartesian angle convention'), ...
    'angle_convention');
verifyEqual(testCase, {x, k}, {'cartesian', true});
[x, k] = did2.schema.enumText({struct('node', '', 'name', 'compass angle convention')}, ...
    'angle_convention');
verifyEqual(testCase, {x, k}, {'compass', true});
% a term the list does not hold is read as its name, and said to be unknown
[x, k] = did2.schema.enumText(struct('node', 'STATO:0000001', 'name', 'logarithm'), ...
    'response_transform');
verifyEqual(testCase, {x, k}, {'logarithm', false});
[x, k] = did2.schema.enumText('logarithm', 'response_transform');
verifyEqual(testCase, {x, k}, {'logarithm', false});
[x, k] = did2.schema.enumText('', 'response_transform');
verifyEqual(testCase, {x, k}, {'', false});
end

% ===================== the premise: what the copy declares =================

function testTheCopyDeclaresTheChanges(testCase)
useRenamed(testCase);
d = did2.build.declaredField('tuning_curve', 'value');
checkRenamed(testCase, d.names, 'standard_deviation', 'stddev', 'tuning_curve.value');
checkRenamed(testCase, d.names, 'standard_error', 'stderr', 'tuning_curve.value');
d = did2.build.declaredField('tuning_curve', 'value.control');
checkRenamed(testCase, d.names, 'standard_deviation', 'stddev', 'tuning_curve.value.control');
d = did2.build.declaredField('tuning_curve', 'value.control.pooled');
checkRenamed(testCase, d.names, 'standard_error', 'stderr', 'tuning_curve.value.control.pooled');
d = did2.build.declaredField('model_fit', 'value.goodness');
checkRenamed(testCase, d.names, 'r_squared', 'r2', 'model_fit.value.goodness');
checkRenamed(testCase, d.names, 'sum_squared_error', 'sse', 'model_fit.value.goodness');
verifyEqual(testCase, did2.schema.classCanonical('pressure'), {'millimeters_of_mercury'});
verifyEqual(testCase, did2.build.declaredField('tuning_curve', 'value.angle_convention').type, ...
    'ontology_term');
end

% ===================== writers ==============================================

function testAFitEntryWritesTheDeclaredGoodnessNames(testCase)
for useCopy = [false true]
    if useCopy; useRenamed(testCase); end
    declared = did2.build.declaredField('model_fit', 'value.goodness').names;
    wantR = did2.schema.slotName('goodness', 'r2', declared);
    wantS = did2.schema.slotName('goodness', 'sse', declared);
    if useCopy
        verifyEqual(testCase, {wantR, wantS}, {'r_squared', 'sum_squared_error'});
    end
    % given the old names or the new: written under the declared ones
    for given = {{'r2', 'sse'}, {'r_squared', 'sum_squared_error'}}
        g = struct(given{1}{1}, 0.91, given{1}{2}, 1.5);
        f = did2.build.fitEntry('von Mises', 'Goodness', g, 'Target', 'model_fit.value');
        label = sprintf('copy %d, given %s', useCopy, strjoin(given{1}, '/'));
        verifyEqual(testCase, sort(fieldnames(f.goodness)), sort({wantR; wantS}), label);
        verifyEqual(testCase, did2.schema.slotOf(f.goodness, 'goodness', 'r2'), 0.91, label);
        verifyEqual(testCase, did2.schema.slotOf(f.goodness, 'goodness', 'sse'), 1.5, label);
    end
    % a name the entry does not declare is still refused
    verifyError(testCase, @() did2.build.fitEntry('m', 'Goodness', struct('chi2', 1), ...
        'Target', 'model_fit.value'), 'did2:build:unknownField');
end
end

function testATuningMigratorWritesTheDeclaredNames(testCase)
% temporal_frequency_tuning: the curve's statistics, the control's, the
% pooled control's, the fits' goodness and the abs entries' response_transform
got = cell(1, 2);
for useCopy = [false true]
    if useCopy; useRenamed(testCase); end
    leaf = tfLeaf(testCase);
    v = did2.unittest.helpers.valueCell(leaf);
    label = sprintf('copy %d', useCopy);
    [sd, se] = statNames('value');
    checkWritten(testCase, v, sd, 'stddev', [label ' value']);
    checkWritten(testCase, v, se, 'stderr', [label ' value']);
    [sd, se] = statNames('value.control');
    checkWritten(testCase, v.control, sd, 'stddev', [label ' control']);
    checkWritten(testCase, v.control, se, 'stderr', [label ' control']);
    [sd, se] = statNames('value.control.pooled');
    checkWritten(testCase, v.control.pooled, sd, 'stddev', [label ' pooled']);
    checkWritten(testCase, v.control.pooled, se, 'stderr', [label ' pooled']);
    if useCopy
        verifyTrue(testCase, isfield(v, 'standard_deviation'), 'the copy declares standard_deviation');
    end
    mf = asCell(did2.unittest.helpers.tuningSummary(leaf, 'model_fit'));
    nR2 = 0;
    for k = 1:numel(mf)
        if isfield(mf{k}, 'goodness')
            g = mf{k}.goodness;
            other = {'r2', 'r_squared'};
            verifyFalse(testCase, all(isfield(g, other)), [label ': both r2 names written']);
            if useCopy
                verifyFalse(testCase, isfield(g, 'r2'), [label ': r2 written on a schema that renamed it']);
            end
            if ~isempty(did2.schema.slotOf(g, 'goodness', 'r2')); nR2 = nR2 + 1; end
        end
    end
    verifyEqual(testCase, nR2, 2, [label ': movshon and movshon_c state R2']);
    transforms = cellfun(@(e) fitTransformOf(e), mf, 'UniformOutput', false);
    verifyEqual(testCase, sum(strcmp(transforms, 'absolute value')), 1, ...
        [label ': one absolute-value fit (the abridged abs fit_dog)']);
    type = fitTransformType(leaf);
    for k = 1:numel(mf)
        if isfield(mf{k}, 'response_transform') && ~isempty(mf{k}.response_transform)
            if strcmp(type, 'ontology_term')
                verifyTrue(testCase, isstruct(mf{k}.response_transform), [label ': a term is written']);
            else
                verifyTrue(testCase, ischar(mf{k}.response_transform), [label ': the char is written']);
            end
        end
    end
    got{useCopy + 1} = did2.unittest.helpers.oldSlotNames(v, 'tuning_curve');
end
% the same numbers on both
for f = {'mean', 'stddev', 'stderr'}
    verifyEqual(testCase, got{2}.(f{1}), got{1}.(f{1}), f{1});
end
verifyEqual(testCase, got{2}.control.pooled.stddev, got{1}.control.pooled.stddev);
end

function testTheAngleConventionIsWrittenAsTheSchemaDeclaresIt(testCase)
for useCopy = [false true]
    if useCopy; useRenamed(testCase); end
    d = did2.build.declaredField('tuning_curve', 'value.angle_convention');
    if useCopy
        % the copy is made to declare it an ontology_term: never skipped there
        assertTrue(testCase, d.declared, 'the copy declares no tuning_curve angle_convention');
        verifyEqual(testCase, d.type, 'ontology_term');
    elseif ~d.declared
        % a loaded set with `coordinates` (testTuningCurveLevels covers it)
        fprintf('testSpelledOutNames: the loaded set declares no angle_convention\n');
        continue;
    end
    leaf = oridirLeaf(testCase, 'compass');
    v = did2.unittest.helpers.valueCell(leaf);
    label = sprintf('copy %d', useCopy);
    if strcmp(d.type, 'ontology_term')
        assertTrue(testCase, isstruct(v.angle_convention), [label ': a term is written']);
        verifyEqual(testCase, lower(char(v.angle_convention.name)), 'compass angle convention', label);
        verifyEqual(testCase, did2.schema.curieKey(char(v.angle_convention.node)), ...
            did2.schema.curieKey('EMPTY:0000606'), label);
    else
        verifyEqual(testCase, v.angle_convention, 'compass', label);
    end
    [x, known] = did2.schema.enumText(v.angle_convention, 'angle_convention');
    verifyEqual(testCase, {x, known}, {'compass', true}, label);
end
end

% ===================== readers ==============================================

function testThePressureCanonicalIsReadUnderEitherName(testCase)
for useCopy = [false true]
    if useCopy; useRenamed(testCase); end
    for name = {'mmhg', 'millimeters_of_mercury'}
        c = struct(name{1}, 760, 'source_numeric', 1, ...
            'source_unit', struct('node', 'om:atmosphere-standard', 'name', 'standard atmosphere'));
        r = did2.read.canonical(c, 'Class', 'pressure');
        label = sprintf('copy %d, written as %s', useCopy, name{1});
        verifyEqual(testCase, r.field, name{1}, label);
        verifyEqual(testCase, r.numbers, 760, label);
        r = did2.read.canonical(c, 'Class', 'pressure', 'Field', 'mmhg');
        verifyEqual(testCase, r.numbers, 760, [label ', Field mmhg']);
    end
end
% another class's field of the same name is not read under the new name
r = did2.read.canonical(struct('millimeters_of_mercury', 1), 'Field', 'mmhg');
verifyEmpty(testCase, r.numbers, 'with no class, a field is read only by the name asked');
end

function testTheRoundTripReadsEitherNameAndEitherForm(testCase)
% the round trip back to v1 is the same whether the document was written on
% the loaded set or on the copy: the statistics, the goodness and the
% response transform are read under either name / in either form
reports = cell(1, 2);
for useCopy = [false true]
    if useCopy; useRenamed(testCase); end
    v1 = tfBody();
    out = did2.convert.v1_to_v2({v1}, 'Validate', false, 'TargetVersion', 'did_v2');
    assertEmpty(testCase, out.quarantine, sprintf('copy %d: quarantined', useCopy));
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyNotEmpty(testCase, r.matched, sprintf('copy %d: the round trip inspected nothing', useCopy));
    reports{useCopy + 1} = r;
end
verifyEqual(testCase, sort(lostPaths(reports{2})), sort(lostPaths(reports{1})), ...
    'the same v1 paths are lost on both');
verifyEqual(testCase, sort(cellstr(reports{2}.unplaced)), sort(cellstr(reports{1}.unplaced)), ...
    'the same v2 content is unplaced on both');
verifyEqual(testCase, sort(cellstr(reports{2}.matched)), sort(cellstr(reports{1}.matched)), ...
    'the same v1 paths are matched on both');
for p = {'tuning_curve.stddev', 'tuning_curve.control_mean_stderr', 'fit_movshon.R2'}
    verifyTrue(testCase, any(endsWith(cellstr(reports{2}.matched), ['.' p{1}])), ...
        ['copy: not matched: ' p{1}]);
end
end

% ===================== helpers ==============================================

function useRenamed(testCase)
did2.schema.cache.setSchemaPath(testCase.TestData.renamed);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(testCase.TestData.src));
end

function checkRenamed(testCase, names, newName, oldName, where)
verifyTrue(testCase, any(strcmp(names, newName)), sprintf('%s: %s', where, strjoin(names, ', ')));
verifyFalse(testCase, any(strcmp(names, oldName)), sprintf('%s: %s', where, strjoin(names, ', ')));
end

function [sd, se] = statNames(path)
declared = did2.build.declaredField('tuning_curve', path).names;
sd = did2.schema.slotName('tuning_curve', 'stddev', declared);
se = did2.schema.slotName('tuning_curve', 'stderr', declared);
end

function checkWritten(testCase, s, want, oldName, label)
t = did2.schema.slotRenames();
row = t(strcmp({t.class}, 'tuning_curve') & strcmp({t.old}, oldName));
both = {row.old, row.new};
other = setdiff(both, {want});
verifyTrue(testCase, isfield(s, want), sprintf('%s: no %s', label, want));
verifyFalse(testCase, isfield(s, other{1}), sprintf('%s: %s written', label, other{1}));
end

function t = fitTransformOf(e)
t = '';
if isstruct(e) && isfield(e, 'response_transform') && ~isempty(e.response_transform)
    t = did2.schema.enumText(e.response_transform, 'response_transform');
end
end

function type = fitTransformType(leaf)
% the declared type of response_transform on the fit entries of LEAF's class
cls = did2.unittest.helpers.classKey(leaf);
[b, inBlock] = did2.unittest.helpers.resultBlockName(cls);
if inBlock
    type = did2.build.declaredField(cls, [b '.model_fit.response_transform']).type;
else
    type = did2.build.declaredField('tuning_curve', 'value.model_fit.response_transform').type;
end
end

function c = asCell(x)
if iscell(x)
    c = reshape(x, 1, []);
elseif isstruct(x)
    c = num2cell(reshape(x, 1, []));
else
    c = {};
end
end

function c = lostPaths(r)
c = {};
if isfield(r, 'lost') && ~isempty(r.lost)
    c = {r.lost.path};
end
end

function leaf = tfLeaf(testCase)
out = did2.convert.migrators_j.temporal_frequency_tuning(tfBody());
leaf = leafOf(testCase, out, 'temporal_frequency_tuning_calculation');
end

function leaf = oridirLeaf(testCase, coordinates)
body = struct();
body.document_class = struct('class_name', 'orientation_direction_tuning', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'od_elem_1'), ...
                    struct('name', 'stimulus_tuningcurve_id', 'value', 'tc_od_1')];
body.base = struct('id', 'odt_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = calcApp('ndi.calc.vis.oridir_tuning');
props = struct('response_type', 'mean', 'coordinates', coordinates);
props.response_units = [];
% oridir_tuning.m:225-232, as testTuningCurveLevels' oridirCurve
tc = struct('direction', [0; 90; 180; 270], ...
    'mean',   [1; 5; 9; 3], 'stddev', [0.1; 0.2; 0.3; 0.4], ...
    'stderr', [0.05; 0.1; 0.15; 0.2]);
tc.individual        = [1.0 5.1 8.8 3.2; 1.1 4.9 9.2 2.8];
tc.raw_individual    = [1.0 5.1 8.8 3.2; 1.1 4.9 9.2 2.8];
tc.control_individual = [0.5 0.5 0.5 0.5; 0.4 0.4 0.4 0.4];
blk = struct();
blk.properties = props;
blk.tuning_curve = tc;
blk.significance = struct('visual_response_anova_p', 0.002, ...
                          'across_stimuli_anova_p', 0.031);
body.orientation_direction_tuning = blk;
out = did2.convert.migrators_j.orientation_direction_tuning(body);
leaf = leafOf(testCase, out, 'orientation_direction_tuning_calculation');
end

function leaf = leafOf(testCase, out, leafClass)
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
at = find(strcmp(names, leafClass), 1);
assertNotEmpty(testCase, at, sprintf('no %s; got: %s', leafClass, strjoin(names, ', ')));
leaf = out{at};
if isa(leaf, 'did2.document'); leaf = leaf.documentProperties; end
end

function body = tfBody()
% the writer-shaped temporal_frequency_tuning of testMigratorsJ
% (temporalFrequencyTuningBody): NDIcalc-vis-matlab temporal_frequency_tuning.m
body.document_class = struct('class_name', 'temporal_frequency_tuning', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
body.depends_on = [ struct('name', 'element_id', 'value', 'tf_elem_3'), ...
                    struct('name', 'stimulus_tuningcurve_id', 'value', 'tc_tf_9')];
body.base = struct('id', 'tft_1', 'session_id', 'sess_09', 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
body.app = calcApp('ndi.calc.vis.temporal_frequency_tuning');
props = struct('response_type', 'mean');
props.response_units = [];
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
tc.individual = [1.0 5.1 8.8 3.2; 1.1 4.9 9.2 2.8];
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
blk.abs = struct('fitless', fitless, 'fit_dog', fitDog);
body.temporal_frequency_tuning = blk;
end

function a = calcApp(name)
a = struct('name', name, 'version', '3c482d1', ...
    'url', 'https://github.com/VH-Lab/NDIcalc-vis-matlab', 'os', 'MACA64', ...
    'os_version', '15.4.1', 'interpreter', 'MATLAB', 'interpreter_version', '24.2');
end

function [txt, n] = renameField(txt, oldName, newName)
% rename every declared field OLDNAME to NEWNAME, as text (a jsondecode /
% jsonencode round trip would change what is tested); the count renamed
pat = ['"name":(\s*)"' oldName '"'];
n = numel(regexp(txt, pat));
txt = regexprep(txt, pat, ['"name":$1"' newName '"']);
end

function [txt, n] = toTerm(txt, fieldName)
% make every declared field FIELDNAME an ontology_term as the schema declares
% one (e.g. a statistic's `variable`): its type, its blank and default values
% a term, its enum dropped, and its two sub-fields `node` and `name` (the
% builder builds an ontology_term from its declared sub-fields, and refuses
% one that declares none: did2:build:unknownType); the count changed
pat = ['("name":\s*"' fieldName '",\s*"type":\s*)"char"(,\s*"blank_value":\s*)""' ...
    '(,\s*"default_value":\s*)""'];
n = numel(regexp(txt, pat));
txt = regexprep(txt, pat, '$1"ontology_term"$2{"node": "", "name": ""}$3{"node": "", "name": ""}');
% its constraints: the enum is the term list now (the field's own, the first
% "constraints" after its name)
% (never past it: the match may not cross another "constraints")
if n > 0
    txt = regexprep(txt, ['("name":\s*"' fieldName '",\s*"type":\s*"ontology_term"' ...
        '(?:(?!"constraints").)*"constraints":\s*)\{\s*"enum":\s*\[[^\]]*\]\s*\}'], ...
        ['$1{}, "fields": [' termSubField('node', 'The CURIE.') ', ' ...
         termSubField('name', 'The human-readable label.') ']']);
end
end

function s = termSubField(name, doc)
% one char sub-field of an ontology_term, as did-schema declares `node` / `name`
s = ['{"name": "' name '", "type": "char", "blank_value": "", "default_value": "", ' ...
    '"mustBeNonEmpty": false, "mustBeScalar": true, "mustNotHaveNaN": false, ' ...
    '"queryable": true, "ontology": null, "documentation": "' doc '", "constraints": {}}'];
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('testSpelledOutNames:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
