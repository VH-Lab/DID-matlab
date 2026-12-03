function [nested, flat, kinds] = flatLayoutSchema(testCase, options)
%FLATLAYOUTSCHEMA Switch the shared schema cache to a FLAT copy of the loaded
%   schema set, for the length of a test class.
%
%   [NESTED, FLAT] = did2.unittest.helpers.flatLayoutSchema(TESTCASE) copies
%   the loaded schema set (did2.schema.cache.shared) to a temporary folder,
%   adds `"layout": "flat"` as the first key of the copy's
%   did_schema_meta.json (a text insertion, the only edit), and makes the
%   copy the shared schema (did2.schema.cache.setSchemaPath). NESTED is the
%   cache of the loaded set, FLAT the cache of the copy. Teardowns registered
%   on TESTCASE restore the schema path and delete the copy.
%
%   The mechanism of DID-matlab #576 (testBuildFlatLayoutReadBoth, flat-
%   layout step 3): did-schema `main` does not declare the layout yet (that
%   is step 8 of did-schema #414), so a flat schema is made by adding the
%   key to a copy. The class files are the loaded ones. A missing anchor is
%   an error, never a skip.
%
%   [NESTED, FLAT, KINDS] = flatLayoutSchema(TESTCASE, 'KindCells', true)
%   also names each value kind's cell for its kind, as did-schema will
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-02 [a quantity cell is named for its kind]; 2026-12-01
%   [data_body flag is external]): in the copy of every class that descends
%   directly from `value` and declares a field `value`, that field is renamed
%   for the class (`mass`, `ph`) and gains a boolean `external`, its last
%   field; `value`'s own
%   `data_body` is removed. Text edits at the files' fixed indentation (each
%   anchor must match exactly once, else an error). KINDS lists the classes
%   edited.
%
%   See also did2.schema.cache/isFlat, did2.schema.cache.layoutIn.
arguments
    testCase
    options.KindCells (1,1) logical = false
end
kinds = {};
nested = did2.schema.cache.shared();
src = nested.schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
setFlat(fullfile(tmp, 'did_schema_meta.json'));
if options.KindCells
    kinds = nameCellsForKinds(tmp);
end
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
flat = did2.schema.cache.shared();
if ~flat.isFlat()
    error('flatLayoutSchema:notFlat', 'the copy at %s does not read as flat', tmp);
end
end

function setFlat(file)
% add "layout": "flat" as the first key of did_schema_meta.json (a text
% insertion: a jsondecode/jsonencode round trip would rewrite the file)
if ~isfile(file)
    error('flatLayoutSchema:anchor', ...
        'the copied schema set has no did_schema_meta.json (%s)', file);
end
txt = fileread(file);
if contains(txt, '"layout"')
    error('flatLayoutSchema:anchor', '%s already has a "layout" key', file);
end
[s, e] = regexp(txt, '^\s*\{', 'once');
if isempty(s)
    error('flatLayoutSchema:anchor', '%s does not start with {', file);
end
txt = [txt(1:e) newline '    "layout": "flat",' txt(e+1:end)];
fid = fopen(file, 'w');
if fid < 0
    error('flatLayoutSchema:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end

function kinds = nameCellsForKinds(root)
% rename each value kind's `value` to its class name, add `external` to it,
% and remove `value`'s `data_body` (see the help)
kinds = {};
files = dir(fullfile(root, '**', '*.json'));
for k = 1:numel(files)
    file = fullfile(files(k).folder, files(k).name);
    txt = fileread(file);
    if ~contains(txt, '"document_class"')
        continue;
    end
    s = jsondecode(txt);
    if ~isfield(s, 'document_class') || ~isfield(s.document_class, 'superclasses') ...
            || isempty(s.document_class.superclasses)
        continue;
    end
    sc = s.document_class.superclasses;
    if iscell(sc); sc = [sc{:}]; end
    name = char(s.document_class.class_name);
    if strcmp(name, 'value')
        writeText(file, withoutDataBody(txt, file));
        continue;
    end
    if ~any(strcmp({sc.class_name}, 'value'))
        continue;
    end
    anchor = sprintf('\n            "name": "value",');
    at = strfind(txt, sprintf('\n            "name": "value",'));
    if isempty(at)
        continue;   % a kind with no cell of its own
    end
    if numel(at) ~= 1
        error('flatLayoutSchema:anchor', '%s: %d top-level `value` fields', file, numel(at));
    end
    cellEnd = strfind(txt(at:end), sprintf('\n        }'));
    if isempty(cellEnd)
        error('flatLayoutSchema:anchor', '%s: the `value` field does not end', file);
    end
    stop = at + cellEnd(1) - 1;
    body = txt(at:stop);
    body = strrep(body, sprintf(anchor), sprintf('\n            "name": "%s",', name));
    full = sprintf('\n            "fields": [\n');
    empty = sprintf('\n            "fields": []');
    if contains(body, full)
        % `external` last in the cell, after its value fields
        listAt = strfind(body, full);
        listEnd = strfind(body(listAt(1):end), sprintf('\n            ]'));
        if isempty(listEnd)
            error('flatLayoutSchema:anchor', '%s: the cell''s `fields` list does not end', file);
        end
        at2 = listAt(1) + listEnd(1) - 1;
        body = [body(1:at2-1) sprintf(',\n') externalField() body(at2:end)];
    elseif contains(body, empty)
        body = strrep(body, empty, [sprintf('\n            "fields": [\n') externalField() ...
            sprintf('\n            ]')]);
    else
        error('flatLayoutSchema:anchor', '%s: the `value` field has no `fields` list', file);
    end
    writeText(file, [txt(1:at-1) body txt(stop+1:end)]);
    kinds{end+1} = name; %#ok<AGROW>
end
if isempty(kinds)
    error('flatLayoutSchema:anchor', 'no value kind found under %s', root);
end
end

function txt = withoutDataBody(txt, file)
[s, e] = regexp(txt, ',\n {8}\{\n {12}"name": "data_body",.*?\n {8}\}', 'once');
if isempty(s)
    [s, e] = regexp(txt, '\n {8}\{\n {12}"name": "data_body",.*?\n {8}\},', 'once');
end
if isempty(s)
    error('flatLayoutSchema:anchor', '%s: no `data_body` field to remove', file);
end
txt = [txt(1:s-1) txt(e+1:end)];
end

function t = externalField()
t = strjoin({ ...
    '                {', ...
    '                    "name": "external",', ...
    '                    "type": "boolean",', ...
    '                    "blank_value": false,', ...
    '                    "default_value": false,', ...
    '                    "mustBeNonEmpty": false,', ...
    '                    "mustBeScalar": true,', ...
    '                    "mustNotHaveNaN": false,', ...
    '                    "queryable": true,', ...
    '                    "ontology": null,', ...
    '                    "documentation": "True when the value''s bytes are stored outside the document, in data bodies (test copy).",', ...
    '                    "constraints": {}', ...
    '                }'}, newline);
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('flatLayoutSchema:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
