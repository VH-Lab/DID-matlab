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
%   EITHER LAYOUT (did-schema #414, [flat document layout is the target],
%   Jess Haley, 2026-11-30). A FLAT `time_reference` (top-level `id`, no
%   `base` block) is first read as the nested one it states (nestedTime: its
%   id and creation time as `base`, its other fields as the `time_reference`
%   block), so the view an inverse reads has one shape; a flat time this view
%   cannot place is returned as given. An entity's type and an interaction's
%   inline `time_reference` are read through did2.document.blockOf.
%
%   INDEX = did2.convert.roundtrip.timeReferenceView('-index', OTHERS) indexes
%   OTHERS once (each id's first document, and the times each frame holds);
%   passing INDEX as OTHERS gives the same result as passing OTHERS, without
%   indexing OTHERS again. The whole-batch round trip calls the view once per
%   source with the whole batch as OTHERS, so indexing it per call was
%   sources x documents (VH-Lab/DID-matlab#685: on a Soph shard of 4,178
%   sources and 28,617 documents, 818 s of a 1,031 s round trip).
%
%   See also did2.convert.roundtrip.check, did2.convert.roundtrip.wholeBatch,
%            did2.build.datetimeReading.

if ischar(bodies) && strcmp(bodies, '-index')
    bodies = indexOf(others);
    viewed = 0;
    return;
end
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
hasEpoch = false;
hasInline = false;
for k = 1:numel(bodies)
    b = bodies{k};
    if ~isstruct(b) || ~isscalar(b); continue; end
    ib = did2.document.blockOf(b, 'interaction');   % either layout
    if isstruct(ib) && isfield(ib, 'time_reference')
        hasInline = true;
    elseif ~hasEpoch && ~isempty(did2.document.blockOf(b, 'entity')) && isempty(edges(b, 'time_reference_id')) ...
            && strcmp(entityKind(b), 'epoch')
        hasEpoch = true;
    end
end
if ~any(isTime) && ~hasEpoch && ~hasInline
    return;
end
% WHERE AN ID IS: in BODIES first, then in OTHERS (each id's first document,
% as one index over [BODIES, OTHERS] answered); OTHERS indexed once by the
% caller when it passes an index ('-index' above)
if isstruct(others) && isfield(others, 'is_time_reference_index')
    otherIndex = others;
else
    otherIndex = indexOf(others);
end
look = struct('bodies', {reshape(bodies, 1, [])}, 'byId', idIndex(bodies), ...
    'others', {otherIndex.docs}, 'othersById', otherIndex.byId);
% THE TIME MODEL'S EPOCHS NAME NO TIME ([times are linked from the time, not
% the epoch], Jess Haley, 2026-12-02): today an epoch holds its devices'
% extents by `time_reference_id`; an epoch in BODIES that names none is given
% back an edge to each time in the batch framed by it that has a reading and
% a clock owner (did2.convert.epochTime's extents), as today's epochMint
% wrote them
% (the times BODIES frame, in order, then those OTHERS frame that BODIES do
% not: the order one pass over [BODIES, OTHERS] gave)
framedBy = containers.Map('KeyType', 'char', 'ValueType', 'any');
otherFramedBy = containers.Map('KeyType', 'char', 'ValueType', 'any');
if hasEpoch
    framedBy = framedIndex(bodies);
    otherFramedBy = otherIndex.framedBy;
end
for k = 1:numel(bodies)
    b = bodies{k};
    if ~isstruct(b) || isempty(did2.document.blockOf(b, 'entity')) ...
            || ~isempty(edges(b, 'time_reference_id')) || ~strcmp(entityKind(b), 'epoch')
        continue;
    end
    id = idOf(b);
    framed = {};
    if isKey(framedBy, id)
        framed = framedBy(id);
    end
    if isKey(otherFramedBy, id)
        more = otherFramedBy(id);
        framed = [framed, more(~ismember(more, framed))]; %#ok<AGROW>
    end
    if isempty(framed)
        continue;
    end
    for t = framed
        b = addEdge(b, 'time_reference_id', t{1});
    end
    bodies{k} = b;
end
for k = find(isTime)
    [v, ok] = viewOf(nestedTime(bodies{k}), look);
    if ok
        bodies{k} = v;
        viewed = viewed + 1;
    end
end
% INLINE TIMES ([shared time for a moment in its own right]): an interaction
% in BODIES that carries its own `time_reference` is read as today's: an
% anchor document of its own (appended to BODIES), named by its
% `time_reference_id`
extra = {};
for k = 1:numel(bodies)
    [b, anchor] = inlineAsAnchor(bodies{k});
    if ~isempty(anchor)
        bodies{k} = b;
        extra{end+1} = anchor; %#ok<AGROW>
        viewed = viewed + 1;
    end
end
if ~isempty(extra)
    bodies = [reshape(bodies, 1, []), extra];
end
end

function tf = hasReading(b)
tf = false;
b = nestedTime(b);
if isfield(b, 'time_reference') && isstruct(b.time_reference) && isscalar(b.time_reference) ...
        && isfield(b.time_reference, 'value') && isstruct(b.time_reference.value)
    tf = ~isempty(cellOf(b.time_reference.value, 'start'));
end
end

function [b, anchor] = inlineAsAnchor(b)
% today's anchor for an interaction's inline time: an absolute_time_reference
% for a UTC date reading with no frame (image_stack's acquisition time:
% `utc` to the millisecond and `source_value` the datenum, %.17g, as
% +migrators_j/image_stack.m wrote it), a relative_time_reference for any
% other reading, by the same rules as a shared time
anchor = [];
if ~isstruct(b) || ~isscalar(b) || isNewTime(b)
    return;
end
ib = did2.document.blockOf(b, 'interaction');   % either layout: the block, or a flat document
if ~isstruct(ib) || ~isfield(ib, 'time_reference') ...
        || ~isstruct(ib.time_reference) || ~isfield(ib.time_reference, 'value')
    return;
end
itr = ib.time_reference;
v = itr.value;
s = cellOf(v, 'start');
if isempty(s); return; end
id = [idOf(b) '#time'];
if kindOf(s) == "datetime" && isempty(edges(b, 'frame_id'))
    r = did2.build.datetimeReading(s);
    if ~r.ok || ~r.instant || isnan(r.datenum); return; end
    whole = floor(r.datenum);
    d = datetime(whole, 'ConvertFrom', 'datenum', 'TimeZone', 'UTC') ...
        + milliseconds(round((r.datenum - whole) * 86400000));
    d.Format = 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z''';
    start = struct('utc', char(d), 'source_value', sprintf('%.17g', r.datenum), ...
        'approximate', false);
    anchor = struct('document_class', struct('class_name', 'absolute_time_reference'), ...
        'base', struct('id', id), ...
        'absolute_time_reference', struct('value', struct('start', start)));
    if isfield(itr, 'clock_tolerance') ...
            && isstruct(itr.clock_tolerance) ...
            && isfield(itr.clock_tolerance, 'seconds') ...
            && ~isempty(itr.clock_tolerance.seconds) ...
            && itr.clock_tolerance.seconds > 0
        % approx_utc: today's anchor keeps the 5 s on its time_reference block
        anchor.time_reference = struct('clock_tolerance', itr.clock_tolerance);
    end
else
    return;
end
if isfield(b, 'interaction')
    b.interaction = rmfield(b.interaction, 'time_reference');
else
    b = rmfield(b, 'time_reference');   % a flat interaction keeps it at its top level
end
b = addEdge(b, 'time_reference_id', id);
end

% =============================================================================

function tf = isNewTime(b)
tf = isstruct(b) && isscalar(b) && isfield(b, 'document_class') ...
    && isstruct(b.document_class) && isfield(b.document_class, 'class_name') ...
    && strcmp(char(b.document_class.class_name), 'time_reference');
end

function [b, ok] = viewOf(b, look)
ok = false;
value = struct();
if isfield(b, 'time_reference') && isstruct(b.time_reference) && isscalar(b.time_reference) ...
        && isfield(b.time_reference, 'value') && isstruct(b.time_reference.value)
    value = b.time_reference.value;
end
s = cellOf(value, 'start');
e = cellOf(value, 'end');
% [origin relation on a time] (relayed decision of Jess Haley, 2026-12-02):
% "within" (migration's, for every v1 reading and for v1's intervalDuring)
% reads as today's shape; "after" / "before" (counting from an origin's end,
% or back from its start) have no v1 shape and are not placed. A time with no
% origin_relation (a schema that does not declare it) reads as "within".
% "within" is RO:0002092 "happens during" (compared by node, then name);
% "after" BFO:0000062, "before" BFO:0000063
relNode = '';
relName = '';
if isfield(b, 'time_reference') && isstruct(b.time_reference) && isscalar(b.time_reference) ...
        && isfield(b.time_reference, 'origin_relation') && isstruct(b.time_reference.origin_relation)
    r = b.time_reference.origin_relation;
    if isfield(r, 'node'); relNode = char(r.node); end
    if isfield(r, 'name'); relName = char(r.name); end
end
if ~isempty(relNode)
    if ~strcmp(relNode, 'RO:0002092'); return; end
elseif ~isempty(relName) && ~strcmp(relName, 'happens during')
    return;
end
origins = edges(b, 'origin_id');
frames = edges(b, 'frame_id');
old = struct();
referent = '';
if isempty(s) && isempty(e)
    if ~isscalar(frames)
        return;
    end
    % "within" its frame with no reading: v1's intervalDuring
    old.relation = struct('node', 'time:intervalDuring', 'name', 'intervalDuring');
    referent = frames{1};
elseif kindOf(s) == "seconds" && (isempty(e) || kindOf(e) == "seconds")
    o = origins;
    if isempty(o) && isscalar(frames)
        o = frames;
    end
    if ~isscalar(o) || isempty(docOf(look, o{1}))
        return;
    end
    switch entityKind(docOf(look, o{1}))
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
elseif kindOf(s) == "datetime" && (isempty(e) || kindOf(e) == "datetime") ...
        && (isempty(frames) || any(strcmp(frameKindOf(frames, look), {'session', 'dataset'})))
    % a date framed by the session (or by nothing): today's
    % absolute_time_reference (a treatment's onset and offset,
    % +migrators_j/private/jTreatmentAnchor.m): the text as v1 wrote it is
    % `source_value`, and `utc` too when it is a UTC instant
    if ~isempty(e) && ~strcmp(char(e.datetime(end)), char(s.datetime(end)))
        return;
    end
    v = struct('start', absoluteCell(s));
    if ~isempty(e); v.('end') = absoluteCell(e); end
    b.document_class.class_name = 'absolute_time_reference';
    b.absolute_time_reference = struct('value', v);
    ok = true;
    return;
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
frameKind = frameKindOf(frames, look);
owner = edges(b, 'clock_owner_id');
if ~(isempty(s) && isempty(e)) && strcmp(frameKind, 'epoch') && isscalar(owner)
    % a device's extent on the epoch (did2.convert.epochTime): today's
    % epochMint refers it to the device, the clock's owner
    referent = owner{1};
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
t = did2.document.entityTypeOf(b);   % either layout, `entity_type` or `type`
if ~isempty(t)
    k = char(did2.build.vocabularyHandle('entity_type', t));
end
end

function b = nestedTime(b)
% a FLAT time_reference (top-level `id`, no `base` block) as the nested one
% it states: `base` its id and creation time (either name,
% [document_creation_timestamp]), `time_reference` every other field; any
% other document as given
if ~isNewTime(b) || isfield(b, 'base') || ~isfield(b, 'id')
    return;
end
rootNames = [{'id', 'creation_timestamp', 'document_creation_timestamp'}, ...
    did2.document.versionFieldNames()];
envelope = {'document_class', 'depends_on', 'files', 'file'};
n = struct('document_class', b.document_class);
if isfield(b, 'depends_on'); n.depends_on = b.depends_on; end
n.base = struct();
n.time_reference = struct();
fns = fieldnames(b);
for k = 1:numel(fns)
    f = fns{k};
    if any(strcmp(f, rootNames))
        n.base.(f) = b.(f);
    elseif ~any(strcmp(f, envelope))
        n.time_reference.(f) = b.(f);
    end
end
for f = {'files', 'file'}
    if isfield(b, f{1}); n.(f{1}) = b.(f{1}); end
end
b = n;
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
if isstruct(b) && isscalar(b) && ~isempty(did2.document.idOf(b))
    id = char(did2.document.idOf(b));
end
end

function k = frameKindOf(frames, look)
k = '';
if isscalar(frames) && ~isempty(docOf(look, frames{1}))
    k = entityKind(docOf(look, frames{1}));
end
end

function d = docOf(look, id)
% The first document with ID: in BODIES, else in OTHERS; [] when none.
d = [];
if isKey(look.byId, id)
    d = look.bodies{look.byId(id)};
elseif isKey(look.othersById, id)
    d = look.others{look.othersById(id)};
end
end

function m = idIndex(docs)
% containers.Map id -> position of the first document with that id.
m = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(docs)
    id = idOf(docs{k});
    if ~isempty(id) && ~isKey(m, id)
        m(id) = k;
    end
end
end

function m = framedIndex(docs)
% containers.Map frame id -> the ids of the times it frames that have a
% reading and a clock owner, in DOCS order, each once.
m = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:numel(docs)
    if ~isNewTime(docs{k}); continue; end
    f = edges(docs{k}, 'frame_id');
    if ~isscalar(f) || isempty(edges(docs{k}, 'clock_owner_id')) || ~hasReading(docs{k})
        continue;
    end
    id = idOf(docs{k});
    if isKey(m, f{1})
        if ~any(strcmp(m(f{1}), id)); m(f{1}) = [m(f{1}), {id}]; end
    else
        m(f{1}) = {id};
    end
end
end

function x = indexOf(others)
% OTHERS indexed once: its documents, each id's first, and the times each
% frame holds.
if isempty(others)
    others = {};
end
others = reshape(others, 1, []);
x = struct('is_time_reference_index', true, 'docs', {others}, ...
    'byId', idIndex(others), 'framedBy', framedIndex(others));
end

function c = absoluteCell(t)
txt = char(t.datetime);
c = struct();
if ~isempty(regexp(txt, '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?Z$', 'once'))
    c.utc = txt;
end
c.source_value = txt;
c.approximate = false;
end
