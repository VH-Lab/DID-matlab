function out = migrationCache(action, cache)
%MIGRATIONCACHE The schema cache the migration in progress was given.
%
%   C = did2.schema.migrationCache() is the cache registered by the
%   migration in progress (its `SchemaCache` option), or [] when none is
%   registered. did2.schema.renamedField asks it when no cache is passed,
%   so a migrator, which is called without a cache, writes the names of
%   the schema the migration validates against, not those of
%   did2.schema.cache.shared().
%
%   RESTORE = did2.schema.migrationCache('use', CACHE) registers CACHE for
%   as long as RESTORE (an onCleanup) lives, then puts back the cache
%   registered before (so a batch pass called inside v1_to_v2 nests). An
%   empty or missing CACHE registers nothing: the one registered around it
%   stays.
%   did2.convert.v1_to_v2, did2.convert.foldGenericFiles and
%   did2.convert.resolveEpochProbemap register their `SchemaCache`.
%
%   See also did2.schema.renamedField.
persistent current
if nargin < 1
    out = current;
    return;
end
switch action
    case 'use'
        if nargin < 2
            cache = [];
        end
        prev = current;
        if ~isempty(cache)
            current = cache;
        end
        out = onCleanup(@() did2.schema.migrationCache('-restore', prev));
    case '-restore'
        current = cache;
        out = [];
    otherwise
        error('did2:schema:migrationCache:badAction', 'unknown action "%s"', action);
end
end
