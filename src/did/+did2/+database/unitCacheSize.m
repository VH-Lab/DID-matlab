function report = unitCacheSize(rows, units, documents)
%UNITCACHESIZE The size of the membership cache: rows, and rows per unit.
%
%   REPORT = did2.database.unitCacheSize(ROWS, UNITS, DOCUMENTS) measures
%   the membership cache deriveSessionMembership gives (ROWS, the session
%   index: cell columns session_id, document_id, via; UNITS, the direct
%   epochs and studies: unit_id, document_id, via) for DOCUMENTS documents
%   (VH-Lab/DID-matlab#726: "measure the cache ... and report the figure";
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-22
%   [NDI reads by dataset, with units as filters]). It writes nothing.
%
%   The study rows are given twice: as stored (the direct rows), and as a
%   study filter reads them, with the upward closure computed (a document
%   of a session, or of an epoch, that is part of the study, VIA
%   `is_part_of`, is in the study: [time places statements, participation
%   places entities], "the upward closure is computed, not stored").
%
%   REPORT, denominator first:
%     documents          DOCUMENTS (the documents the cache was derived for)
%     session_rows       rows of the session index (stored)
%     sessions           distinct sessions in it
%     session_members    distinct (session, document) pairs
%     unit_rows          rows of the unit index (stored)
%     epochs             distinct epochs (an epoch's own row counts it)
%     epoch_members      distinct (epoch, document) pairs
%     studies            distinct studies (a study's own row counts it)
%     study_members      distinct (study, document) pairs as stored
%     study_members_closed  the same with the upward closure computed
%     rows_total         session_rows + unit_rows: what the cache stores
%     per_session, per_epoch, per_study, per_study_closed
%                        [min, median, max] distinct members per unit (NaN
%                        when there is no unit of the kind)
%
%   See also did2.database.deriveSessionMembership, did2.database.sqlitedb.

sessCol = cellstr(reshape(rows.session_id, [], 1));
sDoc = cellstr(reshape(rows.document_id, [], 1));
uCol = cellstr(reshape(units.unit_id, [], 1));
uDoc = cellstr(reshape(units.document_id, [], 1));
uVia = cellstr(reshape(units.via, [], 1));

report = struct('documents', documents, 'session_rows', numel(sessCol), 'sessions', 0, ...
    'session_members', 0, 'unit_rows', numel(uCol), 'epochs', 0, 'epoch_members', 0, ...
    'studies', 0, 'study_members', 0, 'study_members_closed', 0, ...
    'rows_total', numel(sessCol) + numel(uCol), 'per_session', [NaN NaN NaN], ...
    'per_epoch', [NaN NaN NaN], 'per_study', [NaN NaN NaN], 'per_study_closed', [NaN NaN NaN]);

sPairs = unique(strcat(sessCol, char(1), sDoc));
sessions = unique(sessCol);
report.sessions = numel(sessions);
report.session_members = numel(sPairs);
report.per_session = spread(sessCol, sDoc, sessions);

epochs = unique(uCol(strcmp(uVia, 'epoch')));
studies = unique(uCol(strcmp(uVia, 'study')));
report.epochs = numel(epochs);
report.studies = numel(studies);
isE = ismember(uCol, epochs);
isS = ismember(uCol, studies);
report.epoch_members = numel(unique(strcat(uCol(isE), char(1), uDoc(isE))));
report.study_members = numel(unique(strcat(uCol(isS), char(1), uDoc(isS))));
report.per_epoch = spread(uCol(isE), uDoc(isE), epochs);
report.per_study = spread(uCol(isS), uDoc(isS), studies);

% the closure: a study's members, and the members of each session or epoch
% that is part of it
partOf = strcmp(uVia, 'is_part_of') & isS;
closedUnit = {};
closedDoc = {};
for k = 1:numel(studies)
    x = studies{k};
    parts = uDoc(partOf & strcmp(uCol, x));
    m = [uDoc(strcmp(uCol, x)); sDoc(ismember(sessCol, parts)); uDoc(ismember(uCol, parts))];
    m = unique(m);
    closedUnit = [closedUnit; repmat({x}, numel(m), 1)]; %#ok<AGROW>
    closedDoc = [closedDoc; m]; %#ok<AGROW>
end
report.study_members_closed = numel(closedDoc);
report.per_study_closed = spread(closedUnit, closedDoc, studies);
end

function s = spread(unitCol, docCol, unitIds)
% [min, median, max] distinct documents per unit of UNITIDS (a unit of
% UNITIDS with no row counts 0)
s = [NaN NaN NaN];
if isempty(unitIds)
    return;
end
c = zeros(numel(unitIds), 1);
if ~isempty(unitCol)
    pairs = unique(strcat(unitCol, char(1), docCol));
    u = cellfun(@(p) p(1:find(p == char(1), 1) - 1), pairs, 'UniformOutput', false);
    [hit, at] = ismember(u, unitIds);
    c = accumarray(at(hit), 1, [numel(unitIds), 1]);
end
s = [min(c), median(c), max(c)];
end
