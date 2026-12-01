classdef query
    % did.query: search a did.database for did.documents
    %
    % did.query objects define searches for did.documents; they are passed to the did.database/search function
    %
    % did.query Properties:
    %   searchstructure - a structure with fields 'field','operation','param1','param2' that describe the search
    %
    % did.query Methods:
    %   query - The creator, and includes documentation for specifying the search
    %   and - Combine two queries into a single query; search for A AND B
    %   or - Create a query that searches for A OR B
    %   to_searchstructure - Convert a did.query into a structure that can be passed to did.datastructures.fieldsearch
    %   searchstruct - make a search structure from field, operation, param1, param2 inputs
    %   searchcellarray2searchstructure - convert a search cell array to a search structure
    %
    % Examples:
    %   q = did.query('base.id','exact_string','12345678','') %last '' is optional
    %   q = did.query('base.name','exact_string','myname','') %last '' is optional
    %   q = did.query('base.name','regexp','(.*)') % match any base.name
    %   q = did.query('base.id','regexp','(.*)') % match any base.id
    %   q = did.query('','isa','base') % match any document that is member of class 'base'
    %
    % See also: did.query/query, did.datastructures.fieldsearch

    properties (SetAccess=protected,GetAccess=public)
        searchstructure % search structure
    end

    methods
        function did_query_obj = query(field,op,param1,param2)
            % QUERY - create a DID query object for searching a DID database
            %
            % Creates an DID.QUERY object, which has a single property
            % SEARCH that is a structure array of search structures
            % appropriate for use with FIELDSEARCH.
            %
            % That is, SEARCH has the fields:
            % Field:                   | Description
            % ---------------------------------------------------------------------------
            % field                      | A character string of the field of A to examine
            % operation                  | The operation to perform. This operation determines
            %                            |   values of fields 'param1' and 'param2'.
            %     |----------------------|
            %     |   'regexp'             - are there any regular expression matches between
            %     |                          the field value and 'param1'?
            %     |   'exact_string'       - is the field value an exact string match for 'param1'?
            %     |   'exact_string_anyase'- is the field value an exact string match for 'param1' (ignoring case)?
            %     |   'contains_string'    - is the field value a char array that contains 'param1'?
            %     |   'exact_number'       - is the field value exactly 'param1' (same size and values)?
            %     |   'lessthan'           - is the field value less than 'param1' (and comparable size)
            %     |   'lessthaneq'         - is the field value less than or equal to 'param1' (and comparable size)
            %     |   'greaterthan'        - is the field value greater than 'param1' (and comparable size)
            %     |   'greaterthaneq'      - is the field value greater than or equal to 'param1' (and comparable size)
            %     |***'hasfield'           - is the field present? (no role for 'param1' or 'param2')
            %     |***'hasanysubfield_contains_string' - Is the field value an array of structs or cell array of structs
            %     |                        such that any has a field named 'param1' with a string that contains the string
            %     |                        in 'param2'?
            %     |   'or'                 - are any of the searchstruct elements specified in 'param1' true?
            %     |***'isa'                - is 'param1' either a superclass or the document class itself of the DID_DOCUMENT?
            %     |***'depends_on'         - does the document depend on an item with name 'param1' and value 'param2'?
            %     |                          'param1' '*' means any name; it is the only wildcard. Both are
            %     |                          matched exactly and case-sensitively, by every database.
            %     |
            %     |***to be implemented
            %     |----------------------|
            % param1                     | Search parameter 1. Meaning depends on 'operation' (see above).
            % param2                     | Search parameter 2. Meaning depends on 'operation' (see above).
            % ---------------------------------------------------------------------------
            % See FIELDSEARCH for full documentation of the search structure.
            %
            % There are a few creator options:
            %
            % DID_QUERY_OBJ = QUERY(SEARCHSTRUCT)
            %
            % Accepts a SEARCHSTRUCT with the fields above
            %
            % DID_QUERY_OBJ = QUERY(SEARCHCELLARRAY)
            %
            % Accepts a cell array with SEARCHCELLARRAY = {'property1',value1,'property2',value2, ...}
            % This query is converted into a SEARCHSTRUCT with the 'regexp' operator.
            %
            % DID_QUERY_OBJ = QUERY(FIELD, OPERATION, PARAM1, PARAM2)
            %
            %  creates a SEARCHSTRUCT with the fields of the appropriate names.
            %  FIELD, OPERATION are mandatory.
            %  PARAM1, PARAM2 are optional; default value = ''
            %
            % Examples:
            %   q = did.query('base.id','exact_string','12345678','')
            %   q = did.query('base.name','exact_string','myname')
            %   q = did.query('base.name','regexp','(.*)') % match any base.name
            %   q = did.query('base.id','regexp','(.*)') % match any base.id
            %   q = did.query('','isa','base') % match any document that is member of class 'base'

            arguments
                field % Type checking depends on nargin, handled below
                % Operation is required if nargin >= 2, must be member of valid list
                op (1,:) {mustBeMember(op, {'regexp', 'exact_string', 'contains_string', ...
                                           'exact_number', 'lessthan', 'lessthaneq', ...
                                           'greaterthan', 'greaterthaneq', 'hasfield', ...
                                           'hasanysubfield_contains_string', 'isa', 'depends_on', ...
                                           'hasmember','exact_string_anycase', ...
                                           'or', ... % Keep 'or' (cannot be negated)
                                           '~regexp', '~exact_string', '~contains_string', ...
                                           '~exact_number', '~lessthan', '~lessthaneq', ...
                                           '~greaterthan', '~greaterthaneq', '~hasfield', ...
                                           '~hasmember','~extact_string_anycase', ...
                                           '~hasanysubfield_contains_string', '~isa', '~depends_on', 'wildcard', '~wildcard'})} = 'regexp'
                param1 = '' % Optional
                param2 = '' % Optional
            end

            if nargin == 0 % not an error => empty query
                query_struct = did.datastructures.emptystruct('field','operation','param1','param2');
            elseif nargin == 1
                if isstruct(field)
                    % Validate fieldnames against the expected set.
                    % fieldnames() returns a 4x1 cell, so build the
                    % literal as a column too — did.datastructures.eqlen
                    % checks shape strictly, and a 1x4 vs 4x1 mismatch
                    % otherwise rejects every well-formed struct input.
                    if ~did.datastructures.eqlen(sort(fieldnames(field)), ...
                            sort({'field';'operation';'param1';'param2'}))
                        error('Field names of search structure do not match expected fields.');
                    end
                    query_struct = field;
                elseif iscell(field)
                    query_struct = did.query.searchcellarray2searchstructure(field);
                elseif isa(field,'did.query') % just copy search structure
                    query_struct = field.searchstructure;
                elseif isempty(field)
                    query_struct = did.datastructures.emptystruct('field','operation','param1','param2');
                else
                    error('No operation specified for did.query.');
                end
            else
                query_struct = struct('field',field,'operation',op,'param1',param1,'param2',param2);
            end
            did_query_obj.searchstructure = query_struct;
        end  %query()

        function C = and(A,B)
            % AND - add DID.QUERY objects
            %
            % C = AND(A,B) or C = A & B
            %
            % Produces a new DID.QUERY object C that is true if both DID.QUERY A and DID.QUERY B are true.
            %
            % Combines the searches from A and B into a search C. The searchstructure field of
            % C will be a concatenated version of those from A and B. The query C will only pass if
            % all of the characteristics of A and B are satisfied.
            arguments
                A (1,1) did.query % Validate the object itself
                B (1,1) did.query % Validate the second argument
            end

            C = A;
            C.searchstructure = [C.searchstructure(:); B.searchstructure(:)];
        end % and()

        function C = or(A,B)
            % OR - search for _this_ DID.QUERY object or _that_ DID.QUERY object
            %
            % C = OR(A,B) or C = A | B
            %
            % Produces a new DID.QUERY object C that is true if either DID.QUERY A or DID.QUERY B is true.
            arguments
                A (1,1) did.query
                B (1,1) did.query
            end

            C = did.query('');
            C.searchstructure = did.query.searchstruct('','or',A.searchstructure(:),B.searchstructure(:));
        end % or()

        function searchstructure = to_searchstructure(did_query_obj)
            % TO_SEARCHSTRUCTURE - convert an DID.QUERY object to a set of search structures
            %
            % SEARCHSTRUCTURE = TO_SEARCHSTRUCTURE(DID.QUERY_OBJ)
            %
            % Converts an DID.QUERY object to a set of search structures without any
            % DID.QUERY dependencies (see FIELDSEARCH).
            %
            % 'isa', '~isa', 'depends_on' and '~depends_on' are replaced by the
            % search structures FIELDSEARCH evaluates, at every depth: in the
            % structure array (AND) and inside the operands of every 'or' and
            % '~or', however deeply nested (issue #571). A chain of ORs built
            % in a loop (q = q | ...) is walked with a stack, not by recursion,
            % so a long chain does not reach the recursion limit. An operand
            % that is itself a DID.QUERY is converted too. The result holds
            % none of those four operations, so converting it again changes
            % nothing.
            %
            % did.database's SQL search reads DID.QUERY/SEARCHSTRUCTURE, not
            % this: it matches 'isa' and 'depends_on' itself.
            %
            % See also: FIELDSEARCH
            arguments
                did_query_obj (:,:) did.query % Allow scalar or array of query objects
            end

            searchstructure = did.datastructures.emptystruct('field','operation','param1','param2');
            for i=1:numel(did_query_obj)
                searchstructure = cat(1, searchstructure, ...
                    expandSearchstructure(did_query_obj(i).searchstructure));
            end
        end % to_searchstructure();
    end % methods

    methods (Static)
        function searchstruct = searchcellarray2searchstructure(searchcellarray)
            %SEARCHCELLARRAY2SEARCHSTRUCTURE - convert a search cell array to a search structure
            %
            % SEARCHSTRUCT = SEARCHCELLARRAY2SEARCHSTRUCTURE(SEACHCELLARRAY)
            %
            % Converts a cell array with SEARCHCELLARRAY = {'property1',value1,'property2',value2, ...}
            % into a SEARCHSTRUCT with the 'regexp' operator in the case of a character 'value' or the 'exact_number'
            % operator in the case of a non-character value.
            %
            % See also: FIELDSEARCH, DID.QUERY/DID.QUERY
            arguments
                searchcellarray (1,:) cell
            end

            if ~iscell(searchcellarray) || mod(numel(searchcellarray),2) ~= 0
                error('Input must be a cell array in the form {''property1'',value1,...}');
            end

            searchstruct = did.datastructures.emptystruct('field','operation','param1','param2');

            for i=1:2:numel(searchcellarray)
                if ischar(searchcellarray{i+1})
                    newstructure = struct('field',searchcellarray{i}, 'operation','regexp',...
                        'param1',searchcellarray{i+1},'param2',[]);
                else
                    newstructure = struct('field',searchcellarray{i}, 'operation','exact_number',...
                        'param1',searchcellarray{i+1},'param2',[]);
                end
                searchstruct(end+1) = newstructure;
            end
        end

        function searchstruct_out = searchstruct(field, operation, param1, param2)
            % SEARCHSTRUCT - make a search structure from field, operation, param1, param2 inputs
            %
            % SEARCHSTRUCT_OUT = SEARCHSTRUCT(FIELD, OPERATION, PARAM1, PARAM2)
            %
            % Creates search structure with the given fields FIELD, OPERATION, PARAM1, PARAM2.
            %
            % See also: FIELDSEARCH, DID.QUERY/DID.QUERY
            arguments
                field (1,:) char 
                % Operation must be one of the valid strings (includes internal ops & negations)
                operation (1,:) {mustBeMember(operation, ...
                                          {'regexp', 'exact_string', 'contains_string', ...
                                           'exact_number', 'lessthan', 'lessthaneq', ...
                                           'greaterthan', 'greaterthaneq', 'hasfield', ...
                                           'hasanysubfield_contains_string', 'isa', 'depends_on', ...
                                           'hasmember',...
                                           'or', ...
                                           '~regexp', '~exact_string', '~contains_string', ...
                                           '~exact_number', '~lessthan', '~lessthaneq', ...
                                           '~greaterthan', '~greaterthaneq', '~hasfield', ...
                                           '~hasanysubfield_contains_string', '~isa', '~depends_on', 'wildcard', '~wildcard', ...
                                           '~hasmember',...
                                           'hasanysubfield_exact_string', ... % Internal op from depends_on
                                           '~hasanysubfield_exact_string' ... % Internal op from ~depends_on
                                           })} % '~contains_string' is covered by the general negation
                param1 % Can be anything
                param2 % Can be anything
            end
            searchstruct_out = struct('field',field,'operation',operation,'param1',param1,'param2',param2);
        end
    end % methods (Static)
end

function ss = dependsOnSearchstructure(name, value, negate)
    % DEPENDSONSEARCHSTRUCTURE - the fieldsearch structure(s) for depends_on(NAME, VALUE)
    %
    % SS = DEPENDSONSEARCHSTRUCTURE(NAME, VALUE, NEGATE)
    %
    % A depends_on entry names its target under `document_id` (v2), `value`
    % (v1) or `id` (older v1); did.document keeps whichever key a document
    % was read with (DID-matlab #204); see
    % did.document.i_readDependencyTarget, which doc2sql uses for the SQL
    % search. The test is therefore whether ANY entry has name NAME (any
    % name if NAME is '*') and VALUE under one of those keys.
    %
    % NEGATE false: one 'or' structure over the three keys.
    % NEGATE true: by De Morgan, a struct array of the three negated tests,
    % which fieldsearch ANDs.
    arguments
        name
        value
        negate (1,1) logical
    end
    keys = {'document_id', 'value', 'id'};
    op = 'hasanysubfield_exact_string';
    if negate
        op = ['~' op];
    end
    alts = did.datastructures.emptystruct('field','operation','param1','param2');
    for k = 1:numel(keys)
        alt = did.datastructures.emptystruct('field','operation','param1','param2');
        alt(1).field = 'depends_on';
        alt(1).operation = op;
        if strcmp(name,'*') % ignore the name
            alt(1).param1 = keys(k);
            alt(1).param2 = {value};
        else
            alt(1).param1 = {'name', keys{k}};
            alt(1).param2 = {name, value};
        end
        alts = cat(1, alts, alt);
    end
    if negate
        ss = alts;
    else
        ss = did.datastructures.emptystruct('field','operation','param1','param2');
        ss(1).field = '';
        ss(1).operation = 'or';
        ss(1).param1 = alts(1);
        ss(1).param2 = did.datastructures.emptystruct('field','operation','param1','param2');
        ss(1).param2(1).field = '';
        ss(1).param2(1).operation = 'or';
        ss(1).param2(1).param1 = alts(2);
        ss(1).param2(1).param2 = alts(3);
    end
end

function out = expandSearchstructure(ss)
    % EXPANDSEARCHSTRUCTURE - expand isa and depends_on at every depth of a search structure
    %
    % OUT = EXPANDSEARCHSTRUCTURE(SS)
    %
    % SS is a search structure array (its elements are ANDed). Each element
    % that is not an 'or' or '~or' is expanded by expandTerm. An 'or' or
    % '~or' keeps its field and operation, and its param1 and param2 are
    % expanded in the same way, so the shape of the query is kept. Nesting
    % is walked with an explicit stack of frames rather than by recursion:
    % q = q | ... in a loop nests one 'or' per term (see
    % did.datastructures.orOperands).
    %
    % A frame is one structure array being expanded: IN, the array; NEXT,
    % the index of its next element; OUT, the expanded elements so far;
    % and, while an 'or' element waits for an operand, NODE (the 'or' being
    % rebuilt) and SLOT (the parameter being expanded, 'param1' or 'param2').
    frames = {expansionFrame(ss)};
    while true
        frame = frames{end};
        if frame.next > numel(frame.in)
            % this array is done: hand it to the 'or' that is waiting for it
            frames(end) = [];
            if isempty(frames)
                out = frame.out;
                return
            end
            parent = frames{end};
            parent.node(1).(parent.slot) = frame.out;
            [parent, child] = advanceCombinator(parent);
            frames{end} = parent;
        else
            element = frame.in(frame.next);
            if isCombinator(element)
                node = did.datastructures.emptystruct('field','operation','param1','param2');
                node(1).field = element.field;
                node(1).operation = element.operation;
                node(1).param1 = element.param1;
                node(1).param2 = element.param2;
                frame.node = node;
                frame.slot = '';
                [frame, child] = advanceCombinator(frame);
            else
                frame.out = cat(1, frame.out, expandTerm(element));
                frame.next = frame.next + 1;
                child = [];
            end
            frames{end} = frame;
        end
        if isstruct(child)
            frames{end+1} = child; %#ok<AGROW>
        end
    end
end

function frame = expansionFrame(ss)
    % EXPANSIONFRAME - a new frame of expandSearchstructure for the structure array SS
    frame = struct('in', {ss}, 'next', 1, ...
        'out', {did.datastructures.emptystruct('field','operation','param1','param2')}, ...
        'node', {[]}, 'slot', '');
end

function tf = isCombinator(element)
    % ISCOMBINATOR - is ELEMENT an 'or' or a '~or', whose operands are search structures?
    %
    % The operation is compared as did.datastructures.fieldsearch reads it.
    op = element.operation;
    tf = (ischar(op) || isstring(op)) && (strcmpi(op, 'or') || strcmpi(op, '~or'));
end

function [frame, child] = advanceCombinator(frame)
    % ADVANCECOMBINATOR - move to the next operand of the 'or' that FRAME is rebuilding
    %
    % [FRAME, CHILD] = ADVANCECOMBINATOR(FRAME)
    %
    % Looks at the parameters of FRAME.node after FRAME.slot. A DID.QUERY
    % is converted with to_searchstructure; a search structure is returned
    % as CHILD, a new frame to expand, with FRAME.slot set to its
    % parameter; anything else is kept as it is. Once both parameters are
    % done, the rebuilt 'or' is appended to FRAME.out and CHILD is empty.
    child = [];
    slots = {'param1', 'param2'};
    first = find(strcmp(frame.slot, slots)) + 1;
    if isempty(first)
        first = 1;
    end
    for s = first:numel(slots)
        value = frame.node.(slots{s});
        if isa(value, 'did.query')
            frame.node(1).(slots{s}) = value.to_searchstructure();
        elseif isstruct(value) && all(isfield(value, {'field','operation','param1','param2'}))
            frame.slot = slots{s};
            child = expansionFrame(value);
            return
        end
    end
    frame.out = cat(1, frame.out, frame.node);
    frame.next = frame.next + 1;
    frame.node = [];
    frame.slot = '';
end

function ss_here = expandTerm(term)
    % EXPANDTERM - the search structure(s) of one search term that is not an 'or'
    %
    % SS_HERE = EXPANDTERM(TERM)
    %
    % 'isa', '~isa', 'depends_on' and '~depends_on' become the structures
    % fieldsearch evaluates; any other term is copied, with a DID.QUERY in
    % param1 or param2 converted by to_searchstructure.
    ss_here = did.datastructures.emptystruct('field','operation','param1','param2');
    ss_here(1).field = term.field;
    if strcmpi('isa',term.operation) % replace with search structures
        findinsubfield = struct('field','document_class.superclasses',...
            'operation','hasanysubfield_contains_string',...
            'param1','definition');
        findinsubfield.param2 = term.param1;
        findinmainfield = struct('field','document_class.definition', ...
            'operation','contains_string');
        findinmainfield.param1 = term.param1;
        findinmainfield.param2 = '';
        ss_here(1).field = '';
        ss_here(1).operation = 'or';
        ss_here(1).param1 = findinsubfield;
        ss_here(1).param2 = findinmainfield;
    elseif strcmpi('~isa',term.operation) % replace with search structures
        % use one of DeMorgan's law: not(A or B) = not(A) AND not(B)
        findinsubfield = struct('field','document_class.superclasses',...
            'operation','~hasanysubfield_contains_string',...
            'param1','definition');
        findinsubfield.param2 = term.param1;
        findinmainfield = struct('field','document_class.definition', ...
            'operation','~contains_string');
        findinmainfield.param1 = term.param1;
        findinmainfield.param2 = '';
        ss_here = cat(1, findinsubfield, findinmainfield);
    elseif strcmpi('depends_on',term.operation)
        ss_here = dependsOnSearchstructure(term.param1, term.param2, false);
    elseif strcmpi('~depends_on',term.operation)
        ss_here = dependsOnSearchstructure(term.param1, term.param2, true);
    else % regular case
        ss_here(1).operation = term.operation;
        if isa(term.param1,'did.query')
            ss_here(1).param1 = term.param1.to_searchstructure();
        else
            ss_here(1).param1 = term.param1;
        end
        if isa(term.param2,'did.query')
            ss_here(1).param2 = term.param2.to_searchstructure();
        else
            ss_here(1).param2 = term.param2;
        end
    end
end
