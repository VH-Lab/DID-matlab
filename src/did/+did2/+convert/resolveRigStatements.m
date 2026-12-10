function plan = resolveRigStatements(bodies, srcClass, srcId, srcDepNames, srcDepIds, srcCarried, srcDone)
%RESOLVERIGSTATEMENTS The rig statements of a batch's v1 navigators, readers and metadata readers.
%
%   PLAN = did2.convert.resolveRigStatements(BODIES, SRCCLASS, SRCID,
%   SRCDEPNAMES, SRCDEPIDS, SRCCARRIED, SRCDONE) is called by
%   did2.convert.v1_to_v2 once every source is read, and only when
%   did2.convert.rigStatementShape() is true. BODIES are the v1 sources; the
%   SRC* arrays are v1_to_v2's per-source records (class, v1 id, depends_on
%   names and ids, carried, placed).
%
%   Decided by Jess Haley, 2026-12-10 [DAQ setup is statements about the rig]
%   (did-schema did_v2_go_forward_class_audit.md, tracked in
%   Waltham-Data-Science/did-schema#414): the v1 daqsystem id goes to the
%   rig's device entity (+migrators_j/daqsystem.m), and the v1 filenavigator,
%   daqreader and daqmetadatareader ids to the assertions that replace them.
%   Those three v1 documents do not name their rig (the daqsystem names
%   them), so pass 1 hands them on unchanged and this pass calls their
%   migrators again with the rig: RIG = {id, device_id, session_id,
%   datestamp}.
%
%   PLAN is a struct array, one row per converted or carried component source:
%     index     the source's index in BODIES
%     outputs   cell of v2 document structs replacing the handed-on v1
%               document (the first keeps the v1 id); empty when carried
%     carried   true: the source stays as v1 and is counted carried
%     note      why it is carried ('' otherwise)
%
%   ONE RIG, ALL OR NOTHING. When any component of a rig cannot be stated
%   (a class rigStatementTerms does not hold, or no pattern to keep the v1
%   id), every component of that rig is carried as v1, so that v1_to_v2's
%   carryDependents carries the daqsystem (its device) with them and no
%   statement names a device that is not written (lossless, [generic stage is
%   lossless]).
%
%   A COMPONENT TWO RIGS NAME (a reader shared by two daqsystems): the first
%   rig in source order takes the v1 id; each later rig's statements take an
%   id derived from (v1 id, device id) and are added to the same source's
%   outputs. OPEN QUESTION for the team (Proposed (not decided)).
%
%   A component no daqsystem names stays as the v1 document it was handed on
%   as (nothing to say it about).
%
%   See also did2.convert.rigStatementShape, did2.convert.rigStatementTerms.
plan = struct('index', {}, 'outputs', {}, 'carried', {}, 'note', {});
COMPONENTS = {'filenavigator', 'daqreader', 'daqreader_ndr', 'daqmetadatareader'};
n = numel(bodies);
indexOf = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:n
    if srcDone(k) && ~srcCarried(k) && any(strcmp(srcClass{k}, COMPONENTS)) && ~isempty(srcId{k})
        indexOf(srcId{k}) = k;
    end
end
claimed = containers.Map('KeyType', 'char', 'ValueType', 'logical');
rowOf = containers.Map('KeyType', 'double', 'ValueType', 'double');
for k = 1:n
    if ~srcDone(k) || srcCarried(k) || ~strcmp(srcClass{k}, 'daqsystem') || isempty(srcId{k})
        continue;
    end
    raw = asStruct(bodies{k});
    devId = srcId{k};
    sid = '';
    stamp = '';
    try
        b = did2.convert.v1read.readBase(raw);
        if ischar(b.session_id); sid = b.session_id; end
        if isfield(b, 'datestamp') && ischar(b.datestamp); stamp = b.datestamp; end
    catch
    end
    names = srcDepNames{k};
    ids = srcDepIds{k};
    rigOut = {};
    failed = '';
    for e = 1:numel(names)
        if isempty(regexp(names{e}, '^(filenavigator_id|daqreader_id|daqmetadatareader_id(_\d+)?)$', 'once'))
            continue;
        end
        cid = ids{e};
        if ~isKey(indexOf, cid)
            continue;   % carried, or not in this batch: nothing to restate
        end
        j = indexOf(cid);
        id = cid;
        if isKey(claimed, cid)
            id = did2.convert.contentId('rig statement shared', struct('of', cid, 'device', devId));
        end
        rig = struct('id', id, 'device_id', devId, 'session_id', sid, 'datestamp', stamp);
        depth = did2.convert.mintId('-depth');
        did2.convert.mintId('-push', ['rig|' cid '|' devId]);
        try
            out = did2.convert.migrators_j.(srcClass{j})(asStruct(bodies{j}), rig);
        catch err
            out = {};
            failed = err.message;
        end
        did2.convert.mintId('-popto', depth);
        if ~iscell(out); out = {out}; end
        out = cellfun(@asStruct, out, 'UniformOutput', false);
        if isempty(failed) && ~any(cellfun(@(d) strcmp(classOf(d), 'assertion'), out))
            failed = sprintf('%s %s could not be stated', srcClass{j}, cid);
        end
        if ~isempty(failed)
            break;
        end
        rigOut(end+1, :) = {j, out, ~isKey(claimed, cid)}; %#ok<AGROW>
        claimed(cid) = true;
    end
    if ~isempty(failed)
        % the whole rig stays v1: every component this daqsystem names
        for e = 1:numel(ids)
            if isKey(indexOf, ids{e})
                plan = setRow(plan, rowOf, indexOf(ids{e}), {}, true, ...
                    ['[DAQ setup is statements about the rig] rig ' devId ' kept as v1: ' failed]);
                rowOf = indexRows(plan);
            end
        end
        continue;
    end
    for r = 1:size(rigOut, 1)
        j = rigOut{r, 1};
        if isKey(rowOf, j)
            p = plan(rowOf(j));
            if p.carried; continue; end
            plan(rowOf(j)).outputs = [p.outputs, rigOut{r, 2}];
        else
            plan = setRow(plan, rowOf, j, rigOut{r, 2}, false, '');
            rowOf = indexRows(plan);
        end
    end
end
end

function plan = setRow(plan, rowOf, j, outputs, carried, note)
if isKey(rowOf, j)
    plan(rowOf(j)).outputs = outputs;
    plan(rowOf(j)).carried = carried;
    plan(rowOf(j)).note = note;
else
    plan(end+1) = struct('index', j, 'outputs', {outputs}, 'carried', carried, 'note', note);
end
end

function m = indexRows(plan)
m = containers.Map('KeyType', 'double', 'ValueType', 'double');
for r = 1:numel(plan)
    m(plan(r).index) = r;
end
end

function s = asStruct(b)
s = b;
if isa(b, 'did2.document')
    s = b.toStruct();
elseif ischar(b) || (isstring(b) && isscalar(b))
    s = jsondecode(char(b));
end
end

function c = classOf(b)
c = '';
if isstruct(b) && isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    c = char(b.document_class.class_name);
end
end
