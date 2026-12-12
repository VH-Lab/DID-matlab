function rep = rigFilePatternCheck(corpusName, bodies)
%RIGFILEPATTERNCHECK The corpus check of the translated rig file patterns.
%
%   REP = did2.unittest.helpers.rigFilePatternCheck(CORPUSNAME, BODIES)
%   runs did2.convert.rigfiles.corpusCheck over the v1 documents BODIES (a
%   cell of JSON text or structs, as the corpus driver read them) and prints
%   one line with its denominators, then one line per navigator that is not
%   equal. REP is persisted in the corpus report as `rig_file_patterns`;
%   the corpus drivers FAIL the corpus when REP.failed is above 0.
%
%   did-schema did_v2_go_forward_class_audit.md, Decided by Jess Haley,
%   2026-12-11 [one defined file pattern syntax]: "Migration translates every
%   v1 pattern into it, and a corpus run fails if a translated pattern selects
%   a different file set than v1 did"; [epochs are equal stems]: "the corpus
%   check of [one defined file pattern syntax] must show each translated rig
%   selects v1's files and v1's epochs."
%
%   REP fields (denominators first):
%     documents_read          v1 documents handed in
%     navigators              v1 filenavigator documents checked
%     ingested_epochs         v1 epochs those navigators recorded
%                             (epochfiles_ingested): the epoch denominator
%     equal, different, not_measured, not_translated
%                             navigators in each state (corpusCheck)
%     epochs_equal            v1 epochs whose file set a translated epoch has
%     epochs_v1_only          v1 epochs no translated epoch matches
%     epochs_v2_only          translated epochs no v1 epoch matches
%     failed                  different + not_translated (+1 when the check
%                             itself threw: AUDIT_FAILED)
%     audit_failed            the error message ('' when it ran)
%     rows                    {navigator_id, rig, navigator_class, status,
%                             ingested_epochs, v2_epochs, equal_epochs,
%                             v1_only, v2_only, reason} per navigator
%   A navigator with no ingested epoch is NOT MEASURED (the corpora hold no
%   data files), never equal and never a failure.
%
%   See also did2.convert.rigfiles.corpusCheck.

rep = struct('documents_read', numel(bodies), 'navigators', 0, 'ingested_epochs', 0, ...
    'equal', 0, 'different', 0, 'not_measured', 0, 'not_translated', 0, ...
    'epochs_equal', 0, 'epochs_v1_only', 0, 'epochs_v2_only', 0, 'failed', 0, ...
    'audit_failed', '', 'rows', struct('navigator_id', {}, 'rig', {}, ...
    'navigator_class', {}, 'status', {}, 'ingested_epochs', {}, 'v2_epochs', {}, ...
    'equal_epochs', {}, 'v1_only', {}, 'v2_only', {}, 'reason', {}));
try
    docs = {};
    keys = {'"filenavigator"', '"epochfiles_ingested"', '"daqsystem"', '"daqmetadatareader"'};
    for k = 1:numel(bodies)
        b = bodies{k};
        if ischar(b) || (isstring(b) && isscalar(b))
            b = char(b);
            if ~any(cellfun(@(s) contains(b, s), keys))
                continue;
            end
            b = jsondecode(b);
        end
        if isstruct(b) && isfield(b, 'document_class') && isfield(b.document_class, 'class_name') ...
                && any(strcmp(char(b.document_class.class_name), ...
                {'filenavigator', 'epochfiles_ingested', 'daqsystem', 'daqmetadatareader'}))
            docs{end+1} = b; %#ok<AGROW>
        end
    end
    rows = did2.convert.rigfiles.corpusCheck(docs);
    rep.navigators = numel(rows);
    for i = 1:numel(rows)
        r = rows(i);
        rep.ingested_epochs = rep.ingested_epochs + r.ingested_epochs;
        rep.epochs_equal = rep.epochs_equal + r.equal_epochs;
        rep.epochs_v1_only = rep.epochs_v1_only + numel(r.v1_only);
        rep.epochs_v2_only = rep.epochs_v2_only + numel(r.v2_only);
        switch r.status
            case 'equal'
                rep.equal = rep.equal + 1;
            case 'different'
                rep.different = rep.different + 1;
            case 'not measured'
                rep.not_measured = rep.not_measured + 1;
            otherwise
                rep.not_translated = rep.not_translated + 1;
        end
        rep.rows(end+1) = struct('navigator_id', r.navigator_id, 'rig', r.rig, ...
            'navigator_class', r.navigator_class, 'status', r.status, ...
            'ingested_epochs', r.ingested_epochs, 'v2_epochs', r.v2_epochs, ...
            'equal_epochs', r.equal_epochs, 'v1_only', numel(r.v1_only), ...
            'v2_only', numel(r.v2_only), 'reason', r.reason);
    end
    rep.failed = rep.different + rep.not_translated;
catch err
    rep.audit_failed = err.message;
    rep.failed = rep.failed + 1;
end

fprintf(['\n--- rig file pattern check (%s): %d v1 document(s) read, %d navigator(s), ' ...
    '%d ingested epoch(s): %d equal, %d DIFFERENT, %d NOT TRANSLATED, %d not measured; ' ...
    'epochs: %d equal, %d v1-only, %d v2-only ---\n'], corpusName, rep.documents_read, ...
    rep.navigators, rep.ingested_epochs, rep.equal, rep.different, rep.not_translated, ...
    rep.not_measured, rep.epochs_equal, rep.epochs_v1_only, rep.epochs_v2_only);
if ~isempty(rep.audit_failed)
    fprintf('    THE CHECK FAILED TO RUN: %s\n', rep.audit_failed);
end
for i = 1:numel(rep.rows)
    r = rep.rows(i);
    if strcmp(r.status, 'equal'); continue; end
    fprintf('    %-14s %s %s (%s): v1 epochs %d, v2 epochs %d, equal %d, v1-only %d, v2-only %d %s\n', ...
        r.status, r.rig, r.navigator_id, r.navigator_class, r.ingested_epochs, r.v2_epochs, ...
        r.equal_epochs, r.v1_only, r.v2_only, r.reason);
end
end
