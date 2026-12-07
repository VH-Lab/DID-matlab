function verifyTimesWritten(testCase, docs)
%VERIFYTIMESWRITTEN On the time model's schema, the times are `time_reference`.
%
%   did2.unittest.helpers.verifyTimesWritten(TESTCASE, DOCS) checks, when the
%   loaded schema declares the time model (did2.convert.timeModel; did-schema
%   #306, #449), that DOCS (documents or structs) hold at least one
%   `time_reference` and no relative_time_reference / absolute_time_reference
%   (Decided by Jess Haley, 2026-12-02, [old time classes retire as the new
%   value lands], [each time writer writes the new shape]). did-schema `main`
%   declares the time model (DID-matlab #608 removed the branch for a schema
%   without it). It is a check, never a pass by default.
names = cellfun(@className, docs, 'UniformOutput', false);
old = ismember(names, {'relative_time_reference', 'absolute_time_reference'});
new = strcmp(names, 'time_reference');
verifyTrue(testCase, any(new), 'the time model''s schema: no time_reference was written');
verifyFalse(testCase, any(old), sprintf( ...
    'the time model''s schema: a retired time class was written (%s)', ...
    strjoin(unique(names(old)), ', ')));
end

function n = className(d)
if isa(d, 'did2.document')
    d = d.toStruct();
end
n = '';
if isstruct(d) && isfield(d, 'document_class') && isfield(d.document_class, 'class_name')
    n = char(d.document_class.class_name);
end
end
