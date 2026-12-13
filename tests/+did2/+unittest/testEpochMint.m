function tests = testEpochMint
%TESTEPOCHMINT The `epoch` mint (#60): one entity per (session, epoch-id) PAIR.
%
%   STATUS: WRITTEN 2026-08-10, EXTENDED 2026-08-11 (the ingested-metadata fold
%   section at the bottom), NEVER EXECUTED HERE. This container has no MATLAB
%   and no Octave -- `command -v matlab octave octave-cli` prints nothing and
%   exits 1 -- so nothing in this file has been run here. The quick gate
%   (test-migrators-quick.yml) is the first thing that will have an opinion,
%   and the CI run ids in the commit message are the only durable evidence.
%
%   NEW FILE, deliberately. `testMigratorsJEpoch.m` pins PASS-ONE behaviour --
%   that no epoch is minted, that no `epoch_id` edge is ever emitted empty --
%   and every one of those assertions must keep passing after this build.
%   `testMigratorsJ.m` is owned by another session and is not touched.
%
%   WHAT IS UNDER TEST: did2.convert.epochMint, a BATCH post-pass beside
%   did2.convert.resolveDatasetEntities. A single-document migrator cannot mint
%   an epoch -- several documents share one, so a per-document mint emits one
%   entity per REFERENCING DOCUMENT. The mint is a find-or-create over the whole
%   corpus.
%
%   THE ONE MEASUREMENT THAT DRIVES THE DESIGN (corpus run 31415147934,
%   `02854c7`, 2026-08-10; did2.validate.sourceCensus, 6 corpora, 221,827 v1
%   documents, 0 unreadable):
%
%                synthetic (whole_session_) ids   ids spanning >1 session
%       20211116             0                             0
%       B                    0                           142   (of 149 distinct)
%       Dab                  0                           142   (of 1754 distinct)
%       JH                   0                             0
%       PRED                 0                             0
%       Soph                 0                            12   (of 18 distinct)
%
%   V_eta_epoch_plan.md predicted the synthetic-id hazard; it is ZERO
%   everywhere. The hazard the data HAS is string reuse across sessions. So the
%   mint key is the PAIR, and testKeyingOnTheStringAloneWouldHaveFused is the
%   test that fails if anyone ever keys on the string.
%
%   FIXTURES ARE BUILT FROM THE NDI WRITER, never from a V_eta schema -- the
%   standing rule after migrators were found to have been written against
%   DID-schema's own V_alpha snapshot. Each builder names its writer and its
%   template. The `element_epoch` and `epochfiles_ingested` builders are copied
%   verbatim from testMigratorsJEpoch.m, where they are documented as taken
%   from corpus B rather than composed.
%
%   Run with:  results = runtests('did2.unittest.testEpochMint');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% the configuration shape: this file's v1 rigs are fixtures whose file kinds
% have no decided format term, so on a schema that retires the
% configuration classes ([DAQ setup is statements about the rig], [clock
% alignment setup is statements about the rigs], Jess Haley, 2026-12-10)
% they are not stated; it is tested on a schema that keeps them
% (did2.unittest.helpers.useConfigurationSchema), as testStatedRigs tests
% the stated shape
did2.unittest.helpers.useConfigurationSchema(testCase);
% The migrators run inside did2.convert.v1_to_v2, which disarms the
% TermRegistry strict mode for the call (T19: the check is for imports; a
% migrator transcribes the source's own terms, which the registry need not
% hold yet). A test that calls a migrator directly runs it the same way.
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

% ===================== harness =========================================

function out = runJ(v1)
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
end

function [out, rep] = mintFrom(v1)
%MINTFROM Pass 1 then the batch mint, with validation OFF.
%   Validation needs the assembled V_eta schema set on DID_SCHEMA_PATH; the one
%   test that requires it says so and calls with Validate true.
out = runJ(v1);
[out, rep] = did2.convert.epochMint(out, ...
    'Validate', false, 'TargetVersion', 'did_v2');
end

function c = refClass()
% the class of an epoch's extent: relative_time_reference today, time_reference
% on the time model's schema (did-schema #306; [old time classes retire as the
% new value lands], Jess Haley, 2026-12-02)
c = did2.unittest.helpers.timeClassName();
end

function id = referentOf(out, ref)
%REFERENTOF Whose clock an extent is on, in either shape.
%   Today: its referent_id (the rig's device; the session document for an
%   untied extent). The time model: its clock_owner_id, and with no owner (an
%   untied extent) the session document of the epoch that frames it, as
%   did2.convert.roundtrip.timeReferenceView reads it.
id = depValueOf(ref, 'clock_owner_id');
if ~isempty(id); return; end
frame = depValueOf(ref, 'frame_id');
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), frame)
        id = did2.unittest.helpers.sessionRead(out.migrated{k}, depValueOf(out.migrated{k}, 'session_id'));
        return;
    end
end
end

function id = anchorOf(ref)
% what an extent is placed on: today its referent_id, on the time model its
% frame_id (the epoch)
id = depValue(ref.toStruct(), 'frame_id');
end

function verifyEpochAndItsTime(testCase, epoch, ref)
%VERIFYEPOCHANDITSTIME The link between an epoch and its extent.
%   Today: the epoch HOLDS the reference (its time_reference_id). The time
%   model ([times are linked from the time, not the epoch], Jess Haley,
%   2026-12-02): the epoch names no time; the time names the epoch by frame_id.
eid = char(did2.document.idOf(epoch));
verifyEqual(testCase, depValueOf(ref, 'frame_id'), eid, 'the time is not framed by the epoch');
verifyEmpty(testCase, depValueOf(epoch, 'time_reference_id'), 'the epoch names a time');
end

function names = classNames(out)
names = cell(1, numel(out.migrated));
for k = 1:numel(out.migrated)
    names{k} = char(did2.unittest.helpers.classKey(out.migrated{k}));
end
end

function docs = ofClass(out, className)
docs = {};
for k = 1:numel(out.migrated)
    if strcmp(char(did2.unittest.helpers.classKey(out.migrated{k})), className)
        docs{end+1} = out.migrated{k}; %#ok<AGROW>
    end
end
end

function v = depValue(b, name)
%DEPVALUE Read an edge off a body STRUCT, accepting both key spellings.
%   Copied from testMigratorsJEpoch: which key a body carries depends on where
%   it came from (a migrator that BUILT the edge still has `value`; one that
%   came through universalRenames has `document_id`). Returns '' for both
%   "absent" and "present and empty" -- use hasDep to tell those apart.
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

function tf = hasDep(b, name)
tf = false;
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
deps = b.depends_on;
for k = 1:numel(deps)
    if isfield(deps(k), 'name') && strcmp(char(deps(k).name), name)
        tf = true; return;
    end
end
end

% ===================== fixtures, from the NDI writer ===================

% ============ #60 option A: the epoch carries its own extents ==============
% TEAM DECISION 2026-08-14. The #60 signature says acquisition_epoch's clocks
% become relative_reference documents and does NOT say who holds them. Option A:
% the EPOCH holds them (`epoch.time_reference_#`) and each reference is anchored
% to the SESSION. Anchoring to the epoch would point a document at its own
% holder; the session is the referent the extent is measured against, and #51
% established a session document exists in every corpus.

function testEpochGainsATimeReferencePerClock(testCase)
[out, rep] = mintFrom([{sessionBody('sess_doc_1', 'sess_1', 'ref'), ...
    elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1')}, ...
    rigBodies('sess_1', 't00001', {'elem_1'}, 'rig1')]);
epochs = ofClass(out, 'epoch');
verifyEqual(testCase, numel(epochs), 1, 'one epoch for one epoch-id string');
refs = ofClass(out, refClass());
verifyEqual(testCase, numel(refs), 1, 'one reference for the one clock');

% THE EDGE DIRECTION IS THE DECISION, so it is asserted in both directions
% rather than inferred from the count.
% Read through depValueOf rather than by indexing the edge list directly:
% `depends_on` is a struct array on some paths and a cell on others, and the
% helper handles both. The first draft here read
% `epochs{1}.get('depends_on')(1).name`, which MATLAB cannot evaluate at all --
% you cannot index into the result of a function call.
verifyEpochAndItsTime(testCase, epochs{1}, refs{1});   % #88 edge name today
% INVERTED 2026-10-26 (it read: anchored to the SESSION). Decided by Jess
% Haley, 2026-10-26 [device clocks on one epoch]: the extent's referent is THAT
% ACQUISITION SYSTEM (the v1 daqsystem's id, preserved), not the session.
% Since [a rig's clock belongs to its device] (Jess Haley, 2026-11-19,
% did-schema docs/plans/did_v2_standing_wiring_plan.md) the referent is the
% rig's DEVICE entity, the one the acquisition system names by `device_id`.
verifyEqual(testCase, referentOf(out, refs{1}), rigDeviceOf(out, 'daq_rig1'), ...
    'the reference is anchored to its rig''s device');
verifyNotEmpty(testCase, rigDeviceOf(out, 'daq_rig1'), 'the rig names no device');
verifyEqual(testCase, rep.epoch_extent_referent_device, 1);
verifyEqual(testCase, rep.epoch_extent_refused_no_device, 0);
verifyNotEqual(testCase, referentOf(out, refs{1}), ...
    did2.unittest.helpers.sessionDocumentId('sess_doc_1', 'sess_1'));
verifyNotEqual(testCase, referentOf(out, refs{1}), ...
    char(did2.document.idOf(epochs{1})), 'anchoring to the epoch would be circular');

% the clock and the extent, carried from the v1 block
% the time model (did-schema #306): dev_local_time is a seconds reading
% whose origin is the epoch ([time readings have no clock term]: readers
% derive the clock from origin and owner); the extent is end - start
v = refs{1}.get('time_reference.value');
verifyEqual(testCase, depValueOf(refs{1}, 'origin_id'), char(did2.document.idOf(epochs{1})), ...
    'a dev_local_time reading has the epoch as its origin');
verifyEqual(testCase, v.start.seconds, 0);
verifyEqual(testCase, v.end.seconds - v.start.seconds, 452.709856, 'AbsTol', 1e-9);
end

function testARigWhoseSystemNamesNoDeviceIsNotTheReferent(testCase)
% Decided by Jess Haley, 2026-11-26 [unnamed rig is malformed] (did-schema
% docs/plans/did_v2_standing_wiring_plan.md), unblocking [a rig's clock
% belongs to its device] (2026-11-19): a tied extent's referent is the
% rig's device, with no fallback to the acquisition_configuration. The batch
% of testEpochGainsATimeReferencePerClock (the control: referent the
% device), with the system's `device_id` removed before the mint, a
% configuration no migration writes (+migrators_j/daqsystem.m gives every
% rig its device, and carries a rig with no name as v1). No reference names
% the configuration; the source is carried, counted.
v1 = [{sessionBody('sess_doc_1', 'sess_1', 'ref'), ...
    elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1')}, ...
    rigBodies('sess_1', 't00001', {'elem_1'}, 'rig1')];
[outC, repC] = mintFrom(v1);
assertEqual(testCase, repC.epoch_extent_referent_device, 1, 'premise: the control is tied');
assertEqual(testCase, repC.epoch_extent_refused_no_device, 0);
refsC = ofClass(outC, refClass());
assertNumElements(testCase, refsC, 1);
assertEqual(testCase, referentOf(outC, refsC{1}), rigDeviceOf(outC, 'daq_rig1'));

out = runJ(v1);
removed = false;
for k = 1:numel(out.migrated)
    d = out.migrated{k}.toStruct();
    if strcmp(char(did2.document.idOf(d)), 'daq_rig1')
        keep = ~strcmp({d.depends_on.name}, 'device_id');
        removed = any(~keep);
        d.depends_on = d.depends_on(keep);
        out.migrated{k} = did2.document(d);
    end
end
assertTrue(testCase, removed, 'premise: the rig names its device');
[out, rep] = did2.convert.epochMint(out, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep.epoch_extent_sources_seen, 1, 'the DENOMINATOR');
verifyEqual(testCase, rep.epoch_extent_refused_no_system, 0, 'the system is found');
verifyEqual(testCase, rep.epoch_extent_refused_no_device, 1);
verifyEqual(testCase, rep.epoch_extent_referent_device, 0);
for r = ofClass(out, refClass())
    verifyNotEqual(testCase, referentOf(out, r{1}), 'daq_rig1', ...
        'a reference names the acquisition_configuration');
end
verifyTrue(testCase, any(strcmp(rep.epoch_extent_carried_source_ids, 'ee_1')), ...
    'the source is carried');
end

function testTheInlineClocksBlockIsLeftInPlace(testCase)
% Row #60's own rule: "Nothing may be deleted until the corpus proves the fold."
% This pass ADDS and removes nothing, so the fact is stored twice for now --
% #69's defect, and the lesser evil against the 2,484 corpus-B quarantines that
% deleting ahead of a corpus run cost last time. If a later change clears the
% block, THIS test is the one that should fail and be inverted deliberately.
% [retired classes leave V2] (Jess Haley, 2026-10-25, step (1)): the source is
% the v1 element_epoch pass 1 handed on, and its v1 block is what stays.
out = mintFrom({sessionBody('sess_doc_1', 'sess_1', 'ref'), ...
    elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1')});
ae = ofClass(out, 'element_epoch');
verifyEqual(testCase, numel(ae), 1);
verifyEmpty(testCase, ofClass(out, 'acquisition_epoch'));
verifyEqual(testCase, char(ae{1}.get('element_epoch.epoch_clock')), 'dev_local_time');
clocks = did2.convert.elementEpochClockRecords(ae{1}.toStruct());
verifyEqual(testCase, numel(clocks), 1);
verifyEqual(testCase, char(clocks(1).name), 'dev_local_time');
end

function testManyDocumentsSharingOneEpochGiveOneReferencePerClock(testCase)
% THE NORMAL CASE, not an edge case: corpus B carries 1,239 element_epoch
% documents over 149 distinct epoch-id strings. `epoch.json` declares
% referent_unique_by {time_reference_#, value.clock}, so a second copy of one
% clock would violate a rule the schema already states.
out = mintFrom([{sessionBody('sess_doc_1', 'sess_1', 'ref'), ...
    elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1'), ...
    elementEpochBody('ee_2', 'sess_1', 't00001', 'elem_2'), ...
    elementEpochBody('ee_3', 'sess_1', 't00001', 'elem_3')}, ...
    rigBodies('sess_1', 't00001', {'elem_1', 'elem_2', 'elem_3'}, 'rig1')]);
verifyEqual(testCase, numel(ofClass(out, 'epoch')), 1);
verifyEqual(testCase, numel(ofClass(out, refClass())), 1, ...
    'three documents, one epoch, one clock -> ONE reference');
[~, rep] = mintFrom([{sessionBody('sess_doc_1', 'sess_1', 'ref'), ...
    elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1'), ...
    elementEpochBody('ee_2', 'sess_1', 't00001', 'elem_2')}, ...
    rigBodies('sess_1', 't00001', {'elem_1', 'elem_2'}, 'rig1')]);
verifyEqual(testCase, rep.epoch_extent_sources_seen, 2, 'the DENOMINATOR');
verifyEqual(testCase, rep.epoch_extent_references_emitted, 1);
verifyEqual(testCase, rep.epoch_extent_duplicate_clock, 1, ...
    'the dropped copy is COUNTED, not silently discarded');
verifyEqual(testCase, rep.epoch_extent_conflicting_clock, 0, ...
    'identical extents are a duplicate, not a conflict');
end

function testTwoSourcesDisagreeingAboutOneClockAreCountedSeparately(testCase)
% A duplicate that DISAGREES is not the same event as one that repeats. Neither
% source is authoritative, so picking a winner would invent a fact -- both are
% dropped, and the disagreement gets its own counter so it cannot hide inside
% the benign one.
a = elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1');
b = elementEpochBody('ee_2', 'sess_1', 't00001', 'elem_2');
b.element_epoch.t0_t1 = [0, 999.5];
[~, rep] = mintFrom([{sessionBody('sess_doc_1', 'sess_1', 'ref'), a, b}, ...
    rigBodies('sess_1', 't00001', {'elem_1', 'elem_2'}, 'rig1')]);
verifyEqual(testCase, rep.epoch_extent_conflicting_clock, 1);
verifyEqual(testCase, rep.epoch_extent_duplicate_clock, 0);
verifyEqual(testCase, rep.epoch_extent_references_emitted, 1, ...
    'the first reading stands; the disagreeing one is dropped, not merged');
% [device clocks on one epoch] (4): "Two sources disagreeing about ONE system's
% clock extent is malformed and carries the second as v1"
verifyEqual(testCase, rep.epoch_extent_carried_source_ids, {'ee_2'});
verifyEqual(testCase, rep.epoch_extent_carried_sources, 1);
end

function testNoTimesMeansNoReference(testCase)
% "NO TIMES => NO REFERENCE" -- a NaN-valued reference is a hollow document,
% the exact thing silentLoss and isFragment exist to catch.
v1 = elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1');
v1.element_epoch.epoch_clock = 'no_time';
[out, rep] = mintFrom([{sessionBody('sess_doc_1', 'sess_1', 'ref'), v1}, ...
    rigBodies('sess_1', 't00001', {'elem_1'}, 'rig1')]);
verifyEmpty(testCase, ofClass(out, refClass()));
verifyEqual(testCase, rep.epoch_extent_skipped_no_time, 1);
verifyEqual(testCase, rep.epoch_extent_sources_seen, 1, ...
    'it was SEEN and refused -- not invisible');
% and the epoch is still minted: identity does not depend on having an extent
verifyEqual(testCase, numel(ofClass(out, 'epoch')), 1);
end

function testAnEmptyBatchReportsVacuityRatherThanZeros(testCase)
% A run with nothing to do must not read as a run that did everything. Every
% `epoch_extent_*` zero is meaningless unless the denominator is non-zero, so
% the vacuity flag is what distinguishes them.
[~, rep] = mintFrom({sessionBody('sess_doc_1', 'sess_1', 'ref')});
verifyTrue(testCase, rep.epoch_extent_vacuous);
verifyEqual(testCase, rep.epoch_extent_sources_seen, 0);
[~, rep2] = mintFrom({sessionBody('sess_doc_1', 'sess_1', 'ref'), ...
    elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1')});
verifyFalse(testCase, rep2.epoch_extent_vacuous);
end

function testAnUntiedEpochFromOneSourceKeepsTheSessionAnchor(testCase)
% INVERTS testAnExtentTiedToNoSystemIsCarried. [untied epochs keep the session
% anchor] (Jess Haley, 2026-10-26): an epoch that cannot be tied to an
% acquisition system (20211116-shaped: no epochprobemap, so no rig) "is not
% carried when all of its extents come from one untied source and agree: it
% keeps a session-anchored time reference, using only the times the epoch
% states".
[out, rep] = mintFrom({sessionBody('sess_doc_1', 'sess_1', 'ref'), ...
    elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1')});
verifyEqual(testCase, numel(ofClass(out, 'epoch')), 1, 'the epoch is still minted');
refs = ofClass(out, refClass());
assertEqual(testCase, numel(refs), 1, 'one session-anchored reference');
ep = ofClass(out, 'epoch');
verifyEqual(testCase, referentOf(out, refs{1}), did2.unittest.helpers.sessionRead(ep{1}, depValueOf(ep{1}, 'session_id')), ...
    'anchored on the session the epoch belongs to');
verifyEqual(testCase, rep.epoch_extent_sources_seen, 1, 'the DENOMINATOR');
verifyEqual(testCase, rep.epoch_extent_refused_no_system, 1);
verifyEqual(testCase, rep.epoch_extent_untied_session_anchored, 1);
verifyEmpty(testCase, rep.epoch_extent_carried_source_ids);
% [agreeing untied sources count as one] leaves the one-source case as it was
verifyEqual(testCase, rep.epoch_extent_untied_epochs, 1, 'the untied DENOMINATOR');
verifyEqual(testCase, rep.epoch_extent_untied_several_sources_anchored, 0);
verifyEqual(testCase, rep.epoch_extent_untied_epochs_carried, 0);
end

function testSeveralAgreeingUntiedSourcesKeepTheSessionAnchor(testCase)
% INVERTS testUntiedExtentsFromSeveralSourcesAreCarried. [agreeing untied
% sources count as one] (Jess Haley, 2026-11-12, amending [untied epochs keep
% the session anchor]): an untied epoch with SEVERAL sources keeps the
% session-anchored time reference when all its sources state the same clock
% list in the same order and identical t0/t1. Three such sources: one
% reference, nothing carried.
a = elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1');
b = elementEpochBody('ee_2', 'sess_1', 't00001', 'elem_2');
c = elementEpochBody('ee_3', 'sess_1', 't00001', 'elem_3');
[out, rep] = mintFrom({sessionBody('sess_doc_1', 'sess_1', 'ref'), a, b, c});
verifyEqual(testCase, numel(ofClass(out, 'epoch')), 1, 'one epoch');
refs = ofClass(out, refClass());
assertEqual(testCase, numel(refs), 1, 'ONE session-anchored reference, not three');
ep = ofClass(out, 'epoch');
verifyEqual(testCase, referentOf(out, refs{1}), did2.unittest.helpers.sessionRead(ep{1}, depValueOf(ep{1}, 'session_id')), ...
    'anchored on the session the epoch belongs to');
verifyEqual(testCase, rep.epoch_extent_sources_seen, 3, 'the DENOMINATOR');
verifyEqual(testCase, rep.epoch_extent_refused_no_system, 3);
verifyEqual(testCase, rep.epoch_extent_untied_epochs, 1);
verifyEqual(testCase, rep.epoch_extent_untied_session_anchored, 1);
verifyEqual(testCase, rep.epoch_extent_untied_several_sources_anchored, 1);
verifyEqual(testCase, rep.epoch_extent_untied_epochs_carried, 0);
verifyEmpty(testCase, rep.epoch_extent_carried_source_ids, 'none carried');
verifyEqual(testCase, rep.epoch_extent_carried_sources, 0);
end

function testUntiedSourcesDifferingInT1AreAllCarried(testCase)
% [agreeing untied sources count as one]: "any difference still carries all of
% them". The third source states a different t1: no reference, all three
% sources carried.
a = elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1');
b = elementEpochBody('ee_2', 'sess_1', 't00001', 'elem_2');
c = elementEpochBody('ee_3', 'sess_1', 't00001', 'elem_3');
c.element_epoch.t0_t1 = [0, 452.709857];
[out, rep] = mintFrom({sessionBody('sess_doc_1', 'sess_1', 'ref'), a, b, c});
verifyEmpty(testCase, ofClass(out, refClass()));
verifyEqual(testCase, rep.epoch_extent_untied_epochs, 1);
verifyEqual(testCase, rep.epoch_extent_untied_session_anchored, 0);
verifyEqual(testCase, rep.epoch_extent_untied_several_sources_anchored, 0);
verifyEqual(testCase, rep.epoch_extent_untied_epochs_carried, 1);
verifyEqual(testCase, sort(rep.epoch_extent_carried_source_ids), {'ee_1', 'ee_2', 'ee_3'});
verifyEqual(testCase, rep.epoch_extent_carried_sources, 3);
end

function testUntiedSourcesDifferingInClockOrderAreAllCarried(testCase)
% [agreeing untied sources count as one]: the same clock list IN THE SAME
% ORDER. Two sources state the same two clocks with the same times per clock,
% in opposite order: that is a difference, so both are carried.
a = elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1');
a.element_epoch.epoch_clock = 'dev_local_time,utc';
a.element_epoch.t0_t1 = [0, 10; 100, 110];   % 2-by-N: columns are clocks
b = elementEpochBody('ee_2', 'sess_1', 't00001', 'elem_2');
b.element_epoch.epoch_clock = 'utc,dev_local_time';
b.element_epoch.t0_t1 = [10, 0; 110, 100];
[out, rep] = mintFrom({sessionBody('sess_doc_1', 'sess_1', 'ref'), a, b});
verifyEqual(testCase, rep.epoch_extent_clocks_read, 4, ...
    'both sources were read, two clocks each');
verifyEmpty(testCase, ofClass(out, refClass()));
verifyEqual(testCase, rep.epoch_extent_untied_session_anchored, 0);
verifyEqual(testCase, rep.epoch_extent_untied_epochs_carried, 1);
verifyEqual(testCase, sort(rep.epoch_extent_carried_source_ids), {'ee_1', 'ee_2'});
end

function testTwoSystemsOnOneEpochGiveTwoReferencesOfOneClock(testCase)
% "the epoch gets two relative time references which link to each device
% entity?" -- yes (Jess Haley, 2026-10-26 [device clocks on one epoch]): one
% recording read by two systems; each system's dev_local_time is its own
% reference, unique by clock AND referent.
a = elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1');
b = elementEpochBody('ee_2', 'sess_1', 't00001', 'elem_2');
b.element_epoch.t0_t1 = [0, 120.5];
out = mintFrom([{sessionBody('sess_doc_1', 'sess_1', 'ref'), a, b}, ...
    rigBodies('sess_1', 't00001', {'elem_1'}, 'rig1'), ...
    rigBodies('sess_1', 't00001', {'elem_2'}, 'rig2')]);
refs = ofClass(out, refClass());
assertEqual(testCase, numel(refs), 2, 'one reference per system');
referents = sort(cellfun(@(r) referentOf(out, r), refs, 'UniformOutput', false));
% each rig's device ([a rig's clock belongs to its device], Jess Haley 2026-11-19)
verifyEqual(testCase, referents, sort({rigDeviceOf(out, 'daq_rig1'), rigDeviceOf(out, 'daq_rig2')}));
verifyNotEqual(testCase, rigDeviceOf(out, 'daq_rig1'), rigDeviceOf(out, 'daq_rig2'));
epochs = ofClass(out, 'epoch');
verifyEqual(testCase, numel(epochs), 1, 'ONE epoch for the one recording');
end

function testTwoSystemsOnOneClockStayTwoTimesAndBothRoundTrip(testCase)
% THE TIME MODEL ONLY (today's shape: testTwoSystemsOnOneEpochGiveTwoReferencesOfOneClock).
% [every epoch clock time names its system's device] (Decided by Jess Haley,
% 2026-12-03, T7): two systems read one epoch on one clock with different
% t0_t1; each reading is its system's device's time, its id derived from
% (epoch, clock, owner), so the two stay two times (did2.convert.keepTimesOnce
% never drops a differing reading), and both element_epochs round trip.
a = elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1');
b = elementEpochBody('ee_2', 'sess_1', 't00001', 'elem_2');
b.element_epoch.t0_t1 = [0, 120.5];
v1 = [{sessionBody('sess_doc_1', 'sess_1', 'ref'), a, b}, ...
    rigBodies('sess_1', 't00001', {'elem_1'}, 'rig1'), ...
    rigBodies('sess_1', 't00001', {'elem_2'}, 'rig2')];
out = mintFrom(v1);
times = ofClass(out, 'time_reference');
owned = {};
ends = [];
for k = 1:numel(times)
    t = times{k}.toStruct();
    o = depValueOf(times{k}, 'clock_owner_id');
    if isempty(o) || ~isfield(did2.document.blockOf(t, 'time_reference').value, 'start') || ~isfield(did2.document.blockOf(t, 'time_reference').value.start, 'seconds')
        continue;
    end
    owned{end+1} = o; %#ok<AGROW>
    ends(end+1) = did2.document.blockOf(t, 'time_reference').value.end.seconds; %#ok<AGROW>
end
verifyEqual(testCase, sort(owned), sort({rigDeviceOf(out, 'daq_rig1'), rigDeviceOf(out, 'daq_rig2')}), ...
    'each system''s reading is its device''s time');
verifyEqual(testCase, numel(unique(ends)), 2, 'the two differing readings are both kept');
ids = cellfun(@(d) char(did2.document.idOf(d)), times, 'UniformOutput', false);
verifyEqual(testCase, numel(unique(ids)), numel(ids), 'no two times share an id');
r = did2.convert.roundtrip.wholeBatch(v1, out);
for id = {'ee_1', 'ee_2'}
    bad = ~isempty(r.failures) && any(arrayfun(@(f) strcmp(f.source_id, id{1}), r.failures));
    verifyFalse(testCase, bad, sprintf('%s does not round trip', id{1}));
end
end

function testAPyraviewsEpochTimeIsItsSystemsDevicesTime(testCase)
% THE TIME MODEL ONLY. [every epoch clock time names its system's device]
% (Decided by Jess Haley, 2026-12-03, T7): a deferred pyraview's epoch time
% that states the same reading on the epoch as one device's time is that
% device's time: the pyraview names it (clock_owner_id the rig's device), no
% owner-less copy is left, and the pyraview round trips. With no rig the
% epoch is untied and its time names no owner (R3).
did2.unittest.helpers.pyraviewConversion(testCase);   % [pyraview conversion kept behind a switch]
span = [0, 452.709856];   % elementEpochBody's dev_local_time t0_t1
for withRig = [true, false]
    what = 'with its rig';
    if ~withRig; what = 'untied'; end
    v1 = {sessionBody('sess_doc_1', 'sess_1', 'ref'), ...
        elementEpochBody('ee_1', 'sess_1', 't00001', 'elem_1'), ...
        pyraviewBody('pv_1', 'sess_1', 't00001', 'elem_1', span)};
    if withRig
        v1 = [v1, rigBodies('sess_1', 't00001', {'elem_1'}, 'rig1')]; %#ok<AGROW>
    end
    [out, rep] = mintFrom(v1);
    assertEqual(testCase, rep.pyraview_deferred_resolved, 1, what);
    obs = [];
    for k = 1:numel(out.migrated)
        if strcmp(char(did2.document.idOf(out.migrated{k})), 'pv_1'); obs = out.migrated{k}; end
    end
    assertNotEmpty(testCase, obs, [what ': the pyraview''s observation keeps its v1 id']);
    tid = depValueOf(obs, 'time_reference_id');
    t = [];
    for k = 1:numel(out.migrated)
        if strcmp(char(did2.document.idOf(out.migrated{k})), tid); t = out.migrated{k}; end
    end
    assertNotEmpty(testCase, t, [what ': the pyraview names a time in the batch']);
    if withRig
        verifyEqual(testCase, depValueOf(t, 'clock_owner_id'), rigDeviceOf(out, 'daq_rig1'), ...
            [what ': the time is the rig''s device''s']);
        verifyEqual(testCase, rep.pyraview_times_owned, 1, what);
    else
        verifyEmpty(testCase, depValueOf(t, 'clock_owner_id'), [what ': no owner (R3)']);
        verifyEqual(testCase, rep.pyraview_times_owned, 0, what);
    end
    % one time per reading on the epoch: no owner-less copy beside the owned one
    readings = {};
    for k = 1:numel(out.migrated)
        b = out.migrated{k}.toStruct();
        if ~strcmp(char(did2.unittest.helpers.classKey(out.migrated{k})), 'time_reference') ...
                || ~strcmp(depValueOf(out.migrated{k}, 'frame_id'), depValueOf(t, 'frame_id')) ...
                || ~isfield(did2.document.blockOf(b, 'time_reference').value, 'start') || ~isfield(did2.document.blockOf(b, 'time_reference').value.start, 'seconds')
            continue;
        end
        readings{end+1} = sprintf('%.17g|%.17g', did2.document.blockOf(b, 'time_reference').value.start.seconds, ...
            did2.document.blockOf(b, 'time_reference').value.end.seconds); %#ok<AGROW>
    end
    verifyEqual(testCase, numel(unique(readings)), numel(readings), ...
        [what ': two times state one reading on the epoch']);
    r = did2.convert.roundtrip.wholeBatch(v1, out);
    bad = ~isempty(r.failures) && any(arrayfun(@(f) strcmp(f.source_id, 'pv_1'), r.failures));
    verifyFalse(testCase, bad, [what ': the pyraview does not round trip']);
end
end

function v1 = pyraviewBody(docId, sessionId, epochId, elementId, span)
%PYRAVIEWBODY A did_v1 `pyraview` as makePyraviewDoc writes it (NDI-matlab
%   +ndi/+gui/+app/+pyraview/makePyraviewDoc.m; the high-pass shape of
%   testRawV1RoundTripPyraview's writerShape), on EPOCHID with
%   epochclocktimes dev_local_time t0_t1 SPAN.
sr = 20000;
steps = [100 10 10];
v1 = did2.unittest.helpers.ndiDocument('pyraview', 'Id', docId, ...
    'SessionId', sessionId, 'Datestamp', '2024-03-23T13:47:40.237Z');
v1.epochid = struct('epochid', epochId);
v1.pyraview = struct('label', 'high', 'nativeRate', sr, 'nativeStartTime', span(1), ...
    'channels', 4, 'dataType', 'double', 'decimationLevels', steps, ...
    'decimationSamplingRates', sr ./ cumprod(steps), ...
    'decimationStartTimes', span(1) * ones(numel(steps), 1));
v1.filter = struct('label', 'high', 'type', 'high', 'algorithm', 'chebyshev_1', ...
    'parameters', struct('sampleFrequency', sr, 'order', 4, 'filterFrequency', 300, ...
    'passBandRipple', 0.8, 'stopbandAttentuation', NaN));
v1.epochclocktimes = struct('clocktype', 'dev_local_time', 't0_t1', span(:));
v1 = did2.unittest.helpers.setDependency(v1, 'element_id', elementId);
info = struct('name', {}, 'locations', {});
for i = 1:numel(steps)
    info(i) = struct('name', sprintf('level%d.bin', i), 'locations', struct( ...
        'delete_original', 1, 'uid', sprintf('%s_L%d', docId, i), ...
        'location', sprintf('/tmp/pyraview_%s_L%d.bin', docId, i), ...
        'parameters', '', 'location_type', 'file', 'ingest', 1));
end
v1.files.file_info = info;
v1 = jsondecode(jsonencode(v1, 'ConvertInfAndNaN', false));
end

function c = rigBodies(sessionId, epochId, elementIds, rigName)
%RIGBODIES What ties an acquisition_epoch to its acquisition system
%   ([device clocks on one epoch]): one direct did_v1 element per ELEMENTIDS
%   (named by its id, reference 1), the v1 daqsystem RIGNAME (id 'daq_<rig>',
%   preserved onto its acquisition_system), and an epochfiles_ingested whose
%   epochprobemap row for each element names device RIGNAME.
c = {};
pm = sprintf('name\treference\ttype\tdevicestring\tsubjectstring\n');
for i = 1:numel(elementIds)
    el = struct();
    el.document_class = struct('class_name', 'element', 'class_version', '1.0.0', ...
        'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
    el.depends_on = struct('name', {'subject_id'}, 'value', {'specimen_1'});
    el.base = struct('id', elementIds{i}, 'session_id', sessionId, ...
        'name', '', 'datestamp', '2024-06-01T12:00:00.000Z');
    el.element = struct('ndi_element_class', 'ndi.probe.timeseries.mfdaq', ...
        'name', elementIds{i}, 'reference', 1, 'type', 'n-trode', 'direct', 1);
    c{end+1} = el; %#ok<AGROW>
    pm = [pm, sprintf('%s\t1\tn-trode\t%s:ai1-4\tS\n', elementIds{i}, rigName)]; %#ok<AGROW>
end
daq = struct();
daq.document_class = struct('class_name', 'daqsystem', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
daq.base = struct('id', ['daq_' rigName], 'session_id', sessionId, ...
    'name', rigName, 'datestamp', '2024-05-01T00:00:00.000Z');
daq.daqsystem = struct('ndi_daqsystem_class', 'ndi.daq.system.mfdaq');
daq.depends_on = struct('name', {'filenavigator_id', 'daqreader_id'}, ...
    'id', {['nav_' rigName], ['rdr_' rigName]});
c{end+1} = daq;
ing = ingestedBody(['ing_' rigName], sessionId, epochId, ['nav_' rigName]);
ing.epochfiles_ingested.epochprobemap = pm;
c{end+1} = ing;
end

function v = depValueOf(doc, name)
%DEPVALUEOF The value of one depends_on entry, over both wire spellings.
%   BOTH CONTAINER SHAPES, because the pipeline produces both: a struct array
%   from the re-fold, a cell where setDep had to grow one. Reading only the
%   struct form would fail on exactly the bodies this pass adds.
deps = doc.get('depends_on');
v = '';
for k = 1:numel(deps)
    if iscell(deps); e = deps{k}; else; e = deps(k); end
    if ~isstruct(e) || ~isfield(e, 'name'); continue; end
    if strcmp(char(e.name), name)
        if isfield(e, 'value'); v = char(e.value);
        elseif isfield(e, 'document_id'); v = char(e.document_id); end
        return;
    end
end
end

function v1 = sessionBody(docId, sessionId, reference)
%SESSIONBODY A did_v1 `session` document.
%
%   TEMPLATE (git show origin/main:src/ndi/ndi_common/database_documents/\
%   session.json): superclasses [base], no depends_on, and ONE field,
%   `session.reference`.
%
%   WRITER (+ndi/+session/dir.m:138):
%       g = ndi.document('session','session.reference',...reference) + ...
%           ndi_session_dir_obj.newdocument();
%       ndi_session_dir_obj.database_add(g);
%
%   THE TWO IDS ARE DIFFERENT STRINGS, and the mint depends on that.
%   `ndi.document.m:57` sets `base.id` from a fresh `ndi.ido()`;
%   `+ndi/session.m:215` (`newdocument`) appends `base.session_id` from
%   `session.id()`. So the session DOCUMENT's own id is not the session id its
%   siblings carry, and `epoch.session_id` must point at the former. The fixture
%   uses visibly different strings so a test that confused them would fail
%   rather than pass by coincidence.
v1 = struct();
v1.document_class = struct( ...
    'definition',         '$NDIDOCUMENTPATH/session.json', ...
    'validation',         '$NDISCHEMAPATH/session.json', ...
    'class_name',         'session', ...
    'property_list_name', 'session', ...
    'class_version',      1, ...
    'superclasses',       struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.depends_on = struct('name', {}, 'value', {});
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
v1.session = struct('reference', reference);
end

function v1 = elementEpochBody(docId, sessionId, epochId, elementId)
%ELEMENTEPOCHBODY A did_v1 `element_epoch` body, verbatim in shape.
%   Copied from testMigratorsJEpoch.m, where it is documented as corpus B's
%   shape rather than composed: 1,239 documents over 149 distinct epoch-id
%   strings -- MANY documents share one epoch, which is the whole reason the
%   mint must be a find-or-create.
%
%   WRITER (+ndi/element.m:367-378):
%       epochdoc = E.newdocument('element_epoch', ...
%           'element_epoch.epoch_clock', epochclockstr, ...
%           'element_epoch.t0_t1', t0_t1_input, ...
%           'epochid.epochid', epochid);
v1 = struct();
v1.document_class = struct( ...
    'definition',         '$NDIDOCUMENTPATH/element_epoch.json', ...
    'validation',         '$NDISCHEMAPATH/element_epoch_schema.json', ...
    'class_name',         'element_epoch', ...
    'property_list_name', 'element_epoch', ...
    'class_version',      1, ...
    'superclasses',       [ struct('definition', '$NDIDOCUMENTPATH/base.json'), ...
                            struct('definition', '$NDIDOCUMENTPATH/epochid.json')]);
v1.depends_on = struct('name', 'element_id', 'value', elementId);
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
v1.epochid = struct('epochid', epochId);
v1.element_epoch = struct('epoch_clock', 'dev_local_time', 't0_t1', [0, 452.709856]);
end

function v1 = ingestedBody(docId, sessionId, epochId, navigatorId)
%INGESTEDBODY A did_v1 `epochfiles_ingested` body, verbatim in shape.
%   Copied from testMigratorsJEpoch.m (corpus B: across all 2,484 the block key
%   set is exactly {epoch_id, epochprobemap, files} and the dependency name set
%   is exactly {filenavigator_id}).
%
%   IT MATTERS HERE FOR ONE REASON: this class carries its epoch id as a plain
%   char field INSIDE ITS OWN BLOCK, not in an `epochid` mixin, and
%   did2.validate.sourceCensus's reader does not see it (its docstring records
%   that limit -- `epochfiles_ingested` contributed ZERO of corpus B's 6,207
%   counted documents). A mint that reused the census reader would silently
%   omit these epochs. testTheIngestedManifestIsAKeySource is that guard.
v1 = struct();
v1.document_class = struct( ...
    'definition',         '$NDIDOCUMENTPATH/ingestion/epochfiles_ingested.json', ...
    'validation',         '$NDISCHEMAPATH/ingestion/epochfiles_ingested_schema.json', ...
    'class_name',         'epochfiles_ingested', ...
    'property_list_name', 'epochfiles_ingested', ...
    'class_version',      1, ...
    'superclasses',       struct('definition', '$NDIDOCUMENTPATH/base.json'));
v1.depends_on = struct('name', 'filenavigator_id', 'value', navigatorId);
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
blk = struct();
blk.epoch_id = epochId;
blk.files = { ...
    ['epochid://' epochId]; ...
    ['/Users/vanhoosr/Desktop/2013_treeshrew_transLGNctx/2008-08-07/' epochId '/reference.txt']};
blk.epochprobemap = sprintf( ...
    'name\treference\ttype\tdevicestring\tsubjectstring\ntet\t7\tn-trode\tvhspike2:ai11-14\tts0820@fitzpatrick_duke\n');
v1.epochfiles_ingested = blk;
end

function v1 = oneEpochBody(docId, sessionId, reference, elementId)
%ONEEPOCHBODY A did_v1 `oneepoch` body -- the SYNTHETIC epoch id.
%
%   TEMPLATE (ndi_common/database_documents/oneepoch.json): its ONLY declared
%   superclass is `element_epoch`, and its own block has one field, `epoch_ids`.
%   `element_id`, `epoch_clock`, `t0_t1` and the `.vhsb` payload all arrive by
%   INHERITANCE.
%
%   WRITER (+ndi/element.m:387): E.newdocument('oneepoch', ...,
%   'oneepoch.epoch_ids', epochids). The epoch STRING comes from
%   +ndi/+element/oneepoch.m:42:
%
%       epoch_id = ['whole_session_' session.reference]
%
%   which is DETERMINISTIC -- every element in a session evaluates it to the
%   same string. That is the hazard the plan predicted, and the guard the mint
%   applies reads the STRING, not the carrier class.
%   THE BODY SHAPE IS COPIED FROM testMigratorsJ.m's `oneepoch` fixtures, which
%   were themselves MEASURED against the pipeline (scratch probe 8, DID-matlab
%   run 31423494433) rather than composed -- including the comma-joined
%   `epoch_clock` and the 2-by-N `t0_t1` that `oneepoch.m:109-124` writes and
%   the BASE `element_epoch` migrator parses. Reproducing a shape that is known
%   to survive the pipeline keeps this test failing only for its own reason.
v1 = struct();
v1.document_class = struct('class_name', 'oneepoch', 'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'element_epoch', 'class_version', '1.0.0'), ...
                      struct('class_name', 'base',          'class_version', '1.0.0'), ...
                      struct('class_name', 'epochid',       'class_version', '1.0.0')]);
v1.depends_on = struct('name', {'element_id'}, 'value', {elementId});
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', ['whole_session_' reference], 'datestamp', '2024-06-01T12:00:00.000Z');
v1.epochid = struct('epochid', ['whole_session_' reference]);
v1.element_epoch = struct('epoch_clock', 'utc,dev_local_time', 't0_t1', [0 1; 2 3]);
v1.oneepoch = struct('epoch_ids', 't00001,t00002,t00003');
end

function v1 = extractionModificationBody(docId, sessionId, epochId, elementId)
%EXTRACTIONMODIFICATIONBODY A did_v1 `spike_extraction_parameters_modification`.
%
%   THE WRITER SETS AN EPOCH BLOCK THE TEMPLATE DOES NOT DECLARE, which is why
%   this class is the one place the mint can fill a declared edge today.
%
%   WRITER (+ndi/+app/spikeextractor.m:309-311):
%       doc = ndi.document('spike_extraction_parameters_modification',...
%           'spike_extraction_parameters_modification',appdoc_struct, ...
%           'epochid.epochid',epoch_string) + ...
%           ndi_app_spikeextractor_obj.newdocument() + ...
%           ndi.document('base','base.name',extraction_name);
%       doc = doc.set_dependency_value('extraction_parameters_id',...);
%       doc = doc.set_dependency_value('element_id',...);
%
%   TEMPLATE (ndi_common/database_documents/apps/spikeextractor/
%   spike_extraction_parameters_modification.json): superclasses [base, app],
%   depends_on [extraction_parameters_id, element_id], and the same fifteen
%   fields as its base class. NO `epochid` superclass -- the writer wins.
%
%   The migrator folds it to `method_parameters`, and
%   +migrators_j/private/jMethodParameters.m:112-119 PARKS the epoch string in
%   `other.epochid` because jEpochDocId cannot resolve an edge in pass 1. This
%   pass is what the parking was for.
%   THE BODY SHAPE IS COPIED FROM testMigratorsJMethodParams.m's
%   `modificationBody`, which already drives this migrator end to end -- so a
%   failure here is about the MINT and not about the fold. The v1 spelling of
%   the `app` block (`name`/`version`) is kept deliberately: universalRenames
%   rewrites those to `app_name`/`app_version` before any migrator sees them,
%   and a fixture that pre-renamed them would test a path no document takes.
v1 = struct();
v1.document_class = struct('class_name', 'spike_extraction_parameters_modification', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
                      struct('class_name', 'app',  'class_version', '1.0.0')]);
v1.depends_on = [ ...
    struct('name', 'extraction_parameters_id', 'value', 'sep_1'), ...
    struct('name', 'element_id',               'value', elementId)];
v1.base = struct('id', docId, 'session_id', sessionId, 'name', 'default', ...
    'datestamp', '2024-06-01T12:00:00.000Z');
% (no os / interpreter: a settings document naming them is carried whole as
% v1 since 2026-10-26, [small unread settings] (1); the mint needs the fold)
v1.app = struct('name', 'ndi_app_spikeextractor', 'version', '1.2.3', ...
    'url', 'https://github.com/VH-Lab/NDI-matlab');
v1.epochid = struct('epochid', epochId);
v1.spike_extraction_parameters_modification = struct( ...
    'center_range_time',   0.0005, 'overlap', 0.5, 'read_time', 30, ...
    'refractory_time',     0.001,  'spike_start_time', -0.00045, ...
    'spike_end_time',      0.001,  'do_filter', 1, ...
    'filter_type',         'cheby1high', 'filter_low', 0, ...
    'filter_high',         300,    'filter_order', 4, ...
    'filter_ripple',       0.8,    'threshold_method', 'standard_deviation', ...
    'threshold_parameter', -4,     'threshold_sign', -1);
end

% ===================== the denominator =================================

function testTheReportStatesItsDenominatorFirst(testCase)
% OPERATING RULE 5, as a test. `silentLoss` printed "0 empty edges" for two days
% while reading nothing, and the digest that rendered it repeated the omission.
% A report whose counts are all zero must be distinguishable from a report that
% never ran, so `ran` and `documents_inspected` exist before any document is
% read and are asserted here on the smallest possible input.
[out, rep] = mintFrom({sessionBody('sd_A', 'sess_A', 'ts_2008')});
verifyTrue(testCase, rep.ran, 'the report must say it ran');
verifyEqual(testCase, rep.documents_inspected, numel(out.migrated), ...
    'documents_inspected is the denominator and must equal what was handed in');
verifyEqual(testCase, rep.documents_unreadable, 0);
verifyEqual(testCase, rep.epochs_minted, 0, ...
    'a session with no epoch-scoped document mints nothing');
verifyEqual(testCase, rep.session_documents_seen, 1);
end

function testAnEmptyBatchReportsRatherThanReturningSilently(testCase)
% Built field by field on purpose: struct('quarantine', struct([])) returns a
% 0-by-0 STRUCT ARRAY, not a scalar struct with an empty field, and the pass
% declares `result (1,1) struct`.
result = struct();
result.migrated = {};
result.quarantine = struct('original_body', {}, 'class_name', {}, ...
    'reason', {}, 'failed_at', {});
result.summary = struct('total', 0);
[result, rep] = did2.convert.epochMint(result, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyTrue(testCase, rep.ran);
verifyEqual(testCase, rep.documents_inspected, 0);
verifyTrue(testCase, isfield(result, 'epoch_mint'), ...
    'the report rides on the result so a caller ignoring the 2nd output keeps it');
end

function testANonEtaTargetIsRefused(testCase)
% `epoch` exists only in V_eta, and V_eta is the only migration target
% -- another target is an argument error, not a silent no-op.
r = struct('migrated', {{}}, 'quarantine', [], ...
    'summary', struct('total', 0, 'migrated_count', 0, 'quarantine_count', 0));
verifyError(testCase, @() did2.convert.epochMint(r, ...
    'Validate', false, 'TargetVersion', 'V_none'), 'MATLAB:validators:mustBeMember');
end

% ===================== the key is the PAIR =============================

function testOneEpochPerSessionEpochPair(testCase)
% Two sessions, ONE epoch-id string, two element_epochs. This is the ordinary
% case in corpus B (142 of 149 distinct ids appear under more than one session),
% not a contrived one: `t00070` restarts in every session directory.
[out, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    sessionBody('sd_B', 'sess_B', 'ts_2009'), ...
    elementEpochBody('ee_1', 'sess_A', 't00070', 'el_1'), ...
    elementEpochBody('ee_2', 'sess_B', 't00070', 'el_2')});
verifyEqual(testCase, rep.epochs_minted, 2, ...
    'one epoch-id string under two sessions is TWO epochs, never one');
epochs = ofClass(out, 'epoch');
verifyEqual(testCase, numel(epochs), 2);
lids = sort(cellfun(@(d) char(d.get('local_identifier')), epochs, ...
    'UniformOutput', false));
verifyEqual(testCase, lids, {'t00070', 't00070'}, ...
    'both keep the v1 handle -- 30 live NDI sites match that string');
sessEdges = sort(cellfun(@(d) did2.unittest.helpers.sessionRead(d, depValue(d.toStruct(), 'session_id')), epochs, ...
    'UniformOutput', false));
verifyEqual(testCase, sessEdges, {did2.unittest.helpers.sessionDocumentId('sd_A', 'sess_A'), did2.unittest.helpers.sessionDocumentId('sd_B', 'sess_B')}, ...
    'each epoch points at ITS session document');
end

function testTheMintedEpochTypeCarriesItsRegisteredNode(testCase)
% [vocabulary nodes] L3 (Jess Haley 2026-10-22): the epoch entity type is
% EMPTY:0000383 ("recording epoch" in the term registry). The mint writes the
% node, never a bare `epoch` name with an empty node; the stored name is the
% one the schema's entity.type value set gives that node.
[out, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    elementEpochBody('ee_1', 'sess_A', 't00070', 'el_1')});
verifyEqual(testCase, rep.epochs_minted, 1);
epochs = ofClass(out, 'epoch');
assertEqual(testCase, numel(epochs), 1);
t = did2.document.entityTypeOf(epochs{1});   % either layout and name
verifyEqual(testCase, char(t.node), 'EMPTY:0000383');
verifyNotEmpty(testCase, char(t.name));
end

function testKeyingOnTheStringAloneWouldHaveFused(testCase)
% THE LOAD-BEARING TEST OF THIS FILE.
%
% `pairs_minus_strings` is the number of epochs the string key would have
% destroyed. It is the measured hazard restated as an assertion: if anyone ever
% groups on `epochid.epochid` alone, this goes to 0 and two recordings from
% different animals silently become one.
[~, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    sessionBody('sd_B', 'sess_B', 'ts_2009'), ...
    elementEpochBody('ee_1', 'sess_A', 't00070', 'el_1'), ...
    elementEpochBody('ee_2', 'sess_B', 't00070', 'el_2')});
verifyEqual(testCase, rep.distinct_epoch_id_strings, 1, ...
    'one distinct STRING');
verifyEqual(testCase, rep.distinct_session_epoch_pairs, 2, ...
    'two distinct PAIRS -- the key');
verifyEqual(testCase, rep.pairs_minus_strings, 1, ...
    'exactly one epoch would have been lost to fusion');
end

function testManyDocumentsOfOneEpochMintItOnce(testCase)
% The find-or-create half. Corpus B carries 1,239 element_epoch documents over
% 149 distinct strings, so a per-document mint would emit ~8 duplicate entities
% per epoch. Three documents of one epoch here; one epoch out.
[out, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    elementEpochBody('ee_1', 'sess_A', 't00069', 'el_1'), ...
    elementEpochBody('ee_2', 'sess_A', 't00069', 'el_2'), ...
    ingestedBody('efi_1', 'sess_A', 't00069', 'nav_1')});
verifyEqual(testCase, rep.epochs_minted, 1);
verifyEqual(testCase, numel(ofClass(out, 'epoch')), 1);
verifyEqual(testCase, rep.documents_with_epoch_id, 3, ...
    'three documents contributed the key; one epoch came out');
end

function testTheIngestedManifestIsAKeySource(testCase)
% `epochfiles_ingested` carries its epoch id as a plain char field in its OWN
% block. did2.validate.sourceCensus's reader visits only blocks NAMED `epochid`
% / `epoch_id` and so counts ZERO of them -- a documented limit for a census and
% a silent omission for a mint. If the mint ever reuses that reader, corpus B's
% 2,484 manifests stop contributing epochs and this fails.
[out, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    ingestedBody('efi_1', 'sess_A', 't00070', 'nav_1')});
verifyEqual(testCase, rep.documents_with_epoch_id, 1);
verifyEqual(testCase, rep.epochs_minted, 1);
epochs = ofClass(out, 'epoch');
verifyEqual(testCase, char(epochs{1}.get('local_identifier')), 't00070');
end

% ===================== the refusals, each counted ======================

function testNoSessionDocumentMintsNothing(testCase)
% `epoch.session_id` is REQUIRED. An epoch minted with that edge empty VALIDATES
% CLEAN -- +did2/+validate/references.m:90 short-circuits on an empty documentId
% -- so it would rebuild the invented-empty-edge pattern (6,921 documents, 100%
% empty) under the repair's own name. The refusal is the correct behaviour and
% the COUNT is what makes it auditable.
[out, rep] = mintFrom({elementEpochBody('ee_1', 'sess_A', 't00069', 'el_1')});
verifyEqual(testCase, rep.epochs_minted, 0);
verifyEqual(testCase, rep.skipped_no_session_document, 1, ...
    'the refusal must be counted, not merely performed');
verifyEmpty(testCase, ofClass(out, 'epoch'));
end

function testNoEpochEverCarriesAnEmptySessionEdge(testCase)
% The generalisation of the test above, asserted over whatever gets minted
% rather than over a case chosen to fail. Whatever the input, every emitted
% epoch has a populated `session_id`.
[out, ~] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    elementEpochBody('ee_1', 'sess_A', 't00069', 'el_1'), ...
    elementEpochBody('ee_2', 'sess_X', 't00071', 'el_2'), ...
    ingestedBody('efi_1', '',       't00072', 'nav_1')});
epochs = ofClass(out, 'epoch');
% THE DENOMINATOR, asserted before the property. "every epoch has a populated
% session edge" is trivially true of zero epochs, and an empty pass is
% indistinguishable from a real one in the output -- the failure
% tools/check_vacuous_tests.py exists for. Exactly one of these four documents
% can be minted from (sess_A has a session document; sess_X does not; the third
% has no session id at all).
verifyEqual(testCase, numel(epochs), 1, ...
    'the loop below must have something to loop over');
for k = 1:numel(epochs)
    s = epochs{k}.toStruct();
    if did2.schema.cache.shared().sessionIsStated()
        % [session membership is stated, not stored]: no edge is stored;
        % the epoch's session is the one the migration noted, never empty
        verifyFalse(testCase, hasDep(s, 'session_id'), 'no session_id edge is stored');
        verifyNotEmpty(testCase, did2.convert.sessionOf(s), ...
            'a minted epoch with no session is the defect this repair exists to remove');
    else
        verifyTrue(testCase, hasDep(s, 'session_id'));
        verifyNotEmpty(testCase, depValue(s, 'session_id'), ...
            'a required edge emitted empty is the defect this repair exists to remove');
    end
end
end

function testADocumentWithNoSessionIdIsRefusedAndCounted(testCase)
[~, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    ingestedBody('efi_1', '', 't00072', 'nav_1')});
verifyEqual(testCase, rep.skipped_no_session_id, 1);
verifyEqual(testCase, rep.epochs_minted, 0);
end

function testTwoSessionDocumentsForOneSessionIdAreRefused(testCase)
% Not defensive noise: with two candidates the referent is a GUESS, and a wrong
% `session_id` on an epoch is a wrong graph that nothing downstream can audit.
% Corpus measurement says this does not happen (session documents are 1:1 with
% distinct base.session_id in all six corpora, #51), so the refusal costs
% nothing today -- and the count is what would tell us if that changed.
[~, rep] = mintFrom({ ...
    sessionBody('sd_A1', 'sess_A', 'ts_2008'), ...
    sessionBody('sd_A2', 'sess_A', 'ts_2008'), ...
    elementEpochBody('ee_1', 'sess_A', 't00069', 'el_1')});
verifyEqual(testCase, rep.session_documents_seen, 2);
verifyEqual(testCase, rep.skipped_ambiguous_session, 1);
verifyEqual(testCase, rep.epochs_minted, 0);
end

function testTheSyntheticWholeSessionIdIsNotMinted(testCase)
% `whole_session_<reference>` (+ndi/+element/oneepoch.m:42) names a span nothing
% recorded as one epoch. V_eta_epoch_plan.md's fork A1 -- CHOSEN by the team
% 2026-08-10, NOT SIGNED -- says no `epoch` entity is minted for it, because
% that would make `epoch` mean both a recording and a derived aggregate.
%
% THIS TEST PINS AN UNSIGNED DECISION, and says so on purpose: if the team signs
% the other way, this is the test to delete, and `skipped_synthetic` is the
% count that says what it was suppressing. It measures 0 in all six corpora, so
% the guard changes nothing on real data today.
[out, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    oneEpochBody('oe_1', 'sess_A', 'ts_2008', 'el_1')});
verifyEqual(testCase, rep.skipped_synthetic, 1);
verifyEqual(testCase, rep.epochs_minted, 0);
verifyEmpty(testCase, ofClass(out, 'epoch'));
end

function testARealEpochAlongsideASyntheticOneStillMints(testCase)
% The guard must be per-id, not per-batch: one synthetic id must not suppress
% the real epochs sitting beside it.
[~, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    oneEpochBody('oe_1', 'sess_A', 'ts_2008', 'el_1'), ...
    elementEpochBody('ee_1', 'sess_A', 't00069', 'el_2')});
verifyEqual(testCase, rep.skipped_synthetic, 1);
verifyEqual(testCase, rep.epochs_minted, 1);
end

% ===================== find-or-create, not create ======================

function testRunningTwiceMintsNothingTheSecondTime(testCase)
% ndi.migrate.local documents itself as IDEMPOTENT: re-running on a dataset that
% already has a <target>.sqlite reads every document back and runs the second
% pass again. The source documents still carry their `epochid` string, so a pass
% that only ever CREATES would mint a second epoch for the same pair on every
% run -- silently, since nothing counts duplicates.
v1 = { sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
       elementEpochBody('ee_1', 'sess_A', 't00069', 'el_1') };
[out, rep1] = mintFrom(v1);
verifyEqual(testCase, rep1.epochs_minted, 1);
firstEpochs = ofClass(out, 'epoch');
firstId = char(did2.document.idOf(firstEpochs{1}));

[out2, rep2] = did2.convert.epochMint(out, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep2.epochs_minted, 0, 'the second run must mint nothing');
verifyEqual(testCase, rep2.epochs_found_existing, 1, ...
    'and must say it FOUND the epoch rather than that there was none');
secondEpochs = ofClass(out2, 'epoch');
verifyEqual(testCase, numel(secondEpochs), 1);
verifyEqual(testCase, char(did2.document.idOf(secondEpochs{1})), firstId, ...
    'the epoch id must be stable across runs -- everything else points at it');
end

function testTheEpochIndexIsTheSeamOtherPassesUse(testCase)
% #66 (ingested payload), #74 (settings) and #57 (clock alignment) each need to
% resolve (session, epoch string) -> epoch document id. That lookup is published
% here rather than re-derived by each of them, which is how three copies of a
% grouping rule end up disagreeing.
[~, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    sessionBody('sd_B', 'sess_B', 'ts_2009'), ...
    elementEpochBody('ee_1', 'sess_A', 't00070', 'el_1'), ...
    elementEpochBody('ee_2', 'sess_B', 't00070', 'el_2')});
verifyEqual(testCase, numel(rep.epoch_index), 2);
verifyEqual(testCase, sort({rep.epoch_index.session_id}), {'sess_A', 'sess_B'});
for k = 1:numel(rep.epoch_index)
    verifyEqual(testCase, rep.epoch_index(k).local_identifier, 't00070');
    verifyNotEmpty(testCase, rep.epoch_index(k).epoch_document_id);
end
end

% ===================== the one declared, fillable edge =================

function testMethodParametersGetsItsEpochEdge(testCase)
% `method_parameters` is the ONLY class that (a) declares an `epoch_id` edge,
% (b) is emitted by pass 1, and (c) has the epoch string parked for this moment
% (jMethodParameters.m:112-119 writes it to `other.epochid` because jEpochDocId
% answers '' in pass 1). `ingestion_manifest` and `acquisition_metadata_file`
% declare the edge and are not emitted yet.
% (`epochfiles_ingested`'s `epoch_id` is a char FIELD, not an edge, and a grep
% for the name conflates them.)
%
% CORRECTED 2026-08-11. This said "the ONLY class that declares an epoch_id edge
% AND is emitted by pass 1", and enumerated "three DEPENDENCIES over 245 V_eta
% schema files". Both counts were wrong and the conjunction was false:
%
%     DENOMINATOR: 243 V_eta class schemas parsed (not 245)
%     declaring an `epoch_id` DEPENDENCY: 4 -- acquisition_metadata_file,
%       directed_relation, ingestion_manifest, method_parameters
%
% `directed_relation` was missing from the list AND is emitted by pass 1 at nine
% sites (subject_group, neuron_extracellular, treatment_transfer, jTuningFold,
% jEntityRelation, metadata_editor, element, ontology_table_row, ...). It gained
% its epoch_id in the epoch build; the comment predates that and closed an
% enumeration that had since grown.
%
% NOT a new invented-empty-edge instance: directed_relation.epoch_id is
% mustBeNonEmpty:false and documented as empty for timeless relations. The defect
% is the closed enumeration, which is what a reader would trust when deciding
% whether a new emitter needs epoch handling.
%
% UPDATED 2026-12-01 ([parked epochid is a link, not a term], Decided by Jess
% Haley, 2026-12-01, did-schema did_v2_go_forward_class_audit.md): pass 1 no
% longer parks the string; it DEFERS the document (needsEpochContext), and
% this pass mints the epoch for the session the batch holds, stamps the
% link and re-runs the migrator (resolveDeferredMethods, counted
% methods_deferred_*). The settings are a pipeline ([multi-step methods are
% pipelines]): the filter step and the detection settings, both linked.
[out, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    extractionModificationBody('sepm_1', 'sess_A', 't00069', 'el_1')});
verifyEqual(testCase, rep.epochs_minted, 1);
verifyEqual(testCase, rep.methods_deferred_seen, 1);
verifyEqual(testCase, rep.methods_deferred_resolved, 1);
verifyEqual(testCase, rep.methods_deferred_epochs_minted, 1);
verifyEmpty(testCase, out.quarantine);
mp = ofClass(out, 'method');
verifyEqual(testCase, numel(mp), 2, 'the filter step and the detection settings');
epochs = ofClass(out, 'epoch');
epochDocId = char(did2.document.idOf(epochs{1}));
for k = 1:numel(mp)
    verifyEqual(testCase, depValue(mp{k}.toStruct(), 'epoch_id'), epochDocId, ...
        'the edge must point at the minted epoch, not at the v1 string');
end
end

function testTheParkedStringLeavesWhenTheEdgeArrives(testCase)
% One fact, one place. Leaving `other.epochid` beside the edge would store the
% epoch association twice with nothing saying which is authoritative -- open
% item #69's defect, created deliberately.
out = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    extractionModificationBody('sepm_1', 'sess_A', 't00069', 'el_1')});
mp = ofClass(out, 'method');
% #88: the parked string is the method's 'epochid' parameter entry
verifyEqual(testCase, parkedEpochJ(mp{1}), '', ...
    'the parked string must not survive alongside its edge');
end

function testAnUnresolvableEpochCarriesTheDocument(testCase)
% INVERTED 2026-12-01 (was testAnUnresolvableEpochLeavesTheStringParked).
% [parked epochid is a link, not a term] (Decided by Jess Haley, 2026-12-01,
% did-schema did_v2_go_forward_class_audit.md): "one it cannot resolve is
% carried". No session document -> no epoch -> the settings document is
% carried whole as v1 (carry-185), so the epoch string, the only record that
% these settings were scoped to one epoch (spikeextractor.m:388-391 does a
% live three-way lookup that includes it), is kept as v1 wrote it.
[out, rep] = mintFrom({ ...
    extractionModificationBody('sepm_1', 'sess_A', 't00069', 'el_1')});
verifyEqual(testCase, rep.epochs_minted, 0);
verifyEqual(testCase, rep.methods_deferred_seen, 1);
verifyEqual(testCase, rep.methods_deferred_carried_unresolved, 1);
verifyEmpty(testCase, out.quarantine);
verifyEmpty(testCase, ofClass(out, 'method'));
c = ofClass(out, 'spike_extraction_parameters_modification');
assertNumElements(testCase, c, 1);
verifyEqual(testCase, char(c{1}.get('document_class.schema_version')), 'did_v1');
verifyEqual(testCase, char(c{1}.get('epochid.epochid')), 't00069');
end

% ===================== validation ======================================

function testMintedEpochValidatesAgainstItsSchema(testCase)
% Validation ON. This is the test that fails if `epoch`'s built schema and the
% minted body ever disagree -- e.g. if `local_identifier` moved block, or if a
% future required field arrived that the mint cannot fill.
%
% Requires the assembled V_eta schema set on DID_SCHEMA_PATH (the quick gate
% assembles it), which is why the rest of this file runs with Validate false.
out = did2.convert.v1_to_v2({ ...
        sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
        elementEpochBody('ee_1', 'sess_A', 't00069', 'el_1')}, ...
    'Validate', false, 'TargetVersion', 'did_v2');
[out, rep] = did2.convert.epochMint(out, ...
    'Validate', true, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep.mint_quarantined, 0, ...
    'a minted epoch that cannot validate is a build defect, not a data problem');
verifyEqual(testCase, rep.epochs_minted, 1);
epochs = ofClass(out, 'epoch');
d = epochs{1};
verifyEqual(testCase, char(d.get('local_identifier')), 't00069');
verifyEqual(testCase, did2.unittest.helpers.sessionRead(d, depValue(d.toStruct(), 'session_id')), did2.unittest.helpers.sessionDocumentId('sd_A', 'sess_A'));
end

function testTheMintEmitsNoEdgeItCannotPopulate(testCase)
% SPLIT 2026-08-14, and the `time_reference_1` half is INVERTED rather than
% deleted. This test asserted BOTH edges were absent, on the stated premise that
% "neither is derivable from an epoch-id string: the per-clock extents live in
% `daqreader_epochdata_ingested.epochtable`".
%
% THAT PREMISE WAS INCOMPLETE, and #60 option A is the team recognising it: the
% extents ALSO live in `acquisition_epoch.clocks`, which this very fixture
% carries. So the mint CAN now populate `time_reference_#` -- with a real
% relative_reference document in the same batch -- and the half of this test
% covering it moved to testEpochGainsATimeReferencePerClock.
%
% THE TEST'S INTENT SURVIVES UNCHANGED and is why the split is a split rather
% than a deletion: no edge may be emitted that cannot be populated. That is
% still asserted here for `instrument_id`, which genuinely is not derivable --
% it needs the daq graph (#59). Declaring an edge empty is the pattern that put
% 26,406 documents into the census while every gate stayed green.
[out, ~] = mintFrom([{ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    elementEpochBody('ee_1', 'sess_A', 't00069', 'el_1')}, ...
    rigBodies('sess_A', 't00069', {'el_1'}, 'rig1')]);   % [device clocks on one epoch]
epochs = ofClass(out, 'epoch');
s = epochs{1}.toStruct();
verifyFalse(testCase, hasDep(s, 'instrument_id'), ...
    'instrument_id needs the daq graph (#59) and must stay absent');
% AND THE EDGE THAT IS NOW EMITTED MUST NOT DANGLE -- which is the defect this
% inversion was paid for. The first version of option A put the references in
% `extraBodies` without an arming entry, so they were validated and then dropped
% while the epoch kept pointing at them. Asserting the edge EXISTS is not
% enough; the document it names has to be in the batch.
% [times are linked from the time, not the epoch] (Jess Haley,
% 2026-12-02): the epoch names no time; a time in the batch names it
verifyFalse(testCase, hasDep(s, 'time_reference_id'), 'the epoch names a time');
frames = cellfun(@(d) depValueOf(d, 'frame_id'), ofClass(out, refClass()), ...
    'UniformOutput', false);
verifyTrue(testCase, any(strcmp(frames, char(did2.document.idOf(s)))), ...
    'no time in the batch is framed by the epoch');
end

function testPassOneBehaviourIsUnchangedByTheMint(testCase)
% The mint ADDS; it must not disturb what pass 1 produced. In particular
% `element_epoch` is handed on as v1 ([retired classes leave V2], Jess Haley,
% 2026-10-25, step (1); it was renamed to `acquisition_epoch` until then) and
% keeps its `epochid` string -- #60's own ordering constraint is that the
% string may not leave before every epoch-scoped document carries its
% replacement edge, and that rewire is NOT part of this build.
[out, ~] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    elementEpochBody('ee_1', 'sess_A', 't00069', 'el_1')});
verifyTrue(testCase, any(strcmp(classNames(out), 'element_epoch')));
ae = ofClass(out, 'element_epoch');
verifyEqual(testCase, char(ae{1}.get('document_class.schema_version')), 'did_v1');
verifyEqual(testCase, char(ae{1}.get('epochid.epochid')), 't00069', ...
    'the v1 handle stays until the 15-class rewire lands');
verifyFalse(testCase, hasDep(ae{1}.toStruct(), 'epoch_id'), ...
    ['element_epoch declares no epoch_id edge, so the mint must not ' ...
     'stamp one -- an undeclared edge is the invented-edge pattern reversed']);
end

% ===================== the ingested-metadata fold ======================
%
%   WHAT THESE PIN. `daqmetadatareader_epochdata_ingested` ->
%   `acquisition_metadata_file` is TEAM-SIGNED (V_eta_ingested_payload_findings
%   .md, TEAM-SIGN-OFF [daq ingested payloads], 2026-08-08). The fold itself
%   lives in +migrators_j/daqmetadatareader_epochdata_ingested.m and is pinned
%   by testMigratorsJIngested; what is pinned HERE is the ARMING -- that this
%   pass stamps the `epoch_id` edge the migrator is guarded on, that it stamps
%   the RIGHT one, and that it refuses rather than stamping a wrong or empty
%   one.
%
%   THE ARMING IS NOT A NEW DESIGN. jEpochDocId's own header states the
%   handoff: "The day the epoch pass stamps an `epoch_id` edge, these migrators
%   convert with no further change; the tests drive both branches." These are
%   the tests for the day that happened.
%
%   NEVER EXECUTED HERE (no MATLAB in this container -- `command -v matlab
%   octave octave-cli` prints nothing and exits 1). CI is the first run.

function v1 = metadataIngestedBody(docId, sessionId, epochId, readerId, files)
%METADATAINGESTEDBODY A did_v1 `daqmetadatareader_epochdata_ingested`.
%
%   TEMPLATE (git show origin/main:src/ndi/ndi_common/database_documents/\
%   ingestion/daqmetadatareader_epochdata_ingested.json):
%       superclasses  base, epochid
%       depends_on    [ { "name": "daqmetadatareader_id", "value": "" } ]
%       files         { "file_list": [ "data.bin" ] }
%       daqmetadatareader_epochdata_ingested { }        <- NO FIELDS AT ALL
%
%   WRITER (+ndi/+daq/metadatareader.m, ingest_epochfiles):
%       134  epochid_struct.epochid = epoch_id;
%       136  d = ndi.document('daqmetadatareader_epochdata_ingested', ...
%                             'epochid', epochid_struct);
%       137  d = d.set_dependency_value('daqmetadatareader_id', obj.id());
%       144  d = d.add_file('data.bin',[metadatafile '.nbf.tgz']);
%
%   So the writer sets exactly three things, and the fixture sets exactly those
%   three. FILES is a parameter only so the no-bytes branch can be driven; every
%   real document has one, and `data.bin`'s bytes are a `.nbf.tgz` archive under
%   a generic name -- NOT typed here, deliberately (the plan: "Do not type
%   `data.bin`").
v1 = struct();
v1.document_class = struct( ...
    'definition',         '$NDIDOCUMENTPATH/ingestion/daqmetadatareader_epochdata_ingested.json', ...
    'validation',         '$NDISCHEMAPATH/ingestion/daqmetadatareader_epochdata_ingested_schema.json', ...
    'class_name',         'daqmetadatareader_epochdata_ingested', ...
    'property_list_name', 'daqmetadatareader_epochdata_ingested', ...
    'class_version',      1, ...
    'superclasses',       [ struct('definition', '$NDIDOCUMENTPATH/base.json'), ...
                            struct('definition', '$NDIDOCUMENTPATH/epochid.json')]);
v1.depends_on = struct('name', 'daqmetadatareader_id', 'value', readerId);
v1.base = struct('id', docId, 'session_id', sessionId, ...
    'name', '', 'datestamp', '2024-03-23T13:47:40.237Z');
v1.epochid = struct('epochid', epochId);
v1.daqmetadatareader_epochdata_ingested = struct();
v1.files = struct('file_list', {files});
end

function testTheMintArmsTheIngestedMetadataFold(testCase)
% did-schema #88 RETIRED the fold target `acquisition_metadata_file` (#73 item
% 61: its bytes become an opaque_body of the stimulator's term_manipulation, an
% NDI second-pass need). The mint still ARMS the fold -- it stamps the epoch
% edge and hands the body to the migrator -- and the migrator DECLINES, so the
% document passes through unchanged as its did_v1 tombstone. UPDATED for #88:
% this asserts the arming happened and the decline is counted, not silent.
[out, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    metadataIngestedBody('amf_1', 'sess_A', 't00001', 'mdr_1', {'data.bin'})});
verifyEqual(testCase, rep.metadata_ingested_seen, 1, ...
    'the source document must be SEEN before any other count means anything');
verifyFalse(testCase, rep.metadata_fold_vacuous);
verifyEqual(testCase, rep.metadata_ingested_edges_stamped, 1);
verifyEqual(testCase, rep.metadata_ingested_folds_emitted, 0);
verifyEqual(testCase, rep.metadata_ingested_folds_withheld, 1);
verifyEqual(testCase, rep.metadata_refused_migrator_declined, 1);
verifyEqual(testCase, rep.metadata_refused_total, 1);
verifyEmpty(testCase, ofClass(out, 'acquisition_metadata_file'), ...
    '#88 has no acquisition_metadata_file; nothing may be emitted under it');
verifyNumElements(testCase, ofClass(out, 'daqmetadatareader_epochdata_ingested'), 1, ...
    'the source passes through under its tombstone');
end


function testTheFoldedFilePointsAtTheEpochThatWasMinted(testCase)
% UPDATED for #88 (fold retired, see above): the epoch the metadata document
% names IS still minted from its string, and the passthrough keeps its reader
% edge verbatim while carrying no stamped epoch edge (a declined fold is a no-op).
[out, ~] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    metadataIngestedBody('amf_1', 'sess_A', 't00001', 'mdr_1', {'data.bin'})});
epochs = ofClass(out, 'epoch');
verifyNumElements(testCase, epochs, 1);
verifyEqual(testCase, char(epochs{1}.get('local_identifier')), 't00001');
kept = ofClass(out, 'daqmetadatareader_epochdata_ingested');
s = kept{1}.toStruct();
verifyEqual(testCase, depValue(s, 'daqmetadatareader_id'), 'mdr_1');
verifyFalse(testCase, hasDep(s, 'epoch_id'));
end


function testTheFoldPreservesTheIdAndCarriesTheBytes(testCase)
% UPDATED for #88: the passthrough keeps its id and its bytes.
[out, ~] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    metadataIngestedBody('amf_1', 'sess_A', 't00001', 'mdr_1', {'data.bin'})});
kept = ofClass(out, 'daqmetadatareader_epochdata_ingested');
verifyEqual(testCase, char(did2.document.idOf(kept{1})), 'amf_1');
s = kept{1}.toStruct();
verifyTrue(testCase, isfield(s, 'files') && isfield(s.files, 'file_list'));
verifyTrue(testCase, any(strcmp(s.files.file_list, 'data.bin')), ...
    'data.bin rides on the passthrough until the NDI second pass moves it');
end


function testTheEpochStringLeavesInTheSameStepTheEdgeArrives(testCase)
% The string and the edge move together. UPDATED for #88: the fold is declined,
% so NEITHER moves -- no epoch_id edge, and the epochid string stays.
[out, ~] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    metadataIngestedBody('amf_1', 'sess_A', 't00001', 'mdr_1', {'data.bin'})});
s = ofClass(out, 'daqmetadatareader_epochdata_ingested');
s = s{1}.toStruct();
verifyFalse(testCase, hasDep(s, 'epoch_id'));
verifyEqual(testCase, char(s.epochid.epochid), 't00001');
end


function testTwoSessionsReusingOneEpochStringFoldToDifferentEpochs(testCase)
% One epoch string in two sessions is two epochs. UPDATED for #88 (fold retired):
% asserted on the minted epochs themselves.
[out, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    sessionBody('sd_B', 'sess_B', 'ts_2009'), ...
    metadataIngestedBody('amf_A', 'sess_A', 't00001', 'mdr_A', {'data.bin'}), ...
    metadataIngestedBody('amf_B', 'sess_B', 't00001', 'mdr_B', {'data.bin'})});
verifyEqual(testCase, rep.epochs_minted, 2, ...
    'one string, two sessions, two epochs -- the pair is the key');
verifyEqual(testCase, rep.metadata_ingested_edges_stamped, 2);
epochs = ofClass(out, 'epoch');
verifyNumElements(testCase, epochs, 2);
owners = cellfun(@(e) did2.unittest.helpers.sessionRead(e, depValue(e.toStruct(), 'session_id')), epochs, 'UniformOutput', false);
verifyEqual(testCase, sort(owners), sort({did2.unittest.helpers.sessionDocumentId('sd_A', 'sess_A'), ...
    did2.unittest.helpers.sessionDocumentId('sd_B', 'sess_B')}));
end


function testAnUnresolvableEpochLeavesTheDocumentAsItWas(testCase)
% NO SESSION DOCUMENT => NO EPOCH => NO FOLD. The refusal is the point: the
% alternative is an `acquisition_metadata_file` whose REQUIRED `epoch_id` is
% empty, which VALIDATES CLEAN because +did2/+validate/references.m:90 skips
% empty edges -- the mechanism behind the whole invented-empty-edge census. It
% would also destroy the only record of which epoch the bytes belong to, since
% the target class cannot carry the string.
[out, rep] = mintFrom({ ...
    metadataIngestedBody('amf_1', 'sess_A', 't00001', 'mdr_1', {'data.bin'})});
verifyEqual(testCase, rep.metadata_ingested_seen, 1);
verifyEqual(testCase, rep.metadata_refused_no_epoch_document, 1);
verifyEqual(testCase, rep.metadata_refused_total, 1);
verifyEqual(testCase, rep.metadata_ingested_edges_stamped, 0);
verifyEqual(testCase, rep.metadata_ingested_folds_emitted, 0);

verifyEmpty(testCase, ofClass(out, 'acquisition_metadata_file'), ...
    'no epoch means no carrier -- refuse, do not emit an observation about nobody');
kept = ofClass(out, 'daqmetadatareader_epochdata_ingested');
verifyNumElements(testCase, kept, 1, ...
    'the source document survives untouched under its restored tombstone');
s = kept{1}.toStruct();
verifyFalse(testCase, hasDep(s, 'epoch_id'), ...
    'a refused fold must leave no stamped edge behind on the passthrough');
verifyEqual(testCase, char(s.epochid.epochid), 't00001', ...
    'the epoch attribution stays as the string it arrived as');
end

function testNoFoldedFileEverCarriesAnEmptyEpochEdge(testCase)
% UPDATED for #88: nothing folds; neither passthrough carries an epoch edge,
% empty or not.
[out, ~] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    metadataIngestedBody('amf_ok',   'sess_A', 't00001', 'mdr_1', {'data.bin'}), ...
    metadataIngestedBody('amf_nosess', 'sess_Z', 't00002', 'mdr_2', {'data.bin'})});
verifyEmpty(testCase, ofClass(out, 'acquisition_metadata_file'));
kept = ofClass(out, 'daqmetadatareader_epochdata_ingested');
verifyNumElements(testCase, kept, 2);
for k = 1:numel(kept)
    verifyFalse(testCase, hasDep(kept{k}.toStruct(), 'epoch_id'));
end
end


function testTheMigratorsOwnGuardsStillDecide(testCase)
% This pass supplies the epoch and NOTHING ELSE. The migrator's other two
% guards -- no reader edge, no bytes -- remain the authority on whether a fold
% is safe, and a decline is COUNTED rather than absorbed. A document with no
% bytes has nothing this class can hold: `data.bin` is REQUIRED on both the NDI
% schema document and the V_eta class, and unlike `depends_on` nothing skips an
% empty `file`.
[out, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    metadataIngestedBody('amf_1', 'sess_A', 't00001', 'mdr_1', {})});
verifyEqual(testCase, rep.metadata_ingested_seen, 1);
verifyEqual(testCase, rep.metadata_ingested_edges_stamped, 1, ...
    'the epoch WAS resolvable -- the refusal came from the migrator, not from here');
verifyEqual(testCase, rep.metadata_refused_migrator_declined, 1);
verifyEqual(testCase, rep.metadata_ingested_folds_emitted, 0);
verifyEmpty(testCase, ofClass(out, 'acquisition_metadata_file'));
kept = ofClass(out, 'daqmetadatareader_epochdata_ingested');
verifyNumElements(testCase, kept, 1);
verifyFalse(testCase, hasDep(kept{1}.toStruct(), 'epoch_id'), ...
    'the stamped edge is discarded with the declined body, so a decline is a no-op');
end

function testTheFoldIsVacuousNotCleanWhenNoSourceIsPresent(testCase)
% A ZERO OVER A ZERO DENOMINATOR MUST SAY SO. Every corpus that holds no
% `daqmetadatareader_epochdata_ingested` document produces the same all-zero
% block as a corpus where the fold ran and failed on every document. Without
% `metadata_fold_vacuous` those two readings are identical -- which is the
% silentLoss defect exactly, and the reason operating rule 5 exists.
[~, rep] = mintFrom({ ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    elementEpochBody('ee_1', 'sess_A', 't00069', 'el_1')});
verifyTrue(testCase, rep.metadata_fold_vacuous, ...
    'no source documents: the zeros below are untested, not clean');
verifyEqual(testCase, rep.metadata_ingested_seen, 0);
verifyEqual(testCase, rep.metadata_ingested_folds_emitted, 0);
verifyEqual(testCase, rep.metadata_refused_total, 0);
verifyEqual(testCase, rep.epochs_minted, 1, ...
    'the rest of the pass is unaffected by having nothing to fold');
end

function testRunningTwiceFoldsOnceAndSaysSo(testCase)
% Find-or-create on a re-run. UPDATED for #88: the declined fold leaves the
% source in place, so the second run sees it again and finds (does not re-mint)
% its epoch.
v1 = { ...
    sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
    metadataIngestedBody('amf_1', 'sess_A', 't00001', 'mdr_1', {'data.bin'})};
[out, rep1] = mintFrom(v1);
verifyEqual(testCase, rep1.epochs_minted, 1);
[out2, rep2] = did2.convert.epochMint(out, ...
    'Validate', false, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep2.epochs_minted, 0, ...
    'find-or-create: the epoch already in the batch is found, not re-minted');
verifyEqual(testCase, rep2.epochs_found_existing, 1);
verifyNumElements(testCase, ofClass(out2, 'epoch'), 1);
verifyNumElements(testCase, ofClass(out2, 'daqmetadatareader_epochdata_ingested'), 1);
end


function testTheFoldedFileValidatesAgainstItsSchema(testCase)
% Validation ON. PORTED TO did-schema #88 (2026-10-21): the fold target
% `acquisition_metadata_file` was RETIRED (#73 item 61), so the migrator the
% mint arms DECLINES and the source passes through as its did_v1 tombstone
% (testTheMintArmsTheIngestedMetadataFold pins the counters with validation
% off). What this test still owns is the same property it always did: the body
% that LEAVES the mint must validate. Here that is the tombstone, under the
% real validator -- a #88 tombstone that disagreed with the passthrough (a new
% required field, a renamed edge, the stamped `epoch_id` undeclared) would
% quarantine here and nowhere else.
%
% Requires the assembled V_eta schema set on DID_SCHEMA_PATH, which is why the
% rest of this file runs with Validate false.
%
% UPDATED 2026-10-30. The body that leaves the mint is no longer checked
% against a V_eta tombstone: the migrator carries every v1 metadata document
% whole as v1 (carry-046, stamped did_v1), and a carried document is checked
% against NDI's own v1 template, never V_eta. [one folder, final classes only]
% (Jess Haley, 2026-10-29, did-schema V_eta_go_forward_class_audit.md) deletes
% the `daqmetadatareader_epochdata_ingested` file on that ground, so this test
% no longer probes it (a probe of a deleted file would SKIP the test, not fail
% it). It probes `entity` instead -- disposition `persist`, the class of the
% epochs this mint emits -- and asserts what holds with or without the file:
% nothing quarantines under validation and the source leaves the mint as the
% untouched did_v1 carry.
did2.unittest.helpers.installSchemaPath(testCase, ...
    'skipping the ingested-metadata validation test');
try
    did2.schema.cache.shared().getClass('entity');
catch err
    assumeFail(testCase, ...
        ['DID_SCHEMA_PATH does not resolve entity (' err.message ').']);
end
out = did2.convert.v1_to_v2({ ...
        sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
        metadataIngestedBody('amf_1', 'sess_A', 't00001', 'mdr_1', {'data.bin'})}, ...
    'Validate', false, 'TargetVersion', 'did_v2');
[out, rep] = did2.convert.epochMint(out, ...
    'Validate', true, 'TargetVersion', 'did_v2');
verifyEqual(testCase, rep.mint_quarantined, 0, ...
    'a body leaving the mint that cannot validate is a build defect, not a data problem');
verifyEqual(testCase, rep.metadata_ingested_folds_emitted, 0, ...
    '#88 has no fold target; nothing may be emitted');
verifyEqual(testCase, rep.metadata_ingested_folds_withheld, 1);
verifyEmpty(testCase, ofClass(out, 'acquisition_metadata_file'));
kept = ofClass(out, 'daqmetadatareader_epochdata_ingested');
verifyNumElements(testCase, kept, 1, ...
    'the source leaves the mint as the carried v1 document');
if isscalar(kept)
    verifyEqual(testCase, char(kept{1}.get('document_class.schema_version')), 'did_v1', ...
        'the carry is stamped did_v1, so no V_eta schema is its contract');
end
end

% ===================== the 1 -> N arming path ==========================
%
%   ADDED 2026-08-12. Until then every arming loop in did2.convert.epochMint was
%   1 -> 1 and the file said so in as many words -- `:641 isscalar(folded)` and
%   `:689 "this batch is 1 -> 1 throughout"`. All three migrators waiting on the
%   epoch pass return MORE THAN ONE BODY on their armed branch, re-derived
%   2026-08-12 by reading the branch rather than the note:
%
%     +migrators_j/stimulus_response_scalar.m:287,307-310  {leaf, anchor[, sw]}
%     +migrators_j/daqreader_epochdata_ingested.m:105      [{preBody}, refs]
%     +migrators_j/daqreader_image_epochdata_ingested.m:103  same
%
%   so reusing the scalar assertion would have DROPPED the minted references and
%   left `time_reference_1` pointing outside the batch -- an ORPHAN, which the
%   corpus digest prints no counter for (open item #95).
%
%   NOTHING IN PRODUCTION RETURNS N TODAY, and that is a SCHEMA fact, not an
%   omission: re-derived 2026-08-12 over the built tree (247 JSON files, 241
%   with a document_class, deps read by JSON path and not by grep) exactly FOUR
%   classes declare an `epoch_id` dependency -- acquisition_metadata_file,
%   ingestion_manifest, directed_relation, method_parameters -- and none of the
%   three migrators above emits one of them on the arm. So the 1 -> N path is
%   driven here through `ArmingMigrators`, which exists for exactly that. A path
%   that ships without ever executing is this project's signature defect: a zero
%   that is a property of never having run.
%
%   THE STUB IS NOT AN INVENTION. It calls the REAL fold for the primary and the
%   REAL +migrators_j/daqreader_epochdata_ingested for the extras, so the extra
%   bodies are built by did2.convert.epochClockReferences -- the very helper both daqreader
%   arms use. Fixtures come from the emitter, never from a schema.

function tbl = armingTable(fcn)
%ARMINGTABLE The ArmingMigrators override, one row, same key epochMint arms.
tbl = struct('daqmetadatareader_epochdata_ingested', fcn);
end

function refs = realEpochExtentReferences(nClocks)
%REALEPOCHEXTENTREFERENCES N `relative_reference` bodies from the REAL emitter.
%   +migrators_j/daqreader_epochdata_ingested returns [{preBody}, refs] on its
%   armed branch; refs is what did2.convert.epochClockReferences built, one per clock. Take
%   everything after the pre-body.
refs = {};
if nClocks < 1
    % The migrator returns the BARE pre-body (not a cell) when there is nothing
    % to reference -- daqreader_epochdata_ingested.m:101-104 -- so `bodies(2:end)`
    % below would not be a cell. Short-circuit rather than special-case it after.
    return;
end
clocks = cell(1, nClocks);
t0t1   = zeros(2, nClocks);
for k = 1:nClocks
    clocks{k}  = sprintf('dev_local_time_%d', k);
    t0t1(:, k) = [0; 10 * k];
end
% the time model places only the clocks it decides (did2.convert.epochTime:
% dev_local_time, exp_global_time, utc; a suffixed name is not placed), and
% one time per (epoch, clock): N distinct real bodies need N decided clocks
placed = {'dev_local_time', 'exp_global_time', 'utc'};
assert(nClocks <= numel(placed), 'at most %d decided clocks', numel(placed));
clocks = placed(1:nClocks);
for k = 1:nClocks
    if k == 1; t0t1(:, k) = [0; 10]; else; t0t1(:, k) = [738000; 738000.5]; end
end
v1 = struct();
v1.document_class = struct('class_name', 'daqreader_epochdata_ingested', ...
    'class_version', '1.0.0', ...
    'superclasses', [ struct('class_name', 'base', 'class_version', '1.0.0'), ...
        struct('class_name', 'epochid', 'class_version', '1.0.0') ]);
v1.depends_on = [ struct('name', 'daqreader_id', 'value', 'dr_1'), ...
                  struct('name', 'epoch_id',     'value', 'epoch_doc_stub') ];
v1.base = struct('id', 'ing_stub', 'session_id', 'sess_A', ...
    'name', 'ingested', 'datestamp', '2024-06-01T12:00:00.000Z');
v1.epochid = struct('epochid', 't00001');
v1.daqreader_epochdata_ingested = struct('epochtable', ...
    struct('epochclock', {clocks}, 't0_t1', t0t1));
bodies = did2.convert.migrators_j.daqreader_epochdata_ingested(v1);
refs = bodies(2:end);
end

function fcn = foldPlusNReferences(nExtras)
%FOLDPLUSNREFERENCES The production fold, then N real reference bodies.
%   The SHAPE all three waiting migrators return: body 1 replaces the source,
%   bodies 2..N are new documents the source points at.
fcn = @(b) [ {realFoldPrimary(b)}, realEpochExtentReferences(nExtras) ];
end

function primary = realFoldPrimary(b)
% THE ARMING MECHANISM'S FIXTURE. The real migrator declines on #88 (its target
% `acquisition_metadata_file` was retired, #73 item 61), so a test of the CARRY
% machinery -- 1 -> N, id preservation, atomic refusal -- needs a primary that
% folds. This builds the shape the fold used to emit: id preserved, the stamped
% epoch edge kept, the class renamed to the target armingIsSafe checks for. It is
% a test fixture of the mechanism, not a claim about the schema.
primary = b;
primary.document_class = struct('class_name', 'acquisition_metadata_file', ...
    'class_version', '1.0.0', 'superclasses', struct('class_name', 'base', ...
    'class_version', '1.0.0'));
if isfield(primary, 'epochid'); primary = rmfield(primary, 'epochid'); end
if isfield(primary, 'daqmetadatareader_epochdata_ingested')
    primary = rmfield(primary, 'daqmetadatareader_epochdata_ingested');
end
% a fold writes v2 through the builder, which stamps did_v2; the rebuild's
% v1_to_v2 call then takes the short-circuit (there is no identity fallback
% for a class it would otherwise have to route: [early migration pieces fixed])
primary.document_class.schema_version = did2.schema.v2Stamp();
end


function [out, rep] = mintWithArming(v1, fcn)
out = runJ(v1);
[out, rep] = did2.convert.epochMint(out, 'Validate', false, ...
    'TargetVersion', 'did_v2', 'ArmingMigrators', armingTable(fcn));
end

function v1 = oneMetadataBatch()
v1 = { sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
       metadataIngestedBody('amf_1', 'sess_A', 't00001', 'mdr_1', {'data.bin'}) };
end

function testTheArmingPathStatesItsDenominatorBeforeItsResult(testCase)
% The arming path reports what it was offered before what it carried. UPDATED
% for #88: with the REAL migrator (which declines) one body is offered and
% dropped for a named reason; with the mechanism fixture one is offered and
% carried.
[~, rep] = mintFrom(oneMetadataBatch());
verifyFalse(testCase, rep.arming_vacuous);
verifyEqual(testCase, rep.arming_calls, 1);
verifyEqual(testCase, rep.arming_bodies_offered, 1);
verifyEqual(testCase, rep.arming_bodies_carried, 0);
verifyEqual(testCase, rep.arming_bodies_dropped, 1);
verifyEqual(testCase, rep.arming_bodies_dropped_declined, 1);
[~, rep] = mintWithArming(oneMetadataBatch(), @(b) {realFoldPrimary(b)});
verifyEqual(testCase, rep.arming_bodies_offered, 1);
verifyEqual(testCase, rep.arming_bodies_carried, 1);
verifyEqual(testCase, rep.arming_bodies_dropped, 0, ...
    'a MEASURED zero: one body was offered and that same body was carried');
verifyEqual(testCase, rep.arming_extra_bodies_offered, 0);
verifyEqual(testCase, rep.arming_max_bodies_per_call, 1);
verifyEqual(testCase, rep.arming_calls_returning_multiple, 0);
end


function testNoArmedMigratorAtAllIsVACUOUSNotZero(testCase)
% "did not run" and "ran and found nothing" must not read the same. With no
% source document the arming path never fires, and `arming_vacuous` is what says
% so -- every arming zero below it is then a zero over a zero denominator.
[~, rep] = mintFrom({ sessionBody('sd_A', 'sess_A', 'ts_2008'), ...
                      elementEpochBody('ee_1', 'sess_A', 't00069', 'el_1') });
verifyTrue(testCase, rep.arming_vacuous);
verifyEqual(testCase, rep.arming_calls, 0);
verifyEqual(testCase, rep.arming_bodies_offered, 0);
verifyEqual(testCase, rep.arming_bodies_carried, 0);
verifyEqual(testCase, rep.arming_bodies_dropped, 0);
end

function testAMigratorReturningThreeBodiesLandsAllThree(testCase)
% THE HEADLINE OF THIS BUILD. The old path unwrapped a 1-cell and treated
% anything else as a refusal, so two of these three would have been built,
% and silently discarded.
[out, rep] = mintWithArming(oneMetadataBatch(), foldPlusNReferences(2));

verifyEqual(testCase, rep.arming_calls, 1);
verifyEqual(testCase, rep.arming_bodies_offered, 3, ...
    'the DENOMINATOR: the migrator handed back three bodies');
verifyEqual(testCase, rep.arming_bodies_carried, 3, ...
    'all three must reach the batch -- this is the assertion the rebuild is for');
verifyEqual(testCase, rep.arming_bodies_dropped, 0);
verifyEqual(testCase, rep.arming_extra_bodies_offered, 2);
verifyEqual(testCase, rep.arming_extra_bodies_carried, 2);
verifyEqual(testCase, rep.arming_max_bodies_per_call, 3);
verifyEqual(testCase, rep.arming_calls_returning_multiple, 1);

verifyNumElements(testCase, ofClass(out, 'acquisition_metadata_file'), 1, ...
    'body 1 still takes the source document''s slot');
verifyEmpty(testCase, ofClass(out, 'daqmetadatareader_epochdata_ingested'), ...
    'the source class must not survive alongside the fold');
verifyNumElements(testCase, ofClass(out, refClass()), 2, ...
    'bodies 2..N must be APPENDED -- the half that did not exist before');
end

function testTheMintedReferencesAreTheEmittersOwnAndKeepTheirIds(testCase)
% Not merely "two documents of the right class arrived". The bodies the migrator
% built must be the bodies that landed, id for id, or the batch holds something
% nobody minted.
[out, ~] = mintWithArming(oneMetadataBatch(), foldPlusNReferences(2));
landed = ofClass(out, refClass());
ids = sort(cellfun(@(d) char(did2.document.idOf(d)), landed, 'UniformOutput', false));
verifyNumElements(testCase, unique(ids), 2, ...
    'two distinct reference documents, not one document counted twice');
for k = 1:numel(landed)
    verifyNotEmpty(testCase, anchorOf(landed{k}), ...
        'a reference with no referent is the empty-required-edge pattern');
end
end

function testAddingOneMoreBodyAddsOneMoreDocument(testCase)
% THE MUTATION-SHAPED ASSERTION, and the one that fails the day anyone
% reintroduces `if iscell(folded) && isscalar(folded); folded = folded{1}; end`.
% Under that line every N would land the same single document, so the count
% would not move with N. It is asked as a DIFFERENCE so no constant can satisfy
% it.
[outA, repA] = mintWithArming(oneMetadataBatch(), foldPlusNReferences(1));
[outB, repB] = mintWithArming(oneMetadataBatch(), foldPlusNReferences(3));
verifyEqual(testCase, repA.arming_bodies_offered, 2);
verifyEqual(testCase, repB.arming_bodies_offered, 4);
verifyEqual(testCase, numel(outB.migrated) - numel(outA.migrated), 2, ...
    'two extra bodies offered must be two extra documents in the batch');
verifyEqual(testCase, repB.arming_extra_bodies_carried ...
    - repA.arming_extra_bodies_carried, 2);
end

function testDroppedEqualsOfferedMinusCarriedAndTheReasonsSumToIt(testCase)
% An instrument whose parts do not add up is not an instrument. Checked on a
% batch that carries AND on one that refuses, so the identity cannot hold by
% both sides being zero.
for nExtras = [0 2]
    [~, rep] = mintWithArming(oneMetadataBatch(), foldPlusNReferences(nExtras));
    verifyEqual(testCase, rep.arming_bodies_dropped, ...
        rep.arming_bodies_offered - rep.arming_bodies_carried);
    verifyEqual(testCase, rep.arming_bodies_dropped, ...
        rep.arming_bodies_dropped_declined ...
        + rep.arming_bodies_dropped_id_not_preserved ...
        + rep.arming_bodies_dropped_undeclared_edge ...
        + rep.arming_bodies_dropped_not_rebuilt ...
        + rep.arming_bodies_dropped_epoch_lost, ...
        'every dropped body must be dropped for a NAMED reason');
end
[~, repBad] = mintWithArming(oneMetadataBatch(), @(b) reIdentifiedFold(b));
verifyEqual(testCase, repBad.arming_bodies_dropped, ...
    repBad.arming_bodies_offered - repBad.arming_bodies_carried);
verifyEqual(testCase, repBad.arming_bodies_dropped, ...
    repBad.arming_bodies_dropped_declined ...
    + repBad.arming_bodies_dropped_id_not_preserved ...
    + repBad.arming_bodies_dropped_undeclared_edge ...
    + repBad.arming_bodies_dropped_not_rebuilt ...
    + repBad.arming_bodies_dropped_epoch_lost);
end

function bodies = reIdentifiedFold(b)
%REIDENTIFIEDFOLD The production fold with the primary's base.id REPLACED.
%   A fold that does not preserve `base.id` deletes the source id from the batch
%   and dangles every inbound reference to it -- the 11,448-orphan dissolution
%   failure recorded in CLAUDE.md, arriving as a fold instead of a migrator.
primary = realFoldPrimary(b);
primary.base.id = did.ido.unique_id();
bodies = [ {primary}, realEpochExtentReferences(1) ];
end

function testAPrimaryThatDoesNotPreserveTheIdIsRefusedWHOLE(testCase)
% The refusal is per CALL, not per body: the extras are minted for a primary
% that is not going to be carried, so carrying them would leave two documents
% referenced by nothing.
[out, rep] = mintWithArming(oneMetadataBatch(), @(b) reIdentifiedFold(b));
verifyEqual(testCase, rep.arming_bodies_offered, 2);
verifyEqual(testCase, rep.arming_bodies_carried, 0);
verifyEqual(testCase, rep.arming_bodies_dropped_id_not_preserved, 2, ...
    'BOTH bodies are dropped, and counted -- not just the offending one');
verifyEqual(testCase, rep.metadata_ingested_folds_emitted, 0);
verifyEqual(testCase, rep.metadata_ingested_folds_withheld, 1);
verifyEqual(testCase, rep.metadata_refused_unsafe_output, 1);
verifyNumElements(testCase, ofClass(out, 'daqmetadatareader_epochdata_ingested'), 1, ...
    'the ORIGINAL passthrough stays in the batch; nothing is lost');
verifyEmpty(testCase, ofClass(out, refClass()), ...
    'and the extras minted for it do not land');
end

function testAMigratorThatDeclinesStillReportsItsBodies(testCase)
% The declined body was still OFFERED. Counting only what is carried would make
% the denominator move with the outcome, which is the defect Rule 5 names.
[~, rep] = mintWithArming(oneMetadataBatch(), @(b) b);
verifyEqual(testCase, rep.arming_bodies_offered, 1);
verifyEqual(testCase, rep.arming_bodies_carried, 0);
verifyEqual(testCase, rep.arming_bodies_dropped_declined, 1);
verifyEqual(testCase, rep.metadata_refused_migrator_declined, 1);
end

function testAnArmingTableWithNoRowForTheClassIsAnError(testCase)
% A caller that overrode the table meant to override it. Falling back to the
% production migrator would let a test that thinks it is driving 1 -> N pass
% while driving 1 -> 1 -- a green result from machinery that never ran.
out = runJ(oneMetadataBatch());
verifyError(testCase, @() did2.convert.epochMint(out, 'Validate', false, ...
        'TargetVersion', 'did_v2', 'ArmingMigrators', struct('something_else', @(b) b)), ...
    'did2:convert:epochMint:noArmingMigrator');
end

function testAnExtraThatDoesNotSurviveTakesTHEWHOLECALLWithIt(testCase)
% THE ORPHAN GUARD, and the reason the carry is atomic. The primary references
% the bodies minted beside it, so emitting it while a sibling quarantined would
% put `time_reference_1` (or here `relative_to`'s referent) outside the batch.
% #37 RequiredDependencies is ARMED, so a `relative_reference` with an empty
% `relative_to` quarantines -- which is exactly the sibling failure to drive.
%
% VALIDATION ON. Needs the assembled V_eta schema set on DID_SCHEMA_PATH, like
% testMintedEpochValidatesAgainstItsSchema; the rest of this block runs with it
% off because the machinery, not the schema, is what those assert.
did2.unittest.helpers.installSchemaPath(testCase, ...
    'skipping the atomic-carry validation test');
try
    % `relative_reference` until did-schema #88, which renamed it
    % `relative_time_reference` (the referent edge is `referent_id`).
    % on the time model's schema (did-schema #306) the extents are
    % time_reference: probing today's class there would filter every test
    did2.schema.cache.shared().getClass(refClass());
catch err
    assumeFail(testCase, ...
        ['DID_SCHEMA_PATH does not resolve ' refClass() ' (' ...
         err.message ').']);
end
out = runJ(oneMetadataBatch());
[out, rep] = did2.convert.epochMint(out, 'Validate', true, ...
    'TargetVersion', 'did_v2', ...
    'ArmingMigrators', armingTable(@(b) foldPlusUnreferencedExtent(b)));

verifyEqual(testCase, rep.arming_bodies_offered, 2);
verifyEqual(testCase, rep.arming_bodies_carried, 0, ...
    'the primary validated, and is STILL not carried -- they live or die together');
verifyEqual(testCase, rep.arming_bodies_dropped_not_rebuilt, 2);
verifyEqual(testCase, rep.metadata_ingested_folds_emitted, 0);
verifyEqual(testCase, rep.metadata_ingested_folds_withheld, 1, ...
    'withheld is read off the CARRY DECISION, not off whether the primary came back');
verifyGreaterThan(testCase, rep.mint_quarantined, 0, ...
    'the bad extra is quarantined loudly, on a 0-quarantine gate');
verifyNumElements(testCase, ofClass(out, 'daqmetadatareader_epochdata_ingested'), 1, ...
    'the ORIGINAL passthrough stays -- the untouched did_v1 carry');
verifyEmpty(testCase, ofClass(out, refClass()));
end

function bodies = foldPlusUnreferencedExtent(b)
%FOLDPLUSUNREFERENCEDEXTENT The fold, plus one reference with NO referent.
%   `referent_id` is mustBeNonEmpty (did-schema #88
%   schemas/V_eta/stable/relative_time_reference.json; `relative_to` on the
%   pre-#88 `relative_reference`), so with #37 armed this body cannot validate.
%   It is the invented-empty-edge pattern used deliberately, as the sibling
%   that must take the call down. Only the referent edge is blanked; any other
%   edge the real emitter wrote (the session edge) is kept.
primary = realFoldPrimary(b);
refs = realEpochExtentReferences(1);
bad = refs{1};
blanked = false;
for k = 1:numel(bad.depends_on)
    % on the time model's schema (did-schema #306) the epoch time's required
    % anchor is its frame (rule reading_one_epoch_frame: a seconds reading
    % has one epoch frame), so that edge is the one blanked there
    if any(strcmp(char(bad.depends_on(k).name), {'referent_id', 'relative_to', 'frame_id'}))
        if isfield(bad.depends_on, 'value'); bad.depends_on(k).value = ''; end
        if isfield(bad.depends_on, 'document_id'); bad.depends_on(k).document_id = ''; end
        blanked = true;
    end
end
assert(blanked, 'the real emitter wrote no referent edge to blank');
bodies = { primary, bad };
end

function testTheMintCarriesTheSchemaAuthoritysOwnCounters(testCase)
% did2.convert.epochIndex is the schema authority the `undeclared_edge` refusal
% reads, and it answers FALSE both for "this class does not declare the edge"
% and for "I could not look". Those are different problems with different
% owners, so its own counters ride out with the report and
% `arming_edge_declaration_unchecked` is readable against them.
[~, rep] = mintFrom(oneMetadataBatch());
verifyTrue(testCase, isfield(rep, 'epoch_index_report'));
verifyTrue(testCase, isfield(rep.epoch_index_report, 'schema_lookups_unavailable'));
verifyTrue(testCase, isfield(rep.epoch_index_report, 'schema_lookups_failed'));
verifyTrue(testCase, isfield(rep, 'arming_edge_declaration_unchecked'));
end

function testTheEdgeDeclarationCheckIsSkippedNotFAKEDWhenValidationIsOff(testCase)
% With validation off the edge-declaration check is SKIPPED and counted as
% skipped. UPDATED for #88: driven by the mechanism fixture, since the real
% migrator declines before any edge is examined.
[~, rep] = mintWithArming(oneMetadataBatch(), @(b) {realFoldPrimary(b)});
verifyEqual(testCase, rep.arming_edge_declaration_unchecked, 1, ...
    'the folded body carries epoch_id and was not checked');
verifyEqual(testCase, rep.arming_bodies_dropped_undeclared_edge, 0, ...
    'an unchecked body is not a refused body');
end

function t = parkedEpochJ(doc)
% #88: the epoch string parked on a `method` is its parameter entry named
% 'epochid' (text); '' when there is none.
t = '';
m = did2.document.blockOf(doc, 'method');
if ~isstruct(m) || ~isfield(m, 'parameters'); return; end
ps = m.parameters;
for k = 1:numel(ps)
    if iscell(ps); e = ps{k}; else; e = ps(k); end
    if isstruct(e) && isfield(e, 'variable') && isstruct(e.variable) ...
            && strcmp(char(e.variable.name), 'epochid')
        t = char(e.text); return;
    end
end
end

function id = rigDeviceOf(out, sysId)
% the device entity the acquisition_system SYSID names by `device_id` (the
% rig's device, +migrators_j/daqsystem.m); '' when none
id = '';
for k = 1:numel(out.migrated)
    if strcmp(char(did2.document.idOf(out.migrated{k})), sysId)
        id = depValueOf(out.migrated{k}, 'device_id');
        return;
    end
end
end
