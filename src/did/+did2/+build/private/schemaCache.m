function cache = schemaCache(cache)
%SCHEMACACHE The schema cache a builder should use.
%
%   An explicitly supplied did2.schema.cache wins; otherwise the cache the
%   migration in progress registered (did2.schema.migrationCache), so the
%   builder and the migrators (did2.schema.renamedField) use one schema;
%   otherwise the shared singleton (DID_SCHEMA_PATH).

if isempty(cache)
    cache = did2.schema.migrationCache();
end
if isempty(cache)
    cache = did2.schema.cache.shared();
elseif ~isa(cache, 'did2.schema.cache')
    error('did2:build:badSchemaCache', ...
        'SchemaCache must be a did2.schema.cache, got %s.', class(cache));
end
end
