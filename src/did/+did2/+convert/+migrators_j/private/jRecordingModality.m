function [entries, disposition] = jRecordingModality(elementType)
%JRECORDINGMODALITY The element/probe `type` -> modality map for the raw-recording
%   observation assembler (open item #30, SIGNED 2026-08-10 in
%   V_eta_recording_observation_plan.md).
%
%   [ENTRIES, DISPOSITION] = jRecordingModality(ELEMENTTYPE)
%
%   DISPOSITION is one of:
%     'recording'   ELEMENTTYPE names an instrument that MEASURES the specimen.
%                   ENTRIES is a 1xN struct array, one per modality the type
%                   records, with fields:
%                     class         the direction class, always 'observation'
%                     mixin         its value-kind mixin ('voltage') -- did-schema
%                                   #88: an observation listing that mixin
%                     variable      the subject_statement.variable label
%                     multichannel  true when the type is a MULTI-SITE instrument
%                                   (the body gets a channel axis; see below)
%     'stimulator'  ELEMENTTYPE names an instrument that ACTS ON the specimen.
%                   ENTRIES is empty. NO observation is emitted -- a stimulus
%                   delivery is a `manipulation` (T3 direction), and the
%                   stimulus model (#31/#43; a `manipulation` with value kind
%                   `item`, `timed_sequence` before did-schema c12d778) is the
%                   thing that gives these their `instrument_id` edge. Until it
%                   lands the loose `observes` relation is KEPT for them, so
%                   nothing is lost in the meantime.
%     'unresolved'  Guard A. ENTRIES is empty; the caller records a queryable
%                   `modality unresolved` `assertion` (value kind `term`) naming the type, and
%                   keeps `observes`. See jRecordingObservation for why Guard A
%                   cannot be built in its signed form today.
%
%   ---------------------------------------------------------------------
%   THE DENOMINATOR, AND WHERE EVERY ROW COMES FROM
%   ---------------------------------------------------------------------
%   The element `type` universe is enumerable, and NDI says so in its own schema:
%
%     git show origin/main:src/ndi/ndi_common/schema_documents/element_schema.json
%        { "name": "type", ... "documentation": "The type of the element.
%          Common probe types are in probetype2object.json" }
%
%   TWO ground-truth files, read from NDI-matlab origin/main (42c94e53b):
%
%     A. src/ndi/ndi_common/probe/probetype2object.json -- 24 REGISTERED probe
%        types. This is a CLOSED set at runtime: +ndi/+probe/+fun/probestruct2probe.m
%        does `if ~isKey(probeTypeMap, probestruct(i).type)` and THROWS
%        ('NDI:Probe:ProbeTypeNotFound'), so a probe object cannot be built for a
%        type outside it.
%     B. src/ndi/docs/NDI-matlab/under_construction/PROBE-TYPES.md -- the
%        standard-types table, which is where the per-type MODALITY is actually
%        stated ("specifies voltage recording", "two channels; first is Vm,
%        second is I", the _Imaging_ / _Stimulators_ groupings). It documents 4
%        types that are NOT registered in (A) -- 'sharp-I', 'display',
%        'stim-n-trode', 'n-LED' -- and spells (A)'s 'electrode-$' as
%        'electrode-SPEC'.
%
%   DENOMINATOR: 24 registered types (A), of which
%       15  -> 'recording'   (an observation is emitted)
%        3  -> 'stimulator'  (intraoral-cannula, optogenetic-fiber, stimulator)
%        6  -> 'unresolved'  (lick-spout, reward-well, ppg; and since 2026-11-26
%                             patch, sharp, event: see ONE READING below)
%   plus 4 documented-but-unregistered types from (B), all 'stimulator'
%   (display, stim-n-trode, n-LED) or already covered ('sharp-I').
%
%   AND ONE ROW FROM OUTSIDE BOTH FILES: 'spikes'. It is an ELEMENT type, not
%   a probe type, so neither (A) nor (B) can contain it and the 24 above is
%   unchanged by its arrival. It is here because it has its own signature --
%   TEAM-SIGN-OFF [spike train leaf] -- and because leaving it out is not
%   neutral: it is the type 21 of 20211116's 23 elements carry. Its per-row
%   evidence is at the `case 'spikes'` below rather than in the block above,
%   since the block above is about probes.
%
%   The three unresolved rows are unresolved for a stated reason, not by
%   omission:
%     lick-spout   ZERO occurrences in any .m file on origin/main outside
%     reward-well  probetype2object.json itself
%                    git grep -niE "lick-spout|reward-well" origin/main -- '*.m'
%                    (no output). Nothing states what the recorded channel
%                    measures -- a lick detector may be digital events, an
%                    analog force trace or a conductance.
%     ppg          photoplethysmogram. Two occurrences only -- a getprobes()
%                  call (+setup/+conv/+marder/marderprobe2uberon.m:11) and a
%                  comment (+gui/+app/pyraview.m:90). The recorded quantity
%                  (optical absorbance vs. a derived pulse signal) is stated
%                  nowhere.
%   Guessing a dimensioned quantity for these is exactly the failure the
%   migrator-vocabulary audit exists to stop, so they take Guard A and surface
%   as a worklist instead.
%
%   ONE READING (code audit batch 1 (C13), Jess Haley, 2026-11-26, under [one
%   correct reading], did-schema did_v2_go_forward_class_audit.md): three more
%   types are 'unresolved', so a row of one is carried instead of guessed
%   (resolveEpochProbemap keeps its epoch's v1 document):
%     'patch', 'sharp'  PROBE-TYPES.md documents two channels (voltage and
%                       current), and both were written; but a recording holds
%                       one quantity per channel, and which channel of the row
%                       is which is not in the type.
%     'event'           was a stimulator; a lick or TTL "event" line records
%                       an event, it does not act on the specimen.
%   The exact types ('patch-Vm', 'patch-I', 'sharp-Vm', 'sharp-I', ...) keep
%   their decided rows.
%
%   ---------------------------------------------------------------------
%   PER-ROW EVIDENCE (all from NDI origin/main)
%   ---------------------------------------------------------------------
%   ELECTRODES -- PROBE-TYPES.md, _Electrodes_ block, quoted verbatim:
%     'n-trode'         "A bundle of N extracellular electrodes that sample
%                        overlapping electric fields; the number of channels is
%                        calculated from the number of channels specified in the
%                        device string"                    -> voltage, MULTI-SITE
%     'electrode-SPEC'  "An electrode of a specification that is contained in a
%                        reference SPEC"                   -> voltage, MULTI-SITE
%                       registered as the literal 'electrode-$';
%                       +ndi/+database/+metadata_app/+fun/loadProbes.m:46 matches
%                       real data with `regexp(probes{i}.type, 'electrode-\d')`
%                       and classes it 'Electrode'; +ndi/+daq/daqsystemstring.m:13
%                       shows the underscored form in an epochprobemap
%                       ("a 4-channel extracellular recording ...
%                        type: 'extracellular_electrode-4'"), which is why the
%                       match here is a suffix-anchored prefix rule rather than
%                       an exact key.
%     'patch'           "two channels; first is Vm, second is I"
%                                    -> unresolved since 2026-11-26 (ONE READING)
%     'patch-Vm'        "single channel, specifies voltage recording" -> voltage
%     'patch-I'         "single channel, specifies current recording" -> current
%     'patch-attached'  "single channel, specifies voltage recording" -> voltage
%     'sharp'           "two channels; first is voltage, second is current"
%                                    -> unresolved since 2026-11-26 (ONE READING)
%     'sharp-Vm'        "single channel, specifies voltage recording" -> voltage
%     'sharp-I'         "single channel, specifies current recording" -> current
%     'sharp-Im'        the SHIPPED spelling of the same thing: it is the key in
%                       probetype2object.json and the value
%                       +setup/+conv/+marder/abf2probetable.m:54 writes. Both
%                       spellings are mapped; neither is guessed.
%
%   IMAGING -- PROBE-TYPES.md _Imaging_ block; all four are registered to
%   `ndi.probe.image` in probetype2object.json:
%     'wide-field-imaging', 'two-photon-imaging', 'one-photon-imaging',
%     'brightfield-imaging'                                -> image
%
%   NAMED-QUANTITY INSTRUMENTS. These four are registered to
%   ndi.probe.timeseries.mfdaq (i.e. sampled analog recordings -- +gui/+app/
%   pyraview.m:88-92 lists them as "multifunction-DAQ timeseries probe(s)
%   (n-trode, patch, sharp, ecg, eeg, ppg, accelerometer, etc.)"), and the type
%   string names the measured quantity outright:
%     'ecg'            electrocardiogram -> voltage.
%                      +setup/+conv/+gluckman/channelname2probename.m:26 sets
%                      probetype='ecg' from the recorded CHANNEL name.
%     'eeg'            electroencephalogram -> voltage.
%                      channelname2probename.m:23 (the default for a gluckman
%                      recording channel).
%     'accelerometer'  -> acceleration.
%                      +setup/+conv/+gluckman/channelnames2daqsystemstrings.m:57.
%     'thermometer'    -> temperature.
%                      +setup/+conv/+marder/abf2probetable.m:55-57 assigns it when
%                      the channel name contains 'temp';
%                      +setup/+conv/+marder/preptemptable.m:18 reads temperatures
%                      back off `S.getprobes('type','thermometer')`.
%   Recorded honestly: for these four the modality comes from what the
%   instrument's NAME means, corroborated by the writer that assigns it -- NDI
%   nowhere states a unit or quantity per probe type. That is a weaker warrant
%   than the PROBE-TYPES.md rows above, and it is the reason `datum.unit` is left
%   EMPTY on the body (see jRecordingObservation).
%
%   STIMULATORS -- probetype2object.json maps these to
%   `ndi.probe.timeseries.stimulator`, and pyraview.m:90-92 says of the mfdaq
%   filter "Stimulator and image probes are siblings of mfdaq under
%   ndi.probe.timeseries and are excluded by the isa() test":
%     'stimulator', 'event', 'intraoral-cannula', 'optogenetic-fiber'
%   ('event' unresolved since 2026-11-26, ONE READING above)
%   plus PROBE-TYPES.md's _Stimulators_ block, which is registered nowhere:
%     'display', 'stim-n-trode', 'n-LED'
%
%   ---------------------------------------------------------------------
%   WHAT THIS MAP DELIBERATELY DOES NOT DO
%   ---------------------------------------------------------------------
%   It does not carry the CHANNEL COUNT, because the element document does not
%   have it and never did. PROBE-TYPES.md says so for 'n-trode' in the row quoted
%   above ("calculated from the number of channels specified in the device
%   string" -- the device string lives in the epochprobemap, not in the element
%   document), and +ndi/+fun/+probe/channelCount.m gets it the same way, via
%   `probe.getchanneldevinfo(epoch)`. So `multichannel` says only THAT there is a
%   channel dimension, never how long it is. Writing a count we do not have would
%   be the spikewaves bug (a body declaring zero spikes of zero samples each).
%
%   Shared helper for the Brainstorm-J (+migrators_j) split migrators.

% NOTE: no `arguments` size specifiers on the char inputs. An absent `type` is
% the empty char '' (0x0), which does not satisfy a `(1,:) char` declaration --
% and an element with no type is a real, reachable case (+setup/+conv/+gluckman/
% channelname2probename.m:29-35 returns probetype = '' for counter/status/ACC
% channels). Validation is done by hand below instead.
if nargin < 1 || isempty(elementType); elementType = ''; end
elementType = char(elementType);

entries = emptyEntries();
disposition = 'unresolved';

key = lower(strtrim(elementType));
if isempty(key)
    return;   % no type at all -> Guard A, with the caller's best-known label
end

% ---- stimulators: the OTHER direction (T3). No observation, ever. -----------
% ('event' left this list on 2026-11-26: ONE READING in the header)
if any(strcmp(key, {'stimulator', 'intraoral-cannula', ...
        'optogenetic-fiber', 'display', 'stim-n-trode', 'n-led'}))
    disposition = 'stimulator';
    return;
end

% ---- the multi-site electrode families -------------------------------------
% 'electrode-$' is registered as a literal but real types carry a spec/count
% suffix ('electrode-4'), and epochprobemaps carry an underscored prefix
% ('extracellular_electrode-4'). Anchor on the '...electrode-' stem so both
% reach the same row; 'stim-n-trode' cannot match (it has no 'electrode-').
if strcmp(key, 'n-trode') || ~isempty(regexp(key, '^([a-z0-9_]*_)?electrode-', 'once'))
    entries = mk('voltage', 'voltage', true);
    disposition = 'recording';
    return;
end

switch key
    % --- pipettes: single-channel, modality stated by the type suffix -------
    case {'patch-vm', 'patch-attached', 'sharp-vm'}
        entries = mk('voltage', 'voltage', false);
    case {'patch-i', 'sharp-i', 'sharp-im'}
        entries = mk('current', 'current', false);

    % --- pipettes: TWO channels of TWO DIFFERENT quantities ----------------
    % PROBE-TYPES.md: patch = "two channels; first is Vm, second is I";
    % sharp = "two channels; first is voltage, second is current". Both
    % quantities were written for every such row until 2026-11-26; a bare
    % `patch` / `sharp` is now Guard A (ONE READING in the header): it falls to
    % `otherwise` below.

    % --- imaging ------------------------------------------------------------
    case {'wide-field-imaging', 'two-photon-imaging', ...
          'one-photon-imaging', 'brightfield-imaging'}
        % did-schema #88 retired the `image` value kind and its observation
        % (#73 review item 51, decided 2026-09-25): "a raster goes by what its
        % pixels measure ... camera frames are an intensity_observation" (quoted  (pre-#88)
        % as decided; built as an `observation` with the `intensity` mixin).
        % [imaging intensity is the registered term] (Decided by Jess Haley,
        % 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md):
        % the variable is NCIT:C221750 "Imaging Signal Intensity", no longer
        % the bare name "intensity" (the value kind stays `intensity`);
        % resolveEpochProbemap's localModality and recordingVariable write it
        entries = mk('intensity', 'Imaging Signal Intensity', false);

    % --- the one DERIVED type with a signed shape ---------------------------
    % TEAM-SIGN-OFF [spike train leaf], V_eta_ensemble_plan.md:218,
    % 2026-08-17: "a per-neuron spike train is a `time_observation` [...] with  (pre-#88)
    % `subject_statement.variable` = spike. The SPIKE TIMES ARE THE VALUE".
    %
    % `spikes` IS NOT A PROBE TYPE, so it is outside the 24-row denominator
    % this map's header enumerates, and that is why it sits in its own case
    % rather than being folded into a block above. It is an ELEMENT type, and
    % NDI writes it from four places on origin/main:
    %
    %   +ndi/+element/spikesForProbe.m:33  ndi.neuron(..., 'spikes', ...)
    %   +ndi/+app/spikesorter.m:275        '...' , reference, 'spikes', ...
    %   +ndi/+element/timeseries.m:233     etype = 'spikes'   (THE DEFAULT)
    %   +fun/+probe/+import/+kiasort/probe.m:351  and +kilosort/probe.m:578
    %
    % and reads it back the same way -- `ndi.query('element.type',
    % 'exact_string', 'spikes', '')` at +fun/+ensemble/load.m:125, and
    % `strcmpi(ndi_timeseries_obj.type, 'spikes')` at
    % +app/+stimulus/tuning_response.m:180.
    %
    % `multichannel` IS FALSE, and the reason is not "one electrode". A sorted
    % unit is one train no matter how many sites it was sorted from: 20211116's
    % neurons carry `number_of_channels: 32` on their `neuron_extracellular`
    % document and are still ONE spike train each. The channel axis belongs to
    % the waveform, which is a different document.
    case 'spikes'
        entries = mk('time', 'spike', false);

    % --- instruments whose name is the quantity ------------------------------
    case {'ecg', 'eeg'}
        entries = mk('voltage', 'voltage', false);
    case 'accelerometer'
        entries = mk('acceleration', 'acceleration', false);
    case 'thermometer'
        entries = mk('temperature', 'temperature', false);

    otherwise
        return;   % Guard A: 'lick-spout', 'reward-well', 'ppg', anything new
end
disposition = 'recording';
end

% ===================== small helpers =======================================

function e = emptyEntries()
e = struct('class', {}, 'mixin', {}, 'variable', {}, 'multichannel', {});
end

function e = mk(mixin, variable, multichannel)
e = struct('class', 'observation', 'mixin', mixin, 'variable', variable, ...
    'multichannel', logical(multichannel));
end
