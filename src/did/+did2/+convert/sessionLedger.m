function out = sessionLedger(action, id, sessionId)
%SESSIONLEDGER The session of each v2 document a migration emitted with none stored.
%
%   On a schema where a document's session is STATED, not stored
%   (did2.schema.cache/sessionIsStated: a flat schema whose root declares no
%   `session_id`; did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Decided by Jess Haley, 2026-11-30 [session membership is stated, not
%   stored]), a v2 body carries no session id. The batch passes still group
%   their work by the v1 session each document came from (epochMint,
%   epochIndex, resolveEpochProbemap, resolveValidIntervals,
%   resolveClockAlignment, foldGenericFiles, mintSessionDuring, ...). This
%   ledger keeps that session for the length of the process, OUTSIDE the
%   documents: nothing in it is written to a document or a database.
%
%   did2.convert.sessionLedger('record', ID, SESSIONID) notes that the v2
%   document ID belongs to SESSIONID. Nothing is noted when either is empty.
%   Two writers record it: did2.convert.v1_to_v2, for each body whose session
%   id it drops on the way out (the v1 source's base.session_id, or a session
%   edge a pass wrote), and did2.build.document, for each document it is given
%   a 'SessionId' for and writes none, while a migration is in progress
%   (did2.convert.migrationReport('inProgress')). Both record ONLY on a stated
%   schema, so on every other schema (did-schema `main`) the ledger stays
%   empty.
%
%   SID = did2.convert.sessionLedger('lookup', ID) returns the session noted
%   for ID, or '' when none is. ID may also be a body struct or a
%   did2.document (its id is read with did2.document.idOf).
%
%   did2.convert.sessionLedger('clear') empties it; N =
%   did2.convert.sessionLedger('count') is the number of ids it holds.
%
%   CLEANUP = did2.convert.sessionLedger('pass') opens a batch pass: until
%   CLEANUP is deleted, TF = did2.convert.sessionLedger('inPass') is true.
%   Each batch pass in did2.convert (epochMint, resolveEpochProbemap, ...)
%   holds one while it runs. A batch pass is part of the migration whose
%   output it is given, even when it is called after v1_to_v2 returned (the
%   corpus harness and the unit tests compose v1_to_v2 -> epochMint -> ...
%   one call after another), so did2.build.document notes the session of a
%   document a pass builds (a minted epoch, its time) as it does inside a
%   migration, and the next pass reads it. Passes nest.
%
%   It is cleared when a migration begins: by did2.convert.v1_to_v2 when it
%   begins a run of its own (not a call a batch pass makes), by
%   did2.convert.fromV1Database, and by NDI's ndi.migrate.local, so it holds
%   one migration's notes, not every one the process ran.
%
%   Read it through did2.convert.sessionOf, which asks the document first.
%
%   See also: did2.convert.sessionOf, did2.schema.cache.sessionIdOf,
%   did2.schema.cache/sessionIsStated.

arguments
    action (1,:) char {mustBeMember(action, {'record', 'lookup', 'clear', 'count', 'pass', 'inPass', '-leave'})}
    id = ''
    sessionId = ''
end

persistent ledger passDepth
if isempty(passDepth)
    passDepth = 0;
end
if ~isa(ledger, 'containers.Map') || strcmp(action, 'clear')
    ledger = containers.Map('KeyType', 'char', 'ValueType', 'char');
end
out = '';
switch action
    case 'record'
        id = idText(id);
        sessionId = char(sessionId);
        if ~isempty(id) && ~isempty(sessionId)
            ledger(id) = sessionId;
        end
    case 'lookup'
        id = idText(id);
        if ~isempty(id) && isKey(ledger, id)
            out = ledger(id);
        end
    case 'count'
        out = double(ledger.Count);
    case 'pass'
        passDepth = passDepth + 1;
        out = onCleanup(@() did2.convert.sessionLedger('-leave'));
    case '-leave'
        passDepth = max(0, passDepth - 1);
    case 'inPass'
        out = passDepth > 0;
end
end

function id = idText(id)
if isstruct(id) || isa(id, 'did2.document')
    try
        id = did2.document.idOf(id);
    catch
        id = '';
    end
end
if isstring(id) && isscalar(id)
    id = char(id);
end
if ~ischar(id)
    id = '';
end
end
