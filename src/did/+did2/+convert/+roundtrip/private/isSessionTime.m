function tf = isSessionTime(b, sid)
%ISSESSIONTIME B is the session's own time: "during the session" SID.
%
%   TF = isSessionTime(B, SID) is true when B, as the round trip reads it
%   (did2.convert.roundtrip.timeReferenceView), is the time
%   did2.convert.migrators_j.private.jSessionAnchor gives a statement built
%   from a v1 document that says only which session it belongs to
%   (did2.convert.sessionTime): a relative_time_reference `intervalDuring`
%   the session (referent_id SID) with no reading of its own. Such a time
%   holds nothing of the v1 document but its session, which the inverse
%   rebuilds from the statement itself (the same test private/sessionAnchorOf
%   applies to the anchor a statement names).
%
%   See also private/sessionAnchorOf, private/calcParts.
tf = false;
if ~strcmp(classNameOf(b), 'relative_time_reference') || isempty(sid)
    return;
end
[rnode, rname] = termParts(getIn(b, 'relative_time_reference', 'value', 'relation'));
during = endsWith(rnode, 'intervalDuring') || strcmp(rname, 'intervalDuring');
tf = during && isequal(edgeIds(b, 'referent_id'), {char(sid)}) ...
    && allEmpty(getIn(b, 'relative_time_reference', 'value', 'start'));
end
