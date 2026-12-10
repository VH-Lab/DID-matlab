%SCRATCH Ad-hoc MATLAB probe, run by .github/workflows/matlab-scratch.yml.
%
%   PROBE 14: WHAT [session membership is stated, not stored] NEEDS, PER
%   CORPUS (did-schema #414, part C of the switch; measurement only, writes
%   nothing). For each corpus the generic stage's final documents
%   (did2.convert.v1_to_v2 and its batch passes, as testCorpus* runs them;
%   NDI's second pass is NOT run here) are counted:
%     - interactions (chain holds `interaction`): with a time_reference_id
%       edge, with an inline `time_reference`, with neither (by class);
%     - assertions;
%     - entities, by type, and those no interaction names by any edge
%       ([an entity no interaction names is carried for mapping]), with the
%       assertions about them;
%     - every other v2 document by class (they "follow their links").
%   Probe 13 (the old octave fwhh) is in git history.

corpora = { ...
    '20211116', 'https://ndi-programming-development.s3.us-east-1.amazonaws.com/20211116.zip', '20211116'; ...
    'PRED', 'https://ndi-programming-development.s3.us-east-1.amazonaws.com/PRED.zip', 'PRED'; ...
    'B', 'https://ndi-programming-development.s3.us-east-1.amazonaws.com/B.zip', 'B'; ...
    'JH', 'https://ndi-programming-development.s3.us-east-1.amazonaws.com/JH.zip', 'JH'; ...
    'Dab', 'https://ndi-programming-development.s3.us-east-1.amazonaws.com/Dab.zip', 'Dab'};
tc = matlab.unittest.TestCase.forInteractiveUse;
for c = 1:size(corpora, 1)
    name = corpora{c, 1};
    try
        [~, result] = did2.unittest.helpers.runCorpusDiscovery(tc, name, corpora{c, 2}, ...
            corpora{c, 3}, 'AssertNoOrphans', false);
        censusC(name, result.migrated);
    catch ME
        fprintf('\nPROBE14 %s FAILED: %s: %s\n', name, ME.identifier, ME.message);
    end
end

function censusC(name, migrated)
cache = did2.schema.cache.shared();
n = numel(migrated);
S = cell(1, n);
for k = 1:n
    S{k} = migrated{k}.toStruct();
end
isV1 = cellfun(@(s) did2.schema.isV1Stamp(s, 'Explicit', true), S);
ids = cellfun(@(s) char(did2.document.idOf(s)), S, 'UniformOutput', false);
cls = cellfun(@(s) char(s.document_class.class_name), S, 'UniformOutput', false);
chainMemo = containers.Map();
kind = repmat({''}, 1, n);
for k = find(~isV1)
    ch = chainOf(cache, S{k}, chainMemo);
    if any(strcmp(ch, 'interaction'))
        kind{k} = 'interaction';
    elseif any(strcmp(ch, 'assertion'))
        kind{k} = 'assertion';
    elseif strcmp(cls{k}, 'entity')
        kind{k} = 'entity';
    else
        kind{k} = 'other';
    end
end
inter = find(strcmp(kind, 'interaction'));
withEdge = 0; withInline = 0; neither = containers.Map();
named = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = inter
    s = S{k};
    e = edgeTargets(s);
    if any(strcmp({e.name}, 'time_reference_id')) || any(startsWith({e.name}, 'time_reference_'))
        withEdge = withEdge + 1;
    else
        b = did2.document.blockOf(s, 'interaction');
        if isstruct(b) && isfield(b, 'time_reference') && ~isempty(b.time_reference)
            withInline = withInline + 1;
        else
            key = cls{k};
            sc = superNames(s);
            if ~isempty(sc); key = [key '(' strjoin(sc, ',') ')']; end
            if isKey(neither, key); neither(key) = neither(key) + 1; else; neither(key) = 1; end
        end
    end
    for j = 1:numel(e)
        if ~isempty(e(j).target); named(e(j).target) = true; end
    end
end
ent = find(strcmp(kind, 'entity'));
entType = repmat({''}, 1, n);
for k = ent
    b = did2.document.blockOf(S{k}, 'entity');
    t = '';
    if isstruct(b) && isfield(b, 'type') && isstruct(b.type) && isfield(b.type, 'name')
        t = char(b.type.name);
    end
    entType{k} = t;
end
unnamed = ent(~cellfun(@(i) isKey(named, i), ids(ent)));
unnamedIds = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = unnamed; unnamedIds(ids{k}) = true; end
asrt = find(strcmp(kind, 'assertion'));
aboutUnnamed = 0;
for k = asrt
    e = edgeTargets(S{k});
    t = e(strcmp({e.name}, 'entity_id'));
    if ~isempty(t) && isKey(unnamedIds, t(1).target)
        aboutUnnamed = aboutUnnamed + 1;
    end
end
fprintf('\nPROBE14 %s: DENOMINATOR %d final document(s): %d did_v1 (carried), %d v2\n', ...
    name, n, nnz(isV1), nnz(~isV1));
fprintf('PROBE14 %s: interactions %d: time_reference_id edge %d, inline time %d, NEITHER %d\n', ...
    name, numel(inter), withEdge, withInline, numel(inter) - withEdge - withInline);
printMap(name, '  neither, by class', neither);
fprintf('PROBE14 %s: assertions %d; entities %d; entities no interaction names %d; assertions about them %d\n', ...
    name, numel(asrt), numel(ent), numel(unnamed), aboutUnnamed);
printMap(name, '  entities by type', tally(entType(ent)));
printMap(name, '  unnamed entities by type', tally(entType(unnamed)));
printMap(name, '  other v2 documents by class', tally(cls(strcmp(kind, 'other'))));
end

function ch = chainOf(cache, s, memo)
c = char(s.document_class.class_name);
if ~isKey(memo, c)
    try
        memo(c) = cache.classChain(c);
    catch
        memo(c) = {c};
    end
end
ch = [reshape(memo(c), 1, []), superNames(s)];
end

function names = superNames(s)
names = {};
if isfield(s.document_class, 'superclasses') && ~isempty(s.document_class.superclasses)
    sc = s.document_class.superclasses;
    if isstruct(sc); sc = num2cell(sc); end
    for k = 1:numel(sc)
        if isstruct(sc{k}) && isfield(sc{k}, 'class_name')
            names{end+1} = char(sc{k}.class_name); %#ok<AGROW>
        end
    end
end
end

function e = edgeTargets(s)
e = struct('name', {}, 'target', {});
if ~isfield(s, 'depends_on') || isempty(s.depends_on); return; end
d = s.depends_on;
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    t = '';
    for f = {'document_id', 'value'}
        if isfield(d{k}, f{1}) && ~isempty(d{k}.(f{1})); t = char(d{k}.(f{1})); break; end
    end
    e(end+1) = struct('name', char(d{k}.name), 'target', t); %#ok<AGROW>
end
end

function m = tally(c)
m = containers.Map();
for k = 1:numel(c)
    key = c{k}; if isempty(key); key = '(none)'; end
    if isKey(m, key); m(key) = m(key) + 1; else; m(key) = 1; end
end
end

function printMap(name, label, m)
k = m.keys;
v = cell2mat(m.values);
[~, o] = sort(v, 'descend');
fprintf('PROBE14 %s:%s (%d):', name, label, numel(k));
for i = o
    fprintf(' %s %d;', k{i}, v(i));
end
fprintf('\n');
end
