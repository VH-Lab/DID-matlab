function b1BindingCensus(corpusName, docs)
%B1BINDINGCENSUS SCRATCH (did-schema #89 / B1 measurement, branch claude/b1-scratch; delete after use).
%   REPORT ONLY; never throws; restores strictMode('BindingConformance').
%   Over a corpus run's FINAL documents (result.migrated):
%   A (AS WIRED) every document is validated twice with
%     did2.schema.cache.shared().validateDocument: BindingConformance off
%     (baseline), then on. A document that passes off and fails on is one the
%     armed check would refuse; its error id, class and field are counted.
%     validateDocument stops at its first error, so A counts DOCUMENTS.
%   B (EVERY REQUIRED BINDING, ANY DEPTH) for each of the 17 strength:required
%     bindings in did-schema main 18231a93, every leaf value at that path is
%     passed to did2.schema.cache.checkBinding (armed) with the binding read
%     from the loaded schema, and the error id is counted per path and class.
%     validateField applies constraints only to a block's own fields, so B
%     includes paths A cannot reach; B's DEPTH column says which.
%   Lines are prefixed B1|.
try
    doRun(corpusName, docs);
catch err
    fprintf('B1|%s|ERROR|%s|%s\n', corpusName, err.identifier, err.message);
end
end

function doRun(corpusName, docs)
P = { ...
    'clock_alignment_configuration.clock'; ...
    'clock_alignment_configuration.method.parameters.variable'; ...
    'data.covariates.variable'; ...
    'data.dimensions.term'; ...
    'data_body.compression.parameters.variable'; ...
    'data_body.conditions.variable'; ...
    'directed_relation.conditions.variable'; ...
    'entity.type'; ...
    'interaction.method.parameters.variable'; ...
    'method.parameters.variable'; ...
    'migration.method.parameters.variable'; ...
    'relation.method.parameters.variable'; ...
    'relative_time_reference.value.clock'; ...
    'relative_time_reference.value.relation'; ...
    'statement.conditions.variable'; ...
    'statement.variable'; ...
    'term.value'; ...
    };
c = did2.schema.cache.shared();
fprintf('B1|%s|SCHEMA|flat=%d\n', corpusName, logical(c.isFlat()));
np = numel(P);
parts = cell(np, 1); bind = cell(np, 1);
for k = 1:np
    parts{k} = strsplit(P{k}, '.');
    [bind{k}, how] = findBinding(c, parts{k});
    st = ''; vs = 0; nf = '';
    if isstruct(bind{k})
        if isfield(bind{k}, 'strength'); st = char(bind{k}.strength); end
        if isfield(bind{k}, 'values'); vs = numel(bind{k}.values); end
        if isfield(bind{k}, 'node_form'); nf = char(bind{k}.node_form); end
    end
    fprintf('B1|%s|BINDING|%s|depth=%d|found=%s|strength=%s|values=%d|node_form=%s\n', ...
        corpusName, P{k}, numel(parts{k}), how, st, vs, nf);
end
if isa(docs, 'did2.document') || isstruct(docs)
    docs = num2cell(docs(:));
end
prev = did2.schema.cache.strictMode('BindingConformance', false);
restore = onCleanup(@() did2.schema.cache.strictMode('BindingConformance', prev)); %#ok<NASGU>
fprintf('B1|%s|PREV_SWITCH|%d\n', corpusName, logical(prev));

A = containers.Map('KeyType', 'char', 'ValueType', 'double');
base = containers.Map('KeyType', 'char', 'ValueType', 'double');
cntB = zeros(np, 7); % block_docs values absent ok missing malformed notinset
other = zeros(np, 1);
Bcls = containers.Map('KeyType', 'char', 'ValueType', 'double');
off = containers.Map('KeyType', 'char', 'ValueType', 'double');
walked = 0; unread = 0; v1 = 0; basefail = 0; armedfail = 0; armedpass = 0;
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
    cn = '?';
    try; cn = char(s.document_class.class_name); catch; end
    bump(byClass, cn);
    isv1 = false;
    try; isv1 = did2.schema.isV1Stamp(s, 'Explicit', true); catch; end
    if isv1; v1 = v1 + 1; end
    % ---- A: as wired
    did2.schema.cache.strictMode('BindingConformance', false);
    ok0 = true;
    try
        c.validateDocument(s);
    catch e0
        ok0 = false; basefail = basefail + 1;
        bump(base, sprintf('%s|%s', cn, e0.identifier));
    end
    if ok0
        did2.schema.cache.strictMode('BindingConformance', true);
        try
            c.validateDocument(s);
            armedpass = armedpass + 1;
        catch e1
            armedfail = armedfail + 1;
            fld = regexp(e1.message, 'Field "([^"]*)"', 'tokens', 'once');
            if isempty(fld); fld = {'?'}; end
            bump(A, sprintf('%s|%s|%s', e1.identifier, cn, fld{1}));
        end
    end
    % ---- B: every required binding, any depth (v1-stamped docs skipped,
    % as validateDocument skips them)
    if isv1; continue; end
    did2.schema.cache.strictMode('BindingConformance', true);
    for k = 1:np
        pp = parts{k};
        if ~isfield(s, pp{1}); continue; end
        cntB(k, 1) = cntB(k, 1) + 1;
        [vals, absent] = leaves(s.(pp{1}), pp(2:end), {}, 0);
        cntB(k, 3) = cntB(k, 3) + absent;
        for v = 1:numel(vals)
            cntB(k, 2) = cntB(k, 2) + 1;
            try
                did2.schema.cache.checkBinding(vals{v}, bind{k}, P{k}, []);
                cntB(k, 4) = cntB(k, 4) + 1;
            catch e2
                switch e2.identifier
                    case 'did2:validation:bindingValueMissing';  j = 5;
                    case 'did2:validation:bindingNodeMalformed'; j = 6;
                    case 'did2:validation:bindingValueNotInSet'; j = 7;
                    otherwise; j = 0;
                end
                if j > 0
                    cntB(k, j) = cntB(k, j) + 1;
                else
                    other(k) = other(k) + 1;
                end
                bump(Bcls, sprintf('%s|%s|%s', P{k}, cn, e2.identifier));
                [nm, nd] = nameNode(vals{v});
                bump(off, sprintf('%s|%s|node=%s|name=%s', P{k}, e2.identifier, nd, nm));
            end
        end
    end
end
did2.schema.cache.strictMode('BindingConformance', prev);
fprintf('B1|%s|DENOMINATOR|docs_given=%d|docs_walked=%d|docs_unread=%d|v1_stamped=%d|paths=%d\n', ...
    corpusName, numel(docs), walked, unread, v1, np);
fprintf('B1|%s|A_TOTALS|validated=%d|baseline_fail=%d|armed_pass=%d|armed_fail=%d\n', ...
    corpusName, walked, basefail, armedpass, armedfail);
ks = keys(byClass);
for k = 1:numel(ks); fprintf('B1|%s|CLASSDOCS|%s|%d\n', corpusName, ks{k}, byClass(ks{k})); end
ks = keys(base);
for k = 1:numel(ks); fprintf('B1|%s|A_BASEFAIL|%s|%d\n', corpusName, ks{k}, base(ks{k})); end
ks = keys(A);
for k = 1:numel(ks); fprintf('B1|%s|A_REFUSE|%s|%d\n', corpusName, ks{k}, A(ks{k})); end
fprintf('B1|%s|COLS|path|depth|block_docs|values_read|absent|conform|bindingValueMissing|bindingNodeMalformed|bindingValueNotInSet|other_error\n', corpusName);
for k = 1:np
    fprintf('B1|%s|B_PATH|%s|%d|%d|%d|%d|%d|%d|%d|%d|%d\n', corpusName, P{k}, numel(parts{k}), cntB(k, :), other(k));
end
ks = keys(Bcls);
for k = 1:numel(ks); fprintf('B1|%s|B_CLASS|%s|%d\n', corpusName, ks{k}, Bcls(ks{k})); end
ks = keys(off);
for k = 1:numel(ks); fprintf('B1|%s|B_VALUE|%s|%d\n', corpusName, ks{k}, off(ks{k})); end
fprintf('B1|%s|END\n', corpusName);
end

function bump(m, key)
if isKey(m, key); m(key) = m(key) + 1; else; m(key) = 1; end
end

function [b, how] = findBinding(c, pp)
b = []; how = 'no';
try
    cs = c.getClass(pp{1});
catch
    how = 'noclass'; return;
end
if ~isfield(cs, 'fields'); how = 'nofields'; return; end
fl = cs.fields;
for k = 2:numel(pp)
    f = pickField(fl, pp{k});
    if isempty(f); how = sprintf('nofield_%s', pp{k}); return; end
    if k == numel(pp)
        if isfield(f, 'constraints') && isstruct(f.constraints) && isfield(f.constraints, 'binding')
            b = f.constraints.binding; how = 'yes';
        else
            how = 'nobinding';
        end
        return;
    end
    if ~isfield(f, 'fields'); how = sprintf('nosub_%s', pp{k}); return; end
    fl = f.fields;
end
end

function f = pickField(fl, name)
f = [];
if isstruct(fl)
    for k = 1:numel(fl)
        if isfield(fl(k), 'name') && strcmp(char(fl(k).name), name); f = fl(k); return; end
    end
elseif iscell(fl)
    for k = 1:numel(fl)
        x = fl{k};
        if isstruct(x) && isfield(x, 'name') && strcmp(char(x.name), name); f = x; return; end
    end
end
end

function [vals, absent] = leaves(x, pp, vals, absent)
if iscell(x)
    for c = 1:numel(x)
        [vals, absent] = leaves(x{c}, pp, vals, absent);
    end
    return;
end
if isempty(pp)
    if isstruct(x) && numel(x) > 1
        for e = 1:numel(x); vals{end+1} = x(e); end %#ok<AGROW>
    else
        vals{end+1} = x;
    end
    return;
end
if ~isstruct(x); return; end
for e = 1:numel(x)
    if ~isfield(x(e), pp{1})
        if numel(pp) == 1; absent = absent + 1; end
        continue;
    end
    [vals, absent] = leaves(x(e).(pp{1}), pp(2:end), vals, absent);
end
end

function [nm, nd] = nameNode(v)
nm = ''; nd = '';
if isstruct(v) && isscalar(v)
    if isfield(v, 'name') && (ischar(v.name) || isstring(v.name)); nm = strtrim(char(v.name)); end
    if isfield(v, 'node') && (ischar(v.node) || isstring(v.node)); nd = strtrim(char(v.node)); end
elseif ischar(v) || isstring(v)
    nm = strtrim(char(v));
elseif isnumeric(v) && isempty(v)
    nm = '<[]>';
end
nm = strrep(nm, '|', '/'); nd = strrep(nd, '|', '/');
if numel(nm) > 80; nm = nm(1:80); end
end
