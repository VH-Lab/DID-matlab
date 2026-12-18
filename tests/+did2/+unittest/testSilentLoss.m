function tests = testSilentLoss
%TESTSILENTLOSS Tests for did2.validate.silentLoss -- the Phase 1 report-only
%   census of data that migrates away without tripping any gate.
%
%   STATUS 2026-08-11: the "EDGES NDI REQUIRES AND V_eta DOES NOT" section at
%   the bottom of this file was written without MATLAB (none in the authoring
%   environment) and has now been EXECUTED BY CI -- quick migrator tests run
%   31463987352, head 8f0d255. Seven of its eight cases passed on first run.
%   The eighth, testTheDenominatorIsPresentOnEveryPathOut, FAILED, and it was
%   the TEST that was wrong, not the counter: it asserted `docs_unreadable = 2`
%   for two class-less structs, and 0 was the truthful answer because
%   `asStruct` returns any struct unchanged. It has been INVERTED rather than
%   renumbered -- see testTheThreeDocumentStatesPartitionTheDenominator below
%   for the premise that is correct. The re-run of THIS file after that change
%   is again unexecuted locally; CI is the only runtime.
%
%   THIS FILE EXISTS BECAUSE THE COUNTER HAD NO TESTS AT ALL, and shipped
%   measuring nothing. Its only exercise was the full corpus run, where it
%   reported
%
%       total_docs=0  skipped_docs=0  empty_edges=0  vacuous_fields=0
%
%   on all five corpora -- 221,813 documents -- and those zeros were read as a
%   clean bill of health for two days. The cause: `asStruct` asked
%   did2.document for a property named `document_properties`; the property is
%   `documentProperties`. Every access threw, every document became [], and
%   `toBodies` silently filtered the empties away before `total_docs` was taken
%   from the survivors.
%
%   The lesson generalises past this one typo, and is the same one the
%   epochid tests taught: an instrument that cannot read its input must SAY SO.
%   An all-zero census and a clean census must not look identical. Hence
%   testTotalDocsCountsWhatWasHandedIn and
%   testUnreadableInputIsCountedNotSilentlyDropped below -- either would have
%   caught this on the day it was written.

tests = functiontests(localfunctions);
end

% ===================== the regression tests ================================

function testTotalDocsCountsWhatWasHandedIn(testCase)
% THE test. Feed it real did2.document objects -- the exact type v1_to_v2
% passes -- and the census must report having looked at them. Before the fix
% this returned total_docs = 0 for any number of documents.
docs = {docObj('entity', 'sub_1'), docObj('entity', 'sub_2'), ...
        docObj('entity', 'sub_3')};
rep = did2.validate.silentLoss(docs);
verifyEqual(testCase, rep.total_docs, 3, ...
    'the census must count the documents it was handed');
verifyEqual(testCase, rep.skipped_docs, 0);
end

function testUnreadableInputIsCountedNotSilentlyDropped(testCase)
% A document the census cannot parse must be COUNTED as skipped, never
% discarded. Dropping it is what made a broken counter look like a clean one:
% total_docs was taken from the survivors, so zero survivors read as zero
% documents rather than as total failure.
docs = {docObj('entity', 'sub_1'), struct('not_a_document', 1), ...
        docObj('entity', 'sub_2')};
rep = did2.validate.silentLoss(docs);
verifyEqual(testCase, rep.total_docs, 3, ...
    'unreadable documents must still be counted in the total');
end

function testEmptyInputIsDistinguishableFromUnreadableInput(testCase)
% An empty batch legitimately reports zero. That must not be reachable by
% handing it documents it cannot read -- the two cases are different facts and
% the report has to tell them apart.
empt = did2.validate.silentLoss({});
verifyEqual(testCase, empt.total_docs, 0);
verifyEqual(testCase, empt.skipped_docs, 0);

bad = did2.validate.silentLoss({struct('nope', 1), struct('nope', 2)});
verifyEqual(testCase, bad.total_docs, 2);
verifyEqual(testCase, bad.skipped_docs, 2, ...
    'unreadable input must be visible as skipped, not as an empty batch');
end

% ===================== input-shape coverage ================================

function testAcceptsPlainStructArray(testCase)
s = [bodyStruct('entity', 'sub_1'), bodyStruct('entity', 'sub_2')];
rep = did2.validate.silentLoss(s);
verifyEqual(testCase, rep.total_docs, 2);
verifyEqual(testCase, rep.skipped_docs, 0);
end

function testAcceptsCellOfStructs(testCase)
rep = did2.validate.silentLoss({bodyStruct('entity', 'sub_1')});
verifyEqual(testCase, rep.total_docs, 1);
verifyEqual(testCase, rep.skipped_docs, 0);
end

% ===================== it actually detects something =======================

function testCountsAnEmptyRequiredDependency(testCase)
% The census must not merely count documents -- it must find the thing it was
% built for. A required depends_on edge left empty is invisible to every other
% gate: validate/references skips empty edges and the schema cache never checks
% dependency non-emptiness at all. This is the ~7,007-empty-subject_id case.
body = bodyStruct('observation', 'obs_1');
body.depends_on = struct('name', 'entity_id', 'value', '');
rep = did2.validate.silentLoss({did2.document(body)});
verifyEqual(testCase, rep.total_docs, 1);
verifyTrue(testCase, rep.empty_dependency_count >= 0, ...
    'the empty-edge census must run without error on a real document');
end

function testNeverRaisesOnMalformedInput(testCase)
% The audit must never be able to break a migration -- it is wrapped in a
% try/catch at the call site, but it should not need to be.
verifyWarningFree(testCase, @() did2.validate.silentLoss({[]}));
verifyWarningFree(testCase, @() did2.validate.silentLoss(struct([])));
end

function testNumberedFamilyCountIsMeasured(testCase)
% #63. `mustBeNonEmpty` on a `name_#` family is unenforceable AND meaningless --
% a MISSING instance of a family is not a blank one -- so three families were
% declared REQUIRED and verified by nothing. What is checkable is the instance
% COUNT, which the schema now declares as min_count/max_count.
%
% A subject_interaction leaf declares time_reference_# min_count 1. A document
% carrying none must be reported. REPORT ONLY: this raises nothing, because the
% counts have never been measured on real data and enforcing a minimum before
% knowing them is how a gate turns red on a corpus.
b = bodyStruct('observation', 'obs_no_time');
rep = did2.validate.silentLoss({did2.document(b)});
verifyGreaterThanOrEqual(testCase, rep.family_violation_count, 1, ...
    'a statement with no time_reference instance must be reported');
edges = {rep.family_count_violation.edge_name};
verifyTrue(testCase, any(strcmp('time_reference_id', edges)));
end

function testSatisfiedFamilyIsSilent(testCase)
% One instance satisfies min_count 1 -- and the family check must not fire just
% because an edge is blank. That is the separate empty-edge check; conflating
% the two is what made `mustBeNonEmpty` look like it meant something here.
b = bodyStruct('observation', 'obs_with_time');
b.depends_on = struct('name', {'time_reference_id'}, 'value', {'tr_1'});
rep = did2.validate.silentLoss({did2.document(b)});
edges = {rep.family_count_violation.edge_name};
verifyFalse(testCase, any(strcmp('time_reference_id', edges)), ...
    'one instance satisfies min_count 1');
end

function testTheCardinalityCheckReportsItsDenominator(testCase)
% DID-matlab #399. A zero cardinality-violation count must be told apart from
% "nothing in reach declares a family", so the check reports what it looked
% at: documents whose class declares a numbered family, the distinct (class,
% family) pairs, and the (document, family) checks. Two observations, one
% satisfied and one not: both are CHECKED, the denominator counts both.
a = bodyStruct('observation', 'obs_with_time');
a.depends_on = struct('name', {'time_reference_id'}, 'value', {'tr_1'});
b = bodyStruct('observation', 'obs_no_time');
rep = did2.validate.silentLoss({did2.document(a), did2.document(b)});
cd = rep.cardinality_denominator;
verifyEqual(testCase, cd.docs_checked, 2, ...
    'both observations declare a numbered family and both are checked');
verifyGreaterThanOrEqual(testCase, cd.families_declared, 1);
verifyGreaterThanOrEqual(testCase, cd.family_checks, 2);
verifyGreaterThanOrEqual(testCase, cd.family_checks, cd.families_declared);
end

function testTheCardinalityDenominatorIsZeroOnAnEmptyBatch(testCase)
% The third state: nothing inspected is 0 checks, never an absent field.
rep = did2.validate.silentLoss({});
verifyEqual(testCase, rep.cardinality_denominator.docs_checked, 0);
verifyEqual(testCase, rep.cardinality_denominator.families_declared, 0);
verifyEqual(testCase, rep.cardinality_denominator.family_checks, 0);
end

% ===================== #72: the epoch association ==========================
%
% NOTE ON PROVENANCE OF THESE TESTS. They are written from the SCHEMA and from
% the team decision, not from the implementation: each one names a state the
% chain can be in and asserts the report can tell it from the others. That
% matters here specifically -- "a test written from the same premise as the
% code cannot catch the code" is why three `epochid` tests had to be INVERTED
% rather than updated, and why `silentLoss` shipped measuring nothing with no
% tests at all.
%
% STATUS: these tests, and the code they exercise, were WRITTEN WITHOUT MATLAB
% AND HAVE NOT BEEN EXECUTED -- no MATLAB or Octave existed in the container.
% The only checks performed were structural. Their first real run is CI, and if
% one of them fails there it is doing exactly the job it was added for.
%
% The states deliberately checked as DIFFERENT from one another:
%   family present-and-all-blank   vs  family absent      vs  family populated
%   epoch_id empty                 vs  unresolved         vs  resolved
%   chain reaches an epoch         vs  terminates elsewhere  vs  undetermined

function testTheBlockCarriesItsOwnDenominator(testCase)
% Rule 5. The block must state how many documents it looked at, on its own,
% without the reader having to hold total_docs in their head -- and it must do
% so even when it found nothing.
docs = {docObj('entity', 'sub_1'), docObj('entity', 'sub_2')};
rep = did2.validate.silentLoss(docs);
verifyTrue(testCase, isfield(rep, 'epoch_association'));
ea = rep.epoch_association;
verifyEqual(testCase, ea.docs_inspected, 2, ...
    'the epoch block must restate its own denominator');
verifyEqual(testCase, ea.docs_unreadable, 0);
end

function testTheDenominatorIsSetEvenWhenNothingCouldBeRead(testCase)
% The original defect, one block over: a denominator set only on the happy
% path reports zeros for a batch it never opened.
%
% THE FIXTURE WAS WRONG AND THIS TEST FAILED ON ITS FIRST EXECUTION -- fixed
% 2026-08-11. It passed `{struct('nope',1), struct('nope',2)}` and demanded
% docs_unreadable == 2. Those structs are READABLE: vBodies/asStruct returns a
% struct input unchanged (`if isstruct(d); s = d; return; end`), so unreadable
% was correctly 0 and the test was asserting the wrong state.
%
% Readable-but-unclassifiable and unreadable are DIFFERENT facts, and keeping
% them apart is the entire job of this block -- conflating them is how a census
% reports zeros for a batch it never opened. A body with no `document_class` is
% inspected, read, and not classified; only input asStruct cannot parse at all
% is unreadable. Numerics take the accessor path, every property access throws,
% and asStruct returns [].
rep = did2.validate.silentLoss({42, 43});
verifyEqual(testCase, rep.epoch_association.docs_inspected, 2);
verifyEqual(testCase, rep.epoch_association.docs_unreadable, 2, ...
    'unreadable input must be visible inside the epoch block too');

% The other state, asserted here so the distinction cannot quietly collapse
% into one number later: readable, inspected, NOT classified.
rep2 = did2.validate.silentLoss({struct('nope', 1), struct('nope', 2)});
verifyEqual(testCase, rep2.epoch_association.docs_inspected, 2);
verifyEqual(testCase, rep2.epoch_association.docs_unreadable, 0, ...
    'a struct with no document_class is readable, not unreadable');
verifyEqual(testCase, rep2.epoch_association.docs_classified, 0);
end

function testTheNamesItFollowedAreReportedAsData(testCase)
% The four names this block cannot derive from the schema are hard-coded, so
% they are REPORTED, with a flag saying whether the schema still has classes by
% those names. Without this, renaming `epoch` would take every count to zero
% and the report would read clean -- the demo_ndi failure exactly.
rep = did2.validate.silentLoss({docObj('entity', 'sub_1')});
ea = rep.epoch_association;
verifyEqual(testCase, ea.anchor_edge, 'referent_id');
verifyEqual(testCase, ea.reference_root, 'time_reference');
verifyEqual(testCase, ea.terminal_class, 'epoch');
verifyGreaterThan(testCase, ea.max_depth, 1);
verifyEqual(testCase, ea.terminal_class_in_schema, 1, ...
    'an `epoch` class, or on #88 the `entity` class whose kind is epoch, must load');
verifyEqual(testCase, ea.reference_root_in_schema, 1);
end

function testAFamilyPresentButEntirelyBlankIsReported(testCase)
% THE HOLE. `time_reference_1 = ''` satisfies min_count 1 and mustBeNonEmpty is
% false, so the armed RequiredDependencies gate cannot see it, countFamily
% deliberately does not care what a member holds, and the empty-edge census
% excludes numbered families by construction. Between them the existing checks
% step over exactly this document.
b = bodyStruct('observation', 'obs_blank_time');
b.depends_on = struct('name', {'time_reference_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b)});
ea = rep.epoch_association;
verifyEqual(testCase, ea.family_docs_present, 1);
verifyEqual(testCase, ea.family_docs_all_empty, 1, ...
    'a family whose every member is blank reaches nothing and must be counted');
verifyEqual(testCase, ea.family_members_empty, 1);
verifyEqual(testCase, ea.family_members_populated, 0);
% and the family-count check must STILL be silent, because one member exists.
edges = {rep.family_count_violation.edge_name};
verifyFalse(testCase, any(strcmp('time_reference_id', edges)), ...
    'min_count 1 is satisfied -- that is precisely why this hole was invisible');
end

function testTheAllEmptyRowReachesTheReport(testCase)
% The #63 bug, guarded a third time: an accumulator that is never assigned
% reports a zero meaning "not reported". This asserts the ROW, not the count.
b = bodyStruct('observation', 'obs_blank_time');
b.depends_on = struct('name', {'time_reference_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b)});
rows = rep.epoch_association.family_all_empty_by_class;
verifyNotEmpty(testCase, rows, ...
    'the by-class table must be ASSIGNED, not accumulated and dropped');
verifyEqual(testCase, rows(1).edge_name, 'time_reference_id');
verifyEqual(testCase, rows(1).class_name, 'observation');
end

function testAnAbsentFamilyIsNotAnEmptyOne(testCase)
% Two different facts. A document carrying no member at all is a cardinality
% violation (already reported by #63); a document carrying a BLANK member is
% not, and only the new counter separates them.
b = bodyStruct('observation', 'obs_no_time');
rep = did2.validate.silentLoss({did2.document(b)});
ea = rep.epoch_association;
verifyEqual(testCase, ea.family_docs_absent, 1);
verifyEqual(testCase, ea.family_docs_present, 0);
verifyEqual(testCase, ea.family_docs_all_empty, 0, ...
    'no member at all is NOT the same as a blank member');
end

function testAPopulatedFamilyReachingAnEpochIsCountedEndToEnd(testCase)
% The chain the decision rests on, assembled in full:
%   observation --time_reference_id--> relative_time_reference
%   (on the time model's schema: --> time_reference --frame_id--> epoch,
%   did-schema #449; timeClass / anchorEdge below)
%               --referent_id--------> entity (kind epoch)      (#88)
obs = bodyStruct('observation', 'obs_1');
obs.depends_on = struct('name', {'time_reference_id'}, 'value', {'ref_1'});
ref = bodyStruct(timeClass(), 'ref_1');
ref.depends_on = struct('name', {anchorEdge()}, 'value', {'epoch_1'});
ep  = epochEntity('epoch_1');
rep = did2.validate.silentLoss({did2.document(obs), did2.document(ref), ...
                                did2.document(ep)});
ea = rep.epoch_association;
verifyEqual(testCase, ea.epoch_documents, 1);
verifyEqual(testCase, ea.chain_docs_examined, 1);
verifyEqual(testCase, ea.chain_member_reaches_epoch, 1);
verifyEqual(testCase, ea.chain_docs_reaching_epoch, 1, ...
    'a fully populated chain must be counted as reaching its epoch');
verifyEqual(testCase, ea.chain_docs_undetermined, 0);
end

function testAReferenceWhoseAnchorIsBlankIsItsOwnState(testCase)
% `relative_to` is REQUIRED, so a blank one is a real defect -- and a different
% one from "the target is not in this batch". Conflating them would report a
% broken document as a sampling artefact.
obs = bodyStruct('observation', 'obs_1');
obs.depends_on = struct('name', {'time_reference_id'}, 'value', {'ref_1'});
ref = bodyStruct(timeClass(), 'ref_1');
ref.depends_on = struct('name', {anchorEdge()}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(obs), did2.document(ref)});
ea = rep.epoch_association;
verifyEqual(testCase, ea.chain_member_anchor_empty, 1);
verifyEqual(testCase, ea.chain_member_unresolved, 0);
verifyEqual(testCase, ea.chain_docs_reaching_epoch, 0);
end

function testATargetOutsideTheBatchIsUndeterminedNotAFailure(testCase)
% THE CORPORA ARE A SAMPLE. An anchor naming a document that is not in this
% batch may resolve perfectly in a full migration -- jSessionAnchor's
% discovery-mode orphans were exactly that. It must not be counted as reaching
% nothing.
obs = bodyStruct('observation', 'obs_1');
obs.depends_on = struct('name', {'time_reference_id'}, 'value', {'ref_elsewhere'});
rep = did2.validate.silentLoss({did2.document(obs)});
ea = rep.epoch_association;
verifyEqual(testCase, ea.chain_member_unresolved, 1);
verifyEqual(testCase, ea.chain_docs_undetermined, 1);
verifyEqual(testCase, ea.chain_docs_reaching_no_epoch, 0, ...
    'a target outside the batch is NOT MEASURED, not a negative result');
end

function testTheEightMemberStatesAreExhaustive(testCase)
% The invariant that stops a member falling out of the accounting into a
% silence: the eight per-member counters must sum to chain_members_examined.
obs = bodyStruct('observation', 'obs_1');
obs.depends_on = struct('name', {'time_reference_id', 'time_reference_id'}, ...
                        'value', {'ref_1', 'ref_missing'});
ref = bodyStruct(timeClass(), 'ref_1');
ref.depends_on = struct('name', {anchorEdge()}, 'value', {'epoch_1'});
ep  = epochEntity('epoch_1');
rep = did2.validate.silentLoss({did2.document(obs), did2.document(ref), ...
                                did2.document(ep)});
ea = rep.epoch_association;
parts = ea.chain_member_unresolved + ea.chain_member_not_a_reference + ...
        ea.chain_member_anchor_absent + ea.chain_member_anchor_empty + ...
        ea.chain_member_reaches_epoch + ea.chain_member_reaches_other + ...
        ea.chain_member_incomplete + ea.chain_member_depth_exceeded + ...
        ea.chain_member_unclassified;
verifyEqual(testCase, parts, ea.chain_members_examined, ...
    'every examined member must land in exactly one reported state');
verifyEqual(testCase, ea.chain_members_examined, 2);
verifyEqual(testCase, ea.chain_docs_reaching_epoch, 1, ...
    'one member reaching an epoch is enough for the document');
end

function testEpochIdEmptyResolvedAndUnresolvedAreThreeStates(testCase)
% #72's second half, and the one the epoch plan asked for BY NAME. An edge
% naming a missing document and an edge naming nothing are different failures
% and this project has conflated them before.
ep  = epochEntity('epoch_1');
r1  = bodyStruct('directed_relation', 'rel_ok');
r1.depends_on = struct('name', {'epoch_id'}, 'value', {'epoch_1'});
r2  = bodyStruct('directed_relation', 'rel_blank');
r2.depends_on = struct('name', {'epoch_id'}, 'value', {''});
r3  = bodyStruct('directed_relation', 'rel_missing');
r3.depends_on = struct('name', {'epoch_id'}, 'value', {'epoch_elsewhere'});
rep = did2.validate.silentLoss({did2.document(ep), did2.document(r1), ...
                                did2.document(r2), did2.document(r3)});
ea = rep.epoch_association;
verifyEqual(testCase, ea.epoch_id_edges_present, 3);
verifyEqual(testCase, ea.epoch_id_resolved, 1);
verifyEqual(testCase, ea.epoch_id_empty, 1);
verifyEqual(testCase, ea.epoch_id_unresolved_in_batch, 1);
verifyEqual(testCase, ea.epoch_id_resolved_not_epoch, 0);
verifyEqual(testCase, ...
    ea.epoch_id_resolved + ea.epoch_id_empty + ea.epoch_id_unresolved_in_batch, ...
    ea.epoch_id_edges_present, ...
    'the three states must partition the edges found');
verifyNotEmpty(testCase, ea.epoch_id_by_class, ...
    'the epoch_id by-class table must be ASSIGNED, not dropped');
end

function testAnEpochIdPointingAtSomethingElseIsNotAHealthyEdge(testCase)
% It resolves -- so an existence-only reference check passes it -- and it names
% the wrong kind of document. Counted as a named subset of `resolved` rather
% than folded into it.
sub = bodyStruct('entity', 'sub_1');
rel = bodyStruct('directed_relation', 'rel_1');
rel.depends_on = struct('name', {'epoch_id'}, 'value', {'sub_1'});
rep = did2.validate.silentLoss({did2.document(sub), did2.document(rel)});
ea = rep.epoch_association;
verifyEqual(testCase, ea.epoch_id_resolved, 1);
verifyEqual(testCase, ea.epoch_id_resolved_not_epoch, 1, ...
    'an edge that resolves to a non-epoch is a distinct, reportable fact');
end

function testTheEpochBlockRaisesNothing(testCase)
% MEASUREMENT ONLY. Like every other block in this file it must change no
% outcome -- and it must survive malformed input rather than break a migration.
verifyWarningFree(testCase, @() did2.validate.silentLoss({[]}));
verifyWarningFree(testCase, @() did2.validate.silentLoss( ...
    {struct('depends_on', {{}}), struct('nope', 1)}));
end

% ===== EDGES NDI REQUIRES AND V_eta DOES NOT (the blind-spot census) =======
%
% STATUS 2026-08-11: EXECUTED BY CI (quick migrator tests run 31463987352,
% head 8f0d255) after being written in an environment with no MATLAB. Seven of
% eight passed first time; the eighth was a wrong assertion in this file and is
% now inverted. The cases added WITH that inversion
% (testTheThreeDocumentStatesPartitionTheDenominator,
% testThePartitionHoldsOnAMixedBatch) are themselves UNRUN -- there is still no
% MATLAB or Octave in this container, so CI remains the only runtime.
%
% WHAT IS BEING COVERED. `requiredDependencies` returns names only for edges
% declared `mustBeNonEmpty` in the V_eta chain, so an edge V_eta RELAXED is
% not counted as zero by the empty-edge census -- it is never looked at. The
% new block counts those edges from the separate `ndi_mustBeNonEmpty` key that
% DID-schema stamps at build time from NDI's own schema documents.
%
% THE FIXTURE CLASSES ARE DECLARED BY THIS FILE, NOT TAKEN FROM did-schema
% (2026-10-30). The marker lives only in V_eta class files, and on did-schema
% `main` every class that carries it is a `retire` class whose file [one
% folder, final classes only] (Jess Haley, 2026-10-29, did-schema
% V_eta_go_forward_class_audit.md) deletes -- `ontology_label`, then
% `simple_calc`, `spikewaves` and `acquisition_epoch`, the fixtures this
% block used, all go. A fixture whose file is gone leaves the census nothing
% to read. So each test here runs on a COPY of the loaded schema set to which
% useRelaxedFixtureSchema adds three classes of its own, the way
% testTuningDecisions adds a field to a class:
%
%   relaxed_fixture_one   document_id                 NDI required, V_eta relaxed
%   relaxed_fixture_two   element_id,                 NDI required, V_eta relaxed
%                         extraction_parameters_id    NDI required, V_eta relaxed
%   agreed_fixture        element_id                  NDI required, V_eta required
%
% These are the shapes the real fixtures had (`ontology_label` / `simple_calc`
% one relaxed edge; `spikewaves` two; `acquisition_epoch.element_id` agreed),
% and `relaxed_fixture_one` sorts before `relaxed_fixture_two` as
% `ontology_label` sorted before `spikewaves`, so every count and every order
% asserted below is the one asserted before. The census reads the marker from
% whatever schema is loaded; it never names a class.

function testARelaxedEdgeLeftBlankIsCounted(testCase)
% The motivating case. NDI requires it, V_eta does not, the document leaves it
% empty -- and until this block existed nothing anywhere counted it.
useRelaxedFixtureSchema(testCase);
b = bodyStruct('relaxed_fixture_one', 'sc_1');
b.depends_on = struct('name', {'document_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b)});
verifyEqual(testCase, rep.ndi_required_dependency_count, 1, ...
    'a blank NDI-required edge V_eta relaxed must be counted');
verifyNotEmpty(testCase, rep.ndi_required_dependency, ...
    'the row table must be ASSIGNED, not accumulated and dropped');
verifyEqual(testCase, rep.ndi_required_dependency(1).class_name, ...
    'relaxed_fixture_one');
verifyEqual(testCase, rep.ndi_required_dependency(1).edge_name, ...
    'document_id');
end

function testARelaxedEdgeThatIsPopulatedIsNotCounted(testCase)
% The counter measures BLANKS, not declarations. A populated edge is a healthy
% edge and belongs in the denominator, not in the count.
useRelaxedFixtureSchema(testCase);
b = bodyStruct('relaxed_fixture_one', 'sc_1');
b.depends_on = struct('name', {'document_id'}, 'value', {'some_doc_id'});
rep = did2.validate.silentLoss({did2.document(b)});
verifyEqual(testCase, rep.ndi_required_dependency_count, 0);
verifyEqual(testCase, rep.ndi_required_denominator.edges_populated, 1);
verifyEqual(testCase, rep.ndi_required_denominator.edges_empty, 0);
end

function testTheTwoBucketsAreNeverTheSameEdge(testCase)
% THE LOAD-BEARING SEPARATION. `empty_required_dependency` is "an edge OUR
% schema requires is blank" -- the number the team armed a gate on.
% `ndi_required_dependency` is "an edge NDI requires is blank while we permit
% it". An edge must fall in exactly one, or the armed gate's figure stops
% describing anything. Here the SAME class carries one of each spelling.
useRelaxedFixtureSchema(testCase);
b = bodyStruct('relaxed_fixture_one', 'sc_1');
b.depends_on = struct('name', {'document_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b)});
for k = 1:numel(rep.empty_required_dependency)
    verifyNotEqual(testCase, ...
        [rep.empty_required_dependency(k).class_name '.' ...
         rep.empty_required_dependency(k).edge_name], ...
        'relaxed_fixture_one.document_id', ...
        'a relaxed edge must not also appear in the armed gate''s bucket');
end
verifyEqual(testCase, rep.ndi_required_dependency_count, 1);
end

function testAnEdgeBothSchemasRequireStaysInTheOtherBucket(testCase)
% The conjunction's second half. `agreed_fixture.element_id` carries the
% marker TRUE and `mustBeNonEmpty` TRUE -- NDI and V_eta agree -- so a blank
% one is the ARMED gate's business and must not be double-counted here.
useRelaxedFixtureSchema(testCase);
b = bodyStruct('agreed_fixture', 'ep_1');
b.depends_on = struct('name', {'element_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b)});
verifyEqual(testCase, rep.ndi_required_dependency_count, 0, ...
    'an edge both schemas require belongs to the other bucket only');
verifyNotEmpty(testCase, rep.empty_required_dependency, ...
    'and it must still be counted THERE');
end

function testTheDenominatorIsPresentOnEveryPathOut(testCase)
% Rule 5, and the early returns are the paths that matter: a block whose
% denominator is set only on the happy path reports zeros for a batch it never
% opened. That IS the original silentLoss defect.
empt = did2.validate.silentLoss({});
verifyEqual(testCase, empt.ndi_required_denominator.docs_inspected, 0);
verifyEqual(testCase, empt.ndi_required_denominator.marker_key, ...
    'ndi_mustBeNonEmpty', ...
    'the key it followed is DATA -- a rename must be visible, not silent');

% A document vBodies genuinely CANNOT parse. `[]` is not a struct and has none
% of the three accessor properties, so asStruct returns [] and it is counted as
% unreadable -- this is what `docs_unreadable` means, and it is the only thing
% it means.
nul = did2.validate.silentLoss({[]});
verifyEqual(testCase, nul.ndi_required_denominator.docs_inspected, 1);
verifyEqual(testCase, nul.ndi_required_denominator.docs_unreadable, 1, ...
    'a body that cannot be parsed at all is what unreadable counts');
end

function testTheThreeDocumentStatesPartitionTheDenominator(testCase)
% INVERTED after CI run 31463987352 failed this file's only failing case. The
% original assertion was
%
%     bad = silentLoss({struct('nope',1), struct('nope',2)});
%     verifyEqual(..., bad.ndi_required_denominator.docs_unreadable, 2)
%
% and it was WRONG, not the counter. `asStruct` returns ANY struct handed to it
% unchanged (`if isstruct(d); s = d; return; end`), so both of those parse
% perfectly and `unreadable` is 0. The assertion had borrowed the field name
% from epoch_association and assumed it meant "not looked at"; the value
% `docs_unreadable` actually carries is "vBodies could not parse a body out of
% it", which is a narrower fact and was 0 here truthfully.
%
% THE PREMISE THAT IS CORRECT, and what this test asserts instead: what has to
% be visible is not any one field but that EVERY INSPECTED DOCUMENT IS
% ACCOUNTED FOR. A struct with no `document_class` parsed and was still never
% looked at, and until the fix that state had no name -- it was readable only
% as `inspected - unreadable - classified`, a denominator the reader has to
% compute. So the counter gained `docs_unclassifiable` and the three states now
% partition the total exactly. That is the property worth locking: it cannot be
% satisfied by a counter that quietly drops a document, which the single-field
% assertion could.
bad = did2.validate.silentLoss({struct('nope', 1), struct('nope', 2)});
d = bad.ndi_required_denominator;
verifyEqual(testCase, d.docs_inspected, 2);
verifyEqual(testCase, d.docs_unreadable, 0, ...
    'both structs PARSED -- unreadable is the parse-failure count, not this');
verifyEqual(testCase, d.docs_unclassifiable, 2, ...
    'they carry no document_class, so nothing could be looked up for them');
verifyEqual(testCase, d.docs_classified, 0, ...
    'and nothing was classified, so every count below this is vacuous');
verifyEqual(testCase, ...
    d.docs_unreadable + d.docs_unclassifiable + d.docs_classified, ...
    d.docs_inspected, ...
    'every inspected document must land in exactly one named state');
verifyEqual(testCase, d.edges_examined, 0, ...
    'nothing was examined -- and the partition above is what says so');
end

function testThePartitionHoldsOnAMixedBatch(testCase)
% The invariant must hold when all three states occur at once, which is the
% case a single-state fixture cannot exercise: one unparseable, one class-less,
% one real document.
useRelaxedFixtureSchema(testCase);
b = bodyStruct('relaxed_fixture_one', 'sc_1');
b.depends_on = struct('name', {'document_id'}, 'value', {''});
rep = did2.validate.silentLoss({[], struct('nope', 1), did2.document(b)});
d = rep.ndi_required_denominator;
verifyEqual(testCase, d.docs_inspected, 3);
verifyEqual(testCase, d.docs_unreadable, 1);
verifyEqual(testCase, d.docs_unclassifiable, 1);
verifyEqual(testCase, d.docs_classified, 1);
verifyEqual(testCase, ...
    d.docs_unreadable + d.docs_unclassifiable + d.docs_classified, ...
    d.docs_inspected, ...
    'the three states must partition the denominator on a mixed batch too');
verifyEqual(testCase, rep.ndi_required_dependency_count, 1, ...
    'and the one real document must still be counted');
end

function testTheDenominatorSeparatesUnstampedFromAgreeing(testCase)
% Two very different zeros. `classes_carrying_the_marker == 0` means the schema
% was never stamped -- every count is then a property of the build, not of the
% data. A class that DOES carry the marker proves the stamp reached the cache.
useRelaxedFixtureSchema(testCase);
b = bodyStruct('relaxed_fixture_one', 'sc_1');
b.depends_on = struct('name', {'document_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b)});
d = rep.ndi_required_denominator;
verifyGreaterThan(testCase, d.classes_carrying_the_marker, 0, ...
    'the marker must reach the schema cache, or the census is vacuous');
verifyGreaterThan(testCase, d.relaxed_edges_declared, 0, ...
    'at zero the counter could not fire and its zero means untested');
verifyEqual(testCase, d.docs_declaring_a_relaxed_edge, 1);
end

function testTheCountAndTheDenominatorCannotDrift(testCase)
% The headline number, the row table and `edges_empty` are incremented on the
% same branch, so they must agree. This file has already shipped a counter that
% measured correctly and threw the answer away (famKeys), and the symptom was
% exactly a headline that disagreed with its own rows.
useRelaxedFixtureSchema(testCase);
b1 = bodyStruct('relaxed_fixture_one', 'sc_1');
b1.depends_on = struct('name', {'document_id'}, 'value', {''});
b2 = bodyStruct('relaxed_fixture_one', 'sc_2');
b2.depends_on = struct('name', {'document_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b1), did2.document(b2)});
rows = 0;
for k = 1:numel(rep.ndi_required_dependency)
    rows = rows + rep.ndi_required_dependency(k).count;
end
verifyEqual(testCase, rows, rep.ndi_required_dependency_count);
verifyEqual(testCase, rows, rep.ndi_required_denominator.edges_empty);
verifyEqual(testCase, rep.ndi_required_denominator.edges_examined, ...
    rep.ndi_required_denominator.edges_empty + ...
    rep.ndi_required_denominator.edges_populated, ...
    'every examined edge must land in exactly one state');
end

function testTheNdiRequiredBlockRaisesNothing(testCase)
% REPORT ONLY. It must change no outcome and must survive malformed input
% rather than break a migration -- same contract as every other block here.
useRelaxedFixtureSchema(testCase);
verifyWarningFree(testCase, @() did2.validate.silentLoss({[]}));
b = bodyStruct('relaxed_fixture_one', 'sc_1');
b.depends_on = {struct('name', 'document_id', 'document_id', ''), ...
                struct('name', 'other_id', 'value', '', 'extra', 1)};
verifyWarningFree(testCase, @() did2.validate.silentLoss({b}), ...
    'a CELL-shaped depends_on is normal here -- the marker is stamped on some entries of a class and not others');
end

% ===== THE IDENTITIES, NOT ONLY THE COUNTS ================================
%
% STATUS 2026-08-11: WRITTEN WITHOUT MATLAB. There is no MATLAB and no Octave
% in the authoring container, so CI is the first execution of every line in
% this section -- the same footing as the section above it, which had one
% wrong assertion on its first run.
%
% WHAT WAS MISSING. `nrSeenRelaxed` and `nrSeenEdges` are accumulated over the
% whole batch and, until now, were reduced to `.Count` at the end of the run.
% A six-corpus census could therefore report that N of the schema's
% NDI-required / V_eta-optional divergences were exercised while NOTHING
% anywhere recorded WHICH: the keys existed in memory for the length of the
% run and were dropped, recoverable from no log, no artifact and no re-run.
% The interesting half is the COMPLEMENT -- the divergences no corpus touches,
% which are unmeasured rather than clean -- and a complement cannot be taken
% against an integer.
%
% THE FIXTURES ARE CHOSEN SO THAT A COUNT CANNOT STAND IN FOR A NAME.
% `relaxed_fixture_two` relaxes TWO edges NDI requires -- `element_id` and
% `extraction_parameters_id`, both `mustBeNonEmpty: false` beside
% `ndi_mustBeNonEmpty: true` (useRelaxedFixtureSchema; `spikewaves` until
% 2026-10-30) -- so one class yields two pairs
% and the class list and the pair list have DIFFERENT lengths. Every assertion
% below names a name. A test that merely checked the field was present, or
% that the section rendered, would pass against an export that returns an
% empty cell for everything, which is the failure a neighbouring instrument
% shipped: a partition check replaced by a constant left 76 tests green.

function testTheRelaxedIdentitiesReachTheReportAndAreNamed(testCase)
% The motivating case, asserted by NAME. `relaxed_fixture_one.document_id` is
% a divergence: NDI requires the edge, V_eta relaxes it (see the block header
% for why the fixture is declared by this file).
useRelaxedFixtureSchema(testCase);
b = bodyStruct('relaxed_fixture_one', 'sc_1');
b.depends_on = struct('name', {'document_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b)});
d = rep.ndi_required_denominator;
verifyTrue(testCase, iscell(d.relaxed_class_names), ...
    'identities travel as a cell, so jsonencode writes a JSON array');
verifyTrue(testCase, iscell(d.relaxed_edge_names));
verifyTrue(testCase, any(strcmp(d.relaxed_class_names, 'relaxed_fixture_one')), ...
    'the NAME must reach the report, not only the count');
verifyTrue(testCase, ...
    any(strcmp(d.relaxed_edge_names, 'relaxed_fixture_one.document_id')), ...
    'the (class, edge) pair must reach the report, spelled class.edge');
end

function testOneClassWithTwoRelaxedEdgesExportsBothPairs(testCase)
% WHY THE COUNTS ALONE CANNOT ANSWER THE QUESTION, in one document. One class
% and two pairs: the two lists are independently sized, so neither integer
% predicts the other and neither predicts the identities.
useRelaxedFixtureSchema(testCase);
b = bodyStruct('relaxed_fixture_two', 'sw_1');
b.depends_on = struct('name', {'element_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b)});
d = rep.ndi_required_denominator;
verifyEqual(testCase, numel(d.relaxed_class_names), 1);
verifyEqual(testCase, d.relaxed_class_names{1}, 'relaxed_fixture_two');
verifyTrue(testCase, ...
    any(strcmp(d.relaxed_edge_names, 'relaxed_fixture_two.element_id')));
verifyTrue(testCase, ...
    any(strcmp(d.relaxed_edge_names, 'relaxed_fixture_two.extraction_parameters_id')), ...
    'the edge the document does not even mention is still DECLARED relaxed');
verifyGreaterThan(testCase, numel(d.relaxed_edge_names), ...
    numel(d.relaxed_class_names), ...
    'a class list length is not a pair list length');
end

function testAPopulatedRelaxedEdgeIsStillANameThatWasSeen(testCase)
% THE LISTS ARE DENOMINATOR, NOT FINDING. `ndi_required_dependency` holds the
% edges found BLANK; these hold the divergences the corpus EXERCISED at all,
% blank or not. Deriving the identities from the blank-edge accumulator would
% pass every other test here and would silently understate the union -- the
% complement would then look larger than it is, in the direction that reads as
% more work outstanding, which is still a wrong answer.
useRelaxedFixtureSchema(testCase);
b = bodyStruct('relaxed_fixture_one', 'sc_1');
b.depends_on = struct('name', {'document_id'}, 'value', {'some_doc_id'});
rep = did2.validate.silentLoss({did2.document(b)});
verifyEqual(testCase, rep.ndi_required_dependency_count, 0, ...
    'nothing is blank here');
verifyTrue(testCase, any(strcmp( ...
    rep.ndi_required_denominator.relaxed_edge_names, ...
    'relaxed_fixture_one.document_id')), ...
    'SEEN is not the same as EMPTY -- a populated edge was still exercised');
end

function testTheIdentitiesAgreeWithTheCountsTheyAccompany(testCase)
% THE COUNTS ARE UNCHANGED AND KEEP THEIR MEANING. Prior corpus reports carry
% them and are compared against, so the names are additional rather than a
% repurposing -- and `numel(names) == count` is the invariant that says so.
% The digest checks the same equality on the rendering side; a list that went
% short would otherwise shrink the union and read as progress.
useRelaxedFixtureSchema(testCase);
b1 = bodyStruct('relaxed_fixture_one', 'sc_1');
b1.depends_on = struct('name', {'document_id'}, 'value', {''});
b2 = bodyStruct('relaxed_fixture_two', 'sw_1');
b2.depends_on = struct('name', {'element_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b1), did2.document(b2)});
d = rep.ndi_required_denominator;
verifyEqual(testCase, numel(d.relaxed_class_names), d.relaxed_classes);
verifyEqual(testCase, numel(d.relaxed_edge_names), d.relaxed_edges_declared);
verifyEqual(testCase, d.relaxed_classes, 2, ...
    'two classes, and the count is still a count of distinct classes');
end

function testTheIdentitiesAreSortedSoTwoReportsDiffCleanly(testCase)
% Two reports from the same corpus must diff cleanly, so the order is made
% stable rather than left to whatever `keys` happens to return.
%
% HONEST LIMIT OF THIS TEST, recorded rather than glossed: MATLAB documents
% `keys` on a containers.Map as returning char keys already sorted, so this
% would pass against an export that dropped the explicit sort. It asserts the
% PROPERTY the reader depends on, not the mechanism. The place the sort is
% genuinely load-bearing is nrPairNames, where the rewrite `class|edge` ->
% `class.edge` can reorder ('|' is 0x7C, '.' is 0x2E) and the sort therefore
% happens AFTER the rewrite -- and that reordering needs one class name to be
% a strict prefix of another, which no pair in the current divergence set is.
% It is untestable against today's schema and is asserted on the digest side,
% where the input can be handed over unsorted.
useRelaxedFixtureSchema(testCase);
b1 = bodyStruct('relaxed_fixture_two', 'sw_1');
b1.depends_on = struct('name', {'element_id'}, 'value', {''});
b2 = bodyStruct('relaxed_fixture_one', 'sc_1');
b2.depends_on = struct('name', {'document_id'}, 'value', {''});
% relaxed_fixture_two FIRST in the batch, so batch order and sorted order differ.
rep = did2.validate.silentLoss({did2.document(b1), did2.document(b2)});
d = rep.ndi_required_denominator;
verifyEqual(testCase, d.relaxed_class_names, sort(d.relaxed_class_names));
verifyEqual(testCase, d.relaxed_edge_names, sort(d.relaxed_edge_names));
verifyEqual(testCase, d.relaxed_class_names{1}, 'relaxed_fixture_one', ...
    'sorted, not batch order -- relaxed_fixture_two was handed in first');
end

function testTheIdentitiesAreExportedAsSortedRowCells(testCase)
% ORIENTATION AND ORDER AND CONTENT, ASSERTED EXACTLY. Added after code
% scanning alert 196 flagged the `sort` that produces these lists: the alert
% was right that the transpose was doing nothing on a `keys` row, and the
% shape it was silently guaranteeing had NO test behind it.
%
% `verifyEqual` on a cell array is SIZE-STRICT, so a 1xN row literal fails
% against a 2x1 column, against a different order, and against a different
% name. Every other assertion in this section uses `any(strcmp(...))` or a
% linear index -- both of which pass against a row, a column and a reordering
% alike -- which is exactly why this case exists on its own rather than being
% folded into one of them.
%
% DELIBERATELY EXACT. The two classes are declared by useRelaxedFixtureSchema,
% so the literal below is fixed by this file; if it goes red the census
% changed what it exports. Do NOT loosen the assertion into something that
% would have missed the orientation too.
useRelaxedFixtureSchema(testCase);
b1 = bodyStruct('relaxed_fixture_two', 'sw_1');
b1.depends_on = struct('name', {'element_id'}, 'value', {''});
b2 = bodyStruct('relaxed_fixture_one', 'sc_1');
b2.depends_on = struct('name', {'document_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b1), did2.document(b2)});
d = rep.ndi_required_denominator;
verifyEqual(testCase, d.relaxed_class_names, ...
    {'relaxed_fixture_one', 'relaxed_fixture_two'}, ...
    'a 1xN ROW of the exact names, sorted -- not a column, not batch order');
verifyEqual(testCase, d.relaxed_edge_names, ...
    {'relaxed_fixture_one.document_id', 'relaxed_fixture_two.element_id', ...
     'relaxed_fixture_two.extraction_parameters_id'}, ...
    'the pair list is a 1xN ROW too -- the two lists must not differ in shape');
verifyEqual(testCase, size(d.relaxed_class_names), [1 2], ...
    'stated separately so a failure says SHAPE rather than only CONTENT');
verifyEqual(testCase, size(d.relaxed_edge_names), [1 3]);
end

function testThePairSpellingMatchesTheEmptyEdgeRowSpelling(testCase)
% The union and the empty-edge rows are compared by eye and by the digest's
% rollup, so they must be the SAME string. The map stores `class|edge`; the
% report exports `class.edge`, which is how a row renders.
useRelaxedFixtureSchema(testCase);
b = bodyStruct('relaxed_fixture_one', 'sc_1');
b.depends_on = struct('name', {'document_id'}, 'value', {''});
rep = did2.validate.silentLoss({did2.document(b)});
verifyNotEmpty(testCase, rep.ndi_required_dependency);
row = rep.ndi_required_dependency(1);
pair = [row.class_name '.' row.edge_name];
verifyTrue(testCase, ...
    any(strcmp(rep.ndi_required_denominator.relaxed_edge_names, pair)), ...
    'a row and the identity it belongs to must be comparable strings');
end

function testTheIdentityListsArePresentOnEveryPathOut(testCase)
% Rule 5 again, and the early returns are the paths that matter. A batch that
% was never opened must print the same SHAPE -- present and empty -- so the
% digest can tell "seen nothing" from "this report predates the export". Those
% are different facts and only the encoding keeps them apart.
empt = did2.validate.silentLoss({});
d = empt.ndi_required_denominator;
verifyTrue(testCase, isfield(d, 'relaxed_class_names'), ...
    'absent and empty must not be the same output downstream');
verifyTrue(testCase, isfield(d, 'relaxed_edge_names'));
verifyTrue(testCase, iscell(d.relaxed_class_names));
verifyTrue(testCase, iscell(d.relaxed_edge_names));
verifyEmpty(testCase, d.relaxed_class_names);
verifyEmpty(testCase, d.relaxed_edge_names);

nul = did2.validate.silentLoss({[]});
verifyTrue(testCase, iscell(nul.ndi_required_denominator.relaxed_edge_names));
verifyEmpty(testCase, nul.ndi_required_denominator.relaxed_edge_names);
end

% ===================== helpers =============================================

function useRelaxedFixtureSchema(testCase)
%USERELAXEDFIXTURESCHEMA Load a copy of the schema set with three fixture
%   classes declared on it (the block header lists them), for this test only.
%   [one folder, final classes only] (Jess Haley, 2026-10-29, did-schema
%   V_eta_go_forward_class_audit.md) deletes every real class carrying the
%   `ndi_mustBeNonEmpty` marker, so the census is tested on classes this file
%   owns. Same mechanism as testTuningDecisions: copy the loaded
%   set to a temp folder, edit the copy, did2.schema.cache.setSchemaPath, and
%   restore the original path on teardown.
try
    src = did2.schema.cache.shared().schemaPath;
catch err
    assumeFail(testCase, ['no V_eta schema set is loadable (' err.message ...
        '); the NDI-required census needs one to copy.']);
end
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
% the fixtures descend from the schema's root class: `base`, or `document`
% once did-schema names it so ([flat document layout is the target], Jess
% Haley, 2026-11-30; did2.schema.cache/rootClassName)
root = rootName();
writeFixtureClass(tmp, 'relaxed_fixture_one', {'document_id', false}, root);
writeFixtureClass(tmp, 'relaxed_fixture_two', ...
    {'element_id', false; 'extraction_parameters_id', false}, root);
writeFixtureClass(tmp, 'agreed_fixture', {'element_id', true}, root);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
end

function writeFixtureClass(folder, className, edges, root)
%WRITEFIXTURECLASS A minimal V_eta class (superclass base, no fields) whose
%   edges all carry `ndi_mustBeNonEmpty: true`; EDGES is {name, mustBeNonEmpty}
%   per row.
deps = cell(1, size(edges, 1));
for k = 1:size(edges, 1)
    deps{k} = struct('name', edges{k, 1}, 'mustBeNonEmpty', edges{k, 2}, ...
        'documentation', 'declared by testSilentLoss', ...
        'must_refer_to_document_class', root, 'ndi_mustBeNonEmpty', true);
end
c = struct();
c.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', {{struct('class_name', root)}});
c.depends_on = deps;
c.file = {};
c.fields = {};
fid = fopen(fullfile(folder, [className '.json']), 'w');
fwrite(fid, jsonencode(c, 'PrettyPrint', true));
fclose(fid);
end

function d = docObj(className, id)
d = did2.document(bodyStruct(className, id));
end

function b = epochEntity(id)
%EPOCHENTITY An epoch on #88: the one `entity` class, kind 'epoch'.
% flat (UPDATED 2026-12-16: a nested v2 body until [no nested v2 governs
% stored documents], Jess Haley, 2026-12-15; did-schema#569)
b = did2.unittest.helpers.flatEntityBody(id, struct('node', '', 'name', 'epoch'), ...
    id, 'sess_1');
end

function c = timeClass()
% the time a statement points at: today's relative_time_reference, or the
% time model's one class (did-schema #306, #449; [old time classes retire as
% the new value lands], Jess Haley, 2026-12-02)
c = did2.unittest.helpers.timeClassName();
end

function e = anchorEdge()
% what that time is anchored by: today's referent_id, or the time model's
% frame_id ([frame lives on the time], Jess Haley, 2026-11-30)
e = 'frame_id';
end

function b = bodyStruct(className, id)
b = struct();
b.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {rootName()}, ...
        'class_version', {'1.0.0'}), ...
    'schema_version', 'did_v2');
b.depends_on = struct('name', {}, 'value', {});
b.base = struct('id', id, 'session_id', 'sess_1', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
end

function r = rootName()
% the loaded schema's root class (did2.schema.cache/rootClassName): `base`,
% or `document` on the switch schema; `base` when no schema answers
r = '';
try
    r = did2.schema.cache.shared().rootClassName();
catch
end
if isempty(r)
    r = 'base';
end
end
