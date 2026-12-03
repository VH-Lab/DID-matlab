function name = dateLeaf(cache)
%DATELEAF The date value leaf the loaded schema declares: 'datetime' or 'date'.
%
%   NAME = did2.convert.dateLeaf() asks the shared schema cache;
%   did2.convert.dateLeaf(CACHE) asks CACHE.
%
%   [the date leaf becomes datetime] (Decided by Jess Haley, 2026-12-03,
%   did-schema did_v2_go_forward_class_audit.md; tracked in did-schema #306):
%   the `date` value leaf is renamed `datetime`, its `instant` becomes
%   `datetime` (written at the precision the source had, never forced to
%   UTC), it gains an optional `zone`, and its `precision` field is dropped
%   (the text carries it). Writers change first (did-schema CLAUDE.md,
%   "Changes the siblings must follow land in the siblings first"), so a
%   writer asks the schema which leaf it declares, as did2.convert.timeModel
%   does for the time model: 'datetime' when the schema has that class,
%   else 'date' (today's did-schema `main`).
%
%   See also did2.convert.dateValue, did2.convert.dateText.
if nargin < 1 || isempty(cache)
    cache = did2.schema.cache.shared();
end
name = 'date';
if cache.hasClass('datetime')
    name = 'datetime';
end
end
