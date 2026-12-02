function anchor = jSessionAnchor(preBody, relation, varargin)
%JSESSIONANCHOR A "during the session" time reference for a statement built
%   from the v1 body PREBODY.
%
%   ANCHOR = jSessionAnchor(PREBODY, RELATION) is a relative_time_reference
%   whose referent is the session entity -- whose base.id IS the v1 session id
%   (did-schema V_eta_relation_inheritance_plan.md item 4, signed 2026-10-21:
%   "a migrated session entity takes the v1 session id as its base.id") -- and
%   whose `value.relation` is RELATION as an OWL-Time interval relation.
%   RELATION 'during' (every caller today) is `intervalDuring`; a name already
%   spelled `interval...` is passed through. No clock, start or duration: the
%   v1 document says only that it belongs to the session.
%
%   This replaces the pre-#73 `session_relative_reference` (`{is_approximate,
%   relation: 'during'}`), which no longer exists. The referent no longer has
%   to be found in the batch (resolveSessionAnchors' job on the old shape): the
%   session entity's id is known from the document itself.
%
%   ANCHOR = jSessionAnchor(PREBODY, RELATION, NAME, VALUE, ...) passes the
%   further options to did2.build.relativeTimeReference: 'Clock' and
%   'ClockTolerance' name the timeline a v1 document states without a time on
%   it ([acquisition time on its clock], Jess Haley, 2026-10-30, did-schema
%   V_eta_go_forward_class_audit.md; image_stack.m).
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
opts = jOpts(preBody, varargin{:});
if did2.convert.timeModel()
    % THE TIME MODEL (did-schema #306, step 3): the session's ONE time, which
    % every statement names, instead of an anchor per statement. The id
    % today's writer would have given this statement's anchor is listed in
    % the migration report with the session time's ([migration reports folded
    % ids]). A clock on a "during" anchor (image_stack's) has no decided
    % shape: the caller decides (it is refused here).
    if ~strcmp(relation, 'intervalDuring') || any(strcmpi(varargin(1:2:end), 'Clock'))
        error('did2:convert:noTimeModelShape', ...
            ['jSessionAnchor: "%s"%s has no decided shape in the time model ' ...
             '(did-schema #306); only "during the session" does.'], relation, ...
            clockSuffix(varargin));
    end
    folded = did2.convert.mintId('build:relative_time_reference');
    anchor = did2.convert.sessionTime(sid, 'FoldedId', folded);
    return;
end
anchor = did2.build.relativeTimeReference(sid, 'Relation', relation, opts{:});
end

function s = clockSuffix(args)
s = '';
k = find(strcmpi(args(1:2:end), 'Clock'), 1);
if ~isempty(k)
    s = sprintf(' on clock %s', char(string(args{2*k})));
end
end
