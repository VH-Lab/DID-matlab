function [rows, report, deps, units] = deriveSessionMembership(docs, passes, preset, stated, place, presetUnits)
%DERIVESESSIONMEMBERSHIP Each document's sessions, epochs and studies, from its stated links.
%
%   [ROWS, REPORT, DEPS] = did2.database.deriveSessionMembership(DOCS, PASSES)
%   derives the session membership of every document in DOCS from what the
%   documents state, never from nearness or overlap alone (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-11-30 [session membership is stated, not stored]; 2026-12-01 [a
%   relation's sessions], [session membership is its own table]; 2026-12-02
%   [the session index is updated incrementally], [a timed relation falls
%   back to all its ends' sessions], [a supporting document belongs to the
%   sessions that use it], [a body or value passes its sessions to what it
%   names], [a pipeline named by method_id is a supporting document], [a body
%   owned by a value follows the value]; did-schema #414, the flat-layout
%   plan's section 7 table). It is the one function the SQLite index is built by
%   (did2.database.sqlitedb: rebuildSessionMembership, and the incremental
%   upkeep of add and remove) once the schema has no `session_id` edge. It
%   reads nothing from disk.
%
%   [ROWS, REPORT, DEPS] = did2.database.deriveSessionMembership(DOCS, PASSES, PRESET)
%   derives only the documents whose id is NOT a key of PRESET, a
%   containers.Map from a document's id to its sessions as already stored
%   (a cellstr, {} for none). A preset document is read, never derived, and
%   gets no row. This is how sqlitedb updates the index incrementally: it
%   derives the documents an add or remove can change, given the stored
%   sessions of the documents they read. The result for a derived document
%   is the same as in a run over every document, provided DOCS holds every
%   document its DEPS name (sqlitedb widens DOCS until it does).
%
%   [ROWS, REPORT, DEPS] = did2.database.deriveSessionMembership(DOCS, PASSES, PRESET, STATED)
%   with STATED true also applies the two rules of the flat switch, which
%   hold only once membership is stated (the schema's root declares no
%   `session_id`; sqlitedb's 'stated' mode): A BARE-DATE MANIPULATION, and a
%   session's extent found by the times it frames (THE RELATION RULE).
%   STATED false (the default; PRESET may be []) derives exactly as before
%   the switch, so did-schema main's output does not change.
%
%   [ROWS, REPORT, DEPS] = did2.database.deriveSessionMembership(DOCS, PASSES, PRESET, STATED, PLACE)
%   gives the walk of relations (step 5c, STATED only) the binding
%   registry's placement columns: PLACE is the struct
%   did2.database.relationPlacement returns (fields `both`, a
%   containers.Map from a relation's node and name to true for every row
%   whose `places_child_in_parent_sessions` says yes, and `sessionLess`, the
%   struct did2.database.sessionLessKinds returns). Absent or [], no row
%   places its child and no kind is session-less.
%
%   [ROWS, REPORT, DEPS, UNITS] = did2.database.deriveSessionMembership(..., PLACE, PRESETUNITS)
%   also gives each document's EPOCHS AND STUDIES (THE EXPERIMENTAL UNITS,
%   below; STATED only). PRESETUNITS is a containers.Map from a preset
%   document's id to its stored units (UNITS' unit_id column for it, a
%   cellstr); a preset id with no key has none. UNITS is a struct with cell
%   columns unit_id, document_id and via, one entry per (unit, document,
%   via) triple: the unit_membership table of did2.database.sqlitedb.
%
%   THE EXPERIMENTAL UNITS (did-schema did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-22 [the four experimental units], [time
%   places statements, participation places entities], [NDI reads by
%   dataset, with units as filters]; tenet T21 as amended; VH-Lab/DID-matlab
%   #726). The dataset holds every document; a session, an epoch and a study
%   are filters over it, served by a cache derived from the placing facts.
%   ROWS keeps the session index exactly as before for everything placed
%   before the amendment (so a session-filtered read is unchanged); UNITS
%   adds the units ROWS does not hold, each document's DIRECT epochs and
%   studies:
%     * an epoch is in itself (VIA `epoch`) and a study in itself (VIA
%       `study`), as a session is in itself;
%     * a statement or a time framed by an epoch or a study is in it (VIA
%       `frame`; a study frame was `unresolved` before), and one framed by a
%       group of epochs in the group's epochs (the group follows its
%       members, through THE WALK OF RELATIONS);
%     * an entity that `participates in` (RO:0000056) an epoch is in the
%       epoch (VIA `participates_in`), and in the epoch's session in ROWS
%       (VIA `participates_in`): membership passes upward;
%     * a subject a study names by `has participant` (RO:0000057, the
%       study the child, the subject the parent of the relation) is in the
%       study (VIA `has_participant`), with or without a session;
%     * a session (or an epoch) that `isPartOf` (schema:isPartOf) a study
%       is in it (VIA `is_part_of`): this is the link the upward closure
%       follows;
%     * everything else follows as the sessions do, by the same reads and
%       the same VIA names: an entity takes the units of the interactions
%       naming it, an assertion its entity's, a body its owner's, a
%       supporting document its users', a relation its ends' (a timed
%       relation keeps the epochs whose times overlap its own on a shared
%       clock, all of them when they are not comparable, and its ends'
%       studies, which have no extent read here), and the walk carries
%       units along the same pairs as sessions (containment rows included,
%       [relations place by link and by containment]).
%   MEMBERSHIP PASSES UPWARD ONLY: being in a session puts a document in no
%   epoch of it. UNITS is not closed: a document's units are its sessions
%   (ROWS) and its direct units, and, upward, every study a session or an
%   epoch among them `isPartOf` (UNITS rows VIA `is_part_of` of that unit).
%   The closure is computed when it is read (sqlitedb unitsOf, unitMembers),
%   never stored ([time places statements, participation places entities]:
%   "the upward closure is computed, not stored"). Whether an entity is
%   walked is decided by its sessions alone, as before: a study, or a
%   subject only a study names, is walked into the sessions its relations
%   give it, and keeps its units.
%   With STATED false UNITS is empty and nothing above applies.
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
%                 interaction's or a directed relation's inline time
%                 ([a relation carries its own time]): a struct with `start` and,
%                 optionally, `end` (each holding `seconds` or `datetime`),
%                 else []
%     order       OPTIONAL: the document's place in the store (sqlitedb
%                 passes the rowid); its index in DOCS when absent. DOCS
%                 must be in this order.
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
%                             an epoch's session, or (STATED only) a group's
%                             sessions; the dataset gives none. A relation
%                             whose inline time names a frame is placed by it
%                             alone, as one with an `epoch_id` is by its
%                             epoch ([the epoch of a relation is its time's
%                             frame])
%     time_reference          an interaction, through its shared time
%     interaction             an entity, through an interaction that names it
%     v1_link                 an entity, through a document carried whole as
%                             v1 that names it: that document's
%                             base.session_id (STATED only; see A CARRIED V1
%                             DOCUMENT NAMING AN ENTITY)
%     relation_link           an entity no interaction names and that states
%                             no "participates in": the sessions of a
%                             document a relation it is the parent of (or an
%                             end of, undirected) points from, transitively
%                             (STATED only; see THE WALK OF RELATIONS)
%     relation_containment    the same entity, as the child of a relation
%                             whose row places its child in its parent's
%                             sessions: the parent's sessions
%     participates_in         an entity (a subject or a rig), by its
%                             "participates in" (RO:0000056) relation to a
%                             session
%     method                  a method, or a pipeline entity, through an
%                             interaction that names it by `method_id`; a
%                             method also through a data body, a
%                             standalone value or a relation naming it
%     relation_epoch          a relation with an `epoch_id` (retiring: did-schema#652):
%                             that epoch's session
%     relation_time           a timed relation (a shared time, or its own
%                             inline time on no frame): the sessions of its
%                             ends whose time overlaps the relation's
%     relation_time_fallback  a timed relation whose time is not on a clock
%                             shared with every session of its ends: all of them
%     relation_untimed        a relation with no time: every session of its ends
%     entity                  an assertion: its entity's sessions
%     passes                  an assertion: the sessions of an entity it reaches
%                             through relations whose `passes` carries it
%     bare_date_manipulation  a manipulation whose time is a date with no
%                             frame: every session of the entity it acts on
%                             (`entity_id`) and of those its relations pass
%                             it to, as an assertion's
%     coordinate_system       a coordinate_system: the statements, data bodies
%                             and standalone values naming it by
%                             `coordinate_system_id`
%     value                   a standalone value document: the statements and
%                             relations naming it by `value_id`
%     ingredient              a chemical: the formulations naming it by
%                             `ingredient_id` ([a chemical takes its
%                             formulations' sessions], Jess Haley, 2026-12-22)
%     owner                   a data body: its owner's sessions (`owner_id`)
%     base.session_id         a document carried whole as v1
%   A migration document has no session.
%
%   AN INLINE TIME NAMES ITS FRAME ([an interaction's time is shared or
%   inline, and names its frame], Jess Haley, 2026-12-10): an interaction's
%   time is shared (`time_reference_id`, read through the time document) or
%   inline, whose `frame_id` edge is on the interaction itself; both are read
%   (step 4: VIA `frame` for an inline frame, `time_reference` for a shared
%   time), on either schema. A frame query (did2.query depends_on
%   `frame_id`) finds an inline-framed interaction beside the shared times
%   framed there, since the inline frame is the interaction's own edge.
%
%   WHAT NAMES AN ENTITY. An interaction names the entities its edges point at,
%   except the edges of its time (`time_reference_id`, `frame_id`,
%   `origin_id`, `clock_owner_id`), which say when, not about what. A
%   session, epoch or dataset entity is not given sessions this way: a session
%   is its own, an epoch is its `included_in` session's, the dataset none.
%   An entity's sessions do not come from its relations ([a relation's
%   sessions]: no cycle), with one exception, below.
%
%   A SUBJECT OR A RIG STATES ITS SESSION ([every subject states its
%   session], [every rig states its session], Jess Haley, 2026-12-11): an
%   entity that is the child of a "participates in" (RO:0000056) relation
%   whose parent is a session entity is a member of that session (VIA
%   `participates_in`), as an epoch is of the session it is `included_in`.
%   It is read with the memberships interactions imply (step 5), on either
%   schema (on did-schema main no such relation is written). The relation
%   itself is untimed and takes its ends' sessions as any relation does.
%
%   THE WALK OF RELATIONS ([session index walks relations], [session
%   placement is its own column], [relations place by link and by
%   containment], Jess Haley, 2026-12-11; STATED only): an entity that no
%   interaction names and that states no "participates in" (its membership
%   is still empty after steps 5 and 5a) is placed by the relations it is an
%   end of, whatever their `passes`: (1) on every relation, the parent (or
%   each end of an undirected relation) is in the sessions of the child (of
%   each other end), VIA `relation_link`; (2) on a relation whose binding row
%   says yes in `places_child_in_parent_sessions` (PLACE.both), the child is
%   also in the parent's sessions, VIA `relation_containment`. An entity of a
%   session-less kind (PLACE.sessionLess) is never placed this way. The
%   sessions given are those of an entity, an epoch or a session (a session
%   gives itself) at the other end, repeated until nothing changes, so a
%   chain of relations is followed. Each walked entity reads the relation and
%   the end it takes sessions from, so adding or removing either re-derives
%   it (DEPS). AN UNLABELLED UNIT ([an unlabelled unit is in its probe's
%   sessions], Jess Haley, 2026-12-19; [unit direct and subject rebuild from
%   the probe]): a sorted unit, an entity of type cell or group, that is the
%   child of a `derived_from` relation whose parent is a device entity (its
%   probe) is also in the probe's sessions, VIA `unit_probe`. No other
%   `derived_from` places its child. Sessions, epochs and the dataset are never walked: a session
%   is its own, an epoch its `included_in` session's, the dataset none. THE
%   WALK FILLS IN ONLY ([the walk fills in only; group-framed statements],
%   Jess Haley, 2026-12-11, item 1): an entity that states its own sessions
%   (a subject or rig by `participates in`, an entity an interaction names,
%   through the interaction's time frame) keeps exactly those, and an
%   interaction or a time is never walked.
%
%   A CARRIED V1 DOCUMENT NAMING AN ENTITY (STATED only): T21 places
%   probes, elements, recordings and calculations by the documents that
%   name them ([tenets T21 and T22], Jess Haley, 2026-12-11), and a
%   document carried whole as v1 that names a device is a link that keeps
%   the device's element ([a carried v1 document naming a device is a
%   link], Jess Haley, 2026-11-30: "Carrying a document as v1 loses
%   nothing, its device's element included"). So an entity a carried v1
%   document names by any edge is in that document's base.session_id (VIA
%   `v1_link`), read with the interactions that name it (step 5), so it is
%   not walked. For 20211116 that is `vhvis_spike2`, named only by its 11
%   carried stimulus presentations. The entity reads the v1 document (and,
%   as every entity, its incoming edges), so adding or removing it
%   re-derives the entity (DEPS).
%
%   A BODY OWNED BY A CARRIED V1 DOCUMENT (STATED only): a data body takes
%   its owner's sessions (VIA `owner`), and the sessions of a document
%   carried whole as v1 are its own base.session_id (step 11). v1
%   documents are derived last, so the owner's derived sessions are not
%   there to read when the bodies are derived (step 9); the body reads the
%   v1 owner's base.session_id itself, as an entity a carried v1 document
%   names does (above). A stimulus system's log is a body of the epoch's
%   stimulus presentation ([stimulus log owned by its presentation], Jess
%   Haley, 2026-11-19), and B's presentations are carried as
%   v1 (carry-109); without this the log was in no session, and NDI's
%   session-scoped search for it found nothing (NDI-matlab B run
%   48957254682: "No v2 recording of epoch t00001 names an acquisition
%   system read by reader ...", raised in getprobes, for the vhvis_spike2
%   stimulus reader). The body reads the v1 document, so adding or removing
%   it re-derives the body (DEPS).
%
%   A BARE-DATE MANIPULATION ([a bare-date manipulation belongs to its
%   entity's sessions], Jess Haley, 2026-12-10, option b, as relayed to this
%   build): a manipulation whose own time is a date reading (`start` holds
%   `datetime`) on no frame -- neither the manipulation nor any time it names
%   by `time_reference_id` has a `frame_id` (a treatment, treatment_drug or
%   virus_injection onset that v1 wrote as a calendar date) -- has no session
%   from its time. It belongs to EVERY session of the entity it acts on, and
%   to those its relations' `passes` carry it to, as an assertion does: over-
%   include rather than drop, like [a timed relation falls back to all its
%   ends' sessions]. The time itself stays unframed. It is derived after the
%   entities and before the relations (its own kind, `dated_manipulation`),
%   so it gives no entity sessions and a relation naming it as an end reads
%   its sessions; a manipulation whose time is not in DOCS is not read as
%   bare. Only with STATED true.
%   Widened by [a calendar-dated unframed time belongs to its entity's
%   sessions] (Jess Haley, 2026-12-11, as relayed to this build; did-schema
%   PR #540): the rule holds for every INTERACTION (an observation timed by
%   an unframed UTC window too, not only a manipulation), and a time with no
%   frame and no date reading counts as calendar-dated when its `origin_id`
%   chain, every time of it unframed, ends at a date reading (a time written
%   before a dated time, origin relation "precedes"). The kind and the `via`
%   keep their names, `dated_manipulation` and `bare_date_manipulation`.
%
%   AN INGESTION MANIFEST ([a document that names an epoch is in its
%   sessions], Jess Haley, 2026-12-20): an `ingestion_manifest` (an epoch's
%   ingested file list) is in the sessions of the epoch its `epoch_id`
%   names (VIA `epoch`), derived after the epochs (kind
%   `ingestion_manifest`). No other class is placed by an `epoch_id` this
%   way.
%
%   A SUPPORTING DOCUMENT ([a supporting document belongs to the sessions
%   that use it]) has no membership of its own; it belongs to the sessions of
%   the documents that use it: a method (or a pipeline, an entity: [a
%   pipeline named by method_id is a supporting document]) those of the
%   interactions naming it by `method_id`; a coordinate_system those of the
%   statements (interactions and assertions) naming it by
%   `coordinate_system_id`; a standalone value document (a `value` that is
%   not a statement) those of the statements and relations naming it by
%   `value_id`. (`purpose` retired: [purpose retires], Jess Haley,
%   2026-12-11, did-schema did_v2_go_forward_class_audit.md.) A data body owned by a value document takes the value's sessions
%   ([a body owned by a value follows the value]). A data body or a
%   standalone value naming a method by `method_id`, or a coordinate_system
%   by `coordinate_system_id`, is a user of it too, so the method or
%   coordinate_system also takes the body's or value's sessions ([a body or
%   value passes its sessions to what it names]; a body's sessions come from
%   its owner). A relation naming a method by its optional `method_id`
%   (did-schema relation.json, did-schema #712) is a user of it too: the
%   method takes the relation's sessions. A migration's `method_id` (the same
%   PR) is not read here: what a migration's method means for membership is
%   an open team question, and a migration has no session of its own.
%
%   A SHARED CLOCK. Two readings are on one clock when both are instants (a
%   date with `Z` or a named zone), both are local wall-clock dates on the same
%   frame, or both are seconds from the same `origin_id` on the same
%   `clock_owner_id` (with no origin, from the same frame). A timed relation
%   whose every end session has a reading on its clock takes the sessions
%   whose reading overlaps its own (ends inclusive); otherwise it falls back
%   to every session of its ends, and VIA says so ([a timed relation falls
%   back to all its ends' sessions]: the fallback is per relation). A
%   session's readings are those of the times it names by
%   `time_reference_id` and, with STATED true, of the times whose `frame_id`
%   is the session ([a session's extent is framed by the session],
%   2026-12-03).
%
%   A STATEMENT FRAMED BY A GROUP ([the walk fills in only; group-framed
%   statements], Jess Haley, 2026-12-11, item 2; STATED only): a time, or an
%   interaction's inline time, whose `frame_id` is a group entity (e.g. a
%   probe wiring framed by its epoch group, [one epoch group per distinct
%   epoch set]) is in the group's sessions (VIA `frame`), as one framed by a
%   session or an epoch is in its own; an interaction naming that time takes
%   them (VIA `time_reference`), and the entities the interaction names take
%   the interaction's (VIA `interaction`, or `method`). A group's sessions are
%   found by THE WALK OF RELATIONS, so these are derived with the walk, in
%   the same loop, repeated until nothing changes; an entity such an
%   interaction names states its own sessions and is not walked. Each reads
%   the document it takes sessions from (DEPS). REPORT counts the frames on
%   a group (`group_frames`). With STATED false a group frame is unresolved,
%   as before.
%
%   THE ORDER OF THE STEPS. The kinds are derived in this order: sessions,
%   epochs, times, interactions, entities, bare-date manipulations,
%   relations, assertions, standalone values, chemicals (after the
%   formulations that name them, whatever the store order: step 8b), data
%   bodies, then methods, coordinate_systems and purposes, then
%   v1 documents. A document reads another's
%   sessions only when the other comes earlier: an earlier kind, or the same
%   kind earlier in ORDER; otherwise it reads none (a relation whose end is
%   an assertion takes nothing from that end). The rule is applied
%   explicitly, so a preset document is read exactly as a derived one.
%
%   REPORT gives the denominator first: `documents` (derived), `preset` (read,
%   not derived), then the count of derived documents of each kind
%   (`by_kind`), `with_membership`, `without_membership` by kind, `rows`,
%   `relation_fallbacks`, `dataset_frames` (frames on the dataset, which give
%   no session), `unresolved_frames` (a frame naming no session, epoch or
%   dataset in DOCS) and `passes_rows` (the rows PASSES held); for the
%   experimental units, `unit_rows` (UNITS' rows), `with_unit_membership`
%   (derived documents with a unit row other than a unit's own),
%   `unit_only` (of those, with no session row: a subject only a study
%   names, a statement framed by a study) and `study_frames` (frames on a
%   study, each a unit row).
%
%   DEPS is a struct with cell columns document_id and dep: for each derived
%   document, what its derivation read: the id of every document it looked
%   up (found in DOCS or not) or whose sessions it read, and `in:<id>` for
%   every document whose INCOMING edges it read (an epoch its included_in
%   relations, an entity the interactions naming it, an assertion the
%   relations from each entity it reaches, a supporting document its users),
%   and `child:<id>` for a session whose relations as their child it read
%   (the `isPartOf` that puts it in a study; sqlitedb's upkeep gives the
%   child_id targets of an added or removed document this key).
%   A document whose derivation could change when D is added or removed
%   names D, or `in:<T>` for a T that D points at, or a document that does.
%
%   See also did2.database.sqlitedb.

if nargin < 2 || isempty(passes)
    passes = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
if nargin < 3 || isempty(preset)
    preset = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
if nargin < 4 || isempty(stated)
    stated = false;
end
if nargin < 5 || isempty(place)
    place = did2.database.relationPlacement('');
end
if nargin < 6 || isempty(presetUnits)
    presetUnits = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
stated = logical(stated);
% The parent's own variables end in X unless a nested function is meant to
% share them: MATLAB shares a variable between a nested function and its
% parent whenever both use the name, so the helpers below use none of these.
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
steps = zeros(1, n);
order = 1:n;
hasOrderX = isfield(docs, 'order');
for kX = 1:n
    kinds{kX} = kindOf(docs(kX));
    steps(kX) = stepOf(kinds{kX});
    if hasOrderX && ~isempty(docs(kX).order)
        order(kX) = double(docs(kX).order);
    end
end

% the sessions of each document: one cell per document, each an N x 2 cell
% {session_id, via}; a preset document's are its stored sessions
mem = repmat({cell(0, 2)}, 1, n);
compute = true(1, n);
for kX = 1:n
    if isKey(preset, ids{kX})
        compute(kX) = false;
        pX = preset(ids{kX});
        if isempty(pX)
            pX = {};
        end
        pX = unique(cellstr(pX));
        mem{kX} = [reshape(pX, [], 1), repmat({'preset'}, numel(pX), 1)];
    end
end
% the direct epochs and studies of each document (THE EXPERIMENTAL UNITS),
% the same shape; a preset document's are its stored units
umem = repmat({cell(0, 2)}, 1, n);
for kX = find(~compute)
    if isKey(presetUnits, ids{kX})
        pX = presetUnits(ids{kX});
        if isempty(pX)
            pX = {};
        end
        pX = unique(cellstr(pX));
        umem{kX} = [reshape(pX, [], 1), repmat({'preset'}, numel(pX), 1)];
    end
end
% an entity of type study: a unit, still of kind 'entity' (a study is
% walked into its sessions as before); shared with the nested helpers
isStudy = false(1, n);
if stated
    for kX = find(strcmp(kinds, 'entity'))
        isStudy(kX) = isVocab(docs(kX).type, 'entity_type', 'study');
    end
end
reads = repmat({{}}, 1, n);   % what each derived document read (DEPS)
% [a bare-date manipulation belongs to its entity's sessions]: its own kind,
% derived after the entities it reads (see A BARE-DATE MANIPULATION); only
% when membership is stated
% a chemical, a value, is derived after the other values (step 8b reads its
% formulations, which the bath assembler writes after their chemicals:
% did2.convert.resolveDeferredBaths makeBathVEta)
for kX = find(strcmp(kinds, 'value'))
    if any(strcmp(cellstr(docs(kX).chain), 'chemical'))
        steps(kX) = 8.5;
    end
end
for kX = find(strcmp(kinds, 'interaction') & stated)
    if isBareDateManipulation(kX)
        kinds{kX} = 'dated_manipulation';
        steps(kX) = stepOf('dated_manipulation');
    end
end
report = struct('documents', sum(compute), 'preset', n - sum(compute), 'by_kind', struct(), ...
    'with_membership', 0, 'without_membership', struct(), 'rows', 0, 'relation_fallbacks', 0, ...
    'relation_walked', 0, 'link_walked', 0, 'containment_walked', 0, 'unit_probe_walked', 0, ...
    'group_frames', 0, 'dataset_frames', 0, 'unresolved_frames', 0, 'passes_rows', double(passes.Count), ...
    'unit_rows', 0, 'with_unit_membership', 0, 'unit_only', 0, 'study_frames', 0);

% (Step 0, a document's own `session_id` edge, read the session it stored on
% a schema whose root declared the edge: did-schema 8f79be1d and before. It is
% gone with that set (did-schema did_v2_go_forward_class_audit.md, Jess Haley,
% 2026-12-15 [configuration shape removed]).)

% 1. a session is its own; where membership is stated it reads the
% relations whose child it is, for the study it `isPartOf` (THE
% EXPERIMENTAL UNITS): `child:<id>`, not `in:<id>`, since every document a
% session frames points at it, and adding one must not re-derive the session
for kX = find(strcmp(kinds, 'session') & compute)
    addRow(kX, ids{kX}, 'session');
    if stated
        read(kX, ['child:' ids{kX}]);
    end
end

% 2. an epoch: its included_in session; it is in itself, as a unit
for kX = find(strcmp(kinds, 'epoch') & compute)
    read(kX, ['in:' ids{kX}]);
    if stated
        addUnit(kX, ids{kX}, 'epoch');
    end
end
% a study is in itself, as a unit
for kX = find(isStudy & compute)
    addUnit(kX, ids{kX}, 'study');
end
for kX = find(strcmp(kinds, 'relation'))
    if isVocab(docs(kX).relation, 'relation', 'included_in')
        includedIn(kX);
    end
end

% 2a. an ingestion manifest: the sessions of the epoch it names ([a document
% that names an epoch is in its sessions], Jess Haley, 2026-12-20: "an
% ingestion_manifest is in the sessions of the epoch it names"; narrowly this
% class)
for kX = find(strcmp(kinds, 'ingestion_manifest') & compute)
    epX = edgeTargets(docs(kX), 'epoch_id');
    for iX = 1:numel(epX)
        eX = lookupFor(kX, epX{iX});
        addSessions(kX, memOf(kX, eX), 'epoch');
        addUnits(kX, umemOf(kX, eX), 'epoch');   % and in the epoch itself
    end
end

% a statement framed by a group (A STATEMENT FRAMED BY A GROUP): what takes
% a group's sessions, and what takes those, once the walk has placed the
% group: rows [receiver, source, via index into pullVias]; derived in the
% walk's loop (5c)
pullVias = {'frame', 'time_reference', 'interaction', 'method'};
pulls = zeros(0, 3);
groupFramed = false(1, n);   % a time or an interaction framed by a group
groupNamed = false(1, n);    % an entity a group-framed interaction names

% 3. a time: its frame
for kX = find(strcmp(kinds, 'time_reference') & compute)
    addFrames(kX);
end

% 4. an interaction: its inline time's frame, and its shared times' sessions
for kX = find(strcmp(kinds, 'interaction') & compute)
    addFrames(kX);
    timesX = edgeTargets(docs(kX), 'time_reference_id');
    for jX = 1:numel(timesX)
        tX = lookupFor(kX, timesX{jX});
        addFrom(kX, tX, 'time_reference');
        if tX > 0 && groupFramed(tX)
            % its shared time takes the group's sessions in the walk's loop
            pulls(end+1, :) = [kX, tX, 2]; %#ok<AGROW>
            groupFramed(kX) = true;
        end
    end
end

% 5. an entity: the interactions that name it (by method_id: a pipeline)
timeEdges = {'time_reference_id', 'frame_id', 'origin_id', 'clock_owner_id'};
for kX = find(strcmp(kinds, 'entity') & compute)
    read(kX, ['in:' ids{kX}]);
end
for kX = find(ismember(kinds, {'interaction', 'dated_manipulation'}))
    edX = docs(kX).edges;
    for jX = 1:numel(edX)
        nameX = char(edX(jX).name);
        if any(strcmp(nameX, timeEdges))
            continue;
        end
        eX = lookup(char(edX(jX).target));
        if eX > 0 && strcmp(kinds{eX}, 'entity')
            if stated
                % whether it is bare-dated (which gives the entity nothing)
                % is read from its times ([a calendar-dated unframed time
                % belongs to its entity's sessions]: any interaction)
                readTimes(eX, kX);
            end
            if strcmp(kinds{kX}, 'dated_manipulation')
                continue;
            elseif strcmp(nameX, 'method_id')
                addFrom(eX, kX, 'method');
                viaX = 4;
            else
                addFrom(eX, kX, 'interaction');
                viaX = 3;
            end
            if compute(eX) && framedByGroup(eX, kX)
                % the entity states its sessions through the interaction,
                % whose sessions are its group's: it is not walked; when
                % they come from the walk's loop, it takes them there
                groupNamed(eX) = true;
                if groupFramed(kX)
                    pulls(end+1, :) = [eX, kX, viaX]; %#ok<AGROW>
                end
            end
        end
    end
end

% 5. (also) an entity a document carried whole as v1 names: that document's
% base.session_id (A CARRIED V1 DOCUMENT NAMING AN ENTITY; stated only). The
% v1 document's own field is read, not its derived membership, so the order
% of the steps does not apply.
if stated
    for kX = find(strcmp(kinds, 'v1'))
        sidX = char(docs(kX).v1Session);
        if isempty(sidX)
            continue;
        end
        edX = docs(kX).edges;
        for jX = 1:numel(edX)
            eX = lookup(char(edX(jX).target));
            if eX > 0 && strcmp(kinds{eX}, 'entity') && compute(eX)
                read(eX, ids{kX});
                addRow(eX, sidX, 'v1_link');
            end
        end
    end
end

% 5a. a subject or a rig: the sessions it "participates in" ([every subject
% states its session], [every rig states its session])
for kX = find(strcmp(kinds, 'relation'))
    if isVocab(docs(kX).relation, 'relation', 'participates_in')
        participatesIn(kX);
    elseif stated && isVocab(docs(kX).relation, 'relation', 'has_participant')
        % a study's subjects (THE EXPERIMENTAL UNITS)
        hasParticipant(kX);
    end
end

% 5c. an entity no interaction names and that states no "participates in":
% the sessions of the documents its relations place it by (THE WALK OF
% RELATIONS), transitively; only where membership is stated
walkRelations();

% 5b. a bare-date manipulation: its entity's, and those its relations pass
% it to, as an assertion's ([a bare-date manipulation belongs to its entity's
% sessions]); before the relations, so a relation naming it as an end reads
% its sessions
children = passChildren();
for kX = find(strcmp(kinds, 'dated_manipulation') & compute)
    entX = edgeTargets(docs(kX), 'entity_id');
    for jX = 1:numel(entX)
        addSessions(kX, endSessions(kX, entX{jX}), 'bare_date_manipulation');
        addUnits(kX, endUnits(kX, entX{jX}), 'bare_date_manipulation');
        reachedX = reach(kX, entX{jX}, logical(docs(kX).distributive));
        for rX = 1:numel(reachedX)
            addSessions(kX, endSessions(kX, reachedX{rX}), 'bare_date_manipulation');
            addUnits(kX, endUnits(kX, reachedX{rX}), 'bare_date_manipulation');
        end
    end
end

% 6. a relation
readings = cell(1, n);   % each document's reading, filled on first use
framedBy = framedTimes();   % a session's times, found by their frame_id (stated only)
for kX = find(strcmp(kinds, 'relation') & compute)
    relationSessions(kX);
end

% 7. an assertion: its entity's, and those its relations pass it to
for kX = find(strcmp(kinds, 'assertion') & compute)
    entX = edgeTargets(docs(kX), 'entity_id');
    for jX = 1:numel(entX)
        addSessions(kX, endSessions(kX, entX{jX}), 'entity');
        addUnits(kX, endUnits(kX, entX{jX}), 'entity');
        reachedX = reach(kX, entX{jX}, logical(docs(kX).distributive));
        for rX = 1:numel(reachedX)
            addSessions(kX, endSessions(kX, reachedX{rX}), 'passes');
            addUnits(kX, endUnits(kX, reachedX{rX}), 'passes');
        end
    end
end

% 8. a standalone value: the statements and relations naming it by value_id
for kX = find(strcmp(kinds, 'value') & compute)
    read(kX, ['in:' ids{kX}]);
end
usedBy('value_id', {'interaction', 'dated_manipulation', 'assertion', 'relation'}, 'value');
% 8b. a chemical: the sessions of every formulation naming it by
% ingredient_id ([a chemical takes its formulations' sessions], Jess Haley,
% 2026-12-22; VH-Lab/DID-matlab#724). A formulation is a value, so it has
% its sessions from step 8; a chemical named by nothing keeps none.
for uX = find(strcmp(kinds, 'value'))
    if ~any(strcmp(cellstr(docs(uX).chain), 'formulation')); continue; end
    edX = docs(uX).edges;
    for jX = 1:numel(edX)
        if ~strcmp(char(edX(jX).name), 'ingredient_id'); continue; end
        tX = lookup(char(edX(jX).target));
        if tX > 0 && strcmp(kinds{tX}, 'value') && any(strcmp(cellstr(docs(tX).chain), 'chemical'))
            read(tX, ids{uX});   % the formulation's sessions (and 'in:<chemical>' from step 8)
            addFrom(tX, uX, 'ingredient');
        end
    end
end

% 9. a data body: its owner's (a statement, a relation, or a value); where
% membership is stated, an owner carried whole as v1 gives its own
% base.session_id (A BODY OWNED BY A CARRIED V1 DOCUMENT): v1 documents come
% last in the order of the steps, so their derived sessions are not read
for kX = find(strcmp(kinds, 'data_body') & compute)
    ownX = edgeTargets(docs(kX), 'owner_id');
    for jX = 1:numel(ownX)
        oX = lookupFor(kX, ownX{jX});
        if stated && oX > 0 && strcmp(kinds{oX}, 'v1')
            if ~isempty(char(docs(oX).v1Session))
                addRow(kX, char(docs(oX).v1Session), 'owner');
            end
            continue;
        end
        addFrom(kX, oX, 'owner');
    end
end

% 10. a method or coordinate_system: the sessions of what names it (a
% statement, a data body or a standalone value: [a body or value passes its
% sessions to what it names]; a method also a relation, by its optional
% `method_id`, did-schema #712). A migration naming a method is NOT a user
% here: its meaning is an open team question (see A SUPPORTING DOCUMENT).
for kX = find(ismember(kinds, {'method', 'coordinate_system'}) & compute)
    read(kX, ['in:' ids{kX}]);
end
usedBy('method_id', {'interaction', 'dated_manipulation', 'data_body', 'value', 'relation'}, 'method');
usedBy('coordinate_system_id', {'interaction', 'dated_manipulation', 'assertion', ...
    'data_body', 'value'}, ...
    'coordinate_system');

% 11. a document carried whole as v1: its base.session_id
for kX = find(strcmp(kinds, 'v1') & compute)
    sidX = char(docs(kX).v1Session);
    if ~isempty(sidX)
        addRow(kX, sidX, 'base.session_id');
    end
end

% the rows, the reads, and the report
totalX = sum(cellfun(@(q) size(q, 1), mem(compute)));
rows = struct('session_id', {cell(totalX, 1)}, 'document_id', {cell(totalX, 1)}, ...
    'via', {cell(totalX, 1)});
depCellsX = cell(1, n);
atX = 0;
for kX = find(compute)
    rdX = unique(reads{kX});
    rdX = rdX(~strcmp(rdX, ids{kX}));
    depCellsX{kX} = [repmat(ids(kX), numel(rdX), 1), reshape(rdX, [], 1)];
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
depAllX = vertcat(cell(0, 2), depCellsX{:});
deps = struct('document_id', {depAllX(:, 1)}, 'dep', {depAllX(:, 2)});
% the experimental units: each derived document's direct epochs and studies
unitCellsX = cell(1, n);
for kX = find(compute)
    uX = umem{kX};
    if isempty(uX)
        continue;
    end
    unitCellsX{kX} = [uX(:, 1), repmat(ids(kX), size(uX, 1), 1), uX(:, 2)];
    if any(~ismember(uX(:, 2), {'epoch', 'study'}))
        report.with_unit_membership = report.with_unit_membership + 1;
        if isempty(mem{kX})
            report.unit_only = report.unit_only + 1;
        end
    end
end
unitAllX = vertcat(cell(0, 3), unitCellsX{:});
units = struct('unit_id', {unitAllX(:, 1)}, 'document_id', {unitAllX(:, 2)}, ...
    'via', {unitAllX(:, 3)});
report.unit_rows = size(unitAllX, 1);

% ---- nested helpers (they share mem, docs, kinds, steps, order, compute,
% reads, ids, byId, report, readings, children, passes, place, stated, pulls,
% pullVias, groupFramed and groupNamed with the parent) ----

    function usedBy(edgeName, userKinds, want)
        % every document of a USERKINDS kind naming a WANT document by
        % EDGENAME gives it its sessions (via WANT)
        for u = find(ismember(kinds, userKinds))
            ed = docs(u).edges;
            for j = 1:numel(ed)
                if ~strcmp(char(ed(j).name), edgeName)
                    continue;
                end
                t = lookup(char(ed(j).target));
                if t > 0 && strcmp(kinds{t}, want)
                    addFrom(t, u, want);
                end
            end
        end
    end

    function tf = isBareDateManipulation(m)
        % an interaction M whose time is calendar-dated on no frame (see A
        % BARE-DATE MANIPULATION): its own inline time, or a time it names by
        % `time_reference_id`, is a date reading, or counts from one through
        % its `origin_id` chain ([a calendar-dated unframed time belongs to
        % its entity's sessions]); a time it names that is not in DOCS, or not
        % a time_reference, or that has a frame, makes it not bare
        tf = false;
        if ~isempty(edgeTargets(docs(m), 'frame_id'))
            return;
        end
        dated = isDateReading(docs(m).timeValue) || datedByOrigin(m, m);
        tr = edgeTargets(docs(m), 'time_reference_id');
        for i = 1:numel(tr)
            t = lookupFor(m, tr{i});
            if t == 0 || ~strcmp(kinds{t}, 'time_reference') ...
                    || ~isempty(edgeTargets(docs(t), 'frame_id'))
                return;
            end
            dated = dated || isDateReading(docs(t).timeValue) || datedByOrigin(m, t);
        end
        tf = dated;
    end

    function tf = datedByOrigin(r, t)
        % [a calendar-dated unframed time belongs to its entity's sessions]:
        % whether document T's `origin_id` chain, every time of it on no
        % frame, ends at a calendar-dated time (a date reading), e.g. a time
        % written before another (origin relation "precedes") whose origin is
        % a dated time. Document R reads every time on the chain. A time not
        % in DOCS, not a time_reference, or framed, ends the chain undated; a
        % cycle ends it undated.
        tf = false;
        seen = t;
        cur = t;
        while true
            og = edgeTargets(docs(cur), 'origin_id');
            if isempty(og)
                return;
            end
            nxt = lookupFor(r, og{1});
            if nxt == 0 || any(seen == nxt) || ~strcmp(kinds{nxt}, 'time_reference') ...
                    || ~isempty(edgeTargets(docs(nxt), 'frame_id'))
                return;
            end
            if isDateReading(docs(nxt).timeValue)
                tf = true;
                return;
            end
            seen(end+1) = nxt; %#ok<AGROW>
            cur = nxt;
        end
    end

    function readTimes(r, m)
        % document R read whether interaction M is bare-dated: M's times and
        % their origin chains
        datedByOrigin(r, m);
        tr = edgeTargets(docs(m), 'time_reference_id');
        for i = 1:numel(tr)
            t = lookupFor(r, tr{i});
            if t > 0
                datedByOrigin(r, t);
            end
        end
    end

    function read(r, key)
        % document R's derivation read KEY (an id, or 'in:<id>')
        if compute(r)
            reads{r}{end+1} = key;
        end
    end

    function k = lookupFor(r, id)
        % look up ID on behalf of document R, recording that R read it
        id = char(id);
        if ~isempty(id)
            read(r, id);
        end
        k = lookup(id);
    end

    function s = memOf(r, y)
        % the sessions of document Y as document R reads them: none unless
        % Y comes earlier (see THE ORDER OF THE STEPS)
        s = {};
        if y == 0
            return;
        end
        read(r, ids{y});
        if steps(y) < steps(r) || (steps(y) == steps(r) && order(y) < order(r))
            if ~isempty(mem{y})
                s = reshape(unique(mem{y}(:, 1)), 1, []);
            end
        end
    end

    function includedIn(k)
        % an epoch (the child) takes its included_in relation K's session;
        % where membership is stated, a session or an epoch that is part of
        % a study is in the study (VIA is_part_of: the link the upward
        % closure follows, THE EXPERIMENTAL UNITS)
        child = edgeTargets(docs(k), 'child_id');
        parent = edgeTargets(docs(k), 'parent_id');
        for i = 1:numel(child)
            e = lookup(child{i});
            if e == 0 || ~any(strcmp(kinds{e}, {'epoch', 'session'}))
                continue;
            end
            if strcmp(kinds{e}, 'session') && ~stated
                continue;
            end
            read(e, ids{k});
            for j = 1:numel(parent)
                s = lookupFor(e, parent{j});
                if s > 0 && strcmp(kinds{s}, 'session') && strcmp(kinds{e}, 'epoch')
                    addRow(e, parent{j}, 'included_in');
                elseif s > 0 && stated && isStudy(s)
                    addUnit(e, parent{j}, 'is_part_of');
                end
            end
        end
    end

    function hasParticipant(k)
        % a subject (the parent) of a study's (the child's) `has
        % participant` relation K is in the study (THE EXPERIMENTAL UNITS)
        child = edgeTargets(docs(k), 'child_id');
        parent = edgeTargets(docs(k), 'parent_id');
        for i = 1:numel(parent)
            e = lookup(parent{i});
            if e == 0 || ~strcmp(kinds{e}, 'entity')
                continue;
            end
            read(e, ids{k});
            for j = 1:numel(child)
                s = lookupFor(e, child{j});
                if s > 0 && isStudy(s)
                    addUnit(e, child{j}, 'has_participant');
                end
            end
        end
    end

    function walkRelations()
        % THE WALK (5c). The entities walked are those derived here whose
        % membership is still empty after steps 5 and 5a, and whose kind is
        % not session-less. Each relation gives each walked end the sessions
        % of the ends it is placed by (see THE WALK OF RELATIONS): a parent
        % those of its children, an end of an undirected relation those of
        % the other ends (both VIA relation_link), and, where the row says
        % so, a child those of its parents (VIA relation_containment),
        % repeated until nothing changes. A walked end reads the relation and
        % every end it is placed by, found in DOCS or not, so the incremental
        % upkeep widens its region to them (DEPS).
        if ~stated
            return;
        end
        pairs = zeros(0, 4);   % [walked entity, end it is placed by, relation, 1 link | 2 containment]
        walked = false(1, n);
        for e = find(strcmp(kinds, 'entity') & compute)
            % THE WALK FILLS IN ONLY: an entity a group-framed interaction
            % names has its own sessions (from that interaction, below)
            % (its units do not decide it: a subject a study names, with no
            % session, is walked for its sessions as before, THE
            % EXPERIMENTAL UNITS)
            walked(e) = isempty(mem{e}) && ~isSessionLessDoc(docs(e)) && ~groupNamed(e);
        end
        for r = find(strcmp(kinds, 'relation') & any(walked))
            if isVocab(docs(r).relation, 'relation', 'has_participant')
                % a study's subject is in the study, never by that in each
                % of the study's sessions: membership passes upward only
                % (THE EXPERIMENTAL UNITS)
                continue;
            end
            ch = edgeTargets(docs(r), 'child_id');
            pa = edgeTargets(docs(r), 'parent_id');
            rl = edgeTargets(docs(r), 'relatum_id');
            both = placesBoth(docs(r).relation);
            unitProbe = isVocab(docs(r).relation, 'relation', 'derived_from');
            links = cell(0, 3);   % {receiving end, end it is placed by, how}
            for a = 1:numel(pa)
                for b = 1:numel(ch)
                    links(end+1, :) = {pa{a}, ch{b}, 1}; %#ok<AGROW>
                    if both
                        links(end+1, :) = {ch{b}, pa{a}, 2}; %#ok<AGROW>
                    elseif unitProbe && isUnitOnProbe(ch{b}, pa{a})
                        links(end+1, :) = {ch{b}, pa{a}, 3}; %#ok<AGROW>
                    end
                end
            end
            for a = 1:numel(rl)
                for b = 1:numel(rl)
                    if a ~= b && ~strcmp(rl{a}, rl{b})
                        links(end+1, :) = {rl{a}, rl{b}, 1}; %#ok<AGROW>
                    end
                end
            end
            for q = 1:size(links, 1)
                e = lookup(links{q, 1});
                if e == 0 || ~walked(e) || strcmp(links{q, 1}, links{q, 2})
                    continue;
                end
                read(e, ids{r});
                read(e, char(links{q, 2}));
                o = lookup(links{q, 2});
                if o > 0 && any(strcmp(kinds{o}, {'entity', 'epoch', 'session'}))
                    pairs(end+1, :) = [e, o, r, links{q, 3}]; %#ok<AGROW>
                end
            end
        end
        % the statements framed by a group (A STATEMENT FRAMED BY A GROUP)
        % take their sessions in the same loop as the walk, since a group's
        % sessions come from the walk and a walked entity may take sessions
        % from an entity such a statement names
        vias = [{'relation_link', 'relation_containment', 'unit_probe'}, pullVias];
        pairs = [pairs; pulls(:, 1:2), zeros(size(pulls, 1), 1), pulls(:, 3) + 3];
        if isempty(pairs)
            return;
        end
        changed = true;
        while changed
            changed = false;
            for q = 1:size(pairs, 1)
                e = pairs(q, 1);
                o = pairs(q, 2);
                % the units the end gives, as it gives its sessions (THE
                % EXPERIMENTAL UNITS: a group follows its members, a part
                % its whole); read within the loop, as they grow
                u = walkUnits(o);
                if isempty(mem{o}) && isempty(u)
                    continue;
                end
                before = size(mem{e}, 1) + size(umem{e}, 1);
                if ~isempty(mem{o})
                    addSessions(e, reshape(unique(mem{o}(:, 1)), 1, []), vias{pairs(q, 4)});
                end
                addUnits(e, u, vias{pairs(q, 4)});
                if size(mem{e}, 1) + size(umem{e}, 1) > before
                    changed = true;
                end
            end
        end
        placed = walked & ~cellfun(@isempty, mem);
        report.relation_walked = sum(placed);
        for e = find(placed)
            v = mem{e}(:, 2);
            report.link_walked = report.link_walked + any(strcmp(v, 'relation_link'));
            report.containment_walked = report.containment_walked + any(strcmp(v, 'relation_containment'));
            report.unit_probe_walked = report.unit_probe_walked + any(strcmp(v, 'unit_probe'));
        end
    end

    function u = walkUnits(o)
        % the units document O gives along the walk: an epoch itself, a
        % session none (its studies are the computed closure), any other
        % its direct units as they stand in the walk's loop
        u = {};
        if ~stated
            return;
        end
        switch kinds{o}
            case 'epoch'
                u = {ids{o}};
            case 'session'
                u = {};
            otherwise
                if ~isempty(umem{o})
                    u = reshape(unique(umem{o}(:, 1)), 1, []);
                end
        end
    end

    function tf = isUnitOnProbe(childId, parentId)
        % [an unlabelled unit is in its probe's sessions]: the child is a
        % sorted-unit entity (type cell, or group: [an unlabelled unit is a
        % group]) and the parent a device entity (the probe)
        tf = false;
        unitK = lookup(childId);
        probeK = lookup(parentId);
        if unitK == 0 || probeK == 0 || ~strcmp(kinds{unitK}, 'entity') || ~strcmp(kinds{probeK}, 'entity')
            return;
        end
        tf = (isVocab(docs(unitK).type, 'entity_type', 'cell') ...
                || isVocab(docs(unitK).type, 'entity_type', 'group')) ...
            && isVocab(docs(probeK).type, 'entity_type', 'device');
    end

    function tf = framedByGroup(r, k)
        % whether interaction K's time (inline, or a time it names) is
        % framed by a group, read on behalf of document R (STATED only)
        tf = false;
        if ~stated
            return;
        end
        fr = edgeTargets(docs(k), 'frame_id');
        tr = edgeTargets(docs(k), 'time_reference_id');
        for i = 1:numel(tr)
            t = lookupFor(r, tr{i});
            if t > 0 && strcmp(kinds{t}, 'time_reference')
                fr = [fr, edgeTargets(docs(t), 'frame_id')]; %#ok<AGROW>
            end
        end
        for i = 1:numel(fr)
            g = lookupFor(r, fr{i});
            if g > 0 && strcmp(kinds{g}, 'entity') ...
                    && isVocab(docs(g).type, 'entity_type', 'group')
                tf = true;
                return;
            end
        end
    end

    function tf = placesBoth(term)
        % whether the binding row of relation TERM places its child in its
        % parent's sessions (PLACE.both), by node first, then by name
        tf = false;
        m = place.both;
        if isstruct(term) && isscalar(term)
            if isfield(term, 'node') && ~isempty(term.node) && isKey(m, char(term.node))
                tf = true;
                return;
            end
            if isfield(term, 'name') && ~isempty(term.name) && isKey(m, char(term.name))
                tf = true;
            end
        elseif (ischar(term) || isstring(term)) && ~isempty(term) && isKey(m, char(term))
            tf = true;
        end
    end

    function tf = isSessionLessDoc(d)
        % whether document D is of a kind the registry lists as session-less
        tf = false;
        sl = place.sessionLess;
        chain = cellstr(d.chain);
        if any(ismember(chain, sl.classes))
            tf = true;
            return;
        end
        t = d.type;
        if iscell(t) && ~isempty(t); t = t{1}; end
        if ~isstruct(t) || isempty(t)
            return;
        end
        t = t(1);
        if isfield(t, 'node') && ~isempty(t.node)
            tf = any(strcmp(sl.type_nodes, char(t.node)));
        elseif isfield(t, 'name') && ~isempty(t.name)
            tf = any(strcmpi(sl.type_names, char(t.name)));
        end
    end

    function participatesIn(k)
        % an entity (the child) takes the session its participates_in
        % relation K names (the parent)
        child = edgeTargets(docs(k), 'child_id');
        parent = edgeTargets(docs(k), 'parent_id');
        for i = 1:numel(child)
            e = lookup(child{i});
            if e == 0 || ~strcmp(kinds{e}, 'entity')
                continue;
            end
            read(e, ids{k});
            for j = 1:numel(parent)
                s = lookupFor(e, parent{j});
                if s > 0 && strcmp(kinds{s}, 'session')
                    addRow(e, parent{j}, 'participates_in');
                elseif s > 0 && stated && strcmp(kinds{s}, 'epoch')
                    % an epoch (THE EXPERIMENTAL UNITS): the entity is in
                    % the epoch, and, upward, in the epoch's session
                    addUnit(e, parent{j}, 'participates_in');
                    addSessions(e, memOf(e, s), 'participates_in');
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
        if ~compute(k)
            return;
        end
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
        % K takes every session SRC has (by any via), and its units
        if src == 0 || src == k || ~compute(k)
            return;
        end
        addSessions(k, memOf(k, src), via);
        addUnits(k, umemOf(k, src), via);
    end

    function addUnit(k, uid, via)
        % document K is in the epoch or study UID (THE EXPERIMENTAL UNITS)
        if ~compute(k) || ~stated
            return;
        end
        m = umem{k};
        if ~isempty(m) && any(strcmp(m(:, 1), uid) & strcmp(m(:, 2), via))
            return;
        end
        umem{k} = [m; {char(uid), via}];
    end

    function addUnits(k, uids, via)
        % addUnit for each of UIDS, in order, in one step: the ones K does
        % not already hold by VIA (and the first of each repeat) appended
        % at once. One addUnit per id rescanned and copied K's rows each
        % time, quadratic in the epochs a document is in: on Dab a rig, a
        % subject and the relations and assertions that read them are each
        % in all 1605 epochs (1,030,337 unit rows), which made every
        % derivation, and so every incremental upkeep, take minutes
        % (NDI-matlab run 50941409226).
        if isempty(uids) || ~compute(k) || ~stated
            return;
        end
        uids = cellfun(@char, reshape(uids, [], 1), 'UniformOutput', false);
        uids = unique(uids, 'stable');
        m = umem{k};
        if ~isempty(m)
            uids = uids(~ismember(uids, m(strcmp(m(:, 2), via), 1)));
        end
        if isempty(uids)
            return;
        end
        umem{k} = [m; uids, repmat({via}, numel(uids), 1)];
    end

    function u = umemOf(r, y)
        % the units document Y gives what reads it, as document R reads
        % them (THE ORDER OF THE STEPS, as memOf): an epoch is itself (in
        % any order: an epoch is in itself), a session gives none (its
        % studies are the computed closure, not a row of what it holds),
        % any other its direct units
        u = {};
        if y == 0 || ~stated
            return;
        end
        switch kinds{y}
            case 'epoch'
                u = {ids{y}};
                return;
            case {'session', 'dataset'}
                return;
        end
        if isStudy(y)
            u = {ids{y}};
            return;
        end
        if steps(y) < steps(r) || (steps(y) == steps(r) && order(y) < order(r))
            if ~isempty(umem{y})
                u = reshape(unique(umem{y}(:, 1)), 1, []);
            end
        end
    end

    function u = endUnits(r, id)
        % the units of one end of a relation (or of an assertion's
        % entity), read on behalf of document R; the read itself is
        % recorded by endSessions
        u = umemOf(r, lookup(id));
    end

    function addFrames(k)
        f = edgeTargets(docs(k), 'frame_id');
        for i = 1:numel(f)
            [sids, how, g] = frameSessions(k, f{i});
            switch how
                case 'dataset'
                    report.dataset_frames = report.dataset_frames + 1;
                case 'unresolved'
                    report.unresolved_frames = report.unresolved_frames + 1;
                case 'study'
                    % a statement's time framed by a study (THE
                    % EXPERIMENTAL UNITS): in the study, in no session
                    report.study_frames = report.study_frames + 1;
                    addUnit(k, f{i}, 'frame');
                case 'epoch'
                    addUnit(k, f{i}, 'frame');
                case 'group'
                    % the group's sessions, once the walk has found them
                    report.group_frames = report.group_frames + 1;
                    pulls(end+1, :) = [k, g, 1];
                    groupFramed(k) = true;
            end
            addSessions(k, sids, 'frame');
        end
    end

    function [sids, how, f] = frameSessions(r, id)
        sids = {};
        how = 'session';
        f = lookupFor(r, id);
        if f == 0
            how = 'unresolved';
            return;
        end
        switch kinds{f}
            case 'session'
                sids = {ids{f}};
            case 'epoch'
                sids = memOf(r, f);
                how = 'epoch';
            case 'dataset'
                how = 'dataset';
            case 'entity'
                % a group (STATED only): its sessions come from the walk
                if stated && isVocab(docs(f).type, 'entity_type', 'group')
                    how = 'group';
                elseif isStudy(f)
                    % a study (STATED only; THE EXPERIMENTAL UNITS)
                    how = 'study';
                else
                    how = 'unresolved';
                end
            otherwise
                how = 'unresolved';
        end
    end

    function sids = endSessions(r, id)
        % the sessions of one end of a relation (or of an assertion's
        % entity), read on behalf of document R
        sids = {};
        e = lookupFor(r, id);
        if e == 0
            return;
        end
        switch kinds{e}
            case 'session'
                sids = {ids{e}};
            case 'dataset'
                sids = {};
            otherwise
                sids = memOf(r, e);
        end
    end

    function relationSessions(k)
        d = docs(k);
        % a relation scoped to a recording: the retiring `epoch_id`, or its
        % own inline time's frame, the shape that replaces it (Jess Haley,
        % 2026-12-27 [the epoch of a relation is its time's frame], [a
        % relation carries its own time]; did-schema#652, #677). Both
        % shapes are read while the change is made
        ep = edgeTargets(d, 'epoch_id');
        fr = edgeTargets(d, 'frame_id');
        if ~isempty(ep) || ~isempty(fr)
            for i = 1:numel(ep)
                e = lookupFor(k, ep{i});
                addSessions(k, memOf(k, e), 'relation_epoch');
                addUnits(k, umemOf(k, e), 'relation_epoch');
            end
            relationFrames(k);
            return;
        end
        ends = [edgeTargets(d, 'child_id'), edgeTargets(d, 'parent_id'), ...
            edgeTargets(d, 'relatum_id'), edgeTargets(d, 'input_id'), edgeTargets(d, 'output_id')];
        sids = {};
        uids = {};
        for i = 1:numel(ends)
            sids = [sids, endSessions(k, ends{i})]; %#ok<AGROW>
            uids = [uids, endUnits(k, ends{i})]; %#ok<AGROW>
        end
        sids = unique(sids);
        uids = unique(uids);
        times = edgeTargets(d, 'time_reference_id');
        if isempty(times) && ~isempty(d.timeValue)
            % its own inline time, on no frame ([a relation carries its own
            % time]): compared with its ends' sessions as a shared one is
            times = ids(k);
        end
        if isempty(times)
            addSessions(k, sids, 'relation_untimed');
            addUnits(k, uids, 'relation_untimed');
            return;
        end
        relationUnits(k, uids, times);
        mine = readingsOf(k, times);
        keep = false(1, numel(sids));
        % a relation's time with a start and no end (a stay still open, e.g.
        % a patch on a plate never filmed) is not an instant: whether it
        % overlaps a session cannot be decided (T17 amendment), so it falls
        % back to every session of its ends ([a timed relation falls back to
        % all its ends' sessions]). An interaction's instant is unaffected:
        % this is the relation's own time only.
        comparable = ~isempty(mine) && ~anyOpenEnded(k, times);
        for i = 1:numel(sids)
            if ~comparable
                break;
            end
            s = lookupFor(k, sids{i});
            theirs = {};
            if s > 0
                % the session's times: those it names (the old shape) and
                % those framed by it ([a session's extent is framed by the
                % session]; as [times are linked from the time, not the
                % epoch] finds an epoch's)
                own = edgeTargets(docs(s), 'time_reference_id');
                if stated
                    read(k, ['in:' sids{i}]);
                end
                if isKey(framedBy, sids{i})
                    own = unique([own, framedBy(sids{i})], 'stable');
                end
                theirs = readingsOf(k, own);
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

    function relationFrames(k)
        % the frame of relation K's inline time, as an interaction's
        % (addFrames), except that a group frame's sessions and units are
        % read here: the relations come after the walk that finds them
        f = edgeTargets(docs(k), 'frame_id');
        for i = 1:numel(f)
            [sids, how, g] = frameSessions(k, f{i});
            switch how
                case 'dataset'
                    report.dataset_frames = report.dataset_frames + 1;
                case 'unresolved'
                    report.unresolved_frames = report.unresolved_frames + 1;
                case 'study'
                    report.study_frames = report.study_frames + 1;
                    addUnit(k, f{i}, 'frame');
                case 'epoch'
                    addUnit(k, f{i}, 'frame');
                case 'group'
                    report.group_frames = report.group_frames + 1;
                    sids = memOf(k, g);
                    addUnits(k, umemOf(k, g), 'frame');
            end
            addSessions(k, sids, 'frame');
        end
    end

    function relationUnits(k, uids, times)
        % the units of a timed relation K (THE EXPERIMENTAL UNITS): of its
        % ends' units UIDS, an epoch whose times (those framed by it, and
        % those it names) overlap the relation's on a shared clock, every
        % epoch when one of them is not on that clock (as the sessions fall
        % back), and every study (a study has no extent read here)
        if isempty(uids)
            return;
        end
        mine = readingsOf(k, times);
        comparable = ~isempty(mine) && ~anyOpenEnded(k, times);
        isEp = false(1, numel(uids));
        keep = false(1, numel(uids));
        for i = 1:numel(uids)
            % recorded (lookupFor), so the incremental upkeep widens its
            % region to the unit and to the times it frames (DEPS)
            s = lookupFor(k, uids{i});
            isEp(i) = s > 0 && strcmp(kinds{s}, 'epoch');
            if ~isEp(i) || ~comparable
                continue;
            end
            own = edgeTargets(docs(s), 'time_reference_id');
            read(k, ['in:' uids{i}]);
            if isKey(framedBy, uids{i})
                own = unique([own, framedBy(uids{i})], 'stable');
            end
            [same, over] = compareReadings(mine, readingsOf(k, own));
            if ~same
                comparable = false;
            end
            keep(i) = over;
        end
        if comparable
            addUnits(k, uids(isEp & keep), 'relation_time');
        else
            addUnits(k, uids(isEp), 'relation_time_fallback');
        end
        addUnits(k, uids(~isEp), 'relation_time_fallback');
    end

    function out = readingsOf(r, timeIds)
        out = {};
        for i = 1:numel(timeIds)
            t = lookupFor(r, timeIds{i});
            if t == 0
                continue;
            end
            if isempty(readings{t})
                readings{t} = {readingOf(t)};
            end
            v = readings{t}{1};
            if ~isempty(v)
                out{end+1} = v; %#ok<AGROW>
            end
        end
    end

    function tf = anyOpenEnded(r, timeIds)
        % true when any of the times TIMEIDS has a start and no end
        tf = false;
        for i = 1:numel(timeIds)
            t = lookupFor(r, timeIds{i});
            if t == 0
                continue;
            end
            v = docs(t).timeValue;
            if ~isstruct(v) || ~isscalar(v) || ~isfield(v, 'start') || ~isstruct(v.start) ...
                    || ~isscalar(v.start)
                continue;
            end
            if ~isfield(v, 'end') || ~isstruct(v.end) || ~isscalar(v.end) || ~hasPoint(v.end)
                tf = true;
                return;
            end
        end
    end

    function tf = hasPoint(p)
        % does the time point P state a date-time or a number of seconds?
        tf = (isfield(p, 'datetime') && ~isempty(p.datetime)) || ...
            (isfield(p, 'seconds') && isnumeric(p.seconds) && isscalar(p.seconds) ...
            && isfinite(p.seconds));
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

    function m = framedTimes()
        % frame id -> the ids of the time_reference documents framed by it
        % (empty unless membership is stated)
        m = containers.Map('KeyType', 'char', 'ValueType', 'any');
        for i = find(strcmp(kinds, 'time_reference') & stated)
            f = edgeTargets(docs(i), 'frame_id');
            for j = 1:numel(f)
                if isKey(m, f{j})
                    m(f{j}) = [m(f{j}), ids(i)];
                else
                    m(f{j}) = ids(i);
                end
            end
        end
    end

    function c = passChildren()
        % parent id -> {child id, passes, relation id} for every directed
        % relation whose `passes` carries something to its child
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
                        c(pa{a}) = [c(pa{a}); {ch{b}, p, ids{i}}];
                    else
                        c(pa{a}) = {ch{b}, p, ids{i}};
                    end
                end
            end
        end
    end

    function out = reach(r, id, distributive)
        % the entities an assertion R about ID is true of, through relations
        % that pass assertions (and, for a distributive assertion, through
        % relations that pass distributive statements), transitively; R
        % reads the relations from every entity it visits
        out = {};
        seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
        seen(char(id)) = true;
        todo = {char(id)};
        while ~isempty(todo)
            cur = todo{1};
            todo(1) = [];
            read(r, ['in:' cur]);
            if ~isKey(children, cur)
                continue;
            end
            c = children(cur);
            for i = 1:size(c, 1)
                read(r, c{i, 3});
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
elseif any(strcmp(chain, 'method'))
    kind = 'method';
elseif any(strcmp(chain, 'coordinate_system'))
    kind = 'coordinate_system';
elseif any(strcmp(chain, 'migration'))
    kind = 'migration';
elseif any(strcmp(chain, 'value')) && ~any(strcmp(chain, 'statement'))
    kind = 'value';
elseif any(strcmp(chain, 'ingestion_manifest'))
    kind = 'ingestion_manifest';
else
    kind = 'other';
end
end

function s = stepOf(kind)
% the step a kind is derived in (THE ORDER OF THE STEPS); 0 for a kind that
% never has a session (the dataset, a migration, any other)
switch kind
    case 'session'
        s = 1;
    case 'epoch'
        s = 2;
    case 'ingestion_manifest'
        s = 2.5;   % after the epochs it reads
    case 'time_reference'
        s = 3;
    case 'interaction'
        s = 4;
    case 'entity'
        s = 5;
    case 'relation'
        s = 6;
    case 'assertion'
        s = 7;
    case 'dated_manipulation'
        s = 5.5;   % after the entities it reads, before the relations that read it
    case 'value'
        s = 8;
    case 'data_body'
        s = 9;
    case {'method', 'coordinate_system'}
        s = 10;
    case 'v1'
        s = 11;
    otherwise
        s = 0;
end
end

function tf = isDateReading(v)
% a reading whose start is a date (`datetime`), not seconds
tf = false;
if iscell(v) && ~isempty(v); v = v{1}; end
if ~isstruct(v) || isempty(v); return; end
v = v(1);
tf = isfield(v, 'start') && isstruct(v.start) && ~isempty(v.start) ...
    && isfield(v.start, 'datetime') && ~isempty(v.start(1).datetime);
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
