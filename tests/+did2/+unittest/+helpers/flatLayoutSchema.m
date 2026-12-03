function [nested, flat] = flatLayoutSchema(testCase)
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
%   See also did2.schema.cache/isFlat, did2.schema.cache.layoutIn.
nested = did2.schema.cache.shared();
src = nested.schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
setFlat(fullfile(tmp, 'did_schema_meta.json'));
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
