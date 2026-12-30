function tests = testWholeBatchRoundTrip
%TESTWHOLEBATCHROUNDTRIP did2.convert.roundtrip.wholeBatch: a migrated batch's
%   FINAL documents back to v1, source by source, and the whole-batch id check.
%
%   Decided by Jess Haley, 2026-10-27 (did-schema
%   V_eta_go_forward_class_audit.md): [whole-batch round trip] ("one test takes
%   a migrated corpus's FINAL V2 batch (after every batch pass ...) back to v1
%   and compares it with the original") and [every v1 id survives] ("a
%   whole-batch id check"). The corpus driver
%   (did2.unittest.helpers.runCorpusDiscovery) runs it on every corpus after
%   every batch pass and writes the report; these tests drive it on a small
%   batch, and break the batch ON PURPOSE to show each count can move (a check
%   that cannot fail proves nothing).
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
end

function testACleanBatchRoundTripsWholeWithItsDenominators(testCase)
[bodies, result] = cleanBatch();
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_inspected, 3);
verifyEqual(testCase, r.final_documents, numel(result.migrated));
verifyEqual(testCase, r.sources_quarantined, 0);
verifyEqual(testCase, r.ids_kept, 3, 'every v1 id survives');
verifyEqual(testCase, r.ids_lost, 0);
verifyEqual(testCase, r.sources_compared, 3);
verifyEqual(testCase, r.sources_ok, 3, describe(r));
verifyEqual(testCase, r.sources_changed_by_batch_pass, 0);
verifyEqual(testCase, r.sources_no_inverse, 0);
verifyTrue(testCase, r.ok, describe(r));
end

function testEverySourceNotComparedIsCountedUnderOneReason(testCase)
% DID-matlab #536: on Soph run 45870909504, shard 2 printed "compared 15868"
% of 17184 sources and nothing on the line named the other 1,316 (they were
% NOT MIGRATED BY A DECISION, [orphaned response settings are an accepted
% loss]; that reason is tested in testRawV1RoundTripStimulusResponse). Every
% source the loop does not compare is now counted under one reason, and
% sources_unaccounted closes the sum. Each case breaks the batch ON PURPOSE.
% CONTROL: a clean batch compares every source and leaves no reason counted.
[bodies, result] = cleanBatch();
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_compared, 3, describe(r));
verifyEqual(testCase, r.sources_not_migrated_by_decision, 0);
verifyEqual(testCase, r.sources_became_nothing, 0);
verifyEqual(testCase, r.sources_without_row, 0);
verifyEqual(testCase, r.source_rows_out_of_range, 0);
verifyEqual(testCase, r.sources_unaccounted, 0);
% a source its migrator turned into no document
[bodies, result] = cleanBatch();
k = find(strcmp({result.source_outputs.id}, 'wb_subj_3'));
result.source_outputs(k).output_ids = {};
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_compared, 2, describe(r));
verifyEqual(testCase, r.sources_became_nothing, 1);
verifyEqual(testCase, r.sources_unaccounted, 0);
% a source no source_outputs row names
[bodies, result] = cleanBatch();
k = find(strcmp({result.source_outputs.id}, 'wb_subj_2'));
result.source_outputs(k) = [];
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_compared, 2, describe(r));
verifyEqual(testCase, r.sources_without_row, 1);
verifyEqual(testCase, r.source_rows_out_of_range, 0);
verifyEqual(testCase, r.sources_unaccounted, 0);
% a row whose input_index names no source: the row is counted, and so is
% the source it no longer names
[bodies, result] = cleanBatch();
k = find(strcmp({result.source_outputs.id}, 'wb_subj_1'));
result.source_outputs(k).input_index = numel(bodies) + 1;
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_compared, 2, describe(r));
verifyEqual(testCase, r.source_rows_out_of_range, 1);
verifyEqual(testCase, r.sources_without_row, 1);
verifyEqual(testCase, r.sources_unaccounted, 0);
end

function testAnUncarriedSourceFailsTheRunAndNamesItsClass(testCase)
% Decided by Jess Haley, 2026-11-30 [uncarried sources fail the run]
% (did-schema did_v2_go_forward_class_audit.md), extending [unaccounted source
% fails the run]: a whole-batch round trip fails the run when any of
% sources_still_quarantined, sources_became_nothing or sources_without_row is
% above 0, and each has a by-class breakdown so that a failure names its
% classes and a few ids. did2.convert.roundtrip.requireSourcesCarried raises
% 'did2:convert:sourcesNotCarried'; the corpus drivers make it fatal. Each
% case breaks the batch ON PURPOSE.
% CONTROL: a clean batch, all three 0, passes, and no class is listed.
[bodies, result] = cleanBatch();
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_still_quarantined, 0);
verifyEqual(testCase, r.sources_became_nothing, 0);
verifyEqual(testCase, r.sources_without_row, 0);
for stem = {'still_quarantined', 'became_nothing', 'without_row'}
    verifyEmpty(testCase, fieldnames(r.([stem{1} '_by_class'])), stem{1});
    verifyEmpty(testCase, fieldnames(r.([stem{1} '_ids_by_class'])), stem{1});
end
verifyEmpty(testCase, notCarriedMessage(r), 'all three 0: the run does not fail');
% STILL QUARANTINED: pass 1 deferred it and no final document holds its id
[bodies, result] = cleanBatch();
k = find(strcmp({result.source_outputs.id}, 'wb_subj_1'));
result.source_outputs(k).done = false;
result.source_outputs(k).id = '';
result.source_outputs(k).class_name = '';
result.source_outputs(k).output_ids = {};
keep = true(1, numel(result.migrated));
for j = 1:numel(result.migrated)
    keep(j) = ~strcmp(char(did2.document.idOf(result.migrated{j})), 'wb_subj_1');
end
result.migrated = result.migrated(keep);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_still_quarantined, 1);
verifyEqual(testCase, r.still_quarantined_by_class, struct('subject', 1), ...
    'its class is read from the v1 body');
verifyEqual(testCase, r.still_quarantined_ids_by_class, struct('subject', {{'wb_subj_1'}}));
verifyError(testCase, @() did2.convert.roundtrip.requireSourcesCarried(r), ...
    'did2:convert:sourcesNotCarried');
msg = notCarriedMessage(r);
verifySubstring(testCase, msg, 'of 3 inspected');
verifySubstring(testCase, msg, 'sources_still_quarantined (still quarantined) 1');
verifySubstring(testCase, msg, 'subject 1 (e.g. wb_subj_1)');
verifyFalse(testCase, contains(msg, 'sources_became_nothing'), msg);
verifyFalse(testCase, contains(msg, 'sources_without_row'), msg);
% BECAME NOTHING: its migrator wrote no document
[bodies, result] = cleanBatch();
k = find(strcmp({result.source_outputs.id}, 'wb_subj_3'));
result.source_outputs(k).output_ids = {};
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_became_nothing, 1);
verifyEqual(testCase, r.became_nothing_by_class, struct('subject', 1));
verifyEqual(testCase, r.became_nothing_ids_by_class, struct('subject', {{'wb_subj_3'}}));
verifyError(testCase, @() did2.convert.roundtrip.requireSourcesCarried(r), ...
    'did2:convert:sourcesNotCarried');
msg = notCarriedMessage(r);
verifySubstring(testCase, msg, 'sources_became_nothing (became nothing) 1');
verifySubstring(testCase, msg, 'subject 1 (e.g. wb_subj_3)');
verifyFalse(testCase, contains(msg, 'sources_still_quarantined'), msg);
% WITHOUT A ROW: no source_outputs row names it (the class from the v1 body)
[bodies, result] = cleanBatch();
k = find(strcmp({result.source_outputs.id}, 'wb_subj_2'));
result.source_outputs(k) = [];
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_without_row, 1);
verifyEqual(testCase, r.without_row_by_class, struct('subject', 1));
verifyEqual(testCase, r.without_row_ids_by_class, struct('subject', {{'wb_subj_2'}}));
verifyError(testCase, @() did2.convert.roundtrip.requireSourcesCarried(r), ...
    'did2:convert:sourcesNotCarried');
msg = notCarriedMessage(r);
verifySubstring(testCase, msg, 'sources_without_row (no source row) 1');
verifySubstring(testCase, msg, 'subject 1 (e.g. wb_subj_2)');
% a source with no v1 id is named by its input position
bodies{2}.base.id = '';
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.without_row_ids_by_class, struct('subject', {{'<input 2>'}}));
verifySubstring(testCase, notCarriedMessage(r), 'subject 1 (e.g. <input 2>)');
% MORE THAN 5 of a class: 5 ids named, the rest counted
[bodies, result] = cleanBatch();
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
r.sources_became_nothing = 7;
r.became_nothing_by_class = struct('subject', 7);
r.became_nothing_ids_by_class = struct('subject', {{'a', 'b', 'c', 'd', 'e'}});
verifySubstring(testCase, notCarriedMessage(r), ...
    'subject 7 (e.g. a, b, c, d, e (and 2 more))');
end

function msg = notCarriedMessage(r)
% the message requireSourcesCarried raises ('' when it raises none)
msg = '';
try
    did2.convert.roundtrip.requireSourcesCarried(r);
catch err
    msg = err.message;
end
end

function testALostIdFailsTheRunAndNamesItsClass(testCase)
% did-schema #571: [every v1 id survives] (Decided by Jess Haley, 2026-10-27)
% was printed but not asserted by the corpus drivers, so Soph run 50312020111
% passed with 29 ids lost on shard 0. did2.convert.roundtrip.requireIdsKept
% raises 'did2:convert:idsLost'; the corpus drivers make it fatal. The batch
% is broken ON PURPOSE.
% CONTROL: a clean batch loses no id, and the run does not fail.
[bodies, result] = cleanBatch();
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.ids_lost, 0);
verifyEmpty(testCase, idsLostMessage(r), 'no id lost: the run does not fail');
% LOST: a batch pass removed the document holding wb_subj_2's id
keep = true(1, numel(result.migrated));
for k = 1:numel(result.migrated)
    keep(k) = ~strcmp(char(did2.document.idOf(result.migrated{k})), 'wb_subj_2');
end
result.migrated = result.migrated(keep);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.ids_lost, 1);
verifyError(testCase, @() did2.convert.roundtrip.requireIdsKept(r), ...
    'did2:convert:idsLost');
msg = idsLostMessage(r);
verifySubstring(testCase, msg, 'of 3 source(s) inspected');
verifySubstring(testCase, msg, 'ids_lost 1: subject 1 (e.g. wb_subj_2)');
% MORE THAN 10: 10 ids named, the rest counted
r.ids_lost = 12;
r.ids_lost_by_class = struct('subject', 12);
r.ids_lost_ids = arrayfun(@(k) sprintf('id%02d', k), 1:12, 'UniformOutput', false);
msg = idsLostMessage(r);
verifySubstring(testCase, msg, 'id10 (and 2 more)');
verifyFalse(testCase, contains(msg, 'id11'), msg);
% A RELEASED OR ACCEPTED LOSS IS NOT ids_lost: only ids_lost is read
r.ids_lost = 0;
r.ids_released = 3;
r.ids_accepted_lost = 2;
verifyEmpty(testCase, idsLostMessage(r), 'released and accepted losses do not fail the run');
end

function msg = idsLostMessage(r)
% the message requireIdsKept raises ('' when it raises none)
msg = '';
try
    did2.convert.roundtrip.requireIdsKept(r);
catch err
    msg = err.message;
end
end

function testTheResultRecordsWhatEachSourceBecame(testCase)
[~, result] = cleanBatch();
rows = result.source_outputs;
verifyEqual(testCase, numel(rows), 3);
verifyEqual(testCase, {rows.id}, {'wb_subj_1', 'wb_subj_2', 'wb_subj_3'});
verifyEqual(testCase, [rows.carried], [false false true]);
for k = 1:3
    verifyTrue(testCase, any(strcmp(rows(k).output_ids, rows(k).id)), rows(k).id);
end
end

function testADocumentABatchPassChangedIsReported(testCase)
% a batch pass that edits a document in place (here: a different local id)
% is caught by the per-class inverse on the final batch
[bodies, result] = cleanBatch();
for k = 1:numel(result.migrated)
    s = result.migrated{k}.toStruct();
    if strcmp(char(did2.document.idOf(s)), 'wb_subj_1')
        if isfield(s, 'entity')   % nested: the entity block; flat: the top level
            s.entity.local_identifier = 'someone else';
        else
            s.local_identifier = 'someone else';
        end
        result.migrated{k} = did2.document(s);
    end
end
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.failures_total, 1);
verifyEqual(testCase, r.failures(1).source_id, 'wb_subj_1');
verifyTrue(testCase, any(strcmp(r.failures(1).lost, 'subject.local_identifier')), describe(r));
verifyFalse(testCase, r.ok);
end

function testADocumentABatchPassRemovedLosesTheIdAndIsCounted(testCase)
% a batch pass that replaced a source's document: its id no longer survives,
% and the source is counted as changed by a pass (no inverse yet), not compared
[bodies, result] = cleanBatch();
keep = true(1, numel(result.migrated));
for k = 1:numel(result.migrated)
    keep(k) = ~strcmp(char(did2.document.idOf(result.migrated{k})), 'wb_subj_2');
end
result.migrated = result.migrated(keep);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.ids_lost, 1);
verifyEqual(testCase, r.ids_lost_ids, {'wb_subj_2'});
verifyEqual(testCase, r.sources_changed_by_batch_pass, 1);
verifyEqual(testCase, r.sources_compared, 2);
verifyFalse(testCase, r.ok);
end

function testASourceALaterPassResolvedIsIdCheckedAndCompared(testCase)
% pass 1 defers some sources (a stimulus_bath whose element it cannot read)
% and a later pass puts a document under the v1 id (resolveDeferredBaths);
% the report id-checks and compares it, and counts it apart. A source no
% final document holds stays quarantined.
[bodies, result] = cleanBatch();
k = find(strcmp({result.source_outputs.id}, 'wb_subj_1'));
% as pass 1 leaves a deferred source: not done, and neither its id nor its
% class recorded (v1_to_v2 records them only when the body migrates)
result.source_outputs(k).done = false;
result.source_outputs(k).id = '';
result.source_outputs(k).class_name = '';
result.source_outputs(k).output_ids = {};
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_quarantined, 1);
verifyEqual(testCase, r.sources_resolved_by_batch_pass, 1);
verifyEqual(testCase, r.sources_still_quarantined, 0);
verifyTrue(testCase, isfield(r.resolved_by_batch_pass_by_class, 'subject'), ...
    'its class is read from the v1 body');
verifyEqual(testCase, r.ids_kept, 3);
verifyEqual(testCase, r.sources_compared, 3);
verifyEqual(testCase, r.sources_ok, 3, describe(r));
% its document gone: still quarantined, neither id-checked nor compared
keep = true(1, numel(result.migrated));
for j = 1:numel(result.migrated)
    keep(j) = ~strcmp(char(did2.document.idOf(result.migrated{j})), 'wb_subj_1');
end
result.migrated = result.migrated(keep);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_still_quarantined, 1);
verifyEqual(testCase, r.sources_resolved_by_batch_pass, 0);
verifyEqual(testCase, r.ids_kept, 2);
verifyEqual(testCase, r.sources_compared, 2);
end

function testAnIdADecisionReleasesIsCountedApartFromLost(testCase)
% [a rebuilt document may lose its id] (Jess Haley, 2026-10-27): a source of a
% listed class (here daqreader_mfdaq_epochdata_ingested, [segment length is
% the time chunk], 2026-10-29) whose documents are gone and whose id nothing
% references is RELEASED, not lost; the same source with a referrer is lost
[bodies, result] = cleanBatch();
k = find(strcmp({result.source_outputs.id}, 'wb_subj_2'));
result.source_outputs(k).class_name = 'daqreader_mfdaq_epochdata_ingested';
% every document of the source is gone: the entity, and, where the migration
% writes it (did2.convert.writesParticipation), the subject's "participates
% in" relation ([every subject states its session]), which would otherwise
% reference the id
gone = cellstr(result.source_outputs(k).output_ids);
keep = true(1, numel(result.migrated));
for j = 1:numel(result.migrated)
    keep(j) = ~any(strcmp(char(did2.document.idOf(result.migrated{j}.toStruct())), ...
        [{'wb_subj_2'}, gone]));
end
result.migrated = result.migrated(keep);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.ids_released, 1);
verifyTrue(testCase, isfield(r.ids_released_by_class, 'daqreader_mfdaq_epochdata_ingested'));
verifyEqual(testCase, r.ids_lost, 0);
verifyEqual(testCase, r.sources_changed_by_batch_pass, 1, 'its round trip is still not measured');
verifyFalse(testCase, r.ok);
% a final document that references it: the id is lost, not released
s1 = result.migrated{1}.toStruct();
s1.depends_on = struct('name', 'archive_id', 'value', 'wb_subj_2');
result.migrated{1} = did2.document(s1);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.ids_released, 0);
verifyEqual(testCase, r.ids_lost, 1);
end

function testADocumentNoSourceBecameIsCountedUnattributed(testCase)
[bodies, result] = cleanBatch();
extra = result.migrated{1}.toStruct();
extra.base.id = 'wb_minted_by_a_pass';
result.migrated{end+1} = did2.document(extra);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.unattributed_documents, 1);
end

function testAResultWithoutSourceOutputsIsRefused(testCase)
[bodies, result] = cleanBatch();
result = rmfield(result, 'source_outputs');
verifyError(testCase, @() did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result), ...
    'did2:convert:roundtrip:noSourceOutputs');
end

function testAPassthroughStillUnchangedIsStoredAsItsV1Source(testCase)
% an ontologyTableRow is carried by pass 1 unchanged, as every row is
% ([table rows carried as v1], Jess Haley, 2026-10-30); still unchanged at the
% end, the pipeline stores its v1 source
% (ndi.migrate.internal.carryUnchangedAsV1), which is what is compared
[bodies, result] = cleanBatch();
bodies{end+1} = tableRow('wb_row_1');
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
verifyTrue(testCase, any(strcmp({result.passthrough.id}, 'wb_row_1')), ...
    'pass 1 records the row as passed through');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.sources_compared, 4);
verifyEqual(testCase, r.sources_ok, 4, describe(r));
verifyGreaterThanOrEqual(testCase, r.sources_stored_as_v1, 1);
% UPDATED 2026-10-30: the row reads raw v1 ([migrators read raw v1], Jess
% Haley, 2026-10-26; did2.convert.rawV1Classes), so pass 1 names its class as
% v1 writes it, `ontologyTableRow`, not universalRenames' `ontology_table_row`
verifyTrue(testCase, isfield(r.stored_as_v1_by_class, 'ontologyTableRow'), ...
    'the row is counted as stored as its v1 source');
verifyEqual(testCase, r.sources_no_inverse, 0);
end

function testAPassthroughALaterStepChangedIsNotStoredAsV1(testCase)
% the same row, changed after pass 1: it is no longer stored as its v1 source,
% so it is compared as it is, and the run is not ok.
% UPDATED for [table rows carried as v1] (Jess Haley, 2026-10-30): this
% expected `sources_no_inverse == 1`. Pass 1 used to pass the row through
% silently, stamped did_v2, so did2.convert.roundtrip.check looked for an
% ontology_table_row inverse, found none, and counted NO INVERSE. Every row
% is now CARRIED (noted carry-026), and v1_to_v2 stamps a carried body
% 'did_v1' at once, so check compares that body directly with its v1 source
% (its CARRIED branch). The later change is therefore seen as a FAILED round
% trip of this one source, not hidden: the three subjects still round trip,
% and nothing is counted without an inverse.
[bodies, result] = cleanBatch();
bodies{end+1} = tableRow('wb_row_1');
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
for k = 1:numel(result.migrated)
    s = result.migrated{k}.toStruct();
    if strcmp(char(did2.document.idOf(s)), 'wb_row_1')
        s.base.name = 'changed by a later step';
        result.migrated{k} = did2.document(s);
    end
end
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
% the class as v1 writes it: the row reads raw v1 since 2026-10-30
verifyFalse(testCase, isfield(r.stored_as_v1_by_class, 'ontologyTableRow'));
verifyEqual(testCase, r.sources_no_inverse, 0);
verifyEqual(testCase, r.sources_compared, 4);
verifyEqual(testCase, r.sources_ok, 3, 'the changed row does not round trip');
verifyEqual(testCase, r.failures_total, 1);
verifyTrue(testCase, isfield(r.failures_by_class, 'ontologyTableRow'), ...
    'the failure is the changed row');
verifyFalse(testCase, r.ok);
end

function testAFailureSampleNamesTheLostValues(testCase)
[bodies, result] = cleanBatch();
for k = 1:numel(result.migrated)
    s = result.migrated{k}.toStruct();
    if strcmp(char(did2.document.idOf(s)), 'wb_subj_1')
        if isfield(s, 'entity')   % nested: the entity block; flat: the top level
            s.entity.local_identifier = 'someone else';
        else
            s.local_identifier = 'someone else';
        end
        result.migrated{k} = did2.document(s);
    end
end
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyNotEmpty(testCase, r.failures(1).lost_values);
verifyTrue(testCase, any(contains(r.failures(1).lost_values, 'someone else')), ...
    strjoin(r.failures(1).lost_values, ' | '));
end

function testAnIngestedManifestRoundTripsThroughItsDecomposition(testCase)
% resolveEpochProbemap decomposes the epoch file list's probe map into
% statements no source became; the inverse reads them from the whole batch.
% UPDATED 2026-12-29 for [ingested epochs keep their source files] (Jess
% Haley, 2026-12-29, did-schema docs/plans/did_v2_go_forward_class_audit.md):
% the list was renamed to an ingestion_manifest, which kept its id; no
% manifest is written now. The list RETIRES, its file a by-location body of
% the epoch, and the round trip rebuilds it from the documents the pass
% recorded it became (that body, the epoch, the rig device) and the batch:
% it is COMPARED (not counted CHANGED BY A BATCH PASS) and round trips,
% and its id is released, not lost (Proposed, not decided: [a rebuilt
% document may lose its id] applied to epochfiles_ingested).
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = '41268b6f5c6a3d4e_00000000000000b2';
bodies = {sessionV1('wb_sess_doc', sid), subjectV1('wb_spec', sid, 'L'), ...
    elementV1('wb_probe', sid, 'p', 1, 'n-trode', 'wb_spec'), ...
    daqsystemV1('wb_daq', sid, 'intan1', 'wb_nav'), ...
    manifestV1('wb_efi', sid, 't0001', 'wb_nav', ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'p\t1\tn-trode\tintan1:ai27-28,45;di0-2\tL\n']))};
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
verifyEqual(testCase, [rep.manifests_renamed, rep.epochfiles_retired], [0 1], ...
    'no manifest is written; the list retires');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyFalse(testCase, isfield(r.changed_by_class, 'epochfiles_ingested'), describe(r));
verifyFalse(testCase, isfield(r.no_inverse_by_class, 'epochfiles_ingested'), describe(r));
verifyFalse(testCase, isfield(r.failures_by_class, 'epochfiles_ingested'), describe(r));
verifyTrue(testCase, isfield(r.compared_after_batch_pass_by_class, 'epochfiles_ingested'), ...
    ['the retired list was not compared: ' describe(r)]);
verifyEqual(testCase, r.compared_after_batch_pass_by_class.epochfiles_ingested, 1);
verifyTrue(testCase, isfield(r.ids_released_by_class, 'epochfiles_ingested'), describe(r));
verifyEqual(testCase, r.ids_lost, 0, describe(r));
end

function testARetiredListWhoseFileIsChangedDoesNotRoundTrip(testCase)
% CONTROL for the test above: the rebuilt list's files are read from the
% by-location bodies, so a v1 list naming another file than its body records
% fails the comparison (the round trip does not just echo the v1 list)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = '41268b6f5c6a3d4e_00000000000000b9';
bodies = {sessionV1('wb_x_sess_doc', sid), subjectV1('wb_x_spec', sid, 'L'), ...
    elementV1('wb_x_probe', sid, 'p', 1, 'n-trode', 'wb_x_spec'), ...
    daqsystemV1('wb_x_daq', sid, 'intan1', 'wb_x_nav'), ...
    manifestV1('wb_x_efi', sid, 't0001', 'wb_x_nav', ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'p\t1\tn-trode\tintan1:ai27-28,45;di0-2\tL\n']))};
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
assertEqual(testCase, rep.epochfiles_retired, 1, 'premise: the list retires');
k = find(cellfun(@(b) strcmp(b.document_class.class_name, 'epochfiles_ingested'), bodies));
bodies{k}.epochfiles_ingested.files{2} = '/data/t0001/another.rhd';
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyTrue(testCase, isfield(r.failures_by_class, 'epochfiles_ingested'), describe(r));
end

function testAClockMappingOnRetiredListsRebuildsTheirProbeMaps(testCase)
% A measured clock mapping between two rigs on one ingested epoch (Soph's
% shape): epochMint folds it into a clock_alignment, and each end's v1
% `epochprobemap` is the probe map of that rig's epoch file list. Since
% [ingested epochs keep their source files] (Jess Haley, 2026-12-29) the
% lists RETIRE and no ingestion_manifest is stored; wholeBatch reads the
% manifest each would have been back into the batch index, with no id (its
% id is released). On V2 901937b7 the mapping inverse took only documents
% with an id from that index, so both ends rebuilt an empty probe map (Soph
% test-soph-corpus run 52714248946: every converted syncrule_mapping lost
% epochnode_a.epochprobemap and epochnode_b.epochprobemap).
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = '41268b6f5c6a3d4e_00000000000000c1';
pmA = sprintf('name\treference\ttype\tdevicestring\tsubjectstring\np\t1\tn-trode\tintan1:ai1-2\tL\n');
pmB = sprintf('name\treference\ttype\tdevicestring\tsubjectstring\nq\t1\tn-trode\tintan2:ai3\tL\n');
efiB = manifestV1('wb_m_efi2', sid, 't0001', 'wb_m_nav2', pmB);
efiB.epochfiles_ingested.files{2} = '/data/t0001/b.rhd';
bodies = {sessionV1('wb_m_sess_doc', sid), subjectV1('wb_m_spec', sid, 'L'), ...
    elementV1('wb_m_p', sid, 'p', 1, 'n-trode', 'wb_m_spec'), ...
    elementV1('wb_m_q', sid, 'q', 1, 'n-trode', 'wb_m_spec'), ...
    daqsystemV1('wb_m_daq1', sid, 'intan1', 'wb_m_nav1'), ...
    daqsystemV1('wb_m_daq2', sid, 'intan2', 'wb_m_nav2'), ...
    manifestV1('wb_m_efi1', sid, 't0001', 'wb_m_nav1', pmA), efiB, ...
    filematchRuleV1('wb_m_rule', sid)};
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
mapping = mappingV1('wb_m_map', sid, 'wb_m_rule', ...
    mappingNode(sid, 't0001', 'intan1', pmA, [0 4429.871950000001]), ...
    mappingNode(sid, 't0001', 'intan2', pmB, [0 4429.86]), ...
    [1.00000241750492, -4.33176506573082]);
bodies = [did2.unittest.helpers.withStatedRigParts(bodies), {jsondecode(jsonencode(mapping))}];
result = did2.convert.v1_to_v2(bodies, 'Validate', false, 'TargetVersion', 'did_v2');
[result, mint] = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
assertEqual(testCase, mint.syncrule_folds_emitted, 1, 'premise: the mapping folds');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
assertEqual(testCase, rep.epochfiles_retired, 2, 'premise: both lists retire');
r = did2.convert.roundtrip.wholeBatch(bodies, result);
for f = {'changed_by_class', 'no_inverse_by_class', 'became_nothing_by_class', ...
        'without_row_by_class', 'still_quarantined_by_class'}
    assertFalse(testCase, isfield(r, f{1}) && isstruct(r.(f{1})) ...
        && isfield(r.(f{1}), 'syncrule_mapping'), ...
        ['premise: the mapping is compared, not counted in ' f{1} ': ' describe(r)]);
end
rows = r.lost_by_class_path;
verifyFalse(testCase, ~isempty(rows) && any(strcmp({rows.class_name}, 'syncrule_mapping') ...
    & endsWith({rows.path}, '.epochprobemap')), describe(r));
for k = 1:numel(r.failures)
    if strcmp(r.failures(k).source_id, 'wb_m_map')
        verifyFalse(testCase, any(endsWith(r.failures(k).lost, '.epochprobemap')), describe(r));
    end
end
end

function testASessionDocumentIdIsAnAcceptedLoss(testCase)
% [v1 session document id not kept] (Jess Haley, 2026-11-03): the own base.id
% of a v1 `session` document is not kept (the session entity keeps the
% session id). After the check that nothing points at it, the round trip
% lists it as an accepted loss, named and counted, not a failure.
[bodies, result] = sessionBatch(testCase, 'wb_sdoc', 'c1', '');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.accepted_id_check.documents_scanned, numel(bodies), 'denominator');
verifyEqual(testCase, r.accepted_id_check.ids_checked, 1);
verifyEqual(testCase, double(r.accepted_id_check.ids_referenced), 0);
verifyEqual(testCase, r.ids_lost, 0, describe(r));
verifyEqual(testCase, r.ids_accepted_lost, 1);
verifyEqual(testCase, r.ids_accepted_lost_by_class.session, 1);
verifyEqual(testCase, r.accepted_losses_total, 1, 'listed once');
verifyEqual(testCase, r.accepted_losses_by_name.v1SessionDocumentId, 1);
verifyEqual(testCase, r.accepted_losses(1).source_id, 'wb_sdoc_sess');
verifyFalse(testCase, isfield(r.failures_by_class, 'session'), describe(r));
end

function testASessionDocumentIdAnotherDocumentNamesIsLost(testCase)
% the check first: a v1 document that names the session document's id (here
% in a text field) is reported with the field, and the id is NOT accepted
[bodies, result] = sessionBatch(testCase, 'wb_sref', 'c2', 'wb_sref_sess');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, double(r.accepted_id_check.ids_referenced), 1);
hit = r.accepted_id_check.referenced(1);
verifyEqual(testCase, hit.id, 'wb_sref_sess');
verifyEqual(testCase, hit.by_id, 'wb_sref_spec');
verifyEqual(testCase, hit.field, 'subject.description');
verifyEqual(testCase, r.ids_accepted_lost, 0);
verifyEqual(testCase, r.ids_lost, 1);
end

function testTheModeOfAProbeThatNeverRecordedIsAnAcceptedLoss(testCase)
% [clamp mode of unrecorded probe dropped] (Jess Haley, 2026-11-03): the
% patch-I probe no probe-map row names loses its `element type`; the round
% trip lists element.type as an accepted loss, named and counted, not a failure
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = '41268b6f5c6a3d4e_00000000000000c3';
bodies = {sessionV1('wb_m_sess', sid), subjectV1('wb_m_spec', sid, 'L'), ...
    elementV1('wb_m_rec', sid, 'pv', 1, 'patch-Vm', 'wb_m_spec'), ...
    elementV1('wb_m_idle', sid, 'pi', 1, 'patch-I', 'wb_m_spec'), ...
    daqsystemV1('wb_m_daq', sid, 'intan1', 'wb_m_nav'), ...
    manifestV1('wb_m_efi', sid, 't0001', 'wb_m_nav', ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'pv\t1\tpatch-Vm\tintan1:ai1\tL\n']))};
% the probes' edges as ndi.element/newdocument writes them
for k = 3:4
    bodies{k}.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
        'value', {'', 'wb_m_spec'});
end
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
assertEqual(testCase, rep.mode_statements_dropped_unrecorded, 1, 'premise');
% [recording mode terms] (Jess Haley, 2026-11-01): the RECORDED patch-Vm
% probe's statement is dropped too; its type rebuilds from its kind plus its
% recording observation's mode (current clamp), so it is no accepted loss
assertEqual(testCase, rep.mode_statements_dropped_recorded, 1, 'premise');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEqual(testCase, r.accepted_losses_by_name.modeOfAProbeThatNeverRecorded, 1, describe(r));
isMode = strcmp({r.accepted_losses.name}, 'mode of a probe that never recorded');
hits = r.accepted_losses(strcmp({r.accepted_losses.source_id}, 'wb_m_idle') & isMode);
verifyEqual(testCase, numel(hits), 1);
verifyEqual(testCase, hits(1).path, 'element.type');
verifyEmpty(testCase, r.accepted_losses(strcmp({r.accepted_losses.source_id}, 'wb_m_rec')), ...
    'the recorded probe''s type was taken as an accepted loss');
% the idle probe has no recording and no wiring either, so its class is the
% other accepted loss, [unlinked device is not an element] (Jess Haley, 2026-11-11)
unlinked = r.accepted_losses(strcmp({r.accepted_losses.source_id}, 'wb_m_idle') & ~isMode);
verifyEqual(testCase, numel(unlinked), 1, describe(r));
if isscalar(unlinked)
    verifyEqual(testCase, unlinked.path, 'element.ndi_element_class');
end
for k = 1:numel(r.failures)
    if any(strcmp(r.failures(k).source_id, {'wb_m_idle', 'wb_m_rec'}))
        verifyFalse(testCase, any(strcmp(r.failures(k).lost, 'element.type')), describe(r));
        verifyEmpty(testCase, r.failures(k).unplaced, describe(r));
    end
end
end

function testARecordedMicroscopeRebuildsItsTypeAndClass(testCase)
% [element type not rebuilt carries the element] (Jess Haley, 2026-11-30,
% VH-Lab/DID-matlab#486): a microscope (a kind several v1 types share) keeps
% no `element type` statement; RECORDED, its type rebuilds from its kind plus
% its recording observation's imaging mode ([imaging mode terms]), and its
% class from that type (moved here from testRawV1RoundTripElement's
% testTheClassIsRebuiltFromWhatTheElementIs, whose pass-1 batch can no
% longer rebuild it). CONTROL: an n-trode recorded in the same epoch
% rebuilds both too, and neither probe is an accepted loss.
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = '41268b6f5c6a3d4e_00000000000000c7';
bodies = {sessionV1('wb_i_sess', sid), subjectV1('wb_i_spec', sid, 'L'), ...
    elementV1('wb_i_cam', sid, 'cam', 1, 'two-photon-imaging', 'wb_i_spec'), ...
    elementV1('wb_i_nt', sid, 'p', 1, 'n-trode', 'wb_i_spec'), ...
    daqsystemV1('wb_i_daq', sid, 'intan1', 'wb_i_nav'), ...
    manifestV1('wb_i_efi', sid, 't0001', 'wb_i_nav', ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'cam\t1\ttwo-photon-imaging\tintan1:ai1\tL\n' ...
        'p\t1\tn-trode\tintan1:ai2-3\tL\n']))};
bodies{3}.element.ndi_element_class = 'ndi.probe.image';
for k = 3:4
    bodies{k}.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
        'value', {'', 'wb_i_spec'});
end
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
assertEqual(testCase, result.element_type_carries.not_ingested, 0, 'premise');
assertEqual(testCase, result.element_type_carries.not_rebuilt, 0, 'premise: not carried');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
assertEqual(testCase, rep.mode_statements_dropped_recorded, 1, 'premise: the microscope recorded');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
for id = {'wb_i_cam', 'wb_i_nt'}
    verifyEmpty(testCase, r.accepted_losses(strcmp({r.accepted_losses.source_id}, id{1})), ...
        [id{1} ': taken as an accepted loss']);
    for k = 1:numel(r.failures)
        if strcmp(r.failures(k).source_id, id{1})
            verifyFalse(testCase, any(ismember(r.failures(k).lost, ...
                {'element.type', 'element.ndi_element_class'})), describe(r));
        end
    end
end
end

function testADeviceWithNoLinksIsNotAnElement(testCase)
% [unlinked device is not an element] (Decided by Jess Haley, 2026-11-11,
% did-schema docs/plans/did_v2_go_forward_class_audit.md): a migrated v1 probe
% whose device has no recording observation (`instrument_id`) and no wiring
% (`connected to`, RO:0002170) is not an element ([element recognised by its
% links]), as NDI-matlab's ndi.vintage.linkedElements reads it. It keeps its
% device entity; its v1 ndi_element_class is not rebuilt, and the round trip
% lists that as the decided difference, named and counted, not a failure and
% not an equivalent element. A probe the probe map names (recorded, wired)
% rebuilds its class and is not listed. (PRED's `rayostim`, a stimulator with
% no epochs, is the case found: its corpus zip has no epoch files, NDI-matlab
% #785.)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = '41268b6f5c6a3d4e_00000000000000c4';
bodies = {sessionV1('wb_u_sess', sid), subjectV1('wb_u_spec', sid, 'L'), ...
    elementV1('wb_u_rec', sid, 'p', 1, 'n-trode', 'wb_u_spec'), ...
    elementV1('wb_u_idle', sid, 'rayostim', 1, 'stimulator', 'wb_u_spec'), ...
    daqsystemV1('wb_u_daq', sid, 'intan1', 'wb_u_nav'), ...
    manifestV1('wb_u_efi', sid, 't0001', 'wb_u_nav', ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'p\t1\tn-trode\tintan1:ai1-2\tL\n']))};
bodies{4}.element.ndi_element_class = 'ndi.probe.timeseries.stimulator';
% the probes' edges as ndi.element/newdocument writes them
for k = 3:4
    bodies{k}.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
        'value', {'', 'wb_u_spec'});
end
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
% premise: the idle stimulator is still a device entity under its v1 id
finalBodies = cellfun(@(d) d.toStruct(), result.migrated, 'UniformOutput', false);
ix = find(cellfun(@(b) strcmp(char(did2.document.idOf(b)), 'wb_u_idle'), finalBodies), 1);
assertNotEmpty(testCase, ix, 'premise: the stimulator''s entity is in the batch');
verifyEqual(testCase, did2.unittest.helpers.classKey(finalBodies{ix}), 'device', ...
    'the unlinked stimulator keeps its device entity');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyTrue(testCase, isfield(r.accepted_losses_by_name, 'deviceWithNoLinksIsNotAnElement'), describe(r));
if isfield(r.accepted_losses_by_name, 'deviceWithNoLinksIsNotAnElement')
    verifyEqual(testCase, r.accepted_losses_by_name.deviceWithNoLinksIsNotAnElement, 1, describe(r));
end
isUnlinked = strcmp({r.accepted_losses.name}, 'device with no links is not an element');
hits = r.accepted_losses(isUnlinked);
verifyEqual(testCase, numel(hits), 1, describe(r));
if isscalar(hits)
    verifyEqual(testCase, hits.source_id, 'wb_u_idle');
    verifyEqual(testCase, hits.class_name, 'element');
    verifyEqual(testCase, hits.path, 'element.ndi_element_class');
    verifyTrue(testCase, contains(hits.decision, '[unlinked device is not an element]'));
end
verifyEmpty(testCase, r.accepted_losses(strcmp({r.accepted_losses.source_id}, 'wb_u_rec')), ...
    'the recorded, wired probe was taken as an accepted loss');
for k = 1:numel(r.failures)
    if any(strcmp(r.failures(k).source_id, {'wb_u_idle', 'wb_u_rec'}))
        verifyFalse(testCase, any(strcmp(r.failures(k).lost, 'element.ndi_element_class')), describe(r));
    end
end
end

function testADeviceNamedOnlyByAManipulationOnNoEpochIsAnElement(testCase)
% Decided by Jess Haley, 2026-11-30 [any instrument is a link] (did-schema
% docs/plans/did_v2_go_forward_class_audit.md): a device is an element when
% ANY statement names it as `instrument_id`, whether or not its time is on an
% epoch. Two stimulators with no epochs, no recording and no wiring; one
% session-level manipulation, timed "during the session" (a
% relative_time_reference onto the session, relation intervalDuring: on no
% epoch), is added to the final batch with the first as its instrument (the
% syringe case). That one
% rebuilds its class and is not the accepted loss; the CONTROL, named by
% nothing, is still listed as [unlinked device is not an element].
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = '41268b6f5c6a3d4e_00000000000000c9';
bodies = {sessionV1('wb_n_sess', sid), subjectV1('wb_n_spec', sid, 'L'), ...
    elementV1('wb_n_rec', sid, 'p', 1, 'n-trode', 'wb_n_spec'), ...
    elementV1('wb_n_syr', sid, 'syringe', 1, 'stimulator', 'wb_n_spec'), ...
    elementV1('wb_n_idle', sid, 'idle', 1, 'stimulator', 'wb_n_spec'), ...
    daqsystemV1('wb_n_daq', sid, 'intan1', 'wb_n_nav'), ...
    manifestV1('wb_n_efi', sid, 't0001', 'wb_n_nav', ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'p\t1\tn-trode\tintan1:ai1-2\tL\n']))};
for k = 4:5
    bodies{k}.element.ndi_element_class = 'ndi.probe.timeseries.stimulator';
end
% the probes' edges as ndi.element/newdocument writes them
for k = 3:5
    bodies{k}.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
        'value', {'', 'wb_n_spec'});
end
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
% premise: both stimulators are device entities under their v1 ids, and,
% with no statement naming them, both are the accepted loss
finalBodies = cellfun(@(d) d.toStruct(), result.migrated, 'UniformOutput', false);
for id = {'wb_n_syr', 'wb_n_idle'}
    ix = find(cellfun(@(b) strcmp(char(did2.document.idOf(b)), id{1}), finalBodies), 1);
    assertNotEmpty(testCase, ix, ['premise: the entity of ' id{1} ' is in the batch']);
    verifyEqual(testCase, did2.unittest.helpers.classKey(finalBodies{ix}), 'device', id{1});
end
r0 = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
unlinked0 = r0.accepted_losses(strcmp({r0.accepted_losses.name}, ...
    'device with no links is not an element'));
verifyEqual(testCase, sort({unlinked0.source_id}), {'wb_n_idle', 'wb_n_syr'}, ...
    ['premise: with no statement naming them, both stimulators are the accepted loss; ' ...
     describe(r0)]);
% the session-level manipulation made with the syringe (a bath's shape)
% the time model's schema (did-schema #306): "during the session" is the
% session's one time, as the bath writers make it (did2.convert.sessionTime;
% [old time classes retire as the new value lands])
during = did2.convert.sessionTime('wb_n_sess', 'SessionId', sid);
m = did2.build.statement('manipulation', 'wb_n_spec', 'bath solution', [], ...
    'ValueKind', 'formulation', 'ValueId', 'wb_n_formulation', ...
    'TimeReferenceIds', {did2.document.idOf(during)}, ...
    'InstrumentId', 'wb_n_syr', 'SessionId', sid, 'Validate', false);
result.migrated{end+1} = did2.document(during);
result.migrated{end+1} = did2.document(m);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
unlinked = r.accepted_losses(strcmp({r.accepted_losses.name}, ...
    'device with no links is not an element'));
verifyEqual(testCase, {unlinked.source_id}, {'wb_n_idle'}, ...
    ['only the stimulator named by nothing is the accepted loss; ' describe(r)]);
for k = 1:numel(r.failures)
    if strcmp(r.failures(k).source_id, 'wb_n_syr')
        verifyFalse(testCase, any(strcmp(r.failures(k).lost, 'element.ndi_element_class')), ...
            ['the syringe class was not rebuilt from its manipulation link: ' describe(r)]);
    end
end
end

function testADeviceNamedOnlyByACarriedV1DocumentIsAnElement(testCase)
% Decided by Jess Haley, 2026-11-30 [a carried v1 document naming a device is
% a link] (did-schema docs/plans/did_v2_go_forward_class_audit.md): a document
% carried whole as v1 that names a device counts as a link, so the device is
% an element. Two stimulators with no epochs, no recording and no wiring; a v1
% stimulus_presentation, stamped 'did_v1' as a carried document is, naming the
% first by `stimulus_element_id` (the v1 writer's edge, NDI-matlab origin/main
% +ndi/+app/+stimulus/decoder.m) is added to the final batch: the 20211116
% shape, whose 11 presentations are carried ([presentation clock read from its
% time file]). That stimulator rebuilds its class and is not the accepted loss;
% the CONTROL, named by nothing, is still [unlinked device is not an element].
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = '41268b6f5c6a3d4e_00000000000000ca';
bodies = {sessionV1('wb_c_sess', sid), subjectV1('wb_c_spec', sid, 'L'), ...
    elementV1('wb_c_rec', sid, 'p', 1, 'n-trode', 'wb_c_spec'), ...
    elementV1('wb_c_vis', sid, 'vis', 1, 'stimulator', 'wb_c_spec'), ...
    elementV1('wb_c_idle', sid, 'idle', 1, 'stimulator', 'wb_c_spec'), ...
    daqsystemV1('wb_c_daq', sid, 'intan1', 'wb_c_nav'), ...
    manifestV1('wb_c_efi', sid, 't0001', 'wb_c_nav', ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'p\t1\tn-trode\tintan1:ai1-2\tL\n']))};
for k = 4:5
    bodies{k}.element.ndi_element_class = 'ndi.probe.timeseries.stimulator';
end
for k = 3:5
    bodies{k}.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
        'value', {'', 'wb_c_spec'});
end
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
% premise: with nothing naming them, both stimulators are the accepted loss
r0 = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
unlinked0 = r0.accepted_losses(strcmp({r0.accepted_losses.name}, ...
    'device with no links is not an element'));
verifyEqual(testCase, sort({unlinked0.source_id}), {'wb_c_idle', 'wb_c_vis'}, ...
    ['premise: with nothing naming them, both stimulators are the accepted loss; ' ...
     describe(r0)]);
% the carried v1 presentation, as ndi.app.stimulus.decoder writes it
pres = struct('document_class', struct('class_name', 'stimulus_presentation', ...
        'schema_version', 'did_v1'), ...
    'base', struct('id', 'wb_c_pres', 'session_id', sid), ...
    'depends_on', struct('name', 'stimulus_element_id', 'value', 'wb_c_vis'), ...
    'stimulus_presentation', struct('presentation_order', 1));
result.migrated{end+1} = did2.document(pres);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
unlinked = r.accepted_losses(strcmp({r.accepted_losses.name}, ...
    'device with no links is not an element'));
verifyEqual(testCase, {unlinked.source_id}, {'wb_c_idle'}, ...
    ['only the stimulator named by nothing is the accepted loss; ' describe(r)]);
for k = 1:numel(r.failures)
    if strcmp(r.failures(k).source_id, 'wb_c_vis')
        verifyFalse(testCase, any(strcmp(r.failures(k).lost, 'element.ndi_element_class')), ...
            ['the stimulator class was not rebuilt from its carried v1 link: ' describe(r)]);
    end
end
end

function [bodies, result] = sessionBatch(testCase, stem, tail, description)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = ['41268b6f5c6a3d4e_00000000000000' tail];
bodies = {sessionV1([stem '_sess'], sid), subjectV1([stem '_spec'], sid, 'L')};
bodies{2}.subject.description = description;
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
end

function testAProbeInSeveralRowsRoundTripsAsItsMergedRow(testCase)
% [probe in several rows is one wiring] (Jess Haley, 2026-11-03): a stimulator
% listed once per channel (B and Dab) is one statement and one wiring holding
% every row's channels in row order; the round trip writes the merged row
% ('vis:mk1-3;e1;md1'), the probe and channels NDI reads, and the comparison
% accepts it as the same probe with the same ordered channel list
[bodies, result] = severalRowsBatch(testCase, 'wb_sev', 'b4');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyFalse(testCase, isfield(r.changed_by_class, 'epochfiles_ingested'), describe(r));
verifyFalse(testCase, isfield(r.failures_by_class, 'epochfiles_ingested'), describe(r));
end

function testAMergedRowWithAnotherChannelOrderIsLost(testCase)
% the equivalence is the ordered channel list: a v1 map whose rows list the
% same channels in another order is not what the merged row states
[bodies, result] = severalRowsBatch(testCase, 'wb_sevx', 'b5');
k = find(cellfun(@(b) strcmp(b.document_class.class_name, 'epochfiles_ingested'), bodies));
pm = bodies{k}.epochfiles_ingested.epochprobemap;
bodies{k}.epochfiles_ingested.epochprobemap = strrep(strrep(strrep(pm, ...
    'vis:mk1', 'vis:TMP'), 'vis:mk2', 'vis:mk1'), 'vis:TMP', 'vis:mk2');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyTrue(testCase, isfield(r.failures_by_class, 'epochfiles_ingested'), describe(r));
end

function [bodies, result] = severalRowsBatch(testCase, stem, tail)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = ['41268b6f5c6a3d4e_00000000000000' tail];
bodies = {sessionV1([stem '_sess'], sid), subjectV1([stem '_spec'], sid, 'L'), ...
    elementV1([stem '_stim'], sid, 'vis', 1, 'stimulator', [stem '_spec']), ...
    elementV1([stem '_rec'], sid, 'cortex', 1, 'n-trode', [stem '_spec']), ...
    daqsystemV1([stem '_daq'], sid, 'vis', [stem '_nav']), ...
    manifestV1([stem '_efi'], sid, 't0001', [stem '_nav'], ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'vis\t1\tstimulator\tvis:mk1\tL\n' ...
        'vis\t1\tstimulator\tvis:mk2\tL\n' ...
        'vis\t1\tstimulator\tvis:mk3\tL\n' ...
        'vis\t1\tstimulator\tvis:e1\tL\n' ...
        'vis\t1\tstimulator\tvis:md1\tL\n' ...
        'cortex\t1\tn-trode\tvis:ai1-4\tL\n']))};
% UPDATED 2026-12-29 ([ingested epochs keep their source files], Jess Haley,
% 2026-12-29): a recording row is added. The list's file is a by-location
% body of a statement of the epoch, so the list retires and its probe map is
% rebuilt from the batch; with only the stimulator (no presentation), no
% statement would own the file and the list would be kept whole as v1
% (retire_kept_files_not_carried), which these tests do not test.
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
assert(rep.epochfiles_retired == 1 && rep.wiring_several_rows_merged == 1, ...
    'premise: the five rows merged and the list retired');
end

function testARetiredIngestedArchiveIsComparedOnTheBodiesItBecame(testCase)
% resolveEpochProbemap RETIRES a v1 daqreader_mfdaq_epochdata_ingested once its
% files and its clock have new owners ([segment length is the time chunk],
% Jess Haley, 2026-10-29), so none of its own documents remains. The round
% trip finds the opaque_body documents that carry its files (their file_info
% holds its location uids) and rebuilds the archive from them and the batch:
% it is compared, not counted CHANGED BY A BATCH PASS (Test code run
% 43077600408: B 1,242, Dab 2,846). Its id is released, not lost, and the
% rebuilt document's missing base.id is not a second loss. The two segment
% lengths, which [segment length is the time chunk] puts on a sampled_body's
% time `chunk` in NDI-matlab's second pass, after this batch, are DEFERRED to
% that pass, not lost ([archive segment lengths measured after the second
% pass], Jess Haley, 2026-11-12): counted by field, and the archive is clean
% at the DID stage.
[bodies, result, rep] = archiveBatch(testCase, 'wb_arc', 'b6');
assertEqual(testCase, rep.archive_docs_retired, 1, 'premise: the archive retired');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
cls = 'daqreader_mfdaq_epochdata_ingested';
verifyFalse(testCase, isfield(r.changed_by_class, cls), describe(r));
verifyTrue(testCase, isfield(r.compared_after_batch_pass_by_class, cls), describe(r));
verifyTrue(testCase, isfield(r.ids_released_by_class, cls), describe(r));
verifyFalse(testCase, isfield(r.ids_lost_by_class, cls), describe(r));
verifyEmpty(testCase, archiveFailure(r, 'wb_arc_arc'), ...
    ['only the deferred segment lengths differ: ' describe(r)]);
verifyFalse(testCase, isfield(r.failures_by_class, cls), describe(r));
verifyArchiveSegmentsDeferred(testCase, r, 1, 1);
end

function testTwoArchivesOnOneEpochEachRebuildTheirOwnClockAndDatestamp(testCase)
% VH-Lab/DID-matlab#613. B and Dab hold TWO ingested archives per epoch, one
% per acquisition system reading the epoch's files, each stating the epoch's
% dev_local_time with the same t0_t1. Under the time model (did-schema #449)
% the epoch's time on one clock is one document per device
% (did2.convert.epochTime), framed by the epoch, and the first writer's is
% kept: here epochMint's extent of the probe's element_epoch, stamped with
% the epoch's time, not the archive's. Test code run 47896911702 read every
% archive of B and Dab back with the clock twice (["dev_local_time",
% "dev_local_time"], t0_t1 [[0,0],[t1,t1]]) and the run's time as its
% datestamp. Each archive must rebuild its own one clock and its own
% datestamp: the clock owned by its own system's device, the datestamp from
% the bodies that carry its files.
did2.unittest.helpers.timeModelSchema(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
stem = 'wb_two';
sid = '41268b6f5c6a3d4e_00000000000000d1';
stamps = {'2024-03-20T13:48:13.459Z', '2024-03-20T13:50:25.990Z'};
t1 = 348.66121599999997;
ee = elementEpochV1([stem '_ee'], sid, [stem '_probe1'], 't0001');
ee.element_epoch.t0_t1 = [0 t1];
arc1 = archiveV1([stem '_arc1'], sid, 't0001', ['rdr_' stem '_daq1']);
arc1.base.datestamp = stamps{1};
arc2 = archiveV1([stem '_arc2'], sid, 't0001', ['rdr_' stem '_daq2']);
arc2.base.datestamp = stamps{2};
bodies = {sessionV1([stem '_sess'], sid), subjectV1([stem '_spec'], sid, 'L'), ...
    elementV1([stem '_probe1'], sid, 'p', 1, 'n-trode', [stem '_spec']), ...
    elementV1([stem '_probe2'], sid, 'q', 1, 'n-trode', [stem '_spec']), ee, ...
    daqsystemV1([stem '_daq1'], sid, 'intan1', [stem '_nav1']), ...
    daqsystemV1([stem '_daq2'], sid, 'intan2', [stem '_nav2']), ...
    manifestV1([stem '_efi1'], sid, 't0001', [stem '_nav1'], ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'p\t1\tn-trode\tintan1:ai1-2\tL\n'])), ...
    manifestV1([stem '_efi2'], sid, 't0001', [stem '_nav2'], ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'q\t1\tn-trode\tintan2:ai1-2\tL\n'])), ...
    arc1, arc2};
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
assertEqual(testCase, rep.archive_docs_retired, 2, 'premise: both archives retired');
% premise: the batch holds the epoch's dev_local_time once per device, with
% the same reading, and intan1's is epochMint's (the probe's extent, written
% first), not the archive's: no time carries the first archive's own stamp
% (the shape B and Dab have under the time model). intan2's time is its
% archive's own, which no other writer states
final = cellfun(@(d) asStruct(d), result.migrated, 'UniformOutput', false);
times = final(cellfun(@(b) strcmp(b.document_class.class_name, 'time_reference') ...
    && ~isempty(edgeOf(b, 'clock_owner_id')) && ~isempty(edgeOf(b, 'frame_id')) ...
    && isfield(did2.document.blockOf(b, 'time_reference'), 'value') && isfield(did2.document.blockOf(b, 'time_reference').value, 'start') ...
    && isfield(did2.document.blockOf(b, 'time_reference').value.start, 'seconds') ...
    && ~isempty(did2.document.blockOf(b, 'time_reference').value.start.seconds), final));
owners = cellfun(@(b) edgeOf(b, 'clock_owner_id'), times, 'UniformOutput', false);
assertGreaterThanOrEqual(testCase, numel(unique(owners)), 2, ...
    'premise: the epoch''s device-clock time is held once per device');
assertFalse(testCase, any(cellfun(@(b) strcmp(did2.unittest.helpers.creationTimestampOf(b), stamps{1}), times)), ...
    'premise: no epoch time carries the first archive''s own stamp');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
cls = 'daqreader_mfdaq_epochdata_ingested';
verifyTrue(testCase, isfield(r.compared_after_batch_pass_by_class, cls), describe(r));
for a = {[stem '_arc1'], [stem '_arc2']}
    verifyEmpty(testCase, archiveFailure(r, a{1}), ...
        [a{1} ' rebuilds its own clock and datestamp: ' describe(r)]);
end
verifyFalse(testCase, isfield(r.failures_by_class, cls), describe(r));
end

function id = edgeOf(b, name)
% the document_id of B's first edge NAME ('' when none)
id = '';
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
d = b.depends_on;
if iscell(d); d = [d{:}]; end
i = find(strcmp({d.name}, name), 1);
if isempty(i); return; end
if isfield(d, 'document_id'); id = char(d(i).document_id);
elseif isfield(d, 'value'); id = char(d(i).value); end
end

function testAnArchiveFileListInAnotherOrderRoundTrips(testCase)
% [archive file list compared as a set] (Jess Haley, 2026-11-12): the v1
% archive's files.file_list in another order than the template's is the same
% list (B and Dab: every retired archive differed only so)
[bodies, result, rep] = archiveBatch(testCase, 'wb_arco', 'b8', @reverseFileList);
assertEqual(testCase, rep.archive_docs_retired, 1, 'premise: the archive retired');
k = archiveIndex(bodies);
tmpl = archiveTemplateFileList();
assertFalse(testCase, isequal(bodies{k}.files.file_list, tmpl), ...
    'premise: the v1 list is not in the template order');
assertEqual(testCase, sort(bodies{k}.files.file_list), sort(tmpl), ...
    'premise: the v1 list holds the template names');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEmpty(testCase, archiveFailure(r, 'wb_arco_arc'), describe(r));
verifyArchiveSegmentsDeferred(testCase, r, 1, 1);
end

function testAnArchiveFileListWithOtherMembersIsLost(testCase)
% the set comparison is not a pass for anything: a name missing, a name the
% template does not hold, or a duplicate in place of another name, each is
% files.file_list LOST (a check that cannot fail proves nothing)
[bodies0, result] = archiveBatch(testCase, 'wb_arcm', 'b9');
k = archiveIndex(bodies0);
fl = bodies0{k}.files.file_list;
cases = { ...
    'a name missing', fl(1:end-1); ...
    'a name the template does not hold', [fl(1:end-1); {'xx_group1_seg.nbf_#'}]; ...
    'a duplicate in place of another name', [fl(1:end-1); fl(1)]; ...
    'a duplicate added', [fl; fl(2)]};
for c = 1:size(cases, 1)
    bodies = bodies0;
    bodies{k}.files.file_list = cases{c, 2};
    r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
    f = archiveFailure(r, 'wb_arcm_arc');
    assertNotEmpty(testCase, f, [cases{c, 1} ': ' describe(r)]);
    verifyEqual(testCase, f.lost, {'files.file_list'}, [cases{c, 1} ': ' describe(r)]);
    % the deferral is still reported, on a source that is not clean
    verifyArchiveSegmentsDeferred(testCase, r, 1, 0);
end
end

function testAnArchiveFieldOtherThanTheSegmentLengthsIsStillLost(testCase)
% only the two segment lengths are deferred: another parameter the batch does
% not hold is lost, and the deferral is still reported beside it
[bodies, result] = archiveBatch(testCase, 'wb_arcp', 'ba');
k = archiveIndex(bodies);
cls = 'daqreader_mfdaq_epochdata_ingested';
bodies{k}.(cls).parameters.sample_other_segment = 5;
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
f = archiveFailure(r, 'wb_arcp_arc');
assertNotEmpty(testCase, f, describe(r));
verifyEqual(testCase, f.lost, {[cls '.parameters.sample_other_segment']}, describe(r));
% [archive with no digital channel] (Jess Haley, 2026-11-19): the fixture has
% no digital channel, so only the analog length is deferred
verifyEqual(testCase, f.deferred, {[cls '.parameters.sample_analog_segment']}, describe(r));
verifyArchiveSegmentsDeferred(testCase, r, 1, 0);
end

function testAnArchiveWithNoDigitalChannelRebuildsTheDigitalDefault(testCase)
% Decided by Jess Haley, 2026-11-19 [archive with no digital channel]
% (did-schema docs/plans/did_v2_standing_wiring_plan.md; VH-Lab/NDI-matlab#1269):
% the v1 writer (NDI-matlab +ndi/+daq/+reader/mfdaq.m ingest_epochfiles,
% origin/main 145f651ad) writes sample_digital_segment = 1e7 into every
% archive whatever its channels, so for an archive with no digital series it
% is notation: the round trip rebuilds 10000000 and it matches; only the
% analog length is deferred. CONTROL: a v1 value other than the writer's
% default is lost, not taken as the default.
cls = 'daqreader_mfdaq_epochdata_ingested';
[bodies, result, rep] = archiveBatch(testCase, 'wb_arnd', 'bb');
assertEqual(testCase, rep.archive_docs_retired, 1, 'premise: the archive retired');
k = archiveIndex(bodies);
assertEqual(testCase, bodies{k}.(cls).parameters.sample_digital_segment, 1e7, 'premise');
assertFalse(testCase, any(startsWith({bodies{k}.files.file_info.name}, {'di_', 'do_'})), ...
    'premise: no digital segment file');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEmpty(testCase, archiveFailure(r, 'wb_arnd_arc'), describe(r));
d = r.deferred_to_second_pass;
verifyEqual(testCase, {d.fields.path}, {[cls '.parameters.sample_analog_segment']}, describe(r));

other = bodies;
other{k}.(cls).parameters.sample_digital_segment = 1e6;
r2 = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(other), result);
f = archiveFailure(r2, 'wb_arnd_arc');
assertNotEmpty(testCase, f, describe(r2));
verifyEqual(testCase, f.lost, {[cls '.parameters.sample_digital_segment']}, describe(r2));
end

function testAnArchiveWithADigitalChannelStillDefersTheDigitalLength(testCase)
% CONTROL for [archive with no digital channel]: an archive that holds a
% digital series (a di_ segment file) is not given the default; its digital
% length is still deferred to the second pass, beside the analog one
cls = 'daqreader_mfdaq_epochdata_ingested';
[bodies, result, rep] = archiveBatch(testCase, 'wb_ardi', 'bc', @withDigitalSegment);
assertEqual(testCase, rep.archive_docs_retired, 1, 'premise: the archive retired');
k = archiveIndex(bodies);
assertTrue(testCase, any(startsWith({bodies{k}.files.file_info.name}, 'di_')), ...
    'premise: a digital segment file');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
f = archiveFailure(r, 'wb_ardi_arc');
if ~isempty(f)
    verifyFalse(testCase, any(strcmp(f.lost, [cls '.parameters.sample_digital_segment'])), ...
        describe(r));
end
d = r.deferred_to_second_pass;
verifyEqual(testCase, sort({d.fields.path}), sort({ ...
    [cls '.parameters.sample_analog_segment'], ...
    [cls '.parameters.sample_digital_segment']}), describe(r));
end

function v1 = withDigitalSegment(v1)
% a di segment attached in the writer's place (after ax, before ti)
fi = v1.files.file_info;
loc = fi(2).locations;
loc.uid = [v1.base.id '_d1'];
loc.location = ['ndic://ds/' v1.base.id '_d1'];
di = struct('name', 'di_group1_seg.nbf_1', 'locations', loc);
v1.files.file_info = [fi(1:3), di, fi(4:end)];
end

% ===================== [stimulus log owned by its presentation] ==========
% Decided by Jess Haley, 2026-11-19 (did-schema
% docs/plans/did_v2_standing_wiring_plan.md): a stimulus system's archive
% (channel_list.bin and the evmktx file, no recording owner) becomes bodies
% of the epoch's stimulus presentation; the archive then goes. The round
% trip rebuilds the archive from those bodies. With no presentation the
% archive is carried as v1, a needs_mapping carry citing carry-222 ([an
% unmatched stimulus log is carried as v1], Decided by Jess Haley,
% 2026-12-26, did-schema docs/plans/did_v2_go_forward_class_audit.md), which
% replaces [stimulus log fallback is a manipulation] (2026-11-25: a
% manipulation of the epoch's subject, NCIT:C41210 "Stimulus" its variable).

function testAStimulusLogMovesToItsPresentation(testCase)
[bodies, result, rep] = stimLogBatch(testCase, 'wb_sl', 'c1', 1);
verifyEqual(testCase, rep.stimulus_log_archives_seen, 1, 'the denominator');
verifyEqual(testCase, rep.stimulus_log_to_presentation, 1);
verifyEqual(testCase, rep.stimulus_log_kept_no_presentation, 0);
verifyEqual(testCase, rep.stimulus_log_bodies, 2);
verifyEqual(testCase, rep.stimulus_log_quarantined, 0);
verifyEqual(testCase, rep.stimulus_log_clock_references_emitted, 1);
verifyEqual(testCase, rep.archive_docs_retired, 1, 'the archive goes');
docs = cellfun(@(d) d.toStruct(), result.migrated, 'UniformOutput', false);
ids = cellfun(@(d) char(did2.document.idOf(d)), docs, 'UniformOutput', false);
verifyFalse(testCase, any(strcmp(ids, 'wb_sl_arc')), 'the archive is retired');
logs = stimLogBodies(docs);
assertNumElements(testCase, logs, 2);
for k = 1:numel(logs)
    verifyEqual(testCase, ownerIdsOf(logs{k}), {'wb_sl_pres1'}, ...
        'the presentation (its v1 id, kept by NDI''s second pass) owns the log');
    verifyTrue(testCase, startsWith(char(did2.document.blockOf(logs{k}, 'data_body').notes), ...
        'The stimulus log of epoch t0001, read by the NDI reader rdr_wb_sl_daq. '), ...
        'the notes open with the key NDI-matlab finds the log by');
end
verifyEqual(testCase, sort(cellfun(@(b) char(did2.document.blockOf(b, 'data_body').(did2.schema.renamedField('data_body', 'filename'))), logs, ...
    'UniformOutput', false)), {'channel_list.bin', 'evmktx_group1_seg.nbf_#'});
verifyEmpty(testCase, result.quarantine);
% [ingested epochs keep their source files] (Jess Haley, 2026-12-29): the
% stimulus system's original file of the epoch (its epochfiles_ingested's
% one path) is a by-location body of the same presentation, beside its log;
% the epochfiles_ingested retires, and no ingestion_manifest is written
verifyEqual(testCase, rep.source_files_inspected, 1, 'denominator: the list''s one path');
verifyEqual(testCase, rep.source_file_bodies_by_presentation, 1);
src = {};
for k = 1:numel(docs)
    d = docs{k};
    if strcmp(char(d.document_class.class_name), 'opaque_body') && isfield(d, 'files') ...
            && strcmp(char(d.files.file_info(1).locations(1).location_type), 'file')
        src{end+1} = d; %#ok<AGROW>
    end
end
assertNumElements(testCase, src, 1, 'one body records the original file by location');
verifyEqual(testCase, char(src{1}.files.file_info(1).locations(1).location), '/data/t0001/a.rhd');
verifyEqual(testCase, ownerIdsOf(src{1}), {'wb_sl_pres1'}, 'the presentation owns it');
verifyFalse(testCase, any(strcmp(cellfun(@(d) char(d.document_class.class_name), docs, ...
    'UniformOutput', false), 'ingestion_manifest')), 'no ingestion_manifest is written');
verifyFalse(testCase, any(strcmp(ids, 'wb_sl_efi')), 'the epochfiles_ingested retires');
verifyEqual(testCase, rep.epochfiles_retired, 1);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
cls = 'daqreader_mfdaq_epochdata_ingested';
verifyTrue(testCase, isfield(r.compared_after_batch_pass_by_class, cls), describe(r));
verifyEmpty(testCase, archiveFailure(r, 'wb_sl_arc'), ...
    ['the archive is rebuilt from its presentation''s bodies: ' describe(r)]);
verifyFalse(testCase, isfield(r.failures_by_class, 'stimulus_presentation'), describe(r));
% the retired list is rebuilt from its body, its epoch, its rig and the batch
verifyTrue(testCase, isfield(r.compared_after_batch_pass_by_class, 'epochfiles_ingested'), describe(r));
verifyFalse(testCase, isfield(r.failures_by_class, 'epochfiles_ingested'), describe(r));
end

function testAStimulusLogWithNoPresentationIsCarriedAsV1CitingCarry222(testCase)
% INVERTED 2026-12-26 for [an unmatched stimulus log is carried as v1] (Jess
% Haley, 2026-12-26, did-schema did_v2_go_forward_class_audit.md; did-schema
% #644). This test asserted that a log with no presentation became the
% bodies of a manipulation of the epoch's subject, the stimulator its
% instrument and NCIT:C41210 "Stimulus" its variable ([stimulus log fallback
% is a manipulation], 2026-11-25). Now no manipulation is written: the
% archive is kept as v1, counted, with one carried_as_v1 note citing
% carry-222 (needs_mapping), and the round trip finds it unchanged
[bodies, result, rep] = stimLogBatch(testCase, 'wb_sf', 'c2', 0);
verifyEqual(testCase, rep.stimulus_log_archives_seen, 1, 'the denominator');
verifyEqual(testCase, rep.stimulus_log_to_presentation, 0);
verifyEqual(testCase, rep.stimulus_log_kept_no_presentation, 1);
verifyEqual(testCase, rep.stimulus_log_quarantined, 0);
verifyEqual(testCase, rep.stimulus_log_bodies, 0);
verifyEqual(testCase, rep.archive_docs_retired, 0, 'the archive stays');
verifyStimLogArchiveKeptAsV1(testCase, result, 'wb_sf_arc');
verifyOneCarry222Note(testCase, result, 'wb_sf_arc');
verifyEmpty(testCase, result.quarantine);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEmpty(testCase, archiveFailure(r, 'wb_sf_arc'), describe(r));
end

function testAStimulusLogWithNoPresentationAndNoSubjectIsKept(testCase)
% The stimulus system's probe map names no subject of the batch; a recording
% system in the same epoch names one, so the pass has work and reaches the
% log (with nothing to convert at all it returns before reading any log).
% UPDATED 2026-12-26 for [an unmatched stimulus log is carried as v1]: the
% archive is still kept as v1, now as every log with no presentation is,
% counted stimulus_log_kept_no_presentation (stimulus_log_kept_no_subject
% before) and citing carry-222
[~, result, rep] = stimLogBatch(testCase, 'wb_sn', 'c4', 0, 'NOBODY', true);
verifyEqual(testCase, rep.stimulus_log_archives_seen, 1, 'the denominator');
verifyEqual(testCase, rep.stimulus_log_kept_no_presentation, 1);
verifyEqual(testCase, rep.stimulus_log_to_presentation, 0);
verifyStimLogArchiveKeptAsV1(testCase, result, 'wb_sn_arc');
verifyOneCarry222Note(testCase, result, 'wb_sn_arc');
end

function testAStimulusLogWithSeveralPresentationsIsKept(testCase)
% the decision does not say which presentation wins: kept, counted
[~, result, rep] = stimLogBatch(testCase, 'wb_s2', 'c3', 2);
verifyEqual(testCase, rep.stimulus_log_archives_seen, 1, 'the denominator');
verifyEqual(testCase, rep.stimulus_log_kept_several_presentations, 1);
verifyEqual(testCase, rep.stimulus_log_to_presentation, 0);
verifyEqual(testCase, rep.archive_docs_retired, 0);
docs = cellfun(@(d) d.toStruct(), result.migrated, 'UniformOutput', false);
ids = cellfun(@(d) char(did2.document.idOf(d)), docs, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(ids, 'wb_s2_arc')), 'the archive is kept');
verifyEmpty(testCase, stimLogBodies(docs));
end

% ---- [stimulus log fallback names the stimulator's subject] -------------
% Decided by Jess Haley, 2026-11-26 (did-schema
% docs/plans/did_v2_go_forward_class_audit.md): the fallback manipulation's
% entity is the stimulator's own v1 subject (its rows of the epoch's probe
% map), not every subject the rig's rows name; the stimulator's rows naming
% several subjects is malformed, carried as v1 citing carry-170; with no
% single stimulator the archive is carried as v1 and counted.
% INVERTED 2026-12-26 for [an unmatched stimulus log is carried as v1] (Jess
% Haley, 2026-12-26), which replaces the fallback manipulation those rules
% chose a subject for: each of these logs has no presentation, so each is
% now carried as v1 citing carry-222, whatever the map's stimulators and
% subjects say. The fixtures are kept, so every shape the old rules told
% apart is still seen to be carried.

function testAStimulusLogWithTwoAnimalsOnTheRigAndNoPresentationIsCarried(testCase)
% INVERTED 2026-12-26: two animals on the stimulus rig's probe map (the
% stimulator's rows name L, another probe's row names M). Until
% [an unmatched stimulus log is carried as v1] it converted to a manipulation
% of L, the stimulator's subject; now it is carried as v1 citing carry-222
stem = 'wb_sa';
rows = sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
    'vis\t1\tstimulator\tvis:mk1\tL\n' 'vis\t1\tstimulator\tvis:e1\tL\n' ...
    'cam\t1\tevent\tvis:e2\tM\n']);
sid = stimLogSid('c5');
[bodies, result, rep] = stimLogBatchRows(testCase, stem, 'c5', rows, ...
    {subjectV1([stem '_spec2'], sid, 'M')}, false);
verifyEqual(testCase, rep.stimulus_log_archives_seen, 1, 'the denominator');
verifyEqual(testCase, rep.stimulus_log_kept_no_presentation, 1);
verifyEqual(testCase, rep.stimulus_log_to_presentation, 0);
verifyEqual(testCase, rep.stimulus_log_quarantined, 0);
verifyStimLogArchiveKeptAsV1(testCase, result, [stem '_arc']);
verifyOneCarry222Note(testCase, result, [stem '_arc']);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyEmpty(testCase, archiveFailure(r, [stem '_arc']), describe(r));
end

function testAStimulusLogWhoseStimulatorNamesTwoSubjectsIsCarriedCitingCarry222(testCase)
% INVERTED 2026-12-26: the stimulator's own rows name L and M. Until
% [an unmatched stimulus log is carried as v1] the archive was kept as
% malformed v1 citing carry-170; with no presentation it now cites carry-222,
% and no carry-170 note is written for the archive
stem = 'wb_sm';
rows = sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
    'vis\t1\tstimulator\tvis:mk1\tL\n' 'vis\t1\tstimulator\tvis:e1\tM\n']);
sid = stimLogSid('c6');
[~, result, rep] = stimLogBatchRows(testCase, stem, 'c6', rows, ...
    {subjectV1([stem '_spec2'], sid, 'M')}, true);
verifyEqual(testCase, rep.stimulus_log_archives_seen, 1, 'the denominator');
verifyEqual(testCase, rep.stimulus_log_kept_no_presentation, 1);
verifyEqual(testCase, rep.stimulus_log_to_presentation, 0);
verifyStimLogArchiveKeptAsV1(testCase, result, [stem '_arc']);
verifyOneCarry222Note(testCase, result, [stem '_arc']);
end

function testAStimulusLogWithNoStimulatorIsCarriedAndCounted(testCase)
% the map's stimulator rows name a probe that is no element of the batch.
% INVERTED 2026-12-02 for [kept epoch-file documents cite carry rows] (it
% asserted no carry note; then it cited carry-191), and again 2026-12-26 for
% [an unmatched stimulus log is carried as v1]: with no presentation the
% archive cites carry-222, once, and no carry-191 note
stem = 'wb_s0';
rows = sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
    'ghost\t1\tstimulator\tvis:mk1\tL\n' 'ghost\t1\tstimulator\tvis:e1\tL\n']);
[~, result, rep] = stimLogBatchRows(testCase, stem, 'c7', rows, {}, true);
verifyEqual(testCase, rep.stimulus_log_archives_seen, 1, 'the denominator');
verifyEqual(testCase, rep.stimulus_log_kept_no_presentation, 1);
verifyEqual(testCase, rep.stimulus_log_to_presentation, 0);
verifyStimLogArchiveKeptAsV1(testCase, result, [stem '_arc']);
verifyOneCarry222Note(testCase, result, [stem '_arc']);
end

function testAStimulusLogWithTwoStimulatorsIsCarriedAndCounted(testCase)
% two stimulators on the map, both of L, and no presentation. UPDATED
% 2026-12-26 for [an unmatched stimulus log is carried as v1]: counted
% stimulus_log_kept_no_presentation (stimulus_log_kept_no_stimulator before),
% citing carry-222
stem = 'wb_s3';
rows = sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
    'vis\t1\tstimulator\tvis:mk1\tL\n' 'vis2\t1\tstimulator\tvis:e1\tL\n']);
sid = stimLogSid('c8');
[~, result, rep] = stimLogBatchRows(testCase, stem, 'c8', rows, ...
    {elementV1([stem '_stim2'], sid, 'vis2', 1, 'stimulator', [stem '_spec'])}, true);
verifyEqual(testCase, rep.stimulus_log_archives_seen, 1, 'the denominator');
verifyEqual(testCase, rep.stimulus_log_kept_no_presentation, 1);
verifyEqual(testCase, rep.stimulus_log_to_presentation, 0);
verifyStimLogArchiveKeptAsV1(testCase, result, [stem '_arc']);
verifyOneCarry222Note(testCase, result, [stem '_arc']);
end

function testAStimulusLogWithOnePresentationIsUnchangedByTheStimulatorSubjectRule(testCase)
% CONTROL: a log matching exactly one presentation (every corpus log: 2,659
% of 2,659) is owned by it, whatever the map's subjects; it is not carried,
% even with two animals on the rig
stem = 'wb_sp';
rows = sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
    'vis\t1\tstimulator\tvis:mk1\tL\n' 'vis\t1\tstimulator\tvis:e1\tM\n']);
sid = stimLogSid('c9');
[~, result, rep] = stimLogBatchRows(testCase, stem, 'c9', rows, ...
    {subjectV1([stem '_spec2'], sid, 'M'), ...
    presentationV1([stem '_pres1'], sid, 't0001', [stem '_stim'])}, false);
verifyEqual(testCase, rep.stimulus_log_archives_seen, 1, 'the denominator');
verifyEqual(testCase, rep.stimulus_log_to_presentation, 1);
verifyEqual(testCase, rep.stimulus_log_kept_no_presentation, 0);
docs = cellfun(@(d) d.toStruct(), result.migrated, 'UniformOutput', false);
logs = stimLogBodies(docs);
assertNumElements(testCase, logs, 2);
for k = 1:numel(logs)
    verifyEqual(testCase, ownerIdsOf(logs{k}), {[stem '_pres1']});
end
verifyEmpty(testCase, stimLogCarryNotes(result, [stem '_arc']));
end

function verifyStimLogArchiveKeptAsV1(testCase, result, arcId)
docs = cellfun(@(d) d.toStruct(), result.migrated, 'UniformOutput', false);
ids = cellfun(@(d) char(did2.document.idOf(d)), docs, 'UniformOutput', false);
k = find(strcmp(ids, arcId), 1);
assertNotEmpty(testCase, k, 'the archive is kept');
verifyEqual(testCase, char(docs{k}.document_class.schema_version), 'did_v1', ...
    'the archive is kept as v1');
verifyEmpty(testCase, stimLogBodies(docs), 'no log body is written');
verifyFalse(testCase, any(cellfun(@(d) strcmp(char(d.document_class.class_name), ...
    'manipulation') && isfield(did2.document.blockOf(d, 'statement'), 'variable') ...
    && strcmp(char(did2.document.blockOf(d, 'statement').variable.node), 'NCIT:C41210'), docs)), ...
    'no fallback manipulation is written');
end

function verifyOneCarry222Note(testCase, result, arcId)
% [an unmatched stimulus log is carried as v1]: one carried_as_v1 note for
% the archive, citing carry-222 (needs_mapping), and no other carry row
notes = stimLogCarryNotes(result, arcId);
assertNumElements(testCase, notes, 1, 'one carry note for the archive');
verifyTrue(testCase, startsWith(notes{1}, '[carry-222] needs_mapping: '), notes{1});
verifyTrue(testCase, contains(notes{1}, 'matches no stimulus presentation'), notes{1});
verifyFalse(testCase, contains(notes{1}, 'carry-170') || contains(notes{1}, 'carry-191'), notes{1});
end

function notes = stimLogCarryNotes(result, arcId)
% the carried_as_v1 note DETAILs the batch records for ARCID
notes = {};
if ~isfield(result, 'summary') || ~isfield(result.summary, 'migration_notes') ...
        || ~isfield(result.summary.migration_notes, 'carried_as_v1')
    return;
end
c = result.summary.migration_notes.carried_as_v1;
for k = 1:numel(c.ids)
    if strcmp(char(c.ids{k}), arcId)
        notes{end+1} = char(c.details{k}); %#ok<AGROW>
    end
end
end

function testAStimulusLogBesideARecordingRebuildsOnlyItsOwnClock(testCase)
% VH-Lab/DID-matlab#613, second half (Test code run 47926386503 on b5b774ca:
% B and Dab 1242 failures each, every one a vhvis_spike2 stimulus log read
% back with ["dev_local_time","dev_local_time"]). B's epochs are read by a
% recording system (vhspike2) and a stimulus system (vhvis_spike2), each
% stating the epoch's dev_local_time with the same t0_t1. Under the time
% model each is the epoch's time on that clock for its own device; the log,
% owned by its presentation (which names no system), finds its clocks
% through its reader's system, and must keep only that system's device's
% time, not the recording device's too.
did2.unittest.helpers.timeModelSchema(testCase);
[bodies, result, rep] = stimLogBatch(testCase, 'wb_slr', 'd2', 1, 'L', true);
assertEqual(testCase, rep.stimulus_log_to_presentation, 1, 'premise: the log moves to its presentation');
assertEqual(testCase, rep.archive_docs_retired, 2, 'premise: both archives retired');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
cls = 'daqreader_mfdaq_epochdata_ingested';
verifyTrue(testCase, isfield(r.compared_after_batch_pass_by_class, cls), describe(r));
for a = {'wb_slr_arc', 'wb_slr_rarc'}
    verifyEmpty(testCase, archiveFailure(r, a{1}), ...
        [a{1} ' rebuilds its own one clock: ' describe(r)]);
end
verifyFalse(testCase, isfield(r.failures_by_class, cls), describe(r));
end

function testAStimulusLogKeepsItsDevicesClockOverAnUnownedTimeOnItsEpoch(testCase)
% DID-matlab corpus run 50704017720 (V2 fa729a9b): 1174 of B's 1242
% vhvis_spike2 stimulus logs rebuilt ["dev_local_time","dev_local_time"],
% t0_t1 [[0,0],[t1,t1]]: one per epoch that holds an element_epoch. Since
% [an unlabelled unit is a group] (2026-12-16) B's unlabelled units'
% element_epochs migrate, and each is read on the epoch time
% resolveEpochProbemap mints for it, which names no clock owner when the
% two systems state the same reading (epochReadingOwners finds two). No
% statement naming another system names that time, so the log read it as
% its own clock beside its device's. An unowned time on the epoch is the
% log's clock only when its device states none.
did2.unittest.helpers.timeModelSchema(testCase);
[bodies, result, rep] = stimLogBatch(testCase, 'wb_slu', 'd3', 1, 'L', true);
assertEqual(testCase, rep.stimulus_log_to_presentation, 1, 'premise: the log moves to its presentation');
final = cellfun(@(d) asStruct(d), result.migrated, 'UniformOutput', false);
owned = final(cellfun(@(b) strcmp(b.document_class.class_name, 'time_reference') ...
    && ~isempty(edgeOf(b, 'clock_owner_id')) && ~isempty(edgeOf(b, 'frame_id')), final));
assertNotEmpty(testCase, owned, 'premise: the epoch holds a device''s time');
tr = did2.document.blockOf(owned{1}, 'time_reference');
unowned = did2.convert.epochTime(edgeOf(owned{1}, 'frame_id'), 'dev_local_time', ...
    double(tr.value.start.seconds), double(tr.value.('end').seconds), ...
    'SessionId', stimLogSid('d3'));
assertEmpty(testCase, edgeOf(asStruct(unowned), 'clock_owner_id'), 'premise: the added time names no owner');
result.migrated{end+1} = unowned;
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
cls = 'daqreader_mfdaq_epochdata_ingested';
verifyTrue(testCase, isfield(r.compared_after_batch_pass_by_class, cls), describe(r));
for a = {'wb_slu_arc', 'wb_slu_rarc'}
    verifyEmpty(testCase, archiveFailure(r, a{1}), ...
        [a{1} ' rebuilds its own one clock: ' describe(r)]);
end
verifyFalse(testCase, isfield(r.failures_by_class, cls), describe(r));
end

function sid = stimLogSid(tail)
sid = ['41268b6f5c6a3d4e_00000000000000' tail];
end

function [bodies, result, rep] = stimLogBatch(testCase, stem, tail, nPresentations, ...
        subjectString, withRecording)
% a stimulus epoch as B holds it: the vhvis_spike2 system's manifest naming
% the stimulator once per marker channel, its archive holding only
% channel_list.bin and the event file, and NPRESENTATIONS presentations of
% the stimulator in that epoch. SUBJECTSTRING (default 'L', the subject's)
% is the probe map's subject column. WITHRECORDING (default false) adds a
% recording system (an intan1 n-trode of the subject, its manifest and its
% archive) in the same epoch.
if nargin < 5; subjectString = 'L'; end
if nargin < 6; withRecording = false; end
sid = stimLogSid(tail);
rows = sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
    'vis\t1\tstimulator\tvis:mk1\t%s\n' 'vis\t1\tstimulator\tvis:e1\t%s\n'], ...
    subjectString, subjectString);
extra = {};
for p = 1:nPresentations
    extra{end+1} = presentationV1(sprintf('%s_pres%d', stem, p), sid, 't0001', ...
        [stem '_stim']); %#ok<AGROW>
end
[bodies, result, rep] = stimLogBatchRows(testCase, stem, tail, rows, extra, withRecording);
end

function [bodies, result, rep] = stimLogBatchRows(testCase, stem, tail, rows, extra, ...
        withRecording)
% stimLogBatch's epoch with the stimulus system's probe map ROWS (a char,
% header line included) and the v1 bodies EXTRA (a cell) added after it;
% the subject L (<stem>_spec) and the stimulator vis|1 (<stem>_stim) are
% always in the batch
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = stimLogSid(tail);
arc = archiveV1([stem '_arc'], sid, 't0001', ['rdr_' stem '_daq']);
keep = ismember({arc.files.file_info.name}, {'channel_list.bin', 'evmktx_group1_seg.nbf_1'});
arc.files.file_info = arc.files.file_info(keep);
bodies = {sessionV1([stem '_sess'], sid), subjectV1([stem '_spec'], sid, 'L'), ...
    elementV1([stem '_stim'], sid, 'vis', 1, 'stimulator', [stem '_spec']), ...
    daqsystemV1([stem '_daq'], sid, 'vis', [stem '_nav']), ...
    manifestV1([stem '_efi'], sid, 't0001', [stem '_nav'], rows), ...
    arc};
if withRecording
    bodies = [bodies, {elementV1([stem '_probe'], sid, 'p', 1, 'n-trode', [stem '_spec']), ...
        daqsystemV1([stem '_rdaq'], sid, 'intan1', [stem '_rnav']), ...
        manifestV1([stem '_refi'], sid, 't0001', [stem '_rnav'], ...
            sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
            'p\t1\tn-trode\tintan1:ai1-2\tL\n'])), ...
        archiveV1([stem '_rarc'], sid, 't0001', ['rdr_' stem '_rdaq'])}];
end
bodies = [bodies, reshape(extra, 1, [])];
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
end

function v1 = presentationV1(id, sid, epochId, elementId)
% a v1 stimulus_presentation as ndi.app.stimulus.decoder writes it (NDI-matlab
% +ndi/+app/+stimulus/decoder.m): the stimulator edge, the epoch, the
% playlist, and presentation_time.bin attached
v1 = struct();
v1.document_class = struct( ...
    'definition', '$NDIDOCUMENTPATH/stimulus/stimulus_presentation.json', ...
    'validation', '$NDISCHEMAPATH/stimulus/stimulus_presentation_schema.json', ...
    'class_name', 'stimulus_presentation', 'property_list_name', 'stimulus_presentation', ...
    'class_version', 1, 'superclasses', struct('definition', ...
        {'$NDIDOCUMENTPATH/base.json', '$NDIDOCUMENTPATH/epochid.json'}));
v1.base = struct('id', id, 'session_id', sid, 'name', '', ...
    'datestamp', '2024-03-22T23:52:40.897Z');
v1.depends_on = struct('name', 'stimulus_element_id', 'value', elementId);
v1.epochid = struct('epochid', epochId);
v1.stimulus_presentation = struct('presentation_order', [1; 2; 1], ...
    'stimuli', struct('parameters', {struct('angle', 0), struct('angle', 90)}));
v1.files = struct('file_list', {{'presentation_time.bin'}}, 'file_info', ...
    struct('name', 'presentation_time.bin', 'locations', struct('delete_original', 0, ...
        'uid', [id '_pt'], 'location', ['ndic://ds/' id '_pt'], 'parameters', '', ...
        'location_type', 'ndicloud', 'ingest', 0)));
end

function logs = stimLogBodies(docs)
% the opaque bodies whose notes open with the stimulus-log key
logs = {};
for k = 1:numel(docs)
    d = docs{k};
    if strcmp(char(d.document_class.class_name), 'opaque_body') && ...
            isfield(did2.document.blockOf(d, 'data_body'), 'notes') && ...
            startsWith(char(did2.document.blockOf(d, 'data_body').notes), 'The stimulus log of epoch ')
        logs{end+1} = d; %#ok<AGROW>
    end
end
end

function ids = ownerIdsOf(b)
ids = {};
deps = b.depends_on;
if isstruct(deps); deps = num2cell(deps); end
for k = 1:numel(deps)
    if strcmp(char(deps{k}.name), 'owner_id')
        v = '';
        if isfield(deps{k}, 'document_id'); v = char(deps{k}.document_id); end
        if isempty(v) && isfield(deps{k}, 'value'); v = char(deps{k}.value); end
        ids{end+1} = v; %#ok<AGROW>
    end
end
end

function v = edgeValue(b, name)
v = '';
deps = b.depends_on;
if isstruct(deps); deps = num2cell(deps); end
for k = 1:numel(deps)
    if strcmp(char(deps{k}.name), name)
        if isfield(deps{k}, 'document_id'); v = char(deps{k}.document_id); end
        if isempty(v) && isfield(deps{k}, 'value'); v = char(deps{k}.value); end
        return;
    end
end
end

function verifyArchiveSegmentsDeferred(testCase, r, nSources, nOk)
% the report's DEFERRED TO THE SECOND PASS block: its denominator, the
% archive's analog segment-length field, counted on NSOURCES sources, NOK of
% them clean at the DID stage. The fixture archive has no digital channel, so
% its digital length is rebuilt as the writer's default, not deferred
% ([archive with no digital channel], Jess Haley, 2026-11-19; INVERTED from
% both fields deferred)
cls = 'daqreader_mfdaq_epochdata_ingested';
d = r.deferred_to_second_pass;
verifyEqual(testCase, d.sources_compared, r.sources_compared, 'the denominator');
verifyEqual(testCase, d.sources, nSources, describe(r));
verifyEqual(testCase, d.sources_ok, nOk, describe(r));
verifyEqual(testCase, d.values, nSources, describe(r));
verifyEqual(testCase, {d.fields.path}, {[cls '.parameters.sample_analog_segment']}, describe(r));
verifyEqual(testCase, unique({d.fields.class_name}), {cls});
verifyEqual(testCase, [d.fields.sources], nSources);
verifyTrue(testCase, all(contains({d.fields.decision}, ...
    'archive segment lengths measured after the second pass')));
end

function v1 = reverseFileList(v1)
v1.files.file_list = flipud(v1.files.file_list(:));
end

function k = archiveIndex(bodies)
k = find(cellfun(@(b) strcmp(b.document_class.class_name, ...
    'daqreader_mfdaq_epochdata_ingested'), bodies));
end

function c = archiveTemplateFileList()
thisDir = fileparts(mfilename('fullpath'));
tmpl = jsondecode(fileread(fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', ...
    'daqreader_mfdaq_epochdata_ingested.json')));
c = tmpl.files.file_list;
end

function testARetiredArchiveWhoseValueTheBatchDoesNotHoldIsLost(testCase)
% the same archive, its v1 epoch and its second segment's place changed after
% the migration: the rebuilt document states what the batch holds, so both
% differences are reported lost (a check that cannot fail proves nothing)
[bodies, result] = archiveBatch(testCase, 'wb_arcx', 'b7');
k = find(cellfun(@(b) strcmp(b.document_class.class_name, ...
    'daqreader_mfdaq_epochdata_ingested'), bodies));
bodies{k}.epochid.epochid = 't9999';
bodies{k}.files.file_info(3).locations.location = 'ndic://ds/elsewhere';
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
f = archiveFailure(r, 'wb_arcx_arc');
assertNotEmpty(testCase, f, describe(r));
verifyTrue(testCase, any(strcmp(f.lost, 'epochid.epochid')), describe(r));
verifyTrue(testCase, any(strcmp(f.lost, 'files.file_info(3).locations.location')), describe(r));
end

function testAnArchiveAfterTheSecondPassIsRebuiltByName(testCase)
% NDI-matlab's second pass converts the channel group to a sampled_body whose
% members are body_data_<k> ([migrated body members renamed]), removes the
% evenly spaced time, channel_list.bin ([channel list rows get v2 homes]) and
% the events file ([unpacked events file is removed]) and writes each event
% channel as an observation (Jess Haley, 2026-11-17). The archive is still
% found (its sampled_body holds its location uids) and rebuilt: every v1 file
% NAME comes back in the writer's place, and only the v1 LOCATIONS of the
% removed files are not rebuilt (no v2 document names their uid; the file
% stays in NDI's store, unreferenced). Those of channel_list.bin (entry 1)
% and the events file (entry 6) are an accepted loss ([removed file
% locations are an accepted loss], Jess Haley, 2026-11-18), and so are those
% of the removed evenly spaced time segments (entries 4 and 5, [removed time
% segment locations are an accepted loss], Jess Haley, 2026-11-19): listed
% and counted, and nothing is lost
[bodies, result] = archiveBatch(testCase, 'wb_arc2', 'bb');
result2 = secondPassOf(result, false);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result2);
cls = 'daqreader_mfdaq_epochdata_ingested';
verifyTrue(testCase, isfield(r.compared_after_batch_pass_by_class, cls), describe(r));
% clean at the DID stage: nothing lost, invented or unplaced, only the two
% segment lengths deferred to the second pass
verifyEmpty(testCase, archiveFailure(r, 'wb_arc2_arc'), describe(r));
name = 'removed archive file location';
acc = r.accepted_losses(strcmp({r.accepted_losses.name}, name));
assertNotEmpty(testCase, acc, describe(r));
verifyEqual(testCase, r.accepted_losses_by_name.(matlab.lang.makeValidName(name)), numel(acc));
verifyTrue(testCase, all(contains({acc.decision}, 'removed file locations are an accepted loss')));
verifyTrue(testCase, all(strcmp({acc.source_id}, 'wb_arc2_arc')));
verifyTrue(testCase, all(startsWith({acc.path}, {'files.file_info(1).locations', ...
    'files.file_info(4).locations', 'files.file_info(5).locations', ...
    'files.file_info(6).locations'})), strjoin({acc.path}, ', '));
verifyTrue(testCase, all(contains({acc.decision}, ...
    'removed time segment locations are an accepted loss')));
for k = [1 4 5 6]
    verifyTrue(testCase, any(strcmp({acc.path}, sprintf('files.file_info(%d).locations.uid', k))), ...
        sprintf('entry %d accepted: %s', k, strjoin({acc.path}, ', ')));
    verifyTrue(testCase, any(strcmp({acc.path}, sprintf('files.file_info(%d).locations.location', k))), ...
        sprintf('entry %d accepted: %s', k, strjoin({acc.path}, ', ')));
end
verifyEqual(testCase, r.accepted_losses_total, numel(r.accepted_losses));
verifyArchiveSegmentsDeferred(testCase, r, 1, 1);
end

function testRemovedFileLocationsAreAcceptedOnlyWhenRemoved(testCase)
% [removed file locations are an accepted loss] covers a file the second pass
% removed, never one still carried: the same archive with channel_list.bin
% kept (its body still there, so its location is rebuilt from the body) has
% no accepted location loss for it, and a v1 location of that kept file that
% the body does not hold is still lost (a check that cannot fail proves
% nothing)
[bodies, result] = archiveBatch(testCase, 'wb_arc5', 'be');
result2 = secondPassOf(result, false, {'channel_list.bin'});
assertNotEmpty(testCase, find(cellfun(@(d) strcmp(slotOf(asStruct(d)), 'channel_list.bin'), ...
    result2.migrated), 1), 'the channel_list.bin body is kept');
k = find(cellfun(@(b) strcmp(b.document_class.class_name, ...
    'daqreader_mfdaq_epochdata_ingested'), bodies));
bodies{k}.files.file_info(1).locations.location = 'ndic://ds/elsewhere';
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result2);
f = archiveFailure(r, 'wb_arc5_arc');
assertNotEmpty(testCase, f, describe(r));
verifyTrue(testCase, any(strcmp(f.lost, 'files.file_info(1).locations.location')), describe(r));
acc = r.accepted_losses(strcmp({r.accepted_losses.name}, 'removed archive file location'));
verifyFalse(testCase, any(startsWith({acc.path}, 'files.file_info(1).')), strjoin({acc.path}, ', '));
verifyTrue(testCase, any(strcmp({acc.path}, 'files.file_info(6).locations.uid')), ...
    strjoin({acc.path}, ', '));
end

function testKeptTimeSegmentLocationsAreNotAccepted(testCase)
% [removed time segment locations are an accepted loss] (Jess Haley,
% 2026-11-19) covers a time segment the second pass removed, never one still
% carried: with the time body kept (as for an unevenly spaced time channel
% the pass does not drop), a v1 location of a segment that the body does not
% hold is still lost and not accepted, while the removed channel_list.bin
% and events file are (a check that cannot fail proves nothing)
[bodies, result] = archiveBatch(testCase, 'wb_arc6', 'bf');
result2 = secondPassOf(result, false, {'ti_group1_seg.nbf_#'});
assertNotEmpty(testCase, find(cellfun(@(d) strcmp(slotOf(asStruct(d)), 'ti_group1_seg.nbf_#'), ...
    result2.migrated), 1), 'the time body is kept');
k = find(cellfun(@(b) strcmp(b.document_class.class_name, ...
    'daqreader_mfdaq_epochdata_ingested'), bodies));
bodies{k}.files.file_info(4).locations.location = 'ndic://ds/elsewhere';
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result2);
f = archiveFailure(r, 'wb_arc6_arc');
assertNotEmpty(testCase, f, describe(r));
verifyTrue(testCase, any(strcmp(f.lost, 'files.file_info(4).locations.location')), describe(r));
acc = r.accepted_losses(strcmp({r.accepted_losses.name}, 'removed archive file location'));
verifyFalse(testCase, any(startsWith({acc.path}, {'files.file_info(4).', 'files.file_info(5).'})), ...
    strjoin({acc.path}, ', '));
for e = [1 6]
    verifyTrue(testCase, any(strcmp({acc.path}, sprintf('files.file_info(%d).locations.uid', e))), ...
        strjoin({acc.path}, ', '));
end
end

function testAnArchiveWhoseGroupHasItsOwnOwnerIsRebuiltTheSame(testCase)
% [non-specimen channel groups get their own owner]: a group owned by another
% observation of the same epoch and system reads back the same epoch, clock
% and reader. Both read back clean (the removed files' locations are accepted
% losses, [removed file locations are an accepted loss] and [removed time
% segment locations are an accepted loss]), so the epoch (epochid), the
% clock and the reader (depends_on) are matched in both
[bodies, result] = archiveBatch(testCase, 'wb_arc3', 'bc');
r0 = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), secondPassOf(result, false));
r1 = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), secondPassOf(result, true));
cls = 'daqreader_mfdaq_epochdata_ingested';
for r = {r0, r1}
    verifyTrue(testCase, isfield(r{1}.compared_after_batch_pass_by_class, cls), describe(r{1}));
    verifyEmpty(testCase, archiveFailure(r{1}, 'wb_arc3_arc'), describe(r{1}));
end
verifyEqual(testCase, sort({r1.accepted_losses.path}), sort({r0.accepted_losses.path}), ...
    'the same values accepted with either owner');
end

function testASecondPassBodyWhoseNamesCannotBeRebuiltIsUnplaced(testCase)
% the group's channel type removed: its names cannot be rebuilt, which is
% reported (a check that cannot fail proves nothing)
[bodies, result] = archiveBatch(testCase, 'wb_arc4', 'bd');
result2 = secondPassOf(result, false);
for k = 1:numel(result2.migrated)
    b = result2.migrated{k};
    if strcmp(b.document_class.class_name, 'sampled_body')
        if ~isfield(b, 'base') && isfield(b, 'id')
            % a flat body (did-schema #414): the fields are its top level
            b = rmfield(b, intersect({'filename', 'file_name', 'conditions'}, fieldnames(b)));
        else
            for blk = {'data_body', 'opaque_body'}
                if isfield(b, blk{1}) && isfield(b.(blk{1}), 'filename')
                    b.(blk{1}) = rmfield(b.(blk{1}), 'filename');
                end
            end
            b.data_body = rmfield(b.data_body, 'conditions');
        end
        result2.migrated{k} = b;
    end
end
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result2);
f = archiveFailure(r, 'wb_arc4_arc');
assertNotEmpty(testCase, f, describe(r));
verifyNotEmpty(testCase, f.unplaced, describe(r));
verifyTrue(testCase, any(contains(f.lost, 'files.file_info(2).name')), describe(r));
end

function result = secondPassOf(result, ownOwner, kept)
% the archive's pass-1 bodies as NDI-matlab's second pass leaves them under
% the 2026-11-17 decisions (see testIngestedArchiveFiles for the shape): the
% analog group a sampled_body (members body_data_<k>, 2 segments of 1e6
% samples), the evenly spaced time, channel_list.bin and the events file
% removed, the marker channel an observation of the epoch. OWNOWNER: the
% group is owned by a new observation of the same epoch and system. KEPT
% (optional): slots whose body the pass keeps (as it keeps a channel list it
% cannot rebuild exactly)
if nargin < 3; kept = {}; end
final = cellfun(@(d) asStruct(d), result.migrated, 'UniformOutput', false);
T = @(node, name) struct('node', node, 'name', name);
keep = true(1, numel(final));
added = {};
for k = 1:numel(final)
    b = final{k};
    if ~strcmp(b.document_class.class_name, 'opaque_body'); continue; end
    slot = slotOf(b);
    switch slot
        case {'channel_list.bin', 'ti_group1_seg.nbf_#', 'evmktx_group1_seg.nbf_#'}
            keep(k) = any(strcmp(slot, kept));
        case 'ai_group1_seg.nbf_#'
            owners = {b.depends_on(strcmp({b.depends_on.name}, 'owner_id')).document_id};
            rec = final{find(cellfun(@(x) strcmp(did2.document.idOf(x), owners{1}), final), 1)};
            flat = ~isfield(b, 'base') && isfield(b, 'id');   % did-schema #414: fields at the top level
            tref = {rec.depends_on(strcmp({rec.depends_on.name}, 'time_reference_id')).document_id};
            b.document_class.class_name = 'sampled_body';
            cov = @(v, f, x) setfield(struct('variable', v, 'along', 1), f, x); %#ok<SFLD>
            dataBlk = struct('dimensions', {{struct('term', T('om:Time', 'time'), 'n', 1500000, ...
                'chunk', 1e6), struct('term', T('NCIT:C44170', 'Channel'), 'n', 2)}}, ...
                'covariates', {{struct('variable', T('om:Time', 'time'), 'along', 0, ...
                'origin', 0, 'spacing', 1/30000), ...
                cov(T('EMPTY:0000370', 'analog input channel'), 'count', [1 2]), ...
                cov(T('AFO:AFQ_0000202', 'signal offset configuration'), 'numeric', [0 0]), ...
                cov(T('NCIT:C70774', 'Unit Conversion Factor'), 'numeric', [1 1]), ...
                cov(T('EMPTY:0000374', 'time channel'), 'numeric', [1 1])}});
            bodyConditions = struct('variable', T('NCIT:C44170', 'Channel'), ...
                'term', T('EMPTY:0000370', 'analog input channel'));
            if flat
                b.dimensions = dataBlk.dimensions;
                b.covariates = dataBlk.covariates;
                b.conditions = bodyConditions;
            else
                b.data = dataBlk;
                b.data_body.conditions = bodyConditions;
            end
            if ownOwner
                acq = {rec.depends_on(strcmp({rec.depends_on.name}, 'acquisition_system_id')).document_id};
                o = struct('document_class', struct('class_name', 'observation'), ...
                    'base', struct('id', 'own_owner'), ...
                    'depends_on', struct('name', [repmat({'time_reference_id'}, 1, numel(tref)), ...
                        repmat({'acquisition_system_id'}, 1, numel(acq))], 'document_id', [tref, acq]));
                if flat; o = rmfield(o, 'base'); o.id = 'own_owner'; end
                added{end+1} = o; %#ok<AGROW>
                i = find(strcmp({b.depends_on.name}, 'owner_id'));
                b.depends_on(i(1)).document_id = 'own_owner';
                b.depends_on(i(2:end)) = [];
            end
            final{k} = b;
            mk = struct('document_class', struct('class_name', 'observation'), ...
                'base', struct('id', 'mk_obs'), ...
                'observation', struct('conditions', struct('variable', ...
                    T('EMPTY:0000377', 'marker channel'), 'count', 1)), ...
                'depends_on', struct('name', 'time_reference_id', 'document_id', tref(1)));
            if flat
                mk.id = 'mk_obs';
                mk.conditions = mk.observation.conditions;
                mk = rmfield(mk, {'base', 'observation'});
            end
            added{end+1} = mk; %#ok<AGROW>
    end
end
result.migrated = [final(keep), added];
end

function s = slotOf(b)
s = '';
if ~isfield(b, 'base') && isfield(b, 'id')
    % a flat body (did-schema #414): its filename is at the top level, named
    % `file_name` on the switched schema ([field renames for consistency])
    f = did2.schema.renamedFieldOf(b, 'filename');
    if isfield(b, f) && ~isempty(b.(f)); s = char(b.(f)); end
    return;
end
for blk = {'data_body', 'opaque_body'}
    if isfield(b, blk{1}) && isstruct(b.(blk{1})) && isfield(b.(blk{1}), 'filename') ...
            && ~isempty(b.(blk{1}).filename)
        s = char(b.(blk{1}).filename);
        return;
    end
end
end

function b = asStruct(d)
b = d;
if isa(d, 'did2.document'); b = d.toStruct(); end
end

function f = archiveFailure(r, id)
f = [];
for k = 1:numel(r.failures)
    if strcmp(r.failures(k).source_id, id)
        f = r.failures(k);
    end
end
end

function [bodies, result, rep] = archiveBatch(testCase, stem, tail, editArchive)
% an ingested epoch as B and Dab hold it: the epochfiles_ingested manifest,
% and the v1 archive mfdaq.m ingest_epochfiles wrote for the same epoch and
% reader (NDI-matlab 73f46d1): the template's file_list, channel_list.bin and
% the segments attached in the writer's order, one clock. EDITARCHIVE
% (optional) changes the v1 archive before the migration.
arguments
    testCase
    stem
    tail
    editArchive = []
end
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = ['41268b6f5c6a3d4e_00000000000000' tail];
bodies = {sessionV1([stem '_sess'], sid), subjectV1([stem '_spec'], sid, 'L'), ...
    elementV1([stem '_probe'], sid, 'p', 1, 'n-trode', [stem '_spec']), ...
    daqsystemV1([stem '_daq'], sid, 'intan1', [stem '_nav']), ...
    manifestV1([stem '_efi'], sid, 't0001', [stem '_nav'], ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'p\t1\tn-trode\tintan1:ai1-2\tL\n'])), ...
    archiveV1([stem '_arc'], sid, 't0001', ['rdr_' stem '_daq'])};
if ~isempty(editArchive)
    bodies{end} = editArchive(bodies{end});
end
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
end

function testAProbeWhoseObservesRelationWasRetiredIsComparedAfterThePass(testCase)
% A recording observation carries the probe's (instrument, specimen) pair;
% the element's inverse reads the specimen there, so the probe is compared
% (not counted CHANGED BY A BATCH PASS) and its subject_id is not lost.
% INVERTED 2026-11-27 for [no observes relation in v2] (Jess Haley,
% 2026-11-26): pass 1 writes no `observes`, so resolveEpochProbemap retires
% none (it retired 1) and no document of the probe is removed: it is compared
% as an ordinary source, not after a batch pass (it was), and its subject is
% still read from the observation, not deferred.
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = '41268b6f5c6a3d4e_00000000000000b3';
bodies = {sessionV1('wb_sess_doc_o', sid), subjectV1('wb_spec_o', sid, 'L'), ...
    elementV1('wb_probe_o', sid, 'p', 1, 'n-trode', 'wb_spec_o'), ...
    daqsystemV1('wb_daq_o', sid, 'intan1', 'wb_nav_o'), ...
    manifestV1('wb_efi_o', sid, 't0001', 'wb_nav_o', ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'p\t1\tn-trode\tintan1:ai27-28,45;di0-2\tL\n']))};
% the probe's edges as ndi.element/newdocument writes them: underlying_element_id
% (empty for a probe) then subject_id
bodies{3}.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
    'value', {'', 'wb_spec_o'});
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
assertEqual(testCase, rep.observes_retired, 0, ...
    'premise: pass 1 wrote no observes relation, so none was retired');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyFalse(testCase, isfield(r.changed_by_class, 'element'), describe(r));
verifyFalse(testCase, isfield(r.compared_after_batch_pass_by_class, 'element'), describe(r));
verifyFalse(testCase, any(strcmp({r.deferred_to_second_pass.fields.class_name}, 'element')), ...
    'the probe''s subject was deferred though its observation names it');
for k = 1:numel(r.failures)
    if strcmp(r.failures(k).source_id, 'wb_probe_o')
        verifyFalse(testCase, any(startsWith(r.failures(k).lost, 'depends_on')), describe(r));
        verifyFalse(testCase, any(strcmp(r.failures(k).lost, 'element.direct')), describe(r));
    end
end
end

function testAProbeWithASortedUnitReadsItsSubjectFromItsRecordingOnly(testCase)
% the probe's recording observation names its specimen (no `observes`
% relation since [no observes relation in v2], Jess Haley, 2026-11-26; INVERTED
% 2026-11-27: it was retired, and the probe compared after the pass); the
% spike train of a unit sorted from it ([spike trains as epoch bodies]) is a
% second observation with the probe as instrument and the UNIT as entity. The
% unit (`derived_from` the probe) is not the probe's specimen, so subject_id
% and direct are rebuilt from the recording alone (Soph corpus run
% 44473899940: 61 probes reported "1 + their units" specimens and lost both)
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = '41268b6f5c6a3d4e_00000000000000b4';
probe = elementV1('wb_probe_u', sid, 'p', 1, 'n-trode', 'wb_spec_u');
probe.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
    'value', {'', 'wb_spec_u'});
unit = elementV1('wb_unit_u', sid, 'p_1', 1, 'spikes', 'wb_spec_u');
unit.depends_on = struct('name', {'underlying_element_id', 'subject_id'}, ...
    'value', {'wb_probe_u', 'wb_spec_u'});
unit.element.ndi_element_class = 'ndi.neuron';
unit.element.direct = 0;
bodies = {sessionV1('wb_sess_doc_u', sid), subjectV1('wb_spec_u', sid, 'L'), ...
    probe, unit, elementEpochV1('wb_ee_u', sid, 'wb_unit_u', 't0001'), ...
    daqsystemV1('wb_daq_u', sid, 'intan1', 'wb_nav_u'), ...
    manifestV1('wb_efi_u', sid, 't0001', 'wb_nav_u', ...
        sprintf(['name\treference\ttype\tdevicestring\tsubjectstring\n' ...
        'p\t1\tn-trode\tintan1:ai27-28,45;di0-2\tL\n']))};
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
% [sorted units are cells or groups]: a unit its sorting run labels single
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2', ...
    'UnitQualityLabels', {'wb_unit_u', 'single'});
result = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
[result, rep] = did2.convert.resolveEpochProbemap(result, 'Validate', true, ...
    'TargetVersion', 'did_v2');
assertEqual(testCase, rep.observes_retired, 0, ...
    'premise: pass 1 wrote no observes relation, so none was retired');
assertEqual(testCase, rep.spike_trains_emitted, 1, ...
    'premise: the unit has a spike train whose instrument is the probe');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyGreaterThan(testCase, r.sources_compared, 0, describe(r));
verifyFalse(testCase, any(strcmp({r.deferred_to_second_pass.fields.class_name}, 'element')), ...
    'the probe''s subject was deferred though its recording names it');
for k = 1:numel(r.failures)
    if strcmp(r.failures(k).source_id, 'wb_probe_u')
        verifyFalse(testCase, any(startsWith(r.failures(k).lost, 'depends_on')), describe(r));
        verifyFalse(testCase, any(strcmp(r.failures(k).lost, 'element.direct')), describe(r));
        verifyFalse(testCase, any(contains(r.failures(k).unplaced, 'specimens')), describe(r));
    end
end
end

function testAnOpenmindsSubjectRoundTripsWithTheSpeciesTextAccepted(testCase)
% INVERTED 2026-10-29 from testAnOpenmindsSubjectRoundTrips, which asserted the
% species' definition and synonym were LOST. Decided by Jess Haley, 2026-10-29
% [species text is the openMINDS equivalent] (did-schema
% V_eta_go_forward_class_audit.md): they are not stored in v2 (the registry
% records the openMINDS species instance as the term's equivalent), and "the
% round trip reports the v1 text as an accepted difference".
% JH's shapes (ndi.database.fun.openMINDSobj2ndi_document): a sex states no
% definition and round trips clean; a species states openMINDS's definition and
% synonym, and the round trip reports exactly those as accepted (equivalent)
sex = openmindsV1('wb_om_sex', 'openminds_subject', 'subject_id', 'BiologicalSex', ...
    'hermaphrodite', 'PATO:0001340', '', '');
species = openmindsV1('wb_om_sp', 'openminds_subject', 'subject_id', 'Species', ...
    'Caenorhabditis elegans', 'NCBITaxon:6239', ...
    'Caenorhabditis elegans is a species of nematode.', 'C. elegans');
out = did2.convert.v1_to_v2({sex}, 'Validate', false, 'TargetVersion', 'did_v2');
r = did2.convert.roundtrip.check(sex, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'openminds_subject (sex)', {});
out = did2.convert.v1_to_v2({species}, 'Validate', false, 'TargetVersion', 'did_v2');
r = did2.convert.roundtrip.check(species, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'openminds_subject (species)', {});
verifyTrue(testCase, all(ismember({'openminds.fields.definition', ...
    'openminds.fields.synonym'}, r.equivalent)), ...
    'the species text is reported as an accepted difference');
verifyTrue(testCase, r.ok);
end

function testAnOpenmindsSubjectIdIsReadBackThroughTheEquivalentList(testCase)
% [term equivalents recorded] (Jess Haley, 2026-10-27), the round trip read:
% the inverse compares a v1 `openminds_id` through did2.convert.
% openmindsIdRebuilds, the migrator's own test, so it accepts exactly the ids
% the migrator converts; the rebuilt field stays '' so a writer document that
% states no id (JH's) is not reported as inventing one
sex = openmindsV1('wb_om_sex2', 'openminds_subject', 'subject_id', 'BiologicalSex', ...
    'hermaphrodite', 'PATO:0001340', '', '');
out = did2.convert.v1_to_v2({sex}, 'Validate', false, 'TargetVersion', 'did_v2');
bodies = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
[v1, spec] = did2.convert.roundtrip.openminds_subject(bodies);
verifyEqual(testCase, v1.openminds.openminds_id, '');
k = find(strcmp({spec.same.path}, 'openminds.openminds_id'));
assertNumElements(testCase, k, 1, 'the inverse reads the id back');
iri = 'https://openminds.om-i.org/instances/biologicalSex/hermaphrodite';
fn = spec.same(k).fn;
verifyEqual(testCase, fn(iri, ''), ...
    did2.convert.openmindsIdRebuilds('PATO:0001340', iri), ...
    'the round trip accepts an id exactly when the migrator would convert it');
r = did2.convert.roundtrip.check(sex, out.migrated);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'openminds_subject (no id)', {});
end

function testAnOpenmindsElementWithAnIdAndADescriptionConverts(testCase)
% INVERTED 2026-11-10 from testAnOpenmindsElementWithAnIdAndADescriptionIsCarried
% ([openMINDS element leftovers carried], carry-128). Decided by Jess Haley,
% 2026-11-10 [openMINDS element description in notes] (did-schema
% did_v2_go_forward_class_audit.md): the description is the term assertion's
% notes and the openminds_id is not stored (an openMINDS export rebuilds it).
% Dab's shape: a cell type with an openMINDS id and a description, and each
% half alone
ct = openmindsV1('wb_om_ct', 'openminds_element', 'element_id', 'CellType', ...
    'type III BNST neuron', 'EMPTY:0000073', '', '');
ct.openminds.openminds_id = 'CellType/dc2f5dd6-5cea-477c-a035-ca2dd3e6649d';
ct.openminds.fields.description = 'A type of neuron.';
for half = {'both', 'id', 'description'}
    one = ct;
    if strcmp(half{1}, 'id')
        one.openminds.fields.description = '';
    elseif strcmp(half{1}, 'description')
        one.openminds.openminds_id = '';
    end
    out = did2.convert.v1_to_v2({one}, 'Validate', false, 'TargetVersion', 'did_v2');
    verifyFalse(testCase, any(strcmp({out.passthrough.id}, 'wb_om_ct')), ...
        ['converted with ' half{1}]);
    r = did2.convert.roundtrip.wholeBatch({one}, out);
    verifyEqual(testCase, r.sources_compared, 1);
    verifyEqual(testCase, r.sources_ok, 1, describe(r));
end
end

function testAnOpenmindsElementWithNeitherConverts(testCase)
% the other side of [openMINDS element leftovers carried]: a cell type stating
% neither an openminds_id nor a description still converts to the term
% assertion, and round trips clean
ct = openmindsV1('wb_om_ct2', 'openminds_element', 'element_id', 'CellType', ...
    'type III BNST neuron', 'EMPTY:0000073', '', '');
out = did2.convert.v1_to_v2({ct}, 'Validate', false, 'TargetVersion', 'did_v2');
r = did2.convert.roundtrip.check(ct, out.migrated);
verifyFalse(testCase, r.carried);
did2.unittest.helpers.verifyRoundTrip(testCase, r, 'openminds_element (converted)', {});
end

function testTheBatchIndexesAreReadFromTheWholeBatch(testCase)
% a batch pass calls v1_to_v2 on its own sub-batch, which re-indexes the batch
% (did2.convert.elementSubjects and the others) to THAT sub-batch; the report
% runs after every pass, so it indexes the whole batch again before an inverse
% reads it (a unit's subject_id rebuilt from its probe's: [unit direct and
% subject rebuild from the probe], Jess Haley, 2026-10-27)
sid = '41268b6f5c6a3d4e_00000000000000c3';
bodies = {subjectV1('wb_spec_ix', sid, 'L'), ...
    elementV1('wb_probe_ix', sid, 'p', 1, 'n-trode', 'wb_spec_ix')};
bodies = cellfun(@(b) jsondecode(jsonencode(b)), bodies, 'UniformOutput', false);
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
did2.convert.v1_to_v2({subject('wb_other_ix', 'x')}, 'Validate', false, ...
    'TargetVersion', 'did_v2');   % what a batch pass does
[~, found] = did2.convert.elementSubjects('get', 'wb_probe_ix');
verifyFalse(testCase, found, 'premise: the sub-batch call re-indexed the batch');
did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
[subjectId, found] = did2.convert.elementSubjects('get', 'wb_probe_ix');
verifyTrue(testCase, found, 'the report indexes the whole batch again');
verifyEqual(testCase, subjectId, 'wb_spec_ix');
end

% ===================== fixtures =========================================

function testADeferredPyraviewIsComparedOnEveryDocumentItsReRunMade(testCase)
% pass 1 defers a pyraview that names an epoch (did2:convert:needsEpochContext);
% did2.convert.epochMint (resolveDeferredPyraviews) re-runs it through
% v1_to_v2 once the epoch exists, and records what the re-run made of it
% (result.batch_pass_outputs). The whole-batch round trip compares the source
% on all of those documents and the epoch its anchor names. Before the record
% it was handed only the observation that holds the v1 id, and PRED's one
% pyraview read "no level body was emitted" (DID-matlab Test code run
% 43169466173, PR #450) while its level bodies were in the batch.
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
pv = pyraviewV1('high');
sid = pv.base.session_id;
bodies = {jsondecode(jsonencode(sessionV1('wb_pv_sess', sid))), pv};
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
assertEqual(testCase, numel(result.quarantine), 1, 'pass 1 defers the pyraview');
verifyEqual(testCase, result.quarantine(1).identifier, 'did2:convert:needsEpochContext');
[result, rep] = did2.convert.epochMint(result, 'Validate', false, 'TargetVersion', 'did_v2');
assertEqual(testCase, rep.pyraview_deferred_resolved, 1, 'epochMint folds it');
assertTrue(testCase, isfield(result, 'batch_pass_outputs'));
k = find(strcmp({result.batch_pass_outputs.id}, did2.document.idOf(pv)));
assertNumElements(testCase, k, 1, 'the pass records what the pyraview became');
rec = result.batch_pass_outputs(k);
verifyGreaterThan(testCase, numel(rec.output_ids), 1, 'more than the observation');
verifyTrue(testCase, any(strcmp(rec.output_ids, did2.document.idOf(pv))), 'the observation keeps the v1 id');
verifyNumElements(testCase, rec.context_ids, 1, 'the epoch its anchor names');
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyTrue(testCase, isfield(r.resolved_by_batch_pass_by_class, 'pyraview'), describe(r));
verifyFalse(testCase, isfield(r.changed_by_class, 'pyraview'), describe(r));
verifyFalse(testCase, isfield(r.failures_by_class, 'pyraview'), describe(r));
verifyEqual(testCase, r.sources_still_quarantined, 0);
% without the record: the reading of run 43169466173 (the check can fail)
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), rmfield(result, 'batch_pass_outputs'));
assertTrue(testCase, isfield(r.failures_by_class, 'pyraview'), describe(r));
f = r.failures(strcmp({r.failures.class_name}, 'pyraview'));
verifyTrue(testCase, any(strcmp(f(1).unplaced, 'no level body was emitted')), describe(r));
% one of its level bodies removed by a later step: changed, not compared
lv = '';
for j = 1:numel(result.migrated)
    s = result.migrated{j}.toStruct();
    if strcmp(char(s.document_class.class_name), 'sampled_body') ...
            && any(strcmp(rec.output_ids, char(did2.document.idOf(s))))
        lv = char(did2.document.idOf(s));
        break;
    end
end
assertNotEmpty(testCase, lv, 'a level body is among what it became');
keep = true(1, numel(result.migrated));
for j = 1:numel(result.migrated)
    keep(j) = ~strcmp(char(did2.document.idOf(result.migrated{j})), lv);
end
result.migrated = result.migrated(keep);
r = did2.convert.roundtrip.wholeBatch(did2.unittest.helpers.withStatedRigParts(bodies), result);
verifyTrue(testCase, isfield(r.changed_by_class, 'pyraview'), describe(r));
verifyFalse(testCase, isfield(r.failures_by_class, 'pyraview'), describe(r));
end

function d = pyraviewV1(band)
% makePyraviewDoc(probe, 'EST_VISUAL_PREDROGA', BAND) on corpus PRED's probe,
% as testRawV1RoundTripPyraview builds it (NDI-matlab main
% +ndi/+gui/+app/+pyraview/makePyraviewDoc.m, its filter from filterData.m)
sr = 20000;
t0 = 0;
t1 = 28.12495;
steps = [100 10 10 10 10 10 10];
d = did2.unittest.helpers.ndiDocument('pyraview', ...
    'Id', '41269628e2d51bf1_40a0cb9f87794ccb', ...
    'SessionId', '41269628e23756b9_c0d504560ca6769c', ...
    'Datestamp', '2026-05-14T14:37:57.977Z');
d.epochid = struct('epochid', 'EST_VISUAL_PREDROGA');
d.pyraview = struct('label', band, 'nativeRate', sr, 'nativeStartTime', t0, ...
    'channels', 16, 'dataType', 'double', 'decimationLevels', steps, ...
    'decimationSamplingRates', sr ./ cumprod(steps), ...
    'decimationStartTimes', t0 * ones(numel(steps), 1));
d.filter = struct('label', band, 'type', band, 'algorithm', 'chebyshev_1', ...
    'parameters', struct('sampleFrequency', sr, 'order', 4, ...
    'filterFrequency', 300, 'passBandRipple', 0.8, 'stopbandAttentuation', NaN));
d.epochclocktimes = struct('clocktype', 'dev_local_time', 't0_t1', [t0; t1]);
d = did2.unittest.helpers.setDependency(d, 'element_id', '41269628e2a03088_c085f412b5d8c08d');
info = struct('name', {}, 'locations', {});
for i = 1:numel(steps)
    info(i) = struct('name', sprintf('level%d.bin', i), 'locations', struct( ...
        'delete_original', 1, 'uid', sprintf('41269628e2d51ffe_40dc0fd6725017e%d', i), ...
        'location', sprintf('/tmp/tp88ff8093/pyraview_tpd8415b93_L%d.bin', i), ...
        'parameters', '', 'location_type', 'file', 'ingest', 1));
end
d.files.file_info = info;
d = jsondecode(jsonencode(d, 'ConvertInfAndNaN', false));
end

function [bodies, result] = cleanBatch()
% three subjects as ndi.subject.newdocument writes them: two convert, one with
% no local identifier is carried whole as v1 (carry-033)
bodies = {subject('wb_subj_1', 'mouse_1'), subject('wb_subj_2', 'mouse_2'), ...
    subject('wb_subj_3', '')};
result = did2.convert.v1_to_v2(did2.unittest.helpers.withStatedRigParts(bodies), 'Validate', false, 'TargetVersion', 'did_v2');
end

function v1 = subject(id, localId)
v1 = did2.unittest.helpers.ndiDocument('subject', 'Id', id, ...
    'SessionId', '41268b6f5c6a3d4e_00000000000000a1', 'Datestamp', '2024-06-01T12:00:00.000Z');
v1.subject.local_identifier = localId;
v1.subject.description = '';
v1 = jsondecode(jsonencode(v1));
end

function v1 = tableRow(id)
% an ontologyTableRow as NDI's writers make it: the template's one edge,
% `document_id`, and no subject edge
v1 = struct();
v1.base = struct('id', id, 'session_id', '41268b6f5c6a3d4e_00000000000000a1', ...
    'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.depends_on = struct('name', 'document_id', 'value', 'wb_subj_1');
v1.document_class = struct('definition', '$NDIDOCUMENTPATH/ontologyTableRow.json', ...
    'validation', '$NDISCHEMAPATH/ontologyTableRow_schema.json', ...
    'class_name', 'ontologyTableRow', 'property_list_name', 'ontologyTableRow', ...
    'class_version', 1, 'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.ontologyTableRow = struct('names', 'Weight', 'variableNames', 'weight', ...
    'ontologyNodes', 'PATO:0000128', 'data', struct('weight', 3));
v1 = jsondecode(jsonencode(v1));
end

function v1 = openmindsV1(id, cls, edge, type, name, node, definition, synonym)
v1 = struct();
v1.base = struct('id', id, 'session_id', '41268b6f5c6a3d4e_00000000000000a1', ...
    'name', '', 'datestamp', '2025-09-04T16:21:34.420Z');
v1.depends_on = struct('name', {edge, 'openminds'}, 'value', {'wb_about', ''});
v1.document_class = struct('definition', ['$NDIDOCUMENTPATH/metadata/' cls '.json'], ...
    'validation', ['$NDISCHEMAPATH/metadata/' cls '.json'], 'class_name', cls, ...
    'property_list_name', cls, 'class_version', 1, 'superclasses', ...
    struct('definition', {'$NDIDOCUMENTPATH/base.json', '$NDIDOCUMENTPATH/metadata/openminds.json'}));
v1.openminds = struct('openminds_type', ['https://openminds.om-i.org/types/' type], ...
    'matlab_type', ['openminds.controlledterms.' type], 'openminds_id', '', ...
    'fields', struct('definition', definition, 'description', '', ...
    'interlexIdentifier', '', 'knowledgeSpaceLink', '', 'name', name, ...
    'preferredOntologyIdentifier', node, 'synonym', synonym));
v1.(cls) = struct();
v1 = jsondecode(jsonencode(v1));
end

function v1 = sessionV1(id, sid)
v1 = struct();
v1.document_class = struct('definition', '$NDIDOCUMENTPATH/session.json', ...
    'validation', '$NDISCHEMAPATH/session.json', 'class_name', 'session', ...
    'property_list_name', 'session', 'class_version', 1, ...
    'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.base = struct('id', id, 'session_id', sid, 'name', '', ...
    'datestamp', '2024-03-23T13:47:40.237Z');
v1.session = struct('reference', 'wb_ref');
end

function v1 = subjectV1(id, sid, localId)
v1 = did2.unittest.helpers.ndiDocument('subject', 'Id', id, 'SessionId', sid, ...
    'Datestamp', '2024-06-01T12:00:00.000Z');
v1.subject.local_identifier = localId;
v1.subject.description = '';
end

function v1 = elementV1(id, sid, name, reference, type, subjectId)
v1 = struct();
v1.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'subject_id'}, 'value', {subjectId});
v1.base = struct('id', id, 'session_id', sid, 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
% the class NDI writes for the type (probetype2object.json): [element class
% not rebuilt is carried] (Jess Haley, 2026-12-11) carries an element whose
% class does not rebuild, so a fixed ndi.probe.timeseries.mfdaq would carry
% every stimulator fixture
ndiClass = did2.convert.elementClassOfKind('probe', type);
if isempty(ndiClass); ndiClass = 'ndi.probe.timeseries.mfdaq'; end
v1.element = struct('ndi_element_class', ndiClass, ...
    'name', name, 'reference', reference, 'type', type, 'direct', 1);
end

function v1 = elementEpochV1(id, sid, elementId, epochId)
% an element_epoch as ndi.element/addepoch writes it, its samples attached as
% epoch_binary_data.vhsb
v1 = struct();
v1.document_class = struct('class_name', 'element_epoch', 'class_version', '1.0.0', ...
    'superclasses', [struct('class_name', 'base', 'class_version', '1.0.0'), ...
                     struct('class_name', 'epochid', 'class_version', '1.0.0')]);
v1.depends_on = struct('name', 'element_id', 'value', elementId);
v1.base = struct('id', id, 'session_id', sid, 'name', '', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
v1.element_epoch = struct('epoch_clock', 'dev_local_time', 't0_t1', [0 10]);
v1.epochid = struct('epochid', epochId);
v1.files = struct('file_list', {{'epoch_binary_data.vhsb'}}, ...
    'file_info', struct('name', 'epoch_binary_data.vhsb', 'locations', ...
        struct('delete_original', 0, 'uid', 'vhsb_u', ...
            'location', ['/data/' epochId '/unit.vhsb'], 'parameters', '', ...
            'location_type', 'file', 'ingest', 1)));
end

function v1 = daqsystemV1(id, sid, name, navId)
v1 = struct();
v1.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.base = struct('id', id, 'session_id', sid, 'name', name, ...
    'datestamp', '2024-05-01T00:00:00.000Z');
v1.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
v1.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
    'value', {navId, ['rdr_' id]});
end

function v1 = manifestV1(id, sid, epochId, navId, pm)
v1 = struct();
v1.document_class = struct( ...
    'definition', '$NDIDOCUMENTPATH/ingestion/epochfiles_ingested.json', ...
    'validation', '$NDISCHEMAPATH/ingestion/epochfiles_ingested_schema.json', ...
    'class_name', 'epochfiles_ingested', 'property_list_name', 'epochfiles_ingested', ...
    'class_version', 1, 'superclasses', struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.depends_on = struct('name', 'filenavigator_id', 'value', navId);
v1.base = struct('id', id, 'session_id', sid, 'name', '', ...
    'datestamp', '2024-03-23T13:47:40.237Z');
v1.epochfiles_ingested = struct('epoch_id', epochId, ...
    'files', {{['epochid://' epochId]; ['/data/' epochId '/a.rhd']}}, 'epochprobemap', pm);
end

function v1 = filematchRuleV1(id, sid)
% a v1 filematch syncrule as +ndi/+time/syncrule.m newdocument writes it
v1 = struct();
v1.document_class = struct('class_name', 'syncrule', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', id, 'session_id', sid, 'name', '', ...
    'datestamp', '2024-05-01T00:00:00.000Z');
v1.syncrule = struct('ndi_syncrule_class', 'ndi.time.syncrule.filematch', ...
    'parameters', struct('number_fullpath_matches', 2));
end

function n = mappingNode(sid, epochId, objectName, pm, t0t1)
% +time/syncgraph.m: the seven epoch_node_fields, the probe map serialised
n = struct('epoch_id', epochId, 'epoch_session_id', sid, ...
    'epochprobemap', pm, 'epoch_clock', 'dev_local_time', 't0_t1', t0t1, ...
    'objectname', objectName, 'objectclass', 'ndi.daq.system.mfdaq');
end

function v1 = mappingV1(id, sid, ruleId, nodeA, nodeB, coeffs)
% a v1 syncrule_mapping as +time/syncgraph.m ingest writes it: cost,
% mapping, the two nodes, the syncgraph and syncrule edges, and the files
% block with no file
v1 = struct();
v1.document_class = struct('class_name', 'syncrule_mapping', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
v1.depends_on = struct('name', {'syncgraph_id', 'syncrule_id'}, ...
    'value', {'wb_m_graph', ruleId});
v1.base = struct('id', id, 'session_id', sid, 'name', '', ...
    'datestamp', '2024-05-01T00:00:00.000Z');
v1.files = struct('file_list', {{}}, 'file_info', {{}});
v1.syncrule_mapping = struct('cost', 1, 'mapping', coeffs, ...
    'epochnode_a', nodeA, 'epochnode_b', nodeB);
end

function v1 = archiveV1(id, sid, epochId, readerId)
% a v1 daqreader_mfdaq_epochdata_ingested as NDI-matlab's mfdaq.m
% ingest_epochfiles writes it (73f46d1): its template's file_list
% (tests/+did2/fixtures/ndi_templates), the channel list and each segment
% attached in plan order, the segment lengths it sets
thisDir = fileparts(mfilename('fullpath'));
tmpl = jsondecode(fileread(fullfile(fileparts(thisDir), 'fixtures', 'ndi_templates', ...
    'daqreader_mfdaq_epochdata_ingested.json')));
v1 = struct();
v1.document_class = struct( ...
    'definition', '$NDIDOCUMENTPATH/ingestion/daqreader_mfdaq_epochdata_ingested.json', ...
    'validation', '$NDISCHEMAPATH/ingestion/daqreader_mfdaq_epochdata_ingested_schema.json', ...
    'class_name', 'daqreader_mfdaq_epochdata_ingested', ...
    'property_list_name', 'daqreader_mfdaq_epochdata_ingested', 'class_version', 1, ...
    'superclasses', struct('definition', {'$NDIDOCUMENTPATH/base.json', ...
        '$NDIDOCUMENTPATH/epochid.json', ...
        '$NDIDOCUMENTPATH/ingestion/daqreader_epochdata_ingested.json'}));
v1.base = struct('id', id, 'session_id', sid, 'name', '', ...
    'datestamp', '2024-03-20T13:48:13.459Z');
v1.depends_on = struct('name', 'daqreader_id', 'value', readerId);
v1.epochid = struct('epochid', epochId);
v1.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {{'dev_local_time'}}, 't0_t1', [0; 348.66121599999997]));
v1.daqreader_mfdaq_epochdata_ingested = struct('parameters', ...
    struct('sample_analog_segment', 1e6, 'sample_digital_segment', 1e7));
loc = @(u) struct('delete_original', 0, 'uid', [id '_' u], ...
    'location', ['ndic://ds/' id '_' u], 'parameters', '', ...
    'location_type', 'ndicloud', 'ingest', 0);
v1.files = struct('file_list', {tmpl.files.file_list}, ...
    'file_info', struct('name', {'channel_list.bin', 'ai_group1_seg.nbf_1', ...
        'ai_group1_seg.nbf_2', 'ti_group1_seg.nbf_1', 'ti_group1_seg.nbf_2', ...
        'evmktx_group1_seg.nbf_1'}, ...
    'locations', {loc('c'), loc('a1'), loc('a2'), loc('t1'), loc('t2'), loc('e1')}));
end

function s = describe(r)
parts = {};
for k = 1:numel(r.failures)
    f = r.failures(k);
    parts{end+1} = sprintf('%s (%s): lost %s; invented %s; unplaced %s', f.source_id, ...
        f.class_name, strjoin(f.lost, ', '), strjoin(f.invented, ', '), ...
        strjoin(f.unplaced, '; ')); %#ok<AGROW>
end
s = strjoin(parts, ' || ');
if isempty(s); s = '(no failures)'; end
end
