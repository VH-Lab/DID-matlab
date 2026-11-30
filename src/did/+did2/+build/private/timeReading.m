function t = timeReading(doc)
%TIMEREADING The time a document carries, as the time-model rules read it.
%
%   T = timeReading(DOC) describes DOC's time (did-schema #306; Decided by
%   Jess Haley, 2026-11-30 [frame lives on the time], [shared time for a
%   moment in its own right], [time readings have no clock term], [time
%   combinations refused by rule]). A time is
%     SHARED  the document's own: a block holding `reading` (a
%             `time_reference` document), or
%     INLINE  a block's `time_reference` struct (an interaction's own moment).
%   T is a struct:
%     shared      a block of DOC holds `reading`
%     inline      a block of DOC holds a filled `time_reference` struct
%     reading     the reading struct ({start, end}), [] when none
%     hasReading  `reading.start` or `reading.end` is filled
%     cells       {'start', cell; 'end', cell} for each filled end
%     kinds       per row of CELLS: 'absolute' (the cell carries `instant`),
%                 'relative' (`seconds`) or '' (neither)
%   The field names follow #306's proposal; did-schema fixes them when it adds
%   the class, and this file is where they are read.

if isa(doc, 'did2.document')
    doc = doc.documentProperties;
end
t = struct('shared', false, 'inline', false, 'reading', [], ...
    'hasReading', false, 'cells', {cell(0, 2)}, 'kinds', {{}});
if ~isstruct(doc) || ~isscalar(doc)
    return;
end
blocks = setdiff(fieldnames(doc), {'document_class', 'depends_on', 'files', 'file'}, 'stable');
inlineTime = [];
for b = 1:numel(blocks)
    block = doc.(blocks{b});
    if ~isstruct(block) || ~isscalar(block)
        continue;
    end
    if isfield(block, 'reading') && isempty(t.reading)
        t.shared = true;
        t.reading = block.reading;
    end
    if isfield(block, 'time_reference') && isstruct(block.time_reference) ...
            && isscalar(block.time_reference) && ~blank(block.time_reference) ...
            && isempty(inlineTime)
        t.inline = true;
        inlineTime = block.time_reference;
    end
end
if isempty(t.reading) && ~isempty(inlineTime) && isfield(inlineTime, 'reading')
    t.reading = inlineTime.reading;
end
r = t.reading;
if ~isstruct(r) || ~isscalar(r)
    t.reading = [];
    return;
end
for e = {'start', 'end'}
    if isfield(r, e{1}) && ~blank(r.(e{1}))
        t.cells(end+1, :) = {e{1}, r.(e{1})};
        t.kinds{end+1} = kindOf(r.(e{1}));
    end
end
t.hasReading = ~isempty(t.kinds);
end

function k = kindOf(c)
k = '';
if ~isstruct(c) || ~isscalar(c)
    return;
end
if isfield(c, 'instant') && ~blank(c.instant)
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
