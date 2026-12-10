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
%   writer asked the schema which leaf it declared while both shapes were
%   live. Every did-schema branch DID-matlab reads now declares `datetime`
%   (did-schema #449), so the `date` fallback is removed, as the old-shape
%   time writers were (c547ee85): NAME is always 'datetime'. CACHE is
%   accepted and unused, so callers are unchanged.
%
%   See also did2.convert.dateValue, did2.convert.dateText.
if nargin < 1
    cache = []; %#ok<NASGU>
end
name = 'datetime';
end
