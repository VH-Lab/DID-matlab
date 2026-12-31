function ix = termIndex(registry)
%TERMINDEX The term registry, indexed by node and by name.
%
%   IX = did2.schema.termIndex(REGISTRY) reads a parsed term_registry_meta.json
%   (DID-schema V_eta_term_registry_plan.md; tenet T19: a term already used in
%   an NDI dataset first, then an existing ontology, then a new EMPTY term) and
%   returns a struct:
%     present  false when the schema in use has no term registry (did-schema
%              main): nothing can be checked against it
%     count    the number of registered terms
%     byNode   curieKey(node) -> the registered term {node, name, status,
%              number_unit, equivalent, synonyms} (number_unit: [] or the {node, name}
%              of the unit the term's number takes; equivalent: a cellstr of
%              the ids in other vocabularies that mean the same thing, {} when
%              the row states none or the registry predates the column --
%              [term equivalents recorded], Jess Haley, 2026-10-27)
%     byName   did2.schema.termNameKey(name) -> EVERY registered term of that
%              name, a 1xN struct array in registry order (case, spaces,
%              underscores and hyphens ignored: [term names match ignoring
%              spacing], Jess Haley, 2026-10-29). N is 1 for a name one term
%              has, so the value is then the one term, as before. Two terms
%              may share a name when no one value list holds both ([one name
%              per term, per value list], Jess Haley, 2026-12-31;
%              VH-Lab/DID-matlab#785): no row hides another. Look a name up
%              with did2.schema.termByName, which resolves it within a value
%              list and refuses a name several terms share when there is none.
%     byEquivalent  curieKey(id) -> the registered term, for each id in a
%              row's `equivalent` list (a node a document written before the
%              row's node was chosen may still hold, e.g. NCIm:CL1445492 for
%              CHEBI:757169 carbogen)
%     bySynonym     termNameKey(synonym) -> the registered term, for each
%              entry in a row's `synonyms` list (spacing ignored, as byName)
%   Each registered term also carries `synonyms` (a cellstr, {} when none),
%   `canonical_unit` ([] or the {node, name} of the registered canonical unit
%   a number in this unit converts to) and `factor` ([] or the number that
%   multiplies it into that unit): the row's columns of the same names, []
%   when the row says false or predates them. did2.convert.toCanonical reads
%   them ([units convert through the registry], Jess Haley, 2026-12-21).
%   It also carries `offset` (0, or the number added after the factor, so
%   canonical = factor * value + offset): the row's `offset` column, 0 when
%   the row has none, says false or predates it. Only a unit whose zero is
%   not its canonical unit's zero has one: kelvin and degree Fahrenheit to
%   degree Celsius ([common units are registered], Jess Haley, 2026-12-27:
%   "kelvin and [degree Fahrenheit] need an offset rule so DID-matlab
%   `did2.convert.toCanonical` converts temperature"; VH-Lab/DID-matlab#743,
%   Waltham-Data-Science/did-schema#659).
%   byEquivalent and bySynonym are for a READER resolving what a user typed
%   ([entity search resolves a term through the registry], Jess Haley,
%   2026-11-30; VH-Lab/NDI-matlab#1332). termRegistered and registeredTerm
%   do not read them: an equivalent node or a synonym is not the registered
%   term, so a writer still refuses or rewrites it as before. A key already
%   taken in byNode or byName is not added to byEquivalent or bySynonym.
%
%   REGISTRY ([] = the shared schema cache's) is the struct jsondecode makes of
%   the file. With REGISTRY empty the index is built once per shared cache.
%
%   See also did2.schema.termByName, did2.schema.termRegistered,
%   did2.build.unregisteredTerms.

arguments
    registry = []   % a parsed term_registry_meta.json, or [] for the shared cache's
end

persistent lastCache lastIx
if isempty(registry)
    try
        c = did2.schema.cache.shared();
    catch
        ix = buildIndex(struct());
        return;
    end
    if ~isempty(lastCache) && isvalid(lastCache) && lastCache == c && ~isempty(lastIx)
        ix = lastIx;
        return;
    end
    ix = buildIndex(c.termRegistry);
    lastCache = c;
    lastIx = ix;
    return;
end
ix = buildIndex(registry);
end

% ===================== helpers =============================================

function ix = buildIndex(registry)
arguments
    registry % a parsed term_registry_meta.json
end

ix = struct('present', false, 'count', 0, ...
    'byNode', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'byName', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'byEquivalent', containers.Map('KeyType', 'char', 'ValueType', 'any'), ...
    'bySynonym', containers.Map('KeyType', 'char', 'ValueType', 'any'));
if ~isstruct(registry) || ~isscalar(registry) || ~isfield(registry, 'terms')
    return;
end
terms = registry.terms;
if isstruct(terms)
    terms = num2cell(terms);   % one row per cell: rows may differ in keys
end
ix.present = true;
rows = {};
for k = 1:numel(terms)
    t = terms{k};
    if ~isstruct(t) || ~isscalar(t)
        continue;
    end
    e = struct('node', textOf(t, 'node'), 'name', textOf(t, 'name'), ...
        'status', textOf(t, 'status'), 'number_unit', unitOf(t), ...
        'equivalent', {listOf(t, 'equivalent')}, 'synonyms', {listOf(t, 'synonyms')}, ...
        'canonical_unit', termOf(t, 'canonical_unit'), 'factor', factorOf(t), ...
        'offset', offsetOf(t));
    if ~isempty(e.node)
        ix.byNode(did2.schema.curieKey(e.node)) = e;
    end
    if ~isempty(e.name)
        key = did2.schema.termNameKey(e.name);
        if isKey(ix.byName, key)
            ix.byName(key) = [ix.byName(key), e];   % a shared name keeps every row
        else
            ix.byName(key) = e;
        end
    end
    rows{end+1} = e; %#ok<AGROW>
end
% the equivalents and synonyms after every row's own node and name, so a row's
% own node or name always wins over another row's equivalent or synonym
for k = 1:numel(rows)
    e = rows{k};
    for j = 1:numel(e.equivalent)
        key = did2.schema.curieKey(e.equivalent{j});
        if ~isempty(key) && ~isKey(ix.byNode, key) && ~isKey(ix.byEquivalent, key)
            ix.byEquivalent(key) = e;
        end
    end
    for j = 1:numel(e.synonyms)
        key = did2.schema.termNameKey(e.synonyms{j});
        if ~isempty(key) && ~isKey(ix.byName, key) && ~isKey(ix.bySynonym, key)
            ix.bySynonym(key) = e;
        end
    end
end
ix.count = numel(terms);
end

function c = listOf(s, f)
% The row's list F (`equivalent`, `synonyms`) as a cellstr ({} when none).
arguments
    s struct
    f {mustBeText}
end
c = {};
if ~isfield(s, f) || isempty(s.(f))
    return;
end
v = s.(f);
if ischar(v) || isstring(v)
    c = cellstr(v);
elseif iscell(v)
    c = v(cellfun(@(x) ischar(x) || (isstring(x) && isscalar(x)), v));
    c = cellfun(@char, c, 'UniformOutput', false);
end
c = reshape(c, 1, []);
end

function u = unitOf(s)
% The term's `number_unit` ({node, name}: the unit its number takes, [term-stated
% unit is generic], Jess Haley, 2026-10-26), or [] when the row states none
% (false, absent, or a registry that predates the field).
u = [];
if isfield(s, 'number_unit') && isstruct(s.number_unit) && isscalar(s.number_unit) ...
        && isfield(s.number_unit, 'name')
    u = struct('node', textOf(s.number_unit, 'node'), 'name', textOf(s.number_unit, 'name'));
end
end

function u = termOf(s, f)
% The row's {node, name} column F (`canonical_unit`), or [] when the row says
% false, has none, or predates the column.
u = [];
if isfield(s, f) && isstruct(s.(f)) && isscalar(s.(f)) && isfield(s.(f), 'node')
    u = struct('node', textOf(s.(f), 'node'), 'name', textOf(s.(f), 'name'));
end
end

function x = factorOf(s)
% The row's `factor`: a positive finite number, or [] (false, absent).
x = [];
if isfield(s, 'factor') && isnumeric(s.factor) && isscalar(s.factor) ...
        && isfinite(s.factor) && s.factor > 0
    x = double(s.factor);
end
end

function x = offsetOf(s)
% The row's `offset`: a finite number, or 0 (absent, false, empty, or not a
% finite number). It is added after the factor: canonical = factor * value +
% offset (degree Celsius = kelvin - 273.15).
x = 0;
if isfield(s, 'offset') && isnumeric(s.offset) && isscalar(s.offset) ...
        && isfinite(s.offset)
    x = double(s.offset);
end
end

function v = textOf(s, f)
arguments
    s struct
    f {mustBeText}
end

v = '';
if isfield(s, f) && ~isempty(s.(f)) && (ischar(s.(f)) || isstring(s.(f)))
    v = strtrim(char(s.(f)));
end
end
