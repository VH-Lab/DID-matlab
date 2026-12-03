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
%     passed to checkBinding (armed; a verbatim local copy of the private
%     static did2.schema.cache.checkBinding, below) with the binding read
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
                checkBinding(vals{v}, bind{k}, P{k}, c.curieRegistry);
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

% ---- VERBATIM COPIES of did2.schema.cache private statics (DID-matlab V2 5850a152,
% src/did/+did2/+schema/cache.m), renamed to local functions: checkBinding is
% Access=private, so the census cannot call it. Only "did2.schema.cache.<name>("
% for these five names was rewritten to "<name>(".
% cache.m lines 2733-2893
function checkBinding(value, binding, qualifiedName, registry)
    % checkBinding - #32 (T8). Enforce what a `constraints.binding`
    %   ACTUALLY STATES, and nothing more.
    %
    %   REGISTRY (optional; [] = the shared cache's) is the parsed
    %   CURIE_lookups_meta.json. A member of an inline set is
    %   matched on its node by did2.schema.curieKey, so a prefix
    %   matches by key, spelling or synonym, ignoring case
    %   (DID-schema V_eta_prefix_spelling_plan.md, signed
    %   2026-10-19): `ncit:C175887` is a member of a set that lists
    %   `NCIT:C175887`.
    %
    %   T8 wants controlled vocabularies hard-validated: a value
    %   resolved against an admissible set through the binding
    %   registry. That validator does not exist and cannot be
    %   written here -- the admissible set for `variable` lives in
    %   NDIC.txt, which moved to VH-Lab/ndi-ontology-matlab
    %   (2c19bf24c). So MEMBERSHIP IN AN ONTOLOGY IS OUT OF SCOPE.
    %
    %   What a binding can state without any ontology loaded is:
    %     values     an inline admissible set, enumerated on the
    %                field itself -- membership IS checkable, the
    %                set is right there
    %     node_form  a lexical rule on the value's `node` slot;
    %                `curie` = must look like `prefix:local`
    %   and this function checks exactly those two. It does NOT
    %   check that a CURIE's prefix expands (that is
    %   check_binding_governance.py B8, schema-side) and it does
    %   NOT reach the registry.
    %
    %   THREE GATES, ALL OF WHICH MUST OPEN, so that a binding that
    %   says nothing checkable cannot reject anything:
    %     1. strictMode('BindingConformance') -- DISARMED by
    %        default. See strictMode for why: no census has ever
    %        measured a binding violation, so the cost is unknown,
    %        and seven fields carry strength:required inline sets.
    %     2. strength == 'required'. `preferred` and `suggested`
    %        are advisory BY DEFINITION; a validator that rejected
    %        them would make the word meaningless. This is why the
    %        three fields #32 bound (variable/method/purpose,
    %        `preferred`) do not reject even with the switch armed.
    %     3. the binding names something checkable. A binding of
    %        {strength: required} alone, or one whose only content
    %        is `keyed_by` or `term_set`, has nothing behind it --
    %        check_binding_governance.py B9 counts exactly these --
    %        so it returns rather than inventing a rule.
    %
    %   THREE DISTINCT ERROR IDS, for the same reason #38 got its
    %   own: a corpus quarantine histogram has to stay legible, and
    %   "the value is absent" and "the value is present but not
    %   shaped like a term reference" are different repairs.
    %     did2:validation:bindingValueMissing    nothing there
    %     did2:validation:bindingNodeMalformed   node is not a CURIE
    %                                            (an EMPTY node is
    %                                            malformed, not
    %                                            missing, when a name
    %                                            is present -- the
    %                                            document said
    %                                            something, it just
    %                                            did not say anything
    %                                            resolvable)
    %     did2:validation:bindingValueNotInSet   not in `values`
    %
    %   NEVER EXECUTED. There is no MATLAB in the environment this
    %   was written in. See testBindingConformance.m.
    if nargin < 4
        registry = [];
    end
    if ~did2.schema.cache.strictMode('BindingConformance')
        return;
    end
    if ~isstruct(binding) || ~isscalar(binding)
        return;
    end
    strength = '';
    if isfield(binding, 'strength') && ~isempty(binding.strength) ...
            && (ischar(binding.strength) || isstring(binding.strength))
        strength = char(binding.strength);
    end
    if ~strcmp(strength, 'required')
        return;
    end

    hasSet = isfield(binding, 'values') && ~isempty(binding.values);
    hasForm = false;
    if isfield(binding, 'node_form') && ~isempty(binding.node_form) ...
            && (ischar(binding.node_form) || isstring(binding.node_form))
        % Only `curie` is defined. An unknown node_form is
        % TOLERATED rather than treated as a failure: a schema
        % written by newer tooling must not make old code reject
        % documents it does not understand.
        hasForm = strcmpi(char(binding.node_form), 'curie');
    end
    if ~(hasSet || hasForm)
        return;
    end

    [terms, readable] = bindingTerms(value);
    if ~readable
        % A binding on a shape this function cannot read as a term
        % reference (numeric, arbitrary struct). Tolerated, exactly
        % as validateTypeShape tolerates an unknown type: the
        % mismatch is a schema defect, and reporting it as a
        % binding violation would put it in the wrong histogram row.
        return;
    end
    if isempty(terms)
        error('did2:validation:bindingValueMissing', ...
            ['Field "%s" carries a required binding and has no ' ...
             'value at all.'], qualifiedName);
    end

    memberNodes = {};
    memberNames = {};
    memberKeys = {};
    if hasSet
        [memberNodes, memberNames] = ...
            bindingMembers(binding.values);
        if any(~cellfun(@isempty, memberNodes))
            index = did2.schema.curiePrefixIndex(registry);
            memberKeys = cellfun(@(n) did2.schema.curieKey(n, index), ...
                memberNodes, 'UniformOutput', false);
        end
    end

    for k = 1:numel(terms)
        node = strtrim(terms(k).node);
        name = strtrim(terms(k).name);
        if isempty(node) && isempty(name)
            error('did2:validation:bindingValueMissing', ...
                ['Field "%s" carries a required binding and its ' ...
                 'value is blank.'], qualifiedName);
        end
        if hasForm && ~isCurieToken(node)
            error('did2:validation:bindingNodeMalformed', ...
                ['Field "%s" is bound with node_form "curie", so ' ...
                 'its `node` must be a CURIE (prefix:local); got ' ...
                 '"%s" (name "%s").'], qualifiedName, node, name);
        end
        if hasSet
            inSet = false;
            if ~isempty(node)
                inSet = any(strcmp(node, memberNodes));
                if ~inSet && ~isempty(memberKeys)
                    inSet = any(strcmp( ...
                        did2.schema.curieKey(node, index), memberKeys));
                end
            end
            if ~inSet && ~isempty(name)
                inSet = any(strcmp(name, memberNames));
            end
            if ~inSet
                error('did2:validation:bindingValueNotInSet', ...
                    ['Field "%s" value (node "%s", name "%s") is ' ...
                     'not a member of the %d-member admissible ' ...
                     'set the binding declares.'], ...
                    qualifiedName, node, name, numel(memberNames));
            end
        end
    end
end
% cache.m lines 2895-2942
function [terms, readable] = bindingTerms(value)
    % bindingTerms - read a field value as zero or more
    %   {node, name} term references.
    %
    %   READABLE is returned separately from an empty TERMS so that
    %   "this value holds no term" and "this function cannot read
    %   this shape" stay distinguishable -- collapsing them would
    %   let an unreadable value be reported as a missing one, which
    %   is the reassuring direction.
    %
    %   Both wire shapes occur in V_eta: an `ontology_term` field is
    %   a struct with node/name, while `epoch_bounded_reference`'s
    %   bound `epoch_clock` is plain char. A char value has no node,
    %   so its whole content is read as the NAME.
    terms = struct('node', {}, 'name', {});
    readable = false;
    if isstruct(value)
        if ~isfield(value, 'node') && ~isfield(value, 'name')
            return;
        end
        readable = true;
        for k = 1:numel(value)
            terms(end + 1) = struct( ...
                'node', charOf(value(k), 'node'), ...
                'name', charOf(value(k), 'name')); %#ok<AGROW>
        end
    elseif ischar(value) || isstring(value)
        readable = true;
        items = cellstr(string(value));
        for k = 1:numel(items)
            terms(end + 1) = struct('node', '', 'name', items{k}); %#ok<AGROW>
        end
    elseif iscell(value)
        if ~all(cellfun(@(c) ischar(c) || isstring(c), value(:)))
            return;
        end
        readable = true;
        for k = 1:numel(value)
            terms(end + 1) = struct('node', '', ...
                'name', char(string(value{k}))); %#ok<AGROW>
        end
    elseif isnumeric(value) && isempty(value)
        % jsondecode renders JSON `[]` -- and every blank_value
        % spelled that way -- as an empty double. That IS a value
        % slot with nothing in it, so it is readable and empty.
        readable = true;
    end
end
% cache.m lines 2944-2977
function [nodes, names] = bindingMembers(values)
    % bindingMembers - normalise a binding's `values` list to two
    %   cellstrs. A member is either a {node, name} NodeRef or a
    %   bare string; BOTH occur in V_eta today
    %   (check_binding_governance.py B4 counts the three fields
    %   where the shape disagrees with the field's declared type),
    %   so a reader that assumed one of them would silently pass
    %   every value of the other.
    nodes = {};
    names = {};
    if isstruct(values)
        for k = 1:numel(values)
            nodes{end + 1} = charOf(values(k), 'node'); %#ok<AGROW>
            names{end + 1} = charOf(values(k), 'name'); %#ok<AGROW>
        end
    elseif iscell(values)
        for k = 1:numel(values)
            v = values{k};
            if isstruct(v) && isscalar(v)
                nodes{end + 1} = charOf(v, 'node'); %#ok<AGROW>
                names{end + 1} = charOf(v, 'name'); %#ok<AGROW>
            elseif ischar(v) || isstring(v)
                nodes{end + 1} = ''; %#ok<AGROW>
                names{end + 1} = char(string(v)); %#ok<AGROW>
            end
        end
    elseif ischar(values) || isstring(values)
        items = cellstr(string(values));
        for k = 1:numel(items)
            nodes{end + 1} = ''; %#ok<AGROW>
            names{end + 1} = items{k}; %#ok<AGROW>
        end
    end
end
% cache.m lines 2979-2988
function s = charOf(st, fieldName)
    % charOf - a struct field as trimmed char, '' when absent.
    s = '';
    if isstruct(st) && isscalar(st) && isfield(st, fieldName)
        v = st.(fieldName);
        if ischar(v) || (isstring(v) && isscalar(v))
            s = strtrim(char(v));
        end
    end
end
% cache.m lines 2990-3012
function tf = isCurieToken(s)
    % isCurieToken - true when S looks like `prefix:local`.
    %
    %   THIS PATTERN IS SHARED WITH DID-schema. It is character for
    %   character the CURIE_PATTERN literal in
    %   tools/check_binding_governance.py, because `node_form:
    %   curie` is DECLARED there and ENFORCED here, and one grammar
    %   implemented twice is how `did_clocktype` came to mean two
    %   different things in two files. DID-schema
    %   tests/test_binding_governance.py
    %   ::test_the_curie_grammar_is_identical_in_cache_m reads this
    %   line out of this file and fails if the two drift.
    %
    %   Deliberately loose on the local part: OBO uses digits
    %   (UBERON:0000955), OWL-Time uses camelCase names
    %   (time:intervalDuring). It says NOTHING about whether the
    %   prefix expands -- that is a separate, schema-side check.
    pattern = '^[A-Za-z][A-Za-z0-9_.\-]*:[A-Za-z0-9_][A-Za-z0-9_.\-]*$';
    tf = false;
    if ischar(s) || (isstring(s) && isscalar(s))
        tf = ~isempty(regexp(char(s), pattern, 'once'));
    end
end
