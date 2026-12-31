function tests = testBuildSlotAndOwnerRules
%TESTBUILDSLOTANDOWNERRULES did2.build checks three rules that land in
%   DID-matlab before did-schema declares them (siblings first). Their NAMES
%   are Proposed (not decided); what they check is decided or already stated
%   in the schema:
%
%     one_canonical_slot            no cell fills more than one canonical
%                                   slot of a several-slot cell (a
%                                   concentration; a dose's amount per body
%                                   mass). Decided by Jess Haley, 2026-11-17
%                                   [one shape for measured numbers],
%                                   did-schema did_v2_numeric_shape_plan.md:
%                                   "Kept: concentration: exactly one
%                                   canonical field filled". The groups come
%                                   from every value class whose `canonical`
%                                   list has more than one entry, so a gain's
%                                   `decibels` and `ratio` are one (did-schema
%                                   gain.json, [gain takes a ratio], Jess
%                                   Haley, 2026-12-27; did-schema #712).
%     osmolarity_osmolar_slot       a formulation's `osmolarity` fills only
%                                   the `osmolar` slot (did-schema
%                                   formulation.json: "(the `osmolar` slot)").
%     clock_owner_with_inline_time  an interaction's `clock_owner_id` only
%                                   beside an inline `time_reference`
%                                   (did-schema interaction.json: "For an
%                                   inline `time_reference` only").
%
%   setupOnce copies the loaded schema set and, in the COPY only, adds each
%   rule to its class's `rules` (concentration, gain, dose, formulation,
%   interaction) unless the class already declares it. A missing anchor is an
%   error, never a skip. Once did-schema declares the rules, the copy is left
%   as it is and the same tests run on the real classes.
%
%   Documents are built with 'Validate', false: the subject is checkRules,
%   which runs before validation.
%
%   Run with:  results = runtests('did2.unittest.testBuildSlotAndOwnerRules');

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
did2.unittest.helpers.installSchemaPath(testCase, 'skipping did2.build slot and owner rule tests');
prev = did2.schema.cache.strictMode('TermRegistry', false);
testCase.addTeardown(@() did2.schema.cache.strictMode('TermRegistry', prev));
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
did2.schema.cache.copySchemaSet(src, tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
declareRule(tmp, 'concentration', 'one_canonical_slot');
declareRule(tmp, 'gain', 'one_canonical_slot');
declareRule(tmp, 'dose', 'one_canonical_slot');
declareRule(tmp, 'formulation', 'one_canonical_slot');
declareRule(tmp, 'formulation', 'osmolarity_osmolar_slot');
declareRule(tmp, 'interaction', 'clock_owner_with_inline_time');
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
testCase.TestData.sid = did.ido.unique_id();
end

function teardownOnce(testCase)
did2.unittest.helpers.restoreSchemaPath(testCase);
end

% ===================== one_canonical_slot: concentration ====================

function testAConcentrationInOneSlotBuilds(testCase)
doc = concentrationObservation(testCase, struct('molar', 1e-3, 'source_numeric', 1));
verifyEqual(testCase, did2.unittest.helpers.valueCell(doc).molar, 1e-3);
end

function testAConcentrationInTwoSlotsIsRefused(testCase)
verifyRule(testCase, @() concentrationObservation(testCase, ...
    struct('molar', 1e-3, 'grams_per_liter', 0.1, 'source_numeric', 1)), 'one_canonical_slot');
end

% ===================== one_canonical_slot: gain =============================
% The gain tests need the schema's gain to have its `ratio` slot (did-schema
% #712). On a schema without it they FAIL, naming the missing slot: a skip
% would read as a pass.

function testAGainInDecibelsBuilds(testCase)
requireGainRatioSlot(testCase);
doc = gainObservation(testCase, struct('decibels', 6, 'source_numeric', 6));
verifyEqual(testCase, did2.unittest.helpers.valueCell(doc).decibels, 6);
end

function testAGainAsARatioBuilds(testCase)
requireGainRatioSlot(testCase);
doc = gainObservation(testCase, struct('ratio', 2, 'source_numeric', 2));
verifyEqual(testCase, did2.unittest.helpers.valueCell(doc).ratio, 2);
end

function testAGainInBothSlotsIsRefused(testCase)
requireGainRatioSlot(testCase);
verifyRule(testCase, @() gainObservation(testCase, ...
    struct('decibels', 6, 'ratio', 2, 'source_numeric', 2)), 'one_canonical_slot');
end

% ===================== one_canonical_slot: dose =============================

function testADosePerBodyMassInOneSlotBuilds(testCase)
doc = dose(testCase, struct('amount_per_body_mass', struct('grams_per_gram', 1e-6, 'source_numeric', 1)));
verifyEqual(testCase, did2.unittest.helpers.valueCell(doc).amount_per_body_mass.grams_per_gram, 1e-6);
end

function testADosePerBodyMassInTwoSlotsIsRefused(testCase)
verifyRule(testCase, @() dose(testCase, struct('amount_per_body_mass', ...
    struct('grams_per_gram', 1e-6, 'moles_per_gram', 3e-9, 'source_numeric', 1))), ...
    'one_canonical_slot');
end

function testAnIngredientDoseInTwoSlotsIsRefused(testCase)
two = struct('amount_per_body_mass', struct('grams_per_gram', 1e-6, ...
    'liters_per_gram', 1e-9, 'source_numeric', 1));
verifyRule(testCase, @() dose(testCase, struct('ingredients', two), {newId()}), ...
    'one_canonical_slot');
end

% ===================== formulation ==========================================

function testAnIngredientConcentrationInTwoSlotsIsRefused(testCase)
v = struct('ingredients', struct('concentration', ...
    struct('molar', 1e-3, 'grams_per_liter', 0.1, 'source_numeric', 1)));
verifyRule(testCase, @() formulation(testCase, v, {newId()}), 'one_canonical_slot');
end

function testAnOsmolarityInTheOsmolarSlotBuilds(testCase)
doc = formulation(testCase, struct('osmolarity', struct('osmolar', 0.3, 'source_numeric', 300)), {});
verifyEqual(testCase, did2.unittest.helpers.valueCell(doc).osmolarity.osmolar, 0.3);
end

function testAnOsmolarityInAnotherSlotIsRefused(testCase)
verifyRule(testCase, @() formulation(testCase, ...
    struct('osmolarity', struct('molar', 0.3, 'source_numeric', 300)), {}), ...
    'osmolarity_osmolar_slot');
end

% ===================== clock_owner_with_inline_time =========================

function testAnOwnerBesideASharedTimeIsRefused(testCase)
verifyRule(testCase, @() observation(testCase, 'TimeReferenceIds', {newId()}, ...
    'Edges', struct('clock_owner_id', newId())), 'clock_owner_with_inline_time');
end

function testAnOwnerBesideAnInlineTimeBuilds(testCase)
o = newId();
% framed: a seconds reading names its frame ([every time names its frame],
% Jess Haley, 2026-12-27)
doc = observation(testCase, 'Edges', struct('clock_owner_id', o, 'frame_id', newId()), ...
    'Fields', struct('time_reference', struct('origin_relation', ...
    struct('node', 'RO:0002092', 'name', 'happens during'), ...
    'value', struct('start', struct('seconds', 0)))));
verifyEqual(testCase, edge(doc, 'clock_owner_id'), {o});
end

function testASharedTimeWithNoOwnerBuilds(testCase)
doc = observation(testCase, 'TimeReferenceIds', {newId()});
verifyEmpty(testCase, edge(doc, 'clock_owner_id'));
end

% ===================== helpers ==============================================

function id = newId()
id = did.ido.unique_id();
end

function t = substance()
t = did2.build.term('CHEBI:7035', 'muscimol');
end

function doc = concentrationObservation(testCase, cell)
doc = did2.build.statement('observation', newId(), substance(), cell, ...
    'TimeReferenceIds', {newId()}, 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'concentration', 'Validate', false);
end

function doc = gainObservation(testCase, cell)
doc = did2.build.statement('observation', newId(), 'gain', cell, ...
    'TimeReferenceIds', {newId()}, 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'gain', 'Validate', false);
end

function requireGainRatioSlot(testCase)
% the loaded schema copy's gain lists `ratio` among its canonical slots
c = did2.schema.cache.shared();
assertTrue(testCase, c.hasClass('gain'), 'the schema has no gain class.');
g = c.getClass('gain');
slots = {};
if isfield(g, 'canonical') && ~isempty(g.canonical)
    defs = g.canonical;
    if isstruct(defs); defs = num2cell(defs); end
    slots = cellfun(@(d) char(d.field), defs, 'UniformOutput', false);
end
assertTrue(testCase, any(strcmp(slots, 'ratio')) && any(strcmp(slots, 'decibels')), ...
    sprintf(['the schema''s gain lists canonical slots {%s}, not decibels and ratio: ' ...
     'these tests need did-schema #712 (gain takes a ratio).'], strjoin(slots, ', ')));
end

function doc = dose(testCase, value, ingredientIds)
if nargin < 3; ingredientIds = {}; end
edges = struct('entity_id', newId(), 'time_reference_id', newId(), 'formulation_id', newId());
if ~isempty(ingredientIds)
    edges.ingredient_id = ingredientIds;
end
doc = did2.build.document('manipulation', struct('variable', substance(), 'value', value), ...
    'ValueKind', 'dose', 'SessionId', testCase.TestData.sid, 'Edges', edges, 'Validate', false);
end

function doc = formulation(testCase, value, ingredientIds)
edges = struct('product_id', newId());
if ~isempty(ingredientIds)
    edges.ingredient_id = ingredientIds;
end
doc = did2.build.document('formulation', struct('value', value), ...
    'SessionId', testCase.TestData.sid, 'Edges', edges, 'Validate', false);
end

function doc = observation(testCase, varargin)
doc = did2.build.statement('observation', newId(), 'voltage', ...
    did2.build.valueCell('voltage', 0.01), 'SessionId', testCase.TestData.sid, ...
    'ValueKind', 'voltage', 'Validate', false, varargin{:});
end

function ids = edge(doc, name)
ids = {};
for k = 1:numel(doc.depends_on)
    if strcmp(doc.depends_on(k).name, name)
        ids{end+1} = doc.depends_on(k).document_id; %#ok<AGROW>
    end
end
end

function verifyRule(testCase, fn, ruleName)
try
    fn();
    verifyFail(testCase, sprintf('no error; wanted did2:build:ruleViolated for %s', ruleName));
catch err
    verifyEqual(testCase, err.identifier, 'did2:build:ruleViolated', err.message);
    verifySubstring(testCase, err.message, ruleName);
end
end

% ---- the schema copy --------------------------------------------------------

function declareRule(root, className, ruleName)
% add RULENAME to the `rules` of CLASSNAME's file in the schema copy at ROOT,
% unless the class declares it already. Inserted as text: a jsondecode /
% jsonencode round trip would change what is tested.
file = classFile(root, className);
txt = fileread(file);
s = jsondecode(txt);
if isfield(s, 'rules') && ~isempty(s.rules)
    items = s.rules;
    if isstruct(items); items = num2cell(items); end
    if any(cellfun(@(r) isstruct(r) && isfield(r, 'name') && strcmp(r.name, ruleName), items))
        return;
    end
end
item = sprintf(['{"name": "%s", "fields": [], ' ...
    '"statement": "declared for testBuildSlotAndOwnerRules"}'], ruleName);
[~, e] = regexp(txt, '\n    "rules":\s*\[', 'once');
if isempty(e)
    % no top-level `rules` list: add one as the class's first key
    [~, e] = regexp(txt, '^\s*\{', 'once');
    if isempty(e)
        error('testBuildSlotAndOwnerRules:anchor', '%s does not start with "{".', file);
    end
    txt = [txt(1:e) newline '    "rules": [' item '],' txt(e+1:end)];
else
    rest = txt(e+1:end);
    if isempty(regexp(rest, '^\s*\]', 'once'))
        item = [item ', '];
    end
    txt = [txt(1:e) item rest];
end
fid = fopen(file, 'w');
if fid < 0
    error('testBuildSlotAndOwnerRules:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end

function file = classFile(root, className)
% did2.schema.cache.copySchemaSet copies every class file FLAT into ROOT
file = fullfile(root, [className '.json']);
if ~isfile(file)
    error('testBuildSlotAndOwnerRules:anchor', 'the schema copy has no %s.json.', className);
end
end
