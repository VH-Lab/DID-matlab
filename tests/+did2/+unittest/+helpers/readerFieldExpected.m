function ex = readerFieldExpected(readerString)
%READERFIELDEXPECTED What the migration writes for a v1 reader string, on the
%   loaded schema.
%
%   EX = did2.unittest.helpers.readerFieldExpected(READERSTRING) is a struct:
%     field    the acquisition_reader field the string is written to:
%              `reader_string` (did-schema `main`, and a flat copy of it), or
%              `format` (the switched schema, did-schema #414, [field renames
%              for consistency]; did2.schema.renamedField)
%     value    what that field holds: READERSTRING itself, or its file-format
%              term (did2.convert.readerFormat('toTerm', ...))
%     carried  true when the schema names the format by term only and
%              did2.convert.readerFormat has no term for READERSTRING: the
%              migrator then carries the document whole as v1, noted, rather
%              than drop the string (field and value are then '' and [])
%
%   For the reader tests, so each asserts what its schema's writer must do.
%
%   See also did2.convert.readerFormat, did2.convert.migrators_j.daqreader.
ex = struct('field', 'reader_string', 'value', readerString, 'carried', false);
f = did2.schema.renamedField('acquisition_reader', 'reader_string');
if strcmp(f, 'reader_string')
    return;
end
[t, found] = did2.convert.readerFormat('toTerm', readerString);
if found
    ex.field = f;
    ex.value = t;
else
    ex = struct('field', '', 'value', [], 'carried', true);
end
end
