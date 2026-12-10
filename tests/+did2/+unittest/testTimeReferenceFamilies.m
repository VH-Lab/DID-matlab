function tests = testTimeReferenceFamilies
%TESTTIMEREFERENCEFAMILIES  Tests for did2.validate.timeReferenceFamilies --
%   the #52 EVIDENCE instrument: how many time references does one statement
%   carry, and what shapes occur when it carries more than one.
%
%   STATUS: WRITTEN WITHOUT MATLAB AND NOT EXECUTED LOCALLY. No MATLAB and no
%   Octave were available in the container this was written in, so nothing in
%   this file or in the function it tests has been run here. The quick gate
%   (test-migrators-quick.yml) is the first execution of both.
%
%   NEW FILE, deliberately. `testSilentLoss.m` and `testFamilyUniqueness.m` are
%   owned elsewhere and are not touched.
%
%   ------------------------------------------------------------------------
%   THE FIXTURES ARE COPIED FROM THE EMITTERS, NOT FROM A SCHEMA
%   ------------------------------------------------------------------------
%   The standing rule after migrators were found to have been written against
%   DID-schema's own V_alpha snapshot: build a fixture from what the WRITER
%   emits. Every body below is traced to a live emitter:
%
%     logicalObservation()    +did2/+convert/resolveValidIntervals.m
%                             (makeLogicalObservation) -- class
%                             `logical_observation` over {subject_observation,
%                             logical}, deps `subject_id` +
%                             `time_reference_1..N` numbered in the order given,
%                             base.name `migrated_valid_interval`. NOTE the
%                             emitter is DORMANT by team decision 2026-08-12
%                             (the array-with-a-time-axis model waits on
%                             `axes[]`), so this fixture is copied from
%                             preserved code that does not run in production.
%                             It is kept because the FAMILY-NUMBERING rule
%                             under test is about shape, not about traffic.
%     splitAnchorPair()       resolveValidIntervals.m (makeReference with an
%                             EMPTY duration) -- the
%                             Decision C disagreeing case: two `relative_reference`
%                             INSTANTS, each anchored to its own epoch document,
%                             base.name `migrated_valid_interval_anchor`.
%     nClockPair()            did2.convert.epochClockReferences:139-175
%                             -- one `relative_reference` per (clock, interval)
%                             pair, ALL anchored to the SAME epoch document,
%                             each carrying start AND duration, base.name
%                             `migrated_epoch_extent`.
%
%   The two multi-member shapes are therefore not invented: they are the only
%   two the tree can construct, and they differ on exactly the axes the shape
%   key reports.
%
%   ------------------------------------------------------------------------
%   WHAT THESE TESTS DO NOT ASSERT
%   ------------------------------------------------------------------------
%   NO ROLE NAME APPEARS ANYWHERE IN THIS FILE as an expected value. #52's role
%   vocabulary is a team decision; the instrument exists to supply the evidence
%   for it and the tests pin the evidence, not a naming. The shape labels that
%   ARE asserted (`clock=`, `relative_to=`, `extent=`) are field paths the schema
%   already declares, and testTheDiscriminatorLabelIsReadFromTheSchema pins that
%   they are read rather than typed.
%
%   ------------------------------------------------------------------------
%   THE ANTI-VACUITY DISCIPLINE
%   ------------------------------------------------------------------------
%   Almost every test asserts a DENOMINATOR alongside its count. An instrument
%   that stopped measuring reports zeros, and a suite that only ever asserts
%   "0 violations" goes green against it -- which is exactly how a partition
%   check in this repository was replaced with a constant and 76 tests stayed
%   green. testTheShapeTablePartitionsTheMultiReferenceStatements is built on a
%   batch where the partition is NON-TRIVIAL (two different shapes plus an
%   unshapeable one), so a constant cannot satisfy it.
%
%   ------------------------------------------------------------------------
%   THE MUTATION MATRIX -- MEASURED IN CI, NOT PREDICTED
%   ------------------------------------------------------------------------
%   A green suite proves nothing about a suite that cannot fail. No MATLAB was
%   available where this was written, so the mutations were run THROUGH CI: five
%   throwaway branches, one deliberate break each, one quick-gate run each. Every
%   run is quoted with its id so the claim is checkable rather than asserted.
%
%     BASELINE  run 31518220863 (b0fd606)
%               1041 run / 1041 passed / 0 FAILED / 0 incomplete
%
%     M1  trfShapeKey truncated to 5 chars, so every shape collapses to one row
%         run 31518666053  -> 1041 run, 1036 passed, 4 FAILED
%           testTheSplitAnchorAndNClockShapesAreDistinguishable
%           testAMixedAbsoluteAndRelativeFamilyIsItsOwnShape
%           testTheShapeTablePartitionsTheMultiReferenceStatements
%           testTheDiscriminatorLabelIsReadFromTheSchema
%
%     M2  an unresolvable referent stops incrementing nUnresolved, so a family
%         whose anchors are outside the batch is "shaped" from empty bodies
%         run 31518667609  -> 1 FAILED
%           testAnUnshapeableStatementIsCountedNeverGuessed
%         ONLY that one, which is the point: the partition still holds, so the
%         accounting test cannot see this and a dedicated test must.
%
%     M3  both vacuity flags forced false -- every zero reads as MEASURED
%         run 31518669835  -> 4 FAILED
%           testTheDenominatorsAndHeadlineExistOnAnEmptyBatch
%           testABatchWithNoStatementsReadsAsVACUOUSNotAsClean
%           testASingleReferenceIsTheWellDefinedCase
%           testAnUnshapeableStatementIsCountedNeverGuessed
%
%     M4  THE INSTRUMENT STOPS MEASURING: `bodies = {}` after the denominator is
%         set, so docs_inspected still prints and nothing is ever read
%         run 31518672214  -> 17 FAILED
%         Seventeen of the nineteen. The two that stay green are
%         testUnreadableDocumentsAreCountedNeverDropped (every document was
%         unreadable anyway) and testTheDenominatorsAndHeadlineExistOnAnEmptyBatch
%         (an empty batch returns before the mutated line) -- neither CAN detect
%         it, and saying which two is the honest form of the claim.
%
%     M5  the family filter stops restricting to TIME references, so
%         `derived_from_#` is counted as one
%         run 31518674401  -> 2 FAILED
%           testAStatementWithNoReferenceIsAMeasuredZeroNotAVacuousOne
%           testANonTimeFamilyContributesNothingNotEvenADenominator
%
%   `testBatchPassWiring/testCrossRepoDivergenceIsExactlyTheCheckedInTable` shows
%   as INCOMPLETE in all six runs. It is unrelated -- the NDI sibling checkout is
%   best-effort on this workflow -- and is named here so it is not read as fallout.
%
%   THE FIVE PROBE BRANCHES ARE STILL ON THE REMOTE, and the commit that added
%   this matrix said they were deleted. They are not: `git push --delete` returns
%   HTTP 403 from this environment, which permits creating and updating a ref and
%   not removing one. `claude/trf-mut1..5` exist in BOTH DID-matlab and DID-schema
%   (the sibling refs exist only because this workflow checks out did-schema at
%   the SAME branch name and fails outright when it is absent). They carry
%   deliberately broken code, are marked "do not merge" in their commit messages,
%   and someone with delete rights should remove all ten. The run ids above are
%   the durable record; nothing depends on the branches surviving.
%
%   Run with:  results = runtests('did2.unittest.testTimeReferenceFamilies');

%
%   DID-matlab #608: the tests that ran only on the old time shape (a
%   statement with several relative/absolute time references) are removed;
%   on the time model's schema a statement holds one time ([an interaction
%   has one time], [a directed relation has one time]), checked by
%   did2.unittest.testSilentLoss and testBuild/testEdgesAreCheckedAgainstTheChain.
%   Test names above that no longer exist in this file were among them.
tests = functiontests(localfunctions);
end

% ===================== denominators and vacuity ============================

function testTheDenominatorsAndHeadlineExistOnAnEmptyBatch(testCase)
% Operating rule 5 at the boundary: the denominator prints FIRST and
% UNCONDITIONALLY, including on the early return an empty batch takes.
rep = did2.validate.timeReferenceFamilies({});
verifyEqual(testCase, rep.docs_inspected, 0);
verifyEqual(testCase, rep.slots_examined, 0);
verifyEqual(testCase, rep.statements_with_reference, 0);
verifyEqual(testCase, rep.statements_multi_reference, 0);
verifyNotEmpty(testCase, rep.headline, ...
    'the headline carries the denominators and must exist on every path out');
verifyTrue(testCase, contains(rep.headline, 'DENOMINATOR'));
verifyTrue(testCase, rep.reference_census_vacuous);
verifyTrue(testCase, contains(rep.reference_census_vacuous_reason, 'VACUOUS'));
verifyTrue(testCase, rep.shape_census_vacuous);
end

function testABatchWithNoStatementsReadsAsVACUOUSNotAsClean(testCase)
% THE CENTRAL HONESTY TEST. A batch of documents that could not carry a time
% reference must not report "0 multi-reference statements" as though it had
% looked at any -- that is the all-zero census that read as a clean one for two
% days.
docs = {did2.document(bodyOf('subject', 'sub_1')), ...
        did2.document(bodyOf('subject', 'sub_2'))};
rep = did2.validate.timeReferenceFamilies(docs);
verifyEqual(testCase, rep.docs_inspected, 2);
verifyEqual(testCase, rep.docs_classified, 2, ...
    'both documents must have been classified -- otherwise this is not a measurement');
verifyEqual(testCase, rep.docs_declaring_family, 0);
verifyTrue(testCase, rep.reference_census_vacuous);
verifyTrue(testCase, contains(rep.reference_census_vacuous_reason, 'VACUOUS'));
verifyTrue(testCase, contains(rep.reference_census_vacuous_reason, 'says nothing'));
end

function testUnreadableDocumentsAreCountedNeverDropped(testCase)
% The denominator is what was HANDED IN. Taking it from the survivors is the
% defect vBodies exists to document.
rep = did2.validate.timeReferenceFamilies({[], []});
verifyEqual(testCase, rep.docs_inspected, 2);
verifyEqual(testCase, rep.docs_unreadable, 2);
verifyEqual(testCase, rep.docs_classified, 0);
end

function testAFlatDocumentIsIndexedByItsId(testCase)
% did-schema #414: a flat document holds its id at the top level, not in
% `base`. The referent lookup indexed `base.id` only, so on did-schema
% claude/flat-kind-cells DID-matlab's Test code (run 48536552203) indexed
% 823 of 20211116's 4516 pass-1 documents (the ones carried as v1), where
% did-schema main (run 48534501830) indexed 4516.
nested = bodyOf('subject', 'sub_1');
flat = rmfield(nested, 'base');
flat.id = 'sub_2';
rep = did2.validate.timeReferenceFamilies({did2.document(nested), did2.document(flat)});
verifyEqual(testCase, rep.docs_inspected, 2, 'the denominator');
verifyEqual(testCase, rep.docs_with_an_id, 2, 'both layouts are indexed');
end

% ===================== scope and schema-driven discovery ===================

function testTheDiscriminatorLabelIsReadFromTheSchema(testCase)
% The shape label for the discriminator is the LAST SEGMENT of the family's
% declared `referent_unique_by`, not a word typed into the instrument. Read the
% declaration out of the same cache the instrument uses and assert the key
% follows it, so a schema rename cannot leave a stale label behind.
uniqueBy = declaredUniqueBy('interaction');
assumeNotEmpty(testCase, uniqueBy, ...
    'interaction declares no referent_unique_by in this schema set');
% A composite key ([device clocks on one epoch]) is read as its paths joined
% by '+'; the FIRST path is the discriminator this test is about.
paths = strsplit(uniqueBy, '+');
parts = strsplit(paths{1}, '.');
expected = [parts{end} '='];
docs = statementWithReferences('vo_split', splitAnchorPair());
rep = did2.validate.timeReferenceFamilies(docs);
verifyEqual(testCase, numel(rep.shape), 1);
verifyTrue(testCase, contains(rep.shape(1).shape_key, expected), ...
    sprintf('shape key "%s" must label the discriminator "%s" as declared', ...
        rep.shape(1).shape_key, uniqueBy));
end

function testTheAuditNeverRaises(testCase)
% A report-only census must never be able to break a migration.
verifyWarningFree(testCase, @() did2.validate.timeReferenceFamilies({[]}));
verifyWarningFree(testCase, @() did2.validate.timeReferenceFamilies(struct([])));
verifyWarningFree(testCase, @() did2.validate.timeReferenceFamilies({}));
b = logicalObservation('vo_bad', {});
b.depends_on(end+1) = struct('name', 'time_reference_id', 'value', 'nope');
verifyWarningFree(testCase, ...
    @() did2.validate.timeReferenceFamilies({did2.document(b)}));
b2 = bodyOf('a_class_that_does_not_exist', 'x_1');
rep = did2.validate.timeReferenceFamilies({did2.document(b2)});
verifyEqual(testCase, rep.docs_inspected, 1);
verifyGreaterThanOrEqual(testCase, rep.docs_classified, 1);
end

% ===================== fixtures ============================================
%
% EVERY BODY BELOW IS TRACED TO A LIVE EMITTER -- see the file header. Nothing
% here is composed from a V_eta schema or from a docstring.

function docs = statementWithReferences(stmtId, refs)
%STATEMENTWITHREFERENCES An `observation` wired to REFS as repeated
%   `time_reference_id` edges (#88, T15), followed by the reference documents
%   themselves. The edges carry one name, so the order given is the ONLY thing
%   distinguishing the members -- which is #52.
b = logicalObservation(stmtId, refs);
docs = {did2.document(b)};
for k = 1:numel(refs)
    docs{end+1} = did2.document(refs{k}); %#ok<AGROW>
end
end

function b = logicalObservation(stmtId, refs)
%LOGICALOBSERVATION A validity statement on #88: an `observation` of an entity
%   (the `logical_observation` class was retired, #73 item 52). Only the class,
%   the edges and the base block matter to the instrument.
b = bodyOf('observation', stmtId);
b.document_class.superclasses = struct( ...
    'class_name',    {'interaction'}, 'class_version', {'1.0.0'});
b.base.name = 'migrated_valid_interval';
deps = struct('name', {'entity_id'}, 'value', {'element_sub_1'});
for k = 1:numel(refs)
    deps(end+1) = struct('name', 'time_reference_id', ...
        'value', refs{k}.base.id); %#ok<AGROW>
end
b.depends_on = deps;
b.statement = struct( ...
    'variable', struct('node', '', 'name', 'data validity'));
b.interaction = struct('method', struct('term', struct('node', '', 'name', 'curation')));
end

function refs = splitAnchorPair()
%SPLITANCHORPAIR resolveValidIntervals.m -- Decision C's DISAGREEING
%   case. Two `relative_reference` INSTANTS (start, no duration) on the SAME
%   clock, each anchored to a DIFFERENT epoch document. This is the branch the
%   signed model predicts never fires; the pass counts it as
%   `split_anchor_intervals`.
refs = { relativeReference('ref_s0', 'dev_local_time', 'ep_a', 10, []), ...
         relativeReference('ref_s1', 'dev_local_time', 'ep_b', 45, []) };
for k = 1:numel(refs)
    refs{k}.base.name = 'migrated_valid_interval_anchor';
end
end

function r = relativeReference(refId, clockName, anchorId, startSeconds, durationSeconds)
%RELATIVEREFERENCE resolveValidIntervals.m:787-816 (makeReference) and
%   did2.convert.epochClockReferences.m:139-175, which build the identical body. An EMPTY
%   DURATIONSECONDS is an INSTANT -- `duration` is not written at all, which is
%   how the split case says "a point, not a span".
r = bodyOf('relative_time_reference', refId);
r.document_class.class_version = '2.2.0';
r.document_class.superclasses = struct('class_name', {'time_reference'}, ...
    'class_version', {'4.0.0'});
r.depends_on = struct('name', {'referent_id'}, 'value', {anchorId});
value = struct('clock', struct('node', '', 'name', clockName), ...
    'start', durationCell(startSeconds));
if ~isempty(durationSeconds)
    value.duration = durationCell(durationSeconds);
end
r.relative_time_reference = struct('value', value);
end

function c = durationCell(seconds)
%DURATIONCELL The T14 one-`value` duration cell, resolveValidIntervals.m:782-786.
c = struct('seconds', double(seconds));
end

function b = bodyOf(className, id)
b = struct();
b.document_class = struct('class_name', className, 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'base'}, 'class_version', {'1.0.0'}), ...
    'schema_version', 'did_v2');
b.depends_on = struct('name', {}, 'value', {});
b.base = struct('id', id, 'session_id', 'sess_1', 'name', id, ...
    'datestamp', '2024-06-01T12:00:00.000Z');
end

function uq = declaredUniqueBy(className)
%DECLAREDUNIQUEBY The `referent_unique_by` the SCHEMA declares for the
%   time-reference family of CLASSNAME, read from the same cache the instrument
%   reads. '' when the class or the key is absent.
uq = '';
try
    c = did2.schema.cache.shared().getClass(className);
catch
    return;
end
if ~isfield(c, 'depends_on'); return; end
deps = c.depends_on;
if isstruct(deps)
    items = num2cell(deps(:)');
elseif iscell(deps)
    items = deps(:)';
else
    return;
end
for k = 1:numel(items)
    d = items{k};
    if ~isstruct(d) || ~isfield(d, 'name'); continue; end
    isMultiple = isfield(d, 'multiple') && islogical(d.multiple) && d.multiple;
    if ~contains(char(d.name), '#') && ~isMultiple; continue; end
    if isfield(d, 'referent_unique_by') && ~isempty(d.referent_unique_by)
        uq = d.referent_unique_by;
        if iscell(uq) || (isstring(uq) && ~isscalar(uq))
            % a composite key ([device clocks on one epoch]): the paths
            % joined by '+', as the instrument reads them
            uq = strjoin(cellstr(uq), '+');
        end
        uq = char(uq);
        return;
    end
end
end
