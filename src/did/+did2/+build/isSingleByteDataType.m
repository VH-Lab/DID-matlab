function tf = isSingleByteDataType(dataType)
%ISSINGLEBYTEDATATYPE Is a did-schema `data_type` one byte per datum?
%
%   TF = did2.build.isSingleByteDataType(DATATYPE) is true for uint8, int8 and
%   bool (one byte per datum) and utf8 (a byte stream, which has no byte
%   order), false for anything else, '' included. For these a sampled body's
%   `byte_order` is "meaningless, and left empty" (did-schema
%   sampled_body.json).
%
%   See also did2.build.isMultibyteDataType, did2.build.checkByteOrderMultibyte.

tf = any(strcmp(strtrim(char(dataType)), {'uint8', 'int8', 'bool', 'utf8'}));
end
