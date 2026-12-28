function names = timeSlots(kind, options)
%TIMESLOTS The slots the loaded schema declares on a time's start or end cell.
%
%   NAMES = did2.build.timeSlots(KIND) lists, as a cellstr, the slots a
%   `time_reference`'s `value.start` cell of reading KIND ('seconds' or
%   'datetime') may hold in the loaded schema. {} when the schema declares
%   no such cell (did-schema `main` today: no time model).
%
%   Decided by Jess Haley, 2026-12-03 [a time's start and end are time or
%   datetime cells]: each end is a `time` cell (seconds, source_unit,
%   source_numeric, approximate, tolerance) or a `datetime` cell (datetime,
%   zone, source_value, approximate, tolerance). A schema declares that as
%   a choice of the two leaves (`"type": ["time", "datetime"]`, read by the
%   schema cache as `leaf_choice`, DID-matlab #591): NAMES is then the one
%   leaf's slots whose tag KIND is. A schema whose ends are a plain
%   structure (the {seconds, datetime, zone} of the time model's first
%   declaration, and an interaction's inline time on did-schema #449 at
%   0e44ba95) gives that structure's slots, whatever KIND.
%
%   Options:
%     'For'          'time_reference' (default), 'interaction' or
%                    'directed_relation' (its inline `time_reference`:
%                    did-schema#677, [a relation carries its own time])
%     'End'          'start' (default) or 'end'
%     'SchemaCache'  a did2.schema.cache (default: the shared one)
%
%   did2.build.timeValue (and so did2.build.timeReference) writes a per-end
%   slot only when this lists it, and refuses one it does not.
%
%   Example:
%     if any(strcmp(did2.build.timeSlots('datetime'), 'tolerance'))
%         t = did2.build.timeReference('StartDatetime', iso, ...
%             'StartTolerance', [60 60], 'SessionId', sid);
%     end
%
%   See also did2.build.timeValue, did2.build.timeReference.

arguments
    kind (1,:) char {mustBeMember(kind, {'seconds', 'datetime'})}
    options.For (1,:) char {mustBeMember(options.For, {'time_reference', 'interaction', 'directed_relation'})} = 'time_reference'
    options.End (1,:) char {mustBeMember(options.End, {'start', 'end'})} = 'start'
    options.SchemaCache = []
end

cache = options.SchemaCache;
if isempty(cache)
    cache = did2.schema.cache.shared();
end
names = {};
if ~cache.hasClass(options.For)
    return;
end
if any(strcmp(options.For, {'interaction', 'directed_relation'}))
    % a document carrying the time inline: its own `time_reference` block
    path = ['time_reference.value.' options.End];
else
    path = ['value.' options.End];
end
try
    def = fieldDef(cache, options.For, path);
catch err
    if any(strcmp(err.identifier, {'did2:build:unknownField', 'did2:build:ambiguousField'}))
        return;   % no such cell declared: nothing may be written on it
    end
    rethrow(err);
end
if isfield(def, 'leaf_choice') && ~isempty(def.leaf_choice)
    choice = def.leaf_choice;
    pick = arrayfun(@(c) strcmp(char(c.tag), kind), choice);
    if any(pick)
        names = reshape(cellstr(choice(find(pick, 1)).fields), 1, []);
    end
    return;
end
subs = {};
if isfield(def, 'fields')
    subs = asDefs(def.fields);
end
names = cellfun(@(d) char(d.name), subs, 'UniformOutput', false);
names = reshape(names, 1, []);
end
