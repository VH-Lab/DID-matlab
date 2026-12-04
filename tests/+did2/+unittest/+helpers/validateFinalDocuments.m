function report = validateFinalDocuments(corpusName, docs, options)
%VALIDATEFINALDOCUMENTS Validate every final document of a corpus run; fail on any invalid.
%
%   REPORT = did2.unittest.helpers.validateFinalDocuments(CORPUSNAME, DOCS)
%   validates every document in DOCS (a corpus run's FINAL documents,
%   result.migrated, after every batch post-pass) with
%   did2.schema.cache.shared().validateDocument, prints the counts with
%   their denominators FIRST, then the failures grouped by class, field and
%   message, then the first examples; and raises
%   'did2:unittest:finalDocumentsInvalid' when any document fails.
%
%   Decided by Jess Haley, 2026-12-04 (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md) [corpus runs fail on an
%   invalid document]; VH-Lab/DID-matlab#600. Now that the corpus drivers
%   hold one migration report for the run (#604), a final document the
%   report excuses validates, so an invalid one is a defect and fails the
%   run instead of passing unseen.
%
%   CALL IT WHILE THE RUN'S MIGRATION REPORT IS STILL HELD: the validator
%   accepts a gap only when the report held lists it
%   (did2.schema.reportedGaps), so after migrationReport('end') a document
%   the report excuses would read as invalid.
%
%   COUNTED, NOT VALIDATED: a document stamped v1 ('did_v1', explicit) is a
%   v1 document carried by decision; V_eta is not its contract and
%   validateDocument skips it, so it is counted under v1_stamped_skipped
%   and never under validated. A document that cannot be read as a struct
%   is a FAILURE (class '?', identifier did2:unittest:unreadableDocument),
%   never a skip.
%
%   Options:
%     'Examples' (default 10)  how many failing documents to print in full
%                              (id, class, identifier, message)
%     'Throw'    (default true) false returns the report without raising
%                              (the report is the same either way)
%
%   REPORT fields: corpus, documents_given, validated, passed, failed,
%   v1_stamped_skipped, unreadable, failure_groups (struct array:
%   class_name, field, identifier, message, count), examples (struct
%   array: id, class_name, identifier, message).
%
%   See also did2.schema.cache, did2.schema.isV1Stamp,
%            did2.unittest.helpers.runCorpusDiscovery.

arguments
    corpusName (1,:) char
    docs
    options.Examples (1,1) double {mustBeNonnegative, mustBeInteger} = 10
    options.Throw (1,1) logical = true
end

if isa(docs, 'did2.document') || isstruct(docs)
    docs = num2cell(docs(:));
elseif isempty(docs)
    docs = {};
end
docs = docs(:);

report = struct('corpus', corpusName, 'documents_given', numel(docs), ...
    'validated', 0, 'passed', 0, 'failed', 0, 'v1_stamped_skipped', 0, ...
    'unreadable', 0, ...
    'failure_groups', struct('class_name', {}, 'field', {}, ...
        'identifier', {}, 'message', {}, 'count', {}), ...
    'examples', struct('id', {}, 'class_name', {}, 'identifier', {}, 'message', {}));

c = did2.schema.cache.shared();
groupIndex = containers.Map('KeyType', 'char', 'ValueType', 'double');
for d = 1:numel(docs)
    s = docs{d};
    try
        if isa(s, 'did2.document')
            s = s.toStruct();
        end
        if ~isstruct(s) || ~isscalar(s)
            error('did2:unittest:unreadableDocument', ...
                'final document %d is a %s, not a document', d, class(docs{d}));
        end
    catch readErr
        report.unreadable = report.unreadable + 1;
        report = addFailure(report, groupIndex, '?', sprintf('#%d', d), ...
            'did2:unittest:unreadableDocument', readErr.message, options.Examples);
        continue;
    end
    isV1 = false;
    try
        isV1 = did2.schema.isV1Stamp(s, 'Explicit', true);
    catch
        % an unreadable stamp is validated, and validateDocument says why
    end
    if isV1
        report.v1_stamped_skipped = report.v1_stamped_skipped + 1;
        continue;
    end
    report.validated = report.validated + 1;
    try
        c.validateDocument(s);
        report.passed = report.passed + 1;
    catch e
        report = addFailure(report, groupIndex, className(s), docId(s), ...
            e.identifier, e.message, options.Examples);
    end
end

% DENOMINATORS FIRST, unconditionally
fprintf(['\n--- FINAL DOCUMENT VALIDATION (%s) ---\n' ...
    '  %d final document(s) given; %d validated (%d passed, %d FAILED); ' ...
    '%d v1-stamped skipped (carried as v1, not V_eta); %d unreadable ' ...
    '(counted as failed)\n'], corpusName, report.documents_given, ...
    report.validated, report.passed, report.failed - report.unreadable, ...
    report.v1_stamped_skipped, report.unreadable);
if report.failed > 0
    [~, order] = sort([report.failure_groups.count], 'descend');
    report.failure_groups = report.failure_groups(order);
    fprintf('  failed, by class / field / identifier / message (%d group(s)):\n', ...
        numel(report.failure_groups));
    for k = 1:numel(report.failure_groups)
        g = report.failure_groups(k);
        fprintf('    %7d  %s / %s / %s / %s\n', g.count, g.class_name, ...
            g.field, g.identifier, g.message);
    end
    fprintf('  the first %d of %d failing document(s):\n', ...
        numel(report.examples), report.failed);
    for k = 1:numel(report.examples)
        x = report.examples(k);
        fprintf('    %s (%s) %s: %s\n', x.id, x.class_name, x.identifier, x.message);
    end
end

if options.Throw && report.failed > 0
    lines = arrayfun(@(g) sprintf('  %d  %s / %s / %s / %s', g.count, ...
        g.class_name, g.field, g.identifier, g.message), ...
        report.failure_groups, 'UniformOutput', false);
    exLines = arrayfun(@(x) sprintf('  %s (%s) %s: %s', x.id, x.class_name, ...
        x.identifier, x.message), report.examples, 'UniformOutput', false);
    error('did2:unittest:finalDocumentsInvalid', ['%s: %d of %d validated ' ...
        'final document(s) FAILED validateDocument (%d given; %d v1-stamped ' ...
        'skipped; %d unreadable, counted as failed) [corpus runs fail on an ' ...
        'invalid document]:\n%s\nthe first %d failing document(s):\n%s'], ...
        corpusName, report.failed, report.validated + report.unreadable, ...
        report.documents_given, report.v1_stamped_skipped, report.unreadable, ...
        strjoin(lines, newline), numel(report.examples), strjoin(exLines, newline));
end
end

function report = addFailure(report, groupIndex, cls, id, ident, msg, nExamples)
report.failed = report.failed + 1;
% the field is the first quoted path in the message, indices normalised;
% the message is grouped with its quoted parts and numbers normalised
p = regexp(msg, '"([^"]*)"', 'tokens', 'once');
if isempty(p)
    field = '-';
else
    field = regexprep(p{1}, '\(\d+\)', '(k)');
end
norm = regexprep(msg, '"[^"]*"', '"<p>"');
norm = regexprep(norm, '\d+', 'N');
norm = regexprep(norm, '\s+', ' ');
if numel(norm) > 300
    norm = [norm(1:300) '...'];
end
if isempty(ident)
    ident = '(no identifier)';
end
key = strjoin({cls, field, ident, norm}, '|');
if isKey(groupIndex, key)
    k = groupIndex(key);
    report.failure_groups(k).count = report.failure_groups(k).count + 1;
else
    k = numel(report.failure_groups) + 1;
    report.failure_groups(k) = struct('class_name', cls, 'field', field, ...
        'identifier', ident, 'message', norm, 'count', 1);
    groupIndex(key) = k; %#ok<NASGU> (a handle: the map is updated in place)
end
if numel(report.examples) < nExamples
    report.examples(end + 1) = struct('id', id, 'class_name', cls, ...
        'identifier', ident, 'message', regexprep(msg, '\s+', ' '));
end
end

function cn = className(s)
cn = '?';
try
    cn = char(s.document_class.class_name);
catch
end
end

function id = docId(s)
id = '?';
try
    id = char(did2.document.idOf(s));
catch
    try
        id = char(s.base.id);
    catch
    end
end
end
