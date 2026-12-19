function tests = testRelationTerms
%TESTRELATIONTERMS The REPORT-ONLY census did2.validate.relationTerms: how
%   many directed and undirected relations and clock alignments carry a `relation` term a
%   required binding would refuse (did-schema did_v2_go_forward_class_audit.md
%   [relation binding required], Jess Haley, 2026-12-11). Membership follows
%   did2.schema.cache's checkBinding: node, then curieKey, then name; a
%   blank or absent term is missing. Built from constructed bodies against a
%   stub registry, so it runs on any schema checkout.
%
%   Run with:
%       results = runtests('did2.unittest.testRelationTerms');
tests = functiontests(localfunctions);
end

function testBucketsSumToTheDenominator(testCase)
docs = { ...
    directed('d1', struct('node', 'schema:isPartOf', 'name', 'isPartOf')), ...      % by node
    directed('d2', struct('node', 'SCHEMA:isPartOf', 'name', 'other')), ...         % by curieKey
    directed('d3', struct('node', '', 'name', 'wasDerivedFrom')), ...               % by name
    directed('d4', struct('node', 'EMPTY:0000001', 'name', 'made up')), ...         % outside
    directed('d5', struct('node', 'EMPTY:0000001', 'name', 'made up')), ...         % outside
    directed('d6', struct('node', 'owl:sameAs', 'name', 'sameAs')), ...             % undirected-only term
    directed('d7', struct('node', '', 'name', '')), ...                             % missing (blank)
    directed('d8', []), ...                                                          % missing (JSON [])
    undirected('u1', struct('node', 'owl:sameAs', 'name', 'sameAs')), ...           % conforming
    undirected('u2', struct('node', 'schema:isPartOf', 'name', 'isPartOf')), ...    % directed-only term
    flatDirected('f1', struct('node', 'prov:wasDerivedFrom', 'name', 'x')), ...     % flat, by node
    flatDirected('f2', struct('node', 'BFO:0000050', 'name', 'part of')), ...       % flat, outside
    nonRelation('e1')};
rep = did2.validate.relationTerms(docs, 'SchemaCache', stubCache());
verifyEqual(testCase, rep.docs_inspected, 13);
verifyEqual(testCase, rep.docs_unreadable, 0);
verifyEqual(testCase, rep.relations_inspected, 12);
verifyEqual(testCase, [rep.relations_conforming, rep.relations_outside_set, ...
    rep.relations_missing, rep.relations_value_unreadable, ...
    rep.relations_not_measured], [5 5 2 0 0]);
verifyEqual(testCase, rep.relations_conforming + rep.relations_outside_set ...
    + rep.relations_missing + rep.relations_value_unreadable ...
    + rep.relations_not_measured, rep.relations_inspected);
verifyEqual(testCase, [rep.set_size_directed, rep.set_size_undirected], [2 1]);
verifyFalse(testCase, rep.registry_unavailable);

% most first; the class is part of the key
top = rep.outside_by_term(1);
verifyEqual(testCase, top.relation_node, 'EMPTY:0000001');
verifyEqual(testCase, top.class, 'directed_relation');
verifyEqual(testCase, top.count, 2);
verifyEqual(testCase, sort(top.example_ids), {'d4', 'd5'});
verifyEqual(testCase, numel(rep.outside_by_term), 4);
nodes = arrayfun(@(r) [r.class ' ' r.relation_node], rep.outside_by_term, ...
    'UniformOutput', false);
verifyTrue(testCase, any(strcmp(nodes, 'directed_relation owl:sameAs')));
verifyTrue(testCase, any(strcmp(nodes, 'undirected_relation schema:isPartOf')));
verifyTrue(testCase, any(strcmp(nodes, 'directed_relation BFO:0000050')));
verifyEqual(testCase, sort(rep.missing_example_ids), {'d7', 'd8'});
end

function testANodeOutsideTheSetWithAMemberNameConforms(testCase)
% checkBinding falls back to the name when the node is not a member; the
% census must not count as refused what the validator would accept.
rep = did2.validate.relationTerms( ...
    {directed('n1', struct('node', 'EMPTY:0000002', 'name', 'isPartOf'))}, ...
    'SchemaCache', stubCache());
verifyEqual(testCase, rep.relations_conforming, 1);
verifyEqual(testCase, rep.relations_outside_set, 0);
end

function testAnAbsentFieldIsMissingAndAnOddShapeIsUnreadable(testCase)
noField = directed('a1', []);
noField.directed_relation = rmfield(noField.directed_relation, 'relation');
odd = directed('a2', struct('foo', 1));
rep = did2.validate.relationTerms({noField, odd}, 'SchemaCache', stubCache());
verifyEqual(testCase, rep.relations_inspected, 2);
verifyEqual(testCase, rep.relations_missing, 1);
verifyEqual(testCase, rep.relations_value_unreadable, 1);
verifyEqual(testCase, rep.relations_outside_set, 0);
end

function testWithNoRegistryEveryRelationIsNotMeasured(testCase)
% NOT MEASURED is a third state: never conforming, never outside.
rep = did2.validate.relationTerms( ...
    {directed('r1', struct('node', 'EMPTY:0000001', 'name', 'made up'))}, ...
    'SchemaCache', struct('bindingRegistry', struct()));
verifyTrue(testCase, rep.registry_unavailable);
verifyEqual(testCase, rep.relations_inspected, 1);
verifyEqual(testCase, rep.relations_not_measured, 1);
verifyEqual(testCase, [rep.relations_conforming, rep.relations_outside_set, ...
    rep.relations_missing], [0 0 0]);
end

function testClockAlignmentsAreCountedAgainstTheirOwnSet(testCase)
% a clock_alignment is checked against the clock_alignment rows only: a
% directed term on it is outside, and its own row's term is not accepted on a
% directed relation
docs = { ...
    clockAlignment('c1', struct('node', 'BFO:0000050', 'name', 'part of')), ...   % conforming
    clockAlignment('c2', struct('node', 'schema:isPartOf', 'name', 'isPartOf')), ... % directed-only term
    clockAlignment('c3', struct('node', '', 'name', '')), ...                       % missing
    directed('d1', struct('node', 'BFO:0000050', 'name', 'part of'))};              % clock-only term
rep = did2.validate.relationTerms(docs, 'SchemaCache', stubCache());
verifyEqual(testCase, rep.relations_inspected, 4);
verifyEqual(testCase, rep.inspected_by_class.clock_alignment, 3);
verifyEqual(testCase, rep.inspected_by_class.directed_relation, 1);
verifyEqual(testCase, rep.inspected_by_class.undirected_relation, 0);
verifyEqual(testCase, rep.set_size_clock_alignment, 1);
verifyEqual(testCase, [rep.relations_conforming, rep.relations_outside_set, ...
    rep.relations_missing], [1 2 1]);
cls = arrayfun(@(r) [r.class ' ' r.relation_node], rep.outside_by_term, ...
    'UniformOutput', false);
verifyTrue(testCase, any(strcmp(cls, 'clock_alignment schema:isPartOf')));
verifyTrue(testCase, any(strcmp(cls, 'directed_relation BFO:0000050')));
verifyEqual(testCase, rep.missing_example_ids, {'c3'});
end

function testNoRelationsIsAZeroDenominatorNotAPass(testCase)
rep = did2.validate.relationTerms({nonRelation('e1')}, 'SchemaCache', stubCache());
verifyEqual(testCase, rep.docs_inspected, 1);
verifyEqual(testCase, rep.relations_inspected, 0);
end

% ---- fixtures -------------------------------------------------------------

function c = stubCache()
% rows shaped as did-schema binding_registry_meta.json relation_bindings; a
% clock_alignment row joins the clock_alignment set only
rb = { ...
    struct('relation', struct('node', 'schema:isPartOf', 'name', 'isPartOf'), ...
        'class', 'directed_relation', 'passes', 'context'), ...
    struct('relation', struct('node', 'prov:wasDerivedFrom', 'name', 'wasDerivedFrom'), ...
        'class', 'directed_relation', 'passes', 'nothing'), ...
    struct('relation', struct('node', 'owl:sameAs', 'name', 'sameAs'), ...
        'class', 'undirected_relation', 'passes', 'nothing'), ...
    struct('relation', struct('node', 'BFO:0000050', 'name', 'part of'), ...
        'class', 'clock_alignment', 'passes', 'nothing')};
c = struct('bindingRegistry', struct('relation_bindings', {rb}));
end

function b = directed(id, term)
b = struct();
b.document_class = struct('class_name', 'directed_relation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'relation', 'base'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
b.depends_on = struct('name', {'session_id', 'child_id', 'parent_id'}, ...
    'value', {'s', 'c', 'p'});
b.base = struct('id', id, 'session_id', 's');
b.directed_relation = struct('relation', term, 'order', -1);
end

function b = undirected(id, term)
b = struct();
b.document_class = struct('class_name', 'undirected_relation', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'relation', 'base'}, ...
                           'class_version', {'1.0.0', '1.0.0'}));
b.depends_on = struct('name', {'session_id', 'relatum_id', 'relatum_id'}, ...
    'value', {'s', 'x', 'y'});
b.base = struct('id', id, 'session_id', 's');
b.undirected_relation = struct('relation', term);
end

function f = flatDirected(id, term)
% the flat shape: id and the class block's fields at the top, no base
f = struct('id', id, 'document_class', struct('class_name', 'directed_relation', ...
    'class_version', '1.0.0', 'superclasses', struct('class_name', {'relation', 'document'}, ...
    'class_version', {'1.0.0', '1.0.0'})), ...
    'depends_on', struct('name', {'child_id', 'parent_id'}, 'value', {'c', 'p'}), ...
    'relation', term, 'order', -1);
end

function f = clockAlignment(id, term)
% the flat shape of a clock_alignment (supers relation and polynomial)
f = struct('id', id, 'document_class', struct('class_name', 'clock_alignment', ...
    'class_version', '1.0.0', 'superclasses', struct('class_name', ...
    {'relation', 'polynomial', 'document'}, 'class_version', {'1.0.0', '1.0.0', '1.0.0'})), ...
    'depends_on', struct('name', {'input_id', 'output_id', 'device_alignment_id'}, ...
    'value', {'a', 'b', 'r'}), ...
    'relation', term, 'value', struct('degree', 1));
end

function b = nonRelation(id)
b = struct();
b.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'base', 'class_version', '1.0.0'));
b.depends_on = struct('name', {}, 'value', {});
b.base = struct('id', id, 'session_id', 's');
b.entity = struct('type', struct('node', 'NCIT:C67447', 'name', 'Session'));
end
