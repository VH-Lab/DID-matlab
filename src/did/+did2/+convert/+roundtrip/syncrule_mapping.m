function [v1, spec] = syncrule_mapping(bodies, ctx)
%SYNCRULE_MAPPING Rebuild a v1 `syncrule_mapping` from its fold.
%
%   [V1, SPEC] = did2.convert.roundtrip.syncrule_mapping(BODIES). V1 is the
%   mapping in NDI's v1 shape (syncrule_mapping.json + base.json at the locked
%   NDI-matlab `main`, 3cb19a8, as +ndi/+time/syncgraph.m ingest writes it).
%
%   Pass 1 carries every v1 mapping whole (carry-036); did2.convert.roundtrip.
%   check compares a carry itself and never calls this inverse. This inverts
%   the FOLD did2.convert.epochMint makes ([device clocks on one epoch] (3)):
%   BODIES holds the `clock_alignment` and the documents its two ends are read
%   back from:
%
%     base.id, session_id, datestamp   the clock_alignment (rebuildBase)
%     depends_on syncgraph_id          its clock_alignment_policy_id
%     depends_on syncrule_id           its clock_alignment_configuration_id
%     syncrule_mapping.cost            its cost
%     syncrule_mapping.mapping         its polynomial coefficients
%     epochnode_a / _b, from the relative_time_reference its input_id /
%     output_id names:
%       epoch_clock, t0_t1             the reference's clock, and [start,
%                                      start + duration] in seconds
%       objectname                     the acquisition_system the reference
%                                      is on (its referent): its name
%       objectclass                    that system's software entity: its
%                                      local_identifier before any '@'
%       epoch_id, epoch_session_id     the epoch entity whose time_reference_id
%                                      names the reference: its
%                                      local_identifier and its session
%       epochprobemap                  the epoch's manifest: the v1
%                                      epochfiles_ingested of that session and
%                                      epoch read by the system's file navigator
%                                      (its epoch_file_pattern_id); a probe
%                                      listed in several rows is compared as
%                                      its merged row (spec.same,
%                                      private/sameProbemapSeveralRows)
%
%   base.name is not rebuilt (v2 writes none; the fold takes only an empty
%   one); `files` is not rebuilt (the fold takes only one that lists no file).
%   Any other document in BODIES, or a missing one, is unplaced.
%
%   IN THE WHOLE BATCH. The documents the ends are read from are not ones the
%   mapping became: epochMint mints the references, and the epoch, the
%   systems and the manifest come from other sources. The whole-batch round
%   trip ([whole-batch round trip], Jess Haley, 2026-10-27) passes CTX, the
%   index of the final batch (private/batchContext); they are then read from
%   it, and only BODIES' own documents must each have a role. By then the
%   manifest may be the `ingestion_manifest` did2.convert.resolveEpochProbemap
%   renamed it to; its probe map is read back from the batch
%   (private/manifestProbemap).
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.syncrule_mapping, did2.convert.epochMint.

arguments
    bodies cell
    ctx = []
end

spec = emptySpec();
v1 = struct();
nOwn = numel(bodies);
used = false(1, nOwn);
ca = [];
for k = 1:nOwn
    if strcmp(classNameOf(bodies{k}), 'clock_alignment')
        if isempty(ca)
            ca = bodies{k};
            used(k) = true;
        end
    end
end
if isempty(ca)
    spec.unplaced{end+1} = 'no clock_alignment was emitted';
    return;
end
[base, ~] = rebuildBase(ca);
if ~isempty(ctx)
    bodies = [bodies, endDocs(ca, ctx)];
    used = [used, false(1, numel(bodies) - nOwn)];
end

coeffs = getIn(kindCellOf(ca, 'polynomial'), 'coefficients');
if isempty(coeffs)
    coeffs = getIn(did2.document.blockOf(ca, 'clock_alignment'), 'value', 'coefficients');
end
coeffs = coefficientVector(coeffs);
cost = getIn(did2.document.blockOf(ca, 'clock_alignment'), 'cost');
if isempty(cost)
    % [field meanings batch 2] (3) (did-schema did_v2_go_forward_class_audit.md,
    % Jess Haley, 2026-12-11): `cost` leaves `clock_alignment`, "the v1
    % rebuild writes 1" (NDI's filematch and filefind rules fix it at 1)
    cost = 1;
end

blk = struct();
blk.cost = cost;
blk.mapping = reshape(double(coeffs), [], 1);   % jsondecode's column
ends = {'input_id', 'epochnode_a'; 'output_id', 'epochnode_b'};
for e = 1:size(ends, 1)
    [node, used, why, nDeferred] = endpoint(bodies, used, firstId(ca, ends{e, 1}), base.session_id, ctx);
    if ~isempty(why)
        spec.unplaced{end+1} = sprintf('%s: %s', ends{e, 2}, why);
    end
    blk.(ends{e, 2}) = node;
    % [no observes relation in v2] (Jess Haley, 2026-11-26): the rows whose
    % element's subject NDI's second pass reads (private/manifestProbemap)
    if nDeferred > 0
        d = struct('path', ['syncrule_mapping.' ends{e, 2} '.epochprobemap'], ...
            'pass', 'second_pass', 'fn', @sameProbemapDeferredSubjects, ...
            'why', sprintf(['%d probe-map row(s) rebuilt from a wiring relation take ' ...
            'their subjectstring from the element''s v1 subject_id, which NDI''s ' ...
            'second pass reads ([no observes relation in v2], Jess Haley, ' ...
            '2026-11-26)'], nDeferred));
        if isfield(spec, 'deferred')
            spec.deferred(end+1) = d;
        else
            spec.deferred = d;
        end
    end
end
% a probe the v1 map lists in several rows comes back as one row per system
% (manifestProbemap), compared as the same probe and the same ordered channel
% list ([probe in several rows is one wiring], Jess Haley, 2026-11-03;
% private/sameProbemapSeveralRows), at both ends
for e = 1:size(ends, 1)
    spec.same(end+1) = struct('path', ['syncrule_mapping.' ends{e, 2} '.epochprobemap'], ...
        'fn', @sameProbemapSeveralRows, ...
        'why', ['a probe listed in several rows of one probe map is one row per ' ...
        'acquisition system holding its rows'' channels in row order ([probe in ' ...
        'several rows is one wiring], Jess Haley, 2026-11-03)']);
end
for k = find(~used(1:nOwn))
    spec.unplaced{end+1} = sprintf('emitted document %d (%s) has no role in the mapping', ...
        k, classNameOf(bodies{k}));
end

v1.document_class = struct('class_name', 'syncrule_mapping');
% Once rigs are stated the alignment names its device relation
% (`device_alignment_id`, [clock alignment edge names] (1)): that relation's id
% is its v1 rule's for a filefind rule and a filematch rule's first pair
% (did2.convert.rigAlignments); the v1 syncgraph keeps no id ([rig v1 ids by
% own file; syncgraph rebuilt] (2)), so syncgraph_id is not rebuilt.
ruleId = firstId(ca, 'clock_alignment_configuration_id');
if isempty(ruleId)
    ruleId = firstId(ca, 'device_alignment_id');
end
v1.depends_on = struct('name', {'syncgraph_id', 'syncrule_id'}, ...
    'value', {firstId(ca, 'clock_alignment_policy_id'), ruleId});
v1.base = struct('id', base.id, 'session_id', base.session_id, ...
    'datestamp', base.datestamp);
v1.syncrule_mapping = blk;
end

% ===================== helpers =========================================

function [node, used, why, nDeferred] = endpoint(bodies, used, refId, sessionId, ctx)
%ENDPOINT One epochnode, read back from the reference REFID and the documents
%   it is tied to; WHY says what could not be read ('' when all of it was).
%   NDEFERRED is the number of its probe map's rows whose subjectstring is
%   deferred to NDI's second pass (private/manifestProbemap).
node = struct('epoch_id', '', 'epoch_session_id', '', 'epochprobemap', '', ...
    'epoch_clock', '', 't0_t1', [], 'objectname', '', 'objectclass', '');
why = '';
nDeferred = 0;
[ref, i] = withId(bodies, refId);
if isempty(ref)
    why = 'its relative_time_reference is not among the documents';
    return;
end
used(i) = true;
node.epoch_clock = clockText(getIn(ref, 'relative_time_reference', 'value', 'clock'));   % by node first [clock terms get nodes]
t0 = numberOf(getIn(ref, 'relative_time_reference', 'value', 'start', 'seconds'));
dt = numberOf(getIn(ref, 'relative_time_reference', 'value', 'duration', 'seconds'));
if isempty(t0) || isempty(dt)
    why = 'its reference states no start or duration in seconds';
else
    node.t0_t1 = [t0; t0 + dt];
end

% the epoch holding the reference
epoch = [];
for k = 1:numel(bodies)
    if isEntityOfType(bodies{k}, 'epoch') && any(strcmp(edgeIds(bodies{k}, 'time_reference_id'), refId))
        epoch = bodies{k};
        used(k) = true;
        break;
    end
end
if isempty(epoch)
    % the time model's schema (did-schema #306; [times are linked from the
    % time, not the epoch], Jess Haley, 2026-12-02): the epoch names no time;
    % the endpoint's time names its epoch by frame_id (did2.convert.epochTime)
    fr = edgeIds(ref, 'frame_id');
    if isscalar(fr)
        [e, ie] = withId(bodies, fr{1});
        if ~isempty(e) && isEntityOfType(e, 'epoch')
            epoch = e;
            used(ie) = true;
        end
    end
end
if isempty(epoch)
    why = 'no epoch entity holds its reference';
else
    node.epoch_id = fieldText(did2.document.blockOf(epoch, 'entity'), 'local_identifier');
    node.epoch_session_id = char(did2.convert.sessionOf(epoch));
end

% the acquisition system the reference is on, and its software. The referent
% is the rig's device entity (Jess Haley 2026-11-19 [a rig's clock belongs to
% its device], did-schema docs/plans/did_v2_standing_wiring_plan.md), the
% acquisition_system naming it by `device_id`; or, in a batch migrated before,
% the acquisition_system itself (rigSystem reads both)
sysIds = edgeIds(ref, 'referent_id');
sys = [];
i = 0;
iDev = 0;
if ~isempty(sysIds)
    [sys, ~, i, iDev] = rigSystem(sysIds{1}, bodies, []);
end
if isempty(sys) || i == 0
    % the time model: the clock's owner is the rig's device (clock_owner_id,
    % did2.convert.epochTime 'Owner'), which a view of the time may not have
    % made its referent
    own = edgeIds(ref, 'clock_owner_id');
    if ~isempty(own)
        [sys, ~, i, iDev] = rigSystem(own{1}, bodies, []);
    end
end
if isempty(sys) || i == 0
    why = 'its referent acquisition_system is not among the documents';
    return;
end
used(i) = true;
if iDev > 0; used(iDev) = true; end
node.objectname = fieldText(did2.document.blockOf(sys, classNameOf(sys)), 'name');
if isempty(node.objectname)
    node.objectname = fieldText(baseBlockOf(sys), 'name');
end
swIds = edgeIds(sys, 'software_id');
if ~isempty(swIds)
    [sw, i] = withId(bodies, swIds{1});
    if ~isempty(sw)
        used(i) = true;
        node.objectclass = regexprep(fieldText(did2.document.blockOf(sw, 'entity'), 'local_identifier'), '@.*$', '');
    end
end

% the epoch's manifest, read by the system's file navigator: the v1
% epochfiles_ingested, or the ingestion_manifest the batch pass renamed it to
navIds = edgeIds(sys, 'epoch_file_pattern_id');
manifestEdge = 'epoch_file_pattern_id';
if isempty(navIds) && strcmp(classNameOf(sys), 'entity')
    % once rigs are stated a manifest names the rig's device
    % (`acquisition_system_id`, [clock alignment edge names] (2))
    navIds = {char(did2.document.idOf(sys))};
    manifestEdge = 'acquisition_system_id';
end
for k = 1:numel(bodies)
    b = bodies{k};
    if isempty(navIds); break; end
    switch classNameOf(b)
        case 'epochfiles_ingested'
            if strcmp(fieldText(getIn(b, 'epochfiles_ingested'), 'epoch_id'), node.epoch_id) ...
                    && strcmp(char(did2.convert.sessionOf(b)), char(sessionId)) ...
                    && (any(strcmp(edgeIds(b, 'filenavigator_id'), navIds{1})) ...
                        || namesStatedNavigator(b, navIds{1}, bodies, ctx))
                node.epochprobemap = fieldText(b.epochfiles_ingested, 'epochprobemap');
                used(k) = true;
                break;
            end
        case 'ingestion_manifest'
            if ~isempty(epoch) && any(strcmp(edgeIds(b, 'epoch_id'), char(did2.document.idOf(epoch)))) ...
                    && any(strcmp(edgeIds(b, manifestEdge), navIds{1}))
                [pm, bad, ~, deferredRows] = manifestProbemap(b, ctx);
                node.epochprobemap = pm;
                nDeferred = numel(deferredRows);
                if ~isempty(bad)
                    why = strjoin(bad, '; ');
                end
                used(k) = true;
                break;
            end
    end
end
end

function docs = endDocs(ca, ctx)
%ENDDOCS From the batch: the two references the clock_alignment names, the
%   epochs holding them, the acquisition systems they are on, those systems'
%   software, and the manifests those systems' file patterns read.
docs = {};
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
refIds = [edgeIds(ca, 'input_id'), edgeIds(ca, 'output_id')];
for r = 1:numel(refIds)
    ref = ctxDoc(ctx, refIds{r});
    [docs, seen] = addDoc(docs, seen, ref);
    epochIds = {};
    epochStrings = {};
    holders = {};
    for k = ctxReferrers(ctx, refIds{r})
        holders{end+1} = ctx.docs{k}; %#ok<AGROW>
    end
    if ~isempty(ref)
        % the time model ([times are linked from the time, not the epoch]):
        % the endpoint's time names its epoch by frame_id
        for f = edgeIds(ref, 'frame_id')
            holders{end+1} = ctxDoc(ctx, f{1}); %#ok<AGROW>
        end
    end
    for k = 1:numel(holders)
        h = holders{k};
        if ~isempty(h) && isEntityOfType(h, 'epoch') && ~any(strcmp(epochIds, char(did2.document.idOf(h))))
            [docs, seen] = addDoc(docs, seen, h);
            epochIds{end+1} = char(did2.document.idOf(h)); %#ok<AGROW>
            epochStrings{end+1} = fieldText(did2.document.blockOf(h, 'entity'), 'local_identifier'); %#ok<AGROW>
        end
    end
    % the renamed manifests name their epoch
    for e = 1:numel(epochIds)
        for k = ctxReferrers(ctx, epochIds{e})
            if strcmp(classNameOf(ctx.docs{k}), 'ingestion_manifest')
                [docs, seen] = addDoc(docs, seen, ctx.docs{k});
            end
        end
    end
    if isempty(ref); continue; end
    % today's referent, or the time model's clock owner (the rig's device)
    sysIds = [edgeIds(ref, 'referent_id'), edgeIds(ref, 'clock_owner_id')];
    for s = 1:numel(sysIds)
        % the rig's device and the acquisition_system naming it, or the
        % system itself (a batch migrated before the device; rigSystem)
        ref0 = ctxDoc(ctx, sysIds{s});
        sys = rigSystem(sysIds{s}, {}, ctx);
        if ~isempty(ref0) && ~did2.convert.isAcquisitionConfiguration(classNameOf(ref0))
            [docs, seen] = addDoc(docs, seen, ref0);
        end
        [docs, seen] = addDoc(docs, seen, sys);
        if isempty(sys); continue; end
        if isEntityOfType(sys, 'device')
            % a stated rig ([DAQ setup is statements about the rig], Jess
            % Haley, 2026-12-10): the device is the system (rigSystem), and
            % its navigator's id went to the format assertion of its
            % probe-map file ([rig v1 ids by own file; syncgraph rebuilt]
            % (1)), which a manifest not renamed still names by
            % `filenavigator_id`. The configuration's
            % `epoch_file_pattern_id`, read below, is gone with that shape
            % (2026-12-15 [configuration shape removed]).
            [docs, seen] = statedRigManifests(docs, seen, sysIds{s}, epochStrings, ctx);
            continue;
        end
        sw = edgeIds(sys, 'software_id');
        for w = 1:numel(sw)
            [docs, seen] = addDoc(docs, seen, ctxDoc(ctx, sw{w}));
        end
        % a manifest not renamed names its epoch by string only
        navs = edgeIds(sys, 'epoch_file_pattern_id');
        for n = 1:numel(navs)
            for k = ctxReferrers(ctx, navs{n})
                b = ctx.docs{k};
                if strcmp(classNameOf(b), 'epochfiles_ingested') ...
                        && any(strcmp(fieldText(getIn(b, 'epochfiles_ingested'), 'epoch_id'), epochStrings))
                    [docs, seen] = addDoc(docs, seen, b);
                end
            end
        end
    end
end
end

function tf = namesStatedNavigator(b, devId, bodies, ctx)
% the v1 epochfiles_ingested B names, by `filenavigator_id`, the format
% assertion about the stated rig's device DEVID that its navigator's id went
% to ([rig v1 ids by own file; syncgraph rebuilt] (1)); looked for in BODIES,
% then in CTX
tf = false;
for nav = edgeIds(b, 'filenavigator_id')
    a = withId(bodies, nav{1});
    if isempty(a) && isstruct(ctx) && ~isempty(ctx)
        a = ctxDoc(ctx, nav{1});
    end
    if ~isempty(a) && strcmp(classNameOf(a), 'assertion') && any(strcmp(edgeIds(a, 'entity_id'), devId))
        tf = true;
        return;
    end
end
end

function [docs, seen] = statedRigManifests(docs, seen, devId, epochStrings, ctx)
% the v1 epochfiles_ingested of the epochs EPOCHSTRINGS that name, by
% `filenavigator_id`, an assertion about the rig's device DEVID
for a = ctxReferrers(ctx, devId)
    asr = ctx.docs{a};
    if ~strcmp(classNameOf(asr), 'assertion') || ~any(strcmp(edgeIds(asr, 'entity_id'), devId))
        continue;
    end
    for k = ctxReferrers(ctx, char(did2.document.idOf(asr)))
        b = ctx.docs{k};
        if strcmp(classNameOf(b), 'epochfiles_ingested') ...
                && any(strcmp(fieldText(getIn(b, 'epochfiles_ingested'), 'epoch_id'), epochStrings))
            [docs, seen] = addDoc(docs, seen, b);
        end
    end
end
end

function [docs, seen] = addDoc(docs, seen, b)
if isempty(b) || isempty(did2.document.idOf(b))
    return;
end
id = char(did2.document.idOf(b));
if isKey(seen, id)
    return;
end
seen(id) = true;
docs{end+1} = b;
end

function [b, idx] = withId(bodies, id)
b = [];
idx = 0;
for k = 1:numel(bodies)
    if ~isempty(did2.document.idOf(bodies{k})) ...
            && strcmp(char(did2.document.idOf(bodies{k})), char(id))
        b = bodies{k};
        idx = k;
        return;
    end
end
end

function id = firstId(body, name)
ids = edgeIds(body, name);
id = '';
if ~isempty(ids); id = ids{1}; end
end

function c = coefficientVector(coeffs)
%COEFFICIENTVECTOR The mapping's coefficients, highest power first.
%   [a coefficient entry names its power] (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11): "the v1 rebuild
%   orders the entries by power, highest first". A matrix (the shape before)
%   is read as it is.
c = coeffs;
if iscell(coeffs)
    coeffs = [coeffs{:}];
end
if ~isstruct(coeffs) || ~isfield(coeffs, 'numeric') || ~isfield(coeffs, 'power')
    return;
end
p = arrayfun(@(e) double(e.power), coeffs);
v = arrayfun(@(e) double(e.numeric), coeffs);
[~, order] = sort(p, 'descend');
c = v(order);
end
