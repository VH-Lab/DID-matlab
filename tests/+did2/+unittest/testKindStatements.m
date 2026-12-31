function tests = testKindStatements
%TESTKINDSTATEMENTS did2.validate.kindStatements, the REPORT-ONLY census of
%   entities of a kind-defined type with no kind statement ([kind-defining
%   statements], Jess Haley, 2026-12-27, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md: "the writer and the corpus
%   checks warn, never refuse, on an entity of such a type with no kind
%   statement"; VH-Lab/DID-matlab#747). Built from constructed flat bodies
%   against stub registries in both spellings (`kind_defining` + `kind_of`,
%   Waltham-Data-Science/did-schema#710; `subject_defining` before it), so
%   it runs on any schema checkout. The last test reads the shared cache's
%   registry, whichever spelling it holds.
tests = functiontests(localfunctions);
end

function testDenominatorFirstAndMissingByIdNewSpelling(testCase)
docs = {ent('m1', 'COB:0000022', 'organism'), ent('m2', 'COB:0000022', 'organism'), ...
        ent('d1', 'COB:0001300', 'device'), ent('s1', 'NCIT:C67447', 'Session'), ...
        kindAssertion('a1', 'm1', 'NCIT:C45293', 'Species'), ...
        kindAssertion('a2', 'm2', 'NCIT:C81328', 'Body Weight'), ...
        kindAssertion('a3', 'd1', 'NCIT:C178920', 'Equipment Type')};
rep = did2.validate.kindStatements(docs, 'SchemaCache', newCache());
verifyEqual(testCase, rep.docs_inspected, 7);
verifyEqual(testCase, rep.entities_inspected, 4);
verifyEqual(testCase, rep.assertions_inspected, 3);
verifyEqual(testCase, rep.registry_rows, 7);
verifyEqual(testCase, rep.kind_rows, 5);
verifyEqual(testCase, rep.flag, 'kind_defining');
verifyEqual(testCase, rep.kind_defined, 3, 'the session is not a kind-defined type');
verifyEqual(testCase, rep.missing_total, 1);
o = byType(rep, 'organism');
verifyEqual(testCase, [o.inspected o.missing], [2 1]);
verifyEqual(testCase, o.missing_ids, {'m2'}, 'a Body Weight assertion is not a kind statement');
d = byType(rep, 'device');
verifyEqual(testCase, [d.inspected d.missing], [1 0]);
verifyEmpty(testCase, rep.skipped);
verifyFalse(testCase, rep.registry_unavailable);
end

function testTheOldSpellingTakesTheDecisionsTypes(testCase)
docs = {ent('m1', 'COB:0000022', 'organism'), ent('c1', 'CL:0000000', 'cell')};
rep = did2.validate.kindStatements(docs, 'SchemaCache', oldCache());
verifyEqual(testCase, rep.flag, 'subject_defining');
verifyEqual(testCase, rep.kind_rows, 5);
verifyEqual(testCase, rep.skipped, {'Developmental Stage'}, ...
    'flagged before the decision unflagged it: listed, not read as a kind');
verifyEqual(testCase, rep.missing_total, 2);
verifyEqual(testCase, byType(rep, 'cell').missing_ids, {'c1'});
end

function testARetractedAssertionIsNoKindStatement(testCase)
a = kindAssertion('a1', 'm1', 'NCIT:C45293', 'Species');
a.retracted = true;
rep = did2.validate.kindStatements({ent('m1', 'COB:0000022', 'organism'), a}, ...
    'SchemaCache', newCache());
verifyEqual(testCase, rep.missing_total, 1);
% the edge spelled document_id, as the v2 writer writes it, counts
b = kindAssertion('a2', 'm1', 'NCIT:C45293', 'Species');
b.depends_on = struct('name', 'entity_id', 'document_id', 'm1');
rep = did2.validate.kindStatements({ent('m1', 'COB:0000022', 'organism'), b}, ...
    'SchemaCache', newCache());
verifyEqual(testCase, rep.missing_total, 0);
end

function testNoKindRowIsNotMeasured(testCase)
docs = {ent('m1', 'COB:0000022', 'organism')};
c = struct('bindingRegistry', struct('subject_statement_bindings', {{row('NCIT:C45293', ...
    'Species', 'kind_defining', false)}}));
rep = did2.validate.kindStatements(docs, 'SchemaCache', c);
verifyTrue(testCase, rep.registry_unavailable, 'not measured, never "none missing"');
verifyEqual(testCase, rep.docs_inspected, 1);
verifyEqual(testCase, rep.registry_rows, 1);
verifyEqual(testCase, rep.entities_inspected, 0, 'nothing past the denominator is read');
rep = did2.validate.kindStatements(docs, 'SchemaCache', struct('bindingRegistry', struct()));
verifyTrue(testCase, rep.registry_unavailable);
end

function testAHandleNoTypeHasIsListed(testCase)
c = newCache();
c.bindingRegistry.subject_statement_bindings{1}.kind_of = 'no_such_type';
rep = did2.validate.kindStatements({}, 'SchemaCache', c);
verifyEqual(testCase, rep.unresolved, {'Species -> no_such_type'});
verifyEqual(testCase, rep.kind_rows, 4);
end

function testItRaisesNothingOnACorpusOfViolations(testCase)
docs = arrayfun(@(k) ent(sprintf('m%d', k), 'COB:0000022', 'organism'), 1:30, 'UniformOutput', false);
rep = did2.validate.kindStatements(docs, 'SchemaCache', newCache());
verifyEqual(testCase, rep.missing_total, 30);
verifyNumElements(testCase, byType(rep, 'organism').missing_ids, 30, 'every one, by id');
end

function testTheSharedRegistryNamesTheFiveKinds(testCase)
reg = [];
try
    c = did2.schema.cache.shared();
    reg = c.bindingRegistry;
catch
end
assumeTrue(testCase, isstruct(reg) && isfield(reg, 'subject_statement_bindings'), ...
    'the schema cache holds no binding registry');
rep = did2.validate.kindStatements({}, 'SchemaCache', c);
verifyGreaterThan(testCase, rep.registry_rows, 0);
verifyEqual(testCase, sort({rep.by_type.entity_type}), ...
    sort({'organism', 'device', 'cell', 'culture', 'material'}), ...
    sprintf('read in the %s spelling', rep.flag));
verifyEmpty(testCase, rep.unresolved);
end

% ---------------------------------------------------------------------------

function c = newCache()
% the kind rows as did-schema#710 writes them, and two rows that are not kinds
c = struct('bindingRegistry', struct( ...
    'subject_statement_bindings', {{ ...
        row('NCIT:C45293', 'Species', 'kind_defining', true, 'kind_of', 'organism'), ...
        row('NCIT:C178920', 'Equipment Type', 'kind_defining', true, 'kind_of', 'device'), ...
        row('EFO:0000324', 'cell type', 'kind_defining', true, 'kind_of', 'cell'), ...
        row('EMPTY:0000354', 'material type', 'kind_defining', true, 'kind_of', 'material'), ...
        row('EMPTY:0000357', 'culture type', 'kind_defining', true, 'kind_of', 'culture'), ...
        row('NCIT:C43531', 'Developmental Stage', 'kind_defining', false), ...
        row('NCIT:C81328', 'Body Weight', 'kind_defining', false)}}, ...
    'entity_type_bindings', {types()}));
end

function c = oldCache()
% did-schema main before #710: subject_defining, no kind_of, Developmental
% Stage flagged
c = struct('bindingRegistry', struct( ...
    'subject_statement_bindings', {{ ...
        row('NCIT:C45293', 'Species', 'subject_defining', true), ...
        row('NCIT:C178920', 'Equipment Type', 'subject_defining', true), ...
        row('EFO:0000324', 'cell type', 'subject_defining', true), ...
        row('EMPTY:0000354', 'material type', 'subject_defining', true), ...
        row('EMPTY:0000357', 'culture type', 'subject_defining', true), ...
        row('NCIT:C43531', 'Developmental Stage', 'subject_defining', true)}}, ...
    'entity_type_bindings', {types()}));
end

function r = row(node, name, varargin)
r = struct('variable', struct('node', node, 'name', name), 'class', 'assertion', 'value_kind', 'term');
for k = 1:2:numel(varargin)
    r.(varargin{k}) = varargin{k + 1};
end
end

function t = types()
t = { ...
    struct('type', 'organism', 'handle', 'organism', 'node', 'COB:0000022'), ...
    struct('type', 'cell culture', 'handle', 'culture', 'node', 'OBI:0001876'), ...
    struct('type', 'cell', 'handle', 'cell', 'node', 'CL:0000000'), ...
    struct('type', 'device', 'handle', 'device', 'node', 'COB:0001300'), ...
    struct('type', 'material entity', 'handle', 'material', 'node', 'BFO:0000040'), ...
    struct('type', 'Session', 'handle', 'session', 'node', 'NCIT:C67447')};
end

function b = ent(id, node, name)
% a FLAT entity, as every v2 document is
b = struct();
b.document_class = struct('class_name', 'entity', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', 'document', 'class_version', '1.0.0'));
b.depends_on = struct('name', {}, 'value', {});
b.id = id;
b.document_creation_timestamp = '2024-01-01T00:00:00.000Z';
b.entity_type = struct('node', node, 'name', name);
b.local_identifier = id;
end

function b = kindAssertion(id, entityId, node, name)
% a FLAT term assertion about ENTITYID under the variable {NODE, NAME}
b = struct();
b.document_class = struct('class_name', 'assertion', 'class_version', '1.0.0', ...
    'superclasses', struct('class_name', {'statement', 'term', 'document'}, ...
    'class_version', {'1.0.0', '1.0.0', '1.0.0'}));
b.depends_on = struct('name', 'entity_id', 'value', entityId);
b.id = id;
b.document_creation_timestamp = '2024-01-01T00:00:00.000Z';
b.variable = struct('node', node, 'name', name);
b.term = struct('node', 'NCBITaxon:10090', 'name', 'Mus musculus');
end

function r = byType(rep, handle)
r = rep.by_type(strcmp({rep.by_type.entity_type}, handle));
end
