function tests = testLeafChoice
%TESTLEAFCHOICE A field typed as one of several value leaves.
%
%   Decided by Jess Haley, 2026-12-03 [a field may be typed as one of two
%   value leaves] (did-schema did_v2_go_forward_class_audit.md; tracked in
%   did-schema #306), choosing option (a) for [a time's start and end are
%   time or datetime cells]: a field's type may name a value leaf, or a
%   choice of leaves told apart by which slot is present; the validator and
%   the builder resolve it from the leaves.
%
%   THE DECLARATION extends [quantity reference type] (Jess Haley,
%   2026-10-27; testQuantityReference): a field whose `type` names one value
%   class, with no `fields` of its own, takes that class's `value` cell. A
%   `type` that is a LIST of value classes, ["time", "datetime"] (JSON
%   Schema's own spelling of a union), takes the union of their cells
%   (did2.schema.cache expandLeafChoice): a name two leaves declare must be
%   declared identically; each leaf's TAG is the slot that says a cell is
%   that leaf (its first `canonical` field, else its first required field,
%   else its first field). A cell carries exactly one tag and only its
%   leaf's fields; it is then judged as that leaf.
%
%   Each test points the shared schema cache at a throwaway directory: a
%   `value` root; `time` {seconds (canonical), source_unit, source_numeric,
%   approximate, tolerance}; `datetime` {datetime (required), zone,
%   source_value, approximate, tolerance}; a `span` class whose `value`
%   holds `start` (typed ["time", "datetime"]), an array `marks` of the same,
%   and `single` (typed "time", the one-leaf form, unchanged).
%
%   Run with:  results = runtests('did2.unittest.testLeafChoice');
tests = functiontests(localfunctions);
end

function setup(testCase)
testCase.TestData.dirs = {};
testCase.TestData.prevShape = did2.schema.cache.strictMode('QuantityShape');
did2.schema.cache.strictMode('QuantityShape', true);
useFixture(testCase, false);
end

function teardown(testCase)
did2.schema.cache.strictMode('QuantityShape', testCase.TestData.prevShape);
did2.schema.cache.resetSingleton();
for k = 1:numel(testCase.TestData.dirs)
    if isfolder(testCase.TestData.dirs{k})
        rmdir(testCase.TestData.dirs{k}, 's');
    end
end
end

% ---- expansion -------------------------------------------------------------------

function testAChoiceTakesTheUnionOfItsLeavesCells(testCase)
start = startDef();
verifyEqual(testCase, char(start.type), 'structure', ...
    'readers that do not know the choice see an ordinary composite');
verifyEqual(testCase, defNames(start.fields), {'seconds', 'source_unit', 'source_numeric', ...
    'approximate', 'tolerance', 'datetime', 'zone', 'source_value'}, ...
    'every leaf''s fields, in list order, each name once');
verifyEqual(testCase, {start.leaf_choice.leaf}, {'time', 'datetime'});
verifyEqual(testCase, {start.leaf_choice.tag}, {'seconds', 'datetime'}, ...
    'time''s tag is its canonical; datetime''s its required field');
end

function testAOneNameTypeReadsAsBefore(testCase)
c = did2.schema.cache.shared();
single = subDef(subDef(c.getClass('span').fields, 'value').fields, 'single');
verifyFalse(testCase, isfield(single, 'leaf_choice'));
verifyEqual(testCase, char(single.type), 'time');
verifyEqual(testCase, defNames(single.fields), ...
    {'seconds', 'source_unit', 'source_numeric', 'approximate', 'tolerance'});
end

function testASharedNameMayBeWordedDifferently(testCase)
% each leaf words `approximate` for itself (the real time and datetime leaves
% do): only the declaration's shape must agree
start = startDef();
verifyEqual(testCase, sum(strcmp(defNames(start.fields), 'approximate')), 1);
end

function testLeavesThatDeclareASharedNameDifferentlyAreRefused(testCase)
did2.schema.cache.resetSingleton();
useFixture(testCase, true);
verifyError(testCase, @() did2.schema.cache.shared().getClass('clash'), ...
    'did2:schema:leafChoice');
end

% ---- validation ------------------------------------------------------------------

function testABlankDocumentValidates(testCase) %#ok<INUSD>
% an unset choice cell (buildBlankDocument's blanks) is an absent value
did2.schema.cache.shared().validateDocument(spanDoc());
end

function testEitherLeafValidates(testCase) %#ok<INUSD>
doc = spanDoc();
doc.span.value.start = struct('seconds', 1.5, 'approximate', false);
did2.schema.cache.shared().validateDocument(doc);
doc.span.value.start = struct('datetime', '2024-05-30', 'zone', 'America/New_York');
did2.schema.cache.shared().validateDocument(doc);
doc.span.value.marks = {struct('seconds', 1), struct('datetime', '2024-05-31')};
did2.schema.cache.shared().validateDocument(doc);
end

function testACellWithBothTagsOrNeitherFails(testCase)
doc = spanDoc();
doc.span.value.start = struct('seconds', 1, 'datetime', '2024-05-30');
verifyError(testCase, @() did2.schema.cache.shared().validateDocument(doc), ...
    'did2:validation:leafChoice');
doc.span.value.start = struct('approximate', true);
verifyError(testCase, @() did2.schema.cache.shared().validateDocument(doc), ...
    'did2:validation:leafChoice');
end

function testACellCarryingTheOtherLeafsFieldFails(testCase)
doc = spanDoc();
doc.span.value.start = struct('seconds', 1, 'zone', 'UTC');
verifyError(testCase, @() did2.schema.cache.shared().validateDocument(doc), ...
    'did2:validation:leafChoice');
doc.span.value.start = struct('datetime', '2024-05-30', 'source_numeric', 3);
verifyError(testCase, @() did2.schema.cache.shared().validateDocument(doc), ...
    'did2:validation:leafChoice');
end

function testACellIsJudgedAsItsLeaf(testCase)
doc = spanDoc();
doc.span.value.start = struct('seconds', 'soon');
verifyError(testCase, @() did2.schema.cache.shared().validateDocument(doc), ...
    'did2:validation:quantityShape');
end

% ---- the builder -----------------------------------------------------------------

function testBuildFillsEitherLeaf(testCase)
v = did2.build.composite('span', 'value', struct('start', struct('seconds', 2)));
verifyEqual(testCase, v.start.seconds, 2);
v = did2.build.composite('span', 'value', struct('start', struct('datetime', '2024-05-30')));
verifyEqual(testCase, v.start.datetime, '2024-05-30', ...
    'a datetime cell is not asked for seconds, nor a time cell for datetime');
end

function testBuildRefusesBothTagsOrTheOtherLeafsField(testCase)
verifyError(testCase, @() did2.build.composite('span', 'value', ...
    struct('start', struct('seconds', 2, 'datetime', '2024-05-30'))), 'did2:build:leafChoice');
verifyError(testCase, @() did2.build.composite('span', 'value', ...
    struct('start', struct('approximate', true))), 'did2:build:leafChoice');
verifyError(testCase, @() did2.build.composite('span', 'value', ...
    struct('start', struct('seconds', 2, 'zone', 'UTC'))), 'did2:build:unknownField');
end

% ---- fixture ---------------------------------------------------------------------

function d = startDef()
c = did2.schema.cache.shared();
d = subDef(subDef(c.getClass('span').fields, 'value').fields, 'start');
end

function doc = spanDoc()
doc = did2.schema.cache.shared().buildBlankDocument('span');
end

function d = subDef(raw, name)
if iscell(raw); defs = raw; else; defs = num2cell(raw); end
for k = 1:numel(defs)
    if strcmp(char(defs{k}.name), name)
        d = defs{k};
        return;
    end
end
error('testLeafChoice:noField', 'No field "%s".', name);
end

function names = defNames(raw)
if iscell(raw)
    names = cellfun(@(d) char(d.name), reshape(raw, 1, []), 'UniformOutput', false);
else
    names = arrayfun(@(d) char(d.name), reshape(raw, 1, []), 'UniformOutput', false);
end
end

function useFixture(testCase, withClash)
dirPath = tempname();
mkdir(dirPath);
testCase.TestData.dirs{end+1} = dirPath;
term = leaf('source_unit', 'ontology_term');
term.fields = {leaf('node', 'char'), leaf('name', 'char')};
tolerance = leaf('tolerance', 'structure');
tolerance.blank_value = struct();
tolerance.fields = {leaf('minus', 'double'), leaf('plus', 'double')};
approximate = leaf('approximate', 'boolean');
dataBody = leaf('data_body', 'boolean');
dataBody.blank_value = false;
dataBody.default_value = false;
writeClass(dirPath, 'value', {}, {dataBody}, []);
writeClass(dirPath, 'time', {'value'}, {cellField('value', 'time', ...
    {leaf('seconds', 'double'), term, leaf('source_numeric', 'double'), approximate, tolerance})}, ...
    struct('field', 'seconds', 'unit', struct('node', 'om:second-Time', 'name', 'second')));
dt = leaf('datetime', 'char');
dt.mustBeNonEmpty = true;
dtApproximate = approximate;
dtApproximate.documentation = 'worded for the datetime leaf';
writeClass(dirPath, 'datetime', {'value'}, {cellField('value', 'datetime', ...
    {dt, leaf('zone', 'char'), leaf('source_value', 'char'), dtApproximate, tolerance})}, []);
start = leaf('start', '');
start.type = {'time', 'datetime'};
marks = leaf('marks', '');
marks.type = {'time', 'datetime'};
marks.mustBeScalar = false;
spanValue = leaf('value', 'structure');
spanValue.blank_value = struct();
spanValue.fields = {start, marks, leaf('single', 'time')};
writeClass(dirPath, 'base', {}, {leaf('id', 'char')}, []);
writeClass(dirPath, 'span', {'base'}, {spanValue}, []);
if withClash
    % a leaf whose `approximate` is not the time leaf's
    writeClass(dirPath, 'guess', {'value'}, {cellField('value', 'guess', ...
        {leaf('guess', 'char'), leaf('approximate', 'char')})}, []);
    clashing = leaf('when', '');
    clashing.type = {'time', 'guess'};
    writeClass(dirPath, 'clash', {'base'}, {clashing}, []);
end
did2.schema.cache.setSchemaPath(dirPath);
end

function f = leaf(name, type)
f = struct('name', name, 'type', type, 'blank_value', [], 'default_value', [], ...
    'mustBeNonEmpty', false, 'mustBeScalar', true, 'mustNotHaveNaN', false, ...
    'queryable', true, 'ontology', [], 'documentation', 'fixture', ...
    'constraints', struct());
end

function f = cellField(name, type, subs)
f = leaf(name, type);
f.mustBeScalar = false;
f.fields = subs;
end

function writeClass(dirPath, name, parents, fields, canonical)
sc = cellfun(@(p) struct('class_name', p, 'class_version', '1.0.0'), parents, ...
    'UniformOutput', false);
cls = struct();
cls.document_class = struct('class_name', name, 'class_version', '1.0.0', ...
    'superclasses', {sc}, 'maturity_level', 'stable');
if ~isempty(canonical)
    cls.canonical = {canonical};
end
cls.depends_on = {};
cls.file = {};
cls.fields = fields;
fid = fopen(fullfile(dirPath, [name '.json']), 'w');
fwrite(fid, jsonencode(cls));
fclose(fid);
end
