function [pattern, ok, reason] = translate(v1pattern, navigatorClass)
%TRANSLATE A v1 file-navigator pattern as a v2 rig file pattern (I-Regexp).
%
%   [PATTERN, OK, REASON] = did2.convert.rigfiles.translate(V1PATTERN,
%   NAVIGATORCLASS) translates one v1 `filenavigator.fileparameters`
%   pattern, read by the v1 navigator class NAVIGATORCLASS (e.g.
%   'ndi.file.navigator.epochdir'), into a v2 rig file pattern: an I-Regexp
%   (RFC 9485) with at most one pair of parentheses, the stem, matched
%   against the file's path relative to the session folder. OK is false, and
%   REASON says why, when the pattern or navigator has no translation; then
%   PATTERN is ''.
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md:
%   Decided by Jess Haley, 2026-12-11 [file patterns are I-Regexp]:
%   "Migration translates v1's `#` into `(.+)`, `\d` into `[0-9]`, and drops
%   `\>`".
%   Decided by Jess Haley, 2026-12-11 [epochs are equal stems]: v1's three
%   grouping rules "each reduce to equal captured stems when a pattern is
%   matched against the file's path relative to the session folder:
%   `([^/]+)/.*\.rhd`, `(.+)\.nev`, `(.+)_[0-9]{6}_[0-9]{6}\.rhd`".
%
%   The rules, in order:
%     1. a leading '^' and a trailing unescaped '$' are dropped (the match is
%        always whole);
%     2. a trailing '\>' (MATLAB end of word) is dropped; one anywhere else,
%        or a '\<', has no translation;
%     3. '\d' becomes '[0-9]'; any other backslash class ('\w', '\s', '\b')
%        has no translation;
%     4. '(.*)' becomes '.*' (v1's capturing group that is not a stem; the
%        one pair of parentheses is kept for the stem); any other '(' has no
%        translation;
%     5. an unescaped '.' outside a bracket expression that is not followed
%        by '*', '+', '?' or '{' becomes '\.' (v1's 'reference.txt' meant a
%        literal dot);
%     6. '#' is the stem (placed by rule 8); a pattern with two has no
%        translation;
%     7. v1 matched a pattern against a file's base name, so nothing of it
%        may cross a folder: a '.' wildcard becomes '[^/]', and a negated
%        bracket expression also excludes '/';
%     8. by navigator, so that a translated pattern reaches exactly the
%        folders v1 searched: 'ndi.file.navigator.epochdir' (files in
%        first-level subfolders only) prefixes '([^/]+)/', and its pattern
%        must not hold '#'; 'ndi.file.navigator.rhd_series' (the session
%        folder only) writes '#' as '([^/]+)'; 'ndi.file.navigator' (every
%        folder at any depth, grouped within a folder) writes '#' as '(.+)',
%        whose text before the base name is the file's folder; the last two
%        must hold '#'; any other navigator class has no translation here.
%   Rules 1, 4 (the '(.*)' part) and 5 are not in the decision lines; they
%   follow the syntax study's translation (did-schema #414) and are listed
%   as Proposed (not decided) in the build report. Rules 7 and 8 keep v1's
%   depth and scope, as [one defined file pattern syntax] requires ("a
%   corpus run fails if a translated pattern selects a different file set
%   than v1 did"). The corpus check
%   (did2.convert.rigfiles.corpusCheck) is what proves each translated rig
%   selects v1's files and epochs.
%
%   See also did2.convert.rigfiles.isPattern, did2.convert.rigfiles.corpusCheck.

arguments
    v1pattern {mustBeTextScalar}
    navigatorClass {mustBeTextScalar}
end

pattern = '';
ok = false;
p = char(v1pattern);
STEM = char(1);   % where the stem goes, until rule 8 places it

% 1. anchors
if ~isempty(p) && p(1) == '^'
    p = p(2:end);
end
if numel(p) >= 1 && p(end) == '$' && ~endsEscaped(p, numel(p))
    p = p(1:end-1);
end
% 2. end of word
if numel(p) >= 2 && strcmp(p(end-1:end), '\>') && ~endsEscaped(p, numel(p) - 1)
    p = p(1:end-2);
end

out = '';
nStem = 0;
inClass = false;
i = 1;
while i <= numel(p)
    c = p(i);
    if c == '\'
        if i == numel(p)
            reason = 'a trailing backslash';
            return;
        end
        n = p(i+1);
        if n == 'd'
            if inClass
                out = [out '0-9']; %#ok<AGROW>
            else
                out = [out '[0-9]']; %#ok<AGROW>
            end
        elseif any(n == 'wWsSbBDpP<>')
            reason = sprintf('the class or assertion ''\\%s'' has no I-Regexp translation', n);
            return;
        elseif n == '#'
            out = [out '#']; %#ok<AGROW>   % a literal '#', ordinary in I-Regexp
        else
            out = [out c n]; %#ok<AGROW>
        end
        i = i + 2;
        continue;
    end
    if inClass
        out = [out c]; %#ok<AGROW>
        if c == ']'
            inClass = false;
        end
        i = i + 1;
        continue;
    end
    switch c
        case '['
            inClass = true;
            out = [out c]; %#ok<AGROW>
            if i < numel(p) && p(i+1) == '^'
                out = [out '^/']; %#ok<AGROW>   % rule 7: a negated class never admits '/'
                i = i + 1;
            end
            if i < numel(p) && p(i+1) == ']'
                out = [out '\]']; %#ok<AGROW>
                i = i + 1;
            end
        case '('
            if startsWith(p(i:end), '(.*)')
                out = [out '[^/]*']; %#ok<AGROW>
                i = i + 4;
                continue;
            end
            reason = 'a group other than ''(.*)'' (only the stem may be parenthesised)';
            return;
        case ')'
            reason = 'an unbalanced '')''';
            return;
        case '.'
            if i < numel(p) && any(p(i+1) == '*+?{')
                out = [out '[^/]']; %#ok<AGROW>   % rule 7: within the base name
            else
                out = [out '\.']; %#ok<AGROW>
            end
        case '#'
            nStem = nStem + 1;
            if nStem > 1
                reason = 'more than one ''#''';
                return;
            end
            out = [out STEM]; %#ok<AGROW>   % placed by navigator (rule 8)
        case {'^', '$'}
            reason = sprintf('an anchor ''%s'' inside the pattern', c);
            return;
        otherwise
            out = [out c]; %#ok<AGROW>
    end
    i = i + 1;
end
if inClass
    reason = 'an unterminated bracket expression';
    return;
end

switch char(navigatorClass)
    case 'ndi.file.navigator.epochdir'
        if nStem > 0
            reason = 'an epochdir pattern holding ''#'' (two stems: the folder and the #)';
            return;
        end
        out = ['([^/]+)/' out];
    case {'ndi.file.navigator', 'ndi.file.navigator.rhd_series'}
        if nStem == 0
            reason = sprintf(['a %s pattern without ''#'': v1 groups such files by ' ...
                'folder, which no stem of this pattern states'], char(navigatorClass));
            return;
        end
        if strcmp(char(navigatorClass), 'ndi.file.navigator')
            out = strrep(out, STEM, '(.+)');
        else
            out = strrep(out, STEM, '([^/]+)');
        end
    otherwise
        reason = sprintf('no translation for the navigator class %s', char(navigatorClass));
        return;
end

[valid, why] = did2.convert.rigfiles.isPattern(out);
if ~valid
    reason = ['the translation ' out ' is not a rig file pattern: ' why];
    return;
end
pattern = out;
ok = true;
reason = '';
end

function tf = endsEscaped(p, k)
%ENDSESCAPED Whether character K of P is escaped by an odd run of backslashes.
n = 0;
j = k - 1;
while j >= 1 && p(j) == '\'
    n = n + 1;
    j = j - 1;
end
tf = mod(n, 2) == 1;
end
