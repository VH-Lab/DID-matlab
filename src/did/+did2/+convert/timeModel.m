function tf = timeModel(cache)
%TIMEMODEL Does the schema the migration writes against declare the time model?
%
%   TF = did2.convert.timeModel() asks the shared schema cache, and
%   TF = did2.convert.timeModel(CACHE) a given one, whether it declares the
%   time model's one time class (did2.schema.cache/hasTimeModel; did-schema
%   #306). Every writer of a time asks here: on such a schema it writes the
%   new `time_reference` shape directly (relayed decision of Jess Haley,
%   2026-12-02, [each time writer writes the new shape]); on did-schema
%   `main` today it is false and every writer writes today's shape.
%
%   See also did2.convert.epochTime, did2.convert.sessionTime,
%            did2.build.timeReference.
if nargin < 1 || isempty(cache)
    cache = did2.schema.cache.shared();
end
tf = cache.hasTimeModel();
end
