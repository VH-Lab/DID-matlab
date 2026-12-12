function sid = jSid(preBody)
%JSID The v1 session id of PREBODY: `base.session_id` (also when it is ''),
%   else its `session_id` edge when the body already carries the edge shape,
%   else the session did2.convert.sessionOf reads for it (a v2 body on a
%   schema that states membership). '' when it has none.

sid = '';
if ~isstruct(preBody)
    return;
end
if isfield(preBody, 'base') && isstruct(preBody.base) && isscalar(preBody.base) ...
        && isfield(preBody.base, 'session_id')
    % the body states its session, or states it has none (''): a v1 body
    % that names no session is not given one from did2.convert.sessionLedger,
    % which is process-wide and keyed by document id, so a session noted for
    % another body of the same id (an earlier run) would be invented here
    sid = char(preBody.base.session_id);
    if isempty(sid)
        try
            sid = char(did2.schema.cache.sessionIdOf(preBody));   % a stored edge only
        catch
            sid = '';
        end
    end
    return;
end
try
    sid = char(did2.convert.sessionOf(preBody));
catch
    sid = '';
end
end
