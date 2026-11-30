function rep = printVariableTerms(corpusName, finalDocs, ix)
%PRINTVARIABLETERMS Print the variable-term census of a corpus run's final documents.
%
%   REP = did2.unittest.helpers.printVariableTerms(CORPUSNAME, FINALDOCS)
%   REP = did2.unittest.helpers.printVariableTerms(CORPUSNAME, FINALDOCS, IX)
%   (IX a did2.schema.termIndex; [] or omitted = the shared schema cache's)
%   prints one totals line, then one row per bound `variable` slot, then the
%   distinct offenders, if any:
%
%     --- VARIABLE TERMS IN FINAL DOCUMENTS (<corpus>): <docs> document(s),
%         <n> variable(s); empty node <a>; unregistered <b> ---
%       per slot: <s> slot(s); denominators first (documents carrying the
%       slot's class block, documents with an entry, entries read)
%       slot   block docs   docs   entries   empty node   unregistered
%       ...
%
%   The totals line keeps its format (it predates the per-slot rows) and now
%   counts every bound slot: statement.variable, statement / directed_relation
%   / data_body conditions[].variable, data_body.compression.parameters[].variable,
%   data.covariates[].variable and every method.parameters[].variable
%   ([every variable slot measured before required], Jess Haley, 2026-11-30;
%   did2.unittest.helpers.variableTermsInFinal has the paths and the rules:
%   `unregistered` is a non-empty node the term registry does not hold, and is
%   disjoint from `empty node`). It is the measurement did-schema #89 /
%   [variable terms registered before required] waits on: a corpus's variable
%   bindings switch to required once it reads 0 unregistered.
%
%   AN INSTRUMENT, NOT A GATE: it never throws and asserts nothing. When it
%   read nothing -- no document walked, no variable read, no term registry in
%   the schema, or the walk threw -- it prints NOT MEASURED and the reason,
%   never 0. REP is the variableTermsInFinal report, or [] when the walk threw.

arguments
    corpusName (1,:) char
    finalDocs
    ix = []   % a did2.schema.termIndex, or [] for the shared cache's (tests pass one)
end

rep = [];
try
    rep = did2.unittest.helpers.variableTermsInFinal(finalDocs, ix);
catch err
    fprintf('\n--- VARIABLE TERMS IN FINAL DOCUMENTS (%s): NOT MEASURED (%s) ---\n', ...
        corpusName, err.message);
    return;
end
try
    if rep.docs_walked == 0
        fprintf(['\n--- VARIABLE TERMS IN FINAL DOCUMENTS (%s): NOT MEASURED ' ...
            '(0 final documents walked, %d unreadable) ---\n'], corpusName, rep.docs_unread);
        return;
    end
    if rep.variables_read == 0
        fprintf(['\n--- VARIABLE TERMS IN FINAL DOCUMENTS (%s): NOT MEASURED ' ...
            '(%d document(s) walked, 0 variables read) ---\n'], corpusName, rep.docs_walked);
        printSlots(rep);
        return;
    end
    if rep.registry_present
        unreg = sprintf('%d', rep.unregistered);
    else
        unreg = 'NOT MEASURED (the schema in use has no term registry)';
    end
    fprintf(['\n--- VARIABLE TERMS IN FINAL DOCUMENTS (%s): %d document(s), %d variable(s); ' ...
        'empty node %d; unregistered %s ---\n'], corpusName, rep.docs_walked, ...
        rep.variables_read, rep.empty_node, unreg);
    if rep.docs_unread > 0
        fprintf('  (%d further document(s) could not be read and are not in the count)\n', ...
            rep.docs_unread);
    end
    printSlots(rep);
    if isempty(rep.offenders); return; end
    [~, order] = sort([rep.offenders.count], 'descend');
    fprintf('  %7s  %-12s  %-40s %s\n', 'count', 'kind', 'name', 'node');
    for k = order
        o = rep.offenders(k);
        fprintf('  %7d  %-12s  %-40s %s\n', o.count, o.kind, ['"' o.name '"'], o.node);
    end
catch err
    fprintf('\n--- VARIABLE TERMS IN FINAL DOCUMENTS (%s): NOT MEASURED (printing failed: %s) ---\n', ...
        corpusName, err.message);
end
end

function printSlots(rep)
% One row per slot, denominators first. A slot with 0 entries is NOT
% MEASURED, never "0 unregistered".
if ~isfield(rep, 'slots') || isempty(rep.slots)
    fprintf('  per slot: NOT MEASURED (the report carries no slot rows)\n');
    return;
end
fprintf(['  per slot: %d slot(s); denominators first (block docs = documents ' ...
    'carrying the slot''s class block; docs = documents with an entry at the slot)\n'], ...
    numel(rep.slots));
fprintf('  %-60s %10s %8s %8s %10s  %s\n', 'slot', 'block docs', 'docs', ...
    'entries', 'empty node', 'unregistered');
for k = 1:numel(rep.slots)
    r = rep.slots(k);
    if r.entries == 0
        en = '-';
        un = 'NOT MEASURED (0 entries read)';
    else
        en = sprintf('%d', r.empty_node);
        if rep.registry_present
            un = sprintf('%d', r.unregistered);
        else
            un = 'NOT MEASURED (no term registry)';
        end
    end
    fprintf('  %-60s %10d %8d %8d %10s  %s\n', r.slot, r.block_docs, r.docs, ...
        r.entries, en, un);
end
end
