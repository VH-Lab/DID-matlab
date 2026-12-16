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
%   (stated, below). REPORT is also attached as RESULT.clock_alignment_fold.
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
%   BATCH-PASS-CONSUMES: syncgraph, daqmetadatareader
%   BATCH-PASS-EMITS: syncgraph -> nothing: a v1 syncgraph keeps no id; it
%       leaves the batch and is listed in result.not_migrated ([rig v1 ids by
%       own file; syncgraph rebuilt] (2)).
%   BATCH-PASS-EMITS: daqmetadatareader -> nothing: a metadata reader a
%       decision lets go ([PRED rigs settled] (1)) leaves the batch and is
%       listed in result.not_migrated; any other was converted in pass 1.
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py derives and checks the
%   pass order from these; [migration reliability practices] (c), Jess Haley,
%   2026-10-26). Read from this file's code, class by class.
%   BATCH-PASS-READS: syncgraph, daqmetadatareader
%   BATCH-PASS-ADDS: NONE -- it writes no document
%   BATCH-PASS-CHANGES: NONE -- it edits no document
%   BATCH-PASS-REMOVES: syncgraph, daqmetadatareader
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
    'acquisition_systems_indexed',          0, ...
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
