function tf = statementHasName(cache)
%STATEMENTHASNAME True when the schema in use declares a statement's `name`.
%
%   TF = statementHasName(CACHE) answers for a did2.schema.cache (or [] for
%   the shared one). did-schema [statements have a display name] (Jess Haley,
%   2026-12-16, did_v2_go_forward_class_audit.md; did-schema#597): every
%   statement gets an optional `name`, a display name for people with the
%   same meaning as `entity.name` (need not be unique, not an identifier).
%   The builders ask rather than assume, as vetaNames and methodShape do, so
%   one caller builds valid documents on a schema from before the field and
%   on one after it, until every repository has moved.

arguments
    cache % a did2.schema.cache, or [] for the shared one
end

cache = schemaCache(cache);
tf = false;
if ~cache.hasClass('statement')
    return;
end
own = cache.ownFields('statement');
names = cellfun(@(d) char(d.name), asDefs(own), 'UniformOutput', false);
tf = any(strcmp(names, 'name'));
end
