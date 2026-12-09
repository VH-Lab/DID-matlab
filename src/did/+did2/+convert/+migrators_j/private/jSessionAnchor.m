function anchor = jSessionAnchor(preBody, relation, varargin)
%JSESSIONANCHOR A "during the session" time reference for a statement built
%   from the v1 body PREBODY.
%
%   ANCHOR = jSessionAnchor(PREBODY, RELATION) is the session's one time
%   (did2.convert.sessionTime; the time model, did-schema #306, #449), framed
%   by the session entity -- whose base.id IS the v1 session id (did-schema
%   V_eta_relation_inheritance_plan.md item 4, signed 2026-10-21: "a migrated
%   session entity takes the v1 session id as its base.id"). RELATION 'during'
%   (every caller) is `intervalDuring`; a name already spelled `interval...` is
%   passed through. No reading: the v1 document says only that it belongs to
%   the session.
%
%   ANCHOR = jSessionAnchor(PREBODY, RELATION, NAME, VALUE, ...): a 'Clock'
%   among the options, or a RELATION other than 'during', has no decided shape
%   in the time model and is refused (did2:convert:noTimeModelShape).
%
%   A document with no session id cannot say which session it is in;
%   did2.build raises did2:build:missingField and v1_to_v2 quarantines it.

if nargin < 2 || isempty(relation)
    relation = 'during';
end
relation = char(relation);
if ~startsWith(relation, 'interval')
    relation = ['interval' upper(relation(1)) relation(2:end)];
end
sid = jSid(preBody);
if isempty(sid)
    error('did2:build:missingField', ...
        ['jSessionAnchor: the v1 body carries no session id, so no session ' ...
         'time reference can name the session it belongs to.']);
end
% THE TIME MODEL (did-schema #306, step 3): the session's ONE time, which
% every statement names, instead of an anchor per statement. The id the
% old-shape writer would have given this statement's anchor is listed in the
% migration report with the session time's ([migration reports folded ids]).
% A clock on a "during" anchor has no decided shape: the caller decides (it is
% refused here).
if ~strcmp(relation, 'intervalDuring') || any(strcmpi(varargin(1:2:end), 'Clock'))
    error('did2:convert:noTimeModelShape', ...
        ['jSessionAnchor: "%s"%s has no decided shape in the time model ' ...
         '(did-schema #306); only "during the session" does.'], relation, ...
        clockSuffix(varargin));
end
folded = did2.convert.mintId('build:relative_time_reference');
anchor = did2.convert.sessionTime(sid, 'FoldedId', folded);
end

function s = clockSuffix(args)
s = '';
k = find(strcmpi(args(1:2:end), 'Clock'), 1);
if ~isempty(k)
    s = sprintf(' on clock %s', char(string(args{2*k})));
end
end
