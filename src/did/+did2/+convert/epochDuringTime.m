function t = epochDuringTime(epochId, sessionId, options)
%EPOCHDURINGTIME An epoch's time with no reading: "during the epoch".
%
%   T = did2.convert.epochDuringTime(EPOCHID, SESSIONID) is the time model's
%   "during the epoch" (did-schema #306): a `time_reference` framed by the
%   epoch entity EPOCHID, with no reading ([frame lives on the time]). It is
%   SHARED, as did2.convert.sessionTime is: its id is a pure function of the
%   epoch (did2.convert.contentId('epoch during', ...)) and its creation time
%   the run's, so every writer of "during this epoch" (resolveEpochProbemap's
%   epoch anchors, spikewaves, stimulus_response_scalar) writes one document,
%   which the batch keeps once (did2.convert.keepTimesOnce). With 'FoldedId',
%   the id today's writer would have given its own anchor is listed in the
%   migration report ([migration reports folded ids]).
%
%   Today's "during the epoch on dev_local_time" (spikewaves,
%   stimulus_response_scalar) names a clock with no reading on it; this time
%   names none, and the round trip restores the writer's constant
%   dev_local_time (Proposed, not decided).
%
%   See also did2.convert.sessionTime, did2.convert.epochTime.
arguments
    epochId (1,:) char
    sessionId (1,:) char
    options.FoldedId (1,:) char = ''
    options.SchemaCache = []
end
id = did2.convert.contentId('epoch during', struct('base', struct('id', epochId)));
% "a frame alone is not a time": v1's intervalDuring is "within" the epoch
t = did2.build.timeReference('Frame', epochId, 'Id', id, 'SessionId', sessionId, ...
    'CreationTimestamp', did2.convert.migrationTime(), 'Validate', false, ...
    'OriginRelation', did2.convert.originRelation('within', options.SchemaCache), ...
    'SchemaCache', options.SchemaCache);
if ~isempty(options.FoldedId) && ~strcmp(options.FoldedId, id)
    did2.convert.migrationReport('folded', options.FoldedId, 'relative_time_reference', id, ...
        'a "during the epoch" anchor: the epoch''s one time with no reading replaces it');
end
end
