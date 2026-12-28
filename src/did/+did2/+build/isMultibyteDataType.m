function tf = isMultibyteDataType(dataType)
%ISMULTIBYTEDATATYPE Is a did-schema `data_type` more than one byte per datum?
%
%   TF = did2.build.isMultibyteDataType(DATATYPE) is true for the value.json
%   `data_type` values whose datum is more than one byte: uint16, uint32,
%   uint64, int16, int32, int64, float16, float32, float64, complex64,
%   complex128. It is false for uint8, int8 and bool (one byte), utf8 (a byte
%   stream) and anything else, '' included.
%
%   Rule `byte_order_multibyte` (Decided by Jess Haley, 2026-12-27 [one
%   consistency batch], did-schema did_v2_go_forward_class_audit.md; the
%   2026-12-27 v2 schema review's D10): a sampled body of multi-byte data
%   states its `byte_order`.
%
%   See also did2.build.isSingleByteDataType, did2.build.checkByteOrderMultibyte.

tf = any(strcmp(strtrim(char(dataType)), {'uint16', 'uint32', 'uint64', ...
    'int16', 'int32', 'int64', 'float16', 'float32', 'float64', ...
    'complex64', 'complex128'}));
end
