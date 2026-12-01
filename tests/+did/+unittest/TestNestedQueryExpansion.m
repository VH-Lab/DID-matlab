classdef TestNestedQueryExpansion < matlab.unittest.TestCase
    % did.query/to_searchstructure expands isa and depends_on at every depth
    %
    % to_searchstructure used to expand 'isa', '~isa', 'depends_on' and
    % '~depends_on' at the top level only. The operands of an 'or' reached
    % did.datastructures.fieldsearch as they were, which failed with
    % "Unknown search operation isa" (issue #571, found through NDI's
    % ndi.query.subjectSearch(), an 'or' of 'isa' searches). Its check for
    % an operand that is a query compared the class with 'did_query', a
    % name that never matches.
    %
    % Each search is run with fieldsearch on the expanded structure and on
    % the SQLite database (which reads the unexpanded did.query
    % searchstructure and matches 'isa' itself), and both must return the
    % documents listed. The top-level forms must expand exactly as before.

    properties (Constant)
        db_filename = 'test_db_nested_query_expansion.sqlite'
    end

    properties
        db
        docs  % struct: document label -> did.document
        ids   % struct: document label -> document id
    end

    methods (TestClassSetup)
        function setupClass(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);
            testCase.applyFixture(did.test.fixture.PathConstantFixture);

            % A: demoA; B: demoB, a subclass of demoA; C: demoC, which
            % depends on subject_id X; D: demoDouble
            testCase.docs.A = did.document('demoA', 'base.name', 'a1', 'demoA.value', 1);
            testCase.docs.B = did.document('demoB', 'base.name', 'b1', ...
                'demoA.value', 2, 'demoB.value', 102);
            props = did.document('demoC').document_properties;
            props.base.name = 'c1';
            props.depends_on = struct('name', {'subject_id'}, 'value', {'X'});
            testCase.docs.C = did.document(props);
            testCase.docs.D = did.document('demoDouble', 'base.name', 'd1');

            labels = fieldnames(testCase.docs);
            docList = cell(1, numel(labels));
            for i = 1:numel(labels)
                docList{i} = testCase.docs.(labels{i});
                testCase.ids.(labels{i}) = docList{i}.id();
            end
            testCase.db = did.implementations.sqlitedb(testCase.db_filename);
            testCase.db.add_branch('a');
            testCase.db.add_docs(docList, 'a', 'Validate', false);
        end
    end

    methods
        function found = fieldsearchLabels(testCase, searchstruct)
            % the labels of the documents fieldsearch matches, sorted
            labels = fieldnames(testCase.docs);
            found = cell(0, 1);
            for i = 1:numel(labels)
                if did.datastructures.fieldsearch( ...
                        testCase.docs.(labels{i}).document_properties, searchstruct)
                    found{end+1, 1} = labels{i}; %#ok<AGROW>
                end
            end
            found = sort(found);
        end

        function found = sqliteLabels(testCase, q)
            % the labels of the documents the SQLite database finds, sorted
            foundIds = testCase.db.search(q);
            labels = fieldnames(testCase.docs);
            found = cell(0, 1);
            for i = 1:numel(labels)
                if any(strcmp(testCase.ids.(labels{i}), foundIds))
                    found{end+1, 1} = labels{i}; %#ok<AGROW>
                end
            end
            found = sort(found);
        end

        function verifyFinds(testCase, q, expected)
            % fieldsearch of to_searchstructure, and the SQLite search,
            % both find exactly the documents EXPECTED
            expected = testCase.verifyFieldsearchFinds(q, expected);
            testCase.verifyEqual(testCase.sqliteLabels(q), expected, 'SQLite search');
        end

        function expected = verifyFieldsearchFinds(testCase, q, expected)
            % fieldsearch of to_searchstructure finds exactly the documents
            % EXPECTED. Used alone for the '~isa' and '~depends_on' cases:
            % how the SQL search negates a term is not what this tests.
            expected = sort(expected(:));
            if isempty(expected)
                expected = cell(0, 1);
            end
            testCase.verifyEqual(testCase.fieldsearchLabels(q.to_searchstructure()), ...
                expected, 'fieldsearch of to_searchstructure');
        end
    end

    methods (Static)
        function s = ss(field, operation, param1, param2)
            % one search structure; fields assigned one by one so that a
            % cell parameter is stored as a cell
            s = did.datastructures.emptystruct('field', 'operation', 'param1', 'param2');
            s(1).field = field;
            s(1).operation = operation;
            s(1).param1 = param1;
            s(1).param2 = param2;
        end

        function ops = operationsIn(searchstruct)
            % every operation in SEARCHSTRUCT, at every depth of 'or' / '~or'
            ops = {};
            pending = {searchstruct};
            while ~isempty(pending)
                s = pending{end};
                pending(end) = [];
                for k = 1:numel(s)
                    ops{end+1} = char(s(k).operation); %#ok<AGROW>
                    if any(strcmpi(ops{end}, {'or', '~or'}))
                        pending(end+1:end+2) = {s(k).param1, s(k).param2}; %#ok<AGROW>
                    end
                end
            end
        end
    end

    methods (Test)
        function testOrOfIsa(testCase)
            q = did.query('', 'isa', 'demoC') | did.query('', 'isa', 'demoDouble');
            testCase.verifyFinds(q, {'C', 'D'});
        end

        function testOrOfIsaMatchesSuperclass(testCase)
            q = did.query('', 'isa', 'demoA') | did.query('', 'isa', 'demoC');
            testCase.verifyFinds(q, {'A', 'B', 'C'});
        end

        function testOrOfIsaOfNoSuchClassFindsNone(testCase)
            % control: the same shape, with classes no document has
            q = did.query('', 'isa', 'demoNoSuchClass') | did.query('', 'isa', 'demoNoOtherClass');
            testCase.verifyFinds(q, {});
            q = did.query('', 'isa', 'demoNoSuchClass') | did.query('', 'isa', 'demoC');
            testCase.verifyFinds(q, {'C'});
        end

        function testIsaInAndInsideOr(testCase)
            % the shape of ndi.query.subjectSearch(): an 'or' of ANDs that
            % each start with an 'isa'
            q = (did.query('', 'isa', 'demoA') & did.query('base.name', 'exact_string', 'b1')) ...
                | (did.query('', 'isa', 'demoC') & did.query('base.name', 'exact_string', 'c1'));
            testCase.verifyFinds(q, {'B', 'C'});
        end

        function testNestedOrOfIsa(testCase)
            q = did.query('', 'isa', 'demoNoSuchClass') ...
                | (did.query('', 'isa', 'demoNoOtherClass') ...
                   | (did.query('', 'isa', 'demoDouble') | did.query('', 'isa', 'demoB')));
            testCase.verifyFinds(q, {'B', 'D'});
        end

        function testNegatedIsaInsideOr(testCase)
            q = did.query('', '~isa', 'demoA') | did.query('', 'isa', 'demoB');
            testCase.verifyFieldsearchFinds(q, {'B', 'C', 'D'});
        end

        function testDependsOnInsideOr(testCase)
            q = did.query('', 'depends_on', 'subject_id', 'X') | did.query('', 'isa', 'demoDouble');
            testCase.verifyFinds(q, {'C', 'D'});
            q = did.query('', '~depends_on', 'subject_id', 'X') | did.query('', 'isa', 'demoC');
            testCase.verifyFieldsearchFinds(q, {'A', 'B', 'C', 'D'});
            q = did.query('', '~depends_on', '*', 'X') | did.query('', 'isa', 'demoNoSuchClass');
            testCase.verifyFieldsearchFinds(q, {'A', 'B', 'D'});
        end

        function testNegatedOrOfIsa(testCase)
            % NOT (isa demoA OR isa demoC), built directly: did.query has no '~or'
            top = did.query('', 'isa', 'demoA') | did.query('', 'isa', 'demoC');
            ss = top.searchstructure;
            ss.operation = '~or';
            testCase.verifyFinds(did.query(ss), {'D'});
        end

        function testQueryOperandIsConverted(testCase)
            % an 'or' whose operands are did.query objects, built directly
            ss = struct('field', '', 'operation', 'or', ...
                'param1', did.query('', 'isa', 'demoC'), ...
                'param2', did.query('', 'isa', 'demoDouble'));
            expanded = did.query(ss).to_searchstructure();
            testCase.verifyEqual(testCase.fieldsearchLabels(expanded), {'C'; 'D'});
        end

        function testLongOrChainOfIsa(testCase)
            % q = q | ... in a loop nests one 'or' per term; well past the
            % recursion limit, it must still expand and be matched
            depth = 3 * get(0, 'RecursionLimit');
            q = did.query('', 'isa', 'demoNoSuchClass1');
            for i = 2:depth
                q = q | did.query('', 'isa', sprintf('demoNoSuchClass%d', i));
            end
            q = q | did.query('', 'isa', 'demoDouble');
            expanded = q.to_searchstructure();
            testCase.verifyEqual(testCase.fieldsearchLabels(expanded), {'D'});
        end

        function testExpansionLeavesNoIsaOrDependsOn(testCase)
            q = (did.query('', 'isa', 'demoA') & did.query('', '~depends_on', '*', 'X')) ...
                | (did.query('', '~isa', 'demoB') | did.query('', 'depends_on', 'subject_id', 'X'));
            ops = lower(testCase.operationsIn(q.to_searchstructure()));
            ops = strrep(ops, '~', '');
            testCase.verifyEmpty(intersect(ops, {'isa', 'depends_on'}));
            testCase.verifyNotEmpty(intersect(ops, {'hasanysubfield_contains_string'}));
            testCase.verifyNotEmpty(intersect(ops, {'hasanysubfield_exact_string'}));
        end

        function testExpandingTwiceChangesNothing(testCase)
            queries = { ...
                did.query('', 'isa', 'demoC') | did.query('', 'isa', 'demoDouble'), ...
                did.query('', '~isa', 'demoA') & did.query('', 'depends_on', '*', 'X'), ...
                (did.query('', 'isa', 'demoA') & did.query('base.name', 'exact_string', 'b1')) ...
                    | did.query('', '~depends_on', 'subject_id', 'X'), ...
                did.query('base.name', 'exact_string', 'a1')};
            for k = 1:numel(queries)
                once = queries{k}.to_searchstructure();
                twice = did.query(once).to_searchstructure();
                testCase.verifyEqual(twice, once, sprintf('query %d', k));
            end
        end

        function testQueryOfQueryCopiesSearchstructure(testCase)
            q = did.query('', 'isa', 'demoC') | did.query('base.name', 'exact_string', 'x');
            testCase.verifyEqual(did.query(q).searchstructure, q.searchstructure);
        end

        function testSearchstructureIsNotExpanded(testCase)
            % what did.database's SQL search reads is the query as built
            q = did.query('', 'isa', 'demoC') | did.query('', 'isa', 'demoDouble');
            q.to_searchstructure();
            testCase.verifyEqual(q.searchstructure.operation, 'or');
            testCase.verifyEqual(q.searchstructure.param1.operation, 'isa');
            testCase.verifyEqual(q.searchstructure.param2.operation, 'isa');
        end

        function testTopLevelFormsUnchanged(testCase)
            S = @did.unittest.TestNestedQueryExpansion.ss;

            % isa
            expected = S('', 'or', ...
                S('document_class.superclasses', 'hasanysubfield_contains_string', 'definition', 'demoA'), ...
                S('document_class.definition', 'contains_string', 'demoA', ''));
            testCase.verifyEqual(did.query('', 'isa', 'demoA').to_searchstructure(), expected);

            % ~isa
            expected = [ ...
                S('document_class.superclasses', '~hasanysubfield_contains_string', 'definition', 'demoA'); ...
                S('document_class.definition', '~contains_string', 'demoA', '')];
            testCase.verifyEqual(did.query('', '~isa', 'demoA').to_searchstructure(), expected);

            % depends_on with a name, and its negation
            keys = {'document_id', 'value', 'id'};
            alt = @(op, k) S('depends_on', op, {'name', keys{k}}, {'subject_id', 'X'});
            op = 'hasanysubfield_exact_string';
            expected = S('', 'or', alt(op, 1), S('', 'or', alt(op, 2), alt(op, 3)));
            testCase.verifyEqual(did.query('', 'depends_on', 'subject_id', 'X').to_searchstructure(), expected);
            op = '~hasanysubfield_exact_string';
            expected = [alt(op, 1); alt(op, 2); alt(op, 3)];
            testCase.verifyEqual(did.query('', '~depends_on', 'subject_id', 'X').to_searchstructure(), expected);

            % depends_on with the '*' wildcard
            altStar = @(k) S('depends_on', 'hasanysubfield_exact_string', keys(k), {'X'});
            expected = S('', 'or', altStar(1), S('', 'or', altStar(2), altStar(3)));
            testCase.verifyEqual(did.query('', 'depends_on', '*', 'X').to_searchstructure(), expected);

            % a plain term, an AND of plain terms, an OR of plain terms
            leafA = S('base.name', 'exact_string', 'a1', '');
            leafB = S('demoA.value', 'lessthan', 3, '');
            testCase.verifyEqual(did.query('base.name', 'exact_string', 'a1').to_searchstructure(), leafA);
            qA = did.query('base.name', 'exact_string', 'a1');
            qB = did.query('demoA.value', 'lessthan', 3);
            qAnd = qA & qB;
            testCase.verifyEqual(qAnd.to_searchstructure(), [leafA; leafB]);
            qOr = qA | qB;
            % did.query/or makes its field a 1x0 char (searchstruct's
            % (1,:) char), and the field is copied as it is
            testCase.verifyEqual(qOr.to_searchstructure(), S(char(zeros(1, 0)), 'or', leafA, leafB));

            % an AND of a plain term and an isa
            q = did.query('base.name', 'exact_string', 'a1') & did.query('', 'isa', 'demoA');
            expected = [leafA; did.query('', 'isa', 'demoA').to_searchstructure()];
            testCase.verifyEqual(q.to_searchstructure(), expected);
        end
    end
end
