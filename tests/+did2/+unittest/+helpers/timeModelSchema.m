function tmp = timeModelSchema(testCase)
%TIMEMODELSCHEMA Run the rest of a test on the time model's schema: the
%   loaded schema with did-schema #449's classes and the old time classes
%   removed.
%
%   TMP = did2.unittest.helpers.timeModelSchema(TESTCASE)
%
%   Step 3 of the time-model pass (did-schema #306): DID-matlab writes the
%   time model's `time_reference` only on a schema that declares it
%   (did2.schema.cache/hasTimeModel), and DID-matlab CI reads did-schema
%   `main`, which does not. So that both are exercised in every CI run, this
%   copies the loaded schema flat to a temporary folder (TMP) and, in the copy
%   only:
%     - replaces time_reference.json, interaction.json, assertion.json and
%       clock_alignment.json with did-schema #449's (branch
%       claude/time-model-step2-schema, head 788ba216, held verbatim under
%       tests/+did2/fixtures/time_model_449/): the concrete `time_reference`
%       with `value.start`/`value.end`, `frame_id`, `origin_id`,
%       `clock_owner_id` and the five per-time rules; the inline time and
%       the time rules on `interaction`; `assertion_no_time`; the
%       clock_alignment ends naming a `time_reference`;
%     - removes relative_time_reference.json and absolute_time_reference.json,
%       which is the shape recommended to the team: `value` declared and the
%       old classes retired in one did-schema change;
%     - while DID-matlab's checkRules does not know `interaction_has_time`
%       (VH-Lab/DID-matlab#577, open), drops that one rule from the copied
%       interaction.json, and says so. Once #577 is in, the rule stays.
%   It then points the schema cache at the copy and registers the teardowns
%   that point it back and delete the copy. As
%   did2.unittest.helpers.acquisitionConfigurationSchema does for its rename.

src = did2.schema.cache.shared().schemaPath;
tmp = tempname;
mkdir(tmp);
testCase.addTeardown(@() rmdir(tmp, 's'));
did2.schema.cache.copySchemaSet(src, tmp);
here = fileparts(mfilename('fullpath'));                 % tests/+did2/+unittest/+helpers
fixtures = fullfile(here, '..', '..', 'fixtures', 'time_model_449');
for f = {'time_reference', 'interaction', 'assertion', 'clock_alignment'}
    from = fullfile(fixtures, [f{1} '.json']);
    assertTrue(testCase, isfile(from), sprintf('missing fixture %s', from));
    copyfile(from, fullfile(tmp, [f{1} '.json']));
end
for f = {'relative_time_reference', 'absolute_time_reference'}
    p = fullfile(tmp, [f{1} '.json']);
    if isfile(p)
        delete(p);
    end
end
rules = fullfile(fileparts(which('did2.build.document')), 'private', 'checkRules.m');
if ~contains(fileread(rules), '''interaction_has_time''')
    p = fullfile(tmp, 'interaction.json');
    txt = fileread(p);
    out = regexprep(txt, ['\{\s*"name":\s*"interaction_has_time"[^{}]*\},\s*'], '');
    assertNotEqual(testCase, out, txt, 'interaction_has_time was not found to drop');
    fid = fopen(p, 'w', 'n', 'UTF-8');
    fwrite(fid, out, 'char');
    fclose(fid);
    fprintf(['timeModelSchema: checkRules does not know interaction_has_time ' ...
        '(VH-Lab/DID-matlab#577 open); dropped from the copied interaction.json\n']);
end
did2.schema.cache.setSchemaPath(tmp);
% (added after the rmdir, so it runs before it)
testCase.addTeardown(@() did2.schema.cache.setSchemaPath(src));
c = did2.schema.cache.shared();
assertTrue(testCase, c.hasTimeModel(), 'the copy does not declare the time model');
assertFalse(testCase, c.hasClass('relative_time_reference'), 'the copy still declares relative_time_reference');
end
