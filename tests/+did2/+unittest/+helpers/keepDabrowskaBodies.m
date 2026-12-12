function [bodies, info] = keepDabrowskaBodies(bodies)
%KEEPDABROWSKABODIES Keep only the Dabrowska documents of Dab.zip, by stated session membership.
%
%   [BODIES, INFO] = did2.unittest.helpers.keepDabrowskaBodies(BODIES) keeps
%   the v1 documents (JSON text or structs, one per cell) that the session
%   index places in a Dabrowska session, and drops the rest. The Dabrowska
%   sessions are the session of the `dabrowska_2025` dataset `session`
%   document and the sessions that session's `session_in_a_dataset`
%   documents list.
%
%   WHY. Dab.zip holds two datasets: the Dabrowska dataset and the whole of
%   corpus B (the Fitzpatrick tree-shrew dataset `2013_treeshrew_LGNctx`,
%   12,917 documents, byte-identical to B.zip), so every DID "Dab" figure
%   counted B as well (organisms 228 = 215 + 13). Decided by Jess Haley,
%   2026-12-10 (did-schema did_v2_go_forward_class_audit.md [DID Dab test
%   reads only Dabrowska]): "DID-matlab's Dab corpus test keeps only the
%   Dabrowska sessions, the same positive selection as NDI's
%   `keepDabrowskaBodies`; B stays tested in its own job" (testCorpusB).
%   Tracked in VH-Lab/DID-matlab#637.
%
%   MEMBERSHIP IS STATED, AND ASKED OF THE SESSION INDEX. A document's
%   sessions are read from did2.database.deriveSessionMembership, the one
%   function the session index is built by (tenet T21, did-schema
%   docs/did_v2_tenets.md: membership is stated, never stored), in stated
%   mode. Every body of Dab.zip is a v1 document, and for a v1 document the
%   index's stated membership is its base.session_id (VIA `base.session_id`;
%   T21: "Migration writes it from the v1 `base.session_id`"). So the
%   documents kept are the same as NDI-matlab's `keepDabrowskaBodies`
%   (tests/+ndi/+unittest/+migrate/TestMigrateLocalEtaDab.m), which the
%   decision names, and the DID and NDI Dab runs read the same documents.
%   The filter runs BEFORE migration, so every census, quarantine count and
%   round trip of the run counts Dabrowska documents only. A v2-stamped body
%   is an error: this filter reads v1 bodies, and it never guesses the
%   session of a document it cannot place.
%
%   It selects POSITIVELY (what is Dabrowska's), so a third dataset added to
%   the zip later is dropped rather than silently tested. It errors when the
%   dataset session is absent: a filter that keeps nothing is a defect, not
%   a skip.
%
%   INFO carries the denominators first, for the caller's DENOMINATOR line
%   and the corpus report: name, documents_read, documents_kept,
%   documents_excluded, then documents_in_no_session (read documents the
%   index places in no session; all of them are excluded), sessions_read
%   (distinct sessions the index found), selected_by, dataset_reference,
%   sessions_kept.
%
%   Measured 2026-12-10 on Dab.zip from the public S3 prefix (PR #638, a
%   Python reimplementation of NDI's rule): read 27,561, kept 14,644,
%   excluded 12,917, 2 sessions kept (NDI run 48622571130 prints the same
%   14,644).
%
%   See also did2.database.deriveSessionMembership.

datasetRef = 'dabrowska_2025';
bodies = reshape(bodies, [], 1);
nRead = numel(bodies);

% one v1 fact per body, as the session index reads a carried v1 document
facts = repmat(struct('id', '', 'chain', {{}}, 'edges', struct('name', {}, 'target', {}), ...
    'v1', true, 'v1Session', '', 'type', [], 'relation', [], 'distributive', false, ...
    'timeValue', [], 'order', []), nRead, 1);
decoded = cell(nRead, 1);
for k = 1:nRead
    j = bodies{k};
    if ischar(j) || isstring(j)
        j = jsondecode(char(j));
    end
    decoded{k} = j;
    if did2.schema.isV2Stamp(j)
        error('did2:test:keepDabrowskaV2Body', ...
            ['keepDabrowskaBodies reads v1 bodies; body %d of %d is v2-stamped, and ' ...
             'its session is not guessed'], k, nRead);
    end
    facts(k).id = sprintf('body:%d', k);   % the body's position: ids are not assumed unique
    facts(k).order = k;
    if isfield(j, 'document_class') && isfield(j.document_class, 'class_name')
        facts(k).chain = {char(j.document_class.class_name)};
    end
    if isfield(j, 'base') && isfield(j.base, 'session_id') && ischar(j.base.session_id)
        facts(k).v1Session = j.base.session_id;
    end
end

% the session index of the read documents (stated mode, nothing passes)
rows = did2.database.deriveSessionMembership(facts, ...
    containers.Map('KeyType', 'char', 'ValueType', 'any'), [], true);
sessionsOf = cell(nRead, 1);
sessionsOf(:) = {{}};
for r = 1:numel(rows.document_id)
    k = sscanf(char(rows.document_id{r}), 'body:%d');
    sessionsOf{k}{end+1} = char(rows.session_id{r});
end
inNoSession = cellfun(@isempty, sessionsOf);

% the Dabrowska sessions: the dataset session, then the sessions it lists
keep = {};
for k = 1:nRead
    j = decoded{k};
    if isClass(j, 'session') && isfield(j, 'session') && isfield(j.session, 'reference') ...
            && strcmp(j.session.reference, datasetRef)
        keep = [keep, sessionsOf{k}]; %#ok<AGROW>
    end
end
if isempty(keep)
    error('did2:test:noDabrowskaDataset', ...
        ['Dab corpus holds no `session` document with reference "%s" placed in a ' ...
         'session (%d document(s) read)'], datasetRef, nRead);
end
datasetSessions = unique(keep);
for k = 1:nRead
    j = decoded{k};
    if isClass(j, 'session_in_a_dataset') && any(ismember(sessionsOf{k}, datasetSessions)) ...
            && isfield(j, 'session_in_a_dataset') ...
            && isfield(j.session_in_a_dataset, 'session_id')
        keep{end+1} = char(j.session_in_a_dataset.session_id); %#ok<AGROW>
    end
end
keep = unique(keep);
kept = cellfun(@(s) any(ismember(s, keep)), sessionsOf);
bodies = bodies(kept);

info = struct();
info.name = 'keepDabrowskaBodies';
info.documents_read = nRead;
info.documents_kept = nnz(kept);
info.documents_excluded = nRead - nnz(kept);
info.documents_in_no_session = nnz(inNoSession);
info.sessions_read = numel(unique(rows.session_id));
info.selected_by = ['session index (did2.database.deriveSessionMembership, stated mode); ' ...
    'a v1 document''s stated session is its base.session_id'];
info.dataset_reference = datasetRef;
info.sessions_kept = keep;
end

function tf = isClass(j, name)
tf = isfield(j, 'document_class') && isfield(j.document_class, 'class_name') ...
    && strcmp(j.document_class.class_name, name);
end
