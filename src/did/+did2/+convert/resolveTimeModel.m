function [result, report] = resolveTimeModel(result, options)
%RESOLVETIMEMODEL The time model's writer: today's time references become `time_reference`.
%
%   [RESULT, REPORT] = did2.convert.resolveTimeModel(RESULT) takes the struct
%   returned by did2.convert.v1_to_v2, after every other batch post-pass, and,
%   ONLY WHEN THE LOADED SCHEMA DECLARES THE TIME MODEL
%   (did2.schema.cache/hasTimeModel: `time_reference` concrete, with a `value`
%   of its own), writes every `relative_time_reference` it can place as the
%   time model's `time_reference` (did-schema #306, step 3 of the time-model
%   pass). On today's schema it changes nothing: it only measures (REPORT,
%   below). REPORT is also attached as RESULT.time_model_fold.
%
%   ---------------------------------------------------------------------
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   BATCH-PASS-CONSUMES: NONE -- it reads v2 documents the other passes and
%       the per-class migrators wrote, never a did_v1 class
%   BATCH-PASS-EMITS: NONE -- it rewrites time references already emitted,
%       on the schema that declares the time model only
%
%   BATCH-PASS-READS: relative_time_reference, absolute_time_reference,
%       entity(epoch), entity(device), entity(session), entity(dataset)
%   BATCH-PASS-ADDS: time_reference
%   BATCH-PASS-CHANGES: interaction(naming a session anchor),
%       directed_relation(naming a session anchor)
%   BATCH-PASS-REMOVES: relative_time_reference
%
%   WHY ONE PASS AT THE END, NOT EACH WRITER IN TURN. The writers of today's
%   time references (epochMint, resolveEpochProbemap, epochClockReferences,
%   jSessionAnchor, mintSessionDuring, ...) key their own bookkeeping on
%   today's shape (a reference by referent and clock: epochMint's extentKey,
%   syncEndpointReference, the bath re-anchoring), and the new shape needs
%   facts no single writer holds: which epoch holds a device's extent, which
%   device's clock an epoch reading is on, and every statement that names a
%   session anchor. So the writers still build today's shape, and this pass,
%   which sees the whole batch, writes each as the time model's. This choice
%   is Proposed (not decided).
%
%   THE MAPPING (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley; the plan's section 2):
%     dev_local_time [t0, t1], referent the epoch E
%         seconds t0..t1, origin E, frame E ([epoch device-clock reading]);
%         clock_owner_id the device whose extent on E states the same
%         reading (below), else none (counted: owner_unknown)
%     dev_local_time on a device D, held by epoch E (epochMint's extents)
%         seconds, origin E, frame E, clock_owner_id D ([an epoch keeps a
%         time per clock]: one time per clock, its readings as written)
%     an untied extent (referent the session of E, held by E)
%         the same with no clock_owner_id (none is known)
%     exp_global_time / utc [d0, d1] (v1's datenum in days, kept in
%         `seconds` today: VH-Lab/DID-matlab#567)
%         `datetime` start/end from the datenum, to the microsecond, with no
%         zone for exp_global_time and `Z` for utc ([a date reading is an ISO
%         date-time, zone only when known], [epoch date clocks fixed in the
%         time-model pass]); frame the epoch (or the session the reference
%         names), no origin; clock_owner_id D for a device's extent
%     approx_* (today: the bare clock + clock_tolerance 5 s)
%         the same, clock_tolerance kept
%     intervalDuring a session or dataset, no reading (the per-statement
%         session anchors, jSessionAnchor / mintSessionDuring)
%         ONE time per session, frame the session, no reading; its id is
%         did2.convert.mintId('session time', <session>). Every anchor folded
%         into it is listed with its replacement ([migration reports folded
%         ids]: REPORT.folded_ids and did2.convert.migrationReport 'folded'),
%         and every edge that named one names the session time
%     intervalDuring an epoch, no reading (resolveEpochProbemap's epoch
%         anchors)
%         a time with frame the epoch and no reading, its id kept
%   Every other time reference keeps today's shape and is counted by reason
%   (REPORT.left_by_reason). These are NOT BUILT HERE, each for a reason:
%     dev_global_time      [dev_global_time unit is measured]: not migrated
%                          until its unit is measured; REPORT's
%                          dev_global_time_* fields are that measurement
%                          (count and value range), on either schema
%     absolute_time_reference  the inline treatment times and the date-less
%                          Babu clock times ([shared time for a moment in its
%                          own right], [Babu treatment times wait for the
%                          Babu import]) and their inverses (treatment_drug,
%                          subjectmeasurement, imageStack) are a later step
%     a relation other than intervalDuring, a relation with a clock, a reading
%     with a relation, a cell holding what the new cell cannot (a source unit
%     other than second, a source value that differs, an approximate flag or a
%     tolerance), a date that does not read back as the same datenum
%   On the schema the team is recommended (the old classes retired), a
%   reference left in today's shape is a class the schema no longer declares:
%   did2.convert.v1_to_v2 holds it unvalidated for this pass
%   (REPORT.left_in_todays_shape says how many remain), never silently.
%
%   IDS ([migration keeps every id records point at], #306 item 7). A
%   converted time keeps its id, so every edge that named it (a statement's
%   `time_reference_id`, a clock_alignment's input_id/output_id, an epoch's
%   `time_reference_id`) still names it. Only the session anchors fold; the
%   round-trip bookkeeping (RESULT.source_outputs, RESULT.batch_pass_outputs)
%   names the session time in their place.
%
%   NOT DONE HERE, AND WHY: the epoch entity keeps its `time_reference_id`
%   edges ([times are linked from the time, not the epoch] drops them). The
%   round-trip inverses find a device's extent through them
%   (did2.convert.roundtrip.element_epoch, syncrule_mapping), and
%   did2.convert.roundtrip.timeReferenceView reads a time an epoch holds as
%   that device's extent. Dropping the edge comes with those inverses.
%   REPORT.epoch_time_edges_kept counts them.
%
%   Options: 'Validate' (default true), 'SchemaCache', 'TargetVersion'
%   (did_v2), as every batch pass.
%
%   See also did2.build.timeReference, did2.schema.cache,
%            did2.convert.roundtrip.timeReferenceView.

arguments
    result (1,1) struct
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.TargetVersion (1,:) char {mustBeMember(options.TargetVersion, {'did_v2'})} = 'did_v2'
end

cache = options.SchemaCache;
if isempty(cache)
    cache = did2.schema.cache.shared();
end
docs = {};
if isfield(result, 'migrated') && iscell(result.migrated)
    docs = result.migrated;
end
n = numel(docs);
report = struct( ...
    'documents_inspected', n, ...
    'time_model_declared', false, ...
    'relative_time_references_seen', 0, ...
    'absolute_time_references_seen', 0, ...
    'epoch_entities_seen', 0, ...
    'dev_global_time_references', 0, ...
    'dev_global_time_start_min', NaN, ...
    'dev_global_time_start_max', NaN, ...
    'dev_global_time_end_min', NaN, ...
    'dev_global_time_end_max', NaN, ...
    'dev_global_time_datenum_sized', 0, ...
    'dev_global_time_seconds_sized', 0, ...
    'converted', 0, ...
    'converted_session_time', 0, ...
    'converted_epoch_during', 0, ...
    'converted_epoch_reading_seconds', 0, ...
    'converted_extent_reading_seconds', 0, ...
    'converted_epoch_reading_datetime', 0, ...
    'converted_extent_reading_datetime', 0, ...
    'converted_session_reading_datetime', 0, ...
    'owner_from_extent', 0, ...
    'owner_unknown', 0, ...
    'session_anchors_folded', 0, ...
    'session_times_written', 0, ...
    'referrers_retargeted', 0, ...
    'refused_invalid', 0, ...
    'left_in_todays_shape', 0, ...
    'left_by_reason', struct(), ...
    'epoch_time_edges_kept', 0, ...
    'interactions_naming_several_times', 0, ...
    'folded_ids', struct('document_id', {}, 'class', {}, 'replaced_by', {}, 'reason', {}));
result.time_model_fold = report;

bodies = cell(1, n);
classes = cell(1, n);
for k = 1:n
    bodies{k} = bodyOf(docs{k});
    classes{k} = classNameOf(bodies{k});
end
isRel = strcmp(classes, 'relative_time_reference');
isAbs = strcmp(classes, 'absolute_time_reference');
report.relative_time_references_seen = sum(isRel);
report.absolute_time_references_seen = sum(isAbs);

% ---- the measurement, on either schema ([dev_global_time unit is measured])
for k = find(isRel)
    v = relValue(bodies{k});
    if ~strcmp(clockOf(v), 'dev_global_time'); continue; end
    report = measureDevGlobal(report, v);
end

byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
kinds = cell(1, n);
for k = 1:n
    id = idOf(bodies{k});
    if ~isempty(id) && ~isKey(byId, id); byId(id) = k; end
    kinds{k} = entityKind(bodies{k});
end
isEpoch = strcmp(kinds, 'epoch');
report.epoch_entities_seen = sum(isEpoch);
holder = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = find(isEpoch)
    tr = edgeIds(bodies{k}, 'time_reference_id');
    report.epoch_time_edges_kept = report.epoch_time_edges_kept + numel(tr);
    for t = 1:numel(tr)
        if ~isKey(holder, tr{t}); holder(tr{t}) = idOf(bodies{k}); end
    end
end
report.time_model_declared = cache.hasTimeModel();
if ~report.time_model_declared
    % today's schema: nothing is written (the epoch edges are not "kept" by
    % this pass there: they are today's shape)
    report.epoch_time_edges_kept = 0;
    report.left_in_todays_shape = report.relative_time_references_seen ...
        + report.absolute_time_references_seen;
    result.time_model_fold = report;
    return;
end

% ---- plan each relative reference ------------------------------------------
plans = cell(1, n);
for k = find(isRel)
    [p, why] = planOf(bodies{k}, byId, kinds, holder, bodies);
    if isempty(p)
        report = leave(report, why);
        continue;
    end
    plans{k} = p;
end
% the owner of an epoch reading: the one device whose extent on that epoch
% states the same clock and reading (epochMint's extent of the same source)
extents = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = find(~cellfun(@isempty, plans))
    p = plans{k};
    if strcmp(p.kind, 'extent_reading_seconds') && ~isempty(p.owner)
        key = readingKey(p);
        if isKey(extents, key)
            extents(key) = unique([extents(key), {p.owner}]);
        else
            extents(key) = {p.owner};
        end
    end
end
for k = find(~cellfun(@isempty, plans))
    p = plans{k};
    if p.held || ~strcmp(p.kind, 'epoch_reading_seconds') || ~isempty(p.owner)
        continue;
    end
    key = readingKey(p);
    if isKey(extents, key) && isscalar(extents(key))
        o = extents(key);
        p.owner = o{1};
        report.owner_from_extent = report.owner_from_extent + 1;
    else
        report.owner_unknown = report.owner_unknown + 1;
    end
    plans{k} = p;
end

% ---- build, then validate through v1_to_v2 ---------------------------------
depth = did2.convert.mintId('-depth');
did2.convert.mintId('-push', '');
restoreMint = onCleanup(@() did2.convert.mintId('-popto', depth));
built = {};
builtFrom = [];        % the index each built time replaces (0: a session time)
sessionTimeOf = containers.Map('KeyType', 'char', 'ValueType', 'char');
foldMembers = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = find(~cellfun(@isempty, plans))
    p = plans{k};
    if strcmp(p.kind, 'session_time')
        if ~isKey(sessionTimeOf, p.frame)
            sid = did2.convert.mintId('session time', p.frame);
            sessionTimeOf(p.frame) = sid;
            foldMembers(p.frame) = k;
            try
                built{end+1} = did2.build.timeReference('Frame', p.frame, 'Id', sid, ... %#ok<AGROW>
                    'SessionId', p.sessionId, 'CreationTimestamp', p.created, ...
                    'Validate', false, 'SchemaCache', cache);
                builtFrom(end+1) = 0; %#ok<AGROW>
            catch
                report = leave(report, 'session_time_not_built');
                remove(sessionTimeOf, p.frame);
                remove(foldMembers, p.frame);
            end
        else
            foldMembers(p.frame) = [foldMembers(p.frame), k];
        end
        continue;
    end
    try
        built{end+1} = buildTime(p, cache); %#ok<AGROW>
        builtFrom(end+1) = k; %#ok<AGROW>
    catch
        report = leave(report, 'not_built');
        plans{k} = [];
    end
end
clear restoreMint
produced = containers.Map('KeyType', 'char', 'ValueType', 'any');
if ~isempty(built)
    out = did2.convert.v1_to_v2(built, 'Validate', options.Validate, ...
        'SchemaCache', cache, 'TargetVersion', options.TargetVersion);
    for j = 1:numel(out.migrated)
        try
            produced(char(out.migrated{j}.get('base.id'))) = out.migrated{j};
        catch
        end
    end
end

replace = cell(1, n);        % the document that takes index k's place
drop = false(1, n);
added = {};
idMap = containers.Map('KeyType', 'char', 'ValueType', 'char');   % folded -> kept
for j = 1:numel(built)
    id = char(built{j}.base.id);
    if ~isKey(produced, id)
        report.refused_invalid = report.refused_invalid + 1;
        report = leave(report, 'refused_invalid');
        if builtFrom(j) == 0
            % the session time did not validate: its anchors stay
            frame = frameOfSessionTime(sessionTimeOf, id);
            if ~isempty(frame)
                members = foldMembers(frame);
                for m = members; plans{m} = []; end
                report = leave(report, 'session_time_refused', numel(members) - 1);
            end
        else
            plans{builtFrom(j)} = [];
        end
        continue;
    end
    if builtFrom(j) == 0
        added{end+1} = produced(id); %#ok<AGROW>
        report.session_times_written = report.session_times_written + 1;
        report.converted_session_time = report.converted_session_time + 1;
        frame = frameOfSessionTime(sessionTimeOf, id);
        for m = foldMembers(frame)
            old = idOf(bodies{m});
            idMap(old) = id;
            drop(m) = true;
            report.session_anchors_folded = report.session_anchors_folded + 1;
            report.folded_ids(end+1) = struct('document_id', old, ...
                'class', 'relative_time_reference', 'replaced_by', id, ...
                'reason', ['a per-statement session anchor, folded into the ' ...
                'session''s one time ([migration reports folded ids])']);
        end
    else
        k = builtFrom(j);
        replace{k} = produced(id);
        f = ['converted_' plans{k}.kind];
        report.(f) = report.(f) + 1;
    end
    report.converted = report.converted + 1;
end

% ---- retarget the edges that named a folded anchor -------------------------
if idMap.Count > 0
    changed = {};
    changedAt = [];
    for k = 1:n
        if drop(k) || ~isempty(replace{k}); continue; end
        [b, hit] = retarget(bodies{k}, idMap);
        if hit
            changed{end+1} = b; %#ok<AGROW>
            changedAt(end+1) = k; %#ok<AGROW>
        end
    end
    if ~isempty(changed)
        out = did2.convert.v1_to_v2(changed, 'Validate', options.Validate, ...
            'SchemaCache', cache, 'TargetVersion', options.TargetVersion);
        got = containers.Map('KeyType', 'char', 'ValueType', 'any');
        for j = 1:numel(out.migrated)
            try
                got(char(out.migrated{j}.get('base.id'))) = out.migrated{j};
            catch
            end
        end
        for j = 1:numel(changed)
            id = char(changed{j}.base.id);
            if isKey(got, id)
                replace{changedAt(j)} = got(id);
                report.referrers_retargeted = report.referrers_retargeted + 1;
            else
                % the referrer did not validate with the session time: it
                % and the anchors it names keep today's shape
                report.refused_invalid = report.refused_invalid + 1;
                for t = edgeIds(bodies{changedAt(j)}, 'time_reference_id')
                    if isKey(idMap, t{1}) && isKey(byId, t{1})
                        drop(byId(t{1})) = false;
                    end
                end
            end
        end
        % a folded id an unchanged referrer still names is not folded
        for k = find(drop)
            old = idOf(bodies{k});
            stillNamed = false;
            for j = 1:numel(changed)
                if ~isempty(replace{changedAt(j)}); continue; end
                if any(strcmp(allEdgeIds(bodies{changedAt(j)}), old))
                    stillNamed = true; break;
                end
            end
            if stillNamed
                drop(k) = false;
            end
        end
    end
    keepFolded = true(1, numel(report.folded_ids));
    for f = 1:numel(report.folded_ids)
        if isKey(byId, report.folded_ids(f).document_id) ...
                && ~drop(byId(report.folded_ids(f).document_id))
            keepFolded(f) = false;
            remove(idMap, report.folded_ids(f).document_id);
            report.session_anchors_folded = report.session_anchors_folded - 1;
            report = leave(report, 'session_anchor_referrer_refused');
        end
    end
    report.folded_ids = report.folded_ids(keepFolded);
end
% [migration reports folded ids]: the run's report lists each, with the id
% that replaced it (did2.convert.migrationReport 'folded')
for f = 1:numel(report.folded_ids)
    did2.convert.migrationReport('folded', report.folded_ids(f).document_id, ...
        report.folded_ids(f).class, report.folded_ids(f).replaced_by, report.folded_ids(f).reason);
end

% ---- write back -------------------------------------------------------------
for k = 1:n
    if ~isempty(replace{k})
        docs{k} = replace{k};
    end
end
docs = [reshape(docs(~drop), 1, []), added];
result.migrated = docs;
result = renameOutputs(result, idMap);
report.left_in_todays_shape = 0;
nSeveral = 0;
for k = 1:numel(docs)
    b = bodyOf(docs{k});
    c = classNameOf(b);
    if any(strcmp(c, {'relative_time_reference', 'absolute_time_reference'}))
        report.left_in_todays_shape = report.left_in_todays_shape + 1;
    end
    % [an interaction has one time]: how many statements still name several
    % (the single edge waits for this count to reach 0; an entity is not one)
    if ~strcmp(c, 'entity') && numel(unique(edgeIds(b, 'time_reference_id'))) > 1
        nSeveral = nSeveral + 1;
    end
end
report.interactions_naming_several_times = nSeveral;
if isfield(result, 'migration_report') && isstruct(result.migration_report) ...
        && ~isempty(report.folded_ids)
    result.migration_report.folded_ids = report.folded_ids;
    if isfield(result.migration_report, 'counts') && isstruct(result.migration_report.counts)
        result.migration_report.counts.folded_ids = numel(report.folded_ids);
    end
end
if isfield(result, 'summary') && isstruct(result.summary)
    result.summary.migrated_count = numel(docs);
end
result.time_model_fold = report;
end

% =============================================================================
% the plan of one reference
% =============================================================================

function [p, why] = planOf(b, byId, kinds, holder, bodies)
p = [];
why = '';
v = relValue(b);
id = idOf(b);
ref = firstOf(edgeIds(b, 'referent_id'));
refKind = '';
if ~isempty(ref) && isKey(byId, ref); refKind = kinds{byId(ref)}; end
rel = relationOf(v);
clk = clockOf(v);
s = cellOf(v, 'start');
p0 = struct('kind', '', 'id', id, 'frame', '', 'origin', '', 'owner', '', ...
    'seconds', [], 'dates', {{}}, 'zone', '', 'tolerance', toleranceOf(b), ...
    'held', false, 'sessionId', char(did2.schema.cache.sessionIdOf(b)), ...
    'created', createdOf(b), 'clock', clk);
if isempty(s)
    if ~strcmp(rel, 'intervalDuring'); why = 'relation_not_during'; return; end
    if ~isempty(clk); why = 'relation_with_clock'; return; end
    if isempty(ref); why = 'no_referent'; return; end
    p = p0;
    p.frame = ref;
    if any(strcmp(refKind, {'session', 'dataset'}))
        p.kind = 'session_time';
    elseif strcmp(refKind, 'epoch')
        p.kind = 'epoch_during';
    else
        p = []; why = 'during_referent_not_placed';
    end
    return;
end
if ~isempty(rel); why = 'relation_and_reading'; return; end
if strcmp(clk, 'dev_global_time')
    % [dev_global_time unit is measured]: not migrated until it is
    why = 'dev_global_time'; return;
end
cells = {s, cellOf(v, 'duration'), cellOf(v, 'end')};
for c = 1:numel(cells)
    if ~isempty(cells{c}) && ~plainCell(cells{c})
        why = 'cell_not_held'; return;
    end
end
t0 = double(s.seconds);
e = cellOf(v, 'end');
d = cellOf(v, 'duration');
t1 = [];
if ~isempty(e)
    t1 = double(e.seconds);
elseif ~isempty(d)
    t1 = t0 + double(d.seconds);
end
if ~isempty(d) && (t1 - t0) ~= double(d.seconds)
    % the view rebuilds the duration as end - start: only an exact one is
    % carried (lossless), else today's shape stays
    why = 'duration_not_exact'; return;
end
p = p0;
E = '';
if isKey(holder, id); E = holder(id); end
if strcmp(refKind, 'epoch')
    p.frame = ref;
elseif ~isempty(E)
    p.held = true;
    p.frame = E;
    if strcmp(refKind, 'device')
        p.owner = ref;
    elseif ~strcmp(ref, firstOf(edgeIds(bodies{byId(E)}, 'session_id')))
        % the view reads a held time with no owner as the epoch's session's:
        % any other referent would not read back
        p = []; why = 'held_referent_not_placed'; return;
    end
elseif any(strcmp(refKind, {'session', 'dataset'})) && any(strcmp(clk, {'exp_global_time', 'utc'}))
    p.frame = ref;
else
    p = []; why = 'referent_not_placed'; return;
end
switch clk
    case 'dev_local_time'
        if isempty(p.frame) || ~strcmp(kinds{byId(p.frame)}, 'epoch')
            p = []; why = 'device_clock_off_an_epoch'; return;
        end
        p.origin = p.frame;
        p.seconds = [t0, t1];
        p.kind = 'epoch_reading_seconds';
        if p.held; p.kind = 'extent_reading_seconds'; end
    case {'exp_global_time', 'utc'}
        zone = '';
        if strcmp(clk, 'utc'); zone = 'Z'; end
        [t0txt, ok0] = isoOfDatenum(t0, zone);
        t1txt = '';
        ok1 = true;
        if ~isempty(t1); [t1txt, ok1] = isoOfDatenum(t1, zone); end
        if ~ok0 || ~ok1
            p = []; why = 'datenum_not_exact'; return;
        end
        p.dates = {t0txt, t1txt};
        p.kind = 'epoch_reading_datetime';
        if p.held; p.kind = 'extent_reading_datetime'; end
        if any(strcmp(refKind, {'session', 'dataset'})); p.kind = 'session_reading_datetime'; end
    case 'dev_global_time'
        p = []; why = 'dev_global_time'; return;
    otherwise
        p = []; why = 'clock_not_placed'; return;
end
end

function t = buildTime(p, cache)
args = {'Frame', p.frame, 'Id', p.id, 'SessionId', p.sessionId, ...
    'CreationTimestamp', p.created, 'Validate', false, 'SchemaCache', cache};
if ~isempty(p.origin); args = [args, {'Origin', p.origin}]; end
if ~isempty(p.owner); args = [args, {'ClockOwner', p.owner}]; end
if ~isempty(p.tolerance); args = [args, {'ClockTolerance', p.tolerance}]; end
if ~isempty(p.seconds)
    args = [args, {'StartSeconds', p.seconds(1)}];
    if numel(p.seconds) > 1; args = [args, {'EndSeconds', p.seconds(2)}]; end
elseif ~isempty(p.dates)
    args = [args, {'StartDatetime', p.dates{1}}];
    if ~isempty(p.dates{2}); args = [args, {'EndDatetime', p.dates{2}}]; end
end
t = did2.build.timeReference(args{:});
end

function k = readingKey(p)
k = sprintf('%s|%s|%.17g|%.17g', p.frame, p.clock, p.seconds(1), p.seconds(end));
end

function [txt, ok] = isoOfDatenum(x, zone)
% a v1 datenum (days) as an ISO 8601 date-time to the microsecond: the day and
% the time of day written separately (the plan's section 2: never a full
% datestr with milliseconds), and read back as the same double, else not ok
txt = '';
ok = false;
if ~isscalar(x) || ~isfinite(x) || x < 1 || x >= 3652060
    return;
end
day = floor(x);
us = round((x - day) * 86400e6);
if us >= 86400e6
    day = day + 1;
    us = us - 86400e6;
end
dv = datevec(day);
txt = sprintf('%04d-%02d-%02dT%02d:%02d:%09.6f%s', dv(1), dv(2), dv(3), ...
    floor(us / 3.6e9), floor(mod(us, 3.6e9) / 6e7), mod(us, 6e7) / 1e6, zone);
r = did2.build.datetimeReading(struct('datetime', txt));
ok = r.ok && r.datenum == x;
end

function tf = plainCell(c)
% a today's cell the new cell holds whole: seconds, with source unit second
% and the same source value, not approximate, no tolerance (the view rebuilds
% exactly those)
tf = false;
if ~isstruct(c) || ~isscalar(c) || ~isfield(c, 'seconds') || ~isnumeric(c.seconds) ...
        || ~isscalar(c.seconds)
    return;
end
src = did2.build.sourceNumericField();
for f = reshape(fieldnames(c), 1, [])
    switch f{1}
        case 'seconds'
        case 'source_unit'
            [node, name] = termOf(c.source_unit);
            if ~(isempty(node) && isempty(name)) && ~strcmp(node, 'om:second-Time') ...
                    && ~(isempty(node) && strcmp(name, 'second'))
                return;
            end
        case {src, 'source_value', 'source_numeric'}
            sv = c.(f{1});
            if ~isempty(sv) && ~(isnumeric(sv) && isscalar(sv) && double(sv) == double(c.seconds))
                return;
            end
        case 'approximate'
            if ~isempty(c.approximate) && logical(c.approximate(1)); return; end
        case 'tolerance'
            if ~isempty(c.tolerance) && ~(isstruct(c.tolerance) && isempty(fieldnames(c.tolerance)))
                return;
            end
        otherwise
            return;
    end
end
tf = true;
end

function r = measureDevGlobal(r, v)
% [dev_global_time unit is measured]: the count and the value range, the
% readings as today's shape keeps them (v1's t0_t1, unchanged)
r.dev_global_time_references = r.dev_global_time_references + 1;
s = cellOf(v, 'start');
if isempty(s) || ~isfield(s, 'seconds') || ~isnumeric(s.seconds) || ~isscalar(s.seconds)
    return;
end
t0 = double(s.seconds);
t1 = [];
e = cellOf(v, 'end');
d = cellOf(v, 'duration');
if ~isempty(e) && isfield(e, 'seconds'); t1 = double(e.seconds);
elseif ~isempty(d) && isfield(d, 'seconds'); t1 = t0 + double(d.seconds); end
r.dev_global_time_start_min = min(r.dev_global_time_start_min, t0);
r.dev_global_time_start_max = max(r.dev_global_time_start_max, t0);
if ~isempty(t1)
    r.dev_global_time_end_min = min(r.dev_global_time_end_min, t1);
    r.dev_global_time_end_max = max(r.dev_global_time_end_max, t1);
end
% "about 700,000 means a datenum, small values mean seconds": a start between
% 1900 and 2100 read as a datenum (693962 .. 767011) is datenum-sized
if t0 >= 693962 && t0 <= 767011
    r.dev_global_time_datenum_sized = r.dev_global_time_datenum_sized + 1;
else
    r.dev_global_time_seconds_sized = r.dev_global_time_seconds_sized + 1;
end
end

function report = leave(report, why, n)
if nargin < 3; n = 1; end
if n <= 0; return; end
report.left_by_reason = bump(report.left_by_reason, why, n);
end

function s = bump(s, name, n)
if nargin < 3; n = 1; end
name = matlab.lang.makeValidName(name);
if isfield(s, name)
    s.(name) = s.(name) + n;
else
    s.(name) = n;
end
end

function f = frameOfSessionTime(sessionTimeOf, id)
f = '';
ks = keys(sessionTimeOf);
for k = 1:numel(ks)
    if strcmp(sessionTimeOf(ks{k}), id)
        f = ks{k};
        return;
    end
end
end

% =============================================================================
% edges and the round-trip bookkeeping
% =============================================================================

function [b, hit] = retarget(b, idMap)
hit = false;
if ~isfield(b, 'depends_on') || isempty(b.depends_on) || ~isstruct(b.depends_on)
    return;
end
d = reshape(b.depends_on, 1, []);
key = 'document_id';
if ~isfield(d, key); key = 'value'; end
if ~isfield(d, key); return; end
keep = true(1, numel(d));
seen = {};
for j = 1:numel(d)
    v = char(d(j).(key));
    if isKey(idMap, v)
        d(j).(key) = idMap(v);
        hit = true;
    end
    pair = [char(d(j).name) char(0) char(d(j).(key))];
    if any(strcmp(seen, pair)) && hit
        keep(j) = false;
    end
    seen{end+1} = pair; %#ok<AGROW>
end
if hit
    b.depends_on = d(keep);
end
end

function result = renameOutputs(result, idMap)
if idMap.Count == 0
    return;
end
for f = {'source_outputs', 'batch_pass_outputs'}
    if ~isfield(result, f{1}) || ~isstruct(result.(f{1})) || ~isfield(result.(f{1}), 'output_ids')
        continue;
    end
    rows = result.(f{1});
    for r = 1:numel(rows)
        o = rows(r).output_ids;
        if ischar(o); o = {o}; end
        hit = false;
        for j = 1:numel(o)
            if isKey(idMap, o{j}); o{j} = idMap(o{j}); hit = true; end
        end
        if hit
            rows(r).output_ids = unique(o, 'stable');
        end
    end
    result.(f{1}) = rows;
end
end

% =============================================================================
% small readers
% =============================================================================

function b = bodyOf(d)
if isa(d, 'did2.document')
    b = d.toStruct();
else
    b = d;
end
end

function c = classNameOf(b)
c = '';
if isstruct(b) && isscalar(b) && isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    c = char(b.document_class.class_name);
end
end

function id = idOf(b)
id = '';
if isstruct(b) && isscalar(b) && isfield(b, 'base') && isstruct(b.base) && isfield(b.base, 'id')
    id = char(b.base.id);
end
end

function t = createdOf(b)
t = '';
if isstruct(b) && isfield(b, 'base') && isstruct(b.base)
    for f = {'creation_timestamp', 'datestamp'}
        if isfield(b.base, f{1}) && ~isempty(b.base.(f{1}))
            t = char(b.base.(f{1}));
            return;
        end
    end
end
end

function v = relValue(b)
v = struct();
if isfield(b, 'relative_time_reference') && isstruct(b.relative_time_reference) ...
        && isscalar(b.relative_time_reference) && isfield(b.relative_time_reference, 'value') ...
        && isstruct(b.relative_time_reference.value)
    v = b.relative_time_reference.value;
end
end

function t = toleranceOf(b)
t = [];
if isfield(b, 'time_reference') && isstruct(b.time_reference) && isscalar(b.time_reference) ...
        && isfield(b.time_reference, 'clock_tolerance')
    c = b.time_reference.clock_tolerance;
    if isstruct(c) && isfield(c, 'seconds') && isnumeric(c.seconds) && isscalar(c.seconds)
        t = double(c.seconds);
    elseif isnumeric(c) && isscalar(c)
        t = double(c);
    end
end
end

function c = cellOf(v, name)
c = [];
if isstruct(v) && isfield(v, name) && isstruct(v.(name)) && isscalar(v.(name)) ...
        && ~isempty(fieldnames(v.(name)))
    c = v.(name);
    if isfield(c, 'seconds') && isempty(c.seconds)
        c = [];
    end
end
end

function h = clockOf(v)
h = '';
if isstruct(v) && isfield(v, 'clock') && ~isempty(v.clock)
    [node, name] = termOf(v.clock);
    if ~isempty(node) || ~isempty(name)
        h = char(did2.build.vocabularyHandle('clock', struct('node', node, 'name', name)));
    end
end
end

function r = relationOf(v)
r = '';
if isstruct(v) && isfield(v, 'relation') && ~isempty(v.relation)
    [node, name] = termOf(v.relation);
    if endsWith(node, 'intervalDuring') || strcmp(name, 'intervalDuring')
        r = 'intervalDuring';
    elseif ~isempty(name)
        r = name;
    else
        r = node;
    end
end
end

function [node, name] = termOf(t)
node = '';
name = '';
if isstruct(t) && isscalar(t)
    if isfield(t, 'node'); node = char(t.node); end
    if isfield(t, 'name'); name = char(t.name); end
elseif ischar(t) || (isstring(t) && isscalar(t))
    name = char(t);
end
end

function k = entityKind(b)
k = '';
if isstruct(b) && isscalar(b) && isfield(b, 'entity') && isstruct(b.entity) && isscalar(b.entity) ...
        && isfield(b.entity, 'type') && ~isempty(b.entity.type)
    try
        k = char(did2.build.vocabularyHandle('entity_type', b.entity.type));
    catch
        k = '';
    end
end
end

function v = firstOf(c)
v = '';
if ~isempty(c); v = c{1}; end
end

function ids = edgeIds(b, name)
ids = {};
if ~isstruct(b) || ~isfield(b, 'depends_on') || isempty(b.depends_on)
    return;
end
d = b.depends_on;
if isstruct(d)
    d = num2cell(reshape(d, 1, []));
end
for k = 1:numel(d)
    if isstruct(d{k}) && isfield(d{k}, 'name') && strcmp(char(d{k}.name), name)
        v = '';
        if isfield(d{k}, 'document_id'); v = d{k}.document_id;
        elseif isfield(d{k}, 'value'); v = d{k}.value; end
        if ~isempty(v); ids{end+1} = char(v); end %#ok<AGROW>
    end
end
end

function ids = allEdgeIds(b)
ids = {};
if ~isstruct(b) || ~isfield(b, 'depends_on') || isempty(b.depends_on) || ~isstruct(b.depends_on)
    return;
end
d = reshape(b.depends_on, 1, []);
for k = 1:numel(d)
    v = '';
    if isfield(d(k), 'document_id'); v = d(k).document_id;
    elseif isfield(d(k), 'value'); v = d(k).value; end
    if ~isempty(v); ids{end+1} = char(v); end %#ok<AGROW>
end
end
