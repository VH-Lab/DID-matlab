function tests = testContrastSensitivitySharedFitEntry
%TESTCONTRASTSENSITIVITYSHAREDFITENTRY Contrast sensitivity's fit metrics,
%   under `metrics` or flat, as the loaded schema declares them.
%
%   [the shared fit entry] (Decided by Jess Haley, 2026-12-29, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#741 D4):
%   the six fitted calculators share one fit entry (`model_fit.json`'s
%   fields with `power` kept, plus optional `response_transform` and
%   `conditions`); each keeps its own `metrics` with its own types, and
%   contrast sensitivity's metrics (sensitivity, relative_max_gain, the
%   half-maximum point, saturation_index) move under `metrics`, still
%   `matrix`. DID-matlab follows first: jContrastSensitivityValue writes them
%   where the loaded schema declares them, and the round trip (csfBlock)
%   reads both places. Every test here runs on two copies of the schema in
%   use, one declaring the metrics flat and one under `metrics`
%   (did2.unittest.helpers.contrastMetricsSchema), so both shapes are
%   exercised whatever did-schema `main` holds.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function testTheMetricsGoWhereTheSchemaDeclaresThem(testCase)
v1 = writerOutput();
for nested = [false true]
    did2.unittest.helpers.contrastMetricsSchema(testCase, nested);
    label = sprintf('metrics nested = %d', nested);
    out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
    verifyEmpty(testCase, out.quarantine, [label ': quarantined']);
    verifyEmpty(testCase, out.passthrough, [label ': carried as v1']);
    fits = fitsOf(testCase, out, label);
    % the denominator: every fit is inspected, and there are some
    assertNotEmpty(testCase, fits, [label ': no fits inspected']);
    hm = halfMaximumName(nested);
    names = {'sensitivity', 'relative_max_gain', hm, 'saturation_index'};
    nWith = 0;
    for k = 1:numel(fits)
        e = fits{k};
        where = sprintf('%s: model_fit %d', label, k);
        flat = names(isfield(e, names));
        if nested
            verifyEmpty(testCase, flat, [where ': metrics flat: ' strjoin(flat, ', ')]);
            if isfield(e, 'metrics')
                nWith = nWith + 1;
                verifyTrue(testCase, isstruct(e.metrics) && isscalar(e.metrics), where);
                verifyTrue(testCase, all(isfield(e.metrics, names)), ...
                    [where ': metrics lacks ' strjoin(names(~isfield(e.metrics, names)), ', ')]);
            end
        else
            verifyFalse(testCase, isfield(e, 'metrics'), [where ': has metrics']);
            if ~isempty(flat)
                nWith = nWith + 1;
                verifyEqual(testCase, flat, names, [where ': flat metrics']);
            end
        end
    end
    verifyEqual(testCase, nWith, numel(fits), ...
        sprintf('%s: %d of %d fits hold their metrics', label, nWith, numel(fits)));
    r = did2.convert.roundtrip.check(v1, out.migrated);
    did2.unittest.helpers.verifyRoundTrip(testCase, r, ['contrast sensitivity, ' label], {});
end
end

function testTheSameValuesInEitherPlace(testCase)
% the metrics are moved, not changed: still matrices, the same numbers
v1 = writerOutput();
did2.unittest.helpers.contrastMetricsSchema(testCase, false);
flatFits = fitsOf(testCase, did2.convert.v1_to_v2(v1, 'Validate', true, ...
    'TargetVersion', 'did_v2'), 'flat');
did2.unittest.helpers.contrastMetricsSchema(testCase, true);
nestFits = fitsOf(testCase, did2.convert.v1_to_v2(v1, 'Validate', true, ...
    'TargetVersion', 'did_v2'), 'nested');
assertEqual(testCase, numel(nestFits), numel(flatFits));
assertNotEmpty(testCase, flatFits);
for k = 1:numel(flatFits)
    a = flatFits{k};
    b = nestFits{k};
    for m = {'sensitivity', 'relative_max_gain', 'saturation_index'}
        verifyEqual(testCase, b.metrics.(m{1}), a.(m{1}), sprintf('fit %d %s', k, m{1}));
    end
    verifyEqual(testCase, b.metrics.(halfMaximumNameIn(b.metrics)), ...
        a.(halfMaximumNameIn(a)), sprintf('fit %d half-maximum point', k));
    for f = reshape(setdiff(fieldnames(a), {'sensitivity', 'relative_max_gain', ...
            'saturation_index', 'half_maximum_below', 'c50'}), 1, [])
        verifyEqual(testCase, b.(f{1}), a.(f{1}), sprintf('fit %d %s', k, f{1}));
    end
end
end

function testAFitMigratedFlatReadsBackOnTheNestedSchema(testCase)
% a document migrated before the move holds its metrics flat; once the
% schema nests them, its round trip still loses nothing
v1 = writerOutput();
did2.unittest.helpers.contrastMetricsSchema(testCase, false);
out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
did2.unittest.helpers.contrastMetricsSchema(testCase, true);
r = did2.convert.roundtrip.check(v1, out.migrated);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'migrated flat, read on the nested schema', {});
end

function testMetricsInBothPlacesAreReported(testCase)
% a fit holding a metric both under `metrics` and flat is reported by the
% round trip, not read silently
v1 = writerOutput();
did2.unittest.helpers.contrastMetricsSchema(testCase, true);
out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
docs = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
k = find(cellfun(@(s) strcmp(char(s.document_class.class_name), ...
    'contrast_sensitivity_calculation'), docs), 1);
assertNotEmpty(testCase, k);
val = did2.unittest.helpers.valueCell(docs{k});
mf = val.model_fit;
if iscell(mf)
    mf{1}.sensitivity = mf{1}.metrics.sensitivity;
else
    mf = num2cell(mf);
    mf{1}.sensitivity = mf{1}.metrics.sensitivity;
end
val.model_fit = mf;
docs{k} = did2.unittest.helpers.withValueCell(docs{k}, val, 'contrast_sensitivity');
r = did2.convert.roundtrip.check(v1, docs);
verifyNotEmpty(testCase, r.unplaced, 'metrics in both places went unreported');
verifyTrue(testCase, any(contains(r.unplaced, 'both under metrics and flat')), ...
    strjoin(r.unplaced, '; '));
end

% ===================== helpers =========================================

function v1 = writerOutput()
% ndi.calc.vis.contrast_sensitivity's own stored output (NDIcalc-vis-matlab),
% as testRawV1RoundTripTuning reads it
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_writer_outputs', ...
    'contrastsensitivity_calc.mock.1.json');
v1 = jsondecode(fileread(f));
end

function fits = fitsOf(testCase, out, label)
leaf = [];
for k = 1:numel(out.migrated)
    s = out.migrated{k}.toStruct();
    if strcmp(char(s.document_class.class_name), 'contrast_sensitivity_calculation')
        leaf = s;
        break;
    end
end
assertNotEmpty(testCase, leaf, [label ': no contrast_sensitivity_calculation']);
val = did2.unittest.helpers.valueCell(leaf);
fits = {};
if isfield(val, 'model_fit')
    fits = val.model_fit;
end
if isstruct(fits); fits = num2cell(reshape(fits, 1, [])); end
end

function name = halfMaximumName(nested)
path = {'value', 'model_fit', 'half_maximum_below'};
if nested
    path = {'value', 'model_fit', 'metrics', 'half_maximum_below'};
end
name = 'c50';
if did2.unittest.helpers.schemaDeclares('contrast_sensitivity_calculation', path)
    name = 'half_maximum_below';
end
end

function name = halfMaximumNameIn(s)
name = 'c50';
if isfield(s, 'half_maximum_below'); name = 'half_maximum_below'; end
end
