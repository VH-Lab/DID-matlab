function [v1, spec] = syncrule(bodies, ctx)
%SYNCRULE Rebuild a v1 `syncrule` from what the migration made of it.
%
%   [V1, SPEC] = did2.convert.roundtrip.syncrule(BODIES). V1 is the rule in
%   NDI's v1 shape (syncrule.json + base.json at the locked NDI-matlab `main`,
%   3cb19a8, as +ndi/+time/syncrule.m newdocument writes it for filematch.m,
%   filefind.m, commonTriggersOverlappingEpochs.m and randomPulses.m). BODIES
%   is one of:
%
%   the pass-1 passthrough (a device-pair rule before its systems are
%   resolved): its outbound renames undone;
%
%   the `clock_alignment_configuration` and its `software` entity (a filematch
%   rule in pass 1), plus, for the device-pair fold did2.convert.
%   resolveClockAlignment makes, the two `acquisition_system`s its
%   `input_id` / `output_id` edges name (`from_acquisition_system_id` /
%   `to_acquisition_system_id` before [sync configuration edges are input and
%   output], Jess Haley, 2026-11-10; both are read):
%     base.id, session_id, datestamp   the configuration's
%     base.name                        '' (the writer sets none)
%     syncrule.ndi_syncrule_class      the software entity's name
%     syncrule.parameters              the method parameters, by name:
%       number_fullpath_matches        'minimum matching file paths'
%       syncfilename                   EDAM:data_1050 'File name' ('sync file name'
%                                      before 2026-11-03)
%       minEmbeddedFileOverlap         'minimum embedded file overlap'
%       daqsystem_ch1, daqsystem_ch2   'input trigger channel', 'output
%                                      trigger channel' ([sync configuration
%                                      edges are input and output], Jess
%                                      Haley, 2026-11-10), 'from trigger
%                                      channel', 'to trigger channel' before
%                                      ([trigger channels named by their
%                                      link], Jess Haley, 2026-10-30);
%                                      a configuration migrated before
%                                      holds them as 'daqsystem ch1' /
%                                      'daqsystem ch2', read below as any
%                                      other name
%       errorOnFailure                 EMPTY:0000435 'error on failure' ([sync
%                                      rule terms], Jess Haley, 2026-11-06),
%                                      a logical as `logical`, a number as
%                                      `quantity` (the value form gives the
%                                      type back); a
%                                      configuration migrated before holds it
%                                      as 'errorOnFailure', read below as any
%                                      other name
%       any other                      its own name ('_' written as a space)
%       epochclocktype                 the configuration's clock
%       daqsystem1, daqsystem2         (filefind) the names of the
%                                      acquisition systems the from / to
%                                      edges name, from first
%       daqsystem1_name, daqsystem2_name  the same, for
%                                      commonTriggersOverlappingEpochs and
%                                      randomPulses (the key each writer uses)
%
%   [V1, SPEC] = did2.convert.roundtrip.syncrule(BODIES, CTX), in the
%   whole-batch round trip (did2.convert.roundtrip.wholeBatch; [whole-batch
%   round trip], Jess Haley, 2026-10-27): the two acquisition systems are
%   OTHER sources' documents (each `daqsystem` became its own), and the
%   software entity may be one another document of the batch holds, so a
%   system or the software entity that is not among BODIES is read from CTX,
%   the index of the final batch, by the id the edge names. A document read
%   from CTX is read, never placed (did2.convert.roundtrip.check). Test code
%   run 41322059537 (failures B 13, Dab 13, 20211116 1): the sampled
%   `filefind` rules lost `ndi_syncrule_class`, `daqsystem1` and `daqsystem2`,
%   their systems and software not being among their own documents.

%   The configuration shape this file also inverted (the class the
%   description above names) is gone, and its inverse with it (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]); what is inverted is the stated rig
%   (private/statedRigInverse, statedRule).
%
%   See also did2.convert.roundtrip.check, did2.convert.migrators_j.syncrule,
%            did2.convert.resolveClockAlignment.

arguments
    bodies cell
    ctx = []
end

CLASS = 'syncrule';
spec = emptySpec();
v1 = struct();
if isscalar(bodies) && strcmp(classNameOf(bodies{1}), CLASS)
    v1 = undoOutbound(bodies{1});
    return;
end
% the stated rule: the device relations it became (statedRule)
[v1, spec] = statedRule(bodies, ctx);
end

% ===================== helpers =========================================

function s = setPath(s, steps, v)
if isscalar(steps)
    s.(steps{1}) = v;
    return;
end
inner = struct();
if isfield(s, steps{1}) && isstruct(s.(steps{1})) && isscalar(s.(steps{1}))
    inner = s.(steps{1});
end
s.(steps{1}) = setPath(inner, steps(2:end), v);
end

function [v1, spec] = statedRule(bodies, ctx)
%STATEDRULE Rebuild a v1 sync rule from the device relations it became.
%
%   A v1 rule is one
%   "temporally aligned with" relation (filefind) or one per pair of the
%   session's devices (filematch), the first keeping the rule's id
%   (migrators_j.syncrule; [rig clock alignment shape], [every device pair
%   aligned], [rig v1 ids by own file; syncgraph rebuilt], Jess Haley,
%   2026-12-11). The rule's class is the technique's rule (EMPTY:0000558
%   synchronization file -> ndi.time.syncrule.filefind, EMPTY:0000557 shared
%   recording file -> ndi.time.syncrule.filematch), chosen in code as NDI
%   does (T22); number_fullpath_matches is the method's EMPTY:0000431
%   parameter; a filefind rule's daqsystem1 and daqsystem2 are its child's and
%   parent's device names. Its syncfilename is not stored ([rig clock
%   alignment shape] (2): "NDI finds the file among the child rig's epoch
%   files by its format term"), so it is rebuilt the same way: the file name
%   of the child device's "linear clock mapping text format" (EMPTY:0000555)
%   file pattern (clockFileName).
spec = emptySpec();
v1 = struct();
rels = bodies(cellfun(@(b) strcmp(classNameOf(b), 'directed_relation'), bodies));
for k = find(~cellfun(@(b) strcmp(classNameOf(b), 'directed_relation'), bodies))
    spec.unplaced{end+1} = sprintf('emitted document %d (%s) has no role in a v1 syncrule', ...
        k, classNameOf(bodies{k})); %#ok<AGROW>
end
if isempty(rels)
    spec.unplaced{end+1} = 'no device relation was emitted';
    return;
end
r = rels{1};
base = rebuildBase(r);
txt = jsonencode(r);
params = struct();
n = methodCount(r);
if ~isempty(n)
    params.number_fullpath_matches = n;
end
if contains(txt, 'EMPTY:0000558')
    cls = 'ndi.time.syncrule.filefind';
    params.syncfilename = clockFileName(edgeIds(r, 'child_id'), ctx);
    params.daqsystem1 = deviceName(edgeIds(r, 'child_id'), bodies, ctx);
    params.daqsystem2 = deviceName(edgeIds(r, 'parent_id'), bodies, ctx);
elseif contains(txt, 'EMPTY:0000557')
    cls = 'ndi.time.syncrule.filematch';
else
    cls = '';
    spec.unplaced{end+1} = 'the device relation names no known clock alignment technique';
end
v1.document_class = struct('class_name', 'syncrule');
v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
    'datestamp', base.datestamp);
v1.syncrule = struct('ndi_syncrule_class', cls, 'parameters', params);
end

function n = methodCount(r)
% the EMPTY:0000431 "minimum matching file paths" count of the relation's method
n = [];
m = getIn(r, 'method');
if isempty(m)
    m = getIn(did2.document.blockOf(r, 'relation'), 'method');
end
p = getIn(m, 'parameters');
if iscell(p); p = [p{:}]; end
if ~isstruct(p)
    return;
end
for k = 1:numel(p)
    if contains(jsonencode(p(k)), 'EMPTY:0000431')
        for f = {'count', 'numeric', 'value'}
            if isfield(p(k), f{1}) && isnumeric(p(k).(f{1})) && ~isempty(p(k).(f{1}))
                n = double(p(k).(f{1}));
                return;
            end
        end
    end
end
end

function name = deviceName(ids, bodies, ctx)
name = '';
if isempty(ids); return; end
d = [];
for k = 1:numel(bodies)
    if strcmp(char(did2.document.idOf(bodies{k})), ids{1}); d = bodies{k}; break; end
end
if isempty(d); d = ctxDoc(ctx, ids{1}); end
if ~isempty(d)
    name = fieldText(did2.document.blockOf(d, 'entity'), 'name');
end
end

function f = clockFileName(childIds, ctx)
% the file name in the child device's EMPTY:0000555 epoch file pattern: its
% last path segment with the I-Regexp escapes removed ('' when none is single)
f = '';
if isempty(childIds) || isempty(ctx); return; end
hits = {};
for k = ctxReferrers(ctx, childIds{1})
    b = ctx.docs{k};
    if ~strcmp(classNameOf(b), 'assertion'); continue; end
    txt = jsonencode(b);
    if ~contains(txt, 'EMPTY:0000548') || ~contains(txt, 'EMPTY:0000555'); continue; end
    c = getIn(b, 'conditions');
    if isempty(c); c = getIn(did2.document.blockOf(b, 'statement'), 'conditions'); end
    p = patternCondition(asCell(c));
    if ~isempty(p)
        hits{end+1} = p; %#ok<AGROW>
    end
end
if ~isscalar(hits); return; end
p = hits{1};
slash = find(p == '/', 1, 'last');
if ~isempty(slash); p = p(slash+1:end); end
f = regexprep(p, '\\(.)', '$1');
end

function p = patternCondition(conds)
% the file pattern a format assertion's conditions hold: the text of its
% "Regular expression" (EDAM:data_1352) condition. Since [rig file kinds
% state their role] (Decided by Jess Haley, 2026-12-27; [a file's role is
% what it holds], 2026-12-28) the assertion holds a second condition, its
% "epoch file role" term (migrators_j private/jRigFormatAssertion), so the
% pattern is chosen by its variable; a rig migrated before the roles holds
% the pattern as its only condition. '' when no single one holds it.
p = '';
texts = {};
for j = 1:numel(conds)
    cj = conds{j};
    if ~isstruct(cj) || ~isscalar(cj) || ~isfield(cj, 'text') || isEmptyValue(cj.text)
        continue;
    end
    [node, ~] = termParts(getIn(cj, 'variable'));
    if isscalar(conds) || strcmp(node, 'EDAM:data_1352')
        texts{end+1} = char(cj.text); %#ok<AGROW>
    end
end
if isscalar(texts)
    p = texts{1};
end
end
