function [bodies, viewed] = timeReferenceView(bodies, others)
%TIMEREFERENCEVIEW Read time-model `time_reference` documents as today's shape.
%
%   [BODIES, VIEWED] = did2.convert.roundtrip.timeReferenceView(BODIES, OTHERS)
%   returns BODIES (a cell of document structs) with every document of the
%   time model's one class, `time_reference` (did-schema #306; Decided by Jess
%   Haley, 2026-11-30 [one time reference class]; 2026-12-01 [time fields are
%   value start and end]), replaced by the `relative_time_reference` that
%   today's migration writes for the same v1 clock, so that every round-trip
%   inverse, which reads today's shape, reads both. VIEWED counts the
%   documents replaced. OTHERS (optional) is a cell of further documents in
%   which an origin or a frame is looked up (the whole batch); BODIES are
%   looked in too. Nothing else changes: a document of any other class, and a
%   `time_reference` this view cannot place on a v1 clock, are returned as
%   given, and the inverse then reports it as it reports any reference it
%   cannot read (unplaced), never as a match.
%
%   This is the read half of step 1 of the time-model pass (siblings first,
%   did-schema CLAUDE.md section 3): DID-matlab reads both shapes before
%   did-schema declares the class and before any migrator writes it.
%
%   THE v1 CLOCK, from origin and owner ([time readings have no clock term]:
%   "The four clock terms stay registered for reading and rebuilding v1 clock
%   types, which readers derive from origin and owner"):
%     seconds, origin an epoch           dev_local_time ([epoch device-clock
%       (the `origin_id`, else the one   reading]: the device's per-epoch
%       `frame_id`)                      clock, origin the epoch)
%     seconds, origin a device           dev_global_time (the device's own
%                                        continuous clock)
%     datetime with `Z` or a zone        utc (an instant)
%     datetime with no zone              exp_global_time ([a date reading is
%                                        an ISO date-time, zone only when
%                                        known]: Dab's exp_global_time)
%     no reading, one frame              no clock: `relation` intervalDuring
%                                        the frame ("during the session",
%                                        [no epoch is during the session])
%   A seconds reading from anything else (a session, an interaction) is not
%   placed: no v1 clock is decided for it. v1 stores a date clock's t0_t1 as
%   a MATLAB datenum in days, which today's shape keeps unchanged in
%   `seconds` (VH-Lab/DID-matlab#567); the view writes the datenum of the
%   `datetime` there (did2.build.datetimeReading, exact for a datenum written
%   to microseconds), so the inverses rebuild v1's numbers.
%
%   The view's `referent_id` is the origin (seconds) or the one frame (a
%   date, or no reading), as today's writers set it. A time an EPOCH HOLDS
%   (an epoch entity in BODIES or OTHERS names it by `time_reference_id`)
%   is a device's extent on that epoch, which today's did2.convert.epochMint
%   refers to the device: its `referent_id` is the `clock_owner_id`, or, with
%   no owner, the epoch's session (an untied extent), as
%   did2.convert.resolveTimeModel writes them (step 3). `clock_tolerance` stays
%   where both shapes keep it. A time whose `start` and `end` are of
%   different kinds, or a date that cannot be read, is not placed.
%
%   See also did2.convert.roundtrip.check, did2.convert.roundtrip.wholeBatch,
%            did2.build.datetimeReading.

if nargin < 2 || isempty(others)
    others = {};
end
viewed = 0;
if ~iscell(bodies)
    return;
end
isTime = false(1, numel(bodies));
for k = 1:numel(bodies)
    isTime(k) = isNewTime(bodies{k});
end
if ~any(isTime)
    return;
end
pool = [reshape(bodies, 1, []), reshape(others, 1, [])];
byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(pool)
    id = idOf(pool{k});
    if ~isempty(id) && ~isKey(byId, id)
        byId(id) = k;
    end
end
% the epoch that holds each time (its `time_reference_id`), for the extents
% (read only for the times in BODIES, and the entity type only of a document
% that names one: the pool is the whole batch)
holder = containers.Map('KeyType', 'char', 'ValueType', 'double');
wanted = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = find(isTime)
    id = idOf(bodies{k});
    if ~isempty(id); wanted(id) = true; end
end
for k = 1:numel(pool)
    if ~isstruct(pool{k}) || ~isfield(pool{k}, 'entity')
        continue;
    end
    tr = edges(pool{k}, 'time_reference_id');
    hit = tr(cellfun(@(t) isKey(wanted, t) && ~isKey(holder, t), tr));
    if ~isempty(hit) && strcmp(entityKind(pool{k}), 'epoch')
        for t = 1:numel(hit); holder(hit{t}) = k; end
    end
end
for k = find(isTime)
    [v, ok] = viewOf(bodies{k}, pool, byId, holder);
    if ok
        bodies{k} = v;
        viewed = viewed + 1;
    end
end
end

% =============================================================================

function tf = isNewTime(b)
tf = isstruct(b) && isscalar(b) && isfield(b, 'document_class') ...
    && isstruct(b.document_class) && isfield(b.document_class, 'class_name') ...
    && strcmp(char(b.document_class.class_name), 'time_reference');
end

function [b, ok] = viewOf(b, pool, byId, holder)
ok = false;
value = struct();
if isfield(b, 'time_reference') && isstruct(b.time_reference) && isscalar(b.time_reference) ...
        && isfield(b.time_reference, 'value') && isstruct(b.time_reference.value)
    value = b.time_reference.value;
end
s = cellOf(value, 'start');
e = cellOf(value, 'end');
origins = edges(b, 'origin_id');
frames = edges(b, 'frame_id');
old = struct();
referent = '';
if isempty(s) && isempty(e)
    if ~isscalar(frames)
        return;
    end
    old.relation = struct('node', 'time:intervalDuring', 'name', 'intervalDuring');
    referent = frames{1};
elseif kindOf(s) == "seconds" && (isempty(e) || kindOf(e) == "seconds")
    o = origins;
    if isempty(o) && isscalar(frames)
        o = frames;
    end
    if ~isscalar(o) || ~isKey(byId, o{1})
        return;
    end
    switch entityKind(pool{byId(o{1})})
        case 'epoch';  clock = 'dev_local_time';
        case 'device'; clock = 'dev_global_time';
        otherwise;     return;
    end
    old.clock = clockTerm(clock);
    old.start = secondsCell(s, double(s.seconds));
    if ~isempty(e)
        old.duration = secondsCell(struct(), double(e.seconds) - double(s.seconds));
        old.end = secondsCell(e, double(e.seconds));
    end
    referent = o{1};
elseif kindOf(s) == "datetime" && (isempty(e) || kindOf(e) == "datetime")
    rs = did2.build.datetimeReading(s);
    if ~rs.ok || isnan(rs.datenum)
        return;
    end
    clock = 'exp_global_time';
    if rs.instant; clock = 'utc'; end
    old.clock = clockTerm(clock);
    old.start = secondsCell(struct(), rs.datenum);
    if ~isempty(e)
        re = did2.build.datetimeReading(e);
        if ~re.ok || isnan(re.datenum) || re.instant ~= rs.instant
            return;
        end
        old.duration = secondsCell(struct(), re.datenum - rs.datenum);
        old.end = secondsCell(struct(), re.datenum);
    end
    if isscalar(frames)
        referent = frames{1};
    end
else
    return;
end
if ~(isempty(s) && isempty(e)) && isKey(holder, idOf(b))
    % a device's extent on the epoch that holds it: today's referent is the
    % device (the owner), or the epoch's session for an untied extent
    owner = edges(b, 'clock_owner_id');
    if isscalar(owner)
        referent = owner{1};
    else
        ses = edges(pool{holder(idOf(b))}, 'session_id');
        if ~isscalar(ses)
            return;
        end
        referent = ses{1};
    end
end
b.document_class.class_name = 'relative_time_reference';
b.relative_time_reference = struct('value', old);
if ~isempty(referent)
    b = addEdge(b, 'referent_id', referent);
end
ok = true;
end

function c = cellOf(value, name)
c = [];
if isfield(value, name) && isstruct(value.(name)) && isscalar(value.(name))
    c = value.(name);
end
end

function k = kindOf(c)
k = "";
if isstruct(c) && isfield(c, 'datetime') && ~isempty(c.datetime)
    k = "datetime";
elseif isstruct(c) && isfield(c, 'seconds') && ~isempty(c.seconds)
    k = "seconds";
end
end

function c = secondsCell(given, seconds)
% today's writers (did2.convert.epochClockReferences) fill the source value
% and unit of every offset; a cell that gives its own keeps them
sec = struct('node', 'om:second-Time', 'name', 'second');
src = did2.build.sourceNumericField();
c = struct('seconds', seconds, 'source_unit', sec);
c.(src) = seconds;
c.approximate = false;
if isstruct(given)
    for f = {'source_unit', src, 'approximate', 'tolerance'}
        if isfield(given, f{1}) && ~isempty(given.(f{1}))
            c.(f{1}) = given.(f{1});
        end
    end
end
end

function t = clockTerm(handle)
t = struct('node', did2.build.vocabulary('clock', handle), 'name', handle);
end

function k = entityKind(b)
k = '';
if isstruct(b) && isfield(b, 'entity') && isstruct(b.entity) && isscalar(b.entity) ...
        && isfield(b.entity, 'type')
    k = char(did2.build.vocabularyHandle('entity_type', b.entity.type));
end
end

function ids = edges(b, name)
ids = {};
if ~isfield(b, 'depends_on') || isempty(b.depends_on)
    return;
end
d = b.depends_on;
if isstruct(d)
    d = num2cell(reshape(d, 1, []));
end
for k = 1:numel(d)
    if isstruct(d{k}) && isfield(d{k}, 'name') && strcmp(char(d{k}.name), name)
        v = '';
        if isfield(d{k}, 'document_id'); v = d{k}.document_id;
        elseif isfield(d{k}, 'value'); v = d{k}.value; end
        if ~isempty(v); ids{end+1} = char(v); end %#ok<AGROW>
    end
end
end

function b = addEdge(b, name, id)
if ~isfield(b, 'depends_on') || isempty(b.depends_on)
    b.depends_on = struct('name', name, 'document_id', id);
elseif isstruct(b.depends_on)
    d = reshape(b.depends_on, 1, []);
    fn = fieldnames(d);
    row = cell2struct(cell(numel(fn), 1), fn, 1);
    row.name = name;
    if isfield(d, 'document_id'); row.document_id = id; else; row.value = id; end
    b.depends_on = [d, row];
else
    b.depends_on{end+1} = struct('name', name, 'document_id', id);
end
end

function id = idOf(b)
id = '';
if isstruct(b) && isscalar(b) && isfield(b, 'base') && isstruct(b.base) && isfield(b.base, 'id')
    id = char(b.base.id);
end
end
