function [t, mapped] = imageFormatTerm(curie)
%IMAGEFORMATTERM The registered EDAM file format of an image's NCIT format.
%
%   [T, MAPPED] = did2.convert.imageFormatTerm(CURIE). [image formats are the
%   EDAM rows; Dab MAT layout] (1) (Decided by Jess Haley, 2026-12-11,
%   did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#414): the file format of a migrated image
%   data body is the registered EDAM term, each pair having the same meaning
%   (OLS4 definitions compared 2026-12-11):
%     NCIT:C70631  TIFF                          -> EDAM:format_3591 TIFF
%     NCIT:C85437  Portable Network Graphics     -> EDAM:format_3603 PNG
%     NCIT:C190180 MP4 Format                    -> EDAM:format_3997 MPEG-4
%   T is the EDAM term {node, name} (as the term registry writes it,
%   did2.convert.registeredTerm) and MAPPED true for one of the three NCIT
%   nodes; otherwise T is CURIE unchanged and MAPPED false. The round trip
%   compares a v1 NCIT format with the EDAM term written for it through this
%   table (did2.convert.roundtrip.imageStack).

arguments
    curie {mustBeText} = ''
end
t = curie;
mapped = false;
rows = table_();
hit = find(strcmpi(rows(:, 1), strtrim(char(curie))), 1);
if isempty(hit)
    return;
end
t = did2.convert.registeredTerm(rows{hit, 2}, rows{hit, 3});
mapped = true;
end

function rows = table_()
rows = { ...
    'NCIT:C70631',  'EDAM:format_3591', 'TIFF'; ...
    'NCIT:C85437',  'EDAM:format_3603', 'PNG'; ...
    'NCIT:C190180', 'EDAM:format_3997', 'MPEG-4'};
end
