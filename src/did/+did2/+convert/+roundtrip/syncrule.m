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
% the systems the from / to edges name are claimed first; daqParts places
% the configuration and its software, and finds no role for anything else
if ~any(cellfun(@(b) strcmp(classNameOf(b), 'clock_alignment_configuration'), bodies)) ...
        && did2.convert.rigsAreStated()
    [v1, spec] = statedRule(bodies, ctx);
    return;
end
cfg = [];
for k = 1:numel(bodies)
    if strcmp(classNameOf(bodies{k}), 'clock_alignment_configuration')
        cfg = bodies{k};
        break;
    end
end
claimed = false(1, numel(bodies));
systemNames = {};
if ~isempty(cfg)
    if ~isempty(edgeIds(cfg, 'acquisition_channels_id'))
        spec.unplaced{end+1} = ['the configuration names acquisition_channels ' ...
            '(a migrated sync rule links its systems directly)'];
    end
    % [sync configuration edges are input and output] (Jess Haley,
    % 2026-11-10): input_id / output_id, or the from / to names a
    % configuration written before holds; both spellings of one role is
    % reported, not chosen
    for role = {{'input_id', 'from_acquisition_system_id'}, ...
            {'output_id', 'to_acquisition_system_id'}}
        newIds = edgeIds(cfg, role{1}{1});
        oldIds = edgeIds(cfg, role{1}{2});
        if ~isempty(newIds) && ~isempty(oldIds)
            spec.unplaced{end+1} = sprintf('the configuration names its %s system twice (%s and %s)', ...
                role{1}{1}, role{1}{1}, role{1}{2}); %#ok<AGROW>
        end
        sysIds = newIds;
        if isempty(sysIds)
            sysIds = oldIds;
        end
        if isempty(sysIds)
            continue;
        end
        % the edge names the rig's device entity (Jess Haley 2026-11-19 [a
        % rig's clock belongs to its device], did-schema
        % docs/plans/did_v2_standing_wiring_plan.md) or, in a batch migrated
        % before, the acquisition_system; the rig's name is the system's
        % (rigSystem), from these documents or the whole batch (CTX)
        [sys, ~, s, sDev] = rigSystem(sysIds{1}, bodies, ctx);
        if ~isempty(sys)
            if s > 0; claimed(s) = true; end
            if sDev > 0; claimed(sDev) = true; end
            systemNames{end+1} = fieldText(did2.document.blockOf(sys, classNameOf(sys)), 'name'); %#ok<AGROW>
            continue;
        end
        spec.unplaced{end+1} = sprintf('%s names no acquisition_system among the documents', role{1}{1}); %#ok<AGROW>
    end
end
% the rig relation a filefind rule states ([rig clock alignment shape],
% [clock alignment terms], Jess Haley, 2026-12-11) restates the rule's rigs
% and setting while the configuration is still written beside it
for k = 1:numel(bodies)
    if strcmp(classNameOf(bodies{k}), 'directed_relation') ...
            && contains(jsonencode(bodies{k}), '"temporally aligned with"')
        claimed(k) = true;
    end
end
[doc, ~, swName, spec] = daqParts(bodies(~claimed), 'clock_alignment_configuration', spec, ctx);
if isempty(doc)
    return;
end
blk = ownBlockOf(doc, 'clock_alignment_configuration');
spec.unplaced = [spec.unplaced, others(blk, {'clock', 'method'}, ...
    'clock_alignment_configuration')];
[params, bad] = ruleParameters(getIn(blk, 'method', 'parameters'));
spec.unplaced = [spec.unplaced, bad];
if ~allEmpty(getIn(blk, 'method', 'term'))
    spec.unplaced{end+1} = 'the configuration''s method states a term (pass 1 writes none)';
end
clockName = clockText(getIn(blk, 'clock'));   % by node first [clock terms get nodes]
if ~isempty(clockName)
    params.epochclocktype = clockName;
end
if numel(systemNames) == 2
    if strcmp(swName, 'ndi.time.syncrule.filefind')
        params.daqsystem1 = systemNames{1};
        params.daqsystem2 = systemNames{2};
    else
        params.daqsystem1_name = systemNames{1};
        params.daqsystem2_name = systemNames{2};
    end
elseif ~isempty(systemNames)
    spec.unplaced{end+1} = sprintf('%d acquisition systems (a rule names 0 or 2)', numel(systemNames));
end
base = rebuildBase(doc);
v1.document_class = struct('class_name', CLASS);
v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
    'datestamp', base.datestamp);
v1.syncrule = struct('ndi_syncrule_class', swName, 'parameters', params);
end

% ===================== helpers =========================================

function [s, bad] = ruleParameters(params)
%RULEPARAMETERS The rule's v1 parameters from the configuration's method
%   parameters: the six the migrator names back to their writer spelling,
%   every other one by its own name (a space read back as '_', a '.' as a
%   nested field: private/jParameterList's naming).
%
%   The trigger channels (Decided by Jess Haley, 2026-10-30, did-schema
%   V_eta_go_forward_class_audit.md [trigger channels named by their link]):
%   'from trigger channel' is v1 daqsystem_ch1 and 'to trigger channel'
%   daqsystem_ch2; since [sync configuration edges are input and output]
%   (Jess Haley, 2026-11-10) they are 'input trigger channel' / 'output
%   trigger channel', read the same way. A configuration migrated before that decision holds them
%   under the v1 names, 'daqsystem ch1' / 'daqsystem ch2', which the own-name
%   path below reads back to the same two fields. A configuration holding a
%   channel under both spellings is reported, not merged.
s = struct();
bad = {};
if isempty(params)
    return;
end
if isstruct(params)
    params = num2cell(reshape(params, 1, []));
end
named = {'minimum matching file paths', 'number_fullpath_matches'; ...
    'File name', 'syncfilename'; ...   % EDAM:data_1050 (2026-11-03)
    'sync file name', 'syncfilename'; ...   % migrated before 2026-11-03
    'minimum embedded file overlap', 'minEmbeddedFileOverlap'; ...
    'input trigger channel', 'daqsystem_ch1'; ...   % [sync configuration edges are input and output]
    'output trigger channel', 'daqsystem_ch2'; ...
    'from trigger channel', 'daqsystem_ch1'; ...   % [trigger channels named by their link]
    'to trigger channel', 'daqsystem_ch2'; ...
    'error on failure', 'errorOnFailure'};   % EMPTY:0000435 [sync rule terms] (2026-11-06)
for k = 1:numel(params)
    e = params{k};
    [~, name] = termParts(getIn(e, 'variable'));
    if isempty(name)
        bad{end+1} = sprintf('method parameter %d has no name', k); %#ok<AGROW>
        continue;
    end
    [v, ok] = entryValue(e);
    if ~ok
        bad{end+1} = sprintf('method parameter "%s" states no value', name); %#ok<AGROW>
        continue;
    end
    hit = strcmp(named(:, 1), name);
    if any(hit)
        steps = named(hit, 2);
    else
        steps = strsplit(strrep(name, ' ', '_'), '.');
    end
    if isscalar(steps) && any(strcmp(steps{1}, {'daqsystem_ch1', 'daqsystem_ch2'})) ...
            && isfield(s, steps{1})
        % the same trigger channel under its link label and its v1 name
        % ([trigger channels named by their link]): the first is kept, the
        % second reported, so a disagreement cannot pass as a round trip
        bad{end+1} = sprintf('method parameter "%s": %s is stated twice', name, steps{1}); %#ok<AGROW>
        continue;
    end
    s = setPath(s, steps, v);
end
end

function [v, ok] = entryValue(e)
v = [];
ok = true;
c = getIn(e, 'count');
if ~isempty(c)
    v = c;
    return;
end
q = itemNumbers(e);
if ~isempty(q)
    v = q;
    return;
end
t = getIn(e, 'text');
if ~isempty(t)
    v = char(t);
    if any(v(1) == '[{')
        try
            v = jsondecode(v);
        catch
        end
    end
    return;
end
l = getIn(e, 'logical');
if ~isempty(l)
    v = l;
    return;
end
ok = false;
end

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
%   Once rigs are stated (did2.convert.rigsAreStated) a v1 rule is one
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
    if iscell(c); c = [c{:}]; end
    if isstruct(c) && isscalar(c) && isfield(c, 'text')
        hits{end+1} = char(c.text); %#ok<AGROW>
    end
end
if ~isscalar(hits); return; end
p = hits{1};
slash = find(p == '/', 1, 'last');
if ~isempty(slash); p = p(slash+1:end); end
f = regexprep(p, '\\(.)', '$1');
end
