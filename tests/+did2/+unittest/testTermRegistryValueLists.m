function tests = testTermRegistryValueLists
%TESTTERMREGISTRYVALUELISTS A preferred value list's term must be registered; a closed list governs its own field.
%
%   did-schema TEAM-SIGN-OFF [term registry]
%   (docs/plans/did_v2_term_registry_plan.md): did2.build refuses a term the
%   term registry does not hold (strictMode 'TermRegistry'). A field whose
%   binding lists `values` comes in two kinds, told apart by the binding's
%   `strength`:
%     required   a CLOSED list. The list governs the field
%                (strictMode 'BindingConformance', did2.schema.cache), so
%                the registry check leaves it alone.
%     preferred  an OPEN list: the usual terms, others admitted. The list
%                governs nothing, so the field's term is checked against the
%                registry like any vocabulary slot's (VH-Lab/DID-matlab#788;
%                the triage of did-schema #697). Until #788 every field with
%                a list was exempt, so an unregistered role was built.
%
%   The tests run on the schema in DID_SCHEMA_PATH: a value's `aggregate`,
%   a relation's `roles` (both preferred) and an entity's type (closed).
%
%   UNVERIFIED in MATLAB: written without MATLAB (none in the authoring
%   environment; the builder calls were run in Octave). test-builder.yml and
%   test-code.yml are the first places this runs.
%
%   Run with:  results = runtests('did2.unittest.testTermRegistryValueLists');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping value-list term registry tests');
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the loaded schema ====================================

function testEveryTermAPreferredListNamesIsRegistered(testCase)
% A writer that takes a member of a preferred list must not be refused, so
% every member is a registered term, node and name. Denominators first.
ix = needRegistry(testCase);
[rows, nFiles] = listedFields(did2.schema.cache.shared().schemaPath);
pref = rows(strcmp({rows.strength}, 'preferred'));
closed = rows(strcmp({rows.strength}, 'required'));
nTerms = sum(arrayfun(@(r) numel(r.values), pref));
fprintf(['testEveryTermAPreferredListNamesIsRegistered: %d class file(s) read; ' ...
    '%d field(s) with a value list: %d required (closed), %d preferred, %d other; ' ...
    '%d term(s) on the preferred lists checked\n'], nFiles, numel(rows), ...
    numel(closed), numel(pref), numel(rows) - numel(closed) - numel(pref), nTerms);
verifyGreaterThan(testCase, nFiles, 0, 'no class file was read: nothing was checked');
assumeNotEmpty(testCase, pref, 'the loaded schema has no preferred value list');
for r = pref
    for k = 1:numel(r.values)
        t = r.values{k};
        [tf, why] = did2.schema.termRegistered(t, ix);
        verifyTrue(testCase, tf, sprintf('%s.%s: %s', r.class, r.field, why));
    end
end
end

% ===================== preferred: registered, accepted ======================

function testAPreferredListsRegisteredTermIsAccepted(testCase)
needRegistry(testCase);
needField(testCase, 'directed_relation', 'roles', 'preferred');
armTermRegistry(testCase, true);
% a member of the list
rel = relationWithRole(testCase, did2.build.term('credit:software', 'software'));
roles = did2.document.blockOf(rel, 'directed_relation').roles;
verifyEqual(testCase, did2.schema.curieKey(roles(1).node), did2.schema.curieKey('credit:software'));
% a member given by its name alone takes the list's node, so it is registered
rel = relationWithRole(testCase, did2.build.term('', 'software'));
roles = did2.document.blockOf(rel, 'directed_relation').roles;
verifyEqual(testCase, did2.schema.curieKey(roles(1).node), did2.schema.curieKey('credit:software'));
% the list is open: a registered term that is not on it is accepted too
v = did2.build.valueCell('voltage', 0.012, 'Shape', 'new', ...
    'Aggregate', registered('STATO:0000237', 'standard deviation'));
verifyEqual(testCase, did2.schema.curieKey(v.aggregate.node), did2.schema.curieKey('STATO:0000237'));
end

% ===================== preferred: unregistered, refused =====================

function testAPreferredListsUnregisteredTermIsRefused(testCase)
needRegistry(testCase);
needField(testCase, 'directed_relation', 'roles', 'preferred');
armTermRegistry(testCase, true);
verifyError(testCase, @() relationWithRole(testCase, ...
    did2.build.term('EMPTY:9999999', 'a role nobody registered')), 'did2:build:unregisteredTerm');
verifyError(testCase, @() relationWithRole(testCase, ...
    did2.build.term('', 'a role nobody registered')), 'did2:build:unregisteredTerm');
% the aggregate, a preferred list on every quantity kind, likewise
verifyError(testCase, @() did2.build.valueCell('voltage', 0.012, 'Shape', 'new', ...
    'Aggregate', did2.build.term('NCIT:C0000000', 'not a statistic')), ...
    'did2:build:unregisteredTerm');
end

function testDisarmedAPreferredListsUnregisteredTermIsCollectedOnce(testCase)
needRegistry(testCase);
needField(testCase, 'directed_relation', 'roles', 'preferred');
armTermRegistry(testCase, false);
prevC = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevC));
did2.build.unregisteredTerms('-reset');
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
relationWithRole(testCase, did2.build.term('', 'a role nobody registered'));
did2.build.valueCell('voltage', 0.012, 'Shape', 'new', ...
    'Aggregate', did2.build.term('', 'a statistic nobody registered'));
L = did2.build.unregisteredTerms();
r = L(strcmp({L.name}, 'a role nobody registered'));
verifyNumElements(testCase, r, 1);
verifyTrue(testCase, contains(r.field, 'roles'), r.field);
a = L(strcmp({L.name}, 'a statistic nobody registered'));
verifyNumElements(testCase, a, 1);
verifyEqual(testCase, a.count, 1, 'the aggregate is checked once, by fillField');
verifyTrue(testCase, contains(a.field, 'aggregate'), a.field);
end

% ===================== closed: governed by its list =========================

function testAClosedListIsGovernedByItsListNotByTheRegistry(testCase)
needRegistry(testCase);
field = closedField(testCase, 'entity');
armTermRegistry(testCase, true);
prevB = did2.schema.cache.strictMode('BindingConformance', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('BindingConformance', prevB));
prevC = did2.build.unregisteredTerms('-collect', true);
testCase.addTeardown(@() did2.build.unregisteredTerms('-collect', prevC));
did2.build.unregisteredTerms('-reset');
testCase.addTeardown(@() did2.build.unregisteredTerms('-reset'));
offList = did2.build.term('EMPTY:9999998', 'an entity type nobody registered');
% the registry check does not refuse it, and does not record it
doc = did2.build.document('entity', struct(field, offList, 'local_identifier', 'x'), ...
    'SessionId', testCase.TestData.sid, 'Validate', false);
verifyEqual(testCase, did2.document.blockOf(doc, 'entity').(field).node, 'EMPTY:9999998');
L = did2.build.unregisteredTerms();
verifyFalse(testCase, any(strcmp({L.name}, offList.name)), ...
    'a closed list''s field is not the term registry''s to record');
end

% ===================== helpers ==============================================

function ix = needRegistry(testCase)
ix = did2.schema.termIndex();
assumeTrue(testCase, ix.present, ...
    'the schema in DID_SCHEMA_PATH has no term registry (did-schema main)');
end

function armTermRegistry(testCase, tf)
prev = did2.schema.cache.strictMode('TermRegistry', tf);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
end

function needField(testCase, className, fieldName, strength)
rows = listedFields(did2.schema.cache.shared().schemaPath);
hit = rows(strcmp({rows.class}, className) & strcmp({rows.field}, fieldName));
assumeNotEmpty(testCase, hit, sprintf('the loaded schema lists no values on %s.%s', ...
    className, fieldName));
assumeEqual(testCase, hit(1).strength, strength, sprintf('%s.%s is not %s', ...
    className, fieldName, strength));
end

function name = closedField(testCase, className)
% the top-level field of CLASSNAME whose binding is a closed list
rows = listedFields(did2.schema.cache.shared().schemaPath);
hit = rows(strcmp({rows.class}, className) & strcmp({rows.strength}, 'required') ...
    & ~contains({rows.field}, '.'));
assumeNotEmpty(testCase, hit, sprintf('the loaded schema''s %s has no closed value list', className));
name = hit(1).field;
end

function rel = relationWithRole(testCase, role)
rel = did2.build.directedRelation(did.ido.unique_id(), did.ido.unique_id(), ...
    did2.build.term('', 'part_of'), 'Fields', struct('roles', role), ...
    'SessionId', testCase.TestData.sid);
end

function t = registered(node, name)
% the registered term for NODE as the loaded registry spells it
t = did2.build.term(node, name);
ix = did2.schema.termIndex();
key = did2.schema.curieKey(node);
if ix.present && isKey(ix.byNode, key)
    row = ix.byNode(key);
    t = did2.build.term(char(row.node), char(row.name));
end
end

function [rows, nFiles] = listedFields(src)
% every field (at any depth) of every class file under SRC whose binding
% lists `values`: class, dotted field path, strength, the list's terms
rows = struct('class', {}, 'field', {}, 'strength', {}, 'values', {});
files = did2.schema.cache.classFilesIn(src);
names = keys(files);
nFiles = numel(names);
for k = 1:nFiles
    s = jsondecode(fileread(files(names{k})));
    if ~isfield(s, 'fields')
        continue;
    end
    rows = walk(rows, names{k}, asCell(s.fields), '');
end
end

function rows = walk(rows, className, defs, prefix)
for k = 1:numel(defs)
    d = defs{k};
    if ~isstruct(d) || ~isfield(d, 'name')
        continue;
    end
    path = char(d.name);
    if ~isempty(prefix)
        path = [prefix '.' path];
    end
    if isfield(d, 'constraints') && isstruct(d.constraints) ...
            && isfield(d.constraints, 'binding') && isstruct(d.constraints.binding) ...
            && isscalar(d.constraints.binding) && isfield(d.constraints.binding, 'values') ...
            && ~isempty(d.constraints.binding.values)
        b = d.constraints.binding;
        strength = '';
        if isfield(b, 'strength') && (ischar(b.strength) || isstring(b.strength))
            strength = char(b.strength);
        end
        rows(end+1) = struct('class', className, 'field', path, 'strength', strength, ...
            'values', {asCell(b.values)}); %#ok<AGROW>
    end
    if isfield(d, 'fields')
        rows = walk(rows, className, asCell(d.fields), path);
    end
end
end

function c = asCell(x)
if iscell(x)
    c = reshape(x, 1, []);
elseif isstruct(x)
    c = num2cell(reshape(x, 1, []));
else
    c = {};
end
end
