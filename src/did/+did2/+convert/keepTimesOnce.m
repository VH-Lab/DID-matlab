function docs = keepTimesOnce(docs)
%KEEPTIMESONCE Keep one copy of each time the time model shares.
%
%   DOCS = did2.convert.keepTimesOnce(DOCS) drops from the cell DOCS (did2
%   documents or document structs) every `time_reference` whose id an
%   earlier one already has. On the time model's schema (did-schema #306) a
%   session's one time and an epoch's time on one clock have ids that are
%   pure functions of what they are the time of (did2.convert.sessionTime,
%   did2.convert.epochTime), so several writers, and several batch passes,
%   write the same document; the batch holds it once. Nothing else is
%   touched, and a batch with no `time_reference` (did-schema `main` today)
%   comes back as it was.
if ~iscell(docs) || isempty(docs)
    return;
end
seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
keep = true(1, numel(docs));
for k = 1:numel(docs)
    d = docs{k};
    try
        if isa(d, 'did2.document')
            if ~strcmp(d.className(), 'time_reference'); continue; end
            id = char(d.get('base.id'));
        else
            if ~strcmp(char(d.document_class.class_name), 'time_reference'); continue; end
            id = char(d.base.id);
        end
    catch
        continue;
    end
    if isKey(seen, id)
        keep(k) = false;
    else
        seen(id) = true;
    end
end
if ~all(keep)
    docs = docs(keep);
end
end
