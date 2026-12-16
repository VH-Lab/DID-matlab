function contrastSensitivityRetiredSchema(testCase)
%CONTRASTSENSITIVITYRETIREDSCHEMA Run the rest of a test on a copy of the
%   loaded schema in which the `contrast_sensitivity` value kind has retired
%   into `contrast_sensitivity_calculation`.
%
%   did2.unittest.helpers.contrastSensitivityRetiredSchema(TESTCASE)
%
%   Decided by Jess Haley, 2026-12-16 [contrast sensitivity is its
%   calculator's shape] (did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#591): the kind's fields move into the
%   calculation and the kind retires. DID-matlab follows first (siblings
%   first, did-schema CLAUDE.md section 3), and its CI reads did-schema
%   `main`, which may still hold the kind. So that BOTH shapes are exercised
%   whatever `main` holds, this copies the loaded schema flat to a temporary
%   folder and, when the copy still has `contrast_sensitivity.json`:
%
%     - moves the kind's `fields` (the one cell, `contrast_sensitivity`) and
%       its `rules` into `contrast_sensitivity_calculation.json`, as text, so
%       nothing else moves;
%     - lists `value` in the calculation's superclasses in place of the kind;
%     - deletes `contrast_sensitivity.json`.
%
%   A copy already in the new shape is left as it is. It points the schema
%   cache at the copy, asserts that the calculation now declares the cell
%   itself (did2.schema.cache/valueCellField), and registers the teardowns
%   that point the cache back and delete the copy.

src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
kindFile = fullfile(tmp, 'contrast_sensitivity.json');
calcFile = fullfile(tmp, 'contrast_sensitivity_calculation.json');
assertTrue(testCase, isfile(calcFile), 'contrast_sensitivity_calculation.json is not in the schema in use');
if isfile(kindFile)
    kind = fileread(kindFile);
    calc = fileread(calcFile);
    kindFields = listAfter(testCase, kind, 'fields');
    kindRules = '';
    if ~isempty(regexp(kind, '"rules"\s*:\s*\[', 'once'))
        kindRules = listAfter(testCase, kind, 'rules');
    end
    % the calculation's own (empty) fields list takes the kind's
    [a, b] = regexp(calc, '"fields"\s*:\s*\[\s*\]', 'once');
    assertNotEmpty(testCase, a, 'contrast_sensitivity_calculation.json: expected an empty fields list');
    calc = [calc(1:a - 1) '"fields": ' kindFields calc(b + 1:end)];
    % `value` in place of the kind among its superclasses
    [a, b] = regexp(calc, '"class_name"\s*:\s*"contrast_sensitivity"', 'once');
    assertNotEmpty(testCase, a, 'contrast_sensitivity_calculation.json does not list the kind');
    calc = [calc(1:a - 1) '"class_name": "value"' calc(b + 1:end)];
    if ~isempty(kindRules)
        e = find(calc == '}', 1, 'last');
        calc = [calc(1:e - 1) ', "rules": ' kindRules calc(e:end)];
    end
    fid = fopen(calcFile, 'w', 'n', 'UTF-8');
    fwrite(fid, calc, 'char');
    fclose(fid);
    delete(kindFile);
end
did2.schema.cache.setSchemaPath(tmp);
% (added after the rmdir, so it runs before it)
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
cache = did2.schema.cache.shared();
assertFalse(testCase, cache.hasClass('contrast_sensitivity'), 'the copy still holds the kind');
[name, ~, owner] = cache.valueCellField('contrast_sensitivity_calculation');
assertEqual(testCase, {name, owner}, {'contrast_sensitivity', 'contrast_sensitivity_calculation'}, ...
    'the copy''s calculation does not declare the `contrast_sensitivity` cell itself');
end

function list = listAfter(testCase, t, key)
% the JSON list that is the value of the first "KEY" in T, as text
lb = regexp(t, ['"' key '"\s*:\s*\['], 'end', 'once');
assertNotEmpty(testCase, lb, ['no "' key '" list']);
list = t(lb:closing(t, lb));
end

function e = closing(t, s)
% the index of the bracket closing the one at S, skipping JSON strings
depth = 0;
inStr = false;
esc = false;
for i = s:numel(t)
    c = t(i);
    if inStr
        if esc
            esc = false;
        elseif c == '\'
            esc = true;
        elseif c == '"'
            inStr = false;
        end
        continue;
    end
    if c == '"'
        inStr = true;
    elseif c == '{' || c == '['
        depth = depth + 1;
    elseif c == '}' || c == ']'
        depth = depth - 1;
        if depth == 0
            e = i;
            return;
        end
    end
end
error('did2:unittest:contrastSensitivityRetiredSchema', 'unbalanced JSON from index %d', s);
end
