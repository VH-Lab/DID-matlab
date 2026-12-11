function bodies = vmspikefilteringparameters(preBody)
%VMSPIKEFILTERINGPARAMETERS Brainstorm-J migrator: did_v1
%   vmspikefilteringparameters -> ONE `method` document (`method_parameters`
%   before did-schema #88) (+ the
%   `software` entity its v1 `app` block names) -- GUARDED, because this class
%   mixes OUTPUT DATA into a configuration document.
%
%   Routed from did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%
%   Until now this class had NO migrator at all -- it reached validation in its
%   did_v1 shape (see the "NOT MIGRATED AT ALL, deliberately" note this change
%   removes from Contents.m). It now folds like its three siblings.
%
%   GROUND TRUTH, read from NDI origin/main:
%
%     git show origin/main:src/ndi/ndi_common/database_documents/apps/\
%         vhlab_voltage2firingrate/vmspikefilteringparameters.json
%        superclasses: base, epochid, app
%        depends_on:   element_id
%        sampling_rate 0   new_sampling_rate 0   threshold "0.030"
%        spiketimes ""     filter_algorithm "0"
%        filter_algorithm_parameters [ { filter_algorithm_parameter_name,
%                                        filter_algorithm_parameter_value } ]
%        rm60Hz 1          refract 0.0025
%
%   NOTE `rm60Hz`: did2.convert.universalRenames snake_cases block field names,
%   so on the renamed path this migrator sees `rm60_hz`; on the raw read (below)
%   it sees `rm60Hz`. Both spellings are read; the bag writes `rm60_hz`.
%
%   THERE IS NO WRITER. Checked by bare class name across the whole repository,
%   not by one call idiom (the mistake that nearly lost `valid_interval`):
%
%     git grep -l -i "vmspikefilteringparameters" origin/main
%        .../database_documents/apps/vhlab_voltage2firingrate/binnedspikeratevm.json
%        .../database_documents/apps/vhlab_voltage2firingrate/vmspikefilteringparameters.json
%        .../resources/ndiDocumentAttributes.json
%        .../schema_documents/apps/vhlab_voltage2firingrate/vmspikefilteringparameters_schema.json
%     git grep -c -i "vmspikefilteringparameters" origin/main -- '*.m'
%        (no output -- 0 files)
%
%   That is the same missing `vhlab_voltage2firingrate` writer that keeps
%   binnedspikeratevm, vmneuralresponseresiduals and vmspikesummary as deferred
%   passthroughs. It constrains what may be asserted here, and it is why the
%   guard below exists.
%
%   ------------------------------------------------------------------
%   THE GUARD: `spiketimes` IS OUTPUT DATA AND HAS NO HOME HERE
%   ------------------------------------------------------------------
%   `spiketimes` is a list of detected event times sitting inside a
%   configuration document. It is NOT a parameter and must not be folded into
%   `method_parameters` -- the class is settings, and burying a result in the
%   settings bag would make it unfindable and would misrepresent it.
%
%   The plan's one-line disposition is "`spiketimes` leaves as an event-times
%   observation", but that is a sentence, not a model: no event-times leaf shape
%   is decided for this class, and with no writer the encoding (seconds? sample
%   indices? which clock?) is undocumented -- exactly the reason its three
%   sibling classes are deferred rather than migrated.
%
%   So: DEFERRED, WITH A GUARD RATHER THAN A DROP.
%     - `spiketimes` EMPTY (the template's own value, and any document that
%       stores settings only) -> fold to method_parameters.
%     - `spiketimes` NON-EMPTY -> pass the document through UNCHANGED, intact,
%       for the second pass. Nothing is lost and nothing is invented.
%   Passing through is the shape already used for fitcurve, openminds_stimulus
%   and probe_geometry. It is not a regression on today's behaviour either:
%   before this migrator existed EVERY document of this class went to the
%   tombstone unchanged.
%
%   ------------------------------------------------------------------
%   OPEN, MEASURED 2026-08-12: THE GUARD PATH LANDS ON A TOMBSTONE THAT
%   CANNOT ACCEPT THE DOCUMENT. NOT A REGRESSION -- AN INHERITED HOLE.
%   ------------------------------------------------------------------
%   The guard preserves the document; the tombstone it falls back to then
%   rejects it, TWICE, and neither rejection is visible from this file alone.
%   Sweep of the four spike-settings classes, template literal vs V_eta
%   declared type:
%
%     DENOMINATOR: 4 classes, 4 NDI origin/main templates read,
%                  44 template literal field(s) compared
%     DIVERGENCES: 2 -- both on this class, both only on the guard path
%       threshold    literal=string  declared=double
%       spiketimes   literal=string  declared=double  (mustBeScalar true)
%
%   1. `threshold`. NDI's TEMPLATE writes the string "0.030"; NDI's own
%      schema_documents pair declares it `"type": "number"`, and the V_eta
%      tombstone followed the schema. +did2/+schema/cache.m validateTypeShape
%      case {'double','matrix'} raises did2:validation:typeMismatch on
%      ~isnumeric, so the char "0.030" quarantines.
%   2. `spiketimes`. Declared double with mustBeScalar true, while the guard
%      fires PRECISELY when spiketimes is a non-empty ARRAY of event times, so
%      cache.m isScalarValue -> otherwise -> isscalar([...]) is false and
%      did2:validation:notScalar fires as well.
%
%   THE TEMPLATE AND NDI'S OWN SCHEMA DISAGREE AND THERE IS NO WRITER TO BREAK
%   THE TIE. The ground-truth rule settles template-vs-writer; it says nothing
%   about template-vs-schema_documents, and this class is the case with no
%   third voice (see the "THERE IS NO WRITER" denominator above). So the fix is
%   a TEAM CALL on the tombstone, not a migrator change: coercing the string
%   here would be the guess this whole repair track exists to remove, and
%   dropping either field would discard real content rather than a placeholder
%   (contrast testTemplateLiteralTypeTraps, where "the repair is to DROP the
%   placeholder, never to coerce it" applies because '' IS the placeholder).
%
%   WHY NO TEST GATES THIS: testMigratorsJMethodParams drives the guard through
%   runJ, which passes Validate=false, and its one validating test
%   (testMethodParametersValidatesAgainstItsSchema) drives vmspikeBody with
%   spiketimes '' -- the FOLD path. So the pair has never been validated
%   together. A test asserting the quarantine would assert the bug, which this
%   project inverts rather than adds; it is recorded here instead so the next
%   reader meets it before a corpus run does.
%
%   SIZE UNMEASURED: this container has no MATLAB and no corpus artifacts, so
%   how many real documents carry a non-empty `spiketimes` is unknown. Per the
%   standing rule the corpora are a SAMPLE, and absence from them would not
%   settle it either.
%
%   ------------------------------------------------------------------
%   FIELD DISPOSITION on the folding path -- nothing dropped
%   ------------------------------------------------------------------
%     refract        -> parameter `refractory period`.  UNIFIES with
%                       spike_extraction_parameters.refractory_time: two v1
%                       names for one concept, comparable for the first time
%                       under one variable. That unification is the stated
%                       point of the extraction.
%     threshold      -> parameter `absolute voltage threshold`. The verbatim
%                       string "0.030" is kept in value.source_value while
%                       value.value carries 0.030 as a number. It is a SEPARATE
%                       variable from spike_extraction_parameters' SD-multiple
%                       threshold, deliberately: a standard-deviation multiple
%                       and an absolute level are not the same quantity and must
%                       not be numerically comparable.
%     sampling_rate  -> other.sampling_rate. A sampling rate is dropped
%                       where it duplicates a data body's own time axis (the
%                       data body model; did-schema OPEN_WORK row #45, finished
%                       2026-11-06). This migrator emits a `method` document
%                       with no data body, so there is no time axis here for it
%                       to duplicate, and this document is the only place the
%                       number exists: it is kept.
%     new_sampling_rate -> parameter wikidata:Q137925352 "sampling period":
%                       the input's sample interval, not a resampling target
%                       ([vmspike keeps its input sample interval], Jess
%                       Haley, 2026-12-03; see THE TERMS below)
%     filter_algorithm, filter_algorithm_parameters, rm60Hz
%                    -> other.* (filter settings grouped under other.filter, as
%                       in jSpikeExtractionSettings, because the built
%                       method_parameters class carries no filter_id edge)
%     epochid.epochid-> other.epochid, parked by jMethodParameters until the
%                       epoch pass can mint the `epoch` document to point at.
%     element_id     -> subject_id (D2: element ids are preserved as subjects).
%     app.*          -> the `software` entity + software_id.
%
%   source_unit is '' on both entries. v1 records no unit for either field, and
%   with no writer there is no arithmetic to read one off -- unlike
%   spike_extraction_parameters, whose seconds are provable from
%   spikeextractor.m:140-143. The numbers are carried as written.
%
%   READS RAW v1 (did2.convert.rawV1Classes, 2026-10-30; Decided by Jess Haley,
%   2026-10-26 [migrators read raw v1], did-schema
%   V_eta_go_forward_class_audit.md): v1_to_v2 hands this migrator the document
%   exactly as v1 wrote it (apps/vhlab_voltage2firingrate/
%   vmspikefilteringparameters.json + base.json + epochid.json + app.json at
%   the locked NDI-matlab `main`, 441530d; no writer, see above). The raw block
%   spells `rm60Hz` as v1 does; the bag keeps the spelling the renamed path gave
%   it, `filter.rm60_hz`, so the switch changes no emitted parameter (a block
%   stating both spellings with different values is a collision
%   universalRenames would discard: carry-100). The `app` block is read in
%   either spelling (jSoftwareFromApp, jMethodParameters). The bag reads every
%   field of the block, so the block's own fields are all read; the other
%   blocks, base and edges are checked: what the renamed path would have
%   discarded is carried, carry-100, [rename clashes are malformed]; a block, base field or edge no
%   part of this fold reads, or an `app` field outside NDI's app.json (all
%   dropped without a word on the renamed path), carries the document whole as
%   v1 (private/jRawAccount, jRawCarry; [fields outside the template are
%   malformed], carry-100). A carry is the untouched v1 source.
%   did2.convert.roundtrip.vmspikefilteringparameters rebuilds the v1
%   document; testRawV1RoundTripVmSpikeFiltering compares the two.

arguments
    preBody (1,1) struct
end

blk = struct();
if isfield(preBody, 'vmspikefilteringparameters') ...
        && isstruct(preBody.vmspikefilteringparameters)
    blk = preBody.vmspikefilteringparameters;
end

% THE RAW READ (see READS RAW v1 above). The bag reads every field of the
% block; the other blocks, base and edges are checked.
src = preBody;
% [unknown v1 field carries the document] (Decided by Jess Haley, 2026-12-01,
% did-schema did_v2_go_forward_class_audit.md): the template's fields (and the
% renamed path's `rm60_hz`), not the block's own, so a field this migrator does
% not know is unplaced and the document is carried (carry-100)
% [writer spellings are read] (Decided by Jess Haley, 2026-12-11, the same
% document): the field spellings the class's one writer uses are read as well
% as the template's, because the writer wins over the template.
% VH-Lab/vhlab-v2fr-matlab Intracell/intracell_strf_binnedspikeratevm.m (and
% its `_new` and phys/ copies) writes `filter_algoritm` and `rm60hz` and no
% `sampling_rate`; WRITER_SPELLINGS (below) maps each to the template's field. Before,
% they were unplaced and every real document was carried as malformed.
writerSpellings = WRITER_SPELLINGS();
blockFields = [{'sampling_rate', 'new_sampling_rate', 'threshold', 'spiketimes', ...
    'filter_algorithm', 'filter_algorithm_parameters', 'rm60Hz', 'rm60_hz', 'refract'}, ...
    writerSpellings(:, 1)'];
[preBody, collision, unplaced] = jRawAccount(src, struct( ...
    'vmspikefilteringparameters', {blockFields(:)'}, ...
    'epochid', {{'epochid'}}, ...
    'app', {{'name', 'version', 'url', 'os', 'os_version', 'interpreter', 'interpreter_version'}}), ...
    {'^element_id$', '^subject_id$', '^epoch_id$'});
if isfield(blk, 'rm60Hz') && isfield(blk, 'rm60_hz') && ~isequaln(blk.rm60Hz, blk.rm60_hz)
    % both spellings listed above, so jRawAccount does not compare them
    collision{end+1} = 'vmspikefilteringparameters.rm60Hz';
end
% a writer spelling beside its template field with another value: which one
% the document means is not known
for w = 1:size(writerSpellings, 1)
    [ws, ts] = writerSpellings{w, :};
    for t = ts
        if isfield(blk, ws) && isfield(blk, t{1}) && ~isequaln(blk.(ws), blk.(t{1}))
            collision{end+1} = ['vmspikefilteringparameters.' ws]; %#ok<AGROW>
        end
    end
end
if jRawCarry('vmspikefilteringparameters', src, collision, unplaced, 'carry-100')
    bodies = {src};
    return;
end

% ---------------------------------------------------------------- THE GUARD
if hasPayload(blk, 'spiketimes')
    % [one folder, final classes only] (Jess Haley, 2026-10-29, did-schema
    % V_eta_go_forward_class_audit.md): a retire class's v2 file is deleted once no
    % v1 document passes through under it, so this document, left as v1 on purpose,
    % is carried whole as v1 with a note ([passthrough stays v1], Jess Haley,
    % 2026-10-24) instead of passing through silently. Register row carry-143 covers it.
    % carry-register: carry-143
    did2.convert.reportNote('carried_as_v1', 'vmspikefilteringparameters', jCarryId(preBody), ...
        '[carry-143] awaiting_home: vmspikefilteringparameters.spiketimes holds a result, which the method parameters do not keep ([passthrough stays v1])');
    bodies = {src};
    return;
end

entries = {};
% [writer spellings are read]: the writer's spelling is read as the template's
% field (an equal twin, checked above, restates it)
for w = 1:size(writerSpellings, 1)
    [ws, ts] = writerSpellings{w, :};
    if isfield(blk, ws)
        if ~any(isfield(blk, ts))
            blk.(ts{1}) = blk.(ws);
        end
        blk = rmfield(blk, ws);
    end
end
other = blk;

% `spiketimes` is provably empty on this path (the guard above), so removing it
% removes nothing. Kept out of the bag so an empty result field does not read
% as a stored result.
other = dropField(other, 'spiketimes');

% THE TERMS (Decided by Jess Haley, 2026-12-01, did-schema
% did_v2_go_forward_class_audit.md): `refract` is the EMPTY term "detection
% refractory period" and `threshold` the registered NCIT:C48228 "Threshold"
% ([spike extractor settings terms] F1, F6; 'refractory period' and 'absolute
% voltage threshold' before); the unset `sampling_rate` (always 0) is not
% written: the input's spacing is the recording's own axis spacing ([vmspike
% resampling target is one interval]). A non-zero `sampling_rate` stays a
% settings entry, as before.
% [vmspike never resamples] (Decided by Jess Haley, 2026-12-02, the same
% document; supersedes, for this writer, the resampling target of [vmspike
% resampling target is one interval]): "the vmspike writer sets newsi =
% t_raw(2)-t_raw(1), the recording's own interval, so vmnospikes' resampling
% branch never runs; the pipeline has no resampling step and no resampling
% parameter for this writer". [vmspike keeps its input sample interval]
% (Decided by Jess Haley, 2026-12-03, the same document): v1
% `new_sampling_rate` is kept as the input's sample interval, not a
% resampling target, under an existing term (T19): wikidata:Q137925352
% "sampling period" (alias "sampling interval", a subclass of time interval;
% no registry term held an interval, NCIT:C142234 Digital Sampling Rate is a
% rate, and OLS4 held none outside NMR). The value is written as v1 states
% it, so the round trip restates it exactly; no document is carried for it.
% (It was the staged EMPTY term for a resampling target, 2026-12-01 to
% 2026-12-02.)
% --- refractory period -------------------------------------------------------
v = numField(blk, 'refract');
if ~isempty(v)
    entries{end+1} = jParameterEntry('detection refractory period', v, '', ...
        rawText(blk, 'refract'));
    other = dropField(other, 'refract');
end

% --- absolute threshold ------------------------------------------------------
t = numField(blk, 'threshold');
if ~isempty(t)
    entries{end+1} = jParameterEntry('Threshold', t, '', ...
        rawText(blk, 'threshold'));
    other = dropField(other, 'threshold');
end

% --- the input sample interval ([vmspike keeps its input sample interval]) ----
r = numField(blk, 'new_sampling_rate');
if ~isempty(r)
    args = {'Value', r};
    srcText = rawText(blk, 'new_sampling_rate');
    if ~isempty(srcText); args = [args, {'SourceValue', srcText}]; end
    entries{end+1} = did2.build.parameter(SAMPLING_PERIOD(), args{:});
    other = dropField(other, 'new_sampling_rate');
end
sr = numField(blk, 'sampling_rate');
if ~isempty(sr) && sr == 0
    other = dropField(other, 'sampling_rate');
end

% --- group the filter settings so the frequency_filter build can find them ---
% the raw block spells v1's `rm60Hz`; the bag keeps the renamed path's
% `rm60_hz` (an equal twin restates it)
if isfield(other, 'rm60Hz')
    if ~isfield(other, 'rm60_hz')
        other.rm60_hz = other.rm60Hz;
    end
    other = rmfield(other, 'rm60Hz');
end
other = groupFields(other, 'filter', {'filter_algorithm', ...
    'filter_algorithm_parameters', 'rm60_hz'});
% [vmspike resampling target is one interval] and [multi-step methods are
% pipelines] (Decided by Jess Haley, 2026-12-01), [vmspike 60 Hz removal is a
% Savitzky-Golay step] and [vmspike never resamples] (Decided by Jess Haley,
% 2026-12-02; did-schema did_v2_go_forward_class_audit.md): the median filter
% and the 60 Hz Savitzky-Golay step are filter methods, the steps after this
% document's own settings (threshold, refractory period) in one pipeline
% (jVmspikeFilterSteps, jMethodSteps); there is no resampling step; with
% neither filter, the settings are one method, as before.
[filterSteps, other, filterUnplaced] = jVmspikeFilterSteps(other);

[~, nameUnplaced] = jMethodSteps(preBody, {}, {}, filterSteps);
filterUnplaced = [filterUnplaced, nameUnplaced];
if ~isempty(filterUnplaced) && ~jNamesRunEnvironment(preBody)
    % carry-register: carry-186
    did2.convert.reportNote('carried_as_v1', 'vmspikefilteringparameters', char(src.base.id), ...
        ['[carry-186] needs_mapping: ' strjoin(filterUnplaced, '; ')]);
    bodies = {src};
    return;
end
bodies = jMethodParameters(preBody, entries, other);
[bodies, stepsUnplaced] = jMethodSteps(preBody, bodies, {}, filterSteps);
unplacedSteps = stepsUnplaced;
if ~isempty(unplacedSteps) && isstruct(bodies{1}) && ~isempty(did2.document.blockOf(bodies{1}, 'method'))
    % carry-register: carry-186
    did2.convert.reportNote('carried_as_v1', 'vmspikefilteringparameters', char(src.base.id), ...
        ['[carry-186] needs_mapping: ' strjoin(unplacedSteps, '; ')]);
    bodies = {src};
    return;
end
if isscalar(bodies) && isequaln(bodies{1}, preBody)
    bodies = {src};   % a carry is the untouched v1 source
end
end

% ===================== helpers =============================================

function s = WRITER_SPELLINGS()
% {writer spelling, {the template field(s) it means}} ([writer spellings are
% read], Jess Haley, 2026-12-11): VH-Lab/vhlab-v2fr-matlab
% Intracell/intracell_strf_binnedspikeratevm.m writes
%   struct('new_sampling_rate', .., 'threshold', .., 'filter_algoritm', 'medfilt1',
%          'filter_algorithm_parameters', .., 'refract', .., 'rm60hz', ..)
% `rm60hz` is the template's `rm60Hz` (the renamed path's `rm60_hz`).
s = { ...
    'filter_algoritm', {'filter_algorithm'}; ...
    'rm60hz',          {'rm60_hz', 'rm60Hz'}};
end

% Local copies, deliberately: private/jSpikeExtractionSettings.m holds its own
% versions as local functions (invisible outside that file), and the codebase's
% convention is that a self-contained migrator keeps its own rather than growing
% the shared private/ surface for four one-liners.

function tf = hasPayload(blk, name)
%HASPAYLOAD Does the field carry actual data (not '' and not [])?
tf = false;
if ~isstruct(blk) || ~isfield(blk, name)
    return;
end
x = blk.(name);
if ischar(x)
    tf = ~isempty(strtrim(x));
elseif isstring(x)
    tf = any(strlength(strtrim(x)) > 0);
else
    tf = ~isempty(x);
end
end

function v = numField(blk, name)
%NUMFIELD Scalar double from a numeric OR numeric-string field ([] if absent).
%   The string branch is load-bearing here: v1 writes `threshold` as the STRING
%   "0.030" while its own schema_documents pair declares it a number.
v = [];
if ~isstruct(blk) || ~isfield(blk, name)
    return;
end
x = blk.(name);
if isnumeric(x) && isscalar(x) && ~isnan(x)
    v = double(x);
elseif (ischar(x) && ~isempty(x)) || (isstring(x) && isscalar(x) && strlength(x) > 0)
    d = str2double(char(x));
    if ~isnan(d)
        v = d;
    end
end
end

function s = rawText(blk, name)
%RAWTEXT What the source wrote for a value, for the parameter's source_numeric:
%   its text where v1 stored text, the number where v1 stored a number
%   ([numeric shape details] (1), Jess Haley, 2026-11-17; the old numeric
%   shape kept a number as text, see did2.build.numericShape).
s = '';
if ~isstruct(blk) || ~isfield(blk, name)
    return;
end
x = blk.(name);
if ischar(x)
    s = x;
elseif isstring(x) && isscalar(x)
    s = char(x);
elseif isnumeric(x) && isscalar(x) && strcmp(did2.build.numericShape(), 'new')
    s = double(x);
elseif isnumeric(x) && isscalar(x)
    s = sprintf('%.15g', double(x));
end
end

function t = SAMPLING_PERIOD()
%SAMPLING_PERIOD The term of the input's sample interval ([vmspike keeps its
%   input sample interval], Jess Haley, 2026-12-03): wikidata:Q137925352
%   "sampling period", written with its node whether or not the loaded
%   registry holds it yet (did2.convert.registeredTerm gives the registry's
%   label when it does).
t = did2.convert.registeredTerm('wikidata:Q137925352', 'sampling period');
end

function s = dropField(s, name)
if isfield(s, name)
    s = rmfield(s, name);
end
end

function s = groupFields(s, groupName, names)
%GROUPFIELDS Move NAMES, if present, into a sub-struct S.(GROUPNAME).
g = struct();
for i = 1:numel(names)
    if isfield(s, names{i})
        g.(names{i}) = s.(names{i});
        s = rmfield(s, names{i});
    end
end
if ~isempty(fieldnames(g))
    s.(groupName) = g;
end
end
