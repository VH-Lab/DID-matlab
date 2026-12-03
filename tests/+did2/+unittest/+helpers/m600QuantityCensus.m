function m600QuantityCensus(corpusName, result)
%M600QUANTITYCENSUS SCRATCH (VH-Lab/DID-matlab#600, branch claude/m600-scratch; delete after use).
%   REPORT ONLY; never throws. Over a corpus run's FINAL documents
%   (result.migrated), validates every document with
%   did2.schema.cache.shared().validateDocument twice:
%     PASS 1 (AS HELD): the migration report as the run left it held.
%     PASS 2 (MAIN REPORT LOADED): after did2.convert.migrationReport('load',
%       result.migration_report), i.e. with the gaps of the main v1_to_v2
%       call held again.
%   For every did2:validation:quantityShape failure it prints the class, the
%   superclasses, the field path (indices normalised to (k)), the message
%   (numbers normalised) and whether the main report lists a gap for that
%   document under that path; and the first 2 documents per key, as JSON.
%   Lines are prefixed Q600|. Called LAST in runCorpusDiscovery because pass
%   2 replaces the held report.
try
    doRun(corpusName, result);
catch err
    fprintf('Q600|%s|ERROR|%s|%s\n', corpusName, err.identifier, err.message);
end
end

function doRun(corpusName, result)
docs = result.migrated;
if isa(docs, 'did2.document') || isstruct(docs)
    docs = num2cell(docs(:));
end
c = did2.schema.cache.shared();
active0 = did2.convert.migrationReport('active');
mainGaps = struct('document_id', {}, 'field', {});
if isfield(result, 'migration_report') && isfield(result.migration_report, 'gaps')
    g = result.migration_report.gaps;
    if iscell(g); g = [g{:}]; end
    if ~isempty(g); mainGaps = g; end
end
gapIds = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(mainGaps)
    id = char(mainGaps(k).document_id);
    if isKey(gapIds, id)
        gapIds(id) = [gapIds(id), {char(mainGaps(k).field)}];
    else
        gapIds(id) = {char(mainGaps(k).field)};
    end
end
fprintf('Q600|%s|SETUP|report_active_at_census=%d|main_report_gaps=%d|main_report_gap_docs=%d\n', ...
    corpusName, logical(active0), numel(mainGaps), gapIds.Count);

S = cell(numel(docs), 1);
walked = 0; unread = 0; v1 = 0;
byClass = containers.Map('KeyType', 'char', 'ValueType', 'double');
for d = 1:numel(docs)
    s = docs{d};
    try
        if isa(s, 'did2.document'); s = s.toStruct(); end
    catch
        unread = unread + 1; continue;
    end
    if ~isstruct(s); unread = unread + 1; continue; end
    walked = walked + 1;
    S{d} = s;
    bump(byClass, className(s));
    try
        if did2.schema.isV1Stamp(s, 'Explicit', true); v1 = v1 + 1; end
    catch
    end
end
fprintf('Q600|%s|DENOMINATOR|docs_given=%d|docs_walked=%d|docs_unread=%d|v1_stamped=%d\n', ...
    corpusName, numel(docs), walked, unread, v1);

for pass = 1:2
    if pass == 2
        try
            did2.convert.migrationReport('load', result.migration_report);
            fprintf('Q600|%s|P2|loaded main report; active=%d\n', corpusName, ...
                logical(did2.convert.migrationReport('active')));
        catch le
            fprintf('Q600|%s|P2|LOAD FAILED|%s|%s\n', corpusName, le.identifier, le.message);
            break;
        end
    end
    tag = sprintf('P%d', pass);
    ids = containers.Map('KeyType', 'char', 'ValueType', 'double');
    keysQ = containers.Map('KeyType', 'char', 'ValueType', 'double');
    shown = containers.Map('KeyType', 'char', 'ValueType', 'double');
    nOk = 0; nFail = 0; nQ = 0; listed = 0; notListed = 0;
    for d = 1:numel(S)
        s = S{d};
        if isempty(s); continue; end
        try
            c.validateDocument(s);
            nOk = nOk + 1;
        catch e
            nFail = nFail + 1;
            bump(ids, sprintf('%s|%s', className(s), e.identifier));
            if ~strcmp(e.identifier, 'did2:validation:quantityShape')
                continue;
            end
            nQ = nQ + 1;
            p = regexp(e.message, '"([^"]*)"', 'tokens', 'once');
            if isempty(p); p = {'?'}; end
            path = regexprep(p{1}, '\(\d+\)', '(k)');
            msg = regexprep(e.message, '"[^"]*"', '"<p>"', 'once');
            msg = regexprep(msg, '\d+', 'N');
            id = '';
            try; id = char(did2.document.idOf(s)); catch; end
            isListed = false;
            if ~isempty(id) && isKey(gapIds, id)
                fl = gapIds(id);
                raw = regexprep(p{1}, '\(1\)', '');
                for k = 1:numel(fl)
                    f = regexprep(fl{k}, '\(1\)', '');
                    if strcmp(f, raw) || startsWith(f, [raw '.']) ...
                            || startsWith(f, [regexprep(raw, '\(\d+\)$', '') '.'])
                        isListed = true; break;
                    end
                end
            end
            if isListed; listed = listed + 1; else; notListed = notListed + 1; end
            key = sprintf('%s|%s|%s|listed_in_main_report=%d|%s', className(s), ...
                supers(s), path, isListed, msg);
            bump(keysQ, key);
            if ~isKey(shown, key) || shown(key) < 2
                bump(shown, key);
                gl = '';
                if ~isempty(id) && isKey(gapIds, id); gl = strjoin(gapIds(id), ';'); end
                fprintf('Q600|%s|%s|EXAMPLE|%s|id=%s|main_gaps=%s|msg=%s\n', corpusName, tag, ...
                    key, id, gl, e.message);
                try
                    j = jsonencode(s);
                    if numel(j) > 6000; j = [j(1:6000) '...<truncated>']; end
                    fprintf('Q600|%s|%s|DOC|%s|%s\n', corpusName, tag, id, j);
                catch
                end
            end
        end
    end
    fprintf('Q600|%s|%s|TOTALS|validated=%d|pass=%d|fail=%d|quantityShape=%d|qs_listed_in_main_report=%d|qs_not_listed=%d\n', ...
        corpusName, tag, nOk + nFail, nOk, nFail, nQ, listed, notListed);
    ks = keys(ids);
    for k = 1:numel(ks); fprintf('Q600|%s|%s|FAILID|%s|%d\n', corpusName, tag, ks{k}, ids(ks{k})); end
    ks = keys(keysQ);
    for k = 1:numel(ks); fprintf('Q600|%s|%s|QKEY|%s|%d\n', corpusName, tag, ks{k}, keysQ(ks{k})); end
end
ks = keys(byClass);
for k = 1:numel(ks); fprintf('Q600|%s|CLASSDOCS|%s|%d\n', corpusName, ks{k}, byClass(ks{k})); end
fprintf('Q600|%s|END\n', corpusName);
end

function cn = className(s)
cn = '?';
try; cn = char(s.document_class.class_name); catch; end
end

function t = supers(s)
t = '';
try
    sc = s.document_class.superclasses;
    if iscell(sc); sc = [sc{:}]; end
    n = arrayfun(@(x) char(x.class_name), sc, 'UniformOutput', false);
    t = strjoin(n, ',');
catch
end
end

function bump(m, key)
if isKey(m, key); m(key) = m(key) + 1; else; m(key) = 1; end
end
