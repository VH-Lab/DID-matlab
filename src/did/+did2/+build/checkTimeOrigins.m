function checkTimeOrigins(time, docs)
%CHECKTIMEORIGINS The time-model rules that need the documents a time points at.
%
%   did2.build.checkTimeOrigins(TIME, DOCS) raises did2:build:ruleViolated
%   when TIME breaks one of the halves of the time-model rules that one
%   document cannot show (Decided by Jess Haley, 2026-11-30 [time combinations
%   refused by rule], did-schema did_v2_go_forward_class_audit.md; design in
%   did-schema #306). +build/private/checkRules.m checks the per-document
%   halves under the same names when a class declares them.
%
%     origin_acyclic           following `origin_id` from TIME through DOCS
%                              never comes back to a document already passed
%                              ("acyclic", #306 item 3)
%     relative_reading_owner   a relative reading (a cell with `seconds`)
%                              whose origin -- the `origin_id`, else the one
%                              `frame_id` (the origin defaults to the frame,
%                              #306 item 3) -- is an epoch or a device entity
%                              names its clock's owner by `clock_owner_id`
%                              ([time readings have no clock term]: "an owner
%                              device is required when the origin is an epoch
%                              or a device")
%     reading_one_epoch_frame  a time with a reading does not have as its one
%                              frame a group entity (a group of epochs, T20):
%                              its frame then lists several epochs. Several
%                              `frame_id` edges are the per-document half.
%
%   TIME is a document carrying a time: a shared `time_reference` (a block
%   holding `value.start` / `value.end`, [time fields are value start and
%   end]) or an interaction with an inline `time_reference`; both name
%   `frame_id`, `origin_id` and `clock_owner_id` as their own edges
%   (private/timeReading has the field names). DOCS holds the documents those edges name:
%   every document on TIME's origin chain and, when TIME has a reading, its
%   origin and its frame. A document the check needs and DOCS does not hold
%   is an error naming it (did2:build:ruleViolated), never a pass: a check
%   that cannot see the origin has not checked it. TIME and each of DOCS are
%   built document structs (did2.build.*) or did2.document objects.
%
%   did2.build never has these documents at hand when it builds one, so a
%   caller that holds them (a migrator, an import) calls this, as with
%   did2.build.checkDoseIngredients and did2.build.checkPipelineMembers.
%
%   See also did2.build.document, did2.build.checkPipelineMembers.

arguments
    time
    docs
end

time = asStruct(time);
if ~iscell(docs)
    if isstruct(docs); docs = num2cell(docs(:)'); else; docs = {docs}; end
end
bodies = cellfun(@asStruct, docs, 'UniformOutput', false);
byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(bodies)
    b = bodies{k};
    if isstruct(b) && isfield(b, 'base') && isfield(b.base, 'id') && ~isempty(b.base.id)
        byId(char(b.base.id)) = k;
    end
end
me = '';
if isfield(time, 'base') && isfield(time.base, 'id')
    me = char(time.base.id);
end
if ~isempty(me) && ~isKey(byId, me)
    bodies{end+1} = time;
    byId(me) = numel(bodies);
end

% ---- origin_acyclic ---------------------------------------------------------
chainIds = {me};
cur = time;
while true
    next = edgeIdsOf(cur, 'origin_id');
    if isempty(next)
        break;
    end
    if numel(next) > 1
        fail('origin_acyclic', me, sprintf( ...
            'document %s names %d `origin_id` edges; a time counts from one origin.', ...
            chainIds{end}, numel(next)));
    end
    if any(strcmp(chainIds, next{1}))
        loop = [chainIds(find(strcmp(chainIds, next{1}), 1):end), next(1)];
        fail('origin_acyclic', me, sprintf( ...
            'the `origin_id` chain loops: %s.', strjoin(loop, ' -> ')));
    end
    chainIds{end+1} = next{1}; %#ok<AGROW>
    cur = need(byId, bodies, next{1}, 'origin_acyclic', me, 'on its origin chain');
end

t = timeReading(time);
if ~t.hasReading
    return;
end
frames = edgeIdsOf(time, 'frame_id');

% ---- relative_reading_owner -------------------------------------------------
if any(strcmp(t.kinds, 'relative')) && isempty(edgeIdsOf(time, 'clock_owner_id'))
    origin = edgeIdsOf(time, 'origin_id');
    what = 'origin';
    if isempty(origin) && isscalar(frames)
        origin = frames;   % the origin defaults to the frame
        what = 'frame (its origin by default)';
    end
    if isscalar(origin)
        o = need(byId, bodies, origin{1}, 'relative_reading_owner', me, ['its ' what]);
        kind = entityKind(o);
        if any(strcmp(kind, {'epoch', 'device'}))
            fail('relative_reading_owner', me, sprintf( ...
                ['the reading counts seconds from %s %s, a %s, so it names whose clock ' ...
                 'counted them (`clock_owner_id`).'], what, origin{1}, kind));
        end
    end
end

% ---- reading_one_epoch_frame ------------------------------------------------
if isscalar(frames)
    f = need(byId, bodies, frames{1}, 'reading_one_epoch_frame', me, 'its frame');
    if strcmp(entityKind(f), 'group')
        fail('reading_one_epoch_frame', me, sprintf( ...
            ['the time''s frame %s is a group entity (several epochs), so the time ' ...
             'carries no reading; a reading belongs on one epoch''s time.'], frames{1}));
    end
end
end

% =============================================================================

function b = need(byId, bodies, id, ruleName, me, role)
if ~isKey(byId, id)
    fail(ruleName, me, sprintf( ...
        'document %s (%s) is not among the documents given, so the rule cannot be checked.', ...
        id, role));
end
b = bodies{byId(id)};
end

function k = entityKind(b)
% the entity's type handle ('epoch', 'device', 'group', ...), by node; '' for
% a document that is not an entity
k = '';
if isstruct(b) && isfield(b, 'entity') && isstruct(b.entity) && isscalar(b.entity) ...
        && isfield(b.entity, 'type')
    k = char(did2.build.vocabularyHandle('entity_type', b.entity.type));
end
end

function s = asStruct(d)
if isa(d, 'did2.document')
    s = d.documentProperties;
else
    s = d;
end
end

function fail(ruleName, where, message)
error('did2:build:ruleViolated', '%s (time %s): %s', ruleName, where, message);
end
