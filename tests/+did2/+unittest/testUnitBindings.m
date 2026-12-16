function tests = testUnitBindings
%TESTUNITBINDINGS A source unit outside its variable's closed unit list.
%
%   Decided by Jess Haley, 2026-10-27 [allowed units are closed source_unit
%   lists] and 2026-10-29 [allowed units are source units] (did-schema
%   V_eta_go_forward_class_audit.md; docs/V2_PLAN.md G4): a variable's
%   did-schema binding_registry_meta.json `unit_bindings` row
%   {variable, source_units} is the closed list of units a SOURCE may give
%   its value in. did2.schema.unitInSet checks one unit,
%   did2.schema.unitBindingProblems a document, and the validator refuses
%   (did2:validation:unitOutsideSet) when strictMode('UnitBindings') is on.
%   The switch is ARMED by default since 2026-11-01 ([unit lists widened then
%   armed], docs/V2_PLAN.md L3), after did-schema widened the lists
%   (did2.schema.cache strictMode, UnitBindings).
%
%   The registry here is a hand-made one, so the tests do not move when
%   did-schema adds rows; testTheLoadedRegistryHoldsTheSeededRows reads the
%   loaded one.
%
%   UNVERIFIED: written without MATLAB; CI is the first place these run.
%
%   Run with:  results = runtests('did2.unittest.testUnitBindings');

tests = functiontests(localfunctions);
end

% ---- one unit --------------------------------------------------------------------

function testAListedUnitIsAdmitted(testCase)
[tf, reason, governed] = did2.schema.unitInSet(timeTerm(), unit('om:millisecond-Time', 'millisecond'), registry());
verifyTrue(testCase, tf, reason);
verifyTrue(testCase, governed);
% by name, for a variable and a unit with no node
[tf, ~, governed] = did2.schema.unitInSet(struct('node', '', 'name', 'Time'), 'second', registry());
verifyTrue(testCase, tf);
verifyTrue(testCase, governed);
end

function testAnUnlistedUnitIsRefused(testCase)
[tf, reason, governed] = did2.schema.unitInSet(timeTerm(), unit('EMPTY:0000260', 'frame'), registry());
verifyFalse(testCase, tf);
verifyTrue(testCase, governed);
verifyTrue(testCase, contains(reason, 'EMPTY:0000260') && contains(reason, 'time'), reason);
end

function testAnUnboundVariableOrNoUnitIsNotGoverned(testCase)
[tf, ~, governed] = did2.schema.unitInSet(struct('node', 'NCIT:C25150', 'name', 'Age'), ...
    unit('om:day', 'day'), registry());
verifyTrue(testCase, tf);
verifyFalse(testCase, governed, 'no unit_bindings row');
[tf, ~, governed] = did2.schema.unitInSet(timeTerm(), struct('node', '', 'name', ''), registry());
verifyTrue(testCase, tf);
verifyFalse(testCase, governed, 'no unit stated');
[tf, ~, governed] = did2.schema.unitInSet(timeTerm(), unit('EMPTY:0000260', 'frame'), struct());
verifyTrue(testCase, tf);
verifyFalse(testCase, governed, 'a registry with no unit_bindings');
end

% ---- a document --------------------------------------------------------------------

function testADocumentsValueCellsAndEntriesAreRead(testCase)
% a FLAT document (UPDATED 2026-12-16: this fixture was a nested v2 body,
% `statement`, `time` and `data` blocks, a shape [no nested v2 governs stored
% documents] (Jess Haley, 2026-12-15, did-schema
% did_v2_go_forward_class_audit.md) replaced; unitBindingProblems reads a flat
% document only, did-schema#569). Its paths are the flat fields'.
doc = struct();
doc.document_class = struct('class_name', 'observation');
doc.id = 'x';
doc.variable = timeTerm();
doc.conditions = struct('variable', timeTerm(), 'source_unit', unit('om:hour', 'hour'), ...
    'quantity', struct('value', 3600, 'source_value', 1));
cellName = cellNameOf(doc);
doc.(cellName) = struct('seconds', {1, 2}, 'source_value', {1, 2}, ...
    'source_unit', {unit('om:second-Time', 'second'), unit('EMPTY:0000260', 'frame')});
doc.covariates = struct('variable', timeTerm(), ...
    'source_unit', unit('EMPTY:0000260', 'frame'));
p = did2.schema.unitBindingProblems(doc, registry());
verifyEqual(testCase, numel(p), 3, strjoin(p, ' | '));
verifyTrue(testCase, any(startsWith(p, 'conditions')), 'hour is not on the hand-made list');
verifyTrue(testCase, any(startsWith(p, [cellName '(2)'])), 'the second value cell, in frames');
verifyTrue(testCase, any(startsWith(p, 'covariates')));
verifyFalse(testCase, any(startsWith(p, [cellName '(1)'])), 'seconds are admitted');
end

function testADocumentWithNoBoundVariableHasNoProblems(testCase)
% flat (UPDATED 2026-12-16, as above)
doc = struct();
doc.document_class = struct('class_name', 'observation');
doc.id = 'y';
doc.variable = struct('node', 'NCIT:C25150', 'name', 'Age');
cellName = cellNameOf(doc);
doc.(cellName) = struct('seconds', 86400, 'source_value', 1, ...
    'source_unit', unit('om:day', 'day'));
verifyEmpty(testCase, did2.schema.unitBindingProblems(doc, registry()));
end

function testADocumentWithClassBlocksIsNotRead(testCase)
% a body with class blocks is no v2 document ([no nested v2 governs stored
% documents]): it is not read, so it has no problems to report
doc = struct();
doc.document_class = struct('class_name', 'observation');
doc.base = struct('id', 'z');
doc.statement = struct('variable', timeTerm(), 'conditions', ...
    struct('variable', timeTerm(), 'source_unit', unit('om:hour', 'hour'), ...
    'quantity', struct('value', 3600, 'source_value', 1)));
verifyEmpty(testCase, did2.schema.unitBindingProblems(doc, registry()));
end

% ---- the switch and the loaded registry ---------------------------------------------

function testUnitBindingsIsArmedByDefault(testCase)
% INVERTED 2026-11-01: [unit lists widened then armed] (Decided by Jess Haley,
% 2026-11-01, did-schema did_v2_go_forward_class_audit.md; docs/V2_PLAN.md L3):
% did-schema widened the lists, then the check is switched on.
s = did2.schema.cache.strictMode('-reset');
if isempty(getenv('DID_ENFORCE_UNIT_BINDINGS'))
    verifyTrue(testCase, s.UnitBindings, ...
        'armed by default; DID_ENFORCE_UNIT_BINDINGS=0 turns it off');
end
end

function testTheLoadedRegistryHoldsTheSeededRows(testCase)
reg = did2.schema.cache.shared().bindingRegistry;
if ~isstruct(reg) || ~isfield(reg, 'unit_bindings')
    assumeFail(testCase, 'the loaded schema has no unit_bindings (did-schema before 74545bd)');
end
[tf, ~, governed] = did2.schema.unitInSet(timeTerm(), unit('om:second-Time', 'second'), reg);
verifyTrue(testCase, tf && governed, 'time admits seconds');
[tf, ~, governed] = did2.schema.unitInSet(struct('node', 'NCIT:C44477', 'name', 'X-Coordinate'), ...
    unit('om:micrometre', 'micrometre'), reg);
verifyTrue(testCase, tf && governed, 'X-Coordinate admits micrometres');
% INVERTED 2026-11-01 ([unit lists widened then armed]): frame is a time
% source unit; centimetre, nanometre, angstrom and pixel are coordinate ones
[tf, ~, governed] = did2.schema.unitInSet(timeTerm(), unit('EMPTY:0000260', 'frame'), reg);
verifyTrue(testCase, tf && governed, 'time admits frames');
for u = {{'om:nanosecond-Time', 'nanosecond'}, {'om:microsecond-Time', 'microsecond'}}
    [tf, ~, governed] = did2.schema.unitInSet(timeTerm(), unit(u{1}{:}), reg);
    verifyTrue(testCase, tf && governed, ['time admits ' u{1}{2}]);
end
for u = {{'om:centimetre', 'centimetre'}, {'om:nanometre', 'nanometre'}, ...
        {'om:angstrom', 'angstrom'}, {'om:pixel', 'pixel'}}
    [tf, ~, governed] = did2.schema.unitInSet(struct('node', 'NCIT:C44477', 'name', 'X-Coordinate'), ...
        unit(u{1}{:}), reg);
    verifyTrue(testCase, tf && governed, ['X-Coordinate admits ' u{1}{2}]);
end
end

% ---- fixture ------------------------------------------------------------------------

function n = cellNameOf(doc)
% the value cell's name unitBindingProblems reads for DOC: the loaded
% schema's (did2.schema.cache/valueCellIn), else `value`
n = 'value';
try
    [~, ~, c] = did2.schema.cache.shared().valueCellIn(doc);
    if ~isempty(c)
        n = c;
    end
catch
end
end

function t = timeTerm()
t = struct('node', 'om:Time', 'name', 'time');
end

function u = unit(node, name)
u = struct('node', node, 'name', name);
end

function r = registry()
row = struct('variable', timeTerm(), 'source_units', ...
    {{unit('om:second-Time', 'second'), unit('om:millisecond-Time', 'millisecond')}});
r = struct('unit_bindings', {{row}});
end
