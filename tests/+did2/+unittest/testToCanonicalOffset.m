function tests = testToCanonicalOffset
%TESTTOCANONICALOFFSET did2.convert.toCanonical converts a unit with an offset.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md [common units are
%   registered] (Jess Haley, 2026-12-27): "kelvin and [degree Fahrenheit]
%   need an offset rule so DID-matlab `did2.convert.toCanonical` converts
%   temperature, and the converter lands first (CLAUDE.md section 3)".
%   VH-Lab/DID-matlab#743; the registry rows are
%   Waltham-Data-Science/did-schema#659.
%
%   THE RULE: canonical = factor * value + offset, the factor and the offset
%   both the unit's term registry row's (`factor`, `offset`; a row with no
%   `offset` has 0). Kelvin to degree Celsius is factor 1, offset -273.15;
%   degree Fahrenheit is factor 5/9, offset -160/9.
%
%   setupOnce copies the loaded schema set and, in the COPY only, adds a
%   kelvin row (om:kelvin) and a degree Fahrenheit row (om:degreeFahrenheit)
%   to the term registry, each with canonical_unit degree Celsius, unless the
%   registry already holds the node (did-schema#659 adds them after this
%   lands; once it has, these tests read did-schema's own rows). The copy's
%   registry is written with jsonencode: it is data, not a class under test.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).
%
%   Run with:  results = runtests('did2.unittest.testToCanonicalOffset');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping toCanonical offset tests');
src = did2.schema.cache.shared().schemaPath;
ix = did2.schema.termIndex();
assumeTrue(testCase, isstruct(ix) && ix.present, 'the schema in use has no term registry');
assumeTrue(testCase, isKey(ix.byNode, did2.schema.curieKey('om:degreeCelsius')), ...
    'the term registry in use has no degree Celsius row');
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
addTemperatureRows(fullfile(tmp, 'term_registry_meta.json'), ix);
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ---- converting ---------------------------------------------------------------

function testAKelvinIsADegreeCelsiusLess273(testCase)
k = did2.build.term('om:kelvin', 'kelvin');
[v, u, c] = did2.convert.toCanonical([273.15 310.15 NaN], k, 'temperature');
verifyEqual(testCase, v, [0 37 NaN], 'AbsTol', 1e-9);
verifyEqual(testCase, u.node, 'om:degreeCelsius');
verifyEqual(testCase, c.field, 'celsius');
verifyEqual(testCase, c.factor, 1);
verifyEqual(testCase, c.offset, -273.15, 'AbsTol', 1e-12);
verifyEqual(testCase, c.source_value, [273.15 310.15 NaN], 'the source value is kept');
verifyEqual(testCase, c.source_unit.node, 'om:kelvin');
verifyEqual(testCase, c.reason, '');
end

function testADegreeFahrenheitConvertsWithFactorAndOffset(testCase)
f = did2.build.term('om:degreeFahrenheit', 'degree Fahrenheit');
[v, u, c] = did2.convert.toCanonical([32 212 98.6 -40], f, 'temperature');
verifyEqual(testCase, v, [0 100 37 -40], 'AbsTol', 1e-9);
verifyEqual(testCase, u.node, 'om:degreeCelsius');
verifyEqual(testCase, c.field, 'celsius');
verifyEqual(testCase, c.factor, 5/9, 'AbsTol', 1e-12);
verifyEqual(testCase, c.offset, -160/9, 'AbsTol', 1e-9);
end

function testWithNoKindTheOffsetIsStillApplied(testCase)
[v, u] = did2.convert.toCanonical(300, did2.build.term('om:kelvin', ''), '');
verifyEqual(testCase, v, 26.85, 'AbsTol', 1e-9);
verifyEqual(testCase, u.node, 'om:degreeCelsius');
end

function testAskingForTheFactorGivesTheOffsetToo(testCase)
% VALUE [] asks only for the conversion: a caller that multiplies by the
% factor itself must also add the offset
[v, ~, c] = did2.convert.toCanonical([], did2.build.term('om:kelvin', ''), 'temperature');
verifyEmpty(testCase, v);
verifyEqual(testCase, c.factor, 1);
verifyEqual(testCase, c.offset, -273.15, 'AbsTol', 1e-12);
end

% ---- CONTROLS: no offset where the row gives none ------------------------------

function testACelsiusIsItsOwnWithOffsetZero(testCase)
[v, ~, c] = did2.convert.toCanonical(22, did2.build.term('om:degreeCelsius', ''), 'temperature');
verifyEqual(testCase, v, 22);
verifyEqual(testCase, c.factor, 1);
verifyEqual(testCase, c.offset, 0);
end

function testAFactorOnlyUnitHasOffsetZero(testCase)
[v, ~, c] = did2.convert.toCanonical(250, did2.build.term('om:millisecond-Time', ''), 'time');
verifyEqual(testCase, v, 0.25);
verifyEqual(testCase, c.offset, 0);
[~, ~, c] = did2.convert.toCanonical(50, did2.build.term('om:percent', 'percent'), 'fraction');
verifyEqual(testCase, c.offset, 0, 'a percent is a fraction x0.01, no offset');
end

function testARefusalHasNoOffset(testCase)
[~, ~, c] = did2.convert.toCanonical(1, did2.build.term('om:kelvin', ''), 'time', ...
    'OnRefusal', 'empty');
verifyEmpty(testCase, c.factor);
verifyEmpty(testCase, c.offset);
verifyEqual(testCase, c.identifier, 'did2:convert:toCanonical:wrongKind');
end

% ---- statistics: an offset unit is refused, never guessed -----------------------

function testAStatisticInAnOffsetUnitIsRefused(testCase)
% a standard deviation of 2 kelvin is 2 degrees Celsius (a spread), the low
% end of a range at 300 kelvin is 26.85 (a level): the entry does not say
% which, so it is not converted
k = did2.build.term('om:kelvin', 'kelvin');
e = struct('variable', did2.build.term('', 'standard deviation'), ...
    'source_numeric', 2, 'source_unit', k);
verifyError(testCase, @() did2.convert.toCanonical(310.15, k, 'temperature', ...
    'Statistics', e), 'did2:convert:toCanonical:offsetStatistic');
[v, ~, c] = did2.convert.toCanonical(310.15, k, 'temperature', 'Statistics', e, ...
    'OnRefusal', 'empty');
verifyEqual(testCase, v, 37, 'AbsTol', 1e-9, 'the value itself still converts');
verifyFalse(testCase, isfield(c.statistics{1}, 'numeric') && ~isempty(c.statistics{1}.numeric), ...
    'the refused entry gets no numeric');
verifySubstring(testCase, c.statistics_reasons{1}, 'offset');
end

function testAStatisticInAFactorUnitStillConverts(testCase)
% CONTROL: a statistic in millivolts beside a value in millivolts
mv = did2.build.term('om:millivolt', 'millivolt');
e = struct('variable', did2.build.term('', 'standard deviation'), ...
    'source_numeric', 2, 'source_unit', mv);
[~, ~, c] = did2.convert.toCanonical(10, mv, 'voltage', 'Statistics', e);
verifyEqual(testCase, c.statistics{1}.numeric, 0.002, 'AbsTol', 1e-15);
verifyEqual(testCase, c.statistics_reasons{1}, '');
end

% ===================== helpers ===============================================

function addTemperatureRows(file, ix)
% add the kelvin and degree Fahrenheit rows to the registry copy FILE, unless
% the loaded registry IX already holds the node
reg = jsondecode(fileread(file));
terms = reg.terms;
if isstruct(terms)
    terms = num2cell(reshape(terms, 1, []));
end
terms = reshape(terms, 1, []);
celsius = struct('node', 'om:degreeCelsius', 'name', 'degree Celsius');
rows = { ...
    'om:kelvin', 'kelvin', 1, -273.15; ...
    'om:degreeFahrenheit', 'degree Fahrenheit', 5/9, -160/9};
for r = 1:size(rows, 1)
    if isKey(ix.byNode, did2.schema.curieKey(rows{r, 1}))
        continue;   % did-schema holds it: its own row is tested
    end
    terms{end+1} = struct('name', rows{r, 2}, 'node', rows{r, 1}, ...
        'definition', 'added for testToCanonicalOffset', 'status', 'decided', ...
        'obsolete', false, 'number_unit', false, 'canonical_unit', celsius, ...
        'factor', rows{r, 3}, 'offset', rows{r, 4}, ...
        'equivalent', {{}}, 'synonyms', {{}}); %#ok<AGROW>
end
reg.terms = terms;
fid = fopen(file, 'w');
if fid < 0
    error('testToCanonicalOffset:write', 'cannot write %s', file);
end
fwrite(fid, unicode2native(jsonencode(reg), 'UTF-8'));
fclose(fid);
end
