function [ok, reason] = isPattern(pattern)
%ISPATTERN Whether text is a valid v2 rig file pattern.
%
%   [OK, REASON] = did2.convert.rigfiles.isPattern(PATTERN) checks PATTERN
%   against the I-Regexp grammar of RFC 9485 ("I-Regexp: An Interoperable
%   Regular Expression Format", section 3) and the one-group rule of
%   [file patterns are I-Regexp] (did-schema did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-11: "A pattern has at most one pair of
%   parentheses"). REASON names the first problem, or is '' when OK.
%
%   Two further refusals keep a pattern's meaning the same in the readers the
%   decision names (MATLAB `regexp` on ['^(?:' p ')$'], Python
%   `re.fullmatch`), and are Proposed (not decided):
%     - an unescaped '^' outside a bracket expression, and any '$' outside
%       one: I-Regexp reads them as ordinary characters, both engines as
%       anchors (write '\^' and '[$]');
%     - '\p{..}' and '\P{..}': MATLAB's regexp has no Unicode property
%       classes.
%   The same rules are did-schema's tools/check_file_patterns.py.
%
%   See also did2.convert.rigfiles.translate.

arguments
    pattern {mustBeTextScalar}
end

p = char(pattern);
s.p = p;
s.i = 1;
s.groups = 0;
s.err = '';
s = regexpAlt(s);
if isempty(s.err) && s.i <= numel(p)
    s.err = sprintf('unexpected ''%s'' at position %d', p(s.i), s.i);
end
if isempty(s.err) && s.groups > 1
    s.err = sprintf('%d pairs of parentheses (at most one, the stem)', s.groups);
end
ok = isempty(s.err);
reason = s.err;
end

function s = regexpAlt(s)
s = branch(s);
while isempty(s.err) && s.i <= numel(s.p) && s.p(s.i) == '|'
    s.i = s.i + 1;
    s = branch(s);
end
end

function s = branch(s)
while isempty(s.err) && s.i <= numel(s.p) && ~any(s.p(s.i) == '|)')
    s = atom(s);
    if isempty(s.err)
        s = quantifier(s);
    end
end
end

function s = atom(s)
c = s.p(s.i);
if c == '('
    s.groups = s.groups + 1;
    s.i = s.i + 1;
    s = regexpAlt(s);
    if isempty(s.err)
        if s.i > numel(s.p) || s.p(s.i) ~= ')'
            s.err = 'an unclosed ''(''';
        else
            s.i = s.i + 1;
        end
    end
elseif c == '.'
    s.i = s.i + 1;
elseif c == '\'
    s = escape(s);
elseif c == '['
    s = classExpr(s);
elseif any(c == '*+?{}]')
    s.err = sprintf('''%s'' at position %d has nothing to repeat or is unescaped', c, s.i);
elseif c == '^' || c == '$'
    s.err = sprintf(['''%s'' at position %d: an ordinary character in I-Regexp but an ' ...
        'anchor in MATLAB and Python (write ''\\^'' or ''[$]'')'], c, s.i);
else
    s.i = s.i + 1;   % NormalChar
end
end

function s = escape(s)
if s.i == numel(s.p)
    s.err = 'a trailing backslash';
    return;
end
n = s.p(s.i + 1);
if any(n == '()*+-.?[\]^nrt{|}')
    s.i = s.i + 2;
elseif n == 'p' || n == 'P'
    s.err = sprintf('''\\%s{..}'' at position %d: MATLAB regexp has no Unicode property classes', n, s.i);
else
    s.err = sprintf('''\\%s'' at position %d is not an I-Regexp escape', n, s.i);
end
end

function s = quantifier(s)
if s.i > numel(s.p)
    return;
end
c = s.p(s.i);
if any(c == '*+?')
    s.i = s.i + 1;
elseif c == '{'
    m = regexp(s.p(s.i:end), '^\{[0-9]+(,[0-9]*)?\}', 'match', 'once');
    if isempty(m)
        s.err = sprintf('a malformed range quantifier at position %d', s.i);
        return;
    end
    parts = strsplit(m(2:end-1), ',');
    if numel(parts) == 2 && ~isempty(parts{2}) && str2double(parts{2}) < str2double(parts{1})
        s.err = sprintf('the range quantifier %s has its maximum below its minimum', m);
        return;
    end
    s.i = s.i + numel(m);
end
end

function s = classExpr(s)
start = s.i;
s.i = s.i + 1;
if s.i <= numel(s.p) && s.p(s.i) == '^'
    s.i = s.i + 1;
end
first = true;
while true
    if s.i > numel(s.p)
        s.err = sprintf('an unterminated bracket expression at position %d', start);
        return;
    end
    c = s.p(s.i);
    if c == ']' && ~first
        s.i = s.i + 1;
        return;
    end
    if c == '-'
        % allowed first, or last before ']'
        if first || (s.i < numel(s.p) && s.p(s.i + 1) == ']')
            s.i = s.i + 1;
            first = false;
            continue;
        end
        s.err = sprintf('an unescaped ''-'' at position %d', s.i);
        return;
    end
    [lo, s] = ccChar(s);
    if ~isempty(s.err)
        return;
    end
    if s.i + 1 <= numel(s.p) && s.p(s.i) == '-' && s.p(s.i + 1) ~= ']'
        s.i = s.i + 1;
        [hi, s] = ccChar(s);
        if ~isempty(s.err)
            return;
        end
        if ~isempty(lo) && ~isempty(hi) && double(hi) < double(lo)
            s.err = sprintf('the range %s-%s is reversed', lo, hi);
            return;
        end
    end
    first = false;
end
end

function [ch, s] = ccChar(s)
ch = '';
c = s.p(s.i);
if c == '\'
    if s.i == numel(s.p)
        s.err = 'a trailing backslash';
        return;
    end
    n = s.p(s.i + 1);
    if n == 'p' || n == 'P'
        s = escape(s);
        return;
    end
    s = escape(s);
    if isempty(s.err)
        ch = n;
    end
elseif any(c == '[]')
    s.err = sprintf('an unescaped ''%s'' inside a bracket expression at position %d', c, s.i);
else
    ch = c;
    s.i = s.i + 1;
end
end
