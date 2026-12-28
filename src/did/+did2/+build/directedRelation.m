function doc = directedRelation(childId, parentId, relation, options)
%DIRECTEDRELATION A directed relation: CHILDID <RELATION> PARENTID.
%
%   DOC = did2.build.directedRelation(CHILDID, PARENTID, RELATION, ...) builds a
%   directed_relation between two entities, statements or data_type documents
%   (e.g. a probe `part_of` a subject, a cell `member_of` an ensemble).
%   RELATION is a term, or a name completed from the field's bound value set
%   when it matches one exactly.
%
%   Options:
%     'Order'             integer position among siblings, counted from 0
%                         (`directed_relation.order`; named `sequence` until
%                         did-schema T20). Omitted: -1, unordered
%     'Method'            a term (or a name): how the relation was established
%     'MethodParameters'  the settings of that method (did2.build.parameter /
%                         list); did-schema #88 only, where a relation's
%                         `method` is the block {term, parameters}
%     'TimeReferenceIds'  the id of the ONE shared `time_reference` saying
%                         when it held: a char id, or a cell of at most one
%                         ([a directed relation has one time], Jess Haley,
%                         2026-12-02: the list of T15 `multiple` is gone).
%                         Two or more are refused (did2:build:ruleViolated)
%     'TimeReference'     the relation's own time, INLINE: the struct an
%                         interaction's inline `time_reference` takes, e.g.
%                         struct('value', did2.build.timeValue(..., 'For',
%                         'directed_relation'), 'origin_relation', term)
%                         (did-schema#677; Decided by Jess Haley, 2026-12-27
%                         [a relation carries its own time]). Its edges are
%                         the relation's own, below. One time: an inline
%                         time beside a shared one ('TimeReferenceIds') is
%                         refused (did2:build:ruleViolated). As for a
%                         statement, it may instead be given as
%                         'Fields', struct('time_reference', ...)
%     'FrameIds'          the inline time's frame (`frame_id`): an epoch,
%                         the session, a study, the dataset or a group of
%                         epochs. An epoch scope is a time framed by the
%                         epoch ([the epoch of a relation is its time's
%                         frame], Jess Haley, 2026-12-27)
%     'OriginId'          the inline time's `origin_id`
%     'ClockOwnerId'      the inline time's `clock_owner_id`
%                         (the three edges may instead be given in 'Edges',
%                         as for a statement's inline time)
%     'EpochId'           DEPRECATED (warns did2:build:deprecatedOption):
%                         the epoch it is scoped to, the retiring
%                         `directed_relation.epoch_id`. Give the epoch as
%                         the frame of the relation's time instead
%                         ('TimeReference' and 'FrameIds'; [the epoch of a
%                         relation is its time's frame]). Still written
%                         while the loaded schema declares the edge; once
%                         did-schema retires it
%                         (Waltham-Data-Science/did-schema#652, step 4) it is
%                         refused (did2:build:retiredOption), never passed on
%                         as an edge the class does not declare
%     'ValueId'           a data_type document qualifying the relation
%     'Endpoints'         the child and parent documents, where the caller
%                         holds them (a cell of documents, or a
%                         containers.Map id -> body): the relation is then
%                         checked by did2.build.checkRelationEndpoints
%                         (strictMode 'RelationEndpointTypes', armed by
%                         default). An end not given is not checked
%     'Fields', 'Edges', 'SessionId' (required), 'Id', 'CreationTimestamp',
%     'Validate', 'SchemaCache' -- as did2.build.document.
%
%   See also did2.build.undirectedRelation.

arguments
    childId (1,:) char
    parentId (1,:) char
    relation
    options.Order = []
    options.Method = []
    options.MethodParameters = []
    options.TimeReferenceIds = {}
    options.TimeReference = []
    options.FrameIds = {}
    options.OriginId = ''
    options.ClockOwnerId = ''
    options.EpochId = ''
    options.ValueId = ''
    options.Endpoints = {}
    options.Fields (1,1) struct = struct()
    options.Edges = struct()
    options.SessionId (1,:) char = ''
    options.Id (1,:) char = ''
    options.CreationTimestamp (1,:) char = ''
    options.Validate (1,1) logical = true
    options.SchemaCache = []
end

fields = struct('relation', {relation});
% `order` counts from 0 (T14; Jess Haley, 2026-10-21 [author order from 0]),
% so 0 is a real position and -1 is "unordered" (did-schema: blank and
% default -1, as `positions_from`). An absent 'Order' writes -1 explicitly.
if isempty(options.Order)
    fields.order = -1;
else
    if ~isscalar(options.Order) || options.Order < 0 || options.Order ~= round(options.Order)
        error('did2:build:badOption', ...
            '''Order'' is a position counted from 0 (an integer >= 0); omit it for an unordered relation.');
    end
    fields.order = options.Order;
end
fields = methodFields(fields, options.Method, options.MethodParameters, options.SchemaCache);
% [a directed relation has one time] (Jess Haley, 2026-12-02), [a relation
% carries its own time] (2026-12-27): one shared time, or one inline time,
% never both and never two
shared = sharedTimeIds(options.TimeReferenceIds, options.Edges);
if numel(shared) > 1
    error('did2:build:ruleViolated', ...
        ['A directed relation has one time ([a directed relation has one time]); ' ...
         '%d shared times were given (%s). Give one.'], numel(shared), strjoin(shared, ', '));
end
if ~isAbsent(options.TimeReference) ...
        && ~(isstruct(options.TimeReference) && isscalar(options.TimeReference))
    error('did2:build:badOption', ...
        '''TimeReference'' is the inline time''s struct (e.g. struct(''value'', did2.build.timeValue(...))).');
end
if hasInlineTime(options.TimeReference)
    fields.time_reference = options.TimeReference;
end
inline = hasInlineTime(options.TimeReference) ...
    || (isfield(options.Fields, 'time_reference') && hasInlineTime(options.Fields.time_reference));
if inline && ~isempty(shared)
    error('did2:build:ruleViolated', ...
        ['A directed relation has one time: it names a shared time (`time_reference_id` %s) ' ...
         'and carries an inline `time_reference`; give one ([a directed relation has one time], ' ...
         '[a relation carries its own time]).'], shared{1});
end
if ~isAbsent(options.EpochId)
    % [the epoch of a relation is its time's frame] (Jess Haley,
    % 2026-12-27): `directed_relation.epoch_id` retires; did-schema#652 has
    % DID-matlab stop writing it before the schema drops the edge (step 4).
    % Once the loaded schema no longer declares the edge, the option is
    % refused with the replacement named (not did2:build:unknownEdge, which
    % would not say what to give instead)
    if ~declaresEdge(schemaCache(options.SchemaCache), 'directed_relation', 'epoch_id')
        error('did2:build:retiredOption', ...
            ['''EpochId'' is retired: the loaded schema''s directed_relation declares no ' ...
             '`epoch_id` (did-schema [the epoch of a relation is its time''s frame]). ' ...
             'Give ''TimeReference'' with ''FrameIds'' naming the epoch instead.']);
    end
    warning('did2:build:deprecatedOption', ...
        ['''EpochId'' is deprecated: the epoch of a relation is its time''s frame. ' ...
         'Give ''TimeReference'' with ''FrameIds'' naming the epoch instead ' ...
         '(did-schema [the epoch of a relation is its time''s frame]).']);
end
frames = options.FrameIds;
if ischar(frames) || isstring(frames)
    frames = cellstr(frames);
end
edges = struct('child_id', childId, 'parent_id', parentId, ...
    'time_reference_id', {options.TimeReferenceIds}, ...
    'frame_id', {frames}, 'origin_id', options.OriginId, ...
    'clock_owner_id', options.ClockOwnerId, ...
    'epoch_id', options.EpochId, 'value_id', options.ValueId);
options.Files = {};
doc = forward('directed_relation', fields, edges, options);
% did-schema did_v2_go_forward_class_audit.md [relation endpoints checked on
% build] (Jess Haley, 2026-12-15; VH-Lab/DID-matlab#642)
if ~isempty(options.Endpoints)
    did2.build.checkRelationEndpoints(doc, options.Endpoints, ...
        'SchemaCache', options.SchemaCache);
end
end

% -------------------------------------------------------------------------

function ids = sharedTimeIds(given, edges)
% the shared time ids given, by 'TimeReferenceIds' or in 'Edges' (a struct,
% or a cell of {name, id} pairs), empty ones dropped
ids = idList(given);
if isstruct(edges) && isfield(edges, 'time_reference_id')
    ids = [ids, idList(edges.time_reference_id)];
elseif iscell(edges) && ~isempty(edges)
    % N x 2 (or N x 3, with versions) rows of {name, id}, as
    % did2.build.document reads them, or one row of name, id, name, id, ...
    if any(size(edges, 2) == [2 3])
        pairs = edges(:, 1:2);
    else
        pairs = reshape(edges, 2, [])';
    end
    for k = 1:size(pairs, 1)
        if strcmp(char(pairs{k, 1}), 'time_reference_id')
            ids = [ids, idList(pairs{k, 2})]; %#ok<AGROW>
        end
    end
end
end

function ids = idList(v)
if isAbsent(v)
    ids = {};
    return;
end
if ischar(v) || isstring(v)
    v = cellstr(v);
end
if ~iscell(v)
    error('did2:build:badOption', ...
        '''TimeReferenceIds'' is a time_reference id, or a cell holding at most one.');
end
ids = reshape(cellfun(@char, v, 'UniformOutput', false), 1, []);
ids = ids(~cellfun(@isempty, ids));
end

function tf = hasInlineTime(t)
% a filled inline time: a non-empty scalar struct with at least one field
tf = isstruct(t) && isscalar(t) && ~isempty(fieldnames(t));
end

function tf = declaresEdge(cache, className, edgeName)
% does CLASSNAME, or a class in its chain, declare the edge EDGENAME
tf = false;
chain = cache.classChain(className);
for c = 1:numel(chain)
    s = cache.getClass(chain{c});
    if ~isstruct(s) || ~isfield(s, 'depends_on') || isempty(s.depends_on)
        continue;
    end
    deps = asDefs(s.depends_on);
    for k = 1:numel(deps)
        if isfield(deps{k}, 'name') && strcmp(char(deps{k}.name), edgeName)
            tf = true;
            return;
        end
    end
end
end
