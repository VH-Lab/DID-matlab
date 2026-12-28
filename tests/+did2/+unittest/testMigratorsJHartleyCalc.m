function tests = testMigratorsJHartleyCalc
%TESTMIGRATORSJHARTLEYCALC The receptive-field fold: `hartley_calc` -> a
%   `receptive_field_calculation` leaf + two plane bodies + a spike-time input
%   body, and the guards that stop it folding something it cannot justify.
%
%   STATUS: NEVER RUN LOCALLY. `command -v matlab octave` exits 1 in the
%   container these were written in, so every assertion below is UNEXECUTED
%   here. CI is the first execution. Treat a green run as the evidence, not this
%   file.
%
%   ---------------------------------------------------------------------
%   WHAT IS UNDER TEST
%   ---------------------------------------------------------------------
%   DID-schema V_eta_ngrid_family_findings.md, TEAM-SIGN-OFF [receptive field
%   fold] + [receptive field naming], jess@walthamdatascience.com / 2026-08-17.
%   The migrator's own header quotes it in full; the tests below pin the parts
%   that are checkable without a corpus.
%
%   ---------------------------------------------------------------------
%   PROVENANCE OF THE FIXTURE -- IT IS A REAL DOCUMENT, MEASURED
%   ---------------------------------------------------------------------
%   `hartleyCalcV1()` is the shape of the 210 real `hartley_calc` documents in
%   corpus 20211116, read off the unpacked corpus rather than from any DID-side
%   schema (the ground-truth rule: fixtures are built from the writer, never
%   from our own schema). Every structural fact it asserts was counted across
%   all 210:
%
%     DENOMINATOR: 1220 json file(s) in the corpus; 210 of class `hartley_calc`
%       210  blocks = app, base, depends_on, document_class, files,
%            hartley_calc, hartley_reverse_correlation, ngrid, reverse_correlation
%       210  ngrid = {data_size 8, data_type 'double', data_dim [200 200 36 2],
%            coordinates (436 values)}
%       210  reverse_correlation = {method 'Hartley', dimension_labels ''}
%       210  hartley_calc.input_parameters = {T (36), X_sample 1, Y_sample 1}
%       210  hartley_reverse_correlation = {stimulus_properties (8 keys),
%            reconstruction_properties {T_coords 36, X_coords 200, Y_coords 200},
%            hartley_numbers {S, KXV, KYV, ORDER}, spiketimes, frameTimes}
%       210  depends_on = {element_id, stimulus_presentation_id}, BOTH non-empty
%       210  files.file_list = {'hartley_results.ngrid'}
%       210  coordinates segmented [36 200 200] == (T_coords, X_coords, Y_coords)
%       210  X_coords == 1..200 and Y_coords == 1..200
%       210  T == reconstruction_properties.T_coords
%       210  len(frameTimes) == 3360 == len(hartley_numbers.KXV)
%
%   THE REAL EXTENTS ARE USED, NOT SHRUNK ONES. [200 200 36 2] is 436
%   coordinate values and 3,360 frame times -- cheap to build and the only way
%   the "436 against a data_dim summing to 438" arithmetic the signature turns
%   on is actually exercised. Only `spiketimes` is shortened, and deliberately:
%   its length is genuinely per-document (194 distinct values across the 210,
%   from 4 to 13,379), so no single length would be more real than another.
%
%   THE T VECTOR IS THE REAL ONE, VERBATIM, INCLUDING ITS FLOATING-POINT NOISE.
%   That is load-bearing for testTheLagAxisCarriesItsValuesRatherThanASpacing:
%
%     DENOMINATOR: 210 hartley_calc document(s); 1 distinct T vector
%     T reproducible EXACTLY by origin -0.1 + k*0.01 :  0 of 210
%     6 of the 36 entries differ at the ulp (T(25) = 0.14 vs 0.13999999999999999)
%
%   so a regular axis would hand back different doubles from the stored ones,
%   and `values` is the lossless carry rather than a stylistic choice. A fixture
%   built from `-0.1:0.01:0.25` would make that test pass for the wrong reason.
%
%   FIELD NAMES ARE THE POST-`universalRenames` SPELLINGS, because that is what
%   a migrator is handed. The one field that moves is `frameTimes` ->
%   `frame_times`: universalRenames snake_cases block keys and the field names
%   ONE level inside each block and nothing deeper, so `T_coords`, `K_max` and
%   `KXV` arrive verbatim.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% The migrators run inside did2.convert.v1_to_v2, which disarms the
% TermRegistry strict mode for the call (T19: the check is for imports; a
% migrator transcribes the source's own terms, which the registry need not
% hold yet). A test that calls a migrator directly runs it the same way.
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
% RE-ARMED 2026-10-21. On did-schema #88 before data_body AMENDMENT 5,
% receptive_field.value was a REQUIRED structure declaring no sub-fields, so
% hartley_calc passed through and these tests were filtered. AMENDMENT 5 (rule
% `value_inline_or_body` on `value`, Jess Haley, signed 2026-10-21) replaced
% the required value: a receptive field is `data_body: true` with an empty
% `value`. A schema without the rule cannot hold the fold.
testCase.assumeTrue(valueRuleDeclared(), ...
    ['the loaded schema''s `value` does not declare `value_inline_or_body` ' ...
     '(did-schema before data_body AMENDMENT 5), so receptive_field.value ' ...
     'is still required and the fold cannot be stated']);
end

function setup(testCase)
% [hartley leftovers checked] (Jess Haley, 2026-10-26): the migrator compares
% `stimulus_properties` with the referenced presentation's settings, which
% v1_to_v2 indexes from its batch (did2.convert.stimulusPresentationSpecs). A
% test that calls the migrator directly loads the fixture's presentation the
% same way; the teardown forgets it, so no test sees another's.
did2.convert.stimulusPresentationSpecs('reset');
did2.convert.stimulusPresentationSpecs('load', {stimulusPresentationV1()});
testCase.addTeardown(@() did2.convert.stimulusPresentationSpecs('reset'));
end

function tf = valueRuleDeclared()
tf = false;
c = did2.schema.cache.shared().getClass('value');
if ~isfield(c, 'rules') || isempty(c.rules)
    return;
end
r = c.rules;
if iscell(r)
    names = cellfun(@(x) char(x.name), r, 'UniformOutput', false);
else
    names = {r.name};
end
tf = any(strcmp(names, 'value_inline_or_body'));
end

% ===================== the shape ===========================================

function testTheFoldEmitsTheLeafTheTwoPlanesAndTheSpikeInput(testCase)
% The leaf, the session anchor every calculator fold carries, the entities the
% app block becomes (software, operating system, interpreter on #88; the
% pre-#88 `runtime_environment` entity is gone), TWO statements (one per
% plane, [hartley planes are two statements], Jess Haley, 2026-11-03), TWO
% plane bodies, the hartley numbers body ([hartley numbers stored, copies
% not]) and ONE input body.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyEqual(testCase, sum(strcmp(names, 'receptive_field_calculation')), 2, strjoin(names, ', '));
verifyEqual(testCase, sum(strcmp(names, 'sampled_body')), 4, ...
    'two planes, the hartley numbers and the spike-time input body');
verifyEqual(testCase, sum(strcmp(names, did2.unittest.helpers.timeClassName())), 1);
% the calculator, its operating system and its interpreter are each a
% `software` entity on #88
verifyGreaterThanOrEqual(testCase, sum(strcmp(names, 'software')), 1);
verifyEqual(testCase, sum(strcmp(names, 'runtime_environment')), 0);
end

function testTheLeafIsTheSignedClassAndItsSuperclassPair(testCase)
% TEAM-SIGN-OFF [receptive field naming]: the composite is `receptive_field`
% and the leaf is `receptive_field_calculation` (on #88 a `calculation` whose
% chain holds `receptive_field`). The method is NOT in the name -- T11 -- so
% this also pins that no class called `spike_triggered_average` or
% `hartley_receptive_field` is emitted.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
leaf = staLeaf(out);
supers = {leaf.document_class.superclasses.class_name};
verifyTrue(testCase, ismember('calculation', supers));
if did2.schema.cache.shared().hasClass('receptive_field')
    verifyTrue(testCase, ismember('receptive_field', supers));
else
    % [receptive field value retires] (Decided by Jess Haley, 2026-12-11,
    % did-schema did_v2_go_forward_class_audit.md): the empty value kind is
    % retired into receptive_field_calculation, which takes `value` directly
    verifyFalse(testCase, ismember('receptive_field', supers));
    verifyTrue(testCase, ismember('value', supers));
end
names = cellfun(@(b) did2.unittest.helpers.classKey(b), out, 'UniformOutput', false);
verifyFalse(testCase, any(contains(names, 'hartley')), ...
    'the method must not appear in any emitted class name (T11)');
verifyFalse(testCase, any(contains(names, 'spike_triggered')));
end

% ===================== the calculator contract =============================

function testTheSourceIdIsPRESERVEDOnTheLeafAndOnNothingElse(testCase)
% THE CALCULATOR RULE, and it is the expensive one: dissolution changes the id
% and every inbound reference dangles. Soph went red with 11,448 such orphans.
% The id lands on EXACTLY ONE emitted body, or a follower cannot tell which.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
verifyEqual(testCase, did2.document.idOf(staLeaf(out)), 'hc_1');
carriers = 0;
for k = 1:numel(out)
    if ~isempty(did2.document.idOf(out{k})) ...
            && strcmp(did2.document.idOf(out{k}), 'hc_1')
        carriers = carriers + 1;
    end
end
verifyEqual(testCase, carriers, 1, ...
    'the source id must land on exactly one emitted body');
end

function testElementIdBecomesTheEntityAndThePresentationBecomesAnInput(testCase)
% `element_id` IS a subject edge -- +migrators_j/element.m promotes elements to
% subjects with their ids PRESERVED -- and on #88 it is the leaf's `entity_id`.
% The presentation is provenance, not a subject: an `input_id` (the pre-#88
% `derived_from_1`). A calculation REQUIRES an operating system, named from
% the app block.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
leaf = staLeaf(out);
verifyEqual(testCase, depValueOf(leaf, 'entity_id'), 'elem_7');
verifyEqual(testCase, depValueOf(leaf, 'input_id'), 'pres_3');
verifyNotEmpty(testCase, depValueOf(leaf, 'time_reference_id'));
verifyNotEmpty(testCase, depValueOf(leaf, 'software_id'));
verifyNotEmpty(testCase, depValueOf(leaf, 'operating_system_id'));
end

function testEveryEmittedEdgeIsNonEmpty(testCase)
% THE INVENTED-EMPTY-EDGE SWEEP, with its DENOMINATOR asserted first --
% without that an empty `out` would make this vacuously true.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
edges = 0;
for k = 1:numel(out)
    if ~isfield(out{k}, 'depends_on'); continue; end
    d = out{k}.depends_on;
    for j = 1:numel(d)
        edges = edges + 1;
        verifyNotEmpty(testCase, edgeId(d(j)), sprintf( ...
            'body %d (%s) declares edge `%s` with an empty value', ...
            k, out{k}.document_class.class_name, d(j).name));
    end
end
verifyGreaterThanOrEqual(testCase, edges, 8, ...
    ['DENOMINATOR: the sweep must actually see edges -- entity_id, ' ...
     'time_reference_id, input_id, software_id and operating_system_id on ' ...
     'the leaf, and owner_id on each of the 3 bodies']);
end

function testTheSubjectEdgeIsNeverEmittedBlank(testCase)
% THE HUSK TEST, read through `.document_id`, the second spelling the edge
% readers accept, so the reader divergence that produced the image_stack husk
% cannot come back through this migrator.
v1 = hartleyCalcV1();
v1.depends_on = struct('name', {'element_id', 'stimulus_presentation_id'}, ...
    'document_id', {'elem_7', 'pres_3'});
out = did2.convert.migrators_j.hartley_calc(v1);
verifyEqual(testCase, ...
    depValueOf(staLeaf(out), 'entity_id'), 'elem_7');
end

% ===================== the composite value =================================

function testTheMethodIsTheCalculatorAndEachPlaneIsItsOwnStatement(testCase)
% #73 item 57 moved the method onto the statement: its term is the
% calculator. INVERTED 2026-11-03 ([hartley planes are two statements],
% Decided by Jess Haley): each plane is the value of its own statement, the
% spike-triggered average (the source id) and the null cumulative
% probability, and no body carries a "represented quantity" condition.
% INVERTED 2026-11-18 ([hartley plane terms], Decided by Jess Haley): the two
% variables were plain labels; they are now wikidata:Q7577165 and
% EMPTY:0000448, each with its node.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
leaf = staLeaf(out);
% INVERTED 2026-10-30: [data analysis is the general method] (Jess Haley, did-schema
% V_eta_go_forward_class_audit.md, G29): the method term of a calculation that
% is not a fit is EDAM:operation_2945 "Data analysis"; the calculator is the software.
% [calculator provenance is software and technique] (Jess Haley, 2026-12-11):
% the technique, once the term registry holds it
verifyEqual(testCase, did2.unittest.helpers.termNode(did2.document.blockOf(leaf, 'interaction').method.term), ...
    did2.unittest.helpers.techniqueNode('rf', 'EDAM:operation_2945'));
leaves = allOf(out, 'receptive_field_calculation');
verifyEqual(testCase, numel(leaves), 2, 'one statement per plane');
verifyEqual(testCase, cellfun(@(b) char(did2.document.blockOf(b, 'statement').variable.name), leaves, ...
    'UniformOutput', false), {'spike-triggered average', 'null cumulative probability'});
verifyEqual(testCase, cellfun(@(b) char(did2.document.blockOf(b, 'statement').variable.node), leaves, ...
    'UniformOutput', false), {'wikidata:Q7577165', 'EMPTY:0000448'}, ...
    '[hartley plane terms]: each plane''s variable carries its node');
verifyEqual(testCase, did2.document.idOf(leaves{1}), 'hc_1', 'the source id is the spike-triggered average''s');
verifyNotEqual(testCase, did2.document.idOf(leaves{2}), 'hc_1');
verifyEqual(testCase, depValueOf(leaves{2}, 'entity_id'), depValueOf(leaves{1}, 'entity_id'));
verifyEqual(testCase, depValueOf(leaves{2}, 'input_id'), depValueOf(leaves{1}, 'input_id'));
planes = planeBodies(out);
verifyEqual(testCase, numel(planes), 2);
verifyEqual(testCase, depValueOf(planes{1}, 'owner_id'), did2.document.idOf(leaves{1}));
verifyEqual(testCase, depValueOf(planes{2}, 'owner_id'), did2.document.idOf(leaves{2}));
sb = allOf(out, 'sampled_body');
for k = 1:numel(sb)
    verifyFalse(testCase, isfield(did2.document.blockOf(sb{k}, 'data_body'), 'conditions') ...
        && ~isempty(did2.document.blockOf(sb{k}, 'data_body').conditions), 'no body carries a condition');
end
end

function testTheRoundTripFindsThePlanesByNodeAndOlderLabelsByName(testCase)
% [hartley plane terms] (Jess Haley, 2026-11-18): the round trip tells the two
% statements apart by the variable's node (code compares by node first); a
% statement migrated before the terms were decided has a plain label and no
% node, and is still found by its name. A wrong node is not read as a plane.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
[~, spec] = did2.convert.roundtrip.hartley_calc(out);
labelled = out;
wrong = out;
for k = 1:numel(out)
    if strcmp(did2.unittest.helpers.classKey(out{k}), 'receptive_field_calculation')
        labelled{k} = withVariableNode(labelled{k}, '');
        wrong{k} = withVariableNode(wrong{k}, 'EMPTY:0000001');
    end
end
[~, specLabelled] = did2.convert.roundtrip.hartley_calc(labelled);
verifyEqual(testCase, specLabelled.unplaced, spec.unplaced, ...
    'a plain-label variable (no node) is read by its name, as before');
[~, specWrong] = did2.convert.roundtrip.hartley_calc(wrong);
verifyGreaterThan(testCase, numel(specWrong.unplaced), numel(spec.unplaced), ...
    'a variable with another node is not read as a plane');
end

function testTheValueIsInItsBodiesAndCarriesTheEncoding(testCase)
% data_body AMENDMENT 5: `receptive_field.value` declares no sub-fields, so the
% value is in data bodies (`data_body: true`) and the inline value stays
% empty. The bytes are a plain array in sampled_body documents, so the leaf
% says their type (`data_type`), with the source spelling beside it.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
leaf = staLeaf(out);
[v, external] = did2.schema.cache.shared().valueCellIn(leaf);   % `data_body` (nested) or `external` (flat)
verifyTrue(testCase, external);
verifyEqual(testCase, did2.document.blockOf(leaf, 'value').data_type, 'float64');
verifyEqual(testCase, did2.document.blockOf(leaf, 'value').source_data_type, 'double');
verifyTrue(testCase, isempty(v) || (isstruct(v) && isempty(fieldnames(v))), ...
    'the inline value must stay empty: the volume is in the bodies');
end

% ===================== the two plane bodies ================================

function testEachPlaneBodyDescribesOnePlaneAndNotTheStack(testCase)
% THE ARITHMETIC THE SIGNATURE TURNS ON: data_dim is [200 200 36 2] and sums to
% 438, while `coordinates` has 436 values -- so the length-2 dimension has NO
% coordinates, which is the writer saying in the data that it is not an axis.
% Two bodies of three dimensions each, never one body with a fourth of length 2.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
planes = planeBodies(out);
verifyEqual(testCase, numel(planes), 2);
for k = 1:numel(planes)
    ax = did2.unittest.helpers.axesOf(planes{k});
    verifyEqual(testCase, numel(ax), 3, ...
        'three dimensions per plane -- the trailing 2 is a plane count, not a dimension');
    verifyEqual(testCase, [ax.n], [200 200 36]);
end
end

function testTheLagAxisCarriesItsValuesRatherThanASpacing(testCase)
% THE COORDINATE CARRY. The lag covariate is a `quantity` of the stored
% doubles. NOT A STYLISTIC CHOICE: 6 of the 36 stored lags differ at the ulp
% from -0.1 + k*0.01. UPDATED 2026-10-22: the two spatial axes' coordinates
% ARE 1..200, which only repeats their positions, so they are bare
% dimensions with no covariate (Jess Haley 2026-10-22 [covariate rules
% named] 6.2a, and "yes" to 1..n; origin 1 + spacing 1 until then).
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
ax = planeBodies(out); ax = did2.unittest.helpers.axesOf(ax{1});
verifyEqual(testCase, [ax.nCov], [0 0 1], 'only the lag has a covariate');
verifyEqual(testCase, ax(3).cov.numeric(:), realLagVector());
end

function testTheAxesAreRowsColumnsAndDelay(testCase)
% INVERTED 2026-11-03 ([term picks batch 1] (3), Decided by Jess Haley; was
% testTheLagAxisIsNamedAndTheTwoSpatialAxesAreNotGuessed, `axis_1`, `axis_2`,
% `lag`). The writer's code fills the M x M x T block from
% vlt.neuro.reverse_correlation.hartley.hartley_image, `[l,m] =
% meshgrid(0:M-1,0:M-1)`, kx on l (dimension 2, columns), ky on m (dimension 1,
% rows): dimension 1 is Y-Coordinate, dimension 2 X-Coordinate. The time
% dimension is AFO:AFR_0001625 "delay" (batch 2, Jess Haley, 2026-11-03).
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
ax = planeBodies(out); ax = did2.unittest.helpers.axesOf(ax{1});
names = arrayfun(@(a) char(a.term.name), ax, 'UniformOutput', false);
verifyEqual(testCase, names(3), {'delay'});
verifyEqual(testCase, char(ax(3).term.node), 'AFO:AFR_0001625');
verifyEqual(testCase, names(1:2), {did2.convert.axisTerm('y').name, ...
    did2.convert.axisTerm('x').name});
% the spatial dimensions are bare (1..200 only repeated their positions); the
% delay's covariate names the same term as its dimension
verifyEqual(testCase, char(ax(3).cov.variable.name), 'delay');
verifyEqual(testCase, [ax(1:2).nCov], [0 0]);
end

function testRowsTakeYCoordsAndColumnsTakeXCoords(testCase)
% The coordinate vectors follow the names: a document whose X_coords and
% Y_coords differ puts Y_coords on dimension 1 and X_coords on dimension 2.
v1 = hartleyCalcV1();
v1.hartley_reverse_correlation.reconstruction_properties.X_coords = (2:201)';
v1.ngrid.coordinates = [realLagVector(); (2:201)'; (1:200)'];
out = did2.convert.migrators_j.hartley_calc(v1);
ax = planeBodies(out); ax = did2.unittest.helpers.axesOf(ax{1});
verifyEqual(testCase, [ax.nCov], [0 1 1], 'Y is 1..200 (bare); X carries 2..201');
verifyEqual(testCase, ax(2).cov.numeric(:), (2:201)');
end

function testBothPlanesNameTheSourceFileAndSayWhichPlaneTheyAre(testCase)
% ONE FILE, TWO BODIES, SAID OUT LOUD. The v1 document attaches a single
% `hartley_results.ngrid` holding cat(4, sta, p_val), and `data_body` has no
% byte-range field to split it with, so both bodies declare it. The name is
% carried VERBATIM (universalRenames skips the structural keys).
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
planes = planeBodies(out);
for k = 1:numel(planes)
    verifyEqual(testCase, did2.document.blockOf(planes{k}, 'data_body').(did2.schema.renamedField('data_body', 'filename')), 'hartley_results.ngrid');
    verifyEqual(testCase, cellstr(planes{k}.files.file_list), {'hartley_results.ngrid'});
    verifyTrue(testCase, contains(did2.unittest.helpers.notesOf(did2.document.blockOf(planes{k}, 'data_body')), ...
        sprintf('plane %d of 2', k)));
    % Without `datum_order` a 200x200x36 volume cannot be reassembled from the
    % bytes. 'F' is a property of MATLAB (`fwrite` linearises column-major).
    % `byte_order` is deliberately NOT set: the document records the
    % producing machine and not its endianness.
    where = did2.schema.cache.shared().datumOrderBlock();
    if isempty(where); where = 'sampled_body'; end
    verifyEqual(testCase, did2.document.blockOf(planes{k}, where).datum_order, 'F');
    verifyFalse(testCase, isfield(did2.document.blockOf(planes{k}, where), 'byte_order') ...
        && ~isempty(did2.document.blockOf(planes{k}, where).byte_order));
end
end

function testEachPlaneListsItsUnstatedByteOrderAsAGap(testCase)
% [an unstated byte order is a gap] (Decided by Jess Haley, 2026-12-28,
% did-schema did_v2_go_forward_class_audit.md): the planes are float64 (a
% multi-byte type) and v1 does not state their byte order, so each plane
% leaves `byte_order` out (above) AND the run's migration report lists it as
% a gap of that plane, with a reason; rule `byte_order_multibyte` accepts the
% listed gap for both statements, and each plane is counted once per owner
% check (kind 'byte_order', outcome 'gap_listed').
% UNVERIFIED: written without MATLAB.
did2.convert.migrationReport('begin');
testCase.addTeardown(@() did2.convert.migrationReport('end'));
did2.convert.reportNote('reset');
testCase.addTeardown(@() did2.convert.reportNote('reset'));
out = hartleyOut();
leaves = allOf(out, 'receptive_field_calculation');
planes = planeBodies(out);
assertEqual(testCase, numel(planes), 2);
for k = 1:numel(planes)
    fields = did2.schema.reportedGaps(planes{k});
    verifyTrue(testCase, any(strcmp(fields, 'byte_order') ...
        | strcmp(fields, 'sampled_body.byte_order')), ...
        sprintf('plane %d: byte_order is not listed as a gap (listed: %s)', k, strjoin(fields, ', ')));
    g = did2.convert.migrationReport('gaps', char(did2.document.idOf(planes{k})));
    hit = g(contains({g.field}, 'byte_order'));
    verifyNumElements(testCase, hit, 1);
    if ~isempty(hit)
        verifyNotEmpty(testCase, strtrim(hit(1).reason), 'the gap gives a reason');
    end
end
% the pair check, as the migrator ran it, passes for both statements
for k = 1:numel(leaves)
    r = did2.build.checkByteOrderMultibyte(leaves{k}, planes);
    verifyEqual(testCase, r.bodies_inspected, 1, 'one plane per statement');
    verifyEqual(testCase, r.gap_listed, 1);
end
n = did2.convert.reportNote('collect');
assertTrue(testCase, isfield(n, 'byte_order'), 'the planes checked are counted');
c = did2.convert.byteOrderCounts(n.byte_order);
verifyEqual(testCase, c.bodies_checked, 2, 'the denominator: one plane per statement');
verifyEqual(testCase, c.gap_listed, 2);
verifyEqual(testCase, c.stated + c.single_byte_none + c.single_byte_stated + ...
    c.not_checked + c.no_detail + c.unread, 0);
end

function testEveryBodyIsBoundToTheCalculationByItsOwnerEdge(testCase)
% `owner_id` is the ONE required edge on a body (`statement` before #88), and
% it is what makes the volume findable from the subject side.
% Two planes (one per statement), the hartley numbers and the spike times.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
leaves = allOf(out, 'receptive_field_calculation');
bodies = allOf(out, 'sampled_body');
verifyEqual(testCase, numel(bodies), 4);
owners = cellfun(@(b) depValueOf(b, 'owner_id'), bodies, 'UniformOutput', false);
verifyEqual(testCase, sum(strcmp(owners, did2.document.idOf(leaves{1}))), 3, ...
    'plane 1, the numbers and the spike times are the spike-triggered average''s');
verifyEqual(testCase, sum(strcmp(owners, did2.document.idOf(leaves{2}))), 1, ...
    'plane 2 is the null cumulative probability''s');
end

% ===================== the hartley numbers ===================================

function testTheHartleyNumbersAreDataOneRowPerFrame(testCase)
% [hartley numbers stored, copies not] (Decided by Jess Haley, 2026-11-03): S,
% KXV, KYV, ORDER are data, one row per frame (dimension EMPTY:0000260
% "frame"), not method parameters. Their four variables are the nodes of
% [hartley column terms] (Decided by Jess Haley, 2026-11-19).
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
nb = numbersBody(out);
assertNotEmpty(testCase, nb);
verifyEqual(testCase, depValueOf(nb, 'owner_id'), 'hc_1');
dims = did2.document.blockOf(nb, 'data').dimensions;
if iscell(dims); dims = [dims{:}]; end
verifyEqual(testCase, numel(dims), 1);
verifyEqual(testCase, char(dims.term.node), 'EMPTY:0000260');
verifyEqual(testCase, dims.n, 3360);
covs = did2.document.blockOf(nb, 'data').covariates;
if iscell(covs); covs = [covs{:}]; end
verifyEqual(testCase, arrayfun(@(c) char(c.variable.node), covs, 'UniformOutput', false), ...
    {'EMPTY:0000449', 'EMPTY:0000450', 'EMPTY:0000451', 'NCIT:C25390'});
v1 = hartleyCalcV1();
verifyEqual(testCase, covs(2).numeric(:), v1.hartley_reverse_correlation.hartley_numbers.KXV);
names = paramNames(staLeaf(out));
verifyFalse(testCase, any(contains(names, 'hartley numbers')), strjoin(names, ', '));
end

function testTheRoundTripReadsTheHartleyColumnsByNodeAndOldLabels(testCase)
% [hartley column terms] (Jess Haley, 2026-11-19): the round trip reads each
% covariate by its variable's node; a body migrated before the terms were
% decided names them by plain label ('hartley S', no node), and reads back the
% same. Each rebuilds the four v1 columns exactly.
v1 = hartleyCalcV1();
out = did2.convert.migrators_j.hartley_calc(v1);
[rebuilt, spec] = did2.convert.roundtrip.hartley_calc(out);
verifyHartleyNumbers(testCase, rebuilt, v1, 'nodes');
OLD = {'hartley S', 'hartley KXV', 'hartley KYV', 'hartley ORDER'};
labelled = out;
for k = 1:numel(out)
    if strcmp(did2.unittest.helpers.classKey(out{k}), 'sampled_body') ...
            && isequal(did2.document.idOf(out{k}), did2.document.idOf(numbersBody(out)))
        covs = did2.document.blockOf(labelled{k}, 'data').covariates;
        wasCell = iscell(covs);
        if wasCell; covs = [covs{:}]; end
        for c = 1:numel(covs)
            covs(c).variable = struct('node', '', 'name', OLD{c});
        end
        if wasCell; covs = num2cell(covs); end
        labelled{k} = did2.unittest.helpers.withField(labelled{k}, 'data', 'covariates', covs);   % either layout
    end
end
[rebuiltOld, specOld] = did2.convert.roundtrip.hartley_calc(labelled);
verifyHartleyNumbers(testCase, rebuiltOld, v1, 'old labels');
verifyEqual(testCase, specOld.unplaced, spec.unplaced, ...
    'the old plain labels are read as the nodes are');
end

function verifyHartleyNumbers(testCase, rebuilt, v1, label)
want = v1.hartley_reverse_correlation.hartley_numbers;
got = rebuilt.hartley_reverse_correlation.hartley_numbers;
for f = {'S', 'KXV', 'KYV', 'ORDER'}
    verifyTrue(testCase, isfield(got, f{1}), sprintf('%s: %s not rebuilt', label, f{1}));
    if isfield(got, f{1})
        verifyEqual(testCase, double(got.(f{1})(:)), double(want.(f{1})(:)), ...
            sprintf('%s: %s', label, f{1}));
    end
end
end

function testRaggedHartleyNumbersAreCarriedAsV1(testCase)
% one row per frame or nothing: columns of different lengths carry the
% document whole as v1
v1 = hartleyCalcV1();
v1.hartley_reverse_correlation.hartley_numbers.ORDER = (1:10)';
verifyCarriedAsV1(testCase, v1, 'hartley_numbers.ORDER');
end

% ===================== the spike-time input body ===========================

function testSpiketimesBecomeAnInputBodyOfTheCalculation(testCase)
% THE SIGNATURE DIVERGES FROM FINDING F6 DELIBERATELY: the spike times are
% CALCULATION INPUT, windowed to one presentation. On #88 a data_body declares
% no lineage edge; the neuron is the leaf's own entity.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
sb = spikeBody(out);
assertNotEmpty(testCase, sb);
verifyEqual(testCase, depValueOf(sb, 'owner_id'), 'hc_1');
ax = did2.unittest.helpers.axesOf(sb);
verifyEqual(testCase, numel(ax), 1);
verifyEqual(testCase, char(ax.term.name), 'time');
verifyEqual(testCase, char(ax.cov.variable.name), 'time');
verifyTrue(testCase, ~isfield(ax.cov, 'origin') || isempty(ax.cov.origin));
verifyEqual(testCase, ax.n, 5);
verifyEqual(testCase, ax.cov.numeric(:), [0.106; 0.31; 0.55; 0.9; 1.4]);
% FINDING, 2026-10-21, NOT FIXED HERE: the spike train has no bytes -- the
% times ARE the time covariate's positions -- yet did2.build.sampledBody declares its
% default file series member `body_data_0` on every body (bodyFiles.m), so
% this body names a file nothing will ever hold. Pinned as it is, so a change
% either way is seen; whether a keys-only body should declare no file is a
% team question. What must hold now: it carries none of the v1 attachment.
fl = {};
if isfield(sb, 'files') && isfield(sb.files, 'file_list')
    fl = cellstr(sb.files.file_list);
end
verifyFalse(testCase, any(strcmp(fl, 'hartley_results.ngrid')), ...
    'the spike body must not claim the plane file');
verifyTrue(testCase, all(startsWith(fl, 'body_data_')), strjoin(fl, ', '));
end

function testNoSpiketimesMeansNoInputBodyRatherThanAnEmptyOne(testCase)
% An empty body is a husk. The block is genuinely per-document (194 distinct
% lengths across the 210), so absence is a real state and not a fixture artefact.
v1 = hartleyCalcV1();
v1.hartley_reverse_correlation.spiketimes = [];
out = did2.convert.migrators_j.hartley_calc(v1);
verifyEqual(testCase, numel(allOf(out, 'sampled_body')), 3, ...
    'the two planes and the numbers remain; the input body does not appear empty');
end

% ===================== what is dropped, and what is parked =================

function testTheDerivableAndEmptyFieldsAreDropped(testCase)
% `ngrid.data_size` (8, bytes-per-element -- restates the dtype) and
% `reverse_correlation.dimension_labels` ('' in 210 of 210) are the two the
% signature names droppable. Nothing else from those blocks survives as a
% v1-named block on any emitted body.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
for k = 1:numel(out)
    verifyFalse(testCase, isfield(out{k}, 'ngrid'));
    verifyFalse(testCase, isfield(out{k}, 'reverse_correlation'));
    verifyFalse(testCase, isfield(out{k}, 'hartley_reverse_correlation'));
    if ~isempty(did2.document.blockOf(out{k}, 'sampled_body'))
        verifyFalse(testCase, isfield(did2.document.blockOf(out{k}, 'sampled_body'), 'data_size'));
    end
end
end

function testTheImpliedMethodIsPlacedAndTheDocumentFolds(testCase)
% [hartley method implied] (Jess Haley, 2026-10-25): reverse_correlation.method
% 'Hartley' is implied (by the method term ndi.calc.vis.hartley until
% [data analysis is the general method], 2026-10-30; by the
% receptive_field_calculation hartley_calc writes since), so the writer's
% own shape (all 210 of 20211116) folds, with neither a carry nor a drop.
v1 = writerHartleyCalcV1();
did2.convert.reportNote('reset');
out = did2.convert.migrators_j.hartley_calc(v1);
notes = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
verifyGreaterThan(testCase, numel(out), 1, 'the document folded');
verifyFalse(testCase, isfield(notes, 'carried_as_v1'), 'an implied method carries nothing');
verifyFalse(testCase, isfield(notes, 'field_dropped'), 'an implied method drops nothing');
end

function testAnotherMethodCarriesTheDocumentAsV1(testCase)
% A method the term does NOT imply is unplaced: the document is carried whole
% as v1 ([partly placed is carried as v1], Jess Haley, 2026-10-25), with one
% `carried_as_v1` note naming the field.
v1 = writerHartleyCalcV1();
v1.reverse_correlation.method = 'Gabor';
did2.convert.reportNote('reset');
out = did2.convert.migrators_j.hartley_calc(v1);
notes = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
verifyEqual(testCase, numel(out), 1, 'one document: the v1 source');
verifyTrue(testCase, isequaln(out{1}, v1), 'returned unchanged');
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry was not noted');
verifyTrue(testCase, contains(notes.carried_as_v1.distinct_details{1}, ...
    'reverse_correlation.method'));
end

function testTheFrameTimesAreStillCARRIEDRatherThanDropped(testCase)
% `frame_times` is carried in the method parameters, `stimulus sequence.frame
% times`. [hartley numbers stored, copies not] (2026-11-03) says the frame
% times are not stored and the round trip rebuilds them from the presentation;
% the corpora hold no document to rebuild them from (the presentation's timing
% is in presentation_time.bin), so that part is not built: they stay here.
% `T`, an exact copy of the delay axis, is not written (batch 2, 2026-11-03);
% the other settings still land here.
%
% THIS TEST IS ALSO THE CAMELCASE FALLBACK'S ONLY WITNESS: universalRenames
% snake_cases `frameTimes` to `frame_times`, and both spellings are read.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
leaf = staLeaf(out);
names = paramNames(leaf);
verifyFalse(testCase, any(strcmp(names, 'T')), strjoin(names, ', '));
% [term picks batch 3] (Jess Haley, 2026-11-09): X_sample and Y_sample are
% NCIT:C69201 Horizontal Pixel Spacing and NCIT:C69210 Vertical Pixel Spacing
verifyTrue(testCase, any(strcmp(names, 'Horizontal Pixel Spacing')), strjoin(names, ', '));
verifyTrue(testCase, any(strcmp(names, 'Vertical Pixel Spacing')), strjoin(names, ', '));
verifyFalse(testCase, any(strcmp(names, 'X sample')) || any(strcmp(names, 'Y sample')), ...
    strjoin(names, ', '));
% [hartley frame times are onset times] (Jess Haley, 2026-11-19): the frame
% times' variable is EMPTY:0000368 "onset time"; INVERTED from the label
% 'stimulus sequence.frame times' (testTheFrameTimesAreOnsetTimes)
verifyEqual(testCase, numel(jsondecode(paramText(leaf, 'onset time'))), 3360);

v1 = hartleyCalcV1();
ft = v1.hartley_reverse_correlation.frame_times;
v1.hartley_reverse_correlation = rmfield(v1.hartley_reverse_correlation, 'frame_times');
v1.hartley_reverse_correlation.frameTimes = ft;
out2 = did2.convert.migrators_j.hartley_calc(v1);
leaf2 = staLeaf(out2);
verifyEqual(testCase, numel(jsondecode(paramText(leaf2, 'onset time'))), 3360, ...
    'the camelCase spelling must be read too');
end

function testTheFrameTimesAreOnsetTimes(testCase)
% Decided by Jess Haley, 2026-11-19 [hartley frame times are onset times]
% (did-schema did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486): the
% frame-times parameter's variable is the registered EMPTY:0000368 "onset
% time"; its value form and values are unchanged; the round trip puts it back
% under `stimulus_sequence` (did2.convert.hartleyParameterNames), as it does
% X_sample and Y_sample. Both statements (the two planes) carry it.
v1 = hartleyCalcV1();
out = did2.convert.migrators_j.hartley_calc(v1);
leaves = allOf(out, 'receptive_field_calculation');
verifyNumElements(testCase, leaves, 2);
for k = 1:numel(leaves)
    e = paramEntry(leaves{k}, 'EMPTY:0000368');
    verifyNotEmpty(testCase, e, 'the onset-time parameter, by its node');
    if isempty(e); continue; end
    verifyEqual(testCase, char(e.variable.name), 'onset time');
    got = jsondecode(char(e.text));
    verifyEqual(testCase, double(got(:)), ...
        double(v1.hartley_reverse_correlation.frame_times(:)), 'the values, unchanged');
    verifyFalse(testCase, any(strcmp(paramNames(leaves{k}), 'stimulus sequence.frame times')), ...
        'the old label is not written beside it');
end
[rebuilt, spec] = did2.convert.roundtrip.hartley_calc(out);
verifyEqual(testCase, double(rebuilt.hartley_reverse_correlation.frameTimes(:)), ...
    double(v1.hartley_reverse_correlation.frame_times(:)), 'rebuilt under the stimulus sequence');
verifyFalse(testCase, isfield(rebuilt.hartley_calc, 'input_parameters') ...
    && isfield(rebuilt.hartley_calc.input_parameters, 'onset_time'), ...
    'not rebuilt as a calculator setting of its own');
verifyFalse(testCase, any(contains(spec.unplaced, 'onset time')), strjoin(spec.unplaced, '; '));
end

function testTheOnsetTimeEntryIsBuiltWithItsTermAndIsUnchanged(testCase)
% [hartley frame times are onset times]: the migrator names the frame times'
% variable EMPTY:0000368 "onset time" BEFORE did2.build.parameter (the NAMEFN
% of jParameterList), where it used to build the entry with the label
% 'stimulus sequence.frame times' and relabel it after. (1) SAME OUTPUT: the
% entry built with the term equals the entry built with the label and
% relabelled, and the migrated leaf holds that entry's variable and text.
% (2) NO UNREGISTERED TERM: with did2.build.unregisteredTerms collecting, the
% migration records no row for the old label; CONTROL: the collector is live
% (an unregistered label built in the same window is recorded).
v1 = hartleyCalcV1();
ft = v1.hartley_reverse_correlation.frame_times;
txt = char(jsonencode(ft));
onset = did2.convert.registeredTerm('EMPTY:0000368', 'onset time');
built = did2.build.parameter(onset, 'Text', txt);
relabelled = did2.build.parameter( ...
    did2.convert.registeredTerm('', 'stimulus sequence.frame times'), 'Text', txt);
relabelled.variable = onset;
verifyEqual(testCase, built, relabelled, ...
    'building with the term gives the entry the relabel gave');

did2.build.unregisteredTerms('-reset');
prevCollect = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevCollect));
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
out = did2.convert.migrators_j.hartley_calc(v1);
rows = did2.build.unregisteredTerms();
did2.build.parameter('zz control label not in the registry', 'Text', 'x');
control = did2.build.unregisteredTerms();
verifyTrue(testCase, any(strcmp({control.name}, 'zz control label not in the registry')), ...
    'CONTROL: the collector records an unregistered label built in this window');
names = {};
if ~isempty(rows); names = {rows.name}; end
verifyFalse(testCase, any(strcmp(names, 'stimulus sequence.frame times')), ...
    'the old label is never built');
verifyFalse(testCase, any(strcmp(names, 'onset time')), ...
    'the onset-time term is registered');

leaves = allOf(out, 'receptive_field_calculation');
verifyNumElements(testCase, leaves, 2);
for k = 1:numel(leaves)
    e = paramEntry(leaves{k}, 'EMPTY:0000368');
    verifyNotEmpty(testCase, e, 'the onset-time parameter, by its node');
    if isempty(e); continue; end
    verifyEqual(testCase, jsonencode(e.variable), jsonencode(built.variable), 'the variable');
    verifyEqual(testCase, char(e.text), char(built.text), 'the text, unchanged');
end
end

function testTheRoundTripReadsTheFrameTimesInBothSpellings(testCase)
% [hartley frame times are onset times]: a calculation migrated before the
% decision names the parameter by the label 'stimulus sequence.frame times'
% (no node); the round trip reads it back the same. CONTROL: a parameter with
% another name is not read as the frame times.
v1 = hartleyCalcV1();
out = did2.convert.migrators_j.hartley_calc(v1);
[rebuilt, spec] = did2.convert.roundtrip.hartley_calc(out);
old = withFrameTimesVariable(out, struct('node', '', 'name', 'stimulus sequence.frame times'));
[rebuiltOld, specOld] = did2.convert.roundtrip.hartley_calc(old);
verifyEqual(testCase, rebuiltOld.hartley_reverse_correlation.frameTimes, ...
    rebuilt.hartley_reverse_correlation.frameTimes, 'the old label reads back the same');
verifyEqual(testCase, specOld.unplaced, spec.unplaced);
other = withFrameTimesVariable(out, struct('node', '', 'name', 'stimulus sequence.offset time'));
rebuiltOther = did2.convert.roundtrip.hartley_calc(other);
verifyFalse(testCase, isfield(rebuiltOther, 'hartley_reverse_correlation') ...
    && isfield(rebuiltOther.hartley_reverse_correlation, 'frameTimes'), ...
    'another parameter is not read as the frame times');
end

function out = withFrameTimesVariable(out, variable)
% OUT with the onset-time parameter's variable replaced by VARIABLE on every
% receptive_field_calculation
for k = 1:numel(out)
    if ~strcmp(did2.unittest.helpers.classKey(out{k}), 'receptive_field_calculation')
        continue;
    end
    p = did2.document.blockOf(out{k}, 'interaction').method.parameters;
    wasCell = iscell(p);
    if wasCell; p = [p{:}]; end
    for j = 1:numel(p)
        if isstruct(p(j).variable) && strcmp(char(p(j).variable.node), 'EMPTY:0000368')
            p(j).variable = variable;
        end
    end
    if wasCell; p = num2cell(p); end
    if isfield(out{k}, 'interaction')
        out{k}.interaction.method.parameters = p;
    else
        out{k}.method.parameters = p;   % a flat document (did-schema #414)
    end
end
end

function b = withVariableNode(b, node)
% B with its statement variable's node set to NODE, in either layout: the
% `statement` block (nested), or the top-level `variable` (flat, did-schema #414)
if isfield(b, 'statement')
    b.statement.variable.node = node;
else
    b.variable.node = node;
end
end

function e = paramEntry(leaf, node)
% the method parameter whose variable has NODE, or []
e = [];
p = did2.document.blockOf(leaf, 'interaction').method.parameters;
if iscell(p); p = [p{:}]; end
for k = 1:numel(p)
    if isstruct(p(k).variable) && strcmp(char(p(k).variable.node), node)
        e = p(k);
        return;
    end
end
end

function testATDifferentFromTheDelayAxisIsKept(testCase)
% only an exact copy is left unwritten
v1 = hartleyCalcV1();
v1.hartley_calc.input_parameters.T(1) = -0.2;
leaf = staLeaf(did2.convert.migrators_j.hartley_calc(v1));
verifyTrue(testCase, any(strcmp(paramNames(leaf), 'T')));
end

function testStimulusPropertiesAreDroppedWhenTheReferentHoldsThem(testCase)
% Dropped, and the only reason it is lossless is that the referenced
% `stimulus_presentation` holds the same spec and survives migration. The
% VALUE comparison is did2.validate.sourceCensus's half.
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
leaf = staLeaf(out);
names = paramNames(leaf);
verifyFalse(testCase, any(startsWith(names, 'stimulus properties')), strjoin(names, ', '));
end

% ===================== the guards ==========================================

function testADroppedSpecWithNoReferentIsCarriedAsV1(testCase)
% INVERTED 2026-10-26 (was testADroppedSpecWithNoReferentIsREFUSED, which
% asserted a quarantine). Without the edge there is nothing holding the spec,
% so leaving the block unwritten would delete the only copy: the document is
% carried whole as v1 ([hartley leftovers checked], Jess Haley, 2026-10-26).
v1 = hartleyCalcV1();
v1.depends_on = struct('name', {'element_id'}, 'value', {'elem_7'});
verifyCarriedAsV1(testCase, v1, 'no stimulus_presentation_id');
end

function testAnUnknownStimulusPropertyKeyIsCarriedAsV1(testCase)
% INVERTED 2026-10-26 (was testAnUnknownStimulusPropertyKeyIsREFUSED). A key
% outside the eight the presentation's generator spec is known to supply has
% never been shown redundant, so the document is carried whole as v1. Tested
% in BOTH directions: a guard that fires on everything passes the same tests a
% correct one does.
v1 = hartleyCalcV1();
v1.hartley_reverse_correlation.stimulus_properties.gamma = 2.2;
verifyCarriedAsV1(testCase, v1, 'gamma');
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
verifyEqual(testCase, numel(allOf(out, 'receptive_field_calculation')), 2, ...
    'the same document without the extra key folds');
end

function testAStimulusPropertyValueThatDiffersIsCarriedAsV1(testCase)
% [hartley leftovers checked] (Jess Haley, 2026-10-26): the VALUES are
% compared, not only the keys. `K_max` -> `K_absmax` is a pair whose names
% differ across the join, so this also pins that the key map is applied.
v1 = hartleyCalcV1();
v1.hartley_reverse_correlation.stimulus_properties.K_max = 99;
verifyCarriedAsV1(testCase, v1, 'K_max differ');
end

function testAPresentationNotInTheBatchIsCarriedAsV1(testCase)
% A presentation that is not in hand was not compared: not a pass.
did2.convert.stimulusPresentationSpecs('reset');
verifyCarriedAsV1(testCase, hartleyCalcV1(), 'not in the batch');
end

function testATransposedVectorStillCompareEqual(testCase)
% `rect` and the colour triples compare by value whatever their orientation
% (did2.validate.sourceCensus's rule), so a column `rect` is still equal.
v1 = hartleyCalcV1();
v1.hartley_reverse_correlation.stimulus_properties.rect = [-7; -138; 793; 662];
out = did2.convert.migrators_j.hartley_calc(v1);
verifyEqual(testCase, numel(allOf(out, 'receptive_field_calculation')), 2);
end

function testNonEmptyDimensionLabelsAreCarriedAsV1(testCase)
% `dimension_labels` is left unwritten only when empty ('' in 210 of 210).
v1 = hartleyCalcV1();
v1.reverse_correlation.dimension_labels = 'x,y,lag,plane';
verifyCarriedAsV1(testCase, v1, 'dimension_labels');
end

function testTheValueCheckRunsThroughTheDispatcher(testCase)
% v1_to_v2 loads the batch's presentations itself: with the presentation in
% the batch the document folds; alone, it is carried whole as v1.
together = did2.convert.v1_to_v2({hartleyCalcV1(), stimulusPresentationV1()}, ...
    'Validate', false, 'TargetVersion', 'did_v2');
names = cellfun(@(d) d.get('document_class.class_name'), together.migrated, ...
    'UniformOutput', false);
verifyFalse(testCase, any(strcmp(names, 'hartley_calc')), strjoin(names, ', '));
alone = did2.convert.v1_to_v2(hartleyCalcV1(), 'Validate', false, ...
    'TargetVersion', 'did_v2');
verifyEqual(testCase, numel(alone.migrated), 1);
verifyEqual(testCase, char(alone.migrated{1}.get('document_class.class_name')), ...
    'hartley_calc');
verifyTrue(testCase, isfield(alone.summary.migration_notes, 'carried_as_v1'));
end

function testAMissingNgridBlockIsREFUSED(testCase)
% No volume means a receptive_field whose value lives nowhere -- storage_mode
% `body` with no body, which validates clean. The image_stack husk.
v1 = hartleyCalcV1();
v1 = rmfield(v1, 'ngrid');
verifyError(testCase, @() did2.convert.migrators_j.hartley_calc(v1), ...
    'did2:convert:hartleyNgridBlockMissing');
end

function testACoordinateVectorThatAccountsForNoDimensionsIsREFUSED(testCase)
% The signature's arithmetic is re-derived per document rather than hard-coded:
% a trailing run of data_dim must sum to the coordinate count. A document where
% no run does is one whose blocks disagree about the volume, and guessing which
% numbers describe which axis is how an axis gets mislabelled in a document
% that validates.
v1 = hartleyCalcV1();
v1.ngrid.coordinates = (1:99)';
verifyError(testCase, @() did2.convert.migrators_j.hartley_calc(v1), ...
    'did2:convert:hartleyCoordinateCountUnaccounted');
end

function testAReconstructionVectorThatFitsNoDimensionIsREFUSED(testCase)
% `reconstruction_properties` is the un-concatenated form of
% `ngrid.coordinates`. A vector with nowhere to go means the two disagree.
v1 = hartleyCalcV1();
v1.hartley_reverse_correlation.reconstruction_properties.T_coords = (1:7)';
verifyError(testCase, @() did2.convert.migrators_j.hartley_calc(v1), ...
    'did2:convert:hartleyReconstructionCoordsUnplaced');
end

function testASegmentationThatDoesNotReconcileIsREFUSEDByTheHelper(testCase)
% jNgridBody VERIFIES the caller's segmentation against the stored vector
% instead of trusting it: some ordering of the per-axis vectors must
% re-concatenate to `coordinates` EXACTLY. Here the reconstruction coordinates
% have the right LENGTHS and different VALUES -- the near-miss case, which
% length-only checking would wave through and which would carry one axis's
% positions under another axis's name.
v1 = hartleyCalcV1();
v1.hartley_reverse_correlation.reconstruction_properties.X_coords = ...
    (1001:1200)';
verifyError(testCase, @() did2.convert.migrators_j.hartley_calc(v1), ...
    'did2:convert:ngridCoordinatesHaveNoHome');
end

% ===================== the fold VALIDATES ==================================

function testTheFoldedSetVALIDATESThroughTheDispatcher(testCase)
% End to end: the migrator is reached by class name, every emitted body
% validates against the built V_eta schema, and nothing quarantines. This is
% the only assertion here that exercises `RequiredDependencies` (armed by
% default) and `undeclaredField` on the real schema rather than on a fixture's
% idea of it.
%
% 2026-10-26: the referenced presentation is in the batch, as in a real run,
% because the stimulus_properties VALUES are compared against it ([hartley
% leftovers checked]); without it the document is carried as v1. The
% presentation itself passes through, so it is counted apart.
out = did2.convert.v1_to_v2({hartleyCalcV1(), stimulusPresentationV1()}, ...
    'Validate', true, 'TargetVersion', 'did_v2');
hq = out.quarantine(strcmp({out.quarantine.class_name}, 'hartley_calc'));
verifyEmpty(testCase, hq, ...
    sprintf('quarantined: %s', strjoin(arrayfun(@(q) ...
        sprintf('%s|%s', q.class_name, q.identifier), hq, ...
        'UniformOutput', false), '; ')));
names = cellfun(@(d) d.get('document_class.class_name'), out.migrated, ...
    'UniformOutput', false);
verifyEqual(testCase, sum(~strcmp(names, 'stimulus_presentation')), ...
    numel(did2.convert.migrators_j.hartley_calc(hartleyCalcV1())));
end

% ===================== the census half of the stimulus check ===============

function testTheCensusCOMPARESTheSpecAndCountsItsDenominatorFirst(testCase)
% The half a single-document migrator cannot do, done where both documents are
% in hand. THREE STATES, never two: equal / mismatch / unresolved.
rep = did2.validate.sourceCensus({hartleyCalcV1(), stimulusPresentationV1()});
verifyEqual(testCase, rep.rf_source_docs, 1, 'the denominator, stated first');
verifyEqual(testCase, rep.rf_docs_with_properties, 1);
verifyEqual(testCase, rep.rf_checked, 1);
verifyEqual(testCase, rep.rf_equal, 1);
verifyEqual(testCase, rep.rf_mismatch, 0);
verifyEqual(testCase, rep.rf_presentation_unresolved, 0);
end

function testTheCensusREPORTSAMismatchRatherThanHidingIt(testCase)
% Tested in both directions. `K_max` -> `K_absmax` is one of the six pairs whose
% names DIFFER across the join, so this also pins that the key map is applied
% rather than an intersection taken -- an intersection would compare nothing
% and report every document equal.
pres = stimulusPresentationV1();
pres.stimulus_presentation.stimuli.parameters.K_absmax = 99;
rep = did2.validate.sourceCensus({hartleyCalcV1(), pres});
verifyEqual(testCase, rep.rf_checked, 1);
verifyEqual(testCase, rep.rf_mismatch, 1);
verifyEqual(testCase, rep.rf_equal, 0);
verifyEqual(testCase, rep.rf_mismatch_by_key.K_max, 1);
verifyEqual(testCase, rep.rf_mismatch_examples(1).doc_id, 'hc_1');
end

function testAnAbsentPresentationIsUNRESOLVEDAndNeitherAPassNorAFailure(testCase)
% "Nobody looked" is a THIRD STATE. Collapsing it into `equal` is the
% absent-from-the-corpora-means-clean error; collapsing it into `mismatch` is
% the same error running backwards, which is how 10 v1 classes were reported
% FAILED in run 31587869672 because a counter was missing.
rep = did2.validate.sourceCensus({hartleyCalcV1()});
verifyEqual(testCase, rep.rf_source_docs, 1);
verifyEqual(testCase, rep.rf_presentation_unresolved, 1);
verifyEqual(testCase, rep.rf_checked, 0);
verifyEqual(testCase, rep.rf_equal, 0);
verifyEqual(testCase, rep.rf_mismatch, 0);
end

function testTheCensusDenominatorIsStatedEvenWithNoRFDocuments(testCase)
% A corpus with no hartley_calc must report 0 SOURCE DOCUMENTS beside its 0
% mismatches. "No mismatches" and "no documents" are different facts, and a
% report that prints only the second is what silentLoss printed for two days.
rep = did2.validate.sourceCensus({stimulusPresentationV1()});
verifyEqual(testCase, rep.rf_source_docs, 0);
verifyEqual(testCase, rep.rf_checked, 0);
verifyEqual(testCase, rep.rf_mismatch, 0);
end

% ===================== fixtures ============================================

function T = realLagVector()
%REALLAGVECTOR The 36 reverse-correlation lags, VERBATIM from a real document.
%
%   One distinct vector across all 210 documents in corpus 20211116, and it is
%   NOT `-0.1:0.01:0.25`: 6 of the 36 entries differ from that at the ulp, so 0
%   of 210 documents are reproducible from origin + spacing. Typed out rather
%   than generated for exactly that reason -- a generated fixture would make
%   the losslessness test pass for the wrong reason.
T = [ ...
    -0.1 -0.09000000000000001 -0.08 -0.07 -0.060000000000000005 -0.05 ...
    -0.04000000000000001 -0.03 -0.020000000000000004 -0.010000000000000009 ...
    0 0.009999999999999995 ...
    0.01999999999999999 0.03 0.04000000000000001 0.04999999999999999 0.06 0.07 ...
    0.07999999999999999 0.09 0.1 0.10999999999999999 0.12 0.13 ...
    0.14 0.15 0.16 0.16999999999999998 0.18 0.19 ...
    0.2 0.21 0.22 0.23 0.24 0.25]';
end

function v1 = hartleyCalcV1()
%HARTLEYCALCV1 writerHartleyCalcV1 without `reverse_correlation.method`. The
%   writer's own 'Hartley' folds too ([hartley method implied],
%   testTheImpliedMethodIsPlacedAndTheDocumentFolds); this variant keeps the
%   fold's own tests independent of that rule.
v1 = writerHartleyCalcV1();
v1.reverse_correlation.method = '';
end

function v1 = writerHartleyCalcV1()
%WRITERHARTLEYCALCV1 The real 20211116 shape, POST-universalRenames.
%
%   Every block, every field name and every extent is the measured one -- see
%   the file header for the census. `spiketimes` is the one shortened array,
%   because its real length is per-document (194 distinct values across 210).
T = realLagVector();
v1 = struct();
v1.document_class = struct('class_name', 'hartley_calc', 'class_version', '1.0.0', ...
    ... % THE REAL CHAIN, and it is FIVE entries with `base` twice. v1 stores
    ... % superclasses as `definition` paths only; universalRenames derives the
    ... % class name from the basename. Read off a real document:
    ... %   hartley_reverse_correlation, reverse_correlation, base, ngrid, base
    ... % applySuperclassMigrators dedupes, and the `ngrid` entry is the one
    ... % that matters: it is why +v1read/ngridBlock.m has to shadow the
    ... % legacy +migrators/ngrid.m, which rmfield's `coordinates` outright.
    'superclasses', struct( ...
        'class_name', {'hartley_reverse_correlation', 'reverse_correlation', ...
                       'base', 'ngrid', 'base'}, ...
        'class_version', {'1.0.0', '1.0.0', '1.0.0', '1.0.0', '1.0.0'}));
v1.depends_on = struct('name', {'element_id', 'stimulus_presentation_id'}, ...
    'value', {'elem_7', 'pres_3'});
v1.base = struct('id', 'hc_1', 'session_id', 'sess_1', 'name', '', ...
    'datestamp', '2025-09-11T14:12:53.088Z');
% universalRenames rewrites `name`/`version` on the app block to
% `app_name`/`app_version` before any migrator runs; jSoftwareFromApp reads
% both spellings, and the renamed one is what a real run hands over.
v1.app = struct('app_name', 'ndi.calc.vis.hartley_calc', ...
    'app_version', '7b0d5d19c779d9b75f99e21d3eda851ef8b1a8c3', ...
    'url', 'https://github.com/VH-Lab/NDIcalc-vis-matlab', ...
    'os', 'MACA64', 'os_version', '15.6.1', ...
    'interpreter', 'MATLAB', 'interpreter_version', '24.2');
v1.files = struct('file_list', {{'hartley_results.ngrid'}});
v1.hartley_calc = struct('input_parameters', ...
    struct('T', T', 'X_sample', 1, 'Y_sample', 1));
v1.hartley_reverse_correlation = struct();
v1.hartley_reverse_correlation.stimulus_properties = struct( ...
    'M', 200, 'L_max', 20, 'K_max', 20, 'sf_max', 5, 'fps', 10, ...
    'color_high', [255 255 255], 'color_low', [0 0 0], ...
    'rect', [-7 -138 793 662]);
v1.hartley_reverse_correlation.reconstruction_properties = struct( ...
    'T_coords', T, 'X_coords', (1:200)', 'Y_coords', (1:200)');
v1.hartley_reverse_correlation.hartley_numbers = struct( ...
    'S', ones(3360, 1), 'KXV', (1:3360)', 'KYV', (1:3360)', ...
    'ORDER', (1:3360)');
v1.hartley_reverse_correlation.spiketimes = [0.106; 0.31; 0.55; 0.9; 1.4];
% `frameTimes` is a BLOCK-LEVEL field, so universalRenames snake_cases it.
v1.hartley_reverse_correlation.frame_times = (1:3360)' * 0.1;
% THE COORDINATE ORDER IS THE WRITER'S AND IS NOT data_dim ORDER: [T; X; Y]
% against a data_dim of [200 200 36 2]. 436 values, 438 dims -- the length-2
% dimension has none.
v1.ngrid = struct('data_size', 8, 'data_type', 'double', ...
    'data_dim', [200 200 36 2], ...
    'coordinates', [T; (1:200)'; (1:200)']);
v1.reverse_correlation = struct('method', 'Hartley', 'dimension_labels', '');
end

function v1 = stimulusPresentationV1()
%STIMULUSPRESENTATIONV1 The referenced presentation, real 20211116 shape.
%
%   Only the eight generator keys the census compares are asserted here; the
%   rest of the real block (windowShape, distance, contrast, background,
%   backdrop, reps, randState, dispprefs) is carried so the fixture is not a
%   list of exactly what the checker looks at -- a fixture built from the
%   checker cannot catch the checker.
v1 = struct();
v1.document_class = struct('class_name', 'stimulus_presentation', ...
    'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}));
v1.depends_on = struct('name', {'stimulus_element_id'}, 'value', {'stim_1'});
v1.base = struct('id', 'pres_3', 'session_id', 'sess_1', 'name', '', ...
    'datestamp', '2025-09-11T12:48:21.932Z');
v1.epochid = struct('epochid', 't00001');
v1.stimulus_presentation = struct('presentation_order', 1, ...
    'stimuli', struct('parameters', struct( ...
        'rect', [-7 -138 793 662], 'windowShape', 0, 'distance', 30, ...
        'M', 200, 'K_absmax', 20, 'L_absmax', 20, 'sfmax', 5, ...
        'contrast', 1, 'chromhigh', [255 255 255], 'chromlow', [0 0 0], ...
        'background', 0.5, 'backdrop', 0.5, 'reps', 1, 'fps', 10)));
end

% ===================== the declared planes ================================
%
% [receptive field result declared] (Decided by Jess Haley, 2026-12-16,
% did-schema docs/plans/did_v2_go_forward_class_audit.md; did-schema#591):
% receptive_field_calculation declares its two result planes and their axes
% (rule `receptive_field_planes`, did2.build.checkReceptiveFieldPlanes). What
% this fold writes passes it; a plane or an axis other than the declared ones
% is refused.

function testTheHartleyPlanesPassTheDeclaration(testCase)
out = hartleyOut();
leaves = ofClass(out, 'receptive_field_calculation');
verifyNumElements(testCase, leaves, 2);
for k = 1:numel(leaves)
    did2.build.checkReceptiveFieldPlanes(leaves{k});
    did2.build.checkReceptiveFieldPlanes(leaves{k}, out);
end
end

function testAnotherVariableIsRefused(testCase)
out = hartleyOut();
leaves = ofClass(out, 'receptive_field_calculation');
bad = leaves{1};
bad.variable = struct('node', 'NCIT:C25390', 'name', 'Index');
verifyError(testCase, @() did2.build.checkReceptiveFieldPlanes(bad), 'did2:build:ruleViolated');
end

function testAnInlineValueIsRefused(testCase)
out = hartleyOut();
leaves = ofClass(out, 'receptive_field_calculation');
bad = leaves{1};
for f = {'external', 'data_body'}
    if isfield(bad, f{1})
        bad.(f{1}) = false;
    end
end
verifyError(testCase, @() did2.build.checkReceptiveFieldPlanes(bad), 'did2:build:ruleViolated');
end

function testSwappedAxesAreRefused(testCase)
out = hartleyOut();
leaves = ofClass(out, 'receptive_field_calculation');
sid = char(did2.document.idOf(leaves{1}));
for k = 1:numel(out)
    b = rfStruct(out{k});
    if strcmp(char(b.document_class.class_name), 'sampled_body') && ownedBy(b, sid) ...
            && isfield(b, 'dimensions') && numel(b.dimensions) == 3
        d = b.dimensions;
        if iscell(d); d = [d{:}]; end
        d([1 2]) = d([2 1]);
        b.dimensions = d;
        out{k} = b;
    end
end
verifyError(testCase, @() did2.build.checkReceptiveFieldPlanes(leaves{1}, out), ...
    'did2:build:ruleViolated');
end

function testAMissingPlaneBodyIsRefused(testCase)
out = hartleyOut();
leaves = ofClass(out, 'receptive_field_calculation');
sid = char(did2.document.idOf(leaves{1}));
keep = true(1, numel(out));
for k = 1:numel(out)
    b = rfStruct(out{k});
    if strcmp(char(b.document_class.class_name), 'sampled_body') && ownedBy(b, sid) ...
            && isfield(b, 'dimensions') && numel(b.dimensions) == 3
        keep(k) = false;
    end
end
verifyError(testCase, @() did2.build.checkReceptiveFieldPlanes(leaves{1}, out(keep)), ...
    'did2:build:ruleViolated');
end


function out = hartleyOut()
out = did2.convert.migrators_j.hartley_calc(hartleyCalcV1());
for k = 1:numel(out)
    out{k} = rfStruct(out{k});
end
end

function c = ofClass(out, cls)
c = {};
for k = 1:numel(out)
    s = rfStruct(out{k});
    if strcmp(char(s.document_class.class_name), cls)
        c{end+1} = s; %#ok<AGROW>
    end
end
end

function tf = ownedBy(b, sid)
tf = false;
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
deps = b.depends_on;
if ~iscell(deps); deps = num2cell(deps); end
for k = 1:numel(deps)
    d = deps{k};
    if strcmp(char(d.name), 'owner_id')
        v = '';
        if isfield(d, 'document_id'); v = char(d.document_id); elseif isfield(d, 'value'); v = char(d.value); end
        tf = tf || strcmp(v, sid);
    end
end
end

function s = rfStruct(d)
if isa(d, 'did2.document')
    s = d.documentProperties;
else
    s = d;
end
end

% ===================== small readers =======================================

function verifyCarriedAsV1(testCase, v1, detailPart)
%VERIFYCARRIEDASV1 The migrator returns the v1 body unchanged, with one
%   `carried_as_v1` note whose detail names DETAILPART.
did2.convert.reportNote('reset');
out = did2.convert.migrators_j.hartley_calc(v1);
notes = did2.convert.reportNote('collect');
did2.convert.reportNote('reset');
verifyEqual(testCase, numel(out), 1, 'one document: the v1 source');
verifyTrue(testCase, isequaln(out{1}, v1), 'returned unchanged');
assertTrue(testCase, isfield(notes, 'carried_as_v1'), 'the carry was not noted');
verifyTrue(testCase, contains(notes.carried_as_v1.distinct_details{1}, detailPart), ...
    notes.carried_as_v1.distinct_details{1});
end

function b = pick(bodies, className)
%PICK The single body of CLASSNAME (its #88 leaf name), erroring rather than
%   returning the first of several -- a silent first-match would hide a
%   duplicate emission.
hits = allOf(bodies, className);
if numel(hits) ~= 1
    error('testMigratorsJHartleyCalc:pick', ...
        'expected exactly 1 `%s` body, found %d', className, numel(hits));
end
b = hits{1};
end

function hits = allOf(bodies, className)
hits = {};
for k = 1:numel(bodies)
    if strcmp(did2.unittest.helpers.classKey(bodies{k}), className)
        hits{end+1} = bodies{k}; %#ok<AGROW>
    end
end
end

function b = staLeaf(bodies)
%STALEAF The spike-triggered-average statement: the receptive_field_calculation
%   with the source id, erroring rather than returning the first of several.
hits = {};
leaves = allOf(bodies, 'receptive_field_calculation');
for k = 1:numel(leaves)
    if strcmp(char(did2.document.blockOf(leaves{k}, 'statement').variable.node), 'wikidata:Q7577165')
        hits{end+1} = leaves{k}; %#ok<AGROW>
    end
end
if numel(hits) ~= 1
    error('testMigratorsJHartleyCalc:pick', ...
        'expected exactly 1 spike-triggered average, found %d', numel(hits));
end
b = hits{1};
end

function out = planeBodies(bodies)
%PLANEBODIES The two plane bodies (three dimensions each), the spike-triggered
%   average's first: each is owned by its own statement.
out = {};
sb = allOf(bodies, 'sampled_body');
for k = 1:numel(sb)
    if numel(did2.unittest.helpers.axesOf(sb{k})) == 3
        out{end+1} = sb{k}; %#ok<AGROW>
    end
end
end

function b = numbersBody(bodies)
%NUMBERSBODY The hartley numbers body: one dimension, EMPTY:0000260 "frame".
b = oneDimBody(bodies, 'frame');
end

function b = spikeBody(bodies)
%SPIKEBODY The input body: one dimension, time.
b = oneDimBody(bodies, 'time');
end

function b = oneDimBody(bodies, dimName)
b = [];
sb = allOf(bodies, 'sampled_body');
for k = 1:numel(sb)
    ax = did2.unittest.helpers.axesOf(sb{k});
    if isscalar(ax) && strcmpi(char(ax.term.name), dimName)
        b = sb{k};
        return;
    end
end
end

function v = edgeId(e)
v = '';
if isfield(e, 'document_id') && ~isempty(e.document_id)
    v = char(e.document_id);
elseif isfield(e, 'value') && ~isempty(e.value)
    v = char(e.value);
end
end

function v = depValueOf(body, name)
v = '';
if ~isfield(body, 'depends_on'); return; end
d = body.depends_on;
for k = 1:numel(d)
    if strcmp(d(k).name, name)
        v = edgeId(d(k));
        return;
    end
end
end

function names = paramNames(leaf)
names = {};
p = did2.document.blockOf(leaf, 'interaction').method.parameters;
for k = 1:numel(p)
    names{end+1} = char(p(k).variable.name); %#ok<AGROW>
end
end

function t = paramText(leaf, varName)
t = '';
p = did2.document.blockOf(leaf, 'interaction').method.parameters;
for k = 1:numel(p)
    if strcmp(char(p(k).variable.name), varName)
        t = char(p(k).text);
        return;
    end
end
error('testMigratorsJHartleyCalc:param', 'no method parameter `%s`; have: %s', ...
    varName, strjoin(paramNames(leaf), ', '));
end
