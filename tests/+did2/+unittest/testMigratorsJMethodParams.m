function tests = testMigratorsJMethodParams
%TESTMIGRATORSJMETHODPARAMS The spike-processing-parameters family -> ONE
%   `method_parameters` class (TargetVersion 'V_eta').
%
%   Four did_v1 settings classes fold into one generic document
%   (TEAM-SIGN-OFF 2026-08-09, did-schema/schemas/V_eta_method_parameters_plan.md):
%
%     spike_extraction_parameters               a GLOBAL protocol, no v1 edges
%     spike_extraction_parameters_modification  the same 15 fields + scope +
%                                               lineage (v1 stores a FULL copy,
%                                               never a diff)
%     sorting_parameters                        a GLOBAL protocol, no bound
%                                               variables by decision
%     vmspikefilteringparameters                folds ONLY when `spiketimes`
%                                               (OUTPUT data in a config class)
%                                               is empty
%
%   THE FIXTURES ARE THE NDI TEMPLATES, FIELD FOR FIELD. Every body below was
%   transcribed from `git show origin/main:<path>` in NDI-matlab, not from a
%   DID-side schema -- fixtures built from our own schema are how a migrator
%   comes to read fields no real document has (V_eta_ground_truth_plan.md), and
%   this family already had one instance of that: vmspikefilteringparameters'
%   old tombstone declared `filter_type`/`filter_window`, neither of which the
%   template has.
%
%     .../database_documents/apps/spikeextractor/spike_extraction_parameters.json
%     .../database_documents/apps/spikeextractor/spike_extraction_parameters_modification.json
%     .../database_documents/apps/spikesorter/sorting_parameters.json
%     .../database_documents/apps/vhlab_voltage2firingrate/vmspikefilteringparameters.json
%
%   Most tests run with Validate=false so they assert the TRANSFORM without
%   needing a V_eta schema cache; testMethodParametersValidatesAgainstItsSchema
%   turns validation ON, because "the fold and the schema agree" is not
%   something the other tests can prove.
%
%   Do not merge these into testMigratorsJ -- that file is being edited
%   concurrently.
%
%   Run with:  results = runtests('did2.unittest.testMigratorsJMethodParams');

tests = functiontests(localfunctions);
end

% ===================== harness =============================================

function out = runJ(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function d = onlyClass(testCase, out, className)
%ONLYCLASS The single migrated document of CLASSNAME (fails if not exactly one).
d = [];
n = 0;
for k = 1:numel(out.migrated)
    if strcmp(did2.unittest.helpers.classKey(out.migrated{k}), className)
        d = out.migrated{k};
        n = n + 1;
    end
end
% assert, not verify: every caller dereferences the result immediately, so
% continuing past a miss would report a confusing MATLAB error instead of the
% real one.
assertEqual(testCase, n, 1, sprintf('expected exactly one %s document', className));
end

function s = bag(doc)
%BAG The source's settings, read back as a struct. did-schema #88 has no
%   `other` bag: every setting is a `method.parameters` entry, a nested field
%   named with dots ('filter.do filter') and its value in quantity / text /
%   term / count. This rebuilds the struct the pre-#88 bag held, so a test can
%   still ask for bag(d).filter.filter_type.
s = struct();
list = doc.get('method.parameters');
if isstruct(list); list = num2cell(list); end
for k = 1:numel(list)
    e = list{k};
    parts = strsplit(char(e.variable.name), '.');
    parts = cellfun(@(x) matlab.lang.makeValidName(strrep(strtrim(x), ' ', '_')), ...
        parts, 'UniformOutput', false);
    if isfield(e, 'numeric') && ~isempty(e.numeric)   % the new numeric shape
        v = e.numeric;
    elseif isfield(e, 'text') && ~isempty(e.text)
        v = e.text;
    elseif isfield(e, 'term') && ~isempty(e.term)
        v = e.term.name;
    elseif isfield(e, 'count') && ~isempty(e.count)
        v = e.count;
    else
        v = [];
    end
    s = setfield(s, parts{:}, v); %#ok<SFLD>
end
end

function v = depValue(doc, name)
% READ THE EDGE TOLERANTLY. A depends_on entry is spelled `value` on a body a
% migrator built and `document_id` once did2.convert.universalRenames has
% normalised it (universalRenames.m:369-422); BOTH shapes are live on this path,
% because a fold builds its edges while a passthrough's came through the rename.
% Precedence copied from +did2/+validate/references.m -- document_id first, then
% value. Reading one spelling broke two tests in testMigratorsJ already.
v = '';
s = doc;
if isa(doc, 'did2.document')
    s = doc.toStruct();
end
if ~isfield(s, 'depends_on') || isempty(s.depends_on)
    return;
end
for k = 1:numel(s.depends_on)
    d = s.depends_on(k);
    if ~isfield(d, 'name') || ~strcmp(char(d.name), name)
        continue;
    end
    if isfield(d, 'document_id') && ~isempty(d.document_id)
        v = char(d.document_id);
    elseif isfield(d, 'value') && ~isempty(d.value)
        v = char(d.value);
    end
    return;
end
end

function names = edgeNames(doc)
names = {};
s = doc;
if isa(doc, 'did2.document')
    s = doc.toStruct();
end
if ~isfield(s, 'depends_on') || isempty(s.depends_on)
    return;
end
for k = 1:numel(s.depends_on)
    names{end+1} = char(s.depends_on(k).name); %#ok<AGROW>
end
end

function e = paramEntry(testCase, doc, variableName)
%PARAMENTRY The one `parameter` row whose bound variable is VARIABLENAME.
list = doc.get('method.parameters');
for k = 1:numel(list)
    if strcmp(list(k).variable.name, variableName)
        e = list(k);
        return;
    end
end
% assert so the miss is reported as the miss, rather than as a field error on
% the blank stand-in the caller would otherwise dereference.
assertFail(testCase, sprintf('no parameter entry for variable "%s"', variableName));
e = struct('variable', struct('node', '', 'name', ''), 'source_unit', '', ...
    'numeric', NaN, 'source_numeric', '');
end

function names = paramVariables(doc)
list = doc.get('method.parameters');
names = {};
for k = 1:numel(list)
    names{end+1} = list(k).variable.name; %#ok<AGROW>
end
end

% ===================== fixtures: the NDI templates =========================

function v1 = extractionBody(id, name, sessionId)
% spike_extraction_parameters.json, verbatim: superclasses base + app, NO
% depends_on key at all, and the fifteen settings with the template's defaults.
v1 = struct();
v1.document_class = struct('class_name', 'spike_extraction_parameters', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'app',  'class_version', '1.0.0')]);
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', id, 'session_id', sessionId, 'name', name, ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.app = appBlock();
v1.spike_extraction_parameters = extractionSettings();
end

function s = extractionSettings()
s = struct( ...
    'center_range_time',   0.0005, ...
    'overlap',             0.5, ...
    'read_time',           30, ...
    'refractory_time',     0.001, ...
    'spike_start_time',    -0.00045, ...
    'spike_end_time',      0.001, ...
    'do_filter',           1, ...
    'filter_type',         'cheby1high', ...
    'filter_low',          0, ...
    'filter_high',         300, ...
    'filter_order',        4, ...
    'filter_ripple',       0.8, ...
    'threshold_method',    'standard_deviation', ...
    'threshold_parameter', -4, ...
    'threshold_sign',      -1);
end

function a = appBlock()
% ndi.app/newdocument (src/ndi/+ndi/app.m:105-114) fills all seven. The v1 field
% names are `name`/`version`; did2.convert.universalRenames rewrites them to
% `app_name`/`app_version` before the migrator sees them, so the fixture uses
% the v1 spelling and lets the rename happen -- testing the real path.
%
% 2026-10-26: WITHOUT the four run-environment fields the writer also fills
% (os, os_version, interpreter, interpreter_version). A document whose app
% block names them is carried whole as v1 ([small unread settings] (1), Jess
% Haley, 2026-10-26; withRunEnvironment and
% testAnAppNamingTheRunEnvironmentIsCarriedAsV1), so the fold tests use the
% block without them.
a = struct('name', 'ndi_app_spikeextractor', 'version', '1.2.3', ...
    'url', 'https://github.com/VH-Lab/NDI-matlab');
end

function v1 = withRunEnvironment(v1)
% the four fields ndi.app/newdocument stamps beside name/version/url
v1.app.os = 'MACA64';
v1.app.os_version = '14.5';
v1.app.interpreter = 'MATLAB';
v1.app.interpreter_version = '24.1';
end

function v1 = modificationBody(id, name, sessionId, baseParamsId, elementId, epochString)
% spike_extraction_parameters_modification.json + WHAT THE WRITER ADDS. The
% template declares superclasses base + app and NO epochid, but
% spikeextractor.m:309-313 sets 'epochid.epochid' on every one it writes -- so
% the fixture carries the epochid block. Where template and writer disagree, the
% writer wins.
v1 = struct();
v1.document_class = struct('class_name', 'spike_extraction_parameters_modification', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'app',  'class_version', '1.0.0')]);
v1.depends_on = [ ...
    struct('name', 'extraction_parameters_id', 'value', baseParamsId), ...
    struct('name', 'element_id',               'value', elementId)];
v1.base = struct('id', id, 'session_id', sessionId, 'name', name, ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.app = appBlock();
v1.epochid = struct('epochid', epochString);
v1.spike_extraction_parameters_modification = extractionSettings();
end

function v1 = sortingBody(id, name, sessionId)
% sorting_parameters.json, verbatim: base + app, no depends_on, six knobs.
v1 = struct();
v1.document_class = struct('class_name', 'sorting_parameters', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'app',  'class_version', '1.0.0')]);
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', id, 'session_id', sessionId, 'name', name, ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.app = struct('name', 'ndi_app_spikesorter', 'version', '1.2.3', ...
    'url', '');   % no run environment: see appBlock
v1.sorting_parameters = struct('graphical_mode', 1, 'num_pca_features', 10, ...
    'interpolation', 3, 'min_clusters', 3, 'max_clusters', 10, 'num_start', 5);
end

function v1 = vmspikeBody(id, sessionId, elementId, epochString, spiketimes)
% vmspikefilteringparameters.json, verbatim -- INCLUDING the two shapes that
% look like mistakes and are not: `threshold` is the STRING "0.030" (its own
% schema_documents pair calls it a number), and `rm60Hz` is camelCase, which
% universalRenames turns into `rm60_hz`.
v1 = struct();
v1.document_class = struct('class_name', 'vmspikefilteringparameters', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base',    'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid', 'class_version', '1.0.0'), ...
                      struct('class_name', 'app',     'class_version', '1.0.0')]);
v1.depends_on = struct('name', 'element_id', 'value', elementId);
v1.base = struct('id', id, 'session_id', sessionId, 'name', 'vmfilter', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.app = struct('name', 'vhlab_voltage2firingrate', 'version', '0.9', ...
    'url', '');   % no run environment: see appBlock
v1.epochid = struct('epochid', epochString);
v1.vmspikefilteringparameters = struct( ...
    'sampling_rate',     0, ...
    'new_sampling_rate', 0, ...
    'threshold',         '0.030', ...
    'spiketimes',        spiketimes, ...
    'filter_algorithm',  '0', ...
    'filter_algorithm_parameters', struct( ...
        'filter_algorithm_parameter_name',  '', ...
        'filter_algorithm_parameter_value', ''), ...
    'rm60Hz',            1, ...
    'refract',           0.0025);
end

% ===================== spike_extraction_parameters =========================

function testExtractionFoldsToMethodParametersPreservingIdAndName(testCase)
% THE LOAD-BEARING ASSERTION OF THE WHOLE FAMILY. base.id is pointed at by three
% NDI templates (spikewaves, spike_clusters, and the _modification class) and
% base.name is queried by exact_string at spikeextractor.m:372, so a fold that
% moved either would break consumers that pass through untouched in pass 1.
out = runJ(extractionBody('sep_1', 'default', 'sess_A'));
verifyEmpty(testCase, out.quarantine);
d = onlyClass(testCase, out, 'method');
verifyEqual(testCase, d.get('document_class.schema_version'), 'did_v2');
verifyEqual(testCase, d.get('base.id'), 'sep_1');
verifyEqual(testCase, d.get('method.name'), 'default');
% and again on the declared field that exists for that query
verifyEqual(testCase, d.get('method.name'), 'default');
end

function testExtractionEmitsTheFourBoundVariables(testCase)
% The four settings with a decided meaning are named parameters. UPDATED for
% did-schema #88 (V_eta_method_plan.md, ONE method shape): every setting is an
% entry of the same `method.parameters` list -- the bound four and the rest of
% the former bag alike -- so the four are asserted PRESENT, not exclusive.
d = onlyClass(testCase, runJ(extractionBody('sep_2', 'default', 'sess_A')), ...
    'method');
v = paramVariables(d);
% UPDATED 2026-12-01 for the decided terms ([spike extractor settings terms],
% [fixture terms F2 and F13-F16], [spike waveform window is start and end],
% Jess Haley, did-schema did_v2_go_forward_class_audit.md)
for name = decidedExtractionNames()
    verifyTrue(testCase, any(strcmp(v, name{1})), sprintf('%s missing', name{1}));
end
for name = {'refractory period', 'waveform window start', 'waveform window duration'}
    verifyFalse(testCase, any(strcmp(v, name{1})), sprintf('%s is still written', name{1}));
end
verifyFalse(testCase, any(strcmp(v, 'threshold method')), ...
    'a recognised threshold method is absorbed into the named threshold');
end


function testExtractionRefractoryPeriodUnifiesWithVmspikeRefract(testCase)
% The losslessness win the extraction exists for: refractory_time (0.001) and
% vmspikefilteringparameters.refract (0.0025) are two v1 names for ONE concept,
% and after the fold a query can see that. Asserted here on both sides at once.
dExtract = onlyClass(testCase, runJ(extractionBody('sep_3', 'default', 'sess_A')), ...
    'method');
dVm = onlyClass(testCase, runJ(vmspikeBody('vm_3', 'sess_A', 'elem_1', 't00001', '')), ...
    'method');
a = paramEntry(testCase, dExtract, 'detection refractory period');
b = paramEntry(testCase, dVm, 'detection refractory period');
verifyEqual(testCase, a.numeric, 0.001, 'AbsTol', 1e-12);
verifyEqual(testCase, b.numeric, 0.0025, 'AbsTol', 1e-12);
verifyEqual(testCase, a.variable.name, b.variable.name);
end

function testExtractionWaveformWindowIsStartAndEnd(testCase)
% INVERTED 2026-12-01 (was testExtractionWaveformWindowIsAnchorPlusExtent).
% [spike waveform window is start and end] (Decided by Jess Haley, 2026-12-01,
% did-schema did_v2_go_forward_class_audit.md): the window is written as v1
% has it, spike_start_time under the registered EMPTY:0000281 "analysis window
% start" and spike_end_time under EMPTY:0000282 "analysis window end"; no
% duration is computed.
d = onlyClass(testCase, runJ(extractionBody('sep_4', 'default', 'sess_A')), ...
    'method');
st = paramEntry(testCase, d, 'analysis window start');
en = paramEntry(testCase, d, 'analysis window end');
verifyEqual(testCase, st.numeric, -0.00045, 'AbsTol', 1e-12);
verifyEqual(testCase, en.numeric, 0.001, 'AbsTol', 1e-12);
% v1 stored numbers: the source's numbers ([numeric shape details] (1))
verifyEqual(testCase, st.source_numeric, -0.00045);
verifyEqual(testCase, en.source_numeric, 0.001);
verifyFalse(testCase, any(strcmp(paramVariables(d), 'waveform window duration')));
end


function testExtractionSourceUnitIsEmptyBecauseV1RecordsNone(testCase)
d = onlyClass(testCase, runJ(extractionBody('sep_5', 'default', 'sess_A')), ...
    'method');
r = paramEntry(testCase, d, 'detection refractory period');
w = paramEntry(testCase, d, 'analysis window start');
verifyTrue(testCase, ~isfield(r, 'source_unit') || isempty(r.source_unit));
verifyTrue(testCase, ~isfield(w, 'source_unit') || isempty(w.source_unit));
end


function testExtractionThresholdSplitsByMethodStandardDeviation(testCase)
% The threshold splits into TWO variables and the method field disappears into
% that choice. A standard-deviation multiple and an absolute level are not the
% same quantity; making the dimension depend on a sibling `threshold_method`
% field is the same mistake as a `unit` field.
d = onlyClass(testCase, runJ(extractionBody('sep_6', 'default', 'sess_A')), ...
    'method');
e = paramEntry(testCase, d, 'standard-deviation threshold');
verifyEqual(testCase, e.numeric, -4, 'AbsTol', 1e-12);
verifyEqual(testCase, e.source_numeric, -4, 'v1 stored a number ([numeric shape details] (1))');
% consumed into the variable, so it must NOT also sit in the bag
b = bag(d);
verifyFalse(testCase, isfield(b, 'threshold_method'));
verifyFalse(testCase, isfield(b, 'threshold_parameter'));
end

function testExtractionThresholdSplitsByMethodAbsolute(testCase)
% The writer enumerates exactly two methods and errors on anything else
% (spikeextractor.m:211-225), so 'absolute' is the other half of a CLOSED set --
% and it lands on the same variable vmspikefilteringparameters.threshold uses.
v1 = extractionBody('sep_7', 'default', 'sess_A');
v1.spike_extraction_parameters.threshold_method = 'absolute';
v1.spike_extraction_parameters.threshold_parameter = -0.05;
d = onlyClass(testCase, runJ(v1), 'method');
% [spike extractor settings terms] F6 (Jess Haley, 2026-12-01): NCIT:C48228
e = paramEntry(testCase, d, 'Threshold');
verifyEqual(testCase, e.numeric, -0.05, 'AbsTol', 1e-12);
verifyFalse(testCase, any(strcmp(paramVariables(d), 'standard-deviation threshold')));
end

function testUnknownThresholdMethodIsNotGivenADimension(testCase)
% An unrecognised threshold method gets no named threshold; its method and
% parameter are carried as plain entries. UPDATED for #88 (one list).
v1 = extractionBody('sep_8', 'default', 'sess_A');
v1.spike_extraction_parameters.threshold_method = 'median_absolute_deviation';
d = onlyClass(testCase, runJ(v1), 'method');
v = paramVariables(d);
verifyFalse(testCase, any(strcmp(v, 'standard-deviation threshold')));
verifyFalse(testCase, any(strcmp(v, 'Threshold')));
b = bag(d);
verifyEqual(testCase, b.threshold_method, 'median_absolute_deviation');
verifyEqual(testCase, b.threshold_parameter, -4);
end


function testExtractionTailIsKeptWholeNotDropped(testCase)
% UPDATED for #88: 'overlap' is written with its registry label, 'Overlap'
% (NCIT:C54669).
d = onlyClass(testCase, runJ(extractionBody('sep_9', 'default', 'sess_A')), ...
    'method');
b = bag(d);
% UPDATED 2026-12-01: center_range_time, read_time and threshold_sign take the
% decided terms ([fixture terms F2 and F13-F16] F2, [spike extractor settings
% terms] F3, F6)
verifyEqual(testCase, paramEntry(testCase, d, 'peak search window duration').numeric, ...
    0.0005, 'AbsTol', 1e-12);
verifyEqual(testCase, b.Overlap, 0.5, 'AbsTol', 1e-12);
verifyEqual(testCase, paramEntry(testCase, d, 'processing segment duration').numeric, ...
    30, 'AbsTol', 1e-12);
verifyEqual(testCase, paramEntry(testCase, d, 'threshold crossing direction').numeric, -1);
verifyEqual(testCase, b.filter.filter_type, 'cheby1high');
verifyEqual(testCase, b.filter.filter_low, 0);
verifyEqual(testCase, b.filter.filter_high, 300);
verifyEqual(testCase, b.filter.filter_order, 4);
verifyEqual(testCase, b.filter.filter_ripple, 0.8, 'AbsTol', 1e-12);
verifyEqual(testCase, b.filter.do_filter, 1);
end


function testAnUnknownFieldCarriesTheDocument(testCase)
% INVERTED 2026-12-01 (was testExtractionCarriesAnUnknownFieldRatherThanDroppingIt,
% which asserted the field arrived in the bag as a name-only setting).
% [unknown v1 field carries the document] (Decided by Jess Haley, 2026-12-01,
% did-schema did_v2_go_forward_class_audit.md): a v1 field a migrator does not
% know makes the document carry whole as v1, so the term check never refuses
% it and nothing is lost -- for each of the three settings classes that fold.
bodies = {extractionBody('sep_10', 'default', 'sess_A'), ...
    modificationBody('sepm_10', 'default', 'sess_A', 'sep_1', 'elem_9', 't00042'), ...
    vmspikeBody('vm_10', 'sess_A', 'elem_9', 't00042', '')};
for k = 1:numel(bodies)
    v1 = bodies{k};
    cn = v1.document_class.class_name;
    v1.(cn).some_future_knob = 17;
    out = runJ(v1);
    verifyEmpty(testCase, out.quarantine, cn);
    verifyEqual(testCase, numel(out.migrated), 1, [cn ': one document, the v1 source']);
    verifyEqual(testCase, out.migrated{1}.get('document_class.class_name'), cn);
    verifyEqual(testCase, out.migrated{1}.get([cn '.some_future_knob']), 17, cn);
    notes = out.summary.migration_notes;
    verifyTrue(testCase, isfield(notes, 'carried_as_v1') ...
        && contains(strjoin(cellstr(notes.carried_as_v1.distinct_details), ' '), ...
        'some_future_knob'), cn);
end
end

function testExtractionHasNoScopeEdgesAtAll(testCase)
% NEVER EMIT AN EMPTY REQUIRED EDGE -- and never emit an empty OPTIONAL one
% either, which is what actually produced the silent-loss census (an empty edge
% validates clean because references.m:90 skips it). This class has no v1
% dependencies at all, so subject_id / epoch_id / derived_from_id must be
% ABSENT, not present-and-blank.
d = onlyClass(testCase, runJ(extractionBody('sep_11', 'default', 'sess_A')), ...
    'method');
names = edgeNames(d);
verifyFalse(testCase, any(strcmp(names, 'subject_id')));
verifyFalse(testCase, any(strcmp(names, 'epoch_id')));
verifyFalse(testCase, any(strcmp(names, 'derived_from_id')));
end

function testExtractionAppBecomesASoftwareEntityWithAResolvingEdge(testCase)
% UPDATED for #88: method + software + the software's version assertion.
out = runJ(extractionBody('sep_12', 'default', 'sess_A'));
verifyEqual(testCase, numel(out.migrated), 3);
mp = onlyClass(testCase, out, 'method');
sw = onlyClass(testCase, out, 'software');
verifyEqual(testCase, sw.get('entity.name'), 'ndi_app_spikeextractor');
verifyEqual(testCase, sw.get('entity.local_identifier'), 'ndi_app_spikeextractor@1.2.3');
verifyEqual(testCase, depValue(sw, 'session_id'), 'sess_A');
verifyEqual(testCase, depValue(mp, 'software_id'), sw.get('base.id'));
verifyEqual(testCase, cellstr(sw.get('entity.global_identifier')), ...
    {'https://github.com/VH-Lab/NDI-matlab'});
end


function testAnAppNamingTheRunEnvironmentIsCarriedAsV1(testCase)
% INVERTED 2026-10-26 (was testExtractionParksTheEnvironmentFieldsRatherThan
% DroppingThem, which asserted they were dropped from the method). [small
% unread settings] (1) (Jess Haley, 2026-10-26): the OS is where the settings
% were SAVED, not a property of the recipe; v2 records a run's OS and
% interpreter on the calculation and `method` gains no such link. So a
% settings document whose app block names any of the four is carried whole as
% v1, for each of the four classes.
bodies = {extractionBody('sep_13', 'default', 'sess_A'), ...
    modificationBody('sepm_13', 'default', 'sess_A', 'sep_1', 'elem_9', 't00042'), ...
    sortingBody('sp_13', 'default', 'sess_A'), ...
    vmspikeBody('vm_13', 'sess_A', 'elem_9', 't00042', [])};
for k = 1:numel(bodies)
    v1 = withRunEnvironment(bodies{k});
    out = runJ(v1);
    cn = v1.document_class.class_name;
    verifyEmpty(testCase, out.quarantine, cn);
    verifyEqual(testCase, numel(out.migrated), 1, [cn ': one document, the v1 source']);
    verifyEqual(testCase, numel(out.passthrough), 1, [cn ': recorded as a passthrough']);
    verifyEqual(testCase, out.migrated{1}.get('document_class.class_name'), cn);
    notes = out.summary.migration_notes;
    verifyTrue(testCase, isfield(notes, 'carried_as_v1') ...
        && contains(notes.carried_as_v1.distinct_details{1}, 'app.os'), cn);
end
% only the interpreter named is enough
v1 = extractionBody('sep_14b', 'default', 'sess_A');
v1.app.interpreter = 'MATLAB';
out = runJ(v1);
verifyEqual(testCase, out.migrated{1}.get('document_class.class_name'), ...
    'spike_extraction_parameters');
end


function testNoSoftwareIsMintedWithoutASessionToHangItOn(testCase)
% UPDATED for #88: every document belongs to a session (the session_id edge is
% required), so a parameters document with NO session id cannot be built at
% all. It is QUARANTINED with the builder's reason, not emitted with an invented
% session -- and no software is minted.
out = runJ(extractionBody('sep_14', 'default', ''));
verifyEmpty(testCase, out.migrated);
verifyEqual(testCase, numel(out.quarantine), 1);
verifyNotEmpty(testCase, regexp(out.quarantine(1).reason, 'SessionId', 'once'));
end


% ===================== spike_extraction_parameters_modification ============

function testModificationCarriesLineageScopeAndTheSamePayload(testCase)
out = runJ(modificationBody('sepm_1', 'default', 'sess_A', 'sep_1', 'elem_9', 't00042'));
verifyEmpty(testCase, out.quarantine);
d = onlyClass(testCase, out, 'method');
verifyEqual(testCase, d.get('base.id'), 'sepm_1');
verifyEqual(testCase, d.get('method.name'), 'default');
verifyEqual(testCase, depValue(d, 'parent_id'), 'sep_1');
verifyEqual(testCase, depValue(d, 'entity_id'), 'elem_9');
v = paramVariables(d);
for name = decidedExtractionNames()
    verifyTrue(testCase, any(strcmp(v, name{1})), sprintf('%s missing', name{1}));
end
end


function testModificationParksTheEpochStringInsteadOfInventingAnEdge(testCase)
% The epoch scope here is the WRITER's, not the template's: spikeextractor.m:310
% sets 'epochid.epochid' on a class whose template declares only base + app.
% Where template and writer disagree the writer wins, so the scope is real -- and
% a LIVE three-way lookup depends on it (spikeextractor.m:388-391 matches epoch
% AND element AND base parameter set at once).
%
% `epoch_id -> epoch` cannot be filled in pass 1: jEpochDocId answers '' for
% every did_v1 document by construction, because no source carries the edge and
% no migrator mints an `epoch` (#60). So the edge is OMITTED -- not written blank
% and not pointed at a document that does not exist -- and the string is parked.
d = onlyClass(testCase, ...
    runJ(modificationBody('sepm_2', 'default', 'sess_A', 'sep_1', 'elem_9', 't00042')), ...
    'method');
verifyFalse(testCase, any(strcmp(edgeNames(d), 'epoch_id')));
b = bag(d);
verifyEqual(testCase, b.epochid, 't00042');
end

function testModificationOmitsLineageWhenTheSourceEdgeIsEmpty(testCase)
% derived_from_id is optional and must never be written blank. An empty v1
% extraction_parameters_id means NO edge, not an edge to nowhere.
v1 = modificationBody('sepm_3', 'default', 'sess_A', '', 'elem_9', 't00042');
d = onlyClass(testCase, runJ(v1), 'method');
verifyFalse(testCase, any(strcmp(edgeNames(d), 'parent_id')));
verifyEqual(testCase, depValue(d, 'entity_id'), 'elem_9');
end

% ===================== sorting_parameters ==================================

function testSortingIsCarriedAsV1(testCase)
% INVERTED 2026-12-01 (were testSortingFoldsWithAnEmptyParameterListAndAFullBag
% and testSortingPreservesTheIdAndTheNameSpikesorterQueriesBy).
% [sorting_parameters carried as v1] (Decided by Jess Haley, 2026-12-01,
% did-schema did_v2_go_forward_class_audit.md): "`sorting_parameters` is
% carried as v1 until a dataset needs it: no corpus holds one, and its
% settings' meanings come from NDI's doc lines, not its code" (carry-183).
% The carried source keeps the id spike_clusters points at and the name
% spikesorter.m:373 queries by.
out = runJ(sortingBody('sp_1', 'default', 'sess_A'));
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 1, 'one document, the v1 source');
d = out.migrated{1};
verifyEqual(testCase, d.get('document_class.class_name'), 'sorting_parameters');
verifyEqual(testCase, d.get('base.id'), 'sp_1');
verifyEqual(testCase, d.get('base.name'), 'default');
verifyEqual(testCase, d.get('sorting_parameters.num_pca_features'), 10);
notes = out.summary.migration_notes;
verifyTrue(testCase, isfield(notes, 'carried_as_v1') ...
    && contains(notes.carried_as_v1.distinct_details{1}, '[carry-183]'));
end

% ===================== vmspikefilteringparameters ==========================

function testVmspikeFoldsWhenSpiketimesIsEmpty(testCase)
out = runJ(vmspikeBody('vm_1', 'sess_A', 'elem_1', 't00001', ''));
verifyEmpty(testCase, out.quarantine);
d = onlyClass(testCase, out, 'method');
verifyEqual(testCase, d.get('base.id'), 'vm_1');
verifyEqual(testCase, depValue(d, 'entity_id'), 'elem_1');
v = paramVariables(d);
verifyTrue(testCase, any(strcmp(v, 'detection refractory period')));
verifyTrue(testCase, any(strcmp(v, 'Threshold')));
verifyFalse(testCase, any(strcmp(v, 'threshold')), 'the raw threshold is not carried twice');
end


function testVmspikeThresholdKeepsItsVerbatimStringAndBecomesANumber(testCase)
d = onlyClass(testCase, runJ(vmspikeBody('vm_2', 'sess_A', 'elem_1', 't00001', '')), ...
    'method');
e = paramEntry(testCase, d, 'Threshold');
verifyEqual(testCase, e.numeric, 0.030, 'AbsTol', 1e-12);
verifyEqual(testCase, e.source_numeric, '0.030', 'v1 stored text: kept as text');
verifyTrue(testCase, ~isfield(e, 'source_unit') || isempty(e.source_unit));
end


function testVmspikeGuardsNonEmptySpiketimesWithAPassthrough(testCase)
% THE GUARD. `spiketimes` is OUTPUT data sitting in a configuration document. It
% is not a parameter and must not be folded into the settings bag, and there is
% no writer anywhere in NDI to document its encoding (seconds? sample indices?
% which clock?) -- which is exactly why its three sibling
% vhlab_voltage2firingrate classes are deferred passthroughs too.
%
% So a document that carries any is passed through UNCHANGED for the second
% pass: nothing is lost and nothing is invented. This is not a regression on
% today's behaviour either -- before this migrator existed, EVERY document of
% this class reached validation in its did_v1 shape.
out = runJ(vmspikeBody('vm_4', 'sess_A', 'elem_1', 't00001', [0.11 0.22 0.35]));
verifyEqual(testCase, numel(out.migrated), 1);
d = out.migrated{1};
verifyEqual(testCase, did2.unittest.helpers.classKey(d), 'vmspikefilteringparameters');
verifyEqual(testCase, d.get('base.id'), 'vm_4');
verifyEqual(testCase, d.get('vmspikefilteringparameters.spiketimes'), [0.11 0.22 0.35], ...
    'AbsTol', 1e-12);
% and the report can tell a deliberate passthrough from a successful fold
verifyEqual(testCase, out.summary.unconverted_count, 1);
end

function testVmspikeResamplingTargetIsOneInterval(testCase)
% INVERTED 2026-12-01 (was testVmspikeKeepsSamplingRateRatherThanDroppingIt).
% [vmspike resampling target is one interval] (Decided by Jess Haley,
% 2026-12-01, did-schema did_v2_go_forward_class_audit.md): the only writer
% puts the target sample interval in `new_sampling_rate`, so it is one
% parameter, "resampling target sample interval" (seconds); the unset
% `sampling_rate` (always 0) is not written.
v1 = vmspikeBody('vm_5', 'sess_A', 'elem_1', 't00001', '');
v1.vmspikefilteringparameters.new_sampling_rate = 1e-4;
d = onlyClass(testCase, runJ(v1), 'method');
e = paramEntry(testCase, d, 'resampling target sample interval');
verifyEqual(testCase, e.numeric, 1e-4, 'AbsTol', 1e-15);
b = bag(d);
verifyFalse(testCase, isfield(b, 'sampling_rate'), 'the unset sampling rate is written');
verifyFalse(testCase, isfield(b, 'new_sampling_rate'), 'the target is written twice');
end

function testVmspikeGroupsItsFilterSettingsIncludingTheRenamedRm60Hz(testCase)
% UPDATED for #88: the filter group's entries are `filter.`-prefixed parameters.
% `filter_algorithm_parameters` holds two EMPTY strings in the writer, so it has
% nothing to carry and no entry is invented for it.
d = onlyClass(testCase, runJ(vmspikeBody('vm_6', 'sess_A', 'elem_1', 't00001', '')), ...
    'method');
b = bag(d);
f = b.filter;
verifyEqual(testCase, f.rm60_hz, 1);
verifyEqual(testCase, f.filter_algorithm, '0');
verifyFalse(testCase, isfield(f, 'filter_algorithm_parameters'));
end

function testVmspikeParksItsEpochStringToo(testCase)
% Unlike _modification, this class DOES declare the epochid superclass in its
% template. Same treatment either way: no `epoch` document exists to point at in
% pass 1, so the string is parked instead of the edge being invented.
d = onlyClass(testCase, runJ(vmspikeBody('vm_7', 'sess_A', 'elem_1', 't00099', '')), ...
    'method');
verifyFalse(testCase, any(strcmp(edgeNames(d), 'epoch_id')));
b = bag(d);
verifyEqual(testCase, b.epochid, 't00099');
end

% ===================== validation ==========================================

function testMethodParametersValidatesAgainstItsSchema(testCase)
% VALIDATION ON -- the point every test above can only infer. The fold and the
% schema have to agree, and only a validating run proves they do: the validator
% is strict BOTH ways (undeclaredField on anything the block does not declare,
% missingField/emptyField on anything required that is absent).
%
% All four sources are driven at once, so a defect in any one of them fails
% here, and the software entity each fold mints is validated alongside.
%
% runJ deliberately passes Validate=false, so this calls v1_to_v2 directly.
% Requires the V_eta schema set on DID_SCHEMA_PATH (the quick gate assembles it
% from schemas/V_eta/{stable,draft,deprecated}).
v1 = { ...
    extractionBody('sep_v', 'default', 'sess_V'), ...
    modificationBody('sepm_v', 'default', 'sess_V', 'sep_v', 'elem_v', 't00042'), ...
    sortingBody('sp_v', 'default', 'sess_V'), ...
    vmspikeBody('vm_v', 'sess_V', 'elem_v', 't00001', '')};
out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
if ~isempty(out.quarantine)
    verifyFail(testCase, sprintf('%s quarantined under validation: %s', ...
        out.quarantine(1).class_name, out.quarantine(1).reason));
end
% 3 methods + 3 software entities, each with its version assertion (on
% did-schema #88 a software's version is a text_assertion about the entity),
% and the sorting_parameters source carried as v1 ([sorting_parameters
% carried as v1], Jess Haley, 2026-12-01)
verifyEqual(testCase, numel(out.migrated), 10);
n = 0;
for k = 1:numel(out.migrated)
    if strcmp(out.migrated{k}.get('document_class.class_name'), 'method')
        n = n + 1;
    end
end
verifyEqual(testCase, n, 3);
% and no empty required edge was manufactured on the way. An empty edge
% VALIDATES CLEAN (+did2/+validate/references.m:90 skips it), so the validating
% run above cannot see one -- this census is the only thing that can.
verifyTrue(testCase, isfield(out.silent_loss, 'empty_dependency_count'), ...
    sprintf('silent-loss audit did not run: %s', ...
        getfieldOrDefault(out.silent_loss, 'audit_failed', '<no reason given>')));
verifyEqual(testCase, out.silent_loss.empty_dependency_count, 0);
end

function names = decidedExtractionNames()
% the spike extraction settings' decided terms (jSpikeExtractionSettings)
names = {'detection refractory period', 'analysis window start', ...
    'analysis window end', 'standard-deviation threshold', ...
    'threshold crossing direction', 'peak search window duration', ...
    'processing segment duration'};
end

function v = getfieldOrDefault(s, name, default)
v = default;
if isstruct(s) && isfield(s, name)
    v = s.(name);
end
end
