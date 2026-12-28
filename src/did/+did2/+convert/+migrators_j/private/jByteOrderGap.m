function opts = jByteOrderGap(datumType, byteOrder)
%JBYTEORDERGAP The did2.build.sampledBody options for a v1 binary whose byte order v1 never states.
%
%   OPTS = jByteOrderGap(DATUMTYPE) is {'Gaps', G} when DATUMTYPE (the owner's
%   `data_type`, as jDatumType returns it) is multi-byte
%   (did2.build.isMultibyteDataType), G one gap for the body's `byte_order`;
%   {} otherwise (one byte per datum has no byte order). Append it to the
%   body's options; give no 'ByteOrder'.
%
%   OPTS = jByteOrderGap(DATUMTYPE, BYTEORDER), BYTEORDER the order the source
%   DOES state ('little' or 'big', jDatumType's third output for an NGFF
%   typestring), is {'ByteOrder', BYTEORDER} for a multi-byte type: a stated
%   order is written, never listed as a gap.
%
%   Decided by Jess Haley, 2026-12-28 [an unstated byte order is a gap]
%   (did-schema docs/plans/did_v2_go_forward_class_audit.md): multi-byte data
%   whose source never states its byte order leaves `byte_order` out and lists
%   it as a gap in the migration report; no 'little' is assumed. The v1
%   ngrid, image_stack and pyraview documents state none: their binaries are
%   written by MATLAB's fwrite on the producing machine, whose endianness the
%   document does not record. Checked by did2.build.checkByteOrderMultibyte
%   (jByteOrderCheck).
if nargin < 2; byteOrder = ''; end
opts = {};
if ~did2.build.isMultibyteDataType(datumType)
    return;
end
if ~isempty(byteOrder)
    opts = {'ByteOrder', char(byteOrder)};
else
    opts = {'Gaps', struct('field', did2.build.gapPath('sampled_body.byte_order', 'sampled_body'), ...
        'reason', sprintf(['the v1 document does not state the byte order of its ' ...
        '%s data ([an unstated byte order is a gap])'], char(datumType)))};
end
end
