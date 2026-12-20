function [result, report] = resolveClockAlignment(result, options)
%RESOLVECLOCKALIGNMENT V_eta second pass: the v1 sync graphs and released metadata readers leave the batch.
%
%   [RESULT, REPORT] = did2.convert.resolveClockAlignment(RESULT) takes the
%   struct returned by did2.convert.v1_to_v2 (after the sibling post-passes).
%   Pass 1 already wrote each sync rule's "temporally aligned with" relations
%   between rig devices (+migrators_j/syncrule.m) and left each v1 `syncgraph`
%   as it was (+migrators_j/syncgraph.m). This pass lists, in
%   RESULT.not_migrated, each v1 syncgraph ([rig v1 ids by own file;
%   syncgraph rebuilt] (2), Jess Haley, 2026-12-11: it keeps no id; its rule
%   list is rebuilt as the session's rig relations) and each v1
%   `daqmetadatareader` a decision lets go ([PRED rigs settled] (1): the
%   RayoLabStims reader keeps no id), and takes them out of the batch
%   (stated, below). It also takes out each `clock_alignment` whose device
%   relation is a shared recording file alignment (EMPTY:0000557), listing
%   the v1 syncrule_mapping it came from (same id) in RESULT.not_migrated
%   (sharedFileAlignments, below; [a clock fact has one home]). REPORT is
%   also attached as RESULT.clock_alignment_fold.
%
%   Until 2026-12-15 this pass also folded each syncgraph into a
%   `clock_alignment_policy` and each device-pair sync rule into a
%   `clock_alignment_configuration`, where the schema kept those classes.
%   That shape is gone (did-schema did_v2_go_forward_class_audit.md, Jess
%   Haley, 2026-12-15 [configuration shape removed]).
%
%   ---------------------------------------------------------------------
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   Read by tools/batch_pass_declarations.py and, across the repo boundary, by
%   DID-schema tools/coverage.py.
%
%   BATCH-PASS-CONSUMES: syncgraph, daqmetadatareader, clock_alignment
%   BATCH-PASS-EMITS: syncgraph -> nothing: a v1 syncgraph keeps no id; it
%       leaves the batch and is listed in result.not_migrated ([rig v1 ids by
%       own file; syncgraph rebuilt] (2)).
%   BATCH-PASS-EMITS: daqmetadatareader -> nothing: a metadata reader a
%       decision lets go ([PRED rigs settled] (1)) leaves the batch and is
%       listed in result.not_migrated; any other was converted in pass 1.
%   BATCH-PASS-EMITS: clock_alignment -> nothing: for a shared recording file
%       alignment ([a clock fact has one home]) its device relation states it
%       (identical clocks), so the alignment epochMint folded from a v1
%       syncrule_mapping leaves the batch and that mapping is listed in
%       result.not_migrated; a synchronization file alignment stays, in the
%       direction its file states: its exact reverse likewise leaves ([a
%       measured alignment is stored in one direction]).
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py derives and checks the
%   pass order from these; [migration reliability practices] (c), Jess Haley,
%   2026-10-26). Read from this file's code, class by class.
%   BATCH-PASS-READS: syncgraph, daqmetadatareader, clock_alignment,
%       directed_relation(temporally aligned with)
%   BATCH-PASS-ADDS: NONE -- it writes no document
%   BATCH-PASS-CHANGES: NONE -- it edits no document
%   BATCH-PASS-REMOVES: syncgraph, daqmetadatareader, clock_alignment
%
%   See also: did2.convert.rigPlans, did2.convert.migrators_j.syncgraph,
%   did2.convert.migrators_j.syncrule.

arguments
    result (1,1) struct
    options.Validate (1,1) logical = true
    options.SchemaCache = []
    options.TargetVersion (1,:) char {mustBeMember(options.TargetVersion, {'did_v2'})} = 'did_v2'
end
% a batch pass of the migration whose output it is given: the sessions of
% the documents it builds are noted (did2.convert.sessionLedger 'pass')
closeLedgerPass = did2.convert.sessionLedger('pass'); %#ok<NASGU>

% The T19 TermRegistry check is left as the caller set it (armed by default),
% so a term this pass builds that the registry does not hold is an error,
% did2:build:unregisteredTerm (it is still collected when
% did2.build.unregisteredTerms('-collect') is on). [early migration pieces
% fixed] item 3 (Jess Haley, 2026-10-26, did-schema
% did_v2_go_forward_class_audit.md; VH-Lab/DID-matlab#486): the check stays on
% during migration. This pass builds no unregistered term in DID-matlab's
% Test code (unit tests and corpora), Quick migrator and did2.build runs or
% in NDI-matlab's No Cloud, end-to-end, assemblers and Dab runs (checked on
% VH-Lab/DID-matlab#526), so it does not turn the check off;
% did2.convert.v1_to_v2 and resolveResponseParameters, the batch pass that
% still builds unregistered terms, do; migrationRecord, resolveDeferredBaths
% and resolveEpochProbemap leave it as set since the 2026-11-30 decisions
% ([migration record writes no format parameters], [bath terms checked,
% unregistered baths carried], [no stimulator manipulation on a carried row]).
% [V2 builder refuses retired] holds here too: strictMode 'RetiredClasses' is
% left as the caller set it (armed by default), so no step of the migration
% builds a document of a retire class. Its exception for the generic migration
% (2026-10-24) is removed by [retired classes leave V2] step (4) (Jess Haley,
% 2026-10-25), once the corpora showed nothing needs it.

% The fold counters stay, at 0, for the printers and digests that read them
% (runCorpusDiscovery, tools/census_digest.py): the folds are gone with the
% configuration shape (2026-12-15 [configuration shape removed]).
report = struct( ...
    'documents_inspected',          0, ...
    'documents_unreadable',         0, ...
    'session_documents_seen',       0, ...
    'syncgraphs_seen',              0, ...
    'refused_no_session_id',        0, ...
    'refused_no_session_document',  0, ...
    'refused_ambiguous_session',    0, ...
    'refused_migrator_declined',    0, ...
    'refused_total',                0, ...
    'policies_folded',              0, ...
    'extra_bodies_emitted',         0, ...
    'fold_quarantined',             0, ...
    ... % the device-pair syncrule arm. syncrules_seen is every `syncrule`
    ... % still in the batch after pass 1 (a passthrough); read the folds
    ... % beside it.
    'syncrule_ends_named_device',           0, ...
    'syncrules_seen',                       0, ...
    'syncrule_filefind_seen',               0, ...
    'syncrule_channel_rule_seen',           0, ...
    'syncrule_not_device_pair',             0, ...
    'syncrule_refused_no_session_id',       0, ...
    'syncrule_refused_no_system_name',      0, ...
    'syncrule_refused_name_missing',        0, ...
    'syncrule_refused_name_ambiguous',      0, ...
    'syncrule_names_missing',               0, ...
    'syncrule_names_ambiguous',             0, ...
    'syncrule_refused_no_device',           0, ...
    'syncrule_names_no_device',             0, ...
    'syncrule_refused_migrator_declined',   0, ...
    'syncrule_refused_total',               0, ...
    'syncrule_configurations_folded',       0, ...
    'syncrule_software_emitted',            0, ...
    'syncrule_rig_relations_emitted',       0, ...
    'syncrule_fold_quarantined',            0, ...
    ... % [a clock fact has one home]: the clock alignments seen, those whose
    ... % device relation is a shared recording file alignment and that leave
    ... % the batch, and those kept although their relation is one (a mapping
    ... % that is not the identity, or a relation not in the batch)
    'clock_alignments_seen',                0, ...
    'clock_alignments_shared_file_not_migrated', 0, ...
    'clock_alignments_shared_file_kept_not_identity', 0, ...
    'clock_alignments_relation_not_found',  0, ...
    ... % [a measured alignment is stored in one direction]: the
    ... % synchronization file alignments, the reverses that leave (each the
    ... % exact inverse of its forward) and those kept (no forward, or not
    ... % its inverse)
    'clock_alignments_sync_file_seen',      0, ...
    'clock_alignments_reverse_not_migrated', 0, ...
    'clock_alignments_reverse_kept',        0, ...
    'ran',                          false);
result.clock_alignment_fold = report;

if ~isfield(result, 'migrated') || isempty(result.migrated)
    report.ran = true;
    result.clock_alignment_fold = report;
    return;
end
report.ran = true;

docs = result.migrated;
n = numel(docs);
report.documents_inspected = n;

% --- read every document once ---------------------------------------------
% A document this cannot read is COUNTED, never dropped -- the silentLoss rule.
classes   = cell(1, n);
docId     = cell(1, n);
for k = 1:n
    classes{k} = ''; docId{k} = '';
    try
        b = docs{k}.toStruct();
        classes{k}   = classNameOf(b);
        docId{k}     = baseField(b, 'id');
    catch
        report.documents_unreadable = report.documents_unreadable + 1;
    end
end

[result, report] = stated(result, docs, classes, docId, report);
result.clock_alignment_fold = report;
end

function [result, report] = stated(result, docs, classes, docId, report)
%STATED List the v1 sync graphs and released metadata readers as not migrated.
%
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11:
%   [rig v1 ids by own file; syncgraph rebuilt] (2): "a v1 `syncgraph` keeps no
%   id under [a rebuilt document may lose its id]: its rule list is rebuilt as
%   the session's rig relations, its class name is not stored (T22), and the
%   per-epoch `clock_alignment` documents point at their rig relation ...,
%   so nothing in v2 references it"; [PRED rigs settled] (1): the v1
%   `RayoLabStims` metadata reader "keeps no id under [a rebuilt document may
%   lose its id]" (did2.convert.rigPlan lists it as released). Each such v1
%   document, which pass 1 left as it was, leaves the batch and is listed in
%   RESULT.not_migrated (the whole-batch round trip counts it NOT MIGRATED BY
%   A DECISION); a sync graph a later pass changed is left as it is.
report.rigs_stated = true;
report.syncgraphs_not_migrated = 0;
report.metadata_readers_not_migrated = 0;
released = containers.Map('KeyType', 'char', 'ValueType', 'char');
plans = did2.convert.rigPlans(result);
for p = 1:numel(plans)
    for r = 1:numel(plans(p).released)
        released(plans(p).released(r).id) = plans(p).released(r).why;
    end
end
GRAPH_DECISION = '[rig v1 ids by own file; syncgraph rebuilt] (Jess Haley, 2026-12-11)';
READER_DECISION = '[PRED rigs settled] (Jess Haley, 2026-12-11)';
rows = struct('id', {}, 'class_name', {}, 'reason', {}, 'decision', {});
drop = false(1, numel(docs));
for k = 1:numel(classes)
    if isempty(docId{k})
        continue;
    end
    switch classes{k}
        case 'syncgraph'
            report.syncgraphs_seen = report.syncgraphs_seen + 1;
            reason = 'its rule list is rebuilt as its session''s device relations; it keeps no id';
            decision = GRAPH_DECISION;
            report.syncgraphs_not_migrated = report.syncgraphs_not_migrated + 1;
        case 'daqmetadatareader'
            if ~isKey(released, docId{k})
                continue;
            end
            reason = released(docId{k});
            decision = READER_DECISION;
            report.metadata_readers_not_migrated = report.metadata_readers_not_migrated + 1;
        otherwise
            continue;
    end
    did2.convert.migrationReport('notMigrated', docId{k}, classes{k}, reason);
    rows(end+1) = struct('id', docId{k}, 'class_name', classes{k}, 'reason', reason, ...
        'decision', decision); %#ok<AGROW>
    drop(k) = true;
end
[shared, report] = sharedFileAlignments(docs, classes, docId, report);
for k = find(shared)
    % the v1 syncrule_mapping the alignment was folded from keeps its id on
    % the alignment (jClockAlignmentBodies), so that id is the one listed
    reason = ['a shared recording file alignment: its device relation states ' ...
        'it (identical clocks), so no clock_alignment is written'];
    did2.convert.migrationReport('notMigrated', docId{k}, 'syncrule_mapping', reason);
    rows(end+1) = struct('id', docId{k}, 'class_name', 'syncrule_mapping', ...
        'reason', reason, 'decision', SHARED_FILE_DECISION()); %#ok<AGROW>
    drop(k) = true;
end
[backward, report] = reverseAlignments(docs, classes, docId, ~drop, report);
for k = find(backward)
    reason = ['the reverse of a measured alignment: it is stored once, in the ' ...
        'direction its synchronization file states'];
    did2.convert.migrationReport('notMigrated', docId{k}, 'syncrule_mapping', reason);
    rows(end+1) = struct('id', docId{k}, 'class_name', 'syncrule_mapping', ...
        'reason', reason, 'decision', ONE_DIRECTION_DECISION()); %#ok<AGROW>
    drop(k) = true;
end
if ~any(drop)
    return;
end
if isfield(result, 'not_migrated') && ~isempty(result.not_migrated)
    result.not_migrated = unionRows(result.not_migrated, rows);
else
    result.not_migrated = rows;
end
result.migrated = docs(~drop);
result.summary = recountSummary(result);
end

function d = ONE_DIRECTION_DECISION()
d = '[a measured alignment is stored in one direction] (Jess Haley, 2026-12-19)';
end

function d = SHARED_FILE_DECISION()
d = '[a clock fact has one home] (Jess Haley, 2026-12-19)';
end

function [shared, report] = sharedFileAlignments(docs, classes, docId, report)
%SHAREDFILEALIGNMENTS The clock alignments a shared recording file relation states.
%
%   VH-Lab/DID-matlab#707, did-schema did_v2_go_forward_class_audit.md, Jess
%   Haley, 2026-12-19 [a clock fact has one home]: "A shared-recording-file
%   alignment between two devices is stated once, by the "temporally aligned
%   with" relation and its method term (identical clocks follow from the
%   method's meaning); migration writes no `clock_alignment` for it. A
%   synchronization-file alignment keeps its measured shift and scale in one
%   `clock_alignment` document". SHARED(k) is true for each `clock_alignment`
%   whose `device_alignment_id` names a relation of the batch with the
%   shared recording file technique (EMPTY:0000557) and whose polynomial is
%   the identity (slope 1, intercept 0), which is all a v1 filematch rule
%   ever wrote. The v1 mapping's id leaves with it under [a rebuilt document
%   may lose its id] (Jess Haley, 2026-10-27): nothing in v2 points at a
%   clock_alignment (no did-schema edge targets the class), and the
%   whole-batch round trip checks that no v1 document names the id.
%
%   Kept, and counted: an alignment whose relation is not in the batch, and
%   one on a shared recording file relation whose mapping is not the
%   identity (a measured shift or scale is never dropped).
%
%   WHY THE RELATION, NOT THE v1 syncrule_id. ndi.time.syncgraph/addepoch
%   recorded the graph's last rule for every mapping (fixed in NDI-matlab
%   #1398), so every corpus mapping names the filefind rule: B's 2,484
%   identity mappings between vhspike2 and vhvis_spike2 (a pair no filefind
%   rule names) included. The alignment already names its own pair's
%   relation ([a clock mapping points at its own device pair]).
shared = false(1, numel(docs));
alignIdx = find(strcmp(classes, 'clock_alignment'));
report.clock_alignments_seen = numel(alignIdx);
if isempty(alignIdx)
    return;
end
relIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = find(strcmp(classes, 'directed_relation'))
    if ~isempty(docId{k})
        relIdx(docId{k}) = k;
    end
end
for k = alignIdx
    b = docs{k}.toStruct();
    relId = depValue(b, 'device_alignment_id');
    if isempty(relId) || ~isKey(relIdx, relId)
        report.clock_alignments_relation_not_found = ...
            report.clock_alignments_relation_not_found + 1;
        continue;
    end
    if ~strcmp(methodTermNode(docs{relIdx(relId)}.toStruct()), 'EMPTY:0000557')
        continue;
    end
    if ~isIdentity(b)
        report.clock_alignments_shared_file_kept_not_identity = ...
            report.clock_alignments_shared_file_kept_not_identity + 1;
        continue;
    end
    shared(k) = true;
    report.clock_alignments_shared_file_not_migrated = ...
        report.clock_alignments_shared_file_not_migrated + 1;
end
end

function v = depValue(b, name)
% the id a document's NAME edge holds ('' when none), either key
v = '';
if ~isstruct(b) || ~isfield(b, 'depends_on') || isempty(b.depends_on)
    return;
end
d = b.depends_on;
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    e = d{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), name)
        continue;
    end
    for f = {'document_id', 'value', 'id'}
        if isfield(e, f{1}) && ~isempty(e.(f{1}))
            v = char(e.(f{1}));
            return;
        end
    end
end
end

function node = methodTermNode(b)
% the node of a relation's method term ('' when it states none), either layout
node = '';
m = [];
for blk = {'directed_relation', 'relation'}
    x = did2.document.blockOf(b, blk{1});
    if isstruct(x) && isfield(x, 'method') && isstruct(x.method) && ~isempty(x.method)
        m = x.method;
        break;
    end
end
% either method shape did2.build writes (its private methodShape): the block
% {term, parameters}, or the term itself beside `method_parameters`
if isstruct(m) && isscalar(m) && isfield(m, 'term') && isstruct(m.term) ...
        && isfield(m.term, 'node')
    node = char(m.term.node);
elseif isstruct(m) && isscalar(m) && isfield(m, 'node')
    node = char(m.node);
end
end

function tf = isIdentity(b)
% the alignment's polynomial is slope 1 (power 1) and intercept 0 (power 0)
m = linearOf(b);
tf = ~isempty(m) && m(1) == 1 && m(2) == 0;
end

function m = linearOf(b)
% [scale shift]: the alignment's power-1 and power-0 coefficients ([] for any
% other polynomial, or one that cannot be read)
m = [];
v = [];
try
    % the value cell where the loaded schema keeps it (either layout)
    v = did2.schema.cache.shared().valueCellIn(b);
catch
end
if ~isstruct(v) || isempty(v)
    p = did2.document.blockOf(b, 'polynomial');
    if isstruct(p) && isfield(p, 'value')
        v = p.value;
    end
end
if ~isstruct(v) || ~isscalar(v) || ~isfield(v, 'coefficients')
    return;
end
c = v.coefficients;
if iscell(c); c = [c{:}]; end
if ~isstruct(c) || numel(c) ~= 2 || ~isfield(c, 'power') || ~isfield(c, 'numeric')
    return;
end
try
    pw = arrayfun(@(e) double(e.power), c);
    nm = arrayfun(@(e) double(e.numeric(1)), c);
catch
    return;   % an entry with no power or no number
end
if sum(pw == 1) ~= 1 || sum(pw == 0) ~= 1
    return;
end
m = [nm(pw == 1) nm(pw == 0)];
end

function [reverse, report] = reverseAlignments(docs, classes, docId, keep, report)
%REVERSEALIGNMENTS The measured alignments stated a second time, backwards.
%
%   VH-Lab/DID-matlab#707; did-schema did_v2_go_forward_class_audit.md, Jess
%   Haley, 2026-12-19 [a measured alignment is stored in one direction]: "a
%   measured alignment is stored once, in the direction its synchronization
%   file states (daqsystem1 -> daqsystem2); the reverse is not migrated and
%   its v1 id is an accepted loss under [a rebuilt document may lose its
%   id]; NDI inverts when it needs the other direction". REVERSE(k) is true
%   for each `clock_alignment` (KEEP(k) true: not already leaving) whose
%   device relation is a synchronization file alignment (EMPTY:0000558,
%   child daqsystem1's device, parent daqsystem2's), whose input time is
%   owned by the relation's PARENT, and for which the batch holds the
%   forward alignment: the same two times swapped, under the same relation,
%   whose mapping it is the exact inverse of (scale 1/s, shift -t/s, to
%   1e-12 relative). A reverse with no forward, or that is not the forward's
%   inverse, is kept and counted: a measured value is never dropped. Soph:
%   348 alignments, 174 pairs, every reverse the exact inverse (v1 JSON,
%   2026-12-19).
reverse = false(1, numel(docs));
idx = find(strcmp(classes, 'clock_alignment') & keep);
if isempty(idx)
    return;
end
relIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = find(strcmp(classes, 'directed_relation'))
    if ~isempty(docId{k}); relIdx(docId{k}) = k; end
end
docIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(docs)
    if ~isempty(docId{k}); docIdx(docId{k}) = k; end
end
rows = struct('k', {}, 'rel', {}, 'in', {}, 'out', {}, 'm', {}, 'backward', {});
for k = idx
    b = docs{k}.toStruct();
    relId = depValue(b, 'device_alignment_id');
    if isempty(relId) || ~isKey(relIdx, relId)
        continue;
    end
    rel = docs{relIdx(relId)}.toStruct();
    if ~strcmp(methodTermNode(rel), 'EMPTY:0000558')
        continue;
    end
    report.clock_alignments_sync_file_seen = report.clock_alignments_sync_file_seen + 1;
    in = depValue(b, 'input_id');
    out = depValue(b, 'output_id');
    owner = timeOwner(docs, docIdx, in);
    rows(end+1) = struct('k', k, 'rel', relId, 'in', in, 'out', out, ...
        'm', linearOf(b), 'backward', ~isempty(owner) ...
        && strcmp(owner, depValue(rel, 'parent_id'))); %#ok<AGROW>
end
for r = find([rows.backward])
    R = rows(r);
    fwd = find(strcmp({rows.rel}, R.rel) & strcmp({rows.in}, R.out) ...
        & strcmp({rows.out}, R.in) & ~[rows.backward]);
    if numel(fwd) == 1 && isInverse(rows(fwd).m, R.m)
        reverse(R.k) = true;
        report.clock_alignments_reverse_not_migrated = ...
            report.clock_alignments_reverse_not_migrated + 1;
    else
        report.clock_alignments_reverse_kept = report.clock_alignments_reverse_kept + 1;
    end
end
end

function o = timeOwner(docs, docIdx, id)
% the device that owns the time ID: its clock_owner_id (the time model), or
% its referent_id (a relative_time_reference); '' when the batch lacks it
o = '';
if isempty(id) || ~isKey(docIdx, id)
    return;
end
t = docs{docIdx(id)}.toStruct();
o = depValue(t, 'clock_owner_id');
if isempty(o)
    o = depValue(t, 'referent_id');
end
end

function tf = isInverse(f, r)
% R maps back what F maps: R = [1/s, -t/s] for F = [s, t]
tf = numel(f) == 2 && numel(r) == 2 && f(1) ~= 0;
if ~tf
    return;
end
want = [1 / f(1), -f(2) / f(1)];
tf = all(abs(r - want) <= 1e-12 * max(1, abs(want)));
end

function out = unionRows(a, b)
% struct arrays A then B as one, each row holding every field of either ('' for
% a field its own array lacks)
names = union(fieldnames(a), fieldnames(b), 'stable');
c = [num2cell(reshape(a, 1, [])), num2cell(reshape(b, 1, []))];
for k = 1:numel(c)
    for f = reshape(names, 1, [])
        if ~isfield(c{k}, f{1})
            c{k}.(f{1}) = '';
        end
    end
    c{k} = orderfields(c{k}, names);
end
out = [c{:}];
end

% ===================== helpers =============================================

function cn = classNameOf(b)
cn = '';
if isstruct(b) && isfield(b, 'document_class') && isstruct(b.document_class) ...
        && isfield(b.document_class, 'class_name')
    cn = char(b.document_class.class_name);
end
end

function v = baseField(b, name)
if strcmp(name, 'id') && ~isempty(did2.document.idOf(b))
    v = did2.document.idOf(b);   % either layout: `id` flat, `base.id` nested
    return;
end
v = '';
if isstruct(b) && isfield(b, 'base') && isstruct(b.base) && isfield(b.base, name)
    v = char(b.base.(name));
end
end

function summary = recountSummary(result)
% Recompute migrated/quarantine counts and by_class after the fold. `total`
% keeps its meaning (source bodies read); `unconverted_*` are left untouched --
% they are the pass-1 measurement and this pass is not pass 1.
summary = result.summary;
summary.migrated_count = numel(result.migrated);
if isfield(result, 'quarantine')
    summary.quarantine_count = numel(result.quarantine);
end
byClass = struct();
for k = 1:numel(result.migrated)
    try
        name = result.migrated{k}.className();
    catch
        continue;
    end
    fieldName = matlab.lang.makeValidName(name);
    if isfield(byClass, fieldName)
        byClass.(fieldName) = byClass.(fieldName) + 1;
    else
        byClass.(fieldName) = 1;
    end
end
summary.by_class = byClass;
end
