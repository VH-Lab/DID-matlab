function c = softwareComponent(name, version, url)
%SOFTWARECOMPONENT The software that a v1 `app` block names: the component
%   that ran, named as its repository names it, and the program it is part of.
%
%   C = did2.convert.softwareComponent(NAME, VERSION, URL), from a v1 `app`
%   block's name, version and url. C is a struct:
%     program     the program: the repository the url names ('NDI-matlab',
%                 'NDIcalc-vis-matlab', 'JRCLUST'), '' when there is no url
%     component   the component that ran, as its repository names it at
%                 VERSION ('ndi.app.stimulus.decoder' for v1
%                 'ndi_app_stimulus_decoder'); NAME when no row of the table
%                 below names it
%     isProgram   true when the component is itself the program (NAME is the
%                 program, e.g. JRCLUST), or there is no url to name a
%                 program by: one entity, with its version
%     verified    true when the row's name was read from the repository at
%                 VERSION (the commits each row lists)
%     why         '' when verified; else why the name is not verified
%
%   [software components are named as their repo calls them] (Decided by Jess
%   Haley, 2026-12-11, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#535), amending [software is the program at
%   its version] (the same day): a document's `software_id` points at a
%   `software` entity for the component that ran, "named exactly as its
%   repository names it at the version that ran (the class's file path at that
%   commit, not v1's `app.name` string)". Each component is "part of" a
%   `software` entity for its program, one per program per version, which
%   carries the version as a `version number` (IAO:0000129) assertion. A
%   component that is itself a program (JRCLUST) is one entity with its
%   version. did2.convert.softwareComponentV1Name is the inverse (the round
%   trip's v1 `app.name`); the table is did2.convert.softwareComponentTable.
%
%   THE TABLE (did2.convert.softwareComponentTable). Each row was read from the repository at every commit it lists
%   (git ls-tree of the class file, and the constructor's v1 name string, on
%   2026-12-11): the component is the class file's path at that commit
%   ('+ndi/+app/+stimulus/decoder.m' or 'src/ndi/+ndi/+app/+stimulus/
%   decoder.m' -> ndi.app.stimulus.decoder). The commits are those the
%   corpora's `app.version` names (20211116, B, Dab, Soph; JH and PRED hold no
%   `app` block). A NAME a row holds at a VERSION it does not list is written
%   with the row's name and VERIFIED false (Proposed (not decided): the class
%   file was not read at that commit); a NAME no row holds is written as v1
%   gives it, VERIFIED false. Either is reported by the caller.

arguments
    name {mustBeText} = ''
    version {mustBeText} = ''
    url {mustBeText} = ''
end

name = strtrim(char(name));
version = strtrim(char(version));
url = strtrim(char(url));
c = struct('program', programOf(url), 'component', name, 'isProgram', false, ...
    'verified', false, 'why', '');
if isempty(c.program) || strcmpi(c.program, name)
    % no program to name it by, or it is itself the program (JRCLUST)
    c.isProgram = true;
    if ~isempty(c.program)
        c.component = name;
    end
    c.verified = true;
    return;
end
rows = did2.convert.softwareComponentTable();
hit = find(strcmpi(rows(:, 1), c.program) & strcmp(rows(:, 2), name), 1);
if isempty(hit)
    c.why = sprintf(['no row of did2.convert.softwareComponent names "%s" of %s: ' ...
        'written as v1 gives it'], name, c.program);
    return;
end
c.component = rows{hit, 3};
c.verified = any(strcmpi(rows{hit, 4}, version));
if ~c.verified
    c.why = sprintf(['"%s" of %s at %s: the class file was not read at that ' ...
        'commit; written as %s'], name, c.program, version, c.component);
end
end

function p = programOf(url)
% the program a url names: the repository, its last path segment without '.git'
p = '';
parts = regexp(url, '[^/]+', 'match');
if numel(parts) < 2
    return;
end
p = regexprep(parts{end}, '\.git$', '');
end
