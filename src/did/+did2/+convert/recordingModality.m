function [entries, disposition] = recordingModality(elementType)
%RECORDINGMODALITY The recording modality of a v1 probe type: what its recording observation is.
%
%   [ENTRIES, DISPOSITION] = did2.convert.recordingModality(ELEMENTTYPE)
%   returns, for a probe-map row (or a probe) of type ELEMENTTYPE, the
%   statement its per-epoch recording writes: ENTRIES is a struct array
%   (`class` the direction, 'observation'; `mixin` the value kind,
%   'voltage', 'current', 'time', 'intensity', 'acceleration' or
%   'temperature'; `variable` the modality variable's name, whose term is
%   did2.convert.recordingVariable(variable)), and DISPOSITION is
%   'recording' (ENTRIES has one entry), 'stimulator' (the row is a
%   stimulator's: a manipulation, no recording) or 'unresolved' (no decided
%   modality: the row writes nothing). Types are compared without case or
%   edge blanks.
%
%   This is the ONE table: did2.convert.resolveEpochProbemap's localModality
%   calls it, and NDI-matlab's v2 epoch writer (ndi.v2.writer.epochRows,
%   VH-Lab/NDI-matlab#1270, [ingest writes v2 directly]) reads it, so a
%   migrated epoch and a natively written one record the same observation.
%   Moved out of resolveEpochProbemap's private localModality, as
%   did2.convert.elementRecordingMode was. Its rows mirror
%   +migrators_j/private/jRecordingModality's, pinned by
%   testResolveEpochProbemap.m.
%
%   See also did2.convert.recordingVariable, did2.convert.elementRecordingMode,
%   did2.convert.resolveEpochProbemap.

if nargin < 1 || isempty(elementType); elementType = ''; end
key = lower(strtrim(char(elementType)));

entries = emptyEntries();
disposition = 'unresolved';
if isempty(key); return; end

% ONE READING (code audit batch 1 (C13), Jess Haley, 2026-11-26, under [one
% correct reading]; jRecordingModality's header): 'event' is no longer read as
% a stimulator, and a bare 'patch' / 'sharp' no longer as both voltage and
% current. All three are 'unresolved', so the row writes nothing and its
% epoch's v1 epochfiles_ingested is carried whole (rows_unresolved_modality).
if any(strcmp(key, {'stimulator', 'intraoral-cannula', ...
        'optogenetic-fiber', 'display', 'stim-n-trode', 'n-led'}))
    disposition = 'stimulator';
    return;
end

% multi-site electrode families: 'n-trode' and any '...electrode-' stem
if strcmp(key, 'n-trode') || ~isempty(regexp(key, '^([a-z0-9_]*_)?electrode-', 'once'))
    entries = mkEntry('voltage', 'voltage');
    disposition = 'recording';
    return;
end

% IMAGE IS DEFERRED, NOT UNRESOLVED. Imaging types ARE a recognised modality --
% jRecordingModality maps them to an intensity `observation` and the entry below records
% that mapping so the map still mirrors it -- but they cannot be emitted VALIDLY
% in increment 1. `image` is the one data_type whose `value` cell is
% mustBeNonEmpty, and a probemap row carries NO raster metadata, so every
% descriptor (dtype/axes/color_model) is genuinely unknown. A blank `value` cell
% is REFUSED by the #38 NonVacuousFields gate (armed by default: +did2/+schema/
% cache.m validateField -> did2:validation:vacuousField), and inventing a dtype
% to satisfy it is exactly the guess R6/#30 wrote their rule against. So imaging
% is COUNTED (rows_image_deferred) and left to the second pass, which reaches the
% raster metadata -- never emitted as a vacuous husk. This differs from
% jRecordingModality only in the DISPOSITION (the type->leaf mapping is identical);
% jRecordingObservation carries the same latent blank-cell shape, untested because
% its own tests validate with Validate=false.
%
% NO LONGER DEFERRED, 2026-10-21 (the paragraph above is history): #88 maps a
% camera frame to an observation of `intensity` (jRecordingModality, row for row), and
% with the frames in the epoch's file bodies (`data_body` true) no value cell is
% needed, so there is nothing to leave blank.
if any(strcmp(key, {'wide-field-imaging', 'two-photon-imaging', ...
        'one-photon-imaging', 'brightfield-imaging'}))
    % [imaging intensity is the registered term] (Jess Haley,
    % 2026-11-30, did-schema docs/plans/did_v2_go_forward_class_audit.md): the
    % variable is NCIT:C221750 "Imaging Signal Intensity" (recordingVariable),
    % no longer the bare name "intensity"; the value kind stays `intensity`
    entries = mkEntry('intensity', 'Imaging Signal Intensity');
    disposition = 'recording';
    return;
end

switch key
    case {'patch-vm', 'patch-attached', 'sharp-vm'}
        entries = mkEntry('voltage', 'voltage');
    case {'patch-i', 'sharp-i', 'sharp-im'}
        entries = mkEntry('current', 'current');
    case 'spikes'
        entries = mkEntry('time', 'spike');
    case {'ecg', 'eeg'}
        entries = mkEntry('voltage', 'voltage');
    case 'accelerometer'
        entries = mkEntry('acceleration', 'acceleration');
    case 'thermometer'
        entries = mkEntry('temperature', 'temperature');
    otherwise
        return;   % 'lick-spout', 'reward-well', 'ppg', 'patch', 'sharp', 'event', anything new -> unresolved
end
disposition = 'recording';
end

function e = emptyEntries()
e = struct('class', {}, 'mixin', {}, 'variable', {});
end

function e = mkEntry(mixin, variable)
% did-schema #88: an `observation` (the direction) listing ONE value-kind mixin
e = struct('class', 'observation', 'mixin', mixin, 'variable', variable);
end
