function patterns = v1Patterns(value)
%V1PATTERNS A v1 navigator or metadata-reader pattern list as a cellstr.
%
%   PATTERNS = did2.convert.rigfiles.v1Patterns(VALUE) reads a v1
%   `filenavigator.fileparameters`, `epochprobemap_fileparameters` or
%   `daqmetadatareader.tab_separated_file_parameter` value: a cell or string
%   array, a struct with a `filematch` field, a single pattern, or the
%   MATLAB expression text v1 stores, e.g. "{ 'reference.txt', '.*\.rhd\>' }"
%   (only the quoted literals are read; '' inside one is a quote). PATTERNS
%   is a row cellstr, empty for an empty value.
%
%   See also did2.convert.rigfiles.translate.

arguments
    value
end

patterns = {};
if isstruct(value) && isscalar(value) && isfield(value, 'filematch')
    value = value.filematch;
end
if isstring(value)
    value = cellstr(value);
end
if iscell(value)
    patterns = reshape(cellfun(@char, value, 'UniformOutput', false), 1, []);
    return;
end
if ~ischar(value) || isempty(strtrim(value))
    return;
end
v = strtrim(value);
if v(1) == '{' || v(1) == ''''
    lits = regexp(v, '''((?:[^'']|'''')*)''', 'tokens');
    patterns = cellfun(@(t) strrep(t{1}, '''''', ''''), lits, 'UniformOutput', false);
else
    patterns = {v};
end
end
