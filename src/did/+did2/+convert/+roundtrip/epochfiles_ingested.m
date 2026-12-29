function [v1, spec] = epochfiles_ingested(bodies, ctx)
%EPOCHFILES_INGESTED Rebuild a v1 `epochfiles_ingested` from what the
%   migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.epochfiles_ingested(BODIES) and
%   (BODIES, CTX). V1 is the manifest in NDI's v1 shape (epochfiles_ingested.json
%   + base.json at the locked NDI-matlab `main`, 3cb19a8, as
%   +ndi/+file/navigator.m writes it: epoch_id, files, epochprobemap and the
%   filenavigator_id edge). BODIES is one of:
%
%   THE PASS-1 PASSTHROUGH, one `epochfiles_ingested` document as v1_to_v2
%   padded and stamped it: the document itself, its session edge read back into
%   base.session_id and its creation_timestamp into base.datestamp.
%
%   THE BATCH PASS'S MANIFEST, one `ingestion_manifest`: did2.convert.
%   resolveEpochProbemap renames the manifest once every probe-map row has a
%   home, keeping its id, and decomposes the probe map into statements (see
%   private/manifestProbemap). CTX, the index of the final batch the
%   whole-batch round trip hands an inverse ([whole-batch round trip], Jess
%   Haley, 2026-10-27), is where those statements are read:
%
%     base.id, session_id, datestamp   the manifest's (rebuildBase)
%     base.name                        '' (v2 writes none)
%     depends_on filenavigator_id      its epoch_file_pattern_id (the v1
%                                      filenavigator keeps its id)
%     epochfiles_ingested.epoch_id     its epoch_id entity's local_identifier
%     epochfiles_ingested.files        its files, verbatim
%     epochfiles_ingested.epochprobemap  rebuilt from the batch
%                                      (private/manifestProbemap); a probe
%                                      the v1 map lists in several rows is
%                                      one row per system, compared as the
%                                      same probe and the same ordered
%                                      channel list (spec.same,
%                                      private/sameProbemapSeveralRows;
%                                      [probe in several rows is one
%                                      wiring], Jess Haley, 2026-11-03)
%
%   THE RETIRED SOURCE, the documents did2.convert.resolveEpochProbemap made
%   of an epochfiles_ingested it RETIRED (Decided by Jess Haley, 2026-12-29
%   [ingested epochs keep their source files]: no ingestion_manifest is
%   written, and the original files are by-location bodies of the epoch),
%   as the whole-batch round trip finds them from the pass's record (the
%   bodies of its files in v1 order, its epoch entity and its rig's
%   device): read back into the manifest's shape (private/retiredManifest)
%   and rebuilt as a manifest is. Its base.id cannot be rebuilt (released:
%   Proposed, not decided, [a rebuilt document may lose its id] applied to
%   epochfiles_ingested; did2.convert.roundtrip.wholeBatch).
%
%   With no CTX the epoch string and the probe map cannot be read, and say so
%   (unplaced). Anything else is unplaced.
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.epochfiles_ingested,
%            did2.convert.resolveEpochProbemap.

arguments
    bodies cell
    ctx = []
end

CLASS = 'epochfiles_ingested';
spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), CLASS)
    v1 = undoOutbound(bodies{1});
    return;
end
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), 'ingestion_manifest')
    m = bodies{1};
    [v1, spec] = fromManifest(m, rebuildBase(m), ownBlockOf(m, 'ingestion_manifest'), ctx, spec);
    return;
end
if ~isempty(bodies) && ~any(ismember(cellfun(@classNameOf, bodies, 'UniformOutput', false), ...
        {CLASS, 'ingestion_manifest'}))
    % THE RETIRED SOURCE: its bodies, epoch and rig device
    [m, base, blk, why] = retiredManifest(bodies);
    if ~isempty(m)
        [v1, spec] = fromManifest(m, base, blk, ctx, spec);
        spec.unplaced = [spec.unplaced, why];
        return;
    end
    spec.unplaced = [spec.unplaced, why];
    return;
end
for k = 1:numel(bodies)
    spec.unplaced{end+1} = sprintf(['emitted document %d (%s) is neither the pass-1 ' ...
        'passthrough nor its ingestion_manifest'], k, classNameOf(bodies{k}));
end
if isempty(bodies)
    spec.unplaced{end+1} = 'nothing was emitted';
end
end

function [v1, spec] = fromManifest(m, base, blk, ctx, spec)
% the v1 document rebuilt from a manifest M (stored, or read back from a
% retired source's documents), its v1 base block BASE and its file list
% block BLK
CLASS = 'epochfiles_ingested';
v1 = struct();
    nav = {};
    if ~isempty(edgeIds(m, 'acquisition_system_id'))
        % the manifest names its rig's device (no configuration file pattern
        % names it, [configuration shape removed], 2026-12-15)
        % ([clock alignment edge names] (2)); the v1 navigator's id is its
        % probe-map format assertion's ([rig v1 ids by own file; syncgraph
        % rebuilt] (1)), the device's assertion in a probe list or stimulus
        % trigger times format (private/rigNavigatorOf)
        nav = {rigNavigatorOf(edgeIds(m, 'acquisition_system_id'), ctx)};
    end
    if isempty(nav); nav = {''}; end
    spec.unplaced = [spec.unplaced, others(blk, {'files', 'file_paths'}, 'ingestion_manifest')];
    [pm, why, epochString, deferredRows] = manifestProbemap(m, ctx);
    % the file list, under `file_paths` (v1's leading 'epochid://<epoch_id>'
    % entry dropped, so rebuilt from the epoch string) or `files` (as v1 held
    % it): [manifest file list is file_paths], Jess Haley, 2026-12-01
    % A manifest written with `file_paths` and no path (v1's list held only
    % the 'epochid://' entry) has an empty `file_paths`, which the builder
    % leaves out, so the leading entry is rebuilt whenever `files` is not
    % stated: every v1 epochfiles_ingested list starts with it
    % (ndi.file.navigator ingest).
    if isstruct(blk) && isfield(blk, 'files') && ~isempty(blk.files)
        files = asColumn(blk.files);
    else
        paths = {};
        if isstruct(blk) && isfield(blk, 'file_paths')
            paths = asColumn(blk.file_paths);
        end
        files = [{['epochid://' char(epochString)]}; paths];
    end
    spec.unplaced = [spec.unplaced, why];
    % [no observes relation in v2] (Jess Haley, 2026-11-26): a wiring row of
    % a device whose subject the batch does not hold has its subjectstring
    % written by NDI's second pass (private/manifestProbemap); the map is
    % DEFERRED when it is the v1 one but for those subjectstrings
    if ~isempty(deferredRows)
        spec.deferred = struct('path', 'epochfiles_ingested.epochprobemap', ...
            'pass', 'second_pass', 'fn', @sameProbemapDeferredSubjects, ...
            'why', sprintf(['%d probe-map row(s) rebuilt from a wiring relation take ' ...
            'their subjectstring from the element''s v1 subject_id, which NDI''s ' ...
            'second pass reads ([no observes relation in v2], Jess Haley, ' ...
            '2026-11-26)'], numel(deferredRows)));
    end
    % a probe listed in several rows comes back as one row per system, the
    % NDI-equivalent form; compared as the same probe and the same ordered
    % channel list, for those rows only (private/sameProbemapSeveralRows)
    spec.same(end+1) = struct('path', 'epochfiles_ingested.epochprobemap', ...
        'fn', @sameProbemapSeveralRows, ...
        'why', ['a probe listed in several rows of one probe map is one row per ' ...
        'acquisition system holding its rows'' channels in row order, the probe ' ...
        'and channels NDI reads ([probe in several rows is one wiring], Jess ' ...
        'Haley, 2026-11-03); its rows are compared as an unordered set, as NDI ' ...
        'finds a probe''s rows by name, reference and type ([probe map rows ' ...
        'compared as a set], Jess Haley, 2026-11-09)']);
    v1.document_class = struct('class_name', CLASS);
    v1.depends_on = struct('name', 'filenavigator_id', 'value', nav{1});
    v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
        'datestamp', base.datestamp);
    v1.epochfiles_ingested = struct('epoch_id', epochString, 'files', {files}, ...
        'epochprobemap', pm);
end

function c = asColumn(v)
% a file list as a column cellstr (jsondecode's column); {} when empty
if isempty(v)
    c = {};
    return;
end
if ischar(v) || (isstring(v) && isscalar(v))
    v = {char(v)};
end
c = reshape(cellstr(v), [], 1);
end
