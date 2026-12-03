function t = sessionTime(sessionId, options)
%SESSIONTIME The one time of a session: framed by it, with no reading.
%
%   T = did2.convert.sessionTime(SESSIONID) is the time model's "during the
%   session" (did-schema #306): a `time_reference` whose `frame_id` is the
%   session (or dataset) entity SESSIONID and which holds no reading
%   ([no epoch is during the session], [frame lives on the time]). It is
%   SHARED: every statement that today gets a per-statement session anchor
%   (jSessionAnchor, did2.convert.mintSessionDuring, foldGenericFiles,
%   resolveDeferredBaths) names this one time, whose id is a pure function of
%   the session (did2.convert.contentId('session time', ...)), and whose
%   creation time is the run's (did2.convert.migrationTime), so every writer
%   writes the same document and the batch holds it once
%   (did2.convert.v1_to_v2 keeps the first copy of a time it is given twice).
%
%   [migration reports folded ids] (Jess Haley, 2026-12-02): with 'FoldedId'
%   (the id today's writer would have given the per-statement anchor), that
%   id is listed in the run's migration report with this time's id as its
%   replacement (did2.convert.migrationReport 'folded').
%
%   Only on a schema that declares the time model (did2.convert.timeModel).
%
%   See also did2.convert.epochTime, did2.build.timeReference.
arguments
    sessionId (1,:) char
    options.FoldedId (1,:) char = ''
    options.SessionId (1,:) char = ''
    options.Clock (1,:) char = ''
    options.SchemaCache = []
end
% 'SessionId': the session the document is stored with, when it is not the
% frame's own id (did2.convert.mintSessionDuring names the session document)
sid = options.SessionId;
if isempty(sid); sid = sessionId; end
% [shared times have content-derived ids] (Jess Haley, 2026-12-02): the id is
% derived from what the time is, the session and the clock ('Clock', none
% for "during the session"), so a re-run gives the same id
role = 'session time';
if ~isempty(options.Clock); role = [role ' on ' options.Clock]; end
id = did2.convert.contentId(role, struct('base', struct('id', sessionId)));
% "a frame alone is not a time": v1's intervalDuring is "within" the session
% (did2.convert.originRelation; [] while the schema declares no such field)
t = did2.build.timeReference('Frame', sessionId, 'Id', id, 'SessionId', sid, ...
    'CreationTimestamp', did2.convert.migrationTime(), 'Validate', false, ...
    'OriginRelation', did2.convert.originRelation('within', options.SchemaCache), ...
    'SchemaCache', options.SchemaCache);
if ~isempty(options.FoldedId)
    did2.convert.migrationReport('folded', options.FoldedId, 'relative_time_reference', id, ...
        'a per-statement session anchor: the session''s one time replaces it');
end
end
