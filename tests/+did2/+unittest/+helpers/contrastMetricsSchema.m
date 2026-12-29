function contrastMetricsSchema(testCase, nested)
%CONTRASTMETRICSSCHEMA Run the rest of a test on a copy of the loaded schema
%   whose contrast sensitivity fit entry declares its metrics under `metrics`
%   (NESTED true) or flat on the entry (NESTED false).
%
%   did2.unittest.helpers.contrastMetricsSchema(TESTCASE, NESTED)
%
%   [the shared fit entry] (Decided by Jess Haley, 2026-12-29, did-schema
%   docs/plans/did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#741 D4):
%   contrast sensitivity's fit metrics (sensitivity, relative_max_gain, the
%   half-maximum point, saturation_index) move under `model_fit.metrics`,
%   still `matrix`. DID-matlab follows first and writes them where the loaded
%   schema declares them (+migrators_j/private/jContrastSensitivityValue.m),
%   and DID-matlab CI reads did-schema `main`, which declares them flat until
%   did-schema's side lands. So that BOTH shapes are exercised in every CI
%   run, whatever did-schema `main` holds, this copies the loaded schema to a
%   temporary folder and, in the copy's contrast sensitivity class file
%   (contrastSensitivityCellClass), moves the metric field declarations of the
%   one `model_fit` field: NESTED true puts them in a `metrics` structure
%   field (the last of model_fit's fields), NESTED false puts a `metrics`
%   field's children back flat. A copy already in the asked shape is left as
%   it is. It then points the schema cache at the copy, asserts the writer's
%   probe reads NESTED, and registers the teardowns that point the cache back
%   and delete the copy.
%
%   The declarations are moved as text, the way interpolatedListSchema edits
%   a copy, so each keeps did-schema's own declaration (type `matrix`,
%   documentation) and nothing else in the file moves.

nested = logical(nested);
src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
cls = did2.unittest.helpers.contrastSensitivityCellClass();
f = fullfile(tmp, [cls '.json']);
assertTrue(testCase, isfile(f), [cls '.json is not in the schema in use']);
t = fileread(f);
t = rewrite(testCase, t, nested, cls);
fid = fopen(f, 'w', 'n', 'UTF-8');
fwrite(fid, t, 'char');
fclose(fid);
did2.schema.cache.setSchemaPath(tmp);
% (added after the rmdir, so it runs before it)
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
assertEqual(testCase, did2.unittest.helpers.schemaDeclares( ...
    'contrast_sensitivity_calculation', {'value', 'model_fit', 'metrics', 'sensitivity'}), ...
    nested, sprintf('the copy does not read as metrics nested = %d', nested));
assertEqual(testCase, did2.unittest.helpers.schemaDeclares( ...
    'contrast_sensitivity_calculation', {'value', 'model_fit', 'sensitivity'}), ...
    ~nested, sprintf('the copy does not read as metrics flat = %d', ~nested));
end

function t = rewrite(testCase, t, nested, cls)
s = regexp(t, '"name"\s*:\s*"model_fit"');
assertEqual(testCase, numel(s), 1, [cls ': expected one model_fit declaration']);
objStart = find(t(1:s - 1) == '{', 1, 'last');
objEnd = closing(t, objStart);
obj = t(objStart:objEnd);
lb = regexp(obj, '"fields"\s*:\s*\[', 'end', 'once');
assertNotEmpty(testCase, lb, [cls ': model_fit has no fields list']);
rb = closing(obj, lb);
[items, names] = elements(obj(lb:rb));
metricNames = {'sensitivity', 'relative_max_gain', 'half_maximum_below', 'c50', 'saturation_index'};
isMetric = ismember(names, metricNames);
isNest = strcmp(names, 'metrics');
indent = regexp(obj(lb + 1:end), '^\s*', 'match', 'once');
if nested
    if any(isNest) && ~any(isMetric)
        return;   % already nested
    end
    assertTrue(testCase, any(isMetric), [cls ': model_fit declares no metrics']);
    nest = ['{"name": "metrics", "type": "structure", "blank_value": {}, ' ...
        '"default_value": {}, "mustBeNonEmpty": false, "mustBeScalar": true, ' ...
        '"mustNotHaveNaN": false, "queryable": true, "ontology": null, ' ...
        '"documentation": "declared by the test helper contrastMetricsSchema ' ...
        '([the shared fit entry])", "constraints": {}, "fields": [' ...
        strjoin(items(isMetric), ', ') ']}'];
    kept = [items(~isMetric), {nest}];
else
    if ~any(isNest)
        return;   % already flat
    end
    inner = items{isNest};
    ilb = regexp(inner, '"fields"\s*:\s*\[', 'end', 'once');
    children = elements(inner(ilb:closing(inner, ilb)));
    kept = [items(~isNest), children];
end
list = ['[' indent strjoin(kept, [',' indent]) ']'];
obj = [obj(1:lb - 1) list obj(rb + 1:end)];
t = [t(1:objStart - 1) obj t(objEnd + 1:end)];
end

function [items, names] = elements(list)
% the top-level objects of the JSON array LIST (from '[' to ']'), as text,
% and each one's `name`
items = {};
names = {};
i = 2;
while i < numel(list)
    if list(i) == '{'
        e = closing(list, i);
        items{end+1} = list(i:e); %#ok<AGROW>
        names{end+1} = regexp(items{end}, '^\{\s*"name"\s*:\s*"([^"]*)"', 'tokens', 'once'); %#ok<AGROW>
        if isempty(names{end}); names{end} = ''; else; names{end} = names{end}{1}; end
        i = e + 1;
    else
        i = i + 1;
    end
end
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
error('did2:unittest:contrastMetricsSchema', 'unbalanced JSON from index %d', s);
end
