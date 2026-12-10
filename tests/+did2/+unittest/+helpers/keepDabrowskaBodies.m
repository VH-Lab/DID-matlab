function [bodies, info] = keepDabrowskaBodies(bodies)
%KEEPDABROWSKABODIES Keep only the Dabrowska documents of Dab.zip, by session.
%
%   [BODIES, INFO] = did2.unittest.helpers.keepDabrowskaBodies(BODIES) keeps
%   the v1 documents (JSON text, one per cell) whose base.session_id is the
%   `dabrowska_2025` dataset session or one of the sessions that session's
%   `session_in_a_dataset` documents list, and drops the rest.
%
%   WHY. Dab.zip holds two datasets: the Dabrowska dataset and the whole of
%   corpus B (the Fitzpatrick tree-shrew dataset `2013_treeshrew_LGNctx`,
%   12,917 documents, byte-identical to B.zip), so every DID "Dab" figure
%   counted B as well (organisms 228 = 215 + 13). Decided by Jess Haley,
%   2026-12-10 (did-schema did_v2_go_forward_class_audit.md [DID Dab test
%   reads only Dabrowska]); tracked in VH-Lab/DID-matlab#637. B stays tested
%   in its own job (testCorpusB).
%
%   THE SAME SELECTION AS NDI. This is NDI-matlab's `keepDabrowskaBodies`
%   (V2, tests/+ndi/+unittest/+migrate/TestMigrateLocalEtaDab.m), kept to the
%   same rule so the DID and NDI Dab runs read the same documents. It selects
%   POSITIVELY (what is Dabrowska's), so a third dataset added to the zip
%   later is dropped rather than silently tested. It errors when the dataset
%   session is absent: a filter that keeps nothing is a defect, not a skip.
%
%   INFO carries the denominators and the kept session ids, for the caller's
%   DENOMINATOR line and the corpus report: name, dataset_reference,
%   documents_read, documents_kept, documents_excluded, sessions_kept.
%
%   Measured 2026-12-10 on Dab.zip from the public S3 prefix with a Python
%   reimplementation of this rule: read 27,561, kept 14,644, excluded 12,917,
%   2 sessions kept (NDI run 48622571130 prints the same 14,644).

datasetRef = 'dabrowska_2025';
nRead = numel(bodies);
decoded = cell(size(bodies));
sessionOf = cell(size(bodies));
for k = 1:nRead
    j = jsondecode(bodies{k});
    decoded{k} = j;
    sessionOf{k} = '';
    if isfield(j, 'base') && isfield(j.base, 'session_id') && ischar(j.base.session_id)
        sessionOf{k} = j.base.session_id;
    end
end
keep = {};
for k = 1:nRead
    j = decoded{k};
    if isfield(j, 'document_class') && isfield(j.document_class, 'class_name') ...
            && strcmp(j.document_class.class_name, 'session') ...
            && isfield(j, 'session') && isfield(j.session, 'reference') ...
            && strcmp(j.session.reference, datasetRef)
        keep{end+1} = sessionOf{k}; %#ok<AGROW>
    end
end
if isempty(keep)
    error('did2:test:noDabrowskaDataset', ...
        'Dab corpus holds no `session` document with reference "%s" (%d document(s) read)', ...
        datasetRef, nRead);
end
for k = 1:nRead
    j = decoded{k};
    if isfield(j, 'document_class') && isfield(j.document_class, 'class_name') ...
            && strcmp(j.document_class.class_name, 'session_in_a_dataset') ...
            && any(strcmp(sessionOf{k}, keep)) ...
            && isfield(j, 'session_in_a_dataset') ...
            && isfield(j.session_in_a_dataset, 'session_id')
        keep{end+1} = j.session_in_a_dataset.session_id; %#ok<AGROW>
    end
end
keep = unique(keep);
bodies = bodies(ismember(sessionOf, keep));

info = struct();
info.name = 'keepDabrowskaBodies';
info.dataset_reference = datasetRef;
info.documents_read = nRead;
info.documents_kept = numel(bodies);
info.documents_excluded = nRead - numel(bodies);
info.sessions_kept = keep;
end
