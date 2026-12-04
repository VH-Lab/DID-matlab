function tests = testBuild
%TESTBUILD did2.build: V_eta documents built from the schema, checked on the way.
%
%   The builder targets the #73 V_eta schema (did-schema main after PR #76).
%   The rest of this suite was pinned to the pre-#73 tag `v_eta-pre73` until
%   the 2026-10-21 migrator port, so when
%   the loaded schema predates #73 every test here is FILTERED (assumeFail)
%   with a message saying so -- never silently passed. test-builder.yml runs
%   this file against did-schema main and fails if anything was filtered.
%
%   Each builder has at least one test that the document it makes passes
%   did2.schema.cache.validateDocument (the builders call it by default), and
%   one that a malformed input raises the builder's own error id.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   test-builder.yml is the first place these run.
%
%   Run with:  results = runtests('did2.unittest.testBuild');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build tests');
% The term registry check (tenet T19, strictMode 'TermRegistry') is OFF for
% this file, whatever DID_ENFORCE_TERM_REGISTRY says: these tests build from
% made-up terms ('voltage', 'colour palette', a bare {name:'time'}) to test the
% builder's mechanics. test-builder.yml and test-migrators-quick.yml set
% DID_ENFORCE_TERM_REGISTRY=0 for that reason; test-code.yml does not, so once
% this file stopped filtering itself there (AMENDMENT 6's dimensions.n), every
% made-up term was refused (run 39745771053). The registry check itself is
% tested with the switch ARMED in testBuildTermRegistry, testBuildSourceUnit,
% testBuildValueSet and testBuildMatrix/testTermChecksStillCoverVariableAndUnit.
prevTermRegistry = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prevTermRegistry));
cache = did2.schema.cache.shared();
testCase.TestData.schemaPath = cache.schemaPath;
if ~isPost73(cache)
    assumeFail(testCase, sprintf(['did2.build targets the #73 V_eta schema; ' ...
        'the loaded schema (%s) predates it (no data.dimensions.n -- ' ...
        'data_body AMENDMENT 6 -- or no ' ...
        'base.creation_timestamp). test-builder.yml runs these tests ' ...
        'against did-schema main.'], cache.schemaPath));
end
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

function tf = isPost73(cache)
tf = false;
if ~cache.hasClass('data') || ~cache.hasClass('base')
    return;
end
baseNames = cellfun(@(d) char(d.name), cache.ownFields('base'), 'UniformOutput', false);
if ~any(strcmp(baseNames, 'creation_timestamp'))
    return;
end
dataFields = cache.ownFields('data');
for k = 1:numel(dataFields)
    % data_body AMENDMENT 6 (2026-10-22): `dimensions` {term, n, chunk}
    % replaced `keys`; the builder writes only the new shape
    if strcmp(char(dataFields{k}.name), 'dimensions') && isfield(dataFields{k}, 'fields')
        sub = dataFields{k}.fields;
        if isstruct(sub)
            names = {sub.name};
        else
            names = cellfun(@(d) char(d.name), sub, 'UniformOutput', false);
        end
        tf = any(strcmp(names, 'n'));
        return;
    end
end
end

function id = newId()
id = did.ido.unique_id();
end

function [given, written] = sourceUnit(node, name, spelling)
% A source unit in the shape the schema in use declares (did-schema
% V_eta_source_unit_plan.md): the unit's term where `source_unit` is an
% ontology_term, the source's spelling where it is char; and what the builder
% writes for it. testBuildSourceUnit pins both shapes whatever is loaded.
if did2.schema.cache.shared().sourceUnitIsTerm()
    given = did2.build.term(node, name);
else
    given = spelling;
end
written = given;
end

% ===================== document ============================================

function testDocumentBuildsASubject(testCase)
sid = testCase.TestData.sid;
[cls, fields, supers] = subjectSpec('mouse 7');
doc = did2.build.document(cls, fields, 'SessionId', sid);
verifyEqual(testCase, doc.document_class.class_name, cls);
verifyEqual(testCase, doc.document_class.schema_version, 'did_v2');
verifyEqual(testCase, {doc.document_class.superclasses.class_name}, supers);
verifyEqual(testCase, sessionIdWritten(doc), sid);
verifyNotEmpty(testCase, did2.document.idOf(doc));
verifyFalse(testCase, isfield(doc.base, 'name'), ...
    'base.name is did_v1 only (#73 item 54); a V_eta document never writes it');
verifyMatches(testCase, did2.document.blockOf(doc, 'base').creation_timestamp, ...
    '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$');
verifyEqual(testCase, did2.document.blockOf(doc, cls).local_identifier, 'mouse 7');
verifyFalse(testCase, isfield(did2.document.blockOf(doc, cls), 'description') || isfield(did2.document.blockOf(doc, cls), 'notes'), ...
    'an optional field that was not given is left out, not blank-filled');
end

function testDocumentKeepsAGivenIdAndTimestamp(testCase)
id = newId();
[cls, fields] = subjectSpec('m1');
doc = did2.build.document(cls, fields, ...
    'SessionId', testCase.TestData.sid, 'Id', id, ...
    'CreationTimestamp', '2024-03-01T09:00:00.000Z');
verifyEqual(testCase, did2.document.idOf(doc), id);
verifyEqual(testCase, did2.document.blockOf(doc, 'base').creation_timestamp, '2024-03-01T09:00:00.000Z');
end

function testSessionIdIsWrittenWhereTheSchemaDeclaresIt(testCase)
% did-schema V_eta_relation_inheritance_plan.md (2026-10-20): `base.session_id`
% became the required `session_id` edge. 'SessionId' writes whichever the
% loaded base declares -- exactly one of the two, never both.
sid = testCase.TestData.sid;
[cls, fields] = subjectSpec('m1');
doc = did2.build.document(cls, fields, 'SessionId', sid);
names = {doc.depends_on.name};
if did2.schema.cache.shared().sessionIdIsEdge()
    verifyFalse(testCase, isfield(did2.document.blockOf(doc, 'base'), 'session_id'), ...
        'on the edge shape base.session_id must not be written as well');
    verifyEqual(testCase, nnz(strcmp(names, 'session_id')), 1, ...
        'the session_id edge is written once');
    verifyEqual(testCase, doc.depends_on(strcmp(names, 'session_id')).document_id, sid);
else
    verifyEqual(testCase, did2.document.blockOf(doc, 'base').session_id, sid);
    verifyFalse(testCase, any(strcmp(names, 'session_id')), ...
        'on the field shape no session_id edge is written');
end
end

function testSessionIdIsGivenOnlyThroughTheOption(testCase)
% 'SessionId' is the only way to give the session id: on the edge shape it IS
% the session_id edge, so naming that edge in 'Edges' too is a second id for an
% edge that takes one; on the field shape no class declares such an edge
sid = testCase.TestData.sid;
[cls, fields] = subjectSpec('m1');
if did2.schema.cache.shared().sessionIdIsEdge()
    expected = 'did2:build:repeatedEdge';
else
    expected = 'did2:build:unknownEdge';
end
verifyError(testCase, @() did2.build.document(cls, fields, 'SessionId', sid, ...
    'Edges', struct('session_id', newId())), expected);
end

function testDocumentRefusesWhatTheSchemaDoesNotDeclare(testCase)
sid = testCase.TestData.sid;
[cls, fields] = subjectSpec('m1');
withSpecies = fields;
withSpecies.species = 'mouse';
verifyError(testCase, @() did2.build.document(cls, withSpecies, 'SessionId', sid), ...
    'did2:build:unknownField');
withBase = fields;
withBase.base = struct('name', 'x');
verifyError(testCase, @() did2.build.document(cls, withBase, 'SessionId', sid), ...
    'did2:build:unknownField');
% the free text is `notes` ([one free-text field: notes], Jess Haley,
% 2026-10-25); the old name `description` is not declared, so it is refused
if strcmp(cls, 'entity')
    withNotes = fields;
    withNotes.notes = 'a note';
    doc = did2.build.document(cls, withNotes, 'SessionId', sid);
    verifyEqual(testCase, did2.document.blockOf(doc, cls).notes, 'a note');
    withDescription = fields;
    withDescription.description = 'a note';
    verifyError(testCase, @() did2.build.document(cls, withDescription, 'SessionId', sid), ...
        'did2:build:unknownField');
end
% the required field: `subject.local_identifier`, or `entity.type` since 2026-10-08
verifyError(testCase, @() did2.build.document(cls, struct(), 'SessionId', sid), ...
    'did2:build:missingField');
verifyError(testCase, @() did2.build.document(cls, fields), 'did2:build:missingField');
[stmt, ~] = vetaNamesOf();
verifyError(testCase, @() did2.build.document(stmt, struct(), ...
    'SessionId', sid), 'did2:build:abstractClass');
end

function testEdgesAreCheckedAgainstTheChain(testCase)
sid = testCase.TestData.sid;
v = did2.build.valueCell('voltage', 0.01);
fields = struct('variable', 'voltage', 'value', v);
[~, ent] = vetaNamesOf();   % entity_id (subject_id before 2026-10-08)
% the statement's entity edge is required
verifyError(testCase, @() did2.build.document('observation', fields, ...
    'SessionId', sid, 'Edges', struct('time_reference_id', newId()), ...
    'ValueKind', 'voltage'), ...
    'did2:build:missingEdge');
% an edge no class in the chain declares
verifyError(testCase, @() did2.build.document('observation', fields, ...
    'SessionId', sid, 'Edges', struct(ent, newId(), ...
    'time_reference_id', newId(), 'probe_id', newId()), 'ValueKind', 'voltage'), ...
    'did2:build:unknownEdge');
% the entity edge is not `multiple`
verifyError(testCase, @() did2.build.document('observation', fields, ...
    'SessionId', sid, 'Edges', struct(ent, {{newId(), newId()}}, ...
    'time_reference_id', newId()), 'ValueKind', 'voltage'), 'did2:build:repeatedEdge');
t1 = newId(); t2 = newId();
if did2.convert.timeModel()
    % the time model (did-schema #449): an interaction has ONE time (Jess
    % Haley, 2026-12-02, [an interaction has one time]), so a second is
    % refused as any second id on a single edge is, and one is accepted
    verifyError(testCase, @() did2.build.document('observation', fields, 'SessionId', sid, ...
        'Edges', {ent, newId(); 'time_reference_id', {t1, t2}}, 'ValueKind', 'voltage'), ...
        'did2:build:repeatedEdge');
    doc = did2.build.document('observation', fields, 'SessionId', sid, ...
        'Edges', {ent, newId(); 'time_reference_id', t1}, 'ValueKind', 'voltage');
    names = {doc.depends_on.name};
    verifyEqual(testCase, {doc.depends_on(strcmp(names, 'time_reference_id')).document_id}, {t1});
    verifyTrue(testCase, all(isfield(doc.depends_on, {'name', 'document_id'})));
    return;
end
% time_reference_id IS multiple (T15): repeated names, in order
doc = did2.build.document('observation', fields, 'SessionId', sid, ...
    'Edges', {ent, newId(); 'time_reference_id', {t1, t2}}, 'ValueKind', 'voltage');
names = {doc.depends_on.name};
verifyEqual(testCase, sum(strcmp(names, 'time_reference_id')), 2);
ids = {doc.depends_on(strcmp(names, 'time_reference_id')).document_id};
verifyEqual(testCase, ids, {t1, t2});
verifyTrue(testCase, all(isfield(doc.depends_on, {'name', 'document_id'})));
end

function testCoordinateSystemEdgeIsAcceptedOnStatementsFirst(testCase)
% [site frame is a coordinate system] (Jess Haley, 2026-10-27, did-schema
% V_eta_go_forward_class_audit.md): "each site value links to it by a new
% optional `coordinate_system_id` edge on statements ... `did2.build` accepts
% the edge first". did2.build first accepted it ahead of the schema
% (+build/private/pendingEdges.m); did-schema 64ad58b8 declares it on
% `statement` and the pending entry is deleted, so this now checks the
% DECLARED edge: optional, one id, and on nothing that is not a statement.
sid = testCase.TestData.sid;
v = did2.build.valueCell('voltage', 0.01);
fields = struct('variable', 'voltage', 'value', v);
[~, ent] = vetaNamesOf();
cs = newId();
doc = did2.build.document('observation', fields, 'SessionId', sid, ...
    'Edges', {ent, newId(); 'time_reference_id', newId(); 'coordinate_system_id', cs}, ...
    'ValueKind', 'voltage');
names = {doc.depends_on.name};
verifyEqual(testCase, sum(strcmp(names, 'coordinate_system_id')), 1);
verifyEqual(testCase, {doc.depends_on(strcmp(names, 'coordinate_system_id')).document_id}, {cs});
% optional: a statement without it still builds
doc = did2.build.document('observation', fields, 'SessionId', sid, ...
    'Edges', {ent, newId(); 'time_reference_id', newId()}, 'ValueKind', 'voltage');
verifyFalse(testCase, any(strcmp({doc.depends_on.name}, 'coordinate_system_id')));
% one id: a value is in one coordinate system
verifyError(testCase, @() did2.build.document('observation', fields, ...
    'SessionId', sid, 'Edges', {ent, newId(); 'time_reference_id', newId(); ...
    'coordinate_system_id', {newId(), newId()}}, 'ValueKind', 'voltage'), ...
    'did2:build:repeatedEdge');
% on statements only: an entity does not take it
[cls, efields] = subjectSpec('m1');
verifyError(testCase, @() did2.build.document(cls, efields, 'SessionId', sid, ...
    'Edges', struct('coordinate_system_id', newId())), 'did2:build:unknownEdge');
end

function testADeclaredCoordinateSystemEdgeIsReadFromTheSchema(testCase)
% Once did-schema declares `coordinate_system_id`, its declaration is the one
% used, whatever it says. Declared here (in a copy of the schema set) as
% REQUIRED on `statement`, so a statement without it must now be refused --
% which the accepted-ahead declaration (optional) would never do.
src = testCase.TestData.schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
[stmt, ent] = vetaNamesOf();
stmtFile = fullfile(tmp, [stmt '.json']);
% Edited as TEXT, as testUnknownSchemaRuleIsAnErrorNotASkip does. While
% did-schema does not declare the edge, the test inserts a required
% declaration; once it does (did-schema #231, optional), the test makes THAT
% declaration required instead, so the chain never holds two declarations of
% one edge (did2.build would take the later one, the validator the union).
jsonText = fileread(stmtFile);
declared = strfind(jsonText, '"name": "coordinate_system_id"');
if isempty(declared)
    at = strfind(jsonText, '"depends_on": [');
    verifyNotEmpty(testCase, at, 'the statement class declares no depends_on list');
    if isempty(at); return; end
    at = at(1) + numel('"depends_on": [') - 1;
    jsonText = [jsonText(1:at) ...
        '{"name": "coordinate_system_id", "mustBeNonEmpty": true, ' ...
        '"must_refer_to_document_class": "coordinate_system", ' ...
        '"documentation": "declared for this test"}, ' jsonText(at+1:end)];
else
    optional = '"mustBeNonEmpty": false';
    k = strfind(jsonText(declared(1):end), optional);
    verifyNotEmpty(testCase, k, ...
        'the declared coordinate_system_id states no mustBeNonEmpty false to tighten');
    if isempty(k); return; end
    k = declared(1) + k(1) - 1;
    jsonText = [jsonText(1:k-1) '"mustBeNonEmpty": true' ...
        jsonText(k+numel(optional):end)];
end
fid = fopen(stmtFile, 'w');
fwrite(fid, jsonText);
fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
sid = testCase.TestData.sid;
v = did2.build.valueCell('voltage', 0.01);
fields = struct('variable', 'voltage', 'value', v);
verifyError(testCase, @() did2.build.document('observation', fields, ...
    'SessionId', sid, 'Edges', {ent, newId(); 'time_reference_id', newId()}, ...
    'ValueKind', 'voltage'), 'did2:build:missingEdge');
doc = did2.build.document('observation', fields, 'SessionId', sid, ...
    'Edges', {ent, newId(); 'time_reference_id', newId(); 'coordinate_system_id', newId()}, ...
    'ValueKind', 'voltage');
verifyEqual(testCase, sum(strcmp({doc.depends_on.name}, 'coordinate_system_id')), 1);
end

function testUnknownSchemaRuleIsAnErrorNotASkip(testCase)
% Copy the schema set, add a rule nobody implemented, and build against it.
src = testCase.TestData.schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
[cls, fields] = subjectSpec('m1');
subjectFile = fullfile(tmp, [cls '.json']);
% Insert the rule as TEXT: a jsondecode/jsonencode round trip would turn every
% one-element array in the schema into an object and change what is tested.
jsonText = fileread(subjectFile);
brace = find(jsonText == '{', 1);
jsonText = [jsonText(1:brace) ...
    '"rules": [{"name": "a_rule_nobody_implemented", "fields": ["local_identifier"], ' ...
    '"statement": "made up for this test"}], ' jsonText(brace+1:end)];
fid = fopen(subjectFile, 'w');
fwrite(fid, jsonText);
fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
verifyError(testCase, @() did2.build.document(cls, fields, ...
    'SessionId', testCase.TestData.sid), 'did2:build:unknownRule');
end

function testCovariateShapeAndVariableOnceAreKnownSchemaRules(testCase)
% Jess Haley 2026-10-22 [covariate rules named], 6.1a: did-schema declares
% covariate_shape and variable_once as schema rules. A class that names them
% must build (they are checked in checkRules part 2 for every document), not
% raise did2:build:unknownRule as an unimplemented rule would.
src = testCase.TestData.schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
[cls, fields] = subjectSpec('m1');
subjectFile = fullfile(tmp, [cls '.json']);
jsonText = fileread(subjectFile);
brace = find(jsonText == '{', 1);
jsonText = [jsonText(1:brace) ...
    '"rules": [{"name": "covariate_shape", "fields": ["local_identifier"], ' ...
    '"statement": "named for this test"}, {"name": "variable_once", ' ...
    '"fields": ["local_identifier"], "statement": "named for this test"}], ' ...
    jsonText(brace+1:end)];
fid = fopen(subjectFile, 'w');
fwrite(fid, jsonText);
fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
doc = did2.build.document(cls, fields, 'SessionId', testCase.TestData.sid);
verifyEqual(testCase, doc.document_class.class_name, cls);
end

function testCyclicCountCovariateIsRefusedOnTheDocument(testCase)
% [covariate details] 5.1a, checked where the document is built too: a
% covariate handed in as a plain struct (not through did2.build.covariate)
% with `cyclic` on a `count` is refused as covariate_cyclic.
sid = testCase.TestData.sid;
v = did2.build.valueCell('voltage', zeros(1, 3));
dims = did2.build.dimension('time', 3);
cov = struct('variable', struct('node', '', 'name', 'sample number'), ...
    'along', 0, 'count', [1 2 3], 'cyclic', true);
try
    did2.build.statement('observation', newId(), 'voltage', v, ...
        'Dimensions', dims, 'Covariates', cov, 'TimeReferenceIds', {newId()}, ...
        'SessionId', sid, 'ValueKind', 'voltage');
    verifyFail(testCase, 'a cyclic count covariate was accepted');
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated');
    verifySubstring(testCase, err.message, 'covariate_cyclic');
end
end

% ===================== term / label / datumType ============================

function testTermAndLabel(testCase)
t = did2.build.term('ncit:C14238', 'mouse');
verifyEqual(testCase, t, struct('node', 'ncit:C14238', 'name', 'mouse'));
l = did2.build.label({'A1', 'A2'});
verifyEqual(testCase, size(l), [1 2]);
verifyEqual(testCase, {l.node}, {'', ''});
verifyError(testCase, @() did2.build.term('', ''), 'did2:build:emptyTerm');
verifyError(testCase, @() did2.build.term({'a', 'b'}, {'x'}), 'did2:build:sizeMismatch');
end

function testDatumType(testCase)
verifyEqual(testCase, did2.build.datumType('int16'), 'int16');
[dt, src] = did2.build.datumType('double');
verifyEqual(testCase, {dt, src}, {'float64', 'double'});
verifyEqual(testCase, did2.build.datumType('double', 'Complex', true), 'complex128');
verifyEqual(testCase, did2.build.datumType('single', 'Complex', true), 'complex64');
verifyEqual(testCase, did2.build.datumType('ubit1'), 'bool');
verifyEqual(testCase, did2.build.datumType('string'), 'utf8');
verifyError(testCase, @() did2.build.datumType('char'), 'did2:build:unknownDatumType');
verifyError(testCase, @() did2.build.datumType('int8', 'Complex', true), 'did2:build:unknownDatumType');
end

% ===================== valueCell ===========================================

function testValueCellVoltage(testCase)
[mV, written] = sourceUnit('om:millivolt', 'millivolt', 'mV');
% the old numeric shape: one cell per reading, written while the schema
% declares it; once did-schema removes it from the value cells
% (Waltham-Data-Science/did-schema #346) the builder refuses it
oldV = @() did2.build.valueCell('voltage', [0.012 0.013], 'SourceValue', [12 13], ...
    'SourceUnit', mV, 'Approximate', false, 'Shape', 'old');
if did2.unittest.helpers.oldValueCellShapeDeclared()
    v = oldV();
    verifyEqual(testCase, size(v), [1 2]);
    verifyEqual(testCase, fieldnames(v)', {'volts', 'source_unit', 'source_value', 'approximate'}, ...
        'cell fields come out in the schema''s declared order');
    verifyEqual(testCase, [v.volts], [0.012 0.013]);
    verifyEqual(testCase, {v.source_unit}, {written, written});
else
    verifyError(testCase, oldV, 'did2:build:unknownField');
end
% the new shape (the default since step 2 of did-schema
% did_v2_numeric_shape_plan.md): ONE cell whose canonical field and
% source_numeric are arrays, one source_unit for the series
v = did2.build.valueCell('voltage', [0.012 0.013], 'SourceValue', [12 13], ...
    'SourceUnit', mV, 'Approximate', false);
verifyEqual(testCase, size(v), [1 1]);
verifyEqual(testCase, v.volts, [0.012 0.013]);
verifyEqual(testCase, v.source_numeric, [12 13]);
verifyEqual(testCase, v.source_unit, written);
verifyFalse(testCase, isfield(v, 'source_value'));
verifyEqual(testCase, fieldnames(v)', {'volts', 'source_unit', 'source_numeric', 'approximate'}, ...
    'cell fields come out in the schema''s declared order');
end

function testValueCellLeavesOutWhatWasNotGiven(testCase)
v = did2.build.valueCell('time', 1.5);
verifyEqual(testCase, fieldnames(v)', {'seconds'});
end

function testValueCellOptionsMustBeDeclared(testCase)
c = did2.build.valueCell('count', int32(4));
verifyEqual(testCase, c.count, 4);
verifyError(testCase, @() did2.build.valueCell('count', 4, 'SourceUnit', 'cells'), ...
    'did2:build:unknownField');
verifyError(testCase, @() did2.build.valueCell('count', 4.5), 'did2:build:typeMismatch');
verifyError(testCase, @() did2.build.valueCell('voltage', [1 2], 'SourceValue', [1 2 3]), ...
    'did2:build:sizeMismatch');
verifyError(testCase, @() did2.build.valueCell('term', 'x'), 'did2:build:notACell');
end

function testValueCellDateNeedsItsPrecision(testCase)
if strcmp(did2.convert.dateLeaf(), 'datetime')
    % [the date leaf becomes datetime] (Decided by Jess Haley, 2026-12-03):
    % the leaf is `datetime`, its text written at the source's precision, and
    % it has no `precision` field (the text carries it)
    d = did2.build.valueCell('datetime', {'2024-03-01'}, 'SourceValue', {'1 March 2024'});
    verifyEqual(testCase, d.datetime, '2024-03-01');
    verifyFalse(testCase, isfield(d, 'precision'), 'the datetime leaf has no precision');
    verifyFalse(testCase, isfield(d, 'instant'), 'the datetime leaf has no instant');
    verifyError(testCase, @() did2.build.valueCell('datetime', {'2024'}, ...
        'Fields', struct('precision', 'year')), 'did2:build:unknownField');
    return;
end
verifyError(testCase, @() did2.build.valueCell('date', {'2024-03-01T00:00:00Z'}), ...
    'did2:build:missingField');
d = did2.build.valueCell('date', {'2024-03-01T00:00:00Z'}, ...
    'Fields', struct('precision', 'day'), 'SourceValue', {'1 March 2024'});
verifyEqual(testCase, d.instant, '2024-03-01T00:00:00Z');
verifyEqual(testCase, d.precision, 'day');
verifyError(testCase, @() did2.build.valueCell('date', {'2024'}, ...
    'Fields', struct('precision', 'decade')), 'did2:build:notInEnum');
end

function testValueCellPicksANamedCanonical(testCase)
c = did2.build.valueCell('concentration', 0.5, 'Canonical', 'grams_per_liter', ...
    'SourceValue', 500, 'SourceUnit', sourceUnit('om:milligramPerLitre', 'milligram per litre', 'mg/L'));
verifyEqual(testCase, c.grams_per_liter, 0.5);
verifyFalse(testCase, isfield(c, 'molar'));
verifyError(testCase, @() did2.build.valueCell('concentration', 1, 'Canonical', 'ppm'), ...
    'did2:build:unknownField');
end

% ===================== dimension / covariate / list ========================
% did-schema data_body AMENDMENT 6 (Jess Haley, 2026-10-22 [covariates],
% [along by index], [matrix covariate], [bare dimension]).

function testDimension(testCase)
d = did2.build.dimension('time', 1000);
verifyEqual(testCase, d.term.name, 'time');
verifyEqual(testCase, d.n, 1000);
verifyFalse(testCase, isfield(d, 'chunk'), 'no Chunk given, no chunk written');
d = did2.build.dimension('time', 1000, 'Chunk', 100);
verifyEqual(testCase, d.chunk, 100);
verifyError(testCase, @() did2.build.dimension({'a', 'b'}, 2), 'did2:build:typeMismatch');
end

function testRegularCovariate(testCase)
c = did2.build.covariate('time', 0, 'Unit', 'second', 'Origin', 0, 'Spacing', 0.001);
verifyEqual(testCase, c.along, 0);
verifyEqual(testCase, c.origin, 0, 'the new numeric shape: origin and spacing are flat numbers');
verifyEqual(testCase, c.spacing, 0.001);
verifyEqual(testCase, c.unit.name, 'second');
verifyFalse(testCase, isfield(c, 'quantity') || isfield(c, 'term') || isfield(c, 'regular') ...
    || isfield(c, 'n'), 'AMENDMENT 6 removed `regular` and the entry''s `n`');
end

function testCovariateValueForms(testCase)
c = did2.build.covariate('channel', 1, 'Term', {'A1', 'A2'});
verifyEqual(testCase, {c.term.name}, {'A1', 'A2'});
c = did2.build.covariate('depth', 0, 'Value', [1 2 3], 'SourceValue', [1000 2000 3000], 'Unit', 'meter');
verifyEqual(testCase, c.numeric, [1 2 3], 'the new numeric shape: numeric, not quantity.value');
verifyEqual(testCase, c.source_numeric, [1000 2000 3000]);
verifyFalse(testCase, isfield(c, 'quantity'));
c = did2.build.covariate('trial number', 0, 'Count', [1 2 3]);
verifyEqual(testCase, c.count, [1 2 3]);
c = did2.build.covariate('note', 0, 'Text', {'a', 'b'});
verifyEqual(testCase, cellstr(c.text), {'a', 'b'});
c = did2.build.covariate('control condition', 0, 'Logical', [true false true]);
verifyEqual(testCase, c.logical, [true false true]);
verifyClass(testCase, c.logical, 'logical');
% 'Key' ([covariate key], Jess Haley 2026-11-01: "Yes, rename document to
% key"); the old name 'Document' is not an option, and the field is `key`.
c = did2.build.covariate('encounter', 0, 'Key', 0);
verifyEqual(testCase, c.key, 0);
verifyFalse(testCase, isfield(c, 'document'));
verifyError(testCase, @() did2.build.covariate('encounter', 0, 'Document', 0), ...
    ?MException);   % not an option
c = did2.build.covariate('colour', 0, 'Matrix', ones(4, 3));
verifyEqual(testCase, c.numeric, ones(4, 3), 'the new numeric shape: an array at each position is numeric');
verifyFalse(testCase, isfield(c, 'matrix'));
end

function testCovariateRules(testCase)
% exactly one value form
verifyError(testCase, @() did2.build.covariate('x', 0, 'Value', [1 2], 'Term', {'a', 'b'}), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.covariate('x', 0), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.covariate('time', 0, 'Origin', 0), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.covariate('x', 0, 'Origin', 0, 'Spacing', 1, 'Value', [1 2]), ...
    'did2:build:ruleViolated');
% along: non-empty, distinct, 0-based
verifyError(testCase, @() did2.build.covariate('x', [], 'Value', 1), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.covariate('x', [0 0], 'Value', 1), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.covariate('x', -1, 'Value', 1), 'did2:build:ruleViolated');
% origin+spacing and key run along ONE dimension
verifyError(testCase, @() did2.build.covariate('x', [0 1], 'Origin', 0, 'Spacing', 1), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.covariate('x', [0 1], 'Key', 0), ...
    'did2:build:ruleViolated');
% cyclic only on an origin+spacing or a quantity covariate along one
% dimension (Jess Haley 2026-10-22 [covariate details], 5.1a: not on a count
% or a matrix, which a numeric covariate along one dimension could be before)
verifyError(testCase, @() did2.build.covariate('x', 0, 'Term', {'a'}, 'Cyclic', true), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.covariate('x', [0 1], 'Value', ones(2), 'Cyclic', true), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.covariate('x', 0, 'Count', [1 2 3], 'Cyclic', true), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.covariate('x', 0, 'Matrix', ones(3, 2), 'Cyclic', true), ...
    'did2:build:ruleViolated');
c = did2.build.covariate('direction', 0, 'Value', [0 90 180 270], 'Unit', 'degree', 'Cyclic', true);
verifyTrue(testCase, c.cyclic);
c = did2.build.covariate('phase', 0, 'Origin', 0, 'Spacing', 90, 'Unit', 'degree', 'Cyclic', true);
verifyTrue(testCase, c.cyclic);
% a unit only on a number, a count or a matrix
verifyError(testCase, @() did2.build.covariate('x', 0, 'Term', {'a'}, 'Unit', 'second'), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.covariate({'a', 'b'}, 0, 'Value', [1 2]), ...
    'did2:build:typeMismatch');
end

function testCovariatesAreCheckedAgainstTheDimensions(testCase)
% covariate_along (an index past the dimensions) and covariate_shape (the
% extents of the along dimensions; a matrix: those, then its own shape) are
% checked where the dimensions are: when the document is built.
sid = testCase.TestData.sid;
v = did2.build.valueCell('voltage', zeros(1, 6));
common = {'TimeReferenceIds', {newId()}, 'SessionId', sid, 'ValueKind', 'voltage'};
dims = did2.build.list(did2.build.dimension('time', 3), did2.build.dimension('channel', 2));
build = @(covs) did2.build.statement('observation', newId(), 'voltage', v, ...
    'Dimensions', dims, 'Covariates', covs, 'DatumOrder', 'F', common{:});
% along out of range
verifyError(testCase, @() build(did2.build.covariate('x', 2, 'Value', [1 2])), ...
    'did2:build:ruleViolated');
% one dimension: n values
verifyError(testCase, @() build(did2.build.covariate('time', 0, 'Value', [1 2])), ...
    'did2:build:ruleViolated');
build(did2.build.covariate('time', 0, 'Value', [0 1 2]));
% two dimensions: their extents, in `along`'s order
doc = build(did2.build.covariate('good', [0 1], 'Logical', true(3, 2)));
verifyEqual(testCase, size(did2.document.blockOf(doc, 'data').covariates.logical), [3 2]);
verifyError(testCase, @() build(did2.build.covariate('good', [1 0], 'Logical', true(3, 2))), ...
    'did2:build:ruleViolated');
build(did2.build.covariate('good', [1 0], 'Logical', true(2, 3)));
% matrix: a whole array at each position -- leading extents, then its shape
doc = build(did2.build.covariate('rgb', 1, 'Matrix', ones(2, 3)));
verifyEqual(testCase, size(did2.document.blockOf(doc, 'data').covariates.numeric), [2 3]);
verifyError(testCase, @() build(did2.build.covariate('rgb', 1, 'Matrix', ones(3, 3))), ...
    'did2:build:ruleViolated');
% key: along one dimension (n checked against the other document in batch)
build(did2.build.covariate('encounter', 0, 'Key', 0));
% a bare dimension (no covariate) is allowed
did2.build.statement('observation', newId(), 'voltage', v, 'Dimensions', dims, ...
    'DatumOrder', 'F', common{:});
end

function testCovariateDocumentPositionsFromAnotherDocument(testCase)
% A covariate takes its positions from a value document through `key_id`,
% chosen by its `key` ([covariate key], 2026-11-01; a key's
% `positions_from` before that). Position k is
% entry k of that document's value.
cache = did2.schema.cache.shared();
files = did2.schema.cache.classFilesIn(cache.schemaPath);  % any layout
data = jsondecode(fileread(files('data')));
assumeTrue(testCase, any(strcmp({data.depends_on.name}, 'key_id')), ...
    'the loaded schema has no key_id edge');
list = newId();
doc = did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', [0.01 0.02 0.03]), ...
    'Dimensions', did2.build.dimension('encounter', 3), ...
    'Covariates', did2.build.covariate('encounter', 0, 'Key', 0), ...
    'KeyIds', {list}, 'TimeReferenceIds', {newId()}, ...
    'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage');
hit = doc.depends_on(strcmp({doc.depends_on.name}, 'key_id'));
verifyEqual(testCase, {hit.document_id}, {list});
verifyEqual(testCase, did2.document.blockOf(doc, 'data').covariates.key, 0);
end

function testListMergesRaggedEntries(testCase)
covs = did2.build.list( ...
    did2.build.covariate('time', 0, 'Origin', 0, 'Spacing', 1, 'Unit', 'second'), ...
    did2.build.covariate('channel', 1, 'Value', [1 2]));
verifyEqual(testCase, size(covs), [1 2]);
verifyEmpty(testCase, covs(2).origin, 'absent fields are [] -- the schema cache''s absent marker');
verifyEmpty(testCase, covs(1).numeric);
verifyEqual(testCase, covs(2).numeric, [1 2]);
verifyEqual(testCase, size(did2.build.list()), [0 0]);
end

% ===================== condition / parameter / fitEntry ====================

function testCondition(testCase)
c = did2.build.condition('trial type', 'Term', 'catch');
verifyEqual(testCase, c.term.name, 'catch');
q = did2.build.condition('OD600', 'Quantity', 0.4, 'SourceValue', '0.40');
verifyEqual(testCase, q.numeric, 0.4);
verifyEqual(testCase, q.source_numeric, '0.40', 'the source text is kept verbatim');
v = did2.build.condition('OD600', 'Value', 0.4, 'SourceValue', 0.4);
verifyEqual(testCase, v.numeric, 0.4, '''Value'' is the same option as ''Quantity''');
% [numeric shape details] (1), Jess Haley, 2026-11-17: the source's own type
verifyEqual(testCase, v.source_numeric, 0.4, 'a numeric SourceValue stays a number');
if did2.unittest.helpers.oldListShapeDeclared()
    o = did2.build.condition('OD600', 'Value', 0.4, 'SourceValue', 0.4, 'Shape', 'old');
    verifyEqual(testCase, o.quantity.source_value, '0.4', 'the old shape writes it as text');
else
    % did-schema without the old shape (numeric shape plan section 9 step 4):
    % the builder writes only what the schema declares, so it refuses it
    verifyError(testCase, @() did2.build.condition('OD600', 'Value', 0.4, ...
        'SourceValue', 0.4, 'Shape', 'old'), 'did2:build:unknownField');
end
n = did2.build.condition('trial count', 'Count', 12);
verifyEqual(testCase, n.count, 12);
t = did2.build.condition('protocol', 'Text', 'free run');
verifyEqual(testCase, t.text, 'free run');
verifyError(testCase, @() did2.build.condition('x', 'Value', 1, 'Quantity', 2), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.condition('x', 'Count', 1, 'Quantity', 2), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.condition('x', 'Count', [1 2]), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.condition('x'), 'did2:build:ruleViolated');
end

function testParameter(testCase)
p = did2.build.parameter('threshold', 'Value', 4.5, 'SourceValue', '4.5', 'Unit', 'volt');
verifyEqual(testCase, p.numeric, 4.5);
verifyEqual(testCase, p.source_numeric, '4.5');
verifyFalse(testCase, isfield(p, 'value'));
a = did2.build.parameter('threshold', 'Value', 4.5, 'Approximate', true);
verifyTrue(testCase, a.approximate);
n = did2.build.parameter('passes', 'Count', 3);
verifyEqual(testCase, n.count, 3);
verifyError(testCase, @() did2.build.parameter('x', 'Value', [1 2]), 'did2:build:ruleViolated');
t = did2.build.parameter('detection method', 'Term', 'negative crossing');
verifyEqual(testCase, t.term.name, 'negative crossing');
verifyError(testCase, @() did2.build.parameter('x', 'Value', 1, 'Text', 'a'), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.parameter('x', 'Text', 'a', 'Unit', 'volt'), ...
    'did2:build:ruleViolated');
end

function testFitEntry(testCase)
f = did2.build.fitEntry('von Mises', ...
    'Coefficients', {'amplitude', 12.1; 'preferred direction', 90}, ...
    'Goodness', struct('r2', 0.91));
verifyEqual(testCase, f.model.name, 'von Mises');
verifyEqual(testCase, size(f.coefficients), [1 2]);
verifyEqual(testCase, f.coefficients(2).variable.name, 'preferred direction');
verifyEqual(testCase, f.goodness.r2, 0.91);
verifyError(testCase, @() did2.build.fitEntry('m', 'Goodness', struct('chi2', 1)), ...
    'did2:build:unknownField');
end

function testCompositeReportsTheNestedPath(testCase)
try
    % `value` qualified by its class: the time model's `time_reference` (the
    % superclass) declares a `value` too (did-schema #306)
    % (on the time model's schema, did-schema #449, the one class's own
    % `value`: its `start` cell holds seconds / datetime / zone, no minutes)
    cls = did2.unittest.helpers.timeClassName();
    did2.build.composite(cls, [cls '.value'], ...
        struct('start', struct('seconds', 1, 'minutes', 2)));
    verifyFail(testCase, 'an undeclared nested field must raise');
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:unknownField');
    verifySubstring(testCase, err.message, 'value.start');
    verifySubstring(testCase, err.message, 'minutes');
end
end

% ===================== statement ===========================================

function testStatementValidates(testCase)
sid = testCase.TestData.sid;
doc = did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', [0.01 0.02 0.03]), ...
    'Dimensions', did2.build.dimension('time', 3), ...
    'Covariates', did2.build.covariate('time', 0, 'Unit', 'second', 'Origin', 0, 'Spacing', 0.1), ...
    'Conditions', did2.build.condition('temperature', 'Quantity', 22, 'Unit', 'celsius'), ...
    'MethodParameters', did2.build.parameter('gain', 'Value', 100), ...
    'TimeReferenceIds', {newId()}, 'InstrumentId', newId(), 'SessionId', sid, 'ValueKind', 'voltage');
% an `observation` listing `voltage` (since 2026-10-08)
[cls, supers] = leafSpec('observation', 'voltage');
verifyEqual(testCase, doc.document_class.class_name, cls);
verifyEqual(testCase, {doc.document_class.superclasses.class_name}, supers);
verifyEqual(testCase, [did2.unittest.helpers.valueCell(doc).volts], [0.01 0.02 0.03]);
[stmt, ~] = vetaNamesOf();
verifyEqual(testCase, did2.document.blockOf(doc, stmt).variable.name, 'voltage');
verifyTrue(testCase, any(strcmp({doc.depends_on.name}, 'instrument_id')));
end

function testStatementNeedsATimeReference(testCase)
% An interaction needs a time. Before the time model, `interaction` declares
% time_reference_id with min_count 1 (did2:build:missingEdge). Once
% did-schema declares the time model (#306 step 2), the edge is optional
% because a time may be inline, and the rule interaction_has_time refuses
% neither (Decided by Jess Haley, 2026-12-02 [an interaction has a time]).
try
    did2.build.statement('observation', newId(), 'voltage', ...
        did2.build.valueCell('voltage', 0.01), 'SessionId', testCase.TestData.sid, ...
        'ValueKind', 'voltage');
    verifyFail(testCase, 'an observation with no time was built');
catch err
    if strcmp(err.identifier, 'did2:build:ruleViolated')
        verifySubstring(testCase, err.message, 'interaction_has_time');
    else
        verifyEqual(testCase, err.identifier, 'did2:build:missingEdge', err.message);
    end
end
end

function testStatementCrossFieldChecks(testCase)
sid = testCase.TestData.sid;
v = did2.build.valueCell('voltage', 0.01);
common = {'TimeReferenceIds', {newId()}, 'SessionId', sid};
% one variable used as both a covariate and a condition (variable_once)
verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
    v, 'Dimensions', did2.build.dimension('time', 1), ...
    'Covariates', did2.build.covariate('time', 0, 'Value', 0), ...
    'Conditions', did2.build.condition('time', 'Quantity', 1), common{:}, 'ValueKind', 'voltage'), ...
    'did2:build:ruleViolated');
% ... or twice among the covariates along the same dimension, indexing no
% key (or the same one)
verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
    v, 'Dimensions', did2.build.dimension('time', 1), ...
    'Covariates', did2.build.list(did2.build.covariate('time', 0, 'Value', 0), ...
    did2.build.covariate('time', 0, 'Count', 0)), common{:}, 'ValueKind', 'voltage'), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', zeros(1, 2)), 'Dimensions', did2.build.dimension('pair', 2), ...
    'Covariates', did2.build.list(did2.build.covariate('gene', 0, 'Key', 0), ...
    did2.build.covariate('gene', 0, 'Key', 0)), 'KeyIds', {newId()}, ...
    common{:}, 'ValueKind', 'voltage'), 'did2:build:ruleViolated');
% RELAXED (Jess Haley, 2026-11-01, "Yes, relax it", did-schema
% did_v2_data_body_model_plan.md [covariate variable may repeat]): two
% covariates may share a variable when they differ in `along` (a channel x
% channel matrix) ...
did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', zeros(1, 4)), ...
    'Dimensions', did2.build.list(did2.build.dimension('channel', 2), did2.build.dimension('channel', 2)), ...
    'Covariates', did2.build.list(did2.build.covariate('channel', 0, 'Term', {'A', 'B'}), ...
    did2.build.covariate('channel', 1, 'Term', {'A', 'B'})), ...
    'DatumOrder', 'F', common{:}, 'ValueKind', 'voltage');
% ... or in the `key_id` entry they index (the two gene columns of a
% gene-list mapping)
did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', zeros(1, 2)), 'Dimensions', did2.build.dimension('pair', 2), ...
    'Covariates', did2.build.list(did2.build.covariate('gene', 0, 'Key', 0), ...
    did2.build.covariate('gene', 0, 'Key', 1)), 'KeyIds', {newId(), newId()}, ...
    common{:}, 'ValueKind', 'voltage');
% a condition's variable still appears once: never also on a covariate,
% whatever the covariates' axes
verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', zeros(1, 4)), ...
    'Dimensions', did2.build.list(did2.build.dimension('channel', 2), did2.build.dimension('channel', 2)), ...
    'Covariates', did2.build.list(did2.build.covariate('channel', 0, 'Term', {'A', 'B'}), ...
    did2.build.covariate('channel', 1, 'Term', {'A', 'B'})), ...
    'Conditions', did2.build.condition('channel', 'Term', 'A'), ...
    'DatumOrder', 'F', common{:}, 'ValueKind', 'voltage'), 'did2:build:ruleViolated');
% a dimension's term may repeat (a channel x channel matrix), and a
% covariate's variable may be its dimension's term
did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', zeros(1, 4)), ...
    'Dimensions', did2.build.list(did2.build.dimension('channel', 2), did2.build.dimension('channel', 2)), ...
    'Covariates', did2.build.covariate('channel', 0, 'Term', {'A', 'B'}), ...
    'DatumOrder', 'F', common{:}, 'ValueKind', 'voltage');
% inline parameters AND a method_parameters_id: never both, until did-schema
% declares method_shared_and_own (Jess Haley 2026-10-22 [method shared plus
% own]), which allows settings only this run had beside the shared method
if schemaDeclaresRule('interaction', 'method_shared_and_own')
    did2.build.statement('observation', newId(), 'voltage', ...
        v, 'MethodParameters', did2.build.parameter('gain', 'Value', 1), ...
        'MethodParametersId', newId(), common{:}, 'ValueKind', 'voltage');
else
    verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
        v, 'MethodParameters', did2.build.parameter('gain', 'Value', 1), ...
        'MethodParametersId', newId(), common{:}, 'ValueKind', 'voltage'), 'did2:build:ruleViolated');
end
% the same knob twice
verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
    v, 'MethodParameters', did2.build.list(did2.build.parameter('gain', 'Value', 1), ...
    did2.build.parameter('gain', 'Value', 2)), common{:}, 'ValueKind', 'voltage'), 'did2:build:ruleViolated');
% `chunk` belongs to a sampled_body's dimensions only
verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
    v, 'Dimensions', did2.build.dimension('time', 1, 'Chunk', 1), common{:}, 'ValueKind', 'voltage'), ...
    'did2:build:ruleViolated');
% data_type only for plain-array bytes (Jess Haley, 2026-10-21): data_body
% true alone does not need one (the body may be an opaque_body, whose format
% term is the encoding). A bare inline array where the schema declares a cell
% is refused by the type check before any rule is read.
verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
    [0.01 0.02], common{:}, 'ValueKind', 'voltage'), 'did2:build:typeMismatch');
did2.build.statement('observation', newId(), 'voltage', [], ...
    'DataBody', true, common{:}, 'ValueKind', 'voltage');
end

function testValueInlineOrBody(testCase)
% did-schema rule `value_inline_or_body` on `value` (data_body AMENDMENT 5,
% Jess Haley, 2026-10-21; decided, not signed): a value is inline or in data
% bodies, never neither. It replaces the required `value` of nine classes.
if ~valueRuleDeclared()
    assumeFail(testCase, ['the loaded schema''s `value` does not declare ' ...
        '`value_inline_or_body` (did-schema before 697427d)']);
end
sid = testCase.TestData.sid;
common = {'TimeReferenceIds', {newId()}, 'SessionId', sid};
% neither inline nor in bodies: refused
verifyError(testCase, @() did2.build.statement('observation', newId(), ...
    'voltage', [], common{:}, 'ValueKind', 'voltage'), 'did2:build:ruleViolated');
% in bodies, no inline value: builds
doc = did2.build.statement('observation', newId(), 'voltage', [], ...
    'DataBody', true, 'DatumType', did2.build.datumType('int16'), common{:}, 'ValueKind', 'voltage');
verifyEqual(testCase, doc.document_class.class_name, leafSpec('observation', 'voltage'));
% inline: builds
did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), common{:}, 'ValueKind', 'voltage');
% a shared standalone value (value_id): statement.json says the statement's
% own value is then empty (clarification, Jess Haley, 2026-10-21).
did2.build.statement('observation', newId(), 'voltage', [], ...
    'ValueId', newId(), common{:}, 'ValueKind', 'voltage');
end

function testDoseIngredientsMatchTheirEdges(testCase)
% did-schema dose.json (Jess Haley, 2026-10-21 [dose per ingredient]): rule
% `ingredients_match_edges` -- one `value.ingredients` entry per
% `ingredient_id` edge. `ingredient_in_formulation` needs the formulation and
% is left to a batch check, so building a dose never errors on it.
c = did2.schema.cache.shared();
if ~c.hasClass('dose') || ~isfield(c.getClass('dose'), 'rules') ...
        || ~any(strcmp(cellfun(@(r) char(r.name), asCell(c.getClass('dose').rules), ...
            'UniformOutput', false), 'ingredients_match_edges'))
    assumeFail(testCase, 'the loaded schema has no dose ingredients_match_edges rule');
end
sid = testCase.TestData.sid;
apbm = struct('amount_per_body_mass', struct('grams_per_gram', 1e-6, 'source_numeric', 1));
val = struct('volume', did2.build.valueCell('volume', NaN), 'ingredients', apbm);
base = struct('entity_id', newId(), 'time_reference_id', newId(), 'formulation_id', newId());
withEdge = base; withEdge.ingredient_id = {newId()};
doc = did2.build.document('manipulation', ...
    struct('variable', did2.build.term('', 'dose'), 'value', val), ...
    'ValueKind', 'dose', 'SessionId', sid, 'Edges', withEdge);
verifyEqual(testCase, did2.unittest.helpers.valueCell(doc).ingredients(1).amount_per_body_mass.grams_per_gram, 1e-6);
verifyError(testCase, @() did2.build.document('manipulation', ...
    struct('variable', did2.build.term('', 'dose'), 'value', val), ...
    'ValueKind', 'dose', 'SessionId', sid, 'Edges', base), ...
    'did2:build:ruleViolated');
end

function c = asCell(x)
if iscell(x); c = x(:)'; else; c = num2cell(x(:)'); end
end

function testAnUnrecordedAmountIsNaNAndCountsAsStated(testCase)
% Jess Haley, 2026-10-21 (did-schema V_eta_go_forward_class_audit.md): an
% unrecorded amount is written as NaN in its quantity (e.g. a dose's
% volume.liters: NaN), and v2 stores NaN the way v1 does. So a NaN-valued
% dose is a STATED value under value_inline_or_body, and it survives a
% did2.database.sqlitedb write and read (did2.document/toJSON writes the
% literal NaN; plain jsonencode wrote null, which read back as []).
if ~valueRuleDeclared() || ~composes() || ~did2.schema.cache.shared().hasClass('dose')
    assumeFail(testCase, 'the loaded schema has no value rule, no value kinds or no dose');
end
sid = testCase.TestData.sid;
% dose requires the formulation given (dose.json `formulation_id`)
edges = struct('entity_id', newId(), 'time_reference_id', newId(), ...
    'formulation_id', newId());
unknown = struct('volume', did2.build.valueCell('volume', NaN));
doc = did2.build.document('manipulation', ...
    struct('variable', did2.build.term('', 'dose'), 'value', unknown), ...
    'ValueKind', 'dose', 'SessionId', sid, 'Edges', edges);
verifyTrue(testCase, isnan(did2.unittest.helpers.valueCell(doc).volume.liters));
% the rule is in force for dose: an empty value is refused
verifyError(testCase, @() did2.build.document('manipulation', ...
    struct('variable', did2.build.term('', 'dose'), 'value', struct()), ...
    'ValueKind', 'dose', 'SessionId', sid, 'Edges', edges), ...
    'did2:build:ruleViolated');
if isempty(which('mksqlite'))
    return;   % the database half needs mksqlite
end
f = [tempname() '.sqlite'];
db = did2.database.sqlitedb(f);
cleanup = onCleanup(@() closeAndDelete(db, f)); %#ok<NASGU>
d = did2.document(doc);
db.add(d);
back = db.get(d.get('base.id'));
verifyTrue(testCase, isnan(did2.unittest.helpers.valueCell(back).volume.liters), ...
    'the unrecorded amount must read back as NaN, not []');
back.validate();
end

function closeAndDelete(db, f)
try
    db.close();
catch
end
if isfile(f)
    delete(f);
end
end

function testFormulationValuedThroughValueIdSkipsIngredientsOrProduct(testCase)
% A bath is a manipulation valued by its formulation (Jess Haley, 2026-10-21):
% the statement's own `value` is empty and `value_id` names the formulation
% document, which holds the ingredients. `ingredients_or_product` and
% `value_inline_or_body` both pass; without the edge the statement is refused.
sid = testCase.TestData.sid;
common = {'TimeReferenceIds', {newId()}, 'SessionId', sid};
doc = did2.build.statement('manipulation', newId(), 'treatment', [], ...
    'ValueId', newId(), common{:}, 'ValueKind', 'formulation');
verifyTrue(testCase, any(strcmp({doc.depends_on.name}, 'value_id')));
verifyError(testCase, @() did2.build.statement('manipulation', newId(), ...
    'treatment', [], common{:}, 'ValueKind', 'formulation'), 'did2:build:ruleViolated');
end

function testADoseStatesAnAmountPerIngredient(testCase)
% Jess Haley, 2026-10-21 [dose per ingredient] (did-schema dose.json): the
% top-level quantities are the whole formulation; `value.ingredients` holds
% the amount of specific ingredients, one entry per repeated `ingredient_id`
% edge on the dose, same order (rule ingredients_match_edges). Each such
% ingredient must be one of the formulation's (rule ingredient_in_formulation,
% which needs the formulation, so did2.build.checkDoseIngredients checks it).
if ~composes() || ~doseHasIngredients()
    assumeFail(testCase, 'the loaded schema''s dose has no ingredient_id edge');
end
% the substances and the variable are the example's, not registry terms
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
sid = testCase.TestData.sid;
chemA = did2.build.document('chemical', struct('value', struct('substance', ...
    did2.build.term('NCIT:C227', 'alprazolam'))), 'SessionId', sid);
chemB = did2.build.document('chemical', struct('value', struct('substance', ...
    did2.build.term('EFO:0002677', 'saline'))), 'SessionId', sid);
form = did2.build.document('formulation', struct('value', struct('ingredients', ...
    {{struct('concentration', struct('molar', 1e-3, 'source_numeric', 1e-3)), ...
      struct('concentration', struct('molar', 1e-3, 'source_numeric', 1e-3))}})), ...
    'SessionId', sid, 'Edges', struct('ingredient_id', ...
    {{did2.document.idOf(chemA), did2.document.idOf(chemB)}}));
perMass = struct('amount_per_body_mass', struct('grams_per_gram', 1e-6, ...
    'source_numeric', 1));
value = struct('volume', did2.build.valueCell('volume', NaN), ...
    'ingredients', perMass);
doc = did2.build.statement('manipulation', newId(), 'treatment', value, ...
    'TimeReferenceIds', {newId()}, 'SessionId', sid, ...
    'Edges', struct('formulation_id', did2.document.idOf(form), 'ingredient_id', {{did2.document.idOf(chemA)}}), 'ValueKind', 'dose');
v = did2.unittest.helpers.valueCell(doc);   % the dose cell, in either layout
verifyEqual(testCase, v.ingredients(1).amount_per_body_mass.grams_per_gram, 1e-6);
verifyTrue(testCase, isnan(v.volume.liters));
verifyEqual(testCase, sum(strcmp({doc.depends_on.name}, 'ingredient_id')), 1);
did2.build.checkDoseIngredients(doc, form);                  % alprazolam is in it
% one entry, no edge (or two edges, one entry): refused
verifyError(testCase, @() did2.build.statement('manipulation', newId(), ...
    'treatment', value, 'TimeReferenceIds', {newId()}, 'SessionId', sid, ...
    'Edges', struct('formulation_id', did2.document.idOf(form)), 'ValueKind', 'dose'), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.statement('manipulation', newId(), ...
    'treatment', value, 'TimeReferenceIds', {newId()}, 'SessionId', sid, ...
    'Edges', struct('formulation_id', did2.document.idOf(form), 'ingredient_id', ...
    {{did2.document.idOf(chemA), did2.document.idOf(chemB)}}), 'ValueKind', 'dose'), 'did2:build:ruleViolated');
% an ingredient that is not the formulation's: refused by the cross-document check
other = did2.build.statement('manipulation', newId(), 'treatment', value, ...
    'TimeReferenceIds', {newId()}, 'SessionId', sid, ...
    'Edges', struct('formulation_id', did2.document.idOf(form), 'ingredient_id', {{newId()}}), 'ValueKind', 'dose');
verifyError(testCase, @() did2.build.checkDoseIngredients(other, form), ...
    'did2:build:ruleViolated');
end

function tf = doseHasIngredients()
c = did2.schema.cache.shared();
tf = false;
if ~c.hasClass('dose')
    return;
end
s = c.getClass('dose');
d = s.depends_on;
if iscell(d)
    names = cellfun(@(x) char(x.name), d, 'UniformOutput', false);
else
    names = {d.name};
end
tf = any(strcmp(names, 'ingredient_id'));
end

function testTheValidatorRefusesAValueThatIsNowhere(testCase)
% did2.schema.cache.validateDocument enforces the same rule as the builder
% (switch ValueInlineOrBody, armed by default): a value document with no
% inline value, data_body not true and no value_id edge is refused with
% did2:validation:valueNowhere. Built valid (in bodies), then flipped.
if ~valueRuleDeclared()
    assumeFail(testCase, 'the loaded schema''s `value` does not declare `value_inline_or_body`');
end
cache = did2.schema.cache.shared();
sid = testCase.TestData.sid;
common = {'TimeReferenceIds', {newId()}, 'SessionId', sid};
doc = did2.build.statement('observation', newId(), 'voltage', [], ...
    'DataBody', true, 'DatumType', did2.build.datumType('int16'), common{:}, 'ValueKind', 'voltage');
cache.validateDocument(doc);                       % in bodies: valid
bad = doc;
if ~isfield(doc, 'base') && isfield(doc, 'external')
    % a flat document: the flag is `external`, beside the cell (did-schema
    % [data_body flag is external], [external is declared on value, not in
    % the kind cell], Jess Haley; #414)
    bad.external = false;
else
    blk = blockWith(doc, 'data_body');
    bad.(blk).data_body = false;
end
verifyError(testCase, @() cache.validateDocument(bad), 'did2:validation:valueNowhere');
% switched off, the same document validates
prev = did2.schema.cache.strictMode('ValueInlineOrBody', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('ValueInlineOrBody', prev));
cache.validateDocument(bad);
did2.schema.cache.strictMode('ValueInlineOrBody', true);
% a shared value document named through value_id: valid
shared = did2.build.statement('observation', newId(), 'voltage', [], ...
    'ValueId', newId(), common{:}, 'ValueKind', 'voltage');
cache.validateDocument(shared);
end

function b = blockWith(doc, fieldName)
b = '';
names = setdiff(fieldnames(doc), {'document_class', 'depends_on', 'files', 'file'}, 'stable');
for k = 1:numel(names)
    if isstruct(doc.(names{k})) && isscalar(doc.(names{k})) && isfield(doc.(names{k}), fieldName)
        b = names{k};
        return;
    end
end
error('testBuild:noBlock', 'no block holds `%s`', fieldName);
end

function tf = valueRuleDeclared()
tf = false;
c = did2.schema.cache.shared().getClass('value');
if ~isfield(c, 'rules') || isempty(c.rules)
    return;
end
r = c.rules;
if iscell(r)
    names = cellfun(@(x) char(x.name), r, 'UniformOutput', false);
else
    names = {r.name};
end
tf = any(strcmp(names, 'value_inline_or_body'));
end

% ===================== method (did-schema #88, 2026-10-21) ====================

function testStatementWritesOneMethodBlock(testCase)
% DID-schema V_eta_method_plan.md: an interaction's technique and its settings
% are ONE block, `method: {term, parameters}`; `method_parameters` is gone
if ~methodIsABlock()
    return;   % a schema before #88: `method` is a bare term
end
doc = did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), ...
    'Method', 'whole-cell patch clamp', ...
    'MethodParameters', did2.build.list(did2.build.parameter('gain', 'Value', 100), ...
        did2.build.parameter('filter', 'Term', 'bessel')), ...
    'TimeReferenceIds', {newId()}, 'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage');
verifyEqual(testCase, did2.document.blockOf(doc, 'interaction').method.term.name, 'whole-cell patch clamp');
verifyEqual(testCase, numel(did2.document.blockOf(doc, 'interaction').method.parameters), 2);
verifyEqual(testCase, did2.document.blockOf(doc, 'interaction').method.parameters(1).numeric, 100);
verifyFalse(testCase, isfield(did2.document.blockOf(doc, 'interaction'), 'method_parameters'));
% a term alone, and settings alone, are each a block
t = did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'Method', 'refrigeration', ...
    'TimeReferenceIds', {newId()}, 'SessionId', testCase.TestData.sid, 'ValueKind', 'voltage');
verifyEqual(testCase, fieldnames(did2.document.blockOf(t, 'interaction').method), {'term'});
end

function testMethodDocument(testCase)
% the standalone `method` document: the same block, with an id of its own
if ~methodIsABlock()
    return;
end
sid = testCase.TestData.sid;
m = did2.build.method('drifting sinusoidal grating', did2.build.list( ...
        did2.build.parameter('orientation', 'Value', 90, 'Unit', 'degree'), ...
        did2.build.parameter('contrast', 'Value', 1)), ...
    'Name', 'default', 'SoftwareId', newId(), 'SessionId', sid);
verifyEqual(testCase, m.document_class.class_name, 'method');
verifyEqual(testCase, did2.document.blockOf(m, 'method').name, 'default');
verifyEqual(testCase, did2.document.blockOf(m, 'method').term.name, 'drifting sinusoidal grating');
verifyEqual(testCase, numel(did2.document.blockOf(m, 'method').parameters), 2);
verifyTrue(testCase, any(strcmp({m.depends_on.name}, 'software_id')));
% a blank: a term, no settings
b = did2.build.method('blank screen', [], 'SessionId', sid);
verifyFalse(testCase, isfield(did2.document.blockOf(b, 'method'), 'parameters'));
% lineage points at another method
c = did2.build.method([], did2.build.parameter('contrast', 'Value', 0.5), ...
    'ParentId', did2.document.idOf(m), 'SessionId', sid);
verifyEqual(testCase, c.depends_on(strcmp({c.depends_on.name}, 'parent_id')).document_id, did2.document.idOf(m));
% the same knob twice
verifyError(testCase, @() did2.build.method('x', did2.build.list( ...
    did2.build.parameter('gain', 'Value', 1), did2.build.parameter('gain', 'Value', 2)), ...
    'SessionId', sid), 'did2:build:ruleViolated');
% a statement points at it by `method_id`
obs = did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'MethodId', did2.document.idOf(m), ...
    'TimeReferenceIds', {newId()}, 'SessionId', sid, 'ValueKind', 'voltage');
verifyEqual(testCase, obs.depends_on(strcmp({obs.depends_on.name}, 'method_id')).document_id, did2.document.idOf(m));
verifyFalse(testCase, isfield(did2.document.blockOf(obs, 'interaction'), 'method'));
% the option's old name writes the same edge
old = did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'MethodParametersId', did2.document.idOf(m), ...
    'TimeReferenceIds', {newId()}, 'SessionId', sid, 'ValueKind', 'voltage');
verifyTrue(testCase, any(strcmp({old.depends_on.name}, 'method_id')));
verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'MethodId', did2.document.idOf(m), ...
    'MethodParametersId', did2.document.idOf(m), 'TimeReferenceIds', {newId()}, 'SessionId', sid, 'ValueKind', 'voltage'), ...
    'did2:build:badOption');
end

function testInlineMethodOrMethodIdNeverBoth(testCase)
% "A statement carries the inline `method` block OR this edge, NEVER BOTH"
% (team 2026-08-09) -- on #88 the inline term alone counts. did-schema's rule
% method_shared_and_own (Jess Haley 2026-10-22 [method shared plus own])
% replaces it: beside `method_id` an inline block may ADD settings, with an
% empty term. An inline TERM beside method_id is refused either way.
if ~methodIsABlock()
    return;
end
common = {'TimeReferenceIds', {newId()}, 'SessionId', testCase.TestData.sid};
v = did2.build.valueCell('voltage', 0.01);
verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
    v, 'Method', 'refrigeration', 'MethodId', newId(), common{:}, 'ValueKind', 'voltage'), 'did2:build:ruleViolated');
if schemaDeclaresRule('interaction', 'method_shared_and_own')
    doc = did2.build.statement('observation', newId(), 'voltage', ...
        v, 'MethodParameters', did2.build.parameter('gain', 'Value', 1), ...
        'MethodId', newId(), common{:}, 'ValueKind', 'voltage');
    verifyEqual(testCase, did2.document.blockOf(doc, 'interaction').method.parameters.variable.name, 'gain');
    verifyTrue(testCase, any(strcmp({doc.depends_on.name}, 'method_id')));
else
    verifyError(testCase, @() did2.build.statement('observation', newId(), 'voltage', ...
        v, 'MethodParameters', did2.build.parameter('gain', 'Value', 1), ...
        'MethodId', newId(), common{:}, 'ValueKind', 'voltage'), 'did2:build:ruleViolated');
end
end

function tf = schemaDeclaresRule(className, ruleName)
% true when the loaded schema's CLASSNAME declares RULENAME in its `rules`
c = did2.schema.cache.shared();
tf = false;
if ~c.hasClass(className)
    return;
end
s = c.getClass(className);
if ~isfield(s, 'rules') || isempty(s.rules)
    return;
end
r = s.rules;
if isstruct(r); r = num2cell(r); end
tf = any(cellfun(@(x) strcmp(char(x.name), ruleName), r));
end

function testRelationMethodIsTheSameBlock(testCase)
if ~methodIsABlock()
    return;
end
rel = did2.build.directedRelation(newId(), newId(), did2.build.term('', 'part_of'), ...
    'Method', 'image registration', ...
    'MethodParameters', did2.build.parameter('threshold', 'Value', 0.5), ...
    'SessionId', testCase.TestData.sid);
verifyEqual(testCase, did2.document.blockOf(rel, 'relation').method.term.name, 'image registration');
verifyEqual(testCase, did2.document.blockOf(rel, 'relation').method.parameters.numeric, 0.5);
u = did2.build.undirectedRelation({newId(), newId()}, did2.build.term('', 'same_as'), ...
    'Method', 'manual curation', 'SessionId', testCase.TestData.sid);
verifyEqual(testCase, did2.document.blockOf(u, 'relation').method.term.name, 'manual curation');
end

function tf = methodIsABlock()
% did-schema #88: the standalone class is `method` and carries `parameters`
c = did2.schema.cache.shared();
tf = false;
if c.hasClass('method')
    own = c.ownFields('method');
    tf = any(cellfun(@(d) strcmp(char(d.name), 'parameters'), own));
end
end

% ===================== value kinds (2026-10-08) ===============================

function testAValueKindIsListedAfterTheDirection(testCase)
% did-schema V_eta_entity_composition_plan.md sec. 1: a temperature reading is an
% `observation` whose superclasses list `temperature`'s chain after its own
if ~composes()
    return;   % a schema built before the composition has the join leaves
end
sid = testCase.TestData.sid;
v = did2.build.valueCell('temperature', 21.6);
c = did2.schema.cache.shared();
ent = 'entity_id';
% A: an OLD-VINTAGE caller's joined name, which the builder still reads as the
% direction + kind (resolveLeaf); nothing in src writes it (testNoOldLeafNames).
a = did2.build.statement('temperature_observation', newId(), 'ambient temperature', v, ... % OLD-VINTAGE-INPUT
    'TimeReferenceIds', {newId()}, 'SessionId', sid);
b = did2.build.document('observation', ...
    struct('variable', did2.build.term('', 'ambient temperature'), 'value', v), ...
    'ValueKind', 'temperature', 'SessionId', sid, ...
    'Edges', struct(ent, newId(), 'time_reference_id', newId()));
for doc = {a, b}
    d = doc{1};
    verifyEqual(testCase, d.document_class.class_name, 'observation');
    verifyEqual(testCase, {d.document_class.superclasses.class_name}, ...
        c.documentAncestors('observation', 'temperature'));
    verifyTrue(testCase, isfield(d, 'temperature'));
    verifyEqual(testCase, did2.unittest.helpers.valueCell(d).celsius, 21.6);
end
% a direction given no kind, or a kind on a class that takes none
verifyError(testCase, @() did2.build.document('observation', ...
    struct('variable', 'x'), 'SessionId', sid, ...
    'Edges', struct(ent, newId(), 'time_reference_id', newId())), ...
    'did2:build:missingValueKind');
[cls, fields] = subjectSpec('m1');
verifyError(testCase, @() did2.build.document(cls, fields, 'SessionId', sid, ...
    'ValueKind', 'temperature'), 'did2:build:missingValueKind');
end

function testTheValidatorChecksTheValueKind(testCase)
if ~composes()
    return;
end
sid = testCase.TestData.sid;
c = did2.schema.cache.shared();
doc = did2.build.statement('observation', newId(), 'ambient temperature', ...
    did2.build.valueCell('temperature', 21.6), 'TimeReferenceIds', {newId()}, ...
    'SessionId', sid, 'ValueKind', 'temperature');
c.validateDocument(doc);   % the built document is valid
% no kind listed
bad = doc;
own = c.superclasses('observation');
bad.document_class.superclasses = bad.document_class.superclasses(1:numel(own));
verifyError(testCase, @() c.validateDocument(bad), 'did2:validation:missingValueKind');
% a listed name that is not a value
bad = doc;
bad.document_class.superclasses(numel(own) + 1).class_name = 'session_in_a_dataset';
verifyError(testCase, @() c.validateDocument(bad), 'did2:validation:badValueKind');
% the kind's own block must be there
bad = rmfield(doc, 'temperature');
verifyError(testCase, @() c.validateDocument(bad), 'did2:validation:missingClassBlock');
% a named calculator carries its kind in its own chain, so it takes none
verifyEqual(testCase, c.documentAncestors('tuning_curve_calculation', ''), ...
    c.superclasses('tuning_curve_calculation'));
end

% ===================== bodies ==============================================

function testSampledBody(testCase)
sid = testCase.TestData.sid;
dims = did2.build.list(did2.build.dimension('time', 100, 'Chunk', 50), ...
    did2.build.dimension('channel', 2));
covs = did2.build.list( ...
    did2.build.covariate('time', 0, 'Unit', 'second', 'Origin', 0, 'Spacing', 0.01), ...
    did2.build.covariate('channel', 1, 'Term', {'A1', 'A2'}));
body = did2.build.sampledBody(newId(), dims, 'Covariates', covs, 'DatumOrder', 'F', ...
    'ByteOrder', 'little', 'Chunks', 2, 'SessionId', sid);
% the dimensions may also be given by name
same = did2.build.sampledBody(newId(), 'Dimensions', dims, 'Covariates', covs, ...
    'DatumOrder', 'F', 'ByteOrder', 'little', 'Chunks', 2, 'SessionId', sid);
verifyEqual(testCase, did2.document.blockOf(same, 'data'), did2.document.blockOf(body, 'data'));
verifyError(testCase, @() did2.build.sampledBody(newId(), dims, 'Dimensions', dims, ...
    'DatumOrder', 'F', 'SessionId', sid), 'did2:build:ambiguousField');
verifyEqual(testCase, body.document_class.class_name, 'sampled_body');
verifyEqual(testCase, body.files.file_list, {'body_data_0', 'body_data_1'});
% `datum_order` sits on the block the schema declares it on: `data`, beside
% `dimensions` (`keys` before AMENDMENT 6), since did-schema #88 (D-5);
% `sampled_body` before. The other block
% does not carry it. Both shapes: testBuildDatumOrder.
where = did2.schema.cache.shared().datumOrderBlock();
verifyNotEmpty(testCase, where, 'the loaded schema declares datum_order nowhere');
verifyEqual(testCase, did2.document.blockOf(body, where).datum_order, 'F');
other = setdiff({'data', 'sampled_body'}, {where});
verifyFalse(testCase, isfield(body.(other{1}), 'datum_order'), ...
    sprintf('datum_order is declared on `%s`, so `%s` must not carry it', where, other{1}));
verifyEqual(testCase, numel(did2.document.blockOf(body, 'data').dimensions), 2);
verifyEqual(testCase, numel(did2.document.blockOf(body, 'data').covariates), 2);
verifyEqual(testCase, [did2.document.blockOf(body, 'data').covariates.along], [0 1]);
verifyFalse(testCase, isfield(did2.document.blockOf(body, 'data'), 'keys') || isfield(did2.document.blockOf(body, 'data'), 'complete'));
end

function testSampledBodyChecks(testCase)
sid = testCase.TestData.sid;
twoKeys = did2.build.list(did2.build.dimension('time', 2), did2.build.dimension('channel', 1));
verifyError(testCase, @() did2.build.sampledBody(newId(), twoKeys, 'SessionId', sid), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.sampledBody(newId(), [], 'SessionId', sid), ...
    'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.sampledBody(newId(), twoKeys, 'DatumOrder', 'X', ...
    'SessionId', sid), 'did2:build:notInEnum');
verifyError(testCase, @() did2.build.sampledBody(newId(), twoKeys, 'DatumOrder', 'C', ...
    'Files', {'data.bin'}, 'SessionId', sid), 'did2:build:unknownFile');
end

function testOpaqueBody(testCase)
% `format` is an ontology term (lightsheet point 4, did-schema 877bbde): a bare
% CURIE is the node, and a known one gets its name.
body = did2.build.opaqueBody(newId(), 'EDAM:format_3591', 'HashAlgorithm', 'MD5', ...
    'ContentHash', 'd41d8cd98f00b204e9800998ecf8427e', 'SessionId', testCase.TestData.sid);
verifyEqual(testCase, did2.document.blockOf(body, 'data_body').format.node, 'EDAM:format_3591');
verifyEqual(testCase, did2.document.blockOf(body, 'data_body').format.name, 'TIFF');
body = did2.build.opaqueBody(newId(), struct('node', 'EDAM:format_3508', 'name', 'PDF'), ...
    'SessionId', testCase.TestData.sid);
verifyEqual(testCase, did2.document.blockOf(body, 'data_body').format.node, 'EDAM:format_3508');
verifyEqual(testCase, did2.document.blockOf(body, 'data_body').format.name, 'PDF');
body = did2.build.opaqueBody(newId(), 'EDAM:format_9999', 'SessionId', testCase.TestData.sid);
verifyEqual(testCase, did2.document.blockOf(body, 'data_body').format.node, 'EDAM:format_9999');
verifyTrue(testCase, ~isfield(did2.document.blockOf(body, 'data_body').format, 'name') || isempty(did2.document.blockOf(body, 'data_body').format.name), ...
    'an unknown CURIE keeps no name');
verifyEqual(testCase, body.files.file_list, {'body_data_0'});
verifyError(testCase, @() did2.build.opaqueBody(newId(), '', 'SessionId', testCase.TestData.sid), ...
    'did2:build:missingField');
% optional: the array as the format presents it (dimensions + covariates)
body = did2.build.opaqueBody(newId(), 'EDAM:format_3591', ...
    'Dimensions', did2.build.list(did2.build.dimension('y', 4), did2.build.dimension('x', 5)), ...
    'Covariates', did2.build.covariate('x', 1, 'Origin', 0, 'Spacing', 1), ...
    'DatumOrder', 'C', 'SessionId', testCase.TestData.sid);
verifyEqual(testCase, numel(did2.document.blockOf(body, 'data').dimensions), 2);
verifyEqual(testCase, did2.document.blockOf(body, 'data').covariates.along, 1);
verifyError(testCase, @() did2.build.opaqueBody(newId(), 'EDAM:format_3591', ...
    'Dimensions', did2.build.dimension('y', 4, 'Chunk', 2), 'SessionId', testCase.TestData.sid), ...
    'did2:build:ruleViolated');
end

function testBodiesKeepAGivenIdAndMintOneOtherwise(testCase)
% Lightsheet point 11: a body can keep the id of the source document it
% migrates from ('Id', as did2.build.document's); '' mints a new one.
sid = testCase.TestData.sid;
keys = did2.build.dimension('time', 10);
id = newId();
body = did2.build.sampledBody(newId(), keys, 'SessionId', sid, 'Id', id);
verifyEqual(testCase, did2.document.idOf(body), id);
body = did2.build.opaqueBody(newId(), 'EDAM:format_3591', 'SessionId', sid, 'Id', id);
verifyEqual(testCase, did2.document.idOf(body), id);
a = did2.build.sampledBody(newId(), keys, 'SessionId', sid);
b = did2.build.opaqueBody(newId(), 'EDAM:format_3591', 'SessionId', sid);
verifyNotEmpty(testCase, did2.document.idOf(a));
verifyNotEmpty(testCase, did2.document.idOf(b));
verifyNotEqual(testCase, did2.document.idOf(a), id);
verifyNotEqual(testCase, did2.document.idOf(b), id);
end

% ===================== time references =====================================

function testRelativeTimeReference(testCase)
sid = testCase.TestData.sid;
if did2.convert.timeModel()
    % [old time classes retire as the new value lands] (Jess Haley, 2026-12-02): on a
    % schema that declares the time model (did-schema #449) the class is retired: its builder
    % refuses, and the same facts are the one class's ([time fields are value
    % start and end]; [interval ends are inclusive]: no duration is stored, so
    % 12.5 s for 2 s ends at 14.5 s; [time readings have no clock term]: the
    % device clock is the origin epoch and owner, read back by
    % testBuildTimeModelReadBoth's view tests). The source unit and value of
    % a cell are not part of the time model's cells (not decided).
    verifyError(testCase, @() did2.build.relativeTimeReference(newId(), 'Clock', ...
        'dev_local_time', 'Start', 12.5, 'Duration', 2, 'SessionId', sid), ...
        'did2:schema:missingClass');
    ep = newId();
    t = did2.build.timeReference('Frame', ep, 'Origin', ep, 'ClockOwner', newId(), ...
        'StartSeconds', 12.5, 'EndSeconds', 14.5, ...
        'OriginRelation', did2.convert.originRelation(), 'SessionId', sid);
    verifyEqual(testCase, t.time_reference.value.start.seconds, 12.5);
    verifyEqual(testCase, t.time_reference.value.end.seconds, 14.5);
    verifyEqual(testCase, t.time_reference.origin_relation.node, 'RO:0002092');
    % "during the session": a frame and its relation, no reading
    during = did2.build.timeReference('Frame', newId(), ...
        'OriginRelation', did2.convert.originRelation(), 'SessionId', sid);
    verifyEqual(testCase, during.time_reference.origin_relation.node, 'RO:0002092');
    verifyFalse(testCase, isfield(during.time_reference, 'value') ...
        && isfield(during.time_reference.value, 'start'));
    return;
end
ref = did2.build.relativeTimeReference(newId(), 'Clock', 'dev_local_time', ...
    'Start', 12.5, 'StartSourceValue', 12500, ...
    'StartSourceUnit', sourceUnit('om:millisecond-Time', 'millisecond', 'ms'), ...
    'Duration', 2, 'SessionId', sid);
did2.unittest.helpers.verifyClock(testCase, ref.relative_time_reference.value.clock, 'dev_local_time');   % by node [clock terms get nodes]
verifyEqual(testCase, ref.relative_time_reference.value.start.seconds, 12.5);
verifyEqual(testCase, ref.relative_time_reference.value.duration.seconds, 2);
during = did2.build.relativeTimeReference(newId(), 'Relation', 'intervalDuring', 'SessionId', sid);
verifyEqual(testCase, during.relative_time_reference.value.relation.node, 'time:intervalDuring', ...
    'a name that exactly matches the bound value set is completed with its node');
verifyFalse(testCase, isfield(during.relative_time_reference.value, 'start'));
end

function testRelativeTimeReferenceRules(testCase)
sid = testCase.TestData.sid;
if did2.convert.timeModel()
    % [old time classes retire as the new value lands] (Jess Haley, 2026-12-02): on a
    % schema that declares the time model (did-schema #449) the class is retired; the rules
    % that remain are the time model's ([time combinations refused by rule]):
    % an end before its start, a date with an origin, and (#584) a frame with
    % no origin_relation. clock_with_start has no clock to name ([time
    % readings have no clock term]). The full set: testBuildTimeRules.
    verifyError(testCase, @() did2.build.relativeTimeReference(newId(), 'Start', 1, ...
        'SessionId', sid), 'did2:schema:missingClass');
    w = did2.convert.originRelation();
    verifyError(testCase, @() did2.build.timeReference('Frame', newId(), 'StartSeconds', 10, ...
        'EndSeconds', 5, 'OriginRelation', w, 'SessionId', sid), 'did2:build:ruleViolated');
    verifyError(testCase, @() did2.build.timeReference('Frame', newId(), 'Origin', newId(), ...
        'StartDatetime', '2024-03-01T09:00:00Z', 'OriginRelation', w, 'SessionId', sid), ...
        'did2:build:ruleViolated');
    verifyError(testCase, @() did2.build.timeReference('Frame', newId(), 'StartSeconds', 1, ...
        'SessionId', sid), 'did2:build:ruleViolated');
    return;
end
verifyError(testCase, @() did2.build.relativeTimeReference(newId(), 'Start', 1, ...
    'SessionId', sid), 'did2:build:ruleViolated');       % clock_with_start
verifyError(testCase, @() did2.build.relativeTimeReference(newId(), 'SessionId', sid), ...
    'did2:build:missingField');                          % no time at all
verifyError(testCase, @() did2.build.relativeTimeReference(newId(), 'Clock', 'utc', ...
    'Duration', 1, 'SessionId', sid), 'did2:build:ruleViolated');
end

function testAbsoluteTimeReference(testCase)
sid = testCase.TestData.sid;
if did2.convert.timeModel()
    % [old time classes retire as the new value lands] (Jess Haley, 2026-12-02): on a
    % schema that declares the time model (did-schema #449) the class is retired: its builder
    % refuses, and the instant is a date reading of the one class ([a date
    % reading is an ISO date-time, zone only when known]; an hour from 09:00Z
    % ends at 10:00Z, [interval ends are inclusive]); a bare date-time has no
    % frame and no origin_relation ([a bare date-time has no frame and no
    % origin relation]). A text that is no date is not read as one.
    verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
        'SessionId', sid), 'did2:schema:missingClass');
    t = did2.build.timeReference('StartDatetime', '2024-03-01T09:00:00.000Z', ...
        'EndDatetime', '2024-03-01T10:00:00.000Z', 'SessionId', sid);
    verifyEqual(testCase, t.time_reference.value.start.datetime, '2024-03-01T09:00:00.000Z');
    verifyEqual(testCase, t.time_reference.value.end.datetime, '2024-03-01T10:00:00.000Z');
    verifyFalse(testCase, did2.build.datetimeReading('1 March 2024').ok);
    return;
end
ref = did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
    'SourceValue', '1 Mar 2024 10:00', 'SourceTimezone', 'Europe/Berlin', ...
    'Duration', 3600, 'SessionId', sid);
verifyEqual(testCase, did2.document.blockOf(ref, 'absolute_time_reference').value.start.utc, '2024-03-01T09:00:00.000Z');
verifyEqual(testCase, did2.document.blockOf(ref, 'absolute_time_reference').value.duration.seconds, 3600);
verifyError(testCase, @() did2.build.absoluteTimeReference('1 March 2024', 'SessionId', sid), ...
    'did2:build:typeMismatch');
end

function testTimeReferenceEnd(testCase)
% An end is its own fact with its own precision (did-schema: `value.end` on
% both time references): an approximate start with an exact end.
sid = testCase.TestData.sid;
if did2.convert.timeModel()
    % [old time classes retire as the new value lands] (Jess Haley, 2026-12-02): on a
    % schema that declares the time model (did-schema #449) the class is retired: an end is
    % the one class's `value.end` ([time fields are value start and end]), of
    % the start's kind; a cell's own `approximate` and the source end text
    % are not part of the time model's cells (not decided), so a cell naming
    % one is refused, never dropped.
    verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
        'End', '2024-03-01T10:00:00.000Z', 'SessionId', sid), 'did2:schema:missingClass');
    w = did2.convert.originRelation();
    rel = did2.build.timeReference('Frame', newId(), 'StartSeconds', 10, 'EndSeconds', 70, ...
        'OriginRelation', w, 'SessionId', sid);
    verifyEqual(testCase, rel.time_reference.value.end.seconds, 70);
    if any(strcmp(did2.build.timeSlots('datetime'), 'approximate'))
        % [a time's start and end are time or datetime cells] (Jess Haley,
        % 2026-12-03; did-schema #449 at 0e44ba95 and later): each end is a
        % `datetime` cell with its own `approximate` and `source_value`, so an
        % approximate start beside an exact end is written, end by end
        % (testBuildTimeCells has the rest)
        t = did2.build.timeReference('StartDatetime', '2024-03-01T09:00:00.000Z', ...
            'StartApproximate', true, 'EndDatetime', '2024-03-01T10:00:00.000Z', ...
            'EndSourceValue', '1 Mar 2024 11:00', 'SessionId', sid);
        verifyTrue(testCase, t.time_reference.value.start.approximate);
        verifyEqual(testCase, t.time_reference.value.end.source_value, '1 Mar 2024 11:00');
        verifyFalse(testCase, isfield(t.time_reference.value.end, 'approximate') ...
            && isequal(t.time_reference.value.end.approximate, true), 'the end is exact');
    else
        verifyError(testCase, @() did2.build.document('time_reference', struct('value', ...
            struct('start', struct('datetime', '2024-03-01T09:00:00.000Z', 'approximate', true))), ...
            'SessionId', sid), 'did2:build:unknownField');
    end
    return;
end
ref = did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', 'Approximate', true, ...
    'End', '2024-03-01T10:00:00.000Z', 'Duration', 3600, 'DurationApproximate', true, ...
    'SessionId', sid);
v = did2.document.blockOf(ref, 'absolute_time_reference').value;
verifyTrue(testCase, v.start.approximate);
verifyEqual(testCase, v.end.utc, '2024-03-01T10:00:00.000Z');
verifyFalse(testCase, isfield(v.end, 'approximate'), 'the end is exact');
old = did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
    'SourceEnd', '1 Mar 2024 11:00', 'SessionId', sid);
verifyEqual(testCase, did2.document.blockOf(old, 'absolute_time_reference').value.end.source_value, '1 Mar 2024 11:00', ...
    '''SourceEnd'' keeps working: it fills end.source_value');
rel = did2.build.relativeTimeReference(newId(), 'Clock', 'dev_local_time', ...
    'Start', 10, 'StartApproximate', true, 'End', 70, 'SessionId', sid);
verifyEqual(testCase, did2.document.blockOf(rel, 'relative_time_reference').value.end.seconds, 70);
end

function testTimeReferenceEndRules(testCase)
% end_consistent: not before the start, and agreeing with a duration
sid = testCase.TestData.sid;
if did2.convert.timeModel()
    % [old time classes retire as the new value lands] (Jess Haley, 2026-12-02): on a
    % schema that declares the time model (did-schema #449) the class is retired; no duration
    % is stored ([interval ends are inclusive]), so the rule left is the end
    % not before its start, for dates and for seconds
    % (reading_end_not_before_start; the full set: testBuildTimeRules).
    verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
        'End', '2024-03-01T08:00:00.000Z', 'SessionId', sid), 'did2:schema:missingClass');
    verifyError(testCase, @() did2.build.timeReference('StartDatetime', '2024-03-01T09:00:00.000Z', ...
        'EndDatetime', '2024-03-01T08:00:00.000Z', 'SessionId', sid), 'did2:build:ruleViolated');
    verifyError(testCase, @() did2.build.timeReference('Frame', newId(), 'StartSeconds', 10, ...
        'EndSeconds', 5, 'OriginRelation', did2.convert.originRelation(), 'SessionId', sid), ...
        'did2:build:ruleViolated');
    return;
end
verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
    'End', '2024-03-01T08:00:00.000Z', 'SessionId', sid), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
    'End', '2024-03-01T10:00:00.000Z', 'Duration', 60, 'SessionId', sid), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.relativeTimeReference(newId(), 'Clock', 'utc', ...
    'Start', 10, 'End', 5, 'SessionId', sid), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.relativeTimeReference(newId(), 'Clock', 'utc', ...
    'End', 5, 'SessionId', sid), 'did2:build:ruleViolated');           % end without start
verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
    'End', 'tomorrow', 'SessionId', sid), 'did2:build:typeMismatch');
end

function testTolerance(testCase)
% CHANGE 7: a value may state a bound [minus plus] in its canonical unit --
% asymmetric (a transfer read off the video after it: 300 s earlier, 0 later).
sid = testCase.TestData.sid;
timeModel = did2.convert.timeModel();
if timeModel
    % [old time classes retire as the new value lands] (Jess Haley, 2026-12-02):
    % on a schema that declares the time model (did-schema #449) the two
    % classes are retired, and a time's cells hold `seconds` or `datetime`
    % (+ `zone`) only ([time fields are value start and end]): a per-cell
    % bound on a time is not part of them (not decided), so a cell naming one
    % is refused, never dropped. The timeline's precision stays
    % `clock_tolerance` ([time readings have no clock term]).
    verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
        'Tolerance', [300 0], 'SessionId', sid), 'did2:schema:missingClass');
    if any(strcmp(did2.build.timeSlots('seconds'), 'tolerance'))
        % [a time's start and end are time or datetime cells] (Jess Haley,
        % 2026-12-03): a `time` cell carries its own bound, as v1's did; the
        % 'StartTolerance' / 'EndTolerance' options write it
        % (testBuildTimeCells has the rest)
        t = did2.build.timeReference('Frame', newId(), 'StartSeconds', 10, ...
            'StartTolerance', [300 0], 'EndSeconds', 20, 'EndTolerance', [0 0], ...
            'OriginRelation', did2.convert.originRelation(), 'SessionId', sid);
        v = t.time_reference.value;
        verifyEqual(testCase, v.start.tolerance, struct('minus', 300, 'plus', 0));
        verifyTrue(testCase, v.start.approximate, 'a non-zero bound sets approximate');
        verifyEqual(testCase, v.end.tolerance, struct('minus', 0, 'plus', 0));
        verifyFalse(testCase, isfield(v.end, 'approximate') && isequal(v.end.approximate, true), ...
            '[0 0] states exact; not approximate');
    else
        verifyError(testCase, @() did2.build.document('time_reference', struct('value', ...
            struct('start', struct('seconds', 10, 'tolerance', struct('minus', 60, 'plus', 60)))), ...
            'SessionId', sid), 'did2:build:unknownField');
    end
    t = did2.build.timeReference('StartDatetime', '2024-03-01T09:00:00.000Z', ...
        'ClockTolerance', 5, 'SessionId', sid);
    verifyEqual(testCase, t.time_reference.clock_tolerance.seconds, 5);
else
    ref = did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
        'Tolerance', [300 0], 'End', '2024-03-01T10:00:00.000Z', 'EndTolerance', [0 0], ...
        'SessionId', sid);
    v = did2.document.blockOf(ref, 'absolute_time_reference').value;
    verifyEqual(testCase, v.start.tolerance, struct('minus', 300, 'plus', 0));
    verifyTrue(testCase, v.start.approximate, 'a non-zero bound sets approximate');
    verifyEqual(testCase, v.end.tolerance, struct('minus', 0, 'plus', 0));
    verifyFalse(testCase, isfield(v.end, 'approximate'), '[0 0] states exact; not approximate');
    rel = did2.build.relativeTimeReference(newId(), 'Clock', 'dev_local_time', ...
        'Start', 10, 'StartTolerance', [60 60], 'StartApproximate', false, 'SessionId', sid);
    s = did2.document.blockOf(rel, 'relative_time_reference').value.start;
    verifyEqual(testCase, s.tolerance, struct('minus', 60, 'plus', 60));
    verifyFalse(testCase, s.approximate, 'an explicit Approximate is kept');
end
% one row per cell is the old numeric shape; the new shape's series has one
% tolerance ([one shape for measured numbers], plan section 8, answer 4)
oldMass = @() did2.build.valueCell('mass', [1.5 2.5], 'Tolerance', [0.05 0.05; 0 0.1], 'Shape', 'old');
if did2.unittest.helpers.oldValueCellShapeDeclared()
    c = oldMass();
    verifyEqual(testCase, c(2).tolerance, struct('minus', 0, 'plus', 0.1), 'one row per cell');
else
    % did-schema without the old value-cell shape (#346): refused
    verifyError(testCase, oldMass, 'did2:build:unknownField');
end
verifyError(testCase, @() did2.build.valueCell('mass', [1.5 2.5], 'Tolerance', [0.05 0.05; 0 0.1]), ...
    'did2:build:sizeMismatch');
c = did2.build.valueCell('mass', [1.5 2.5], 'Tolerance', [0.05 0.05]);
verifyEqual(testCase, c.tolerance, struct('minus', 0.05, 'plus', 0.05), 'one for the series');
if ~timeModel
    verifyFalse(testCase, isfield(did2.document.blockOf(rel, 'relative_time_reference').value, 'duration'));
    verifyError(testCase, @() did2.build.absoluteTimeReference('2024-03-01T09:00:00.000Z', ...
        'Tolerance', [-1 0], 'SessionId', sid), 'did2:build:badTolerance');
    verifyError(testCase, @() did2.build.relativeTimeReference(newId(), 'Clock', 'utc', ...
        'Start', 1, 'DurationTolerance', [1 1], 'SessionId', sid), 'did2:build:ruleViolated');
end
% CHANGE 7 amendment 1: counts, scores and dates take a bound too, in their own unit
n = did2.build.valueCell('count', 50, 'Tolerance', [5 5]);
verifyEqual(testCase, n.tolerance, struct('minus', 5, 'plus', 5), 'about 50, give or take 5');
verifyTrue(testCase, n.approximate);
end

% ===================== relations ===========================================

function testCoordinateSystemDimensionsAreNotAmendment6s(testCase)
% coordinate_system has its own list of axes ({axis, positive_direction,
% spacing}); the AMENDMENT 6 checks read only the `data` and
% `acquisition_epoch` blocks (NDI #1021 v2 import stages, run 39739660924:
% 'Unrecognized field name "n"' from the Haley geometry import). The list is
% `axes` and the point `reference_point` since Jess Haley 2026-10-22
% [coordinate system names] (`dimensions` / `origin` until then).
step = did2.build.valueCell('length', 1e-5);
c = did2.schema.cache.shared();
own = cellfun(@(d) char(d.name), c.ownFields('coordinate_system'), 'UniformOutput', false);
if any(strcmp(own, 'axes'))
    listName = 'axes'; pointName = 'reference_point';
else
    listName = 'dimensions'; pointName = 'origin';
end
cs = did2.build.document('coordinate_system', struct( ...
    pointName, did2.build.term('', 'image upper-left corner'), ...
    listName, did2.build.list( ...
        struct('axis', did2.build.term('', 'x-axis'), ...
            'positive_direction', did2.build.term('', 'image right'), 'spacing', step))), ...
    'SessionId', testCase.TestData.sid, 'Edges', struct('referent_id', newId()));
verifyEqual(testCase, numel(did2.document.blockOf(cs, 'coordinate_system').(listName)), 1);
end

function testDirectedRelation(testCase)
child = newId(); parent = newId();
rel = did2.build.directedRelation(child, parent, did2.build.term('', 'part_of'), ...
    'Order', 2, 'SessionId', testCase.TestData.sid);
names = {rel.depends_on.name};
verifyEqual(testCase, rel.depends_on(strcmp(names, 'child_id')).document_id, child);
verifyEqual(testCase, rel.depends_on(strcmp(names, 'parent_id')).document_id, parent);
verifyEqual(testCase, did2.document.blockOf(rel, 'directed_relation').order, 2);
% did-schema T20 renamed `sequence` to `order`; only `order` is emitted
verifyFalse(testCase, isfield(did2.document.blockOf(rel, 'directed_relation'), 'sequence'));
% prefixes match case-insensitively (CURIE_lookups_meta.json); the schema writes
% them lowercase since 2026-10-08, `BFO:` before
verifyEqual(testCase, lower(did2.document.blockOf(rel, 'directed_relation').relation.node), 'bfo:0000050', ...
    'part_of is completed from the bound relation value set');
end

function testRelationOrderCountsFromZeroAndMinusOneIsUnordered(testCase)
% Jess Haley, 2026-10-21 [author order from 0]: 0 is a real position, so an
% unordered relation writes -1 (did-schema: `order` blank/default -1, as
% `positions_from`), never 0.
child = newId(); parent = newId();
first = did2.build.directedRelation(child, parent, did2.build.term('', 'part_of'), ...
    'Order', 0, 'SessionId', testCase.TestData.sid);
verifyEqual(testCase, did2.document.blockOf(first, 'directed_relation').order, 0);
none = did2.build.directedRelation(child, parent, did2.build.term('', 'part_of'), ...
    'SessionId', testCase.TestData.sid);
verifyEqual(testCase, did2.document.blockOf(none, 'directed_relation').order, -1);
verifyError(testCase, @() did2.build.directedRelation(child, parent, ...
    did2.build.term('', 'part_of'), 'Order', -1, 'SessionId', testCase.TestData.sid), ...
    'did2:build:badOption');
end

function testUndirectedRelationNeedsTwoEntities(testCase)
% the ends are written as `relatum_id` edges (did-schema [undirected ends are
% relata], Jess Haley 2026-11-01) and read back by did2.build.relatumIds
sid = testCase.TestData.sid;
ends = {newId(), newId()};
rel = did2.build.undirectedRelation(ends, did2.build.term('', 'same_as'), ...
    'SessionId', sid);
verifyEqual(testCase, sum(strcmp({rel.depends_on.name}, 'relatum_id')), 2);
verifyEqual(testCase, did2.build.relatumIds(rel), ends);
verifyError(testCase, @() did2.build.undirectedRelation({newId()}, ...
    did2.build.term('', 'same_as'), 'SessionId', sid), 'did2:build:missingEdge');
end

function testUndirectedRelationWritesRelatumIdOnly(testCase)
% Jess Haley 2026-11-01 [undirected ends are relata] (did-schema
% did_v2_go_forward_class_audit.md): `undirected_relation.entity_id` became
% `relatum_id`; the code read both names, then the schema renamed it, and now
% the code drops `entity_id`. The schema in use declares `relatum_id` and not
% `entity_id`; the builder writes `relatum_id` only.
s = did2.schema.cache.shared().getClass('undirected_relation');
deps = s.depends_on;
if isstruct(deps), deps = num2cell(deps); end
declared = cellfun(@(d) char(d.name), deps, 'UniformOutput', false);
verifyTrue(testCase, any(strcmp(declared, 'relatum_id')), ...
    'the schema in use does not declare relatum_id');
verifyFalse(testCase, any(strcmp(declared, 'entity_id')), ...
    'the schema in use still declares entity_id on undirected_relation');
ends = {newId(), newId()};
rel = did2.build.undirectedRelation(ends, did2.build.term('', 'same_as'), ...
    'SessionId', testCase.TestData.sid);
names = {rel.depends_on.name};
verifyEqual(testCase, sum(strcmp(names, 'relatum_id')), 2);
verifyFalse(testCase, any(strcmp(names, 'entity_id')));
verifyEqual(testCase, did2.build.relatumIds(rel), ends);
end

function testRelatumIdsReadsRelatumIdOnly(testCase)
% the ends are the `relatum_id` edges; an `entity_id` edge (the name before
% [undirected ends are relata]) is not an end and is not read. A did2.document
% reads as its body.
old = struct('depends_on', struct('name', {'entity_id', 'entity_id', 'session_id'}, ...
    'document_id', {'a', 'b', 's'}));
cur = struct('depends_on', struct('name', {'session_id', 'relatum_id', 'relatum_id'}, ...
    'document_id', {'s', 'a', 'b'}));
verifyEqual(testCase, did2.build.relatumIds(old), {});
verifyEqual(testCase, did2.build.relatumIds(cur), {'a', 'b'});
verifyEqual(testCase, did2.build.relatumIds(did2.document(cur)), {'a', 'b'});
verifyEqual(testCase, did2.build.relatumIds(struct('depends_on', [])), {});
end

function [cls, fields, supers] = subjectSpec(localId)
% a subject as the schema in use builds one: `subject`, or since 2026-10-08
% (did-schema V_eta_entity_composition_plan.md sec. 4) an `entity` of type
% organism, whose `type` is required
arguments
    localId {mustBeText}
end

if did2.schema.cache.shared().hasClass('subject')
    cls = 'subject';
    fields = struct('local_identifier', localId);
    supers = {'entity', 'base'};
else
    cls = 'entity';
    fields = struct('type', did2.build.term('', 'organism'), 'local_identifier', localId);
    supers = {'base'};
end
end

function [cls, supers] = leafSpec(direction, kind)
% the class and superclasses a statement of DIRECTION with value kind KIND
% builds (did-schema #88): the direction, listing the kind's chain after its own
arguments
    direction {mustBeText}
    kind {mustBeText}
end

c = did2.schema.cache.shared();
cls = char(direction);
supers = c.documentAncestors(cls, char(kind));
end

function tf = composes()
% true on a schema whose statement directions take a value kind (2026-10-08)
c = did2.schema.cache.shared();
tf = c.hasClass('observation') && ~isempty(c.valueKindRule('observation'));
end

function sid = sessionIdWritten(doc)
% the session id a built document carries: base.session_id, or the session_id
% edge on a schema that declares one (did2.schema.cache/sessionIdIsEdge)
arguments
    doc (1,1) struct
end

sid = did2.schema.cache.sessionIdOf(doc);
end

function [stmt, ent] = vetaNamesOf()
% the statement class and its entity edge as the schema in use spells them
% ('statement'/'entity_id' since 2026-10-08, did-schema V_eta_tenets.md T2;
% 'subject_statement'/'subject_id' before)
if did2.schema.cache.shared().hasClass('statement')
    stmt = 'statement'; ent = 'entity_id';
else
    stmt = 'subject_statement'; ent = 'subject_id';
end
end
