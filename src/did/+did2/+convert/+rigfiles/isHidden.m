function tf = isHidden(relpath)
%ISHIDDEN Whether a relative path is in, or is, a hidden file or folder.
%
%   TF = did2.convert.rigfiles.isHidden(RELPATH) is true when any '/'-separated
%   part of RELPATH begins with '.', e.g. '.ndi/reference.txt' or
%   't00001/._spike2data.smr'. RELPATH may be a cell array; TF is then a
%   logical array of the same size.
%
%   v1 never matched such files: vhlab-toolbox-matlab findfilegroups.m skips
%   subfolders whose names begin with '.' (lines 87-89, "drop subdirectories
%   whose names begin with '.'"), and ndi.util.removehiddenfilegroups drops a
%   group holding a file whose name begins with '.'. NDI writes its own
%   '<session>/.ndi/reference.txt', which a translated pattern such as
%   '([^/]+)/reference\.txt' would otherwise match (did-schema #414).
%
%
%   A copy of NDI-matlab's ndi.file.pattern.isHidden, which is NDI's one routine
%   ([epochs are equal stems]); DID-matlab cannot call NDI-matlab, and the
%   migration's corpus check (did2.convert.rigfiles.corpusCheck) must group
%   files exactly as NDI will. NDI-matlab's TestStemGroups compares the two
%   when both are on the path.
%
%   See also did2.convert.rigfiles.stemGroups.

arguments
    relpath
end

if iscell(relpath)
    tf = cellfun(@one, relpath);
else
    tf = one(relpath);
end
end

function tf = one(p)
p = char(p);
tf = ~isempty(p) && (p(1) == '.' || ~isempty(strfind(p, '/.')));
end
