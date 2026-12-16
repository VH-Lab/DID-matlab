function tests = testOneClassQueryNamesItsClass
% testOneClassQueryNamesItsClass - a query that means one class names its
%   class with `isa` (a lint over DID-matlab's code; nothing is searched).
%
%   did-schema docs/plans/did_v2_go_forward_class_audit.md, Decided by Jess
%   Haley, 2026-12-02 [a one-class query names its class]: "a query that
%   means one class keeps its `isa <class>` filter (it states intent, stays
%   correct if another class later gains the field name, and uses the class
%   index); a query leaves `isa` out only when it is meant to span classes
%   ([shared-name query allowed])". Tracked in
%   Waltham-Data-Science/did-schema#414.
%
%   The heuristic is did2.lint.oneClassQueries (see its help): every
%   did2.query / did.query / ndi.query call in code under src/ and tools/
%   whose field is not '' (document-level), not a did_v1 class block
%   (`base.name`, `demoB.value`: the block names the class) and not `id`
%   must have an `isa` term in its own statement, or be listed in
%   EXEMPTIONS below with the reason it spans classes or is not a search.
%   tests/ is not read: the tests exercise the query engine on purpose
%   (a flat field with no `isa` is what testSqliteDbFlatLayout tests).
%
%   The first tests check the lint on code written here, so the lint cannot
%   pass by reading nothing; the last one reads this checkout.

tests = functiontests(localfunctions);
end

% ---- the lint, on code written here ----

function testAFlatFieldWithoutIsaIsReported(testCase)
r = lint({'q = did2.query(''local_identifier'', ''exact_string'', ''m'');'});
verifyVerdicts(testCase, r, {1, 'VIOLATION'});
verifyNumElements(testCase, r.Violations, 1);
verifyEqual(testCase, r.Violations(1).path, 'local_identifier');
end

function testIsaInTheSameStatementNamesTheClass(testCase)
r = lint({ ...
    'q = did2.query(''variable.node'', ''exact_string'', ''X'') & did2.query('''', ''isa'', ''statement'');'
    'q = did2.query('''', ''isa'', ''entity'') & ...'
    '    did2.query(''local_identifier'', ''exact_string'', ''m'');   % a comment'
    'q = and(did2.query(''name'', ''exact_string'', ''m''), did2.query('''', ''isa'', ''method''));'
    'q = ndi.v2.isaQuery(''method'') & ndi.query(''name'', ''exact_string'', n, '''');'
    });
verifyVerdicts(testCase, r, {1, 'names its class'; 1, 'document-level'; ...
    2, 'document-level'; 3, 'names its class'; 4, 'names its class'; ...
    4, 'document-level'; 5, 'names its class'});
verifyEmpty(testCase, r.Violations);
end

function testNegatedIsaDoesNotNameAClass(testCase)
r = lint({'q = did2.query('''', ''~isa'', ''entity'') & did2.query(''name'', ''exact_string'', ''m'');'});
verifyVerdicts(testCase, r, {1, 'document-level'; 1, 'VIOLATION'});
end

function testIsaInAnEarlierStatementIsNotSeen(testCase)
% the lint reads statements, not data flow: such a site is written in one
% statement or listed with its reason
r = lint({ ...
    'q = did2.query('''', ''isa'', ''entity'');'
    'q = q & did2.query(''local_identifier'', ''exact_string'', ''m'');'
    });
verifyVerdicts(testCase, r, {1, 'document-level'; 2, 'VIOLATION'});
end

function testV1BlocksIdAndNoFieldAreNotOneClassFieldQueries(testCase)
r = lint({ ...
    'a = did2.query(''element.name'', ''exact_string'', ''e'');'
    'b = did.query(''base.name'', ''regexp'', ''(.*)'');'
    'c = did2.query(''id'', ''exact_string'', x);'
    'd = did2.query();'
    'e = ndi.query({''base.session_id'', sid});'
    'f = did2.query([''element.'' g], ''hasfield'');'
    'h = did2.query.searchstruct(''depends_on'', ''depends_on'', ''x_id'', y);'
    });
verifyVerdicts(testCase, r, {1, 'v1 block'; 2, 'v1 block'; 3, 'id'; ...
    4, 'no field'; 5, 'v1 block'; 6, 'v1 block'; 7, 'v1 block'});
verifyEmpty(testCase, r.Violations);
end

function testCommentsAndStringsAreNotCalls(testCase)
r = lint({ ...
    '% q = did2.query(''name'', ''exact_string'', ''m'');'
    '%{'
    'q = did2.query(''name'', ''exact_string'', ''m'');'
    '%}'
    's = ''did2.query(''''name'''', ''''exact_string'''', ''''m'''')'';'
    'x = y''; q = 1; % did2.query(''name'', ''hasfield'')'
    });
verifyVerdicts(testCase, r, {5, 'in a string'});
verifyEmpty(testCase, r.Violations);
end

function testANonLiteralFieldIsReportedUnlessListed(testCase)
code = {'q = did2.query(f, ''exact_string'', ''m'');'};
r = lint(code);
verifyVerdicts(testCase, r, {1, 'VIOLATION'});
verifyEqual(testCase, r.Violations(1).path, 'f');
r = lint(code, {'x.m', 'f', 'a reason'; 'x.m', 'g', 'matches nothing'});
verifyVerdicts(testCase, r, {1, 'exempt'});
verifyEqual(testCase, r.Stale, {'x.m', 'g', 'matches nothing'});
end

% ---- this checkout ----

function testDidMatlabQueriesNameTheirClass(testCase)
here = fileparts(mfilename('fullpath'));            % <root>/tests/+did2/+unittest
root = fileparts(fileparts(fileparts(here)));       % <root>
r = did2.lint.oneClassQueries(root, 'Folders', {'src', 'tools'}, ...
    'V1Templates', {fullfile('src', 'did', 'example_schema')}, 'Allow', exemptions());
fprintf('%s', r.Summary);   % the denominator first
% the lint read something: files, calls and the v1 blocks it exempts
verifyGreaterThan(testCase, r.Files, 0, sprintf('no .m files under %s', root));
verifyGreaterThan(testCase, numel(r.Calls), 0, 'no query constructor call found');
verifyGreaterThan(testCase, r.Templates, 0, 'no did_v1 template read');
verifyTrue(testCase, any(strcmp(r.V1Blocks, 'base')), 'the did_v1 `base` block was not read');
verifyEmpty(testCase, r.Violations, ['A query that means one class names its class ' ...
    'with `isa` in the same statement ([a one-class query names its class], Jess ' ...
    'Haley, 2026-12-02); a query meant to span classes is listed in exemptions() ' ...
    'with its reason.' newline r.Summary]);
end

% ---- helpers ----

function x = exemptions()
% {file, first argument, why it spans classes or is not a search}
x = {
    'src/did/+did/database.m', 'query_struct.field', ...
        'did.database rebuilds, from one term of a query it was given, the same term as a did.query: the caller''s query, not a new one'
    'src/did/+did2/query.m', 'field', ...
        'did2.query''s own constructor: every query is built here'
    };
end

function r = lint(lines, allow)
if nargin < 2
    allow = cell(0, 3);
end
r = did2.lint.oneClassQueries('', 'Texts', {'x.m', strjoin(lines(:)', newline)}, ...
    'V1Blocks', {'base', 'element'}, 'Allow', allow);
end

function verifyVerdicts(testCase, r, expected)
% EXPECTED: {line, verdict; ...} in order of the calls
got = [{r.Calls.line}', {r.Calls.verdict}'];
verifyEqual(testCase, got, expected, r.Summary);
end
