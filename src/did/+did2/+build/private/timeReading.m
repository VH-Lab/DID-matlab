function t = timeReading(doc)
%TIMEREADING The time a document carries, as the time-model rules read it.
%
%   T = timeReading(DOC) describes DOC's time (did-schema #306; Decided by
%   Jess Haley, 2026-11-30 [frame lives on the time], [shared time for a
%   moment in its own right], [time readings have no clock term], [time
%   combinations refused by rule]; 2026-12-01 [time fields are value start
%   and end], [a date reading is an ISO date-time, zone only when known]).
%   A time is
%     SHARED  the document's own: a block holding `value` with a `start` or
%             an `end` (a `time_reference` document; the `time_reference`
%             block is read first), or
%     INLINE  a block's `time_reference` struct (an interaction's own
%             moment), whose own `value` holds `start` / `end`.
%   Its reading is `value.start` / `value.end`, each a cell holding
%   `seconds` (a relative reading) or `datetime` (a date reading: ISO 8601,
%   with an optional named `zone`).
%   T is a struct:
%     shared      a block of DOC holds `value` with `start` or `end`
%     inline      a block of DOC holds a filled `time_reference` struct
%     value       the time's value struct ({start, end}), [] when none
%     hasReading  `value.start` or `value.end` is filled
%     cells       {'start', cell; 'end', cell} for each filled end
%     kinds       per row of CELLS: 'absolute' (the cell carries `datetime`),
%                 'relative' (`seconds`) or '' (neither)
%   Today's relative_time_reference also keeps its offsets in
%   `value.start` / `value.end` (`seconds`), so it reads here as a shared
%   time with a relative reading; no class of today's shape declares a
%   time-model rule, so nothing it builds is checked differently. This file
%   is where the time model's field names are read.

if isa(doc, 'did2.document')
    doc = doc.documentProperties;
end
t = struct('shared', false, 'inline', false, 'value', [], ...
    'hasReading', false, 'cells', {cell(0, 2)}, 'kinds', {{}});
if ~isstruct(doc) || ~isscalar(doc)
    return;
end
% in-memory working shape (did-schema [no nested v2 governs stored documents], Jess Haley, 2026-12-15; flat rewrite: did-schema#569): the builder's rules read its in-memory blocks (did2.build ruleView) beside the flat document; no stored nested v2 document is read
if isFlatDoc(doc)
    % a flat document (did-schema #414): its fields are its top level, so
    % the document is the one block read below
    views = {doc};
else
    blocks = setdiff(fieldnames(doc), {'document_class', 'depends_on', 'files', 'file'}, 'stable');
    blocks = reshape(blocks, 1, []);
    % the time_reference block first: on the new class it holds the reading
    if any(strcmp(blocks, 'time_reference'))
        blocks = [{'time_reference'}, setdiff(blocks, {'time_reference'}, 'stable')];
    end
    views = cellfun(@(b) doc.(b), blocks, 'UniformOutput', false);
end
inlineTime = [];
for b = 1:numel(views)
    block = views{b};
    if ~isstruct(block) || ~isscalar(block)
        continue;
    end
    if isempty(t.value) && holdsTime(block)
        t.shared = true;
        t.value = block.value;
    end
    if isfield(block, 'time_reference') && isstruct(block.time_reference) ...
            && isscalar(block.time_reference) && ~blank(block.time_reference) ...
            && isempty(inlineTime)
        t.inline = true;
        inlineTime = block.time_reference;
    end
end
if isempty(t.value) && ~isempty(inlineTime) && holdsTime(inlineTime)
    t.value = inlineTime.value;
end
v = t.value;
if ~isstruct(v) || ~isscalar(v)
    t.value = [];
    return;
end
for e = {'start', 'end'}
    if isfield(v, e{1}) && ~blank(v.(e{1}))
        t.cells(end+1, :) = {e{1}, v.(e{1})};
        t.kinds{end+1} = kindOf(v.(e{1}));
    end
end
t.hasReading = ~isempty(t.kinds);
end

function tf = holdsTime(s)
% a struct whose `value` names a `start` or an `end`: only the time classes
% declare those (did-schema schemas/did_v2, 2026-12-01)
tf = isfield(s, 'value') && isstruct(s.value) && isscalar(s.value) ...
    && (isfield(s.value, 'start') || isfield(s.value, 'end'));
end

function k = kindOf(c)
k = '';
if ~isstruct(c) || ~isscalar(c)
    return;
end
if isfield(c, 'datetime') && ~blank(c.datetime)
    k = 'absolute';
elseif isfield(c, 'seconds') && ~blank(c.seconds)
    k = 'relative';
end
end

function tf = blank(v)
% nothing filled at any depth; false and 0 are values
if iscell(v)
    tf = all(cellfun(@blank, v));
elseif isstruct(v)
    tf = true;
    names = fieldnames(v);
    for e = 1:numel(v)
        for n = 1:numel(names)
            if ~blank(v(e).(names{n}))
                tf = false;
                return;
            end
        end
    end
elseif isstring(v)
    tf = isempty(v) || all(strlength(v) == 0);
else
    tf = isempty(v);
end
end
