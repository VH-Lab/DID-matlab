function rows = corpusCheck(docs, options)
%CORPUSCHECK Do the translated rig file patterns select v1's files and epochs?
%
%   ROWS = did2.convert.rigfiles.corpusCheck(DOCS) checks every v1
%   `filenavigator` in DOCS (a cell array of v1 document structs, e.g. a
%   corpus as jsondecode reads it). For each navigator it translates the
%   file patterns (did2.convert.rigfiles.translate) and compares the epochs
%   the translated patterns form (did2.convert.rigfiles.stemGroups) with the
%   epochs v1 recorded for that navigator in its `epochfiles_ingested`
%   documents.
%
%   The corpora hold no data files, so a folder listing is rebuilt from the
%   files v1 recorded: the paths of every ingested epoch of the navigator,
%   relative to the session folder (an epochdir navigator: the last two
%   path parts; any other: the paths below the folder all its files share).
%   This proves that the translated patterns form exactly v1's epochs from
%   v1's files. It cannot show a file v1 would not have selected from the
%   real folder that the translated patterns would; that needs the real
%   folders (DID-matlab's corpus workflows with data, or NDI on a session).
%
%   ROWS is a struct array, one row per navigator, with fields
%     navigator_id, rig, rig_id, navigator_class
%     v1_patterns, v2_patterns      cellstr
%     translated                    true when every pattern translated
%     reason                        why not, else ''
%     status    'equal' | 'different' | 'not measured' | 'not translated'
%     ingested_epochs               v1 epochs recorded (the denominator)
%     v2_epochs                     epochs the translated patterns form
%     equal_epochs                  v1 epochs whose file set a v2 epoch has
%                                   (an rhd_series epoch: whose files are
%                                   each the first of their kind in a v2
%                                   epoch, [PRED rigs settled] (4))
%     v1_only, v2_only              cell: file sets on one side only
%     reordered_epochs              equal epochs whose v1 file order is not
%                                   path order ([epochs are equal stems]:
%                                   "within an epoch files are ordered by
%                                   path name")
%     probe_map_kind                for each equal epoch, the index of the
%                                   pattern whose file v1 read as the probe
%                                   map (NaN: none or more than one)
%     metadata_kind                 the same for the metadata reader's file
%     unique_probe_map_kind, unique_metadata_kind   the one index every
%                                   epoch agrees on, else NaN
%
%   did2.convert.rigfiles.corpusCheck(DOCS, 'Listings', M) adds, for each
%   navigator id that the containers.Map M holds, the session folder's
%   files (a cellstr of paths relative to the session folder, '/'-separated)
%   to the listing rebuilt from v1's ingested files: the files v1 did not
%   record, such as the later files of an rhd_series epoch.
%
%   did2.convert.rigfiles.corpusCheck(DOCS, 'Print', true) also prints one
%   line per navigator, after a first line with the denominators.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   Decided by Jess Haley, 2026-12-11 [one defined file pattern syntax]: "a
%   corpus run fails if a translated pattern selects a different file set
%   than v1 did."
%   Decided by Jess Haley, 2026-12-11 [epochs are equal stems]: "the corpus
%   check of [one defined file pattern syntax] must show each translated rig
%   selects v1's files and v1's epochs."
%
%   See also did2.convert.rigfiles.translate, did2.convert.rigfiles.stemGroups.

arguments
    docs cell
    options.Print (1,1) logical = false
    options.Listings = []
end

byClass = struct('filenavigator', {{}}, 'epochfiles_ingested', {{}}, ...
    'daqsystem', {{}}, 'daqmetadatareader', {{}});
for i = 1:numel(docs)
    d = docs{i};
    cn = className(d);
    if isfield(byClass, cn)
        byClass.(cn){end+1} = d;
    end
end

% ingested epochs by navigator id
ingested = containers.Map('KeyType', 'char', 'ValueType', 'any');
for i = 1:numel(byClass.epochfiles_ingested)
    d = byClass.epochfiles_ingested{i};
    nav = edgeValue(d, 'filenavigator_id');
    files = d.epochfiles_ingested.files;
    if isstring(files); files = cellstr(files); end
    if ischar(files); files = {files}; end
    files = files(~startsWith(files, 'epochid://'));
    if ~isKey(ingested, nav); ingested(nav) = {}; end
    ingested(nav) = [ingested(nav), {files(:)'}];
end
% rig (daqsystem) and metadata reader by navigator id
rigOf = containers.Map('KeyType', 'char', 'ValueType', 'any');
for i = 1:numel(byClass.daqsystem)
    d = byClass.daqsystem{i};
    rigOf(edgeValue(d, 'filenavigator_id')) = d;
end
mdrById = containers.Map('KeyType', 'char', 'ValueType', 'any');
for i = 1:numel(byClass.daqmetadatareader)
    d = byClass.daqmetadatareader{i};
    mdrById(d.base.id) = d;
end

rows = struct([]);
for i = 1:numel(byClass.filenavigator)
    nd = byClass.filenavigator{i};
    r = struct();
    r.navigator_id = nd.base.id;
    r.rig = '';
    r.rig_id = '';
    mdrPatterns = {};
    if isKey(rigOf, nd.base.id)
        rd = rigOf(nd.base.id);
        r.rig = rd.base.name;
        r.rig_id = rd.base.id;
        for mid = edgeValues(rd, 'daqmetadatareader_id')
            if isKey(mdrById, mid{1})
                md = mdrById(mid{1});
                mdrPatterns = [mdrPatterns, did2.convert.rigfiles.v1Patterns( ...
                    md.daqmetadatareader.tab_separated_file_parameter)]; %#ok<AGROW>
            end
        end
    end
    fn = nd.filenavigator;
    r.navigator_class = char(fn.ndi_filenavigator_class);
    r.v1_patterns = did2.convert.rigfiles.v1Patterns(fn.fileparameters);
    mapPatterns = {};
    if isfield(fn, 'epochprobemap_fileparameters')
        mapPatterns = did2.convert.rigfiles.v1Patterns(fn.epochprobemap_fileparameters);
    end
    r.v2_patterns = cell(size(r.v1_patterns));
    r.translated = true;
    r.reason = '';
    for k = 1:numel(r.v1_patterns)
        [r.v2_patterns{k}, ok, why] = did2.convert.rigfiles.translate(r.v1_patterns{k}, r.navigator_class);
        if ~ok && r.translated
            r.translated = false;
            r.reason = sprintf('%s: %s', r.v1_patterns{k}, why);
        end
    end
    r.ingested_epochs = 0;
    r.v2_epochs = 0;
    r.equal_epochs = 0;
    r.v1_only = {};
    r.v2_only = {};
    r.reordered_epochs = 0;
    r.probe_map_kind = [];
    r.metadata_kind = [];
    r.unique_probe_map_kind = NaN;
    r.unique_metadata_kind = NaN;
    if isKey(ingested, nd.base.id)
        epochsV1 = ingested(nd.base.id);
    else
        epochsV1 = {};
    end
    r.ingested_epochs = numel(epochsV1);
    if ~r.translated
        r.status = 'not translated';
    elseif isempty(epochsV1)
        r.status = 'not measured';
        r.reason = 'no ingested epoch; the data files are not in the corpus';
    else
        rel = relativeEpochs(epochsV1, r.navigator_class);
        listing = unique([rel{:}]);
        if isa(options.Listings, 'containers.Map') && isKey(options.Listings, nd.base.id)
            % a real folder listing of the navigator's session, when given
            listing = unique([listing, reshape(cellstr(options.Listings(nd.base.id)), 1, [])]);
        end
        v2 = did2.convert.rigfiles.stemGroups(listing, r.v2_patterns);
        r.v2_epochs = numel(v2);
        v2keys = arrayfun(@(e) strjoin(e.files', char(10)), v2, 'UniformOutput', false);
        v1keys = cellfun(@(f) strjoin(sort(f(:))', char(10)), rel, 'UniformOutput', false);
        [~, inV2] = ismember(v1keys, v2keys);
        if strcmp(r.navigator_class, 'ndi.file.navigator.rhd_series')
            % [PRED rigs settled] (4): v1 lists a series epoch by its
            % lexicographically earliest file; v2 lists every file of the
            % series, so the epoch is accepted when v1's file is the first
            % of v2's list of that kind
            for e = find(inV2(:)' == 0)
                inV2(e) = seriesMatch(rel{e}, v2);
            end
        end
        r.equal_epochs = nnz(inV2);
        r.v1_only = v1keys(inV2 == 0);
        r.v2_only = setdiff(v2keys, [v1keys(:)', v2keys(inV2(inV2 > 0))]);
        for e = find(inV2(:)')
            if ~isequal(rel{e}(:), sort(rel{e}(:)))
                r.reordered_epochs = r.reordered_epochs + 1;
            end
            ep = v2(inV2(e));
            names = cellfun(@baseName, ep.files, 'UniformOutput', false);
            r.probe_map_kind(end+1) = kindOf(ep, v1Select(mapPatterns, names, true));
            if ~isempty(mdrPatterns)
                full = epochsV1{e};
                hit = false(size(full));
                for m = 1:numel(mdrPatterns)
                    hit = hit | ~cellfun(@isempty, regexpi(full, mdrPatterns{m}, 'once'));
                end
                relHit = rel{e}(hit);
                r.metadata_kind(end+1) = kindOfFiles(ep, relHit);
            end
        end
        r.unique_probe_map_kind = agreed(r.probe_map_kind);
        r.unique_metadata_kind = agreed(r.metadata_kind);
        if r.equal_epochs == r.ingested_epochs && isempty(r.v2_only)
            r.status = 'equal';
        else
            r.status = 'different';
        end
    end
    if isempty(rows)
        rows = r;
    else
        rows(end+1) = r; %#ok<AGROW>
    end
end

if options.Print
    nIng = sum([rows.ingested_epochs]);
    fprintf('rig file pattern check: %d filenavigator documents, %d epochfiles_ingested documents (%d ingested epochs on those navigators), %d documents read\n', ...
        numel(byClass.filenavigator), numel(byClass.epochfiles_ingested), nIng, numel(docs));
    for i = 1:numel(rows)
        r = rows(i);
        fprintf('%s\t%s\t%s\t%s\tv1 epochs %d\tv2 epochs %d\tequal %d\treordered %d\tprobe-map kind %g\tmetadata kind %g\t%s\n', ...
            r.status, r.rig, r.navigator_id, r.navigator_class, r.ingested_epochs, r.v2_epochs, ...
            r.equal_epochs, r.reordered_epochs, r.unique_probe_map_kind, r.unique_metadata_kind, r.reason);
    end
end
end

function cn = className(d)
cn = '';
if isstruct(d) && isfield(d, 'document_class') && isfield(d.document_class, 'class_name')
    cn = char(d.document_class.class_name);
end
end

function v = edgeValue(d, name)
v = '';
vs = edgeValues(d, name);
if ~isempty(vs)
    v = vs{1};
end
end

function vs = edgeValues(d, name)
vs = {};
if ~isfield(d, 'depends_on')
    return;
end
dep = d.depends_on;
if iscell(dep)
    dep = [dep{:}];
end
for k = 1:numel(dep)
    % v1 numbers repeated edges: daqmetadatareader_id, daqmetadatareader_id_1, ...
    if ~isempty(regexp(char(dep(k).name), ['^' name '(_[0-9]+)?$'], 'once')) && ~isempty(dep(k).value)
        vs{end+1} = char(dep(k).value); %#ok<AGROW>
    end
end
end

function rel = relativeEpochs(epochs, navigatorClass)
% each epoch's files relative to the session folder, '/'-separated
norm = cellfun(@(f) strrep(f, '\', '/'), epochs, 'UniformOutput', false);
if strcmp(navigatorClass, 'ndi.file.navigator.epochdir')
    rel = cellfun(@(f) cellfun(@lastTwo, f, 'UniformOutput', false), norm, 'UniformOutput', false);
    return;
end
allFiles = [norm{:}];
root = commonFolder(allFiles);
rel = cellfun(@(f) cellfun(@(x) x(numel(root)+2:end), f, 'UniformOutput', false), ...
    norm, 'UniformOutput', false);
end

function s = lastTwo(f)
parts = strsplit(f, '/');
s = strjoin(parts(max(1, end-1):end), '/');
end

function root = commonFolder(paths)
parts = strsplit(paths{1}, '/');
n = numel(parts) - 1;
for i = 2:numel(paths)
    q = strsplit(paths{i}, '/');
    m = min(n, numel(q) - 1);
    k = 0;
    while k < m && strcmp(parts{k+1}, q{k+1})
        k = k + 1;
    end
    n = k;
end
root = strjoin(parts(1:n), '/');
end

function b = baseName(p)
parts = strsplit(p, '/');
b = parts{end};
end

function idx = v1Select(patterns, names, firstOnly)
% v1's strcmp_substitution with no substitute string: strcmp, else an
% unanchored regexp, else '#' as '(.+)'; navigator.epochprobemapfilename
% keeps the first file of the first pattern that matches.
idx = [];
for k = 1:numel(patterns)
    p = patterns{k};
    tf = strcmp(p, names);
    tf = tf | ~cellfun(@isempty, regexp(names, p, 'once'));
    if any(p == '#')
        tf = tf | ~cellfun(@isempty, regexp(names, strrep(p, '#', '(.+)'), 'once'));
    end
    tf = tf & ~startsWith(names, '._');
    if any(tf)
        idx = find(tf);
        if firstOnly
            idx = idx(1);
        end
        return;
    end
end
end

function k = kindOf(ep, fileIdx)
k = NaN;
if numel(fileIdx) == 1 && numel(ep.kinds{fileIdx}) == 1
    k = ep.kinds{fileIdx};
end
end

function k = kindOfFiles(ep, relFiles)
k = NaN;
idx = find(ismember(ep.files, relFiles));
if isempty(idx)
    return;
end
ks = unique([ep.kinds{idx}]);
if numel(ks) == 1 && numel(idx) == numel(relFiles)
    k = ks;
end
end

function j = seriesMatch(v1files, v2)
% the index of the v2 epoch that holds every file of a v1 rhd_series epoch,
% each as the first file of its kind in the epoch (files are in path order),
% and no kind v1's epoch has no file of; 0 when there is none
j = 0;
for c = 1:numel(v2)
    ep = v2(c);
    [tf, at] = ismember(v1files(:), ep.files);
    if ~all(tf)
        continue;
    end
    ok = true;
    for f = reshape(at, 1, [])
        for kd = reshape(ep.kinds{f}, 1, [])
            firstOfKind = find(cellfun(@(x) any(x == kd), ep.kinds), 1);
            if firstOfKind ~= f
                ok = false;
            end
        end
    end
    v1kinds = unique([ep.kinds{at}]);
    if ok && all(ismember(unique([ep.kinds{:}]), v1kinds))
        j = c;
        return;
    end
end
end

function k = agreed(ks)
k = NaN;
if ~isempty(ks) && all(ks == ks(1)) && ~isnan(ks(1))
    k = ks(1);
end
end
