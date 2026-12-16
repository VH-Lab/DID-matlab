function tests = testStimulusResponseEpochGuard
%TESTSTIMULUSRESPONSEEPOCHGUARD The epoch gate on the stimulus-response fold.
%
%   STATUS: WRITTEN 2026-08-10, NEVER EXECUTED. This container has no MATLAB, so
%   nothing in this file has been run. The quick gate
%   (test-migrators-quick.yml) is the first thing that will have an opinion.
%
%   NEW FILE, deliberately. `testMigratorsJ.m` is owned by another session.
%   `testMigratorsJStimulusResponse.m` and
%   `testMigratorsJStimulusResponseGroundTruth.m` pin the UNGATED fold and now
%   assert the pre-guard behaviour; the inversions they need are listed in the
%   change report rather than applied here, because this file is additive by
%   instruction and those two are not mine to rewrite.
%
%   ---------------------------------------------------------------------
%   WHAT IS UNDER TEST, AND WHY IT IS A DEFECT WORTH A TEST FILE
%   ---------------------------------------------------------------------
%   `stimulus_response.element_epochid` is the RECORDING ELEMENT's epoch, taken
%   from `ts_epoch_timeref.epoch` (tuning_response.m:318) and recoverable from no
%   other document. The signed model
%   (V_eta_stimulus_response_model_plan.md, TEAM-SIGN-OFF [stimulus response],
%   2026-08-08, revision 2) PRESERVES it as a `relative_reference` whose
%   `relative_to` points at an `epoch`. The fold as first built emitted a session
%   anchor instead and wrote no `stimulus_response` block, so the string simply
%   ceased to exist.
%
%   A DROPPED SOURCE FIELD IS SEEN BY NO COUNTER WE HAVE.
%   `did2.validate.silentLoss` counts empty edges, vacuous required fields and
%   fragments; a field that is not there is none of the three. The output is
%   well-formed and complete by its own schema. Nothing subtracts.
%
%   So the fold is gated, in the shape +migrators_j/syncrule_mapping.m already
%   uses for the same wall:
%
%     BRANCH 1  an `epoch_id` edge on the pre-body -> fold, anchored to a
%               relative_reference whose relative_to IS that epoch.
%     BRANCH 2  an epoch string and no epoch document -> DO NOT FOLD. The
%               passthrough keeps the string.
%     BRANCH 3  no epoch string -> fold with the session anchor; nothing to lose.
%
%   Branch 2 is the live branch on every did_v1 document today. BOTH branches are
%   driven here, which is the shape private/jEpochDocId.m documents for exactly
%   this seam -- a gate whose open side is never exercised is a gate nobody can
%   trust when it opens.
%
%   Run with:  results = runtests('did2.unittest.testStimulusResponseEpochGuard');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% RE-ARMED 2026-10-21. These tests were filtered while did-schema #88's
% `calculation` required operating_system_id, which no v1 document records.
% Decided by Jess Haley, 2026-10-21 [calculation-os-optional]: "A calculation's
% `operating_system_id` is optional: required when the operating system is
% known, absent when the source never recorded it." So that reason is gone and
% the tests run unconditionally; a failure here is a migrator gap to report,
% not a reason to filter.
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== harness =========================================

function out = runJ(v1)
out = did2.convert.v1_to_v2({v1}, 'Validate', false, 'TargetVersion', 'did_v2');
end

function d = findClass(testCase, out, className)
d = [];
% relative_time_reference on the time model's schema (did-schema #306, where
% it is retired: [old time classes retire as the new value lands], Jess Haley,
% 2026-12-02): the migration's time_reference read in today's shape
% (helpers.viewResultTimes, through did2.convert.roundtrip.timeReferenceView;
% it fails if a retired class was written), so the anchor's checks run on
% both schemas
if strcmp(className, 'relative_time_reference')
    out = did2.unittest.helpers.viewResultTimes(out);
end
for k = 1:numel(out.migrated)
    if strcmp(char(did2.unittest.helpers.classKey(out.migrated{k})), className)
        d = out.migrated{k};
        return;
    end
end
verifyFail(testCase, sprintf('no %s document was emitted', className));
end

function tf = anyClass(out, className)
tf = false;
for k = 1:numel(out.migrated)
    if strcmp(char(out.migrated{k}.get('document_class.class_name')), className)
        tf = true; return;
    end
end
end

function v = depValue(b, name)
v = '';
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
deps = b.depends_on;
for k = 1:numel(deps)
    if ~isfield(deps(k), 'name') || ~strcmp(char(deps(k).name), name); continue; end
    if isfield(deps(k), 'document_id') && ~isempty(deps(k).document_id)
        v = char(deps(k).document_id);
    elseif isfield(deps(k), 'value') && ~isempty(deps(k).value)
        v = char(deps(k).value);
    end
    return;
end
end

% ===================== fixture (from the WRITER) =======================

function v1 = responseFixture(elementEpochid)
%RESPONSEFIXTURE writerResponseFixture with its `stimulus_control_id` edge
%   PRESENT BUT EMPTY (the template blank), and its `stimulator_epochid` the
%   same string as its element's (rebuilt from it, so not carried: Decided by
%   Jess Haley, 2026-10-27 [response links: epoch rebuilt, control as input];
%   until then a stated stimulator epoch carried the response and this fixture
%   emptied it).
v1 = writerResponseFixture(elementEpochid);
v1.stimulus_response.stimulator_epochid = v1.stimulus_response.element_epochid;
v1.depends_on(strcmp({v1.depends_on.name}, 'stimulus_control_id')).value = '';
end

function v1 = writerResponseFixture(elementEpochid)
%RESPONSEFIXTURE A did_v1 stimulus_response_scalar as tuning_response.m builds it.
%
%   The shape is copied from testMigratorsJStimulusResponse.m's fixture, which
%   documents its own writer lines. TWO things about it are load-bearing here and
%   are restated rather than assumed:
%
%   1. THERE IS NO `epochid` BLOCK. The template's superclasses are base +
%      stimulus_response, nothing else:
%
%        git show origin/main:src/ndi/ndi_common/database_documents/stimulus/stimulus_response_scalar.json
%           "superclasses": [ { ... base.json }, { ... stimulus_response.json } ]
%
%      (V_eta_stimulus_response_model_plan.md's worked example shows an
%      `"epochid": { "epochid": "t00003" }` block on this document. That block
%      does not exist on the real class -- the plan's own prose one page earlier
%      says the epoch strings live on `stimulus_response`, and the migrator
%      header says the superclasses are base + stimulus_response only. The
%      fixture follows the template.)
%
%   2. THE WRITER SETS `element_epochid` UNCONDITIONALLY, at :317-318, in a
%      straight line with no branch. So branch 2 is not an edge case; it is every
%      real document.
v1 = struct();
v1.document_class = struct('class_name', 'stimulus_response_scalar', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'stimulus_response', 'class_version', '1.0.0')]);
v1.depends_on = struct( ...
    'name',  {'stimulus_response_scalar_parameters_id', 'element_id', ...
              'stimulus_presentation_id', 'stimulus_control_id', 'stimulator_id'}, ...
    'value', {'param_77c19b', 'elem_9c027e', 'pres_b671ff', 'ctrl_20e84c', 'stim_5daa03'});
v1.base = struct('id', 'resp_412fa1', 'session_id', 'sess_0001', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.stimulus_response = struct('stimulator_epochid', 't00003', ...
    'element_epochid', elementEpochid);
v1.stimulus_response_scalar = struct('response_type', 'F1', ...
    'responses', struct( ...
        'stimid',                     [1 2 3 1 2 3], ...
        'response_real',              [2.10 5.44 1.02 2.31 5.61 0.94], ...
        'response_imaginary',         [0.31 -1.20 0.08 0.29 -1.11 0.05], ...
        'control_response_real',      [0.42 0.42 0.42 0.39 0.39 0.39], ...
        'control_response_imaginary', [0.01 0.01 0.01 0.02 0.02 0.02]));
end

function v1 = withEpochEdge(v1, epochDocId)
%WITHEPOCHEDGE Stamp the `epoch_id` edge that #60's remaining line will stamp.
%   This is the ONLY difference between branch 2 and branch 1, which is the
%   property the gate is designed to have: nothing else in the migrator changes
%   when the epoch pass starts filling it. private/jEpochDocId.m reads this edge.
v1.depends_on(end+1) = struct('name', 'epoch_id', 'value', epochDocId);
end

% ===================== BRANCH 2: the live branch today =================
% (the writer's shape: suppressed whatever else holds, so the fixture is the
% writer's own -- both strings and the control edge)

function testAnEpochStringWithNoEpochDocumentSuppressesTheFold(testCase)
out = runJ(writerResponseFixture('t00003'));
verifyEmpty(testCase, out.quarantine);
% 1 -> 1. NOT the leaf, NOT an anchor: the source document, whole.
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, char(out.migrated{1}.get('document_class.class_name')), ...
    'stimulus_response_scalar');
verifyFalse(testCase, anyHarmonicCalc(out));
end

function testTheSuppressedPassthroughStillCarriesBothEpochStrings(testCase)
% The whole point of suppressing. If this assertion ever fails, the suppression
% has stopped buying anything and should be reconsidered rather than kept.
out = runJ(writerResponseFixture('t00003'));
b = out.migrated{1}.toStruct();
hits = did2.validate.epochStrings(b);
verifyEqual(testCase, numel(hits), 2);
verifyEqual(testCase, sort({hits.value}), {'t00003', 't00003'});
end

function testTheSuppressionIsVisibleToTheRetentionCounter(testCase)
% A suppression nobody counts is indistinguishable from a drop. The counter that
% proves it: v1 pairs in, pairs still reachable out, and the subtraction.
v1  = writerResponseFixture('t00003');
out = runJ(v1);
r = did2.validate.epochStringRetention({v1}, out.migrated);
verifyTrue(testCase, r.ran);
verifyEqual(testCase, r.v1_pairs, 1);          % both strings are 't00003'
verifyEqual(testCase, r.retained_as_string, 1);
verifyEqual(testCase, r.pairs_dropped, 0);
end

function testTheMintCanSeeThisFamilysEpochStrings(testCase)
% Branch 1 is unreachable until an `epoch` document exists for this pair, and
% that is did2.convert.epochMint's job. Before this change its reader could not
% see the stimulus-response family at all, so the epochs branch 1 needs would
% never have been minted no matter how the migrator was written.
v1  = writerResponseFixture('t00003');
out = runJ(v1);
[~, rep] = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
sources = {rep.strings_by_source.source};
verifyTrue(testCase, any(strcmp(sources, 'stimulus_response.element_epochid')));
verifyTrue(testCase, any(strcmp(sources, 'stimulus_response.stimulator_epochid')));
% No `session` document in this one-document batch, so nothing is minted -- and
% the refusal is COUNTED rather than silent.
verifyEqual(testCase, rep.epochs_minted, 0);
verifyEqual(testCase, rep.skipped_no_session_document, 1);
end

% ===================== BRANCH 3: nothing to lose =======================

function testWithNoEpochStringTheFoldStillRunsOnTheSessionAnchor(testCase)
% Refusing here would strand a document for a fact it does not have.
out = runJ(responseFixture(''));
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 2);   % no app: no software entity ([stimulus response with no app writes no software], 2026-12-16)
leaf = findHarmonicCalc(testCase, out);
anchor = findClass(testCase, out, 'relative_time_reference');
verifyEqual(testCase, depValue(leaf.toStruct(), 'time_reference_id'), ...
    char(did2.document.idOf(anchor)));
% the SESSION anchor: its referent is the session (#88 has one time-reference
% class, so the referent is what distinguishes it from branch 1's)
verifyEqual(testCase, depValue(anchor.toStruct(), 'referent_id'), 'sess_0001');
end

% ===================== BRANCH 1: the day the mint stamps the edge ======

function testAnEpochDocumentUnlocksTheFold(testCase)
out = runJ(withEpochEdge(responseFixture('t00003'), 'epochdoc_aa11'));
verifyEmpty(testCase, out.quarantine);
verifyEqual(testCase, numel(out.migrated), 2);   % no app: no software entity ([stimulus response with no app writes no software], 2026-12-16)
leaf = findHarmonicCalc(testCase, out);
verifyEqual(testCase, char(did2.document.idOf(leaf)), 'resp_412fa1');   % id preserved
end

function testTheAnchorIsARelativeReferenceOntoTheEpochNotASessionAnchor(testCase)
% Revision 2 of the sign-off, built: `element_epochid` -> relative_reference,
% relative_to -> epoch. The session anchor is REPLACED, not added beside -- two
% anchors on one interaction would be #52's undefined-meaning case.
out  = runJ(withEpochEdge(responseFixture('t00003'), 'epochdoc_aa11'));
leaf = findHarmonicCalc(testCase, out);
ref  = findClass(testCase, out, 'relative_time_reference');
% exactly ONE anchor: the session anchor is replaced, not added beside
nRefs = 0;
for k = 1:numel(out.migrated)
    nRefs = nRefs + strcmp(char(out.migrated{k}.get('document_class.class_name')), ...
        did2.unittest.helpers.timeClassName());
end
verifyEqual(testCase, nRefs, 1);

rb = ref.toStruct();
verifyEqual(testCase, depValue(rb, 'referent_id'), 'epochdoc_aa11');
verifyEqual(testCase, depValue(leaf.toStruct(), 'time_reference_id'), ...
    char(did2.document.idOf(ref)));
end

function testTheEpochAnchorStatesTheRelationAndTheClockAndNoInventedOffset(testCase)
% `clock` is TRANSCRIBED from the writer, not chosen: the epoch this anchors to
% is the recording element's, produced by
%   E.syncgraph.time_convert(..., ndi.time.clocktype('dev_local_time'))
% at tuning_response.m:245-246. `dev_local_time` is one of the four terms in
% relative_reference's `clock` binding, so it is a BOUND value, not a staged one.
%
% NO `start` and NO `duration`. The source says WHICH epoch and nothing about
% where in it; relative_reference.json says absent-together means "the relation
% alone is asserted". A zero offset would assert the response began exactly at
% the epoch boundary, which the writer never said.
out = runJ(withEpochEdge(responseFixture('t00003'), 'epochdoc_aa11'));
ref = findClass(testCase, out, 'relative_time_reference');
verifyEqual(testCase, char(ref.get('relative_time_reference.value.relation.node')), ...
    'time:intervalDuring');
% [time readings have no clock term] (Jess Haley, 2026-12-02): on the time
% model's schema a time with no reading states no clock (readers derive a
% clock from a reading's origin and owner), and the view reads none
verifyFalse(testCase, isfield(ref.get('relative_time_reference.value'), 'clock'), ...
    'a clock on a time with no reading');
val = ref.get('relative_time_reference.value');
% what the source wrote: source_value (old numeric shape) or source_numeric (new)
for f = {'source_value', 'source_numeric'}
    verifyFalse(testCase, isfield(val, 'start') && ~isempty(val.start) ...
        && isstruct(val.start) && isfield(val.start, f{1}) ...
        && ~isempty(val.start.(f{1})) && val.start.(f{1}) ~= 0, f{1});
end
end

function testBranchOneStillRehomesAllFiveV1Edges(testCase)
% Opening the gate must not quietly change anything else about the fold.
out  = runJ(withEpochEdge(responseFixture('t00003'), 'epochdoc_aa11'));
b    = findHarmonicCalc(testCase, out).toStruct();
verifyEqual(testCase, depValue(b, 'entity_id'),            'elem_9c027e');
% the stimulator: the response's own instrument_id where the schema declares
% one on a calculation; else none, the presentation keeps it ([a response
% reaches its stimulator through its presentation], [no rig edges on
% calculations], Jess Haley, 2026-12-11)
if did2.convert.declaresEdge('calculation', 'instrument_id')
    verifyEqual(testCase, depValue(b, 'instrument_id'), 'stim_5daa03');
else
    verifyEmpty(testCase, depValue(b, 'instrument_id'));
end
% the presentation only: [control as covariate] (Jess Haley, 2026-10-22)
verifyEqual(testCase, inputSet(b), {'pres_b671ff'});
verifyEqual(testCase, depValue(b, 'method_id'), 'param_77c19b');
end

% ===================== the guards that already existed =================

function testTheOlderGuardsStillPassTheDocumentThrough(testCase)
% Guard 1 (no element_id) must keep winning even with no epoch string, or the
% new gate would have quietly reordered the refusals.
v1 = responseFixture('');
v1.depends_on(2).value = '';        % element_id
out = runJ(v1);
verifyEqual(testCase, numel(out.migrated), 1);
verifyEqual(testCase, char(out.migrated{1}.get('document_class.class_name')), ...
    'stimulus_response_scalar');
end

% ===================== did-schema #88 readers (added 2026-10-21) ==========
% The fold emits the DIRECTION class `calculation` with ONE value-kind mixin,
% `harmonic_component`, in its superclasses. There is no leaf class name, so
% these readers ask for that pair rather than for a composed name.

function tf = isHarmonicCalc(doc)
%ISHARMONICCALC A `calculation` with the `harmonic_component` value kind,
%   read through did2.unittest.helpers.classKey (direction + value kind).
tf = strcmp(did2.unittest.helpers.classKey(doc), 'calculation+harmonic_component');
end

function tf = anyHarmonicCalc(out)
tf = false;
for k = 1:numel(out.migrated)
    if isHarmonicCalc(out.migrated{k}); tf = true; return; end
end
end

function doc = findHarmonicCalc(testCase, out)
%FINDHARMONICCALC The one harmonic_component calculation in OUT (a
%   did2.document); assertFail when there is none.
doc = [];
names = cell(1, numel(out.migrated));
for k = 1:numel(out.migrated)
    names{k} = char(out.migrated{k}.get('document_class.class_name'));
    if isHarmonicCalc(out.migrated{k})
        doc = out.migrated{k};
        return;
    end
end
assertFail(testCase, sprintf(['no calculation with the harmonic_component ' ...
    'value kind among {%s}'], strjoin(names, ', ')));
end

function ids = inputSet(b)
%INPUTSET Every `input_id` target of a raw body struct, SORTED. `input_id` is
%   UNORDERED (did-schema #88, `ordered: false`; Jess Haley 2026-10-21, "a":
%   the presentation and the control record share it, told apart by the
%   referenced document's kind), so a test compares the SET and never a
%   position.
ids = {};
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
for k = 1:numel(b.depends_on)
    if ~strcmp(b.depends_on(k).name, 'input_id'); continue; end
    d = b.depends_on(k);
    if isfield(d, 'document_id') && ~isempty(d.document_id)
        ids{end+1} = char(d.document_id); %#ok<AGROW>
    elseif isfield(d, 'value') && ~isempty(d.value)
        ids{end+1} = char(d.value); %#ok<AGROW>
    end
end
ids = sort(ids);
end
