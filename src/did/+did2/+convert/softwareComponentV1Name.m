function name = softwareComponentV1Name(program, component)
%SOFTWARECOMPONENTV1NAME The v1 `app.name` of a software COMPONENT of PROGRAM.
%
%   NAME = did2.convert.softwareComponentV1Name(PROGRAM, COMPONENT), the
%   inverse of did2.convert.softwareComponent: the v1 name the row of
%   did2.convert.softwareComponentTable gives ('ndi_app_stimulus_decoder' for
%   NDI-matlab's ndi.app.stimulus.decoder), COMPONENT itself when no row
%   names it. The round trips rebuild v1's `app.name` with it ([software
%   components are named as their repo calls them], Decided by Jess Haley,
%   2026-12-11).

arguments
    program {mustBeText} = ''
    component {mustBeText} = ''
end
name = strtrim(char(component));
rows = did2.convert.softwareComponentTable();
hit = find(strcmpi(rows(:, 1), strtrim(char(program))) & strcmp(rows(:, 3), name), 1);
if ~isempty(hit)
    name = rows{hit, 2};
end
end
