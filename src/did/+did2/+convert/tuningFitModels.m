function [models, independent] = tuningFitModels(family, stem)
%TUNINGFITMODELS The tuning fits' models: term, coefficient symbols, equation
%   and constraints, one row per v1 fit the NDIcalc-vis-matlab writers store.
%
%   MODELS = did2.convert.tuningFitModels() returns every row; with FAMILY
%   ('oridir', 'contrast', 'sf', 'tf', 'speed'), the rows of that family; with
%   STEM too (the v1 field prefix or block name without 'fit_', any case:
%   'double_gaussian', 'naka_rushton_RBN', 'dog', 'movshon_c', ...; for the
%   speed fits the prefix and the block, 'Priebe_fit', 'Priebe_fit_no_speed',
%   'Priebe_fit_fullspeed'), the one row for that fit, or an empty struct when
%   there is none. The migrator
%   (+migrators_j/private/jTuningCurve.m, jContrastSensitivityValue.m) and the
%   round trip (+roundtrip/private/fitBlocks.m, csfBlock.m) both read this
%   table, so a fit is named and read back by one rule.
%
%   Decided by Jess Haley, 2026-11-11, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md [tuning fit coefficients named
%   by symbol]: a migrated tuning fit names each coefficient (and each
%   constraint) by its symbol in the writer's equation, not by position, names
%   its model by one registered term, and fills `equation` with the writer's
%   formula in those symbols. The symbols are in STORED order (the order of the
%   v1 vector); the equations are the empty-ontology definitions (V2 2abb68c,
%   src/ontology/empty-edit.owl).
%
%   Each row: family, stem, node, name (the model term), symbols (cellstr, in
%   stored order), equation (char; '' for an interpolation), constraints (n x 2
%   cell {symbol, value}: what tells this v1 fit apart from the other fits of
%   the same model), leadingZero (true when the writer prepends a constant 0
%   that is not a coefficient), heldInVector (true when the writer's vector
%   also stores each held coefficient at its place, at the held value: the
%   speed fits store xi, 0 or 1; the Naka-Rushton and Movshon writers store
%   none of theirs). A held coefficient is written only as its constraint,
%   not also as a coefficient: [a fit with an equation names every symbol]
%   S1 makes a symbol unique across the two lists. The migrator accepts the
%   stored value only when it IS the held value, and the round trip puts it
%   back at its place.
%
%     contrast  naka_rushton_RB / _RBN / _RBNS: EMPTY:0000416 "Naka-Rushton
%               function", [Rm c50 n s]; RB is n = 1 and s = 1, RBN s = 1
%               ([Naka-Rushton is one function]). The writer stores [Rm c50],
%               [Rm c50 n] and [Rm c50 n s].
%     oridir    double_gaussian: EMPTY:0000441 "double Gaussian direction
%               tuning function", [Rsp Rp Op sig Rn], the order
%               +vis/+oridir/+index/oridir_fitindexes.m stores after reordering
%               the fitter's [Rsp Rp Rn Op sig]; Op is the preferred direction.
%     sf, tf    dog: EMPTY:0000442 "difference of Gaussians function",
%               [a1 b1 a2 b2]. The TF writer stores 5 values, a leading
%               constant 0 first (temporal_frequency_analysis.m:
%               `dog_par = [0 dog_par]`, "to comply with old dog"): not a
%               coefficient, not written, restored by the round trip
%               (leadingZero). SF stores the 4.
%               movshon, movshon_c: EMPTY:0000443 "Movshon 2005 frequency
%               tuning function", [k fc fh B C] (vis.frequency.movshon2005_func);
%               one model, `movshon` with the constraint C = 0 (it stores
%               [k fc fh B]), `movshon_c` with none.
%               gausslog: EMPTY:0000444 "log-Gaussian function", [a b c d].
%               spline: EMPTY:0000445 "cubic spline interpolation", no
%               coefficients and no equation.
%     speed     Priebe_fit, Priebe_fit_no_speed, Priebe_fit_fullspeed:
%               EMPTY:0000462 "Priebe speed tuning function",
%               [A zeta xi sigma_sf sigma_tf sf0 tf0] (NDIcalc-vis-matlab
%               8d95413 +vis/+speed/tuningfunc.m, P = [A zeta xi sigma_sf
%               sigma_tf sf0 tf0]; the equation is its lines 70-73 with
%               logtfpsf written out, so every symbol in it is named). The
%               writer's three blocks `fit`, `fit_no_speed` and
%               `fit_fullspeed` are one function ([Priebe fits are one
%               function], Jess Haley, 2026-10-27): three rows of one model,
%               as Naka-Rushton's, told apart by their constraints: none, xi
%               = 0 (vis.speed.fit_nospeed) and xi = 1 (fit_fullspeed). Their
%               stems are the v1 prefix `Priebe_fit` followed by the block
%               name without 'fit'. The writer's vector holds all seven,
%               xi included where it is held (heldInVector).
%
%   TERMS FOR THE SYMBOLS (did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   all Decided by Jess Haley, 2026-12-03; tracked in
%   Waltham-Data-Science/did-schema#474): [fit symbols need term nodes] (every
%   model-fit term field holds a registered term; G2, the writer's symbol goes
%   in `symbol`), [a fit with an equation names every symbol] (S1, S2),
%   [fit terms name their meaning], [difference of Gaussians named added and
%   subtracted], [fit symbol terms batch 1] (U5: the response is `R`; the
%   cubic spline, which has no equation, writes no symbol), [fit symbol terms
%   batch 2] (Z1: log-Gaussian b is EMPTY:0000349 "peak amplitude"), [fit
%   symbol terms list 1], [fit symbol terms list 2] (A4: fh is "low-frequency
%   cutoff frequency"), [fit symbol scope] (these five models only). The speed
%   rows: [Priebe speed fit terms] and [Priebe speed fit definitions] (Decided
%   by Jess Haley, 2026-12-04, the same document; tracked in
%   Waltham-Data-Science/did-schema#477): A is EMPTY:0000469 "response
%   scale" (in this equation A is not the peak response), sf0 and tf0
%   EMPTY:0000483 / 0000484 "preferred spatial / temporal frequency",
%   sigma_sf and sigma_tf EMPTY:0000485 / 0000486 "log spatial / temporal
%   frequency tuning width", xi EMPTY:0000487 "speed tuning exponent", zeta
%   EMPTY:0000488 "temporal frequency tuning skew" (empty-ontology #58;
%   did-schema #492). Each row
%   also has
%     terms              1 x numel(symbols) struct {node, name}: the
%                        registered term of each symbol, in the same order
%                        (empty-ontology V2 391f53af, EMPTY:0000465-0000482;
%                        did-schema #487)
%     independentSymbol  the independent variable's symbol in `equation`
%                        ('c', 'theta', 'x', 'f'; '' for the spline); for
%                        the speed rows, which have two independent
%                        variables, a cellstr {'SF', 'TF'}, in the order of
%                        INDEPENDENT
%     responseSymbol     'R', the dependent variable's symbol ('' for the spline)
%   INDEPENDENT (second output, with FAMILY) is the family's independent
%   variable term: Contrast NCIT:C70754, Direction NCIT:C42677, Spatial
%   Frequency NCIT:C75389, Temporal Frequency NCIT:C25515; for 'speed' both
%   of the last two, a 1 x 2 struct in that order (an empty term for any
%   other family). The response's term is the curve's own response
%   variable (jResponseVariable), not a row field.

persistent cached
if isempty(cached)
    cached = buildRows();
end
models = cached;
independent = struct('node', '', 'name', '');
if nargin >= 1 && ~isempty(family)
    independent = independentTerm(family);
end
if nargin >= 1 && ~isempty(family)
    models = models(arrayfun(@(m) any(strcmp(m.family, family)), models));
end
if nargin >= 2
    models = models(strcmpi({models.stem}, strtrim(char(stem))));
end
end

function rows = buildRows()
% each symbol with its registered term (see TERMS FOR THE SYMBOLS); the
% 2-column cell is {symbol, {node, name}}, in stored order
NR = {'EMPTY:0000416', 'Naka-Rushton function', { ...
    'Rm',  {'EMPTY:0000469', 'response scale'}; ...
    'c50', {'EMPTY:0000465', 'semisaturation contrast'}; ...
    'n',   {'EMPTY:0000470', 'contrast exponent'}; ...
    's',   {'EMPTY:0000471', 'saturation exponent'}}, ...
    'R(c) = Rm c^n / (c^(n s) + c50^(n s))', 'c'};
DG = {'EMPTY:0000441', 'double Gaussian direction tuning function', { ...
    'Rsp', {'EMPTY:0000466', 'baseline response'}; ...
    'Rp',  {'EMPTY:0000472', 'preferred-direction response amplitude'}; ...
    'Op',  {'EMPTY:0000467', 'preferred direction'}; ...
    'sig', {'EMPTY:0000474', 'direction tuning width'}; ...
    'Rn',  {'EMPTY:0000473', 'null-direction response amplitude'}}, ...
    ['R(theta) = Rsp + Rp exp(-angdiff(Op - theta)^2 / (2 sig^2)) ' ...
     '+ Rn exp(-angdiff(180 + Op - theta)^2 / (2 sig^2))'], 'theta'};
DOG = {'EMPTY:0000442', 'difference of Gaussians function', { ...
    'a1', {'EMPTY:0000476', 'added Gaussian amplitude'}; ...
    'b1', {'EMPTY:0000477', 'added Gaussian width'}; ...
    'a2', {'EMPTY:0000478', 'subtracted Gaussian amplitude'}; ...
    'b2', {'EMPTY:0000479', 'subtracted Gaussian width'}}, ...
    'R(x) = a1 exp(-x^2 / (2 b1^2)) - a2 exp(-x^2 / (2 b2^2))', 'x'};
MV = {'EMPTY:0000443', 'Movshon 2005 frequency tuning function', { ...
    'k',  {'EMPTY:0000469', 'response scale'}; ...
    'fc', {'EMPTY:0000480', 'high-frequency fall-off frequency'}; ...
    'fh', {'EMPTY:0000482', 'low-frequency cutoff frequency'}; ...
    'B',  {'EMPTY:0000481', 'low-frequency roll-off exponent'}; ...
    'C',  {'EMPTY:0000466', 'baseline response'}}, ...
    'R(f) = k exp(-(f/fc)^2) / (1 + (fh/f)^B) + C', 'f'};
LG = {'EMPTY:0000444', 'log-Gaussian function', { ...
    'a', {'EMPTY:0000466', 'baseline response'}; ...
    'b', {'EMPTY:0000349', 'peak amplitude'}; ...
    'c', {'EMPTY:0000468', 'preferred frequency'}; ...
    'd', {'EMPTY:0000475', 'log-frequency tuning width'}}, ...
    'R(x) = a + b exp(-(log10 x - log10 c)^2 / (2 d^2))', 'x'};
SP = {'EMPTY:0000445', 'cubic spline interpolation', cell(0, 2), '', ''};
% [Priebe speed fit terms], [Priebe speed fit definitions] (Jess Haley,
% 2026-12-04; did-schema #477); the equation is tuningfunc.m's
PR = {'EMPTY:0000462', 'Priebe speed tuning function', { ...
    'A',        {'EMPTY:0000469', 'response scale'}; ...
    'zeta',     {'EMPTY:0000488', 'temporal frequency tuning skew'}; ...
    'xi',       {'EMPTY:0000487', 'speed tuning exponent'}; ...
    'sigma_sf', {'EMPTY:0000485', 'log spatial frequency tuning width'}; ...
    'sigma_tf', {'EMPTY:0000486', 'log temporal frequency tuning width'}; ...
    'sf0',      {'EMPTY:0000483', 'preferred spatial frequency'}; ...
    'tf0',      {'EMPTY:0000484', 'preferred temporal frequency'}}, ...
    ['R(SF,TF) = A exp(-(log10 SF - log10 sf0)^2 / (2 sigma_sf^2)) ' ...
     '(exp(-(log10 TF - xi (log10 SF - log10 sf0) - log10 tf0)^2 ' ...
     '/ (2 (sigma_tf + zeta (log10 TF - xi (log10 SF - log10 sf0) - log10 tf0))^2)) ' ...
     '- exp(-1/zeta^2))'], {'SF', 'TF'}};
none = cell(0, 2);
% columns: family, stem, model, constraints, leadingZero, heldInVector
spec = { ...
    {'contrast'}, 'naka_rushton_RB',   NR,  {'n', 1; 's', 1}, false, false; ...
    {'contrast'}, 'naka_rushton_RBN',  NR,  {'s', 1},         false, false; ...
    {'contrast'}, 'naka_rushton_RBNS', NR,  none,             false, false; ...
    {'oridir'},   'double_gaussian',   DG,  none,             false, false; ...
    {'sf'},       'dog',               DOG, none,             false, false; ...
    {'tf'},       'dog',               DOG, none,             true,  false; ...
    {'sf', 'tf'}, 'movshon',           MV,  {'C', 0},         false, false; ...
    {'sf', 'tf'}, 'movshon_c',         MV,  none,             false, false; ...
    {'sf', 'tf'}, 'gausslog',          LG,  none,             false, false; ...
    {'sf', 'tf'}, 'spline',            SP,  none,             false, false; ...
    {'speed'},    'Priebe_fit',           PR, none,           false, true; ...
    {'speed'},    'Priebe_fit_no_speed',  PR, {'xi', 0},      false, true; ...
    {'speed'},    'Priebe_fit_fullspeed', PR, {'xi', 1},      false, true};
rows = struct('family', {}, 'stem', {}, 'node', {}, 'name', {}, 'symbols', {}, ...
    'equation', {}, 'constraints', {}, 'leadingZero', {}, 'heldInVector', {}, ...
    'terms', {}, 'independentSymbol', {}, 'responseSymbol', {});
for k = 1:size(spec, 1)
    m = spec{k, 3};
    named = m{3};
    terms = struct('node', {}, 'name', {});
    for j = 1:size(named, 1)
        terms(j) = struct('node', named{j, 2}{1}, 'name', named{j, 2}{2});
    end
    responseSymbol = '';
    if ~isempty(m{4})
        responseSymbol = 'R';   % [fit symbol terms batch 1] U5
    end
    rows(end+1) = struct('family', {spec{k, 1}}, 'stem', spec{k, 2}, ...
        'node', m{1}, 'name', m{2}, 'symbols', {reshape(named(:, 1), 1, [])}, ...
        'equation', m{4}, 'constraints', {spec{k, 4}}, 'leadingZero', spec{k, 5}, ...
        'heldInVector', spec{k, 6}, 'terms', terms, 'independentSymbol', {m{5}}, ...
        'responseSymbol', responseSymbol); %#ok<AGROW>
end
end

function t = independentTerm(family)
% the family's independent variable, as did2.convert.tuningNames and the
% registry name it (Contrast, Direction, Spatial Frequency, Temporal Frequency)
switch char(family)
    case 'contrast'
        t = struct('node', 'NCIT:C70754', 'name', 'Contrast');
    case 'oridir'
        t = struct('node', 'NCIT:C42677', 'name', 'Direction');
    case 'sf'
        t = struct('node', 'NCIT:C75389', 'name', 'Spatial Frequency');
    case 'tf'
        t = struct('node', 'NCIT:C25515', 'name', 'Temporal Frequency');
    case 'speed'
        % two independent variables, in the order of the speed rows'
        % independentSymbol {'SF', 'TF'} ([Priebe speed fit terms])
        t = struct('node', {'NCIT:C75389', 'NCIT:C25515'}, ...
            'name', {'Spatial Frequency', 'Temporal Frequency'});
    otherwise
        t = struct('node', '', 'name', '');
end
end
