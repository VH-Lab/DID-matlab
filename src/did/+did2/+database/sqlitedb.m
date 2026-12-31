classdef sqlitedb < handle
    % did2.database.sqlitedb  SQLite + JSON1 backend for v2 (V_eta) documents.
    %
    %   First database backend in the v2 line. Stores each document's full
    %   v2 JSON body in a single TEXT column on the `documents`
    %   table; the `superclasses` and `depends_on` sidecar tables hold
    %   the entries needed for `isa` and `depends_on` queries without
    %   walking JSON.
    %
    %   This is the "JSON1 fallback only" backend: every body predicate compiles to
    %   sqlite3 json_extract / json_each via did2.database.compileQuery,
    %   and the result set is post-filtered through the reference
    %   in-memory evaluator (did2.query.matches) to guarantee correctness
    %   even where the SQL compiler emits a permissive pre-filter
    %   (`regexp`, multi-element `exact_number`, etc.).
    %
    %   The class requires `mksqlite` on the MATLAB path. Schema layout
    %   matches §3.1 of the plan (without the step-4 generated columns
    %   and the step-5 queryable_array_elem sidecar; both can be added
    %   later without breaking the body / sidecar tables defined here).
    %
    %   did2.database.sqlitedb Methods:
    %       sqlitedb     - open or create a v2 SQLite database.
    %       close        - close the underlying mksqlite connection.
    %       isOpen       - has this instance an open connection?
    %       add          - insert one document or a list of documents.
    %       countV1      - how many stored documents are v1 ('did_v1'), of all.
    %       remove       - delete by id (string) or by did2.document, or a batch of them.
    %       has          - true if a document with the given id exists.
    %       get          - fetch the did2.document for an id.
    %       allIds       - return every document id (cellstr).
    %       count        - number of documents in the database.
    %       search       - return documents matching a did2.query.
    %       searchIds    - return the ids of documents matching a query.
    %       searchEdges  - the matches' named edges, without decoding bodies.
    %       searchValues - the matches' text at given paths, without decoding bodies.
    %       hasFile      - is a document's named file on this computer? (and where)
    %       filePath     - the path to a document's named file, or an error
    %       fileNames    - the file names a document records
    %       sessionsOf   - the sessions a document is a member of
    %       sessionMembers - the documents that are members of a session
    %       sessionMembership - every (session, document, via) row
    %       rebuildSessionMembership - rebuild the session index from the documents (repair)
    %       verifySessionMembership - report only: the stored index against a full rebuild
    %       checkSessionMembership - report only: stated membership vs a did_v1 document's base.session_id
    %       sessionMembershipMode - 'stated' (what the index is built from)
    %       currentVersion - the version number of a stored document
    %       update       - write a new version (refused unless based on the current one)
    %       retract      - withdraw a document with a reason (a new version)
    %       history      - every kept version of a document
    %       getAt        - a document as it was at a version
    %       createRelease - freeze the current (id, version) list under a name
    %       releases     - every release
    %       releaseMembers - the (id, version) list of a release
    %       getAsOf      - a document as a release lists it
    %       searchAsOf   - a search over a release's documents
    %       changesSince - report: what changed since a release
    %       erase        - remove a document and every version for good (logged)
    %       erasures     - the erasure log
    %       commits      - the commit log: one row per commitBatch that wrote
    %       commitOf     - the commit that wrote a version of a document
    %       inputPath    - the kept copy of a commit's input file, by its SHA-256
    %       releaseProvenance - the commit log entries of a release's versions (and a PROV summary)
    %
    %   VERSIONS (did-schema docs/plans/did_v2_go_forward_class_audit.md,
    %   Jess Haley, 2026-12-18 [documents are versioned]; did-schema #420). A
    %   document's id is its stable identity and every write is an immutable
    %   version. The `documents` table holds each id's CURRENT version, and
    %   every search table indexes only those rows, so every read that
    %   existed before versions (get, search, allIds, count, the session
    %   index, ...) answers exactly as before. A document's version is its
    %   top-level `version` (1 when the body states none: every document
    %   written before versions, and every migrated one). update and retract
    %   write version N+1 in one transaction: the current row moves, as a
    %   full copy, to `document_versions (id, version, ...)` with the file
    %   records it had (`version_files`), and the new body takes its place
    %   (same rowid). Each is refused unless the caller names the current
    %   version ('BasedOn'; optimistic concurrency) and gives a reason. A
    %   retraction is the current body with `retracted` true; it is not a
    %   delete. Searches (search, searchIds, searchEdges, searchValues,
    %   searchJson) leave retracted documents out by default (`retracted_ids`;
    %   [v2 writer design], 2026-12-18), and update may write one again. A release (`releases`, `release_members`) is a frozen list of
    %   (id, version); getAsOf / searchAsOf read as of it, changesSince
    %   reports what changed after it. erase is the separate operation for
    %   legal removal: it deletes the current row, every kept version, the
    %   id's release entries and the bytes nothing else records, and writes
    %   a row to `erasures`. remove is unchanged (the draft-stage delete):
    %   it leaves an id's kept versions in place. Only v2 documents are
    %   versioned; a carried did_v1 document is refused by update and retract.
    %   commitBatch writes adds, new versions and retractions in ONE
    %   transaction, each with the refusals of add, update and retract, and
    %   writes nothing when any is refused (did-schema
    %   docs/plans/did_v2_writer_spec.md section 7.3). createRelease refuses
    %   while a current, not retracted v2 document holds a staged term
    %   ({node: "", name: <label>}; stagedTermsInUse lists them; [v2 writer
    %   design], Jess Haley, 2026-12-18; writer spec section 10). The
    %   staged-term list (`staged_terms`: label, definition, optional
    %   ontology and node, who staged it, when, and its resolution) is
    %   written by commitBatch's 'StagedTerms' and 'ResolvedTerms' and read
    %   by stagedTerms; it is database state, not a v2 document. A release
    %   also waits for staged bindings ([adding a value to a fixed list is
    %   a widening], Jess Haley, 2026-12-21): createRelease refuses while an
    %   open staged binding (`staged_bindings`, not resolved by
    %   commitBatch's 'ResolvedBindings') has a current, not retracted user,
    %   a document recorded at write time in `staged_binding_uses` by
    %   StagedBindings `documents` (stagedBindingsInUse lists them).
    %
    %   THE COMMIT LOG (did-schema docs/plans/did_v2_go_forward_class_audit.md,
    %   Jess Haley, 2026-12-21 [every write records its provenance]): "every
    %   write of the v2 writer is recorded in a commit log inside the
    %   database, one row per write (when, by whom, the writer software and
    %   its version, the input file's name and SHA-256, the ids and versions
    %   written), beside the erasure log, not as a v2 document; every
    %   document version names the write that produced it; and a release
    %   exports the log entries of the versions it holds". commitBatch writes
    %   the `commits` row (its 'Provenance') and one `commit_writes (id,
    %   version, commit_id, operation)` row per version it writes, in its own
    %   transaction; commitOf and history name each version's commit;
    %   releaseProvenance exports a release's entries. A version written by
    %   add, update or retract alone (a migration, a direct call) names no
    %   commit, and the readers say so ('' / not logged), never a guess.
    %
    %   THE INPUT FILES OF A COMMIT ([files belong to the data they hold],
    %   [mapping tables travel with the dataset], Jess Haley, 2026-12-27;
    %   VH-Lab/DID-matlab#753): commitBatch's Provenance.inputs lists every
    %   input file the write read (`name`, `sha256`, `path`, `copy`), one
    %   `commit_inputs (commit_id, position, name, sha256, path, kept)` row
    %   each, in the order given; commits and commitOf rows carry them as
    %   `inputs`. An input with `copy` true is checked against its SHA-256
    %   and kept, by that hash, in the input store beside the commit log
    %   (inputDir, <db folder>/inputs/<sha256>), not as a v2 document;
    %   inputPath reads a kept copy back. The one-file columns
    %   (`input_name`, `input_sha256`) stay, filled from the first input,
    %   for older readers; a commit written before the list existed reads
    %   them as a list of one.
    %
    %   QUERYING BY MEMBERSHIP (Proposed (not decided); did-schema #414, step
    %   6): `did2.query('', 'member_of_session', SID)` matches the documents
    %   this index records as members of SID (a list: of any), and a carried
    %   did_v1 document by its base.session_id, which the index records
    %   (did2.database.compileQuery, MEMBER_OF_SESSION). A `base.session_id`
    %   query reads the index's rows for that field (via 'base.session_id').
    %
    %   NO documents.session_id. The documents table has no session_id
    %   column ([session membership is its own table], Jess Haley,
    %   2026-12-01: "documents.session_id is dropped with the switch"). A
    %   database written with the column is rebuilt without it when it is
    %   opened (dropSessionIdColumn), and its session index is rebuilt.
    %
    %   THE SESSION INDEX (did-schema docs/plans/did_v2_go_forward_class_audit.md,
    %   Decided by Jess Haley, 2026-11-30 [session membership is stated, not
    %   stored]; 2026-12-01 [a relation's sessions], [session membership is its
    %   own table]; did-schema #414). The `session_membership (session_id,
    %   document_id, via)` table holds each document's sessions, many to many:
    %   primary key over all three, a foreign key to `documents` with cascade,
    %   an index on `document_id`. It is written only here, kept on add and
    %   remove, and rebuilt from the documents by rebuildSessionMembership.
    %   It is built from stated membership ('stated'): each
    %       document's sessions are derived from its stated links by
    %       did2.database.deriveSessionMembership (VIA names the link). The
    %       index is updated incrementally (Decided by Jess Haley, 2026-12-02
    %       [the session index is updated incrementally]): an add or remove
    %       recomputes, in its own transaction, only the memberships it can
    %       change: the document itself, and the documents whose membership
    %       depends on it through their links. What each document's
    %       derivation read is kept in `session_membership_deps (document_id,
    %       dep)` (an id, or `in:<id>` for a document whose incoming edges it
    %       read); the documents to recompute are those that read an added or
    %       removed document, or the incoming edges of a document it points
    %       at, and, transitively, those that read them. They are derived
    %       again from the stored sessions of what they read (the PRESET of
    %       deriveSessionMembership), which gives the rows a full rebuild
    %       would. Only the rows that differ from the stored ones are
    %       written: a recomputed document whose rows did not change keeps
    %       them untouched (updateMembership, VH-Lab/DID-matlab #729), and
    %       each update reports what it examined and wrote. A large batch rebuilds the whole index instead, with the
    %       same result, because that is faster (measured on DID-matlab #582):
    %       an add holding more than 1% of the database, counted after the
    %       add ([the session index rebuilds past 1% of an add], 2026-12-03),
    %       and a batch remove of more than min(1% of the database, 200)
    %       documents, whose upkeep waits for the end of the batch ([the
    %       session index has a batch remove], [a batch remove rebuilds past
    %       1% or 200 documents], 2026-12-03).
    %   THE MEMBERSHIP CACHE (did-schema did_v2_go_forward_class_audit.md,
    %   Decided by Jess Haley, 2026-12-22 [the four experimental units],
    %   [time places statements, participation places entities], [NDI reads
    %   by dataset, with units as filters]; VH-Lab/DID-matlab#726). Beside
    %   the session index, `unit_membership (unit_id, document_id, via)`
    %   holds each document's direct EPOCHS and STUDIES (the fourth output of
    %   deriveSessionMembership; same keys, cascade and upkeep). Both are
    %   written in the same transaction as the documents by every write path
    %   (add, commitBatch, update, retract, remove, erase: membershipOnAdd,
    %   updateMembership and rebuildMembershipRows write both), and an index
    %   written before the table existed is rebuilt on open. Neither stores
    %   the upward closure (epoch to session to study): unitsOf and
    %   unitMembers compute it from the `is_part_of` rows. The session rows
    %   read as before for everything placed before the amendment, so a
    %   session-filtered read (sessionMembers, member_of_session) is
    %   unchanged; verifySessionMembership compares both tables with a
    %   rebuild.
    %   rebuildSessionMembership stays as the check-and-repair tool, and
    %   verifySessionMembership compares the stored index with a full
    %   derivation without writing. The mode the index was built in is kept
    %   in meta; opening a database whose index was built in another mode
    %   (the 'session_id' mode of the switch window, read from the dropped
    %   documents.session_id), or an index written before the incremental
    %   upkeep, rebuilds it.
    %
    %   FILES. A document records its files in `files.file_info`: each entry
    %   has a `name` and one or more `locations` (`location`, `uid`,
    %   `location_type`, `ingest`, `delete_original`). On add, every location
    %   with `ingest` true is COPIED into this database's file store,
    %   <folder of the database file>/files/<uid> -- the same layout as the
    %   legacy did.implementations.sqlitedb, so NDI's file_directory is the
    %   same folder for both -- and `delete_original` then removes the source.
    %   A location with `ingest` false is recorded and read where it is (a
    %   raw recording too large to copy). Every location gets a row in the
    %   `files` table, which is how hasFile / filePath find the bytes.
    %
    %   Ingestion REFUSES rather than warns (the legacy backend warned and
    %   stored the document anyway, so a failed copy left a document whose
    %   file was silently missing): an unsafe uid, a missing source, a
    %   location type other than 'file', or a uid already stored with
    %   different bytes is an error, and nothing of the batch is written --
    %   files copied for it are deleted again. Removing a document deletes
    %   the bytes it ingested, unless another document still records the
    %   same uid.
    %
    %   V1 DOCUMENTS (Decided by Jess Haley, 2026-10-24 [passthrough stays v1:
    %   how], did-schema V_eta_go_forward_class_audit.md): "a v1 document is
    %   stored in the same V2 database, with V_eta validation skipped for it
    %   and counted". A document whose document_class.schema_version is
    %   'did_v1' (did2.schema.isV1Stamp, 'Explicit') is stored WITHOUT V_eta
    %   validation, and add's REPORT counts it (denominator first); countV1
    %   counts what the database holds. It is read back as stored: the schema
    %   cache neither rehydrates it nor writes its matrices (cache.rehydrate,
    %   cache.matrixFieldPaths). An UNSTAMPED body is validated as before;
    %   only the declaration skips validation.
    %
    %   THE SCHEMA-GENERATION STAMP. `meta.schema_generation` names the
    %   generation of the database layout: 'V2' (SchemaGeneration). What
    %   each document is, is in its own document_class.schema_version. A
    %   database carrying any other stamp is refused on open; re-create it
    %   with the current DID-matlab (re-run the import or migration).
    %
    %   See also: did2.query, did2.database.compileQuery, did2.document.

    properties (SetAccess = private)
        filename (1,:) char = ''
        fileDir (1,:) char = ''     % where ingested files are stored: <db folder>/files
        inputDir (1,:) char = ''    % where kept copies of commit inputs are stored: <db folder>/inputs
    end

    properties (Access = private)
        dbid = []
        connFile = ''                % the file SQLite reports for dbid, read when it was opened
        closedByOwner (1,1) logical = false
        reconnects = 0
        schemaCache = []
        queryableScalarColumns = []  % struct array from did2.schema.cache.queryablePaths
        queryableScalarPaths = {}    % cellstr mirror, passed to compileQuery
        queryableArrayPathDefs = []  % struct array; one per [*]-bearing sub-field
        arrayDefParts = {}           % per def: its parentPath split on '.', once
        arrayDefsByBlock = []        % containers.Map: top-level block -> def indices
        scalarDefParts = {}          % per queryable scalar: its path split on '.', once
        scalarDefsByBlock = []       % containers.Map: top-level block -> scalar indices
        queryableArrayPaths = {}     % cellstr mirror, passed to compileQuery
        alwaysRecheck (1,1) logical = false   % test hook: recheck even an exact query
        presentClassMap = []         % classname -> true for every class in a stored chain; [] = not read
        leadCounts = []              % the counts compileQuery's isa lead reads (leadClassCount); [] = none read
        writesSinceCounts = 0        % documents added or removed since leadCounts was read
        derivedAny = true   % add: any derived row stored at the start of this add (none: no drop to run)
        queryableScalarMap = []      % path -> affinity, built once for compileQuery
        queryableArrayMap = []       % path -> affinity, built once for compileQuery
        queryableBootstrapOk (1,1) logical = false
        passesCache = []             % the binding registry's `passes`, read once (passesMap)
        placementCache = []          % the registry's session placement columns, read once (placementRules)
        rebuildFraction = 0.01       % stated mode: a batch over this share of the database rebuilds the index
        rebuildCap = 200             % stated mode: a batch remove over this many documents rebuilds it
        membershipUpkeep = struct('incremental', 0, 'full', 0, 'derived', 0, 'widened', 0, 'last', {{}}, ...
            'examined', 0, 'deleted', 0, 'inserted', 0, 'seconds', 0, 'report', [])   % test hook
    end

    properties (Constant, Access = private)
        SchemaVersion = 1
        % The meta.schema_generation stamp a new database gets, and the only
        % one assertSchema accepts (see the class help).
        SchemaGeneration = 'V2'
    end

    methods
        function obj = sqlitedb(filename, opts)
            % sqlitedb - open an existing v2 SQLite database, or create one.
            arguments
                filename (1,:) char
                opts.SchemaCache = []
            end
            if isempty(which('mksqlite'))
                error('did2:database:noMksqlite', ...
                    ['mksqlite is required for did2.database.sqlitedb. ' ...
                     'Install https://github.com/a-ma72/mksqlite and put it on the path.']);
            end
            obj.filename = filename;
            folder = fileparts(filename);
            if isempty(folder), folder = pwd; end
            obj.fileDir = fullfile(folder, 'files');
            obj.inputDir = fullfile(folder, 'inputs');
            obj.schemaCache = opts.SchemaCache;
            obj.bootstrapQueryableColumns();
            isNew = ~isfile(filename);
            obj.openConnection();
            if isNew
                obj.createSchema();
            else
                obj.assertSchema();
                obj.dropSessionIdColumn();
                obj.reconcileQueryableColumns();
                obj.reconcileQueryableScalarPaths();
                obj.reconcileQueryableArrayPaths();
            end
            obj.ensureFilesTable();
            obj.ensureVersionTables();
            obj.ensureDerivedTables();
            obj.ensureSessionMembership();
        end

        function delete(obj)
            obj.close();
        end

        function close(obj)
            % close - close the underlying mksqlite connection. Idempotent.
            %
            % Closes the connection only while it is still this database's:
            % if someone else closed it and its dbid now belongs to another
            % database, that database is left alone. After close, the
            % database stays closed; an operation on it is an error
            % (did2:database:closed) rather than a silent reopen.
            if obj.ownsConnection()
                try
                    mksqlite(obj.dbid, 'close');
                catch
                end
            end
            obj.dbid = [];
            obj.closedByOwner = true;
        end

        function tf = isOpen(obj)
            % isOpen - true unless this instance was closed with close().
            %
            % A connection closed by someone else (mksqlite(0, 'close'),
            % mksqlite('close') on its dbid) still counts as open: it is
            % reopened at the next operation (see ensureConnection).
            tf = ~obj.closedByOwner;
        end

        function report = add(obj, docOrList, opts)
            % add - insert one document or a list of documents.
            %
            %   db.add(doc)
            %   db.add({doc1, doc2, ...})
            %   db.add(docs, Validate=false) skips schema validation
            %       (the "unsafe_insert" escape hatch).
            %   REPORT = db.add(...) also says what was validated, denominator
            %       first: `documents` (the number given), `validated`,
            %       `v1_not_validated` (stamped 'did_v1': stored without V_eta
            %       validation, see the class help) and
            %       `not_validated_by_request` (Validate=false). The last
            %       three sum to `documents` whenever the add succeeds.
            arguments
                obj
                docOrList
                opts.Validate (1,1) logical = true
            end
            obj.ensureConnection();
            list = obj.normaliseDocList(docOrList);
            report = struct('documents', numel(list), 'validated', 0, ...
                'v1_not_validated', 0, 'not_validated_by_request', 0);
            if isempty(list)
                return;
            end
            % Files first, and all of them checked before anything is copied
            % or written: a refused file leaves the database untouched.
            plan = obj.ingestPlan(list);
            newlyCopied = obj.copyIngested(plan);
            % BATCH THE WHOLE LIST IN ONE TRANSACTION. Previously this looped
            % addOne, and each addOne committed on its own -- one fsync per
            % document. That dominated large writes: a ~16k-document migration
            % issued ~16k commits (measured ~450 s, ~393k mksqlite statements).
            % One transaction issues a single commit. This makes a batch add
            % all-or-nothing on error, which is the standard and safer semantics
            % for a bulk insert (no partially-written set is left behind).
            mksqlite(obj.dbid, 'BEGIN');
            try
                % with no derived row stored there is none to drop: skip the
                % per-document drop (a migration writes ~39,000 documents)
                any_ = mksqlite(obj.dbid, 'SELECT EXISTS(SELECT 1 FROM derived_rows) AS e');
                obj.derivedAny = logical(any_.e);
                addedIds = cell(1, numel(list));
                for k = 1:numel(list)
                    [how, addedIds{k}] = obj.insertRows(list{k}, opts.Validate);
                    report.(how) = report.(how) + 1;
                end
                obj.insertFileRows(plan);
                obj.membershipOnAdd(addedIds);
                obj.presentClassMap = [];   % the stored chains changed
                obj.writesSinceCounts = obj.writesSinceCounts + numel(list);
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                obj.deleteFiles(newlyCopied);
                rethrow(err);
            end
            % Only once the documents are stored: delete_original.
            for k = 1:numel(plan)
                if plan(k).ingest && plan(k).deleteOriginal && isfile(plan(k).location)
                    delete(plan(k).location);
                end
            end
        end

        function remove(obj, target)
            % remove - delete a document, or a batch of documents, by id or by did2.document.
            %
            %   db.remove(ID) or db.remove(DOC) deletes one document;
            %   db.remove({ID1, ID2, ...}) (ids or did2.documents) deletes a
            %   batch in ONE transaction: all of it, or none of it on error.
            %   An id that is not stored is ignored.
            %
            %   THE SESSION INDEX (Decided by Jess Haley,
            %   2026-12-03 [the session index has a batch remove], [a batch
            %   remove rebuilds past 1% or 200 documents]): its upkeep is
            %   deferred to the end of the batch, then the index is rebuilt
            %   once when the batch removes more than min(1% of the database,
            %   200) documents (the database as it was before the batch), and
            %   updated incrementally otherwise. A single remove is a batch of
            %   one.
            if iscell(target)
                ids = cellfun(@(t) obj.coerceId(t), reshape(target, 1, []), 'UniformOutput', false);
            elseif isa(target, 'did2.document') && numel(target) > 1
                ids = arrayfun(@(d) obj.coerceId(d), reshape(target, 1, []), 'UniformOutput', false);
            else
                ids = {obj.coerceId(target)};
            end
            ids = unique(ids(~cellfun(@isempty, ids)), 'stable');
            if isempty(ids)
                return;
            end
            obj.ensureConnection();
            stored = mksqlite(obj.dbid, ['SELECT DISTINCT uid FROM files WHERE ingested = 1 ' ...
                'AND doc_id IN (SELECT value FROM json_each(?))'], jsonencode(ids));
            % The derived rows recording a removed document or a document it
            % points at (session_id excepted) are dropped in the same
            % transaction as the documents (see derivedPut).
            % ON DELETE CASCADE handles superclasses / depends_on / files rows.
            mksqlite(obj.dbid, 'BEGIN');
            try
                obj.removeRows(ids);
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
            obj.presentClassMap = [];   % the stored chains changed
            obj.writesSinceCounts = obj.writesSinceCounts + numel(ids);
            % The bytes these documents ingested go with them, unless another
            % document (or a kept earlier version) still records the same uid.
            obj.deleteUnrecordedBytes(stored);
        end

        function [tf, path] = hasFile(obj, idOrDoc, name)
            % hasFile - is the document's file NAME on this computer?
            %
            %   [TF, PATH] = db.hasFile(ID, NAME): TF true when a location the
            %   document records for NAME holds the bytes here -- its ingested
            %   copy in fileDir, else a location it records without ingesting.
            %   PATH is that file ('' when TF is false).
            id = obj.coerceId(idOrDoc);
            obj.ensureConnection();
            rows = mksqlite(obj.dbid, ...
                ['SELECT uid, location, location_type, ingested FROM files ' ...
                 'WHERE doc_id = ? AND filename = ? ORDER BY rowid ASC'], id, char(name));
            tf = false;
            path = '';
            for k = 1:numel(rows)
                if rows(k).ingested
                    if ~did.file.isSafeUid(rows(k).uid), continue; end
                    p = fullfile(obj.fileDir, rows(k).uid);
                elseif strcmpi(rows(k).location_type, 'file')
                    p = rows(k).location;
                else
                    continue;
                end
                if isfile(p)
                    tf = true;
                    path = p;
                    return;
                end
            end
        end

        function path = filePath(obj, idOrDoc, name)
            % filePath - the path to the document's file NAME; an error when
            % it is not here (never an empty path).
            [tf, path] = obj.hasFile(idOrDoc, name);
            if tf
                return;
            end
            id = obj.coerceId(idOrDoc);
            if ~obj.has(id)
                error('did2:database:missingDocument', 'No document with id "%s".', id);
            end
            obj.ensureConnection();
            n = mksqlite(obj.dbid, ...
                'SELECT COUNT(*) AS n FROM files WHERE doc_id = ? AND filename = ?', id, char(name));
            if double(n(1).n) == 0
                error('did2:database:noSuchFile', ...
                    'Document "%s" records no file named "%s".', id, char(name));
            end
            error('did2:database:fileNotHere', ...
                ['Document "%s" records file "%s", but none of its %d location(s) ' ...
                 'holds the bytes on this computer.'], id, char(name), double(n(1).n));
        end

        function names = fileNames(obj, idOrDoc)
            % fileNames - the file names the document records (cellstr, in
            % the order they were added).
            id = obj.coerceId(idOrDoc);
            obj.ensureConnection();
            rows = mksqlite(obj.dbid, ...
                ['SELECT filename FROM files WHERE doc_id = ? ' ...
                 'GROUP BY filename ORDER BY MIN(rowid) ASC'], id);
            names = obj.rowsToCellstr(rows, 'filename');
        end

        function tf = has(obj, idOrDoc)
            % has - does a document with this id exist?
            id = obj.coerceId(idOrDoc);
            obj.ensureConnection();
            row = mksqlite(obj.dbid, ...
                'SELECT 1 AS hit FROM documents WHERE id = ?', id);
            tf = ~isempty(row);
        end

        function doc = get(obj, idOrDoc)
            % get - fetch a did2.document for the given id.
            id = obj.coerceId(idOrDoc);
            row = obj.verifiedRead('SELECT body FROM documents WHERE id = ?', {id});
            if isempty(row)
                error('did2:database:missingDocument', ...
                    'No document with id "%s".', id);
            end
            % SchemaCache: JSON cannot carry an empty struct array or a
            % ragged one, so a document read back without rehydration is
            % not the document that was written. See cache.rehydrate.
            doc = did2.document.fromJSON(row(1).body, ...
                'SchemaCache', obj.resolveSchemaCache());
        end

        function ids = allIds(obj)
            % allIds - every document id, in insertion order.
            obj.ensureConnection();
            rows = mksqlite(obj.dbid, ...
                'SELECT id FROM documents ORDER BY rowid ASC');
            ids = obj.rowsToCellstr(rows, 'id');
        end

        function n = count(obj)
            % count - number of documents.
            obj.ensureConnection();
            row = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM documents');
            n = double(row(1).n);
        end

        function [nV1, nTotal] = countV1(obj)
            % countV1 - how many stored documents are v1 documents, of all.
            %
            %   [NV1, NTOTAL] = db.countV1(): NV1 is the number of documents
            %   whose document_class.schema_version is 'did_v1' (stored
            %   without V_eta validation, see the class help); NTOTAL, the
            %   denominator, is db.count(). One query each, no body decoded.
            obj.ensureConnection();
            row = mksqlite(obj.dbid, ...
                ['SELECT COUNT(*) AS n FROM documents WHERE ' ...
                 'json_extract(body, ''$.document_class.schema_version'') = ?'], ...
                'did_v1');
            nV1 = double(row(1).n);
            nTotal = obj.count();
        end

        function docs = search(obj, q, opts)
            % search - return the documents matching a did2.query.
            %
            %   A RETRACTED document is left out ([v2 writer design], Jess
            %   Haley, 2026-12-18): db.search(Q, 'IncludeRetracted', true)
            %   returns it too. get still reads it, with its reason.
            %
            %   A depends_on whose target is itself a query (see
            %   did2.query/hasNested) is answered in two steps: the target
            %   query is searched first (deeper nesting the same way), and
            %   the edge is then matched against the ids it found, both in
            %   the SQL and in the in-memory recheck, which needs the ids.
            arguments
                obj
                q (1,1) did2.query
                opts.IncludeRetracted (1,1) logical = false
            end
            q = obj.resolveNested(q);
            [whereSQL, params, exact] = did2.database.compileQuery(q, ...
                'QueryablePaths', obj.compileScalarPaths(), ...
                'QueryableArrayPaths', obj.compileArrayPaths(), ...
                'PresentClasses', obj.presentClasses(), ...
                'ClassCount', @(c) obj.leadClassCount(c), ...
                'SessionCount', @(sid) obj.leadSessionCount(sid));
            if ~opts.IncludeRetracted
                whereSQL = did2.database.sqlitedb.visible(whereSQL);
            end
            sql = ['SELECT id, body FROM documents WHERE ' whereSQL ...
                ' ORDER BY rowid ASC'];
            rows = obj.verifiedRead(sql, params);
            % EXACT (compileQuery): the SQL matches exactly what the
            % evaluator matches, so the in-memory recheck is skipped. It was
            % about half the cost of reading a migrated NDI session
            % (NDI-matlab run 42261433789). Anything inexact is rechecked.
            docs = obj.rowsToDocs(rows, q, ~exact || obj.alwaysRecheck);
        end

        function edges = searchEdges(obj, q, names)
            % searchEdges - the edges of the documents matching a query,
            % read from the depends_on sidecar without decoding the bodies.
            %
            %   EDGES = db.searchEdges(Q, NAMES) returns a struct array with
            %   fields doc_id, name and document_id: for every document Q
            %   matches, in the order search(Q) returns them (rowid), each of
            %   its depends_on entries whose name is in NAMES (a cellstr), in
            %   the order the document lists them. A document with none of
            %   those edges contributes no row. An entry the sidecar does not
            %   hold (an empty name or target) is not returned. NAMES '*'
            %   returns every entry the sidecar holds, whatever its name (a
            %   reader that needs edges whose names it cannot list, such as
            %   NDI's numbered `time_reference_id_<n>`).
            %
            %   The bodies are not decoded when Q is EXACT (compileQuery):
            %   the SQL then matches exactly what search would return. A
            %   did_v1 document among the matches, and every match of an
            %   inexact Q, is read and rechecked as search does, so the
            %   answer is search's either way. For a reader that needs only
            %   ids (NDI's migrated-element reads; Jess Haley, 2026-11-06:
            %   "Speed can't be slower than v1").
            arguments
                obj
                q (1,1) did2.query
                names
            end
            allNames = (ischar(names) || (isstring(names) && isscalar(names))) ...
                && strcmp(char(names), '*');
            names = reshape(cellstr(names), 1, []);
            q = obj.resolveNested(q);
            [whereSQL, params, exact] = did2.database.compileQuery(q, ...
                'QueryablePaths', obj.compileScalarPaths(), ...
                'QueryableArrayPaths', obj.compileArrayPaths(), ...
                'PresentClasses', obj.presentClasses(), ...
                'ClassCount', @(c) obj.leadClassCount(c), ...
                'SessionCount', @(sid) obj.leadSessionCount(sid));
            sql = ['SELECT documents.id AS doc_id, edge_out.name AS name, ' ...
                'edge_out.document_id AS document_id, ' ...
                'json_extract(documents.body, ''$.document_class.schema_version'') AS stamp ' ...
                'FROM documents JOIN depends_on edge_out ON edge_out.doc_id = documents.id ' ...
                'WHERE ' did2.database.sqlitedb.visible(whereSQL) ' AND (? OR edge_out.name IN (SELECT value FROM json_each(?))) ' ...
                'ORDER BY documents.rowid ASC, edge_out.rowid ASC'];
            rows = obj.verifiedRead(sql, [params, {double(allNames), jsonencode(names)}]);
            edges = struct('doc_id', {}, 'name', {}, 'document_id', {});
            if isempty(rows)
                return;
            end
            keep = true(1, numel(rows));
            verdict = containers.Map('KeyType', 'char', 'ValueType', 'logical');
            for k = 1:numel(rows)
                id = char(rows(k).doc_id);
                stamp = rows(k).stamp;
                if exact && ~obj.alwaysRecheck && ~(ischar(stamp) && strcmp(stamp, 'did_v1'))
                    continue;
                end
                if ~isKey(verdict, id)
                    verdict(id) = q.matches(obj.get(id));
                end
                keep(k) = verdict(id);
            end
            rows = rows(keep);
            edges = struct('doc_id', cellfun(@char, {rows.doc_id}, 'UniformOutput', false), ...
                'name', cellfun(@char, {rows.name}, 'UniformOutput', false), ...
                'document_id', cellfun(@char, {rows.document_id}, 'UniformOutput', false));
        end

        function rows = searchValues(obj, q, paths, opts)
            % searchValues - field values of the documents matching a query,
            % read from the queryable sidecars without decoding bodies.
            %
            %   ROWS = db.searchValues(Q, PATHS) returns a struct array, one
            %   element per document search(Q) returns, in its order, with
            %   fields doc_id and values: a 1xN cell, the value at each of
            %   the N dot-paths in PATHS. A TEXT path gives char ('' where
            %   the document has none); a REAL or INTEGER path gives a double
            %   ([] where none). A path with one `[*]` level
            %   ('term.value[*].node') gives its array's FIRST element's value.
            %
            %   The path 'document_class.class_name' is read from the
            %   documents table's classname column.
            %
            %   ROWS = db.searchValues(Q, PATHS, 'AllElements', true) gives,
            %   for each `[*]` path, a 1xM cell of every element's value, in
            %   element order ('' / [] for an element without one), M the
            %   largest element index among that document's requested paths
            %   with the same array.
            %
            %   The bodies are not decoded when Q is EXACT (compileQuery) and
            %   every path is a queryable path (queryable_scalar_elem, or
            %   queryable_array_elem for a `[*]` path) of TEXT, REAL or
            %   INTEGER affinity: the sidecars hold, per document (and per
            %   element), the value json_extract reads there; an empty value
            %   or NaN has no row and reads as missing. A did_v1 match, a
            %   match of an inexact Q, and any other path, are answered from
            %   the decoded, rechecked document as search does. For readers
            %   that need a few fields of many documents (NDI's migrated-
            %   session reads; Jess Haley, 2026-11-06: "Speed can't be
            %   slower than v1").
            arguments
                obj
                q (1,1) did2.query
                paths
                opts.AllElements (1,1) logical = false
            end
            paths = reshape(cellstr(paths), 1, []);
            q = obj.resolveNested(q);
            [whereSQL, params, exact] = did2.database.compileQuery(q, ...
                'QueryablePaths', obj.compileScalarPaths(), ...
                'QueryableArrayPaths', obj.compileArrayPaths(), ...
                'PresentClasses', obj.presentClasses(), ...
                'ClassCount', @(c) obj.leadClassCount(c), ...
                'SessionCount', @(sid) obj.leadSessionCount(sid));
            m = obj.compileScalarPaths();
            am = obj.compileArrayPaths();
            % each path: its sidecar ('s' scalar, 'a' array, '' none) and kind
            kinds = repmat({''}, 1, numel(paths));   % 'text' | 'num'
            where = repmat({''}, 1, numel(paths));
            for j = 1:numel(paths)
                aff = '';
                if strcmp(paths{j}, 'document_class.class_name')
                    % the documents table's classname column
                    where{j} = 'c'; kinds{j} = 'text';
                    continue;
                end
                if isa(m, 'containers.Map') && isKey(m, paths{j})
                    where{j} = 's'; aff = upper(char(m(paths{j})));
                elseif isa(am, 'containers.Map') && isKey(am, paths{j}) ...
                        && numel(strfind(paths{j}, '[*]')) == 1
                    where{j} = 'a'; aff = upper(char(am(paths{j})));
                end
                switch aff
                    case 'TEXT'
                        kinds{j} = 'text';
                    case {'REAL', 'INTEGER'}
                        kinds{j} = 'num';
                    otherwise
                        where{j} = '';
                end
            end
            for j = 1:numel(paths)
                if isempty(kinds{j})   % read from the document: by its shape
                    kinds{j} = 'any';
                end
            end
            rows = struct('doc_id', {}, 'values', {});
            if ~exact || any(cellfun(@isempty, where)) || obj.alwaysRecheck
                docs = obj.search(q);
                for k = 1:numel(docs)
                    rows(end+1) = struct('doc_id', did2.document.idOf(docs{k}), ...
                        'values', {obj.valuesOf(docs{k}, paths, kinds, opts.AllElements)}); %#ok<AGROW>
                end
                return;
            end
            hits = obj.verifiedRead(['SELECT documents.id AS doc_id, documents.classname AS classname, ' ...
                'json_extract(documents.body, ''$.document_class.schema_version'') AS stamp ' ...
                'FROM documents WHERE ' did2.database.sqlitedb.visible(whereSQL) ' ORDER BY documents.rowid ASC'], params);
            if isempty(hits)
                return;
            end
            ids = cellfun(@char, {hits.doc_id}, 'UniformOutput', false);
            isC = strcmp(where, 'c');
            isS = strcmp(where, 's');
            isA = strcmp(where, 'a');
            % The sidecar rows come back keyed by POSITION, not by text: SQL
            % joins each row to its document's index in IDS and its path's
            % index (json_each keys) and orders them, so the rows are placed
            % into a documents x paths cell by subscript, with no per-row
            % lookup (NDI-matlab run 42325912635: the per-row map over ~25,000
            % body dimension rows was most of ingestedArchives' 9.8 s).
            missing = cell(1, numel(paths));
            for j = 1:numel(paths)
                missing{j} = did2.database.sqlitedb.missingOf(kinds{j});
                if isA(j) && opts.AllElements; missing{j} = {}; end
            end
            V = repmat(missing, numel(ids), 1);
            idsJ = jsonencode(ids);
            if any(isS)
                sv = mksqlite(obj.dbid, ['SELECT d.key AS di, p.key AS pj, 1 AS elem_index, ' ...
                    'COALESCE(s.value_text, '''') AS value_text, ' ...
                    'COALESCE(s.value_num, 0) AS value_num, (s.value_num IS NULL) AS num_null ' ...
                    'FROM json_each(?) d JOIN queryable_scalar_elem s ON s.doc_id = d.value ' ...
                    'JOIN json_each(?) p ON p.value = s.path'], idsJ, jsonencode(paths(isS)));
                V = did2.database.sqlitedb.placeRows(V, sv, find(isS), kinds, false, {});
            end
            if any(isA)
                sql = ['SELECT d.key AS di, p.key AS pj, a.elem_index AS elem_index, ' ...
                    'COALESCE(a.value_text, '''') AS value_text, ' ...
                    'COALESCE(a.value_num, 0) AS value_num, (a.value_num IS NULL) AS num_null ' ...
                    'FROM json_each(?) d JOIN queryable_array_elem a ON a.doc_id = d.value ' ...
                    'JOIN json_each(?) p ON p.value = a.path'];
                if ~opts.AllElements
                    sql = [sql ' WHERE a.elem_index = 1'];
                end
                av = mksqlite(obj.dbid, [sql ' ORDER BY d.key, p.key, a.elem_index'], ...
                    idsJ, jsonencode(paths(isA)));
                base = cellfun(@(x) strtok(x, '['), paths, 'UniformOutput', false);
                base(~isA) = {''};
                V = did2.database.sqlitedb.placeRows(V, av, find(isA), kinds, opts.AllElements, base);
            end
            for k = 1:numel(hits)
                id = ids{k};
                stamp = hits(k).stamp;
                if ischar(stamp) && strcmp(stamp, 'did_v1')
                    d = obj.get(id);
                    if ~q.matches(d)
                        continue;
                    end
                    v = obj.valuesOf(d, paths, kinds, opts.AllElements);
                else
                    v = V(k, :);
                end
                if any(isC) && ~(ischar(stamp) && strcmp(stamp, 'did_v1'))
                    v(isC) = {char(hits(k).classname)};
                end
                rows(end+1) = struct('doc_id', id, 'values', {v}); %#ok<AGROW>
            end
        end

        function rows = searchJson(obj, q, paths)
            % searchJson - parts of the documents matching a query, decoded
            % from their stored JSON without rebuilding the documents.
            %
            %   ROWS = db.searchJson(Q, PATHS) returns a struct array, one
            %   element per document search(Q) returns, in its order, with
            %   fields doc_id and values: a 1xN cell, the value at each of
            %   the N dot-paths in PATHS (no `[*]`), as jsondecode reads that
            %   part of the stored body ([] where the document has none).
            %
            %   The values are NOT rehydrated: an array of structs may come
            %   back as a struct array or a cell, a number list as a column,
            %   a one-element list as a scalar -- jsondecode's shapes, not
            %   the MATLAB shapes search's documents are rebuilt to
            %   (did2.schema.cache/rehydrate). For a reader that only looks
            %   at leaf values and accepts either shape (NDI's probe wiring
            %   reader, ndi.vintage.wiredDeviceString). Rebuilding was most of
            %   the cost of reading a document (NDI-matlab run 42334220421:
            %   rehydrate 5.05 s of fromJSON's 6.32 s for 15,657 documents).
            %
            %   When Q is EXACT (compileQuery) the bodies are read with one
            %   json_extract per document and no recheck. A did_v1 match,
            %   and every match of an inexact Q, is read and rechecked as
            %   search does, and its values are taken from the rebuilt
            %   document.
            arguments
                obj
                q (1,1) did2.query
                paths
            end
            paths = reshape(cellstr(paths), 1, []);
            if any(contains(paths, '['))
                error('did2:sqlitedb:searchJsonPath', ...
                    'searchJson takes plain dot-paths (no array index): %s', strjoin(paths, ', '));
            end
            q = obj.resolveNested(q);
            [whereSQL, params, exact] = did2.database.compileQuery(q, ...
                'QueryablePaths', obj.compileScalarPaths(), ...
                'QueryableArrayPaths', obj.compileArrayPaths(), ...
                'PresentClasses', obj.presentClasses(), ...
                'ClassCount', @(c) obj.leadClassCount(c), ...
                'SessionCount', @(sid) obj.leadSessionCount(sid));
            rows = struct('doc_id', {}, 'values', {});
            if ~exact || obj.alwaysRecheck
                docs = obj.search(q);
                for k = 1:numel(docs)
                    rows(end+1) = struct('doc_id', did2.document.idOf(docs{k}), ...
                        'values', {did2.database.sqlitedb.structPaths(docs{k}.toStruct(), paths)}); %#ok<AGROW>
                end
                return;
            end
            % json_extract with several paths returns one JSON array of
            % their values; document_class.class_name (always text, in
            % either layout: a flat document has no base.id) leads it, so
            % jsondecode always gives a cell, whatever the values
            sel = strjoin(cellfun(@(p) ['''$.' p ''''], paths, 'UniformOutput', false), ', ');
            hits = obj.verifiedRead(['SELECT documents.id AS doc_id, ' ...
                'json_extract(documents.body, ''$.document_class.schema_version'') AS stamp, ' ...
                'json_extract(documents.body, ''$.document_class.class_name'', ' sel ') AS vals ' ...
                'FROM documents WHERE ' did2.database.sqlitedb.visible(whereSQL) ' ORDER BY documents.rowid ASC'], params);
            for k = 1:numel(hits)
                id = char(hits(k).doc_id);
                stamp = hits(k).stamp;
                if ischar(stamp) && strcmp(stamp, 'did_v1')
                    d = obj.get(id);
                    if ~q.matches(d)
                        continue;
                    end
                    v = did2.database.sqlitedb.structPaths(d.toStruct(), paths);
                else
                    v = jsondecode(char(hits(k).vals));
                    v = reshape(v(2:end), 1, []);
                end
                rows(end+1) = struct('doc_id', id, 'values', {v}); %#ok<AGROW>
            end
        end

        function [found, sid] = sessionOfId(obj, id)
            % sessionOfId - is there a document with this id, and its session.
            %
            %   [FOUND, SID] = db.sessionOfId(ID): FOUND is true when the
            %   database holds a document with base.id ID (what get(ID)
            %   finds); SID is its `base.session_id` as the session index
            %   records it (a carried did_v1 document's own field, via
            %   'base.session_id'; what the compiled `base.session_id`
            %   predicate reads), '' for a flat v2 document, which stores
            %   none. One query, no decode: for a caller that only asks whether a document of a
            %   session exists (NDI's ndi.element/id; NDI-matlab run
            %   42336070408: 612 such checks, each a compiled search).
            arguments
                obj
                id
            end
            sid = '';
            obj.ensureMembershipCurrent();
            rows = obj.verifiedRead(['SELECT documents.id AS doc_id, ' ...
                did2.database.sqlitedb.storedSessionSQL() ' AS sid ' ...
                'FROM documents WHERE documents.id = ?'], {char(id)});
            found = ~isempty(rows);
            if found && ischar(rows(1).sid)
                sid = rows(1).sid;
            end
        end

        function rows = jsonById(obj, ids, paths)
            % jsonById - documents by id, parts of each decoded but not rebuilt.
            %
            %   ROWS = db.jsonById(IDS, PATHS): one row per id in IDS that
            %   the database holds, in IDS order (each id once), with fields
            %   doc_id, session_id (its `base.session_id`, as sessionOfId
            %   gives it) and
            %   values, as searchJson gives them: the value at each plain
            %   dot-path of PATHS as jsondecode reads it from the stored body,
            %   not rebuilt. A did_v1 document's values are taken from the
            %   rebuilt document. Read by key with one query and no query to
            %   compile: NDI read element entities as an `or` of 200 base.id
            %   tests (NDI-matlab run 42336070408: 1,275 query translations
            %   in one getelements).
            arguments
                obj
                ids
                paths
            end
            ids = unique(reshape(cellstr(ids), 1, []), 'stable');
            paths = reshape(cellstr(paths), 1, []);
            if any(contains(paths, '['))
                error('did2:sqlitedb:searchJsonPath', ...
                    'jsonById takes plain dot-paths (no array index): %s', strjoin(paths, ', '));
            end
            rows = struct('doc_id', {}, 'session_id', {}, 'values', {});
            if isempty(ids)
                return;
            end
            sel = strjoin(cellfun(@(p) ['''$.' p ''''], paths, 'UniformOutput', false), ', ');
            if ~isempty(sel); sel = [', ' sel]; end
            obj.ensureMembershipCurrent();
            hits = obj.verifiedRead(['SELECT documents.id AS doc_id, ' ...
                did2.database.sqlitedb.storedSessionSQL() ' AS sid, ' ...
                'json_extract(documents.body, ''$.document_class.schema_version'') AS stamp, ' ...
                'json_extract(documents.body, ''$.document_class.class_name''' sel ') AS vals ' ...
                'FROM json_each(?) w JOIN documents ON documents.id = w.value ORDER BY w.key'], ...
                {jsonencode(ids)});
            for k = 1:numel(hits)
                id = char(hits(k).doc_id);
                stamp = hits(k).stamp;
                sid = '';
                if ischar(hits(k).sid); sid = hits(k).sid; end
                if ischar(stamp) && strcmp(stamp, 'did_v1')
                    v = did2.database.sqlitedb.structPaths(obj.get(id).toStruct(), paths);
                elseif isempty(paths)
                    v = cell(1, 0);
                else
                    v = jsondecode(char(hits(k).vals));
                    v = reshape(v(2:end), 1, []);
                end
                rows(end+1) = struct('doc_id', id, 'session_id', sid, 'values', {v}); %#ok<AGROW>
            end
        end

        % ---- the session index (see "THE SESSION INDEX" in the class help) ----

        function mode = sessionMembershipMode(~)
            % sessionMembershipMode - what the session index is built from:
            %   always 'stated' (each document's stated links,
            %   did2.database.deriveSessionMembership). The 'session_id' mode
            %   of the switch window read documents.session_id, which is
            %   dropped ([session membership is its own table]).
            mode = 'stated';
        end

        function report = rebuildSessionMembership(obj)
            % rebuildSessionMembership - rebuild the session index from the documents.
            %
            %   REPORT = db.rebuildSessionMembership() empties
            %   session_membership and fills it again from the stored
            %   documents, in one transaction, from the documents' stated
            %   links (did2.database.deriveSessionMembership), with
            %   the record of what each derivation read
            %   (session_membership_deps, which the incremental upkeep of add
            %   and remove reads). It is the check-and-repair tool ([the
            %   session index is updated incrementally]): the index add and
            %   remove keep is the one it writes (verifySessionMembership
            %   compares them without writing). Running it twice gives the
            %   same rows. REPORT, denominator first: `documents` (stored),
            %   `mode`, `rows` (written), `deps` (dependency rows written),
            %   `unit_rows` (the epoch and study rows written, THE MEMBERSHIP
            %   CACHE) and `derivation` (deriveSessionMembership's report).
            obj.ensureConnection();
            mksqlite(obj.dbid, 'BEGIN');
            try
                derivation = obj.rebuildMembershipRows();
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
            nDocs = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM documents');
            nRows = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM session_membership');
            nDeps = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM session_membership_deps');
            nUnits = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM unit_membership');
            report = struct('documents', double(nDocs.n), 'mode', obj.sessionMembershipMode(), ...
                'rows', double(nRows.n), 'deps', double(nDeps.n), 'unit_rows', double(nUnits.n), ...
                'derivation', derivation);
        end

        function report = verifySessionMembership(obj, opts)
            % verifySessionMembership - REPORT ONLY: the stored index against a full rebuild.
            %
            %   REPORT = db.verifySessionMembership() derives the whole index
            %   as rebuildSessionMembership would, in memory, and compares it
            %   with the rows stored (the ones add and remove keep). It writes
            %   nothing. REPORT, denominator first:
            %     documents      the stored documents
            %     mode           'stated'
            %     rows_stored, rows_rebuilt
            %                    the (session, document, via) rows in each
            %     rows_missing   rebuilt rows not stored (cellstr 'document|session|via')
            %     rows_extra     stored rows a rebuild would not write
            %     deps_stored, deps_rebuilt, deps_missing, deps_extra
            %                    the same for the record of what each
            %                    derivation read ('document|dep')
            %     units_stored, units_rebuilt, units_missing, units_extra
            %                    the same for the epoch and study rows
            %                    ('document|unit|via'; THE MEMBERSHIP CACHE)
            %     same           true when nothing is missing or extra
            %   Printed (denominator first) unless Quiet is true. A
            %   difference is repaired by rebuildSessionMembership.
            arguments
                obj
                opts.Quiet (1,1) logical = false
            end
            obj.ensureConnection();
            mode = obj.sessionMembershipMode();
            nDocs = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM documents');
            [rows, ~, deps, units] = did2.database.deriveSessionMembership( ...
                obj.membershipFacts(), obj.passesMap(), [], true, obj.placementRules());
            rebuiltRows = strcat(rows.document_id, '|', rows.session_id, '|', rows.via);
            rebuiltDeps = strcat(deps.document_id, '|', deps.dep);
            rebuiltUnits = strcat(units.document_id, '|', units.unit_id, '|', units.via);
            r = mksqlite(obj.dbid, ['SELECT document_id || ''|'' || unit_id || ''|'' || via AS k ' ...
                'FROM unit_membership']);
            storedUnits = unique(did2.database.sqlitedb.textColumn(r, 'k'));
            rebuiltUnits = unique(reshape(rebuiltUnits, 1, []));
            r = mksqlite(obj.dbid, ['SELECT document_id || ''|'' || session_id || ''|'' || via AS k ' ...
                'FROM session_membership']);
            storedRows = did2.database.sqlitedb.textColumn(r, 'k');
            r = mksqlite(obj.dbid, 'SELECT document_id || ''|'' || dep AS k FROM session_membership_deps');
            storedDeps = did2.database.sqlitedb.textColumn(r, 'k');
            rebuiltRows = unique(reshape(rebuiltRows, 1, []));
            rebuiltDeps = unique(reshape(rebuiltDeps, 1, []));
            storedRows = unique(storedRows);
            storedDeps = unique(storedDeps);
            report = struct('documents', double(nDocs.n), 'mode', mode, ...
                'rows_stored', numel(storedRows), 'rows_rebuilt', numel(rebuiltRows), ...
                'rows_missing', {reshape(setdiff(rebuiltRows, storedRows), 1, [])}, ...
                'rows_extra', {reshape(setdiff(storedRows, rebuiltRows), 1, [])}, ...
                'deps_stored', numel(storedDeps), 'deps_rebuilt', numel(rebuiltDeps), ...
                'deps_missing', {reshape(setdiff(rebuiltDeps, storedDeps), 1, [])}, ...
                'deps_extra', {reshape(setdiff(storedDeps, rebuiltDeps), 1, [])}, ...
                'units_stored', numel(storedUnits), 'units_rebuilt', numel(rebuiltUnits), ...
                'units_missing', {reshape(setdiff(rebuiltUnits, storedUnits), 1, [])}, ...
                'units_extra', {reshape(setdiff(storedUnits, rebuiltUnits), 1, [])}, 'same', false);
            report.same = isempty(report.rows_missing) && isempty(report.rows_extra) ...
                && isempty(report.deps_missing) && isempty(report.deps_extra) ...
                && isempty(report.units_missing) && isempty(report.units_extra);
            if ~opts.Quiet
                fprintf(['session index check (report only): %d documents, mode %s; rows stored %d, ' ...
                    'rebuilt %d, missing %d, extra %d; deps stored %d, rebuilt %d, missing %d, extra %d\n'], ...
                    report.documents, mode, report.rows_stored, report.rows_rebuilt, ...
                    numel(report.rows_missing), numel(report.rows_extra), report.deps_stored, ...
                    report.deps_rebuilt, numel(report.deps_missing), numel(report.deps_extra));
                fprintf(['  unit rows (epochs and studies) stored %d, rebuilt %d, missing %d, ' ...
                    'extra %d\n'], report.units_stored, report.units_rebuilt, ...
                    numel(report.units_missing), numel(report.units_extra));
            end
        end

        function sids = sessionsOf(obj, idOrDoc)
            % sessionsOf - the sessions a document is a member of (sorted cellstr; {} when none)
            obj.ensureConnection();
            obj.ensureMembershipCurrent();
            r = mksqlite(obj.dbid, ['SELECT DISTINCT session_id AS s FROM session_membership ' ...
                'WHERE document_id = ? ORDER BY session_id'], obj.coerceId(idOrDoc));
            sids = did2.database.sqlitedb.textColumn(r, 's');
        end

        function ids = sessionMembers(obj, sid)
            % sessionMembers - the ids of the documents that are members of session SID (sorted cellstr)
            arguments
                obj
                sid (1,:) char
            end
            obj.ensureConnection();
            obj.ensureMembershipCurrent();
            r = mksqlite(obj.dbid, ['SELECT DISTINCT document_id AS d FROM session_membership ' ...
                'WHERE session_id = ? ORDER BY document_id'], sid);
            ids = did2.database.sqlitedb.textColumn(r, 'd');
        end

        function rows = sessionMembership(obj)
            % sessionMembership - every row of the session index
            %
            %   ROWS is a struct array (session_id, document_id, via), sorted
            %   by document_id, session_id and via.
            obj.ensureConnection();
            obj.ensureMembershipCurrent();
            r = mksqlite(obj.dbid, ['SELECT session_id, document_id, via FROM session_membership ' ...
                'ORDER BY document_id, session_id, via']);
            rows = struct('session_id', {}, 'document_id', {}, 'via', {});
            for k = 1:numel(r)
                rows(end+1) = struct('session_id', char(r(k).session_id), ... %#ok<AGROW>
                    'document_id', char(r(k).document_id), 'via', char(r(k).via));
            end
        end

        function ids = unitsOf(obj, idOrDoc)
            % unitsOf - every experimental unit a document is in (sorted cellstr; {} when none)
            %
            %   IDS = db.unitsOf(DOC) lists the sessions, epochs and studies
            %   DOC is in (THE MEMBERSHIP CACHE in the class help): its
            %   sessions (as sessionsOf gives them), its direct epochs and
            %   studies, and, upward, every study a session or an epoch
            %   among them is part of (VIA is_part_of), computed here, never
            %   stored ([time places statements, participation places
            %   entities], Jess Haley, 2026-12-22). Membership passes upward
            %   only: a document of a session is in none of its epochs.
            obj.ensureConnection();
            obj.ensureMembershipCurrent();
            id = obj.coerceId(idOrDoc);
            r = mksqlite(obj.dbid, ['WITH RECURSIVE up(u) AS (' ...
                'SELECT x FROM (SELECT session_id AS x FROM session_membership WHERE document_id = ? ' ...
                'UNION SELECT unit_id AS x FROM unit_membership WHERE document_id = ?) ' ...
                'UNION SELECT m.unit_id FROM unit_membership m JOIN up ON m.document_id = up.u ' ...
                'WHERE m.via = ''is_part_of'') SELECT DISTINCT u FROM up ORDER BY u'], id, id);
            ids = did2.database.sqlitedb.textColumn(r, 'u');
        end

        function ids = unitMembers(obj, unitId)
            % unitMembers - the ids of the documents in a session, an epoch or a study (sorted cellstr)
            %
            %   IDS = db.unitMembers(UNIT) is the filter a dataset-wide read
            %   applies for the unit UNIT ([NDI reads by dataset, with units
            %   as filters], Jess Haley, 2026-12-22): the documents whose
            %   session or direct unit is UNIT, or a session or an epoch
            %   that is part of UNIT (VIA is_part_of, transitively: the
            %   upward closure, computed here, never stored). For a session
            %   it is sessionMembers(UNIT); for an epoch, the documents
            %   placed in the epoch, and not every document of its session.
            arguments
                obj
                unitId (1,:) char
            end
            obj.ensureConnection();
            obj.ensureMembershipCurrent();
            r = mksqlite(obj.dbid, ['WITH RECURSIVE down(u) AS (SELECT ? ' ...
                'UNION SELECT m.document_id FROM unit_membership m JOIN down ON m.unit_id = down.u ' ...
                'WHERE m.via = ''is_part_of'') ' ...
                'SELECT DISTINCT d FROM (' ...
                'SELECT document_id AS d FROM unit_membership WHERE unit_id IN (SELECT u FROM down) ' ...
                'UNION SELECT document_id AS d FROM session_membership ' ...
                'WHERE session_id IN (SELECT u FROM down)) ORDER BY d'], unitId);
            ids = did2.database.sqlitedb.textColumn(r, 'd');
        end

        function rows = unitMembership(obj)
            % unitMembership - every row of the unit index (the direct epochs and studies)
            %
            %   ROWS is a struct array (unit_id, document_id, via), sorted by
            %   document_id, unit_id and via. The session rows are
            %   sessionMembership's; neither holds the upward closure
            %   (unitsOf and unitMembers compute it).
            obj.ensureConnection();
            obj.ensureMembershipCurrent();
            r = mksqlite(obj.dbid, ['SELECT unit_id, document_id, via FROM unit_membership ' ...
                'ORDER BY document_id, unit_id, via']);
            rows = struct('unit_id', {}, 'document_id', {}, 'via', {});
            for k = 1:numel(r)
                rows(end+1) = struct('unit_id', char(r(k).unit_id), ... %#ok<AGROW>
                    'document_id', char(r(k).document_id), 'via', char(r(k).via));
            end
        end

        function report = checkSessionMembership(obj, opts)
            % checkSessionMembership - REPORT ONLY: stated membership against a stored session id.
            %
            %   REPORT = db.checkSessionMembership() derives every stored
            %   document's sessions from its stated links
            %   (did2.database.deriveSessionMembership) and compares them
            %   with the session id the document itself stores: a carried
            %   did_v1 document's `base.session_id`, read from its body
            %   (a flat v2 document stores none). It writes nothing and
            %   changes nothing. REPORT, denominator first:
            %     documents        the stored documents (each is in exactly one of
            %                      the six counts below)
            %     with_session_id  of them, those that store a base.session_id
            %     agree            derived sessions are exactly {session_id}
            %     agree_and_more   session_id is one of several derived sessions
            %     differ           derived sessions, none of them session_id
            %     derived_none     a session_id, and no derived session
            %     derived_only     derived sessions, and no session_id
            %     neither          no session_id and no derived session
            %     derived_none_by_class, differ_by_class
            %                      N x 2 cells {class name, count}
            %     derivation       deriveSessionMembership's report
            %     orphans          did2.database.sessionOrphans' report: the
            %                      v2 documents with no derived session
            %                      whose kind is not a dataset-level kind
            %                      the binding registry lists
            %                      (did2.database.sessionLessKinds; did-schema
            %                      [dataset-level documents have no session
            %                      membership], Jess Haley, 2026-12-10); its
            %                      count is NaN (not measured) when the
            %                      registry has no list
            %   Printed (denominator first) unless Quiet is true.
            arguments
                obj
                opts.Quiet (1,1) logical = false
            end
            obj.ensureConnection();
            facts = obj.membershipFacts();
            [rows, derivation, ~, units] = did2.database.deriveSessionMembership( ...
                facts, obj.passesMap(), [], true, obj.placementRules());
            kinds = did2.database.sessionLessKinds('');
            try
                kinds = did2.database.sessionLessKinds(obj.resolveSchemaCache().schemaPath);
            catch
            end
            orphans = did2.database.sessionOrphans(facts, rows, kinds, units);
            derived = containers.Map('KeyType', 'char', 'ValueType', 'any');
            for k = 1:numel(rows.document_id)
                id = rows.document_id{k};
                if isKey(derived, id)
                    derived(id) = unique([derived(id), rows.session_id(k)]);
                else
                    derived(id) = rows.session_id(k);
                end
            end
            d = mksqlite(obj.dbid, ['SELECT id, classname, ' ...
                'json_extract(body, ''$.base.session_id'') AS session_id FROM documents ORDER BY rowid']);
            names = {'agree', 'agree_and_more', 'differ', 'derived_none', 'derived_only', 'neither'};
            report = struct('documents', numel(d), 'with_session_id', 0);
            for k = 1:numel(names)
                report.(names{k}) = 0;
            end
            noneBy = containers.Map('KeyType', 'char', 'ValueType', 'double');
            differBy = containers.Map('KeyType', 'char', 'ValueType', 'double');
            for k = 1:numel(d)
                sid = '';
                if ischar(d(k).session_id); sid = d(k).session_id; end
                got = {};
                if isKey(derived, char(d(k).id)); got = derived(char(d(k).id)); end
                cls = char(d(k).classname);
                if ~isempty(sid)
                    report.with_session_id = report.with_session_id + 1;
                end
                if isempty(sid) && isempty(got)
                    c = 'neither';
                elseif isempty(sid)
                    c = 'derived_only';
                elseif isempty(got)
                    c = 'derived_none';
                    noneBy(cls) = did2.database.sqlitedb.mapGet(noneBy, cls) + 1;
                elseif isequal(got, {sid})
                    c = 'agree';
                elseif any(strcmp(got, sid))
                    c = 'agree_and_more';
                else
                    c = 'differ';
                    differBy(cls) = did2.database.sqlitedb.mapGet(differBy, cls) + 1;
                end
                report.(c) = report.(c) + 1;
            end
            report.derived_none_by_class = [noneBy.keys()', noneBy.values()'];
            report.differ_by_class = [differBy.keys()', differBy.values()'];
            report.derivation = derivation;
            report.orphans = orphans;
            if ~opts.Quiet
                fprintf(['session membership check (report only): %d documents, %d with ' ...
                    'base.session_id; stated membership derived for %d (%d rows)\n'], ...
                    report.documents, report.with_session_id, derivation.with_membership, ...
                    derivation.rows);
                fprintf(['  agree %d   agree_and_more %d   differ %d   derived_none %d   ' ...
                    'derived_only %d   neither %d\n'], report.agree, report.agree_and_more, ...
                    report.differ, report.derived_none, report.derived_only, report.neither);
                fprintf(['  relation fallbacks %d   dataset frames %d   group frames %d   ' ...
                    'unresolved frames %d   passes rows read %d\n'], derivation.relation_fallbacks, ...
                    derivation.dataset_frames, derivation.group_frames, ...
                    derivation.unresolved_frames, derivation.passes_rows);
                if orphans.measured
                    fprintf(['  orphans: %d v2 documents checked (%d carried v1 not checked); ' ...
                        '%d with a session, %d in an epoch or a study only, %d dataset-level ' ...
                        '(%d relations, %d assertions), %d ORPHANS\n'], orphans.checked, ...
                        orphans.v1_not_checked, orphans.with_membership, orphans.in_unit_only, ...
                        orphans.session_less, orphans.session_less_relations, ...
                        orphans.session_less_assertions, orphans.orphans);
                    for k = 1:size(orphans.orphans_by_kind, 1)
                        fprintf('  orphan       %-40s %d\n', orphans.orphans_by_kind{k, 1}, ...
                            orphans.orphans_by_kind{k, 2});
                    end
                else
                    fprintf(['  orphans: NOT MEASURED (%d v2 documents; the binding registry ' ...
                        'lists no session_less_kinds)\n'], orphans.checked);
                end
                for k = 1:size(report.derived_none_by_class, 1)
                    fprintf('  derived_none %-40s %d\n', report.derived_none_by_class{k, 1}, ...
                        report.derived_none_by_class{k, 2});
                end
                for k = 1:size(report.differ_by_class, 1)
                    fprintf('  differ       %-40s %d\n', report.differ_by_class{k, 1}, ...
                        report.differ_by_class{k, 2});
                end
            end
        end

        % ---- derived rows (Jess Haley, 2026-11-09: "Build the derived index";
        % [1 yes, 2 a, 3 yes]) ----
        %
        % A DERIVED-ROW STORE: rows a caller computes from the documents
        % (never written by hand), kept in index tables beside the documents
        % (derived_rows, derived_deps), never as documents and never in the
        % schema. Each row is (namespace, scope, key) -> an opaque text value
        % and a schema version, and records the ids of the documents it was
        % derived from. Every add or remove of a document D drops, in the same
        % transaction, every row whose recorded ids include D or any document
        % D's edges point at (session_id edges excepted): the caller then
        % recomputes it from the documents. The store holds no logic about
        % what a row means; NDI-matlab computes the rows and is their only
        % writer. derivedClear drops a namespace; dropping and recomputing
        % gives the same rows, since they are computed from the documents.

        function derivedPut(obj, namespace, scope, key, value, schemaVersion, depIds)
            % derivedPut - store one derived row and the ids it was derived from.
            %
            %   db.derivedPut(NAMESPACE, SCOPE, KEY, VALUE, SCHEMAVERSION, DEPIDS)
            %   replaces the row (NAMESPACE, SCOPE, KEY) with the text VALUE
            %   and the char SCHEMAVERSION, recording the ids in DEPIDS (a
            %   cellstr) as the documents it was derived from, in one
            %   transaction. The caller computes VALUE from the documents; a
            %   later add or remove of any of DEPIDS, or of a document with an
            %   edge to one of them, drops the row.
            arguments
                obj
                namespace (1,:) char
                scope (1,:) char
                key (1,:) char
                value (1,:) char
                schemaVersion (1,:) char
                depIds
            end
            obj.ensureConnection();
            depIds = unique(reshape(cellstr(depIds), 1, []));
            depIds = depIds(~cellfun(@isempty, depIds));
            mksqlite(obj.dbid, 'BEGIN');
            try
                obj.derivedDeleteRow(namespace, scope, key);
                mksqlite(obj.dbid, ['INSERT INTO derived_rows(namespace, scope, key, value, schema_version) ' ...
                    'VALUES(?, ?, ?, ?, ?)'], namespace, scope, key, value, schemaVersion);
                rid = mksqlite(obj.dbid, 'SELECT last_insert_rowid() AS rid');
                if ~isempty(depIds)
                    mksqlite(obj.dbid, ['INSERT INTO derived_deps(rid, doc_id) ' ...
                        'SELECT ?, value FROM json_each(?)'], rid.rid, jsonencode(depIds));
                end
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
        end

        function value = derivedGet(obj, namespace, scope, key, schemaVersion)
            % derivedGet - a derived row's value, or [] when there is none.
            %
            %   VALUE = db.derivedGet(NAMESPACE, SCOPE, KEY, SCHEMAVERSION) is
            %   the stored text value, or [] when no such row is stored or it
            %   was stored with another schema version (the caller recomputes).
            arguments
                obj
                namespace (1,:) char
                scope (1,:) char
                key (1,:) char
                schemaVersion (1,:) char
            end
            value = [];
            obj.ensureConnection();
            r = mksqlite(obj.dbid, ['SELECT value, schema_version FROM derived_rows ' ...
                'WHERE namespace = ? AND scope = ? AND key = ?'], namespace, scope, key);
            if ~isempty(r) && strcmp(char(r(1).schema_version), schemaVersion) && ischar(r(1).value)
                value = r(1).value;
            end
        end

        function rows = derivedGetMany(obj, namespace, scope, keys, schemaVersion)
            % derivedGetMany - several derived rows of one scope in one read.
            %
            %   ROWS = db.derivedGetMany(NAMESPACE, SCOPE, KEYS, SCHEMAVERSION)
            %   is a struct array (key, value), one element per key of KEYS
            %   (a cellstr) that has a stored row of SCHEMAVERSION, in KEYS
            %   order. A key with no row, or a row of another version, is
            %   left out (the caller recomputes it).
            arguments
                obj
                namespace (1,:) char
                scope (1,:) char
                keys
                schemaVersion (1,:) char
            end
            obj.ensureConnection();
            keys = reshape(cellstr(keys), 1, []);
            rows = struct('key', {}, 'value', {});
            if isempty(keys)
                return;
            end
            r = mksqlite(obj.dbid, ['SELECT r.key AS key, r.value AS value FROM json_each(?) k ' ...
                'JOIN derived_rows r ON r.namespace = ? AND r.scope = ? AND r.key = k.value ' ...
                'AND r.schema_version = ? ORDER BY k.key'], jsonencode(keys), namespace, scope, schemaVersion);
            for i = 1:numel(r)
                if ischar(r(i).value)
                    rows(end+1) = struct('key', char(r(i).key), 'value', r(i).value); %#ok<AGROW>
                end
            end
        end

        function derivedPutMany(obj, namespace, scope, keys, values, schemaVersion, depIds)
            % derivedPutMany - derivedPut for several rows of one scope, in one transaction.
            %
            %   db.derivedPutMany(NAMESPACE, SCOPE, KEYS, VALUES, SCHEMAVERSION, DEPIDS):
            %   KEYS and VALUES cellstrs of one length, DEPIDS a cell of
            %   cellstrs (each row's recorded ids).
            arguments
                obj
                namespace (1,:) char
                scope (1,:) char
                keys
                values
                schemaVersion (1,:) char
                depIds
            end
            obj.ensureConnection();
            keys = reshape(cellstr(keys), 1, []);
            values = reshape(cellstr(values), 1, []);
            if numel(values) ~= numel(keys) || numel(depIds) ~= numel(keys)
                error('did2:sqlitedb:derivedPutMany', 'KEYS, VALUES and DEPIDS must have one entry per row.');
            end
            mksqlite(obj.dbid, 'BEGIN');
            try
                for i = 1:numel(keys)
                    obj.derivedDeleteRow(namespace, scope, keys{i});
                    mksqlite(obj.dbid, ['INSERT INTO derived_rows(namespace, scope, key, value, schema_version) ' ...
                        'VALUES(?, ?, ?, ?, ?)'], namespace, scope, keys{i}, values{i}, schemaVersion);
                    rid = mksqlite(obj.dbid, 'SELECT last_insert_rowid() AS rid');
                    d = unique(reshape(cellstr(depIds{i}), 1, []));
                    d = d(~cellfun(@isempty, d));
                    if ~isempty(d)
                        mksqlite(obj.dbid, ['INSERT INTO derived_deps(rid, doc_id) ' ...
                            'SELECT ?, value FROM json_each(?)'], rid.rid, jsonencode(d));
                    end
                end
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
        end

        function ids = derivedDeps(obj, namespace, scope, key)
            % derivedDeps - the ids a stored derived row records (sorted); {} when none
            obj.ensureConnection();
            r = mksqlite(obj.dbid, ['SELECT d.doc_id AS id FROM derived_deps d JOIN derived_rows r ' ...
                'ON r.rid = d.rid WHERE r.namespace = ? AND r.scope = ? AND r.key = ? ORDER BY d.doc_id'], ...
                namespace, scope, key);
            ids = {};
            if ~isempty(r); ids = {r.id}; end
        end

        function derivedClear(obj, namespace)
            % derivedClear - drop every derived row of NAMESPACE (all when '')
            arguments
                obj
                namespace (1,:) char = ''
            end
            obj.ensureConnection();
            mksqlite(obj.dbid, 'BEGIN');
            try
                if isempty(namespace)
                    mksqlite(obj.dbid, 'DELETE FROM derived_deps');
                    mksqlite(obj.dbid, 'DELETE FROM derived_rows');
                else
                    mksqlite(obj.dbid, ['DELETE FROM derived_deps WHERE rid IN ' ...
                        '(SELECT rid FROM derived_rows WHERE namespace = ?)'], namespace);
                    mksqlite(obj.dbid, 'DELETE FROM derived_rows WHERE namespace = ?', namespace);
                end
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
        end

        function n = derivedCount(obj, namespace)
            % derivedCount - the number of derived rows stored (of NAMESPACE, or all)
            arguments
                obj
                namespace (1,:) char = ''
            end
            obj.ensureConnection();
            if isempty(namespace)
                r = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM derived_rows');
            else
                r = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM derived_rows WHERE namespace = ?', namespace);
            end
            n = double(r.n);
        end

        function ids = searchIds(obj, q, opts)
            % searchIds - return the ids of documents matching a query
            % (retracted ones left out unless 'IncludeRetracted', as search).
            arguments
                obj
                q (1,1) did2.query
                opts.IncludeRetracted (1,1) logical = false
            end
            docs = obj.search(q, 'IncludeRetracted', opts.IncludeRetracted);
            ids = cell(1, numel(docs));
            for k = 1:numel(docs)
                ids{k} = did2.document.idOf(docs{k});
            end
        end

        % ---- VERSIONS ([documents are versioned], Jess Haley, 2026-12-18) ----
        %
        % See VERSIONS in the class help. Nothing below changes what an
        % earlier read returns: `documents` holds each id's current version,
        % and only these methods read the version store.

        function v = currentVersion(obj, idOrDoc)
            % currentVersion - the version number of the stored document
            % (1 when its body states none: every document written before
            % versions, and every migrated one).
            obj.ensureConnection();
            id = obj.coerceId(idOrDoc);
            [v, ~, row] = obj.currentRow(id);
            if isempty(row)
                error('did2:database:missingDocument', 'No document with id "%s".', id);
            end
        end

        function doc = update(obj, doc, opts)
            % update - write a new version of a stored document.
            %
            %   NEWDOC = db.update(DOC, 'BasedOn', N, 'Reason', TEXT) stores
            %   DOC (a did2.document with the id of a stored v2 document) as
            %   version N+1 of that id, and returns it as stored. Refused
            %   (nothing written) unless N is the current version
            %   (did2:database:staleVersion: optimistic concurrency), the
            %   reason is not empty (did2:database:noReason), the document is
            %   a v2 one (did2:database:v1NotVersioned) and its class is the
            %   stored one's (did2:database:classChanged). A retracted document
            %   may be written again: the new version is not retracted
            %   ([alternatives are ranked relations], Jess Haley, 2026-12-18).
            %   The stored body gets `version` N+1, `version_reason` TEXT and,
            %   with 'By', `version_by`; a `retracted` the caller gave is
            %   dropped (retract writes that). Version N, with the files it
            %   recorded, moves to the history (history, getAt). 'Validate'
            %   as add's.
            arguments
                obj
                doc (1,1) did2.document
                opts.BasedOn (1,1) double = NaN
                opts.Reason {mustBeTextScalar} = ''
                opts.By {mustBeTextScalar} = ''
                opts.Validate (1,1) logical = true
            end
            [s, id] = obj.checkedUpdateBody(doc, opts.BasedOn, opts.Reason, opts.By);
            obj.newVersion(id, s, opts);
            doc = obj.get(id);
        end

        function doc = retract(obj, idOrDoc, opts)
            % retract - withdraw a document, with a reason; it is not deleted.
            %
            %   DOC = db.retract(ID, 'BasedOn', N, 'Reason', TEXT) writes
            %   version N+1 of the stored v2 document ID: its current body
            %   with `retracted` true, `version_reason` TEXT and, with 'By',
            %   `version_by`. Every earlier version stays readable (history,
            %   getAt); erase is the separate, logged removal. The same
            %   refusals as update, and did2:database:retracted when it is
            %   already retracted. Searches leave it out by default.
            arguments
                obj
                idOrDoc
                opts.BasedOn (1,1) double = NaN
                opts.Reason {mustBeTextScalar} = ''
                opts.By {mustBeTextScalar} = ''
                opts.Validate (1,1) logical = true
            end
            [id, vCur, s] = obj.checkVersionedWrite(idOrDoc, opts.BasedOn, opts.Reason, 'A retraction', true);
            s = did2.database.sqlitedb.stampVersion(s, vCur + 1, opts.Reason, opts.By);
            s.retracted = true;
            obj.newVersion(id, s, opts);
            doc = obj.get(id);
        end

        function report = commitBatch(obj, adds, updates, retracts, opts)
            % commitBatch - adds, new versions and retractions in ONE
            % transaction: all of them, or nothing.
            %
            %   REPORT = db.commitBatch(ADDS, UPDATES, RETRACTS) writes, in
            %   one database transaction ([v2 writer design], Jess Haley,
            %   2026-12-18: every call "commits all or nothing"; did-schema
            %   docs/plans/did_v2_writer_spec.md section 7.3):
            %     ADDS      what add takes: a did2.document, a cell array of
            %               them, or {} for none;
            %     UPDATES   a struct array (or a cell array of structs), one
            %               per new version: `doc` (the did2.document, with
            %               the id of a stored v2 document), `BasedOn`,
            %               `Reason` and, optionally, `By`; [] or {} for none;
            %     RETRACTS  the same with `id` (an id or a did2.document) in
            %               place of `doc`; [] or {} for none.
            %   Each entry gets the refusals of the method that writes it
            %   alone: an add is refused when its id is already stored
            %   (did2:database:exists) or it fails validation; an update has
            %   update's refusals (noBasedOn, noReason, missingDocument,
            %   v1NotVersioned, staleVersion: the optimistic-concurrency check
            %   against the current version, classChanged); a retraction has
            %   retract's (the same, and retracted). An id given more than
            %   once in the batch is refused (did2:database:duplicateInBatch).
            %   Every entry is checked before anything is written, so one
            %   call lists every refusal it can see up front; a refusal that
            %   only the write itself can raise (a validation failure, a
            %   version moved by another writer since the check) rolls the
            %   whole transaction back. ANY refusal writes nothing.
            %
            %   Refusals are RETURNED, not thrown (a malformed argument is
            %   still an error, did2:database:badBatch). REPORT, denominators
            %   first:
            %     adds, updates, retracts   how many entries were given
            %     committed                 true only when the transaction
            %                               committed
            %     refusals                  struct array: `list` ('add',
            %                               'update' or 'retract'), `index`
            %                               (in that list), `id`, `code`
            %                               (the error identifier) and
            %                               `message`
            %     written                   struct array, one per document
            %                               written when committed: `id`,
            %                               `operation` ('add', 'update',
            %                               'retract'), `version`
            %     validated, v1_not_validated, not_validated_by_request
            %                               add's counters, over ADDS
            %   'Validate' as add's (it applies to every entry). add, update
            %   and retract are unchanged.
            %
            %   'Provenance' (a struct; [every write records its provenance],
            %   Jess Haley, 2026-12-21): what the commit log records for this
            %   write, any of `by`, `software`, `software_version`,
            %   `input_name`, `input_sha256`, `call`, `notes` (text). When the
            %   batch commits and writes at least one version, ONE `commits`
            %   row is written inside the same transaction (its `commit_id`, a
            %   did.ido id, and `committed_at`, now, are the database's), and
            %   one `commit_writes` row per version written; REPORT.commit_id
            %   names it ('' when nothing was written). Any other field is
            %   did2:database:badBatch.
            %
            %   Provenance.inputs ([files belong to the data they hold],
            %   [mapping tables travel with the dataset], Jess Haley,
            %   2026-12-27): every input file the write read, a struct array
            %   (or a cell array of structs, or a table) of any of `name`,
            %   `path` (text), `sha256` (64 hexadecimal digits, required)
            %   and `copy` (true or false; default false). The commit writes
            %   one `commit_inputs` row per input, in the order given, in
            %   the same transaction. For each input with `copy` true, the
            %   file at `path` is checked against `sha256` and kept in the
            %   input store (inputDir/<sha256>) before the transaction
            %   begins, and the copies made are deleted again if it rolls
            %   back: a missing file (did2:database:inputSourceMissing) or
            %   bytes that hash otherwise (did2:database:inputHashDiffers)
            %   is a refusal (list 'input', its position) and nothing is
            %   written. A copy already stored with those bytes is shared;
            %   one stored with other bytes is refused
            %   (did2:database:inputStoreDiffers). The one-file columns
            %   take the first input's name and SHA-256 when they are not
            %   given; given, they must be the first input's
            %   (did2:database:badBatch otherwise). A batch that writes no
            %   version keeps no copy and writes no input rows.
            %
            %   'StagedTerms' (a struct array or table: `label`, `definition`,
            %   optionally `ontology`, `node`; did-schema
            %   docs/plans/did_v2_writer_spec.md section 10, [v2 writer
            %   design], Jess Haley, 2026-12-18: "terms not in the registry
            %   may be staged (label + definition)"): the staged terms the
            %   batch's documents use. They go on the database's staged-term
            %   list (`staged_terms`; stagedTerms reads it) in the same
            %   transaction, with who staged them (Provenance.by), when, and
            %   the commit. A label already on the list keeps its row (the
            %   first staging); one staged again with a DIFFERENT definition
            %   is refused (did2:database:stagedTermDiffers, list 'staged'),
            %   since a staged term is written as {node: "", name: <label>}
            %   and two meanings under one label could not be told apart. A
            %   label staged again after it was resolved is open again.
            %   'ResolvedTerms' (a struct array or table: `label`, `node`):
            %   staged terms this batch resolves (the writer's
            %   resolveStagedTerms); each row is marked resolved, with the
            %   node, when and the commit. A label not on the list is refused
            %   (did2:database:noSuchStagedTerm, list 'resolved'). Either
            %   list malformed is did2:database:badBatch. A batch that writes
            %   no version but stages or resolves terms still writes the list
            %   rows (and no commit row).
            %
            %   'StagedBindings' (a struct array: `variable` {node, name},
            %   node '' for a staged variable; `kind` 'new', 'widening' or
            %   'staged variable'; `value_kind`; `class`, `units`,
            %   `ontologies`, `values` as lists; `field` for a fixed list no
            %   variable keys, a relation's name or an entity's type, keyed
            %   'field:<field>') goes on the staged-binding list
            %   (`staged_bindings`; stagedBindings reads it) in the same
            %   transaction ([a staged variable stages its binding] and
            %   [bindings can be staged], Jess Haley, 2026-12-21). One row
            %   per variable: staging it again merges the directions, units
            %   and ontologies (a widening only adds); another value kind is
            %   refused (did2:database:stagedBindingDiffers, list 'binding').
            %   A staged variable's binding follows its label: when
            %   'ResolvedTerms' resolves the label, the binding is keyed by
            %   the node from then on; and a staged value or source unit a
            %   binding lists by that label ({node: "", name: <label>})
            %   takes the node in `values` / `units`, so the list names
            %   registered terms once they are registered.
            %   An entry's optional `documents` (a cellstr of ids) names the
            %   documents the writer accepted only because of this staged
            %   binding: the binding's USERS. Each (binding, id) pair goes on
            %   `staged_binding_uses` in the same transaction (recorded at
            %   write time, never inferred later; a pair already there is
            %   kept once). Each id is a document this batch adds, updates
            %   or retracts, or one already stored; any other is refused
            %   (did2:database:noSuchBindingUser, list 'binding'). An entry
            %   for a binding already on the list with nothing new to stage
            %   records its users and changes nothing else (except that a
            %   resolved binding staged again is open again, as before).
            %   createRelease refuses while an open staged binding has a
            %   current, not retracted user (stagedBindingsInUse; [adding a
            %   value to a fixed list is a widening], Jess Haley,
            %   2026-12-21: "a release waits for it like any staged term").
            %
            %   'ResolvedBindings' (a struct array: `variable` {node, name},
            %   or `field` for a fixed list, as in StagedBindings): staged
            %   bindings this batch marks resolved, now that the binding
            %   registry admits them (the writer's resolveStagedBindings);
            %   each row gets `resolved_at` (now) and `resolved_commit_id`
            %   (this batch's commit; '' when it writes no version), the
            %   way 'ResolvedTerms' marks a term. A binding not on the list
            %   (after this batch's StagedBindings, and keyed by the node a
            %   ResolvedTerms entry of this batch gives its label) is
            %   refused (did2:database:noSuchStagedBinding, list
            %   'resolvedBinding'). Its users stay recorded; a resolved
            %   binding does not hold a release.
            %
            %   WHILE IT VALIDATES, commitBatch sets did2.schema.stagedScope to
            %   the open staged terms and bindings (the lists, and what the
            %   batch stages), so a staged term passes a node_form "curie"
            %   binding and a staged source unit passes UnitBindings; the
            %   scope is restored when it returns.
            arguments
                obj
                adds = {}
                updates = []
                retracts = []
                opts.Validate (1,1) logical = true
                opts.Provenance (1,1) struct = struct()
                opts.StagedTerms = []
                opts.ResolvedTerms = []
                opts.StagedBindings = []
                opts.ResolvedBindings = []
            end
            obj.ensureConnection();
            if isempty(adds)
                addList = {};
            else
                addList = obj.normaliseDocList(adds);
            end
            prov = did2.database.sqlitedb.provenanceRow(opts.Provenance);
            staged = did2.database.sqlitedb.termEntries(opts.StagedTerms, 'StagedTerms', ...
                {'label', 'definition'}, {'ontology', 'node'});
            resolved = did2.database.sqlitedb.termEntries(opts.ResolvedTerms, 'ResolvedTerms', ...
                {'label', 'node'}, {});
            bindings = did2.database.sqlitedb.bindingEntries(opts.StagedBindings);
            resolvedBindings = did2.database.sqlitedb.resolvedBindingEntries(opts.ResolvedBindings);
            prevScope = did2.schema.stagedScope('-set', obj.stagedScopeFor(staged, bindings));
            restoreScope = onCleanup(@() did2.schema.stagedScope('-set', prevScope)); %#ok<NASGU>
            ups = did2.database.sqlitedb.batchEntries(updates, 'doc', 'UPDATES');
            rets = did2.database.sqlitedb.batchEntries(retracts, 'id', 'RETRACTS');
            report = struct('adds', numel(addList), 'updates', numel(ups), ...
                'retracts', numel(rets), 'committed', false, ...
                'refusals', struct('list', {}, 'index', {}, 'id', {}, 'code', {}, 'message', {}), ...
                'written', struct('id', {}, 'operation', {}, 'version', {}), ...
                'validated', 0, 'v1_not_validated', 0, 'not_validated_by_request', 0, ...
                'commit_id', '');

            % 1. check every entry before anything is written
            seen = containers.Map('KeyType', 'char', 'ValueType', 'any');
            addIds = cell(1, numel(addList));
            for k = 1:numel(addList)
                try
                    addIds{k} = obj.requireId(addList{k}.toStruct());
                catch err
                    report.refusals(end+1) = did2.database.sqlitedb.batchRefusal('add', k, '', err);
                    continue;
                end
                report = did2.database.sqlitedb.noteBatchId(report, seen, 'add', k, addIds{k});
                if obj.has(addIds{k})
                    report.refusals(end+1) = did2.database.sqlitedb.batchRefusal('add', k, addIds{k}, MException( ...
                        'did2:database:exists', 'A document with id "%s" is already stored.', addIds{k}));
                end
            end
            vers = struct('id', {}, 'list', {}, 'index', {}, 'doc', {}, 'basedOn', {});
            for k = 1:numel(ups)
                u = ups{k};
                id = '';
                try
                    id = obj.coerceId(u.doc);
                    report = did2.database.sqlitedb.noteBatchId(report, seen, 'update', k, id);
                    s = obj.checkedUpdateBody(u.doc, u.BasedOn, u.Reason, u.By);
                    vers(end+1) = struct('id', id, 'list', 'update', 'index', k, ...
                        'doc', did2.document(s), 'basedOn', u.BasedOn); %#ok<AGROW>
                catch err
                    report.refusals(end+1) = did2.database.sqlitedb.batchRefusal('update', k, id, err);
                end
            end
            for k = 1:numel(rets)
                r = rets{k};
                id = '';
                try
                    id = obj.coerceId(r.id);
                    report = did2.database.sqlitedb.noteBatchId(report, seen, 'retract', k, id);
                    [~, vCur, s] = obj.checkVersionedWrite(id, r.BasedOn, r.Reason, 'A retraction', true);
                    s = did2.database.sqlitedb.stampVersion(s, vCur + 1, r.Reason, r.By);
                    s.retracted = true;
                    vers(end+1) = struct('id', id, 'list', 'retract', 'index', k, ...
                        'doc', did2.document(s), 'basedOn', r.BasedOn); %#ok<AGROW>
                catch err
                    report.refusals(end+1) = did2.database.sqlitedb.batchRefusal('retract', k, id, err);
                end
            end
            batchIds = [addIds, {vers.id}];
            report.refusals = [report.refusals, obj.stagedTermRefusals(staged, resolved), ...
                obj.stagedBindingRefusals(bindings), obj.bindingUserRefusals(bindings, batchIds), ...
                obj.resolvedBindingRefusals(resolvedBindings, bindings, resolved)];
            if ~isempty(report.refusals)
                return;
            end
            total = numel(addList) + numel(vers);
            if total == 0
                if ~isempty(staged) || ~isempty(resolved) || ~isempty(bindings) ...
                        || ~isempty(resolvedBindings)
                    % only the staged lists change: their own transaction
                    mksqlite(obj.dbid, 'BEGIN');
                    try
                        obj.writeStagedTerms(staged, resolved, prov.by, '');
                        obj.writeStagedBindings(bindings, prov.by, '');
                        obj.writeResolvedBindings(resolvedBindings, '');
                        mksqlite(obj.dbid, 'COMMIT');
                    catch err
                        try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                        report.refusals(end+1) = did2.database.sqlitedb.batchRefusal('batch', 0, '', err);
                        return;
                    end
                end
                report.committed = true;   % nothing to write; nothing refused
                return;
            end

            % 2. the files of every document, checked before any is copied
            addPlan = [];
            verPlans = cell(1, numel(vers));
            try
                addPlan = obj.ingestPlan(addList);
            catch err
                report.refusals(end+1) = did2.database.sqlitedb.batchRefusal('add', 0, '', err);
            end
            for k = 1:numel(vers)
                try
                    verPlans{k} = obj.ingestPlan({vers(k).doc});
                catch err
                    report.refusals(end+1) = did2.database.sqlitedb.batchRefusal(vers(k).list, vers(k).index, vers(k).id, err);
                end
            end
            if ~isempty(report.refusals)
                return;
            end
            allPlan = addPlan;
            for k = 1:numel(verPlans)
                allPlan = [allPlan, verPlans{k}]; %#ok<AGROW>
            end
            % the inputs to keep, checked against their SHA-256 and copied
            % into the input store ([mapping tables travel with the
            % dataset], Jess Haley, 2026-12-27); deleted again below if the
            % transaction rolls back
            [newlyKept, inputRefusals] = obj.keepInputs(prov.inputs);
            if ~isempty(inputRefusals)
                report.refusals = [report.refusals, inputRefusals];
                return;
            end
            try
                newlyCopied = obj.copyIngested(allPlan);
            catch err
                obj.deleteFiles(newlyKept);
                report.refusals(end+1) = did2.database.sqlitedb.batchRefusal('batch', 0, '', err);
                return;
            end

            % 3. one transaction
            where = {'add', 0, ''};
            counts = struct('validated', 0, 'v1_not_validated', 0, 'not_validated_by_request', 0);
            written = report.written;
            mksqlite(obj.dbid, 'BEGIN');
            try
                any_ = mksqlite(obj.dbid, 'SELECT EXISTS(SELECT 1 FROM derived_rows) AS e');
                obj.derivedAny = logical(any_.e);
                for k = 1:numel(addList)
                    where = {'add', k, addIds{k}};
                    how = obj.insertRows(addList{k}, opts.Validate);
                    counts.(how) = counts.(how) + 1;
                    written(end+1) = struct('id', addIds{k}, 'operation', 'add', ...
                        'version', did2.database.sqlitedb.versionOfStruct(addList{k}.toStruct())); %#ok<AGROW>
                end
                where = {'add', 0, ''};
                if ~isempty(addList)
                    obj.insertFileRows(addPlan);
                    obj.membershipOnAdd(addIds);
                    obj.presentClassMap = [];
                    obj.writesSinceCounts = obj.writesSinceCounts + numel(addList);
                end
                for k = 1:numel(vers)
                    where = {vers(k).list, vers(k).index, vers(k).id};
                    % optimistic concurrency, again inside the transaction:
                    % another writer may have moved the version since step 1
                    vNow = obj.currentRow(vers(k).id);
                    if vNow ~= vers(k).basedOn
                        error('did2:database:staleVersion', ...
                            ['The %s of "%s" is based on version %d, but the current version ' ...
                             'is %d: read the current version and write again.'], ...
                            vers(k).list, vers(k).id, vers(k).basedOn, vNow);
                    end
                    obj.versionRows(vers(k).id, vers(k).doc, verPlans{k}, opts.Validate);
                    written(end+1) = struct('id', vers(k).id, 'operation', vers(k).list, ...
                        'version', vers(k).basedOn + 1); %#ok<AGROW>
                end
                % the commit log, in the same transaction ([every write
                % records its provenance], Jess Haley, 2026-12-21)
                where = {'batch', 0, ''};
                commitId = obj.logCommit(prov, written);
                obj.writeStagedTerms(staged, resolved, prov.by, commitId);
                obj.writeStagedBindings(bindings, prov.by, commitId);
                obj.writeResolvedBindings(resolvedBindings, commitId);
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                obj.deleteFiles(newlyCopied);
                obj.deleteFiles(newlyKept);
                % the cached state the writes touched is re-read
                obj.presentClassMap = [];
                report.refusals(end+1) = did2.database.sqlitedb.batchRefusal(where{1}, where{2}, where{3}, err);
                return;
            end
            obj.deleteIngestedOriginals(allPlan);
            report.committed = true;
            report.written = written;
            report.commit_id = commitId;
            report.validated = counts.validated;
            report.v1_not_validated = counts.v1_not_validated;
            report.not_validated_by_request = counts.not_validated_by_request;
        end

        function rows = history(obj, idOrDoc)
            % history - every kept version of a document, oldest first.
            %
            %   ROWS = db.history(ID) is a struct array, one per version:
            %   `version`, `operation` ('add' for version 1, 'retract' for a
            %   retraction, else 'update'), `reason`, `by`, `retracted`,
            %   `written_at` (version 1: its creation timestamp; a later
            %   version: when it replaced the one before), `body_hash`,
            %   `current` (true for the stored current version) and
            %   `commit_id` (the commit log row that wrote it, '' when no
            %   logged commit did: see THE COMMIT LOG). Empty when
            %   the id has neither a current version nor a kept one (an
            %   erased id: see erasures).
            obj.ensureConnection();
            id = obj.coerceId(idOrDoc);
            vs = did2.database.sqlitedb.versionSQL('body');
            sel = [vs ' AS version, ' ...
                'COALESCE(json_extract(body, ''$.version_reason''), '''') AS reason, ' ...
                'COALESCE(json_extract(body, ''$.version_by''), '''') AS by_, ' ...
                'COALESCE(json_extract(body, ''$.retracted''), 0) AS retracted, ' ...
                'datestamp, body_hash'];
            old = mksqlite(obj.dbid, ['SELECT ' sel ', superseded_at FROM document_versions ' ...
                'WHERE id = ? ORDER BY version ASC'], id);
            cur = mksqlite(obj.dbid, ['SELECT ' sel ', '''' AS superseded_at FROM documents ' ...
                'WHERE id = ?'], id);
            % mksqlite gives an empty result no fields: join only what came back
            if isempty(old)
                old = cur([]);
            end
            if isempty(cur)
                all_ = reshape(old, [], 1);
            elseif isempty(old)
                all_ = reshape(cur, [], 1);
            else
                all_ = [reshape(old, [], 1); reshape(cur, [], 1)];
            end
            rows = struct('version', {}, 'operation', {}, 'reason', {}, 'by', {}, ...
                'retracted', {}, 'written_at', {}, 'body_hash', {}, 'current', {}, ...
                'commit_id', {});
            logged = mksqlite(obj.dbid, ...
                'SELECT version, commit_id FROM commit_writes WHERE id = ?', id);
            loggedV = arrayfun(@(r) double(r.version), logged);
            for k = 1:numel(all_)
                r = all_(k);
                v = double(r.version);
                op = 'update';
                if v == 1
                    op = 'add';
                elseif logical(double(r.retracted))
                    op = 'retract';
                end
                if k == 1 || v == 1
                    at = char(r.datestamp);
                else
                    at = char(all_(k - 1).superseded_at);
                end
                cid = '';
                hit = find(loggedV == v, 1);
                if ~isempty(hit)
                    cid = char(logged(hit).commit_id);
                end
                rows(end+1) = struct('version', v, 'operation', op, ...
                    'reason', char(r.reason), 'by', char(r.by_), ...
                    'retracted', logical(double(r.retracted)), 'written_at', at, ...
                    'body_hash', char(r.body_hash), 'current', k > numel(old), ...
                    'commit_id', cid); %#ok<AGROW>
            end
        end

        function doc = getAt(obj, idOrDoc, version)
            % getAt - a document as it was at VERSION.
            %
            %   DOC = db.getAt(ID, V): the current version when V is it, else
            %   the kept copy. did2:database:noSuchVersion when the id has no
            %   version V here.
            arguments
                obj
                idOrDoc
                version (1,1) double {mustBeInteger, mustBePositive}
            end
            obj.ensureConnection();
            id = obj.coerceId(idOrDoc);
            [v, ~, row] = obj.currentRow(id);
            if ~isempty(row) && v == version
                doc = obj.get(id);
                return;
            end
            r = mksqlite(obj.dbid, ...
                'SELECT body FROM document_versions WHERE id = ? AND version = ?', id, version);
            if isempty(r)
                error('did2:database:noSuchVersion', 'Document "%s" has no version %d here.', id, version);
            end
            doc = did2.document.fromJSON(char(r(1).body), 'SchemaCache', obj.resolveSchemaCache());
        end

        function report = stagedTermsInUse(obj)
            % stagedTermsInUse - the staged terms the current documents hold.
            %
            %   REPORT = db.stagedTermsInUse() reads every current, not
            %   retracted v2 document for a STAGED term: an object with a text
            %   `node` that is empty and a text `name` that is not, the shape
            %   a staged term is written in ({node: "", name: <label>};
            %   did-schema docs/plans/did_v2_writer_spec.md section 10, and
            %   did2.build.term('', name)), or an object whose ONLY key is a
            %   text `name` that is not empty: the same term as did2.build
            %   stores it, since it drops empty leaves and so writes
            %   {node: "", name: <label>} as {name: <label>}
            %   (VH-Lab/DID-matlab#723). A release refuses while any is
            %   held ([v2 writer design], Jess Haley, 2026-12-18: "a release
            %   refuses staged terms"; createRelease).
            %
            %   REPORT, denominators first:
            %     documents        how many documents are stored
            %     scanned          how many were read (current, not
            %                      retracted, not did_v1)
            %     retracted        how many were not read: retracted
            %     v1_not_scanned   how many were not read: carried did_v1
            %                      documents (their fields are v1 fields,
            %                      not v2 terms)
            %     uses             struct array, one per staged term held:
            %                      `id`, `path` (the JSON path in the body),
            %                      `name`, `registry` (what the term registry
            %                      holds under that name: 'staged' when it
            %                      registers it with no node, 'registered as
            %                      <node>' when it registers it with one,
            %                      'not registered', or 'no term registry'
            %                      when the loaded schema has none)
            %     terms            struct array, one per distinct name:
            %                      `name`, `registry`, `documents` (how many
            %                      documents hold it), `ids`
            %   One query; no body is decoded.
            obj.ensureConnection();
            v1 = '''did_v1''';
            notV1 = ['COALESCE(json_extract(d.body, ''$.document_class.schema_version''), '''') <> ' v1];
            notRetracted = 'd.id NOT IN (SELECT id FROM retracted_ids)';
            n = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM documents');
            nr = mksqlite(obj.dbid, ['SELECT COUNT(*) AS n FROM documents d WHERE NOT (' ...
                notRetracted ')']);
            nv1 = mksqlite(obj.dbid, ['SELECT COUNT(*) AS n FROM documents d WHERE ' ...
                notRetracted ' AND NOT (' notV1 ')']);
            ns = mksqlite(obj.dbid, ['SELECT COUNT(*) AS n FROM documents d WHERE ' ...
                notRetracted ' AND ' notV1]);
            rows = mksqlite(obj.dbid, ['SELECT d.id AS id, t.fullkey AS path, ' ...
                'json_extract(t.value, ''$.name'') AS name ' ...
                'FROM documents d, json_tree(d.body) t ' ...
                'WHERE ' notRetracted ' AND ' notV1 ' AND t.type = ''object'' ' ...
                'AND ((json_type(t.value, ''$.node'') = ''text'' ' ...
                'AND TRIM(json_extract(t.value, ''$.node'')) = '''') ' ...
                'OR (SELECT COUNT(*) FROM json_each(t.value)) = 1) ' ...
                'AND json_type(t.value, ''$.name'') = ''text'' ' ...
                'AND TRIM(json_extract(t.value, ''$.name'')) <> '''' ' ...
                'ORDER BY d.rowid, t.id']);
            ix = did2.schema.termIndex(obj.resolveSchemaCache().termRegistry);
            uses = struct('id', {}, 'path', {}, 'name', {}, 'registry', {});
            for k = 1:numel(rows)
                name = char(rows(k).name);
                uses(end+1) = struct('id', char(rows(k).id), 'path', char(rows(k).path), ...
                    'name', name, 'registry', did2.database.sqlitedb.stagedRegistryNote(ix, name)); %#ok<AGROW>
            end
            terms = struct('name', {}, 'registry', {}, 'documents', {}, 'ids', {});
            allNames = {uses.name};
            names = unique(allNames, 'stable');
            for k = 1:numel(names)
                here = strcmp(allNames, names{k});
                ids = unique({uses(here).id}, 'stable');
                terms(end+1) = struct('name', names{k}, ...
                    'registry', uses(find(here, 1)).registry, ...
                    'documents', numel(ids), 'ids', {ids}); %#ok<AGROW>
            end
            report = struct('documents', double(n(1).n), 'scanned', double(ns(1).n), ...
                'retracted', double(nr(1).n), 'v1_not_scanned', double(nv1(1).n), ...
                'uses', uses, 'terms', terms);
        end

        function report = stagedTerms(obj)
            % stagedTerms - the database's staged-term list (did-schema
            % docs/plans/did_v2_writer_spec.md section 10: "The database
            % keeps a list of the staged terms in use: label, definition,
            % optional ontology and node, the field paths that use it, who
            % staged it and when. This list is database state, not a v2
            % document").
            %
            %   REPORT = db.stagedTerms() reads the list commitBatch's
            %   'StagedTerms' and 'ResolvedTerms' write. Denominators first:
            %     listed    how many labels are on the list
            %     open      how many are not resolved
            %     resolved  how many are resolved
            %     terms     struct array, one per label, in the order staged:
            %               `label`, `definition`, `ontology`, `node` (the
            %               candidate CURIE the stager gave; '' when none),
            %               `staged_by`, `staged_at`, `commit_id` (the commit
            %               that first staged it; '' when none), and
            %               `resolved_node`, `resolved_at`,
            %               `resolved_commit_id` ('' while open)
            %   The field paths that use a term, and how many current
            %   documents do, are read from the documents themselves
            %   (stagedTermsInUse), not kept here, so they cannot go stale.
            obj.ensureConnection();
            r = mksqlite(obj.dbid, ['SELECT label, definition, ontology, node, staged_by, ' ...
                'staged_at, commit_id, resolved_node, resolved_at, resolved_commit_id ' ...
                'FROM staged_terms ORDER BY rowid ASC']);
            terms = did2.database.sqlitedb.emptyStagedRows();
            for k = 1:numel(r)
                txt = @(x) char(did2.database.sqlitedb.fieldOr(r(k), x, ''));
                terms(end+1) = struct('label', txt('label'), 'definition', txt('definition'), ...
                    'ontology', txt('ontology'), 'node', txt('node'), 'staged_by', txt('staged_by'), ...
                    'staged_at', txt('staged_at'), 'commit_id', txt('commit_id'), ...
                    'resolved_node', txt('resolved_node'), 'resolved_at', txt('resolved_at'), ...
                    'resolved_commit_id', txt('resolved_commit_id')); %#ok<AGROW>
            end
            nResolved = sum(~cellfun(@isempty, {terms.resolved_node}));
            report = struct('listed', numel(terms), 'open', numel(terms) - nResolved, ...
                'resolved', nResolved, 'terms', terms);
        end

        function report = stagedBindings(obj)
            % stagedBindings - the database's staged-binding list ([a staged
            % variable stages its binding], [bindings can be staged], Jess
            % Haley, 2026-12-21), written by commitBatch's 'StagedBindings'.
            %
            %   REPORT, denominators first: `listed`, `open`, `resolved`,
            %   and `bindings`, one per variable in the order staged:
            %   `variable` ({node, name}; node '' while the variable is a
            %   staged term), `kind` ('new', 'widening', 'staged variable'),
            %   `value_kind`, `class`, `ontologies` (cellstr), `units` (a
            %   cell array of {node, name}), `staged_by`, `staged_at`,
            %   `commit_id`, `resolved_at`, `resolved_commit_id` ('' while
            %   open), `field` (a fixed list's field, 'relation' or
            %   'entity_type', for a binding no variable keys; '' otherwise)
            %   and `values` (values it adds to a fixed list, {node, name}:
            %   [adding a value to a fixed list is a widening], Jess Haley,
            %   2026-12-21).
            obj.ensureConnection();
            r = mksqlite(obj.dbid, ['SELECT variable_node, variable_name, kind, value_kind, ' ...
                'class_json, units_json, ontologies_json, staged_by, staged_at, commit_id, ' ...
                'resolved_at, resolved_commit_id, field, values_json FROM staged_bindings ' ...
                'ORDER BY rowid ASC']);
            b = did2.database.sqlitedb.emptyBindingRows();
            for k = 1:numel(r)
                b(end+1) = did2.database.sqlitedb.decodeBindingRow(r(k)); %#ok<AGROW>
            end
            nResolved = sum(~cellfun(@isempty, {b.resolved_at}));
            report = struct('listed', numel(b), 'open', numel(b) - nResolved, ...
                'resolved', nResolved, 'bindings', b);
        end

        function report = stagedBindingsInUse(obj)
            % stagedBindingsInUse - the open staged bindings current documents use.
            %
            %   REPORT = db.stagedBindingsInUse() reads the users commitBatch
            %   recorded for each staged binding (StagedBindings
            %   `documents`: the documents the writer accepted only because
            %   of it, recorded at write time) and keeps those of OPEN
            %   bindings (not resolved) that are current and not retracted.
            %   A release refuses while any is held ([adding a value to a
            %   fixed list is a widening], Jess Haley, 2026-12-21: "a release
            %   waits for it like any staged term"; createRelease). An open
            %   binding with no such user does not hold a release (as [an
            %   unused staged term is not submitted]).
            %
            %   REPORT, denominators first:
            %     listed     how many bindings the staged-binding list holds
            %     open       how many are not resolved
            %     users      how many (binding, document) pairs are recorded
            %                for open bindings
            %     not_stored how many of those name a document no longer
            %                stored (removed or erased): not counted
            %     retracted  how many name a retracted document: not counted
            %     bindings   struct array, one per open binding with at
            %                least one current, not retracted user, in the
            %                order staged: `key`, `variable` ({node, name}),
            %                `field`, `kind`, `documents` (how many), `ids`
            %   Builder's choice: a user is a document, not a version; a
            %   document written again stays a user of the binding it was
            %   recorded with until the binding is resolved.
            obj.ensureConnection();
            nb = mksqlite(obj.dbid, ['SELECT COUNT(*) AS n, ' ...
                'COALESCE(SUM(CASE WHEN resolved_at IS NULL OR resolved_at = '''' THEN 1 ELSE 0 END), 0) AS o ' ...
                'FROM staged_bindings']);
            openB = 'b.resolved_at IS NULL OR b.resolved_at = ''''';
            from = ['FROM staged_binding_uses u JOIN staged_bindings b ' ...
                'ON b.variable_key = u.variable_key WHERE (' openB ')'];
            nu = mksqlite(obj.dbid, ['SELECT COUNT(*) AS n ' from]);
            ng = mksqlite(obj.dbid, ['SELECT COUNT(*) AS n ' from ...
                ' AND u.id NOT IN (SELECT id FROM documents)']);
            nr = mksqlite(obj.dbid, ['SELECT COUNT(*) AS n ' from ...
                ' AND u.id IN (SELECT id FROM documents) AND u.id IN (SELECT id FROM retracted_ids)']);
            rows = mksqlite(obj.dbid, ['SELECT u.variable_key AS variable_key, u.id AS id, ' ...
                'b.variable_node AS variable_node, b.variable_name AS variable_name, ' ...
                'b.field AS field, b.kind AS kind ' from ...
                ' AND u.id IN (SELECT id FROM documents) ' ...
                'AND u.id NOT IN (SELECT id FROM retracted_ids) ORDER BY b.rowid, u.rowid']);
            b = struct('key', {}, 'variable', {}, 'field', {}, 'kind', {}, 'documents', {}, 'ids', {});
            for k = 1:numel(rows)
                txt = @(x) char(did2.database.sqlitedb.fieldOr(rows(k), x, ''));
                key = txt('variable_key');
                at = find(strcmp({b.key}, key), 1);
                if isempty(at)
                    b(end+1) = struct('key', key, 'variable', struct('node', txt('variable_node'), ...
                        'name', txt('variable_name')), 'field', txt('field'), 'kind', txt('kind'), ...
                        'documents', 0, 'ids', {{}}); %#ok<AGROW>
                    at = numel(b);
                end
                b(at).ids{end+1} = txt('id');
                b(at).documents = numel(b(at).ids);
            end
            report = struct('listed', double(nb(1).n), 'open', double(nb(1).o), ...
                'users', double(nu(1).n), 'not_stored', double(ng(1).n), ...
                'retracted', double(nr(1).n), 'bindings', b);
        end

        function report = createRelease(obj, name, opts)
            % createRelease - freeze the current documents as a named release.
            %
            %   REPORT = db.createRelease(NAME) records, under NAME, the list
            %   of (id, current version) of every stored document, retracted
            %   ones included (their current version is the retraction).
            %   'Note' is free text kept with it. A release is never changed;
            %   a name already used is refused (did2:database:releaseExists).
            %   A release is refused while any current, not retracted v2
            %   document holds a staged term (did2:database:stagedTerms; the
            %   message names every term and the documents holding it;
            %   stagedTermsInUse returns the same as data): [v2 writer
            %   design], Jess Haley, 2026-12-18, "a release refuses staged
            %   terms". It is also refused while an open staged binding has
            %   a current, not retracted user (did2:database:stagedBindings;
            %   the message names every binding and how many documents use
            %   it; stagedBindingsInUse returns the same as data): [adding a
            %   value to a fixed list is a widening], Jess Haley,
            %   2026-12-21, "a release waits for it like any staged term".
            %   Nothing is recorded then.
            %   REPORT: `release`, `documents` (the denominator), `created_at`.
            arguments
                obj
                name {mustBeTextScalar, mustBeNonzeroLengthText}
                opts.Note {mustBeTextScalar} = ''
            end
            obj.ensureConnection();
            name = char(name);
            if ~isempty(mksqlite(obj.dbid, 'SELECT 1 AS hit FROM releases WHERE name = ?', name))
                error('did2:database:releaseExists', 'A release named "%s" already exists.', name);
            end
            at = did2.database.sqlitedb.utcNow();
            mksqlite(obj.dbid, 'BEGIN');
            try
                % a release refuses staged terms ([v2 writer design], Jess
                % Haley, 2026-12-18), read inside the transaction
                st = obj.stagedTermsInUse();
                if ~isempty(st.uses)
                    error('did2:database:stagedTerms', ...
                        ['Release "%s" is refused: %d current document(s) hold %d staged ' ...
                         'term(s) (a term with a name and no node). Register each term and ' ...
                         'write the documents again, then make the release. %s'], name, ...
                        numel(unique({st.uses.id})), numel(st.terms), ...
                        did2.database.sqlitedb.stagedTermsMessage(st));
                end
                % and waits for staged bindings in use ([adding a value to a
                % fixed list is a widening], Jess Haley, 2026-12-21)
                sb = obj.stagedBindingsInUse();
                if ~isempty(sb.bindings)
                    error('did2:database:stagedBindings', ...
                        ['Release "%s" is refused: %d open staged binding(s) are used by %d ' ...
                         'current document(s). Register each binding (and resolve it), then ' ...
                         'make the release. %s'], name, numel(sb.bindings), ...
                        numel(unique([sb.bindings.ids])), ...
                        did2.database.sqlitedb.stagedBindingsMessage(sb));
                end
                n = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM documents');
                n = double(n(1).n);
                mksqlite(obj.dbid, ...
                    'INSERT INTO releases(name, created_at, note, documents) VALUES(?, ?, ?, ?)', ...
                    name, at, char(opts.Note), n);
                mksqlite(obj.dbid, ['INSERT INTO release_members(release, id, version) ' ...
                    'SELECT ?, id, ' did2.database.sqlitedb.versionSQL('body') ...
                    ' FROM documents ORDER BY rowid'], name);
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
            report = struct('release', name, 'documents', n, 'created_at', at);
        end

        function rows = releases(obj)
            % releases - every release: `name`, `created_at`, `note`,
            % `documents` (how many it lists), oldest first.
            obj.ensureConnection();
            r = mksqlite(obj.dbid, ...
                'SELECT name, created_at, note, documents FROM releases ORDER BY rowid ASC');
            rows = struct('name', {}, 'created_at', {}, 'note', {}, 'documents', {});
            for k = 1:numel(r)
                rows(end+1) = struct('name', char(r(k).name), 'created_at', char(r(k).created_at), ...
                    'note', char(r(k).note), 'documents', double(r(k).documents)); %#ok<AGROW>
            end
        end

        function [ids, versions] = releaseMembers(obj, release)
            % releaseMembers - the (id, version) list a release froze
            % (cellstr, double), in the order the documents were stored.
            obj.ensureConnection();
            obj.requireRelease(release);
            r = mksqlite(obj.dbid, ['SELECT id, version FROM release_members ' ...
                'WHERE release = ? ORDER BY rowid ASC'], char(release));
            ids = obj.rowsToCellstr(r, 'id');
            versions = zeros(1, numel(r));
            for k = 1:numel(r)
                versions(k) = double(r(k).version);
            end
        end

        function doc = getAsOf(obj, release, idOrDoc)
            % getAsOf - a document as the release RELEASE lists it
            % (did2:database:notInRelease when it lists no such id).
            obj.ensureConnection();
            obj.requireRelease(release);
            id = obj.coerceId(idOrDoc);
            r = mksqlite(obj.dbid, ...
                'SELECT version FROM release_members WHERE release = ? AND id = ?', char(release), id);
            if isempty(r)
                error('did2:database:notInRelease', 'Release "%s" lists no document "%s".', ...
                    char(release), id);
            end
            doc = obj.getAt(id, double(r(1).version));
        end

        function docs = searchAsOf(obj, release, q)
            % searchAsOf - the documents of release RELEASE that match Q, as
            % the release lists them (in-memory: did2.query/matches over the
            % release's documents). A depends_on whose target is a query is
            % refused (did2:database:nestedAsOf): it would be answered from
            % the current documents, not the release's.
            arguments
                obj
                release
                q (1,1) did2.query
            end
            if q.hasNested()
                error('did2:database:nestedAsOf', ...
                    'searchAsOf does not take a depends_on whose target is a query.');
            end
            [ids, versions] = obj.releaseMembers(release);
            docs = {};
            for k = 1:numel(ids)
                d = obj.getAt(ids{k}, versions(k));
                if q.matches(d)
                    docs{end+1} = d; %#ok<AGROW>
                end
            end
        end

        function report = changesSince(obj, release)
            % changesSince - what changed since the release RELEASE (report only).
            %
            %   REPORT, denominators first: `release`, `in_release` (how many
            %   documents it lists), `now` (how many are stored); then
            %   `added` (ids stored now that it does not list), `changed`
            %   (struct array: `id`, `from` (the version it lists), `to` (the
            %   current one), `retracted`, `reason` (the current version's)),
            %   `gone` (ids it lists that are not stored now: removed or
            %   erased).
            obj.ensureConnection();
            obj.requireRelease(release);
            rel = char(release);
            vs = did2.database.sqlitedb.versionSQL('d.body');
            n = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM release_members WHERE release = ?', rel);
            m = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM documents');
            a = mksqlite(obj.dbid, ['SELECT d.id AS id FROM documents d WHERE NOT EXISTS ' ...
                '(SELECT 1 FROM release_members r WHERE r.release = ? AND r.id = d.id) ' ...
                'ORDER BY d.rowid'], rel);
            c = mksqlite(obj.dbid, ['SELECT d.id AS id, r.version AS from_v, ' vs ' AS to_v, ' ...
                'COALESCE(json_extract(d.body, ''$.retracted''), 0) AS retracted, ' ...
                'COALESCE(json_extract(d.body, ''$.version_reason''), '''') AS reason ' ...
                'FROM documents d JOIN release_members r ON r.id = d.id AND r.release = ? ' ...
                'WHERE ' vs ' <> r.version ORDER BY d.rowid'], rel);
            g = mksqlite(obj.dbid, ['SELECT r.id AS id FROM release_members r WHERE r.release = ? ' ...
                'AND NOT EXISTS (SELECT 1 FROM documents d WHERE d.id = r.id) ORDER BY r.rowid'], rel);
            changed = struct('id', {}, 'from', {}, 'to', {}, 'retracted', {}, 'reason', {});
            for k = 1:numel(c)
                changed(end+1) = struct('id', char(c(k).id), 'from', double(c(k).from_v), ...
                    'to', double(c(k).to_v), 'retracted', logical(double(c(k).retracted)), ...
                    'reason', char(c(k).reason)); %#ok<AGROW>
            end
            report = struct('release', rel, 'in_release', double(n(1).n), 'now', double(m(1).n), ...
                'added', {obj.rowsToCellstr(a, 'id')}, 'changed', changed, ...
                'gone', {obj.rowsToCellstr(g, 'id')});
        end

        function report = erase(obj, idOrDoc, opts)
            % erase - remove a document for good: its current version, every
            % kept version, its entries in every release, and the bytes no
            % other document records; LOGGED (erasures).
            %
            %   REPORT = db.erase(ID, 'Reason', TEXT, 'By', WHO). This is the
            %   separate operation for legal removal ([documents are
            %   versioned] (v)); a correction is update, a withdrawal is
            %   retract. REPORT: `id`, `versions` (how many were purged,
            %   current included), `releases` (how many releases listed it).
            %   One transaction. did2:database:missingDocument when the id has
            %   no version here; did2:database:noReason without a reason.
            arguments
                obj
                idOrDoc
                opts.Reason {mustBeTextScalar} = ''
                opts.By {mustBeTextScalar} = ''
            end
            obj.ensureConnection();
            id = obj.coerceId(idOrDoc);
            if isempty(strtrim(char(opts.Reason)))
                error('did2:database:noReason', 'Erasing "%s" needs a reason.', id);
            end
            nOld = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM document_versions WHERE id = ?', id);
            nOld = double(nOld(1).n);
            isCur = ~isempty(mksqlite(obj.dbid, 'SELECT 1 AS hit FROM documents WHERE id = ?', id));
            if ~isCur && nOld == 0
                error('did2:database:missingDocument', 'No document with id "%s".', id);
            end
            nRel = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM release_members WHERE id = ?', id);
            nRel = double(nRel(1).n);
            stored = mksqlite(obj.dbid, ['SELECT DISTINCT uid FROM files WHERE ingested = 1 AND doc_id = ? ' ...
                'UNION SELECT DISTINCT uid FROM version_files WHERE ingested = 1 AND doc_id = ?'], id, id);
            mksqlite(obj.dbid, 'BEGIN');
            try
                if isCur
                    obj.removeRows({id});
                end
                mksqlite(obj.dbid, 'DELETE FROM document_versions WHERE id = ?', id);
                mksqlite(obj.dbid, 'DELETE FROM version_files WHERE doc_id = ?', id);
                mksqlite(obj.dbid, 'DELETE FROM release_members WHERE id = ?', id);
                % erasure purges history: the commit log keeps its commit
                % rows, but no longer lists the erased id's versions
                mksqlite(obj.dbid, 'DELETE FROM commit_writes WHERE id = ?', id);
                mksqlite(obj.dbid, ['INSERT INTO erasures(id, erased_at, reason, erased_by, ' ...
                    'versions, releases) VALUES(?, ?, ?, ?, ?, ?)'], id, ...
                    did2.database.sqlitedb.utcNow(), char(opts.Reason), char(opts.By), ...
                    nOld + double(isCur), nRel);
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
            obj.presentClassMap = [];
            obj.writesSinceCounts = obj.writesSinceCounts + double(isCur);
            obj.deleteUnrecordedBytes(stored);
            report = struct('id', id, 'versions', nOld + double(isCur), 'releases', nRel);
        end

        function rows = erasures(obj)
            % erasures - the erasure log: `id`, `erased_at`, `reason`, `by`,
            % `versions`, `releases`, oldest first.
            obj.ensureConnection();
            r = mksqlite(obj.dbid, ['SELECT id, erased_at, reason, erased_by, versions, releases ' ...
                'FROM erasures ORDER BY rowid ASC']);
            rows = struct('id', {}, 'erased_at', {}, 'reason', {}, 'by', {}, 'versions', {}, 'releases', {});
            for k = 1:numel(r)
                rows(end+1) = struct('id', char(r(k).id), 'erased_at', char(r(k).erased_at), ...
                    'reason', char(r(k).reason), 'by', char(r(k).erased_by), ...
                    'versions', double(r(k).versions), 'releases', double(r(k).releases)); %#ok<AGROW>
            end
        end

        function rows = commits(obj)
            % commits - the commit log ([every write records its
            % provenance], Jess Haley, 2026-12-21), oldest first: one row
            % per commitBatch that wrote, with `commit_id`, `committed_at`,
            % `by`, `software`, `software_version`, `input_name`,
            % `input_sha256`, `call`, `notes`, `versions` (how many versions
            % it wrote), `written` (struct array: `id`, `version`,
            % `operation`; an erased id's rows are gone, so `written` can be
            % shorter than `versions`) and `inputs` (struct array: `name`,
            % `sha256`, `path`, `copy`, true when the database keeps a copy
            % (inputPath), in the order the write gave them; a commit
            % written before the input list existed lists its one-file
            % columns as one input, path '' and copy false; none when it
            % names no input).
            obj.ensureConnection();
            r = mksqlite(obj.dbid, ['SELECT commit_id, committed_at, by_, software, ' ...
                'software_version, input_name, input_sha256, call, notes, versions ' ...
                'FROM commits ORDER BY rowid ASC']);
            rows = did2.database.sqlitedb.emptyCommitRows();
            for k = 1:numel(r)
                rows(end+1) = obj.commitRowOf(r(k)); %#ok<AGROW>
            end
        end

        function row = commitOf(obj, idOrDoc, version)
            % commitOf - the commit log row that wrote VERSION of a document
            % (default: its current version). ROW is one row as commits
            % returns it, or an empty struct array when no logged commit
            % wrote that version (a migrated document, or one written by
            % add, update or retract directly): "not logged", never a guess.
            obj.ensureConnection();
            id = obj.coerceId(idOrDoc);
            if nargin < 3 || isempty(version)
                version = obj.currentVersion(id);
            end
            row = did2.database.sqlitedb.emptyCommitRows();
            w = mksqlite(obj.dbid, ...
                'SELECT commit_id FROM commit_writes WHERE id = ? AND version = ?', id, version);
            if isempty(w)
                return;
            end
            r = mksqlite(obj.dbid, ['SELECT commit_id, committed_at, by_, software, ' ...
                'software_version, input_name, input_sha256, call, notes, versions ' ...
                'FROM commits WHERE commit_id = ?'], char(w(1).commit_id));
            if ~isempty(r)
                row = obj.commitRowOf(r(1));
            end
        end

        function path = inputPath(obj, sha256)
            % inputPath - the kept copy of a commit's input file, by its
            % SHA-256 ([mapping tables travel with the dataset], Jess Haley,
            % 2026-12-27: "the database keeps a copy of each, stored by its
            % SHA-256 beside the commit log").
            %
            %   PATH = db.inputPath(SHA256) is the file in inputDir holding
            %   the bytes of an input a commit kept (Provenance.inputs with
            %   `copy` true). SHA256 is 64 hexadecimal digits, in any case.
            %   An error, never an empty path: did2:database:badInput for a
            %   SHA256 that is not one; did2:database:noSuchInput when no
            %   commit kept a copy with that hash; did2:database:inputNotHere
            %   when one did but the file is not in the input store.
            obj.ensureConnection();
            sha = did2.database.sqlitedb.checkedSha256(sha256, 'inputPath''s SHA256', ...
                'did2:database:badInput');
            hit = mksqlite(obj.dbid, ...
                'SELECT 1 AS hit FROM commit_inputs WHERE sha256 = ? AND kept = 1 LIMIT 1', sha);
            if isempty(hit)
                error('did2:database:noSuchInput', ...
                    'No commit kept a copy of an input file with SHA-256 %s.', sha);
            end
            path = fullfile(obj.inputDir, sha);
            if ~isfile(path)
                error('did2:database:inputNotHere', ...
                    ['A commit kept a copy of the input file with SHA-256 %s, but there is no ' ...
                     'file %s.'], sha, path);
            end
        end

        function report = releaseProvenance(obj, release)
            % releaseProvenance - the commit log entries of the versions a
            % release holds ([every write records its provenance], Jess
            % Haley, 2026-12-21: "a release exports the log entries of the
            % versions it holds (for example as a PROV summary)").
            %
            %   REPORT, denominators first:
            %     release     the release's name
            %     versions    how many (id, version) pairs it lists
            %     logged      how many of them a logged commit wrote
            %     not_logged  how many no logged commit wrote (migrated, or
            %                 written by add/update/retract directly)
            %     commits     the commit rows (as commits returns them) that
            %                 wrote at least one listed version, each
            %                 `written` narrowed to the listed versions
            %     prov        a W3C PROV-JSON summary: `entity` (one per
            %                 listed logged version, "<id>@<version>"),
            %                 `activity` (one per commit), `agent` (one per
            %                 `by` and per software at its version),
            %                 `wasGeneratedBy`, `wasAssociatedWith`, `used`
            %                 (one per input file of each commit, its entity
            %                 by name, SHA-256, original path and `kept`,
            %                 true when inputPath reads a copy; [files belong
            %                 to the data they hold], Jess Haley, 2026-12-27)
            obj.ensureConnection();
            obj.requireRelease(release);
            release = char(release);
            ids = obj.releaseMembers(release);
            w = mksqlite(obj.dbid, ['SELECT cw.id, cw.version, cw.commit_id, cw.operation ' ...
                'FROM commit_writes cw JOIN release_members rm ' ...
                'ON rm.id = cw.id AND rm.version = cw.version ' ...
                'WHERE rm.release = ? ORDER BY cw.rowid ASC'], release);
            report = struct('release', release, 'versions', numel(ids), ...
                'logged', numel(w), 'not_logged', numel(ids) - numel(w), ...
                'commits', did2.database.sqlitedb.emptyCommitRows(), 'prov', struct());
            cids = {};
            if ~isempty(w)
                cids = unique(arrayfun(@(x) char(x.commit_id), w, 'UniformOutput', false), 'stable');
            end
            for k = 1:numel(cids)
                r = mksqlite(obj.dbid, ['SELECT commit_id, committed_at, by_, software, ' ...
                    'software_version, input_name, input_sha256, call, notes, versions ' ...
                    'FROM commits WHERE commit_id = ?'], cids{k});
                if isempty(r)
                    continue;
                end
                row = obj.commitRowOf(r(1));
                mine = w(arrayfun(@(x) strcmp(char(x.commit_id), cids{k}), w));
                row.written = struct('id', arrayfun(@(x) char(x.id), mine, 'UniformOutput', false), ...
                    'version', arrayfun(@(x) double(x.version), mine, 'UniformOutput', false), ...
                    'operation', arrayfun(@(x) char(x.operation), mine, 'UniformOutput', false));
                report.commits(end+1) = row;
            end
            report.prov = did2.database.sqlitedb.provSummary(report.commits);
        end

        function report = exportReleaseProvenance(obj, release, folder)
            % exportReleaseProvenance - write a release's provenance and the
            % kept copies of its inputs into FOLDER, so they leave the
            % database with the release.
            %
            %   REPORT = db.exportReleaseProvenance(RELEASE, FOLDER) writes
            %     FOLDER/provenance.json   the release's log entries
            %                              (releaseProvenance: `release`,
            %                              `versions`, `logged`,
            %                              `not_logged`, `commits`, `prov`)
            %     FOLDER/inputs/<sha256>   one file per input file a
            %                              listed version's commit kept
            %                              (inputPath), named by its SHA-256,
            %                              as the database's own input store
            %                              names it
            %   Decided by Jess Haley, 2026-12-21 [every write records its
            %   provenance]: "a release exports the log entries of the
            %   versions it holds (for example as a PROV summary), so a
            %   published dataset carries its provenance"; 2026-12-27
            %   [mapping tables travel with the dataset]: "the database keeps
            %   a copy of each ... so a later user adding sessions reuses
            %   exactly what the lab used". An input a commit recorded
            %   without a copy is named in provenance.json (name, SHA-256,
            %   path) and has no file.
            %
            %   Nothing is written when any check fails: FOLDER/provenance.json
            %   already exists (did2:database:exportExists); a kept copy is
            %   not in the input store (did2:database:inputNotHere, from
            %   inputPath) or its bytes do not hash to its name
            %   (did2:database:inputStoreDiffers); FOLDER/inputs already
            %   holds a file of that name with other bytes
            %   (did2:database:exportDiffers). A file there with the same
            %   bytes is left as it is.
            %
            %   REPORT, denominators first: `release`, `versions` (how many
            %   (id, version) pairs it lists), `logged`, `not_logged`,
            %   `commits` (how many commits wrote a listed version),
            %   `inputs_listed` (input rows of those commits),
            %   `inputs_distinct` (distinct SHA-256), `inputs_kept` (of
            %   those, the ones a commit kept a copy of), `inputs_not_kept`,
            %   `copies_written`, `copies_already_there`, `folder`,
            %   `provenance_file`.
            arguments
                obj
                release {mustBeTextScalar, mustBeNonzeroLengthText}
                folder {mustBeTextScalar, mustBeNonzeroLengthText}
            end
            obj.ensureConnection();
            folder = char(folder);
            prov = obj.releaseProvenance(release);
            provFile = fullfile(folder, 'provenance.json');
            report = struct('release', prov.release, 'versions', prov.versions, ...
                'logged', prov.logged, 'not_logged', prov.not_logged, ...
                'commits', numel(prov.commits), 'inputs_listed', 0, ...
                'inputs_distinct', 0, 'inputs_kept', 0, 'inputs_not_kept', 0, ...
                'copies_written', 0, 'copies_already_there', 0, ...
                'folder', folder, 'provenance_file', provFile);
            if isfile(provFile)
                error('did2:database:exportExists', ...
                    ['%s already exists: a release''s provenance is written once, into a ' ...
                     'folder that does not hold one.'], provFile);
            end
            % the distinct inputs, in the order the commits list them, kept
            % when any commit kept a copy
            shas = {};
            kept = false(1, 0);
            for c = 1:numel(prov.commits)
                ins = prov.commits(c).inputs;
                for i = 1:numel(ins)
                    report.inputs_listed = report.inputs_listed + 1;
                    sha = lower(char(ins(i).sha256));
                    at = find(strcmp(shas, sha), 1);
                    if isempty(at)
                        shas{end+1} = sha; %#ok<AGROW>
                        kept(end+1) = logical(ins(i).copy); %#ok<AGROW>
                    else
                        kept(at) = kept(at) || logical(ins(i).copy);
                    end
                end
            end
            report.inputs_distinct = numel(shas);
            report.inputs_kept = nnz(kept);
            report.inputs_not_kept = numel(shas) - nnz(kept);
            % every check before anything is written
            sources = cell(1, numel(shas));
            dests = cell(1, numel(shas));
            present = false(1, numel(shas));
            outDir = fullfile(folder, 'inputs');
            for k = find(kept)
                sources{k} = obj.inputPath(shas{k});
                if ~strcmp(did2.database.sqlitedb.fileSha256(sources{k}), shas{k})
                    error('did2:database:inputStoreDiffers', ...
                        'The input store''s %s does not hash to its name.', sources{k});
                end
                dests{k} = fullfile(outDir, shas{k});
                if isfile(dests{k})
                    if ~strcmp(did2.database.sqlitedb.fileSha256(dests{k}), shas{k})
                        error('did2:database:exportDiffers', ...
                            ['%s already exists and its bytes do not hash to its name: it is ' ...
                             'not overwritten.'], dests{k});
                    end
                    present(k) = true;
                end
            end
            if ~isfolder(folder)
                mkdir(folder);
            end
            written = {};
            try
                for k = find(kept & ~present)
                    if ~isfolder(outDir)
                        mkdir(outDir);
                    end
                    [ok, msg] = copyfile(sources{k}, dests{k}, 'f');
                    if ~ok
                        error('did2:database:inputCopyFailed', ...
                            'Could not copy %s to %s: %s', sources{k}, dests{k}, msg);
                    end
                    written{end+1} = dests{k}; %#ok<AGROW>
                end
                fid = fopen(provFile, 'w');
                if fid < 0
                    error('did2:database:inputCopyFailed', 'Cannot write %s.', provFile);
                end
                closer = onCleanup(@() fclose(fid));
                fwrite(fid, jsonencode(prov, 'PrettyPrint', true), 'char');
                clear closer
            catch err
                obj.deleteFiles(written);
                rethrow(err);
            end
            report.copies_written = numel(written);
            report.copies_already_there = nnz(present);
        end
    end

    methods (Static)
        function tf = derivedRowsAvailable()
            % derivedRowsAvailable - true: this sqlitedb has the derived-row
            % store (derivedPut / derivedGet / derivedPutMany / derivedGetMany /
            % derivedDeps / derivedClear / derivedCount) and drops a row when a document it records, or a
            % document with an edge to one, is added or removed. A caller
            % (NDI-matlab) asks with ismethod first.
            tf = true;
        end

        function tf = searchEdgesTakesAllNames()
            % searchEdgesTakesAllNames - true: searchEdges(Q, '*') returns
            % every edge. A caller that needs it (NDI-matlab) asks with
            % ismethod first, so on an older DID-matlab it reads as before.
            tf = true;
        end
    end

    % ---- test-only hooks ----
    methods (Hidden)
        function id = testHookDbId(obj)
            % testHookDbId - return the underlying mksqlite dbid.
            %   Hidden helper for the +did2.unittest suite; lets tests
            %   inspect generated columns and table schema directly
            %   without round-tripping through public methods. Not part
            %   of the public API.
            obj.ensureConnection();
            id = obj.dbid;
        end

        function r = testHookExplain(obj, q)
            % testHookExplain - the SQL a query compiles to, and SQLite's plan for it
            %
            %   R = db.testHookExplain(Q) returns a struct: sql (the full
            %   statement search() runs), params (its bound values) and plan
            %   (the rows of EXPLAIN QUERY PLAN: id, parent, detail). It runs
            %   nothing but EXPLAIN and writes nothing. For diagnosing slow
            %   searches; not part of the API.
            arguments
                obj
                q (1,1) did2.query
            end
            obj.ensureConnection();
            q = obj.resolveNested(q);       % as search() does
            [whereSQL, params] = did2.database.compileQuery(q, ...
                'QueryablePaths', obj.compileScalarPaths(), ...
                'QueryableArrayPaths', obj.compileArrayPaths(), ...
                'PresentClasses', obj.presentClasses(), ...
                'ClassCount', @(c) obj.leadClassCount(c), ...
                'SessionCount', @(sid) obj.leadSessionCount(sid));
            sql = ['SELECT id, body FROM documents WHERE ' whereSQL ' ORDER BY rowid ASC'];
            plan = mksqlite(obj.dbid, ['EXPLAIN QUERY PLAN ' sql], params{:});
            r = struct('sql', sql, 'params', {params}, 'plan', plan);
        end

        function tf = testHookIsExact(obj, q)
            % testHookIsExact - would this query skip the in-memory recheck?
            arguments
                obj
                q (1,1) did2.query
            end
            q = obj.resolveNested(q);
            [~, ~, tf] = did2.database.compileQuery(q, ...
                'QueryablePaths', obj.compileScalarPaths(), ...
                'QueryableArrayPaths', obj.compileArrayPaths(), ...
                'PresentClasses', obj.presentClasses(), ...
                'ClassCount', @(c) obj.leadClassCount(c), ...
                'SessionCount', @(sid) obj.leadSessionCount(sid));
        end

        function testHookAlwaysRecheck(obj, tf)
            % testHookAlwaysRecheck - recheck every query (to compare)
            obj.alwaysRecheck = logical(tf);
        end

        function c = testHookMembershipUpkeep(obj)
            % testHookMembershipUpkeep - how this instance kept the session
            %   index: `incremental` (updates of part of the index),
            %   `derived` (documents those updates derived again), `widened`
            %   (times a region was widened), `full` (whole rebuilds,
            %   including the one on open), `last` (the documents the
            %   last incremental update derived again), `examined`,
            %   `deleted`, `inserted` and `seconds` (the index rows the
            %   incremental updates compared, deleted and inserted, and the
            %   time they took, summed) and `report` (the last incremental
            %   update's report, updateMembership). Not part of the API.
            c = obj.membershipUpkeep;
        end

        function testHookSetRebuildThreshold(obj, fraction, cap)
            % testHookSetRebuildThreshold - the batch sizes past which the
            %   stated index is rebuilt rather than updated: FRACTION of the
            %   database (default 0.01) and, for a batch remove, CAP
            %   documents (default 200). Lets a test on a small graph reach
            %   either path. Not part of the API.
            obj.rebuildFraction = fraction;
            obj.rebuildCap = cap;
        end

        function n = testHookReconnects(obj)
            % testHookReconnects - how many times the connection was reopened
            % because it had been closed (or its dbid reused) by someone else.
            n = obj.reconnects;
        end

        function paths = testHookQueryableScalarPaths(obj)
            % testHookQueryableScalarPaths - cellstr of the scalar paths
            %   whose values this instance keeps in queryable_scalar_elem.
            %   Hidden helper for unit tests.
            paths = obj.queryableScalarPaths;
        end

        function paths = testHookQueryableArrayPaths(obj)
            % testHookQueryableArrayPaths - cellstr of the '[*]'-bearing
            %   sidecar paths this instance expects in queryable_array_elem.
            %   Hidden helper for unit tests.
            paths = obj.queryableArrayPaths;
        end
    end

    % ---- schema bootstrap ----
    methods (Access = private)
        function openConnection(obj)
            % openConnection - open FILENAME on the next free dbid
            obj.dbid = mksqlite(0, 'open', obj.filename);
            mksqlite(obj.dbid, 'pragma foreign_keys = ON');
            obj.connFile = did2.database.sqlitedb.mainFile(obj.dbid);
        end

        function tf = ownsConnection(obj)
            % ownsConnection - true when dbid is open AND is still this file
            %
            % mksqlite numbers connections, and code outside this class
            % closes them by number: mksqlite(0, 'close') closes them all
            % (ndi.session.dir before deleting a session), mksqlite('close')
            % closes dbid 1 (ndi.dataset, after opening a session). Both
            % are the legacy backend's contract -- a connection may be
            % closed under its owner, which reopens it on next use. A
            % closed number is reused by the next open, so "is dbid open"
            % is not enough: it must still be THIS file, or every query
            % would go silently to another database.
            tf = false;
            if isempty(obj.dbid), return; end
            try
                tf = strcmp(did2.database.sqlitedb.mainFile(obj.dbid), obj.connFile);
            catch
                tf = false;
            end
        end

        function rows = verifiedRead(obj, sql, params)
            % verifiedRead - run a SELECT on THIS file's connection, checking
            % the connection in the same round trip.
            %
            % ensureConnection checks with its own `PRAGMA database_list`
            % before every operation, which doubled the SQLite round trips
            % of a read (NDI-matlab run 42323890088: 1,385 of 2,805 mksqlite
            % calls in one getprobes). Here the check rides on the read: the
            % SELECT also returns the main file (pragma_database_list) and
            % the answer stands when it is this file. When the read returns
            % no row, raises (a closed connection), or names another file,
            % the connection is checked and reopened as ensureConnection
            % does, and the read is run again. Same answer, one round trip
            % in the common case.
            if obj.closedByOwner || isempty(obj.dbid)
                obj.ensureConnection();
            end
            vsql = regexprep(sql, '^SELECT ', ['SELECT (SELECT file FROM pragma_database_list ' ...
                'WHERE name = ''main'') AS conn_file_check__, '], 'once');
            ok = true;
            try
                rows = mksqlite(obj.dbid, vsql, params{:});
            catch
                ok = false;
            end
            if ok && ~isempty(rows) && strcmp(char(rows(1).conn_file_check__), obj.connFile)
                rows = rmfield(rows, 'conn_file_check__');
                return;
            end
            if ok && isempty(rows) && obj.ownsConnection()
                % no row, and the connection is this file's: the empty answer
                if isstruct(rows) && isfield(rows, 'conn_file_check__')
                    rows = rmfield(rows, 'conn_file_check__');
                end
                return;
            end
            obj.ensureConnection();
            rows = mksqlite(obj.dbid, sql, params{:});
        end

        function ensureConnection(obj)
            % ensureConnection - reopen when the connection was closed under us
            %
            % Called at the start of every public operation. Costs one
            % `PRAGMA database_list` when the connection is fine. The old
            % dbid is NOT closed when it no longer belongs to this file:
            % it is someone else's connection now.
            if obj.closedByOwner
                error('did2:database:closed', ...
                    'The database %s was closed with close(); make a new did2.database.sqlitedb to use it again.', ...
                    obj.filename);
            end
            if ~obj.ownsConnection()
                obj.openConnection();
                obj.reconnects = obj.reconnects + 1;
            end
        end

        function bootstrapQueryableColumns(obj)
            % Resolve the schema cache and snapshot the queryable scalar
            % and array-iteration paths once per instance. Failures
            % (missing schema dir, cache errors) degrade gracefully:
            % queryableBootstrapOk stays false, the JSON1 fallback path
            % stays in effect, and the reconcile* methods become no-ops
            % (so we don't strip a healthy DB's q_* columns or sidecar
            % rows on a host that temporarily lacks the schema dir).
            obj.queryableScalarMap = [];
            obj.queryableArrayMap = [];
            obj.queryableScalarColumns = obj.emptyColumnStruct();
            obj.queryableScalarPaths = {};
            obj.queryableArrayPathDefs = obj.emptyArrayPathStruct();
            obj.queryableArrayPaths = {};
            obj.indexArrayDefs();
            obj.indexScalarDefs();
            obj.queryableBootstrapOk = false;
            try
                cache = obj.resolveSchemaCache();
                cache.loadAllSchemas();
                info = cache.queryablePaths();
            catch
                return;
            end
            if isempty(info) || ~isstruct(info)
                return;
            end
            if isfield(info, 'scalar') && ~isempty(info.scalar)
                % Sort deterministically by `column` so the CREATE
                % TABLE, reconciliation, and tests all see the same
                % order.
                scalar = info.scalar;
                cols = {scalar.column};
                [~, order] = sort(cols);
                scalar = scalar(order);
                obj.queryableScalarColumns = scalar;
                obj.queryableScalarPaths = {scalar.path};
                obj.indexScalarDefs();
            end
            if isfield(info, 'array') && ~isempty(info.array)
                arrayDefs = info.array;
                [~, order] = sort({arrayDefs.path});
                arrayDefs = arrayDefs(order);
                obj.queryableArrayPathDefs = arrayDefs;
                obj.queryableArrayPaths = {arrayDefs.path};
                obj.indexArrayDefs();
            end
            obj.queryableBootstrapOk = true;
            obj.buildQueryableMaps();
        end

        function buildQueryableMaps(obj)
            % The path -> affinity maps compileQuery reads, built ONCE from
            % the snapshot above rather than on every search: building them
            % took about 6 ms a search (NDI-matlab run 42241497254: 26 s of a
            % 68 s getelements over 4,418 searches).
            [obj.queryableScalarMap, obj.queryableArrayMap] = ...
                did2.database.queryablePathMaps(obj.queryableScalarColumns, ...
                obj.queryableArrayPathDefs);
        end

        function m = presentClasses(obj)
            % every class name in some stored document's chain (the
            % superclasses sidecar), read once and kept until the database
            % changes: compileQuery counts a json_extract text match on a
            % block NO stored chain contains as exact, since rehydrate
            % reshapes only the blocks of a document's own chain
            if ~isa(obj.presentClassMap, 'containers.Map')
                obj.ensureConnection();
                rows = mksqlite(obj.dbid, 'SELECT DISTINCT classname FROM superclasses');
                names = obj.rowsToCellstr(rows, 'classname');
                obj.presentClassMap = containers.Map('KeyType', 'char', 'ValueType', 'logical');
                cache = [];
                try
                    cache = obj.resolveSchemaCache();
                catch
                end
                for k = 1:numel(names)
                    obj.presentClassMap(names{k}) = true;
                    % and the schema's chain of it, which is what rehydrate
                    % reads (a stored snapshot could list fewer)
                    if isempty(cache); continue; end
                    try
                        if cache.hasClass(names{k})
                            up = cache.superclasses(names{k});
                            for j = 1:numel(up)
                                obj.presentClassMap(char(up{j})) = true;
                            end
                        end
                    catch
                    end
                end
            end
            m = obj.presentClassMap;
        end

        function n = leadClassCount(obj, className)
            % the stored documents whose chain holds CLASSNAME (the
            % superclasses sidecar): compileQuery lets an `isa` of a small
            % class lead its search (see compileQuery, "AN `isa` CAN LEAD").
            % A hint only: it picks the plan, never the answer, so it is
            % kept until a tenth of the documents (at least 100) have been
            % added or removed since it was read.
            c = obj.leadCountCache();
            className = char(className);
            if isKey(c.class, className)
                n = c.class(className);
                return;
            end
            r = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM superclasses WHERE classname = ?', className);
            n = double(r(1).n);
            c.class(className) = n;
        end

        function n = leadSessionCount(obj, sid)
            % the stored documents of session SID ('' for all of them), for
            % the same choice as leadClassCount
            c = obj.leadCountCache();
            sid = char(sid);
            if isKey(c.session, sid)
                n = c.session(sid);
                return;
            end
            if isempty(sid)
                r = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM documents');
            else
                % base.session_id: the index's rows for the field, and the
                % session_id edges (compileQuery's compileSessionIdScalar)
                r = mksqlite(obj.dbid, ['SELECT COUNT(*) AS n FROM (' ...
                    'SELECT document_id FROM session_membership ' ...
                    'WHERE session_id = ? AND via = ''base.session_id'' ' ...
                    'UNION SELECT doc_id FROM depends_on ' ...
                    'WHERE name = ''session_id'' AND document_id = ?)'], sid, sid);
            end
            n = double(r(1).n);
            c.session(sid) = n;
        end

        function c = leadCountCache(obj)
            % the count maps (handles, filled as they are asked), read again
            % once a tenth of the documents (at least 100) changed
            if ~isempty(obj.leadCounts) && obj.writesSinceCounts > ...
                    max(100, 0.1 * obj.leadCounts.total)
                obj.leadCounts = [];
            end
            if isempty(obj.leadCounts)
                obj.ensureConnection();
                r = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM documents');
                obj.leadCounts = struct('total', double(r(1).n), ...
                    'class', containers.Map('KeyType', 'char', 'ValueType', 'double'), ...
                    'session', containers.Map('KeyType', 'char', 'ValueType', 'double'));
                obj.leadCounts.session('') = obj.leadCounts.total;
                obj.writesSinceCounts = 0;
            end
            c = obj.leadCounts;
        end

        function m = compileScalarPaths(obj)
            % the scalar map built once (buildQueryableMaps), else the struct
            if isa(obj.queryableScalarMap, 'containers.Map')
                m = obj.queryableScalarMap;
            else
                m = obj.queryableScalarColumns;
            end
        end

        function m = compileArrayPaths(obj)
            % the array map built once (buildQueryableMaps), else the struct
            if isa(obj.queryableArrayMap, 'containers.Map')
                m = obj.queryableArrayMap;
            else
                m = obj.queryableArrayPathDefs;
            end
        end

        function createSchema(obj)
            mksqlite(obj.dbid, 'BEGIN');
            try
                mksqlite(obj.dbid, obj.documentsTableSQL());
                mksqlite(obj.dbid, ...
                    'CREATE INDEX documents_classname ON documents(classname)');
                mksqlite(obj.dbid, ...
                    'CREATE INDEX documents_datestamp ON documents(datestamp)');
                obj.ensureScalarSidecarTable();

                mksqlite(obj.dbid, [ ...
                    'CREATE TABLE superclasses (' ...
                    'doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,' ...
                    'classname TEXT NOT NULL,' ...
                    'PRIMARY KEY (doc_id, classname))']);
                mksqlite(obj.dbid, ...
                    'CREATE INDEX superclasses_classname ON superclasses(classname)');

                mksqlite(obj.dbid, [ ...
                    'CREATE TABLE depends_on (' ...
                    'doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,' ...
                    'name TEXT NOT NULL,' ...
                    'document_id TEXT NOT NULL,' ...
                    'PRIMARY KEY (doc_id, name, document_id))']);
                mksqlite(obj.dbid, ...
                    'CREATE INDEX depends_on_name_document_id ON depends_on(name, document_id)');

                mksqlite(obj.dbid, [ ...
                    'CREATE TABLE queryable_array_elem (' obj.arrayElemColumnsSQL() ')']);
                mksqlite(obj.dbid, ...
                    'CREATE INDEX qae_path_text ON queryable_array_elem(path, value_text)');
                mksqlite(obj.dbid, ...
                    'CREATE INDEX qae_path_num ON queryable_array_elem(path, value_num)');
                mksqlite(obj.dbid, ...
                    'CREATE INDEX qae_doc_id ON queryable_array_elem(doc_id)');

                mksqlite(obj.dbid, [ ...
                    'CREATE TABLE meta (' ...
                    'key TEXT PRIMARY KEY, value TEXT NOT NULL)']);
                mksqlite(obj.dbid, ...
                    'INSERT INTO meta(key, value) VALUES(?, ?)', ...
                    'schema_version', num2str(obj.SchemaVersion));
                mksqlite(obj.dbid, ...
                    'INSERT INTO meta(key, value) VALUES(?, ?)', ...
                    'schema_generation', obj.SchemaGeneration);
                mksqlite(obj.dbid, ...
                    'INSERT INTO meta(key, value) VALUES(?, ?)', ...
                    'queryable_array_paths', ...
                    did2.database.sqlitedb.serialisePathSet(obj.queryableArrayPaths));
                mksqlite(obj.dbid, ...
                    'INSERT INTO meta(key, value) VALUES(?, ?)', ...
                    'queryable_scalar_paths', ...
                    did2.database.sqlitedb.serialisePathSet(obj.queryableScalarPaths));

                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                error('did2:database:createFailed', ...
                    'Failed to create v2 SQLite schema: %s', err.message);
            end
        end

        function reconcileQueryableColumns(obj)
            % A database in the old layout (q_* generated columns on the
            % documents table) is rebuilt without them, once; its values
            % are then filled into queryable_scalar_elem by
            % reconcileQueryableScalarPaths, which finds no stored path set.
            if obj.legacyQueryableColumnCount() == 0
                return;
            end
            obj.rebuildDocumentsTable();
            try
                mksqlite(obj.dbid, 'DELETE FROM meta WHERE key = ?', 'queryable_scalar_paths');
            catch
            end
        end

        function dropSessionIdColumn(obj)
            % A database written with a documents.session_id column (before
            % [session membership is its own table], Jess Haley, 2026-12-01:
            % "documents.session_id is dropped with the switch") is rebuilt
            % without it, once (rebuildDocumentsTable), and its session index
            % is marked stale so ensureSessionMembership rebuilds it from the
            % documents' stated links. Nothing else is read from the column:
            % a carried did_v1 document's session is its own base.session_id.
            row = mksqlite(obj.dbid, ['SELECT COUNT(*) AS n FROM pragma_table_xinfo(''documents'') ' ...
                'WHERE name = ''session_id''']);
            if double(row(1).n) == 0
                return;
            end
            obj.rebuildDocumentsTable();
            mksqlite(obj.dbid, 'INSERT OR REPLACE INTO meta(key, value) VALUES(?, ?)', ...
                'session_membership_stale', '1');
        end

        function rebuildDocumentsTable(obj)
            % Table-swap: build documents_new with the current columns
            % (documentsTableSQL), copy the canonical columns over, rowid
            % included (so the stored order and session_membership_at hold),
            % drop the old table, rename. The indexes on classname and
            % datestamp are recreated against the new table; those of an
            % older layout (the q_* columns, session_id) are dropped.
            %
            % Foreign keys must be disabled outside the transaction —
            % the superclasses and depends_on tables reference
            % documents(id), and DROP TABLE documents would fault on FK
            % enforcement otherwise. The recommended SQLite pattern
            % (https://www.sqlite.org/lang_altertable.html section 7).
            mksqlite(obj.dbid, 'PRAGMA foreign_keys = OFF');
            mksqlite(obj.dbid, 'BEGIN IMMEDIATE');
            try
                % SQLite doesn't allow renaming TABLE references inside
                % the existing index DDL; we just drop and re-create.
                obj.dropQueryableColumnIndexes();
                mksqlite(obj.dbid, ...
                    'DROP INDEX IF EXISTS documents_classname');
                mksqlite(obj.dbid, ...
                    'DROP INDEX IF EXISTS documents_session_id');
                mksqlite(obj.dbid, ...
                    'DROP INDEX IF EXISTS documents_datestamp');

                mksqlite(obj.dbid, ...
                    strrep(obj.documentsTableSQL(), ...
                           'CREATE TABLE documents (', ...
                           'CREATE TABLE documents_new ('));
                mksqlite(obj.dbid, [ ...
                    'INSERT INTO documents_new(rowid, id, classname, class_version, ' ...
                    'datestamp, body, body_hash) ' ...
                    'SELECT rowid, id, classname, class_version, ' ...
                    'datestamp, body, body_hash FROM documents ORDER BY rowid']);
                mksqlite(obj.dbid, 'DROP TABLE documents');
                mksqlite(obj.dbid, ...
                    'ALTER TABLE documents_new RENAME TO documents');

                mksqlite(obj.dbid, ...
                    'CREATE INDEX documents_classname ON documents(classname)');
                mksqlite(obj.dbid, ...
                    'CREATE INDEX documents_datestamp ON documents(datestamp)');

                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                mksqlite(obj.dbid, 'PRAGMA foreign_keys = ON');
                error('did2:database:rebuildFailed', ...
                    'Failed to rebuild documents table: %s', err.message);
            end
            mksqlite(obj.dbid, 'PRAGMA foreign_keys = ON');
        end

        function sql = documentsTableSQL(obj)
            % The documents table holds each document once, with its fixed
            % columns. Queryable values are NOT generated columns any more:
            % they live in queryable_scalar_elem, one row per value a
            % document has. The V_eta schema declares 675 queryable scalar
            % paths, and a generated column plus an index for each made
            % every insert maintain 675 indexes, almost all for empty
            % values: 3.9 ms per document against 0.26 ms with the side
            % table (measured 2026-10-06 over 2,158 documents shaped like
            % the Haley v2 import, SQLite 3.45).
            arguments
                obj (1,1) did2.database.sqlitedb %#ok<INUSA> a method; the SQL does not depend on the instance
            end

            sql = ['CREATE TABLE documents (' ...
                'id TEXT PRIMARY KEY,' ...
                'classname TEXT NOT NULL,' ...
                'class_version TEXT NOT NULL,' ...
                'datestamp TEXT NOT NULL,' ...
                'body TEXT NOT NULL,' ...
                'body_hash TEXT NOT NULL)'];
        end

        function dropQueryableColumnIndexes(obj)
            % Drop the per-column indexes of the old layout (documents_q_*),
            % whatever columns they were on: a database written before the
            % side table may have been built from a different schema.
            rows = mksqlite(obj.dbid, ['SELECT name FROM sqlite_master WHERE type = ''index'' ' ...
                'AND tbl_name = ''documents'' AND name LIKE ''documents\_q\_%'' ESCAPE ''\''']);
            for k = 1:numel(rows)
                mksqlite(obj.dbid, sprintf('DROP INDEX IF EXISTS "%s"', rows(k).name));
            end
        end

        function n = legacyQueryableColumnCount(obj)
            % How many q_* generated columns the documents table still has
            % (the layout before queryable_scalar_elem). table_XINFO, not
            % table_info: generated columns are hidden columns, and
            % table_info leaves them out -- it reported 0 on an old-layout
            % database, so the conversion never ran (caught by
            % testAnOldLayoutDatabaseIsConvertedOnOpen).
            row = mksqlite(obj.dbid, ['SELECT COUNT(*) AS n FROM pragma_table_xinfo(''documents'') ' ...
                'WHERE name LIKE ''q\_%'' ESCAPE ''\''']);
            n = double(row(1).n);
        end

        function s = emptyColumnStruct(~)
            s = struct('path', {}, 'declaringClass', {}, ...
                'fieldName', {}, 'type', {}, ...
                'column', {}, 'affinity', {});
        end

        function s = emptyArrayPathStruct(~)
            s = struct('path', {}, 'declaringClass', {}, ...
                'parentField', {}, 'parentPath', {}, ...
                'subField', {}, 'type', {}, 'affinity', {});
        end

        function reconcileQueryableScalarPaths(obj)
            % Fill queryable_scalar_elem from the stored bodies when the
            % schema's queryable scalar paths differ from the ones the
            % table was filled for, or it was never filled (a database in
            % the old layout, or from before this table existed).
            if ~obj.queryableBootstrapOk
                return;
            end
            obj.ensureScalarSidecarTable();
            stored = obj.readMeta('queryable_scalar_paths');
            desired = obj.queryableScalarPaths;
            if ~isempty(stored) && isequal(sort(did2.database.sqlitedb.deserialisePathSet(stored)), sort(desired))
                return;
            end
            mksqlite(obj.dbid, 'BEGIN IMMEDIATE');
            try
                mksqlite(obj.dbid, 'DELETE FROM queryable_scalar_elem');
                rows = mksqlite(obj.dbid, 'SELECT id, body FROM documents ORDER BY rowid ASC');
                for k = 1:numel(rows)
                    obj.insertScalarRowsFromStruct(rows(k).id, jsondecode(rows(k).body));
                end
                mksqlite(obj.dbid, 'INSERT OR REPLACE INTO meta(key, value) VALUES(?, ?)', ...
                    'queryable_scalar_paths', did2.database.sqlitedb.serialisePathSet(desired));
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
        end

        function ensureScalarSidecarTable(obj)
            % One row per queryable scalar value a document has. The value
            % goes in the column of its declared affinity -- TEXT, a number
            % (INTEGER or REAL), or none -- so SQLite converts it exactly
            % as it converted the old generated column of that affinity.
            try
                mksqlite(obj.dbid, 'SELECT 1 FROM queryable_scalar_elem LIMIT 0');
                return;
            catch
            end
            mksqlite(obj.dbid, [ ...
                'CREATE TABLE queryable_scalar_elem (' ...
                'doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,' ...
                'path TEXT NOT NULL,' ...
                'value_text TEXT,' ...
                'value_num REAL,' ...
                'value_raw)']);
            mksqlite(obj.dbid, 'CREATE INDEX qse_path_text ON queryable_scalar_elem(path, value_text)');
            mksqlite(obj.dbid, 'CREATE INDEX qse_path_num ON queryable_scalar_elem(path, value_num)');
            mksqlite(obj.dbid, 'CREATE INDEX qse_path_raw ON queryable_scalar_elem(path, value_raw)');
            mksqlite(obj.dbid, 'CREATE INDEX qse_doc_id ON queryable_scalar_elem(doc_id)');
        end

        function v = readMeta(obj, key)
            arguments
                obj (1,1) did2.database.sqlitedb
                key {mustBeText}
            end

            v = '';
            try
                row = mksqlite(obj.dbid, 'SELECT value FROM meta WHERE key = ?', key);
            catch
                return;
            end
            if ~isempty(row), v = row(1).value; end
        end

        function reconcileQueryableArrayPaths(obj)
            % Compare the configured queryable array-iteration path set
            % to the snapshot recorded in the meta table. If they
            % differ, drop every queryable_array_elem row and rebuild
            % from the stored document bodies. Skipped when bootstrap
            % degraded so a host that temporarily lacks the schema
            % directory doesn't strip a healthy sidecar.
            if ~obj.queryableBootstrapOk
                return;
            end
            obj.ensureSidecarTable();
            stored = obj.readArrayPathsMeta();
            desired = obj.queryableArrayPaths;
            if isequal(sort(stored), sort(desired))
                return;
            end
            obj.repopulateSidecarFromBodies();
            obj.writeArrayPathsMeta();
        end

        function ensureSidecarTable(obj)
            % Create the queryable_array_elem table if it isn't present
            % yet. Used when reopening a database that was created
            % before step 5 landed (no sidecar at create time).
            try
                mksqlite(obj.dbid, ...
                    'SELECT 1 FROM queryable_array_elem LIMIT 0');
                return;
            catch
            end
            mksqlite(obj.dbid, [ ...
                'CREATE TABLE queryable_array_elem (' obj.arrayElemColumnsSQL() ')']);
            mksqlite(obj.dbid, ...
                'CREATE INDEX qae_path_text ON queryable_array_elem(path, value_text)');
            mksqlite(obj.dbid, ...
                'CREATE INDEX qae_path_num ON queryable_array_elem(path, value_num)');
            mksqlite(obj.dbid, ...
                'CREATE INDEX qae_doc_id ON queryable_array_elem(doc_id)');
        end

        function paths = readArrayPathsMeta(obj)
            paths = {};
            try
                row = mksqlite(obj.dbid, ...
                    'SELECT value FROM meta WHERE key = ?', ...
                    'queryable_array_paths');
            catch
                return;
            end
            if isempty(row) || isempty(row(1).value)
                return;
            end
            paths = did2.database.sqlitedb.deserialisePathSet(row(1).value);
        end

        function writeArrayPathsMeta(obj)
            encoded = did2.database.sqlitedb.serialisePathSet(obj.queryableArrayPaths);
            mksqlite(obj.dbid, ...
                'INSERT OR REPLACE INTO meta(key, value) VALUES(?, ?)', ...
                'queryable_array_paths', encoded);
        end

        function repopulateSidecarFromBodies(obj)
            % Drop every sidecar row and rebuild from the stored
            % document bodies under the currently-configured array
            % path set. O(numDocuments * numArrayPaths * elemsPerArray);
            % acceptable while DBs are small (a design decision of the v2 line).
            mksqlite(obj.dbid, 'BEGIN IMMEDIATE');
            try
                mksqlite(obj.dbid, 'DELETE FROM queryable_array_elem');
                if isempty(obj.queryableArrayPathDefs)
                    mksqlite(obj.dbid, 'COMMIT');
                    return;
                end
                rows = mksqlite(obj.dbid, ...
                    'SELECT id, body FROM documents ORDER BY rowid ASC');
                for k = 1:numel(rows)
                    docStruct = jsondecode(rows(k).body);
                    obj.insertSidecarRowsFromStruct(rows(k).id, docStruct);
                end
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
        end

        function insertSidecarRowsFromStruct(obj, docId, s)
            % One queryable_array_elem row per indexed array element. Only
            % the defs whose top-level block the document HAS are looked
            % at (arrayDefsByBlock), with their paths split once
            % (arrayDefParts): every def was tried on every document,
            % splitting its path each time -- 910,420 tries for 4,975
            % documents of the Haley v2 import, nearly all finding no
            % block. Defs are visited in their sorted order and the rows
            % go in with one statement per chunk (insertMany), so the
            % table holds the same rows in the same order as before.
            if isempty(obj.arrayDefsByBlock) || ~isstruct(s) || ~isscalar(s)
                return;
            end
            blocks = fieldnames(s);
            defIdx = [];
            for b = 1:numel(blocks)
                if isKey(obj.arrayDefsByBlock, blocks{b})
                    defIdx = [defIdx, obj.arrayDefsByBlock(blocks{b})]; %#ok<AGROW>
                end
            end
            defIdx = sort(defIdx);
            rows = cell(0, 5);
            for k = defIdx
                def = obj.queryableArrayPathDefs(k);
                elems = obj.resolveParentArray(s, obj.arrayDefParts{k});
                for idx = 1:numel(elems)
                    elem = obj.elementAt(elems, idx);
                    if ~isstruct(elem) || ~isfield(elem, def.subField)
                        continue;
                    end
                    value = elem.(def.subField);
                    if obj.isEmptyLeaf(value)
                        continue;
                    end
                    [textValue, numValue] = obj.coerceLeafValue(value, def.affinity);
                    rows(end+1, :) = {docId, def.path, idx, textValue, numValue}; %#ok<AGROW>
                end
            end
            obj.insertMany(['INSERT INTO queryable_array_elem' ...
                '(doc_id, path, elem_index, value_text, value_num) VALUES'], rows);
        end

        function insertScalarRowsFromStruct(obj, docId, s)
            % One queryable_scalar_elem row per queryable scalar path the
            % document has, holding what json_extract(body, path) gave the
            % old generated column: text as text, a number or logical as a
            % number, anything else (an array, a struct, empty) as its JSON.
            % NaN is written as the literal NaN, which json_extract reads as
            % JSON null, so it has no row; Infinity / -Infinity read as a
            % real infinity and have one (did2.document/toJSON).
            arguments
                obj (1,1) did2.database.sqlitedb
                docId {mustBeText}
                s % the document body; anything but a scalar struct inserts nothing
            end

            if isempty(obj.scalarDefsByBlock) || ~isstruct(s) || ~isscalar(s)
                return;
            end
            blocks = fieldnames(s);
            idx = [];
            for b = 1:numel(blocks)
                if isKey(obj.scalarDefsByBlock, blocks{b})
                    idx = [idx, obj.scalarDefsByBlock(blocks{b})]; %#ok<AGROW>
                end
            end
            idx = sort(idx);
            rows = cell(0, 5);
            for k = idx
                parts = obj.scalarDefParts{k};
                cursor = s;
                found = true;
                for p = 1:numel(parts)
                    if ~isstruct(cursor) || ~isscalar(cursor) || ~isfield(cursor, parts{p})
                        found = false;
                        break;
                    end
                    cursor = cursor.(parts{p});
                end
                if ~found
                    continue;
                end
                [value, isNull] = did2.database.sqlitedb.jsonExtractValue(cursor);
                if isNull
                    continue;          % JSON null: json_extract gave NULL, so no row
                end
                row = {docId, obj.queryableScalarColumns(k).path, [], [], []};
                switch upper(char(obj.queryableScalarColumns(k).affinity))
                    case 'TEXT'
                        row{3} = value;
                    case {'INTEGER', 'REAL'}
                        row{4} = value;
                    otherwise
                        row{5} = value;
                end
                rows(end+1, :) = row; %#ok<AGROW>
            end
            obj.insertMany(['INSERT INTO queryable_scalar_elem' ...
                '(doc_id, path, value_text, value_num, value_raw) VALUES'], rows);
        end

        function indexScalarDefs(obj)
            % Split each queryable scalar path once and group by block.
            n = numel(obj.queryableScalarColumns);
            obj.scalarDefParts = cell(1, n);
            obj.scalarDefsByBlock = containers.Map('KeyType', 'char', 'ValueType', 'any');
            for k = 1:n
                parts = strsplit(char(obj.queryableScalarColumns(k).path), '.');
                obj.scalarDefParts{k} = parts;
                if isKey(obj.scalarDefsByBlock, parts{1})
                    obj.scalarDefsByBlock(parts{1}) = [obj.scalarDefsByBlock(parts{1}), k];
                else
                    obj.scalarDefsByBlock(parts{1}) = k;
                end
            end
        end

        function indexArrayDefs(obj)
            % Split each array def's parentPath once and group the defs by
            % the top-level block their path starts with (a def with no
            % parent path never yields a row, so it is left out).
            n = numel(obj.queryableArrayPathDefs);
            obj.arrayDefParts = cell(1, n);
            obj.arrayDefsByBlock = containers.Map('KeyType', 'char', 'ValueType', 'any');
            for k = 1:n
                pp = obj.queryableArrayPathDefs(k).parentPath;
                if isempty(pp)
                    continue;
                end
                parts = strsplit(char(pp), '.');
                obj.arrayDefParts{k} = parts;
                if isKey(obj.arrayDefsByBlock, parts{1})
                    obj.arrayDefsByBlock(parts{1}) = [obj.arrayDefsByBlock(parts{1}), k];
                else
                    obj.arrayDefsByBlock(parts{1}) = k;
                end
            end
        end

        function insertMany(obj, sqlHead, rows)
            % insertMany - INSERT the rows of the cell array ROWS (one row
            % per row of ROWS, one column per placeholder) with as few
            % statements as SQLite's bound-variable limit allows. SQLHEAD
            % ends with VALUES. One statement per row was one mksqlite
            % call per row: ~20 per document (99,800 for 4,975 documents
            % of the Haley v2 import, 35 s).
            arguments
                obj (1,1) did2.database.sqlitedb
                sqlHead {mustBeText}
                rows {mustBeA(rows, 'cell')}
            end

            if isempty(rows)
                return;
            end
            nCols = size(rows, 2);
            % 999 is SQLite's oldest default limit on bound variables;
            % staying under it keeps this correct on any SQLite build.
            perStatement = max(1, floor(999 / nCols));
            one = ['(' strjoin(repmat({'?'}, 1, nCols), ', ') ')'];
            for first = 1:perStatement:size(rows, 1)
                last = min(first + perStatement - 1, size(rows, 1));
                chunk = rows(first:last, :)';
                sql = [sqlHead ' ' strjoin(repmat({one}, 1, last - first + 1), ', ')];
                mksqlite(obj.dbid, sql, chunk{:});
            end
        end

        function elems = resolveParentArray(obj, s, parts)
            % The value at the path PARTS (a parentPath already split on
            % '.') in S, or [] when any step is missing.
            arguments
                obj (1,1) did2.database.sqlitedb %#ok<INUSA> a method; the walk does not depend on the instance
                s % the document body
                parts % the parentPath split on '.', or [] when the def has none
            end

            elems = [];
            if isempty(parts)
                return;
            end
            cursor = s;
            for k = 1:numel(parts)
                if ~isstruct(cursor) || ~isscalar(cursor) ...
                        || ~isfield(cursor, parts{k})
                    return;
                end
                cursor = cursor.(parts{k});
            end
            elems = cursor;
        end

        function elem = elementAt(~, container, idx)
            if iscell(container)
                elem = container{idx};
            elseif isstruct(container)
                elem = container(idx);
            else
                elem = [];
            end
        end

        function tf = isEmptyLeaf(~, value)
            if isstring(value)
                tf = isscalar(value) && strlength(value) == 0;
            elseif ischar(value)
                tf = isempty(value);
            else
                tf = isempty(value);
            end
        end

        function [textValue, numValue] = coerceLeafValue(~, value, affinity)
            textValue = [];
            numValue = [];
            switch affinity
                case 'TEXT'
                    if ischar(value)
                        textValue = value;
                    elseif isstring(value) && isscalar(value)
                        textValue = char(value);
                    else
                        textValue = jsonencode(value);
                    end
                case {'REAL', 'INTEGER'}
                    if isnumeric(value) && isscalar(value)
                        numValue = double(value);
                    elseif islogical(value) && isscalar(value)
                        numValue = double(value);
                    end
                otherwise
                    if ischar(value) || (isstring(value) && isscalar(value))
                        textValue = char(value);
                    elseif isnumeric(value) && isscalar(value)
                        numValue = double(value);
                    end
            end
        end

        function assertSchema(obj)
            try
                row = mksqlite(obj.dbid, ...
                    'SELECT value FROM meta WHERE key = ?', 'schema_generation');
            catch
                error('did2:database:notV2Database', ...
                    '%s is not a v2 SQLite database (missing meta table).', ...
                    obj.filename);
            end
            if isempty(row) || ~strcmp(char(row(1).value), obj.SchemaGeneration)
                found = '<none>';
                if ~isempty(row)
                    found = char(row(1).value);
                end
                error('did2:database:notV2Database', ...
                    ['%s is stamped ''%s'' (meta.schema_generation); this ' ...
                     'version opens only ''%s'' databases. Re-create this ' ...
                     'database with the current DID-matlab (re-run the import ' ...
                     'or ndi.migrate.local).'], ...
                    obj.filename, found, obj.SchemaGeneration);
            end
            obj.migrateDependsOnValueToDocumentId();
            obj.migrateDependsOnKeyForRepeatedEdges();
            obj.migrateQueryableArrayElemKey();
        end

        function sql = arrayElemColumnsSQL(~)
            % queryable_array_elem's columns. The primary key ([session
            % membership is its own table], Jess Haley, 2026-12-01:
            % "`queryable_array_elem` gets a primary key") is one row per
            % (document, path, element): a path is listed once
            % (cache.queryablePaths) and an element once per path. It stays a
            % rowid table, so rows keep their insertion order.
            sql = ['doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,' ...
                'path TEXT NOT NULL,' ...
                'elem_index INTEGER NOT NULL,' ...
                'value_text TEXT,' ...
                'value_num REAL,' ...
                'PRIMARY KEY (doc_id, path, elem_index)'];
        end

        function migrateQueryableArrayElemKey(obj)
            % A queryable_array_elem table written before its primary key is
            % rebuilt with it, once, as depends_on was
            % (migrateDependsOnKeyForRepeatedEdges). The rows are copied in
            % their order; a repeated (document, path, element), which no
            % writer makes, is kept once.
            row = mksqlite(obj.dbid, ['SELECT sql FROM sqlite_master WHERE type = ''table'' ' ...
                'AND name = ''queryable_array_elem''']);
            if isempty(row) || contains(row(1).sql, 'PRIMARY KEY')
                return;
            end
            mksqlite(obj.dbid, 'BEGIN');
            try
                mksqlite(obj.dbid, 'ALTER TABLE queryable_array_elem RENAME TO queryable_array_elem_old');
                mksqlite(obj.dbid, 'DROP INDEX IF EXISTS qae_path_text');
                mksqlite(obj.dbid, 'DROP INDEX IF EXISTS qae_path_num');
                mksqlite(obj.dbid, 'DROP INDEX IF EXISTS qae_doc_id');
                mksqlite(obj.dbid, ['CREATE TABLE queryable_array_elem (' obj.arrayElemColumnsSQL() ')']);
                mksqlite(obj.dbid, ['INSERT OR IGNORE INTO queryable_array_elem' ...
                    '(doc_id, path, elem_index, value_text, value_num) ' ...
                    'SELECT doc_id, path, elem_index, value_text, value_num ' ...
                    'FROM queryable_array_elem_old ORDER BY rowid']);
                mksqlite(obj.dbid, 'DROP TABLE queryable_array_elem_old');
                mksqlite(obj.dbid, 'CREATE INDEX qae_path_text ON queryable_array_elem(path, value_text)');
                mksqlite(obj.dbid, 'CREATE INDEX qae_path_num ON queryable_array_elem(path, value_num)');
                mksqlite(obj.dbid, 'CREATE INDEX qae_doc_id ON queryable_array_elem(doc_id)');
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
        end

        function migrateDependsOnKeyForRepeatedEdges(obj)
            % migrateDependsOnKeyForRepeatedEdges - widen the depends_on
            % key from (doc_id, name) to (doc_id, name, document_id).
            %
            % A v2 edge may be declared `multiple` (repeated under ONE
            % name, e.g. `time_reference_id` on a statement or an epoch),
            % so one document can carry several depends_on rows with the
            % same name. The old key allowed one, and the second insert
            % failed "UNIQUE constraint failed: depends_on.doc_id,
            % depends_on.name". A database created before this change is
            % rebuilt in place, once: the rows it holds already satisfy
            % the wider key. Idempotent.
            row = mksqlite(obj.dbid, ...
                'SELECT sql FROM sqlite_master WHERE type = ''table'' AND name = ''depends_on''');
            if isempty(row) || contains(row(1).sql, 'PRIMARY KEY (doc_id, name, document_id)')
                return;
            end
            mksqlite(obj.dbid, 'BEGIN');
            try
                mksqlite(obj.dbid, 'ALTER TABLE depends_on RENAME TO depends_on_old');
                mksqlite(obj.dbid, 'DROP INDEX IF EXISTS depends_on_name_document_id');
                mksqlite(obj.dbid, [ ...
                    'CREATE TABLE depends_on (' ...
                    'doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,' ...
                    'name TEXT NOT NULL,' ...
                    'document_id TEXT NOT NULL,' ...
                    'PRIMARY KEY (doc_id, name, document_id))']);
                mksqlite(obj.dbid, ['INSERT INTO depends_on(doc_id, name, document_id) ' ...
                    'SELECT doc_id, name, document_id FROM depends_on_old']);
                mksqlite(obj.dbid, 'DROP TABLE depends_on_old');
                mksqlite(obj.dbid, ...
                    'CREATE INDEX depends_on_name_document_id ON depends_on(name, document_id)');
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                mksqlite(obj.dbid, 'ROLLBACK');
                rethrow(err);
            end
        end

        function migrateDependsOnValueToDocumentId(obj)
            % migrateDependsOnValueToDocumentId - rename the legacy
            % `value` column on the `depends_on` sidecar to
            % `document_id` (see did-schema#52). One-shot migration:
            % if the old column name is still present, ALTER TABLE
            % RENAME COLUMN + rebuild the index. Idempotent on
            % already-migrated databases.
            %
            % We probe column existence with zero-row SELECTs rather
            % than pragma_table_info -- the same workaround
            % currentQueryableColumns() uses, for the same reason
            % (the mksqlite + sqlite combo on CI returns rows whose
            % `.name` doesn't round-trip cleanly through ismember).
            hasDocId = obj.dependsOnHasColumn('document_id');
            if hasDocId
                return;
            end
            hasValue = obj.dependsOnHasColumn('value');
            if ~hasValue
                return;
            end
            mksqlite(obj.dbid, 'BEGIN');
            try
                mksqlite(obj.dbid, ...
                    'DROP INDEX IF EXISTS depends_on_name_value');
                mksqlite(obj.dbid, ...
                    'ALTER TABLE depends_on RENAME COLUMN value TO document_id');
                mksqlite(obj.dbid, ...
                    ['CREATE INDEX IF NOT EXISTS depends_on_name_document_id ' ...
                     'ON depends_on(name, document_id)']);
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                mksqlite(obj.dbid, 'ROLLBACK');
                rethrow(err);
            end
        end

        function tf = dependsOnHasColumn(obj, columnName)
            % Probe the depends_on sidecar for a given column name
            % via a zero-row SELECT. Returns true iff the column
            % exists (the SELECT does not raise).
            sql = sprintf('SELECT %s FROM depends_on LIMIT 0', columnName);
            try
                mksqlite(obj.dbid, sql);
                tf = true;
            catch
                tf = false;
            end
        end

        function addOne(obj, doc, doValidate)
            % Single-document insert in its own transaction. Bulk inserts go
            % through add(), which wraps the whole list in ONE transaction and
            % calls insertRows directly, so this per-document commit is not on
            % the batch write path.
            % Through add, so a single document's files are ingested the same way.
            obj.add(doc, 'Validate', doValidate);
        end

        function [how, id] = insertRows(obj, doc, doValidate, replace)
            % The row-level inserts for one document, WITHOUT any transaction
            % control -- the caller owns BEGIN/COMMIT (addOne for a single doc,
            % add for a batch). All statements for one document still go in
            % together, so a batch transaction stays consistent per document.
            %
            % HOW names add's report counter for this document. A document
            % stamped 'did_v1' is a v1 document and is stored without V_eta
            % validation (see the class help); it is counted, never silent.
            s = doc.toStruct();
            if did2.schema.isV1Stamp(s, 'Explicit', true)
                how = 'v1_not_validated';
            elseif doValidate
                doc.validate('SchemaCache', obj.resolveSchemaCache());
                how = 'validated';
            else
                how = 'not_validated_by_request';
            end
            id = obj.requireId(s);
            classname = obj.requireDocumentClassField(s, 'class_name');
            classVersion = obj.requireDocumentClassField(s, 'class_version');
            % No session id is stored on the row ([session membership is its
            % own table]): the session index holds it (membershipOnAdd).
            datestamp = obj.requireCreationTimestamp(s);
            bodyText = doc.toJSON();
            bodyHash = did2.database.sqlitedb.computeHash(bodyText);

            if nargin > 3 && replace
                % a new version of a stored document (newVersion): the row
                % keeps its rowid (insertion order), and its sidecar rows
                % are written again from the new body
                for t = {'superclasses', 'depends_on', 'queryable_scalar_elem', 'queryable_array_elem'}
                    mksqlite(obj.dbid, ['DELETE FROM ' t{1} ' WHERE doc_id = ?'], id);
                end
                mksqlite(obj.dbid, ...
                    ['UPDATE documents SET classname = ?, class_version = ?, ' ...
                     'datestamp = ?, body = ?, body_hash = ? WHERE id = ?'], ...
                    classname, classVersion, datestamp, bodyText, bodyHash, id);
            else
                mksqlite(obj.dbid, ...
                    ['INSERT INTO documents(id, classname, class_version, ' ...
                     'datestamp, body, body_hash) ' ...
                     'VALUES(?, ?, ?, ?, ?, ?)'], ...
                    id, classname, classVersion, datestamp, ...
                    bodyText, bodyHash);
            end

            % One statement per table, not per row (insertMany).
            chain = obj.classChainFromStruct(s);
            rows = cell(numel(chain), 2);
            for k = 1:numel(chain)
                rows(k, :) = {id, chain{k}};
            end
            obj.insertMany('INSERT INTO superclasses(doc_id, classname) VALUES', rows);

            deps = obj.dependsOnEntries(s);
            rows = cell(numel(deps), 3);
            for k = 1:numel(deps)
                rows(k, :) = {id, deps{k}.name, deps{k}.document_id};
            end
            obj.insertMany('INSERT OR IGNORE INTO depends_on(doc_id, name, document_id) VALUES', rows);

            % the derived rows this document changes: those recording it or
            % a document it points at (session_id excepted), dropped in the
            % caller's transaction
            targets = cellfun(@(e) char(e.document_id), deps, 'UniformOutput', false);
            names = cellfun(@(e) char(e.name), deps, 'UniformOutput', false);
            if obj.derivedAny
                obj.derivedInvalidate([{char(id)}, reshape(targets(~strcmp(names, 'session_id')), 1, [])]);
            end

            obj.insertScalarRowsFromStruct(id, s);
            obj.insertSidecarRowsFromStruct(id, s);
            % the retracted current versions, which searches leave out
            if isfield(s, 'retracted') && isscalar(s.retracted) && isequal(logical(s.retracted), true)
                mksqlite(obj.dbid, 'INSERT OR IGNORE INTO retracted_ids(id) VALUES(?)', id);
            elseif nargin > 3 && replace
                mksqlite(obj.dbid, 'DELETE FROM retracted_ids WHERE id = ?', id);
            end
        end

        function removeRows(obj, ids)
            % The row deletes of remove, WITHOUT transaction control (the
            % caller owns BEGIN/COMMIT: remove, erase). Their own
            % session_membership rows (and the record of what their
            % derivation read) go by the cascade; the memberships that read
            % them, or the incoming edges of what they pointed at, are
            % recomputed once, at the end.
            nBefore = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM documents');
            nBefore = double(nBefore.n);
            keys = obj.membershipKeys(ids);
            % a version a release lists stays readable as of it: a removed
            % current version that a release names moves to the history
            % ([documents are versioned] (iii): a release is frozen); erase
            % purges it
            vs = did2.database.sqlitedb.versionSQL('d.body');
            j = jsonencode(ids);
            mksqlite(obj.dbid, ['INSERT OR IGNORE INTO document_versions(id, version, classname, ' ...
                'class_version, datestamp, body, body_hash, superseded_at) ' ...
                'SELECT d.id, ' vs ', d.classname, d.class_version, d.datestamp, d.body, ' ...
                'd.body_hash, ? FROM documents d WHERE d.id IN (SELECT value FROM json_each(?)) ' ...
                'AND EXISTS (SELECT 1 FROM release_members r WHERE r.id = d.id AND r.version = ' vs ')'], ...
                did2.database.sqlitedb.utcNow(), j);
            mksqlite(obj.dbid, ['INSERT OR IGNORE INTO version_files(doc_id, version, filename, uid, ' ...
                'location, location_type, ingested) SELECT f.doc_id, ' vs ', f.filename, f.uid, ' ...
                'f.location, f.location_type, f.ingested FROM files f JOIN documents d ON d.id = f.doc_id ' ...
                'WHERE f.doc_id IN (SELECT value FROM json_each(?)) ' ...
                'AND EXISTS (SELECT 1 FROM release_members r WHERE r.id = d.id AND r.version = ' vs ')'], j);
            for k = 1:numel(ids)
                e = mksqlite(obj.dbid, ['SELECT document_id FROM depends_on ' ...
                    'WHERE doc_id = ? AND name <> ''session_id'''], ids{k});
                targets = {};
                if ~isempty(e); targets = cellfun(@char, {e.document_id}, 'UniformOutput', false); end
                obj.derivedInvalidate([ids(k), targets]);
                mksqlite(obj.dbid, 'DELETE FROM documents WHERE id = ?', ids{k});
            end
            if numel(ids) > min(obj.rebuildFraction * nBefore, obj.rebuildCap)
                obj.rebuildMembershipRows();
            else
                obj.updateMembership(keys);
            end
        end

        function deleteUnrecordedBytes(obj, stored)
            % Delete the ingested bytes of each uid in STORED (rows with a
            % `uid` field) that no stored document, and no kept earlier
            % version (version_files), still records.
            for k = 1:numel(stored)
                still = mksqlite(obj.dbid, ...
                    'SELECT 1 AS hit FROM files WHERE uid = ? AND ingested = 1 LIMIT 1', ...
                    stored(k).uid);
                if isempty(still)
                    still = mksqlite(obj.dbid, ...
                        'SELECT 1 AS hit FROM version_files WHERE uid = ? AND ingested = 1 LIMIT 1', ...
                        stored(k).uid);
                end
                if isempty(still)
                    obj.deleteFiles({fullfile(obj.fileDir, char(stored(k).uid))});
                end
            end
        end

        function ensureVersionTables(obj)
            % The version store ([documents are versioned], Jess Haley,
            % 2026-12-18; see VERSIONS in the class help). Created on open as
            % well as on create, so a database written before it gains it;
            % nothing in them is read by any read that existed before them.
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS document_versions (' ...
                'id TEXT NOT NULL, version INTEGER NOT NULL, ' ...
                'classname TEXT NOT NULL, class_version TEXT NOT NULL, ' ...
                'datestamp TEXT NOT NULL, body TEXT NOT NULL, body_hash TEXT NOT NULL, ' ...
                'superseded_at TEXT NOT NULL, ' ...
                'PRIMARY KEY (id, version))']);
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS version_files (' ...
                'doc_id TEXT NOT NULL, version INTEGER NOT NULL, filename TEXT NOT NULL, ' ...
                'uid TEXT NOT NULL, location TEXT NOT NULL, location_type TEXT NOT NULL, ' ...
                'ingested INTEGER NOT NULL, PRIMARY KEY (doc_id, version, filename, uid))']);
            mksqlite(obj.dbid, 'CREATE INDEX IF NOT EXISTS version_files_uid ON version_files(uid)');
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS releases (' ...
                'name TEXT PRIMARY KEY, created_at TEXT NOT NULL, note TEXT, ' ...
                'documents INTEGER NOT NULL)']);
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS release_members (' ...
                'release TEXT NOT NULL REFERENCES releases(name) ON DELETE CASCADE, ' ...
                'id TEXT NOT NULL, version INTEGER NOT NULL, ' ...
                'PRIMARY KEY (release, id))']);
            mksqlite(obj.dbid, 'CREATE INDEX IF NOT EXISTS release_members_id ON release_members(id)');
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS retracted_ids (' ...
                'id TEXT PRIMARY KEY REFERENCES documents(id) ON DELETE CASCADE)']);
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS erasures (' ...
                'id TEXT NOT NULL, erased_at TEXT NOT NULL, reason TEXT NOT NULL, ' ...
                'erased_by TEXT, versions INTEGER NOT NULL, releases INTEGER NOT NULL)']);
            % (note and erased_by are optional: mksqlite binds an empty char as NULL)
            % THE COMMIT LOG ([every write records its provenance], Jess
            % Haley, 2026-12-21): one row per commitBatch that wrote, and one
            % row per version it wrote (the version -> write link)
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS commits (' ...
                'commit_id TEXT PRIMARY KEY, committed_at TEXT NOT NULL, by_ TEXT, ' ...
                'software TEXT, software_version TEXT, input_name TEXT, input_sha256 TEXT, ' ...
                'call TEXT, notes TEXT, versions INTEGER NOT NULL)']);
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS commit_writes (' ...
                'id TEXT NOT NULL, version INTEGER NOT NULL, ' ...
                'commit_id TEXT NOT NULL REFERENCES commits(commit_id), ' ...
                'operation TEXT NOT NULL, PRIMARY KEY (id, version))']);
            mksqlite(obj.dbid, 'CREATE INDEX IF NOT EXISTS commit_writes_commit ON commit_writes(commit_id)');
            % THE INPUT FILES OF A COMMIT ([files belong to the data they
            % hold], [mapping tables travel with the dataset], Jess Haley,
            % 2026-12-27): one row per input file, in the order the write
            % gave them; `kept` 1 when the input store holds its copy. A
            % database whose commit log predates it gains it here, on open,
            % and its commits read their one-file columns as one input
            % (commitRowOf).
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS commit_inputs (' ...
                'commit_id TEXT NOT NULL REFERENCES commits(commit_id), ' ...
                'position INTEGER NOT NULL, name TEXT, sha256 TEXT NOT NULL, path TEXT, ' ...
                'kept INTEGER NOT NULL, PRIMARY KEY (commit_id, position))']);
            mksqlite(obj.dbid, 'CREATE INDEX IF NOT EXISTS commit_inputs_sha256 ON commit_inputs(sha256)');
            % THE STAGED-TERM LIST (did-schema docs/plans/did_v2_writer_spec.md
            % section 10): one row per staged label; database state, not a
            % v2 document
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS staged_terms (' ...
                'label TEXT PRIMARY KEY, definition TEXT NOT NULL, ontology TEXT, node TEXT, ' ...
                'staged_by TEXT, staged_at TEXT NOT NULL, commit_id TEXT, ' ...
                'resolved_node TEXT, resolved_at TEXT, resolved_commit_id TEXT)']);
            % THE STAGED-BINDING LIST ([a staged variable stages its binding],
            % [bindings can be staged], Jess Haley, 2026-12-21): one row per
            % variable (its node, or 'label:<label>' for a staged variable)
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS staged_bindings (' ...
                'variable_key TEXT PRIMARY KEY, variable_node TEXT, variable_name TEXT, ' ...
                'kind TEXT NOT NULL, value_kind TEXT, class_json TEXT, units_json TEXT, ' ...
                'ontologies_json TEXT, staged_by TEXT, staged_at TEXT NOT NULL, commit_id TEXT, ' ...
                'resolved_at TEXT, resolved_commit_id TEXT, field TEXT, values_json TEXT)']);
            % a table made before the fixed-list widening gains its columns
            cols = mksqlite(obj.dbid, 'PRAGMA table_info(staged_bindings)');
            for c = {'field', 'values_json'}
                if ~any(strcmp({cols.name}, c{1}))
                    mksqlite(obj.dbid, ['ALTER TABLE staged_bindings ADD COLUMN ' c{1} ' TEXT']);
                end
            end
            % THE USERS OF A STAGED BINDING ([adding a value to a fixed list
            % is a widening], Jess Haley, 2026-12-21: "a release waits for it
            % like any staged term"): one row per (binding, document) the
            % writer accepted only because of the staged binding, recorded
            % at write time by commitBatch's StagedBindings `documents`
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS staged_binding_uses (' ...
                'variable_key TEXT NOT NULL, id TEXT NOT NULL, commit_id TEXT, ' ...
                'PRIMARY KEY (variable_key, id))']);
        end

        function refusals = stagedTermRefusals(obj, staged, resolved)
            % commitBatch's checks of its StagedTerms and ResolvedTerms
            % against the staged-term list, before anything is written
            refusals = struct('list', {}, 'index', {}, 'id', {}, 'code', {}, 'message', {});
            for k = 1:numel(staged)
                r = mksqlite(obj.dbid, 'SELECT definition FROM staged_terms WHERE label = ?', staged(k).label);
                if ~isempty(r) && ~strcmp(strtrim(char(r(1).definition)), staged(k).definition)
                    refusals(end+1) = did2.database.sqlitedb.batchRefusal('staged', k, staged(k).label, ...
                        MException('did2:database:stagedTermDiffers', ...
                        ['"%s" is already staged here with another definition ("%s"); a staged ' ...
                         'term is written by its label alone, so one label holds one meaning. ' ...
                         'Use that definition, or stage the new meaning under another label.'], ...
                        staged(k).label, strtrim(char(r(1).definition)))); %#ok<AGROW>
                end
            end
            for k = 1:numel(resolved)
                r = mksqlite(obj.dbid, 'SELECT 1 AS hit FROM staged_terms WHERE label = ?', resolved(k).label);
                if isempty(r)
                    refusals(end+1) = did2.database.sqlitedb.batchRefusal('resolved', k, resolved(k).label, ...
                        MException('did2:database:noSuchStagedTerm', ...
                        '"%s" is not on this database''s staged-term list.', resolved(k).label)); %#ok<AGROW>
                end
            end
        end

        function writeStagedTerms(obj, staged, resolved, by, commitId)
            % the staged-term list rows of one commitBatch, inside its
            % transaction (checked by stagedTermRefusals first)
            at = did2.database.sqlitedb.utcNow();
            for k = 1:numel(staged)
                t = staged(k);
                r = mksqlite(obj.dbid, 'SELECT resolved_node FROM staged_terms WHERE label = ?', t.label);
                if isempty(r)
                    mksqlite(obj.dbid, ['INSERT INTO staged_terms(label, definition, ontology, node, ' ...
                        'staged_by, staged_at, commit_id) VALUES(?, ?, ?, ?, ?, ?, ?)'], ...
                        t.label, t.definition, t.ontology, t.node, char(by), at, char(commitId));
                elseif ~isempty(did2.database.sqlitedb.fieldOr(r(1), 'resolved_node', ''))
                    % staged again after it was resolved: open again
                    mksqlite(obj.dbid, ['UPDATE staged_terms SET resolved_node = NULL, ' ...
                        'resolved_at = NULL, resolved_commit_id = NULL WHERE label = ?'], t.label);
                end
            end
            for k = 1:numel(resolved)
                mksqlite(obj.dbid, ['UPDATE staged_terms SET resolved_node = ?, resolved_at = ?, ' ...
                    'resolved_commit_id = ? WHERE label = ?'], resolved(k).node, at, ...
                    char(commitId), resolved(k).label);
                % a staged variable's binding follows its label to the node
                mksqlite(obj.dbid, ['UPDATE staged_bindings SET variable_key = ?, variable_node = ? ' ...
                    'WHERE variable_key = ?'], resolved(k).node, resolved(k).node, ...
                    ['label:' resolved(k).label]);
                % and so do its users (a pair already under the node is kept once)
                mksqlite(obj.dbid, ['UPDATE OR IGNORE staged_binding_uses SET variable_key = ? ' ...
                    'WHERE variable_key = ?'], resolved(k).node, ['label:' resolved(k).label]);
                mksqlite(obj.dbid, 'DELETE FROM staged_binding_uses WHERE variable_key = ?', ...
                    ['label:' resolved(k).label]);
            end
            if ~isempty(resolved)
                obj.resolveStagedBindingTerms(resolved);
            end
        end

        function resolveStagedBindingTerms(obj, resolved)
            % a staged value or source unit a binding lists by its label
            % ({node: '', name: <label>}) takes the node RESOLVED gives the
            % label, so the staged-binding list names registered terms
            % from then on (inside commitBatch's transaction)
            rows = mksqlite(obj.dbid, ['SELECT variable_key, units_json, values_json ' ...
                'FROM staged_bindings ORDER BY rowid']);
            for k = 1:numel(rows)
                key = char(rows(k).variable_key);
                cols = {'units_json', 'values_json'};
                for c = 1:numel(cols)
                    txt = char(did2.database.sqlitedb.fieldOr(rows(k), cols{c}, ''));
                    list = did2.database.sqlitedb.jsonList(txt);
                    changed = false;
                    for m = 1:numel(list)
                        t = list{m};
                        if ~isstruct(t) || ~isfield(t, 'node') || ~isfield(t, 'name') || ...
                                ~isempty(strtrim(char(t.node)))
                            continue;
                        end
                        at = find(strcmp({resolved.label}, strtrim(char(t.name))), 1);
                        if ~isempty(at)
                            list{m} = struct('node', resolved(at).node, 'name', char(t.name));
                            changed = true;
                        end
                    end
                    if changed
                        mksqlite(obj.dbid, ['UPDATE staged_bindings SET ' cols{c} ...
                            ' = ? WHERE variable_key = ?'], ...
                            did2.database.sqlitedb.listJson(list), key);
                    end
                end
            end
        end

        function scope = stagedScopeFor(obj, staged, bindings)
            % the did2.schema.stagedScope of one commitBatch: the open lists
            % and what the batch stages
            labels = reshape({staged.label}, 1, []);
            r = mksqlite(obj.dbid, 'SELECT label FROM staged_terms WHERE resolved_node IS NULL');
            for k = 1:numel(r)
                labels{end+1} = char(r(k).label); %#ok<AGROW>
            end
            b = struct('variable', {}, 'units', {});
            stored = obj.stagedBindings();
            for k = 1:numel(stored.bindings)
                if isempty(stored.bindings(k).resolved_at)
                    b(end+1) = struct('variable', stored.bindings(k).variable, ...
                        'units', {stored.bindings(k).units}); %#ok<AGROW>
                end
            end
            for k = 1:numel(bindings)
                b(end+1) = struct('variable', bindings(k).variable, 'units', {bindings(k).units}); %#ok<AGROW>
            end
            vals = {};
            for k = 1:numel(stored.bindings)
                if isempty(stored.bindings(k).resolved_at)
                    vals = [vals, stored.bindings(k).values]; %#ok<AGROW>
                end
            end
            for k = 1:numel(bindings)
                vals = [vals, bindings(k).values]; %#ok<AGROW>
            end
            scope = struct('labels', {unique(labels, 'stable')}, 'bindings', b, 'values', {vals});
        end

        function refusals = stagedBindingRefusals(obj, bindings)
            % a staged binding's value kind must agree with the one already
            % staged for its variable
            refusals = struct('list', {}, 'index', {}, 'id', {}, 'code', {}, 'message', {});
            for k = 1:numel(bindings)
                key = did2.database.sqlitedb.bindingKey(bindings(k).variable, bindings(k).field);
                r = mksqlite(obj.dbid, 'SELECT value_kind FROM staged_bindings WHERE variable_key = ?', key);
                if ~isempty(r) && ~isempty(bindings(k).value_kind) ...
                        && ~strcmp(char(r(1).value_kind), bindings(k).value_kind)
                    refusals(end+1) = did2.database.sqlitedb.batchRefusal('binding', k, key, ...
                        MException('did2:database:stagedBindingDiffers', ...
                        ['The binding staged here for "%s" takes value kind "%s", not "%s"; a ' ...
                         'variable takes one value kind.'], key, char(r(1).value_kind), ...
                        bindings(k).value_kind)); %#ok<AGROW>
                end
            end
        end

        function refusals = bindingUserRefusals(obj, bindings, batchIds)
            % each user a StagedBindings entry names is a document this
            % batch writes, or one already stored
            refusals = struct('list', {}, 'index', {}, 'id', {}, 'code', {}, 'message', {});
            for k = 1:numel(bindings)
                for m = 1:numel(bindings(k).documents)
                    id = bindings(k).documents{m};
                    if any(strcmp(batchIds, id)) || obj.has(id)
                        continue;
                    end
                    refusals(end+1) = did2.database.sqlitedb.batchRefusal('binding', k, id, ...
                        MException('did2:database:noSuchBindingUser', ...
                        ['The staged binding for "%s" names document "%s" as a user, but this ' ...
                         'batch writes no such document and none is stored.'], ...
                        did2.database.sqlitedb.bindingKey(bindings(k).variable, bindings(k).field), ...
                        id)); %#ok<AGROW>
                end
            end
        end

        function refusals = resolvedBindingRefusals(obj, resolvedBindings, bindings, resolved)
            % each ResolvedBindings entry names a binding on the list: one
            % stored, one this batch stages, or a staged variable's binding
            % under the node a ResolvedTerms entry of this batch gives it
            refusals = struct('list', {}, 'index', {}, 'id', {}, 'code', {}, 'message', {});
            known = {};
            for k = 1:numel(bindings)
                known{end+1} = did2.database.sqlitedb.bindingKey(bindings(k).variable, bindings(k).field); %#ok<AGROW>
            end
            for k = 1:numel(resolved)
                r = mksqlite(obj.dbid, 'SELECT 1 AS hit FROM staged_bindings WHERE variable_key = ?', ...
                    ['label:' resolved(k).label]);
                if ~isempty(r) || any(strcmp(known, ['label:' resolved(k).label]))
                    known{end+1} = resolved(k).node; %#ok<AGROW>
                end
            end
            for k = 1:numel(resolvedBindings)
                key = resolvedBindings(k).key;
                if any(strcmp(known, key))
                    continue;
                end
                r = mksqlite(obj.dbid, 'SELECT 1 AS hit FROM staged_bindings WHERE variable_key = ?', key);
                if isempty(r)
                    refusals(end+1) = did2.database.sqlitedb.batchRefusal('resolvedBinding', k, key, ...
                        MException('did2:database:noSuchStagedBinding', ...
                        '"%s" is not on this database''s staged-binding list.', key)); %#ok<AGROW>
                end
            end
        end

        function writeStagedBindings(obj, bindings, by, commitId)
            % the staged-binding list rows of one commitBatch, inside its
            % transaction: a new variable gets a row; a staged one gains the
            % directions, units and ontologies it did not list (and is open
            % again if it had been resolved)
            at = did2.database.sqlitedb.utcNow();
            enc = @(x) did2.database.sqlitedb.listJson(x);
            for k = 1:numel(bindings)
                b = bindings(k);
                key = did2.database.sqlitedb.bindingKey(b.variable, b.field);
                r = mksqlite(obj.dbid, ['SELECT class_json, units_json, ontologies_json, value_kind, ' ...
                    'field, values_json FROM staged_bindings WHERE variable_key = ?'], key);
                if isempty(r)
                    mksqlite(obj.dbid, ['INSERT INTO staged_bindings(variable_key, variable_node, ' ...
                        'variable_name, kind, value_kind, class_json, units_json, ontologies_json, ' ...
                        'staged_by, staged_at, commit_id, field, values_json) ' ...
                        'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'], ...
                        key, char(b.variable.node), char(b.variable.name), b.kind, b.value_kind, ...
                        enc(b.class), enc(b.units), enc(b.ontologies), char(by), at, char(commitId), ...
                        b.field, enc(b.values));
                    obj.writeBindingUsers(key, b.documents, commitId);
                    continue;
                end
                old = did2.database.sqlitedb.decodeBindingRow(r(1));
                cls = unique([old.class, b.class], 'stable');
                ont = unique([old.ontologies, b.ontologies], 'stable');
                units = old.units;
                for m = 1:numel(b.units)
                    if ~did2.database.sqlitedb.hasTerm(units, b.units{m})
                        units{end+1} = b.units{m}; %#ok<AGROW>
                    end
                end
                vals = old.values;
                for m = 1:numel(b.values)
                    if ~did2.database.sqlitedb.hasTerm(vals, b.values{m})
                        vals{end+1} = b.values{m}; %#ok<AGROW>
                    end
                end
                vk = old.value_kind;
                if isempty(vk)
                    vk = b.value_kind;
                end
                mksqlite(obj.dbid, ['UPDATE staged_bindings SET value_kind = ?, class_json = ?, ' ...
                    'units_json = ?, ontologies_json = ?, values_json = ?, resolved_at = NULL, ' ...
                    'resolved_commit_id = NULL WHERE variable_key = ?'], vk, enc(cls), enc(units), ...
                    enc(ont), enc(vals), key);
                obj.writeBindingUsers(key, b.documents, commitId);
            end
        end

        function writeBindingUsers(obj, key, ids, commitId)
            % the (binding, document) pairs of one StagedBindings entry,
            % inside commitBatch's transaction; a pair already recorded is
            % kept once (with the commit that first recorded it)
            for m = 1:numel(ids)
                mksqlite(obj.dbid, ['INSERT OR IGNORE INTO staged_binding_uses(variable_key, id, ' ...
                    'commit_id) VALUES(?, ?, ?)'], key, ids{m}, char(commitId));
            end
        end

        function writeResolvedBindings(obj, resolvedBindings, commitId)
            % commitBatch's ResolvedBindings, inside its transaction (checked
            % by resolvedBindingRefusals first, and written after
            % writeStagedTerms, so a key re-keyed from a label is found)
            at = did2.database.sqlitedb.utcNow();
            for k = 1:numel(resolvedBindings)
                mksqlite(obj.dbid, ['UPDATE staged_bindings SET resolved_at = ?, ' ...
                    'resolved_commit_id = ? WHERE variable_key = ?'], at, char(commitId), ...
                    resolvedBindings(k).key);
            end
        end

        function commitId = logCommit(obj, prov, written)
            % the commit log rows of one commitBatch, inside its transaction
            % ('' and nothing written when the batch wrote no version)
            commitId = '';
            if isempty(written)
                return;
            end
            commitId = char(did.ido.unique_id());
            mksqlite(obj.dbid, ['INSERT INTO commits(commit_id, committed_at, by_, software, ' ...
                'software_version, input_name, input_sha256, call, notes, versions) ' ...
                'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'], commitId, ...
                did2.database.sqlitedb.utcNow(), prov.by, prov.software, ...
                prov.software_version, prov.input_name, prov.input_sha256, prov.call, ...
                prov.notes, numel(written));
            for k = 1:numel(written)
                mksqlite(obj.dbid, ['INSERT INTO commit_writes(id, version, commit_id, operation) ' ...
                    'VALUES(?, ?, ?, ?)'], written(k).id, written(k).version, commitId, ...
                    written(k).operation);
            end
            for k = 1:numel(prov.inputs)
                in = prov.inputs(k);
                mksqlite(obj.dbid, ['INSERT INTO commit_inputs(commit_id, position, name, ' ...
                    'sha256, path, kept) VALUES(?, ?, ?, ?, ?, ?)'], commitId, k, in.name, ...
                    in.sha256, in.path, double(in.copy));
            end
        end

        function [newlyKept, refusals] = keepInputs(obj, inputs)
            % commitBatch's input store ([mapping tables travel with the
            % dataset], Jess Haley, 2026-12-27): every input with `copy`
            % true is checked against its SHA-256 and kept at
            % inputDir/<sha256>. The bytes are copied to a temporary name in
            % inputDir, hashed there, and only then renamed into place, so a
            % failed or interrupted copy never leaves a file under a hash it
            % does not have. A copy already stored with the same bytes is
            % shared. NEWLYKEPT lists the files this call created (the
            % caller deletes them if its transaction rolls back); REFUSALS
            % are commitBatch refusals (list 'input', the input's position),
            % and when there is any, every file this call created is deleted
            % again and NEWLYKEPT is empty.
            newlyKept = {};
            refusals = struct('list', {}, 'index', {}, 'id', {}, 'code', {}, 'message', {});
            for k = 1:numel(inputs)
                in = inputs(k);
                if ~in.copy
                    continue;
                end
                try
                    if isempty(in.path) || ~isfile(in.path)
                        error('did2:database:inputSourceMissing', ...
                            ['Input %d (%s) asks the database to keep a copy, but there is no ' ...
                             'file at "%s".'], k, in.name, in.path);
                    end
                    h = did2.database.sqlitedb.fileSha256(in.path);
                    if ~strcmp(h, in.sha256)
                        error('did2:database:inputHashDiffers', ...
                            ['Input %d (%s) gives SHA-256 %s, but the bytes of "%s" hash to %s: ' ...
                             'a copy is kept only under the hash of its bytes.'], ...
                            k, in.name, in.sha256, in.path, h);
                    end
                    dest = fullfile(obj.inputDir, in.sha256);
                    if isfile(dest)
                        if ~strcmp(did2.database.sqlitedb.fileSha256(dest), in.sha256)
                            error('did2:database:inputStoreDiffers', ...
                                ['Input %d (%s): the input store already holds %s, and its ' ...
                                 'bytes do not hash to that name.'], k, in.name, dest);
                        end
                        continue;   % kept already: shared
                    end
                    if ~isfolder(obj.inputDir)
                        mkdir(obj.inputDir);
                    end
                    tmp = fullfile(obj.inputDir, ['.partial_' in.sha256 '_' char(did.ido.unique_id())]);
                    [ok, msg] = copyfile(in.path, tmp, 'f');
                    if ~ok
                        obj.deleteFiles({tmp});
                        error('did2:database:inputCopyFailed', ...
                            'Could not copy input %d (%s) into %s: %s', k, in.name, obj.inputDir, msg);
                    end
                    if ~strcmp(did2.database.sqlitedb.fileSha256(tmp), in.sha256)
                        obj.deleteFiles({tmp});
                        error('did2:database:inputHashDiffers', ...
                            ['Input %d (%s): the copy of "%s" does not hash to %s (the file ' ...
                             'changed while it was copied).'], k, in.name, in.path, in.sha256);
                    end
                    [ok, msg] = movefile(tmp, dest, 'f');
                    if ~ok
                        obj.deleteFiles({tmp});
                        error('did2:database:inputCopyFailed', ...
                            'Could not store input %d (%s) as %s: %s', k, in.name, dest, msg);
                    end
                    newlyKept{end+1} = dest; %#ok<AGROW>
                catch err
                    refusals(end+1) = did2.database.sqlitedb.batchRefusal('input', k, '', err); %#ok<AGROW>
                end
            end
            if ~isempty(refusals)
                obj.deleteFiles(newlyKept);
                newlyKept = {};
            end
        end

        function row = commitRowOf(obj, r)
            % one `commits` row as commits() returns it, with its writes
            txt = @(x) char(did2.database.sqlitedb.fieldOr(r, x, ''));
            w = mksqlite(obj.dbid, ['SELECT id, version, operation FROM commit_writes ' ...
                'WHERE commit_id = ? ORDER BY rowid ASC'], char(r.commit_id));
            written = struct('id', {}, 'version', {}, 'operation', {});
            for k = 1:numel(w)
                written(end+1) = struct('id', char(w(k).id), 'version', double(w(k).version), ...
                    'operation', char(w(k).operation)); %#ok<AGROW>
            end
            ins = mksqlite(obj.dbid, ['SELECT name, sha256, path, kept FROM commit_inputs ' ...
                'WHERE commit_id = ? ORDER BY position ASC'], char(r.commit_id));
            inputs = did2.database.sqlitedb.emptyInputRows();
            for k = 1:numel(ins)
                inputs(end+1) = struct('name', char(did2.database.sqlitedb.fieldOr(ins(k), 'name', '')), ...
                    'sha256', char(ins(k).sha256), ...
                    'path', char(did2.database.sqlitedb.fieldOr(ins(k), 'path', '')), ...
                    'copy', logical(ins(k).kept)); %#ok<AGROW>
            end
            if isempty(inputs) && (~isempty(txt('input_name')) || ~isempty(txt('input_sha256')))
                % a commit written before the input list: its one-file
                % columns, as a list of one (its path was not recorded)
                inputs = struct('name', txt('input_name'), 'sha256', txt('input_sha256'), ...
                    'path', '', 'copy', false);
            end
            row = struct('commit_id', txt('commit_id'), 'committed_at', txt('committed_at'), ...
                'by', txt('by_'), 'software', txt('software'), ...
                'software_version', txt('software_version'), 'input_name', txt('input_name'), ...
                'input_sha256', txt('input_sha256'), 'call', txt('call'), 'notes', txt('notes'), ...
                'versions', double(r.versions), 'written', written, 'inputs', inputs);
        end

        function requireRelease(obj, release)
            % did2:database:noSuchRelease unless a release RELEASE exists
            if isempty(mksqlite(obj.dbid, 'SELECT 1 AS hit FROM releases WHERE name = ?', char(release)))
                error('did2:database:noSuchRelease', 'No release named "%s".', char(release));
            end
        end

        function [v, retracted, row] = currentRow(obj, id)
            % The stored current row of ID (body, hash, class, datestamp), its
            % version (1 when the body states none) and whether that version
            % is a retraction; ROW empty when no document ID is stored.
            row = mksqlite(obj.dbid, ['SELECT body, body_hash, classname, class_version, ' ...
                'datestamp, ' did2.database.sqlitedb.versionSQL('body') ' AS v, ' ...
                'COALESCE(json_extract(body, ''$.retracted''), 0) AS r ' ...
                'FROM documents WHERE id = ?'], id);
            v = NaN;
            retracted = false;
            if ~isempty(row)
                v = double(row(1).v);
                retracted = logical(double(row(1).r));
            end
        end

        function newVersion(obj, id, s, opts)
            % The write shared by update and retract: S (the new body as a
            % struct, with its version fields already stamped) replaces the
            % current row of ID, whose row (and file records) move to the
            % history, in ONE transaction. OPTS.Validate as add's.
            newDoc = did2.document(s);
            plan = obj.ingestPlan({newDoc});
            newlyCopied = obj.copyIngested(plan);
            mksqlite(obj.dbid, 'BEGIN');
            try
                obj.versionRows(id, newDoc, plan, opts.Validate);
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                obj.deleteFiles(newlyCopied);
                rethrow(err);
            end
            obj.deleteIngestedOriginals(plan);
        end

        function versionRows(obj, id, newDoc, plan, doValidate)
            % The row-level writes of one new version, WITHOUT transaction
            % control (the caller owns BEGIN/COMMIT: newVersion for one,
            % commitBatch for a batch): the current row of ID and its file
            % records move to the history, and NEWDOC (its version fields
            % stamped) takes its place. PLAN is ingestPlan({NEWDOC}).
            [vCur, ~, cur] = obj.currentRow(id);
            mksqlite(obj.dbid, ['INSERT INTO document_versions(id, version, classname, ' ...
                'class_version, datestamp, body, body_hash, superseded_at) ' ...
                'VALUES(?, ?, ?, ?, ?, ?, ?, ?)'], id, vCur, char(cur(1).classname), ...
                char(cur(1).class_version), char(cur(1).datestamp), char(cur(1).body), ...
                char(cur(1).body_hash), did2.database.sqlitedb.utcNow());
            mksqlite(obj.dbid, ['INSERT INTO version_files(doc_id, version, filename, uid, ' ...
                'location, location_type, ingested) SELECT doc_id, ?, filename, uid, ' ...
                'location, location_type, ingested FROM files WHERE doc_id = ?'], vCur, id);
            before = obj.edgeTargetsOf({id});
            beforeChild = obj.edgeTargetsOf({id}, 'child_id');
            any_ = mksqlite(obj.dbid, 'SELECT EXISTS(SELECT 1 FROM derived_rows) AS e');
            obj.derivedAny = logical(any_.e);
            if obj.derivedAny
                e = mksqlite(obj.dbid, ['SELECT document_id FROM depends_on ' ...
                    'WHERE doc_id = ? AND name <> ''session_id'''], id);
                targets = {};
                if ~isempty(e); targets = cellfun(@char, {e.document_id}, 'UniformOutput', false); end
                obj.derivedInvalidate([{id}, targets]);
            end
            mksqlite(obj.dbid, 'DELETE FROM files WHERE doc_id = ?', id);
            obj.insertRows(newDoc, doValidate, true);
            obj.insertFileRows(plan);
            after = obj.edgeTargetsOf({id});
            afterChild = obj.edgeTargetsOf({id}, 'child_id');
            obj.updateMembership([{id}, strcat('in:', unique([before, after])), ...
                strcat('child:', unique([beforeChild, afterChild]))]);
            obj.presentClassMap = [];
            obj.writesSinceCounts = obj.writesSinceCounts + 1;
        end

        function deleteIngestedOriginals(~, plan)
            % Only once the documents are stored: delete_original.
            for k = 1:numel(plan)
                if plan(k).ingest && plan(k).deleteOriginal && isfile(plan(k).location)
                    delete(plan(k).location);
                end
            end
        end

        function [s, id] = checkedUpdateBody(obj, doc, basedOn, reason, by)
            % update's checks and the body of its new version (shared with
            % commitBatch): checkVersionedWrite, then a v2 document of the
            % stored class; S is DOC's body with `retracted` dropped and the
            % version fields of version N+1 stamped
            [id, vCur, sCur] = obj.checkVersionedWrite(doc, basedOn, reason, 'An update', false);
            s = doc.toStruct();
            if did2.schema.isV1Stamp(s, 'Explicit', true)
                error('did2:database:v1NotVersioned', ...
                    'The new version of "%s" is a did_v1 document; only v2 documents are versioned.', id);
            end
            if ~strcmp(char(did2.document(s).className()), char(did2.document(sCur).className()))
                error('did2:database:classChanged', ...
                    ['The new version of "%s" is a %s; the stored document is a %s. A ' ...
                     'version keeps its class.'], id, did2.document(s).className(), ...
                    did2.document(sCur).className());
            end
            if isfield(s, 'retracted'); s = rmfield(s, 'retracted'); end
            s = did2.database.sqlitedb.stampVersion(s, vCur + 1, reason, by);
        end

        function [id, vCur, s] = checkVersionedWrite(obj, target, basedOn, reason, what, refuseRetracted)
            % The checks update and retract share, before anything is
            % written: a stored v2 document, based on its current version
            % (optimistic concurrency), not retracted, with a reason.
            obj.ensureConnection();
            id = obj.coerceId(target);
            if isnan(basedOn)
                error('did2:database:noBasedOn', ...
                    ['%s of "%s" must name the version it is based on (''BasedOn''): ' ...
                     'a write is refused unless it is based on the current version.'], what, id);
            end
            if isempty(strtrim(char(reason)))
                error('did2:database:noReason', '%s of "%s" needs a reason.', what, id);
            end
            [vCur, retracted, cur] = obj.currentRow(id);
            if isempty(cur)
                error('did2:database:missingDocument', 'No document with id "%s".', id);
            end
            s = did2.document.fromJSON(char(cur(1).body), ...
                'SchemaCache', obj.resolveSchemaCache()).documentProperties;
            if did2.schema.isV1Stamp(s, 'Explicit', true)
                error('did2:database:v1NotVersioned', ...
                    ['Document "%s" is a carried did_v1 document; only v2 documents are ' ...
                     'versioned.'], id);
            end
            if basedOn ~= vCur
                error('did2:database:staleVersion', ...
                    ['%s of "%s" is based on version %d, but the current version is %d: ' ...
                     'read the current version and write again.'], what, id, basedOn, vCur);
            end
            if retracted && refuseRetracted
                error('did2:database:retracted', ...
                    'Document "%s" is already retracted (version %d).', id, vCur);
            end
        end

        function ensureDerivedTables(obj)
            % The derived-row store (see derivedPut). Created on open as well
            % as on create, so a database written before it gains it.
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS derived_rows (' ...
                'rid INTEGER PRIMARY KEY, namespace TEXT NOT NULL, scope TEXT NOT NULL, ' ...
                'key TEXT NOT NULL, value TEXT, schema_version TEXT, ' ...
                'UNIQUE(namespace, scope, key))']);
            % each recorded id points at its row ([session membership is its
            % own table], Jess Haley, 2026-12-01: "`derived_deps` a foreign
            % key to its row"), so a dropped row takes its ids with it
            obj.migrateDerivedDepsForeignKey();
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS derived_deps (' ...
                obj.derivedDepsColumnsSQL() ')']);
            mksqlite(obj.dbid, 'CREATE INDEX IF NOT EXISTS derived_deps_doc ON derived_deps(doc_id)');
            mksqlite(obj.dbid, 'CREATE INDEX IF NOT EXISTS derived_deps_rid ON derived_deps(rid)');
        end

        function sql = derivedDepsColumnsSQL(~)
            sql = ['rid INTEGER NOT NULL REFERENCES derived_rows(rid) ON DELETE CASCADE, ' ...
                'doc_id TEXT NOT NULL'];
        end

        function migrateDerivedDepsForeignKey(obj)
            % A derived_deps table written before the foreign key (no
            % REFERENCES) is rebuilt with it, once, as depends_on was
            % (migrateDependsOnKeyForRepeatedEdges). Its rows whose row is
            % gone are recorded ids of nothing and are not copied.
            row = mksqlite(obj.dbid, ...
                'SELECT sql FROM sqlite_master WHERE type = ''table'' AND name = ''derived_deps''');
            if isempty(row) || contains(row(1).sql, 'REFERENCES derived_rows')
                return;
            end
            mksqlite(obj.dbid, 'BEGIN');
            try
                mksqlite(obj.dbid, 'ALTER TABLE derived_deps RENAME TO derived_deps_old');
                mksqlite(obj.dbid, 'DROP INDEX IF EXISTS derived_deps_doc');
                mksqlite(obj.dbid, 'DROP INDEX IF EXISTS derived_deps_rid');
                mksqlite(obj.dbid, ['CREATE TABLE derived_deps (' obj.derivedDepsColumnsSQL() ')']);
                mksqlite(obj.dbid, ['INSERT INTO derived_deps(rid, doc_id) SELECT o.rid, o.doc_id ' ...
                    'FROM derived_deps_old o WHERE o.rid IN (SELECT rid FROM derived_rows) ' ...
                    'ORDER BY o.rowid']);
                mksqlite(obj.dbid, 'DROP TABLE derived_deps_old');
                mksqlite(obj.dbid, 'COMMIT');
            catch err
                try mksqlite(obj.dbid, 'ROLLBACK'); catch, end
                rethrow(err);
            end
        end

        % ---- the session index (see "THE SESSION INDEX" in the class help) ----

        function ensureSessionMembership(obj)
            % Create the session index and the record of what each
            % derivation read (on create, and on opening a database written
            % before them), and rebuild the index when it is new, was built
            % in another mode (the switch window's 'session_id'), was left
            % stale, or was not written by the incremental upkeep: an index
            % written before
            % it has no dependency rows, and one written by it records the
            % last rowid it saw (session_membership_at).
            existed = ~isempty(mksqlite(obj.dbid, ['SELECT name FROM sqlite_master ' ...
                'WHERE type = ''table'' AND name = ''session_membership''']));
            if ~existed
                mksqlite(obj.dbid, ['CREATE TABLE session_membership (' ...
                    'session_id TEXT NOT NULL, ' ...
                    'document_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE, ' ...
                    'via TEXT NOT NULL, ' ...
                    'PRIMARY KEY (session_id, document_id, via))']);
                mksqlite(obj.dbid, ['CREATE INDEX session_membership_document_id ' ...
                    'ON session_membership(document_id)']);
            end
            % what each document's derivation read: an id, or 'in:<id>'
            % (deriveSessionMembership's DEPS); a reader's rows go with it
            mksqlite(obj.dbid, ['CREATE TABLE IF NOT EXISTS session_membership_deps (' ...
                'document_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE, ' ...
                'dep TEXT NOT NULL, PRIMARY KEY (document_id, dep))']);
            mksqlite(obj.dbid, ['CREATE INDEX IF NOT EXISTS session_membership_deps_dep ' ...
                'ON session_membership_deps(dep)']);
            % the experimental units (THE MEMBERSHIP CACHE in the class
            % help): each document's direct epochs and studies; an index
            % written before it is rebuilt, which fills it
            unitsExisted = ~isempty(mksqlite(obj.dbid, ['SELECT name FROM sqlite_master ' ...
                'WHERE type = ''table'' AND name = ''unit_membership''']));
            if ~unitsExisted
                mksqlite(obj.dbid, ['CREATE TABLE unit_membership (' ...
                    'unit_id TEXT NOT NULL, ' ...
                    'document_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE, ' ...
                    'via TEXT NOT NULL, ' ...
                    'PRIMARY KEY (unit_id, document_id, via))']);
                mksqlite(obj.dbid, ['CREATE INDEX unit_membership_document_id ' ...
                    'ON unit_membership(document_id)']);
            end
            % the upkeep asks which documents point at a document
            mksqlite(obj.dbid, ['CREATE INDEX IF NOT EXISTS depends_on_document_id ' ...
                'ON depends_on(document_id)']);
            stored = obj.readMeta('session_membership_mode');
            stale = strcmp(obj.readMeta('session_membership_stale'), '1');
            current = existed && unitsExisted && strcmp(stored, obj.sessionMembershipMode()) && ~stale ...
                && strcmp(obj.readMeta('session_membership_upkeep'), 'incremental') ...
                && strcmp(obj.readMeta('session_membership_at'), obj.lastRowidText());
            if ~current
                obj.rebuildSessionMembership();
            end
        end

        function derivation = rebuildMembershipRows(obj)
            % the whole index, rebuilt (the caller owns the transaction)
            % the documents whose sessions this rebuild changes drop the
            % derived rows that read them (MEMBERSHIP CHANGES DROP DERIVED
            % ROWS, membershipChanged): the sessions as they were
            keepOld = obj.hasDerivedRows();
            if keepOld
                mksqlite(obj.dbid, 'DROP TABLE IF EXISTS temp.membership_before');
                mksqlite(obj.dbid, ['CREATE TEMP TABLE membership_before AS ' ...
                    'SELECT DISTINCT document_id, session_id FROM session_membership ' ...
                    'UNION SELECT DISTINCT document_id, unit_id FROM unit_membership']);
            end
            mksqlite(obj.dbid, 'DELETE FROM session_membership');
            mksqlite(obj.dbid, 'DELETE FROM session_membership_deps');
            mksqlite(obj.dbid, 'DELETE FROM unit_membership');
            [rows, derivation, deps, units] = did2.database.deriveSessionMembership( ...
                obj.membershipFacts(), obj.passesMap(), [], true, obj.placementRules());
            obj.writeMembership(rows, deps, units);
            mksqlite(obj.dbid, 'INSERT OR REPLACE INTO meta(key, value) VALUES(?, ?)', ...
                'session_membership_mode', obj.sessionMembershipMode());
            mksqlite(obj.dbid, 'INSERT OR REPLACE INTO meta(key, value) VALUES(?, ?)', ...
                'session_membership_stale', '0');
            mksqlite(obj.dbid, 'INSERT OR REPLACE INTO meta(key, value) VALUES(?, ?)', ...
                'session_membership_upkeep', 'incremental');
            obj.noteMembershipUpkeep();
            if keepOld
                % (A EXCEPT B) UNION (B EXCEPT A), each a subquery: SQLite's
                % compound operators are left-associative
                now = ['SELECT document_id, session_id FROM session_membership ' ...
                    'UNION SELECT document_id, unit_id FROM unit_membership'];
                c = mksqlite(obj.dbid, ['SELECT document_id AS d FROM (' ...
                    'SELECT document_id, session_id FROM temp.membership_before EXCEPT ' ...
                    'SELECT * FROM (' now ')) ' ...
                    'UNION SELECT document_id AS d FROM (' ...
                    'SELECT * FROM (' now ') EXCEPT ' ...
                    'SELECT document_id, session_id FROM temp.membership_before)']);
                mksqlite(obj.dbid, 'DROP TABLE IF EXISTS temp.membership_before');
                obj.membershipChanged(did2.database.sqlitedb.textColumn(c, 'd'));
            end
            obj.membershipUpkeep.full = obj.membershipUpkeep.full + 1;
        end

        function writeMembership(obj, rows, deps, units)
            obj.insertMany(['INSERT OR IGNORE INTO session_membership' ...
                '(session_id, document_id, via) VALUES'], ...
                [rows.session_id, rows.document_id, rows.via]);
            obj.insertMany(['INSERT OR IGNORE INTO session_membership_deps' ...
                '(document_id, dep) VALUES'], [deps.document_id, deps.dep]);
            obj.insertMany(['INSERT OR IGNORE INTO unit_membership' ...
                '(unit_id, document_id, via) VALUES'], ...
                [units.unit_id, units.document_id, units.via]);
        end

        function t = lastRowidText(obj)
            r = mksqlite(obj.dbid, 'SELECT IFNULL(MAX(rowid), 0) AS m FROM documents');
            t = sprintf('%d', round(double(r(1).m)));
        end

        function noteMembershipUpkeep(obj)
            % the last rowid the stated index has seen: an add by code that
            % does not keep the index is found on open
            mksqlite(obj.dbid, 'INSERT OR REPLACE INTO meta(key, value) VALUES(?, ?)', ...
                'session_membership_at', obj.lastRowidText());
        end

        function membershipOnAdd(obj, ids)
            % add's upkeep of the index, in add's transaction: the
            % memberships the added documents can change are recomputed
            % (updateMembership), or the index is rebuilt when the add holds
            % more than 1% of the database.
            ids = ids(~cellfun(@isempty, ids));
            if isempty(ids)
                return;
            end
            % [the session index rebuilds past 1% of an add] (Jess Haley,
            % 2026-12-03): an add holding more than 1% of the database,
            % counted after the add, rebuilds it in full
            n = mksqlite(obj.dbid, 'SELECT COUNT(*) AS n FROM documents');
            if numel(ids) > obj.rebuildFraction * double(n.n)
                obj.rebuildMembershipRows();
            else
                obj.updateMembership(obj.membershipKeys(ids));
            end
        end

        function keys = membershipKeys(obj, ids)
            % the upkeep keys of an add or remove of IDS: the ids, 'in:<id>'
            % for every document they point at, and 'child:<id>' for every
            % document they name as a relation's child (a session reads
            % only these of its incoming edges: the `isPartOf` that puts it
            % in a study, THE MEMBERSHIP CACHE)
            keys = [ids, strcat('in:', obj.edgeTargetsOf(ids)), ...
                strcat('child:', obj.edgeTargetsOf(ids, 'child_id'))];
        end

        function report = updateMembership(obj, keys)
            % The incremental upkeep of the stated index ([the session index
            % is updated incrementally]); the caller owns the transaction.
            % KEYS are the added or removed ids and 'in:<id>' for each
            % document they point at. The documents to recompute (AFFECTED)
            % are the stored ones among KEYS and every document whose
            % recorded reads name one of them, transitively. They are
            % derived again over a REGION of documents that holds everything
            % their derivation reads, the others given their stored sessions
            % (PRESET): the region starts with what they read last time and
            % their neighbours by edge, and is widened until every id the
            % derivation read, and every document pointing at an 'in:' id it
            % read, is in it. (Whether to rebuild the whole index instead is
            % decided by the caller, add or remove, from the batch size.)
            %
            % ONLY THE ROWS THAT CHANGED ARE WRITTEN (VH-Lab/DID-matlab
            % #729). The derived rows of AFFECTED are compared, document by
            % document and table by table (session_membership,
            % session_membership_deps, unit_membership), with the rows
            % stored for them (did2.database.membershipRowDiff), and only
            % the stored rows the derivation no longer gives are deleted and
            % only the derived rows not stored are inserted. A document whose
            % rows did not change keeps them untouched. (Before, every row of
            % AFFECTED was deleted and written again: on Dab one remove that
            % reaches the rig rewrote ~1 M unit rows.) The index is the same
            % as before, row for row: the rows of AFFECTED are the derived
            % ones either way.
            %
            % REPORT, denominator first: `documents` (AFFECTED, derived
            % again), `region` (the documents read), `widened`,
            % `documents_changed` (documents with a row deleted or
            % inserted), `rows_examined` (the stored rows of AFFECTED read
            % and their derived rows compared, all three tables),
            % `rows_deleted`, `rows_inserted`, `seconds`, and one struct per
            % table (membershipRowDiff's report). It is also kept in the
            % test hook (testHookMembershipUpkeep: `report`, and the sums).
            t0 = tic;
            report = did2.database.sqlitedb.emptyUpkeepReport();
            keys = unique(keys(~cellfun(@isempty, keys)));
            if isempty(keys)
                obj.membershipUpkeep.report = report;
                return;
            end
            a = mksqlite(obj.dbid, ['WITH RECURSIVE k(x) AS (SELECT value FROM json_each(?) ' ...
                'UNION SELECT d.document_id FROM session_membership_deps d JOIN k ON d.dep = k.x) ' ...
                'SELECT d.id AS id FROM documents d JOIN k ON d.id = k.x ORDER BY d.rowid'], ...
                jsonencode(keys));
            affected = did2.database.sqlitedb.textColumn(a, 'id');
            if isempty(affected)
                obj.noteMembershipUpkeep();
                report.seconds = toc(t0);
                obj.membershipUpkeep.seconds = obj.membershipUpkeep.seconds + report.seconds;
                obj.membershipUpkeep.report = report;
                return;
            end
            aj = jsonencode(affected);
            r = mksqlite(obj.dbid, ['SELECT DISTINCT dep AS x FROM session_membership_deps ' ...
                'WHERE document_id IN (SELECT value FROM json_each(?))'], aj);
            region = [affected, did2.database.sqlitedb.textColumn(r, 'x'), ...
                obj.edgeTargetsOf(affected), obj.edgeSourcesOf(affected)];
            region = obj.storedIds(region);
            passes = obj.passesMap();
            place = obj.placementRules();
            while true
                presetIds = setdiff(region, affected);
                preset = containers.Map('KeyType', 'char', 'ValueType', 'any');
                presetUnits = containers.Map('KeyType', 'char', 'ValueType', 'any');
                for k = 1:numel(presetIds)
                    preset(presetIds{k}) = {};
                    presetUnits(presetIds{k}) = {};
                end
                if ~isempty(presetIds)
                    p = mksqlite(obj.dbid, ['SELECT document_id AS d, session_id AS s ' ...
                        'FROM session_membership WHERE document_id IN (SELECT value FROM json_each(?))'], ...
                        jsonencode(presetIds));
                    for k = 1:numel(p)
                        d = char(p(k).d);
                        preset(d) = [preset(d), {char(p(k).s)}];
                    end
                    p = mksqlite(obj.dbid, ['SELECT document_id AS d, unit_id AS s ' ...
                        'FROM unit_membership WHERE document_id IN (SELECT value FROM json_each(?))'], ...
                        jsonencode(presetIds));
                    for k = 1:numel(p)
                        d = char(p(k).d);
                        presetUnits(d) = [presetUnits(d), {char(p(k).s)}];
                    end
                end
                [rows, ~, deps, units] = did2.database.deriveSessionMembership( ...
                    obj.membershipFacts(region), passes, preset, true, place, presetUnits);
                isIn = strncmp(deps.dep, 'in:', 3);
                inIds = cellfun(@(x) x(4:end), deps.dep(isIn), 'UniformOutput', false);
                isChild = strncmp(deps.dep, 'child:', 6);
                childIds = cellfun(@(x) x(7:end), deps.dep(isChild), 'UniformOutput', false);
                wanted = [reshape(deps.dep(~isIn & ~isChild), 1, []), ...
                    obj.edgeSourcesOf(reshape(inIds, 1, [])), ...
                    obj.edgeSourcesOf(reshape(childIds, 1, []), 'child_id')];
                missing = setdiff(obj.storedIds(wanted), region);
                if isempty(missing)
                    break;
                end
                region = [region, missing]; %#ok<AGROW>
                obj.membershipUpkeep.widened = obj.membershipUpkeep.widened + 1;
                report.widened = report.widened + 1;
            end
            % what to delete and insert, table by table, read before any write
            plans = { ...
                obj.membershipDiffPlan('session_membership', {'session_id', 'via'}, affected, aj, rows), ...
                obj.membershipDiffPlan('session_membership_deps', {'dep'}, affected, aj, deps), ...
                obj.membershipDiffPlan('unit_membership', {'unit_id', 'via'}, affected, aj, units)};
            % MEMBERSHIP CHANGES DROP DERIVED ROWS (membershipChanged): a
            % document's sessions and units can have changed only where its
            % session or unit rows did
            moving = unique([plans{1}.changed, plans{3}.changed]);
            invalidate = obj.hasDerivedRows() && ~isempty(moving);
            if invalidate
                mj = jsonencode(moving);
                b = mksqlite(obj.dbid, ['SELECT DISTINCT document_id || char(1) || session_id AS k ' ...
                    'FROM session_membership WHERE document_id IN (SELECT value FROM json_each(?)) ' ...
                    'UNION SELECT DISTINCT document_id || char(1) || unit_id AS k ' ...
                    'FROM unit_membership WHERE document_id IN (SELECT value FROM json_each(?))'], mj, mj);
                before = did2.database.sqlitedb.textColumn(b, 'k');
            end
            obj.applyMembershipDiff(plans{1}, rows, {'session_id', 'document_id', 'via'});
            obj.applyMembershipDiff(plans{2}, deps, {'document_id', 'dep'});
            obj.applyMembershipDiff(plans{3}, units, {'unit_id', 'document_id', 'via'});
            if invalidate
                mine = ismember(rows.document_id, moving);
                mineU = ismember(units.document_id, moving);
                after = unique([strcat(reshape(rows.document_id(mine), [], 1), char(1), ...
                    reshape(rows.session_id(mine), [], 1)); ...
                    strcat(reshape(units.document_id(mineU), [], 1), char(1), ...
                    reshape(units.unit_id(mineU), [], 1))]);
                moved = setxor(reshape(before, [], 1), reshape(after, [], 1));
                obj.membershipChanged(unique(cellfun(@(k) k(1:find(k == char(1), 1) - 1), ...
                    reshape(moved, 1, []), 'UniformOutput', false)));
            end
            obj.noteMembershipUpkeep();
            obj.membershipUpkeep.incremental = obj.membershipUpkeep.incremental + 1;
            obj.membershipUpkeep.derived = obj.membershipUpkeep.derived + numel(affected);
            obj.membershipUpkeep.last = affected;
            report.documents = numel(affected);
            report.region = numel(region);
            names = {'session_membership', 'session_membership_deps', 'unit_membership'};
            changedDocs = {};
            for t = 1:numel(plans)
                r = plans{t}.report;
                report.(names{t}) = r;
                report.rows_examined = report.rows_examined + r.stored + r.derived;
                report.rows_deleted = report.rows_deleted + r.deleted;
                report.rows_inserted = report.rows_inserted + r.inserted;
                changedDocs = [changedDocs, plans{t}.changed]; %#ok<AGROW>
            end
            report.documents_changed = numel(unique(changedDocs));
            report.seconds = toc(t0);
            obj.membershipUpkeep.examined = obj.membershipUpkeep.examined + report.rows_examined;
            obj.membershipUpkeep.deleted = obj.membershipUpkeep.deleted + report.rows_deleted;
            obj.membershipUpkeep.inserted = obj.membershipUpkeep.inserted + report.rows_inserted;
            obj.membershipUpkeep.seconds = obj.membershipUpkeep.seconds + report.seconds;
            obj.membershipUpkeep.report = report;
        end

        function plan = membershipDiffPlan(obj, table, keyCols, affected, aj, derived)
            % the rows of TABLE to delete and insert for the documents
            % AFFECTED (AJ, their ids as JSON) given their DERIVED rows (a
            % struct of cell columns, document_id and KEYCOLS among them):
            % their stored rows are read as one joined string per document
            % (GROUP BY in SQLite, sorted), so an unchanged document's rows
            % are compared as one string (did2.database.membershipRowDiff)
            keySql = strjoin(keyCols, ' || char(1) || ');
            s = mksqlite(obj.dbid, ['SELECT d, group_concat(k, char(2)) AS g, COUNT(*) AS n FROM (' ...
                'SELECT document_id AS d, ' keySql ' AS k FROM ' table ...
                ' WHERE document_id IN (SELECT value FROM json_each(?)) ORDER BY d, k) GROUP BY d'], aj);
            vals = cellfun(@(c) derived.(c), keyCols, 'UniformOutput', false);
            [del, ins, changed, r] = did2.database.membershipRowDiff(affected, s, ...
                derived.document_id, vals);
            plan = struct('table', table, 'keySql', keySql, 'del', {del}, 'ins', ins, ...
                'changed', {reshape(changed, 1, [])}, 'report', r);
        end

        function applyMembershipDiff(obj, plan, derived, insertCols)
            % delete PLAN's stored rows and insert its derived rows (the
            % caller owns the transaction)
            if ~isempty(plan.del)
                mksqlite(obj.dbid, ['DELETE FROM ' plan.table ' WHERE document_id IN ' ...
                    '(SELECT value FROM json_each(?)) AND (document_id || char(1) || ' plan.keySql ...
                    ') IN (SELECT value FROM json_each(?))'], jsonencode(plan.changed), jsonencode(plan.del));
            end
            if ~isempty(plan.ins)
                m = cell(numel(plan.ins), numel(insertCols));
                for c = 1:numel(insertCols)
                    col = reshape(derived.(insertCols{c}), [], 1);
                    m(:, c) = col(plan.ins);
                end
                obj.insertMany(['INSERT OR IGNORE INTO ' plan.table ...
                    '(' strjoin(insertCols, ', ') ') VALUES'], m);
            end
        end

        function ids = storedIds(obj, ids)
            % the stored documents among IDS, in rowid order
            ids = unique(ids(~cellfun(@isempty, ids)));
            if isempty(ids)
                ids = {};
                return;
            end
            r = mksqlite(obj.dbid, ['SELECT id FROM documents WHERE id IN ' ...
                '(SELECT value FROM json_each(?)) ORDER BY rowid'], jsonencode(ids));
            ids = did2.database.sqlitedb.textColumn(r, 'id');
        end

        function t = edgeTargetsOf(obj, ids, name)
            % every id the documents IDS point at (any edge, or the edge NAME)
            t = {};
            if isempty(ids)
                return;
            end
            if nargin < 3
                r = mksqlite(obj.dbid, ['SELECT DISTINCT document_id AS x FROM depends_on ' ...
                    'WHERE doc_id IN (SELECT value FROM json_each(?))'], jsonencode(ids));
            else
                r = mksqlite(obj.dbid, ['SELECT DISTINCT document_id AS x FROM depends_on ' ...
                    'WHERE doc_id IN (SELECT value FROM json_each(?)) AND name = ?'], ...
                    jsonencode(ids), name);
            end
            t = did2.database.sqlitedb.textColumn(r, 'x');
        end

        function s = edgeSourcesOf(obj, ids, name)
            % every stored document with an edge to one of IDS (any edge, or
            % the edge NAME)
            s = {};
            if isempty(ids)
                return;
            end
            if nargin < 3
                r = mksqlite(obj.dbid, ['SELECT DISTINCT doc_id AS x FROM depends_on ' ...
                    'WHERE document_id IN (SELECT value FROM json_each(?))'], jsonencode(ids));
            else
                r = mksqlite(obj.dbid, ['SELECT DISTINCT doc_id AS x FROM depends_on ' ...
                    'WHERE document_id IN (SELECT value FROM json_each(?)) AND name = ?'], ...
                    jsonencode(ids), name);
            end
            s = did2.database.sqlitedb.textColumn(r, 'x');
        end

        function ensureMembershipCurrent(obj)
            % rebuild an index another writer left stale before it is read
            if strcmp(obj.readMeta('session_membership_stale'), '1')
                obj.rebuildSessionMembership();
            end
        end

        function docs = membershipFacts(obj, ids)
            % What deriveSessionMembership reads, one element per stored
            % document (or per stored document among IDS), in rowid order:
            % its id, rowid (`order`), chain (superclasses), edges
            % (depends_on), and the few fields that state membership, read
            % with json_extract (one query, no body decoded whole). A v2
            % document is flat, so the paths are top-level; a document
            % carried whole as v1 is read by its base.session_id.
            % An entity's type: `entity_type` (did-schema [timestamps,
            % entity_type and text_kind], Jess Haley, 2026-12-01), or
            % `type` as written before the rename (firstDecoded takes the
            % first present). An inline time (`time_reference.value`) is
            % an interaction's or a directed relation's own ([a relation
            % carries its own time], Jess Haley, 2026-12-27; did-schema#677)
            P = struct('type', {{'$.entity_type', '$.type'}}, 'relation', {{'$.relation'}}, ...
                'distributive', '$.distributive', 'time', '$.value', ...
                'inline', '$.time_reference.value');
            if nargin < 2
                where = '';
                params = {};
            else
                where = 'WHERE d.id IN (SELECT value FROM json_each(?)) ';
                params = {jsonencode(reshape(ids, 1, []))};
            end
            inClass = @(classes) ['EXISTS (SELECT 1 FROM superclasses s WHERE s.doc_id = d.id ' ...
                'AND s.classname IN (' classes '))'];
            arr = @(paths) ['json_array(' strjoin(cellfun(@(p) ['json_extract(d.body, ''' p ''')'], ...
                paths, 'UniformOutput', false), ', ') ')'];
            sql = ['SELECT d.id AS id, d.rowid AS rid, ' ...
                'json_extract(d.body, ''$.document_class.schema_version'') AS stamp, ' ...
                'json_extract(d.body, ''$.base.session_id'') AS v1sid, ' ...
                'CASE WHEN ' inClass('''entity''') ' THEN ' arr(P.type) ' END AS type_j, ' ...
                'CASE WHEN ' inClass('''relation'', ''directed_relation'', ''undirected_relation''') ...
                ' THEN ' arr(P.relation) ' END AS rel_j, ' ...
                'CASE WHEN ' inClass('''statement''') ' THEN json_extract(d.body, ''' P.distributive ...
                ''') END AS distrib, ' ...
                'CASE WHEN ' inClass('''time_reference''') ' THEN ' arr({P.time}) ...
                ' WHEN ' inClass('''interaction'', ''directed_relation''') ' THEN ' arr({P.inline}) ' END AS time_j ' ...
                'FROM documents d ' where 'ORDER BY d.rowid'];
            r = mksqlite(obj.dbid, sql, params{:});
            n = numel(r);
            docs = repmat(struct('id', '', 'chain', {{}}, ...
                'edges', struct('name', {}, 'target', {}), 'v1', false, 'v1Session', '', ...
                'type', [], 'relation', [], 'distributive', false, 'timeValue', [], ...
                'order', []), 1, n);
            if n == 0
                return;
            end
            ids = cell(1, n);
            for k = 1:n
                ids{k} = char(r(k).id);
            end
            if isempty(where)
                sc = mksqlite(obj.dbid, 'SELECT doc_id, classname FROM superclasses ORDER BY rowid');
                dep = mksqlite(obj.dbid, 'SELECT doc_id, name, document_id FROM depends_on ORDER BY rowid');
            else
                sc = mksqlite(obj.dbid, ['SELECT doc_id, classname FROM superclasses ' ...
                    'WHERE doc_id IN (SELECT value FROM json_each(?)) ORDER BY rowid'], params{:});
                dep = mksqlite(obj.dbid, ['SELECT doc_id, name, document_id FROM depends_on ' ...
                    'WHERE doc_id IN (SELECT value FROM json_each(?)) ORDER BY rowid'], params{:});
            end
            chains = did2.database.sqlitedb.groupRows(sc, 'doc_id', ids);
            edges = did2.database.sqlitedb.groupRows(dep, 'doc_id', ids);
            for k = 1:n
                docs(k).id = ids{k};
                docs(k).order = double(r(k).rid);
                docs(k).chain = cellfun(@char, {sc(chains{k}).classname}, 'UniformOutput', false);
                docs(k).edges = struct('name', cellfun(@char, {dep(edges{k}).name}, 'UniformOutput', false), ...
                    'target', cellfun(@char, {dep(edges{k}).document_id}, 'UniformOutput', false));
                docs(k).v1 = ischar(r(k).stamp) && strcmp(r(k).stamp, 'did_v1');
                if docs(k).v1 && ischar(r(k).v1sid)
                    docs(k).v1Session = r(k).v1sid;
                end
                docs(k).type = did2.database.sqlitedb.firstDecoded(r(k).type_j);
                docs(k).relation = did2.database.sqlitedb.firstDecoded(r(k).rel_j);
                docs(k).timeValue = did2.database.sqlitedb.firstDecoded(r(k).time_j);
                dv = r(k).distrib;
                docs(k).distributive = (isnumeric(dv) || islogical(dv)) && isscalar(dv) && dv ~= 0;
            end
        end

        function m = passesMap(obj)
            % relation node (and name) -> the `passes` its binding-registry
            % row declares (did-schema binding_registry_meta.json
            % relation_bindings, [relation inheritance]); empty when the
            % registry is not found. Read once per open database.
            if ~isempty(obj.passesCache)
                m = obj.passesCache;
                return;
            end
            m = containers.Map('KeyType', 'char', 'ValueType', 'char');
            obj.passesCache = m;
            try
                cache = obj.resolveSchemaCache();
                f = did2.schema.cache.registryFileIn(cache.schemaPath, 'binding_registry_meta.json');
                if isempty(f) || ~isfile(f)
                    return;
                end
                reg = jsondecode(fileread(f));
            catch
                return;
            end
            if ~isstruct(reg) || ~isfield(reg, 'relation_bindings')
                return;
            end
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

        function p = placementRules(obj)
            % the binding registry's session placement columns and its
            % session-less kinds (did2.database.relationPlacement: [session
            % placement is its own column], [relations place by link and by
            % containment]), read once per open database; empty when the
            % registry is not found
            if ~isempty(obj.placementCache)
                p = obj.placementCache;
                return;
            end
            p = did2.database.relationPlacement('');
            try
                p = did2.database.relationPlacement(obj.resolveSchemaCache().schemaPath);
            catch
            end
            obj.placementCache = p;
        end

        function derivedDeleteRow(obj, namespace, scope, key)
            % drop one derived row and its recorded ids (caller owns the transaction)
            mksqlite(obj.dbid, ['DELETE FROM derived_deps WHERE rid IN (SELECT rid FROM derived_rows ' ...
                'WHERE namespace = ? AND scope = ? AND key = ?)'], namespace, scope, key);
            mksqlite(obj.dbid, 'DELETE FROM derived_rows WHERE namespace = ? AND scope = ? AND key = ?', ...
                namespace, scope, key);
        end

        function derivedInvalidate(obj, ids)
            % Drop every derived row recording any of IDS (the caller owns the
            % transaction: add's, or remove's). IDS is a document's id and the
            % targets of its edges other than session_id.
            ids = ids(~cellfun(@isempty, ids));
            if isempty(ids)
                return;
            end
            j = jsonencode(unique(ids));
            mksqlite(obj.dbid, ['DELETE FROM derived_rows WHERE rid IN (SELECT rid FROM derived_deps ' ...
                'WHERE doc_id IN (SELECT value FROM json_each(?)))'], j);
            mksqlite(obj.dbid, ['DELETE FROM derived_deps WHERE rid IN (SELECT rid FROM derived_deps ' ...
                'WHERE doc_id IN (SELECT value FROM json_each(?)))'], j);
        end

        function tf = hasDerivedRows(obj)
            % whether any derived row is stored (none: no membership change to act on)
            r = mksqlite(obj.dbid, ['SELECT EXISTS(SELECT 1 FROM sqlite_master WHERE type = ''table'' ' ...
                'AND name = ''derived_rows'') AS t']);
            tf = logical(r(1).t);
            if tf
                r = mksqlite(obj.dbid, 'SELECT EXISTS(SELECT 1 FROM derived_rows) AS e');
                tf = logical(r(1).e);
            end
        end

        function membershipChanged(obj, ids)
            % MEMBERSHIP CHANGES DROP DERIVED ROWS. A derived row records the
            % documents its answer was read from, and a reader reads them
            % through its session's search (member_of_session). Where
            % membership is stated, a document's sessions change when
            % another document is added or removed (did2.database.
            % deriveSessionMembership), without the document itself being
            % written, so the search that found it, or did not, now answers
            % otherwise. The rows recording any document whose sessions the
            % upkeep changed (IDS) are dropped, as a write of it would drop
            % them (derivedInvalidate; the caller owns the transaction).
            % NDI-matlab Dab run 48964267403, epochIndexEquivalence: a reader
            % row read while a stated rig's device was removed (its "epoch
            % file format" assertion, which takes the device's sessions, was
            % then in no session) outlived the device's re-adding.
            ids = ids(~cellfun(@isempty, ids));
            if isempty(ids)
                return;
            end
            obj.derivedInvalidate(reshape(ids, 1, []));
        end

        function ensureFilesTable(obj)
            % The file store's index. Created on open as well as on create,
            % so a database written before ingestion existed gains it.
            mksqlite(obj.dbid, [ ...
                'CREATE TABLE IF NOT EXISTS files (' ...
                'doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,' ...
                'filename TEXT NOT NULL,' ...
                'uid TEXT NOT NULL,' ...
                'location TEXT NOT NULL,' ...
                'location_type TEXT NOT NULL,' ...
                'ingested INTEGER NOT NULL,' ...
                'PRIMARY KEY (doc_id, filename, uid))']);
            mksqlite(obj.dbid, ...
                'CREATE INDEX IF NOT EXISTS files_uid ON files(uid)');
        end

        function plan = ingestPlan(obj, list)
            % One entry per file location of every document in LIST, checked:
            % nothing is copied or written until every entry passes.
            plan = struct('docId', {}, 'name', {}, 'uid', {}, 'location', {}, ...
                'type', {}, 'ingest', {}, 'deleteOriginal', {});
            for k = 1:numel(list)
                s = list{k}.toStruct();
                if ~isfield(s, 'files') || ~isstruct(s.files) || ~isfield(s.files, 'file_info')
                    continue;
                end
                id = obj.requireId(s);
                infos = did2.database.sqlitedb.asList(s.files.file_info);
                for i = 1:numel(infos)
                    fi = infos{i};
                    name = char(did2.database.sqlitedb.fieldOr(fi, 'name', ''));
                    locs = did2.database.sqlitedb.asList( ...
                        did2.database.sqlitedb.fieldOr(fi, 'locations', {}));
                    for j = 1:numel(locs)
                        L = locs{j};
                        e = struct('docId', id, 'name', name, ...
                            'uid', char(did2.database.sqlitedb.fieldOr(L, 'uid', '')), ...
                            'location', char(did2.database.sqlitedb.fieldOr(L, 'location', '')), ...
                            'type', lower(strtrim(char(did2.database.sqlitedb.fieldOr(L, 'location_type', 'file')))), ...
                            'ingest', logical(did2.database.sqlitedb.fieldOr(L, 'ingest', false)), ...
                            'deleteOriginal', logical(did2.database.sqlitedb.fieldOr(L, 'delete_original', false)));
                        if isempty(e.type), e.type = 'file'; end
                        if isempty(e.name)
                            error('did2:database:badFileEntry', ...
                                'Document "%s" records a file with no name.', id);
                        end
                        if e.ingest
                            if ~did.file.isSafeUid(e.uid)
                                error('did2:database:unsafeFileUid', ...
                                    ['Refusing to ingest "%s" of document "%s": uid "%s" is not a ' ...
                                     'plain file name.'], e.name, id, e.uid);
                            end
                            if ~strcmp(e.type, 'file')
                                error('did2:database:ingestUnsupportedLocation', ...
                                    ['Refusing to ingest "%s" of document "%s": only a ''file'' ' ...
                                     'location can be ingested, not ''%s''.'], e.name, id, e.type);
                            end
                            if ~isfile(e.location)
                                error('did2:database:ingestSourceMissing', ...
                                    'Cannot ingest "%s" of document "%s": no file at "%s".', ...
                                    e.name, id, e.location);
                            end
                        end
                        plan(end+1) = e; %#ok<AGROW>
                    end
                end
            end
        end

        function newlyCopied = copyIngested(obj, plan)
            % Copy every ingested source to fileDir/<uid>. A uid already
            % stored with the same bytes is not copied again; one stored with
            % DIFFERENT bytes is refused. On any failure the files copied
            % here are deleted again and the error is rethrown.
            newlyCopied = {};
            todo = plan([plan.ingest]);
            if isempty(todo)
                return;
            end
            if ~isfolder(obj.fileDir)
                mkdir(obj.fileDir);
            end
            try
                for k = 1:numel(todo)
                    dest = fullfile(obj.fileDir, todo(k).uid);
                    if isfile(dest)
                        if did.implementations.sqlitedb.filesAreIdentical(todo(k).location, dest)
                            continue;
                        end
                        error('did2:database:ingestUidCollision', ...
                            ['Cannot ingest "%s" of document "%s": uid "%s" is already stored ' ...
                             'with different bytes.'], todo(k).name, todo(k).docId, todo(k).uid);
                    end
                    [ok, msg] = copyfile(todo(k).location, dest, 'f');
                    if ~ok
                        error('did2:database:ingestCopyFailed', ...
                            'Could not copy "%s" of document "%s" into %s: %s', ...
                            todo(k).name, todo(k).docId, obj.fileDir, msg);
                    end
                    newlyCopied{end+1} = dest; %#ok<AGROW>
                end
            catch err
                obj.deleteFiles(newlyCopied);
                rethrow(err);
            end
        end

        function insertFileRows(obj, plan)
            for k = 1:numel(plan)
                mksqlite(obj.dbid, ...
                    ['INSERT OR IGNORE INTO files(doc_id, filename, uid, location, ' ...
                     'location_type, ingested) VALUES(?, ?, ?, ?, ?, ?)'], ...
                    plan(k).docId, plan(k).name, plan(k).uid, plan(k).location, ...
                    plan(k).type, double(plan(k).ingest));
            end
        end

        function deleteFiles(~, paths)
            for k = 1:numel(paths)
                if isfile(paths{k})
                    try delete(paths{k}); catch, end
                end
            end
        end

        function cache = resolveSchemaCache(obj)
            if ~isempty(obj.schemaCache)
                cache = obj.schemaCache;
                return;
            end
            cache = did2.schema.cache.shared();
        end

        function list = normaliseDocList(~, docOrList)
            if isa(docOrList, 'did2.document')
                list = arrayfun(@(i) docOrList(i), 1:numel(docOrList), ...
                    'UniformOutput', false);
                return;
            end
            if iscell(docOrList)
                list = docOrList(:)';
                return;
            end
            error('did2:database:badInput', ...
                'add() expects a did2.document or a cell array of did2.document.');
        end

        function id = coerceId(~, target)
            if ischar(target)
                id = target;
            elseif isstring(target) && isscalar(target)
                id = char(target);
            elseif isa(target, 'did2.document')
                id = did2.document.idOf(target);
            else
                error('did2:database:badInput', ...
                    'Expected a document id (char) or a did2.document; got %s.', ...
                    class(target));
            end
        end

        function q = resolveNested(obj, q)
            % resolveNested - each nested depends_on target replaced by the ids it matches here
            %
            %   and each member_of_session term bound to this database's
            %   session index (did2.query/bindMembership), so the in-memory
            %   recheck asks the table the SQL reads (isSessionMember). An
            %   index another writer left stale is rebuilt first, as
            %   sessionsOf does, here and for a base.session_id term (it
            %   reads the index's base.session_id rows). Every search entry point runs this before
            %   it compiles.
            arguments
                obj (1,1) did2.database.sqlitedb
                q (1,1) did2.query
            end

            if q.hasNested()
                q = q.resolveNested(@(inner) obj.searchIds(inner));
            end
            if q.hasMembership()
                obj.ensureConnection();
                obj.ensureMembershipCurrent();
                q = q.bindMembership(@(id, sids) obj.isSessionMember(id, sids));
            elseif did2.database.sqlitedb.namesSessionId(q.searchstructure)
                % a base.session_id term reads the session index too
                obj.ensureConnection();
                obj.ensureMembershipCurrent();
            end
        end

        function tf = isSessionMember(obj, id, sids)
            % is the document ID a member of any session in SIDS (cellstr)?
            % One lookup in session_membership (its document_id index).
            rows = obj.verifiedRead(['SELECT 1 AS m FROM session_membership ' ...
                'WHERE document_id = ? AND session_id IN (SELECT value FROM json_each(?)) LIMIT 1'], ...
                {char(id), jsonencode(reshape(cellstr(sids), 1, []))});
            tf = ~isempty(rows);
        end

        function v = valuesOf(~, d, paths, kinds, allElements)
            % the value at each path of document D, as searchValues reports
            % it: text, a number, or missing ('' / []); for a `[*]` path the
            % first element's, or every element's when ALLELEMENTS
            v = cell(1, numel(paths));
            s = d.toStruct();
            for j = 1:numel(paths)
                p = paths{j};
                if contains(p, '[*]')
                    star = strfind(p, '[*]');
                    parent = p(1:star(1) + 2);
                    sub = p(star(1) + 4:end);
                    elems = did2.query.resolvePath(s, parent);
                    list = cell(1, numel(elems));
                    for i = 1:numel(elems)
                        list{i} = did2.database.sqlitedb.leafOf( ...
                            did2.query.resolvePath(elems{i}, sub), kinds{j});
                    end
                    if allElements
                        v{j} = list;
                    elseif isempty(list)
                        v{j} = did2.database.sqlitedb.missingOf(kinds{j});
                    else
                        v{j} = list{1};
                    end
                else
                    v{j} = did2.database.sqlitedb.leafOf(did2.query.resolvePath(s, p), kinds{j});
                end
            end
        end

        function docs = rowsToDocs(obj, rows, q, recheck)
            if nargin < 4
                recheck = true;
            end
            n = numel(rows);
            docs = {};
            % Resolved ONCE for the batch, not per row: `shared()` is cheap
            % but this runs over every row of every query.
            %
            % NAMED `batchCache`, NOT `schemaCache`: that is the name of a
            % private PROPERTY of this class, and a local shadowing it reads
            % as `obj.schemaCache` to anyone skimming -- which is a
            % different thing, because `resolveSchemaCache` falls back to
            % the shared singleton when the property is empty.
            batchCache = obj.resolveSchemaCache();
            for k = 1:n
                d = did2.document.fromJSON(rows(k).body, ...
                    'SchemaCache', batchCache);
                % A did_v1 document was stored without validation, so a
                % field may hold a type its schema does not declare (a number
                % in a text path, which the TEXT sidecar holds as text): it
                % is always rechecked.
                if (recheck || did2.schema.isV1Stamp(d.documentProperties, 'Explicit', true)) ...
                        && ~q.matches(d)
                    continue;
                end
                docs{end+1} = d; %#ok<AGROW>
            end
        end

        function out = rowsToCellstr(~, rows, fieldName)
            n = numel(rows);
            out = cell(1, n);
            for k = 1:n
                v = rows(k).(fieldName);
                if isempty(v)
                    out{k} = '';
                else
                    out{k} = char(v);
                end
            end
        end

        function value = requireCreationTimestamp(~, s)
            %REQUIRECREATIONTIMESTAMP The document's creation time, EITHER VINTAGE.
            %   V_eta renamed `base.datestamp` -> `base.creation_timestamp`
            %   (did-schema, signed 2026-08-13). This method reads whichever
            %   the document carries.
            %
            %   THE SQLITE COLUMN STAYS `datestamp` AND THAT IS DELIBERATE. It
            %   is this database's own storage schema, not a document field:
            %   an index, a migration path and `compileQuery`'s queryable
            %   column list all name it, and renaming it would be a change to
            %   the DATABASE FORMAT rather than to the document model. The two
            %   names are unrelated things that happened to match until today.
            %
            %   WHY THIS EXISTS AT ALL -- a regression this repository's own
            %   corpus gate structurally could not see. The outbound rename in
            %   did2.convert.v1_to_v2/renameOutboundBaseFields strips
            %   `base.datestamp` from every V_eta body, so after 2026-08-13
            %   `requireField(s,'base','datestamp')` threw
            %   `did2:database:missingField` on EVERY migrated document and
            %   `ndi.migrate.local` could not write a single one. It was
            %   invisible for a day because the DID-side corpus tests validate
            %   IN MEMORY and never open a database -- only ndi.migrate.local
            %   writes -- so testCorpusPRED stayed green while the real
            %   migration path was broken end to end. It was caught on the
            %   FIRST RUN of the NDI-side PRED end-to-end test, which exists to
            %   run exactly the half the DID gate cannot reach.
            %
            %   BOTH NAMES IN THE ERROR. A document carrying neither is a real
            %   fault, and naming only one spelling would send the next reader
            %   looking for the wrong field.
            % serves carried did_v1 documents (`base.datestamp`,
            % did-schema#556). A stored v2 document is flat ([no nested v2
            % governs stored documents], Jess Haley, 2026-12-15): the nested
            % `base.creation_timestamp` read is gone once no stored did_v2
            % document carries `base` (did-schema#580: an unchanged
            % passthrough is stored as its v1 source,
            % did2.convert.carryUnchangedAsV1)
            if isfield(s, 'base') && isstruct(s.base) ...
                    && isfield(s.base, 'datestamp') && ~isempty(s.base.datestamp)
                value = char(s.base.datestamp);
                return;
            end
            % a FLAT document (no `base` block; did2.document.idOf) keeps it
            % at the top level, under the name did-schema decided for it
            % ([document_creation_timestamp], Jess Haley, 2026-12-01) or
            % today's
            if ~isfield(s, 'base')
                for name = {'document_creation_timestamp', 'creation_timestamp'}
                    f = name{1};
                    if isfield(s, f) && ~isempty(s.(f))
                        value = char(s.(f));
                        return;
                    end
                end
            end
            error('did2:database:missingField', ...
                ['Document is missing its creation time: neither ' ...
                 'top-level "document_creation_timestamp" or ' ...
                 '"creation_timestamp" (a flat v2 document) nor ' ...
                 '"base.datestamp" (did_v1) is present and non-empty.']);
        end

        function value = requireId(~, s)
            % requireId - the document's id in either layout
            %   (did2.document.idOf): `id` on a flat document, else
            %   `base.id`. Missing or empty: did2:database:missingField.
            value = did2.document.idOf(s);
            if isempty(value)
                error('did2:database:missingField', ...
                    ['Document is missing required field "base.id" (nested) ' ...
                     'or "id" (flat).']);
            end
        end

        function value = requireField(~, s, blockName, fieldName)
            if ~isfield(s, blockName) || ~isstruct(s.(blockName)) ...
                    || ~isfield(s.(blockName), fieldName) ...
                    || isempty(s.(blockName).(fieldName))
                error('did2:database:missingField', ...
                    'Document is missing required field "%s.%s".', ...
                    blockName, fieldName);
            end
            value = char(s.(blockName).(fieldName));
        end

        function value = optionalField(~, s, blockName, fieldName)
            value = '';
            if isfield(s, blockName) && isstruct(s.(blockName)) ...
                    && isfield(s.(blockName), fieldName) ...
                    && ~isempty(s.(blockName).(fieldName))
                value = char(s.(blockName).(fieldName));
            end
        end

        function value = requireDocumentClassField(~, s, fieldName)
            if ~isfield(s, 'document_class') ...
                    || ~isstruct(s.document_class) ...
                    || ~isfield(s.document_class, fieldName) ...
                    || isempty(s.document_class.(fieldName))
                error('did2:database:missingField', ...
                    'Document is missing required field "document_class.%s".', ...
                    fieldName);
            end
            value = s.document_class.(fieldName);
            % A v1 document's class_version is a NUMBER (NDI writes
            % "class_version": 1); char(1) would be the control character
            % U+0001, not '1'.
            if isnumeric(value) && isscalar(value)
                value = num2str(value);
            end
            value = char(value);
        end

        function chain = classChainFromStruct(~, s)
            % Concrete classname plus every superclass in document_class.
            chain = {char(s.document_class.class_name)};
            if ~isfield(s.document_class, 'superclasses') ...
                    || isempty(s.document_class.superclasses)
                return;
            end
            sc = s.document_class.superclasses;
            for k = 1:numel(sc)
                if isstruct(sc)
                    entry = sc(k);
                elseif iscell(sc)
                    entry = sc{k};
                else
                    continue;
                end
                if isstruct(entry) && isfield(entry, 'class_name') ...
                        && ~isempty(entry.class_name)
                    chain{end+1} = char(entry.class_name); %#ok<AGROW>
                end
            end
        end

        function entries = dependsOnEntries(~, s)
            entries = {};
            if ~isfield(s, 'depends_on') || isempty(s.depends_on)
                return;
            end
            d = s.depends_on;
            for k = 1:numel(d)
                if isstruct(d)
                    e = d(k);
                elseif iscell(d)
                    e = d{k};
                else
                    continue;
                end
                if ~isstruct(e) || ~isfield(e, 'name')
                    continue;
                end
                % v2 uses `document_id`; tolerate the earlier
                % `value` draft and the raw v1 `id` so mid-migration
                % bodies still write their sidecar rows.
                if isfield(e, 'document_id')
                    documentId = char(e.document_id);
                elseif isfield(e, 'value')
                    documentId = char(e.value);
                elseif isfield(e, 'id')
                    documentId = char(e.id);
                else
                    continue;
                end
                if isempty(e.name) || isempty(documentId)
                    continue;
                end
                entries{end+1} = struct('name', char(e.name), ...
                    'document_id', documentId); %#ok<AGROW>
            end
        end
    end

    methods (Static, Access = private)
        function ts = utcNow()
            % now, UTC, ISO 8601 with milliseconds (as the creation timestamps)
            dt = datetime('now', 'TimeZone', 'UTC');
            dt.Format = 'yyyy-MM-dd''T''HH:mm:ss.SSS''Z''';
            ts = char(string(dt));
        end

        function sql = visible(whereSQL)
            % WHERESQL, without retracted documents: retracted documents are
            % hidden from searches by default ([v2 writer design], Jess Haley,
            % 2026-12-18, did-schema did_v2_go_forward_class_audit.md); get,
            % history and the release reads still return them
            sql = ['(' whereSQL ') AND documents.id NOT IN (SELECT id FROM retracted_ids)'];
        end

        function entries = batchEntries(given, targetField, what)
            % commitBatch's UPDATES or RETRACTS as a cell array of structs
            % with TARGETFIELD ('doc' or 'id'), BasedOn (NaN when absent),
            % Reason and By ('' when absent)
            if isempty(given)
                entries = {};
                return;
            end
            if isstruct(given)
                entries = arrayfun(@(e) e, reshape(given, 1, []), 'UniformOutput', false);
            elseif iscell(given)
                entries = reshape(given, 1, []);
            else
                error('did2:database:badBatch', ...
                    '%s must be a struct array or a cell array of structs.', what);
            end
            for k = 1:numel(entries)
                e = entries{k};
                if ~isstruct(e) || ~isscalar(e) || ~isfield(e, targetField)
                    error('did2:database:badBatch', ...
                        'Entry %d of %s must be a struct with a `%s` field.', k, what, targetField);
                end
                if strcmp(targetField, 'doc') && ~(isa(e.doc, 'did2.document') && isscalar(e.doc))
                    error('did2:database:badBatch', ...
                        'Entry %d of %s: `doc` must be one did2.document.', k, what);
                end
                if ~isfield(e, 'BasedOn') || isempty(e.BasedOn); e.BasedOn = NaN; end
                if ~isfield(e, 'Reason') || isempty(e.Reason); e.Reason = ''; end
                if ~isfield(e, 'By') || isempty(e.By); e.By = ''; end
                e.BasedOn = double(e.BasedOn);
                e.Reason = char(e.Reason);
                e.By = char(e.By);
                entries{k} = e;
            end
        end

        function prov = provenanceRow(given)
            % commitBatch's 'Provenance', checked: every allowed field as
            % text ('' when not given), and `inputs` as a checked struct
            % array (inputEntries); did2:database:badBatch for any other
            textFields = {'by', 'software', 'software_version', 'input_name', ...
                'input_sha256', 'call', 'notes'};
            allowed = [textFields, {'inputs'}];
            prov = cell2struct(repmat({''}, numel(textFields), 1), textFields, 1);
            prov.inputs = did2.database.sqlitedb.emptyInputRows();
            names = fieldnames(given);
            for k = 1:numel(names)
                if ~any(strcmp(names{k}, allowed))
                    error('did2:database:badBatch', ...
                        'Provenance has no field "%s" (it takes: %s).', names{k}, strjoin(allowed, ', '));
                end
                if strcmp(names{k}, 'inputs')
                    prov.inputs = did2.database.sqlitedb.inputEntries(given.inputs);
                    continue;
                end
                v = given.(names{k});
                if isstring(v)
                    v = char(v);
                end
                if ~(ischar(v) && (isempty(v) || isrow(v)))
                    error('did2:database:badBatch', 'Provenance.%s must be text.', names{k});
                end
                prov.(names{k}) = v;
            end
            if ~isempty(prov.inputs)
                % the one-file columns stay, for older readers: the first input
                first = prov.inputs(1);
                if isempty(prov.input_name)
                    prov.input_name = first.name;
                elseif ~strcmp(prov.input_name, first.name)
                    error('did2:database:badBatch', ...
                        ['Provenance.input_name is "%s" but the first of Provenance.inputs is ' ...
                         '"%s": the one-file columns record the first input.'], ...
                        prov.input_name, first.name);
                end
                if isempty(prov.input_sha256)
                    prov.input_sha256 = first.sha256;
                elseif ~strcmpi(prov.input_sha256, first.sha256)
                    error('did2:database:badBatch', ...
                        ['Provenance.input_sha256 is %s but the first of Provenance.inputs has ' ...
                         '%s: the one-file columns record the first input.'], ...
                        prov.input_sha256, first.sha256);
                end
            end
        end

        function L = inputEntries(given)
            % commitBatch's Provenance.inputs, checked: a struct array of
            % `name`, `sha256` (lowercase), `path`, `copy` (logical), in the
            % order given; did2:database:badBatch for anything malformed
            L = did2.database.sqlitedb.emptyInputRows();
            if isempty(given)
                return;
            end
            if isa(given, 'table')
                given = table2struct(given);
            end
            if iscell(given)
                if ~all(cellfun(@(x) isstruct(x) && isscalar(x), given))
                    error('did2:database:badBatch', ...
                        'Provenance.inputs given as a cell array must hold one struct per input.');
                end
                list = given(:)';
            elseif isstruct(given)
                list = arrayfun(@(x) x, given(:)', 'UniformOutput', false);
            else
                error('did2:database:badBatch', ...
                    'Provenance.inputs is a struct array (or table) of name, sha256, path, copy.');
            end
            known = {'name', 'sha256', 'path', 'copy'};
            for k = 1:numel(list)
                e = list{k};
                extra = setdiff(fieldnames(e), known);
                if ~isempty(extra)
                    error('did2:database:badBatch', ...
                        'Provenance.inputs(%d) has a field "%s" (it takes: %s).', ...
                        k, extra{1}, strjoin(known, ', '));
                end
                out = struct('name', '', 'sha256', '', 'path', '', 'copy', false);
                for f = {'name', 'path'}
                    if isfield(e, f{1}) && ~isempty(e.(f{1}))
                        v = e.(f{1});
                        if isstring(v) && isscalar(v)
                            v = char(v);
                        end
                        if ~(ischar(v) && isrow(v))
                            error('did2:database:badBatch', ...
                                'Provenance.inputs(%d).%s must be text.', k, f{1});
                        end
                        out.(f{1}) = v;
                    end
                end
                if ~isfield(e, 'sha256')
                    error('did2:database:badBatch', ...
                        'Provenance.inputs(%d) has no sha256: an input is recorded by its bytes'' hash.', k);
                end
                out.sha256 = did2.database.sqlitedb.checkedSha256(e.sha256, ...
                    sprintf('Provenance.inputs(%d).sha256', k), 'did2:database:badBatch');
                if isfield(e, 'copy') && ~isempty(e.copy)
                    c = e.copy;
                    if ~(islogical(c) || isnumeric(c)) || ~isscalar(c)
                        error('did2:database:badBatch', ...
                            'Provenance.inputs(%d).copy must be true or false.', k);
                    end
                    out.copy = logical(c);
                end
                L(end+1) = out; %#ok<AGROW>
            end
        end

        function sha = checkedSha256(v, what, code)
            % V as a lowercase SHA-256 hex string; error CODE otherwise
            if isstring(v) && isscalar(v)
                v = char(v);
            end
            if ~(ischar(v) && isrow(v)) || isempty(regexp(v, '^[0-9a-fA-F]{64}$', 'once'))
                error(code, '%s must be 64 hexadecimal digits.', what);
            end
            sha = lower(v);
        end

        function h = fileSha256(path)
            % the SHA-256 of a file's bytes, lowercase hex
            fid = fopen(path, 'r');
            if fid < 0
                error('did2:database:inputSourceMissing', 'Cannot read "%s".', path);
            end
            closer = onCleanup(@() fclose(fid));
            md = java.security.MessageDigest.getInstance('SHA-256');
            while true
                chunk = fread(fid, 4 * 1024 * 1024, '*uint8');
                if isempty(chunk)
                    break;
                end
                md.update(typecast(chunk, 'int8'));   % Java's byte is signed
            end
            bytes = md.digest();
            h = lower(reshape(dec2hex(typecast(bytes(:)', 'uint8'), 2).', 1, []));
            clear closer
        end

        function rows = emptyInputRows()
            rows = struct('name', {}, 'sha256', {}, 'path', {}, 'copy', {});
        end

        function r = emptyUpkeepReport()
            % updateMembership's report when nothing was derived again
            t = struct('documents', 0, 'stored', 0, 'derived', 0, 'deleted', 0, ...
                'inserted', 0, 'changed', 0);
            r = struct('documents', 0, 'region', 0, 'widened', 0, 'documents_changed', 0, ...
                'rows_examined', 0, 'rows_deleted', 0, 'rows_inserted', 0, 'seconds', 0, ...
                'session_membership', t, 'session_membership_deps', t, 'unit_membership', t);
        end

        function rows = emptyCommitRows()
            rows = struct('commit_id', {}, 'committed_at', {}, 'by', {}, 'software', {}, ...
                'software_version', {}, 'input_name', {}, 'input_sha256', {}, 'call', {}, ...
                'notes', {}, 'versions', {}, 'written', {}, 'inputs', {});
        end

        function rows = emptyBindingRows()
            rows = struct('variable', {}, 'kind', {}, 'value_kind', {}, 'class', {}, ...
                'ontologies', {}, 'units', {}, 'staged_by', {}, 'staged_at', {}, ...
                'commit_id', {}, 'resolved_at', {}, 'resolved_commit_id', {}, ...
                'field', {}, 'values', {});
        end

        function row = decodeBindingRow(r)
            % one staged_bindings row as stagedBindings returns it
            txt = @(x) char(did2.database.sqlitedb.fieldOr(r, x, ''));
            dec = @(x) did2.database.sqlitedb.jsonList(txt(x));
            units = dec('units_json');
            for k = 1:numel(units)
                units{k} = struct('node', char(units{k}.node), 'name', char(units{k}.name));
            end
            vals = dec('values_json');
            for k = 1:numel(vals)
                vals{k} = struct('node', char(vals{k}.node), 'name', char(vals{k}.name));
            end
            row = struct('variable', struct('node', txt('variable_node'), 'name', txt('variable_name')), ...
                'kind', txt('kind'), 'value_kind', txt('value_kind'), ...
                'class', {cellfun(@char, dec('class_json'), 'UniformOutput', false)}, ...
                'ontologies', {cellfun(@char, dec('ontologies_json'), 'UniformOutput', false)}, ...
                'units', {units}, 'staged_by', txt('staged_by'), 'staged_at', txt('staged_at'), ...
                'commit_id', txt('commit_id'), 'resolved_at', txt('resolved_at'), ...
                'resolved_commit_id', txt('resolved_commit_id'), 'field', txt('field'), ...
                'values', {vals});
        end

        function t = listJson(x)
            % a list (cellstr, or a cell array of {node, name}) as a JSON array
            if isempty(x)
                t = '[]';
                return;
            end
            if isstruct(x)
                x = num2cell(x);
            end
            t = jsonencode(reshape(x, 1, []));
        end

        function c = jsonList(t)
            % a JSON array as a 1xN cell array ({} for none)
            c = {};
            if isempty(t)
                return;
            end
            v = jsondecode(t);
            if isempty(v)
                return;
            end
            if isstruct(v)
                c = reshape(num2cell(v), 1, []);
            elseif iscell(v)
                c = reshape(v, 1, []);
            else
                c = {v};
            end
        end

        function key = bindingKey(variable, field)
            % a staged binding's variable as its list key: the node, or
            % 'label:<label>' for a staged variable; 'field:<field>' for a
            % fixed list no variable keys (a relation's name, an entity's type)
            if nargin > 1 && ~isempty(field)
                key = ['field:' char(field)];
                return;
            end
            key = strtrim(char(variable.node));
            if isempty(key)
                key = ['label:' strtrim(char(variable.name))];
            end
        end

        function tf = hasTerm(list, t)
            tf = false;
            for k = 1:numel(list)
                u = list{k};
                if (~isempty(t.node) && strcmp(char(u.node), char(t.node))) || ...
                        (isempty(t.node) && isempty(u.node) && strcmp(char(u.name), char(t.name)))
                    tf = true;
                    return;
                end
            end
        end

        function out = bindingEntries(given)
            % commitBatch's StagedBindings, checked: did2:database:badBatch
            % for a malformed one
            out = did2.database.sqlitedb.emptyBindingEntries();
            if isempty(given)
                return;
            end
            if iscell(given)
                given = [given{:}];
            end
            if ~isstruct(given) || ~isfield(given, 'variable') || ~isfield(given, 'kind')
                error('did2:database:badBatch', 'StagedBindings must be a struct array with variable and kind.');
            end
            for k = 1:numel(given)
                g = given(k);
                v = g.variable;
                field = '';
                if isfield(g, 'field') && ~isempty(g.field)
                    field = strtrim(char(g.field));
                    if isempty(v)
                        v = struct('node', '', 'name', '');
                    end
                end
                if ~isstruct(v) || ~isfield(v, 'node') || ~isfield(v, 'name') || ...
                        (isempty(field) && isempty(strtrim(char(v.node))) && isempty(strtrim(char(v.name))))
                    error('did2:database:badBatch', ...
                        'StagedBindings(%d).variable must be a {node, name} term (or give its field).', k);
                end
                kind = char(g.kind);
                if ~any(strcmp(kind, {'new', 'widening', 'staged variable'}))
                    error('did2:database:badBatch', ...
                        'StagedBindings(%d).kind must be new, widening or staged variable; it is "%s".', k, kind);
                end
                e = struct('variable', struct('node', strtrim(char(v.node)), 'name', strtrim(char(v.name))), ...
                    'kind', kind, 'value_kind', '', 'class', {{}}, 'units', {{}}, 'ontologies', {{}}, ...
                    'field', field, 'values', {{}}, 'documents', {{}});
                if isfield(g, 'documents') && ~isempty(g.documents)
                    d = g.documents;
                    if ischar(d) || isstring(d)
                        d = cellstr(d);
                    end
                    if ~iscell(d) || ~all(cellfun(@(x) (ischar(x) || isstring(x)) && ...
                            ~isempty(strtrim(char(x))), d))
                        error('did2:database:badBatch', 'StagedBindings(%d).documents must be document ids (text).', k);
                    end
                    d = cellfun(@(x) strtrim(char(x)), d, 'UniformOutput', false);
                    e.documents = unique(reshape(d, 1, []), 'stable');
                end
                if isfield(g, 'values') && ~isempty(g.values)
                    u = g.values;
                    if isstruct(u)
                        u = num2cell(u);
                    end
                    for m = 1:numel(u)
                        if ~isstruct(u{m}) || ~isfield(u{m}, 'node') || ~isfield(u{m}, 'name')
                            error('did2:database:badBatch', 'StagedBindings(%d).values must be {node, name} terms.', k);
                        end
                        e.values{end+1} = struct('node', strtrim(char(u{m}.node)), 'name', strtrim(char(u{m}.name)));
                    end
                end
                if isfield(g, 'value_kind') && ~isempty(g.value_kind)
                    e.value_kind = strtrim(char(g.value_kind));
                end
                if isfield(g, 'class') && ~isempty(g.class)
                    e.class = reshape(cellstr(g.class), 1, []);
                end
                if isfield(g, 'ontologies') && ~isempty(g.ontologies)
                    e.ontologies = reshape(cellstr(g.ontologies), 1, []);
                end
                if isfield(g, 'units') && ~isempty(g.units)
                    u = g.units;
                    if isstruct(u)
                        u = num2cell(u);
                    end
                    for m = 1:numel(u)
                        if ~isstruct(u{m}) || ~isfield(u{m}, 'node') || ~isfield(u{m}, 'name')
                            error('did2:database:badBatch', 'StagedBindings(%d).units must be {node, name} terms.', k);
                        end
                        e.units{end+1} = struct('node', strtrim(char(u{m}.node)), 'name', strtrim(char(u{m}.name)));
                    end
                end
                out(end+1) = e; %#ok<AGROW>
            end
        end

        function out = emptyBindingEntries()
            out = struct('variable', {}, 'kind', {}, 'value_kind', {}, 'class', {}, ...
                'units', {}, 'ontologies', {}, 'field', {}, 'values', {}, 'documents', {});
        end

        function out = resolvedBindingEntries(given)
            % commitBatch's ResolvedBindings, checked: each a `variable`
            % {node, name} or a `field`, as its list key;
            % did2:database:badBatch for a malformed one. A key given twice
            % is kept once.
            out = struct('key', {});
            if isempty(given)
                return;
            end
            if isa(given, 'table')
                given = table2struct(given);
            end
            if iscell(given)
                given = [given{:}];
            end
            if ~isstruct(given) || ~(isfield(given, 'variable') || isfield(given, 'field'))
                error('did2:database:badBatch', 'ResolvedBindings must be a struct array with variable or field.');
            end
            for k = 1:numel(given)
                g = given(k);
                field = '';
                if isfield(g, 'field') && ~isempty(g.field)
                    field = strtrim(char(g.field));
                end
                v = struct('node', '', 'name', '');
                if isfield(g, 'variable') && ~isempty(g.variable)
                    v = g.variable;
                end
                if isempty(field) && (~isstruct(v) || ~isfield(v, 'node') || ~isfield(v, 'name') || ...
                        (isempty(strtrim(char(v.node))) && isempty(strtrim(char(v.name)))))
                    error('did2:database:badBatch', ...
                        'ResolvedBindings(%d).variable must be a {node, name} term (or give its field).', k);
                end
                key = did2.database.sqlitedb.bindingKey(v, field);
                if ~any(strcmp({out.key}, key))
                    out(end+1).key = key; %#ok<AGROW>
                end
            end
        end

        function rows = emptyStagedRows()
            rows = struct('label', {}, 'definition', {}, 'ontology', {}, 'node', {}, ...
                'staged_by', {}, 'staged_at', {}, 'commit_id', {}, 'resolved_node', {}, ...
                'resolved_at', {}, 'resolved_commit_id', {});
        end

        function out = termEntries(given, what, required, optional)
            % commitBatch's StagedTerms or ResolvedTerms as a struct array
            % with every REQUIRED and OPTIONAL field as trimmed text (''
            % when an optional one is absent); did2:database:badBatch when
            % a required one is missing or blank, or a field is not text.
            % A label given twice is kept once.
            names = [required, optional];
            out = cell2struct(cell(numel(names), 0), names, 1);
            out = reshape(out, 1, 0);
            if isempty(given)
                return;
            end
            if isa(given, 'table')
                given = table2struct(given);
            end
            if iscell(given)
                given = [given{:}];
            end
            if ~isstruct(given)
                error('did2:database:badBatch', '%s must be a struct array or a table.', what);
            end
            for k = 1:numel(given)
                e = cell2struct(repmat({''}, numel(names), 1), names, 1);
                for f = 1:numel(names)
                    if ~isfield(given(k), names{f})
                        continue;
                    end
                    v = given(k).(names{f});
                    if isstring(v)
                        v = char(v);
                    end
                    if isempty(v)
                        v = '';
                    end
                    if ~(ischar(v) && (isempty(v) || isrow(v)))
                        error('did2:database:badBatch', '%s(%d).%s must be text.', what, k, names{f});
                    end
                    e.(names{f}) = strtrim(v);
                end
                for f = 1:numel(required)
                    if isempty(e.(required{f}))
                        error('did2:database:badBatch', '%s(%d) needs a %s.', what, k, required{f});
                    end
                end
                if ~any(strcmp({out.label}, e.label))
                    out(end+1) = e; %#ok<AGROW>
                end
            end
        end

        function p = provSummary(commits)
            % a W3C PROV-JSON summary of commit rows (releaseProvenance)
            p = struct('prefix', struct('did', 'urn:did:', 'prov', 'http://www.w3.org/ns/prov#'), ...
                'entity', struct(), 'activity', struct(), 'agent', struct(), ...
                'wasGeneratedBy', struct(), 'wasAssociatedWith', struct(), 'used', struct());
            n = 0;
            for k = 1:numel(commits)
                c = commits(k);
                act = matlab.lang.makeValidName(['commit_' c.commit_id]);
                p.activity.(act) = struct('prov_id', ['did:commit/' c.commit_id], ...
                    'prov_endTime', c.committed_at, 'call', c.call, 'notes', c.notes);
                agents = {};
                if ~isempty(c.by)
                    agents{end+1} = struct('key', matlab.lang.makeValidName(['agent_' c.by]), ...
                        'value', struct('prov_label', c.by, 'prov_type', 'prov:Person')); %#ok<AGROW>
                end
                if ~isempty(c.software)
                    sw = strtrim([c.software ' ' c.software_version]);
                    agents{end+1} = struct('key', matlab.lang.makeValidName(['software_' sw]), ...
                        'value', struct('prov_label', sw, 'prov_type', 'prov:SoftwareAgent')); %#ok<AGROW>
                end
                for a = 1:numel(agents)
                    p.agent.(agents{a}.key) = agents{a}.value;
                    n = n + 1;
                    p.wasAssociatedWith.(sprintf('assoc_%d', n)) = struct( ...
                        'prov_activity', act, 'prov_agent', agents{a}.key);
                end
                % one entity and one `used` per input file ([files belong to
                % the data they hold], Jess Haley, 2026-12-27); c.inputs
                % holds a commit's one-file columns as a list of one when it
                % predates the list (commitRowOf)
                for i = 1:numel(c.inputs)
                    in = c.inputs(i);
                    inKey = matlab.lang.makeValidName(sprintf('input_%s_%d', c.commit_id, i));
                    p.entity.(inKey) = struct('prov_label', in.name, 'sha256', in.sha256, ...
                        'path', in.path, 'kept', in.copy);
                    n = n + 1;
                    p.used.(sprintf('used_%d', n)) = struct('prov_activity', act, 'prov_entity', inKey);
                end
                for w = 1:numel(c.written)
                    ent = matlab.lang.makeValidName(sprintf('doc_%s_v%d', c.written(w).id, c.written(w).version));
                    p.entity.(ent) = struct('prov_id', sprintf('did:%s@%d', c.written(w).id, c.written(w).version), ...
                        'operation', c.written(w).operation);
                    n = n + 1;
                    p.wasGeneratedBy.(sprintf('gen_%d', n)) = struct('prov_entity', ent, 'prov_activity', act);
                end
            end
        end

        function r = batchRefusal(list, index, id, err)
            % one row of commitBatch's `refusals`
            r = struct('list', char(list), 'index', double(index), 'id', char(id), ...
                'code', char(err.identifier), 'message', char(err.message));
        end

        function report = noteBatchId(report, seen, list, index, id)
            % records ID in SEEN (a containers.Map, a handle), or a
            % did2:database:duplicateInBatch refusal when it is already there
            if isKey(seen, id)
                first = seen(id);
                report.refusals(end+1) = did2.database.sqlitedb.batchRefusal(list, index, id, ...
                    MException('did2:database:duplicateInBatch', ...
                    'Document "%s" is given more than once in this batch (first as %s %d).', ...
                    id, first{1}, first{2}));
            else
                seen(id) = {list, index};
            end
        end

        function v = versionOfStruct(s)
            % a body's version, as versionSQL reads it: 1 when it states none
            v = 1;
            if isfield(s, 'version') && isnumeric(s.version) && isscalar(s.version)
                v = double(s.version);
            end
        end

        function note = stagedRegistryNote(ix, name)
            % what the term registry IX holds under NAME, for stagedTermsInUse
            if ~ix.present
                note = 'no term registry';
                return;
            end
            [e, rows] = did2.schema.termByName(ix, name, {}, 'OnAmbiguous', 'empty');
            if isempty(rows)
                note = 'not registered';
                return;
            end
            if isempty(e)
                % a name several registered terms share: every node
                note = did2.schema.ambiguousTermNameText(name, rows);
            elseif isempty(strtrim(char(e.node)))
                note = 'staged';
            else
                note = sprintf('registered as %s', char(e.node));
            end
        end

        function msg = stagedTermsMessage(st)
            % createRelease's refusal text: every staged term, the documents
            % holding it (the first ten ids of each)
            parts = cell(1, numel(st.terms));
            for k = 1:numel(st.terms)
                t = st.terms(k);
                shown = t.ids(1:min(10, numel(t.ids)));
                more = '';
                if numel(t.ids) > numel(shown)
                    more = sprintf(' and %d more', numel(t.ids) - numel(shown));
                end
                parts{k} = sprintf('"%s" (%s) in %d document(s): %s%s', t.name, t.registry, ...
                    t.documents, strjoin(shown, ', '), more);
            end
            msg = strjoin(parts, '; ');
        end

        function msg = stagedBindingsMessage(sb)
            % createRelease's refusal text: every open staged binding in use
            % and how many documents use it
            parts = cell(1, numel(sb.bindings));
            for k = 1:numel(sb.bindings)
                x = sb.bindings(k);
                what = x.key;
                if ~isempty(x.variable.name) && isempty(x.field)
                    what = sprintf('%s (%s)', x.variable.name, x.key);
                end
                parts{k} = sprintf('%s, %s, in %d document(s)', what, x.kind, x.documents);
            end
            msg = strjoin(parts, '; ');
        end

        function sql = versionSQL(col)
            % the SQL of a stored body's version: its top-level `version`,
            % 1 when it states none ([documents are versioned]: every
            % migrated document is version 1)
            sql = ['COALESCE(json_extract(' col ', ''$.version''), 1)'];
        end

        function s = stampVersion(s, version, reason, by)
            % S with the version fields of a new version: `version`,
            % `version_reason`, and `version_by` when BY is given (an old
            % one is dropped otherwise)
            s.version = version;
            s.version_reason = char(reason);
            if ~isempty(strtrim(char(by)))
                s.version_by = char(by);
            elseif isfield(s, 'version_by')
                s = rmfield(s, 'version_by');
            end
        end

        function sql = storedSessionSQL()
            % the SQL expression, for a row of `documents`, of the session id
            % the document itself stores: a carried did_v1 document's
            % base.session_id as the session index records it (via
            % 'base.session_id'), else its `session_id` edge, else NULL. The
            % documents table has no session_id column, which held the field
            % or the edge ([session membership is its own table]).
            sql = ['COALESCE((SELECT sm.session_id FROM session_membership sm ' ...
                'WHERE sm.document_id = documents.id AND sm.via = ''base.session_id'' ' ...
                'ORDER BY sm.session_id LIMIT 1), ' ...
                '(SELECT e.document_id FROM depends_on e ' ...
                'WHERE e.doc_id = documents.id AND e.name = ''session_id'' ' ...
                'ORDER BY e.document_id LIMIT 1))'];
        end

        function tf = namesSessionId(ss)
            % does the search structure SS hold a term on base.session_id
            % (at any depth of and / or)? Its compiled form reads the
            % session index (did2.database.compileQuery, BASE.SESSION_ID).
            tf = false;
            for k = 1:numel(ss)
                if iscell(ss); e = ss{k}; else; e = ss(k); end
                if ~isstruct(e) || ~isfield(e, 'field')
                    continue;
                end
                if strcmp(char(e.field), 'base.session_id')
                    tf = true;
                    return;
                end
                if isfield(e, 'operation') && any(strcmp(char(e.operation), {'or', '~or'}))
                    if did2.database.sqlitedb.namesSessionId(e.param1) ...
                            || did2.database.sqlitedb.namesSessionId(e.param2)
                        tf = true;
                        return;
                    end
                end
            end
        end

        function c = textColumn(r, field)
            % the text column FIELD of mksqlite rows R, as a 1 x N cellstr
            c = {};
            if isempty(r)
                return;
            end
            c = reshape(cellfun(@char, {r.(field)}, 'UniformOutput', false), 1, []);
        end

        function v = mapGet(m, key)
            % a count map's value at KEY, 0 when absent
            v = 0;
            if isKey(m, key); v = m(key); end
        end

        function tf = declaresName(classDef, listName, name)
            % does the class definition's FIELDS or DEPENDS_ON list declare NAME?
            tf = false;
            if ~isfield(classDef, listName) || isempty(classDef.(listName))
                return;
            end
            l = classDef.(listName);
            if isstruct(l); l = num2cell(l); end
            for k = 1:numel(l)
                if isstruct(l{k}) && isfield(l{k}, 'name') && strcmp(char(l{k}.name), name)
                    tf = true;
                    return;
                end
            end
        end

        function groups = groupRows(r, field, ids)
            % for each id of IDS (1 x N), the indices into R of the rows
            % whose FIELD is that id, in R's order
            groups = repmat({zeros(1, 0)}, 1, numel(ids));
            if isempty(r)
                return;
            end
            keys = cellfun(@char, {r.(field)}, 'UniformOutput', false);
            [tf, loc] = ismember(keys, ids);
            rowIdx = find(tf);
            if isempty(rowIdx)
                return;
            end
            g = accumarray(reshape(loc(tf), [], 1), reshape(rowIdx, [], 1), [numel(ids), 1], ...
                @(x) {reshape(sort(x), 1, [])});
            for k = 1:numel(ids)
                if ~isempty(g{k})
                    groups{k} = g{k};
                end
            end
        end

        function v = firstDecoded(j)
            % the first non-null element of the JSON array text J (a
            % json_array of json_extract results), decoded; [] when none
            v = [];
            if ~ischar(j) || isempty(j)
                return;
            end
            try
                a = jsondecode(j);
            catch
                return;
            end
            if isstruct(a)
                v = a(1);
            elseif iscell(a)
                for k = 1:numel(a)
                    if ~isempty(a{k})
                        v = a{k};
                        return;
                    end
                end
            elseif ~isempty(a) && ~isnumeric(a)
                v = a;
            end
        end

        function V = placeRows(V, r, cols, kinds, allElements, base)
            % searchValues: place sidecar rows R (fields di and pj, 0-based
            % positions of the document and the path; elem_index;
            % value_text; value_num; num_null) into the documents x paths
            % cell V; COLS maps pj to V's column. With ALLELEMENTS a column
            % gets, per document, a 1xM cell in element order, M the largest
            % elem_index among that document's rows on paths of the same
            % array (BASE{j}, the path before '['), '' / [] where an element
            % has none; a document with no such row keeps V's value ({}).
            if isempty(r)
                return;
            end
            di = double([r.di]) + 1;
            col = reshape(cols(double([r.pj]) + 1), 1, []);
            texts = {r.value_text};
            texts(~cellfun(@ischar, texts)) = {''};
            nums = num2cell(double([r.value_num]));
            nums(logical([r.num_null])) = {[]};
            if ~allElements
                for j = unique(col)
                    on = col == j;
                    if strcmp(kinds{j}, 'num'); vals = nums(on); else; vals = texts(on); end
                    V(sub2ind(size(V), di(on), repmat(j, 1, nnz(on)))) = vals;
                end
                return;
            end
            ei = double([r.elem_index]);
            [ub, ~, bi] = unique(base(col));
            M = accumarray([di(:) bi(:)], ei(:), [size(V, 1) numel(ub)], @max, 0);
            for j = unique(col)
                on = col == j;
                Mj = M(:, strcmp(ub, base{j}));
                flat = repmat({did2.database.sqlitedb.missingOf(kinds{j})}, 1, sum(Mj));
                offs = [0; cumsum(Mj(1:end-1))];
                if strcmp(kinds{j}, 'num'); vals = nums(on); else; vals = texts(on); end
                flat(reshape(offs(di(on)), 1, []) + ei(on)) = vals;
                parts = mat2cell(flat, 1, Mj.');
                has = Mj > 0;
                V(has, j) = parts(has);
            end
            % the other paths of an array a document has rows on are padded
            % to its M as well
            for j = find(~cellfun(@isempty, base))
                if any(col == j); continue; end
                k = find(strcmp(ub, base{j}));
                if isempty(k); continue; end
                Mj = M(:, k);
                for d = find(Mj > 0).'
                    V{d, j} = repmat({did2.database.sqlitedb.missingOf(kinds{j})}, 1, Mj(d));
                end
            end
        end

        function v = structPaths(s, paths)
            % searchJson's values from a rebuilt document's struct S
            v = cell(1, numel(paths));
            for j = 1:numel(paths)
                parts = strsplit(paths{j}, '.');
                x = s;
                for i = 1:numel(parts)
                    if isstruct(x) && isscalar(x) && isfield(x, parts{i})
                        x = x.(parts{i});
                    else
                        x = [];
                        break;
                    end
                end
                v{j} = x;
            end
        end

        function x = missingOf(kind)
            % searchValues' missing value: [] for a number, '' otherwise
            if strcmp(kind, 'num'); x = []; else; x = ''; end
        end

        function x = leafOf(values, kind)
            % one resolved value as searchValues reports it
            x = did2.database.sqlitedb.missingOf(kind);
            if ~isscalar(values); return; end
            y = values{1};
            if (strcmp(kind, 'text') || strcmp(kind, 'any')) && (ischar(y) || (isstring(y) && isscalar(y)))
                x = char(y);
            elseif (strcmp(kind, 'num') || strcmp(kind, 'any')) && (isnumeric(y) || islogical(y)) ...
                    && isscalar(y) && ~isnan(double(y))
                x = double(y);
            end
        end

        function x = sidecarValue(row, kind)
            % a sidecar row's value as searchValues reports it
            if strcmp(kind, 'num')
                x = row.value_num;
                if ~(isnumeric(x) && isscalar(x)); x = []; else; x = double(x); end
            else
                x = row.value_text;
                if ~ischar(x); x = ''; end
            end
        end

        function [v, isNull] = jsonExtractValue(x)
            % What json_extract(body, '$.path') returns for a field whose
            % MATLAB value is X, in the body as jsonencode writes it:
            % text, a number (a logical as 1/0), or the JSON of anything
            % else. NaN is written as the literal NaN (did2.document/toJSON),
            % which json_extract reads as JSON null: ISNULL. Infinity and
            % -Infinity read as a real infinity, so they are values.
            arguments
                x % any MATLAB value of a body field
            end

            isNull = false;
            if ischar(x)
                v = x;
            elseif isstring(x) && isscalar(x)
                v = char(x);
            elseif (isnumeric(x) || islogical(x)) && isscalar(x)
                v = double(x);
                isNull = isnan(v);
            else
                v = jsonencode(x);
            end
        end

        function f = mainFile(dbid)
            % mainFile - the file SQLite reports for dbid's main database
            %
            % Errors when dbid is not open (mksqlite: "database not open").
            arguments
                dbid {mustBeNumeric}
            end

            rows = mksqlite(dbid, 'PRAGMA database_list');
            f = '';
            for k = 1:numel(rows)
                if strcmp(rows(k).name, 'main')
                    f = char(rows(k).file);
                    return;
                end
            end
        end

        function list = asList(x)
            % a struct array or a cell array -> a cell array of structs
            if isempty(x)
                list = {};
            elseif iscell(x)
                list = reshape(x, 1, []);
            else
                list = num2cell(reshape(x, 1, []));
            end
        end

        function v = fieldOr(s, name, default)
            if isstruct(s) && isfield(s, name) && ~isempty(s.(name))
                v = s.(name);
            else
                v = default;
            end
        end

        function out = serialisePathSet(paths)
            % Encode a cellstr path set as a newline-delimited string.
            % Newline-joining sidesteps the jsondecode-shape variability
            % (string array vs char matrix vs cell array) that JSON
            % would otherwise introduce; queryable paths never contain
            % newlines themselves. The empty set is stored as the
            % literal '<none>' sentinel so the meta column's NOT NULL
            % constraint doesn't trip on a binding-as-NULL of MATLAB ''.
            if isempty(paths)
                out = '<none>';
                return;
            end
            out = strjoin(paths(:)', char(10));
        end

        function paths = deserialisePathSet(text)
            paths = {};
            if isempty(text)
                return;
            end
            text = char(text);
            if strcmp(text, '<none>')
                return;
            end
            parts = strsplit(text, char(10));
            paths = parts(~cellfun('isempty', parts));
        end

        function out = computeHash(text)
            % Lightweight, dependency-free content hash for body_hash.
            try
                md = java.security.MessageDigest.getInstance('SHA-256');
                bytes = md.digest(uint8(text));
                hex = lower(reshape(dec2hex(typecast(bytes, 'uint8'), 2).', 1, []));
                out = char(hex);
            catch
                out = sprintf('len-%d', numel(text));
            end
        end
    end
end
