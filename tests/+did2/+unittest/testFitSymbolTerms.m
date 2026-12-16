function tests = testFitSymbolTerms
%TESTFITSYMBOLTERMS A tuning fit's symbols get their registered terms, and a
%   fit with an equation names every symbol.
%
%   Decided by Jess Haley, 2026-12-03, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; tracked in
%   Waltham-Data-Science/did-schema#474:
%     [fit symbols need term nodes]  every model-fit term field holds a
%                                    registered term; G2 the writer's symbol
%                                    goes in `symbol`; G3 all four lists
%     [a fit with an equation names every symbol]  S1 every coefficient and
%                                    constraint of a fit with an `equation`
%                                    carries a `symbol`, unique within the fit
%                                    (a rule); S2 the independent and
%                                    dependent variables carry `symbol` too
%     [fit terms name their meaning], [difference of Gaussians named added
%     and subtracted], [fit symbol terms batch 1] (U5: the response is `R`;
%     the cubic spline writes no symbol), [fit symbol terms batch 2] (Z1),
%     [fit symbol terms list 1], [fit symbol terms list 2] (A4), [fit symbol
%     scope] (the five models below only).
%   Decided by Jess Haley, 2026-12-04, the same document; tracked in
%   Waltham-Data-Science/did-schema#477:
%     [Priebe speed fit terms], [Priebe speed fit definitions]  the Priebe
%                                    speed fit's seven coefficients: A
%                                    EMPTY:0000469, zeta 0000488, xi 0000487,
%                                    sigma_sf 0000485, sigma_tf 0000486, sf0
%                                    0000483, tf0 0000484 (empty-ontology
%                                    #58); two independent variables, SF
%                                    (NCIT:C75389) and TF (NCIT:C25515); xi
%                                    held at 0 and 1 by the no-speed and
%                                    full-speed fits.
%
%   EXPECTED below is the decided symbol -> term table, written out here from
%   the decision lines (and the registered nodes, did-schema #487;
%   empty-ontology V2 391f53af), not read from did2.convert.tuningFitModels,
%   so the test does not share the code's premise.
%
%   THE v1 DOCUMENTS ARE THE WRITERS' OWN OUTPUT (tests/+did2/fixtures/
%   ndi_writer_outputs; testRawV1RoundTripTuning has their provenance):
%   oridirtuning_calc (double Gaussian), contrasttuning_calc and
%   contrastsensitivity_calc (Naka-Rushton RB / RBN / RBNS), and
%   spatial_frequency_tuning_calc and temporal_frequency_tuning_calc
%   (difference of Gaussians, Movshon 2005 with and without C = 0,
%   log-Gaussian, cubic spline), and speedtuning_calc (the Priebe speed
%   fit, three blocks). The migrated fits are written by term only
%   once the loaded schema declares `symbol` (siblings first); on a schema
%   without it those tests are FILTERED (assumeFail) with a message, never
%   passed silently. The denominator (fits inspected, per model) is printed.
%
%   The rule name `fit_symbols_named` is Proposed (not decided); no class
%   declares it yet, so its dispatch is tested on a copy of the schema that
%   declares it on tuning_curve.
%
%   Run with:  results = runtests('did2.unittest.testFitSymbolTerms');

tests = functiontests(localfunctions);
end

% ===================== the table ===========================================

function testTheTableIsTheDecidedTable(testCase)
X = expected();
rows = did2.convert.tuningFitModels();
verifyNotEmpty(testCase, rows, 'tuningFitModels returned no rows');
fprintf('testFitSymbolTerms: %d model row(s) in tuningFitModels\n', numel(rows));
for r = 1:numel(rows)
    row = rows(r);
    verifyEqual(testCase, numel(row.terms), numel(row.symbols), [row.stem ': one term per symbol']);
    for k = 1:min(numel(row.terms), numel(row.symbols))
        sym = row.symbols{k};
        verifyTrue(testCase, isKey(X.coef, sym), sprintf('%s: symbol %s has no decided term', row.stem, sym));
        if ~isKey(X.coef, sym)
            continue;
        end
        want = X.coef(sym);
        % the log-Gaussian `c` and `a` and Movshon `C` are told apart by model
        if strcmp(row.node, 'EMPTY:0000444') && isKey(X.logGaussian, sym)
            want = X.logGaussian(sym);
        end
        verifyEqual(testCase, row.terms(k).node, want, sprintf('%s: %s', row.stem, sym));
        verifyTrue(testCase, isToken(row.equation, sym), ...
            sprintf('%s: %s is not a symbol of "%s"', row.stem, sym, row.equation));
    end
    if isempty(row.equation)
        verifyEmpty(testCase, row.symbols, [row.stem ': no equation, no symbols']);
        verifyEmpty(testCase, row.independentSymbol, [row.stem ': no equation, no independent symbol']);
        verifyEmpty(testCase, row.responseSymbol, [row.stem ': U5, the spline writes no symbol']);
    else
        verifyEqual(testCase, row.responseSymbol, 'R', [row.stem ': U5']);
        verifyTrue(testCase, isToken(row.equation, 'R'), [row.stem ': R in the equation']);
        isym = cellstr(row.independentSymbol);
        verifyEqual(testCase, isym, cellstr(X.independentSymbol(row.node)), [row.stem ': independent symbols']);
        for j = 1:numel(isym)
            verifyTrue(testCase, isToken(row.equation, isym{j}), ...
                sprintf('%s: independent symbol %s in "%s"', row.stem, isym{j}, row.equation));
        end
    end
    for c = 1:size(row.constraints, 1)
        verifyTrue(testCase, any(strcmp(row.symbols, row.constraints{c, 1})), ...
            sprintf('%s: constraint %s is a symbol of the model', row.stem, row.constraints{c, 1}));
    end
end
fams = {'contrast', 'oridir', 'sf', 'tf', 'speed'};
for f = 1:numel(fams)
    [~, iv] = did2.convert.tuningFitModels(fams{f});
    verifyEqual(testCase, {iv.node}, cellstr(X.independent.(fams{f})), fams{f});
end
% [Priebe speed fit terms]: the three speed blocks are one model, told apart
% by xi held at nothing, 0 and 1
sp = did2.convert.tuningFitModels('speed');
verifyEqual(testCase, sort({sp.stem}), sort({'Priebe_fit', 'Priebe_fit_no_speed', 'Priebe_fit_fullspeed'}));
verifyTrue(testCase, all(strcmp({sp.node}, 'EMPTY:0000462')), 'speed: one model');
for r = 1:numel(sp)
    verifyEqual(testCase, sp(r).symbols, {'A', 'zeta', 'xi', 'sigma_sf', 'sigma_tf', 'sf0', 'tf0'}, ...
        [sp(r).stem ': the writer''s stored order (tuningfunc.m P)']);
    switch sp(r).stem
        case 'Priebe_fit'
            verifyEmpty(testCase, sp(r).constraints, sp(r).stem);
        case 'Priebe_fit_no_speed'
            verifyEqual(testCase, sp(r).constraints, {'xi', 0}, sp(r).stem);
        case 'Priebe_fit_fullspeed'
            verifyEqual(testCase, sp(r).constraints, {'xi', 1}, sp(r).stem);
    end
end
end

function testEveryTableTermIsRegistered(testCase)
ix = did2.schema.termIndex();
assumeTrue(testCase, ix.present, 'the loaded schema has no term registry');
rows = did2.convert.tuningFitModels();
n = 0;
for r = 1:numel(rows)
    for k = 1:numel(rows(r).terms)
        t = rows(r).terms(k);
        [tf, why] = did2.schema.termRegistered(t, ix);
        verifyTrue(testCase, tf, sprintf('%s %s (%s): %s', rows(r).stem, t.node, t.name, why));
        n = n + 1;
    end
end
for fam = {'contrast', 'oridir', 'sf', 'tf', 'speed'}
    [~, ivs] = did2.convert.tuningFitModels(fam{1});
    for j = 1:numel(ivs)
        [tf, why] = did2.schema.termRegistered(ivs(j), ix);
        verifyTrue(testCase, tf, sprintf('%s independent %s: %s', fam{1}, ivs(j).node, why));
        n = n + 1;
    end
end
fprintf('testFitSymbolTerms: %d table term(s) checked against the registry\n', n);
verifyGreaterThan(testCase, n, 0);
end

% ===================== the migrated writers' fits ==========================

function testWriterFitsNameEverySymbolByTerm(testCase)
requireSymbolField(testCase);
X = expected();
counts = containers.Map();
for cls = writerClasses()
    v1 = writerOutput(cls{1});
    out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
    verifyEmpty(testCase, out.quarantine, [cls{1} ': quarantined']);
    fits = {};
    for d = 1:numel(out.migrated)
        fits = [fits, fitsIn(out.migrated{d}.toStruct())]; %#ok<AGROW>
    end
    verifyNotEmpty(testCase, fits, [cls{1} ': no model_fit written']);
    fam = familyOf(cls{1});
    for f = 1:numel(fits)
        e = fits{f};
        where = sprintf('%s fit %d (%s)', cls{1}, f, e.model.name);
        key = e.model.name;
        if counts.isKey(key); counts(key) = counts(key) + 1; else; counts(key) = 1; end
        hasEq = isfield(e, 'equation') && ~isempty(e.equation);
        for list = {'coefficients', 'constraints'}
            items = asItems(field(e, list{1}));
            for k = 1:numel(items)
                c = items{k};
                verifyTrue(testCase, isfield(c, 'symbol') && ~isempty(c.symbol), ...
                    sprintf('%s: %s %d has no symbol', where, list{1}, k));
                if ~isfield(c, 'symbol') || isempty(c.symbol) || ~isKey(X.coef, c.symbol)
                    verifyTrue(testCase, isfield(c, 'symbol') && isKey(X.coef, c.symbol), ...
                        sprintf('%s: %s %d symbol is not in the decided table', where, list{1}, k));
                    continue;
                end
                want = X.coef(c.symbol);
                if strcmp(e.model.node, 'EMPTY:0000444') && isKey(X.logGaussian, c.symbol)
                    want = X.logGaussian(c.symbol);
                end
                verifyEqual(testCase, c.variable.node, want, sprintf('%s: %s', where, c.symbol));
            end
        end
        if hasEq
            did2.build.checkFitSymbolsNamed(e, where);   % S1 holds
        end
        iv = asItems(field(e, 'independent_variables'));
        wantIv = cellstr(X.independent.(fam));   % two for speed: SF, TF
        verifyEqual(testCase, numel(iv), numel(wantIv), [where ': independent variables']);
        if numel(iv) == numel(wantIv)
            verifyEqual(testCase, cellfun(@(x) char(x.variable.node), iv, 'UniformOutput', false), ...
                reshape(wantIv, 1, []), [where ': independent']);
        end
        dv = field(e, 'dependent_variable');
        verifyTrue(testCase, isstruct(dv) && isfield(dv, 'variable') && ~isempty(dv.variable.node), ...
            [where ': dependent variable term']);
        if numel(iv) ~= numel(wantIv) || ~isstruct(dv)
            continue;
        end
        if hasEq
            verifyEqual(testCase, cellfun(@(x) char(field(x, 'symbol')), iv, 'UniformOutput', false), ...
                reshape(cellstr(X.independentSymbol(e.model.node)), 1, []), [where ': independent symbol']);
            verifyEqual(testCase, char(field(dv, 'symbol')), 'R', [where ': U5']);
        else
            verifyEmpty(testCase, field(iv{1}, 'symbol'), [where ': spline, no symbol']);
            verifyEmpty(testCase, field(dv, 'symbol'), [where ': spline, no symbol']);
        end
    end
end
k = counts.keys();
fprintf('testFitSymbolTerms: fits inspected per model (writer fixtures):\n');
for i = 1:numel(k)
    fprintf('  %-45s %d\n', k{i}, counts(k{i}));
end
for m = {'Naka-Rushton function', 'double Gaussian direction tuning function', ...
        'difference of Gaussians function', 'Movshon 2005 frequency tuning function', ...
        'log-Gaussian function', 'Priebe speed tuning function'}
    verifyTrue(testCase, counts.isKey(m{1}), ['no writer fixture fit of ' m{1}]);
end
end

function testPriebeBlocksAreNamedBySymbol(testCase)
% [Priebe speed fit terms] (Jess Haley, 2026-12-04; did-schema #477): the
% speed writer's three blocks become three fits of EMPTY:0000462, each
% coefficient its decided term and symbol with the v1 value in stored order,
% xi held as a named constraint at 0 (fit_no_speed) and 1 (fit_fullspeed).
% The writer's vector stores the held xi too (vis.speed.fit_nospeed: "xi is
% always 0"); it is written only as the constraint, not also as a
% coefficient, because S1 makes a symbol unique across the two lists, and
% the round trip puts it back (testWriterFitsRoundTripFromTheirSymbols)
requireSymbolField(testCase);
X = expected();
v1 = writerOutput('speedtuning_calc');
out = did2.convert.v1_to_v2(v1, 'Validate', true, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine, 'speed: quarantined');
fits = {};
for d = 1:numel(out.migrated)
    fits = [fits, fitsIn(out.migrated{d}.toStruct())]; %#ok<AGROW>
end
fprintf('testFitSymbolTerms: %d speed fit(s) written from 3 v1 blocks\n', numel(fits));
verifyEqual(testCase, numel(fits), 3, 'speed: one fit per v1 block');
symbols = {'A', 'zeta', 'xi', 'sigma_sf', 'sigma_tf', 'sf0', 'tf0'};
seen = {};
for f = 1:numel(fits)
    e = fits{f};
    verifyEqual(testCase, char(e.model.node), 'EMPTY:0000462', 'speed: model');
    con = asItems(field(e, 'constraints'));
    if isempty(con)
        block = 'fit';
    else
        verifyEqual(testCase, numel(con), 1, 'speed: one constraint');
        verifyEqual(testCase, char(con{1}.symbol), 'xi');
        verifyEqual(testCase, char(con{1}.variable.node), 'EMPTY:0000487', 'xi: speed tuning exponent');
        if double(con{1}.numeric) == 0
            block = 'fit_no_speed';
        else
            verifyEqual(testCase, double(con{1}.numeric), 1);
            block = 'fit_fullspeed';
        end
    end
    seen{end+1} = block; %#ok<AGROW>
    stored = reshape(double(v1.speed_tuning.(block).Priebe_fit_parameters), 1, []);
    want = symbols;
    if ~isempty(con)
        verifyEqual(testCase, double(con{1}.numeric), stored(3), [block ': the stored xi is the held value']);
        want(3) = [];
        stored(3) = [];
    end
    coef = asItems(field(e, 'coefficients'));
    verifyEqual(testCase, cellfun(@(x) char(x.symbol), coef, 'UniformOutput', false), want, block);
    verifyEqual(testCase, cellfun(@(x) char(x.variable.node), coef, 'UniformOutput', false), ...
        cellfun(@(s) X.coef(s), want, 'UniformOutput', false), [block ': terms']);
    verifyEqual(testCase, cellfun(@(x) double(x.numeric), coef), stored, [block ': values']);
    did2.build.checkFitSymbolsNamed(e, block);   % S1 holds
    for s = [symbols, {'SF', 'TF', 'R'}]
        verifyTrue(testCase, isToken(e.equation, s{1}), sprintf('%s: %s in the equation', block, s{1}));
    end
end
verifyEqual(testCase, sort(seen), sort({'fit', 'fit_no_speed', 'fit_fullspeed'}));
end

function testWriterFitsRoundTripFromTheirSymbols(testCase)
% the round trip reads `symbol` for the v1 names and restores the v1 fields
requireSymbolField(testCase);
for cls = writerClasses()
    v1 = writerOutput(cls{1});
    out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
    verifyEmpty(testCase, out.quarantine, cls{1});
    r = did2.convert.roundtrip.check(v1, out.migrated);
    verifyGreaterThan(testCase, r.fields_inspected, 0, [cls{1} ': inspected nothing']);
    verifyEmpty(testCase, r.lost, [cls{1} ': lost']);
    verifyEmpty(testCase, r.invented, [cls{1} ': invented']);
    verifyEmpty(testCase, r.unplaced, sprintf('%s: unplaced: %s', cls{1}, strjoin(r.unplaced, '; ')));
end
end

function testAStoredXiThatIsNotTheHeldValueIsNotPlaced(testCase)
% the held xi is written only as its constraint, so the migrator accepts the
% writer's stored xi only when it IS the held value; any other value has no
% faithful naming and the document is carried whole (carry-056), not
% rewritten to the held value
v1 = writerOutput('speedtuning_calc');
v1.speed_tuning.fit_no_speed.Priebe_fit_parameters(3) = 0.25;
[carried, notes] = did2.unittest.helpers.carryNote({v1});
verifyTrue(testCase, carried, 'a fit_no_speed whose stored xi is not 0 is carried');
verifySubstring(testCase, notes, 'fit_no_speed.Priebe_fit_parameters');
end

% ===================== the rule (S1) ======================================

function testANamedFitPasses(testCase)
did2.build.checkFitSymbolsNamed(fit('R(c) = Rm c / (c + c50)', {'Rm', 'c50'}, {'n'}));
did2.build.checkFitSymbolsNamed({fit('R(x) = a x', {'a'}, {}), fit('', {'', ''}, {})});
verifyTrue(testCase, true);
end

function testAFitWithNoEquationIsNotChecked(testCase)
% the cubic spline: no equation, no symbol, nothing to name
did2.build.checkFitSymbolsNamed(fit('', {'', ''}, {''}));
did2.build.checkFitSymbolsNamed(rmfield(fit('', {''}, {}), 'equation'));
verifyTrue(testCase, true);
end

function testAMissingSymbolIsRefused(testCase)
err = refused(testCase, @() did2.build.checkFitSymbolsNamed(fit('R(c) = Rm c', {'Rm', ''}, {})));
verifySubstring(testCase, err.message, 'fit_symbols_named');
verifySubstring(testCase, err.message, 'coefficients 1');
err = refused(testCase, @() did2.build.checkFitSymbolsNamed(fit('R(c) = Rm c', {'Rm'}, {' '})));
verifySubstring(testCase, err.message, 'constraints 0');
end

function testARepeatedSymbolIsRefused(testCase)
err = refused(testCase, @() did2.build.checkFitSymbolsNamed(fit('R = a + a', {'a', 'a'}, {})));
verifySubstring(testCase, err.message, 'unique within the fit');
% across the two lists too: a held coefficient is not also fitted
err = refused(testCase, @() did2.build.checkFitSymbolsNamed(fit('R = a + b', {'a', 'b'}, {'b'})));
verifySubstring(testCase, err.message, '"b"');
% one fit of a list
refused(testCase, @() did2.build.checkFitSymbolsNamed({fit('R = a', {'a'}, {}), fit('R = b', {''}, {})}));
end

function testTheRuleIsCheckedWhereAClassDeclaresIt(testCase)
requireSymbolField(testCase);
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
loaded = did2.schema.cache.shared();
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(loaded.schemaPath));
if declaresFitRule(loaded.schemaPath)
    % did-schema declares the rule on tuning_curve (did-schema #474,
    % [fit symbols unique across the fit]): the loaded schema is the
    % declared case
    c = loaded;
else
    % undeclared (the loaded schema): an unnamed coefficient builds
    curve(testCase, loaded, '');
    % declared on a copy
    c = ruleCopy(testCase, loaded.schemaPath);
end
% declared: named builds, unnamed is refused under the rule's name
curve(testCase, c, 'Rm');
err = refused(testCase, @() curve(testCase, c, ''));
verifySubstring(testCase, err.message, 'fit_symbols_named');
end

function tf = declaresFitRule(schemaPath)
% true when the schema set at SCHEMAPATH declares fit_symbols_named on
% tuning_curve, as did-schema does once #474's schema half lands
% (or, [one real class per calculator], Jess Haley, 2026-12-11, on the contrast
% calculator class whose block `curve` builds its fit in)
tf = false;
for f = {'tuning_curve.json', 'contrast_tuning_calculation.json'}
    d = dir(fullfile(schemaPath, '**', f{1}));
    tf = tf || (numel(d) == 1 && contains(fileread(fullfile(d(1).folder, d(1).name)), ...
        '"fit_symbols_named"'));
end
end

% ===================== helpers ============================================

function X = expected()
% the decided table (see the header), by symbol; the log-Gaussian's own where
% a symbol is shared with another model
X.coef = containers.Map({ ...
    'Rm', 'c50', 'n', 's', ...                       % Naka-Rushton
    'Rsp', 'Rp', 'Op', 'sig', 'Rn', ...              % double Gaussian
    'a1', 'b1', 'a2', 'b2', ...                      % difference of Gaussians
    'k', 'fc', 'fh', 'B', 'C', ...                   % Movshon 2005
    'a', 'b', 'c', 'd', ...                          % log-Gaussian
    'A', 'zeta', 'xi', 'sigma_sf', 'sigma_tf', 'sf0', 'tf0'}, { ...   % Priebe speed
    'EMPTY:0000469', 'EMPTY:0000465', 'EMPTY:0000470', 'EMPTY:0000471', ...
    'EMPTY:0000466', 'EMPTY:0000472', 'EMPTY:0000467', 'EMPTY:0000474', 'EMPTY:0000473', ...
    'EMPTY:0000476', 'EMPTY:0000477', 'EMPTY:0000478', 'EMPTY:0000479', ...
    'EMPTY:0000469', 'EMPTY:0000480', 'EMPTY:0000482', 'EMPTY:0000481', 'EMPTY:0000466', ...
    'EMPTY:0000466', 'EMPTY:0000349', 'EMPTY:0000468', 'EMPTY:0000475', ...
    'EMPTY:0000469', 'EMPTY:0000488', 'EMPTY:0000487', 'EMPTY:0000485', 'EMPTY:0000486', ...
    'EMPTY:0000483', 'EMPTY:0000484'});
X.logGaussian = containers.Map({'a', 'b', 'c', 'd'}, ...
    {'EMPTY:0000466', 'EMPTY:0000349', 'EMPTY:0000468', 'EMPTY:0000475'});
X.independent = struct('contrast', 'NCIT:C70754', 'oridir', 'NCIT:C42677', ...
    'sf', 'NCIT:C75389', 'tf', 'NCIT:C25515', 'speed', {{'NCIT:C75389', 'NCIT:C25515'}});
X.independentSymbol = containers.Map( ...
    {'EMPTY:0000416', 'EMPTY:0000441', 'EMPTY:0000442', 'EMPTY:0000443', 'EMPTY:0000444', ...
    'EMPTY:0000462'}, ...
    {'c', 'theta', 'x', 'f', 'x', {'SF', 'TF'}});
end

function requireSymbolField(testCase)
tf = true;
% [one real class per calculator] (Jess Haley, 2026-12-11): a named tuning
% calculator's fits are its own block once the schema declares it
[odBlock, odInBlock] = did2.unittest.helpers.resultBlockName('orientation_direction_tuning_calculation');
for list = {'coefficients', 'constraints', 'independent_variables', 'dependent_variable'}
    if odInBlock
        tf = tf && did2.unittest.helpers.schemaDeclares('orientation_direction_tuning_calculation', ...
            {odBlock, 'model_fit', list{1}, 'symbol'});
    else
        tf = tf && did2.unittest.helpers.schemaDeclares('tuning_curve', {'value', 'model_fit', list{1}, 'symbol'});
    end
    tf = tf && did2.unittest.helpers.schemaDeclares('contrast_sensitivity_calculation', {'value', 'model_fit', list{1}, 'symbol'});   % the cell, on the kind or the calculation ([contrast sensitivity is its calculator's shape])
end
if ~tf
    assumeFail(testCase, ['the loaded schema does not declare `symbol` on the fit lists ' ...
        '(did-schema #474 step 1 adds it); the migrators write fits as before']);
end
end

function names = writerClasses()
names = {'oridirtuning_calc', 'contrastsensitivity_calc', 'spatial_frequency_tuning_calc', ...
    'temporal_frequency_tuning_calc', 'speedtuning_calc'};
if did2.unittest.helpers.fitDeclares({'metrics', 'relative_max_gain'})
    names{end+1} = 'contrasttuning_calc';   % carried (carry-056) until then
end
end

function fam = familyOf(cls)
switch cls
    case 'oridirtuning_calc'
        fam = 'oridir';
    case {'contrasttuning_calc', 'contrastsensitivity_calc'}
        fam = 'contrast';
    case 'spatial_frequency_tuning_calc'
        fam = 'sf';
    case 'speedtuning_calc'
        fam = 'speed';
    otherwise
        fam = 'tf';
end
end

function v1 = writerOutput(cls)
files = struct('contrasttuning_calc', 'contrasttuning_calc.mock.1.json', ...
    'oridirtuning_calc', 'oridirtuning_calc.mock.1.json', ...
    'spatial_frequency_tuning_calc', 'spatial_frequency_tuning_calc.mock.6.json', ...
    'temporal_frequency_tuning_calc', 'temporal_frequency_tuning_calc.mock.4.json', ...
    'contrastsensitivity_calc', 'contrastsensitivity_calc.mock.1.json', ...
    'speedtuning_calc', 'speedtuning_calc.mock.1.json');
thisDir = fileparts(mfilename('fullpath'));
f = fullfile(fileparts(thisDir), 'fixtures', 'ndi_writer_outputs', files.(cls));
v1 = jsondecode(fileread(f));
end

function fits = fitsIn(s)
% every fit entry under a field named model_fit, at any depth (either layout)
fits = {};
if iscell(s)
    for k = 1:numel(s)
        fits = [fits, fitsIn(s{k})]; %#ok<AGROW>
    end
    return;
end
if ~isstruct(s)
    return;
end
for i = 1:numel(s)
    names = fieldnames(s(i));
    for k = 1:numel(names)
        v = s(i).(names{k});
        if strcmp(names{k}, 'model_fit')
            items = asItems(v);
            for j = 1:numel(items)
                if isstruct(items{j}) && isfield(items{j}, 'model')
                    fits{end+1} = items{j}; %#ok<AGROW>
                end
            end
        else
            fits = [fits, fitsIn(v)]; %#ok<AGROW>
        end
    end
end
end

function items = asItems(x)
if iscell(x)
    items = reshape(x, 1, []);
elseif isstruct(x)
    items = num2cell(reshape(x, 1, []));
else
    items = {};
end
end

function v = field(s, name)
v = [];
if isstruct(s) && isfield(s, name)
    v = s.(name);
end
end

function tf = isToken(equation, sym)
tf = ~isempty(sym) && ~isempty(regexp(equation, ...
    ['(?<![A-Za-z0-9_])' regexptranslate('escape', sym) '(?![A-Za-z0-9_])'], 'once'));
end

function e = fit(equation, coefSymbols, conSymbols)
% a fit entry as the rule reads it: SYMBOLS '' for an entry with no symbol
e = struct('model', struct('node', '', 'name', 'm'), 'equation', equation);
e.coefficients = entries(coefSymbols);
e.constraints = entries(conSymbols);
end

function c = entries(symbols)
c = struct('variable', {}, 'symbol', {}, 'numeric', {});
for k = 1:numel(symbols)
    c(k) = struct('variable', struct('node', '', 'name', sprintf('v%d', k)), ...
        'symbol', symbols{k}, 'numeric', k);
end
end

function err = refused(testCase, fn)
err = [];
try
    fn();
catch err
end
verifyNotEmpty(testCase, err, 'not refused');
if isempty(err)
    err = MException('testFitSymbolTerms:notRefused', 'not refused');
    return;
end
verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', err.message);
end

function doc = curve(testCase, c, firstSymbol)
% a tuning_curve_calculation on schema cache C whose one fit has an equation
% and two coefficients, the first with symbol FIRSTSYMBOL ('' = none)
coef = struct('variable', {did2.build.term('EMPTY:0000469', 'response scale'), ...
    did2.build.term('EMPTY:0000465', 'semisaturation contrast')}, ...
    'symbol', {firstSymbol, 'c50'}, 'value', {12.1, 0.3});
if isempty(firstSymbol)
    coef(1).symbol = '';
end
% [one real class per calculator] (Decided by Jess Haley, 2026-12-11): once
% the schema declares a calculator's own block, the fits are there (the
% contrast calculator's); before, in tuning_curve.value
cls = 'tuning_curve_calculation';
target = 'tuning_curve_calculation.tuning_curve.value.model_fit';
fields = struct();
[blk, inBlock] = did2.unittest.helpers.resultBlockName('contrast_tuning_calculation');
if inBlock
    cls = 'contrast_tuning_calculation';
    target = [cls '.' blk '.model_fit'];
end
f = did2.build.fitEntry(did2.build.term('EMPTY:0000416', 'Naka-Rushton function'), ...
    'Coefficients', coef, ...
    'Fields', struct('equation', 'R(c) = Rm c / (c + c50)'), ...
    'Target', target, 'SchemaCache', c);
v = struct('mean', [1 2 3 4]);
if inBlock
    fields.(blk) = struct('model_fit', f);
else
    v.model_fit = f;
end
doc = did2.build.statement(cls, did.ido.unique_id(), 'response', v, ...
    'Dimensions', did2.build.dimension('contrast', 4), ...
    'Covariates', did2.build.covariate('contrast', 0, 'Value', [0.1 0.2 0.4 0.8]), ...
    'TimeReferenceIds', {did.ido.unique_id()}, 'SessionId', did.ido.unique_id(), ...
    'Fields', fields, 'SchemaCache', c, 'Validate', false);
verifyNotEmpty(testCase, doc);
end

function c = ruleCopy(testCase, src)
% a copy of the schema set at SRC whose tuning_curve declares fit_symbols_named
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
d = dir(fullfile(tmp, '**', 'tuning_curve.json'));
if numel(d) ~= 1
    error('testFitSymbolTerms:anchor', '%d tuning_curve.json under %s', numel(d), tmp);
end
file = fullfile(d(1).folder, d(1).name);
txt = fileread(file);
anchor = sprintf('\n    "rules": [');
at = strfind(txt, anchor);
if numel(at) ~= 1
    error('testFitSymbolTerms:anchor', '%s: anchor found %d time(s)', file, numel(at));
end
e = at + numel(anchor) - 1;
txt = [txt(1:e) sprintf([ ...
    '\n        {' ...
    '\n            "name": "fit_symbols_named",' ...
    '\n            "fields": [],' ...
    '\n            "statement": "TEST ONLY (testFitSymbolTerms): a fit with an equation names every coefficient and constraint by a unique symbol."' ...
    '\n        },']) txt(e+1:end)];
fid = fopen(file, 'w');
fwrite(fid, txt);
fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
c = did2.schema.cache.shared();
end
