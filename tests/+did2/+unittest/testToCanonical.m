function tests = testToCanonical
%TESTTOCANONICAL did2.convert.toCanonical converts through the term registry.
%
%   did-schema #602; [units convert through the registry] (Jess Haley,
%   2026-12-21): one conversion function reads the term registry's
%   canonical_unit and factor; the migrators convert through it, keeping the
%   source value and unit; a percent converts to a fraction (factor 0.01)
%   except where the value kind's canonical unit is itself percent (humidity).
%
%   Run on the schema in DID_SCHEMA_PATH (the shared cache); each test is
%   skipped (assumption) when that schema has no term registry.
%
%   THE FACTORS THE MIGRATORS USED ARE PINNED (testTheMigratorFactorsAreTheRegistrys):
%   until 2026-12-21 jSourceUnit, jLightsheetCanonicalUnit, jDoseValue,
%   jTreatmentAnchor and virus_injection each held their own factors; those
%   numbers are written here as they were, and the registry must give each
%   one exactly, so moving the conversion to the registry changes no
%   migrated value.
%
%   THE DOSE UNITS ([dose units are registered], Jess Haley, 2026-12-21): the
%   spellings jDoseValue converted with its own table are registry synonyms
%   whose rows give the same factors; those tests are skipped (assumption) on
%   a did-schema whose registry predates the rows.
%
%   UNVERIFIED: written without MATLAB (none in the authoring environment).
%
%   Run with:  results = runtests('did2.unittest.testToCanonical');

tests = functiontests(localfunctions);
end

function setup(testCase)
ix = did2.schema.termIndex();
assumeTrue(testCase, isstruct(ix) && ix.present, 'the schema in use has no term registry');
end

% ---- converting --------------------------------------------------------------

function testAMillisecondIsAThousandthOfASecond(testCase)
ms = did2.build.term('om:millisecond-Time', 'millisecond');
[v, u, c] = did2.convert.toCanonical([250 NaN], ms, 'time');
verifyEqual(testCase, v, [0.25 NaN]);
verifyEqual(testCase, u, struct('node', 'om:second-Time', 'name', 'second'));
verifyEqual(testCase, c.field, 'seconds');
verifyEqual(testCase, c.factor, 1e-3);
verifyEqual(testCase, c.source_value, [250 NaN], 'the source value is kept');
verifyEqual(testCase, c.source_unit, ms, 'the source unit is kept, as its registered term');
verifyEqual(testCase, c.reason, '');
end

function testACanonicalUnitIsItsOwnWithFactorOne(testCase)
[v, u, c] = did2.convert.toCanonical(3, did2.build.term('om:volt', ''), 'voltage');
verifyEqual(testCase, v, 3);
verifyEqual(testCase, u.node, 'om:volt');
verifyEqual(testCase, c.field, 'volts');
verifyEqual(testCase, c.factor, 1);
verifyEqual(testCase, c.source_unit.name, 'volt', 'a node given alone reads its registered name');
end

function testAConcentrationGoesInTheSlotOfItsCanonicalUnit(testCase)
pvv = did2.build.term('NCIT:C48571', 'Percent Volume per Volume');
[v, u, c] = did2.convert.toCanonical(5, pvv, 'concentration');
verifyEqual(testCase, v, 0.05, 'AbsTol', 1e-15);
verifyEqual(testCase, u.node, 'NCIT:C105495');
verifyEqual(testCase, c.field, 'liters_per_liter');
[~, ~, c] = did2.convert.toCanonical(1e-5, did2.build.term('om:molar', 'molar'), 'concentration');
verifyEqual(testCase, c.field, 'molar');
end

function testWithNoKindTheUnitsOwnCanonicalIsGiven(testCase)
[v, u, c] = did2.convert.toCanonical(2, did2.build.term('om:hour', 'hour'), '');
verifyEqual(testCase, v, 7200);
verifyEqual(testCase, u.node, 'om:second-Time');
verifyEqual(testCase, c.field, '');
end

function testAUnitIsFoundByItsRegisteredNameOrSynonym(testCase)
[v, u] = did2.convert.toCanonical(1, 'millisecond', 'time');
verifyEqual(testCase, v, 1e-3);
verifyEqual(testCase, u.node, 'om:second-Time');
% 'Hz' is a registered synonym of om:hertz
[v, ~, c] = did2.convert.toCanonical(40, 'Hz', 'frequency');
verifyEqual(testCase, v, 40);
verifyEqual(testCase, c.source_unit.node, 'om:hertz');
end

% ---- percent -------------------------------------------------------------------

function testAPercentIsAFraction(testCase)
pc = did2.build.term('om:percent', 'percent');
[v, u, c] = did2.convert.toCanonical([50 5], pc, 'fraction');
verifyEqual(testCase, v, [0.5 0.05], 'AbsTol', 1e-15);
verifyEqual(testCase, u.node, 'om:one');
verifyEqual(testCase, c.field, 'fraction');
verifyEqual(testCase, c.factor, 0.01);
verifyEqual(testCase, c.source_value, [50 5]);
verifyEqual(testCase, c.source_unit.node, 'om:percent');
% with no kind, a percent is a fraction too
[v, u] = did2.convert.toCanonical(50, pc, '');
verifyEqual(testCase, v, 0.5, 'AbsTol', 1e-15);
verifyEqual(testCase, u.node, 'om:one');
end

function testAHumidityPercentStaysPercent(testCase)
pc = did2.build.term('om:percent', 'percent');
[v, u, c] = did2.convert.toCanonical(55, pc, 'humidity');
verifyEqual(testCase, v, 55);
verifyEqual(testCase, u.node, 'om:percent');
verifyEqual(testCase, c.field, 'percent_relative_humidity');
verifyEqual(testCase, c.factor, 1);
end

% ---- refusals (never a guess) -----------------------------------------------------

function testAnUnknownUnitIsRefused(testCase)
verifyError(testCase, @() did2.convert.toCanonical(1, ...
    did2.build.term('om:furlong', 'furlong'), 'length'), 'did2:convert:toCanonical:unknownUnit');
% a v1 spelling is not guessed: the caller maps it to its term first
verifyError(testCase, @() did2.convert.toCanonical(1, 'mV', 'voltage'), ...
    'did2:convert:toCanonical:unknownUnit');
end

function testARowWithNoConversionIsRefused(testCase)
% NCIT:C25150 "Age" is registered with canonical_unit false
verifyError(testCase, @() did2.convert.toCanonical(1, ...
    did2.build.term('NCIT:C25150', 'Age'), ''), 'did2:convert:toCanonical:unconvertible');
end

function testAUnitOfAnotherKindIsRefused(testCase)
verifyError(testCase, @() did2.convert.toCanonical(1, ...
    did2.build.term('om:millisecond-Time', 'millisecond'), 'voltage'), ...
    'did2:convert:toCanonical:wrongKind');
% a percent is a fraction, not a concentration
verifyError(testCase, @() did2.convert.toCanonical(1, ...
    did2.build.term('om:percent', 'percent'), 'concentration'), ...
    'did2:convert:toCanonical:wrongKind');
end

function testAKindWithNoCanonicalIsRefused(testCase)
verifyError(testCase, @() did2.convert.toCanonical(1, ...
    did2.build.term('om:second-Time', 'second'), 'count'), ...
    'did2:convert:toCanonical:noCanonical');
end

function testARefusalCanBeAskedForAsAReason(testCase)
[v, u, c] = did2.convert.toCanonical(1, did2.build.term('om:furlong', 'furlong'), ...
    'length', 'OnRefusal', 'empty');
verifyEmpty(testCase, v);
verifyEmpty(testCase, u);
verifyEmpty(testCase, c.factor);
verifyEqual(testCase, c.identifier, 'did2:convert:toCanonical:unknownUnit');
verifyTrue(testCase, contains(c.reason, 'om:furlong'));
verifyEqual(testCase, c.source_value, 1, 'the source value is still kept');
end

function testAGivenCanonicalListIsUsed(testCase)
% dose.amount_per_body_mass's grams_per_gram is not a value class's canonical
perMass = struct('field', 'grams_per_gram', ...
    'unit', struct('node', 'om:gramPerGram', 'name', 'gram per gram'));
[v, ~, c] = did2.convert.toCanonical(1, ...
    did2.build.term('SNOMEDCT:396163008', ''), perMass);
verifyEqual(testCase, v, 1e-6);
verifyEqual(testCase, c.field, 'grams_per_gram');
end

% ---- the migrators' former factors are the registry's -------------------------------

function testTheMigratorFactorsAreTheRegistrys(testCase)
% {node, value kind, the factor the migrator's own table held, its field};
% concentration rows name their slot
F = { ...
    'om:volt', 'voltage', 1, 'volts'; ...
    'om:millivolt', 'voltage', 1e-3, 'volts'; ...
    'om:microvolt', 'voltage', 1e-6, 'volts'; ...
    'om:second-Time', 'time', 1, 'seconds'; ...
    'om:millisecond-Time', 'time', 1e-3, 'seconds'; ...
    'om:microsecond-Time', 'time', 1e-6, 'seconds'; ...
    'om:nanosecond-Time', 'time', 1e-9, 'seconds'; ...
    'om:minute-Time', 'time', 60, 'seconds'; ...
    'om:hour', 'time', 3600, 'seconds'; ...
    'om:day', 'time', 86400, 'seconds'; ...
    'om:metre', 'length', 1, 'meters'; ...
    'om:centimetre', 'length', 1e-2, 'meters'; ...
    'om:millimetre', 'length', 1e-3, 'meters'; ...
    'om:micrometre', 'length', 1e-6, 'meters'; ...
    'om:nanometre', 'length', 1e-9, 'meters'; ...
    'om:angstrom', 'length', 1e-10, 'meters'; ...
    'om:gram', 'mass', 1, 'grams'; ...
    'om:milligram', 'mass', 1e-3, 'grams'; ...
    'om:kilogram', 'mass', 1e3, 'grams'; ...
    'om:hertz', 'frequency', 1, 'hertz'; ...
    'om:kilohertz', 'frequency', 1e3, 'hertz'; ...
    'om:degree', 'angle', 1, 'degrees'; ...
    'om:radian', 'angle', 180/pi, 'degrees'; ...
    'om:degreeCelsius', 'temperature', 1, 'celsius'; ...
    'om:litre', 'volume', 1, 'liters'; ...
    'om:millilitre', 'volume', 1e-3, 'liters'; ...
    'om:microlitre', 'volume', 1e-6, 'liters'; ...
    'om:ampere', 'current', 1, 'amperes'; ...
    'om:milliampere', 'current', 1e-3, 'amperes'; ...
    'om:microampere', 'current', 1e-6, 'amperes'; ...
    'om:nanoampere', 'current', 1e-9, 'amperes'; ...
    'om:picoampere', 'current', 1e-12, 'amperes'; ...
    'om:molar', 'concentration', 1, 'molar'; ...
    'NCIT:C48571', 'concentration', 0.01, 'liters_per_liter'; ...
    'om:mole', 'substance_amount', 1, 'moles'};
for k = 1:size(F, 1)
    [~, ~, c] = did2.convert.toCanonical([], did2.build.term(F{k, 1}, ''), F{k, 2});
    verifyEqual(testCase, c.factor, F{k, 3}, sprintf('%s: the registry''s factor is the migrator''s', F{k, 1}));
    verifyEqual(testCase, c.field, F{k, 4}, F{k, 1});
end
end

% ---- the dose units ([dose units are registered], Jess Haley, 2026-12-21) ---------------

function testTheDoseSpellingsAreTheRegistrys(testCase)
% every spelling jDoseValue's own table held until 2026-12-21, with that
% table's factor, now a registered synonym whose row gives the same factor;
% skipped on a did-schema whose registry predates the rows (did-schema #602)
assumeRegistryHolds(testCase, 'om:millimole');
mu = char(181);
% spelling, canonical unit node, factor jDoseValue held
D = { ...
    'mg/kg',      'om:gramPerGram',           1e-6; ...
    'g/kg',       'om:gramPerGram',           1e-3; ...
    'ug/kg',      'om:gramPerGram',           1e-9; ...
    [mu 'g/kg'],  'om:gramPerGram',           1e-9; ...
    'ng/kg',      'om:gramPerGram',           1e-12; ...
    'mL/kg',      'om:cubicMetrePerKilogram', 1e-6; ...
    'ml/kg',      'om:cubicMetrePerKilogram', 1e-6; ...
    'uL/kg',      'om:cubicMetrePerKilogram', 1e-9; ...
    'ul/kg',      'om:cubicMetrePerKilogram', 1e-9; ...
    'uL/g',       'om:cubicMetrePerKilogram', 1e-6; ...
    'ul/g',       'om:cubicMetrePerKilogram', 1e-6; ...
    'mol/kg',     'NCIT:C68893',              1e-3; ...
    'mmol/kg',    'NCIT:C68893',              1e-6; ...
    'mol',        'om:mole',                  1; ...
    'mmol',       'om:mole',                  1e-3; ...
    'umol',       'om:mole',                  1e-6; ...
    [mu 'mol'],   'om:mole',                  1e-6; ...
    'nmol',       'om:mole',                  1e-9; ...
    'pmol',       'om:mole',                  1e-12};
for k = 1:size(D, 1)
    [v, u, c] = did2.convert.toCanonical(2, D{k, 1}, '');
    verifyEqual(testCase, u.node, D{k, 2}, D{k, 1});
    verifyEqual(testCase, c.factor, D{k, 3}, D{k, 1});
    verifyEqual(testCase, v, 2 * D{k, 3}, D{k, 1});
    verifyNotEmpty(testCase, c.source_unit.node, [D{k, 1} ': the spelling reads as its registered term']);
end
end

function testTheDoseCanonicalUnitsAreTheirOwn(testCase)
assumeRegistryHolds(testCase, 'om:cubicMetrePerKilogram');
for n = {'om:cubicMetrePerKilogram', 'NCIT:C68893'}
    [~, u, c] = did2.convert.toCanonical([], did2.build.term(n{1}, ''), '');
    verifyEqual(testCase, u.node, n{1});
    verifyEqual(testCase, c.factor, 1);
end
end

function testUOFractionIsAFractionOfOne(testCase)
% UO:0000191 "fraction" converts to the fraction kind's om:one, factor 1
assumeRegistryHolds(testCase, 'om:cubicMetrePerKilogram');   % the same did-schema change
[v, u, c] = did2.convert.toCanonical(0.25, did2.build.term('UO:0000191', 'fraction'), 'fraction');
verifyEqual(testCase, v, 0.25);
verifyEqual(testCase, u.node, 'om:one');
verifyEqual(testCase, c.field, 'fraction');
verifyEqual(testCase, c.factor, 1);
end

function assumeRegistryHolds(testCase, node)
ix = did2.schema.termIndex();
assumeTrue(testCase, isKey(ix.byNode, did2.schema.curieKey(node)), ...
    sprintf('the term registry in use predates %s (did-schema #602)', node));
end
