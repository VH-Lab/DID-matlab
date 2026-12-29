function tests = testValueStatistics
%TESTVALUESTATISTICS A quantity value's `aggregate` and `statistics`: built, validated, converted and read.
%
%   Decided by Jess Haley, 2026-12-27 [a value carries its statistics]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md): every quantity
%   value kind gets two optional fields in its shared cell: `aggregate`, a
%   term saying what the value is (mean, median, maximum, ...; absent = a
%   single measurement), and `statistics`, an open list of what is reported
%   alongside the value, each entry in the shared entry shape (variable =
%   the statistic's term; numeric or count; its own unit), a series value's
%   entry having one number per position. VH-Lab/DID-matlab#745 builds the
%   DID side: did2.build.valueCell ('Aggregate', 'Statistics'),
%   did2.build.statistic, did2.schema.statisticsProblems (builder and
%   validator), did2.convert.toCanonical ('Statistics'), did2.read.canonical.
%
%   Read both (the pattern of VH-Lab/DID-matlab#760/#762): the builder writes
%   the two fields only where the LOADED schema declares them on the kind's
%   cell and refuses them elsewhere; readers and the converter read them
%   whatever the schema declares. setupOnce makes two copies of the loaded
%   schema set:
%     declared    every quantity kind's cell declares both fields (the kinds
%                 that already do are left as they are; on did-schema main at
%                 the time of writing that adds them to `count` and `time`,
%                 the two did-schema#663 holds back)
%     undeclared  no quantity kind's cell declares either (did-schema before
%                 #663)
%   and each test runs on the loaded set and the copies, asserting what holds
%   for the set it runs on (never a silent skip).
%
%   The kinds of entry: a number in the value's unit (a standard deviation in
%   mV, converted to volts with the value's factor), a number in another
%   registered unit (converted to its own canonical unit), a unitless number
%   (kept as written), a count (a sample size: never converted, no unit), and
%   an entry already canonical (kept).
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment);
%   test-builder.yml and test-code.yml are the first places this runs.
%
%   Run with:  results = runtests('did2.unittest.testValueStatistics');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping value statistics tests');
% the tests name their terms by node from the loaded registry; the registry
% check itself is testTheAggregateIsCheckedAgainstTheTermRegistry's
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
testCase.TestData.sid = did.ido.unique_id();
src = did2.schema.cache.shared().schemaPath;
testCase.TestData.src = src;
[kinds, inspected] = quantityKinds(src);
% the denominators first, unconditionally
fprintf(['testValueStatistics: loaded set %s: %d class file(s) read, %d with `value` ' ...
    'in their chain, %d declaring their own cell; %d quantity kind(s): %s\n'], src, ...
    inspected.class_files, inspected.in_value_chain, inspected.own_cell, numel(kinds), ...
    strjoin(kinds, ', '));
assert(numel(kinds) > 0, 'testValueStatistics:anchor', ...
    ['the loaded set (%s) has no quantity kind: %d class file(s) read, %d with `value` ' ...
     'in their chain, %d declaring their own cell'], src, inspected.class_files, ...
    inspected.in_value_chain, inspected.own_cell);
assert(any(strcmp(kinds, 'voltage')) && any(strcmp(kinds, 'count')), ...
    'testValueStatistics:anchor', 'the loaded set has no voltage or no count kind');
testCase.TestData.kinds = kinds;
defs = statisticsDefs(src);
sets = struct('name', {'loaded', 'declared', 'undeclared'}, 'path', {src, '', ''}, ...
    'changed', {0, 0, 0});
for s = 2:3
    tmp = tempname;
    mkdir(tmp);
    testCase.addTeardown(@() rmdir(tmp, 's'));
    did2.schema.cache.copySchemaSet(src, tmp);
    n = 0;
    for k = 1:numel(kinds)
        n = n + editKindCell(fullfile(tmp, [kinds{k} '.json']), kinds{k}, defs, ...
            strcmp(sets(s).name, 'declared'));
    end
    sets(s).path = tmp;
    sets(s).changed = n;
end
% the denominators: how many kind cells each copy changed
fprintf('testValueStatistics: declared copy changed %d kind cell(s), undeclared copy %d\n', ...
    sets(2).changed, sets(3).changed);
testCase.TestData.sets = sets;
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== the copies ===========================================

function testTheCopiesDeclareWhatTheySay(testCase)
sets = testCase.TestData.sets;
for s = 1:numel(sets)
    useSet(testCase, sets(s));
    for k = 1:numel(testCase.TestData.kinds)
        kind = testCase.TestData.kinds{k};
        slots = did2.build.cellSlotNames(kind);
        has = [any(strcmp(slots, 'aggregate')), any(strcmp(slots, 'statistics'))];
        label = sprintf('%s set, %s: %s', sets(s).name, kind, strjoin(slots, ', '));
        switch sets(s).name
            case 'declared'
                verifyEqual(testCase, has, [true true], label);
            case 'undeclared'
                verifyEqual(testCase, has, [false false], label);
            otherwise
                % the loaded set: one state or the other per kind, never half
                verifyEqual(testCase, has(1), has(2), label);
        end
    end
end
verifyGreaterThan(testCase, sets(2).changed + sets(3).changed, 0, ...
    'neither copy changed anything: the edit found no kind cell');
end

function testACountCellStaysACountCell(testCase)
% did2.schema.numericShapeFields recognises a count's cell with the two
% fields declared, so its series stays one block whose `count` is an array
% ([a series of counts is one block])
for sset = testCase.TestData.sets
    useSet(testCase, sset);
    cache = did2.schema.cache.shared();
    [~, def] = cache.valueCellField('count');
    [~, kind] = did2.schema.numericShapeFields(def.fields, 'value');
    verifyEqual(testCase, kind, 'count', [sset.name ' set']);
    v = did2.build.valueCell('count', [3 4 5], 'Shape', 'new');
    verifyEqual(testCase, numel(v), 1, [sset.name ' set: one block']);
    verifyEqual(testCase, reshape(v.count, 1, []), [3 4 5], [sset.name ' set']);
end
end

% ===================== the builder ==========================================

function testTheBuilderWritesThemWhereTheSchemaDeclaresThem(testCase)
for sset = testCase.TestData.sets
    useSet(testCase, sset);
    label = [sset.name ' set'];
    mV = term('om:millivolt', 'millivolt');
    stats = {sdEntry(0.002, 2), did2.build.statistic(term('STATO:0000088', 'sample size'), 'Count', 12)};
    build = @() did2.build.valueCell('voltage', 0.012, 'SourceValue', 12, 'SourceUnit', mV, ...
        'Aggregate', mean_(), 'Statistics', stats, 'Shape', 'new');
    if ~declares('voltage')
        verifyError(testCase, build, 'did2:build:unknownField', [label ': refused, not dropped']);
        verifyError(testCase, @() did2.build.valueCell('voltage', 0.012, 'Aggregate', mean_(), ...
            'Shape', 'new'), 'did2:build:unknownField', label);
        verifyError(testCase, @() did2.build.valueCell('voltage', 0.012, 'Statistics', stats, ...
            'Shape', 'new'), 'did2:build:unknownField', label);
        % without them the cell is what it always was
        v = did2.build.valueCell('voltage', 0.012, 'SourceValue', 12, 'SourceUnit', mV, 'Shape', 'new');
        verifyFalse(testCase, any(isfield(v, {'aggregate', 'statistics'})), label);
        statementOf(testCase, 'voltage', v);   % builds and validates
        continue;
    end
    v = build();
    verifyEqual(testCase, did2.schema.curieKey(v.aggregate.node), did2.schema.curieKey('NCIT:C53319'), label);
    st = asCell(v.statistics);
    verifyEqual(testCase, numel(st), 2, label);
    verifyEqual(testCase, st{1}.numeric, 0.002, label);
    verifyEqual(testCase, st{1}.source_numeric, 2, label);
    verifyEqual(testCase, did2.schema.curieKey(st{1}.unit.node), did2.schema.curieKey('om:volt'), label);
    verifyEqual(testCase, st{2}.count, 12, label);
    verifyTrue(testCase, ~isfield(st{2}, 'unit') || isempty(st{2}.unit), [label ': a count has no unit']);
    doc = statementOf(testCase, 'voltage', v);   % builds and validates
    % and through did2's JSON writer and reader
    cache = did2.schema.cache.shared();
    back = did2.document.fromJSON(did2.document(doc).toJSON('SchemaCache', cache), ...
        'SchemaCache', cache);
    r = did2.read.canonical(back);
    verifyEqual(testCase, did2.schema.curieKey(r.aggregate.node), did2.schema.curieKey('NCIT:C53319'), label);
    verifyEqual(testCase, numel(r.statistics), 2, label);
    verifyEqual(testCase, r.statistics{1}.numeric, 0.002, 'AbsTol', 1e-15);
    verifyEqual(testCase, r.statistics{2}.count, 12, label);
    verifyWarningFree(testCase, @() back.validate('SchemaCache', cache));
    % the same two fields given through 'Fields' are checked the same way
    verifyError(testCase, @() did2.build.valueCell('voltage', 0.012, 'Shape', 'new', ...
        'Fields', struct('statistics', {{sdEntry([0.002 0.003], [])}})), ...
        'did2:build:ruleViolated', [label ': two numbers for one reading, via Fields']);
end
end

function testACountAndATimeTakeThemOnceDeclared(testCase)
% count.json and time.json are the two kinds did-schema#663 holds back
for sset = testCase.TestData.sets
    useSet(testCase, sset);
    label = [sset.name ' set'];
    med = term('NCIT:C28007', 'Median');
    rng = did2.build.statistic(term('STATO:0000035', 'range'), 'Numeric', [2 3]);   % unitless: a count's
    countBuild = @() did2.build.valueCell('count', [7 9], 'Aggregate', med, ...
        'Statistics', rng, 'Shape', 'new');
    ms = term('om:millisecond-Time', 'millisecond');
    sdT = did2.build.statistic(term('STATO:0000237', 'standard deviation'), 'Numeric', 0.005, ...
        'Unit', term('om:second-Time', 'second'), 'SourceNumeric', 5, 'SourceUnit', ms);
    timeBuild = @() did2.build.valueCell('time', 0.25, 'SourceValue', 250, 'SourceUnit', ms, ...
        'Aggregate', mean_(), 'Statistics', sdT, 'Shape', 'new');
    if declares('count')
        v = countBuild();
        verifyEqual(testCase, numel(v), 1, label);
        verifyEqual(testCase, reshape(v.count, 1, []), [7 9], label);
        st = asCell(v.statistics);
        verifyEqual(testCase, reshape(st{1}.numeric, 1, []), [2 3], label);
        doc = did2.build.statement('observation', did.ido.unique_id(), reg('Ordinal Position'), v, ...
            'Dimensions', did2.build.dimension(reg('time'), 2), ...
            'Covariates', did2.build.covariate(reg('time'), 0, 'Origin', 0, 'Spacing', 1, 'Unit', 'second'), ...
            'TimeReferenceIds', {did.ido.unique_id()}, 'SessionId', testCase.TestData.sid, ...
            'ValueKind', 'count');
        did2.schema.cache.shared().validateDocument(doc);
    else
        verifyError(testCase, countBuild, 'did2:build:unknownField', label);
    end
    if declares('time')
        v = timeBuild();
        st = asCell(v.statistics);
        verifyEqual(testCase, st{1}.numeric, 0.005, label);
        verifyEqual(testCase, did2.schema.curieKey(v.aggregate.node), did2.schema.curieKey('NCIT:C53319'), label);
    else
        verifyError(testCase, timeBuild, 'did2:build:unknownField', label);
    end
end
end

function testAStatisticHoldsOneNumberPerPosition(testCase)
for sset = testCase.TestData.sets
    useSet(testCase, sset);
    if ~declares('voltage')
        continue;   % refused whole on this set (the test above)
    end
    label = [sset.name ' set'];
    mV = term('om:millivolt', 'millivolt');
    series = @(st) did2.build.valueCell('voltage', [0.001 0.002 0.003], 'SourceValue', [1 2 3], ...
        'SourceUnit', mV, 'Statistics', st, 'Shape', 'new');
    n3 = did2.build.statistic(term('STATO:0000088', 'sample size'), 'Count', [10 11 12]);
    v = series({sdEntry([1e-4 2e-4 3e-4], [0.1 0.2 0.3]), n3});
    st = asCell(v.statistics);
    verifyEqual(testCase, reshape(st{1}.numeric, 1, []), [1e-4 2e-4 3e-4], label);
    verifyEqual(testCase, reshape(st{2}.count, 1, []), [10 11 12], label);
    doc = did2.build.statement('observation', did.ido.unique_id(), reg('voltage'), v, ...
        'Dimensions', did2.build.dimension(reg('time'), 3), ...
        'Covariates', did2.build.covariate(reg('time'), 0, 'Origin', 0, 'Spacing', 1, 'Unit', 'second'), ...
        'TimeReferenceIds', {did.ido.unique_id()}, 'SessionId', testCase.TestData.sid, ...
        'ValueKind', 'voltage');
    did2.schema.cache.shared().validateDocument(doc);
    % two numbers for three readings, one count for three: refused
    verifyError(testCase, @() series(sdEntry([1e-4 2e-4], [])), 'did2:build:ruleViolated', label);
    verifyError(testCase, @() series(did2.build.statistic(term('STATO:0000088', 'sample size'), ...
        'Count', 12)), 'did2:build:ruleViolated', label);
    % a single value: one number
    verifyError(testCase, @() did2.build.valueCell('voltage', 0.001, 'Statistics', ...
        sdEntry([1e-4 2e-4], []), 'Shape', 'new'), 'did2:build:ruleViolated', label);
    % and the validator says the same of a document written by hand
    bad = doc;
    cellNow = did2.unittest.helpers.valueCell(bad);
    cellNow.statistics = {struct('variable', sd_(), 'numeric', [1e-4 2e-4], 'unit', volt_())};
    bad = withCell(bad, 'voltage', cellNow);
    verifyError(testCase, @() did2.schema.cache.shared().validateDocument(bad), ...
        'did2:validation:quantityShape', label);
end
end

function testAnEntryHoldsOneValueForm(testCase)
v = sd_();
% the entry builder
verifyError(testCase, @() did2.build.statistic(v, 'Numeric', 1, 'Count', 2), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.statistic(v), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.statistic(v, 'Count', 2, 'Unit', volt_()), 'did2:build:ruleViolated');
verifyError(testCase, @() did2.build.statistic(v, 'Count', 2.5), 'did2:build:typeMismatch');
verifyError(testCase, @() did2.build.statistic(v, 'Count', -1), 'did2:build:typeMismatch');
verifyError(testCase, @() did2.build.statistic(v, 'Numeric', [1 2], 'SourceNumeric', 1), ...
    'did2:build:sizeMismatch');
verifyError(testCase, @() did2.build.statistic(v, 'Numeric', 1, 'Tolerance', [-1 1]), ...
    'did2:build:badTolerance');
verifyError(testCase, @() did2.build.statistic({v, v}, 'Numeric', 1), 'did2:build:typeMismatch');
% the shared check, on entries written by hand (the denominator first)
[p, n] = did2.schema.statisticsProblems(struct('statistics', {{}}), 1);
verifyEqual(testCase, n, 0);
verifyEmpty(testCase, p);
cases = { ...
    struct('variable', v, 'numeric', 1, 'count', 2), 'one value form'; ...
    struct('variable', v), 'no value'; ...
    struct('numeric', 1), 'no variable'; ...
    struct('variable', v, 'count', 2, 'unit', volt_()), 'a count with a unit'; ...
    struct('variable', v, 'count', -2), 'a negative count'; ...
    struct('variable', v, 'numeric', [1 2]), 'two numbers for one reading'; ...
    struct('variable', v, 'numeric', 1, 'source_numeric', [1 2]), 'two source numbers for one'; ...
    struct('variable', v, 'numeric', 1, 'tolerance', struct('minus', -1, 'plus', 0)), 'a negative bound'; ...
    struct('variable', v, 'source_numeric', 2, 'source_unit', term('om:millivolt', 'millivolt')), ...
        'no canonical and no gap'};
for k = 1:size(cases, 1)
    [p, n] = did2.schema.statisticsProblems(struct('statistics', {cases(k, 1)}), 1, 'voltage');
    verifyEqual(testCase, n, 1, cases{k, 2});
    verifyNotEmpty(testCase, p, cases{k, 2});
end
% a canonical the run's report lists as a gap is excused
e = struct('variable', v, 'source_numeric', 2, 'source_unit', term('om:millivolt', 'millivolt'));
verifyEmpty(testCase, did2.schema.statisticsProblems(struct('statistics', {{e}}), 1, 'voltage', ...
    {'voltage.statistics(1).numeric'}));
% an aggregate is one term
verifyNotEmpty(testCase, did2.schema.statisticsProblems(struct('aggregate', 'mean'), 1));
verifyNotEmpty(testCase, did2.schema.statisticsProblems(struct('aggregate', [mean_(), mean_()]), 1));
verifyEmpty(testCase, did2.schema.statisticsProblems(struct('aggregate', mean_()), 1));
% fine entries, and absent ([] from a decoded struct array) slots
good = struct('variable', {v, v}, 'numeric', {1, []}, 'count', {[], 3}, 'unit', {volt_(), []});
[p, n] = did2.schema.statisticsProblems(struct('statistics', good), 1);
verifyEqual(testCase, n, 2);
verifyEmpty(testCase, p, strjoin(p, ' | '));
end

% ===================== the validator ========================================

function testTheValidatorChecksTheFields(testCase)
for sset = testCase.TestData.sets
    useSet(testCase, sset);
    label = [sset.name ' set'];
    cache = did2.schema.cache.shared();
    mV = term('om:millivolt', 'millivolt');
    plain = did2.build.valueCell('voltage', 0.012, 'SourceValue', 12, 'SourceUnit', mV, 'Shape', 'new');
    doc = statementOf(testCase, 'voltage', plain);
    withAgg = plain;
    withAgg.aggregate = mean_();
    if ~declares('voltage')
        % an undeclared field is refused
        verifyTrue(testCase, refusedByValidator(cache, withCell(doc, 'voltage', withAgg)), label);
        continue;
    end
    cache.validateDocument(withCell(doc, 'voltage', withAgg));
    % [canonical absent only as needs info]: an aggregate is not a canonical,
    % so a cell with a source number and an aggregate but no volts is refused
    noCanon = rmfield(withAgg, 'volts');
    verifyError(testCase, @() cache.validateDocument(withCell(doc, 'voltage', noCanon)), ...
        'did2:validation:quantityShape', label);
    % one value form
    both = plain;
    both.statistics = {struct('variable', sd_(), 'numeric', 1, 'count', 2)};
    verifyError(testCase, @() cache.validateDocument(withCell(doc, 'voltage', both)), ...
        'did2:validation:quantityShape', label);
    % a statistic's undeclared slot
    odd = plain;
    odd.statistics = {struct('variable', sd_(), 'numeric', 1, 'p_value', 0.01)};
    verifyTrue(testCase, refusedByValidator(cache, withCell(doc, 'voltage', odd)), label);
end
end

% ===================== the converter ========================================

function testToCanonicalConvertsEachEntryOnItsUnit(testCase)
% the converter reads only the registry and the kind's canonical list, so
% every set converts the same
for sset = testCase.TestData.sets
    useSet(testCase, sset);
    label = [sset.name ' set'];
    mV = term('om:millivolt', 'millivolt');
    ms = term('om:millisecond-Time', 'millisecond');
    entries = { ...
        struct('variable', sd_(), 'source_numeric', 2, 'source_unit', mV), ...   % the value's unit
        struct('variable', term('STATO:0000088', 'sample size'), 'count', 12), ...   % a count
        struct('variable', term('STATO:0000035', 'range'), 'source_numeric', 5, 'source_unit', ms), ... % its own unit
        struct('variable', sd_(), 'source_numeric', 0.4), ...   % unitless
        struct('variable', sd_(), 'numeric', 0.003, 'unit', volt_())};   % already canonical
    [v, u, c] = did2.convert.toCanonical(12, mV, 'voltage', 'Statistics', entries);
    verifyEqual(testCase, v, 0.012, 'AbsTol', 1e-15);
    verifyEqual(testCase, did2.schema.curieKey(u.node), did2.schema.curieKey('om:volt'), label);
    st = c.statistics;
    verifyEqual(testCase, numel(st), 5, label);
    verifyEqual(testCase, c.statistics_reasons, repmat({''}, 1, 5), label);
    % a standard deviation in mV goes to volts with the value's factor
    verifyEqual(testCase, st{1}.numeric, 2 * c.factor, 'AbsTol', 1e-15);
    verifyEqual(testCase, st{1}.unit, u, label);
    verifyEqual(testCase, st{1}.source_numeric, 2, label);
    % a count stays a count
    verifyEqual(testCase, st{2}, entries{2}, label);
    % a registered unit that is not the kind's converts to its own canonical unit
    verifyEqual(testCase, st{3}.numeric, 0.005, 'AbsTol', 1e-15);
    verifyEqual(testCase, did2.schema.curieKey(st{3}.unit.node), did2.schema.curieKey('om:second-Time'), label);
    % unitless: the number as written, no unit
    verifyEqual(testCase, st{4}.numeric, 0.4, label);
    verifyFalse(testCase, isfield(st{4}, 'unit'), label);
    % already canonical: kept
    verifyEqual(testCase, st{5}, entries{5}, label);
    % no 'Statistics': the conversion is what it was
    [~, ~, c0] = did2.convert.toCanonical(12, mV, 'voltage');
    verifyFalse(testCase, isfield(c0, 'statistics'), label);
    % a unit the registry does not hold: refused, or (OnRefusal 'empty') kept
    % with its reason and no numeric
    bad = {struct('variable', sd_(), 'source_numeric', 2, 'source_unit', term('om:notAUnit', 'not a unit'))};
    verifyError(testCase, @() did2.convert.toCanonical(12, mV, 'voltage', 'Statistics', bad), ...
        'did2:convert:toCanonical:unknownUnit', label);
    [~, ~, c] = did2.convert.toCanonical(12, mV, 'voltage', 'Statistics', bad, 'OnRefusal', 'empty');
    verifyNotEmpty(testCase, c.statistics_reasons{1}, label);
    verifyFalse(testCase, isfield(c.statistics{1}, 'numeric') && ~isempty(c.statistics{1}.numeric), label);
    % a converted entry builds where the schema declares statistics
    if declares('voltage')
        [~, ~, c] = did2.convert.toCanonical(12, mV, 'voltage', 'Statistics', entries(1:2));
        cellV = did2.build.valueCell('voltage', 0.012, 'SourceValue', 12, 'SourceUnit', mV, ...
            'Statistics', c.statistics, 'Shape', 'new');
        statementOf(testCase, 'voltage', cellV);
    end
end
end

% ===================== the reader ===========================================

function testTheReaderReadsThemInEitherSchemaState(testCase)
mV = term('om:millivolt', 'millivolt');
for sset = testCase.TestData.sets
    useSet(testCase, sset);
    label = [sset.name ' set'];
    c = struct('volts', 0.012, 'source_unit', mV, 'source_numeric', 12, ...
        'aggregate', mean_(), 'statistics', struct('variable', {sd_(), sd_()}, ...
        'numeric', {0.002, []}, 'unit', {volt_(), []}, 'count', {[], 9}));
    r = did2.read.canonical(c, 'Class', 'voltage');
    verifyEqual(testCase, r.numbers, 0.012, label);
    verifyEqual(testCase, r.aggregate, mean_(), label);
    verifyEqual(testCase, numel(r.statistics), 2, label);
    verifyEqual(testCase, r.statistics{1}.numeric, 0.002, label);
    verifyFalse(testCase, isfield(r.statistics{1}, 'count'), [label ': an absent slot is left out']);
    verifyEqual(testCase, r.statistics{2}.count, 9, label);
    % absent: a single measurement, nothing reported beside it
    r = did2.read.canonical(rmfield(c, {'aggregate', 'statistics'}), 'Class', 'voltage');
    verifyEmpty(testCase, r.aggregate, label);
    verifyEmpty(testCase, r.statistics, label);
    % without 'Class' the canonical is still volts, not a statistic
    r = did2.read.canonical(c);
    verifyEqual(testCase, r.field, 'volts', label);
end
end

% ===================== the term registry ====================================

function testTheAggregateIsCheckedAgainstTheTermRegistry(testCase)
for sset = testCase.TestData.sets
    useSet(testCase, sset);
    if ~declares('voltage')
        continue;
    end
    prev = did2.schema.cache.strictMode('TermRegistry', true);
    restore = onCleanup(@() did2.schema.cache.strictMode('TermRegistry', prev));
    % the control: a registered aggregate builds with the check armed
    v = did2.build.valueCell('voltage', 0.012, 'Shape', 'new', 'Aggregate', mean_());
    verifyEqual(testCase, did2.schema.curieKey(v.aggregate.node), ...
        did2.schema.curieKey('NCIT:C53319'), [sset.name ' set']);
    verifyError(testCase, @() did2.build.valueCell('voltage', 0.012, 'Shape', 'new', ...
        'Aggregate', did2.build.term('NCIT:C0000000', 'not a statistic')), ...
        'did2:build:unregisteredTerm', [sset.name ' set']);
    verifyError(testCase, @() did2.build.valueCell('voltage', 0.012, 'Shape', 'new', ...
        'Statistics', did2.build.statistic(did2.build.term('STATO:9999999', 'not a statistic'), ...
        'Count', 3)), 'did2:build:unregisteredTerm', [sset.name ' set']);
    clear restore
end
end

% ===================== helpers ==============================================

function useSet(testCase, oneSet)
did2.schema.cache.setSchemaPath(oneSet.path);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(testCase.TestData.src));
end

function tf = declares(kind)
slots = did2.build.cellSlotNames(kind);
tf = any(strcmp(slots, 'aggregate')) && any(strcmp(slots, 'statistics'));
end

function doc = statementOf(testCase, kind, v)
doc = did2.build.statement('observation', did.ido.unique_id(), reg('voltage'), v, ...
    'TimeReferenceIds', {did.ido.unique_id()}, 'SessionId', testCase.TestData.sid, ...
    'ValueKind', kind);
did2.schema.cache.shared().validateDocument(doc);
end

function tf = refusedByValidator(cache, doc)
tf = false;
try
    cache.validateDocument(doc);
catch err
    tf = startsWith(err.identifier, 'did2:validation:');
end
end

function d = withCell(d, kind, v)
% D with value kind KIND's cell set to V (a flat document: the field named
% for the kind; nested: `<kind>.value`)
if isfield(d, 'base')
    d.(kind).value = v;
else
    [~, ~, name] = did2.schema.cache.shared().valueCellIn(d);
    if isempty(name); name = kind; end
    d.(name) = v;
end
end

function e = sdEntry(numeric, source)
% a standard deviation in volts, given in mV when SOURCE is not []
if isempty(source)
    e = did2.build.statistic(sd_(), 'Numeric', numeric, 'Unit', volt_());
else
    e = did2.build.statistic(sd_(), 'Numeric', numeric, 'Unit', volt_(), ...
        'SourceNumeric', source, 'SourceUnit', term('om:millivolt', 'millivolt'));
end
end

function t = sd_()
t = term('STATO:0000237', 'standard deviation');
end

function t = mean_()
t = term('NCIT:C53319', 'Arithmetic Mean');
end

function t = volt_()
t = term('om:volt', 'volt');
end

function t = term(node, name)
% the registered term for NODE as the loaded registry spells it (STATO:0000088
% is "study group population size" there); NAME when it holds none
t = did2.build.term(node, name);
try
    ix = did2.schema.termIndex();
    key = did2.schema.curieKey(node);
    if isstruct(ix) && isfield(ix, 'present') && ix.present && isKey(ix.byNode, key)
        row = ix.byNode(key);
        t = did2.build.term(char(row.node), char(row.name));
    end
catch
end
end

function t = reg(name)
t = did2.unittest.helpers.registeredTerm(name);
end

function c = asCell(x)
if iscell(x)
    c = reshape(x, 1, []);
else
    c = num2cell(reshape(x, 1, []));
end
end

function [kinds, inspected] = quantityKinds(src)
% the value kinds whose OWN cell is a quantity cell: a numeric cell (a
% `source_unit` and a `source_numeric`), or a count's. Read from each
% class's chain and own fields, never from the folder a file is in: CI loads
% a flat assembled set (tools/assemble_schema_set.py), with no `value/`
% folder. INSPECTED: the class files read, those whose chain holds `value`,
% and those that declare their own cell (the denominators)
cache = did2.schema.cache.shared();
files = did2.schema.cache.classFilesIn(src);
names = sort(files.keys());
inspected = struct('class_files', numel(names), 'in_value_chain', 0, 'own_cell', 0);
kinds = {};
for k = 1:numel(names)
    name = names{k};
    try
        chain = cache.classChain(name);
    catch
        continue;
    end
    if ~any(strcmp(cellstr(chain), 'value')) || strcmp(name, 'value')
        continue;
    end
    inspected.in_value_chain = inspected.in_value_chain + 1;
    own = asCell(cache.ownFields(name));
    def = [];
    for j = 1:numel(own)
        if isstruct(own{j}) && isfield(own{j}, 'name') && strcmp(char(own{j}.name), name)
            def = own{j};
        end
    end
    if isempty(def)
        for j = 1:numel(own)
            if isstruct(own{j}) && isfield(own{j}, 'name') && strcmp(char(own{j}.name), 'value')
                def = own{j};
            end
        end
    end
    if isempty(def) || ~isfield(def, 'fields') || isempty(def.fields)
        continue;
    end
    inspected.own_cell = inspected.own_cell + 1;
    subs = asCell(def.fields);
    slots = cellfun(@(d) char(d.name), subs, 'UniformOutput', false);
    if (any(strcmp(slots, 'source_unit')) && any(strcmp(slots, 'source_numeric'))) ...
            || (strcmp(name, 'count') && any(strcmp(slots, 'count')))
        kinds{end+1} = name; %#ok<AGROW>
    end
end
end

function defs = statisticsDefs(src)
% the two declarations: voltage's own when the loaded set declares them
% (the real thing), else the did-schema declaration copied below
defs = {};
files = did2.schema.cache.classFilesIn(src);
if files.isKey('voltage')
    s = jsondecode(fileread(files('voltage')));
    c = kindCell(s, 'voltage');
    if ~isempty(c)
        subs = asCell(c.fields);
        hit = cellfun(@(d) any(strcmp(char(d.name), {'aggregate', 'statistics'})), subs);
        if nnz(hit) == 2
            defs = subs(hit);
            return;
        end
    end
end
defs = asCell(jsondecode(declarationText()));
end

function n = editKindCell(file, kind, defs, declare)
% DECLARE: add the two fields where the kind's cell lacks them; else remove
% them. 1 when the file changed, else 0
n = 0;
s = jsondecode(fileread(file));
fields = asCell(s.fields);
at = find(cellfun(@(f) strcmp(char(f.name), kind), fields), 1);
if isempty(at)
    at = find(cellfun(@(f) strcmp(char(f.name), 'value'), fields), 1);
end
if isempty(at) || ~isfield(fields{at}, 'fields')
    return;
end
subs = asCell(fields{at}.fields);
names = cellfun(@(d) char(d.name), subs, 'UniformOutput', false);
if declare
    for k = 1:numel(defs)
        if ~any(strcmp(names, char(defs{k}.name)))
            subs{end+1} = defs{k}; %#ok<AGROW>
            n = 1;
        end
    end
else
    drop = ismember(names, {'aggregate', 'statistics'});
    n = double(any(drop));
    subs = subs(~drop);
end
if n == 0
    return;
end
fields{at}.fields = subs;
s.fields = fields;
fid = fopen(file, 'w');
if fid < 0
    error('testValueStatistics:write', 'cannot write %s', file);
end
fwrite(fid, jsonencode(s, 'PrettyPrint', true));
fclose(fid);
end

function c = kindCell(s, kind)
c = [];
fields = asCell(s.fields);
for k = 1:numel(fields)
    if strcmp(char(fields{k}.name), kind) || (isempty(c) && strcmp(char(fields{k}.name), 'value'))
        c = fields{k};
    end
end
if ~isempty(c) && ~isfield(c, 'fields')
    c = [];
end
end

function j = declarationText()
% did-schema's declaration of the two fields (value/voltage.json on main,
% 2026-12-28, documentation shortened), for a loaded set that declares
% neither
j = [ ...
    '[{"name":"aggregate","type":"ontology_term","blank_value":{"node":"","name":""},"default_v' ...
    'alue":{"node":"","name":""},"mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":fa' ...
    'lse,"queryable":true,"ontology":null,"documentation":"Declared for this test as did-schema' ...
    ' declares it ([a value carries its statistics]).","constraints":{"binding":{"root":"did_va' ...
    'lue_aggregate","expansion":"value_set","values":[{"node":"NCIT:C53319","name":"Arithmetic ' ...
    'Mean"},{"node":"NCIT:C28007","name":"Median"},{"node":"STATO:0000151","name":"maximum obse' ...
    'rved value"},{"node":"STATO:0000150","name":"minimum observed value"}],"strength":"preferr' ...
    'ed","source":"value_set"}},"fields":[{"name":"node","type":"char","blank_value":"","defaul' ...
    't_value":"","mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":false,"queryable":' ...
    'true,"ontology":null,"documentation":"Declared for this test as did-schema declares it ([a' ...
    ' value carries its statistics]).","constraints":{}},{"name":"name","type":"char","blank_va' ...
    'lue":"","default_value":"","mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":fal' ...
    'se,"queryable":true,"ontology":null,"documentation":"Declared for this test as did-schema ' ...
    'declares it ([a value carries its statistics]).","constraints":{}}]},{"name":"statistics",' ...
    '"type":"structure","blank_value":[],"default_value":[],"mustBeNonEmpty":false,"mustBeScala' ...
    'r":false,"mustNotHaveNaN":false,"queryable":true,"ontology":null,"documentation":"Declared' ...
    ' for this test as did-schema declares it ([a value carries its statistics]).","constraints' ...
    '":{},"fields":[{"name":"variable","type":"ontology_term","blank_value":{"node":"","name":"' ...
    '"},"default_value":{"node":"","name":""},"mustBeNonEmpty":true,"mustBeScalar":true,"mustNo' ...
    'tHaveNaN":false,"queryable":true,"ontology":null,"documentation":"Declared for this test a' ...
    's did-schema declares it ([a value carries its statistics]).","constraints":{"binding":{"s' ...
    'trength":"required","node_form":"curie"}},"fields":[{"name":"node","type":"char","blank_va' ...
    'lue":"","default_value":"","mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":fal' ...
    'se,"queryable":true,"ontology":null,"documentation":"Declared for this test as did-schema ' ...
    'declares it ([a value carries its statistics]).","constraints":{}},{"name":"name","type":"' ...
    'char","blank_value":"","default_value":"","mustBeNonEmpty":false,"mustBeScalar":true,"must' ...
    'NotHaveNaN":false,"queryable":true,"ontology":null,"documentation":"Declared for this test' ...
    ' as did-schema declares it ([a value carries its statistics]).","constraints":{}}]},{"name' ...
    '":"unit","type":"ontology_term","blank_value":{"node":"","name":""},"default_value":{"node' ...
    '":"","name":""},"mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":false,"queryab' ...
    'le":true,"ontology":null,"documentation":"Declared for this test as did-schema declares it' ...
    ' ([a value carries its statistics]).","constraints":{"binding":{"strength":"preferred","no' ...
    'de_form":"curie"}},"fields":[{"name":"node","type":"char","blank_value":"","default_value"' ...
    ':"","mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":false,"queryable":true,"on' ...
    'tology":null,"documentation":"Declared for this test as did-schema declares it ([a value c' ...
    'arries its statistics]).","constraints":{}},{"name":"name","type":"char","blank_value":"",' ...
    '"default_value":"","mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":false,"quer' ...
    'yable":true,"ontology":null,"documentation":"Declared for this test as did-schema declares' ...
    ' it ([a value carries its statistics]).","constraints":{}}]},{"name":"source_unit","type":' ...
    '"ontology_term","blank_value":{"node":"","name":""},"default_value":{"node":"","name":""},' ...
    '"mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":false,"queryable":true,"ontolo' ...
    'gy":null,"documentation":"Declared for this test as did-schema declares it ([a value carri' ...
    'es its statistics]).","constraints":{"binding":{"strength":"preferred","node_form":"curie"' ...
    '}},"fields":[{"name":"node","type":"char","blank_value":"","default_value":"","mustBeNonEm' ...
    'pty":false,"mustBeScalar":true,"mustNotHaveNaN":false,"queryable":true,"ontology":null,"do' ...
    'cumentation":"Declared for this test as did-schema declares it ([a value carries its stati' ...
    'stics]).","constraints":{}},{"name":"name","type":"char","blank_value":"","default_value":' ...
    '"","mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":false,"queryable":true,"ont' ...
    'ology":null,"documentation":"Declared for this test as did-schema declares it ([a value ca' ...
    'rries its statistics]).","constraints":{}}]},{"name":"approximate","type":"boolean","blank' ...
    '_value":false,"default_value":false,"mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHav' ...
    'eNaN":false,"queryable":true,"ontology":null,"documentation":"Declared for this test as di' ...
    'd-schema declares it ([a value carries its statistics]).","constraints":{}},{"name":"numer' ...
    'ic","type":"matrix","blank_value":[],"default_value":[],"mustBeNonEmpty":false,"mustBeScal' ...
    'ar":false,"mustNotHaveNaN":false,"queryable":false,"ontology":null,"documentation":"Declar' ...
    'ed for this test as did-schema declares it ([a value carries its statistics]).","constrain' ...
    'ts":{}},{"name":"source_numeric","type":"matrix","blank_value":[],"default_value":[],"must' ...
    'BeNonEmpty":false,"mustBeScalar":false,"mustNotHaveNaN":false,"queryable":true,"ontology":' ...
    'null,"documentation":"Declared for this test as did-schema declares it ([a value carries i' ...
    'ts statistics]).","constraints":{}},{"name":"tolerance","type":"structure","blank_value":{' ...
    '},"default_value":{},"mustBeNonEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":false,"qu' ...
    'eryable":false,"ontology":null,"documentation":"Declared for this test as did-schema decla' ...
    'res it ([a value carries its statistics]).","constraints":{},"fields":[{"name":"minus","ty' ...
    'pe":"double","blank_value":0.0,"default_value":0.0,"mustBeNonEmpty":false,"mustBeScalar":t' ...
    'rue,"mustNotHaveNaN":false,"queryable":false,"ontology":null,"documentation":"Declared for' ...
    ' this test as did-schema declares it ([a value carries its statistics]).","constraints":{"' ...
    'minimum":0}},{"name":"plus","type":"double","blank_value":0.0,"default_value":0.0,"mustBeN' ...
    'onEmpty":false,"mustBeScalar":true,"mustNotHaveNaN":false,"queryable":false,"ontology":nul' ...
    'l,"documentation":"Declared for this test as did-schema declares it ([a value carries its ' ...
    'statistics]).","constraints":{"minimum":0}}]},{"name":"count","type":"integer","blank_valu' ...
    'e":0,"default_value":0,"mustBeNonEmpty":false,"mustBeScalar":false,"mustNotHaveNaN":false,' ...
    '"queryable":true,"ontology":null,"documentation":"Declared for this test as did-schema dec' ...
    'lares it ([a value carries its statistics]).","constraints":{}}]}]' ...
    ];
end
