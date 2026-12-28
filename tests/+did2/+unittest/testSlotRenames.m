function tests = testSlotRenames
%TESTSLOTRENAMES DID reads and writes the three D8 names under both spellings.
%
%   Decided by Jess Haley, 2026-12-28 [three renames finished] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; the 2026-12-27 v2 schema
%   review's D8, Waltham-Data-Science/did-schema#670, VH-Lab/DID-matlab#750):
%       datetime.source_value -> source_text
%       formulation.type      -> formulation_type
%       label.name            -> label.label
%
%   Siblings first (did-schema CLAUDE.md §3, "a removed or renamed field"):
%   DID reads both names before the schema renames. The pattern is the one
%   did2.build.timeSlots, datumOrderBlock and did2.convert.dateLeaf use:
%     * a WRITER writes the name the LOADED SCHEMA declares
%       (did2.schema.slotName): the old one today, the new one once the
%       schema renames, with nothing to switch;
%     * a READER reads the new name, else the old (did2.schema.slotOf).
%   did2.schema.fieldRenames (the flat layout's global map) is not used: the
%   three names are generic (`source_value` stays a quantity's source number,
%   `type` an entity's type, `name` the name of many things), so each rename
%   is scoped to its class (did2.schema.slotRenames).
%
%   setupOnce copies the loaded schema set and, in the COPY only, renames
%   datetime's `source_value` to `source_text` and label's `name` to `label`,
%   as did-schema does (Waltham-Data-Science/did-schema#685); the tests run
%   the writers on both the loaded set and the copy. On a loaded set that
%   already declares a new name (and not the old), that field is not renamed
%   in the copy: the copy then declares what the loaded set does, and every
%   test still runs, on both. formulation.type has no writer or reader in
%   DID (none builds a formulation cell by hand), so only the table and the
%   helpers are tested for it.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   test-builder.yml is the first place these run.
%
%   Run with:  results = runtests('did2.unittest.testSlotRenames');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping slot rename tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
src = did2.schema.cache.shared().schemaPath;
testCase.TestData.src = src;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
renameInCopy(fullfile(tmp, 'datetime.json'), 'datetime', 'source_value', 'source_text');
renameInCopy(fullfile(tmp, 'label.json'), 'label', 'name', 'label');
testCase.TestData.renamed = tmp;
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the table and the helpers ============================

function testTheTableHoldsTheThreeRenames(testCase)
% the three D8 renames and, since [abbreviations spelled out] (Decided by Jess
% Haley, 2026-12-28), the five spelled-out names (testSpelledOutNames): eight
t = did2.schema.slotRenames();
verifyEqual(testCase, numel(t), 8);
rows = strcat({t.class}, '.', {t.old}, '->', {t.new});
verifyEqual(testCase, sort(rows), sort({'datetime.source_value->source_text', ...
    'formulation.type->formulation_type', 'label.name->label', ...
    'goodness.r2->r_squared', 'goodness.sse->sum_squared_error', ...
    'tuning_curve.stddev->standard_deviation', 'tuning_curve.stderr->standard_error', ...
    'pressure.mmhg->millimeters_of_mercury'}));
end

function testTheWriterNameFollowsWhatIsDeclared(testCase)
verifyEqual(testCase, did2.schema.slotName('datetime', 'source_value', ...
    {'datetime', 'zone', 'source_value'}), 'source_value', 'before the rename');
verifyEqual(testCase, did2.schema.slotName('datetime', 'source_value', ...
    {'datetime', 'zone', 'source_text'}), 'source_text', 'after the rename');
verifyEqual(testCase, did2.schema.slotName('formulation', 'type', ...
    {'formulation_type', 'ingredients'}), 'formulation_type');
verifyEqual(testCase, did2.schema.slotName('formulation', 'type', ...
    {'type', 'ingredients'}), 'type');
verifyEqual(testCase, did2.schema.slotName('label', 'name', {'label'}), 'label');
verifyEqual(testCase, did2.schema.slotName('label', 'name', {'name'}), 'name');
% a schema declaring both (mid-switch) keeps the old name; one declaring
% neither, or nothing known, keeps it too
verifyEqual(testCase, did2.schema.slotName('label', 'name', {'name', 'label'}), 'name');
verifyEqual(testCase, did2.schema.slotName('label', 'name', {}), 'name');
end

function testTheRenamesAreScopedToTheirClass(testCase)
% the same old name on another class is not renamed
verifyEqual(testCase, did2.schema.slotName('voltage', 'source_value', {'source_text'}), ...
    'source_value');
verifyEqual(testCase, did2.schema.slotName('entity', 'type', {'formulation_type'}), 'type');
verifyEqual(testCase, did2.schema.slotName('term', 'name', {'label'}), 'name');
verifyEqual(testCase, did2.schema.slotOf(struct('label', 'x', 'name', 'y'), 'term', 'name'), 'y');
end

function testTheReaderReadsEitherName(testCase)
[v, n] = did2.schema.slotOf(struct('source_value', '5/2/19'), 'datetime', 'source_value');
verifyEqual(testCase, {v, n}, {'5/2/19', 'source_value'});
[v, n] = did2.schema.slotOf(struct('source_text', '5/2/19'), 'datetime', 'source_value');
verifyEqual(testCase, {v, n}, {'5/2/19', 'source_text'});
verifyEqual(testCase, did2.schema.slotOf(struct('formulation_type', 'saline'), ...
    'formulation', 'type'), 'saline');
verifyEqual(testCase, did2.schema.slotOf(struct('type', 'saline'), 'formulation', 'type'), 'saline');
verifyEqual(testCase, did2.schema.slotOf(struct('label', '7'), 'label', 'name'), '7');
verifyEqual(testCase, did2.schema.slotOf(struct('name', '7'), 'label', 'name'), '7');
% a one-element list, as jsondecode gives it
verifyEqual(testCase, did2.schema.slotOf({struct('label', '7')}, 'label', 'name'), '7');
[v, n] = did2.schema.slotOf(struct('other', 1), 'label', 'name', 'none');
verifyEqual(testCase, {v, n}, {'none', ''});
end

% ===================== datetime.source_value -> source_text =================

function testTheRenamedCopyDeclaresSourceText(testCase)
useRenamed(testCase);
names = did2.build.cellSlotNames('datetime');
verifyTrue(testCase, any(strcmp(names, 'source_text')), strjoin(names, ', '));
verifyFalse(testCase, any(strcmp(names, 'source_value')), strjoin(names, ', '));
end

function testADatetimeCellWritesTheDeclaredName(testCase)
% did2.build.valueCell('datetime', ..., 'SourceValue', ...): `source_value`
% on the loaded set, `source_text` on the renamed copy, the same text
for useCopy = [false true]
    if useCopy; useRenamed(testCase); end
    declared = did2.build.cellSlotNames('datetime');
    want = did2.schema.slotName('datetime', 'source_value', declared);
    if useCopy
        verifyEqual(testCase, want, 'source_text');
    end
    c = did2.build.valueCell('datetime', {'2019-05-02T14:30'}, ...
        'SourceValue', {'5/2/19 2:30pm'});
    c1 = c(1);
    if iscell(c); c1 = c{1}; end
    verifyTrue(testCase, isfield(c1, want), sprintf('copy %d: no %s', useCopy, want));
    other = setdiff({'source_value', 'source_text'}, {want});
    verifyFalse(testCase, isfield(c1, other{1}), sprintf('copy %d: %s written', useCopy, other{1}));
    verifyEqual(testCase, did2.schema.slotOf(c1, 'datetime', 'source_value'), '5/2/19 2:30pm');
end
end

function testATimesSourceTextIsWrittenUnderTheDeclaredName(testCase)
% did2.build.timeValue's 'StartSourceValue' on a time_reference: where the
% loaded schema's ends are datetime cells it is written, as `source_value`
% or, on the renamed copy, `source_text`; where they are the bare
% {seconds, datetime, zone} it is refused on both (as testBuildTimeCells)
for useCopy = [false true]
    if useCopy; useRenamed(testCase); end
    declared = did2.build.timeSlots('datetime');
    build = @() did2.build.timeValue('StartDatetime', '2019-05-02T14:30', ...
        'StartSourceValue', '5/2/19 2:30pm');
    if ~any(ismember({'source_value', 'source_text'}, declared))
        verifyError(testCase, build, 'did2:build:undeclaredTimeSlot');
        continue;
    end
    want = did2.schema.slotName('datetime', 'source_value', declared);
    if useCopy
        verifyEqual(testCase, want, 'source_text', strjoin(declared, ', '));
    end
    v = build();
    verifyTrue(testCase, isfield(v.start, want), sprintf('copy %d: no %s', useCopy, want));
    verifyEqual(testCase, v.start.(want), '5/2/19 2:30pm');
    verifyEqual(testCase, did2.schema.slotOf(v.start, 'datetime', 'source_value'), '5/2/19 2:30pm');
end
end

% ===================== label.name -> label.label ============================

function testTheLabelCellIsWrittenUnderTheDeclaredName(testCase)
% the slot neuron_extracellular writes a cluster index in (labelSlot): `name`
% on the loaded set, `label` on the renamed copy; the builder takes that one
% and refuses the other (did2:build:unknownField), so the writer must follow
% the schema
for useCopy = [false true]
    if useCopy; useRenamed(testCase); end
    slot = did2.schema.slotName('label', 'name', did2.build.cellSlotNames('label'));
    if useCopy
        verifyEqual(testCase, slot, 'label');
    end
    obs = labelStatement(testCase, struct(slot, '7'));
    c = did2.schema.cache.shared().valueCellIn(obs);
    if iscell(c); c = c{1}; end
    verifyEqual(testCase, did2.schema.slotOf(c, 'label', 'name'), '7');
    other = setdiff({'name', 'label'}, {slot});
    verifyError(testCase, @() labelStatement(testCase, struct(other{1}, '7')), ...
        'did2:build:unknownField');
end
end

% ===================== helpers ==============================================

function useRenamed(testCase)
did2.schema.cache.setSchemaPath(testCase.TestData.renamed);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(testCase.TestData.src));
end

function obs = labelStatement(testCase, cell)
% a shared time, as real writers give one (rule interaction_has_time)
obs = did2.build.statement('observation', did.ido.unique_id(), ...
    did2.unittest.helpers.registeredTerm('time'), cell, ...
    'TimeReferenceIds', {did.ido.unique_id()}, ...
    'SessionId', testCase.TestData.sid, 'ValueKind', 'label', 'Validate', false);
if isa(obs, 'did2.document'); obs = obs.documentProperties; end
end

function renameInCopy(file, className, oldName, newName)
% rename CLASSNAME's cell sub-field OLDNAME to NEWNAME in the copy FILE,
% unless the loaded schema set already declares NEWNAME and not OLDNAME
% (did-schema#685 and later): then the copy already holds the renamed field,
% which is checked, and is left as it is
declared = did2.build.cellSlotNames(className);
[~, f, e] = fileparts(file);
if any(strcmp(declared, newName)) && ~any(strcmp(declared, oldName))
    txt = fileread(file);
    nOld = numel(regexp(txt, ['"name":(\s*)"' oldName '"']));
    nNew = numel(regexp(txt, ['"name":(\s*)"' newName '"']));
    if nOld ~= 0 || nNew < 1
        error('testSlotRenames:anchor', ['the loaded set declares %s.%s, yet the copy %s ' ...
            'names "%s" %d times and "%s" %d times.'], className, newName, file, ...
            oldName, nOld, newName, nNew);
    end
    fprintf('testSlotRenames: %s%s already declares %s (not %s); not renamed\n', ...
        f, e, newName, oldName);
    return;
end
n = renameSubField(file, oldName, newName);
fprintf('testSlotRenames: %s%s, %d sub-field(s) renamed %s -> %s\n', f, e, n, oldName, newName);
end

function n = renameSubField(file, oldName, newName)
% rename the sub-field OLDNAME of the class file FILE to NEWNAME, as text (a
% jsondecode / jsonencode round trip would change what is tested); the count
% renamed, which must be 1
if ~isfile(file)
    error('testSlotRenames:anchor', 'the schema copy has no %s.', file);
end
txt = fileread(file);
pat = ['"name":(\s*)"' oldName '"'];
n = numel(regexp(txt, pat));
if n ~= 1
    error('testSlotRenames:anchor', '%s names "%s" %d times, not once.', file, oldName, n);
end
txt = regexprep(txt, pat, ['"name":$1"' newName '"']);
fid = fopen(file, 'w');
if fid < 0
    error('testSlotRenames:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
