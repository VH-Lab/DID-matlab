function [v1, spec] = daqreader_mfdaq_epochdata_ingested(bodies, ctx)
%DAQREADER_MFDAQ_EPOCHDATA_INGESTED Rebuild a v1
%   `daqreader_mfdaq_epochdata_ingested` from what the migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.daqreader_mfdaq_epochdata_ingested(BODIES).
%   V1 is the ingested epoch cache in NDI's v1 shape
%   (daqreader_mfdaq_epochdata_ingested.json + daqreader_epochdata_ingested.json
%   + epochid.json + base.json at the locked NDI-matlab `main`, 3cb19a8, as
%   +ndi/+daq/+reader/mfdaq.m ingest_epochfiles writes it). BODIES holds:
%
%   PASS 1 NO LONGER WRITES THIS SHAPE. Since [retired classes leave V2]
%   (Decided by Jess Haley, 2026-10-25, step (1)) pass 1 hands the v1 document
%   on unchanged, stamped did_v1 (did2.convert.v1_to_v2 HAND_ON_CLASSES), and
%   did2.convert.roundtrip.check compares it as a carried document without
%   calling this inverse. The reading below is kept for a batch written
%   before that, whose cache is the retired V2 shape:
%
%   the de-encoded cache, one `daqreader_epochdata_ingested` document as
%   v1_to_v2 padded and stamped it:
%     base.*                          the document's (the session edge read
%                                     back into base.session_id, its
%                                     creation_timestamp into base.datestamp)
%     depends_on                      its edges, each {name, value} as v1
%                                     writes them (the session edge removed)
%     files, epochid, epochtable      the document's
%     daqreader_mfdaq_epochdata_ingested.parameters
%                                     daqreader_epochdata_ingested.parameters
%   and, when the cache had an `epoch_id` edge (never on a v1 document; the
%   parent migrator's lift), the relative_time_references it lifted: each must
%   restate one clock of the epochtable, or it is unplaced.
%
%   AFTER THE BATCH PASS. [V1, SPEC] = ...(BODIES, CTX), CTX the index of the
%   whole final batch (private/batchContext, made by
%   did2.convert.roundtrip.wholeBatch). did2.convert.resolveEpochProbemap
%   RETIRES the v1 archive once every file it holds is carried by a surviving
%   per-epoch data body and every clock it states is on an emitted time
%   reference (its "v1 ingested archives retire" step), and nothing that
%   survives names it ([segment length is the time chunk], Jess Haley,
%   2026-10-29: "The v1 archive document is not kept: its id goes under [a
%   rebuilt document may lose its id] unless something links to it"). Its id
%   is then RELEASED (wholeBatch, RELEASED_ID_CLASSES). wholeBatch finds the
%   `opaque_body` documents that carry its files (a body's file_info holds the
%   v1 locations verbatim, uid included: resolveEpochProbemap archiveBodies)
%   and hands them here as BODIES. The v1 document is rebuilt from them and
%   from what CTX holds:
%
%     base.id                   not rebuilt: the id is released (wholeBatch
%                               counts it in ids_released, not as a failure)
%     base.session_id           the epoch's clock references (rebuildBase);
%                               the bodies' session when it has no clock
%                               reference
%     base.datestamp            the bodies' creation_timestamp, which
%                               resolveEpochProbemap writes as the archive's
%                               own creation time (archiveBodies), when every
%                               body holds the same one; else the first clock
%                               reference's (VH-Lab/DID-matlab#613)
%     base.name                 not written (v2 never writes base.name)
%     depends_on daqreader_id   the `reader_id` of the acquisition_system each
%                               owner observation names (`acquisition_system_id`);
%                               the archive was joined to its epoch through that
%                               reader. Empty when the owners name none, or
%                               more than one. Once rigs are stated the
%                               owner names the rig's device, and the id is
%                               its recorded-data epoch file format
%                               assertion's (private/rigReaderOf); that
%                               device is the archive's device (THE TIME
%                               MODEL, below)
%     epochid.epochid           the epoch entity's local_identifier (the
%                               entity the clock references, or else the
%                               owners' 'during' anchor, refer to)
%     daqreader_epochdata_ingested.epochtable
%                               epochclock: each clock reference's clock, in
%                               the order the owner observations name them
%                               (under the time model: the times framed by the
%                               epoch whose clock owner is a device of a
%                               system the owners name),
%                               approx_<clock> when its clock_tolerance is 5 s
%                               (did2.convert.epochClockReferences de-encodes
%                               the prefix that way); t0_t1: [start; start +
%                               duration] per clock, one column each
%     files.file_list           the mfdaq template's 62 declared slots, in the
%                               template's order (NDI-matlab
%                               ingestion/daqreader_mfdaq_epochdata_ingested.json
%                               at the locked `main`, 73f46d1, which
%                               ndi.document writes into every such document:
%                               the writer's fixed list, as
%                               roundtrip.spikewaves writes spikewaves'):
%                               the bodies carry only the slots that held files.
%                               Compared AS A SET ([archive file list compared
%                               as a set], Jess Haley, 2026-11-12): the v1
%                               list in another order is the same list; a
%                               duplicate, a missing or an extra name is lost
%                               (sameFileSet)
%     files.file_info           one entry per body member: body_data_<m-1> of a
%                               body for slot `<stem>#` is v1's `<stem><m>`
%                               (mfdaq attaches segments 1..N that way;
%                               ndi.migrate.internal.ingestedArchiveBodies reads
%                               them back the same way), a slot without `#` its
%                               own name; locations as the body holds them. In
%                               the writer's order (NDI-matlab
%                               +ndi/+daq/+reader/mfdaq.m ingest_epochfiles_plan
%                               at 73f46d1): channel_list.bin first, then by
%                               channel prefix in the writer's type order (ai,
%                               ao, ax, di, do, ti, evmktx), group, segment
%     daqreader_mfdaq_epochdata_ingested.parameters
%                               NOT REBUILT: no document of this batch holds
%                               the segment lengths. [segment length is the
%                               time chunk] puts them in the time dimension's
%                               `chunk` of a sampled_body, which NDI-matlab's
%                               second pass fills from the v1 document
%                               (ndi.migrate.internal.ingestedArchiveBodies);
%                               this batch is the one before that pass, so the
%                               round trip reports them DEFERRED to the second
%                               pass (spec.deferred, pass 'second_pass'), not
%                               lost ([archive segment lengths measured after
%                               the second pass], Jess Haley, 2026-11-12), and
%                               wholeBatch counts them in
%                               deferred_to_second_pass. Only these two
%                               fields: any other parameter is still lost.
%                               An archive with no digital channel gets
%                               sample_digital_segment = 10000000, the v1
%                               writer's default ([archive with no digital
%                               channel], Jess Haley, 2026-11-19), so only
%                               its analog length is deferred
%
%   A STIMULUS LOG ([stimulus log owned by its presentation], Jess Haley,
%   2026-11-19): when the bodies' owner is the epoch's stimulus presentation,
%   which names no acquisition system and no clock, the reader and the epoch
%   are read from the bodies' notes ("The stimulus log of epoch <e>, read by
%   the NDI reader <r>.", resolveEpochProbemap's stimulusLogKey), the epoch
%   entity through the ingestion_manifest of that reader's system's file
%   pattern, and the clocks are the relative_time_references onto it that no
%   statement of another acquisition system names and, under the time model,
%   whose clock owner (when it has one) is a device of that reader's system. A log owned by the
%   fallback manipulation of the epoch's subject ([stimulus log fallback is
%   a manipulation], Jess Haley, 2026-11-25) is read as above (it names the
%   system and clocks).
%
%   A body that is not an opaque_body or a sampled_body, or whose v1 names
%   cannot be rebuilt, is unplaced.
%
%   AFTER NDI'S SECOND PASS. The same rebuild reads the shape NDI-matlab's
%   second pass leaves (ndi.migrate.internal.ingestedArchiveBodies), through
%   did2.convert.roundtrip.ingestedArchiveFiles, which says how each name is
%   rebuilt (Decided by Jess Haley, 2026-11-17, did-schema
%   did_v2_go_forward_class_audit.md):
%     a converted channel group is a sampled_body; its members are named
%       body_data_0.. ([migrated body members renamed]) and NDI's names are
%       rebuilt from its channel type, group and segment ("The round trip
%       rebuilds NDI's names from the body's channel type, group and segment
%       number"); its owner may be another document than the recording
%       observation ([non-specimen channel groups get their own owner]): the
%       owners of every body are read
%     channel_list.bin, evmktx_group<g>_seg.nbf_1 and an evenly spaced time
%       group's segments may have been removed ([channel list rows get v2
%       homes], [unpacked events file is removed], [evenly spaced time is a
%       covariate]): their file_info entries are rebuilt BY NAME, in the
%       writer's place. Their v1 LOCATIONS are not: the file stays in NDI's
%       store, unreferenced, and no v2 document names its uid. For
%       channel_list.bin and an evmktx file that is an ACCEPTED LOSS
%       (Decided by Jess Haley, 2026-11-18 [removed file locations are an
%       accepted loss]: "the removed file's v1 storage record is an accepted
%       loss"), listed and counted by did2.convert.roundtrip.wholeBatch
%       (ACCEPTED_LOSSES, 'removed archive file location'); so is it for
%       a removed evenly spaced time segment (Decided by Jess Haley,
%       2026-11-19 [removed time segment locations are an accepted loss]:
%       "yes, accept the loss for the time segments too"). The file itself is compared
%       by its content (did2.convert.roundtrip.compareIngestedArchiveFiles),
%       which needs the bytes, so not here.
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.daqreader_mfdaq_epochdata_ingested,
%            did2.convert.resolveEpochProbemap.

arguments
    bodies cell
    ctx = []
end

CLASS = 'daqreader_mfdaq_epochdata_ingested';
PARENT = 'daqreader_epochdata_ingested';
spec = emptySpec();
v1 = struct();
if ~isempty(ctx) && ~isempty(bodies) ...
        && ~any(cellfun(@(b) strcmp(classNameOf(b), PARENT), bodies))
    [v1, spec] = fromBatch(bodies, ctx, CLASS, PARENT);   % AFTER THE BATCH PASS
    return;
end
cache = [];
refs = {};
for k = 1:numel(bodies)
    cn = classNameOf(bodies{k});
    if strcmp(cn, PARENT) && isempty(cache)
        cache = bodies{k};
    elseif strcmp(cn, 'relative_time_reference')
        refs{end+1} = bodies{k}; %#ok<AGROW>
    else
        spec.unplaced{end+1} = sprintf('emitted document %d (%s) is not the de-encoded cache', ...
            k, cn);
    end
end
if isempty(cache)
    spec.unplaced{end+1} = 'no daqreader_epochdata_ingested was emitted';
    return;
end

v1 = undoOutbound(cache);
v1.document_class.class_name = CLASS;
if isfield(v1, 'depends_on') && isstruct(v1.depends_on)
    d = struct('name', {}, 'value', {});
    for k = 1:numel(v1.depends_on)
        ids = edgeIds(struct('depends_on', v1.depends_on(k)), char(v1.depends_on(k).name));
        if isempty(ids); ids = {''}; end
        d(end+1) = struct('name', char(v1.depends_on(k).name), 'value', ids{1}); %#ok<AGROW>
    end
    v1.depends_on = d;
end
if isfield(v1, PARENT) && isstruct(v1.(PARENT)) && isfield(v1.(PARENT), 'parameters')
    v1.(CLASS) = struct('parameters', v1.(PARENT).parameters);
    v1.(PARENT) = rmfield(v1.(PARENT), 'parameters');
end

% the lifted references restate the epochtable; each must name one of its clocks
clocks = asCell(getIn(v1, PARENT, 'epochtable', 'epochclock'));
for k = 1:numel(refs)
    clk = clockText(getIn(refs{k}, 'relative_time_reference', 'value', 'clock'));   % by node first [clock terms get nodes]
    if ~any(strcmp(clk, cellfun(@char, clocks, 'UniformOutput', false)))
        spec.unplaced{end+1} = sprintf('a relative_time_reference on clock "%s" restates no clock of the epochtable', clk);
    end
end
end

% ===================== after the batch pass ================================

function [v1, spec] = fromBatch(bodies, ctx, CLASS, PARENT)
% the retired archive, rebuilt from the data bodies carrying its files (pass
% 1's opaque_body documents, or the sampled_body documents NDI's second pass
% makes of them) and from the batch (AFTER THE BATCH PASS, above)
spec = emptySpec();
v1 = struct();
v1.document_class = struct('class_name', CLASS);
entries = struct('name', {}, 'locations', {}, 'rank', {});
owners = {};
sessionId = '';
for k = 1:numel(bodies)
    b = bodies{k};
    if ~any(strcmp(classNameOf(b), {'opaque_body', 'sampled_body'}))
        spec.unplaced{end+1} = sprintf('document %d (%s) is not an opaque_body or a sampled_body', ...
            k, classNameOf(b));
        bodies{k} = [];
    end
end
bodies = bodies(~cellfun(@isempty, bodies));
% the v1 names of every member, in either shape (did2.convert.roundtrip.
% ingestedArchiveFiles: pass 1's slot names, or NDI's names rebuilt from a
% sampled_body's channel type, group and segment, [migrated body members
% renamed]), and the files NDI's second pass unpacked and removed
R = did2.convert.roundtrip.ingestedArchiveFiles(bodies, ctx);
allNamed = true;   % every member's v1 names rebuilt (NO DIGITAL CHANNEL, below)
for k = 1:numel(R.members)
    mem = R.members(k);
    b = ctxDoc(ctx, mem.body_id);
    if isempty(b)
        i = find(cellfun(@(x) strcmp(char(getIn(did2.document.blockOf(x, 'base'), 'id')), mem.body_id), bodies), 1);
        if ~isempty(i); b = bodies{i}; end
    end
    if isempty(mem.names)
        allNamed = false;
        if ~isempty(mem.why)
            spec.unplaced{end+1} = sprintf('%s %s: %s', mem.class_name, mem.body_id, mem.why);
        end
        continue;
    end
    if isempty(sessionId)
        sessionId = char(did2.convert.sessionOf(b));
    end
    for o = edgeIds(b, 'owner_id')
        if ~any(strcmp(owners, o{1})); owners{end+1} = o{1}; end %#ok<AGROW>
    end
    members = asCell(getIn(b, 'files', 'file_info'));
    members = members(mem.file_index);   % in segment order (ingestedArchiveFiles)
    for m = 1:min(numel(members), numel(mem.names))
        loc = [];
        if isfield(members{m}, 'locations'); loc = members{m}.locations; end
        entries(end+1) = struct('name', mem.names{m}, 'locations', {loc}, ...
            'rank', {writerRank(mem.names{m})}); %#ok<AGROW>
    end
end
% the files the second pass unpacked and removed ([unpacked events file is
% removed], [channel list rows get v2 homes]) and the evenly spaced time it
% removed ([evenly spaced time is a covariate]): their names are rebuilt; the
% file is rebuilt by its content (did2.convert.roundtrip.
% compareIngestedArchiveFiles), and no document holds its v1 location, so its
% locations are not rebuilt
removed = R.time_segments;
if strcmp(R.channel_list_state, 'rebuilt'); removed{end+1} = 'channel_list.bin'; end
for e = 1:numel(R.evmktx)
    if ~R.evmktx(e).carried; removed{end+1} = R.evmktx(e).name; end %#ok<AGROW>
end
for r = 1:numel(removed)
    entries(end+1) = struct('name', removed{r}, 'locations', {[]}, ...
        'rank', {writerRank(removed{r})}); %#ok<AGROW>
end

% the owners' time references: the epoch's clock references, in the order
% the observations name them, and the epoch they refer to
clockRefs = {};
seen = {};
epochId = '';
readers = {};
devices = {};   % the devices of the systems the owners name (THE TIME MODEL, below)
for i = 1:numel(owners)
    obs = ctxDoc(ctx, owners{i});
    if isempty(obs); continue; end
    for s = edgeIds(obs, 'acquisition_system_id')
        sys = ctxDoc(ctx, s{1});
        if isempty(sys); continue; end
        if isEntityOfType(sys, 'device')
            % once rigs are stated the owner names the rig's device itself
            % (`acquisition_system_id`, [clock alignment edge names] (2)): it
            % is the archive's device, and the v1 reader's id is on its
            % recorded-data epoch file format assertion ([rig v1 ids by own
            % file; syncgraph rebuilt] (1), Jess Haley, 2026-12-11;
            % private/rigReaderOf)
            if ~any(strcmp(devices, s{1})); devices{end+1} = s{1}; end %#ok<AGROW>
            r = rigReaderOf(s{1}, ctx);
            if ~isempty(r) && ~any(strcmp(readers, r)); readers{end+1} = r; end %#ok<AGROW>
            continue;
        end
        for r = edgeIds(sys, 'reader_id')
            if ~any(strcmp(readers, r{1})); readers{end+1} = r{1}; end %#ok<AGROW>
        end
        for dv = edgeIds(sys, 'device_id')
            if ~isempty(dv{1}) && ~any(strcmp(devices, dv{1})); devices{end+1} = dv{1}; end %#ok<AGROW>
        end
    end
    for t = edgeIds(obs, 'time_reference_id')
        ref = ctxDoc(ctx, t{1});
        if isempty(ref) || ~strcmp(classNameOf(ref), 'relative_time_reference')
            continue;
        end
        target = edgeIds(ref, 'referent_id');
        if isempty(epochId) && isscalar(target) && isEntityOfType(ctxDoc(ctx, target{1}), 'epoch')
            epochId = target{1};
        end
        if isempty(clockText(getIn(ref, 'relative_time_reference', 'value', 'clock'))) ...
                || any(strcmp(seen, t{1}))
            continue;
        end
        seen{end+1} = t{1}; %#ok<AGROW>
        clockRefs{end+1} = ref; %#ok<AGROW>
    end
end

% THE TIME MODEL (did-schema #306): a statement names one time, its epoch's
% ([an interaction has one time]); the epoch's clocks are the times framed by
% it ([times are linked from the time, not the epoch]), in batch order. Only
% the archive's own: a time owned by another device ([every epoch clock time
% names its system's device], T7, Jess Haley, 2026-12-03) is another system's
% clock on the same epoch (B and Dab: two archives per epoch, each epoch's
% dev_local_time read once per device; VH-Lab/DID-matlab#613). The archive's
% devices are those of the systems its owners name (resolveEpochProbemap
% writes the archive's clocks owned by its rig's device); when the owners
% name no device, every time framed by the epoch is read, as before
if isempty(clockRefs) && ~isempty(epochId) && isstruct(ctx) && isfield(ctx, 'docs')
    for k = 1:numel(ctx.docs)
        d = ctx.docs{k};
        if ~strcmp(classNameOf(d), 'relative_time_reference') ...
                || ~any(strcmp(edgeIds(d, 'frame_id'), epochId)) ...
                || isempty(clockText(getIn(d, 'relative_time_reference', 'value', 'clock')))
            continue;
        end
        if ~isempty(devices) && ~any(ismember(edgeIds(d, 'clock_owner_id'), devices))
            continue;   % another device's clock on this epoch
        end
        clockRefs{end+1} = d; %#ok<AGROW>
    end
    if ~isempty(clockRefs)
        % no position is recorded: v1's order is rebuilt as
        % did2.convert.epochClockOrder ([an epoch's main clock is its seconds
        % clock], T6, Jess Haley, 2026-12-03)
        cn = cellfun(@(r) clockText(getIn(r, 'relative_time_reference', 'value', 'clock')), ...
            clockRefs, 'UniformOutput', false);
        clockRefs = clockRefs(did2.convert.epochClockOrder(cn));
    end
end

% [stimulus log owned by its presentation] (Jess Haley, 2026-11-19): a
% stimulus log owned by its presentation names no acquisition system and no
% clock (the presentation is the v1 document pass 1 carries, or the
% manipulation NDI's second pass makes of it); its bodies' notes name the
% epoch and the reader (stimulusLogKeyOf), and its clocks are the references
% onto that epoch no other system's statement names (stimulusLogClocks)
[logEpoch, logReader] = stimulusLogKeyOf(bodies);
if ~isempty(logReader) && isempty(readers)
    readers = {logReader};
end
if ~isempty(logEpoch) && (isempty(epochId) || isempty(clockRefs))
    [eid, refs] = stimulusLogClocks(ctx, logReader, logEpoch);
    if isempty(epochId); epochId = eid; end
    if isempty(clockRefs); clockRefs = refs; end
end

% base: the archive's own creation time is on the bodies that carry its
% files (resolveEpochProbemap archiveBodies stamps them with it; NDI-matlab's
% second pass keeps a body's creation_timestamp on the sampled_body it makes
% of it). Under the time model the epoch's clock times are shared (one per
% epoch, clock and device, did2.convert.epochTime) and the batch keeps the
% first writer's (epochMint's, stamped with the run's time), so they no
% longer carry it (VH-Lab/DID-matlab#613). A batch whose bodies do not agree
% on one stamp reads it from the clock references, as before
base = struct('id', '', 'session_id', sessionId, 'name', '', 'datestamp', '');
if ~isempty(clockRefs)
    rb = rebuildBase(clockRefs{1});
    base.session_id = rb.session_id;
    base.datestamp = rb.datestamp;
end
stamps = {};
for k = 1:numel(bodies)
    rb = rebuildBase(bodies{k});
    if ~isempty(rb.datestamp) && ~any(strcmp(stamps, rb.datestamp))
        stamps{end+1} = rb.datestamp; %#ok<AGROW>
    end
end
if isscalar(stamps)
    base.datestamp = stamps{1};
end
v1.base = base;
rid = '';
if isscalar(readers); rid = readers{1}; end
v1.depends_on = struct('name', 'daqreader_id', 'value', rid);

epochString = '';
if ~isempty(epochId)
    epochString = fieldText(did2.document.blockOf(ctxDoc(ctx, epochId), 'entity'), 'local_identifier');
end
v1.epochid = struct('epochid', epochString);

names = cell(numel(clockRefs), 1);
t0t1 = zeros(2, numel(clockRefs));
for c = 1:numel(clockRefs)
    ref = clockRefs{c};
    clk = clockText(getIn(ref, 'relative_time_reference', 'value', 'clock'));   % by node first [clock terms get nodes]
    tol = numberOf(getIn(did2.document.blockOf(ref, 'time_reference'), 'clock_tolerance', 'seconds'));
    if isequal(tol, 5) && any(strcmp(clk, {'utc', 'dev_global_time', 'exp_global_time'}))
        clk = ['approx_' clk];   % NDI's approx_ clocks are the clock within 5 s (+ndi/+time/clocktype.m)
    end
    names{c} = clk;
    t0 = numberOf(getIn(ref, 'relative_time_reference', 'value', 'start', 'seconds'));
    dt = numberOf(getIn(ref, 'relative_time_reference', 'value', 'duration', 'seconds'));
    if isempty(t0) || isempty(dt)
        t0t1(:, c) = [NaN; NaN];
    else
        t0t1(:, c) = [t0; t0 + dt];
    end
end
v1.(PARENT) = struct('epochtable', struct('epochclock', {names}, 't0_t1', t0t1));

[~, order] = sortrows(vertcat(entries.rank));
entries = entries(order);
fi = struct('name', {}, 'locations', {});
for e = 1:numel(entries)
    fi(end+1) = struct('name', entries(e).name, 'locations', {entries(e).locations}); %#ok<AGROW>
end
v1.files = struct('file_list', {TEMPLATE_FILE_LIST()}, 'file_info', {fi});

% [archive file list compared as a set] (Jess Haley, 2026-11-12)
spec.same(end+1) = struct('path', 'files.file_list', 'fn', @sameFileSet, ...
    'why', '[archive file list compared as a set] (Jess Haley, 2026-11-12)');
% [archive segment lengths measured after the second pass] (Jess Haley,
% 2026-11-12): NDI-matlab's second pass writes them on a sampled_body's time
% chunk ([segment length is the time chunk]); this batch is before it
why = '[archive segment lengths measured after the second pass] (Jess Haley, 2026-11-12)';
deferredPaths = {[CLASS '.parameters.sample_analog_segment'], ...
    [CLASS '.parameters.sample_digital_segment']};
% NO DIGITAL CHANNEL. Decided by Jess Haley, 2026-11-19 [archive with no
% digital channel] (did-schema docs/plans/did_v2_standing_wiring_plan.md;
% VH-Lab/NDI-matlab#1269): the `sample_digital_segment` of an archive with no
% digital channel is notation, rebuilt by the round trip, because the v1
% writer writes the same default whatever the channels: NDI-matlab
% +ndi/+daq/+reader/mfdaq.m ingest_epochfiles (origin/main 145f651ad) sets
% `sample_digital_segment = 1e7; % 10M` and writes it into every archive's
% parameters. An archive with no digital series (no di_ or do_ member among
% the rebuilt names, which cover both pass 1's opaque bodies and the second
% pass's sampled bodies, and no such file) gets that default here; one with a
% digital series, or with a member whose names could not be rebuilt, still
% defers it to the second pass. A v1 value other than the default is lost.
names = {entries.name};
hasDigital = any(startsWith(names, {'di_', 'do_'}));
if allNamed && ~hasDigital
    v1.(CLASS) = struct('parameters', struct('sample_digital_segment', NO_DIGITAL_DEFAULT));
    deferredPaths = deferredPaths(1);
end
spec.deferred = struct('path', deferredPaths, 'pass', 'second_pass', 'why', why);
end

function v = NO_DIGITAL_DEFAULT()
% mfdaq.m ingest_epochfiles: sample_digital_segment = 1e7 ([archive with no
% digital channel], Jess Haley, 2026-11-19)
v = 10000000;
end

function [epochString, readerId] = stimulusLogKeyOf(bodies)
% the epoch and reader a stimulus log's bodies name: their notes open with
% "The stimulus log of epoch <e>, read by the NDI reader <r>." (DID-matlab
% resolveEpochProbemap stimulusLogKey; NDI-matlab
% ndi.vintage.ingestedStimulusLogKey); '' when no body's do, or they disagree
epochString = '';
readerId = '';
seen = {};
for k = 1:numel(bodies)
    notes = char(getIn(did2.document.blockOf(bodies{k}, 'data_body'), 'notes'));
    tok = regexp(notes, '^The stimulus log of epoch (.+?), read by the NDI reader (\S+?)\.(\s|$)', ...
        'tokens', 'once');
    if isempty(tok); continue; end
    pair = [tok{1} '|' tok{2}];
    if ~any(strcmp(seen, pair)); seen{end+1} = pair; end %#ok<AGROW>
end
if isscalar(seen)
    parts = regexp(seen{1}, '^(.*)\|([^|]*)$', 'tokens', 'once');
    epochString = parts{1};
    readerId = parts{2};
end
end

function [epochId, refs] = stimulusLogClocks(ctx, readerId, epochString)
% the epoch entity of a stimulus log (the epoch of an ingestion_manifest of
% the file pattern of an acquisition configuration (or acquisition_system)
% whose reader is READERID, whose
% local_identifier is EPOCHSTRING) and its clock references: the
% relative_time_references onto it that state a clock, a start and a
% duration, and that no statement naming another acquisition system names
epochId = '';
refs = {};
systems = {};
for i = ctxReferrers(ctx, readerId)
    d = ctx.docs{i};
    if any(strcmp(classNameOf(d), did2.convert.acquisitionConfigurationNames())) ...
            && any(strcmp(edgeIds(d, 'reader_id'), readerId))
        systems{end+1} = char(getIn(did2.document.blockOf(d, 'base'), 'id')); %#ok<AGROW>
    end
end
% once rigs are stated no configuration names the reader: its v1 id is on
% the rig device's recorded-data epoch file format assertion ([rig v1 ids by
% own file; syncgraph rebuilt] (1), Jess Haley, 2026-12-11), the device is
% the system, and the epoch's manifest names it by `acquisition_system_id`
% ([clock alignment edge names] (2))
statedDevice = '';
if isempty(systems)
    a = ctxDoc(ctx, readerId);
    if ~isempty(a) && strcmp(classNameOf(a), 'assertion')
        dev = edgeIds(a, 'entity_id');
        if isscalar(dev) && isEntityOfType(ctxDoc(ctx, dev{1}), 'device')
            statedDevice = dev{1};
            systems = {statedDevice};
        end
    end
end
for s = 1:numel(systems)
    if isempty(statedDevice)
        sys = ctxDoc(ctx, systems{s});
        holders = edgeIds(sys, 'epoch_file_pattern_id');
        edgeName = 'epoch_file_pattern_id';
    else
        holders = {statedDevice};
        edgeName = 'acquisition_system_id';
    end
    for nav = holders
        for i = ctxReferrers(ctx, nav{1})
            m = ctx.docs{i};
            if ~strcmp(classNameOf(m), 'ingestion_manifest') ...
                    || ~any(strcmp(edgeIds(m, edgeName), nav{1}))
                continue;
            end
            for e = edgeIds(m, 'epoch_id')
                ent = ctxDoc(ctx, e{1});
                if isempty(ent); continue; end
                if strcmp(fieldText(did2.document.blockOf(ent, 'entity'), 'local_identifier'), epochString)
                    epochId = e{1};
                end
            end
        end
        if ~isempty(epochId); break; end
    end
    if ~isempty(epochId); break; end
end
if isempty(epochId); return; end
% the devices of the log's systems: under the time model the epoch's clock
% times are one per device (did2.convert.epochTime), named by no statement,
% so another system's time on the same epoch is told apart by its clock
% owner (B and Dab: the recording system vhspike2 and the stimulus system
% vhvis_spike2 each state the epoch's dev_local_time; VH-Lab/DID-matlab#613)
devices = {};
if ~isempty(statedDevice)
    devices = {statedDevice};   % the stated rig's device is its own clock owner
end
for s = 1:numel(systems)
    for dv = edgeIds(ctxDoc(ctx, systems{s}), 'device_id')
        if ~isempty(dv{1}) && ~any(strcmp(devices, dv{1})); devices{end+1} = dv{1}; end %#ok<AGROW>
    end
end
for i = ctxReferrers(ctx, epochId)
    ref = ctx.docs{i};
    % a clock reference states a clock, a start and a duration
    % (did2.convert.epochClockReferences); a reference onto the epoch that
    % states a clock without them (a spike train's, Soph) is not one, as
    % NDI-matlab's readers skip it (+vintage/private/anchorClockExtent)
    if ~strcmp(classNameOf(ref), 'relative_time_reference') ...
            || isempty(clockText(getIn(ref, 'relative_time_reference', 'value', 'clock'))) ...
            || isempty(numberOf(getIn(ref, 'relative_time_reference', 'value', 'start', 'seconds'))) ...
            || isempty(numberOf(getIn(ref, 'relative_time_reference', 'value', 'duration', 'seconds')))
        continue;
    end
    owner = edgeIds(ref, 'clock_owner_id');
    owner = owner(~cellfun(@isempty, owner));
    if ~isempty(devices) && ~isempty(owner) && ~any(ismember(owner, devices))
        continue;   % another device's clock on this epoch
    end
    other = false;
    for j = ctxReferrers(ctx, char(getIn(did2.document.blockOf(ref, 'base'), 'id')))
        named = edgeIds(ctx.docs{j}, 'acquisition_system_id');
        named = named(~cellfun(@isempty, named));
        if ~isempty(named) && ~any(ismember(named, systems))
            other = true;
            break;
        end
    end
    if ~other
        refs{end+1} = ref; %#ok<AGROW>
    end
end
end

function tf = sameFileSet(v1List, rebuiltList)
% the two file lists hold the same names, each as many times, in any order
% ([archive file list compared as a set]): order is ignored, a duplicate or a
% different membership is not
tf = false;
a = textList(v1List);
b = textList(rebuiltList);
if isempty(a) || isempty(b) || numel(a) ~= numel(b)
    return;
end
tf = isequal(sort(a), sort(b));
end

function c = textList(v)
% V as a column cellstr ({} when it is not a list of text)
c = {};
if ischar(v) && (isrow(v) || isempty(v))
    v = {v};
elseif isstring(v)
    v = cellstr(v);
end
if ~iscell(v) || ~all(cellfun(@(x) ischar(x) || (isstring(x) && isscalar(x)), v(:)))
    return;
end
c = cellfun(@(x) reshape(char(x), 1, []), v(:), 'UniformOutput', false);
end

function r = writerRank(name)
% the place NDI's mfdaq writer gives an attached file (ingest_epochfiles_plan):
% channel_list.bin first, then by type in the writer's order, group, segment;
% a name of no known shape after all of them
r = [99, 0, 0];
if strcmp(name, 'channel_list.bin')
    r = [0, 0, 0];
    return;
end
tok = regexp(name, '^([a-z]+)_group(\d+)_seg\.nbf_(\d+)$', 'tokens', 'once');
if isempty(tok); return; end
p = find(strcmp(tok{1}, {'ai', 'ao', 'ax', 'di', 'do', 'ti', 'evmktx'}), 1);
if isempty(p); return; end
r = [p, str2double(tok{2}), str2double(tok{3})];
end

function c = TEMPLATE_FILE_LIST()
% NDI-matlab ingestion/daqreader_mfdaq_epochdata_ingested.json files.file_list
% at the locked `main` (73f46d1), in its order, as a column (the shape a stored
% document's JSON array reads back as)
c = {'channel_list.bin'};
for p = {'ai', 'ao', 'ax', 'di', 'do', 'ti'}
    for g = 1:10
        c{end+1} = sprintf('%s_group%d_seg.nbf_#', p{1}, g); %#ok<AGROW>
    end
end
c{end+1} = 'evmktx_group1_seg.nbf_#';
c = c(:);
end
