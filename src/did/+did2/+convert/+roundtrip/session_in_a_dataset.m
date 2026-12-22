function [v1, spec] = session_in_a_dataset(bodies, ctx)
%SESSION_IN_A_DATASET Rebuild a v1 `session_in_a_dataset` from what the
%   migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.session_in_a_dataset(BODIES). V1 is the
%   membership record in NDI's v1 shape (session_in_a_dataset.json + base.json
%   at the locked NDI-matlab `main`, 3cb19a8, as +ndi/dataset.m writes it).
%   BODIES holds the bare `dataset` entity, the session's `directed_relation`
%   to it (`included_in`, or `part_of` on the field shape), and, when the
%   batch held it, the member SESSION's entity, from which the session's
%   reference is read back ([ingested session membership]; for a linked
%   session [linked session reference follows the ingested rule], Jess Haley,
%   2026-10-27):
%
%     base.id                       the relation's id, which is the v1 id
%                                   ([every v1 id survives], Jess Haley,
%                                   2026-10-27; minted before, and reported
%                                   lost)
%     base.session_id               the dataset entity's id (the parent)
%     base.datestamp                the relation's creation_timestamp
%     base.name                     '' (the writer sets none)
%     .session_id                   the relation's child
%     .is_linked                    1 for "database linking" (EMPTY:0000400),
%                                   0 for "database ingestion" (EMPTY:0000399)
%     .session_creator              'ndi.session.dir': the migrator converts
%                                   no other opener (carry-119) and writes no
%                                   "software class" ([session membership
%                                   stores no software class], Jess Haley,
%                                   2026-12-16, did-schema
%                                   did_v2_go_forward_class_audit.md); a
%                                   relation written before that line holds it
%                                   as the parameter EMPTY:0000401, which is
%                                   read when present
%     .session_creator_input2       the "Pathname" parameter (NCIT:C47922) of a
%                                   linked session, else ''
%     .session_reference            the session entity's local_identifier
%                                   (when that entity is in BODIES), else ''
%     .session_creator_input1..3    '' -- a non-empty v1 input the migrator
%                                   dropped can only have been a copy of the
%                                   session's reference or id ([session
%                                   membership records linked or ingested];
%                                   [session opener inputs]): spec.equivalents
%     .session_creator_input4..6    '' -- a non-empty one carries the
%                                   membership whole ([session opener inputs],
%                                   Jess Haley, 2026-10-27; carry-075)
%
%   Any other emitted document, or a relation or entity field this inverse
%   does not read, is unplaced.
%
%   THE DATASET ENTITY IS SHARED. Every dataset-level source mints a bare
%   dataset entity on the dataset's id (private/jBareDataset), and
%   did2.convert.resolveDatasetEntities keeps one per id, the richest; it also
%   writes the dataset's own session reference into its `local_identifier`
%   ([dataset session reference], Jess Haley, 2026-10-22). So in the
%   whole-batch round trip (did2.convert.roundtrip.wholeBatch, which hands
%   CTX, the index of the final batch) the dataset entity this source names
%   holds fields other documents gave it: with CTX, its `global_identifier`,
%   `local_identifier` and `name` are not reported as this source's.
%   The member SESSION entity is another source's document: with CTX, the
%   session the relation's child names is read from the batch for
%   `session_reference` (read, never placed). When no final document is
%   that session (a sharded run: another shard holds it), its reference is
%   read from CTX.context_session_references, the v1 sessions of the other
%   shards (wholeBatch 'SessionContext'; Soph run 50941402390 shard 0 read
%   29 memberships' session_reference and input1 lost without it).
%   Test code run 41322059537
%   (failures B 13, Dab 14, JH 2): the sample lost session_reference and
%   session_creator_input1 and reported the dataset's identifiers unplaced.
%
%   See also did2.convert.roundtrip.check,
%            did2.convert.migrators_j.session_in_a_dataset.

arguments
    bodies cell
    ctx = []
end

spec = emptySpec();
v1 = struct();
rel = [];
ds = [];
used = false(1, numel(bodies));
for k = 1:numel(bodies)
    if isempty(rel) && strcmp(classNameOf(bodies{k}), 'directed_relation')
        rel = bodies{k};
        used(k) = true;
    elseif isempty(ds) && isEntityOfType(bodies{k}, 'dataset')
        ds = bodies{k};
        used(k) = true;
    end
end
if isempty(rel) || isempty(ds)
    spec.unplaced{end+1} = 'the dataset entity and its membership relation were not both emitted';
    return;
end
child = firstId(rel, 'child_id');
parent = firstId(rel, 'parent_id');
[dsBase, dsEntity] = rebuildBase(ds);
if ~strcmp(parent, dsBase.id)
    spec.unplaced{end+1} = 'the relation''s parent is not the dataset entity';
end
dsOwn = {'type', 'entity_type'};   % the type: `entity_type` after did-schema renames it
if ~isempty(ctx)
    dsOwn = [dsOwn, {'global_identifier', 'global_identifiers', 'local_identifier', 'name'}];   % shared (above)
end
spec.unplaced = [spec.unplaced, others(dsEntity, dsOwn, 'dataset entity')];
handle = did2.build.vocabularyHandle('relation', getIn(did2.document.blockOf(rel, 'directed_relation'), 'relation'));
if ~any(strcmp(handle, {'included_in', 'part_of'}))
    spec.unplaced{end+1} = sprintf('the relation is "%s", not included_in', handle);
end
spec.unplaced = [spec.unplaced, others(ownBlockOf(rel, 'directed_relation'), ...
    {'relation', 'order', 'method'}, 'directed_relation')];
spec.unplaced = [spec.unplaced, others(ownBlockOf(rel, 'relation'), {'method'}, 'relation')];
[mterm, params] = methodOf(rel);
[mnode, ~] = termParts(mterm);
linked = [];
if sameCurie(mnode, 'EMPTY:0000400')
    linked = 1;
elseif sameCurie(mnode, 'EMPTY:0000399')
    linked = 0;
else
    spec.unplaced{end+1} = sprintf('the relation''s method "%s" is neither ingestion nor linking', mnode);
end
% [session membership stores no software class] (Jess Haley, 2026-12-16): no
% parameter names the opener, and the one opener that converts is
% ndi.session.dir; a parameter written before the line is read below
creator = 'ndi.session.dir';
path = '';
params = asCell(params);
for k = 1:numel(params)
    [vnode, vname] = termParts(getIn(params{k}, 'variable'));
    txt = fieldText(params{k}, 'text');
    if sameCurie(vnode, 'EMPTY:0000401')
        creator = txt;
    elseif sameCurie(vnode, 'NCIT:C47922') && isequal(linked, 1)
        path = txt;
    else
        spec.unplaced{end+1} = sprintf('method parameter "%s" has no v1 field', vname);
    end
end
reference = '';
for k = find(~used)
    if isEntityOfType(bodies{k}, 'session') && strcmp(char(getIn(did2.document.blockOf(bodies{k}, 'base'), 'id')), child)
        used(k) = true;
        if ~isempty(linked)
            [~, se] = rebuildBase(bodies{k});
            reference = fieldText(se, 'local_identifier');
        end
    end
end
if isempty(reference) && ~isempty(linked) && ~isempty(ctx)
    se = ctxDoc(ctx, child);
    if ~isempty(se) && isEntityOfType(se, 'session')
        [~, seEntity] = rebuildBase(se);
        reference = fieldText(seEntity, 'local_identifier');
    elseif isempty(se) && isfield(ctx, 'context_session_references') ...
            && isa(ctx.context_session_references, 'containers.Map') ...
            && isKey(ctx.context_session_references, child)
        % the session is in ANOTHER SHARD (wholeBatch 'SessionContext'): its
        % entity's local_identifier is its v1 reference (migrators_j.session),
        % the value the migrator compared before dropping session_reference
        reference = ctx.context_session_references(child);
    end
end
for k = find(~used)
    spec.unplaced{end+1} = sprintf('emitted document %d (%s) has no role in a session_in_a_dataset', ...
        k, classNameOf(bodies{k}));
end
base = rebuildBase(rel);
v1.document_class = struct('class_name', 'session_in_a_dataset');
v1.depends_on = [];
v1.base = struct('id', base.id, 'session_id', parent, 'name', '', ...
    'datestamp', base.datestamp);
blk = struct('session_id', child, 'session_reference', reference, ...
    'is_linked', linked, 'session_creator', creator);
for n = 1:6
    blk.(sprintf('session_creator_input%d', n)) = '';
end
blk.session_creator_input2 = path;
v1.session_in_a_dataset = blk;
copies = {child};
if ~isempty(reference); copies{end+1} = reference; end
for n = 1:3
    if n == 2 && isequal(linked, 1)
        continue;
    end
    spec.equivalents(end+1) = struct('path', sprintf('session_in_a_dataset.session_creator_input%d', n), ...
        'values', {copies}, 'why', ['an input that restates the session''s reference or ' ...
        'id is dropped as a copy ([session membership records linked or ingested], ' ...
        'Jess Haley, 2026-10-25)']);
end
end

function id = firstId(body, name)
ids = edgeIds(body, name);
id = '';
if ~isempty(ids); id = ids{1}; end
end

function [term, params] = methodOf(rel)
% the relation's method {term, parameters}: in the `relation` block on the
% did-schema #88 shape, in the leaf block before it
term = [];
params = [];
for blk = {'relation', 'directed_relation'}
    m = getIn(did2.document.blockOf(rel, blk{1}), 'method');
    if isstruct(m) && isscalar(m) && (isfield(m, 'term') || isfield(m, 'parameters'))
        if isfield(m, 'term'); term = m.term; end
        if isfield(m, 'parameters'); params = m.parameters; end
        return;
    elseif ~isempty(m)
        term = m;
        params = getIn(did2.document.blockOf(rel, blk{1}), 'method_parameters');
        return;
    end
end
end
