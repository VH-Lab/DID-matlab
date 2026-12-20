function result = unnamedProbeSessions(result, v1Bodies)
%UNNAMEDPROBESESSIONS A probe no document names states its v1 session.
%
%   RESULT = did2.convert.unnamedProbeSessions(RESULT, V1BODIES) takes the
%   migrated set after every other batch pass (RESULT.migrated) and the v1
%   input (V1BODIES, cell of JSON text or structs). For every probe that no
%   document names, it appends one `directed_relation` "participates in"
%   (RO:0000056) from the probe (the child) to the Session entity whose id is
%   the probe's v1 `base.session_id` (the parent), as
%   migrators_j.daqsystem writes for a rig. The report is
%   RESULT.probe_session_participation.
%
%   THE DECISION. did-schema docs/plans/did_v2_go_forward_class_audit.md,
%   Jess Haley, 2026-12-20 [a probe nothing names states its session] ("Fine",
%   VH-Lab/DID-matlab#706): "a probe no document names gets a `participates
%   in` relation to its v1 session, written ... from the v1 base.session_id,
%   like a rig". Whether a document names a probe is known only once every
%   pass has run (an epoch observation naming a probe as its instrument is
%   minted by a batch pass), so the relation is written here, at the end of
%   the chain, and not by migrators_j.element on its own document.
%
%   WHAT IS READ.
%     a probe   a migrated `entity` of type device whose id is the base.id of
%               a v1 `element` in V1BODIES (migrators_j.element keeps a
%               direct element's id on its device entity)
%     names     any edge of any other document in RESULT.migrated (v2, or
%               carried whole as v1) whose target is the probe's id, except
%               an assertion about the probe (an assertion follows what it is
%               about; T21) and a "participates in" relation from it
%     stated    a probe that already is the child of a "participates in"
%               relation gets none
%   Nothing is written on a schema where membership is not stated, or whose
%   binding registry has no "participates in" row
%   (did2.convert.writesParticipation): the report says so and counts nothing.
%
%   THE ID of each relation is did2.convert.mintId(['participates in|' SID],
%   PROBEID), as migrators_j' jParticipatesIn derives it, so two runs mint the
%   same relation. Its creation timestamp is the v1 element's base.datestamp
%   (else base.creation_timestamp, else did2.convert.migrationTime), as
%   jParticipatesIn's jOpts stamps a rig's, so two runs write the same
%   document (NDI-matlab TestSoftwareDedupAfterPassOne compares two runs
%   byte for byte; a relation stamped with the wall clock differed there,
%   2026-12-20, job 156070534191). The relation has no v1 source in RESULT.source_outputs:
%   the whole-batch round trip counts it among `unattributed_documents`.
%
%   BATCH-PASS DECLARATION (DID-schema V_eta_OPEN_WORK.md row 107)
%   ---------------------------------------------------------------------
%   BATCH-PASS-CONSUMES: element
%   BATCH-PASS-EMITS: element -> document: directed_relation
%   ---------------------------------------------------------------------
%
%   WHAT IT READS AND WRITES (tools/batch_pass_order.py).
%   BATCH-PASS-READS: element(v1 base.session_id), entity(device),
%       directed_relation(participates in)
%   BATCH-PASS-ADDS: directed_relation(participates in)
%   BATCH-PASS-CHANGES: NONE -- it edits no document
%   BATCH-PASS-REMOVES: NONE -- it removes no document
%
%   REPORT, denominator first:
%     measured         false when nothing could be written (reason in `why`)
%     documents        documents in RESULT.migrated read
%     probes           probes found
%     named            of them, named by some document (no relation added)
%     stated           of them, already the child of a "participates in"
%     written          of them, given a "participates in" relation
%     no_v1_session    of them, unnamed but their v1 element names no session
%                      (nothing written; no session is invented)
%     written_ids      the probes given a relation
%     no_v1_session_ids

report = struct('measured', false, 'why', '', 'documents', 0, 'probes', 0, ...
    'named', 0, 'stated', 0, 'written', 0, 'no_v1_session', 0, ...
    'written_ids', {{}}, 'no_v1_session_ids', {{}});
migrated = {};
if isfield(result, 'migrated') && iscell(result.migrated)
    migrated = result.migrated;
end
report.documents = numel(migrated);
try
    writes = did2.convert.writesParticipation();
catch err
    writes = false;
    report.why = err.message;
end
if ~writes
    if isempty(report.why)
        report.why = ['membership is not stated on this schema, or its binding registry ' ...
            'has no "participates in" (RO:0000056) row'];
    end
    result.probe_session_participation = report;
    return;
end
report.measured = true;

% v1 elements: id -> session
v1Session = containers.Map('KeyType', 'char', 'ValueType', 'char');
v1Stamp = containers.Map('KeyType', 'char', 'ValueType', 'char');
for k = 1:numel(v1Bodies)
    b = v1Bodies{k};
    try
        if ischar(b) || isstring(b)
            b = jsondecode(char(b));
        end
    catch
        continue;
    end
    if ~isstruct(b) || ~isfield(b, 'document_class') || ~isfield(b, 'base') ...
            || ~strcmp(char(b.document_class.class_name), 'element')
        continue;
    end
    id = '';
    sid = '';
    if isfield(b.base, 'id'); id = char(b.base.id); end
    if isfield(b.base, 'session_id') && ~isempty(b.base.session_id)
        sid = char(b.base.session_id);
    end
    if ~isempty(id)
        v1Session(id) = sid;
        v1Stamp(id) = stampOf(b.base);
    end
end

% read every migrated document once
n = numel(migrated);
facts = repmat(struct('id', '', 'chain', {{}}, 'names', {{}}, 'targets', {{}}, ...
    'type', [], 'relation', []), 1, n);
for k = 1:n
    facts(k) = factOf(migrated{k});
end
isProbe = false(1, n);
for k = 1:n
    f = facts(k);
    isProbe(k) = any(strcmp(f.chain, 'entity')) && isKey(v1Session, f.id) ...
        && isTerm(f.type, 'entity_type', 'device');
end
probeIds = {facts(isProbe).id};
report.probes = numel(probeIds);
if isempty(probeIds)
    result.probe_session_participation = report;
    return;
end
pos = containers.Map('KeyType', 'char', 'ValueType', 'double');
for q = 1:numel(probeIds)
    pos(probeIds{q}) = q;
end
named = false(1, numel(probeIds));
stated = false(1, numel(probeIds));
for k = 1:n
    f = facts(k);
    isAssertion = any(strcmp(f.chain, 'assertion'));
    isPin = any(strcmp(f.chain, 'directed_relation')) ...
        && isTerm(f.relation, 'relation', 'participates_in');
    for j = 1:numel(f.targets)
        t = f.targets{j};
        if strcmp(t, f.id) || ~isKey(pos, t)
            continue;
        end
        q = pos(t);
        if isPin && strcmp(f.names{j}, 'child_id')
            stated(q) = true;
        elseif isAssertion && strcmp(f.names{j}, 'entity_id')
            % an assertion about the probe does not name it
        elseif ~isPin
            named(q) = true;
        end
    end
end
report.named = nnz(named);
report.stated = nnz(stated & ~named);
for q = find(~named & ~stated)
    id = probeIds{q};
    sid = v1Session(id);
    if isempty(sid)
        report.no_v1_session = report.no_v1_session + 1;
        report.no_v1_session_ids{end+1} = id;
        continue;
    end
    rel = did2.build.directedRelation(id, sid, ...
        did2.build.term('RO:0000056', 'participates in'), 'SessionId', sid, ...
        'Id', did2.convert.mintId(['participates in|' sid], id), ...
        'CreationTimestamp', v1Stamp(id), 'Validate', false);
    result.migrated{end+1} = did2.document(rel);
    report.written = report.written + 1;
    report.written_ids{end+1} = id;
end
result.probe_session_participation = report;
end

% -----------------------------------------------------------------------------
function ts = stampOf(base)
% the v1 element's own time, as migrators_j' jStamp reads it; else the run's
ts = '';
for f = {'datestamp', 'creation_timestamp'}
    if isfield(base, f{1}) && ~isempty(base.(f{1})) ...
            && (ischar(base.(f{1})) || isstring(base.(f{1})))
        ts = char(base.(f{1}));
        return;
    end
end
ts = did2.convert.migrationTime();
end

function f = factOf(d)
f = struct('id', '', 'chain', {{}}, 'names', {{}}, 'targets', {{}}, 'type', [], 'relation', []);
try
    if isa(d, 'did2.document')
        p = d.toStruct();
    elseif ischar(d) || isstring(d)
        p = jsondecode(char(d));
    else
        p = d;
    end
catch
    return;
end
if ~isstruct(p)
    return;
end
f.id = char(did2.document.idOf(p));
if isfield(p, 'document_class')
    dc = p.document_class;
    chain = {char(dc.class_name)};
    if isfield(dc, 'superclasses') && ~isempty(dc.superclasses)
        sc = dc.superclasses;
        if isstruct(sc); sc = num2cell(sc); end
        for k = 1:numel(sc)
            if isstruct(sc{k}) && isfield(sc{k}, 'class_name')
                chain{end+1} = char(sc{k}.class_name); %#ok<AGROW>
            end
        end
    end
    f.chain = chain;
end
if isfield(p, 'depends_on') && ~isempty(p.depends_on)
    dep = p.depends_on;
    if isstruct(dep); dep = num2cell(dep); end
    for k = 1:numel(dep)
        e = dep{k};
        if ~isstruct(e) || ~isfield(e, 'name'); continue; end
        t = '';
        if isfield(e, 'value'); t = e.value; elseif isfield(e, 'document_id'); t = e.document_id; end
        if iscell(t); t = t(:)'; else; t = {t}; end
        for j = 1:numel(t)
            if ischar(t{j}) && ~isempty(t{j})
                f.names{end+1} = char(e.name);
                f.targets{end+1} = char(t{j});
            end
        end
    end
end
if any(strcmp(f.chain, 'entity'))
    for nm = {'entity_type', 'type'}
        if isfield(p, nm{1}) && ~isempty(p.(nm{1}))
            f.type = p.(nm{1});
            break;
        end
    end
end
if any(ismember(f.chain, {'relation', 'directed_relation', 'undirected_relation'})) ...
        && isfield(p, 'relation')
    f.relation = p.relation;
end
end

function tf = isTerm(t, kind, handle)
tf = false;
if iscell(t) && ~isempty(t); t = t{1}; end
if isempty(t)
    return;
end
if isstruct(t)
    t = t(1);
end
try
    tf = did2.build.isVocabulary(t, kind, handle);
catch
end
end
