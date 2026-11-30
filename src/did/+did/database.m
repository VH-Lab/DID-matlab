classdef (Abstract) database < matlab.mixin.SetGet   %#ok<*AGROW>
    % did.database: Abstract superclass for all did.database implementations
    %
    % did.database defines the API for the DID database system.
    % Applications/users interact with its public methods.
    %
    % Developers who create subclass implementations of the did.database class should
    % override the corresponding do_* methods, which are called by the public methods.
    %
    % Properties (read-only):
    %   connection - Database connection details (e.g. file/folder name or a struct)
    %   dbid       - Database ID (set by the specific implementation class)
    %   version    - Database version (set by the specific implementation class)
    %   current_branch_id - Branch ID that we are currently viewing/editing
    %   frozen_branch_ids - Cell array of ids of branches that cannot be modified
    %
    % Properties (read/write):
    %   debug      - Whether to display debug info in console (default: false)
    %
    % Public methods with a default implementation that should not be overloaded:
    %   database - Create a new database object with no branches initially
    %
    %   all_branch_ids     - Return a cell-array of all branch IDs in the database
    %   add_branch         - Create a new branch, at the current or specified branch
    %   set_branch         - Set the current branch used by subsequent queries/actions
    %   get_branch         - Return current branch, used by subsequent queries/actions
    %   get_branch_parent  - Return the parent branch of the current/specified branch
    %   get_sub_branches   - Return array of sub-branches of current/specified branch
    %   freeze_branch      - Mark a branch as protected from further modification
    %   is_branch_editable - Is current/specified branch locked for modification?
    %   delete_branch      - Delete the current or specified branch, if not frozen
    %   display_branches   - Display branches hierarchy under specified branch
    %
    %   all_doc_ids - Return a cell-array of all document IDs in the database
    %   get_doc_ids - Return a cell-array of all document IDs in the specific branch
    %   add_docs    - Add did.document(s) to the current or specified branch
    %   get_docs    - Return did.document(s) that match the specified document ID(s)
    %   remove_docs - Remove did.document(s) from the current or specified branch
    %   open_doc    - Return a did.file.fileobj wrapper for a file in a did.document
    %   close_doc   - Close an open did.binarydoc
    %
    %   get_preference_names - return cell-array of defined database pref names
    %   set_preference - set new value to a preference name in this database
    %   get_preference - get the value of a preference name in this database
    %
    %   search - Search current/specified branch for did.document(s) matching a did.query
    %   run_sql_query - Run the specified SQL query in the database, return results
    %
    % Protected methods with a default implementation that *MAY* be overloaded:
    %   do_search            - core logic for database.search()
    %   do_close_doc         - core logic for database.close_doc()
    %   open_db              - opens the database for subsequent queries
    %   close_db             - close the database
    %   delete - destructor (typically closes the database connection/file, if open)
    %
    % Protected methods that *MUST* be overloaded by specific subclass implementations:
    %   do_run_sql_query     - core logic for database.run_sql_query()
    %
    %   do_get_branch_ids    - core logic for database.all_branch_ids()
    %   do_add_branch        - core logic for database.add_branch()
    %   do_delete_branch     - core logic for database.delete_branch()
    %   do_get_branch_parent - core logic for database.get_branch_parent()
    %   do_get_sub_branches  - core logic for database.get_sub_branches()
    %
    %   do_get_doc_ids       - core logic for database.get_doc_ids()
    %   do_add_doc           - core logic for database.add_docs(),    for a single doc
    %   do_get_doc           - core logic for database.get_doc(),     for a single doc
    %   do_open_doc          - core logic for database.open_doc(),    for a single doc
    %   do_remove_doc        - core logic for database.remove_docs(), for a single doc

    % Read-only properties
    properties (SetAccess=protected, GetAccess=public)
        connection % A variable or struct describing the connection parameters of the database; may be a simple file path
        version    % Database version

        current_branch_id = '' % The branch ID that we are viewing/editing at the moment
        frozen_branch_ids = {} % Cell array of ids of branches that cannot be modified
    end % properties

    properties (SetAccess=protected, GetAccess=public, Transient)
        dbid       % Database ID
    end

    properties (Access=protected)
        preferences
    end % properties

    properties (Constant, Access=protected)
        % Most document ids that search_doc_ids lists in one SQL query, when
        % it restricts a search term to candidate documents
        maxSearchCandidates = 1000
        % Most OR operands that search_or_operands searches in one SQL
        % query. SQLite allows 500 SELECTs in a compound SELECT and an
        % expression depth of 1000 by default; this stays well below both.
        maxOrBatchTerms = 200
    end % properties

    % Public read/write properties
    properties (Access=public, Transient)
        debug (1,1) logical = false  % Display debug info in console? (default: false)
    end % properties

    % Main database constructor, destructor
    methods
        function database_obj = database(connection)
            % DATABASE - create a new DATABASE
            %
            % DATABASE_OBJ = DATABASE(...)
            %
            % Creates a new DATABASE object
            arguments
                connection = ''
            end

            branchId = '';

            database_obj.connection = connection;
            database_obj.current_branch_id = branchId;
            database_obj.preferences = containers.Map;
        end % database

        function delete(database_obj)
            try database_obj.close(); catch, end
        end
    end

    % Database open/close
    methods
        function [hCleanup, filename] = open(database_obj)
            % open - Open the underlying database for subsequent SQL queries
            %
            % This is a public method that uses the internal open_db() method,
            % which is typically overloaded by the specific db implementation.
            %
            % If (and only if!) output arg(s) is/are requested, return:
            %   - hCleanup - function handle to close db when hCleanup is deleted/cleared
            %   - filename - the underlying database's filename
            if nargout > 1
                [hCleanup, filename] = database_obj.open_db();
            elseif nargout
                hCleanup = database_obj.open_db();
            else
                database_obj.open_db();
            end
        end

        function close(database_obj)
            % close - Close the underlying database
            %
            % This is a public method that uses the internal close_db() method,
            % which is typically overloaded by the specific db implementation.
            database_obj.close_db();
        end
    end

    % Branch-related methods
    methods
        function branch_ids = all_branch_ids(database_obj)
            % ALL_BRANCH_IDS - return all branch IDs for a DID database
            %
            % BRANCH_IDS = ALL_BRANCH_IDS(DATABASE_OBJ)
            %
            % Return a cell array of all branch IDs in the database.
            % If there are no branches, an empty cell array is returned.

            branch_ids = database_obj.do_get_branch_ids();
        end % all_branch_ids()

        function add_branch(database_obj, branch_id, parent_branch_id)
            % ADD_BRANCH - Adds a new database branch based on specified parent branch
            %
            % ADD_BRANCH(DATABASE_OBJ, BRANCH_ID, [PARENT_BRANCH_ID])
            %
            % Adds a new branch with the specified BRANCH_ID to the database,
            % based on (duplicating) the specified PARENT_BRANCH_ID.
            % If PARENT_BRANCH_ID is empty or not specified, the current branch is used.
            %
            % An error is generated if PARENT_BRANCH_ID does not exist in the
            % database, or if BRANCH_ID already exists in the database, or if
            % the specified BRANCH_ID is empty or not a string.
            %
            % The current database branch is set to the newly-created BRANCH_ID.

            % If parent_branch_id was not specified, use the current branch
            if nargin < 3 || isempty(parent_branch_id)
                parent_branch_id = database_obj.current_branch_id;
            end

            % Ensure branch IDs validity
            [branch_id, branch_ids] = database_obj.validate_branch_id(branch_id, false);
            if ismember(branch_id, branch_ids)
                error('DID:Database:InvalidBranch','Branch id "%s" already exists in the database',branch_id);
            elseif ~ismember(parent_branch_id, branch_ids) && ~isempty(parent_branch_id)
                error('DID:Database:InvalidBranch','Parent branch id "%s" does not exist in the database',parent_branch_id);
            end

            % Add the new branch to the database
            if ~isempty(parent_branch_id) %only check if not empty
                parent_branch_id = database_obj.validate_branch_id(parent_branch_id);
            end
            database_obj.do_add_branch(branch_id, parent_branch_id);

            % The new branch was successfully added - set current branch to it
            database_obj.current_branch_id = branch_id;
        end % add_branch()

        function set_branch(database_obj, branch_id)
            % SET_BRANCH - Sets the current database branch
            %
            % SET_BRANCH(DATABASE_OBJ, BRANCH_ID)
            %
            % Sets the current database branch to the specified BRANCH_ID.
            % An error is generated if BRANCH_ID does not exist in the database.

            % Ensure branch IDs validity
            branch_id = database_obj.validate_branch_id(branch_id);

            % Update the current database branch
            database_obj.current_branch_id = branch_id;
        end % set_branch()

        function branch_id = get_branch(database_obj)
            % GET_BRANCH - Returns the current database branch
            %
            % BRANCH_ID = GET_BRANCH(DATABASE_OBJ)

            % Return the current database branch
            branch_id = database_obj.current_branch_id;
        end % get_branch()

        function parent_branch_id = get_branch_parent(database_obj, branch_id)
            % GET_BRANCH_PARENT - Return the id of the specified branch's parent
            %
            % PARENT_BRANCH_ID = GET_BRANCH_PARENT(DATABASE_OBJ, [BRANCH_ID])
            %
            % Returns the ID of the parent branch for the specified BRANCH_ID.
            % If BRANCH_ID is empty or not specified, the current branch is used.
            % An error is generated if BRANCH_ID does not exist in the database.

            % If branch_id was not specified, use the current branch
            if nargin < 2 || isempty(branch_id)
                branch_id = database_obj.current_branch_id;
            end

            % Ensure branch IDs validity
            branch_id = database_obj.validate_branch_id(branch_id);

            % Get the branch'es parent branch id
            parent_branch_id = database_obj.do_get_branch_parent(branch_id);
        end % get_branch_parent()

        function branch_ids = get_sub_branches(database_obj, branch_id)
            % GET_SUB_BRANCHES - Return the IDs of sub-branches of a branch
            %
            % BRANCH_IDS = GET_SUB_BRANCHES(DATABASE_OBJ, [BRANCH_ID])
            %
            % Returns the ID of sub-branches for the specified BRANCH_ID.
            % If BRANCH_ID is empty or not specified, the current branch is used.
            % An error is generated if BRANCH_ID does not exist in the database.

            % If branch_id was not specified, use the current branch
            if nargin < 2 || isempty(branch_id)
                branch_id = database_obj.current_branch_id;
            end

            % Ensure branch IDs validity
            branch_id = database_obj.validate_branch_id(branch_id);

            % Get the branch's sub-branch ids
            branch_ids = database_obj.do_get_sub_branches(branch_id);
        end % get_sub_branches()

        function freeze_branch(database_obj, branch_id)
            % FREEZE_BRANCH - Freeses specified branch from further modification
            %
            % FREEZE_BRANCH(DATABASE_OBJ, [BRANCH_ID])
            %
            % Indicates the specified BRANCH_ID as protected from modification.
            % If BRANCH_ID is empty or not specified, the current branch is used.
            % An error is generated if BRANCH_ID does not exist in the database.

            % If branch_id was not specified, use the current branch
            if nargin < 2 || isempty(branch_id)
                branch_id = database_obj.current_branch_id;
            end

            % Ensure branch IDs validity
            branch_id = database_obj.validate_branch_id(branch_id);

            % Add the branch to the list of frozen branches
            database_obj.frozen_branch_ids = unique([database_obj.frozen_branch_ids branch_id]);
        end % freeze_branch()

        function tf = is_branch_editable(database_obj, branch_id)
            % IS_BRANCH_EDITABLE - Returns true if branch has no sub-branches and is not frozen
            %
            % TF = IS_BRANCH_EDITABLE(DATABASE_OBJ, [BRANCH_ID])
            %
            % Returns a logical true/false flag indicating whether the specified
            % BRANCH_ID can be modified/deleted (not frozen and no sub-branches).
            % If BRANCH_ID is empty or not specified, the current branch is used.
            % An error is generated if BRANCH_ID does not exist in the database.

            % If branch_id was not specified, use the current branch
            if nargin < 2 || isempty(branch_id)
                branch_id = database_obj.current_branch_id;
            end

            % Ensure branch IDs validity
            branch_id = database_obj.validate_branch_id(branch_id);

            % Branch is editable only if it's not frozen AND has no sub-branches
            tf = ~ismember(branch_id, database_obj.frozen_branch_ids) && ...
                isempty(database_obj.do_get_sub_branches(branch_id));
        end % is_branch_editable()

        function delete_branch(database_obj, branch_id)
            % DELETE_BRANCH - Deletes the specified branch from the database
            %
            % DELETE_BRANCH(DATABASE_OBJ, [BRANCH_ID])
            %
            % Removes all documents in the specified BRANCH_ID and then deletes
            % the branch itself.
            % If BRANCH_ID is empty or not specified, the current branch is used.
            %
            % An error is generated if BRANCH_ID does not exist in the database,
            % or if the branch is marked as frozen or has any sub-branches.
            %
            % The current database branch is set to the root BRANCH_ID if the
            % deleted branch was the current branch.

            % If branch_id was not specified, use the current branch
            if nargin < 2 || isempty(branch_id)
                branch_id = database_obj.current_branch_id;
            end

            % Ensure branch IDs validity
            [branch_id, branch_ids] = database_obj.validate_branch_id(branch_id);
            if ismember(branch_id, database_obj.frozen_branch_ids)
                error('DID:Database:FrozenBranch','Branch id "%s" is frozen and cannot be deleted',branch_id);
            elseif ~isempty(database_obj.get_sub_branches(branch_id))
                error('DID:Database:ParentBranch','Branch id "%s" has sub-branches and cannot be deleted',branch_id);
            end

            % Delete the branch from the database
            database_obj.do_delete_branch(branch_id)

            % Remove the branch from the list of frozen branches
            database_obj.frozen_branch_ids = setdiff(database_obj.frozen_branch_ids,branch_id);

            % If this was the current branch, update the current branch to root
            if isequal(database_obj.current_branch_id, branch_id)
                database_obj.current_branch_id = branch_ids{1};
                if isequal(database_obj.current_branch_id, branch_id)
                    % Root branch was deleted - reset current branch id to none
                    database_obj.current_branch_id = '';
                end
            end
        end % delete_branch()

        function display_branches(database_obj, branch_id)
            % DISPLAY_BRANCHES - Display branches hierarchy under specified branch
            %
            % DISPLAY_BRANCHES(DATABASE_OBJ, [BRANCH_ID])
            %
            % Display all branches whose ancestor is the specified BRANCH_ID.
            % If BRANCH_ID is empty or not specified, the current branch is used.
            % An error is generated if BRANCH_ID does not exist in the database.

            % If branch_id was not specified, use the current branch
            if nargin < 2 || isempty(branch_id)
                branch_id = database_obj.current_branch_id;
            end

            % Ensure branch IDs validity
            branch_id = database_obj.validate_branch_id(branch_id);

            % Display the hierarchy recursively
            display_sub_branches(branch_id, 0);

            function display_sub_branches(branch_id,indent)
                % Display the current branch
                disp([repmat('  ',1,indent) ' - ' branch_id])

                % Loop over all sub-branches of this branch
                sub_ids = database_obj.get_sub_branches(branch_id);
                for i = 1 : numel(sub_ids)
                    display_sub_branches(sub_ids{i},indent+1)
                end
            end
        end % set_branch()
    end

    % Document-related methods
    methods
        function doc_ids = all_doc_ids(database_obj)
            % ALL_DOC_IDS - return all document IDs for a DID database
            %
            % DOC_IDS = ALL_DOC_IDS(DATABASE_OBJ)
            %
            % Return a cell array of all document IDs in the database.
            % If there are no documents, an empty cell array is returned.

            doc_ids = database_obj.do_get_doc_ids();
        end % all_branch_ids()

        function doc_ids = get_doc_ids(database_obj, branch_id)
            % GET_DOC_IDS - return all document identifiers in a database branch
            %
            % DOC_IDS = GET_DOC_IDS(DATABASE_OBJ, [BRANCH_ID])
            %
            % Return all document unique reference strings as a cell array of
            % strings. If there are no documents, empty is returned.
            %
            % If BRANCH_ID is empty or not specified, the current branch is used.

            % If branch_id was not specified, use the current branch
            if nargin < 2 || isempty(branch_id)
                branch_id = database_obj.current_branch_id;
            end

            % Ensure branch IDs validity
            branch_id = database_obj.validate_branch_id(branch_id);

            % Get the doc_ids within the specified branch from the database
            doc_ids = database_obj.do_get_doc_ids(branch_id);
        end % all_doc_ids()

        function add_docs(database_obj, document_objs, branch_id, options)
            % ADD_DOCS - add did.document object(s) to the specified branch
            %
            % ADD_DOCS(DATABASE_OBJ, DOCUMENT_OBJS, [BRANCH_ID], [PARAMETERS...])
            %
            % Adds the DOCUMENT_OBJS to the specified BRANCH_ID, subject to a
            % schema validation check. DOCUMENT_OBJS may be a single did.document
            % object, struct, or an array of such (either regular or cell array).
            %
            % If BRANCH_ID is empty or not specified, the current branch is used.
            %
            % An error is generated if the branch is frozen and cannot be modified.
            %
            % Optional PARAMETERS may be specified as P-V pairs of parameter name
            % followed by parameter value. The following parameters are accepted:
            %   - 'OnDuplicate' - followed by 'ignore', 'warn', or 'error' (default)
            %   - 'Validate' - followed by false or true (default)
            %   - 'OnDeletedId' - followed by 'error' (default) or 'restore'.
            %       What to do with a document whose id was previously
            %       removed from every branch and so was retired (issue #55).
            %       'error' refuses it, as always. 'restore' un-retires the
            %       id and adds the document; use it only when the document
            %       is the SAME document coming back -- re-fetched from a
            %       remote copy, say (NDI-matlab issue #1238) -- never to
            %       give an old id to a new document.
            %   - 'customFileHandler' - a function handle used to retrieve a
            %       file whose location is not a local path (e.g. 'ndicloud').
            %       It is called as HANDLER(DESTPATH, SOURCEPATH) and must
            %       produce a local file at DESTPATH. A handler declared with
            %       three or more inputs (or with varargin) is instead called
            %       as HANDLER(DESTPATH, SOURCEPATH, CONTEXT), receiving a
            %       scalar struct with per-call document context
            %       (documentId, filename, seriesName, uid, mode) so it can
            %       batch across a document. See DID-matlab issue #186 and
            %       did.implementations.sqlitedb.dispatchCustomFileHandler.
            %       DID retrieves no remote file itself; a downstream package
            %       supplies retrieval through this handler. Only locations
            %       marked for ingestion are retrieved here, which for remote
            %       locations is rare -- ingest defaults to 0 for 'url' and
            %       'ndicloud'.
            %
            % See also: DID.DATABASE/OPEN_DOC, which takes the same handler.
            arguments
                database_obj
                document_objs
                branch_id = ''
                options.OnDuplicate {mustBeMember(options.OnDuplicate,{'ignore','warn','error'})} = 'error'
                options.Validate {mustBeNumericOrLogical} = true
                options.OnDeletedId {mustBeMember(options.OnDeletedId,{'error','restore'})} = 'error'
                options.customFileHandler = []
            end

            % Ensure we got a valid input doc object
            if isempty(document_objs)
                return; % nothing to do
            else
                % Ensure all documents are either a struct or did.document object
                for idx = 1 : numel(document_objs)
                    doc = document_objs(idx);
                    if iscell(doc), doc = doc{1}; end
                    if ~(isa(doc,'did.document') || isa(doc,'ndi.document')) && ~isstruct(doc)
                        error('DID:Database:InvalidDoc','Invalid doc specified in did.database.add_docs() call - must be a valid did.document object');
                    end
                end
            end

            % If branch_id was not specified, use the current branch
            if isempty(branch_id)
                branch_id = database_obj.current_branch_id;
            end

            % Open the database, if it is not already open (performance)
            hCleanup = database_obj.open(); %#ok<NASGU>

            % Is validation requested?
            doValidation = options.Validate;

            % Keep the rollback journal in memory if no validation requested.
            % It used to be turned OFF, but each document is now added in one
            % transaction (sqlitedb/beginWrite), and with journal_mode=OFF
            % SQLite's ROLLBACK "behaves in an undefined way". MEMORY keeps
            % the speed of not writing a journal file and a working rollback.
            if ~doValidation
                try
                    database_obj.run_sql_query('pragma journal_mode=MEMORY');
                    % Restore journalling on ANY exit, including a throw in the
                    % document loop below (e.g. an OnDuplicate UNIQUE-constraint
                    % error). Previously the restore lived only on the normal
                    % exit path, so a throw left journal_mode=OFF - and hence no
                    % rollback protection - for the rest of the connection's life.
                    restoreJournalCleanup = onCleanup(@() restoreJournalMode(database_obj)); %#ok<NASGU>
                catch
                end
            end

            % Ensure branch IDs validity (unless requested not to)
            branch_id = database_obj.validate_branch_id(branch_id, doValidation);

            % Ensure all input docs pass schema validation (unless requested not to)
            if doValidation
                database_obj.validate_docs(document_objs);
            end

            downstream_options.OnDuplicate = options.OnDuplicate;
            downstream_options.customFileHandler = options.customFileHandler;
            % Passed on only when it asks for something other than the
            % default, so a do_add_doc written before the option existed
            % (any did.database subclass outside this package) keeps
            % working for every caller that does not use it.
            if ~strcmpi(options.OnDeletedId,'error')
                downstream_options.OnDeletedId = options.OnDeletedId;
            end
            varargin_to_pass = namedargs2cell(downstream_options);

            % Call the database's addition method separately for each doc
            for idx = 1 : numel(document_objs)
                doc = document_objs(idx);
                if iscell(doc), doc = doc{1}; end
                if database_obj.debug
                    try
                        docProps = doc.document_properties;
                        doc_id = docProps.base.id;
                        try
                            className = docProps.document_class.class_name;
                        catch
                            className = '<unknown class>';
                        end
                        fprintf('Adding %s doc %s to database branch %s\n', ...
                            className, doc_id, branch_id);
                    catch
                    end
                end
                database_obj.do_add_doc(doc, branch_id, varargin_to_pass{:});
            end

            % Journalling (if it was disabled above) is restored by the
            % restoreJournalCleanup onCleanup object when this method returns.
        end % add_doc()

        function document_objs = get_docs(database_obj, document_ids, options)
            % GET_DOCS - Return did.document object(s) that match the specified doc ID(s)
            %
            % DOCUMENT_OBJS = GET_DOCS(DATABASE_OBJ, [DOCUMENT_IDS], [PARAMETERS...])
            %
            % Returns the did.document object for the specified by DOCUMENT_IDS.
            % DOCUMENT_IDS may be a scalar ID string, or an array of IDs
            % (in this case, an array of corresponding doc objects is returned).
            %
            % If DOCUMENT_IDS is not specified, the get_doc_ids() method is used
            % to fetch the document IDs of the current branch, which are then
            % used by this method.
            %
            % Optional PARAMETERS may be specified as P-V pairs of parameter name
            % followed by parameter value. The following parameters are accepted:
            %   - 'OnMissing' - followed by 'ignore', 'warn', or 'error' (default)
            arguments
                database_obj
                document_ids = ''
                options.OnMissing {mustBeMember(options.OnMissing,{'ignore','warn','error'})} = 'error'
            end

            % Initialize an empty results array of no objects
            document_objs = did.document.empty;

            % Open the database (performance)
            hCleanup = database_obj.open(); %#ok<NASGU>

            % If document ids were not specified, get them from the current branch
            if isempty(document_ids)
                document_ids = database_obj.get_doc_ids();
            end
            if isempty(document_ids)
                document_objs = did.document.empty;
                return
            end

            varargin = namedargs2cell(options);

            % Loop over all specified doc_ids
            document_ids = database_obj.normalizeDocIDs(document_ids);
            numDocs = numel(document_ids);
            for i = 1 : numDocs
                % Fetch the document object from the database
                doc_id = database_obj.validate_doc_id(document_ids{i}, false);
                document_objs(i) = database_obj.do_get_doc(doc_id, varargin{:});
            end

            % Reshape the output array based on the input array's dimensions
            if numDocs > 1
                document_objs = reshape(document_objs,size(document_ids));
            end
        end % get_doc()

        function remove_docs(database_obj, documents, branch_id, options)
            % REMOVE_DOCS - remove did.document object(s) from a database branch
            %
            % REMOVE_DOCS(DATABASE_OBJ, DOCUMENTS, [BRANCH_ID], [PARAMETERS...])
            %
            % Removes the specified DOCUMENTS from the specified database branch.
            % DOCUMENTS may be a single document or an array of documents.
            % Any of the specified DOCUMENTS may be a did.document object,
            % or a unique document ID for a did.document object.
            %
            % If BRANCH_ID is empty or not specified, the current branch is used.
            %
            % An error is generated if the specified BRANCH_ID does not exist
            % in the database. Depending on the value of the optional OnMissing
            % parameter, an error may also be generated if any of the DOCUMENTS
            % do not exist in the specified branch.
            %
            % Optional PARAMETERS may be specified as P-V pairs of parameter name
            % followed by parameter value. The following parameters are accepted:
            %   - 'OnMissing' - followed by 'ignore', 'warn', or 'error' (default)
            arguments
                database_obj
                documents
                branch_id = ''
                options.OnMissing {mustBeMember(options.OnMissing,{'ignore','warn','error'})} = 'error'
            end

            % Parse the input document_ids, convert to a cell-array of char ids
            if isempty(documents)
                return  % nothing to do
            end
            documents = database_obj.normalizeDocIDs(documents);

            % If branch_id was not specified, use the current branch
            if isempty(branch_id)
                branch_id = database_obj.current_branch_id;
            end

            % Ensure branch IDs validity
            branch_id = database_obj.validate_branch_id(branch_id);

            varargin = namedargs2cell(options);

            % Loop over all the specified documents
            for i = 1 : numel(documents)
                % Replace did.document object reference with its unique doc id
                doc_id = database_obj.validate_doc_id(documents{i}, false);

                % Call the specific database's removal method. do_remove_doc
                % already honours OnMissing (ignore/warn return quietly, error
                % raises DID:SQLITEDB:NO_SUCH_DOC), so it is called directly:
                % the previous bare try/catch with an empty handler nullified
                % every failure - read-only file, lock, and even the requested
                % OnMissing='error' - so removal always reported success.
                database_obj.do_remove_doc(doc_id, branch_id, varargin{:});

                % TODO also delete all documents that depend on the deleted doc
            end
        end % remove_doc()

        function file_obj = open_doc(database_obj, document_id, filename, options)
            % OPEN_DOC - open and lock a specified did.document in the database
            %
            % FILE_OBJ = OPEN_DOC(DATABASE_OBJ, DOCUMENT_ID, FILENAME, [PARAMS])
            %
            % Return a DID.FILE.READONLY_FILEOBJ object for a data file within
            % the specified DOCUMENT_ID. The requested filename should be
            % specified using the (mandatory) FILENAME parameter.
            %
            % DOCUMENT_ID can be either the document id of a did.document, or a
            % did.document object itself.
            %
            % Optional PARAMS may be specified as P-V pairs of a parameter name
            % followed by parameter value, as accepted by the DID.FILE.FILEOBJ
            % constructor method.
            %
            % Note: Close the document with FILE_OBJ.close() when finished.
            %
            % See also: CLOSE_DOC
            arguments
                database_obj
                document_id
                filename
            end
            arguments (Repeating)
                options
            end

            % Validate document ID validity (extract ID from object if needed)
            document_id = database_obj.validate_doc_id(document_id, false);

            % Open the document
            file_obj = database_obj.do_open_doc(document_id, filename, options{:});
        end % open_doc()

        function [tf, filePath] = cachedPathForFile(database_obj, document_obj, filename)
            % CACHEDPATHFORFILE - where a document's file is on disk, with NO query
            %
            % [TF, FILEPATH] = cachedPathForFile(DATABASE_OBJ, DOCUMENT_OBJ, FILENAME)
            %
            % Returns whether FILENAME of DOCUMENT_OBJ is present on this
            % machine, and its full path if so ('' if not). DOCUMENT_OBJ must
            % be a did.document OBJECT, not a document id -- the uid is taken
            % from the object in memory, which is the whole point.
            %
            % HOW THIS DIFFERS FROM EXIST_DOC. exist_doc takes a document id,
            % queries the docs/files tables for the uid, and then builds the
            % same candidate paths this does. That query is unavoidable when
            % all you have is an id; it is pure overhead when you already hold
            % the document. Two consequences follow:
            %
            %   Speed. Resolving N files costs N queries through exist_doc and
            %   none through this. For a caller walking the files of one
            %   document -- a tiled image pyramid, say, whose level can be
            %   tens of thousands of files -- that is the difference between
            %   a query per file and none at all.
            %
            %   Threads. A SQLite connection belongs to the thread that opened
            %   it, so exist_doc must run on the thread that owns the session.
            %   This function touches no database, so it may be called from
            %   any thread and from any process. That is what lets a viewer
            %   resolve files in parallel without a session per worker.
            %
            % It is otherwise the same answer: the same candidate roots, in
            % the same order (global file cache first, then this database's
            % own file root), behind the same did.file.isSafeUid guard.
            %
            % TF IS FALSE FOR A FILE THAT EXISTS ONLY REMOTELY. Nothing here
            % retrieves anything. A false answer means "not on this machine
            % yet", not "no such file"; use OPEN_DOC to retrieve it.
            %
            % It also answers about THE DOCUMENT YOU HOLD rather than the
            % document in the database -- see did.document/fileUids.
            %
            % See also: EXIST_DOC, OPEN_DOC, did.file.cachedPathForUid,
            %   did.document/fileUids
            arguments
                database_obj
                document_obj (1,1) did.document
                filename (1,:) char
            end

            tf = false;
            filePath = '';

            additionalRoots = database_obj.do_cachedPathRoots();

            uids = document_obj.fileUids(filename);
            if isempty(uids)
                % A file series member has no file_info entry of its own --
                % membership is the manifest's to answer -- so the miss above
                % is what a member looks like, not a "no such file". Resolving
                % it still touches nothing but the document and the disk: the
                % manifest's uid comes from the document, and one seek into
                % the manifest gives the member's.
                [tf, filePath] = localSeriesMemberPath(document_obj, filename, additionalRoots);
                return;
            end

            for i=1:numel(uids)
                thisPath = did.file.cachedPathForUid(uids{i}, ...
                    'additionalRoots', additionalRoots);
                if ~isempty(thisPath)
                    tf = true;
                    filePath = thisPath;
                    return;
                end
            end

        end % cachedPathForFile()

        function tf = seriesHas(database_obj, document_obj, name, index)
            % SERIESHAS - does a file series have a member at INDEX?
            %
            % TF = seriesHas(DATABASE_OBJ, DOCUMENT_OBJ, NAME, INDEX)
            %
            % Returns whether the series NAME of DOCUMENT_OBJ records a member
            % numbered INDEX, counted from the document's base (1 for a did_v1
            % document, 0 for a V_eta one: did.document/seriesMemberBase).
            % A series is sparse -- a zarr level never
            % writes an all-fill chunk -- so "no member here" is an ordinary
            % answer, not a failure.
            %
            % THIS ANSWERS ABOUT THE MANIFEST, NOT THE DISK. True means the
            % series records a member at INDEX; it does not promise the bytes
            % are on this machine. Use CACHEDPATHFORFILE or EXIST_DOC for
            % that. The two questions are deliberately separate: a caller
            % deciding what to fetch needs to know what SHOULD be there.
            %
            % WHY THIS IS ON THE DATABASE AND SERIESCOUNT IS ON THE DOCUMENT.
            % A count is recorded on the document when the series is added, so
            % did.document/seriesCount answers from memory. WHICH slots are
            % filled is recorded only in the manifest -- that is the whole
            % point of the format -- so answering needs the manifest, and
            % finding the manifest needs to know where this database keeps
            % files. It still runs no query and touches no network, and reads
            % one slot rather than the whole uid block.
            %
            % Returns false when the manifest is not on this machine, which is
            % the same "not here" CACHEDPATHFORFILE gives; nothing is fetched
            % to answer.
            %
            % See also: did.document/seriesCount, SERIESMEMBERS,
            %   CACHEDPATHFORFILE, did.file.readSeriesManifestUid
            arguments
                database_obj
                document_obj (1,1) did.document
                name (1,:) char
                index (1,1) double {mustBeNonnegative, mustBeInteger}
            end

            tf = false;
            slot = index - document_obj.seriesMemberBase() + 1;
            if slot < 1, return; end

            manifestPath = localSeriesManifestPath(document_obj, name, ...
                database_obj.do_cachedPathRoots());
            if isempty(manifestPath), return; end

            try
                uid = did.file.readSeriesManifestUid(manifestPath, slot);
            catch
                % A manifest that cannot be read cannot say what the series
                % holds. open_doc reports that where it can be acted on.
                return;
            end

            tf = ~isempty(uid);

        end % seriesHas()

        function [indices, uids] = seriesMembers(database_obj, document_obj, name)
            % SERIESMEMBERS - the members a file series actually has
            %
            % [INDICES, UIDS] = seriesMembers(DATABASE_OBJ, DOCUMENT_OBJ, NAME)
            %
            % Returns the member NUMBERS (INDICES) of the slots the series NAME
            % actually fills -- counted from the document's base, 1 for a
            % did_v1 document and 0 for a V_eta one --  and the UIDS recorded for them, in slot order.
            % Absent slots are skipped, so a sparse series gives back only
            % what it holds. Both are empty when the series has no members or
            % its manifest is not on this machine.
            %
            % THIS IS THE ITERATOR. MATLAB has no generator idiom worth
            % imposing here, and the list IS the manifest's own content -- for
            % 28,000 members that is the ~924 KB the format was sized to make
            % cheap, read ONCE. Asking SERIESHAS in a loop instead would
            % re-open the manifest per member; this is the call to use when
            % walking a whole pyramid level.
            %
            % The uids come back so a caller can resolve each member with
            % did.file.cachedPathForUid, which is a pure function of the uid:
            % no query, no network, callable from any thread and any process.
            % One manifest read then N independent resolutions is the shape
            % this whole feature exists to allow (VH-Lab/DID-matlab#173).
            %
            % Example:
            %   [idx, uids] = db.seriesMembers(doc, 'chunk.bin');
            %   roots = {db.FileDir};
            %   for i = 1:numel(idx)
            %       p = did.file.cachedPathForUid(uids{i}, 'additionalRoots', roots);
            %   end
            %
            % See also: SERIESHAS, did.document/seriesCount,
            %   did.file.cachedPathForUid, did.file.readSeriesManifest
            arguments
                database_obj
                document_obj (1,1) did.document
                name (1,:) char
            end

            indices = [];
            uids = {};

            manifestPath = localSeriesManifestPath(document_obj, name, ...
                database_obj.do_cachedPathRoots());
            if isempty(manifestPath), return; end

            try
                manifest = did.file.readSeriesManifest(manifestPath);
            catch
                return;
            end

            % Position p of manifest.uids is manifest slot p-1, which is the
            % member NAME_<p-1+base>: base 1 for a did_v1 document (NAME_p),
            % 0 for a V_eta one (NAME_<p-1>).
            present = find(~cellfun('isempty', manifest.uids));
            indices = present - 1 + document_obj.seriesMemberBase();
            uids = manifest.uids(present);

        end % seriesMembers()

        function [tf, file_path] = exist_doc(database_obj, document_id, filename, options)
            % EXIST_DOC - Check if a did.document exists as a file
            %
            % [TF, FILE_PATH] = exist_doc(DATABASE_OBJ, DOCUMENT_ID, FILENAME, [PARAMS])
            %
            % Return a boolean flag indicating whether a specified file
            % exists for the specified DOCUMENT_ID. The requested filename
            % must be specified using the (mandatory) FILENAME parameter.
            % Also returns the absolute FILE_PATH for the file. If the file
            % does not exist, this output is an empty character vector.
            %
            % DOCUMENT_ID can be either the document id of a did.document, or a
            % did.document object itself.
            %
            % Optional PARAMS may be specified as P-V pairs of a parameter name
            % followed by parameter value, as accepted by the DID.FILE.FILEOBJ
            % constructor method.
            %
            % If multiple files are found, only the file path for the first
            % document is returned.
            arguments
                database_obj
                document_id
                filename
            end
            arguments (Repeating)
                options
            end

            % Validate document ID validity (extract ID from object if needed)
            document_id = database_obj.validate_doc_id(document_id, false);

            [tf, file_path] = database_obj.check_exist_doc(document_id, filename, options{:});
        end

        function close_doc(database_obj, file_obj)
            % CLOSE_DOC - close an open did.document file
            %
            % CLOSE_DOC(DATABASE_OBJ, FILE_OBJ)
            %
            % Closes a FILE_OBJ that was previously opened with OPEN_DOC().
            %
            % See also: OPEN_DOC

            database_obj.do_close_doc(file_obj);
        end % close_doc()
    end

    % Search-related methods
    methods
        function data = run_sql_query(sqlitedb_obj, query_str, returnStruct)
            % run_sql_query - run an SQL query on the database
            %
            % Inputs:
            %    sqlitedb_obj - this class object
            %    query_str - the SQL query string. For example:
            %                'SELECT docs.doc_id FROM docs, doc_data, fields
            %                 WHERE docs.doc_idx = doc_data.doc_idx
            %                   AND fields.field_idx = doc_data.field_idx
            %                   AND fields.field_idx = doc_data.field_idx
            %                   AND ((fields.field_name = "meta.class" AND
            %                         doc_data.value = "ndi_documentx") OR
            %                        (fields.field_name = "meta.superclass" AND
            %                         doc_data.value like "%ndi_documentx%"))'
            %    returnStruct - true to return a struct (or struct array) of values.
            %                   false (default) to return an array of values.
            %                     If multiple fields are returned by the query,
            %                     they are enclused within a containing cell-array.

            % Run the SQL using the specific internal database implementation
            data = do_run_sql_query(sqlitedb_obj, query_str);

            % Post-process the returned data
            if isempty(data), data = {}; return, end
            returnStruct = nargin > 2 && returnStruct;  % default=false
            if ~returnStruct && isstruct(data)
                fn = fieldnames(data);
                numFields = numel(fn);
                %dataTable = struct2table(data,'AsArray',true);
                dataCells = {};
                for i = numFields : -1 : 1
                    %results = dataTable.(fn{i});
                    results = {data.(fn{i})};
                    if isempty(results)
                        results = {};  % ensure it's a cell-array
                    elseif ~iscell(results) && (isscalar(results) || ischar(results))
                        results = {results};
                    end
                    dataCells{i} = results;
                end
                %if numFields == 1, dataCells = dataCells{1}; end  %de-cell
                data = dataCells;
            end
        end

        function document_ids = search(database_obj, query_obj, branch_id)
            % SEARCH - find matching did.documents in the specified branch
            %
            % DOCUMENT_IDS = SEARCH(DATABASE_OBJ, DID.QUERYOBJ, [BRANCH_ID])
            %
            % Search the specified BRANCH_ID using a DID QUERY object, return a
            % list of matching did.document IDs.
            %
            % If BRANCH_ID is empty or not specified, the current branch is used.
            % An error is generated if the specified BRANCH_ID does not exist.
            %
            % This function returns a cell array of did.document IDs. If no
            % documents match the query, an empty cell array ({}) is returned.

            % If branch_id was not specified, use the current branch
            if nargin < 3 || isempty(branch_id)
                branch_id = database_obj.current_branch_id;
            end

            % Ensure branch IDs validity
            branch_id = database_obj.validate_branch_id(branch_id);

            % Call the specific database's search method, return matching doc IDs
            document_ids = database_obj.do_search(query_obj, branch_id);
        end % search()
    end

    methods (Access=protected)
        function roots = do_cachedPathRoots(database_obj) %#ok<MANU>
            % DO_CACHEDPATHROOTS - directories, besides the global file cache,
            % where this database stores files under their uid
            %
            % ROOTS = do_cachedPathRoots(DATABASE_OBJ)
            %
            % Returns a cell array of directories searched by
            % CACHEDPATHFORFILE after the global file cache, in order.
            %
            % The default is {} -- the global file cache only -- so an
            % implementation that keeps no uid-named file root of its own
            % needs no override and keeps working unchanged. An
            % implementation that does keep one (see
            % did.implementations.sqlitedb) returns it here.

            roots = {};
        end % do_cachedPathRoots()

        function sql_str = query_struct_to_sql_str(sqlitedb_obj, query_struct, restricted)
            % Convert a single did.query object/struct into SQL query string
            %
            % RESTRICTED is true when the query is limited to a list of
            % candidate documents (see get_sql_query_str); it changes how
            % 'isa' is matched. Default: false.
            if nargin < 3, restricted = false; end
            sql_str = ''; %#ok<NASGU>
            % Charset-restrict the field name (interpolated into SQL below) and
            % escape every user-supplied literal to prevent SQL injection - the
            % search path does not use mksqlite bind parameters, so values must
            % be neutralized here (see sqlStringLiteral / validateSqlFieldName).
            field  = did.database.validateSqlFieldName(query_struct.field);
            param1 = query_struct.param1;
            param2 = query_struct.param2;
            param1Str = num2str(param1);
            param1Lit = did.database.sqlStringLiteral(param1Str);        % single-quoted SQL literal
            param1RegexEsc = regexptranslate('escape', param1Str);      % literal inside a regex() pattern
            if numel(param1)>=1
                param1Val = sprintf('%.17g', param1(1));  % full double precision (was num2str, ~5 sig digits)
            else
                param1Val = [];
            end
            param1Like = did.database.sqlStringLiteral(['%' ...
                regexprep(num2str(param1),{'\\','\*','_'},{'\\\\','%','\\_'}) '%']);
            % Every value goes into the SQL as a single-quoted string
            % literal (see sqlStringLiteral): SQLite reads a double-quoted
            % token as a column name when a column of that name exists, so
            % "value" compared doc_data.value with itself (issue #240).
            field_check = ['fields.field_name=' did.database.sqlStringLiteral(field)];
            op = strtrim(lower(query_struct.operation));
            isNot = op(1)=='~';
            if isNot
                notStr = 'NOT ';
            else
                notStr = '';
            end
            op(op=='~') = '';
            switch op
                case 'or'
                    sql_str = [query_struct_to_sql_str(sqlitedb_obj, param1, restricted) ' OR ' ...
                        query_struct_to_sql_str(sqlitedb_obj, param2, restricted)];
                case 'exact_string'
                    sql_str = [field_check ' AND ' notStr 'doc_data.value = ' param1Lit];
                case 'exact_string_anycase'
                    sql_str = [field_check ' AND ' notStr 'LOWER(doc_data.value) = ' did.database.sqlStringLiteral(lower(param1Str))];
                case 'contains_string'
                    sql_str = [field_check ' AND ' notStr 'doc_data.value like ' param1Like ' ESCAPE ''\'''];
                case 'exact_number'
                    if ~isempty(param1Val)
                        sql_str = [field_check ' AND ' notStr 'doc_data.value = '  param1Val];
                    else
                        sql_str = [field_check ' AND ' notStr 'doc_data.value > 9e999']; % if is it empty, we have to make it fail
                    end
                case 'lessthan'
                    sql_str = [field_check ' AND ' notStr 'doc_data.value < '  param1Val];
                case 'lessthaneq'
                    sql_str = [field_check ' AND ' notStr 'doc_data.value <= ' param1Val];
                case 'greaterthan'
                    sql_str = [field_check ' AND ' notStr 'doc_data.value > '  param1Val];
                case 'greaterthaneq'
                    sql_str = [field_check ' AND ' notStr 'doc_data.value >= ' param1Val];
                case 'hassize'   %TODO
                    error('DID:Database:SQL','Query operation "%s" is not yet implemented',op);
                case 'hasmember'
                    % Searched by brute force in search_doc_ids (see
                    % isBruteForceTerm), so never gets here
                    error('DID:Database:SQL', ['hasmember is searched by brute force, ' ...
                        'not in SQL']);
                case 'hasfield'
                    fieldNameLike = regexprep(field,{'\\','\*','_'},{'\\\\','%','\\_'});
                    sql_str = [field_check ' OR fields.field_name like ' ...
                        did.database.sqlStringLiteral([fieldNameLike '.%']) ' ESCAPE ''\'''];
                case 'depends_on'
                    % Matched exactly as did.query/fieldsearch do (see
                    % dependsOnSqlMatch); a query that cannot be is searched
                    % by brute force in search_doc_ids and never gets here
                    valueMatch = did.database.dependsOnSqlMatch(param1, param2);
                    if isempty(valueMatch)
                        error('DID:Database:SQL', ['depends_on with name "%s" and value "%s" ' ...
                            'cannot be searched in SQL'], num2str(param1), num2str(param2));
                    end
                    field_check = 'fields.field_name=''meta.depends_on''';
                    sql_str = [field_check ' AND ' notStr valueMatch];
                case 'partial_struct'  %TODO
                    error('DID:Database:SQL','Query operation "%s" is not yet implemented',op);
                case 'hasanysubfield_contains_string'  %TODO
                    error('DID:Database:SQL','Query operation "%s" is not yet implemented',op);
                case 'hasanysubfield_exact_string'     %TODO
                    error('DID:Database:SQL','Query operation "%s" is not yet implemented',op);
                case 'regexp'
                    % 'regexp' intentionally accepts a user-supplied regex, so
                    % do NOT regex-escape param1; only SQL-escape the literal.
                    sql_str = [field_check ' AND ' notStr 'regex(doc_data.value,' param1Lit ') NOT NULL'];
                case 'isa'
                    %sql_str = ['(fields.field_name="meta.class"      AND ' notStr 'doc_data.value = "' param1Str '") OR ' ...
                    %    '(fields.field_name="meta.superclass" AND ' notStr 'doc_data.value like "%' param1Like '%" ESCAPE "\")'];
                    % param1 is a class name matched literally within the
                    % comma-separated superclass list, so regex-escape it (so
                    % metacharacters are literal) then SQL-escape the pattern.
                    param1regExp = did.database.sqlStringLiteral(['(^|, )' param1RegexEsc '(,|$)']);
                    superclassMatch = ['regex(doc_data.value,' param1regExp ') NOT NULL'];
                    if ~isNot && ~restricted && sqlitedb_obj.hasSearchIndexes()
                        % Over a whole branch, running the regex on every
                        % document's superclass list took seconds (~5 s for
                        % 100,000 documents). Most documents share one of a
                        % few dozen superclass lists, so match the regex
                        % against the distinct lists only - read in order
                        % from the doc_data_field_value index - and then
                        % find the documents holding a matching list through
                        % the same index. LIMIT -1 keeps SQLite from merging
                        % the inner DISTINCT query into the outer one, which
                        % would run the regex on every row again.
                        superclassMatch = ['doc_data.value IN (' ...
                            'SELECT superclasses FROM (' ...
                                'SELECT DISTINCT sc.value AS superclasses ' ...
                                'FROM doc_data sc, fields scf ' ...
                                'WHERE scf.field_name=''meta.superclass'' ' ...
                                'AND sc.field_idx = scf.field_idx LIMIT -1) ' ...
                            'WHERE regex(superclasses,' param1regExp ') NOT NULL)'];
                    end
                    sql_str = ['(fields.field_name=''meta.class''      AND ' notStr 'doc_data.value = ' param1Lit ') OR ' ...
                        '(fields.field_name=''meta.superclass'' AND ' notStr superclassMatch ')'];
                otherwise
                    error('DID:Database:SQL','Query operation "%s" is not yet implemented',op);
            end
            sql_str = ['(' sql_str ')'];
            %sql_str = [notStr sql_str];
        end
        function query_str = get_sql_query_str(sqlitedb_obj, query_structs, branch_id, candidate_ids)
            % Convert an array of did.query objects/structs into SQL query string
            %
            % If CANDIDATE_IDS (a cell array of document ids) is given, only
            % those documents are considered - see search_doc_ids. The tables
            % are then joined with CROSS JOIN, which makes SQLite loop over
            % them in the order written: each candidate is found through the
            % unique docs.doc_id index, and its doc_data rows through the
            % doc_data_doc_idx index, named with INDEXED BY (a
            % restricted query is only built when hasSearchIndexes says the
            % index exists). Left to choose, the query planner (which has no
            % table statistics to go on) can start instead from every
            % document of the branch, or reach doc_data through an index on
            % the searched value - for base.session_id, one row per document
            % in the session, for every candidate.
            restrict = nargin > 3 && iscell(candidate_ids);
            if restrict
                from_str = ['docs CROSS JOIN branch_docs CROSS JOIN fields ' ...
                    'CROSS JOIN doc_data INDEXED BY doc_data_doc_idx'];
            else
                from_str = 'docs, branch_docs, doc_data, fields';
            end
            query_str = ['SELECT DISTINCT docs.doc_id ' ...
                'FROM   ' from_str ' ' ...
                'WHERE  docs.doc_idx = doc_data.doc_idx ' ...
                '  AND  docs.doc_idx = branch_docs.doc_idx ' ...
                '  AND  branch_docs.branch_id = ' did.database.sqlStringLiteral(branch_id) ' ' ...
                '  AND  fields.field_idx = doc_data.field_idx'];
            if restrict
                query_str = [query_str ...
                    ' AND docs.doc_id IN (' did.database.sqlStringList(candidate_ids) ')'];
            end
            %((fields.field_name = "meta.class" AND doc_data.value = "ndi_document") OR (fields.field_name = "meta.superclass" AND doc_data.value like "%ndi_document%"))')';
            for i = 1 : numel(query_structs)
                sql_str = query_struct_to_sql_str(sqlitedb_obj, query_structs(i), restrict);
                if ~isempty(sql_str)
                    query_str = [query_str ' AND ' sql_str];
                end
            end
            query_str = regexprep(query_str,' +',' ');
        end
        function doc_ids = search_doc_ids(sqlitedb_obj, query_struct, branch_id, candidate_ids)
            % search_doc_ids - recursively search the database for matching doc IDs
            %
            % DOC_IDS = search_doc_ids(SQLITEDB_OBJ, QUERY_STRUCT, BRANCH_ID, [CANDIDATE_IDS])
            %
            % If CANDIDATE_IDS is a cell array of document ids, only those
            % documents are considered, so DOC_IDS is a subset of them. Once
            % one term of an AND has narrowed the result to a few documents
            % (at most maxSearchCandidates), the remaining terms are checked
            % against those documents only. So a lookup such as
            %     base.id = ID  AND  base.session_id = SESSION_ID
            % checks the session of one document, instead of returning every
            % document of the session to be intersected here (which took ~1 s
            % in a database of 100,000 documents).
            %
            % The terms of an AND are searched in this order: base.id lookups
            % first, as they match at most a few documents; then the other
            % terms in the order given; then base.session_id terms, as one
            % session usually holds most of the documents of a database; and
            % last the terms that must test every value they see (regexp,
            % contains_string, hasmember), so that they test the few
            % documents the other terms left rather than the whole branch.
            % So 'isa daqsystem AND base.session_id = SESSION_ID AND
            % base.name regexp ...' finds the few daqsystem documents, then
            % checks their session, then runs the regexp on their names only.
            %
            % Restricting to candidates needs the indexes that
            % hasSearchIndexes reports; without them every term is searched
            % over the whole branch, as before.

            if nargin < 4 || ~sqlitedb_obj.hasSearchIndexes()
                candidate_ids = [];  % not a cell: all documents of the branch
            end
            if iscell(candidate_ids) && isempty(candidate_ids)
                doc_ids = {};
                return
            end

            num_structs = numel(query_struct);
            if num_structs > 1  % loop over all &-ed queries
                % Order the terms (see above): 1 = base.id lookup, 2 = other,
                % 3 = base.session_id, 4 = a test of every value. sort is
                % stable, so the given order is kept within each group.
                rank = 2 * ones(1, num_structs);
                for i = 1 : num_structs
                    termOp = strtrim(lower(char(query_struct(i).operation)));
                    termOp(termOp=='~') = '';
                    if did.database.baseIdLookupValues(query_struct(i))
                        rank(i) = 1;
                    elseif any(strcmp(termOp, {'regexp','contains_string'})) ...
                            || did.database.isBruteForceTerm(query_struct(i))
                        rank(i) = 4;
                    elseif strcmp(char(query_struct(i).field), 'base.session_id')
                        rank(i) = 3;
                    end
                end
                [~, order] = sort(rank);
                doc_ids = {};
                for i = 1 : num_structs
                    new_doc_ids = search_doc_ids(sqlitedb_obj, query_struct(order(i)), branch_id, candidate_ids);
                    if i > 1
                        doc_ids = intersect(doc_ids, new_doc_ids);
                    else
                        doc_ids = new_doc_ids;
                    end
                    if isempty(doc_ids)
                        break  % no document matches every term - skip the rest
                    end
                    if numel(doc_ids) <= sqlitedb_obj.maxSearchCandidates
                        candidate_ids = doc_ids;
                    end
                end
                if size(doc_ids,1)==1 && size(doc_ids,2)>1
                    doc_ids = doc_ids';  % ensure column vector
                end
            else
                op = strtrim(lower(char(query_struct.operation)));
                negated = startsWith(op, '~');
                op(op=='~') = '';
                if strcmpi(op,'or') && negated
                    % NOT (a OR b): the documents of the branch - or the
                    % candidates, when restricted to them - that the OR
                    % does not match, as did.datastructures.fieldsearch
                    % and DID-python do. The OR itself is searched as a
                    % plain OR, so it keeps the base.id and batched paths.
                    plain_struct = query_struct;
                    plain_struct.operation = 'or';
                    matched = search_doc_ids(sqlitedb_obj, plain_struct, branch_id, candidate_ids);
                    if iscell(candidate_ids)
                        universe = candidate_ids;
                    else
                        universe = sqlitedb_obj.get_doc_ids(branch_id);
                    end
                    if isempty(universe)
                        doc_ids = cell(0,1);
                    else
                        doc_ids = setdiff(universe(:), matched(:));
                        doc_ids = doc_ids(:);  % column vector, whatever setdiff returns
                    end
                elseif strcmpi(op,'or')
                    [isIdLookup, ids] = did.database.baseIdLookupValues(query_struct);
                    if isIdLookup && sqlitedb_obj.hasSearchIndexes()
                        % base.id lookups ORed together: search all the ids at once
                        doc_ids = search_base_ids(sqlitedb_obj, ids, branch_id, candidate_ids);
                    else
                        % Union the results of the operands. A chain of ORs
                        % built in a loop (q = q | ...) nests one level per
                        % term, so it is flattened first rather than searched
                        % by recursing once per level, which overran the
                        % recursion limit after a few hundred terms.
                        operands = did.datastructures.orOperands(query_struct);
                        doc_ids = search_or_operands(sqlitedb_obj, operands, branch_id, candidate_ids);
                    end
                    if size(doc_ids,1)==1 && size(doc_ids,2)>1
                        doc_ids = doc_ids';  % ensure column vector
                    end
                elseif did.database.isBruteForceTerm(query_struct)
                    doc_ids = brute_force_search(sqlitedb_obj, query_struct, branch_id, candidate_ids);
                else  % leaf scalar query
                    query_str = get_sql_query_str(sqlitedb_obj, query_struct, branch_id, candidate_ids);
                    doc_ids = run_sql_query(sqlitedb_obj, query_str);
                end
            end
            if numel(doc_ids)==1 && iscell(doc_ids{1})
                doc_ids = doc_ids{1};  %de-cell
            end
        end
        function doc_ids = search_or_operands(sqlitedb_obj, operands, branch_id, candidate_ids)
            % search_or_operands - find the documents that match any of several search structures
            %
            % DOC_IDS = search_or_operands(SQLITEDB_OBJ, OPERANDS, BRANCH_ID, CANDIDATE_IDS)
            %
            % OPERANDS is a cell array of search structures, the operands of
            % an OR (see did.datastructures.orOperands). DOC_IDS is the union
            % of what search_doc_ids returns for each of them, but the
            % operands that are single SQL terms are searched up to
            % orBatchTerms at a time in one SQL query, rather than one query
            % each: a query costs an mksqlite call and a conversion of its
            % result, so an OR of a few hundred names or classes took that
            % many round trips.
            %
            % Over a whole branch, a batch is one SELECT per operand,
            % combined with UNION. SQLite plans each SELECT on its own, so
            % each keeps its index (an 'exact_string' is found through
            % doc_data_field_value; 'isa' keeps its distinct-superclass
            % subquery). One WHERE with the operands' conditions joined by
            % OR returns the same documents, but the planner then reads
            % every row of doc_data: on 100,000 documents of 30 fields that
            % took ~1 s for 10 names and ~6 s for 100, against 0.2 ms and
            % 2 ms for the UNION.
            %
            % Restricted to candidate documents (CANDIDATE_IDS a cell array;
            % see search_doc_ids), it is the other way round: each term
            % reads every row of every candidate (~10 ms for 1,000
            % candidates), whatever it searches for. So a batch is then one
            % restricted query (see get_sql_query_str) with the operands'
            % conditions joined by OR, which reads those rows once: 1,000
            % names took 0.2 s that way, against 10 s as 1,000 queries.
            % CROSS JOIN and INDEXED BY fix the plan, so the OR cannot make
            % SQLite read the whole of doc_data.
            %
            % Either way, a document matches when one of its doc_data rows
            % satisfies one of the conditions, so the result is exactly the
            % union of the operands' results.
            %
            % ORed base.id lookups among the operands are searched together
            % by search_base_ids, as for an OR of nothing but base.id
            % lookups. Operands that are not single SQL terms - ANDs (struct
            % arrays), negated ORs and the terms that are brute-forced
            % (see isBruteForceTerm) - are searched by search_doc_ids, one
            % at a time, as before.

            batchSize = sqlitedb_obj.orBatchTerms();
            numOperands = numel(operands);
            inBatch = false(1, numOperands);  % searched in a batch of SQL terms
            isIdLookup = false(1, numOperands);  % searched by search_base_ids
            ids = cell(0,1);
            if batchSize > 1
                useIdLookup = sqlitedb_obj.hasSearchIndexes();
                for k = 1:numOperands
                    operand = operands{k};
                    if ~(isstruct(operand) && isscalar(operand) && isfield(operand, 'operation'))
                        continue  % an AND, or not a search structure
                    end
                    op = strtrim(lower(char(operand.operation)));
                    op(op=='~') = '';
                    if strcmp(op, 'or')
                        continue  % a negated OR (a plain one was flattened)
                    end
                    if did.database.isBruteForceTerm(operand)
                        continue  % no SQL form: brute_force_search
                    end
                    [isId, id] = did.database.baseIdLookupValues(operand);
                    if isId && useIdLookup
                        isIdLookup(k) = true;
                        ids = [ids; id];
                    else
                        inBatch(k) = true;
                    end
                end
            end

            doc_ids = {};
            if any(isIdLookup)
                doc_ids = union(doc_ids, search_base_ids(sqlitedb_obj, ids, branch_id, candidate_ids));
            end

            terms = operands(inBatch);
            restrict = iscell(candidate_ids);
            for k = 1 : batchSize : numel(terms)
                batch = terms(k : min(k+batchSize-1, numel(terms)));
                if restrict
                    conditions = cellfun(@(q) query_struct_to_sql_str(sqlitedb_obj, q, true), ...
                        batch, 'UniformOutput', false);
                    query_str = [get_sql_query_str(sqlitedb_obj, [], branch_id, candidate_ids) ...
                        ' AND (' strjoin(conditions, ' OR ') ')'];
                    % as get_sql_query_str does for a single term
                    query_str = regexprep(query_str,' +',' ');
                else
                    selects = cellfun(@(q) get_sql_query_str(sqlitedb_obj, q, branch_id, candidate_ids), ...
                        batch, 'UniformOutput', false);
                    query_str = strjoin(selects, ' UNION ');
                end
                new_doc_ids = run_sql_query(sqlitedb_obj, query_str);
                if numel(new_doc_ids)==1 && iscell(new_doc_ids{1})
                    new_doc_ids = new_doc_ids{1};  %de-cell
                end
                doc_ids = union(doc_ids, new_doc_ids);
            end

            for k = find(~inBatch & ~isIdLookup)
                new_doc_ids = search_doc_ids(sqlitedb_obj, operands{k}, branch_id, candidate_ids);
                doc_ids = union(doc_ids, new_doc_ids);
            end
        end
        function doc_ids = brute_force_search(sqlitedb_obj, query_struct, branch_id, candidate_ids)
            % brute_force_search - test documents one by one against a query
            %
            % DOC_IDS = brute_force_search(SQLITEDB_OBJ, QUERY_STRUCT, BRANCH_ID, [CANDIDATE_IDS])
            %
            % Loads every document of BRANCH_ID - or, if CANDIDATE_IDS is a
            % cell array of document ids, only those - and returns the ids of
            % the ones that did.datastructures.fieldsearch matches against the
            % search structure of QUERY_STRUCT (see did.query/to_searchstructure).
            % Used for the queries that SQL cannot match exactly (see
            % isBruteForceTerm), as DID-python does.
            if nargin > 3 && iscell(candidate_ids)
                ids = candidate_ids;
            else
                ids = sqlitedb_obj.get_doc_ids(branch_id);
            end
            doc_ids = cell(0,1);
            if isempty(ids)
                return
            end
            op = strtrim(lower(char(query_struct.operation)));
            searchstruct = did.query(query_struct.field, op, ...
                query_struct.param1, query_struct.param2).to_searchstructure();
            docs = sqlitedb_obj.get_docs(ids);
            for k = 1 : numel(docs)
                if did.datastructures.fieldsearch(docs(k).document_properties, searchstruct)
                    doc_ids{end+1,1} = docs(k).id(); %#ok<AGROW>
                end
            end
        end
        function doc_ids = search_base_ids(sqlitedb_obj, ids, branch_id, candidate_ids)
            % search_base_ids - find the documents whose base.id is one of IDS
            %
            % DOC_IDS = search_base_ids(SQLITEDB_OBJ, IDS, BRANCH_ID, [CANDIDATE_IDS])
            %
            % Equivalent to ORing a base.id exact_string query for each of IDS,
            % in one SQL query per maxSearchCandidates ids rather than one per
            % id. A document's doc_id is its base.id (see doc2sql), so IDS also
            % serve as the candidate documents, and are looked up through the
            % docs.doc_id index. The doc_data condition is kept so that the
            % result is exactly what the ORed exact_string queries return.
            ids = unique(ids(:));
            if nargin > 3 && iscell(candidate_ids)
                ids = intersect(ids, candidate_ids);
            end
            doc_ids = cell(0,1);
            chunk = sqlitedb_obj.maxSearchCandidates;
            for k = 1 : chunk : numel(ids)
                these_ids = ids(k : min(k+chunk-1, numel(ids)));
                query_str = [get_sql_query_str(sqlitedb_obj, [], branch_id, these_ids) ...
                    ' AND fields.field_name=''base.id''' ...
                    ' AND doc_data.value IN (' did.database.sqlStringList(these_ids) ')'];
                new_doc_ids = run_sql_query(sqlitedb_obj, query_str);
                if numel(new_doc_ids)==1 && iscell(new_doc_ids{1})
                    new_doc_ids = new_doc_ids{1};  %de-cell
                end
                doc_ids = [doc_ids; new_doc_ids(:)];
            end
        end
        function tf = hasSearchIndexes(sqlitedb_obj) %#ok<MANU>
            % hasSearchIndexes - does the database have the doc_data search indexes?
            %
            % TF = hasSearchIndexes(SQLITEDB_OBJ)
            %
            % Two ways of searching are fast only with indexes on doc_data,
            % and are used only when this returns true:
            %   - restricting a search term to candidate documents (see
            %     search_doc_ids), which needs each document's doc_data rows
            %     to be found by an index (doc_idx);
            %   - matching 'isa' against the distinct superclass lists only
            %     (see query_struct_to_sql_str), which needs one field's
            %     values to be read in order from an index (field_idx, value).
            % Implementations that have both override this; the default is
            % false, which searches as before.
            tf = false;
        end
        function n = orBatchTerms(sqlitedb_obj)
            % orBatchTerms - most OR operands to search in one SQL query
            %
            % N = orBatchTerms(SQLITEDB_OBJ)
            %
            % See search_or_operands. If N is 1 or less, every operand of an
            % OR is searched by a query of its own.
            n = sqlitedb_obj.maxOrBatchTerms;
        end
        function document_ids = do_search(sqlitedb_obj, query_obj, branch_id)
            % do_search - searches a branch for doc_ids that match specified query

            % Convert the query object into an SQL query string
            if isa(query_obj,'did.query')
                query_obj = query_obj.searchstructure;
            end

            % Run the SQL query on the DB and return the matching documents
            if isstruct(query_obj)
                doc_ids = sqlitedb_obj.search_doc_ids(query_obj, branch_id);
            else  % already in SQL str format
                query_str = query_obj;
                doc_ids = sqlitedb_obj.run_sql_query(query_str);
            end
            if numel(doc_ids)==1 && iscell(doc_ids{1})
                doc_ids = doc_ids{1};  %de-cell
            end

            % Return the matching documents' IDs
            document_ids = doc_ids;
        end % do_search()
        function [hCleanup, filename] = open_db(database_obj)
            % Subclasses may (should!) implement
            filename = database_obj.connection;
            hCleanup = [];
        end
        function close_db(database_obj) %#ok<MANU>
            % Subclasses may (should!) implement
        end
    end

    % Hidden synonym methods
    methods (Hidden)
        function parent_branch_id = get_parent_branch(database_obj, varargin)
            parent_branch_id = get_branch_parent(database_obj, varargin{:});
        end
        function display_branch(database_obj, varargin)
            display_branches(database_obj, varargin{:});
        end

        function add_doc(database_obj, varargin)
            add_docs(database_obj, varargin{:});
        end
        function document_obj = get_doc(database_obj, varargin)
            document_obj = get_docs(database_obj, varargin{:});
        end
        function remove_doc(database_obj, varargin)
            remove_docs(database_obj, varargin{:});
        end
    end

    % These methods *MUST* be overloaded by implementation subclasses
    methods (Abstract, Access=protected)
        results = do_run_sql_query(database_obj, query_str, varargin)

        % Branch-related methods
        branch_ids = do_get_branch_ids(database_obj)
        do_add_branch(database_obj, branch_id, parent_branch_id, varargin)
        do_delete_branch(database_obj, branch_id, varargin)
        parent_branch_id = do_get_branch_parent(database_obj, branch_id, varargin)
        branch_ids = do_get_sub_branches(database_obj, branch_id, varargin)

        % Document-related methods
        doc_ids = do_get_doc_ids(database_obj, branch_id, varargin)
        % do_add_doc takes name-value arguments through a trailing `options`
        % argument, declared with an arguments block in the implementation.
        % An abstract declaration is a signature only and cannot carry an
        % arguments block itself, so naming the argument `options` rather than
        % `varargin` is what states the contract here.
        do_add_doc(database_obj, document_obj, branch_id, options)
        document_obj = do_get_doc(database_obj, document_id, varargin)
        do_remove_doc(database_obj, document_id, branch_id, varargin)
        file_obj = do_open_doc(database_obj, document_id, filename, varargin)
        [tf, file_path] = check_exist_doc(database_obj, document_id, filename, varargin)
    end

    % General utility functions used by this class that depend on a class object
    methods (Access=protected)
        %{
        function document_obj = do_open_doc(database_obj, document_id)
            document_obj = [];
            [fid, key] = database_obj.db.openbinaryfile(document_id);
            if fid>0
                [filename,permission,machineformat,encoding] = fopen(fid); %#ok<ASGLU>
                document_obj = did_binarydoc_matfid('fid',fid,'fullpathfilename',filename,...
                    'machineformat',machineformat,'permission',permission, 'doc_unique_id', document_id, 'key', key);
                document_obj.frewind(); % move to beginning of the file
            end
        end % do_binarydoc()
        %}
        function do_close_doc(database_obj, file_obj) %#ok<INUSL>
            % DO_CLOSE_DOC - close and unlock a did.document object
            %
            % DO_CLOSE_DOC(sqlitedb_obj, FILE_OBJ)
            %
            % Close and unlock the file associated with FILE_OBJ.

            %database_obj.db.closebinaryfile(document_obj.fid, document_obj.key, document_obj.doc_unique_id);
            file_obj.fclose();
        end % do_close_doc()

        function [branch_id, branch_ids] = validate_branch_id(database_obj, branch_id, check_existence)
            % The branch_id must be a non-empty string
            if isstring(branch_id), branch_id = char(branch_id); end
            if isempty(branch_id) || ~ischar(branch_id)
                error('DID:Database:InvalidBranch','Branch ID must be a non-empty string');
            end

            % Optionally ensure that the branch exists in the database
            if nargin < 3 || check_existence
                branch_ids = database_obj.all_branch_ids();
                if ~ismember(branch_id, branch_ids)
                    error('DID:Database:InvalidBranch','Branch ID "%s" does not exist in the database',branch_id);
                end
            elseif nargout > 1
                branch_ids = database_obj.all_branch_ids();
            end
        end

        function doc_id = validate_doc_id(database_obj, doc_id, check_existence)
            % The doc_id must be a non-empty string or char-array
            if isstring(doc_id)
                doc_id = char(doc_id);  % "id" => 'id'
            end
            if isa(doc_id, 'did_document') || isa(doc_id,'did.document')
                doc_id = doc_id.id();
            else
                if isstruct(doc_id)
                    try
                        doc_id = doc_id.document_properties.ndi_document.id;
                    catch
                        error('DID:Database:InvalidDocID','Input document must be a valid document object or ID');
                    end
                elseif isempty(doc_id) || ~ischar(doc_id)
                    error('DID:Database:InvalidDocID','Input document must be a valid document object or ID');
                end
            end

            % Optionally ensure that the branch exists in the database
            if nargin < 3 || check_existence
                doc_ids = database_obj.get_doc_ids();
                if ~ismember(doc_id, doc_ids)
                    error('DID:Database:InvalidDocID','Document ID "%s" does not exist in the database',doc_id);
                end
            end
        end

    end % methods (Access=protected)

    methods
        % validate_docs is public so a caller can validate documents it did
        % not create -- the cross-language symmetry suite validates the
        % documents the OTHER language wrote (DID-matlab#155 /
        % DID-python#28), which is impossible from outside a protected
        % method. DID-python's Database.validate_docs has been public since
        % DID-python#27; this makes the two agree. add_docs still calls it
        % on the Validate path exactly as before.
        function validate_docs(database_obj, document_objs)

            % Get the superset of all doc IDs in the database and the input docs
            all_ids = database_obj.all_doc_ids();
            for docIdx = 1 : numel(document_objs)
                try
                    %add the ids in the input document_objs
                    doc = document_objs(docIdx);
                    if iscell(doc), doc = doc{1}; end
                    docProps = doc.document_properties;
                    all_ids{end+1} = docProps.base.id;
                catch
                    % ignore this document
                end
            end
            all_ids = unique(lower(all_ids));

            for docIdx = 1 : numel(document_objs)
                % Get the document properties
                doc = document_objs(docIdx);
                if iscell(doc), doc = doc{1}; end
                docProps = doc.document_properties;

                % Ensure the docProps have a minimal document_class sub-struct
                try doc_id = docProps.base.id; catch, doc_id = ''; end
                validateField(docProps,'document_properties','document_class');
                classProps = docProps.document_class;
                validateField(classProps,'document_class','class_name');
                validateField(classProps,'document_class','property_list_name');
                validateField(classProps,'document_class','class_version');

                % Get the validation schema filename (if defined & exists)
                try
                    schema_filename = classProps.validation;
                catch
                    continue  % no validation field, so don't validate this doc!
                end
                if isempty(schema_filename), continue, end
                schemaStruct = database_obj.get_document_schema(schema_filename);

                % Check all the defined validation rules
                database_obj.validate_doc_vs_schema(docProps, schemaStruct, all_ids);
            end

            % Validate a single field in a parent struct (existing, non-empty)
            function validateField(parentStruct, parentName, fieldName)
                assert(isfield(parentStruct,fieldName), ...
                    'DID:Database:MissingRequiredField','Doc %s %s has no %s field!',doc_id,parentName,fieldName);
                value = parentStruct.(fieldName);
                assert(~isempty(value),'Doc %s %s field is empty!',doc_id,fieldName);
            end
        end
    end % methods

    methods (Access=protected)

        function schemaStruct = get_document_schema(database_obj, schema_filename) %#ok<INUSL>
            % Get the path location of path placeholders
            definitionNames = did.common.PathConstants.definitions.keys();
            definitionLocations = did.common.PathConstants.definitions.values();
            pathDefs = {};
            pathLocs = {};
            for i=1:numel(definitionLocations)
                if iscell(definitionLocations{i})
                    for j=1:numel(definitionLocations{i})
                        pathDefs{end+1} = strrep(definitionNames{i},'$','\$');
                        pathLocs{end+1} = strrep(definitionLocations{i}{j},'\','/');
                    end
                else
                    pathDefs{end+1} = strrep(definitionNames{i},'$','\$');
                    pathLocs{end+1} = strrep(definitionLocations{i},'\','/');
                end
            end
            schema_filename_potential = {};
            matches = [];
            % could be multiple candidates
            for i=1:numel(pathDefs)
                schema_filename_potential{i} = regexprep(schema_filename,pathDefs{i},pathLocs{i});
                if ~strcmp(schema_filename_potential{i},schema_filename)
                    matches(end+1) = i;
                end
            end
            schema_filename_potential = schema_filename_potential(matches);

            matches = [];
            for i=1:numel(schema_filename_potential)
                if ~isfile(schema_filename_potential{i})
                    schema_filename_potential{i} = regexprep(schema_filename_potential{i},'\.json$','.schema.json');
                    if ~isfile(schema_filename_potential{i})
                        schema_filename_potential{i} = strrep(schema_filename_potential{i},'.schema.json','_schema.json');
                        if isfile(schema_filename_potential{i})
                            matches(end+1) = i;
                        end
                    else
                        matches(end+1) = i;
                    end
                else
                    matches(end+1) = i;
                end
                if any(matches)
                    schema_filename = schema_filename_potential{i};
                    break;
                end
            end

            if ~any(matches)
                error('DID:Database:ValidationFileMissing','Validation file "%s" not found',schema_filename);
            end

            % Read the file contents
            fid = fopen(schema_filename,'r');
            if fid < 1
                error('DID:Database:ValidationFileCorrupt','Validation file "%s" cannot be read',schema_filename);
            end
            txt = fread(fid,'*char')';
            fclose(fid);

            % Ensure the contents is valid JSON, convert it a to Matlab struct
            try
                schemaStruct = jsondecode(txt);
            catch
                error('DID:Database:ValidationFileBad','Validation file "%s" has invalid JSON format',schema_filename);
            end
        end

        function validate_doc_vs_schema(database_obj, docProps, schemaStruct, all_ids)
            % Validate a document vs. its definition schema(s)

            IGNORE_DID_CLASS_PREFIX = true;

            % Loop over all fields in the validation schema
            try doc_id = docProps.base.id; catch, doc_id = ''; end
            classProps = docProps.document_class; % this croaks if document_class is missing - good!
            class_name = classProps.class_name; % this croaks if class_name field is missing - good!
            doc_name = [class_name ' doc ' doc_id];
            schemaClassName = schemaStruct.classname;
            if IGNORE_DID_CLASS_PREFIX
                class_name      = regexprep(class_name,     'did.','','ignorecase');
                schemaClassName = regexprep(schemaClassName,'did.','','ignorecase');
            end
            isSuperClass = ~strcmpi(class_name,schemaClassName);
            if isSuperClass
                doc_name = [doc_name ' (superclass ' schemaClassName ')'];
            end
            if database_obj.debug
                fprintf('Validating %s\n',doc_name);
            end
            try
                superFullNames = {classProps.superclasses.definition};
            catch
                superFullNames = {};
            end
            superNames = {};
            for i = 1 : numel(superFullNames)
                [~,superNames{i}] = fileparts(superFullNames{i}); % keep compatibility with Matlab 2019a
            end
            % did2-form documents carry superclass names directly in
            % `.class_name` (e.g. {class_name:'base'}) and have no
            % `.definition` path. Fall back to those names so the legacy
            % validator recognises did2-shaped documents during the
            % v1->v2 transition (otherwise superNames is empty and every
            % such doc fails the superclasses check spuriously).
            if isempty(superNames)
                try
                    superNames = {classProps.superclasses.class_name};
                catch
                    superNames = {};
                end
            end
            if ~iscell(superNames), superNames = {superNames}; end
            superNames = unique(superNames);
            schemaFields = fieldnames(schemaStruct);
            for fieldIdx = 1 : numel(schemaFields)
                field = schemaFields{fieldIdx};
                expected = schemaStruct.(field);
                switch field
                    case 'classname'
                        % Compare the defined vs. actual class name
                        % Note: schema field: 'classname', doc field: 'class_name'
                        if IGNORE_DID_CLASS_PREFIX
                            expected = regexprep(expected,'did.','','ignorecase');
                        end
                        areSame = ismember(lower(expected), lower([superNames,class_name]));
                        assert(areSame,'DID:Database:ValidationClassname', ...
                            'Mismatched classname ("%s" <=> "%s") in doc %s', ...
                            expected, class_name, doc_id);

                    case 'superclasses'
                        % Compare the defined vs. actual superclass names
                        if isSuperClass, continue, end  % && isempty(expected)
                        try expectedStr = strjoin(unique(expected),','); catch, expectedStr = ''; end
                        superNamesStr = strjoin(superNames,',');
                        areSame = strcmpi(expectedStr, superNamesStr);
                        assert(areSame,'DID:Database:ValidationSuperClasses', ...
                            'Dissimilar superclasses defined/found for %s ("%s" <=> "%s")', ...
                            doc_name, expectedStr, superNamesStr);
                        % Recursively validate all superclasses against this
                        % doc. Bound by superFullNames (the `.definition`
                        % paths): did2-form docs expose names but no paths, so
                        % superFullNames is empty and the deeper recursion is
                        % skipped -- the concrete class is still validated, and
                        % the superclasses-name check above already passed.
                        for idx = 1 : numel(superFullNames)
                            % First get the superClass' definition struct
                            defStruct = database_obj.get_document_schema(superFullNames{idx});
                            % Extract validation file from definition
                            validationFile = defStruct.document_class.validation;
                            if ~isempty(validationFile)
                                % Read the superClass' schema from the validation file
                                schemaStruct2 = database_obj.get_document_schema(validationFile);
                                % Validate the superClass' schema
                                database_obj.validate_doc_vs_schema(docProps, schemaStruct2, all_ids);
                            end
                        end

                    case 'depends_on'
                        % Compare the defined vs. actual dependency names
                        if isempty(expected) && isSuperClass, continue, end
                        try depends = docProps.depends_on; docNames = {depends.name}; catch, docNames = {}; end
                        if isempty(expected) && isempty(docNames), continue, end
                        docNames_alt = docNames;
                        for dn=1:numel(docNames_alt)
                            stridx = regexp(docNames{dn},'_(\d*)\>');
                            if isempty(stridx)
                                stridx = numel(docNames{dn})+1;
                            end
                            docNames_alt{dn}=docNames{dn}(1:stridx-1);
                        end
                        if ~isempty(expected)
                            expectedNames = {expected.name};
                            mustHaveValue = {expected.mustbenotempty};
                        else
                            expectedNames = {};
                            mustHaveValue = {};
                        end
                        % Only dependencies that the schema marks as
                        % mustbenotempty are required to be present. Optional
                        % dependencies (mustbenotempty false/empty) may be
                        % omitted from the document without being an error.
                        isRequired = false(1, numel(mustHaveValue));
                        for mv = 1:numel(mustHaveValue)
                            thisValue = mustHaveValue{mv};
                            isRequired(mv) = ~isempty(thisValue) && thisValue;
                        end
                        requiredNames = expectedNames(isRequired);
                        areSame = all(ismember(lower(unique(requiredNames)), lower(unique(docNames_alt))));
                        % Warn when an optional dependency is defined in the
                        % schema but missing from the document. This is not an
                        % error, but we report it so we can gauge how often it
                        % happens in practice.
                        optionalNames = expectedNames(~isRequired);
                        missingOptional = optionalNames(~ismember(lower(optionalNames), lower(docNames_alt)));
                        % Report missing optional dependencies. This is OFF by
                        % default so it does not surface in normal releases;
                        % enable it by setting the environment variable
                        % DID_FORCE_VALIDATION_WARNINGS to a non-zero value. When
                        % enabled, the warning is forced through even if a caller
                        % has globally disabled warnings (e.g. NDI's
                        % ndi.dataset.dir wraps bulk adds in warning('off')): a
                        % per-identifier 'on' state overrides the global 'off',
                        % and the prior warning state is restored afterward.
                        if ~isempty(missingOptional)
                            forceWarn = false;
                            envVal = strtrim(getenv('DID_FORCE_VALIDATION_WARNINGS'));
                            if ~isempty(envVal)
                                numVal = str2double(envVal);
                                forceWarn = isnan(numVal) || numVal ~= 0;
                            end
                            if forceWarn
                                priorWarnState = warning('on', 'DID:Database:MissingOptionalDependency');
                                warning('DID:Database:MissingOptionalDependency', ...
                                    'Optional dependency(ies) {%s} missing from document of class "%s"', ...
                                    strjoin(string(missingOptional), ', '), class_name);
                                warning(priorWarnState);
                            end
                        end
                        if ~areSame
                            errorMsgFormat = ['Dissimilar dependencies defined/found for %s.\n\n' ...
                                'Expected dependencies: {%s}\n' ...
                                'Found dependencies:    {%s}'];
                            expectedStr = strjoin(string(expectedNames), ', ');
                            foundStr = strjoin(string(docNames_alt), ', ');
                            assert(areSame,'DID:Database:ValidationDependsOn', ...
                                errorMsgFormat, doc_name, expectedStr, foundStr);
                        end
                        % Loop over all dependencies and ensure they exist.
                        %
                        % Match on docNames_alt, the enumeration-stripped
                        % names, not on docNames. A document holds
                        % 'syncrule_id_1' where the schema declares
                        % 'syncrule_id', so matching the raw names never found
                        % the entry: value stayed empty and BOTH checks below
                        % were skipped. An enumerated dependency could name a
                        % document that exists nowhere -- not in the database,
                        % not in the batch -- and still validate.
                        %
                        % An enumerated dependency may legitimately have
                        % several entries (syncrule_id_1, syncrule_id_2), which
                        % is exactly the assumption the old one-match lookup
                        % broke, so check every entry sharing the stem.
                        for idx = 1 : numel(mustHaveValue)
                            item_name = expectedNames{idx};
                            matchIdx = find(strcmpi(item_name,docNames_alt));
                            expectedValue = mustHaveValue{idx};
                            isRequiredHere = ~isempty(expectedValue) && expectedValue;

                            if isempty(matchIdx)
                                % Nothing in the document under this name. Only
                                % a required dependency is an error here; the
                                % presence check above has already passed for
                                % the optional case.
                                assert(~isRequiredHere, ...
                                    'DID:Database:ValidationDependEmpty', ...
                                    'Empty dependency found for "%s" in %s', ...
                                    item_name, doc_name)
                                continue
                            end

                            for m = 1 : numel(matchIdx)
                                % Read via the depends_on shape helper:
                                % accepts document_id (v2), value (v1)
                                % and id (older v1), precedence
                                % document_id > value > id. did.document
                                % keeps the key a document was read with
                                % (DID-matlab #204), so both shapes reach
                                % this validator.
                                value = did.document.i_readDependencyTarget(depends(matchIdx(m)));
                                % Report the document's own name for the entry
                                % ('syncrule_id_2'), which says which of
                                % several enumerated entries is at fault.
                                thisName = docNames{matchIdx(m)};

                                % If dependency is marked as MustBeNotEmpty, ensure it's not empty
                                if isRequiredHere
                                    assert(~isempty(value), ...
                                        'DID:Database:ValidationDependEmpty', ...
                                        'Empty dependency found for "%s" in %s', ...
                                        thisName, doc_name)
                                end

                                % Ensure the dependent ID exists in database or input docs
                                if ~isempty(value)
                                    assert(ischar(value),'DID:Database:ValidationDependNotACharacterArray',...
                                        'Non-character dependency value entered for "%s" in %s',...
                                        thisName,doc_name);
                                    % compare the dependent value to all doc IDs
                                    isOk = ismember(lower(value), all_ids);
                                    assert(isOk,'DID:Database:ValidationDependency', ...
                                        'Dependent doc ID "%s" (%s) of %s not found in the database or input docs', ...
                                        value, thisName, doc_name)
                                end
                            end
                        end

                    case 'file'
                        % Compare the defined vs. actual file names.
                        %
                        % READ file_list AND file_info INDEPENDENTLY. These
                        % used to be three statements under one try/catch with
                        % file_list read last. Dot-indexing an empty file_info
                        % throws -- [] is what a document that binds nothing
                        % carries -- so the throw happened BEFORE file_list was
                        % assigned, and the catch replaced a file_list that was
                        % sitting there, readable and correct, with {}.
                        % checkfiles then reported every required name as
                        % missing "from the file_list in document X", naming the
                        % one field that was right and sending the reader away
                        % from the actual absence, which is the bound file. See
                        % issue #199.
                        %
                        % A document with no files section at all is legitimate
                        % and common -- that is what the try/catch was for --
                        % and it is still handled here, by asking whether the
                        % field is there rather than by letting an error stand
                        % in for the answer.
                        file_list = {};
                        actual_files_here = [];
                        actualFileNames = {};
                        if isfield(docProps,'files') && isstruct(docProps.files) && ~isempty(docProps.files)
                            filesProp = docProps.files;
                            if isfield(filesProp,'file_list') && ~isempty(filesProp.file_list)
                                % Passed on as stored, exactly as before: the
                                % setdiff in checkfiles reads a char list the
                                % same as the cell form, so normalizing here
                                % would be a conversion nothing asks for.
                                file_list = filesProp.file_list;
                            end
                            % "Nothing is bound" reaches us in two shapes: []
                            % (a document read back as a struct) and a 0x0
                            % struct array (did.document/reset_file_info, where
                            % {s.name} yields {} without throwing). Both mean
                            % the same thing, so both are treated alike rather
                            % than the answer depending on which shape the
                            % caller happened to produce.
                            if isfield(filesProp,'file_info') && isstruct(filesProp.file_info) && ~isempty(filesProp.file_info)
                                actual_files_here = filesProp.file_info;
                                actualFileNames = {actual_files_here.name};
                            end
                        end
                        if isempty(expected) && (isSuperClass || isempty(actualFileNames))
                            continue
                        end
                        expectedNames = {expected.name};
                        mustHaveValue = {expected.mustbenotempty};
                        for idx = 1 : numel(actualFileNames)
                            actualFileNames{idx} = char(actualFileNames{idx});
                        end
                        [isvalid,errmsg] = did.database.checkfiles(expectedNames,mustHaveValue,actualFileNames,doc_name,actual_files_here,file_list);
                        assert(isvalid,'DID:Database:ValidationFiles',errmsg);
                    otherwise  % class-specific field
                        % Compare the type and value of all class-specific fields
                        try
                            docValue = docProps.(field);
                        catch E
                            assert(false,'DID:Database:PropertyFieldMissing',E.message);
                        end
                        if isempty(expected), continue; end
                        expectedSubFields = strjoin(unique({expected.name}),',');
                        docSubFields = strjoin(unique(fieldnames(docValue)),',');
                        areSame = strcmpi(expectedSubFields,docSubFields);
                        if ~areSame
                            % Compensate for v1 -> v2 property-block
                            % field renames the V_alpha validator does not
                            % know about. Normalise both sides via the
                            % small alias map and re-compare. See #801.
                            normalizedExpected = ...
                                did.document.i_normalizePropertyBlockFields( ...
                                    field, {expected.name});
                            normalizedDoc = ...
                                did.document.i_normalizePropertyBlockFields( ...
                                    field, fieldnames(docValue));
                            areSame = isequal( ...
                                sort(normalizedExpected(:)), ...
                                sort(normalizedDoc(:)));
                        end
                        assert(areSame,'DID:Database:ValidationFields', ...
                            'Dissimilar sub-fields defined/found for %s field in %s (expected fields "%s" <=> actual fields "%s")', ...
                            field, doc_name, expectedSubFields, docSubFields);
                        for idx = 1 : numel(expected)
                            definition = expected(idx);
                            subfield = definition.name;
                            field_name = [field '.' subfield];
                            % Tolerate v1 -> v2 property-block
                            % renames the schema does not know about:
                            % if the schema's declared subfield isn't on
                            % the body, look for the v2 canonical
                            % via the rename map. See #801.
                            if isfield(docValue, subfield)
                                docSubValue = docValue.(subfield);
                            else
                                aliased = did.document.i_aliasV1ToV2(field, subfield);
                                if ~isempty(aliased) && isfield(docValue, aliased)
                                    docSubValue = docValue.(aliased);
                                else
                                    docSubValue = docValue.(subfield); % fire the original error
                                end
                            end
                            database_obj.validate_field_type_and_value(doc_name, field_name, docSubValue, definition)
                        end
                end
            end
        end

        function validate_field_type_and_value(database_obj, doc_name, field_name, value, definition) %#ok<INUSL>
            % Validate a field value vs. its definition (expected type etc.)
            expectedType   = definition.type;
            expectedParams = definition.parameters;
            switch lower(expectedType)
                case 'integer'
                    if islogical(value)
                        value = double(value);
                    end
                    assert(isnumeric(value), ...
                        'DID:Database:ValidationFieldInteger', ...
                        'Invalid non-numeric sub-field %s found in %s', ...
                        field_name, doc_name);
                    assert(numel(expectedParams)==3|numel(expectedParams)==4, ...
                        'DID:Database:ValidationFieldInteger', ...
                        '3 or 4 parameters must be defined for Integer fields in a document schema, but %d defined', ...
                        numel(expectedParams))
                    if numel(expectedParams)>=4
                        canbeempty = expectedParams(4);
                    else
                        canbeempty = 0;
                    end
                    if isempty(value) && canbeempty
                        isOk = true;
                    elseif isempty(value) && ~canbeempty
                        isOk = false;
                    elseif isnan(value) && expectedParams(3)
                        isOk = true;
                    else
                        isOk = value >= expectedParams(1) && ...
                               value <= expectedParams(2);
                    end
                    assert(isOk,'DID:Database:ValidationFieldInteger', ...
                        'Invalid sub-field %s value found in %s', ...
                        field_name, doc_name);
                    isInteger = (  abs(value-fix(value)) < 1e-12  );
                    assert(isInteger,'DID:Database:ValidationFieldInteger',...
                        'Invalid non-integer value %f provided', value);

                case 'double'
                    assert(isnumeric(value), ...
                        'DID:Database:ValidationFieldDouble', ...
                        'Invalid non-numeric sub-field %s found in %s', ...
                        field_name, doc_name);
                    assert(numel(expectedParams)==3|numel(expectedParams)==4, ...
                        'DID:Database:ValidationFieldDouble', ...
                        '3 or 4 parameters must be defined for Double fields in a document schema, but %d defined', ...
                        numel(expectedParams))
                    if numel(expectedParams)>=4
                        canbeempty = expectedParams(4);
                    else
                        canbeempty = 0;
                    end
                    if isempty(value) && canbeempty
                        isOk = true;
                    elseif isnan(value) && expectedParams(3)
                        isOk = true;
                    else
                        isOk = value >= expectedParams(1) && ...
                            value <= expectedParams(2);
                    end
                    assert(isOk,'DID:Database:ValidationFieldDouble', ...
                        'Invalid sub-field Double %s value found in %s', ...
                        field_name, doc_name);

                case 'matrix'
                    isOk = isempty(value)|isnumeric(value);
                    assert(isOk, ...
                        'DID:Database:ValidationFieldMatrix', ...
                        'Invalid non-numeric Matrix sub-field %s found in %s', ...
                        field_name, doc_name);
                    assert(numel(expectedParams)>=2, ...
                        'DID:Database:ValidationFieldMatrix', ...
                        'At least 2 parameters must be defined for Matrix fields in a document schema, but %d defined', ...
                        numel(expectedParams));
                    % convert size vector to columns
                    sz = size(value);
                    sz = sz(:);
                    nonNans = find(~isnan(expectedParams));
                    if numel(nonNans)==0
                        isOk = true;
                    elseif any(expectedParams(nonNans)==1)
                        isOk = any(sz==1); % allow column/row switch, a vector is a vector; this is temporary
                    else
                        isOk = isequal(sz(nonNans),expectedParams(nonNans));
                    end
                    assert(isOk,'DID:Database:ValidationFieldMatrix', ...
                        'Invalid sub-field %s size %dx%d found in %s', ...
                        field_name, size(value,1), size(value,2), ...
                        doc_name);

                case 'timestamp'
                    assert(ischar(value), ...
                        'DID:Database:ValidationFieldTimestamp', ...
                        'Invalid non-timestamp sub-field %s found in %s', ...
                        field_name, doc_name);
                    value = regexprep(value,'Z$',''); %discard trailing 'Z' (unparsable by LocalDateTime)
                    try
                        jTimestr = java.lang.String(value);
                        java.time.LocalDateTime.parse(jTimestr);  % will croak if unparsable
                    catch
                        assert(false,'DID:Database:ValidationFieldTimeStamp','Invalid timestamp sub-field %s found in %s',...
                            field_name, doc_name);
                    end

                case 'date'
                    % A CALENDAR DATE, NOT AN INSTANT, and the difference is
                    % the whole reason `date` exists as a type separate from
                    % `timestamp` (DID-schema 2026-08-13). PARTIAL PRECISION IS
                    % VALID: a source may give a year, a year-month or a full
                    % date, and forcing the shorter ones into an instant would
                    % invent a month, a day and a time nobody supplied --
                    % `publication.publication_date` is documented "Publication
                    % date/year" for exactly that reason.
                    %
                    % Deliberately NOT parsed with java.time.LocalDateTime like
                    % the `timestamp` case above: LocalDateTime rejects '2019'
                    % and '2019-03', which are the values this type exists to
                    % accept. The regexp is the constraint.
                    %
                    % THIS CASE IS REQUIRED, not defensive: the `otherwise`
                    % branch below ERRORS on an unrecognised type, so a
                    % `date`-typed field reaching this legacy validator without
                    % it would fail as an invalid type rather than be checked.
                    assert(ischar(value) || isempty(value), ...
                        'DID:Database:ValidationFieldDate', ...
                        'Invalid non-char sub-field %s found in %s', ...
                        field_name, doc_name);
                    if ~isempty(value)
                        isOk = ~isempty(regexp(value, ...
                            '^\d{4}(-\d{2}(-\d{2})?)?$', 'once'));
                        assert(isOk, 'DID:Database:ValidationFieldDate', ...
                            ['Invalid date sub-field %s in %s: expected ' ...
                             'YYYY, YYYY-MM or YYYY-MM-DD'], ...
                            field_name, doc_name);
                    end

                case {'char','string'}
                    isOk = isempty(value)|ischar(value);
                    assert(isOk, ...
                        'DID:Database:ValidationFieldChar', ...
                        'Invalid non-char sub-field %s found in %s', ...
                        field_name, doc_name);
                    if numel(expectedParams)==0
                        isOk = true;
                    else
                        isOk = length(value) <= expectedParams(1);
                    end
                    assert(isOk,'DID:Database:ValidationFieldChar', ...
                        'Invalid sub-field %s length %d found in %s', ...
                        field_name, length(value), doc_name);

                case 'did_uid'
                    assert(ischar(value), ...
                        'DID:Database:ValidationFieldUID', ...
                        'Invalid non-UID sub-field %s found in %s', ...
                        field_name, doc_name);
                    if isempty(value), return, end
                    uid_part = '[\dA-F]{16}';
                    regex = [uid_part '_' uid_part];
                    isOk = length(value)==33 && ~isempty(regexpi(value,regex,'once'));
                    assert(isOk,'DID:Database:ValidationFieldUID', ...
                        'Invalid non-UID sub-field %s found in %s', ...
                        field_name, doc_name);

                case 'structure'
                    assert(isempty(value)|isstruct(value),...
                        'DID:Database:ValidationFieldStructure',...
                        'Invalid structure sub-field %s found in %s',...
                        field_name, doc_name);
                case 'cell'
                    assert(isempty(value)|iscell(value),...
                        'DID:Database:ValidationFieldStructure',...
                        'Invalid cell sub-field %s found in %s',...
                        field_name, doc_name);
                otherwise
                    error('DID:Database:ValidationFieldType', ...
                        'Invalid sub-field %s type "%s" defined in %s', ...
                        field_name, expectedType, doc_name);
            end
        end
    end

    % General utility functions used by this class that don't depend on a class object
    methods (Access=protected, Static)
        function value = getUnixTime()
            % Return the current time in UNIX format
            value = java.util.Date().getTime;
        end

        function params = parseOptionalParams(varargin)
            % Return optional input args in struct format
            params = struct;
            if nargin < 1, return, end
            if isstruct(varargin{1})
                params = varargin{1};
                varargin(1) = [];
            end
            for idx = 1 : 2 : length(varargin)
                params.(varargin{idx}) = varargin{idx+1};
            end
        end

        function document_ids = normalizeDocIDs(document_ids)
            % Convert scalar or regular array of doc_ids to cell-array of doc_ids
            if isempty(document_ids)
                document_ids = {};
            elseif isa(document_ids,'string')
                document_ids = arrayfun(@char,document_ids,'uniform',0); %[".." ".."] => {'..','..'}
            elseif ischar(document_ids)
                document_ids = {document_ids};
            elseif ~iscell(document_ids)  % regular array of objs/structs
                document_ids = num2cell(document_ids);
            end
        end

        function s = sqlStringLiteral(s)
            % sqlStringLiteral - a value as a single-quoted SQL string literal
            %
            % S = sqlStringLiteral(S)
            %
            % Returns the text S as an SQL string literal: in single quotes,
            % with each ' inside doubled, e.g. O'Brien -> 'O''Brien'. The
            % search query builder (query_struct_to_sql_str /
            % get_sql_query_str) and the sqlitedb queries put user-supplied
            % values (query values, branch ids, document ids, file names,
            % field names) into the SQL text rather than passing them to
            % mksqlite as bind parameters, so each must be one literal that
            % cannot be broken out of (no SQL injection).
            %
            % Single quotes, not double: SQLite reads a double-quoted token
            % as an identifier when a column of that name is in scope, and
            % only falls back to a string when none is. So "value" was read
            % as the column doc_data.value and matched every document, and
            % "field_idx" was an ambiguous column name (issue #240). A
            % single-quoted token is always a string. DID-python's
            % _sql_escape does the same.
            s = ['''' strrep(char(s), '''', '''''') ''''];
        end % sqlStringLiteral()

        function s = sqlStringList(values)
            % sqlStringList - a list of SQL string literals, for an IN (...) clause
            %
            % S = sqlStringList(VALUES)
            %
            % Returns the cell array of strings VALUES as single-quoted SQL
            % string literals separated by commas, e.g. 'a','b''c'. Single
            % quotes are used (with ' doubled inside) because a double-quoted
            % token that happens to equal a column name, such as "doc_id", is
            % read by SQLite as that column rather than as a string.
            values = cellfun(@did.database.sqlStringLiteral, values, 'UniformOutput', false);
            s = strjoin(values, ',');
        end % sqlStringList()

        function valueMatch = dependsOnSqlMatch(name, value)
            % dependsOnSqlMatch - SQL test of meta.depends_on for depends_on(NAME, VALUE)
            %
            % VALUE_MATCH = dependsOnSqlMatch(NAME, VALUE)
            %
            % Returns the SQL condition on doc_data.value (the document's
            % meta.depends_on row) that is true exactly when the document
            % has a dependency named NAME (any name, if NAME is '*') with
            % value VALUE - as did.query/to_searchstructure and fieldsearch
            % match it: case-sensitive, and only '*' is a wildcard.
            %
            % doc2sql stores the dependencies as 'name1,value1;name2,value2;',
            % so the test is whether that string, with ';' put in front,
            % contains ';NAME,VALUE;' (or, for '*', whether it contains
            % ',VALUE;'). instr is a plain case-sensitive substring test; a
            % LIKE "%NAME,VALUE;%" was neither anchored ('id,X;' also matched
            % 'subject_id,X;', and an empty NAME matched any name) nor
            % case-sensitive. This mirrors DID-python's _depends_on_sql_clause.
            %
            % The test is exact only if NAME and VALUE are non-empty text
            % without the ',' and ';' separators. Otherwise VALUE_MATCH is ''
            % and the query is searched by brute force (see
            % isBruteForceDependsOn).
            valueMatch = '';
            if ~did.database.isDependsOnToken(value)
                return
            end
            value = char(value);
            if (ischar(name) || isStringScalar(name)) && strcmp(name, '*')
                haystack = 'ifnull(doc_data.value,'''')';
                pattern = [',' value ';'];
            elseif did.database.isDependsOnToken(name)
                haystack = '('';'' || ifnull(doc_data.value,''''))';
                pattern = [';' char(name) ',' value ';'];
            else
                return
            end
            % ifnull, so that a document with no dependencies is matched by
            % the negated (NOT ...) test as well
            valueMatch = ['(instr(' haystack ',' did.database.sqlStringList({pattern}) ') > 0)'];
        end % dependsOnSqlMatch()

        function tf = isDependsOnToken(s)
            % isDependsOnToken - can S be matched within meta.depends_on?
            %
            % TF = isDependsOnToken(S)
            %
            % True if S is non-empty text with no ',' or ';' (the separators
            % of the stored 'name,value;' list). See dependsOnSqlMatch.
            tf = (ischar(s) || isStringScalar(s)) && ~isempty(char(s)) ...
                && ~any(char(s) == ',' | char(s) == ';');
        end % isDependsOnToken()

        function tf = isBruteForceDependsOn(query_struct)
            % isBruteForceDependsOn - must a depends_on query be brute-forced?
            %
            % TF = isBruteForceDependsOn(QUERY_STRUCT)
            %
            % True if QUERY_STRUCT (a single search structure) is a depends_on
            % or ~depends_on query that SQL cannot match exactly (see
            % dependsOnSqlMatch), such as one with an empty name. Such a query
            % is tested document by document with fieldsearch instead, so it
            % gives the same answer as on any other DID backend.
            op = strtrim(lower(char(query_struct.operation)));
            op(op=='~') = '';
            tf = strcmp(op, 'depends_on') && ...
                isempty(did.database.dependsOnSqlMatch(query_struct.param1, query_struct.param2));
        end % isBruteForceDependsOn()

        function tf = isBruteForceTerm(query_struct)
            % isBruteForceTerm - is a search term tested by brute force?
            %
            % TF = isBruteForceTerm(QUERY_STRUCT)
            %
            % True if QUERY_STRUCT (a single search structure) is searched
            % by brute_force_search - its documents tested one by one with
            % did.datastructures.fieldsearch - rather than in SQL, as
            % DID-python searches it:
            %   - hasmember and ~hasmember, always. Their members are often
            %     those of an array or cell, which doc2sql stores only as a
            %     summary of its size and class ('[1 3] double'), so SQL
            %     cannot see them (issue #236).
            %   - the depends_on queries SQL cannot match exactly (see
            %     isBruteForceDependsOn).
            % search_doc_ids searches these last in an AND, so they test
            % only the documents the other terms leave.
            op = strtrim(lower(char(query_struct.operation)));
            op(op=='~') = '';
            tf = strcmp(op, 'hasmember') || did.database.isBruteForceDependsOn(query_struct);
        end % isBruteForceTerm()

        function [tf, ids] = baseIdLookupValues(query_struct)
            % baseIdLookupValues - is a search structure a lookup by base.id?
            %
            % [TF, IDS] = baseIdLookupValues(QUERY_STRUCT)
            %
            % TF is true if QUERY_STRUCT (a single search structure) is a
            % base.id exact_string match for a non-empty id, or an OR of such
            % matches nested to any depth. IDS is then a cell array of the ids
            % it looks for. Negated operations are not lookups.
            %
            % The OR tree is walked with a stack rather than by recursion: a
            % query built as q = q | did.query('base.id',...) in a loop nests
            % one level per id, deeper than MATLAB's recursion limit allows.
            tf = false;
            ids = {};
            found = cell(0,1);
            pending = {query_struct};
            while ~isempty(pending)
                s = pending{end};
                pending(end) = [];
                if ~isstruct(s) || ~isscalar(s)
                    return
                end
                switch strtrim(lower(char(s.operation)))
                    case 'exact_string'
                        value = s.param1;
                        if isstring(value) && isscalar(value)
                            value = char(value);
                        end
                        if ~(strcmp(char(s.field), 'base.id') && ischar(value) && isrow(value))
                            return
                        end
                        found{end+1,1} = value; %#ok<AGROW>
                    case 'or'
                        pending(end+1:end+2) = {s.param1, s.param2};
                    otherwise
                        return
                end
            end
            tf = true;
            ids = found;
        end % baseIdLookupValues()

        function fld = validateSqlFieldName(fld)
            % validateSqlFieldName - charset-restrict a query field name
            %
            % FLD = validateSqlFieldName(FLD)
            %
            % Field names are interpolated into the SQL search string. A did.
            % field name is a dotted path of identifier segments, so restrict it
            % to [A-Za-z0-9_.] and ERROR on any other character. Unlike
            % DID-python (which falls back to a brute-force scan on a rejected
            % field name), the MATLAB sql layer has no fallback, so an invalid
            % field name is a hard error. An empty field name is permitted
            % (some operations - e.g. depends_on/isa - do not use it).
            fld = char(fld);
            if ~isempty(fld) && isempty(regexp(fld, '^[A-Za-z0-9_.]+$', 'once'))
                error('DID:Database:InvalidFieldName', ...
                    ['did.query field name "%s" contains characters outside ' ...
                     'the allowed set [A-Za-z0-9_.]'], fld);
            end
        end % validateSqlFieldName()
    end

    % Preferences management
    methods
        function prefNames = get_preference_names(this)
            % GET_PREFERENCE_NAMES - return a cell-array of all defined pref names
            %
            % prefNames = GET_PREFERENCE_NAMES(DATABASE_OBJ)
            %
            % Returns a cell-array of all preference names defined in this DB obj.
            % If no preferences were defined (via SET_PREFERENCE method), an empty
            % cell-array is returned.
            %
            % See also: SET_PREFERENCE, GET_PREFERENCE

            prefNames = this.preferences.keys;
        end
        function value = get_preference(this, pref_name, default_value)
            % GET_PREFERENCE - return value of pre-defined preference in this object.
            %
            % value = GET_PREFERENCE(DATABASE_OBJ, PREF_NAME, [DEFAULT_VALUE])
            %
            % Return the value pre-stored for the specified PREF_NAME in this obj.
            % If no value was pre-stored (via the SET_PREFERENCE method), then if
            % the optional DEFAULT_VALUE input parameter was specified it will be
            % returned; otherwise, an error will be generated.
            %
            % See also: SET_PREFERENCE, GET_PREFERENCE_NAMES

            if nargin < 2 || isempty(pref_name)
                error('DID:Database:MissingPrefName','The get_preference method requires a valid preference name input parameter')
            elseif ~ischar(pref_name) && ~isa(pref_name,'string')
                error('DID:Database:InvalidPrefName','The get_preference method requires a valid preference name input parameter')
            end
            try
                value = this.preferences(pref_name);
            catch
                if nargin  > 2
                    value = default_value;
                else
                    error('DID:Database:InvalidPreference','Preference value %s is not defined', pref_name)
                end
            end
        end
        function set_preference(this, pref_name, value)
            % SET_PREFERENCE - sets value of specified preference in this object.
            %
            % SET_PREFERENCE(DATABASE_OBJ, PREF_NAME, [VALUE])
            %
            % Sets the value of the specified PREF_NAME preference in this obj.
            % If VALUE is not specified, an empty [] value will be set.
            %
            % See also: GET_PREFERENCE, GET_PREFERENCE_NAMES

            if nargin < 2 || isempty(pref_name)
                error('DID:Database:MissingPrefName','The set_preference method requires a valid preference name input parameter')
            elseif ~ischar(pref_name) && ~isa(pref_name,'string')
                error('DID:Database:InvalidPrefName','The set_preference method requires a valid preference name input parameter')
            end
            if nargin < 3, value = []; end  % default = empty value
            this.preferences(pref_name) = value;
        end
    end

    % Static methods (not database-specific)
    methods(Static)
        function [isvalid,errmsg] = checkfiles(expectedNames,mustHaveValue,actualFileNames, doc_name, files, actual_file_list)
            % CHECKFILES - check to make sure that files that are offered match those that are expected or needed
            %
            % [ISVALID,ERRMSG] = CHECKFILES(EXPECTEDNAMES, MUSTHAVEVALUE, ACTUALFILENAMES, DOC_NAME, files, actual_file_list)
            %
            %
            isvalid = 0;
            errmsg = '';

            % need to check:
            %  1 - that every entry of the expected file_list is present in the actual document's file_list
            %  2 - that every entry of the actual document's file_list is valid (it might differ from
            %      the literal expected file_list if there are enumerated files that end in _##)
            %  3 - that every file that is required to be present is in fact present
            %
            % 1 and 3 are DIFFERENT ABSENCES and are reported differently. A
            % name the schema requires can be missing from the document's
            % file_list (1), or it can be there in the file_list -- declared,
            % correctly -- with nothing bound to it in file_info (3). The
            % second is the common one, and it used to arrive here disguised as
            % the first: the caller lost the document's file_list to an
            % exception and passed {}, so every declared name looked absent
            % from a list that in fact held it. See issue #199.

            % check that each expectedName has a match in the actualFileNames
            expectedNamesList = unique(expectedNames);
            actualFileNamesList = unique(actualFileNames);

            % Step 1: are any expectedNames missing in the actual file list?
            missing_files = setdiff(expectedNamesList,actual_file_list);
            if ~isempty(missing_files)
                errmsg = sprintf('Some required files are missing (including %s) from the file_list in document %s', missing_files{1}, doc_name);
                % A required file_list entry is absent - reject the document.
                % Execution used to fall through to isvalid = 1 below, so
                % add_docs committed a document that was missing a required
                % file: schema validation failed open.
                isvalid = 0;
                return;
            end

            % Step 2: are all files in the actual document's file_list valid?
            areSame = 1;
            for i=1:numel(actualFileNamesList)
                exact_match = any(strcmp(actualFileNamesList{i},expectedNames));
                begin_match = 0;
                if ~exact_match
                    for j=1:numel(expectedNamesList)
                        if did.database.isfilenamematch(expectedNamesList{j},actualFileNamesList{i})
                            begin_match = 1;
                            break;
                        end
                    end
                end
                areSame = areSame & (exact_match | begin_match);
                if ~areSame
                    break;
                end
            end

            if ~areSame
                errmsg=sprintf('Dissimilar files defined/found (including %s) for %s', actualFileNamesList{i}, doc_name);
                return;
            end

            % Step 3: loop over all required files and ensure they exist
            for idx = 1 : numel(mustHaveValue)
                expectedValue = mustHaveValue{idx};
                if ~isempty(expectedValue) && expectedValue
                    item_name = expectedNames{idx};
                    idx2 = did.database.findfilematch(item_name,actualFileNames);
                    if isempty(idx2)
                        % The name IS in the document's file_list -- step 1
                        % above established that -- but nothing is bound to it
                        % in files.file_info, so there is no file to look for.
                        % Say that, and say it about file_info: the file_list
                        % is correct here, and blaming it is what cost the
                        % debugging time in issue #199.
                        %
                        % Falling out of an empty loop and reaching isvalid = 1
                        % below is the same fail-open PR #182 closed for step 1:
                        % a required file was absent and the document was
                        % committed anyway.
                        errmsg = sprintf(['Required file "%s" is declared in the file_list of %s ' ...
                            'but no file is bound to that name (files.file_info has no entry for it)'], ...
                            item_name, doc_name);
                        isvalid = 0;
                        return;
                    end
                    for k=1:numel(idx2)
                        locations = files(idx2(k)).locations;
                        found = did.database.canfindonefile(locations);
                        if ~found
                            errmsg = sprintf('Missing file %s in %s',item_name,doc_name);
                            return;
                        end
                    end
                end
            end
            isvalid = 1;
        end % checkfiles()
        function index = findfilematch(expectedName,actualNames)
            % INDEX = FINDFILEMATCH(EXPECTEDNAME, ACTUALNAMES)
            %
            % Return the index of the item in the cell array of strings ACTUALNAMES
            % that matches the EXPECTEDNAME. EXPECTEDNAME can either be an exact match
            % or can a string 'ANYTHING_#' and ACTUALNAMES{INDEX} can have a number (e.g., 'ANYTHING_5').
            %
            arguments
                expectedName (1,:) char
                actualNames cell {mustBeText}
            end
            index = find(strcmp(expectedName,actualNames));
            if isempty(index) && expectedName(end)=='#'
                tf = startsWith(actualNames,expectedName(1:end-1));
                indexes = find(tf);
                for k=1:numel(indexes)
                    if did.database.isfilenamematch(expectedName,actualNames{indexes(k)})
                        index(end+1) = k;
                    end
                end
            end
        end % findfilematch()
        function b = isfilenamematch(expectedName,actualName)
            % ISFILENAMEMATCH - are two file names matched?
            %
            % B = ISFILENAMEMATCH(EXPECTEDNAME,ACTUALNAME)
            %
            % EXPECTEDNAME and ACTUALNAME can match if
            %   1) they are equal
            %   2) If EXPECTEDNAME ends in a '#', ACTUALNAME can begin
            %      with EXPECTEDNAME and end in an integer.
            b = isequal(expectedName,actualName);
            if ~b
                if expectedName(end)=='#'
                    tf = startsWith(actualName,expectedName(1:end-1));
                    if tf
                        rest_of_name = actualName(numel(expectedName):end);
                        b = all(rest_of_name>=double('0') & rest_of_name<=double('9'));
                    end
                end
            end
        end % isfilenamematch()
        function found = canfindonefile(locations)
            % CANFINDONEFILE - can we find at least one file for this?
            found = false;
            for idx2 = 1 : numel(locations)
                fileLocation = locations(idx2).location;
                if isfile(fileLocation)
                    found = true;
                    break
                else
                    % If it is not a local file, existence is not pre-checked
                    % here; it is evaluated when attempting to read or download
                    % the file. This includes http(s) URLs: validation does no
                    % network I/O, so an unreachable URL is reported when the
                    % file is read rather than when the document is added.
                    found = true;
                end
            end
        end % canfindonefile
    end % Static methods
end % database classdef

function manifestPath = localSeriesManifestPath(document_obj, name, additionalRoots)
    % Where a series' manifest is on disk, or '' if it is not on this machine.
    %
    % The manifest is an ordinary file of the document, so its uid is in
    % file_info and finding it needs nothing but the document and the
    % filesystem -- which is what lets every series accessor keep
    % cachedPathForFile's promise of no SQL and no network.
    %
    % Shared by the member lookup and the series accessors so that all of
    % them agree on which copy of the manifest is authoritative: the global
    % file cache first, then the database's own roots, the same order
    % do_open_doc uses.
    %
    % REMOTE-ONLY MANIFESTS. This helper is deliberately no-network: a
    % manifest whose bytes live only in the cloud resolves to '' here, and
    % it is up to the retrieval-authorized caller to fetch. That path is
    % did.implementations.sqlitedb/fetchSeriesManifestBytes, which offers
    % the manifest's file_info location to the customFileHandler and lands
    % the bytes at filecachepath/<manifestUid> -- so the next call to this
    % function is a cachedPathForUid hit, with no network again. See
    % VH-Lab/DID-matlab#201.

    manifestPath = '';

    if ~document_obj.isFileSeries(name), return; end

    manifestUids = document_obj.fileUids(name);
    for i = 1:numel(manifestUids)
        thisPath = did.file.cachedPathForUid(manifestUids{i}, ...
            'additionalRoots', additionalRoots);
        if ~isempty(thisPath)
            manifestPath = thisPath;
            return;
        end
    end
end

function [tf, filePath] = localSeriesMemberPath(document_obj, filename, additionalRoots)
    % Where a file series member is on disk, from the document and the
    % filesystem alone.
    %
    % Local helper for did.database/cachedPathForFile. It keeps that method's
    % promise -- no SQL, no network, safe from any thread and any process --
    % which is why it takes the roots as an argument rather than asking the
    % database for them: everything it needs is already in hand.
    %
    % A member's uid lives in the series' manifest rather than in file_info,
    % so this is two resolutions instead of one: the manifest by its own uid,
    % then the member by the uid at slot INDEX. The second is a single seek,
    % not a read of the whole manifest (did.file.readSeriesManifestUid), so
    % walking a pyramid level costs one small read per member.
    %
    % See also: did.database/cachedPathForFile, did.document/seriesMemberOf

    tf = false;
    filePath = '';

    [stem, index] = document_obj.seriesMemberOf(filename);
    if isempty(stem), return; end
    % INDEX is the one-based MANIFEST position, not the number in the
    % name: seriesMemberOf has already applied the document's base
    % (NAME_1 of a did_v1 document and NAME_0 of a V_eta one are both 1).
    if ~isscalar(index) || index < 1 || index ~= round(index), return; end

    manifestPath = localSeriesManifestPath(document_obj, stem, additionalRoots);
    if isempty(manifestPath), return; end

    try
        memberUid = did.file.readSeriesManifestUid(manifestPath, index);
    catch
        % "Not on this machine" is this function's whole vocabulary; a
        % corrupt manifest is reported where it can be acted on, by
        % open_doc.
        return;
    end
    if isempty(memberUid), return; end

    thisPath = did.file.cachedPathForUid(memberUid, ...
        'additionalRoots', additionalRoots);
    if isempty(thisPath), return; end

    tf = true;
    filePath = thisPath;
end

function restoreJournalMode(database_obj)
    % restoreJournalMode - restore the SQLite rollback journal.
    %
    % Local helper used by add_docs' onCleanup so that journal_mode is
    % restored to DELETE even if the document insertion loop throws. Failures
    % to restore are best-effort and ignored (mirrors the original guarded call).
    try
        database_obj.run_sql_query('pragma journal_mode=DELETE');
    catch
        % best-effort restore; ignore failures
    end
end