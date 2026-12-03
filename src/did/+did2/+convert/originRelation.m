function t = originRelation(name, cache)
%ORIGINRELATION The term a time's `origin_relation` holds, when the schema has it.
%
%   T = did2.convert.originRelation() is the term migration writes on every
%   time it makes from v1, "within" (the time lies within its origin or
%   frame, ends inclusive, its numbers counting from the origin's start):
%   RO:0002092 "happens during". [] when the loaded `time_reference`
%   declares no `origin_relation` field (did-schema `main` today, and #449
%   until it declares it).
%   T = did2.convert.originRelation(NAME) names another: 'after'
%   (BFO:0000062 "preceded by": counting from the origin's end) or 'before'
%   (BFO:0000063 "precedes": counting back from its start).
%
%   Relayed decisions of Jess Haley, 2026-12-02 (not yet recorded in
%   did-schema): every time measured from an origin or frame carries a
%   required `origin_relation` term; migration writes "within" for every v1
%   reading and for v1's `time:intervalDuring`; "after" and "before" are for
%   a time that counts from an origin's end, or back from its start; a
%   frame alone is not a time.
%
%   The terms are decided (relayed, Jess Haley, 2026-12-02): RO:0002092,
%   BFO:0000062, BFO:0000063; there is no EMPTY "within".
%
%   See also did2.convert.epochTime, did2.convert.sessionTime,
%            did2.build.timeReference.
if nargin < 1 || isempty(name); name = 'within'; end
if nargin < 2 || isempty(cache); cache = did2.schema.cache.shared(); end
t = [];
if ~cache.hasTimeModel()
    return;
end
declared = false;
own = cache.ownFields('time_reference');
for k = 1:numel(own)
    if isstruct(own{k}) && isfield(own{k}, 'name') && strcmp(char(own{k}.name), 'origin_relation')
        declared = true;
        break;
    end
end
if ~declared
    return;
end
switch char(name)
    case 'within'
        t = struct('node', 'RO:0002092', 'name', 'happens during');
    case 'after'
        t = struct('node', 'BFO:0000062', 'name', 'preceded by');
    case 'before'
        t = struct('node', 'BFO:0000063', 'name', 'precedes');
    otherwise
        error('did2:convert:badOriginRelation', ...
            'origin_relation is within, after or before; got "%s".', char(name));
end
end
