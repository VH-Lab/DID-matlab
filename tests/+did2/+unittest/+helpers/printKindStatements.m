function printKindStatements(corpusName, rep)
%PRINTKINDSTATEMENTS Print a corpus run's kind-statement census, denominator first.
%
%   did2.unittest.helpers.printKindStatements(CORPUSNAME, REP) prints
%   did2.validate.kindStatements's REP for a corpus run: one totals line
%   (documents, entities and assertions inspected, the kind rows read and
%   their spelling, the entities of a kind-defined type, how many have no
%   kind statement), then one row per kind row, then each entity with no
%   kind statement by id (the first 20 per type; REP, in the corpus report
%   JSON, has every one). When no kind row could be read it prints NOT
%   MEASURED, never 0. It is a warning ([kind-defining statements], Jess
%   Haley, 2026-12-27; VH-Lab/DID-matlab#747): it fails nothing.
%
%   See also did2.validate.kindStatements.

if rep.registry_unavailable
    fprintf(['\n--- KIND STATEMENTS (%s, REPORT-ONLY): NOT MEASURED -- no kind row read ' ...
        '(%d document(s) inspected, %d registry row(s) read, %d skipped, %d unresolved) ---\n'], ...
        corpusName, rep.docs_inspected, rep.registry_rows, numel(rep.skipped), numel(rep.unresolved));
    return;
end
fprintf(['\n--- KIND STATEMENTS (%s, REPORT-ONLY): %d document(s) inspected (%d unreadable), ' ...
    '%d entity(ies), %d assertion(s); %d kind row(s) (%s); %d entity(ies) of a kind-defined ' ...
    'type, %d with no kind statement ---\n'], corpusName, rep.docs_inspected, rep.docs_unreadable, ...
    rep.entities_inspected, rep.assertions_inspected, rep.kind_rows, rep.flag, rep.kind_defined, ...
    rep.missing_total);
for i = 1:numel(rep.by_type)
    r = rep.by_type(i);
    fprintf('    %-10s %-16s inspected %6d  missing %6d\n', r.entity_type, r.variable.name, ...
        r.inspected, r.missing);
end
if ~isempty(rep.skipped)
    fprintf('    flagged rows not read (no kind_of, no default): %s\n', strjoin(rep.skipped, ', '));
end
if ~isempty(rep.unresolved)
    fprintf('    kind rows whose type is no entity_type_bindings handle: %s\n', strjoin(rep.unresolved, ', '));
end
for i = 1:numel(rep.by_type)
    r = rep.by_type(i);
    shown = min(r.missing, 20);
    for k = 1:shown
        fprintf('    WARNING no %s: %s %s\n', r.variable.name, r.entity_type, r.missing_ids{k});
    end
    if r.missing > shown
        fprintf('    ... and %d more %s(s) with no %s (in the corpus report)\n', ...
            r.missing - shown, r.entity_type, r.variable.name);
    end
end
end
