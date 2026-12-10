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
%   [data_body flag is external]; 2026-12-03 [external is declared on value,
%   not in the kind cell]): in the copy of every class that descends directly
%   from `value` and declares a field `value`, that field is renamed for the
%   class (`mass`, `ph`), and `value`'s own `data_body` is renamed `external`
%   (never put inside a cell). Text edits at the files' fixed indentation
%   (each anchor must match exactly once, else an error). KINDS lists the
%   classes edited.
%
%   A loaded schema set that already says `"layout": "flat"` (did-schema
%   #469, the switch) is copied as it is and never edited, 'KindCells'
%   included: KINDS then lists the kinds whose cell that schema names for
%   them. So the tests that use this helper run on either schema.
%
%   flatLayoutSchema(TESTCASE, 'EntityType', true) also renames the copy's
%   `entity` field `type` to `entity_type` (did-schema docs/plans/
%   did_v2_go_forward_class_audit.md, Decided by Jess Haley, 2026-12-01
%   [timestamps, entity_type and text_kind]: entity.type -> entity_type).
%
%   flatLayoutSchema(TESTCASE, 'DocumentRoot', true) also renames the copy's
%   root class `base` to `document` (its file, its class_name, and every
%   superclass entry and `must_refer_to_document_class` that names it), and
%   the root's `creation_timestamp` to `document_creation_timestamp`
%   (Decided by Jess Haley, 2026-11-30 [flat document layout is the target]:
%   "the root class is `document`"; 2026-12-01 [document_creation_timestamp]).
%
%   Each of the two renames edits only a copy that still holds the old name;
%   a copy that already holds the new one (a did-schema that has switched)
%   is left as it is, and a copy holding neither is an error, never a skip.
%
%   See also did2.schema.cache/isFlat, did2.schema.cache.layoutIn.
arguments
    testCase
    options.KindCells (1,1) logical = false
    options.EntityType (1,1) logical = false
    options.DocumentRoot (1,1) logical = false
end
kinds = {};
nested = did2.schema.cache.shared();
src = nested.schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
alreadyFlat = setFlat(fullfile(tmp, 'did_schema_meta.json'));
if options.KindCells
    kinds = nameCellsForKinds(tmp, alreadyFlat);
end
if options.EntityType
    renameEntityType(tmp);
end
if options.DocumentRoot
    renameRoot(tmp);
end
did2.schema.cache.setSchemaPath(tmp);
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
flat = did2.schema.cache.shared();
if ~flat.isFlat()
    error('flatLayoutSchema:notFlat', 'the copy at %s does not read as flat', tmp);
end
end

function alreadyFlat = setFlat(file)
% add "layout": "flat" as the first key of did_schema_meta.json (a text
% insertion: a jsondecode/jsonencode round trip would rewrite the file);
% ALREADYFLAT true when the file already says flat (nothing is written)
alreadyFlat = false;
if ~isfile(file)
    error('flatLayoutSchema:anchor', ...
        'the copied schema set has no did_schema_meta.json (%s)', file);
end
txt = fileread(file);
if contains(txt, '"layout"')
    % a schema set that already says flat (did-schema #469, the switch) is
    % the flat copy as it is; any other "layout" value is not one to add to
    if ~isempty(regexp(txt, '"layout"\s*:\s*"flat"', 'once'))
        alreadyFlat = true;
        return;
    end
    error('flatLayoutSchema:anchor', '%s already has a "layout" key that is not "flat"', file);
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

function kinds = nameCellsForKinds(root, alreadyFlat)
% rename each value kind's `value` to its class name, and `value`'s
% `data_body` to `external` (see the help)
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
        if ~alreadyFlat
            writeText(file, renameOnce(txt, 'data_body', 'external', file));
        end
        continue;
    end
    if ~any(strcmp({sc.class_name}, 'value'))
        continue;
    end
    if alreadyFlat
        % the loaded schema is the switched one: copied as it is, never
        % edited; KINDS lists the kinds whose cell it names for them
        if ownField(txt, name)
            kinds{end+1} = name; %#ok<AGROW>
        end
        continue;
    end
    if ~ownField(txt, 'value')
        continue;   % a kind with no cell of its own
    end
    writeText(file, renameOnce(txt, 'value', name, file));
    kinds{end+1} = name; %#ok<AGROW>
end
if isempty(kinds) && ~alreadyFlat
    error('flatLayoutSchema:anchor', 'no value kind found under %s', root);
end
end

function renameEntityType(root)
% the copy's `entity` field `type` renamed `entity_type` (see the help)
file = classFileIn(root, 'entity');
txt = fileread(file);
if ownField(txt, 'type')
    writeText(file, renameOnce(txt, 'type', 'entity_type', file));
elseif ~ownField(txt, 'entity_type')
    error('flatLayoutSchema:anchor', '%s declares neither `type` nor `entity_type`', file);
end
end

function renameRoot(root)
% the copy's root class `base` renamed `document`, and its
% creation_timestamp document_creation_timestamp (see the help)
files = dir(fullfile(root, '**', '*.json'));
names = {files.name};
hasBase = any(strcmp(names, 'base.json'));
hasDocument = any(strcmp(names, 'document.json'));
if ~hasBase && hasDocument
    return;   % the copy already names its root `document`
end
if ~hasBase || hasDocument
    error('flatLayoutSchema:anchor', ...
        'expected one root class file base.json and no document.json under %s', root);
end
from = classFileIn(root, 'base');
txt = fileread(from);
anchor = '"class_name": "base"';
if numel(strfind(txt, anchor)) ~= 1
    error('flatLayoutSchema:anchor', '%s: expected one %s', from, anchor);
end
txt = strrep(txt, anchor, '"class_name": "document"');
txt = renameOnce(txt, 'creation_timestamp', 'document_creation_timestamp', from);
writeText(fullfile(fileparts(from), 'document.json'), txt);
delete(from);
edited = 0;
for k = 1:numel(files)
    file = fullfile(files(k).folder, files(k).name);
    if strcmp(files(k).name, 'base.json') || ~isfile(file)
        continue;
    end
    txt = fileread(file);
    if ~contains(txt, '"document_class"')
        continue;
    end
    new = strrep(txt, '"class_name": "base"', '"class_name": "document"');
    new = strrep(new, '"must_refer_to_document_class": "base"', ...
        '"must_refer_to_document_class": "document"');
    if ~strcmp(new, txt)
        writeText(file, new);
        edited = edited + 1;
    end
end
if edited == 0
    error('flatLayoutSchema:anchor', 'no class under %s names `base` as a superclass', root);
end
end

function file = classFileIn(root, className)
% the one class file CLASSNAME.json under ROOT
hits = dir(fullfile(root, '**', [className '.json']));
if numel(hits) ~= 1
    error('flatLayoutSchema:anchor', '%d files %s.json under %s', numel(hits), className, root);
end
file = fullfile(hits(1).folder, hits(1).name);
end

function tf = ownField(txt, name)
% does the class file text declare a top-level field NAME (its `"name"` at the
% indentation of a class's own fields)
tf = contains(txt, sprintf('\n            "name": "%s",', name));
end

function txt = renameOnce(txt, from, to, file)
% the class's own top-level field FROM renamed TO (its `"name"` at the
% indentation of a class's own fields)
anchor = sprintf('\n            "name": "%s",', from);
at = strfind(txt, anchor);
if numel(at) ~= 1
    error('flatLayoutSchema:anchor', '%s: %d top-level `%s` fields', file, numel(at), from);
end
txt = strrep(txt, anchor, sprintf('\n            "name": "%s",', to));
end

function writeText(file, txt)
fid = fopen(file, 'w');
if fid < 0
    error('flatLayoutSchema:write', 'cannot write %s', file);
end
fwrite(fid, txt);
fclose(fid);
end
