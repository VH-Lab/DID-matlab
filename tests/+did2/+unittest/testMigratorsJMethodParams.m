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
%RUNJ Pass 1, then the epoch pass for what pass 1 deferred for its epoch.
%   [parked epochid is a link, not a term] (Jess Haley, 2026-12-01): a
%   settings document naming an epoch is deferred by pass 1 and migrated by
%   did2.convert.epochMint with its epoch link, so the fold tests run both,
%   with the epoch entity each deferred document names in the batch.
%   runPass1 is pass 1 alone.
out = withEpochPass(runPass1(v1), false);
end

function out = runPass1(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function out = withEpochPass(out, validate)
out = did2.unittest.helpers.withEpochPass(out, validate);
end

function d = settingsMethod(testCase, out)
%SETTINGSMETHOD The settings document's own `method`: the one with no term.
%   [multi-step methods are pipelines] (Jess Haley, 2026-12-01): a settings
%   document with a filter is a pipeline whose filter steps are methods too;
%   the settings method keeps the v1 id and has no term.
d = [];
n = 0;
for k = 1:numel(out.migrated)
    m = out.migrated{k};
    if ~strcmp(did2.unittest.helpers.classKey(m), 'method'); continue; end
    try
        t = m.get('term');
    catch
        t = [];
    end
    if isempty(t) || ~isstruct(t) || (isempty(t.node) && isempty(t.name))
        d = m;
        n = n + 1;
    end
end
assertEqual(testCase, n, 1, 'expected exactly one method with no term (the settings)');
end

function steps = pipelineSteps(testCase, out, v1Id)
%PIPELINESTEPS The methods of the pipeline with id V1ID, in order.
%   [the pipeline carries the v1 id] (Jess Haley, 2026-12-02): the pipeline
%   group keeps the v1 document's id; its steps' ids are minted.
docs = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
ids = cellfun(@(b) char(did2.document.idOf(b)), docs, 'UniformOutput', false);
hit = strcmp(ids, v1Id);
assertEqual(testCase, nnz(hit), 1, sprintf('one document has the v1 id %s', v1Id));
g = docs{hit};
assertTrue(testCase, ~isempty(did2.document.blockOf(g, 'entity')), sprintf('%s is not the pipeline entity', v1Id));
verifyEqual(testCase, did2.build.vocabularyHandle('entity_type', did2.document.entityTypeOf(g)), 'group');
orders = [];
steps = {};
for k = 1:numel(docs)
    b = docs{k};
    if ~isempty(did2.document.blockOf(b, 'directed_relation')) ...
            && strcmp(did2.build.vocabularyHandle('relation', did2.document.blockOf(b, 'directed_relation').relation), 'member_of') ...
            && strcmp(depValue(b, 'parent_id'), v1Id)
        orders(end+1) = did2.document.blockOf(b, 'directed_relation').order; %#ok<AGROW>
        steps{end+1} = docs{strcmp(ids, depValue(b, 'child_id'))}; %#ok<AGROW>
    end
end
[orders, ix] = sort(orders);
verifyEqual(testCase, orders, 0:numel(orders) - 1, 'the steps are ordered from 0');
steps = steps(ix);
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
list = doc.get('parameters');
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
list = doc.get('parameters');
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
list = doc.get('parameters');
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
d = settingsMethod(testCase, out);
verifyEqual(testCase, d.get('document_class.schema_version'), 'did_v2');
% UPDATED 2026-12-02 ([the pipeline carries the v1 id], Jess Haley): with a
% filter the settings are a pipeline, and the pipeline group keeps the id,
% so spikewaves, spike_clusters and the modification still resolve; the
% settings method keeps the name
steps = pipelineSteps(testCase, out, 'sep_1');
verifyNotEqual(testCase, did2.document.idOf(d), 'sep_1');
verifyEqual(testCase, char(did2.document.idOf(steps{2})), char(did2.document.idOf(d)));
verifyEqual(testCase, d.get('name'), 'default');
% and again on the declared field that exists for that query
verifyEqual(testCase, d.get('name'), 'default');
end

function testExtractionIsAPipelineOfTheFilterThenTheDetection(testCase)
% [spike extractor filter is a method] and [multi-step methods are
% pipelines] (Decided by Jess Haley, 2026-12-01, did-schema
% did_v2_go_forward_class_audit.md): the six filter settings are one filter
% `method` (EMPTY:0000387 Chebyshev type I, wikidata:Q262754 high-pass,
% EMPTY:0000390, 0000394, 0000395), and the run is a pipeline group whose
% members carry their order on `member of`: the filter (0), then the
% detection settings (1), which keep the v1 id and name.
out = runJ(extractionBody('sep_p', 'default', 'sess_A'));
verifyEmpty(testCase, out.quarantine);
d = settingsMethod(testCase, out);
steps = pipelineSteps(testCase, out, 'sep_p');
assertNumElements(testCase, steps, 2);
verifyEqual(testCase, char(did2.document.idOf(steps{2})), char(did2.document.idOf(d)), 'the detection settings run second');
f = steps{1};
verifyEqual(testCase, char(did2.document.blockOf(f, 'method').term.node), 'EMPTY:0000387');
ps = did2.document.blockOf(f, 'method').parameters;
if isstruct(ps); ps = num2cell(ps); end
byNode = containers.Map();
for k = 1:numel(ps)
    byNode(upper(char(ps{k}.variable.node))) = ps{k};
end
verifyEqual(testCase, upper(char(byNode('EMPTY:0000389').term.node)), 'WIKIDATA:Q262754');
verifyEqual(testCase, byNode('EMPTY:0000390').numeric, 300, 'the passband low edge is filter_high');
verifyEqual(testCase, byNode('EMPTY:0000394').count, 4);
verifyEqual(testCase, byNode('EMPTY:0000395').numeric, 0.8, 'AbsTol', 1e-12);
verifyEqual(testCase, numel(ps), 4, 'filter_low 0 (not read by the writer) is not written');
% the filter step has the settings' software and scope
verifyEqual(testCase, depValue(f, 'software_id'), depValue(d, 'software_id'));
% no filter setting is left as a parameter of the detection settings
v = paramVariables(d);
verifyFalse(testCase, any(startsWith(v, 'filter')), strjoin(v, ', '));
% the pipeline passes the batch check
rep = did2.validate.pipelineMembers(out.migrated);
verifyEqual(testCase, rep.pipelines_checked, 1);
verifyEqual(testCase, rep.violations, 0);
end

function testADoFilterAgreeingWithTheFilterTypeIsNotStored(testCase)
% INVERTED 2026-12-02 (was testExtractionWithNoFilterIsOneMethod, which read
% do_filter 0 as no filter step under [spike extractor filter is a method]).
% [the pipeline records what v1 NDI ran] and [a filter step's presence is the
% do_filter record] (Decided by Jess Haley, 2026-12-02, did-schema
% did_v2_go_forward_class_audit.md): v1 makefilterstruct ignores do_filter,
% so filter_type says whether there is a filter step; a do_filter that
% agrees (1 with cheby1high) is not stored, the step is its record.
v1 = extractionBody('sep_df1', 'default', 'sess_A');
v1.spike_extraction_parameters.do_filter = 1;
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
d = settingsMethod(testCase, out);
verifyFalse(testCase, any(contains(paramVariables(d), 'filter')), 'do_filter is not stored');
steps = pipelineSteps(testCase, out, 'sep_df1');
assertNumElements(testCase, steps, 2, 'the filter step, then the settings');
verifyEqual(testCase, upper(char(did2.document.blockOf(steps{1}, 'method').term.node)), 'EMPTY:0000387');
end

function testFilterTypeNoneIsOneMethod(testCase)
% filter_type 'none' with do_filter 0 (they agree): no step, no pipeline;
% the template's other filter values and do_filter are not written (the
% round trip restates them)
v1 = extractionBody('sep_nf', 'default', 'sess_A');
v1.spike_extraction_parameters.filter_type = 'none';
v1.spike_extraction_parameters.do_filter = 0;
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
d = settingsMethod(testCase, out);
verifyEqual(testCase, did2.document.idOf(d), 'sep_nf');
n = 0;
for k = 1:numel(out.migrated)
    n = n + any(strcmp(did2.unittest.helpers.classKey(out.migrated{k}), {'method', 'directed_relation'}));
end
verifyEqual(testCase, n, 1, 'one method, no pipeline relation');
verifyFalse(testCase, any(contains(paramVariables(d), 'filter')));
end

function testADoFilterContradictingTheFilterTypeIsCarriedMalformed(testCase)
% [a filter step's presence is the do_filter record] (Decided by Jess Haley,
% 2026-12-02): do_filter 0 with a filter type, or 1 with none, says two
% things about the run; the document is carried whole as v1 (carry-189,
% malformed)
cases = {0, 'cheby1high'; 1, 'none'};
for k = 1:size(cases, 1)
    v1 = extractionBody('sep_m', 'default', 'sess_A');
    v1.spike_extraction_parameters.do_filter = cases{k, 1};
    v1.spike_extraction_parameters.filter_type = cases{k, 2};
    [carried, notes, out] = did2.unittest.helpers.carryNote({v1});
    verifyEmpty(testCase, out.quarantine, cases{k, 2});
    verifyTrue(testCase, carried, cases{k, 2});
    verifyTrue(testCase, contains(notes, '[carry-189] malformed') && contains(notes, 'do_filter'), notes);
end
end

function testAFilterTheDecidedShapeCannotHoldCarriesTheDocument(testCase)
% a filter setting the filter method cannot hold is carried whole as v1
% (carry-186): another filter type, a filter_low the writer does not read, a
% do_filter other than 0 or 1, and with no filter step (filter_type 'none',
% do_filter 0) a non-template setting. UPDATED 2026-12-02 ([a filter step's
% presence is the do_filter record]): do_filter 0 beside cheby1high is
% carry-189 now (testADoFilterContradictingTheFilterTypeIsCarriedMalformed).
% UPDATED 2026-12-02 ([carry-185 and carry-186 need mapping], Decided by Jess
% Haley, did-schema did_v2_go_forward_class_audit.md): the note names the
% register's kind, needs_mapping (it said not_modelled).
cases = {'filter_type', 'butter'; 'filter_low', 50; 'do_filter', 2; 'do_filter', 'yes'};
for k = 1:size(cases, 1)
    v1 = extractionBody('sep_c', 'default', 'sess_A');
    v1.spike_extraction_parameters.(cases{k, 1}) = cases{k, 2};
    [carried, notes, out] = did2.unittest.helpers.carryNote({v1});
    verifyEmpty(testCase, out.quarantine, cases{k, 1});
    verifyTrue(testCase, carried, cases{k, 1});
    verifyTrue(testCase, contains(notes, '[carry-186] needs_mapping: ') && contains(notes, cases{k, 1}), notes);
end
v1 = extractionBody('sep_c', 'default', 'sess_A');
v1.spike_extraction_parameters.filter_type = 'none';
v1.spike_extraction_parameters.do_filter = 0;
v1.spike_extraction_parameters.filter_high = 500;
[carried, notes] = did2.unittest.helpers.carryNote({v1});
verifyTrue(testCase, carried);
verifyTrue(testCase, contains(notes, 'filter_high'), notes);
end

function testExtractionEmitsTheFourBoundVariables(testCase)
% The four settings with a decided meaning are named parameters. UPDATED for
% did-schema #88 (V_eta_method_plan.md, ONE method shape): every setting is an
% entry of the same `method.parameters` list -- the bound four and the rest of
% the former bag alike -- so the four are asserted PRESENT, not exclusive.
d = settingsMethod(testCase, runJ(extractionBody('sep_2', 'default', 'sess_A')));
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
dExtract = settingsMethod(testCase, runJ(extractionBody('sep_3', 'default', 'sess_A')));
dVm = settingsMethod(testCase, runJ(vmspikeBody('vm_3', 'sess_A', 'elem_1', 't00001', '')));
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
d = settingsMethod(testCase, runJ(extractionBody('sep_4', 'default', 'sess_A')));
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
d = settingsMethod(testCase, runJ(extractionBody('sep_5', 'default', 'sess_A')));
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
d = settingsMethod(testCase, runJ(extractionBody('sep_6', 'default', 'sess_A')));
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
d = settingsMethod(testCase, runJ(v1));
% [spike extractor settings terms] F6 (Jess Haley, 2026-12-01): NCIT:C48228
e = paramEntry(testCase, d, 'Threshold');
verifyEqual(testCase, e.numeric, -0.05, 'AbsTol', 1e-12);
verifyFalse(testCase, any(strcmp(paramVariables(d), 'standard-deviation threshold')));
end

function testUnknownThresholdMethodIsNotGivenADimension(testCase)
% An unrecognised threshold method gets no named threshold. INVERTED
% 2026-12-01 (its method and parameter were kept as name-only entries, which
% the armed term check refuses): the writer knows only standard_deviation and
% absolute, so the document is carried whole as v1 (carry-186) and its
% values are kept as v1 wrote them.
% UPDATED 2026-12-02 ([carry-185 and carry-186 need mapping], Decided by Jess
% Haley, did-schema did_v2_go_forward_class_audit.md): the note names the
% register's kind, needs_mapping (it said not_modelled).
v1 = extractionBody('sep_8', 'default', 'sess_A');
v1.spike_extraction_parameters.threshold_method = 'median_absolute_deviation';
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
verifyTrue(testCase, carried, 'carried as the untouched v1 source');
verifyTrue(testCase, contains(notes, '[carry-186] needs_mapping: ') && contains(notes, 'threshold_method'), notes);
verifyEqual(testCase, out.migrated{1}.get('spike_extraction_parameters.threshold_method'), ...
    'median_absolute_deviation');
end


function testExtractionTailIsKeptWholeNotDropped(testCase)
% UPDATED for #88: 'overlap' is written with its registry label, 'Overlap'
% (NCIT:C54669).
d = settingsMethod(testCase, runJ(extractionBody('sep_9', 'default', 'sess_A')));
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
% UPDATED 2026-12-01: the filter settings are the filter step's
% ([spike extractor filter is a method]; testExtractionIsAPipelineOfTheFilterThenTheDetection)
verifyFalse(testCase, isfield(b, 'filter'), 'no filter setting is left in the settings');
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
d = settingsMethod(testCase, runJ(extractionBody('sep_11', 'default', 'sess_A')));
names = edgeNames(d);
verifyFalse(testCase, any(strcmp(names, 'subject_id')));
verifyFalse(testCase, any(strcmp(names, 'epoch_id')));
verifyFalse(testCase, any(strcmp(names, 'derived_from_id')));
end

function testExtractionAppBecomesASoftwareEntityWithAResolvingEdge(testCase)
% UPDATED for #88: method + software + the software's version assertion.
% UPDATED 2026-12-01 ([multi-step methods are pipelines]): + the filter step,
% the pipeline group and its two `member of` relations.
out = runJ(extractionBody('sep_12', 'default', 'sess_A'));
verifyEqual(testCase, numel(out.migrated), 7);
mp = settingsMethod(testCase, out);
sw = onlyClass(testCase, out, 'software');
verifyEqual(testCase, sw.get('name'), 'ndi_app_spikeextractor');
verifyEqual(testCase, sw.get('local_identifier'), 'ndi_app_spikeextractor@1.2.3');
verifyEqual(testCase, did2.unittest.helpers.sessionRead(sw, depValue(sw, 'session_id')), 'sess_A');
verifyEqual(testCase, depValue(mp, 'software_id'), did2.document.idOf(sw));
verifyEqual(testCase, cellstr(sw.get(did2.unittest.helpers.renamedPath('entity', 'global_identifier'))), ...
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
% [unknown v1 field carries the document] (Jess Haley, 2026-12-01): "only the
% tests about a missing session (`app.app name`, `app.app version`,
% `app.url`) turn the check off"
prev = did2.schema.cache.strictMode('TermRegistry', false);
restore = onCleanup(@() did2.schema.cache.strictMode('TermRegistry', prev));  %#ok<NASGU>
out = runJ(extractionBody('sep_14', 'default', ''));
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


% ===================== spike_extraction_parameters_modification ============

function testModificationCarriesLineageScopeAndTheSamePayload(testCase)
out = runJ(modificationBody('sepm_1', 'default', 'sess_A', 'sep_1', 'elem_9', 't00042'));
verifyEmpty(testCase, out.quarantine);
d = settingsMethod(testCase, out);
verifyEqual(testCase, numel(pipelineSteps(testCase, out, 'sepm_1')), 2, 'the pipeline keeps the v1 id');
verifyEqual(testCase, d.get('name'), 'default');
verifyEqual(testCase, depValue(d, 'parent_id'), 'sep_1');
verifyEqual(testCase, depValue(d, 'entity_id'), 'elem_9');
verifyEqual(testCase, depValue(d, 'epoch_id'), 'epoch_sess_A_t00042', ...
    'the epoch pass gave it its epoch link');
% the filter step has the same scope; the lineage is the settings' own
steps = pipelineSteps(testCase, out, 'sepm_1');
assertNumElements(testCase, steps, 2);
verifyEqual(testCase, depValue(steps{1}, 'entity_id'), 'elem_9');
verifyEqual(testCase, depValue(steps{1}, 'epoch_id'), 'epoch_sess_A_t00042');
verifyEqual(testCase, depValue(steps{1}, 'parent_id'), '');
v = paramVariables(d);
for name = decidedExtractionNames()
    verifyTrue(testCase, any(strcmp(v, name{1})), sprintf('%s missing', name{1}));
end
end


function testModificationDefersItsEpochToTheEpochPass(testCase)
% INVERTED 2026-12-01 (was testModificationParksTheEpochStringInsteadOfInventingAnEdge,
% which asserted the string was parked as a parameter 'epochid').
% [parked epochid is a link, not a term] (Decided by Jess Haley, 2026-12-01,
% did-schema did_v2_go_forward_class_audit.md): "the epoch pass turns it into
% the epoch link, and one it cannot resolve is carried". The epoch scope here
% is the WRITER's, not the template's (spikeextractor.m:310 sets
% 'epochid.epochid' on a class whose template declares only base + app).
% Pass 1 cannot link it (no epoch entity exists yet), so it defers the
% document; did2.convert.epochMint stamps the link and migrates it, with no
% 'epochid' parameter.
v1 = modificationBody('sepm_2', 'default', 'sess_A', 'sep_1', 'elem_9', 't00042');
out = runPass1(v1);
assertNumElements(testCase, out.quarantine, 1);
verifyEqual(testCase, out.quarantine(1).identifier, 'did2:convert:needsEpochContext');
out = withEpochPass(out, false);
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, out.epoch_mint.methods_deferred_seen, 1);
verifyEqual(testCase, out.epoch_mint.methods_deferred_resolved, 1);
d = settingsMethod(testCase, out);
verifyEqual(testCase, depValue(d, 'epoch_id'), 'epoch_sess_A_t00042');
verifyFalse(testCase, any(strcmp(paramVariables(d), 'epochid')), 'the string is not a parameter');
end

function testAModificationWhoseEpochCannotBeResolvedIsCarried(testCase)
% [parked epochid is a link, not a term]: no session document and no epoch
% entity in the batch, so the epoch pass cannot resolve the epoch: the
% document is carried whole as v1 (carry-185), never quarantined
out = runPass1(modificationBody('sepm_u', 'default', 'sess_A', 'sep_1', 'elem_9', 't00042'));
out = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, out.epoch_mint.methods_deferred_carried_unresolved, 1);
assertNumElements(testCase, out.migrated, 1);
verifyEqual(testCase, out.migrated{1}.get('document_class.class_name'), ...
    'spike_extraction_parameters_modification');
verifyEqual(testCase, out.migrated{1}.get('document_class.schema_version'), 'did_v1');
notes = out.summary.migration_notes;
verifyTrue(testCase, isfield(notes, 'carried_as_v1') ...
    && contains(strjoin(cellstr(notes.carried_as_v1.distinct_details), ' '), '[carry-185]'));
end

function testModificationOmitsLineageWhenTheSourceEdgeIsEmpty(testCase)
% derived_from_id is optional and must never be written blank. An empty v1
% extraction_parameters_id means NO edge, not an edge to nowhere.
v1 = modificationBody('sepm_3', 'default', 'sess_A', '', 'elem_9', 't00042');
d = settingsMethod(testCase, runJ(v1));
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
verifyEqual(testCase, did2.document.idOf(d), 'sp_1');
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
d = settingsMethod(testCase, out);
verifyEqual(testCase, numel(pipelineSteps(testCase, out, 'vm_1')), 2, 'the pipeline keeps the v1 id');
verifyEqual(testCase, depValue(d, 'entity_id'), 'elem_1');
v = paramVariables(d);
verifyTrue(testCase, any(strcmp(v, 'detection refractory period')));
verifyTrue(testCase, any(strcmp(v, 'Threshold')));
verifyFalse(testCase, any(strcmp(v, 'threshold')), 'the raw threshold is not carried twice');
end


function testVmspikeThresholdKeepsItsVerbatimStringAndBecomesANumber(testCase)
d = settingsMethod(testCase, runJ(vmspikeBody('vm_2', 'sess_A', 'elem_1', 't00001', '')));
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
verifyEqual(testCase, did2.document.idOf(d), 'vm_4');
verifyEqual(testCase, d.get('vmspikefilteringparameters.spiketimes'), [0.11 0.22 0.35], ...
    'AbsTol', 1e-12);
% and the report can tell a deliberate passthrough from a successful fold
verifyEqual(testCase, out.summary.unconverted_count, 1);
end

function testVmspikeKeepsItsInputSampleInterval(testCase)
% INVERTED 2026-12-03 (was testVmspikeResamplingTargetIsOneInterval, which
% asserted the staged resampling-target parameter). [vmspike never
% resamples] (Decided by Jess Haley, 2026-12-02) and [vmspike keeps its input
% sample interval] (Decided by Jess Haley, 2026-12-03; did-schema
% did_v2_go_forward_class_audit.md): no resampling parameter is written; v1
% `new_sampling_rate`, which the writer sets to the recording's own interval
% (newsi = t_raw(2)-t_raw(1)), is one parameter, wikidata:Q137925352
% "sampling period" (the input's sample interval), written as v1 states it so
% the round trip restates it exactly; the document is not carried for it.
% The unset `sampling_rate` (always 0) is still not written.
for value = {1e-4, 0}
    v1 = vmspikeBody('vm_5', 'sess_A', 'elem_1', 't00001', '');
    v1.vmspikefilteringparameters.new_sampling_rate = value{1};
    d = settingsMethod(testCase, runJ(v1));
    verifyFalse(testCase, contains(lower(jsonencode(d.get('parameters'))), 'resampl'), ...
        'a resampling parameter is written');
    e = paramEntryByNode(testCase, d, 'wikidata:Q137925352');
    verifyEqual(testCase, e.numeric, value{1}, 'the input sample interval as v1 states it');
    b = bag(d);
    verifyFalse(testCase, isfield(b, 'sampling_rate'), 'the unset sampling rate is written');
    verifyFalse(testCase, isfield(b, 'new_sampling_rate'), 'the interval is written twice');
end
end

function e = paramEntryByNode(testCase, doc, node)
%PARAMENTRYBYNODE The one `parameter` row whose bound variable's node is NODE.
list = doc.get('parameters');
hit = arrayfun(@(x) isstruct(x.variable) && isfield(x.variable, 'node') ...
    && strcmp(char(x.variable.node), node), list);
assertEqual(testCase, nnz(hit), 1, sprintf('one parameter entry for %s', node));
e = list(hit);
end

function testVmspikeIsAPipelineOfItsSettingsThenItsFilters(testCase)
% INVERTED 2026-12-01 (was testVmspikeGroupsItsFilterSettingsIncludingTheRenamedRm60Hz,
% which asserted name-only `filter.*` parameters). [vmspike resampling
% target is one interval] and [multi-step methods are pipelines] (Decided by
% Jess Haley, 2026-12-01), [vmspike 60 Hz removal is a Savitzky-Golay step]
% (Decided by Jess Haley, 2026-12-02, replacing [vmspike rm60Hz is a
% band-stop method]; did-schema did_v2_go_forward_class_audit.md): rm60Hz 1
% is a Savitzky-Golay smoothing filter step (wikidata:Q1228952) with line
% frequency 60 Hz and polynomial order 1 and no stop band, the median filter
% a filter method with its MedFilterWidth, after the document's own settings
% in one pipeline.
% The template's filter_algorithm "0" names no algorithm: no median step.
out = runJ(vmspikeBody('vm_6', 'sess_A', 'elem_1', 't00001', ''));
verifyEmpty(testCase, out.quarantine);
d = settingsMethod(testCase, out);
verifyFalse(testCase, isfield(bag(d), 'filter'), 'no filter setting is left in the settings');
steps = pipelineSteps(testCase, out, 'vm_6');
assertNumElements(testCase, steps, 2);
verifyEqual(testCase, char(did2.document.idOf(steps{1})), char(did2.document.idOf(d)), 'the settings run first');
verifySavitzkyGolay(testCase, steps{2});
verifyEqual(testCase, depValue(steps{2}, 'entity_id'), 'elem_1');
% the writer's median filter (intracell_strf_binnedspikeratevm.m: 'medfilt1',
% MedFilterWidth in samples), then the Savitzky-Golay step
v1 = vmspikeBody('vm_6m', 'sess_A', 'elem_1', 't00001', '');
v1.vmspikefilteringparameters.filter_algorithm = 'medfilt1';
v1.vmspikefilteringparameters.filter_algorithm_parameters = struct( ...
    'filter_algorithm_parameter_name', 'MedFilterWidth', ...
    'filter_algorithm_parameter_value', 80);
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
steps = pipelineSteps(testCase, out, 'vm_6m');
assertNumElements(testCase, steps, 3);
% [median filter is Wikidata's] (Jess Haley, 2026-12-15, did-schema #537):
% the median filter is wikidata:Q304247, its width EMPTY:0000589 "filter
% window width" (replacing the node-less "median filter window width"). A
% schema whose registry does not hold the nodes yet (did-schema main until
% the decision's did-schema PR lands) still gets the staged terms.
[mfNode, mfName, wNode, wName] = expectedMedianTerms();
verifyEqual(testCase, char(getfieldOrDefault(did2.document.blockOf(steps{2}, 'method').term, 'node', '')), mfNode);
verifyEqual(testCase, char(did2.document.blockOf(steps{2}, 'method').term.name), mfName);
p = did2.document.blockOf(steps{2}, 'method').parameters;
if iscell(p); p = p{1}; end
verifyEqual(testCase, char(getfieldOrDefault(p(1).variable, 'node', '')), wNode);
verifyEqual(testCase, char(p(1).variable.name), wName);
verifyEqual(testCase, p(1).count, 80);
verifySavitzkyGolay(testCase, steps{3});
rep = did2.validate.pipelineMembers(out.migrated);
verifyEqual(testCase, rep.pipelines_checked, 1);
verifyEqual(testCase, rep.violations, 0);
% neither filter: one method, no pipeline
v1 = vmspikeBody('vm_6n', 'sess_A', 'elem_1', 't00001', '');
v1.vmspikefilteringparameters.rm60Hz = 0;
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
n = 0;
for k = 1:numel(out.migrated)
    n = n + any(strcmp(did2.unittest.helpers.classKey(out.migrated{k}), {'method', 'directed_relation'}));
end
verifyEqual(testCase, n, 1, 'one method, no pipeline relation');
end

function verifySavitzkyGolay(testCase, step)
% [vmspike 60 Hz removal is a Savitzky-Golay step] (Jess Haley, 2026-12-02):
% wikidata:Q1228952, line frequency (wikidata:Q1361387) 60 Hz, polynomial
% order (OBI:0200152) 1, nothing else (no stop band)
verifyEqual(testCase, upper(char(did2.document.blockOf(step, 'method').term.node)), 'WIKIDATA:Q1228952');
p = did2.document.blockOf(step, 'method').parameters;
if isstruct(p); p = num2cell(p); end
assertNumElements(testCase, p, 2, 'line frequency and polynomial order, no stop band');
nodes = cellfun(@(e) upper(char(e.variable.node)), p, 'UniformOutput', false);
line = p(strcmp(nodes, 'WIKIDATA:Q1361387'));
order = p(strcmp(nodes, 'OBI:0200152'));
assertNumElements(testCase, line, 1);
assertNumElements(testCase, order, 1);
verifyEqual(testCase, double(line{1}.numeric), 60);
verifyEqual(testCase, char(line{1}.unit.node), 'om:hertz');
verifyEqual(testCase, double(order{1}.count), 1);
end

function testAVmspikeFilterTheDecidedShapeCannotHoldCarriesTheDocument(testCase)
% another filter algorithm (vmnospikes' removespikes has no decided term) or
% a parameter other than MedFilterWidth: carried whole as v1 (carry-186)
% UPDATED 2026-12-02 ([carry-185 and carry-186 need mapping], Decided by Jess
% Haley, did-schema did_v2_go_forward_class_audit.md): the note names the
% register's kind, needs_mapping (it said not_modelled).
v1 = vmspikeBody('vm_c1', 'sess_A', 'elem_1', 't00001', '');
v1.vmspikefilteringparameters.filter_algorithm = 'removespikes';
v2 = vmspikeBody('vm_c2', 'sess_A', 'elem_1', 't00001', '');
v2.vmspikefilteringparameters.filter_algorithm = 'medfilt1';
v2.vmspikefilteringparameters.filter_algorithm_parameters = struct( ...
    'filter_algorithm_parameter_name', 'order', 'filter_algorithm_parameter_value', 4);
cases = {v1, 'removespikes'; v2, 'order'};
for k = 1:size(cases, 1)
    out = runJ(cases{k, 1});
    verifyEmpty(testCase, out.quarantine, cases{k, 2});
    assertNumElements(testCase, out.migrated(cellfun(@(d) ...
        strcmp(d.get('document_class.class_name'), 'vmspikefilteringparameters'), out.migrated)), 1);
    notes = out.summary.migration_notes;
    verifyTrue(testCase, isfield(notes, 'carried_as_v1') ...
        && contains(strjoin(cellstr(notes.carried_as_v1.distinct_details), ' '), '[carry-186] needs_mapping: ') ...
        && contains(strjoin(cellstr(notes.carried_as_v1.distinct_details), ' '), cases{k, 2}), cases{k, 2});
end
end

function testAnUnnamedPipelineIsNamedFromItsV1Class(testCase)
% [an unnamed pipeline is named from its v1 class] (Decided by Jess Haley,
% 2026-12-02): a pipeline whose v1 document has an empty base.name is named
% from its v1 class ("vmspike filtering") and migrates, instead of being
% carried; the settings keep v1's (empty) name
v1 = vmspikeBody('vm_un', 'sess_A', 'elem_1', 't00001', '');
v1.base.name = '';
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, out.passthrough, 'migrated, not carried');
steps = pipelineSteps(testCase, out, 'vm_un');
verifyNumElements(testCase, steps, 2);
g = out.migrated(cellfun(@(d) strcmp(did2.document.idOf(d), 'vm_un'), out.migrated));
verifyEqual(testCase, char(g{1}.get('name')), 'vmspike filtering');
e = extractionBody('sep_un', '', 'sess_A');
out = runJ(e);
verifyEmpty(testCase, out.quarantine);
g = out.migrated(cellfun(@(d) strcmp(did2.document.idOf(d), 'sep_un'), out.migrated));
assertNumElements(testCase, g, 1);
verifyEqual(testCase, char(g{1}.get('name')), 'spike extraction');
end

function testVmspikeDefersItsEpochToTheEpochPass(testCase)
% INVERTED 2026-12-01 (was testVmspikeParksItsEpochStringToo). This class
% declares the epochid superclass in its template; the same rule as
% _modification ([parked epochid is a link, not a term]): pass 1 defers, the
% epoch pass links.
out = runPass1(vmspikeBody('vm_7', 'sess_A', 'elem_1', 't00099', ''));
assertNumElements(testCase, out.quarantine, 1);
verifyEqual(testCase, out.quarantine(1).identifier, 'did2:convert:needsEpochContext');
out = withEpochPass(out, false);
verifyEmpty(testCase, out.quarantine);
d = settingsMethod(testCase, out);
verifyEqual(testCase, depValue(d, 'epoch_id'), 'epoch_sess_A_t00099');
verifyFalse(testCase, any(strcmp(paramVariables(d), 'epochid')));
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
% the two that name an epoch are deferred to the epoch pass ([parked epochid
% is a link, not a term], Jess Haley, 2026-12-01), which validates them too
out = withEpochPass(out, true);
if ~isempty(out.quarantine)
    verifyFail(testCase, sprintf('%s quarantined under validation: %s', ...
        out.quarantine(1).class_name, out.quarantine(1).reason));
end
% 3 pipelines ([multi-step methods are pipelines], Jess Haley, 2026-12-01):
% each a settings method, one filter step, the group and two `member of`
% relations; 3 software entities, each with its version assertion (on
% did-schema #88 a software's version is a text_assertion about the entity);
% the sorting_parameters source carried as v1 ([sorting_parameters carried
% as v1], Jess Haley, 2026-12-01); and the two epoch entities the harness
% put in the batch
verifyEqual(testCase, numel(out.migrated), 24);
n = 0;
for k = 1:numel(out.migrated)
    if strcmp(out.migrated{k}.get('document_class.class_name'), 'method')
        n = n + 1;
    end
end
verifyEqual(testCase, n, 6);
rep = did2.validate.pipelineMembers(out.migrated);
verifyEqual(testCase, rep.pipelines_checked, 3);
verifyEqual(testCase, rep.violations, 0, jsonencode(rep.violation_examples));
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

function [mfNode, mfName, wNode, wName] = expectedMedianTerms()
% [median filter is Wikidata's] (Jess Haley, 2026-12-15): wikidata:Q304247
% "median filter" and EMPTY:0000589 "filter window width"; on a schema whose
% term registry does not hold EMPTY:0000589 yet, the staged node-less terms.
mfNode = 'wikidata:Q304247';
mfName = 'median filter';
wNode = 'EMPTY:0000589';
wName = 'filter window width';
ix = did2.schema.termIndex();
if isstruct(ix) && isfield(ix, 'present') && ix.present
    if ~isKey(ix.byNode, did2.schema.curieKey(wNode))
        wNode = '';
        wName = 'median filter window width';
    end
    if ~isKey(ix.byNode, did2.schema.curieKey(mfNode))
        mfNode = '';
    end
end
end
