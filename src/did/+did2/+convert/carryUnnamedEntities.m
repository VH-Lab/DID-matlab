function [result, report] = carryUnnamedEntities(result, v1Bodies, options)
%CARRYUNNAMEDENTITIES Place by participation, or carry whole as v1, each entity no interaction in its session names.
%
%   CHANGED 2026-12-22 (VH-Lab/DID-matlab#726; did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-22 [time places
%   statements, participation places entities]: "An entity is in a unit
%   when a placed statement names it, or a relation states it (`participates
%   in` a session or an epoch, for any entity ...)"; [a carry kept for
%   missing placement is reported]: did-schema #610 "is to revisit how such
%   entities are placed"). By default ('Unplaced', 'participate'), an entity
%   this pass would carry is no longer carried: it STAYS v2, with the
%   assertions about it, and gets one `participates in` (RO:0000056)
%   relation to its v1 source's base.session_id, minted as
%   migrators_j/private/jParticipatesIn mints a subject's or a rig's (id from
%   the entity and the session). Only where that relation can be written
%   (did2.convert.writesParticipation: membership is stated and the registry
%   binds RO:0000056) and the v1 source names a session. An entity whose v1
%   source names no session cannot be placed: it is carried whole as v1, as
%   before, and reported by id with the reason ([a carry kept for missing
%   placement is reported]). 'Unplaced', 'carry' keeps the carry of
%   [an unnamed probe stays carried as v1] (2026-12-20) for every candidate.
%   The report adds `entities_placed`, `participation_written` and
%   `placed_entity_ids`.
%
%   [RESULT, REPORT] = did2.convert.carryUnnamedEntities(RESULT, V1BODIES)
%   takes the WHOLE migrated set after NDI's second pass (RESULT.migrated, a
%   cell of did2.document; RESULT.source_outputs, pass 1's rows from
%   did2.convert.v1_to_v2) and the v1 input of pass 1 (V1BODIES, indexed as
%   source_outputs.input_index indexes it). Every `entity` that no
%   interaction in its session names is taken out of the v2 set, together
%   with the assertions about it, and the v1 documents they were migrated
%   from are carried whole as v1 (stamped did_v1) in their place.
%
%   THE DECISIONS. did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-01 [an entity no interaction names is
%   carried for mapping]: "generic migration carries whole as v1, with carry
%   kind `needs_mapping`, any entity that no interaction in its session
%   names, together with the assertions about it, so v1's session membership
%   is kept and the dataset's own import maps them; no v2 document points at
%   such a carried entity". Under [session membership is stated, not stored]
%   such an entity has no stated session. When it runs: at the END of
%   ndi.migrate.local, after the second pass ([unnamed-entity carry runs
%   after the second pass], Jess Haley, 2026-12-10, as relayed to this build;
%   the decision line is not yet in the audit).
%
%   CALLED ON BOTH SIDES. NDI-matlab's ndi.migrate.local calls it after its
%   second pass; DID's batch chain (did2.unittest.helpers.runCorpusDiscovery,
%   testCorpusPRED, testFixtureCorpus) calls it LAST, with 'WhenStated' true,
%   so the corpus runs carry an unnamed probe as v1 the way NDI does. Decided
%   by Jess Haley, 2026-12-20 [an unnamed probe stays carried as v1] (as
%   relayed to this build; tracked in VH-Lab/DID-matlab#706): [unnamed devices
%   carry as v1] holds in both repositories and replaces [a probe nothing names
%   states its session]; no `participates in` is written for such a probe.
%   Without the carry, DID's chain left PRED's `rayostim` a v2 device in no
%   session (the session-orphan gate's finding, 2026-12-20). DID's chain has
%   no NDI second pass, so an entity only an NDI second-pass interaction
%   names (a stimulus presentation's stimulator, say) is unnamed here; the
%   report's carried_entity_ids lists every carry, so a corpus run shows it.
%
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   BATCH-PASS-CONSUMES: NONE -- it migrates no did_v1 class: it puts back,
%       whole as v1, the sources of entities pass 1 already migrated
%   BATCH-PASS-EMITS: NONE -- it mints no v2 document; the v1 sources it
%       carries are stamped did_v1
%   ---------------------------------------------------------------------
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py).
%   BATCH-PASS-READS: entity(as the end of the chain leaves it),
%       interaction(as the end of the chain leaves it),
%       assertion(as the end of the chain leaves it),
%       directed_relation(participates in)
%   BATCH-PASS-ADDS: did_v1(the carried v1 sources of unnamed entities),
%       directed_relation(participates in from an unnamed entity to its v1
%       session)
%   BATCH-PASS-CHANGES: NONE -- it edits no document
%   BATCH-PASS-REMOVES: entity(no interaction in its session names it),
%       assertion(about such an entity)
%
%   The reads are qualified on purpose: it reads the WHOLE set every other
%   pass has left, so it is last; what an earlier pass removed is not there
%   to read.
%
%   WHAT IS READ.
%     an entity      a document whose class chain holds `entity`, other than
%                    one of type session, dataset or epoch (a session or
%                    dataset is what membership is stated against; an epoch
%                    is framed by its session, [epoch time is its start on a
%                    shared clock], and the decision line says it is not
%                    carried).
%     an interaction a document whose class chain holds `interaction`
%                    (observation, manipulation, calculation).
%     names          any depends_on edge of the interaction targets the
%                    entity's id.
%     in its session the interaction's session equals the entity's, read by
%                    OPTIONS.SessionOf (default did2.convert.sessionOf, which
%                    on a stated schema reads did2.convert.sessionLedger). An
%                    unknown session on either side counts as the same session:
%                    the carry is never made on a session that was not read.
%     assertions     documents whose class chain holds `assertion` and whose
%                    `entity_id` edge names the entity.
%
%   AN ENTITY THAT STATES ITS SESSION IS NOT A CANDIDATE. Decided by Jess
%   Haley, 2026-12-11 [every subject states its session] (which replaces
%   [an entity no interaction names is carried for mapping] for subjects)
%   and [every rig states its session]: a subject or a rig has a
%   "participates in" (RO:0000056) relation to each session it belongs to,
%   so its session is stated and it is not carried. An entity that is the
%   child of such a relation in the set (any v2 `directed_relation` whose
%   relation is participates_in, by node) is counted in `entities_stated`
%   and is not unnamed, whatever interactions name it.
%
%   WHEN AN ENTITY IS NOT CARRIED (refused, not guessed; each counted):
%     * another v2 document that is not carried with it points at it or at
%       an assertion about it (carrying it would leave that edge pointing at
%       a v1 document): `refused_pointed_at`;
%     * one of its documents has no v1 source in source_outputs (minted by a
%       batch pass or by the second pass), so there is nothing to carry:
%       `refused_no_v1_source`;
%     * a v1 source it came from also became a document that is not carried
%       (carrying that source whole would state that document twice):
%       `refused_source_shared`.
%   These are applied until nothing changes, since refusing one entity can
%   keep a document another entity's carry depended on.
%
%   THE CARRY. Each v1 source is appended to RESULT.migrated once, stamped
%   did_v1, and noted in the run's migration report
%   (did2.convert.migrationReport 'carried') under OPTIONS.CarryRow with kind
%   `needs_mapping`. The v2 documents it became leave RESULT.migrated.
%
%   Options:
%     CarryRow     the carry register row (default 'carry-206', did-schema's
%                  row for [an entity no interaction names is carried for
%                  mapping]).
%     SessionOf    function handle SID = F(DOC) (default
%                  @did2.convert.sessionOf).
%     SourceOutputs  pass 1's source_outputs, when RESULT no longer holds them
%                  (default RESULT.source_outputs).
%     Unplaced     'participate' (default) or 'carry': what becomes of an
%                  entity no interaction in its session names (see CHANGED
%                  above)
%     WhenStated   (default false) true: carry only where membership is stated
%                  (did2.schema.cache sessionIsStated), as ndi.migrate.local
%                  calls it; on a schema that stores the session id the report
%                  says so (`ran` false, `why`) and nothing is carried. DID's
%                  batch chain passes true.
%
%   The report is also attached as RESULT.unnamed_entity_carry, the batch
%   chain's report field.
%
%   REPORT (the denominator first):
%     ran, documents_seen, entities_seen, interactions_seen, assertions_seen,
%     entities_stated (entities a participates_in relation places), entities_unnamed,
%     entities_placed (unnamed entities given a participates in instead of
%     being carried), participation_written, placed_entity_ids,
%     entities_carried, assertions_carried,
%     v1_sources_carried, v2_documents_removed, refused_pointed_at,
%     refused_no_v1_source, refused_source_shared, carried_entity_ids,
%     carry_row.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).
%
%   See also: did2.convert.sessionOf, did2.convert.migrationReport.

arguments
    result (1,1) struct
    v1Bodies = {}
    options.CarryRow (1,:) char = 'carry-206'
    options.SessionOf = @did2.convert.sessionOf
    options.SourceOutputs = []
    options.WhenStated (1,1) logical = false
    options.Unplaced (1,:) char {mustBeMember(options.Unplaced, {'participate', 'carry'})} = 'participate'
end

if options.WhenStated && ~did2.schema.cache.shared().sessionIsStated()
    report = struct('ran', false, 'why', ['membership is not stated (the ' ...
        'schema stores the session id): nothing is carried'], 'documents_seen', 0, ...
        'entities_seen', 0, 'interactions_seen', 0, 'assertions_seen', 0, ...
        'entities_stated', 0, 'entities_unnamed', 0, 'entities_placed', 0, ...
        'participation_written', 0, 'placed_entity_ids', {{}}, 'entities_carried', 0, ...
        'assertions_carried', 0, 'v1_sources_carried', 0, 'v2_documents_removed', 0, ...
        'refused_pointed_at', 0, 'refused_no_v1_source', 0, 'refused_source_shared', 0, ...
        'carried_entity_ids', {{}}, 'carry_row', options.CarryRow);
else
    [result, report] = carryCore(result, v1Bodies, options);
end
result.unnamed_entity_carry = report;
end

function [result, report] = carryCore(result, v1Bodies, options)
% the carry itself (see the help above)

report = struct('ran', true, 'why', '', 'documents_seen', 0, 'entities_seen', 0, ...
    'interactions_seen', 0, 'assertions_seen', 0, 'entities_stated', 0, 'entities_unnamed', 0, ...
    'entities_placed', 0, 'participation_written', 0, 'placed_entity_ids', {{}}, ...
    'entities_carried', 0, 'assertions_carried', 0, 'v1_sources_carried', 0, ...
    'v2_documents_removed', 0, 'refused_pointed_at', 0, ...
    'refused_no_v1_source', 0, 'refused_source_shared', 0, ...
    'carried_entity_ids', {{}}, 'carry_row', options.CarryRow);
if ~isfield(result, 'migrated') || isempty(result.migrated)
    return;
end
docs = result.migrated;
n = numel(docs);
report.documents_seen = n;

% ---- read each document once -------------------------------------------
ids = cell(1, n); sids = cell(1, n); edges = cell(1, n);
isEntity = false(1, n); isInteraction = false(1, n); isAssertion = false(1, n);
isV2 = false(1, n);
statedChildren = {};   % the children of participates_in relations
for k = 1:n
    b = bodyOf(docs{k});
    ids{k} = '';
    sids{k} = '';
    edges{k} = struct('name', {}, 'target', {});
    if ~isstruct(b)
        continue;
    end
    ids{k} = char(did2.document.idOf(b));
    edges{k} = edgesOf(b);
    isV2(k) = isV2Body(b);
    if ~isV2(k)
        continue;   % a document carried as v1 is neither carried again nor read as naming
    end
    chain = chainOf(b);
    isInteraction(k) = any(strcmp(chain, 'interaction'));
    isAssertion(k) = any(strcmp(chain, 'assertion'));
    isEntity(k) = any(strcmp(chain, 'entity')) && ~isStandingEntity(b);
    if any(strcmp(chain, 'directed_relation')) && isParticipatesIn(b)
        statedChildren = [statedChildren, {edges{k}(strcmp({edges{k}.name}, 'child_id')).target}]; %#ok<AGROW>
    end
    if isEntity(k) || isInteraction(k)
        sids{k} = char(options.SessionOf(docs{k}));
    end
end
report.entities_seen = nnz(isEntity);
report.interactions_seen = nnz(isInteraction);
report.assertions_seen = nnz(isAssertion);

% ---- the unnamed entities ----------------------------------------------
named = false(1, n);
% [every subject states its session], [every rig states its session]: an
% entity a participates_in relation places is not unnamed
stated = isEntity & ismember(ids, statedChildren);
report.entities_stated = nnz(stated);
named(stated) = true;
for k = find(isInteraction)
    for t = {edges{k}.target}
        hit = find(strcmp(ids, t{1}) & isEntity);
        for h = hit
            if isempty(sids{k}) || isempty(sids{h}) || strcmp(sids{k}, sids{h})
                named(h) = true;
            end
        end
    end
end
candidates = find(isEntity & ~named);
report.entities_unnamed = numel(candidates);
if isempty(candidates)
    return;
end

% ---- each candidate's documents: it and the assertions about it ---------
group = cell(1, n);
for e = candidates
    g = e;
    for k = find(isAssertion)
        sel = strcmp({edges{k}.name}, 'entity_id') & strcmp({edges{k}.target}, ids{e});
        if any(sel)
            g(end+1) = k; %#ok<AGROW>
        end
    end
    group{e} = g;
end

% ---- the v1 source of each document (pass 1's source_outputs) ----------
rows = options.SourceOutputs;
if isempty(rows) && isfield(result, 'source_outputs')
    rows = result.source_outputs;
end
srcOf = containers.Map('KeyType', 'char', 'ValueType', 'double');   % v2 id -> row
if isstruct(rows)
    for r = 1:numel(rows)
        if isfield(rows(r), 'carried') && isequal(rows(r).carried, true)
            continue;   % already carried as v1 by pass 1
        end
        outs = rows(r).output_ids;
        if ischar(outs); outs = {outs}; end
        for j = 1:numel(outs)
            srcOf(char(outs{j})) = r;
        end
    end
end

% ---- refuse until nothing changes --------------------------------------
carry = candidates;
why = containers.Map('KeyType', 'double', 'ValueType', 'char');
changed = true;
while changed
    changed = false;
    inSet = false(1, n);
    for e = carry
        inSet(group{e}) = true;
    end
    keepIdx = true(1, numel(carry));
    for i = 1:numel(carry)
        e = carry(i);
        g = group{e};
        reason = '';
        % a v2 document outside the carry points at it or its assertions
        for k = find(isV2 & ~inSet)
            if any(ismember({edges{k}.target}, ids(g)))
                reason = 'pointed_at';
                break;
            end
        end
        % every document has a v1 source, and each source's outputs all go
        if isempty(reason)
            for k = g
                if ~isKey(srcOf, ids{k})
                    reason = 'no_v1_source';
                    break;
                end
                outs = rows(srcOf(ids{k})).output_ids;
                if ischar(outs); outs = {outs}; end
                for j = 1:numel(outs)
                    o = find(strcmp(ids, char(outs{j})), 1);
                    if ~isempty(o) && ~inSet(o)
                        reason = 'source_shared';
                        break;
                    end
                end
                if ~isempty(reason); break; end
            end
        end
        if ~isempty(reason)
            keepIdx(i) = false;
            why(e) = reason;
            changed = true;
        end
    end
    carry = carry(keepIdx);
end
reasons = values(why);
report.refused_pointed_at = nnz(strcmp(reasons, 'pointed_at'));
report.refused_no_v1_source = nnz(strcmp(reasons, 'no_v1_source'));
report.refused_source_shared = nnz(strcmp(reasons, 'source_shared'));
if isempty(carry)
    return;
end

% ---- placed by participation instead (CHANGED 2026-12-22, see the help) --
v1 = asCell(v1Bodies);
placing = strcmp(options.Unplaced, 'participate') && did2.convert.writesParticipation();
if placing
    placed = false(1, numel(carry));
    added = {};
    for i = 1:numel(carry)
        e = carry(i);
        body = v1Source(rows(srcOf(ids{e})), v1);
        sid = v1SessionOf(body);
        if isempty(sid)
            continue;   % nothing places it: carried below, and reported
        end
        stamp = '';
        if isfield(body, 'base') && isstruct(body.base) && isfield(body.base, 'datestamp')
            stamp = char(body.base.datestamp);
        end
        opts = {'Id', did2.convert.mintId(['participates in|' sid], ids{e}), 'Validate', false};
        if ~isempty(stamp)
            opts = [opts, {'CreationTimestamp', stamp}]; %#ok<AGROW>
        end
        rel = did2.build.directedRelation(ids{e}, sid, ...
            did2.build.term('RO:0000056', 'participates in'), opts{:});
        if ~isa(rel, 'did2.document')
            rel = did2.document(rel);   % did2.build returns the body
        end
        added{end+1} = rel; %#ok<AGROW>
        placed(i) = true;
        report.placed_entity_ids{end+1} = ids{e};
    end
    report.entities_placed = nnz(placed);
    report.participation_written = numel(added);
    result.migrated = [reshape(docs, 1, []), added];
    docs = result.migrated;
    carry = carry(~placed);
    if isempty(carry)
        if isfield(result, 'summary') && isstruct(result.summary) && isfield(result.summary, 'migrated_count')
            result.summary.migrated_count = numel(result.migrated);
        end
        return;
    end
end

% ---- the carry ----------------------------------------------------------
drop = false(1, n);
srcRows = [];
for e = carry
    g = group{e};
    drop(g) = true;
    report.entities_carried = report.entities_carried + 1;
    report.assertions_carried = report.assertions_carried + numel(g) - 1;
    report.carried_entity_ids{end+1} = ids{e};
    for k = g
        srcRows(end+1) = srcOf(ids{k}); %#ok<AGROW>
    end
end
srcRows = unique(srcRows, 'stable');
carried = {};
for r = srcRows
    idx = rows(r).input_index;
    if idx < 1 || idx > numel(v1)
        error('did2:convert:carryUnnamedEntities:noSource', ...
            'source_outputs row %d names input %d, but %d v1 bodies were given.', ...
            r, idx, numel(v1));
    end
    body = v1{idx};
    if ischar(body) || isstring(body)
        body = jsondecode(char(body));
    elseif isa(body, 'did2.document')
        body = body.toStruct();
    end
    if isfield(body, 'document_class') && isstruct(body.document_class)
        body.document_class.schema_version = 'did_v1';
    end
    carried{end+1} = did2.document(body); %#ok<AGROW>
    cls = '';
    if isfield(rows(r), 'class_name'); cls = char(rows(r).class_name); end
    why = sprintf(['[%s] needs_mapping: it became an entity no interaction in its ' ...
        'session names, or an assertion about one ([an entity no interaction ' ...
        'names is carried for mapping])'], options.CarryRow);
    if placing
        % [a carry kept for missing placement is reported]: the reason it
        % could not be placed by participation instead
        why = [why ', and its v1 document names no session, so no "participates ' ...
            'in" can place it ([a carry kept for missing placement is reported])'];
    end
    did2.convert.migrationReport('carried', char(rows(r).id), cls, options.CarryRow, why);
end
report.v1_sources_carried = numel(carried);
report.v2_documents_removed = nnz(drop);
drop = [drop, false(1, numel(docs) - numel(drop))];   % the relations written above stay
result.migrated = [reshape(docs(~drop), 1, []), carried];
if isfield(result, 'summary') && isstruct(result.summary) && isfield(result.summary, 'migrated_count')
    result.summary.migrated_count = numel(result.migrated);
end
end

% ===================== helpers =============================================

function body = v1Source(row, v1)
% the v1 body of a source_outputs ROW, decoded ([] when out of range)
body = [];
idx = row.input_index;
if idx < 1 || idx > numel(v1)
    return;
end
body = v1{idx};
if ischar(body) || isstring(body)
    body = jsondecode(char(body));
elseif isa(body, 'did2.document')
    body = body.toStruct();
end
end

function sid = v1SessionOf(body)
% the v1 base.session_id of BODY ('' when none)
sid = '';
if isstruct(body) && isfield(body, 'base') && isstruct(body.base) ...
        && isfield(body.base, 'session_id') && ~isempty(body.base.session_id)
    sid = char(body.base.session_id);
end
end

function b = bodyOf(d)
b = [];
if isa(d, 'did2.document')
    b = d.toStruct();
elseif isstruct(d) && isscalar(d)
    b = d;
end
end

function tf = isV2Body(b)
tf = isfield(b, 'document_class') && isstruct(b.document_class) ...
    && isfield(b.document_class, 'schema_version') ...
    && ~strcmp(char(b.document_class.schema_version), 'did_v1');
end

function chain = chainOf(b)
chain = {};
dc = b.document_class;
if isfield(dc, 'class_name'); chain{end+1} = char(dc.class_name); end
if isfield(dc, 'superclasses') && ~isempty(dc.superclasses)
    s = dc.superclasses;
    if isstruct(s)
        s = num2cell(s);
    end
    for k = 1:numel(s)
        if isstruct(s{k}) && isfield(s{k}, 'class_name')
            chain{end+1} = char(s{k}.class_name); %#ok<AGROW>
        elseif ischar(s{k})
            chain{end+1} = s{k}; %#ok<AGROW>
        end
    end
end
end

function tf = isStandingEntity(b)
% a session, dataset or epoch entity: never carried here (see the header)
tf = false;
t = did2.document.entityTypeOf(b);   % either layout, `entity_type` or `type`
if isempty(t)
    return;
end
if iscell(t) && ~isempty(t); t = t{1}; end
if ~(isstruct(t) || ischar(t) || isstring(t))
    return;
end
for kind = {'session', 'dataset', 'epoch'}
    if did2.build.isVocabulary(t, 'entity_type', kind{1})   % by node (L2)
        tf = true;
        return;
    end
end
end

function tf = isParticipatesIn(b)
% a directed_relation whose relation is participates_in (RO:0000056), by node
tf = false;
try
    r = did2.document.blockOf(b, 'directed_relation');
catch
    return;
end
if isstruct(r) && isscalar(r) && isfield(r, 'relation') && ~isempty(r.relation)
    t = r.relation;
    if iscell(t); t = t{1}; end
    tf = did2.build.isVocabulary(t, 'relation', 'participates_in');
end
end

function e = edgesOf(b)
e = struct('name', {}, 'target', {});
if ~isfield(b, 'depends_on') || isempty(b.depends_on)
    return;
end
deps = b.depends_on;
if isstruct(deps)
    deps = num2cell(deps);
end
for k = 1:numel(deps)
    d = deps{k};
    if ~isstruct(d) || ~isfield(d, 'name')
        continue;
    end
    for key = {'document_id', 'value', 'id'}
        if isfield(d, key{1}) && ~isempty(d.(key{1}))
            v = d.(key{1});
            if ischar(v) || (isstring(v) && isscalar(v))
                e(end+1) = struct('name', char(d.name), 'target', char(v)); %#ok<AGROW>
            elseif iscell(v)
                for j = 1:numel(v)
                    e(end+1) = struct('name', char(d.name), 'target', char(v{j})); %#ok<AGROW>
                end
            end
            break;
        end
    end
end
end

function c = asCell(v)
if iscell(v)
    c = v;
elseif isstruct(v)
    c = num2cell(v);
elseif isempty(v)
    c = {};
else
    c = {v};
end
end
