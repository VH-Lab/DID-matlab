function [rows, report] = deriveSessionMembership(docs, passes)
%DERIVESESSIONMEMBERSHIP Each document's sessions, from its stated links.
%
%   [ROWS, REPORT] = did2.database.deriveSessionMembership(DOCS, PASSES)
%   derives the session membership of every document in DOCS from what the
%   documents state, never from nearness or overlap alone (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [session membership is stated, not stored]; 2026-12-01 [a
%   relation's sessions], [session membership is its own table]; did-schema
%   #414, the flat-layout plan's section 7 table). It is the one function the
%   SQLite index is rebuilt by (did2.database.sqlitedb/rebuildSessionMembership)
%   once the schema has no `session_id` edge. It reads nothing from disk.
%
%   DOCS is a struct array, one element per document, with fields
%     id          the document's id
%     chain       cellstr: its class and every superclass
%     edges       struct array (name, target): its depends_on edges
%     v1          true for a document carried whole as v1 (stamped did_v1)
%     v1Session   that document's base.session_id ('' when none)
%     type        an entity's `type` term ({node, name} struct), else []
%     relation    a relation's `relation` term, else []
%     distributive  a statement's `distributive` flag (false when absent)
%     timeValue   the reading of a time_reference document, or of an
%                 interaction's inline time: a struct with `start` and,
%                 optionally, `end` (each holding `seconds` or `datetime`),
%                 else []
%   PASSES is a containers.Map from a relation's node (and its name) to the
%   `passes` its binding-registry row declares ('assertions', 'distributive',
%   'context', 'nothing'); an empty map passes nothing.
%
%   ROWS is a struct with cell columns session_id, document_id and via, one
%   entry per (session, document, via) triple, the primary key of the
%   session_membership table. VIA says which stated link gave the row:
%     session                 a session entity is a member of itself
%     included_in             an epoch, by its `included_in` relation to a session
%     frame                   a time's (or an inline time's) `frame_id`: a session,
%                             or an epoch's session; the dataset gives none
%     time_reference          an interaction, through its shared time
%     interaction             an entity, through an interaction that names it
%     relation_epoch          a relation with an `epoch_id`: that epoch's session
%     relation_time           a timed relation: the sessions of its ends whose
%                             time overlaps the relation's
%     relation_time_fallback  a timed relation whose time is not on a clock
%                             shared with every session of its ends: all of them
%     relation_untimed        a relation with no time: every session of its ends
%     entity                  an assertion: its entity's sessions
%     passes                  an assertion: the sessions of an entity it reaches
%                             through relations whose `passes` carries it
%     owner                   a data body: its owner's sessions (`owner_id`)
%     base.session_id         a document carried whole as v1
%
%   WHAT NAMES AN ENTITY. An interaction names the entities its edges point at,
%   except the edges of its time (`time_reference_id`, `frame_id`,
%   `origin_id`, `clock_owner_id`), which say when, not about what. A
%   session, epoch or dataset entity is not given sessions this way: a session
%   is its own, an epoch is its `included_in` session's, the dataset none.
%   An entity's sessions do not come from its relations ([a relation's
%   sessions]: no cycle).
%
%   A SHARED CLOCK. Two readings are on one clock when both are instants (a
%   date with `Z` or a named zone), both are local wall-clock dates on the same
%   frame, or both are seconds from the same `origin_id` on the same
%   `clock_owner_id` (with no origin, from the same frame). A timed relation
%   whose every end session has a reading on its clock takes the sessions
%   whose reading overlaps its own (ends inclusive); otherwise it falls back
%   to every session of its ends, and VIA says so.
%
%   REPORT gives the denominator first: `documents`, then the count of
%   documents of each kind (`by_kind`), `with_membership`, `without_membership`
%   by kind, `rows`, `relation_fallbacks`, `dataset_frames` (frames on the
%   dataset, which give no session), `unresolved_frames` (a frame naming no
%   stored session, epoch or dataset) and `passes_rows` (the rows PASSES held).
%
%   See also did2.database.sqlitedb.

if nargin < 2 || isempty(passes)
    passes = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
% The parent's own variables end in X: MATLAB shares a variable between a
% nested function and its parent whenever both use the name, so the helpers
% below use none of these.
docs = reshape(docs, 1, []);
n = numel(docs);
ids = cell(1, n);
for kX = 1:n
    ids{kX} = char(docs(kX).id);
end
byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
for kX = 1:n
    if ~isempty(ids{kX}) && ~isKey(byId, ids{kX})
        byId(ids{kX}) = kX;
    end
end

kinds = cell(1, n);
for kX = 1:n
    kinds{kX} = kindOf(docs(kX));
end

% the sessions of each document: one cell per document, each an N x 2 cell
% {session_id, via}
mem = repmat({cell(0, 2)}, 1, n);
report = struct('documents', n, 'by_kind', struct(), 'with_membership', 0, ...
    'without_membership', struct(), 'rows', 0, 'relation_fallbacks', 0, ...
    'dataset_frames', 0, 'unresolved_frames', 0, 'passes_rows', double(passes.Count));

% 1. a session is its own
for kX = find(strcmp(kinds, 'session'))
    addRow(kX, ids{kX}, 'session');
end

% 2. an epoch: its included_in session
for kX = find(strcmp(kinds, 'relation'))
    if isVocab(docs(kX).relation, 'relation', 'included_in')
        includedIn(kX);
    end
end

% 3. a time: its frame
for kX = find(strcmp(kinds, 'time_reference'))
    addFrames(kX);
end

% 4. an interaction: its inline time's frame, and its shared times' sessions
for kX = find(strcmp(kinds, 'interaction'))
    addFrames(kX);
    timesX = edgeTargets(docs(kX), 'time_reference_id');
    for jX = 1:numel(timesX)
        addFrom(kX, lookup(timesX{jX}), 'time_reference');
    end
end

% 5. an entity: the interactions that name it
timeEdges = {'time_reference_id', 'frame_id', 'origin_id', 'clock_owner_id'};
for kX = find(strcmp(kinds, 'interaction'))
    edX = docs(kX).edges;
    for jX = 1:numel(edX)
        if any(strcmp(char(edX(jX).name), timeEdges))
            continue;
        end
        eX = lookup(char(edX(jX).target));
        if eX > 0 && strcmp(kinds{eX}, 'entity')
            addFrom(eX, kX, 'interaction');
        end
    end
end

% 6. a relation
readings = cell(1, n);   % each document's reading, filled on first use
for kX = find(strcmp(kinds, 'relation'))
    relationSessions(kX);
end

% 7. an assertion: its entity's, and those its relations pass it to
children = passChildren();
for kX = find(strcmp(kinds, 'assertion'))
    entX = edgeTargets(docs(kX), 'entity_id');
    for jX = 1:numel(entX)
        addSessions(kX, endSessions(entX{jX}), 'entity');
        reachedX = reach(entX{jX}, logical(docs(kX).distributive));
        for rX = 1:numel(reachedX)
            addSessions(kX, endSessions(reachedX{rX}), 'passes');
        end
    end
end

% 8. a data body: its owner's
for kX = find(strcmp(kinds, 'data_body'))
    ownX = edgeTargets(docs(kX), 'owner_id');
    for jX = 1:numel(ownX)
        addFrom(kX, lookup(ownX{jX}), 'owner');
    end
end

% 9. a document carried whole as v1: its base.session_id
for kX = find(strcmp(kinds, 'v1'))
    sidX = char(docs(kX).v1Session);
    if ~isempty(sidX)
        addRow(kX, sidX, 'base.session_id');
    end
end

% the rows, and the report
totalX = sum(cellfun(@(q) size(q, 1), mem));
rows = struct('session_id', {cell(totalX, 1)}, 'document_id', {cell(totalX, 1)}, ...
    'via', {cell(totalX, 1)});
atX = 0;
for kX = 1:n
    mX = mem{kX};
    kindX = kinds{kX};
    if ~isfield(report.by_kind, kindX); report.by_kind.(kindX) = 0; end
    report.by_kind.(kindX) = report.by_kind.(kindX) + 1;
    if isempty(mX)
        if ~isfield(report.without_membership, kindX); report.without_membership.(kindX) = 0; end
        report.without_membership.(kindX) = report.without_membership.(kindX) + 1;
        continue;
    end
    report.with_membership = report.with_membership + 1;
    for rX = 1:size(mX, 1)
        atX = atX + 1;
        rows.session_id{atX} = mX{rX, 1};
        rows.document_id{atX} = ids{kX};
        rows.via{atX} = mX{rX, 2};
    end
end
report.rows = totalX;

% ---- nested helpers (they share mem, docs, kinds, ids, byId, report,
% readings, children and passes with the parent) ----

    function includedIn(k)
        % an epoch (the child) takes its included_in relation K's session
        child = edgeTargets(docs(k), 'child_id');
        parent = edgeTargets(docs(k), 'parent_id');
        for i = 1:numel(child)
            e = lookup(child{i});
            if e == 0 || ~strcmp(kinds{e}, 'epoch')
                continue;
            end
            for j = 1:numel(parent)
                s = lookup(parent{j});
                if s > 0 && strcmp(kinds{s}, 'session')
                    addRow(e, parent{j}, 'included_in');
                end
            end
        end
    end

    function k = lookup(id)
        k = 0;
        id = char(id);
        if ~isempty(id) && isKey(byId, id)
            k = byId(id);
        end
    end

    function addRow(k, sid, via)
        m = mem{k};
        if ~isempty(m) && any(strcmp(m(:, 1), sid) & strcmp(m(:, 2), via))
            return;
        end
        mem{k} = [m; {char(sid), via}];
    end

    function addSessions(k, sids, via)
        for i = 1:numel(sids)
            addRow(k, sids{i}, via);
        end
    end

    function addFrom(k, src, via)
        % K takes every session SRC has (by any via)
        if src == 0 || src == k
            return;
        end
        addSessions(k, unique(mem{src}(:, 1))', via);
    end

    function addFrames(k)
        f = edgeTargets(docs(k), 'frame_id');
        for i = 1:numel(f)
            [sids, how] = frameSessions(f{i});
            switch how
                case 'dataset'
                    report.dataset_frames = report.dataset_frames + 1;
                case 'unresolved'
                    report.unresolved_frames = report.unresolved_frames + 1;
            end
            addSessions(k, sids, 'frame');
        end
    end

    function [sids, how] = frameSessions(id)
        sids = {};
        how = 'session';
        f = lookup(id);
        if f == 0
            how = 'unresolved';
            return;
        end
        switch kinds{f}
            case 'session'
                sids = {ids{f}};
            case 'epoch'
                sids = unique(mem{f}(:, 1))';
            case 'dataset'
                how = 'dataset';
            otherwise
                how = 'unresolved';
        end
    end

    function sids = endSessions(id)
        % the sessions of one end of a relation (or of an assertion's entity)
        sids = {};
        e = lookup(id);
        if e == 0
            return;
        end
        switch kinds{e}
            case 'session'
                sids = {ids{e}};
            case 'dataset'
                sids = {};
            otherwise
                sids = unique(mem{e}(:, 1))';
        end
    end

    function relationSessions(k)
        d = docs(k);
        ep = edgeTargets(d, 'epoch_id');
        if ~isempty(ep)
            for i = 1:numel(ep)
                e = lookup(ep{i});
                if e > 0
                    addSessions(k, unique(mem{e}(:, 1))', 'relation_epoch');
                end
            end
            return;
        end
        ends = [edgeTargets(d, 'child_id'), edgeTargets(d, 'parent_id'), ...
            edgeTargets(d, 'relatum_id'), edgeTargets(d, 'input_id'), edgeTargets(d, 'output_id')];
        sids = {};
        for i = 1:numel(ends)
            sids = [sids, endSessions(ends{i})]; %#ok<AGROW>
        end
        sids = unique(sids);
        times = edgeTargets(d, 'time_reference_id');
        if isempty(times)
            addSessions(k, sids, 'relation_untimed');
            return;
        end
        mine = readingsOf(times);
        keep = false(1, numel(sids));
        comparable = ~isempty(mine);
        for i = 1:numel(sids)
            if ~comparable
                break;
            end
            s = lookup(sids{i});
            theirs = {};
            if s > 0
                theirs = readingsOf(edgeTargets(docs(s), 'time_reference_id'));
            end
            [same, over] = compareReadings(mine, theirs);
            if ~same
                comparable = false;
            end
            keep(i) = over;
        end
        if comparable
            addSessions(k, sids(keep), 'relation_time');
        elseif ~isempty(sids)
            report.relation_fallbacks = report.relation_fallbacks + 1;
            addSessions(k, sids, 'relation_time_fallback');
        end
    end

    function out = readingsOf(timeIds)
        out = {};
        for i = 1:numel(timeIds)
            t = lookup(timeIds{i});
            if t == 0
                continue;
            end
            if isempty(readings{t})
                readings{t} = {readingOf(t)};
            end
            r = readings{t}{1};
            if ~isempty(r)
                out{end+1} = r; %#ok<AGROW>
            end
        end
    end

    function r = readingOf(t)
        % {key, lo, hi} of document T's reading, or [] when it has none
        r = [];
        v = docs(t).timeValue;
        if ~isstruct(v) || ~isscalar(v) || ~isfield(v, 'start') || ~isstruct(v.start) ...
                || ~isscalar(v.start)
            return;
        end
        st = v.start;
        en = [];
        if isfield(v, 'end') && isstruct(v.end) && isscalar(v.end)
            en = v.end;
        end
        frames = sort(edgeTargets(docs(t), 'frame_id'));
        if isfield(st, 'datetime') && ~isempty(st.datetime)
            a = did2.build.datetimeReading(st);
            if ~a.ok || isnan(a.first)
                return;
            end
            hi = a.after;
            if isstruct(en) && isfield(en, 'datetime') && ~isempty(en.datetime)
                b = did2.build.datetimeReading(en);
                if ~b.ok || isnan(b.after) || b.instant ~= a.instant
                    return;
                end
                hi = b.after;
            end
            if a.instant
                key = 'instant';
            else
                key = ['local|frame:' strjoin(frames, ',')];
            end
            r = {key, a.first, hi};
        elseif isfield(st, 'seconds') && isnumeric(st.seconds) && isscalar(st.seconds) ...
                && isfinite(st.seconds)
            lo = double(st.seconds);
            hi = lo;
            if isstruct(en) && isfield(en, 'seconds') && isnumeric(en.seconds) ...
                    && isscalar(en.seconds) && isfinite(en.seconds)
                hi = double(en.seconds);
            end
            origin = edgeTargets(docs(t), 'origin_id');
            owner = edgeTargets(docs(t), 'clock_owner_id');
            if ~isempty(origin)
                key = ['origin:' strjoin(sort(origin), ',') '|owner:' strjoin(sort(owner), ',')];
            else
                key = ['frame:' strjoin(frames, ',') '|owner:' strjoin(sort(owner), ',')];
            end
            r = {key, lo, hi};
        end
    end

    function c = passChildren()
        % parent id -> {child id, passes} for every directed relation whose
        % `passes` carries something to its child
        c = containers.Map('KeyType', 'char', 'ValueType', 'any');
        for i = find(strcmp(kinds, 'relation'))
            p = passesOf(docs(i).relation);
            if ~any(strcmp(p, {'assertions', 'distributive'}))
                continue;
            end
            ch = edgeTargets(docs(i), 'child_id');
            pa = edgeTargets(docs(i), 'parent_id');
            for a = 1:numel(pa)
                for b = 1:numel(ch)
                    if isKey(c, pa{a})
                        c(pa{a}) = [c(pa{a}); {ch{b}, p}];
                    else
                        c(pa{a}) = {ch{b}, p};
                    end
                end
            end
        end
    end

    function out = reach(id, distributive)
        % the entities an assertion about ID is true of, through relations
        % that pass assertions (and, for a distributive assertion, through
        % relations that pass distributive statements), transitively
        out = {};
        seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
        seen(char(id)) = true;
        todo = {char(id)};
        while ~isempty(todo)
            cur = todo{1};
            todo(1) = [];
            if ~isKey(children, cur)
                continue;
            end
            c = children(cur);
            for i = 1:size(c, 1)
                if strcmp(c{i, 2}, 'distributive') && ~distributive
                    continue;
                end
                if ~isKey(seen, c{i, 1})
                    seen(c{i, 1}) = true;
                    out{end+1} = c{i, 1}; %#ok<AGROW>
                    todo{end+1} = c{i, 1}; %#ok<AGROW>
                end
            end
        end
    end

    function p = passesOf(term)
        p = '';
        if isstruct(term) && isscalar(term)
            if isfield(term, 'node') && ~isempty(term.node) && isKey(passes, char(term.node))
                p = passes(char(term.node));
                return;
            end
            if isfield(term, 'name') && ~isempty(term.name) && isKey(passes, char(term.name))
                p = passes(char(term.name));
            end
        elseif (ischar(term) || isstring(term)) && isKey(passes, char(term))
            p = passes(char(term));
        end
    end
end

% ===================== helpers =============================================

function kind = kindOf(d)
chain = cellstr(d.chain);
if isfield(d, 'v1') && logical(d.v1)
    kind = 'v1';
elseif any(strcmp(chain, 'entity'))
    if isVocab(d.type, 'entity_type', 'session')
        kind = 'session';
    elseif isVocab(d.type, 'entity_type', 'epoch')
        kind = 'epoch';
    elseif isVocab(d.type, 'entity_type', 'dataset')
        kind = 'dataset';
    else
        kind = 'entity';
    end
elseif any(strcmp(chain, 'relation')) || any(strcmp(chain, 'directed_relation')) ...
        || any(strcmp(chain, 'undirected_relation'))
    kind = 'relation';
elseif any(strcmp(chain, 'time_reference'))
    kind = 'time_reference';
elseif any(strcmp(chain, 'interaction'))
    kind = 'interaction';
elseif any(strcmp(chain, 'assertion'))
    kind = 'assertion';
elseif any(strcmp(chain, 'data_body'))
    kind = 'data_body';
else
    kind = 'other';
end
end

function tf = isVocab(term, kind, handle)
tf = false;
if isempty(term)
    return;
end
if iscell(term)
    term = term{1};
end
if isstruct(term) && ~isscalar(term)
    term = term(1);
end
tf = did2.build.isVocabulary(term, kind, handle);
end

function t = edgeTargets(d, name)
t = {};
ed = d.edges;
for k = 1:numel(ed)
    if strcmp(char(ed(k).name), name) && ~isempty(ed(k).target)
        t{end+1} = char(ed(k).target); %#ok<AGROW>
    end
end
end

function [same, over] = compareReadings(mine, theirs)
% SAME: some pair of readings is on one clock; OVER: some such pair overlaps
same = false;
over = false;
for a = 1:numel(mine)
    for b = 1:numel(theirs)
        if strcmp(mine{a}{1}, theirs{b}{1})
            same = true;
            if mine{a}{2} <= theirs{b}{3} && theirs{b}{2} <= mine{a}{3}
                over = true;
                return;
            end
        end
    end
end
end
