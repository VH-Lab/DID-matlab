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
% [every epoch clock time names its system's device] (T7, Jess Haley,
% 2026-12-03): a second copy is dropped only when it states the same time; a
% copy under the same id that states a different reading is never dropped
% (it stays in the batch, where the duplicate id is reported, not hidden)
seen = containers.Map('KeyType', 'char', 'ValueType', 'any');
keep = true(1, numel(docs));
for k = 1:numel(docs)
    d = docs{k};
    try
        if isa(d, 'did2.document')
            if ~strcmp(d.className(), 'time_reference'); continue; end
            id = did2.document.idOf(d);
        else
            if ~strcmp(char(d.document_class.class_name), 'time_reference'); continue; end
            id = char(did2.document.idOf(d));
        end
    catch
        continue;
    end
    if isa(d, 'did2.document'); body = d.toStruct(); else; body = d; end
    what = timeContent(body);
    if isKey(seen, id) && isequaln(seen(id), what)
        keep(k) = false;
    elseif ~isKey(seen, id)
        seen(id) = what;
    end
end
if ~all(keep)
    docs = docs(keep);
end
end

function c = timeContent(b)
% what a time states: its time_reference block and its edges other than the
% session's (the creation time may differ between the writers of one time)
c = struct('time', [], 'edges', {{}});
% in-memory working shape (did-schema [no nested v2 governs stored documents], Jess Haley, 2026-12-15; flat rewrite: did-schema#569): reads the nested bodies pipeline steps still hand it; removing it failed CI run 49086113894
if isfield(b, 'time_reference')
    if isfield(b, 'base') || ~isfield(b, 'id'); did2.convert.probe569('keepTimesOnce', b); end
    c.time = b.time_reference;
elseif ~isfield(b, 'base') && isfield(b, 'id')
    % a FLAT time (did-schema #414): its time_reference fields are its top
    % level, beside the envelope, which is set aside as `base` is above
    c.time = rmfield(b, intersect(fieldnames(b), ...
        {'id', 'creation_timestamp', 'document_creation_timestamp', 'document_class', ...
        'depends_on', 'files', 'file'}));
end
if isfield(b, 'depends_on') && ~isempty(b.depends_on)
    deps = b.depends_on;
    if iscell(deps); deps = [deps{:}]; end
    e = {};
    for k = 1:numel(deps)
        if strcmp(deps(k).name, 'session_id'); continue; end
        val = '';
        if isfield(deps, 'value') && ~isempty(deps(k).value); val = char(deps(k).value); end
        if isfield(deps, 'document_id') && ~isempty(deps(k).document_id); val = char(deps(k).document_id); end
        e{end+1} = [char(deps(k).name) '=' val]; %#ok<AGROW>
    end
    c.edges = sort(e);
end
end
