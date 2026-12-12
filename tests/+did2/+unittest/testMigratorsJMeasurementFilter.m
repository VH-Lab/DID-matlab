function tests = testMigratorsJMeasurementFilter
%TESTMIGRATORSJMEASUREMENTFILTER Two signed Brainstorm-J families, end to end.
%
%   TargetVersion 'V_eta'. Covers the two families signed off in
%   did-schema/schemas/:
%
%   FAMILY 1 -- subject measurement
%     TEAM-SIGN-OFF [subject measurement], jess 2026-08-06
%     (V_eta_go_forward_class_audit.md §4): `subjectmeasurement` routes through
%     the EXISTING `measurement` fold with NO new class -- subject_id carries
%     over, `measurement` becomes the statement's `variable`, `value` becomes the
%     value, and `datestamp` becomes the TIME ANCHOR (time_reference_1 ->
%     absolute_reference), NOT a field. SINCE 2026-11-26 (code audit batch 1
%     (C3), Jess Haley) nothing folds: the number was typed from keywords of
%     the name, so every document is carried whole as v1 (carry-144 /
%     carry-145), and a `measurement` folds only a term value.
%
%   FAMILY 2 -- the pyraview filter
%     TEAM-SIGN-OFF [frequency_filter], jess 2026-07-30
%     (V_eta_frequency_filter_model_plan.md): the v1 `filter` superclass block on
%     `pyraview` becomes a REFERENCED document -- band edges, typed gains.
%     Jess Haley 2026-10-22 [filters are methods]: that document is a `method`
%     (frequency_filter is deleted). Decided by Jess Haley, 2026-12-01 [filter
%     is on the statement, not the body] (did-schema #414): it is named by the
%     OBSERVATION's method_id; `sampled_body.method_id` is removed and no body
%     names it (each body's sampled_body.method_id named it before). A loaded
%     schema still declaring filter_id is did2:convert:schemaTooOld; one whose
%     observation declares no method_id is did2:convert:noFilterEdge.
%
%   THE FIXTURES ARE BUILT FROM THE WRITERS, NOT FROM A DID-SIDE SCHEMA, which is
%   the standing ground-truth rule. Every field name and value below is copied
%   from NDI origin/main:
%
%     subjectmeasurement   +ndi/+test/+daq/build_intan_flat_exp.m:62-66 and the
%                          three +unittest/+session builders, identically:
%                            'subjectmeasurement.measurement','age',
%                            'subjectmeasurement.value',30,
%                            'subjectmeasurement.datestamp',
%                                '2017-03-17T19:53:57.066Z'
%     filter               +ndi/+gui/+app/+pyraview/filterData.m:49-53
%                            algorithm 'chebyshev_1', type 'high',
%                            parameters struct('sampleFrequency', sr, 'order', 4,
%                              'filterFrequency', 300, 'passBandRipple', 0.8,
%                              'stopbandAttentuation', NaN)
%                          -- note the capital B in passBandRipple and the
%                          MISSPELLED stopbandAttentuation. Both are the writer's
%                          spellings; the template's own documentation disagrees,
%                          and the writer wins.
%
%   Most tests run with Validate=false so they assert the TRANSFORM without
%   needing a V_eta schema cache at the runner working directory; two
%   (testSubjectMeasurementCarryValidates, testPyraviewFilterFoldValidates) turn
%   validation ON, because a fold and a schema agreeing is not something the
%   transform assertions can show.
%
%   Run with:  results = runtests('did2.unittest.testMigratorsJMeasurementFilter');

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

% ===================== shared plumbing =====================================

function out = runJ(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function v = depValue(b, name)
% Read an edge off a RAW BODY STRUCT, accepting BOTH spellings. A depends_on
% entry is spelled `value` on a body a migrator built and `document_id` once
% universalRenames has normalised it (universalRenames.m:372-380), and both
% shapes are live. Precedence copied from +did2/+validate/references.m:176-179.
v = '';
if ~isstruct(b) || ~isfield(b, 'depends_on'); return; end
for k = 1:numel(b.depends_on)
    if ~strcmp(b.depends_on(k).name, name); continue; end
    if isfield(b.depends_on(k), 'document_id') && ~isempty(b.depends_on(k).document_id)
        v = char(b.depends_on(k).document_id);
    elseif isfield(b.depends_on(k), 'value') && ~isempty(b.depends_on(k).value)
        v = char(b.depends_on(k).value);
    end
    return;
end
end

function names = classNames(out)
names = cellfun(@(d) did2.unittest.helpers.classKey(d), out.migrated, ...
    'UniformOutput', false);
end

function doc = docOfClass(testCase, out, className)
names = classNames(out);
idx = find(strcmp(names, className), 1);
% ASSERT, not verify: a verify would carry on and index with [], turning a
% legible "no such class was emitted" into MATLAB:badsubscript.
assertNotEmpty(testCase, idx, sprintf('no %s in output {%s}', ...
    className, strjoin(names, ', ')));
doc = out.migrated{idx};
end

function b = subjectMeasurementBody()
% The did_v1 shape, from NDI origin/main:
%   ndi_common/database_documents/subjectmeasurement.json
%     depends_on: [subject_id]; {measurement, value, datestamp}
% ONE dependency, THREE fields. No units field, no ontology field.
b = struct();
b.document_class = struct('class_name', 'subjectmeasurement', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
b.depends_on = struct('name', {'subject_id'}, 'value', {'sub_42'});
b.base = struct('id', 'sm_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
b.subjectmeasurement = struct('measurement', 'age', 'value', 30, ...
    'datestamp', '2017-03-17T19:53:57.066Z');
end

function b = pyraviewBody(filterBlock)
% pyraview with its `filter` superclass block. The pyraview block itself is the
% same fixture the existing suite uses; only the filter block is new.
b = struct();
b.document_class = struct('class_name', 'pyraview', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'filter',  'class_version', '1.0.0'), ...
                      struct('class_name', 'base',    'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid', 'class_version', '1.0.0')]);
b.depends_on = struct('name', {'element_id'}, 'value', {'sub_7'});
b.base = struct('id', 'pv_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
b.pyraview = struct('label', 'high', 'nativeRate', 20000, ...
    'nativeStartTime', 0, 'channels', 4, 'dataType', 'double', ...
    'decimationSamplingRates', [20000 200]);
b.files = struct('file_list', {{'level1.bin', 'level2.bin'}});
% The epoch extent sizes each level's time key on did-schema #88 (a sampled
% body requires keys). With no epoch string the pyraview is anchored "during
% the session" and folds in pass 1, as the PRED corpus document does once its
% epoch exists.
b.epochclocktimes = struct('clocktype', 'dev_local_time', 't0_t1', [0 10]);
if nargin > 0 && ~isempty(filterBlock)
    b.filter = filterBlock;
end
end

function blk = predFilterBlock()
% filterData.m:32,47-53 (the 'high' branch), which is also the shape of the
% only real corpus document read for this family
% (PRED/41269628e2d51bf1_40a0cb9f87794ccb.json) -- LESS its `sampleFrequency`
% (2026-10-26). [small unread settings] (2) (Jess Haley, 2026-10-26) makes it
% a method parameter, asserted on writerFilterBlock, which is verbatim.
blk = struct('label', 'high', 'type', 'high', 'algorithm', 'chebyshev_1', ...
    'parameters', struct('order', 4, ...
        'filterFrequency', 300, 'passBandRipple', 0.8, ...
        'stopbandAttentuation', NaN));
end

function blk = writerFilterBlock()
% VERBATIM from filterData.m:32,47-53, sampleFrequency included
blk = predFilterBlock();
blk.parameters.sampleFrequency = 20000;
end

function names = sampledBodyEdges(schemaPath)
% the edge names the sampled_body.json at SCHEMAPATH (default: the loaded
% schema) declares, read from its depends_on
if nargin < 1; schemaPath = did2.schema.cache.shared().schemaPath; end
names = classFileEdges(schemaPath, 'sampled_body');
end

function names = classFileEdges(schemaPath, className)
% the edge names CLASSNAME's own file at SCHEMAPATH declares (its depends_on)
files = did2.schema.cache.classFilesIn(schemaPath);  % any layout
s = jsondecode(fileread(files(className)));
names = {};
if ~isfield(s, 'depends_on') || isempty(s.depends_on); return; end
d = s.depends_on;
if isstruct(d); d = num2cell(d); end
names = cellfun(@(x) char(x.name), d, 'UniformOutput', false);
end

function names = loadedChainEdges(className)
% the edges the LOADED schema's CLASSNAME chain declares
names = {};
c = did2.schema.cache.shared();
chain = c.classChain(className);
for k = 1:numel(chain)
    sc = c.getClass(chain{k});
    if ~isfield(sc, 'depends_on') || isempty(sc.depends_on); continue; end
    d = sc.depends_on;
    if isstruct(d); d = num2cell(d); end
    names = [names, reshape(cellfun(@(x) char(x.name), d, 'UniformOutput', false), 1, [])]; %#ok<AGROW>
end
end

function tf = loadedSchemaTakesFilterId()
% a pre-[filters are methods] schema: the loaded sampled_body declares filter_id
tf = any(strcmp(sampledBodyEdges(), 'filter_id'));
end

function useMethodSchema(testCase)
% The method path: the filter is the OBSERVATION's method_id ([filter is on the
% statement, not the body], Jess Haley, 2026-12-01), an edge `interaction`
% declares on did-schema main and on the flat switch alike, so this is the
% loaded schema itself. (Before that decision the home was the body's
% method_id, and a schema still declaring filter_id was renamed in a copy.)
assertTrue(testCase, any(strcmp(loadedChainEdges('observation'), 'method_id')), ...
    'the loaded observation declares no method_id: the filter has no home');
assertFalse(testCase, loadedSchemaTakesFilterId(), ...
    'the loaded sampled_body still declares filter_id (before [filters are methods])');
end

function m = methodOf(testCase, out)
% the one `method` document a filtered pyraview emits, as a struct
names = classNames(out);
assertEqual(testCase, sum(strcmp(names, 'method')), 1, ...
    sprintf('one method document in {%s}', strjoin(names, ', ')));
m = out.migrated{strcmp(names, 'method')}.toStruct();
end

function [p, vars] = methodParams(m)
% the method's parameters and their variable names
p = did2.document.blockOf(m, 'method').parameters;
vars = arrayfun(@(x) char(x.variable.name), p, 'UniformOutput', false);
end

function verifyPyraviewCarried(testCase, out, detailPart)
% one document, the v1 pyraview, with a `carried_as_v1` note naming DETAILPART
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 1, 'one document: the v1 source');
verifyEqual(testCase, classNames(out), {'pyraview'});
notes = out.summary.migration_notes;
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry was not noted');
verifyTrue(testCase, contains(notes.carried_as_v1.distinct_details{1}, detailPart), ...
    notes.carried_as_v1.distinct_details{1});
% the v1 source, not the superclass reshape: +migrators/filter.m (deleted
% 2026-10-27, [unreached superclass migrators deleted]) renamed
% `type` -> `filter_type` before pyraview runs, and a carry used to come out
% renamed and unrecorded as a passthrough (stamped did_v2 under its tombstone)
verifyEqual(testCase, numel(out.passthrough), 1, 'recorded as a pass-1 passthrough');
f = out.migrated{1}.get('filter');
verifyTrue(testCase, isfield(f, 'type') && ~isfield(f, 'filter_type'), ...
    'the carried pyraview is the superclass-reshaped body, not the v1 source');
% stamped did_v1 in pass 1, so nothing downstream reads it against V_eta
verifyEqual(testCase, char(out.migrated{1}.get('document_class.schema_version')), 'did_v1');
end

function testACarriedPyraviewIsValidatedNowhereAgainstVEta(testCase)
% NDI e2e run 40275711411: 9 PRED tests failed with `Property block "filter"
% carries undeclared field "type"` -- a carried pyraview (the v1 source, with
% `filter.type`) was validated against the V_eta `filter` tombstone. A carried
% document is v1 end to end ([passthrough stays v1: how], [generic stage is
% lossless], Jess Haley): stamped 'did_v1' by pass 1, not validated by it (with
% Validate ON), and refused by no V_eta validation after it.
% a fractional order carries the pyraview whole as v1 ([small unread settings]
% (2)); a differing label no longer does ([filter label is the method name],
% Jess Haley, 2026-10-27, did-schema V_eta_go_forward_class_audit.md)
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
blk = predFilterBlock();
blk.parameters.order = 4.5;
out = did2.convert.v1_to_v2(pyraviewBody(blk), 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, 'a carried document is never quarantined by V_eta');
assertEqual(testCase, numel(out.migrated), 1);
d = out.migrated{1};
verifyEqual(testCase, char(d.get('document_class.schema_version')), 'did_v1');
f = d.get('filter');
verifyTrue(testCase, isfield(f, 'type'), 'filter.type is kept');
% and a later reader validating it does not read it against V_eta
verifyWarningFree(testCase, @() did2.schema.cache.shared().validateDocument(d));
d.validate();   % no error: a did_v1 body is not validated against V_eta
end

% ===================== FAMILY 1: subjectmeasurement ========================

function testSubjectMeasurementIsCarriedNotTyped(testCase)
% INVERTED 2026-11-26 from testSubjectMeasurementFoldsToObservationPlusAbsoluteReference.
% Code audit batch 1 (C3) (Jess Haley, 2026-11-26, under [one correct
% reading]): the generic migration no longer types the number from words of
% the free-text name ('age' -> a time, with no unit). The writer's row is
% carried whole as v1, citing carry-145 (the dataset map names the quantity
% kind), and nothing else is emitted: no observation, no time reference.
v1 = subjectMeasurementBody();
[carried, notes, out] = did2.unittest.helpers.carryNote({v1});
verifyEmpty(testCase, out.quarantine);
verifyTrue(testCase, carried, 'carried as the untouched v1 source');
verifyEqual(testCase, numel(out.migrated), 1);
verifyTrue(testCase, contains(notes, '[carry-145] needs_mapping'), notes);
names = classNames(out);
verifyFalse(testCase, any(startsWith(names, 'observation')), strjoin(names, ', '));
verifyFalse(testCase, any(strcmp(names, 'absolute_time_reference')));
verifyFalse(testCase, any(strcmp(names, did2.unittest.helpers.timeClassName())));
end

function testTheCarriedMeasurementKeepsItsInstant(testCase)
% INVERTED 2026-11-26 from testDatestampBecomesTheInstantNotAField: the
% measurement instant is not lost when nothing is folded. The carried v1
% document holds `subjectmeasurement.datestamp` and `base.datestamp` exactly
% as written, with or without a readable stamp.
for stamp = {'2017-03-17T19:53:57.066Z', '', '17-Mar-2017 19:53:57'}
    b = subjectMeasurementBody();
    b.subjectmeasurement.datestamp = stamp{1};
    out = runJ(b);
    verifyEmpty(testCase, out.quarantine);
    verifyEqual(testCase, numel(out.migrated), 1, stamp{1});
    doc = docOfClass(testCase, out, 'subjectmeasurement');
    verifyEqual(testCase, doc.get('subjectmeasurement.datestamp'), stamp{1});
    verifyEqual(testCase, doc.get('base.datestamp'), '2024-06-01T12:00:00.000Z');
end
end

function testNoSubjectPassesThrough(testCase)
% GUARD 1. An observation with an empty subject_id is an observation about
% NOBODY, and +did2/+validate/references.m:90 SKIPS empty edges -- so it would
% clear the reference gate AND the quarantine gate and only show up in the
% empty-required-edge census. That is the image_stack husk. Carry it instead.
b = subjectMeasurementBody();
b.depends_on = struct('name', {'subject_id'}, 'value', {''});
out = runJ(b);
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), ...
    'subjectmeasurement');
verifyEqual(testCase, out.migrated{1}.get('subjectmeasurement.measurement'), 'age');
end

function testUntypeableMeasurementPassesThrough(testCase)
% GUARD 4. `value` carries no unit, so the leaf has to come from the D9 registry
% -- which ships no dimensional rows. When nothing resolves the document is
% CARRIED, visibly, in summary.unconverted_by_class. Guessing a leaf is the
% error the whole ground-truth track exists to undo.
b = subjectMeasurementBody();
b.subjectmeasurement.measurement = 'coat color';
out = runJ(b);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), ...
    'subjectmeasurement');
% and no orphan anchor is left behind pointing at a fold that did not happen
verifyFalse(testCase, any(strcmp(classNames(out), 'absolute_time_reference')));
verifyFalse(testCase, any(strcmp(classNames(out), did2.unittest.helpers.timeClassName())));
end

function testVoltageIsNotTypedAsADuration(testCase)
% THE SUBSTRING HAZARD, made a test rather than a comment. The shared keyword
% table matches 'age', and `contains('voltage', 'age')` is TRUE -- so a naive
% match types a VOLTAGE measurement as a DURATION, silently, and it validates.
% `subjectmeasurement.measurement` is FREE TEXT (its tombstone says so), so this
% migrator asks jQuantityLeaf for whole-word matching. Word boundaries only ever
% NARROW: they can turn a typed leaf into a passthrough, never the reverse.
b = subjectMeasurementBody();
b.subjectmeasurement.measurement = 'voltage';
out = runJ(b);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), ...
    'subjectmeasurement');
end

function testNoQuantityIsReadFromTheName(testCase)
% INVERTED 2026-11-26 from testWholeWordQuantitiesStillFold. Code audit batch
% 1 (C3) (Jess Haley, 2026-11-26): the keyword table (private/jQuantityLeaf,
% deleted) typed these names as mass, temperature, length and time. Each is
% now carried whole as v1, citing carry-145, and no observation is written.
for name = {'weight', 'body mass', 'temperature', 'body length', 'age', ...
        'duration', 'average speed'}
    b = subjectMeasurementBody();
    b.subjectmeasurement.measurement = name{1};
    [carried, notes, out] = did2.unittest.helpers.carryNote({b});
    verifyEmpty(testCase, out.quarantine, name{1});
    verifyTrue(testCase, carried, sprintf('"%s" is carried as the untouched v1 source', name{1}));
    verifyTrue(testCase, contains(notes, '[carry-145]'), sprintf('%s: %s', name{1}, notes));
    names = classNames(out);
    verifyFalse(testCase, any(startsWith(names, 'observation')), ...
        sprintf('"%s" is not typed: {%s}', name{1}, strjoin(names, ', ')));
end
end

function testNonScalarValuePassesThrough(testCase)
% GUARD 3. `value` is typed `matrix` with parameters [NaN,NaN], so a vector is
% permitted by the source. The quantity composites carry ONE number, so a vector
% has no honest cell -- and taking value(1) would silently discard the rest.
b = subjectMeasurementBody();
b.subjectmeasurement.value = [30 31];
out = runJ(b);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, did2.unittest.helpers.classKey(out.migrated{1}), ...
    'subjectmeasurement');
end

function testRejectsTheMeasurementSiblingsShape(testCase)
% `ontology_name` / `numeric_value` / `string_value` are `measurement`'s fields,
% not this class's. A body carrying them is a fixture built from the wrong
% sibling (or from the V_alpha snapshot), and reading it as a subjectmeasurement
% would produce an empty document that validates. Fail loudly instead.
b = subjectMeasurementBody();
b.subjectmeasurement = struct('ontology_name', 'PATO:0000011', 'name', 'age', ...
    'numeric_value', 30, 'string_value', '');
out = runJ(b);
verifyEqual(testCase, numel(out.quarantine), 1);
verifyTrue(testCase, contains(out.quarantine(1).reason, 'measurement'));
end

function testSubjectMeasurementCarryValidates(testCase)
% INVERTED 2026-11-26 from testSubjectMeasurementFoldValidates: with
% validation ON, the carried document is not quarantined and is the only
% output. runJ deliberately passes Validate=false, so this calls v1_to_v2
% directly.
out = did2.convert.v1_to_v2(subjectMeasurementBody(), ...
    'Validate', true, 'TargetVersion', 'did_v2');
if ~isempty(out.quarantine)
    verifyFail(testCase, sprintf('subjectmeasurement quarantined under validation: %s', ...
        out.quarantine(1).reason));
end
verifyEqual(testCase, classNames(out), {'subjectmeasurement'});
end

function v1 = measurementBody(node, label, numeric, str)
% NDI origin/main measurement.json: {ontologyName, name, numeric_value,
% string_value}, spelled as v1 spells it: the class reads raw v1
% (did2.convert.rawV1Classes), so a renamed `ontology_name` is outside the
% template and carries the document (carry-100).
v1 = struct();
v1.document_class = struct('class_name', 'measurement', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {'sub_42'});
v1.base = struct('id', 'me_1', 'session_id', 'sess_09', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.measurement = struct('ontologyName', node, 'name', label, ...
    'numeric_value', numeric, 'string_value', str);
end

function testAMeasuredNumberIsCarriedNotTyped(testCase)
% INVERTED 2026-11-26 from testMeasurementSiblingIsUnchangedByTheExtraction,
% which pinned 'body weight' 22.5 as an observation of mass. Code audit batch
% 1 (C3) (Jess Haley, 2026-11-26): a number is typed from no keyword of the
% node or label, so it is carried whole as v1, noted needs_mapping (no
% register row yet), and no observation or anchor is written. 'Age' and a
% label with no keyword are carried the same way.
cases = {'PATO:0000128', 'body weight', 22.5; ...
         'NCIT:C25150', 'Age', 12; ...
         'NCIT:C25206', 'Temperature', 37; ...
         'EMPTY:0000999', 'pellet count', 4};
for k = 1:size(cases, 1)
    v1 = measurementBody(cases{k, 1}, cases{k, 2}, cases{k, 3}, '');
    [carried, notes, out] = did2.unittest.helpers.carryNote({v1});
    verifyEmpty(testCase, out.quarantine, cases{k, 2});
    verifyTrue(testCase, carried, [cases{k, 2} ': carried as the untouched v1 source']);
    verifyTrue(testCase, contains(notes, ['needs_mapping: the measurement states ' ...
        'no quantity kind or unit for its number']), sprintf('%s: %s', cases{k, 2}, notes));
    names = classNames(out);
    verifyEqual(testCase, names, {'measurement'}, cases{k, 2});
end
end

function testATermMeasurementStillFolds(testCase)
% The one reading the document states by itself stays: a CURIE-shaped
% string value is a term observation of the subject, on the session anchor.
v1 = measurementBody('NCIT:C14250', 'Organism', [], 'NCBITaxon:10090');
out = runJ(v1);
verifyEmpty(testCase, out.quarantine);
obs = docOfClass(testCase, out, 'observation+term');
verifyEqual(testCase, did2.unittest.helpers.valueCell(obs).node, 'NCBITaxon:10090');
verifyEqual(testCase, obs.get('statement.variable.node'), 'NCIT:C14250');
verifyTrue(testCase, any(strcmp(classNames(out), did2.unittest.helpers.timeClassName())));
end

% ===================== FAMILY 2: the pyraview filter ========================

function useFilterIdSchema(testCase)
% A pre-[filters are methods] schema: the loaded one when its sampled_body still
% declares filter_id, else a copy whose sampled_body declares filter_id: its
% method_id renamed back (did-schema before [filter is on the statement, not
% the body]), or, where the body declares no method_id (after it), a filter_id
% edge added to its empty depends_on.
if loadedSchemaTakesFilterId()
    return;
end
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
files = did2.schema.cache.classFilesIn(tmp);  % any layout
f = files('sampled_body');
txt = fileread(f);
if contains(txt, '"name": "method_id"')
    txt = strrep(txt, '"name": "method_id"', '"name": "filter_id"');
    txt = strrep(txt, '"must_refer_to_document_class": "method"', ...
        '"must_refer_to_document_class": "frequency_filter"');
else
    txt = regexprep(txt, '"depends_on"\s*:\s*\[\s*\]', ...
        ['"depends_on": [{"name": "filter_id", "mustBeNonEmpty": false, ' ...
         '"documentation": "test copy", "must_refer_to_document_class": "frequency_filter"}]'], 'once');
end
fid = fopen(f, 'w'); fwrite(fid, txt); fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
edges = sampledBodyEdges(tmp);
assertTrue(testCase, any(strcmp(edges, 'filter_id')) && ~any(strcmp(edges, 'method_id')), ...
    'the copy''s sampled_body does not declare filter_id (and no method_id)');
end

function useNoStatementMethodSchema(testCase)
% A copy of the loaded schema whose `interaction` declares no method_id, so the
% observation has no home for the filter ([filter is on the statement, not the
% body], Jess Haley, 2026-12-01).
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
files = did2.schema.cache.classFilesIn(tmp);  % any layout
f = files('interaction');
txt = fileread(f);
entry = '\{[^{}]*"name"\s*:\s*"method_id"[^{}]*\}';
txt2 = regexprep(txt, [',\s*' entry], '', 'once');
if strcmp(txt2, txt)
    txt2 = regexprep(txt, [entry '\s*,?'], '', 'once');
end
fid = fopen(f, 'w'); fwrite(fid, txt2); fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
assertFalse(testCase, any(strcmp(classFileEdges(tmp, 'interaction'), 'method_id')), ...
    'the copy''s interaction still declares method_id');
assertFalse(testCase, any(strcmp(loadedChainEdges('observation'), 'method_id')), ...
    'the copy''s observation chain still declares method_id');
end

function testWithNoMethodIdOnTheObservationTheFilterFailsLoudly(testCase)
% [filter is on the statement, not the body] (Jess Haley, 2026-12-01): the
% filter's home is the owning statement's method_id. A loaded schema whose
% observation declares none is the pipeline's defect ([pipeline defects are
% not carries], Jess Haley, 2026-10-26): did2:convert:noFilterEdge, a
% quarantine, never a carry and never a method on a body.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useNoStatementMethodSchema(testCase);
verifyError(testCase, ...
    @() did2.convert.migrators_j.pyraview(pyraviewBody(predFilterBlock())), ...
    'did2:convert:noFilterEdge');
out = runJ(pyraviewBody(predFilterBlock()));
assertEqual(testCase, numel(out.quarantine), 1, 'the pyraview fails, it is not carried');
verifyEqual(testCase, out.quarantine(1).identifier, 'did2:convert:noFilterEdge');
verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
    'a schema defect is not a carry');
end

function testOnASchemaThatStillDeclaresFilterIdTheFilterFailsLoudly(testCase)
% The frequency_filter path is removed ([filters are methods], Jess Haley
% 2026-10-22). A loaded schema whose sampled_body still declares filter_id is
% the pipeline's defect, not the document's ([pipeline defects are not
% carries], Jess Haley, 2026-10-26, did-schema V_eta_go_forward_class_audit.md):
% every filter that would be built fails loudly, with or without a
% sampleFrequency, and is never carried and never a frequency_filter. (Replaces
% testOnTheFrequencyFilterPathASampleFrequencyFailsLoudly, which covered only
% a block with a sampleFrequency, and the frequency_filter tests.)
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useFilterIdSchema(testCase);
blocks = {predFilterBlock(), writerFilterBlock()};
for k = 1:numel(blocks)
    % the migrator itself raises, naming the cause
    verifyError(testCase, ...
        @() did2.convert.migrators_j.pyraview(pyraviewBody(blocks{k})), ...
        'did2:convert:schemaTooOld');
    try
        did2.convert.migrators_j.pyraview(pyraviewBody(blocks{k}));
    catch err
        verifySubstring(testCase, err.message, 'loaded schema is too old');
        verifySubstring(testCase, err.message, 'filter_id');
    end
    % through the pipeline it is a quarantine with that identifier, never a carry
    out = runJ(pyraviewBody(blocks{k}));
    assertEqual(testCase, numel(out.quarantine), 1, 'the pyraview fails, it is not carried');
    verifyEqual(testCase, out.quarantine(1).identifier, 'did2:convert:schemaTooOld');
    verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
        'a schema defect is not a carry');
    verifyFalse(testCase, any(strcmp(classNames(out), 'frequency_filter')));
end
% an all-pass builds no filter, so it needs no edge and does not fail
blk = struct('label', 'none', 'type', 'none', 'algorithm', 'none', ...
    'parameters', struct('sampleFrequency', NaN, 'order', NaN, ...
        'filterFrequency', NaN, 'passBandRipple', NaN, ...
        'stopbandAttentuation', NaN));
out = runJ(pyraviewBody(blk));
verifyEmpty(testCase, out.quarantine);
end

function testALabelThatDiffersFromItsTypeIsTheMethodName(testCase)
% INVERTED 2026-10-28 from ...CarriesTheDocument ([small unread settings] (2),
% carry-007): Decided by Jess Haley, 2026-10-27 [filter label is the method
% name] (did-schema V_eta_go_forward_class_audit.md, answers did-schema #136).
% A `label` that differs from `type` is written verbatim to the filter method's
% `name`; the term and parameters still come from the type and the v1
% parameters. A label equal to the type names nothing.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
blk = predFilterBlock();
blk.label = 'my high-pass';
m = filterMethodOf(testCase, blk);
verifyEqual(testCase, did2.document.blockOf(m, 'method').name, 'my high-pass');
verifyEqual(testCase, did2.document.blockOf(m, 'method').term.node, 'EMPTY:0000387');   % chebyshev_1, from the algorithm
blk.label = blk.type;
m = filterMethodOf(testCase, blk);
verifyTrue(testCase, ~isfield(did2.document.blockOf(m, 'method'), 'name') || isempty(did2.document.blockOf(m, 'method').name), ...
    'a label that restates the type is not written');
end

function testAFractionalOrderCarriesTheDocument(testCase)
% [small unread settings] (2): `order` is an integer field; a fractional one
% was dropped, and now carries the pyraview whole as v1.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
blk = predFilterBlock();
blk.parameters.order = 4.5;
out = runJ(pyraviewBody(blk));
verifyPyraviewCarried(testCase, out, 'order');
end

function testAFilterIsAMethodTheObservationNames(testCase)
% Jess Haley 2026-10-22 [filters are methods] (N1a): frequency_filter is
% deleted; the filter is a `method` document (term the design; parameters the
% band, the passband edges in Hz, the order as a count, ripple / attenuation
% in dB). INVERTED for [filter is on the statement, not the body] (Jess Haley,
% 2026-12-01): the OBSERVATION's method_id names it and no body does (was
% testAFilterIsAMethodOnceTheBodyTakesMethodId, which asserted the bodies'
% method_id).
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);

out = runJ(pyraviewBody(writerFilterBlock()));
verifyEmpty(testCase, out.quarantine);
names = classNames(out);
verifyEqual(testCase, sum(strcmp(names, 'frequency_filter')), 0, 'no frequency_filter');
verifyEqual(testCase, sum(strcmp(names, 'method')), 1, 'one method document');
m = out.migrated{strcmp(names, 'method')}.toStruct();
verifyEqual(testCase, did2.document.blockOf(m, 'method').term.node, 'EMPTY:0000387');
verifyEqual(testCase, did2.document.blockOf(m, 'method').term.name, 'Chebyshev type I filter');
p = did2.document.blockOf(m, 'method').parameters;
vars = arrayfun(@(x) char(x.variable.name), p, 'UniformOutput', false);
% registry terms (V_eta_frequency_filter_model_plan.md [filter terms from
% Wikidata], [passband edges paired])
band = p(strcmp(vars, 'filter band'));
verifyEqual(testCase, band.variable.node, 'EMPTY:0000389');
verifyEqual(testCase, band.term.node, 'wikidata:Q262754');
verifyEqual(testCase, band.term.name, 'high-pass filter');
low = p(strcmp(vars, 'passband low edge'));
verifyEqual(testCase, low.variable.node, 'EMPTY:0000390');
verifyEqual(testCase, low.numeric, 300);
verifyEqual(testCase, lower(char(low.unit.name)), 'hertz');
verifyFalse(testCase, any(strcmp(vars, 'passband high edge')), 'a high-pass is open above');
verifyEqual(testCase, p(strcmp(vars, 'filter order')).count, 4);
verifyEqual(testCase, p(strcmp(vars, 'filter order')).variable.node, 'EMPTY:0000394');
verifyEqual(testCase, p(strcmp(vars, 'passband ripple')).numeric, 0.8);
verifyEqual(testCase, p(strcmp(vars, 'passband ripple')).variable.node, 'EMPTY:0000395');
verifyFalse(testCase, any(strcmp(vars, 'stopband attenuation')), 'NaN is absent');
% the design's sample frequency, a parameter in hertz ([small unread settings]
% (2), Jess Haley, 2026-10-26), its variable the registered NCIT:C142234
% "Digital Sampling Rate" ([sample frequency is NCIT digital sampling rate],
% Jess Haley, 2026-11-30; VH-Lab/DID-matlab#486). INVERTED: it was the
% name-only 'sample frequency'.
sf = p(strcmp(vars, 'Digital Sampling Rate'));
assertNumElements(testCase, sf, 1);
verifyEqual(testCase, sf.variable.node, 'NCIT:C142234');
verifyEqual(testCase, sf.numeric, 20000);
verifyEqual(testCase, sf.unit.node, 'om:hertz');
verifyFalse(testCase, any(strcmp(vars, 'sample frequency')), ...
    'the name-only variable is no longer written');
verifyEqual(testCase, sort(vars(:))', sort({'filter band', 'passband low edge', ...
    'filter order', 'passband ripple', 'Digital Sampling Rate'}), ...
    'only the sample frequency''s variable changed');
% CONTROL: a filter that states no sampleFrequency writes no sampling-rate
% parameter (the term is the sample frequency's, not added to every method)
m0 = filterMethodOf(testCase, predFilterBlock());
[p0, vars0] = methodParams(m0);
verifyFalse(testCase, any(strcmp(vars0, 'Digital Sampling Rate')), 'no rate stated');
verifyFalse(testCase, any(arrayfun(@(x) strcmp(char(x.variable.node), 'NCIT:C142234'), p0)), ...
    'no rate stated (by node)');
obs = out.migrated{strcmp(names, 'observation+voltage')}.toStruct();
verifyEqual(testCase, depValue(obs, 'method_id'), did2.document.idOf(m), ...
    'the observation does not name the filter method');
bodies = out.migrated(strcmp(names, 'sampled_body'));
verifyEqual(testCase, numel(bodies), 2);
for k = 1:numel(bodies)
    sb = bodies{k}.toStruct();
    verifyEmpty(testCase, depValue(sb, 'method_id'), 'a body names the filter');
    verifyEmpty(testCase, depValue(sb, 'filter_id'));
end
end

function testFilterMethodTermsAreTheRegistryTerms(testCase)
% V_eta_frequency_filter_model_plan.md, Jess Haley 2026-10-22 [filter terms from
% Wikidata] and [passband edges paired]: every design, band value and parameter
% variable the filter method writes is the term registry's node and name.
% Same schema as testAFilterIsAMethodTheObservationNames (useMethodSchema).
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);

designs = { ...
    'chebyshev_1', 'EMPTY:0000387', 'Chebyshev type I filter'; ...
    'chebyshev_2', 'EMPTY:0000388', 'Chebyshev type II filter'; ...
    'butterworth', 'wikidata:Q1018162', 'Butterworth filter'; ...
    'elliptic', 'wikidata:Q1051541', 'elliptic filter'; ...
    'bessel', 'wikidata:Q830123', 'Bessel filter'; ...
    'fir', 'wikidata:Q117785', 'Finite Impulse Response filter'};
for d = 1:size(designs, 1)
    blk = predFilterBlock();
    blk.algorithm = designs{d, 1};
    m = filterMethodOf(testCase, blk);
    verifyEqual(testCase, did2.document.blockOf(m, 'method').term.node, designs{d, 2}, designs{d, 1});
    verifyEqual(testCase, did2.document.blockOf(m, 'method').term.name, designs{d, 3}, designs{d, 1});
end

% band values, and the edge variables each band writes
bands = { ...
    'high', 300, 'wikidata:Q262754', 'high-pass filter', {'passband low edge'}; ...
    'low', 300, 'wikidata:Q918242', 'low-pass filter', {'passband high edge'}; ...
    'bandpass', [300 3000], 'wikidata:Q2718101', 'band-pass filter', ...
        {'passband low edge', 'passband high edge'}};
edgeNodes = struct('low', 'EMPTY:0000390', 'high', 'EMPTY:0000391');
for b = 1:size(bands, 1)
    blk = predFilterBlock();
    blk.type = bands{b, 1};
    blk.label = bands{b, 1};   % a label that differs from the type is carried
    blk.parameters.filterFrequency = bands{b, 2};
    blk.parameters.stopbandAttentuation = 40;
    m = filterMethodOf(testCase, blk);
    p = did2.document.blockOf(m, 'method').parameters;
    vars = arrayfun(@(x) char(x.variable.name), p, 'UniformOutput', false);
    band = p(strcmp(vars, 'filter band'));
    verifyEqual(testCase, band.variable.node, 'EMPTY:0000389', bands{b, 1});
    verifyEqual(testCase, band.term.node, bands{b, 3}, bands{b, 1});
    verifyEqual(testCase, band.term.name, bands{b, 4}, bands{b, 1});
    for e = bands{b, 5}
        edge = p(strcmp(vars, e{1}));
        assertEqual(testCase, numel(edge), 1, sprintf('%s: %s', bands{b, 1}, e{1}));
        side = strtok(strrep(e{1}, 'passband ', ''));
        verifyEqual(testCase, edge.variable.node, edgeNodes.(side), e{1});
        verifyEqual(testCase, edge.unit.node, 'om:hertz', e{1});
    end
    verifyEqual(testCase, p(strcmp(vars, 'filter order')).variable.node, 'EMPTY:0000394');
    % [units bound] (V_eta_data_body_model_plan.md): a parameter's canonical
    % unit is a registered term, om:decibel for ripple and attenuation
    rip = p(strcmp(vars, 'passband ripple'));
    verifyEqual(testCase, rip.variable.node, 'EMPTY:0000395');
    verifyEqual(testCase, rip.unit.node, 'om:decibel');
    verifyEqual(testCase, rip.unit.name, 'decibel');
    att = p(strcmp(vars, 'stopband attenuation'));
    verifyEqual(testCase, att.variable.node, 'EMPTY:0000396');
    verifyEqual(testCase, att.unit.node, 'om:decibel');
    verifyEqual(testCase, att.unit.name, 'decibel');
    verifyEqual(testCase, att.source_unit.node, 'om:decibel');
end
end

function m = filterMethodOf(testCase, blk)
out = runJ(pyraviewBody(blk));
verifyEmpty(testCase, out.quarantine);
names = classNames(out);
assertEqual(testCase, sum(strcmp(names, 'method')), 1, 'one method document');
m = out.migrated{strcmp(names, 'method')}.toStruct();
end

function testAllPassEmitsNoFilterAndNoEdge(testCase)
% filterData.m:34-42: an all-pass records type 'none' and algorithm 'none'. The
% model's `band` and `algorithm` are both mustBeNonEmpty with value_sets that
% have no 'none' member -- an all-pass is not a filter. Emit nothing, and leave
% the bodies exactly as they were before this change. 2026-10-26: label 'none'
% (the read-back path) and no sample frequency; the creation path's label
% 'all' and its rate carry the document (testTheWritersAllPassIsCarriedAsV1).
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
blk = struct('label', 'none', 'type', 'none', 'algorithm', 'none', ...
    'parameters', struct('sampleFrequency', NaN, 'order', NaN, ...
        'filterFrequency', NaN, 'passBandRipple', NaN, ...
        'stopbandAttentuation', NaN));
out = runJ(pyraviewBody(blk));
verifyEmpty(testCase, out.quarantine);
names = classNames(out);
verifyFalse(testCase, any(strcmp(names, 'frequency_filter')));
verifyFalse(testCase, any(strcmp(names, 'method')));
bodies = out.migrated(strcmp(names, 'sampled_body'));
verifyNotEmpty(testCase, bodies);
for k = 1:numel(bodies)
    verifyEmpty(testCase, depValue(bodies{k}.toStruct(), 'filter_id'));
    verifyEmpty(testCase, depValue(bodies{k}.toStruct(), 'method_id'));
end
end

function testAnAllPassRateEqualToTheNativeRateIsNotACarry(testCase)
% [pass-through filter sample frequency] (Jess Haley, 2026-10-26): an all-pass
% filter's sampleFrequency equal to the pyraview's native_rate (NDI's writer
% sets both from one variable, makePyraviewDoc.m:53/58/157) is recoverable from
% the body's rate: no carry, no filter document.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
blk = struct('label', 'none', 'type', 'none', 'algorithm', 'none', ...
    'parameters', struct('sampleFrequency', 20000, 'order', NaN, ...
        'filterFrequency', NaN, 'passBandRipple', NaN, ...
        'stopbandAttentuation', NaN));
out = runJ(pyraviewBody(blk));   % native_rate 20000
verifyEmpty(testCase, out.quarantine);
verifyFalse(testCase, isfield(out.summary.migration_notes, 'carried_as_v1'), ...
    'an all-pass rate equal to the native rate was carried');
verifyNotEmpty(testCase, out.migrated(strcmp(classNames(out), 'sampled_body')));
end

function testAnAllPassRateThatDiffersFromTheNativeRateIsCarried(testCase)
% [pass-through filter sample frequency]: a rate that differs is carried as v1
% (carry-061, malformed).
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
blk = struct('label', 'none', 'type', 'none', 'algorithm', 'none', ...
    'parameters', struct('sampleFrequency', 30000, 'order', NaN, ...
        'filterFrequency', NaN, 'passBandRipple', NaN, ...
        'stopbandAttentuation', NaN));
out = runJ(pyraviewBody(blk));   % native_rate 20000
verifyPyraviewCarried(testCase, out, '[carry-061] filter.parameters.sampleFrequency');
end

function testTheWritersAllPassIsCarriedAsV1(testCase)
% filterData.m:29-42 on the creation path: label 'all', type 'none', and the
% probe's rate. The label differs from the type and the rate has no method to
% hold it, so the pyraview is carried whole as v1 ([small unread settings]
% (2), Jess Haley, 2026-10-26).
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
blk = struct('label', 'all', 'type', 'none', 'algorithm', 'none', ...
    'parameters', struct('sampleFrequency', 20000, 'order', NaN, ...
        'filterFrequency', NaN, 'passBandRipple', NaN, ...
        'stopbandAttentuation', NaN));
out = runJ(pyraviewBody(blk));
verifyPyraviewCarried(testCase, out, 'filter.label');
end

function testUnknownVocabularyIsCarriedNotGuessed(testCase)
% INVERTED 2026-10-26 (was testUnknownVocabularyEmitsNothing, which dropped the
% filter). v1 has no spelling for a notch, and no design family outside the
% six in the value_set. An unrecognised value is still never guessed (mapping
% an unknown band onto band_pass would be a confident, wrong, cleanly-validating
% specification); the pyraview is carried whole as v1 instead of losing its
% filter ([generic stage is lossless], Jess Haley, 2026-10-25).
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
blk = predFilterBlock();
blk.type = 'notch';
blk.label = 'notch';
out = runJ(pyraviewBody(blk));
verifyPyraviewCarried(testCase, out, 'no mapping');

blk = predFilterBlock();
blk.algorithm = 'savitzky_golay';
out = runJ(pyraviewBody(blk));
verifyPyraviewCarried(testCase, out, 'no mapping');
end

function testPyraviewWithNoFilterBlockIsUnchanged(testCase)
% The pre-existing fold must be untouched when there is no filter block: the
% observation, one sampled_body per level, and the session anchor -- and no
% stray frequency_filter.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
out = runJ(pyraviewBody());
names = classNames(out);
verifyTrue(testCase, any(strcmp(names, 'observation+voltage')));
verifyTrue(testCase, any(strcmp(names, did2.unittest.helpers.timeClassName())));
verifyEqual(testCase, sum(strcmp(names, 'sampled_body')), 2);
verifyFalse(testCase, any(strcmp(names, 'frequency_filter')));
verifyFalse(testCase, any(strcmp(names, 'method')));
end

% ===================== the filter method, fact by fact =======================
% Jess Haley 2026-10-22 [filters are methods]: frequency_filter is deleted and
% the filter is a `method` document, named by the observation's method_id
% ([filter is on the statement, not the body], Jess Haley, 2026-12-01; by
% sampled_body.method_id before it). Each test
% below asserts on the method document what a frequency_filter test asserted on
% the frequency_filter (the old tests are removed with the old path, named in
% each comment): the design term, the band, the passband edges, the order, the
% ripple and attenuation, and their units. Each runs on the loaded schema
% (useMethodSchema).

function testFilterBlockBecomesAMethodDocument(testCase)
% was testFilterBlockBecomesAFrequencyFilterDocument (on frequency_filter)
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);
out = runJ(pyraviewBody(predFilterBlock()));
verifyEmpty(testCase, out.quarantine);
verifyFalse(testCase, any(strcmp(classNames(out), 'frequency_filter')));
m = methodOf(testCase, out);
[p, vars] = methodParams(m);
% algorithm -> the method's term (the design); type -> the band parameter
verifyEqual(testCase, did2.document.blockOf(m, 'method').term.node, 'EMPTY:0000387');
verifyEqual(testCase, did2.document.blockOf(m, 'method').term.name, 'Chebyshev type I filter');
band = p(strcmp(vars, 'filter band'));
assertNumElements(testCase, band, 1);
verifyEqual(testCase, band.term.name, 'high-pass filter');
ord = p(strcmp(vars, 'filter order'));
assertNumElements(testCase, ord, 1);
verifyEqual(testCase, ord.count, 4);
% BAND EDGES, NOT A CUTOFF: a high-pass has a low edge and no high edge
low = p(strcmp(vars, 'passband low edge'));
assertNumElements(testCase, low, 1);
verifyEqual(testCase, low.numeric, 300);
verifyEqual(testCase, low.unit.node, 'om:hertz');
verifyEqual(testCase, low.source_unit.node, 'om:hertz');
verifyEqual(testCase, low.source_unit.name, 'hertz');
verifyFalse(testCase, any(strcmp(vars, 'passband high edge')));
% the ripple, in decibels
rip = p(strcmp(vars, 'passband ripple'));
assertNumElements(testCase, rip, 1);
verifyEqual(testCase, rip.numeric, 0.8);
verifyEqual(testCase, rip.unit.node, 'om:decibel');
verifyEqual(testCase, rip.source_unit.node, 'om:decibel');
verifyEqual(testCase, rip.source_unit.name, 'decibel');
end

function testMethodBandComesFromFilterTypeAfterTheSuperclassRename(testCase)
% was testBandComesFromFilterTypeAfterTheSuperclassRename (on frequency_filter): the full pipeline
% (filter.type renamed filter_type by the superclass pass) and a direct call
% (still `type`) resolve the same band
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);
[p, vars] = methodParams(methodOf(testCase, runJ(pyraviewBody(predFilterBlock()))));
verifyEqual(testCase, p(strcmp(vars, 'filter band')).term.name, 'high-pass filter');

bodies = did2.convert.migrators_j.pyraview(pyraviewBody(predFilterBlock()));
names = cellfun(@(b) did2.unittest.helpers.classKey(b), bodies, 'UniformOutput', false);
idx = find(strcmp(names, 'method'), 1);
assertNotEmpty(testCase, idx);
p = did2.document.blockOf(bodies{idx}, 'method').parameters;
if iscell(p); p = [p{:}]; end
vars = arrayfun(@(x) char(x.variable.name), p, 'UniformOutput', false);
verifyEqual(testCase, p(strcmp(vars, 'filter band')).term.name, 'high-pass filter');
end

function testMethodNaNParametersAreAbsentNotCarried(testCase)
% was testNaNParametersAreAbsentNotCarried (on frequency_filter)
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);
[~, vars] = methodParams(methodOf(testCase, runJ(pyraviewBody(predFilterBlock()))));
verifyFalse(testCase, any(strcmp(vars, 'stopband attenuation')));
% and nothing was invented for the stopband this design does not have
verifyFalse(testCase, any(startsWith(vars, 'stopband')));
end

function testMethodMisspelledStopbandAttenuationIsRead(testCase)
% was testMisspelledStopbandAttenuationIsRead (on frequency_filter)
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);
blk = predFilterBlock();
blk.algorithm = 'chebyshev_2';
blk.parameters.passBandRipple = NaN;
blk.parameters.stopbandAttentuation = 40;
m = methodOf(testCase, runJ(pyraviewBody(blk)));
verifyEqual(testCase, did2.document.blockOf(m, 'method').term.name, 'Chebyshev type II filter');
[p, vars] = methodParams(m);
att = p(strcmp(vars, 'stopband attenuation'));
assertNumElements(testCase, att, 1);
verifyEqual(testCase, att.numeric, 40);
verifyEqual(testCase, att.unit.node, 'om:decibel');
verifyEqual(testCase, att.source_unit.node, 'om:decibel');
verifyEqual(testCase, att.source_unit.name, 'decibel');
% chebyshev_2 has no passband ripple -- the NaN must not have been carried
verifyFalse(testCase, any(strcmp(vars, 'passband ripple')));
end

function testMethodLabelEqualToTypeIsNotDuplicated(testCase)
% was testLabelEqualToTypeIsNotDuplicated (on frequency_filter)
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);
m = methodOf(testCase, runJ(pyraviewBody(predFilterBlock())));
[~, vars] = methodParams(m);
verifyFalse(testCase, isfield(did2.document.blockOf(m, 'method'), 'label'));
verifyFalse(testCase, any(strcmp(vars, 'label')));
end

function testTheObservationNamesTheOneFilterMethodAndNoBodyDoes(testCase)
% INVERTED for [filter is on the statement, not the body] (Jess Haley,
% 2026-12-01, did-schema #414): `sampled_body.method_id` is removed; the
% filter is the owning statement's method_id; a body only stores one value's
% bytes. Was testEveryLevelBodyPointsAtTheOneFilterMethod (method_id on every
% level body). Still one method document, not one per level.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);
out = runJ(pyraviewBody(predFilterBlock()));
m = methodOf(testCase, out);
names = classNames(out);
obs = out.migrated{strcmp(names, 'observation+voltage')}.toStruct();
verifyEqual(testCase, depValue(obs, 'method_id'), did2.document.idOf(m));
bodies = out.migrated(strcmp(names, 'sampled_body'));
verifyEqual(testCase, numel(bodies), 2);
for k = 1:numel(bodies)
    s = bodies{k}.toStruct();
    verifyEmpty(testCase, depValue(s, 'method_id'));
    verifyEmpty(testCase, depValue(s, 'filter_id'));
    verifyEqual(testCase, depValue(s, 'owner_id'), 'pv_1');
end
verifyEqual(testCase, sum(strcmp(names, 'method')), 1);
end

function testMethodBandPassNeedsTwoEdges(testCase)
% was testBandPassNeedsTwoEdges (on frequency_filter)
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);
blk = predFilterBlock();
blk.type = 'bandpass';
blk.label = 'bandpass';
blk.parameters.filterFrequency = [300 3000];
[p, vars] = methodParams(methodOf(testCase, runJ(pyraviewBody(blk))));
verifyEqual(testCase, p(strcmp(vars, 'filter band')).term.name, 'band-pass filter');
verifyEqual(testCase, p(strcmp(vars, 'passband low edge')).numeric, 300);
verifyEqual(testCase, p(strcmp(vars, 'passband high edge')).numeric, 3000);

blk.parameters.filterFrequency = 300;
[~, vars] = methodParams(methodOf(testCase, runJ(pyraviewBody(blk))));
verifyFalse(testCase, any(startsWith(vars, 'passband') & endsWith(vars, 'edge')), ...
    'one number for a band-pass asserts neither edge');
end

function testMethodLowPassPutsTheEdgeOnTheHighSide(testCase)
% was testLowPassPutsTheEdgeOnTheHighSide (on frequency_filter)
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);
blk = predFilterBlock();
blk.type = 'low';
blk.label = 'low';
[p, vars] = methodParams(methodOf(testCase, runJ(pyraviewBody(blk))));
verifyEqual(testCase, p(strcmp(vars, 'filter band')).term.name, 'low-pass filter');
verifyEqual(testCase, p(strcmp(vars, 'passband high edge')).numeric, 300);
verifyFalse(testCase, any(strcmp(vars, 'passband low edge')));
end

function testPyraviewFilterMethodFoldValidates(testCase)
% was testPyraviewFilterFoldValidates (on frequency_filter): validation ON, so the method document
% and the observation's method_id edge ([filter is on the statement, not the
% body]) have to agree with the schema
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
useMethodSchema(testCase);
out = did2.convert.v1_to_v2(pyraviewBody(predFilterBlock()), ...
    'Validate', true, 'TargetVersion', 'did_v2');
if ~isempty(out.quarantine)
    verifyFail(testCase, sprintf('pyraview+filter quarantined under validation: %s', ...
        out.quarantine(1).reason));
end
verifyTrue(testCase, any(strcmp(classNames(out), 'method')));
verifyFalse(testCase, any(strcmp(classNames(out), 'frequency_filter')));
end
