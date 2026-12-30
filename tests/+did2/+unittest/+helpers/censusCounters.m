function c = censusCounters(migrated, result)
%CENSUSCOUNTERS Report-only counters over a corpus run's migrated documents.
%
%   C = did2.unittest.helpers.censusCounters(MIGRATED, RESULT) counts, over
%   MIGRATED (a cell of did2.document or document structs, the run's
%   result.migrated), the shapes the batch of 2026-12-30 asks the corpus to
%   show. RESULT (optional) is the run's result, read for the epoch probe-map
%   fold's rig-setup counters. Every counter carries its denominator; a
%   counter that cannot be measured says why under `not_measured`, never 0.
%   REPORT ONLY: nothing here fails a run or changes a verdict.
%
%   C.documents_inspected / documents_unreadable  the denominator of all.
%   C.epoch_entities_indexed  epochs found (entity of type EMPTY:0000383, or
%                            class `epoch`): what the epoch-keyed counts key on.
%   C.relation_epoch_id      directed_relation documents carrying an
%                            `epoch_id` edge, out of those inspected; and
%                            the `member of` (RO:0002350) relations, those
%                            carrying `epoch_id`, and those whose `frame_id`
%                            names an epoch entity (EMPTY:0000383).
%   C.rig_file_format_roles  "epoch file format" (EMPTY:0000548) assertions,
%                            and those with an "epoch file role"
%                            (EMPTY:0000600) condition.
%   C.epoch_groups           BEFORE: (session, rig, epoch) rig-setup holdings
%                            seen, the rig setups, the setups held in 2+
%                            epochs and the epochs they hold (the fold's
%                            report); AFTER: the groups and memberships the
%                            fold minted, and the epoch groups (parents of a
%                            `member of` from an epoch) in the output.
%   C.lightsheet_levels      sampled_body documents with a `statistic`
%                            (STATO:0000039) condition (the reduced
%                            light-sheet levels), and those naming
%                            STATO:0000151 and NCIT:C25564.
%   C.coordinate_system_reference_point  coordinate_system documents, those
%                            with no `reference_point`, and those whose
%                            reference_point is NCIT:C179711.
%   C.d4_fit_entries         not measured (see below).
%
%   Written with no MATLAB in the container: NOT EXECUTED here; CI is its
%   first run (testCensusCounters is its unit test).

if nargin < 2
    result = struct();
end
c = struct();
c.documents_inspected = 0;
c.documents_unreadable = 0;
c.documents_count_failed = 0;   % read, but a counter threw on it

rel = struct('directed_relations_inspected', 0, 'with_epoch_id', 0, ...
    'member_of_total', 0, 'member_of_with_epoch_id', 0, ...
    'member_of_framed_by_epoch', 0);
rig = struct('format_assertions_total', 0, 'with_role', 0);
ls = struct('sampled_bodies_inspected', 0, 'level_bodies_with_statistic', 0, ...
    'with_STATO_0000151', 0, 'with_NCIT_C25564', 0);
cs = struct('coordinate_systems_total', 0, 'reference_point_absent', 0, ...
    'reference_point_C179711', 0);

% first pass: read each document once, index the epoch entities
bodies = cell(1, numel(migrated));
epochIds = {};
for k = 1:numel(migrated)
    try
        d = migrated{k};
        if isa(d, 'did2.document'); d = d.toStruct(); end
        if ~isstruct(d) || ~isscalar(d); error('not a struct'); end
        bodies{k} = d;
        c.documents_inspected = c.documents_inspected + 1;
        % an epoch: an `entity` whose type node is EMPTY:0000383 (what
        % epochMint emits; flat, type in `entity_type` or `type`), or a
        % document of class `epoch` (the pre-#88 class)
        t = did2.document.entityTypeOf(d);
        ch0 = chainOf(d);
        if (isstruct(t) && isfield(t, 'node') && strcmp(strtrim(char(t.node)), 'EMPTY:0000383')) ...
                || (~isempty(ch0) && strcmp(ch0{1}, 'epoch'))
            epochIds{end+1} = char(did2.document.idOf(d)); %#ok<AGROW>
        end
    catch
        c.documents_unreadable = c.documents_unreadable + 1;
    end
end
isEpoch = containers.Map('KeyType', 'char', 'ValueType', 'logical');
for k = 1:numel(epochIds)
    if ~isempty(epochIds{k}); isEpoch(epochIds{k}) = true; end
end
% the index's own denominator: a zero here makes every epoch-keyed count
% below vacuous, and is printed beside documents_inspected
c.epoch_entities_indexed = double(isEpoch.Count);

groupParents = {};
epochMemberships = 0;
for k = 1:numel(bodies)
    d = bodies{k};
    if isempty(d); continue; end
    try
        chain = chainOf(d);
        if any(strcmp(chain, 'directed_relation'))
            rel.directed_relations_inspected = rel.directed_relations_inspected + 1;
            ep = dep(d, 'epoch_id');
            if ~isempty(ep); rel.with_epoch_id = rel.with_epoch_id + 1; end
            if isMemberOf(d)
                rel.member_of_total = rel.member_of_total + 1;
                if ~isempty(ep)
                    rel.member_of_with_epoch_id = rel.member_of_with_epoch_id + 1;
                end
                fr = dep(d, 'frame_id');
                if ~isempty(fr) && isKey(isEpoch, fr)
                    rel.member_of_framed_by_epoch = rel.member_of_framed_by_epoch + 1;
                end
                ch = dep(d, 'child_id');
                if ~isempty(ch) && isKey(isEpoch, ch)
                    epochMemberships = epochMemberships + 1;
                    pa = dep(d, 'parent_id');
                    if ~isempty(pa); groupParents{end+1} = pa; end %#ok<AGROW>
                end
            end
        end
        if any(strcmp(chain, 'assertion')) && termIs(fieldOr(d, 'variable'), 'EMPTY:0000548', 'epoch file format')
            rig.format_assertions_total = rig.format_assertions_total + 1;
            if contains(textOf(fieldOr(d, 'conditions')), '"EMPTY:0000600"')
                rig.with_role = rig.with_role + 1;
            end
        end
        if any(strcmp(chain, 'sampled_body'))
            ls.sampled_bodies_inspected = ls.sampled_bodies_inspected + 1;
            txt = textOf(d);
            if contains(txt, '"STATO:0000039"')
                ls.level_bodies_with_statistic = ls.level_bodies_with_statistic + 1;
                if contains(txt, '"STATO:0000151"')
                    ls.with_STATO_0000151 = ls.with_STATO_0000151 + 1;
                end
                if contains(txt, '"NCIT:C25564"')
                    ls.with_NCIT_C25564 = ls.with_NCIT_C25564 + 1;
                end
            end
        end
        if any(strcmp(chain, 'coordinate_system'))
            cs.coordinate_systems_total = cs.coordinate_systems_total + 1;
            rp = fieldOr(d, 'reference_point');
            if isempty(rp) || ~isstruct(rp) || (isempty(char(termPart(rp, 'node'))) ...
                    && isempty(char(termPart(rp, 'name'))))
                cs.reference_point_absent = cs.reference_point_absent + 1;
            elseif strcmp(strtrim(char(termPart(rp, 'node'))), 'NCIT:C179711')
                cs.reference_point_C179711 = cs.reference_point_C179711 + 1;
            end
        end
    catch
        c.documents_count_failed = c.documents_count_failed + 1;
    end
end
c.relation_epoch_id = rel;
c.rig_file_format_roles = rig;
c.lightsheet_levels = ls;
c.coordinate_system_reference_point = cs;

% epoch groups per rig setup: before (the fold's setups) and after
g = struct();
fold = struct();
if isstruct(result) && isfield(result, 'epoch_probemap_fold') && isstruct(result.epoch_probemap_fold)
    fold = result.epoch_probemap_fold;
end
before = struct();
names = {'wiring_setup_epochs', 'wiring_rig_setups', 'wiring_setups_multi_epoch', ...
    'wiring_setup_epochs_shared'};
for k = 1:numel(names)
    if isfield(fold, names{k}); before.(names{k}) = fold.(names{k}); end
end
if isempty(fieldnames(before))
    before.not_measured = 'the epoch probe-map fold left no rig-setup counters on this run';
end
g.before = before;
after = struct();
for nm = {'wiring_epoch_groups_minted', 'wiring_group_memberships', 'wiring_relations_grouped'}
    if isfield(fold, nm{1}); after.(nm{1}) = fold.(nm{1}); end
end
after.epoch_memberships_in_output = epochMemberships;
after.epoch_groups_in_output = numel(unique(groupParents));
g.after = after;
c.epoch_groups = g;

c.d4_fit_entries = struct('not_measured', ...
    ['did-schema [one consistency batch] D4 and [the shared fit entry] (Jess Haley, ' ...
     '2026-12-27, 2026-12-29) define the check on the schema: one fit-entry ' ...
     'declaration that validate_v_eta checks identical in every calculator class. ' ...
     'They define no comparison between stored fit entries, so no per-document ' ...
     'count is defined here (did-schema#670, DID-matlab#750)']);
end

function names = chainOf(d)
names = {};
if ~isfield(d, 'document_class') || ~isstruct(d.document_class); return; end
dc = d.document_class;
if isfield(dc, 'class_name'); names{end+1} = char(dc.class_name); end
if ~isfield(dc, 'superclasses') || isempty(dc.superclasses); return; end
sc = dc.superclasses;
if iscell(sc); items = sc(:)'; else; items = num2cell(sc(:)'); end
for k = 1:numel(items)
    e = items{k};
    if isstruct(e) && isfield(e, 'class_name'); names{end+1} = char(e.class_name); end %#ok<AGROW>
end
end

function v = dep(d, name)
% the first non-empty value of edge NAME. A v2 edge is {name, document_id}
% (did2.build.document); `value` is read too (a v1 or older shape). Each
% entry is read on its own, so entries with different fields never meet.
v = '';
if ~isfield(d, 'depends_on') || isempty(d.depends_on); return; end
deps = d.depends_on;
if iscell(deps); items = deps(:)';
elseif isstruct(deps); items = num2cell(deps(:)');
else; return; end
for k = 1:numel(items)
    e = items{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), name); continue; end
    if isfield(e, 'document_id') && ~isempty(e.document_id)
        v = char(e.document_id);
    elseif isfield(e, 'value') && ~isempty(e.value)
        v = char(e.value);
    end
    if ~isempty(v); return; end
end
end

function v = fieldOr(d, name)
v = [];
if isfield(d, name); v = d.(name); end
end

function v = termPart(t, part)
v = '';
if isstruct(t) && isscalar(t) && isfield(t, part) && ~isempty(t.(part)); v = t.(part); end
end

function tf = termIs(t, node, name)
tf = strcmp(strtrim(char(termPart(t, 'node'))), node) || strcmp(char(termPart(t, 'name')), name);
end

function tf = isMemberOf(d)
tf = termIs(fieldOr(d, 'relation'), 'RO:0002350', 'member of');
end

function s = textOf(v)
s = '';
if isempty(v); return; end
try
    s = jsonencode(v);
catch
end
end
