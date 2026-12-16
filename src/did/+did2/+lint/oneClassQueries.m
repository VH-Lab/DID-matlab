function report = oneClassQueries(root, options)
%ONECLASSQUERIES Lint: a query that means one class names its class with `isa`.
%
%   REPORT = did2.lint.oneClassQueries(ROOT, 'Folders', FOLDERS, ...
%       'V1Templates', TEMPLATES, 'Allow', ALLOW) reads every .m file under
%   ROOT/FOLDERS and returns, for every query constructor call in code, how
%   it names its class. REPORT.Violations lists the calls that do not.
%
%   THE RULE. did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-12-02 [a one-class query names its class]:
%   "a query that means one class keeps its `isa <class>` filter (it states
%   intent, stays correct if another class later gains the field name, and
%   uses the class index); a query leaves `isa` out only when it is meant to
%   span classes ([shared-name query allowed])". In the flat layout a field
%   path no longer starts with its class's block, so a path alone
%   ('local_identifier', 'variable.node') does not say whose field it is.
%
%   THE HEURISTIC (text only; nothing is run). A STATEMENT is one logical
%   line: physical lines joined by `...` continuations, comments removed. A
%   CALL is `did2.query(`, `did.query(`, `ndi.query(`, or their
%   `.searchstruct(`, in code (not in a comment, not inside a quoted
%   string). Its FIRST ARGUMENT is read as
%     literal      a quoted string ending at the next `,` or `)`;
%     non-literal  anything else (a variable, an expression, a cell array);
%                  when it is a concatenation `['<text>' ...]` or a cell
%                  `{'<field>', ...}` (ndi.query's name/value form) whose
%                  first piece is a quoted string, that string's first
%                  segment is read as a literal's is for `v1 block` below;
%     none         no argument (`did2.query()`, the empty query).
%   Each call gets one verdict, the first that applies:
%     no field        no argument;
%     document-level  the literal '' (isa, depends_on, member_of_session,
%                     or): no field name to stand in for a class;
%     v1 block        a literal whose first segment (before `.` or `[`) is
%                     a did_v1 class block: a `property_list_name` of a v1
%                     template under V1TEMPLATES, or `document_class` /
%                     `depends_on`, which every v1 document holds. A
%                     carried v1 document keeps its class block, which only
%                     documents of that class and its subclasses hold, so
%                     the path itself names the class (`element.name`); a
%                     `base.*` path spans every class, as [shared-name
%                     query allowed] allows;
%     id              the literal 'id': an id names one document of any
%                     class, not a class ([idQuery for lookups that may see
%                     v1 ids], Jess Haley, 2026-12-15);
%     names its class the statement holds an `isa` term: the quoted
%                     operation 'isa' (not '~isa'), or a call of an
%                     `isaQuery(` helper;
%     exempt          the call is listed in ALLOW, with its reason;
%     VIOLATION       anything else: a flat or unknown field path, or a
%                     non-literal field, with no `isa` in its statement.
%   So a query whose `isa` is in an EARLIER statement of the same function
%   (`q = isaQuery(c); q = q & did2.query('name', ...)`) is a VIOLATION
%   until it is written in one statement or listed in ALLOW with the
%   reason. That is deliberate: the lint reads statements, not data flow.
%
%   ALLOW is an N-by-3 cell array {FILE, ARGUMENT, REASON}: FILE relative
%   to ROOT with `/`, ARGUMENT the first argument's text (a literal's
%   value without quotes, or the expression with its spaces collapsed),
%   REASON why that query spans classes or is not a search. A listed entry
%   that matches no call is reported in REPORT.Stale (not an error: the
%   code it named may have been removed on purpose).
%
%   Options:
%     Folders      cellstr of folders under ROOT to read ({'src'}).
%     V1Templates  cellstr of folders under ROOT holding did_v1 template
%                  .json files ({}).
%     V1Blocks     extra did_v1 block names ({}).
%     Allow        N-by-3 cell (cell(0, 3)).
%     Texts        instead of reading files: an N-by-2 cell {FILE, TEXT}
%                  of code to lint (for the lint's own tests).
%
%   REPORT fields: Root, Folders, Files (number of .m files read),
%   Templates (number of v1 template files read), V1Blocks, Calls (one
%   struct per call: file, line, constructor, argument, path, isa (the
%   statement holds an `isa` term), verdict), Counts (verdict -> number),
%   Violations, Stale, Summary (text: the denominator first).
%
%   See also did2.query.

arguments
    root {mustBeText}   % '' with Texts
    options.Folders = {'src'}
    options.V1Templates = {}
    options.V1Blocks = {}
    options.Allow = cell(0, 3)
    options.Texts = cell(0, 2)
end

root = char(root);
folders = cellstr(options.Folders);
allow = options.Allow;
if isempty(allow)
    allow = cell(0, 3);
end

% the did_v1 class blocks
[blocks, nTemplates] = v1Blocks(root, cellstr(options.V1Templates));
blocks = unique([blocks, {'document_class', 'depends_on'}, cellstr(options.V1Blocks)]);

% the code to read
texts = options.Texts;
if isempty(texts)
    files = {};
    for k = 1:numel(folders)
        files = [files, mFiles(fullfile(root, folders{k}))]; %#ok<AGROW>
    end
    texts = cell(numel(files), 2);
    for k = 1:numel(files)
        texts{k, 1} = relativePath(root, files{k});
        texts{k, 2} = fileread(files{k});
    end
end

calls = emptyCalls();
used = false(size(allow, 1), 1);
for k = 1:size(texts, 1)
    [c, u] = scanText(texts{k, 2}, texts{k, 1}, blocks, allow);
    calls = [calls, c]; %#ok<AGROW>
    used = used | u;
end

verdicts = {'no field', 'document-level', 'v1 block', 'id', 'names its class', ...
    'exempt', 'VIOLATION', 'in a string'};
counts = struct();
for k = 1:numel(verdicts)
    counts.(matlab.lang.makeValidName(verdicts{k})) = ...
        sum(strcmp({calls.verdict}, verdicts{k}));
end

report = struct();
report.Root = root;
report.Folders = folders;
report.Files = size(texts, 1);
report.Templates = nTemplates;
report.V1Blocks = blocks;
report.Calls = calls;
report.Counts = counts;
report.Violations = calls(strcmp({calls.verdict}, 'VIOLATION'));
report.Stale = allow(~used, :);
report.Summary = summarize(report, verdicts);
end

% ---------------------------------------------------------------- scanning

function [calls, used] = scanText(text, file, blocks, allow)
% every query constructor call in TEXT, with its verdict
calls = emptyCalls();
used = false(size(allow, 1), 1);
lines = regexp(text, '\r?\n', 'split');
n = numel(lines);
inBlock = false;
k = 1;
while k <= n
    code = '';
    mask = false(1, 0);
    lineOf = zeros(1, 0);
    while k <= n
        ln = lines{k};
        t = strtrim(ln);
        if inBlock
            if strcmp(t, '%}')
                inBlock = false;
            end
            k = k + 1;
            continue;
        end
        if strcmp(t, '%{')
            inBlock = true;
            k = k + 1;
            continue;
        end
        [c, m, cont] = codePart(ln);
        code = [code, c, ' ']; %#ok<AGROW>
        mask = [mask, m, false]; %#ok<AGROW>
        lineOf = [lineOf, repmat(k, 1, numel(c) + 1)]; %#ok<AGROW>
        k = k + 1;
        if ~cont
            break;
        end
    end
    if isempty(strtrim(code))
        continue;
    end
    [c, u] = callsIn(code, mask, lineOf, file, blocks, allow);
    calls = [calls, c]; %#ok<AGROW>
    used = used | u;
end
end

function [code, mask, cont] = codePart(s)
% the code of one physical line: up to a comment `%` or a continuation
% `...` outside a string. MASK marks the characters of quoted strings
% (quotes included). CONT is true when the line ends in `...`.
L = numel(s);
mask = false(1, L);
cont = false;
q = '';
i = 1;
while i <= L
    ch = s(i);
    if ~isempty(q)
        mask(i) = true;
        if ch == q
            if i < L && s(i + 1) == q   % '' or "" inside a string
                mask(i + 1) = true;
                i = i + 2;
                continue;
            end
            q = '';
        end
        i = i + 1;
        continue;
    end
    if ch == '%'
        break;
    end
    if ch == '.' && i + 2 <= L && strcmp(s(i:i + 2), '...')
        cont = true;
        break;
    end
    if ch == '"'
        q = '"';
        mask(i) = true;
    elseif ch == ''''
        if i > 1
            prev = s(i - 1);
        else
            prev = ' ';
        end
        isTranspose = isstrprop(prev, 'alphanum') || any(prev == ')]}_.''');
        if ~isTranspose
            q = '''';
            mask(i) = true;
        end
    end
    i = i + 1;
end
code = s(1:i - 1);
mask = mask(1:i - 1);
end

function [calls, used] = callsIn(code, mask, lineOf, file, blocks, allow)
% the calls in one statement
calls = emptyCalls();
used = false(size(allow, 1), 1);
[starts, ends, toks] = regexp(code, ...
    '(?<![\w.])((?:did2|did|ndi)\.query(?:\.searchstruct)?)\s*\(', ...
    'start', 'end', 'tokens');
if isempty(starts)
    return;
end
hasIsa = ~isempty(regexp(code, '[''"]isa[''"]|isaQuery\s*\(', 'once'));
for j = 1:numel(starts)
    rec = struct('file', file, 'line', lineOf(starts(j)), 'constructor', toks{j}{1}, ...
        'argument', '', 'path', '', 'isa', hasIsa, 'verdict', '');
    if mask(starts(j))
        rec.argument = 'in a string';
        rec.verdict = 'in a string';
        calls(end + 1) = rec; %#ok<AGROW>
        continue;
    end
    [kind, value] = firstArgument(code, mask, ends(j) + 1);
    rec.argument = kind;
    rec.path = value;
    [rec.verdict, hit] = verdictOf(kind, value, hasIsa, file, blocks, allow);
    used = used | hit;
    calls(end + 1) = rec; %#ok<AGROW>
end
end

function [kind, value] = firstArgument(code, mask, pos)
% the first argument of a call whose '(' ends just before POS
L = numel(code);
while pos <= L && any(code(pos) == sprintf(' \t'))
    pos = pos + 1;
end
if pos > L || code(pos) == ')'
    kind = 'none';
    value = '';
    return;
end
ch = code(pos);
if ch == '''' || ch == '"'
    j = pos + 1;
    out = '';
    closed = false;
    while j <= L
        if code(j) == ch
            if j < L && code(j + 1) == ch
                out(end + 1) = ch; %#ok<AGROW>
                j = j + 2;
                continue;
            end
            closed = true;
            break;
        end
        out(end + 1) = code(j); %#ok<AGROW>
        j = j + 1;
    end
    if closed
        k = j + 1;
        while k <= L && any(code(k) == sprintf(' \t'))
            k = k + 1;
        end
        if k <= L && any(code(k) == ',)')
            kind = 'literal';
            value = out;
            return;
        end
    end
end
% an expression: up to the first `,` or `)` outside brackets and strings
depth = 0;
e = pos;
while e <= L
    c = code(e);
    if ~mask(e)
        if any(c == '([{')
            depth = depth + 1;
        elseif any(c == ')]}')
            if depth == 0
                break;
            end
            depth = depth - 1;
        elseif c == ',' && depth == 0
            break;
        end
    end
    e = e + 1;
end
kind = 'non-literal';
value = regexprep(strtrim(code(pos:e - 1)), '\s+', ' ');
end

function [verdict, hit] = verdictOf(kind, value, hasIsa, file, blocks, allow)
hit = false(size(allow, 1), 1);
if strcmp(kind, 'none')
    verdict = 'no field';
    return;
end
if strcmp(kind, 'literal')
    if isempty(value)
        verdict = 'document-level';
        return;
    end
    head = regexp(value, '^[^.\[]+', 'match', 'once');
    if any(strcmp(blocks, head))
        verdict = 'v1 block';
        return;
    end
    if strcmp(value, 'id')
        verdict = 'id';
        return;
    end
end
if strcmp(kind, 'non-literal')
    % ['<text>' ...] or {'<field>', ...}: the first quoted piece's head
    head = regexp(value, '^[\[{]\s*''([^''.\[]+)[.\[''\]]', 'tokens', 'once');
    if ~isempty(head) && any(strcmp(blocks, head{1}))
        verdict = 'v1 block';
        return;
    end
end
if hasIsa
    verdict = 'names its class';
    return;
end
if ~isempty(allow)
    hit = strcmp(allow(:, 1), file) & strcmp(allow(:, 2), value);
end
if any(hit)
    verdict = 'exempt';
else
    verdict = 'VIOLATION';
end
end

% ---------------------------------------------------------------- inputs

function [blocks, nFiles] = v1Blocks(root, folders)
% the property_list_name of every did_v1 template under ROOT/FOLDERS
blocks = {};
nFiles = 0;
for k = 1:numel(folders)
    files = filesUnder(fullfile(root, folders{k}), '.json');
    for f = 1:numel(files)
        try
            d = jsondecode(fileread(files{f}));
        catch
            continue;
        end
        nFiles = nFiles + 1;
        if isstruct(d) && isfield(d, 'document_class') && isstruct(d.document_class) ...
                && isfield(d.document_class, 'property_list_name')
            p = d.document_class.property_list_name;
            if ischar(p) && ~isempty(p)
                blocks{end + 1} = p; %#ok<AGROW>
            end
        end
    end
end
blocks = unique(blocks);
end

function files = mFiles(folder)
files = filesUnder(folder, '.m');
end

function files = filesUnder(folder, ext)
% every file with extension EXT under FOLDER, folders starting with `.`
% skipped, in a stable order
files = {};
if ~isfolder(folder)
    return;
end
d = dir(folder);
names = sort({d.name});
for k = 1:numel(names)
    nm = names{k};
    if nm(1) == '.'
        continue;
    end
    p = fullfile(folder, nm);
    if isfolder(p)
        files = [files, filesUnder(p, ext)]; %#ok<AGROW>
    elseif numel(nm) > numel(ext) && strcmpi(nm(end - numel(ext) + 1:end), ext)
        files{end + 1} = p; %#ok<AGROW>
    end
end
end

function r = relativePath(root, p)
r = p;
if numel(p) > numel(root) && strcmp(p(1:numel(root)), root)
    r = p(numel(root) + 1:end);
end
r = strrep(r, '\', '/');
while ~isempty(r) && r(1) == '/'
    r = r(2:end);
end
end

function c = emptyCalls()
c = struct('file', {}, 'line', {}, 'constructor', {}, 'argument', {}, ...
    'path', {}, 'isa', {}, 'verdict', {});
end

function s = summarize(report, verdicts)
calls = report.Calls;
s = sprintf(['DENOMINATOR: %d .m file(s) under %s of %s; %d query constructor ' ...
    'call(s) in code or strings; %d did_v1 template file(s) read, %d v1 block name(s)\n'], ...
    report.Files, strjoin(report.Folders, ', '), report.Root, numel(calls), ...
    report.Templates, numel(report.V1Blocks));
for k = 1:numel(verdicts)
    s = [s, sprintf('  %6d  %s\n', sum(strcmp({calls.verdict}, verdicts{k})), verdicts{k})]; %#ok<AGROW>
end
v = report.Violations;
for k = 1:numel(v)
    s = [s, sprintf('  VIOLATION %s:%d %s(%s ...) has no isa in its statement\n', ...
        v(k).file, v(k).line, v(k).constructor, v(k).path)]; %#ok<AGROW>
end
for k = 1:size(report.Stale, 1)
    s = [s, sprintf('  stale exemption (matches no call): %s  %s\n', ...
        report.Stale{k, 1}, report.Stale{k, 2})]; %#ok<AGROW>
end
end
