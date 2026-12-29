function [m, base, blk, why] = retiredManifest(docs)
%RETIREDMANIFEST The manifest a retired epochfiles_ingested would have been,
%   read back from the documents the migration made of it, for the round trip.
%
%   [M, BASE, BLK, WHY] = retiredManifest(DOCS). DOCS are the documents
%   did2.convert.resolveEpochProbemap recorded for one RETIRED v1
%   `epochfiles_ingested` (RESULT.batch_pass_outputs, pass
%   'did2.convert.resolveEpochProbemap'): its output_ids, the by-location
%   bodies of its original files in the order the v1 list named them (with
%   no file, the statements of its rows), and its context_ids, its epoch
%   entity and its rig's device entity.
%
%   WHY. Decided by Jess Haley, 2026-12-29 [ingested epochs keep their source
%   files] (did-schema docs/plans/did_v2_go_forward_class_audit.md): an
%   ingested epoch keeps every original file as a by-location body, which
%   lets `ingestion_manifest` retire ([files belong to the data they hold],
%   2026-12-27), so the migration writes no manifest. What a manifest held is
%   on those documents: the paths (each body's recorded location), the
%   session and creation timestamp (the bodies', which the migration gives
%   the v1 document's), the epoch (the epoch entity) and the rig (the
%   device). This puts them back in the shape the manifest inverses already
%   read (did2.convert.roundtrip.epochfiles_ingested, and the probe map that
%   private/manifestProbemap rebuilds from the batch), so the v1 document is
%   rebuilt from what v2 stores. Nothing here is written to any database.
%
%   M is a struct with the manifest's class name ('ingestion_manifest'), an
%   empty id (the v1 id is released: Proposed, not decided, [a rebuilt
%   document may lose its id] applied to epochfiles_ingested) and its two
%   edges, acquisition_system_id and epoch_id; BASE its v1 base block (id '',
%   session_id, datestamp); BLK its file list ({file_paths}). With no single
%   epoch and device among DOCS, or nothing to read the session from, M is []
%   and WHY says why.
%
%   See also did2.convert.roundtrip.epochfiles_ingested,
%            did2.convert.roundtrip.wholeBatch.

m = [];
base = struct('id', '', 'session_id', '', 'datestamp', '');
blk = struct('file_paths', {{}});
why = {};
epochs = {};
devices = {};
fileBodies = {};
statements = {};
for k = 1:numel(docs)
    d = docs{k};
    if ~isstruct(d) || ~isscalar(d)
        continue;
    end
    if isEntityOfType(d, 'epoch')
        epochs{end+1} = char(did2.document.idOf(d)); %#ok<AGROW>
    elseif isEntityOfType(d, 'device')
        devices{end+1} = char(did2.document.idOf(d)); %#ok<AGROW>
    elseif any(strcmp(classNameOf(d), {'opaque_body', 'sampled_body'}))
        fileBodies{end+1} = d; %#ok<AGROW>
    else
        statements{end+1} = d; %#ok<AGROW>
    end
end
epochs = unique(epochs);
devices = unique(devices);
if ~isscalar(epochs) || ~isscalar(devices)
    why{end+1} = sprintf(['the retired epochfiles_ingested names %d epoch(s) and %d ' ...
        'rig device(s) in the batch, not one of each'], numel(epochs), numel(devices));
    return;
end
paths = {};
for k = 1:numel(fileBodies)
    p = firstLocation(fileBodies{k});
    if isempty(p)
        why{end+1} = sprintf('body %s records no location', ...
            char(did2.document.idOf(fileBodies{k}))); %#ok<AGROW>
        continue;
    end
    paths{end+1} = p; %#ok<AGROW>
end
held = [fileBodies, statements];
if isempty(held)
    why{end+1} = 'no document made of the retired epochfiles_ingested remains';
    return;
end
b0 = rebuildBase(held{1});
base.session_id = b0.session_id;
base.datestamp = b0.datestamp;
blk.file_paths = reshape(paths, [], 1);
m = struct('id', '', ...
    'document_class', struct('class_name', 'ingestion_manifest'), ...
    'depends_on', struct('name', {'acquisition_system_id', 'epoch_id'}, ...
        'value', {devices{1}, epochs{1}}));
end

function p = firstLocation(b)
% the location of the first file a body records ('' when none)
p = '';
if ~isfield(b, 'files') || ~isstruct(b.files) || ~isfield(b.files, 'file_info')
    return;
end
info = b.files.file_info;
if iscell(info); info = [info{:}]; end
if isempty(info) || ~isstruct(info) || ~isfield(info, 'locations')
    return;
end
locs = info(1).locations;
if iscell(locs); locs = [locs{:}]; end
if isempty(locs) || ~isstruct(locs) || ~isfield(locs, 'location')
    return;
end
p = char(locs(1).location);
end
