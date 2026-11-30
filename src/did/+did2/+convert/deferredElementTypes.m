function out = deferredElementTypes(action, arg)
%DEFERREDELEMENTTYPES The `element type` statements pass 1 does not build for
%   a probe of an ingested session, held for did2.convert.resolveEpochProbemap.
%
%   WHY. Decided by Jess Haley, 2026-11-30 [patch element type no longer
%   built] (did-schema did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#378 item (i) D5): pass 1 stops building
%   the `element type` patch-I / patch-Vm terms it later drops. A probe whose
%   device kind several v1 types share (patch electrode, sharp electrode,
%   microscope: did2.convert.elementTypeOfKind gives no one type) keeps its v1
%   word in an `element type` term assertion (+migrators_j/element.m), and
%   resolveEpochProbemap drops that assertion where the session is ingested
%   and the probe never recorded ([clamp mode of unrecorded probe dropped]) or
%   its recordings' modes rebuild the word ([recording mode terms]). Its term
%   (e.g. "patch-I", which the term registry does not hold) was built in pass
%   1 and then dropped: Dab built 200 "patch-I" and 200 "patch-Vm" and kept 0
%   (Test code run 45938412942). Pass 1 cannot see the recordings, so for a
%   probe of an INGESTED session (the batch holds a v1 `epochfiles_ingested`
%   of its session, the only case in which the assertion can be dropped) it
%   now builds nothing: it records here what it would have built, and
%   resolveEpochProbemap builds the assertion only where it keeps it, with the
%   id pass 1 reserved for it, so the final batch is the same document for
%   document. A probe of a session with no ingested epoch keeps its assertion
%   from pass 1, as before (NDI's second pass reads the mode from it).
%
%   A per-document migrator cannot follow an edge, so did2.convert.v1_to_v2
%   indexes the batch before the first migrator runs (as
%   did2.convert.probemapSubjects) and hands the records on in
%   RESULT.deferred_element_types (a later v1_to_v2 call resets this store;
%   see did2.convert.elementSubjects, 'snapshot').
%
%   did2.convert.deferredElementTypes('reset')        forget all
%   did2.convert.deferredElementTypes('load', BODIES) index the cell BODIES
%       (structs or JSON text): the session of every v1 `epochfiles_ingested`
%       (its base.session_id). Adds to what is held; v1_to_v2 resets first.
%   TF = did2.convert.deferredElementTypes('ingested', SESSIONID): the batch
%       holds a v1 epochfiles_ingested of SESSIONID.
%   did2.convert.deferredElementTypes('add', REC) holds REC, a struct with
%       element_id, statement_id (the id reserved for the assertion),
%       session_id, creation_timestamp and type (the v1 word, as written).
%   REC = did2.convert.deferredElementTypes('get', ELEMENTID): its record, or
%       [] when none.
%   RECS = did2.convert.deferredElementTypes('snapshot'): every record, a
%       struct array (0x0 with those fields when none).
%   M = did2.convert.deferredElementTypes('map', RESULT): a containers.Map
%       element_id -> record, from RESULT.deferred_element_types when RESULT
%       has it, else from this store.
%
%   See also did2.convert.migrators_j.element, did2.convert.resolveEpochProbemap,
%            did2.convert.probemapSubjects, did2.convert.elementSubjects.

arguments
    action (1,:) char {mustBeMember(action, {'reset', 'load', 'ingested', ...
        'add', 'get', 'snapshot', 'map'})}
    arg = []
end

persistent ingested records
if isempty(ingested) || ~isa(ingested, 'containers.Map')
    ingested = containers.Map('KeyType', 'char', 'ValueType', 'logical');
end
if isempty(records) || ~isa(records, 'containers.Map')
    records = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
out = [];
switch action
    case 'reset'
        ingested = containers.Map('KeyType', 'char', 'ValueType', 'logical');
        records = containers.Map('KeyType', 'char', 'ValueType', 'any');
    case 'load'
        bodies = arg;
        if isstruct(bodies); bodies = num2cell(bodies); end
        if ~iscell(bodies); return; end
        for k = 1:numel(bodies)
            b = bodies{k};
            if ischar(b) || (isstring(b) && isscalar(b))
                if ~contains(b, 'epochfiles_ingested')
                    continue;
                end
                try
                    b = jsondecode(char(b));
                catch
                    continue;
                end
            end
            if ~strcmp(classOf(b), 'epochfiles_ingested')
                continue;
            end
            s = sessionOf(b);
            if ~isempty(s)
                ingested(s) = true;
            end
        end
    case 'ingested'
        out = false;
        if ischar(arg) || (isstring(arg) && isscalar(arg))
            s = strtrim(char(arg));
            out = ~isempty(s) && isKey(ingested, s);
        end
    case 'add'
        rec = arg;
        if isstruct(rec) && isscalar(rec) && isfield(rec, 'element_id') ...
                && ~isempty(rec.element_id)
            records(char(rec.element_id)) = rec;
        end
    case 'get'
        if (ischar(arg) || (isstring(arg) && isscalar(arg))) && isKey(records, char(arg))
            out = records(char(arg));
        end
    case 'snapshot'
        out = snapshotOf(records);
    case 'map'
        if isstruct(arg) && isscalar(arg) && isfield(arg, 'deferred_element_types') ...
                && isstruct(arg.deferred_element_types)
            recs = arg.deferred_element_types;
        else
            recs = snapshotOf(records);
        end
        out = containers.Map('KeyType', 'char', 'ValueType', 'any');
        for k = 1:numel(recs)
            id = char(recs(k).element_id);
            if ~isempty(id)
                out(id) = recs(k);
            end
        end
end
end

function recs = snapshotOf(records)
recs = struct('element_id', {}, 'statement_id', {}, 'session_id', {}, ...
    'creation_timestamp', {}, 'type', {});
v = records.values;
for k = 1:numel(v)
    r = v{k};
    recs(end+1) = struct('element_id', char(r.element_id), ...
        'statement_id', char(r.statement_id), 'session_id', char(r.session_id), ...
        'creation_timestamp', char(r.creation_timestamp), 'type', char(r.type)); %#ok<AGROW>
end
end

function c = classOf(b)
c = '';
if isstruct(b) && isscalar(b) && isfield(b, 'document_class') ...
        && isstruct(b.document_class) && isfield(b.document_class, 'class_name')
    c = char(b.document_class.class_name);
end
end

function s = sessionOf(b)
% the v1 base.session_id (as +migrators_j/private/jSid reads it first)
s = '';
if isfield(b, 'base') && isstruct(b.base) && isscalar(b.base) ...
        && isfield(b.base, 'session_id') ...
        && (ischar(b.base.session_id) || (isstring(b.base.session_id) && isscalar(b.base.session_id)))
    s = strtrim(char(b.base.session_id));
end
end
