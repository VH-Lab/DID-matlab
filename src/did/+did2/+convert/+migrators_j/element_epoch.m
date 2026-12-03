function v2Body = element_epoch(preBody)
%ELEMENT_EPOCH Hand a v1 element_epoch on, exactly as v1 wrote it, to the batch
%   passes that dissolve it.
%
%   HANDED ON AS v1, SINCE [retired classes leave V2] (Decided by Jess Haley,
%   2026-10-25, step (1), did-schema did_v2_go_forward_class_audit.md: "the
%   generic migration stops writing retired classes as V2 documents (at the
%   locked DID head the generated targets show `element_epoch` ->
%   `acquisition_epoch`, ...): each is carried as v1 until it has a V2 home
%   ([generic stage is lossless])"). This migrator renamed the document to the
%   retired V2 class `acquisition_epoch` (its clocks as {name, t0, t1}
%   records) for the batch passes to read. It now checks the document as
%   before -- a depends_on entry with a `version` or another field carries it
%   (carry-100); a clock list or t0_t1 that cannot be read carries it
%   (carry-038, carry-009, did2.convert.v1read.elementEpochClocks) -- and
%   returns it unchanged; did2.convert.v1_to_v2 lists the class in
%   HAND_ON_CLASSES, so it is stamped did_v1 and never validated against v2.
%   Its V2 home is the dissolution below, built by the batch passes, which
%   read the v1 document's clocks through did2.convert.elementEpochClockRecords
%   (the same reader this migrator used); a source they do not dissolve is
%   still this v1 document at the end of the batch and is stored as its v1
%   source ([handed-on classes carried at the end], Jess Haley, 2026-11-02).
%   A pass-1 CARRIED element_epoch (result.source_outputs `carried`) is not
%   read by those passes, as before (it was never renamed).
%
%   THE TEXT BELOW IS KEPT AS IT WAS WRITTEN; where it says this migrator
%   renames to acquisition_epoch, read "the batch passes read it as".
%
%   PASS-1 CARRIER ONLY, SINCE 2026-10-22. Decided by Jess Haley, 2026-10-22
%   [epoch dissolution before merge] (F1): the signed dissolution is BUILT, in
%   the batch pass did2.convert.resolveEpochProbemap (it needs the `epoch`
%   entity did2.convert.epochMint mints, which no single-document migrator
%   can see). This migrator still renames element_epoch -> acquisition_epoch so
%   the document waits in the batch with its clocks and its .vhsb; that pass
%   then replaces it with ONE observation of the element per epoch (this
%   document's id), its own relative_time_reference onto the epoch (t0_t1 +
%   epoch_clock) and the .vhsb as its data body, keyed on the element `type`.
%   An acquisition_epoch survives only where that pass refuses (a type with no
%   decided row, no epoch, no file, several clocks), counted there. The
%   history below is kept as it was written.
%
%   MECHANICS (unchanged). `element` is retired in V_eta (subjects replaced
%   elements), so the class and its property block are renamed to
%   `acquisition_epoch`. The clock-block transform (v1 epoch_clock/t0_t1 -> the
%   clocks array-of-records) is identical to the base migrator, so this reuses it
%   and then renames. The acquisition_epoch superclass chain (base + epochid)
%   is written here from the V_eta schema (did2.build.superclasses).
%
%   ---------------------------------------------------------------------------
%   CORRECTION -- THIS CLASS IS NOT "THE EPOCH", AND THIS HEADER SAID IT WAS
%   ---------------------------------------------------------------------------
%   The paragraph above used to end *"it is an epoch of a data ACQUISITION"*.
%   That is false, and it is the exact error V_eta_epoch_plan.md's same-day
%   revision exists to correct: `element_epoch` is ONE ELEMENT'S SLICE of an
%   epoch, not the epoch. From the writer, +ndi/element.m:367-378:
%
%       epochdoc = E.newdocument('element_epoch', ...
%           'element_epoch.epoch_clock', epochclockstr, ...
%           'element_epoch.t0_t1', t0_t1_input, ...
%           'epochid.epochid', epochid);
%       epochdoc = epochdoc.set_dependency_value('element_id', elementdoc.id());
%
%   One document per ELEMENT per EPOCH -- its own clock, its own extent, its own
%   `.vhsb` payload -- and MANY share one `epochid.epochid`. Measured on corpus
%   B: 1,239 element_epoch documents over 149 distinct epoch-id strings (12,917
%   documents read, 0 unreadable). The name `acquisition_epoch` reads as "the
%   epoch itself" and that reading, propagated from this header, is what produced
%   a decision about the wrong object.
%
%   The real epoch is a NEW entity, `epoch`, MINTED one per (session, epoch id) --
%   a whole-corpus grouping, so the NDI second pass, not here. Nothing in this
%   migrator may be read as already representing it.
%
%   ---------------------------------------------------------------------------
%   WHY THE DISSOLUTION IS NOT BUILT (#60 migrator half, deferred)
%   ---------------------------------------------------------------------------
%   HISTORICAL-BUILD-CLAIM -- the two `UNSIGNED` labels in the table below are
%   REPRODUCED AS HISTORY, not asserted. Both were true when written and both
%   are false now; the correction, with the signature lines that establish it,
%   follows the table. Marked so `DID-schema tools/check_build_claims.py` reads
%   them as a quote rather than a live claim.
%
%   Under the signed model this class dissolves into pieces that do not exist yet:
%
%       t0_t1 / epoch_clock     -> relative_reference documents  (time model)
%       epoch_binary_data.vhsb  -> sampled_body                  (2.D data_body,
%                                                                 #45, UNSIGNED)
%   HISTORICAL-BUILD-CLAIM  (the label above; #45 was signed 2026-08-14)
%       element_id              -> the observation's subject/instrument per T7
%                                  (raw-recording model, #30, UNSIGNED)
%   HISTORICAL-BUILD-CLAIM  (the label above; #30 signed 2026-08-10 and -13)
%       + an epoch_id edge      -> the minted `epoch`            (second pass)
%
%   TWO OF THOSE THREE "UNSIGNED" LABELS ARE STALE AS OF 2026-08-15, AND THEY
%   ARE THE STATED REASON THIS DISSOLUTION IS NOT BUILT -- so the paragraph
%   below is reasoning from blockers that no longer exist. Corrected here rather
%   than acted on: whether the dissolution now proceeds is a build decision and
%   is the team's, not this comment's. Positive evidence, from the plans' own
%   signature lines:
%
%     $ grep -oh "^TEAM-SIGN-OFF \[[a-z_ ]*\]: [a-z@.]* / [0-9-]*" \
%           V_eta_data_body_model_plan.md V_eta_recording_observation_plan.md
%     TEAM-SIGN-OFF [data_body]:                 jess@... / 2026-08-14
%     TEAM-SIGN-OFF [raw recording observation]: jess@... / 2026-08-10
%     TEAM-SIGN-OFF [raw recording observation]: jess@... / 2026-08-13
%
%   So #45 is SIGNED (the axis entry is built -- `private/jAxis.m`, and
%   `sampled_body.axes` carries all ten signed sub-fields), and #30 is SIGNED
%   AND BUILT (`private/jRecordingObservation.m`, called from `element.m:118`).
%   `daqreader_image_epochdata_ingested.m` already carries the #30 half of this
%   correction in its own header ("3'. #30 IS BUILT, and the sentence above is
%   now false as written"); this file and `daqreader_epochdata_ingested.m` never
%   got the news. THE FOURTH TARGET IS UNCHANGED AND IS REAL: the `epoch_id`
%   edge still needs the second pass.
%
%   [historical, and it is why the class survives today]
%   Three of those four targets are unsigned or unbuilt, so dissolving now would
%   strand the payload rather than move it. `acquisition_epoch` therefore SURVIVES
%   as the carrier and this migrator keeps renaming into it. Two consequences the
%   next person should not re-derive:
%
%     * `ensemble.element_epoch_id` points at THIS document (the payload-bearing
%       per-element record), NOT at the new `epoch` entity -- confirmed as the
%       only holder of that edge (+ndi/+element/ensemble.m:273 writes it,
%       +ndi/+fun/+ensemble/allElement.m:98 reads it, and its cleanup calls the
%       referent "the element_epoch doc and its binary"). When this dissolves the
%       edge retargets to whatever absorbs the payload.
%     * `oneepoch` inherits its whole shape from `element_epoch` and is handled by
%       its own migrator, which carries it whole as v1 (carry-126 on
%       device-local time; on a global clock with its output element, citing
%       the element's carry, [global-clock oneepoch carried with its element],
%       Jess Haley, 2026-10-30).
%
%   ALSO STILL TRUE, and repairs rather than decisions:
%   `acquisition_epoch.axes` / `.channels` / `.storage` appear in NO NDI template
%   -- `element_epoch` declares `{epoch_clock, t0_t1}` and a `.vhsb` file and
%   nothing else -- and `acquisition_epoch` declares `files: []` while the real
%   documents carry the payload (corpus B: every element_epoch body has
%   `files.file_list = {'epoch_binary_data.vhsb'}` with an ndicloud location).
%
%   THE FILE HALF IS NOW FIXED -- corrected 2026-08-11. `acquisition_epoch`
%   declares `epoch_binary_data.vhsb`, landed in `3a542b8` ("#60 epoch family:
%   the two pieces that were not blocked"):
%
%       $ python3 -c "...load('schemas/V_eta/stable/acquisition_epoch.json')"
%         file: [{'name': 'epoch_binary_data.vhsb', ...}]
%
%   Only the `axes` / `channels` / `storage` half still rides with #45/#30.
%   The heading "ALSO STILL TRUE" is what let this survive: it asserts currency
%   for the whole block, so a repair to one clause leaves the other clause
%   vouching for it. Same shape as resolveSessionAnchors' header claiming it was
%   unwired after it was wired -- the harmless direction, which is exactly why
%   nobody catches it.
%
%   Routed from did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%
%   READS RAW v1 (did2.convert.rawV1Classes; Decided by Jess Haley, 2026-10-26
%   [migrators read raw v1]): v1_to_v2 hands this migrator the document exactly
%   as v1 wrote it (NDI element_epoch.json + epochid.json + base.json at the
%   locked NDI-matlab `main`, 3cb19a8, as ndi.element/addepoch writes it),
%   identity through jRawBody; a carry is the untouched v1 source. Every v1
%   field and where it goes in this pass-1 carrier; did2.convert.roundtrip.
%   element_epoch rebuilds the v1 document and testRawV1RoundTripElementEpoch
%   compares the two:
%
%     base.*                    -> kept (v1_to_v2 renames datestamp and makes
%                                  session_id the edge on the way out)
%     depends_on element_id     -> kept, as {name, document_id} -- the shape
%                                  universalRenames gave it, which the batch
%                                  passes read. An entry with a `version` or a
%                                  second, different id is carried, as the
%                                  renamed path carried it; carry-100, [rename clashes are malformed]
%     element_epoch.epoch_clock, t0_t1 -> acquisition_epoch.clocks, one
%                                  {name, t0, t1} per clock
%                                  (did2.convert.v1read.elementEpochClocks)
%     epochid.epochid, files.file_list -> kept
%
%   The batch passes then dissolve this carrier (epochMint,
%   resolveEpochProbemap: [epoch dissolution before merge], [device clocks on
%   one epoch], [untied epochs keep the session anchor]); a carried element
%   carries its epochs too ([dependents of a carried document carry], v1_to_v2).

arguments
    preBody (1,1) struct
end

body = jRawBody(preBody, 'element_epoch');
[~, collision] = renamedDependsOn(body);
if ~isempty(collision)
    % carry-register: carry-100 (a rename-era clash: [rename clashes are malformed])
    did2.convert.reportNote('carried_as_v1', 'element_epoch', char(did2.document.idOf(body)), ...
        ['[carry-100] malformed: outside the NDI template, unplaced: ' strjoin(collision, ', ')]);
    v2Body = {preBody};
    return;
end
if isCarried(body)
    v2Body = {preBody};   % carried: the untouched v1 source
    return;
end
% handed on unchanged: v1_to_v2 stamps it did_v1 (HAND_ON_CLASSES)
v2Body = preBody;
end

function tf = isCarried(preBody)
% True when the clocks cannot be read: did2.convert.v1read.elementEpochClocks
% then returns the body unchanged and leaves a `carried_as_v1` note (carry-038,
% carry-009; [small unread settings] (4), Jess Haley, 2026-10-26)
tf = isequaln(did2.convert.v1read.elementEpochClocks(preBody), preBody);
end

function [deps, collision] = renamedDependsOn(body)
%RENAMEDDEPENDSON depends_on as {name, document_id}, the shape the
%   universalRenames pass wrote and the batch passes read, from the raw v1
%   entries (did2.convert.v1read.readDependsOn). COLLISION lists what that pass
%   would have discarded: an entry's `version`, or a second id that differs.
deps = struct('name', {}, 'document_id', {});
collision = {};
if ~isfield(body, 'depends_on') || isempty(body.depends_on)
    if isfield(body, 'depends_on')
        deps = body.depends_on;   % an empty list stays as written, as the pass left it
    end
    return;
end
raw = did2.convert.v1read.readDependsOn(body);
for k = 1:numel(raw)
    deps(end+1) = struct('name', raw(k).name, 'document_id', raw(k).document_id); %#ok<AGROW>
    if ~isempty(raw(k).version)
        collision{end+1} = sprintf('depends_on(%s).version', raw(k).name); %#ok<AGROW>
    end
    others = fieldnames(raw(k).other);
    for j = 1:numel(others)
        collision{end+1} = sprintf('depends_on(%s).%s', raw(k).name, others{j}); %#ok<AGROW>
    end
end
end
