classdef query
    % did2.query  Query value + in-memory evaluator for v2 documents.
    %
    %   did2.query implements the abstract query model documented in
    %   did-schema/schemas/did_query_model.md, evaluated directly against
    %   the v2 class-scoped wire shape (see did2.document).
    %
    %   The query value is a tree of search structures combined by boolean
    %   composition. A search structure has four parts:
    %
    %       field      - dot-path selector inside the document. May carry
    %                    `[*]` segments to iterate array-of-structure
    %                    fields with existential semantics. `''` for
    %                    whole-document predicates such as `isa`.
    %       operation  - operator name. May be prefixed with `~` to
    %                    negate (all operators except `or`).
    %       param1     - first operator parameter.
    %       param2     - second operator parameter.
    %
    %   In memory: did2.query.searchstructure is a struct array; the array
    %   elements are AND-ed. OR is a single struct whose operation is `or`
    %   and whose param1 / param2 are sub-search-structure arrays.
    %
    %   Independent vs. correlated array predicates: per the model spec,
    %   two `[*]` predicates over the same array combined with `and()` do
    %   not necessarily refer to the same element. Each search structure
    %   resolves its `[*]` paths independently. So on an entry list
    %
    %       and(did2.query('s.parameters[*].variable.name', 'exact_string', 'orientation'), ...
    %           did2.query('s.parameters[*].quantity.value', 'exact_number', 45))
    %
    %   matches a document whose 45 belongs to a DIFFERENT entry than its
    %   orientation. To ask about ONE element, use `hasanyelement`:
    %
    %   hasanyelement (correlated, "same element"): field names an array
    %   (of structures, usually); param1 is a SUB-QUERY (a did2.query, or a
    %   search-structure array) whose field paths are read RELATIVE TO ONE
    %   ELEMENT. The document matches when at least one element satisfies
    %   the WHOLE sub-query:
    %
    %       sub = and(did2.query('variable.name', 'exact_string', 'orientation'), ...
    %                 did2.query('quantity.value', 'exact_number', 45));
    %       q = did2.query('s.parameters', 'hasanyelement', sub);
    %
    %   Any operator may appear in the sub-query (exact_string,
    %   exact_number, lessthan..., contains_string, regexp, hasfield, `~`
    %   negation, and/or, a nested hasanyelement over an array inside the
    %   element); a sub-query field of '' is the element itself, so
    %   hasanyelement also works over a flat list (e.g. of numbers).
    %   `~hasanyelement` matches when NO element satisfies the sub-query,
    %   which includes a missing or empty array. The elements are those of
    %   the value at field: every entry of a structure array, cell array or
    %   numeric/logical vector; a single structure or a text value is ONE
    %   element (JSON stores a one-entry array of structures as an object);
    %   a missing field or [] has none. field may itself carry `[*]`
    %   segments (each array they reach is searched) and a trailing `[*]`
    %   is ignored. isa and depends_on are document-level and are not
    %   meaningful inside a sub-query. did2.database.sqlitedb compiles it to
    %   json_each over the array (see did2.database.compileQuery).
    %
    %   member_of_session (Proposed (not decided); did-schema #414,
    %   flat-layout plan step 6): a document-level term that matches the
    %   documents STATED to belong to a session, answered from a database's
    %   session index, never from a field of the document (did-schema
    %   docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
    %   [session membership is stated, not stored], [a relation's
    %   sessions], [session membership is its own table]). field is '';
    %   param1 is a session id, or a list of them (a member of any one
    %   matches):
    %
    %       q = did2.query('', 'member_of_session', sid);
    %
    %   A did_v1 document carried whole is a member of its own
    %   base.session_id, which the index reads ([session membership is
    %   stated, not stored]), so one term finds v1 and v2 documents
    %   together ([a query may join v1 and v2 documents]).
    %   `~member_of_session` matches a document that is a member of none of
    %   them. What a document is a member of is known only to a database:
    %   did2.database.sqlitedb answers the term from its `session_membership`
    %   table and binds it (see bindMembership) for its in-memory recheck. On
    %   one document an unbound term is an error. It is document-level, like
    %   isa: inside a hasanyelement sub-query an element has no id and is a
    %   member of nothing.
    %
    %   did2.query Properties:
    %       searchstructure - struct array of the four-tuple form above.
    %
    %   did2.query Methods:
    %       query    - construct a query (see usage below).
    %       and      - conjunction.
    %       or       - disjunction.
    %       matches  - logical scalar; does this query match one document?
    %       filter   - subset (or logical mask) over a list of documents.
    %       hasNested, resolveNested - depends_on whose target is a query
    %       hasMembership, bindMembership - member_of_session terms
    %
    %   did2.query Static Methods:
    %       all    - match every document (`isa base`).
    %       none   - match no document.
    %       searchstruct - build a single search structure.
    %       sessionIdList - the session ids of a member_of_session term.
    %       evaluate - low-level: evaluate a searchstructure against a struct.
    %       resolvePath - low-level: resolve a `[*]`-aware dot-path.
    %
    %   Usage:
    %       q = did2.query('base.id', 'exact_string', someId);
    %       q = did2.query('base.name', 'regexp', '^subject_');
    %       q = did2.query('', 'isa', 'demoA');
    %       q = did2.query('axes[*].unit', 'exact_string', 'micrometer');
    %       q = did2.query('base.name', 'wildcard', 'subject_*');   % any case
    %       q = did2.query('', 'depends_on', 'subject_id', {id1, id2});  % any of
    %       q = did2.query('', 'depends_on', 'ingredient_id', ...       % its target
    %               did2.query('chemical.value.substance.name', ...      % matches a
    %                          'exact_string', 'peptone'));              % query
    %       q = did2.query('s.parameters', 'hasanyelement', ...      % ONE entry
    %               and(did2.query('variable.name', 'exact_string', 'orientation'), ...
    %                   did2.query('quantity.value', 'exact_number', 45)));
    %       q = did2.query('', 'member_of_session', sid);   % stated members
    %       q = and(q1, q2);  q = or(q1, q2);
    %       tf = q.matches(doc);
    %       hits = q.filter(docList);
    %
    %   See also: did2.document, did2.schema.cache, did_query_model.md.

    properties (SetAccess = protected, GetAccess = public)
        searchstructure
    end

    methods
        function obj = query(field, op, param1, param2)
            % query - construct a did2.query.
            %
            %   q = did2.query()                       empty query (matches all).
            %   q = did2.query(searchstruct)           wrap a single struct.
            %   q = did2.query(field, op)              op with no params.
            %   q = did2.query(field, op, param1)
            %   q = did2.query(field, op, param1, param2)
            if nargin == 0
                obj.searchstructure = did2.query.emptySearchstruct();
                return;
            end
            if nargin == 1
                if isstruct(field)
                    did2.query.validateSearchstructFields(field);
                    obj.searchstructure = field;
                    return;
                elseif isempty(field)
                    obj.searchstructure = did2.query.emptySearchstruct();
                    return;
                else
                    error('did2:query:badInput', ...
                        'did2.query with one argument expects a search-struct or empty.');
                end
            end
            if nargin < 3, param1 = ''; end
            if nargin < 4, param2 = ''; end
            obj.searchstructure = did2.query.searchstruct(field, op, param1, param2);
        end

        function C = and(A, B)
            % and - conjunction of two queries.
            arguments
                A (1,1) did2.query
                B (1,1) did2.query
            end
            C = did2.query();
            C.searchstructure = [A.searchstructure(:); B.searchstructure(:)];
        end

        function C = or(A, B)
            % or - disjunction of two queries.
            arguments
                A (1,1) did2.query
                B (1,1) did2.query
            end
            C = did2.query();
            C.searchstructure = did2.query.searchstruct( ...
                '', 'or', A.searchstructure(:), B.searchstructure(:));
        end

        function tf = matches(obj, doc)
            % matches - evaluate this query against a single document.
            tf = did2.query.evaluateAll(obj.searchstructure, ...
                did2.query.docToStruct(doc));
        end

        function out = filter(obj, docs, opts)
            % filter - return the elements of docs that match.
            %
            %   hits = q.filter(docArray)
            %   hits = q.filter(docArray, AsMask=true) returns a logical mask.
            arguments
                obj
                docs
                opts.AsMask (1,1) logical = false
            end
            n = numel(docs);
            mask = false(1, n);
            for k = 1:n
                if iscell(docs)
                    d = docs{k};
                else
                    d = docs(k);
                end
                mask(k) = obj.matches(d);
            end
            if opts.AsMask
                out = mask;
                return;
            end
            out = docs(mask);
        end

        function tf = hasNested(obj)
            % hasNested - does any depends_on in this query target a query?
            %
            %   A `depends_on` term's param2 may be a did2.query: the edge
            %   must point at a document that matches it,
            %
            %       q = did2.query('', 'depends_on', 'ingredient_id', ...
            %               did2.query('chemical.value.substance.name', ...
            %                          'exact_string', 'peptone'));
            %
            %   (any formulation with peptone as an ingredient). Such a
            %   query needs a database to evaluate; see resolveNested.
            tf = did2.query.anyNested(obj.searchstructure);
        end

        function q = resolveNested(obj, idsOf)
            % resolveNested - replace each nested depends_on target by its ids
            %
            %   Q2 = q.resolveNested(IDSOF) returns the query with every
            %   depends_on whose param2 is a did2.query replaced by the
            %   cellstr IDSOF(thatQuery) -- the ids of the documents it
            %   matches -- so Q2 can be evaluated on one document (an edge
            %   to any of those ids matches). IDSOF is a function handle,
            %   typically @(inner) db.searchIds(inner), which resolves
            %   deeper nesting itself. Inside `or` branches too.
            arguments
                obj
                idsOf (1,1) function_handle
            end
            q = obj;
            q.searchstructure = did2.query.resolveArray(obj.searchstructure, idsOf);
        end

        function tf = hasMembership(obj)
            % hasMembership - does this query hold a member_of_session term?
            %
            %   Such a term needs a database to evaluate (see
            %   bindMembership). Inside `or` branches too.
            tf = did2.query.anyMembership(obj.searchstructure);
        end

        function q = bindMembership(obj, isMember)
            % bindMembership - give each member_of_session term its database
            %
            %   Q2 = q.bindMembership(ISMEMBER) returns the query with every
            %   member_of_session term (and its negation) bound to the
            %   function handle ISMEMBER, so Q2 can be evaluated on one
            %   document: ISMEMBER(ID, SIDS) returns true when the document
            %   with id ID is a member of any session in SIDS (a cellstr).
            %   did2.database.sqlitedb binds it to a lookup in its
            %   session_membership table. Inside `or` branches too; the
            %   term's param2 holds the handle.
            arguments
                obj
                isMember (1,1) function_handle
            end
            q = obj;
            q.searchstructure = did2.query.bindArray(obj.searchstructure, isMember);
        end
    end

    methods (Static)
        function q = all()
            % all - match every document: one whose class chain holds the
            %   root class, `base` (every did_v1 document, and v2 before the
            %   switch) or `document` (the root after it; did-schema [flat
            %   document layout is the target], Jess Haley, 2026-11-30).
            q = did2.query('', 'isa', 'base', '') | did2.query('', 'isa', 'document', '');
        end

        function q = none()
            % none - match no document.
            q = did2.query('', 'isa', '__did2_no_such_class__', '');
        end

        function ss = searchstruct(field, operation, param1, param2)
            % searchstruct - build a single four-tuple search structure.
            arguments
                field char
                operation (1,:) char {did2.query.mustBeKnownOp}
                param1 = ''
                param2 = ''
            end
            if any(strcmp(operation, {'hasanyelement', '~hasanyelement'}))
                did2.query.subquerySearchstruct(param1);   % errors if not a sub-query
            end
            if any(strcmp(operation, {'member_of_session', '~member_of_session'}))
                did2.query.sessionIdList(param1);   % errors if not a session id or list
            end
            ss = struct( ...
                'field', field, ...
                'operation', operation, ...
                'param1', {param1}, ...
                'param2', {param2});
        end

        function re = wildcardToRegexp(pattern)
            % wildcardToRegexp - a `wildcard` pattern as an anchored regexp
            %
            %   '*' matches any run of characters (none included); '\*' is a
            %   literal star; everything else is literal.
            arguments
                pattern {mustBeText}
            end

            parts = regexp(char(pattern), '(?<!\\)\*', 'split');
            parts = cellfun(@(x) regexptranslate('escape', strrep(x, '\*', '*')), parts, ...
                'UniformOutput', false);
            re = ['^' strjoin(parts, '.*') '$'];
        end

        function like = wildcardToLike(pattern)
            % wildcardToLike - a `wildcard` pattern as a SQL LIKE pattern
            %
            %   For `LIKE ? ESCAPE '\'`: '*' becomes '%', a literal '%', '_'
            %   or '\' is escaped, '\*' becomes a literal star.
            arguments
                pattern % untyped: compileQuery passes a wildcard term's target unchecked; char() below
            end

            parts = regexp(char(pattern), '(?<!\\)\*', 'split');
            for k = 1:numel(parts)
                x = strrep(parts{k}, '\*', char(0));
                x = strrep(x, '\', '\\');
                x = strrep(x, '%', '\%');
                x = strrep(x, '_', '\_');
                parts{k} = strrep(x, char(0), '*');
            end
            like = strjoin(parts, '%');
        end

        function tf = evaluate(ss, docStruct)
            % evaluate - low-level evaluator over a single search struct
            %   or a search-struct array (AND-ed).
            tf = did2.query.evaluateAll(ss, docStruct);
        end

        function sids = sessionIdList(param1)
            % sessionIdList - the session ids of a member_of_session term
            %
            %   SIDS = did2.query.sessionIdList(PARAM1): PARAM1, a text or a
            %   list of texts (cellstr or string array), as a 1xN cellstr;
            %   an error for anything else. did2.database.compileQuery reads
            %   a term's sessions with it.
            if ischar(param1) && (isrow(param1) || isempty(param1))
                sids = {param1};
            elseif isstring(param1) && all(~ismissing(param1(:)))
                sids = reshape(cellstr(param1), 1, []);
            elseif iscell(param1) && all(cellfun(@(x) ischar(x) ...
                    || (isstring(x) && isscalar(x) && ~ismissing(x)), param1(:)))
                sids = reshape(cellfun(@char, param1, 'UniformOutput', false), 1, []);
            else
                error('did2:query:badMembership', ...
                    ['member_of_session takes a session id (text) or a list of ' ...
                     'session ids as param1; got %s.'], class(param1));
            end
        end

        function values = resolvePath(s, fieldPath)
            % resolvePath - return a cell array of leaf values at fieldPath.
            %
            %   `[*]` segments expand the value list existentially. An
            %   unresolvable path returns an empty cell array.
            arguments
                s
                fieldPath (1,:) char
            end
            values = did2.query.walkPath(s, fieldPath);
        end
    end

    % ---- private static helpers ----
    methods (Static, Access = private)
        function parts = splitPath(fieldPath)
            % splitPath - strsplit(fieldPath, '.'), remembered per path.
            %   The in-memory recheck walks the same few paths for every
            %   document a search returns; splitting each anew was the
            %   largest self time of a migrated NDI session's reads
            %   (NDI-matlab run 42261433789: 701,340 strsplit calls, 28 s
            %   of a 157 s getprobes). Paths are few, so the memo stays small;
            %   it is capped all the same.
            persistent memo
            if ~ischar(fieldPath)
                parts = strsplit(fieldPath, '.');   % as before, not remembered
                return;
            end
            if isempty(memo)
                memo = containers.Map('KeyType', 'char', 'ValueType', 'any');
            end
            if isKey(memo, fieldPath)
                parts = memo(fieldPath);
                return;
            end
            parts = strsplit(fieldPath, '.');
            if memo.Count < 20000
                memo(fieldPath) = parts;
            end
        end

        function ss = emptySearchstruct()
            ss = struct('field', {}, 'operation', {}, 'param1', {}, 'param2', {});
        end

        function validateSearchstructFields(s)
            required = {'field', 'operation', 'param1', 'param2'};
            actual = sort(fieldnames(s));
            if ~isequal(sort(required(:)), actual(:))
                error('did2:query:badStruct', ...
                    'Search structure must have fields field/operation/param1/param2.');
            end
        end

        function s = docToStruct(doc)
            if isa(doc, 'did2.document')
                s = doc.toStruct();
            elseif isstruct(doc) && isscalar(doc)
                s = doc;
            else
                error('did2:query:badDoc', ...
                    'matches() expects a did2.document or scalar struct, got %s.', ...
                    class(doc));
            end
        end

        function ss = subquerySearchstruct(sub)
            % The search-structure array of a hasanyelement sub-query.
            if isa(sub, 'did2.query') && isscalar(sub)
                ss = sub.searchstructure;
            elseif isstruct(sub) && (isempty(sub) || isequal(sort(fieldnames(sub)), ...
                    sort({'field'; 'operation'; 'param1'; 'param2'})))
                ss = sub;
            else
                error('did2:query:badSubquery', ...
                    ['hasanyelement takes a sub-query as param1: a did2.query ' ...
                     '(or a search-structure array) whose paths are read ' ...
                     'relative to one element of the array.']);
            end
        end

        function tf = evaluateAll(searchArray, doc)
            % AND across the searchstructure array. An empty array matches.
            tf = true;
            if isempty(searchArray)
                return;
            end
            for k = 1:numel(searchArray)
                if ~did2.query.evaluateOne(searchArray(k), doc)
                    tf = false;
                    return;
                end
            end
        end

        function tf = evaluateOne(ss, doc)
            op = ss.operation;
            isNeg = ~isempty(op) && op(1) == '~';
            if isNeg
                op = op(2:end);
            end
            switch op
                case 'or'
                    if isNeg
                        error('did2:query:badOperator', ...
                            'The `or` operator cannot be negated; negate the leaves.');
                    end
                    tf = did2.query.evaluateAll(ss.param1, doc) ...
                        || did2.query.evaluateAll(ss.param2, doc);
                    return;
                case 'isa'
                    tf = did2.query.opIsa(doc, ss.param1);
                case 'depends_on'
                    tf = did2.query.opDependsOn(doc, ss.param1, ss.param2);
                case 'hasanysubfield_contains_string'
                    tf = did2.query.opHasAnySubfieldContains(doc, ss.field, ...
                        ss.param1, ss.param2);
                case 'hasanysubfield_exact_string'
                    tf = did2.query.opHasAnySubfieldExact(doc, ss.field, ...
                        ss.param1, ss.param2);
                case 'hasanyelement'
                    tf = did2.query.opHasAnyElement(doc, ss.field, ss.param1);
                case 'hasfield'
                    tf = ~isempty(did2.query.walkPath(doc, ss.field));
                case 'hasmember'
                    tf = did2.query.opHasMember(doc, ss.field, ss.param1);
                case 'member_of_session'
                    tf = did2.query.opMemberOfSession(doc, ss.param1, ss.param2);
                case {'exact_string', 'exact_string_anycase', 'wildcard', ...
                      'contains_string', 'regexp', ...
                      'exact_number', 'lessthan', 'lessthaneq', ...
                      'greaterthan', 'greaterthaneq'}
                    tf = did2.query.opScalar(op, doc, ss.field, ss.param1);
                otherwise
                    error('did2:query:unknownOperator', ...
                        'Unknown operator "%s".', ss.operation);
            end
            if isNeg
                tf = ~tf;
            end
        end

        function tf = anyNested(ss)
            arguments
                ss struct
            end

            tf = false;
            for k = 1:numel(ss)
                op = char(ss(k).operation);
                if strcmp(op, 'or')
                    tf = did2.query.anyNested(ss(k).param1) || did2.query.anyNested(ss(k).param2);
                elseif any(strcmp(op, {'depends_on', '~depends_on'}))
                    tf = isa(ss(k).param2, 'did2.query');
                end
                if tf, return; end
            end
        end

        function tf = anyMembership(ss)
            arguments
                ss struct
            end

            tf = false;
            for k = 1:numel(ss)
                op = char(ss(k).operation);
                if strcmp(op, 'or')
                    tf = did2.query.anyMembership(ss(k).param1) ...
                        || did2.query.anyMembership(ss(k).param2);
                elseif any(strcmp(op, {'hasanyelement', '~hasanyelement'}))
                    tf = did2.query.anyMembership(did2.query.subquerySearchstruct(ss(k).param1));
                else
                    tf = any(strcmp(op, {'member_of_session', '~member_of_session'}));
                end
                if tf, return; end
            end
        end

        function ss = bindArray(ss, isMember)
            arguments
                ss struct
                isMember (1,1) function_handle
            end

            for k = 1:numel(ss)
                op = char(ss(k).operation);
                if strcmp(op, 'or')
                    ss(k).param1 = did2.query.bindArray(ss(k).param1, isMember);
                    ss(k).param2 = did2.query.bindArray(ss(k).param2, isMember);
                elseif any(strcmp(op, {'hasanyelement', '~hasanyelement'}))
                    % bound there too: an element has no id, so it is a
                    % member of nothing (the term is document-level)
                    ss(k).param1 = did2.query.bindArray( ...
                        did2.query.subquerySearchstruct(ss(k).param1), isMember);
                elseif any(strcmp(op, {'member_of_session', '~member_of_session'}))
                    ss(k).param2 = isMember;
                end
            end
        end

        function ss = resolveArray(ss, idsOf)
            arguments
                ss struct
                idsOf (1,1) function_handle
            end

            for k = 1:numel(ss)
                op = char(ss(k).operation);
                if strcmp(op, 'or')
                    ss(k).param1 = did2.query.resolveArray(ss(k).param1, idsOf);
                    ss(k).param2 = did2.query.resolveArray(ss(k).param2, idsOf);
                elseif any(strcmp(op, {'depends_on', '~depends_on'})) && isa(ss(k).param2, 'did2.query')
                    ids = idsOf(ss(k).param2);
                    ss(k).param2 = reshape(cellstr(ids), 1, []);
                end
            end
        end

        % ---- operator implementations ----

        function tf = opIsa(doc, className)
            className = char(className);
            tf = false;
            if ~isfield(doc, 'document_class') || ~isstruct(doc.document_class)
                return;
            end
            dc = doc.document_class;
            if isfield(dc, 'class_name') && did2.query.charEq(dc.class_name, className)
                tf = true;
                return;
            end
            if ~isfield(dc, 'superclasses') || isempty(dc.superclasses)
                return;
            end
            sc = dc.superclasses;
            n = numel(sc);
            for k = 1:n
                if isstruct(sc)
                    entry = sc(k);
                elseif iscell(sc)
                    entry = sc{k};
                else
                    continue;
                end
                if isstruct(entry) && isfield(entry, 'class_name') ...
                        && did2.query.charEq(entry.class_name, className)
                    tf = true;
                    return;
                end
            end
        end

        function tf = opDependsOn(doc, name, value)
            tf = false;
            if ~isfield(doc, 'depends_on') || isempty(doc.depends_on)
                return;
            end
            entries = doc.depends_on;
            name = char(name);
            if isa(value, 'did2.query')
                error('did2:query:nestedNeedsDatabase', ...
                    ['A depends_on whose target is itself a query cannot be ' ...
                     'evaluated on one document: what the target matches is ' ...
                     'only known to a database. Search a database ' ...
                     '(did2.database.sqlitedb resolves it), or resolve it ' ...
                     'first with q.resolveNested(@(inner) <ids matching inner>).']);
            end
            if iscell(value) || (isstring(value) && ~isscalar(value))
                value = cellstr(value);     % an id list: any one of them
            else
                value = {char(value)};
            end
            for k = 1:numel(entries)
                if isstruct(entries)
                    e = entries(k);
                elseif iscell(entries)
                    e = entries{k};
                else
                    continue;
                end
                if ~isstruct(e)
                    continue;
                end
                gotName = isfield(e, 'name') && did2.query.charEq(e.name, name);
                if strcmp(name, '*')
                    gotName = true;
                end
                % Accept document_id (v2 canonical), value
                % (earlier draft), and id (raw v1) so this in-memory
                % evaluator works on bodies at any stage of the
                % migration pipeline.
                if isfield(e, 'document_id')
                    v = e.document_id;
                elseif isfield(e, 'value')
                    v = e.value;
                elseif isfield(e, 'id')
                    v = e.id;
                else
                    v = [];
                end
                gotValue = (ischar(v) || (isstring(v) && isscalar(v))) ...
                    && any(strcmp(char(v), value));
                if gotName && gotValue
                    tf = true;
                    return;
                end
            end
        end

        function tf = opMemberOfSession(doc, sessions, isMember)
            % member_of_session: the database's answer (bindMembership) for
            % this document's id
            if ~isa(isMember, 'function_handle')
                error('did2:query:membershipNeedsDatabase', ...
                    ['member_of_session cannot be evaluated on one document: what ' ...
                     'a document is stated to belong to is only known to a ' ...
                     'database''s session index. Search a database ' ...
                     '(did2.database.sqlitedb binds it), or bind it first with ' ...
                     'q.bindMembership(@(id, sids) <is id a member of any of sids>).']);
            end
            ids = did2.query.walkPath(doc, 'base.id');
            tf = false;
            if isempty(ids) || ~(ischar(ids{1}) || (isstring(ids{1}) && isscalar(ids{1}))) ...
                    || strlength(string(ids{1})) == 0
                return;
            end
            tf = logical(isMember(char(ids{1}), did2.query.sessionIdList(sessions)));
        end

        function tf = opHasMember(doc, fieldPath, target)
            values = did2.query.walkPath(doc, fieldPath);
            tf = false;
            for k = 1:numel(values)
                v = values{k};
                if isnumeric(target) && isnumeric(v)
                    if any(v(:) == target)
                        tf = true; return;
                    end
                elseif ischar(target) || (isstring(target) && isscalar(target))
                    t = char(target);
                    if ischar(v) && strcmp(v, t)
                        tf = true; return;
                    elseif isstring(v) && any(strcmp(string(v), string(t)))
                        tf = true; return;
                    elseif iscell(v)
                        for j = 1:numel(v)
                            if ischar(v{j}) && strcmp(v{j}, t)
                                tf = true; return;
                            end
                        end
                    end
                end
            end
        end

        function tf = opHasAnySubfieldContains(doc, fieldPath, subFieldName, needle)
            % field resolves to an array of structures; some element has
            % a sub-field `subFieldName` whose char value contains `needle`.
            subPath = sprintf('%s[*].%s', fieldPath, char(subFieldName));
            values = did2.query.walkPath(doc, subPath);
            tf = false;
            needle = char(needle);
            for k = 1:numel(values)
                v = values{k};
                if ischar(v) && ~isempty(strfind(v, needle)) %#ok<STREMP>
                    tf = true; return;
                elseif isstring(v) && contains(string(v), string(needle))
                    tf = true; return;
                end
            end
        end

        function tf = opHasAnySubfieldExact(doc, fieldPath, subFieldNames, targetValues)
            % Correlated existence check used by depends_on lowering: each
            % element of the array-of-structures at fieldPath must match
            % every (subFieldNames{i}, targetValues{i}) pair simultaneously.
            tf = false;
            if ~iscell(subFieldNames), subFieldNames = {subFieldNames}; end
            if ~iscell(targetValues), targetValues = {targetValues}; end
            if isempty(fieldPath)
                arr = [];
            else
                parts = did2.query.splitPath(fieldPath);
                arr = doc;
                ok = true;
                for k = 1:numel(parts)
                    if isstruct(arr) && isfield(arr, parts{k})
                        arr = arr.(parts{k});
                    else
                        ok = false; break;
                    end
                end
                if ~ok || isempty(arr)
                    return;
                end
            end
            for k = 1:numel(arr)
                if isstruct(arr)
                    e = arr(k);
                elseif iscell(arr)
                    e = arr{k};
                else
                    continue;
                end
                if ~isstruct(e)
                    continue;
                end
                allMatch = true;
                for j = 1:numel(subFieldNames)
                    sn = char(subFieldNames{j});
                    tv = char(targetValues{j});
                    if ~isfield(e, sn) || ~did2.query.charEq(e.(sn), tv)
                        allMatch = false; break;
                    end
                end
                if allMatch
                    tf = true; return;
                end
            end
        end

        function tf = opHasAnyElement(doc, fieldPath, sub)
            % Correlated "same element" check: some element of the array at
            % fieldPath satisfies the WHOLE sub-query, its paths read
            % relative to that element. See the class help for what counts
            % as an element; did2.database.compileQuery counts the same way.
            subSS = did2.query.subquerySearchstruct(sub);
            fieldPath = char(fieldPath);
            if endsWith(fieldPath, '[*]')
                fieldPath = fieldPath(1:end-3);
            end
            containers = did2.query.walkPath(doc, fieldPath);
            tf = false;
            for c = 1:numel(containers)
                elems = did2.query.elementsOf(containers{c});
                for k = 1:numel(elems)
                    if did2.query.evaluateAll(subSS, elems{k})
                        tf = true;
                        return;
                    end
                end
            end
        end

        function elems = elementsOf(v)
            % The elements hasanyelement searches in the value V.
            if isstruct(v) || isnumeric(v) || islogical(v)
                elems = num2cell(v(:)');
            elseif iscell(v)
                elems = reshape(v, 1, []);
            elseif ischar(v) || (isstring(v) && isscalar(v))
                elems = {v};
            elseif isstring(v)
                elems = cellstr(v(:)');
            else
                elems = {v};
            end
        end

        function tf = opScalar(op, doc, fieldPath, param1)
            values = did2.query.walkPath(doc, fieldPath);
            tf = false;
            for k = 1:numel(values)
                if did2.query.applyScalarOp(op, values{k}, param1)
                    tf = true; return;
                end
            end
        end

        function tf = applyScalarOp(op, value, target)
            switch op
                case 'exact_string'
                    tf = did2.query.charEq(value, target);
                case 'exact_string_anycase'
                    tf = did2.query.charEq(value, target, true);
                case 'contains_string'
                    if ischar(value) && (ischar(target) || isstring(target))
                        tf = ~isempty(strfind(value, char(target))); %#ok<STREMP>
                    elseif isstring(value) && (ischar(target) || isstring(target))
                        tf = contains(string(value), string(target));
                    else
                        tf = false;
                    end
                case 'wildcard'
                    % '*' any run of characters, '\*' a literal star; the
                    % whole value must match, ignoring case (as SQL LIKE)
                    tf = (ischar(value) || (isstring(value) && isscalar(value))) ...
                        && (ischar(target) || isstring(target)) ...
                        && ~isempty(regexp(char(value), ...
                            did2.query.wildcardToRegexp(target), 'once', 'ignorecase'));
                case 'regexp'
                    if (ischar(value) || isstring(value)) ...
                            && (ischar(target) || isstring(target))
                        m = regexp(char(value), char(target), 'once');
                        tf = ~isempty(m);
                    else
                        tf = false;
                    end
                case 'exact_number'
                    if isnumeric(value) && isnumeric(target)
                        tf = isequal(size(value), size(target)) ...
                            && all(value(:) == target(:));
                    else
                        tf = false;
                    end
                case 'lessthan'
                    tf = isnumeric(value) && isnumeric(target) ...
                        && isequal(size(value), size(target)) ...
                        && all(value(:) < target(:));
                case 'lessthaneq'
                    tf = isnumeric(value) && isnumeric(target) ...
                        && isequal(size(value), size(target)) ...
                        && all(value(:) <= target(:));
                case 'greaterthan'
                    tf = isnumeric(value) && isnumeric(target) ...
                        && isequal(size(value), size(target)) ...
                        && all(value(:) > target(:));
                case 'greaterthaneq'
                    tf = isnumeric(value) && isnumeric(target) ...
                        && isequal(size(value), size(target)) ...
                        && all(value(:) >= target(:));
                otherwise
                    tf = false;
            end
        end

        % ---- path resolution ----

        function values = walkPath(s, fieldPath)
            % walkPath - return a cell array of leaf values at fieldPath.
            %   Supports `[*]` on any segment to expand array-of-structure
            %   iteration with existential semantics. Empty if the path is
            %   unresolvable.
            if isempty(fieldPath)
                values = {s};
                return;
            end
            if strcmp(fieldPath, 'base.session_id') ...
                    && ~(isfield(s, 'base') && isstruct(s.base) ...
                         && isscalar(s.base) && isfield(s.base, 'session_id'))
                % THE ONE ALIAS. did-schema V_eta_relation_inheritance_plan.md
                % (2026-10-20) moved `base.session_id` onto a required
                % `session_id` depends_on edge; the edge's target, the
                % session entity, has the session id as its base.id. A
                % document without the field answers this path from the
                % edge, so a query written against the field (NDI's
                % `ndi.query('base.session_id', ...)`) finds both shapes.
                % did2.database.compileQuery answers it the same way in SQL.
                sid = did2.schema.cache.sessionIdOf(s);
                if isempty(sid)
                    values = {};
                else
                    values = {sid};
                end
                return;
            end
            if strcmp(fieldPath, 'base.id') && isstruct(s) && isscalar(s) ...
                    && ~isfield(s, 'base') && isfield(s, 'id') ...
                    && isfield(s, 'document_class')
                % THE SECOND ALIAS: a FLAT document (did-schema [flat document
                % layout is the target], Jess Haley, 2026-11-30) keeps its id
                % at `id` and has no `base` block, so `base.id` (NDI's
                % `ndi.query('base.id', ...)`) reads `id` there, as
                % did2.document/get and did2.document.idOf do. A nested
                % document has a `base` block and reads as before. A
                % hasanyelement element (no document_class) is not aliased.
                % did2.database.compileQuery answers it from documents.id on
                % a flat schema.
                values = {s.id};
                return;
            end
            if isstruct(s) && isscalar(s) && ~isfield(s, 'base') ...
                    && isfield(s, 'document_class') && any(char(fieldPath) == '.')
                % [class-prefixed reads through the switch window] (did-schema
                % docs/plans/did_v2_go_forward_class_audit.md, Jess Haley,
                % 2026-12-03; did-schema#414): on a FLAT document whose class
                % chain holds <class> and which has no top-level field named
                % <class>, '<class>.<field>' reads the top-level <field>, as
                % did2.document/get does (did2.document.classPrefixedRest).
                % REMOVED WITH THE SWITCH (step 10), with the base.id alias
                % above. A nested document (it has a `base` block) and a
                % hasanyelement element (no document_class) read as before.
                % did2.database.compileQuery ('Flat') compiles the same read.
                rest = did2.document.classPrefixedRest(s, fieldPath);
                if ~isempty(rest)
                    fieldPath = rest;
                end
            end
            parts = did2.query.splitPath(fieldPath);
            current = {s};
            for k = 1:numel(parts)
                segment = parts{k};
                isArr = endsWith(segment, '[*]');
                if isArr
                    segment = segment(1:end-3);
                end
                next = {};
                for c = 1:numel(current)
                    v = current{c};
                    if ~isstruct(v) || ~isscalar(v) || ~isfield(v, segment)
                        continue;
                    end
                    sub = v.(segment);
                    if isArr
                        if isstruct(sub)
                            for n = 1:numel(sub)
                                next{end+1} = sub(n); %#ok<AGROW>
                            end
                        elseif iscell(sub)
                            for n = 1:numel(sub)
                                next{end+1} = sub{n}; %#ok<AGROW>
                            end
                        end
                    else
                        next{end+1} = sub; %#ok<AGROW>
                    end
                end
                current = next;
                if isempty(current)
                    values = {};
                    return;
                end
            end
            values = current;
        end

        function tf = charEq(a, b, ignoreCase)
            % charEq - compare two char/string scalars for equality.
            if nargin < 3, ignoreCase = false; end
            if ischar(a) && isempty(a), a = ''; end
            if ischar(b) && isempty(b), b = ''; end
            if (ischar(a) || isstring(a)) && (ischar(b) || isstring(b))
                if ignoreCase
                    tf = strcmpi(char(a), char(b));
                else
                    tf = strcmp(char(a), char(b));
                end
            else
                tf = false;
            end
        end

        function mustBeKnownOp(op)
            allowed = {'or', 'isa', 'depends_on', ...
                'hasfield', 'hasmember', ...
                'hasanysubfield_contains_string', ...
                'hasanysubfield_exact_string', 'hasanyelement', ...
                'member_of_session', ...
                'exact_string', 'exact_string_anycase', 'contains_string', 'wildcard', ...
                'regexp', 'exact_number', ...
                'lessthan', 'lessthaneq', 'greaterthan', 'greaterthaneq'};
            negAllowed = cellfun(@(x) ['~', x], allowed, 'UniformOutput', false);
            negAllowed(strcmp(allowed, 'or')) = []; % no ~or
            opChar = char(op);
            if ~any(strcmp(opChar, allowed)) && ~any(strcmp(opChar, negAllowed))
                error('did2:query:badOperator', ...
                    'Unknown operator "%s".', opChar);
            end
        end
    end
end
