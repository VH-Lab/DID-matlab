function report = walkedSessionCensus(migrated, bodies, sourceOutputs, batchPassOutputs, options)
%WALKEDSESSIONCENSUS The walked sessions of a migrated corpus against each entity's v1 session.
%
%   REPORT = did2.database.walkedSessionCensus(MIGRATED, BODIES,
%   SOURCEOUTPUTS, BATCHPASSOUTPUTS) is the acceptance check of [session index
%   walks relations] (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-11): "on every corpus, for every such entity, compare
%   the derived sessions with its v1 `base.session_id` and report every
%   mismatch by id". REPORT ONLY: it writes nothing and asserts nothing.
%
%   MIGRATED is a migration's final documents (result.migrated: did2.document
%   objects or structs), BODIES the v1 source bodies (JSON text or structs, in
%   the order the migration read them), SOURCEOUTPUTS result.source_outputs
%   (input_index, output_ids) and BATCHPASSOUTPUTS result.batch_pass_outputs
%   (id: the v1 source's id, output_ids), [] when absent.
%
%   The session index of MIGRATED is derived as the database derives it
%   (did2.database.deriveSessionMembership, stated mode, with the binding
%   registry's `passes` and its placement columns: [session placement is its
%   own column], [relations place by link and by containment], Jess Haley,
%   2026-12-11); the entities it places by the walk (VIA relation_link or
%   relation_containment) are compared with the base.session_id of the v1
%   body each came from (its source, by the two output lists).
%
%   Options:
%     Passes     containers.Map relation node/name -> passes (default: read
%                from the loaded schema's binding registry)
%     Placement  the struct did2.database.relationPlacement returns
%                (default: read from the loaded schema's binding registry)
%     Stated     logical (default: did2.schema.cache.shared().sessionIsStated())
%
%   REPORT, denominator first:
%     measured        false when membership is not stated (nothing walks):
%                     every count below is then NaN, never 0
%     documents       the migrated documents read
%     entities        of them, v2 entities
%     walked          entities given sessions by the walk
%     compared        walked entities with a v1 source carrying a session
%     agree           derived sessions are exactly {v1 session}
%     agree_and_more  the v1 session is one of several derived
%     mismatch        the v1 session is not among the derived
%     no_v1_source    walked entities no v1 body became (minted): not compared
%     v1_no_session   walked entities whose v1 source has no base.session_id
%     mismatches      struct array (id, derived, v1_session, v1_id) of every
%                     mismatch, and of every agree_and_more (field `kind`)
%     containment_walked  walked entities given sessions as the child of a
%                     containment row (VIA relation_containment): parts
%                     placed in the sessions of their whole
%     containment_beyond_v1  of the compared, parts placed by containment
%                     in a session that is not their v1 session (whether a
%                     part takes sessions of its whole from before it
%                     existed, [relations place by link and by containment])
%     containment_beyond_v1_ids  their ids
%     not_walked_entities  v2 entities with no session at all after the walk
%
%   See also did2.database.deriveSessionMembership.

arguments
    migrated cell
    bodies cell
    sourceOutputs = []
    batchPassOutputs = []
    options.Passes = []
    options.Placement = []
    options.Stated = []
end

report = struct('measured', false, 'documents', numel(migrated), 'entities', NaN, ...
    'walked', NaN, 'compared', NaN, 'agree', NaN, 'agree_and_more', NaN, 'mismatch', NaN, ...
    'no_v1_source', NaN, 'v1_no_session', NaN, ...
    'mismatches', struct('id', {}, 'kind', {}, 'derived', {}, 'v1_session', {}, 'v1_id', {}), ...
    'not_walked_entities', NaN, 'containment_walked', NaN, 'containment_beyond_v1', NaN, ...
    'containment_beyond_v1_ids', {{}});
stated = options.Stated;
if isempty(stated)
    stated = false;
    try
        stated = did2.schema.cache.shared().sessionIsStated();
    catch
    end
end
if ~stated
    return;
end
passes = options.Passes;
if isempty(passes)
    passes = registryPasses();
end
place = options.Placement;
if isempty(place)
    place = did2.database.relationPlacement('');
    try
        place = did2.database.relationPlacement(did2.schema.cache.shared().schemaPath);
    catch
    end
end

n = numel(migrated);
facts = repmat(struct('id', '', 'chain', {{}}, 'edges', struct('name', {}, 'target', {}), ...
    'v1', false, 'v1Session', '', 'type', [], 'relation', [], 'distributive', false, ...
    'timeValue', [], 'order', []), 1, n);
for k = 1:n
    facts(k) = factOf(migrated{k}, k);
end
[rows, derivation] = did2.database.deriveSessionMembership(facts, passes, [], true, place);
report.measured = true;
isEntity = arrayfun(@(f) any(strcmp(f.chain, 'entity')) && ~f.v1, facts);
report.entities = nnz(isEntity);
isWalk = ismember(rows.via, {'relation_link', 'relation_containment'});
walkedIds = unique(rows.document_id(isWalk));
walkedIds = reshape(walkedIds, 1, []);
report.walked = numel(walkedIds);
isPart = strcmp(rows.via, 'relation_containment');
report.containment_walked = numel(unique(rows.document_id(isPart)));
member = unique(rows.document_id);
report.not_walked_entities = nnz(isEntity & ~ismember({facts.id}, member));
report.derivation = derivation;

% output id -> v1 body index
srcOf = containers.Map('KeyType', 'char', 'ValueType', 'double');
v1IndexById = containers.Map('KeyType', 'char', 'ValueType', 'double');
if isstruct(sourceOutputs)
    for k = 1:numel(sourceOutputs)
        r = sourceOutputs(k);
        if isfield(r, 'id') && ~isempty(r.id)
            v1IndexById(char(r.id)) = double(r.input_index);
        end
        out = r.output_ids;
        if ischar(out); out = {out}; end
        for j = 1:numel(out)
            srcOf(char(out{j})) = double(r.input_index);
        end
    end
end
if isstruct(batchPassOutputs)
    for k = 1:numel(batchPassOutputs)
        r = batchPassOutputs(k);
        if ~isKey(v1IndexById, char(r.id)); continue; end
        out = r.output_ids;
        if ischar(out); out = {out}; end
        for j = 1:numel(out)
            if ~isKey(srcOf, char(out{j}))
                srcOf(char(out{j})) = v1IndexById(char(r.id));
            end
        end
    end
end

report.compared = 0; report.agree = 0; report.agree_and_more = 0; report.mismatch = 0;
report.no_v1_source = 0; report.v1_no_session = 0; report.containment_beyond_v1 = 0;
for k = 1:numel(walkedIds)
    id = walkedIds{k};
    derived = reshape(unique(rows.session_id(strcmp(rows.document_id, id))), 1, []);
    idx = NaN;
    if isKey(srcOf, id)
        idx = srcOf(id);
    elseif isKey(v1IndexById, id)
        idx = v1IndexById(id);   % an id the migration kept
    end
    if isnan(idx) || idx < 1 || idx > numel(bodies)
        report.no_v1_source = report.no_v1_source + 1;
        continue;
    end
    [v1sid, v1id] = v1SessionOf(bodies{idx});
    if isempty(v1sid)
        report.v1_no_session = report.v1_no_session + 1;
        continue;
    end
    report.compared = report.compared + 1;
    fromWhole = reshape(unique(rows.session_id(isPart & strcmp(rows.document_id, id))), 1, []);
    if any(~strcmp(fromWhole, v1sid))
        report.containment_beyond_v1 = report.containment_beyond_v1 + 1;
        report.containment_beyond_v1_ids{end+1} = id;
    end
    if isequal(derived, {v1sid})
        report.agree = report.agree + 1;
        continue;
    elseif any(strcmp(derived, v1sid))
        report.agree_and_more = report.agree_and_more + 1;
        kind = 'agree_and_more';
    else
        report.mismatch = report.mismatch + 1;
        kind = 'mismatch';
    end
    report.mismatches(end+1) = struct('id', id, 'kind', kind, ...
        'derived', {derived}, 'v1_session', v1sid, 'v1_id', v1id);
end
end

% -----------------------------------------------------------------------------
function f = factOf(d, order)
% what deriveSessionMembership reads, from one document (either layout), as
% did2.database.sqlitedb/membershipFacts reads it from the store
if isa(d, 'did2.document')
    p = d.toStruct();
elseif ischar(d) || isstring(d)
    p = jsondecode(char(d));
else
    p = d;
end
f = struct('id', '', 'chain', {{}}, 'edges', struct('name', {}, 'target', {}), ...
    'v1', false, 'v1Session', '', 'type', [], 'relation', [], 'distributive', false, ...
    'timeValue', [], 'order', order);
f.id = char(did2.document.idOf(p));
dc = p.document_class;
chain = {char(dc.class_name)};
if isfield(dc, 'superclasses') && ~isempty(dc.superclasses)
    sc = dc.superclasses;
    if isstruct(sc); sc = num2cell(sc); end
    for k = 1:numel(sc)
        if isstruct(sc{k}) && isfield(sc{k}, 'class_name')
            chain{end+1} = char(sc{k}.class_name); %#ok<AGROW>
        end
    end
end
f.chain = chain;
if isfield(p, 'depends_on') && ~isempty(p.depends_on)
    dep = p.depends_on;
    if isstruct(dep); dep = num2cell(dep); end
    names = {}; targets = {};
    for k = 1:numel(dep)
        e = dep{k};
        t = '';
        if isfield(e, 'value'); t = e.value; elseif isfield(e, 'document_id'); t = e.document_id; end
        if iscell(t); t = t(:)'; else; t = {t}; end
        for j = 1:numel(t)
            names{end+1} = char(e.name); %#ok<AGROW>
            targets{end+1} = char(t{j}); %#ok<AGROW>
        end
    end
    f.edges = struct('name', names, 'target', targets);
end
f.v1 = ~did2.schema.isV2Stamp(p);
if f.v1
    if isfield(p, 'base') && isfield(p.base, 'session_id') && ischar(p.base.session_id)
        f.v1Session = p.base.session_id;
    end
    return;
end
flat = ~isfield(p, 'base') && isfield(p, 'id');
if flat
    f.type = firstField(p, {'entity_type', 'type'}, chain, 'entity');
    f.relation = firstField(p, {'relation'}, chain, {'relation', 'directed_relation', 'undirected_relation'});
    dv = firstField(p, {'distributive'}, chain, 'statement');
    if any(strcmp(chain, 'time_reference'))
        f.timeValue = firstField(p, {'value'}, chain, 'time_reference');
    elseif any(strcmp(chain, 'interaction')) && isfield(p, 'time_reference') && isstruct(p.time_reference) ...
            && isfield(p.time_reference, 'value')
        f.timeValue = p.time_reference.value;
    end
else
    f.type = blockField(p, {'entity'}, 'type');
    f.relation = blockField(p, {'directed_relation', 'undirected_relation', 'clock_alignment'}, 'relation');
    dv = blockField(p, {'statement'}, 'distributive');
    if any(strcmp(chain, 'time_reference'))
        f.timeValue = blockField(p, {'time_reference'}, 'value');
    elseif any(strcmp(chain, 'interaction'))
        tr = blockField(p, {'interaction'}, 'time_reference');
        if isstruct(tr) && isfield(tr, 'value'); f.timeValue = tr.value; end
    end
end
f.distributive = (isnumeric(dv) || islogical(dv)) && isscalar(dv) && dv ~= 0;
end

function v = firstField(p, names, chain, classes)
v = [];
if ~any(ismember(cellstr(classes), chain))
    return;
end
for k = 1:numel(names)
    if isfield(p, names{k}) && ~isempty(p.(names{k}))
        v = p.(names{k});
        return;
    end
end
end

function v = blockField(p, blocks, name)
v = [];
for k = 1:numel(blocks)
    if isfield(p, blocks{k}) && isstruct(p.(blocks{k})) && isfield(p.(blocks{k}), name)
        v = p.(blocks{k}).(name);
        return;
    end
end
end

function [sid, id] = v1SessionOf(body)
sid = ''; id = '';
try
    if ischar(body) || isstring(body)
        body = jsondecode(char(body));
    end
    if isfield(body, 'base')
        if isfield(body.base, 'session_id'); sid = char(body.base.session_id); end
        if isfield(body.base, 'id'); id = char(body.base.id); end
    end
catch
end
end

function m = registryPasses()
% relation node (and name) -> passes, from the loaded schema's binding
% registry, as did2.database.sqlitedb/passesMap reads it
m = containers.Map('KeyType', 'char', 'ValueType', 'char');
try
    cache = did2.schema.cache.shared();
    f = did2.schema.cache.registryFileIn(cache.schemaPath, 'binding_registry_meta.json');
    reg = jsondecode(fileread(f));
catch
    return;
end
if ~isstruct(reg) || ~isfield(reg, 'relation_bindings'); return; end
rb = reg.relation_bindings;
if isstruct(rb); rb = num2cell(rb); end
for k = 1:numel(rb)
    b = rb{k};
    if ~isstruct(b) || ~isfield(b, 'passes') || ~isfield(b, 'relation') ...
            || ~(ischar(b.passes) || isstring(b.passes))
        continue;
    end
    t = b.relation;
    if isstruct(t) && isfield(t, 'node') && ~isempty(t.node) && ~isKey(m, char(t.node))
        m(char(t.node)) = char(b.passes);
    end
    if isstruct(t) && isfield(t, 'name') && ~isempty(t.name) && ~isKey(m, char(t.name))
        m(char(t.name)) = char(b.passes);
    end
end
end
